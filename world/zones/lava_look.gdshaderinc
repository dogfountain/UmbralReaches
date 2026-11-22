// The one look of molten rock (Luke, 22 Nov: "why are there different types of lava, if there is a certain type of thing, it
// needs to be universal"). Every lava surface takes its colour and its glow from here:
//   the rift's lake (lava.gdshader), the lavafalls, their splash pools and the boils (lava_works.gd FALL_SHADER / POOL_SHADER),
//   the molten seams and the crater's cracks (rift/features.gd FISSURE_SHADER), the Cinder Way's ember rock (crossing.gd
//   coal_mat: LavaWorks.HOT in GDScript, kept equal to LAVA_HOT).
// The values are the lake's as it was tuned in play (lava.gd's overrides, 16-21 Nov): a river of dark crust rafts with fire
// between them, deep red at the edges, orange, then yellow in the open channel, white-hot only in its core.
const vec3 LAVA_CRUST = vec3(0.07, 0.025, 0.03);
const vec3 LAVA_HOT = vec3(1.0, 0.24, 0.035);
const vec3 LAVA_CORE = vec3(1.0, 0.6, 0.18);
const vec3 LAVA_WHITE = vec3(1.0, 0.84, 0.55);
const float LAVA_ENERGY = 5.8;

// Molten rock's colour at heat 0 (just liquid: a deep red) .. 1 (the open channel: yellow), before its glow.
vec3 lava_ramp(float heat) {
	vec3 r = mix(LAVA_HOT * vec3(0.55, 0.3, 0.4), LAVA_HOT, smoothstep(0.0, 0.45, heat));
	return mix(r, LAVA_CORE, smoothstep(0.45, 0.9, heat));
}

// Its glow (HDR radiance: an EMISSION on a lit surface, or the ALBEDO of an unshaded one) at heat 0..1: the lake's open lava.
vec3 lava_glow(float heat) {
	return lava_ramp(heat) * LAVA_ENERGY * mix(0.2, 1.0, heat);
}
