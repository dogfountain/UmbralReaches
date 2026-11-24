shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A tornado's funnel (weather_fx.gd), drawn in the sky layer like the bolts: the node is scaled about the camera so the funnel keeps its
// direction and shape at the far plane's reach, and the vertex step pushes it to the far end of the depth range. A few nested layers
// (tier-scaled) turn at different speeds: a spiral of dust and cloud, wide and torn at the top, a thin whipping rope at the foot.
// UV.x round the funnel, UV.y 0 top .. 1 foot.

uniform vec3 col_a : source_color = vec3(0.08, 0.09, 0.12);
uniform vec3 col_b : source_color = vec3(0.45, 0.42, 0.38);
uniform float alpha = 0.5;
uniform float spin = 1.5;
uniform float clock = 0.0;
uniform float flash = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z = POSITION.w * 0.000001;
}

void fragment() {
	float h = 1.0 - UV.y;                               // 0 at the foot, 1 at the top
	float swirl = UV.x * 6.2832 * 3.0 + h * 11.0 - clock * spin;
	float n = vnoise(vec2(swirl * 0.35, h * 5.0 - clock * 0.6)) * 0.6 + vnoise(vec2(swirl * 0.9, h * 13.0 - clock * 1.4)) * 0.4;
	float rope = smoothstep(0.1, 0.55, n);
	vec3 col = mix(col_a, col_b, n * (0.5 + 0.5 * h));
	col += vec3(0.5, 0.6, 1.0) * flash * 0.5 * n;
	float foot = smoothstep(0.0, 0.08, h);
	float top = smoothstep(1.0, 0.82, h);
	ALBEDO = col;
	ALPHA = alpha * rope * foot * top;
}
