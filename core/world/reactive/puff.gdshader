shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
// Dust, ash, salt, mud-spray and water-splash puffs at a footfall, a roll, a landing or a blow (core/world/reactive/footprints.gd): a pool
// of camera-facing quads. INSTANCE_CUSTOM: x kind (0 dust, 1 mud spray, 2 ash, 3 salt, 4 splash, 5 snow), y born (reactive clock),
// z life (s), w size (m). COLOR rgb: the way it was thrown, m/s (0 where it only rises). The origin is the instance's position.
//   dust, ash, salt, snow   the kit's simulated smoke (puff_flip.png), lit by the scene, thinning as it spreads, taken by the wind,
//                           soft where it meets the ground (it was one round dot with five petals, cut in a straight line by the ground)
//   mud, splash             drops thrown up in a crown that fall back, and a little spray (a disc before)
#include "res://core/vfx/drift.gdshaderinc"

uniform float now = 0.0;
uniform sampler2D flip_tex : repeat_disable, filter_linear_mipmap;      // RG normal, B heat, A density; 8 x 8 frames
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying flat float v_t;
varying flat float v_k;
varying flat float v_seed;
varying flat float v_sz;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float age = max(now - c.y, 0.0);
	v_t = clamp(age / max(c.z, 0.05), 0.0, 1.0);
	v_k = floor(c.x + 0.5);
	v_seed = fract(sin(c.y * 91.7 + float(INSTANCE_ID) * 12.9898) * 437.58);
	bool wet = v_k == 1.0 || v_k == 4.0;
	float sz = c.w * (wet ? 0.55 + 0.35 * v_t : 0.35 + 0.95 * sqrt(v_t));
	v_sz = sz;
	vec3 o = MODEL_MATRIX[3].xyz;
	if (wet) {
		o.y += sz * 0.55;
	} else {
		o += COLOR.rgb * 0.45 * (1.0 - exp(-age / 0.45));                  // thrown, and the air stops it
		o += vec3(0.0, 0.54 * sqrt(v_t) * c.w, 0.0) + air_drift(age, 0.7);
	}
	float turn = wet ? 0.0 : (v_seed - 0.5) * (5.0 + v_t * 1.2);
	float cs = cos(turn), sn = sin(turn);
	vec2 q = vec2(VERTEX.x * cs - VERTEX.y * sn, VERTEX.x * sn + VERTEX.y * cs) * sz;
	VERTEX = o + INV_VIEW_MATRIX[0].xyz * q.x + (wet ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz) * q.y;
	if (c.y > now + 0.001 || age >= c.z) {
		VERTEX = vec3(0.0, -500.0, 0.0);
	}
	NORMAL = INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

float h1(float x) {
	return fract(sin(x * 78.233 + v_seed * 31.0) * 4375.85);
}

vec4 flip(float f, vec2 uv) {
	vec2 cell = vec2(mod(f, 8.0), floor(f / 8.0));
	return texture(flip_tex, (cell + clamp(uv, 0.012, 0.988)) / 8.0);
}

void fragment() {
	vec3 col = vec3(0.15, 0.132, 0.115);              // dust
	float k = 0.5;
	if (v_k == 1.0) {
		col = vec3(0.03, 0.023, 0.017);              // mud spray
		k = 0.85;
	} else if (v_k == 2.0) {
		col = vec3(0.12, 0.118, 0.125);               // ash
		k = 0.6;
	} else if (v_k == 3.0) {
		col = vec3(0.24, 0.255, 0.28);                // salt
		k = 0.45;
	} else if (v_k == 4.0) {
		col = vec3(0.3, 0.37, 0.47);                  // splash: a pale catch of sky
		k = 0.6;
	} else if (v_k > 4.5) {
		col = vec3(0.62, 0.68, 0.8);                  // snow kicked up (the weather's cover)
		k = 0.5;
	}
	float a = 0.0;
	vec2 nn = vec2(0.0);
	if (v_k == 1.0 || v_k == 4.0) {
		// eleven drops thrown up and out of the step, falling back; x across, y up from the ground at the quad's foot
		vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
		float t = v_t;
		for (int i = 0; i < 11; i++) {
			float f = float(i);
			float vx = (h1(f) * 2.0 - 1.0) * 0.85;
			float vy = 1.1 + 1.7 * h1(f + 20.0);
			vec2 at = vec2(vx * t, vy * t - 2.9 * t * t);
			vec2 v = vec2(vx, vy - 5.8 * t);
			vec2 e = p - at;
			vec2 w = normalize(v + vec2(1e-4));
			vec2 l = vec2(dot(e, w), dot(e, vec2(-w.y, w.x)));
			float rr = 0.012 + 0.02 * h1(f + 40.0);
			a = max(a, 1.0 - smoothstep(rr * 0.6, rr, length(l * vec2(0.5, 1.0))));
		}
		float mist = (1.0 - smoothstep(0.0, 0.55, length(p * vec2(0.8, 1.2)))) * (1.0 - t) * 0.35;      // the spray at its foot
		a = max(a * (1.0 - smoothstep(0.75, 1.0, t)), mist) * k * smoothstep(0.0, 0.03, t);
	} else {
		float f = 16.0 + v_seed * 8.0 + (58.0 - 16.0 - v_seed * 8.0) * pow(v_t, 0.75);
		vec4 fl = mix(flip(floor(f), UV), flip(floor(f) + 1.0, UV), fract(f));
		a = smoothstep(v_t * 0.25, v_t * 0.25 + 0.45, fl.a) * k * (1.0 - v_t) * (1.0 - v_t * 0.5) * smoothstep(0.0, 0.08, v_t);
		nn = (fl.rg * 2.0 - 1.0) * 1.2;
		float dz = texture(depth_tex, SCREEN_UV).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
		a *= clamp((-vp.z / vp.w + VERTEX.z) / clamp(v_sz * 0.5, 0.05, 0.6), 0.0, 1.0);
	}
	if (a < 0.004) {
		discard;
	}
	NORMAL = normalize(vec3(nn, sqrt(max(0.1, 1.0 - dot(nn, nn)))));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = clamp(a, 0.0, 1.0) * smoothstep(0.3, 1.2, -VERTEX.z);
}
