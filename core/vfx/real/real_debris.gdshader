shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;
// Small tumbling chunks for the real-FX kit (stone, ash, bone, charred wood): a billboard with an irregular silhouette, lit by
// the scene's lights off a faceted normal, glowing at the edges while it is still hot. Arcs and bounces come from
// real_motion.gdshader (no physics bodies). INSTANCE_CUSTOM: x spin, y seed, z size, w age.
// Per pool slot: tint (albedo), glow (HDR edge heat), glow_decay.

uniform vec4 tint : source_color = vec4(0.07, 0.065, 0.07, 1.0);
uniform vec3 glow = vec3(2.4, 0.7, 0.15);
uniform float glow_decay = 3.0;

varying float v_age;
varying float v_seed;
varying float v_rot;

float h1(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float rot = INSTANCE_CUSTOM.x;
	float cs = cos(rot);
	float sn = sin(rot);
	vec2 q = VERTEX.xy;
	vec2 rq = vec2(q.x * cs - q.y * sn, q.x * sn + q.y * cs);
	vec3 world = c + (INV_VIEW_MATRIX[0].xyz * rq.x + INV_VIEW_MATRIX[1].xyz * rq.y) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
	v_age = INSTANCE_CUSTOM.w;
	v_seed = INSTANCE_CUSTOM.y;
	v_rot = rot;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float ang = atan(q.y, q.x) + v_rot;
	float edge = 0.62 + 0.3 * h1(floor(ang * 1.3 + v_seed * 20.0));
	float r = length(q);
	if (r > edge) {
		discard;
	}
	float facet = h1(floor((ang + 3.2) * 0.9) + v_seed * 31.0);
	NORMAL = normalize(vec3(cos(ang) * 0.6 * facet, sin(ang) * 0.6 * (1.0 - facet), 0.8));
	ALBEDO = tint.rgb * (0.7 + 0.6 * facet);
	ROUGHNESS = 0.9;
	float heat = pow(max(0.0, 1.0 - v_age), glow_decay);
	EMISSION = glow * heat * smoothstep(edge - 0.35, edge, r);
	ALPHA = 1.0 - smoothstep(0.82, 1.0, v_age);
}
