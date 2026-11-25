// The trample field (core/world/reactive/trample_sim.gd): a 64 m square of the ground round the camera, wrapped like a torus,
// that remembers where something walked. RG = the way the grass was pushed (world xz, 0..1 of a full lean), B = how flat it was
// trodden, both spring back over seconds (the sim's decay). Read it in a vertex shader: `trample_at(world_xz, camera_pos)`.
// trample_on is 0 until the sim runs (menus, interiors, tests): nothing is read then.
#ifndef UMBRAL_TRAMPLE_INC
#define UMBRAL_TRAMPLE_INC
global uniform sampler2D trample_tex;
global uniform float trample_on;

const float TRAMPLE_WIN = 64.0;     // = ReactiveQuality.WINDOW

vec3 trample_at(vec2 wxz, vec3 cam) {
	if (trample_on < 0.5) {
		return vec3(0.0);
	}
	float k = 1.0 - smoothstep(22.0, 29.0, distance(wxz, cam.xz));
	if (k <= 0.0) {
		return vec3(0.0);
	}
	vec4 t = textureLod(trample_tex, fract(wxz / TRAMPLE_WIN), 0.0);
	return t.rgb * k;
}
#endif
