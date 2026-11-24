shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
// Lit smoke, soot and dust for the real-FX kit (core/vfx/real/real_fx.gd). NOT additive: a soft billboard puff shaded by the
// scene's own lights (the moon and the cast lights give it a wrapped diffuse off a normal made from the noise), so it has a lit
// side and a dark side the way real smoke does. Optional own light (`inner_k`): a hot puff glows from inside and burns out with
// age (a fireball is smoke that starts hot). Soft against the geometry (depth fade), thin in front of the lens, eroded away by
// noise as it ages. Drawn from real_motion.gdshader particles (INSTANCE_CUSTOM: x spin, y seed, w age).
// Per pool slot: tint (albedo + density), inner, inner_k, inner_decay, soft, erode.
//
// HOOK (Blender-simulated flipbooks, later): set `use_flip` and give `flip_tex` (an atlas of flip_cols x flip_rows frames, the
// frame chosen by age, alpha = density, red = shade) in place of the noise-made body. Leave use_flip false until an atlas exists.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D flip_tex : source_color, repeat_disable, filter_linear;
uniform bool use_flip = false;
uniform int flip_cols = 8;
uniform int flip_rows = 8;
uniform vec4 tint : source_color = vec4(0.05, 0.045, 0.06, 1.0);
uniform vec3 inner = vec3(2.4, 0.9, 0.25);
uniform float inner_k = 0.0;
uniform float inner_decay = 1.8;
uniform float soft = 0.7;
uniform float erode = 1.0;
uniform float noise_scale = 0.55;

varying float v_age;
varying float v_seed;
varying float v_var;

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
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	vec2 uvn = UV * noise_scale + vec2(v_seed * 7.13, v_seed * 3.71);
	vec4 n0 = texture(noise_tex, uvn);
	vec4 n1 = texture(noise_tex, uvn * 2.3 + n0.rg * 0.35 + vec2(0.0, -v_age * 0.3));
	float n = n0.r * 0.6 + n1.g * 0.4;
	float disk = 1.0 - smoothstep(0.2, 1.0, r);
	float body = disk * (0.3 + 0.95 * n);
	if (use_flip) {
		float fr = floor(clamp(v_age, 0.0, 0.999) * float(flip_cols * flip_rows));
		vec2 cell = vec2(mod(fr, float(flip_cols)), floor(fr / float(flip_cols)));
		vec4 f = texture(flip_tex, (cell + UV) / vec2(float(flip_cols), float(flip_rows)));
		body = f.a;
		n = f.r;
	}
	float thr = v_age * erode * 0.8;
	float a = smoothstep(thr, thr + 0.3, body);
	a *= 1.0 - smoothstep(0.7, 1.0, v_age);
	a *= smoothstep(0.0, 0.07, v_age);
	float gx = texture(noise_tex, uvn + vec2(0.014, 0.0)).r - n0.r;
	float gy = texture(noise_tex, uvn + vec2(0.0, 0.014)).r - n0.r;
	vec3 nrm = normalize(vec3(q * 0.85 + vec2(gx, gy) * 16.0, sqrt(max(0.08, 1.0 - r * r * 0.8))));
	NORMAL = nrm;
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene_z = -vp.z / vp.w;
	float soft_f = clamp((scene_z - (-VERTEX.z)) / max(soft, 0.01), 0.0, 1.0);
	float lens = smoothstep(0.5, 1.8, -VERTEX.z);
	float heat = pow(max(0.0, 1.0 - v_age), inner_decay) * inner_k;
	float hot_core = pow(max(0.0, 1.0 - r), 1.4) * (0.35 + 0.9 * n);
	ALBEDO = tint.rgb * (0.8 + 0.4 * v_var) * (0.75 + 0.5 * n);
	ROUGHNESS = 1.0;
	EMISSION = inner * heat * (0.15 + hot_core * 1.7);
	ALPHA = clamp(a * tint.a * soft_f * lens, 0.0, 1.0);
}
