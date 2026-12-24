shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
// The rift's breath (core/world/realm/rift/plume.gd): a column of smoke rising out of the lava at the rift's head and
// leaning away downwind. Nested shells of a bent tube; UV.x runs round it (0..1), UV.y up it (0 at the lava .. 1 at
// the top). Billows scroll upward through a domain-warped noise; the silhouette is soft (facing ratio) and every
// shell fades where it meets rock (depth). The moonlit side is a cold grey, the far side near black, and the lava
// lights the column's foot from below: the warmth sits low and fades into the night grade as it climbs.

uniform vec3 smoke_dark : source_color = vec3(0.06, 0.06, 0.075);
uniform vec3 smoke_lit : source_color = vec3(0.3, 0.32, 0.4);
uniform vec3 glow_color : source_color = vec3(1.0, 0.34, 0.1);
uniform float glow_energy = 2.2;
uniform float glow_reach = 0.22;           // how far up the column (UV.y) the lava's light carries
// its own haze (the engine's depth fog drowned a dark column against the night sky): far off it greys into the
// distance colour, but never all the way, so the column stands on the horizon
uniform vec3 haze_color : source_color = vec3(0.16, 0.18, 0.28);
uniform float haze_far = 470.0;
// toward the moon, as it moves through the night (light_director.gd; 30 Nov, LL-58: a `moon_dir` the builder wrote once at build,
// from the atmosphere's fixed bearing, lit the column from where the moon was at dusk)
global uniform vec3 moon_dir_w;
global uniform float sky_moon_glow;     // 1, 0.08 in an eclipse (sky_life.gd)
uniform float density = 0.8;
uniform float seed = 0.0;
uniform float rise = 0.05;                 // UV.y per second the billows climb
uniform float soft_depth = 5.0;            // metres over which a shell fades into the rock behind it
// seen only from its own side of the March Wall (plume.gd SEEN_WEST: gone west of x, whole east of y; the default is everywhere)
uniform vec2 seen_west = vec2(-100000.0, -99999.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 wnrm;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
// value noise that wraps every `per` cells along x (the column's girth)
float wnoise(vec2 p, float per) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, per);
	float x1 = mod(i.x + 1.0, per);
	float a = hash(vec2(x0, i.y));
	float b = hash(vec2(x1, i.y));
	float c = hash(vec2(x0, i.y + 1.0));
	float d = hash(vec2(x1, i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p, float per) {
	float v = wnoise(p, per) * 0.5;
	v += wnoise(p * 2.0, per * 2.0) * 0.27;
	v += wnoise(p * 4.0, per * 4.0) * 0.14;
	v += wnoise(p * 8.0, per * 8.0) * 0.07;
	return v / 0.98;
}

void vertex() {
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// billows bulge the shell out and in as they climb (UV2.x is the ring's radius): a lumpy, moving silhouette
	float t = TIME * rise;
	float b = fbm(vec2(UV.x * 3.0, UV.y * 5.0 - t * 5.0 + seed * 0.7), 3.0);
	float b2 = fbm(vec2(UV.x * 7.0, UV.y * 12.0 - t * 12.0 + seed * 1.3), 7.0);
	VERTEX += NORMAL * ((b - 0.45) * 0.6 + (b2 - 0.5) * 0.25) * UV2.x * smoothstep(0.0, 0.15, UV.y);
}

void fragment() {
	float h = UV.y;
	float t = TIME * rise;
	// billows: big puffs climbing, warped by a slower field so they roll rather than slide
	vec2 q = vec2(UV.x * 5.0, h * 9.0 - t * 9.0 + seed);
	vec2 w = vec2(fbm(q * 0.5 + vec2(seed * 3.1, -t * 2.0), 2.0), fbm(q * 0.5 + vec2(7.7, seed - t * 1.3), 2.0)) - 0.5;
	float n = fbm(q + w * 2.4, 5.0);
	// the same field a little towards the top: its difference shades each puff (lit crown, shadowed belly)
	float n_up = fbm(q + w * 2.4 + vec2(0.0, 0.16), 5.0);
	// thick and whole low, breaking up as it spreads and thins
	float body = mix(0.26, 0.5, smoothstep(0.15, 1.0, h));
	// (15 Dec, the visual audit of 14 Dec, items 14 and 15: from the summit's deck and from the moor the column read as a length of
	// dark cloth, smooth folds with a hard hem.) Finer curls ride the big puffs and fray their edge, the edge itself is twice as
	// soft, and the shading below is a cloud's (a grey lee and a grey belly: smoke scatters the sky) rather than satin's
	float fine = fbm(q * 3.0 + w * 5.0 + vec2(1.7, -t * 4.0), 15.0);
	float a = smoothstep(body - 0.2, body + 0.28, n + (fine - 0.5) * 0.24);
	// the silhouette is the puffs' own edge; only the very grazing rim of a shell is let go
	float face = abs(dot(NORMAL, VIEW));
	a *= smoothstep(0.0, 0.22, face + (n - 0.5) * 0.5);
	a *= smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.8, 1.0, h));
	// fade where the shell meets the rock or the lava behind it
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = up.z / up.w;
	a *= clamp((VERTEX.z - scene_z) / soft_depth, 0.0, 1.0);
	// shading: the moon's side and the puff's crown lit, the lee and the belly dark, the lava's light from below
	float lit = mix(0.3, 1.0, clamp(dot(wnrm, normalize(moon_dir_w)) * 0.5 + 0.5, 0.0, 1.0)) * mix(0.25, 1.0, sky_moon_glow);
	float puff = clamp((n - n_up) * 5.0 + 0.5, 0.0, 1.0);
	puff = puff * puff * (3.0 - 2.0 * puff);
	vec3 c = mix(smoke_dark, smoke_lit, lit * mix(0.5, 1.0, puff) * (0.68 + 0.36 * n + 0.3 * (fine - 0.5)));
	float under = 1.0 - smoothstep(0.0, glow_reach, h);
	// the lava lights the puffs' bellies from below, not the whole column
	c += glow_color * glow_energy * under * under * mix(0.15, 1.0, smoothstep(0.35, 0.8, 1.0 - puff)) * (0.5 + 0.5 * n);
	c = mix(c, haze_color, smoothstep(60.0, haze_far, -VERTEX.z) * 0.5);
	ALBEDO = c;
	// close to, the column thins away: from the summit's deck (its spine passes 18 m east of the Warden's floor) its shells
	// were a black curtain over half the arena (places/arena_ascended_warden: 19 Nov, the visual pass); a column is read
	// from afar, and near its foot the slow puffs carry it
	// (15 Dec, the visual audit of 14 Dec, item 14: past 62 m it stood whole again, a dark cloth hung over the summit's plaza. A long
	// ramp: overhead it is a thin pall, and only from the country below the whole column)
	a *= smoothstep(24.0, 62.0, -VERTEX.z) * mix(0.3, 1.0, smoothstep(60.0, 190.0, -VERTEX.z));
	a *= smoothstep(seen_west.x, seen_west.y, CAMERA_POSITION_WORLD.x);
	ALPHA = clamp(a * density, 0.0, 1.0);
}
