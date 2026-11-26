// The grass's shared half: uniforms, varyings and the vertex stage of flora_grass.gdshader (alpha-cut cards: ferns, heather, tall
// grass, reeds, seed heads) and flora_blades.gdshader (the grass's solid blades: no ALPHA, no discard, 26 Nov, the 144 fps order).
// The blades' shader defines FLORA_SOLID before including this: its vertex stage then also lays the weather's thinning (a scorched or
// eaten blade is shorter, where the cards lost texels to the alpha) and the camera's near fade (the blades under the lens sink, where the
// cards dithered out) into the geometry, so the fragment stage has nothing to throw away.
// The mesh carries (tools/blender/flora/flora_ground.py; docs/world_aaa/flora_blender.md), on the ground atlas (art/textures/flora/
// flora_ground_*: albedo with alpha, normal, trans r = translucency, b = glow):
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
#ifndef UMBRAL_FLORA_GRASS_CORE
#define UMBRAL_FLORA_GRASS_CORE
#include "res://core/weather/wind.gdshaderinc"
global uniform vec3 push_pos;
#include "res://core/weather/surface_cover.gdshaderinc"     // (brings the trample field)
uniform float trample_lean = 0.55;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D trans_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float bend = 0.22;               // metres a tip leans in a clear night's wind (scaled by the weather's amplitude)
uniform float wave_length = 9.0;
uniform float flutter = 0.02;
uniform float push_radius = 1.4;
uniform float push_strength = 0.7;
uniform float backlight = 0.55;
uniform float occl_k = 0.6;
uniform float roughness = 0.75;
uniform float spec = 0.25;
uniform float wind_sheen = 0.2;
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

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	bool collapsed = false;
	if (fade_end > 0.0) {
		float fe = fade_end * flora_range_k;
		float keep = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5453);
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
			// the near clump and the far clump of the same plants swap one plant at a time (each at its own distance in a 4 m band):
			// exactly one of the two draws a plant, never both, never neither
			bool near_side = dp < abs(lod_swap) * flora_range_k + keep * 4.0;
			if (near_side != (lod_swap > 0.0)) {
				shrink = 0.0;
			}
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
	// (the cover where the blade stands: one read per vertex, before the wind moves it)
	Cover cvr = cover_at(VERTEX);
	if (!collapsed) {
		float ih = fract(sin(dot(org.xz, vec2(41.37, 289.11))) * 15731.743);
		vhue = clamp((ih - 0.5) * 1.4 + sin(VERTEX.x * 0.071 + 1.3) * sin(VERTEX.z * 0.053 - 0.7) * 0.6, -1.0, 1.0);
		float s = clamp(UV2.x, 0.0, 1.0);
		float w = s * s;                                        // a blade bends from the root: its tip moves most
		vec2 wd = wx_dir();
		float amp = wx_amp();
		float tg = wx_clock(TIME);
		float along = dot(VERTEX.xz, wd);
		float wave = sin((along - tg) * TAU / wave_length);
		float ph = UV2.y * TAU;
		float gust = sin(tg * 0.32 + ph + dot(VERTEX.xz, vec2(0.13, 0.11))) * 0.6 + sin(tg * 0.71 + ph * 1.7) * 0.4;
		float lean = (0.35 + 0.65 * (0.5 + 0.5 * wave)) * (0.6 + 0.4 * gust);
		vec3 off = vec3(wd.x, 0.0, wd.y) * lean * bend * amp * w;
		vsheen = smoothstep(0.3, 1.0, wave) * s * clamp(amp * 0.6 - 0.3, 0.0, 1.5);
		if (wx_shear > 0.001) {
			float crest = smoothstep(0.3, 1.0, sin((along - tg * 1.6) * 0.04 + 1.0));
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
#ifdef FLORA_SOLID
		// what the cards' alpha did, in the geometry: the scorch and the eaten (cover_foliage's alpha_k) shorten the blade; the lens's
		// near fade (the cards' dither) sinks the blades that pass within near_fade of it
		float keepk = 1.0;
		if (cover_any()) {
			float n1 = cv_noise(VERTEX.xz * 2.1 + VERTEX.y * 1.7);
			float sk = smoothstep(0.1, 0.8, cvr.c.a + (n1 - 0.5) * 0.4);
			float blk = smoothstep(0.35, 0.8, cvr.b.r + (n1 - 0.5) * 0.3);
			keepk = (1.0 - sk * 0.8) * (1.0 - blk * 0.6);
		}
		keepk = min(keepk, smoothstep(near_fade * 0.4, near_fade, distance(VERTEX, CAMERA_POSITION_WORLD)));
		VERTEX.y = org.y + (VERTEX.y - org.y) * keepk;
#endif
		wpos = VERTEX;
	}
	vmul = mix(vec3(1.0), vhue > 0.0 ? vec3(1.1, 1.04, 0.82) : vec3(0.86, 1.0, 1.1), abs(vhue) * 0.22) * (1.0 + wind_sheen * vsheen);
}
#endif
