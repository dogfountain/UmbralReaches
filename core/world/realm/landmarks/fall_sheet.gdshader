shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix, specular_schlick_ggx;
// The Falling Mountain's water: one stage of the fall as a vertical ribbon (UV.x across, UV.y the metres down
// from the stage's top, `len` its length). Moonlit white water over sapphire and teal depth: thin and clear at the
// lip, torn by the middle (holes the dark rock shows through), thickening to a boil of foam at the foot, and at
// the ledge where the stage above lands (`top_foam`). LIT, with a small glow of its own (30 Nov, the visuals audit LL-59: it was
// unshaded, ~0.7 of white at any moon, the eclipse included; the vistas' veil falls and the well's fall are lit plus a small glow,
// and now all three are one model): the moon, the weather and the eclipse light it, `self_glow` keeps it readable as moving water.

uniform float len = 24.0;
uniform float speed = 9.5;
uniform float top_foam = 0.0;                         // 1: this stage starts in the splash of the one above
uniform float foot_foam = 1.0;
uniform float gain = 0.78;
uniform float self_glow = 0.14;                      // the small glow over the lit water (veil_fall 0.3, well 0.12)
uniform vec3 deep : source_color = vec3(0.015, 0.13, 0.30);       // sapphire
uniform vec3 teal : source_color = vec3(0.04, 0.42, 0.52);        // teal
uniform vec3 foam : source_color = vec3(0.86, 0.97, 1.0);         // moonlit white
uniform vec3 moon : source_color = vec3(0.70, 0.78, 1.0);         // the glints' cold violet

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
	float u = UV.x;
	float m = UV.y;
	float mf = clamp(m / len, 0.0, 1.0);
	float t = TIME * speed;
	float lip = smoothstep(0.0, 0.28, mf);                         // 0 at the lip: thin, narrow, clear
	float edge_w = mix(0.34, 0.10, lip);
	float edge = smoothstep(0.0, edge_w, u) * (1.0 - smoothstep(1.0 - edge_w, 1.0, u));      // (reversed smoothstep edges are undefined in GLSL)
	// long fine streaks pouring down, two scales
	float s1 = ns(vec2(u * 11.0, (m - t) * 0.16));
	float s2 = ns(vec2(u * 29.0 + 4.0, (m - t * 1.18) * 0.34));
	float streak = smoothstep(0.3, 0.9, s1 * 0.55 + s2 * 0.5);
	// the middle is broken: slow clots of water with the rock between
	float clot = ns(vec2(u * 4.2 + 7.0, (m - t * 0.55) * 0.085));
	float hole = smoothstep(0.58, 0.82, clot) * smoothstep(0.12, 0.45, mf) * (1.0 - smoothstep(0.8, 0.96, mf));
	// foam: the top splash, the boiling foot
	float fn = ns(vec2(u * 13.0, m * 0.9 - TIME * 3.0));
	float foot = smoothstep(0.80, 1.0, mf) * foot_foam * (0.55 + 0.7 * fn);
	float top = (1.0 - smoothstep(0.0, 0.1, mf)) * top_foam * (0.5 + 0.7 * fn);
	float lipf = (1.0 - smoothstep(0.0, 0.035, mf)) * (1.0 - top_foam) * 0.55;
	float fo = clamp(foot + top + lipf + streak * 0.28 * lip, 0.0, 1.0);
	// moon glints on the running water
	// (1 Dec, the tour: a lit cell drew as a hard pale rectangle) each glint a soft short streak inside its cell, not the cell itself
	vec2 gq = vec2(u * 46.0, (m - t * 0.7) * 2.6);
	vec2 gf = fract(gq) - 0.5;
	float gs = (1.0 - smoothstep(0.08, 0.32, abs(gf.x))) * (1.0 - smoothstep(0.1, 0.42, abs(gf.y)));
	float gl = step(0.955, hs(floor(gq))) * gs * (0.45 + 0.55 * sin(TIME * 6.0 + u * 40.0));
	vec3 col = mix(deep, teal, streak * 0.8 + 0.1);
	col = mix(col, foam, fo);
	col += moon * max(gl, 0.0) * 0.55 * lip;
	float a = (0.30 + 0.5 * streak + fo * 0.5) * edge * (1.0 - hole * 0.92);
	a *= mix(1.0, smoothstep(0.0, 0.45, len - m + 0.18 * (ns(vec2(u * 24.0, TIME * 5.0)) - 0.3)), top_foam);      // the last stage melts into its splash on the pool, not cut straight
	ALBEDO = col * gain;
	EMISSION = col * gain * self_glow;
	ROUGHNESS = 0.18;
	SPECULAR = 0.5;
	ALPHA = clamp(a, 0.0, 0.93);
}
