shader_type spatial;
// The Star-Fall Crater: halo (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform vec3 tint = vec3(1.0, 0.8, 0.58);
uniform float amount = 0.7;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 26.0);
	float body = exp(-r * 4.2) * (1.0 - smoothstep(0.7, 1.0, r));
	// (19 Nov, the visual pass: no cross streak. With the rays it bloomed into a white eight-pointed lens star over every view
	// of the pans, vista_realm_from_se; umbral-donts: no anamorphic streaks. A warm point with a soft body.)
	float pulse = 0.9 + 0.1 * sin(TIME * 0.8);
	float dist = length(VERTEX);
	float near = smoothstep(22.0, 80.0, dist);
	ALBEDO = tint * (core * 1.25 + body * 0.45) * pulse * amount;
	ALPHA = clamp((core + body * 0.5) * near, 0.0, 1.0);
}
