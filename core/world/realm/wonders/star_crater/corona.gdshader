shader_type spatial;
// The Star-Fall Crater: corona (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;
void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.2);
	float breathe = 0.85 + 0.15 * sin(TIME * 0.7);
	ALBEDO = mix(vec3(0.55, 0.5, 1.0), vec3(0.75, 0.62, 1.0), rim) * 1.3 * breathe;
	ALPHA = rim * (1.0 - smoothstep(0.92, 1.0, 1.0 - ndv) * 0.6);
}
