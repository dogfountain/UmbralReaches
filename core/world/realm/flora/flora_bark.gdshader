shader_type spatial;
render_mode diffuse_burley, world_vertex_coords;
#include "res://core/weather/wind.gdshaderinc"
#include "res://core/world/realm/flora/flora_lod.gdshaderinc"
// Bark of the Blender trees and bushes (tools/blender/flora/flora_tree.py; docs/world_aaa/flora_blender.md). The mesh carries:
//   UV       tiling bark UV (u round the stem in whole tiles, v metres along / tile)
//   UV2      x = the branch's sway weight (0 trunk and roots -> 1 twig tips), y = the branch's phase: the wind (wx_tree_authored), the
//            same call and arguments the leaf cards on the twig make, so leaves never leave their branches
//   CUSTOM0  r = baked ambient occlusion (crotches, the flare, undersides, the crown's heart), g = moss, b = branch level / 3
//   COLOR    a tint per piece (bramble canes, dead scrub) x the MultiMesh instance colour (the region and the scorch)
// The texture set is baked in Blender from a real displaced bark surface: albedo (alpha: ember glow in charred cracks), normal, and
// ORM (r = ambient occlusion, g = roughness, b = cavity: furrows hold the moss and the wet).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_scale = 1.25;
uniform float spec = 0.3;
uniform vec3 moss_color : source_color = vec3(0.045, 0.12, 0.055);
uniform float moss_k = 1.0;
uniform vec3 ember_color : source_color = vec3(1.0, 0.33, 0.07);
uniform float ember = 0.0;               // charred bark: glow strength of the cracks (albedo alpha)
uniform float rim = 0.22;
uniform float rim_tint = 0.4;
uniform float fade_min = 0.9;            // a trunk the camera is inside dithers out
uniform float fade_max = 2.4;
// the ground's wetness (the lighting system's global: rain darkens and glosses the bark, furrows first)
global uniform float wetness;
// undergrowth thinning (a bush in a chunk: flora_emit.gd sets it per MultiMesh; 0 = none), the same as the cards'
uniform float fade_end = 0.0;                  // (per material: FloraAssets.ranged; scaled by the eased global below)
global uniform float flora_range_k;

varying float v_ao;
varying float v_moss;
varying float v_lodd;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	if (fade_end > 0.0) {
		float keep = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453);
		float edge = fade_end * flora_range_k + 3.0 + keep * 3.0;
		float shrink = 1.0 - smoothstep(edge - 3.0, edge, distance(org, CAMERA_POSITION_WORLD));
		VERTEX = org + (VERTEX - org) * shrink;
	}
	VERTEX += wx_tree_authored(VERTEX, org, UV2);
	v_ao = CUSTOM0.r;
	v_lodd = flora_lod_dist(org);
	v_moss = CUSTOM0.g;
}

void fragment() {
	if (flora_lod_cut(v_lodd, FRAGCOORD.xy)) {
		discard;
	}
	float d = length(VERTEX);
	float a = clamp((d - fade_min) / max(fade_max - fade_min, 0.001), 0.0, 1.0);
	if (a < 1.0) {
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (a <= dither) {
			discard;
		}
	}
	vec4 t = texture(albedo_tex, UV);
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 c = t.rgb * tint * COLOR.rgb;
	float ao = orm.r * mix(0.35, 1.0, v_ao);
	// moss sits in the furrows first, then over the ridges where the mesh says it grows (up-facing, the foot)
	float m = clamp(v_moss * moss_k * (0.55 + 0.9 * orm.b) - 0.15, 0.0, 1.0);
	c = mix(c, moss_color * (0.8 + 0.4 * orm.b), m);
	float wet = clamp(wetness, 0.0, 1.0) * (0.5 + 0.5 * orm.b);
	c *= 1.0 - 0.35 * wet;
	ALBEDO = c;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(orm.g, 0.35, wet) * mix(1.0, 1.08, m);
	SPECULAR = spec;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale * (1.0 - 0.4 * m);
	RIM = rim;
	RIM_TINT = rim_tint;
	if (ember > 0.0) {
		float fl = 0.75 + 0.25 * sin(TIME * 1.7 + dot(VERTEX, vec3(3.1, 1.7, 2.3)));
		EMISSION = ember_color * t.a * ember * fl;
	}
}
