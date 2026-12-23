shader_type spatial;
render_mode unshaded, shadows_disabled, ambient_light_disabled, blend_add, depth_draw_never, cull_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
// Four-point starburst + soft halo. Billboarded. Additive: the screen gets ALBEDO x ALPHA.

uniform vec4 color : source_color = vec4(0.5, 2.4, 2.2, 1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float spike_x = exp(-abs(p.x) * 18.0) * exp(-abs(p.y) * 2.4);
	float spike_y = exp(-abs(p.y) * 18.0) * exp(-abs(p.x) * 2.4);
	float halo = exp(-r * r * 3.6);
	float a = (spike_x + spike_y) * 1.15 + halo * 0.55;
	a *= 0.75 + 0.25 * sin(TIME * 2.1);
	// soft where the star cuts into a surface: the metres between it and the solid scene behind (reverse-z depth taken back to view
	// space, as shell.gdshader does; raw depths are not distances and dimmed the star against ground or sky far off)
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float edge = smoothstep(0.0, 0.3, -sv.z / sv.w + VERTEX.z);
	a *= mix(0.15, 1.0, edge);
	// An unshaded material draws ALBEDO (the engine: `frag_color = vec4(albedo, alpha)` under MODE_UNSHADED; EMISSION is not read),
	// so with only EMISSION written ALBEDO stayed white and every bolt, spit orb and staff piece star was white (LL-67). Now its own
	// hue at the same peak as the white it drew (the brightest channel 1, under the 1.15 glow threshold as before).
	ALBEDO = color.rgb / max(max(color.r, color.g), max(color.b, 1e-3));
	ALPHA = clamp(a, 0.0, 1.0);
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
