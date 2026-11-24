shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// The plunge pool's skin of white over the realm water: a disc (UV 0..1) with the fall's landing at `impact`
// (disc coordinates, -1..1). Rings spread from it, foam boils and thins outward, the edges break up against
// the banks, and a few glints of cold teal (the pool's own luminous algae) drift on the dark.

uniform vec2 impact = vec2(0.0, -0.45);
uniform vec3 foam : source_color = vec3(0.84, 0.97, 1.0);
uniform vec3 glow : source_color = vec3(0.10, 0.85, 0.72);
uniform float gain = 0.72;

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
		rings += smoothstep(0.03, 0.0, abs(d - ph * 0.9)) * (1.0 - ph) * (1.0 - ph);
	}
	float shore = smoothstep(0.62, 0.86, r) * (1.0 - smoothstep(0.86, 0.99, r)) * smoothstep(0.5, 0.8, ns(c * 14.0 + TIME * 0.2));
	float gl = step(0.975, hs(floor(c * 22.0 + floor(TIME * 0.7)))) * (0.4 + 0.6 * sin(TIME * 2.0 + hs(floor(c * 22.0)) * 20.0));
	vec3 col = foam * (core * 0.9 + rings * 0.5 + shore * 0.45);
	col += glow * max(gl, 0.0) * 0.7 * smoothstep(0.35, 0.8, r);
	float a = (core * 0.85 + rings * 0.4 + shore * 0.5 + max(gl, 0.0) * 0.6) * edge;
	ALBEDO = clamp(col, 0.0, 1.0) * gain;
	ALPHA = clamp(a, 0.0, 0.9);
}
