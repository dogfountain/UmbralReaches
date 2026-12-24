// Realm ground (core/world/realm/realm_land.gd), the body of realm_ground.gdshader (High), realm_ground_medium.gdshader and
// realm_ground_low.gdshader: each defines GROUND_TIER (0 Low, 1 Medium, 2 High; LightingQuality.TERRAIN_* rows) and includes this.
// docs/world_aaa/terrain_surfaces.md is the design.
//
// INPUTS
//   vertex COLOR  r meadow  g forest loam  b fen mud  a ash      UV  x heath  y crag      UV2  x ruin paving  y worn path
//   (the weights' sum carries `damp`: realm_land.gd scales them by 1 - 0.4 * damp; the White Pans' salt is analytic, salt_rect)
//   ground_map / ground_tint (core/world/realm/ground_map.gd, 4 m texels): shore and the water's level, chalk, bone; each
//   region's colour identity and the town squares (cobbles)
//   the `wetness` and `frost` globals (weather_life.gd); the rift's scorch map (rift/scorch.gd)
//
// THE LIBRARY (tools/terrain_library.py: CC0 photoscans from Poly Haven and ambientCG, graded to the night; two arrays)
//   alb: rgb albedo, a height      nrm: rg tilt (+u, +v), b roughness, a AO
//    0 turf        1 heath straw   2 moss litter   3 wet mud      4 ash        5 scree       6 flagstones   7 path earth
//    8 cliff strata 9 moss         10 bracken      11 stony soil  12 pebbles   13 cobbles    14 chalk soil  15 salt crust
//   16 bone grit   17 red clay     18 basalt       19 peat        20 moor turf 21 chalk rock
//
// HOW A PIXEL IS MADE
//   1 Each of the 8 biome weights is shared out over its own 2-4 layers (base soil, grass or moss, gravel or litter, peat or
//     clay), by patch noise (15 m and 6 m, warped: never confetti, never one texture over a plain), by damp (hollows go to
//     moss, peat and mud), by slope (mid slopes take stony soil or scree before the cliff) and by the ground map (chalk on
//     the downs, bone grit round the Ossuary, cobbles in the towns, pebbles and mud on the shore). The worn path is a layer
//     too (packed earth, cobbles in a town), so its edge is height-blended, not a band.
//   2 The K heaviest of the 22 layer weights are fetched (K 2 / 3 / 4 by tier) and HEIGHT-BLENDED: each layer's height map
//     plus its weight, the highest wins within blend_depth (stones stand out of the mud, moss fills the gaps between them).
//   3 Tiling break-up: each layer turned by its own angle, the sample point domain-warped by a slow 20 m noise (no straight
//     repeat lines up across a field), a second, larger far tiling crossfaded in by distance, and macro value / hue noise.
//   4 High only: parallax occlusion on the heaviest layer within pom_far metres (6 steps), so cobbles, flagstones, pebbles
//     and scree stand up out of the ground near the camera.
//   5 Steep ground (> ~35 deg) is triplanar rock: the crags' strata, the ash country's basalt, the downs' white chalk.
//   6 Colour: the region's identity tint, the biome's own, broad jewel-tone patches (rust clay, peat, ochre, teal lichen,
//     emerald moss, amethyst heather...), all as multipliers on dark values.
//   7 Weather: wetness darkens the porous layers, glosses them, and stands puddles in hollows; the shore is always wet; frost
//     rimes upward faces and the high grains first.

uniform sampler2DArray alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nrm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_map : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D ground_tint : filter_linear, repeat_disable, hint_default_black;
uniform vec4 map_rect = vec4(0.0);               // x0 z0 1/w 1/d (GroundMap.rect); z 0 = no map (headless, or before the build)
uniform vec2 map_wl = vec2(-16.0, 40.0);         // the water level's encoding in ground_map.g: lo, span
global uniform float frost;                      // a freezing night rimes the ground (weather_life.gd)
global uniform float wetness;                    // the rain wets the ground (core/world/night_life/weather_life.gd)
uniform float salt_scale = 0.2;
uniform vec4 salt_rect = vec4(240.0, 151.5, 387.0, 343.5);     // x0 z0 x1 z1 = RealmLayout.PANS (GroundMap.bind sets it from the layout)
uniform vec3 tint = vec3(0.9);                   // night grading of the authored colours: a neutral 0.9 since 30 Nov (the visuals audit LL-37 / VIS-2:
                                                 // it was a cool (0.86, 0.9, 1.0), the same luminance, one more push toward blue before the grade
                                                 // pulls the ground blue again; 0.8, 0.88 before that doubled the blue moon on every lit slope)
uniform float saturation = 1.65;                 // jewel tones under the night grade (Luke, 24 Nov: "extremely vibrant but still dark fantasy"); 1.45 -> 1.65 (28 Nov, Luke: the ground a little more saturated, the undergrowth a little less, so they match: flora_grass.gdshader)
uniform float brightness = 1.6;                  // (Luke, 7 Nov: the ground twice as dark; 0.6 -> 0.68 when the sky's grazing sheen went, 25 Nov, so the land's mean stays; 0.68 -> 1.6, 28 Nov, Luke: "make the textures brighter so they match the flora": bare ground was a third of the plants' brightness by night)
uniform float broad_normal = 0.22;               // metre-scale lumps so open ground never reads as a smooth dune
uniform float normal_strength = 1.2;             // (1.0 until 28 Nov: the open moor read as a flat blue-grey sheet close up)
uniform float slope_lo = 0.70;                   // world normal.y: all rock below
uniform float slope_hi = 0.83;                   // all ground above (cos 34 deg)
uniform float cliff_scale = 0.11;
uniform float proj_lean = 1.35;                  // a slope's textures are PROJECTED by the smoothed normal leant this much further over (a 2 m grid's
                                                 // normal lies flatter than a short steep face); 1 = the normal as it is. Never the triangle's own face
uniform vec3 rim_color = vec3(0.64);              // (30 Nov: a neutral at the old blue (0.45, 0.72, 1.0)'s luminance; mixed with the ground's own hue below)
uniform float rim_strength = 0.03;               // a glow at grazing angles that the moon and albedo do not touch (0.07 washed the far fields blue)
uniform float blend_depth = 0.2;                 // height-blend softness
uniform float water_y = -0.9;
#ifdef GROUND_DEBUG
// look-dev only (30 Nov, the visuals audit LL-39: they shipped in every tier, 22 compares a pixel): realm_ground_debug.gdshader
uniform int dbg_skip = -1;                       // zz/free_shots --var: drop a library layer (0..21)
uniform int dbg_view = 0;                        // look-dev: 1 paints the heaviest layer in a false colour (emission)
#endif
uniform float cavity = 0.5;                      // crevices (the layers' AO) darken the albedo itself
uniform float patch_hue = 0.16;                  // moss-green and slate drifts
uniform float patch_strength = 0.65;          // the jewel-tone ground patches (basis.md), as a share of their full hue
uniform float patch_chalk = 0.4;                 // ... on the chalk downs (30 Nov, the visuals audit VIS-7: the downs' cow-hide blotches)
uniform float patch_cell = 36.0;                 // metres: one patch colour per (warped) cell of this size (VIS-7)
uniform float region_tint = 0.8;                 // each region's colour identity (ground_tint)
uniform float far_lo = 20.0;                     // metres: layer detail starts handing over to the far tiling
uniform float far_hi = 32.0;                     // all far beyond this
uniform float far_scale = 0.31;                  // far tiles are ~3x larger
uniform float warp_m = 1.4;                      // metres the tiling is pushed about by a slow noise (no repeat lines up)
uniform float pom_depth = 0.05;                  // High: parallax depth (m) of the heaviest layer's height map
uniform float pom_far = 10.0;                    // High: no parallax past this (m)
uniform float lamp_gain = 2.24;                  // a fire lights the dark ground (see light()); 4.8 until 28 Nov, when the ground came up 2.35x: the lawns by the lamps went lime, the cobbles by the fire hot orange.
                                                 // 2.8 -> 2.24 on 30 Nov (the visuals audit LL-35): the warm lights are lifted x1.25 for every surface in
                                                 // LightPolicy (WARM_LIFT), so a fire's pool on the ground is as it was and the walls and folk by it take more
                                                 // (cold local lights, the bounce and the lantern, light the ground a fifth less than before)
uniform float lamp_untint = 0.75;
uniform float moon_cool = 0.5;                   // how far a warm ground cools under the moon's own light (see light(); 0 = as it was until 14 Dec)
// The far land's geomorph (30 Nov, the visuals audit LL-26; terrain_tiles.gd): x the distance at which a 2 m tile hands over to its
// 4 m twin (StreamingQuality.land_far_begin; 0 = off: --no-far-land, or before the tiles), y the band (m) a vertex eases over.
// Distances are to flora_cam (the main camera, flora_cam.gd), not CAMERA_POSITION_WORLD: a shadow pass's camera is the light's, and
// a vertex must sit in the same place in the shadow map as on screen.
global uniform vec2 land_morph;
global uniform vec3 flora_cam;
// FAR CLOUD SHADOWS (30 Nov, the visuals audit VIS-4). The cloud shadows are a shadow-only quad in the moon's map, so they ended
// with the map's reach (LightPolicy.MOON_FAR, 22-44 m): the land round the player dimmed and brightened as one, with a ring where it
// stopped. Past the reach the ground evaluates the same noise itself (core/world/cloud_shadow.gdshader: same hash, same octaves,
// same scale and edge), projected along the moon from the field's reference height (NightAir.CLOUD_REF_Y = 0), and takes it off
// the moon's light, crossfaded in over the last fifth of the reach as the map fades out. night_air.gd writes cover and drift;
// cover 0 (cloud shadows off by tier, Shadows Off, a clear sky) skips it. Three value noises a pixel past the reach, moon only.
uniform float cloud_far_cover = 0.0;
uniform vec2 cloud_far_drift = vec2(0.0);
uniform float cloud_far_scale = 0.0085;          // = cloud_shadow.gdshader `scale`
uniform float cloud_far_soft = 0.16;             // = its `soft`
global uniform vec3 moon_dir_w;                  // toward the moon (light_director.gd)
global uniform float flora_shadow_end;           // the moon's shadow reach + 8 m (LightPolicy._moon)
// FAR MOON SHADOWS (30 Nov, the visuals audit VIS-4; core/world/realm/far_shadow.gd): past the shadow map's reach the ground takes the
// moon off by a baked mask of the terrain and the tall crowns marched toward the moon (4 m a texel). r = how high over the ground the
// shadow reaches at a texel, g = the ground's height there; rect = x0 z0 1/w 1/d; on 0 = no mask (Shadows Off, the moon down,
// headless, before the first bake).
global uniform sampler2D far_shadow_tex;
global uniform vec4 far_shadow_rect;
global uniform float far_shadow_on;
// The Ashen Rift's scorch (core/world/realm/rift/scorch.gd sets these): a map over scorch_rect (x0 z0 x1 z1),
// r pale ash drift, g cooled lava flow (0 at its margin .. 1 on its spine), b heat left in it, a burn.
uniform sampler2D scorch_tex : filter_linear, repeat_disable, hint_default_black;
uniform vec4 scorch_rect = vec4(0.0);
uniform vec3 scorch_ash : source_color = vec3(0.4, 0.38, 0.355);
uniform vec3 scorch_crust : source_color = vec3(0.04, 0.038, 0.045);
uniform vec3 scorch_heat : source_color = vec3(1.0, 0.32, 0.07);
uniform float scorch_heat_energy = 1.7;

#if GROUND_TIER >= 2
#define GROUND_K 4
#elif GROUND_TIER == 1
#define GROUND_K 3
#else
#define GROUND_K 2
#endif
#define NL 22
// The weather's surface cover (snow, puddles and flood, ash, scorch, frost, dust, litter: core/weather/surface_cover.gdshaderinc,
// docs/world_aaa/weather_world.md). It lives on the weather-world branch until that merges: a wrapper turns it on with
// #define GROUND_COVER before including this file. With it, the cover owns wet ground, puddles and frost (the ground's own rain and
// rime below stand down, so nothing darkens twice) and deep snow lifts the ground (High, cover_q.x).
#ifdef GROUND_COVER
#include "res://core/weather/surface_cover.gdshaderinc"
#endif

vec2 rot_c(vec2 p) { return vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y); }

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 w_a;
varying vec4 w_b;
// the slow warps, per vertex (30 Nov, the visuals audit LL-38: 20-40 m wavelengths over a 2 m grid; they were eight value noises
// and four sines a pixel): xy the place warp wq, zw the ground map's warp
varying vec4 v_wq_mw;
// xy the tiling's slow warp (metres), zw the White Pans' warped point
varying vec4 v_tw_sq;
// x pA, y pC (the 15 m and 30 m biome patches, both read on wq)
varying vec2 v_pac;


// sin-free hash (Hoskins)
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
// gradient of vnoise (same hashes, analytic derivative of the smoothstep blend)
vec2 vnoise_grad(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash21(i), b = hash21(i + vec2(1, 0)), c = hash21(i + vec2(0, 1)), d = hash21(i + vec2(1, 1));
	float k = a - b - c + d;
	return du * vec2(b - a + k * u.y, c - a + k * u.x);
}
// -grad of the metre lumps (two octaves)
vec2 lumps_slope(vec2 p) {
	p += vec2(0.125);
	vec2 g1 = vnoise_grad(p * 0.45) * (0.45 * 0.65);
	vec2 g2 = vnoise_grad(rot_c(p) * 1.1) * (1.1 * 0.35);
	g2 = vec2(0.8 * g2.x + 0.6 * g2.y, -0.6 * g2.x + 0.8 * g2.y);     // back through rot_c
	return -(g1 + g2);
}
vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void vertex() {
	// the geomorph: a 2 m tile's vertex eases onto the 4 m surface (its target is in CUSTOM0..2, terrain_tiles.gd _morph_arrays) and is
	// exactly on it by `land_morph.x - R` (CUSTOM0.y: R, its distance to the farthest tile centre it belongs to, plus a margin), so the
	// tile's swap to its twin at land_morph.x is a cut with nothing to see. Meshes without the data read CUSTOM0 = 0 and are untouched.
	if (CUSTOM0.y > 0.0 && land_morph.x > 0.0) {
		float md = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, flora_cam);
		float mend = land_morph.x - CUSTOM0.y;
		float mk = smoothstep(mend - land_morph.y, mend, md);
		if (mk > 0.0) {
			VERTEX.y += CUSTOM0.x * mk;
			vec3 mn = vec3(CUSTOM0.z, sqrt(max(1.0 - dot(CUSTOM0.zw, CUSTOM0.zw), 0.0)), CUSTOM0.w);
			NORMAL = normalize(mix(NORMAL, mn, mk));
			COLOR = mix(COLOR, CUSTOM1, mk);
			UV = mix(UV, CUSTOM2.xy, mk);
			UV2 = mix(UV2, CUSTOM2.zw, mk);
		}
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	w_a = COLOR;
	w_b = vec4(UV, UV2);
#ifdef GROUND_COVER
	float cv_lift = cover_lift(wpos, wnrm);          // deep snow lifts the ground (High; surface_cover.gdshaderinc)
	VERTEX.y += cv_lift;
	wpos.y += cv_lift;
#endif
	vec2 p = wpos.xz;
	vec2 wq = p + (vec2(vnoise(p * 0.027), vnoise(p * 0.027 + vec2(17.3, 9.1))) - 0.5) * 34.0;
	vec2 mw = p + (vec2(vnoise(p * 0.11), vnoise(p * 0.11 + vec2(5.2, 1.3))) - 0.5) * 6.0;
	v_wq_mw = vec4(wq, mw);
	vec2 warp = (vec2(vnoise(p * 0.045 + vec2(3.1, 7.7)), vnoise(p * 0.045 + vec2(31.7, 2.3))) - 0.5) * warp_m * 2.0;
	vec2 sq = p;
	sq += vec2(sin(sq.y * 0.09 + 1.3) + 0.6 * sin(sq.y * 0.21 + sq.x * 0.05), sin(sq.x * 0.08 + 0.4) + 0.6 * sin(sq.x * 0.19 - sq.y * 0.06)) * 4.4;
	v_tw_sq = vec4(warp, sq);
	v_pac = vec2(smoothstep(0.32, 0.68, vnoise(rot(wq, 0.3) * 0.065)), vnoise(rot(wq, 2.6) * 0.03));
}

// a layer's tiles per metre (its real size is 1.8-2.4 m; a little larger reads calmer at the camera's height)
float layer_scale(int i) {
	const float SC[NL] = float[](0.42, 0.40, 0.40, 0.36, 0.40, 0.42, 0.50, 0.45, 0.12, 0.40, 0.42, 0.42, 0.55, 0.50, 0.36,
		0.20, 0.50, 0.40, 0.14, 0.40, 0.40, 0.14);
	return SC[i];
}
// each layer's albedo gain in the shader (the library is graded dark; the turf, moss and moor turf read too plain under the
// moon beside the soils, the scree too cold)
vec3 layer_gain(int i) {
	const vec3 G[NL] = vec3[](vec3(1.3, 1.32, 1.2), vec3(1.05), vec3(1.15), vec3(1.0), vec3(1.0), vec3(1.12, 1.06, 0.96), vec3(1.0),
		vec3(1.0), vec3(1.08, 1.02, 0.96), vec3(1.25, 1.3, 1.15), vec3(1.1), vec3(1.0), vec3(1.0), vec3(1.0), vec3(0.9), vec3(1.0),
		vec3(1.0), vec3(1.1), vec3(1.0), vec3(1.0), vec3(1.22, 1.18, 1.0), vec3(0.9));
	return G[i];
}
// each layer is turned by its own angle (i * 1.3 rad): cos, sin
vec2 layer_cs(int i) {
	float a = float(i) * 1.3;
	return vec2(cos(a), sin(a));
}

// A rock wall's texture without its repeat (24 Dec: a 9 m tile stood five times side by side along one cliff). The wall is shared out by a
// slow field into patches, each reading the tile from its own place, and where two meet the taller stone of the two wins; the strata bend a
// little as they run. One read more on the seams between patches only. Low reads the tile as it lies.
void rock_tex(vec2 uv, float layer, vec2 gx, vec2 gy, float fk, out vec4 c, inout vec4 n) {
#if GROUND_TIER >= 1
	uv.y += (vnoise(vec2(uv.x * 0.6, uv.y * 0.25) + 5.0) - 0.5) * 0.3;
	float k = vnoise(uv * vec2(0.62, 0.8) + 3.0) * 7.0;
	float i = floor(k);
	float f = smoothstep(0.32, 0.68, k - i);
	vec2 ua = uv + vec2(hash21(vec2(i, 3.7)), hash21(vec2(i, 9.2)));
	vec2 ub = uv + vec2(hash21(vec2(i + 1.0, 3.7)), hash21(vec2(i + 1.0, 9.2)));
	bool both = f > 0.01 && f < 0.99;
	vec2 u1 = f < 0.5 ? ua : ub;
	c = textureGrad(alb, vec3(u1, layer), gx, gy);
	vec4 t = fk < 0.999 ? textureGrad(nrm, vec3(u1, layer), gx, gy) : n;
	if (both) {
		vec2 u2 = f < 0.5 ? ub : ua;
		vec4 c2 = textureGrad(alb, vec3(u2, layer), gx, gy);
		float share = f < 0.5 ? f : 1.0 - f;                     // of the second (0..0.5)
		float m = smoothstep(-0.12, 0.12, (c2.a - c.a) * 0.6 - (0.5 - share) * 0.9);
		c = mix(c, c2, m);
		if (fk < 0.999) {
			t = mix(t, textureGrad(nrm, vec3(u2, layer), gx, gy), m);
		}
	}
	n = mix(t, n, fk);
#else
	c = textureGrad(alb, vec3(uv, layer), gx, gy);
	n = fk < 0.999 ? mix(textureGrad(nrm, vec3(uv, layer), gx, gy), n, fk) : n;
#endif
}

void fragment() {
	// each layer's mean nrm texel (flat tilt; b roughness, a AO): what the far field uses instead of a fetch (tools/terrain_library.py prints it)
	const vec4 NRM_MEAN[NL] = vec4[](vec4(0.5, 0.5, 0.938, 0.800), vec4(0.5, 0.5, 0.758, 0.799), vec4(0.5, 0.5, 0.932, 0.800), vec4(0.5, 0.5, 0.853, 0.800), vec4(0.5, 0.5, 0.519, 0.800), vec4(0.5, 0.5, 0.769, 0.800), vec4(0.5, 0.5, 0.833, 0.806), vec4(0.5, 0.5, 0.649, 0.800), vec4(0.5, 0.5, 0.862, 0.845), vec4(0.5, 0.5, 0.463, 0.887), vec4(0.5, 0.5, 0.740, 0.800), vec4(0.5, 0.5, 0.900, 0.800), vec4(0.5, 0.5, 0.808, 0.799), vec4(0.5, 0.5, 0.578, 0.797), vec4(0.5, 0.5, 0.544, 0.800), vec4(0.5, 0.5, 0.700, 0.800), vec4(0.5, 0.5, 0.966, 0.800), vec4(0.5, 0.5, 0.737, 0.800), vec4(0.5, 0.5, 0.742, 0.806), vec4(0.5, 0.5, 0.923, 0.800), vec4(0.5, 0.5, 0.940, 0.800), vec4(0.5, 0.5, 0.634, 0.801));
	vec2 p = wpos.xz;
	float cdist = length(wpos - CAMERA_POSITION_WORLD);
	float fk = smoothstep(far_lo, far_hi, cdist);
	float fz = smoothstep(90.0, 150.0, cdist);
	bool near_on = fk < 0.999;
	bool far_on = fk > 0.001;

	// ---- the place: ground map (warped so its 4 m texels never show)
	vec2 wq = v_wq_mw.xy;                         // (the warps are per vertex: LL-38)
	vec4 gm = vec4(0.0);
	vec4 gt = vec4(0.5, 0.5, 0.5, 0.0);
	if (map_rect.z > 0.0) {
		vec2 mw = v_wq_mw.zw;
		vec2 muv = (mw - map_rect.xy) * map_rect.zw;
		gm = texture(ground_map, muv);
		gt = texture(ground_tint, muv);
	}
	float water_lv = map_rect.z > 0.0 ? map_wl.x + gm.g * map_wl.y : water_y;
	float above = wpos.y - water_lv;
	// the shore: the band by the water and a metre or so above its level, always wet (no map: only the fen's wet line below)
	float shore = gm.r * (1.0 - smoothstep(0.1, 1.3, above));
	float chalk = gm.b;
	float bone = gm.a;
	float town = gt.a;

	// ---- the biome weights (salt analytic)
	vec2 sq = v_tw_sq.zw;
	vec2 sd = max(max(salt_rect.xy - sq, vec2(0.0)), sq - salt_rect.zw);
	float sdl = length(sd);
	float sn = sdl < 14.0 ? vnoise(sq * 0.3) : 0.5;
	float salt_t = clamp(1.0 - sdl / 11.0 + (sn - 0.5) * 0.5 * min(sdl / 4.0, 1.0), 0.0, 1.0);
	float w_salt = salt_t * salt_t * (3.0 - 2.0 * salt_t);
	w_salt *= smoothstep(0.7, 0.95, w_salt);        // (r38) no salt seams on Saltmarket's paving: the crust only in the pans
	float w_rest = w_a.r + w_b.x + w_a.g + w_a.b + w_a.a + w_b.y + w_b.z;
	float w_k = (1.0 - w_salt) / max(w_rest, 0.001);
	// slot order: meadow, heath, loam, mud, ash, crag, ruin, salt
	float w[8] = float[](w_a.r * w_k, w_b.x * w_k, w_a.g * w_k, w_a.b * w_k, w_a.a * w_k, w_b.y * w_k, w_b.z * w_k, w_salt);
	float damp = clamp((1.0 - w_rest) * 2.5, 0.0, 1.0);
	float steep = 1.0 - smoothstep(0.84, 0.95, wnrm.y);
	float path = clamp(w_b.w, 0.0, 1.0);
	// the worn path's edge is ragged: tufts lean in, bare earth runs out between them (24 Dec: the 2 m grid's weight drew it as one clean
	// curve, a ribbon laid on the grass). Only where the edge runs
	float path_rag = path > 0.01 && path < 0.99 && cdist < 150.0 ? ((vnoise(p * 1.15 + 4.0) - 0.5) * 0.95 + (vnoise(p * 3.9 + 9.0) - 0.5) * 0.5) * 4.0 * path * (1.0 - path)
		* (1.0 - smoothstep(90.0, 150.0, cdist)) : 0.0;
	path = clamp(path + path_rag, 0.0, 1.0);

	// ---- patches that share each biome out over its layers (15 m and 6 m, warped; a 30 m one picks clay or soil)
	float pA = v_pac.x;
	float pB = smoothstep(0.38, 0.72, vnoise(rot(wq, 1.7) * 0.16) * 0.7 + vnoise(p * 0.5) * 0.3);
	float pC = v_pac.y;

	// Every index in the share-out below is a constant (no loop or ternary picks a slot): a dynamically indexed local array spills
	// to stack memory on the GPU. (30 Nov, the visuals audit LL-40: not so further on: the K-heaviest selection loop, NRM_MEAN[L] /
	// NRM_MEAN[CL] and the patch palette index at run time; the claim holds for this block only.) The overlays (slopes, bone, shore, path) each take a share of all that is there, so the biome
	// weights are scaled once by what the overlays leave (keep) and each overlay by what the later ones leave.
	float o_st = steep * 0.55 * (1.0 - w[6]) * (1.0 - w[7]);                       // mid slopes (before the cliff at 34 deg)
	float o_bo = bone * 0.3 * pA * (1.0 - w[7]) * (1.0 - w[6]);                    // bone grit round the Ossuary and the barrows
	float o_sh = shore * 0.85 * (1.0 - w[6] * (1.0 - town));                        // the shore (not over a ruin's paving)
	float o_pa = smoothstep(0.12, 0.62, path + (pC - 0.5) * 0.25) * (1.0 - w[7]);    // the worn path
	float k_pa = 1.0 - o_pa;
	float k_sh = k_pa * (1.0 - o_sh);
	float k_bo = k_sh * (1.0 - o_bo);
	float keep = k_bo * (1.0 - o_st);
	float lw[NL];
	for (int i = 0; i < NL; i++) { lw[i] = 0.0; }
	vec4 W8a = vec4(w[0], w[1], w[2], w[3]) * keep;
	vec4 W8b = vec4(w[4], w[5], w[6], w[7]) * keep;
	float f1; float f2; float f3; float fs;
	// meadow: turf; chalk on the downs; moss in hollows; stony soil or red clay in patches
	f1 = chalk * (0.15 + 0.4 * pA); f2 = damp * 0.65 + pB * 0.12 + 0.12 * pA; f3 = pB * 0.42 * (1.0 - damp);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	float clay = smoothstep(0.5, 0.62, pC);
	lw[0] += W8a.x * (1.0 - fs); lw[14] += W8a.x * f1; lw[9] += W8a.x * f2; lw[17] += W8a.x * f3 * clay; lw[11] += W8a.x * f3 * (1.0 - clay);
	// heath: straw and moor turf in patches, peat in hollows, chalk on the downs or scree elsewhere
	float chk = smoothstep(0.2, 0.4, chalk);
	f1 = 0.55 * pA + chalk * 0.2; f2 = damp * 0.6; f3 = mix(pB * 0.18, chalk * (0.2 + 0.45 * pB), chk);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	lw[1] += W8a.y * (1.0 - fs); lw[20] += W8a.y * f1; lw[19] += W8a.y * f2; lw[14] += W8a.y * f3 * chk; lw[5] += W8a.y * f3 * (1.0 - chk);
	// old forest: moss litter, rust bracken in patches, moss in the damp, stony soil
	f1 = 0.6 * pA; f2 = damp * 0.55 + pB * 0.12; f3 = 0.25 * pB * (1.0 - pA);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	lw[2] += W8a.z * (1.0 - fs); lw[10] += W8a.z * f1; lw[9] += W8a.z * f2; lw[11] += W8a.z * f3;
	// fen: wet mud, peat, moss on the hummocks, moor turf where it dries
	f1 = 0.5 * pA; f2 = 0.35 * pB * (1.0 - damp); f3 = 0.4 * (1.0 - damp) * smoothstep(0.45, 0.7, pC);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	lw[3] += W8a.w * (1.0 - fs); lw[19] += W8a.w * f1; lw[9] += W8a.w * f2; lw[20] += W8a.w * f3;
	// ash country: ash, basalt breaking through, scree, burnt soil
	f1 = 0.4 * pA; f2 = 0.25 * pB; f3 = 0.2 * smoothstep(0.5, 0.7, pC);
	fs = f1 + f2 + f3;
	lw[4] += W8b.x * (1.0 - fs); lw[18] += W8b.x * f1; lw[5] += W8b.x * f2; lw[11] += W8b.x * f3;
	// crag: scree, moor turf in pockets, moss in the damp, bare bedrock slabs (chalk rock on the downs)
	f1 = 0.5 * pA; f2 = damp * 0.5 + 0.12 * pB; f3 = 0.4 * smoothstep(0.5, 0.72, pC);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	lw[5] += W8b.y * (1.0 - fs); lw[20] += W8b.y * f1; lw[9] += W8b.y * f2; lw[21] += W8b.y * f3 * chk; lw[8] += W8b.y * f3 * (1.0 - chk);
	// paving: a ruin's flagstones, a town's cobbles; bone grit and moss in the ruins
	f1 = town; f2 = bone * 0.3 * pB; f3 = (damp * 0.35 + 0.18 * pA) * (1.0 - town);
	fs = f1 + f2 + f3; if (fs > 0.85) { float k = 0.85 / fs; f1 *= k; f2 *= k; f3 *= k; fs = 0.85; }
	lw[6] += W8b.z * (1.0 - fs); lw[13] += W8b.z * f1; lw[16] += W8b.z * f2; lw[9] += W8b.z * f3;
	// the White Pans' crust
	lw[15] += W8b.w;
	// overlays: stony soil in the woods, chalk on the downs, scree elsewhere on the slopes; bone grit; pebbles and mud on the
	// shore; packed stony earth on the path (cobbles where a road runs through a town)
	float a_st = o_st * k_bo;
	lw[14] += a_st * chalk;
	lw[11] += a_st * w[2] * (1.0 - chalk);
	lw[5] += a_st * (1.0 - w[2]) * (1.0 - chalk);
	lw[16] += o_bo * k_sh;
	float pe = smoothstep(0.35, 0.65, pB * 0.6 + (1.0 - smoothstep(-0.2, 0.6, above)) * 0.5);
	lw[12] += o_sh * k_pa * pe;
	lw[3] += o_sh * k_pa * (1.0 - pe);
	lw[7] += o_pa * (1.0 - town);
	lw[13] += o_pa * town;
#ifdef GROUND_DEBUG
	for (int i = 0; i < NL; i++) {
		if (i == dbg_skip) { lw[i] = 0.0; }
	}
#endif

	// ---- the K heaviest layers (a bit mask of those taken: no write back into lw by a picked index)
	int sel[GROUND_K];
	float sw[GROUND_K];
	float swt = 0.0;
	int used = 0;
	for (int k = 0; k < GROUND_K; k++) {
		int bi = 0;
		float bw = -1.0;
		for (int i = 0; i < NL; i++) {
			if (lw[i] > bw && (used & (1 << i)) == 0) { bw = lw[i]; bi = i; }
		}
		used |= 1 << bi;
		sel[k] = bi;
		sw[k] = max(bw, 0.0);
		swt += sw[k];
	}
	for (int k = 0; k < GROUND_K; k++) { sw[k] /= max(swt, 0.0001); }

	// the tiling's slow warp (shared by every layer: metres)
	vec2 warp = v_tw_sq.xy;
	vec2 pq = p + warp;
	// the sample point's screen derivatives, taken once in uniform flow: every layer fetch below is a textureGrad with these
	// turned and scaled (a texture() inside the per-layer branches would take its derivatives in non-uniform flow)
	vec2 dpx = dFdx(pq);
	vec2 dpy = dFdy(pq);
	// (30 Nov, the visuals audit LL-33: the triplanar fetches' derivatives are taken here, in uniform flow, and they are
	// textureGrad with them. Plain texture() inside the branches took its derivatives in divergent flow: an undefined mip on the
	// rim of every cliff and where an axis weight crosses 0.01 (speckled seams).)
	vec3 dwx = dFdx(wpos);
	vec3 dwy = dFdy(wpos);
	// (15 Dec, the visual audit 7: leaf litter drawn out into streaks down every bank, strata smeared at a cliff's foot.) A 2 m
	// grid's smoothed normal lies flatter than a short steep face, so the face was textured top-down. The projection's normal is
	// the smoothed one leant further over (proj_lean; the triangle's own face was tried: every triangle showed as a patch), the
	// rock's three planes blend over a wide band, and on a slope the two heaviest ground layers are also read from the side(s)
	// they face, so the grain keeps its size. Near only: far off the mips hide the stretch.
	vec3 pn = normalize(vec3(wnrm.x * proj_lean, wnrm.y, wnrm.z * proj_lean));
	vec3 pn3 = abs(pn * pn * pn);
	float side_k = (pn3.x + pn3.z) / max(pn3.x + pn3.y + pn3.z, 1e-4) * (1.0 - fk);
	vec2 side_w = pn3.xz / max(pn3.x + pn3.z, 1e-5);

#if GROUND_TIER >= 2
	// ---- parallax occlusion (High): march the heaviest layer's height along the view ray, offset every layer by the hit
	float pom_k = (1.0 - smoothstep(pom_far * 0.55, pom_far, cdist)) * smoothstep(0.86, 0.95, wnrm.y);
	if (pom_k > 0.01) {
		int L0 = sel[0];
		vec2 cs0 = layer_cs(L0);
		float sc0 = L0 == 15 ? salt_scale : layer_scale(L0);
		vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
		vec2 dir = -V.xz / max(V.y, 0.3) * pom_depth * pom_k;           // metres the ray slides over the full depth
		vec2 uv0 = vec2(cs0.x * pq.x - cs0.y * pq.y, cs0.y * pq.x + cs0.x * pq.y) * sc0;
		vec2 ddir = vec2(cs0.x * dir.x - cs0.y * dir.y, cs0.y * dir.x + cs0.x * dir.y) * sc0;
		vec2 gx = vec2(cs0.x * dpx.x - cs0.y * dpx.y, cs0.y * dpx.x + cs0.x * dpx.y) * sc0;
		vec2 gy = vec2(cs0.x * dpy.x - cs0.y * dpy.y, cs0.y * dpy.x + cs0.x * dpy.y) * sc0;
		const int STEPS = 6;
		float dz = 1.0 / float(STEPS);
		float ray = 0.0;
		float hprev = 1.0 - textureGrad(alb, vec3(uv0, float(L0)), gx, gy).a;
		float rprev = 0.0;
		float t = 0.0;
		for (int i = 1; i <= STEPS; i++) {
			ray = float(i) * dz;
			float hd = 1.0 - textureGrad(alb, vec3(uv0 + ddir * ray, float(L0)), gx, gy).a;
			if (ray >= hd) {
				// between the last two steps: where the ray crossed the surface
				float a0 = hprev - rprev;
				float a1 = ray - hd;
				t = mix(rprev, ray, a0 / max(a0 + a1, 0.0001));
				break;
			}
			hprev = hd;
			rprev = ray;
			t = ray;
		}
		pq += dir * t;
	}
#endif

	// ---- fetch and height-blend
	vec4 a_k[GROUND_K];
	vec4 n_k[GROUND_K];
	float s_k[GROUND_K];
	float smax = -10.0;
	for (int k = 0; k < GROUND_K; k++) {
		int L = sel[k];
		s_k[k] = -10.0;
		if (sw[k] < 0.01 && k > 0) { a_k[k] = vec4(0.0); n_k[k] = vec4(0.5); continue; }
		vec2 cs = layer_cs(L);
		float lsc = L == 15 ? salt_scale : layer_scale(L);
		vec2 uv = vec2(cs.x * pq.x - cs.y * pq.y, cs.y * pq.x + cs.x * pq.y) * lsc;
		vec2 ux = vec2(cs.x * dpx.x - cs.y * dpx.y, cs.y * dpx.x + cs.x * dpx.y) * lsc;
		vec2 uy = vec2(cs.x * dpy.x - cs.y * dpy.y, cs.y * dpy.x + cs.x * dpy.y) * lsc;
		bool paving = L == 6 || L == 13;
		vec4 a;
		vec4 n;
		if (!far_on) {
			a = textureGrad(alb, vec3(uv, float(L)), ux, uy);
			n = textureGrad(nrm, vec3(uv, float(L)), ux, uy);
		} else {
			// far: the same layer at far_scale, turned (a paving keeps its own courses: a second grid would draw two sets of joints)
			float fs_ = paving ? 1.0 : far_scale;
			vec2 fuv = paving ? uv : vec2(0.62 * uv.x - 0.78 * uv.y, 0.78 * uv.x + 0.62 * uv.y) * far_scale;
			a = textureGrad(alb, vec3(fuv, float(L)), ux * fs_, uy * fs_);
			n = NRM_MEAN[L];
#if GROUND_TIER >= 1
			if (k == 0 && fz < 1.0) {
				// (past 150 m its weight is 0: the mean above is the same texel without the read)
				// the heaviest layer keeps its relief far off (its normal map at the far tiling): without it every slope past 32 m
				// was a smooth plastic plane under the moon. The far tiling's own turn is taken back here, the layer's below
				vec4 fn = textureGrad(nrm, vec3(fuv, float(L)), ux * fs_, uy * fs_);
				vec2 ft = fn.rg * 2.0 - 1.0;
				ft = paving ? ft : vec2(0.62 * ft.x + 0.78 * ft.y, -0.78 * ft.x + 0.62 * ft.y);
				// at 0.85 the far tiling's large stones and salt plates turned whole fields into quilted 5 m cells under a low moon;
				// a light relief that fades out with distance, the layer's mean roughness and AO kept
				n = vec4(ft * (0.35 * (1.0 - fz)) * 0.5 + 0.5, NRM_MEAN[L].b, NRM_MEAN[L].a);
			}
#endif
			if (near_on) {
				a = mix(textureGrad(alb, vec3(uv, float(L)), ux, uy), a, fk);
				n = mix(textureGrad(nrm, vec3(uv, float(L)), ux, uy), n, fk);
			}
		}
		if (L == 15) {
			// (15 Dec, the visual audit 11: one crack net at one size from end to end of the pans) drifts where the plates are twice
			// the size and turned: the same layer read again, mixed in by a field 20-odd metres across
			float big = smoothstep(0.4, 0.6, vnoise(v_tw_sq.zw * 0.047 + vec2(3.0, 17.0)));
			if (big > 0.01) {
				vec2 buv = vec2(0.34 * uv.x - 0.94 * uv.y, 0.94 * uv.x + 0.34 * uv.y) * 0.47;
				a = mix(a, textureGrad(alb, vec3(buv, 15.0), ux * 0.47, uy * 0.47), big);
				if (near_on) {
					vec4 n2 = textureGrad(nrm, vec3(buv, 15.0), ux * 0.47, uy * 0.47);
					vec2 t2 = n2.rg * 2.0 - 1.0;
					n2.rg = vec2(0.34 * t2.x + 0.94 * t2.y, -0.94 * t2.x + 0.34 * t2.y) * 0.5 + 0.5;
					n = mix(n, n2, big * (1.0 - fk));
				}
			}
		}
#if GROUND_TIER >= 1
		if (side_k > 0.04 && k < 2 && !paving && L != 15) {
			// the layer from the side(s) the slope faces (the visual audit 7, above)
			vec4 sa = vec4(0.0);
			float swn = 0.0;
			if (side_w.x > 0.04) {
				vec2 q = wpos.zy;
				sa += textureGrad(alb, vec3(vec2(cs.x * q.x - cs.y * q.y, cs.y * q.x + cs.x * q.y) * lsc, float(L)), dwx.zy * lsc, dwy.zy * lsc) * side_w.x;
				swn += side_w.x;
			}
			if (side_w.y > 0.04) {
				vec2 q = wpos.xy;
				sa += textureGrad(alb, vec3(vec2(cs.x * q.x - cs.y * q.y, cs.y * q.x + cs.x * q.y) * lsc, float(L)), dwx.xy * lsc, dwy.xy * lsc) * side_w.y;
				swn += side_w.y;
			}
			a = mix(a, sa / max(swn, 0.04), side_k);
		}
#endif
		// the tilt back from the layer's turn into world x, z
		vec2 t = n.rg * 2.0 - 1.0;
		n.rg = vec2(t.x * cs.x + t.y * cs.y, -t.x * cs.y + t.y * cs.x) * 0.5 + 0.5;
		a.rgb *= layer_gain(L);
		a_k[k] = a;
		n_k[k] = n;
		// a paving's joints sit low in its height map: a pale neighbour won them and traced every joint white, so they take the slab's height
		s_k[k] = (paving ? max(a.a, 0.55) : a.a) * 0.6 + sw[k] * 1.4;
		smax = max(smax, s_k[k]);
	}
	vec3 col = vec3(0.0);
	vec2 tilt = vec2(0.0);
	float rough = 0.0;
	float ao = 0.0;
	float hgt = 0.0;
	float tot = 0.0;
	for (int k = 0; k < GROUND_K; k++) {
		float b = max(s_k[k] - (smax - blend_depth), 0.0);
		col += a_k[k].rgb * b;
		tilt += (n_k[k].rg * 2.0 - 1.0) * b;
		rough += n_k[k].b * b;
		ao += n_k[k].a * b;
		hgt += a_k[k].a * b;
		tot += b;
	}
	if (tot > 0.0) {
		col /= tot; tilt /= tot; rough /= tot; ao /= tot; hgt /= tot;
	} else {
		col = vec3(0.04); rough = 0.9; ao = 1.0; hgt = 0.5;
	}
	// mortar: where a paving is one of the layers, its dark joints stay dark (a pale neighbour filled them as the paving thinned)
	for (int k = 0; k < GROUND_K; k++) {
		if ((sel[k] == 6 || sel[k] == 13) && s_k[k] > -9.0) {
			float joint = 1.0 - smoothstep(0.1, 0.25, a_k[k].a);
			float jk = joint * smoothstep(0.12, 0.55, sw[k]);
			col = mix(col, a_k[k].rgb * 0.7, jk);
			tilt = mix(tilt, n_k[k].rg * 2.0 - 1.0, jk);
			rough = mix(rough, n_k[k].b, jk);
			ao = mix(ao, n_k[k].a * 0.8, jk);
		}
	}
	// ---- the White Pans (15 Dec, the visual audit 11): not one white sheet. Dry drifts stay pale; where the brine stands under
	// the crust it is a damp grey with a little sheen; and the whole is a pale grey under the moon, not snow
	if (w[7] > 0.01) {
		vec2 sp = v_tw_sq.zw;
		float damp_f = smoothstep(0.42, 0.7, vnoise(sp * 0.023 + vec2(11.0, 2.0)) * 0.7 + vnoise(sp * 0.11) * 0.3);
		float pale = vnoise(sp * 0.013 + vec2(40.0, 9.0));
		col = mix(col, col * mix(0.6, 0.86, pale) * mix(vec3(1.0), vec3(0.64, 0.7, 0.78), damp_f), w[7]);
		rough = mix(rough, rough * mix(1.0, 0.62, damp_f), w[7]);
	}

	// ---- the rift's scorch: charred turf, roped black basalt where the lava ran over the lip, pale ash in the lee
	float scorch_glow = 0.0;
	vec2 sc_sz = max(scorch_rect.zw - scorch_rect.xy, vec2(0.001));
	vec2 sct = (p - scorch_rect.xy) / sc_sz;
	if (scorch_rect.z > scorch_rect.x && sct.x > 0.0 && sct.y > 0.0 && sct.x < 1.0 && sct.y < 1.0) {
		vec4 sc = texture(scorch_tex, sct);
		float lumb = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(lumb) * vec3(1.08, 0.9, 0.66), smoothstep(0.02, 0.4, sc.a) * 0.55);
		col = mix(col, vec3(lumb) * vec3(0.5, 0.44, 0.4), smoothstep(0.45, 0.85, sc.a) * 0.8);
		float gn = sc.g + (vnoise(p * 0.9) - 0.5) * 0.07;
		float fl = smoothstep(0.03, 0.1, gn);
		if (fl > 0.001) {
			float near_k = (1.0 - smoothstep(12.0, 30.0, cdist)) * smoothstep(0.45, 0.75, vnoise(rot(p, 0.4) * 0.22));
			float ph = gn * 90.0 + vnoise(p * 0.55) * 7.0 + vnoise(p * 1.7) * 1.5;
			float rope = sin(ph) * near_k;
			float gx = texture(scorch_tex, sct + vec2(0.4, 0.0) / sc_sz).g - sc.g;
			float gz = texture(scorch_tex, sct + vec2(0.0, 0.4) / sc_sz).g - sc.g;
			vec2 rope_t = -vec2(gx, gz) * cos(ph) * 90.0 * 0.025 * near_k;
			vec2 tum = -vnoise_grad(rot(p, 1.9) * 0.32) * 0.32 * 1.8 - vnoise_grad(rot(p, 0.8) * 0.9) * 0.9 * 0.35;
			float crk = abs(vnoise(rot(p, 0.7) * 2.1) * 0.75 + vnoise(rot(p, 2.2) * 5.3) * 0.25 - 0.5);
			float seam = 1.0 - smoothstep(0.0, 0.018 + fwidth(crk) * 1.2, crk);
			vec3 crust = scorch_crust * (0.85 + 0.3 * (rope * 0.5 + 0.5)) * (0.8 + 0.4 * vnoise(p * 3.1));
			crust *= 1.0 - seam * 0.6;
			col = mix(col, crust, fl);
			tilt = mix(tilt, rope_t + tum + tilt * 0.25, fl);
			rough = mix(rough, mix(0.74, 0.92, rope * 0.5 + 0.5), fl);
			ao = mix(ao, mix(0.8, 1.0, rope * 0.5 + 0.5), fl);
			float pulse = 0.7 + 0.3 * sin(TIME * 0.7 + p.x * 0.31 + p.y * 0.23);
			seam *= smoothstep(0.3, 0.7, vnoise(rot(p, 1.4) * 0.35) + sc.b * 0.35);
			scorch_glow = seam * fl * smoothstep(0.05, 0.6, sc.b) * pulse * smoothstep(0.86, 0.96, wnrm.y);
		}
		float ad = smoothstep(0.42, 0.82, sc.r + (vnoise(rot(p, 2.3) * 0.6) - 0.5) * 0.45 + (0.82 - ao) * 0.35);
		col = mix(col, scorch_ash * (0.8 + 0.35 * vnoise(p * 1.7)), ad);
		tilt *= 1.0 - ad * 0.7;
		rough = mix(rough, 0.97, ad);
		ao = mix(ao, 0.96, ad * 0.6);
	}

	// ---- colour: the biome's own, the region's identity, broad value / hue, jewel-tone patches
	float pathv = smoothstep(0.12, 0.62, path);
	// (25 Nov: the heath, ash and crag tints lost their blue: under a blue moon they turned every lit slope violet)
	// (30 Nov, the in-game tour TOUR-10: the heath still read maroon (hue 290-330 in 38 % of the lower half of r1/hw_over_a.png): its
	// tint (1.1, 0.95, 1.02) leant magenta, red and blue over green. Now a brown-olive (1.06, 1.0, 0.86) at the same luminance)
	const vec3 BIOME_TINT[8] = vec3[](vec3(0.92, 1.08, 0.86), vec3(1.06, 1.0, 0.86), vec3(1.12, 0.94, 0.8), vec3(0.88, 0.98, 1.0),
		vec3(1.02, 0.97, 0.98), vec3(1.08, 1.0, 0.92), vec3(1.0), vec3(1.0));
	vec3 btint = vec3(0.0);
	for (int i = 0; i < 8; i++) { btint += BIOME_TINT[i] * w[i]; }
	col *= mix(vec3(1.0), btint, 1.0 - pathv);
	col *= mix(vec3(1.0), gt.rgb * 2.0, region_tint);
	float macro = vnoise(rot(p, 0.6) * 0.021) * 0.7 + vnoise(rot(p, 2.2) * 0.09) * 0.3;
	float macro2 = vnoise(rot(p, 2.1) * 0.0063);
	col *= mix(0.68, 1.3, macro) * mix(0.84, 1.14, macro2);
	{
		const vec3 PATCH[8] = vec3[](vec3(1.6, 0.68, 0.46),    // rust-red clay, iron-stained earth
			vec3(0.7, 0.58, 0.62),                              // dark peat (its blue-violet read as moonlit plastic on slopes)
			vec3(1.55, 1.18, 0.4),                              // amber and ochre dry grass
			vec3(0.62, 1.28, 1.2),                              // teal lichen on stony ground
			vec3(0.5, 1.4, 0.72),                               // deep emerald moss
			vec3(1.25, 0.72, 1.2),                              // heather mats, wine-violet (the amethyst went blue under the moon)
			vec3(1.35, 0.8, 0.5),                               // burnt-umber bracken litter
			vec3(0.9, 1.0, 1.1));                               // cold slate-grey scar
		float med = vnoise(rot(wq, 2.4) * 0.07);
		// ONE COLOUR PER CELL (30 Nov, the visuals audit VIS-7). The palette was indexed by a continuous noise (0..7, neighbours
		// blended), so wherever the ~70 m noise ran as a gradient the ground walked the palette in order: the oil-slick band across
		// the downs (violet, emerald, teal, amber = PATCH 5, 4, 3, 2). Now each (warped: wq) cell of patch_cell metres draws its
		// colour by a hash, and colours crossfade only across the cell borders, so two neighbours are never palette neighbours by
		// construction. Four hashes in place of two value noises.
		vec2 pg = rot(wq, 0.5) / patch_cell - 0.5;
		vec2 pci = floor(pg);
		vec2 pcf = smoothstep(0.34, 0.66, fract(pg));
		vec3 pc00 = PATCH[int(hash21(pci + vec2(41.0, 289.0)) * 7.999)];
		vec3 pc10 = PATCH[int(hash21(pci + vec2(42.0, 289.0)) * 7.999)];
		vec3 pc01 = PATCH[int(hash21(pci + vec2(41.0, 290.0)) * 7.999)];
		vec3 pc11 = PATCH[int(hash21(pci + vec2(42.0, 290.0)) * 7.999)];
		vec3 pc = mix(mix(pc00, pc10, pcf.x), mix(pc01, pc11, pcf.x), pcf.y);
		pc = mix(pc, mix(PATCH[1], PATCH[4], med), clamp(damp * 0.8, 0.0, 0.8));
		float rocky = clamp(steep * 0.8 + smoothstep(6.0, 22.0, wpos.y) * 0.45, 0.0, 1.0);
		pc = mix(pc, mix(vec3(1.25, 1.2, 1.15), PATCH[0], med), rocky * 0.5);
		pc = mix(pc, PATCH[7], w[4] * 0.7);
		float gate = (0.5 + 0.5 * smoothstep(0.3, 0.7, vnoise(rot(wq, 1.2) * 0.05))) * (1.0 - pathv) * (1.0 - w[6] * 0.85) * (1.0 - w[7]) * (1.0 - shore * 0.7);
		col *= mix(vec3(1.0), pc, mix(patch_strength, patch_chalk, smoothstep(0.2, 0.5, chalk)) * gate);
		// small flower meadows: a hue over the patch, flecks of it near
		// (they grow on turf and heath only, on a twentieth of it: the rest of the ground skips their noises)
		float mead = (1.0 - steep) * gate * (1.0 - damp * 0.6) * (w[0] + w[1]);
		if (mead > 0.0) {
			mead *= smoothstep(0.74, 0.8, vnoise(rot(wq, 0.8) * 0.06));
		}
		if (mead > 0.0) {
			vec3 fcol = hash21(floor(wq * 0.02)) < 0.34 ? vec3(1.7, 1.7, 1.9) : (hash21(floor(wq * 0.02) + 3.0) < 0.5 ? vec3(1.9, 1.6, 0.3) : vec3(1.5, 0.7, 1.9));
			col *= mix(vec3(1.0), mix(vec3(1.0), fcol, 0.3), mead);
			if (near_on) {
				float fleck = step(0.86, vnoise(p * 6.5)) * mead * (1.0 - fk);
				col = mix(col, fcol * 0.07, fleck * 0.75);
			}
		}
	}
	// a mid-scale drift: moss-green and cold slate
	float drift = fz > 0.95 ? 0.0 : vnoise(rot(p, 1.1) * 0.045) - vnoise(rot(p, 2.7) * 0.11) * 0.5;
	col = mix(col, col * (drift > 0.12 ? vec3(0.78, 1.12, 0.86) : vec3(0.9, 0.97, 1.1)), smoothstep(0.08, 0.32, abs(drift)) * patch_hue * 2.5 * (1.0 - pathv * 0.6));

	// ---- ground normal: the layers' tilt and broad metre lumps
	if (near_on) {
		tilt += lumps_slope(p) * broad_normal * (1.0 - pathv * 0.7) * (1.0 - fk);
	}
	// swells of a few metres at every distance (the far field has no layer normals: banks and slopes read as smooth blobs without)
	tilt += lumps_slope(p * 0.2) * (0.2 * 1.8) * (1.0 - pathv * 0.6) * (1.0 - w[6] * 0.8);
	// and broad undulations of ~15 m: a 2 m grid's flat triangles never read as planes under a low moon
	tilt += lumps_slope(rot(p, 0.7) * 0.07) * (0.07 * 1.4) * (1.0 - w[6] * 0.8) * (1.0 - w[7] * 0.8);
	vec3 gn = normalize(wnrm + vec3(tilt.x, 0.0, tilt.y) * normal_strength);

	// ---- steep ground: triplanar rock (the crags' strata, basalt in the ash country, chalk on the downs)
	float flat_k = smoothstep(slope_lo, slope_hi, wnrm.y + (macro - 0.5) * 0.08);
	vec3 n_ws = gn;
	if (flat_k < 0.999) {
		float rn_ = vnoise(p * 0.08) - 0.5;
		int CL = chalk + rn_ * 0.3 > 0.45 ? 21 : (w[4] + rn_ * 0.3 > 0.5 ? 18 : 8);
		float csc = CL == 8 ? cliff_scale : 0.14;
		vec3 bw = abs(pn * pn * pn);               // (the projection's normal and a wide band: the audit's 7, above)
		// far off one axis only (cheaper, and the strata stay straight), blended in by fz over 90-150 m (LL-34: it was a hard switch
		// at 120 m, a ring that moved with the player)
		bw = mix(bw, step(bw.yzx, bw) * step(bw.zxy, bw), fz);
		bw /= (bw.x + bw.y + bw.z);
		vec3 rc = vec3(0.0);
		vec3 rn = vec3(0.0);
		float rr = 0.0;
		float ra = 0.0;
		float rh = 0.0;
		if (bw.x > 0.01) {
			vec2 gx = dwx.zy * csc;
			vec2 gy = dwy.zy * csc;
			vec4 c;
			vec4 n = NRM_MEAN[CL];
			rock_tex(wpos.zy * csc, float(CL), gx, gy, fk, c, n);
			vec2 t = n.rg * 2.0 - 1.0;
			rc += c.rgb * bw.x; rn += vec3(0.0, t.y, t.x) * bw.x; rr += n.b * bw.x; ra += n.a * bw.x; rh += c.a * bw.x;
		}
		if (bw.y > 0.01) {
			vec2 gx = dwx.xz * csc;
			vec2 gy = dwy.xz * csc;
			vec4 c = textureGrad(alb, vec3(wpos.xz * csc, float(CL)), gx, gy);
			vec4 n = near_on ? mix(textureGrad(nrm, vec3(wpos.xz * csc, float(CL)), gx, gy), NRM_MEAN[CL], fk) : NRM_MEAN[CL];
			vec2 t = n.rg * 2.0 - 1.0;
			rc += c.rgb * bw.y; rn += vec3(t.x, 0.0, t.y) * bw.y; rr += n.b * bw.y; ra += n.a * bw.y; rh += c.a * bw.y;
		}
		if (bw.z > 0.01) {
			vec2 gx = dwx.xy * csc;
			vec2 gy = dwy.xy * csc;
			vec4 c;
			vec4 n = NRM_MEAN[CL];
			rock_tex(wpos.xy * csc, float(CL), gx, gy, fk, c, n);
			vec2 t = n.rg * 2.0 - 1.0;
			rc += c.rgb * bw.z; rn += vec3(t.x, t.y, 0.0) * bw.z; rr += n.b * bw.z; ra += n.a * bw.z; rh += c.a * bw.z;
		}
		vec3 rock_n = normalize(wnrm + rn * normal_strength * 1.1);
		// water has run down it: dark streaks under the brows, a metre or so apart
		float along = pn3.x > pn3.z ? wpos.z : wpos.x;
		rc *= 1.0 - 0.34 * smoothstep(0.5, 0.82, vnoise(vec2(along * 0.9 + vnoise(vec2(along * 0.3, wpos.y * 0.4)) * 1.5, wpos.y * 0.11))) * (1.0 - fz * 0.5);
		// where rock and soil meet, the taller of the two stands out of the other, in the shade of the crease between them (it was a fade)
		float meet = 4.0 * flat_k * (1.0 - flat_k);
		flat_k = clamp(flat_k + (hgt - rh) * 0.9 * meet * (1.0 - fk), 0.0, 1.0);
		rc *= mix(vec3(1.0), gt.rgb * 2.0, region_tint);
		rc *= mix(0.82, 1.15, macro);
		if (fz > 0.001) {
			// the far walls (the Crowns at 400 m): pale ledges and dark crevice streaks keyed to height, faded in with fz (LL-34)
			float ledge = sin(wpos.y * 0.45 + vnoise(wpos.xz * 0.03) * 6.0);
			rc *= mix(1.0, mix(0.8, 1.18, smoothstep(-0.3, 0.7, ledge)), fz);
		}
		col = mix(rc, col, flat_k);
		n_ws = normalize(mix(rock_n, gn, flat_k));
		rough = mix(rr, rough, flat_k);
		ao = mix(ra, ao, flat_k);
		hgt = mix(0.5, hgt, flat_k);
		col *= 1.0 - 0.22 * meet * (1.0 - fk);
	}

	// ---- water, rain and frost
	// the shore and the ground just over the water line: wet, dark, glossy (always, rain or not)
	float wet = max(shore, w[3] * (1.0 - smoothstep(water_lv + 0.05, water_lv + 0.55, wpos.y)));
	col *= 1.0 - wet * 0.42;
	rough = mix(rough, 0.2, wet * 0.75);
	// damp ground (hollows, low ground): darker, slicker soil
	col *= 1.0 - damp * 0.22 * flat_k;
	rough = mix(rough, 0.36, damp * 0.4 * flat_k);
	rough *= mix(0.9, 1.06, macro2);
	// rain: the porous ground darkens (the low grains most), glosses, and puddles stand in hollows and ruts
#ifndef GROUND_COVER
	// (with GROUND_COVER, which every tier defines, the cover owns wet ground and puddles: below. 30 Nov, LL-39: compiled out, it was
	// an `if (false)`)
	if (wetness > 0.01) {
		float soak = wetness * (0.65 + 0.35 * (1.0 - hgt));
		col *= 1.0 - soak * 0.32;
		rough = mix(rough, 0.24, soak * 0.8 * flat_k);
		float pud = wetness * smoothstep(0.4, 0.62, damp * 0.6 + (1.0 - hgt) * 0.45 + (vnoise(p * 0.35) - 0.5) * 0.5 + pathv * 0.2 + shore * 0.3);
		pud *= flat_k * (1.0 - w[7]);
		col *= 1.0 - pud * 0.5;
		rough = mix(rough, 0.05, pud);
		n_ws = normalize(mix(n_ws, wnrm, pud));
	}
#endif
	// frost: rime on the upward faces and the high grains first, paler and harder
#ifndef GROUND_COVER
	// (with GROUND_COVER the cover owns frost and ice: below)
	if (frost > 0.01) {
		float rime = frost * smoothstep(0.45, 0.95, n_ws.y * 0.6 + hgt * 0.5) * (1.0 - wet) ;
		col = mix(col, vec3(0.34, 0.4, 0.5), rime * 0.55);
		rough = mix(rough, 0.42, rime * 0.6);
	}
#endif

	// crevices and pebble gaps (the layers' baked AO) darken the albedo: dark seams, lit tops
	col *= mix(1.0 - cavity, 1.0 + cavity * 0.25, ao);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	// vibrance, not a flat saturation: a muted colour takes the whole boost, one already strong only what keeps its weakest channel
	// at VIB_FLOOR of its luminance (29 Nov: at 1.65 flat, the lawns' yellow-green drove blue under zero and clipped to a neon lime,
	// (60, 113, 1) on screen at Reedholm, and the ochre drifts to a hot amber; the moss, peat, heather and slate stay as rich as they were)
	const float VIB_FLOOR = 0.1;                     // (0.2 first: the lawns went sage-grey; their colour is nearly all the boost)
	float cmin = min(col.r, min(col.g, col.b));
	float s_cap = lum * (1.0 - VIB_FLOOR) / max(lum - cmin, 1e-5);
	col = mix(vec3(lum), col, clamp(min(saturation, s_cap), 1.0, saturation));
	ALBEDO = col * tint * brightness;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	// dry soil reflects little of the sky: at the default 0.5 every field past 15 m caught the blue-violet sky at its grazing angle
	// and the whole land went one pale blue-grey; wet ground and puddles keep the full sheen
	float wet_all = max(wet, wetness * flat_k);
	SPECULAR = mix(0.18, 0.5, clamp(wet_all + (1.0 - rough) * 0.6, 0.0, 1.0));
	AO = mix(1.0, ao, 0.85);
	// (30 Nov, the visuals audit LL-36: the layers' AO was applied three times: in the albedo (cavity, above), as AO, and again on
	// direct light at 35 %. The albedo's cavity is the contact shade the moon and the fires see; AO is the ambient's only.)
	AO_LIGHT_AFFECT = 0.0;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	// the grazing rim takes the ground's own hue (a cold-blue rim over every field flattened it the same way)
	vec3 hue = col / max(max(col.r, max(col.g, col.b)), 0.0001);
	EMISSION = mix(rim_color, hue * vec3(0.8, 0.9, 1.0), 0.6) * rim_strength * fres * (0.4 + 0.6 * flat_k);
	EMISSION += scorch_heat * scorch_glow * scorch_heat_energy * (1.0 - pathv);
#ifdef GROUND_COVER
	// ---- the weather's cover, laid in the ground's own colours and then graded as the ground is ----
	if (cover_any()) {
		vec3 cv_g = tint * brightness;
		vec3 cv_a = ALBEDO / cv_g;
		vec3 cv_0 = cv_a;
		float cv_r = ROUGHNESS;
		float cv_m = 0.0;
		vec3 cv_e = EMISSION;
		vec3 cv_n = n_ws;
		// cue: hollows (damp), crevices (the layers' AO) and the low grains of the height blend take the water and the drifts first
		float cv_cue = max(damp, max((1.0 - ao) * 0.6, (1.0 - hgt) * 0.5 * flat_k));
		// porous: soil soaks dark, paving and rock less
		float cv_por = mix(1.0, 0.6, clamp(w[6] + (1.0 - flat_k), 0.0, 1.0));
		cover_surface(cover_at(wpos), wpos, wnrm, cv_cue, cv_por, flat_k, cv_a, cv_r, cv_m, cv_e, cv_n);
		AO = mix(AO, 1.0, clamp(length(cv_a - cv_0) * 2.5, 0.0, 1.0));     // what lies over the ground fills its crevices
		ALBEDO = cv_a * cv_g;
		ROUGHNESS = clamp(cv_r, 0.02, 1.0);
		EMISSION = cv_e;
		NORMAL = normalize((VIEW_MATRIX * vec4(cv_n, 0.0)).xyz);
		SPECULAR = mix(SPECULAR, 0.5, clamp((ROUGHNESS < 0.3 ? 1.0 : 0.0), 0.0, 1.0));
	}
#endif
#ifdef GROUND_DEBUG
	if (dbg_view == 1) {
		float hk = float(sel[0]);
		EMISSION = vec3(hash21(vec2(hk, 1.0)), hash21(vec2(hk, 7.0)), hash21(vec2(hk, 13.0))) * 0.25;
	}
#endif
	// frost: a glitter of ice crystals on the flat ground (a hashed cell lights up; each cell wakes and sleeps with the moving eye)
	if (frost > 0.01) {
		vec2 fc = floor(wpos.xz * 38.0);
		float fh = hash21(fc);
		float glint_k = step(0.982, fh) * (0.5 + 0.5 * sin(TIME * 1.7 + fh * 40.0 + dot(VIEW, vec3(5.0))));
		EMISSION += vec3(0.5, 0.66, 0.95) * glint_k * frost * 0.35 * flat_k * (1.0 - pathv);
	}
}

// The engine's Burley diffuse with a gain on positional lights, and a plain GGX highlight (the ground is rough:
// this is the wet fen and the wet flagstones catching a flame).
void light() {
	float NdotL = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float NdotV = clamp(dot(NORMAL, VIEW), 0.0001, 1.0);
	vec3 H = normalize(VIEW + LIGHT);
	float LdotH = clamp(dot(LIGHT, H), 0.0, 1.0);
	float fd90 = 0.5 + 2.0 * LdotH * LdotH * ROUGHNESS;
	float fl = 1.0 + (fd90 - 1.0) * pow(1.0 - NdotL, 5.0);
	float fv = 1.0 + (fd90 - 1.0) * pow(1.0 - NdotV, 5.0);
	vec3 lc = LIGHT_COLOR;
	float cshade = 1.0;                              // the far cloud and land shadows on the moon (diffuse and highlight alike)
	if (!LIGHT_IS_DIRECTIONAL) {
		lc *= lamp_gain * mix(vec3(1.0), vec3(1.0) / tint, lamp_untint);
	} else if (cloud_far_cover > 0.01 || far_shadow_on > 0.5) {
		// past the map's reach, the moon only (not the weather's sky light): the far cloud shadows (see cloud_far_cover) and the far
		// land and crown shadows (far_shadow_tex)
		vec3 mdw = normalize(moon_dir_w);
		float reach = max(flora_shadow_end - 8.0, 1.0);
		// (30 Nov: light() has no VERTEX: the world position comes from the `wpos` varying, the eye from INV_VIEW_MATRIX)
		float far_k = smoothstep(reach * 0.8, reach, length(wpos - INV_VIEW_MATRIX[3].xyz));
		if (far_k > 0.001 && mdw.y > 0.06 && dot(LIGHT, normalize((VIEW_MATRIX * vec4(mdw, 0.0)).xyz)) > 0.995) {
			vec3 wp = wpos;
			if (cloud_far_cover > 0.01 && mdw.y > 0.08) {
				vec2 cpp = (wp.xz - wp.y * mdw.xz / mdw.y - cloud_far_drift) * cloud_far_scale;
				float cn = vnoise(cpp) * 0.55 + vnoise(cpp * 2.3 + 3.7) * 0.3 + vnoise(cpp * 5.1 + 1.3) * 0.15;
				float ck = smoothstep(1.0 - cloud_far_cover - cloud_far_soft, 1.0 - cloud_far_cover + cloud_far_soft, cn);
				cshade = 1.0 - ck * far_k;
			}
			if (far_shadow_on > 0.5) {
				vec2 suv = (wp.xz - far_shadow_rect.xy) * far_shadow_rect.zw;
				if (all(greaterThan(suv, vec2(0.0))) && all(lessThan(suv, vec2(1.0)))) {
					vec2 sg = textureLod(far_shadow_tex, suv, 0.0).rg;
					// in shadow while the point is under the shadow's top: soft over +-1.5 m (the 4 m texels, the ground's slope
					// between them), 0.4 m of bias so open ground does not shade itself
					float lit = smoothstep(-1.5, 1.5, (wp.y - sg.y) - sg.x - 0.4);
					cshade *= mix(1.0, lit, far_k);
				}
			}
			lc *= cshade;
		}
	}
	if (LIGHT_IS_DIRECTIONAL && moon_cool > 0.0) {
		// WARMTH IS EARNED (docs/PILLARS.md 2; 14 Dec, the visual audit 5 and 16: leaf litter, ochre and dry turf stood terracotta and
		// mustard under a blue moon, as if a fire lit them). Under the moon.s own light (the directional one) a warm ground gives back part of its
		// warmth: its albedo, for this light only, goes moon_cool of the way to its own luminance in a cool neutral. The cool hues
		// (moss, peat, heather, slate) are not touched, a fire lights the ground's full colour as before, and a warm sky (a fire
		// sky, the dawn) leaves it too. The albedo is multiplied in after light(), so the light carries the change.
		vec3 al = max(ALBEDO, vec3(1e-4));
		float a_l = dot(al, vec3(0.2126, 0.7152, 0.0722));
		float warm = smoothstep(0.1, 0.55, (al.r - al.b) / (al.r + al.b));
		float l_warm = clamp((LIGHT_COLOR.r - LIGHT_COLOR.b) / max(LIGHT_COLOR.r + LIGHT_COLOR.b, 1e-4) * 4.0, 0.0, 1.0);
		lc *= mix(al, vec3(a_l) * vec3(0.92, 1.0, 1.12), moon_cool * warm * (1.0 - l_warm)) / al;
	}
	DIFFUSE_LIGHT += lc * ATTENUATION * NdotL * fl * fv / PI;
	float a = max(ROUGHNESS * ROUGHNESS, 0.04);
	float NdotH = clamp(dot(NORMAL, H), 0.0, 1.0);
	float dd = NdotH * NdotH * (a * a - 1.0) + 1.0;
	// dry soil keeps a fifth of the lobe: the ground's albedo is so dark that a full 0.04 highlight outshone its diffuse on every
	// moon-facing slope and read as blue plastic; wet ground (low roughness) keeps it all
	float dry_k = mix(0.2, 1.0, 1.0 - smoothstep(0.25, 0.5, ROUGHNESS));
	SPECULAR_LIGHT += LIGHT_COLOR * cshade * ATTENUATION * NdotL * (a * a / (PI * dd * dd)) * 0.04 * SPECULAR_AMOUNT * dry_k;
	// wet ground after rain catches the moon (and the fires) in a broad sheen that grows with `wetness`
	if (wetness > 0.02) {
		float aw = 0.14;
		float dw = NdotH * NdotH * (aw * aw - 1.0) + 1.0;
		float sheen = aw * aw / (PI * dw * dw) * 0.028 * wetness;
		SPECULAR_LIGHT += LIGHT_COLOR * cshade * ATTENUATION * NdotL * sheen * SPECULAR_AMOUNT * (LIGHT_IS_DIRECTIONAL ? 1.0 : 0.6);
	}
}
