shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
// A fallen star's stone still hot in its crater (weather_litter.gd crater(): the overlay on the dark basalt rock). Glowing cracks in the
// stone's own space, brightest low down where it sits in the burnt ground, cooling with `heat` (1 -> 0 over the stone's minute,
// a tween). It adds light only: the rock under it stays the world's dark stone.
instance uniform float heat = 1.0;
varying vec3 lp;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 q = lp * 3.2;
	float n = vnoise(q + vnoise(q * 1.7) * 1.5);
	float crack = 1.0 - smoothstep(0.0, 0.07, abs(n - 0.5));          // thin lines where the noise crosses its middle
	float low = 1.0 - smoothstep(-0.2, 0.6, lp.y);                     // the stone's foot, in the crater, keeps its heat longest
	float pulse = 0.85 + 0.15 * sin(TIME * 1.3 + n * 9.0);
	float h = heat * heat;
	vec3 hot = mix(vec3(0.9, 0.18, 0.03), vec3(1.0, 0.55, 0.16), h);   // deep red cooling from orange
	ALBEDO = hot * (crack * (0.35 + 0.65 * low) + 0.06 * low) * h * pulse * 1.4;
	ALBEDO *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
