//! WebGL2 canvas surface, FBO-backed swapchain (`Rgba8Unorm` and `Rgba8UnormSrgb`), and
//! Y-flipping presentation (`blitFramebuffer` for linear/srgb_blend, `srgb_present` for sRGB).

use core::cell::{Cell, RefCell};
use core::fmt;
use core::marker::PhantomData;
use std::rc::Rc;

use wasm_bindgen::{JsCast, JsValue};
use web_sys::{WebGl2RenderingContext as Gl, WebGlFramebuffer, WebGlTexture};

use crate::types::{
    CompositeAlphaMode, CreateSurfaceError, DisplayHdrInfo, Extent3d, PresentMode,
    SurfaceCapabilities, SurfaceColorSpace, SurfaceColorSpaces, SurfaceConfiguration,
    SurfaceFormatCapabilities, SurfaceTarget, TextureDimension, TextureFormat, TextureUsages,
};
use crate::webgpu::bindings::js_error_message;
use crate::webgpu::canvas_dimension_updates;

use super::context::{GlAdapter, GlContext, GlDevice};
use super::resources::GlTexture;

enum GlCanvas {
    Html(web_sys::HtmlCanvasElement),
    Offscreen(web_sys::OffscreenCanvas),
}

impl GlCanvas {
    fn set_size(&self, width: u32, height: u32) -> bool {
        match self {
            Self::Html(c) => {
                let (uw, uh) = canvas_dimension_updates((c.width(), c.height()), (width, height));
                if uw { c.set_width(width); }
                if uh { c.set_height(height); }
                uw || uh
            }
            Self::Offscreen(c) => {
                let (uw, uh) = canvas_dimension_updates((c.width(), c.height()), (width, height));
                if uw { c.set_width(width); }
                if uh { c.set_height(height); }
                uw || uh
            }
        }
    }
}

struct GlSwapchain {
    ctx: Rc<GlContext>,
    width: u32,
    height: u32,
    format: TextureFormat,
    usage: TextureUsages,
    alpha_mode: CompositeAlphaMode,
    texture: WebGlTexture,
    fbo_id: u64,
    fbo: WebGlFramebuffer,
}

impl Drop for GlSwapchain {
    fn drop(&mut self) {
        self.ctx.state_cache.borrow_mut().invalidate_framebuffer(self.fbo_id);
        self.ctx.gl.delete_framebuffer(Some(&self.fbo));
        self.ctx.gl.delete_texture(Some(&self.texture));
    }
}

/// Swapchain texture acquired for the current WebGL2 frame.
#[derive(Debug)]
pub struct GlSurfaceTexture {
    pub texture: GlTexture,
    pub suboptimal: bool,
    pub(crate) ctx: Rc<GlContext>,
    pub(crate) swapchain_tex: WebGlTexture,
    pub(crate) swapchain_fbo_id: u64,
    pub(crate) swapchain_fbo: WebGlFramebuffer,
    pub(crate) width: u32,
    pub(crate) height: u32,
    pub(crate) format: TextureFormat,
    pub(crate) alpha_mode: CompositeAlphaMode,
}

impl PartialEq for GlSurfaceTexture {
    fn eq(&self, other: &Self) -> bool {
        self.texture == other.texture && self.suboptimal == other.suboptimal
    }
}
impl Eq for GlSurfaceTexture {}

impl GlSurfaceTexture {
    /// Blits the FBO-backed swapchain texture to the default canvas framebuffer `0`, applying the
    /// single Y-flip (and linear -> sRGB encoding for `Rgba8UnormSrgb`).
    pub fn present(self) {
        let gl = &self.ctx.gl;
        if self.ctx.is_lost() {
            return;
        }
        let w = self.width as i32;
        let h = self.height as i32;
        if w <= 0 || h <= 0 {
            return;
        }

        {
            let mut cache = self.ctx.state_cache.borrow_mut();
            if cache.need_scissor_enabled(false) {
                gl.disable(Gl::SCISSOR_TEST);
            }
            if cache.need_color_mask(0xF) {
                gl.color_mask(true, true, true, true);
            }
        }

        let mut ran_srgb_draw = false;
        if self.format.is_srgb() {
            if let Some((prog, opaque_loc)) = self.ctx.ensure_srgb_present_program() {
                ran_srgb_draw = true;
                if self.ctx.state_cache.borrow_mut().need_draw_framebuffer(0) {
                    gl.bind_framebuffer(Gl::DRAW_FRAMEBUFFER, None);
                }
                gl.viewport(0, 0, w, h);
                gl.disable(Gl::DEPTH_TEST);
                gl.disable(Gl::STENCIL_TEST);
                gl.disable(Gl::BLEND);
                gl.disable(Gl::CULL_FACE);
                gl.bind_vertex_array(self.ctx.empty_vao.as_ref());
                gl.active_texture(Gl::TEXTURE0);
                gl.bind_texture(Gl::TEXTURE_2D, Some(&self.swapchain_tex));
                gl.bind_sampler(0, None);
                gl.use_program(Some(&prog));
                if let Some(loc) = opaque_loc.as_ref() {
                    let opaque = if self.alpha_mode == CompositeAlphaMode::Opaque { 1.0 } else { 0.0 };
                    gl.uniform1f(Some(loc), opaque);
                }
                gl.draw_arrays(Gl::TRIANGLES, 0, 3);
                gl.bind_texture(Gl::TEXTURE_2D, None);
                gl.use_program(None);
                gl.bind_vertex_array(None);
            }
        } else {
            {
                let mut cache = self.ctx.state_cache.borrow_mut();
                if cache.need_read_framebuffer(self.swapchain_fbo_id) {
                    gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, Some(&self.swapchain_fbo));
                }
                if cache.need_draw_framebuffer(0) {
                    gl.bind_framebuffer(Gl::DRAW_FRAMEBUFFER, None);
                }
            }
            gl.blit_framebuffer(
                0,
                h,
                w,
                0,
                0,
                0,
                w,
                h,
                Gl::COLOR_BUFFER_BIT,
                Gl::NEAREST,
            );
            if self.ctx.state_cache.borrow_mut().need_read_framebuffer(0) {
                gl.bind_framebuffer(Gl::READ_FRAMEBUFFER, None);
            }
            if self.alpha_mode == CompositeAlphaMode::Opaque {
                // Guarantee opaque canvas alpha so translucent pixels never bleed the HTML page
                // through an opaque-configured WebGL2 surface. `DRAW_FRAMEBUFFER` is already `0`.
                gl.color_mask(false, false, false, true);
                gl.clear_color(0.0, 0.0, 0.0, 1.0);
                gl.clear(Gl::COLOR_BUFFER_BIT);
                gl.color_mask(true, true, true, true);
            }
        }
        self.ctx.state_cache.borrow_mut().note_after_present(ran_srgb_draw);

        let rem = self.ctx.present_checks_remaining.get();
        if rem > 0 {
            self.ctx.present_checks_remaining.set(rem - 1);
            self.ctx.check_gl_errors("present");
        }
    }
}

/// WebGL2 surface bound to an `HtmlCanvasElement` or `OffscreenCanvas`.
pub struct GlSurface<'window> {
    canvas: GlCanvas,
    gl: Gl,
    swapchain: RefCell<Option<Rc<GlSwapchain>>>,
    last_configure_error: Cell<Option<String>>,
    _marker: PhantomData<&'window ()>,
}

impl fmt::Debug for GlSurface<'_> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("GlSurface")
            .field("configured", &self.swapchain.borrow().is_some())
            .finish()
    }
}

fn create_webgl2_context_options() -> js_sys::Object {
    let opts = js_sys::Object::new();
    let _ = js_sys::Reflect::set(&opts, &"alpha".into(), &JsValue::TRUE);
    let _ = js_sys::Reflect::set(&opts, &"antialias".into(), &JsValue::FALSE);
    let _ = js_sys::Reflect::set(&opts, &"depth".into(), &JsValue::FALSE);
    let _ = js_sys::Reflect::set(&opts, &"stencil".into(), &JsValue::TRUE);
    let _ = js_sys::Reflect::set(&opts, &"premultipliedAlpha".into(), &JsValue::TRUE);
    let _ = js_sys::Reflect::set(&opts, &"preserveDrawingBuffer".into(), &JsValue::FALSE);
    let _ = js_sys::Reflect::set(&opts, &"powerPreference".into(), &"high-performance".into());
    opts
}

impl<'window> GlSurface<'window> {
    pub(crate) fn from_target(target: SurfaceTarget<'window>) -> Result<Self, CreateSurfaceError> {
        let opts = create_webgl2_context_options();
        match target {
            SurfaceTarget::Canvas(canvas) => {
                let ctx_val = canvas
                    .get_context_with_context_options("webgl2", opts.as_ref())
                    .map_err(|err| {
                        CreateSurfaceError::from_message(format!(
                            "canvas.getContext(\"webgl2\") threw: {}",
                            js_error_message(&err)
                        ))
                    })?
                    .ok_or_else(|| {
                        CreateSurfaceError::from_message(
                            "canvas.getContext(\"webgl2\") returned null",
                        )
                    })?;
                let gl: Gl = ctx_val.dyn_into().map_err(|_| {
                    CreateSurfaceError::from_message(
                        "canvas.getContext(\"webgl2\") did not return WebGl2RenderingContext",
                    )
                })?;
                Ok(Self {
                    canvas: GlCanvas::Html(canvas),
                    gl,
                    swapchain: RefCell::new(None),
                    last_configure_error: Cell::new(None),
                    _marker: PhantomData,
                })
            }
            SurfaceTarget::OffscreenCanvas(canvas) => {
                let ctx_val = canvas
                    .get_context_with_context_options("webgl2", opts.as_ref())
                    .map_err(|err| {
                        CreateSurfaceError::from_message(format!(
                            "OffscreenCanvas.getContext(\"webgl2\") threw: {}",
                            js_error_message(&err)
                        ))
                    })?
                    .ok_or_else(|| {
                        CreateSurfaceError::from_message(
                            "OffscreenCanvas.getContext(\"webgl2\") returned null",
                        )
                    })?;
                let gl: Gl = ctx_val.dyn_into().map_err(|_| {
                    CreateSurfaceError::from_message(
                        "OffscreenCanvas.getContext(\"webgl2\") did not return WebGl2RenderingContext",
                    )
                })?;
                Ok(Self {
                    canvas: GlCanvas::Offscreen(canvas),
                    gl,
                    swapchain: RefCell::new(None),
                    last_configure_error: Cell::new(None),
                    _marker: PhantomData,
                })
            }
            _ => Err(CreateSurfaceError::from_message(
                "WebGL2 surface requires SurfaceTarget::Canvas or SurfaceTarget::OffscreenCanvas",
            )),
        }
    }

    #[inline]
    pub(crate) fn gl(&self) -> &Gl {
        &self.gl
    }

    #[must_use]
    pub fn get_capabilities(&self, _adapter: &GlAdapter) -> SurfaceCapabilities {
        let formats = vec![TextureFormat::Rgba8Unorm, TextureFormat::Rgba8UnormSrgb];
        let sdr = SurfaceColorSpaces::SRGB;
        let format_capabilities = vec![
            SurfaceFormatCapabilities { format: TextureFormat::Rgba8Unorm, color_spaces: sdr },
            SurfaceFormatCapabilities { format: TextureFormat::Rgba8UnormSrgb, color_spaces: sdr },
        ];
        SurfaceCapabilities {
            formats,
            format_capabilities,
            present_modes: vec![PresentMode::Fifo],
            alpha_modes: vec![CompositeAlphaMode::Opaque, CompositeAlphaMode::PreMultiplied],
            usages: TextureUsages::RENDER_ATTACHMENT
                | TextureUsages::COPY_SRC
                | TextureUsages::COPY_DST
                | TextureUsages::TEXTURE_BINDING,
        }
    }

    #[must_use]
    pub fn get_default_config(
        &self,
        adapter: &GlAdapter,
        width: u32,
        height: u32,
    ) -> Option<SurfaceConfiguration> {
        let caps = self.get_capabilities(adapter);
        let format = *caps.formats.first()?;
        Some(SurfaceConfiguration {
            usage: TextureUsages::RENDER_ATTACHMENT,
            format,
            color_space: SurfaceColorSpace::Auto,
            width: width.max(1),
            height: height.max(1),
            present_mode: PresentMode::Fifo,
            desired_maximum_frame_latency: 2,
            alpha_mode: CompositeAlphaMode::Opaque,
            view_formats: Vec::new(),
        })
    }

    pub fn configure(&self, device: &GlDevice, config: &SurfaceConfiguration) {
        self.last_configure_error.set(None);
        let w = config.width.max(1);
        let h = config.height.max(1);
        let resized = self.canvas.set_size(w, h);
        if resized {
            device.ctx.state_cache.borrow_mut().invalidate_framebuffers();
        }

        if device.is_lost() {
            *self.swapchain.borrow_mut() = None;
            device.ctx.state_cache.borrow_mut().invalidate_framebuffers();
            self.last_configure_error.set(Some("WebGL2 context is lost".into()));
            return;
        }

        // Reuse existing swapchain FBO when size, format, usage, & alpha mode are unchanged.
        if let Some(existing) = self.swapchain.borrow().as_ref()
            && existing.width == w
            && existing.height == h
            && existing.format == config.format
            && existing.usage == config.usage
            && existing.alpha_mode == config.alpha_mode
        {
            return;
        }

        // Drop old swapchain before allocating new backing texture.
        *self.swapchain.borrow_mut() = None;

        let gl = &device.ctx.gl;
        let Some(texture) = gl.create_texture() else {
            let msg = "WebGL2 failed to create swapchain texture".to_owned();
            device.ctx.error_hub.report_internal(msg.clone());
            self.last_configure_error.set(Some(msg));
            return;
        };
        let Some(fbo) = gl.create_framebuffer() else {
            gl.delete_texture(Some(&texture));
            let msg = "WebGL2 failed to create swapchain framebuffer".to_owned();
            device.ctx.error_hub.report_internal(msg.clone());
            self.last_configure_error.set(Some(msg));
            return;
        };

        let internal = if config.format.is_srgb() {
            Gl::SRGB8_ALPHA8
        } else {
            Gl::RGBA8
        };
        gl.bind_texture(Gl::TEXTURE_2D, Some(&texture));
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MIN_FILTER, Gl::NEAREST as i32);
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MAG_FILTER, Gl::NEAREST as i32);
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_WRAP_S, Gl::CLAMP_TO_EDGE as i32);
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_WRAP_T, Gl::CLAMP_TO_EDGE as i32);
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_BASE_LEVEL, 0);
        gl.tex_parameteri(Gl::TEXTURE_2D, Gl::TEXTURE_MAX_LEVEL, 0);
        gl.tex_storage_2d(Gl::TEXTURE_2D, 1, internal, w as i32, h as i32);
        gl.bind_texture(Gl::TEXTURE_2D, None);
        device.ctx.state_cache.borrow_mut().note_external_texture_unbound(Gl::TEXTURE_2D);

        let fbo_id = device.ctx.alloc_resource_id();
        if device.ctx.state_cache.borrow_mut().need_framebuffer(fbo_id) {
            gl.bind_framebuffer(Gl::FRAMEBUFFER, Some(&fbo));
        }
        gl.framebuffer_texture_2d(
            Gl::FRAMEBUFFER,
            Gl::COLOR_ATTACHMENT0,
            Gl::TEXTURE_2D,
            Some(&texture),
            0,
        );
        let status = gl.check_framebuffer_status(Gl::FRAMEBUFFER);
        if device.ctx.state_cache.borrow_mut().need_framebuffer(0) {
            gl.bind_framebuffer(Gl::FRAMEBUFFER, None);
        }
        if status != Gl::FRAMEBUFFER_COMPLETE {
            device.ctx.state_cache.borrow_mut().invalidate_framebuffer(fbo_id);
            gl.delete_framebuffer(Some(&fbo));
            gl.delete_texture(Some(&texture));
            let msg = format!(
                "WebGL2 swapchain framebuffer incomplete (status=0x{status:x}, format={:?}, size={w}x{h})",
                config.format
            );
            device.ctx.error_hub.report_internal(msg.clone());
            self.last_configure_error.set(Some(msg));
            return;
        }

        if config.format.is_srgb() && device.ctx.ensure_srgb_present_program().is_none() {
            device.ctx.state_cache.borrow_mut().invalidate_framebuffer(fbo_id);
            gl.delete_framebuffer(Some(&fbo));
            gl.delete_texture(Some(&texture));
            self.last_configure_error
                .set(Some("WebGL2 srgb_present shader compilation failed".into()));
            return;
        }

        *self.swapchain.borrow_mut() = Some(Rc::new(GlSwapchain {
            ctx: Rc::clone(&device.ctx),
            width: w,
            height: h,
            format: config.format,
            usage: config.usage,
            alpha_mode: config.alpha_mode,
            texture,
            fbo_id,
            fbo,
        }));
    }

    #[must_use]
    pub fn display_hdr_info(&self, _adapter: &GlAdapter) -> DisplayHdrInfo {
        DisplayHdrInfo::default()
    }

    pub fn unconfigure(&self) {
        *self.swapchain.borrow_mut() = None;
        self.last_configure_error.set(None);
    }

    #[doc(hidden)]
    #[must_use]
    pub fn take_configure_error(&self) -> Option<String> {
        self.last_configure_error.take()
    }

    #[must_use]
    pub const fn take_present_uncommitted(&self) -> bool {
        false
    }

    #[must_use]
    pub fn get_current_texture(&self) -> Option<GlSurfaceTexture> {
        if self.gl.is_context_lost() {
            return None;
        }
        let sc = self.swapchain.borrow().clone()?;
        let texture = GlTexture::from_swapchain(
            Rc::clone(&sc.ctx),
            sc.texture.clone(),
            sc.fbo_id,
            sc.fbo.clone(),
            Extent3d {
                width: sc.width,
                height: sc.height,
                depth_or_array_layers: 1,
            },
            TextureDimension::D2,
            sc.format,
            sc.usage,
        );
        Some(GlSurfaceTexture {
            texture,
            suboptimal: false,
            ctx: Rc::clone(&sc.ctx),
            swapchain_tex: sc.texture.clone(),
            swapchain_fbo_id: sc.fbo_id,
            swapchain_fbo: sc.fbo.clone(),
            width: sc.width,
            height: sc.height,
            format: sc.format,
            alpha_mode: sc.alpha_mode,
        })
    }
}
