shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix;
// The plunge pool's skin of white over the realm water: a disc (UV 0..1) with the fall's landing at `impact`
// (disc coordinates, -1..1). Rings spread from it, foam boils and thins outward, the edges break up against
// the banks, and a few glints of cold teal (the pool's own luminous algae) drift on the dark. LIT (30 Nov, the visuals audit LL-61:
// a fixed unlit white that ignored the moon, the weather and the eclipse): the foam takes the light like the fall above it, a small
// self glow keeps it readable; the algae glints are the one thing that shines.

uniform vec2 impact = vec2(0.0, -0.45);
uniform vec3 foam : source_color = vec3(0.84, 0.97, 1.0);
uniform vec3 glow : source_color = vec3(0.10, 0.85, 0.72);
uniform float gain = 0.72;
uniform sampler2D lace_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;      // the realm water's foam lace (water_flow.gd patterns())

float hs(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float ns(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hs(i), hs(i + vec2(1.0, 0.0)), f.x), mix(hs(i + vec2(0.0, 1.0)), hs(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float d = length(c - impact);
	float edge = 1.0 - smoothstep(0.78, 1.0, r + 0.12 * ns(c * 6.0));
	float boil = ns(c * 9.0 + vec2(0.0, TIME * 1.6)) * 0.6 + ns(c * 19.0 - vec2(TIME * 1.1, 0.0)) * 0.45;
	float core = (1.0 - smoothstep(0.05, 0.5, d)) * smoothstep(0.38, 0.8, boil + 0.35);
	float rings = 0.0;
	for (int i = 0; i < 3; i++) {
		float ph = fract(TIME * 0.42 + float(i) / 3.0);
		rings += (1.0 - smoothstep(0.0, 0.03, abs(d - ph * 0.9))) * (1.0 - ph) * (1.0 - ph);      // (reversed edges: undefined in GLSL)
	}
	float shore = smoothstep(0.62, 0.86, r) * (1.0 - smoothstep(0.86, 0.99, r)) * smoothstep(0.5, 0.8, ns(c * 14.0 + TIME * 0.2));
	// a glint per cell, each on its own clock, fading in and out (30 Nov, the assets audit: one floor(TIME * 0.7) re-seeded every
	// glint on the same frame every 1.43 s: a pop, not a twinkle)
	vec2 gc = floor(c * 22.0);
	float gt = TIME * 0.7 + hs(gc) * 7.0;
	vec2 gf = fract(c * 22.0) - 0.5;                      // (24 Dec: a lit cell drew as a hard teal square; a round soft glint inside it now)
	float gl = step(0.975, hs(gc + floor(gt) * 17.0)) * (1.0 - smoothstep(0.03, 0.16, length(gf))) * sin(fract(gt) * 3.14159) * (0.4 + 0.6 * sin(TIME * 2.0 + hs(gc) * 20.0));
	// the white is torn into the water's own lace (24 Dec: smooth pale patches on a pool whose own foam is threads)
	float lc = texture(lace_tex, c * 3.1 + vec2(TIME * 0.02, -TIME * 0.03)).r;
	core *= 0.35 + 0.65 * smoothstep(0.45, 0.8, lc);
	rings *= smoothstep(0.4, 0.8, lc);
	shore *= smoothstep(0.55, 0.9, lc);
	vec3 col = foam * (core * 0.9 + rings * 0.5 + shore * 0.45);
	col += glow * max(gl, 0.0) * 0.7 * smoothstep(0.35, 0.8, r);
	float a = (core * 0.85 + rings * 0.4 + shore * 0.5 + max(gl, 0.0) * 0.6) * edge;
	vec3 alg = glow * max(gl, 0.0) * 0.7 * smoothstep(0.35, 0.8, r);
	ALBEDO = clamp(col - alg, 0.0, 1.0) * gain;
	EMISSION = clamp(col - alg, 0.0, 1.0) * gain * 0.12 + alg * gain;
	ROUGHNESS = 0.6;
	ALPHA = clamp(a, 0.0, 0.9);
}
