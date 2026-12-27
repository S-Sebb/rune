//! WebGL2 GL state shadow cache for eliminating redundant WASM -> JS `web-sys` FFI calls.
//!
//! Kept target-neutral (zero `web_sys` types) so every state transition, VAO switch, UBO /
//! texture / sampler deduplication, and invalidation boundary is unit-tested in native
//! `cargo test -p rune-gpu` alongside `wasm32` WebGL2 builds.

use super::gl_const;

pub const MAX_CACHED_UBOS: usize = 16;
pub const MAX_CACHED_TEX_UNITS: usize = 16;
pub const MAX_CACHED_VERTEX_ATTRIBS: usize = 16;
pub const MAX_CACHED_VAOS: usize = 32;

/// Which VAO is currently bound to the WebGL2 context.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum BoundVao {
    #[default]
    Unknown,
    None,
    Empty,
    /// Index into `GlContext::masked_vaos` / `GlStateCache::vao_states`.
    Slot(usize),
}

/// Per-VAO shadow state for a masked VAO whose enabled attribute bitmask is immutable after setup.
#[derive(Debug)]
pub struct VaoState {
    pub mask: u32,
    pub last_used: u64,
    pub ebo: Option<u64>,
    pub attribs: [Option<CachedVertexAttrib>; MAX_CACHED_VERTEX_ATTRIBS],
    pub divisors: [Option<u32>; MAX_CACHED_VERTEX_ATTRIBS],
}

impl VaoState {
    #[must_use]
    pub const fn new(mask: u32, last_used: u64) -> Self {
        Self {
            mask,
            last_used,
            ebo: None,
            attribs: [None; MAX_CACHED_VERTEX_ATTRIBS],
            divisors: [None; MAX_CACHED_VERTEX_ATTRIBS],
        }
    }
}

/// Cached vertex attribute pointer specification on `shared_vao`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CachedVertexAttrib {
    pub buf_id: u64,
    pub size: i32,
    pub gl_type: u32,
    pub normalized: bool,
    pub integer: bool,
    pub stride: i32,
    pub offset: i32,
}

/// Shadow copy of hot WebGL2 context state owned by `GlContext`.
///
/// `None` means unknown (must emit GL call); for resource handles (`program`, `array_buffer`,
/// `tex_2d`, `tex_2d_array`, `samplers`, `*_vao_ebo`), `Some(0)` means explicitly unbound (`null`)
/// and `Some(id)` (`id > 0`) means the monotonic resource `id` is currently bound.
#[derive(Debug)]
pub struct GlStateCache {
    pub program: Option<u64>,

    pub cull_enabled: Option<bool>,
    pub cull_face: Option<u32>,
    pub front_face: Option<u32>,
    pub color_mask: Option<u8>,

    pub blend_enabled: Option<bool>,
    pub blend_func: Option<(u32, u32, u32, u32)>,
    pub blend_eq: Option<(u32, u32)>,
    pub blend_color: Option<[u32; 4]>,

    pub depth_test: Option<bool>,
    pub depth_mask: Option<bool>,
    pub depth_func: Option<u32>,

    pub stencil_test: Option<bool>,
    pub stencil_write_mask: Option<u32>,
    pub stencil_front_func: Option<(u32, i32, u32)>,
    pub stencil_back_func: Option<(u32, i32, u32)>,
    pub stencil_front_op: Option<(u32, u32, u32)>,
    pub stencil_back_op: Option<(u32, u32, u32)>,

    pub polygon_offset_enabled: Option<bool>,
    pub polygon_offset: Option<(u32, u32)>,

    pub scissor_enabled: Option<bool>,
    pub scissor_rect: Option<(i32, i32, i32, i32)>,
    pub viewport: Option<(i32, i32, i32, i32)>,
    pub depth_range: Option<(u32, u32)>,

    pub ubos: [Option<(u64, i32, i32)>; MAX_CACHED_UBOS],

    pub active_tex_unit: Option<u32>,
    pub tex_2d: [Option<u64>; MAX_CACHED_TEX_UNITS],
    pub tex_2d_array: [Option<u64>; MAX_CACHED_TEX_UNITS],
    pub samplers: [Option<u64>; MAX_CACHED_TEX_UNITS],
    /// Bit `u` is set when unit `u < 16` currently has a non-null `TEXTURE_2D` bound.
    pub bound_tex_2d_mask: u16,
    /// Bit `u` is set when unit `u < 16` currently has a non-null `TEXTURE_2D_ARRAY` bound.
    pub bound_tex_2d_array_mask: u16,
    /// Upper bound (`unit + 1`) if any texture unit `>= MAX_CACHED_TEX_UNITS` was bound.
    pub high_tex_units: u32,

    pub bound_vao: BoundVao,
    pub array_buffer: Option<u64>,
    pub empty_vao_ebo: Option<u64>,
    pub vao_states: Vec<VaoState>,
    pub vao_use_tick: u64,

    /// Currently bound `GL_READ_FRAMEBUFFER` (`None` = unknown, `Some(0)` = default canvas FBO
    /// `null`, `Some(id)` = monotonic FBO resource id).
    pub read_framebuffer: Option<u64>,
    /// Currently bound `GL_DRAW_FRAMEBUFFER` (`None` = unknown, `Some(0)` = default canvas FBO
    /// `null`, `Some(id)` = monotonic FBO resource id).
    pub draw_framebuffer: Option<u64>,
}

impl Default for GlStateCache {
    fn default() -> Self {
        Self::new()
    }
}

impl GlStateCache {
    #[must_use]
    pub const fn new() -> Self {
        Self {
            program: None,
            cull_enabled: None,
            cull_face: None,
            front_face: None,
            color_mask: None,
            blend_enabled: None,
            blend_func: None,
            blend_eq: None,
            blend_color: None,
            depth_test: None,
            depth_mask: None,
            depth_func: None,
            stencil_test: None,
            stencil_write_mask: None,
            stencil_front_func: None,
            stencil_back_func: None,
            stencil_front_op: None,
            stencil_back_op: None,
            polygon_offset_enabled: None,
            polygon_offset: None,
            scissor_enabled: None,
            scissor_rect: None,
            viewport: None,
            depth_range: None,
            ubos: [None; MAX_CACHED_UBOS],
            active_tex_unit: None,
            tex_2d: [None; MAX_CACHED_TEX_UNITS],
            tex_2d_array: [None; MAX_CACHED_TEX_UNITS],
            samplers: [None; MAX_CACHED_TEX_UNITS],
            bound_tex_2d_mask: 0,
            bound_tex_2d_array_mask: 0,
            high_tex_units: 0,
            bound_vao: BoundVao::Unknown,
            array_buffer: None,
            empty_vao_ebo: None,
            vao_states: Vec::new(),
            vao_use_tick: 0,
            read_framebuffer: None,
            draw_framebuffer: None,
        }
    }

    /// Full reset (e.g. context loss / resource teardown).
    pub fn reset_all(&mut self) {
        *self = Self::new();
    }

    /// Synchronizes cached state after `GlSurfaceTexture::present()`, which mutates scissor,
    /// color_mask, viewport, depth/stencil/blend/cull enables, program, VAO (`empty_vao` -> `None`),
    /// texture unit 0 (`TEXTURE_2D` -> `None`), and sampler 0 (`None`), while leaving `shared_vao`,
    /// UBOs, blend func/eq, front_face, depth/stencil masks & ops, and units `1..` untouched.
    pub fn note_after_present(&mut self, used_srgb_shader: bool) {
        self.scissor_enabled = Some(false);
        self.color_mask = Some(0xF);
        if used_srgb_shader {
            self.draw_framebuffer = Some(0);
            self.viewport = None;
            self.depth_test = Some(false);
            self.stencil_test = Some(false);
            self.blend_enabled = Some(false);
            self.cull_enabled = Some(false);
            self.bound_vao = BoundVao::None;
            self.active_tex_unit = Some(0);
            self.tex_2d[0] = Some(0);
            self.bound_tex_2d_mask &= !1;
            self.samplers[0] = Some(0);
            self.program = Some(0);
        }
    }

    /// Updates cached scissor, color mask, and framebuffer bindings after
    /// `execute_copy_texture_to_texture`.
    pub fn note_after_copy_tex_to_tex(&mut self) {
        self.scissor_enabled = Some(false);
        self.color_mask = Some(0xF);
        self.read_framebuffer = Some(0);
        self.draw_framebuffer = Some(0);
    }

    /// Updates cached state when external buffer upload/creation binds and unbinds `target`.
    /// `resources.rs` calls `bind_vertex_array(None)` before touching `ELEMENT_ARRAY_BUFFER`.
    pub fn note_external_buffer_unbound(&mut self, target: u32) {
        if target == gl_const::ARRAY_BUFFER {
            self.array_buffer = Some(0);
        } else if target == gl_const::ELEMENT_ARRAY_BUFFER {
            self.bound_vao = BoundVao::None;
        }
    }

    /// Updates cached state when external texture upload/creation binds and unbinds `target` on
    /// the currently active texture unit.
    pub fn note_external_texture_unbound(&mut self, target: u32) {
        if let Some(u) = self.active_tex_unit {
            if (u as usize) < MAX_CACHED_TEX_UNITS {
                let idx = u as usize;
                if target == gl_const::TEXTURE_2D {
                    self.tex_2d[idx] = Some(0);
                    self.bound_tex_2d_mask &= !(1u16 << idx);
                } else if target == gl_const::TEXTURE_2D_ARRAY {
                    self.tex_2d_array[idx] = Some(0);
                    self.bound_tex_2d_array_mask &= !(1u16 << idx);
                }
            }
        } else if target == gl_const::TEXTURE_2D {
            self.tex_2d = [None; MAX_CACHED_TEX_UNITS];
            self.bound_tex_2d_mask = 0;
        } else if target == gl_const::TEXTURE_2D_ARRAY {
            self.tex_2d_array = [None; MAX_CACHED_TEX_UNITS];
            self.bound_tex_2d_array_mask = 0;
        }
    }

    /// Notes that an external helper (program link / srgb_present install) called `use_program(None)`.
    pub fn note_program_unbound(&mut self) {
        self.program = Some(0);
    }

    /// Evicts any cached references to a deleted buffer `id`.
    pub fn invalidate_buffer(&mut self, id: u64) {
        if id == 0 {
            return;
        }
        if self.array_buffer == Some(id) {
            self.array_buffer = None;
        }
        if self.empty_vao_ebo == Some(id) {
            self.empty_vao_ebo = None;
        }
        for slot in &mut self.ubos {
            if slot.is_some_and(|(bid, _, _)| bid == id) {
                *slot = None;
            }
        }
        for vao in &mut self.vao_states {
            if vao.ebo == Some(id) {
                vao.ebo = None;
            }
            for attr in &mut vao.attribs {
                if attr.is_some_and(|a| a.buf_id == id) {
                    *attr = None;
                }
            }
        }
    }

    /// Evicts any cached references to a deleted texture `id`.
    pub fn invalidate_texture(&mut self, id: u64) {
        if id == 0 {
            return;
        }
        for (i, slot) in self.tex_2d.iter_mut().enumerate() {
            if *slot == Some(id) {
                *slot = None;
                self.bound_tex_2d_mask &= !(1u16 << i);
            }
        }
        for (i, slot) in self.tex_2d_array.iter_mut().enumerate() {
            if *slot == Some(id) {
                *slot = None;
                self.bound_tex_2d_array_mask &= !(1u16 << i);
            }
        }
    }

    /// Evicts any cached references to a deleted sampler `id`.
    pub fn invalidate_sampler(&mut self, id: u64) {
        if id == 0 {
            return;
        }
        for slot in &mut self.samplers {
            if *slot == Some(id) {
                *slot = None;
            }
        }
    }

    /// Evicts any cached reference to a deleted program `id`.
    pub fn invalidate_program(&mut self, id: u64) {
        if id != 0 && self.program == Some(id) {
            self.program = None;
        }
    }

    /// Evicts any cached `READ_FRAMEBUFFER` / `DRAW_FRAMEBUFFER` reference to a deleted FBO `id`.
    pub fn invalidate_framebuffer(&mut self, id: u64) {
        if id == 0 {
            return;
        }
        if self.read_framebuffer == Some(id) {
            self.read_framebuffer = None;
        }
        if self.draw_framebuffer == Some(id) {
            self.draw_framebuffer = None;
        }
    }

    /// Invalidates both cached framebuffer bindings (e.g. after canvas resize / surface reconfigure).
    pub fn invalidate_framebuffers(&mut self) {
        self.read_framebuffer = None;
        self.draw_framebuffer = None;
    }

    // --- Transition helpers (return `true` when GL call must be emitted) ---

    /// Returns `true` when `gl.bind_framebuffer(GL_FRAMEBUFFER, ...)` must be emitted so both
    /// `READ_FRAMEBUFFER` and `DRAW_FRAMEBUFFER` are bound to `id` (`0` = default canvas FBO).
    #[inline]
    pub fn need_framebuffer(&mut self, id: u64) -> bool {
        if self.read_framebuffer == Some(id) && self.draw_framebuffer == Some(id) {
            false
        } else {
            self.read_framebuffer = Some(id);
            self.draw_framebuffer = Some(id);
            true
        }
    }

    /// Returns `true` when `gl.bind_framebuffer(GL_READ_FRAMEBUFFER, ...)` must be emitted.
    #[inline]
    pub fn need_read_framebuffer(&mut self, id: u64) -> bool {
        if self.read_framebuffer == Some(id) {
            false
        } else {
            self.read_framebuffer = Some(id);
            true
        }
    }

    /// Returns `true` when `gl.bind_framebuffer(GL_DRAW_FRAMEBUFFER, ...)` must be emitted.
    #[inline]
    pub fn need_draw_framebuffer(&mut self, id: u64) -> bool {
        if self.draw_framebuffer == Some(id) {
            false
        } else {
            self.draw_framebuffer = Some(id);
            true
        }
    }

    #[inline]
    pub fn need_program(&mut self, id: u64) -> bool {
        if self.program == Some(id) {
            false
        } else {
            self.program = Some(id);
            true
        }
    }

    #[inline]
    pub fn need_cull_enabled(&mut self, enabled: bool) -> bool {
        if self.cull_enabled == Some(enabled) {
            false
        } else {
            self.cull_enabled = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_cull_face(&mut self, face: u32) -> bool {
        if self.cull_face == Some(face) {
            false
        } else {
            self.cull_face = Some(face);
            true
        }
    }

    #[inline]
    pub fn need_front_face(&mut self, face: u32) -> bool {
        if self.front_face == Some(face) {
            false
        } else {
            self.front_face = Some(face);
            true
        }
    }

    #[inline]
    pub fn need_color_mask(&mut self, mask: u8) -> bool {
        if self.color_mask == Some(mask) {
            false
        } else {
            self.color_mask = Some(mask);
            true
        }
    }

    #[inline]
    pub fn need_blend_enabled(&mut self, enabled: bool) -> bool {
        if self.blend_enabled == Some(enabled) {
            false
        } else {
            self.blend_enabled = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_blend_func(&mut self, src_rgb: u32, dst_rgb: u32, src_a: u32, dst_a: u32) -> bool {
        let v = (src_rgb, dst_rgb, src_a, dst_a);
        if self.blend_func == Some(v) {
            false
        } else {
            self.blend_func = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_blend_eq(&mut self, rgb: u32, alpha: u32) -> bool {
        let v = (rgb, alpha);
        if self.blend_eq == Some(v) {
            false
        } else {
            self.blend_eq = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_blend_color(&mut self, r: f32, g: f32, b: f32, a: f32) -> bool {
        let v = [r.to_bits(), g.to_bits(), b.to_bits(), a.to_bits()];
        if self.blend_color == Some(v) {
            false
        } else {
            self.blend_color = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_depth_test(&mut self, enabled: bool) -> bool {
        if self.depth_test == Some(enabled) {
            false
        } else {
            self.depth_test = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_depth_mask(&mut self, write: bool) -> bool {
        if self.depth_mask == Some(write) {
            false
        } else {
            self.depth_mask = Some(write);
            true
        }
    }

    #[inline]
    pub fn need_depth_func(&mut self, func: u32) -> bool {
        if self.depth_func == Some(func) {
            false
        } else {
            self.depth_func = Some(func);
            true
        }
    }

    #[inline]
    pub fn need_stencil_test(&mut self, enabled: bool) -> bool {
        if self.stencil_test == Some(enabled) {
            false
        } else {
            self.stencil_test = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_stencil_write_mask(&mut self, mask: u32) -> bool {
        if self.stencil_write_mask == Some(mask) {
            false
        } else {
            self.stencil_write_mask = Some(mask);
            true
        }
    }

    #[inline]
    pub fn need_stencil_front_func(&mut self, func: u32, ref_val: i32, mask: u32) -> bool {
        let v = (func, ref_val, mask);
        if self.stencil_front_func == Some(v) {
            false
        } else {
            self.stencil_front_func = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_stencil_back_func(&mut self, func: u32, ref_val: i32, mask: u32) -> bool {
        let v = (func, ref_val, mask);
        if self.stencil_back_func == Some(v) {
            false
        } else {
            self.stencil_back_func = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_stencil_front_op(&mut self, fail: u32, zfail: u32, pass: u32) -> bool {
        let v = (fail, zfail, pass);
        if self.stencil_front_op == Some(v) {
            false
        } else {
            self.stencil_front_op = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_stencil_back_op(&mut self, fail: u32, zfail: u32, pass: u32) -> bool {
        let v = (fail, zfail, pass);
        if self.stencil_back_op == Some(v) {
            false
        } else {
            self.stencil_back_op = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_polygon_offset_enabled(&mut self, enabled: bool) -> bool {
        if self.polygon_offset_enabled == Some(enabled) {
            false
        } else {
            self.polygon_offset_enabled = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_polygon_offset(&mut self, slope: f32, units: f32) -> bool {
        let v = (slope.to_bits(), units.to_bits());
        if self.polygon_offset == Some(v) {
            false
        } else {
            self.polygon_offset = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_scissor_enabled(&mut self, enabled: bool) -> bool {
        if self.scissor_enabled == Some(enabled) {
            false
        } else {
            self.scissor_enabled = Some(enabled);
            true
        }
    }

    #[inline]
    pub fn need_scissor_rect(&mut self, x: i32, y: i32, w: i32, h: i32) -> bool {
        let v = (x, y, w, h);
        if self.scissor_rect == Some(v) {
            false
        } else {
            self.scissor_rect = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_viewport(&mut self, x: i32, y: i32, w: i32, h: i32) -> bool {
        let v = (x, y, w, h);
        if self.viewport == Some(v) {
            false
        } else {
            self.viewport = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_depth_range(&mut self, min_depth: f32, max_depth: f32) -> bool {
        let v = (min_depth.to_bits(), max_depth.to_bits());
        if self.depth_range == Some(v) {
            false
        } else {
            self.depth_range = Some(v);
            true
        }
    }

    #[inline]
    pub fn need_ubo(&mut self, index: u32, buf_id: u64, offset: i32, size: i32) -> bool {
        let idx = index as usize;
        let v = (buf_id, offset, size);
        if idx < MAX_CACHED_UBOS {
            if self.ubos[idx] == Some(v) {
                false
            } else {
                self.ubos[idx] = Some(v);
                true
            }
        } else {
            true
        }
    }

    #[inline]
    pub fn need_active_texture(&mut self, unit: u32) -> bool {
        if self.active_tex_unit == Some(unit) {
            false
        } else {
            self.active_tex_unit = Some(unit);
            true
        }
    }

    #[inline]
    pub fn need_texture(&mut self, unit: u32, target: u32, tex_id: u64) -> bool {
        let idx = unit as usize;
        if idx < MAX_CACHED_TEX_UNITS {
            if target == gl_const::TEXTURE_2D {
                if self.tex_2d[idx] == Some(tex_id) {
                    return false;
                }
                self.tex_2d[idx] = Some(tex_id);
                if tex_id != 0 {
                    self.bound_tex_2d_mask |= 1u16 << idx;
                } else {
                    self.bound_tex_2d_mask &= !(1u16 << idx);
                }
                true
            } else if target == gl_const::TEXTURE_2D_ARRAY {
                if self.tex_2d_array[idx] == Some(tex_id) {
                    return false;
                }
                self.tex_2d_array[idx] = Some(tex_id);
                if tex_id != 0 {
                    self.bound_tex_2d_array_mask |= 1u16 << idx;
                } else {
                    self.bound_tex_2d_array_mask &= !(1u16 << idx);
                }
                true
            } else {
                true
            }
        } else {
            if tex_id != 0 {
                self.high_tex_units = self.high_tex_units.max(unit + 1);
            }
            true
        }
    }

    #[inline]
    pub fn need_sampler(&mut self, unit: u32, sampler_id: u64) -> bool {
        let idx = unit as usize;
        if idx < MAX_CACHED_TEX_UNITS {
            if self.samplers[idx] == Some(sampler_id) {
                false
            } else {
                self.samplers[idx] = Some(sampler_id);
                true
            }
        } else {
            true
        }
    }

    #[inline]
    pub fn need_vao(&mut self, vao: BoundVao) -> bool {
        if self.bound_vao == vao {
            false
        } else {
            self.bound_vao = vao;
            true
        }
    }

    #[inline]
    pub fn need_array_buffer(&mut self, buf_id: u64) -> bool {
        if self.array_buffer == Some(buf_id) {
            false
        } else {
            self.array_buffer = Some(buf_id);
            true
        }
    }

    #[inline]
    pub fn need_element_buffer(&mut self, buf_id: u64) -> bool {
        match self.bound_vao {
            BoundVao::Slot(slot) => {
                if let Some(vao) = self.vao_states.get_mut(slot) {
                    if vao.ebo == Some(buf_id) {
                        false
                    } else {
                        vao.ebo = Some(buf_id);
                        true
                    }
                } else {
                    true
                }
            }
            BoundVao::Empty => {
                if self.empty_vao_ebo == Some(buf_id) {
                    false
                } else {
                    self.empty_vao_ebo = Some(buf_id);
                    true
                }
            }
            BoundVao::None | BoundVao::Unknown => true,
        }
    }

    #[inline]
    fn next_vao_tick(&mut self) -> u64 {
        self.vao_use_tick = self.vao_use_tick.wrapping_add(1);
        self.vao_use_tick
    }

    #[inline]
    pub fn touch_vao_slot(&mut self, slot: usize) {
        let tick = self.next_vao_tick();
        if let Some(vao) = self.vao_states.get_mut(slot) {
            vao.last_used = tick;
        }
    }

    /// Allocates a new masked-VAO slot or evicts the least-recently-used slot (never evicting the
    /// currently bound VAO) when at [`MAX_CACHED_VAOS`]. Returns `(slot, evicted_existing)` so the
    /// caller knows whether to delete & replace `masked_vaos[slot]` or append to it.
    #[inline]
    pub fn alloc_or_evict_vao_slot(&mut self, mask: u32) -> (usize, bool) {
        let tick = self.next_vao_tick();
        if self.vao_states.len() < MAX_CACHED_VAOS {
            let slot = self.vao_states.len();
            self.vao_states.push(VaoState::new(mask, tick));
            self.bound_vao = BoundVao::Slot(slot);
            return (slot, false);
        }
        let current = match self.bound_vao {
            BoundVao::Slot(s) => Some(s),
            _ => None,
        };
        let evict_slot = self
            .vao_states
            .iter()
            .enumerate()
            .filter(|&(i, _)| Some(i) != current)
            .min_by_key(|(_, v)| v.last_used)
            .map_or(0, |(i, _)| i);
        self.vao_states[evict_slot] = VaoState::new(mask, tick);
        self.bound_vao = BoundVao::Slot(evict_slot);
        (evict_slot, true)
    }

    #[inline]
    pub fn need_vao_vertex_attrib(&mut self, slot: usize, loc: u32, attrib: CachedVertexAttrib) -> bool {
        let idx = loc as usize;
        if idx < MAX_CACHED_VERTEX_ATTRIBS
            && let Some(vao) = self.vao_states.get_mut(slot)
        {
            if vao.attribs[idx] == Some(attrib) {
                false
            } else {
                vao.attribs[idx] = Some(attrib);
                true
            }
        } else {
            true
        }
    }

    #[inline]
    pub fn need_vao_vertex_attrib_divisor(&mut self, slot: usize, loc: u32, divisor: u32) -> bool {
        let idx = loc as usize;
        if idx < MAX_CACHED_VERTEX_ATTRIBS
            && let Some(vao) = self.vao_states.get_mut(slot)
        {
            if vao.divisors[idx] == Some(divisor) {
                false
            } else {
                vao.divisors[idx] = Some(divisor);
                true
            }
        } else {
            true
        }
    }

    /// Returns `(mask_2d, mask_2d_array, high_units)` of all currently-bound texture units and
    /// marks those units as unbound (`Some(0)`) in the cache.
    #[inline]
    pub fn take_bound_textures_for_unbind(&mut self) -> (u16, u16, u32) {
        let m2d = self.bound_tex_2d_mask;
        let m2da = self.bound_tex_2d_array_mask;
        let high = self.high_tex_units;
        self.bound_tex_2d_mask = 0;
        self.bound_tex_2d_array_mask = 0;
        self.high_tex_units = 0;
        let mut bits = m2d;
        while bits != 0 {
            let u = bits.trailing_zeros() as usize;
            self.tex_2d[u] = Some(0);
            bits &= bits - 1;
        }
        let mut bits = m2da;
        while bits != 0 {
            let u = bits.trailing_zeros() as usize;
            self.tex_2d_array[u] = Some(0);
            bits &= bits - 1;
        }
        (m2d, m2da, high)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deduplicates_program_blend_ubo_texture_sampler_and_vertex_state() {
        let mut c = GlStateCache::new();
        assert!(c.need_program(10));
        assert!(!c.need_program(10));
        assert!(c.need_program(11));

        assert!(c.need_blend_enabled(true));
        assert!(!c.need_blend_enabled(true));
        assert!(c.need_blend_func(1, 2, 3, 4));
        assert!(!c.need_blend_func(1, 2, 3, 4));
        assert!(c.need_blend_eq(1, 1));
        assert!(!c.need_blend_eq(1, 1));
        assert!(c.need_color_mask(0xF));
        assert!(!c.need_color_mask(0xF));

        assert!(c.need_ubo(0, 100, 0, 256));
        assert!(!c.need_ubo(0, 100, 0, 256));
        assert!(c.need_ubo(0, 100, 256, 256));

        assert!(c.need_active_texture(0));
        assert!(!c.need_active_texture(0));
        assert!(c.need_texture(0, gl_const::TEXTURE_2D, 50));
        assert!(!c.need_texture(0, gl_const::TEXTURE_2D, 50));
        assert_eq!(c.bound_tex_2d_mask, 1);
        assert!(c.need_sampler(0, 7));
        assert!(!c.need_sampler(0, 7));

        let (s0, evicted0) = c.alloc_or_evict_vao_slot(0b1111);
        assert!(!evicted0);
        assert!(!c.need_vao(BoundVao::Slot(s0)));
        let attr = CachedVertexAttrib {
            buf_id: 200,
            size: 4,
            gl_type: gl_const::FLOAT,
            normalized: false,
            integer: false,
            stride: 64,
            offset: 0,
        };
        assert!(c.need_vao_vertex_attrib(s0, 0, attr));
        assert!(!c.need_vao_vertex_attrib(s0, 0, attr));
        assert!(c.need_vao_vertex_attrib_divisor(s0, 0, 1));
        assert!(!c.need_vao_vertex_attrib_divisor(s0, 0, 1));
        assert!(c.need_element_buffer(300));
        assert!(!c.need_element_buffer(300));

        // Switching to a second masked VAO or Empty VAO preserves slot 0's cached attributes & EBO.
        let (s1, evicted1) = c.alloc_or_evict_vao_slot(0b11);
        assert!(!evicted1);
        assert!(c.need_vao(BoundVao::Empty));
        assert!(c.need_vao(BoundVao::Slot(s0)));
        assert!(!c.need_vao_vertex_attrib(s0, 0, attr));
        assert!(!c.need_vao_vertex_attrib_divisor(s0, 0, 1));
        assert!(!c.need_element_buffer(300));
        assert!(c.need_vao(BoundVao::Slot(s1)));
    }

    #[test]
    fn invalidation_boundaries_clear_only_affected_state() {
        let mut c = GlStateCache::new();
        assert!(c.need_program(10));
        assert!(c.need_ubo(1, 200, 0, 128));
        let (s0, _) = c.alloc_or_evict_vao_slot(0b100);
        assert!(c.need_array_buffer(200));
        assert!(c.need_element_buffer(200));
        let attr = CachedVertexAttrib {
            buf_id: 200,
            size: 4,
            gl_type: gl_const::FLOAT,
            normalized: false,
            integer: false,
            stride: 32,
            offset: 0,
        };
        assert!(c.need_vao_vertex_attrib(s0, 2, attr));
        assert!(c.need_texture(1, gl_const::TEXTURE_2D, 55));
        assert!(c.need_sampler(1, 77));

        // Buffer deletion invalidates array_buffer, EBO, UBO, and vertex attrib pointing to it.
        c.invalidate_buffer(200);
        assert!(c.need_array_buffer(200));
        assert!(c.need_element_buffer(200));
        assert!(c.need_ubo(1, 200, 0, 128));
        assert!(c.need_vao_vertex_attrib(s0, 2, attr));

        // Present with srgb draw invalidates unit 0 / program / blend enable, preserving unit 1.
        c.note_after_present(true);
        assert!(c.need_program(10));
        assert!(!c.need_sampler(1, 77));
        assert!(!c.need_ubo(1, 200, 0, 128));
        assert!(c.need_sampler(0, 77));

        // Present without srgb draw preserves program & unit 0 bindings (already set to 10 / 77 above).
        c.note_after_present(false);
        assert!(!c.need_program(10));
        assert!(!c.need_sampler(0, 77));

        // Unbind takes exact bound mask and marks those units unbound.
        let (m2d, m2da, high) = c.take_bound_textures_for_unbind();
        assert_eq!((m2d, m2da, high), (1 << 1, 0, 0));
        assert_eq!(c.tex_2d[1], Some(0));
        assert_eq!(c.take_bound_textures_for_unbind(), (0, 0, 0));
    }

    #[test]
    fn vao_cache_caps_at_max_evicts_lru_and_never_evicts_bound_slot() {
        let mut c = GlStateCache::new();
        for i in 0..MAX_CACHED_VAOS {
            let (slot, evicted) = c.alloc_or_evict_vao_slot((i as u32) + 1);
            assert_eq!(slot, i);
            assert!(!evicted);
        }
        assert_eq!(c.vao_states.len(), MAX_CACHED_VAOS);

        // Make slot 0 currently bound (even though it has the oldest last_used tick) -> must NOT
        // be evicted; slot 1 (next oldest) must be evicted instead!
        c.bound_vao = BoundVao::Slot(0);
        let attr = CachedVertexAttrib {
            buf_id: 99,
            size: 4,
            gl_type: gl_const::FLOAT,
            normalized: false,
            integer: false,
            stride: 16,
            offset: 0,
        };
        assert!(c.need_vao_vertex_attrib(1, 0, attr));

        let (reused, evicted) = c.alloc_or_evict_vao_slot(0xDEAD);
        assert!(evicted);
        assert_eq!(reused, 1, "must skip currently bound slot 0 and evict LRU slot 1");
        assert_eq!(c.vao_states.len(), MAX_CACHED_VAOS);
        assert_eq!(c.vao_states[0].mask, 1);
        assert_eq!(c.vao_states[1].mask, 0xDEAD);
        assert_eq!(c.bound_vao, BoundVao::Slot(1));
        // Evicted slot's shadow attributes must be cleanly reset.
        assert!(c.need_vao_vertex_attrib(1, 0, attr));

        // Touch slot 0 so slot 2 becomes the LRU candidate.
        c.touch_vao_slot(0);
        let (reused2, evicted2) = c.alloc_or_evict_vao_slot(0xBEEF);
        assert!(evicted2);
        assert_eq!(reused2, 2);
        assert_eq!(c.vao_states[2].mask, 0xBEEF);
    }

    #[test]
    fn framebuffer_cache_tracks_read_draw_and_combined_targets_and_invalidates_cleanly() {
        let mut c = GlStateCache::new();
        assert_eq!(c.read_framebuffer, None);
        assert_eq!(c.draw_framebuffer, None);

        // Combined GL_FRAMEBUFFER bind sets both READ and DRAW targets.
        assert!(c.need_framebuffer(42));
        assert!(!c.need_framebuffer(42));
        assert!(!c.need_read_framebuffer(42));
        assert!(!c.need_draw_framebuffer(42));

        // Linear present path: READ stays on swapchain FBO 42 (skip!), DRAW switches to 0.
        assert!(c.need_draw_framebuffer(0));
        assert!(!c.need_draw_framebuffer(0));
        assert!(!c.need_read_framebuffer(42));
        // Combined bind to 42 must re-emit because DRAW is 0 (mismatch).
        assert!(c.need_framebuffer(42));
        assert!(!c.need_framebuffer(42));

        // Deleting FBO 42 invalidates both READ and DRAW if bound to 42, leaving other IDs intact.
        assert!(c.need_read_framebuffer(99));
        c.invalidate_framebuffer(42);
        assert_eq!(c.read_framebuffer, Some(99));
        assert_eq!(c.draw_framebuffer, None);
        assert!(!c.need_read_framebuffer(99));
        assert!(c.need_draw_framebuffer(42));

        // Copy tex-to-tex records unbound 0/0; sRGB present records DRAW=0 without clobbering READ.
        c.note_after_copy_tex_to_tex();
        assert!(!c.need_framebuffer(0));
        assert!(c.need_read_framebuffer(7));
        assert!(c.need_draw_framebuffer(7));
        c.note_after_present(true);
        assert_eq!(c.read_framebuffer, Some(7));
        assert_eq!(c.draw_framebuffer, Some(0));

        // Resize / reconfigure invalidates both targets; context loss reset_all clears both.
        c.invalidate_framebuffers();
        assert_eq!(c.read_framebuffer, None);
        assert_eq!(c.draw_framebuffer, None);
        assert!(c.need_framebuffer(12));
        c.reset_all();
        assert!(c.need_framebuffer(12));
    }
}
