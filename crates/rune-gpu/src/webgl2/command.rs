//! WebGL2 command encoder, recorded command stream, render pass, and GL execution engine.

use core::cell::RefCell;
use core::fmt;
use core::hash::{Hash, Hasher};
use core::marker::PhantomData;
use core::num::NonZeroU64;
use core::ops::{Range, RangeBounds};
use std::rc::Rc;

use web_sys::{WebGl2RenderingContext as Gl, WebGlFramebuffer};

use crate::bundle::PassContext;
use crate::types::{
    BufferAddress, BufferAsyncError, Color, ColorWrites, CommandEncoderDescriptor, DeviceKey,
    DynamicOffset, Extent3d, IndexFormat, Label, LoadOp, MapMode, Operations, Origin3d,
    TexelCopyBufferLayout, TexelCopyTextureInfo, TextureAspect, VertexStepMode,
};
use crate::webgpu::next_encoder_identity;

use super::context::{FboKey, GlContext, GlDevice};
use super::pipeline::{GlBindGroup, GlBoundResource, GlComputePipeline, GlRenderPipeline};
use super::resources::{
    GlBuffer, GlBufferSlice, GlTexture, GlTextureBacking, GlTextureView, write_texture_impl,
};
use super::state_cache::{BoundVao, CachedVertexAttrib, GlStateCache};
use super::{
    blend_factor_to_gl, blend_op_to_gl, compare_func_to_gl, index_format_to_gl, stencil_op_to_gl,
    texture_format_to_gl,
};

/// Small inline dynamic-offset storage so `RenderPass::set_bind_group` avoids heap allocation for
/// the common `<= 4` dynamic UBO offsets case.
pub(crate) struct InlineOffsets {
    len: u8,
    inline: [DynamicOffset; 4],
    overflow: Option<Vec<DynamicOffset>>,
}

impl InlineOffsets {
    #[inline]
    fn from_slice(offsets: &[DynamicOffset]) -> Self {
        if offsets.len() <= 4 {
            let mut inline = [0u32; 4];
            inline[..offsets.len()].copy_from_slice(offsets);
            Self {
                len: offsets.len() as u8,
                inline,
                overflow: None,
            }
        } else {
            Self {
                len: 0,
                inline: [0; 4],
                overflow: Some(offsets.to_vec()),
            }
        }
    }

    #[inline]
    fn as_slice(&self) -> &[DynamicOffset] {
        match &self.overflow {
            Some(v) => v.as_slice(),
            None => &self.inline[..self.len as usize],
        }
    }
}

pub(crate) struct GlPendingBufferMap {
    pub(crate) buffer: GlBuffer,
    pub(crate) mode: MapMode,
    pub(crate) offset: BufferAddress,
    pub(crate) size: BufferAddress,
    pub(crate) callback: Box<dyn FnOnce(Result<(), BufferAsyncError>) + 'static>,
}

pub(crate) type GlWorkDoneCallback = Box<dyn FnOnce() + 'static>;

#[derive(Clone)]
pub(crate) struct GlColorAttachment {
    pub(crate) view: GlTextureView,
    pub(crate) ops: Operations<Color>,
}

#[derive(Clone)]
pub(crate) struct GlDepthStencilAttachment {
    pub(crate) view: GlTextureView,
    pub(crate) depth_ops: Option<Operations<f32>>,
    pub(crate) stencil_ops: Option<Operations<u32>>,
}

pub(crate) enum GlPassOp {
    SetPipeline(GlRenderPipeline),
    SetBindGroup {
        index: u32,
        bind_group: Option<GlBindGroup>,
        offsets: InlineOffsets,
    },
    SetVertexBuffer {
        slot: u32,
        buffer: GlBuffer,
        offset: BufferAddress,
    },
    SetIndexBuffer {
        buffer: GlBuffer,
        offset: BufferAddress,
        format: IndexFormat,
    },
    SetViewport {
        x: f32,
        y: f32,
        w: f32,
        h: f32,
        min_depth: f32,
        max_depth: f32,
    },
    SetScissor {
        x: u32,
        y: u32,
        w: u32,
        h: u32,
    },
    SetBlendConstant(Color),
    SetStencilReference(u32),
    Draw {
        vertices: Range<u32>,
        instances: Range<u32>,
    },
    DrawIndexed {
        indices: Range<u32>,
        base_vertex: i32,
        instances: Range<u32>,
    },
}

pub(crate) enum GlCommand {
    RenderPass {
        colors: Vec<Option<GlColorAttachment>>,
        depth_stencil: Option<GlDepthStencilAttachment>,
        ops: Vec<GlPassOp>,
    },
    CopyBufferToBuffer {
        src: GlBuffer,
        src_offset: BufferAddress,
        dst: GlBuffer,
        dst_offset: BufferAddress,
        size: BufferAddress,
    },
    CopyBufferToTexture {
        src: GlBuffer,
        src_layout: TexelCopyBufferLayout,
        dst: GlTexture,
        dst_mip: u32,
        dst_origin: Origin3d,
        size: Extent3d,
    },
    CopyTextureToBuffer {
        src: GlTexture,
        src_mip: u32,
        src_origin: Origin3d,
        dst: GlBuffer,
        dst_layout: TexelCopyBufferLayout,
        size: Extent3d,
    },
    CopyTextureToTexture {
        src: GlTexture,
        src_mip: u32,
        src_origin: Origin3d,
        dst: GlTexture,
        dst_mip: u32,
        dst_origin: Origin3d,
        size: Extent3d,
    },
    ClearBuffer {
        buffer: GlBuffer,
        offset: BufferAddress,
        size: BufferAddress,
    },
}

pub struct GlCommandBuffer {
    commands: Vec<GlCommand>,
    pending_maps: Vec<GlPendingBufferMap>,
    work_done: Vec<GlWorkDoneCallback>,
}

impl fmt::Debug for GlCommandBuffer {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlCommandBuffer")
            .field("commands", &self.commands.len())
            .finish()
    }
}

impl GlCommandBuffer {
    pub(crate) fn take_for_submit(
        &mut self,
    ) -> (Vec<GlCommand>, Vec<GlPendingBufferMap>, Vec<GlWorkDoneCallback>) {
        (
            core::mem::take(&mut self.commands),
            core::mem::take(&mut self.pending_maps),
            core::mem::take(&mut self.work_done),
        )
    }
}

impl Drop for GlCommandBuffer {
    fn drop(&mut self) {
        for map in core::mem::take(&mut self.pending_maps) {
            (map.callback)(Err(BufferAsyncError));
        }
        self.work_done.clear();
    }
}

pub struct GlCommandEncoder {
    id: NonZeroU64,
    ctx: Rc<GlContext>,
    commands: Rc<RefCell<Vec<GlCommand>>>,
    pending_maps: RefCell<Vec<GlPendingBufferMap>>,
    work_done: RefCell<Vec<GlWorkDoneCallback>>,
    deferred_destroys: RefCell<Vec<GlBuffer>>,
}

impl fmt::Debug for GlCommandEncoder {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlCommandEncoder").field("id", &self.id).finish()
    }
}
impl PartialEq for GlCommandEncoder {
    fn eq(&self, other: &Self) -> bool { self.id == other.id }
}
impl Eq for GlCommandEncoder {}
impl Hash for GlCommandEncoder {
    fn hash<H: Hasher>(&self, state: &mut H) { self.id.hash(state); }
}

impl Drop for GlCommandEncoder {
    fn drop(&mut self) {
        for map in core::mem::take(&mut *self.pending_maps.borrow_mut()) {
            (map.callback)(Err(BufferAsyncError));
        }
        for buf in core::mem::take(&mut *self.deferred_destroys.borrow_mut()) {
            buf.destroy();
        }
    }
}

impl GlCommandEncoder {
    pub fn defer_destroy_buffer(&self, buffer: GlBuffer) {
        self.deferred_destroys.borrow_mut().push(buffer);
    }

    pub(crate) fn begin_render_pass_gl<'a>(
        &'a mut self,
        colors: Vec<Option<GlColorAttachment>>,
        depth_stencil: Option<GlDepthStencilAttachment>,
        context: PassContext,
    ) -> GlRenderPass<'a> {
        GlRenderPass {
            ctx: Rc::clone(&self.ctx),
            commands: Some(Rc::clone(&self.commands)),
            colors,
            depth_stencil,
            ops: Vec::new(),
            bundle_target: (DeviceKey(self.ctx.identity), context),
            has_pipeline: false,
            has_index_buffer: false,
            _marker: PhantomData,
        }
    }

    #[must_use]
    pub fn begin_compute_pass_gl<'a>(&'a mut self) -> GlComputePass<'a> {
        GlComputePass { _marker: PhantomData }
    }

    pub fn copy_buffer_to_buffer(
        &mut self,
        src: &GlBuffer,
        src_offset: BufferAddress,
        dst: &GlBuffer,
        dst_offset: BufferAddress,
        copy_size: Option<BufferAddress>,
    ) {
        let size = copy_size.unwrap_or_else(|| src.size().saturating_sub(src_offset));
        self.commands.borrow_mut().push(GlCommand::CopyBufferToBuffer {
            src: src.clone(),
            src_offset,
            dst: dst.clone(),
            dst_offset,
            size,
        });
    }

    pub fn copy_buffer_to_texture(
        &mut self,
        src: &GlBuffer,
        src_layout: TexelCopyBufferLayout,
        dst: &GlTexture,
        dst_mip: u32,
        dst_origin: Origin3d,
        size: Extent3d,
    ) {
        self.commands.borrow_mut().push(GlCommand::CopyBufferToTexture {
            src: src.clone(),
            src_layout,
            dst: dst.clone(),
            dst_mip,
            dst_origin,
            size,
        });
    }

    pub fn copy_texture_to_buffer(
        &mut self,
        src: &GlTexture,
        src_mip: u32,
        src_origin: Origin3d,
        dst: &GlBuffer,
        dst_layout: TexelCopyBufferLayout,
        size: Extent3d,
    ) {
        self.commands.borrow_mut().push(GlCommand::CopyTextureToBuffer {
            src: src.clone(),
            src_mip,
            src_origin,
            dst: dst.clone(),
            dst_layout,
            size,
        });
    }

    pub fn copy_texture_to_texture(
        &mut self,
        src: &GlTexture,
        src_mip: u32,
        src_origin: Origin3d,
        dst: &GlTexture,
        dst_mip: u32,
        dst_origin: Origin3d,
        size: Extent3d,
    ) {
        self.commands.borrow_mut().push(GlCommand::CopyTextureToTexture {
            src: src.clone(),
            src_mip,
            src_origin,
            dst: dst.clone(),
            dst_mip,
            dst_origin,
            size,
        });
    }

    pub fn clear_buffer(&mut self, buffer: &GlBuffer, offset: BufferAddress, size: Option<BufferAddress>) {
        let len = size.unwrap_or_else(|| buffer.size().saturating_sub(offset));
        self.commands.borrow_mut().push(GlCommand::ClearBuffer {
            buffer: buffer.clone(),
            offset,
            size: len,
        });
    }

    pub fn map_buffer_on_submit(
        &self,
        buffer: &GlBuffer,
        mode: MapMode,
        bounds: impl RangeBounds<BufferAddress>,
        callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static,
    ) {
        let slice = buffer.slice(bounds);
        self.pending_maps.borrow_mut().push(GlPendingBufferMap {
            buffer: buffer.clone(),
            mode,
            offset: slice.offset(),
            size: slice.byte_len(),
            callback: Box::new(callback),
        });
    }

    pub fn on_submitted_work_done(&self, callback: impl FnOnce() + 'static) {
        self.work_done.borrow_mut().push(Box::new(callback));
    }

    #[must_use]
    pub fn finish(self) -> GlCommandBuffer {
        let commands = core::mem::take(&mut *self.commands.borrow_mut());
        let pending_maps = core::mem::take(&mut *self.pending_maps.borrow_mut());
        let mut work_done = core::mem::take(&mut *self.work_done.borrow_mut());
        let destroys = core::mem::take(&mut *self.deferred_destroys.borrow_mut());
        if !destroys.is_empty() {
            work_done.push(Box::new(move || {
                for buf in destroys {
                    buf.destroy();
                }
            }));
        }
        GlCommandBuffer { commands, pending_maps, work_done }
    }
}

pub struct GlRenderPass<'a> {
    ctx: Rc<GlContext>,
    commands: Option<Rc<RefCell<Vec<GlCommand>>>>,
    colors: Vec<Option<GlColorAttachment>>,
    depth_stencil: Option<GlDepthStencilAttachment>,
    ops: Vec<GlPassOp>,
    bundle_target: (DeviceKey, PassContext),
    has_pipeline: bool,
    has_index_buffer: bool,
    _marker: PhantomData<&'a mut GlCommandEncoder>,
}

impl fmt::Debug for GlRenderPass<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlRenderPass").finish()
    }
}

impl Drop for GlRenderPass<'_> {
    fn drop(&mut self) {
        if let Some(cmds) = self.commands.take() {
            cmds.borrow_mut().push(GlCommand::RenderPass {
                colors: core::mem::take(&mut self.colors),
                depth_stencil: self.depth_stencil.take(),
                ops: core::mem::take(&mut self.ops),
            });
        }
    }
}

impl GlRenderPass<'_> {
    pub(crate) fn bundle_target(&self) -> Option<(DeviceKey, PassContext)> {
        self.commands.is_some().then_some(self.bundle_target)
    }

    pub(crate) fn reset_bundle_state(&mut self) {
        self.has_pipeline = false;
        self.has_index_buffer = false;
    }

    pub(crate) fn report_bundle_error(&self, msg: String) {
        self.ctx.error_hub.report_validation(msg);
    }

    #[must_use]
    pub fn forget_lifetime(mut self) -> GlRenderPass<'static> {
        GlRenderPass {
            ctx: Rc::clone(&self.ctx),
            commands: self.commands.take(),
            colors: core::mem::take(&mut self.colors),
            depth_stencil: self.depth_stencil.take(),
            ops: core::mem::take(&mut self.ops),
            bundle_target: self.bundle_target,
            has_pipeline: self.has_pipeline,
            has_index_buffer: self.has_index_buffer,
            _marker: PhantomData,
        }
    }

    pub fn set_pipeline(&mut self, pipeline: &GlRenderPipeline) {
        self.has_pipeline = true;
        self.ops.push(GlPassOp::SetPipeline(pipeline.clone()));
    }

    pub fn set_bind_group(
        &mut self,
        index: u32,
        bind_group: Option<&GlBindGroup>,
        offsets: &[DynamicOffset],
    ) {
        self.ops.push(GlPassOp::SetBindGroup {
            index,
            bind_group: bind_group.cloned(),
            offsets: InlineOffsets::from_slice(offsets),
        });
    }

    pub fn set_vertex_buffer(&mut self, slot: u32, slice: GlBufferSlice<'_>) {
        self.ops.push(GlPassOp::SetVertexBuffer {
            slot,
            buffer: slice.buffer().clone(),
            offset: slice.offset(),
        });
    }

    pub fn set_index_buffer(&mut self, slice: GlBufferSlice<'_>, format: IndexFormat) {
        self.has_index_buffer = true;
        self.ops.push(GlPassOp::SetIndexBuffer {
            buffer: slice.buffer().clone(),
            offset: slice.offset(),
            format,
        });
    }

    pub fn draw(&mut self, vertices: Range<u32>, instances: Range<u32>) {
        if !self.has_pipeline {
            self.report_bundle_error("RenderPass::draw: no render pipeline bound".into());
            return;
        }
        self.ops.push(GlPassOp::Draw { vertices, instances });
    }

    pub fn draw_indexed(&mut self, indices: Range<u32>, base_vertex: i32, instances: Range<u32>) {
        if !self.has_pipeline || !self.has_index_buffer {
            self.report_bundle_error("RenderPass::draw_indexed: missing pipeline or index buffer".into());
            return;
        }
        self.ops.push(GlPassOp::DrawIndexed { indices, base_vertex, instances });
    }

    pub fn set_viewport(&mut self, x: f32, y: f32, w: f32, h: f32, min_depth: f32, max_depth: f32) {
        self.ops.push(GlPassOp::SetViewport { x, y, w, h, min_depth, max_depth });
    }

    pub fn set_scissor_rect(&mut self, x: u32, y: u32, w: u32, h: u32) {
        self.ops.push(GlPassOp::SetScissor { x, y, w, h });
    }

    pub fn set_blend_constant(&mut self, color: Color) {
        self.ops.push(GlPassOp::SetBlendConstant(color));
    }

    pub fn set_stencil_reference(&mut self, reference: u32) {
        self.ops.push(GlPassOp::SetStencilReference(reference));
    }
}

pub struct GlComputePass<'a> {
    _marker: PhantomData<&'a mut GlCommandEncoder>,
}

impl fmt::Debug for GlComputePass<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlComputePass").finish()
    }
}

impl GlComputePass<'_> {
    #[must_use]
    pub fn forget_lifetime(self) -> GlComputePass<'static> {
        GlComputePass { _marker: PhantomData }
    }
    pub fn set_pipeline(&mut self, _pipeline: &GlComputePipeline) {}
    pub fn set_bind_group(&mut self, _index: u32, _bg: Option<&GlBindGroup>, _offsets: &[DynamicOffset]) {}
    pub fn dispatch_workgroups(&mut self, _x: u32, _y: u32, _z: u32) {}
}

impl GlDevice {
    #[must_use]
    pub fn create_command_encoder(&self, _desc: &CommandEncoderDescriptor<Label<'_>>) -> GlCommandEncoder {
        GlCommandEncoder {
            id: next_encoder_identity(),
            ctx: Rc::clone(&self.ctx),
            commands: Rc::new(RefCell::new(Vec::new())),
            pending_maps: RefCell::new(Vec::new()),
            work_done: RefCell::new(Vec::new()),
            deferred_destroys: RefCell::new(Vec::new()),
        }
    }
}

fn attach_view_to_fbo(gl: &Gl, attachment: u32, view: &GlTextureView) {
    match &view.texture.inner.backing {
        GlTextureBacking::Texture2D { raw, .. } => {
            gl.framebuffer_texture_2d(
                Gl::FRAMEBUFFER,
                attachment,
                Gl::TEXTURE_2D,
                Some(raw),
                view.base_mip_level as i32,
            );
        }
        GlTextureBacking::Texture2DArray { raw } => {
            gl.framebuffer_texture_layer(
                Gl::FRAMEBUFFER,
                attachment,
                Some(raw),
                view.base_mip_level as i32,
                view.base_array_layer as i32,
            );
        }
        GlTextureBacking::Renderbuffer { raw } => {
            gl.framebuffer_renderbuffer(Gl::FRAMEBUFFER, attachment, Gl::RENDERBUFFER, Some(raw));
        }
        GlTextureBacking::Invalid => {}
    }
}

fn attach_tex_level(gl: &Gl, target: u32, attachment: u32, tex: &GlTexture, mip: u32, layer: u32) {
    match &tex.inner.backing {
        GlTextureBacking::Texture2D { raw, .. } => {
            gl.framebuffer_texture_2d(target, attachment, Gl::TEXTURE_2D, Some(raw), mip as i32);
        }
        GlTextureBacking::Texture2DArray { raw } => {
            gl.framebuffer_texture_layer(target, attachment, Some(raw), mip as i32, layer as i32);
        }
        GlTextureBacking::Renderbuffer { raw } => {
            gl.framebuffer_renderbuffer(target, attachment, Gl::RENDERBUFFER, Some(raw));
        }
        GlTextureBacking::Invalid => {}
    }
}

fn acquire_render_fbo(
    ctx: &GlContext,
    colors: &[Option<GlColorAttachment>],
    depth_stencil: Option<&GlDepthStencilAttachment>,
) -> Option<(u64, WebGlFramebuffer)> {
    // Reject invalid attachment handles before creating or binding an FBO.
    for att in colors.iter().flatten() {
        if matches!(att.view.texture.inner.backing, GlTextureBacking::Invalid) {
            ctx.error_hub.report_internal(format!(
                "WebGL2 render pass color attachment has invalid backing (format={:?})",
                att.view.format()
            ));
            return None;
        }
    }
    if let Some(ds) = depth_stencil
        && matches!(ds.view.texture.inner.backing, GlTextureBacking::Invalid)
    {
        ctx.error_hub.report_internal(format!(
            "WebGL2 render pass depth/stencil attachment has invalid backing (format={:?})",
            ds.view.format()
        ));
        return None;
    }

    // Fast path: single color attachment that IS the swapchain texture with no depth/stencil.
    if colors.len() == 1
        && depth_stencil.is_none()
        && let Some(c0) = &colors[0]
        && c0.view.base_mip_level == 0
        && let GlTextureBacking::Texture2D { swapchain_fbo: Some((fbo_id, fbo)), .. } =
            &c0.view.texture.inner.backing
    {
        return Some((*fbo_id, fbo.clone()));
    }

    let key = FboKey {
        colors: colors
            .iter()
            .map(|c| {
                c.as_ref().map_or((0, 0, 0), |a| {
                    (
                        a.view.texture.inner.id(),
                        a.view.base_mip_level,
                        a.view.base_array_layer,
                    )
                })
            })
            .collect(),
        depth_stencil: depth_stencil.map(|ds| {
            (
                ds.view.texture.inner.id(),
                ds.view.base_mip_level,
                ds.view.base_array_layer,
            )
        }),
    };
    if let Some((fbo_id, cached)) = ctx.fbo_cache.borrow().get(&key) {
        return Some((*fbo_id, cached.clone()));
    }
    let gl = &ctx.gl;
    let Some(fbo) = gl.create_framebuffer() else {
        ctx.error_hub
            .report_internal("WebGL2 createFramebuffer returned null for offscreen render pass");
        return None;
    };
    let fbo_id = ctx.alloc_resource_id();
    if ctx.state_cache.borrow_mut().need_framebuffer(fbo_id) {
        gl.bind_framebuffer(Gl::FRAMEBUFFER, Some(&fbo));
    }
    for (i, att) in colors.iter().enumerate() {
        if let Some(a) = att {
            attach_view_to_fbo(gl, Gl::COLOR_ATTACHMENT0 + i as u32, &a.view);
        }
    }
    if let Some(ds) = depth_stencil {
        let fmt = texture_format_to_gl(ds.view.format());
        let att_point = match fmt {
            Some(f) if f.has_depth && f.has_stencil => Gl::DEPTH_STENCIL_ATTACHMENT,
            Some(f) if f.has_stencil => Gl::STENCIL_ATTACHMENT,
            _ => Gl::DEPTH_ATTACHMENT,
        };
        attach_view_to_fbo(gl, att_point, &ds.view);
    }
    let status = gl.check_framebuffer_status(Gl::FRAMEBUFFER);
    if status != Gl::FRAMEBUFFER_COMPLETE {
        if ctx.state_cache.borrow_mut().need_framebuffer(0) {
            gl.bind_framebuffer(Gl::FRAMEBUFFER, None);
        }
        ctx.state_cache.borrow_mut().invalidate_framebuffer(fbo_id);
        gl.delete_framebuffer(Some(&fbo));
        ctx.error_hub.report_internal(format!(
            "WebGL2 offscreen framebuffer incomplete (status=0x{status:x})"
        ));
        return None;
    }
    ctx.fbo_cache.borrow_mut().insert(key, (fbo_id, fbo.clone()));
    Some((fbo_id, fbo))
}

fn mip_dim(base: u32, mip: u32) -> u32 {
    (base >> mip.min(31)).max(1)
}

pub(crate) fn execute_command_buffer(ctx: &GlContext, commands: &[GlCommand]) {
    if ctx.is_lost() {
        return;
    }
    for cmd in commands {
        match cmd {
            GlCommand::RenderPass { colors, depth_stencil, ops } => {
                execute_render_pass(ctx, colors, depth_stencil.as_ref(), ops);
            }
            GlCommand::CopyBufferToBuffer { src, src_offset, dst, dst_offset, size } => {
                execute_copy_buffer_to_buffer(ctx, src, *src_offset, dst, *dst_offset, *size);
            }
            GlCommand::CopyBufferToTexture { src, src_layout, dst, dst_mip, dst_origin, size } => {
                let bytes = src.inner.ensure_cpu_vec();
                write_texture_impl(
                    ctx,
                    TexelCopyTextureInfo {
                        texture: dst,
                        mip_level: *dst_mip,
                        origin: *dst_origin,
                        aspect: TextureAspect::All,
                    },
                    &bytes,
                    *src_layout,
                    *size,
                );
            }
            GlCommand::CopyTextureToBuffer { src, src_mip, src_origin, dst, dst_layout, size } => {
                execute_copy_texture_to_buffer(ctx, src, *src_mip, *src_origin, dst, *dst_layout, *size);
            }
            GlCommand::CopyTextureToTexture {
                src, src_mip, src_origin, dst, dst_mip, dst_origin, size,
            } => {
                execute_copy_texture_to_texture(
                    ctx, src, *src_mip, *src_origin, dst, *dst_mip, *dst_origin, *size,
                );
            }
            GlCommand::ClearBuffer { buffer, offset, size } => {
                if *size > 0 {
                    let zeros = vec![0u8; *size as usize];
                    buffer.inner.upload_range(*offset, &zeros);
                }
            }
        }
    }
}

fn execute_copy_buffer_to_buffer(
    ctx: &GlContext,
    src: &GlBuffer,
    src_offset: BufferAddress,
    dst: &GlBuffer,
    dst_offset: BufferAddress,
    size: BufferAddress,
) {
    if size == 0 {
        return;
    }
    // If src has CPU bytes or dst is CPU-only / index buffer (WebGL2 forbids copyBufferSubData
    // across ELEMENT_ARRAY_BUFFER and other targets), transfer through CPU bytes cleanly.
    let target_mismatch = (src.inner.target == Gl::ELEMENT_ARRAY_BUFFER)
        != (dst.inner.target == Gl::ELEMENT_ARRAY_BUFFER);
    if src.inner.cpu_data.borrow().is_some()
        || dst.inner.raw.is_none()
        || dst.inner.keep_cpu_shadow
        || target_mismatch
    {
        let bytes = src.inner.ensure_cpu_vec();
        let s = src_offset as usize;
        let e = s.saturating_add(size as usize).min(bytes.len());
        if s < e {
            dst.inner.upload_range(dst_offset, &bytes[s..e]);
        }
        return;
    }
    if let (Some(src_raw), Some(dst_raw)) = (&src.inner.raw, &dst.inner.raw) {
        let gl = &ctx.gl;
        gl.bind_buffer(Gl::COPY_READ_BUFFER, Some(src_raw));
        gl.bind_buffer(Gl::COPY_WRITE_BUFFER, Some(dst_raw));
        gl.copy_buffer_sub_data_with_i32_and_i32_and_i32(
            Gl::COPY_READ_BUFFER,
            Gl::COPY_WRITE_BUFFER,
            src_offset as i32,
            dst_offset as i32,
            size as i32,
        );
        gl.bind_buffer(Gl::COPY_READ_BUFFER, None);
        gl.bind_buffer(Gl::COPY_WRITE_BUFFER, None);
    }
}

fn execute_copy_texture_to_buffer(
    ctx: &GlContext,
    src: &GlTexture,
    src_mip: u32,
    src_origin: Origin3d,
    dst: &GlBuffer,
    dst_layout: TexelCopyBufferLayout,
    size: Extent3d,
) {
    if size.width == 0 || size.height == 0 {
        return;
    }
    let Some(fmt) = texture_format_to_gl(src.format()) else {
        return;
    };
    let Some(read_fbo) = &ctx.temp_read_fbo else {
        return;
    };
    let gl = &ctx.gl;
    if ctx.state_cache.borrow_mut().need_read_framebuffer(ctx.temp_read_fbo_id) {
        gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, Some(read_fbo));
    }
    attach_tex_level(gl, Gl::READ_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, src, src_mip, src_origin.z);
    gl.read_buffer(Gl::COLOR_ATTACHMENT0);
    gl.pixel_storei(Gl::PACK_ALIGNMENT, 1);
    gl.pixel_storei(Gl::PACK_ROW_LENGTH, 0);

    let bpp = fmt.bytes_per_pixel;
    let tight_row = (size.width * bpp) as usize;
    let mut tmp = vec![0u8; tight_row * size.height as usize];
    let _ = gl.read_pixels_with_opt_u8_array(
        src_origin.x as i32,
        src_origin.y as i32,
        size.width as i32,
        size.height as i32,
        fmt.format,
        fmt.data_type,
        Some(&mut tmp),
    );
    gl.framebuffer_texture_2d(Gl::READ_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, Gl::TEXTURE_2D, None, 0);
    if ctx.state_cache.borrow_mut().need_read_framebuffer(0) {
        gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, None);
    }
    gl.pixel_storei(Gl::PACK_ALIGNMENT, 4);

    let bpr = dst_layout.bytes_per_row.map_or(tight_row, |v| v as usize);
    let base_off = dst_layout.offset as usize;
    if dst.inner.cpu_data.borrow().is_none() {
        *dst.inner.cpu_data.borrow_mut() = Some(vec![0u8; dst.size() as usize]);
    }
    if let Some(cpu) = dst.inner.cpu_data.borrow_mut().as_mut() {
        for y in 0..size.height as usize {
            let src_start = y * tight_row;
            let dst_start = base_off + y * bpr;
            let dst_end = dst_start + tight_row;
            if dst_end <= cpu.len() {
                cpu[dst_start..dst_end].copy_from_slice(&tmp[src_start..src_start + tight_row]);
            }
        }
    }
    if let Some(raw) = &dst.inner.raw
        && let Some(cpu) = dst.inner.cpu_data.borrow().as_ref()
    {
        if dst.inner.target == Gl::ELEMENT_ARRAY_BUFFER {
            gl.bind_vertex_array(None);
        }
        gl.bind_buffer(dst.inner.target, Some(raw));
        gl.buffer_sub_data_with_i32_and_u8_array(dst.inner.target, 0, cpu);
        gl.bind_buffer(dst.inner.target, None);
        ctx.state_cache.borrow_mut().note_external_buffer_unbound(dst.inner.target);
    }
}

#[allow(clippy::too_many_arguments)]
fn execute_copy_texture_to_texture(
    ctx: &GlContext,
    src: &GlTexture,
    src_mip: u32,
    src_origin: Origin3d,
    dst: &GlTexture,
    dst_mip: u32,
    dst_origin: Origin3d,
    size: Extent3d,
) {
    if size.width == 0 || size.height == 0 {
        return;
    }
    let (Some(read_fbo), Some(draw_fbo)) = (&ctx.temp_read_fbo, &ctx.temp_draw_fbo) else {
        return;
    };
    let gl = &ctx.gl;
    {
        let mut cache = ctx.state_cache.borrow_mut();
        apply_scissor_enabled(gl, &mut cache, false);
        apply_color_mask(gl, &mut cache, ColorWrites::ALL);
        if cache.need_read_framebuffer(ctx.temp_read_fbo_id) {
            gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, Some(read_fbo));
        }
        if cache.need_draw_framebuffer(ctx.temp_draw_fbo_id) {
            gl.bind_framebuffer(Gl::DRAW_FRAMEBUFFER, Some(draw_fbo));
        }
    }
    attach_tex_level(gl, Gl::READ_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, src, src_mip, src_origin.z);
    attach_tex_level(gl, Gl::DRAW_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, dst, dst_mip, dst_origin.z);
    gl.read_buffer(Gl::COLOR_ATTACHMENT0);
    gl.blit_framebuffer(
        src_origin.x as i32,
        src_origin.y as i32,
        (src_origin.x + size.width) as i32,
        (src_origin.y + size.height) as i32,
        dst_origin.x as i32,
        dst_origin.y as i32,
        (dst_origin.x + size.width) as i32,
        (dst_origin.y + size.height) as i32,
        Gl::COLOR_BUFFER_BIT,
        Gl::NEAREST,
    );
    gl.framebuffer_texture_2d(Gl::READ_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, Gl::TEXTURE_2D, None, 0);
    gl.framebuffer_texture_2d(Gl::DRAW_FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, Gl::TEXTURE_2D, None, 0);
    {
        let mut cache = ctx.state_cache.borrow_mut();
        if cache.need_read_framebuffer(0) {
            gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, None);
        }
        if cache.need_draw_framebuffer(0) {
            gl.bind_framebuffer(Gl::DRAW_FRAMEBUFFER, None);
        }
        cache.note_after_copy_tex_to_tex();
    }
}

#[inline]
fn set_cap(gl: &Gl, cap: u32, enabled: bool) {
    if enabled {
        gl.enable(cap);
    } else {
        gl.disable(cap);
    }
}

#[inline]
fn apply_color_mask(gl: &Gl, cache: &mut GlStateCache, wm: ColorWrites) {
    let bits = wm.bits() as u8;
    if cache.need_color_mask(bits) {
        gl.color_mask(
            wm.contains(ColorWrites::RED),
            wm.contains(ColorWrites::GREEN),
            wm.contains(ColorWrites::BLUE),
            wm.contains(ColorWrites::ALPHA),
        );
    }
}

#[inline]
fn apply_scissor_enabled(gl: &Gl, cache: &mut GlStateCache, enabled: bool) {
    if cache.need_scissor_enabled(enabled) {
        set_cap(gl, Gl::SCISSOR_TEST, enabled);
    }
}

#[inline]
fn apply_viewport(gl: &Gl, cache: &mut GlStateCache, x: i32, y: i32, w: i32, h: i32) {
    if cache.need_viewport(x, y, w, h) {
        gl.viewport(x, y, w, h);
    }
}

#[inline]
fn apply_depth_range(gl: &Gl, cache: &mut GlStateCache, min_depth: f32, max_depth: f32) {
    if cache.need_depth_range(min_depth, max_depth) {
        gl.depth_range(min_depth, max_depth);
    }
}

fn execute_render_pass(
    ctx: &GlContext,
    colors: &[Option<GlColorAttachment>],
    depth_stencil: Option<&GlDepthStencilAttachment>,
    ops: &[GlPassOp],
) {
    let gl = &ctx.gl;
    let Some((fbo_id, fbo)) = acquire_render_fbo(ctx, colors, depth_stencil) else {
        return;
    };

    // Determine render target dimensions from the first attachment.
    let (target_w, target_h) = colors
        .iter()
        .flatten()
        .next()
        .map(|c| {
            let sz = c.view.texture.size();
            (mip_dim(sz.width, c.view.base_mip_level), mip_dim(sz.height, c.view.base_mip_level))
        })
        .or_else(|| {
            depth_stencil.map(|ds| {
                let sz = ds.view.texture.size();
                (mip_dim(sz.width, ds.view.base_mip_level), mip_dim(sz.height, ds.view.base_mip_level))
            })
        })
        .unwrap_or((1, 1));

    // Unbind any lingering sampled textures before binding FBO to avoid feedback loop warnings.
    unbind_active_textures(ctx);

    let fbo_changed = ctx.state_cache.borrow_mut().need_framebuffer(fbo_id);
    if fbo_changed {
        gl.bind_framebuffer(Gl::FRAMEBUFFER, Some(&fbo));
    }
    if colors.len() == 1 && colors[0].is_some() {
        if fbo_changed {
            gl.draw_buffers(&ctx.draw_bufs_single);
        }
    } else {
        let draw_bufs = js_sys::Array::new();
        for (i, att) in colors.iter().enumerate() {
            let val = if att.is_some() {
                Gl::COLOR_ATTACHMENT0 + i as u32
            } else {
                Gl::NONE
            };
            draw_bufs.push(&wasm_bindgen::JsValue::from_f64(f64::from(val)));
        }
        gl.draw_buffers(&draw_bufs);
    }

    // Clear attachments (MUST disable SCISSOR_TEST and enable write masks first!).
    {
        let mut cache = ctx.state_cache.borrow_mut();
        apply_scissor_enabled(gl, &mut cache, false);
        apply_color_mask(gl, &mut cache, ColorWrites::ALL);
    }
    if colors.len() == 1 {
        if let Some(c0) = &colors[0]
            && let LoadOp::Clear(col) = c0.ops.load
        {
            gl.clear_color(col.r as f32, col.g as f32, col.b as f32, col.a as f32);
            gl.clear(Gl::COLOR_BUFFER_BIT);
        }
    } else {
        for (i, att) in colors.iter().enumerate() {
            if let Some(a) = att
                && let LoadOp::Clear(col) = a.ops.load
            {
                gl.clear_bufferfv_with_f32_array(
                    Gl::COLOR,
                    i as i32,
                    &[col.r as f32, col.g as f32, col.b as f32, col.a as f32],
                );
            }
        }
    }
    if let Some(ds) = depth_stencil {
        let mut mask = 0u32;
        if let Some(d_ops) = ds.depth_ops
            && let LoadOp::Clear(val) = d_ops.load
        {
            if ctx.state_cache.borrow_mut().need_depth_mask(true) {
                gl.depth_mask(true);
            }
            gl.clear_depth(val);
            mask |= Gl::DEPTH_BUFFER_BIT;
        }
        if let Some(s_ops) = ds.stencil_ops
            && let LoadOp::Clear(val) = s_ops.load
        {
            if ctx.state_cache.borrow_mut().need_stencil_write_mask(0xff) {
                gl.stencil_mask(0xff);
            }
            gl.clear_stencil(val as i32);
            mask |= Gl::STENCIL_BUFFER_BIT;
        }
        if mask != 0 {
            gl.clear(mask);
        }
    }

    // Default viewport covers the full render target; scissor starts disabled.
    {
        let mut cache = ctx.state_cache.borrow_mut();
        apply_viewport(gl, &mut cache, 0, 0, target_w as i32, target_h as i32);
        apply_depth_range(gl, &mut cache, 0.0, 1.0);
    }

    let mut cur_pipeline: Option<&GlRenderPipeline> = None;
    let mut pipeline_dirty = false;
    let mut bind_groups: [Option<(&GlBindGroup, &[DynamicOffset])>; 4] = [None; 4];
    let mut vertex_buffers: [Option<(&GlBuffer, BufferAddress)>; 8] = [None; 8];
    let mut index_buffer: Option<(&GlBuffer, BufferAddress, IndexFormat)> = None;
    let mut stencil_ref: u32 = 0;

    for op in ops {
        match op {
            GlPassOp::SetPipeline(pipe) => {
                if cur_pipeline != Some(pipe) {
                    cur_pipeline = Some(pipe);
                    pipeline_dirty = true;
                }
            }
            GlPassOp::SetBindGroup { index, bind_group, offsets } => {
                let idx = *index as usize;
                if idx < bind_groups.len() {
                    bind_groups[idx] = bind_group.as_ref().map(|bg| (bg, offsets.as_slice()));
                }
            }
            GlPassOp::SetVertexBuffer { slot, buffer, offset } => {
                let s = *slot as usize;
                if s < vertex_buffers.len() {
                    vertex_buffers[s] = Some((buffer, *offset));
                }
            }
            GlPassOp::SetIndexBuffer { buffer, offset, format } => {
                index_buffer = Some((buffer, *offset, *format));
            }
            GlPassOp::SetViewport { x, y, w, h, min_depth, max_depth } => {
                let mut cache = ctx.state_cache.borrow_mut();
                apply_viewport(gl, &mut cache, *x as i32, *y as i32, *w as i32, *h as i32);
                apply_depth_range(gl, &mut cache, *min_depth, *max_depth);
            }
            GlPassOp::SetScissor { x, y, w, h } => {
                let mut cache = ctx.state_cache.borrow_mut();
                apply_scissor_enabled(gl, &mut cache, true);
                let (sx, sy, sw, sh) = (*x as i32, *y as i32, *w as i32, *h as i32);
                if cache.need_scissor_rect(sx, sy, sw, sh) {
                    gl.scissor(sx, sy, sw, sh);
                }
            }
            GlPassOp::SetBlendConstant(c) => {
                let (r, g, b, a) = (c.r as f32, c.g as f32, c.b as f32, c.a as f32);
                if ctx.state_cache.borrow_mut().need_blend_color(r, g, b, a) {
                    gl.blend_color(r, g, b, a);
                }
            }
            GlPassOp::SetStencilReference(r) => {
                if stencil_ref != *r {
                    stencil_ref = *r;
                    if let Some(pipe) = cur_pipeline
                        && let Some(ds) = &pipe.inner.depth_stencil
                        && ds.stencil.is_enabled()
                    {
                        let mut cache = ctx.state_cache.borrow_mut();
                        let ff = compare_func_to_gl(ds.stencil.front.compare);
                        if cache.need_stencil_front_func(ff, stencil_ref as i32, ds.stencil.read_mask) {
                            gl.stencil_func_separate(Gl::FRONT, ff, stencil_ref as i32, ds.stencil.read_mask);
                        }
                        let bf = compare_func_to_gl(ds.stencil.back.compare);
                        if cache.need_stencil_back_func(bf, stencil_ref as i32, ds.stencil.read_mask) {
                            gl.stencil_func_separate(Gl::BACK, bf, stencil_ref as i32, ds.stencil.read_mask);
                        }
                    }
                }
            }
            GlPassOp::Draw { vertices, instances } => {
                let vcount = vertices.end.saturating_sub(vertices.start);
                let icount = instances.end.saturating_sub(instances.start);
                if vcount == 0 || icount == 0 {
                    continue;
                }
                let Some(pipe) = cur_pipeline else { continue };
                if !prepare_draw(
                    ctx,
                    pipe,
                    &mut pipeline_dirty,
                    &bind_groups,
                    &vertex_buffers,
                    stencil_ref,
                    0,
                    instances.start,
                ) {
                    continue;
                }
                gl.draw_arrays_instanced(
                    pipe.inner.topology,
                    vertices.start as i32,
                    vcount as i32,
                    icount as i32,
                );
            }
            GlPassOp::DrawIndexed { indices, base_vertex, instances } => {
                let idx_count = indices.end.saturating_sub(indices.start);
                let icount = instances.end.saturating_sub(instances.start);
                if idx_count == 0 || icount == 0 {
                    continue;
                }
                let (Some(pipe), Some((ib, ib_off, ib_fmt))) = (cur_pipeline, index_buffer) else {
                    continue;
                };
                if !prepare_draw(
                    ctx,
                    pipe,
                    &mut pipeline_dirty,
                    &bind_groups,
                    &vertex_buffers,
                    stencil_ref,
                    *base_vertex,
                    instances.start,
                ) {
                    continue;
                }
                let Some(ib_raw) = &ib.inner.raw else { continue };
                if ctx.state_cache.borrow_mut().need_element_buffer(ib.inner.id) {
                    gl.bind_buffer(Gl::ELEMENT_ARRAY_BUFFER, Some(ib_raw));
                }
                let (gl_idx_ty, elem_bytes) = index_format_to_gl(ib_fmt);
                let byte_offset = ib_off + u64::from(indices.start) * elem_bytes;
                gl.draw_elements_instanced_with_i32(
                    pipe.inner.topology,
                    idx_count as i32,
                    gl_idx_ty,
                    byte_offset as i32,
                    icount as i32,
                );
            }
        }
    }

    unbind_active_textures(ctx);
    {
        let mut cache = ctx.state_cache.borrow_mut();
        if cache.need_vao(BoundVao::None) {
            gl.bind_vertex_array(None);
        }
        if cache.need_program(0) {
            gl.use_program(None);
        }
        apply_scissor_enabled(gl, &mut cache, false);
    }
    // Leave `fbo` bound in `GlStateCache` so consecutive render passes targeting the same FBO
    // (or `GlSurfaceTexture::present()` reading from `swapchain_fbo`) skip redundant bind/unbind
    // FFI calls.
}

fn unbind_active_textures(ctx: &GlContext) {
    let gl = &ctx.gl;
    let mut cache = ctx.state_cache.borrow_mut();
    let (m2d, m2da, high) = cache.take_bound_textures_for_unbind();
    let any = m2d | m2da;
    if any != 0 {
        let mut bits = any;
        while bits != 0 {
            let u = bits.trailing_zeros();
            if cache.need_active_texture(u) {
                gl.active_texture(Gl::TEXTURE0 + u);
            }
            if (m2d & (1u16 << u)) != 0 {
                gl.bind_texture(Gl::TEXTURE_2D, None);
            }
            if (m2da & (1u16 << u)) != 0 {
                gl.bind_texture(Gl::TEXTURE_2D_ARRAY, None);
            }
            bits &= bits - 1;
        }
    }
    if high > super::state_cache::MAX_CACHED_TEX_UNITS as u32 {
        for u in (super::state_cache::MAX_CACHED_TEX_UNITS as u32)..high {
            if cache.need_active_texture(u) {
                gl.active_texture(Gl::TEXTURE0 + u);
            }
            gl.bind_texture(Gl::TEXTURE_2D, None);
            gl.bind_texture(Gl::TEXTURE_2D_ARRAY, None);
        }
    }
}

#[allow(clippy::too_many_arguments)]
fn prepare_draw(
    ctx: &GlContext,
    pipe: &GlRenderPipeline,
    pipeline_dirty: &mut bool,
    bind_groups: &[Option<(&GlBindGroup, &[DynamicOffset])>; 4],
    vertex_buffers: &[Option<(&GlBuffer, BufferAddress)>; 8],
    stencil_ref: u32,
    base_vertex: i32,
    first_instance: u32,
) -> bool {
    let Some(cached_prog) = &pipe.inner.program else {
        return false;
    };
    if cached_prog.deleted.get() {
        return false;
    }
    let prog = &cached_prog.program;
    let gl = &ctx.gl;

    // Ensure deferred link (if any) has been finalized before binding (before borrowing state_cache).
    if cached_prog.linked.borrow().is_none() {
        let (_, link_err, _) = ctx.poll_deferred_links();
        if let Some(err) = link_err {
            ctx.error_hub.report_internal(err);
        }
    }
    if cached_prog.linked.borrow().is_none() {
        ctx.force_finalize_pending_link(prog);
    }
    let linked_guard = cached_prog.linked.borrow();
    let Some(linked) = linked_guard.as_ref() else {
        return false;
    };

    let mut cache = ctx.state_cache.borrow_mut();

    if *pipeline_dirty {
        *pipeline_dirty = false;
        if cache.need_program(cached_prog.id) {
            gl.use_program(Some(prog));
        }

        // Culling & winding.
        if let Some(cull) = pipe.inner.cull_mode {
            if cache.need_cull_enabled(true) {
                gl.enable(Gl::CULL_FACE);
            }
            if cache.need_cull_face(cull) {
                gl.cull_face(cull);
            }
        } else if cache.need_cull_enabled(false) {
            gl.disable(Gl::CULL_FACE);
        }
        if cache.need_front_face(pipe.inner.front_face) {
            gl.front_face(pipe.inner.front_face);
        }

        // Blend & color write mask (WebGL2 applies target 0 state globally; MRT shares blend).
        if let Some(Some(ct0)) = pipe.inner.color_targets.first() {
            apply_color_mask(gl, &mut cache, ct0.write_mask);
            if let Some(blend) = &ct0.blend {
                if cache.need_blend_enabled(true) {
                    gl.enable(Gl::BLEND);
                }
                let src_c = blend_factor_to_gl(blend.color.src_factor);
                let dst_c = blend_factor_to_gl(blend.color.dst_factor);
                let src_a = blend_factor_to_gl(blend.alpha.src_factor);
                let dst_a = blend_factor_to_gl(blend.alpha.dst_factor);
                if cache.need_blend_func(src_c, dst_c, src_a, dst_a) {
                    gl.blend_func_separate(src_c, dst_c, src_a, dst_a);
                }
                let op_c = blend_op_to_gl(blend.color.operation);
                let op_a = blend_op_to_gl(blend.alpha.operation);
                if cache.need_blend_eq(op_c, op_a) {
                    gl.blend_equation_separate(op_c, op_a);
                }
            } else if cache.need_blend_enabled(false) {
                gl.disable(Gl::BLEND);
            }
        } else {
            apply_color_mask(gl, &mut cache, ColorWrites::empty());
            if cache.need_blend_enabled(false) {
                gl.disable(Gl::BLEND);
            }
        }

        // Depth & stencil state.
        if let Some(ds) = &pipe.inner.depth_stencil {
            let depth_write = ds.depth_write_enabled.unwrap_or(false);
            let depth_cmp = ds.depth_compare.unwrap_or(crate::types::CompareFunction::Always);
            if depth_write || depth_cmp != crate::types::CompareFunction::Always {
                if cache.need_depth_test(true) {
                    gl.enable(Gl::DEPTH_TEST);
                }
                if cache.need_depth_mask(depth_write) {
                    gl.depth_mask(depth_write);
                }
                let df = compare_func_to_gl(depth_cmp);
                if cache.need_depth_func(df) {
                    gl.depth_func(df);
                }
            } else {
                if cache.need_depth_test(false) {
                    gl.disable(Gl::DEPTH_TEST);
                }
                if cache.need_depth_mask(false) {
                    gl.depth_mask(false);
                }
            }
            if ds.stencil.is_enabled() {
                if cache.need_stencil_test(true) {
                    gl.enable(Gl::STENCIL_TEST);
                }
                if cache.need_stencil_write_mask(ds.stencil.write_mask) {
                    gl.stencil_mask(ds.stencil.write_mask);
                }
                let ff = compare_func_to_gl(ds.stencil.front.compare);
                if cache.need_stencil_front_func(ff, stencil_ref as i32, ds.stencil.read_mask) {
                    gl.stencil_func_separate(Gl::FRONT, ff, stencil_ref as i32, ds.stencil.read_mask);
                }
                let f_fail = stencil_op_to_gl(ds.stencil.front.fail_op);
                let f_zfail = stencil_op_to_gl(ds.stencil.front.depth_fail_op);
                let f_pass = stencil_op_to_gl(ds.stencil.front.pass_op);
                if cache.need_stencil_front_op(f_fail, f_zfail, f_pass) {
                    gl.stencil_op_separate(Gl::FRONT, f_fail, f_zfail, f_pass);
                }
                let bf = compare_func_to_gl(ds.stencil.back.compare);
                if cache.need_stencil_back_func(bf, stencil_ref as i32, ds.stencil.read_mask) {
                    gl.stencil_func_separate(Gl::BACK, bf, stencil_ref as i32, ds.stencil.read_mask);
                }
                let b_fail = stencil_op_to_gl(ds.stencil.back.fail_op);
                let b_zfail = stencil_op_to_gl(ds.stencil.back.depth_fail_op);
                let b_pass = stencil_op_to_gl(ds.stencil.back.pass_op);
                if cache.need_stencil_back_op(b_fail, b_zfail, b_pass) {
                    gl.stencil_op_separate(Gl::BACK, b_fail, b_zfail, b_pass);
                }
            } else if cache.need_stencil_test(false) {
                gl.disable(Gl::STENCIL_TEST);
            }
            if ds.bias.constant != 0 || ds.bias.slope_scale != 0.0 {
                if cache.need_polygon_offset_enabled(true) {
                    gl.enable(Gl::POLYGON_OFFSET_FILL);
                }
                let units = ds.bias.constant as f32;
                if cache.need_polygon_offset(ds.bias.slope_scale, units) {
                    gl.polygon_offset(ds.bias.slope_scale, units);
                }
            } else if cache.need_polygon_offset_enabled(false) {
                gl.disable(Gl::POLYGON_OFFSET_FILL);
            }
        } else {
            if cache.need_depth_test(false) {
                gl.disable(Gl::DEPTH_TEST);
            }
            if cache.need_depth_mask(false) {
                gl.depth_mask(false);
            }
            if cache.need_stencil_test(false) {
                gl.disable(Gl::STENCIL_TEST);
            }
            if cache.need_polygon_offset_enabled(false) {
                gl.disable(Gl::POLYGON_OFFSET_FILL);
            }
        }
    } else if cache.need_program(cached_prog.id) {
        // Guard against any external unbind (e.g. deferred link finalization) between draws.
        gl.use_program(Some(prog));
    }

    // Bind UBOs (cached per binding unit).
    for ubo in &linked.ubo_slots {
        let Some((bg, dyn_offsets)) = bind_groups.get(ubo.group as usize).and_then(|o| *o) else {
            continue;
        };
        let Some(GlBoundResource::Buffer { buffer, offset, size }) = bg.get(u32::from(ubo.binding)) else {
            continue;
        };
        let Some(raw_buf) = &buffer.inner.raw else { continue };
        let dyn_off = bg
            .layout
            .dynamic_offset_index(u32::from(ubo.binding))
            .and_then(|i| dyn_offsets.get(i).copied())
            .map_or(0u64, u64::from);
        let eff_offset = offset.saturating_add(dyn_off);
        let remaining = buffer.size().saturating_sub(eff_offset);
        let eff_size = size.map_or(remaining, |s| s.get().min(remaining));
        if eff_size > 0
            && cache.need_ubo(ubo.ubo_index, buffer.inner.id, eff_offset as i32, eff_size as i32)
        {
            gl.bind_buffer_range_with_i32_and_i32(
                Gl::UNIFORM_BUFFER,
                ubo.ubo_index,
                Some(raw_buf),
                eff_offset as i32,
                eff_size as i32,
            );
        }
    }

    // Bind textures & samplers (cached per unit; skip activeTexture when unchanged).
    for ts in &linked.tex_slots {
        let Some((t_bg, _)) = bind_groups.get(ts.tex_group as usize).and_then(|o| *o) else {
            continue;
        };
        let Some(GlBoundResource::TextureView(view)) = t_bg.get(u32::from(ts.tex_binding)) else {
            continue;
        };
        let Some(raw_tex) = view.texture.inner.raw_texture() else {
            continue;
        };
        let target = view.texture.inner.gl_target();
        let tex_id = view.texture.inner.id;

        let want_base = view.base_mip_level;
        let want_max = want_base
            .saturating_add(view.mip_level_count)
            .saturating_sub(1)
            .min(view.texture.mip_level_count().saturating_sub(1));
        let need_mip = view.texture.inner.mip_range.get() != (want_base, want_max);
        let need_bind = cache.need_texture(ts.unit, target, tex_id);

        if need_bind || need_mip {
            if cache.need_active_texture(ts.unit) {
                gl.active_texture(Gl::TEXTURE0 + ts.unit);
            }
            if need_bind {
                gl.bind_texture(target, Some(raw_tex));
            }
            if need_mip {
                gl.tex_parameteri(target, Gl::TEXTURE_BASE_LEVEL, want_base as i32);
                gl.tex_parameteri(target, Gl::TEXTURE_MAX_LEVEL, want_max as i32);
                view.texture.inner.mip_range.set((want_base, want_max));
            }
        }

        if ts.samp_group != u8::MAX {
            if let Some((s_bg, _)) = bind_groups.get(ts.samp_group as usize).and_then(|o| *o)
                && let Some(GlBoundResource::Sampler(samp)) = s_bg.get(u32::from(ts.samp_binding))
            {
                let samp_id = if samp.inner.raw.is_some() { samp.inner.id } else { 0 };
                if cache.need_sampler(ts.unit, samp_id) {
                    gl.bind_sampler(ts.unit, samp.inner.raw.as_ref());
                }
            } else if cache.need_sampler(ts.unit, 0) {
                gl.bind_sampler(ts.unit, None);
            }
        } else if cache.need_sampler(ts.unit, 0) {
            gl.bind_sampler(ts.unit, None);
        }
    }

    // Update `naga_vs_first_instance` uniform when used (e.g. BACKDROP_BLIT_WGSL).
    if let Some(loc) = &linked.first_instance_loc
        && cached_prog.last_first_instance.get() != Some(first_instance)
    {
        gl.uniform1ui(Some(loc), first_instance);
        cached_prog.last_first_instance.set(Some(first_instance));
    }

    // Configure vertex attributes using a dedicated VAO per unique `bound_mask` so switching
    // between Windfoil uber, CompactGlyph, and fullscreen blit passes never churns
    // `enableVertexAttribArray` / `disableVertexAttribArray` or overwrites another layout's slots.
    let want_mask = pipe.inner.vertex_attr_mask;
    if want_mask == 0 {
        if cache.need_vao(BoundVao::Empty) {
            gl.bind_vertex_array(ctx.empty_vao.as_ref());
        }
        return true;
    }

    let mut bound_mask = 0u32;
    for vb_desc in &pipe.inner.vertex_buffers {
        if vertex_buffers
            .get(vb_desc.slot as usize)
            .and_then(|o| *o)
            .is_some_and(|(vb, _)| vb.inner.raw.is_some())
        {
            for attr in &vb_desc.attrs {
                if attr.location < 32 && (want_mask & (1u32 << attr.location)) != 0 {
                    bound_mask |= 1u32 << attr.location;
                }
            }
        }
    }

    if bound_mask == 0 {
        if cache.need_vao(BoundVao::Empty) {
            gl.bind_vertex_array(ctx.empty_vao.as_ref());
        }
        return true;
    }

    let vao_slot = {
        let mut vaos = ctx.masked_vaos.borrow_mut();
        if let Some((slot, (_, vao))) = vaos.iter().enumerate().find(|(_, (m, _))| *m == bound_mask) {
            cache.touch_vao_slot(slot);
            if cache.need_vao(BoundVao::Slot(slot)) {
                gl.bind_vertex_array(Some(vao));
            }
            slot
        } else {
            let Some(vao) = gl.create_vertex_array() else {
                return false;
            };
            gl.bind_vertex_array(Some(&vao));
            let mut bits = bound_mask;
            while bits != 0 {
                let loc = bits.trailing_zeros();
                gl.enable_vertex_attrib_array(loc);
                bits &= bits - 1;
            }
            let (slot, evicted) = cache.alloc_or_evict_vao_slot(bound_mask);
            if evicted {
                let (_, old_vao) = core::mem::replace(&mut vaos[slot], (bound_mask, vao));
                gl.delete_vertex_array(Some(&old_vao));
            } else {
                vaos.push((bound_mask, vao));
            }
            slot
        }
    };

    for vb_desc in &pipe.inner.vertex_buffers {
        let Some((vb, vb_offset)) = vertex_buffers.get(vb_desc.slot as usize).and_then(|o| *o) else {
            continue;
        };
        let Some(raw_vb) = &vb.inner.raw else { continue };
        let step_offset = match vb_desc.step_mode {
            VertexStepMode::Instance => u64::from(first_instance).saturating_mul(vb_desc.array_stride),
            VertexStepMode::Vertex => {
                if base_vertex > 0 {
                    (base_vertex as u64).saturating_mul(vb_desc.array_stride)
                } else {
                    0
                }
            }
        };
        let divisor = match vb_desc.step_mode {
            VertexStepMode::Instance => 1u32,
            VertexStepMode::Vertex => 0u32,
        };
        let base_off = vb_offset.saturating_add(step_offset);
        let stride = vb_desc.array_stride as i32;
        let buf_id = vb.inner.id;

        for attr in &vb_desc.attrs {
            if attr.location >= 32 || (bound_mask & (1u32 << attr.location)) == 0 {
                continue;
            }
            let ptr_off = base_off.saturating_add(attr.offset) as i32;
            let spec = CachedVertexAttrib {
                buf_id,
                size: attr.fmt.size,
                gl_type: attr.fmt.gl_type,
                normalized: attr.fmt.normalized,
                integer: attr.fmt.integer,
                stride,
                offset: ptr_off,
            };
            if cache.need_vao_vertex_attrib(vao_slot, attr.location, spec) {
                if cache.need_array_buffer(buf_id) {
                    gl.bind_buffer(Gl::ARRAY_BUFFER, Some(raw_vb));
                }
                if attr.fmt.integer {
                    gl.vertex_attrib_i_pointer_with_i32(
                        attr.location,
                        attr.fmt.size,
                        attr.fmt.gl_type,
                        stride,
                        ptr_off,
                    );
                } else {
                    gl.vertex_attrib_pointer_with_i32(
                        attr.location,
                        attr.fmt.size,
                        attr.fmt.gl_type,
                        attr.fmt.normalized,
                        stride,
                        ptr_off,
                    );
                }
            }
            if cache.need_vao_vertex_attrib_divisor(vao_slot, attr.location, divisor) {
                gl.vertex_attrib_divisor(attr.location, divisor);
            }
        }
    }
    true
}
