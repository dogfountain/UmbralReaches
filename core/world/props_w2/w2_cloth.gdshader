// THE WAVE-2 MODELS' CLOTH AND RIGGING (sails, banners, the Salt Ship's torn canvas and shrouds): the w2_surface look, moved by
// the weather's wind (core/weather/wind.gdshaderinc) and weighed and marked by the shared cover (core/weather/surface_cover.gdshaderinc):
// the vertex colour's alpha is how free a vertex is (0 where it is lashed to a yard or a mast, 1 at a loose corner), set in
// Blender (tools/blender/props_w2/w2_lib.py: the 'free' layer). It leans down the wind with the strength, billows with the
// travelling gusts and flutters with the turbulence; snow and rain bow its free ends down (cover_bend) and a sail in the rain
// hangs heavier; snow lies on what faces up, the rain darkens it, ash greys it, fire chars it (cover_foliage: cloth is a card).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/wind.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_k : hint_range(0.0, 2.0) = 0.8;
uniform float sway : hint_range(0.0, 3.0) = 1.0;          // metres of travel at a free corner in a gale
uniform vec3 sky_fill_col : source_color = vec3(0.3, 0.32, 0.4);
uniform float sky_fill : hint_range(0.0, 1.0) = 0.08;
global uniform vec3 moon_dir_w;          // toward the moon (light_director.gd)
global uniform float sky_moon_glow;      // 1, 0.08 in an eclipse (sky_life.gd)
global uniform float sky_cloud_cover;    // 0..1 the night's cloud (sky_life.gd)

varying vec3 w_nrm;
varying vec3 w_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float f = COLOR.a;
	vec2 d = wx_dir();
	float tg = wx_clock(TIME);
	float ph = dot(wp.xz, d) - tg;
	float gust = 0.5 + 0.5 * sin(ph * 0.35);
	float heavy = 1.0 - cover_fall.y * 0.35;               // a sail in the rain hangs heavier
	float lean = (0.25 + wind_strength * (0.6 + 0.6 * gust) + wx_shear * 0.8) * heavy;
	// (24 Dec: its rate followed the eased turbulence, which swept the phase by TIME x its change: the sails buzzed whenever the wind rose or fell)
	float flutter = sin(TIME * 2.6 + wx_swing() * 0.55 + wp.y * 1.7 + wp.x * 0.9) * (0.08 + 0.35 * wind_turbulence) * (0.3 + wind_strength);
	float billow = sin(ph * 0.9 + TIME * 0.7) * 0.25 * (0.3 + wind_strength);
	vec3 off = vec3(d.x, 0.0, d.y) * lean * 0.6 + wn * (billow + flutter) * 0.5;
	off *= f * sway;
	off += cover_bend(wp, f, d) * sway;
	wp += off;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	w_nrm = wn;
	w_pos = wp;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * tint * COLOR.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float rough = orm.g;
	vec3 emis = vec3(0.0);
	if (cover_any()) {
		float up = clamp(w_nrm.y * (FRONT_FACING ? 1.0 : -1.0), 0.0, 1.0);
		float alpha_k = 1.0;
		cover_foliage(cover_at(w_pos), w_pos, up, alb, alpha_k, emis, rough);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	AO = orm.r;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_k;
	BACKLIGHT = alb * 0.35;
	// the fill as w2_surface's (30 Nov, the visuals audit LL-62): strongest where the moon does not reach (moon_dir_w, which follows
	// the moon's course), scaled by the sky's light (half in an eclipse or under a black overcast). A two-sided card: its lit side.
	vec3 fn = w_nrm * (FRONT_FACING ? 1.0 : -1.0);
	float shade = 1.0 - clamp(dot(fn, normalize(moon_dir_w)), 0.0, 1.0) * 0.5;
	float sky_k = mix(0.5, 1.0, sky_moon_glow * (1.0 - 0.6 * sky_cloud_cover));
	EMISSION = emis + alb * sky_fill_col * sky_fill * shade * sky_k;
}
