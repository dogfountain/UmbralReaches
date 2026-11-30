shader_type spatial;
// The Star-Fall Crater: thread (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
varying float k;
void vertex() {
	float t = TIME * 0.1;
	float c = cos(t); float s = sin(t);
	VERTEX = vec3(VERTEX.x * c - VERTEX.z * s, VERTEX.y, VERTEX.x * s + VERTEX.z * c);
	k = UV.x;
}
void fragment() {
	float breathe = 0.85 + 0.15 * sin(TIME * 0.7 - (1.0 - k) * 3.0);
	ALBEDO = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.92, 0.75), k) * 1.6 * breathe;
	ALPHA = pow(k, 1.6);
}
