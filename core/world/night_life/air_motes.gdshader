shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled, ambient_light_disabled, fog_disabled;
// THE MOTES IN THE AIR (air_motes.gd): pollen over the meadows, spores in the old wood, damp in the fen, ash in the ash country, dust in a
// room. Specks of a few millimetres that are nothing until light finds them: they carry no light of their own, so they show in a moonbeam
// between the trunks (the moon's own shadow map puts them out in the shade), round the wanderer's lantern, in a window's shaft, and drift out
// of it. One MultiMesh of quads in a box that wraps round the camera: each instance's origin is its place in the box (0..1); everything moves
// here. `shadows_disabled` must never be set: the shadow is the effect.
// Size is kept to about a pixel with the light scaled down by the area it gained, so a far one dims instead of shimmering.

uniform vec3 box = vec3(18.0, 7.0, 18.0);        // m: what wraps round the camera
uniform vec3 drift = vec3(0.0);                  // m travelled so far (air_motes.gd integrates it from the wind and the kind's fall, wrapped to whole boxes)
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.82);
uniform float gain = 0.0;
uniform float amount = 1.0;                      // 0..1 the share of them in the air now
uniform float size = 0.005;                      // m, half-width
uniform float stir = 0.22;                       // m, how far each wanders about its own path

varying float v_a;
varying float v_turn;

float h(vec3 p, float k) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719)) + k) * 43758.5453);
}

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;             // (the node stands at the world's origin)
	float r1 = h(home, 0.0);
	float r2 = h(home, 1.7);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = home * box + drift;
	vec3 ph = vec3(r1, r2, r1 + r2) * TAU;
	p += stir * (0.5 + r2) * vec3(sin(TIME * (0.31 + 0.23 * r1) + ph.x) + 0.35 * sin(TIME * 1.13 + ph.y),
		0.6 * sin(TIME * (0.27 + 0.2 * r2) + ph.y),
		cos(TIME * (0.29 + 0.25 * r1) + ph.z) + 0.35 * cos(TIME * 0.97 + ph.x));
	vec3 rel = mod(p - cam + box * 0.5, box) - box * 0.5;
	vec3 far = abs(rel) / (box * 0.5);
	float dist = max(length(rel), 0.001);
	float px = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float s = size * mix(0.55, 1.7, r2 * r2);
	float se = max(s, px * 1.1);
	// gone before the box's wall (the wrap is never seen), and before the lens
	v_a = (s * s) / (se * se) * smoothstep(1.0, 0.72, far.x) * smoothstep(1.0, 0.7, far.y) * smoothstep(1.0, 0.72, far.z) * smoothstep(0.45, 1.3, dist);
	v_a *= smoothstep(r1 - 0.06, r1 + 0.02, amount * 1.06);
	// a flat fleck turning over: it flashes and goes dull
	float t = sin(TIME * (0.7 + 1.9 * r1) + ph.z);
	v_turn = 0.4 + 0.9 * t * t;
	if (v_a < 0.002) {
		se = 0.0;
	}
	vec3 vp = (VIEW_MATRIX * vec4(cam + rel, 1.0)).xyz;
	vp.xy += VERTEX.xy * 2.0 * se;
	VERTEX = vp;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = exp(-dot(q, q) * 2.6) * v_a * v_turn * gain;
	if (a < 0.0015) {
		discard;
	}
	ALBEDO = tint;
	ALPHA = a;
}

// small things scatter light forward: brightest looking toward the lamp or the moon, faint with it behind you
void light() {
	float c = max(dot(-LIGHT, VIEW), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.3 + 1.7 * c * c * c) / PI;
}
