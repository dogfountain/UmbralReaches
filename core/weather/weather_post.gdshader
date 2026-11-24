shader_type canvas_item;
render_mode blend_mix;
// THE WEATHER ON THE LENS (weather_fx.gd; Luke, 24 Nov, "rain on the lens or frost at screen edges, used tastefully"). A full-screen overlay that
// reads NOTHING back (no screen texture: no extra copy of the frame), so it costs only its own alpha:
//   lens   rain drops sliding down the glass: a soft dark rim and a pale highlight, 0 clear .. 1 a downpour
//   frost  ice crystals creeping in from the edges of the screen
//   tint   rgb the weather's colour (ash brown, blood red, void violet), a = how much it veils the frame (kept low: it grades, it never hides)
//   vig    the vignette: the weather closing in
// Every value is eased by the script per frame. Tiered by the script (Low: tint and vignette only; Medium: + frost; High: + the lens).
uniform float lens = 0.0;
uniform float frost = 0.0;
uniform vec4 tint : source_color = vec4(0.0);
uniform float vig = 0.0;
uniform float clock = 0.0;
uniform float aspect = 1.78;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// one layer of lens drops: a grid of cells, each with a drop that wells up, slides a little, and goes
vec4 drops(vec2 uv, float scale, float t, float amount) {
	vec2 g = uv * vec2(scale * aspect, scale);
	vec2 id = floor(g);
	float h = hash(id);
	float life = fract(t * (0.04 + h * 0.05) + h * 7.0);
	if (h > amount || life > 0.92) {
		return vec4(0.0);
	}
	vec2 f = fract(g) - 0.5;
	f.y += (life - 0.5) * 0.6;                         // it slides down as it lives
	float r = (0.12 + 0.2 * hash(id + 3.1)) * smoothstep(0.0, 0.18, life) * (1.0 - smoothstep(0.7, 0.92, life));
	float d = length(f * vec2(1.0, 0.85));
	float body = smoothstep(r, r * 0.55, d);
	float rim = smoothstep(r * 1.15, r, d) - smoothstep(r, r * 0.8, d);
	float spec = smoothstep(r * 0.5, 0.0, length(f - vec2(-r * 0.3, -r * 0.35)));
	return vec4(rim * 0.5 + body * 0.07, spec * 0.8, body, 0.0);
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	float rad = length(c * vec2(1.0, 0.8));
	vec4 col = vec4(0.0);

	// tint and vignette
	float v = smoothstep(0.35, 0.95, rad) * vig;
	col.rgb += tint.rgb * tint.a * (0.35 + v);
	col.a += tint.a * 0.5 + v * 0.55;

	// frost creeping in from the edges, its crystals jagged
	if (frost > 0.002) {
		float n = vnoise(uv * 14.0) * 0.5 + vnoise(uv * 33.0 + 7.0) * 0.3 + vnoise(uv * 71.0) * 0.2;
		float edge = smoothstep(0.62 - frost * 0.32, 0.95, rad * 1.5 + (n - 0.5) * 0.35);
		float crystal = smoothstep(0.5, 0.9, n) * edge;
		col.rgb += vec3(0.75, 0.88, 1.0) * (edge * 0.5 + crystal * 0.5);
		col.a += clamp(edge * 0.55 + crystal * 0.3, 0.0, 0.85) * frost;
	}

	// rain on the lens: two layers of drops
	if (lens > 0.002) {
		vec4 d1 = drops(uv, 9.0, clock, lens);
		vec4 d2 = drops(uv + 0.37, 17.0, clock * 1.3, lens * 0.9);
		col.rgb += vec3(0.04, 0.06, 0.1) * (d1.x + d2.x) + vec3(0.85, 0.92, 1.0) * (d1.y + d2.y);
		col.a += (d1.x + d2.x) * 0.55 + (d1.y + d2.y) * 0.4 + (d1.z + d2.z) * 0.06;
	}
	COLOR = vec4(clamp(col.rgb, 0.0, 1.5), clamp(col.a, 0.0, 0.9));
}
