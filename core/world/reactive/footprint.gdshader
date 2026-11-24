shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_burley, specular_schlick_ggx;
// Footprints (core/world/reactive/footprints.gd): a pool of flat quads lying on the ground, one per print. The shape and the ground
// it is pressed in come from INSTANCE_CUSTOM:
//   x  shape + 10 * ground      shape 0 left boot, 1 right boot, 2 hoof;   ground 0 earth, 1 mud, 2 ash, 3 salt, 4 rime
//   y  laid at (seconds on the reactive clock)    z  life (s)    w  a seed
// Prints fade with age and with distance; wet ground (the `wetness` global) darkens them and gives mud a sheen; a rime-white
// night (`frost`) makes any print a crisp dark mark in the white.

global uniform float wetness;
global uniform float frost;

uniform float now = 0.0;

varying vec4 v_c;
varying float v_cam_d;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_d = distance(w, CAMERA_POSITION_WORLD);
}

float ell(vec2 p, vec2 c, vec2 r) {
	vec2 q = (p - c) / r;
	return 1.0 - smoothstep(0.55, 1.0, dot(q, q));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;               // -1..1, +y is the walker's forward
	p.y = -p.y;
	float g = floor(v_c.x / 10.0 + 0.01);
	float shape = v_c.x - 10.0 * g;
	float age = now - v_c.y;
	float life = max(v_c.z, 0.01);
	float keep = 1.0 - smoothstep(life * 0.55, life, age);
	keep *= 1.0 - smoothstep(26.0, 38.0, v_cam_d);
	keep *= smoothstep(0.0, 0.08, age);     // pressed in over a moment, not flashed on
	float m = 0.0;
	if (shape > 1.5) {
		// a hoof: a rounded U open at the heel
		float outer = ell(p, vec2(0.0, 0.05), vec2(0.78, 0.92));
		float inner = ell(p, vec2(0.0, -0.3), vec2(0.42, 0.62));
		m = clamp(outer - inner * 0.92, 0.0, 1.0);
		m += 0.5 * ell(p, vec2(0.0, 0.55), vec2(0.22, 0.2));      // the toe's bite
	} else {
		float side = shape < 0.5 ? -1.0 : 1.0;
		vec2 q = vec2(p.x - side * 0.04 * (p.y + 1.0), p.y);
		// a boot sole: a broad ball and a narrower heel, a waist between
		float ball = ell(q, vec2(0.0, 0.42), vec2(0.62, 0.55));
		float heel = ell(q, vec2(0.0, -0.58), vec2(0.42, 0.36));
		float waist = ell(q, vec2(0.04 * side, -0.05), vec2(0.4, 0.42));
		m = max(max(ball, heel), waist);
		m *= 1.0 - 0.45 * smoothstep(0.1, 0.0, abs(q.y + 0.1)) * step(0.55, abs(q.x) + 0.2);   // an instep notch
	}
	float core = smoothstep(0.35, 0.8, m);
	float wet = clamp(wetness, 0.0, 1.0);
	vec3 col = vec3(0.03, 0.026, 0.024);
	float a = 0.3 + 0.45 * wet;
	float rough = 0.9;
	if (g > 3.5 || (frost > 0.35 && g < 2.5)) {
		col = vec3(0.02, 0.025, 0.04);        // rime: a dark crisp mark in the white
		a = 0.85;
		rough = 0.55;
		m = smoothstep(0.2, 0.55, m);
	} else if (g > 0.5 && g < 1.5) {
		col = mix(vec3(0.04, 0.03, 0.024), vec3(0.016, 0.014, 0.015), core);   // mud: a dark press and a raised rim
		a = 0.75 + 0.2 * wet;
		rough = mix(0.5, 0.12, wet);
	} else if (g > 1.5 && g < 2.5) {
		col = vec3(0.012, 0.012, 0.014);      // ash: the grey crust broken to the dark under it, soft-edged
		a = 0.62;
		m = smoothstep(0.0, 0.7, m);
	} else if (g > 2.5 && g < 3.5) {
		col = vec3(0.10, 0.11, 0.13);         // salt: a shade under the pale crust
		a = 0.5;
		m = smoothstep(0.0, 0.6, m);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35 + 0.4 * wet;
	ALPHA = clamp(m * a * keep, 0.0, 1.0);
}
