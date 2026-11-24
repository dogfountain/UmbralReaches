shader_type spatial;
render_mode diffuse_burley, world_vertex_coords;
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
		vec2 fc = FRAGCOORD.xy;
		float dither = fract(52.9829189 * fract(dot(fc, vec2(0.06711056, 0.00583715))));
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
}
