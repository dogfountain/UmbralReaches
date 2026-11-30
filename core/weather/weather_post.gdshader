shader_type canvas_item;
render_mode blend_mix;
// THE WEATHER ON THE LENS (weather_fx.gd; Luke, 24 Nov, "rain on the lens or frost at screen edges, used tastefully"). A full-screen overlay that
// reads NOTHING back (no screen texture: no extra copy of the frame), so it costs only its own alpha:
//   frost  ice crystals creeping in from the edges of the screen
//   tint   rgb the weather's colour (ash brown, blood red, void violet), a = how much it veils the frame (kept low: it grades, it never hides)
//   vig    the vignette: the weather closing in
// Every value is eased by the script per frame. Tiered by the script (Low: tint and vignette only; Medium and High: + frost). The rain on the glass is weather_lens.gdshader.
uniform float frost = 0.0;
uniform vec4 tint : source_color = vec4(0.0);
uniform float vig = 0.0;
uniform float clock = 0.0;
uniform float aspect = 1.78;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// ice plates (cells): xy = from the plate's heart to here (cell units), z = distance to its seam (0 on the seam), w = the plate's own
// random. `per` > 0 wraps the cells in x (the angle round the screen: no seam where it meets itself).
vec4 plates(vec2 p, float per) {
	vec2 i = floor(p), f = fract(p);
	float d1 = 8.0, d2 = 8.0, id = 0.0;
	vec2 to = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 cell = i + g;
			if (per > 0.5) {
				cell.x = mod(cell.x, per);
			}
			vec2 o = hash2(cell);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				to = -r;
				id = fract(o.x * 7.31 + o.y * 3.17);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec4(to, sqrt(d2) - sqrt(d1), id);
}

// one feather of ice in its plate: a spine along its growth (y, toward the middle of the screen) and barbs swept back from it
float feather(vec4 pl, float barbs) {
	float lx = abs(pl.x);
	float spine = 1.0 - smoothstep(0.0, 0.03, lx);
	float v = abs(fract((pl.y + lx * 1.4) * barbs + pl.w * 5.0) - 0.5) * 2.0;
	float barb = smoothstep(0.62, 0.96, v) * (1.0 - smoothstep(0.06, 0.55, lx));
	return max(spine * 0.9, barb);
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	float rad = length(c * vec2(1.0, 0.8));
	vec4 col = vec4(0.0);

	// tint and vignette. COLOR is straight (blend_mix multiplies it by its alpha), so the tint's colour is written as it is and its
	// amount rides in the alpha (30 Nov, LL-68 of the visuals audit: the colour was multiplied by tint.a here and again by the blend,
	// so a blood moon's red at a 0.25 tint added 1 % red and took 12 % of the light: the weathers' colours read as plain darkening).
	// The tint veils a little more toward the edges; the vignette is black laid over it.
	float v = smoothstep(0.35, 0.95, rad) * vig;
	float at = clamp(tint.a * 0.5 * (1.0 + v), 0.0, 1.0);
	float av = clamp(v * 0.55, 0.0, 1.0);
	col.a = 1.0 - (1.0 - at) * (1.0 - av);
	col.rgb = tint.rgb * at * (1.0 - av) / max(col.a, 0.0001);

	// FROST creeping in from the edges (28 Nov: it was thresholded value noise, which read as cotton wool on the glass, not ice). Ice on
	// glass grows as FEATHERS: each a plate that freezes whole when the front reaches it (a stepped, faceted front, never a soft
	// gradient), with a spine along its growth toward the middle of the screen and barbs swept back from it; a finer set fills between.
	// The plates are laid in the screen's own angle and radius, so every feather points inward. The front's reach is ragged (stretches
	// of an edge stay clear, the corners freeze first) and grows with `frost`. Past the front nothing is drawn: the middle pays one test.
	if (frost > 0.002) {
		vec2 p = vec2(uv.x * aspect, uv.y);
		vec2 e2 = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
		float inward = -log(exp(-e2.x * 9.0) + exp(-e2.y * 9.0)) / 9.0;      // from the nearest edge, deeper in the corners (screen heights)
		float n = vnoise(p * 2.6 + 3.0) * 0.65 + vnoise(p * 9.0 + 7.0) * 0.35;
		float reach = frost * (0.012 + 0.42 * n * n * n) * (0.3 + 1.5 * vnoise(p * 7.3 + 11.0));    // ragged: no clean frame
		float g = 1.0 - inward / max(reach, 0.0001);                          // 1 at the screen's edge, 0 at the front
		if (g > 0.0) {
			vec2 cc = (uv - 0.5) * vec2(aspect, 1.0);
			float wob = vnoise(p * 3.3) - 0.5;
			vec2 q = vec2(atan(cc.y, cc.x) / 6.2831853 + 0.5, length(cc));
			vec4 a = plates(vec2(q.x * 88.0 + wob * 1.6, q.y * 6.5 + wob * 0.8), 88.0);
			vec4 b = plates(vec2(q.x * 212.0 - wob * 3.0, q.y * 15.0 + 2.7), 212.0);
			float born = smoothstep(0.0, 0.2, g - a.w * 0.55);                // a feather freezes whole, each at its own moment
			float born_b = smoothstep(0.0, 0.2, g - 0.25 - b.w * 0.5);
			float fa = feather(a, 7.0);
			float fb = feather(b, 5.0);
			float seam = 1.0 - smoothstep(0.0, 0.04, a.z);
			float glint = step(0.9, b.w) * (1.0 - smoothstep(0.0, 0.16, length(b.xy)));   // a crystal face catching the light
			float lit = 0.3 + 0.7 * fract(a.w * 13.7);                        // each feather catches the light differently
			float ice = born * (0.04 + 0.08 * a.w + fa * 0.6 * lit + seam * 0.12) + born_b * (fb * 0.28 * (0.4 + 0.6 * b.w) + glint * 0.55);
			ice *= 0.35 + 0.65 * smoothstep(0.0, 0.7, g);                     // thin at the front, thick at the rim
			// the ice lies OVER the tint and the vignette (28 Nov: it was added to their colour whole, so wherever the weather also
			// tinted the frame the front showed as a hard line, a rounded window round the screen: seen in the Realm's blizzard)
			float ia = clamp(ice, 0.0, 0.8) * (0.55 + 0.45 * frost);
			vec3 ic = vec3(0.72, 0.87, 1.0) * clamp(0.3 + ice * 1.2, 0.0, 1.2);
			float oa = ia + col.a * (1.0 - ia);
			col.rgb = (ic * ia + col.rgb * col.a * (1.0 - ia)) / max(oa, 0.0001);
			col.a = oa;
		}
	}

	COLOR = vec4(clamp(col.rgb, 0.0, 1.5), clamp(col.a, 0.0, 0.9));
}
