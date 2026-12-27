#version 300 es
precision highp float;
precision highp int;
struct Globals {
vec2 viewport;
vec2 pad;
vec4 flags;
};
struct MotionBlurUniforms {
vec4 pivot_offset;
vec4 linear;
vec4 bounds_meta;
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform MotionBlurUniforms_block_2Fragment { MotionBlurUniforms _group_1_binding_0_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in uvec4 _vs2fs_location6;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p_2, vec2 half_, float r) {
bool local_4 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_2));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_4 = (v_1.y <= 0.0);
} else {
local_4 = true;
}
bool _e19 = local_4;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_3, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_3.x > 0.0)) {
r_1 = ((p_3.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_3.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_3, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_3) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_4, vec2 half_2, vec4 radii_1, float slant) {
bool local_5 = false;
if (!((slant == 0.0))) {
local_5 = (half_2.y <= 0.0);
} else {
local_5 = true;
}
bool _e13 = local_5;
if (_e13) {
float _e14 = sd_rounded(p_4, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_4.x + (t_1 * p_4.y)) * c_4), p_4.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k_1 = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k_1;
k_1 = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k_1;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k_1;
float nx = ts[_e27];
uint _e29 = k_1;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_1 = (nx - _e32);
if ((span_1 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_1));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_5, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_6 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_6 = (c.w > c.y);
} else {
local_6 = false;
}
bool _e13 = local_6;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_5 - c.xy), (c.zw - p_5));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_5 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_6, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_6, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_2, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_2 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_10 = (2 * n);
m_1 = (k_2 % p_10);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_10);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_10 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_2, 0), (n - 1));
}
float hole_alpha(vec2 p_7, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_7 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float mb_hole_alpha(vec2 p_8, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_8 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 mb_texel(ivec2 t, vec2 size, bool clamp_unit) {
bool local_7 = false;
if (!(any(lessThan(t, ivec2(0))))) {
local_7 = any(greaterThanEqual(t, ivec2(size)));
} else {
local_7 = true;
}
bool _e14 = local_7;
if (_e14) {
return vec4(0.0);
}
vec4 c_5 = texelFetch(_group_0_binding_2_fs, t, 0);
return (clamp_unit ? clamp(c_5, vec4(0.0), vec4(1.0)) : c_5);
}
vec4 mb_sample(vec2 p_9, vec2 span, bool clamp_unit_1) {
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
if (!((p_9.x <= -0.5))) {
local_8 = (p_9.y <= -0.5);
} else {
local_8 = true;
}
bool _e13 = local_8;
if (!(_e13)) {
local_9 = (p_9.x >= (span.x + 0.5));
} else {
local_9 = true;
}
bool _e23 = local_9;
if (!(_e23)) {
local_10 = (p_9.y >= (span.y + 0.5));
} else {
local_10 = true;
}
bool _e33 = local_10;
if (_e33) {
return vec4(0.0);
}
vec2 local_11 = (p_9 - vec2(0.5));
vec2 base = floor(local_11);
vec2 f_1 = (local_11 - base);
ivec2 t0_ = ivec2(base);
vec4 _e42 = mb_texel(t0_, span, clamp_unit_1);
vec4 _e47 = mb_texel((t0_ + ivec2(1, 0)), span, clamp_unit_1);
vec4 _e54 = mb_texel((t0_ + ivec2(0, 1)), span, clamp_unit_1);
vec4 _e59 = mb_texel((t0_ + ivec2(1, 1)), span, clamp_unit_1);
return mix(mix(_e42, _e47, f_1.x), mix(_e54, _e59, f_1.x), f_1.y);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6);
vec2 v = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
bool local_3 = false;
vec4 color = vec4(0.0);
vec2 p = vec2(0.0);
vec4 acc = vec4(0.0);
float wsum = 0.0;
uint k = 0u;
vec2 p_1 = vec2(0.0);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
vec4 _e13 = _group_0_binding_0_fs.flags;
float _e15 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e13.zw);
float _e18 = mb_hole_alpha(screen, i_1.radii);
float mask_a = ((i_1.fill.w * _e15) * _e18);
if ((mask_a <= 0.0)) {
discard;
}
vec4 _e24 = _group_1_binding_0_fs.pivot_offset;
vec2 q_2 = (screen - _e24.xy);
vec4 _e29 = _group_1_binding_0_fs.pivot_offset;
float _e34 = _group_1_binding_0_fs.linear.x;
float _e40 = _group_1_binding_0_fs.linear.y;
float _e47 = _group_1_binding_0_fs.linear.z;
float _e53 = _group_1_binding_0_fs.linear.w;
v = (_e29.zw + vec2(((_e34 * q_2.x) + (_e40 * q_2.y)), ((_e47 * q_2.x) + (_e53 * q_2.y))));
float max_r = _group_1_binding_0_fs.bounds_meta.z;
vec2 _e64 = v;
float raw_len = length(_e64);
float clamped_len = min(raw_len, max_r);
if ((raw_len > max_r)) {
local = (raw_len > 1e-6);
} else {
local = false;
}
bool _e73 = local;
if (_e73) {
vec2 _e74 = v;
v = (_e74 * (max_r / raw_len));
}
if ((i_1.uv.z > 0.0)) {
local_1 = (i_1.uv.w > 0.0);
} else {
local_1 = false;
}
bool _e88 = local_1;
if (_e88) {
local_2 = (i_1.rect.z > 0.0);
} else {
local_2 = false;
}
bool _e96 = local_2;
if (_e96) {
local_3 = (i_1.rect.w > 0.0);
} else {
local_3 = false;
}
bool scaled = local_3;
vec2 span_2 = (scaled ? i_1.uv.zw : i_1.rect.zw);
bool additive = (i_1.params.x == 1.0);
if ((clamped_len < 0.25)) {
p = (screen - i_1.rect.xy);
if (scaled) {
vec2 _e123 = p;
p = ((_e123 * span_2) / i_1.rect.zw);
}
vec2 _e128 = p;
vec4 _e129 = mb_sample(_e128, span_2, additive);
color = _e129;
} else {
uint count = min(max(uint(ceil(clamped_len)), 3u), 64u);
float _e138 = _group_1_binding_0_fs.bounds_meta.w;
bool smooth_win = (_e138 > 0.5);
float inv_n = (1.0 / float(count));
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e191 = k;
k = (_e191 + 1u);
}
loop_init_3 = false;
uint _e151 = k;
if ((_e151 < 64u)) {
} else {
break;
}
{
uint _e154 = k;
if ((_e154 >= count)) {
break;
}
uint _e156 = k;
float t_2 = (((float(_e156) + 0.5) * inv_n) - 0.5);
vec2 _e163 = v;
vec2 sample_screen = (screen - (t_2 * _e163));
p_1 = (sample_screen - i_1.rect.xy);
if (scaled) {
vec2 _e170 = p_1;
p_1 = ((_e170 * span_2) / i_1.rect.zw);
}
vec2 _e175 = p_1;
vec4 _e176 = mb_sample(_e175, span_2, additive);
float w_2 = (smooth_win ? (0.5 * (1.0 + cos((6.2831855 * t_2)))) : 1.0);
vec4 _e186 = acc;
acc = (_e186 + (_e176 * w_2));
float _e189 = wsum;
wsum = (_e189 + w_2);
}
}
vec4 _e194 = acc;
float _e195 = wsum;
color = (_e194 / vec4(max(_e195, 0.0001)));
}
vec4 _e200 = color;
_fs2p_location0 = (_e200 * mask_a);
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
struct MotionBlurUniforms {
vec4 pivot_offset;
vec4 linear;
vec4 bounds_meta;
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform MotionBlurUniforms_block_2Vertex { MotionBlurUniforms _group_1_binding_0_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out uvec4 _vs2fs_location6;
float sd_continuous(vec2 p_2, vec2 half_, float r) {
bool local_4 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_2));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_4 = (v_1.y <= 0.0);
} else {
local_4 = true;
}
bool _e19 = local_4;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_3, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_3.x > 0.0)) {
r_1 = ((p_3.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_3.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_3, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_3) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_4, vec2 half_2, vec4 radii_1, float slant) {
bool local_5 = false;
if (!((slant == 0.0))) {
local_5 = (half_2.y <= 0.0);
} else {
local_5 = true;
}
bool _e13 = local_5;
if (_e13) {
float _e14 = sd_rounded(p_4, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_4.x + (t_1 * p_4.y)) * c_4), p_4.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k_1 = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k_1;
k_1 = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k_1;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k_1;
float nx = ts[_e27];
uint _e29 = k_1;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_1 = (nx - _e32);
if ((span_1 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_1));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_5, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_6 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_6 = (c.w > c.y);
} else {
local_6 = false;
}
bool _e13 = local_6;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_5 - c.xy), (c.zw - p_5));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_5 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_6, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_6, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_2, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_2 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_10 = (2 * n);
m_1 = (k_2 % p_10);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_10);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_10 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_2, 0), (n - 1));
}
float hole_alpha(vec2 p_7, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_7 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float mb_hole_alpha(vec2 p_8, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_8 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec4 _e12 = _group_1_binding_0_vs.bounds_meta;
vec2 pad = (_e12.xy + vec2(1.0));
vec2 lo_1 = (i.rect.xy - pad);
vec2 hi_1 = ((i.rect.xy + i.rect.zw) + pad);
vec2 screen = mix(lo_1, hi_1, greaterThan(corner, vec2(0.5)));
vec2 _e32 = _group_0_binding_0_vs.viewport;
vec4 _e34 = _group_0_binding_3_vs;
float _e38 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e38 > 0.0) ? _e34.zw : _e32);
vec4 _e43 = _group_0_binding_3_vs;
vec2 local_11 = (screen - _e43.xy);
o.pos = vec4((((local_11.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_11.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
Out _e79 = o;
gl_Position = _e79.pos;
_vs2fs_location0 = _e79.rect;
_vs2fs_location1 = _e79.radii;
_vs2fs_location2 = _e79.fill;
_vs2fs_location3 = _e79.params;
_vs2fs_location4 = _e79.uv;
_vs2fs_location5 = _e79.clip;
_vs2fs_location6 = _e79.fade;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct ScrollFadeBlurUniforms {
vec4 edge_dir;
vec4 curve_origin;
vec4 valid_bounds;
vec4 pass_axis;
};
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform ScrollFadeBlurUniforms_block_0Fragment { ScrollFadeBlurUniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 sample_clamped(vec2 p_1, vec4 vb) {
vec2 clamped = clamp(p_1, vb.xy, vb.zw);
vec2 dims = vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy));
vec4 _e12 = textureLod(_group_0_binding_0_fs, vec2((clamped / dims)), 0.0);
return _e12;
}
vec4 progressive_gaussian_1d(vec2 p_2, vec2 axis, float sigma, vec4 vb_1) {
vec4 acc = vec4(0.0);
float wsum = 1.0;
uint k = 0u;
float w1_ = 0.0;
if ((sigma <= 0.05)) {
vec4 _e6 = sample_clamped(p_2, vb_1);
return _e6;
}
float radius = ceil((3.0 * sigma));
float step_ = max(1.0, (radius / 96.0));
float inv_2s2_ = (0.5 / (sigma * sigma));
vec4 _e17 = sample_clamped(p_2, vb_1);
acc = _e17;
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e67 = k;
k = (_e67 + 1u);
}
loop_init = false;
uint _e23 = k;
if ((_e23 < 48u)) {
} else {
break;
}
{
uint _e26 = k;
float o0_ = (((float(_e26) * 2.0) + 1.0) * step_);
if ((o0_ > radius)) {
break;
}
float w0_ = exp((-((o0_ * o0_)) * inv_2s2_));
float o1_ = (o0_ + step_);
w1_ = 0.0;
if ((o1_ <= radius)) {
w1_ = exp((-((o1_ * o1_)) * inv_2s2_));
}
float _e46 = w1_;
float w = (w0_ + _e46);
float _e48 = w1_;
float off = (o0_ + (step_ * (_e48 / max(w, 1e-8))));
vec2 d = (axis * off);
vec4 _e55 = acc;
vec4 _e57 = sample_clamped((p_2 + d), vb_1);
vec4 _e59 = sample_clamped((p_2 - d), vb_1);
acc = (_e55 + ((_e57 + _e59) * w));
float _e63 = wsum;
wsum = (_e63 + (2.0 * w));
}
}
vec4 _e70 = acc;
float _e71 = wsum;
return (_e70 / vec4(_e71));
}
void main() {
vec4 p = gl_FragCoord;
vec4 _e4 = _group_0_binding_2_fs.pass_axis;
vec2 screen = (p.xy + _e4.xy);
vec4 _e9 = _group_0_binding_2_fs.edge_dir;
vec4 _e14 = _group_0_binding_2_fs.edge_dir;
float dist_inward = dot((screen - _e9.xy), _e14.zw);
float _e20 = _group_0_binding_2_fs.curve_origin.x;
float d_1 = clamp((1.0 - (dist_inward / max(_e20, 0.0001))), 0.0, 1.0);
float _e32 = _group_0_binding_2_fs.curve_origin.y;
float sigma_1 = ((_e32 * d_1) * d_1);
vec4 _e37 = _group_0_binding_2_fs.curve_origin;
vec2 src_p = (screen - _e37.zw);
vec4 _e42 = _group_0_binding_2_fs.pass_axis;
vec4 _e46 = _group_0_binding_2_fs.valid_bounds;
vec4 _e47 = progressive_gaussian_1d(src_p, _e42.zw, sigma_1, _e46);
_fs2p_location0 = _e47;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct ScrollFadeBlurUniforms {
vec4 edge_dir;
vec4 curve_origin;
vec4 valid_bounds;
vec4 pass_axis;
};
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct BlurAtlasUniform {
vec4 config;
};
struct In {
uint vi;
vec4 dst_rect;
vec4 src_rect;
vec4 taps0_;
vec4 taps1_;
vec4 taps2_;
};
struct Out {
vec4 pos;
vec4 dst_rect;
vec4 src_rect;
vec4 taps0_;
vec4 taps1_;
vec4 taps2_;
};
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform BlurAtlasUniform_block_0Fragment { BlurAtlasUniform _group_0_binding_2_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
layout(location = 0) out vec4 _fs2p_location0;
vec4 load_tile_clamped(ivec2 coord, ivec2 src_origin, ivec2 src_size) {
bool local = false;
if (!(any(lessThan(coord, ivec2(0))))) {
local = any(greaterThanEqual(coord, src_size));
} else {
local = true;
}
bool _e13 = local;
if (_e13) {
return vec4(0.0);
}
vec4 _e19 = texelFetch(_group_0_binding_0_fs, (src_origin + coord), 0);
return clamp(_e19, vec4(0.0), vec4(1.0));
}
vec4 sample_tile(vec2 p, vec2 lo, vec2 size, vec2 inv_dim, bool additive) {
vec2 local_1 = (p - lo);
if (additive) {
ivec2 src_origin_1 = ivec2((lo + vec2(0.5)));
ivec2 src_size_1 = ivec2((size + vec2(0.5)));
vec2 q = (local_1 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 frac = (q - vec2(base));
vec4 _e21 = load_tile_clamped(base, src_origin_1, src_size_1);
vec4 _e26 = load_tile_clamped((base + ivec2(1, 0)), src_origin_1, src_size_1);
vec4 _e31 = load_tile_clamped((base + ivec2(0, 1)), src_origin_1, src_size_1);
vec4 _e36 = load_tile_clamped((base + ivec2(1, 1)), src_origin_1, src_size_1);
return mix(mix(_e21, _e26, frac.x), mix(_e31, _e36, frac.x), frac.y);
}
vec2 edge = (clamp((local_1 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((size + vec2(0.5)) - local_1), vec2(0.0), vec2(1.0)));
vec2 hi_center = max((size - vec2(0.5)), vec2(0.5));
vec2 clamped = (lo + clamp(local_1, vec2(0.5), hi_center));
vec4 _e75 = textureLod(_group_0_binding_0_fs, vec2((clamped * inv_dim)), 0.0);
return (_e75 * (edge.x * edge.y));
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4);
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 tex = vec4(0.0);
vec4 color = vec4(0.0);
int x_1 = 1;
float b = 0.0;
vec4 color_1 = vec4(0.0);
float _e4 = _group_0_binding_2_fs.config.z;
uint mode = uint((_e4 + 0.5));
if ((mode == 2u)) {
bool additive_1 = (i_1.taps2_.w > 0.5);
vec2 scale = (i_1.src_rect.zw / i_1.dst_rect.zw);
vec2 dst_local = (i_1.pos.xy - i_1.dst_rect.xy);
vec2 lo_1 = ((dst_local - vec2(0.5)) * scale);
vec2 hi = ((dst_local + vec2(0.5)) * scale);
ivec2 src_origin_2 = ivec2((i_1.src_rect.xy + vec2(0.5)));
ivec2 src_size_2 = ivec2((i_1.src_rect.zw + vec2(0.5)));
int x0_ = max(0, int(floor(lo_1.x)));
int x1_ = min(src_size_2.x, int(ceil(hi.x)));
int y0_ = max(0, int(floor(lo_1.y)));
int y1_ = min(src_size_2.y, int(ceil(hi.y)));
y = y0_;
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e121 = y;
y = (_e121 + 1);
}
loop_init = false;
int _e68 = y;
if ((_e68 < y1_)) {
} else {
break;
}
{
int _e71 = y;
int _e77 = y;
float wy = max(0.0, (min(hi.y, float((_e71 + 1))) - max(lo_1.y, float(_e77))));
x = x0_;
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e118 = x;
x = (_e118 + 1);
}
loop_init_1 = false;
int _e84 = x;
if ((_e84 < x1_)) {
} else {
break;
}
{
int _e87 = x;
int _e93 = x;
float wx = max(0.0, (min(hi.x, float((_e87 + 1))) - max(lo_1.x, float(_e93))));
int _e100 = x;
int _e101 = y;
vec4 _e105 = texelFetch(_group_0_binding_0_fs, (src_origin_2 + ivec2(_e100, _e101)), 0);
tex = _e105;
if (additive_1) {
vec4 _e107 = tex;
tex = clamp(_e107, vec4(0.0), vec4(1.0));
}
vec4 _e113 = sum;
vec4 _e114 = tex;
sum = (_e113 + (_e114 * (wx * wy)));
}
}
}
}
vec4 _e124 = sum;
_fs2p_location0 = (_e124 / vec4((scale.x * scale.y)));
return;
}
vec2 inv_dim_1 = (vec2(1.0) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
if ((mode == 3u)) {
vec2 dst_local_1 = (i_1.pos.xy - i_1.dst_rect.xy);
vec2 src_p = (i_1.src_rect.xy + (dst_local_1 * (i_1.src_rect.zw / i_1.dst_rect.zw)));
vec4 _e157 = sample_tile(src_p, i_1.src_rect.xy, i_1.src_rect.zw, inv_dim_1, false);
_fs2p_location0 = _e157;
return;
}
bool additive_2 = (abs(i_1.taps2_.w) >= 50.0);
float raw_meta = (additive_2 ? (i_1.taps2_.w - (sign(i_1.taps2_.w) * 100.0)) : i_1.taps2_.w);
vec2 lo_2 = i_1.src_rect.xy;
vec2 size_1 = i_1.src_rect.zw;
vec2 axis = ((mode == 1u) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec2 p_1 = (lo_2 + (i_1.pos.xy - i_1.dst_rect.xy));
if ((raw_meta < 0.0)) {
float inv_2sigma2_ = i_1.taps0_.x;
float inv_norm = i_1.taps0_.y;
int radius = min(int((i_1.taps0_.z + 0.5)), 48);
vec4 _e206 = sample_tile(p_1, lo_2, size_1, inv_dim_1, additive_2);
color = (_e206 * inv_norm);
while(true) {
int _e211 = x_1;
if ((_e211 > radius)) {
break;
}
int _e213 = x_1;
float xf = float(_e213);
float a = exp(((xf * xf) * inv_2sigma2_));
b = 0.0;
int _e220 = x_1;
if ((_e220 < radius)) {
float x1_1 = (xf + 1.0);
b = exp(((x1_1 * x1_1) * inv_2sigma2_));
}
float _e227 = b;
float w = (a + _e227);
if ((w > 0.0)) {
float _e231 = b;
vec2 off = (axis * (xf + (_e231 / w)));
float tap_w = (w * inv_norm);
vec4 _e236 = color;
vec4 _e238 = sample_tile((p_1 + off), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e240 = sample_tile((p_1 - off), lo_2, size_1, inv_dim_1, additive_2);
color = (_e236 + ((_e238 + _e240) * tap_w));
}
int _e244 = x_1;
x_1 = (_e244 + 2);
}
vec4 _e247 = color;
_fs2p_location0 = _e247;
return;
}
uint pairs = uint((raw_meta + 0.5));
vec4 _e251 = sample_tile(p_1, lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e251 * i_1.taps0_.x);
if ((pairs >= 1u)) {
vec2 off_1 = (axis * i_1.taps0_.y);
vec4 _e261 = color_1;
vec4 _e263 = sample_tile((p_1 + off_1), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e265 = sample_tile((p_1 - off_1), lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e261 + ((_e263 + _e265) * i_1.taps0_.z));
}
if ((pairs >= 2u)) {
vec2 off_2 = (axis * i_1.taps0_.w);
vec4 _e276 = color_1;
vec4 _e278 = sample_tile((p_1 + off_2), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e280 = sample_tile((p_1 - off_2), lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e276 + ((_e278 + _e280) * i_1.taps1_.x));
}
if ((pairs >= 3u)) {
vec2 off_3 = (axis * i_1.taps1_.y);
vec4 _e291 = color_1;
vec4 _e293 = sample_tile((p_1 + off_3), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e295 = sample_tile((p_1 - off_3), lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e291 + ((_e293 + _e295) * i_1.taps1_.z));
}
if ((pairs >= 4u)) {
vec2 off_4 = (axis * i_1.taps1_.w);
vec4 _e306 = color_1;
vec4 _e308 = sample_tile((p_1 + off_4), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e310 = sample_tile((p_1 - off_4), lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e306 + ((_e308 + _e310) * i_1.taps2_.x));
}
if ((pairs >= 5u)) {
vec2 off_5 = (axis * i_1.taps2_.y);
vec4 _e321 = color_1;
vec4 _e323 = sample_tile((p_1 + off_5), lo_2, size_1, inv_dim_1, additive_2);
vec4 _e325 = sample_tile((p_1 - off_5), lo_2, size_1, inv_dim_1, additive_2);
color_1 = (_e321 + ((_e323 + _e325) * i_1.taps2_.z));
}
vec4 _e331 = color_1;
_fs2p_location0 = _e331;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct BlurAtlasUniform {
vec4 config;
};
struct In {
uint vi;
vec4 dst_rect;
vec4 src_rect;
vec4 taps0_;
vec4 taps1_;
vec4 taps2_;
};
struct Out {
vec4 pos;
vec4 dst_rect;
vec4 src_rect;
vec4 taps0_;
vec4 taps1_;
vec4 taps2_;
};
layout(std140) uniform BlurAtlasUniform_block_0Vertex { BlurAtlasUniform _group_0_binding_2_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 p_1 = (i.dst_rect.xy + (corner * i.dst_rect.zw));
float _e20 = _group_0_binding_2_vs.config.x;
float _e30 = _group_0_binding_2_vs.config.y;
vec2 ndc = vec2((((p_1.x / _e20) * 2.0) - 1.0), (1.0 - ((p_1.y / _e30) * 2.0)));
o.pos = vec4(ndc, 0.0, 1.0);
o.dst_rect = i.dst_rect;
o.src_rect = i.src_rect;
o.taps0_ = i.taps0_;
o.taps1_ = i.taps1_;
o.taps2_ = i.taps2_;
Out _e52 = o;
gl_Position = _e52.pos;
_vs2fs_location0 = _e52.dst_rect;
_vs2fs_location1 = _e52.src_rect;
_vs2fs_location2 = _e52.taps0_;
_vs2fs_location3 = _e52.taps1_;
_vs2fs_location4 = _e52.taps2_;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 0u;
const bool ADDITIVE = false;
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Uniforms_block_0Fragment { Uniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 bounded_load(ivec2 p_1) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
vec4 _e10 = _group_0_binding_2_fs.config;
local = any(greaterThanEqual(p_1, ivec2(_e10.xy)));
} else {
local = true;
}
bool _e16 = local;
if (_e16) {
return vec4(0.0);
}
vec4 color_1 = texelFetch(_group_0_binding_0_fs, p_1, 0);
return (ADDITIVE ? clamp(color_1, vec4(0.0), vec4(1.0)) : color_1);
}
vec4 sample_zero(vec2 p_2) {
if (ADDITIVE) {
vec2 q = (p_2 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 fraction = fract(q);
vec4 _e8 = bounded_load(base);
vec4 _e13 = bounded_load((base + ivec2(1, 0)));
vec4 _e18 = bounded_load((base + ivec2(0, 1)));
vec4 _e23 = bounded_load((base + ivec2(1, 1)));
return mix(mix(_e8, _e13, fraction.x), mix(_e18, _e23, fraction.x), fraction.y);
}
vec4 _e40 = _group_0_binding_2_fs.config;
vec2 edge = (clamp((p_2 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((_e40.xy + vec2(0.5)) - p_2), vec2(0.0), vec2(1.0)));
vec4 _e54 = _group_0_binding_2_fs.config;
vec2 uv = (clamp(p_2, vec2(0.5), (_e54.xy - vec2(0.5))) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e69 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e69 * edge.x) * edge.y);
}
void main() {
vec4 p = gl_FragCoord;
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 color = vec4(0.0);
uint tap = 1u;
if (false) {
vec4 _e8 = _group_0_binding_2_fs.mapping;
vec2 lo = ((p.xy - vec2(0.5)) * _e8.xy);
vec4 _e17 = _group_0_binding_2_fs.mapping;
vec2 hi = ((p.xy + vec2(0.5)) * _e17.xy);
y = int(floor(lo.y));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e79 = y;
y = (_e79 + 1);
}
loop_init = false;
int _e27 = y;
if ((_e27 < int(ceil(hi.y)))) {
} else {
break;
}
{
int _e33 = y;
int _e39 = y;
float wy = max(0.0, (min(hi.y, float((_e33 + 1))) - max(lo.y, float(_e39))));
x = int(floor(lo.x));
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e76 = x;
x = (_e76 + 1);
}
loop_init_1 = false;
int _e49 = x;
if ((_e49 < int(ceil(hi.x)))) {
} else {
break;
}
{
int _e55 = x;
int _e61 = x;
float wx = max(0.0, (min(hi.x, float((_e55 + 1))) - max(lo.x, float(_e61))));
vec4 _e67 = sum;
int _e68 = x;
int _e69 = y;
vec4 _e71 = bounded_load(ivec2(_e68, _e69));
sum = (_e67 + ((_e71 * wx) * wy));
}
}
}
}
vec4 _e81 = sum;
float _e85 = _group_0_binding_2_fs.mapping.x;
float _e89 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = (_e81 / vec4((_e85 * _e89)));
return;
}
if (false) {
vec4 _e97 = _group_0_binding_2_fs.mapping;
vec4 _e100 = sample_zero((p.xy * _e97.xy));
_fs2p_location0 = _e100;
return;
}
float _e104 = _group_0_binding_2_fs.config.z;
vec2 axis = ((_e104 > 0.5) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e115 = sample_zero(p.xy);
float _e120 = _group_0_binding_2_fs.taps[0].y;
color = (_e115 * _e120);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e156 = tap;
tap = (_e156 + 1u);
}
loop_init_2 = false;
uint _e125 = tap;
float _e129 = _group_0_binding_2_fs.config.w;
if ((_e125 < uint(_e129))) {
} else {
break;
}
{
uint _e134 = tap;
float _e137 = _group_0_binding_2_fs.taps[_e134].x;
vec2 offset = (axis * _e137);
vec4 _e139 = color;
vec4 _e142 = sample_zero((p.xy + offset));
vec4 _e145 = sample_zero((p.xy - offset));
uint _e149 = tap;
float _e152 = _group_0_binding_2_fs.taps[_e149].y;
color = (_e139 + ((_e142 + _e145) * _e152));
}
}
vec4 _e158 = color;
_fs2p_location0 = _e158;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 0u;
const bool ADDITIVE = false;
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 2u;
const bool ADDITIVE = false;
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Uniforms_block_0Fragment { Uniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 bounded_load(ivec2 p_1) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
vec4 _e10 = _group_0_binding_2_fs.config;
local = any(greaterThanEqual(p_1, ivec2(_e10.xy)));
} else {
local = true;
}
bool _e16 = local;
if (_e16) {
return vec4(0.0);
}
vec4 color_1 = texelFetch(_group_0_binding_0_fs, p_1, 0);
return (ADDITIVE ? clamp(color_1, vec4(0.0), vec4(1.0)) : color_1);
}
vec4 sample_zero(vec2 p_2) {
if (ADDITIVE) {
vec2 q = (p_2 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 fraction = fract(q);
vec4 _e8 = bounded_load(base);
vec4 _e13 = bounded_load((base + ivec2(1, 0)));
vec4 _e18 = bounded_load((base + ivec2(0, 1)));
vec4 _e23 = bounded_load((base + ivec2(1, 1)));
return mix(mix(_e8, _e13, fraction.x), mix(_e18, _e23, fraction.x), fraction.y);
}
vec4 _e40 = _group_0_binding_2_fs.config;
vec2 edge = (clamp((p_2 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((_e40.xy + vec2(0.5)) - p_2), vec2(0.0), vec2(1.0)));
vec4 _e54 = _group_0_binding_2_fs.config;
vec2 uv = (clamp(p_2, vec2(0.5), (_e54.xy - vec2(0.5))) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e69 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e69 * edge.x) * edge.y);
}
void main() {
vec4 p = gl_FragCoord;
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 color = vec4(0.0);
uint tap = 1u;
if (true) {
vec4 _e8 = _group_0_binding_2_fs.mapping;
vec2 lo = ((p.xy - vec2(0.5)) * _e8.xy);
vec4 _e17 = _group_0_binding_2_fs.mapping;
vec2 hi = ((p.xy + vec2(0.5)) * _e17.xy);
y = int(floor(lo.y));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e79 = y;
y = (_e79 + 1);
}
loop_init = false;
int _e27 = y;
if ((_e27 < int(ceil(hi.y)))) {
} else {
break;
}
{
int _e33 = y;
int _e39 = y;
float wy = max(0.0, (min(hi.y, float((_e33 + 1))) - max(lo.y, float(_e39))));
x = int(floor(lo.x));
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e76 = x;
x = (_e76 + 1);
}
loop_init_1 = false;
int _e49 = x;
if ((_e49 < int(ceil(hi.x)))) {
} else {
break;
}
{
int _e55 = x;
int _e61 = x;
float wx = max(0.0, (min(hi.x, float((_e55 + 1))) - max(lo.x, float(_e61))));
vec4 _e67 = sum;
int _e68 = x;
int _e69 = y;
vec4 _e71 = bounded_load(ivec2(_e68, _e69));
sum = (_e67 + ((_e71 * wx) * wy));
}
}
}
}
vec4 _e81 = sum;
float _e85 = _group_0_binding_2_fs.mapping.x;
float _e89 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = (_e81 / vec4((_e85 * _e89)));
return;
}
if (false) {
vec4 _e97 = _group_0_binding_2_fs.mapping;
vec4 _e100 = sample_zero((p.xy * _e97.xy));
_fs2p_location0 = _e100;
return;
}
float _e104 = _group_0_binding_2_fs.config.z;
vec2 axis = ((_e104 > 0.5) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e115 = sample_zero(p.xy);
float _e120 = _group_0_binding_2_fs.taps[0].y;
color = (_e115 * _e120);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e156 = tap;
tap = (_e156 + 1u);
}
loop_init_2 = false;
uint _e125 = tap;
float _e129 = _group_0_binding_2_fs.config.w;
if ((_e125 < uint(_e129))) {
} else {
break;
}
{
uint _e134 = tap;
float _e137 = _group_0_binding_2_fs.taps[_e134].x;
vec2 offset = (axis * _e137);
vec4 _e139 = color;
vec4 _e142 = sample_zero((p.xy + offset));
vec4 _e145 = sample_zero((p.xy - offset));
uint _e149 = tap;
float _e152 = _group_0_binding_2_fs.taps[_e149].y;
color = (_e139 + ((_e142 + _e145) * _e152));
}
}
vec4 _e158 = color;
_fs2p_location0 = _e158;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 2u;
const bool ADDITIVE = false;
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 3u;
const bool ADDITIVE = false;
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Uniforms_block_0Fragment { Uniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 bounded_load(ivec2 p_1) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
vec4 _e10 = _group_0_binding_2_fs.config;
local = any(greaterThanEqual(p_1, ivec2(_e10.xy)));
} else {
local = true;
}
bool _e16 = local;
if (_e16) {
return vec4(0.0);
}
vec4 color_1 = texelFetch(_group_0_binding_0_fs, p_1, 0);
return (ADDITIVE ? clamp(color_1, vec4(0.0), vec4(1.0)) : color_1);
}
vec4 sample_zero(vec2 p_2) {
if (ADDITIVE) {
vec2 q = (p_2 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 fraction = fract(q);
vec4 _e8 = bounded_load(base);
vec4 _e13 = bounded_load((base + ivec2(1, 0)));
vec4 _e18 = bounded_load((base + ivec2(0, 1)));
vec4 _e23 = bounded_load((base + ivec2(1, 1)));
return mix(mix(_e8, _e13, fraction.x), mix(_e18, _e23, fraction.x), fraction.y);
}
vec4 _e40 = _group_0_binding_2_fs.config;
vec2 edge = (clamp((p_2 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((_e40.xy + vec2(0.5)) - p_2), vec2(0.0), vec2(1.0)));
vec4 _e54 = _group_0_binding_2_fs.config;
vec2 uv = (clamp(p_2, vec2(0.5), (_e54.xy - vec2(0.5))) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e69 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e69 * edge.x) * edge.y);
}
void main() {
vec4 p = gl_FragCoord;
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 color = vec4(0.0);
uint tap = 1u;
if (false) {
vec4 _e8 = _group_0_binding_2_fs.mapping;
vec2 lo = ((p.xy - vec2(0.5)) * _e8.xy);
vec4 _e17 = _group_0_binding_2_fs.mapping;
vec2 hi = ((p.xy + vec2(0.5)) * _e17.xy);
y = int(floor(lo.y));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e79 = y;
y = (_e79 + 1);
}
loop_init = false;
int _e27 = y;
if ((_e27 < int(ceil(hi.y)))) {
} else {
break;
}
{
int _e33 = y;
int _e39 = y;
float wy = max(0.0, (min(hi.y, float((_e33 + 1))) - max(lo.y, float(_e39))));
x = int(floor(lo.x));
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e76 = x;
x = (_e76 + 1);
}
loop_init_1 = false;
int _e49 = x;
if ((_e49 < int(ceil(hi.x)))) {
} else {
break;
}
{
int _e55 = x;
int _e61 = x;
float wx = max(0.0, (min(hi.x, float((_e55 + 1))) - max(lo.x, float(_e61))));
vec4 _e67 = sum;
int _e68 = x;
int _e69 = y;
vec4 _e71 = bounded_load(ivec2(_e68, _e69));
sum = (_e67 + ((_e71 * wx) * wy));
}
}
}
}
vec4 _e81 = sum;
float _e85 = _group_0_binding_2_fs.mapping.x;
float _e89 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = (_e81 / vec4((_e85 * _e89)));
return;
}
if (true) {
vec4 _e97 = _group_0_binding_2_fs.mapping;
vec4 _e100 = sample_zero((p.xy * _e97.xy));
_fs2p_location0 = _e100;
return;
}
float _e104 = _group_0_binding_2_fs.config.z;
vec2 axis = ((_e104 > 0.5) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e115 = sample_zero(p.xy);
float _e120 = _group_0_binding_2_fs.taps[0].y;
color = (_e115 * _e120);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e156 = tap;
tap = (_e156 + 1u);
}
loop_init_2 = false;
uint _e125 = tap;
float _e129 = _group_0_binding_2_fs.config.w;
if ((_e125 < uint(_e129))) {
} else {
break;
}
{
uint _e134 = tap;
float _e137 = _group_0_binding_2_fs.taps[_e134].x;
vec2 offset = (axis * _e137);
vec4 _e139 = color;
vec4 _e142 = sample_zero((p.xy + offset));
vec4 _e145 = sample_zero((p.xy - offset));
uint _e149 = tap;
float _e152 = _group_0_binding_2_fs.taps[_e149].y;
color = (_e139 + ((_e142 + _e145) * _e152));
}
}
vec4 _e158 = color;
_fs2p_location0 = _e158;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 3u;
const bool ADDITIVE = false;
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 0u;
const bool ADDITIVE = true;
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Uniforms_block_0Fragment { Uniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 bounded_load(ivec2 p_1) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
vec4 _e10 = _group_0_binding_2_fs.config;
local = any(greaterThanEqual(p_1, ivec2(_e10.xy)));
} else {
local = true;
}
bool _e16 = local;
if (_e16) {
return vec4(0.0);
}
vec4 color_1 = texelFetch(_group_0_binding_0_fs, p_1, 0);
return (ADDITIVE ? clamp(color_1, vec4(0.0), vec4(1.0)) : color_1);
}
vec4 sample_zero(vec2 p_2) {
if (ADDITIVE) {
vec2 q = (p_2 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 fraction = fract(q);
vec4 _e8 = bounded_load(base);
vec4 _e13 = bounded_load((base + ivec2(1, 0)));
vec4 _e18 = bounded_load((base + ivec2(0, 1)));
vec4 _e23 = bounded_load((base + ivec2(1, 1)));
return mix(mix(_e8, _e13, fraction.x), mix(_e18, _e23, fraction.x), fraction.y);
}
vec4 _e40 = _group_0_binding_2_fs.config;
vec2 edge = (clamp((p_2 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((_e40.xy + vec2(0.5)) - p_2), vec2(0.0), vec2(1.0)));
vec4 _e54 = _group_0_binding_2_fs.config;
vec2 uv = (clamp(p_2, vec2(0.5), (_e54.xy - vec2(0.5))) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e69 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e69 * edge.x) * edge.y);
}
void main() {
vec4 p = gl_FragCoord;
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 color = vec4(0.0);
uint tap = 1u;
if (false) {
vec4 _e8 = _group_0_binding_2_fs.mapping;
vec2 lo = ((p.xy - vec2(0.5)) * _e8.xy);
vec4 _e17 = _group_0_binding_2_fs.mapping;
vec2 hi = ((p.xy + vec2(0.5)) * _e17.xy);
y = int(floor(lo.y));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e79 = y;
y = (_e79 + 1);
}
loop_init = false;
int _e27 = y;
if ((_e27 < int(ceil(hi.y)))) {
} else {
break;
}
{
int _e33 = y;
int _e39 = y;
float wy = max(0.0, (min(hi.y, float((_e33 + 1))) - max(lo.y, float(_e39))));
x = int(floor(lo.x));
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e76 = x;
x = (_e76 + 1);
}
loop_init_1 = false;
int _e49 = x;
if ((_e49 < int(ceil(hi.x)))) {
} else {
break;
}
{
int _e55 = x;
int _e61 = x;
float wx = max(0.0, (min(hi.x, float((_e55 + 1))) - max(lo.x, float(_e61))));
vec4 _e67 = sum;
int _e68 = x;
int _e69 = y;
vec4 _e71 = bounded_load(ivec2(_e68, _e69));
sum = (_e67 + ((_e71 * wx) * wy));
}
}
}
}
vec4 _e81 = sum;
float _e85 = _group_0_binding_2_fs.mapping.x;
float _e89 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = (_e81 / vec4((_e85 * _e89)));
return;
}
if (false) {
vec4 _e97 = _group_0_binding_2_fs.mapping;
vec4 _e100 = sample_zero((p.xy * _e97.xy));
_fs2p_location0 = _e100;
return;
}
float _e104 = _group_0_binding_2_fs.config.z;
vec2 axis = ((_e104 > 0.5) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e115 = sample_zero(p.xy);
float _e120 = _group_0_binding_2_fs.taps[0].y;
color = (_e115 * _e120);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e156 = tap;
tap = (_e156 + 1u);
}
loop_init_2 = false;
uint _e125 = tap;
float _e129 = _group_0_binding_2_fs.config.w;
if ((_e125 < uint(_e129))) {
} else {
break;
}
{
uint _e134 = tap;
float _e137 = _group_0_binding_2_fs.taps[_e134].x;
vec2 offset = (axis * _e137);
vec4 _e139 = color;
vec4 _e142 = sample_zero((p.xy + offset));
vec4 _e145 = sample_zero((p.xy - offset));
uint _e149 = tap;
float _e152 = _group_0_binding_2_fs.taps[_e149].y;
color = (_e139 + ((_e142 + _e145) * _e152));
}
}
vec4 _e158 = color;
_fs2p_location0 = _e158;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 0u;
const bool ADDITIVE = true;
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 2u;
const bool ADDITIVE = true;
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Uniforms_block_0Fragment { Uniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
vec4 bounded_load(ivec2 p_1) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
vec4 _e10 = _group_0_binding_2_fs.config;
local = any(greaterThanEqual(p_1, ivec2(_e10.xy)));
} else {
local = true;
}
bool _e16 = local;
if (_e16) {
return vec4(0.0);
}
vec4 color_1 = texelFetch(_group_0_binding_0_fs, p_1, 0);
return (ADDITIVE ? clamp(color_1, vec4(0.0), vec4(1.0)) : color_1);
}
vec4 sample_zero(vec2 p_2) {
if (ADDITIVE) {
vec2 q = (p_2 - vec2(0.5));
ivec2 base = ivec2(floor(q));
vec2 fraction = fract(q);
vec4 _e8 = bounded_load(base);
vec4 _e13 = bounded_load((base + ivec2(1, 0)));
vec4 _e18 = bounded_load((base + ivec2(0, 1)));
vec4 _e23 = bounded_load((base + ivec2(1, 1)));
return mix(mix(_e8, _e13, fraction.x), mix(_e18, _e23, fraction.x), fraction.y);
}
vec4 _e40 = _group_0_binding_2_fs.config;
vec2 edge = (clamp((p_2 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((_e40.xy + vec2(0.5)) - p_2), vec2(0.0), vec2(1.0)));
vec4 _e54 = _group_0_binding_2_fs.config;
vec2 uv = (clamp(p_2, vec2(0.5), (_e54.xy - vec2(0.5))) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e69 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e69 * edge.x) * edge.y);
}
void main() {
vec4 p = gl_FragCoord;
vec4 sum = vec4(0.0);
int y = 0;
int x = 0;
vec4 color = vec4(0.0);
uint tap = 1u;
if (true) {
vec4 _e8 = _group_0_binding_2_fs.mapping;
vec2 lo = ((p.xy - vec2(0.5)) * _e8.xy);
vec4 _e17 = _group_0_binding_2_fs.mapping;
vec2 hi = ((p.xy + vec2(0.5)) * _e17.xy);
y = int(floor(lo.y));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e79 = y;
y = (_e79 + 1);
}
loop_init = false;
int _e27 = y;
if ((_e27 < int(ceil(hi.y)))) {
} else {
break;
}
{
int _e33 = y;
int _e39 = y;
float wy = max(0.0, (min(hi.y, float((_e33 + 1))) - max(lo.y, float(_e39))));
x = int(floor(lo.x));
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e76 = x;
x = (_e76 + 1);
}
loop_init_1 = false;
int _e49 = x;
if ((_e49 < int(ceil(hi.x)))) {
} else {
break;
}
{
int _e55 = x;
int _e61 = x;
float wx = max(0.0, (min(hi.x, float((_e55 + 1))) - max(lo.x, float(_e61))));
vec4 _e67 = sum;
int _e68 = x;
int _e69 = y;
vec4 _e71 = bounded_load(ivec2(_e68, _e69));
sum = (_e67 + ((_e71 * wx) * wy));
}
}
}
}
vec4 _e81 = sum;
float _e85 = _group_0_binding_2_fs.mapping.x;
float _e89 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = (_e81 / vec4((_e85 * _e89)));
return;
}
if (false) {
vec4 _e97 = _group_0_binding_2_fs.mapping;
vec4 _e100 = sample_zero((p.xy * _e97.xy));
_fs2p_location0 = _e100;
return;
}
float _e104 = _group_0_binding_2_fs.config.z;
vec2 axis = ((_e104 > 0.5) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e115 = sample_zero(p.xy);
float _e120 = _group_0_binding_2_fs.taps[0].y;
color = (_e115 * _e120);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e156 = tap;
tap = (_e156 + 1u);
}
loop_init_2 = false;
uint _e125 = tap;
float _e129 = _group_0_binding_2_fs.config.w;
if ((_e125 < uint(_e129))) {
} else {
break;
}
{
uint _e134 = tap;
float _e137 = _group_0_binding_2_fs.taps[_e134].x;
vec2 offset = (axis * _e137);
vec4 _e139 = color;
vec4 _e142 = sample_zero((p.xy + offset));
vec4 _e145 = sample_zero((p.xy - offset));
uint _e149 = tap;
float _e152 = _group_0_binding_2_fs.taps[_e149].y;
color = (_e139 + ((_e142 + _e145) * _e152));
}
}
vec4 _e158 = color;
_fs2p_location0 = _e158;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Uniforms {
vec4 config;
vec4 mapping;
vec4 taps[128];
};
const uint MODE = 2u;
const bool ADDITIVE = true;
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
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
struct InlineCutoutUniforms {
vec4 layer_clip;
uvec4 layer_fade;
uvec4 hole_meta;
vec4 holes[4];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_0_binding_6_fs;
layout(std140) uniform InlineCutoutUniforms_block_2Fragment { InlineCutoutUniforms _group_1_binding_0_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in uvec4 _vs2fs_location7;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_26 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_26 = (v.y <= 0.0);
} else {
local_26 = true;
}
bool _e19 = local_26;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_27 = false;
if (!((slant == 0.0))) {
local_27 = (half_2.y <= 0.0);
} else {
local_27 = true;
}
bool _e13 = local_27;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_7 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_7), p_2.y), vec2((hx * c_7), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_2 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_2;
}
return ((x_2 * x_2) * (3.0 - (2.0 * x_2)));
}
float ramp_stops(float d_2, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_2 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_2 >= w_1)) {
return 1.0;
}
if ((d_2 <= 0.0)) {
return 0.0;
}
float x_3 = (d_2 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_3 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_3 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_28 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_28 = (c_1.w > c_1.y);
} else {
local_28 = false;
}
bool _e13 = local_28;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c_1.xy), (c_1.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_2 = uint((stops.x + 0.5));
uint hi_2 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_2 & 255u)), float(((lo_2 >> 16u) & 255u)), float(((hi_2 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_2 >> 8u) & 255u)), float((hi_2 & 255u)), float(((hi_2 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c_1.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_3) {
return vec3(((1.2249402 * c_3.x) - (0.22494018 * c_3.y)), ((-0.042056955 * c_3.x) + (1.042057 * c_3.y)), (((-0.019637555 * c_3.x) - (0.07863605 * c_3.y)) + (1.0982736 * c_3.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_4) {
return vec3((((1.660491 * c_4.x) - (0.5876411 * c_4.y)) - (0.07284986 * c_4.z)), (((-0.12455048 * c_4.x) + (1.1328999 * c_4.y)) - (0.008349422 * c_4.z)), (((-0.018150764 * c_4.x) - (0.1005789 * c_4.y)) + (1.1187297 * c_4.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_7 = (2 * n);
m_1 = (k_1 % p_7);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_7);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_7 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float cutout_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 cutout_border_over(vec4 fill, vec4 edge_2, float d_3, float inner_d_1, float soft, float bw, float opacity, bool shrink) {
bool local_29 = false;
float cov = clamp((0.5 - (d_3 / (soft * 2.0))), 0.0, 1.0);
float ring = max((cov - clamp((0.5 - (inner_d_1 / (soft * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_2.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_29 = (hide > 0.999);
} else {
local_29 = false;
}
bool _e42 = local_29;
float under = clamp((0.5 - ((d_3 + (_e42 ? (bw * 0.5) : 0.0)) / (soft * 2.0))), 0.0, 1.0);
return ((edge_2 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
vec3 cutout_srgb_encode(vec3 x_1) {
vec3 v_2 = clamp(x_1, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 cutout_p3_to_srgb_linear(vec3 c_5) {
return vec3(((1.2249402 * c_5.x) - (0.22494018 * c_5.y)), ((-0.042056955 * c_5.x) + (1.042057 * c_5.y)), (((-0.019637555 * c_5.x) - (0.07863605 * c_5.y)) + (1.0982736 * c_5.z)));
}
vec3 cutout_bt2020_to_srgb_linear(vec3 c_6) {
return vec3((((1.660491 * c_6.x) - (0.5876411 * c_6.y)) - (0.07284986 * c_6.z)), (((-0.12455048 * c_6.x) + (1.1328999 * c_6.y)) - (0.008349422 * c_6.z)), (((-0.018150764 * c_6.x) - (0.1005789 * c_6.y)) + (1.1187297 * c_6.z)));
}
vec4 cutout_image_texel(ivec2 t, bool premultiplied, uint gamut, bool linear) {
bool local_30 = false;
bool local_31 = false;
bool local_32 = false;
bool local_33 = false;
float _e7 = _group_0_binding_0_fs.flags.x;
if ((_e7 > 0.5)) {
if (!(premultiplied)) {
local_30 = (gamut == 0u);
} else {
local_30 = false;
}
bool _e16 = local_30;
if (_e16) {
local_31 = !(linear);
} else {
local_31 = false;
}
bool _e21 = local_31;
if (_e21) {
float _e27 = _group_0_binding_0_fs.pad.x;
local_32 = (_e27 > 0.5);
} else {
local_32 = false;
}
bool _e31 = local_32;
if (_e31) {
vec4 e_1 = texelFetch(_group_0_binding_6_fs, t, 0);
return vec4((e_1.xyz * e_1.w), e_1.w);
}
vec4 c_8 = texelFetch(_group_0_binding_2_fs, t, 0);
if ((c_8.w <= 0.0)) {
return vec4(0.0);
}
if (premultiplied) {
local_33 = (c_8.w < 1.0);
} else {
local_33 = false;
}
bool _e59 = local_33;
vec3 lin = (_e59 ? (c_8.xyz / vec3(c_8.w)) : c_8.xyz);
vec3 _e61 = cutout_p3_to_srgb_linear(lin);
vec3 _e65 = cutout_bt2020_to_srgb_linear(lin);
vec3 srgb_lin = ((gamut == 2u) ? _e65 : ((gamut == 1u) ? _e61 : lin));
vec3 _e69 = cutout_srgb_encode(srgb_lin);
return vec4((_e69 * c_8.w), c_8.w);
}
vec4 c_9 = texelFetch(_group_0_binding_2_fs, t, 0);
if (premultiplied) {
return c_9;
}
return vec4((c_9.xyz * c_9.w), c_9.w);
}
vec4 cutout_image_sample_clamped(vec2 uv_pos_1, ivec2 lo_1, ivec2 hi_1, bool plain) {
vec2 tex_dim = vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy));
vec2 lo_f = vec2(lo_1);
vec2 hi_f = vec2(hi_1);
vec2 sample_uv = (clamp((lo_f + uv_pos_1), (lo_f + vec2(0.5)), (hi_f + vec2(0.5))) / tex_dim);
if (plain) {
vec4 _e22 = textureLod(_group_0_binding_6_fs, vec2(sample_uv), 0.0);
return _e22;
}
vec4 _e26 = textureLod(_group_0_binding_2_fs, vec2(sample_uv), 0.0);
return _e26;
}
int cutout_wrap_texel(int k_2, int n_1, uint mode_1) {
int m_2 = 0;
int m_3 = 0;
if ((mode_1 == 3u)) {
m_2 = (k_2 % n_1);
int _e7 = m_2;
if ((_e7 < 0)) {
int _e10 = m_2;
m_2 = (_e10 + n_1);
}
int _e12 = m_2;
return _e12;
}
if ((mode_1 == 4u)) {
int p_8 = (2 * n_1);
m_3 = (k_2 % p_8);
int _e19 = m_3;
if ((_e19 < 0)) {
int _e22 = m_3;
m_3 = (_e22 + p_8);
}
int _e24 = m_3;
if ((_e24 >= n_1)) {
int _e28 = m_3;
return ((p_8 - 1) - _e28);
}
int _e30 = m_3;
return _e30;
}
return min(max(k_2, 0), (n_1 - 1));
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7);
float hole = 1.0;
vec4 col = vec4(0.0);
bool local_4 = false;
float d = 0.0;
bool local_5 = false;
bool local_6 = false;
float inner_d = 0.0;
bool local_7 = false;
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
vec4 c = vec4(0.0);
bool local_11 = false;
bool local_12 = false;
vec2 uv_pos = vec2(0.0);
bool local_13 = false;
bool tapped = false;
bool local_14 = false;
bool local_15 = false;
bool local_16 = false;
bool local_17 = false;
bool local_18 = false;
bool local_19 = false;
bool local_20 = false;
bool local_21 = false;
bool local_22 = false;
bool local_23 = false;
bool local_24 = false;
bool local_25 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
uint _e10 = _group_1_binding_0_fs.hole_meta.x;
uint count = min(_e10, 4u);
if ((count > 0u)) {
float _e17 = hole;
vec4 _e21 = _group_1_binding_0_fs.holes[0];
float _e22 = cutout_hole_alpha(screen, _e21);
hole = (_e17 * _e22);
}
if ((count > 1u)) {
float _e26 = hole;
vec4 _e30 = _group_1_binding_0_fs.holes[1];
float _e31 = cutout_hole_alpha(screen, _e30);
hole = (_e26 * _e31);
}
if ((count > 2u)) {
float _e35 = hole;
vec4 _e39 = _group_1_binding_0_fs.holes[2];
float _e40 = cutout_hole_alpha(screen, _e39);
hole = (_e35 * _e40);
}
if ((count > 3u)) {
float _e44 = hole;
vec4 _e48 = _group_1_binding_0_fs.holes[3];
float _e49 = cutout_hole_alpha(screen, _e48);
hole = (_e44 * _e49);
}
float _e51 = hole;
if ((_e51 <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
vec4 _e60 = _group_0_binding_0_fs.flags;
float _e62 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e60.zw);
vec4 _e65 = _group_1_binding_0_fs.layer_clip;
uvec4 _e68 = _group_1_binding_0_fs.layer_fade;
vec4 _e71 = _group_0_binding_0_fs.flags;
float _e73 = clip_alpha_stops(screen, _e65, _e68, _e71.zw);
float clip_a = (_e62 * _e73);
if ((clip_a <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
vec2 half_4 = (i_1.rect.zw * 0.5);
vec2 center = (i_1.rect.xy + half_4);
float kind = i_1.params.y;
if ((kind < 0.5)) {
if ((i_1.uv.z == 0.0)) {
local_4 = (i_1.uv.w < 0.0);
} else {
local_4 = false;
}
bool slanted = local_4;
if (slanted) {
float _e110 = sd_slanted((screen - center), half_4, i_1.radii, i_1.uv.x);
d = _e110;
} else {
float _e113 = sd_rounded((screen - center), half_4, i_1.radii);
d = _e113;
}
float soft_1 = max(i_1.params.z, 0.5);
float bw_1 = i_1.params.x;
if ((bw_1 > 0.0)) {
vec4 w_2 = i_1.uv;
if (!(slanted)) {
local_5 = (w_2.z >= 0.0);
} else {
local_5 = false;
}
bool _e130 = local_5;
if (_e130) {
local_6 = any(notEqual(w_2, vec4(0.0)));
} else {
local_6 = false;
}
bool sides = local_6;
float _e139 = d;
inner_d = (_e139 + bw_1);
if (sides) {
vec2 ih = max((half_4 - (vec2((w_2.y + w_2.w), (w_2.x + w_2.z)) * 0.5)), vec2(0.0));
vec2 ic = (center + (vec2((w_2.w - w_2.y), (w_2.x - w_2.z)) * 0.5));
vec4 cut = vec4(max(w_2.x, w_2.w), max(w_2.x, w_2.y), max(w_2.z, w_2.y), max(w_2.z, w_2.w));
float _e188 = sd_rounded((screen - ic), ih, (sign(i_1.radii) * max((abs(i_1.radii) - cut), vec4(0.0))));
inner_d = _e188;
}
float _e191 = d;
float _e192 = inner_d;
if (!(sides)) {
if (!(slanted)) {
local_8 = any(notEqual(i_1.radii, vec4(0.0)));
} else {
local_8 = true;
}
bool _e207 = local_8;
local_7 = _e207;
} else {
local_7 = false;
}
bool _e209 = local_7;
vec4 _e210 = cutout_border_over(i_1.fill, i_1.border, _e191, _e192, soft_1, bw_1, i_1.params.w, _e209);
col = _e210;
} else {
float _e212 = d;
col = (i_1.fill * clamp((0.5 - (_e212 / (soft_1 * 2.0))), 0.0, 1.0));
}
} else {
float _e224 = sd_rounded((screen - center), half_4, i_1.radii);
float cov_1 = clamp((0.5 - _e224), 0.0, 1.0);
if ((cov_1 <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
uint flags = uint((max(i_1.params.z, 0.0) + 0.5));
bool premultiplied_1 = ((flags & 1u) != 0u);
bool tinted = ((flags & 2u) != 0u);
bool nearest = ((flags & 4u) != 0u);
bool display_p3_ = ((flags & 8u) != 0u);
bool linear_1 = ((flags & 16u) != 0u);
bool bt2020_ = ((flags & 32u) != 0u);
uint gamut_1 = (bt2020_ ? 2u : (display_p3_ ? 1u : 0u));
float _e273 = _group_0_binding_0_fs.flags.x;
bool srgb_blend = (_e273 > 0.5);
if (!(tinted)) {
if (premultiplied_1) {
local_10 = !(srgb_blend);
} else {
local_10 = false;
}
bool _e283 = local_10;
local_9 = _e283;
} else {
local_9 = true;
}
bool hw_bilinear = local_9;
uint wrap = uint((max(i_1.params.w, 0.0) + 0.5));
ivec2 lo_3 = ivec2(i_1.uv.xy);
ivec2 hi_3 = max(((lo_3 + ivec2(i_1.uv.zw)) - ivec2(1)), lo_3);
if (!((wrap <= 1u))) {
if ((i_1.border.z > 0.0)) {
local_12 = (i_1.border.w > 0.0);
} else {
local_12 = false;
}
bool _e321 = local_12;
local_11 = _e321;
} else {
local_11 = true;
}
bool _e323 = local_11;
if (_e323) {
ivec2 dim = ((hi_3 - lo_3) + ivec2(1));
if ((wrap <= 1u)) {
uv_pos = (((screen - i_1.rect.xy) * i_1.uv.zw) / i_1.rect.zw);
} else {
uv_pos = (((screen - i_1.border.xy) * i_1.uv.zw) / i_1.border.zw);
if ((wrap == 2u)) {
vec2 _e351 = uv_pos;
uv_pos = clamp(_e351, vec2(-1.0), (vec2(dim) + vec2(1.0)));
} else {
vec2 period = (vec2(dim) * ((wrap == 4u) ? 2.0 : 1.0));
float _e367 = uv_pos.x;
if ((abs(_e367) > 1048576.0)) {
float _e373 = uv_pos.x;
float _e376 = uv_pos.x;
uv_pos.x = (_e373 - (period.x * floor((_e376 / period.x))));
}
float _e383 = uv_pos.y;
if ((abs(_e383) > 1048576.0)) {
float _e389 = uv_pos.y;
float _e392 = uv_pos.y;
uv_pos.y = (_e389 - (period.y * floor((_e392 / period.y))));
}
}
}
if (nearest) {
vec2 _e398 = uv_pos;
ivec2 b = ivec2(floor(_e398));
int _e403 = cutout_wrap_texel(b.x, dim.x, wrap);
int _e406 = cutout_wrap_texel(b.y, dim.y, wrap);
ivec2 t_2 = (lo_3 + ivec2(_e403, _e406));
vec4 _e409 = cutout_image_texel(t_2, premultiplied_1, gamut_1, linear_1);
c = _e409;
} else {
if ((wrap < 3u)) {
local_13 = hw_bilinear;
} else {
local_13 = false;
}
bool _e415 = local_13;
if (_e415) {
vec2 _e416 = uv_pos;
vec4 _e418 = cutout_image_sample_clamped(_e416, lo_3, hi_3, false);
c = _e418;
} else {
if ((wrap < 3u)) {
local_14 = srgb_blend;
} else {
local_14 = false;
}
bool _e426 = local_14;
if (_e426) {
local_15 = !(premultiplied_1);
} else {
local_15 = false;
}
bool _e431 = local_15;
if (_e431) {
local_16 = (gamut_1 == 0u);
} else {
local_16 = false;
}
bool _e437 = local_16;
if (_e437) {
local_17 = !(linear_1);
} else {
local_17 = false;
}
bool _e442 = local_17;
if (_e442) {
float _e448 = _group_0_binding_0_fs.pad.x;
local_18 = (_e448 > 0.5);
} else {
local_18 = false;
}
bool _e452 = local_18;
if (_e452) {
vec2 _e453 = uv_pos;
vec4 _e455 = cutout_image_sample_clamped(_e453, lo_3, hi_3, true);
c = _e455;
float _e457 = c.w;
tapped = (_e457 >= 1.0);
}
bool _e460 = tapped;
if (!(_e460)) {
vec2 _e462 = uv_pos;
vec2 local_34 = (_e462 - vec2(0.5));
vec2 base = floor(local_34);
vec2 f_1 = (local_34 - base);
ivec2 b_1 = ivec2(base);
int _e472 = cutout_wrap_texel(b_1.x, dim.x, wrap);
int tx0_ = (lo_3.x + _e472);
int _e477 = cutout_wrap_texel(b_1.y, dim.y, wrap);
int ty0_ = (lo_3.y + _e477);
int _e484 = cutout_wrap_texel((b_1.x + 1), dim.x, wrap);
int tx1_ = (lo_3.x + _e484);
int _e491 = cutout_wrap_texel((b_1.y + 1), dim.y, wrap);
int ty1_ = (lo_3.y + _e491);
vec4 _e494 = cutout_image_texel(ivec2(tx0_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e496 = cutout_image_texel(ivec2(tx1_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e500 = cutout_image_texel(ivec2(tx0_, ty1_), premultiplied_1, gamut_1, linear_1);
vec4 _e502 = cutout_image_texel(ivec2(tx1_, ty1_), premultiplied_1, gamut_1, linear_1);
c = mix(mix(_e494, _e496, f_1.x), mix(_e500, _e502, f_1.x), f_1.y);
}
}
}
} else {
c = vec4(0.0);
}
if ((gamut_1 != 0u)) {
local_19 = !(tinted);
} else {
local_19 = false;
}
bool _e515 = local_19;
if (_e515) {
local_20 = !(srgb_blend);
} else {
local_20 = false;
}
bool _e520 = local_20;
if (_e520) {
vec4 _e521 = c;
vec3 _e523 = cutout_p3_to_srgb_linear(_e521.xyz);
vec4 _e524 = c;
vec3 _e526 = cutout_bt2020_to_srgb_linear(_e524.xyz);
float _e531 = c.w;
c = vec4(((gamut_1 == 2u) ? _e526 : _e523), _e531);
}
if (tinted) {
float _e535 = c.w;
col = (i_1.fill * (_e535 * cov_1));
} else {
vec4 _e538 = c;
col = (_e538 * (i_1.fill.w * cov_1));
}
}
vec4 _e543 = col;
float _e544 = hole;
vec4 source = (_e543 * (clip_a * _e544));
if ((kind == 0.0)) {
local_21 = (i_1.params.x == 0.0);
} else {
local_21 = false;
}
bool _e556 = local_21;
if (_e556) {
local_22 = (i_1.fill.w > 0.0);
} else {
local_22 = false;
}
bool _e564 = local_22;
if (_e564) {
local_23 = (i_1.fill.w < 1.0);
} else {
local_23 = false;
}
bool flat_fill = local_23;
float _e576 = _group_0_binding_0_fs.flags.y;
if ((_e576 > 0.5)) {
float _e583 = _group_0_binding_3_fs.z;
local_24 = (_e583 == 0.0);
} else {
local_24 = false;
}
bool _e587 = local_24;
if (_e587) {
local_25 = flat_fill;
} else {
local_25 = false;
}
bool _e591 = local_25;
if (_e591) {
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
struct InlineCutoutUniforms {
vec4 layer_clip;
uvec4 layer_fade;
uvec4 hole_meta;
vec4 holes[4];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out uvec4 _vs2fs_location7;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_26 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_26 = (v.y <= 0.0);
} else {
local_26 = true;
}
bool _e19 = local_26;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_27 = false;
if (!((slant == 0.0))) {
local_27 = (half_2.y <= 0.0);
} else {
local_27 = true;
}
bool _e13 = local_27;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_7 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_7), p_2.y), vec2((hx * c_7), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_2 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_2;
}
return ((x_2 * x_2) * (3.0 - (2.0 * x_2)));
}
float ramp_stops(float d_2, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_2 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_2 >= w_1)) {
return 1.0;
}
if ((d_2 <= 0.0)) {
return 0.0;
}
float x_3 = (d_2 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_3 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_3 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_28 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_28 = (c_1.w > c_1.y);
} else {
local_28 = false;
}
bool _e13 = local_28;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c_1.xy), (c_1.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_2 = uint((stops.x + 0.5));
uint hi_2 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_2 & 255u)), float(((lo_2 >> 16u) & 255u)), float(((hi_2 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_2 >> 8u) & 255u)), float((hi_2 & 255u)), float(((hi_2 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c_1.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_3) {
return vec3(((1.2249402 * c_3.x) - (0.22494018 * c_3.y)), ((-0.042056955 * c_3.x) + (1.042057 * c_3.y)), (((-0.019637555 * c_3.x) - (0.07863605 * c_3.y)) + (1.0982736 * c_3.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_4) {
return vec3((((1.660491 * c_4.x) - (0.5876411 * c_4.y)) - (0.07284986 * c_4.z)), (((-0.12455048 * c_4.x) + (1.1328999 * c_4.y)) - (0.008349422 * c_4.z)), (((-0.018150764 * c_4.x) - (0.1005789 * c_4.y)) + (1.1187297 * c_4.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_7 = (2 * n);
m_1 = (k_1 % p_7);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_7);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_7 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float cutout_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 cutout_border_over(vec4 fill, vec4 edge_2, float d_3, float inner_d_1, float soft, float bw, float opacity, bool shrink) {
bool local_29 = false;
float cov = clamp((0.5 - (d_3 / (soft * 2.0))), 0.0, 1.0);
float ring = max((cov - clamp((0.5 - (inner_d_1 / (soft * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_2.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_29 = (hide > 0.999);
} else {
local_29 = false;
}
bool _e42 = local_29;
float under = clamp((0.5 - ((d_3 + (_e42 ? (bw * 0.5) : 0.0)) / (soft * 2.0))), 0.0, 1.0);
return ((edge_2 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
vec3 cutout_srgb_encode(vec3 x_1) {
vec3 v_2 = clamp(x_1, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 cutout_p3_to_srgb_linear(vec3 c_5) {
return vec3(((1.2249402 * c_5.x) - (0.22494018 * c_5.y)), ((-0.042056955 * c_5.x) + (1.042057 * c_5.y)), (((-0.019637555 * c_5.x) - (0.07863605 * c_5.y)) + (1.0982736 * c_5.z)));
}
vec3 cutout_bt2020_to_srgb_linear(vec3 c_6) {
return vec3((((1.660491 * c_6.x) - (0.5876411 * c_6.y)) - (0.07284986 * c_6.z)), (((-0.12455048 * c_6.x) + (1.1328999 * c_6.y)) - (0.008349422 * c_6.z)), (((-0.018150764 * c_6.x) - (0.1005789 * c_6.y)) + (1.1187297 * c_6.z)));
}
int cutout_wrap_texel(int k_2, int n_1, uint mode_1) {
int m_2 = 0;
int m_3 = 0;
if ((mode_1 == 3u)) {
m_2 = (k_2 % n_1);
int _e7 = m_2;
if ((_e7 < 0)) {
int _e10 = m_2;
m_2 = (_e10 + n_1);
}
int _e12 = m_2;
return _e12;
}
if ((mode_1 == 4u)) {
int p_8 = (2 * n_1);
m_3 = (k_2 % p_8);
int _e19 = m_3;
if ((_e19 < 0)) {
int _e22 = m_3;
m_3 = (_e22 + p_8);
}
int _e24 = m_3;
if ((_e24 >= n_1)) {
int _e28 = m_3;
return ((p_8 - 1) - _e28);
}
int _e30 = m_3;
return _e30;
}
return min(max(k_2, 0), (n_1 - 1));
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
bool local_3 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
float kind = i.params.y;
float grow = ((kind < 0.5) ? (1.0 + (i.params.z * 2.0)) : 1.0);
lo = (i.rect.xy - vec2(grow));
hi = ((i.rect.xy + i.rect.zw) + vec2(grow));
if ((kind < 0.5)) {
local = (i.uv.z < 0.0);
} else {
local = false;
}
bool _e44 = local;
if (_e44) {
vec2 _e45 = lo;
lo = max(_e45, (i.rect.xy + i.uv.xy));
vec2 _e52 = hi;
vec2 _e63 = lo;
hi = max(min(_e52, (i.rect.xy + vec2(-(i.uv.z), i.uv.w))), _e63);
}
bool clip_finite = all(lessThan((floatBitsToUint(i.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e74 = lo;
vec2 _e75 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e74, _e75)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local_1 = quad_finite;
} else {
local_1 = false;
}
bool _e88 = local_1;
if (_e88) {
if (!((i.clip.z <= i.clip.x))) {
local_2 = (i.clip.w <= i.clip.y);
} else {
local_2 = true;
}
bool _e103 = local_2;
if (_e103) {
vec2 _e104 = lo;
hi = _e104;
} else {
vec2 _e105 = lo;
lo = max(_e105, (i.clip.xy - vec2(1.0)));
vec2 _e112 = hi;
hi = min(_e112, (i.clip.zw + vec2(1.0)));
float _e120 = hi.x;
float _e122 = lo.x;
if (!((_e120 <= _e122))) {
float _e128 = hi.y;
float _e130 = lo.y;
local_3 = (_e128 <= _e130);
} else {
local_3 = true;
}
bool _e133 = local_3;
if (_e133) {
vec2 _e134 = lo;
hi = _e134;
}
}
}
vec2 _e135 = lo;
vec2 _e136 = hi;
vec2 screen = mix(_e135, _e136, greaterThan(corner, vec2(0.5)));
vec2 _e143 = _group_0_binding_0_vs.viewport;
vec4 _e145 = _group_0_binding_3_vs;
float _e149 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e149 > 0.0) ? _e145.zw : _e143);
vec4 _e154 = _group_0_binding_3_vs;
vec2 local_34 = (screen - _e154.xy);
o.pos = vec4((((local_34.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_34.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.border = i.border;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
Out _e192 = o;
gl_Position = _e192.pos;
_vs2fs_location0 = _e192.rect;
_vs2fs_location1 = _e192.radii;
_vs2fs_location2 = _e192.fill;
_vs2fs_location3 = _e192.border;
_vs2fs_location4 = _e192.params;
_vs2fs_location5 = _e192.uv;
_vs2fs_location6 = _e192.clip;
_vs2fs_location7 = _e192.fade;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct DropShadowBlurUniforms {
vec4 config;
vec4 mapping;
vec4 src_info;
vec4 taps[128];
};
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform DropShadowBlurUniforms_block_0Fragment { DropShadowBlurUniforms _group_0_binding_2_fs; };
layout(location = 0) out vec4 _fs2p_location0;
float bounded_load_a(ivec2 p_1, vec2 src_size, bool additive) {
bool local = false;
if (!(any(lessThan(p_1, ivec2(0))))) {
local = any(greaterThanEqual(p_1, ivec2(src_size)));
} else {
local = true;
}
bool _e14 = local;
if (_e14) {
return 0.0;
}
vec4 _e18 = texelFetch(_group_0_binding_0_fs, p_1, 0);
float a_1 = _e18.w;
return (additive ? clamp(a_1, 0.0, 1.0) : a_1);
}
float sample_zero_rgba_a(vec2 q, vec2 src_size_1, bool additive_1) {
bool local_1 = false;
if (additive_1) {
vec2 local_3 = (q - vec2(0.5));
ivec2 base = ivec2(floor(local_3));
vec2 f = fract(local_3);
float _e10 = bounded_load_a(base, src_size_1, true);
float _e16 = bounded_load_a((base + ivec2(1, 0)), src_size_1, true);
float _e22 = bounded_load_a((base + ivec2(0, 1)), src_size_1, true);
float _e28 = bounded_load_a((base + ivec2(1, 1)), src_size_1, true);
return mix(mix(_e10, _e16, f.x), mix(_e22, _e28, f.x), f.y);
}
vec2 edge = (clamp((q + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((src_size_1 + vec2(0.5)) - q), vec2(0.0), vec2(1.0)));
if (!((edge.x <= 0.0))) {
local_1 = (edge.y <= 0.0);
} else {
local_1 = true;
}
bool _e63 = local_1;
if (_e63) {
return 0.0;
}
vec2 hi = max((src_size_1 - vec2(0.5)), vec2(0.5));
vec2 uv = (clamp(q, vec2(0.5), hi) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e81 = textureLod(_group_0_binding_0_fs, vec2(uv), 0.0);
return ((_e81.w * edge.x) * edge.y);
}
float sample_zero_r8_(vec2 q_1, vec2 used) {
bool local_2 = false;
vec2 edge_1 = (clamp((q_1 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((used + vec2(0.5)) - q_1), vec2(0.0), vec2(1.0)));
if (!((edge_1.x <= 0.0))) {
local_2 = (edge_1.y <= 0.0);
} else {
local_2 = true;
}
bool _e30 = local_2;
if (_e30) {
return 0.0;
}
vec2 hi_1 = max((used - vec2(0.5)), vec2(0.5));
vec2 uv_1 = (clamp(q_1, vec2(0.5), hi_1) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e48 = textureLod(_group_0_binding_0_fs, vec2(uv_1), 0.0);
return ((_e48.x * edge_1.x) * edge_1.y);
}
void main() {
vec4 p = gl_FragCoord;
float sum = 0.0;
int y = 0;
int x = 0;
float a = 0.0;
float acc = 0.0;
uint tap = 1u;
float acc_1 = 0.0;
uint tap_1 = 1u;
float _e4 = _group_0_binding_2_fs.config.z;
uint mode = uint((_e4 + 0.5));
if ((mode == 2u)) {
float pad = _group_0_binding_2_fs.mapping.z;
vec4 _e16 = _group_0_binding_2_fs.src_info;
vec2 src_off = _e16.xy;
vec4 _e20 = _group_0_binding_2_fs.src_info;
vec2 src_size_2 = _e20.zw;
float _e25 = _group_0_binding_2_fs.mapping.w;
bool additive_2 = (_e25 > 0.5);
vec4 _e34 = _group_0_binding_2_fs.mapping;
vec2 lo = ((((p.xy - vec2(0.5)) * _e34.xy) - vec2(pad)) + src_off);
vec4 _e46 = _group_0_binding_2_fs.mapping;
vec2 hi_2 = ((((p.xy + vec2(0.5)) * _e46.xy) - vec2(pad)) + src_off);
int x0_ = max(0, int(floor(lo.x)));
int x1_ = min(int(src_size_2.x), int(ceil(hi_2.x)));
int y0_ = max(0, int(floor(lo.y)));
int y1_ = min(int(src_size_2.y), int(ceil(hi_2.y)));
y = y0_;
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e128 = y;
y = (_e128 + 1);
}
loop_init = false;
int _e77 = y;
if ((_e77 < y1_)) {
} else {
break;
}
{
int _e80 = y;
int _e86 = y;
float wy = max(0.0, (min(hi_2.y, float((_e80 + 1))) - max(lo.y, float(_e86))));
x = x0_;
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
int _e125 = x;
x = (_e125 + 1);
}
loop_init_1 = false;
int _e93 = x;
if ((_e93 < x1_)) {
} else {
break;
}
{
int _e96 = x;
int _e102 = x;
float wx = max(0.0, (min(hi_2.x, float((_e96 + 1))) - max(lo.x, float(_e102))));
int _e109 = x;
int _e110 = y;
vec4 _e113 = texelFetch(_group_0_binding_0_fs, ivec2(_e109, _e110), 0);
a = _e113.w;
if (additive_2) {
float _e116 = a;
a = clamp(_e116, 0.0, 1.0);
}
float _e120 = sum;
float _e121 = a;
sum = (_e120 + ((_e121 * wx) * wy));
}
}
}
}
float _e131 = sum;
float _e135 = _group_0_binding_2_fs.mapping.x;
float _e139 = _group_0_binding_2_fs.mapping.y;
_fs2p_location0 = vec4((_e131 / (_e135 * _e139)), 0.0, 0.0, 1.0);
return;
}
float _e149 = _group_0_binding_2_fs.config.w;
uint tap_count = min(uint((_e149 + 0.5)), 128u);
if ((mode == 3u)) {
float pad_1 = _group_0_binding_2_fs.mapping.z;
vec4 _e163 = _group_0_binding_2_fs.src_info;
vec2 src_off_1 = _e163.xy;
vec4 _e167 = _group_0_binding_2_fs.src_info;
vec2 src_size_3 = _e167.zw;
float _e172 = _group_0_binding_2_fs.mapping.w;
bool additive_3 = (_e172 > 0.5);
vec2 q_2 = ((p.xy - vec2(pad_1)) + src_off_1);
float _e179 = sample_zero_rgba_a(q_2, src_size_3, additive_3);
float _e184 = _group_0_binding_2_fs.taps[0].y;
acc = (_e179 * _e184);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e213 = tap;
tap = (_e213 + 1u);
}
loop_init_2 = false;
uint _e189 = tap;
if ((_e189 < tap_count)) {
} else {
break;
}
{
uint _e193 = tap;
float _e196 = _group_0_binding_2_fs.taps[_e193].x;
vec2 off = vec2(_e196, 0.0);
float _e199 = acc;
float _e201 = sample_zero_rgba_a((q_2 + off), src_size_3, additive_3);
float _e203 = sample_zero_rgba_a((q_2 - off), src_size_3, additive_3);
uint _e207 = tap;
float _e210 = _group_0_binding_2_fs.taps[_e207].y;
acc = (_e199 + ((_e201 + _e203) * _e210));
}
}
float _e216 = acc;
_fs2p_location0 = vec4(_e216, 0.0, 0.0, 1.0);
return;
}
vec2 axis = ((mode == 1u) ? vec2(0.0, 1.0) : vec2(1.0, 0.0));
vec4 _e232 = _group_0_binding_2_fs.config;
vec2 used_1 = _e232.xy;
float _e235 = sample_zero_r8_(p.xy, used_1);
float _e240 = _group_0_binding_2_fs.taps[0].y;
acc_1 = (_e235 * _e240);
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e270 = tap_1;
tap_1 = (_e270 + 1u);
}
loop_init_3 = false;
uint _e245 = tap_1;
if ((_e245 < tap_count)) {
} else {
break;
}
{
uint _e249 = tap_1;
float _e252 = _group_0_binding_2_fs.taps[_e249].x;
vec2 off_1 = (axis * _e252);
float _e254 = acc_1;
float _e257 = sample_zero_r8_((p.xy + off_1), used_1);
float _e260 = sample_zero_r8_((p.xy - off_1), used_1);
uint _e264 = tap_1;
float _e267 = _group_0_binding_2_fs.taps[_e264].y;
acc_1 = (_e254 + ((_e257 + _e260) * _e267));
}
}
float _e273 = acc_1;
_fs2p_location0 = vec4(_e273, 0.0, 0.0, 1.0);
return;
}
#version 300 es
precision highp float;
precision highp int;
struct DropShadowBlurUniforms {
vec4 config;
vec4 mapping;
vec4 src_info;
vec4 taps[128];
};
void main() {
uint v = uint(gl_VertexID);
gl_Position = vec4(((float(((v << 1u) & 2u)) * 2.0) - 1.0), ((float((v & 2u)) * 2.0) - 1.0), 0.0, 1.0);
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
struct ScrollFadeBlurUniforms {
vec4 edge_dir;
vec4 curve_origin;
vec4 valid_bounds;
vec4 pass_axis;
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 fill;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform ScrollFadeBlurUniforms_block_2Fragment { ScrollFadeBlurUniforms _group_1_binding_0_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in uvec4 _vs2fs_location2;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local = (v.y <= 0.0);
} else {
local = true;
}
bool _e19 = local;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_1 = false;
if (!((slant == 0.0))) {
local_1 = (half_2.y <= 0.0);
} else {
local_1 = true;
}
bool _e13 = local_1;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_2 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_2 = (c.w > c.y);
} else {
local_2 = false;
}
bool _e13 = local_2;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 sample_clamped(vec2 p_6, vec4 vb) {
vec2 clamped = clamp(p_6, vb.xy, vb.zw);
vec2 dims = vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy));
vec4 _e12 = textureLod(_group_0_binding_2_fs, vec2((clamped / dims)), 0.0);
return _e12;
}
vec4 progressive_gaussian_1d(vec2 p_7, vec2 axis, float sigma, vec4 vb_1) {
vec4 acc = vec4(0.0);
float wsum = 1.0;
uint k_2 = 0u;
float w1_ = 0.0;
if ((sigma <= 0.05)) {
vec4 _e6 = sample_clamped(p_7, vb_1);
return _e6;
}
float radius = ceil((3.0 * sigma));
float step_1 = max(1.0, (radius / 96.0));
float inv_2s2_ = (0.5 / (sigma * sigma));
vec4 _e17 = sample_clamped(p_7, vb_1);
acc = _e17;
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e67 = k_2;
k_2 = (_e67 + 1u);
}
loop_init_3 = false;
uint _e23 = k_2;
if ((_e23 < 48u)) {
} else {
break;
}
{
uint _e26 = k_2;
float o0_ = (((float(_e26) * 2.0) + 1.0) * step_1);
if ((o0_ > radius)) {
break;
}
float w0_ = exp((-((o0_ * o0_)) * inv_2s2_));
float o1_ = (o0_ + step_1);
w1_ = 0.0;
if ((o1_ <= radius)) {
w1_ = exp((-((o1_ * o1_)) * inv_2s2_));
}
float _e46 = w1_;
float w_2 = (w0_ + _e46);
float _e48 = w1_;
float off = (o0_ + (step_1 * (_e48 / max(w_2, 1e-8))));
vec2 d_2 = (axis * off);
vec4 _e55 = acc;
vec4 _e57 = sample_clamped((p_7 + d_2), vb_1);
vec4 _e59 = sample_clamped((p_7 - d_2), vb_1);
acc = (_e55 + ((_e57 + _e59) * w_2));
float _e63 = wsum;
wsum = (_e63 + (2.0 * w_2));
}
}
vec4 _e70 = acc;
float _e71 = wsum;
return (_e70 / vec4(_e71));
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
vec4 _e13 = _group_0_binding_0_fs.flags;
float _e15 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e13.zw);
float mask_a = (i_1.fill.w * _e15);
if ((mask_a <= 0.0)) {
discard;
}
vec4 _e21 = _group_1_binding_0_fs.edge_dir;
vec4 _e26 = _group_1_binding_0_fs.edge_dir;
float dist_inward = dot((screen - _e21.xy), _e26.zw);
float _e32 = _group_1_binding_0_fs.curve_origin.x;
float d_3 = clamp((1.0 - (dist_inward / max(_e32, 0.0001))), 0.0, 1.0);
float _e44 = _group_1_binding_0_fs.curve_origin.y;
float sigma_1 = ((_e44 * d_3) * d_3);
vec4 _e49 = _group_1_binding_0_fs.curve_origin;
vec2 p_tmp = (screen - _e49.zw);
vec4 _e54 = _group_1_binding_0_fs.pass_axis;
vec4 _e58 = _group_1_binding_0_fs.valid_bounds;
vec4 _e59 = progressive_gaussian_1d(p_tmp, _e54.zw, sigma_1, _e58);
_fs2p_location0 = (_e59 * mask_a);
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
struct ScrollFadeBlurUniforms {
vec4 edge_dir;
vec4 curve_origin;
vec4 valid_bounds;
vec4 pass_axis;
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 fill;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out uvec4 _vs2fs_location2;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local = (v.y <= 0.0);
} else {
local = true;
}
bool _e19 = local;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_1 = false;
if (!((slant == 0.0))) {
local_1 = (half_2.y <= 0.0);
} else {
local_1 = true;
}
bool _e13 = local_1;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_2 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_2 = (c.w > c.y);
} else {
local_2 = false;
}
bool _e13 = local_2;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 screen = (i.rect.xy + (corner * i.rect.zw));
vec2 _e18 = _group_0_binding_0_vs.viewport;
vec4 _e20 = _group_0_binding_3_vs;
float _e24 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e24 > 0.0) ? _e20.zw : _e18);
vec4 _e29 = _group_0_binding_3_vs;
vec2 local_3 = (screen - _e29.xy);
o.pos = vec4((((local_3.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_3.y / size_px.y) * 2.0)), 0.0, 1.0);
o.fill = i.fill;
o.clip = i.clip;
o.fade = i.fade;
Out _e57 = o;
gl_Position = _e57.pos;
_vs2fs_location0 = _e57.fill;
_vs2fs_location1 = _e57.clip;
_vs2fs_location2 = _e57.fade;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Level {
vec4 w;
vec4 region;
vec4 map;
vec4 place;
};
struct V {
vec4 pos;
vec2 uv;
};
uniform highp sampler2D _group_0_binding_0_fs;
layout(std140) uniform Level_block_0Fragment { Level _group_0_binding_3_fs; };
smooth in vec2 _vs2fs_location0;
layout(location = 0) out vec4 _fs2p_location0;
vec4 s(vec2 uv) {
vec4 _e5 = _group_0_binding_3_fs.region;
vec4 _e9 = _group_0_binding_3_fs.region;
vec4 _e13 = textureLod(_group_0_binding_0_fs, vec2(clamp(uv, _e5.xy, _e9.zw)), 0.0);
return _e13;
}
void main() {
V in_ = V(gl_FragCoord, _vs2fs_location0);
vec2 t = (vec2(1.0) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e11 = _group_0_binding_3_fs.map;
vec4 _e16 = _group_0_binding_3_fs.map;
vec2 uv_1 = ((in_.uv * _e11.xy) + _e16.zw);
vec4 _e24 = s((uv_1 + (t * vec2(-2.0, -2.0))));
vec4 _e30 = s((uv_1 + (t * vec2(0.0, -2.0))));
vec4 _e36 = s((uv_1 + (t * vec2(2.0, -2.0))));
vec4 _e42 = s((uv_1 + (t * vec2(-1.0, -1.0))));
vec4 _e48 = s((uv_1 + (t * vec2(1.0, -1.0))));
vec4 _e54 = s((uv_1 + (t * vec2(-2.0, 0.0))));
vec4 _e55 = s(uv_1);
vec4 _e61 = s((uv_1 + (t * vec2(2.0, 0.0))));
vec4 _e67 = s((uv_1 + (t * vec2(-1.0, 1.0))));
vec4 _e73 = s((uv_1 + (t * vec2(1.0, 1.0))));
vec4 _e79 = s((uv_1 + (t * vec2(-2.0, 2.0))));
vec4 _e85 = s((uv_1 + (t * vec2(0.0, 2.0))));
vec4 _e91 = s((uv_1 + (t * vec2(2.0, 2.0))));
_fs2p_location0 = ((((((((_e42 + _e48) + _e67) + _e73) * 0.125) + ((((_e24 + _e30) + _e55) + _e54) * 0.03125)) + ((((_e30 + _e36) + _e61) + _e55) * 0.03125)) + ((((_e54 + _e55) + _e85) + _e79) * 0.03125)) + ((((_e55 + _e61) + _e91) + _e85) * 0.03125));
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Level {
vec4 w;
vec4 region;
vec4 map;
vec4 place;
};
struct V {
vec4 pos;
vec2 uv;
};
uniform highp sampler2D _group_0_binding_0_fs;
uniform highp sampler2D _group_0_binding_1_fs;
layout(std140) uniform Level_block_0Fragment { Level _group_0_binding_3_fs; };
smooth in vec2 _vs2fs_location0;
layout(location = 0) out vec4 _fs2p_location0;
vec4 s(vec2 uv) {
vec4 _e5 = _group_0_binding_3_fs.region;
vec4 _e9 = _group_0_binding_3_fs.region;
vec4 _e13 = textureLod(_group_0_binding_0_fs, vec2(clamp(uv, _e5.xy, _e9.zw)), 0.0);
return _e13;
}
void main() {
V in_1 = V(gl_FragCoord, _vs2fs_location0);
vec4 c = vec4(0.0);
vec2 t = (vec2(1.0) / vec2(uvec2(textureSize(_group_0_binding_0_fs, 0).xy)));
vec4 _e11 = _group_0_binding_3_fs.map;
vec4 _e16 = _group_0_binding_3_fs.map;
vec2 uv_1 = ((in_1.uv * _e11.xy) + _e16.zw);
vec4 _e19 = s(uv_1);
c = (_e19 * 4.0);
vec4 _e23 = c;
vec4 _e28 = s((uv_1 + vec2(t.x, 0.0)));
vec4 _e33 = s((uv_1 - vec2(t.x, 0.0)));
vec4 _e39 = s((uv_1 + vec2(0.0, t.y)));
vec4 _e45 = s((uv_1 - vec2(0.0, t.y)));
c = (_e23 + ((((_e28 + _e33) + _e39) + _e45) * 2.0));
vec4 _e50 = c;
vec4 _e52 = s((uv_1 + t));
vec4 _e54 = s((uv_1 - t));
vec4 _e61 = s((uv_1 + vec2(t.x, -(t.y))));
vec4 _e68 = s((uv_1 + vec2(-(t.x), t.y)));
c = (_e50 + (((_e52 + _e54) + _e61) + _e68));
vec4 _e71 = c;
c = (_e71 / vec4(16.0));
vec4 _e79 = _group_0_binding_3_fs.region;
vec4 _e83 = _group_0_binding_3_fs.region;
vec4 f = textureLod(_group_0_binding_1_fs, vec2(clamp(uv_1, _e79.xy, _e83.zw)), 0.0);
vec4 _e88 = c;
float _e92 = _group_0_binding_3_fs.w.x;
_fs2p_location0 = mix(f, _e88, _e92);
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Level {
vec4 w;
vec4 region;
vec4 map;
vec4 place;
};
struct V {
vec4 pos;
vec2 uv;
};
smooth out vec2 _vs2fs_location0;
void main() {
uint vi = uint(gl_VertexID);
V o = V(vec4(0.0), vec2(0.0));
vec2 p = vec2(float(((vi << 1u) & 2u)), float((vi & 2u)));
o.pos = vec4(((p * 2.0) - vec2(1.0)), 0.0, 1.0);
o.uv = vec2(p.x, (1.0 - p.y));
V _e26 = o;
gl_Position = _e26.pos;
_vs2fs_location0 = _e26.uv;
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
struct DropShadowCompositeUniforms {
vec4 reach;
vec4 origin_meta;
vec4 blur_map[4];
vec4 blur_size[4];
vec4 shadow_geo[16];
vec4 shadow_color[16];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform DropShadowCompositeUniforms_block_2Fragment { DropShadowCompositeUniforms _group_1_binding_0_fs; };
uniform highp sampler2D _group_1_binding_2_fs;
uniform highp sampler2D _group_1_binding_3_fs;
uniform highp sampler2D _group_1_binding_4_fs;
uniform highp sampler2D _group_1_binding_5_fs;
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in uvec4 _vs2fs_location6;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_1 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_1 = (v.y <= 0.0);
} else {
local_1 = true;
}
bool _e19 = local_1;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_2 = false;
if (!((slant == 0.0))) {
local_2 = (half_2.y <= 0.0);
} else {
local_2 = true;
}
bool _e13 = local_2;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_3 = (nx - _e32);
if ((span_3 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_3));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_3 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_3 = (c.w > c.y);
} else {
local_3 = false;
}
bool _e13 = local_3;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_11 = (2 * n);
m_1 = (k_1 % p_11);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_11);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_11 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float ds_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 ds_texel(ivec2 t, vec2 size, bool clamp_unit) {
bool local_4 = false;
if (!(any(lessThan(t, ivec2(0))))) {
local_4 = any(greaterThanEqual(t, ivec2(size)));
} else {
local_4 = true;
}
bool _e14 = local_4;
if (_e14) {
return vec4(0.0);
}
vec4 c_5 = texelFetch(_group_0_binding_2_fs, t, 0);
return (clamp_unit ? clamp(c_5, vec4(0.0), vec4(1.0)) : c_5);
}
vec4 ds_sample_sharp(vec2 p_7, vec2 span, bool clamp_unit_1) {
bool local_5 = false;
bool local_6 = false;
bool local_7 = false;
if (!((p_7.x < 0.0))) {
local_5 = (p_7.y < 0.0);
} else {
local_5 = true;
}
bool _e13 = local_5;
if (!(_e13)) {
local_6 = (p_7.x >= span.x);
} else {
local_6 = true;
}
bool _e21 = local_6;
if (!(_e21)) {
local_7 = (p_7.y >= span.y);
} else {
local_7 = true;
}
bool _e29 = local_7;
if (_e29) {
return vec4(0.0);
}
vec4 _e34 = ds_texel(ivec2(floor(p_7)), span, clamp_unit_1);
return _e34;
}
float ds_sample_sharp_alpha_bilinear(vec2 p_8, vec2 span_1, bool clamp_unit_2) {
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
if (!((p_8.x <= -0.5))) {
local_8 = (p_8.y <= -0.5);
} else {
local_8 = true;
}
bool _e13 = local_8;
if (!(_e13)) {
local_9 = (p_8.x >= (span_1.x + 0.5));
} else {
local_9 = true;
}
bool _e23 = local_9;
if (!(_e23)) {
local_10 = (p_8.y >= (span_1.y + 0.5));
} else {
local_10 = true;
}
bool _e33 = local_10;
if (_e33) {
return 0.0;
}
vec2 local_13 = (p_8 - vec2(0.5));
vec2 base = floor(local_13);
vec2 f_1 = (local_13 - base);
ivec2 t0_ = ivec2(base);
vec4 _e41 = ds_texel(t0_, span_1, clamp_unit_2);
float a00_ = _e41.w;
vec4 _e47 = ds_texel((t0_ + ivec2(1, 0)), span_1, clamp_unit_2);
float a10_ = _e47.w;
vec4 _e53 = ds_texel((t0_ + ivec2(0, 1)), span_1, clamp_unit_2);
float a01_ = _e53.w;
vec4 _e59 = ds_texel((t0_ + ivec2(1, 1)), span_1, clamp_unit_2);
float a11_ = _e59.w;
return mix(mix(a00_, a10_, f_1.x), mix(a01_, a11_, f_1.x), f_1.y);
}
float ds_sample_blur(uint slot, vec2 p_9, vec2 used) {
bool local_11 = false;
vec2 edge_2 = (clamp((p_9 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((used + vec2(0.5)) - p_9), vec2(0.0), vec2(1.0)));
if (!((edge_2.x <= 0.0))) {
local_11 = (edge_2.y <= 0.0);
} else {
local_11 = true;
}
bool _e31 = local_11;
if (_e31) {
return 0.0;
}
vec2 hi_1 = max((used - vec2(0.5)), vec2(0.5));
vec2 clamped = clamp(p_9, vec2(0.5), hi_1);
if ((slot == 0u)) {
vec2 uv = (clamped / vec2(uvec2(textureSize(_group_1_binding_2_fs, 0).xy)));
vec4 _e51 = textureLod(_group_1_binding_2_fs, vec2(uv), 0.0);
return ((_e51.x * edge_2.x) * edge_2.y);
} else {
if ((slot == 1u)) {
vec2 uv_1 = (clamped / vec2(uvec2(textureSize(_group_1_binding_3_fs, 0).xy)));
vec4 _e66 = textureLod(_group_1_binding_3_fs, vec2(uv_1), 0.0);
return ((_e66.x * edge_2.x) * edge_2.y);
} else {
if ((slot == 2u)) {
vec2 uv_2 = (clamped / vec2(uvec2(textureSize(_group_1_binding_4_fs, 0).xy)));
vec4 _e81 = textureLod(_group_1_binding_4_fs, vec2(uv_2), 0.0);
return ((_e81.x * edge_2.x) * edge_2.y);
} else {
vec2 uv_3 = (clamped / vec2(uvec2(textureSize(_group_1_binding_5_fs, 0).xy)));
vec4 _e94 = textureLod(_group_1_binding_5_fs, vec2(uv_3), 0.0);
return ((_e94.x * edge_2.x) * edge_2.y);
}
}
}
}
vec4 ds_sample_accum(vec2 p_10, vec2 used_1) {
bool local_12 = false;
vec2 edge_3 = (clamp((p_10 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((used_1 + vec2(0.5)) - p_10), vec2(0.0), vec2(1.0)));
if (!((edge_3.x <= 0.0))) {
local_12 = (edge_3.y <= 0.0);
} else {
local_12 = true;
}
bool _e30 = local_12;
if (_e30) {
return vec4(0.0);
}
vec2 hi_2 = max((used_1 - vec2(0.5)), vec2(0.5));
vec2 clamped_1 = clamp(p_10, vec2(0.5), hi_2);
vec2 uv_4 = (clamped_1 / vec2(uvec2(textureSize(_group_1_binding_2_fs, 0).xy)));
vec4 _e49 = textureLod(_group_1_binding_2_fs, vec2(uv_4), 0.0);
return (_e49 * (edge_3.x * edge_3.y));
}
vec4 ds_eval_shadows(vec2 screen, vec2 rect_xy, vec2 span_2, bool additive) {
vec4 acc_1 = vec4(0.0);
uint k_2 = 0u;
float sa = 0.0;
float _e7 = _group_1_binding_0_fs.origin_meta.z;
uint count = min(uint((_e7 + 0.5)), 16u);
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e78 = k_2;
k_2 = (_e78 + 1u);
}
loop_init_3 = false;
uint _e18 = k_2;
if ((_e18 < 16u)) {
} else {
break;
}
{
uint _e21 = k_2;
if ((_e21 >= count)) {
break;
}
uint _e25 = k_2;
vec4 geo = _group_1_binding_0_fs.shadow_geo[_e25];
uint _e30 = k_2;
vec4 col = _group_1_binding_0_fs.shadow_color[_e30];
sa = 0.0;
if ((geo.z < -0.5)) {
float _e41 = ds_sample_sharp_alpha_bilinear(((screen - geo.xy) - rect_xy), span_2, additive);
sa = _e41;
} else {
uint slot_1 = min(uint((geo.z + 0.5)), 3u);
vec4 bm = _group_1_binding_0_fs.blur_map[slot_1];
vec4 _e55 = _group_1_binding_0_fs.blur_size[slot_1];
vec2 bs = _e55.xy;
vec4 _e59 = _group_1_binding_0_fs.origin_meta;
vec2 p_blur = ((((screen - _e59.xy) - geo.xy) + vec2(bm.x)) * bm.yz);
float _e69 = ds_sample_blur(slot_1, p_blur, bs);
sa = _e69;
}
float _e70 = sa;
vec4 sh = (col * _e70);
vec4 _e72 = acc_1;
acc_1 = (sh + (_e72 * (1.0 - sh.w)));
}
}
vec4 _e81 = acc_1;
return _e81;
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6);
vec4 acc = vec4(0.0);
float _e4 = _group_1_binding_0_fs.origin_meta.w;
uint mode_1 = uint((_e4 + 0.5));
vec2 span_4 = i_1.rect.zw;
bool additive_1 = (i_1.params.x == 1.0);
if ((mode_1 == 1u)) {
vec4 _e19 = _group_1_binding_0_fs.blur_size[0];
vec4 _e26 = _group_1_binding_0_fs.blur_size[1];
vec2 screen_1 = (_e19.zw + (i_1.pos.xy * _e26.zw));
vec4 _e32 = ds_eval_shadows(screen_1, i_1.rect.xy, span_4, additive_1);
_fs2p_location0 = _e32;
return;
}
vec4 _e36 = _group_0_binding_3_fs;
vec2 screen_2 = (i_1.pos.xy + _e36.xy);
vec4 _e45 = _group_0_binding_0_fs.flags;
float _e47 = clip_alpha_stops(screen_2, i_1.clip, i_1.fade, _e45.zw);
float _e50 = ds_hole_alpha(screen_2, i_1.radii);
float mask_a = ((i_1.fill.w * _e47) * _e50);
if ((mask_a <= 0.0)) {
discard;
}
if ((mode_1 == 2u)) {
vec4 bm_1 = _group_1_binding_0_fs.blur_map[0];
vec4 _e66 = _group_1_binding_0_fs.blur_size[0];
vec2 bs_1 = _e66.xy;
vec4 _e72 = ds_sample_accum(((screen_2 - bm_1.xy) * bm_1.zw), bs_1);
acc = _e72;
} else {
vec4 _e75 = ds_eval_shadows(screen_2, i_1.rect.xy, span_4, additive_1);
acc = _e75;
}
vec4 _e79 = ds_sample_sharp((screen_2 - i_1.rect.xy), span_4, additive_1);
vec4 _e80 = acc;
vec4 out_c = (_e79 + (_e80 * (1.0 - _e79.w)));
_fs2p_location0 = (out_c * mask_a);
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
struct DropShadowCompositeUniforms {
vec4 reach;
vec4 origin_meta;
vec4 blur_map[4];
vec4 blur_size[4];
vec4 shadow_geo[16];
vec4 shadow_color[16];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform DropShadowCompositeUniforms_block_2Vertex { DropShadowCompositeUniforms _group_1_binding_0_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out uvec4 _vs2fs_location6;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_1 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_1 = (v.y <= 0.0);
} else {
local_1 = true;
}
bool _e19 = local_1;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_2 = false;
if (!((slant == 0.0))) {
local_2 = (half_2.y <= 0.0);
} else {
local_2 = true;
}
bool _e13 = local_2;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_3 = (nx - _e32);
if ((span_3 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_3));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_3 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_3 = (c.w > c.y);
} else {
local_3 = false;
}
bool _e13 = local_3;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_11 = (2 * n);
m_1 = (k_1 % p_11);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_11);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_11 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float ds_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
bool local = false;
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
float _e14 = _group_1_binding_0_vs.origin_meta.w;
if ((_e14 > 0.5)) {
float _e22 = _group_1_binding_0_vs.origin_meta.w;
local = (_e22 < 1.5);
} else {
local = false;
}
bool _e26 = local;
if (_e26) {
o.pos = vec4(((corner.x * 2.0) - 1.0), (1.0 - (corner.y * 2.0)), 0.0, 1.0);
} else {
vec4 _e45 = _group_1_binding_0_vs.reach;
vec2 lo_1 = ((i.rect.xy - _e45.xy) - vec2(1.0));
vec4 _e58 = _group_1_binding_0_vs.reach;
vec2 hi_1 = (((i.rect.xy + i.rect.zw) + _e58.zw) + vec2(1.0));
vec2 screen_1 = mix(lo_1, hi_1, greaterThan(corner, vec2(0.5)));
vec2 _e70 = _group_0_binding_0_vs.viewport;
vec4 _e72 = _group_0_binding_3_vs;
float _e76 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e76 > 0.0) ? _e72.zw : _e70);
vec4 _e81 = _group_0_binding_3_vs;
vec2 local_13 = (screen_1 - _e81.xy);
o.pos = vec4((((local_13.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_13.y / size_px.y) * 2.0)), 0.0, 1.0);
}
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
Out _e116 = o;
gl_Position = _e116.pos;
_vs2fs_location0 = _e116.rect;
_vs2fs_location1 = _e116.radii;
_vs2fs_location2 = _e116.fill;
_vs2fs_location3 = _e116.params;
_vs2fs_location4 = _e116.uv;
_vs2fs_location5 = _e116.clip;
_vs2fs_location6 = _e116.fade;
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
struct Level {
vec4 w;
vec4 region;
vec4 map;
vec4 place;
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
float alpha;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_1_binding_0_fs;
layout(std140) uniform Level_block_2Fragment { Level _group_1_binding_2_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in float _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in uvec4 _vs2fs_location4;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_3 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_3 = (v.y <= 0.0);
} else {
local_3 = true;
}
bool _e19 = local_3;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_4 = false;
if (!((slant == 0.0))) {
local_4 = (half_2.y <= 0.0);
} else {
local_4 = true;
}
bool _e13 = local_4;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_5 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_5 = (c.w > c.y);
} else {
local_5 = false;
}
bool _e13 = local_5;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_1 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_1 & 255u)), float(((lo_1 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_1 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_6 = (2 * n);
m_1 = (k_1 % p_6);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_6);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_6 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
vec2 half_4 = (i_1.rect.zw * 0.5);
float _e16 = sd_rounded((screen - (i_1.rect.xy + half_4)), half_4, i_1.radii);
vec4 _e26 = _group_0_binding_0_fs.flags;
float _e28 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e26.zw);
float cov = ((clamp((0.5 - _e16), 0.0, 1.0) * _e28) * i_1.alpha);
vec4 _e36 = _group_1_binding_2_fs.place;
vec4 _e41 = _group_1_binding_2_fs.place;
vec4 col = textureLod(_group_1_binding_0_fs, vec2(((screen - _e36.xy) / _e41.zw)), 0.0);
_fs2p_location0 = (col * cov);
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
struct Level {
vec4 w;
vec4 region;
vec4 map;
vec4 place;
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
float alpha;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out float _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out uvec4 _vs2fs_location4;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_3 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_3 = (v.y <= 0.0);
} else {
local_3 = true;
}
bool _e19 = local_3;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_4 = false;
if (!((slant == 0.0))) {
local_4 = (half_2.y <= 0.0);
} else {
local_4 = true;
}
bool _e13 = local_4;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_5 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_5 = (c.w > c.y);
} else {
local_5 = false;
}
bool _e13 = local_5;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_1 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_1 & 255u)), float(((lo_1 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_1 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_6 = (2 * n);
m_1 = (k_1 % p_6);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_6);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_6 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location6, _p2vs_location7);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), 0.0, vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
lo = (i.rect.xy - vec2(1.0));
vec2 _e16 = lo;
hi = (_e16 + (i.rect.zw + vec2(2.0)));
bool clip_finite = all(lessThan((floatBitsToUint(i.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e33 = lo;
vec2 _e34 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e33, _e34)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e47 = local;
if (_e47) {
if (!((i.clip.z <= i.clip.x))) {
local_1 = (i.clip.w <= i.clip.y);
} else {
local_1 = true;
}
bool _e62 = local_1;
if (_e62) {
vec2 _e63 = lo;
hi = _e63;
} else {
vec2 _e64 = lo;
lo = max(_e64, (i.clip.xy - vec2(1.0)));
vec2 _e71 = hi;
hi = min(_e71, (i.clip.zw + vec2(1.0)));
float _e79 = hi.x;
float _e81 = lo.x;
if (!((_e79 <= _e81))) {
float _e87 = hi.y;
float _e89 = lo.y;
local_2 = (_e87 <= _e89);
} else {
local_2 = true;
}
bool _e92 = local_2;
if (_e92) {
vec2 _e93 = lo;
hi = _e93;
}
}
}
vec2 _e94 = lo;
vec2 _e95 = hi;
vec2 p_7 = mix(_e94, _e95, greaterThan(corner, vec2(0.5)));
vec2 _e102 = _group_0_binding_0_vs.viewport;
vec4 _e104 = _group_0_binding_3_vs;
float _e108 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e108 > 0.0) ? _e104.zw : _e102);
vec4 _e113 = _group_0_binding_3_vs;
vec2 local_6 = (p_7 - _e113.xy);
o.pos = vec4((((local_6.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_6.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.alpha = i.fill.w;
o.clip = i.clip;
o.fade = i.fade;
Out _e146 = o;
gl_Position = _e146.pos;
_vs2fs_location0 = _e146.rect;
_vs2fs_location1 = _e146.radii;
_vs2fs_location2 = _e146.alpha;
_vs2fs_location3 = _e146.clip;
_vs2fs_location4 = _e146.fade;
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
vec2 local_p;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in uvec4 _vs2fs_location7;
smooth in vec2 _vs2fs_location8;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_9 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_9 = (v.y <= 0.0);
} else {
local_9 = true;
}
bool _e19 = local_9;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_10 = false;
if (!((slant == 0.0))) {
local_10 = (half_2.y <= 0.0);
} else {
local_10 = true;
}
bool _e13 = local_10;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_1 = (nx - _e32);
if ((span_1 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_1));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_11 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_11 = (c.w > c.y);
} else {
local_11 = false;
}
bool _e13 = local_11;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float filtered_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 filtered_texel(ivec2 t, vec2 size, bool clamp_unit) {
bool local_12 = false;
if (!(any(lessThan(t, ivec2(0))))) {
local_12 = any(greaterThanEqual(t, ivec2(size)));
} else {
local_12 = true;
}
bool _e14 = local_12;
if (_e14) {
return vec4(0.0);
}
vec4 c_5 = texelFetch(_group_0_binding_2_fs, t, 0);
return (clamp_unit ? clamp(c_5, vec4(0.0), vec4(1.0)) : c_5);
}
vec4 filtered_bilinear(vec2 p_7, vec2 span, vec2 fw, bool sharp, bool additive) {
vec2 local_13 = (p_7 - vec2(0.5));
vec2 base = floor(local_13);
vec2 frac_p = (local_13 - base);
vec2 sharp_f = clamp((((frac_p - vec2(0.5)) / clamp(fw, vec2(1e-5), vec2(1.0))) + vec2(0.5)), vec2(0.0), vec2(1.0));
vec2 f_1 = (sharp ? sharp_f : frac_p);
ivec2 t0_ = ivec2(base);
vec4 _e29 = filtered_texel(t0_, span, additive);
vec4 _e34 = filtered_texel((t0_ + ivec2(1, 0)), span, additive);
vec4 _e41 = filtered_texel((t0_ + ivec2(0, 1)), span, additive);
vec4 _e46 = filtered_texel((t0_ + ivec2(1, 1)), span, additive);
return mix(mix(_e29, _e34, f_1.x), mix(_e41, _e46, f_1.x), f_1.y);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8);
bool local = false;
bool local_1 = false;
bool local_2 = false;
bool local_3 = false;
bool local_4 = false;
bool local_5 = false;
bool local_6 = false;
bool local_7 = false;
vec4 color = vec4(0.0);
bool local_8 = false;
vec4 sampled = vec4(0.0);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
bool is_persp = (i_1.params.w == 5.0);
float a_2 = i_1.border.x;
float b = i_1.border.y;
float c_6 = i_1.border.z;
float d_2 = i_1.border.w;
float det = ((a_2 * d_2) - (b * c_6));
float norm_sq = ((((a_2 * a_2) + (b * b)) + (c_6 * c_6)) + (d_2 * d_2));
if (!(is_persp)) {
local = (abs(det) <= (1e-12 * max(norm_sq, 1.0)));
} else {
local = false;
}
bool singular = local;
if (is_persp) {
local_1 = (i_1.pos.w <= 1e-6);
} else {
local_1 = false;
}
bool behind = local_1;
float safe_det = (singular ? 1.0 : det);
vec2 q_2 = (screen - i_1.uv.xy);
vec2 aff_p = ((vec2(((d_2 * q_2.x) - (b * q_2.y)), ((-(c_6) * q_2.x) + (a_2 * q_2.y))) / vec2(safe_det)) - i_1.rect.xy);
vec2 p_raw = (is_persp ? i_1.local_p : aff_p);
if ((i_1.uv.z > 0.0)) {
local_2 = (i_1.uv.w > 0.0);
} else {
local_2 = false;
}
bool _e83 = local_2;
if (_e83) {
local_3 = (i_1.rect.z > 0.0);
} else {
local_3 = false;
}
bool _e91 = local_3;
if (_e91) {
local_4 = (i_1.rect.w > 0.0);
} else {
local_4 = false;
}
bool scaled = local_4;
vec2 span_2 = (scaled ? i_1.uv.zw : i_1.rect.zw);
vec2 safe_rw = (scaled ? i_1.rect.zw : vec2(1.0));
vec2 p_9 = (scaled ? ((p_raw * span_2) / safe_rw) : p_raw);
vec2 dpx = dFdx(p_9);
vec2 dpy = dFdy(p_9);
if (!(behind)) {
local_5 = singular;
} else {
local_5 = true;
}
bool _e119 = local_5;
if (!(_e119)) {
local_6 = (span_2.x <= 0.0);
} else {
local_6 = true;
}
bool _e127 = local_6;
if (!(_e127)) {
local_7 = (span_2.y <= 0.0);
} else {
local_7 = true;
}
bool _e135 = local_7;
if (_e135) {
discard;
}
vec2 fw_1 = max(vec2(length(vec2(dpx.x, dpy.x)), length(vec2(dpx.y, dpy.y))), vec2(1e-5));
float rho = max(length(dpx), length(dpy));
uint flags = uint((max(i_1.params.x, 0.0) + 0.5));
bool additive_1 = ((flags & 1u) != 0u);
uint filter_mode = ((flags >> 9u) & 3u);
bool has_mips = ((flags & 2048u) != 0u);
if (has_mips) {
local_8 = (rho > 1.0);
} else {
local_8 = false;
}
bool _e176 = local_8;
if (_e176) {
vec2 dims = max(vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy)), vec2(1.0));
vec2 half_span = (span_2 * 0.5);
vec2 uv_lo = min(vec2(0.5), half_span);
vec2 uv_hi = max((span_2 - vec2(0.5)), half_span);
vec2 uv = (clamp(p_9, uv_lo, uv_hi) / dims);
vec4 _e199 = textureGrad(_group_0_binding_2_fs, vec2(uv), (dpx / dims), (dpy / dims));
sampled = _e199;
if (additive_1) {
vec4 _e201 = sampled;
sampled = clamp(_e201, vec4(0.0), vec4(1.0));
}
vec2 edge_lo = clamp(((p_9 / fw_1) + vec2(0.5)), vec2(0.0), vec2(1.0));
vec2 edge_hi = clamp((((span_2 - p_9) / fw_1) + vec2(0.5)), vec2(0.0), vec2(1.0));
vec4 _e226 = sampled;
color = (_e226 * (((edge_lo.x * edge_lo.y) * edge_hi.x) * edge_hi.y));
} else {
if ((filter_mode == 1u)) {
vec4 _e239 = filtered_texel(ivec2(floor(p_9)), span_2, additive_1);
color = _e239;
} else {
vec4 _e242 = filtered_bilinear(p_9, span_2, fw_1, (filter_mode == 2u), additive_1);
color = _e242;
}
}
vec4 _e243 = color;
vec4 _e251 = _group_0_binding_0_fs.flags;
float _e253 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e251.zw);
float _e256 = filtered_hole_alpha(screen, i_1.radii);
_fs2p_location0 = (((_e243 * i_1.fill.w) * _e253) * _e256);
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
vec2 local_p;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out uvec4 _vs2fs_location7;
smooth out vec2 _vs2fs_location8;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_9 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_9 = (v.y <= 0.0);
} else {
local_9 = true;
}
bool _e19 = local_9;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_10 = false;
if (!((slant == 0.0))) {
local_10 = (half_2.y <= 0.0);
} else {
local_10 = true;
}
bool _e13 = local_10;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span_1 = (nx - _e32);
if ((span_1 > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span_1));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_11 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_11 = (c.w > c.y);
} else {
local_11 = false;
}
bool _e13 = local_11;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float filtered_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), vec2(0.0));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 lo_1 = (i.rect.xy - vec2(1.0));
vec2 hi_1 = ((i.rect.xy + i.rect.zw) + vec2(1.0));
vec2 p_9 = mix(lo_1, hi_1, greaterThan(corner, vec2(0.5)));
bool is_persp = (i.params.w == 5.0);
float sx = (((i.border.x * p_9.x) + (i.border.y * p_9.y)) + i.uv.x);
float sy = (((i.border.z * p_9.x) + (i.border.w * p_9.y)) + i.uv.y);
float w_2 = (is_persp ? (((i.fill.x * p_9.x) + (i.fill.y * p_9.y)) + i.fill.z) : 1.0);
vec2 _e71 = _group_0_binding_0_vs.viewport;
vec4 _e73 = _group_0_binding_3_vs;
float _e77 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e77 > 0.0) ? _e73.zw : _e71);
float _e83 = _group_0_binding_3_vs.x;
float local_x = (sx - (_e83 * w_2));
float _e88 = _group_0_binding_3_vs.y;
float local_y = (sy - (_e88 * w_2));
o.pos = vec4((((local_x / size_px.x) * 2.0) - w_2), (w_2 - ((local_y / size_px.y) * 2.0)), 0.0, w_2);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.border = i.border;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
o.local_p = (p_9 - i.rect.xy);
Out _e125 = o;
gl_Position = _e125.pos;
_vs2fs_location0 = _e125.rect;
_vs2fs_location1 = _e125.radii;
_vs2fs_location2 = _e125.fill;
_vs2fs_location3 = _e125.border;
_vs2fs_location4 = _e125.params;
_vs2fs_location5 = _e125.uv;
_vs2fs_location6 = _e125.clip;
_vs2fs_location7 = _e125.fade;
_vs2fs_location8 = _e125.local_p;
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in uvec4 _vs2fs_location7;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_5 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_5 = (v.y <= 0.0);
} else {
local_5 = true;
}
bool _e19 = local_5;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_6 = false;
if (!((slant == 0.0))) {
local_6 = (half_2.y <= 0.0);
} else {
local_6 = true;
}
bool _e13 = local_6;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_6 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_6), p_2.y), vec2((hx * c_6), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_7 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_7 = (c.w > c.y);
} else {
local_7 = false;
}
bool _e13 = local_7;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_4 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_4 & 255u)), float(((lo_4 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_4 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float blur_atlas_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 load_atlas_clamped(ivec2 coord, ivec2 src_origin, ivec2 src_size) {
bool local_8 = false;
if (!(any(lessThan(coord, ivec2(0))))) {
local_8 = any(greaterThanEqual(coord, src_size));
} else {
local_8 = true;
}
bool _e13 = local_8;
if (_e13) {
return vec4(0.0);
}
vec4 _e19 = texelFetch(_group_0_binding_2_fs, (src_origin + coord), 0);
return clamp(_e19, vec4(0.0), vec4(1.0));
}
vec4 sample_atlas_tile(vec2 p_7, vec2 lo_1, vec2 size, vec2 inv_dim, bool additive) {
vec2 local_9 = (p_7 - lo_1);
if (additive) {
ivec2 src_origin_1 = ivec2((lo_1 + vec2(0.5)));
ivec2 src_size_1 = ivec2((size + vec2(0.5)));
vec2 q_2 = (local_9 - vec2(0.5));
ivec2 base = ivec2(floor(q_2));
vec2 frac = (q_2 - vec2(base));
vec4 _e21 = load_atlas_clamped(base, src_origin_1, src_size_1);
vec4 _e26 = load_atlas_clamped((base + ivec2(1, 0)), src_origin_1, src_size_1);
vec4 _e31 = load_atlas_clamped((base + ivec2(0, 1)), src_origin_1, src_size_1);
vec4 _e36 = load_atlas_clamped((base + ivec2(1, 1)), src_origin_1, src_size_1);
return mix(mix(_e21, _e26, frac.x), mix(_e31, _e36, frac.x), frac.y);
}
vec2 edge_2 = (clamp((local_9 + vec2(0.5)), vec2(0.0), vec2(1.0)) * clamp(((size + vec2(0.5)) - local_9), vec2(0.0), vec2(1.0)));
vec2 hi_center = max((size - vec2(0.5)), vec2(0.5));
vec2 clamped = (lo_1 + clamp(local_9, vec2(0.5), hi_center));
vec4 _e75 = textureLod(_group_0_binding_2_fs, vec2((clamped * inv_dim)), 0.0);
return (_e75 * (edge_2.x * edge_2.y));
}
vec4 sample_row3_(vec2 c_4, vec2 lo_2, vec2 size_1, vec2 inv_dim_1, float o1_, float w0_, float w1_, bool additive_1) {
vec4 _e8 = sample_atlas_tile(c_4, lo_2, size_1, inv_dim_1, additive_1);
vec4 _e13 = sample_atlas_tile((c_4 + vec2(o1_, 0.0)), lo_2, size_1, inv_dim_1, additive_1);
vec4 _e17 = sample_atlas_tile((c_4 - vec2(o1_, 0.0)), lo_2, size_1, inv_dim_1, additive_1);
return ((_e8 * w0_) + ((_e13 + _e17) * w1_));
}
vec4 sample_row5_(vec2 c_5, vec2 lo_3, vec2 size_2, vec2 inv_dim_2, float o1_1, float o2_, float w0_1, float w1_1, float w2_, bool additive_2) {
vec4 _e10 = sample_row3_(c_5, lo_3, size_2, inv_dim_2, o1_1, w0_1, w1_1, additive_2);
vec4 _e14 = sample_atlas_tile((c_5 + vec2(o2_, 0.0)), lo_3, size_2, inv_dim_2, additive_2);
vec4 _e18 = sample_atlas_tile((c_5 - vec2(o2_, 0.0)), lo_3, size_2, inv_dim_2, additive_2);
return (_e10 + ((_e14 + _e18) * w2_));
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7);
bool local_3 = false;
vec4 color = vec4(0.0);
int y = 1;
float b = 0.0;
bool local_4 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
vec2 p_9 = (screen - i_1.rect.xy);
if (!(any(lessThan(p_9, vec2(0.0))))) {
local_3 = any(greaterThanEqual(p_9, i_1.rect.zw));
} else {
local_3 = true;
}
bool _e22 = local_3;
if (_e22) {
discard;
}
vec4 _e29 = _group_0_binding_0_fs.flags;
float _e31 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e29.zw);
float _e34 = blur_atlas_hole_alpha(screen, i_1.radii);
float mask = ((i_1.fill.w * _e31) * _e34);
if ((mask <= 0.0)) {
discard;
}
vec2 lo_5 = i_1.uv.xy;
vec2 size_3 = i_1.uv.zw;
uint mode_1 = uint((i_1.params.w + 0.5));
vec2 src_local = (p_9 * (size_3 / i_1.rect.zw));
vec2 center = (lo_5 + src_local);
vec2 inv_dim_3 = (vec2(1.0) / vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy)));
if ((mode_1 == 1u)) {
bool additive_3 = (i_1.params.x > 0.5);
float w0_2 = i_1.params.z;
float o1_2 = i_1.border.x;
float w1_2 = i_1.border.y;
float o2_1 = i_1.border.z;
float w2_1 = i_1.border.w;
if ((w2_1 <= 0.0)) {
vec4 _e77 = sample_row3_(center, lo_5, size_3, inv_dim_3, o1_2, w0_2, w1_2, additive_3);
vec4 _e82 = sample_row3_((center + vec2(0.0, o1_2)), lo_5, size_3, inv_dim_3, o1_2, w0_2, w1_2, additive_3);
vec4 _e86 = sample_row3_((center - vec2(0.0, o1_2)), lo_5, size_3, inv_dim_3, o1_2, w0_2, w1_2, additive_3);
color = ((_e77 * w0_2) + ((_e82 + _e86) * w1_2));
} else {
vec4 _e90 = sample_row5_(center, lo_5, size_3, inv_dim_3, o1_2, o2_1, w0_2, w1_2, w2_1, additive_3);
vec4 _e95 = sample_row5_((center + vec2(0.0, o1_2)), lo_5, size_3, inv_dim_3, o1_2, o2_1, w0_2, w1_2, w2_1, additive_3);
vec4 _e99 = sample_row5_((center - vec2(0.0, o1_2)), lo_5, size_3, inv_dim_3, o1_2, o2_1, w0_2, w1_2, w2_1, additive_3);
vec4 _e106 = sample_row5_((center + vec2(0.0, o2_1)), lo_5, size_3, inv_dim_3, o1_2, o2_1, w0_2, w1_2, w2_1, additive_3);
vec4 _e110 = sample_row5_((center - vec2(0.0, o2_1)), lo_5, size_3, inv_dim_3, o1_2, o2_1, w0_2, w1_2, w2_1, additive_3);
color = (((_e90 * w0_2) + ((_e95 + _e99) * w1_2)) + ((_e106 + _e110) * w2_1));
}
} else {
if ((mode_1 == 2u)) {
float w0_3 = i_1.params.z;
float o1_3 = i_1.border.x;
float w1_3 = i_1.border.y;
float o2_2 = i_1.border.z;
float w2_2 = i_1.border.w;
float o3_ = i_1.fill.x;
float w3_ = i_1.fill.y;
float o4_ = i_1.fill.z;
float w4_ = i_1.params.y;
float w5_ = max(0.0, ((0.5 * (1.0 - w0_3)) - (((w1_3 + w2_2) + w3_) + w4_)));
vec4 _e145 = sample_atlas_tile(center, lo_5, size_3, inv_dim_3, false);
color = (_e145 * w0_3);
if ((w1_3 > 0.0)) {
vec2 off = vec2(0.0, o1_3);
vec4 _e151 = color;
vec4 _e154 = sample_atlas_tile((center + off), lo_5, size_3, inv_dim_3, false);
vec4 _e157 = sample_atlas_tile((center - off), lo_5, size_3, inv_dim_3, false);
color = (_e151 + ((_e154 + _e157) * w1_3));
}
if ((w2_2 > 0.0)) {
vec2 off_1 = vec2(0.0, o2_2);
vec4 _e165 = color;
vec4 _e168 = sample_atlas_tile((center + off_1), lo_5, size_3, inv_dim_3, false);
vec4 _e171 = sample_atlas_tile((center - off_1), lo_5, size_3, inv_dim_3, false);
color = (_e165 + ((_e168 + _e171) * w2_2));
}
if ((w3_ > 0.0)) {
vec2 off_2 = vec2(0.0, o3_);
vec4 _e179 = color;
vec4 _e182 = sample_atlas_tile((center + off_2), lo_5, size_3, inv_dim_3, false);
vec4 _e185 = sample_atlas_tile((center - off_2), lo_5, size_3, inv_dim_3, false);
color = (_e179 + ((_e182 + _e185) * w3_));
}
if ((w4_ > 0.0)) {
vec2 off_3 = vec2(0.0, o4_);
vec4 _e193 = color;
vec4 _e196 = sample_atlas_tile((center + off_3), lo_5, size_3, inv_dim_3, false);
vec4 _e199 = sample_atlas_tile((center - off_3), lo_5, size_3, inv_dim_3, false);
color = (_e193 + ((_e196 + _e199) * w4_));
}
if ((w5_ > 1e-6)) {
vec2 off_4 = vec2(0.0, 9.0);
vec4 _e208 = color;
vec4 _e211 = sample_atlas_tile((center + off_4), lo_5, size_3, inv_dim_3, false);
vec4 _e214 = sample_atlas_tile((center - off_4), lo_5, size_3, inv_dim_3, false);
color = (_e208 + ((_e211 + _e214) * w5_));
}
} else {
if ((mode_1 == 3u)) {
vec4 _e221 = sample_atlas_tile(center, lo_5, size_3, inv_dim_3, false);
color = _e221;
} else {
if ((mode_1 == 4u)) {
float inv_2sigma2_ = i_1.border.x;
float inv_norm = i_1.border.y;
int radius = min(int((i_1.border.z + 0.5)), 48);
vec4 _e236 = sample_atlas_tile(center, lo_5, size_3, inv_dim_3, false);
color = (_e236 * inv_norm);
while(true) {
int _e240 = y;
if ((_e240 > radius)) {
break;
}
int _e242 = y;
float yf = float(_e242);
float a_2 = exp(((yf * yf) * inv_2sigma2_));
b = 0.0;
int _e249 = y;
if ((_e249 < radius)) {
float y1_ = (yf + 1.0);
b = exp(((y1_ * y1_) * inv_2sigma2_));
}
float _e256 = b;
float w_2 = (a_2 + _e256);
if ((w_2 > 0.0)) {
float _e260 = b;
vec2 off_5 = vec2(0.0, (yf + (_e260 / w_2)));
float tap_w = (w_2 * inv_norm);
vec4 _e266 = color;
vec4 _e269 = sample_atlas_tile((center + off_5), lo_5, size_3, inv_dim_3, false);
vec4 _e272 = sample_atlas_tile((center - off_5), lo_5, size_3, inv_dim_3, false);
color = (_e266 + ((_e269 + _e272) * tap_w));
}
int _e276 = y;
y = (_e276 + 2);
}
} else {
if (all(equal(size_3, i_1.rect.zw))) {
local_4 = all(equal(fract(i_1.rect.xy), vec2(0.0)));
} else {
local_4 = false;
}
bool one_to_one = local_4;
if (one_to_one) {
ivec2 texel = (ivec2(floor(p_9)) + ivec2((lo_5 + vec2(0.5))));
vec4 _e303 = texelFetch(_group_0_binding_2_fs, texel, 0);
color = _e303;
} else {
vec4 _e305 = sample_atlas_tile(center, lo_5, size_3, inv_dim_3, false);
color = _e305;
}
}
}
}
}
vec4 _e306 = color;
_fs2p_location0 = (_e306 * mask);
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out uvec4 _vs2fs_location7;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_5 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_5 = (v.y <= 0.0);
} else {
local_5 = true;
}
bool _e19 = local_5;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_6 = false;
if (!((slant == 0.0))) {
local_6 = (half_2.y <= 0.0);
} else {
local_6 = true;
}
bool _e13 = local_6;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_6 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_6), p_2.y), vec2((hx * c_6), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_7 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_7 = (c.w > c.y);
} else {
local_7 = false;
}
bool _e13 = local_7;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_4 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_4 & 255u)), float(((lo_4 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_4 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float blur_atlas_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
lo = i.rect.xy;
vec2 _e13 = lo;
hi = (_e13 + i.rect.zw);
bool clip_finite = all(lessThan((floatBitsToUint(i.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e27 = lo;
vec2 _e28 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e27, _e28)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e41 = local;
if (_e41) {
if (!((i.clip.z <= i.clip.x))) {
local_1 = (i.clip.w <= i.clip.y);
} else {
local_1 = true;
}
bool _e56 = local_1;
if (_e56) {
vec2 _e57 = lo;
hi = _e57;
} else {
vec2 _e58 = lo;
lo = max(_e58, (i.clip.xy - vec2(1.0)));
vec2 _e65 = hi;
hi = min(_e65, (i.clip.zw + vec2(1.0)));
float _e73 = hi.x;
float _e75 = lo.x;
if (!((_e73 <= _e75))) {
float _e81 = hi.y;
float _e83 = lo.y;
local_2 = (_e81 <= _e83);
} else {
local_2 = true;
}
bool _e86 = local_2;
if (_e86) {
vec2 _e87 = lo;
hi = _e87;
}
}
}
vec2 _e88 = lo;
vec2 _e89 = hi;
vec2 screen = mix(_e88, _e89, greaterThan(corner, vec2(0.5)));
vec2 _e96 = _group_0_binding_0_vs.viewport;
vec4 _e98 = _group_0_binding_3_vs;
float _e102 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e102 > 0.0) ? _e98.zw : _e96);
vec4 _e107 = _group_0_binding_3_vs;
vec2 local_9 = (screen - _e107.xy);
o.pos = vec4((((local_9.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_9.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.border = i.border;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
Out _e145 = o;
gl_Position = _e145.pos;
_vs2fs_location0 = _e145.rect;
_vs2fs_location1 = _e145.radii;
_vs2fs_location2 = _e145.fill;
_vs2fs_location3 = _e145.border;
_vs2fs_location4 = _e145.params;
_vs2fs_location5 = _e145.uv;
_vs2fs_location6 = _e145.clip;
_vs2fs_location7 = _e145.fade;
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
struct MaskUniforms {
vec4 box_center_axis;
uvec4 mask_meta;
vec4 stops[8];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform MaskUniforms_block_2Fragment { MaskUniforms _group_1_binding_0_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in uvec4 _vs2fs_location6;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_1 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_1 = (v.y <= 0.0);
} else {
local_1 = true;
}
bool _e19 = local_1;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_2 = false;
if (!((slant == 0.0))) {
local_2 = (half_2.y <= 0.0);
} else {
local_2 = true;
}
bool _e13 = local_2;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_3 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_3 = (c.w > c.y);
} else {
local_3 = false;
}
bool _e13 = local_3;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_7 = (2 * n);
m_1 = (k_1 % p_7);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_7);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_7 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec2 mask_stop(uint idx) {
vec4 v_2 = _group_1_binding_0_fs.stops[min((idx >> 1u), 7u)];
return (((idx & 1u) != 0u) ? v_2.zw : v_2.xy);
}
float eval_mask_alpha(vec2 screen) {
vec2 prev = vec2(0.0);
uint k_2 = 1u;
uint _e4 = _group_1_binding_0_fs.mask_meta.x;
uint count = min(_e4, 16u);
if ((count == 0u)) {
return 1.0;
}
vec2 _e11 = mask_stop(0u);
if ((count == 1u)) {
return clamp(_e11.y, 0.0, 1.0);
}
vec4 _e20 = _group_1_binding_0_fs.box_center_axis;
vec4 _e25 = _group_1_binding_0_fs.box_center_axis;
float t_2 = (0.5 + dot((screen - _e20.xy), _e25.zw));
if ((t_2 < _e11.x)) {
return clamp(_e11.y, 0.0, 1.0);
}
vec2 _e38 = mask_stop((count - 1u));
if ((t_2 >= _e38.x)) {
return clamp(_e38.y, 0.0, 1.0);
}
prev = _e11;
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e79 = k_2;
k_2 = (_e79 + 1u);
}
loop_init_3 = false;
uint _e48 = k_2;
if ((_e48 < 16u)) {
} else {
break;
}
{
uint _e51 = k_2;
if ((_e51 >= count)) {
break;
}
uint _e53 = k_2;
vec2 _e54 = mask_stop(_e53);
if ((t_2 < _e54.x)) {
float _e59 = prev.x;
float span_1 = (_e54.x - _e59);
float _e62 = prev.x;
float u_1 = ((span_1 > 1e-6) ? clamp(((t_2 - _e62) / span_1), 0.0, 1.0) : 0.0);
float _e73 = prev.y;
return clamp(mix(_e73, _e54.y, u_1), 0.0, 1.0);
}
prev = _e54;
}
}
return clamp(_e38.y, 0.0, 1.0);
}
float mask_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 mask_layer_load(ivec2 t, bool clamp_unit) {
vec4 c_5 = texelFetch(_group_0_binding_2_fs, t, 0);
return (clamp_unit ? clamp(c_5, vec4(0.0), vec4(1.0)) : c_5);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6);
bool local = false;
vec4 color = vec4(0.0);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen_1 = (i_1.pos.xy + _e4.xy);
vec2 p_8 = (screen_1 - i_1.rect.xy);
if (!(any(lessThan(p_8, vec2(0.0))))) {
local = any(greaterThanEqual(p_8, i_1.rect.zw));
} else {
local = true;
}
bool _e22 = local;
if (_e22) {
discard;
}
bool additive = (i_1.params.x == 1.0);
if ((i_1.uv.z > 0.0)) {
vec2 local_4 = (((p_8 * i_1.uv.zw) / i_1.rect.zw) - vec2(0.5));
ivec2 hi_1 = max((ivec2(i_1.uv.zw) - ivec2(1)), ivec2(0));
vec2 base = floor(local_4);
vec2 f_1 = (local_4 - base);
ivec2 t0_ = min(max(ivec2(base), ivec2(0)), hi_1);
ivec2 t1_ = min(max((ivec2(base) + ivec2(1, 1)), ivec2(0)), hi_1);
vec4 _e64 = mask_layer_load(t0_, additive);
vec4 _e68 = mask_layer_load(ivec2(t1_.x, t0_.y), additive);
vec4 _e74 = mask_layer_load(ivec2(t0_.x, t1_.y), additive);
vec4 _e75 = mask_layer_load(t1_, additive);
color = mix(mix(_e64, _e68, f_1.x), mix(_e74, _e75, f_1.x), f_1.y);
} else {
vec4 _e82 = mask_layer_load(ivec2(floor(p_8)), additive);
color = _e82;
}
float _e85 = eval_mask_alpha(screen_1);
vec4 _e91 = _group_0_binding_0_fs.flags;
float _e93 = clip_alpha_stops(screen_1, i_1.clip, i_1.fade, _e91.zw);
float _e96 = mask_hole_alpha(screen_1, i_1.radii);
float alpha_1 = (((i_1.fill.w * _e85) * _e93) * _e96);
vec4 _e98 = color;
_fs2p_location0 = (_e98 * alpha_1);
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
struct MaskUniforms {
vec4 box_center_axis;
uvec4 mask_meta;
vec4 stops[8];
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out uvec4 _vs2fs_location6;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_1 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_1 = (v.y <= 0.0);
} else {
local_1 = true;
}
bool _e19 = local_1;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_2 = false;
if (!((slant == 0.0))) {
local_2 = (half_2.y <= 0.0);
} else {
local_2 = true;
}
bool _e13 = local_2;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_2.x + (t_1 * p_2.y)) * c_4), p_2.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_3 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_3 = (c.w > c.y);
} else {
local_3 = false;
}
bool _e13 = local_3;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_7 = (2 * n);
m_1 = (k_1 % p_7);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_7);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_7 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float mask_hole_alpha(vec2 p_6, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 lo_1 = (i.rect.xy - vec2(1.0));
vec2 hi_1 = ((i.rect.xy + i.rect.zw) + vec2(1.0));
vec2 screen_1 = mix(lo_1, hi_1, greaterThan(corner, vec2(0.5)));
vec2 _e29 = _group_0_binding_0_vs.viewport;
vec4 _e31 = _group_0_binding_3_vs;
float _e35 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e35 > 0.0) ? _e31.zw : _e29);
vec4 _e40 = _group_0_binding_3_vs;
vec2 local_4 = (screen_1 - _e40.xy);
o.pos = vec4((((local_4.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_4.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
Out _e76 = o;
gl_Position = _e76.pos;
_vs2fs_location0 = _e76.rect;
_vs2fs_location1 = _e76.radii;
_vs2fs_location2 = _e76.fill;
_vs2fs_location3 = _e76.params;
_vs2fs_location4 = _e76.uv;
_vs2fs_location5 = _e76.clip;
_vs2fs_location6 = _e76.fade;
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
struct BackdropCompositeUniform {
vec4 place;
vec4 r_row;
vec4 g_row;
vec4 b_row;
vec4 a_row;
vec4 bias;
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
float alpha;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_1_binding_0_fs;
layout(std140) uniform BackdropCompositeUniform_block_2Fragment { BackdropCompositeUniform _group_1_binding_2_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in float _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in uvec4 _vs2fs_location4;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_3 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_3 = (v_1.y <= 0.0);
} else {
local_3 = true;
}
bool _e19 = local_3;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_4 = false;
if (!((slant == 0.0))) {
local_4 = (half_2.y <= 0.0);
} else {
local_4 = true;
}
bool _e13 = local_4;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_5 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_5), p_2.y), vec2((hx * c_5), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_3 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_3;
}
return ((x_3 * x_3) * (3.0 - (2.0 * x_3)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_4 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_4 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_4 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_5 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_5 = (c.w > c.y);
} else {
local_5 = false;
}
bool _e13 = local_5;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_1 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_1 & 255u)), float(((lo_1 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_1 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_6 = (2 * n);
m_1 = (k_1 % p_6);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_6);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_6 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec3 srgb_encode_pos(vec3 v) {
vec3 a_2 = max(v, vec3(0.0));
return mix(((1.055 * pow(max(a_2, vec3(1e-6)), vec3(0.41666666))) - vec3(0.055)), (a_2 * 12.92), lessThanEqual(a_2, vec3(0.0031308)));
}
vec3 extended_srgb_encode(vec3 x_1) {
vec3 _e2 = srgb_encode_pos(abs(x_1));
return mix(_e2, -(_e2), lessThan(x_1, vec3(0.0)));
}
vec3 srgb_decode(vec3 x_2) {
vec3 v_3 = max(x_2, vec3(0.0));
return mix(pow(((v_3 + vec3(0.055)) / vec3(1.055)), vec3(2.4)), (v_3 / vec3(12.92)), lessThanEqual(v_3, vec3(0.04045)));
}
vec4 apply_color_matrix_premul(vec4 c_4, bool srgb) {
vec4 straight = vec4(0.0);
float a_3 = c_4.w;
if ((a_3 <= 1e-6)) {
float _e8 = _group_1_binding_2_fs.bias.w;
if ((_e8 <= 0.0)) {
return vec4(0.0);
}
vec4 _e15 = _group_1_binding_2_fs.bias;
vec4 res = clamp(_e15, vec4(0.0), vec4(1.0));
float oa = res.w;
if (srgb) {
return vec4((res.xyz * oa), oa);
}
vec3 _e26 = srgb_decode(res.xyz);
return vec4((_e26 * oa), oa);
}
float inv_a = (1.0 / a_3);
vec3 unpremul = (c_4.xyz * inv_a);
if (srgb) {
straight = vec4(unpremul, clamp(a_3, 0.0, 1.0));
} else {
vec3 _e38 = extended_srgb_encode(unpremul);
straight = vec4(_e38, clamp(a_3, 0.0, 1.0));
}
vec4 _e45 = _group_1_binding_2_fs.r_row;
vec4 _e46 = straight;
vec4 _e50 = _group_1_binding_2_fs.g_row;
vec4 _e51 = straight;
vec4 _e55 = _group_1_binding_2_fs.b_row;
vec4 _e56 = straight;
vec4 _e60 = _group_1_binding_2_fs.a_row;
vec4 _e61 = straight;
vec4 _e66 = _group_1_binding_2_fs.bias;
vec4 filtered = clamp((vec4(dot(_e45, _e46), dot(_e50, _e51), dot(_e55, _e56), dot(_e60, _e61)) + _e66), vec4(0.0), vec4(1.0));
float oa_1 = filtered.w;
if (srgb) {
return vec4((filtered.xyz * oa_1), oa_1);
}
vec3 _e78 = srgb_decode(filtered.xyz);
return vec4((_e78 * oa_1), oa_1);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4);
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
vec2 half_4 = (i_1.rect.zw * 0.5);
float _e16 = sd_rounded((screen - (i_1.rect.xy + half_4)), half_4, i_1.radii);
vec4 _e26 = _group_0_binding_0_fs.flags;
float _e28 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e26.zw);
float cov = ((clamp((0.5 - _e16), 0.0, 1.0) * _e28) * i_1.alpha);
vec4 _e36 = _group_1_binding_2_fs.place;
vec4 _e41 = _group_1_binding_2_fs.place;
vec4 raw = textureLod(_group_1_binding_0_fs, vec2(((screen - _e36.xy) / _e41.zw)), 0.0);
float _e49 = _group_0_binding_0_fs.flags.x;
vec4 _e52 = apply_color_matrix_premul(raw, (_e49 > 0.5));
_fs2p_location0 = (_e52 * cov);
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
struct BackdropCompositeUniform {
vec4 place;
vec4 r_row;
vec4 g_row;
vec4 b_row;
vec4 a_row;
vec4 bias;
};
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
float alpha;
vec4 clip;
uvec4 fade;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out float _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out uvec4 _vs2fs_location4;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_3 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_3 = (v_1.y <= 0.0);
} else {
local_3 = true;
}
bool _e19 = local_3;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_1, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_1.x > 0.0)) {
r_1 = ((p_1.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_1.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_1, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_1) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_2, vec2 half_2, vec4 radii_1, float slant) {
bool local_4 = false;
if (!((slant == 0.0))) {
local_4 = (half_2.y <= 0.0);
} else {
local_4 = true;
}
bool _e13 = local_4;
if (_e13) {
float _e14 = sd_rounded(p_2, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t) * half_2.y)), 0.0);
float c_5 = inversesqrt((1.0 + (t * t)));
float _e41 = sd_rounded(vec2(((p_2.x + (t * p_2.y)) * c_5), p_2.y), vec2((hx * c_5), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_3 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_3;
}
return ((x_3 * x_3) * (3.0 - (2.0 * x_3)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_4 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_4 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_4 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_3, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_5 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_5 = (c.w > c.y);
} else {
local_5 = false;
}
bool _e13 = local_5;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_3 - c.xy), (c.zw - p_3));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo_1 = uint((stops.x + 0.5));
uint hi_1 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_1 & 255u)), float(((lo_1 >> 16u) & 255u)), float(((hi_1 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_1 >> 8u) & 255u)), float((hi_1 & 255u)), float(((hi_1 >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_3 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_4, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_4, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_6 = (2 * n);
m_1 = (k_1 % p_6);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_6);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_6 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_5, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_5 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec3 srgb_encode_pos(vec3 v) {
vec3 a_2 = max(v, vec3(0.0));
return mix(((1.055 * pow(max(a_2, vec3(1e-6)), vec3(0.41666666))) - vec3(0.055)), (a_2 * 12.92), lessThanEqual(a_2, vec3(0.0031308)));
}
vec3 extended_srgb_encode(vec3 x_1) {
vec3 _e2 = srgb_encode_pos(abs(x_1));
return mix(_e2, -(_e2), lessThan(x_1, vec3(0.0)));
}
vec3 srgb_decode(vec3 x_2) {
vec3 v_3 = max(x_2, vec3(0.0));
return mix(pow(((v_3 + vec3(0.055)) / vec3(1.055)), vec3(2.4)), (v_3 / vec3(12.92)), lessThanEqual(v_3, vec3(0.04045)));
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location6, _p2vs_location7);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), 0.0, vec4(0.0), uvec4(0u));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
lo = (i.rect.xy - vec2(1.0));
vec2 _e16 = lo;
hi = (_e16 + (i.rect.zw + vec2(2.0)));
bool clip_finite = all(lessThan((floatBitsToUint(i.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e33 = lo;
vec2 _e34 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e33, _e34)) & uvec4(2139095040u)), uvec4(1895825408u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e47 = local;
if (_e47) {
if (!((i.clip.z <= i.clip.x))) {
local_1 = (i.clip.w <= i.clip.y);
} else {
local_1 = true;
}
bool _e62 = local_1;
if (_e62) {
vec2 _e63 = lo;
hi = _e63;
} else {
vec2 _e64 = lo;
lo = max(_e64, (i.clip.xy - vec2(1.0)));
vec2 _e71 = hi;
hi = min(_e71, (i.clip.zw + vec2(1.0)));
float _e79 = hi.x;
float _e81 = lo.x;
if (!((_e79 <= _e81))) {
float _e87 = hi.y;
float _e89 = lo.y;
local_2 = (_e87 <= _e89);
} else {
local_2 = true;
}
bool _e92 = local_2;
if (_e92) {
vec2 _e93 = lo;
hi = _e93;
}
}
}
vec2 _e94 = lo;
vec2 _e95 = hi;
vec2 p_7 = mix(_e94, _e95, greaterThan(corner, vec2(0.5)));
vec2 _e102 = _group_0_binding_0_vs.viewport;
vec4 _e104 = _group_0_binding_3_vs;
float _e108 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e108 > 0.0) ? _e104.zw : _e102);
vec4 _e113 = _group_0_binding_3_vs;
vec2 local_6 = (p_7 - _e113.xy);
o.pos = vec4((((local_6.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_6.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect = i.rect;
o.radii = i.radii;
o.alpha = i.fill.w;
o.clip = i.clip;
o.fade = i.fade;
Out _e146 = o;
gl_Position = _e146.pos;
_vs2fs_location0 = _e146.rect;
_vs2fs_location1 = _e146.radii;
_vs2fs_location2 = _e146.alpha;
_vs2fs_location3 = _e146.clip;
_vs2fs_location4 = _e146.fade;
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
vec2 local_p;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in uvec4 _vs2fs_location7;
smooth in vec2 _vs2fs_location8;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_7 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_7 = (v.y <= 0.0);
} else {
local_7 = true;
}
bool _e19 = local_7;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_2, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_2.x > 0.0)) {
r_1 = ((p_2.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_2.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_2, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_2) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_3, vec2 half_2, vec4 radii_1, float slant) {
bool local_8 = false;
if (!((slant == 0.0))) {
local_8 = (half_2.y <= 0.0);
} else {
local_8 = true;
}
bool _e13 = local_8;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_1 * p_3.y)) * c_4), p_3.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_4, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_9 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_9 = (c.w > c.y);
} else {
local_9 = false;
}
bool _e13 = local_9;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c.xy), (c.zw - p_4));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_6, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float affine_hole_alpha(vec2 p_7, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_7 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
vec4 affine_texel(ivec2 t, vec2 size, bool clamp_unit) {
bool local_10 = false;
if (!(any(lessThan(t, ivec2(0))))) {
local_10 = any(greaterThanEqual(t, ivec2(size)));
} else {
local_10 = true;
}
bool _e14 = local_10;
if (_e14) {
return vec4(0.0);
}
vec4 c_5 = texelFetch(_group_0_binding_2_fs, t, 0);
return (clamp_unit ? clamp(c_5, vec4(0.0), vec4(1.0)) : c_5);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8);
vec2 p = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
bool local_3 = false;
vec4 color = vec4(0.0);
bool local_4 = false;
bool local_5 = false;
bool local_6 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
if ((i_1.params.w == 5.0)) {
if ((i_1.pos.w <= 1e-6)) {
discard;
}
p = i_1.local_p;
} else {
float a_2 = i_1.border.x;
float b = i_1.border.y;
float c_6 = i_1.border.z;
float d_2 = i_1.border.w;
float det = ((a_2 * d_2) - (b * c_6));
float norm_sq = ((((a_2 * a_2) + (b * b)) + (c_6 * c_6)) + (d_2 * d_2));
if ((abs(det) <= (1e-12 * max(norm_sq, 1.0)))) {
discard;
}
vec2 q_2 = (screen - i_1.uv.xy);
vec2 inv = (vec2(((d_2 * q_2.x) - (b * q_2.y)), ((-(c_6) * q_2.x) + (a_2 * q_2.y))) / vec2(det));
p = (inv - i_1.rect.xy);
}
if ((i_1.uv.z > 0.0)) {
local = (i_1.uv.w > 0.0);
} else {
local = false;
}
bool _e72 = local;
if (_e72) {
local_1 = (i_1.rect.z > 0.0);
} else {
local_1 = false;
}
bool _e80 = local_1;
if (_e80) {
local_2 = (i_1.rect.w > 0.0);
} else {
local_2 = false;
}
bool scaled = local_2;
vec2 span_1 = (scaled ? i_1.uv.zw : i_1.rect.zw);
if (scaled) {
vec2 _e94 = p;
p = ((_e94 * span_1) / i_1.rect.zw);
}
bool additive = (i_1.params.x == 1.0);
if ((i_1.params.w == 3.0)) {
local_3 = (i_1.fill.x == 1.0);
} else {
local_3 = false;
}
bool hw_bilinear = local_3;
if (hw_bilinear) {
local_4 = !(additive);
} else {
local_4 = false;
}
bool _e120 = local_4;
if (_e120) {
vec2 _e123 = p;
local_5 = all(greaterThanEqual(_e123, vec2(0.5)));
} else {
local_5 = false;
}
bool _e129 = local_5;
if (_e129) {
vec2 _e132 = p;
local_6 = all(lessThanEqual(_e132, (span_1 - vec2(0.5))));
} else {
local_6 = false;
}
bool _e139 = local_6;
if (_e139) {
vec2 dims = vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy));
vec2 _e146 = p;
vec4 _e149 = textureLod(_group_0_binding_2_fs, vec2((_e146 / dims)), 0.0);
color = _e149;
} else {
vec2 _e150 = p;
vec2 local_11 = (_e150 - vec2(0.5));
vec2 base = floor(local_11);
vec2 f_1 = (local_11 - base);
ivec2 t0_ = ivec2(base);
vec4 _e157 = affine_texel(t0_, span_1, additive);
vec4 _e162 = affine_texel((t0_ + ivec2(1, 0)), span_1, additive);
vec4 _e169 = affine_texel((t0_ + ivec2(0, 1)), span_1, additive);
vec4 _e174 = affine_texel((t0_ + ivec2(1, 1)), span_1, additive);
color = mix(mix(_e157, _e162, f_1.x), mix(_e169, _e174, f_1.x), f_1.y);
}
vec4 _e179 = color;
vec4 _e187 = _group_0_binding_0_fs.flags;
float _e189 = clip_alpha_stops(screen, i_1.clip, i_1.fade, _e187.zw);
float _e192 = affine_hole_alpha(screen, i_1.radii);
_fs2p_location0 = (((_e179 * i_1.fill.w) * _e189) * _e192);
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
struct In {
uint vi;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
vec2 local_p;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out uvec4 _vs2fs_location7;
smooth out vec2 _vs2fs_location8;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_7 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v = (vec2(e) - q);
if (!((v.x <= 0.0))) {
local_7 = (v.y <= 0.0);
} else {
local_7 = true;
}
bool _e19 = local_7;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u = ((atan(v.y, v.x) * 1.2732395) - 1.0);
float u2_ = (u * u);
return (length(v) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
}
float sd_rounded(vec2 p_2, vec2 half_1, vec4 radii) {
float r_1 = 0.0;
r_1 = radii.x;
if ((p_2.x > 0.0)) {
r_1 = ((p_2.y > 0.0) ? radii.z : radii.y);
} else {
r_1 = ((p_2.y > 0.0) ? radii.w : radii.x);
}
float _e20 = r_1;
if ((_e20 < 0.0)) {
float _e23 = r_1;
float _e29 = sd_continuous(p_2, half_1, min(-(_e23), min(half_1.x, half_1.y)));
return _e29;
}
float _e30 = r_1;
r_1 = min(_e30, min(half_1.x, half_1.y));
float _e37 = r_1;
vec2 q_1 = ((abs(p_2) - half_1) + vec2(_e37));
float _e50 = r_1;
return ((min(max(q_1.x, q_1.y), 0.0) + length(max(q_1, vec2(0.0)))) - _e50);
}
float sd_slanted(vec2 p_3, vec2 half_2, vec4 radii_1, float slant) {
bool local_8 = false;
if (!((slant == 0.0))) {
local_8 = (half_2.y <= 0.0);
} else {
local_8 = true;
}
bool _e13 = local_8;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_1 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_1) * half_2.y)), 0.0);
float c_4 = inversesqrt((1.0 + (t_1 * t_1)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_1 * p_3.y)) * c_4), p_3.y), vec2((hx * c_4), half_2.y), radii_1);
return _e41;
}
float ramp(float d, float fade) {
if ((fade == 0.0)) {
return clamp((d + 0.5), 0.0, 1.0);
}
float x_1 = clamp((d / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_1;
}
return ((x_1 * x_1) * (3.0 - (2.0 * x_1)));
}
float ramp_stops(float d_1, float fade_1, vec4 ts, vec4 ys) {
float px = 0.0;
float py = 0.0;
uint k = 0u;
if ((fade_1 == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float w_1 = abs(fade_1);
if ((d_1 >= w_1)) {
return 1.0;
}
if ((d_1 <= 0.0)) {
return 0.0;
}
float x_2 = (d_1 / w_1);
bool loop_init = true;
while(true) {
if (!loop_init) {
uint _e42 = k;
k = (_e42 + 1u);
}
loop_init = false;
uint _e24 = k;
if ((_e24 < 4u)) {
} else {
break;
}
{
uint _e27 = k;
float nx = ts[_e27];
uint _e29 = k;
float ny = ys[_e29];
if ((x_2 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_2 - _e37) / span));
}
return ny;
}
px = nx;
py = ny;
}
}
return 1.0;
}
vec4 unpack_clip_radii(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
float sgn = (((w & 2147483648u) != 0u) ? -1.0 : 1.0);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * (step_ * sgn));
}
float unpack_f16_(uint h) {
uint sign_ = ((h & 32768u) << 16u);
uint exp_ = ((h >> 10u) & 31u);
uint mant = (h & 1023u);
uint sub = (sign_ | floatBitsToUint((float(mant) * 5.9604645e-8)));
uint norm = ((sign_ | ((exp_ + 112u) << 23u)) | (mant << 13u));
uint inf_nan = (((sign_ | 2139095040u) | (mant << 13u)) | ((mant != 0u) ? 4194304u : 0u));
return uintBitsToFloat(((exp_ == 0u) ? sub : ((exp_ == 31u) ? inf_nan : norm)));
}
vec2 unpack_f16x2_(uint packed_) {
float _e3 = unpack_f16_((packed_ & 65535u));
float _e6 = unpack_f16_((packed_ >> 16u));
return vec2(_e3, _e6);
}
float clip_alpha_stops(vec2 p_4, vec4 c, uvec4 packed_1, vec2 stops) {
bool local_9 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c.z > c.x)) {
local_9 = (c.w > c.y);
} else {
local_9 = false;
}
bool _e13 = local_9;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c.xy), (c.zw - p_4));
if ((packed_1.z == 0u)) {
float _e41 = f.x;
float _e42 = ramp(hard.x, _e41);
float _e45 = f.y;
float _e46 = ramp(hard.y, _e45);
float _e50 = f.z;
float _e51 = ramp(hard.z, _e50);
float _e55 = f.w;
float _e56 = ramp(hard.w, _e55);
alpha = (((_e42 * _e46) * _e51) * _e56);
} else {
if (((packed_1.z & 2155905152u) == 0u)) {
bool loop_init_1 = true;
while(true) {
if (!loop_init_1) {
uint _e115 = edge;
edge = (_e115 + 1u);
}
loop_init_1 = false;
uint _e65 = edge;
if ((_e65 < 4u)) {
} else {
break;
}
{
uint _e69 = edge;
uint off_u = ((packed_1.z >> (_e69 * 8u)) & 127u);
a = 0.0;
if ((off_u >= 127u)) {
uint _e79 = edge;
float _e82 = ramp(hard[_e79], 0.0);
a = _e82;
} else {
if ((off_u > 0u)) {
float offset = (float(off_u) * 0.007874016);
uint _e88 = edge;
float _e91 = ramp(hard[_e88], 0.0);
uint _e92 = edge;
uint _e94 = edge;
float _e96 = f[_e94];
uint _e100 = edge;
float _e102 = f[_e100];
float _e103 = ramp((hard[_e92] + (offset * abs(_e96))), _e102);
a = min(_e91, _e103);
} else {
uint _e105 = edge;
uint _e107 = edge;
float _e109 = f[_e107];
float _e110 = ramp(hard[_e105], _e109);
a = _e110;
}
}
float _e111 = alpha;
float _e112 = a;
alpha = (_e111 * _e112);
}
}
} else {
uint lo = uint((stops.x + 0.5));
uint hi = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo & 255u)), float(((lo >> 16u) & 255u)), float(((hi >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo >> 8u) & 255u)), float((hi & 255u)), float(((hi >> 16u) & 255u)), 200.0) * 0.005);
bool loop_init_2 = true;
while(true) {
if (!loop_init_2) {
uint _e230 = edge_1;
edge_1 = (_e230 + 1u);
}
loop_init_2 = false;
uint _e161 = edge_1;
if ((_e161 < 4u)) {
} else {
break;
}
{
uint _e165 = edge_1;
uint raw_off = ((packed_1.z >> (_e165 * 8u)) & 255u);
bool is_stops = ((raw_off & 128u) != 0u);
uint off_u_1 = (raw_off & 127u);
a_1 = 0.0;
if ((off_u_1 >= 127u)) {
uint _e181 = edge_1;
float _e184 = ramp(hard[_e181], 0.0);
a_1 = _e184;
} else {
if ((off_u_1 > 0u)) {
uint _e187 = edge_1;
uint _e192 = edge_1;
float _e194 = f[_e192];
float shifted = (hard[_e187] + ((float(off_u_1) * 0.007874016) * abs(_e194)));
r_2 = 0.0;
if (is_stops) {
uint _e200 = edge_1;
float _e202 = f[_e200];
float _e203 = ramp_stops(shifted, _e202, ts_1, ys_1);
r_2 = _e203;
} else {
uint _e204 = edge_1;
float _e206 = f[_e204];
float _e207 = ramp(shifted, _e206);
r_2 = _e207;
}
uint _e208 = edge_1;
float _e211 = ramp(hard[_e208], 0.0);
float _e212 = r_2;
a_1 = min(_e211, _e212);
} else {
if (is_stops) {
uint _e214 = edge_1;
uint _e216 = edge_1;
float _e218 = f[_e216];
float _e219 = ramp_stops(hard[_e214], _e218, ts_1, ys_1);
a_1 = _e219;
} else {
uint _e220 = edge_1;
uint _e222 = edge_1;
float _e224 = f[_e222];
float _e225 = ramp(hard[_e220], _e224);
a_1 = _e225;
}
}
}
float _e226 = alpha;
float _e227 = a_1;
alpha = (_e226 * _e227);
}
}
}
}
if ((packed_1.w != 0u)) {
vec2 half_3 = ((c.zw - c.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c.xy) - half_3), half_3, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_1, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_1, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_1 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_1, vec3(0.41666666))) - vec3(0.055)), (v_1 * 12.92), lessThanEqual(v_1, vec3(0.0031308)));
}
vec3 p3_to_srgb_linear(vec3 c_2) {
return vec3(((1.2249402 * c_2.x) - (0.22494018 * c_2.y)), ((-0.042056955 * c_2.x) + (1.042057 * c_2.y)), (((-0.019637555 * c_2.x) - (0.07863605 * c_2.y)) + (1.0982736 * c_2.z)));
}
vec3 bt2020_to_srgb_linear(vec3 c_3) {
return vec3((((1.660491 * c_3.x) - (0.5876411 * c_3.y)) - (0.07284986 * c_3.z)), (((-0.12455048 * c_3.x) + (1.1328999 * c_3.y)) - (0.008349422 * c_3.z)), (((-0.018150764 * c_3.x) - (0.1005789 * c_3.y)) + (1.1187297 * c_3.z)));
}
int wrap_texel(int k_1, int n, uint mode) {
int m = 0;
int m_1 = 0;
if ((mode == 3u)) {
m = (k_1 % n);
int _e7 = m;
if ((_e7 < 0)) {
int _e10 = m;
m = (_e10 + n);
}
int _e12 = m;
return _e12;
}
if ((mode == 4u)) {
int p_8 = (2 * n);
m_1 = (k_1 % p_8);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_8);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_8 - 1) - _e28);
}
int _e30 = m_1;
return _e30;
}
return min(max(k_1, 0), (n - 1));
}
float hole_alpha(vec2 p_6, vec4 h_1) {
if ((h_1.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_6 - h_1.xy)) - ((h_1.z + h_1.w) * 0.5)) / max((h_1.w - h_1.z), 1.0)) + 0.5), 0.0, 1.0);
}
float affine_hole_alpha(vec2 p_7, vec4 h_2) {
if ((h_2.w <= 0.0)) {
return 1.0;
}
return clamp((((length((p_7 - h_2.xy)) - ((h_2.z + h_2.w) * 0.5)) / max((h_2.w - h_2.z), 1.0)) + 0.5), 0.0, 1.0);
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), vec2(0.0));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 lo_1 = (i.rect.xy - vec2(1.0));
vec2 hi_1 = ((i.rect.xy + i.rect.zw) + vec2(1.0));
vec2 p_9 = mix(lo_1, hi_1, greaterThan(corner, vec2(0.5)));
bool is_persp = (i.params.w == 5.0);
float sx = (((i.border.x * p_9.x) + (i.border.y * p_9.y)) + i.uv.x);
float sy = (((i.border.z * p_9.x) + (i.border.w * p_9.y)) + i.uv.y);
float w_2 = (is_persp ? (((i.fill.x * p_9.x) + (i.fill.y * p_9.y)) + i.fill.z) : 1.0);
vec2 _e71 = _group_0_binding_0_vs.viewport;
vec4 _e73 = _group_0_binding_3_vs;
float _e77 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e77 > 0.0) ? _e73.zw : _e71);
float _e83 = _group_0_binding_3_vs.x;
float local_x = (sx - (_e83 * w_2));
float _e88 = _group_0_binding_3_vs.y;
float local_y = (sy - (_e88 * w_2));
o.pos = vec4((((local_x / size_px.x) * 2.0) - w_2), (w_2 - ((local_y / size_px.y) * 2.0)), 0.0, w_2);
o.rect = i.rect;
o.radii = i.radii;
o.fill = i.fill;
o.border = i.border;
o.params = i.params;
o.uv = i.uv;
o.clip = i.clip;
o.fade = i.fade;
o.local_p = (p_9 - i.rect.xy);
Out _e125 = o;
gl_Position = _e125.pos;
_vs2fs_location0 = _e125.rect;
_vs2fs_location1 = _e125.radii;
_vs2fs_location2 = _e125.fill;
_vs2fs_location3 = _e125.border;
_vs2fs_location4 = _e125.params;
_vs2fs_location5 = _e125.uv;
_vs2fs_location6 = _e125.clip;
_vs2fs_location7 = _e125.fade;
_vs2fs_location8 = _e125.local_p;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
