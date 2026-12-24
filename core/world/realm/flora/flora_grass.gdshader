shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "res://core/weather/wind.gdshaderinc"
// Ground cover of the Blender flora: grass blades (real geometry), tall grass, reeds, cattails, heather, ferns and seed heads
// (tools/blender/flora/flora_ground.py; docs/world_aaa/flora_blender.md), on the ground atlas (art/textures/flora/flora_ground_*:
// albedo with alpha, normal, trans r = translucency, b = glow). The mesh carries:
//   UV2      x = stiffness gradient (0 at the root, held -> 1 at the tip, free), y = the blade's own phase
//   CUSTOM0  r = clump occlusion (0 at the root of the clump -> 1 at the tips), g = tip tint share, b = glow on (ember tips, wisp
//            seed heads), a = glow hue (0 ember -> 1 wisp)
//   COLOR    the blade's own colour x the MultiMesh instance colour (the region palette in drifts)
//   NORMAL   bent up and out of the clump (a tuft shades round)
// The wind bends a blade by its stiffness squared (the root never moves), as the weather's travelling gust waves and shear crests;
// the feet part it (push_pos) and the trample field lays it over. Distance: each plant shrinks away over its own few metres from
// its OWN distance (not its chunk's), so the edge of the drawn grass is a soft ragged circle, never a chunk's square.
// The weather's cover (core/weather/surface_cover.gdshaderinc, read per vertex): snow lays the blades over outward from their tuft and
// whitens them (cover_bend's load, turned into a lean the length rule then sinks: flattened, not squashed), a gale's track combs them
// flat, ash greys them, char scorches them black and thins them.
#include "res://core/world/realm/flora/flora_push.gdshaderinc"      // (push_pos, the blast)
#include "res://core/weather/surface_cover.gdshaderinc"     // (brings the trample field)
#include "res://core/world/realm/flora/flora_hash.gdshaderinc"
uniform float trample_lean = 0.55;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D trans_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_cut = 0.4;
uniform float mip_boost = 0.3;
uniform float bend = 0.22;               // metres a tip leans in a clear night's wind (scaled by the weather's amplitude)
uniform float wave_length = 9.0;
uniform float flutter = 0.02;
uniform float push_radius = 1.4;
uniform float push_strength = 0.7;
uniform float backlight = 0.55;
uniform float occl_k = 0.6;
uniform float roughness = 0.75;
uniform float spec = 0.25;
uniform float wind_sheen = 0.3;
uniform vec3 glow_ember : source_color = vec3(1.0, 0.38, 0.08);
uniform vec3 glow_wisp : source_color = vec3(0.45, 1.0, 0.7);
uniform float glow_k = 1.6;
uniform float near_fade = 0.5;
// distance thinning, per plant: plants drop out by their own hash over fade_end .. fade_end + 6 m (the chunk itself is culled 23 m
// later); thin_from .. fade_end the cover thins to thin_keep, survivors widened. Set PER MATERIAL (FloraAssets.ranged: one copy of the
// material per kind and range, shared by every chunk), never per instance (instance uniforms on thousands of MultiMeshes overflowed
// Godot's instance-uniform buffer: the leak audit, 25 Nov); the detail level and the boss fights scale every range at once through the
// eased global flora_range_k (flora_emit.gd, flora_fight.gd).
uniform float fade_end = 0.0;
// the grass's LOD: > 0 this material is the near clump's and draws the plants nearer than lod_swap (+ 0..4 m by hash); < 0 the far
// clump's, drawing the rest. 0 = no swap. (Needs fade_end: the plant distance and hash come from that block.)
uniform float lod_swap = 0.0;
global uniform float flora_range_k;
uniform float thin_from = 16.0;
uniform float thin_keep = 0.6;

varying vec3 wpos;
varying vec3 vc0;                  // CUSTOM0 r (occlusion), b (glow on), a (glow hue): the unused g is not carried
varying vec3 vmul;                 // the plant's hue lean and the gust's sheen as one colour multiplier (per vertex: it was per pixel of every card)
// the weather's cover where the blade stands, read once per vertex and passed down (30 Nov, the visuals audit LL-48: the fragment read
// it again per pixel, texture fetches and all, on the densest overdraw in the game; flora_leaf and flora_bark already pass it so)
varying vec4 cv_a;
varying vec4 cv_b;
varying vec4 cv_c;
varying vec4 cv_d;
varying float v_wl;                // the water's face where this plant stands in it (world y; far below where it stands dry)

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool collapsed = false;
	if (fade_end > 0.0) {
		float fe = fade_end * flora_range_k;
		float keep = flora_keep(org.xz);
		float dp = distance(org, CAMERA_POSITION_WORLD);
		float edge = fe + 1.5 + keep * 4.5;
		float shrink = 1.0 - smoothstep(edge - 3.0, edge, dp);
		float grow = 1.0;
		if (thin_from > 0.0) {
			float kept = mix(1.0, thin_keep, smoothstep(min(thin_from, fe * 0.5), fe, dp));
			shrink = min(shrink, smoothstep(1.0 - kept, 1.0 - kept + 0.08, keep));
			grow = inversesqrt(kept);
		}
		if (lod_swap != 0.0) {
			// the near clump and the far clump of the same plants swap one plant at a time (each at its own distance in a 4 m band)
			// (24 Dec: over a pace and a half, the one growing up through the other as it sinks; it was in one frame, a flicker of
			// tufts 18 m ahead of a walker the whole night)
			float sw = abs(lod_swap) * flora_range_k + keep * 2.5;
			float gone = smoothstep(sw, sw + 1.5, dp);
			shrink = min(shrink, smoothstep(0.0, 0.6, lod_swap > 0.0 ? 1.0 - gone : gone));
		}
		if (shrink <= 0.001) {
			collapsed = true;
			VERTEX = org;
		} else {
			VERTEX = org + (VERTEX - org) * vec3(grow, sqrt(grow), grow) * shrink;
		}
	}
	wpos = VERTEX;
	float vsheen = 0.0;
	float vhue = 0.0;
	vc0 = CUSTOM0.rba;
	// (14 Dec, the visual audit 10: a reed's cards ran on down through the water to the bed, and the water drew its contact line
	// round every card's straight foot.) A reed or a cattail rooted under drawn water carries the water's depth over its root in
	// its instance colour's alpha (1 + metres: flora_tables.gd root_depth); nothing of it is drawn under that face (fragment), so
	// the blades come up out of the water one by one and the water finds no card to draw a line round.
	v_wl = COLOR.a > 1.001 ? org.y + (COLOR.a - 1.0) + min(cover_water_rise(org), 0.2) : -1.0e5;
	cv_a = vec4(0.0);
	cv_b = vec4(0.0);
	cv_c = vec4(0.0);
	cv_d = vec4(0.0);
	if (!collapsed) {
		// (the cover where the blade stands: one read per vertex, before the wind moves it; a collapsed plant no longer pays it)
		Cover cvr = cover_at(VERTEX);
		cv_a = cvr.a;
		cv_b = cvr.b;
		cv_c = cvr.c;
		cv_d = cvr.d;
		float ih = flora_lean(org.xz);
		vhue = clamp((ih - 0.5) * 1.4 + sin(VERTEX.x * 0.071 + 1.3) * sin(VERTEX.z * 0.053 - 0.7) * 0.6, -1.0, 1.0);
		float s = clamp(UV2.x, 0.0, 1.0);
		float w = s * s;                                        // a blade bends from the root: its tip moves most
		vec2 wd = wx_dir();
		float amp = wx_amp();
		float tg = wx_clock(TIME);
		float along = dot(VERTEX.xz, wd);
		float wave = sin((along - tg) * TAU / wave_length);
		float ph = UV2.y * TAU;
		float ts = wx_swing();
		float gust = sin(ts * 0.32 + ph + dot(VERTEX.xz, vec2(0.13, 0.11))) * 0.6 + sin(ts * 0.71 + ph * 1.7) * 0.4;
		// a front crosses the field and lays it over, the ripples run inside it; between fronts the blades stand and nod
		float front = wx_gust_at(VERTEX.xz);
		float swell = 0.5 + 0.5 * wave;
		float lean = mix(0.24 + 0.4 * swell, 0.62 + 0.62 * swell, front) * (0.6 + 0.4 * gust);
		// a tall stem gives by its length (a two-metre reed's head moved no further than a lawn's)
		float tall = clamp(0.5 + (VERTEX.y - org.y) * 1.05, 0.8, 2.6);
		vec3 off = vec3(wd.x, 0.0, wd.y) * lean * bend * tall * amp * w;
		vsheen = front * (0.3 + 0.7 * smoothstep(-0.2, 1.0, wave)) * s * clamp(amp * 0.6 - 0.2, 0.0, 1.5);
		if (wx_shear > 0.001) {
			float crest = smoothstep(0.3, 1.0, sin((along - tg - ts * 0.6) * 0.04 + 1.0));
			off += vec3(wd.x, 0.0, wd.y) * (crest * 0.9 + 0.2) * wx_shear * w;
			vsheen = clamp(vsheen + crest * wx_shear * s, 0.0, 1.8);
		}
		float fl = flutter * sqrt(amp) * (1.0 + wind_turbulence * 1.4);
		off += vec3(sin(TIME * 3.1 + ph), 0.0, cos(TIME * 2.7 + ph * 1.3)) * fl * s;
		vec2 to = VERTEX.xz - push_pos.xz;
		float d = length(to);
		if (d < push_radius && d > 0.0001 && abs(VERTEX.y - push_pos.y) < 2.0) {
			float f = pow(1.0 - d / push_radius, 2.0);
			off += vec3(to.x / d, 0.0, to.y / d) * f * push_strength * w;
		}
		off += flora_blast(VERTEX, w);
		vec3 tr = trample_at(VERTEX.xz, CAMERA_POSITION_WORLD);
		off += vec3(tr.x * trample_lean, 0.0, tr.y * trample_lean) * w;
		float hz = max(VERTEX.y - org.y, 0.05);
		// the cover's bend (a gale's track combs the blades flat along the wind; rain bows them) and the snow's load, which lays each
		// blade over away from its tuft's heart (a blade at the heart by its own phase) by more than its height: the length rule below
		// then lays it nearly flat (a straight blade turned down, not squashed)
		vec3 cb = cover_bend(VERTEX, s, wd);
		float load = smoothstep(0.1, 0.9, cvr.a.r);
		if (load > 0.001) {
			vec2 out_d = VERTEX.xz - org.xz;
			float ol = length(out_d);
			out_d = ol > 0.02 ? out_d / ol : vec2(cos(ph), sin(ph));
			off += vec3(out_d.x, 0.0, out_d.y) * load * hz * 1.3;
		}
		off += vec3(cb.x, cb.y * 0.3, cb.z);
		// keep the blade's length: a tip that leans out sinks (and a trodden one lies down)
		float lat = length(off.xz);
		off.y -= min(lat * lat / (2.0 * hz), hz * 0.8) + tr.z * 0.3 * w * hz;
		VERTEX += off;
		wpos = VERTEX;
	}
	vmul = mix(vec3(1.0), vhue > 0.0 ? vec3(1.1, 1.04, 0.82) : vec3(0.86, 1.0, 1.1), abs(vhue) * 0.22) * (1.0 + wind_sheen * vsheen)
		* mix(0.88, 1.12, flora_hash(org.xz + vec2(31.7, 58.3)));
}

void fragment() {
	// (30 Nov, the visuals audit LL-49: the derivatives are taken before the first discard and every later read uses them:
	// an implicit-derivative fetch after a discard is undefined once a lane of the 2x2 quad is gone)
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	vec4 t = textureGrad(albedo_tex, UV, uv_dx, uv_dy);
	vec2 sz = vec2(textureSize(albedo_tex, 0));
	vec2 dx = uv_dx * sz;
	vec2 dy = uv_dy * sz;
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	float a0 = clamp(t.a * (1.0 + lod * mip_boost), 0.0, 1.0);
	if (a0 < alpha_cut) {
		discard;                            // (the scissor's own test, taken here: a tuft card is 70 % empty texels, and they now skip everything below)
	}
	float hw = wpos.y - v_wl;                // metres over the water's face (v_wl: the vertex stage's note; huge on a dry plant)
	if (hw < 0.34) {
		// nothing under the water; and the foot of the clump thins to its stems, each ending at its own height (cut level, the
		// card's solid base was a straight hem lying on the water: the 14 Dec after-still)
		float stem = fract(sin(floor(UV.x * 380.0) * 12.9898) * 43758.5453);
		if (hw < 0.015 + stem * 0.07 || stem > mix(0.42, 1.0, smoothstep(0.02, 0.34, hw))) {
			discard;
		}
	}
	vec3 tr = textureGrad(trans_tex, UV, uv_dx, uv_dy).rgb;
	vec3 c = t.rgb * tint * COLOR.rgb * vmul * mix(0.55, 1.0, smoothstep(0.0, 0.25, wpos.y - v_wl));   // (wet and dark at the water line)
	// IN THE GROUND'S TONE (28 Nov; Luke: "should the flora and grass be so saturated if the ground isn't?"). The undergrowth is
	// lit as the ground is (its normals bent up), so what set it apart was its own colour: lime textures under region multipliers
	// up to 1.9 (the fen's flowers), an albedo past 1 in places. At Hearthward by night the ground plants came out three times
	// the path's brightness and brighter than a fire-lit wall: neon on mud. Less saturated by a sixth and at about two fifths of the light (at four fifths
	// and three fifths they still stood out against the ground in the night stills; the ground a little more saturated:
	// realm_ground.gdshaderinc), and no albedo past 0.45 (a region's colour still shows: the drifts keep their hue)
	float c_lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = min(mix(vec3(c_lum), c, 0.82) * 0.48, vec3(0.45));   // (0.42 until 28 Nov; the ground came up by a third the same day: Luke, "grass a little more")
	vec3 emis = vec3(0.0);
	if (vc0.y > 0.0) {
		emis = mix(glow_ember, glow_wisp, vc0.z) * (tr.b * vc0.y) * glow_k * (0.8 + 0.2 * sin(TIME * 1.1 + wpos.x * 3.0 + wpos.z * 2.0));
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
		vec3 c0 = c;
		// the tips face the sky most; a blade the snow laid flat faces it all along
		float up = clamp(mix(0.35, 1.0, UV2.x) + smoothstep(0.1, 0.9, cv.a.r) * 0.5, 0.0, 1.0);
		cover_foliage(cv, wpos, up, c, alpha_k, emis, rough);
		covered = clamp(length(c - c0) * 2.5, 0.0, 1.0);
	}
	ALPHA = a0 * alpha_k;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float cam_d = distance(wpos, CAMERA_POSITION_WORLD);
	if (cam_d < near_fade) {
		float ign = flora_ign(FRAGCOORD.xy);
		if (smoothstep(near_fade * 0.4, near_fade, cam_d) < ign) {
			discard;
		}
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float occ = mix(1.0 - occl_k, 1.0, vc0.x);
	ALBEDO = c;
	AO = occ;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL_MAP = textureGrad(normal_tex, UV, uv_dx, uv_dy).rgb;
	NORMAL_MAP_DEPTH = 0.6 * (1.0 - 0.7 * covered);
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	BACKLIGHT = backlight * tr.r * occ * mix(c, vec3(lum) * vec3(1.05, 1.0, 0.8), 0.3) * (1.0 - 0.85 * covered);
	EMISSION = emis;
}
