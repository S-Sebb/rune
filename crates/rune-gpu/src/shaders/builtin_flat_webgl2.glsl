#version 300 es
precision highp float;
precision highp int;
struct Globals {
vec2 viewport;
vec2 pad;
vec4 flags;
};
struct CompactGlyphStyle {
vec4 fill;
vec4 clip;
uvec4 fade;
vec4 gamma_and_pad;
};
struct CompactStyleBlock {
CompactGlyphStyle styles[64];
};
struct SpatialNode {
vec2 offset;
float opacity;
uint sp_meta;
vec4 clip;
uvec4 fade;
};
struct SpatialTable {
SpatialNode nodes[256];
};
struct In {
uint vi;
vec4 rect;
uvec2 uv_origin;
uint style_index;
};
struct Out {
vec4 pos;
vec4 rect_uv;
vec4 fill;
vec4 clip;
float gamma;
};
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_1_fs;
layout(std140) uniform type_2_block_1Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in float _vs2fs_location3;
layout(location = 0) out vec4 _fs2p_location0;
float compact_hard_clip_alpha(vec2 screen, vec4 clip) {
bool local_4 = false;
if ((clip.z > clip.x)) {
local_4 = (clip.w > clip.y);
} else {
local_4 = false;
}
bool _e11 = local_4;
if (_e11) {
vec4 hard = vec4((screen - clip.xy), (clip.zw - screen));
return (((clamp((hard.x + 0.5), 0.0, 1.0) * clamp((hard.y + 0.5), 0.0, 1.0)) * clamp((hard.z + 0.5), 0.0, 1.0)) * clamp((hard.w + 0.5), 0.0, 1.0));
}
return 0.0;
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3);
float cov_g = 0.0;
bool local_3 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen_1 = (i_1.pos.xy + _e4.xy);
ivec2 texel = ivec2((i_1.rect_uv.zw + floor((screen_1 - i_1.rect_uv.xy))));
vec4 _e17 = texelFetch(_group_0_binding_1_fs, texel, 0);
float cov = _e17.x;
cov_g = cov;
if ((i_1.gamma != 1.0)) {
cov_g = pow(cov, i_1.gamma);
}
float _e26 = cov_g;
vec4 col = (i_1.fill * _e26);
float _e29 = compact_hard_clip_alpha(screen_1, i_1.clip);
vec4 source = (col * _e29);
float _e34 = _group_0_binding_0_fs.flags.y;
if ((_e34 > 0.5)) {
float _e41 = _group_0_binding_3_fs.z;
local_3 = (_e41 == 0.0);
} else {
local_3 = false;
}
bool _e45 = local_3;
if (_e45) {
_fs2p_location0 = (roundEven((clamp(source, vec4(0.0), vec4(1.0)) * 255.0)) / vec4(255.0));
return;
}
_fs2p_location0 = source;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Globals {
vec2 viewport;
vec2 pad;
vec4 flags;
};
struct CompactGlyphStyle {
vec4 fill;
vec4 clip;
uvec4 fade;
vec4 gamma_and_pad;
};
struct CompactStyleBlock {
CompactGlyphStyle styles[64];
};
struct SpatialNode {
vec2 offset;
float opacity;
uint sp_meta;
vec4 clip;
uvec4 fade;
};
struct SpatialTable {
SpatialNode nodes[256];
};
struct In {
uint vi;
vec4 rect;
uvec2 uv_origin;
uint style_index;
};
struct Out {
vec4 pos;
vec4 rect_uv;
vec4 fill;
vec4 clip;
float gamma;
};
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_2_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(std140) uniform CompactStyleBlock_block_3Vertex { CompactStyleBlock _group_1_binding_0_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in uvec2 _p2vs_location1;
layout(location = 2) in uint _p2vs_location2;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out float _vs2fs_location3;
float compact_hard_clip_alpha(vec2 screen, vec4 clip) {
bool local_4 = false;
if ((clip.z > clip.x)) {
local_4 = (clip.w > clip.y);
} else {
local_4 = false;
}
bool _e11 = local_4;
if (_e11) {
vec4 hard = vec4((screen - clip.xy), (clip.zw - screen));
return (((clamp((hard.x + 0.5), 0.0, 1.0) * clamp((hard.y + 0.5), 0.0, 1.0)) * clamp((hard.z + 0.5), 0.0, 1.0)) * clamp((hard.w + 0.5), 0.0, 1.0));
}
return 0.0;
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2);
vec2 rect_xy = vec2(0.0);
vec4 eff_clip = vec4(0.0);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), 0.0);
uint style_idx = (i.style_index & 255u);
uint raw_sid = ((i.style_index >> 8u) & 65535u);
uint sid = ((raw_sid < 256u) ? raw_sid : 0u);
CompactGlyphStyle style = _group_1_binding_0_vs.styles[min(style_idx, 63u)];
rect_xy = i.rect.xy;
eff_clip = style.clip;
if ((sid != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid];
vec2 _e30 = rect_xy;
rect_xy = (_e30 + sn.offset);
vec4 shifted_clip = vec4(((abs(style.clip.x) < 1000000.0) ? (style.clip.x + sn.offset.x) : style.clip.x), ((abs(style.clip.y) < 1000000.0) ? (style.clip.y + sn.offset.y) : style.clip.y), ((abs(style.clip.z) < 1000000.0) ? (style.clip.z + sn.offset.x) : style.clip.z), ((abs(style.clip.w) < 1000000.0) ? (style.clip.w + sn.offset.y) : style.clip.w));
eff_clip = vec4(max(shifted_clip.xy, sn.clip.xy), min(shifted_clip.zw, sn.clip.zw));
if (!((sn.opacity > 0.0))) {
eff_clip = vec4(0.0);
}
}
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 _e110 = rect_xy;
lo = _e110;
vec2 _e112 = lo;
hi = (_e112 + i.rect.zw);
vec4 _e117 = eff_clip;
bool clip_finite = all(lessThan((floatBitsToUint(_e117) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e126 = lo;
vec2 _e127 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e126, _e127)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e140 = local;
if (_e140) {
float _e142 = eff_clip.z;
float _e144 = eff_clip.x;
if (!((_e142 <= _e144))) {
float _e150 = eff_clip.w;
float _e152 = eff_clip.y;
local_1 = (_e150 <= _e152);
} else {
local_1 = true;
}
bool _e155 = local_1;
if (_e155) {
vec2 _e156 = lo;
hi = _e156;
} else {
vec2 _e157 = lo;
vec4 _e158 = eff_clip;
lo = max(_e157, (_e158.xy - vec2(1.0)));
vec2 _e164 = hi;
vec4 _e165 = eff_clip;
hi = min(_e164, (_e165.zw + vec2(1.0)));
float _e172 = hi.x;
float _e174 = lo.x;
if (!((_e172 <= _e174))) {
float _e180 = hi.y;
float _e182 = lo.y;
local_2 = (_e180 <= _e182);
} else {
local_2 = true;
}
bool _e185 = local_2;
if (_e185) {
vec2 _e186 = lo;
hi = _e186;
}
}
}
vec2 _e187 = lo;
vec2 _e188 = hi;
vec2 screen_1 = mix(_e187, _e188, greaterThan(corner, vec2(0.5)));
vec2 _e195 = _group_0_binding_0_vs.viewport;
vec4 _e197 = _group_0_binding_3_vs;
float _e201 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e201 > 0.0) ? _e197.zw : _e195);
vec4 _e206 = _group_0_binding_3_vs;
vec2 local_5 = (screen_1 - _e206.xy);
o.pos = vec4((((local_5.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_5.y / size_px.y) * 2.0)), 0.0, 1.0);
vec2 _e229 = rect_xy;
o.rect_uv = vec4(_e229, vec2(i.uv_origin));
o.fill = style.fill;
vec4 _e236 = eff_clip;
o.clip = _e236;
o.gamma = style.gamma_and_pad.x;
Out _e240 = o;
gl_Position = _e240.pos;
_vs2fs_location0 = _e240.rect_uv;
_vs2fs_location1 = _e240.fill;
_vs2fs_location2 = _e240.clip;
_vs2fs_location3 = _e240.gamma;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Globals {
vec2 viewport;
vec2 pad;
vec4 flags;
};
struct SpatialNode {
vec2 offset;
float opacity;
uint sp_meta;
vec4 clip;
uvec4 fade;
};
struct SpatialTable {
SpatialNode nodes[256];
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 center_half;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 clip;
};
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
layout(std140) uniform type_2_block_1Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
layout(location = 0) out vec4 _fs2p_location0;
float sd_rounded_fast(vec2 p, vec2 half_, vec4 radii) {
float r = 0.0;
r = radii.x;
if ((p.x > 0.0)) {
r = ((p.y > 0.0) ? radii.z : radii.y);
} else {
r = ((p.y > 0.0) ? radii.w : radii.x);
}
float _e22 = r;
vec2 q = ((abs(p) - half_) + vec2(_e22));
float _e35 = r;
return ((min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0)))) - _e35);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5);
float clip_a = 0.0;
bool local_5 = false;
vec4 col = vec4(0.0);
bool local_6 = false;
bool local_7 = false;
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
if ((i_1.clip.z > i_1.clip.x)) {
local_5 = (i_1.clip.w > i_1.clip.y);
} else {
local_5 = false;
}
bool _e22 = local_5;
if (_e22) {
vec4 hard = vec4((screen - i_1.clip.xy), (i_1.clip.zw - screen));
clip_a = (((clamp((hard.x + 0.5), 0.0, 1.0) * clamp((hard.y + 0.5), 0.0, 1.0)) * clamp((hard.z + 0.5), 0.0, 1.0)) * clamp((hard.w + 0.5), 0.0, 1.0));
}
float _e57 = clip_a;
if ((_e57 <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
float _e68 = sd_rounded_fast((screen - i_1.center_half.xy), i_1.center_half.zw, i_1.radii);
float soft2_ = i_1.params.z;
float bw = i_1.params.x;
if ((bw > 0.0)) {
float cov = clamp((0.5 - (_e68 / soft2_)), 0.0, 1.0);
float ring = max((cov - clamp((0.5 - ((_e68 + bw) / soft2_)), 0.0, 1.0)), 0.0);
float hide = clamp((i_1.border.w / i_1.params.w), 0.0, 1.0);
if ((i_1.params.y > 0.5)) {
local_6 = (hide > 0.999);
} else {
local_6 = false;
}
bool _e111 = local_6;
float under = clamp((0.5 - ((_e68 + (_e111 ? (bw * 0.5) : 0.0)) / soft2_)), 0.0, 1.0);
col = ((i_1.border * ring) + (i_1.fill * (under * (1.0 - (hide * ring)))));
} else {
col = (i_1.fill * clamp((0.5 - (_e68 / soft2_)), 0.0, 1.0));
}
vec4 _e138 = col;
float _e139 = clip_a;
vec4 source = (_e138 * _e139);
float _e144 = _group_0_binding_0_fs.flags.y;
if ((_e144 > 0.5)) {
float _e151 = _group_0_binding_3_fs.z;
local_7 = (_e151 == 0.0);
} else {
local_7 = false;
}
bool _e155 = local_7;
if (_e155) {
local_8 = (bw == 0.0);
} else {
local_8 = false;
}
bool _e161 = local_8;
if (_e161) {
local_9 = (i_1.fill.w > 0.0);
} else {
local_9 = false;
}
bool _e169 = local_9;
if (_e169) {
local_10 = (i_1.fill.w < 1.0);
} else {
local_10 = false;
}
bool _e177 = local_10;
if (_e177) {
_fs2p_location0 = (roundEven((clamp(source, vec4(0.0), vec4(1.0)) * 255.0)) / vec4(255.0));
return;
}
_fs2p_location0 = source;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Globals {
vec2 viewport;
vec2 pad;
vec4 flags;
};
struct SpatialNode {
vec2 offset;
float opacity;
uint sp_meta;
vec4 clip;
uvec4 fade;
};
struct SpatialTable {
SpatialNode nodes[256];
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 center_half;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 clip;
};
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_2_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
float sd_rounded_fast(vec2 p, vec2 half_, vec4 radii) {
float r = 0.0;
r = radii.x;
if ((p.x > 0.0)) {
r = ((p.y > 0.0) ? radii.z : radii.y);
} else {
r = ((p.y > 0.0) ? radii.w : radii.x);
}
float _e22 = r;
vec2 q = ((abs(p) - half_) + vec2(_e22));
float _e35 = r;
return ((min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0)))) - _e35);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6);
bool local = false;
bool local_1 = false;
vec2 rect_xy = vec2(0.0);
vec4 eff_clip = vec4(0.0);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_2 = false;
bool local_3 = false;
bool local_4 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
uint pb = floatBitsToUint(i.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local = ((pb & 1048560u) != 0u);
} else {
local = false;
}
bool has_sp = local;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_1 = (raw_sid < 256u);
} else {
local_1 = false;
}
bool _e35 = local_1;
uint sid = (_e35 ? raw_sid : 0u);
rect_xy = i.rect.xy;
eff_clip = i.clip;
if ((sid != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid];
vec2 _e48 = rect_xy;
rect_xy = (_e48 + sn.offset);
vec4 shifted_clip = vec4(((abs(i.clip.x) < 1000000.0) ? (i.clip.x + sn.offset.x) : i.clip.x), ((abs(i.clip.y) < 1000000.0) ? (i.clip.y + sn.offset.y) : i.clip.y), ((abs(i.clip.z) < 1000000.0) ? (i.clip.z + sn.offset.x) : i.clip.z), ((abs(i.clip.w) < 1000000.0) ? (i.clip.w + sn.offset.y) : i.clip.w));
eff_clip = vec4(max(shifted_clip.xy, sn.clip.xy), min(shifted_clip.zw, sn.clip.zw));
if (!((sn.opacity > 0.0))) {
eff_clip = vec4(0.0);
}
}
float grow = (1.0 + (i.params.z * 2.0));
vec2 _e125 = rect_xy;
lo = (_e125 - vec2(grow));
vec2 _e129 = lo;
hi = (_e129 + (i.rect.zw + vec2((2.0 * grow))));
if ((i.uv.z < 0.0)) {
vec2 _e142 = lo;
vec2 _e143 = rect_xy;
lo = max(_e142, (_e143 + i.uv.xy));
vec2 _e148 = hi;
vec2 _e149 = rect_xy;
vec2 _e158 = lo;
hi = max(min(_e148, (_e149 + vec2(-(i.uv.z), i.uv.w))), _e158);
}
vec4 _e160 = eff_clip;
bool clip_finite = all(lessThan((floatBitsToUint(_e160) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e169 = lo;
vec2 _e170 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e169, _e170)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local_2 = quad_finite;
} else {
local_2 = false;
}
bool _e183 = local_2;
if (_e183) {
float _e185 = eff_clip.z;
float _e187 = eff_clip.x;
if (!((_e185 <= _e187))) {
float _e193 = eff_clip.w;
float _e195 = eff_clip.y;
local_3 = (_e193 <= _e195);
} else {
local_3 = true;
}
bool _e198 = local_3;
if (_e198) {
vec2 _e199 = lo;
hi = _e199;
} else {
vec2 _e200 = lo;
vec4 _e201 = eff_clip;
lo = max(_e200, (_e201.xy - vec2(1.0)));
vec2 _e207 = hi;
vec4 _e208 = eff_clip;
hi = min(_e207, (_e208.zw + vec2(1.0)));
float _e215 = hi.x;
float _e217 = lo.x;
if (!((_e215 <= _e217))) {
float _e223 = hi.y;
float _e225 = lo.y;
local_4 = (_e223 <= _e225);
} else {
local_4 = true;
}
bool _e228 = local_4;
if (_e228) {
vec2 _e229 = lo;
hi = _e229;
}
}
}
vec2 _e230 = lo;
vec2 _e231 = hi;
vec2 screen = mix(_e230, _e231, greaterThan(corner, vec2(0.5)));
vec2 _e238 = _group_0_binding_0_vs.viewport;
vec4 _e240 = _group_0_binding_3_vs;
float _e244 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e244 > 0.0) ? _e240.zw : _e238);
vec4 _e249 = _group_0_binding_3_vs;
vec2 local_11 = (screen - _e249.xy);
vec2 half_1 = (i.rect.zw * 0.5);
float shrink = (any(notEqual(i.radii, vec4(0.0))) ? 1.0 : 0.0);
o.pos = vec4((((local_11.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_11.y / size_px.y) * 2.0)), 0.0, 1.0);
vec2 _e284 = rect_xy;
o.center_half = vec4((_e284 + half_1), half_1);
o.radii = min(i.radii, vec4(min(half_1.x, half_1.y)));
o.fill = i.fill;
o.border = i.border;
o.params = vec4(i.params.x, shrink, (max(i.params.z, 0.5) * 2.0), clamp(i.params.w, 1e-6, 1.0));
vec4 _e314 = eff_clip;
o.clip = _e314;
Out _e315 = o;
gl_Position = _e315.pos;
_vs2fs_location0 = _e315.center_half;
_vs2fs_location1 = _e315.radii;
_vs2fs_location2 = _e315.fill;
_vs2fs_location3 = _e315.border;
_vs2fs_location4 = _e315.params;
_vs2fs_location5 = _e315.clip;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct VsOut {
vec4 pos;
vec2 uv;
};
uniform highp sampler2D _group_0_binding_0_fs;
smooth in vec2 _vs2fs_location0;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
VsOut in_ = VsOut(gl_FragCoord, _vs2fs_location0);
vec4 _e5 = textureLod(_group_0_binding_0_fs, vec2(in_.uv), 0.0);
_fs2p_location0 = _e5;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct VsOut {
vec4 pos;
vec2 uv;
};
smooth out vec2 _vs2fs_location0;
void main() {
uint idx = uint(gl_VertexID);
VsOut out_ = VsOut(vec4(0.0), vec2(0.0));
float x = (float(((idx & 1u) << 2u)) - 1.0);
float y = (float(((idx & 2u) << 1u)) - 1.0);
out_.pos = vec4(x, y, 0.0, 1.0);
out_.uv = vec2(((x * 0.5) + 0.5), (0.5 - (y * 0.5)));
VsOut _e30 = out_;
gl_Position = _e30.pos;
_vs2fs_location0 = _e30.uv;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
