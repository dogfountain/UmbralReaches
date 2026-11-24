shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// The near weather particles that make their own light (weather_fx.gd: sparks and embers, falling cinders). Real sparks: a hot point a few
// millimetres across with the short tail of its motion, flickering as it burns and dimming as it dies (INSTANCE_CUSTOM.y, the age).
// Shape in weather_mote.gdshaderinc.
#include "res://core/weather/weather_mote.gdshaderinc"

uniform float heat = 2.0;                 // how far past white the core burns (bloom picks only the hottest)
uniform float flicker = 1.0;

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
	float fl = mix(1.0, 0.45 + 0.55 * sin(TIME * (11.0 + v_seed * 17.0) + v_seed * 50.0), flicker);
	float life = smoothstep(0.0, 0.08, v_age) * (1.0 - smoothstep(0.55, 1.0, v_age));
	float hot = 1.0 - UV.y * 0.75;
	ALBEDO = COLOR.rgb * heat * a * fl * life * hot;
}
