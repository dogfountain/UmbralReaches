shader_type spatial;
// The puddles beside the ways (ground_marks.gd): the StandardMaterial they had (a dark glassy pool, the vertex alpha thinning it
// to nothing at its rim) and the wading rings (ripples.gdshaderinc) on its normal, so a step through one rings it (W29, 30 Nov:
// the rings were drawn only by the lakes and the weather's cover water, never by these meshes).
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
#include "res://core/world/reactive/ripples.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.04, 0.06, 0.09, 0.8);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tint.rgb * COLOR.rgb;
	ALPHA = tint.a * COLOR.a;
	ROUGHNESS = 0.02;
	METALLIC = 0.0;
	SPECULAR = 1.0;
	if (ripple_n > 0.5) {
		vec3 rp = ripple_at(v_world.xz);
		vec3 n_world = normalize(vec3(-rp.x * 6.0, 1.0, -rp.y * 6.0));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	}
}
