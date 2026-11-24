shader_type canvas_item;
render_mode blend_disabled;
// The weather cover under a few points (core/weather/cover_sim.gd reads this 16 x 1 picture back asynchronously): pixel 4 * i + t is
// tile t (surface_cover.gdshaderinc) at point i.
#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec4 pts[4];

void fragment() {
	int px = int(floor(UV.x * 16.0));
	int i = px / 4;
	int t = px - i * 4;
	vec2 xz = pts[i].xy;
	vec2 uv = (xz - cover_rect.xy) * cover_rect.zw;
	vec4 v = vec4(0.0);
	if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		v = cv_tile(uv, float(t));
	}
	COLOR = v;
}
