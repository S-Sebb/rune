//! Offline WGSL -> GLSL ES 3.00 (WebGL2) precompiler, validator, and static archive generator.
//!
//! Translates every WebGL2-compatible built-in WGSL shader in `rune-render-core`,
//! `rune-render-fx`, and `rune-gpu` (`Flat`, `Uber`, and `Effects` buckets) to GLSL ES 3.00
//! (`Version::Embedded { version: 300, is_webgl: true }` with
//! `WriterFlags::ADJUST_COORDINATE_SPACE | WriterFlags::FORCE_POINT_SIZE`), extracts Naga's
//! exact uniform-block, texture/sampler, vertex-attribute, and `naga_vs_first_instance`
//! reflection metadata, deduplicates identical compiled GLSL payloads, and emits both raw
//! unminified and exact `wasm32`-minified WGSL BLAKE3 lookup keys into:
//! - `crates/rune-gpu/src/shaders/builtin_flat_webgl2.glsl`
//! - `crates/rune-gpu/src/shaders/uber_webgl2.glsl`
//! - `crates/rune-gpu/src/shaders/effects_webgl2.glsl`
//! - `crates/rune-gpu/src/glsl_table.rs`

use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::path::Path;

use naga::back::glsl;
use naga::proc::{BoundsCheckPolicies, BoundsCheckPolicy};
use naga::valid::{Capabilities, FunctionInfo, ModuleInfo, ValidationFlags, Validator};
use naga::{Binding, Expression, Function, Module, ScalarKind, ShaderStage, TypeInner};

use crate::inventory::{Bucket, extract_raw_wgsl, read_lf, windfoil_wgsl};
use crate::{blake3, canonical_variant_key, specialize_overrides, wgsl_minify, write_or_check};

const SPATIAL_PREAMBLE_PREFIXES: [&str; 6] = [
    "struct Globals{",
    "@group(0)@binding(0)var<uniform>g:Globals;",
    "struct SpatialNode{",
    "struct SpatialTable{",
    "@group(0)@binding(7)var<uniform>spatial:SpatialTable;",
    "fn eval_spatial(",
];

struct GlslShaderSpec {
    bucket: Bucket,
    label: &'static str,
    wgsl: String,
    /// Exact `wasm32`-minified/assembled WGSL string (when it differs from `wgsl`), so both
    /// unminified native test lookups and `wasm32` runtime lookups resolve to the same stage.
    wasm_wgsl: Option<String>,
    override_variants: Vec<Vec<(&'static str, f64)>>,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
struct UniformMeta {
    group: u8,
    binding: u8,
    block_name: String,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
struct TextureMeta {
    tex_group: u8,
    tex_binding: u8,
    samp_group: u8,
    samp_binding: u8,
    uniform_name: String,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
struct StagePayload {
    stage: u8, // 0 = vertex, 1 = fragment
    glsl: String,
    uniforms: Vec<UniformMeta>,
    textures: Vec<TextureMeta>,
    vertex_attr_mask: u32,
    uses_first_instance: bool,
}

struct CompiledGlslEntry {
    key: String,
    label: String,
    payload: StagePayload,
}

struct PackedStage {
    stage: u8,
    source_offset: u32,
    source_len: u32,
    uniforms: Vec<UniformMeta>,
    textures: Vec<TextureMeta>,
    vertex_attr_mask: u32,
    uses_first_instance: bool,
}

struct PackedEntry {
    key: String,
    stage_index: u16,
}

struct PackedGlslBucket {
    bytes: Vec<u8>,
    archive_blake3: String,
    stages: Vec<PackedStage>,
    entries: Vec<PackedEntry>,
    shader_count: usize,
}

fn extract_top_level_decl<'a>(src: &'a str, prefix: &str) -> &'a str {
    let bytes = src.as_bytes();
    let mut depth = 0usize;
    let mut start = None;
    for (i, &b) in bytes.iter().enumerate() {
        if depth == 0 && bytes[i..].starts_with(prefix.as_bytes()) {
            assert!(start.is_none(), "shader.wgsl contains duplicate `{prefix}`");
            start = Some(i);
        }
        match b {
            b'{' | b'(' => depth += 1,
            b'}' | b')' => depth = depth.saturating_sub(1),
            _ => {}
        }
    }
    let start = start.unwrap_or_else(|| panic!("shader.wgsl missing `{prefix}`"));
    depth = 0;
    for &b in prefix.as_bytes() {
        match b {
            b'{' | b'(' => depth += 1,
            b'}' | b')' => depth = depth.saturating_sub(1),
            _ => {}
        }
    }
    let mut j = start + prefix.len();
    if prefix.ends_with(';') && depth == 0 {
        return &src[start..j];
    }
    let mut in_brace = prefix.contains('{');
    while j < bytes.len() {
        match bytes[j] {
            b'{' => {
                in_brace = true;
                depth += 1;
            }
            b'(' => depth += 1,
            b'}' => {
                depth = depth.saturating_sub(1);
                if in_brace && depth == 0 {
                    let end = if bytes.get(j + 1) == Some(&b';') { j + 2 } else { j + 1 };
                    return &src[start..end];
                }
            }
            b')' => depth = depth.saturating_sub(1),
            b';' if !in_brace && depth == 0 => return &src[start..=j],
            _ => {}
        }
        j += 1;
    }
    panic!("shader.wgsl has unterminated declaration `{prefix}`");
}

fn strip_decls(name: &str, src: &str, decls: &[&str]) -> String {
    let mut out = src.to_owned();
    for &decl in decls {
        assert_eq!(
            out.matches(decl).count(),
            1,
            "{name} wasm32 WGSL must contain shared preamble declaration `{}` exactly once",
            decl.chars().take(48).collect::<String>()
        );
        out = out.replacen(decl, "", 1);
    }
    out
}

fn load_webgl2_inventory(root: &Path) -> Vec<GlslShaderSpec> {
    let clip = read_lf(root, "crates/rune-render-core/src/shaders/clip.wgsl");
    let shader = read_lf(root, "crates/rune-render-core/src/shaders/shader.wgsl");
    let outline = read_lf(root, "crates/rune-render-core/src/shaders/outline.wgsl");
    let glyph_compact_body = read_lf(root, "crates/rune-render-core/src/shaders/glyph_compact.wgsl");
    let glyph_compact_unfaded =
        read_lf(root, "crates/rune-render-core/src/shaders/glyph_compact_unfaded.wgsl");
    let rect_fast = read_lf(root, "crates/rune-render-core/src/shaders/rect_fast.wgsl");
    let rect_opaque = read_lf(root, "crates/rune-render-core/src/shaders/rect_opaque.wgsl");
    let shadow_fast = read_lf(root, "crates/rune-render-core/src/shaders/shadow_fast.wgsl");
    let image_fast = read_lf(root, "crates/rune-render-core/src/shaders/image_fast.wgsl");
    let surface_alpha = read_lf(root, "crates/rune-render-core/src/shaders/surface_alpha.wgsl");

    // Reconstruct the exact `wasm32` minified assembly used by `uber_wgsl.rs` / `uber_wgsl_gen.rs.inc`.
    let clip_min = wgsl_minify::minify(&clip);
    let shader_min_raw = wgsl_minify::minify(&shader);
    let spatial_decls = SPATIAL_PREAMBLE_PREFIXES.map(|p| extract_top_level_decl(&shader_min_raw, p));
    let spatial_preamble = spatial_decls.concat();
    let shader_wasm = strip_decls("SHADER", &shader_min_raw, &spatial_decls);
    let outline_min = wgsl_minify::minify(&outline);
    let glyph_compact_wasm_body = strip_decls(
        "GLYPH_COMPACT",
        &wgsl_minify::minify(&glyph_compact_body),
        &spatial_decls,
    );

    const GLYPH_BRANCH_NATIVE: &str = "        if i.uv.z > 0.0 || rotated {";
    const OUTLINE_BRANCH_NATIVE: &str = "        if i.radii.w > 0.0 {\n            cov = outline_glyph(i, screen);\n        } else if i.radii.x > 0.5 && !(i.uv.z > 0.0 || rotated) {\n            cov = lcd_mask(i, screen);\n        } else if i.uv.z > 0.0 || rotated {";
    let glyph_branch_wasm = wgsl_minify::minify(GLYPH_BRANCH_NATIVE);
    let outline_branch_wasm = wgsl_minify::minify(OUTLINE_BRANCH_NATIVE);

    let classic = format!("{clip}\n{shader}");
    let classic_wasm = format!("{clip_min}\n{spatial_preamble}\n{shader_wasm}");
    let windfoil = windfoil_wgsl(&clip, &shader, &outline);
    let windfoil_wasm = format!(
        "{clip_min}\n{spatial_preamble}\n{}\n{outline_min}",
        shader_wasm.replacen(&glyph_branch_wasm, &outline_branch_wasm, 1)
    );
    let glyph_compact = format!("{clip}\n{glyph_compact_body}");
    let glyph_compact_wasm = format!("{clip_min}\n{spatial_preamble}\n{glyph_compact_wasm_body}");

    let damage_blit = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-core/src/damaged.rs"),
        "pub const BLIT_WGSL: &str = r#\"",
    );
    let backdrop_blit = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-core/src/pass/blit.rs"),
        "pub const BACKDROP_BLIT_WGSL: &str = r#\"",
    );
    let damage_clear = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-core/src/damaged/retained/blit.rs"),
        "const CLEAR_WGSL: &str = r#\"",
    );
    let csd_corners = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-core/src/csd_corners.rs"),
        "Some(\"rounded corners\"),\n                            r#\"",
    );

    // Effects bucket sources.
    let backdrop_blur = read_lf(root, "crates/rune-render-fx/src/shaders/backdrop_blur.wgsl");
    let backdrop_composite_body =
        read_lf(root, "crates/rune-render-fx/src/shaders/backdrop_composite.wgsl");
    let backdrop_filter_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/backdrop_blur/filter.rs"),
        "pub const FILTER_COMPOSITE_WGSL: &str = r#\"",
    );
    let layer_blur = read_lf(root, "crates/rune-render-fx/src/shaders/layer_blur.wgsl");
    let blur_atlas = read_lf(root, "crates/rune-render-fx/src/shaders/blur_atlas.wgsl");
    let blur_atlas_composite_body =
        read_lf(root, "crates/rune-render-fx/src/shaders/blur_atlas_composite.wgsl");
    let drop_shadow_rs = read_lf(root, "crates/rune-render-fx/src/layers/drop_shadow/wgsl.rs");
    let drop_shadow_blur = extract_raw_wgsl(&drop_shadow_rs, "pub const ALPHA_BLUR_WGSL: &str = r#\"");
    let drop_shadow_comp_body =
        extract_raw_wgsl(&drop_shadow_rs, "pub const COMPOSITE_WGSL: &str = r#\"");
    let scroll_fade_rs = read_lf(root, "crates/rune-render-fx/src/layers/scroll_fade_blur/wgsl.rs");
    let sfb_gauss = extract_raw_wgsl(
        &scroll_fade_rs,
        "const PROGRESSIVE_GAUSSIAN_WGSL: &str = r#\"",
    );
    let sfb_pass1_body = extract_raw_wgsl(&scroll_fade_rs, "const BLUR_PASS_BODY_WGSL: &str = r#\"");
    let sfb_comp_body = extract_raw_wgsl(&scroll_fade_rs, "const COMPOSITE_BODY_WGSL: &str = r#\"");
    let mask_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/layers/mask.rs"),
        "pub const WGSL: &str = r#\"",
    );
    let affine_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/layers/affine.rs"),
        "pub const WGSL: &str = r#\"",
    );
    let cutout_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/layers/cutout/wgsl.rs"),
        "pub const WGSL: &str = r#\"",
    );
    let motion_blur_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/layers/motion_blur/wgsl.rs"),
        "pub const WGSL: &str = r#\"",
    );
    let layer_filter_body = extract_raw_wgsl(
        &read_lf(root, "crates/rune-render-fx/src/layers/filter.rs"),
        "pub(crate) const FILTERED_WGSL: &str = r#\"",
    );
    let mipmap_wgsl = extract_raw_wgsl(
        &read_lf(root, "crates/rune-gpu/src/mipmap.rs"),
        "const DOWNSAMPLE_WGSL: &str = r#\"",
    );

    let min_only = |bucket: Bucket, label: &'static str, wgsl: String| GlslShaderSpec {
        wasm_wgsl: Some(wgsl_minify::minify(&wgsl)),
        bucket,
        label,
        wgsl,
        override_variants: Vec::new(),
    };
    let clip_pair = |bucket: Bucket, label: &'static str, body: String| GlslShaderSpec {
        wasm_wgsl: Some(format!("{clip_min}\n{}", wgsl_minify::minify(&body))),
        bucket,
        label,
        wgsl: format!("{clip}\n{body}"),
        override_variants: Vec::new(),
    };

    vec![
        // ---- Flat core ----
        min_only(Bucket::Flat, "rune/glyph_compact_unfaded.wgsl", glyph_compact_unfaded),
        min_only(Bucket::Flat, "rune/rect_fast.wgsl", rect_fast),
        // ---- Uber ----
        GlslShaderSpec {
            bucket: Bucket::Uber,
            label: "rune/uber (classic)",
            wgsl: classic,
            wasm_wgsl: Some(classic_wasm),
            override_variants: Vec::new(),
        },
        GlslShaderSpec {
            bucket: Bucket::Uber,
            label: "rune/uber (windfoil)",
            wgsl: windfoil,
            wasm_wgsl: Some(windfoil_wasm),
            override_variants: Vec::new(),
        },
        GlslShaderSpec {
            bucket: Bucket::Uber,
            label: "rune/glyph_compact.wgsl",
            wgsl: glyph_compact,
            wasm_wgsl: Some(glyph_compact_wasm),
            override_variants: Vec::new(),
        },
        min_only(Bucket::Uber, "rune/image_fast.wgsl", image_fast),
        min_only(Bucket::Uber, "rune/rect_opaque.wgsl", rect_opaque),
        min_only(Bucket::Uber, "rune/shadow_fast.wgsl", shadow_fast),
        min_only(Bucket::Uber, "rune/damage_blit", damage_blit),
        min_only(Bucket::Uber, "rune/backdrop_blit", backdrop_blit),
        min_only(Bucket::Uber, "rune/damage_clear", damage_clear),
        GlslShaderSpec {
            bucket: Bucket::Uber,
            label: "rune/csd_corners",
            wgsl: csd_corners,
            wasm_wgsl: None,
            override_variants: Vec::new(),
        },
        min_only(Bucket::Uber, "rune/surface_alpha.wgsl", surface_alpha),
        // ---- Effects ----
        min_only(Bucket::Effects, "rune/backdrop_blur.wgsl", backdrop_blur),
        clip_pair(Bucket::Effects, "rune/backdrop_composite.wgsl", backdrop_composite_body),
        clip_pair(Bucket::Effects, "rune/backdrop_blur_filter", backdrop_filter_body),
        GlslShaderSpec {
            bucket: Bucket::Effects,
            label: "rune/layer_blur.wgsl",
            wasm_wgsl: Some(wgsl_minify::minify(&layer_blur)),
            wgsl: layer_blur,
            override_variants: vec![
                vec![("MODE", 0.0), ("ADDITIVE", 0.0)],
                vec![("MODE", 0.0), ("ADDITIVE", 1.0)],
                vec![("MODE", 2.0), ("ADDITIVE", 0.0)],
                vec![("MODE", 2.0), ("ADDITIVE", 1.0)],
                vec![("MODE", 3.0), ("ADDITIVE", 0.0)],
            ],
        },
        min_only(Bucket::Effects, "rune/blur_atlas.wgsl", blur_atlas),
        clip_pair(Bucket::Effects, "rune/blur_atlas_composite.wgsl", blur_atlas_composite_body),
        min_only(Bucket::Effects, "rune/drop_shadow_blur", drop_shadow_blur),
        clip_pair(Bucket::Effects, "rune/drop_shadow_composite", drop_shadow_comp_body),
        GlslShaderSpec {
            bucket: Bucket::Effects,
            label: "rune/scroll_fade_blur_pass1",
            wasm_wgsl: Some(format!(
                "{}\n{}",
                wgsl_minify::minify(&sfb_pass1_body),
                wgsl_minify::minify(&sfb_gauss)
            )),
            wgsl: format!("{sfb_pass1_body}\n{sfb_gauss}"),
            override_variants: Vec::new(),
        },
        GlslShaderSpec {
            bucket: Bucket::Effects,
            label: "rune/scroll_fade_blur_composite",
            wasm_wgsl: Some(format!(
                "{clip_min}\n{}\n{}",
                wgsl_minify::minify(&sfb_comp_body),
                wgsl_minify::minify(&sfb_gauss)
            )),
            wgsl: format!("{clip}\n{sfb_comp_body}\n{sfb_gauss}"),
            override_variants: Vec::new(),
        },
        clip_pair(Bucket::Effects, "rune/mask", mask_body),
        clip_pair(Bucket::Effects, "rune/affine", affine_body),
        clip_pair(Bucket::Effects, "rune/cutout", cutout_body),
        clip_pair(Bucket::Effects, "rune/motion_blur", motion_blur_body),
        clip_pair(Bucket::Effects, "rune/layer_filter", layer_filter_body),
        GlslShaderSpec {
            bucket: Bucket::Flat,
            label: "rune-gpu/mipmap",
            wgsl: mipmap_wgsl,
            wasm_wgsl: None,
            override_variants: Vec::new(),
        },
    ]
}

fn check_no_non_float_vector_select(
    label: &str,
    entry_point: &str,
    module: &Module,
    info: &ModuleInfo,
) -> Result<(), String> {
    let inspect = |fn_name: &str, func: &Function, fn_info: &FunctionInfo| -> Result<(), String> {
        for (_, expr) in func.expressions.iter() {
            let Expression::Select { condition, accept, .. } = *expr else {
                continue;
            };
            if !matches!(
                fn_info[condition].ty.inner_with(&module.types),
                TypeInner::Vector { .. }
            ) {
                continue;
            }
            let accept_ty = fn_info[accept].ty.inner_with(&module.types);
            let is_float_vec = matches!(
                accept_ty,
                TypeInner::Vector { scalar, .. } if scalar.kind == ScalarKind::Float
            );
            if !is_float_vec {
                return Err(format!(
                    "{label} ({entry_point}): `{fn_name}` uses vector-condition `select` on {accept_ty:?}"
                ));
            }
        }
        Ok(())
    };
    for (handle, func) in module.functions.iter() {
        inspect(func.name.as_deref().unwrap_or("<anon>"), func, &info[handle])?;
    }
    for (idx, ep) in module.entry_points.iter().enumerate() {
        inspect(&ep.name, &ep.function, info.get_entry_point(idx))?;
    }
    Ok(())
}

fn compact_glsl(src: &str) -> String {
    let mut out = String::with_capacity(src.len());
    for line in src.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        out.push_str(trimmed);
        out.push('\n');
    }
    out
}

fn collect_vertex_attr_mask(module: &Module, func: &Function) -> u32 {
    let mut mask = 0u32;
    for arg in &func.arguments {
        if let Some(Binding::Location { location, .. }) = arg.binding {
            if location < 32 {
                mask |= 1u32 << location;
            }
        } else if let TypeInner::Struct { members, .. } = &module.types[arg.ty].inner {
            for m in members {
                if let Some(Binding::Location { location, .. }) = m.binding {
                    if location < 32 {
                        mask |= 1u32 << location;
                    }
                }
            }
        }
    }
    mask
}

fn compile_glsl_spec(spec: &GlslShaderSpec) -> Result<Vec<CompiledGlslEntry>, String> {
    let native_hash = blake3::blake3_hex(spec.wgsl.as_bytes());
    let native_short = &native_hash[..32];
    let wasm_short = spec.wasm_wgsl.as_ref().map(|w| {
        let h = blake3::blake3_hex(w.as_bytes());
        h[..32].to_owned()
    });

    let mut variant_sets: Vec<Vec<(&'static str, f64)>> =
        Vec::with_capacity(1 + spec.override_variants.len());
    variant_sets.push(Vec::new());
    variant_sets.extend(spec.override_variants.iter().cloned());

    let options = glsl::Options {
        version: glsl::Version::Embedded {
            version: 300,
            is_webgl: true,
        },
        writer_flags: glsl::WriterFlags::ADJUST_COORDINATE_SPACE
            | glsl::WriterFlags::FORCE_POINT_SIZE,
        binding_map: Default::default(),
        zero_initialize_workgroup_memory: true,
    };
    let policies = BoundsCheckPolicies {
        index: BoundsCheckPolicy::Unchecked,
        buffer: BoundsCheckPolicy::Unchecked,
        image_load: BoundsCheckPolicy::Unchecked,
        binding_array: BoundsCheckPolicy::Unchecked,
    };

    let mut compiled = Vec::new();
    for constants in variant_sets {
        let label = if constants.is_empty() {
            spec.label.to_owned()
        } else {
            format!("{} ({constants:?})", spec.label)
        };
        let specialized = specialize_overrides(&spec.wgsl, &constants);
        let module = naga::front::wgsl::parse_str(&specialized).map_err(|e| {
            format!(
                "{label}: WGSL parse failed:\n{}",
                e.emit_to_string(&specialized)
            )
        })?;
        let info = Validator::new(ValidationFlags::all(), Capabilities::default())
            .validate(&module)
            .map_err(|e| format!("{label}: WGSL validation failed: {e}"))?;

        for ep in &module.entry_points {
            let stage_id = match ep.stage {
                ShaderStage::Vertex => 0u8,
                ShaderStage::Fragment => 1u8,
                other => {
                    return Err(format!(
                        "{label} ({}): unsupported WebGL2 shader stage {other:?}",
                        ep.name
                    ));
                }
            };
            check_no_non_float_vector_select(&label, &ep.name, &module, &info)?;
            let pipeline_options = glsl::PipelineOptions {
                shader_stage: ep.stage,
                entry_point: ep.name.clone(),
                multiview: None,
            };
            let mut glsl_src = String::new();
            let mut writer = glsl::Writer::new(
                &mut glsl_src,
                &module,
                &info,
                &options,
                &pipeline_options,
                policies,
            )
            .map_err(|e| format!("{label} ({}): glsl::Writer::new failed: {e}", ep.name))?;
            let reflection = writer
                .write()
                .map_err(|e| format!("{label} ({}): glsl::Writer::write failed: {e}", ep.name))?;

            if !glsl_src.starts_with("#version 300 es") {
                return Err(format!(
                    "{label} ({}): expected #version 300 es header",
                    ep.name
                ));
            }
            if let Some(line) = glsl_src
                .lines()
                .find(|l| l.trim_start().starts_with("#extension"))
            {
                return Err(format!(
                    "{label} ({}): emitted unsupported GLSL extension: {line}",
                    ep.name
                ));
            }
            for bad in ["mix(uvec", "mix(ivec", "mix(bvec"] {
                if let Some(line) = glsl_src.lines().find(|l| l.contains(bad)) {
                    return Err(format!(
                        "{label} ({}): invalid GLSL ES 3.00 `{bad}`: {line}",
                        ep.name
                    ));
                }
            }

            let mut uniforms = Vec::new();
            for (handle, block_name) in reflection.uniforms {
                let gv = &module.global_variables[handle];
                let rb = gv.binding.ok_or_else(|| {
                    format!("{label} ({}): uniform `{block_name}` missing @group/@binding", ep.name)
                })?;
                uniforms.push(UniformMeta {
                    group: u8::try_from(rb.group).expect("group fits u8"),
                    binding: u8::try_from(rb.binding).expect("binding fits u8"),
                    block_name,
                });
            }
            uniforms.sort();

            let mut textures = Vec::new();
            for (uniform_name, mapping) in reflection.texture_mapping {
                let tex_rb = module.global_variables[mapping.texture].binding.ok_or_else(|| {
                    format!(
                        "{label} ({}): texture `{uniform_name}` missing @group/@binding",
                        ep.name
                    )
                })?;
                let (samp_group, samp_binding) = match mapping.sampler {
                    Some(sh) => {
                        let srb = module.global_variables[sh].binding.ok_or_else(|| {
                            format!(
                                "{label} ({}): sampler for `{uniform_name}` missing @group/@binding",
                                ep.name
                            )
                        })?;
                        (
                            u8::try_from(srb.group).expect("sampler group fits u8"),
                            u8::try_from(srb.binding).expect("sampler binding fits u8"),
                        )
                    }
                    None => (u8::MAX, u8::MAX),
                };
                textures.push(TextureMeta {
                    tex_group: u8::try_from(tex_rb.group).expect("tex group fits u8"),
                    tex_binding: u8::try_from(tex_rb.binding).expect("tex binding fits u8"),
                    samp_group,
                    samp_binding,
                    uniform_name,
                });
            }
            textures.sort();

            let vertex_attr_mask = if stage_id == 0 {
                collect_vertex_attr_mask(&module, &ep.function)
            } else {
                0
            };
            let uses_first_instance = glsl_src.contains("naga_vs_first_instance");
            let glsl_src = compact_glsl(&glsl_src);

            let payload = StagePayload {
                stage: stage_id,
                glsl: glsl_src,
                uniforms,
                textures,
                vertex_attr_mask,
                uses_first_instance,
            };

            let native_key = format!("{}:{}", canonical_variant_key(native_short, &constants), ep.name);
            compiled.push(CompiledGlslEntry {
                key: native_key.clone(),
                label: format!("{label}:{}", ep.name),
                payload: payload.clone(),
            });
            if let Some(ws) = wasm_short.as_deref() {
                let wasm_key = format!("{}:{}", canonical_variant_key(ws, &constants), ep.name);
                if wasm_key != native_key {
                    compiled.push(CompiledGlslEntry {
                        key: wasm_key,
                        label: format!("{label}:{} [wasm32]", ep.name),
                        payload,
                    });
                }
            }
        }
    }
    Ok(compiled)
}

fn pack_glsl_bucket(
    shader_count: usize,
    mut entries: Vec<CompiledGlslEntry>,
) -> Result<PackedGlslBucket, String> {
    entries.sort_by(|a, b| a.key.cmp(&b.key));
    for pair in entries.windows(2) {
        if pair[0].key == pair[1].key {
            return Err(format!(
                "duplicate GLSL key {} ({} vs {})",
                pair[0].key, pair[0].label, pair[1].label
            ));
        }
    }

    let mut bytes = Vec::new();
    let mut source_dedup: BTreeMap<String, (u32, u32)> = BTreeMap::new();
    let mut stage_dedup: BTreeMap<StagePayload, u16> = BTreeMap::new();
    let mut stages = Vec::new();
    let mut packed_entries = Vec::with_capacity(entries.len());

    for entry in entries {
        let stage_index = if let Some(&idx) = stage_dedup.get(&entry.payload) {
            idx
        } else {
            let src_hash = blake3::blake3_hex(entry.payload.glsl.as_bytes());
            let (source_offset, source_len) = if let Some(&span) = source_dedup.get(&src_hash) {
                span
            } else {
                let offset = u32::try_from(bytes.len())
                    .map_err(|_| "GLSL archive exceeded u32 byte offset".to_owned())?;
                let len = u32::try_from(entry.payload.glsl.len())
                    .map_err(|_| "GLSL stage exceeded u32 byte length".to_owned())?;
                bytes.extend_from_slice(entry.payload.glsl.as_bytes());
                source_dedup.insert(src_hash, (offset, len));
                (offset, len)
            };
            let idx = u16::try_from(stages.len())
                .map_err(|_| "GLSL stage table exceeded u16".to_owned())?;
            stages.push(PackedStage {
                stage: entry.payload.stage,
                source_offset,
                source_len,
                uniforms: entry.payload.uniforms.clone(),
                textures: entry.payload.textures.clone(),
                vertex_attr_mask: entry.payload.vertex_attr_mask,
                uses_first_instance: entry.payload.uses_first_instance,
            });
            stage_dedup.insert(entry.payload, idx);
            idx
        };
        packed_entries.push(PackedEntry {
            key: entry.key,
            stage_index,
        });
    }

    let archive_blake3 = blake3::blake3_hex(&bytes);
    Ok(PackedGlslBucket {
        bytes,
        archive_blake3,
        stages,
        entries: packed_entries,
        shader_count,
    })
}

fn format_stages_array(const_name: &str, stages: &[PackedStage]) -> String {
    let mut out = String::new();
    writeln!(out, "#[rustfmt::skip]").ok();
    writeln!(out, "pub(crate) const {const_name}: &[BuiltinGlslStage] = &[").ok();
    for st in stages {
        write!(
            out,
            "    BuiltinGlslStage {{ stage: {}, source_offset: {}, source_len: {}, uniforms: &[",
            st.stage, st.source_offset, st.source_len
        )
        .ok();
        for u in &st.uniforms {
            write!(
                out,
                "GlslUniformBinding {{ group: {}, binding: {}, block_name: {:?} }}, ",
                u.group, u.binding, u.block_name
            )
            .ok();
        }
        out.push_str("], textures: &[");
        for t in &st.textures {
            write!(
                out,
                "GlslTextureBinding {{ tex_group: {}, tex_binding: {}, samp_group: {}, samp_binding: {}, uniform_name: {:?} }}, ",
                t.tex_group, t.tex_binding, t.samp_group, t.samp_binding, t.uniform_name
            )
            .ok();
        }
        writeln!(
            out,
            "], vertex_attr_mask: {:#x}, uses_first_instance: {} }},",
            st.vertex_attr_mask, st.uses_first_instance
        )
        .ok();
    }
    out.push_str("];\n");
    out
}

fn format_entries_array(const_name: &str, entries: &[PackedEntry]) -> String {
    let mut out = String::new();
    writeln!(out, "#[rustfmt::skip]").ok();
    writeln!(out, "pub(crate) const {const_name}: &[BuiltinGlslEntry] = &[").ok();
    for row in entries {
        writeln!(
            out,
            "    BuiltinGlslEntry {{ key: {:?}, stage_index: {} }},",
            row.key, row.stage_index
        )
        .ok();
    }
    out.push_str("];\n");
    out
}

fn render_glsl_table(
    flat: &PackedGlslBucket,
    uber: &PackedGlslBucket,
    effects: &PackedGlslBucket,
) -> String {
    let mut out = format!(
        "// Generated by `tools/shader-precompile --glsl`.\n\
         // Sorted GLSL ES 3.00 lookup tables and Naga reflection metadata for WebGL2 archives.\n\n\
         use crate::builtin_glsl::{{\n\
             BuiltinGlslEntry, BuiltinGlslStage, GlslTextureBinding, GlslUniformBinding,\n\
         }};\n\n\
         #[cfg_attr(not(test), allow(dead_code))]\n\
         pub(crate) const FLAT_ARCHIVE_BLAKE3: &str = {:?};\n\
         #[cfg_attr(not(test), allow(dead_code))]\n\
         pub(crate) const UBER_ARCHIVE_BLAKE3: &str = {:?};\n\
         #[cfg_attr(not(test), allow(dead_code))]\n\
         pub(crate) const EFFECTS_ARCHIVE_BLAKE3: &str = {:?};\n\n",
        flat.archive_blake3, uber.archive_blake3, effects.archive_blake3
    );
    out.push_str(&format_stages_array("FLAT_STAGES", &flat.stages));
    out.push('\n');
    out.push_str(&format_entries_array("FLAT_ENTRIES", &flat.entries));
    out.push('\n');
    out.push_str("#[cfg(any(feature = \"uber-shaders\", test))]\n");
    out.push_str(&format_stages_array("UBER_STAGES", &uber.stages));
    out.push('\n');
    out.push_str("#[cfg(any(feature = \"uber-shaders\", test))]\n");
    out.push_str(&format_entries_array("UBER_ENTRIES", &uber.entries));
    out.push('\n');
    out.push_str("#[cfg(any(feature = \"effects-shaders\", test))]\n");
    out.push_str(&format_stages_array("EFFECTS_STAGES", &effects.stages));
    out.push('\n');
    out.push_str("#[cfg(any(feature = \"effects-shaders\", test))]\n");
    out.push_str(&format_entries_array("EFFECTS_ENTRIES", &effects.entries));
    out
}

pub(crate) fn run_glsl(root: &Path, check_only: bool) -> Result<(), String> {
    let specs = load_webgl2_inventory(root);
    let buckets = [Bucket::Flat, Bucket::Uber, Bucket::Effects];
    let mut per_bucket: BTreeMap<Bucket, Vec<CompiledGlslEntry>> = BTreeMap::new();
    let mut per_bucket_shaders: BTreeMap<Bucket, usize> = BTreeMap::new();
    for b in buckets {
        per_bucket.insert(b, Vec::new());
        per_bucket_shaders.insert(b, 0);
    }

    for spec in &specs {
        let compiled = compile_glsl_spec(spec)?;
        *per_bucket_shaders.get_mut(&spec.bucket).unwrap() += 1;
        per_bucket.get_mut(&spec.bucket).unwrap().extend(compiled);
    }

    let mut seen_keys: BTreeMap<String, Bucket> = BTreeMap::new();
    for (bucket, entries) in &per_bucket {
        for entry in entries {
            if let Some(prev) = seen_keys.insert(entry.key.clone(), *bucket) {
                return Err(format!(
                    "GLSL key {} appears in both {:?} and {:?}",
                    entry.key, prev, bucket
                ));
            }
        }
    }

    let mut packed: BTreeMap<Bucket, PackedGlslBucket> = BTreeMap::new();
    for b in buckets {
        let entries = per_bucket.remove(&b).unwrap();
        let shader_count = per_bucket_shaders[&b];
        packed.insert(b, pack_glsl_bucket(shader_count, entries)?);
    }

    let rel_paths = [
        (Bucket::Flat, "crates/rune-gpu/src/shaders/builtin_flat_webgl2.glsl"),
        (Bucket::Uber, "crates/rune-gpu/src/shaders/uber_webgl2.glsl"),
        (Bucket::Effects, "crates/rune-gpu/src/shaders/effects_webgl2.glsl"),
    ];
    let mut total_bytes = 0usize;
    let mut total_entries = 0usize;
    let mut total_stages = 0usize;
    for (bucket, rel) in rel_paths {
        let data = &packed[&bucket];
        write_or_check(root, rel, &data.bytes, true, check_only)?;
        total_bytes += data.bytes.len();
        total_entries += data.entries.len();
        total_stages += data.stages.len();
        println!(
            "{} {:<52} {:>7} B  ({:>2} shaders, {:>3} keys, {:>2} unique GLSL stages)",
            if check_only { "ok   " } else { "wrote" },
            rel,
            data.bytes.len(),
            data.shader_count,
            data.entries.len(),
            data.stages.len(),
        );
    }

    let table = render_glsl_table(
        &packed[&Bucket::Flat],
        &packed[&Bucket::Uber],
        &packed[&Bucket::Effects],
    );
    write_or_check(
        root,
        "crates/rune-gpu/src/glsl_table.rs",
        table.as_bytes(),
        true,
        check_only,
    )?;

    println!(
        "summary: {} shaders, {} lookup keys, {} unique GLSL ES 3.00 stages, {} bytes total",
        specs.len(),
        total_entries,
        total_stages,
        total_bytes,
    );
    Ok(())
}
