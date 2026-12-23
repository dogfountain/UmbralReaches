shader_type spatial;
// A seal's light veil (ward_seal.gd look "light"): threads of light pouring down the opening, three bands of broken runes
// across it, every edge soft. Additive, unshaded.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/vfx/additive_fog.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.5, 0.3, 1.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 uv = UV;
	float edge = smoothstep(0.0, 0.18, uv.x) * smoothstep(1.0, 0.82, uv.x) * smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.9, uv.y);
	float flow = n(vec2(uv.x * 9.0, uv.y * 3.0 - TIME * 0.35)) * 0.6 + n(vec2(uv.x * 23.0, uv.y * 7.0 - TIME * 0.8)) * 0.4;
	float threads = smoothstep(0.45, 0.85, flow);
	// The runes (TC13, 2 Dec: from the summit stair's foot the three bands read as hard purple bars laid over the treads): each glyph
	// a soft dash that breathes on its own, the band's line a soft gaussian that wanders a little, and the bands dim with distance,
	// so they are read close to the veil and are a faint shimmer from down the stair.
	float runes = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float y = 0.3 + 0.2 * fi + (n(vec2(uv.x * 6.0, fi * 5.1)) - 0.5) * 0.02;
		vec2 gid = vec2(floor(uv.x * 13.0 + fi * 3.7), fi);
		float glyph = smoothstep(0.38, 0.62, h(gid)) * (0.55 + 0.45 * sin(TIME * (0.6 + h(gid + 7.0)) + h(gid + 3.0) * 6.28));
		float cell = fract(uv.x * 13.0 + fi * 3.7);
		float dash = smoothstep(0.12, 0.3, cell) * smoothstep(0.88, 0.7, cell);
		float d = (uv.y - y) / 0.011;
		runes += exp(-d * d) * glyph * dash;
	}
	float near = mix(0.3, 1.0, 1.0 - smoothstep(7.0, 18.0, length(VERTEX)));
	runes *= near;
	float pulse = 0.85 + 0.15 * sin(TIME * 1.3 + uv.y * 4.0);
	vec4 o = add_rgba(tint * (0.06 + 0.32 * threads + 0.3 * runes) * edge * pulse);      // (the fade is in ALPHA: additive_fog.gdshaderinc)
	ALBEDO = o.rgb;
	ALPHA = o.a;
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
