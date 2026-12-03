// A Blender tree's LOD hand-over, in its shader (flora_emit.gd _batch; docs/world_aaa/flora_blender.md). Each LOD's material carries
// lod_band = (fade in from, fully in at, fade out from, gone at), metres from the camera to the tree's root; 0 = no band (a tree drawn
// whole: the places' overgrowth, the warm-up). Across a hand-over the outgoing LOD keeps the pixels whose interleaved-gradient value
// is at or over the hand-over's progress and the incoming one keeps exactly the rest: never a pixel twice, never one empty, nothing
// blended. The distance is to flora_cam (the main camera, written each frame by flora_cam.gd) so a shadow pass, whose camera is the
// light, cuts the same pixels' trees as the view.
#ifndef UMBRAL_FLORA_LOD_INC
#define UMBRAL_FLORA_LOD_INC
#include "res://core/world/realm/flora/flora_hash.gdshaderinc"     // flora_ign (the shared dither, LL-52)
global uniform vec3 flora_cam;
uniform vec4 lod_band = vec4(0.0);

float flora_lod_dist(vec3 org) {
	return distance(org, flora_cam);
}

bool flora_lod_cut(float d, vec2 fragcoord) {
	if (lod_band.w <= 0.0) {
		return false;
	}
	float ign = flora_ign(fragcoord);
	if (lod_band.y > lod_band.x && ign >= smoothstep(lod_band.x, lod_band.y, d)) {
		return true;                                       // coming in: only what the outgoing LOD has given up
	}
	return ign < smoothstep(lod_band.z, lod_band.w, d);    // going out: give up the lowest values first
}

// How much of this LOD the hand-over keeps at d (0 gone .. 1 whole): the leaf cards' far hand-overs fade by it instead of the dither
// (flora_leaf.gdshader: past FLORA_LOD_SMOOTH m the screen dither, still without a temporal resolve, drew a hatched rim round every
// crown where only one LOD's outline covers the sky, 1 Dec)
const float FLORA_LOD_SMOOTH = 50.0;
float flora_lod_keep(float d) {
	if (lod_band.w <= 0.0) {
		return 1.0;
	}
	float k = 1.0 - smoothstep(lod_band.z, lod_band.w, d);
	if (lod_band.y > lod_band.x) {
		k *= smoothstep(lod_band.x, lod_band.y, d);
	}
	return k;
}
#endif
