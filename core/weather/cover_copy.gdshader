shader_type canvas_item;
render_mode blend_disabled;
// The weather cover copied into an 8-bit picture for the save (core/weather/cover_sim.gd _snapshot): every texel as it is, clamped.
#include "res://core/weather/surface_cover.gdshaderinc"

void fragment() {
	ivec2 sz = textureSize(cover_tex, 0);
	COLOR = clamp(texelFetch(cover_tex, ivec2(floor(UV * vec2(sz))), 0), 0.0, 1.0);
}
