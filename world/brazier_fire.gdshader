shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/weather/wind.gdshaderinc"
// A brazier's flame (30 Nov, W32: "the fire is blinding and does not look like a real fire"; it was two crossed cards of one soft
// tongue over 26 additive discs). One card turned to the camera about Y (no crossed-card seam from any side), drawing three tongues
// of their own heights and phases on domain-warped noise that rises through them: a hot pale core low and central, orange body,
// deep red tips that break up into licks before they fade. Additive, so the colour is ALBEDO * ALPHA; `intensity` keeps the brightest
// texel under the grade's glow threshold (1.15, umbral-donts) except where the inner card lies over the core.

uniform float seed = 0.0;
uniform float intensity = 0.62;
uniform float speed = 1.0;
uniform float tongues = 5.0;              // 1 for the small hot inner card (up to 5)
uniform vec3 c_core : source_color = vec3(1.0, 0.84, 0.56);
uniform vec3 c_hot : source_color = vec3(1.0, 0.54, 0.15);
uniform vec3 c_mid : source_color = vec3(0.9, 0.24, 0.045);
uniform vec3 c_tip : source_color = vec3(0.32, 0.045, 0.015);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return s;
}

void vertex() {
	// turned to the camera about Y, keeping the node's scale
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	to_cam.y = 0.0;
	vec3 fwd = length(to_cam) > 0.001 ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(up, fwd));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	// the flame leans with the weather's wind, more at the tips
	float rise = 1.0 - UV.y;
	vec2 wd = wx_dir();
	float lean = (wind_strength - 0.15) * 1.0 + wx_shear * 0.7 + wind_turbulence * 0.15 * sin(TIME * 7.0 + rise * 5.0 + seed);
	vec3 w = vec3(wd.x, 0.0, wd.y) * max(lean, 0.0) * rise * rise * 0.6;
	vec3 world = MODEL_MATRIX[3].xyz + right * VERTEX.x * sx + up * VERTEX.y * sy + w;
	VERTEX = world;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV;
	float rise = 1.0 - uv.y;
	float t = TIME * speed + seed * 13.0;
	// domain-warped noise rising through the flame
	vec2 p = vec2(uv.x * 2.4, rise * 2.6 - t * 1.9);
	float warp = fbm(p * 0.8 + vec2(seed, t * 0.25));
	float n = fbm(p + vec2(warp * 1.6, warp));
	float body = 0.0;
	float n_t = clamp(tongues, 1.0, 5.0);
	// the whole flame bends and merges: x warped by noise that grows with height (a ragged fire, not a row of cones)
	float xw = uv.x + (fbm(vec2(rise * 2.6 - t * 1.4, seed * 2.0 + 5.0)) - 0.5) * 0.34 * rise;
	for (int i = 0; i < 5; i++) {
		if (float(i) >= n_t) break;
		float fi = float(i);
		float j = hash(vec2(fi, seed + 1.0));                                    // each tongue its own place, width and reach
		float c = n_t < 1.5 ? 0.5 : 0.5 + (fi / max(n_t - 1.0, 1.0) - 0.5) * 0.5 + (j - 0.5) * 0.08;
		float centre = 1.0 - abs(c - 0.5) * 2.2;
		float h = n_t < 1.5 ? 0.8 : 0.5 + 0.42 * centre + 0.12 * j;
		float sway = (n - 0.5) * 0.18 * rise + 0.035 * sin(t * (2.3 + fi * 0.7) + fi * 4.0 + j * 6.0) * rise;
		// a tongue narrows to a point (a rounded top read as an arch, the first after-stills), its height licking up and down
		float hh = h * (0.82 + 0.3 * fbm(vec2(fi * 3.1, t * 1.7)));
		float wdt = (n_t < 1.5 ? 0.25 : 0.1 + 0.09 * centre + 0.04 * j) * max(1.0 - rise / hh, 0.0) * (1.0 + 0.35 * (n - 0.5));
		float dx = abs(xw - c - sway) / max(wdt, 0.001);
		float tongue = clamp(1.0 - dx, 0.0, 1.0);
		tongue = tongue * tongue * (3.0 - 2.0 * tongue);
		tongue *= smoothstep(0.0, 0.07, rise) * (1.0 - smoothstep(hh * 0.7, hh, rise + (n - 0.5) * 0.25));
		body = max(body, tongue) + tongue * 0.25 * body;                        // where two tongues cross, a little brighter
	}
	// the tongues break into licks as they rise
	body *= smoothstep(0.22, 0.58, n + 0.66 - rise * 0.85);
	float core = clamp(body * (1.0 - smoothstep(0.08, 0.5, rise)) * (1.0 - abs(uv.x - 0.5) * 2.4), 0.0, 1.0);
	float temp = clamp(body * (1.05 - rise * 0.95) + core * 0.6, 0.0, 1.0);
	vec3 col = mix(c_tip, c_mid, smoothstep(0.05, 0.35, temp));
	col = mix(col, c_hot, smoothstep(0.35, 0.7, temp));
	col = mix(col, c_core, smoothstep(0.72, 0.98, temp));
	// the card's own edges never show (the tallest licks ran into its top: a straight cut in the first after-still)
	float a = smoothstep(0.02, 0.32, body) * (1.0 - smoothstep(0.86, 0.99, rise)) * smoothstep(0.0, 0.1, uv.x) * (1.0 - smoothstep(0.9, 1.0, uv.x));
	ALBEDO = col * intensity;
	ALPHA = a;
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
