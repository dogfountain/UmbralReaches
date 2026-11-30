shader_type spatial;
// The Star-Fall Crater: heart (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode cull_back, specular_disabled;
varying float fr;
void vertex() {
	float t = TIME * 0.1;
	float c = cos(t); float s = sin(t);
	VERTEX = vec3(VERTEX.x * c - VERTEX.z * s, VERTEX.y, VERTEX.x * s + VERTEX.z * c);
	NORMAL = vec3(NORMAL.x * c - NORMAL.z * s, NORMAL.y, NORMAL.x * s + NORMAL.z * c);
	fr = UV2.x;
}
void fragment() {
	float breathe = 0.5 + 0.5 * sin(TIME * 0.7);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float shimmer = 0.5 + 0.5 * sin(TIME * (0.5 + 1.1 * fr) + fr * 61.0);
	shimmer = shimmer * shimmer;
	float near = mix(0.6, 1.0, smoothstep(8.0, 40.0, length(VERTEX)));
	ALBEDO = vec3(0.02, 0.018, 0.016);
	ROUGHNESS = 0.4;
	SPECULAR = 0.2;
	float mid = smoothstep(0.0, 0.14, UV2.y);
	vec3 white = mix(vec3(2.1, 1.55, 0.85), vec3(4.8, 4.4, 3.7), fr * fr) * (0.72 + 0.5 * shimmer);
	vec3 c = mix(white * vec3(0.45, 0.42, 0.95) + vec3(0.1, 0.05, 0.35), white, mid);
	c *= mix(0.55, 1.0, pow(ndv, 0.8));
	c = mix(c, vec3(0.5, 0.36, 1.7), pow(1.0 - ndv, 1.6) * 0.85);
	EMISSION = c * near * (0.82 + 0.25 * breathe);
}
