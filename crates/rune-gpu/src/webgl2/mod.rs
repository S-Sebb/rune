//! First-party direct WebGL2 (`wasm32`) GPU backend backed by offline-precompiled GLSL ES 3.00
//! shaders (`crate::builtin_glsl`).
//!
//! Pure conversion, adapter-classification, and limit-clamping helpers live directly in this
//! module so they compile and run in native `cargo test` without a browser.

#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub mod command;
#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub mod context;
#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub mod pipeline;
pub mod program_cache;
#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub mod resources;
pub mod state_cache;
#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub mod surface;

#[cfg(all(target_arch = "wasm32", target_os = "unknown", feature = "webgl"))]
pub use context::{GlCompileFence, GlFencePoll};
pub use program_cache::{GlProgramCache, GlProgramKey, StaggeredWarmOp, plan_staggered_ops};

use crate::types::{
    AddressMode, BlendFactor, BlendOperation, CompareFunction, DeviceType, Face, FilterMode,
    FrontFace, IndexFormat, Limits, MipmapFilterMode, PrimitiveTopology, StencilOperation,
    TextureFormat, VertexFormat,
};

/// WebGL2 / GLES 3.0 constants (duplicated as `u32` so pure-Rust helpers stay target-neutral).
pub(crate) mod gl_const {
    pub const NEAREST: u32 = 0x2600;
    pub const LINEAR: u32 = 0x2601;
    pub const NEAREST_MIPMAP_NEAREST: u32 = 0x2700;
    pub const LINEAR_MIPMAP_NEAREST: u32 = 0x2701;
    pub const NEAREST_MIPMAP_LINEAR: u32 = 0x2702;
    pub const LINEAR_MIPMAP_LINEAR: u32 = 0x2703;

    pub const REPEAT: u32 = 0x2901;
    pub const CLAMP_TO_EDGE: u32 = 0x812F;
    pub const MIRRORED_REPEAT: u32 = 0x8370;

    pub const ZERO: u32 = 0;
    pub const ONE: u32 = 1;
    pub const SRC_COLOR: u32 = 0x0300;
    pub const ONE_MINUS_SRC_COLOR: u32 = 0x0301;
    pub const SRC_ALPHA: u32 = 0x0302;
    pub const ONE_MINUS_SRC_ALPHA: u32 = 0x0303;
    pub const DST_ALPHA: u32 = 0x0304;
    pub const ONE_MINUS_DST_ALPHA: u32 = 0x0305;
    pub const DST_COLOR: u32 = 0x0306;
    pub const ONE_MINUS_DST_COLOR: u32 = 0x0307;
    pub const SRC_ALPHA_SATURATE: u32 = 0x0308;
    pub const CONSTANT_COLOR: u32 = 0x8001;
    pub const ONE_MINUS_CONSTANT_COLOR: u32 = 0x8002;
    #[allow(dead_code)]
    pub const CONSTANT_ALPHA: u32 = 0x8003;
    #[allow(dead_code)]
    pub const ONE_MINUS_CONSTANT_ALPHA: u32 = 0x8004;

    pub const FUNC_ADD: u32 = 0x8006;
    pub const MIN: u32 = 0x8007;
    pub const MAX: u32 = 0x8008;
    pub const FUNC_SUBTRACT: u32 = 0x800A;
    pub const FUNC_REVERSE_SUBTRACT: u32 = 0x800B;

    pub const NEVER: u32 = 0x0200;
    pub const LESS: u32 = 0x0201;
    pub const EQUAL: u32 = 0x0202;
    pub const LEQUAL: u32 = 0x0203;
    pub const GREATER: u32 = 0x0204;
    pub const NOTEQUAL: u32 = 0x0205;
    pub const GEQUAL: u32 = 0x0206;
    pub const ALWAYS: u32 = 0x0207;

    pub const KEEP: u32 = 0x1E00;
    pub const REPLACE: u32 = 0x1E01;
    pub const INCR: u32 = 0x1E02;
    pub const DECR: u32 = 0x1E03;
    pub const INVERT: u32 = 0x150A;
    pub const INCR_WRAP: u32 = 0x8507;
    pub const DECR_WRAP: u32 = 0x8508;

    pub const POINTS: u32 = 0x0000;
    pub const LINES: u32 = 0x0001;
    pub const LINE_STRIP: u32 = 0x0003;
    pub const TRIANGLES: u32 = 0x0004;
    pub const TRIANGLE_STRIP: u32 = 0x0005;

    pub const CW: u32 = 0x0900;
    pub const CCW: u32 = 0x0901;
    pub const FRONT: u32 = 0x0404;
    pub const BACK: u32 = 0x0405;

    pub const BYTE: u32 = 0x1400;
    pub const UNSIGNED_BYTE: u32 = 0x1401;
    pub const SHORT: u32 = 0x1402;
    pub const UNSIGNED_SHORT: u32 = 0x1403;
    pub const INT: u32 = 0x1404;
    pub const UNSIGNED_INT: u32 = 0x1405;
    pub const FLOAT: u32 = 0x1406;
    pub const HALF_FLOAT: u32 = 0x140B;
    pub const UNSIGNED_INT_2_10_10_10_REV: u32 = 0x8368;
    pub const UNSIGNED_INT_10F_11F_11F_REV: u32 = 0x8C3B;
    pub const UNSIGNED_INT_24_8: u32 = 0x84FA;
    pub const FLOAT_32_UNSIGNED_INT_24_8_REV: u32 = 0x8DAD;

    pub const RED: u32 = 0x1903;
    pub const RGB: u32 = 0x1907;
    pub const RGBA: u32 = 0x1908;
    pub const RG: u32 = 0x8227;
    pub const RED_INTEGER: u32 = 0x8D94;
    pub const RG_INTEGER: u32 = 0x8228;
    pub const RGBA_INTEGER: u32 = 0x8D99;
    pub const DEPTH_COMPONENT: u32 = 0x1902;
    pub const DEPTH_STENCIL: u32 = 0x84F9;

    pub const R8: u32 = 0x8229;
    pub const R8_SNORM: u32 = 0x8F94;
    pub const R8UI: u32 = 0x8232;
    pub const R8I: u32 = 0x8231;
    pub const RG8: u32 = 0x822B;
    pub const RG8_SNORM: u32 = 0x8F95;
    pub const RG8UI: u32 = 0x8238;
    pub const RG8I: u32 = 0x8237;
    pub const RGBA8: u32 = 0x8058;
    pub const SRGB8_ALPHA8: u32 = 0x8C43;
    pub const RGBA8_SNORM: u32 = 0x8F97;
    pub const RGBA8UI: u32 = 0x8D7C;
    pub const RGBA8I: u32 = 0x8D8E;
    pub const RGB10_A2: u32 = 0x8059;
    pub const RGB10_A2UI: u32 = 0x906F;
    pub const R11F_G11F_B10F: u32 = 0x8C3A;
    pub const R16F: u32 = 0x822D;
    pub const R16UI: u32 = 0x8234;
    pub const R16I: u32 = 0x8233;
    pub const RG16F: u32 = 0x822F;
    pub const RG16UI: u32 = 0x823A;
    pub const RG16I: u32 = 0x8239;
    pub const RGBA16F: u32 = 0x881A;
    pub const RGBA16UI: u32 = 0x8D76;
    pub const RGBA16I: u32 = 0x8D88;
    pub const R32F: u32 = 0x822E;
    pub const R32UI: u32 = 0x8236;
    pub const R32I: u32 = 0x8235;
    pub const RG32F: u32 = 0x8230;
    pub const RG32UI: u32 = 0x823C;
    pub const RG32I: u32 = 0x823B;
    pub const RGBA32F: u32 = 0x8814;
    pub const RGBA32UI: u32 = 0x8D70;
    pub const RGBA32I: u32 = 0x8D82;

    pub const STENCIL_INDEX8: u32 = 0x8D48;
    pub const DEPTH_COMPONENT16: u32 = 0x81A5;
    pub const DEPTH_COMPONENT24: u32 = 0x81A6;
    pub const DEPTH_COMPONENT32F: u32 = 0x8CAC;
    pub const DEPTH24_STENCIL8: u32 = 0x88F0;
    pub const DEPTH32F_STENCIL8: u32 = 0x8CAD;

    #[allow(dead_code)]
    pub const UNMASKED_VENDOR_WEBGL: u32 = 0x9245;
    #[allow(dead_code)]
    pub const UNMASKED_RENDERER_WEBGL: u32 = 0x9246;
    #[allow(dead_code)]
    pub const COMPLETION_STATUS_KHR: u32 = 0x91B1;

    pub const ARRAY_BUFFER: u32 = 0x8892;
    pub const ELEMENT_ARRAY_BUFFER: u32 = 0x8893;
    pub const TEXTURE_2D: u32 = 0x0DE1;
    pub const TEXTURE_2D_ARRAY: u32 = 0x8C1A;
}

const SOFTWARE_RENDERER_TOKENS: &[&str] = &[
    "swiftshader",
    "llvmpipe",
    "lavapipe",
    "softpipe",
    "mesa offscreen",
    "microsoft basic render driver",
    "software rasterizer",
];

fn contains_ascii_ci(haystack: &str, needle: &str) -> bool {
    let n = needle.as_bytes();
    !n.is_empty() && haystack.as_bytes().windows(n.len()).any(|w| w.eq_ignore_ascii_case(n))
}

/// Classifies a WebGL2 `UNMASKED_RENDERER_WEBGL` / `UNMASKED_VENDOR_WEBGL` pair into a
/// [`DeviceType`], tagging SwiftShader/llvmpipe/lavapipe/software renderers as `DeviceType::Cpu`.
#[must_use]
pub fn classify_webgl2_renderer(renderer: &str, vendor: &str) -> DeviceType {
    if SOFTWARE_RENDERER_TOKENS
        .iter()
        .any(|t| contains_ascii_ci(renderer, t) || contains_ascii_ci(vendor, t))
    {
        return DeviceType::Cpu;
    }
    for tok in ["nvidia", "geforce", "rtx", "gtx", "quadro", "radeon", "amd ", "arc "] {
        if contains_ascii_ci(renderer, tok) || contains_ascii_ci(vendor, tok) {
            return DeviceType::DiscreteGpu;
        }
    }
    for tok in ["intel", "apple", "mali", "adreno", "powervr", "iris", "uhd", "hd graphics"] {
        if contains_ascii_ci(renderer, tok) || contains_ascii_ci(vendor, tok) {
            return DeviceType::IntegratedGpu;
        }
    }
    DeviceType::Other
}

/// Clamps queried WebGL2 `gl.getParameter(...)` values into a [`Limits`] struct compatible with
/// [`Limits::downlevel_webgl2_defaults`].
#[allow(clippy::too_many_arguments)]
#[must_use]
pub fn clamp_webgl2_limits(
    max_tex_2d: u32,
    max_tex_3d: u32,
    max_array_layers: u32,
    max_ubo_size: u64,
    max_ubo_bindings: u32,
    min_ubo_align: u32,
    max_vertex_attribs: u32,
    max_color_attachments: u32,
    max_tex_units: u32,
) -> Limits {
    let mut l = Limits::downlevel_webgl2_defaults();
    let tex2d = max_tex_2d.clamp(2048, 16384);
    l.max_texture_dimension_1d = tex2d;
    l.max_texture_dimension_2d = tex2d;
    l.max_texture_dimension_3d = max_tex_3d.clamp(256, 2048);
    l.max_texture_array_layers = max_array_layers.clamp(256, 2048);
    l.max_uniform_buffer_binding_size = max_ubo_size.clamp(16 << 10, 64 << 10);
    l.max_uniform_buffers_per_shader_stage = max_ubo_bindings.clamp(11, 12);
    l.min_uniform_buffer_offset_alignment = min_ubo_align.max(256).next_power_of_two();
    l.max_vertex_attributes = max_vertex_attribs.clamp(16, 32);
    l.max_color_attachments = max_color_attachments.clamp(4, 8);
    l.max_sampled_textures_per_shader_stage = max_tex_units.clamp(16, 32);
    l.max_samplers_per_shader_stage = max_tex_units.clamp(16, 32);
    l
}

/// WebGL2 internalformat / format / type descriptor for a [`TextureFormat`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GlFormatInfo {
    pub internal: u32,
    pub format: u32,
    pub data_type: u32,
    pub bytes_per_pixel: u32,
    pub is_integer: bool,
    pub is_depth_stencil: bool,
    pub has_depth: bool,
    pub has_stencil: bool,
}

#[must_use]
pub const fn texture_format_to_gl(fmt: TextureFormat) -> Option<GlFormatInfo> {
    use TextureFormat as F;
    use gl_const as G;
    const fn c(internal: u32, format: u32, data_type: u32, bpp: u32, is_integer: bool) -> GlFormatInfo {
        GlFormatInfo {
            internal,
            format,
            data_type,
            bytes_per_pixel: bpp,
            is_integer,
            is_depth_stencil: false,
            has_depth: false,
            has_stencil: false,
        }
    }
    const fn ds(
        internal: u32,
        format: u32,
        data_type: u32,
        bpp: u32,
        has_depth: bool,
        has_stencil: bool,
    ) -> GlFormatInfo {
        GlFormatInfo {
            internal,
            format,
            data_type,
            bytes_per_pixel: bpp,
            is_integer: false,
            is_depth_stencil: true,
            has_depth,
            has_stencil,
        }
    }
    Some(match fmt {
        F::R8Unorm => c(G::R8, G::RED, G::UNSIGNED_BYTE, 1, false),
        F::R8Snorm => c(G::R8_SNORM, G::RED, G::BYTE, 1, false),
        F::R8Uint => c(G::R8UI, G::RED_INTEGER, G::UNSIGNED_BYTE, 1, true),
        F::R8Sint => c(G::R8I, G::RED_INTEGER, G::BYTE, 1, true),
        F::Rg8Unorm => c(G::RG8, G::RG, G::UNSIGNED_BYTE, 2, false),
        F::Rg8Snorm => c(G::RG8_SNORM, G::RG, G::BYTE, 2, false),
        F::Rg8Uint => c(G::RG8UI, G::RG_INTEGER, G::UNSIGNED_BYTE, 2, true),
        F::Rg8Sint => c(G::RG8I, G::RG_INTEGER, G::BYTE, 2, true),
        F::Rgba8Unorm | F::Bgra8Unorm => c(G::RGBA8, G::RGBA, G::UNSIGNED_BYTE, 4, false),
        F::Rgba8UnormSrgb | F::Bgra8UnormSrgb => {
            c(G::SRGB8_ALPHA8, G::RGBA, G::UNSIGNED_BYTE, 4, false)
        }
        F::Rgba8Snorm => c(G::RGBA8_SNORM, G::RGBA, G::BYTE, 4, false),
        F::Rgba8Uint => c(G::RGBA8UI, G::RGBA_INTEGER, G::UNSIGNED_BYTE, 4, true),
        F::Rgba8Sint => c(G::RGBA8I, G::RGBA_INTEGER, G::BYTE, 4, true),
        F::Rgb10a2Unorm => c(G::RGB10_A2, G::RGBA, G::UNSIGNED_INT_2_10_10_10_REV, 4, false),
        F::Rgb10a2Uint => c(G::RGB10_A2UI, G::RGBA_INTEGER, G::UNSIGNED_INT_2_10_10_10_REV, 4, true),
        F::Rg11b10Ufloat => c(G::R11F_G11F_B10F, G::RGB, G::UNSIGNED_INT_10F_11F_11F_REV, 4, false),
        F::R16Float => c(G::R16F, G::RED, G::HALF_FLOAT, 2, false),
        F::R16Uint => c(G::R16UI, G::RED_INTEGER, G::UNSIGNED_SHORT, 2, true),
        F::R16Sint => c(G::R16I, G::RED_INTEGER, G::SHORT, 2, true),
        F::Rg16Float => c(G::RG16F, G::RG, G::HALF_FLOAT, 4, false),
        F::Rg16Uint => c(G::RG16UI, G::RG_INTEGER, G::UNSIGNED_SHORT, 4, true),
        F::Rg16Sint => c(G::RG16I, G::RG_INTEGER, G::SHORT, 4, true),
        F::Rgba16Float => c(G::RGBA16F, G::RGBA, G::HALF_FLOAT, 8, false),
        F::Rgba16Uint => c(G::RGBA16UI, G::RGBA_INTEGER, G::UNSIGNED_SHORT, 8, true),
        F::Rgba16Sint => c(G::RGBA16I, G::RGBA_INTEGER, G::SHORT, 8, true),
        F::R32Float => c(G::R32F, G::RED, G::FLOAT, 4, false),
        F::R32Uint => c(G::R32UI, G::RED_INTEGER, G::UNSIGNED_INT, 4, true),
        F::R32Sint => c(G::R32I, G::RED_INTEGER, G::INT, 4, true),
        F::Rg32Float => c(G::RG32F, G::RG, G::FLOAT, 8, false),
        F::Rg32Uint => c(G::RG32UI, G::RG_INTEGER, G::UNSIGNED_INT, 8, true),
        F::Rg32Sint => c(G::RG32I, G::RG_INTEGER, G::INT, 8, true),
        F::Rgba32Float => c(G::RGBA32F, G::RGBA, G::FLOAT, 16, false),
        F::Rgba32Uint => c(G::RGBA32UI, G::RGBA_INTEGER, G::UNSIGNED_INT, 16, true),
        F::Rgba32Sint => c(G::RGBA32I, G::RGBA_INTEGER, G::INT, 16, true),
        F::Stencil8 => ds(G::STENCIL_INDEX8, G::DEPTH_STENCIL, G::UNSIGNED_BYTE, 1, false, true),
        F::Depth16Unorm => ds(G::DEPTH_COMPONENT16, G::DEPTH_COMPONENT, G::UNSIGNED_SHORT, 2, true, false),
        F::Depth24Plus => ds(G::DEPTH_COMPONENT24, G::DEPTH_COMPONENT, G::UNSIGNED_INT, 4, true, false),
        F::Depth24PlusStencil8 => ds(G::DEPTH24_STENCIL8, G::DEPTH_STENCIL, G::UNSIGNED_INT_24_8, 4, true, true),
        F::Depth32Float => ds(G::DEPTH_COMPONENT32F, G::DEPTH_COMPONENT, G::FLOAT, 4, true, false),
        F::Depth32FloatStencil8 => ds(G::DEPTH32F_STENCIL8, G::DEPTH_STENCIL, G::FLOAT_32_UNSIGNED_INT_24_8_REV, 8, true, true),
        _ => return None,
    })
}

/// WebGL2 vertex attribute pointer descriptor.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GlVertexAttrFormat {
    pub size: i32,
    pub gl_type: u32,
    pub normalized: bool,
    pub integer: bool,
}

#[must_use]
pub const fn vertex_format_to_gl(fmt: VertexFormat) -> Option<GlVertexAttrFormat> {
    use VertexFormat as V;
    use gl_const as G;
    const fn f(size: i32, gl_type: u32, normalized: bool) -> GlVertexAttrFormat {
        GlVertexAttrFormat { size, gl_type, normalized, integer: false }
    }
    const fn i(size: i32, gl_type: u32) -> GlVertexAttrFormat {
        GlVertexAttrFormat { size, gl_type, normalized: false, integer: true }
    }
    Some(match fmt {
        V::Uint8 => i(1, G::UNSIGNED_BYTE),
        V::Uint8x2 => i(2, G::UNSIGNED_BYTE),
        V::Uint8x4 => i(4, G::UNSIGNED_BYTE),
        V::Sint8 => i(1, G::BYTE),
        V::Sint8x2 => i(2, G::BYTE),
        V::Sint8x4 => i(4, G::BYTE),
        V::Unorm8 => f(1, G::UNSIGNED_BYTE, true),
        V::Unorm8x2 => f(2, G::UNSIGNED_BYTE, true),
        V::Unorm8x4 => f(4, G::UNSIGNED_BYTE, true),
        V::Snorm8 => f(1, G::BYTE, true),
        V::Snorm8x2 => f(2, G::BYTE, true),
        V::Snorm8x4 => f(4, G::BYTE, true),
        V::Uint16 => i(1, G::UNSIGNED_SHORT),
        V::Uint16x2 => i(2, G::UNSIGNED_SHORT),
        V::Uint16x4 => i(4, G::UNSIGNED_SHORT),
        V::Sint16 => i(1, G::SHORT),
        V::Sint16x2 => i(2, G::SHORT),
        V::Sint16x4 => i(4, G::SHORT),
        V::Unorm16 => f(1, G::UNSIGNED_SHORT, true),
        V::Unorm16x2 => f(2, G::UNSIGNED_SHORT, true),
        V::Unorm16x4 => f(4, G::UNSIGNED_SHORT, true),
        V::Snorm16 => f(1, G::SHORT, true),
        V::Snorm16x2 => f(2, G::SHORT, true),
        V::Snorm16x4 => f(4, G::SHORT, true),
        V::Float16 => f(1, G::HALF_FLOAT, false),
        V::Float16x2 => f(2, G::HALF_FLOAT, false),
        V::Float16x4 => f(4, G::HALF_FLOAT, false),
        V::Float32 => f(1, G::FLOAT, false),
        V::Float32x2 => f(2, G::FLOAT, false),
        V::Float32x3 => f(3, G::FLOAT, false),
        V::Float32x4 => f(4, G::FLOAT, false),
        V::Uint32 => i(1, G::UNSIGNED_INT),
        V::Uint32x2 => i(2, G::UNSIGNED_INT),
        V::Uint32x3 => i(3, G::UNSIGNED_INT),
        V::Uint32x4 => i(4, G::UNSIGNED_INT),
        V::Sint32 => i(1, G::INT),
        V::Sint32x2 => i(2, G::INT),
        V::Sint32x3 => i(3, G::INT),
        V::Sint32x4 => i(4, G::INT),
        V::Unorm10_10_10_2 => f(4, G::UNSIGNED_INT_2_10_10_10_REV, true),
        _ => return None,
    })
}

#[must_use]
pub const fn blend_factor_to_gl(factor: BlendFactor) -> u32 {
    use BlendFactor as B;
    use gl_const as G;
    match factor {
        B::Zero => G::ZERO,
        B::One => G::ONE,
        B::Src => G::SRC_COLOR,
        B::OneMinusSrc => G::ONE_MINUS_SRC_COLOR,
        B::SrcAlpha => G::SRC_ALPHA,
        B::OneMinusSrcAlpha => G::ONE_MINUS_SRC_ALPHA,
        B::Dst => G::DST_COLOR,
        B::OneMinusDst => G::ONE_MINUS_DST_COLOR,
        B::DstAlpha => G::DST_ALPHA,
        B::OneMinusDstAlpha => G::ONE_MINUS_DST_ALPHA,
        B::SrcAlphaSaturated => G::SRC_ALPHA_SATURATE,
        B::Constant => G::CONSTANT_COLOR,
        B::OneMinusConstant => G::ONE_MINUS_CONSTANT_COLOR,
        // Dual-source factors are unsupported on WebGL2; fall back cleanly.
        B::Src1 => G::SRC_COLOR,
        B::OneMinusSrc1 => G::ONE_MINUS_SRC_COLOR,
        B::Src1Alpha => G::SRC_ALPHA,
        B::OneMinusSrc1Alpha => G::ONE_MINUS_SRC_ALPHA,
    }
}

#[must_use]
pub const fn blend_op_to_gl(op: BlendOperation) -> u32 {
    use gl_const as G;
    match op {
        BlendOperation::Add => G::FUNC_ADD,
        BlendOperation::Subtract => G::FUNC_SUBTRACT,
        BlendOperation::ReverseSubtract => G::FUNC_REVERSE_SUBTRACT,
        BlendOperation::Min => G::MIN,
        BlendOperation::Max => G::MAX,
    }
}

#[must_use]
pub const fn compare_func_to_gl(cmp: CompareFunction) -> u32 {
    use CompareFunction as C;
    use gl_const as G;
    match cmp {
        C::Never => G::NEVER,
        C::Less => G::LESS,
        C::Equal => G::EQUAL,
        C::LessEqual => G::LEQUAL,
        C::Greater => G::GREATER,
        C::NotEqual => G::NOTEQUAL,
        C::GreaterEqual => G::GEQUAL,
        C::Always => G::ALWAYS,
    }
}

#[must_use]
pub const fn stencil_op_to_gl(op: StencilOperation) -> u32 {
    use StencilOperation as S;
    use gl_const as G;
    match op {
        S::Keep => G::KEEP,
        S::Zero => G::ZERO,
        S::Replace => G::REPLACE,
        S::Invert => G::INVERT,
        S::IncrementClamp => G::INCR,
        S::DecrementClamp => G::DECR,
        S::IncrementWrap => G::INCR_WRAP,
        S::DecrementWrap => G::DECR_WRAP,
    }
}

#[must_use]
pub const fn topology_to_gl(topo: PrimitiveTopology) -> u32 {
    use gl_const as G;
    match topo {
        PrimitiveTopology::PointList => G::POINTS,
        PrimitiveTopology::LineList => G::LINES,
        PrimitiveTopology::LineStrip => G::LINE_STRIP,
        PrimitiveTopology::TriangleList => G::TRIANGLES,
        PrimitiveTopology::TriangleStrip => G::TRIANGLE_STRIP,
    }
}

/// Flips winding (`Cw` <-> `Ccw`) to match Naga's `WriterFlags::ADJUST_COORDINATE_SPACE` Y-flip.
#[must_use]
pub const fn front_face_to_gl(face: FrontFace) -> u32 {
    match face {
        FrontFace::Cw => gl_const::CCW,
        FrontFace::Ccw => gl_const::CW,
    }
}

#[must_use]
pub const fn cull_mode_to_gl(cull: Option<Face>) -> Option<u32> {
    match cull {
        None => None,
        Some(Face::Front) => Some(gl_const::FRONT),
        Some(Face::Back) => Some(gl_const::BACK),
    }
}

#[must_use]
pub const fn index_format_to_gl(fmt: IndexFormat) -> (u32, u64) {
    match fmt {
        IndexFormat::Uint16 => (gl_const::UNSIGNED_SHORT, 2),
        IndexFormat::Uint32 => (gl_const::UNSIGNED_INT, 4),
    }
}

#[must_use]
pub const fn address_mode_to_gl(mode: AddressMode) -> u32 {
    match mode {
        AddressMode::ClampToEdge | AddressMode::ClampToBorder => gl_const::CLAMP_TO_EDGE,
        AddressMode::Repeat => gl_const::REPEAT,
        AddressMode::MirrorRepeat => gl_const::MIRRORED_REPEAT,
    }
}

#[must_use]
pub const fn mag_filter_to_gl(mode: FilterMode) -> u32 {
    match mode {
        FilterMode::Nearest => gl_const::NEAREST,
        FilterMode::Linear => gl_const::LINEAR,
    }
}

#[must_use]
pub const fn min_filter_to_gl(min: FilterMode, mipmap: MipmapFilterMode) -> u32 {
    use gl_const as G;
    match (min, mipmap) {
        (FilterMode::Nearest, MipmapFilterMode::Nearest) => G::NEAREST_MIPMAP_NEAREST,
        (FilterMode::Linear, MipmapFilterMode::Nearest) => G::LINEAR_MIPMAP_NEAREST,
        (FilterMode::Nearest, MipmapFilterMode::Linear) => G::NEAREST_MIPMAP_LINEAR,
        (FilterMode::Linear, MipmapFilterMode::Linear) => G::LINEAR_MIPMAP_LINEAR,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn renderer_classification_identifies_software_discrete_and_integrated_gpus() {
        assert_eq!(
            classify_webgl2_renderer("ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)))", "Google Inc."),
            DeviceType::Cpu
        );
        assert_eq!(classify_webgl2_renderer("llvmpipe (LLVM 19.1.0, 256 bits)", "Mesa"), DeviceType::Cpu);
        assert_eq!(classify_webgl2_renderer("ANGLE (NVIDIA, NVIDIA GeForce RTX 3070)", "Google Inc."), DeviceType::DiscreteGpu);
        assert_eq!(classify_webgl2_renderer("AMD Radeon RX 6800 XT", "AMD"), DeviceType::DiscreteGpu);
        assert_eq!(classify_webgl2_renderer("Mesa Intel(R) Xe Graphics", "Intel"), DeviceType::IntegratedGpu);
        assert_eq!(classify_webgl2_renderer("Apple M3 Pro", "Apple"), DeviceType::IntegratedGpu);
    }

    #[test]
    fn vertex_format_distinguishes_integer_and_float_attributes() {
        let u4 = vertex_format_to_gl(VertexFormat::Uint32x4).unwrap();
        assert!(u4.integer && u4.size == 4 && u4.gl_type == gl_const::UNSIGNED_INT);
        let f4 = vertex_format_to_gl(VertexFormat::Float32x4).unwrap();
        assert!(!f4.integer && !f4.normalized && f4.size == 4 && f4.gl_type == gl_const::FLOAT);
        let unorm = vertex_format_to_gl(VertexFormat::Unorm8x4).unwrap();
        assert!(!unorm.integer && unorm.normalized && unorm.size == 4);
    }

    #[test]
    fn front_face_flips_for_adjust_coordinate_space() {
        assert_eq!(front_face_to_gl(FrontFace::Ccw), gl_const::CW);
        assert_eq!(front_face_to_gl(FrontFace::Cw), gl_const::CCW);
    }

    #[test]
    fn limits_clamp_safely_for_webgl2() {
        let l = clamp_webgl2_limits(16384, 2048, 2048, 65536, 12, 256, 16, 8, 32);
        assert_eq!(l.max_texture_dimension_2d, 16384);
        assert_eq!(l.max_uniform_buffer_binding_size, 65536);
        assert_eq!(l.max_storage_buffers_per_shader_stage, 0);
        assert!(Limits::downlevel_webgl2_defaults().check_limits(&l));
    }
}
