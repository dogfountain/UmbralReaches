// Weather on stone (docs/world_aaa/rocks_blender.md). The globals are published by core/world/night_life/weather_life.gd:
//   wetness     0..1 rain on the land: stone darkens (it is porous) and glosses, the hollows and ledges first
//   frost       0..1 a freezing night: rime on the edges and the up faces, a faint glitter
//   snow_cover  0..1 snow settled on what faces up (blizzard, freezing sleet); deepest in the hollows of the top
//   ash_cover   0..1 ash settled the same way (ash storms, ember hail)
// Each branch is on a uniform: a dry, clear night costs nothing.
global uniform float wetness;
global uniform float frost;
global uniform float snow_cover;
global uniform float ash_cover;

// col / rough / spec: the stone as lit dry. nw: its world normal (perturbed), turned towards up under a cover.
// geo_up: the geometric normal's world y. cav: 0 crevice .. 0.5 flat .. 1 arris. h: micro height 0..1. Returns emission.
vec3 rock_weather(inout vec3 col, inout float rough, inout float spec, inout vec3 nw, float geo_up, float cav, float h, vec3 wp) {
	vec3 emit = vec3(0.0);
	if (wetness > 0.01) {
		float pool = wetness * (0.6 + 0.4 * smoothstep(0.55, 0.15, cav)) * (0.75 + 0.25 * smoothstep(0.0, 0.8, geo_up));
		col *= 1.0 - 0.42 * pool;
		rough = mix(rough, 0.14, pool * 0.85);
		spec = mix(spec, 0.55, pool * 0.6);
	}
	float cover = max(snow_cover, ash_cover);
	if (cover > 0.01) {
		float up = nw.y * 0.6 + geo_up * 0.4;
		float lim = mix(0.96, 0.32, cover);
		float m = smoothstep(lim, lim + 0.16, up + (h - 0.5) * 0.35 + (0.5 - cav) * 0.3);
		bool snow = snow_cover >= ash_cover;
		vec3 ccol = snow ? vec3(0.6, 0.66, 0.78) : vec3(0.24, 0.23, 0.24);
		col = mix(col, ccol * (0.9 + 0.2 * h), m);
		rough = mix(rough, snow ? 0.5 : 0.96, m);
		spec = mix(spec, snow ? 0.35 : 0.15, m);
		nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), m * 0.65));
	}
	if (frost > 0.01) {
		float m = frost * clamp(smoothstep(0.55, 0.85, cav) * 0.8 + smoothstep(0.2, 0.85, nw.y) * 0.55, 0.0, 1.0) * (0.6 + 0.8 * h);
		m = clamp(m, 0.0, 1.0);
		col = mix(col, vec3(0.5, 0.58, 0.7), m * 0.75);
		rough = mix(rough, 0.4, m);
		vec3 p3 = fract(floor(wp * 40.0) * 0.1031);          // Hoskins' sin-free hash: one cell in seventy glints
		p3 += dot(p3, p3.yzx + 33.33);
		float g = step(0.986, fract((p3.x + p3.y) * p3.z));
		emit += vec3(0.5, 0.66, 0.95) * g * m * 0.25;
	}
	return emit;
}
