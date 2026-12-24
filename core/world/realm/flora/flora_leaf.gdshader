shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "res://core/weather/wind.gdshaderinc"
#include "res://core/world/realm/flora/flora_lod.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"
#include "res://core/world/realm/flora/flora_hash.gdshaderinc"
#include "res://core/world/realm/flora/flora_push.gdshaderinc"
// Leaf cards of the Blender trees and bushes, and their far impostors (tools/blender/flora/flora_tree.py, flora_cards.py;
// docs/world_aaa/flora_blender.md). The atlas (art/textures/flora/flora_leaf_*) is rendered from modelled branchlets:
//   albedo_tex  colour, alpha = coverage (soft-edged: the scissor plus alpha antialiasing keep the modelled outline)
//   normal_tex  the branchlet's own normals in card space (cupped and folded leaves, veins)
//   trans_tex   r = translucency (thin leaf 1, twig 0), g = occlusion inside the branchlet, b = glow (lantern pods, ember edges)
// The mesh carries:
//   UV2      the twig's sway weight and phase (the same pair the bark under it has: wx_tree_authored, so leaves stay on)
//   CUSTOM0  r = the card's own flutter weight (0 at its pivot -> 1 at its free end), g = its flutter phase,
//            b = crown occlusion (0 deep in the crown -> 1 on its skin), a = 1 a leaf card, 0 the impostor
//   COLOR    the cluster's own hue and value (emerald / teal / copper / gold by the variant's palette, varied by patch over the crown)
//            x the MultiMesh instance colour
//   NORMAL   bent out of the crown (a clump shades round, not flat); kept on both faces
// The weather's cover (core/weather/surface_cover.gdshaderinc) is read once per vertex where the card ends up: snow loads the twigs
// (cover_bend by the twig's sway weight) and whitens what faces the sky, ash greys, char scorches and thins the crown (cover_foliage).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D trans_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.42;
uniform float mip_boost = 0.3;           // alpha grows with the mip level so far crowns do not thin out
uniform float normal_scale = 0.8;
uniform float roughness = 0.62;
uniform float spec = 0.15;                // 0.32 until 15 Dec: the moon's glint off every card was most of a lit crown's light, and broadleaf crowns
                                         // read as crumpled silver foil (the visual audit of 14 Dec, item 2); this is a quarter of that glint
uniform float backlight = 0.55;          // light through a leaf (trans r): a storm's key light behind a crown washed it pale at 0.9
uniform vec3 transmit_tint = vec3(1.0, 1.06, 0.78);
uniform float occl_k = 0.62;             // crown and branchlet occlusion depth
uniform float hue_var = 0.18;            // a broad painterly lean per plant (warm / cool), on top of the authored cluster colour
uniform float glow_k = 0.7;              // emission of the glow mask (in the albedo's own hue); 2.2 until 28 Nov: the fen's glowing blossoms burned to white blobs under the night exposure and bloom
uniform float rim_strength = 0.12;
// the rim is the leaf's own colour on the moon's side (30 Nov, the visuals audit VIS-2 (8); the same as realm_foliage.gdshader):
// it was a fixed blue (0.4, 0.68, 1.0) fresnel from every side. Neutral at that blue's luminance, gated by moon_dir_w.
uniform vec3 rim_color = vec3(0.64);
global uniform vec3 moon_dir_w;
global uniform float sky_moon_glow;
global uniform float sky_cloud_cover;
uniform float wind_sheen = 0.1;          // the gust's crest turns the leaves' paler sides up
uniform float near_fade = 1.1;           // cards inside this many metres of the camera dither out (more overhead)
uniform bool impostor = false;
uniform bool bush = false;               // undergrowth with canes (FloraAssets.BUSHES)
// the card's reach into the shadow maps (metres from the main camera to the tree's root): full to flora_shadow_end - shadow_fall,
// none at flora_shadow_end. The global is the moon's own reach plus a crown's throw (LightPolicy._moon), so a crown leaves the map
// only once the moon's shadow has faded to nothing there. It was a fixed 40 / 8: a crown shrank to its root between 32 and 40 m
// while the moon's shadow was still whole to 35 m (44 m reach, fading from 80 %), so a tree's shadow grew out of its trunk as the
// wanderer came near instead of fading in (Luke, 27 Nov: "trees only did shadows for a short distance and didn't fade, but jumped").
// (Measured to where the crown's shadow lies, not to the trunk: a big oak's crown is 25 m up and 25 m across, so it shades ground
// 25 m down-moon of a root that was itself past the cut, and its shadow came out of nothing over the wanderer.)
global uniform float flora_shadow_end;
uniform float shadow_fall = 4.0;
uniform vec2 crown = vec2(0.0);          // the crown's middle over the root and its radius, in the mesh's own metres (FloraAssets.ranged_lod); 0: from the root
// undergrowth thinning (bushes: flora_emit.gd) and a crown's own dithered distance fade (0 = off)
uniform float fade_end = 0.0;                  // (per material: FloraAssets.ranged; scaled by the eased global below)
global uniform float flora_range_k;

varying vec3 wpos;
varying float vhue;
varying float vsheen;
varying float vocc;
varying float v_lodd;
varying float vcamd;               // distance to the camera and the glow's pulse, per vertex (were per pixel)
varying float vpulse;
varying vec3 vmul;                 // hue lean and gust sheen as one colour multiplier, per vertex (was per pixel of every card)
varying vec4 cv_a;
varying vec4 cv_b;
varying vec4 cv_c;
varying vec4 cv_d;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool collapsed = false;
	if (fade_end > 0.0) {
		float keep = flora_keep(org.xz);
		float edge = fade_end * flora_range_k + 3.0 + keep * 3.0;
		float shrink = 1.0 - smoothstep(edge - 3.0, edge, distance(org, CAMERA_POSITION_WORLD));
		if (shrink <= 0.001) {
			collapsed = true;
			VERTEX = org;
		} else {
			VERTEX = org + (VERTEX - org) * shrink;
		}
	}
	if (IN_SHADOW_PASS && !impostor && !collapsed) {
		// 26 Nov (the 144 fps order): a card far from the camera stops casting into a shadow map (shrunk to its tree's root over the last
		// shadow_fall metres: nothing is rasterised; the trunks still cast). Past the moon's reach, where its shadow is gone (see above).
		vec3 land = org;
		float across = 0.0;
		if (crown.y > 0.0) {
			vec3 m = normalize(moon_dir_w);
			land.xz -= m.xz * (crown.x * length(MODEL_MATRIX[1].xyz) / max(m.y, 0.3));
			across = crown.y * length(MODEL_MATRIX[0].xyz);
		}
		float sk = 1.0 - smoothstep(flora_shadow_end - shadow_fall, flora_shadow_end, flora_lod_dist(land) - across);
		if (sk <= 0.001) {
			collapsed = true;
			VERTEX = org;
		} else {
			VERTEX = org + (VERTEX - org) * sk;
		}
	}
	wpos = VERTEX;
	v_lodd = flora_lod_dist(org);
	vcamd = 0.0;
	vpulse = 1.0;
	vhue = 0.0;
	vsheen = 0.0;
	vocc = 1.0;
	if (!collapsed) {
		vec2 o = org.xz;
		float ih = flora_lean(o);
		vhue = clamp((ih - 0.5) * 1.6 + sin(VERTEX.x * 0.031 + 1.3) * sin(VERTEX.z * 0.027 - 0.7) * 0.6, -1.0, 1.0);
		vec3 off;
		if (bush) {
			// a bush: its own wind (wx_bush), and it gives way to whoever goes through it
			float g = smoothstep(0.0, 0.4, UV2.x) * clamp((VERTEX.y - org.y) * 0.75, 0.0, 1.2);
			off = wx_bush(VERTEX, org, UV2) + flora_push(VERTEX, org, g, CAMERA_POSITION_WORLD) + flora_blast(VERTEX, g);
		} else {
			off = wx_tree_authored(VERTEX, org, impostor ? vec2(0.0) : UV2);
			if (!impostor) {
				off += flora_blast(VERTEX, UV2.x * UV2.x);
			}
		}
		if (!impostor) {
			off += wx_flutter(CUSTOM0.r, CUSTOM0.g, TIME);
			vocc = CUSTOM0.b;
			vsheen = wx_gust_at(VERTEX.xz) * UV2.x * clamp(wind_strength * 1.5 + wx_shear, 0.0, 1.5);
		}
		VERTEX += off;
		if (!impostor) {
			VERTEX += cover_bend(VERTEX, UV2.x, wx_dir());
		}
		wpos = VERTEX;
	}
	vmul = mix(vec3(1.0), vhue > 0.0 ? vec3(1.1, 1.04, 0.8) : vec3(0.86, 1.0, 1.12), abs(vhue) * hue_var * 2.0) * (1.0 + wind_sheen * vsheen)
		* mix(0.84, 1.14, flora_hash(org.xz + vec2(31.7, 58.3)));          // each plant a little darker or paler than its neighbour
	vcamd = distance(wpos, CAMERA_POSITION_WORLD);
	vpulse = 0.85 + 0.15 * sin(TIME * 1.3 + wpos.x * 2.1 + wpos.z * 1.7);
	cv_a = vec4(0.0);
	cv_b = vec4(0.0);
	cv_c = vec4(0.0);
	cv_d = vec4(0.0);
	if (!collapsed) {
		// (up to ten texture reads a vertex while any weather lies: not for a card that draws nothing, as flora_grass has it)
		Cover c = cover_at(wpos);
		cv_a = c.a;
		cv_b = c.b;
		cv_c = c.c;
		cv_d = c.d;
	}
}

void fragment() {
	// (30 Nov, the visuals audit LL-49: every derivative is taken here, before the first discard, and the textures are read with
	// them (textureGrad): an implicit-derivative fetch after a discard is undefined once a lane of the 2x2 quad is gone, and in the
	// LOD hand-over bands half the pixels are discarded by design. Same fetches as before, nothing read for a cut pixel.)
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float lod_k = 1.0;
	if (v_lodd > FLORA_LOD_SMOOTH) {
		lod_k = flora_lod_keep(v_lodd);       // far: the cards erode by their own soft alpha (both LODs drawn across the band)
		if (lod_k <= 0.0) {
			discard;
		}
	} else if (flora_lod_cut(v_lodd, FRAGCOORD.xy)) {
		discard;
	}
	vec4 t = textureGrad(albedo_tex, UV, uv_dx, uv_dy);
	vec2 sz = vec2(textureSize(albedo_tex, 0));
	vec2 dx = uv_dx * sz;
	vec2 dy = uv_dy * sz;
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	// a card seen edge-on thins away (no streaks)
	float edge = smoothstep(0.05, 0.3, abs(dot(fn, VIEW)));
	// the hanging moss (atlas cell 9, flora_cards.py "hangmoss": the dead willows' strands). Its strands are a few texels wide, so
	// each mip spreads them into a thin grey veil over the whole strand envelope, and mip_boost then filled that veil solid: from
	// ~25 m every curtain was a pale flat panel with a straight bottom edge (Luke, 28 Nov). It keeps a fifth of the boost, and its
	// free end (the cell's top) is cut ragged per strand column so a curtain ends in tails, not a hem.
	vec2 cl = UV * 4.0;
	bool moss = !impostor && floor(cl) == vec2(1.0, 2.0);
	float a0 = clamp(t.a * (1.0 + lod * mip_boost * (moss ? 0.2 : 1.0)), 0.0, 1.0) * (impostor ? 1.0 : edge) * mix(0.35, 1.0, lod_k);
	if (moss) {
		vec2 cf = fract(cl);
		float col = floor(cf.x * 40.0);
		float n = fract(sin(col * 12.9898 + floor(COLOR.r * 97.0)) * 43758.5453);
		a0 *= smoothstep(0.0, 0.12, cf.y - 0.06 - n * n * 0.38);
	}
	if (a0 < alpha_cut) {
		discard;                            // (the scissor's own test, taken first: the empty texels of a card skip every fetch and the cover below. The cover only ever thins a leaf, alpha_k <= 1, so in weather too)
	}
	vec3 tr = textureGrad(trans_tex, UV, uv_dx, uv_dy).rgb;
	vec3 c = t.rgb * tint * COLOR.rgb * vmul * (moss ? 0.62 : 1.0);   // (the moss was the palest thing in the fen at night)
	vec3 glow = t.rgb / max(max(t.r, max(t.g, t.b)), 0.02);
	vec3 emis = glow * tr.b * glow_k * vpulse;
	if (tr.b > 0.01) {
		// (15 Dec, the visual audit of 14 Dec, item 23: a card's glowing leaves were lit to its very edge, so over the fen every
		// card hung in the dark as a lit rectangle.) The glow comes in drifts a pace across, set in the world and not on the card,
		// so a card's outline is lost in them; and at 0.6 of the strength, a fleck in the crown, not a panel
		emis *= 0.6 * smoothstep(0.46, 0.7, cv_noise(wpos.xz * 1.5 + wpos.y * vec2(0.9, 1.3)));
	}
	float rough = roughness;
	float alpha_k = 1.0;
	float covered = 0.0;
	if (cover_any()) {
		Cover cv;
		cv.a = cv_a;
		cv.b = cv_b;
		cv.c = cv_c;
		cv.d = cv_d;
		cv.gy = -1000.0;
		// the sky-facing share: the bent crown normal (its top takes the snow, its underside stays dark); the impostor's a flat 0.6
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float up = impostor ? 0.6 : smoothstep(-0.35, 0.85, abs(wn.y) * sign(wn.y + 0.2));
		vec3 c0 = c;
		cover_foliage(cv, wpos, up, c, alpha_k, emis, rough);
		covered = clamp(length(c - c0) * 2.5, 0.0, 1.0);
	}
	ALPHA = a0 * alpha_k;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float cam_d = vcamd;
	float ign = flora_ign(FRAGCOORD.xy);
	if (!impostor) {
		float nf = wpos.y > CAMERA_POSITION_WORLD.y + 1.5 ? near_fade * 2.5 : near_fade;
		if (cam_d < nf && smoothstep(nf * 0.55, nf, cam_d) < ign) {
			discard;
		}
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                  // the bent crown normal lights both faces alike
	}
	float occ = mix(1.0 - occl_k, 1.0, vocc) * mix(0.55, 1.0, tr.g);
	ALBEDO = c;
	AO = occ;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL_MAP = textureGrad(normal_tex, UV, uv_dx, uv_dy).rgb;
	NORMAL_MAP_DEPTH = normal_scale * (1.0 - 0.7 * covered);
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// (snow and scorch on a leaf stop the light through it)
	BACKLIGHT = backlight * tr.r * occ * mix(c, vec3(lum) * vec3(1.05, 1.0, 0.8), 0.35) * transmit_tint * (1.0 - 0.85 * covered);
	vec3 md = (VIEW_MATRIX * vec4(normalize(moon_dir_w), 0.0)).xyz;
	float moon_side = smoothstep(-0.05, 0.55, dot(NORMAL, md)) * smoothstep(-0.05, 0.3, moon_dir_w.y) * sky_moon_glow * (1.0 - 0.7 * sky_cloud_cover)
		* edge;   // (and not on a card seen edge-on: the cyan "comet" streaks of the tour, TOUR-9, sat on those)
	EMISSION = emis + rim_color * rim_strength * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0) * c * 3.0 * moon_side;
}
