shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;
// CLOUD SHADOWS (24 Nov AAA night pass; core/world/night_air.gd). A wide quad high over the camera drawn ONLY into the moon's
// shadow map (cast_shadow SHADOWS_ONLY), holes cut by world-space noise that drifts with the clouds: moonlit patches and shadow
// sweep across the land and through the volumetric fog (the froxels read the same shadow map), so the shafts sweep too. The way
// RDR2's world cloud map and Ghost of Yotei's light-space cloud shadows work, built from the light the night already has.
// Cost: one quad in the moon's two shadow splits (a few ALU and a discard per shadow-map texel), nothing in the main pass.

uniform float cover = 0.0;              // 0..1 the share of the sky that is cloud (WxState.light.cloud_cover)
uniform vec2 offset = vec2(0.0);        // world m the cloud field has travelled (integrated from cloud_speed / cloud_dir)
uniform float scale = 0.0085;           // 1/m: cloud cells ~120 m
uniform float soft = 0.16;              // the width of a cloud's dithered edge (in noise units): soft penumbrae under PCSS

varying vec3 wpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (wpos.xz - offset) * scale;
	float n = vnoise(p) * 0.55 + vnoise(p * 2.3 + 3.7) * 0.3 + vnoise(p * 5.1 + 1.3) * 0.15;
	float k = smoothstep(1.0 - cover - soft, 1.0 - cover + soft, n);
	// dither the edge (stable in world space): PCSS blurs the dots into a soft penumbra
	if (k < hash12(floor(wpos.xz * 4.0))) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
