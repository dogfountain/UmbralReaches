shader_type canvas_item;
render_mode blend_mix;
// THE WEATHER ON THE LENS (weather_fx.gd; Luke, 24 Nov, "rain on the lens or frost at screen edges, used tastefully"). A full-screen overlay that
// reads NOTHING back (no screen texture: no extra copy of the frame), so it costs only its own alpha:
//   frost  ice crystals creeping in from the edges of the screen
//   tint   rgb the weather's colour (ash brown, blood red, void violet), a = how much it veils the frame (kept low: it grades, it never hides)
//   vig    the vignette: the weather closing in
// Every value is eased by the script per frame. Tiered by the script (Low: tint and vignette only; Medium and High: + frost). The rain on the glass is weather_lens.gdshader.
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
		float fern = abs(fract(vnoise(uv * 120.0) * 3.0 + n * 4.0) - 0.5) * 2.0;
		float crystal = smoothstep(0.55, 0.75, n) * edge + smoothstep(0.15, 0.0, fern) * edge * 0.6;
		col.rgb += vec3(0.75, 0.88, 1.0) * (edge * 0.3 + crystal * 0.7);
		col.a += clamp(edge * 0.2 + crystal * 0.55, 0.0, 0.85) * frost;          // sharp feathers of ice, only a breath of haze
	}

	COLOR = vec4(clamp(col.rgb, 0.0, 1.5), clamp(col.a, 0.0, 0.9));
}
