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
uvec4 fade;
};
struct Out {
vec4 pos;
vec2 p;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
const float SHADOW_INSIDE = 0.99863124;
const float PINNED_KIND = -1.0;
const float OUTLINE_HINT_REACH = 1.5;
const bool OUTLINE_SUBPIXEL = false;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_1_fs;
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_0_binding_6_fs;
layout(std140) uniform SpatialTable_block_2Fragment { SpatialTable _group_0_binding_7_fs; };
uniform highp usampler2D _group_0_binding_5_fs;
vec4 lcd_cov = vec4(0.0);
smooth in vec2 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in vec4 _vs2fs_location7;
flat in uvec4 _vs2fs_location8;
flat in uint _vs2fs_location9;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_41 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v_2 = (vec2(e) - q);
if (!((v_2.x <= 0.0))) {
local_41 = (v_2.y <= 0.0);
} else {
local_41 = true;
}
bool _e19 = local_41;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_2.y, v_2.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_2) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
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
bool local_42 = false;
if (!((slant == 0.0))) {
local_42 = (half_2.y <= 0.0);
} else {
local_42 = true;
}
bool _e13 = local_42;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_5 = clamp(slant, -(max_t), max_t);
float hx_4 = max((half_2.x - (abs(t_5) * half_2.y)), 0.0);
float c_11 = inversesqrt((1.0 + (t_5 * t_5)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_5 * p_3.y)) * c_11), p_3.y), vec2((hx_4 * c_11), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_4 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_4;
}
return ((x_4 * x_4) * (3.0 - (2.0 * x_4)));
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
float x_5 = (d_2 / w_1);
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
if ((x_5 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_5 - _e37) / span));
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
float clip_alpha_stops(vec2 p_4, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_43 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_43 = (c_1.w > c_1.y);
} else {
local_43 = false;
}
bool _e13 = local_43;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c_1.xy), (c_1.zw - p_4));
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
uint lo_3 = uint((stops.x + 0.5));
uint hi_3 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_3 & 255u)), float(((lo_3 >> 16u) & 255u)), float(((hi_3 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_3 >> 8u) & 255u)), float((hi_3 & 255u)), float(((hi_3 >> 16u) & 255u)), 200.0) * 0.005);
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
vec2 half_6 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c_1.xy) - half_6), half_6, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_3 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_3, vec3(0.41666666))) - vec3(0.055)), (v_3 * 12.92), lessThanEqual(v_3, vec3(0.0031308)));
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
int p_15 = (2 * n);
m_1 = (k_1 % p_15);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_15);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_15 - 1) - _e28);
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
Out base_vs(In i_2) {
bool local_44 = false;
bool local_45 = false;
float grow = 0.0;
bool local_46 = false;
bool local_47 = false;
bool local_48 = false;
bool local_49 = false;
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_50 = false;
bool local_51 = false;
bool local_52 = false;
bool local_53 = false;
bool local_54 = false;
bool local_55 = false;
bool local_56 = false;
bool local_57 = false;
bool local_58 = false;
bool local_59 = false;
vec2 sp_off = vec2(0.0);
bool local_60 = false;
bool local_61 = false;
bool local_62 = false;
bool local_63 = false;
vec2 screen_2 = vec2(0.0);
bool local_64 = false;
bool local_65 = false;
bool local_66 = false;
bool local_67 = false;
Out o = Out(vec4(0.0), vec2(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), 0u);
vec2 corner = vec2(float((i_2.vi & 1u)), float((i_2.vi >> 1u)));
uint pb = floatBitsToUint(i_2.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local_44 = ((pb & 1048560u) != 0u);
} else {
local_44 = false;
}
bool has_sp = local_44;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_45 = (raw_sid < 256u);
} else {
local_45 = false;
}
bool _e35 = local_45;
uint sid_1 = (_e35 ? raw_sid : 0u);
float kind = (has_sp ? float((pb & 15u)) : i_2.params.y);
grow = (1.0 + (i_2.params.z * 2.0));
if ((kind > 0.5)) {
local_46 = (kind < 1.5);
} else {
local_46 = false;
}
bool _e57 = local_46;
if (_e57) {
grow = ((i_2.params.z * 3.0) + 1.0);
} else {
if ((kind > 1.5)) {
local_47 = (kind < 2.5);
} else {
local_47 = false;
}
bool _e71 = local_47;
if (_e71) {
grow = 0.0;
} else {
if ((kind > 2.5)) {
local_48 = (kind < 3.5);
} else {
local_48 = false;
}
bool _e80 = local_48;
if (_e80) {
grow = 1.0;
} else {
if ((kind > 4.5)) {
local_49 = (kind < 9.5);
} else {
local_49 = false;
}
bool _e89 = local_49;
if (_e89) {
grow = 1.0;
}
}
}
}
float _e93 = grow;
lo = (i_2.rect.xy - vec2(_e93));
float _e99 = grow;
vec2 size_3 = ((kind > 11.5) ? vec2(0.0) : (i_2.rect.zw + vec2((2.0 * _e99))));
vec2 _e109 = lo;
hi = (_e109 + size_3);
if ((kind < 1.5)) {
local_50 = (i_2.uv.z < 0.0);
} else {
local_50 = false;
}
bool _e121 = local_50;
if (_e121) {
vec2 _e122 = lo;
lo = max(_e122, (i_2.rect.xy + i_2.uv.xy));
vec2 _e129 = hi;
vec2 _e140 = lo;
hi = max(min(_e129, (i_2.rect.xy + vec2(-(i_2.uv.z), i_2.uv.w))), _e140);
}
if ((kind > 1.5)) {
local_51 = (kind < 2.5);
} else {
local_51 = false;
}
bool _e149 = local_51;
if (_e149) {
local_52 = (i_2.params.x != 0.0);
} else {
local_52 = false;
}
bool _e157 = local_52;
if (!(_e157)) {
if ((kind > 7.5)) {
local_54 = (kind < 8.5);
} else {
local_54 = false;
}
bool _e168 = local_54;
if (_e168) {
local_55 = (i_2.border.y != 0.0);
} else {
local_55 = false;
}
bool _e176 = local_55;
local_53 = _e176;
} else {
local_53 = true;
}
bool rotated_quad = local_53;
bool clip_finite = all(lessThan((floatBitsToUint(i_2.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e188 = lo;
vec2 _e189 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e188, _e189)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (!(rotated_quad)) {
local_56 = clip_finite;
} else {
local_56 = false;
}
bool _e203 = local_56;
if (_e203) {
local_57 = quad_finite;
} else {
local_57 = false;
}
bool _e207 = local_57;
if (_e207) {
if (!((i_2.clip.z <= i_2.clip.x))) {
local_58 = (i_2.clip.w <= i_2.clip.y);
} else {
local_58 = true;
}
bool _e222 = local_58;
if (_e222) {
vec2 _e223 = lo;
hi = _e223;
} else {
vec2 _e224 = lo;
lo = max(_e224, (i_2.clip.xy - vec2(1.0)));
vec2 _e231 = hi;
hi = min(_e231, (i_2.clip.zw + vec2(1.0)));
float _e239 = hi.x;
float _e241 = lo.x;
if (!((_e239 <= _e241))) {
float _e247 = hi.y;
float _e249 = lo.y;
local_59 = (_e247 <= _e249);
} else {
local_59 = true;
}
bool _e252 = local_59;
if (_e252) {
vec2 _e253 = lo;
hi = _e253;
}
}
}
if ((sid_1 != 0u)) {
SpatialNode sn = _group_0_binding_7_fs.nodes[sid_1];
sp_off = sn.offset;
if (!((sn.opacity > 0.0))) {
vec2 _e268 = lo;
hi = _e268;
} else {
if (!(rotated_quad)) {
local_60 = quad_finite;
} else {
local_60 = false;
}
bool _e273 = local_60;
if (_e273) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e283 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e283) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_61 = sp_off_finite;
} else {
local_61 = false;
}
bool _e295 = local_61;
if (_e295) {
if (!((sn.clip.z <= sn.clip.x))) {
local_62 = (sn.clip.w <= sn.clip.y);
} else {
local_62 = true;
}
bool _e310 = local_62;
if (_e310) {
vec2 _e311 = lo;
hi = _e311;
} else {
vec2 _e312 = lo;
vec2 _e315 = sp_off;
lo = max(_e312, ((sn.clip.xy - _e315) - vec2(1.0)));
vec2 _e321 = hi;
vec2 _e324 = sp_off;
hi = min(_e321, ((sn.clip.zw - _e324) + vec2(1.0)));
float _e331 = hi.x;
float _e333 = lo.x;
if (!((_e331 <= _e333))) {
float _e339 = hi.y;
float _e341 = lo.y;
local_63 = (_e339 <= _e341);
} else {
local_63 = true;
}
bool _e344 = local_63;
if (_e344) {
vec2 _e345 = lo;
hi = _e345;
}
}
}
}
}
}
vec2 _e346 = lo;
vec2 _e347 = hi;
vec2 p_16 = mix(_e346, _e347, greaterThan(corner, vec2(0.5)));
screen_2 = p_16;
if ((kind > 1.5)) {
local_64 = (kind < 2.5);
} else {
local_64 = false;
}
bool _e360 = local_64;
if (_e360) {
local_65 = (i_2.params.x != 0.0);
} else {
local_65 = false;
}
bool _e368 = local_65;
if (_e368) {
vec2 center = (i_2.rect.xy + (i_2.rect.zw * 0.5));
vec2 q_2 = (p_16 - center);
float c_12 = cos(i_2.params.x);
float s_2 = sin(i_2.params.x);
screen_2 = (center + vec2(((c_12 * q_2.x) - (s_2 * q_2.y)), ((s_2 * q_2.x) + (c_12 * q_2.y))));
}
if ((kind > 7.5)) {
local_66 = (kind < 8.5);
} else {
local_66 = false;
}
bool _e402 = local_66;
if (_e402) {
local_67 = (i_2.border.y != 0.0);
} else {
local_67 = false;
}
bool _e410 = local_67;
if (_e410) {
vec2 q_3 = (p_16 - i_2.border.zw);
float c_13 = cos(i_2.border.y);
float s_3 = sin(i_2.border.y);
screen_2 = (i_2.border.zw + vec2(((c_13 * q_3.x) - (s_3 * q_3.y)), ((s_3 * q_3.x) + (c_13 * q_3.y))));
}
if ((sid_1 != 0u)) {
vec2 _e436 = screen_2;
vec2 _e437 = sp_off;
screen_2 = (_e436 + _e437);
}
vec2 _e442 = _group_0_binding_0_fs.viewport;
vec4 _e444 = _group_0_binding_3_fs;
float _e448 = _group_0_binding_3_fs.z;
vec2 size_px = ((_e448 > 0.0) ? _e444.zw : _e442);
vec2 _e452 = screen_2;
vec4 _e454 = _group_0_binding_3_fs;
vec2 local_106 = (_e452 - _e454.xy);
o.pos = vec4((((local_106.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_106.y / size_px.y) * 2.0)), 0.0, 1.0);
o.p = p_16;
o.rect = i_2.rect;
o.radii = i_2.radii;
o.fill = i_2.fill;
o.border = i_2.border;
o.params = vec4(i_2.params.x, kind, i_2.params.z, i_2.params.w);
o.uv = i_2.uv;
o.clip = i_2.clip;
o.fade = i_2.fade;
o.spatial_id = sid_1;
Out _e499 = o;
return _e499;
}
float gaussian(float x_1, float sigma) {
return (exp((-((x_1 * x_1)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_2) {
vec2 r_3 = vec2(0.0);
vec2 s_4 = sign(x_2);
vec2 a_8 = abs(x_2);
r_3 = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a_8 * a_8))) * a_8)) * a_8));
vec2 _e18 = r_3;
vec2 _e19 = r_3;
r_3 = (_e18 * _e19);
vec2 _e21 = r_3;
vec2 _e22 = r_3;
return (s_4 - (s_4 / (_e21 * _e22)));
}
float shadow_x(float x_3, float y, float sigma_1, vec4 radii_2, vec2 half_3) {
vec2 corner_1 = ((y > 0.0) ? radii_2.wz : radii_2.xy);
vec2 delta = min(((vec2(half_3.y) - corner_1) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_3.x) - corner_1) + sqrt(max(vec2(0.0), ((corner_1 * corner_1) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_3) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p_7, vec2 half_4, float sigma_2, vec4 radii_3) {
bool local_68 = false;
float y_1 = 0.0;
float v = 0.0;
int i_3 = 0;
float corner_2 = max(max(radii_3.x, radii_3.y), max(radii_3.z, radii_3.w));
if ((abs(p_7.x) <= (half_4.x - (6.0 * sigma_2)))) {
local_68 = (abs(p_7.y) <= ((half_4.y - corner_2) - (6.0 * sigma_2)));
} else {
local_68 = false;
}
bool _e29 = local_68;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_4 = (p_7.y - half_4.y);
float hi_4 = (p_7.y + half_4.y);
float start = clamp((-3.0 * sigma_2), lo_4, hi_4);
float end = clamp((3.0 * sigma_2), lo_4, hi_4);
float step_1 = ((end - start) / 4.0);
y_1 = (start + (step_1 * 0.5));
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
int _e70 = i_3;
i_3 = (_e70 + 1);
}
loop_init_3 = false;
int _e54 = i_3;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p_7.x, (p_7.y - _e60), sigma_2, radii_3, half_4);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_1));
float _e68 = y_1;
y_1 = (_e68 + step_1);
}
}
float _e73 = v;
return _e73;
}
float segment(vec2 p_8, vec2 a_2, vec2 b, float hw, bool round_) {
float d_3 = 0.0;
float w_2 = max(hw, 0.5);
float weight = min((hw * 2.0), 1.0);
vec2 ab = (b - a_2);
float len = length(ab);
vec2 ap = (p_8 - a_2);
if ((len < 0.0001)) {
if (!(round_)) {
return 0.0;
}
d_3 = (length(ap) - w_2);
} else {
vec2 dir = (ab / vec2(len));
float along = dot(ap, dir);
if (round_) {
d_3 = (length((ap - (dir * clamp(along, 0.0, len)))) - w_2);
} else {
float across_1 = abs(((dir.x * ap.y) - (dir.y * ap.x)));
vec2 q_4 = vec2((abs((along - (len * 0.5))) - (len * 0.5)), (across_1 - w_2));
d_3 = (min(max(q_4.x, q_4.y), 0.0) + length(max(q_4, vec2(0.0))));
}
}
float _e57 = d_3;
return (clamp((0.5 - _e57), 0.0, 1.0) * weight);
}
float edge_2(vec2 p_9, vec2 a_3, vec2 b_1, vec2 c_5) {
vec2 e_1 = (b_1 - a_3);
float l = max(length(e_1), 1e-6);
vec2 n_1 = (vec2(-(e_1.y), e_1.x) / vec2(l));
float s_5 = ((dot((c_5 - a_3), n_1) >= 0.0) ? 1.0 : -1.0);
return (dot((p_9 - a_3), n_1) * s_5);
}
bool owns(vec2 p_10, vec2 a_4, vec2 b_2, vec2 c_6) {
bool local_69 = false;
bool local_70 = false;
if (!((a_4.x > b_2.x))) {
if ((a_4.x == b_2.x)) {
local_70 = (a_4.y > b_2.y);
} else {
local_70 = false;
}
bool _e19 = local_70;
local_69 = _e19;
} else {
local_69 = true;
}
bool swap = local_69;
vec2 lo_5 = (swap ? b_2 : a_4);
vec2 hi_5 = (swap ? a_4 : b_2);
vec2 e_2 = (hi_5 - lo_5);
float side = ((e_2.x * (c_6.y - lo_5.y)) - (e_2.y * (c_6.x - lo_5.x)));
float v_4 = ((e_2.x * (p_10.y - lo_5.y)) - (e_2.y * (p_10.x - lo_5.x)));
if ((side > 0.0)) {
return (v_4 >= 0.0);
}
return (v_4 < 0.0);
}
float soft(vec2 p_11, vec2 a_5, vec2 b_3, vec2 c_7) {
bool local_71 = false;
float _e4 = edge_2(p_11, a_5, b_3, c_7);
vec2 e_3 = (b_3 - a_5);
float t_6 = (dot((p_11 - a_5), e_3) / max(dot(e_3, e_3), 1e-6));
if (!((t_6 < 0.0))) {
local_71 = (t_6 > 1.0);
} else {
local_71 = true;
}
bool _e20 = local_71;
if (_e20) {
return ((_e4 >= 0.0) ? 1.0 : 0.0);
}
return clamp((_e4 + 0.5), 0.0, 1.0);
}
float triangle(vec2 p_12, vec2 a_6, vec2 b_4, vec2 c_8, uint aa) {
float cov_1 = 1.0;
if (((aa & 1u) == 1u)) {
float _e11 = cov_1;
float _e12 = soft(p_12, a_6, b_4, c_8);
cov_1 = (_e11 * _e12);
} else {
bool _e14 = owns(p_12, a_6, b_4, c_8);
if (!(_e14)) {
return 0.0;
}
}
if (((aa & 2u) == 2u)) {
float _e21 = cov_1;
float _e22 = soft(p_12, b_4, c_8, a_6);
cov_1 = (_e21 * _e22);
} else {
bool _e24 = owns(p_12, b_4, c_8, a_6);
if (!(_e24)) {
return 0.0;
}
}
if (((aa & 4u) == 4u)) {
float _e31 = cov_1;
float _e32 = soft(p_12, c_8, a_6, b_4);
cov_1 = (_e31 * _e32);
} else {
bool _e34 = owns(p_12, c_8, a_6, b_4);
if (!(_e34)) {
return 0.0;
}
}
float _e37 = cov_1;
return _e37;
}
vec4 image_texel(ivec2 t_1, bool premultiplied, uint gamut, bool linear) {
bool local_72 = false;
bool local_73 = false;
bool local_74 = false;
float _e7 = _group_0_binding_0_fs.flags.x;
if ((_e7 > 0.5)) {
if ((gamut == 0u)) {
local_72 = !(linear);
} else {
local_72 = false;
}
bool _e16 = local_72;
if (_e16) {
float _e22 = _group_0_binding_0_fs.pad.x;
local_73 = (_e22 > 0.5);
} else {
local_73 = false;
}
bool _e26 = local_73;
if (_e26) {
vec4 e_4 = texelFetch(_group_0_binding_6_fs, t_1, 0);
if (!(premultiplied)) {
return vec4((e_4.xyz * e_4.w), e_4.w);
}
if ((e_4.w <= 0.0)) {
return vec4(0.0);
}
if ((e_4.w >= 1.0)) {
return e_4;
}
}
vec4 c_14 = texelFetch(_group_0_binding_2_fs, t_1, 0);
if ((c_14.w <= 0.0)) {
return vec4(0.0);
}
if (premultiplied) {
local_74 = (c_14.w < 1.0);
} else {
local_74 = false;
}
bool _e63 = local_74;
vec3 lin = (_e63 ? (c_14.xyz / vec3(c_14.w)) : c_14.xyz);
vec3 _e65 = p3_to_srgb_linear(lin);
vec3 _e69 = bt2020_to_srgb_linear(lin);
vec3 srgb_lin = ((gamut == 2u) ? _e69 : ((gamut == 1u) ? _e65 : lin));
vec3 _e73 = srgb_encode(srgb_lin);
return vec4((_e73 * c_14.w), c_14.w);
}
vec4 c_15 = texelFetch(_group_0_binding_2_fs, t_1, 0);
if (premultiplied) {
return c_15;
}
return vec4((c_15.xyz * c_15.w), c_15.w);
}
vec4 image_sample_clamped(vec2 uv_pos_1, ivec2 lo_1, ivec2 hi_1, bool plain) {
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
vec2 ring_arc(vec2 p_13, vec2 size, vec4 radii_4, float bw) {
float s = 0.0;
bool local_75 = false;
bool local_76 = false;
bool local_77 = false;
bool local_78 = false;
float h_2 = (bw * 0.5);
vec2 half_7 = (size * 0.5);
vec4 rc = max((min(abs(radii_4), vec4(min(half_7.x, half_7.y))) - vec4(h_2)), vec4(0.0));
vec4 e_5 = (rc + vec4(h_2));
vec4 arc = (rc * 1.5707964);
float s_tr = max((((size.x - bw) - rc.x) - rc.y), 0.0);
float s_right = (s_tr + arc.y);
float s_br = (s_right + max((((size.y - bw) - rc.y) - rc.z), 0.0));
float s_bottom = (s_br + arc.z);
float s_bl = (s_bottom + max((((size.x - bw) - rc.z) - rc.w), 0.0));
float s_left = (s_bl + arc.w);
float s_tl = (s_left + max((((size.y - bw) - rc.w) - rc.x), 0.0));
float top = (p_13.x - e_5.x);
float right = ((s_right + p_13.y) - e_5.y);
float bottom = (((s_bottom + size.x) - e_5.z) - p_13.x);
float left = (((s_left + size.y) - e_5.w) - p_13.y);
if ((p_13.x > half_7.x)) {
if ((p_13.y > half_7.y)) {
vec2 v_5 = (p_13 - (size - vec2(e_5.z)));
if ((v_5.x > 0.0)) {
local_75 = (v_5.y > 0.0);
} else {
local_75 = false;
}
bool _e103 = local_75;
if (_e103) {
s = (s_br + (atan(v_5.y, v_5.x) * rc.z));
} else {
s = (((size.x - p_13.x) < (size.y - p_13.y)) ? right : bottom);
}
} else {
vec2 v_6 = (p_13 - vec2((size.x - e_5.y), e_5.y));
if ((v_6.x > 0.0)) {
local_76 = (v_6.y < 0.0);
} else {
local_76 = false;
}
bool _e133 = local_76;
if (_e133) {
s = (s_tr + (atan(v_6.x, -(v_6.y)) * rc.y));
} else {
s = (((size.x - p_13.x) < p_13.y) ? right : top);
}
}
} else {
if ((p_13.y > half_7.y)) {
vec2 v_7 = (p_13 - vec2(e_5.w, (size.y - e_5.w)));
if ((v_7.x < 0.0)) {
local_77 = (v_7.y > 0.0);
} else {
local_77 = false;
}
bool _e165 = local_77;
if (_e165) {
s = (s_bl + (atan(-(v_7.x), v_7.y) * rc.w));
} else {
s = ((p_13.x < (size.y - p_13.y)) ? left : bottom);
}
} else {
vec2 v_8 = (p_13 - vec2(e_5.x));
if ((v_8.x < 0.0)) {
local_78 = (v_8.y < 0.0);
} else {
local_78 = false;
}
bool _e191 = local_78;
if (_e191) {
s = (s_tl + (atan(-(v_8.y), -(v_8.x)) * rc.x));
} else {
s = ((p_13.x < p_13.y) ? left : top);
}
}
}
float _e204 = s;
return vec2(_e204, (s_tl + arc.x));
}
float dash_cov(float s_1, float total, vec3 d_4) {
float nominal = (d_4.x + d_4.y);
float k_5 = (max(total, 0.001) / (max(floor(((total / nominal) + 0.5)), 1.0) * nominal));
float period = (nominal * k_5);
float dash = (d_4.x * k_5);
float a_9 = ((s_1 + (d_4.z * k_5)) - (dash * 0.5));
float m_2 = (a_9 - (period * floor(((a_9 / period) + 0.5))));
return clamp((((dash * 0.5) - abs(m_2)) + 0.5), 0.0, 1.0);
}
float deco_line_cov(vec2 local_79, vec2 size_1, float thickness, vec4 uv) {
bool local_80 = false;
bool local_81 = false;
float u = 0.0;
float y_2 = 0.0;
float t_2 = 0.0;
float best = 0.0;
if (!((thickness <= 0.0))) {
local_80 = (size_1.x <= 0.0);
} else {
local_80 = true;
}
bool _e13 = local_80;
if (!(_e13)) {
local_81 = (size_1.y <= 0.0);
} else {
local_81 = true;
}
bool _e21 = local_81;
if (_e21) {
return 0.0;
}
float hx_5 = clamp((min(size_1.x, (local_79.x + 0.5)) - max(0.0, (local_79.x - 0.5))), 0.0, 1.0);
if ((hx_5 <= 0.0)) {
return 0.0;
}
float period_1 = max(uv.x, 1.0);
float y_mid = (local_79.y - (size_1.y * 0.5));
float hw_4 = (thickness * 0.5);
float r_8 = max(hw_4, 0.5);
float weight_1 = min(thickness, 1.0);
if ((uv.w < 1.5)) {
float u_2 = (local_79.x + uv.z);
float dx = (u_2 - ((floor((u_2 / period_1)) + 0.5) * period_1));
float d_6 = (length(vec2(dx, y_mid)) - r_8);
return ((clamp((0.5 - d_6), 0.0, 1.0) * weight_1) * hx_5);
}
if ((uv.w < 2.5)) {
float dash_1 = clamp(uv.y, 0.0, period_1);
float hy = clamp((min(hw_4, (y_mid + 0.5)) - max(-(hw_4), (y_mid - 0.5))), 0.0, 1.0);
if ((dash_1 >= period_1)) {
return (hx_5 * hy);
}
float a_10 = ((local_79.x + uv.z) - (dash_1 * 0.5));
float m_3 = (a_10 - (period_1 * floor(((a_10 / period_1) + 0.5))));
float dh = (dash_1 * 0.5);
float cx = clamp((min(dh, (m_3 + 0.5)) - max(-(dh), (m_3 - 0.5))), 0.0, 1.0);
return ((cx * hx_5) * hy);
}
float amp = max(uv.y, 0.0);
float half_p = (period_1 * 0.5);
float quarter_p = (period_1 * 0.25);
float k_6 = (6.2831855 / period_1);
float x_6 = (local_79.x + uv.z);
u = (x_6 - (period_1 * floor((x_6 / period_1))));
y_2 = y_mid;
float _e140 = u;
if ((_e140 >= half_p)) {
float _e142 = u;
u = (_e142 - half_p);
float _e144 = y_2;
y_2 = -(_e144);
}
float _e146 = u;
if ((_e146 > quarter_p)) {
float _e148 = u;
u = (half_p - _e148);
}
float hm = (quarter_p * 0.5);
float _e154 = u;
float _e155 = u;
float _e157 = y_2;
float _e158 = y_2;
best = ((_e154 * _e155) + (_e157 * _e158));
float _e164 = y_2;
float dy1_ = ((amp * 0.70710677) - _e164);
float _e166 = u;
float _e168 = u;
float d1_ = (((hm - _e166) * (hm - _e168)) + (dy1_ * dy1_));
float _e173 = best;
if ((d1_ < _e173)) {
best = d1_;
t_2 = hm;
}
float _e175 = y_2;
float dy2_ = (amp - _e175);
float _e177 = u;
float _e179 = u;
float d2_ = (((quarter_p - _e177) * (quarter_p - _e179)) + (dy2_ * dy2_));
float _e184 = best;
if ((d2_ < _e184)) {
best = d2_;
t_2 = quarter_p;
}
float _e189 = y_2;
float dy3_ = ((-(amp) * 0.70710677) - _e189);
float _e192 = u;
float _e195 = u;
float d3_ = (((-(hm) - _e192) * (-(hm) - _e195)) + (dy3_ * dy3_));
float _e200 = best;
if ((d3_ < _e200)) {
t_2 = -(hm);
}
float _e203 = t_2;
float s0_ = sin((k_6 * _e203));
float _e206 = t_2;
float c0_ = cos((k_6 * _e206));
float _e210 = y_2;
float f0_ = ((amp * s0_) - _e210);
float fp0_ = ((amp * k_6) * c0_);
float _e214 = t_2;
float _e215 = t_2;
float _e216 = u;
t_2 = clamp((_e214 - (((_e215 - _e216) + (f0_ * fp0_)) / (1.0 + (fp0_ * fp0_)))), -(quarter_p), quarter_p);
float _e227 = t_2;
float s1_ = sin((k_6 * _e227));
float _e230 = t_2;
float c1_ = cos((k_6 * _e230));
float _e234 = y_2;
float f1_ = ((amp * s1_) - _e234);
float fp1_ = ((amp * k_6) * c1_);
float _e238 = t_2;
float _e239 = t_2;
float _e240 = u;
t_2 = clamp((_e238 - (((_e239 - _e240) + (f1_ * fp1_)) / (1.0 + (fp1_ * fp1_)))), -(quarter_p), quarter_p);
float _e251 = t_2;
float _e252 = u;
float _e254 = t_2;
float _e258 = y_2;
float dist = length(vec2((_e251 - _e252), ((amp * sin((k_6 * _e254))) - _e258)));
return ((clamp((0.5 - (dist - r_8)), 0.0, 1.0) * weight_1) * hx_5);
}
vec4 border_over(vec4 fill, vec4 edge_3, float d_5, float inner_d_1, float soft_1, float bw_1, float opacity, bool shrink) {
bool local_82 = false;
float cov_2 = clamp((0.5 - (d_5 / (soft_1 * 2.0))), 0.0, 1.0);
float ring = max((cov_2 - clamp((0.5 - (inner_d_1 / (soft_1 * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_3.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_82 = (hide > 0.999);
} else {
local_82 = false;
}
bool _e42 = local_82;
float under = clamp((0.5 - ((d_5 + (_e42 ? (bw_1 * 0.5) : 0.0)) / (soft_1 * 2.0))), 0.0, 1.0);
return ((edge_3 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
float box_cov(vec2 p_14, vec2 half_5, vec4 radii_5) {
float r_4 = 0.0;
r_4 = radii_5.x;
if ((p_14.x > 0.0)) {
r_4 = ((p_14.y > 0.0) ? radii_5.z : radii_5.y);
} else {
r_4 = ((p_14.y > 0.0) ? radii_5.w : radii_5.x);
}
float _e20 = r_4;
if ((_e20 == 0.0)) {
vec2 e_6 = clamp((min(half_5, (p_14 + vec2(0.5))) - max(-(half_5), (p_14 - vec2(0.5)))), vec2(0.0), vec2(1.0));
return (e_6.x * e_6.y);
}
float _e41 = sd_rounded(p_14, half_5, radii_5);
return clamp((0.5 - _e41), 0.0, 1.0);
}
vec4 layer_load(ivec2 t_3, bool clamp_unit) {
vec4 c_16 = texelFetch(_group_0_binding_2_fs, t_3, 0);
return (clamp_unit ? clamp(c_16, vec4(0.0), vec4(1.0)) : c_16);
}
vec4 layer_texel(ivec2 t_4, vec2 size_2, bool clamp_unit_1) {
bool local_83 = false;
if (!(any(lessThan(t_4, ivec2(0))))) {
local_83 = any(greaterThanEqual(t_4, ivec2(size_2)));
} else {
local_83 = true;
}
bool _e14 = local_83;
if (_e14) {
return vec4(0.0);
}
vec4 _e17 = layer_load(t_4, clamp_unit_1);
return _e17;
}
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_84 = false;
bool local_85 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_fs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_4 = true;
while(true) {
if (!loop_init_4) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_4 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn_1 = _group_0_binding_7_fs.nodes[_e26];
if (!(((sn_1.sp_meta & 3u) != 0u))) {
local_84 = ((((sn_1.fade.x | sn_1.fade.y) | sn_1.fade.z) | sn_1.fade.w) != 0u);
} else {
local_84 = true;
}
bool _e51 = local_84;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_win, sn_1.clip, sn_1.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn_1.clip.z > sn_1.clip.x)) {
local_85 = (sn_1.clip.w > sn_1.clip.y);
} else {
local_85 = false;
}
bool _e74 = local_85;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn_1.clip.xy), (sn_1.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn_1.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float fragment_kind(Out i_4) {
if (false) {
return PINNED_KIND;
}
return i_4.params.y;
}
uvec4 outline_texel(uint i_5) {
uvec4 _e10 = texelFetch(_group_0_binding_5_fs, ivec2(int((i_5 & 1023u)), int((i_5 >> 10u))), 0);
return _e10;
}
vec2 outline_move(uint code) {
return vec2((float((code & 3u)) - 1.0), float(((code >> 2u) & 3u)));
}
float outline_hint(float y_3, vec4 a_7, vec4 b_5, vec4 c_9) {
if ((y_3 < a_7.y)) {
return y_3;
}
if ((y_3 <= a_7.z)) {
return (((y_3 - a_7.y) * c_9.x) + a_7.y);
}
if ((y_3 <= b_5.x)) {
return (((y_3 - a_7.z) * c_9.y) + a_7.w);
}
if ((y_3 <= b_5.z)) {
return (y_3 + (b_5.y - b_5.x));
}
return (((y_3 - b_5.z) * c_9.z) + b_5.w);
}
float outline_root(float p0_, float p1_, float p2_, float c_10) {
bool local_86 = false;
float a2_2 = ((p0_ - (2.0 * p1_)) + p2_);
float a1_2 = (2.0 * (p1_ - p0_));
float a0_ = (p0_ - c_10);
if ((abs(a2_2) < 1e-6)) {
return clamp((-(a0_) / ((abs(a1_2) < 1e-6) ? 1e-6 : a1_2)), 0.0, 1.0);
}
float sq = sqrt(max(((a1_2 * a1_2) - ((4.0 * a2_2) * a0_)), 0.0));
float t0_ = ((-(a1_2) - sq) / (2.0 * a2_2));
float t1_ = ((-(a1_2) + sq) / (2.0 * a2_2));
if ((t0_ >= -0.0001)) {
local_86 = (t0_ <= 1.0001);
} else {
local_86 = false;
}
bool _e50 = local_86;
return clamp((_e50 ? t0_ : t1_), 0.0, 1.0);
}
float outline_slug(uint rec, uint hint, vec2 local_87, float scale, float r_5, float hw_1) {
vec4 ha = vec4(0.0);
vec4 hb = vec4(0.0);
vec4 hc = vec4(0.0);
uint b0_ = 0u;
uint b1_ = 0u;
float across = 0.0;
float winding = 0.0;
float down = 0.0;
uint band = 0u;
float e0_ = 0.0;
float e1_ = 0.0;
uint k_2 = 0u;
vec2 p0_1 = vec2(0.0);
vec2 p1_1 = vec2(0.0);
vec2 p2_1 = vec2(0.0);
float be0_ = 0.0;
float be1_ = 0.0;
bool local_88 = false;
bool local_89 = false;
bool local_90 = false;
bool local_91 = false;
bool local_92 = false;
bool local_93 = false;
uvec4 _e6 = outline_texel(rec);
uint count = _e6.y;
float y0_ = uintBitsToFloat(_e6.z);
float inv_h = uintBitsToFloat(_e6.w);
bool hinted = (hint != 0u);
if (hinted) {
uvec4 _e23 = outline_texel(hint);
ha = uintBitsToFloat(_e23);
uvec4 _e27 = outline_texel((hint + 1u));
hb = uintBitsToFloat(_e27);
uvec4 _e31 = outline_texel((hint + 2u));
hc = uintBitsToFloat(_e31);
}
float reach = (hinted ? OUTLINE_HINT_REACH : 0.0);
if ((count > 1u)) {
float last = float((count - 1u));
b0_ = uint(clamp(floor(((((((local_87.y - hw_1) - (2.0 * r_5)) - reach) / scale) - y0_) * inv_h)), 0.0, last));
b1_ = uint(clamp(floor((((((local_87.y + hw_1) + reach) / scale) - y0_) * inv_h)), 0.0, last));
}
uint _e74 = b0_;
band = _e74;
bool loop_init_5 = true;
while(true) {
if (!loop_init_5) {
uint _e341 = band;
band = (_e341 + 1u);
}
loop_init_5 = false;
uint _e76 = band;
uint _e77 = b1_;
if ((_e76 <= _e77)) {
} else {
break;
}
{
e0_ = -3e38;
e1_ = 3e38;
if ((count > 1u)) {
uint _e85 = band;
e0_ = ((y0_ + (float(_e85) / inv_h)) * scale);
uint _e90 = band;
e1_ = ((y0_ + (float((_e90 + 1u)) / inv_h)) * scale);
}
uint _e98 = band;
uvec4 _e100 = outline_texel((_e6.x + _e98));
k_2 = 0u;
bool loop_init_6 = true;
while(true) {
if (!loop_init_6) {
uint _e338 = k_2;
k_2 = (_e338 + 1u);
}
loop_init_6 = false;
uint _e103 = k_2;
if ((_e103 < _e100.y)) {
} else {
break;
}
{
uint _e108 = k_2;
uvec4 _e111 = outline_texel((_e100.x + (2u * _e108)));
uint _e114 = k_2;
uvec4 _e119 = outline_texel(((_e100.x + (2u * _e114)) + 1u));
uint code_1 = _e119.z;
vec2 _e123 = outline_move((code_1 & 15u));
vec2 oa = (_e123 * r_5);
vec2 _e129 = outline_move(((code_1 >> 4u) & 15u));
vec2 ob = (_e129 * r_5);
p0_1 = ((uintBitsToFloat(_e111.xy) * scale) + oa);
p1_1 = ((uintBitsToFloat(_e111.zw) * scale) + oa);
p2_1 = ((uintBitsToFloat(_e119.xy) * scale) + ob);
float _e146 = e0_;
be0_ = (_e146 + oa.y);
float _e150 = e1_;
be1_ = (_e150 + oa.y);
if (hinted) {
float _e156 = p0_1.y;
vec4 _e157 = ha;
vec4 _e158 = hb;
vec4 _e159 = hc;
float _e160 = outline_hint(_e156, _e157, _e158, _e159);
p0_1.y = _e160;
float _e163 = p1_1.y;
vec4 _e164 = ha;
vec4 _e165 = hb;
vec4 _e166 = hc;
float _e167 = outline_hint(_e163, _e164, _e165, _e166);
p1_1.y = _e167;
float _e170 = p2_1.y;
vec4 _e171 = ha;
vec4 _e172 = hb;
vec4 _e173 = hc;
float _e174 = outline_hint(_e170, _e171, _e172, _e173);
p2_1.y = _e174;
float _e175 = be0_;
vec4 _e176 = ha;
vec4 _e177 = hb;
vec4 _e178 = hc;
float _e179 = outline_hint(_e175, _e176, _e177, _e178);
be0_ = _e179;
float _e180 = be1_;
vec4 _e181 = ha;
vec4 _e182 = hb;
vec4 _e183 = hc;
float _e184 = outline_hint(_e180, _e181, _e182, _e183);
be1_ = _e184;
}
if (((code_1 & 256u) != 0u)) {
vec2 _e189 = p0_1;
vec2 _e190 = p2_1;
p1_1 = ((_e189 + _e190) * 0.5);
be0_ = -3e38;
be1_ = 3e38;
}
vec2 _e196 = p0_1;
vec2 q0_ = (_e196 - local_87);
vec2 _e198 = p1_1;
vec2 q1_2 = (_e198 - local_87);
vec2 _e200 = p2_1;
vec2 q2_1 = (_e200 - local_87);
float _e205 = be0_;
float ylo = max(min(q0_.y, q2_1.y), (_e205 - local_87.y));
float _e212 = be1_;
float yhi = min(max(q0_.y, q2_1.y), (_e212 - local_87.y));
if ((q0_.y != q2_1.y)) {
local_88 = (ylo <= 0.0);
} else {
local_88 = false;
}
bool _e224 = local_88;
if (_e224) {
local_89 = (0.0 < yhi);
} else {
local_89 = false;
}
bool _e230 = local_89;
if (_e230) {
float _e235 = outline_root(q0_.y, q1_2.y, q2_1.y, 0.0);
float x_7 = mix(mix(q0_.x, q1_2.x, _e235), mix(q1_2.x, q2_1.x, _e235), _e235);
float s_6 = sign((q2_1.y - q0_.y));
float _e247 = across;
across = (_e247 + (s_6 * clamp(((x_7 / (2.0 * hw_1)) + 0.5), 0.0, 1.0)));
float _e258 = winding;
winding = (_e258 + (s_6 * ((x_7 > 0.0) ? 1.0 : 0.0)));
}
if ((q0_.x != q2_1.x)) {
local_90 = (min(q0_.x, q2_1.x) <= 0.0);
} else {
local_90 = false;
}
bool _e277 = local_90;
if (_e277) {
local_91 = (0.0 < max(q0_.x, q2_1.x));
} else {
local_91 = false;
}
bool _e286 = local_91;
if (_e286) {
float _e291 = outline_root(q0_.x, q1_2.x, q2_1.x, 0.0);
float y_4 = mix(mix(q0_.y, q1_2.y, _e291), mix(q1_2.y, q2_1.y, _e291), _e291);
if ((abs(y_4) < hw_1)) {
float _e303 = be0_;
local_92 = (y_4 >= (_e303 - local_87.y));
} else {
local_92 = false;
}
bool _e308 = local_92;
if (_e308) {
float _e311 = be1_;
local_93 = (y_4 < (_e311 - local_87.y));
} else {
local_93 = false;
}
bool _e316 = local_93;
if (_e316) {
float _e317 = down;
down = (_e317 - (sign((q2_1.x - q0_.x)) * (clamp(((y_4 / (2.0 * hw_1)) + 0.5), 0.0, 1.0) - ((y_4 > 0.0) ? 1.0 : 0.0))));
}
}
}
}
}
}
float _e344 = across;
float _e348 = winding;
float _e349 = down;
return (0.5 * (min(abs(_e344), 1.0) + min(abs((_e348 + _e349)), 1.0)));
}
vec2 outline_roots2_(float a2_, float a1_, float q1_, float q3_, vec2 v_1, bool rising) {
vec2 A2_ = vec2(a2_);
vec2 A1_ = vec2(a1_);
float sg = (rising ? 1.0 : -1.0);
vec2 C = (vec2(q1_) - v_1);
bvec2 sat0_ = greaterThanEqual((C * sg), vec2(0.0));
bvec2 sat1_ = lessThanEqual(((vec2(q3_) - v_1) * sg), vec2(0.0));
vec2 disc = max(((A1_ * A1_) - ((4.0 * A2_) * C)), vec2(0.0));
vec2 sq_1 = sqrt(disc);
vec2 qq = (-0.5 * (A1_ + ((a1_ >= 0.0) ? sq_1 : -(sq_1))));
bool use_r1_ = ((a1_ < 0.0) == rising);
bvec2 use_direct = lessThanEqual((A1_ * A1_), abs((A2_ * C)));
vec2 num = mix((use_r1_ ? qq : C), (-(A1_) + (rising ? sq_1 : -(sq_1))), use_direct);
vec2 den = mix((use_r1_ ? A2_ : qq), (2.0 * A2_), use_direct);
bvec2 valid = notEqual(den, vec2(0.0));
vec2 t_raw = clamp(mix(vec2(0.0), (num / mix(vec2(1.0), den, valid)), valid), vec2(0.0), vec2(1.0));
return mix(mix(t_raw, vec2(1.0), sat1_), vec2(0.0), sat0_);
}
float outline_inside(vec2 a2_1, vec2 a1_1, float x0_, float ta, float tb, float hx) {
if ((tb <= ta)) {
return 0.0;
}
float tm = (0.5 * (ta + tb));
float d_7 = (0.5 * (tb - ta));
float x_mid = (((((a2_1.x * tm) + a1_1.x) * tm) + x0_) + hx);
vec2 dmid = (((2.0 * a2_1) * tm) + a1_1);
return ((((2.0 * d_7) * x_mid) * dmid.y) + (((((2.0 * d_7) * d_7) * d_7) / 3.0) * ((a2_1.x * dmid.y) + ((2.0 * a2_1.y) * dmid.x))));
}
float outline_integrate_x(float q1x, float q2x, float q3x, float a2y, float a1y, vec2 ty, float hx_1) {
vec2 a2_3 = vec2(((q1x - (2.0 * q2x)) + q3x), a2y);
vec2 a1_3 = vec2((2.0 * (q2x - q1x)), a1y);
bool x_rising = (q3x >= q1x);
vec2 _e21 = outline_roots2_(a2_3.x, a1_3.x, q1x, q3x, vec2(-(hx_1), hx_1), x_rising);
vec2 tc = clamp(_e21, ty.xx, ty.yy);
float t1_1 = (x_rising ? tc.x : tc.y);
float t2_ = max((x_rising ? tc.y : tc.x), t1_1);
float _e32 = outline_inside(a2_3, a1_3, q1x, t1_1, t2_, hx_1);
vec2 rab = (x_rising ? vec2(t2_, ty.y) : vec2(ty.x, t1_1));
float d_8 = max((rab.y - rab.x), 0.0);
float tm_1 = (0.5 * (rab.x + rab.y));
return (_e32 + ((d_8 * (((2.0 * a2_3.y) * tm_1) + a1_3.y)) * (2.0 * hx_1)));
}
float outline_rgb(uint rec_1, uint hint_1, vec2 local_94, float scale_1, float r_6, float hw_2, bool bgr) {
vec4 ha_1 = vec4(0.0);
vec4 hb_1 = vec4(0.0);
vec4 hc_1 = vec4(0.0);
uint b0_1 = 0u;
uint b1_1 = 0u;
vec3 acc = vec3(0.0);
uint band_1 = 0u;
float e0_1 = 0.0;
float e1_1 = 0.0;
uint k_3 = 0u;
vec2 p0_2 = vec2(0.0);
vec2 p1_2 = vec2(0.0);
vec2 p2_2 = vec2(0.0);
float wlo = 0.0;
float whi = 0.0;
float be0_1 = 0.0;
float be1_1 = 0.0;
bool local_95 = false;
bool local_96 = false;
bool local_97 = false;
bool local_98 = false;
bool local_99 = false;
bool local_100 = false;
bool local_101 = false;
float dir_1 = (bgr ? -1.0 : 1.0);
float third = (((dir_1 * 2.0) * hw_2) / 3.0);
vec3 xs = vec3((local_94.x - third), local_94.x, (local_94.x + third));
float min_x = min(xs.x, xs.z);
uvec4 _e24 = outline_texel(rec_1);
uint count_1 = _e24.y;
float y0_1 = uintBitsToFloat(_e24.z);
float inv_h_1 = uintBitsToFloat(_e24.w);
bool hinted_1 = (hint_1 != 0u);
if (hinted_1) {
uvec4 _e41 = outline_texel(hint_1);
ha_1 = uintBitsToFloat(_e41);
uvec4 _e45 = outline_texel((hint_1 + 1u));
hb_1 = uintBitsToFloat(_e45);
uvec4 _e49 = outline_texel((hint_1 + 2u));
hc_1 = uintBitsToFloat(_e49);
}
float reach_1 = (hinted_1 ? OUTLINE_HINT_REACH : 0.0);
if ((count_1 > 1u)) {
float last_1 = float((count_1 - 1u));
b0_1 = uint(clamp(floor(((((((local_94.y - hw_2) - (2.0 * r_6)) - reach_1) / scale_1) - y0_1) * inv_h_1)), 0.0, last_1));
b1_1 = uint(clamp(floor((((((local_94.y + hw_2) + reach_1) / scale_1) - y0_1) * inv_h_1)), 0.0, last_1));
}
uint _e89 = b0_1;
band_1 = _e89;
bool loop_init_7 = true;
while(true) {
if (!loop_init_7) {
uint _e384 = band_1;
band_1 = (_e384 + 1u);
}
loop_init_7 = false;
uint _e91 = band_1;
uint _e92 = b1_1;
if ((_e91 <= _e92)) {
} else {
break;
}
{
e0_1 = -3e38;
e1_1 = 3e38;
if ((count_1 > 1u)) {
uint _e100 = band_1;
e0_1 = ((y0_1 + (float(_e100) / inv_h_1)) * scale_1);
uint _e105 = band_1;
e1_1 = ((y0_1 + (float((_e105 + 1u)) / inv_h_1)) * scale_1);
}
uint _e113 = band_1;
uvec4 _e115 = outline_texel((_e24.x + _e113));
bool sorted = (_e115.y > 4u);
k_3 = 0u;
bool loop_init_8 = true;
while(true) {
if (!loop_init_8) {
uint _e381 = k_3;
k_3 = (_e381 + 1u);
}
loop_init_8 = false;
uint _e121 = k_3;
if ((_e121 < _e115.y)) {
} else {
break;
}
{
uint _e126 = k_3;
uvec4 _e129 = outline_texel((_e115.x + (2u * _e126)));
uint _e132 = k_3;
uvec4 _e137 = outline_texel(((_e115.x + (2u * _e132)) + 1u));
if (((((uintBitsToFloat(_e137.w) * scale_1) + r_6) - min_x) <= -(hw_2))) {
if (sorted) {
break;
}
continue;
}
uint code_2 = _e137.z;
vec2 _e148 = outline_move((code_2 & 15u));
vec2 oa_1 = (_e148 * r_6);
vec2 _e154 = outline_move(((code_2 >> 4u) & 15u));
vec2 ob_1 = (_e154 * r_6);
p0_2 = ((uintBitsToFloat(_e129.xy) * scale_1) + oa_1);
p1_2 = ((uintBitsToFloat(_e129.zw) * scale_1) + oa_1);
p2_2 = ((uintBitsToFloat(_e137.xy) * scale_1) + ob_1);
wlo = -(hw_2);
whi = hw_2;
float _e174 = e0_1;
be0_1 = (_e174 + oa_1.y);
float _e178 = e1_1;
be1_1 = (_e178 + oa_1.y);
if (hinted_1) {
float _e184 = p0_2.y;
vec4 _e185 = ha_1;
vec4 _e186 = hb_1;
vec4 _e187 = hc_1;
float _e188 = outline_hint(_e184, _e185, _e186, _e187);
p0_2.y = _e188;
float _e191 = p1_2.y;
vec4 _e192 = ha_1;
vec4 _e193 = hb_1;
vec4 _e194 = hc_1;
float _e195 = outline_hint(_e191, _e192, _e193, _e194);
p1_2.y = _e195;
float _e198 = p2_2.y;
vec4 _e199 = ha_1;
vec4 _e200 = hb_1;
vec4 _e201 = hc_1;
float _e202 = outline_hint(_e198, _e199, _e200, _e201);
p2_2.y = _e202;
float _e203 = be0_1;
vec4 _e204 = ha_1;
vec4 _e205 = hb_1;
vec4 _e206 = hc_1;
float _e207 = outline_hint(_e203, _e204, _e205, _e206);
be0_1 = _e207;
float _e208 = be1_1;
vec4 _e209 = ha_1;
vec4 _e210 = hb_1;
vec4 _e211 = hc_1;
float _e212 = outline_hint(_e208, _e209, _e210, _e211);
be1_1 = _e212;
}
if (((code_2 & 256u) != 0u)) {
vec2 _e217 = p0_2;
vec2 _e218 = p2_2;
p1_2 = ((_e217 + _e218) * 0.5);
} else {
float _e222 = wlo;
float _e223 = be0_1;
wlo = max(_e222, (_e223 - local_94.y));
float _e227 = whi;
float _e228 = be1_1;
whi = min(_e227, (_e228 - local_94.y));
}
float _e233 = p0_2.y;
float q1y = (_e233 - local_94.y);
float _e237 = p2_2.y;
float q3y = (_e237 - local_94.y);
float _e240 = wlo;
float lo_6 = max(_e240, min(q1y, q3y));
float _e243 = whi;
float hi_6 = min(_e243, max(q1y, q3y));
if ((hi_6 <= lo_6)) {
continue;
}
float _e248 = p0_2.x;
vec3 q1x_1 = (vec3(_e248) - xs);
float _e252 = p2_2.x;
vec3 q3x_1 = (vec3(_e252) - xs);
vec3 min_qx = min(q1x_1, q3x_1);
vec3 max_qx = max(q1x_1, q3x_1);
if (all(lessThanEqual(max_qx, vec3(-(hw_2))))) {
continue;
}
float _e263 = wlo;
float _e264 = whi;
float _e266 = wlo;
float _e267 = whi;
float full_right = ((2.0 * hw_2) * (clamp(q3y, _e263, _e264) - clamp(q1y, _e266, _e267)));
bool r0_ = (min_qx.x >= hw_2);
bool r1_ = (min_qx.y >= hw_2);
bool r2_ = (min_qx.z >= hw_2);
if (r0_) {
local_95 = r1_;
} else {
local_95 = false;
}
bool _e280 = local_95;
if (_e280) {
local_96 = r2_;
} else {
local_96 = false;
}
bool _e284 = local_96;
if (_e284) {
vec3 _e285 = acc;
acc = (_e285 + vec3(full_right));
continue;
}
if (r0_) {
float _e290 = acc.x;
acc.x = (_e290 + full_right);
}
if (r1_) {
float _e294 = acc.y;
acc.y = (_e294 + full_right);
}
if (r2_) {
float _e298 = acc.z;
acc.z = (_e298 + full_right);
}
if (!(r0_)) {
local_97 = (max_qx.x > -(hw_2));
} else {
local_97 = false;
}
bool s0_1 = local_97;
if (!(r1_)) {
local_98 = (max_qx.y > -(hw_2));
} else {
local_98 = false;
}
bool s1_1 = local_98;
if (!(r2_)) {
local_99 = (max_qx.z > -(hw_2));
} else {
local_99 = false;
}
bool s2_ = local_99;
if (!(s0_1)) {
local_100 = s1_1;
} else {
local_100 = true;
}
bool _e328 = local_100;
if (!(_e328)) {
local_101 = s2_;
} else {
local_101 = true;
}
bool _e333 = local_101;
if (_e333) {
float _e335 = p1_2.y;
float q2y = (_e335 - local_94.y);
float a2y_1 = ((q1y - (2.0 * q2y)) + q3y);
float a1y_1 = (2.0 * (q2y - q1y));
bool y_rising = (q3y >= q1y);
vec2 _e349 = outline_roots2_(a2y_1, a1y_1, q1y, q3y, (y_rising ? vec2(lo_6, hi_6) : vec2(hi_6, lo_6)), y_rising);
if ((_e349.y > _e349.x)) {
float _e354 = p1_2.x;
vec3 q2x_1 = (vec3(_e354) - xs);
if (s0_1) {
float _e359 = acc.x;
float _e363 = outline_integrate_x(q1x_1.x, q2x_1.x, q3x_1.x, a2y_1, a1y_1, _e349, hw_2);
acc.x = (_e359 + _e363);
}
if (s1_1) {
float _e367 = acc.y;
float _e371 = outline_integrate_x(q1x_1.y, q2x_1.y, q3x_1.y, a2y_1, a1y_1, _e349, hw_2);
acc.y = (_e367 + _e371);
}
if (s2_) {
float _e375 = acc.z;
float _e379 = outline_integrate_x(q1x_1.z, q2x_1.z, q3x_1.z, a2y_1, a1y_1, _e349, hw_2);
acc.z = (_e375 + _e379);
}
}
}
}
}
}
}
vec3 _e387 = acc;
vec3 c_17 = min((abs(_e387) / vec3(((4.0 * hw_2) * hw_2))), vec3(1.0));
lcd_cov = vec4(c_17, 1.0);
return (((c_17.x + c_17.y) + c_17.z) / 3.0);
}
float outline_integrate(vec2 q1_1, vec2 q2_, vec2 q3_1, float lo_2, float hi_2, float hx_2) {
float acc_1 = 0.0;
vec2 a2_4 = ((q1_1 - (2.0 * q2_)) + q3_1);
vec2 a1_4 = (2.0 * (q2_ - q1_1));
bool y_rising_1 = (q3_1.y >= q1_1.y);
bool x_rising_1 = (q3_1.x >= q1_1.x);
vec4 A2_1 = a2_4.yyxx;
vec4 A1_1 = a1_4.yyxx;
vec4 V = vec4((y_rising_1 ? vec2(lo_2, hi_2) : vec2(hi_2, lo_2)), -(hx_2), hx_2);
bvec4 R = bvec2(y_rising_1, x_rising_1).xxyy;
vec4 SG = mix(vec4(-1.0), vec4(1.0), R);
vec4 C_1 = (q1_1.yyxx - V);
bvec4 sat0_1 = greaterThanEqual((C_1 * SG), vec4(0.0));
bvec4 sat1_1 = lessThanEqual(((q3_1.yyxx - V) * SG), vec4(0.0));
vec4 disc_1 = max(((A1_1 * A1_1) - ((4.0 * A2_1) * C_1)), vec4(0.0));
vec4 sq_2 = sqrt(disc_1);
vec4 qq_1 = (-0.5 * (A1_1 + mix(-(sq_2), sq_2, greaterThanEqual(A1_1, vec4(0.0)))));
bvec4 use_r1_1 = equal(lessThan(A1_1, vec4(0.0)), R);
bvec4 use_direct_1 = lessThanEqual((A1_1 * A1_1), abs((A2_1 * C_1)));
vec4 num_1 = mix(mix(C_1, qq_1, use_r1_1), (-(A1_1) + mix(-(sq_2), sq_2, R)), use_direct_1);
vec4 den_1 = mix(mix(qq_1, A2_1, use_r1_1), (2.0 * A2_1), use_direct_1);
bvec4 valid_1 = notEqual(den_1, vec4(0.0));
vec4 t_raw_1 = clamp(mix(vec4(0.0), (num_1 / mix(vec4(1.0), den_1, valid_1)), valid_1), vec4(0.0), vec4(1.0));
vec4 T = mix(mix(t_raw_1, vec4(1.0), sat1_1), vec4(0.0), sat0_1);
if ((T.y <= T.x)) {
return 0.0;
}
vec2 tc_1 = clamp(T.zw, T.xx, T.yy);
float t1_2 = (x_rising_1 ? tc_1.x : tc_1.y);
float t2_1 = max((x_rising_1 ? tc_1.y : tc_1.x), t1_2);
float _e117 = outline_inside(a2_4, a1_4, q1_1.x, t1_2, t2_1, hx_2);
acc_1 = _e117;
vec2 rab_1 = (x_rising_1 ? vec2(t2_1, T.y) : vec2(T.x, t1_2));
float d_9 = max((rab_1.y - rab_1.x), 0.0);
float tm_2 = (0.5 * (rab_1.x + rab_1.y));
float _e134 = acc_1;
acc_1 = (_e134 + ((d_9 * (((2.0 * a2_4.y) * tm_2) + a1_4.y)) * (2.0 * hx_2)));
float _e146 = acc_1;
return _e146;
}
float outline_coverage(uint rec_2, uint hint_2, vec2 local_102, float scale_2, float r_7, float hw_3, float hx_3) {
vec4 ha_2 = vec4(0.0);
vec4 hb_2 = vec4(0.0);
vec4 hc_2 = vec4(0.0);
uint b0_2 = 0u;
uint b1_2 = 0u;
float acc_2 = 0.0;
uint band_2 = 0u;
float e0_2 = 0.0;
float e1_2 = 0.0;
uint k_4 = 0u;
vec2 p0_3 = vec2(0.0);
vec2 p1_3 = vec2(0.0);
vec2 p2_3 = vec2(0.0);
float wlo_1 = 0.0;
float whi_1 = 0.0;
float be0_2 = 0.0;
float be1_2 = 0.0;
bool local_103 = false;
uvec4 _e7 = outline_texel(rec_2);
uint count_2 = _e7.y;
float y0_2 = uintBitsToFloat(_e7.z);
float inv_h_2 = uintBitsToFloat(_e7.w);
bool hinted_2 = (hint_2 != 0u);
if (hinted_2) {
uvec4 _e24 = outline_texel(hint_2);
ha_2 = uintBitsToFloat(_e24);
uvec4 _e28 = outline_texel((hint_2 + 1u));
hb_2 = uintBitsToFloat(_e28);
uvec4 _e32 = outline_texel((hint_2 + 2u));
hc_2 = uintBitsToFloat(_e32);
}
float reach_2 = (hinted_2 ? OUTLINE_HINT_REACH : 0.0);
if ((count_2 > 1u)) {
float last_2 = float((count_2 - 1u));
b0_2 = uint(clamp(floor(((((((local_102.y - hw_3) - (2.0 * r_7)) - reach_2) / scale_2) - y0_2) * inv_h_2)), 0.0, last_2));
b1_2 = uint(clamp(floor((((((local_102.y + hw_3) + reach_2) / scale_2) - y0_2) * inv_h_2)), 0.0, last_2));
}
uint _e71 = b0_2;
band_2 = _e71;
bool loop_init_9 = true;
while(true) {
if (!loop_init_9) {
uint _e266 = band_2;
band_2 = (_e266 + 1u);
}
loop_init_9 = false;
uint _e73 = band_2;
uint _e74 = b1_2;
if ((_e73 <= _e74)) {
} else {
break;
}
{
e0_2 = -3e38;
e1_2 = 3e38;
if ((count_2 > 1u)) {
uint _e82 = band_2;
e0_2 = ((y0_2 + (float(_e82) / inv_h_2)) * scale_2);
uint _e87 = band_2;
e1_2 = ((y0_2 + (float((_e87 + 1u)) / inv_h_2)) * scale_2);
}
uint _e95 = band_2;
uvec4 _e97 = outline_texel((_e7.x + _e95));
bool sorted_1 = (_e97.y > 4u);
k_4 = 0u;
bool loop_init_10 = true;
while(true) {
if (!loop_init_10) {
uint _e263 = k_4;
k_4 = (_e263 + 1u);
}
loop_init_10 = false;
uint _e103 = k_4;
if ((_e103 < _e97.y)) {
} else {
break;
}
{
uint _e108 = k_4;
uvec4 _e111 = outline_texel((_e97.x + (2u * _e108)));
uint _e114 = k_4;
uvec4 _e119 = outline_texel(((_e97.x + (2u * _e114)) + 1u));
if (((((uintBitsToFloat(_e119.w) * scale_2) + r_7) - local_102.x) <= -(hx_3))) {
if (sorted_1) {
break;
}
continue;
}
uint code_3 = _e119.z;
vec2 _e131 = outline_move((code_3 & 15u));
vec2 oa_2 = (_e131 * r_7);
vec2 _e137 = outline_move(((code_3 >> 4u) & 15u));
vec2 ob_2 = (_e137 * r_7);
p0_3 = ((uintBitsToFloat(_e111.xy) * scale_2) + oa_2);
p1_3 = ((uintBitsToFloat(_e111.zw) * scale_2) + oa_2);
p2_3 = ((uintBitsToFloat(_e119.xy) * scale_2) + ob_2);
wlo_1 = -(hw_3);
whi_1 = hw_3;
float _e157 = e0_2;
be0_2 = (_e157 + oa_2.y);
float _e161 = e1_2;
be1_2 = (_e161 + oa_2.y);
if (hinted_2) {
float _e167 = p0_3.y;
vec4 _e168 = ha_2;
vec4 _e169 = hb_2;
vec4 _e170 = hc_2;
float _e171 = outline_hint(_e167, _e168, _e169, _e170);
p0_3.y = _e171;
float _e174 = p1_3.y;
vec4 _e175 = ha_2;
vec4 _e176 = hb_2;
vec4 _e177 = hc_2;
float _e178 = outline_hint(_e174, _e175, _e176, _e177);
p1_3.y = _e178;
float _e181 = p2_3.y;
vec4 _e182 = ha_2;
vec4 _e183 = hb_2;
vec4 _e184 = hc_2;
float _e185 = outline_hint(_e181, _e182, _e183, _e184);
p2_3.y = _e185;
float _e186 = be0_2;
vec4 _e187 = ha_2;
vec4 _e188 = hb_2;
vec4 _e189 = hc_2;
float _e190 = outline_hint(_e186, _e187, _e188, _e189);
be0_2 = _e190;
float _e191 = be1_2;
vec4 _e192 = ha_2;
vec4 _e193 = hb_2;
vec4 _e194 = hc_2;
float _e195 = outline_hint(_e191, _e192, _e193, _e194);
be1_2 = _e195;
}
if (((code_3 & 256u) != 0u)) {
vec2 _e200 = p0_3;
vec2 _e201 = p2_3;
p1_3 = ((_e200 + _e201) * 0.5);
} else {
float _e205 = wlo_1;
float _e206 = be0_2;
wlo_1 = max(_e205, (_e206 - local_102.y));
float _e210 = whi_1;
float _e211 = be1_2;
whi_1 = min(_e210, (_e211 - local_102.y));
}
vec2 _e215 = p0_3;
vec2 q1_3 = (_e215 - local_102);
vec2 _e217 = p2_3;
vec2 q3_2 = (_e217 - local_102);
float _e219 = wlo_1;
float lo_7 = max(_e219, min(q1_3.y, q3_2.y));
float _e224 = whi_1;
float hi_7 = min(_e224, max(q1_3.y, q3_2.y));
if (!((hi_7 <= lo_7))) {
local_103 = (max(q1_3.x, q3_2.x) <= -(hx_3));
} else {
local_103 = true;
}
bool _e239 = local_103;
if (_e239) {
continue;
}
if ((min(q1_3.x, q3_2.x) >= hx_3)) {
float _e244 = acc_2;
float _e248 = wlo_1;
float _e249 = whi_1;
float _e252 = wlo_1;
float _e253 = whi_1;
acc_2 = (_e244 + ((2.0 * hx_3) * (clamp(q3_2.y, _e248, _e249) - clamp(q1_3.y, _e252, _e253))));
continue;
}
float _e258 = acc_2;
vec2 _e259 = p1_3;
float _e261 = outline_integrate(q1_3, (_e259 - local_102), q3_2, lo_7, hi_7, hx_3);
acc_2 = (_e258 + _e261);
}
}
}
}
float _e269 = acc_2;
return min((abs(_e269) / ((4.0 * hx_3) * hw_3)), 1.0);
}
float outline_glyph(Out i_6, vec2 screen_3) {
bool local_104 = false;
bool local_105 = false;
float z = i_6.radii.w;
uint rec_3 = uint(i_6.border.x);
uint hint_3 = uint(i_6.border.y);
float hw_5 = (0.5 / z);
uint mode_1 = uint((i_6.border.w + 0.5));
float across_2 = ((mode_1 == 3u) ? 3.0 : 1.0);
vec2 local_107 = (vec2(((screen_3.x - i_6.radii.x) / across_2), (i_6.radii.y - screen_3.y)) / vec2(z));
if ((mode_1 == 1u)) {
float _e40 = outline_slug(rec_3, hint_3, local_107, i_6.radii.z, i_6.border.z, hw_5);
return _e40;
}
if (!((mode_1 == 2u))) {
local_104 = (mode_1 == 4u);
} else {
local_104 = true;
}
bool _e49 = local_104;
if (_e49) {
local_105 = OUTLINE_SUBPIXEL;
} else {
local_105 = false;
}
bool _e54 = local_105;
if (_e54) {
float _e61 = outline_rgb(rec_3, hint_3, local_107, i_6.radii.z, i_6.border.z, hw_5, (mode_1 == 4u));
return _e61;
}
float _e66 = outline_coverage(rec_3, hint_3, local_107, i_6.radii.z, i_6.border.z, hw_5, hw_5);
return _e66;
}
float lcd_mask(Out i_7, vec2 screen_4) {
vec2 p_17 = floor((screen_4 - i_7.rect.xy));
ivec2 t_7 = (ivec2(i_7.uv.xy) + ivec2((int(p_17.x) * 3), int(p_17.y)));
vec4 _e19 = texelFetch(_group_0_binding_1_fs, t_7, 0);
vec4 _e27 = texelFetch(_group_0_binding_1_fs, (t_7 + ivec2(1, 0)), 0);
vec4 _e35 = texelFetch(_group_0_binding_1_fs, (t_7 + ivec2(2, 0)), 0);
vec3 c_18 = vec3(_e19.x, _e27.x, _e35.x);
lcd_cov = vec4(c_18, 1.0);
return (((c_18.x + c_18.y) + c_18.z) / 3.0);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8, _vs2fs_location9);
vec2 screen = vec2(0.0);
float spatial_a = 1.0;
vec2 p = vec2(0.0);
vec4 color = vec4(0.0);
bool local = false;
vec2 screen_1 = vec2(0.0);
float spatial_a_1 = 1.0;
vec4 col = vec4(0.0);
bool local_1 = false;
float d = 0.0;
bool local_2 = false;
bool local_3 = false;
float inner_d = 0.0;
bool local_4 = false;
bool local_5 = false;
float gd = 0.0;
bool local_6 = false;
float t = 0.0;
bool local_7 = false;
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
bool local_11 = false;
vec4 c = vec4(0.0);
bool local_12 = false;
bool local_13 = false;
vec2 uv_pos = vec2(0.0);
bool local_14 = false;
bool tapped = false;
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
bool local_26 = false;
float lit = 0.0;
float cov = 0.0;
bool local_27 = false;
bool local_28 = false;
bool local_29 = false;
bool local_30 = false;
bool local_31 = false;
bool local_32 = false;
bool local_33 = false;
bool local_34 = false;
bool local_35 = false;
bool local_36 = false;
bool local_37 = false;
bool local_38 = false;
bool local_39 = false;
bool local_40 = false;
float _e1 = fragment_kind(i_1);
if ((_e1 == 8.0)) {
vec4 _e7 = _group_0_binding_3_fs;
vec2 screen_win_1 = (i_1.pos.xy + _e7.xy);
screen = screen_win_1;
if ((i_1.spatial_id != 0u)) {
vec3 _e17 = eval_spatial(i_1.spatial_id, screen_win_1);
spatial_a = _e17.z;
float _e19 = spatial_a;
if (!((_e19 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen = (screen_win_1 - _e17.xy);
}
vec2 _e27 = screen;
p = (_e27 - i_1.rect.xy);
bool additive = (i_1.params.x == 1.0);
if ((i_1.border.y != 0.0)) {
vec2 _e41 = screen;
vec2 q_5 = (_e41 - i_1.border.zw);
float c_19 = cos(i_1.border.y);
float s_7 = sin(i_1.border.y);
p = ((i_1.border.zw + vec2(((c_19 * q_5.x) + (s_7 * q_5.y)), ((c_19 * q_5.y) - (s_7 * q_5.x)))) - i_1.rect.xy);
vec2 _e68 = p;
vec2 local_108 = (_e68 - vec2(0.5));
vec2 base = floor(local_108);
vec2 f_1 = (local_108 - base);
ivec2 t0_1 = ivec2(base);
vec4 _e77 = layer_texel(t0_1, i_1.rect.zw, additive);
vec4 _e84 = layer_texel((t0_1 + ivec2(1, 0)), i_1.rect.zw, additive);
vec4 _e93 = layer_texel((t0_1 + ivec2(0, 1)), i_1.rect.zw, additive);
vec4 _e100 = layer_texel((t0_1 + ivec2(1, 1)), i_1.rect.zw, additive);
color = mix(mix(_e77, _e84, f_1.x), mix(_e93, _e100, f_1.x), f_1.y);
} else {
vec2 _e105 = p;
if (!(any(lessThan(_e105, vec2(0.0))))) {
vec2 _e113 = p;
local = any(greaterThanEqual(_e113, i_1.rect.zw));
} else {
local = true;
}
bool _e119 = local;
if (_e119) {
discard;
} else {
if ((i_1.uv.z > 0.0)) {
vec2 _e124 = p;
vec2 local_109 = (((_e124 * i_1.uv.zw) / i_1.rect.zw) - vec2(0.5));
ivec2 hi_8 = max((ivec2(i_1.uv.zw) - ivec2(1)), ivec2(0));
vec2 base_1 = floor(local_109);
vec2 f_2 = (local_109 - base_1);
ivec2 t0_2 = min(max(ivec2(base_1), ivec2(0)), hi_8);
ivec2 t1_3 = min(max((ivec2(base_1) + ivec2(1, 1)), ivec2(0)), hi_8);
vec4 _e157 = layer_load(t0_2, additive);
vec4 _e161 = layer_load(ivec2(t1_3.x, t0_2.y), additive);
vec4 _e167 = layer_load(ivec2(t0_2.x, t1_3.y), additive);
vec4 _e168 = layer_load(t1_3, additive);
color = mix(mix(_e157, _e161, f_2.x), mix(_e167, _e168, f_2.x), f_2.y);
} else {
vec2 _e173 = p;
vec4 _e176 = layer_load(ivec2(floor(_e173)), additive);
color = _e176;
}
}
}
vec4 _e177 = color;
vec2 _e181 = screen;
vec4 _e186 = _group_0_binding_0_fs.flags;
float _e188 = clip_alpha_stops(_e181, i_1.clip, i_1.fade, _e186.zw);
vec2 _e190 = screen;
float _e192 = hole_alpha(_e190, i_1.radii);
float _e194 = spatial_a;
_fs2p_location0 = ((((_e177 * i_1.fill.w) * _e188) * _e192) * _e194);
return;
}
float _e196 = fragment_kind(i_1);
if ((_e196 > 11.5)) {
discard;
}
vec4 _e202 = _group_0_binding_3_fs;
vec2 screen_win_2 = (i_1.pos.xy + _e202.xy);
screen_1 = screen_win_2;
if ((i_1.spatial_id != 0u)) {
vec3 _e212 = eval_spatial(i_1.spatial_id, screen_win_2);
spatial_a_1 = _e212.z;
float _e214 = spatial_a_1;
if (!((_e214 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen_1 = (screen_win_2 - _e212.xy);
}
vec2 half_8 = (i_1.rect.zw * 0.5);
vec2 center_1 = (i_1.rect.xy + half_8);
if ((_e196 < 0.5)) {
if ((i_1.uv.z == 0.0)) {
local_1 = (i_1.uv.w < 0.0);
} else {
local_1 = false;
}
bool slanted = local_1;
if (slanted) {
vec2 _e247 = screen_1;
float _e252 = sd_slanted((_e247 - center_1), half_8, i_1.radii, i_1.uv.x);
d = _e252;
} else {
vec2 _e253 = screen_1;
float _e256 = sd_rounded((_e253 - center_1), half_8, i_1.radii);
d = _e256;
}
float soft_2 = max(i_1.params.z, 0.5);
float bw_2 = i_1.params.x;
if ((bw_2 > 0.0)) {
vec4 w_3 = i_1.uv;
if (!(slanted)) {
local_2 = (w_3.z >= 0.0);
} else {
local_2 = false;
}
bool _e273 = local_2;
if (_e273) {
local_3 = any(notEqual(w_3, vec4(0.0)));
} else {
local_3 = false;
}
bool sides = local_3;
float _e282 = d;
inner_d = (_e282 + bw_2);
if (sides) {
vec2 ih = max((half_8 - (vec2((w_3.y + w_3.w), (w_3.x + w_3.z)) * 0.5)), vec2(0.0));
vec2 ic = (center_1 + (vec2((w_3.w - w_3.y), (w_3.x - w_3.z)) * 0.5));
vec4 cut = vec4(max(w_3.x, w_3.w), max(w_3.x, w_3.y), max(w_3.z, w_3.y), max(w_3.z, w_3.w));
vec2 _e321 = screen_1;
float _e332 = sd_rounded((_e321 - ic), ih, (sign(i_1.radii) * max((abs(i_1.radii) - cut), vec4(0.0))));
inner_d = _e332;
}
float _e335 = d;
float _e336 = inner_d;
if (!(sides)) {
if (!(slanted)) {
local_5 = any(notEqual(i_1.radii, vec4(0.0)));
} else {
local_5 = true;
}
bool _e351 = local_5;
local_4 = _e351;
} else {
local_4 = false;
}
bool _e353 = local_4;
vec4 _e354 = border_over(i_1.fill, i_1.border, _e335, _e336, soft_2, bw_2, i_1.params.w, _e353);
col = _e354;
} else {
float _e356 = d;
col = (i_1.fill * clamp((0.5 - (_e356 / (soft_2 * 2.0))), 0.0, 1.0));
}
} else {
if ((_e196 < 1.5)) {
float sigma_3 = max(i_1.params.z, 0.01);
vec4 radii_6 = min(abs(((i_1.uv.z > 0.0) ? i_1.radii.xxxx : i_1.radii)), vec4(min(half_8.x, half_8.y)));
vec2 _e387 = screen_1;
float _e389 = shadow((_e387 - center_1), half_8, sigma_3, radii_6);
col = (i_1.fill * _e389);
if ((i_1.uv.z > 0.0)) {
vec2 hole = (i_1.uv.zw * 0.5);
vec4 _e399 = col;
vec2 _e400 = screen_1;
float _e411 = sd_rounded((_e400 - ((i_1.rect.xy + i_1.uv.xy) + hole)), hole, vec4(i_1.radii.w));
col = (_e399 * clamp((0.5 + _e411), 0.0, 1.0));
}
} else {
if ((_e196 > 6.5)) {
vec2 _e420 = screen_1;
float _e423 = sd_rounded((_e420 - center_1), half_8, i_1.radii);
if ((_e196 > 10.5)) {
gd = _e423;
if ((i_1.uv.z == 0.0)) {
local_6 = (i_1.uv.w != 0.0);
} else {
local_6 = false;
}
bool _e438 = local_6;
if (_e438) {
vec2 _e439 = screen_1;
float _e444 = sd_slanted((_e439 - center_1), half_8, i_1.radii, i_1.uv.w);
gd = _e444;
}
float soft_3 = max(i_1.params.z, 0.5);
float _e449 = gd;
float cov_3 = clamp((0.5 - (_e449 / (soft_3 * 2.0))), 0.0, 1.0);
float t0_raw = i_1.params.x;
float t1_raw = i_1.params.w;
bool lower_open = (t0_raw >= 1.5);
bool upper_open = (t1_raw >= 1.5);
float t0_3 = (lower_open ? (t0_raw - 2.0) : t0_raw);
float t1_4 = (upper_open ? (t1_raw - 2.0) : t1_raw);
if ((i_1.uv.z > 0.0)) {
vec2 _e477 = screen_1;
t = length((((_e477 - i_1.rect.xy) - i_1.uv.xy) / i_1.uv.zw));
} else {
if ((i_1.uv.z < 0.0)) {
vec2 _e492 = screen_1;
vec2 q_6 = ((_e492 - i_1.rect.xy) - i_1.uv.xy);
float horiz = ((q_6.x < 0.0) ? -1.5707964 : 1.5707964);
float raw_a = ((q_6.y == 0.0) ? ((q_6.x == 0.0) ? 0.0 : horiz) : atan(q_6.x, -(q_6.y)));
float a_11 = (raw_a - i_1.uv.w);
float turn = (a_11 * 0.15915494);
t = (turn - floor(turn));
} else {
vec2 _e525 = screen_1;
t = (0.5 + dot((_e525 - center_1), i_1.uv.xy));
}
}
if (lower_open) {
float _e534 = t;
local_7 = (_e534 < t0_3);
} else {
local_7 = false;
}
bool _e537 = local_7;
if (!(_e537)) {
if (upper_open) {
float _e543 = t;
local_9 = (_e543 >= t1_4);
} else {
local_9 = false;
}
bool _e546 = local_9;
local_8 = _e546;
} else {
local_8 = true;
}
bool _e548 = local_8;
if (_e548) {
col = vec4(0.0);
} else {
float _e551 = t;
float _e558 = t;
float u_3 = ((t1_4 <= (t0_3 + 1e-6)) ? ((_e558 >= t0_3) ? 1.0 : 0.0) : clamp(((_e551 - t0_3) / (t1_4 - t0_3)), 0.0, 1.0));
col = (mix(i_1.fill, i_1.border, u_3) * cov_3);
}
} else {
if ((_e196 > 9.5)) {
if ((i_1.uv.w > 0.5)) {
vec2 _e578 = screen_1;
float _e587 = deco_line_cov((_e578 - i_1.rect.xy), i_1.rect.zw, i_1.params.x, i_1.uv);
col = (i_1.fill * _e587);
} else {
float soft_4 = max(i_1.params.z, 0.5);
float bw_3 = i_1.params.x;
float ring_1 = (clamp((0.5 - (_e423 / (soft_4 * 2.0))), 0.0, 1.0) - clamp((0.5 - ((_e423 + bw_3) / (soft_4 * 2.0))), 0.0, 1.0));
float _e614 = screen_1.y;
float t_8 = clamp(((_e614 - i_1.rect.y) / max(i_1.rect.w, 1.0)), 0.0, 1.0);
vec2 _e626 = screen_1;
vec2 _e633 = ring_arc((_e626 - i_1.rect.xy), i_1.rect.zw, i_1.radii, bw_3);
float _e641 = dash_cov(_e633.x, _e633.y, i_1.uv.xyz);
col = (mix(i_1.fill, i_1.border, t_8) * (ring_1 * _e641));
}
} else {
uint flags = uint((max(i_1.params.z, 0.0) + 0.5));
bool premultiplied_1 = ((flags & 1u) != 0u);
bool tinted = ((flags & 2u) != 0u);
bool nearest = ((flags & 4u) != 0u);
bool display_p3_ = ((flags & 8u) != 0u);
bool linear_1 = ((flags & 16u) != 0u);
bool bt2020_ = ((flags & 32u) != 0u);
bool invert = ((flags & 64u) != 0u);
bool opaque = ((flags & 128u) != 0u);
uint gamut_1 = (bt2020_ ? 2u : (display_p3_ ? 1u : 0u));
float _e691 = _group_0_binding_0_fs.flags.x;
bool srgb_blend = (_e691 > 0.5);
if (!(tinted)) {
if (premultiplied_1) {
local_11 = !(srgb_blend);
} else {
local_11 = false;
}
bool _e701 = local_11;
local_10 = _e701;
} else {
local_10 = true;
}
bool hw_bilinear = local_10;
uint wrap = uint((max(i_1.params.w, 0.0) + 0.5));
ivec2 lo_8 = ivec2(i_1.uv.xy);
ivec2 hi_9 = max(((lo_8 + ivec2(i_1.uv.zw)) - ivec2(1)), lo_8);
if (!((wrap <= 1u))) {
if ((i_1.border.z > 0.0)) {
local_13 = (i_1.border.w > 0.0);
} else {
local_13 = false;
}
bool _e739 = local_13;
local_12 = _e739;
} else {
local_12 = true;
}
bool _e741 = local_12;
if (_e741) {
ivec2 dim = ((hi_9 - lo_8) + ivec2(1));
if ((wrap <= 1u)) {
vec2 _e749 = screen_1;
uv_pos = (((_e749 - i_1.rect.xy) * i_1.uv.zw) / i_1.rect.zw);
} else {
vec2 _e759 = screen_1;
uv_pos = (((_e759 - i_1.border.xy) * i_1.uv.zw) / i_1.border.zw);
if ((wrap == 2u)) {
vec2 _e771 = uv_pos;
uv_pos = clamp(_e771, vec2(-1.0), (vec2(dim) + vec2(1.0)));
} else {
vec2 period_2 = (vec2(dim) * ((wrap == 4u) ? 2.0 : 1.0));
float _e787 = uv_pos.x;
if ((abs(_e787) > 1048576.0)) {
float _e793 = uv_pos.x;
float _e796 = uv_pos.x;
uv_pos.x = (_e793 - (period_2.x * floor((_e796 / period_2.x))));
}
float _e803 = uv_pos.y;
if ((abs(_e803) > 1048576.0)) {
float _e809 = uv_pos.y;
float _e812 = uv_pos.y;
uv_pos.y = (_e809 - (period_2.y * floor((_e812 / period_2.y))));
}
}
}
if (nearest) {
vec2 _e818 = uv_pos;
ivec2 b_6 = ivec2(floor(_e818));
int _e823 = wrap_texel(b_6.x, dim.x, wrap);
int _e826 = wrap_texel(b_6.y, dim.y, wrap);
ivec2 t_9 = (lo_8 + ivec2(_e823, _e826));
vec4 _e829 = image_texel(t_9, premultiplied_1, gamut_1, linear_1);
c = _e829;
} else {
if ((wrap < 3u)) {
local_14 = hw_bilinear;
} else {
local_14 = false;
}
bool _e835 = local_14;
if (_e835) {
vec2 _e836 = uv_pos;
vec4 _e838 = image_sample_clamped(_e836, lo_8, hi_9, false);
c = _e838;
} else {
if ((wrap < 3u)) {
local_15 = srgb_blend;
} else {
local_15 = false;
}
bool _e846 = local_15;
if (_e846) {
local_16 = (gamut_1 == 0u);
} else {
local_16 = false;
}
bool _e852 = local_16;
if (_e852) {
local_17 = !(linear_1);
} else {
local_17 = false;
}
bool _e857 = local_17;
if (_e857) {
float _e863 = _group_0_binding_0_fs.pad.x;
local_18 = (_e863 > 0.5);
} else {
local_18 = false;
}
bool _e867 = local_18;
if (_e867) {
if (!(opaque)) {
local_20 = !(premultiplied_1);
} else {
local_20 = true;
}
bool _e875 = local_20;
local_19 = _e875;
} else {
local_19 = false;
}
bool _e877 = local_19;
if (_e877) {
vec2 _e878 = uv_pos;
vec4 _e880 = image_sample_clamped(_e878, lo_8, hi_9, true);
c = _e880;
if (!(opaque)) {
float _e885 = c.w;
local_21 = (_e885 >= 1.0);
} else {
local_21 = true;
}
bool _e889 = local_21;
tapped = _e889;
}
bool _e890 = tapped;
if (!(_e890)) {
vec2 _e892 = uv_pos;
vec2 local_110 = (_e892 - vec2(0.5));
vec2 base_2 = floor(local_110);
vec2 f_3 = (local_110 - base_2);
ivec2 b_7 = ivec2(base_2);
int _e902 = wrap_texel(b_7.x, dim.x, wrap);
int tx0_ = (lo_8.x + _e902);
int _e907 = wrap_texel(b_7.y, dim.y, wrap);
int ty0_ = (lo_8.y + _e907);
int _e914 = wrap_texel((b_7.x + 1), dim.x, wrap);
int tx1_ = (lo_8.x + _e914);
int _e921 = wrap_texel((b_7.y + 1), dim.y, wrap);
int ty1_ = (lo_8.y + _e921);
vec4 _e924 = image_texel(ivec2(tx0_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e926 = image_texel(ivec2(tx1_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e930 = image_texel(ivec2(tx0_, ty1_), premultiplied_1, gamut_1, linear_1);
vec4 _e932 = image_texel(ivec2(tx1_, ty1_), premultiplied_1, gamut_1, linear_1);
c = mix(mix(_e924, _e926, f_3.x), mix(_e930, _e932, f_3.x), f_3.y);
}
}
}
} else {
c = vec4(0.0);
}
if ((gamut_1 != 0u)) {
local_22 = !(tinted);
} else {
local_22 = false;
}
bool _e945 = local_22;
if (_e945) {
local_23 = !(srgb_blend);
} else {
local_23 = false;
}
bool _e950 = local_23;
if (_e950) {
vec4 _e951 = c;
vec3 _e953 = p3_to_srgb_linear(_e951.xyz);
vec4 _e954 = c;
vec3 _e956 = bt2020_to_srgb_linear(_e954.xyz);
float _e961 = c.w;
c = vec4(((gamut_1 == 2u) ? _e956 : _e953), _e961);
}
if (invert) {
local_24 = !(tinted);
} else {
local_24 = false;
}
bool _e967 = local_24;
if (_e967) {
if (srgb_blend) {
float _e969 = c.w;
vec4 _e971 = c;
float _e978 = c.w;
c = vec4(max((vec3(_e969) - _e971.xyz), vec3(0.0)), _e978);
} else {
float _e981 = c.w;
if ((_e981 > 0.0)) {
vec4 _e984 = c;
float _e987 = c.w;
vec3 straight = clamp((_e984.xyz / vec3(_e987)), vec3(0.0), vec3(1.0));
vec3 _e997 = srgb_encode(straight);
vec3 inv_srgb = (vec3(1.0) - _e997);
vec3 inv_lin = mix(pow(((inv_srgb + vec3(0.055)) / vec3(1.055)), vec3(2.4)), (inv_srgb / vec3(12.92)), lessThanEqual(inv_srgb, vec3(0.04045)));
float _e1016 = c.w;
float _e1019 = c.w;
c = vec4((inv_lin * _e1016), _e1019);
}
}
}
float cov_4 = clamp((0.5 - _e423), 0.0, 1.0);
if (tinted) {
float _e1028 = c.w;
col = (i_1.fill * (_e1028 * cov_4));
} else {
vec4 _e1031 = c;
col = (_e1031 * (i_1.fill.w * cov_4));
}
}
}
} else {
if ((_e196 > 4.5)) {
local_25 = (_e196 < 5.5);
} else {
local_25 = false;
}
bool _e1043 = local_25;
if (_e1043) {
vec2 _e1045 = screen_1;
float _e1056 = segment(_e1045, i_1.radii.xy, i_1.radii.zw, i_1.params.x, (i_1.params.z > 0.5));
col = (i_1.fill * _e1056);
} else {
if ((_e196 > 5.5)) {
local_26 = (_e196 < 6.5);
} else {
local_26 = false;
}
bool _e1065 = local_26;
if (_e1065) {
vec2 _e1067 = screen_1;
float _e1079 = triangle(_e1067, i_1.radii.xy, i_1.radii.zw, i_1.uv.xy, uint((i_1.params.x + 0.5)));
col = (i_1.fill * _e1079);
} else {
if ((_e196 > 2.5)) {
if ((_e196 < 3.5)) {
float spread = i_1.params.x;
vec2 ih_1 = max((half_8 - vec2(spread)), vec2(0.0));
vec2 _e1092 = screen_1;
vec2 q_7 = ((_e1092 - center_1) - i_1.uv.xy);
if ((i_1.params.z < 0.3)) {
float _e1112 = box_cov(q_7, ih_1, (sign(i_1.radii) * max((abs(i_1.radii) - vec4(spread)), vec4(0.0))));
lit = _e1112;
} else {
vec4 radii_7 = max(min((abs(i_1.radii) - vec4(spread)), vec4(min(ih_1.x, ih_1.y))), vec4(0.0));
float _e1127 = shadow(q_7, ih_1, i_1.params.z, radii_7);
lit = _e1127;
}
vec2 _e1129 = screen_1;
float _e1132 = box_cov((_e1129 - center_1), half_8, i_1.radii);
float _e1134 = lit;
col = ((i_1.fill * _e1132) * (1.0 - clamp(_e1134, 0.0, 1.0)));
} else {
vec2 _e1141 = screen_1;
float _e1144 = sd_rounded((_e1141 - center_1), half_8, i_1.radii);
float _e1146 = screen_1.y;
float t_10 = clamp(((_e1146 - i_1.rect.y) / max(i_1.rect.w, 1.0)), 0.0, 1.0);
float soft_5 = max(i_1.params.z, 0.5);
float bw_4 = i_1.params.x;
if ((bw_4 > 0.0)) {
vec4 _e1178 = border_over(i_1.fill, mix(i_1.border, i_1.uv, t_10), _e1144, (_e1144 + bw_4), soft_5, bw_4, i_1.params.w, any(notEqual(i_1.radii, vec4(0.0))));
col = _e1178;
} else {
col = (mix(i_1.fill, i_1.uv, t_10) * clamp((0.5 - (_e1144 / (soft_5 * 2.0))), 0.0, 1.0));
}
}
} else {
bool rotated = (i_1.params.x != 0.0);
if ((i_1.radii.w > 0.0)) {
vec2 _e1200 = screen_1;
float _e1201 = outline_glyph(i_1, _e1200);
cov = _e1201;
} else {
if ((i_1.radii.x > 0.5)) {
if (!((i_1.uv.z > 0.0))) {
local_28 = rotated;
} else {
local_28 = true;
}
bool _e1216 = local_28;
local_27 = !(_e1216);
} else {
local_27 = false;
}
bool _e1219 = local_27;
if (_e1219) {
vec2 _e1220 = screen_1;
float _e1221 = lcd_mask(i_1, _e1220);
cov = _e1221;
} else {
if (!((i_1.uv.z > 0.0))) {
local_29 = rotated;
} else {
local_29 = true;
}
bool _e1230 = local_29;
if (_e1230) {
vec2 _e1231 = screen_1;
vec2 p_18 = (rotated ? i_1.p : _e1231);
vec2 span_1 = ((i_1.uv.z > 0.0) ? i_1.uv.zw : i_1.rect.zw);
vec2 local_111 = ((((p_18 - i_1.rect.xy) * span_1) / i_1.rect.zw) - vec2(0.5));
ivec2 uv_1 = ivec2((i_1.uv.xy + floor(local_111)));
vec2 f_4 = fract(local_111);
vec4 _e1261 = texelFetch(_group_0_binding_1_fs, uv_1, 0);
vec4 _e1269 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(1, 0)), 0);
vec4 _e1279 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(0, 1)), 0);
vec4 _e1287 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(1, 1)), 0);
cov = mix(mix(_e1261.x, _e1269.x, f_4.x), mix(_e1279.x, _e1287.x, f_4.x), f_4.y);
} else {
vec2 _e1295 = screen_1;
ivec2 texel = ivec2((i_1.uv.xy + floor((_e1295 - i_1.rect.xy))));
vec4 _e1304 = texelFetch(_group_0_binding_1_fs, texel, 0);
cov = _e1304.x;
}
}
}
if ((i_1.params.w < 0.0)) {
float _e1310 = cov;
col = vec4((roundEven((_e1310 * 255.0)) / 255.0));
} else {
float _e1318 = cov;
col = (i_1.fill * pow(_e1318, i_1.params.w));
}
}
}
}
}
}
}
vec4 _e1323 = col;
vec2 _e1324 = screen_1;
vec4 _e1329 = _group_0_binding_0_fs.flags;
float _e1331 = clip_alpha_stops(_e1324, i_1.clip, i_1.fade, _e1329.zw);
float _e1333 = spatial_a_1;
vec4 source = ((_e1323 * _e1331) * _e1333);
if ((_e196 == 0.0)) {
local_30 = (i_1.params.x == 0.0);
} else {
local_30 = false;
}
bool _e1344 = local_30;
if (_e1344) {
local_31 = (i_1.fill.w > 0.0);
} else {
local_31 = false;
}
bool _e1352 = local_31;
if (_e1352) {
local_32 = (i_1.fill.w < 1.0);
} else {
local_32 = false;
}
bool flat_fill = local_32;
if ((_e196 == 2.0)) {
local_33 = (i_1.radii.w == 0.0);
} else {
local_33 = false;
}
bool _e1370 = local_33;
if (_e1370) {
local_34 = (i_1.radii.x == 0.0);
} else {
local_34 = false;
}
bool _e1378 = local_34;
if (_e1378) {
local_35 = (i_1.params.x == 0.0);
} else {
local_35 = false;
}
bool _e1386 = local_35;
if (_e1386) {
local_36 = (i_1.uv.z == 0.0);
} else {
local_36 = false;
}
bool _e1394 = local_36;
if (_e1394) {
local_37 = (i_1.params.w >= 0.0);
} else {
local_37 = false;
}
bool gray_mask = local_37;
float _e1406 = _group_0_binding_0_fs.flags.y;
if ((_e1406 > 0.5)) {
float _e1413 = _group_0_binding_3_fs.z;
local_38 = (_e1413 == 0.0);
} else {
local_38 = false;
}
bool _e1417 = local_38;
if (_e1417) {
if (!(flat_fill)) {
local_40 = gray_mask;
} else {
local_40 = true;
}
bool _e1424 = local_40;
local_39 = _e1424;
} else {
local_39 = false;
}
bool _e1426 = local_39;
if (_e1426) {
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec2 p;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
const float SHADOW_INSIDE = 0.99863124;
const float PINNED_KIND = -1.0;
const float OUTLINE_HINT_REACH = 1.5;
const bool OUTLINE_SUBPIXEL = false;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
smooth out vec2 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out vec4 _vs2fs_location7;
flat out uvec4 _vs2fs_location8;
flat out uint _vs2fs_location9;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_41 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v_2 = (vec2(e) - q);
if (!((v_2.x <= 0.0))) {
local_41 = (v_2.y <= 0.0);
} else {
local_41 = true;
}
bool _e19 = local_41;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_2.y, v_2.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_2) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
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
bool local_42 = false;
if (!((slant == 0.0))) {
local_42 = (half_2.y <= 0.0);
} else {
local_42 = true;
}
bool _e13 = local_42;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_5 = clamp(slant, -(max_t), max_t);
float hx_4 = max((half_2.x - (abs(t_5) * half_2.y)), 0.0);
float c_11 = inversesqrt((1.0 + (t_5 * t_5)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_5 * p_3.y)) * c_11), p_3.y), vec2((hx_4 * c_11), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_4 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_4;
}
return ((x_4 * x_4) * (3.0 - (2.0 * x_4)));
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
float x_5 = (d_2 / w_1);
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
if ((x_5 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_5 - _e37) / span));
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
float clip_alpha_stops(vec2 p_4, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_43 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_43 = (c_1.w > c_1.y);
} else {
local_43 = false;
}
bool _e13 = local_43;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c_1.xy), (c_1.zw - p_4));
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
uint lo_3 = uint((stops.x + 0.5));
uint hi_3 = uint((stops.y + 0.5));
vec4 ts_1 = (vec4(float((lo_3 & 255u)), float(((lo_3 >> 16u) & 255u)), float(((hi_3 >> 8u) & 255u)), 200.0) * 0.005);
vec4 ys_1 = (vec4(float(((lo_3 >> 8u) & 255u)), float((hi_3 & 255u)), float(((hi_3 >> 16u) & 255u)), 200.0) * 0.005);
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
vec2 half_6 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c_1.xy) - half_6), half_6, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_3 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_3, vec3(0.41666666))) - vec3(0.055)), (v_3 * 12.92), lessThanEqual(v_3, vec3(0.0031308)));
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
int p_15 = (2 * n);
m_1 = (k_1 % p_15);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_15);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_15 - 1) - _e28);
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
Out base_vs(In i_2) {
bool local_44 = false;
bool local_45 = false;
float grow = 0.0;
bool local_46 = false;
bool local_47 = false;
bool local_48 = false;
bool local_49 = false;
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_50 = false;
bool local_51 = false;
bool local_52 = false;
bool local_53 = false;
bool local_54 = false;
bool local_55 = false;
bool local_56 = false;
bool local_57 = false;
bool local_58 = false;
bool local_59 = false;
vec2 sp_off = vec2(0.0);
bool local_60 = false;
bool local_61 = false;
bool local_62 = false;
bool local_63 = false;
vec2 screen_2 = vec2(0.0);
bool local_64 = false;
bool local_65 = false;
bool local_66 = false;
bool local_67 = false;
Out o = Out(vec4(0.0), vec2(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), 0u);
vec2 corner = vec2(float((i_2.vi & 1u)), float((i_2.vi >> 1u)));
uint pb = floatBitsToUint(i_2.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local_44 = ((pb & 1048560u) != 0u);
} else {
local_44 = false;
}
bool has_sp = local_44;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_45 = (raw_sid < 256u);
} else {
local_45 = false;
}
bool _e35 = local_45;
uint sid_1 = (_e35 ? raw_sid : 0u);
float kind = (has_sp ? float((pb & 15u)) : i_2.params.y);
grow = (1.0 + (i_2.params.z * 2.0));
if ((kind > 0.5)) {
local_46 = (kind < 1.5);
} else {
local_46 = false;
}
bool _e57 = local_46;
if (_e57) {
grow = ((i_2.params.z * 3.0) + 1.0);
} else {
if ((kind > 1.5)) {
local_47 = (kind < 2.5);
} else {
local_47 = false;
}
bool _e71 = local_47;
if (_e71) {
grow = 0.0;
} else {
if ((kind > 2.5)) {
local_48 = (kind < 3.5);
} else {
local_48 = false;
}
bool _e80 = local_48;
if (_e80) {
grow = 1.0;
} else {
if ((kind > 4.5)) {
local_49 = (kind < 9.5);
} else {
local_49 = false;
}
bool _e89 = local_49;
if (_e89) {
grow = 1.0;
}
}
}
}
float _e93 = grow;
lo = (i_2.rect.xy - vec2(_e93));
float _e99 = grow;
vec2 size_3 = ((kind > 11.5) ? vec2(0.0) : (i_2.rect.zw + vec2((2.0 * _e99))));
vec2 _e109 = lo;
hi = (_e109 + size_3);
if ((kind < 1.5)) {
local_50 = (i_2.uv.z < 0.0);
} else {
local_50 = false;
}
bool _e121 = local_50;
if (_e121) {
vec2 _e122 = lo;
lo = max(_e122, (i_2.rect.xy + i_2.uv.xy));
vec2 _e129 = hi;
vec2 _e140 = lo;
hi = max(min(_e129, (i_2.rect.xy + vec2(-(i_2.uv.z), i_2.uv.w))), _e140);
}
if ((kind > 1.5)) {
local_51 = (kind < 2.5);
} else {
local_51 = false;
}
bool _e149 = local_51;
if (_e149) {
local_52 = (i_2.params.x != 0.0);
} else {
local_52 = false;
}
bool _e157 = local_52;
if (!(_e157)) {
if ((kind > 7.5)) {
local_54 = (kind < 8.5);
} else {
local_54 = false;
}
bool _e168 = local_54;
if (_e168) {
local_55 = (i_2.border.y != 0.0);
} else {
local_55 = false;
}
bool _e176 = local_55;
local_53 = _e176;
} else {
local_53 = true;
}
bool rotated_quad = local_53;
bool clip_finite = all(lessThan((floatBitsToUint(i_2.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e188 = lo;
vec2 _e189 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e188, _e189)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (!(rotated_quad)) {
local_56 = clip_finite;
} else {
local_56 = false;
}
bool _e203 = local_56;
if (_e203) {
local_57 = quad_finite;
} else {
local_57 = false;
}
bool _e207 = local_57;
if (_e207) {
if (!((i_2.clip.z <= i_2.clip.x))) {
local_58 = (i_2.clip.w <= i_2.clip.y);
} else {
local_58 = true;
}
bool _e222 = local_58;
if (_e222) {
vec2 _e223 = lo;
hi = _e223;
} else {
vec2 _e224 = lo;
lo = max(_e224, (i_2.clip.xy - vec2(1.0)));
vec2 _e231 = hi;
hi = min(_e231, (i_2.clip.zw + vec2(1.0)));
float _e239 = hi.x;
float _e241 = lo.x;
if (!((_e239 <= _e241))) {
float _e247 = hi.y;
float _e249 = lo.y;
local_59 = (_e247 <= _e249);
} else {
local_59 = true;
}
bool _e252 = local_59;
if (_e252) {
vec2 _e253 = lo;
hi = _e253;
}
}
}
if ((sid_1 != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid_1];
sp_off = sn.offset;
if (!((sn.opacity > 0.0))) {
vec2 _e268 = lo;
hi = _e268;
} else {
if (!(rotated_quad)) {
local_60 = quad_finite;
} else {
local_60 = false;
}
bool _e273 = local_60;
if (_e273) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e283 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e283) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_61 = sp_off_finite;
} else {
local_61 = false;
}
bool _e295 = local_61;
if (_e295) {
if (!((sn.clip.z <= sn.clip.x))) {
local_62 = (sn.clip.w <= sn.clip.y);
} else {
local_62 = true;
}
bool _e310 = local_62;
if (_e310) {
vec2 _e311 = lo;
hi = _e311;
} else {
vec2 _e312 = lo;
vec2 _e315 = sp_off;
lo = max(_e312, ((sn.clip.xy - _e315) - vec2(1.0)));
vec2 _e321 = hi;
vec2 _e324 = sp_off;
hi = min(_e321, ((sn.clip.zw - _e324) + vec2(1.0)));
float _e331 = hi.x;
float _e333 = lo.x;
if (!((_e331 <= _e333))) {
float _e339 = hi.y;
float _e341 = lo.y;
local_63 = (_e339 <= _e341);
} else {
local_63 = true;
}
bool _e344 = local_63;
if (_e344) {
vec2 _e345 = lo;
hi = _e345;
}
}
}
}
}
}
vec2 _e346 = lo;
vec2 _e347 = hi;
vec2 p_16 = mix(_e346, _e347, greaterThan(corner, vec2(0.5)));
screen_2 = p_16;
if ((kind > 1.5)) {
local_64 = (kind < 2.5);
} else {
local_64 = false;
}
bool _e360 = local_64;
if (_e360) {
local_65 = (i_2.params.x != 0.0);
} else {
local_65 = false;
}
bool _e368 = local_65;
if (_e368) {
vec2 center = (i_2.rect.xy + (i_2.rect.zw * 0.5));
vec2 q_2 = (p_16 - center);
float c_12 = cos(i_2.params.x);
float s_2 = sin(i_2.params.x);
screen_2 = (center + vec2(((c_12 * q_2.x) - (s_2 * q_2.y)), ((s_2 * q_2.x) + (c_12 * q_2.y))));
}
if ((kind > 7.5)) {
local_66 = (kind < 8.5);
} else {
local_66 = false;
}
bool _e402 = local_66;
if (_e402) {
local_67 = (i_2.border.y != 0.0);
} else {
local_67 = false;
}
bool _e410 = local_67;
if (_e410) {
vec2 q_3 = (p_16 - i_2.border.zw);
float c_13 = cos(i_2.border.y);
float s_3 = sin(i_2.border.y);
screen_2 = (i_2.border.zw + vec2(((c_13 * q_3.x) - (s_3 * q_3.y)), ((s_3 * q_3.x) + (c_13 * q_3.y))));
}
if ((sid_1 != 0u)) {
vec2 _e436 = screen_2;
vec2 _e437 = sp_off;
screen_2 = (_e436 + _e437);
}
vec2 _e442 = _group_0_binding_0_vs.viewport;
vec4 _e444 = _group_0_binding_3_vs;
float _e448 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e448 > 0.0) ? _e444.zw : _e442);
vec2 _e452 = screen_2;
vec4 _e454 = _group_0_binding_3_vs;
vec2 local_106 = (_e452 - _e454.xy);
o.pos = vec4((((local_106.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_106.y / size_px.y) * 2.0)), 0.0, 1.0);
o.p = p_16;
o.rect = i_2.rect;
o.radii = i_2.radii;
o.fill = i_2.fill;
o.border = i_2.border;
o.params = vec4(i_2.params.x, kind, i_2.params.z, i_2.params.w);
o.uv = i_2.uv;
o.clip = i_2.clip;
o.fade = i_2.fade;
o.spatial_id = sid_1;
Out _e499 = o;
return _e499;
}
float gaussian(float x_1, float sigma) {
return (exp((-((x_1 * x_1)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_2) {
vec2 r_3 = vec2(0.0);
vec2 s_4 = sign(x_2);
vec2 a_8 = abs(x_2);
r_3 = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a_8 * a_8))) * a_8)) * a_8));
vec2 _e18 = r_3;
vec2 _e19 = r_3;
r_3 = (_e18 * _e19);
vec2 _e21 = r_3;
vec2 _e22 = r_3;
return (s_4 - (s_4 / (_e21 * _e22)));
}
float shadow_x(float x_3, float y, float sigma_1, vec4 radii_2, vec2 half_3) {
vec2 corner_1 = ((y > 0.0) ? radii_2.wz : radii_2.xy);
vec2 delta = min(((vec2(half_3.y) - corner_1) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_3.x) - corner_1) + sqrt(max(vec2(0.0), ((corner_1 * corner_1) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_3) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p_7, vec2 half_4, float sigma_2, vec4 radii_3) {
bool local_68 = false;
float y_1 = 0.0;
float v = 0.0;
int i_3 = 0;
float corner_2 = max(max(radii_3.x, radii_3.y), max(radii_3.z, radii_3.w));
if ((abs(p_7.x) <= (half_4.x - (6.0 * sigma_2)))) {
local_68 = (abs(p_7.y) <= ((half_4.y - corner_2) - (6.0 * sigma_2)));
} else {
local_68 = false;
}
bool _e29 = local_68;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_4 = (p_7.y - half_4.y);
float hi_4 = (p_7.y + half_4.y);
float start = clamp((-3.0 * sigma_2), lo_4, hi_4);
float end = clamp((3.0 * sigma_2), lo_4, hi_4);
float step_1 = ((end - start) / 4.0);
y_1 = (start + (step_1 * 0.5));
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
int _e70 = i_3;
i_3 = (_e70 + 1);
}
loop_init_3 = false;
int _e54 = i_3;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p_7.x, (p_7.y - _e60), sigma_2, radii_3, half_4);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_1));
float _e68 = y_1;
y_1 = (_e68 + step_1);
}
}
float _e73 = v;
return _e73;
}
float segment(vec2 p_8, vec2 a_2, vec2 b, float hw, bool round_) {
float d_3 = 0.0;
float w_2 = max(hw, 0.5);
float weight = min((hw * 2.0), 1.0);
vec2 ab = (b - a_2);
float len = length(ab);
vec2 ap = (p_8 - a_2);
if ((len < 0.0001)) {
if (!(round_)) {
return 0.0;
}
d_3 = (length(ap) - w_2);
} else {
vec2 dir = (ab / vec2(len));
float along = dot(ap, dir);
if (round_) {
d_3 = (length((ap - (dir * clamp(along, 0.0, len)))) - w_2);
} else {
float across_1 = abs(((dir.x * ap.y) - (dir.y * ap.x)));
vec2 q_4 = vec2((abs((along - (len * 0.5))) - (len * 0.5)), (across_1 - w_2));
d_3 = (min(max(q_4.x, q_4.y), 0.0) + length(max(q_4, vec2(0.0))));
}
}
float _e57 = d_3;
return (clamp((0.5 - _e57), 0.0, 1.0) * weight);
}
float edge_2(vec2 p_9, vec2 a_3, vec2 b_1, vec2 c_5) {
vec2 e_1 = (b_1 - a_3);
float l = max(length(e_1), 1e-6);
vec2 n_1 = (vec2(-(e_1.y), e_1.x) / vec2(l));
float s_5 = ((dot((c_5 - a_3), n_1) >= 0.0) ? 1.0 : -1.0);
return (dot((p_9 - a_3), n_1) * s_5);
}
bool owns(vec2 p_10, vec2 a_4, vec2 b_2, vec2 c_6) {
bool local_69 = false;
bool local_70 = false;
if (!((a_4.x > b_2.x))) {
if ((a_4.x == b_2.x)) {
local_70 = (a_4.y > b_2.y);
} else {
local_70 = false;
}
bool _e19 = local_70;
local_69 = _e19;
} else {
local_69 = true;
}
bool swap = local_69;
vec2 lo_5 = (swap ? b_2 : a_4);
vec2 hi_5 = (swap ? a_4 : b_2);
vec2 e_2 = (hi_5 - lo_5);
float side = ((e_2.x * (c_6.y - lo_5.y)) - (e_2.y * (c_6.x - lo_5.x)));
float v_4 = ((e_2.x * (p_10.y - lo_5.y)) - (e_2.y * (p_10.x - lo_5.x)));
if ((side > 0.0)) {
return (v_4 >= 0.0);
}
return (v_4 < 0.0);
}
float soft(vec2 p_11, vec2 a_5, vec2 b_3, vec2 c_7) {
bool local_71 = false;
float _e4 = edge_2(p_11, a_5, b_3, c_7);
vec2 e_3 = (b_3 - a_5);
float t_6 = (dot((p_11 - a_5), e_3) / max(dot(e_3, e_3), 1e-6));
if (!((t_6 < 0.0))) {
local_71 = (t_6 > 1.0);
} else {
local_71 = true;
}
bool _e20 = local_71;
if (_e20) {
return ((_e4 >= 0.0) ? 1.0 : 0.0);
}
return clamp((_e4 + 0.5), 0.0, 1.0);
}
float triangle(vec2 p_12, vec2 a_6, vec2 b_4, vec2 c_8, uint aa) {
float cov_1 = 1.0;
if (((aa & 1u) == 1u)) {
float _e11 = cov_1;
float _e12 = soft(p_12, a_6, b_4, c_8);
cov_1 = (_e11 * _e12);
} else {
bool _e14 = owns(p_12, a_6, b_4, c_8);
if (!(_e14)) {
return 0.0;
}
}
if (((aa & 2u) == 2u)) {
float _e21 = cov_1;
float _e22 = soft(p_12, b_4, c_8, a_6);
cov_1 = (_e21 * _e22);
} else {
bool _e24 = owns(p_12, b_4, c_8, a_6);
if (!(_e24)) {
return 0.0;
}
}
if (((aa & 4u) == 4u)) {
float _e31 = cov_1;
float _e32 = soft(p_12, c_8, a_6, b_4);
cov_1 = (_e31 * _e32);
} else {
bool _e34 = owns(p_12, c_8, a_6, b_4);
if (!(_e34)) {
return 0.0;
}
}
float _e37 = cov_1;
return _e37;
}
vec2 ring_arc(vec2 p_13, vec2 size, vec4 radii_4, float bw) {
float s = 0.0;
bool local_75 = false;
bool local_76 = false;
bool local_77 = false;
bool local_78 = false;
float h_2 = (bw * 0.5);
vec2 half_7 = (size * 0.5);
vec4 rc = max((min(abs(radii_4), vec4(min(half_7.x, half_7.y))) - vec4(h_2)), vec4(0.0));
vec4 e_4 = (rc + vec4(h_2));
vec4 arc = (rc * 1.5707964);
float s_tr = max((((size.x - bw) - rc.x) - rc.y), 0.0);
float s_right = (s_tr + arc.y);
float s_br = (s_right + max((((size.y - bw) - rc.y) - rc.z), 0.0));
float s_bottom = (s_br + arc.z);
float s_bl = (s_bottom + max((((size.x - bw) - rc.z) - rc.w), 0.0));
float s_left = (s_bl + arc.w);
float s_tl = (s_left + max((((size.y - bw) - rc.w) - rc.x), 0.0));
float top = (p_13.x - e_4.x);
float right = ((s_right + p_13.y) - e_4.y);
float bottom = (((s_bottom + size.x) - e_4.z) - p_13.x);
float left = (((s_left + size.y) - e_4.w) - p_13.y);
if ((p_13.x > half_7.x)) {
if ((p_13.y > half_7.y)) {
vec2 v_5 = (p_13 - (size - vec2(e_4.z)));
if ((v_5.x > 0.0)) {
local_75 = (v_5.y > 0.0);
} else {
local_75 = false;
}
bool _e103 = local_75;
if (_e103) {
s = (s_br + (atan(v_5.y, v_5.x) * rc.z));
} else {
s = (((size.x - p_13.x) < (size.y - p_13.y)) ? right : bottom);
}
} else {
vec2 v_6 = (p_13 - vec2((size.x - e_4.y), e_4.y));
if ((v_6.x > 0.0)) {
local_76 = (v_6.y < 0.0);
} else {
local_76 = false;
}
bool _e133 = local_76;
if (_e133) {
s = (s_tr + (atan(v_6.x, -(v_6.y)) * rc.y));
} else {
s = (((size.x - p_13.x) < p_13.y) ? right : top);
}
}
} else {
if ((p_13.y > half_7.y)) {
vec2 v_7 = (p_13 - vec2(e_4.w, (size.y - e_4.w)));
if ((v_7.x < 0.0)) {
local_77 = (v_7.y > 0.0);
} else {
local_77 = false;
}
bool _e165 = local_77;
if (_e165) {
s = (s_bl + (atan(-(v_7.x), v_7.y) * rc.w));
} else {
s = ((p_13.x < (size.y - p_13.y)) ? left : bottom);
}
} else {
vec2 v_8 = (p_13 - vec2(e_4.x));
if ((v_8.x < 0.0)) {
local_78 = (v_8.y < 0.0);
} else {
local_78 = false;
}
bool _e191 = local_78;
if (_e191) {
s = (s_tl + (atan(-(v_8.y), -(v_8.x)) * rc.x));
} else {
s = ((p_13.x < p_13.y) ? left : top);
}
}
}
float _e204 = s;
return vec2(_e204, (s_tl + arc.x));
}
float dash_cov(float s_1, float total, vec3 d_4) {
float nominal = (d_4.x + d_4.y);
float k_5 = (max(total, 0.001) / (max(floor(((total / nominal) + 0.5)), 1.0) * nominal));
float period = (nominal * k_5);
float dash = (d_4.x * k_5);
float a_9 = ((s_1 + (d_4.z * k_5)) - (dash * 0.5));
float m_2 = (a_9 - (period * floor(((a_9 / period) + 0.5))));
return clamp((((dash * 0.5) - abs(m_2)) + 0.5), 0.0, 1.0);
}
float deco_line_cov(vec2 local_79, vec2 size_1, float thickness, vec4 uv) {
bool local_80 = false;
bool local_81 = false;
float u = 0.0;
float y_2 = 0.0;
float t_2 = 0.0;
float best = 0.0;
if (!((thickness <= 0.0))) {
local_80 = (size_1.x <= 0.0);
} else {
local_80 = true;
}
bool _e13 = local_80;
if (!(_e13)) {
local_81 = (size_1.y <= 0.0);
} else {
local_81 = true;
}
bool _e21 = local_81;
if (_e21) {
return 0.0;
}
float hx_5 = clamp((min(size_1.x, (local_79.x + 0.5)) - max(0.0, (local_79.x - 0.5))), 0.0, 1.0);
if ((hx_5 <= 0.0)) {
return 0.0;
}
float period_1 = max(uv.x, 1.0);
float y_mid = (local_79.y - (size_1.y * 0.5));
float hw_4 = (thickness * 0.5);
float r_8 = max(hw_4, 0.5);
float weight_1 = min(thickness, 1.0);
if ((uv.w < 1.5)) {
float u_2 = (local_79.x + uv.z);
float dx = (u_2 - ((floor((u_2 / period_1)) + 0.5) * period_1));
float d_6 = (length(vec2(dx, y_mid)) - r_8);
return ((clamp((0.5 - d_6), 0.0, 1.0) * weight_1) * hx_5);
}
if ((uv.w < 2.5)) {
float dash_1 = clamp(uv.y, 0.0, period_1);
float hy = clamp((min(hw_4, (y_mid + 0.5)) - max(-(hw_4), (y_mid - 0.5))), 0.0, 1.0);
if ((dash_1 >= period_1)) {
return (hx_5 * hy);
}
float a_10 = ((local_79.x + uv.z) - (dash_1 * 0.5));
float m_3 = (a_10 - (period_1 * floor(((a_10 / period_1) + 0.5))));
float dh = (dash_1 * 0.5);
float cx = clamp((min(dh, (m_3 + 0.5)) - max(-(dh), (m_3 - 0.5))), 0.0, 1.0);
return ((cx * hx_5) * hy);
}
float amp = max(uv.y, 0.0);
float half_p = (period_1 * 0.5);
float quarter_p = (period_1 * 0.25);
float k_6 = (6.2831855 / period_1);
float x_6 = (local_79.x + uv.z);
u = (x_6 - (period_1 * floor((x_6 / period_1))));
y_2 = y_mid;
float _e140 = u;
if ((_e140 >= half_p)) {
float _e142 = u;
u = (_e142 - half_p);
float _e144 = y_2;
y_2 = -(_e144);
}
float _e146 = u;
if ((_e146 > quarter_p)) {
float _e148 = u;
u = (half_p - _e148);
}
float hm = (quarter_p * 0.5);
float _e154 = u;
float _e155 = u;
float _e157 = y_2;
float _e158 = y_2;
best = ((_e154 * _e155) + (_e157 * _e158));
float _e164 = y_2;
float dy1_ = ((amp * 0.70710677) - _e164);
float _e166 = u;
float _e168 = u;
float d1_ = (((hm - _e166) * (hm - _e168)) + (dy1_ * dy1_));
float _e173 = best;
if ((d1_ < _e173)) {
best = d1_;
t_2 = hm;
}
float _e175 = y_2;
float dy2_ = (amp - _e175);
float _e177 = u;
float _e179 = u;
float d2_ = (((quarter_p - _e177) * (quarter_p - _e179)) + (dy2_ * dy2_));
float _e184 = best;
if ((d2_ < _e184)) {
best = d2_;
t_2 = quarter_p;
}
float _e189 = y_2;
float dy3_ = ((-(amp) * 0.70710677) - _e189);
float _e192 = u;
float _e195 = u;
float d3_ = (((-(hm) - _e192) * (-(hm) - _e195)) + (dy3_ * dy3_));
float _e200 = best;
if ((d3_ < _e200)) {
t_2 = -(hm);
}
float _e203 = t_2;
float s0_ = sin((k_6 * _e203));
float _e206 = t_2;
float c0_ = cos((k_6 * _e206));
float _e210 = y_2;
float f0_ = ((amp * s0_) - _e210);
float fp0_ = ((amp * k_6) * c0_);
float _e214 = t_2;
float _e215 = t_2;
float _e216 = u;
t_2 = clamp((_e214 - (((_e215 - _e216) + (f0_ * fp0_)) / (1.0 + (fp0_ * fp0_)))), -(quarter_p), quarter_p);
float _e227 = t_2;
float s1_ = sin((k_6 * _e227));
float _e230 = t_2;
float c1_ = cos((k_6 * _e230));
float _e234 = y_2;
float f1_ = ((amp * s1_) - _e234);
float fp1_ = ((amp * k_6) * c1_);
float _e238 = t_2;
float _e239 = t_2;
float _e240 = u;
t_2 = clamp((_e238 - (((_e239 - _e240) + (f1_ * fp1_)) / (1.0 + (fp1_ * fp1_)))), -(quarter_p), quarter_p);
float _e251 = t_2;
float _e252 = u;
float _e254 = t_2;
float _e258 = y_2;
float dist = length(vec2((_e251 - _e252), ((amp * sin((k_6 * _e254))) - _e258)));
return ((clamp((0.5 - (dist - r_8)), 0.0, 1.0) * weight_1) * hx_5);
}
vec4 border_over(vec4 fill, vec4 edge_3, float d_5, float inner_d_1, float soft_1, float bw_1, float opacity, bool shrink) {
bool local_82 = false;
float cov_2 = clamp((0.5 - (d_5 / (soft_1 * 2.0))), 0.0, 1.0);
float ring = max((cov_2 - clamp((0.5 - (inner_d_1 / (soft_1 * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_3.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_82 = (hide > 0.999);
} else {
local_82 = false;
}
bool _e42 = local_82;
float under = clamp((0.5 - ((d_5 + (_e42 ? (bw_1 * 0.5) : 0.0)) / (soft_1 * 2.0))), 0.0, 1.0);
return ((edge_3 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
float box_cov(vec2 p_14, vec2 half_5, vec4 radii_5) {
float r_4 = 0.0;
r_4 = radii_5.x;
if ((p_14.x > 0.0)) {
r_4 = ((p_14.y > 0.0) ? radii_5.z : radii_5.y);
} else {
r_4 = ((p_14.y > 0.0) ? radii_5.w : radii_5.x);
}
float _e20 = r_4;
if ((_e20 == 0.0)) {
vec2 e_5 = clamp((min(half_5, (p_14 + vec2(0.5))) - max(-(half_5), (p_14 - vec2(0.5)))), vec2(0.0), vec2(1.0));
return (e_5.x * e_5.y);
}
float _e41 = sd_rounded(p_14, half_5, radii_5);
return clamp((0.5 - _e41), 0.0, 1.0);
}
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_84 = false;
bool local_85 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_vs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_4 = true;
while(true) {
if (!loop_init_4) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_4 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn_1 = _group_0_binding_7_vs.nodes[_e26];
if (!(((sn_1.sp_meta & 3u) != 0u))) {
local_84 = ((((sn_1.fade.x | sn_1.fade.y) | sn_1.fade.z) | sn_1.fade.w) != 0u);
} else {
local_84 = true;
}
bool _e51 = local_84;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_vs.flags;
float _e59 = clip_alpha_stops(screen_win, sn_1.clip, sn_1.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn_1.clip.z > sn_1.clip.x)) {
local_85 = (sn_1.clip.w > sn_1.clip.y);
} else {
local_85 = false;
}
bool _e74 = local_85;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn_1.clip.xy), (sn_1.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn_1.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float fragment_kind(Out i_4) {
if (false) {
return PINNED_KIND;
}
return i_4.params.y;
}
vec2 outline_move(uint code) {
return vec2((float((code & 3u)) - 1.0), float(((code >> 2u) & 3u)));
}
float outline_hint(float y_3, vec4 a_7, vec4 b_5, vec4 c_9) {
if ((y_3 < a_7.y)) {
return y_3;
}
if ((y_3 <= a_7.z)) {
return (((y_3 - a_7.y) * c_9.x) + a_7.y);
}
if ((y_3 <= b_5.x)) {
return (((y_3 - a_7.z) * c_9.y) + a_7.w);
}
if ((y_3 <= b_5.z)) {
return (y_3 + (b_5.y - b_5.x));
}
return (((y_3 - b_5.z) * c_9.z) + b_5.w);
}
float outline_root(float p0_, float p1_, float p2_, float c_10) {
bool local_86 = false;
float a2_2 = ((p0_ - (2.0 * p1_)) + p2_);
float a1_2 = (2.0 * (p1_ - p0_));
float a0_ = (p0_ - c_10);
if ((abs(a2_2) < 1e-6)) {
return clamp((-(a0_) / ((abs(a1_2) < 1e-6) ? 1e-6 : a1_2)), 0.0, 1.0);
}
float sq = sqrt(max(((a1_2 * a1_2) - ((4.0 * a2_2) * a0_)), 0.0));
float t0_ = ((-(a1_2) - sq) / (2.0 * a2_2));
float t1_ = ((-(a1_2) + sq) / (2.0 * a2_2));
if ((t0_ >= -0.0001)) {
local_86 = (t0_ <= 1.0001);
} else {
local_86 = false;
}
bool _e50 = local_86;
return clamp((_e50 ? t0_ : t1_), 0.0, 1.0);
}
vec2 outline_roots2_(float a2_, float a1_, float q1_, float q3_, vec2 v_1, bool rising) {
vec2 A2_ = vec2(a2_);
vec2 A1_ = vec2(a1_);
float sg = (rising ? 1.0 : -1.0);
vec2 C = (vec2(q1_) - v_1);
bvec2 sat0_ = greaterThanEqual((C * sg), vec2(0.0));
bvec2 sat1_ = lessThanEqual(((vec2(q3_) - v_1) * sg), vec2(0.0));
vec2 disc = max(((A1_ * A1_) - ((4.0 * A2_) * C)), vec2(0.0));
vec2 sq_1 = sqrt(disc);
vec2 qq = (-0.5 * (A1_ + ((a1_ >= 0.0) ? sq_1 : -(sq_1))));
bool use_r1_ = ((a1_ < 0.0) == rising);
bvec2 use_direct = lessThanEqual((A1_ * A1_), abs((A2_ * C)));
vec2 num = mix((use_r1_ ? qq : C), (-(A1_) + (rising ? sq_1 : -(sq_1))), use_direct);
vec2 den = mix((use_r1_ ? A2_ : qq), (2.0 * A2_), use_direct);
bvec2 valid = notEqual(den, vec2(0.0));
vec2 t_raw = clamp(mix(vec2(0.0), (num / mix(vec2(1.0), den, valid)), valid), vec2(0.0), vec2(1.0));
return mix(mix(t_raw, vec2(1.0), sat1_), vec2(0.0), sat0_);
}
float outline_inside(vec2 a2_1, vec2 a1_1, float x0_, float ta, float tb, float hx) {
if ((tb <= ta)) {
return 0.0;
}
float tm = (0.5 * (ta + tb));
float d_7 = (0.5 * (tb - ta));
float x_mid = (((((a2_1.x * tm) + a1_1.x) * tm) + x0_) + hx);
vec2 dmid = (((2.0 * a2_1) * tm) + a1_1);
return ((((2.0 * d_7) * x_mid) * dmid.y) + (((((2.0 * d_7) * d_7) * d_7) / 3.0) * ((a2_1.x * dmid.y) + ((2.0 * a2_1.y) * dmid.x))));
}
float outline_integrate_x(float q1x, float q2x, float q3x, float a2y, float a1y, vec2 ty, float hx_1) {
vec2 a2_3 = vec2(((q1x - (2.0 * q2x)) + q3x), a2y);
vec2 a1_3 = vec2((2.0 * (q2x - q1x)), a1y);
bool x_rising = (q3x >= q1x);
vec2 _e21 = outline_roots2_(a2_3.x, a1_3.x, q1x, q3x, vec2(-(hx_1), hx_1), x_rising);
vec2 tc = clamp(_e21, ty.xx, ty.yy);
float t1_1 = (x_rising ? tc.x : tc.y);
float t2_ = max((x_rising ? tc.y : tc.x), t1_1);
float _e32 = outline_inside(a2_3, a1_3, q1x, t1_1, t2_, hx_1);
vec2 rab = (x_rising ? vec2(t2_, ty.y) : vec2(ty.x, t1_1));
float d_8 = max((rab.y - rab.x), 0.0);
float tm_1 = (0.5 * (rab.x + rab.y));
return (_e32 + ((d_8 * (((2.0 * a2_3.y) * tm_1) + a1_3.y)) * (2.0 * hx_1)));
}
float outline_integrate(vec2 q1_1, vec2 q2_, vec2 q3_1, float lo_2, float hi_2, float hx_2) {
float acc_1 = 0.0;
vec2 a2_4 = ((q1_1 - (2.0 * q2_)) + q3_1);
vec2 a1_4 = (2.0 * (q2_ - q1_1));
bool y_rising = (q3_1.y >= q1_1.y);
bool x_rising_1 = (q3_1.x >= q1_1.x);
vec4 A2_1 = a2_4.yyxx;
vec4 A1_1 = a1_4.yyxx;
vec4 V = vec4((y_rising ? vec2(lo_2, hi_2) : vec2(hi_2, lo_2)), -(hx_2), hx_2);
bvec4 R = bvec2(y_rising, x_rising_1).xxyy;
vec4 SG = mix(vec4(-1.0), vec4(1.0), R);
vec4 C_1 = (q1_1.yyxx - V);
bvec4 sat0_1 = greaterThanEqual((C_1 * SG), vec4(0.0));
bvec4 sat1_1 = lessThanEqual(((q3_1.yyxx - V) * SG), vec4(0.0));
vec4 disc_1 = max(((A1_1 * A1_1) - ((4.0 * A2_1) * C_1)), vec4(0.0));
vec4 sq_2 = sqrt(disc_1);
vec4 qq_1 = (-0.5 * (A1_1 + mix(-(sq_2), sq_2, greaterThanEqual(A1_1, vec4(0.0)))));
bvec4 use_r1_1 = equal(lessThan(A1_1, vec4(0.0)), R);
bvec4 use_direct_1 = lessThanEqual((A1_1 * A1_1), abs((A2_1 * C_1)));
vec4 num_1 = mix(mix(C_1, qq_1, use_r1_1), (-(A1_1) + mix(-(sq_2), sq_2, R)), use_direct_1);
vec4 den_1 = mix(mix(qq_1, A2_1, use_r1_1), (2.0 * A2_1), use_direct_1);
bvec4 valid_1 = notEqual(den_1, vec4(0.0));
vec4 t_raw_1 = clamp(mix(vec4(0.0), (num_1 / mix(vec4(1.0), den_1, valid_1)), valid_1), vec4(0.0), vec4(1.0));
vec4 T = mix(mix(t_raw_1, vec4(1.0), sat1_1), vec4(0.0), sat0_1);
if ((T.y <= T.x)) {
return 0.0;
}
vec2 tc_1 = clamp(T.zw, T.xx, T.yy);
float t1_2 = (x_rising_1 ? tc_1.x : tc_1.y);
float t2_1 = max((x_rising_1 ? tc_1.y : tc_1.x), t1_2);
float _e117 = outline_inside(a2_4, a1_4, q1_1.x, t1_2, t2_1, hx_2);
acc_1 = _e117;
vec2 rab_1 = (x_rising_1 ? vec2(t2_1, T.y) : vec2(T.x, t1_2));
float d_9 = max((rab_1.y - rab_1.x), 0.0);
float tm_2 = (0.5 * (rab_1.x + rab_1.y));
float _e134 = acc_1;
acc_1 = (_e134 + ((d_9 * (((2.0 * a2_4.y) * tm_2) + a1_4.y)) * (2.0 * hx_2)));
float _e146 = acc_1;
return _e146;
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out _e1 = base_vs(i);
gl_Position = _e1.pos;
_vs2fs_location0 = _e1.p;
_vs2fs_location1 = _e1.rect;
_vs2fs_location2 = _e1.radii;
_vs2fs_location3 = _e1.fill;
_vs2fs_location4 = _e1.border;
_vs2fs_location5 = _e1.params;
_vs2fs_location6 = _e1.uv;
_vs2fs_location7 = _e1.clip;
_vs2fs_location8 = _e1.fade;
_vs2fs_location9 = _e1.spatial_id;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct VsOut {
vec4 pos;
ivec2 offset;
};
uniform highp sampler2D _group_0_binding_0_fs;
flat in ivec2 _vs2fs_location0;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
VsOut in_ = VsOut(gl_FragCoord, _vs2fs_location0);
vec4 _e8 = texelFetch(_group_0_binding_0_fs, (ivec2(in_.pos.xy) + in_.offset), 0);
_fs2p_location0 = _e8;
return;
}
#version 300 es
precision highp float;
precision highp int;
uniform uint naga_vs_first_instance;
struct VsOut {
vec4 pos;
ivec2 offset;
};
flat out ivec2 _vs2fs_location0;
void main() {
uint index = uint(gl_VertexID);
uint packed_ = (uint(gl_InstanceID) + naga_vs_first_instance);
vec2 points[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
int dx = (int((packed_ & 65535u)) - 32768);
int dy = (int(((packed_ >> 16u) & 65535u)) - 32768);
VsOut _tmp_return = VsOut(vec4(points[index], 0.0, 1.0), ivec2(dx, dy));
gl_Position = _tmp_return.pos;
_vs2fs_location0 = _tmp_return.offset;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
_fs2p_location0 = vec4(0.0, 0.0, 0.0, 0.0);
return;
}
#version 300 es
precision highp float;
precision highp int;
void main() {
uint index = uint(gl_VertexID);
vec2 points[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
gl_Position = vec4(points[index], 0.0, 1.0);
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Vertex {
vec4 at;
vec2 centre;
float radius;
};
flat in vec2 _vs2fs_location0;
flat in float _vs2fs_location1;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
Vertex frag = Vertex(gl_FragCoord, _vs2fs_location0, _vs2fs_location1);
float distance_ = length((frag.at.xy - frag.centre));
float outside = smoothstep((frag.radius - 0.5), (frag.radius + 0.5), distance_);
if ((outside <= 0.0)) {
discard;
}
_fs2p_location0 = vec4(0.0, 0.0, 0.0, outside);
return;
}
#version 300 es
precision highp float;
precision highp int;
struct Vertex {
vec4 at;
vec2 centre;
float radius;
};
layout(location = 0) in vec2 _p2vs_location0;
layout(location = 1) in vec2 _p2vs_location1;
layout(location = 2) in float _p2vs_location2;
flat out vec2 _vs2fs_location0;
flat out float _vs2fs_location1;
void main() {
vec2 at = _p2vs_location0;
vec2 centre = _p2vs_location1;
float radius = _p2vs_location2;
Vertex _tmp_return = Vertex(vec4(at, 0.0, 1.0), centre, radius);
gl_Position = _tmp_return.at;
_vs2fs_location0 = _tmp_return.centre;
_vs2fs_location1 = _tmp_return.radius;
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
vec4 params;
vec4 uv;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 center_half;
vec4 radii;
vec4 fill;
vec4 clip;
float sigma;
};
const float SHADOW_INSIDE = 0.99863124;
layout(std140) uniform type_2_block_0Fragment { vec4 _group_0_binding_3_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in float _vs2fs_location4;
layout(location = 0) out vec4 _fs2p_location0;
float gaussian(float x, float sigma) {
return (exp((-((x * x)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_1) {
vec2 r = vec2(0.0);
vec2 s = sign(x_1);
vec2 a = abs(x_1);
r = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a * a))) * a)) * a));
vec2 _e18 = r;
vec2 _e19 = r;
r = (_e18 * _e19);
vec2 _e21 = r;
vec2 _e22 = r;
return (s - (s / (_e21 * _e22)));
}
float shadow_x(float x_2, float y, float sigma_1, vec4 radii, vec2 half_) {
vec2 corner = ((y > 0.0) ? radii.wz : radii.xy);
vec2 delta = min(((vec2(half_.y) - corner) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_.x) - corner) + sqrt(max(vec2(0.0), ((corner * corner) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_2) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p, vec2 half_1, float sigma_2, vec4 radii_1) {
bool local_4 = false;
float y_1 = 0.0;
float v = 0.0;
int i_2 = 0;
float corner_1 = max(max(radii_1.x, radii_1.y), max(radii_1.z, radii_1.w));
if ((abs(p.x) <= (half_1.x - (6.0 * sigma_2)))) {
local_4 = (abs(p.y) <= ((half_1.y - corner_1) - (6.0 * sigma_2)));
} else {
local_4 = false;
}
bool _e29 = local_4;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_1 = (p.y - half_1.y);
float hi_1 = (p.y + half_1.y);
float start = clamp((-3.0 * sigma_2), lo_1, hi_1);
float end = clamp((3.0 * sigma_2), lo_1, hi_1);
float step_ = ((end - start) / 4.0);
y_1 = (start + (step_ * 0.5));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e70 = i_2;
i_2 = (_e70 + 1);
}
loop_init = false;
int _e54 = i_2;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p.x, (p.y - _e60), sigma_2, radii_1, half_1);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_));
float _e68 = y_1;
y_1 = (_e68 + step_);
}
}
float _e73 = v;
return _e73;
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4);
bool local_3 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen = (i_1.pos.xy + _e4.xy);
if ((i_1.clip.z > i_1.clip.x)) {
local_3 = (i_1.clip.w > i_1.clip.y);
} else {
local_3 = false;
}
bool _e20 = local_3;
if (!(_e20)) {
_fs2p_location0 = vec4(0.0);
return;
}
vec4 hard = vec4((screen - i_1.clip.xy), (i_1.clip.zw - screen));
float clip_a = (((clamp((hard.x + 0.5), 0.0, 1.0) * clamp((hard.y + 0.5), 0.0, 1.0)) * clamp((hard.z + 0.5), 0.0, 1.0)) * clamp((hard.w + 0.5), 0.0, 1.0));
if ((clip_a <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
float _e70 = shadow((screen - i_1.center_half.xy), i_1.center_half.zw, i_1.sigma, i_1.radii);
_fs2p_location0 = ((i_1.fill * _e70) * clip_a);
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
vec4 params;
vec4 uv;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 center_half;
vec4 radii;
vec4 fill;
vec4 clip;
float sigma;
};
const float SHADOW_INSIDE = 0.99863124;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_2_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out float _vs2fs_location4;
float gaussian(float x, float sigma) {
return (exp((-((x * x)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_1) {
vec2 r = vec2(0.0);
vec2 s = sign(x_1);
vec2 a = abs(x_1);
r = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a * a))) * a)) * a));
vec2 _e18 = r;
vec2 _e19 = r;
r = (_e18 * _e19);
vec2 _e21 = r;
vec2 _e22 = r;
return (s - (s / (_e21 * _e22)));
}
float shadow_x(float x_2, float y, float sigma_1, vec4 radii, vec2 half_) {
vec2 corner = ((y > 0.0) ? radii.wz : radii.xy);
vec2 delta = min(((vec2(half_.y) - corner) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_.x) - corner) + sqrt(max(vec2(0.0), ((corner * corner) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_2) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p, vec2 half_1, float sigma_2, vec4 radii_1) {
bool local_4 = false;
float y_1 = 0.0;
float v = 0.0;
int i_2 = 0;
float corner_1 = max(max(radii_1.x, radii_1.y), max(radii_1.z, radii_1.w));
if ((abs(p.x) <= (half_1.x - (6.0 * sigma_2)))) {
local_4 = (abs(p.y) <= ((half_1.y - corner_1) - (6.0 * sigma_2)));
} else {
local_4 = false;
}
bool _e29 = local_4;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_1 = (p.y - half_1.y);
float hi_1 = (p.y + half_1.y);
float start = clamp((-3.0 * sigma_2), lo_1, hi_1);
float end = clamp((3.0 * sigma_2), lo_1, hi_1);
float step_ = ((end - start) / 4.0);
y_1 = (start + (step_ * 0.5));
bool loop_init = true;
while(true) {
if (!loop_init) {
int _e70 = i_2;
i_2 = (_e70 + 1);
}
loop_init = false;
int _e54 = i_2;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p.x, (p.y - _e60), sigma_2, radii_1, half_1);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_));
float _e68 = y_1;
y_1 = (_e68 + step_);
}
}
float _e73 = v;
return _e73;
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location4, _p2vs_location5, _p2vs_location6);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), 0.0);
vec2 corner_2 = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
float grow = ((i.params.z * 3.0) + 1.0);
lo = (i.rect.xy - vec2(grow));
vec2 _e21 = lo;
hi = (_e21 + (i.rect.zw + vec2((2.0 * grow))));
if ((i.uv.z < 0.0)) {
vec2 _e34 = lo;
lo = max(_e34, (i.rect.xy + i.uv.xy));
vec2 _e41 = hi;
vec2 _e52 = lo;
hi = max(min(_e41, (i.rect.xy + vec2(-(i.uv.z), i.uv.w))), _e52);
}
bool clip_finite = all(lessThan((floatBitsToUint(i.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e63 = lo;
vec2 _e64 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e63, _e64)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e77 = local;
if (_e77) {
if (!((i.clip.z <= i.clip.x))) {
local_1 = (i.clip.w <= i.clip.y);
} else {
local_1 = true;
}
bool _e92 = local_1;
if (_e92) {
vec2 _e93 = lo;
hi = _e93;
} else {
vec2 _e94 = lo;
lo = max(_e94, (i.clip.xy - vec2(1.0)));
vec2 _e101 = hi;
hi = min(_e101, (i.clip.zw + vec2(1.0)));
float _e109 = hi.x;
float _e111 = lo.x;
if (!((_e109 <= _e111))) {
float _e117 = hi.y;
float _e119 = lo.y;
local_2 = (_e117 <= _e119);
} else {
local_2 = true;
}
bool _e122 = local_2;
if (_e122) {
vec2 _e123 = lo;
hi = _e123;
}
}
}
vec2 _e124 = lo;
vec2 _e125 = hi;
vec2 screen = mix(_e124, _e125, greaterThan(corner_2, vec2(0.5)));
vec2 _e132 = _group_0_binding_0_vs.viewport;
vec4 _e134 = _group_0_binding_3_vs;
float _e138 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e138 > 0.0) ? _e134.zw : _e132);
vec4 _e143 = _group_0_binding_3_vs;
vec2 local_5 = (screen - _e143.xy);
vec2 half_2 = (i.rect.zw * 0.5);
o.pos = vec4((((local_5.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_5.y / size_px.y) * 2.0)), 0.0, 1.0);
o.center_half = vec4((i.rect.xy + half_2), half_2);
o.radii = min(abs(((i.uv.z > 0.0) ? i.radii.xxxx : i.radii)), vec4(min(half_2.x, half_2.y)));
o.fill = i.fill;
o.clip = i.clip;
o.sigma = max(i.params.z, 0.01);
Out _e198 = o;
gl_Position = _e198.pos;
_vs2fs_location0 = _e198.center_half;
_vs2fs_location1 = _e198.radii;
_vs2fs_location2 = _e198.fill;
_vs2fs_location3 = _e198.clip;
_vs2fs_location4 = _e198.sigma;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
uniform highp sampler2D _group_0_binding_0_fs;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
vec4 point = gl_FragCoord;
vec4 color = texelFetch(_group_0_binding_0_fs, ivec2(point.xy), 0);
if ((color.w > 0.0)) {
_fs2p_location0 = vec4((color.xyz / vec3(color.w)), color.w);
return;
}
_fs2p_location0 = vec4(0.0);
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
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_1_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform SpatialTable_block_2Fragment { SpatialTable _group_0_binding_7_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in float _vs2fs_location3;
flat in uvec4 _vs2fs_location4;
flat in uint _vs2fs_location5;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_7 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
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
bool local_8 = false;
if (!((slant == 0.0))) {
local_8 = (half_2.y <= 0.0);
} else {
local_8 = true;
}
bool _e13 = local_8;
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
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_10 = false;
bool local_11 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_fs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_3 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn = _group_0_binding_7_fs.nodes[_e26];
if (!(((sn.sp_meta & 3u) != 0u))) {
local_10 = ((((sn.fade.x | sn.fade.y) | sn.fade.z) | sn.fade.w) != 0u);
} else {
local_10 = true;
}
bool _e51 = local_10;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_win, sn.clip, sn.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn.clip.z > sn.clip.x)) {
local_11 = (sn.clip.w > sn.clip.y);
} else {
local_11 = false;
}
bool _e74 = local_11;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn.clip.xy), (sn.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float compact_clip_alpha(vec2 screen_3, vec4 clip, uvec4 fade_2) {
bool local_12 = false;
if (((((fade_2.x | fade_2.y) | fade_2.z) | fade_2.w) == 0u)) {
if ((clip.z > clip.x)) {
local_12 = (clip.w > clip.y);
} else {
local_12 = false;
}
bool _e21 = local_12;
if (_e21) {
vec4 hard_2 = vec4((screen_3 - clip.xy), (clip.zw - screen_3));
return (((clamp((hard_2.x + 0.5), 0.0, 1.0) * clamp((hard_2.y + 0.5), 0.0, 1.0)) * clamp((hard_2.z + 0.5), 0.0, 1.0)) * clamp((hard_2.w + 0.5), 0.0, 1.0));
}
return 0.0;
}
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_3, clip, fade_2, _e57.zw);
return _e59;
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5);
vec2 screen_1 = vec2(0.0);
float spatial_a = 1.0;
float cov_g = 0.0;
bool local_6 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen_win_1 = (i_1.pos.xy + _e4.xy);
screen_1 = screen_win_1;
if ((i_1.spatial_id != 0u)) {
vec3 _e14 = eval_spatial(i_1.spatial_id, screen_win_1);
spatial_a = _e14.z;
float _e16 = spatial_a;
if (!((_e16 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen_1 = (screen_win_1 - _e14.xy);
}
vec2 _e26 = screen_1;
ivec2 texel = ivec2((i_1.rect_uv.zw + floor((_e26 - i_1.rect_uv.xy))));
vec4 _e35 = texelFetch(_group_0_binding_1_fs, texel, 0);
float cov = _e35.x;
cov_g = cov;
if ((i_1.gamma != 1.0)) {
cov_g = pow(cov, i_1.gamma);
}
float _e44 = cov_g;
vec4 col = (i_1.fill * _e44);
vec2 _e46 = screen_1;
float _e49 = compact_clip_alpha(_e46, i_1.clip, i_1.fade);
float _e51 = spatial_a;
vec4 source = ((col * _e49) * _e51);
float _e56 = _group_0_binding_0_fs.flags.y;
if ((_e56 > 0.5)) {
float _e63 = _group_0_binding_3_fs.z;
local_6 = (_e63 == 0.0);
} else {
local_6 = false;
}
bool _e67 = local_6;
if (_e67) {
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
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_1_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
layout(std140) uniform SpatialTable_block_2Fragment { SpatialTable _group_0_binding_7_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in float _vs2fs_location3;
flat in uvec4 _vs2fs_location4;
flat in uint _vs2fs_location5;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_7 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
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
bool local_8 = false;
if (!((slant == 0.0))) {
local_8 = (half_2.y <= 0.0);
} else {
local_8 = true;
}
bool _e13 = local_8;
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
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_10 = false;
bool local_11 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_fs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_3 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn = _group_0_binding_7_fs.nodes[_e26];
if (!(((sn.sp_meta & 3u) != 0u))) {
local_10 = ((((sn.fade.x | sn.fade.y) | sn.fade.z) | sn.fade.w) != 0u);
} else {
local_10 = true;
}
bool _e51 = local_10;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_win, sn.clip, sn.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn.clip.z > sn.clip.x)) {
local_11 = (sn.clip.w > sn.clip.y);
} else {
local_11 = false;
}
bool _e74 = local_11;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn.clip.xy), (sn.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float compact_clip_alpha(vec2 screen_3, vec4 clip, uvec4 fade_2) {
bool local_12 = false;
if (((((fade_2.x | fade_2.y) | fade_2.z) | fade_2.w) == 0u)) {
if ((clip.z > clip.x)) {
local_12 = (clip.w > clip.y);
} else {
local_12 = false;
}
bool _e21 = local_12;
if (_e21) {
vec4 hard_2 = vec4((screen_3 - clip.xy), (clip.zw - screen_3));
return (((clamp((hard_2.x + 0.5), 0.0, 1.0) * clamp((hard_2.y + 0.5), 0.0, 1.0)) * clamp((hard_2.z + 0.5), 0.0, 1.0)) * clamp((hard_2.w + 0.5), 0.0, 1.0));
}
return 0.0;
}
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_3, clip, fade_2, _e57.zw);
return _e59;
}
void main() {
Out i_2 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5);
vec2 screen_2 = vec2(0.0);
float spatial_a_1 = 1.0;
float cov_g_1 = 0.0;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen_win_1 = (i_2.pos.xy + _e4.xy);
screen_2 = screen_win_1;
if ((i_2.spatial_id != 0u)) {
vec3 _e14 = eval_spatial(i_2.spatial_id, screen_win_1);
spatial_a_1 = _e14.z;
float _e16 = spatial_a_1;
if (!((_e16 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen_2 = (screen_win_1 - _e14.xy);
}
vec2 _e24 = screen_2;
vec2 p_7 = floor((_e24 - i_2.rect_uv.xy));
ivec2 t_1 = (ivec2(i_2.rect_uv.zw) + ivec2((int(p_7.x) * 3), int(p_7.y)));
vec4 _e42 = texelFetch(_group_0_binding_1_fs, t_1, 0);
vec4 _e50 = texelFetch(_group_0_binding_1_fs, (t_1 + ivec2(1, 0)), 0);
vec4 _e58 = texelFetch(_group_0_binding_1_fs, (t_1 + ivec2(2, 0)), 0);
vec3 c_5 = vec3(_e42.x, _e50.x, _e58.x);
float cov = (((c_5.x + c_5.y) + c_5.z) / 3.0);
cov_g_1 = cov;
if ((i_2.gamma != 1.0)) {
cov_g_1 = pow(cov, i_2.gamma);
}
float _e75 = cov_g_1;
vec2 _e77 = screen_2;
float _e80 = compact_clip_alpha(_e77, i_2.clip, i_2.fade);
float _e82 = spatial_a_1;
_fs2p_location0 = (((i_2.fill * _e75) * _e80) * _e82);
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
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(std140) uniform CompactStyleBlock_block_3Vertex { CompactStyleBlock _group_1_binding_0_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in uvec2 _p2vs_location1;
layout(location = 2) in uint _p2vs_location2;
flat out vec4 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out float _vs2fs_location3;
flat out uvec4 _vs2fs_location4;
flat out uint _vs2fs_location5;
float sd_continuous(vec2 p, vec2 half_, float r) {
bool local_7 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p));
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
bool local_8 = false;
if (!((slant == 0.0))) {
local_8 = (half_2.y <= 0.0);
} else {
local_8 = true;
}
bool _e13 = local_8;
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
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_10 = false;
bool local_11 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_vs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_3 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn = _group_0_binding_7_vs.nodes[_e26];
if (!(((sn.sp_meta & 3u) != 0u))) {
local_10 = ((((sn.fade.x | sn.fade.y) | sn.fade.z) | sn.fade.w) != 0u);
} else {
local_10 = true;
}
bool _e51 = local_10;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_vs.flags;
float _e59 = clip_alpha_stops(screen_win, sn.clip, sn.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn.clip.z > sn.clip.x)) {
local_11 = (sn.clip.w > sn.clip.y);
} else {
local_11 = false;
}
bool _e74 = local_11;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn.clip.xy), (sn.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float compact_clip_alpha(vec2 screen_3, vec4 clip, uvec4 fade_2) {
bool local_12 = false;
if (((((fade_2.x | fade_2.y) | fade_2.z) | fade_2.w) == 0u)) {
if ((clip.z > clip.x)) {
local_12 = (clip.w > clip.y);
} else {
local_12 = false;
}
bool _e21 = local_12;
if (_e21) {
vec4 hard_2 = vec4((screen_3 - clip.xy), (clip.zw - screen_3));
return (((clamp((hard_2.x + 0.5), 0.0, 1.0) * clamp((hard_2.y + 0.5), 0.0, 1.0)) * clamp((hard_2.z + 0.5), 0.0, 1.0)) * clamp((hard_2.w + 0.5), 0.0, 1.0));
}
return 0.0;
}
vec4 _e57 = _group_0_binding_0_vs.flags;
float _e59 = clip_alpha_stops(screen_3, clip, fade_2, _e57.zw);
return _e59;
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
vec2 sp_off = vec2(0.0);
bool local_3 = false;
bool local_4 = false;
bool local_5 = false;
vec2 screen = vec2(0.0);
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), 0.0, uvec4(0u), 0u);
uint style_idx = (i.style_index & 255u);
uint raw_sid = ((i.style_index >> 8u) & 65535u);
uint sid_1 = ((raw_sid < 256u) ? raw_sid : 0u);
CompactGlyphStyle style = _group_1_binding_0_vs.styles[min(style_idx, 63u)];
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
lo = i.rect.xy;
vec2 _e31 = lo;
hi = (_e31 + i.rect.zw);
bool clip_finite = all(lessThan((floatBitsToUint(style.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e45 = lo;
vec2 _e46 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e45, _e46)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (clip_finite) {
local = quad_finite;
} else {
local = false;
}
bool _e59 = local;
if (_e59) {
if (!((style.clip.z <= style.clip.x))) {
local_1 = (style.clip.w <= style.clip.y);
} else {
local_1 = true;
}
bool _e74 = local_1;
if (_e74) {
vec2 _e75 = lo;
hi = _e75;
} else {
vec2 _e76 = lo;
lo = max(_e76, (style.clip.xy - vec2(1.0)));
vec2 _e83 = hi;
hi = min(_e83, (style.clip.zw + vec2(1.0)));
float _e91 = hi.x;
float _e93 = lo.x;
if (!((_e91 <= _e93))) {
float _e99 = hi.y;
float _e101 = lo.y;
local_2 = (_e99 <= _e101);
} else {
local_2 = true;
}
bool _e104 = local_2;
if (_e104) {
vec2 _e105 = lo;
hi = _e105;
}
}
}
if ((sid_1 != 0u)) {
SpatialNode sn_1 = _group_0_binding_7_vs.nodes[sid_1];
sp_off = sn_1.offset;
if (!((sn_1.opacity > 0.0))) {
vec2 _e120 = lo;
hi = _e120;
} else {
if (quad_finite) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn_1.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e130 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e130) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_3 = sp_off_finite;
} else {
local_3 = false;
}
bool _e142 = local_3;
if (_e142) {
if (!((sn_1.clip.z <= sn_1.clip.x))) {
local_4 = (sn_1.clip.w <= sn_1.clip.y);
} else {
local_4 = true;
}
bool _e157 = local_4;
if (_e157) {
vec2 _e158 = lo;
hi = _e158;
} else {
vec2 _e159 = lo;
vec2 _e162 = sp_off;
lo = max(_e159, ((sn_1.clip.xy - _e162) - vec2(1.0)));
vec2 _e168 = hi;
vec2 _e171 = sp_off;
hi = min(_e168, ((sn_1.clip.zw - _e171) + vec2(1.0)));
float _e178 = hi.x;
float _e180 = lo.x;
if (!((_e178 <= _e180))) {
float _e186 = hi.y;
float _e188 = lo.y;
local_5 = (_e186 <= _e188);
} else {
local_5 = true;
}
bool _e191 = local_5;
if (_e191) {
vec2 _e192 = lo;
hi = _e192;
}
}
}
}
}
}
vec2 _e193 = lo;
vec2 _e194 = hi;
screen = mix(_e193, _e194, greaterThan(corner, vec2(0.5)));
if ((sid_1 != 0u)) {
vec2 _e202 = screen;
vec2 _e203 = sp_off;
screen = (_e202 + _e203);
}
vec2 _e207 = _group_0_binding_0_vs.viewport;
vec4 _e209 = _group_0_binding_3_vs;
float _e213 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e213 > 0.0) ? _e209.zw : _e207);
vec2 _e217 = screen;
vec4 _e219 = _group_0_binding_3_vs;
vec2 local_13 = (_e217 - _e219.xy);
o.pos = vec4((((local_13.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_13.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect_uv = vec4(i.rect.xy, vec2(i.uv_origin));
o.fill = style.fill;
o.clip = style.clip;
o.gamma = style.gamma_and_pad.x;
o.fade = style.fade;
o.spatial_id = sid_1;
Out _e257 = o;
gl_Position = _e257.pos;
_vs2fs_location0 = _e257.rect_uv;
_vs2fs_location1 = _e257.fill;
_vs2fs_location2 = _e257.clip;
_vs2fs_location3 = _e257.gamma;
_vs2fs_location4 = _e257.fade;
_vs2fs_location5 = _e257.spatial_id;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
#version 300 es
precision highp float;
precision highp int;
uniform highp sampler2D _group_0_binding_0_fs;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
vec4 point = gl_FragCoord;
vec4 _e5 = texelFetch(_group_0_binding_0_fs, ivec2(point.xy), 0);
_fs2p_location0 = _e5;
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
vec4 fill;
vec4 params;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 fill;
};
flat in vec4 _vs2fs_location0;
layout(location = 0) out vec4 _fs2p_location0;
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0);
_fs2p_location0 = i_1.fill;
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
vec4 fill;
vec4 params;
vec4 clip;
};
struct Out {
vec4 pos;
vec4 fill;
};
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_2_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 6) in vec4 _p2vs_location6;
flat out vec4 _vs2fs_location0;
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location2, _p2vs_location4, _p2vs_location6);
bool local = false;
bool local_1 = false;
vec2 lo_w = vec2(0.0);
vec2 hi_w = vec2(0.0);
bool local_2 = false;
bool empty = false;
bool local_3 = false;
bool local_4 = false;
bool local_5 = false;
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_6 = false;
bool local_7 = false;
bool local_8 = false;
bool local_9 = false;
Out o = Out(vec4(0.0), vec4(0.0));
vec2 corner = vec2(float((i.vi & 1u)), float((i.vi >> 1u)));
vec2 _e12 = _group_0_binding_0_vs.viewport;
vec4 _e14 = _group_0_binding_3_vs;
float _e18 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e18 > 0.0) ? _e14.zw : _e12);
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
bool _e47 = local_1;
uint sid = (_e47 ? raw_sid : 0u);
lo_w = max(i.rect.xy, i.clip.xy);
hi_w = min((i.rect.xy + i.rect.zw), i.clip.zw);
if (!((i.clip.z <= i.clip.x))) {
local_2 = (i.clip.w <= i.clip.y);
} else {
local_2 = true;
}
bool _e78 = local_2;
empty = _e78;
if ((sid != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid];
vec2 _e86 = lo_w;
lo_w = max((_e86 + sn.offset), sn.clip.xy);
vec2 _e92 = hi_w;
hi_w = min((_e92 + sn.offset), sn.clip.zw);
bool _e98 = empty;
if (!(_e98)) {
local_3 = (sn.clip.z <= sn.clip.x);
} else {
local_3 = true;
}
bool _e108 = local_3;
if (!(_e108)) {
local_4 = (sn.clip.w <= sn.clip.y);
} else {
local_4 = true;
}
bool _e118 = local_4;
if (!(_e118)) {
local_5 = !((sn.opacity > 0.0));
} else {
local_5 = true;
}
bool _e127 = local_5;
empty = _e127;
}
vec2 _e128 = lo_w;
vec4 _e130 = _group_0_binding_3_vs;
lo = max((_e128 - _e130.xy), vec2(0.0));
vec2 _e137 = hi_w;
vec4 _e139 = _group_0_binding_3_vs;
hi = min((_e137 - _e139.xy), ceil(size_px));
bool _e145 = empty;
if (!(_e145)) {
float _e150 = hi.x;
float _e152 = lo.x;
local_6 = (_e150 <= _e152);
} else {
local_6 = true;
}
bool _e155 = local_6;
if (!(_e155)) {
float _e160 = hi.y;
float _e162 = lo.y;
local_7 = (_e160 <= _e162);
} else {
local_7 = true;
}
bool _e165 = local_7;
if (!(_e165)) {
local_8 = (size_px.x <= 0.0);
} else {
local_8 = true;
}
bool _e173 = local_8;
if (!(_e173)) {
local_9 = (size_px.y <= 0.0);
} else {
local_9 = true;
}
bool _e181 = local_9;
if (_e181) {
vec2 _e182 = lo;
hi = _e182;
}
vec2 _e183 = lo;
vec2 _e184 = hi;
vec2 local_10 = mix(_e183, _e184, greaterThan(corner, vec2(0.5)));
vec2 safe_size = max(size_px, vec2(1.0));
o.pos = vec4((((local_10.x / safe_size.x) * 2.0) - 1.0), (1.0 - ((local_10.y / safe_size.y) * 2.0)), 0.0, 1.0);
o.fill = i.fill;
Out _e213 = o;
gl_Position = _e213.pos;
_vs2fs_location0 = _e213.fill;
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
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect_half;
vec4 radii;
vec4 uv_bounds;
vec4 uv_xform;
vec4 clip;
vec4 clip_radii;
vec3 img_meta;
uint spatial_id;
};
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_2_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_0_binding_6_fs;
layout(std140) uniform SpatialTable_block_2Fragment { SpatialTable _group_0_binding_7_fs; };
flat in vec4 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec3 _vs2fs_location6;
flat in uint _vs2fs_location7;
layout(location = 0) out vec4 _fs2p_location0;
vec4 unpack_clip_radii_pos(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * step_);
}
float sd_rounded_clamped(vec2 p, vec2 half_, vec4 radii) {
float r = 0.0;
bool local_13 = false;
r = radii.x;
if ((p.x > 0.0)) {
r = ((p.y > 0.0) ? radii.z : radii.y);
} else {
r = ((p.y > 0.0) ? radii.w : radii.x);
}
float _e22 = r;
vec2 q = ((abs(p) - half_) + vec2(_e22));
if ((q.x <= 0.0)) {
local_13 = (q.y <= 0.0);
} else {
local_13 = false;
}
bool _e34 = local_13;
if (_e34) {
float _e38 = r;
return (max(q.x, q.y) - _e38);
}
float _e50 = r;
return ((min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0)))) - _e50);
}
vec3 srgb_encode(vec3 x) {
vec3 v = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v, vec3(0.41666666))) - vec3(0.055)), (v * 12.92), lessThanEqual(v, vec3(0.0031308)));
}
vec4 image_texel_srgb(ivec2 t) {
float _e4 = _group_0_binding_0_fs.pad.x;
if ((_e4 > 0.5)) {
vec4 e = texelFetch(_group_0_binding_6_fs, t, 0);
if ((e.w <= 0.0)) {
return vec4(0.0);
}
if ((e.w >= 1.0)) {
return e;
}
}
vec4 c = texelFetch(_group_0_binding_2_fs, t, 0);
if ((c.w <= 0.0)) {
return vec4(0.0);
}
vec3 lin = ((c.w >= 1.0) ? c.xyz : (c.xyz / vec3(c.w)));
vec3 _e35 = srgb_encode(lin);
return vec4((_e35 * c.w), c.w);
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7);
vec2 screen_1 = vec2(0.0);
float spatial_a = 1.0;
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
bool local_11 = false;
float alpha = 0.0;
vec4 col = vec4(0.0);
bool local_12 = false;
vec4 _e4 = _group_0_binding_3_fs;
vec2 screen_win = (i_1.pos.xy + _e4.xy);
screen_1 = screen_win;
if ((i_1.spatial_id != 0u)) {
SpatialNode sn = _group_0_binding_7_fs.nodes[min(i_1.spatial_id, 255u)];
spatial_a = sn.opacity;
float _e21 = spatial_a;
if (!(!((_e21 > 0.0)))) {
if ((sn.clip.z > sn.clip.x)) {
local_9 = (sn.clip.w > sn.clip.y);
} else {
local_9 = false;
}
bool _e41 = local_9;
local_8 = !(_e41);
} else {
local_8 = true;
}
bool _e44 = local_8;
if (_e44) {
_fs2p_location0 = vec4(0.0);
return;
}
vec4 sh = vec4((screen_win - sn.clip.xy), (sn.clip.zw - screen_win));
float _e54 = spatial_a;
spatial_a = (_e54 * (((clamp((sh.x + 0.5), 0.0, 1.0) * clamp((sh.y + 0.5), 0.0, 1.0)) * clamp((sh.z + 0.5), 0.0, 1.0)) * clamp((sh.w + 0.5), 0.0, 1.0)));
float _e83 = spatial_a;
if (!((_e83 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen_1 = (screen_win - sn.offset);
}
vec2 _e91 = screen_1;
float _e101 = sd_rounded_clamped((_e91 - (i_1.rect_half.xy + i_1.rect_half.zw)), i_1.rect_half.zw, i_1.radii);
float cov = clamp((0.5 - _e101), 0.0, 1.0);
if (!((cov <= 0.0))) {
if ((i_1.clip.z > i_1.clip.x)) {
local_11 = (i_1.clip.w > i_1.clip.y);
} else {
local_11 = false;
}
bool _e125 = local_11;
local_10 = !(_e125);
} else {
local_10 = true;
}
bool _e128 = local_10;
if (_e128) {
_fs2p_location0 = vec4(0.0);
return;
}
vec2 _e131 = screen_1;
vec2 _e137 = screen_1;
vec4 hard = clamp((vec4((_e131 - i_1.clip.xy), (i_1.clip.zw - _e137)) + vec4(0.5)), vec4(0.0), vec4(1.0));
alpha = ((hard.x * hard.y) * (hard.z * hard.w));
if ((i_1.img_meta.y > 0.5)) {
vec2 ch = ((i_1.clip.zw - i_1.clip.xy) * 0.5);
float _e167 = alpha;
vec2 _e168 = screen_1;
float _e174 = sd_rounded_clamped(((_e168 - i_1.clip.xy) - ch), ch, i_1.clip_radii);
alpha = (_e167 * clamp((0.5 - _e174), 0.0, 1.0));
}
float _e181 = alpha;
if ((_e181 <= 0.0)) {
_fs2p_location0 = vec4(0.0);
return;
}
vec2 _e186 = screen_1;
vec2 uv_pos = (((_e186 - i_1.rect_half.xy) * i_1.uv_xform.zw) / (i_1.rect_half.zw * 2.0));
float _e202 = _group_0_binding_0_fs.flags.x;
if ((_e202 > 0.5)) {
if ((i_1.img_meta.z > 0.5)) {
float _e214 = _group_0_binding_0_fs.pad.x;
local_12 = (_e214 > 0.5);
} else {
local_12 = false;
}
bool _e218 = local_12;
if (_e218) {
vec2 tex_dim = vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy));
vec2 sample_uv = (clamp((i_1.uv_xform.xy + uv_pos), i_1.uv_bounds.xy, i_1.uv_bounds.zw) / tex_dim);
vec4 _e235 = textureLod(_group_0_binding_6_fs, vec2(sample_uv), 0.0);
col = _e235;
} else {
ivec2 lo_1 = ivec2(i_1.uv_xform.xy);
ivec2 hi_1 = ivec2((i_1.uv_bounds.zw - vec2(0.5)));
vec2 local_14 = (uv_pos - vec2(0.5));
vec2 base = floor(local_14);
vec2 f = (local_14 - base);
ivec2 t0_ = min(max((lo_1 + ivec2(base)), lo_1), hi_1);
ivec2 t1_ = min(max(((lo_1 + ivec2(base)) + ivec2(1, 1)), lo_1), hi_1);
vec4 _e260 = image_texel_srgb(t0_);
vec4 _e264 = image_texel_srgb(ivec2(t1_.x, t0_.y));
vec4 _e270 = image_texel_srgb(ivec2(t0_.x, t1_.y));
vec4 _e271 = image_texel_srgb(t1_);
col = mix(mix(_e260, _e264, f.x), mix(_e270, _e271, f.x), f.y);
}
} else {
vec2 tex_dim_1 = vec2(uvec2(textureSize(_group_0_binding_2_fs, 0).xy));
vec2 sample_uv_1 = (clamp((i_1.uv_xform.xy + uv_pos), i_1.uv_bounds.xy, i_1.uv_bounds.zw) / tex_dim_1);
vec4 _e292 = textureLod(_group_0_binding_2_fs, vec2(sample_uv_1), 0.0);
col = _e292;
}
vec4 _e293 = col;
float _e298 = alpha;
float _e300 = spatial_a;
_fs2p_location0 = (((_e293 * (i_1.img_meta.x * cov)) * _e298) * _e300);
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
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
};
struct Out {
vec4 pos;
vec4 rect_half;
vec4 radii;
vec4 uv_bounds;
vec4 uv_xform;
vec4 clip;
vec4 clip_radii;
vec3 img_meta;
uint spatial_id;
};
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_2_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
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
flat out vec3 _vs2fs_location6;
flat out uint _vs2fs_location7;
vec4 unpack_clip_radii_pos(uint w) {
if ((w == 0u)) {
return vec4(0.0);
}
if (((w & 1610612736u) != 1610612736u)) {
return vec4(uintBitsToFloat(w));
}
float step_ = (((w & 268435456u) != 0u) ? 2.0 : 0.5);
return (vec4(float((w & 127u)), float(((w >> 7u) & 127u)), float(((w >> 14u) & 127u)), float(((w >> 21u) & 127u))) * step_);
}
float sd_rounded_clamped(vec2 p, vec2 half_, vec4 radii) {
float r = 0.0;
bool local_13 = false;
r = radii.x;
if ((p.x > 0.0)) {
r = ((p.y > 0.0) ? radii.z : radii.y);
} else {
r = ((p.y > 0.0) ? radii.w : radii.x);
}
float _e22 = r;
vec2 q = ((abs(p) - half_) + vec2(_e22));
if ((q.x <= 0.0)) {
local_13 = (q.y <= 0.0);
} else {
local_13 = false;
}
bool _e34 = local_13;
if (_e34) {
float _e38 = r;
return (max(q.x, q.y) - _e38);
}
float _e50 = r;
return ((min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0)))) - _e50);
}
vec3 srgb_encode(vec3 x) {
vec3 v = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v, vec3(0.41666666))) - vec3(0.055)), (v * 12.92), lessThanEqual(v, vec3(0.0031308)));
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local = false;
bool local_1 = false;
bool local_2 = false;
bool local_3 = false;
bool local_4 = false;
vec2 sp_off = vec2(0.0);
bool local_5 = false;
bool local_6 = false;
bool local_7 = false;
vec2 screen = vec2(0.0);
vec4 clip_r = vec4(0.0);
float has_clip_r = 0.0;
Out o = Out(vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec3(0.0), 0u);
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
uint pb = floatBitsToUint(i.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local_3 = ((pb & 1048560u) != 0u);
} else {
local_3 = false;
}
bool has_sp = local_3;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_4 = (raw_sid < 256u);
} else {
local_4 = false;
}
bool _e119 = local_4;
uint sid = (_e119 ? raw_sid : 0u);
if ((sid != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid];
sp_off = sn.offset;
if (!((sn.opacity > 0.0))) {
vec2 _e135 = lo;
hi = _e135;
} else {
if (quad_finite) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e145 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e145) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_5 = sp_off_finite;
} else {
local_5 = false;
}
bool _e157 = local_5;
if (_e157) {
if (!((sn.clip.z <= sn.clip.x))) {
local_6 = (sn.clip.w <= sn.clip.y);
} else {
local_6 = true;
}
bool _e172 = local_6;
if (_e172) {
vec2 _e173 = lo;
hi = _e173;
} else {
vec2 _e174 = lo;
vec2 _e177 = sp_off;
lo = max(_e174, ((sn.clip.xy - _e177) - vec2(1.0)));
vec2 _e183 = hi;
vec2 _e186 = sp_off;
hi = min(_e183, ((sn.clip.zw - _e186) + vec2(1.0)));
float _e193 = hi.x;
float _e195 = lo.x;
if (!((_e193 <= _e195))) {
float _e201 = hi.y;
float _e203 = lo.y;
local_7 = (_e201 <= _e203);
} else {
local_7 = true;
}
bool _e206 = local_7;
if (_e206) {
vec2 _e207 = lo;
hi = _e207;
}
}
}
}
}
}
vec2 _e208 = lo;
vec2 _e209 = hi;
screen = mix(_e208, _e209, greaterThan(corner, vec2(0.5)));
if ((sid != 0u)) {
vec2 _e217 = screen;
vec2 _e218 = sp_off;
screen = (_e217 + _e218);
}
vec2 _e222 = _group_0_binding_0_vs.viewport;
vec4 _e224 = _group_0_binding_3_vs;
float _e228 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e228 > 0.0) ? _e224.zw : _e222);
vec2 _e232 = screen;
vec4 _e234 = _group_0_binding_3_vs;
vec2 local_14 = (_e232 - _e234.xy);
vec2 half_1 = (i.rect.zw * 0.5);
ivec2 lo_i = ivec2(i.uv.xy);
ivec2 hi_i = max(((lo_i + ivec2(i.uv.zw)) - ivec2(1)), lo_i);
vec2 lo_f = vec2(lo_i);
vec2 hi_f = vec2(hi_i);
if ((i.fade.w != 0u)) {
vec2 ch = max(((i.clip.zw - i.clip.xy) * 0.5), vec2(0.0));
vec4 _e275 = unpack_clip_radii_pos(i.fade.w);
clip_r = min(_e275, vec4(min(ch.x, ch.y)));
has_clip_r = 1.0;
}
float is_opaque = (((uint((max(i.params.z, 0.0) + 0.5)) & 128u) != 0u) ? 1.0 : 0.0);
o.pos = vec4((((local_14.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_14.y / size_px.y) * 2.0)), 0.0, 1.0);
o.rect_half = vec4(i.rect.xy, half_1);
o.radii = min(i.radii, vec4(min(half_1.x, half_1.y)));
o.uv_bounds = vec4((lo_f + vec2(0.5)), (hi_f + vec2(0.5)));
o.uv_xform = vec4(lo_f, i.uv.zw);
o.clip = i.clip;
vec4 _e341 = clip_r;
o.clip_radii = _e341;
float _e345 = has_clip_r;
o.img_meta = vec3(i.fill.w, _e345, is_opaque);
o.spatial_id = sid;
Out _e348 = o;
gl_Position = _e348.pos;
_vs2fs_location0 = _e348.rect_half;
_vs2fs_location1 = _e348.radii;
_vs2fs_location2 = _e348.uv_bounds;
_vs2fs_location3 = _e348.uv_xform;
_vs2fs_location4 = _e348.clip;
_vs2fs_location5 = _e348.clip_radii;
_vs2fs_location6 = _e348.img_meta;
_vs2fs_location7 = _e348.spatial_id;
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec2 p;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
const float SHADOW_INSIDE = 0.99863124;
const float PINNED_KIND = -1.0;
layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };
uniform highp sampler2D _group_0_binding_1_fs;
uniform highp sampler2D _group_0_binding_2_fs;
layout(std140) uniform type_3_block_1Fragment { vec4 _group_0_binding_3_fs; };
uniform highp sampler2D _group_0_binding_6_fs;
layout(std140) uniform SpatialTable_block_2Fragment { SpatialTable _group_0_binding_7_fs; };
smooth in vec2 _vs2fs_location0;
flat in vec4 _vs2fs_location1;
flat in vec4 _vs2fs_location2;
flat in vec4 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in vec4 _vs2fs_location7;
flat in uvec4 _vs2fs_location8;
flat in uint _vs2fs_location9;
layout(location = 0) out vec4 _fs2p_location0;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_39 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_39 = (v_1.y <= 0.0);
} else {
local_39 = true;
}
bool _e19 = local_39;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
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
bool local_40 = false;
if (!((slant == 0.0))) {
local_40 = (half_2.y <= 0.0);
} else {
local_40 = true;
}
bool _e13 = local_40;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_5 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_5) * half_2.y)), 0.0);
float c_9 = inversesqrt((1.0 + (t_5 * t_5)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_5 * p_3.y)) * c_9), p_3.y), vec2((hx * c_9), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_4 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_4;
}
return ((x_4 * x_4) * (3.0 - (2.0 * x_4)));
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
float x_5 = (d_2 / w_1);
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
if ((x_5 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_5 - _e37) / span));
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
float clip_alpha_stops(vec2 p_4, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_41 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_41 = (c_1.w > c_1.y);
} else {
local_41 = false;
}
bool _e13 = local_41;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c_1.xy), (c_1.zw - p_4));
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
vec2 half_6 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c_1.xy) - half_6), half_6, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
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
int p_15 = (2 * n);
m_1 = (k_1 % p_15);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_15);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_15 - 1) - _e28);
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
Out base_vs(In i_2) {
bool local_42 = false;
bool local_43 = false;
float grow = 0.0;
bool local_44 = false;
bool local_45 = false;
bool local_46 = false;
bool local_47 = false;
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_48 = false;
bool local_49 = false;
bool local_50 = false;
bool local_51 = false;
bool local_52 = false;
bool local_53 = false;
bool local_54 = false;
bool local_55 = false;
bool local_56 = false;
bool local_57 = false;
vec2 sp_off = vec2(0.0);
bool local_58 = false;
bool local_59 = false;
bool local_60 = false;
bool local_61 = false;
vec2 screen_2 = vec2(0.0);
bool local_62 = false;
bool local_63 = false;
bool local_64 = false;
bool local_65 = false;
Out o = Out(vec4(0.0), vec2(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), 0u);
vec2 corner = vec2(float((i_2.vi & 1u)), float((i_2.vi >> 1u)));
uint pb = floatBitsToUint(i_2.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local_42 = ((pb & 1048560u) != 0u);
} else {
local_42 = false;
}
bool has_sp = local_42;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_43 = (raw_sid < 256u);
} else {
local_43 = false;
}
bool _e35 = local_43;
uint sid_1 = (_e35 ? raw_sid : 0u);
float kind = (has_sp ? float((pb & 15u)) : i_2.params.y);
grow = (1.0 + (i_2.params.z * 2.0));
if ((kind > 0.5)) {
local_44 = (kind < 1.5);
} else {
local_44 = false;
}
bool _e57 = local_44;
if (_e57) {
grow = ((i_2.params.z * 3.0) + 1.0);
} else {
if ((kind > 1.5)) {
local_45 = (kind < 2.5);
} else {
local_45 = false;
}
bool _e71 = local_45;
if (_e71) {
grow = 0.0;
} else {
if ((kind > 2.5)) {
local_46 = (kind < 3.5);
} else {
local_46 = false;
}
bool _e80 = local_46;
if (_e80) {
grow = 1.0;
} else {
if ((kind > 4.5)) {
local_47 = (kind < 9.5);
} else {
local_47 = false;
}
bool _e89 = local_47;
if (_e89) {
grow = 1.0;
}
}
}
}
float _e93 = grow;
lo = (i_2.rect.xy - vec2(_e93));
float _e99 = grow;
vec2 size_3 = ((kind > 11.5) ? vec2(0.0) : (i_2.rect.zw + vec2((2.0 * _e99))));
vec2 _e109 = lo;
hi = (_e109 + size_3);
if ((kind < 1.5)) {
local_48 = (i_2.uv.z < 0.0);
} else {
local_48 = false;
}
bool _e121 = local_48;
if (_e121) {
vec2 _e122 = lo;
lo = max(_e122, (i_2.rect.xy + i_2.uv.xy));
vec2 _e129 = hi;
vec2 _e140 = lo;
hi = max(min(_e129, (i_2.rect.xy + vec2(-(i_2.uv.z), i_2.uv.w))), _e140);
}
if ((kind > 1.5)) {
local_49 = (kind < 2.5);
} else {
local_49 = false;
}
bool _e149 = local_49;
if (_e149) {
local_50 = (i_2.params.x != 0.0);
} else {
local_50 = false;
}
bool _e157 = local_50;
if (!(_e157)) {
if ((kind > 7.5)) {
local_52 = (kind < 8.5);
} else {
local_52 = false;
}
bool _e168 = local_52;
if (_e168) {
local_53 = (i_2.border.y != 0.0);
} else {
local_53 = false;
}
bool _e176 = local_53;
local_51 = _e176;
} else {
local_51 = true;
}
bool rotated_quad = local_51;
bool clip_finite = all(lessThan((floatBitsToUint(i_2.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e188 = lo;
vec2 _e189 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e188, _e189)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (!(rotated_quad)) {
local_54 = clip_finite;
} else {
local_54 = false;
}
bool _e203 = local_54;
if (_e203) {
local_55 = quad_finite;
} else {
local_55 = false;
}
bool _e207 = local_55;
if (_e207) {
if (!((i_2.clip.z <= i_2.clip.x))) {
local_56 = (i_2.clip.w <= i_2.clip.y);
} else {
local_56 = true;
}
bool _e222 = local_56;
if (_e222) {
vec2 _e223 = lo;
hi = _e223;
} else {
vec2 _e224 = lo;
lo = max(_e224, (i_2.clip.xy - vec2(1.0)));
vec2 _e231 = hi;
hi = min(_e231, (i_2.clip.zw + vec2(1.0)));
float _e239 = hi.x;
float _e241 = lo.x;
if (!((_e239 <= _e241))) {
float _e247 = hi.y;
float _e249 = lo.y;
local_57 = (_e247 <= _e249);
} else {
local_57 = true;
}
bool _e252 = local_57;
if (_e252) {
vec2 _e253 = lo;
hi = _e253;
}
}
}
if ((sid_1 != 0u)) {
SpatialNode sn = _group_0_binding_7_fs.nodes[sid_1];
sp_off = sn.offset;
if (!((sn.opacity > 0.0))) {
vec2 _e268 = lo;
hi = _e268;
} else {
if (!(rotated_quad)) {
local_58 = quad_finite;
} else {
local_58 = false;
}
bool _e273 = local_58;
if (_e273) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e283 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e283) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_59 = sp_off_finite;
} else {
local_59 = false;
}
bool _e295 = local_59;
if (_e295) {
if (!((sn.clip.z <= sn.clip.x))) {
local_60 = (sn.clip.w <= sn.clip.y);
} else {
local_60 = true;
}
bool _e310 = local_60;
if (_e310) {
vec2 _e311 = lo;
hi = _e311;
} else {
vec2 _e312 = lo;
vec2 _e315 = sp_off;
lo = max(_e312, ((sn.clip.xy - _e315) - vec2(1.0)));
vec2 _e321 = hi;
vec2 _e324 = sp_off;
hi = min(_e321, ((sn.clip.zw - _e324) + vec2(1.0)));
float _e331 = hi.x;
float _e333 = lo.x;
if (!((_e331 <= _e333))) {
float _e339 = hi.y;
float _e341 = lo.y;
local_61 = (_e339 <= _e341);
} else {
local_61 = true;
}
bool _e344 = local_61;
if (_e344) {
vec2 _e345 = lo;
hi = _e345;
}
}
}
}
}
}
vec2 _e346 = lo;
vec2 _e347 = hi;
vec2 p_16 = mix(_e346, _e347, greaterThan(corner, vec2(0.5)));
screen_2 = p_16;
if ((kind > 1.5)) {
local_62 = (kind < 2.5);
} else {
local_62 = false;
}
bool _e360 = local_62;
if (_e360) {
local_63 = (i_2.params.x != 0.0);
} else {
local_63 = false;
}
bool _e368 = local_63;
if (_e368) {
vec2 center = (i_2.rect.xy + (i_2.rect.zw * 0.5));
vec2 q_2 = (p_16 - center);
float c_10 = cos(i_2.params.x);
float s_2 = sin(i_2.params.x);
screen_2 = (center + vec2(((c_10 * q_2.x) - (s_2 * q_2.y)), ((s_2 * q_2.x) + (c_10 * q_2.y))));
}
if ((kind > 7.5)) {
local_64 = (kind < 8.5);
} else {
local_64 = false;
}
bool _e402 = local_64;
if (_e402) {
local_65 = (i_2.border.y != 0.0);
} else {
local_65 = false;
}
bool _e410 = local_65;
if (_e410) {
vec2 q_3 = (p_16 - i_2.border.zw);
float c_11 = cos(i_2.border.y);
float s_3 = sin(i_2.border.y);
screen_2 = (i_2.border.zw + vec2(((c_11 * q_3.x) - (s_3 * q_3.y)), ((s_3 * q_3.x) + (c_11 * q_3.y))));
}
if ((sid_1 != 0u)) {
vec2 _e436 = screen_2;
vec2 _e437 = sp_off;
screen_2 = (_e436 + _e437);
}
vec2 _e442 = _group_0_binding_0_fs.viewport;
vec4 _e444 = _group_0_binding_3_fs;
float _e448 = _group_0_binding_3_fs.z;
vec2 size_px = ((_e448 > 0.0) ? _e444.zw : _e442);
vec2 _e452 = screen_2;
vec4 _e454 = _group_0_binding_3_fs;
vec2 local_84 = (_e452 - _e454.xy);
o.pos = vec4((((local_84.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_84.y / size_px.y) * 2.0)), 0.0, 1.0);
o.p = p_16;
o.rect = i_2.rect;
o.radii = i_2.radii;
o.fill = i_2.fill;
o.border = i_2.border;
o.params = vec4(i_2.params.x, kind, i_2.params.z, i_2.params.w);
o.uv = i_2.uv;
o.clip = i_2.clip;
o.fade = i_2.fade;
o.spatial_id = sid_1;
Out _e499 = o;
return _e499;
}
float gaussian(float x_1, float sigma) {
return (exp((-((x_1 * x_1)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_2) {
vec2 r_3 = vec2(0.0);
vec2 s_4 = sign(x_2);
vec2 a_7 = abs(x_2);
r_3 = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a_7 * a_7))) * a_7)) * a_7));
vec2 _e18 = r_3;
vec2 _e19 = r_3;
r_3 = (_e18 * _e19);
vec2 _e21 = r_3;
vec2 _e22 = r_3;
return (s_4 - (s_4 / (_e21 * _e22)));
}
float shadow_x(float x_3, float y, float sigma_1, vec4 radii_2, vec2 half_3) {
vec2 corner_1 = ((y > 0.0) ? radii_2.wz : radii_2.xy);
vec2 delta = min(((vec2(half_3.y) - corner_1) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_3.x) - corner_1) + sqrt(max(vec2(0.0), ((corner_1 * corner_1) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_3) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p_7, vec2 half_4, float sigma_2, vec4 radii_3) {
bool local_66 = false;
float y_1 = 0.0;
float v = 0.0;
int i_3 = 0;
float corner_2 = max(max(radii_3.x, radii_3.y), max(radii_3.z, radii_3.w));
if ((abs(p_7.x) <= (half_4.x - (6.0 * sigma_2)))) {
local_66 = (abs(p_7.y) <= ((half_4.y - corner_2) - (6.0 * sigma_2)));
} else {
local_66 = false;
}
bool _e29 = local_66;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_3 = (p_7.y - half_4.y);
float hi_3 = (p_7.y + half_4.y);
float start = clamp((-3.0 * sigma_2), lo_3, hi_3);
float end = clamp((3.0 * sigma_2), lo_3, hi_3);
float step_1 = ((end - start) / 4.0);
y_1 = (start + (step_1 * 0.5));
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
int _e70 = i_3;
i_3 = (_e70 + 1);
}
loop_init_3 = false;
int _e54 = i_3;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p_7.x, (p_7.y - _e60), sigma_2, radii_3, half_4);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_1));
float _e68 = y_1;
y_1 = (_e68 + step_1);
}
}
float _e73 = v;
return _e73;
}
float segment(vec2 p_8, vec2 a_2, vec2 b, float hw, bool round_) {
float d_3 = 0.0;
float w_2 = max(hw, 0.5);
float weight = min((hw * 2.0), 1.0);
vec2 ab = (b - a_2);
float len = length(ab);
vec2 ap = (p_8 - a_2);
if ((len < 0.0001)) {
if (!(round_)) {
return 0.0;
}
d_3 = (length(ap) - w_2);
} else {
vec2 dir = (ab / vec2(len));
float along = dot(ap, dir);
if (round_) {
d_3 = (length((ap - (dir * clamp(along, 0.0, len)))) - w_2);
} else {
float across = abs(((dir.x * ap.y) - (dir.y * ap.x)));
vec2 q_4 = vec2((abs((along - (len * 0.5))) - (len * 0.5)), (across - w_2));
d_3 = (min(max(q_4.x, q_4.y), 0.0) + length(max(q_4, vec2(0.0))));
}
}
float _e57 = d_3;
return (clamp((0.5 - _e57), 0.0, 1.0) * weight);
}
float edge_2(vec2 p_9, vec2 a_3, vec2 b_1, vec2 c_5) {
vec2 e_1 = (b_1 - a_3);
float l = max(length(e_1), 1e-6);
vec2 n_1 = (vec2(-(e_1.y), e_1.x) / vec2(l));
float s_5 = ((dot((c_5 - a_3), n_1) >= 0.0) ? 1.0 : -1.0);
return (dot((p_9 - a_3), n_1) * s_5);
}
bool owns(vec2 p_10, vec2 a_4, vec2 b_2, vec2 c_6) {
bool local_67 = false;
bool local_68 = false;
if (!((a_4.x > b_2.x))) {
if ((a_4.x == b_2.x)) {
local_68 = (a_4.y > b_2.y);
} else {
local_68 = false;
}
bool _e19 = local_68;
local_67 = _e19;
} else {
local_67 = true;
}
bool swap = local_67;
vec2 lo_4 = (swap ? b_2 : a_4);
vec2 hi_4 = (swap ? a_4 : b_2);
vec2 e_2 = (hi_4 - lo_4);
float side = ((e_2.x * (c_6.y - lo_4.y)) - (e_2.y * (c_6.x - lo_4.x)));
float v_3 = ((e_2.x * (p_10.y - lo_4.y)) - (e_2.y * (p_10.x - lo_4.x)));
if ((side > 0.0)) {
return (v_3 >= 0.0);
}
return (v_3 < 0.0);
}
float soft(vec2 p_11, vec2 a_5, vec2 b_3, vec2 c_7) {
bool local_69 = false;
float _e4 = edge_2(p_11, a_5, b_3, c_7);
vec2 e_3 = (b_3 - a_5);
float t_6 = (dot((p_11 - a_5), e_3) / max(dot(e_3, e_3), 1e-6));
if (!((t_6 < 0.0))) {
local_69 = (t_6 > 1.0);
} else {
local_69 = true;
}
bool _e20 = local_69;
if (_e20) {
return ((_e4 >= 0.0) ? 1.0 : 0.0);
}
return clamp((_e4 + 0.5), 0.0, 1.0);
}
float triangle(vec2 p_12, vec2 a_6, vec2 b_4, vec2 c_8, uint aa) {
float cov_1 = 1.0;
if (((aa & 1u) == 1u)) {
float _e11 = cov_1;
float _e12 = soft(p_12, a_6, b_4, c_8);
cov_1 = (_e11 * _e12);
} else {
bool _e14 = owns(p_12, a_6, b_4, c_8);
if (!(_e14)) {
return 0.0;
}
}
if (((aa & 2u) == 2u)) {
float _e21 = cov_1;
float _e22 = soft(p_12, b_4, c_8, a_6);
cov_1 = (_e21 * _e22);
} else {
bool _e24 = owns(p_12, b_4, c_8, a_6);
if (!(_e24)) {
return 0.0;
}
}
if (((aa & 4u) == 4u)) {
float _e31 = cov_1;
float _e32 = soft(p_12, c_8, a_6, b_4);
cov_1 = (_e31 * _e32);
} else {
bool _e34 = owns(p_12, c_8, a_6, b_4);
if (!(_e34)) {
return 0.0;
}
}
float _e37 = cov_1;
return _e37;
}
vec4 image_texel(ivec2 t_1, bool premultiplied, uint gamut, bool linear) {
bool local_70 = false;
bool local_71 = false;
bool local_72 = false;
float _e7 = _group_0_binding_0_fs.flags.x;
if ((_e7 > 0.5)) {
if ((gamut == 0u)) {
local_70 = !(linear);
} else {
local_70 = false;
}
bool _e16 = local_70;
if (_e16) {
float _e22 = _group_0_binding_0_fs.pad.x;
local_71 = (_e22 > 0.5);
} else {
local_71 = false;
}
bool _e26 = local_71;
if (_e26) {
vec4 e_4 = texelFetch(_group_0_binding_6_fs, t_1, 0);
if (!(premultiplied)) {
return vec4((e_4.xyz * e_4.w), e_4.w);
}
if ((e_4.w <= 0.0)) {
return vec4(0.0);
}
if ((e_4.w >= 1.0)) {
return e_4;
}
}
vec4 c_12 = texelFetch(_group_0_binding_2_fs, t_1, 0);
if ((c_12.w <= 0.0)) {
return vec4(0.0);
}
if (premultiplied) {
local_72 = (c_12.w < 1.0);
} else {
local_72 = false;
}
bool _e63 = local_72;
vec3 lin = (_e63 ? (c_12.xyz / vec3(c_12.w)) : c_12.xyz);
vec3 _e65 = p3_to_srgb_linear(lin);
vec3 _e69 = bt2020_to_srgb_linear(lin);
vec3 srgb_lin = ((gamut == 2u) ? _e69 : ((gamut == 1u) ? _e65 : lin));
vec3 _e73 = srgb_encode(srgb_lin);
return vec4((_e73 * c_12.w), c_12.w);
}
vec4 c_13 = texelFetch(_group_0_binding_2_fs, t_1, 0);
if (premultiplied) {
return c_13;
}
return vec4((c_13.xyz * c_13.w), c_13.w);
}
vec4 image_sample_clamped(vec2 uv_pos_1, ivec2 lo_1, ivec2 hi_1, bool plain) {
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
vec2 ring_arc(vec2 p_13, vec2 size, vec4 radii_4, float bw) {
float s = 0.0;
bool local_73 = false;
bool local_74 = false;
bool local_75 = false;
bool local_76 = false;
float h_2 = (bw * 0.5);
vec2 half_7 = (size * 0.5);
vec4 rc = max((min(abs(radii_4), vec4(min(half_7.x, half_7.y))) - vec4(h_2)), vec4(0.0));
vec4 e_5 = (rc + vec4(h_2));
vec4 arc = (rc * 1.5707964);
float s_tr = max((((size.x - bw) - rc.x) - rc.y), 0.0);
float s_right = (s_tr + arc.y);
float s_br = (s_right + max((((size.y - bw) - rc.y) - rc.z), 0.0));
float s_bottom = (s_br + arc.z);
float s_bl = (s_bottom + max((((size.x - bw) - rc.z) - rc.w), 0.0));
float s_left = (s_bl + arc.w);
float s_tl = (s_left + max((((size.y - bw) - rc.w) - rc.x), 0.0));
float top = (p_13.x - e_5.x);
float right = ((s_right + p_13.y) - e_5.y);
float bottom = (((s_bottom + size.x) - e_5.z) - p_13.x);
float left = (((s_left + size.y) - e_5.w) - p_13.y);
if ((p_13.x > half_7.x)) {
if ((p_13.y > half_7.y)) {
vec2 v_4 = (p_13 - (size - vec2(e_5.z)));
if ((v_4.x > 0.0)) {
local_73 = (v_4.y > 0.0);
} else {
local_73 = false;
}
bool _e103 = local_73;
if (_e103) {
s = (s_br + (atan(v_4.y, v_4.x) * rc.z));
} else {
s = (((size.x - p_13.x) < (size.y - p_13.y)) ? right : bottom);
}
} else {
vec2 v_5 = (p_13 - vec2((size.x - e_5.y), e_5.y));
if ((v_5.x > 0.0)) {
local_74 = (v_5.y < 0.0);
} else {
local_74 = false;
}
bool _e133 = local_74;
if (_e133) {
s = (s_tr + (atan(v_5.x, -(v_5.y)) * rc.y));
} else {
s = (((size.x - p_13.x) < p_13.y) ? right : top);
}
}
} else {
if ((p_13.y > half_7.y)) {
vec2 v_6 = (p_13 - vec2(e_5.w, (size.y - e_5.w)));
if ((v_6.x < 0.0)) {
local_75 = (v_6.y > 0.0);
} else {
local_75 = false;
}
bool _e165 = local_75;
if (_e165) {
s = (s_bl + (atan(-(v_6.x), v_6.y) * rc.w));
} else {
s = ((p_13.x < (size.y - p_13.y)) ? left : bottom);
}
} else {
vec2 v_7 = (p_13 - vec2(e_5.x));
if ((v_7.x < 0.0)) {
local_76 = (v_7.y < 0.0);
} else {
local_76 = false;
}
bool _e191 = local_76;
if (_e191) {
s = (s_tl + (atan(-(v_7.y), -(v_7.x)) * rc.x));
} else {
s = ((p_13.x < p_13.y) ? left : top);
}
}
}
float _e204 = s;
return vec2(_e204, (s_tl + arc.x));
}
float dash_cov(float s_1, float total, vec3 d_4) {
float nominal = (d_4.x + d_4.y);
float k_2 = (max(total, 0.001) / (max(floor(((total / nominal) + 0.5)), 1.0) * nominal));
float period = (nominal * k_2);
float dash = (d_4.x * k_2);
float a_8 = ((s_1 + (d_4.z * k_2)) - (dash * 0.5));
float m_2 = (a_8 - (period * floor(((a_8 / period) + 0.5))));
return clamp((((dash * 0.5) - abs(m_2)) + 0.5), 0.0, 1.0);
}
float deco_line_cov(vec2 local_77, vec2 size_1, float thickness, vec4 uv) {
bool local_78 = false;
bool local_79 = false;
float u = 0.0;
float y_2 = 0.0;
float t_2 = 0.0;
float best = 0.0;
if (!((thickness <= 0.0))) {
local_78 = (size_1.x <= 0.0);
} else {
local_78 = true;
}
bool _e13 = local_78;
if (!(_e13)) {
local_79 = (size_1.y <= 0.0);
} else {
local_79 = true;
}
bool _e21 = local_79;
if (_e21) {
return 0.0;
}
float hx_1 = clamp((min(size_1.x, (local_77.x + 0.5)) - max(0.0, (local_77.x - 0.5))), 0.0, 1.0);
if ((hx_1 <= 0.0)) {
return 0.0;
}
float period_1 = max(uv.x, 1.0);
float y_mid = (local_77.y - (size_1.y * 0.5));
float hw_1 = (thickness * 0.5);
float r_5 = max(hw_1, 0.5);
float weight_1 = min(thickness, 1.0);
if ((uv.w < 1.5)) {
float u_2 = (local_77.x + uv.z);
float dx = (u_2 - ((floor((u_2 / period_1)) + 0.5) * period_1));
float d_6 = (length(vec2(dx, y_mid)) - r_5);
return ((clamp((0.5 - d_6), 0.0, 1.0) * weight_1) * hx_1);
}
if ((uv.w < 2.5)) {
float dash_1 = clamp(uv.y, 0.0, period_1);
float hy = clamp((min(hw_1, (y_mid + 0.5)) - max(-(hw_1), (y_mid - 0.5))), 0.0, 1.0);
if ((dash_1 >= period_1)) {
return (hx_1 * hy);
}
float a_9 = ((local_77.x + uv.z) - (dash_1 * 0.5));
float m_3 = (a_9 - (period_1 * floor(((a_9 / period_1) + 0.5))));
float dh = (dash_1 * 0.5);
float cx = clamp((min(dh, (m_3 + 0.5)) - max(-(dh), (m_3 - 0.5))), 0.0, 1.0);
return ((cx * hx_1) * hy);
}
float amp = max(uv.y, 0.0);
float half_p = (period_1 * 0.5);
float quarter_p = (period_1 * 0.25);
float k_3 = (6.2831855 / period_1);
float x_6 = (local_77.x + uv.z);
u = (x_6 - (period_1 * floor((x_6 / period_1))));
y_2 = y_mid;
float _e140 = u;
if ((_e140 >= half_p)) {
float _e142 = u;
u = (_e142 - half_p);
float _e144 = y_2;
y_2 = -(_e144);
}
float _e146 = u;
if ((_e146 > quarter_p)) {
float _e148 = u;
u = (half_p - _e148);
}
float hm = (quarter_p * 0.5);
float _e154 = u;
float _e155 = u;
float _e157 = y_2;
float _e158 = y_2;
best = ((_e154 * _e155) + (_e157 * _e158));
float _e164 = y_2;
float dy1_ = ((amp * 0.70710677) - _e164);
float _e166 = u;
float _e168 = u;
float d1_ = (((hm - _e166) * (hm - _e168)) + (dy1_ * dy1_));
float _e173 = best;
if ((d1_ < _e173)) {
best = d1_;
t_2 = hm;
}
float _e175 = y_2;
float dy2_ = (amp - _e175);
float _e177 = u;
float _e179 = u;
float d2_ = (((quarter_p - _e177) * (quarter_p - _e179)) + (dy2_ * dy2_));
float _e184 = best;
if ((d2_ < _e184)) {
best = d2_;
t_2 = quarter_p;
}
float _e189 = y_2;
float dy3_ = ((-(amp) * 0.70710677) - _e189);
float _e192 = u;
float _e195 = u;
float d3_ = (((-(hm) - _e192) * (-(hm) - _e195)) + (dy3_ * dy3_));
float _e200 = best;
if ((d3_ < _e200)) {
t_2 = -(hm);
}
float _e203 = t_2;
float s0_ = sin((k_3 * _e203));
float _e206 = t_2;
float c0_ = cos((k_3 * _e206));
float _e210 = y_2;
float f0_ = ((amp * s0_) - _e210);
float fp0_ = ((amp * k_3) * c0_);
float _e214 = t_2;
float _e215 = t_2;
float _e216 = u;
t_2 = clamp((_e214 - (((_e215 - _e216) + (f0_ * fp0_)) / (1.0 + (fp0_ * fp0_)))), -(quarter_p), quarter_p);
float _e227 = t_2;
float s1_ = sin((k_3 * _e227));
float _e230 = t_2;
float c1_ = cos((k_3 * _e230));
float _e234 = y_2;
float f1_ = ((amp * s1_) - _e234);
float fp1_ = ((amp * k_3) * c1_);
float _e238 = t_2;
float _e239 = t_2;
float _e240 = u;
t_2 = clamp((_e238 - (((_e239 - _e240) + (f1_ * fp1_)) / (1.0 + (fp1_ * fp1_)))), -(quarter_p), quarter_p);
float _e251 = t_2;
float _e252 = u;
float _e254 = t_2;
float _e258 = y_2;
float dist = length(vec2((_e251 - _e252), ((amp * sin((k_3 * _e254))) - _e258)));
return ((clamp((0.5 - (dist - r_5)), 0.0, 1.0) * weight_1) * hx_1);
}
vec4 border_over(vec4 fill, vec4 edge_3, float d_5, float inner_d_1, float soft_1, float bw_1, float opacity, bool shrink) {
bool local_80 = false;
float cov_2 = clamp((0.5 - (d_5 / (soft_1 * 2.0))), 0.0, 1.0);
float ring = max((cov_2 - clamp((0.5 - (inner_d_1 / (soft_1 * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_3.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_80 = (hide > 0.999);
} else {
local_80 = false;
}
bool _e42 = local_80;
float under = clamp((0.5 - ((d_5 + (_e42 ? (bw_1 * 0.5) : 0.0)) / (soft_1 * 2.0))), 0.0, 1.0);
return ((edge_3 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
float box_cov(vec2 p_14, vec2 half_5, vec4 radii_5) {
float r_4 = 0.0;
r_4 = radii_5.x;
if ((p_14.x > 0.0)) {
r_4 = ((p_14.y > 0.0) ? radii_5.z : radii_5.y);
} else {
r_4 = ((p_14.y > 0.0) ? radii_5.w : radii_5.x);
}
float _e20 = r_4;
if ((_e20 == 0.0)) {
vec2 e_6 = clamp((min(half_5, (p_14 + vec2(0.5))) - max(-(half_5), (p_14 - vec2(0.5)))), vec2(0.0), vec2(1.0));
return (e_6.x * e_6.y);
}
float _e41 = sd_rounded(p_14, half_5, radii_5);
return clamp((0.5 - _e41), 0.0, 1.0);
}
vec4 layer_load(ivec2 t_3, bool clamp_unit) {
vec4 c_14 = texelFetch(_group_0_binding_2_fs, t_3, 0);
return (clamp_unit ? clamp(c_14, vec4(0.0), vec4(1.0)) : c_14);
}
vec4 layer_texel(ivec2 t_4, vec2 size_2, bool clamp_unit_1) {
bool local_81 = false;
if (!(any(lessThan(t_4, ivec2(0))))) {
local_81 = any(greaterThanEqual(t_4, ivec2(size_2)));
} else {
local_81 = true;
}
bool _e14 = local_81;
if (_e14) {
return vec4(0.0);
}
vec4 _e17 = layer_load(t_4, clamp_unit_1);
return _e17;
}
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_82 = false;
bool local_83 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_fs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_4 = true;
while(true) {
if (!loop_init_4) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_4 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn_1 = _group_0_binding_7_fs.nodes[_e26];
if (!(((sn_1.sp_meta & 3u) != 0u))) {
local_82 = ((((sn_1.fade.x | sn_1.fade.y) | sn_1.fade.z) | sn_1.fade.w) != 0u);
} else {
local_82 = true;
}
bool _e51 = local_82;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_fs.flags;
float _e59 = clip_alpha_stops(screen_win, sn_1.clip, sn_1.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn_1.clip.z > sn_1.clip.x)) {
local_83 = (sn_1.clip.w > sn_1.clip.y);
} else {
local_83 = false;
}
bool _e74 = local_83;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn_1.clip.xy), (sn_1.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn_1.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float fragment_kind(Out i_4) {
if (false) {
return PINNED_KIND;
}
return i_4.params.y;
}
void main() {
Out i_1 = Out(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8, _vs2fs_location9);
vec2 screen = vec2(0.0);
float spatial_a = 1.0;
vec2 p = vec2(0.0);
vec4 color = vec4(0.0);
bool local = false;
vec2 screen_1 = vec2(0.0);
float spatial_a_1 = 1.0;
vec4 col = vec4(0.0);
bool local_1 = false;
float d = 0.0;
bool local_2 = false;
bool local_3 = false;
float inner_d = 0.0;
bool local_4 = false;
bool local_5 = false;
float gd = 0.0;
bool local_6 = false;
float t = 0.0;
bool local_7 = false;
bool local_8 = false;
bool local_9 = false;
bool local_10 = false;
bool local_11 = false;
vec4 c = vec4(0.0);
bool local_12 = false;
bool local_13 = false;
vec2 uv_pos = vec2(0.0);
bool local_14 = false;
bool tapped = false;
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
bool local_26 = false;
float lit = 0.0;
float cov = 0.0;
bool local_27 = false;
bool local_28 = false;
bool local_29 = false;
bool local_30 = false;
bool local_31 = false;
bool local_32 = false;
bool local_33 = false;
bool local_34 = false;
bool local_35 = false;
bool local_36 = false;
bool local_37 = false;
bool local_38 = false;
float _e1 = fragment_kind(i_1);
if ((_e1 == 8.0)) {
vec4 _e7 = _group_0_binding_3_fs;
vec2 screen_win_1 = (i_1.pos.xy + _e7.xy);
screen = screen_win_1;
if ((i_1.spatial_id != 0u)) {
vec3 _e17 = eval_spatial(i_1.spatial_id, screen_win_1);
spatial_a = _e17.z;
float _e19 = spatial_a;
if (!((_e19 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen = (screen_win_1 - _e17.xy);
}
vec2 _e27 = screen;
p = (_e27 - i_1.rect.xy);
bool additive = (i_1.params.x == 1.0);
if ((i_1.border.y != 0.0)) {
vec2 _e41 = screen;
vec2 q_5 = (_e41 - i_1.border.zw);
float c_15 = cos(i_1.border.y);
float s_6 = sin(i_1.border.y);
p = ((i_1.border.zw + vec2(((c_15 * q_5.x) + (s_6 * q_5.y)), ((c_15 * q_5.y) - (s_6 * q_5.x)))) - i_1.rect.xy);
vec2 _e68 = p;
vec2 local_85 = (_e68 - vec2(0.5));
vec2 base = floor(local_85);
vec2 f_1 = (local_85 - base);
ivec2 t0_ = ivec2(base);
vec4 _e77 = layer_texel(t0_, i_1.rect.zw, additive);
vec4 _e84 = layer_texel((t0_ + ivec2(1, 0)), i_1.rect.zw, additive);
vec4 _e93 = layer_texel((t0_ + ivec2(0, 1)), i_1.rect.zw, additive);
vec4 _e100 = layer_texel((t0_ + ivec2(1, 1)), i_1.rect.zw, additive);
color = mix(mix(_e77, _e84, f_1.x), mix(_e93, _e100, f_1.x), f_1.y);
} else {
vec2 _e105 = p;
if (!(any(lessThan(_e105, vec2(0.0))))) {
vec2 _e113 = p;
local = any(greaterThanEqual(_e113, i_1.rect.zw));
} else {
local = true;
}
bool _e119 = local;
if (_e119) {
discard;
} else {
if ((i_1.uv.z > 0.0)) {
vec2 _e124 = p;
vec2 local_86 = (((_e124 * i_1.uv.zw) / i_1.rect.zw) - vec2(0.5));
ivec2 hi_5 = max((ivec2(i_1.uv.zw) - ivec2(1)), ivec2(0));
vec2 base_1 = floor(local_86);
vec2 f_2 = (local_86 - base_1);
ivec2 t0_1 = min(max(ivec2(base_1), ivec2(0)), hi_5);
ivec2 t1_ = min(max((ivec2(base_1) + ivec2(1, 1)), ivec2(0)), hi_5);
vec4 _e157 = layer_load(t0_1, additive);
vec4 _e161 = layer_load(ivec2(t1_.x, t0_1.y), additive);
vec4 _e167 = layer_load(ivec2(t0_1.x, t1_.y), additive);
vec4 _e168 = layer_load(t1_, additive);
color = mix(mix(_e157, _e161, f_2.x), mix(_e167, _e168, f_2.x), f_2.y);
} else {
vec2 _e173 = p;
vec4 _e176 = layer_load(ivec2(floor(_e173)), additive);
color = _e176;
}
}
}
vec4 _e177 = color;
vec2 _e181 = screen;
vec4 _e186 = _group_0_binding_0_fs.flags;
float _e188 = clip_alpha_stops(_e181, i_1.clip, i_1.fade, _e186.zw);
vec2 _e190 = screen;
float _e192 = hole_alpha(_e190, i_1.radii);
float _e194 = spatial_a;
_fs2p_location0 = ((((_e177 * i_1.fill.w) * _e188) * _e192) * _e194);
return;
}
float _e196 = fragment_kind(i_1);
if ((_e196 > 11.5)) {
discard;
}
vec4 _e202 = _group_0_binding_3_fs;
vec2 screen_win_2 = (i_1.pos.xy + _e202.xy);
screen_1 = screen_win_2;
if ((i_1.spatial_id != 0u)) {
vec3 _e212 = eval_spatial(i_1.spatial_id, screen_win_2);
spatial_a_1 = _e212.z;
float _e214 = spatial_a_1;
if (!((_e214 > 0.0))) {
_fs2p_location0 = vec4(0.0);
return;
}
screen_1 = (screen_win_2 - _e212.xy);
}
vec2 half_8 = (i_1.rect.zw * 0.5);
vec2 center_1 = (i_1.rect.xy + half_8);
if ((_e196 < 0.5)) {
if ((i_1.uv.z == 0.0)) {
local_1 = (i_1.uv.w < 0.0);
} else {
local_1 = false;
}
bool slanted = local_1;
if (slanted) {
vec2 _e247 = screen_1;
float _e252 = sd_slanted((_e247 - center_1), half_8, i_1.radii, i_1.uv.x);
d = _e252;
} else {
vec2 _e253 = screen_1;
float _e256 = sd_rounded((_e253 - center_1), half_8, i_1.radii);
d = _e256;
}
float soft_2 = max(i_1.params.z, 0.5);
float bw_2 = i_1.params.x;
if ((bw_2 > 0.0)) {
vec4 w_3 = i_1.uv;
if (!(slanted)) {
local_2 = (w_3.z >= 0.0);
} else {
local_2 = false;
}
bool _e273 = local_2;
if (_e273) {
local_3 = any(notEqual(w_3, vec4(0.0)));
} else {
local_3 = false;
}
bool sides = local_3;
float _e282 = d;
inner_d = (_e282 + bw_2);
if (sides) {
vec2 ih = max((half_8 - (vec2((w_3.y + w_3.w), (w_3.x + w_3.z)) * 0.5)), vec2(0.0));
vec2 ic = (center_1 + (vec2((w_3.w - w_3.y), (w_3.x - w_3.z)) * 0.5));
vec4 cut = vec4(max(w_3.x, w_3.w), max(w_3.x, w_3.y), max(w_3.z, w_3.y), max(w_3.z, w_3.w));
vec2 _e321 = screen_1;
float _e332 = sd_rounded((_e321 - ic), ih, (sign(i_1.radii) * max((abs(i_1.radii) - cut), vec4(0.0))));
inner_d = _e332;
}
float _e335 = d;
float _e336 = inner_d;
if (!(sides)) {
if (!(slanted)) {
local_5 = any(notEqual(i_1.radii, vec4(0.0)));
} else {
local_5 = true;
}
bool _e351 = local_5;
local_4 = _e351;
} else {
local_4 = false;
}
bool _e353 = local_4;
vec4 _e354 = border_over(i_1.fill, i_1.border, _e335, _e336, soft_2, bw_2, i_1.params.w, _e353);
col = _e354;
} else {
float _e356 = d;
col = (i_1.fill * clamp((0.5 - (_e356 / (soft_2 * 2.0))), 0.0, 1.0));
}
} else {
if ((_e196 < 1.5)) {
float sigma_3 = max(i_1.params.z, 0.01);
vec4 radii_6 = min(abs(((i_1.uv.z > 0.0) ? i_1.radii.xxxx : i_1.radii)), vec4(min(half_8.x, half_8.y)));
vec2 _e387 = screen_1;
float _e389 = shadow((_e387 - center_1), half_8, sigma_3, radii_6);
col = (i_1.fill * _e389);
if ((i_1.uv.z > 0.0)) {
vec2 hole = (i_1.uv.zw * 0.5);
vec4 _e399 = col;
vec2 _e400 = screen_1;
float _e411 = sd_rounded((_e400 - ((i_1.rect.xy + i_1.uv.xy) + hole)), hole, vec4(i_1.radii.w));
col = (_e399 * clamp((0.5 + _e411), 0.0, 1.0));
}
} else {
if ((_e196 > 6.5)) {
vec2 _e420 = screen_1;
float _e423 = sd_rounded((_e420 - center_1), half_8, i_1.radii);
if ((_e196 > 10.5)) {
gd = _e423;
if ((i_1.uv.z == 0.0)) {
local_6 = (i_1.uv.w != 0.0);
} else {
local_6 = false;
}
bool _e438 = local_6;
if (_e438) {
vec2 _e439 = screen_1;
float _e444 = sd_slanted((_e439 - center_1), half_8, i_1.radii, i_1.uv.w);
gd = _e444;
}
float soft_3 = max(i_1.params.z, 0.5);
float _e449 = gd;
float cov_3 = clamp((0.5 - (_e449 / (soft_3 * 2.0))), 0.0, 1.0);
float t0_raw = i_1.params.x;
float t1_raw = i_1.params.w;
bool lower_open = (t0_raw >= 1.5);
bool upper_open = (t1_raw >= 1.5);
float t0_2 = (lower_open ? (t0_raw - 2.0) : t0_raw);
float t1_1 = (upper_open ? (t1_raw - 2.0) : t1_raw);
if ((i_1.uv.z > 0.0)) {
vec2 _e477 = screen_1;
t = length((((_e477 - i_1.rect.xy) - i_1.uv.xy) / i_1.uv.zw));
} else {
if ((i_1.uv.z < 0.0)) {
vec2 _e492 = screen_1;
vec2 q_6 = ((_e492 - i_1.rect.xy) - i_1.uv.xy);
float horiz = ((q_6.x < 0.0) ? -1.5707964 : 1.5707964);
float raw_a = ((q_6.y == 0.0) ? ((q_6.x == 0.0) ? 0.0 : horiz) : atan(q_6.x, -(q_6.y)));
float a_10 = (raw_a - i_1.uv.w);
float turn = (a_10 * 0.15915494);
t = (turn - floor(turn));
} else {
vec2 _e525 = screen_1;
t = (0.5 + dot((_e525 - center_1), i_1.uv.xy));
}
}
if (lower_open) {
float _e534 = t;
local_7 = (_e534 < t0_2);
} else {
local_7 = false;
}
bool _e537 = local_7;
if (!(_e537)) {
if (upper_open) {
float _e543 = t;
local_9 = (_e543 >= t1_1);
} else {
local_9 = false;
}
bool _e546 = local_9;
local_8 = _e546;
} else {
local_8 = true;
}
bool _e548 = local_8;
if (_e548) {
col = vec4(0.0);
} else {
float _e551 = t;
float _e558 = t;
float u_3 = ((t1_1 <= (t0_2 + 1e-6)) ? ((_e558 >= t0_2) ? 1.0 : 0.0) : clamp(((_e551 - t0_2) / (t1_1 - t0_2)), 0.0, 1.0));
col = (mix(i_1.fill, i_1.border, u_3) * cov_3);
}
} else {
if ((_e196 > 9.5)) {
if ((i_1.uv.w > 0.5)) {
vec2 _e578 = screen_1;
float _e587 = deco_line_cov((_e578 - i_1.rect.xy), i_1.rect.zw, i_1.params.x, i_1.uv);
col = (i_1.fill * _e587);
} else {
float soft_4 = max(i_1.params.z, 0.5);
float bw_3 = i_1.params.x;
float ring_1 = (clamp((0.5 - (_e423 / (soft_4 * 2.0))), 0.0, 1.0) - clamp((0.5 - ((_e423 + bw_3) / (soft_4 * 2.0))), 0.0, 1.0));
float _e614 = screen_1.y;
float t_7 = clamp(((_e614 - i_1.rect.y) / max(i_1.rect.w, 1.0)), 0.0, 1.0);
vec2 _e626 = screen_1;
vec2 _e633 = ring_arc((_e626 - i_1.rect.xy), i_1.rect.zw, i_1.radii, bw_3);
float _e641 = dash_cov(_e633.x, _e633.y, i_1.uv.xyz);
col = (mix(i_1.fill, i_1.border, t_7) * (ring_1 * _e641));
}
} else {
uint flags = uint((max(i_1.params.z, 0.0) + 0.5));
bool premultiplied_1 = ((flags & 1u) != 0u);
bool tinted = ((flags & 2u) != 0u);
bool nearest = ((flags & 4u) != 0u);
bool display_p3_ = ((flags & 8u) != 0u);
bool linear_1 = ((flags & 16u) != 0u);
bool bt2020_ = ((flags & 32u) != 0u);
bool invert = ((flags & 64u) != 0u);
bool opaque = ((flags & 128u) != 0u);
uint gamut_1 = (bt2020_ ? 2u : (display_p3_ ? 1u : 0u));
float _e691 = _group_0_binding_0_fs.flags.x;
bool srgb_blend = (_e691 > 0.5);
if (!(tinted)) {
if (premultiplied_1) {
local_11 = !(srgb_blend);
} else {
local_11 = false;
}
bool _e701 = local_11;
local_10 = _e701;
} else {
local_10 = true;
}
bool hw_bilinear = local_10;
uint wrap = uint((max(i_1.params.w, 0.0) + 0.5));
ivec2 lo_5 = ivec2(i_1.uv.xy);
ivec2 hi_6 = max(((lo_5 + ivec2(i_1.uv.zw)) - ivec2(1)), lo_5);
if (!((wrap <= 1u))) {
if ((i_1.border.z > 0.0)) {
local_13 = (i_1.border.w > 0.0);
} else {
local_13 = false;
}
bool _e739 = local_13;
local_12 = _e739;
} else {
local_12 = true;
}
bool _e741 = local_12;
if (_e741) {
ivec2 dim = ((hi_6 - lo_5) + ivec2(1));
if ((wrap <= 1u)) {
vec2 _e749 = screen_1;
uv_pos = (((_e749 - i_1.rect.xy) * i_1.uv.zw) / i_1.rect.zw);
} else {
vec2 _e759 = screen_1;
uv_pos = (((_e759 - i_1.border.xy) * i_1.uv.zw) / i_1.border.zw);
if ((wrap == 2u)) {
vec2 _e771 = uv_pos;
uv_pos = clamp(_e771, vec2(-1.0), (vec2(dim) + vec2(1.0)));
} else {
vec2 period_2 = (vec2(dim) * ((wrap == 4u) ? 2.0 : 1.0));
float _e787 = uv_pos.x;
if ((abs(_e787) > 1048576.0)) {
float _e793 = uv_pos.x;
float _e796 = uv_pos.x;
uv_pos.x = (_e793 - (period_2.x * floor((_e796 / period_2.x))));
}
float _e803 = uv_pos.y;
if ((abs(_e803) > 1048576.0)) {
float _e809 = uv_pos.y;
float _e812 = uv_pos.y;
uv_pos.y = (_e809 - (period_2.y * floor((_e812 / period_2.y))));
}
}
}
if (nearest) {
vec2 _e818 = uv_pos;
ivec2 b_5 = ivec2(floor(_e818));
int _e823 = wrap_texel(b_5.x, dim.x, wrap);
int _e826 = wrap_texel(b_5.y, dim.y, wrap);
ivec2 t_8 = (lo_5 + ivec2(_e823, _e826));
vec4 _e829 = image_texel(t_8, premultiplied_1, gamut_1, linear_1);
c = _e829;
} else {
if ((wrap < 3u)) {
local_14 = hw_bilinear;
} else {
local_14 = false;
}
bool _e835 = local_14;
if (_e835) {
vec2 _e836 = uv_pos;
vec4 _e838 = image_sample_clamped(_e836, lo_5, hi_6, false);
c = _e838;
} else {
if ((wrap < 3u)) {
local_15 = srgb_blend;
} else {
local_15 = false;
}
bool _e846 = local_15;
if (_e846) {
local_16 = (gamut_1 == 0u);
} else {
local_16 = false;
}
bool _e852 = local_16;
if (_e852) {
local_17 = !(linear_1);
} else {
local_17 = false;
}
bool _e857 = local_17;
if (_e857) {
float _e863 = _group_0_binding_0_fs.pad.x;
local_18 = (_e863 > 0.5);
} else {
local_18 = false;
}
bool _e867 = local_18;
if (_e867) {
if (!(opaque)) {
local_20 = !(premultiplied_1);
} else {
local_20 = true;
}
bool _e875 = local_20;
local_19 = _e875;
} else {
local_19 = false;
}
bool _e877 = local_19;
if (_e877) {
vec2 _e878 = uv_pos;
vec4 _e880 = image_sample_clamped(_e878, lo_5, hi_6, true);
c = _e880;
if (!(opaque)) {
float _e885 = c.w;
local_21 = (_e885 >= 1.0);
} else {
local_21 = true;
}
bool _e889 = local_21;
tapped = _e889;
}
bool _e890 = tapped;
if (!(_e890)) {
vec2 _e892 = uv_pos;
vec2 local_87 = (_e892 - vec2(0.5));
vec2 base_2 = floor(local_87);
vec2 f_3 = (local_87 - base_2);
ivec2 b_6 = ivec2(base_2);
int _e902 = wrap_texel(b_6.x, dim.x, wrap);
int tx0_ = (lo_5.x + _e902);
int _e907 = wrap_texel(b_6.y, dim.y, wrap);
int ty0_ = (lo_5.y + _e907);
int _e914 = wrap_texel((b_6.x + 1), dim.x, wrap);
int tx1_ = (lo_5.x + _e914);
int _e921 = wrap_texel((b_6.y + 1), dim.y, wrap);
int ty1_ = (lo_5.y + _e921);
vec4 _e924 = image_texel(ivec2(tx0_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e926 = image_texel(ivec2(tx1_, ty0_), premultiplied_1, gamut_1, linear_1);
vec4 _e930 = image_texel(ivec2(tx0_, ty1_), premultiplied_1, gamut_1, linear_1);
vec4 _e932 = image_texel(ivec2(tx1_, ty1_), premultiplied_1, gamut_1, linear_1);
c = mix(mix(_e924, _e926, f_3.x), mix(_e930, _e932, f_3.x), f_3.y);
}
}
}
} else {
c = vec4(0.0);
}
if ((gamut_1 != 0u)) {
local_22 = !(tinted);
} else {
local_22 = false;
}
bool _e945 = local_22;
if (_e945) {
local_23 = !(srgb_blend);
} else {
local_23 = false;
}
bool _e950 = local_23;
if (_e950) {
vec4 _e951 = c;
vec3 _e953 = p3_to_srgb_linear(_e951.xyz);
vec4 _e954 = c;
vec3 _e956 = bt2020_to_srgb_linear(_e954.xyz);
float _e961 = c.w;
c = vec4(((gamut_1 == 2u) ? _e956 : _e953), _e961);
}
if (invert) {
local_24 = !(tinted);
} else {
local_24 = false;
}
bool _e967 = local_24;
if (_e967) {
if (srgb_blend) {
float _e969 = c.w;
vec4 _e971 = c;
float _e978 = c.w;
c = vec4(max((vec3(_e969) - _e971.xyz), vec3(0.0)), _e978);
} else {
float _e981 = c.w;
if ((_e981 > 0.0)) {
vec4 _e984 = c;
float _e987 = c.w;
vec3 straight = clamp((_e984.xyz / vec3(_e987)), vec3(0.0), vec3(1.0));
vec3 _e997 = srgb_encode(straight);
vec3 inv_srgb = (vec3(1.0) - _e997);
vec3 inv_lin = mix(pow(((inv_srgb + vec3(0.055)) / vec3(1.055)), vec3(2.4)), (inv_srgb / vec3(12.92)), lessThanEqual(inv_srgb, vec3(0.04045)));
float _e1016 = c.w;
float _e1019 = c.w;
c = vec4((inv_lin * _e1016), _e1019);
}
}
}
float cov_4 = clamp((0.5 - _e423), 0.0, 1.0);
if (tinted) {
float _e1028 = c.w;
col = (i_1.fill * (_e1028 * cov_4));
} else {
vec4 _e1031 = c;
col = (_e1031 * (i_1.fill.w * cov_4));
}
}
}
} else {
if ((_e196 > 4.5)) {
local_25 = (_e196 < 5.5);
} else {
local_25 = false;
}
bool _e1043 = local_25;
if (_e1043) {
vec2 _e1045 = screen_1;
float _e1056 = segment(_e1045, i_1.radii.xy, i_1.radii.zw, i_1.params.x, (i_1.params.z > 0.5));
col = (i_1.fill * _e1056);
} else {
if ((_e196 > 5.5)) {
local_26 = (_e196 < 6.5);
} else {
local_26 = false;
}
bool _e1065 = local_26;
if (_e1065) {
vec2 _e1067 = screen_1;
float _e1079 = triangle(_e1067, i_1.radii.xy, i_1.radii.zw, i_1.uv.xy, uint((i_1.params.x + 0.5)));
col = (i_1.fill * _e1079);
} else {
if ((_e196 > 2.5)) {
if ((_e196 < 3.5)) {
float spread = i_1.params.x;
vec2 ih_1 = max((half_8 - vec2(spread)), vec2(0.0));
vec2 _e1092 = screen_1;
vec2 q_7 = ((_e1092 - center_1) - i_1.uv.xy);
if ((i_1.params.z < 0.3)) {
float _e1112 = box_cov(q_7, ih_1, (sign(i_1.radii) * max((abs(i_1.radii) - vec4(spread)), vec4(0.0))));
lit = _e1112;
} else {
vec4 radii_7 = max(min((abs(i_1.radii) - vec4(spread)), vec4(min(ih_1.x, ih_1.y))), vec4(0.0));
float _e1127 = shadow(q_7, ih_1, i_1.params.z, radii_7);
lit = _e1127;
}
vec2 _e1129 = screen_1;
float _e1132 = box_cov((_e1129 - center_1), half_8, i_1.radii);
float _e1134 = lit;
col = ((i_1.fill * _e1132) * (1.0 - clamp(_e1134, 0.0, 1.0)));
} else {
vec2 _e1141 = screen_1;
float _e1144 = sd_rounded((_e1141 - center_1), half_8, i_1.radii);
float _e1146 = screen_1.y;
float t_9 = clamp(((_e1146 - i_1.rect.y) / max(i_1.rect.w, 1.0)), 0.0, 1.0);
float soft_5 = max(i_1.params.z, 0.5);
float bw_4 = i_1.params.x;
if ((bw_4 > 0.0)) {
vec4 _e1178 = border_over(i_1.fill, mix(i_1.border, i_1.uv, t_9), _e1144, (_e1144 + bw_4), soft_5, bw_4, i_1.params.w, any(notEqual(i_1.radii, vec4(0.0))));
col = _e1178;
} else {
col = (mix(i_1.fill, i_1.uv, t_9) * clamp((0.5 - (_e1144 / (soft_5 * 2.0))), 0.0, 1.0));
}
}
} else {
bool rotated = (i_1.params.x != 0.0);
if (!((i_1.uv.z > 0.0))) {
local_27 = rotated;
} else {
local_27 = true;
}
bool _e1204 = local_27;
if (_e1204) {
vec2 _e1205 = screen_1;
vec2 p_17 = (rotated ? i_1.p : _e1205);
vec2 span_1 = ((i_1.uv.z > 0.0) ? i_1.uv.zw : i_1.rect.zw);
vec2 local_88 = ((((p_17 - i_1.rect.xy) * span_1) / i_1.rect.zw) - vec2(0.5));
ivec2 uv_1 = ivec2((i_1.uv.xy + floor(local_88)));
vec2 f_4 = fract(local_88);
vec4 _e1235 = texelFetch(_group_0_binding_1_fs, uv_1, 0);
vec4 _e1243 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(1, 0)), 0);
vec4 _e1253 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(0, 1)), 0);
vec4 _e1261 = texelFetch(_group_0_binding_1_fs, (uv_1 + ivec2(1, 1)), 0);
cov = mix(mix(_e1235.x, _e1243.x, f_4.x), mix(_e1253.x, _e1261.x, f_4.x), f_4.y);
} else {
vec2 _e1269 = screen_1;
ivec2 texel = ivec2((i_1.uv.xy + floor((_e1269 - i_1.rect.xy))));
vec4 _e1278 = texelFetch(_group_0_binding_1_fs, texel, 0);
cov = _e1278.x;
}
if ((i_1.params.w < 0.0)) {
float _e1284 = cov;
col = vec4((roundEven((_e1284 * 255.0)) / 255.0));
} else {
float _e1292 = cov;
col = (i_1.fill * pow(_e1292, i_1.params.w));
}
}
}
}
}
}
}
vec4 _e1297 = col;
vec2 _e1298 = screen_1;
vec4 _e1303 = _group_0_binding_0_fs.flags;
float _e1305 = clip_alpha_stops(_e1298, i_1.clip, i_1.fade, _e1303.zw);
float _e1307 = spatial_a_1;
vec4 source = ((_e1297 * _e1305) * _e1307);
if ((_e196 == 0.0)) {
local_28 = (i_1.params.x == 0.0);
} else {
local_28 = false;
}
bool _e1318 = local_28;
if (_e1318) {
local_29 = (i_1.fill.w > 0.0);
} else {
local_29 = false;
}
bool _e1326 = local_29;
if (_e1326) {
local_30 = (i_1.fill.w < 1.0);
} else {
local_30 = false;
}
bool flat_fill = local_30;
if ((_e196 == 2.0)) {
local_31 = (i_1.radii.w == 0.0);
} else {
local_31 = false;
}
bool _e1344 = local_31;
if (_e1344) {
local_32 = (i_1.radii.x == 0.0);
} else {
local_32 = false;
}
bool _e1352 = local_32;
if (_e1352) {
local_33 = (i_1.params.x == 0.0);
} else {
local_33 = false;
}
bool _e1360 = local_33;
if (_e1360) {
local_34 = (i_1.uv.z == 0.0);
} else {
local_34 = false;
}
bool _e1368 = local_34;
if (_e1368) {
local_35 = (i_1.params.w >= 0.0);
} else {
local_35 = false;
}
bool gray_mask = local_35;
float _e1380 = _group_0_binding_0_fs.flags.y;
if ((_e1380 > 0.5)) {
float _e1387 = _group_0_binding_3_fs.z;
local_36 = (_e1387 == 0.0);
} else {
local_36 = false;
}
bool _e1391 = local_36;
if (_e1391) {
if (!(flat_fill)) {
local_38 = gray_mask;
} else {
local_38 = true;
}
bool _e1398 = local_38;
local_37 = _e1398;
} else {
local_37 = false;
}
bool _e1400 = local_37;
if (_e1400) {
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
uvec4 fade;
};
struct Out {
vec4 pos;
vec2 p;
vec4 rect;
vec4 radii;
vec4 fill;
vec4 border;
vec4 params;
vec4 uv;
vec4 clip;
uvec4 fade;
uint spatial_id;
};
const float CONTINUOUS_K = 1.5286648;
const float SHADOW_INSIDE = 0.99863124;
const float PINNED_KIND = -1.0;
layout(std140) uniform Globals_block_0Vertex { Globals _group_0_binding_0_vs; };
layout(std140) uniform type_3_block_1Vertex { vec4 _group_0_binding_3_vs; };
layout(std140) uniform SpatialTable_block_2Vertex { SpatialTable _group_0_binding_7_vs; };
layout(location = 0) in vec4 _p2vs_location0;
layout(location = 1) in vec4 _p2vs_location1;
layout(location = 2) in vec4 _p2vs_location2;
layout(location = 3) in vec4 _p2vs_location3;
layout(location = 4) in vec4 _p2vs_location4;
layout(location = 5) in vec4 _p2vs_location5;
layout(location = 6) in vec4 _p2vs_location6;
layout(location = 7) in uvec4 _p2vs_location7;
smooth out vec2 _vs2fs_location0;
flat out vec4 _vs2fs_location1;
flat out vec4 _vs2fs_location2;
flat out vec4 _vs2fs_location3;
flat out vec4 _vs2fs_location4;
flat out vec4 _vs2fs_location5;
flat out vec4 _vs2fs_location6;
flat out vec4 _vs2fs_location7;
flat out uvec4 _vs2fs_location8;
flat out uint _vs2fs_location9;
float sd_continuous(vec2 p_1, vec2 half_, float r) {
bool local_39 = false;
float e = (CONTINUOUS_K * r);
vec2 q = (half_ - abs(p_1));
vec2 v_1 = (vec2(e) - q);
if (!((v_1.x <= 0.0))) {
local_39 = (v_1.y <= 0.0);
} else {
local_39 = true;
}
bool _e19 = local_39;
if (_e19) {
return max(-(q.x), -(q.y));
}
float u_1 = ((atan(v_1.y, v_1.x) * 1.2732395) - 1.0);
float u2_ = (u_1 * u_1);
return (length(v_1) - (e * (1.1460229 + (u2_ * (-0.37573162 + (u2_ * (0.30796608 - (0.07724354 * u2_))))))));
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
bool local_40 = false;
if (!((slant == 0.0))) {
local_40 = (half_2.y <= 0.0);
} else {
local_40 = true;
}
bool _e13 = local_40;
if (_e13) {
float _e14 = sd_rounded(p_3, half_2, radii_1);
return _e14;
}
float max_t = (half_2.x / half_2.y);
float t_5 = clamp(slant, -(max_t), max_t);
float hx = max((half_2.x - (abs(t_5) * half_2.y)), 0.0);
float c_9 = inversesqrt((1.0 + (t_5 * t_5)));
float _e41 = sd_rounded(vec2(((p_3.x + (t_5 * p_3.y)) * c_9), p_3.y), vec2((hx * c_9), half_2.y), radii_1);
return _e41;
}
float ramp(float d_1, float fade) {
if ((fade == 0.0)) {
return clamp((d_1 + 0.5), 0.0, 1.0);
}
float x_4 = clamp((d_1 / abs(fade)), 0.0, 1.0);
if ((fade < 0.0)) {
return x_4;
}
return ((x_4 * x_4) * (3.0 - (2.0 * x_4)));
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
float x_5 = (d_2 / w_1);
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
if ((x_5 <= nx)) {
float _e32 = px;
float span = (nx - _e32);
if ((span > 1e-6)) {
float _e36 = py;
float _e37 = px;
return mix(_e36, ny, ((x_5 - _e37) / span));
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
float clip_alpha_stops(vec2 p_4, vec4 c_1, uvec4 packed_1, vec2 stops) {
bool local_41 = false;
vec4 f = vec4(0.0);
float alpha = 1.0;
uint edge = 0u;
float a = 0.0;
uint edge_1 = 0u;
float a_1 = 0.0;
float r_2 = 0.0;
if ((c_1.z > c_1.x)) {
local_41 = (c_1.w > c_1.y);
} else {
local_41 = false;
}
bool _e13 = local_41;
if (!(_e13)) {
return 0.0;
}
if (((packed_1.x | packed_1.y) != 0u)) {
vec2 _e25 = unpack_f16x2_(packed_1.x);
vec2 _e27 = unpack_f16x2_(packed_1.y);
f = vec4(_e25, _e27);
}
vec4 hard = vec4((p_4 - c_1.xy), (c_1.zw - p_4));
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
vec2 half_6 = ((c_1.zw - c_1.xy) * 0.5);
float _e240 = alpha;
vec4 _e245 = unpack_clip_radii(packed_1.w);
float _e246 = sd_rounded(((p_4 - c_1.xy) - half_6), half_6, _e245);
alpha = (_e240 * clamp((0.5 - _e246), 0.0, 1.0));
}
float _e253 = alpha;
return _e253;
}
float clip_alpha(vec2 p_5, vec4 c_2, uvec4 packed_2) {
float _e5 = clip_alpha_stops(p_5, c_2, packed_2, vec2(0.0));
return _e5;
}
vec3 srgb_encode(vec3 x) {
vec3 v_2 = clamp(x, vec3(0.0), vec3(1.0));
return mix(((1.055 * pow(v_2, vec3(0.41666666))) - vec3(0.055)), (v_2 * 12.92), lessThanEqual(v_2, vec3(0.0031308)));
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
int p_15 = (2 * n);
m_1 = (k_1 % p_15);
int _e19 = m_1;
if ((_e19 < 0)) {
int _e22 = m_1;
m_1 = (_e22 + p_15);
}
int _e24 = m_1;
if ((_e24 >= n)) {
int _e28 = m_1;
return ((p_15 - 1) - _e28);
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
Out base_vs(In i_2) {
bool local_42 = false;
bool local_43 = false;
float grow = 0.0;
bool local_44 = false;
bool local_45 = false;
bool local_46 = false;
bool local_47 = false;
vec2 lo = vec2(0.0);
vec2 hi = vec2(0.0);
bool local_48 = false;
bool local_49 = false;
bool local_50 = false;
bool local_51 = false;
bool local_52 = false;
bool local_53 = false;
bool local_54 = false;
bool local_55 = false;
bool local_56 = false;
bool local_57 = false;
vec2 sp_off = vec2(0.0);
bool local_58 = false;
bool local_59 = false;
bool local_60 = false;
bool local_61 = false;
vec2 screen_2 = vec2(0.0);
bool local_62 = false;
bool local_63 = false;
bool local_64 = false;
bool local_65 = false;
Out o = Out(vec4(0.0), vec2(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0), uvec4(0u), 0u);
vec2 corner = vec2(float((i_2.vi & 1u)), float((i_2.vi >> 1u)));
uint pb = floatBitsToUint(i_2.params.y);
if (((pb & 4293918720u) == 1260388352u)) {
local_42 = ((pb & 1048560u) != 0u);
} else {
local_42 = false;
}
bool has_sp = local_42;
uint raw_sid = ((pb >> 4u) & 65535u);
if (has_sp) {
local_43 = (raw_sid < 256u);
} else {
local_43 = false;
}
bool _e35 = local_43;
uint sid_1 = (_e35 ? raw_sid : 0u);
float kind = (has_sp ? float((pb & 15u)) : i_2.params.y);
grow = (1.0 + (i_2.params.z * 2.0));
if ((kind > 0.5)) {
local_44 = (kind < 1.5);
} else {
local_44 = false;
}
bool _e57 = local_44;
if (_e57) {
grow = ((i_2.params.z * 3.0) + 1.0);
} else {
if ((kind > 1.5)) {
local_45 = (kind < 2.5);
} else {
local_45 = false;
}
bool _e71 = local_45;
if (_e71) {
grow = 0.0;
} else {
if ((kind > 2.5)) {
local_46 = (kind < 3.5);
} else {
local_46 = false;
}
bool _e80 = local_46;
if (_e80) {
grow = 1.0;
} else {
if ((kind > 4.5)) {
local_47 = (kind < 9.5);
} else {
local_47 = false;
}
bool _e89 = local_47;
if (_e89) {
grow = 1.0;
}
}
}
}
float _e93 = grow;
lo = (i_2.rect.xy - vec2(_e93));
float _e99 = grow;
vec2 size_3 = ((kind > 11.5) ? vec2(0.0) : (i_2.rect.zw + vec2((2.0 * _e99))));
vec2 _e109 = lo;
hi = (_e109 + size_3);
if ((kind < 1.5)) {
local_48 = (i_2.uv.z < 0.0);
} else {
local_48 = false;
}
bool _e121 = local_48;
if (_e121) {
vec2 _e122 = lo;
lo = max(_e122, (i_2.rect.xy + i_2.uv.xy));
vec2 _e129 = hi;
vec2 _e140 = lo;
hi = max(min(_e129, (i_2.rect.xy + vec2(-(i_2.uv.z), i_2.uv.w))), _e140);
}
if ((kind > 1.5)) {
local_49 = (kind < 2.5);
} else {
local_49 = false;
}
bool _e149 = local_49;
if (_e149) {
local_50 = (i_2.params.x != 0.0);
} else {
local_50 = false;
}
bool _e157 = local_50;
if (!(_e157)) {
if ((kind > 7.5)) {
local_52 = (kind < 8.5);
} else {
local_52 = false;
}
bool _e168 = local_52;
if (_e168) {
local_53 = (i_2.border.y != 0.0);
} else {
local_53 = false;
}
bool _e176 = local_53;
local_51 = _e176;
} else {
local_51 = true;
}
bool rotated_quad = local_51;
bool clip_finite = all(lessThan((floatBitsToUint(i_2.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e188 = lo;
vec2 _e189 = hi;
bool quad_finite = all(lessThan((floatBitsToUint(vec4(_e188, _e189)) & uvec4(2139095040u)), uvec4(2139095040u)));
if (!(rotated_quad)) {
local_54 = clip_finite;
} else {
local_54 = false;
}
bool _e203 = local_54;
if (_e203) {
local_55 = quad_finite;
} else {
local_55 = false;
}
bool _e207 = local_55;
if (_e207) {
if (!((i_2.clip.z <= i_2.clip.x))) {
local_56 = (i_2.clip.w <= i_2.clip.y);
} else {
local_56 = true;
}
bool _e222 = local_56;
if (_e222) {
vec2 _e223 = lo;
hi = _e223;
} else {
vec2 _e224 = lo;
lo = max(_e224, (i_2.clip.xy - vec2(1.0)));
vec2 _e231 = hi;
hi = min(_e231, (i_2.clip.zw + vec2(1.0)));
float _e239 = hi.x;
float _e241 = lo.x;
if (!((_e239 <= _e241))) {
float _e247 = hi.y;
float _e249 = lo.y;
local_57 = (_e247 <= _e249);
} else {
local_57 = true;
}
bool _e252 = local_57;
if (_e252) {
vec2 _e253 = lo;
hi = _e253;
}
}
}
if ((sid_1 != 0u)) {
SpatialNode sn = _group_0_binding_7_vs.nodes[sid_1];
sp_off = sn.offset;
if (!((sn.opacity > 0.0))) {
vec2 _e268 = lo;
hi = _e268;
} else {
if (!(rotated_quad)) {
local_58 = quad_finite;
} else {
local_58 = false;
}
bool _e273 = local_58;
if (_e273) {
bool sn_clip_finite = all(lessThan((floatBitsToUint(sn.clip) & uvec4(2139095040u)), uvec4(1895825408u)));
vec2 _e283 = sp_off;
bool sp_off_finite = all(lessThan((floatBitsToUint(_e283) & uvec2(2139095040u)), uvec2(1895825408u)));
if (sn_clip_finite) {
local_59 = sp_off_finite;
} else {
local_59 = false;
}
bool _e295 = local_59;
if (_e295) {
if (!((sn.clip.z <= sn.clip.x))) {
local_60 = (sn.clip.w <= sn.clip.y);
} else {
local_60 = true;
}
bool _e310 = local_60;
if (_e310) {
vec2 _e311 = lo;
hi = _e311;
} else {
vec2 _e312 = lo;
vec2 _e315 = sp_off;
lo = max(_e312, ((sn.clip.xy - _e315) - vec2(1.0)));
vec2 _e321 = hi;
vec2 _e324 = sp_off;
hi = min(_e321, ((sn.clip.zw - _e324) + vec2(1.0)));
float _e331 = hi.x;
float _e333 = lo.x;
if (!((_e331 <= _e333))) {
float _e339 = hi.y;
float _e341 = lo.y;
local_61 = (_e339 <= _e341);
} else {
local_61 = true;
}
bool _e344 = local_61;
if (_e344) {
vec2 _e345 = lo;
hi = _e345;
}
}
}
}
}
}
vec2 _e346 = lo;
vec2 _e347 = hi;
vec2 p_16 = mix(_e346, _e347, greaterThan(corner, vec2(0.5)));
screen_2 = p_16;
if ((kind > 1.5)) {
local_62 = (kind < 2.5);
} else {
local_62 = false;
}
bool _e360 = local_62;
if (_e360) {
local_63 = (i_2.params.x != 0.0);
} else {
local_63 = false;
}
bool _e368 = local_63;
if (_e368) {
vec2 center = (i_2.rect.xy + (i_2.rect.zw * 0.5));
vec2 q_2 = (p_16 - center);
float c_10 = cos(i_2.params.x);
float s_2 = sin(i_2.params.x);
screen_2 = (center + vec2(((c_10 * q_2.x) - (s_2 * q_2.y)), ((s_2 * q_2.x) + (c_10 * q_2.y))));
}
if ((kind > 7.5)) {
local_64 = (kind < 8.5);
} else {
local_64 = false;
}
bool _e402 = local_64;
if (_e402) {
local_65 = (i_2.border.y != 0.0);
} else {
local_65 = false;
}
bool _e410 = local_65;
if (_e410) {
vec2 q_3 = (p_16 - i_2.border.zw);
float c_11 = cos(i_2.border.y);
float s_3 = sin(i_2.border.y);
screen_2 = (i_2.border.zw + vec2(((c_11 * q_3.x) - (s_3 * q_3.y)), ((s_3 * q_3.x) + (c_11 * q_3.y))));
}
if ((sid_1 != 0u)) {
vec2 _e436 = screen_2;
vec2 _e437 = sp_off;
screen_2 = (_e436 + _e437);
}
vec2 _e442 = _group_0_binding_0_vs.viewport;
vec4 _e444 = _group_0_binding_3_vs;
float _e448 = _group_0_binding_3_vs.z;
vec2 size_px = ((_e448 > 0.0) ? _e444.zw : _e442);
vec2 _e452 = screen_2;
vec4 _e454 = _group_0_binding_3_vs;
vec2 local_84 = (_e452 - _e454.xy);
o.pos = vec4((((local_84.x / size_px.x) * 2.0) - 1.0), (1.0 - ((local_84.y / size_px.y) * 2.0)), 0.0, 1.0);
o.p = p_16;
o.rect = i_2.rect;
o.radii = i_2.radii;
o.fill = i_2.fill;
o.border = i_2.border;
o.params = vec4(i_2.params.x, kind, i_2.params.z, i_2.params.w);
o.uv = i_2.uv;
o.clip = i_2.clip;
o.fade = i_2.fade;
o.spatial_id = sid_1;
Out _e499 = o;
return _e499;
}
float gaussian(float x_1, float sigma) {
return (exp((-((x_1 * x_1)) / ((2.0 * sigma) * sigma))) / (2.5066283 * sigma));
}
vec2 erf2_(vec2 x_2) {
vec2 r_3 = vec2(0.0);
vec2 s_4 = sign(x_2);
vec2 a_7 = abs(x_2);
r_3 = (vec2(1.0) + ((vec2(0.278393) + ((vec2(0.230389) + (0.078108 * (a_7 * a_7))) * a_7)) * a_7));
vec2 _e18 = r_3;
vec2 _e19 = r_3;
r_3 = (_e18 * _e19);
vec2 _e21 = r_3;
vec2 _e22 = r_3;
return (s_4 - (s_4 / (_e21 * _e22)));
}
float shadow_x(float x_3, float y, float sigma_1, vec4 radii_2, vec2 half_3) {
vec2 corner_1 = ((y > 0.0) ? radii_2.wz : radii_2.xy);
vec2 delta = min(((vec2(half_3.y) - corner_1) - vec2(abs(y))), vec2(0.0));
vec2 curved = ((vec2(half_3.x) - corner_1) + sqrt(max(vec2(0.0), ((corner_1 * corner_1) - (delta * delta)))));
vec2 _e39 = erf2_(((vec2(x_3) + vec2(-(curved.y), curved.x)) * (0.70710677 / sigma_1)));
vec2 integral = (vec2(0.5) + (0.5 * _e39));
return (integral.y - integral.x);
}
float shadow(vec2 p_7, vec2 half_4, float sigma_2, vec4 radii_3) {
bool local_66 = false;
float y_1 = 0.0;
float v = 0.0;
int i_3 = 0;
float corner_2 = max(max(radii_3.x, radii_3.y), max(radii_3.z, radii_3.w));
if ((abs(p_7.x) <= (half_4.x - (6.0 * sigma_2)))) {
local_66 = (abs(p_7.y) <= ((half_4.y - corner_2) - (6.0 * sigma_2)));
} else {
local_66 = false;
}
bool _e29 = local_66;
if (_e29) {
return SHADOW_INSIDE;
}
float lo_3 = (p_7.y - half_4.y);
float hi_3 = (p_7.y + half_4.y);
float start = clamp((-3.0 * sigma_2), lo_3, hi_3);
float end = clamp((3.0 * sigma_2), lo_3, hi_3);
float step_1 = ((end - start) / 4.0);
y_1 = (start + (step_1 * 0.5));
bool loop_init_3 = true;
while(true) {
if (!loop_init_3) {
int _e70 = i_3;
i_3 = (_e70 + 1);
}
loop_init_3 = false;
int _e54 = i_3;
if ((_e54 < 4)) {
} else {
break;
}
{
float _e57 = v;
float _e60 = y_1;
float _e62 = shadow_x(p_7.x, (p_7.y - _e60), sigma_2, radii_3, half_4);
float _e63 = y_1;
float _e64 = gaussian(_e63, sigma_2);
v = (_e57 + ((_e62 * _e64) * step_1));
float _e68 = y_1;
y_1 = (_e68 + step_1);
}
}
float _e73 = v;
return _e73;
}
float segment(vec2 p_8, vec2 a_2, vec2 b, float hw, bool round_) {
float d_3 = 0.0;
float w_2 = max(hw, 0.5);
float weight = min((hw * 2.0), 1.0);
vec2 ab = (b - a_2);
float len = length(ab);
vec2 ap = (p_8 - a_2);
if ((len < 0.0001)) {
if (!(round_)) {
return 0.0;
}
d_3 = (length(ap) - w_2);
} else {
vec2 dir = (ab / vec2(len));
float along = dot(ap, dir);
if (round_) {
d_3 = (length((ap - (dir * clamp(along, 0.0, len)))) - w_2);
} else {
float across = abs(((dir.x * ap.y) - (dir.y * ap.x)));
vec2 q_4 = vec2((abs((along - (len * 0.5))) - (len * 0.5)), (across - w_2));
d_3 = (min(max(q_4.x, q_4.y), 0.0) + length(max(q_4, vec2(0.0))));
}
}
float _e57 = d_3;
return (clamp((0.5 - _e57), 0.0, 1.0) * weight);
}
float edge_2(vec2 p_9, vec2 a_3, vec2 b_1, vec2 c_5) {
vec2 e_1 = (b_1 - a_3);
float l = max(length(e_1), 1e-6);
vec2 n_1 = (vec2(-(e_1.y), e_1.x) / vec2(l));
float s_5 = ((dot((c_5 - a_3), n_1) >= 0.0) ? 1.0 : -1.0);
return (dot((p_9 - a_3), n_1) * s_5);
}
bool owns(vec2 p_10, vec2 a_4, vec2 b_2, vec2 c_6) {
bool local_67 = false;
bool local_68 = false;
if (!((a_4.x > b_2.x))) {
if ((a_4.x == b_2.x)) {
local_68 = (a_4.y > b_2.y);
} else {
local_68 = false;
}
bool _e19 = local_68;
local_67 = _e19;
} else {
local_67 = true;
}
bool swap = local_67;
vec2 lo_4 = (swap ? b_2 : a_4);
vec2 hi_4 = (swap ? a_4 : b_2);
vec2 e_2 = (hi_4 - lo_4);
float side = ((e_2.x * (c_6.y - lo_4.y)) - (e_2.y * (c_6.x - lo_4.x)));
float v_3 = ((e_2.x * (p_10.y - lo_4.y)) - (e_2.y * (p_10.x - lo_4.x)));
if ((side > 0.0)) {
return (v_3 >= 0.0);
}
return (v_3 < 0.0);
}
float soft(vec2 p_11, vec2 a_5, vec2 b_3, vec2 c_7) {
bool local_69 = false;
float _e4 = edge_2(p_11, a_5, b_3, c_7);
vec2 e_3 = (b_3 - a_5);
float t_6 = (dot((p_11 - a_5), e_3) / max(dot(e_3, e_3), 1e-6));
if (!((t_6 < 0.0))) {
local_69 = (t_6 > 1.0);
} else {
local_69 = true;
}
bool _e20 = local_69;
if (_e20) {
return ((_e4 >= 0.0) ? 1.0 : 0.0);
}
return clamp((_e4 + 0.5), 0.0, 1.0);
}
float triangle(vec2 p_12, vec2 a_6, vec2 b_4, vec2 c_8, uint aa) {
float cov_1 = 1.0;
if (((aa & 1u) == 1u)) {
float _e11 = cov_1;
float _e12 = soft(p_12, a_6, b_4, c_8);
cov_1 = (_e11 * _e12);
} else {
bool _e14 = owns(p_12, a_6, b_4, c_8);
if (!(_e14)) {
return 0.0;
}
}
if (((aa & 2u) == 2u)) {
float _e21 = cov_1;
float _e22 = soft(p_12, b_4, c_8, a_6);
cov_1 = (_e21 * _e22);
} else {
bool _e24 = owns(p_12, b_4, c_8, a_6);
if (!(_e24)) {
return 0.0;
}
}
if (((aa & 4u) == 4u)) {
float _e31 = cov_1;
float _e32 = soft(p_12, c_8, a_6, b_4);
cov_1 = (_e31 * _e32);
} else {
bool _e34 = owns(p_12, c_8, a_6, b_4);
if (!(_e34)) {
return 0.0;
}
}
float _e37 = cov_1;
return _e37;
}
vec2 ring_arc(vec2 p_13, vec2 size, vec4 radii_4, float bw) {
float s = 0.0;
bool local_73 = false;
bool local_74 = false;
bool local_75 = false;
bool local_76 = false;
float h_2 = (bw * 0.5);
vec2 half_7 = (size * 0.5);
vec4 rc = max((min(abs(radii_4), vec4(min(half_7.x, half_7.y))) - vec4(h_2)), vec4(0.0));
vec4 e_4 = (rc + vec4(h_2));
vec4 arc = (rc * 1.5707964);
float s_tr = max((((size.x - bw) - rc.x) - rc.y), 0.0);
float s_right = (s_tr + arc.y);
float s_br = (s_right + max((((size.y - bw) - rc.y) - rc.z), 0.0));
float s_bottom = (s_br + arc.z);
float s_bl = (s_bottom + max((((size.x - bw) - rc.z) - rc.w), 0.0));
float s_left = (s_bl + arc.w);
float s_tl = (s_left + max((((size.y - bw) - rc.w) - rc.x), 0.0));
float top = (p_13.x - e_4.x);
float right = ((s_right + p_13.y) - e_4.y);
float bottom = (((s_bottom + size.x) - e_4.z) - p_13.x);
float left = (((s_left + size.y) - e_4.w) - p_13.y);
if ((p_13.x > half_7.x)) {
if ((p_13.y > half_7.y)) {
vec2 v_4 = (p_13 - (size - vec2(e_4.z)));
if ((v_4.x > 0.0)) {
local_73 = (v_4.y > 0.0);
} else {
local_73 = false;
}
bool _e103 = local_73;
if (_e103) {
s = (s_br + (atan(v_4.y, v_4.x) * rc.z));
} else {
s = (((size.x - p_13.x) < (size.y - p_13.y)) ? right : bottom);
}
} else {
vec2 v_5 = (p_13 - vec2((size.x - e_4.y), e_4.y));
if ((v_5.x > 0.0)) {
local_74 = (v_5.y < 0.0);
} else {
local_74 = false;
}
bool _e133 = local_74;
if (_e133) {
s = (s_tr + (atan(v_5.x, -(v_5.y)) * rc.y));
} else {
s = (((size.x - p_13.x) < p_13.y) ? right : top);
}
}
} else {
if ((p_13.y > half_7.y)) {
vec2 v_6 = (p_13 - vec2(e_4.w, (size.y - e_4.w)));
if ((v_6.x < 0.0)) {
local_75 = (v_6.y > 0.0);
} else {
local_75 = false;
}
bool _e165 = local_75;
if (_e165) {
s = (s_bl + (atan(-(v_6.x), v_6.y) * rc.w));
} else {
s = ((p_13.x < (size.y - p_13.y)) ? left : bottom);
}
} else {
vec2 v_7 = (p_13 - vec2(e_4.x));
if ((v_7.x < 0.0)) {
local_76 = (v_7.y < 0.0);
} else {
local_76 = false;
}
bool _e191 = local_76;
if (_e191) {
s = (s_tl + (atan(-(v_7.y), -(v_7.x)) * rc.x));
} else {
s = ((p_13.x < p_13.y) ? left : top);
}
}
}
float _e204 = s;
return vec2(_e204, (s_tl + arc.x));
}
float dash_cov(float s_1, float total, vec3 d_4) {
float nominal = (d_4.x + d_4.y);
float k_2 = (max(total, 0.001) / (max(floor(((total / nominal) + 0.5)), 1.0) * nominal));
float period = (nominal * k_2);
float dash = (d_4.x * k_2);
float a_8 = ((s_1 + (d_4.z * k_2)) - (dash * 0.5));
float m_2 = (a_8 - (period * floor(((a_8 / period) + 0.5))));
return clamp((((dash * 0.5) - abs(m_2)) + 0.5), 0.0, 1.0);
}
float deco_line_cov(vec2 local_77, vec2 size_1, float thickness, vec4 uv) {
bool local_78 = false;
bool local_79 = false;
float u = 0.0;
float y_2 = 0.0;
float t_2 = 0.0;
float best = 0.0;
if (!((thickness <= 0.0))) {
local_78 = (size_1.x <= 0.0);
} else {
local_78 = true;
}
bool _e13 = local_78;
if (!(_e13)) {
local_79 = (size_1.y <= 0.0);
} else {
local_79 = true;
}
bool _e21 = local_79;
if (_e21) {
return 0.0;
}
float hx_1 = clamp((min(size_1.x, (local_77.x + 0.5)) - max(0.0, (local_77.x - 0.5))), 0.0, 1.0);
if ((hx_1 <= 0.0)) {
return 0.0;
}
float period_1 = max(uv.x, 1.0);
float y_mid = (local_77.y - (size_1.y * 0.5));
float hw_1 = (thickness * 0.5);
float r_5 = max(hw_1, 0.5);
float weight_1 = min(thickness, 1.0);
if ((uv.w < 1.5)) {
float u_2 = (local_77.x + uv.z);
float dx = (u_2 - ((floor((u_2 / period_1)) + 0.5) * period_1));
float d_6 = (length(vec2(dx, y_mid)) - r_5);
return ((clamp((0.5 - d_6), 0.0, 1.0) * weight_1) * hx_1);
}
if ((uv.w < 2.5)) {
float dash_1 = clamp(uv.y, 0.0, period_1);
float hy = clamp((min(hw_1, (y_mid + 0.5)) - max(-(hw_1), (y_mid - 0.5))), 0.0, 1.0);
if ((dash_1 >= period_1)) {
return (hx_1 * hy);
}
float a_9 = ((local_77.x + uv.z) - (dash_1 * 0.5));
float m_3 = (a_9 - (period_1 * floor(((a_9 / period_1) + 0.5))));
float dh = (dash_1 * 0.5);
float cx = clamp((min(dh, (m_3 + 0.5)) - max(-(dh), (m_3 - 0.5))), 0.0, 1.0);
return ((cx * hx_1) * hy);
}
float amp = max(uv.y, 0.0);
float half_p = (period_1 * 0.5);
float quarter_p = (period_1 * 0.25);
float k_3 = (6.2831855 / period_1);
float x_6 = (local_77.x + uv.z);
u = (x_6 - (period_1 * floor((x_6 / period_1))));
y_2 = y_mid;
float _e140 = u;
if ((_e140 >= half_p)) {
float _e142 = u;
u = (_e142 - half_p);
float _e144 = y_2;
y_2 = -(_e144);
}
float _e146 = u;
if ((_e146 > quarter_p)) {
float _e148 = u;
u = (half_p - _e148);
}
float hm = (quarter_p * 0.5);
float _e154 = u;
float _e155 = u;
float _e157 = y_2;
float _e158 = y_2;
best = ((_e154 * _e155) + (_e157 * _e158));
float _e164 = y_2;
float dy1_ = ((amp * 0.70710677) - _e164);
float _e166 = u;
float _e168 = u;
float d1_ = (((hm - _e166) * (hm - _e168)) + (dy1_ * dy1_));
float _e173 = best;
if ((d1_ < _e173)) {
best = d1_;
t_2 = hm;
}
float _e175 = y_2;
float dy2_ = (amp - _e175);
float _e177 = u;
float _e179 = u;
float d2_ = (((quarter_p - _e177) * (quarter_p - _e179)) + (dy2_ * dy2_));
float _e184 = best;
if ((d2_ < _e184)) {
best = d2_;
t_2 = quarter_p;
}
float _e189 = y_2;
float dy3_ = ((-(amp) * 0.70710677) - _e189);
float _e192 = u;
float _e195 = u;
float d3_ = (((-(hm) - _e192) * (-(hm) - _e195)) + (dy3_ * dy3_));
float _e200 = best;
if ((d3_ < _e200)) {
t_2 = -(hm);
}
float _e203 = t_2;
float s0_ = sin((k_3 * _e203));
float _e206 = t_2;
float c0_ = cos((k_3 * _e206));
float _e210 = y_2;
float f0_ = ((amp * s0_) - _e210);
float fp0_ = ((amp * k_3) * c0_);
float _e214 = t_2;
float _e215 = t_2;
float _e216 = u;
t_2 = clamp((_e214 - (((_e215 - _e216) + (f0_ * fp0_)) / (1.0 + (fp0_ * fp0_)))), -(quarter_p), quarter_p);
float _e227 = t_2;
float s1_ = sin((k_3 * _e227));
float _e230 = t_2;
float c1_ = cos((k_3 * _e230));
float _e234 = y_2;
float f1_ = ((amp * s1_) - _e234);
float fp1_ = ((amp * k_3) * c1_);
float _e238 = t_2;
float _e239 = t_2;
float _e240 = u;
t_2 = clamp((_e238 - (((_e239 - _e240) + (f1_ * fp1_)) / (1.0 + (fp1_ * fp1_)))), -(quarter_p), quarter_p);
float _e251 = t_2;
float _e252 = u;
float _e254 = t_2;
float _e258 = y_2;
float dist = length(vec2((_e251 - _e252), ((amp * sin((k_3 * _e254))) - _e258)));
return ((clamp((0.5 - (dist - r_5)), 0.0, 1.0) * weight_1) * hx_1);
}
vec4 border_over(vec4 fill, vec4 edge_3, float d_5, float inner_d_1, float soft_1, float bw_1, float opacity, bool shrink) {
bool local_80 = false;
float cov_2 = clamp((0.5 - (d_5 / (soft_1 * 2.0))), 0.0, 1.0);
float ring = max((cov_2 - clamp((0.5 - (inner_d_1 / (soft_1 * 2.0))), 0.0, 1.0)), 0.0);
float hide = clamp((edge_3.w / clamp(opacity, 1e-6, 1.0)), 0.0, 1.0);
if (shrink) {
local_80 = (hide > 0.999);
} else {
local_80 = false;
}
bool _e42 = local_80;
float under = clamp((0.5 - ((d_5 + (_e42 ? (bw_1 * 0.5) : 0.0)) / (soft_1 * 2.0))), 0.0, 1.0);
return ((edge_3 * ring) + (fill * (under * (1.0 - (hide * ring)))));
}
float box_cov(vec2 p_14, vec2 half_5, vec4 radii_5) {
float r_4 = 0.0;
r_4 = radii_5.x;
if ((p_14.x > 0.0)) {
r_4 = ((p_14.y > 0.0) ? radii_5.z : radii_5.y);
} else {
r_4 = ((p_14.y > 0.0) ? radii_5.w : radii_5.x);
}
float _e20 = r_4;
if ((_e20 == 0.0)) {
vec2 e_5 = clamp((min(half_5, (p_14 + vec2(0.5))) - max(-(half_5), (p_14 - vec2(0.5)))), vec2(0.0), vec2(1.0));
return (e_5.x * e_5.y);
}
float _e41 = sd_rounded(p_14, half_5, radii_5);
return clamp((0.5 - _e41), 0.0, 1.0);
}
vec3 eval_spatial(uint sid, vec2 screen_win) {
uint cur = 0u;
float spatial_a_2 = 0.0;
uint depth = 0u;
bool local_82 = false;
bool local_83 = false;
cur = min(sid, 255u);
uint _e7 = cur;
SpatialNode sn0_ = _group_0_binding_7_vs.nodes[_e7];
vec2 sp_off_1 = sn0_.offset;
spatial_a_2 = sn0_.opacity;
float _e13 = spatial_a_2;
if (!((_e13 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
bool loop_init_4 = true;
while(true) {
if (!loop_init_4) {
uint _e126 = depth;
depth = (_e126 + 1u);
}
loop_init_4 = false;
uint _e21 = depth;
if ((_e21 < 4u)) {
} else {
break;
}
{
uint _e26 = cur;
SpatialNode sn_1 = _group_0_binding_7_vs.nodes[_e26];
if (!(((sn_1.sp_meta & 3u) != 0u))) {
local_82 = ((((sn_1.fade.x | sn_1.fade.y) | sn_1.fade.z) | sn_1.fade.w) != 0u);
} else {
local_82 = true;
}
bool _e51 = local_82;
if (_e51) {
float _e52 = spatial_a_2;
vec4 _e57 = _group_0_binding_0_vs.flags;
float _e59 = clip_alpha_stops(screen_win, sn_1.clip, sn_1.fade, _e57.zw);
spatial_a_2 = (_e52 * _e59);
} else {
if ((sn_1.clip.z > sn_1.clip.x)) {
local_83 = (sn_1.clip.w > sn_1.clip.y);
} else {
local_83 = false;
}
bool _e74 = local_83;
if (_e74) {
vec4 hard_1 = vec4((screen_win - sn_1.clip.xy), (sn_1.clip.zw - screen_win));
float _e82 = spatial_a_2;
spatial_a_2 = (_e82 * (((clamp((hard_1.x + 0.5), 0.0, 1.0) * clamp((hard_1.y + 0.5), 0.0, 1.0)) * clamp((hard_1.z + 0.5), 0.0, 1.0)) * clamp((hard_1.w + 0.5), 0.0, 1.0)));
} else {
return vec3(sp_off_1, 0.0);
}
}
float _e113 = spatial_a_2;
if (!((_e113 > 0.0))) {
return vec3(sp_off_1, 0.0);
}
uint parent = ((sn_1.sp_meta >> 8u) & 255u);
if ((parent == 0u)) {
break;
}
cur = parent;
}
}
float _e129 = spatial_a_2;
return vec3(sp_off_1, _e129);
}
float fragment_kind(Out i_4) {
if (false) {
return PINNED_KIND;
}
return i_4.params.y;
}
void main() {
In i = In(uint(gl_VertexID), _p2vs_location0, _p2vs_location1, _p2vs_location2, _p2vs_location3, _p2vs_location4, _p2vs_location5, _p2vs_location6, _p2vs_location7);
Out _e1 = base_vs(i);
gl_Position = _e1.pos;
_vs2fs_location0 = _e1.p;
_vs2fs_location1 = _e1.rect;
_vs2fs_location2 = _e1.radii;
_vs2fs_location3 = _e1.fill;
_vs2fs_location4 = _e1.border;
_vs2fs_location5 = _e1.params;
_vs2fs_location6 = _e1.uv;
_vs2fs_location7 = _e1.clip;
_vs2fs_location8 = _e1.fade;
_vs2fs_location9 = _e1.spatial_id;
gl_Position.yz = vec2(-gl_Position.y, gl_Position.z * 2.0 - gl_Position.w);
gl_PointSize = 1.0;
return;
}
