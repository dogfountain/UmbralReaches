shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap;
// A DROP AND ITS BURST: the rain's splashes on the land, roofs and decks (weather.gd _build_splash, `aged` 1: they are born bursting and
// their age is ParticleProcessMaterial's), what drips from crowns and eaves, and the rain on the wanderer's hood and shoulders (weather
// _drips.gd, `aged` 0: weather_drip_fall.gdshader's CUSTOM). In the air a bead that lets go and stretches with its speed; where it lands a
// crown of water: a rim that opens and thins, a few droplets thrown off. LIT like the falling rain
// (weather_mote.gdshader): warm by a fire or a lit window, white in a flash, faint under the moon.
// Cost: one quad a drop; widths are held at a pixel with the alpha scaled down, so nothing far off shimmers.
uniform float aged = 0.0;
uniform float burst_s = 0.24;
uniform vec2 crown = vec2(0.055, 0.045);   // the burst's half width and height at its widest (m)
uniform float bead = 0.0026;               // a drop's half width (m)
uniform float strength = 0.55;
uniform float self_lit = 1.3;
uniform vec3 air_light : source_color = vec3(0.3, 0.35, 0.45);
uniform vec3 tint : source_color = vec3(0.72, 0.8, 0.95);

varying float v_a;
varying float v_burst;                     // the burst's age 0..1, under 0 while the drop is in the air
varying float v_seed;
varying float v_px;                        // a pixel here (m)

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 tc = CAMERA_POSITION_WORLD - c;
	float dist = max(length(tc), 0.001);
	tc /= dist;
	float px = dist * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	v_px = px;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = cross(up, tc);
	side = length(side) > 0.001 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	bool burst = aged > 0.5 || INSTANCE_CUSTOM.z > 0.0;
	v_seed = fract(float(INSTANCE_ID) * 0.61803);
	vec3 wp;
	if (burst) {
		float k = aged > 0.5 ? INSTANCE_CUSTOM.y : clamp(INSTANCE_CUSTOM.z / burst_s, 0.0, 1.0);
		float s = 0.65 + 0.7 * v_seed;
		v_burst = k;
		vec2 sz = max(crown * s, vec2(px * 1.5));
		v_a = clamp(crown.x * s / sz.x, 0.0, 1.0);
		// (seen from above the crown is a ring lying on the ground: the card leans back with the look, so it never shows its edge)
		vec3 back = normalize(mix(up, normalize(up - tc * dot(up, tc)), 0.65));
		wp = c + side * VERTEX.x * 2.0 * sz.x + back * (VERTEX.y + 0.42) * 2.0 * sz.y;
	} else {
		v_burst = -1.0;
		float len = clamp(COLOR.g * 0.022, bead * 1.4, 0.2);
		float w = max(bead, px * 0.7);
		v_a = clamp(bead / w, 0.0, 1.0);
		wp = c + side * VERTEX.x * 2.0 * w + up * (VERTEX.y + 0.5) * max(len * 2.0, w * 2.0);
	}
	v_a *= smoothstep(0.35, 0.9, dist) * (1.0 - smoothstep(20.0, 26.0, dist));
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(tc + up * 0.6), 0.0)).xyz);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;                 // y down: 1 at the foot
	float a;
	if (v_burst < 0.0) {
		a = smoothstep(1.0, 0.2, abs(q.x)) * smoothstep(1.0, 0.6, abs(q.y)) * 1.5;
	} else {
		float k = v_burst;
		float open = 0.25 + 0.75 * sqrt(k);    // the rim runs out fast, then slows
		float h = 1.0 - UV.y;                  // 0 at the foot .. 1
		float u = q.x / open;
		// the rim: an ellipse (the ring on the ground seen aslant), thin, thinning as it opens
		vec2 e = vec2(u, (h - 0.2) / (0.2 * open + 0.04));
		float rd = (length(e) - 0.85) * mix(3.2, 6.0, k);
		float ring = exp(-rd * rd) * (1.0 - k);
		// four droplets thrown off it, each on its own arc (a comb of upright spikes read as a tiara)
		float bits = 0.0;
		for (int j = 0; j < 4; j++) {
			float r1 = fract(sin(float(j + 1) * 12.99 + v_seed * 78.2) * 43758.5);
			float r2 = fract(r1 * 57.31 + v_seed);
			vec2 at = vec2((r1 * 2.0 - 1.0) * 0.95 * k, 0.2 + (0.35 + 0.65 * r2) * (2.6 * k - 2.9 * k * k));
			float rr = max(0.0045, v_px * 0.75);
			float dd = length(vec2((q.x - at.x) * crown.x, (h - at.y) * 2.0 * crown.y)) / rr;
			bits = max(bits, exp(-dd * dd) * min(0.0045 / rr, 1.0) * 1.6);
		}
		a = clamp(ring * 0.8 + bits, 0.0, 1.0) * (1.0 - k * k);
	}
	a *= v_a * strength * COLOR.a;
	if (a < 0.004) {
		discard;
	}
	ALBEDO = tint;
	EMISSION = tint * air_light * self_lit;
	BACKLIGHT = vec3(0.5);
	ALPHA = a;
}
