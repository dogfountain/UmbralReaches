shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A tornado (weather_fx.gd): nested open cones standing on the land at the storm's foot, in the world (real depth: the hills in front
// hide it, the land behind does not), scaled about the camera only past the far plane's reach. Each layer is bent in the vertex step
// into a funnel's curve (a thin whipping rope at the foot flaring into the wall cloud) that leans with the wind and snakes; the fragment
// step winds spiral bands of torn cloud up it, turning at its own speed, thicker where the view passes through more of the funnel
// (the facing ratio), dark against the sky and lit through by lightning. `skirt` turns a layer into the debris cloud boiling round the
// foot: a low flared ring of dust and wreckage, densest at the ground.
// UV.x round the cone, UV.y 0 top .. 1 foot.

uniform vec3 col_a : source_color = vec3(0.05, 0.055, 0.06);
uniform vec3 col_b : source_color = vec3(0.32, 0.31, 0.3);
uniform vec3 amb : source_color = vec3(0.25, 0.3, 0.4);
uniform float alpha = 0.8;
uniform float spin = 1.5;
uniform float clock = 0.0;
uniform float flash = 0.0;
uniform float skirt = 0.0;
uniform float bend = 0.0;                 // the top's lean (m) along lean_dir
uniform vec2 lean_dir = vec2(1.0, 0.0);
uniform float seed = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;   // three tiling noises (R, G, B), baked once (weather_shapes.gd funnel_noise): 16 cells across

// the old per-pixel value noise cost 16 hashed lookups a fragment; one baked texture is four samples
float tn(vec2 p, int ch) {
	vec3 t = texture(noise_tex, p * (1.0 / 16.0)).rgb;
	float v = ch == 0 ? t.r : (ch == 1 ? t.g : t.b);
	return clamp((v - 0.5) * 1.35 + 0.5, 0.0, 1.0);
}

varying float v_h;
varying float v_face;


void vertex() {
	// the mesh is a cylinder of radius 1, height 1 centred on its foot + 0.5: reshape it
	float h = clamp(VERTEX.y + 0.5, 0.0, 1.0);        // 0 foot .. 1 top
	v_h = h;
	vec2 dir = normalize(VERTEX.xz + vec2(1e-5, 0.0));
	float r;
	if (skirt > 0.5) {
		r = mix(1.0, 0.55, h) + 0.12 * sin(UV.x * 6.2832 * 3.0 + clock * 0.7 + seed);
	} else {
		// a rope at the foot, a slow trumpet flare, the wall cloud's wide lip at the top
		r = 0.07 + 0.22 * h + 0.6 * pow(h, 4.0);           // a cone: a stout foot, widening, flaring into the wall cloud
		r *= 1.0 + 0.1 * sin(h * 17.0 - clock * 2.4 + seed) + 0.06 * sin(UV.x * 6.2832 * 2.0 + h * 9.0 - clock * spin);
	}
	vec3 v = vec3(dir.x * r, h, dir.y * r);
	if (skirt < 0.5) {
		// the column snakes and leans: the foot wanders, the top trails the wind
		float s = sin(h * 4.0 - clock * 0.9 + seed) * 0.06 * (1.0 - h) + sin(h * 2.3 + clock * 0.4) * 0.03;
		v.xz += vec2(s, cos(h * 3.3 - clock * 0.7 + seed) * 0.05 * (1.0 - h));
		v.xz += lean_dir * bend * h * h;
	}
	VERTEX = v - vec3(0.0, 0.5, 0.0);
}

void fragment() {
	float h = v_h;
	// early outs, before any noise fetch: the lens-side fade and the layer's own height envelope (the factors the alpha below
	// multiplies in; each only lowers it, and the clamp is 0.97), so a pixel that cannot show never reads the noise
	float near_k = smoothstep(2.0, 12.0, -VERTEX.z);
	float env_k = skirt > 0.5 ? (1.0 - smoothstep(0.25, 1.0, h)) * smoothstep(0.0, 0.03, h)
		: smoothstep(0.0, 0.015, h) * (1.0 - smoothstep(0.85, 1.0, h));
	if (near_k * env_k * alpha < 0.004) {
		discard;
	}
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// (in turns: the noise repeats every 16 cells, so each read goes round the cone a whole number of times 16 and meets itself where
	// UV.x wraps: at 9.4, 26.4 and 69.7 cells a turn the bands broke along one straight line down its side. The heights keep the cells' shape)
	float turn = UV.x + (h * (skirt > 0.5 ? 3.0 : 14.0) - clock * spin) / 18.85;
	float n = tn(vec2(turn * 16.0, h * 9.0 - clock * 0.7), 0) * 0.55 + tn(vec2(turn * 32.0, h * 23.0 - clock * 1.9), 1) * 0.3
		+ tn(vec2(turn * 64.0, h * 38.0 - clock * 2.4), 2) * 0.15;
	float a;
	if (skirt > 0.5) {
		a = alpha * smoothstep(0.15, 0.75, n) * env_k * (0.35 + 0.65 * face);
	} else {
		// (30 Nov tour, 112/115/141/153: 45 % solid between the bands and 40 % at the silhouette, the 32-sided cone read as a dark
		// faceted sheet hung in the sky, stars through it; now the torn bands carry it and its edge melts into the air like smoke)
		float bands = smoothstep(0.3, 0.75, n);
		a = alpha * (0.18 + 0.82 * bands) * smoothstep(0.08, 0.6, face) * env_k;
	}
	a *= near_k;
	if (a < 0.004) {
		discard;                          // (clear pixels skip the lightning heart's noise fetch and the colour below)
	}
	vec3 col;
	if (skirt > 0.5) {
		col = mix(col_a * 1.3, col_b * vec3(1.0, 0.92, 0.8), n) * (0.5 + amb) + vec3(0.6, 0.68, 0.9) * flash * 0.4 * n;
	} else {
		col = mix(col_a, col_b, n * (0.4 + 0.6 * h)) * (0.6 + amb * 0.6);
		col += vec3(0.5, 0.56, 0.72) * flash * (0.15 + 0.35 * n) * (0.5 + face * 0.5);
		// lightning inside the funnel: cells of it flicker on their own (a storm cell has a heart of light), pale green-white, strongest in the wall cloud
		float heart = pow(tn(vec2(clock * 1.7 + seed * 3.0, h * 4.0 + 1.2 * sin(UV.x * 6.2832)), 0), 4.0) * (0.35 + 0.65 * h);
		col += vec3(0.5, 0.72, 0.68) * heart * (0.5 + n) * 1.9;
		col += amb * 0.35 * pow(1.0 - face, 2.0);                  // the sky behind catches its edges: the silhouette reads
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 0.97);
}
