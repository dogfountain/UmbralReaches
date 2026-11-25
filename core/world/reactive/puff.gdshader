shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_burley, specular_disabled;
// Dust, ash, salt, mud-spray and water-splash puffs at a footfall (core/world/reactive/footprints.gd): a pool of camera-facing
// quads that swell, drift up and fade. INSTANCE_CUSTOM: x kind (0 dust, 1 mud spray, 2 ash, 3 salt, 4 splash, 5 snow),
// y born (reactive clock), z life (s), w size (m). The origin is the instance's position; scale comes from `w`.

uniform float now = 0.0;
varying float v_t;
varying float v_k;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float age = max(now - c.y, 0.0);
	v_t = clamp(age / max(c.z, 0.05), 0.0, 1.0);
	v_k = c.x;
	float sz = c.w * (0.35 + 0.9 * sqrt(v_t));
	if (v_k > 3.5 && v_k < 4.5) {
		sz = c.w * (0.25 + 0.6 * v_t);                     // a splash stays small and quick
	}
	vec3 o = MODEL_MATRIX[3].xyz + vec3(0.0, (v_k > 3.5 && v_k < 4.5 ? 0.35 : 0.18) * sqrt(v_t) * c.w * 3.0, 0.0);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 w = o + (right * VERTEX.x + up * VERTEX.y) * sz;
	if (c.y > now || c.z <= 0.0) {
		w = vec3(0.0, -500.0, 0.0);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float soft = 1.0 - smoothstep(0.2, 1.0, r);
	// a ragged edge, so it reads as a cloud and not a disc
	float ang = atan(q.y, q.x);
	soft *= 0.75 + 0.25 * sin(ang * 5.0 + v_t * 3.0 + v_k * 2.0);
	vec3 col = vec3(0.11, 0.1, 0.095);              // dust
	float a = 0.3;
	if (v_k > 0.5 && v_k < 1.5) {
		col = vec3(0.025, 0.02, 0.016);              // mud spray
		a = 0.5;
	} else if (v_k > 1.5 && v_k < 2.5) {
		col = vec3(0.1, 0.1, 0.11);                   // ash
		a = 0.38;
	} else if (v_k > 2.5 && v_k < 3.5) {
		col = vec3(0.2, 0.22, 0.25);                  // salt
		a = 0.3;
	} else if (v_k > 3.5 && v_k < 4.5) {
		col = vec3(0.3, 0.38, 0.5);                   // splash: a pale catch of sky
		a = 0.55;
	} else if (v_k > 4.5) {
		col = vec3(0.62, 0.68, 0.8);                  // snow kicked up (the weather's cover)
		a = 0.45;
	}
	NORMAL = VIEW;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = soft * a * (1.0 - v_t) * (1.0 - v_t) * smoothstep(0.0, 0.1, v_t);
}
