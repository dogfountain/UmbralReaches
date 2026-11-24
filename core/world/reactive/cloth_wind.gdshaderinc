// Cloth in the weather's wind (the weather agent's shader globals wind_dir (vec2) and wind_strength (0..1), set from weather.gd). `cloth_wind(origin, k)`: the world-space offset for a vertex that hangs `k` (0 at its fixed edge .. 1 at its free
// end) from a thing at `origin`: it streams downwind, harder in a gust, with a little flutter across it. Call from vertex().
#include "res://core/weather/wind.gdshaderinc"      // the one declaration of the wind globals (a shader must not repeat them)

vec3 cloth_wind(vec3 origin, float k) {
	float ph = origin.x * 0.37 + origin.z * 0.29 + origin.y * 0.11;
	float s = 0.35 + wind_strength * 1.1;
	float along = dot(origin.xz, wind_dir);
	float gust = sin((along - wx_clock(TIME)) * 0.6 + ph) * 0.5 + 0.5;    // the weather's gust field runs through the cloth (its travel, metres: no jump when the wind changes)
	float lean = (0.18 + 0.5 * gust) * s * k * k;
	float flutter = (sin(TIME * 5.3 + ph * 2.0 + k * 6.0) * 0.5 + sin(TIME * 8.9 + ph + k * 9.0) * 0.25) * 0.05 * s * k;
	vec2 side = vec2(-wind_dir.y, wind_dir.x);
	vec2 h = wind_dir * lean + side * flutter;
	return vec3(h.x, -0.12 * lean, h.y);
}
