// the body of oss_glow.gdshader and oss_glow_one.gdshader (the one-sided pane: glass drawn only from outside)

uniform vec3 glass : source_color = vec3(1.0, 0.58, 0.28);
uniform float energy = 0.95;
uniform float quarry = 7.0;          // diamonds per metre along each diagonal
uniform float style = 0.0;           // 1: a slit's leaded lights (LitGlass "slit", 1 Dec): small upright panes, each its own warmth and
                                     // tint, grime low in each pane and in streaks, a faint uneven room behind; 0: as before

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(wn);
	float hot;
	if (n.y > 0.7) {
		vec2 c = wp.xz * 9.0;
		float w = max(fwidth(c.x), fwidth(c.y));
		float h = hash(floor(c));
		hot = mix(mix(0.3, 1.2, h * h), 0.75, smoothstep(0.4, 1.0, w));
	} else {
		vec2 q = n.x > n.z ? wp.zy : wp.xy;
		vec2 d = vec2(q.x + q.y, q.x - q.y) * quarry;
		vec2 f = abs(fract(d) - 0.5);
		float w = max(fwidth(d.x), fwidth(d.y));
		float lead = smoothstep(0.39 - w, 0.39 + w, max(f.x, f.y));
		lead *= 1.0 - smoothstep(0.2, 0.5, w);
		float pane = mix(0.82, 0.5 + 0.55 * hash(floor(d)), 1.0 - smoothstep(0.2, 0.5, w));
		// (14 Dec, the visual audit 13) and the room behind is never even: a slow unevenness the distance keeps when the quarries go
		hot = mix(pane * (0.74 + 0.5 * vnoise(q * 1.3 + vec2(3.0, 1.0))), 0.06, lead);
	}
	vec3 tint = vec3(1.0);
	if (style > 0.5 && n.y <= 0.7) {
		// leaded lights 0.2 x 0.28 m: the came dark, each pane its own warmth (a lamp-lit room is never even) and a little hue
		vec2 q = n.x > n.z ? wp.zy : wp.xy;
		vec2 pc = q / vec2(0.2, 0.28);
		vec2 cell = floor(pc);
		vec2 f = fract(pc);
		vec2 w2 = fwidth(pc);
		float came = 1.0 - smoothstep(0.06, 0.06 + 1.5 * max(w2.x, w2.y), min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
		came *= 1.0 - smoothstep(0.3, 0.8, max(w2.x, w2.y));
		float h = hash(cell + vec2(3.1, 7.7));
		float pane = 0.62 + 0.38 * h;
		tint = mix(vec3(1.0, 0.86, 0.72), vec3(1.0, 1.04, 1.1), hash(cell + vec2(11.0, 2.0)));      // amber to paler glass
		// grime: settled low in each pane and down the glass in faint streaks
		float grime = smoothstep(0.55, 0.0, f.y) * 0.25 + smoothstep(0.35, 0.8, vnoise(vec2(q.x * 9.0, q.y * 1.3))) * 0.3;
		// the room behind: a warm, uneven glow (a lamp off to one side, dark shapes before it)
		float room = 0.65 + 0.45 * vnoise(q * 1.6 + vec2(2.0, 5.0)) - 0.25 * smoothstep(0.55, 0.8, vnoise(vec2(q.x * 4.0, q.y * 0.7)));
		hot = mix(pane * room * (1.0 - grime), 0.04, came);
	}
	if (n.y <= 0.7) {
		// (14 Dec, the visual audit 13: the abbey's row of windows was one flat orange slit a dozen times.) No two rooms are lit
		// alike: a slow field along the wall (about a window's pitch) takes a window from a low candle to a full fire and from
		// amber to paler glass, and it holds at any distance
		vec2 bq = vec2(n.x > n.z ? wp.z : wp.x, wp.y);
		hot *= mix(0.2, 1.12, smoothstep(0.25, 0.75, vnoise(bq * vec2(0.46, 0.3) + vec2(5.0, 9.0))));
		tint *= mix(vec3(1.0, 0.8, 0.62), vec3(1.0, 1.02, 0.98), vnoise(bq * vec2(0.37, 0.26) + vec2(31.0, 4.0)));
	}
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	hot *= mix(0.45, 1.0, facing);
	ALBEDO = glass * tint * COLOR.rgb * hot * energy;
}
