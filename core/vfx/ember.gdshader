shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/vfx/drift.gdshaderinc"
// An ember that rises off a fire, a burst or a dying foe: a soft hot point that winks as it turns and goes with the wind (it rose straight
// up through a gale). Drawn from a ParticleProcessMaterial: INSTANCE_CUSTOM y its age 0..1; COLOR its colour (HDR) and its fade.
uniform vec3 tint = vec3(1.0);
instance uniform vec2 air = vec2(1.0, 1.0);      // the share of the wind that reaches it; the life of a particle (s)

varying flat float v_wink;

void vertex() {
	float age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float seed = fract(float(INSTANCE_ID) * 0.61803 + 0.137);
	vec3 c = MODEL_MATRIX[3].xyz + air_drift(age * air.y, air.x * (0.75 + 0.5 * seed));
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	float w = sin(TIME * (9.0 + 8.0 * seed) + seed * 40.0);
	v_wink = 0.72 + 0.28 * w * mix(0.3, 1.0, age);
}

void fragment() {
	float r = clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0);
	ALBEDO = COLOR.rgb * tint * v_wink;
	ALPHA = clamp(r * r * (3.0 - 2.0 * r), 0.0, 1.0) * COLOR.a * smoothstep(0.35, 1.5, -VERTEX.z);
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
