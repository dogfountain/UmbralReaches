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
#endif
