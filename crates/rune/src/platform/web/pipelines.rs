//! Async pipeline preparation on the web:
//! - WebGPU (`pipelines.js`): two-phase core-first handover.
//!   - Phase 1 (blocks handover): Pass 1 diverts `createRenderPipeline` to `createRenderPipelineAsync`
//!     under `without_pipeline_cache` for ONLY core `Renderer::try_new` + `CompactGlyphGpu` and
//!     unhooks `device` synchronously before awaiting. Pass 2 replays the exact `GPUShaderModule`s,
//!     layouts, and async-compiled `GPURenderPipeline`s into the live `Renderer` (populating
//!     `DevicePipelineCache`), spawns Phase 2 for any requested optional effects, and immediately
//!     hands the `Renderer` over to `ReadyGpu`.
//!   - Phase 2 (detached post-handover): runs Pass-1 diversion over a lightweight
//!     `WebEffectWarmContext` per requested effect group inside per-group error scopes, unhooks
//!     `device` synchronously before awaiting, and settles/replays each group independently via
//!     `settleRange` into `DevicePipelineCache` without constructing a second `Renderer` or
//!     overwriting entries already built by Frame 1.
//! - WebGL2: uses `KHR_parallel_shader_compile` deferred polling through `gl_links::GlLinkState`
//!   when available, or staggered per-stage warm-up with `fenceSync` + `flush()` + `SYNC_STATUS`
//!   polling into `GlContext::program_cache` otherwise, and hands the verified `Renderer` to
//!   `gpu_side`.

use std::sync::atomic::Ordering;
use wasm_bindgen::prelude::*;
use crate::render::effect_warm::WebEffectWarmContext;
use crate::render::{PrewarmEffects, Renderer};

#[wasm_bindgen(module = "/src/platform/web/pipelines.js")]
extern "C" {
    #[wasm_bindgen(js_name = compilesAsync)]
    fn compiles_async() -> bool;
    #[wasm_bindgen(js_name = canDivert)]
    fn can_divert(device: &JsValue) -> bool;
    fn divert(device: &JsValue) -> JsValue;
    #[wasm_bindgen(js_name = entriesCount)]
    fn entries_count(diverted: &JsValue) -> u32;
    #[wasm_bindgen(js_name = pushGroupScope)]
    fn push_group_scope(device: &JsValue) -> bool;
    #[wasm_bindgen(js_name = popGroupScope)]
    fn pop_group_scope(diverted: &JsValue, pushed: bool) -> i32;
    #[wasm_bindgen(js_name = settleGroupScopes)]
    fn settle_group_scopes(diverted: &JsValue) -> js_sys::Promise;
    #[wasm_bindgen(js_name = groupScopeOk)]
    fn group_scope_ok(scopes: &JsValue, index: i32) -> bool;
    fn settle(diverted: &JsValue) -> js_sys::Promise;
    #[wasm_bindgen(js_name = settleRange)]
    fn settle_range(diverted: &JsValue, start: u32, end: u32, scope_index: i32) -> js_sys::Promise;
    #[wasm_bindgen(js_name = rangeReady)]
    fn range_ready(diverted: &JsValue, pipelines: &JsValue, start: u32, end: u32) -> bool;
    #[wasm_bindgen(js_name = beginPartialReplay)]
    fn begin_partial_replay(diverted: &JsValue, pipelines: &JsValue, required: u32) -> bool;
    #[wasm_bindgen(js_name = beginRangeReplay)]
    fn begin_range_replay(diverted: &JsValue, pipelines: &JsValue, start: u32, end: u32) -> bool;
    #[wasm_bindgen(js_name = pauseReplay)]
    fn pause_replay(diverted: &JsValue);
    #[wasm_bindgen(js_name = replayMissed)]
    fn replay_missed(diverted: &JsValue) -> bool;
    #[wasm_bindgen(js_name = endReplay)]
    fn end_replay(diverted: &JsValue);
}

struct HookGuard<'a> {
    diverted: &'a JsValue,
    active: bool,
}

impl Drop for HookGuard<'_> {
    fn drop(&mut self) {
        if self.active {
            end_replay(self.diverted);
        }
    }
}

/// Whether this browser's WebGPU compiles pipelines asynchronously, so asking for the GPU early
/// doesn't hold the page's frames.
pub(super) fn browser_compiles_async() -> bool { compiles_async() }

/// Resolves the render target format `gpu_side` will use for `surface` directly from
/// `surface.get_capabilities(&gpu.adapter)`, requiring no measured canvas size so
/// `Start::GpuFirst` pages and newly spawned islands can warm pipelines before `start_app`.
pub(super) fn surface_render_format(
    gpu: &crate::render::Gpu,
    surface: &rune_gpu::Surface<'static>,
    srgb_blend: bool,
) -> Option<rune_gpu::TextureFormat> {
    let caps = surface.get_capabilities(&gpu.adapter);
    let default_format = *caps.formats.first()?;
    let backend = gpu.adapter.get_info().backend;
    let preferred = super::web_math::resolve_preferred_surface_format(
        default_format,
        &caps.formats,
        backend,
        gpu.web_canvas_profile(),
    );
    Some(super::web_math::select_surface_formats(preferred, &caps.formats, backend, srgb_blend).render)
}

/// Runs one optional Pass-1 discovery step inside its own WebGPU error scope so validation, OOM,
/// or internal errors from optional shader modules or layouts stay isolated from the core uber
/// pipeline. Returns `(end_entry_index, scope_index)`.
fn discover_optional_group(diverted: &JsValue, device_js: &JsValue, build: impl FnOnce()) -> (u32, i32) {
    struct ScopeGuard<'a> {
        diverted: &'a JsValue,
        pushed: bool,
    }
    impl Drop for ScopeGuard<'_> {
        fn drop(&mut self) {
            if self.pushed {
                let _ = pop_group_scope(self.diverted, true);
            }
        }
    }
    let mut guard = ScopeGuard { diverted, pushed: push_group_scope(device_js) };
    build();
    let pushed = guard.pushed;
    guard.pushed = false;
    let scope = pop_group_scope(diverted, pushed);
    (entries_count(diverted), scope)
}

/// Phase 1 (blocks handover): compiles ONLY the renderer's core and `CompactGlyphGpu`
/// (`glyph_compact.wgsl`) WebGPU pipelines asynchronously for `format`, installs the exact
/// compiled `GPUShaderModule`s, layouts, and `wgpu::RenderPipeline`s into `DevicePipelineCache`,
/// spawns detached Phase-2 warming for any requested optional `effects`, and immediately returns
/// the live Pass-2 [`Renderer`] for `ReadyGpu`.
///
/// Returns `None` when async compilation is unsupported, the app is quitting, or any core pipeline
/// failed (leaving `DevicePipelineCache` untouched); a failed `CompactGlyphGpu` group is isolated
/// in its own error scope and transitions `CompactGlyphState` to `Failed` without discarding core.
pub(super) async fn warm(
    device: &rune_gpu::Device,
    format: rune_gpu::TextureFormat,
    effects: PrewarmEffects,
    shared: &std::sync::Arc<crate::app::SharedCore>,
) -> Option<Renderer> {
    if shared.quitting.load(Ordering::Acquire) {
        return None;
    }
    let js: &JsValue = device.as_webgpu()?.as_ref();
    if !can_divert(js) { return None; }
    let diverted = divert(js);
    let mut divert_guard = HookGuard { diverted: &diverted, active: true };
    // Pass 1 (diverted): discover every shader module and pipeline descriptor for ONLY core
    // `Renderer::try_new`, `CompactGlyphGpu`, `FillPass` (`"atlas fill"`), and retained-damage
    // blit pipelines (`DamageBlit` / `DamageOffsetBlit`) while `divert` routes every
    // `createRenderPipeline` to `createRenderPipelineAsync` in parallel and returns a tiny
    // stand-in. Bypass `DevicePipelineCache` during Pass 1 so stand-ins can never enter it.
    let discovered = crate::render::without_pipeline_cache(|| {
        let renderer = Renderer::try_new(device, format)?;
        let core_end = entries_count(&diverted);
        let compact = discover_optional_group(&diverted, js, || {
            renderer.core.prewarm_compact_glyph_pipeline(device);
        });
        let fill = discover_optional_group(&diverted, js, || {
            renderer.core.prewarm_fill_pipeline(device);
        });
        let damage_blit = discover_optional_group(&diverted, js, || {
            renderer.core.prewarm_damage_blit_pipelines(device);
        });
        Ok::<_, String>((renderer, core_end, compact, fill, damage_blit))
    });
    // Always settle synchronously so temporary hooks on `device` are removed before awaiting.
    let settled = settle(&diverted);
    let settled_scopes = settle_group_scopes(&diverted);
    divert_guard.active = false;
    drop(divert_guard);
    // Drop the discovery scaffold (atlases, buffers, stand-in pipelines) immediately before awaiting.
    let (discovered, core_end, compact, fill, damage_blit) = match discovered {
        Ok(ok) => ok,
        Err(_) => {
            end_replay(&diverted);
            return None;
        }
    };
    drop(discovered);
    let pipelines = match rune_core::web_promise::JsFuture::from(settled).await {
        Ok(p) => p,
        Err(_) => {
            end_replay(&diverted);
            return None;
        }
    };
    let scopes = rune_core::web_promise::JsFuture::from(settled_scopes).await.unwrap_or(JsValue::UNDEFINED);
    if shared.quitting.load(Ordering::Acquire) {
        end_replay(&diverted);
        return None;
    }
    // Pass 2 (replay): run `Renderer::try_new` plus each optional Phase-1 group (`CompactGlyphGpu`,
    // `FillPass`, `DamageBlit`/`DamageOffsetBlit`) whose async pipelines and WebGPU error scope
    // succeeded, with `DevicePipelineCache` enabled while `begin_partial_replay` hands back the
    // exact `GPUShaderModule`s, layouts, and async-compiled `GPURenderPipeline`s from Pass 1.
    if !begin_partial_replay(&diverted, &pipelines, core_end) {
        end_replay(&diverted);
        return None;
    }
    let compact_scope_ok = group_scope_ok(&scopes, compact.1);
    let replay_compact = compact_scope_ok && range_ready(&diverted, &pipelines, core_end, compact.0);
    let compact_attempted = compact.0 > core_end || !compact_scope_ok;
    let fill_scope_ok = group_scope_ok(&scopes, fill.1);
    let replay_fill =
        fill.0 > compact.0 && fill_scope_ok && range_ready(&diverted, &pipelines, compact.0, fill.0);
    let damage_scope_ok = group_scope_ok(&scopes, damage_blit.1);
    let replay_damage = damage_blit.0 > fill.0
        && damage_scope_ok
        && range_ready(&diverted, &pipelines, fill.0, damage_blit.0);
    let replay_guard = HookGuard { diverted: &diverted, active: true };
    let populated = Renderer::try_new(device, format).map(|mut renderer| {
        if replay_compact {
            if !renderer.core.prewarm_compact_glyph_pipeline(device) {
                renderer.core.mark_compact_glyphs_failed();
            }
        } else if compact_attempted {
            renderer.core.mark_compact_glyphs_failed();
        }
        if replay_fill {
            renderer.core.prewarm_fill_pipeline(device);
        }
        if replay_damage {
            renderer.core.prewarm_damage_blit_pipelines(device);
        }
        renderer
    });
    let missed = replay_missed(&diverted);
    drop(replay_guard);
    if missed {
        drop(populated);
        // Never leave a stand-in or unvalidated pipeline in `DevicePipelineCache`: evict so the
        // real `Renderer::try_new` builds and validates pipelines through error scopes cleanly.
        if let Some(cache) = crate::render::pipelines::cache::for_device(device) {
            cache.evict();
        }
        return None;
    }
    let renderer = populated.ok()?;
    // Phase 2 (detached post-handover background warm): kick off optional effect pipeline compiles
    // in a background microtask so handover and Frame 1 never wait on unused blur/backdrop shaders.
    if !effects.is_empty() && !shared.quitting.load(Ordering::Acquire) {
        let ctx = renderer.web_effect_warm_context();
        let bg_device = device.clone();
        let bg_shared = std::sync::Arc::clone(shared);
        rune_core::web_promise::spawn_local(async move {
            warm_effects_after_core(bg_device, ctx, effects, bg_shared);
        });
    }
    Some(renderer)
}

#[derive(Clone, Copy)]
enum EffectGroup {
    Isolation,
    PlusLighter,
    BackdropBlur,
    LayerBlur,
    BlurAtlas,
}

fn discover_effect_group(
    diverted: &JsValue,
    device_js: &JsValue,
    groups: &mut Vec<(EffectGroup, u32, u32, i32)>,
    group: EffectGroup,
    build: impl FnOnce(),
) {
    let start = entries_count(diverted);
    let (end, scope) = discover_optional_group(diverted, device_js, build);
    if end > start {
        groups.push((group, start, end, scope));
    }
}

/// Phase 2 (detached post-core background warm): discovers requested optional effect groups over
/// `ctx` inside per-group WebGPU error scopes, unhooks `device` synchronously via `settle` BEFORE
/// awaiting, and spawns one independent task per group so each replays into `DevicePipelineCache`
/// as soon as its own async pipelines and error scope finish (skipping on quit, cache eviction,
/// scope/pipeline failure, or entries already populated by Frame 1).
pub(super) fn warm_effects_after_core(
    device: rune_gpu::Device,
    ctx: WebEffectWarmContext,
    effects: PrewarmEffects,
    shared: std::sync::Arc<crate::app::SharedCore>,
) {
    if effects.is_empty() || shared.quitting.load(Ordering::Acquire) {
        return;
    }
    let Some(cache) = crate::render::pipelines::cache::for_device(&device) else {
        return;
    };
    if cache.is_evicted() {
        return;
    }
    // Skip any group already populated in `DevicePipelineCache` (for example when a shared-device
    // sibling island warms additional effects on top of the primary app's cached set).
    let need_isolation = effects.contains(PrewarmEffects::ISOLATION) && !ctx.is_isolation_cached(&cache);
    let need_plus_lighter =
        effects.contains(PrewarmEffects::PLUS_LIGHTER) && !ctx.is_plus_lighter_cached(&cache);
    let need_backdrop_blur =
        effects.contains(PrewarmEffects::BACKDROP_BLUR) && !ctx.is_backdrop_blur_cached(&cache);
    let need_layer_blur =
        effects.contains(PrewarmEffects::LAYER_BLUR) && !ctx.is_layer_blur_cached(&cache);
    let need_blur_atlas =
        effects.contains(PrewarmEffects::LAYER_BLUR) && !ctx.is_blur_atlas_cached(&cache);
    if !(need_isolation || need_plus_lighter || need_backdrop_blur || need_layer_blur || need_blur_atlas) {
        return;
    }
    let weak_cache = std::rc::Rc::downgrade(&cache);
    drop(cache);

    let Some(js_device) = device.as_webgpu() else {
        return;
    };
    let js: &JsValue = js_device.as_ref();
    if !can_divert(js) {
        return;
    }
    let diverted = divert(js);
    let mut divert_guard = HookGuard { diverted: &diverted, active: true };
    let mut groups: Vec<(EffectGroup, u32, u32, i32)> = Vec::with_capacity(5);
    crate::render::without_pipeline_cache(|| {
        if need_isolation {
            discover_effect_group(&diverted, js, &mut groups, EffectGroup::Isolation, || {
                ctx.prewarm_isolation(&device);
            });
        }
        if need_plus_lighter {
            discover_effect_group(&diverted, js, &mut groups, EffectGroup::PlusLighter, || {
                ctx.prewarm_plus_lighter(&device);
            });
        }
        if need_backdrop_blur {
            discover_effect_group(&diverted, js, &mut groups, EffectGroup::BackdropBlur, || {
                ctx.prewarm_backdrop_blur(&device);
            });
        }
        if need_layer_blur {
            discover_effect_group(&diverted, js, &mut groups, EffectGroup::LayerBlur, || {
                ctx.prewarm_layer_blur(&device);
            });
        }
        if need_blur_atlas {
            discover_effect_group(&diverted, js, &mut groups, EffectGroup::BlurAtlas, || {
                ctx.prewarm_blur_atlas(&device);
            });
        }
    });
    // Always unhook `device` synchronously before awaiting so live frames hit the real
    // `GPUDevice.createRenderPipeline` while optional effect pipelines compile off-thread.
    let _ = settle(&diverted);
    divert_guard.active = false;
    drop(divert_guard);

    if groups.is_empty() {
        end_replay(&diverted);
        return;
    }

    let diverted = std::rc::Rc::new(diverted);
    let ctx = std::rc::Rc::new(ctx);
    let remaining = std::rc::Rc::new(std::cell::Cell::new(groups.len()));
    for (group, start, end, scope) in groups {
        let settled = settle_range(&diverted, start, end, scope);
        let diverted = std::rc::Rc::clone(&diverted);
        let ctx = std::rc::Rc::clone(&ctx);
        let device = device.clone();
        let weak_cache = weak_cache.clone();
        let shared = std::sync::Arc::clone(&shared);
        let remaining = std::rc::Rc::clone(&remaining);
        rune_core::web_promise::spawn_local(async move {
            struct CleanupGuard {
                diverted: std::rc::Rc<JsValue>,
                remaining: std::rc::Rc<std::cell::Cell<usize>>,
            }
            impl Drop for CleanupGuard {
                fn drop(&mut self) {
                    let left = self.remaining.get().saturating_sub(1);
                    self.remaining.set(left);
                    if left == 0 {
                        end_replay(&self.diverted);
                    }
                }
            }
            let _cleanup = CleanupGuard {
                diverted: std::rc::Rc::clone(&diverted),
                remaining,
            };
            let Ok(pipelines) = rune_core::web_promise::JsFuture::from(settled).await else {
                return;
            };
            if pipelines.is_null() || pipelines.is_undefined() {
                return;
            }
            if shared.quitting.load(Ordering::Acquire) {
                return;
            }
            let Some(cache) = weak_cache.upgrade().filter(|c| !c.is_evicted()) else {
                return;
            };
            if !begin_range_replay(&diverted, &pipelines, start, end) {
                return;
            }
            struct PauseGuard<'a>(&'a JsValue);
            impl Drop for PauseGuard<'_> {
                fn drop(&mut self) {
                    pause_replay(self.0);
                }
            }
            let pause_guard = PauseGuard(&diverted);
            match group {
                EffectGroup::Isolation => ctx.prewarm_isolation(&device),
                EffectGroup::PlusLighter => ctx.prewarm_plus_lighter(&device),
                EffectGroup::BackdropBlur => ctx.prewarm_backdrop_blur(&device),
                EffectGroup::LayerBlur => ctx.prewarm_layer_blur(&device),
                EffectGroup::BlurAtlas => ctx.prewarm_blur_atlas(&device),
            }
            let missed = replay_missed(&diverted);
            drop(pause_guard);
            if missed {
                cache.evict();
            }
        });
    }
}

/// Result of preparing a WebGL2 `Renderer` asynchronously (via `KHR_parallel_shader_compile`
/// when available, or staggered per-stage macrotask warm-up into `GlContext::program_cache`
/// otherwise so browsers like Linux Firefox / Zen never freeze for all shaders at once).
#[cfg(feature = "webgl")]
pub(super) enum WebGlWarm {
    /// Fallback arm retained for callers that fall back to synchronous `gpu_side` creation.
    #[allow(dead_code)]
    Unsupported,
    /// Shaders compiled, linked, and verified; hand this renderer directly into `gpu_side`.
    Ready(Renderer),
    /// Context lost, last-resort shader rejected, or compilation timed out.
    Failed(String),
    /// Page quit while shader warm-up was in progress.
    Aborted,
}

#[cfg(feature = "webgl")]
fn supports_parallel_compile(device: &rune_gpu::Device) -> bool {
    device.webgl2_parallel_compile_supported()
}

#[cfg(feature = "webgl")]
fn set_defer_links(device: &rune_gpu::Device, defer: bool) {
    device.webgl2_set_defer_links(defer);
}

#[cfg(feature = "webgl")]
fn pending_links(device: &rune_gpu::Device) -> usize {
    device.webgl2_pending_links()
}

#[cfg(feature = "webgl")]
fn cancel_pending_links(device: &rune_gpu::Device) {
    device.webgl2_cancel_pending_links();
}

#[cfg(feature = "webgl")]
fn poll_links(device: &rune_gpu::Device) -> super::super::gl_links::LinkPollOutcome {
    let (pending, error, context_lost) = device.webgl2_poll_links();
    super::super::gl_links::LinkPollOutcome {
        pending,
        error,
        context_lost,
    }
}

#[cfg(feature = "webgl")]
fn build_deferred(
    device: &rune_gpu::Device,
    format: rune_gpu::TextureFormat,
    classic: bool,
) -> Result<(Renderer, usize), String> {
    struct DeferGuard<'a>(&'a rune_gpu::Device);
    impl Drop for DeferGuard<'_> {
        fn drop(&mut self) {
            set_defer_links(self.0, false);
        }
    }
    set_defer_links(device, true);
    let guard = DeferGuard(device);
    // While deferred linking is active (`KHR_parallel_shader_compile`), `create_render_pipeline`
    // returns before `LINK_STATUS` is checked. Bypass the per-device pipeline cache so unverified
    // Windfoil (or Classic) shaders and pipelines cannot poison it or stay strongly retained after
    // `GlLinkEffect::BuildClassic` drops the rejected Windfoil renderer.
    let built = crate::render::without_pipeline_cache(|| {
        if classic {
            Renderer::try_new_classic(device, format)
        } else {
            Renderer::try_new(device, format)
        }
    });
    drop(guard);
    match built {
        Ok(renderer) => Ok((renderer, pending_links(device))),
        Err(err) => Err(err),
    }
}

/// Polling interval for `SYNC_STATUS` while waiting for a WebGL2 compile/link fence to signal.
#[cfg(feature = "webgl")]
const STAGGER_FENCE_POLL_INTERVAL: std::time::Duration = std::time::Duration::from_millis(8);

/// Safety ceiling for polling a WebGL2 compile/link fence so a pathological driver that fails to
/// signal `SYNC_STATUS` still falls through to `Finalize` instead of spinning forever.
#[cfg(feature = "webgl")]
const STAGGER_FENCE_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);

#[cfg(feature = "webgl")]
enum FenceWaitOutcome {
    Ready,
    ContextLost,
    Aborted,
}

/// Inserts a `SYNC_GPU_COMMANDS_COMPLETE` fence + `gl.flush()` after staggered shader compilation
/// and linking, then polls `SYNC_STATUS` every 8 ms across browser turns until the GPU process /
/// driver finishes compiling and linking (avoiding multi-hundred-ms `LINK_STATUS` stalls on
/// Firefox/Mesa without `KHR_parallel_shader_compile`).
#[cfg(feature = "webgl")]
async fn wait_compile_fence(
    device: &rune_gpu::Device,
    quitting: &std::sync::atomic::AtomicBool,
) -> FenceWaitOutcome {
    use std::sync::atomic::Ordering;
    use rune_gpu::webgl2::GlFencePoll;

    if quitting.load(Ordering::Acquire) {
        return FenceWaitOutcome::Aborted;
    }
    if device.is_lost() {
        return FenceWaitOutcome::ContextLost;
    }
    let Some(fence) = device.webgl2_create_compile_fence() else {
        return if device.is_lost() {
            FenceWaitOutcome::ContextLost
        } else {
            FenceWaitOutcome::Ready
        };
    };
    let deadline = crate::time::Instant::now() + STAGGER_FENCE_TIMEOUT;
    loop {
        super::sleep_turn(STAGGER_FENCE_POLL_INTERVAL).await;
        if quitting.load(Ordering::Acquire) {
            return FenceWaitOutcome::Aborted;
        }
        match fence.poll() {
            GlFencePoll::Signaled => return FenceWaitOutcome::Ready,
            GlFencePoll::ContextLost => return FenceWaitOutcome::ContextLost,
            GlFencePoll::Pending => {
                if crate::time::Instant::now() >= deadline {
                    return FenceWaitOutcome::Ready;
                }
            }
        }
    }
}

/// Staggered WebGL2 warm-up used when `KHR_parallel_shader_compile` is unavailable (e.g. Linux
/// Firefox / Zen Browser): submits every core program's `compileShader(VS)`, `compileShader(FS)`,
/// and `linkProgram` one stage per `yield_turn().await`, inserts a `SYNC_GPU_COMMANDS_COMPLETE`
/// fence + `flush()` and polls `SYNC_STATUS` every 8 ms until signaled, then finalizes
/// `LINK_STATUS` one program per `yield_turn().await` into `GlContext::program_cache`. Final
/// `Renderer::try_new` + `prewarm_compact_glyph_pipeline` then hit cached linked programs in
/// < 2 ms with zero double-compilation.
#[cfg(feature = "webgl")]
async fn warm_webgl2_staggered(
    device: &rune_gpu::Device,
    format: rune_gpu::TextureFormat,
    quitting: &std::sync::atomic::AtomicBool,
) -> WebGlWarm {
    use std::sync::atomic::Ordering;
    use rune_gpu::webgl2::{GlProgramKey, StaggeredWarmOp, plan_staggered_ops};

    super::yield_turn().await;
    if quitting.load(Ordering::Acquire) {
        return WebGlWarm::Aborted;
    }
    if device.is_lost() {
        return WebGlWarm::Failed("WebGL2 context lost before shader warm-up".into());
    }

    let plan = crate::render::pipelines::webgl_core_warm_plan(device);
    use crate::render::pipelines::WebGlAuxKind;

    enum SlotRole {
        PrimaryUber,
        Aux { required: bool, kind: WebGlAuxKind },
        SrgbPresent,
    }
    struct Slot {
        role: SlotRole,
        staged: Option<rune_gpu::webgl2::pipeline::GlStagedProgram>,
    }

    let mut slots: Vec<Slot> = Vec::with_capacity(plan.aux.len() + 2);
    let mut seen_keys: Vec<GlProgramKey> = Vec::new();
    let mut push_unique = |role: SlotRole, staged: rune_gpu::webgl2::pipeline::GlStagedProgram| {
        let key = staged.key();
        if !seen_keys.contains(&key) {
            seen_keys.push(key);
            slots.push(Slot { role, staged: Some(staged) });
        }
    };

    let mut need_classic_fallback = false;
    match device.webgl2_stage_program(
        plan.primary.label,
        plan.primary.wgsl,
        plan.primary.vs_entry,
        plan.primary.wgsl,
        plan.primary.fs_entry,
    ) {
        Ok(Some(staged)) => push_unique(SlotRole::PrimaryUber, staged),
        Ok(None) => {}
        Err(err) => {
            if plan.fallback.is_some() {
                need_classic_fallback = true;
            } else {
                return WebGlWarm::Failed(err);
            }
        }
    }

    let mut compact_failed = false;
    let mut damage_blit_failed = false;
    for aux in &plan.aux {
        match device.webgl2_stage_program(
            aux.label,
            aux.wgsl,
            aux.vs_entry,
            aux.wgsl,
            aux.fs_entry,
        ) {
            Ok(Some(staged)) => {
                push_unique(SlotRole::Aux { required: aux.required, kind: aux.kind }, staged)
            }
            Ok(None) => {}
            Err(err) => {
                if aux.required {
                    return WebGlWarm::Failed(err);
                }
                match aux.kind {
                    WebGlAuxKind::CompactGlyph => compact_failed = true,
                    WebGlAuxKind::DamageBlit => damage_blit_failed = true,
                    WebGlAuxKind::Primary => return WebGlWarm::Failed(err),
                }
            }
        }
    }
    if format.is_srgb()
        && let Some(staged) = device.webgl2_stage_srgb_present()
    {
        push_unique(SlotRole::SrgbPresent, staged);
    }

    let ops = plan_staggered_ops(slots.len());
    for op in ops {
        if quitting.load(Ordering::Acquire) {
            return WebGlWarm::Aborted;
        }
        if device.is_lost() {
            return WebGlWarm::Failed("WebGL2 context lost while compiling shaders".into());
        }
        match op {
            StaggeredWarmOp::CompileVs(idx) => {
                if let Some(staged) = slots[idx].staged.as_mut()
                    && let Err(err) = staged.compile_vs()
                {
                    slots[idx].staged = None;
                    match slots[idx].role {
                        SlotRole::PrimaryUber if plan.fallback.is_some() => {
                            need_classic_fallback = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::CompactGlyph } => {
                            compact_failed = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::DamageBlit } => {
                            damage_blit_failed = true;
                        }
                        _ => return WebGlWarm::Failed(err),
                    }
                }
                super::yield_turn().await;
            }
            StaggeredWarmOp::CompileFs(idx) => {
                if let Some(staged) = slots[idx].staged.as_mut()
                    && let Err(err) = staged.compile_fs()
                {
                    slots[idx].staged = None;
                    match slots[idx].role {
                        SlotRole::PrimaryUber if plan.fallback.is_some() => {
                            need_classic_fallback = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::CompactGlyph } => {
                            compact_failed = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::DamageBlit } => {
                            damage_blit_failed = true;
                        }
                        _ => return WebGlWarm::Failed(err),
                    }
                }
                super::yield_turn().await;
            }
            StaggeredWarmOp::Link(idx) => {
                if let Some(staged) = slots[idx].staged.as_mut()
                    && let Err(err) = staged.link()
                {
                    slots[idx].staged = None;
                    match slots[idx].role {
                        SlotRole::PrimaryUber if plan.fallback.is_some() => {
                            need_classic_fallback = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::CompactGlyph } => {
                            compact_failed = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::DamageBlit } => {
                            damage_blit_failed = true;
                        }
                        _ => return WebGlWarm::Failed(err),
                    }
                }
                super::yield_turn().await;
            }
            StaggeredWarmOp::Settle => {
                if slots.iter().any(|s| s.staged.is_some()) {
                    match wait_compile_fence(device, quitting).await {
                        FenceWaitOutcome::Ready => {}
                        FenceWaitOutcome::ContextLost => {
                            return WebGlWarm::Failed(
                                "WebGL2 context lost while compiling shaders".into(),
                            );
                        }
                        FenceWaitOutcome::Aborted => return WebGlWarm::Aborted,
                    }
                }
            }
            StaggeredWarmOp::Finalize(idx) => {
                if let Some(staged) = slots[idx].staged.take()
                    && let Err(err) = staged.finalize()
                {
                    match slots[idx].role {
                        SlotRole::PrimaryUber if plan.fallback.is_some() => {
                            need_classic_fallback = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::CompactGlyph } => {
                            compact_failed = true;
                        }
                        SlotRole::Aux { required: false, kind: WebGlAuxKind::DamageBlit } => {
                            damage_blit_failed = true;
                        }
                        SlotRole::PrimaryUber => {
                            return WebGlWarm::Failed(format!(
                                "the GPU rejected Rune's shader: {err}"
                            ));
                        }
                        SlotRole::Aux { .. } | SlotRole::SrgbPresent => {
                            return WebGlWarm::Failed(err);
                        }
                    }
                }
                super::yield_turn().await;
            }
        }
    }
    drop(slots);

    if quitting.load(Ordering::Acquire) {
        return WebGlWarm::Aborted;
    }

    if need_classic_fallback {
        let Some(classic) = plan.fallback else {
            return WebGlWarm::Failed("the GPU rejected Rune's shader".into());
        };
        let msg = "WebGL2 rejected Windfoil shader; falling back to Classic";
        web_sys::console::warn_1(&format!("rune: {msg}").into());
        rune_core::diagnostic::emit(
            rune_core::diagnostic::DiagnosticSubsystem::Shader,
            rune_core::diagnostic::DiagnosticSeverity::Degraded,
            rune_core::diagnostic::DiagnosticCode::ShaderTextFallback,
            None,
            msg,
        );
        match device.webgl2_stage_program(
            classic.label,
            classic.wgsl,
            classic.vs_entry,
            classic.wgsl,
            classic.fs_entry,
        ) {
            Ok(Some(mut staged)) => {
                if let Err(err) = staged.compile_vs() {
                    return WebGlWarm::Failed(format!("the GPU rejected Rune's shader: {err}"));
                }
                super::yield_turn().await;
                if quitting.load(Ordering::Acquire) {
                    return WebGlWarm::Aborted;
                }
                if let Err(err) = staged.compile_fs() {
                    return WebGlWarm::Failed(format!("the GPU rejected Rune's shader: {err}"));
                }
                super::yield_turn().await;
                if quitting.load(Ordering::Acquire) {
                    return WebGlWarm::Aborted;
                }
                if let Err(err) = staged.link() {
                    return WebGlWarm::Failed(format!("the GPU rejected Rune's shader: {err}"));
                }
                match wait_compile_fence(device, quitting).await {
                    FenceWaitOutcome::Ready => {}
                    FenceWaitOutcome::ContextLost => {
                        return WebGlWarm::Failed(
                            "WebGL2 context lost while compiling shaders".into(),
                        );
                    }
                    FenceWaitOutcome::Aborted => return WebGlWarm::Aborted,
                }
                if let Err(err) = staged.finalize() {
                    return WebGlWarm::Failed(format!("the GPU rejected Rune's shader: {err}"));
                }
                super::yield_turn().await;
            }
            Ok(None) => {}
            Err(err) => {
                return WebGlWarm::Failed(format!("the GPU rejected Rune's shader: {err}"));
            }
        }
    }

    if quitting.load(Ordering::Acquire) {
        return WebGlWarm::Aborted;
    }

    let built = if need_classic_fallback {
        Renderer::try_new_classic(device, format).map(|mut r| {
            r.mark_windfoil_unavailable();
            r
        })
    } else {
        Renderer::try_new(device, format)
    };
    let mut renderer = match built {
        Ok(r) => r,
        Err(reason) => return WebGlWarm::Failed(reason),
    };
    if compact_failed || !renderer.core.prewarm_compact_glyph_pipeline(device) {
        renderer.core.mark_compact_glyphs_failed();
    }
    renderer.core.prewarm_fill_pipeline(device);
    if !damage_blit_failed {
        renderer.core.prewarm_damage_blit_pipelines(device);
    }
    crate::marks::mark("web.gpu.warmed");
    WebGlWarm::Ready(renderer)
}

/// Pre-warms `DamageBlit` and `DamageOffsetBlit` on the `KHR_parallel_shader_compile` WebGL2
/// path after the primary uber program has linked, isolated from Windfoil's `GlLinkState`
/// fallback and compact-glyph degradation. Once all deferred links finish, populates
/// `DevicePipelineCache` from `GlContext::program_cache` with zero additional GL compiles.
#[cfg(feature = "webgl")]
async fn prewarm_damage_blits_parallel(
    device: &rune_gpu::Device,
    renderer: &Renderer,
    quitting: &std::sync::atomic::AtomicBool,
) -> Result<(), Option<String>> {
    use std::sync::atomic::Ordering;
    use crate::platform::gl_links::{GL_LINK_POLL_INTERVAL, GL_LINK_TIMEOUT};
    use crate::time::Instant;

    if quitting.load(Ordering::Acquire) {
        return Err(None);
    }
    struct PendingLinkCancelGuard<'a>(Option<&'a rune_gpu::Device>);
    impl Drop for PendingLinkCancelGuard<'_> {
        fn drop(&mut self) {
            if let Some(d) = self.0.take() {
                cancel_pending_links(d);
            }
        }
    }
    let mut cancel_guard = PendingLinkCancelGuard(Some(device));
    {
        struct DeferGuard<'a>(&'a rune_gpu::Device);
        impl Drop for DeferGuard<'_> {
            fn drop(&mut self) {
                set_defer_links(self.0, false);
            }
        }
        set_defer_links(device, true);
        let _guard = DeferGuard(device);
        crate::render::without_pipeline_cache(|| {
            renderer.core.prewarm_damage_blit_pipelines(device);
        });
    }
    let deadline = Instant::now() + GL_LINK_TIMEOUT;
    let mut failed = false;
    while pending_links(device) > 0 {
        super::sleep_turn(GL_LINK_POLL_INTERVAL).await;
        if quitting.load(Ordering::Acquire) {
            cancel_guard.0 = None;
            cancel_pending_links(device);
            return Err(None);
        }
        let outcome = poll_links(device);
        if outcome.context_lost {
            cancel_guard.0 = None;
            cancel_pending_links(device);
            return Err(Some("WebGL2 context lost while compiling shaders".into()));
        }
        if outcome.error.is_some() {
            failed = true;
        }
        if outcome.pending == 0 {
            break;
        }
        if Instant::now() >= deadline {
            failed = true;
            cancel_pending_links(device);
            break;
        }
    }
    cancel_guard.0 = None;
    if failed {
        cancel_pending_links(device);
    } else {
        renderer.core.prewarm_damage_blit_pipelines(device);
    }
    Ok(())
}

/// Pre-warms `glyph_compact` and `glyph_compact_unfaded` on the `KHR_parallel_shader_compile`
/// WebGL2 path after the primary uber program has linked, isolated from Windfoil's `GlLinkState`
/// fallback so an optional compact-glyph link rejection degrades cleanly to wide glyphs without
/// discarding Windfoil. Once all deferred compact links finish, populates `DevicePipelineCache`
/// from `GlContext::program_cache` with zero additional GL shader compiles.
#[cfg(feature = "webgl")]
async fn prewarm_compact_glyphs_parallel(
    device: &rune_gpu::Device,
    renderer: &mut Renderer,
    quitting: &std::sync::atomic::AtomicBool,
) -> Result<(), Option<String>> {
    use std::sync::atomic::Ordering;
    use crate::platform::gl_links::{GL_LINK_POLL_INTERVAL, GL_LINK_TIMEOUT};
    use crate::time::Instant;

    if quitting.load(Ordering::Acquire) {
        return Err(None);
    }
    struct PendingLinkCancelGuard<'a>(Option<&'a rune_gpu::Device>);
    impl Drop for PendingLinkCancelGuard<'_> {
        fn drop(&mut self) {
            if let Some(d) = self.0.take() {
                cancel_pending_links(d);
            }
        }
    }
    let mut cancel_guard = PendingLinkCancelGuard(Some(device));
    let submitted_ok = {
        struct DeferGuard<'a>(&'a rune_gpu::Device);
        impl Drop for DeferGuard<'_> {
            fn drop(&mut self) {
                set_defer_links(self.0, false);
            }
        }
        set_defer_links(device, true);
        let _guard = DeferGuard(device);
        crate::render::without_pipeline_cache(|| {
            renderer.core.prewarm_compact_glyph_pipeline(device)
        })
    };
    if !submitted_ok {
        cancel_guard.0 = None;
        cancel_pending_links(device);
        renderer.core.mark_compact_glyphs_failed();
        return Ok(());
    }
    let deadline = Instant::now() + GL_LINK_TIMEOUT;
    let mut failed = false;
    while pending_links(device) > 0 {
        super::sleep_turn(GL_LINK_POLL_INTERVAL).await;
        if quitting.load(Ordering::Acquire) {
            cancel_guard.0 = None;
            cancel_pending_links(device);
            return Err(None);
        }
        let outcome = poll_links(device);
        if outcome.context_lost {
            cancel_guard.0 = None;
            cancel_pending_links(device);
            return Err(Some("WebGL2 context lost while compiling shaders".into()));
        }
        if outcome.error.is_some() {
            failed = true;
        }
        if outcome.pending == 0 {
            break;
        }
        if Instant::now() >= deadline {
            failed = true;
            cancel_pending_links(device);
            break;
        }
    }
    cancel_guard.0 = None;
    if failed {
        cancel_pending_links(device);
        renderer.core.mark_compact_glyphs_failed();
    } else if !renderer.core.prewarm_compact_glyph_pipeline(device) {
        renderer.core.mark_compact_glyphs_failed();
    }
    Ok(())
}

/// Compiles and links the real WebGL2 `Renderer` for `format` without freezing the browser main
/// thread: uses `KHR_parallel_shader_compile` deferred polling when exposed, or staggered
/// per-stage macrotask warm-up into `GlContext::program_cache` otherwise.
#[cfg(feature = "webgl")]
pub(super) async fn warm_webgl2(
    device: &rune_gpu::Device,
    format: rune_gpu::TextureFormat,
    quitting: &std::sync::atomic::AtomicBool,
) -> WebGlWarm {
    use std::sync::atomic::Ordering;
    use crate::platform::gl_links::{GlLinkEffect, GlLinkEvent, GlLinkState, LinkPhase};
    use crate::time::Instant;

    if !supports_parallel_compile(device) {
        return warm_webgl2_staggered(device, format, quitting).await;
    }
    // Separate shader submission from `request_device` so the browser can paint and handle input.
    super::yield_turn().await;
    if quitting.load(Ordering::Acquire) {
        return WebGlWarm::Aborted;
    }

    let mut seq = crate::machine::Seq::default();
    let mut state = GlLinkState::default();
    let mut renderer: Option<Renderer> = None;

    let first_event = match build_deferred(device, format, false) {
        Ok((built, pending)) => {
            let phase = if built.is_windfoil() {
                LinkPhase::Windfoil
            } else {
                LinkPhase::Classic
            };
            renderer = Some(built);
            GlLinkEvent::Submitted { phase, pending, now: Instant::now() }
        }
        Err(reason) => GlLinkEvent::SubmitFailed {
            phase: LinkPhase::Classic,
            reason,
        },
    };
    let mut effects = state.step(&mut seq, first_event);

    loop {
        let mut next_event = None;
        for effect in effects {
            match effect {
                GlLinkEffect::SchedulePoll { attempt, delay } => {
                    super::sleep_turn(delay).await;
                    if quitting.load(Ordering::Acquire) {
                        next_event = Some(GlLinkEvent::Quit);
                        break;
                    }
                    let outcome = poll_links(device);
                    next_event = Some(GlLinkEvent::PollDue {
                        attempt,
                        now: Instant::now(),
                        outcome,
                    });
                }
                GlLinkEffect::BuildClassic => {
                    let msg = "WebGL2 rejected Windfoil shader; falling back to Classic";
                    web_sys::console::warn_1(&format!("rune: {msg}").into());
                    rune_core::diagnostic::emit(
                        rune_core::diagnostic::DiagnosticSubsystem::Shader,
                        rune_core::diagnostic::DiagnosticSeverity::Degraded,
                        rune_core::diagnostic::DiagnosticCode::ShaderTextFallback,
                        None,
                        msg,
                    );
                    renderer = None;
                    cancel_pending_links(device);
                    if quitting.load(Ordering::Acquire) {
                        next_event = Some(GlLinkEvent::Quit);
                        break;
                    }
                    next_event = Some(match build_deferred(device, format, true) {
                        Ok((mut built, pending)) => {
                            // `try_new_classic` starts in `Uber::Classic` (`Support::Untried`);
                            // mark Windfoil `Unavailable` because deferred linking just rejected
                            // it, preventing later frames with `atlas.outlines.has_records()` from
                            // retrying Windfoil or adopting a cached Windfoil pipeline.
                            built.mark_windfoil_unavailable();
                            renderer = Some(built);
                            GlLinkEvent::Submitted {
                                phase: LinkPhase::Classic,
                                pending,
                                now: Instant::now(),
                            }
                        }
                        Err(reason) => GlLinkEvent::SubmitFailed {
                            phase: LinkPhase::Classic,
                            reason,
                        },
                    });
                }
                GlLinkEffect::Deliver => {
                    let mut ready = renderer.expect("deferred WebGL2 renderer");
                    if let Err(err) = prewarm_compact_glyphs_parallel(device, &mut ready, quitting).await {
                        return match err {
                            Some(reason) => WebGlWarm::Failed(reason),
                            None => WebGlWarm::Aborted,
                        };
                    }
                    // `FillPass` (`R8Unorm`) shares Windfoil's already-linked `(vs, fs)` program
                    // in `GlContext::program_cache` (zero GL compiles).
                    ready.core.prewarm_fill_pipeline(device);
                    if let Err(err) = prewarm_damage_blits_parallel(device, &ready, quitting).await {
                        return match err {
                            Some(reason) => WebGlWarm::Failed(reason),
                            None => WebGlWarm::Aborted,
                        };
                    }
                    crate::marks::mark("web.gpu.warmed");
                    return WebGlWarm::Ready(ready);
                }
                GlLinkEffect::Fail(reason) => {
                    drop(renderer);
                    cancel_pending_links(device);
                    return WebGlWarm::Failed(reason);
                }
                GlLinkEffect::Abort => {
                    drop(renderer);
                    cancel_pending_links(device);
                    return WebGlWarm::Aborted;
                }
            }
        }
        let Some(event) = next_event else {
            drop(renderer);
            cancel_pending_links(device);
            return WebGlWarm::Aborted;
        };
        effects = state.step(&mut seq, event);
    }
}
