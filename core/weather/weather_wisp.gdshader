shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// WILL-O'-THE-WISPS (weather_fx.gd; Luke: "faint will-o'-the-wisp lights low over the fen that drift, hesitate and lead somewhere, few and
// small, their light touching the reeds and water"). Each is a pale cold flame the size of a candle's: a hot pin-point core, a small
// tongue that licks upward and gutters, the faintest bloom round it (no big halo: bloom picks only the core). It breathes on its own slow
// period. Billboarded; the MultiMesh's custom data: r = brightness 0..1 (the script fades each in and out), g = seed.
// Inside 2.5 m of the eye it is gone (never a ball over the lens). Fogged like the land: far off a wisp is a faint point in the murk.

uniform vec3 col : source_color = vec3(0.62, 0.95, 0.82);
uniform float energy = 28.0;
uniform float size = 0.65;
varying float v_b;
varying float v_seed;

void vertex() {
	v_b = INSTANCE_CUSTOM.r;
	v_seed = INSTANCE_CUSTOM.g;
	vec3 o = MODEL_MATRIX[3].xyz;
	float dist = length(CAMERA_POSITION_WORLD - o);
	v_b *= smoothstep(1.2, 2.5, dist);
	vec3 wp = o + INV_VIEW_MATRIX[0].xyz * VERTEX.x * size + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.25) * size * 1.6;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}

void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);          // y 0 base .. 1 tip
	float t = TIME * (1.7 + v_seed);
	q.x += sin(q.y * 6.0 - t * 4.0 + v_seed * 20.0) * 0.08 * q.y;
	float core = exp(-dot(vec2(q.x, q.y - 0.25) * vec2(9.0, 7.0), vec2(q.x, q.y - 0.25) * vec2(9.0, 7.0)));
	float tongue = smoothstep(0.42, 0.0, abs(q.x) / max(1.0 - q.y, 0.05) * 0.55) * smoothstep(0.0, 0.2, q.y) * (1.0 - smoothstep(0.45, 0.95, q.y));
	float halo = exp(-dot(vec2(q.x, q.y - 0.3), vec2(q.x, q.y - 0.3)) * 6.0) * 0.16;
	float breathe = 0.7 + 0.3 * sin(TIME * (0.8 + v_seed) + v_seed * 31.0) * sin(TIME * 2.9 + v_seed * 7.0);
	ALBEDO = col * (core * 1.4 + tongue * 0.35 + halo) * energy * v_b * breathe;
}
