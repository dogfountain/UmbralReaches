shader_type spatial;
// Cart ruts along the ways (ground_marks.gd): strips 0.6 m wide following the land. A wheel's track pressed into the earth with the soil
// squeezed up at its sides, its walls lit by the moon and the lanterns (it was a flat brown stripe), broken by stones and grass; in the
// rain it goes dark and slick and water stands in its low runs; under snow and ash it is buried with the road.
// UV: x across -1..1, y metres along. UV2: the world's xz across. COLOR.a how deep the wheels pressed here (0 past the strip's edge).
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec3 earth = vec3(0.075, 0.05, 0.032);
global uniform float wetness;

varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// the pressed profile across the track, metres: the wheel's tread down, a lip of soil either side
float prof(float x) {
	float ax = abs(x);
	return -0.05 * (1.0 - smoothstep(0.35, 0.62, ax)) + 0.028 * smoothstep(0.5, 0.7, ax) * (1.0 - smoothstep(0.72, 1.0, ax));
}

void fragment() {
	vec2 p = v_w.xz;
	float n1 = cv_noise(p * 2.3);
	float n2 = cv_noise(p * 9.7 + 5.0);
	float x = UV.x + (cv_noise(p * 0.6 + 11.0) - 0.5) * 0.35 + (n2 - 0.5) * 0.14;      // (a wheel wanders)
	float ax = abs(x);
	float track = 1.0 - smoothstep(0.4, 0.62, ax);
	float lip = smoothstep(0.5, 0.68, ax) * (1.0 - smoothstep(0.74, 1.0, ax));
	float here = smoothstep(0.2, 0.75, COLOR.a * 1.3 + (n1 - 0.5) * 0.9 + (cv_noise(p * 0.45 + 21.0) - 0.5) * 0.7);          // it comes and goes
	float slope = (prof(x + 0.07) - prof(x - 0.07)) / (0.14 * 0.3);
	vec2 bump = cv_noise_grad(p * 9.7 + 5.0) * 0.09;
	float a = here * max(track * (0.4 + 0.3 * n2), lip * 0.4 * smoothstep(0.35, 0.75, n2)) * (1.0 - smoothstep(0.86, 1.0, abs(UV.x)));
	vec3 col = earth * mix(1.0, 0.6, track) * (0.72 + 0.56 * n2);
	float rough = 0.92;
	float wet = wetness;
	float pool = 0.0;
	if (cover_any()) {
		Cover c = cover_at(v_w);
		wet = max(wet, smoothstep(0.02, 0.4, c.a.g));
		a *= 1.0 - smoothstep(0.08, 0.35, max(c.a.r, c.a.b));
	}
	if (wet > 0.01) {
		col *= 1.0 - 0.45 * wet;
		rough = mix(rough, 0.35, wet);
		pool = track * smoothstep(0.5, 0.68, wet * 0.55 + (cv_noise(p * 0.7 + 3.0) - 0.4) * 0.7);
		col = mix(col, vec3(0.012, 0.013, 0.015), pool);
		rough = mix(rough, 0.05, pool);
		a = max(a, pool * here * 0.9);
	}
	vec3 nw = normalize(vec3(-UV2.x * slope - bump.x, 1.0, -UV2.y * slope - bump.y));
	nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), pool));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.5, max(wet * 0.6, pool));
	ALPHA = clamp(a, 0.0, 1.0);
}
