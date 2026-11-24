// THE WAVE-2 MODELS' CLOTH AND RIGGING (sails, banners, the Salt Ship's torn canvas and shrouds): the w2_surface look and its
// weather (wetness darkens and weighs the cloth, frost rimes it), moved by the weather's wind (core/weather/wind.gdshaderinc):
// the vertex colour's alpha is how free a vertex is (0 where it is lashed to a yard or a mast, 1 at a loose corner), set in
// Blender (tools/blender/props_w2/w2_lib.py: the 'free' layer). It leans down the wind with the strength, billows with the
// travelling gusts and flutters with the turbulence; a wet sail hangs heavier.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/wind.gdshaderinc"

global uniform float wetness;
global uniform float frost;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_k : hint_range(0.0, 2.0) = 0.8;
uniform float sway : hint_range(0.0, 3.0) = 1.0;          // metres of travel at a free corner in a gale
uniform vec3 sky_fill_col : source_color = vec3(0.3, 0.32, 0.4);
uniform float sky_fill : hint_range(0.0, 1.0) = 0.08;

varying vec3 w_nrm;
varying float v_free;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float f = COLOR.a;
	v_free = f;
	vec2 d = wx_dir();
	float tg = wx_clock(TIME);
	float ph = dot(wp.xz, d) - tg;
	float gust = 0.5 + 0.5 * sin(ph * 0.35);
	float heavy = 1.0 - wetness * 0.35;
	float lean = (0.25 + wind_strength * (0.6 + 0.6 * gust) + wx_shear * 0.8) * heavy;
	float flutter = sin(TIME * (3.0 + 5.0 * wind_turbulence) + wp.y * 1.7 + wp.x * 0.9) * (0.08 + 0.35 * wind_turbulence) * (0.3 + wind_strength);
	float billow = sin(ph * 0.9 + TIME * 0.7) * 0.25 * (0.3 + wind_strength);
	vec3 off = vec3(d.x, 0.0, d.y) * lean * 0.6 + wn * (billow + flutter) * 0.5 + vec3(0.0, -0.12 * wetness, 0.0);
	off *= f * sway;
	wp += off;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	w_nrm = wn;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * tint * COLOR.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float up = clamp(abs(w_nrm.y), 0.0, 1.0);
	alb *= 1.0 - wetness * 0.38;
	float rough = mix(orm.g, 0.4, wetness * 0.6);
	float rime = frost * (0.35 + 0.4 * up);
	alb = mix(alb, vec3(0.62, 0.7, 0.8), rime * 0.5);
	ALBEDO = alb;
	ROUGHNESS = mix(rough, 0.7, rime);
	AO = orm.r;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_k;
	BACKLIGHT = alb * 0.35;
	EMISSION = alb * sky_fill_col * sky_fill;
}
