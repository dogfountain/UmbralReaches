shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// HALF-SEEN FIGURES IN THE GHOST MIST (weather_fx.gd; Luke: "ghost mist as pale mist with half-seen figures and cold breath, not teal
// bokeh"). A card standing on the ground, turned about its upright axis to the eye; the shape is drawn from distance fields: a hooded
// head, narrow shoulders, a robe falling to a ragged hem that thins into the mist, no face. Pale, barely there (a few percent), torn by
// rising noise, softened where it meets the ground and anything in front of it (the depth). Each figure fades in, stands, and is gone
// (`fade`, the script's). Fogged like the land: the farther the fainter.

uniform vec3 col : source_color = vec3(0.56, 0.62, 0.64);
uniform float alpha = 0.28;
uniform float clock = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float fade = 0.0;                 // per figure (each its own material: the project's instance-uniform buffer is full)
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - o;
	to.y = 0.0;
	to = normalize(to + vec3(1e-4, 0.0, 0.0));
	vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 wp = o + rt * VERTEX.x * sc.x + vec3(0.0, 1.0, 0.0) * VERTEX.y * sc.y;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(to, 0.0)).xyz;
}

void fragment() {
	// card UV: x -0.5..0.5 across, y 0 hem .. 1 crown
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float sway = sin(clock * 0.5 + seed * 9.0 + p.y * 2.0) * 0.02 * (1.0 - p.y);
	p.x += sway;
	float head = length((p - vec2(0.0, 0.86)) * vec2(1.0, 0.8)) - 0.095;
	float hood = length((p - vec2(0.0, 0.83)) * vec2(0.85, 0.7)) - 0.13;
	float w = mix(0.33, 0.15, smoothstep(0.0, 0.75, p.y));          // the robe narrows to the shoulders
	float robe = max(abs(p.x) - w, max(p.y - 0.76, -p.y));
	float d = min(min(head, hood), robe);
	float shape = smoothstep(0.03, -0.02, d);
	float tear = vnoise(vec2(p.x * 9.0 + seed, p.y * 6.0 - clock * 0.35)) * 0.6 + vnoise(vec2(p.x * 23.0, p.y * 17.0 - clock * 0.8)) * 0.4;
	shape *= smoothstep(0.3, 0.75, tear + p.y * 0.3) * (0.55 + 0.45 * vnoise(vec2(p.x * 4.0, p.y * 1.5 - clock * 0.2 + seed)));
	shape *= smoothstep(0.0, 0.3, p.y);                               // the hem thins into the mist
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = -up.z / up.w;
	float soft = clamp((scene_z + VERTEX.z) * 1.2, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(shape * alpha * fade * soft, 0.0, 1.0);
}
