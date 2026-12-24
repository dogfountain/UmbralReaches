#include "res://core/weather/surface_cover.gdshaderinc"   // the weather's cover: snow, flood, ash, scorch ... (docs/world_aaa/weather_world.md)
// Hollow Fen pools (core/world/realm/realm_land.gd): black, still, peaty water. Edges fade into the
// mud by water depth (depth texture), slow wind ripples move the highlights.
//
// r35 (lane D): the reflection is ours, not the engine's. The sky radiance cubemap is a soft violet
// blur, and at grazing angles its Schlick fresnel turned whole pools milky white (they read as
// frost, not water). Now ambient_light_disabled drops the engine's ambient and radiance terms for
// this material (cheaper: no cubemap taps), and the water mirrors an analytic night sky along the
// rippled reflection vector instead: deep zenith, a pale horizon band and the vortex's violet glow
// on the side it hangs (a broad lobe plus a tight one the ripples break into a glinting path toward
// it), weighted by a real water fresnel (F0 0.02) with a stylised floor. Lights (the moon,
// lanterns) still glint through the GGX specular. The ripple hash is sin-free. (Since 29 Nov the WATER_SSR variant,
// realm_water_ssr.gdshader on Medium and High, also marches the screen: see REFLECTIONS below. 30 Nov, the visuals audit LL-44.) Full-screen bench (3200x2000, paired A/B): -0.67 ms against the old water.
// Stiller (ripple 0.22 -> 0.16): peat pools, not a lake in wind.
// Soft shores: alpha ramps over ~0.25 m of water instead of 6 cm, and the shallows go darker
// (wet peat) before they go clear, so the shore is a dark band rather than a cut line.

#include "res://core/world/reactive/ripples.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform sampler2D tint_tex : source_color, filter_linear, repeat_disable, hint_default_white;   // each region's water hue (core/world/realm/water_tint.gd)
uniform vec4 tint_rect = vec4(0.0, 0.0, 1.0, 1.0);    // x0 z0 width depth of that map
uniform vec3 deep_color : source_color = vec3(0.006, 0.009, 0.012);
uniform vec3 shallow_color : source_color = vec3(0.022, 0.026, 0.024);
// (sky_zenith, sky_horizon and vortex_tint are hand copies of world/sky/vortex.gdshader's colours; nothing links them: change both)
uniform vec3 sky_zenith = vec3(0.016, 0.03, 0.11);    // night sky straight up, as the water sees it
uniform vec3 sky_horizon = vec3(0.08, 0.12, 0.27);    // the pale band at the horizon (fog-lit haze)
uniform vec3 vortex_tint = vec3(0.26, 0.2, 0.78);     // the vortex's glow on its side of the sky
uniform vec3 vortex_dir = vec3(0.0, 1.2, -1.0);       // = the sky material's vortex_dir (world/zones/ascension/environment.tres; it said
                                                      // (0, 0.35, -1) until 30 Nov: the vortex's glow and glint path in the water sat ~30 deg
                                                      // under the vortex in the sky, the visuals audit LL-43)
// the sky's light now (sky_life.gd): the mirrored sky and the "moonlit" foam follow the eclipse and the cloud (LL-42)
global uniform float sky_moon_glow;
global uniform float sky_cloud_cover;
uniform float sky_strength = 0.5;
uniform float mirror_dye = 0.4;      // how far the mirrored sky and scene are dyed to the water's own hue (0.55 until 14 Dec)
uniform float clear_a = 0.42;        // the body's alpha over a hand of water (the bed shows through the shallows)
uniform float clear_depth = 1.5;     // m of water looked through at which the body has closed (0.9)
uniform float vortex_path = 1.4;     // the vortex's glint path broken up by the ripples
uniform float ripple = 0.16;
uniform float fade_depth = 0.35;
// one piece of the water stilled and cleared (core/life/secrets/reactivity.gd: the fen, once the Bone Abbot is down): the sheet is one
// mesh for every pool, lake and river of the Realm, so the calm is a rect of it, eased in over CALM_EDGE m and by calm_k
uniform float calm_k = 0.0;
uniform vec4 calm_rect = vec4(0.0, 0.0, 1.0, 1.0);    // x0 z0 width depth (world)
uniform vec3 calm_shallow : source_color = vec3(0.05, 0.075, 0.085);
uniform vec3 calm_deep : source_color = vec3(0.012, 0.022, 0.03);
const float CALM_EDGE = 18.0;
const float RIPPLE_K = 1.5;          // the ripple pattern's slope against `ripple` (its own is about 0.3)
uniform float indoors = 0.0;          // 1: a cistern, a cave's or a hall's pool (water_flow.gd still()): no wind, rain, flood, snow or moon reaches it
uniform float wade_gain = 0.7;        // how hard a wader's rings (core/world/reactive/ripples.gd) tip the surface
uniform float shore_soft = 0.25;     // m of water over which a pool fades in at its shore
// r34 flora: seen from high above (overviews, the map camera) the pools read as holes: fresnel is ~0
// looking straight down and the peat colour is near black. Water always mirrors some sky, and more
// of it with distance; near (inside ~70 m) the look is unchanged but for the floor. (The far plane is 420 m: far_detail.gd.)
uniform float sky_floor = 0.14;      // share of the reflection kept looking straight down
uniform float far_sky = 0.55;        // extra sky sheen on far water (fades in 70..260 m)

varying vec3 wpos;


// sin-free hash (Hoskins)
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// THE TWO PATTERNS (24 Dec, the visuals pass): the ripples' slope and the foam's lace are tiling noise textures with mipmaps, built once at
// load (core/world/realm/water_flow.gd patterns()), read at several scales, each turned another way, so no tile shows. (They were value
// noise worked out in the shader: soft blobs, ruled streaks, and no fine ripple at all. A dozen reads replace some forty noises.)
// Every read gives its own derivatives (gx, gy = the surface point's): it stands inside branches, where implicit ones are undefined.
uniform sampler2D ripple_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lace_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
const mat2 TURN1 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
const mat2 TURN2 = mat2(vec2(0.28, -0.96), vec2(0.96, 0.28));

// the ripple's slope at p, k tiles a metre, turned by m
vec2 rip(mat2 m, vec2 p, float k, vec2 off, vec2 gx, vec2 gy) {
	return (textureGrad(ripple_tex, m * p * k + off, m * gx * k, m * gy * k).xy * 2.0 - 1.0) * m;
}
// the foam's lace: 1 on the threads, 0 in the holes (its mean is about 0.67)
float lace(vec2 p, float k, vec2 off, vec2 gx, vec2 gy) {
	return textureGrad(lace_tex, p * k + off, gx * k, gy * k).r;
}
// foam of density d (0 none, 0.3 a few threads, 1 a sheet with holes) out of the lace
float lace_cover(float d, float l) {
	float lo = mix(0.98, 0.46, d);
	float f = smoothstep(lo, lo + 0.34, l);
	return f * f * mix(0.75, 1.0, d) * smoothstep(0.0, 0.12, d);
}

// ==================================================================================================================================
// 24 Nov WATER AAA (Luke: "make the world triple A", water first; docs/world_aaa/water.md). Everything below is shader maths and one
// baked map (core/world/realm/water_flow.gd): no per-frame CPU. Tiers by `water_q` (0 Low, 1 Medium, 2 High; LightingQuality WATER rows).
//   flow      the river's flow map (direction, speed, river weight): two-phase flow (Vlachos, Portal 2): two layers of the pattern
//             each scrolled along the flow then reset, half a cycle apart, cross-faded by a triangle wave: no pop, no tiling seam
//   foam      streaks in the flow frame where the river is fast (narrows, the weir's drop), at its banks and in eddies; a lapping
//             shore line from the depth fade; the fall's plunge churn (white water, bubbles, outward rings)
//   shallows  clear-to-dark depth colour from the region tint, caustic light networks on shallow beds
//   weather   wind ripples (the weather's wind_dir / wind_strength shader globals, core/weather/wind.gdshaderinc),
//             rain rings from the rain falling now (cover_fall.y), storm chop at wind > 0.55
//   glints    bioluminescent motes in teal-green water (fen, mere, glade, the falls' pool)
// ==================================================================================================================================
global uniform float wetness;
uniform sampler2D flow_tex : filter_linear, repeat_disable, hint_default_transparent;
uniform vec4 flow_rect = vec4(0.0, 0.0, 1.0, 1.0);    // x0 z0 width depth of the flow map
uniform int water_q = 1;
uniform float bio_on = 1.0;
uniform float bio_gain = 1.0;
uniform float bio_floor = 0.0;                        // 1 = glints everywhere (the falls' pool)
#include "res://core/weather/wind.gdshaderinc"           // the weather's wind globals (core/weather/weather_wind.gd writes them, eased)
uniform float flow_speed = 1.0;
uniform float shore_foam = 0.7;
uniform float caustic_gain = 1.0;
uniform vec3 foam_col = vec3(0.45, 0.70, 0.78);       // moonlit foam (linear), kept under the glow threshold
uniform vec3 caustic_col = vec3(0.06, 0.62, 0.70);
uniform vec4 tint_force = vec4(0.0);                 // rgb, mix: forces the region tint (0 = use the map)
uniform vec4 churn = vec4(0.0, 0.0, 1.0, 0.0);        // world x, z, radius, gain: a plunge pool's boil (the fall sets it)

// value noise with its analytic gradient: (value, d/dx, d/dy)
vec3 vnoise_d(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash(i), b = hash(i + vec2(1, 0)), c = hash(i + vec2(0, 1)), d = hash(i + vec2(1, 1));
	return vec3(a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y,
		du.x * ((b - a) + (a - b - c + d) * u.y), du.y * ((c - a) + (a - b - c + d) * u.x));
}

// The river at p: (slope x, slope z, lace 0..1). dir is the unit flow, spd its 0..3 speed. Two layers of the patterns, each carried along
// the flow then reset, half a cycle apart, cross-faded; the reset comes at another time from place to place (jog), so the river never
// breathes as one. The lace is smeared along the flow (three reads up and down it): foam drawn out into streaks, not ruled into lines.
vec3 river_at(vec2 p, vec2 dir, float spd, float t, vec2 gx, vec2 gy) {
	const float T = 2.6;                                // s per cycle of one layer
	const mat2 M0 = mat2(1.0);
	float jog = vnoise(p * 0.03) * 2.0;
	vec3 acc = vec3(0.0);
	float w2 = 0.0;
	for (int i = 0; i < 2; i++) {
		float ph = fract(t / T + 0.5 * float(i) + jog);
		float w = 1.0 - abs(1.0 - 2.0 * ph);             // 0 at the reset, 1 half a cycle later
		vec2 q = p - dir * (spd * 1.2 * flow_speed * T) * (ph - 0.5) + vec2(float(i) * 17.3, float(i) * 5.7);
		vec2 sl = rip(M0, q, 0.17, vec2(0.0), gx, gy) * 0.8;
		float l = lace(q, 0.21, vec2(0.0), gx, gy);
		if (water_q >= 1) {
			sl += rip(TURN1, q, 0.52, vec2(0.3), gx, gy) * 0.8;
			l = (l + lace(q + dir * 0.26, 0.21, vec2(0.0), gx, gy) + lace(q - dir * 0.26, 0.21, vec2(0.0), gx, gy)) / 3.0;
		}
		acc += vec3(sl, l - 0.67) * w;
		w2 += w * w;
	}
	acc *= inversesqrt(w2);                              // keeps the contrast through the cross-fade
	return vec3(acc.xy, acc.z * 1.35 + 0.67);
}

// the wind's ripples: carried along the two axes the wind leans to, weighted by how much, on the weather's own travelled clock. (24 Dec:
// they were moved by wind_dir x TIME x a rate that followed the wind: a small change of either, an hour in, slid the whole pattern tens
// of metres in a moment, so the water raced and jumped whenever the wind veered or rose.)
vec2 wind_rip(vec2 p, vec2 wd, float k, float rate, vec2 gx, vec2 gy) {
	const mat2 M0 = mat2(1.0);
	float c = wind_gust.y * rate;
	return rip(M0, p - vec2(sign(wd.x) * c, 0.0), k, vec2(0.17, 0.4), gx, gy) * abs(wd.x)
		+ rip(M0, p - vec2(0.0, sign(wd.y) * c), k, vec2(0.61, 0.23), gx, gy) * abs(wd.y);
}

// a fallen leaf afloat: (cover, tone 0..1), one in a few cells of 1.1 m, turning slowly
vec2 leaf_at(vec2 q, float t, float px) {
	vec2 g = q * 0.9;
	vec2 id = floor(g);
	float h = hash(id + 31.7);
	if (h < 0.86) {
		return vec2(0.0);
	}
	float h2 = hash(id + 5.1);
	vec2 d = (fract(g) - 0.5 - (vec2(h2, hash(id + 9.3)) - 0.5) * 0.7) / 0.9;
	float a = h2 * 40.0 + sin(t * 0.25 + h * 90.0) * 0.8;
	d = vec2(cos(a) * d.x - sin(a) * d.y, sin(a) * d.x + cos(a) * d.y);
	float len = 0.05 + 0.03 * h2;
	float x = d.x / len;
	float wide = 0.4 * len * max(1.0 - x * x, 0.0) * (1.0 - 0.3 * x);          // pointed at both ends, fuller at the stalk
	return vec2(smoothstep(-px, max(0.006, px), wide - abs(d.y)), h2 * (0.75 + 0.25 * smoothstep(0.0, 0.004, abs(d.y))));
}

// one rain ring per cell that has a drop: the slope of an expanding ring
vec2 rain_ring(vec2 p, float t, float cells, float dens, float seed) {
	vec2 cp = p * cells + seed * 13.7;
	vec2 id = floor(cp);
	if (hash(id + 3.7) > dens) {
		return vec2(0.0);
	}
	vec2 f = fract(cp) - 0.5;
	vec2 off = (vec2(hash(id + 7.7), hash(id + 1.3)) - 0.5) * 0.4;
	float ph = fract(t * (0.9 + 0.5 * hash(id + 9.1)) + hash(id));
	vec2 d = f - off;
	float r = length(d);
	float x = (r - ph * 0.3) / 0.035;
	return d / max(r, 0.001) * (-x * exp(-x * x) * (1.0 - ph));
}

// light networks on a shallow bed at b (the bed's own point, not the surface's over it): where two drifting laces cross
float caustic(vec2 b, float t, vec2 gx, vec2 gy) {
	float a = lace(b, 0.29, vec2(t * 0.021, -t * 0.013), gx, gy);
	float c = lace(TURN1 * b, 0.37, vec2(-t * 0.017, t * 0.019), gx, gy);
	return smoothstep(0.66, 0.92, min(a, c));
}

// plankton motes: sparse, drifting, twinkling
float bio_glints(vec2 p, float t) {
	vec2 cp = p * 1.6 + vec2(t * 0.03, t * 0.02);
	vec2 id = floor(cp);
	vec2 f = fract(cp);
	float h = hash(id);
	if (h < 0.8) {
		return 0.0;
	}
	vec2 c = vec2(hash(id + 2.2), hash(id + 5.5)) * 0.6 + 0.2;
	float tw = 0.5 + 0.5 * sin(t * (0.6 + h * 1.4) + h * 40.0);
	return smoothstep(0.1, 0.0, length(f - c)) * tw * tw;
}

// the plunge pool's boil: (slope x, slope z, foam)
vec3 plunge_churn(vec2 p, float t) {
	vec2 d = p - churn.xy;
	float r = length(d);
	float cm = churn.w * (1.0 - smoothstep(churn.z * 0.12, churn.z, r));
	if (cm <= 0.001) {
		return vec3(0.0);
	}
	vec2 rad = d / max(r, 0.05);
	vec2 sl = rad * cos(r * 2.6 - t * 2.1) * 0.2 * cm * exp(-r / (churn.z * 0.7));     // rings going out
	float foam = 0.0;
	if (water_q >= 1) {
		vec3 a = vnoise_d(p * 1.9 - rad * t * 1.1);                                  // the boil, thrown outward
		sl += a.yz * 0.35 * cm;
		foam = cm * smoothstep(0.38, 0.8, a.x + cm * 0.3);
	}
	if (water_q >= 2) {
		vec2 cp = p * 5.0 + vec2(0.0, -t * 0.6);                                     // bubbles rising through it
		vec2 id = floor(cp);
		float h = hash(id);
		foam += step(0.82, h) * smoothstep(0.22, 0.0, length(fract(cp) - 0.5)) * (0.5 + 0.5 * sin(t * 3.0 + h * 50.0)) * cm;
	}
	return vec3(sl, clamp(foam, 0.0, 1.0));
}
// ==================================================================================================================================


vec3 night_sky(vec3 r) {
	float up = clamp(r.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon, sky_zenith, sqrt(up));
	float v = max(dot(r, normalize(vortex_dir)), 0.0);
	float v4 = v * v * v * v;
	float v16 = v4 * v4;
	// the mirrored sky is the sky that is there (14 Dec, the visual audit 1: rain fell on royal-blue water under a grey deck): under
	// cloud the vortex's glow goes and the blue greys out, as sky_cloud_cover does to the sky itself (vortex.gdshader cloud_layer)
	col += vortex_tint * (v4 * 0.15 + v16 * v16 * vortex_path) * (1.0 - 0.85 * sky_cloud_cover);
	float sl = dot(col, vec3(0.2126, 0.7152, 0.0722));
	return mix(col, vec3(sl) * vec3(0.82, 0.92, 1.12), sky_cloud_cover * 0.8);
}

#ifdef WATER_SSR
// ==================================================================================================================================
// REFLECTIONS (29 Nov, Luke: "go ahead" on water reflections). The engine's screen-space reflections skip blended surfaces, and the
// water is blended, so it mirrored only the analytic sky: the Drowned Tower, a lit window, the trees stood over water that showed
// none of them. Here the reflected ray is marched in view space over the opaque scene (the depth and colour the transparent
// pass can read): where it passes behind a surface the colour there is the reflection; where it leaves the screen or meets
// nothing (the sky) the analytic night sky stays. Ripples bend the ray, so lights break into streaks. Only this variant
// (realm_water_ssr.gdshader: Medium and High; water_flow.gd swaps it in) reads the screen: Low draws the shader without it.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float ssr_strength = 1.0;      // the scene's reflection against the sky's
uniform float ssr_floor = 0.1;         // share kept looking straight down (water reflects some at any angle)
uniform float ssr_reach = 90.0;        // m: the farthest the ray goes

// (screen uv, confidence 0..1) of the opaque surface the view-space ray from `o` along `d` meets first, or confidence 0
vec3 ssr_trace(vec3 o, vec3 d, mat4 proj, mat4 inv_proj) {
	int steps = water_q >= 2 ? 20 : 12;
	float grow = pow(ssr_reach / 0.35, 1.0 / float(steps));
	float t = 0.35;
	float prev_t = 0.0;
	for (int i = 0; i < 24; i++) {
		if (i >= steps) {
			break;
		}
		vec3 q = o + d * t;
		if (q.z > -0.05) {
			break;                                         // behind the eye
		}
		vec4 c = proj * vec4(q, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
			break;
		}
		float sd = textureLod(depth_tex, uv, 0.0).r;
		if (sd <= 0.0) {                                   // the sky (reversed depth: cleared to 0): nothing to meet here
			prev_t = t;
			t *= grow;
			continue;
		}
		vec4 sp = inv_proj * vec4(uv * 2.0 - 1.0, sd, 1.0);
		float sz = sp.z / sp.w;
		float gap = sz - q.z;                              // > 0: the ray is behind the scene's surface here
		// a crossing, not a pass behind: the surface is no farther behind the ray than the ray went back (in depth) over this step.
		// (30 Nov, the visuals audit LL-45: the tolerance was 1.6 steps of ray LENGTH, ~10 m a step at 20-40 m on Medium, so a ray
		// that had slipped behind a post or a trunk took the surface far behind it as the hit.)
		float dz_step = abs(d.z) * (t - prev_t);
		// (never wider than the old tolerance, never under its 0.6 m floor: a ray running nearly across the view keeps its hits)
		if (gap > 0.0 && gap < max(0.6, min((t - prev_t) * 1.6, dz_step * 1.5 + 0.3))) {
			// refine between the last step in front and this one: 4 halvings on High, 2 on Medium (was none on Medium)
			{
				int halvings = water_q >= 2 ? 4 : 2;
				float a = prev_t;
				float b = t;
				for (int k = 0; k < 4; k++) {
					if (k >= halvings) {
						break;
					}
					float m = 0.5 * (a + b);
					vec3 qm = o + d * m;
					vec4 cm = proj * vec4(qm, 1.0);
					vec2 um = cm.xy / cm.w * 0.5 + 0.5;
					vec4 spm = inv_proj * vec4(um * 2.0 - 1.0, textureLod(depth_tex, um, 0.0).r, 1.0);
					if (spm.z / spm.w - qm.z > 0.0) {
						b = m;
						uv = um;
					} else {
						a = m;
					}
				}
			}
			vec2 e = min(uv, 1.0 - uv);
			float conf = smoothstep(0.0, 0.08, min(e.x, e.y)) * (1.0 - smoothstep(ssr_reach * 0.6, ssr_reach, t));
			return vec3(uv, conf);
		}
		prev_t = t;
		t *= grow;
	}
	return vec3(0.0);
}
#endif

// (30 Nov, MAP-9) a flood lifts the open water at most this far. The cover's own rise is up to 0.38 m, and the crossings built to
// stay dry stand less over the still water than that: the fen causeways 0.28 (realm_land.gd), the Sorrow's ford stones 0.35
// (waterworks.gd), the Drowned Tower's causeway stones about 0.37: in heavy rain all three went under. At 0.2 they keep 0.08,
// 0.15 and about 0.17 m: the flood still shows on every bank, and no way that was built dry is drawn under water.
const float FLOOD_RISE_MAX = 0.2;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cv_rise = indoors > 0.5 ? 0.0 : min(cover_water_rise(wpos), FLOOD_RISE_MAX);      // a flood lifts the water over its banks (surface_cover.gdshaderinc)
	VERTEX.y += cv_rise;
	wpos.y += cv_rise;
}

void fragment() {
	float t = TIME;
	vec2 p = wpos.xz;
	float calm = 0.0;
	if (calm_k > 0.0) {
		vec2 q = max(calm_rect.xy - p, p - calm_rect.xy - calm_rect.zw);
		calm = calm_k * (1.0 - smoothstep(0.0, CALM_EDGE, length(max(q, 0.0))));
	}
	vec2 gx = dFdx(p);                                        // (taken here, outside every branch: the patterns' reads stand inside them)
	vec2 gy = dFdy(p);
	vec2 gh = vec2(dFdx(wpos.y), dFdy(wpos.y));
	vec3 gn = cross(dFdx(VERTEX), dFdy(VERTEX));
	gn = (INV_VIEW_MATRIX * vec4(gn / max(length(gn), 1e-20), 0.0)).xyz;      // the sheet's own face: a weir's drop stands upright
	// ripples are sub-pixel past ~100 m and the far field (the river, the lake) is a lot of pixels: still water there
	float rk = 1.0 - smoothstep(60.0, 120.0, -VERTEX.z);
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (rk > 0.0) {
		vec2 s = rip(mat2(1.0), p, 0.071, vec2(t * 0.006, t * 0.004), gx, gy) * 0.9
			+ rip(TURN1, p, 0.23, vec2(-t * 0.017, t * 0.011), gx, gy) * 0.8;
		if (water_q >= 1) {
			s += rip(TURN2, p, 0.61, vec2(t * 0.035, -t * 0.028), gx, gy) * 0.6;
		}
		s *= mix(ripple, 0.08, calm) * RIPPLE_K * rk;
		n = normalize(vec3(-s.x, 1.0, -s.y));
	}
	// ---- WATER AAA (24 Nov): flow, wind, rain, plunge churn: more slope on the same normal ----
	vec2 fuv = (p - flow_rect.xy) / flow_rect.zw;
	vec4 fl = vec4(0.0);
	if (fuv.x > 0.0 && fuv.y > 0.0 && fuv.x < 1.0 && fuv.y < 1.0) {
		fl = texture(flow_tex, fuv);
	}
	float rv = fl.a;                                          // the river's weight
	float fspd = fl.b * 3.0;
	float fast = smoothstep(1.35, 2.3, fspd) * rv;
	float streak = 0.0;                                       // the flowing pattern's crests (river only): a moving sheen
	float river_lace = 0.0;
	float river_foam = 0.0;                                   // the foam's density on the current
	vec3 ch = vec3(0.0);
	if (rk > 0.0) {
		vec2 slope = vec2(0.0);
		n.xz *= 1.0 - rv * 0.75;                              // the old standing ripple gives way to the current
		if (rv > 0.02) {
			vec2 fdir = fl.rg * 2.0 - 1.0;
			fdir /= max(length(fdir), 0.001);
			float bank = 1.0 - smoothstep(0.08, 0.6, rv);
			float eddy = 0.0;
			if (water_q >= 2) {                               // back-eddies along the banks, and a slow meander of the stream
				eddy = bank * smoothstep(0.42, 0.62, vnoise(p * 0.11 + vec2(7.0, 3.0)));
				float ang = (vnoise(p * 0.07 + vec2(t * 0.02, 0.0)) - 0.5) * 0.9 * bank;
				vec2 rd = vec2(cos(ang) * fdir.x - sin(ang) * fdir.y, sin(ang) * fdir.x + cos(ang) * fdir.y);
				fdir = mix(rd, -fdir * 0.45, eddy);
			}
			vec3 fw = river_at(p, fdir, fspd, t, gx, gy);
			slope += fw.xy * rv * (0.26 + 0.3 * fast);
			river_lace = fw.z;
			streak = (fw.z - 0.67) * rv;
			// where the water is white: the narrows and the weir's drop, some of it along the banks and in the eddies
			river_foam = max(fast * 0.62, max(bank * 0.26, eddy * 0.38)) * smoothstep(0.0, 0.25, rv);
		}
		float ws = wind_strength * (1.0 - indoors);
		vec2 wd = wx_dir();
		slope += wind_rip(p, wd, 0.37, 0.12, gx, gy) * (0.05 + 0.4 * ws) * (1.0 - rv * 0.6);
		if (water_q >= 1) {
			if (water_q >= 2 && -VERTEX.z < 40.0) {
				slope += wind_rip(p, wd, 0.97, 0.16, gx, gy) * (0.02 + 0.24 * ws) * (1.0 - smoothstep(20.0, 40.0, -VERTEX.z));
			}
			float rain_k = smoothstep(0.04, 0.6, cover_fall.y) * 0.8 * (1.0 - indoors);      // (24 Dec: what falls now; the ground's `wetness` rang the lakes for five minutes after the rain had stopped)
			if (rain_k > 0.0) {
				slope += rain_ring(p, t, 2.2, rain_k, 0.0) * 0.55;
				if (water_q >= 2) {
					slope += rain_ring(p, t * 1.13, 3.7, rain_k, 1.0) * 0.4;
				}
			}
		}
		float chop = smoothstep(0.55, 0.95, ws);
		if (chop > 0.0) {
			slope += wind_rip(p, wd, 0.055, 0.3, gx, gy) * chop * 0.6;
		}
		if (churn.w > 0.0) {
			ch = plunge_churn(p, t);
			slope += ch.xy;
		}
		n = normalize(vec3(n.x - slope.x, n.y, n.z - slope.y));
	}
	// rings from whoever wades or lands in the water (up to 16 live, analytic: sharp at any range, nothing when none)
	vec3 wade = ripple_n > 0.5 && -VERTEX.z < 70.0 ? ripple_at(p) : vec3(0.0);      // (they are laid near the eye: far water need not ask)
	n = normalize(n + vec3(-wade.x, 0.0, -wade.y) * wade_gain);
	// a drop between two reaches (the weirs' lips) stands upright: water falling down it, not the flat sheet's pattern pulled into stripes
	float upright = (1.0 - smoothstep(0.35, 0.75, abs(gn.y))) * step(0.001, rk);
	if (upright > 0.0) {
		n = normalize(mix(n, gn * sign(dot(gn, CAMERA_POSITION_WORLD - wpos)) + n * 0.5, upright));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec4 vp = INV_PROJECTION_MATRIX * ndc;
	vp.xyz /= vp.w;
	float thick = max(VERTEX.z - vp.z, 0.0);     // view-ray length through the water (approx)
	vec3 bed = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz;
	float deep = clamp(wpos.y - bed.y, 0.0, thick);      // how deep the bed lies under the surface: a shore is as wide seen along it as seen from above
	float k = smoothstep(0.0, mix(fade_depth, 0.6, calm), thick);

	vec3 vw = normalize(CAMERA_POSITION_WORLD - wpos);
	float ndv = clamp(dot(n, vw), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	vec3 r = reflect(-vw, n);
	r.y = abs(r.y);                              // a ripple tipping the ray under still sees sky

	float far_k = smoothstep(70.0, 260.0, -VERTEX.z);
	ALBEDO = mix(mix(shallow_color, calm_shallow, calm), mix(deep_color, calm_deep, calm), k);
	ALBEDO = mix(ALBEDO, vec3(0.05, 0.07, 0.1), far_k * 0.6);
	vec3 wt = texture(tint_tex, (p - tint_rect.xy) / tint_rect.zw).rgb;
	wt = mix(wt, tint_force.rgb, tint_force.a);                       // a lone pool (the falls') names its own colour
	ALBEDO = ALBEDO * 0.5 + wt * 0.07 * mix(1.0, 0.6, k);           // deep jewel colour in the body of the water, still dark
	// (Luke, 29 Nov: "we want really vibrant water": a pass that took a third off the body and the shallows was undone)
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	float shore = smoothstep(0.0, shore_soft, thick);
	// (the mirrored sky dims with the moon's light: an eclipse takes it to 0.4, a full overcast to 0.64. LL-42)
	float sky_lit = mix(0.4, 1.0, sky_moon_glow * (1.0 - 0.6 * sky_cloud_cover));
	// (14 Dec, the visual audit 1: the water read as opaque blue plastic. Its colour is kept (Luke, 29 Nov: "really vibrant water"); what
	// went is what no water has: the mirror was dyed over half way to the pure hue whatever the sky (0.55 -> mirror_dye, less under
	// cloud), the body glowed by itself whatever the moon (now x sky_lit), and it was 82 % opaque from 25 cm of water on, so no bed
	// ever showed (see body_a below))
	float dye = mirror_dye * (1.0 - 0.6 * sky_cloud_cover);
	EMISSION = sky_lit * night_sky(r) * mix(vec3(1.0), wt / max(max(wt.r, wt.g), max(wt.b, 0.05)) * 1.1, dye) * mix(sky_strength, 0.3, calm) * mix(sky_floor, 1.0, fres) * mix(0.35, 1.0, shore)
		+ sky_lit * sky_horizon * far_sky * 0.3 * far_k
		+ vec3(0.05, 0.07, 0.1) * clamp(abs(wade.z) * 18.0, 0.0, 1.0) * shore;     // a ring's crest catches a little sky
	// the body closes with the water the eye looks through (clear over a shallow bed: the stones and the mud show near the shore,
	// the deeps are dark); the mirror at a grazing look is whole whatever the depth
	float body_a = mix(clear_a, 0.9, smoothstep(0.05, clear_depth, thick));
	ALPHA = mix(0.0, mix(body_a, 0.97, fres), shore);
#ifdef WATER_SSR
	// (looking steeply down, fresnel leaves the reflection a tenth of the pixel at most: the march is skipped there, the sky stays)
	if (water_q >= 1 && rk > 0.0 && ndv < 0.55) {
		vec3 rv_v = normalize((VIEW_MATRIX * vec4(r, 0.0)).xyz);
		vec3 hit = ssr_trace(VERTEX, rv_v, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		// nothing met: the analytic sky stays. (A try that took the real sky off the screen where the ray ran off to it went
		// patchy: ripples at a grazing look throw the ray's vanishing point on and off the screen pixel to pixel, and the two
		// skies blotched the water; the bench is zz/water_ssr_probe.gd.)
		if (hit.z > 0.0) {
			vec3 scene = max(vec3(0.0), min(vec3(30.0), textureLod(screen_tex, hit.xy, 0.0).rgb));      // (one broken or blinding pixel of the scene must not spread over the water)
			float w = hit.z * rk * shore;
			// the scene in the water: what the sky term stood for there, at the water's own fresnel, and in the water's own
			// colour as the sky is (Luke: "really vibrant water": untinted, the mirrored trees greyed the lake where they fell)
			vec3 tint = mix(vec3(1.0), wt / max(max(wt.r, wt.g), max(wt.b, 0.05)) * 1.1, dye);
			EMISSION = mix(EMISSION, scene * tint * ssr_strength * mix(ssr_floor, 1.0, fres), w);
		}
	}
#endif

	// ---- WATER AAA surface (24 Nov): wet foam, luminous shallows, caustics, plankton ----
	vec3 hue = wt / max(max(wt.r, wt.g), max(wt.b, 0.05));
	hue = mix(hue, vec3(0.0, 0.85, 0.78), rv * 0.4);           // the Sorrow runs clear teal whatever the region says
	vec3 sat = pow(hue, vec3(1.6)) * (1.0 - 0.6 * indoors);      // (what glows of itself below: a cellar's water has no moon in it)
	float shallow = (1.0 - smoothstep(0.35, 1.7, thick)) * smoothstep(0.02, 0.3, thick);
	// FOAM (24 Dec): each cause gives a density (the lapping edge, what stands in the water, the current, a plunge, a wader's crest) and one
	// lace is cut by the greatest: threads where there is little, a sheet with holes where there is much. (It was a smooth pale line of
	// even width round everything, and hard ruled streaks on the river.)
	float lap = 0.055 + 0.025 * sin(t * 0.85 + vnoise(p * 0.8) * 6.0);      // m of water at the swell's edge, breathing
	// a shore is where the water's depth falls away fast; an even film over a flat (a flood over a bank, a shallow plain) is not
	// one, though it is as thin (30 Nov tour, 096/162: such films drew solid white sheets with the cells' hard edges)
	float film = 1.0 - smoothstep(0.08, 0.3, fwidth(thick) / max(thick, 0.01));
	float lc = 0.0;
	if (rk > 0.0) {
		lc = lace(p, 0.27, vec2(t * 0.012, -t * 0.009), gx, gy);
		if (water_q >= 1) {
			lc = lc * 0.62 + 0.38 * lace(TURN1 * p, 0.83, vec2(-t * 0.02, t * 0.016), gx, gy);
		}
		lc = mix(lc, river_lace, smoothstep(0.1, 0.5, rv));
	}
	float liven = shore_foam * (0.45 + 0.55 * rv + 0.5 * wind_strength * (1.0 - indoors));
	float edge = (1.0 - smoothstep(lap * 0.4, lap * 2.6, deep)) * 0.95;
	float ro = (deep - lap * 3.2) / 0.03;
	float rim = exp(-ro * ro) * 0.5;             // the last lap's own line, a little farther out
	float dens = max(max(edge, rim) * liven, (1.0 - smoothstep(0.0, 0.09, deep)) * 0.72 * shore_foam / 0.7) * (1.0 - film * 0.85);
	dens = max(dens, max(river_foam, clamp(abs(wade.z) * 9.0, 0.0, 0.5)));
	float foam = max(lace_cover(clamp(dens, 0.0, 1.0), lc), ch.z * (0.45 + 0.55 * smoothstep(0.5, 0.85, lc)));
	if (upright > 0.0) {
		vec2 along = vec2(-gn.z, gn.x) * 1.6;
		vec2 fall = vec2(dot(p, along), wpos.y * 0.2 + t * 0.8);
		vec2 fx = vec2(dot(gx, along), gh.x * 0.2);
		vec2 fy = vec2(dot(gy, along), gh.y * 0.2);
		foam = mix(foam, 0.12 + 0.7 * smoothstep(0.55, 0.9, lace(fall, 0.4, vec2(0.0), fx, fy)), upright);
	}
	foam *= 1.0 - far_k * 0.6;
	vec3 fcol = mix(foam_col, hue * 0.8, 0.25);
	ALBEDO = mix(ALBEDO, fcol * 0.5, foam);
	EMISSION += sat * 0.02 * k * (1.0 - foam) * sky_lit;       // sapphire / teal body: the deeps are coloured, not black (the moon's light in them: x sky_lit)
	EMISSION += sat * shallow * 0.03 * (1.0 - foam) * sky_lit; // clear shallows falling off to the dark (24 Nov review: 0.085 glowed cartoon cyan at night)
	// the river carries its teal and shows its flow from a distance: a body glow on the current and a sheen along the moving
	// crests (29 Nov, the water review: past a few metres the Sorrow read as a dark strip, its flow and foam only up close)
	EMISSION += sat * rv * (0.028 + 0.05 * smoothstep(-0.05, 0.3, streak) * (0.5 + vnoise(p * 0.13))) * (1.0 - foam) * sky_lit;   // (0.016 + 0.035 first: no visible change)
	float lit_bed = 0.0;                                      // the light nets on the bed
	if (rk > 0.0 && deep < 1.9) {
		lit_bed = caustic(bed.xz + bed.y * vec2(0.9, 0.7), t, gx, gy) * caustic_gain * (1.0 - smoothstep(0.5, 1.9, deep)) * smoothstep(0.03, 0.25, deep) * rk;
		EMISSION += mix(caustic_col, sat, 0.4) * lit_bed * 0.045 * (1.0 - foam) * sky_lit;   // (review: 0.30 drew bright cyan nets over every pool)
	}
	if (bio_on > 0.5 && rk > 0.0) {
		float gate = max(smoothstep(0.3, 0.6, wt.g) * (1.0 - smoothstep(0.25, 0.5, wt.r)) * bio_gain, bio_floor);
		float bg = bio_glints(p, t) * clamp(gate, 0.0, 1.0);
		EMISSION += mix(vec3(0.1, 1.0, 0.8), vec3(0.3, 1.0, 0.4), vnoise(p * 0.3)) * bg * 0.55;
		ALPHA = max(ALPHA, bg * 0.9);
	}
	EMISSION += fcol * foam * 0.30 * (1.0 - 0.8 * indoors) * sky_moon_glow * (1.0 - 0.7 * sky_cloud_cover);   // moonlit foam, crisp, under the glow threshold;
	                                                           // only as moonlit as the moon is (an eclipse, a black overcast: LL-42)
	ALPHA = max(ALPHA, foam * 0.97);
	// leaves on the water: they ride the current, or creep with the still water (in clumps, near the eye only)
	float leaf = 0.0;
	float px = 0.5 * max(length(gx), length(gy));              // half a pixel on the water, m: a leaf seen along the water thins out, it does not break into steps
	if (water_q >= 1 && px < 0.03 && upright <= 0.0) {
		float some = smoothstep(0.42, 0.62, vnoise(p * 0.09 + 4.0)) * smoothstep(0.03, 0.12, deep) * (1.0 - smoothstep(0.012, 0.03, px));
		if (some > 0.0) {
			vec2 fdir = (fl.rg * 2.0 - 1.0) * rv;
			vec2 lf = vec2(0.0);
			for (int i = 0; i < 2; i++) {
				float ph = fract(t / 9.0 + 0.5 * float(i));
				vec2 l1 = leaf_at(p - (fdir * fspd * 1.2 * flow_speed + vec2(0.05, 0.03)) * 9.0 * (ph - 0.5) + float(i) * 23.7, t, px);
				l1.x *= smoothstep(0.0, 0.25, 1.0 - abs(1.0 - 2.0 * ph));
				lf = l1.x > lf.x ? l1 : lf;
			}
			leaf = lf.x * some;
			ALBEDO = mix(ALBEDO, mix(vec3(0.05, 0.022, 0.01), vec3(0.17, 0.085, 0.025), lf.y), leaf);
			EMISSION *= 1.0 - leaf;
			ROUGHNESS = mix(ROUGHNESS, 0.6, leaf);
			ALPHA = max(ALPHA, leaf);
		}
	}
#ifdef WATER_SSR
	// REFRACTION (24 Dec): the screen this variant already reads for its reflection is also what lies under the water: the bed is seen
	// bent by the ripples and lost with depth colour by colour (red first, the water's own hue last), with the light nets on it, where the
	// blend could only lay an even tint over a bed that stood still. `a` is the blend's own cover: the surface keeps the weight it had.
	if (water_q >= 1 && rk > 0.0) {
		float a = ALPHA;
		vec2 ruv = SCREEN_UV + (NORMAL.xy - (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xy) * vec2(1.0, -1.0) * (0.45 * min(thick, 1.6) / max(-VERTEX.z, 1.5));
		vec4 rp = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, textureLod(depth_tex, ruv, 0.0).r, 1.0);
		float through = VERTEX.z - rp.z / rp.w;
		if (through < 0.02) {                                  // what stands before the water is not under it
			ruv = SCREEN_UV;
			through = thick;
		}
		vec3 clear = exp(-min(through, 40.0) * (vec3(0.5) + 1.5 * (vec3(1.0) - clamp(hue, 0.0, 1.0))));
		vec3 under = max(vec3(0.0), min(vec3(30.0), textureLod(screen_tex, ruv, 0.0).rgb)) * (1.0 + lit_bed * 1.6 * sky_lit);
		vec3 pass = mix(vec3(1.0), clear * (1.0 - fres), shore) * (1.0 - foam * 0.97) * (1.0 - leaf);
		EMISSION = mix(EMISSION, EMISSION * a + under * pass, rk);
		ALBEDO *= mix(1.0, a, rk);
		SPECULAR *= mix(1.0, a, rk);
		ALPHA = mix(a, 1.0, rk);
	}
#endif
	// ---- the weather's cover on the water (core/weather/surface_cover.gdshaderinc): ice from the shore, snow on it, ash film, blood ----
	if (cover_any() && indoors < 0.5) {
		vec3 cv_a = ALBEDO;
		vec3 cv_e = EMISSION;
		float cv_al = ALPHA;
		float cv_r = ROUGHNESS;
		vec3 cv_n = n;
		cover_water(cover_at(wpos), wpos, thick, cv_a, cv_e, cv_al, cv_r, cv_n);
		ALBEDO = cv_a;
		EMISSION = cv_e;
		ALPHA = cv_al;
		ROUGHNESS = cv_r;
		NORMAL = normalize((VIEW_MATRIX * vec4(cv_n, 0.0)).xyz);
	}
}

// 24 Nov lighting pass: the moon's glint path and fire reflections. The engine's own GGX highlight at roughness 0.08 is a pinpoint
// a ripple hides, so lights get their own lobes here, worked on the RIPPLED normal: the moon (directional) draws a broad,
// broken, silvery path on the water toward it (a tight core in a wide skirt); a fire, window or lantern a softer, wider streak
// under it (the reflection of a flame in a pool). Fresnel-weighted, with a floor so a high moon still glints. Pure shader
// math on the pixels the pool already shades, per light that reaches it: no SSR, no extra texture, no light of its own.
uniform float glint_moon = 1.0;
uniform float glint_fire = 0.7;

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// (no ALBEDO here: the engine multiplies DIFFUSE_LIGHT by the albedo after light(): `diffuse_light *= albedo;` in
	// scene_forward_clustered.glsl, read on godot master; 4.7.2's not read. With it the body took light at albedo squared, a fire lit
	// the water at 1-5 % of what it should and the foam at half. The ground's light() has none: they agree now. 30 Nov, LL-41)
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * (1.0 / PI);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float vdh = clamp(dot(VIEW, h), 0.0, 1.0);
	float f = mix(0.14, 1.0, 0.02 + 0.98 * pow(1.0 - vdh, 5.0));
	float lobe;
	if (LIGHT_IS_DIRECTIONAL) {
		lobe = (pow(ndh, 700.0) * 1.1 + pow(ndh, 90.0) * 0.32) * glint_moon;
	} else {
		lobe = (pow(ndh, 260.0) * 0.8 + pow(ndh, 36.0) * 0.28) * glint_fire;
	}
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * lobe * f * ndl * SPECULAR_AMOUNT;
}
