shader_type spatial;
render_mode diffuse_burley, world_vertex_coords;
#include "res://core/weather/wind.gdshaderinc"
#include "res://core/world/realm/flora/flora_lod.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"
#include "res://core/world/realm/flora/flora_hash.gdshaderinc"
#include "res://core/world/realm/flora/flora_push.gdshaderinc"
// Bark of the Blender trees and bushes (tools/blender/flora/flora_tree.py; docs/world_aaa/flora_blender.md). The mesh carries:
//   UV       tiling bark UV (u round the stem in whole tiles, v metres along / tile)
//   UV2      x = the branch's sway weight (0 trunk and roots -> 1 twig tips), y = the branch's phase: the wind (wx_tree_authored), the
//            same call and arguments the leaf cards on the twig make, so leaves never leave their branches
//   CUSTOM0  r = baked ambient occlusion (crotches, the flare, undersides, the crown's heart), g = moss, b = branch level / 3
//   COLOR    a tint per piece (bramble canes, dead scrub) x the MultiMesh instance colour (the region and the scorch)
// The texture set is baked in Blender from a real displaced bark surface: albedo (alpha: ember glow in charred cracks), normal, and
// ORM (r = ambient occlusion, g = roughness, b = cavity: furrows hold the moss and the wet).
// The weather's cover (core/weather/surface_cover.gdshaderinc, read per vertex): cover_surface lays snow on the upper sides of limbs and
// the crotches (the cavity and the baked AO are its creases), soaks and glosses it in rain, greys it with ash and chars it, embers and all.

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

uniform bool bush = false;               // undergrowth with canes (FloraAssets.BUSHES)

varying float v_ao;
varying float v_moss;
varying float v_lodd;
varying vec3 v_wp;
varying vec3 v_wn;
varying vec4 cv_a;
varying vec4 cv_b;
varying vec4 cv_c;
varying vec4 cv_d;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool collapsed = false;
	vec3 eye = IN_SHADOW_PASS ? flora_cam : CAMERA_POSITION_WORLD;      // (a log's shadow shrank by its distance to the LIGHT's camera: it came and went)
	if (fade_end > 0.0) {
		float keep = flora_keep(org.xz);
		float edge = fade_end * flora_range_k + 3.0 + keep * 3.0;
		float shrink = 1.0 - smoothstep(edge - 3.0, edge, distance(org, eye));
		collapsed = shrink <= 0.001;          // (as flora_leaf: a bush past its range draws nothing and pays no wind and no cover)
		VERTEX = collapsed ? org : org + (VERTEX - org) * shrink;
	}
	if (!collapsed) {
		// (as flora_leaf's, the same calls: a bush's canes and its cards move as one)
		if (bush) {
			float g = smoothstep(0.0, 0.4, UV2.x) * clamp((VERTEX.y - org.y) * 0.75, 0.0, 1.2);
			VERTEX += wx_bush(VERTEX, org, UV2) + flora_push(VERTEX, org, g, eye) + flora_blast(VERTEX, g);
		} else {
			VERTEX += wx_tree_authored(VERTEX, org, UV2) + flora_blast(VERTEX, UV2.x * UV2.x);
		}
	}
	v_ao = CUSTOM0.r;
	v_lodd = flora_lod_dist(org);
	v_moss = CUSTOM0.g;
	v_wp = VERTEX;
	v_wn = NORMAL;
	cv_a = vec4(0.0);
	cv_b = vec4(0.0);
	cv_c = vec4(0.0);
	cv_d = vec4(0.0);
	if (!collapsed) {
		Cover c = cover_at(VERTEX);
		cv_a = c.a;
		cv_b = c.b;
		cv_c = c.c;
		cv_d = c.d;
	}
}

void fragment() {
	// (30 Nov, the visuals audit LL-49: the UV derivatives are taken before the discards and the textures read with them: an
	// implicit-derivative fetch after a discard is undefined once a lane of the 2x2 quad is gone)
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	if (flora_lod_cut(v_lodd, FRAGCOORD.xy)) {
		discard;
	}
	float d = length(VERTEX);
	float a = clamp((d - fade_min) / max(fade_max - fade_min, 0.001), 0.0, 1.0);
	if (a < 1.0) {
		float dither = flora_ign(FRAGCOORD.xy);
		if (a <= dither) {
			discard;
		}
	}
	vec4 t = textureGrad(albedo_tex, UV, uv_dx, uv_dy);
	vec3 orm = textureGrad(orm_tex, UV, uv_dx, uv_dy).rgb;
	vec3 c = t.rgb * tint * COLOR.rgb;
	float ao = orm.r * mix(0.35, 1.0, v_ao);
	// moss sits in the furrows first, then over the ridges where the mesh says it grows (up-facing, the foot)
	float m = clamp(v_moss * moss_k * (0.55 + 0.9 * orm.b) - 0.15, 0.0, 1.0);
	c = mix(c, moss_color * (0.8 + 0.4 * orm.b), m);
	vec3 emis = vec3(0.0);
	if (ember > 0.0) {
		float fl = 0.75 + 0.25 * sin(TIME * 1.7 + dot(VERTEX, vec3(3.1, 1.7, 2.3)));
		emis = ember_color * t.a * ember * fl;
	}
	float rough = orm.g * mix(1.0, 1.08, m);
	float met = 0.0;
	float nm_depth = normal_scale * (1.0 - 0.4 * m);
	if (cover_any()) {
		// (the cover's wet replaces the lighting's own wetness: one darkening, not two)
		Cover cv;
		cv.a = cv_a;
		cv.b = cv_b;
		cv.c = cv_c;
		cv.d = cv_d;
		cv.gy = -1000.0;
		vec3 gn = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
		vec3 n = gn;
		vec3 c0 = c;
		cover_surface(cv, v_wp, gn, clamp((1.0 - ao) * 0.7 + orm.b * 0.5, 0.0, 1.0), 0.85, 0.0, c, rough, met, emis, n);
		float k = clamp(length(c - c0) * 2.5, 0.0, 1.0);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, k));
		nm_depth *= 1.0 - k;
	} else {
		float wet = clamp(wetness, 0.0, 1.0) * (0.5 + 0.5 * orm.b);
		c *= 1.0 - 0.35 * wet;
		rough = mix(orm.g, 0.35, wet) * mix(1.0, 1.08, m);
	}
	ALBEDO = c;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = rough;
	METALLIC = met;
	SPECULAR = spec;
	NORMAL_MAP = textureGrad(normal_tex, UV, uv_dx, uv_dy).rgb;
	NORMAL_MAP_DEPTH = nm_depth;
	RIM = rim;
	RIM_TINT = rim_tint;
	EMISSION = emis;
}
