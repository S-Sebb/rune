//! Precompiled offline GLSL ES 3.00 (WebGL2) shader archive reader and registry.
//!
//! Built-in shaders across `rune-render-core`, `rune-render-fx`, and `rune-gpu` are precompiled
//! offline by `tools/shader-precompile --glsl` into UTF-8 `.glsl` archives paired with sorted
//! lookup tables and Naga reflection metadata (`glsl_table.rs`):
//! - Flat core (`builtin_flat_webgl2.glsl`): minimal always-linked flat shaders (`rect_fast` and
//!   `glyph_compact_unfaded`), embedded in `rune-gpu` on `wasm32` when `feature = "webgl"` is on.
//! - Uber (`uber_webgl2.glsl`): full uber (classic, Windfoil), compact gray glyph, fast image,
//!   opaque rect, fast shadow, and blit/clear/alpha shaders, registered lazily via
//!   [`register_uber_glsl_library`] so flat-only builds dead-strip them under LTO.
//! - Effects (`effects_webgl2.glsl`): offscreen layer-effects, backdrop-blur, `layer_blur`
//!   override specializations, and mipmap shaders, registered lazily via
//!   [`register_effects_glsl_library`] so flat-frame apps (`gm_web`) dead-strip them under LTO.
//!
//! Zero runtime `naga` or `wgsl-compiler` is linked into `wasm32` binaries.

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
use std::sync::OnceLock;
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
use std::sync::atomic::{AtomicUsize, Ordering};

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
use rune_core::sync::RwLock;

pub use crate::shader_hash::{
    archive_blake3_hex, parse_prebuilt_blake3, short_hash, source_hash, variant_key,
};

#[cfg(any(all(target_arch = "wasm32", feature = "webgl"), test))]
#[path = "glsl_table.rs"]
pub(crate) mod glsl_table;

/// Shader stage discriminant in [`BuiltinGlslStage`].
pub const GLSL_STAGE_VERTEX: u8 = 0;
/// Fragment shader stage discriminant in [`BuiltinGlslStage`].
pub const GLSL_STAGE_FRAGMENT: u8 = 1;

/// One uniform buffer binding in a precompiled GLSL ES 3.00 shader stage.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GlslUniformBinding {
    pub group: u8,
    pub binding: u8,
    /// Exact GLSL interface block name for `gl.getUniformBlockIndex(program, block_name)`.
    pub block_name: &'static str,
}

/// One texture (+ optional sampler) uniform in a precompiled GLSL ES 3.00 shader stage.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GlslTextureBinding {
    pub tex_group: u8,
    pub tex_binding: u8,
    /// `u8::MAX` when sampled without a sampler (`texelFetch` / `textureLoad`).
    pub samp_group: u8,
    /// `u8::MAX` when sampled without a sampler.
    pub samp_binding: u8,
    /// Exact GLSL sampler uniform name for `gl.getUniformLocation(program, uniform_name)`.
    pub uniform_name: &'static str,
}

/// Deduplicated GLSL ES 3.00 stage payload + Naga reflection metadata.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BuiltinGlslStage {
    /// `0` = vertex, `1` = fragment.
    pub stage: u8,
    /// Byte offset into the bucket's UTF-8 `.glsl` archive.
    pub source_offset: u32,
    /// Byte length of the GLSL ES 3.00 source string.
    pub source_len: u32,
    /// Uniform buffer blocks declared by this stage.
    pub uniforms: &'static [GlslUniformBinding],
    /// Texture (+ optional sampler) uniforms declared by this stage.
    pub textures: &'static [GlslTextureBinding],
    /// Bitmask of vertex attribute `layout(location = N)` inputs (0 for fragment stages).
    pub vertex_attr_mask: u32,
    /// Whether this stage declares `uniform uint naga_vs_first_instance;`.
    pub uses_first_instance: bool,
}

/// Sorted lookup entry mapping `"<32-hex>[|K=V,...]:<entry_point>"` to a [`BuiltinGlslStage`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BuiltinGlslEntry {
    pub key: &'static str,
    pub stage_index: u16,
}

/// Resolved GLSL ES 3.00 stage returned by [`lookup_builtin_glsl`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ResolvedGlslStage {
    pub stage: u8,
    pub source: &'static str,
    pub uniforms: &'static [GlslUniformBinding],
    pub textures: &'static [GlslTextureBinding],
    pub vertex_attr_mask: u32,
    pub uses_first_instance: bool,
}

#[cfg(any(all(target_arch = "wasm32", feature = "webgl"), test))]
static FLAT_CORE_ARCHIVE: &str = include_str!("shaders/builtin_flat_webgl2.glsl");

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
#[derive(Clone, Copy)]
struct RegisteredGlslLibrary {
    archive: &'static str,
    stages: &'static [BuiltinGlslStage],
    entries: &'static [BuiltinGlslEntry],
}

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
static EXTRA_COUNT: AtomicUsize = AtomicUsize::new(0);
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
static EXTRA_LIBRARIES: RwLock<Vec<RegisteredGlslLibrary>> = RwLock::new(Vec::new());
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
static MISSES: AtomicUsize = AtomicUsize::new(0);

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
fn slice_stage(
    archive: &'static str,
    stages: &'static [BuiltinGlslStage],
    stage_index: u16,
) -> Option<ResolvedGlslStage> {
    let st = stages.get(stage_index as usize)?;
    let start = st.source_offset as usize;
    let end = start.checked_add(st.source_len as usize)?;
    let source = archive.get(start..end)?;
    Some(ResolvedGlslStage {
        stage: st.stage,
        source,
        uniforms: st.uniforms,
        textures: st.textures,
        vertex_attr_mask: st.vertex_attr_mask,
        uses_first_instance: st.uses_first_instance,
    })
}

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
fn find_in_table(
    archive: &'static str,
    stages: &'static [BuiltinGlslStage],
    entries: &'static [BuiltinGlslEntry],
    key: &str,
) -> Option<ResolvedGlslStage> {
    let idx = entries.binary_search_by(|e| e.key.cmp(key)).ok()?;
    slice_stage(archive, stages, entries[idx].stage_index)
}

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
fn find_by_prefix_and_stage(
    archive: &'static str,
    stages: &'static [BuiltinGlslStage],
    entries: &'static [BuiltinGlslEntry],
    prefix: &str,
    stage: u8,
) -> Option<ResolvedGlslStage> {
    let start = entries.partition_point(|e| e.key < prefix);
    for entry in &entries[start..] {
        if !entry.key.starts_with(prefix) {
            break;
        }
        if let Some(resolved) = slice_stage(archive, stages, entry.stage_index)
            && resolved.stage == stage
        {
            return Some(resolved);
        }
    }
    None
}

/// Registers a crate-local precompiled GLSL ES 3.00 archive and its sorted lookup table.
/// Idempotent when called repeatedly with the same static slices.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
pub fn register_builtin_glsl_library(
    archive: &'static str,
    stages: &'static [BuiltinGlslStage],
    entries: &'static [BuiltinGlslEntry],
) {
    if archive.is_empty() || stages.is_empty() || entries.is_empty() {
        return;
    }
    let mut libs = EXTRA_LIBRARIES.write();
    if libs.iter().any(|existing| {
        std::ptr::eq(existing.archive.as_ptr(), archive.as_ptr())
            && std::ptr::eq(existing.entries.as_ptr(), entries.as_ptr())
    }) {
        return;
    }
    libs.push(RegisteredGlslLibrary {
        archive,
        stages,
        entries,
    });
    EXTRA_COUNT.store(libs.len(), Ordering::Release);
}

/// Lazily registers Rune's precompiled uber, compact glyph, and blit/clear GLSL ES 3.00 archive.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
#[inline]
pub fn register_uber_glsl_library() {
    #[cfg(all(
        any(all(target_arch = "wasm32", feature = "webgl"), test),
        any(feature = "uber-shaders", test),
    ))]
    {
        static UBER_ARCHIVE: &str = include_str!("shaders/uber_webgl2.glsl");
        static REGISTERED: OnceLock<()> = OnceLock::new();
        REGISTERED.get_or_init(|| {
            register_builtin_glsl_library(
                UBER_ARCHIVE,
                glsl_table::UBER_STAGES,
                glsl_table::UBER_ENTRIES,
            );
        });
    }
}

/// Lazily registers Rune's precompiled offscreen layer-effects, backdrop-blur, and mipmap
/// GLSL ES 3.00 archive.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
#[inline]
pub fn register_effects_glsl_library() {
    #[cfg(all(
        any(all(target_arch = "wasm32", feature = "webgl"), test),
        any(feature = "effects-shaders", test),
    ))]
    {
        static EFFECTS_ARCHIVE: &str = include_str!("shaders/effects_webgl2.glsl");
        static REGISTERED: OnceLock<()> = OnceLock::new();
        REGISTERED.get_or_init(|| {
            register_builtin_glsl_library(
                EFFECTS_ARCHIVE,
                glsl_table::EFFECTS_STAGES,
                glsl_table::EFFECTS_ENTRIES,
            );
        });
    }
}

/// Looks up a precompiled GLSL ES 3.00 stage by exact key `"<32-hex>[|K=V,...]:<entry>"`.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
pub fn lookup_builtin_glsl_key(key: &str) -> Option<ResolvedGlslStage> {
    #[cfg(any(all(target_arch = "wasm32", feature = "webgl"), test))]
    if let Some(st) = find_in_table(
        FLAT_CORE_ARCHIVE,
        glsl_table::FLAT_STAGES,
        glsl_table::FLAT_ENTRIES,
        key,
    ) {
        return Some(st);
    }
    if EXTRA_COUNT.load(Ordering::Acquire) == 0 {
        MISSES.fetch_add(1, Ordering::Relaxed);
        return None;
    }
    let libs = EXTRA_LIBRARIES.read();
    for lib in libs.iter() {
        if let Some(st) = find_in_table(lib.archive, lib.stages, lib.entries, key) {
            return Some(st);
        }
    }
    MISSES.fetch_add(1, Ordering::Relaxed);
    None
}

/// Looks up a precompiled GLSL ES 3.00 stage by WGSL BLAKE3 `hash`, `stage` (`0` vertex / `1`
/// fragment), optional `entry_point`, and override `constants`.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
pub fn lookup_builtin_glsl_by_hash(
    hash: &rune_core::blake3::Hash,
    stage: u8,
    entry_point: Option<&str>,
    constants: &[(&str, f64)],
) -> Option<ResolvedGlslStage> {
    let base = variant_key(hash, constants);
    if let Some(ep) = entry_point {
        let mut full_key = String::with_capacity(base.len() + 1 + ep.len());
        full_key.push_str(&base);
        full_key.push(':');
        full_key.push_str(ep);
        return lookup_builtin_glsl_key(&full_key);
    }
    let mut prefix = String::with_capacity(base.len() + 1);
    prefix.push_str(&base);
    prefix.push(':');
    #[cfg(any(all(target_arch = "wasm32", feature = "webgl"), test))]
    if let Some(st) = find_by_prefix_and_stage(
        FLAT_CORE_ARCHIVE,
        glsl_table::FLAT_STAGES,
        glsl_table::FLAT_ENTRIES,
        &prefix,
        stage,
    ) {
        return Some(st);
    }
    if EXTRA_COUNT.load(Ordering::Acquire) == 0 {
        MISSES.fetch_add(1, Ordering::Relaxed);
        return None;
    }
    let libs = EXTRA_LIBRARIES.read();
    for lib in libs.iter() {
        if let Some(st) =
            find_by_prefix_and_stage(lib.archive, lib.stages, lib.entries, &prefix, stage)
        {
            return Some(st);
        }
    }
    MISSES.fetch_add(1, Ordering::Relaxed);
    None
}

/// Looks up a precompiled GLSL ES 3.00 stage for `wgsl` (raw WGSL or `"b3:<64-hex>"` sentinel),
/// `entry_point`, and optional override `constants`.
#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
#[inline]
pub fn lookup_builtin_glsl(
    wgsl: &str,
    entry_point: &str,
    constants: &[(&str, f64)],
) -> Option<ResolvedGlslStage> {
    let hash = source_hash(wgsl);
    lookup_builtin_glsl_by_hash(&hash, 0, Some(entry_point), constants)
}

#[cfg(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
))]
#[doc(hidden)]
#[inline]
pub fn glsl_misses() -> usize {
    MISSES.load(Ordering::Relaxed)
}

#[cfg(not(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
)))]
#[rustfmt::skip]
mod stub {
    use rune_core::blake3::Hash;
    use super::{BuiltinGlslEntry, BuiltinGlslStage, ResolvedGlslStage};

    #[inline(always)] pub fn register_builtin_glsl_library(_: &'static str, _: &'static [BuiltinGlslStage], _: &'static [BuiltinGlslEntry]) {}
    #[inline(always)] pub fn register_uber_glsl_library() {}
    #[inline(always)] pub fn register_effects_glsl_library() {}
    #[inline(always)] pub fn lookup_builtin_glsl_key(_: &str) -> Option<ResolvedGlslStage> { None }
    #[inline(always)] pub fn lookup_builtin_glsl_by_hash(_: &Hash, _: u8, _: Option<&str>, _: &[(&str, f64)]) -> Option<ResolvedGlslStage> { None }
    #[inline(always)] pub fn lookup_builtin_glsl(_: &str, _: &str, _: &[(&str, f64)]) -> Option<ResolvedGlslStage> { None }
    #[doc(hidden)] #[inline(always)] pub fn glsl_misses() -> usize { 0 }
}
#[cfg(not(any(
    all(target_arch = "wasm32", feature = "webgl"),
    test,
    feature = "test-shader-archives",
)))]
pub use stub::*;

#[cfg(test)]
#[path = "builtin_glsl_tests.rs"]
mod tests;
