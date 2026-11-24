// THE WEATHER'S WIND FOR EVERY VEGETATION SHADER (Luke, 24 Nov: "confirm the weather changes the way trees and grass sway").
// Four project shader globals, written by the Weather node (core/life/wildlife/weather.gd, a few times a second, eased), read here:
//   wind_dir         vec2   the wind's direction on the ground (xz), unit length
//   wind_strength    float  0 calm .. 1 gale (a clear night is 0.2)
//   wind_gust        vec2   the travelling gust field: x = how far the gusts have travelled so far (metres, integrated every frame by
//                           the weather from its eased speed, so the field never jumps when the wind changes), y = the speed now (m/s).
//                           The phase of a gust at a point is dot(pos, wind_dir) - wind_gust.x; read y only for particles.
//                           (Everything is eased by the weather every frame it changes: no stepping between updates.)
//   wind_turbulence  float  0..1 how broken the air is (leaves flutter harder, gusts lose their order)
// wx_shear (0..1) is a wind SHEAR sweeping through (the weather director: gale, tornado, storms): a hard crest running down the wind.
// Include with: #include "res://core/weather/wind.gdshaderinc"   (the shader must not declare these names itself)
// The cost is vertex math only: a few sin and one hash per vertex.

#ifndef UMBRAL_WIND_INC
#define UMBRAL_WIND_INC
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform vec2 wind_gust;
global uniform float wind_turbulence;
global uniform float wx_shear;

vec2 wx_dir() {
	return normalize(wind_dir + vec2(0.0001, 0.0));
}

// the gust field's clock (metres of travel; `t` is unused, kept so callers read like the old TIME form)
float wx_clock(float t) {
	return wind_gust.x;
}

// 0.6 in still air .. about 3.6 in a full gale (a clear night, 0.2, is 1.0: the look the foliage was authored in). Past half strength
// the grass is thrashed harder than linear (a gale flattens it: the lead's review, "no bending trees in the still").
float wx_gale() {
	return max(wind_strength - 0.4, 0.0) * (1.0 / 0.6);
}

float wx_amp() {
	return 0.6 + 2.0 * wind_strength + 1.0 * wx_gale() * wx_gale();
}

// The whole-tree lean by height and the branch sway by distance from the trunk, for a tree vertex at world position `wp` of a tree
// rooted at `org`. The trunk's own shader and its leaf cards both call this with the same arguments, so leaves stay on their branches.
// The lean grows with height squared (zero at the root, 0.0026 h^2 m at full wind: half a metre at 14 m), so the base the wanderer
// walks past, and the collision that does not move, stay put.
vec3 wx_tree(vec3 wp, vec3 org, float t) {
	float h = clamp(wp.y - org.y, 0.0, 14.0);
	if (h < 0.3) {
		return vec3(0.0);
	}
	vec2 d = wx_dir();
	float tg = wx_clock(t);
	float hs = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2832;
	float crest = 0.5 + 0.5 * sin((dot(org.xz, d) - tg) * 0.07);
	float lean = wind_strength * (0.35 + 0.65 * crest) + wx_shear * smoothstep(0.35, 1.0, crest) * 0.7;
	// a gale bends the crowns hard: up to three times the lean (about 2.5 m at a 14 m top), the calm night untouched
	float k = 0.0026 * h * h * lean * (0.8 + 0.2 * sin(tg * 0.3 + hs)) * (1.0 + 2.0 * wx_gale() * wx_gale());
	vec3 off = vec3(d.x, -0.03 * h * lean * 0.1, d.y) * k;
	float br = min(length(wp.xz - org.xz), 4.0);
	float bw = smoothstep(2.0, 6.0, h) * br;
	off += vec3(d.x, 0.0, d.y) * sin(tg * 0.55 + hs + br * 1.7 + h * 0.4) * bw * 0.05 * (0.3 + wind_strength + wx_shear)
		* (1.0 + wind_turbulence * 0.8);
	return off;
}
#endif
