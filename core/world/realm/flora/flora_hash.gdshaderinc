// Per-plant hashes on world positions (30 Nov, the visuals audit LL-51). They were fract(sin(dot(org.xz, ...)) * 43758.5453): with
// the Realm ~1100 m across the sine's argument reaches ~1.6e5, where fp32 steps are ~0.016 rad, so the thinning order and the
// hue lean lost their randomness toward the Realm's edges. The sin-free Hoskins hash the ground uses (realm_ground.gdshaderinc).
// The bark and the leaves of one tree read the same `flora_keep(org)`, so they thin together as before.
#ifndef UMBRAL_FLORA_HASH_INC
#define UMBRAL_FLORA_HASH_INC
float flora_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
// the thinning order of a plant (was the 12.9898 / 78.233 sine)
float flora_keep(vec2 org_xz) {
	return flora_hash(org_xz);
}
// the hue lean of a plant (was the 41.37 / 289.11 sine): a second, independent stream
float flora_lean(vec2 org_xz) {
	return flora_hash(org_xz + vec2(173.31, 91.7));
}
// (30 Nov, LL-52) The screen dither every flora fade and LOD hand-over shares: interleaved gradient noise on the pixel. With a
// temporal resolve on (taa_on 1: TAA, or FSR 2 below 1:1; zone.gd _apply_aa) the pattern moves each frame (Jimenez's 5.588238 px
// step, 64 frames round) so the resolve averages it to a smooth fade; without one it stays still (a moving pattern would crawl).
// TIME stands in for a frame counter (60 steps a second; at another frame rate some steps repeat or skip, which the noise allows).
// Every caller reads the same value for a pixel, so a LOD hand-over stays complementary.
global uniform float taa_on;
float flora_ign(vec2 fragcoord) {
	vec2 fc = fragcoord + 5.588238 * mod(floor(TIME * 60.0), 64.0) * taa_on;
	return fract(52.9829189 * fract(dot(fc, vec2(0.06711056, 0.00583715))));
}
#endif
