// HALF THE DEPTH FOG, BY HAND, FOR THE FAR WAYFINDING MARKS (30 Nov, the visuals audit LL-57). The landmark glows, the vista
// beacons and the unkindled-fire glints are drawn with fog_disabled (an additive mark the engine fogs turns into a grey smear),
// so they never receded: a beacon at 80 m and one at 400 m read equally near. Each now keeps half of what the depth fog would take
// at its distance: still a beacon, but placed in depth.
// The engine's depth fog is density x smoothstep(begin, end, d)^curve (Godot's scene_forward_clustered.glsl fog_process); the
// numbers are core/world/atmosphere.gd FOG_BEGIN 30, FOG_END 520, FOG_CURVE 0.8 and its fog_density 0.9. Change them together.
// (The weather's mist pulls fog_depth_begin in; these marks keep the clear-night ramp: they are what you steer by in a mist.)
#ifndef UMBRAL_FAR_FOG_INC
#define UMBRAL_FAR_FOG_INC
const float FAR_FOG_BEGIN = 30.0;
const float FAR_FOG_END = 520.0;
const float FAR_FOG_CURVE = 0.8;
const float FAR_FOG_DENSITY = 0.9;

// what the depth fog would take at `d` metres (0 clear .. 0.9)
float far_fog_amount(float d) {
	return pow(smoothstep(FAR_FOG_BEGIN, FAR_FOG_END, d), FAR_FOG_CURVE) * FAR_FOG_DENSITY;
}

// the share a far mark keeps: 1 near, 0.55 at the far plane (half the fog's 0.9)
float far_fog_keep(float d) {
	return 1.0 - 0.5 * far_fog_amount(d);
}
#endif
