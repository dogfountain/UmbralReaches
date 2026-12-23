shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
// Lit smoke, soot, dust and fire for the real-FX kit (core/vfx/real/real_fx.gd). NOT additive, and not a painted blob: each
// particle plays a SIMULATED burst from the flipbook (art/textures/vfx/puff_flip.png, 8 x 8 frames of a 2D smoke solve made by
// tools/gen_vfx_textures.py), two frames blended, so a puff rolls and thins the way gas does. The flipbook carries the puff's
// normal, so the scene's own lights shade it (the moon, the cast light: a lit side and a dark side), its heat (the fire inside:
// `inner_k` > 0 plays the book from its first, burning frames; a cold puff starts past them) and its density. Eroded by noise
// as it ages, soft against the geometry, thin in front of the lens. Drawn from real_motion.gdshader particles
// (INSTANCE_CUSTOM: x spin, y seed, w age). Per pool slot: tint (albedo + density), inner, inner_k, inner_decay, soft, erode.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D flip_tex : repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.05, 0.045, 0.06, 1.0);
uniform vec3 inner = vec3(2.4, 0.9, 0.25);
uniform float inner_k = 0.0;
uniform float inner_decay = 1.8;
uniform float soft = 0.7;
uniform float erode = 1.0;

varying float v_age;
varying float v_seed;
varying float v_var;
varying float v_rot;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float rot = INSTANCE_CUSTOM.x;
	float cs = cos(rot);
	float sn = sin(rot);
	vec2 q = VERTEX.xy;
	vec2 rq = vec2(q.x * cs - q.y * sn, q.x * sn + q.y * cs);
	vec3 world = c + (INV_VIEW_MATRIX[0].xyz * rq.x + INV_VIEW_MATRIX[1].xyz * rq.y) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
	v_age = INSTANCE_CUSTOM.w;
	v_seed = INSTANCE_CUSTOM.y;
	v_var = COLOR.r;
	v_rot = rot;
}

vec4 flip(float f, vec2 uv) {
	vec2 cell = vec2(mod(f, 8.0), floor(f / 8.0));
	return texture(flip_tex, (cell + clamp(uv, 0.012, 0.988)) / 8.0);
}

void fragment() {
	// the book: a hot puff from the first frame (the fire), a cold one from where the fire is out; quick at first, then slow
	float from = mix(20.0, 0.0, clamp(inner_k * 1.5, 0.0, 1.0)) + v_seed * 5.0;
	float f = clamp(from + (62.0 - from) * pow(clamp(v_age, 0.0, 1.0), 0.62), 0.0, 62.99);
	vec4 fl = mix(flip(floor(f), UV), flip(floor(f) + 1.0, UV), fract(f));
	vec2 uvn = UV * 0.9 + vec2(v_seed * 7.13, v_seed * 3.71);
	float n = texture(noise_tex, uvn).r * 0.6 + texture(noise_tex, uvn * 2.3 + vec2(0.0, -v_age * 0.3)).g * 0.4;
	float thr = v_age * erode * 0.42;
	float a = smoothstep(thr, thr + 0.22, fl.a * (0.62 + 0.76 * n));
	a *= 1.0 - smoothstep(0.72, 1.0, v_age);
	a *= smoothstep(0.0, 0.07, v_age);                  // a puff grows in, it does not pop
	vec2 fn = fl.rg * 2.0 - 1.0;
	float cs = cos(v_rot);
	float sn = sin(v_rot);
	vec2 rn = vec2(fn.x * cs - fn.y * sn, fn.x * sn + fn.y * cs) * 1.5;
	NORMAL = normalize(vec3(rn, sqrt(max(0.06, 1.0 - dot(rn, rn)))));
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene_z = -vp.z / vp.w;
	float soft_f = clamp((scene_z - (-VERTEX.z)) / max(soft, 0.01), 0.0, 1.0);
	float lens = smoothstep(0.5, 1.8, -VERTEX.z);
	float heat = fl.b * inner_k * pow(max(0.0, 1.0 - v_age), inner_decay);
	ALBEDO = tint.rgb * (0.8 + 0.4 * v_var) * (0.7 + 0.6 * n);
	ROUGHNESS = 1.0;
	EMISSION = inner * heat * (0.6 + 1.6 * heat);
	ALPHA = clamp(a * tint.a * soft_f * lens, 0.0, 1.0);
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
