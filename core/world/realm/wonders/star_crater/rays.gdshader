shader_type spatial;
// The Star-Fall Crater: rays (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
varying vec2 ray;
void vertex() {
	float a = TIME * UV2.x;
	float c = cos(a); float s = sin(a);
	vec2 v = vec2(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3(v, 0.0);
	ray = UV2;
}
void fragment() {
	float t = UV.x;
	float across = UV.y;
	float flick = 0.7 + 0.3 * sin(TIME * (0.4 + ray.x * 4.0) + ray.y * 6.28);
	float body = pow(1.0 - t, 1.7) * smoothstep(0.0, 0.08, t) * exp(-across * across * 4.0);
	float dist = length(VERTEX);
	ALBEDO = mix(vec3(1.0, 0.82, 0.6), vec3(0.72, 0.62, 1.0), t) * 1.1;
	ALPHA = body * flick * 0.3 * (1.0 - smoothstep(90.0, 160.0, dist));
}
