shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://core/weather/surface_cover.gdshaderinc"
// Footprints (core/world/reactive/footprints.gd): a pool of flat quads lying on the ground, one per print. The shape and the ground
// it is pressed in come from INSTANCE_CUSTOM:
//   x  shape + 10 * ground      shape 0 left boot, 1 right boot, 2 hoof;   ground 0 earth, 1 mud, 2 ash, 3 salt, 4 rime, 6 snow, 7 ghost
//   y  laid at (seconds on the reactive clock)    z  life (s)    w  a seed
// Prints fade with age and with distance; wet ground (the `wetness` global) darkens them and gives mud a sheen; a rime-white
// night (`frost`) makes any print a crisp dark mark in the white.
// The weather's cover (core/weather/surface_cover.gdshaderinc) decides the rest wherever it lies, whatever the biome: in SNOW a deep
// blue-shadowed press with a bright packed rim, lifted with the snow and filling back in while snow falls; in WET ground a dark mud
// press with a glossy sheen; in a PUDDLE none (the splash and the ring are the step: reactive_world.gd); in ASH a soft break in the grey
// that shows the ground beneath, GLOWING where the scorch under it is still hot, and filled again while ash falls; in DUST and sand a pale
// scuff; and in a ghost mist the GHOST prints (footprints.gd lay_ghost) walk on their own in a pale light and fade.

global uniform float wetness;
global uniform float frost;

uniform float now = 0.0;

varying vec4 v_c;
varying float v_cam_d;
varying vec3 v_wp;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wp = w;
	v_cam_d = distance(w, CAMERA_POSITION_WORLD);
	// the ground under deep snow is lifted (High): the print lies on the snow, a little pressed in
	float lift = cover_lift(MODEL_MATRIX[3].xyz, vec3(0.0, 1.0, 0.0));
	// + clearance on lifted snow: the ground's lift is sampled at its vertices (and noised) and the print's only at its centre,
	// so a print 2.5 cm over the ground sank under the snow between them (the weather reel, 25 Nov: 96 prints laid, none seen)
	lift += 0.06 * smoothstep(0.0, 0.02, lift);
	VERTEX.y += lift / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

float ell(vec2 p, vec2 c, vec2 r) {
	vec2 q = (p - c) / r;
	return 1.0 - smoothstep(0.55, 1.0, dot(q, q));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;               // -1..1, +y is the walker's forward
	p.y = -p.y;
	float g = floor(v_c.x / 10.0 + 0.01);
	float shape = v_c.x - 10.0 * g;
	float age = now - v_c.y;
	float life = max(v_c.z, 0.01);
	float keep = 1.0 - smoothstep(life * 0.55, life, age);
	keep *= 1.0 - smoothstep(26.0, 38.0, v_cam_d);
	keep *= smoothstep(0.0, 0.08, age);     // pressed in over a moment, not flashed on
	float m = 0.0;
	if (shape > 1.5) {
		// a hoof: a rounded U open at the heel
		float outer = ell(p, vec2(0.0, 0.05), vec2(0.78, 0.92));
		float inner = ell(p, vec2(0.0, -0.3), vec2(0.42, 0.62));
		m = clamp(outer - inner * 0.92, 0.0, 1.0);
		m += 0.5 * ell(p, vec2(0.0, 0.55), vec2(0.22, 0.2));      // the toe's bite
	} else {
		float side = shape < 0.5 ? -1.0 : 1.0;
		vec2 q = vec2(p.x - side * 0.04 * (p.y + 1.0), p.y);
		// a boot sole: a broad ball and a narrower heel, a waist between
		float ball = ell(q, vec2(0.0, 0.42), vec2(0.62, 0.55));
		float heel = ell(q, vec2(0.0, -0.58), vec2(0.42, 0.36));
		float waist = ell(q, vec2(0.04 * side, -0.08), vec2(0.46, 0.62));     // (a sole, not two blobs: the waist joins ball and heel)
		m = max(max(ball, heel), waist);
		m *= 1.0 - 0.45 * smoothstep(0.1, 0.0, abs(q.y + 0.1)) * step(0.55, abs(q.x) + 0.2);   // an instep notch
	}
	float core = smoothstep(0.35, 0.8, m);
	float wet = clamp(wetness, 0.0, 1.0);
	vec3 col = vec3(0.03, 0.026, 0.024);
	float a = 0.3 + 0.45 * wet;
	float rough = 0.9;
	vec3 emis = vec3(0.0);
	float spec = 0.35 + 0.4 * wet;
	if (g > 3.5 && g < 4.5 || (frost > 0.35 && g < 2.5)) {
		col = vec3(0.02, 0.025, 0.04);        // rime: a dark crisp mark in the white
		a = 0.85;
		rough = 0.55;
		m = smoothstep(0.2, 0.55, m);
	} else if (g > 0.5 && g < 1.5) {
		col = mix(vec3(0.04, 0.03, 0.024), vec3(0.016, 0.014, 0.015), core);   // mud: a dark press and a raised rim
		a = 0.75 + 0.2 * wet;
		rough = mix(0.5, 0.12, wet);
	} else if (g > 1.5 && g < 2.5) {
		col = vec3(0.012, 0.012, 0.014);      // ash: the grey crust broken to the dark under it, soft-edged
		a = 0.62;
		m = smoothstep(0.0, 0.7, m);
	} else if (g > 2.5 && g < 3.5) {
		col = vec3(0.10, 0.11, 0.13);         // salt: a shade under the pale crust
		a = 0.5;
		m = smoothstep(0.0, 0.6, m);
	}
	// ---- what the weather has laid here (the cover) decides the print ----
	if (g > 6.5) {
		// a ghost's print: pale light, no press; comes and goes
		col = vec3(0.02, 0.03, 0.03);
		emis = vec3(0.45, 0.85, 0.8) * core * 0.6 * (0.7 + 0.3 * sin(TIME * 2.0 + v_c.w * 30.0));
		a = 0.55;
	} else if (cover_any()) {
		Cover c = cover_at(v_wp);
		float snow = c.a.r;
		float water = c.a.g;
		float ash = c.a.b;
		float dust = c.b.b;
		if (snow > 0.12 || g > 5.5) {
			// in snow: a deep press, shadow-blue in its bottom, a packed bright rim heaped round it; fills while snow falls
			float rim = smoothstep(0.1, 0.35, m) * (1.0 - smoothstep(0.35, 0.6, m));
			col = mix(vec3(0.3, 0.36, 0.48), vec3(0.17, 0.21, 0.31), core);
			col = mix(col, vec3(0.86, 0.9, 1.0), rim * 0.8);
			emis = vec3(0.0);
			a = 0.92 * (1.0 - clamp(age * cover_fall.x / 40.0, 0.0, 1.0));
			rough = 0.5;
			spec = 0.3;
			m = max(core, rim * 0.85);
		} else if (water > 0.6) {
			a = 0.0;                           // a puddle: the step is a splash and a ring, not a print
		} else if (ash > 0.3) {
			// ash: a break in the grey showing the dark ground, or the embers still alive under fresh scorch
			col = vec3(0.012, 0.011, 0.012);
			a = 0.75 * (1.0 - clamp(age * cover_fall.z / 30.0, 0.0, 1.0));
			m = smoothstep(0.0, 0.7, m);
			float heat = c.b.g;
			emis = vec3(1.0, 0.32, 0.06) * core * smoothstep(0.03, 0.4, heat) * (0.75 + 0.25 * sin(TIME * 3.0 + v_c.w * 20.0)) * 1.8;
		} else if (water > 0.28) {
			col = mix(vec3(0.03, 0.024, 0.02), vec3(0.012, 0.01, 0.01), core);   // wet ground: mud
			a = 0.85;
			rough = 0.15;
			spec = 0.6;
		} else if (dust > 0.3) {
			col = vec3(0.22, 0.17, 0.11);     // dust and sand: a paler scuff
			a = 0.6 * (1.0 - clamp(age * cover_fall.w / 30.0, 0.0, 1.0));
			m = smoothstep(0.0, 0.6, m);
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emis * keep;
	ALPHA = clamp(m * a * keep, 0.0, 1.0);
}
