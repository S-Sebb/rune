//! Unified `wasm32` runtime dispatch between Direct WebGPU (`Backends::BROWSER_WEBGPU`) and
//! Direct WebGL2 (`Backends::GL`), compiled strictly when `feature = "webgl"` is enabled.

use core::future::Future;
use core::num::NonZeroU32;
use core::num::NonZeroU64;
use core::ops::{Deref, DerefMut, Range, RangeBounds};
use core::slice::SliceIndex;
use std::sync::Arc;

use wasm_bindgen::JsValue;

use crate::bundle::PassContext;
use crate::types::{
    AdapterInfo, AllocatorReport, Backends, BindGroupLayoutEntry, BufferAddress, BufferAsyncError,
    BufferDescriptor, BufferSize, BufferTransition, BufferUsages, Color, ColorTargetState,
    CommandEncoderDescriptor, CompilationInfo, CopyExternalImageDestInfo, CreateSurfaceError,
    DepthStencilState, DeviceDescriptor, DeviceKey, DeviceLostReason, DisplayHdrInfo,
    DynamicOffset, Error, ErrorFilter, Extent3d, ExternalTextureDescriptor, Features, IndexFormat,
    InstanceDescriptor, InternalCounters, Label, Limits, MapMode, MapRangeError, MultisampleState,
    Operations, Origin3d, PipelineCacheDescriptor, PipelineCompilationOptions, PollError,
    PollStatus, PollType, PredefinedColorSpace, PresentationTimestamp, PrimitiveState,
    QuerySetDescriptor, RequestAdapterError, RequestAdapterOptions, RequestDeviceError,
    SamplerDescriptor, ShaderModuleDescriptor, SubmissionIndex, SurfaceCapabilities,
    SurfaceConfiguration, SurfaceTarget, TexelCopyBufferInfo, TexelCopyBufferLayout,
    TexelCopyTextureInfo, TextureAspect, TextureDescriptor, TextureDimension, TextureFormat,
    TextureFormatFeatures, TextureTransition, TextureUsages, TextureViewDescriptor,
    VertexBufferLayout, WgslLanguageFeatures,
};
use crate::webgl2::command::{
    GlColorAttachment, GlCommandBuffer, GlCommandEncoder, GlComputePass, GlDepthStencilAttachment,
    GlRenderPass,
};
use crate::webgl2::context::{GlAdapter, GlCompileFence, GlDevice, GlErrorScopeGuard, GlInstance};
use crate::webgl2::pipeline::{
    GlBindGroup, GlBindGroupLayout, GlBoundResource, GlComputePipeline, GlPipelineLayout,
    GlRenderPipeline, GlRenderPipelineSpec, GlShaderModule, GlStagedProgram,
};
use crate::webgl2::resources::{
    GlBuffer, GlBufferSlice, GlBufferView, GlBufferViewMut, GlExternalTexture, GlQuerySet,
    GlQueue, GlQueueWriteBufferView, GlSampler, GlTexture, GlTextureView,
};
use crate::webgl2::surface::{GlSurface, GlSurfaceTexture};

use super::bindings::GpuDevice;
use super::command::{
    WebGpuCommandBuffer, WebGpuCommandEncoder, WebGpuComputePass, WebGpuRenderPass,
};
use super::device::{
    ErrorScopeGuard as WebGpuErrorScopeGuard, UncapturedErrorHandler, WebGpuAdapter, WebGpuDevice,
    WebGpuInstance,
};
use super::external::CopyExternalImageSourceInfo;
use super::pipeline::{
    self as wg_pipe, PipelineCache, WebGpuBindGroup, WebGpuBindGroupLayout, WebGpuComputePipeline,
    WebGpuPipelineLayout, WebGpuRenderPipeline, WebGpuShaderModule,
};
use super::resources::{
    QueueWriteBufferView as WebGpuQueueWriteBufferView, WebGpuBuffer, WebGpuBufferSlice,
    WebGpuBufferView, WebGpuBufferViewMut, WebGpuExternalTexture, WebGpuQuerySet, WebGpuQueue,
    WebGpuSampler, WebGpuTexture, WebGpuTextureView,
};
use super::surface::{CurrentSurfaceTexture as WebGpuCurrentSurfaceTexture, WebGpuSurface, WebGpuSurfaceTexture};
use super::WriteOnly;

// ---- Instance / Adapter / Device ----

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Instance {
    WebGpu(WebGpuInstance),
    WebGl2(GlInstance),
}

impl Default for Instance {
    fn default() -> Self {
        Self::new(InstanceDescriptor::new_without_display_handle())
    }
}

impl Instance {
    #[must_use]
    pub fn new(desc: InstanceDescriptor) -> Self {
        if desc.backends == Backends::GL {
            Self::WebGl2(GlInstance::new(desc))
        } else {
            Self::WebGpu(WebGpuInstance::new(desc))
        }
    }

    #[must_use]
    pub const fn enabled_backend_features() -> Backends {
        Backends::BROWSER_WEBGPU.union(Backends::GL)
    }

    pub fn request_adapter(
        &self,
        options: &RequestAdapterOptions<&Surface<'_>>,
    ) -> impl Future<Output = Result<Adapter, RequestAdapterError>> + 'static {
        enum Fut {
            WebGpu(core::pin::Pin<Box<dyn Future<Output = Result<Adapter, RequestAdapterError>>>>),
            WebGl2(Result<Adapter, RequestAdapterError>),
        }
        let fut = match self {
            Self::WebGpu(inst) => {
                let compat = options.compatible_surface.and_then(|s| match s {
                    Surface::WebGpu(ws) => Some(ws),
                    Surface::WebGl2(_) => None,
                });
                let wg_opts = RequestAdapterOptions {
                    power_preference: options.power_preference,
                    force_fallback_adapter: options.force_fallback_adapter,
                    compatible_surface: compat,
                    apply_limit_buckets: options.apply_limit_buckets,
                };
                let f = inst.request_adapter(&wg_opts);
                Fut::WebGpu(Box::pin(async move { f.await.map(Adapter::WebGpu) }))
            }
            Self::WebGl2(inst) => {
                let compat = options.compatible_surface.and_then(|s| match s {
                    Surface::WebGl2(gs) => Some(gs),
                    Surface::WebGpu(_) => None,
                });
                let gl_opts = RequestAdapterOptions {
                    power_preference: options.power_preference,
                    force_fallback_adapter: options.force_fallback_adapter,
                    compatible_surface: compat,
                    apply_limit_buckets: options.apply_limit_buckets,
                };
                Fut::WebGl2(inst.request_adapter(&gl_opts).into_inner().map(Adapter::WebGl2))
            }
        };
        async move {
            match fut {
                Fut::WebGpu(f) => f.await,
                Fut::WebGl2(r) => r,
            }
        }
    }

    pub fn create_surface<'window>(
        &self,
        target: impl Into<SurfaceTarget<'window>>,
    ) -> Result<Surface<'window>, CreateSurfaceError> {
        match self {
            Self::WebGpu(i) => i.create_surface(target).map(Surface::WebGpu),
            Self::WebGl2(i) => i.create_surface(target.into()).map(Surface::WebGl2),
        }
    }

    #[must_use]
    pub fn wgsl_language_features(&self) -> WgslLanguageFeatures {
        match self {
            Self::WebGpu(i) => i.wgsl_language_features(),
            Self::WebGl2(i) => i.wgsl_language_features(),
        }
    }

    pub fn enumerate_adapters(&self, backends: Backends) -> core::future::Ready<Vec<Adapter>> {
        let _ = backends;
        core::future::ready(Vec::new())
    }

    #[must_use]
    pub fn poll_all(&self, force_wait: bool) -> bool {
        match self {
            Self::WebGpu(i) => i.poll_all(force_wait),
            Self::WebGl2(i) => i.poll_all(force_wait),
        }
    }
}

#[derive(Clone, Debug)]
pub enum Adapter {
    WebGpu(WebGpuAdapter),
    WebGl2(GlAdapter),
}

impl Adapter {
    #[must_use] pub fn features(&self) -> Features { match self { Self::WebGpu(a) => a.features(), Self::WebGl2(a) => a.features() } }
    #[must_use] pub fn limits(&self) -> Limits { match self { Self::WebGpu(a) => a.limits(), Self::WebGl2(a) => a.limits() } }
    #[must_use] pub fn get_info(&self) -> AdapterInfo { match self { Self::WebGpu(a) => a.get_info(), Self::WebGl2(a) => a.get_info() } }
    #[must_use] pub fn get_texture_format_features(&self, format: TextureFormat) -> TextureFormatFeatures {
        match self { Self::WebGpu(a) => a.get_texture_format_features(format), Self::WebGl2(a) => a.get_texture_format_features(format) }
    }
    #[must_use] pub fn get_presentation_timestamp(&self) -> PresentationTimestamp {
        match self { Self::WebGpu(a) => a.get_presentation_timestamp(), Self::WebGl2(a) => a.get_presentation_timestamp() }
    }
    #[must_use] pub fn is_surface_supported(&self, surface: &Surface<'_>) -> bool {
        match (self, surface) {
            (Self::WebGpu(a), Surface::WebGpu(s)) => a.is_surface_supported(s),
            (Self::WebGl2(a), Surface::WebGl2(s)) => a.is_surface_supported(s),
            _ => false,
        }
    }

    pub fn request_device(
        &self,
        desc: &DeviceDescriptor<Label<'_>>,
    ) -> impl Future<Output = Result<(Device, Queue), RequestDeviceError>> + 'static {
        enum Fut {
            WebGpu(core::pin::Pin<Box<dyn Future<Output = Result<(Device, Queue), RequestDeviceError>>>>),
            WebGl2(Result<(Device, Queue), RequestDeviceError>),
        }
        let fut = match self {
            Self::WebGpu(a) => {
                let f = a.request_device(desc);
                Fut::WebGpu(Box::pin(async move { f.await.map(|(d, q)| (Device::WebGpu(d), Queue::WebGpu(q))) }))
            }
            Self::WebGl2(a) => {
                Fut::WebGl2(a.request_device(desc).into_inner().map(|(d, q)| (Device::WebGl2(d), Queue::WebGl2(q))))
            }
        };
        async move {
            match fut {
                Fut::WebGpu(f) => f.await,
                Fut::WebGl2(r) => r,
            }
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum Device {
    WebGpu(WebGpuDevice),
    WebGl2(GlDevice),
}

pub enum ErrorScopeGuard {
    WebGpu(WebGpuErrorScopeGuard),
    WebGl2(GlErrorScopeGuard),
}

impl ErrorScopeGuard {
    pub fn pop(self) -> impl Future<Output = Option<Error>> + 'static {
        enum Fut {
            WebGpu(core::pin::Pin<Box<dyn Future<Output = Option<Error>>>>),
            WebGl2(Option<Error>),
        }
        let f = match self {
            Self::WebGpu(g) => Fut::WebGpu(Box::pin(g.pop())),
            Self::WebGl2(g) => Fut::WebGl2(g.pop().into_inner()),
        };
        async move {
            match f {
                Fut::WebGpu(fut) => fut.await,
                Fut::WebGl2(val) => val,
            }
        }
    }
}

impl Device {
    #[inline] #[must_use] pub fn identity(&self) -> NonZeroU64 { match self { Self::WebGpu(d) => d.identity(), Self::WebGl2(d) => d.identity() } }
    #[inline] #[must_use] pub fn key(&self) -> DeviceKey { match self { Self::WebGpu(d) => d.key(), Self::WebGl2(d) => d.key() } }
    #[inline] pub(crate) fn mipmap_cache(&self) -> &crate::mipmap::DeviceMipmapCache { match self { Self::WebGpu(d) => d.mipmap_cache(), Self::WebGl2(d) => d.mipmap_cache() } }
    #[inline] #[must_use] pub fn is_lost(&self) -> bool { match self { Self::WebGpu(d) => d.is_lost(), Self::WebGl2(d) => d.is_lost() } }
    #[inline] #[must_use] pub fn error_gen(&self) -> u64 { match self { Self::WebGpu(d) => d.error_gen(), Self::WebGl2(d) => d.error_gen() } }
    #[inline] #[must_use] pub fn as_webgpu(&self) -> Option<&GpuDevice> { match self { Self::WebGpu(d) => d.as_webgpu(), Self::WebGl2(_) => None } }
    #[must_use] pub fn features(&self) -> Features { match self { Self::WebGpu(d) => d.features(), Self::WebGl2(d) => d.features() } }
    #[must_use] pub fn limits(&self) -> Limits { match self { Self::WebGpu(d) => d.limits(), Self::WebGl2(d) => d.limits() } }
    #[must_use] pub fn adapter_info(&self) -> AdapterInfo { match self { Self::WebGpu(d) => d.adapter_info(), Self::WebGl2(d) => d.adapter_info() } }

    #[inline]
    pub(crate) fn error_hub(&self) -> std::sync::Arc<crate::error_hub::ErrorHub> {
        match self {
            Self::WebGpu(d) => d.error_hub(),
            Self::WebGl2(d) => std::sync::Arc::clone(&d.ctx.error_hub),
        }
    }

    /// WebGL2 `KHR_parallel_shader_compile` and staggered warm-up hooks used by
    /// `rune::platform::web::pipelines::warm_webgl2`.
    #[doc(hidden)] #[must_use] pub fn webgl2_parallel_compile_supported(&self) -> bool {
        match self { Self::WebGl2(d) => d.parallel_compile_supported(), Self::WebGpu(_) => false }
    }
    #[doc(hidden)] pub fn webgl2_set_defer_links(&self, defer: bool) {
        if let Self::WebGl2(d) = self { d.set_defer_links(defer); }
    }
    #[doc(hidden)] #[must_use] pub fn webgl2_pending_links(&self) -> usize {
        match self { Self::WebGl2(d) => d.pending_links(), Self::WebGpu(_) => 0 }
    }
    #[doc(hidden)] pub fn webgl2_cancel_pending_links(&self) {
        if let Self::WebGl2(d) = self { d.cancel_pending_links(); }
    }
    #[doc(hidden)] #[must_use] pub fn webgl2_poll_links(&self) -> (usize, Option<String>, bool) {
        match self { Self::WebGl2(d) => d.poll_links(), Self::WebGpu(_) => (0, None, false) }
    }
    #[doc(hidden)] pub fn webgl2_stage_program(
        &self,
        label: &str,
        vs_wgsl: &str,
        vs_entry: &str,
        fs_wgsl: &str,
        fs_entry: &str,
    ) -> Result<Option<GlStagedProgram>, String> {
        match self {
            Self::WebGl2(d) => d.stage_program(label, vs_wgsl, vs_entry, fs_wgsl, fs_entry),
            Self::WebGpu(_) => Ok(None),
        }
    }
    #[doc(hidden)] #[must_use] pub fn webgl2_stage_srgb_present(&self) -> Option<GlStagedProgram> {
        match self {
            Self::WebGl2(d) => d.stage_srgb_present(),
            Self::WebGpu(_) => None,
        }
    }
    #[doc(hidden)] #[must_use] pub fn webgl2_create_compile_fence(&self) -> Option<GlCompileFence> {
        match self {
            Self::WebGl2(d) => d.create_compile_fence(),
            Self::WebGpu(_) => None,
        }
    }

    pub fn on_uncaptured_error(&self, handler: Arc<dyn UncapturedErrorHandler>) {
        match self { Self::WebGpu(d) => d.on_uncaptured_error(handler), Self::WebGl2(d) => d.on_uncaptured_error(handler) }
    }
    pub fn set_device_lost_callback(&self, callback: impl FnOnce(DeviceLostReason, String) + 'static) {
        match self { Self::WebGpu(d) => d.set_device_lost_callback(callback), Self::WebGl2(d) => d.set_device_lost_callback(callback) }
    }
    pub fn push_error_scope(&self, filter: ErrorFilter) -> ErrorScopeGuard {
        match self {
            Self::WebGpu(d) => ErrorScopeGuard::WebGpu(d.push_error_scope(filter)),
            Self::WebGl2(d) => ErrorScopeGuard::WebGl2(d.push_error_scope(filter)),
        }
    }
    pub fn poll(&self, poll_type: PollType) -> Result<PollStatus, PollError> {
        match self { Self::WebGpu(d) => d.poll(poll_type), Self::WebGl2(d) => d.poll(poll_type) }
    }
    pub fn destroy(&self) {
        match self { Self::WebGpu(d) => d.destroy(), Self::WebGl2(d) => d.destroy() }
    }
    #[must_use] pub fn get_internal_counters(&self) -> InternalCounters { InternalCounters::default() }
    #[must_use] pub fn generate_allocator_report(&self) -> Option<AllocatorReport> { None }

    #[must_use] pub fn create_buffer(&self, desc: &BufferDescriptor<Label<'_>>) -> Buffer {
        match self { Self::WebGpu(d) => Buffer::WebGpu(d.create_buffer(desc)), Self::WebGl2(d) => Buffer::WebGl2(d.create_buffer(desc)) }
    }
    #[must_use] pub fn create_texture(&self, desc: &TextureDescriptor<Label<'_>, &[TextureFormat]>) -> Texture {
        match self { Self::WebGpu(d) => Texture::WebGpu(d.create_texture(desc)), Self::WebGl2(d) => Texture::WebGl2(d.create_texture(desc)) }
    }
    #[must_use] pub fn create_sampler(&self, desc: &SamplerDescriptor<Label<'_>>) -> Sampler {
        match self { Self::WebGpu(d) => Sampler::WebGpu(d.create_sampler(desc)), Self::WebGl2(d) => Sampler::WebGl2(d.create_sampler(desc)) }
    }
    #[must_use] pub fn create_query_set(&self, desc: &QuerySetDescriptor<Label<'_>>) -> QuerySet {
        match self { Self::WebGpu(d) => QuerySet::WebGpu(d.create_query_set(desc)), Self::WebGl2(d) => QuerySet::WebGl2(d.create_query_set(desc)) }
    }
    #[must_use] pub fn import_external_texture_js(&self, source: &JsValue, color_space: PredefinedColorSpace, label: Label<'_>) -> ExternalTexture {
        match self {
            Self::WebGpu(d) => ExternalTexture::WebGpu(d.import_external_texture_js(source, color_space, label)),
            Self::WebGl2(d) => ExternalTexture::WebGl2(d.import_external_texture_js(source, color_space, label)),
        }
    }
    #[must_use] pub fn create_external_texture(&self, desc: &ExternalTextureDescriptor<Label<'_>>, planes: &[&TextureView]) -> ExternalTexture {
        match self {
            Self::WebGpu(d) => {
                let ps: Vec<&WebGpuTextureView> = planes.iter().map(|p| p.as_webgpu()).collect();
                ExternalTexture::WebGpu(d.create_external_texture(desc, &ps))
            }
            Self::WebGl2(d) => {
                let ps: Vec<&GlTextureView> = planes.iter().map(|p| p.as_webgl2()).collect();
                ExternalTexture::WebGl2(d.create_external_texture(desc, &ps))
            }
        }
    }
    #[must_use] pub fn create_shader_module(&self, desc: ShaderModuleDescriptor<'_>) -> ShaderModule {
        match self { Self::WebGpu(d) => ShaderModule::WebGpu(d.create_shader_module(desc)), Self::WebGl2(d) => ShaderModule::WebGl2(d.create_shader_module(desc)) }
    }
    #[must_use] pub fn create_bind_group_layout(&self, desc: &BindGroupLayoutDescriptor<'_>) -> BindGroupLayout {
        match self {
            Self::WebGpu(d) => BindGroupLayout::WebGpu(d.create_bind_group_layout(&wg_pipe::BindGroupLayoutDescriptor { label: desc.label, entries: desc.entries })),
            Self::WebGl2(d) => BindGroupLayout::WebGl2(d.create_bind_group_layout(desc.entries)),
        }
    }
    #[must_use] pub fn create_bind_group(&self, desc: &BindGroupDescriptor<'_>) -> BindGroup {
        match self {
            Self::WebGpu(d) => {
                let entries: Vec<wg_pipe::BindGroupEntry<'_>> = desc.entries.iter().map(|e| wg_pipe::BindGroupEntry {
                    binding: e.binding,
                    resource: match &e.resource {
                        BindingResource::Buffer(b) => wg_pipe::BindingResource::Buffer(wg_pipe::BufferBinding {
                            buffer: b.buffer.as_webgpu(), offset: b.offset, size: b.size,
                        }),
                        BindingResource::Sampler(s) => wg_pipe::BindingResource::Sampler(s.as_webgpu()),
                        BindingResource::TextureView(v) => wg_pipe::BindingResource::TextureView(v.as_webgpu()),
                        BindingResource::ExternalTexture(t) => wg_pipe::BindingResource::ExternalTexture(t.as_webgpu()),
                    },
                }).collect();
                BindGroup::WebGpu(d.create_bind_group(&wg_pipe::BindGroupDescriptor {
                    label: desc.label, layout: desc.layout.as_webgpu(), entries: &entries,
                }))
            }
            Self::WebGl2(d) => {
                let entries: Vec<(u32, GlBoundResource)> = desc.entries.iter().map(|e| (e.binding, match &e.resource {
                    BindingResource::Buffer(b) => GlBoundResource::Buffer {
                        buffer: b.buffer.as_webgl2().clone(), offset: b.offset, size: b.size,
                    },
                    BindingResource::Sampler(s) => GlBoundResource::Sampler(s.as_webgl2().clone()),
                    BindingResource::TextureView(v) => GlBoundResource::TextureView(v.as_webgl2().clone()),
                    BindingResource::ExternalTexture(_) => GlBoundResource::ExternalTexture,
                })).collect();
                BindGroup::WebGl2(d.create_bind_group(desc.layout.as_webgl2(), entries))
            }
        }
    }
    #[must_use] pub fn create_pipeline_layout(&self, desc: &PipelineLayoutDescriptor<'_>) -> PipelineLayout {
        match self {
            Self::WebGpu(d) => {
                let bgls: Vec<Option<&WebGpuBindGroupLayout>> = desc.bind_group_layouts.iter().map(|o| o.map(BindGroupLayout::as_webgpu)).collect();
                PipelineLayout::WebGpu(d.create_pipeline_layout(&wg_pipe::PipelineLayoutDescriptor {
                    label: desc.label, bind_group_layouts: &bgls, immediate_size: desc.immediate_size,
                }))
            }
            Self::WebGl2(d) => {
                let bgls: Vec<Option<&GlBindGroupLayout>> = desc.bind_group_layouts.iter().map(|o| o.map(BindGroupLayout::as_webgl2)).collect();
                PipelineLayout::WebGl2(d.create_pipeline_layout(&bgls))
            }
        }
    }
    #[must_use] pub fn create_render_pipeline(&self, desc: &RenderPipelineDescriptor<'_>) -> RenderPipeline {
        match self {
            Self::WebGpu(d) => {
                let wg_desc = to_wg_render_pipeline_desc(desc);
                RenderPipeline::WebGpu(d.create_render_pipeline(&wg_desc))
            }
            Self::WebGl2(d) => {
                let spec = GlRenderPipelineSpec {
                    label: desc.label,
                    layout: desc.layout.map(PipelineLayout::as_webgl2),
                    vs_module: desc.vertex.module.as_webgl2(),
                    vs_entry: desc.vertex.entry_point,
                    vs_constants: desc.vertex.compilation_options.constants,
                    vertex_buffers: desc.vertex.buffers,
                    primitive: desc.primitive,
                    depth_stencil: desc.depth_stencil.clone(),
                    fs_module: desc.fragment.as_ref().map(|f| f.module.as_webgl2()),
                    fs_entry: desc.fragment.as_ref().and_then(|f| f.entry_point),
                    fs_constants: desc.fragment.as_ref().map_or(&[], |f| f.compilation_options.constants),
                    targets: desc.fragment.as_ref().map_or(&[], |f| f.targets),
                };
                RenderPipeline::WebGl2(d.create_render_pipeline_gl(&spec))
            }
        }
    }
    #[must_use] pub fn create_compute_pipeline(&self, desc: &ComputePipelineDescriptor<'_>) -> ComputePipeline {
        match self {
            Self::WebGpu(d) => ComputePipeline::WebGpu(d.create_compute_pipeline(&wg_pipe::ComputePipelineDescriptor {
                label: desc.label,
                layout: desc.layout.map(PipelineLayout::as_webgpu),
                module: desc.module.as_webgpu(),
                entry_point: desc.entry_point,
                compilation_options: desc.compilation_options.clone(),
                cache: desc.cache,
            })),
            Self::WebGl2(d) => ComputePipeline::WebGl2(d.create_compute_pipeline_gl()),
        }
    }
    #[allow(unsafe_code)]
    #[must_use] pub unsafe fn create_pipeline_cache(&self, _desc: &PipelineCacheDescriptor<'_>) -> PipelineCache { PipelineCache }
    #[must_use] pub fn create_command_encoder(&self, desc: &CommandEncoderDescriptor<Label<'_>>) -> CommandEncoder {
        match self {
            Self::WebGpu(d) => CommandEncoder::WebGpu(d.create_command_encoder(desc)),
            Self::WebGl2(d) => CommandEncoder::WebGl2(d.create_command_encoder(desc)),
        }
    }
}

fn to_wg_render_pipeline_desc<'a>(desc: &'a RenderPipelineDescriptor<'a>) -> wg_pipe::RenderPipelineDescriptor<'a> {
    wg_pipe::RenderPipelineDescriptor {
        label: desc.label,
        layout: desc.layout.map(PipelineLayout::as_webgpu),
        vertex: wg_pipe::VertexState {
            module: desc.vertex.module.as_webgpu(),
            entry_point: desc.vertex.entry_point,
            compilation_options: desc.vertex.compilation_options.clone(),
            buffers: desc.vertex.buffers,
        },
        primitive: desc.primitive,
        depth_stencil: desc.depth_stencil.clone(),
        multisample: desc.multisample,
        fragment: desc.fragment.as_ref().map(|f| wg_pipe::FragmentState {
            module: f.module.as_webgpu(),
            entry_point: f.entry_point,
            compilation_options: f.compilation_options.clone(),
            targets: f.targets,
        }),
        multiview_mask: desc.multiview_mask,
        cache: desc.cache,
    }
}

// ---- Surface ----

#[derive(Debug)]
pub enum CurrentSurfaceTexture {
    Success(SurfaceTexture),
    Suboptimal(SurfaceTexture),
    Timeout,
    Occluded,
    Outdated,
    Lost,
    Validation,
}

#[derive(Debug, PartialEq, Eq)]
pub enum SurfaceTextureInner {
    WebGpu(WebGpuSurfaceTexture),
    WebGl2(GlSurfaceTexture),
}

#[derive(Debug, PartialEq, Eq)]
pub struct SurfaceTexture {
    pub texture: Texture,
    pub suboptimal: bool,
    inner: SurfaceTextureInner,
}

impl SurfaceTexture {
    #[inline]
    pub fn present(self) {
        match self.inner {
            SurfaceTextureInner::WebGpu(t) => t.present(),
            SurfaceTextureInner::WebGl2(t) => t.present(),
        }
    }
}

#[derive(Debug)]
pub enum Surface<'window> {
    WebGpu(WebGpuSurface<'window>),
    WebGl2(GlSurface<'window>),
}

impl Surface<'_> {
    #[must_use] pub fn get_capabilities(&self, adapter: &Adapter) -> SurfaceCapabilities {
        match (self, adapter) {
            (Self::WebGpu(s), Adapter::WebGpu(a)) => s.get_capabilities(a),
            (Self::WebGl2(s), Adapter::WebGl2(a)) => s.get_capabilities(a),
            _ => SurfaceCapabilities::default(),
        }
    }
    #[must_use] pub fn get_default_config(&self, adapter: &Adapter, width: u32, height: u32) -> Option<SurfaceConfiguration> {
        match (self, adapter) {
            (Self::WebGpu(s), Adapter::WebGpu(a)) => s.get_default_config(a, width, height),
            (Self::WebGl2(s), Adapter::WebGl2(a)) => s.get_default_config(a, width, height),
            _ => None,
        }
    }
    pub fn configure(&self, device: &Device, config: &SurfaceConfiguration) {
        match (self, device) {
            (Self::WebGpu(s), Device::WebGpu(d)) => s.configure(d, config),
            (Self::WebGl2(s), Device::WebGl2(d)) => s.configure(d, config),
            _ => {}
        }
    }
    #[must_use] pub fn display_hdr_info(&self, adapter: &Adapter) -> DisplayHdrInfo {
        match (self, adapter) {
            (Self::WebGpu(s), Adapter::WebGpu(a)) => s.display_hdr_info(a),
            (Self::WebGl2(s), Adapter::WebGl2(a)) => s.display_hdr_info(a),
            _ => DisplayHdrInfo::default(),
        }
    }
    pub fn unconfigure(&self) {
        match self { Self::WebGpu(s) => s.unconfigure(), Self::WebGl2(s) => s.unconfigure() }
    }
    #[doc(hidden)] #[must_use] pub fn take_configure_error(&self) -> Option<String> {
        match self { Self::WebGpu(s) => s.take_configure_error(), Self::WebGl2(s) => s.take_configure_error() }
    }
    #[must_use] pub const fn take_present_uncommitted(&self) -> bool { false }
    #[must_use] pub fn get_current_texture(&self) -> CurrentSurfaceTexture {
        match self {
            Self::WebGpu(s) => match s.get_current_texture() {
                WebGpuCurrentSurfaceTexture::Success(st) => CurrentSurfaceTexture::Success(SurfaceTexture {
                    texture: Texture::WebGpu(st.texture.clone()), suboptimal: st.suboptimal, inner: SurfaceTextureInner::WebGpu(st),
                }),
                WebGpuCurrentSurfaceTexture::Suboptimal(st) => CurrentSurfaceTexture::Suboptimal(SurfaceTexture {
                    texture: Texture::WebGpu(st.texture.clone()), suboptimal: st.suboptimal, inner: SurfaceTextureInner::WebGpu(st),
                }),
                WebGpuCurrentSurfaceTexture::Timeout => CurrentSurfaceTexture::Timeout,
                WebGpuCurrentSurfaceTexture::Occluded => CurrentSurfaceTexture::Occluded,
                WebGpuCurrentSurfaceTexture::Outdated => CurrentSurfaceTexture::Outdated,
                WebGpuCurrentSurfaceTexture::Lost => CurrentSurfaceTexture::Lost,
                WebGpuCurrentSurfaceTexture::Validation => CurrentSurfaceTexture::Validation,
            },
            Self::WebGl2(s) => match s.get_current_texture() {
                Some(st) => CurrentSurfaceTexture::Success(SurfaceTexture {
                    texture: Texture::WebGl2(st.texture.clone()), suboptimal: st.suboptimal, inner: SurfaceTextureInner::WebGl2(st),
                }),
                None => CurrentSurfaceTexture::Lost,
            },
        }
    }
}

// ---- Resources ----

#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum Buffer {
    WebGpu(WebGpuBuffer),
    WebGl2(GlBuffer),
}

impl Buffer {
    #[inline] fn as_webgpu(&self) -> &WebGpuBuffer { match self { Self::WebGpu(b) => b, Self::WebGl2(_) => panic!("WebGL2 buffer used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlBuffer { match self { Self::WebGl2(b) => b, Self::WebGpu(_) => panic!("WebGPU buffer used on WebGL2 device") } }
    #[inline] #[must_use] pub fn size(&self) -> BufferAddress { match self { Self::WebGpu(b) => b.size(), Self::WebGl2(b) => b.size() } }
    #[inline] #[must_use] pub fn usage(&self) -> BufferUsages { match self { Self::WebGpu(b) => b.usage(), Self::WebGl2(b) => b.usage() } }
    #[inline] #[must_use] pub fn as_entire_buffer_binding(&self) -> BufferBinding<'_> { BufferBinding { buffer: self, offset: 0, size: None } }
    #[inline] #[must_use] pub fn as_entire_binding(&self) -> BindingResource<'_> { BindingResource::Buffer(self.as_entire_buffer_binding()) }
    #[must_use] pub fn slice<S: RangeBounds<BufferAddress>>(&self, bounds: S) -> BufferSlice<'_> {
        match self { Self::WebGpu(b) => BufferSlice::WebGpu(b.slice(bounds)), Self::WebGl2(b) => BufferSlice::WebGl2(b.slice(bounds)) }
    }
    pub fn map_async(&self, mode: MapMode, bounds: impl RangeBounds<BufferAddress>, callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static) {
        match self { Self::WebGpu(b) => b.map_async(mode, bounds, callback), Self::WebGl2(b) => b.map_async(mode, bounds, callback) }
    }
    pub fn get_mapped_range<S: RangeBounds<BufferAddress>>(&self, bounds: S) -> Result<BufferView, MapRangeError> { self.slice(bounds).get_mapped_range() }
    pub fn get_mapped_range_mut<S: RangeBounds<BufferAddress>>(&self, bounds: S) -> Result<BufferViewMut, MapRangeError> { self.slice(bounds).get_mapped_range_mut() }
    pub(crate) fn write_mapped_at_creation(&self, contents: &[u8]) -> Result<(), MapRangeError> {
        match self { Self::WebGpu(b) => b.write_mapped_at_creation(contents), Self::WebGl2(b) => b.write_mapped_at_creation(contents) }
    }
    pub fn unmap(&self) { match self { Self::WebGpu(b) => b.unmap(), Self::WebGl2(b) => b.unmap() } }
    pub fn destroy(&self) { match self { Self::WebGpu(b) => b.destroy(), Self::WebGl2(b) => b.destroy() } }
}

#[derive(Clone, Copy, Debug)]
pub enum BufferSlice<'a> {
    WebGpu(WebGpuBufferSlice<'a>),
    WebGl2(GlBufferSlice<'a>),
}

impl<'a> BufferSlice<'a> {
    #[inline] #[must_use] pub fn buffer(&self) -> Buffer { match self { Self::WebGpu(s) => Buffer::WebGpu(s.buffer().clone()), Self::WebGl2(s) => Buffer::WebGl2(s.buffer().clone()) } }
    #[inline] #[must_use] pub fn offset(&self) -> BufferAddress { match self { Self::WebGpu(s) => s.offset(), Self::WebGl2(s) => s.offset() } }
    #[inline] #[must_use] pub fn size(&self) -> BufferSize { match self { Self::WebGpu(s) => s.size(), Self::WebGl2(s) => s.size() } }
    #[inline] #[must_use] pub fn byte_len(&self) -> BufferAddress { match self { Self::WebGpu(s) => s.byte_len(), Self::WebGl2(s) => s.byte_len() } }
    pub fn map_async(&self, mode: MapMode, callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static) {
        match self { Self::WebGpu(s) => s.map_async(mode, callback), Self::WebGl2(s) => s.map_async(mode, callback) }
    }
    pub fn get_mapped_range(&self) -> Result<BufferView, MapRangeError> {
        match self { Self::WebGpu(s) => s.get_mapped_range().map(BufferView::WebGpu), Self::WebGl2(s) => s.get_mapped_range().map(BufferView::WebGl2) }
    }
    pub fn get_mapped_range_mut(&self) -> Result<BufferViewMut, MapRangeError> {
        match self { Self::WebGpu(s) => s.get_mapped_range_mut().map(BufferViewMut::WebGpu), Self::WebGl2(s) => s.get_mapped_range_mut().map(BufferViewMut::WebGl2) }
    }
}

#[derive(Debug)]
pub enum BufferView {
    WebGpu(WebGpuBufferView),
    WebGl2(GlBufferView),
}
impl Deref for BufferView {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { match self { Self::WebGpu(v) => v, Self::WebGl2(v) => v } }
}

#[derive(Debug)]
pub enum BufferViewMut {
    WebGpu(WebGpuBufferViewMut),
    WebGl2(GlBufferViewMut),
}
impl BufferViewMut {
    #[inline] pub fn slice<I: SliceIndex<[u8], Output = [u8]>>(&mut self, bounds: I) -> WriteOnly<'_, [u8]> {
        match self { Self::WebGpu(v) => v.slice(bounds), Self::WebGl2(v) => v.slice(bounds) }
    }
    #[inline] pub fn copy_from_slice(&mut self, src: &[u8]) {
        match self { Self::WebGpu(v) => v.copy_from_slice(src), Self::WebGl2(v) => v.copy_from_slice(src) }
    }
}
impl Deref for BufferViewMut {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { match self { Self::WebGpu(v) => v, Self::WebGl2(v) => v } }
}
impl DerefMut for BufferViewMut {
    #[inline] fn deref_mut(&mut self) -> &mut [u8] { match self { Self::WebGpu(v) => v, Self::WebGl2(v) => v } }
}

pub enum QueueWriteBufferView<'a> {
    WebGpu(WebGpuQueueWriteBufferView<'a>),
    WebGl2(GlQueueWriteBufferView<'a>),
}
impl Deref for QueueWriteBufferView<'_> {
    type Target = [u8];
    #[inline] fn deref(&self) -> &[u8] { match self { Self::WebGpu(v) => v, Self::WebGl2(v) => v } }
}
impl DerefMut for QueueWriteBufferView<'_> {
    #[inline] fn deref_mut(&mut self) -> &mut [u8] { match self { Self::WebGpu(v) => v, Self::WebGl2(v) => v } }
}

#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum Texture {
    WebGpu(WebGpuTexture),
    WebGl2(GlTexture),
}

impl Texture {
    #[must_use] pub fn create_view(&self, desc: &TextureViewDescriptor<Label<'_>>) -> TextureView {
        match self {
            Self::WebGpu(t) => TextureView { inner: TextureViewInner::WebGpu(t.create_view(desc)), texture: self.clone() },
            Self::WebGl2(t) => TextureView { inner: TextureViewInner::WebGl2(t.create_view(desc)), texture: self.clone() },
        }
    }
    pub fn destroy(&self) { match self { Self::WebGpu(t) => t.destroy(), Self::WebGl2(t) => t.destroy() } }
    #[inline] #[must_use] pub fn size(&self) -> Extent3d { match self { Self::WebGpu(t) => t.size(), Self::WebGl2(t) => t.size() } }
    #[inline] #[must_use] pub fn width(&self) -> u32 { match self { Self::WebGpu(t) => t.width(), Self::WebGl2(t) => t.width() } }
    #[inline] #[must_use] pub fn height(&self) -> u32 { match self { Self::WebGpu(t) => t.height(), Self::WebGl2(t) => t.height() } }
    #[inline] #[must_use] pub fn depth_or_array_layers(&self) -> u32 { match self { Self::WebGpu(t) => t.depth_or_array_layers(), Self::WebGl2(t) => t.depth_or_array_layers() } }
    #[inline] #[must_use] pub fn mip_level_count(&self) -> u32 { match self { Self::WebGpu(t) => t.mip_level_count(), Self::WebGl2(t) => t.mip_level_count() } }
    #[inline] #[must_use] pub fn sample_count(&self) -> u32 { match self { Self::WebGpu(t) => t.sample_count(), Self::WebGl2(t) => t.sample_count() } }
    #[inline] #[must_use] pub fn dimension(&self) -> TextureDimension { match self { Self::WebGpu(t) => t.dimension(), Self::WebGl2(t) => t.dimension() } }
    #[inline] #[must_use] pub fn format(&self) -> TextureFormat { match self { Self::WebGpu(t) => t.format(), Self::WebGl2(t) => t.format() } }
    #[inline] #[must_use] pub fn usage(&self) -> TextureUsages { match self { Self::WebGpu(t) => t.usage(), Self::WebGl2(t) => t.usage() } }
    #[must_use] pub fn as_image_copy(&self) -> TexelCopyTextureInfo<&Self> {
        TexelCopyTextureInfo { texture: self, mip_level: 0, origin: Origin3d::ZERO, aspect: TextureAspect::All }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
enum TextureViewInner {
    WebGpu(WebGpuTextureView),
    WebGl2(GlTextureView),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TextureView {
    inner: TextureViewInner,
    texture: Texture,
}

impl TextureView {
    #[inline] fn as_webgpu(&self) -> &WebGpuTextureView { match &self.inner { TextureViewInner::WebGpu(v) => v, TextureViewInner::WebGl2(_) => panic!("WebGL2 view used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlTextureView { match &self.inner { TextureViewInner::WebGl2(v) => v, TextureViewInner::WebGpu(_) => panic!("WebGPU view used on WebGL2 device") } }
    #[inline] pub(crate) fn format(&self) -> TextureFormat { match &self.inner { TextureViewInner::WebGpu(v) => v.format(), TextureViewInner::WebGl2(v) => v.format() } }
    #[inline] #[must_use] pub fn texture(&self) -> &Texture { &self.texture }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Sampler {
    WebGpu(WebGpuSampler),
    WebGl2(GlSampler),
}
impl Sampler {
    #[inline] fn as_webgpu(&self) -> &WebGpuSampler { match self { Self::WebGpu(s) => s, Self::WebGl2(_) => panic!("WebGL2 sampler used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlSampler { match self { Self::WebGl2(s) => s, Self::WebGpu(_) => panic!("WebGPU sampler used on WebGL2 device") } }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum QuerySet {
    WebGpu(WebGpuQuerySet),
    WebGl2(GlQuerySet),
}
impl QuerySet {
    #[inline] fn as_webgpu(&self) -> &WebGpuQuerySet { match self { Self::WebGpu(q) => q, Self::WebGl2(_) => panic!("WebGL2 queryset used on WebGPU device") } }
    pub fn destroy(&self) { match self { Self::WebGpu(q) => q.destroy(), Self::WebGl2(q) => q.destroy() } }
}

#[derive(Clone, Debug)]
pub enum ExternalTexture {
    WebGpu(WebGpuExternalTexture),
    WebGl2(GlExternalTexture),
}
impl ExternalTexture {
    #[inline] fn as_webgpu(&self) -> &WebGpuExternalTexture { match self { Self::WebGpu(t) => t, Self::WebGl2(_) => panic!("WebGL2 external texture used on WebGPU device") } }
    pub fn destroy(&self) { match self { Self::WebGpu(t) => t.destroy(), Self::WebGl2(t) => t.destroy() } }
}

#[derive(Clone, Debug)]
pub enum Queue {
    WebGpu(WebGpuQueue),
    WebGl2(GlQueue),
}

impl Queue {
    pub fn write_buffer(&self, buffer: &Buffer, offset: BufferAddress, data: &[u8]) {
        match (self, buffer) {
            (Self::WebGpu(q), Buffer::WebGpu(b)) => q.write_buffer(b, offset, data),
            (Self::WebGl2(q), Buffer::WebGl2(b)) => q.write_buffer(b, offset, data),
            _ => {}
        }
    }
    #[must_use] pub fn write_buffer_with(&self, buffer: &Buffer, offset: BufferAddress, size: BufferSize) -> Option<QueueWriteBufferView<'_>> {
        match (self, buffer) {
            (Self::WebGpu(q), Buffer::WebGpu(b)) => q.write_buffer_with(b, offset, size).map(QueueWriteBufferView::WebGpu),
            (Self::WebGl2(q), Buffer::WebGl2(b)) => q.write_buffer_with(b, offset, size).map(QueueWriteBufferView::WebGl2),
            _ => None,
        }
    }
    pub fn write_texture(&self, texture: TexelCopyTextureInfo<&Texture>, data: &[u8], data_layout: TexelCopyBufferLayout, size: Extent3d) {
        match (self, texture.texture) {
            (Self::WebGpu(q), Texture::WebGpu(t)) => q.write_texture(
                TexelCopyTextureInfo { texture: t, mip_level: texture.mip_level, origin: texture.origin, aspect: texture.aspect },
                data, data_layout, size,
            ),
            (Self::WebGl2(q), Texture::WebGl2(t)) => q.write_texture(
                TexelCopyTextureInfo { texture: t, mip_level: texture.mip_level, origin: texture.origin, aspect: texture.aspect },
                data, data_layout, size,
            ),
            _ => {}
        }
    }
    pub fn copy_external_image_to_texture(&self, source: &CopyExternalImageSourceInfo, destination: CopyExternalImageDestInfo<&Texture>, copy_size: Extent3d) {
        match (self, destination.texture) {
            (Self::WebGpu(q), Texture::WebGpu(t)) => q.copy_external_image_to_texture(
                source,
                CopyExternalImageDestInfo { texture: t, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect, color_space: destination.color_space, premultiplied_alpha: destination.premultiplied_alpha },
                copy_size,
            ),
            (Self::WebGl2(q), Texture::WebGl2(t)) => q.copy_external_image_to_texture(
                source,
                CopyExternalImageDestInfo { texture: t, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect, color_space: destination.color_space, premultiplied_alpha: destination.premultiplied_alpha },
                copy_size,
            ),
            _ => {}
        }
    }
    pub fn try_copy_external_image_to_texture(&self, source: &CopyExternalImageSourceInfo, destination: CopyExternalImageDestInfo<&Texture>, copy_size: Extent3d) -> Result<(), String> {
        match (self, destination.texture) {
            (Self::WebGpu(q), Texture::WebGpu(t)) => q.try_copy_external_image_to_texture(
                source,
                CopyExternalImageDestInfo { texture: t, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect, color_space: destination.color_space, premultiplied_alpha: destination.premultiplied_alpha },
                copy_size,
            ),
            (Self::WebGl2(q), Texture::WebGl2(t)) => q.try_copy_external_image_to_texture(
                source,
                CopyExternalImageDestInfo { texture: t, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect, color_space: destination.color_space, premultiplied_alpha: destination.premultiplied_alpha },
                copy_size,
            ),
            _ => Err("mismatched queue/texture backend".into()),
        }
    }
    pub fn submit<I: IntoIterator<Item = CommandBuffer>>(&self, command_buffers: I) -> SubmissionIndex {
        match self {
            Self::WebGpu(q) => q.submit(command_buffers.into_iter().filter_map(|c| match c { CommandBuffer::WebGpu(w) => Some(w), CommandBuffer::WebGl2(_) => None })),
            Self::WebGl2(q) => q.submit(command_buffers.into_iter().filter_map(|c| match c { CommandBuffer::WebGl2(g) => Some(g), CommandBuffer::WebGpu(_) => None })),
        }
    }
    #[inline] #[must_use] pub fn get_timestamp_period(&self) -> f32 { 1.0 }
    #[inline] pub fn present(&self, frame: SurfaceTexture) { frame.present(); }
    pub fn on_submitted_work_done(&self, callback: impl FnOnce() + 'static) {
        match self { Self::WebGpu(q) => q.on_submitted_work_done(callback), Self::WebGl2(q) => q.on_submitted_work_done(callback) }
    }
}

// ---- Pipeline ----

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ShaderModule {
    WebGpu(WebGpuShaderModule),
    WebGl2(GlShaderModule),
}
impl ShaderModule {
    #[inline] fn as_webgpu(&self) -> &WebGpuShaderModule { match self { Self::WebGpu(m) => m, Self::WebGl2(_) => panic!("WebGL2 shader used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlShaderModule { match self { Self::WebGl2(m) => m, Self::WebGpu(_) => panic!("WebGPU shader used on WebGL2 device") } }
    pub fn get_compilation_info(&self) -> impl Future<Output = CompilationInfo> + 'static {
        enum Fut {
            WebGpu(core::pin::Pin<Box<dyn Future<Output = CompilationInfo>>>),
            WebGl2(CompilationInfo),
        }
        let f = match self {
            Self::WebGpu(m) => Fut::WebGpu(Box::pin(m.get_compilation_info())),
            Self::WebGl2(m) => Fut::WebGl2(m.get_compilation_info().into_inner()),
        };
        async move { match f { Fut::WebGpu(fut) => fut.await, Fut::WebGl2(info) => info } }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum BindGroupLayout {
    WebGpu(WebGpuBindGroupLayout),
    WebGl2(GlBindGroupLayout),
}
impl BindGroupLayout {
    #[inline] fn as_webgpu(&self) -> &WebGpuBindGroupLayout { match self { Self::WebGpu(l) => l, Self::WebGl2(_) => panic!("WebGL2 BGL used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlBindGroupLayout { match self { Self::WebGl2(l) => l, Self::WebGpu(_) => panic!("WebGPU BGL used on WebGL2 device") } }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum BindGroup {
    WebGpu(WebGpuBindGroup),
    WebGl2(GlBindGroup),
}
impl BindGroup {
    #[inline] fn as_webgpu(&self) -> &WebGpuBindGroup { match self { Self::WebGpu(b) => b, Self::WebGl2(_) => panic!("WebGL2 BG used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlBindGroup { match self { Self::WebGl2(b) => b, Self::WebGpu(_) => panic!("WebGPU BG used on WebGL2 device") } }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PipelineLayout {
    WebGpu(WebGpuPipelineLayout),
    WebGl2(GlPipelineLayout),
}
impl PipelineLayout {
    #[inline] fn as_webgpu(&self) -> &WebGpuPipelineLayout { match self { Self::WebGpu(l) => l, Self::WebGl2(_) => panic!("WebGL2 PL used on WebGPU device") } }
    #[inline] fn as_webgl2(&self) -> &GlPipelineLayout { match self { Self::WebGl2(l) => l, Self::WebGpu(_) => panic!("WebGPU PL used on WebGL2 device") } }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RenderPipeline {
    WebGpu(WebGpuRenderPipeline),
    WebGl2(GlRenderPipeline),
}
impl RenderPipeline {
    #[must_use] pub fn get_bind_group_layout(&self, index: u32) -> BindGroupLayout {
        match self {
            Self::WebGpu(p) => BindGroupLayout::WebGpu(p.get_bind_group_layout(index)),
            Self::WebGl2(p) => BindGroupLayout::WebGl2(p.get_bind_group_layout(index)),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ComputePipeline {
    WebGpu(WebGpuComputePipeline),
    WebGl2(GlComputePipeline),
}
impl ComputePipeline {
    #[must_use] pub fn get_bind_group_layout(&self, index: u32) -> BindGroupLayout {
        match self {
            Self::WebGpu(p) => BindGroupLayout::WebGpu(p.get_bind_group_layout(index)),
            Self::WebGl2(p) => BindGroupLayout::WebGl2(p.get_bind_group_layout(index)),
        }
    }
}

#[derive(Clone, Debug)]
pub struct BindGroupLayoutDescriptor<'a> {
    pub label: Label<'a>,
    pub entries: &'a [BindGroupLayoutEntry],
}

#[derive(Clone, Debug)]
pub struct BufferBinding<'a> {
    pub buffer: &'a Buffer,
    pub offset: BufferAddress,
    pub size: Option<BufferSize>,
}

#[derive(Clone, Debug)]
pub enum BindingResource<'a> {
    Buffer(BufferBinding<'a>),
    Sampler(&'a Sampler),
    TextureView(&'a TextureView),
    ExternalTexture(&'a ExternalTexture),
}

#[derive(Clone, Debug)]
pub struct BindGroupEntry<'a> {
    pub binding: u32,
    pub resource: BindingResource<'a>,
}

#[derive(Clone, Debug)]
pub struct BindGroupDescriptor<'a> {
    pub label: Label<'a>,
    pub layout: &'a BindGroupLayout,
    pub entries: &'a [BindGroupEntry<'a>],
}

#[derive(Clone, Debug, Default)]
pub struct PipelineLayoutDescriptor<'a> {
    pub label: Label<'a>,
    pub bind_group_layouts: &'a [Option<&'a BindGroupLayout>],
    pub immediate_size: u32,
}

#[derive(Clone, Debug)]
pub struct VertexState<'a> {
    pub module: &'a ShaderModule,
    pub entry_point: Option<&'a str>,
    pub compilation_options: PipelineCompilationOptions<'a>,
    pub buffers: &'a [Option<VertexBufferLayout<'a>>],
}

#[derive(Clone, Debug)]
pub struct FragmentState<'a> {
    pub module: &'a ShaderModule,
    pub entry_point: Option<&'a str>,
    pub compilation_options: PipelineCompilationOptions<'a>,
    pub targets: &'a [Option<ColorTargetState>],
}

#[derive(Clone, Debug)]
pub struct RenderPipelineDescriptor<'a> {
    pub label: Label<'a>,
    pub layout: Option<&'a PipelineLayout>,
    pub vertex: VertexState<'a>,
    pub primitive: PrimitiveState,
    pub depth_stencil: Option<DepthStencilState>,
    pub multisample: MultisampleState,
    pub fragment: Option<FragmentState<'a>>,
    pub multiview_mask: Option<NonZeroU32>,
    pub cache: Option<&'a PipelineCache>,
}

#[derive(Clone, Debug)]
pub struct ComputePipelineDescriptor<'a> {
    pub label: Label<'a>,
    pub layout: Option<&'a PipelineLayout>,
    pub module: &'a ShaderModule,
    pub entry_point: Option<&'a str>,
    pub compilation_options: PipelineCompilationOptions<'a>,
    pub cache: Option<&'a PipelineCache>,
}

// ---- Command Encoder / Passes ----

#[derive(Clone, Debug)]
pub struct RenderPassColorAttachment<'tex> {
    pub view: &'tex TextureView,
    pub depth_slice: Option<u32>,
    pub resolve_target: Option<&'tex TextureView>,
    pub ops: Operations<Color>,
}

#[derive(Clone, Debug)]
pub struct RenderPassDepthStencilAttachment<'tex> {
    pub view: &'tex TextureView,
    pub depth_ops: Option<Operations<f32>>,
    pub stencil_ops: Option<Operations<u32>>,
}

#[derive(Clone, Debug)]
pub struct RenderPassTimestampWrites<'a> {
    pub query_set: &'a QuerySet,
    pub beginning_of_pass_write_index: Option<u32>,
    pub end_of_pass_write_index: Option<u32>,
}

#[derive(Clone, Debug, Default)]
pub struct RenderPassDescriptor<'a> {
    pub label: Label<'a>,
    pub color_attachments: &'a [Option<RenderPassColorAttachment<'a>>],
    pub depth_stencil_attachment: Option<RenderPassDepthStencilAttachment<'a>>,
    pub timestamp_writes: Option<RenderPassTimestampWrites<'a>>,
    pub occlusion_query_set: Option<&'a QuerySet>,
    pub multiview_mask: Option<NonZeroU32>,
}

#[derive(Clone, Debug)]
pub struct ComputePassTimestampWrites<'a> {
    pub query_set: &'a QuerySet,
    pub beginning_of_pass_write_index: Option<u32>,
    pub end_of_pass_write_index: Option<u32>,
}

#[derive(Clone, Debug, Default)]
pub struct ComputePassDescriptor<'a> {
    pub label: Label<'a>,
    pub timestamp_writes: Option<ComputePassTimestampWrites<'a>>,
}

#[derive(Debug)]
pub enum CommandBuffer {
    WebGpu(WebGpuCommandBuffer),
    WebGl2(GlCommandBuffer),
}

#[derive(Debug, PartialEq, Eq, Hash)]
pub enum CommandEncoder {
    WebGpu(WebGpuCommandEncoder),
    WebGl2(GlCommandEncoder),
}

impl CommandEncoder {
    pub fn defer_destroy_buffer(&self, buffer: Buffer) {
        match (self, buffer) {
            (Self::WebGpu(e), Buffer::WebGpu(b)) => e.defer_destroy_buffer(b),
            (Self::WebGl2(e), Buffer::WebGl2(b)) => e.defer_destroy_buffer(b),
            _ => {}
        }
    }

    #[must_use]
    pub fn begin_render_pass<'a>(&'a mut self, desc: &RenderPassDescriptor<'_>) -> RenderPass<'a> {
        match self {
            Self::WebGpu(e) => {
                let colors: Vec<Option<super::command::RenderPassColorAttachment<'_>>> = desc
                    .color_attachments
                    .iter()
                    .map(|opt| {
                        opt.as_ref().map(|a| super::command::RenderPassColorAttachment {
                            view: a.view.as_webgpu(),
                            depth_slice: a.depth_slice,
                            resolve_target: a.resolve_target.map(TextureView::as_webgpu),
                            ops: a.ops,
                        })
                    })
                    .collect();
                let ds = desc.depth_stencil_attachment.as_ref().map(|d| {
                    super::command::RenderPassDepthStencilAttachment {
                        view: d.view.as_webgpu(),
                        depth_ops: d.depth_ops,
                        stencil_ops: d.stencil_ops,
                    }
                });
                let ts = desc.timestamp_writes.as_ref().map(|t| {
                    super::command::RenderPassTimestampWrites {
                        query_set: t.query_set.as_webgpu(),
                        beginning_of_pass_write_index: t.beginning_of_pass_write_index,
                        end_of_pass_write_index: t.end_of_pass_write_index,
                    }
                });
                RenderPass::WebGpu(e.begin_render_pass(&super::command::RenderPassDescriptor {
                    label: desc.label,
                    color_attachments: &colors,
                    depth_stencil_attachment: ds,
                    timestamp_writes: ts,
                    occlusion_query_set: desc.occlusion_query_set.map(QuerySet::as_webgpu),
                    multiview_mask: desc.multiview_mask,
                }))
            }
            Self::WebGl2(e) => {
                let context = PassContext::from_attachments(
                    desc.color_attachments.len(),
                    desc.color_attachments.iter().map(|a| a.as_ref().map(|c| (c.view.format(), c.view.texture().sample_count()))),
                    desc.depth_stencil_attachment.as_ref().map(|d| (d.view.format(), d.view.texture().sample_count(), d.depth_ops.is_some(), d.stencil_ops.is_some())),
                    desc.multiview_mask,
                );
                let colors = desc
                    .color_attachments
                    .iter()
                    .map(|opt| {
                        opt.as_ref().map(|a| GlColorAttachment {
                            view: a.view.as_webgl2().clone(),
                            ops: a.ops,
                        })
                    })
                    .collect();
                let ds = desc.depth_stencil_attachment.as_ref().map(|d| GlDepthStencilAttachment {
                    view: d.view.as_webgl2().clone(),
                    depth_ops: d.depth_ops,
                    stencil_ops: d.stencil_ops,
                });
                RenderPass::WebGl2(e.begin_render_pass_gl(colors, ds, context))
            }
        }
    }

    #[must_use]
    pub fn begin_compute_pass<'a>(&'a mut self, desc: &ComputePassDescriptor<'_>) -> ComputePass<'a> {
        match self {
            Self::WebGpu(e) => {
                let ts = desc.timestamp_writes.as_ref().map(|t| {
                    super::command::ComputePassTimestampWrites {
                        query_set: t.query_set.as_webgpu(),
                        beginning_of_pass_write_index: t.beginning_of_pass_write_index,
                        end_of_pass_write_index: t.end_of_pass_write_index,
                    }
                });
                ComputePass::WebGpu(e.begin_compute_pass(&super::command::ComputePassDescriptor {
                    label: desc.label,
                    timestamp_writes: ts,
                }))
            }
            Self::WebGl2(e) => ComputePass::WebGl2(e.begin_compute_pass_gl()),
        }
    }

    pub fn copy_buffer_to_buffer(&mut self, source: &Buffer, source_offset: BufferAddress, destination: &Buffer, destination_offset: BufferAddress, copy_size: impl Into<Option<BufferAddress>>) {
        match (self, source, destination) {
            (Self::WebGpu(e), Buffer::WebGpu(s), Buffer::WebGpu(d)) => e.copy_buffer_to_buffer(s, source_offset, d, destination_offset, copy_size),
            (Self::WebGl2(e), Buffer::WebGl2(s), Buffer::WebGl2(d)) => e.copy_buffer_to_buffer(s, source_offset, d, destination_offset, copy_size.into()),
            _ => {}
        }
    }
    pub fn copy_buffer_to_texture(&mut self, source: TexelCopyBufferInfo<&Buffer>, destination: TexelCopyTextureInfo<&Texture>, copy_size: Extent3d) {
        match (self, source.buffer, destination.texture) {
            (Self::WebGpu(e), Buffer::WebGpu(s), Texture::WebGpu(d)) => e.copy_buffer_to_texture(
                TexelCopyBufferInfo { buffer: s, layout: source.layout },
                TexelCopyTextureInfo { texture: d, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect },
                copy_size,
            ),
            (Self::WebGl2(e), Buffer::WebGl2(s), Texture::WebGl2(d)) => e.copy_buffer_to_texture(
                s, source.layout, d, destination.mip_level, destination.origin, copy_size,
            ),
            _ => {}
        }
    }
    pub fn copy_texture_to_buffer(&mut self, source: TexelCopyTextureInfo<&Texture>, destination: TexelCopyBufferInfo<&Buffer>, copy_size: Extent3d) {
        match (self, source.texture, destination.buffer) {
            (Self::WebGpu(e), Texture::WebGpu(s), Buffer::WebGpu(d)) => e.copy_texture_to_buffer(
                TexelCopyTextureInfo { texture: s, mip_level: source.mip_level, origin: source.origin, aspect: source.aspect },
                TexelCopyBufferInfo { buffer: d, layout: destination.layout },
                copy_size,
            ),
            (Self::WebGl2(e), Texture::WebGl2(s), Buffer::WebGl2(d)) => e.copy_texture_to_buffer(
                s, source.mip_level, source.origin, d, destination.layout, copy_size,
            ),
            _ => {}
        }
    }
    pub fn copy_texture_to_texture(&mut self, source: TexelCopyTextureInfo<&Texture>, destination: TexelCopyTextureInfo<&Texture>, copy_size: Extent3d) {
        match (self, source.texture, destination.texture) {
            (Self::WebGpu(e), Texture::WebGpu(s), Texture::WebGpu(d)) => e.copy_texture_to_texture(
                TexelCopyTextureInfo { texture: s, mip_level: source.mip_level, origin: source.origin, aspect: source.aspect },
                TexelCopyTextureInfo { texture: d, mip_level: destination.mip_level, origin: destination.origin, aspect: destination.aspect },
                copy_size,
            ),
            (Self::WebGl2(e), Texture::WebGl2(s), Texture::WebGl2(d)) => e.copy_texture_to_texture(
                s, source.mip_level, source.origin, d, destination.mip_level, destination.origin, copy_size,
            ),
            _ => {}
        }
    }
    pub fn clear_buffer(&mut self, buffer: &Buffer, offset: BufferAddress, size: Option<BufferAddress>) {
        match (self, buffer) {
            (Self::WebGpu(e), Buffer::WebGpu(b)) => e.clear_buffer(b, offset, size),
            (Self::WebGl2(e), Buffer::WebGl2(b)) => e.clear_buffer(b, offset, size),
            _ => {}
        }
    }
    pub fn transition_resources<'a>(
        &mut self,
        _buffer_transitions: impl Iterator<Item = BufferTransition<&'a Buffer>>,
        _texture_transitions: impl Iterator<Item = TextureTransition<&'a Texture>>,
    ) {}
    pub fn resolve_query_set(&mut self, query_set: &QuerySet, query_range: Range<u32>, destination: &Buffer, destination_offset: BufferAddress) {
        if let (Self::WebGpu(e), QuerySet::WebGpu(q), Buffer::WebGpu(d)) = (self, query_set, destination) {
            e.resolve_query_set(q, query_range, d, destination_offset);
        }
    }
    pub fn push_debug_group(&mut self, label: &str) { if let Self::WebGpu(e) = self { e.push_debug_group(label); } }
    pub fn pop_debug_group(&mut self) { if let Self::WebGpu(e) = self { e.pop_debug_group(); } }
    pub fn insert_debug_marker(&mut self, label: &str) { if let Self::WebGpu(e) = self { e.insert_debug_marker(label); } }
    pub fn map_buffer_on_submit(&self, buffer: &Buffer, mode: MapMode, bounds: impl RangeBounds<BufferAddress>, callback: impl FnOnce(Result<(), BufferAsyncError>) + 'static) {
        match (self, buffer) {
            (Self::WebGpu(e), Buffer::WebGpu(b)) => e.map_buffer_on_submit(b, mode, bounds, callback),
            (Self::WebGl2(e), Buffer::WebGl2(b)) => e.map_buffer_on_submit(b, mode, bounds, callback),
            _ => {}
        }
    }
    pub fn on_submitted_work_done(&self, callback: impl FnOnce() + 'static) {
        match self { Self::WebGpu(e) => e.on_submitted_work_done(callback), Self::WebGl2(e) => e.on_submitted_work_done(callback) }
    }
    #[must_use] pub fn finish(self) -> CommandBuffer {
        match self { Self::WebGpu(e) => CommandBuffer::WebGpu(e.finish()), Self::WebGl2(e) => CommandBuffer::WebGl2(e.finish()) }
    }
}

#[derive(Debug)]
pub enum RenderPass<'a> {
    WebGpu(WebGpuRenderPass<'a>),
    WebGl2(GlRenderPass<'a>),
}

impl RenderPass<'_> {
    pub(crate) fn bundle_target(&self) -> Option<(DeviceKey, PassContext)> {
        match self { Self::WebGpu(p) => p.bundle_target(), Self::WebGl2(p) => p.bundle_target() }
    }
    pub(crate) fn reset_bundle_state(&mut self) {
        match self { Self::WebGpu(p) => p.reset_bundle_state(), Self::WebGl2(p) => p.reset_bundle_state() }
    }
    pub(crate) fn report_bundle_error(&self, msg: String) {
        match self { Self::WebGpu(p) => p.report_bundle_error(msg), Self::WebGl2(p) => p.report_bundle_error(msg) }
    }
    #[must_use] pub fn forget_lifetime(self) -> RenderPass<'static> {
        match self { Self::WebGpu(p) => RenderPass::WebGpu(p.forget_lifetime()), Self::WebGl2(p) => RenderPass::WebGl2(p.forget_lifetime()) }
    }
    pub fn set_pipeline(&mut self, pipeline: &RenderPipeline) {
        match (self, pipeline) {
            (Self::WebGpu(p), RenderPipeline::WebGpu(rp)) => p.set_pipeline(rp),
            (Self::WebGl2(p), RenderPipeline::WebGl2(rp)) => p.set_pipeline(rp),
            _ => {}
        }
    }
    pub fn set_bind_group<'b>(&mut self, index: u32, bind_group: impl Into<Option<&'b BindGroup>>, offsets: &[DynamicOffset]) {
        let bg = bind_group.into();
        match self {
            Self::WebGpu(p) => p.set_bind_group(index, bg.map(BindGroup::as_webgpu), offsets),
            Self::WebGl2(p) => p.set_bind_group(index, bg.map(BindGroup::as_webgl2), offsets),
        }
    }
    pub fn set_vertex_buffer(&mut self, slot: u32, buffer_slice: BufferSlice<'_>) {
        match (self, buffer_slice) {
            (Self::WebGpu(p), BufferSlice::WebGpu(s)) => p.set_vertex_buffer(slot, s),
            (Self::WebGl2(p), BufferSlice::WebGl2(s)) => p.set_vertex_buffer(slot, s),
            _ => {}
        }
    }
    pub fn set_index_buffer(&mut self, buffer_slice: BufferSlice<'_>, index_format: IndexFormat) {
        match (self, buffer_slice) {
            (Self::WebGpu(p), BufferSlice::WebGpu(s)) => p.set_index_buffer(s, index_format),
            (Self::WebGl2(p), BufferSlice::WebGl2(s)) => p.set_index_buffer(s, index_format),
            _ => {}
        }
    }
    pub fn draw(&mut self, vertices: Range<u32>, instances: Range<u32>) {
        match self { Self::WebGpu(p) => p.draw(vertices, instances), Self::WebGl2(p) => p.draw(vertices, instances) }
    }
    pub fn draw_indexed(&mut self, indices: Range<u32>, base_vertex: i32, instances: Range<u32>) {
        match self { Self::WebGpu(p) => p.draw_indexed(indices, base_vertex, instances), Self::WebGl2(p) => p.draw_indexed(indices, base_vertex, instances) }
    }
    pub fn draw_indirect(&mut self, indirect_buffer: &Buffer, indirect_offset: BufferAddress) {
        if let (Self::WebGpu(p), Buffer::WebGpu(b)) = (self, indirect_buffer) { p.draw_indirect(b, indirect_offset); }
    }
    pub fn draw_indexed_indirect(&mut self, indirect_buffer: &Buffer, indirect_offset: BufferAddress) {
        if let (Self::WebGpu(p), Buffer::WebGpu(b)) = (self, indirect_buffer) { p.draw_indexed_indirect(b, indirect_offset); }
    }
    pub fn set_immediates(&mut self, _offset: u32, _data: &[u8]) {}
    pub fn set_viewport(&mut self, x: f32, y: f32, w: f32, h: f32, min_depth: f32, max_depth: f32) {
        match self { Self::WebGpu(p) => p.set_viewport(x, y, w, h, min_depth, max_depth), Self::WebGl2(p) => p.set_viewport(x, y, w, h, min_depth, max_depth) }
    }
    pub fn set_scissor_rect(&mut self, x: u32, y: u32, w: u32, h: u32) {
        match self { Self::WebGpu(p) => p.set_scissor_rect(x, y, w, h), Self::WebGl2(p) => p.set_scissor_rect(x, y, w, h) }
    }
    pub fn set_blend_constant(&mut self, color: Color) {
        match self { Self::WebGpu(p) => p.set_blend_constant(color), Self::WebGl2(p) => p.set_blend_constant(color) }
    }
    pub fn set_stencil_reference(&mut self, reference: u32) {
        match self { Self::WebGpu(p) => p.set_stencil_reference(reference), Self::WebGl2(p) => p.set_stencil_reference(reference) }
    }
    pub fn begin_occlusion_query(&mut self, query_index: u32) { if let Self::WebGpu(p) = self { p.begin_occlusion_query(query_index); } }
    pub fn end_occlusion_query(&mut self) { if let Self::WebGpu(p) = self { p.end_occlusion_query(); } }
    pub fn push_debug_group(&mut self, label: &str) { if let Self::WebGpu(p) = self { p.push_debug_group(label); } }
    pub fn pop_debug_group(&mut self) { if let Self::WebGpu(p) = self { p.pop_debug_group(); } }
    pub fn insert_debug_marker(&mut self, label: &str) { if let Self::WebGpu(p) = self { p.insert_debug_marker(label); } }
}

#[derive(Debug)]
pub enum ComputePass<'a> {
    WebGpu(WebGpuComputePass<'a>),
    WebGl2(GlComputePass<'a>),
}

impl ComputePass<'_> {
    #[must_use] pub fn forget_lifetime(self) -> ComputePass<'static> {
        match self { Self::WebGpu(p) => ComputePass::WebGpu(p.forget_lifetime()), Self::WebGl2(p) => ComputePass::WebGl2(p.forget_lifetime()) }
    }
    pub fn set_pipeline(&mut self, pipeline: &ComputePipeline) {
        match (self, pipeline) {
            (Self::WebGpu(p), ComputePipeline::WebGpu(cp)) => p.set_pipeline(cp),
            (Self::WebGl2(p), ComputePipeline::WebGl2(cp)) => p.set_pipeline(cp),
            _ => {}
        }
    }
    pub fn set_bind_group<'b>(&mut self, index: u32, bind_group: impl Into<Option<&'b BindGroup>>, offsets: &[DynamicOffset]) {
        let bg = bind_group.into();
        match self {
            Self::WebGpu(p) => p.set_bind_group(index, bg.map(BindGroup::as_webgpu), offsets),
            Self::WebGl2(p) => p.set_bind_group(index, bg.map(BindGroup::as_webgl2), offsets),
        }
    }
    pub fn set_immediates(&mut self, _offset: u32, _data: &[u8]) {}
    pub fn dispatch_workgroups(&mut self, x: u32, y: u32, z: u32) {
        match self { Self::WebGpu(p) => p.dispatch_workgroups(x, y, z), Self::WebGl2(p) => p.dispatch_workgroups(x, y, z) }
    }
    pub fn dispatch_workgroups_indirect(&mut self, indirect_buffer: &Buffer, indirect_offset: BufferAddress) {
        if let (Self::WebGpu(p), Buffer::WebGpu(b)) = (self, indirect_buffer) { p.dispatch_workgroups_indirect(b, indirect_offset); }
    }
    pub fn push_debug_group(&mut self, label: &str) { if let Self::WebGpu(p) = self { p.push_debug_group(label); } }
    pub fn pop_debug_group(&mut self) { if let Self::WebGpu(p) = self { p.pop_debug_group(); } }
    pub fn insert_debug_marker(&mut self, label: &str) { if let Self::WebGpu(p) = self { p.insert_debug_marker(label); } }
}
