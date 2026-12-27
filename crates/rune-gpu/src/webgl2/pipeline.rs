//! Direct WebGL2 shader modules (backed by `crate::builtin_glsl`), bind-group layouts, bind
//! groups, pipeline layouts, and render pipelines (with UBO/sampler/vertex-attribute reflection
//! and optional `KHR_parallel_shader_compile` deferred linking).

use core::cell::RefCell;
use core::fmt;
use std::rc::Rc;

use web_sys::{WebGl2RenderingContext as Gl, WebGlProgram, WebGlShader, WebGlUniformLocation};

use crate::builtin_glsl::{
    GLSL_STAGE_FRAGMENT, GLSL_STAGE_VERTEX, ResolvedGlslStage, lookup_builtin_glsl_by_hash,
};
use crate::types::{
    BindGroupLayoutEntry, BindingType, BlendState, BufferAddress, BufferSize, ColorTargetState,
    ColorWrites, CompilationInfo, DepthStencilState, Label, PrimitiveState,
    ShaderModuleDescriptor, ShaderSource, VertexBufferLayout, VertexStepMode,
};

use super::context::{
    GlCachedProgram, GlContext, GlDevice, PendingLink, SRGB_PRESENT_FS, SRGB_PRESENT_VS,
    finalize_program_link,
};
use super::program_cache::GlProgramKey;
use super::resources::{GlBuffer, GlSampler, GlTextureView};
use super::{
    GlVertexAttrFormat, cull_mode_to_gl, front_face_to_gl, topology_to_gl, vertex_format_to_gl,
};

/// WebGL2 shader module storing only the canonical BLAKE3 digest of its WGSL source.
#[derive(Clone, Debug)]
pub struct GlShaderModule {
    pub(crate) hash: rune_core::blake3::Hash,
    #[allow(dead_code)]
    pub(crate) label: Option<Rc<str>>,
}

impl PartialEq for GlShaderModule {
    fn eq(&self, other: &Self) -> bool {
        self.hash == other.hash
    }
}
impl Eq for GlShaderModule {}

impl GlShaderModule {
    pub fn get_compilation_info(&self) -> core::future::Ready<CompilationInfo> {
        core::future::ready(CompilationInfo { messages: Vec::new() })
    }
}

#[derive(Clone, Debug)]
pub struct GlBindGroupLayout {
    pub(crate) entries: Rc<[BindGroupLayoutEntry]>,
    /// Ascending binding numbers of entries with `has_dynamic_offset == true`.
    pub(crate) dynamic_bindings: Rc<[u32]>,
}

impl PartialEq for GlBindGroupLayout {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.entries, &other.entries)
    }
}
impl Eq for GlBindGroupLayout {}

impl GlBindGroupLayout {
    pub(crate) fn dynamic_offset_index(&self, binding: u32) -> Option<usize> {
        self.dynamic_bindings.binary_search(&binding).ok()
    }
}

#[derive(Clone, Debug)]
pub enum GlBoundResource {
    Buffer {
        buffer: GlBuffer,
        offset: BufferAddress,
        size: Option<BufferSize>,
    },
    Sampler(GlSampler),
    TextureView(GlTextureView),
    ExternalTexture,
}

#[derive(Clone, Debug)]
pub struct GlBindGroup {
    pub(crate) layout: GlBindGroupLayout,
    pub(crate) entries: Rc<[(u32, GlBoundResource)]>,
}

impl PartialEq for GlBindGroup {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.entries, &other.entries)
    }
}
impl Eq for GlBindGroup {}

impl GlBindGroup {
    pub(crate) fn get(&self, binding: u32) -> Option<&GlBoundResource> {
        let idx = self.entries.binary_search_by_key(&binding, |&(b, _)| b).ok()?;
        Some(&self.entries[idx].1)
    }
}

#[derive(Clone, Debug)]
pub struct GlPipelineLayout {
    pub(crate) bind_group_layouts: Rc<[Option<GlBindGroupLayout>]>,
}

impl PartialEq for GlPipelineLayout {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.bind_group_layouts, &other.bind_group_layouts)
    }
}
impl Eq for GlPipelineLayout {}

/// One UBO slot bound at link time via `gl.uniformBlockBinding`.
#[derive(Clone, Copy, Debug)]
pub(crate) struct GlUboSlot {
    pub(crate) group: u8,
    pub(crate) binding: u8,
    pub(crate) ubo_index: u32,
}

/// One combined texture(+optional sampler) unit bound at link time via `gl.uniform1i`.
#[derive(Clone, Copy, Debug)]
pub(crate) struct GlTexSlot {
    pub(crate) tex_group: u8,
    pub(crate) tex_binding: u8,
    pub(crate) samp_group: u8,
    pub(crate) samp_binding: u8,
    pub(crate) unit: u32,
}

/// Link-time resolved uniform block & texture unit bindings for a WebGL2 program.
#[derive(Debug)]
pub(crate) struct GlLinkedBindings {
    pub(crate) ubo_slots: Vec<GlUboSlot>,
    pub(crate) tex_slots: Vec<GlTexSlot>,
    pub(crate) first_instance_loc: Option<WebGlUniformLocation>,
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct GlVertexAttr {
    pub(crate) location: u32,
    pub(crate) offset: u64,
    pub(crate) fmt: GlVertexAttrFormat,
}

#[derive(Clone, Debug)]
pub(crate) struct GlVertexBufferDesc {
    pub(crate) slot: u32,
    pub(crate) array_stride: u64,
    pub(crate) step_mode: VertexStepMode,
    pub(crate) attrs: Vec<GlVertexAttr>,
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct GlColorTarget {
    pub(crate) blend: Option<BlendState>,
    pub(crate) write_mask: ColorWrites,
}

pub(crate) struct GlRenderPipelineInner {
    pub(crate) ctx: Rc<GlContext>,
    pub(crate) program: Option<Rc<GlCachedProgram>>,
    pub(crate) layout: Option<GlPipelineLayout>,
    pub(crate) vertex_buffers: Vec<GlVertexBufferDesc>,
    pub(crate) vertex_attr_mask: u32,
    pub(crate) topology: u32,
    pub(crate) front_face: u32,
    pub(crate) cull_mode: Option<u32>,
    pub(crate) color_targets: Vec<Option<GlColorTarget>>,
    pub(crate) depth_stencil: Option<DepthStencilState>,
}

#[derive(Clone)]
pub struct GlRenderPipeline {
    pub(crate) inner: Rc<GlRenderPipelineInner>,
}

impl fmt::Debug for GlRenderPipeline {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlRenderPipeline")
            .field("valid", &self.inner.program.is_some())
            .finish()
    }
}
impl PartialEq for GlRenderPipeline {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.inner, &other.inner)
    }
}
impl Eq for GlRenderPipeline {}

impl GlRenderPipeline {
    #[must_use]
    pub fn get_bind_group_layout(&self, index: u32) -> GlBindGroupLayout {
        if let Some(layout) = &self.inner.layout
            && let Some(Some(bgl)) = layout.bind_group_layouts.get(index as usize)
        {
            return bgl.clone();
        }
        GlBindGroupLayout {
            entries: Rc::from([]),
            dynamic_bindings: Rc::from([]),
        }
    }
}

#[derive(Clone, Debug)]
pub struct GlComputePipeline {
    pub(crate) id: u64,
}
impl PartialEq for GlComputePipeline {
    fn eq(&self, other: &Self) -> bool { self.id == other.id }
}
impl Eq for GlComputePipeline {}
impl GlComputePipeline {
    #[must_use]
    pub fn get_bind_group_layout(&self, _index: u32) -> GlBindGroupLayout {
        GlBindGroupLayout { entries: Rc::from([]), dynamic_bindings: Rc::from([]) }
    }
}

pub(crate) fn resolve_linked_bindings(
    gl: &Gl,
    program: &WebGlProgram,
    vs: ResolvedGlslStage,
    fs: Option<ResolvedGlslStage>,
) -> GlLinkedBindings {
    let mut ubo_slots: Vec<GlUboSlot> = Vec::new();
    let mut register_uniforms = |stage: ResolvedGlslStage| {
        for u in stage.uniforms {
            let block_idx = gl.get_uniform_block_index(program, u.block_name);
            if block_idx == Gl::INVALID_INDEX {
                continue;
            }
            let ubo_index = if let Some(existing) = ubo_slots
                .iter()
                .find(|s| s.group == u.group && s.binding == u.binding)
            {
                existing.ubo_index
            } else {
                let idx = ubo_slots.len() as u32;
                ubo_slots.push(GlUboSlot {
                    group: u.group,
                    binding: u.binding,
                    ubo_index: idx,
                });
                idx
            };
            gl.uniform_block_binding(program, block_idx, ubo_index);
        }
    };
    register_uniforms(vs);
    if let Some(fs_stage) = fs {
        register_uniforms(fs_stage);
    }

    let mut tex_slots: Vec<GlTexSlot> = Vec::new();
    let mut used_program = false;
    let mut register_textures = |stage: ResolvedGlslStage| {
        for t in stage.textures {
            let Some(loc) = gl.get_uniform_location(program, t.uniform_name) else {
                continue;
            };
            let unit = if let Some(existing) = tex_slots.iter().find(|s| {
                s.tex_group == t.tex_group
                    && s.tex_binding == t.tex_binding
                    && s.samp_group == t.samp_group
                    && s.samp_binding == t.samp_binding
            }) {
                existing.unit
            } else {
                let u = tex_slots.len() as u32;
                tex_slots.push(GlTexSlot {
                    tex_group: t.tex_group,
                    tex_binding: t.tex_binding,
                    samp_group: t.samp_group,
                    samp_binding: t.samp_binding,
                    unit: u,
                });
                u
            };
            if !used_program {
                gl.use_program(Some(program));
                used_program = true;
            }
            gl.uniform1i(Some(&loc), unit as i32);
        }
    };
    register_textures(vs);
    if let Some(fs_stage) = fs {
        register_textures(fs_stage);
    }
    if used_program {
        gl.use_program(None);
    }

    let first_instance_loc = if vs.uses_first_instance {
        gl.get_uniform_location(program, "naga_vs_first_instance")
    } else {
        None
    };

    GlLinkedBindings {
        ubo_slots,
        tex_slots,
        first_instance_loc,
    }
}

pub(crate) struct GlRenderPipelineSpec<'a> {
    pub(crate) label: Label<'a>,
    pub(crate) layout: Option<&'a GlPipelineLayout>,
    pub(crate) vs_module: &'a GlShaderModule,
    pub(crate) vs_entry: Option<&'a str>,
    pub(crate) vs_constants: &'a [(&'a str, f64)],
    pub(crate) vertex_buffers: &'a [Option<VertexBufferLayout<'a>>],
    pub(crate) primitive: PrimitiveState,
    pub(crate) depth_stencil: Option<DepthStencilState>,
    pub(crate) fs_module: Option<&'a GlShaderModule>,
    pub(crate) fs_entry: Option<&'a str>,
    pub(crate) fs_constants: &'a [(&'a str, f64)],
    pub(crate) targets: &'a [Option<ColorTargetState>],
}

impl GlDevice {
    #[must_use]
    pub fn create_shader_module(&self, desc: ShaderModuleDescriptor<'_>) -> GlShaderModule {
        let code = match &desc.source {
            ShaderSource::Wgsl(wgsl) => wgsl.as_ref(),
            ShaderSource::Dummy(_) => "",
        };
        GlShaderModule {
            hash: crate::shader_hash::source_hash(code),
            label: desc.label.map(Rc::from),
        }
    }

    #[must_use]
    pub fn create_bind_group_layout(
        &self,
        entries: &[BindGroupLayoutEntry],
    ) -> GlBindGroupLayout {
        let mut dynamic_bindings: Vec<u32> = entries
            .iter()
            .filter_map(|e| match e.ty {
                BindingType::Buffer { has_dynamic_offset: true, .. } => Some(e.binding),
                _ => None,
            })
            .collect();
        dynamic_bindings.sort_unstable();
        GlBindGroupLayout {
            entries: Rc::from(entries),
            dynamic_bindings: Rc::from(dynamic_bindings),
        }
    }

    #[must_use]
    pub fn create_bind_group(
        &self,
        layout: &GlBindGroupLayout,
        mut entries: Vec<(u32, GlBoundResource)>,
    ) -> GlBindGroup {
        entries.sort_by_key(|&(b, _)| b);
        GlBindGroup {
            layout: layout.clone(),
            entries: Rc::from(entries),
        }
    }

    #[must_use]
    pub fn create_pipeline_layout(
        &self,
        layouts: &[Option<&GlBindGroupLayout>],
    ) -> GlPipelineLayout {
        let owned: Vec<Option<GlBindGroupLayout>> =
            layouts.iter().map(|opt| opt.cloned()).collect();
        GlPipelineLayout {
            bind_group_layouts: Rc::from(owned),
        }
    }

    #[must_use]
    pub(crate) fn create_render_pipeline_gl(
        &self,
        spec: &GlRenderPipelineSpec<'_>,
    ) -> GlRenderPipeline {
        let label_str = spec.label.unwrap_or("unnamed");
        let invalid = |msg: String| {
            self.ctx.error_hub.report_validation(msg);
            GlRenderPipeline {
                inner: Rc::new(GlRenderPipelineInner {
                    ctx: Rc::clone(&self.ctx),
                    program: None,
                    layout: spec.layout.cloned(),
                    vertex_buffers: Vec::new(),
                    vertex_attr_mask: 0,
                    topology: topology_to_gl(spec.primitive.topology),
                    front_face: front_face_to_gl(spec.primitive.front_face),
                    cull_mode: cull_mode_to_gl(spec.primitive.cull_mode),
                    color_targets: Vec::new(),
                    depth_stencil: spec.depth_stencil.clone(),
                }),
            }
        };

        let Some(vs_stage) = lookup_builtin_glsl_by_hash(
            &spec.vs_module.hash,
            GLSL_STAGE_VERTEX,
            spec.vs_entry,
            spec.vs_constants,
        ) else {
            return invalid(format!(
                "WebGL2 pipeline `{label_str}`: missing precompiled GLSL ES 3.00 vertex stage (entry={:?}, hash={})",
                spec.vs_entry,
                &spec.vs_module.hash.to_hex()[..16]
            ));
        };

        let fs_stage = if let Some(fs_mod) = spec.fs_module {
            match lookup_builtin_glsl_by_hash(
                &fs_mod.hash,
                GLSL_STAGE_FRAGMENT,
                spec.fs_entry,
                spec.fs_constants,
            ) {
                Some(st) => Some(st),
                None => {
                    return invalid(format!(
                        "WebGL2 pipeline `{label_str}`: missing precompiled GLSL ES 3.00 fragment stage (entry={:?}, hash={})",
                        spec.fs_entry,
                        &fs_mod.hash.to_hex()[..16]
                    ));
                }
            }
        } else {
            None
        };

        let gl = &self.ctx.gl;
        if self.is_lost() {
            return invalid(format!("WebGL2 pipeline `{label_str}`: context lost"));
        }
        const EMPTY_FS: &str = "#version 300 es\nprecision highp float;\nvoid main() {}\n";
        let fs_src = fs_stage.map_or(EMPTY_FS, |s| s.source);
        let prog_key = GlProgramKey::from_sources(vs_stage.source, fs_src);

        let cached_program = if let Some(hit) = self.ctx.program_cache.borrow().get(&prog_key).cloned() {
            hit
        } else {
            let Some(vs_shader) = gl.create_shader(Gl::VERTEX_SHADER) else {
                return invalid(format!("WebGL2 pipeline `{label_str}`: createShader(VS) returned null"));
            };
            gl.shader_source(&vs_shader, vs_stage.source);
            gl.compile_shader(&vs_shader);

            let Some(fs_shader) = gl.create_shader(Gl::FRAGMENT_SHADER) else {
                gl.delete_shader(Some(&vs_shader));
                return invalid(format!("WebGL2 pipeline `{label_str}`: createShader(FS) returned null"));
            };
            gl.shader_source(&fs_shader, fs_src);
            gl.compile_shader(&fs_shader);

            let Some(program) = gl.create_program() else {
                gl.delete_shader(Some(&vs_shader));
                gl.delete_shader(Some(&fs_shader));
                return invalid(format!("WebGL2 pipeline `{label_str}`: createProgram returned null"));
            };
            gl.attach_shader(&program, &vs_shader);
            gl.attach_shader(&program, &fs_shader);
            gl.link_program(&program);

            let linked_slot = Rc::new(RefCell::new(None));
            if self.ctx.defer_links.get() && self.ctx.has_parallel_compile {
                self.ctx.pending_links.borrow_mut().push(PendingLink {
                    key: prog_key,
                    program: program.clone(),
                    vs_shader,
                    fs_shader,
                    label: label_str.to_owned(),
                    vs_stage,
                    fs_stage,
                    target_slot: Rc::clone(&linked_slot),
                });
                let entry = GlCachedProgram::new(
                    self.ctx.alloc_resource_id(),
                    prog_key,
                    gl.clone(),
                    program,
                    linked_slot,
                );
                self.ctx.program_cache.borrow_mut().insert(prog_key, Rc::clone(&entry));
                entry
            } else {
                match finalize_program_link(
                    gl,
                    &program,
                    &vs_shader,
                    &fs_shader,
                    label_str,
                    vs_stage,
                    fs_stage,
                ) {
                    Ok(bindings) => {
                        self.ctx.state_cache.borrow_mut().note_program_unbound();
                        *linked_slot.borrow_mut() = Some(bindings);
                        let entry = GlCachedProgram::new(
                            self.ctx.alloc_resource_id(),
                            prog_key,
                            gl.clone(),
                            program,
                            linked_slot,
                        );
                        self.ctx.program_cache.borrow_mut().insert(prog_key, Rc::clone(&entry));
                        entry
                    }
                    Err(err) => {
                        gl.delete_program(Some(&program));
                        return invalid(err);
                    }
                }
            }
        };

        let mut vertex_buffers = Vec::new();
        let mut attr_mask = 0u32;
        for (slot_idx, vb_opt) in spec.vertex_buffers.iter().enumerate() {
            let Some(vb) = vb_opt else { continue };
            let mut attrs = Vec::with_capacity(vb.attributes.len());
            for a in vb.attributes {
                if let Some(fmt) = vertex_format_to_gl(a.format) {
                    if a.shader_location < 32 {
                        attr_mask |= 1u32 << a.shader_location;
                    }
                    attrs.push(GlVertexAttr {
                        location: a.shader_location,
                        offset: a.offset,
                        fmt,
                    });
                }
            }
            vertex_buffers.push(GlVertexBufferDesc {
                slot: slot_idx as u32,
                array_stride: vb.array_stride,
                step_mode: vb.step_mode,
                attrs,
            });
        }

        let color_targets = spec
            .targets
            .iter()
            .map(|t| {
                t.as_ref().map(|ct| GlColorTarget {
                    blend: ct.blend,
                    write_mask: ct.write_mask,
                })
            })
            .collect();

        GlRenderPipeline {
            inner: Rc::new(GlRenderPipelineInner {
                ctx: Rc::clone(&self.ctx),
                program: Some(cached_program),
                layout: spec.layout.cloned(),
                vertex_buffers,
                vertex_attr_mask: attr_mask & vs_stage.vertex_attr_mask,
                topology: topology_to_gl(spec.primitive.topology),
                front_face: front_face_to_gl(spec.primitive.front_face),
                cull_mode: cull_mode_to_gl(spec.primitive.cull_mode),
                color_targets,
                depth_stencil: spec.depth_stencil.clone(),
            }),
        }
    }

    #[must_use]
    pub fn create_compute_pipeline_gl(&self) -> GlComputePipeline {
        self.ctx
            .error_hub
            .report_validation("WebGL2 does not support compute pipelines");
        GlComputePipeline { id: 0 }
    }
}

/// One WebGL2 shader program undergoing staggered per-turn compilation (`compile_vs` ->
/// `compile_fs` -> `link` -> `finalize`) into `GlContext::program_cache` (or
/// `srgb_present_program`). Dropping an unfinalized instance cleans up every partial
/// `WebGlShader` / `WebGlProgram` immediately so page quit or error never leaks GL objects.
pub struct GlStagedProgram {
    ctx: Rc<GlContext>,
    key: GlProgramKey,
    label: String,
    vs_stage: Option<ResolvedGlslStage>,
    fs_stage: Option<ResolvedGlslStage>,
    vs_src: &'static str,
    fs_src: &'static str,
    is_srgb_present: bool,
    vs_shader: Option<WebGlShader>,
    fs_shader: Option<WebGlShader>,
    program: Option<WebGlProgram>,
    finalized: bool,
}

impl GlStagedProgram {
    pub(crate) fn from_builtin_wgsl(
        ctx: Rc<GlContext>,
        label: &str,
        vs_wgsl: &str,
        vs_entry: &str,
        fs_wgsl: &str,
        fs_entry: &str,
    ) -> Result<Option<Self>, String> {
        let vs_hash = crate::shader_hash::source_hash(vs_wgsl);
        let vs_stage = lookup_builtin_glsl_by_hash(&vs_hash, GLSL_STAGE_VERTEX, Some(vs_entry), &[])
            .ok_or_else(|| {
                format!(
                    "WebGL2 warm `{label}`: missing precompiled GLSL ES 3.00 vertex stage (entry={vs_entry})"
                )
            })?;
        let fs_hash = crate::shader_hash::source_hash(fs_wgsl);
        let fs_stage = lookup_builtin_glsl_by_hash(&fs_hash, GLSL_STAGE_FRAGMENT, Some(fs_entry), &[])
            .ok_or_else(|| {
                format!(
                    "WebGL2 warm `{label}`: missing precompiled GLSL ES 3.00 fragment stage (entry={fs_entry})"
                )
            })?;
        let key = GlProgramKey::from_sources(vs_stage.source, fs_stage.source);
        if ctx.program_cache.borrow().contains(&key) {
            return Ok(None);
        }
        Ok(Some(Self {
            ctx,
            key,
            label: label.to_owned(),
            vs_stage: Some(vs_stage),
            fs_stage: Some(fs_stage),
            vs_src: vs_stage.source,
            fs_src: fs_stage.source,
            is_srgb_present: false,
            vs_shader: None,
            fs_shader: None,
            program: None,
            finalized: false,
        }))
    }

    pub(crate) fn srgb_present(ctx: Rc<GlContext>) -> Option<Self> {
        if ctx.srgb_present_program.borrow().is_some() {
            return None;
        }
        Some(Self {
            ctx,
            key: GlProgramKey::from_sources(SRGB_PRESENT_VS, SRGB_PRESENT_FS),
            label: "srgb_present".into(),
            vs_stage: None,
            fs_stage: None,
            vs_src: SRGB_PRESENT_VS,
            fs_src: SRGB_PRESENT_FS,
            is_srgb_present: true,
            vs_shader: None,
            fs_shader: None,
            program: None,
            finalized: false,
        })
    }

    #[must_use]
    pub fn key(&self) -> GlProgramKey {
        self.key
    }

    #[must_use]
    pub fn label(&self) -> &str {
        &self.label
    }

    pub fn compile_vs(&mut self) -> Result<(), String> {
        if self.ctx.is_lost() {
            return Err(format!("WebGL2 `{}`: context lost", self.label));
        }
        let gl = &self.ctx.gl;
        let vs = gl
            .create_shader(Gl::VERTEX_SHADER)
            .ok_or_else(|| format!("WebGL2 `{}`: createShader(VS) returned null", self.label))?;
        gl.shader_source(&vs, self.vs_src);
        gl.compile_shader(&vs);
        self.vs_shader = Some(vs);
        Ok(())
    }

    pub fn compile_fs(&mut self) -> Result<(), String> {
        if self.ctx.is_lost() {
            return Err(format!("WebGL2 `{}`: context lost", self.label));
        }
        let gl = &self.ctx.gl;
        let fs = gl
            .create_shader(Gl::FRAGMENT_SHADER)
            .ok_or_else(|| format!("WebGL2 `{}`: createShader(FS) returned null", self.label))?;
        gl.shader_source(&fs, self.fs_src);
        gl.compile_shader(&fs);
        self.fs_shader = Some(fs);
        Ok(())
    }

    pub fn link(&mut self) -> Result<(), String> {
        if self.ctx.is_lost() {
            return Err(format!("WebGL2 `{}`: context lost", self.label));
        }
        let gl = &self.ctx.gl;
        let vs = self
            .vs_shader
            .as_ref()
            .ok_or_else(|| format!("WebGL2 `{}`: VS not compiled before link", self.label))?;
        let fs = self
            .fs_shader
            .as_ref()
            .ok_or_else(|| format!("WebGL2 `{}`: FS not compiled before link", self.label))?;
        let prog = gl
            .create_program()
            .ok_or_else(|| format!("WebGL2 `{}`: createProgram returned null", self.label))?;
        gl.attach_shader(&prog, vs);
        gl.attach_shader(&prog, fs);
        gl.link_program(&prog);
        self.program = Some(prog);
        Ok(())
    }

    pub fn finalize(mut self) -> Result<(), String> {
        if self.ctx.is_lost() {
            return Err(format!("WebGL2 `{}`: context lost", self.label));
        }
        let gl = &self.ctx.gl;
        let vs = self
            .vs_shader
            .take()
            .ok_or_else(|| format!("WebGL2 `{}`: VS missing at finalize", self.label))?;
        let fs = self
            .fs_shader
            .take()
            .ok_or_else(|| format!("WebGL2 `{}`: FS missing at finalize", self.label))?;
        let prog = self
            .program
            .take()
            .ok_or_else(|| format!("WebGL2 `{}`: program missing at finalize", self.label))?;

        if self.is_srgb_present {
            let linked = gl
                .get_program_parameter(&prog, Gl::LINK_STATUS)
                .as_bool()
                .unwrap_or(false);
            let err = if linked {
                None
            } else {
                let plog = gl.get_program_info_log(&prog).unwrap_or_default();
                let vlog = gl.get_shader_info_log(&vs).unwrap_or_default();
                let flog = gl.get_shader_info_log(&fs).unwrap_or_default();
                Some(format!(
                    "WebGL2 srgb_present shader failed: {plog} (vs: {vlog}; fs: {flog})"
                ))
            };
            gl.detach_shader(&prog, &vs);
            gl.detach_shader(&prog, &fs);
            gl.delete_shader(Some(&vs));
            gl.delete_shader(Some(&fs));
            self.finalized = true;
            if let Some(msg) = err {
                gl.delete_program(Some(&prog));
                return Err(msg);
            }
            let _ = self.ctx.install_srgb_present_program(prog);
            return Ok(());
        }

        let vs_stage = self
            .vs_stage
            .ok_or_else(|| format!("WebGL2 `{}`: missing VS stage metadata", self.label))?;
        let res = finalize_program_link(
            gl,
            &prog,
            &vs,
            &fs,
            &self.label,
            vs_stage,
            self.fs_stage,
        );
        self.finalized = true;
        match res {
            Ok(bindings) => {
                self.ctx.state_cache.borrow_mut().note_program_unbound();
                if self.ctx.program_cache.borrow().contains(&self.key) {
                    gl.delete_program(Some(&prog));
                } else {
                    let entry = GlCachedProgram::new(
                        self.ctx.alloc_resource_id(),
                        self.key,
                        gl.clone(),
                        prog,
                        Rc::new(RefCell::new(Some(bindings))),
                    );
                    self.ctx.program_cache.borrow_mut().insert(self.key, entry);
                }
                Ok(())
            }
            Err(err) => {
                gl.delete_program(Some(&prog));
                Err(err)
            }
        }
    }
}

impl Drop for GlStagedProgram {
    fn drop(&mut self) {
        if self.finalized {
            return;
        }
        let gl = &self.ctx.gl;
        if let Some(prog) = self.program.take() {
            if let Some(vs) = &self.vs_shader {
                gl.detach_shader(&prog, vs);
            }
            if let Some(fs) = &self.fs_shader {
                gl.detach_shader(&prog, fs);
            }
            gl.delete_program(Some(&prog));
        }
        if let Some(vs) = self.vs_shader.take() {
            gl.delete_shader(Some(&vs));
        }
        if let Some(fs) = self.fs_shader.take() {
            gl.delete_shader(Some(&fs));
        }
    }
}
