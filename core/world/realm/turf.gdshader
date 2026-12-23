shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Turf on a built mound or bank (a barrow, an earthwork): the land's own turf layer (art/textures/land_albedo.png, the library
// tools/terrain_library.py builds; layer 0 "turf", its realm_ground scale and gain), world-triplanar so a mound of any size keeps the
// land's grain. (30 Nov tour, 119/147/149: the King's Barrow was the daub set with no albedo, flat grey; the wayside barrows took the
// old teal-and-navy "ground" texture, which read as glossy black domes.) No vertex colour: the barrow's model carries a dark tone in it
// (the first pass multiplied it in and drew the mound near black). The weather's cover lies on it as on the land round it.

#include "res://core/weather/surface_cover.gdshaderinc"

uniform sampler2DArray alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nrm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer = 0.0;
uniform float tiles = 0.42;                       // tiles a metre (realm_ground layer_scale(0))
uniform vec3 gain = vec3(1.87, 1.9, 1.73);        // as the land draws it: realm_ground layer_gain(0) x tint 0.9 x brightness 1.6

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec4 tri(sampler2DArray s, vec3 p, vec3 w) {
	return texture(s, vec3(p.xz, layer)) * w.y + texture(s, vec3(p.xy, layer)) * w.z + texture(s, vec3(p.zy, layer)) * w.x;
}

void fragment() {
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= dot(w, vec3(1.0));
	vec3 p = wp * tiles;
	vec4 a = tri(alb, p, w);
	vec4 n = tri(nrm, p, w);                      // b roughness, a AO (the library's packing)
	ALBEDO = a.rgb * gain;
	ROUGHNESS = max(n.b, 0.8);
	AO = mix(1.0, n.a, 0.85);                     // as the land: crevices take the ambient only
	AO_LIGHT_AFFECT = 0.0;
	if (cover_any()) {
		vec3 c_alb = ALBEDO;
		float c_rough = ROUGHNESS;
		float c_metal = 0.0;
		vec3 c_emis = vec3(0.0);
		vec3 up = normalize(wn);
		vec3 c_n = up;
		cover_surface(cover_at(wp), wp, up, 1.0 - n.a, 1.0, 0.25, c_alb, c_rough, c_metal, c_emis, c_n);
		ALBEDO = c_alb;
		ROUGHNESS = c_rough;
		EMISSION = c_emis;
		NORMAL = normalize((VIEW_MATRIX * vec4(c_n, 0.0)).xyz);
	}
}
