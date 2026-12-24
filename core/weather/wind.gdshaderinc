// THE WEATHER'S WIND FOR EVERY VEGETATION SHADER (Luke, 24 Nov: "confirm the weather changes the way trees and grass sway").
// Four project shader globals, written by the Weather node (core/life/wildlife/weather.gd, a few times a second, eased), read here:
//   wind_dir         vec2   the wind's direction on the ground (xz), unit length
//   wind_strength    float  0 calm .. 1 gale (a clear night is 0.2)
//   wind_gust        vec2   the travelling gust field: x = how far the gusts have travelled so far (metres, integrated every frame by
//                           the weather from its eased speed, and holding still where the camera is as the wind veers, so the field
//                           never jumps or runs backwards when the wind changes): the phase of a gust at a point is
//                           dot(pos, wind_dir) - wind_gust.x (wx_clock). y = the same travel without the veer: the clock of what
//                           swings in its own place (wx_swing)
//                           (Everything is eased by the weather every frame it changes: no stepping between updates.)
//   wind_turbulence  float  0..1 how broken the air is (leaves flutter harder, gusts lose their order)
//   wind_drift       vec2   how far the air itself has gone over the land (world xz, metres, integrated along the wind as it was: the
//                           gust fronts ride on it, wx_gust_at), wrapped every WX_GUST_CELL x 64 m, where their pattern repeats
// wx_shear (0..1) is a wind SHEAR sweeping through (the weather director: gale, tornado, storms): a hard crest running down the wind.
// Include with: #include "res://core/weather/wind.gdshaderinc"   (the shader must not declare these names itself)
// The cost is vertex math only: a few sin and one hash per vertex.

#ifndef UMBRAL_WIND_INC
#define UMBRAL_WIND_INC
#include "res://core/world/realm/flora/flora_hash.gdshaderinc"   // flora_keep: a stable hash (30 Nov, LL-51: the sine hash on world positions lost precision far from the origin)
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform vec2 wind_gust;
global uniform float wind_turbulence;
global uniform float wx_shear;
global uniform vec2 wind_drift;

vec2 wx_dir() {
	return normalize(wind_dir + vec2(0.0001, 0.0));
}

// the gust field's clock (metres of travel; `t` is unused, kept so callers read like the old TIME form)
float wx_clock(float t) {
	return wind_gust.x;
}

// the clock a limb or a blade swings by (metres of travel; no veer in it)
float wx_swing() {
	return wind_gust.y;
}

// THE GUST FRONTS (24 Dec): 0 in a lull .. 1 inside a front, at a place on the land. Patches of stronger wind some 15-40 m across, broken at
// their edges, that travel with the air: the grass goes over under one, the crowns beside it bend a moment later, more leaves let go. (The
// gusts were sines of one length, so a meadow moved in even parallel stripes, and the grass, the trees and the leaves each kept their own.)
const float WX_GUST_CELL = 24.0;          // = weather_wind.gd GUST_CELL
float wx_lat(vec2 i, float n) {
	return flora_hash(mod(i, n) + 0.5);
}
float wx_vnoise(vec2 p, float n) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wx_lat(i, n), wx_lat(i + vec2(1.0, 0.0), n), f.x), mix(wx_lat(i + vec2(0.0, 1.0), n), wx_lat(i + vec2(1.0, 1.0), n), f.x), f.y);
}
float wx_gust_at(vec2 xz) {
	vec2 p = (xz - wind_drift) / WX_GUST_CELL;
	return smoothstep(0.34, 0.74, wx_vnoise(p, 64.0) * 0.74 + wx_vnoise(p * 3.0 + 7.0, 192.0) * 0.26);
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
	float hs = flora_keep(org.xz) * 6.2832;
	float crest = 0.5 + 0.5 * sin((dot(org.xz, d) - tg) * 0.07);
	float lean = wind_strength * (0.35 + 0.65 * crest) + wx_shear * smoothstep(0.35, 1.0, crest) * 0.7;
	// a gale bends the crowns hard: up to three times the lean (about 2.5 m at a 14 m top), the calm night untouched
	float ts = wx_swing();
	float k = 0.0026 * h * h * lean * (0.8 + 0.2 * sin(ts * 0.3 + hs)) * (1.0 + 2.0 * wx_gale() * wx_gale());
	vec3 off = vec3(d.x, -0.03 * h * lean * 0.1, d.y) * k;
	float br = min(length(wp.xz - org.xz), 4.0);
	float bw = smoothstep(2.0, 6.0, h) * br;
	off += vec3(d.x, 0.0, d.y) * sin(ts * 0.55 + hs + br * 1.7 + h * 0.4) * bw * 0.05 * (0.3 + wind_strength + wx_shear)
		* (1.0 + wind_turbulence * 0.8);
	return off;
}

// THE AUTHORED TREES (the Blender flora, docs/world_aaa/flora_blender.md). The models carry what the wind needs instead of the
// shader guessing it from the geometry: `sway` is the mesh's UV2, x = the branch's own weight (0 on the trunk and the roots -> 1 at
// the twig tips, rising along each limb from the weight where it leaves its parent), y = the branch's phase (one per primary limb,
// inherited by its branches and twigs). The bark and every leaf card on a twig carry the same pair, so both move alike here.
//   1 the whole tree leans by height squared from the root (the same lean as wx_tree: zero at the roots, so TreeBody stays true),
//   2 each limb bends down the wind and bobs across it by its weight squared, its phase setting when it moves,
//   3 the travelling gust field (wind_gust.x) reaches each branch in turn, so a gust runs through a crown as a wave.
// (24 Dec: the gale's threefold lean, wx_tree's, had been left behind when the trees were remodelled: a storm moved a great oak's head by
// less than half a metre. And a limb swings by its size: what reads on a birch was 4 cm on a 20 m oak.)
vec3 wx_tree_authored(vec3 wp, vec3 org, vec2 sway) {
	vec2 d = wx_dir();
	float tg = wx_clock(0.0);
	float hs = flora_keep(org.xz) * 6.2832;
	float crest = wx_gust_at(org.xz);
	float lean = wind_strength * (0.35 + 0.65 * crest) + wx_shear * smoothstep(0.35, 1.0, crest) * 0.7;
	float h = clamp(wp.y - org.y, 0.0, 14.0);
	float storm = wx_gale() * wx_gale();
	vec3 off = vec3(d.x, -0.003 * h * lean, d.y) * (0.0026 * h * h * lean * (0.88 + 0.12 * sin(wx_swing() * 0.11 + hs)) * (1.0 + 1.8 * storm));
	float w = clamp(sway.x, 0.0, 1.0);
	if (w > 0.001) {
		float ph = sway.y * 6.2832 + hs;
		float gust = 0.55 + 0.45 * sin((dot(wp.xz, d) - tg) * 0.21 + ph * 0.25);
		float amp = (0.04 + 0.3 * wind_strength + 0.22 * wx_shear + 0.3 * storm) * gust * (1.0 + wind_turbulence * 0.4)
			* mix(0.75, 1.35, crest) * mix(0.8, 1.7, smoothstep(2.0, 14.0, h));
		// the clock is the gust field's travel (integrated each frame, never jumps): a clear night's ~2.4 m/s swings a limb about once in
		// 7 s, a gale's ~9 m/s about once in 2 s (a limb is heavy: a faster swing read as a flapping cartoon, and smeared under TAA)
		float ts = wx_swing();
		float sw = sin(ts * 0.34 + ph) * 0.65 + sin(ts * 0.79 + ph * 1.9) * 0.35;
		vec2 perp = vec2(-d.y, d.x);
		off += (vec3(d.x, 0.0, d.y) * (0.55 + 0.45 * sw) + vec3(perp.x, 0.0, perp.y) * sw * 0.3 + vec3(0.0, -0.15 * sw * sw, 0.0))
			* (w * w) * amp * 0.7;
	}
	return off;
}

// A BUSH (shrub, bramble, gorse, dead scrub: the undergrowth's stems and cards, which share the trees' shaders and `sway`): its canes bow
// down the wind from the foot by their height, each on its phase, further under a gust front. (24 Dec: they were moved as trees are, by
// height squared from a root a metre below them: a centimetre in a clear night, six in a gale, beside grass that bent by twenty.)
// Nothing at sway 0: the logs, stumps and roots on the same bark stay put.
vec3 wx_bush(vec3 wp, vec3 org, vec2 sway) {
	float g = smoothstep(0.0, 0.4, sway.x) * clamp((wp.y - org.y) * 0.75, 0.0, 1.5);
	if (g <= 0.001) {
		return vec3(0.0);
	}
	vec2 d = wx_dir();
	float ph = sway.y * 6.2832 + flora_keep(org.xz) * 6.2832;
	float ts = wx_swing();
	float front = wx_gust_at(org.xz);
	float amp = (0.03 + 0.24 * wind_strength + 0.2 * wx_shear + 0.2 * wx_gale() * wx_gale()) * mix(0.45, 1.3, front);
	float sw = sin(ts * 0.62 + ph) * 0.65 + sin(ts * 1.37 + ph * 1.9) * 0.35;
	vec3 off = vec3(d.x, 0.0, d.y) * (0.62 + 0.38 * sw) + vec3(-d.y, 0.0, d.x) * sw * 0.28;
	off *= amp * g;
	off.y -= dot(off.xz, off.xz) * 0.5;
	return off;
}

// A leaf card's own flutter on top of its branch (the authored card weight: 0 at the pivot where it is held -> 1 at its free end, and
// its phase): it flaps up and down along a direction its phase picks and shivers along the wind, harder in broken air.
// Only the vertex's own data and the globals: never NORMAL (a depth prepass may see a different NORMAL than the colour pass, and a
// card displaced differently in the two passes failed its depth test in patches: crowns turned to see-through ghosts in a gale).
vec3 wx_flutter(float weight, float phase, float t) {
	float ph = phase * 6.2832;
	// (fixed rates: a rate that followed the eased turbulence swept the phase by TIME x its change, a burst of flicker as the wind rose)
	float k = weight * (0.01 + 0.035 * wind_strength + 0.035 * wind_turbulence + 0.02 * wx_shear);
	vec2 d = wx_dir();
	vec3 flap = normalize(vec3(sin(ph * 3.1), 1.4, cos(ph * 3.1)));
	return (flap * sin(t * 6.1 + ph) + vec3(d.x, 0.35, d.y) * sin(t * 3.7 + ph * 1.7) * 0.5) * k;
}
#endif
