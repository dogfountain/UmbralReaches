shader_type spatial;
render_mode diffuse_burley, world_vertex_coords;
#include "res://core/weather/surface_cover.gdshaderinc"   // the weather's cover: snow, flood, ash, scorch ... (docs/world_aaa/weather_world.md)
#include "res://core/weather/wind.gdshaderinc"
// Tree trunks and branches that move with the weather (Luke, 24 Nov). The realm_foliage_bark_*.tres materials used to be
// StandardMaterial3D, which cannot read the wind; this is the same look (albedo and normal texture, vertex colour as albedo,
// rim, the dither fade when the camera is inside a trunk) with the vertex step of the leaf cards: the SAME wx_tree() call
// (core/weather/wind.gdshaderinc) with the same tree root (the instance origin) and the same world position, so the whole tree
// leans by height squared (zero at the roots, so the unmoving TreeBody collision stays true at the wanderer's height) and the
// branches sway by their distance from the trunk, and leaves never come off their branches.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float normal_scale = 1.6;
uniform float roughness = 0.92;
uniform float spec = 0.22;
uniform float rim = 0.3;
uniform float rim_tint = 0.35;
uniform float fade_min = 0.9;
uniform float fade_max = 2.4;

void vertex() {
	// (VERTEX is already in world space: world_vertex_coords)
	VERTEX += wx_tree(VERTEX, MODEL_MATRIX[3].xyz, TIME);
}

void fragment() {
	// a trunk the camera is inside dithers out
	float d = length(VERTEX);
	float a = clamp((d - fade_min) / max(fade_max - fade_min, 0.001), 0.0, 1.0);
	if (a < 1.0) {
		float dither = flora_ign(FRAGCOORD.xy);      // (30 Nov, LL-52: the flora's shared dither, moving under TAA; wind.gdshaderinc brings it)
		if (a <= dither) {
			discard;
		}
	}
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = albedo_color.rgb * t.rgb * COLOR.rgb;
	ROUGHNESS = roughness;
	SPECULAR = spec;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	RIM = rim;
	RIM_TINT = rim_tint;
	// ---- the weather's cover (core/weather/surface_cover.gdshaderinc): snow along the tops of the boughs, wet dark bark, scorch, frost ----
	if (cover_any()) {
		vec3 cv_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 cv_g = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 cv_a = ALBEDO;
		float cv_r = ROUGHNESS;
		float cv_m = 0.0;
		vec3 cv_e = vec3(0.0);
		vec3 cv_n = cv_g;
		cover_surface(cover_at(cv_w), cv_w, cv_g, 0.3, 1.0, 0.0, cv_a, cv_r, cv_m, cv_e, cv_n);
		float cv_k = clamp(length(cv_a - ALBEDO) * 2.5, 0.0, 1.0);
		ALBEDO = cv_a;
		ROUGHNESS = cv_r;
		EMISSION = cv_e;
		NORMAL_MAP_DEPTH *= 1.0 - cv_k;
	}
}
