shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap;
// The near weather particles that catch the light (weather_fx.gd: rain, sleet, hail, snow, ash, grit, leaves, locusts). Shape in
// weather_mote.gdshaderinc. LIT: a raindrop passing a brazier or a lit window is lit by it (and lit from behind: the drops shine against a
// fire), the lightning flash and the weather's own glow (`self_lit`) keep them visible in the dark.
#include "res://core/weather/weather_mote.gdshaderinc"

uniform float self_lit = 0.25;            // how much of the air's light the drop shows by itself (moon, sky, a flash)
uniform vec3 air_light : source_color = vec3(0.3, 0.35, 0.45);
uniform float back = 0.6;                 // light through the drop from behind

void vertex() {
	float ma;
	float mage;
	float mseed;
	mote_vertex(VERTEX, NORMAL, MODEL_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD, VIEWPORT_SIZE, INSTANCE_CUSTOM, INSTANCE_ID, ma, mage, mseed);
	v_a = ma;
	v_age = mage;
	v_seed = mseed;
}

void fragment() {
	float a = mote_cover(UV) * v_a * COLOR.a;
	if (a < 0.003) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * air_light * self_lit;
	BACKLIGHT = vec3(back);
	ALPHA = a;
}
