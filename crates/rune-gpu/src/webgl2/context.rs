//! Direct WebGL2 instance, adapter, logical device, shared GL context state, error scopes,
//! `WEBGL_debug_renderer_info` probing, and `KHR_parallel_shader_compile` deferred-link polling.

use core::cell::{Cell, RefCell};
use core::fmt;
use core::future::{Ready, ready};
use core::num::NonZeroU64;
use std::collections::HashMap;
use std::rc::Rc;
use std::sync::Arc;

use wasm_bindgen::JsValue;
use web_sys::{
    WebGl2RenderingContext as Gl, WebGlFramebuffer, WebGlProgram, WebGlShader, WebGlSync,
    WebGlUniformLocation, WebGlVertexArrayObject,
};

use crate::error_hub::{ErrorHub, ErrorScopeGuard as HubErrorScopeGuard};
use crate::types::{
    AdapterInfo, AllocatorReport, Backend, Backends, CreateSurfaceError, DeviceDescriptor,
    DeviceKey, DeviceLostReason, Error, ErrorFilter, Features, InstanceDescriptor,
    InternalCounters, Label, Limits, PollError, PollStatus, PollType, PresentationTimestamp,
    RequestAdapterError, RequestAdapterOptions, RequestDeviceError, SurfaceTarget, TextureFormat,
    TextureFormatFeatures, WgslLanguageFeatures,
};
use crate::webgpu::device::UncapturedErrorHandler;
use crate::webgpu::next_device_identity;

use super::pipeline::{GlLinkedBindings, GlStagedProgram, resolve_linked_bindings};
use super::program_cache::{GlProgramCache, GlProgramKey};
use super::resources::{GlQueue, GlQueueInner};
use super::state_cache::GlStateCache;
use super::surface::GlSurface;
use super::{clamp_webgl2_limits, classify_webgl2_renderer, gl_const};

pub(crate) const SRGB_PRESENT_VS: &str = "#version 300 es\n\
    void main() {\n\
        vec2 p = vec2(float((gl_VertexID & 1) << 2) - 1.0, float((gl_VertexID & 2) << 1) - 1.0);\n\
        gl_Position = vec4(p, 0.0, 1.0);\n\
    }\n";

pub(crate) const SRGB_PRESENT_FS: &str = "#version 300 es\n\
    precision highp float;\n\
    precision highp sampler2D;\n\
    uniform sampler2D present_tex;\n\
    uniform float force_opaque;\n\
    out vec4 frag_color;\n\
    vec3 lin_to_srgb(vec3 c) {\n\
        vec3 cl = clamp(c, 0.0, 1.0);\n\
        vec3 lo = cl * 12.92;\n\
        vec3 hi = 1.055 * pow(cl, vec3(1.0 / 2.4)) - 0.055;\n\
        return mix(lo, hi, step(vec3(0.0031308), cl));\n\
    }\n\
    void main() {\n\
        ivec2 sz = textureSize(present_tex, 0);\n\
        ivec2 tc = ivec2(int(gl_FragCoord.x), sz.y - 1 - int(gl_FragCoord.y));\n\
        vec4 lin = texelFetch(present_tex, tc, 0);\n\
        float a = clamp(lin.a, 0.0, 1.0);\n\
        vec3 straight = a > 0.0 ? (lin.rgb / a) : vec3(0.0);\n\
        vec3 srgb_premul = lin_to_srgb(straight) * a;\n\
        frag_color = vec4(srgb_premul, mix(a, 1.0, force_opaque));\n\
    }\n";

/// Shared compiled/linked `WebGlProgram` cached in [`GlContext::program_cache`] by
/// `(vs_hash, fs_hash)` so pipelines sharing GLSL sources (e.g. Windfoil uber across
/// `Rgba8UnormSrgb`, `Rgba8Unorm`, `PlusLighter`, and `FillPass`'s `R8Unorm`, or pre-warmed
/// programs reused by `Renderer::try_new`) never compile or link a shader program twice.
///
/// Holds a cloned `WebGl2RenderingContext` handle (not `Rc<GlContext>`) so there is no reference
/// cycle; `deleted` guards against double `deleteProgram` between `GlContext::destroy_resources`
/// and `Drop`.
pub(crate) struct GlCachedProgram {
    pub(crate) id: u64,
    pub(crate) key: GlProgramKey,
    gl: Gl,
    pub(crate) program: WebGlProgram,
    pub(crate) linked: Rc<RefCell<Option<GlLinkedBindings>>>,
    pub(crate) last_first_instance: Cell<Option<u32>>,
    pub(crate) deleted: Cell<bool>,
}

impl GlCachedProgram {
    pub(crate) fn new(
        id: u64,
        key: GlProgramKey,
        gl: Gl,
        program: WebGlProgram,
        linked: Rc<RefCell<Option<GlLinkedBindings>>>,
    ) -> Rc<Self> {
        Rc::new(Self {
            id,
            key,
            gl,
            program,
            linked,
            last_first_instance: Cell::new(None),
            deleted: Cell::new(false),
        })
    }

    pub(crate) fn delete_once(&self) {
        if !self.deleted.replace(true) {
            self.gl.delete_program(Some(&self.program));
        }
    }
}

impl Drop for GlCachedProgram {
    fn drop(&mut self) {
        self.delete_once();
    }
}

/// Pending `KHR_parallel_shader_compile` program link tracked by [`GlContext`].
pub(crate) struct PendingLink {
    pub(crate) key: GlProgramKey,
    pub(crate) program: WebGlProgram,
    pub(crate) vs_shader: WebGlShader,
    pub(crate) fs_shader: WebGlShader,
    pub(crate) label: String,
    pub(crate) vs_stage: crate::builtin_glsl::ResolvedGlslStage,
    pub(crate) fs_stage: Option<crate::builtin_glsl::ResolvedGlslStage>,
    pub(crate) target_slot: Rc<RefCell<Option<GlLinkedBindings>>>,
}

/// Poll outcome for [`GlCompileFence`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GlFencePoll {
    /// Queued shader compile/link commands have not yet reached the fence.
    Pending,
    /// Queued GPU commands before the fence have completed; `LINK_STATUS` can be read without stalling.
    Signaled,
    /// The WebGL2 context was lost while waiting for the fence.
    ContextLost,
}

/// RAII WebGL2 `WebGlSync` fence created via `fenceSync(SYNC_GPU_COMMANDS_COMPLETE, 0)` +
/// `flush()` to wait asynchronously for queued `compileShader` / `linkProgram` commands to
/// complete in the GPU process / driver before reading back `LINK_STATUS`.
///
/// Dropping deletes the `WebGlSync` handle so page quit, error, or context loss never leaks a
/// GL sync object.
pub struct GlCompileFence {
    ctx: Rc<GlContext>,
    sync: Option<WebGlSync>,
}

impl GlCompileFence {
    pub(crate) fn new(ctx: Rc<GlContext>) -> Option<Self> {
        if ctx.is_lost() {
            return None;
        }
        let sync = ctx.gl.fence_sync(Gl::SYNC_GPU_COMMANDS_COMPLETE, 0)?;
        ctx.gl.flush();
        Some(Self { ctx, sync: Some(sync) })
    }

    #[must_use]
    pub fn poll(&self) -> GlFencePoll {
        if self.ctx.is_lost() {
            return GlFencePoll::ContextLost;
        }
        let Some(sync) = self.sync.as_ref() else {
            return GlFencePoll::Signaled;
        };
        let status = self.ctx.gl.get_sync_parameter(sync, Gl::SYNC_STATUS);
        if status.as_f64() == Some(Gl::SIGNALED as f64) {
            GlFencePoll::Signaled
        } else if self.ctx.is_lost() {
            GlFencePoll::ContextLost
        } else if status.as_f64() == Some(Gl::UNSIGNALED as f64) {
            GlFencePoll::Pending
        } else {
            GlFencePoll::Signaled
        }
    }
}

impl Drop for GlCompileFence {
    fn drop(&mut self) {
        if let Some(sync) = self.sync.take() {
            self.ctx.gl.delete_sync(Some(&sync));
        }
    }
}

/// Pending `on_submitted_work_done` fence synced on `Device::poll()`.
pub(crate) struct PendingFence {
    pub(crate) sync: Option<WebGlSync>,
    pub(crate) callbacks: Vec<Box<dyn FnOnce() + 'static>>,
}

/// Key for cached offscreen framebuffers (monotonic texture/renderbuffer ID + mip + layer).
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub(crate) struct FboKey {
    pub(crate) colors: Vec<(u64, u32, u32)>,
    pub(crate) depth_stencil: Option<(u64, u32, u32)>,
}

/// Shared WebGL2 context state owned by `GlDevice`, `GlQueue`, and resources.
pub(crate) struct GlContext {
    pub(crate) identity: NonZeroU64,
    pub(crate) gl: Gl,
    pub(crate) features: Features,
    pub(crate) limits: Limits,
    pub(crate) info: AdapterInfo,
    pub(crate) error_hub: Arc<ErrorHub>,
    pub(crate) lost: Cell<bool>,
    resources_destroyed: Cell<bool>,
    next_texture_id: Cell<u64>,
    pub(crate) present_checks_remaining: Cell<u8>,
    pub(crate) has_parallel_compile: bool,
    pub(crate) has_color_buffer_float: bool,
    pub(crate) defer_links: Cell<bool>,
    pub(crate) pending_links: RefCell<Vec<PendingLink>>,
    pub(crate) pending_fences: RefCell<Vec<PendingFence>>,
    pub(crate) pending_maps: RefCell<Vec<Box<dyn FnOnce() + 'static>>>,
    pub(crate) masked_vaos: RefCell<Vec<(u32, WebGlVertexArrayObject)>>,
    pub(crate) empty_vao: Option<WebGlVertexArrayObject>,
    pub(crate) temp_read_fbo: Option<WebGlFramebuffer>,
    pub(crate) temp_read_fbo_id: u64,
    pub(crate) temp_draw_fbo: Option<WebGlFramebuffer>,
    pub(crate) temp_draw_fbo_id: u64,
    pub(crate) srgb_present_program: RefCell<Option<WebGlProgram>>,
    pub(crate) srgb_present_opaque_loc: RefCell<Option<WebGlUniformLocation>>,
    pub(crate) program_cache: RefCell<GlProgramCache<Rc<GlCachedProgram>>>,
    pub(crate) fbo_cache: RefCell<HashMap<FboKey, (u64, WebGlFramebuffer)>>,
    pub(crate) state_cache: RefCell<GlStateCache>,
    pub(crate) draw_bufs_single: js_sys::Array,
}

impl std::fmt::Debug for GlContext {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("GlContext")
            .field("identity", &self.identity)
            .field("info", &self.info)
            .field("lost", &self.lost.get())
            .finish()
    }
}

impl GlContext {
    pub(crate) fn new(
        gl: Gl,
        features: Features,
        limits: Limits,
        info: AdapterInfo,
        has_parallel_compile: bool,
        has_color_buffer_float: bool,
    ) -> Rc<Self> {
        let empty_vao = gl.create_vertex_array();
        let temp_read_fbo = gl.create_framebuffer();
        let temp_draw_fbo = gl.create_framebuffer();
        let draw_bufs_single = js_sys::Array::new();
        draw_bufs_single.push(&JsValue::from_f64(f64::from(Gl::COLOR_ATTACHMENT0)));
        Rc::new(Self {
            identity: next_device_identity(),
            gl,
            features,
            limits,
            info,
            error_hub: ErrorHub::new(),
            lost: Cell::new(false),
            resources_destroyed: Cell::new(false),
            next_texture_id: Cell::new(3),
            present_checks_remaining: Cell::new(2),
            has_parallel_compile,
            has_color_buffer_float,
            defer_links: Cell::new(false),
            pending_links: RefCell::new(Vec::new()),
            pending_fences: RefCell::new(Vec::new()),
            pending_maps: RefCell::new(Vec::new()),
            masked_vaos: RefCell::new(Vec::new()),
            empty_vao,
            temp_read_fbo,
            temp_read_fbo_id: 1,
            temp_draw_fbo,
            temp_draw_fbo_id: 2,
            srgb_present_program: RefCell::new(None),
            srgb_present_opaque_loc: RefCell::new(None),
            program_cache: RefCell::new(GlProgramCache::new()),
            fbo_cache: RefCell::new(HashMap::new()),
            state_cache: RefCell::new(GlStateCache::new()),
            draw_bufs_single,
        })
    }

    pub(crate) fn alloc_resource_id(&self) -> u64 {
        let id = self.next_texture_id.get();
        self.next_texture_id.set(id.wrapping_add(1).max(1));
        id
    }

    pub(crate) fn alloc_texture_id(&self) -> u64 {
        self.alloc_resource_id()
    }

    pub(crate) fn is_lost(&self) -> bool {
        self.lost.get() || self.gl.is_context_lost()
    }

    /// Drains any pending WebGL2 error codes and reports them through [`ErrorHub`].
    /// Used at handover / work-done barriers so broken drivers fail handover cleanly instead of
    /// flipping onto a blank canvas, with zero per-frame cost once handover completes.
    pub(crate) fn check_gl_errors(&self, stage: &str) {
        if self.is_lost() {
            return;
        }
        for _ in 0..8 {
            let err = self.gl.get_error();
            if err == Gl::NO_ERROR || err == Gl::CONTEXT_LOST_WEBGL {
                break;
            }
            let name = match err {
                Gl::INVALID_ENUM => "INVALID_ENUM",
                Gl::INVALID_VALUE => "INVALID_VALUE",
                Gl::INVALID_OPERATION => "INVALID_OPERATION",
                Gl::INVALID_FRAMEBUFFER_OPERATION => "INVALID_FRAMEBUFFER_OPERATION",
                Gl::OUT_OF_MEMORY => "OUT_OF_MEMORY",
                _ => "UNKNOWN",
            };
            let msg = format!("WebGL2 GL error {name} (0x{err:x}) during {stage}");
            if err == Gl::OUT_OF_MEMORY {
                self.error_hub.report_oom(msg);
            } else {
                self.error_hub.report_internal(msg);
            }
        }
    }

    pub(crate) fn drain_fences_and_maps(&self) {
        let maps = core::mem::take(&mut *self.pending_maps.borrow_mut());
        for cb in maps {
            cb();
        }
        let mut ready_cbs: Vec<Box<dyn FnOnce() + 'static>> = Vec::new();
        {
            let mut fences = self.pending_fences.borrow_mut();
            let lost = self.is_lost();
            let mut idx = 0usize;
            while idx < fences.len() {
                let done = if lost {
                    true
                } else if let Some(sync) = &fences[idx].sync {
                    let status = self.gl.get_sync_parameter(sync, Gl::SYNC_STATUS);
                    status.as_f64() == Some(Gl::SIGNALED as f64)
                } else {
                    true
                };
                if done {
                    let entry = fences.remove(idx);
                    if let Some(sync) = entry.sync {
                        self.gl.delete_sync(Some(&sync));
                    }
                    ready_cbs.extend(entry.callbacks);
                } else {
                    idx += 1;
                }
            }
        }
        for cb in ready_cbs {
            cb();
        }
    }

    /// Drops all unfinished deferred links, deleting their VS/FS shader handles and removing
    /// their unlinked `WebGlProgram` entries from `program_cache` so `GlCachedProgram::drop`
    /// frees the GL program handle immediately.
    pub(crate) fn cancel_pending_links(&self) {
        let dropped = core::mem::take(&mut *self.pending_links.borrow_mut());
        for p in dropped {
            self.gl.delete_shader(Some(&p.vs_shader));
            self.gl.delete_shader(Some(&p.fs_shader));
            self.program_cache
                .borrow_mut()
                .remove_if(&p.key, |cached| cached.program == p.program);
        }
    }

    pub(crate) fn poll_deferred_links(&self) -> (usize, Option<String>, bool) {
        if self.is_lost() {
            self.cancel_pending_links();
            return (0, None, true);
        }
        let mut remaining = Vec::new();
        let mut first_error: Option<String> = None;
        let items = core::mem::take(&mut *self.pending_links.borrow_mut());
        for item in items {
            let done = self
                .gl
                .get_program_parameter(&item.program, gl_const::COMPLETION_STATUS_KHR)
                .as_bool()
                .unwrap_or(true);
            if !done {
                remaining.push(item);
                continue;
            }
            match finalize_program_link(
                &self.gl,
                &item.program,
                &item.vs_shader,
                &item.fs_shader,
                &item.label,
                item.vs_stage,
                item.fs_stage,
            ) {
                Ok(bindings) => {
                    self.state_cache.borrow_mut().note_program_unbound();
                    *item.target_slot.borrow_mut() = Some(bindings);
                }
                Err(err) => {
                    self.program_cache
                        .borrow_mut()
                        .remove_if(&item.key, |cached| cached.program == item.program);
                    if first_error.is_none() {
                        first_error = Some(err);
                    }
                }
            }
        }
        let pending_count = remaining.len();
        *self.pending_links.borrow_mut() = remaining;
        (pending_count, first_error, self.is_lost())
    }

    /// Synchronously finalizes a deferred link for `program` if it is still queued in
    /// `pending_links`, reporting any link error through [`ErrorHub`].
    pub(crate) fn force_finalize_pending_link(&self, program: &WebGlProgram) {
        let mut pending = self.pending_links.borrow_mut();
        let Some(pos) = pending.iter().position(|p| p.program == *program) else {
            return;
        };
        let item = pending.swap_remove(pos);
        drop(pending);
        if self.is_lost() {
            self.gl.delete_shader(Some(&item.vs_shader));
            self.gl.delete_shader(Some(&item.fs_shader));
            return;
        }
        match finalize_program_link(
            &self.gl,
            &item.program,
            &item.vs_shader,
            &item.fs_shader,
            &item.label,
            item.vs_stage,
            item.fs_stage,
        ) {
            Ok(bindings) => {
                self.state_cache.borrow_mut().note_program_unbound();
                *item.target_slot.borrow_mut() = Some(bindings);
            }
            Err(err) => {
                self.program_cache
                    .borrow_mut()
                    .remove_if(&item.key, |cached| cached.program == item.program);
                self.error_hub.report_internal(err);
            }
        }
    }

    pub(crate) fn install_srgb_present_program(
        &self,
        prog: WebGlProgram,
    ) -> (WebGlProgram, Option<WebGlUniformLocation>) {
        if let Some(loc) = self.gl.get_uniform_location(&prog, "present_tex") {
            self.gl.use_program(Some(&prog));
            self.gl.uniform1i(Some(&loc), 0);
            self.gl.use_program(None);
            self.state_cache.borrow_mut().note_program_unbound();
        }
        let opaque_loc = self.gl.get_uniform_location(&prog, "force_opaque");
        if let Some(old) = self.srgb_present_program.borrow_mut().replace(prog.clone()) {
            self.gl.delete_program(Some(&old));
        }
        *self.srgb_present_opaque_loc.borrow_mut() = opaque_loc.clone();
        (prog, opaque_loc)
    }

    pub(crate) fn ensure_srgb_present_program(
        &self,
    ) -> Option<(WebGlProgram, Option<WebGlUniformLocation>)> {
        if let Some(prog) = self.srgb_present_program.borrow().as_ref() {
            return Some((prog.clone(), self.srgb_present_opaque_loc.borrow().clone()));
        }
        let prog = match compile_simple_program(&self.gl, SRGB_PRESENT_VS, SRGB_PRESENT_FS) {
            Ok(p) => p,
            Err(err) => {
                self.error_hub
                    .report_internal(format!("WebGL2 srgb_present shader failed: {err}"));
                return None;
            }
        };
        Some(self.install_srgb_present_program(prog))
    }

    pub(crate) fn destroy_resources(&self) {
        if self.resources_destroyed.replace(true) {
            return;
        }
        self.lost.set(true);
        self.drain_fences_and_maps();
        for p in core::mem::take(&mut *self.pending_links.borrow_mut()) {
            self.gl.delete_shader(Some(&p.vs_shader));
            self.gl.delete_shader(Some(&p.fs_shader));
        }
        for (_, cached) in self.program_cache.borrow_mut().drain() {
            cached.delete_once();
        }
        self.state_cache.borrow_mut().reset_all();
        for (_, (_, fbo)) in self.fbo_cache.borrow_mut().drain() {
            self.gl.delete_framebuffer(Some(&fbo));
        }
        *self.srgb_present_opaque_loc.borrow_mut() = None;
        if let Some(prog) = self.srgb_present_program.borrow_mut().take() {
            self.gl.delete_program(Some(&prog));
        }
        if let Some(fbo) = &self.temp_read_fbo {
            self.gl.delete_framebuffer(Some(fbo));
        }
        if let Some(fbo) = &self.temp_draw_fbo {
            self.gl.delete_framebuffer(Some(fbo));
        }
        for (_, vao) in self.masked_vaos.borrow_mut().drain(..) {
            self.gl.delete_vertex_array(Some(&vao));
        }
        if let Some(vao) = &self.empty_vao {
            self.gl.delete_vertex_array(Some(vao));
        }
    }
}

impl Drop for GlContext {
    fn drop(&mut self) {
        self.destroy_resources();
    }
}

pub(crate) fn compile_simple_program(gl: &Gl, vs_src: &str, fs_src: &str) -> Result<WebGlProgram, String> {
    let vs = gl.create_shader(Gl::VERTEX_SHADER).ok_or("create_shader(VS) returned null")?;
    gl.shader_source(&vs, vs_src);
    gl.compile_shader(&vs);
    let fs = gl.create_shader(Gl::FRAGMENT_SHADER).ok_or("create_shader(FS) returned null")?;
    gl.shader_source(&fs, fs_src);
    gl.compile_shader(&fs);
    let prog = gl.create_program().ok_or("create_program returned null")?;
    gl.attach_shader(&prog, &vs);
    gl.attach_shader(&prog, &fs);
    gl.link_program(&prog);
    let ok = gl.get_program_parameter(&prog, Gl::LINK_STATUS).as_bool().unwrap_or(false);
    let err = if ok {
        None
    } else {
        let plog = gl.get_program_info_log(&prog).unwrap_or_default();
        let vlog = gl.get_shader_info_log(&vs).unwrap_or_default();
        let flog = gl.get_shader_info_log(&fs).unwrap_or_default();
        Some(format!("link failed: {plog}; vs: {vlog}; fs: {flog}"))
    };
    gl.detach_shader(&prog, &vs);
    gl.detach_shader(&prog, &fs);
    gl.delete_shader(Some(&vs));
    gl.delete_shader(Some(&fs));
    if let Some(msg) = err {
        gl.delete_program(Some(&prog));
        return Err(msg);
    }
    Ok(prog)
}

pub(crate) fn finalize_program_link(
    gl: &Gl,
    program: &WebGlProgram,
    vs_shader: &WebGlShader,
    fs_shader: &WebGlShader,
    label: &str,
    vs_stage: crate::builtin_glsl::ResolvedGlslStage,
    fs_stage: Option<crate::builtin_glsl::ResolvedGlslStage>,
) -> Result<GlLinkedBindings, String> {
    let linked = gl
        .get_program_parameter(program, Gl::LINK_STATUS)
        .as_bool()
        .unwrap_or(false);
    let err = if linked {
        None
    } else {
        let plog = gl.get_program_info_log(program).unwrap_or_default();
        let vlog = gl.get_shader_info_log(vs_shader).unwrap_or_default();
        let flog = gl.get_shader_info_log(fs_shader).unwrap_or_default();
        Some(format!(
            "WebGL2 shader program `{label}` link failed: {plog} (vs: {vlog}; fs: {flog})"
        ))
    };
    gl.detach_shader(program, vs_shader);
    gl.detach_shader(program, fs_shader);
    gl.delete_shader(Some(vs_shader));
    gl.delete_shader(Some(fs_shader));
    if let Some(msg) = err {
        return Err(msg);
    }
    Ok(resolve_linked_bindings(gl, program, vs_stage, fs_stage))
}

fn gl_param_u32(gl: &Gl, pname: u32, fallback: u32) -> u32 {
    gl.get_parameter(pname)
        .ok()
        .and_then(|v| v.as_f64())
        .filter(|&x| x.is_finite() && x >= 0.0)
        .map_or(fallback, |x| x as u32)
}

fn gl_param_string(gl: &Gl, pname: u32) -> String {
    gl.get_parameter(pname)
        .ok()
        .and_then(|v| v.as_string())
        .unwrap_or_default()
}

pub(crate) fn probe_gl_adapter(gl: &Gl) -> (AdapterInfo, Limits, Features, bool, bool) {
    let has_debug_info = gl.get_extension("WEBGL_debug_renderer_info").ok().flatten().is_some();
    let (renderer, vendor) = if has_debug_info {
        let r = gl_param_string(gl, gl_const::UNMASKED_RENDERER_WEBGL);
        let v = gl_param_string(gl, gl_const::UNMASKED_VENDOR_WEBGL);
        if r.is_empty() {
            (gl_param_string(gl, Gl::RENDERER), gl_param_string(gl, Gl::VENDOR))
        } else {
            (r, v)
        }
    } else {
        (gl_param_string(gl, Gl::RENDERER), gl_param_string(gl, Gl::VENDOR))
    };
    let version = gl_param_string(gl, Gl::VERSION);
    let device_type = classify_webgl2_renderer(&renderer, &vendor);

    let mut info = AdapterInfo::new(device_type, Backend::Gl);
    info.name = if renderer.is_empty() { "WebGL2".into() } else { renderer };
    info.driver = vendor;
    info.driver_info = version;

    let max_tex_2d = gl_param_u32(gl, Gl::MAX_TEXTURE_SIZE, 4096);
    let max_tex_3d = gl_param_u32(gl, Gl::MAX_3D_TEXTURE_SIZE, 256);
    let max_array_layers = gl_param_u32(gl, Gl::MAX_ARRAY_TEXTURE_LAYERS, 256);
    let max_ubo_size = u64::from(gl_param_u32(gl, Gl::MAX_UNIFORM_BLOCK_SIZE, 16384));
    let max_ubo_bindings = gl_param_u32(gl, Gl::MAX_UNIFORM_BUFFER_BINDINGS, 12)
        .min(gl_param_u32(gl, Gl::MAX_VERTEX_UNIFORM_BLOCKS, 12))
        .min(gl_param_u32(gl, Gl::MAX_FRAGMENT_UNIFORM_BLOCKS, 12));
    let min_ubo_align = gl_param_u32(gl, Gl::UNIFORM_BUFFER_OFFSET_ALIGNMENT, 256);
    let max_vertex_attribs = gl_param_u32(gl, Gl::MAX_VERTEX_ATTRIBS, 16);
    let max_color_attachments = gl_param_u32(gl, Gl::MAX_COLOR_ATTACHMENTS, 4)
        .min(gl_param_u32(gl, Gl::MAX_DRAW_BUFFERS, 4));
    let max_tex_units = gl_param_u32(gl, Gl::MAX_TEXTURE_IMAGE_UNITS, 16);

    let limits = clamp_webgl2_limits(
        max_tex_2d,
        max_tex_3d,
        max_array_layers,
        max_ubo_size,
        max_ubo_bindings,
        min_ubo_align,
        max_vertex_attribs,
        max_color_attachments,
        max_tex_units,
    );

    let has_parallel_compile = gl
        .get_extension("KHR_parallel_shader_compile")
        .ok()
        .flatten()
        .is_some();
    let has_color_buffer_float = gl
        .get_extension("EXT_color_buffer_float")
        .ok()
        .flatten()
        .is_some();
    let _ = gl.get_extension("OES_texture_float_linear");

    // Deliberately omit DUAL_SOURCE_BLENDING (grayscale glyph pipelines on WebGL2) and
    // BC/ASTC compressed formats (not implemented in `texture_format_to_gl`).
    let features = Features::empty();

    (info, limits, features, has_parallel_compile, has_color_buffer_float)
}

/// Direct WebGL2 instance.
#[derive(Clone, Debug)]
pub struct GlInstance {
    id: DeviceKey,
}

impl PartialEq for GlInstance {
    fn eq(&self, other: &Self) -> bool {
        self.id == other.id
    }
}
impl Eq for GlInstance {}

impl GlInstance {
    #[must_use]
    pub fn new(_desc: InstanceDescriptor) -> Self {
        Self { id: DeviceKey::next() }
    }

    pub fn create_surface<'window>(
        &self,
        target: SurfaceTarget<'window>,
    ) -> Result<GlSurface<'window>, CreateSurfaceError> {
        GlSurface::from_target(target)
    }

    pub fn request_adapter(
        &self,
        options: &RequestAdapterOptions<&GlSurface<'_>>,
    ) -> Ready<Result<GlAdapter, RequestAdapterError>> {
        let Some(surface) = options.compatible_surface else {
            return ready(Err(RequestAdapterError::NotFound {
                active_backends: Backends::GL,
                requested_backends: Backends::GL,
                supported_backends: Backends::GL,
                no_fallback_backends: Backends::empty(),
                no_adapter_backends: Backends::GL,
                incompatible_surface_backends: Backends::empty(),
            }));
        };
        let gl = surface.gl().clone();
        if gl.is_context_lost() {
            return ready(Err(RequestAdapterError::NotFound {
                active_backends: Backends::GL,
                requested_backends: Backends::GL,
                supported_backends: Backends::GL,
                no_fallback_backends: Backends::empty(),
                no_adapter_backends: Backends::GL,
                incompatible_surface_backends: Backends::empty(),
            }));
        }
        let (info, limits, features, has_parallel_compile, has_color_buffer_float) =
            probe_gl_adapter(&gl);
        ready(Ok(GlAdapter {
            gl,
            info,
            limits,
            features,
            has_parallel_compile,
            has_color_buffer_float,
        }))
    }

    #[must_use]
    pub fn wgsl_language_features(&self) -> WgslLanguageFeatures {
        WgslLanguageFeatures::empty()
    }

    pub fn enumerate_adapters(&self, _backends: Backends) -> Ready<Vec<GlAdapter>> {
        ready(Vec::new())
    }

    #[must_use]
    pub fn poll_all(&self, _force_wait: bool) -> bool {
        true
    }
}

/// Direct WebGL2 adapter bound to a canvas's `WebGl2RenderingContext`.
#[derive(Clone, Debug)]
pub struct GlAdapter {
    gl: Gl,
    info: AdapterInfo,
    limits: Limits,
    features: Features,
    has_parallel_compile: bool,
    has_color_buffer_float: bool,
}

impl GlAdapter {
    #[must_use] pub fn features(&self) -> Features { self.features }
    #[must_use] pub fn limits(&self) -> Limits { self.limits.clone() }
    #[must_use] pub fn get_info(&self) -> AdapterInfo { self.info.clone() }
    #[must_use] pub fn get_texture_format_features(&self, format: TextureFormat) -> TextureFormatFeatures {
        format.guaranteed_format_features(self.features)
    }
    #[must_use] pub fn get_presentation_timestamp(&self) -> PresentationTimestamp {
        PresentationTimestamp::INVALID_TIMESTAMP
    }
    #[must_use] pub fn is_surface_supported(&self, _surface: &GlSurface<'_>) -> bool {
        !self.gl.is_context_lost()
    }

    pub fn request_device(
        &self,
        desc: &DeviceDescriptor<Label<'_>>,
    ) -> Ready<Result<(GlDevice, GlQueue), RequestDeviceError>> {
        let unsupported = desc.required_features - self.features;
        if !unsupported.is_empty() {
            return ready(Err(RequestDeviceError::from_message(format!(
                "WebGL2 adapter does not support required features: {unsupported:?}"
            ))));
        }
        let granted_limits = self.limits.clone();
        let ctx = GlContext::new(
            self.gl.clone(),
            desc.required_features,
            granted_limits,
            self.info.clone(),
            self.has_parallel_compile,
            self.has_color_buffer_float,
        );
        let queue = GlQueue::new(GlQueueInner::new(Rc::clone(&ctx)));
        let device = GlDevice {
            ctx,
            queue: queue.clone(),
            mipmap_cache: Rc::default(),
        };
        ready(Ok((device, queue)))
    }
}

/// Direct WebGL2 logical device.
#[derive(Clone)]
pub struct GlDevice {
    pub(crate) ctx: Rc<GlContext>,
    #[allow(dead_code)]
    pub(crate) queue: GlQueue,
    mipmap_cache: Rc<crate::mipmap::DeviceMipmapCache>,
}

impl fmt::Debug for GlDevice {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlDevice")
            .field("identity", &self.ctx.identity)
            .field("lost", &self.is_lost())
            .finish()
    }
}

impl PartialEq for GlDevice {
    fn eq(&self, other: &Self) -> bool {
        self.ctx.identity == other.ctx.identity
    }
}
impl Eq for GlDevice {}

impl core::hash::Hash for GlDevice {
    fn hash<H: core::hash::Hasher>(&self, state: &mut H) {
        self.ctx.identity.hash(state);
    }
}

impl GlDevice {
    #[inline] #[must_use] pub fn identity(&self) -> NonZeroU64 { self.ctx.identity }
    #[inline] #[must_use] pub fn key(&self) -> DeviceKey { DeviceKey(self.ctx.identity) }
    #[inline] pub(crate) fn mipmap_cache(&self) -> &crate::mipmap::DeviceMipmapCache { &self.mipmap_cache }
    #[inline] #[must_use] pub fn is_lost(&self) -> bool { self.ctx.is_lost() }
    #[inline] #[must_use] pub fn error_gen(&self) -> u64 { self.ctx.error_hub.error_gen() }
    #[must_use] pub fn features(&self) -> Features { self.ctx.features }
    #[must_use] pub fn limits(&self) -> Limits { self.ctx.limits.clone() }
    #[must_use] pub fn adapter_info(&self) -> AdapterInfo { self.ctx.info.clone() }

    pub fn on_uncaptured_error(&self, handler: Arc<dyn UncapturedErrorHandler>) {
        self.ctx
            .error_hub
            .on_uncaptured_error(Arc::new(move |err| handler(err)));
    }

    pub fn set_device_lost_callback(
        &self,
        callback: impl FnOnce(DeviceLostReason, String) + 'static,
    ) {
        self.ctx.error_hub.set_device_lost_callback(Box::new(callback));
    }

    pub fn push_error_scope(&self, filter: ErrorFilter) -> GlErrorScopeGuard {
        GlErrorScopeGuard {
            guard: self.ctx.error_hub.push_error_scope(filter),
        }
    }

    pub fn poll(&self, _poll_type: PollType) -> Result<PollStatus, PollError> {
        self.ctx.drain_fences_and_maps();
        self.ctx.error_hub.fire_pending_destroy_on_poll();
        if self.ctx.pending_fences.borrow().is_empty() && self.ctx.pending_maps.borrow().is_empty() {
            Ok(PollStatus::QueueEmpty)
        } else {
            Ok(PollStatus::Poll)
        }
    }

    pub fn destroy(&self) {
        self.mipmap_cache.destroy();
        self.ctx.destroy_resources();
        self.ctx.error_hub.destroy();
    }

    #[must_use] pub fn get_internal_counters(&self) -> InternalCounters { InternalCounters::default() }
    #[must_use] pub fn generate_allocator_report(&self) -> Option<AllocatorReport> { None }

    /// `KHR_parallel_shader_compile` deferred-linking hooks for `platform::web::pipelines::warm_webgl2`.
    #[must_use] pub fn parallel_compile_supported(&self) -> bool { self.ctx.has_parallel_compile }
    pub fn set_defer_links(&self, defer: bool) { self.ctx.defer_links.set(defer); }
    #[must_use] pub fn pending_links(&self) -> usize { self.ctx.pending_links.borrow().len() }
    pub fn cancel_pending_links(&self) { self.ctx.cancel_pending_links(); }
    #[must_use] pub fn poll_links(&self) -> (usize, Option<String>, bool) { self.ctx.poll_deferred_links() }

    /// Prepares a single built-in GLSL ES 3.00 shader program for staggered per-turn compilation
    /// and caching in `GlContext::program_cache`. Returns `Ok(None)` when already cached.
    pub fn stage_program(
        &self,
        label: &str,
        vs_wgsl: &str,
        vs_entry: &str,
        fs_wgsl: &str,
        fs_entry: &str,
    ) -> Result<Option<GlStagedProgram>, String> {
        GlStagedProgram::from_builtin_wgsl(
            Rc::clone(&self.ctx),
            label,
            vs_wgsl,
            vs_entry,
            fs_wgsl,
            fs_entry,
        )
    }

    /// Prepares the built-in `srgb_present` WebGL2 blit shader for staggered per-turn compilation.
    /// Returns `None` when already resident in `GlContext`.
    #[must_use]
    pub fn stage_srgb_present(&self) -> Option<GlStagedProgram> {
        GlStagedProgram::srgb_present(Rc::clone(&self.ctx))
    }

    /// Creates an RAII `SYNC_GPU_COMMANDS_COMPLETE` fence and calls `gl.flush()` so callers can
    /// poll `SYNC_STATUS` until queued `compileShader` / `linkProgram` commands finish before
    /// reading back `LINK_STATUS`.
    #[must_use]
    pub fn create_compile_fence(&self) -> Option<GlCompileFence> {
        GlCompileFence::new(Rc::clone(&self.ctx))
    }

    #[must_use]
    pub fn import_external_texture_js(
        &self,
        _source: &JsValue,
        _color_space: crate::types::PredefinedColorSpace,
        _label: Label<'_>,
    ) -> super::resources::GlExternalTexture {
        self.ctx
            .error_hub
            .report_validation("WebGL2 does not support GPUExternalTexture; use copy_external_image_to_texture");
        super::resources::GlExternalTexture
    }
}

/// Synchronous `ErrorHub`-backed error scope guard for WebGL2.
pub struct GlErrorScopeGuard {
    guard: HubErrorScopeGuard,
}

impl GlErrorScopeGuard {
    pub fn pop(self) -> Ready<Option<Error>> {
        self.guard.pop()
    }
}
