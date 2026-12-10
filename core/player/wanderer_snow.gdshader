// Snow settled on the wanderer's cloth (WandererLook.weather): a pass over WA_Cloth (next_pass, only while snow > 0) that lays a
// pale, patchy cover on what faces the sky (the hood's crown, the mantle on the shoulders, the tops of the sleeves). Same skinned
// vertices as the cloth beneath, so it rides every fold; nothing is drawn where the cloth faces sideways or down.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://core/anim/cloth_push.gdshaderinc"
#include "res://core/anim/robe_sim.gdshaderinc"

uniform float snow : hint_range(0.0, 1.0) = 0.0;

varying vec3 wp;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	vec3 robe_out;
	float robe_lim;
	float robe_lay = robe_embed(VERTEX, NORMAL, TANGENT, BINORMAL, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, robe_out, robe_lim);   // the skirt where its simulation put it
	cloth_push(VERTEX, NORMAL, TANGENT, BINORMAL, robe_push_weight(CUSTOM0), robe_deep_out(CUSTOM0), robe_lay, robe_out, robe_lim);     // on the cloth exactly as it is drawn (pushed out of the body)
	VERTEX += NORMAL * 0.005;   // a hair outside the cloth it lies on (a coplanar pass fails the depth test)
	wp = VERTEX;                // the model's own space: the patches ride the body, they do not swim as he walks or turns
}

void fragment() {
	float up = smoothstep(0.22, 0.7, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz).y)
		* smoothstep(1.1, 1.3, wp.y);     // the hood and the shoulders (the model stands on its origin): a blown hem is not a ledge   // the drawn (skinned) normal, in the world
	float n = vnoise(wp * 9.0) * 0.6 + vnoise(wp * 23.0) * 0.4;
	float cover = clamp(snow * 1.45 - (1.0 - up) * 1.0 - (1.0 - n) * 0.65, 0.0, 1.0);
	ALBEDO = vec3(0.80, 0.83, 0.88);
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
	ALPHA = cover * up;
}
