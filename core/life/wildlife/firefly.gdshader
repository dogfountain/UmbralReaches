shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Fireflies (core/life/wildlife): a tiny quad per insect, camera-facing, drifting low over the grass round its cluster centre (instance
// origin) and blinking in its own rhythm. Real fireflies (Luke, 24 Nov: "meaningful and not cartoonish"): a pin-point of warm yellow-green
// a few millimetres across, a short flash (about a third of a second) every five to nine seconds, so only a few are lit at once; dark
// between flashes; a faint bloom at most (no halo ball). INSTANCE_CUSTOM: x = drift radius, y = drift speed, z = hover height, w = phase.
// Zero CPU.

uniform vec3 glow_col : source_color = vec3(0.78, 1.0, 0.22);
uniform float energy = 2.2;
uniform float size = 0.016;
uniform float activity = 1.0;            // director: rain, wind and the intense weather send them down into the grass
instance uniform float cluster_on = 1.0;      // per cluster: a hollowed thing close by puts it out

varying float v_glow;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float seed = fract(float(INSTANCE_ID) * 0.61803 + c.w * 0.37);
	float t = TIME * c.y + c.w;
	vec3 pos = vec3(sin(t * 0.71 + seed * 6.0) * c.x, c.z * 0.6 + sin(t * 1.3 + seed * 3.0) * 0.25 * c.z, cos(t * 0.53 + seed * 9.0) * c.x);
	pos += vec3(sin(TIME * 1.3 + seed * 40.0), sin(TIME * 1.1 + seed * 20.0) * 0.5, cos(TIME * 1.2 + seed * 30.0)) * 0.04;
	// the flash: a quick rise, a short glow, a slower fade, then dark for the rest of the period
	float per = 5.0 + seed * 4.0;
	float ph = fract(TIME / per + seed * 3.1) * per;            // seconds into this period
	float glow = smoothstep(0.0, 0.08, ph) * (1.0 - smoothstep(0.18, 0.45, ph));
	v_glow = glow * step(seed, activity * cluster_on);
	vec3 cam_r = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_u = INV_VIEW_MATRIX[1].xyz;
	mat3 to_local = inverse(mat3(MODEL_MATRIX));
	// never smaller than about a pixel (energy kept), so a far one is a point, not a shimmer
	float dist = length((MODELVIEW_MATRIX * vec4(pos, 1.0)).xyz);
	float px = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float s = max(size, px * 0.9);
	v_glow *= (size * size) / (s * s);
	vec3 off = to_local * (cam_r * VERTEX.x + cam_u * VERTEX.y) * s;
	VERTEX = pos + off;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = dot(q, q);
	float core = exp(-r * 6.0);
	// one drifting past the lens was a soft orange ball the size of a fist (close_oak, 19 Nov): within ~2.5 m of the
	// camera a firefly fades out, so it stays a spark in the grass
	float near = smoothstep(0.7, 2.5, length(VERTEX));
	ALBEDO = glow_col * core * energy * v_glow * near;
}
