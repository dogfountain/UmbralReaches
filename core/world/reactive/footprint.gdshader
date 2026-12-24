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
// DEPTH (Luke, 25 Nov: prints read as dark dashes at 5-8 m): the quad writes a NORMAL tilted by the press's own profile (a bowl with a
// heaped lip), so the moon, a lantern and the sky light its walls and its rim; the press darkens toward its walls and the heaped ring
// (snow, mud, ash) is drawn in the quad's margin, outside the sole. The sole is a boot with a narrow arch, so it reads as a boot.

global uniform float wetness;
global uniform float frost;

uniform float now = 0.0;

varying vec4 v_c;
varying float v_cam_d;
varying vec3 v_wp;
varying vec3 v_ax;
varying vec3 v_az;
varying vec3 v_up;

// the sole is drawn at 1 / PSCALE of the quad: the rest is the ring heaped round the press
const float PSCALE = 1.3;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wp = w;
	v_cam_d = distance(w, CAMERA_POSITION_WORLD);
	v_ax = normalize(MODEL_MATRIX[0].xyz);
	v_az = normalize(MODEL_MATRIX[2].xyz);
	v_up = normalize(MODEL_MATRIX[1].xyz);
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

// the sole's mask 0..1 at p (-1..1 over the quad, +y the walker's forward): a boot (a broad ball with a toe, a round heel, a narrow
// arch between so it reads as a boot at six metres) or a hoof (a U open at the heel)
float sole(vec2 p, float shape) {
	p *= PSCALE;
	float m = 0.0;
	if (shape > 1.5) {
		float outer = ell(p, vec2(0.0, 0.05), vec2(0.78, 0.92));
		float inner = ell(p, vec2(0.0, -0.3), vec2(0.42, 0.62));
		m = clamp(outer - inner * 0.92, 0.0, 1.0);
		m += 0.5 * ell(p, vec2(0.0, 0.55), vec2(0.22, 0.2));      // the toe's bite
	} else {
		float side = shape < 0.5 ? -1.0 : 1.0;
		vec2 q = vec2(p.x - side * 0.05 * (p.y + 1.0), p.y);
		float ball = ell(q, vec2(0.0, 0.42), vec2(0.6, 0.55));
		float toe = ell(q, vec2(-0.04 * side, 0.82), vec2(0.34, 0.2));
		float heel = ell(q, vec2(0.0, -0.64), vec2(0.4, 0.3));
		float arch = ell(q, vec2(0.08 * side, -0.12), vec2(0.33, 0.38));      // the arch: narrower than the ball, on the outer edge
		m = max(max(max(ball, toe), heel), arch);
	}
	return clamp(m, 0.0, 1.0);
}

// the pressed profile (0 flat ground, 1 the bottom of the press, a heaped lip just outside it): its slope is the print's depth under light
float prof(vec2 p, float shape, float rim_h) {
	float m = sole(p, shape);
	float press = smoothstep(0.25, 0.8, m);
	float heap = smoothstep(0.0, 0.18, m) * (1.0 - smoothstep(0.18, 0.5, m));
	return press - heap * rim_h;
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
	float m = sole(p, shape);
	float wet = clamp(wetness, 0.0, 1.0);
	vec3 col = vec3(0.03, 0.026, 0.024);
	float a = 0.5 + 0.3 * wet;      // (0.3 until 24 Dec: on a path or turf nothing was to be seen of a dry print)
	float rough = 0.9;
	vec3 emis = vec3(0.0);
	float spec = 0.35 + 0.4 * wet;
	float depth = 0.7;              // how steep the press is under light (the normal's tilt)
	float rim_h = 0.45;             // how much is heaped round it
	float ao = 0.2;                 // darkening toward the walls
	float rim_a = 0.45;             // alpha of the heaped ring outside the press
	vec3 rim_col = vec3(0.1, 0.082, 0.064);      // dry crumbs of the soil
	if (g > 3.5 && g < 4.5 || (frost > 0.35 && g < 2.5)) {
		col = vec3(0.02, 0.025, 0.04);        // rime: a dark crisp mark in the white, the frost heaped pale round it
		rim_col = vec3(0.72, 0.8, 0.92);
		rim_a = 0.6;
		depth = 1.0;
		rim_h = 0.6;
		a = 0.85;
		rough = 0.55;
		m = smoothstep(0.2, 0.55, m);
	} else if (g > 0.5 && g < 1.5) {
		col = mix(vec3(0.04, 0.03, 0.024), vec3(0.016, 0.014, 0.015), smoothstep(0.35, 0.8, m));   // mud: a dark press and a raised rim
		a = 0.75 + 0.2 * wet;
		rough = mix(0.5, 0.12, wet);
		depth = 1.1;
		rim_h = 0.6;
		ao = 0.4;
	} else if (g > 1.5 && g < 2.5) {
		col = vec3(0.012, 0.012, 0.014);      // ash: the grey crust broken to the dark under it, soft-edged
		a = 0.62;
		rim_col = vec3(0.15, 0.147, 0.15);
		m = smoothstep(0.0, 0.7, m);
	} else if (g > 2.5 && g < 3.5) {
		col = vec3(0.10, 0.11, 0.13);         // salt: a shade under the pale crust
		a = 0.5;
		rim_col = vec3(0.32, 0.34, 0.37);
		m = smoothstep(0.0, 0.6, m);
	}
	// ---- what the weather has laid here (the cover) decides the print ----
	if (g > 6.5) {
		// a ghost's print: pale light, no press; comes and goes
		col = vec3(0.02, 0.03, 0.03);
		emis = vec3(0.45, 0.85, 0.8) * smoothstep(0.35, 0.8, m) * 0.6 * (0.7 + 0.3 * sin(TIME * 2.0 + v_c.w * 30.0));
		a = 0.55;
		depth = 0.0;
		rim_a = 0.0;
	} else if (cover_any()) {
		Cover c = cover_at(v_wp);
		float snow = c.a.r;
		float water = c.a.g;
		float ash = c.a.b;
		float dust = c.b.b;
		if (snow > 0.12 || g > 5.5) {
			// in snow: a deep press, shadow-blue in its bottom darkening toward the walls, a packed bright rim heaped round it; fills while snow falls
			float core = smoothstep(0.35, 0.85, m);
			float wall = smoothstep(0.2, 0.55, m) * (1.0 - smoothstep(0.55, 0.95, m));
			col = mix(vec3(0.2, 0.25, 0.37), vec3(0.11, 0.14, 0.23), core);
			col = mix(col, vec3(0.05, 0.065, 0.12), wall * 0.6);
			rim_col = vec3(0.92, 0.95, 1.0);
			rough = 0.5;
			spec = 0.3;
			depth = 0.8 + 0.6 * smoothstep(0.1, 0.6, snow);
			rim_h = 0.75;
			ao = 0.0;
			float fill = 1.0 - clamp(age * cover_fall.x / 40.0, 0.0, 1.0);
			a = 0.95 * fill;
			float deep = smoothstep(0.1, 0.6, snow);        // (a dusting of hail takes a shallow print, a fall a deep one)
			rim_a = (0.3 + 0.6 * deep) * fill;
			m = smoothstep(0.05, 0.55, m);
		} else if (water > 0.88) {
			a = 0.0;                           // a puddle: the step is a splash and a ring, not a print
			depth = 0.0;
			rim_a = 0.0;
		} else if (ash > 0.3) {
			// ash: a break in the grey showing the dark ground, or the embers still alive under fresh scorch; the grey heaped round it
			col = vec3(0.012, 0.011, 0.012);
			float fill = 1.0 - clamp(age * cover_fall.z / 30.0, 0.0, 1.0);
			a = 0.85 * fill;
			float heat = c.b.g;
			emis = vec3(1.0, 0.32, 0.06) * smoothstep(0.35, 0.8, m) * smoothstep(0.03, 0.4, heat) * (0.75 + 0.25 * sin(TIME * 3.0 + v_c.w * 20.0)) * 1.8;
			m = smoothstep(0.1, 0.55, m);
			rim_col = vec3(0.5, 0.49, 0.5);
			rim_a = 1.0 * fill;
			depth = 1.0;
			rim_h = 0.7;
		} else if (water > 0.28) {
			col = mix(vec3(0.03, 0.024, 0.02), vec3(0.012, 0.01, 0.01), smoothstep(0.35, 0.8, m));   // wet ground: mud, a slick press with a heaped lip
			a = 0.9;
			rough = 0.1;
			spec = 0.7;
			depth = 1.2;
			rim_h = 0.6;
			rim_col = vec3(0.07, 0.055, 0.045);
			rim_a = 0.6;
			ao = 0.35;
		} else if (dust > 0.3) {
			col = vec3(0.22, 0.17, 0.11);     // dust and sand: a paler scuff
			a = 0.6 * (1.0 - clamp(age * cover_fall.w / 30.0, 0.0, 1.0));
			rim_a *= a / 0.6;
			rim_col = vec3(0.3, 0.22, 0.13);
			m = smoothstep(0.0, 0.6, m);
		}
	}
	// the press's slope, lit: a bowl with a heaped lip, tilted by the profile's gradient (a flat quad would read as a dark stain)
	if (depth > 0.001) {
		float e = 0.06;
		float fx = prof(p + vec2(e, 0.0), shape, rim_h) - prof(p - vec2(e, 0.0), shape, rim_h);
		float fy = prof(p + vec2(0.0, e), shape, rim_h) - prof(p - vec2(0.0, e), shape, rim_h);
		vec3 nw = v_up - v_ax * fx * depth * 0.5 + v_az * fy * depth * 0.5;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	}
	// tread: lugs across the sole, close up only
	m *= mix(1.0, 0.72 + 0.28 * step(0.45, fract((p.y * PSCALE + 0.3) * 6.0)), (1.0 - smoothstep(4.0, 9.0, v_cam_d)) * step(shape, 1.5));
	float core_m = smoothstep(0.35, 0.85, m);
	col *= 1.0 - ao * smoothstep(0.1, 0.5, m) * (1.0 - smoothstep(0.5, 0.9, m));
	// the heaped ring outside the press (in the quad's margin, where the sole's mask is zero)
	float ring = 0.0;
	if (rim_a > 0.0) {
		float mm = sole(p * 0.9, shape);
		float heap_w = 0.3 + 0.7 * smoothstep(-0.2, 0.9, p.y);          // (the foot pushes snow, mud and ash out at the toe and the sides, little at the heel)
		ring = smoothstep(0.0, 0.7, mm) * (1.0 - smoothstep(0.15, 0.6, m)) * rim_a * 0.3 * heap_w;
		float mix_k = clamp(ring / max(ring + m * a, 0.001), 0.0, 1.0);
		col = mix(col, rim_col * 0.8, mix_k * (1.0 - core_m * 0.8));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emis * keep;
	ALPHA = clamp(max(m * a, ring) * keep, 0.0, 1.0);
}
