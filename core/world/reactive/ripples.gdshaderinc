// Wading rings (core/world/reactive/ripples.gd): up to 16 live rings in a 16 x 1 float texture, one texel each:
// x, z (world), born (the reactive clock, `ripple_now`), amplitude (m of surface height at the crest, 0 = free slot).
// Each ring is a short wave packet running out at 1.5 m/s: sharp at any distance from the camera (no texture to blur) and
// as cheap as the live rings are few. `ripple_at(p)` returns (d height / d x, d height / d z, height) summed over the rings.
#ifndef UMBRAL_RIPPLES_INC
#define UMBRAL_RIPPLES_INC
global uniform sampler2D ripple_ev;
global uniform float ripple_n;
global uniform float ripple_now;

vec3 ripple_at(vec2 p) {
	vec3 acc = vec3(0.0);
	int n = int(ripple_n + 0.5);
	for (int i = 0; i < 16; i++) {
		if (i >= n) {
			break;
		}
		vec4 e = texelFetch(ripple_ev, ivec2(i, 0), 0);
		float age = ripple_now - e.z;
		if (e.w <= 0.0 || age < 0.0 || age > 3.0) {
			continue;
		}
		vec2 d = p - e.xy;
		float r = length(d) + 0.0001;
		float front = 0.3 + age * 1.5;
		float x = r - front;
		float w = 0.26 + age * 0.2;
		if (abs(x) > w * 2.6) {
			continue;
		}
		float env = exp(-(x * x) / (w * w));
		float fade = 1.0 - age / 3.0;
		float amp = e.w * fade * fade * smoothstep(0.0, 0.14, age) / (1.0 + front * 1.1);   // eases in: no ring appears whole
		float k = 11.0 - age * 2.0;
		float c = cos(x * k);
		float dh = amp * env * (-k * sin(x * k) - 2.0 * x / (w * w) * c);
		acc.xy += d / r * dh;
		acc.z += amp * env * c;
	}
	return acc;
}
#endif
