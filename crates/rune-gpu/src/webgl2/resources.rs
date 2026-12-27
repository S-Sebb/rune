//! Direct WebGL2 buffers, textures, texture views, samplers, query sets, and queue uploads.

use core::cell::{Cell, RefCell};
use core::fmt;
use core::num::NonZeroU64;
use core::ops::{Bound, Deref, DerefMut, RangeBounds};
use core::slice::SliceIndex;
use std::rc::Rc;

use rune_core::web_promise::spawn_local;
use web_sys::{
    WebGl2RenderingContext as Gl, WebGlBuffer, WebGlFramebuffer, WebGlRenderbuffer, WebGlSampler,
    WebGlTexture,
};

use crate::types::{
    BufferAddress, BufferAsyncError, BufferDescriptor, BufferSize, BufferUsages,
    CopyExternalImageDestInfo, Extent3d, ExternalTextureDescriptor, Label, MapMode, MapRangeError,
    Origin3d, QuerySetDescriptor, SamplerDescriptor, SubmissionIndex, TexelCopyBufferLayout,
    TexelCopyTextureInfo, TextureAspect, TextureDescriptor, TextureDimension, TextureFormat,
    TextureUsages, TextureViewDescriptor,
};
use crate::webgpu::bindings::{console_warn, js_error_message};
use crate::webgpu::external::{CopyExternalImageSourceInfo, ExternalImageSource};
use crate::webgpu::{WriteOnly, validate_mapped_subrange};

use super::command::{GlCommandBuffer, execute_command_buffer};
use super::context::{GlContext, GlDevice, PendingFence};
use super::{
    address_mode_to_gl, compare_func_to_gl, mag_filter_to_gl, min_filter_to_gl,
    texture_format_to_gl,
};

#[derive(Default)]
struct GlMapState {
    mapped: Option<(BufferAddress, BufferAddress, bool)>,
    active_views: u32,
    active_ranges: Vec<(BufferAddress, BufferAddress, bool)>,
}

pub(crate) struct GlBufferInner {
    pub(crate) id: u64,
    pub(crate) ctx: Rc<GlContext>,
    pub(crate) raw: Option<WebGlBuffer>,
    pub(crate) target: u32,
    pub(crate) size: BufferAddress,
    pub(crate) usage: BufferUsages,
    pub(crate) keep_cpu_shadow: bool,
    pub(crate) cpu_data: RefCell<Option<Vec<u8>>>,
    destroyed: Cell<bool>,
    map: RefCell<GlMapState>,
}

impl Drop for GlBufferInner {
    fn drop(&mut self) {
        if !self.destroyed.replace(true) {
            self.ctx.state_cache.borrow_mut().invalidate_buffer(self.id);
            if let Some(raw) = &self.raw {
                self.ctx.gl.delete_buffer(Some(raw));
            }
        }
    }
}

impl GlBufferInner {
    pub(crate) fn upload_range(&self, offset: BufferAddress, data: &[u8]) {
        if self.destroyed.get() || data.is_empty() {
            return;
        }
        if let Some(cpu) = self.cpu_data.borrow_mut().as_mut() {
            let start = offset as usize;
            let end = start.saturating_add(data.len()).min(cpu.len());
            if start < end {
                cpu[start..end].copy_from_slice(&data[..(end - start)]);
            }
        }
        if let Some(raw) = &self.raw {
            let gl = &self.ctx.gl;
            if self.target == Gl::ELEMENT_ARRAY_BUFFER {
                gl.bind_vertex_array(None);
            }
            gl.bind_buffer(self.target, Some(raw));
            gl.buffer_sub_data_with_i32_and_u8_array(self.target, offset as i32, data);
            gl.bind_buffer(self.target, None);
            self.ctx.state_cache.borrow_mut().note_external_buffer_unbound(self.target);
        }
    }

    pub(crate) fn ensure_cpu_vec(&self) -> Vec<u8> {
        if let Some(cpu) = self.cpu_data.borrow().as_ref() {
            return cpu.clone();
        }
        let mut out = vec![0u8; self.size as usize];
        if let Some(raw) = &self.raw
            && !self.destroyed.get()
            && !out.is_empty()
        {
            let gl = &self.ctx.gl;
            if self.target == Gl::ELEMENT_ARRAY_BUFFER {
                gl.bind_vertex_array(None);
            }
            gl.bind_buffer(self.target, Some(raw));
            gl.get_buffer_sub_data_with_i32_and_u8_array(self.target, 0, &mut out);
            gl.bind_buffer(self.target, None);
            self.ctx.state_cache.borrow_mut().note_external_buffer_unbound(self.target);
        }
        out
    }
}

/// Direct WebGL2 buffer handle.
#[derive(Clone)]
pub struct GlBuffer {
    pub(crate) inner: Rc<GlBufferInner>,
}

impl fmt::Debug for GlBuffer {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlBuffer")
            .field("size", &self.inner.size)
            .field("usage", &self.inner.usage)
            .finish()
    }
}

impl PartialEq for GlBuffer {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.inner, &other.inner)
    }
}
impl Eq for GlBuffer {}

impl core::hash::Hash for GlBuffer {
    fn hash<H: core::hash::Hasher>(&self, state: &mut H) {
        Rc::as_ptr(&self.inner).hash(state);
    }
}

fn clamp_range(bounds: impl RangeBounds<BufferAddress>, len: BufferAddress) -> (BufferAddress, BufferAddress) {
    let start = match bounds.start_bound() {
        Bound::Included(&b) => b,
        Bound::Excluded(&b) => b.saturating_add(1),
        Bound::Unbounded => 0,
    };
    let end = match bounds.end_bound() {
        Bound::Included(&b) => b.saturating_add(1),
        Bound::Excluded(&b) => b,
        Bound::Unbounded => len,
    };
    let s = start.min(len);
    let e = end.clamp(s, len);
    (s, e - s)
}

impl GlBuffer {
    #[inline] #[must_use] pub fn size(&self) -> BufferAddress { self.inner.size }
    #[inline] #[must_use] pub fn usage(&self) -> BufferUsages { self.inner.usage }

    #[must_use]
    pub fn slice<S: RangeBounds<BufferAddress>>(&self, bounds: S) -> GlBufferSlice<'_> {
        let (offset, size) = clamp_range(bounds, self.inner.size);
        GlBufferSlice { buffer: self, offset, size }
    }

    pub fn map_async(
        &self,
        mode: MapMode,
        bounds: impl RangeBounds<BufferAddress>,
        callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static,
    ) {
        self.slice(bounds).map_async(mode, callback);
    }

    pub fn get_mapped_range<S: RangeBounds<BufferAddress>>(
        &self,
        bounds: S,
    ) -> Result<GlBufferView, MapRangeError> {
        self.slice(bounds).get_mapped_range()
    }

    pub fn get_mapped_range_mut<S: RangeBounds<BufferAddress>>(
        &self,
        bounds: S,
    ) -> Result<GlBufferViewMut, MapRangeError> {
        self.slice(bounds).get_mapped_range_mut()
    }

    pub(crate) fn write_mapped_at_creation(&self, contents: &[u8]) -> Result<(), MapRangeError> {
        if contents.is_empty() {
            return Ok(());
        }
        let mut cpu = self.inner.cpu_data.borrow_mut();
        let Some(buf) = cpu.as_mut() else {
            return Err(MapRangeError("buffer is not mapped at creation".into()));
        };
        if contents.len() > buf.len() {
            return Err(MapRangeError("contents exceed buffer size".into()));
        }
        buf[..contents.len()].copy_from_slice(contents);
        Ok(())
    }

    pub fn unmap(&self) {
        let mapped = {
            let mut m = self.inner.map.borrow_mut();
            assert_eq!(
                m.active_views, 0,
                "cannot call Buffer::unmap() while a BufferView/BufferViewMut is still live"
            );
            m.mapped.take()
        };
        if let Some((start, len, writable)) = mapped {
            if writable && !self.inner.destroyed.get() {
                if let Some(cpu) = self.inner.cpu_data.borrow().as_ref() {
                    let s = start as usize;
                    let e = s.saturating_add(len as usize).min(cpu.len());
                    if s < e && let Some(raw) = &self.inner.raw {
                        let gl = &self.inner.ctx.gl;
                        if self.inner.target == Gl::ELEMENT_ARRAY_BUFFER {
                            gl.bind_vertex_array(None);
                        }
                        gl.bind_buffer(self.inner.target, Some(raw));
                        gl.buffer_sub_data_with_i32_and_u8_array(
                            self.inner.target,
                            start as i32,
                            &cpu[s..e],
                        );
                        gl.bind_buffer(self.inner.target, None);
                        self.inner.ctx.state_cache.borrow_mut().note_external_buffer_unbound(self.inner.target);
                    }
                }
            }
            if !self.inner.keep_cpu_shadow {
                *self.inner.cpu_data.borrow_mut() = None;
            }
        }
    }

    pub fn destroy(&self) {
        if !self.inner.destroyed.replace(true) {
            self.inner.ctx.state_cache.borrow_mut().invalidate_buffer(self.inner.id);
            if let Some(raw) = &self.inner.raw {
                self.inner.ctx.gl.delete_buffer(Some(raw));
            }
            *self.inner.cpu_data.borrow_mut() = None;
            self.inner.map.borrow_mut().mapped = None;
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct GlBufferSlice<'a> {
    buffer: &'a GlBuffer,
    offset: BufferAddress,
    size: BufferAddress,
}

impl<'a> GlBufferSlice<'a> {
    #[inline] #[must_use] pub fn buffer(&self) -> &'a GlBuffer { self.buffer }
    #[inline] #[must_use] pub fn offset(&self) -> BufferAddress { self.offset }
    #[inline] #[must_use] pub fn size(&self) -> BufferSize {
        NonZeroU64::new(self.size).expect("BufferSlice size must be non-zero")
    }
    #[inline] #[must_use] pub fn byte_len(&self) -> BufferAddress { self.size }

    pub fn map_async(
        &self,
        mode: MapMode,
        callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static,
    ) {
        let inner = Rc::clone(&self.buffer.inner);
        let (offset, size, writable) = (self.offset, self.size, mode == MapMode::Write);
        let delivered = Rc::new(Cell::new(false));
        let cb_slot: Rc<RefCell<Option<Box<dyn FnOnce(Result<(), BufferAsyncError>) + 'static>>>> =
            Rc::new(RefCell::new(Some(Box::new(callback))));

        let run_once = move |inner: Rc<GlBufferInner>,
                             delivered: Rc<Cell<bool>>,
                             cb_slot: Rc<RefCell<Option<Box<dyn FnOnce(Result<(), BufferAsyncError>) + 'static>>>>| {
            if delivered.replace(true) {
                return;
            }
            let outcome = if inner.destroyed.get() || inner.ctx.is_lost() {
                Err(BufferAsyncError)
            } else {
                if inner.cpu_data.borrow().is_none() {
                    let bytes = inner.ensure_cpu_vec();
                    *inner.cpu_data.borrow_mut() = Some(bytes);
                }
                inner.map.borrow_mut().mapped = Some((offset, size, writable));
                Ok(())
            };
            if let Some(cb) = cb_slot.borrow_mut().take() {
                cb(outcome);
            }
        };

        let i1 = Rc::clone(&inner);
        let d1 = Rc::clone(&delivered);
        let c1 = Rc::clone(&cb_slot);
        inner.ctx.pending_maps.borrow_mut().push(Box::new(move || {
            run_once(i1, d1, c1);
        }));

        let i2 = Rc::clone(&inner);
        let d2 = Rc::clone(&delivered);
        let c2 = Rc::clone(&cb_slot);
        spawn_local(async move {
            run_once(i2, d2, c2);
        });
    }

    pub fn get_mapped_range(&self) -> Result<GlBufferView, MapRangeError> {
        let req_end = self
            .offset
            .checked_add(self.size)
            .ok_or_else(|| MapRangeError("mapped range overflow".into()))?;
        let mut m = self.buffer.inner.map.borrow_mut();
        let Some((ms, mlen, writable)) = m.mapped else {
            return Err(MapRangeError("buffer is not mapped".into()));
        };
        validate_mapped_subrange(ms, ms + mlen, writable, self.offset, req_end, false, &m.active_ranges)?;
        m.active_views += 1;
        m.active_ranges.push((self.offset, req_end, false));
        drop(m);
        let data = self
            .buffer
            .inner
            .cpu_data
            .borrow()
            .as_ref()
            .map(|c| c[self.offset as usize..req_end as usize].to_vec())
            .unwrap_or_else(|| vec![0u8; self.size as usize]);
        Ok(GlBufferView {
            buffer: self.buffer.clone(),
            range: (self.offset, req_end),
            data,
        })
    }

    pub fn get_mapped_range_mut(&self) -> Result<GlBufferViewMut, MapRangeError> {
        let req_end = self
            .offset
            .checked_add(self.size)
            .ok_or_else(|| MapRangeError("mapped range overflow".into()))?;
        let mut m = self.buffer.inner.map.borrow_mut();
        let Some((ms, mlen, writable)) = m.mapped else {
            return Err(MapRangeError("buffer is not mapped".into()));
        };
        validate_mapped_subrange(ms, ms + mlen, writable, self.offset, req_end, true, &m.active_ranges)?;
        m.active_views += 1;
        m.active_ranges.push((self.offset, req_end, true));
        drop(m);
        let data = self
            .buffer
            .inner
            .cpu_data
            .borrow()
            .as_ref()
            .map(|c| c[self.offset as usize..req_end as usize].to_vec())
            .unwrap_or_else(|| vec![0u8; self.size as usize]);
        Ok(GlBufferViewMut {
            buffer: self.buffer.clone(),
            range: (self.offset, req_end),
            data,
        })
    }
}

#[derive(Debug)]
pub struct GlBufferView {
    buffer: GlBuffer,
    range: (BufferAddress, BufferAddress),
    data: Vec<u8>,
}

impl Deref for GlBufferView {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { &self.data }
}

impl Drop for GlBufferView {
    fn drop(&mut self) {
        let mut m = self.buffer.inner.map.borrow_mut();
        m.active_views = m.active_views.saturating_sub(1);
        if let Some(pos) = m
            .active_ranges
            .iter()
            .position(|&(s, e, w)| s == self.range.0 && e == self.range.1 && !w)
        {
            m.active_ranges.swap_remove(pos);
        }
    }
}

#[derive(Debug)]
pub struct GlBufferViewMut {
    buffer: GlBuffer,
    range: (BufferAddress, BufferAddress),
    data: Vec<u8>,
}

impl GlBufferViewMut {
    #[inline]
    pub fn slice<I: SliceIndex<[u8], Output = [u8]>>(&mut self, bounds: I) -> WriteOnly<'_, [u8]> {
        WriteOnly::new(&mut self.data[bounds])
    }

    #[inline]
    pub fn copy_from_slice(&mut self, src: &[u8]) {
        self.data.copy_from_slice(src);
    }
}

impl Deref for GlBufferViewMut {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { &self.data }
}

impl DerefMut for GlBufferViewMut {
    #[inline] fn deref_mut(&mut self) -> &mut [u8] { &mut self.data }
}

impl Drop for GlBufferViewMut {
    fn drop(&mut self) {
        if let Some(cpu) = self.buffer.inner.cpu_data.borrow_mut().as_mut() {
            let s = self.range.0 as usize;
            let e = self.range.1 as usize;
            if e <= cpu.len() && self.data.len() == e - s {
                cpu[s..e].copy_from_slice(&self.data);
            }
        }
        let mut m = self.buffer.inner.map.borrow_mut();
        m.active_views = m.active_views.saturating_sub(1);
        if let Some(pos) = m
            .active_ranges
            .iter()
            .position(|&(s, e, w)| s == self.range.0 && e == self.range.1 && w)
        {
            m.active_ranges.swap_remove(pos);
        }
    }
}

/// Staging write view returned by [`GlQueue::write_buffer_with`].
pub struct GlQueueWriteBufferView<'a> {
    queue: &'a GlQueue,
    buffer: GlBuffer,
    offset: BufferAddress,
    data: Vec<u8>,
}

impl Deref for GlQueueWriteBufferView<'_> {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { &self.data }
}
impl DerefMut for GlQueueWriteBufferView<'_> {
    #[inline] fn deref_mut(&mut self) -> &mut [u8] { &mut self.data }
}
impl Drop for GlQueueWriteBufferView<'_> {
    fn drop(&mut self) {
        self.queue.write_buffer(&self.buffer, self.offset, &self.data);
    }
}

pub(crate) enum GlTextureBacking {
    Texture2D {
        raw: WebGlTexture,
        owned: bool,
        swapchain_fbo: Option<(u64, WebGlFramebuffer)>,
    },
    Texture2DArray {
        raw: WebGlTexture,
    },
    Renderbuffer {
        raw: WebGlRenderbuffer,
    },
    /// Context lost, unsupported format, or GL handle creation returned `null`.
    Invalid,
}

pub(crate) struct GlTextureInner {
    pub(crate) id: u64,
    pub(crate) ctx: Rc<GlContext>,
    pub(crate) backing: GlTextureBacking,
    pub(crate) size: Extent3d,
    pub(crate) mip_level_count: u32,
    pub(crate) sample_count: u32,
    pub(crate) dimension: TextureDimension,
    pub(crate) format: TextureFormat,
    pub(crate) usage: TextureUsages,
    pub(crate) mip_range: Cell<(u32, u32)>,
    destroyed: Cell<bool>,
}

impl GlTextureInner {
    #[inline]
    pub(crate) fn id(&self) -> u64 {
        self.id
    }

    pub(crate) fn gl_target(&self) -> u32 {
        match self.backing {
            GlTextureBacking::Texture2D { .. } | GlTextureBacking::Invalid => Gl::TEXTURE_2D,
            GlTextureBacking::Texture2DArray { .. } => Gl::TEXTURE_2D_ARRAY,
            GlTextureBacking::Renderbuffer { .. } => Gl::RENDERBUFFER,
        }
    }

    pub(crate) fn raw_texture(&self) -> Option<&WebGlTexture> {
        match &self.backing {
            GlTextureBacking::Texture2D { raw, .. } | GlTextureBacking::Texture2DArray { raw } => {
                Some(raw)
            }
            GlTextureBacking::Renderbuffer { .. } | GlTextureBacking::Invalid => None,
        }
    }

    fn evict_fbo_cache(&self) {
        let id = self.id;
        let mut cache = self.ctx.fbo_cache.borrow_mut();
        let mut evicted_fbo_ids = Vec::new();
        cache.retain(|k, (fbo_id, fbo)| {
            let uses = k.colors.iter().any(|&(tid, _, _)| tid == id)
                || k.depth_stencil.is_some_and(|(tid, _, _)| tid == id);
            if uses {
                evicted_fbo_ids.push(*fbo_id);
                self.ctx.gl.delete_framebuffer(Some(fbo));
                false
            } else {
                true
            }
        });
        drop(cache);
        if !evicted_fbo_ids.is_empty() {
            let mut state = self.ctx.state_cache.borrow_mut();
            for fbo_id in evicted_fbo_ids {
                state.invalidate_framebuffer(fbo_id);
            }
        }
    }

    fn destroy_inner(&self) {
        if self.destroyed.replace(true) {
            return;
        }
        self.ctx.state_cache.borrow_mut().invalidate_texture(self.id);
        self.evict_fbo_cache();
        match &self.backing {
            GlTextureBacking::Texture2D { raw, owned: true, .. }
            | GlTextureBacking::Texture2DArray { raw } => {
                self.ctx.gl.delete_texture(Some(raw));
            }
            GlTextureBacking::Texture2D { owned: false, .. } | GlTextureBacking::Invalid => {}
            GlTextureBacking::Renderbuffer { raw } => {
                self.ctx.gl.delete_renderbuffer(Some(raw));
            }
        }
    }
}

impl Drop for GlTextureInner {
    fn drop(&mut self) {
        self.destroy_inner();
    }
}

/// Direct WebGL2 texture or renderbuffer handle.
#[derive(Clone)]
pub struct GlTexture {
    pub(crate) inner: Rc<GlTextureInner>,
}

impl fmt::Debug for GlTexture {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlTexture")
            .field("size", &self.inner.size)
            .field("format", &self.inner.format)
            .field("mip_level_count", &self.inner.mip_level_count)
            .finish()
    }
}

impl PartialEq for GlTexture {
    fn eq(&self, other: &Self) -> bool {
        Rc::ptr_eq(&self.inner, &other.inner)
    }
}
impl Eq for GlTexture {}

impl core::hash::Hash for GlTexture {
    fn hash<H: core::hash::Hasher>(&self, state: &mut H) {
        Rc::as_ptr(&self.inner).hash(state);
    }
}

impl GlTexture {
    pub(crate) fn from_swapchain(
        ctx: Rc<GlContext>,
        raw: WebGlTexture,
        fbo_id: u64,
        fbo: WebGlFramebuffer,
        size: Extent3d,
        dimension: TextureDimension,
        format: TextureFormat,
        usage: TextureUsages,
    ) -> Self {
        let id = ctx.alloc_texture_id();
        Self {
            inner: Rc::new(GlTextureInner {
                id,
                ctx,
                backing: GlTextureBacking::Texture2D {
                    raw,
                    owned: false,
                    swapchain_fbo: Some((fbo_id, fbo)),
                },
                size,
                mip_level_count: 1,
                sample_count: 1,
                dimension,
                format,
                usage,
                mip_range: Cell::new((0, 0)),
                destroyed: Cell::new(false),
            }),
        }
    }

    #[must_use]
    pub fn create_view(&self, desc: &TextureViewDescriptor<Label<'_>>) -> GlTextureView {
        let base_mip = desc.base_mip_level;
        let mip_count = desc
            .mip_level_count
            .unwrap_or_else(|| self.inner.mip_level_count.saturating_sub(base_mip).max(1));
        let base_layer = desc.base_array_layer;
        let layer_count = desc.array_layer_count.unwrap_or_else(|| {
            self.inner
                .size
                .depth_or_array_layers
                .saturating_sub(base_layer)
                .max(1)
        });
        GlTextureView {
            texture: self.clone(),
            format: desc.format.unwrap_or(self.inner.format),
            base_mip_level: base_mip,
            mip_level_count: mip_count,
            base_array_layer: base_layer,
            array_layer_count: layer_count,
        }
    }

    pub fn destroy(&self) { self.inner.destroy_inner(); }
    #[inline] #[must_use] pub fn size(&self) -> Extent3d { self.inner.size }
    #[inline] #[must_use] pub fn width(&self) -> u32 { self.inner.size.width }
    #[inline] #[must_use] pub fn height(&self) -> u32 { self.inner.size.height }
    #[inline] #[must_use] pub fn depth_or_array_layers(&self) -> u32 { self.inner.size.depth_or_array_layers }
    #[inline] #[must_use] pub fn mip_level_count(&self) -> u32 { self.inner.mip_level_count }
    #[inline] #[must_use] pub fn sample_count(&self) -> u32 { self.inner.sample_count }
    #[inline] #[must_use] pub fn dimension(&self) -> TextureDimension { self.inner.dimension }
    #[inline] #[must_use] pub fn format(&self) -> TextureFormat { self.inner.format }
    #[inline] #[must_use] pub fn usage(&self) -> TextureUsages { self.inner.usage }
    #[must_use]
    pub fn as_image_copy(&self) -> TexelCopyTextureInfo<&Self> {
        TexelCopyTextureInfo {
            texture: self,
            mip_level: 0,
            origin: Origin3d::ZERO,
            aspect: TextureAspect::All,
        }
    }
}

#[derive(Clone, Debug)]
pub struct GlTextureView {
    pub(crate) texture: GlTexture,
    pub(crate) format: TextureFormat,
    pub(crate) base_mip_level: u32,
    pub(crate) mip_level_count: u32,
    pub(crate) base_array_layer: u32,
    pub(crate) array_layer_count: u32,
}

impl PartialEq for GlTextureView {
    fn eq(&self, other: &Self) -> bool {
        self.texture == other.texture
            && self.format == other.format
            && self.base_mip_level == other.base_mip_level
            && self.mip_level_count == other.mip_level_count
            && self.base_array_layer == other.base_array_layer
            && self.array_layer_count == other.array_layer_count
    }
}
impl Eq for GlTextureView {}

impl GlTextureView {
    #[inline] #[must_use] pub fn format(&self) -> TextureFormat { self.format }
    #[inline] #[must_use] pub fn texture(&self) -> &GlTexture { &self.texture }
}

pub(crate) struct GlSamplerInner {
    pub(crate) id: u64,
    ctx: Rc<GlContext>,
    pub(crate) raw: Option<WebGlSampler>,
}

impl Drop for GlSamplerInner {
    fn drop(&mut self) {
        self.ctx.state_cache.borrow_mut().invalidate_sampler(self.id);
        if let Some(raw) = &self.raw {
            self.ctx.gl.delete_sampler(Some(raw));
        }
    }
}

#[derive(Clone)]
pub struct GlSampler {
    pub(crate) inner: Rc<GlSamplerInner>,
}

impl fmt::Debug for GlSampler {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlSampler").finish()
    }
}
impl PartialEq for GlSampler {
    fn eq(&self, other: &Self) -> bool { Rc::ptr_eq(&self.inner, &other.inner) }
}
impl Eq for GlSampler {}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GlQuerySet;
impl GlQuerySet {
    pub fn destroy(&self) {}
}

#[derive(Clone, Debug)]
pub struct GlExternalTexture;
impl GlExternalTexture {
    pub fn destroy(&self) {}
}

pub(crate) struct GlQueueInner {
    pub(crate) ctx: Rc<GlContext>,
    next_submission: Cell<u64>,
}

impl GlQueueInner {
    pub(crate) fn new(ctx: Rc<GlContext>) -> Self {
        Self { ctx, next_submission: Cell::new(1) }
    }
}

#[derive(Clone)]
pub struct GlQueue {
    pub(crate) inner: Rc<GlQueueInner>,
}

impl fmt::Debug for GlQueue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlQueue").finish()
    }
}

impl GlQueue {
    pub(crate) fn new(inner: GlQueueInner) -> Self {
        Self { inner: Rc::new(inner) }
    }

    pub fn write_buffer(&self, buffer: &GlBuffer, offset: BufferAddress, data: &[u8]) {
        buffer.inner.upload_range(offset, data);
    }

    #[must_use]
    pub fn write_buffer_with(
        &self,
        buffer: &GlBuffer,
        offset: BufferAddress,
        size: BufferSize,
    ) -> Option<GlQueueWriteBufferView<'_>> {
        let len = usize::try_from(size.get()).ok()?;
        Some(GlQueueWriteBufferView {
            queue: self,
            buffer: buffer.clone(),
            offset,
            data: vec![0u8; len],
        })
    }

    pub fn write_texture(
        &self,
        texture: TexelCopyTextureInfo<&GlTexture>,
        data: &[u8],
        data_layout: TexelCopyBufferLayout,
        size: Extent3d,
    ) {
        write_texture_impl(&self.inner.ctx, texture, data, data_layout, size);
    }

    pub fn copy_external_image_to_texture(
        &self,
        source: &CopyExternalImageSourceInfo,
        destination: CopyExternalImageDestInfo<&GlTexture>,
        copy_size: Extent3d,
    ) {
        if let Err(err) = self.try_copy_external_image_to_texture(source, destination, copy_size) {
            console_warn(&format!("rune-gpu(webgl2): copyExternalImageToTexture failed: {err}"));
        }
    }

    pub fn try_copy_external_image_to_texture(
        &self,
        source: &CopyExternalImageSourceInfo,
        destination: CopyExternalImageDestInfo<&GlTexture>,
        copy_size: Extent3d,
    ) -> Result<(), String> {
        let gl = &self.inner.ctx.gl;
        if self.inner.ctx.is_lost() {
            return Err("WebGL2 context lost".into());
        }
        let Some(raw_tex) = destination.texture.inner.raw_texture() else {
            return Err("cannot copy external image into renderbuffer".into());
        };
        let Some(fmt) = texture_format_to_gl(destination.texture.format()) else {
            return Err(format!("unsupported WebGL2 format {:?}", destination.texture.format()));
        };
        let target = destination.texture.inner.gl_target();
        gl.bind_texture(target, Some(raw_tex));
        gl.pixel_storei(Gl::UNPACK_ALIGNMENT, 1);
        if source.flip_y {
            gl.pixel_storei(Gl::UNPACK_FLIP_Y_WEBGL, 1);
        }
        if destination.premultiplied_alpha {
            gl.pixel_storei(Gl::UNPACK_PREMULTIPLY_ALPHA_WEBGL, 1);
        }
        if source.origin.x != 0 {
            gl.pixel_storei(Gl::UNPACK_SKIP_PIXELS, source.origin.x as i32);
        }
        if source.origin.y != 0 {
            gl.pixel_storei(Gl::UNPACK_SKIP_ROWS, source.origin.y as i32);
        }

        let res = match &source.source {
            ExternalImageSource::ImageBitmap(bmp) => gl
                .tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_image_bitmap(
                    target,
                    destination.mip_level as i32,
                    destination.origin.x as i32,
                    destination.origin.y as i32,
                    copy_size.width as i32,
                    copy_size.height as i32,
                    fmt.format,
                    fmt.data_type,
                    bmp,
                ),
            ExternalImageSource::HTMLCanvasElement(canvas) => gl
                .tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_html_canvas_element(
                    target,
                    destination.mip_level as i32,
                    destination.origin.x as i32,
                    destination.origin.y as i32,
                    copy_size.width as i32,
                    copy_size.height as i32,
                    fmt.format,
                    fmt.data_type,
                    canvas,
                ),
            ExternalImageSource::OffscreenCanvas(canvas) => gl
                .tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_offscreen_canvas(
                    target,
                    destination.mip_level as i32,
                    destination.origin.x as i32,
                    destination.origin.y as i32,
                    copy_size.width as i32,
                    copy_size.height as i32,
                    fmt.format,
                    fmt.data_type,
                    canvas,
                ),
            ExternalImageSource::HTMLVideoElement(video) => gl
                .tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_html_video_element(
                    target,
                    destination.mip_level as i32,
                    destination.origin.x as i32,
                    destination.origin.y as i32,
                    copy_size.width as i32,
                    copy_size.height as i32,
                    fmt.format,
                    fmt.data_type,
                    video,
                ),
            ExternalImageSource::VideoFrame(_) => {
                Err(wasm_bindgen::JsValue::from_str("VideoFrame upload not supported on WebGL2"))
            }
        };

        if source.flip_y {
            gl.pixel_storei(Gl::UNPACK_FLIP_Y_WEBGL, 0);
        }
        if destination.premultiplied_alpha {
            gl.pixel_storei(Gl::UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);
        }
        if source.origin.x != 0 {
            gl.pixel_storei(Gl::UNPACK_SKIP_PIXELS, 0);
        }
        if source.origin.y != 0 {
            gl.pixel_storei(Gl::UNPACK_SKIP_ROWS, 0);
        }
        gl.pixel_storei(Gl::UNPACK_ALIGNMENT, 4);
        gl.bind_texture(target, None);
        self.inner.ctx.state_cache.borrow_mut().note_external_texture_unbound(target);

        res.map_err(|err| js_error_message(&err))
    }

    pub fn submit<I: IntoIterator<Item = GlCommandBuffer>>(
        &self,
        command_buffers: I,
    ) -> SubmissionIndex {
        let mut work_done = Vec::new();
        let mut pending_maps = Vec::new();
        for mut cmd in command_buffers {
            let (commands, maps, callbacks) = cmd.take_for_submit();
            execute_command_buffer(&self.inner.ctx, &commands);
            pending_maps.extend(maps);
            work_done.extend(callbacks);
        }
        for map in pending_maps {
            map.buffer
                .slice(map.offset..map.offset.saturating_add(map.size))
                .map_async(map.mode, map.callback);
        }
        if !work_done.is_empty() {
            let sync = self
                .inner
                .ctx
                .gl
                .fence_sync(Gl::SYNC_GPU_COMMANDS_COMPLETE, 0);
            self.inner.ctx.gl.flush();
            self.inner
                .ctx
                .pending_fences
                .borrow_mut()
                .push(PendingFence { sync, callbacks: work_done });
        }
        let seq = self.inner.next_submission.get();
        self.inner.next_submission.set(seq.wrapping_add(1));
        SubmissionIndex::new(seq)
    }

    #[inline] #[must_use] pub fn get_timestamp_period(&self) -> f32 { 1.0 }

    #[inline]
    pub fn present(&self, frame: super::surface::GlSurfaceTexture) {
        frame.present();
    }

    pub fn on_submitted_work_done(&self, callback: impl FnOnce() + 'static) {
        // Sanity-check GL errors at work-done / handover barriers so broken drivers cleanly
        // increment `error_gen` and trigger CPU fallback instead of flipping onto a blank frame.
        self.inner.ctx.check_gl_errors("on_submitted_work_done");
        let sync = self
            .inner
            .ctx
            .gl
            .fence_sync(Gl::SYNC_GPU_COMMANDS_COMPLETE, 0);
        self.inner.ctx.gl.flush();
        self.inner.ctx.pending_fences.borrow_mut().push(PendingFence {
            sync,
            callbacks: vec![Box::new(callback)],
        });
    }
}

pub(crate) fn write_texture_impl(
    ctx: &GlContext,
    texture: TexelCopyTextureInfo<&GlTexture>,
    data: &[u8],
    data_layout: TexelCopyBufferLayout,
    size: Extent3d,
) {
    let gl = &ctx.gl;
    if size.width == 0 || size.height == 0 || size.depth_or_array_layers == 0 {
        return;
    }
    let Some(raw_tex) = texture.texture.inner.raw_texture() else {
        return;
    };
    let Some(fmt) = texture_format_to_gl(texture.texture.format()) else {
        return;
    };
    let offset = data_layout.offset as usize;
    if offset >= data.len() {
        return;
    }
    let slice = &data[offset..];
    let bpp = fmt.bytes_per_pixel;
    let tight_row = size.width.saturating_mul(bpp);
    let bpr = data_layout.bytes_per_row.unwrap_or(tight_row);
    let target = texture.texture.inner.gl_target();

    gl.bind_texture(target, Some(raw_tex));
    gl.pixel_storei(Gl::UNPACK_ALIGNMENT, 1);

    let repacked: Option<Vec<u8>>;
    let upload_slice: &[u8];
    if size.height > 1 && bpr != tight_row {
        if bpr % bpp == 0 {
            gl.pixel_storei(Gl::UNPACK_ROW_LENGTH, (bpr / bpp) as i32);
            repacked = None;
            upload_slice = slice;
        } else {
            let mut tight = Vec::with_capacity((tight_row * size.height * size.depth_or_array_layers) as usize);
            let rows_per_img = data_layout.rows_per_image.unwrap_or(size.height);
            for z in 0..size.depth_or_array_layers {
                for y in 0..size.height {
                    let row_start = ((z * rows_per_img + y) * bpr) as usize;
                    let row_end = (row_start + tight_row as usize).min(slice.len());
                    if row_start < row_end {
                        tight.extend_from_slice(&slice[row_start..row_end]);
                    }
                    let wrote = row_end.saturating_sub(row_start);
                    if wrote < tight_row as usize {
                        tight.resize(tight.len() + (tight_row as usize - wrote), 0);
                    }
                }
            }
            gl.pixel_storei(Gl::UNPACK_ROW_LENGTH, 0);
            repacked = Some(tight);
            upload_slice = repacked.as_deref().unwrap_or(&[]);
        }
    } else {
        gl.pixel_storei(Gl::UNPACK_ROW_LENGTH, 0);
        repacked = None;
        upload_slice = slice;
    }

    if target == Gl::TEXTURE_2D {
        if fmt.data_type == Gl::UNSIGNED_BYTE {
            let _ = gl.tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_opt_u8_array(
                Gl::TEXTURE_2D,
                texture.mip_level as i32,
                texture.origin.x as i32,
                texture.origin.y as i32,
                size.width as i32,
                size.height as i32,
                fmt.format,
                fmt.data_type,
                Some(upload_slice),
            );
        } else if let Some(view) = typed_array_view_for_gl_type(fmt.data_type, upload_slice) {
            let _ = gl.tex_sub_image_2d_with_i32_and_i32_and_u32_and_type_and_opt_array_buffer_view(
                Gl::TEXTURE_2D,
                texture.mip_level as i32,
                texture.origin.x as i32,
                texture.origin.y as i32,
                size.width as i32,
                size.height as i32,
                fmt.format,
                fmt.data_type,
                Some(&view),
            );
        }
    } else {
        if let Some(rpi) = data_layout.rows_per_image
            && size.depth_or_array_layers > 1
        {
            gl.pixel_storei(Gl::UNPACK_IMAGE_HEIGHT, rpi as i32);
        }
        if fmt.data_type == Gl::UNSIGNED_BYTE {
            let _ = gl.tex_sub_image_3d_with_opt_u8_array(
                target,
                texture.mip_level as i32,
                texture.origin.x as i32,
                texture.origin.y as i32,
                texture.origin.z as i32,
                size.width as i32,
                size.height as i32,
                size.depth_or_array_layers as i32,
                fmt.format,
                fmt.data_type,
                Some(upload_slice),
            );
        } else if let Some(view) = typed_array_view_for_gl_type(fmt.data_type, upload_slice) {
            let _ = gl.tex_sub_image_3d_with_opt_array_buffer_view(
                target,
                texture.mip_level as i32,
                texture.origin.x as i32,
                texture.origin.y as i32,
                texture.origin.z as i32,
                size.width as i32,
                size.height as i32,
                size.depth_or_array_layers as i32,
                fmt.format,
                fmt.data_type,
                Some(&view),
            );
        }
        gl.pixel_storei(Gl::UNPACK_IMAGE_HEIGHT, 0);
    }

    drop(repacked);
    gl.pixel_storei(Gl::UNPACK_ROW_LENGTH, 0);
    gl.pixel_storei(Gl::UNPACK_ALIGNMENT, 4);
    gl.bind_texture(target, None);
    ctx.state_cache.borrow_mut().note_external_texture_unbound(target);
}

fn typed_array_view_for_gl_type(data_type: u32, bytes: &[u8]) -> Option<js_sys::Object> {
    match data_type {
        Gl::UNSIGNED_BYTE => Some(js_sys::Uint8Array::from(bytes).into()),
        Gl::BYTE => {
            let vals: Vec<i8> = bytes.iter().map(|&b| b as i8).collect();
            Some(js_sys::Int8Array::from(vals.as_slice()).into())
        }
        Gl::UNSIGNED_SHORT | Gl::HALF_FLOAT => {
            let vals: Vec<u16> = bytes
                .chunks_exact(2)
                .map(|c| u16::from_ne_bytes([c[0], c[1]]))
                .collect();
            Some(js_sys::Uint16Array::from(vals.as_slice()).into())
        }
        Gl::SHORT => {
            let vals: Vec<i16> = bytes
                .chunks_exact(2)
                .map(|c| i16::from_ne_bytes([c[0], c[1]]))
                .collect();
            Some(js_sys::Int16Array::from(vals.as_slice()).into())
        }
        Gl::UNSIGNED_INT => {
            let vals: Vec<u32> = bytes
                .chunks_exact(4)
                .map(|c| u32::from_ne_bytes([c[0], c[1], c[2], c[3]]))
                .collect();
            Some(js_sys::Uint32Array::from(vals.as_slice()).into())
        }
        Gl::INT => {
            let vals: Vec<i32> = bytes
                .chunks_exact(4)
                .map(|c| i32::from_ne_bytes([c[0], c[1], c[2], c[3]]))
                .collect();
            Some(js_sys::Int32Array::from(vals.as_slice()).into())
        }
        Gl::FLOAT => {
            let vals: Vec<f32> = bytes
                .chunks_exact(4)
                .map(|c| f32::from_ne_bytes([c[0], c[1], c[2], c[3]]))
                .collect();
            Some(js_sys::Float32Array::from(vals.as_slice()).into())
        }
        _ => Some(js_sys::Uint8Array::from(bytes).into()),
    }
}

impl GlDevice {
    #[must_use]
    pub fn create_buffer(&self, desc: &BufferDescriptor<Label<'_>>) -> GlBuffer {
        let is_cpu_only = desc.usage.contains(BufferUsages::MAP_READ)
            && !desc.usage.intersects(
                BufferUsages::VERTEX
                    | BufferUsages::INDEX
                    | BufferUsages::UNIFORM
                    | BufferUsages::STORAGE
                    | BufferUsages::INDIRECT
                    | BufferUsages::COPY_SRC,
            );
        let keep_cpu_shadow = desc.usage.intersects(BufferUsages::MAP_READ | BufferUsages::MAP_WRITE);
        let target = if desc.usage.contains(BufferUsages::INDEX) {
            Gl::ELEMENT_ARRAY_BUFFER
        } else if desc.usage.contains(BufferUsages::UNIFORM) {
            Gl::UNIFORM_BUFFER
        } else {
            Gl::ARRAY_BUFFER
        };

        let raw = if is_cpu_only || self.is_lost() {
            None
        } else {
            let gl = &self.ctx.gl;
            let buf = gl.create_buffer();
            if let Some(b) = &buf {
                if target == Gl::ELEMENT_ARRAY_BUFFER {
                    gl.bind_vertex_array(None);
                }
                gl.bind_buffer(target, Some(b));
                let gl_usage = if desc.usage.contains(BufferUsages::COPY_DST) {
                    Gl::DYNAMIC_DRAW
                } else {
                    Gl::STATIC_DRAW
                };
                gl.buffer_data_with_i32(target, desc.size as i32, gl_usage);
                gl.bind_buffer(target, None);
                self.ctx.state_cache.borrow_mut().note_external_buffer_unbound(target);
            }
            buf
        };

        let cpu_data = if desc.mapped_at_creation || keep_cpu_shadow {
            Some(vec![0u8; desc.size as usize])
        } else {
            None
        };
        let initial_map = if desc.mapped_at_creation {
            Some((0, desc.size, true))
        } else {
            None
        };

        GlBuffer {
            inner: Rc::new(GlBufferInner {
                id: self.ctx.alloc_resource_id(),
                ctx: Rc::clone(&self.ctx),
                raw,
                target,
                size: desc.size,
                usage: desc.usage,
                keep_cpu_shadow,
                cpu_data: RefCell::new(cpu_data),
                destroyed: Cell::new(false),
                map: RefCell::new(GlMapState {
                    mapped: initial_map,
                    active_views: 0,
                    active_ranges: Vec::new(),
                }),
            }),
        }
    }

    #[must_use]
    pub fn create_texture(
        &self,
        desc: &TextureDescriptor<Label<'_>, &[TextureFormat]>,
    ) -> GlTexture {
        let id = self.ctx.alloc_texture_id();
        let w = desc.size.width.max(1);
        let h = desc.size.height.max(1);
        let layers = desc.size.depth_or_array_layers.max(1);
        let mips = desc.mip_level_count.max(1);

        let is_float_color = matches!(
            desc.format,
            TextureFormat::R16Float
                | TextureFormat::Rg16Float
                | TextureFormat::Rgba16Float
                | TextureFormat::R32Float
                | TextureFormat::Rg32Float
                | TextureFormat::Rgba32Float
        );

        let backing = if self.is_lost() {
            GlTextureBacking::Invalid
        } else if desc.usage.contains(TextureUsages::RENDER_ATTACHMENT)
            && is_float_color
            && !self.ctx.has_color_buffer_float
        {
            self.ctx.error_hub.report_validation(format!(
                "WebGL2 float render target {:?} requires EXT_color_buffer_float",
                desc.format
            ));
            GlTextureBacking::Invalid
        } else if let Some(fmt) = texture_format_to_gl(desc.format) {
            let gl = &self.ctx.gl;
            if fmt.is_depth_stencil && !desc.usage.contains(TextureUsages::TEXTURE_BINDING) {
                match gl.create_renderbuffer() {
                    Some(rb) => {
                        gl.bind_renderbuffer(Gl::RENDERBUFFER, Some(&rb));
                        gl.renderbuffer_storage(Gl::RENDERBUFFER, fmt.internal, w as i32, h as i32);
                        gl.bind_renderbuffer(Gl::RENDERBUFFER, None);
                        GlTextureBacking::Renderbuffer { raw: rb }
                    }
                    None => {
                        self.ctx.error_hub.report_internal(format!(
                            "WebGL2 createRenderbuffer returned null for {:?} ({w}x{h})",
                            desc.format
                        ));
                        GlTextureBacking::Invalid
                    }
                }
            } else if layers > 1 {
                match gl.create_texture() {
                    Some(tex) => {
                        gl.bind_texture(Gl::TEXTURE_2D_ARRAY, Some(&tex));
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_MIN_FILTER, Gl::NEAREST as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_MAG_FILTER, Gl::NEAREST as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_WRAP_S, Gl::CLAMP_TO_EDGE as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_WRAP_T, Gl::CLAMP_TO_EDGE as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_BASE_LEVEL, 0);
                        gl.tex_parameteri(Gl::TEXTURE_2D_ARRAY, Gl::TEXTURE_MAX_LEVEL, (mips - 1) as i32);
                        gl.tex_storage_3d(
                            Gl::TEXTURE_2D_ARRAY,
                            mips as i32,
                            fmt.internal,
                            w as i32,
                            h as i32,
                            layers as i32,
                        );
                        gl.bind_texture(Gl::TEXTURE_2D_ARRAY, None);
                        self.ctx.state_cache.borrow_mut().note_external_texture_unbound(Gl::TEXTURE_2D_ARRAY);
                        GlTextureBacking::Texture2DArray { raw: tex }
                    }
                    None => {
                        self.ctx.error_hub.report_internal(format!(
                            "WebGL2 createTexture returned null for {:?} ({w}x{h}x{layers})",
                            desc.format
                        ));
                        GlTextureBacking::Invalid
                    }
                }
            } else {
                match gl.create_texture() {
                    Some(tex) => {
                        gl.bind_texture(Gl::TEXTURE_2D, Some(&tex));
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MIN_FILTER, Gl::NEAREST as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MAG_FILTER, Gl::NEAREST as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_WRAP_S, Gl::CLAMP_TO_EDGE as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_WRAP_T, Gl::CLAMP_TO_EDGE as i32);
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_BASE_LEVEL, 0);
                        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MAX_LEVEL, (mips - 1) as i32);
                        gl.tex_storage_2d(Gl::TEXTURE_2D, mips as i32, fmt.internal, w as i32, h as i32);
                        gl.bind_texture(Gl::TEXTURE_2D, None);
                        self.ctx.state_cache.borrow_mut().note_external_texture_unbound(Gl::TEXTURE_2D);
                        GlTextureBacking::Texture2D {
                            raw: tex,
                            owned: true,
                            swapchain_fbo: None,
                        }
                    }
                    None => {
                        self.ctx.error_hub.report_internal(format!(
                            "WebGL2 createTexture returned null for {:?} ({w}x{h})",
                            desc.format
                        ));
                        GlTextureBacking::Invalid
                    }
                }
            }
        } else {
            self.ctx
                .error_hub
                .report_validation(format!("unsupported WebGL2 texture format {:?}", desc.format));
            GlTextureBacking::Invalid
        };

        GlTexture {
            inner: Rc::new(GlTextureInner {
                id,
                ctx: Rc::clone(&self.ctx),
                backing,
                size: desc.size,
                mip_level_count: mips,
                sample_count: desc.sample_count.max(1),
                dimension: desc.dimension,
                format: desc.format,
                usage: desc.usage,
                mip_range: Cell::new((0, mips - 1)),
                destroyed: Cell::new(false),
            }),
        }
    }

    #[must_use]
    pub fn create_sampler(&self, desc: &SamplerDescriptor<Label<'_>>) -> GlSampler {
        let gl = &self.ctx.gl;
        let raw = gl.create_sampler();
        if let Some(s) = &raw {
            gl.sampler_parameteri(s, Gl::TEXTURE_WRAP_S, address_mode_to_gl(desc.address_mode_u) as i32);
            gl.sampler_parameteri(s, Gl::TEXTURE_WRAP_T, address_mode_to_gl(desc.address_mode_v) as i32);
            gl.sampler_parameteri(s, Gl::TEXTURE_WRAP_R, address_mode_to_gl(desc.address_mode_w) as i32);
            gl.sampler_parameteri(s, Gl::TEXTURE_MAG_FILTER, mag_filter_to_gl(desc.mag_filter) as i32);
            gl.sampler_parameteri(
                s,
                Gl::TEXTURE_MIN_FILTER,
                min_filter_to_gl(desc.min_filter, desc.mipmap_filter) as i32,
            );
            gl.sampler_parameterf(s, Gl::TEXTURE_MIN_LOD, desc.lod_min_clamp);
            gl.sampler_parameterf(s, Gl::TEXTURE_MAX_LOD, desc.lod_max_clamp);
            if let Some(cmp) = desc.compare {
                gl.sampler_parameteri(s, Gl::TEXTURE_COMPARE_MODE, Gl::COMPARE_REF_TO_TEXTURE as i32);
                gl.sampler_parameteri(s, Gl::TEXTURE_COMPARE_FUNC, compare_func_to_gl(cmp) as i32);
            }
        }
        GlSampler {
            inner: Rc::new(GlSamplerInner {
                id: self.ctx.alloc_resource_id(),
                ctx: Rc::clone(&self.ctx),
                raw,
            }),
        }
    }

    #[must_use]
    pub fn create_query_set(&self, _desc: &QuerySetDescriptor<Label<'_>>) -> GlQuerySet {
        GlQuerySet
    }

    #[must_use]
    pub fn create_external_texture(
        &self,
        _desc: &ExternalTextureDescriptor<Label<'_>>,
        _planes: &[&GlTextureView],
    ) -> GlExternalTexture {
        GlExternalTexture
    }
}
