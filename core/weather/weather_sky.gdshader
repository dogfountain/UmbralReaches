shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// THE WEATHER'S SKY (weather_fx.gd; the one sky shader of every intense weather, Luke 24 Nov). A sphere round the camera in the sky layer
// (pushed to the far end of the depth range: over the vortex sky, behind all geometry). Premultiplied: ALBEDO is what it adds (glow, aurora,
// lightning), ALPHA what it covers (the cloud deck, the storm wall). Terms, each 0 = off (the node hides itself when all are):
//   cover      the cloud deck (storm, ash, snow, fog): dark underside col_a, lit edge col_b
//   glow       a FIRE SKY: the deck lit from below and the horizon burning, embers' orange
//   aurora     curtains of green and violet that ripple across the north
//   blood      a red wash and a blood-red low sky
//   void_k     violet veins crawling over the sky
//   wall       a STORM WALL on the horizon toward wall_dir: a dark ragged bank, lit from inside by distant lightning
//   flash      lightning lights the deck and the wall (flash_dir is where it struck)
// Smooth: every uniform is eased by the script each frame; the noise drifts with `drift` (continuous).

uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform float cover = 0.0;
uniform vec3 col_a : source_color = vec3(0.04, 0.05, 0.1);
uniform vec3 col_b : source_color = vec3(0.3, 0.36, 0.7);
uniform float glow = 0.0;
uniform float aurora = 0.0;
uniform float blood = 0.0;
uniform float void_k = 0.0;
uniform float wall = 0.0;
uniform vec2 wall_dir = vec2(1.0, 0.0);
uniform float wall_w = 0.5;
uniform float flash = 0.0;
uniform vec3 flash_dir = vec3(0.0, 0.3, -1.0);
uniform vec2 drift = vec2(0.0);
uniform float clock = 0.0;            // seconds (the script's, continuous)
uniform float calm = 1.0;             // Reduce Flashes (Access.flash()): the wall's own lightning this much of itself, and slower with it
varying vec3 dir;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	dir = VERTEX;
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z = POSITION.w * 0.000001;
}

void fragment() {
	vec3 d = normalize(dir);
	float up = max(d.y, 0.0);
	vec3 add = vec3(0.0);
	float a = 0.0;

	// the cloud deck: a plane overhead, masses shrinking toward the horizon
	vec2 uv = d.xz / (up + 0.22) * 0.3 + drift;
	float n = texture(cloud, uv).r * 0.65 + texture(cloud, uv * 2.3 - drift * 0.7).r * 0.35;
	float dens = smoothstep(0.55 - cover * 0.5, 0.92 - cover * 0.35, n);
	float horizon = smoothstep(-0.05, 0.25, d.y);
	float deck = cover * (0.45 + 0.55 * dens) * mix(0.85, 1.0, horizon);
	a = max(a, clamp(deck, 0.0, 0.92));
	vec3 base = mix(col_a, col_b, clamp(dens * 0.35 + (1.0 - up) * 0.25, 0.0, 1.0) * 0.5);
	vec3 col = base * a;

	// fire sky: the horizon burning and the deck's belly lit orange
	float fire = glow * (smoothstep(0.7, 0.0, d.y) * 0.9 + dens * 0.35 * cover);
	float flick = 0.85 + 0.15 * sin(clock * 3.1 + n * 9.0) * sin(clock * 1.7 + n * 5.0);
	add += col_b * fire * flick * 0.55 + col_a * glow * smoothstep(0.35, 0.0, d.y) * 0.35;
	a = max(a, glow * 0.3 * horizon);

	// blood: a red wash and a low red sky
	add += mix(col_a, col_b, 0.4) * blood * (0.1 + smoothstep(0.6, -0.1, d.y) * 0.22);
	a = max(a, blood * 0.18);

	// void: violet veins crawling over the sky
	if (void_k > 0.001) {
		vec2 vp = d.xz / (up + 0.3) * 1.8 + vec2(clock * 0.03, -clock * 0.02);
		float vein = abs(vnoise(vp * 2.0 + vnoise(vp * 3.1 + clock * 0.1) * 2.0) - 0.5) * 2.0;
		float v = smoothstep(0.16, 0.0, vein) * (0.5 + 0.5 * sin(clock * 1.3 + vp.x * 3.0));
		add += col_b * (v * 0.9 + 0.08) * void_k * smoothstep(-0.1, 0.3, d.y);
		a = max(a, void_k * 0.3);
	}

	// aurora: soft curtains of rays round the sky (1 Dec: they were lit rectangles, cut hard at the bearing where atan wraps, since
	// each curtain's azimuth frequency was not a whole number, and lit evenly to the top of the view). Every azimuth term is a whole
	// multiple of az (no seam); each curtain has a folded lower hem that wanders, fine vertical rays, and fades up into the dark
	if (aurora > 0.001) {
		float az = atan(d.z, d.x);
		float h = clamp(d.y, 0.0, 1.0);
		vec3 ac = vec3(0.0);
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float k = 3.0 + fi * 2.0;
			float ph = az * k + clock * (0.06 + fi * 0.025) + sin(az * 2.0 + clock * 0.11 + fi * 2.3) * 1.3;
			float across = smoothstep(-0.1, 1.0, sin(ph));
			across *= across;                                      // soft at both sides of a curtain
			float hem = 0.12 + 0.06 * sin(az * 4.0 + clock * 0.05 + fi * 1.7) + fi * 0.05;
			float rays = 0.55 + 0.45 * (0.5 + 0.5 * sin(az * (37.0 + fi * 12.0) + clock * 0.35 + sin(az * 9.0 - clock * 0.13) * 2.0));
			float top = hem + 0.22 + 0.3 * rays;                   // the rays reach up raggedly before they fade
			float up_f = smoothstep(hem - 0.03, hem + 0.035, h) * (1.0 - smoothstep(hem + 0.04, top, h));
			float c = across * up_f * rays * (0.5 - fi * 0.12);
			ac += mix(col_a, col_b, smoothstep(hem + 0.02, top, h)) * c;
		}
		add += ac * aurora * (0.88 + 0.12 * sin(clock * 0.9 + az * 6.0)) * 1.1 * smoothstep(0.0, 0.04, h);
	}

	// the storm wall on the horizon toward wall_dir: a ragged dark bank with lightning inside
	if (wall > 0.001) {
		vec2 hd = normalize(d.xz + vec2(0.00001));
		vec2 wdn = normalize(wall_dir);
		float side = atan(hd.y * wdn.x - hd.x * wdn.y, dot(hd, wdn));          // signed round the wall's middle: its two halves are not each other's mirror (it is gone well before the seam behind)
		float ang = abs(side);
		float edge = vnoise(vec2(side * 9.0 + 40.0, clock * 0.05)) * 0.3 + vnoise(vec2(side * 23.0 + 90.0, 4.0 + clock * 0.08)) * 0.12;
		float across = smoothstep(wall_w + edge * 0.4, wall_w * 0.35, ang);
		float top = 0.12 + 0.42 * wall * (0.6 + edge);
		float height = smoothstep(top, top * 0.45, d.y) * smoothstep(-0.25, 0.02, d.y);
		float body = wall * across * height * (0.55 + 0.45 * vnoise(vec2(side * 14.0 + 60.0 - clock * 0.03, d.y * 11.0)));
		a = max(a, clamp(body, 0.0, 0.95));
		col = mix(col, mix(col_a, col_b, 0.12) * clamp(body, 0.0, 0.95), clamp(body, 0.0, 1.0));
		// distant lightning flickering inside the bank (a hash of the clock: cheap, no state): a glow that thins to
		// nothing at its own cell's sides, never a lit strip with straight edges
		float beat = floor(clock * mix(1.0, 7.0, smoothstep(0.25, 1.0, calm)));
		float cx = side * 5.0 + 20.0;
		float bump = smoothstep(0.0, 0.5, fract(cx)) * (1.0 - smoothstep(0.5, 1.0, fract(cx)));
		float fl = step(0.93, hash(vec2(beat, floor(cx)))) * (0.4 + 0.6 * hash(vec2(beat, 3.0))) * bump * calm;
		add += col_b * fl * body * 1.5;
	}

	// lightning lights the deck from within, brighter toward the strike
	float toward = pow(max(dot(d, normalize(flash_dir)), 0.0), 3.0);
	add += mix(col_b, vec3(0.6, 0.7, 1.0), 0.5) * flash * (0.12 + 0.55 * toward) * clamp(a + 0.2, 0.0, 1.0);

	ALBEDO = col + add;
	ALPHA = clamp(a, 0.0, 0.95);
}
