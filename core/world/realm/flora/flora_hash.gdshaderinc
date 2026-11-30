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
#endif
