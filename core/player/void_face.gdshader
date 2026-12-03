shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;
// A black void in the cowl. The centre stays solid; the rim and the chin break into mist.

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	// (1 Dec) the void as a volume: every fragment lies on the sphere's shell, where `obj` alone made the whole face clear (r ~1.2
	// over the front); measured at the view ray's closest approach to the centre instead, it is solid in the middle
	vec3 d = normalize(VERTEX);
	vec3 q = (inverse(MODEL_MATRIX) * (INV_VIEW_MATRIX * vec4(d * dot((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz, d), 1.0))).xyz;
	float r = length(q / vec3(0.10, 0.14, 0.09));
	float n = noise(q * 7.0 + vec3(0.0, -TIME * 0.28, TIME * 0.05));
	// (1 Dec, Luke: "the mist should not allow you to see into the robe") opaque to three quarters out, misting only at the rim
	float edge = smoothstep(0.75, 1.1, r + n * 0.2);
	float chin = smoothstep(-0.12, -0.2, q.y + n * 0.03);
	float alpha = (1.0 - edge) * (1.0 - chin * 0.6);
	ALBEDO = vec3(0.0);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
