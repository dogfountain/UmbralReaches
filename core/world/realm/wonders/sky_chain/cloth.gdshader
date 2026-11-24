shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Pilgrims' cloths tied to the Sky Chain's iron: faded dye, sways from the knot (UV.y 0) to the tail (1).
// Per instance, the wind phase comes from where the cloth hangs, so no two move alike.

#include "res://core/world/reactive/cloth_wind.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float ph = o.x * 0.37 + o.z * 0.29 + o.y * 0.11;
	float k = UV.y * UV.y;
	// the old sway, kept as the calm air's own movement, plus the weather's wind: it streams downwind and gusts
	VERTEX.x += (sin(TIME * 1.7 + ph) * 0.16 + sin(TIME * 3.1 + ph * 2.0) * 0.05) * k * 0.6;
	VERTEX.z += (cos(TIME * 1.3 + ph * 1.3) * 0.12) * k * 0.6;
	vec3 w = cloth_wind(o, UV.y);
	// the wind offset is in the world; the vertices are in model space (these cloths hang upright, unscaled)
	VERTEX += inverse(mat3(MODEL_MATRIX)) * cloth_wind(o, UV.y);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
