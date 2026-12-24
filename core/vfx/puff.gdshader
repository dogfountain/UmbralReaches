shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/vfx/drift.gdshaderinc"
// Every bit of MATTER that Vfx throws (core/vfx/vfx.gd, "additive": false): smoke, dust, gloom, dirt, bone, wood, blood. It was one round
// soft dot, unlit (a grey dot glowed in the dark), shrinking from birth, cut hard where it met a wall, and still in any wind.
//   kind 0  a PUFF (gas, dust): the simulated flipbook of the real-FX kit, lit by the scene, soft against what it meets, carried by the wind
//   kind 1  a CHIP (stone, bone, wood, a clod): a small faceted splinter, tumbling, lit
//   kind 2  a DROP (blood, ichor): a wet bead drawn out along its flight (the emitter turns it: transform_align)
// Drawn from a ParticleProcessMaterial: INSTANCE_CUSTOM x its turn (rad), y its age 0..1; COLOR its colour (over 1: it glows).

uniform sampler2D flip_tex : repeat_disable, filter_linear_mipmap;      // RG normal, B heat, A density; 8 x 8 frames
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform int kind = 0;
instance uniform vec2 air = vec2(1.0, 1.0);      // the share of the wind that reaches it; the life of a particle (s)

varying flat float v_age;
varying flat float v_seed;
varying flat float v_rot;
varying flat float v_size;

void vertex() {
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_seed = fract(float(INSTANCE_ID) * 0.61803 + 0.137);
	v_rot = INSTANCE_CUSTOM.x;
	vec3 c = MODEL_MATRIX[3].xyz;
	v_size = length(MODEL_MATRIX[0].xyz);
	vec3 rt = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	if (kind == 2) {
		VERTEX = c + MODEL_MATRIX[0].xyz * VERTEX.x * 0.45 + MODEL_MATRIX[1].xyz * VERTEX.y * mix(2.0, 1.1, v_age);
	} else {
		float cs = cos(v_rot);
		float sn = sin(v_rot);
		vec2 q = VERTEX.xy * v_size;
		if (kind == 1) {
			q.x *= 0.35 + 0.65 * abs(cos(v_rot * 1.7 + v_seed * 6.28));      // (it turns over as it flies, not only round)
		} else {
			c += air_drift(v_age * air.y, air.x);
		}
		VERTEX = c + rt * (q.x * cs - q.y * sn) + up * (q.x * sn + q.y * cs);
	}
	NORMAL = INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

vec4 flip(float f, vec2 uv) {
	vec2 cell = vec2(mod(f, 8.0), floor(f / 8.0));
	return texture(flip_tex, (cell + clamp(uv, 0.012, 0.988)) / 8.0);
}

void fragment() {
	float top = max(COLOR.r, max(COLOR.g, COLOR.b));
	vec3 base = COLOR.rgb / max(top, 1.0);
	float a = 0.0;
	vec2 nn = vec2(0.0);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	if (kind == 0) {
		float from = 18.0 + v_seed * 8.0;
		float f = from + (60.0 - from) * pow(v_age, 0.7);
		vec4 fl = mix(flip(floor(f), UV), flip(floor(f) + 1.0, UV), fract(f));
		vec2 uvn = UV * 0.9 + vec2(v_seed * 7.13, v_seed * 3.71);
		float n = texture(noise_tex, uvn).r * 0.6 + texture(noise_tex, uvn * 2.3 + vec2(0.0, -v_age * 0.3)).g * 0.4;
		// (a wide ramp and a falloff to the rim: at the kit's own hard edge a thin smoke looked like crumpled paper)
		float thr = v_age * 0.14;
		a = smoothstep(thr, thr + 0.95, fl.a * (0.55 + 0.9 * n)) * (1.0 - smoothstep(0.45, 1.0, length(UV * 2.0 - 1.0)));
		a = min(a * 1.5, 1.0);
		if (a < 0.004) {
			discard;                                     // (half of a quad: no light is worked out for it)
		}
		vec2 fn = fl.rg * 2.0 - 1.0;
		nn = vec2(fn.x * cos(v_rot) - fn.y * sin(v_rot), fn.x * sin(v_rot) + fn.y * cos(v_rot)) * 0.75;
		base *= 0.75 + 0.5 * n;
		float dz = texture(depth_tex, SCREEN_UV).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
		a *= clamp((-vp.z / vp.w + VERTEX.z) / clamp(v_size * 0.4, 0.05, 1.2), 0.0, 1.0);
	} else if (kind == 1) {
		vec2 q = UV * 2.0 - 1.0;
		float d = 0.0;
		for (int i = 0; i < 5; i++) {                    // five uneven sides: a splinter, and the side a pixel is nearest tilts it
			float th = (float(i) + 0.7 * fract(v_seed * (7.3 + float(i) * 3.1))) * 1.2566;
			vec2 e = vec2(cos(th), sin(th));
			float k = dot(q, e) / (0.45 + 0.5 * fract(v_seed * (13.7 + float(i) * 5.3)));
			if (k > d) {
				d = k;
				nn = e * 0.75;
			}
		}
		a = 1.0 - smoothstep(0.86, 1.0, d);
		nn = vec2(nn.x * cos(v_rot) - nn.y * sin(v_rot), nn.x * sin(v_rot) + nn.y * cos(v_rot));
		base *= 0.8 + 0.4 * v_seed;
	} else {
		vec2 q = UV * 2.0 - 1.0;
		q.x /= 0.4 + 0.6 * smoothstep(1.0, -0.5, q.y);      // a heavy head and a thread behind it
		float r = length(q);
		a = 1.0 - smoothstep(0.75, 1.0, r);
		nn = vec2(q.x, 0.0) * 0.8;
		SPECULAR = 0.6;
		ROUGHNESS = 0.22;
	}
	NORMAL = normalize(vec3(nn, sqrt(max(0.08, 1.0 - dot(nn, nn)))));
	ALBEDO = base;
	EMISSION = COLOR.rgb * smoothstep(1.0, 1.5, top);
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0) * smoothstep(0.35, 1.5 + v_size * 0.5, -VERTEX.z);
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
