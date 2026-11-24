shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Shock refraction for the real-FX kit: a ring running out over a flat quad (a PlaneMesh laid on the ground, or turned to face
// the camera for an airburst) that bends the screen behind it, squeezing the air ahead of the front and stretching it behind
// (the derivative of a bump, so the picture swells, tears and settles the way a blast's front does). The ring is thin and eased
// out; the host drives `progress` 0..1 per instance. A faint bright lining rides the front. Draws no colour of its own.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 lining = vec3(1.0, 0.8, 0.6);
instance uniform float progress = 0.0;
instance uniform float strength = 0.05;   // screen-uv offset at the front's birth
instance uniform float width = 0.16;      // front thickness as a share of the radius

varying vec3 v_w;
varying vec3 v_c;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_c = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float p = clamp(progress, 0.0, 1.0);
	float front = 1.0 - pow(1.0 - p, 2.4);
	float w = mix(width, width * 0.5, p);
	float d = (r - front * 0.96) / w;
	float band = exp(-d * d * 2.0);
	float prof = d * exp(-d * d * 1.2);
	vec3 rad = v_w - v_c;
	float rl = length(rad);
	vec3 rn = rl > 0.0001 ? rad / rl : vec3(1.0, 0.0, 0.0);
	vec2 dir2 = (VIEW_MATRIX * vec4(rn, 0.0)).xy;
	float fade = pow(1.0 - p, 1.4) * (1.0 - smoothstep(0.85, 1.0, r));
	float lens = smoothstep(1.5, 5.0, -VERTEX.z);
	vec2 off = dir2 * prof * strength * fade;
	vec3 scene = texture(screen_tex, SCREEN_UV - off).rgb;
	ALBEDO = scene + lining * band * fade * 0.07;
	ALPHA = clamp((abs(prof) * 2.2 + band * 0.25) * fade * lens, 0.0, 1.0);
}
