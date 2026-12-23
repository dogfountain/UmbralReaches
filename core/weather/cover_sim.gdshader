shader_type canvas_item;
render_mode blend_disabled;
// ONE STEP OF THE WORLD'S WEATHER COVER (core/weather/cover_sim.gd; docs/world_aaa/weather_world.md). Drawn into a float SubViewport
// (RGBA16F) and ping-ponged with its twin a couple of times a second. The picture is four tiles side by side, each a map of the whole
// Realm (3 m a texel), sixteen channels in all:
//   tile 0  r snow    g water   b ash     a ice
//   tile 1  r char    g heat    b dust    a litter
//   tile 2  r blood   g void    b glow    a strip
//   tile 3  r hue     g cracks  b drain   a flat
// Each texel works out all sixteen (they act on each other: rain melts snow and washes ash, heat melts ice, snow buries what lies under it)
// and writes its own tile's four. A weather body builds each channel TOWARD its kind's target (weather_kinds.gd COVER), shaped by the
// ground (`land`: hollows hold water and drifts, steep ground sheds snow, the lee of a rise takes the drift, river banks flood); away from
// the weather every channel melts, dries, washes or grows back on its own clock. Marks (strikes, grass fires, craters, falling rock,
// ember burns) are laid where they land.

uniform sampler2D prev : filter_nearest;
uniform sampler2D land : filter_nearest;   // r hollow, g 0 a built site, 0.5 level land .. 1 steep, b bank (river and lake shores, low and near the water), a height (0..1 over -10..70 m)
uniform sampler2D seed_tex : filter_nearest;
uniform float seeded = 0.0;                // 1 for one step: start from seed_tex (a saved night)
uniform float wipe = 0.0;                  // 1 for one step: bare ground
uniform vec2 grid = vec2(379.0, 284.0);    // texels a tile
uniform vec4 rect = vec4(-568.0, -256.0, 1137.0, 852.0);   // world x0, z0, width, depth
uniform float dt_min = 0.0;                // in-game minutes since the last step
uniform vec2 wind = vec2(0.8, 0.6);
uniform int ev_n = 0;
uniform vec4 ev_pos[12];                   // cx, cz, r (0: everywhere), spread
uniform vec4 ev_a[12];
uniform vec4 ev_b[12];
uniform vec4 ev_c[12];
uniform vec4 ev_d[12];
uniform int st_n = 0;
uniform vec4 st_pos[16];                   // x, z, r, mode (0 a mark: max; 1 a clearing: tile 0 scaled down by st_a, a fire's warmth)
uniform vec4 st_a[16];
uniform vec4 st_b[16];
uniform vec4 st_c[16];
uniform vec4 st_d[16];

// minutes: how fast each channel builds toward its target, and how fast it goes on its own
const vec4 BUILD_A = vec4(1.6, 1.1, 1.8, 0.9);
const vec4 BUILD_B = vec4(0.4, 0.15, 1.4, 1.2);
const vec4 BUILD_C = vec4(1.2, 1.8, 0.7, 1.6);
const vec4 BUILD_D = vec4(0.3, 0.8, 0.9, 0.5);
const vec4 GO_A = vec4(14.0, 6.0, 25.0, 5.0);
const vec4 GO_B = vec4(45.0, 0.6, 12.0, 20.0);
const vec4 GO_C = vec4(8.0, 10.0, 4.0, 120.0);
const vec4 GO_D = vec4(1000.0, 35.0, 5.0, 5.0);

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

vec4 build(vec4 c, vec4 t, vec4 tau) {
	vec4 k = vec4(1.0) - exp(-vec4(dt_min) / tau);
	return mix(c, max(c, t), k);
}

vec4 go(vec4 c, vec4 t, vec4 tau) {
	// where nothing holds it up, a channel falls: proportionally (a drift thins) and a little at a constant rate (the last of it goes)
	vec4 k = vec4(1.0) - exp(-vec4(dt_min) / tau);
	vec4 held = step(vec4(0.001), t);
	vec4 down = c * k + vec4(dt_min) * 0.06 / tau;
	return mix(max(c - down, vec4(0.0)), c, held * step(c, t + vec4(0.02)));
}

void fragment() {
	vec2 size = vec2(grid.x * 4.0, grid.y);
	vec2 px = floor(UV * size);
	int tile = int(px.x / grid.x);
	ivec2 ip = ivec2(int(px.x) - tile * int(grid.x), int(px.y));
	int gx = int(grid.x);
	vec4 A, B, C, D;
	if (seeded > 0.5) {
		A = texelFetch(seed_tex, ip, 0);
		B = texelFetch(seed_tex, ip + ivec2(gx, 0), 0);
		C = texelFetch(seed_tex, ip + ivec2(gx * 2, 0), 0);
		D = texelFetch(seed_tex, ip + ivec2(gx * 3, 0), 0);
	} else {
		A = texelFetch(prev, ip, 0);
		B = texelFetch(prev, ip + ivec2(gx, 0), 0);
		C = texelFetch(prev, ip + ivec2(gx * 2, 0), 0);
		D = texelFetch(prev, ip + ivec2(gx * 3, 0), 0);
	}
	if (wipe > 0.5) {
		A = vec4(0.0); B = vec4(0.0); C = vec4(0.0); D = vec4(0.0);
	}
	vec4 L = texelFetch(land, ip, 0);
	ivec2 gmax = ivec2(gx - 1, int(grid.y) - 1);
	float hx = texelFetch(land, clamp(ip + ivec2(1, 0), ivec2(0), gmax), 0).a - texelFetch(land, clamp(ip - ivec2(1, 0), ivec2(0), gmax), 0).a;
	float hz = texelFetch(land, clamp(ip + ivec2(0, 1), ivec2(0), gmax), 0).a - texelFetch(land, clamp(ip - ivec2(0, 1), ivec2(0), gmax), 0).a;
	vec2 tex_m = rect.zw / grid;
	vec2 grad = vec2(hx, hz) * 80.0 / (2.0 * tex_m);          // m per m
	float hollow = L.r;
	float slope = max(L.g * 2.0 - 1.0, 0.0);
	float bank = L.b;
	// the lee: ground falling away down the wind (behind a rise) takes the drift, the windward face is scoured
	float lee = clamp(-dot(grad, normalize(wind + vec2(0.0001))) * 3.0, 0.0, 1.0);
	float windward = clamp(dot(grad, normalize(wind + vec2(0.0001))) * 3.0, 0.0, 1.0);
	vec2 wp = rect.xy + (vec2(ip) + 0.5) * tex_m;
	float edge_n = vn(wp * 0.021) * 0.65 + vn(wp * 0.07 + 13.0) * 0.35;

	vec4 tA = vec4(0.0), tB = vec4(0.0), tC = vec4(0.0), tD = vec4(0.0);
	float spread = 0.0;
	float hue_w = 0.0;
	float hue_s = 0.0;
	for (int i = 0; i < 12; i++) {
		if (i >= ev_n) {
			break;
		}
		vec4 e = ev_pos[i];
		float f = 1.0;
		if (e.z > 0.0) {
			// a body's edge is ragged, not a circle: the distance is bent by noise as wide as a third of the body
			float d = distance(wp, e.xy) + (edge_n - 0.5) * e.z * 0.45;
			f = 1.0 - smoothstep(e.z * 0.5, e.z * 1.1, d);
		}
		if (f <= 0.002) {
			continue;
		}
		tA = max(tA, ev_a[i] * f);
		tB = max(tB, ev_b[i] * f);
		tC = max(tC, ev_c[i] * f);
		tD = max(tD, vec4(0.0, ev_d[i].yzw) * f);
		spread = max(spread, e.w * f);
		float gw = ev_c[i].b * f;
		hue_w += gw;
		hue_s += ev_d[i].x * gw;
	}
	float raining = tA.g;
	// the ground shapes it
	tA.r *= clamp((0.3 + 0.7 * (1.0 - slope)) * (0.75 + 0.5 * lee + 0.35 * hollow - 0.3 * windward), 0.0, 1.15);
	tA.g *= clamp(0.3 + spread * 0.48 + hollow * 1.15 + bank * 0.95 - slope * 0.25, 0.0, 1.0);
	tA.b *= (0.55 + 0.45 * (1.0 - slope)) * (1.0 + 0.3 * hollow);
	tB.b *= clamp((0.45 + 0.75 * lee + 0.4 * hollow - 0.35 * windward) * (1.0 - 0.6 * slope), 0.0, 1.0);
	tB.a *= clamp(0.45 + 0.8 * lee + 0.3 * hollow - 0.2 * slope, 0.0, 1.0);
	tC.r *= clamp(0.6 + 0.5 * hollow, 0.0, 1.0);

	// marks where they land (max: a mark never thins what is there)
	for (int i = 0; i < 16; i++) {
		if (i >= st_n) {
			break;
		}
		vec4 s = st_pos[i];
		float d = distance(wp, s.xy) + (vn(wp * 0.4 + s.xy) - 0.5) * s.z * 0.35;
		float f = 1.0 - smoothstep(s.z * 0.45, s.z, d);
		if (f <= 0.002) {
			continue;
		}
		if (s.w > 0.5) {
			A *= vec4(1.0) - st_a[i] * f;          // a fire melts the snow and the frost round it
			continue;
		}
		A = max(A, st_a[i] * f);
		B = max(B, st_b[i] * f);
		C = max(C, st_c[i] * f);
		vec4 dd = st_d[i];
		if (st_c[i].b > 0.0) {
			D.r = mix(D.r, dd.x, f);
		}
		D = vec4(D.r, max(D.gba, dd.yzw * f));
	}

	// the clocks that move them on their own: rain melts snow, washes ash and dust, puts out embers; heat melts snow and ice;
	// puddles in hollows outlast the wet on the flats
	vec4 goA = GO_A;
	vec4 goB = GO_B;
	float rain_k = smoothstep(0.15, 0.6, raining);
	float heat_k = smoothstep(0.2, 0.6, B.g);
	goA.r *= mix(1.0, 0.22, rain_k) * mix(1.0, 0.05, heat_k);
	goA.g *= 1.0 + hollow * 2.2 + bank * 1.5;
	goA.b *= mix(1.0, 0.15, rain_k);
	goA.a *= mix(1.0, 0.1, heat_k) * mix(1.0, 0.2, rain_k * step(tA.a, 0.01));      // (rain takes a restored or left-over ice in about a minute)
	goB.g *= mix(1.0, 0.3, rain_k);
	goB.b *= mix(1.0, 0.25, rain_k);
	vec4 snow_old = A;
	A = build(A, tA, BUILD_A);
	B = build(B, tB, BUILD_B);
	C = build(C, tC, BUILD_C);
	D = build(D, tD, BUILD_D);
	A = go(A, tA, goA);
	B = go(B, tB, goB);
	C = go(C, tC, GO_C);
	D.gba = go(D, tD, GO_D).gba;
	// melting snow runs off as water (slush and puddles after a thaw)
	A.g = min(max(A.g, (snow_old.r - A.r) * 4.0 + A.g), 1.0);
	// the glow's colour follows whatever glows here now
	if (hue_w > 0.01) {
		D.r = mix(D.r, hue_s / hue_w, 1.0 - exp(-dt_min / 0.4));
	}
	A = clamp(A, 0.0, 1.2);
	B = clamp(B, 0.0, 1.0);
	C = clamp(C, 0.0, 1.0);
	D = clamp(D, 0.0, 1.0);
	COLOR = tile == 0 ? A : (tile == 1 ? B : (tile == 2 ? C : D));
}
