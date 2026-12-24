shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// One fallen leaf (leaf_fall.gdshader moves it): a small cupped card whose outline is drawn here by its tree's kind (lobed oak, round birch,
// long willow, a pine's pair of needles), with its veins, its paler back and the light that comes through it. It lies on the ground a little
// curled. Cut out (no blending), so it sorts, takes the fog and the moon's shadow like the rest of the wood.
uniform float backlight = 0.55;
global uniform float wetness;
varying flat float v_kind;
varying flat float v_seed;

void vertex() {
	v_kind = INSTANCE_CUSTOM.x;
	v_seed = INSTANCE_CUSTOM.y;
	float slim = v_kind < 0.5 ? 0.72 : (v_kind < 1.5 ? 0.8 : (v_kind < 2.5 ? 0.3 : 0.16));
	float cup = mix(0.12, 0.42, fract(v_seed * 7.31));
	float x = VERTEX.x * 2.0;
	float z = VERTEX.z * 2.0;
	VERTEX.y += cup * (x * x * 0.45 + z * z * 0.3) * (v_kind > 2.5 ? 0.2 : 1.0);
	NORMAL = normalize(vec3(-x * cup * 0.9 / slim, 1.0, -z * cup * 0.6));
	VERTEX.x *= slim;
	if (COLOR.a < 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float ax = abs(q.x);
	float t = q.y * 0.5 + 0.5;                          // 0 the stalk .. 1 the tip
	float hw;
	if (v_kind < 0.5) {
		hw = sin(PI * pow(clamp(t, 0.0, 1.0), 0.8)) * (0.72 + 0.28 * cos(t * 26.0));      // an oak's lobes
	} else if (v_kind < 1.5) {
		hw = pow(clamp(1.0 - t, 0.0, 1.0), 0.75) * smoothstep(0.02, 0.3, t) * 1.35;       // a birch's heart
	} else if (v_kind < 2.5) {
		hw = sin(PI * t);
	} else {
		hw = 1.0;
	}
	float d = v_kind > 2.5 ? 0.3 - abs(ax - mix(0.05, 0.7, t)) : hw - ax;
	d = max(d, (0.1 - ax) * step(t, 0.14));             // the stalk
	float w = max(fwidth(d), 0.001);
	float vein = 1.0 - smoothstep(0.03, 0.1, ax);
	vein = max(vein, 0.5 * (1.0 - smoothstep(0.05, 0.22, abs(fract((t + ax * 0.35) * 6.0) - 0.5))) * step(v_kind, 1.5));
	vec3 c = COLOR.rgb * (0.82 + 0.3 * vein);
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.3, d)) * (FRONT_FACING ? 1.0 : 1.25);
	ALBEDO = c * (1.0 - 0.4 * wetness);
	ROUGHNESS = mix(0.72, 0.35, wetness);
	SPECULAR = mix(0.04, 0.4, wetness);                 // (dry litter is matt: a glint off its edge read as white paper)
	BACKLIGHT = c * backlight * (1.0 - 0.6 * vein) * step(v_kind, 2.5);
	ALPHA = clamp(d / w + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
