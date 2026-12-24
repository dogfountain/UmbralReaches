shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://core/weather/surface_cover.gdshaderinc"
// What a fight leaves on the ground (core/world/reactive/footprints.gd `stain`): a pool of boxes, one draw, each projected onto whatever
// solid surface lies in it (the depth buffer), so a mark follows the land's triangles, a step or a slab and never sinks or hangs.
//   local axes: x across, y up, -z the way the blow or the body went.   COLOR its colour
//   INSTANCE_CUSTOM  x kind + a seed 0..1    y laid at (s, the reactive clock)    z life (s)    w strength 0..1
//   kind 0 SPLASH  blood or ichor: a lobed pool, drops thrown on ahead of it; wet and dark, it dries matt and browner, and goes from its
//                  thin edges in. Rain washes it out, snow covers it.
//   kind 1 BURN    where a body burned away: soot, pale ash, a few embers in its own colour that die in seconds
//   kind 2 SCUFF   a roll, a slide, a dragged body: torn furrows along the way, crumbs heaped at their sides
//   kind 3 BLOW    a slam or a hard landing: bruised earth, rays of thrown soil
// Cost: only the pixels inside a box; nothing at all while no mark lies (the pool is hidden).

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float now = 0.0;
uniform float far_end = 48.0;

varying flat vec4 v_c;
varying flat vec4 v_col;
varying flat vec3 v_o;
varying flat vec3 v_ax;
varying flat vec3 v_ay;
varying flat vec3 v_az;
varying flat vec3 v_h;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_col = COLOR;
	v_h = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_ax = MODEL_MATRIX[0].xyz / max(v_h.x, 1e-4);
	v_ay = MODEL_MATRIX[1].xyz / max(v_h.y, 1e-4);
	v_az = MODEL_MATRIX[2].xyz / max(v_h.z, 1e-4);
	v_o = MODEL_MATRIX[3].xyz;
	if (now - v_c.y > v_c.z) {
		VERTEX = vec3(0.0);                      // over: no pixels
	}
}

float drops(vec2 p, float cells, float fill, float r) {
	vec2 q = p * cells;
	vec2 c = floor(q);
	vec2 o = vec2(0.25 + 0.5 * cv_hash(c + 1.7), 0.25 + 0.5 * cv_hash(c + 5.3));
	float rr = r * (0.35 + 1.0 * cv_hash(c + 9.1));
	return step(1.0 - fill, cv_hash(c + 3.3)) * (1.0 - smoothstep(rr * 0.55, rr, length(fract(q) - o)));
}

void fragment() {
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	vp.xyz /= vp.w;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz;
	vec3 gx = dFdx(wp);
	vec3 gy = dFdy(wp);
	vec3 d = wp - v_o;
	vec3 m = vec3(dot(d, v_ax), dot(d, v_ay), dot(d, v_az));       // metres in the mark's own frame
	vec3 q = m / v_h;
	if (any(greaterThan(abs(q), vec3(1.0)))) {
		discard;
	}
	float age = now - v_c.y;
	float u = clamp(age / max(v_c.z, 0.01), 0.0, 1.0);
	float kind = floor(v_c.x);
	float seed = fract(v_c.x) * 61.0;
	float r = length(q.xz);
	vec2 dir = q.xz / max(r, 1e-3);
	vec2 s = m.xz + vec2(seed, seed * 1.7);
	float n1 = cv_noise(s * 3.1);
	float n2 = cv_noise(s * 11.0 + 4.0);
	float fine = n1 * 0.55 + n2 * 0.45;
	float a = 0.0;
	vec3 col = v_col.rgb;
	float rough = 0.95;
	float spec = 0.2;
	vec3 emis = vec3(0.0);
	vec2 tilt = vec2(0.0);
	if (kind < 0.5) {
		float ahead = max(-dir.y, 0.0);
		float edge = 0.2 + 0.26 * cv_noise(dir * 2.3 + seed) + 0.3 * ahead * cv_noise(dir * 7.0 + seed * 1.3);
		float pool = 1.0 - smoothstep(edge - 0.05, edge + 0.02, r + (n2 - 0.5) * 0.05);
		vec2 dq = vec2(q.x, q.z * 0.62);                                  // (thrown drops are drawn out along the way)
		float reach = (1.0 - smoothstep(0.3, 0.98, r)) * mix(0.35, 1.0, ahead);
		float dr = max(drops(dq + seed, 7.0, 0.55 * reach, 0.42), drops(dq * 1.1 + seed * 2.0, 15.0, 0.6 * reach, 0.4));
		a = max(pool, dr);
		float dry = smoothstep(0.02, 0.3, u);
		col = mix(col, col * vec3(0.5, 0.42, 0.4) + vec3(0.006, 0.003, 0.002), dry) * (0.75 + 0.5 * n1);
		rough = mix(0.12, 0.8, dry * (0.7 + 0.3 * n2));
		spec = mix(0.6, 0.2, dry);
		tilt = -dir * smoothstep(edge - 0.12, edge, r) * pool * 0.35 * (1.0 - dry);      // (it stands proud at its rim while it is wet)
		a *= 0.92;
	} else if (kind < 1.5) {
		float f = 1.0 - smoothstep(0.25, 0.95, r + (cv_noise(s * 1.7) - 0.5) * 0.55);
		float ash = drops(s, 13.0, 0.5, 0.45) * smoothstep(0.35, 0.65, n1);
		col = mix(vec3(0.011, 0.01, 0.011), vec3(0.17, 0.165, 0.17), ash * 0.75);
		float live = exp(-age * 0.55) * smoothstep(0.0, 0.3, age);
		emis = v_col.rgb * drops(s * 1.0 + 7.0, 23.0, 0.32 * smoothstep(0.55, 0.8, cv_noise(s * 4.3 + 2.0)), 0.26) * f * live * 1.2;      // (a few, in clumps: even dots read as fairy lights)
		a = f * mix(0.62, 0.85, n1);
	} else if (kind < 2.5) {
		float ends = 1.0 - smoothstep(0.55, 1.0, abs(q.z) + (cv_noise(vec2(m.x * 9.0 + seed, 2.0)) - 0.5) * 0.5);
		float side = 1.0 - smoothstep(0.55, 0.95, abs(q.x) + (n1 - 0.5) * 0.3);
		vec2 fp = vec2(m.x * 13.0 + seed, m.z * 1.1 + seed);
		float fur = cv_noise(fp);
		float cut = smoothstep(0.42, 0.7, fur);
		tilt = vec2(-(cv_noise(fp + vec2(0.35, 0.0)) - cv_noise(fp - vec2(0.35, 0.0))) * 1.3, 0.0) * ends * side;
		float crumb = drops(s, 17.0, 0.4, 0.42) * (1.0 - cut);
		col = mix(col * 0.55, col * 2.1, crumb * 0.8 + 0.25 * (1.0 - cut)) * (0.7 + 0.6 * n2);
		a = ends * side * max(cut * 0.85, crumb * 0.8 + 0.12);
	} else {
		float ray = cv_noise(dir * 6.5 + seed);
		float heap = smoothstep(0.24, 0.36, r) * (1.0 - smoothstep(0.38, 0.56, r + (n1 - 0.5) * 0.2));
		float bruise = 1.0 - smoothstep(0.22, 0.42, r + (n1 - 0.5) * 0.22);
		float out_k = smoothstep(0.45, 0.75, ray) * (1.0 - smoothstep(0.35, 0.6 + 0.4 * ray, r)) * smoothstep(0.25, 0.4, r);
		float clod = max(drops(s, 9.0, 0.45, 0.4), drops(s * 1.0 + 9.0, 19.0, 0.45, 0.4)) * (1.0 - smoothstep(0.45, 0.98, r)) * smoothstep(0.2, 0.36, r);
		tilt = dir * (smoothstep(0.22, 0.32, r) * (1.0 - smoothstep(0.32, 0.4, r)) * -1.0 + smoothstep(0.38, 0.46, r) * (1.0 - smoothstep(0.46, 0.58, r))) * 0.55 * (0.4 + n1);
		col = mix(col * 0.55, col * 1.7, clamp(clod + heap * 0.5 * n2, 0.0, 1.0)) * (0.7 + 0.6 * n2);
		a = max(max(bruise * 0.7, heap * (0.35 + 0.4 * n1)), max(out_k * 0.6, clod * 0.85));
	}
	// what the weather lays over it, and what the rain takes
	if (cover_any()) {
		Cover c = cover_at(wp);
		float wash = 0.0;
		if (kind < 1.5) {
			wash = clamp(age * cover_fall.y / 50.0, 0.0, 1.0);
			a *= 1.0 - smoothstep(0.55, 0.9, c.a.g) * 0.7;             // (it thins in standing water)
		} else {
			a *= 1.0 - smoothstep(0.7, 0.9, c.a.g);
			float sn = smoothstep(0.1, 0.4, c.a.r);
			col = mix(col, vec3(0.2, 0.25, 0.37) * (0.7 + 0.6 * n2), sn * 0.85);          // torn snow, blue in its furrows
			col = mix(col, vec3(0.02, 0.019, 0.02), smoothstep(0.25, 0.6, c.a.b) * (1.0 - sn) * 0.8);
		}
		u = max(u, wash);
		a *= 1.0 - clamp(age * max(cover_fall.x, cover_fall.z) / 45.0, 0.0, 1.0);
	}
	// it goes from its thin edges in, grain by grain: never one flat fade
	float gone = smoothstep(0.5, 1.0, u) * 1.35;
	a *= smoothstep(gone - 0.32, gone, 0.06 + fine * 0.55 + 0.45 * (1.0 - r));
	a *= smoothstep(0.0, 0.12, age) * v_c.w;
	a *= 1.0 - smoothstep(0.35, 0.95, abs(q.y));                              // boots and shins in the box take little of it
	vec3 gn = cross(gy, gx);
	a *= smoothstep(0.1, 0.45, dot(gn, v_ay) / max(length(gn), 1e-7));        // and nothing upright: a wall, a leg, a blade edge on
	a *= 1.0 - smoothstep(far_end * 0.75, far_end, -vp.z);
	if (a < 0.004) {
		discard;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(v_ay + v_ax * tilt.x + v_az * tilt.y, 0.0)).xyz);
	LIGHT_VERTEX = vp.xyz;                       // lit and shadowed where the ground is, not at the box's far side
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emis;
	ALPHA = clamp(a, 0.0, 1.0);
}
