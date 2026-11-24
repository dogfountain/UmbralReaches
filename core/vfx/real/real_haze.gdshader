shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Heat haze for the real-FX kit: a camera-facing soft blob that refracts the screen behind it with scrolling, upward-drifting
// noise (the air over fire, a hot lance's wake, a held charge). Draws nothing of its own but a trace of warm tint. One screen
// copy read, and the depth read keeps anything NEARER than the haze from being smeared into it. The host eases `k` in and out.
// (See real_shock.gdshader for the ring that bends the air outward.)

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0, 0.55, 0.25);
instance uniform float k = 0.0;           // 0..1 strength (eased by the host)
instance uniform float strength = 0.03;   // screen-uv offset at k = 1
instance uniform float seed = 0.0;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 world = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float mask = 1.0 - smoothstep(0.35, 1.0, r);
	vec2 sc = UV * 1.3 + vec2(seed * 3.1, seed * 1.7 - TIME * 0.35);
	vec2 o = texture(noise_tex, sc).rg + texture(noise_tex, sc * 2.1 + vec2(0.0, -TIME * 0.2)).gb - vec2(1.0);
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene_z = -vp.z / vp.w;
	float soft_f = clamp((scene_z - (-VERTEX.z)) / 0.6, 0.0, 1.0);
	float lens = smoothstep(0.6, 2.0, -VERTEX.z);
	float m = mask * soft_f * lens * k;
	vec3 scene = texture(screen_tex, SCREEN_UV + o * strength * m).rgb;
	ALBEDO = scene + tint * m * 0.02;
	ALPHA = clamp(m * 4.0, 0.0, 1.0);
}
