// THE WAVE-2 MODELS' SURFACE (docs/world_aaa/props_w2_blender.md): every Blender-authored model of wave 2 (the waystone
// lanterns, the chests, Weirford's houses, the summit statue, the Salt Ship, the Chain Span) draws with this, so the weather
// reaches them all the same way:
//   wetness (project global, the rain)  porous surfaces darken, every surface turns glossy, most on what faces the sky;
//                                       a wet roof or deck catches the fires and the moon
//   frost (project global, a freezing night)  rime on the tops and edges: paler, colder, rougher, a faint glitter
// Two texture paths, one shader: a tiling PBR set (r37_<set>_*) on metric box UVs with the baked vertex colour (AO x tone)
// multiplied on, or a unique bake (props_w2/<name>_*) on UV0 with the vertex colour off.
// sky_fill: a cool bounce that follows the albedo's own detail on faces the moon misses (the West Marches' lesson: timber and
// slate under 0.125 ambient crushed to pure black: a flat slab with no texture).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float wetness;
global uniform float frost;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float use_vcol : hint_range(0.0, 1.0) = 1.0;
uniform float normal_k : hint_range(0.0, 2.0) = 1.0;
uniform float metal_k : hint_range(0.0, 1.0) = 0.0;
uniform float rough_k : hint_range(0.0, 2.0) = 1.0;
uniform float rough_min : hint_range(0.0, 1.0) = 0.0;     // a floor under the set's roughness (a photoscan's gloss is a lit studio's, not a night's)
uniform float porosity : hint_range(0.0, 1.0) = 0.6;     // how much the rain darkens it (stone, timber 0.6; iron, slate 0.25)
uniform vec3 sky_fill_col : source_color = vec3(0.3, 0.32, 0.4);
uniform float sky_fill : hint_range(0.0, 1.0) = 0.06;
uniform float uv_scale = 1.0;

varying vec3 w_nrm;
varying vec3 w_pos;

void vertex() {
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	UV *= uv_scale;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * tint;
	alb *= mix(vec3(1.0), COLOR.rgb, use_vcol);
	vec3 orm = texture(orm_tex, UV).rgb;
	float rough = clamp(max(orm.g * rough_k, rough_min), 0.04, 1.0);
	float metal = orm.b * metal_k;
	float up = clamp(w_nrm.y, 0.0, 1.0);
	// the rain: darker where it soaks in, glossy everywhere it runs, glossiest where it lies
	float wet = wetness * (0.55 + 0.45 * up);
	alb *= 1.0 - wet * porosity * 0.42;
	// (a wet wall is darker and a little glossier, never a mirror: at 0.14 the hulls and plastered walls turned the night sky's
	// reflection into a flat pale blue in the first in-game captures of a snowy night)
	rough = mix(rough, max(rough * 0.6, mix(0.5, 0.3, up)), wet * 0.8);
	// the frost: rime builds on what faces the sky and on the crests, broken by a fine mottle
	float mott = fract(sin(dot(floor(w_pos.xz * 9.0 + w_pos.y * 3.0), vec2(12.9898, 78.233))) * 43758.5453);
	float rime = frost * smoothstep(0.15, 0.75, up + (mott - 0.5) * 0.35) * (0.6 + 0.4 * (1.0 - orm.r));
	alb = mix(alb, vec3(0.6, 0.68, 0.8), rime * 0.62);
	rough = mix(rough, 0.62, rime * 0.7);
	metal *= 1.0 - rime;
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_k * (1.0 - rime * 0.6);
	float shade = 1.0 - clamp(dot(w_nrm, normalize(vec3(0.35, 0.7, -0.4))), 0.0, 1.0) * 0.5;
	EMISSION = alb * sky_fill_col * sky_fill * shade * orm.r;
	float glint = step(0.985, mott) * (0.5 + 0.5 * sin(TIME * 1.9 + mott * 50.0 + dot(VIEW, vec3(6.0))));
	EMISSION += vec3(0.5, 0.66, 0.95) * glint * rime * 0.25;
}
