// WEATHER THAT TRANSFORMS THE WORLD: the one surface-cover include every world material calls (Luke, 24 Nov: "with a blizzard, snow should
// be covering everywhere ... ash burning the ground ... rain flooding allowing for footsteps in the puddles ... snow footsteps"; "add other
// things for the other effects"). docs/world_aaa/weather_world.md has the design and the per-kind table.
//
// The cover itself is simulated by core/weather/cover_sim.gd (a ping-pong float pass a couple of times a second): four tiles of a 3 m map
// over the whole Realm, side by side in one texture, sixteen channels:
//   a  snow, water, ash, ice      b  char, heat, dust, litter      c  blood, void, glow, strip      d  hue, cracks, drain, flat
// What a surface does with them is here, so the ground, the grass, the trees, the rocks, the props and the people agree:
//   cover_at(wp)                    the four texels at a world point (nothing is read while the night has no cover: cover_on)
//   cover_surface(...)              opaque surfaces: snow by up-facing normal and depth with a soft lip and a night sparkle, settling in
//                                   creases; ash greys and blackens, burnt ground, embers glowing on fresh scorch, cracks; wet darkens and
//                                   glosses, puddles fill the hollows (the `cue`) with rain rings and wading rings, floods, frozen puddles;
//                                   frost and ice glaze, dark rime under the eclipse; dust and sand in the lees, leaf litter; crimson dew,
//                                   violet veins, the luminous rime of the aurora, the ghosts, the wisps and the fallen stars
//   cover_foliage(...)              leaves, blades and cards: snow on what faces up, scorched black and sparse, eaten away, frosted, dewed
//   cover_bend(...)                 vertex offset for grass and leaves: bowed by snow and rain, laid flat by a gale or a funnel's track
//   cover_lift(...)                 vertex lift for the ground under deep snow (High only: cover_q.x)
//   cover_character(...)            people: snow on shoulders and hoods, wet cloth darkening, ash dusting
// Cost: one uniform branch on a clear night; up to four bilinear fetches of a small texture and a handful of value-noise calls otherwise.
// Include it once (#include "res://core/weather/surface_cover.gdshaderinc"); it brings the trample field (footprint trails in the snow)
// and the wading rings (splashes in puddles) with it, both guarded so a shader may include them too.

#ifndef UMBRAL_SURFACE_COVER_INC
#define UMBRAL_SURFACE_COVER_INC
#include "res://core/world/reactive/trample.gdshaderinc"
#include "res://core/world/reactive/ripples.gdshaderinc"

global uniform sampler2D cover_tex;
global uniform vec4 cover_rect;      // world x0, z0, 1 / width, 1 / depth
global uniform vec4 cover_on;        // per tile: 1 while it may hold anything (a clear night reads nothing)
global uniform vec4 cover_fall;      // over the open land round the camera now: x snow falling, y rain falling, z ash falling, w dust blowing
global uniform vec4 cover_q;         // x ground and grass lift under snow (High), y sparkle, z rain rings, w wading rings in puddles
global uniform vec3 cover_eye;       // the camera (a function cannot read CAMERA_POSITION_WORLD): fades the near detail
global uniform vec4 cover_light;     // the light's ask of the surfaces (WxState.light, docs/world_aaa/weather_lighting.md): x wet_spec, y sparkle,
                                     // w ember glow, each a multiplier (1 on a clear night); z flash (puddles and glaze flare with lightning)
global uniform sampler2D cover_land; // the ground under the cover (r hollow, g 0 a built site, 0.5 level land .. 1 steep, b bank, a height -10..70 m): below it is underground
global uniform mat4 cover_rooms0;    // up to six rooms near the camera (Interiors), two a matrix: (cx, cy, cz, yaw), (hx, hy, hz, on)
global uniform mat4 cover_rooms1;
global uniform mat4 cover_rooms2;
global uniform sampler2D cover_shelter; // the roofs, stalls, bridges and crowns round the wanderer (core/weather/shelter.gd): a texel a
                                      // 1.25 m cell, toroidal: (cell x, cell z, sheltered below this y, catch 0..1)
global uniform sampler2DArray cover_detail;   // close-up detail baked from CC0 photoscans (tools/bake_cover_detail.gd): 0 snow, 1 ice, 2 mud,
                                              // 3 sand, 4 scorch; r g normal x y, b albedo detail (or the scorch's ember mask), a roughness

struct Cover {
	vec4 a;
	vec4 b;
	vec4 c;
	vec4 d;
	float gy;       // the ground's height under the point (cover_land), -1000 when unknown
};

float cv_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float cv_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cv_hash(i), cv_hash(i + vec2(1, 0)), f.x), mix(cv_hash(i + vec2(0, 1)), cv_hash(i + vec2(1, 1)), f.x), f.y);
}

vec2 cv_noise_grad(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = cv_hash(i), b = cv_hash(i + vec2(1, 0)), c = cv_hash(i + vec2(0, 1)), d = cv_hash(i + vec2(1, 1));
	float k = a - b - c + d;
	return du * vec2(b - a + k * u.y, c - a + k * u.x);
}

// Round dots scattered on a grid of `cells` a metre: a share `fill` of the cells holds one, of radius `r` (of a cell). Never a square:
// a hashed cell stepped straight drew a checkerboard of square flecks.
float cv_dots(vec2 p, float cells, float fill, float r) {
	vec2 q = p * cells;
	vec2 c = floor(q);
	vec2 o = vec2(0.15 + 0.7 * cv_hash(c + 1.7), 0.15 + 0.7 * cv_hash(c + 5.3));
	float d = length(fract(q) - o);
	float rr = r * (0.6 + 0.8 * cv_hash(c + 9.1));
	return step(1.0 - fill, cv_hash(c)) * (1.0 - smoothstep(rr * 0.7, rr, d));
}

bool cover_any() {
	return cover_on.x + cover_on.y + cover_on.z + cover_on.w > 0.5;
}

vec4 cv_tile(vec2 uv, float t) {
	vec2 g = vec2(textureSize(cover_tex, 0));
	float hx = 2.0 / max(g.x, 4.0);
	float hy = 0.5 / max(g.y, 1.0);
	return textureLod(cover_tex, vec2((t + clamp(uv.x, hx, 1.0 - hx)) * 0.25, clamp(uv.y, hy, 1.0 - hy)), 0.0);
}

bool cv_room_in(vec4 p, vec4 h, vec3 wp) {
	if (h.w < 0.5) {
		return false;
	}
	vec3 d = wp - p.xyz;
	float cs = cos(p.w), sn = sin(p.w);
	vec3 l = vec3(cs * d.x - sn * d.z, d.y, sn * d.x + cs * d.z);
	return abs(l.x) < h.x + 0.4 && abs(l.z) < h.z + 0.4 && l.y > -h.y - 0.5 && l.y < h.y - 0.15;
}

// Under a roof (a room near the camera) or underground (well below the ground the cover lies on): no weather reaches it.
float cover_ground_y(vec2 uv) {
	return textureLod(cover_land, uv, 0.0).a * 80.0 - 10.0;
}

bool cover_sheltered(vec3 wp, float gy) {
	if (wp.y < gy - 2.5 && gy > -9.5) {
		return true;
	}
	return cv_room_in(cover_rooms0[0], cover_rooms0[1], wp) || cv_room_in(cover_rooms0[2], cover_rooms0[3], wp)
		|| cv_room_in(cover_rooms1[0], cover_rooms1[1], wp) || cv_room_in(cover_rooms1[2], cover_rooms1[3], wp)
		|| cv_room_in(cover_rooms2[0], cover_rooms2[1], wp) || cv_room_in(cover_rooms2[2], cover_rooms2[3], wp);
}

// one cell of shelter.gd's map: its catch over wp (0 when the map does not hold that cell)
float cv_catch(vec2 cl, float n, float y) {
	vec4 s = texelFetch(cover_shelter, ivec2(mod(cl, n)), 0);
	return (abs(s.x - cl.x) < 0.5 && abs(s.y - cl.y) < 0.5 && y < s.z) ? s.w : 0.0;
}

// The share of what falls that a roof, stall, bridge or crown over wp catches (shelter.gd's map). Blended between its 1.25 m cells
// and thinning out from 12 to 19 m of the eye, inside the map's edge: a cell the map gains or loses is never seen to change
float cover_roofed(vec3 wp) {
	float n = float(textureSize(cover_shelter, 0).x);
	float far = 1.0 - smoothstep(12.0, 19.0, distance(wp.xz, cover_eye.xz));
	if (n < 32.0 || far <= 0.0) {
		return 0.0;
	}
	vec2 q = wp.xz / 1.25 - 0.5;
	vec2 cl = floor(q);
	vec2 f = q - cl;
	return far * mix(mix(cv_catch(cl, n, wp.y), cv_catch(cl + vec2(1.0, 0.0), n, wp.y), f.x),
		mix(cv_catch(cl + vec2(0.0, 1.0), n, wp.y), cv_catch(cl + vec2(1.0, 1.0), n, wp.y), f.x), f.y);
}

Cover cover_at(vec3 wp) {
	Cover c;
	c.a = vec4(0.0);
	c.b = vec4(0.0);
	c.c = vec4(0.0);
	c.d = vec4(0.0);
	c.gy = -1000.0;
	if (!cover_any()) {
		return c;
	}
	vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return c;
	}
	c.gy = cover_ground_y(uv);
	if (cover_sheltered(wp, c.gy)) {
		return c;
	}
	float cv_open = 1.0 - cover_roofed(wp);
	if (cv_open < 0.01) {
		return c;
	}
	if (cover_on.x > 0.5) {
		c.a = cv_tile(uv, 0.0);
	}
	if (cover_on.y > 0.5) {
		c.b = cv_tile(uv, 1.0);
	}
	if (cover_on.z > 0.5) {
		c.c = cv_tile(uv, 2.0);
	}
	if (cover_on.w > 0.5) {
		c.d = cv_tile(uv, 3.0);
	}
	c.a *= cv_open;
	c.b *= cv_open;
	c.c *= cv_open;
	c.d *= cv_open;
	return c;
}

// the luminous rime's colour by its hue: 0.1 aurora (green into violet across the land), 0.3 ghost teal, 0.5 wisp green, 0.7 starlight
vec3 cover_glow_col(float hue, vec2 xz) {
	vec3 aur = mix(vec3(0.15, 1.0, 0.55), vec3(0.6, 0.25, 1.0), smoothstep(0.35, 0.75, cv_noise(xz * 0.05 + vec2(TIME * 0.02, 0.0))));
	vec3 ghost = vec3(0.55, 0.92, 0.88);
	vec3 wisp = vec3(0.45, 1.0, 0.3);
	vec3 star = vec3(0.75, 0.88, 1.4);
	vec3 c = mix(aur, ghost, smoothstep(0.15, 0.25, hue));
	c = mix(c, wisp, smoothstep(0.35, 0.45, hue));
	return mix(c, star, smoothstep(0.55, 0.65, hue));
}

// A photoscan detail texel near the camera (k fades it out with distance: far, the cover is its colour alone). Returns (normal xz tilt,
// detail -0.5..0.5 or the ember mask, roughness).
vec4 cover_detail_at(vec2 xz, float layer, float scale) {
	vec4 t = texture(cover_detail, vec3(xz * scale, layer));
	return vec4(t.r * 2.0 - 1.0, t.g * 2.0 - 1.0, t.b, t.a);
}

// the trodden trail in snow, ash and mud (the trample field's A: core/world/reactive/trample_sim.gd), 0..1
float cover_trail(vec2 xz) {
	if (trample_on < 0.5) {
		return 0.0;
	}
	float k = 1.0 - smoothstep(24.0, 30.0, distance(xz, cover_eye.xz));
	return k > 0.0 ? clamp(textureLod(trample_tex, fract(xz / TRAMPLE_WIN), 0.0).a, 0.0, 1.0) * k : 0.0;
}

// rain rings on standing water: a jittered 0.6 m grid, a ring born in each cell at its own beat; returns the surface slope (x, z)
vec2 cover_rain_rings(vec2 xz, float rate) {
	vec2 g = xz / 0.6;
	vec2 acc = vec2(0.0);
	for (int j = 0; j < 2; j++) {
		vec2 gj = g + vec2(float(j) * 0.5, float(j) * 0.37);
		vec2 cell = floor(gj);
		float h = cv_hash(cell + float(j) * 17.0);
		vec2 c = cell + vec2(0.2 + 0.6 * cv_hash(cell + 3.1), 0.2 + 0.6 * cv_hash(cell + 7.7));
		float t = fract(TIME * (0.9 + 0.8 * h) * rate + h * 9.0);
		vec2 d = gj - c;
		float r = length(d) + 0.0001;
		float x = r - t * 0.5;
		float wave = sin(x * 34.0) * exp(-x * x * 90.0) * (1.0 - t) * (1.0 - t);
		acc += d / r * wave;
	}
	return acc * 0.55;
}

// The cover on an opaque surface. wp world position; gn the surface's geometric world normal (catches the snow); n the shading world normal
// (normal-mapped; rewritten where snow, water or ice lie); cue 0..1 how cupped the spot is (hollows, creases, a terrain's damp: puddles and
// drifts settle there first); porous 0..1 how dark it soaks when wet (soil and cloth 1, stone 0.6, metal and glass 0.1); pool 0..1 how much
// standing water it can hold (the ground 1: puddles and floods; a prop's flat top a little; 0 none).
void cover_surface(Cover c, vec3 wp, vec3 gn, float cue, float porous, float pool, inout vec3 cv_alb, inout float rough, inout float metal, inout vec3 emis, inout vec3 n) {
	if (!cover_any()) {
		return;
	}
	vec2 xz = wp.xz;
	float wet_spec = cover_light.x;          // the light's ask (WxState.light): 1 on a clear night
	float spark = cover_light.y;
	float ember_k = cover_light.w;
	float cam_d = distance(wp, cover_eye);
	float near_k = 1.0 - smoothstep(25.0, 60.0, cam_d);
	float up = clamp(gn.y, 0.0, 1.0);
	// the patterns (noise, cracks, veins, embers) are drawn in the surface's own plane: on a wall the world's xz would smear into streaks
	vec2 pq = xz;
	if (up < 0.55) {
		vec3 an = abs(gn);
		pq = an.x > an.z ? vec2(wp.z, wp.y) : vec2(wp.x, wp.y);
	}
	float n1 = cv_noise(pq * 1.3);
	float n2 = cv_noise(pq * 5.1 + 7.0);
	float nb = cv_noise(pq * 0.31 + 3.0);
	float flat_k = smoothstep(0.5, 0.9, up);
	float lum = dot(cv_alb, vec3(0.299, 0.587, 0.114));

	// --- the land's colour drained (the eclipse) ---
	float drain = c.d.b;
	if (drain > 0.01) {
		cv_alb = mix(cv_alb, vec3(lum) * vec3(0.62, 0.6, 0.66), drain * 0.85);
		lum = dot(cv_alb, vec3(0.299, 0.587, 0.114));
	}
	// --- void corruption: violet veins creeping through the ground, dead grey patches between them ---
	float vd = c.c.g;
	if (vd > 0.01) {
		vec2 vq = pq * 0.45 + vec2(cv_noise(pq * 0.13), cv_noise(pq * 0.13 + 5.0)) * 3.0;
		float vein = 1.0 - smoothstep(0.0, 0.045 + 0.03 * (1.0 - near_k), abs(cv_noise(vq) - 0.5));
		float vein2 = 1.0 - smoothstep(0.0, 0.03, abs(cv_noise(vq * 2.3 + 11.0) - 0.5));
		float reach = smoothstep(0.1, 0.9, vd + (nb - 0.5) * 0.5);
		float dead = smoothstep(0.45, 0.8, vd + (n1 - 0.5) * 0.6);
		cv_alb = mix(cv_alb, vec3(lum) * vec3(0.55, 0.52, 0.6), dead * 0.8);
		float vk = max(vein, vein2 * 0.6) * reach;
		cv_alb = mix(cv_alb, vec3(0.06, 0.01, 0.1), vk * 0.85);
		emis += vec3(0.5, 0.1, 1.0) * vk * vd * (0.6 + 0.4 * sin(TIME * 1.3 + nb * 12.0)) * 1.5;      // (the veins are the void storm light on the land)
		rough = mix(rough, 0.95, dead * 0.5);
	}
	// --- eaten / scoured: the green gone to bare earth and stubble (locusts, the funnel's track) ---
	float strip = c.c.a;
	if (strip > 0.01) {
		float sk = smoothstep(0.05, 0.6, strip + (n1 - 0.5) * 0.3) * flat_k;
		vec3 earth = vec3(lum) * vec3(1.25, 0.95, 0.65) * 0.9 + vec3(0.012, 0.008, 0.004);
		cv_alb = mix(cv_alb, earth, sk * 0.75);
	}
	// --- burnt: browned and dry at first, then black, broken into burn holes at the edges ---
	float ch = c.b.r;
	float heat = c.b.g;
	if (ch > 0.01) {
		float brown = smoothstep(0.03, 0.35, ch);
		cv_alb = mix(cv_alb, vec3(lum) * vec3(1.3, 0.95, 0.55), brown * 0.7);
		float blk = smoothstep(0.32, 0.75, ch * (0.55 + 0.45 * up) + (n2 - 0.5) * 0.35 + (n1 - 0.5) * 0.25);
		vec3 charc = vec3(0.016, 0.014, 0.013) * (0.7 + 0.6 * n2);
		cv_alb = mix(cv_alb, charc, blk);
		rough = mix(rough, 0.97, blk);
		metal = mix(metal, 0.0, blk);
		// embers in the char's crazing while it is fresh
		if (heat > 0.01) {
			float crz = abs(cv_noise(pq * 2.7) - 0.5) + abs(cv_noise(pq * 6.1 + 4.0) - 0.5) * 0.5;
			float seam = 1.0 - smoothstep(0.0, 0.06, crz);
			if (near_k > 0.01) {
				// up close the embers glow in the photoscanned crust's own cracks
				vec4 lv = cover_detail_at(xz, 4.0, 0.35);
				seam = mix(seam, smoothstep(0.25, 0.7, lv.b), near_k);
				n = normalize(mix(n, normalize(gn + vec3(lv.x, 0.0, lv.y) * 0.5), blk * near_k));
			}
			float spot = smoothstep(0.72, 0.9, n2);
			float flick = 0.65 + 0.35 * sin(TIME * (2.0 + 3.0 * n1) + n2 * 20.0);
			emis += vec3(1.0, 0.3, 0.05) * (seam * 0.8 + spot) * blk * smoothstep(0.2, 0.8, heat) * flick * 1.6 * ember_k * smoothstep(0.35, 0.75, up);
		}
	}
	// --- fresh cracks in the ground (tremors, a fire sky's heat) ---
	float cr = c.d.g;
	if (cr > 0.01 && flat_k > 0.01) {
		vec2 cq = pq * 0.7 + vec2(cv_noise(pq * 0.2), cv_noise(pq * 0.2 + 9.0)) * 1.5 + (vec2(cv_noise(pq * 2.3), cv_noise(pq * 2.3 + 4.0)) - 0.5) * 0.45;      // (a jagged fracture, not a smooth contour)
		float cv = abs(cv_noise(cq) - 0.5);
		float segm = smoothstep(0.32, 0.62, cv_noise(pq * 0.8 + 17.0));          // (cracks run in lengths and die out, they do not loop)
		float crack = (1.0 - smoothstep(0.0, 0.016 + 0.014 * (1.0 - near_k), cv)) * segm * smoothstep(0.15, 0.6, cr + (nb - 0.5) * 0.4) * flat_k;
		cv_alb *= 1.0 - crack * 0.85;
		vec2 cg = cv_noise_grad(cq);
		n = normalize(n + vec3(cg.x, 0.0, cg.y) * crack * 0.6 * sign(cv_noise(cq) - 0.5));
		emis += vec3(1.0, 0.35, 0.08) * crack * (1.0 - smoothstep(0.0, 0.009, cv)) * smoothstep(0.15, 0.6, heat) * 2.0 * (0.7 + 0.3 * sin(TIME * 1.7 + n1 * 12.0));
	}
	// --- dust and sand: drifts in the lees with wind ripples near ---
	float du = c.b.b;
	if (du > 0.01) {
		float dhgt = wp.y - c.gy;
		float dwall = (1.0 - smoothstep(0.05, 0.35 * du + 0.05, dhgt)) * (1.0 - flat_k) * step(-50.0, dhgt) * step(pool, 0.99);
		float dk = smoothstep(0.08, 0.7, du * (0.4 + 0.6 * max(up, dwall)) + (n1 - 0.5) * 0.35 + cue * 0.2);
		vec3 sand = vec3(0.46, 0.26, 0.1) * (0.8 + 0.35 * nb);             // (a warm ochre: pale sand read as snow under the moon)
		if (near_k > 0.01) {
			vec4 sd = cover_detail_at(xz, 3.0, 0.45);
			sand *= 1.0 + (sd.b - 0.5) * 0.5 * near_k;
			n = normalize(mix(n, normalize(gn + vec3(sd.x, 0.0, sd.y) * 0.45), dk * near_k));
		}
		cv_alb = mix(cv_alb, sand, dk * 0.85);
		rough = mix(rough, 0.92, dk);
		float rip = sin(dot(xz, vec2(0.8, 0.6)) * 9.0 + n1 * 6.0) * near_k * dk * flat_k;
		n = normalize(n + vec3(0.8, 0.0, 0.6) * rip * 0.08);
	}
	// --- ash: a grey fall over everything, deeper and darker in the hollows ---
	float ash = c.a.b;
	if (ash > 0.01) {
		float ak = smoothstep(0.05, 0.6, ash * (0.35 + 0.65 * up) + (n1 - 0.5) * 0.3);
		// (a mid grey, not pale: under a cold light a pale fall reads as snow; the ground's own scorch shows through in blotches, the
		// hollows hold it darker and deeper, and a wind-sorted grain gives it a sheen of coarse and fine drifts)
		vec3 ash_c = mix(vec3(0.22, 0.212, 0.205), vec3(0.09, 0.085, 0.082), clamp(cue * 0.9 + n2 * 0.35 + (1.0 - up) * 0.2, 0.0, 1.0));
		ash_c *= 0.7 + 0.5 * nb;
		float scorch = smoothstep(0.46, 0.7, cv_noise(pq * 0.37 + 11.0) * 0.7 + cv_noise(pq * 1.9 + 3.0) * 0.3);
		ash_c = mix(ash_c, vec3(0.028, 0.025, 0.024), scorch * 0.9 * (0.5 + 0.5 * up));
		float cfleck = cv_dots(pq, 7.0, 0.12, 0.2) * smoothstep(0.3, 0.55, cv_noise(pq * 31.0)) * (1.0 - smoothstep(6.0, 18.0, cam_d));      // (ragged chunks of charcoal, not round holes)
		ash_c = mix(ash_c, vec3(0.02, 0.018, 0.017), cfleck * 0.8);
		cv_alb = mix(cv_alb, ash_c, ak * 0.92);
		rough = mix(rough, 0.97, ak);
		metal = mix(metal, 0.0, ak);
		n = normalize(mix(n, gn, ak * 0.6));
	}
	// --- litter: blown leaves and twigs, shredded leaves, grit ---
	float lit = c.b.a;
	if (lit > 0.01 && flat_k > 0.01) {
		vec2 lq = xz * 3.2;
		vec2 cell = floor(lq);
		float lh = cv_hash(cell);
		vec2 lc = fract(lq) - vec2(0.25 + 0.5 * cv_hash(cell + 5.0), 0.25 + 0.5 * cv_hash(cell + 9.0));
		float ang = lh * 6.28;
		lc = vec2(cos(ang) * lc.x - sin(ang) * lc.y, sin(ang) * lc.x + cos(ang) * lc.y);
		float leaf = 1.0 - smoothstep(0.6, 1.0, length(lc / vec2(0.2, 0.09)));
		float k = step(1.0 - lit * (0.55 + 0.5 * cue), lh) * leaf * near_k * flat_k;
		vec3 lcol = mix(vec3(0.16, 0.07, 0.025), vec3(0.22, 0.15, 0.04), cv_hash(cell + 2.0));
		cv_alb = mix(cv_alb, lcol * (0.55 + 0.6 * cv_hash(cell + 4.0)), k * 0.85);
		// the blown leaves as a whole: a warm umber drift, thickest in the lees (reads from afar too)
		float drift_l = smoothstep(0.15, 0.7, lit + (nb - 0.5) * 0.4) * flat_k;
		cv_alb = mix(cv_alb, vec3(max(lum, 0.06)) * vec3(1.7, 0.95, 0.4) + vec3(0.015, 0.006, 0.0), drift_l * 0.7);
	}
	// --- wet: soaks dark and glossy; puddles fill the hollows; floods stand on low ground ---
	float wet = c.a.g;
	float ice = c.a.a;
	if (wet > 0.01) {
		float soak = smoothstep(0.02, 0.35, wet);
		cv_alb *= mix(1.0, mix(0.82, 0.5, porous), soak);
		if (near_k > 0.01 && wet > 0.3 && pool > 0.5) {
			// churned mud where the ground is soaked (the photoscan's ruts and slick)
			vec4 md = cover_detail_at(xz, 2.0, 0.6);
			float mk = smoothstep(0.3, 0.6, wet + (n1 - 0.5) * 0.3) * flat_k * near_k * porous;
			cv_alb = mix(cv_alb, vec3(0.045, 0.034, 0.024) * (0.8 + 0.8 * md.b), mk * 0.7);
			rough = mix(rough, mix(0.08, 0.45, md.a), mk);
			n = normalize(mix(n, normalize(gn + vec3(md.x, 0.0, md.y) * 0.6), mk));
		}
		rough = mix(rough, mix(0.42, 0.12, porous * 0.5 + 0.5 * wet) / max(wet_spec, 0.5), soak);
		// on a slope in a downpour: runnels of water streaming downhill, and in a flood whole banks slumped into mud
		float slope_k = (1.0 - smoothstep(0.75, 0.97, up)) * smoothstep(0.35, 0.6, up) * step(0.99, pool);
		if (slope_k > 0.01 && wet > 0.45) {
			vec2 dn = normalize(gn.xz + vec2(0.0001));
			vec2 rq = vec2(dot(xz, vec2(-dn.y, dn.x)) * 2.4, dot(xz, dn) * 0.22 - TIME * 0.5);
			float run = smoothstep(0.64, 0.8, cv_noise(rq)) * slope_k * smoothstep(0.45, 0.8, wet) * near_k;
			cv_alb = mix(cv_alb, vec3(0.02, 0.018, 0.016), run * 0.7);
			rough = mix(rough, 0.04, run);
			float slide = smoothstep(0.78, 0.95, wet + (nb - 0.5) * 0.4) * slope_k * smoothstep(0.45, 0.65, cv_noise(rq * vec2(0.12, 0.6)));
			cv_alb = mix(cv_alb, vec3(0.05, 0.034, 0.02), slide * 0.85);
			rough = mix(rough, 0.2, slide);
		}
		// standing water: a puddle where the spot is cupped (cue), more of the ground as the water rises; a flood covers nearly all
		float pud = wet - 0.36 + (cue - 0.4) * 0.55 + (n1 - 0.5) * 0.3 + (nb - 0.5) * 0.2 - (1.0 - pool) * 0.25;
		// (1 Dec, the tour 096/183: a 7 cm ramp cut each pool's rim hard, and at roughness 0.02 the pool mirrored the pale rain sky
		// whole: flat white sheets with hard edges on every bank. The rim feathers out, the water is a little rough with the rain.)
		float pk = smoothstep(-0.04, 0.22, pud) * flat_k * step(0.01, pool);
		float flood = smoothstep(0.7, 0.9, wet + (cue - 0.4) * 0.3) * smoothstep(0.6, 1.0, pool);
		pk = max(pk, flood * smoothstep(0.6, 0.85, up));
		if (pk > 0.001) {
			vec3 murk = mix(vec3(0.012, 0.014, 0.016), vec3(0.03, 0.026, 0.018), flood);
			vec3 wn = vec3(0.0, 1.0, 0.0);
			if (near_k > 0.01) {
				vec2 slope = vec2(0.0);
				if (cover_q.z > 0.5 && cover_fall.y > 0.03) {
					slope += cover_rain_rings(xz, 0.6 + cover_fall.y) * cover_fall.y * 0.7 * near_k * near_k;
				}
				if (cover_q.w > 0.5 && ripple_n > 0.5) {
					slope += ripple_at(xz).xy * 6.0;
				}
				slope += (vec2(cv_noise(xz * 0.9 + TIME * 0.08), cv_noise(xz * 0.9 + 5.0 - TIME * 0.06)) - 0.5) * 0.05;
				wn = normalize(vec3(-slope.x, 1.0, -slope.y));
			}
			// the edge of a puddle: darker wet earth, then the water
			cv_alb = mix(cv_alb, murk, pk * 0.9);
			rough = mix(rough, mix(0.04, 0.16, smoothstep(0.03, 0.4, cover_fall.y)), pk);
			// a lightning flash lights the standing water (the sky's flare in it)
			emis += vec3(0.55, 0.62, 0.8) * cover_light.z * pk * 0.25;
			metal = mix(metal, 0.0, pk);
			n = normalize(mix(n, wn, pk));
			// frozen: pale grey ice with white cracks and trapped bubbles
			if (ice > 0.25) {
				float fz = smoothstep(0.25, 0.6, ice) * pk;
				float icr = 1.0 - smoothstep(0.0, 0.02, abs(cv_noise(pq * 2.2) - 0.5));
				vec3 ice_n = vec3(0.0, 1.0, 0.0);
				if (near_k > 0.01) {
					vec4 id = cover_detail_at(xz, 1.0, 0.35);
					icr = max(icr, smoothstep(0.75, 0.95, id.b) * near_k);
					ice_n = normalize(vec3(id.x * 0.35 * near_k, 1.0, id.y * 0.35 * near_k));
				}
				cv_alb = mix(cv_alb, vec3(0.32, 0.38, 0.45) + icr * 0.35, fz * 0.8);
				rough = mix(rough, 0.06, fz);
				n = normalize(mix(n, ice_n, fz));
			}
		}
	}
	// --- frost and ice glaze: glossy, rimed at the edges and on what faces up; dark rime where the land is drained ---
	if (ice > 0.01) {
		float ik = smoothstep(0.03, 0.5, ice);
		rough = mix(rough, 0.12, ik * 0.75);
		float rime = smoothstep(0.45, 0.9, ice * (0.4 + 0.6 * up) + (n2 - 0.5) * 0.5) * (1.0 - smoothstep(0.4, 0.8, wet) * 0.6);
		float rime_f = cv_dots(pq, 18.0, 0.35 + ice * 0.3, 0.3) * near_k;               // the crystals, close up
		vec3 rime_c = mix(vec3(0.5, 0.57, 0.66), vec3(0.1, 0.09, 0.13), smoothstep(0.2, 0.7, drain));
		cv_alb = mix(cv_alb, cv_alb * vec3(0.72, 0.8, 0.95), ik * 0.6);                        // the glaze: darker, cold, glossy
		cv_alb = mix(cv_alb, rime_c, rime * mix(0.3, 0.55, rime_f));
		if (cover_q.y > 0.5 && near_k > 0.01) {
			float gl = step(0.985, cv_hash(floor(pq * 30.0)));
			emis += vec3(0.6, 0.75, 1.0) * gl * rime * near_k * (0.5 + 0.5 * sin(TIME * 2.0 + xz.x * 40.0)) * 0.6 * spark * (1.0 + cover_light.z * 4.0);
		}
	}
	// --- snow: on what faces up, settling into creases first; a dusting is a speckle (and hail lies so), a fall covers, a depth buries ---
	float snow = c.a.r;
	if (snow > 0.01) {
		float catch_k = smoothstep(0.18, 0.7, up + cue * 0.15);
		// a drift banked against the foot of a wall, a fence or a rock: the base of what stands is buried as deep as the snow lies
		float hgt = wp.y - c.gy;
		// (24 Dec: it stood 0.55 m up every wall with a ruled top edge, a whitewashed band; the lying snow is 0.3 m at its deepest. Its crest
		// now runs in swells of 1-3 m between a few cm and that depth, and frays at the top.)
		float crest = snow * (0.05 + 0.3 * smoothstep(0.2, 0.85, cv_noise(vec2(pq.x * 0.55, 4.0)) * 0.7 + cv_noise(vec2(pq.x * 1.9, 9.0)) * 0.3)) + (n2 - 0.5) * 0.09;
		float drift = (1.0 - smoothstep(crest - 0.05, crest + 0.05, hgt)) * smoothstep(0.2, 0.55, snow) * (1.0 - flat_k);
		catch_k = max(catch_k, drift * step(-50.0, hgt) * step(pool, 0.99));          // (not the ground itself)
		float cov = snow * 1.6 * catch_k + cue * 0.25 * snow;
		float speck = smoothstep(0.45, 0.05, snow);                      // a thin fall (hail, a dusting) lies in grains
		float thr = 0.5 + (n1 - 0.5) * 0.5;
		float sk = smoothstep(thr - 0.12, thr + 0.12, cov);
		if (speck > 0.01) {
			// two scattered lattices, turned and of other sizes, and fewer the thinner the fall (one lattice read as polka dots)
			vec2 pr = vec2(0.8 * pq.x - 0.6 * pq.y, 0.6 * pq.x + 0.8 * pq.y);
			float lee = 0.35 + 1.1 * smoothstep(0.25, 0.75, nb * 0.8 + cue * 0.35 + (n1 - 0.5) * 0.3);       // (hail drifts into the lees and hollows, thin on the open flats)
			float grains = max(max(cv_dots(pq, 9.0, clamp(cov * 0.9 * lee, 0.0, 0.7), 0.24), cv_dots(pr + 3.7, 15.0, clamp(cov * 0.7 * lee, 0.0, 0.6), 0.2)), cv_dots(pq * 1.3 + 8.1, 26.0, clamp(cov * 0.8 * lee, 0.0, 0.6), 0.2));
			grains *= 0.55 + 0.45 * n2;
			float wash = clamp(cov * 0.9, 0.0, 0.6);
			sk = mix(sk, mix(wash, max(wash * 0.5, grains), near_k), speck);
		}
		// the lip: a snow edge catches light and has a softer shadow (a thin brighter rim on the boundary)
		float lip = smoothstep(thr - 0.12, thr, cov) * (1.0 - smoothstep(thr + 0.02, thr + 0.14, cov));
		float tr = cover_trail(xz);
		vec3 snow_c = vec3(0.74, 0.79, 0.9) * (0.92 + 0.12 * nb) * mix(1.0, 0.72, speck);      // (grains of hail are pearly, not white)
		snow_c = mix(snow_c, vec3(0.42, 0.48, 0.6), tr * 0.6);           // a trodden way: packed, grey-blue
		cv_alb = mix(cv_alb, snow_c, sk);
		cv_alb += vec3(0.08, 0.09, 0.1) * lip;
		rough = mix(rough, mix(0.62, 0.45, tr), sk);
		metal = mix(metal, 0.0, sk);
		// soft drifting lumps, not the ground's grain
		vec2 sg = cv_noise_grad(xz * 0.6) * 0.18;
		if (near_k > 0.01) {
			// up close the photoscanned snow's crust and wind-pocked grain
			vec4 sd = cover_detail_at(pq, 0.0, 0.5);
			sg += sd.xy * 0.35 * near_k;
			cv_alb = mix(cv_alb, cv_alb * (0.9 + 0.25 * sd.b), sk * near_k);
			rough = mix(rough, mix(0.5, 0.75, sd.a), sk * near_k);
		}
		vec3 sn = normalize(gn + vec3(sg.x, 0.0, sg.y));
		n = normalize(mix(n, sn, sk));
		if (cover_q.y > 0.5 && near_k > 0.01) {
			// a night sparkle: the odd crystal lights as the eye moves
			vec2 sc = floor(pq * 26.0);
			float sh = cv_hash(sc);
			float glint = step(0.982, sh) * (0.5 + 0.5 * sin(TIME * 1.5 + sh * 50.0 + dot(cover_eye, vec3(4.0))));
			emis += vec3(0.7, 0.8, 1.0) * glint * sk * near_k * 0.9 * spark * (1.0 + cover_light.z * 4.0);
		}
		emis *= 1.0 - sk * 0.85;          // what was under the snow (embers, veins) is buried
	}
	// --- crimson dew: the blood moon's mark, on everything and pooling red in the hollows; moss glows faintly ---
	float bl = c.c.r;
	if (bl > 0.01) {
		float bk = smoothstep(0.05, 0.6, bl + (n1 - 0.5) * 0.3);
		cv_alb = mix(cv_alb, cv_alb * vec3(1.6, 0.35, 0.35) + vec3(0.03, 0.0, 0.0), bk * 0.75);
		rough = mix(rough, 0.3, bk * 0.5);
		float moss = smoothstep(0.62, 0.85, n2) * smoothstep(0.3, 0.8, cue + up * 0.3);
		emis += vec3(0.6, 0.02, 0.04) * moss * bk * 0.12 * (0.6 + 0.4 * sin(TIME * 0.8 + n1 * 9.0));
		float pool = smoothstep(0.0, 0.1, cue - 0.5 + bl * 0.3 + (n1 - 0.5) * 0.2) * flat_k;
		cv_alb = mix(cv_alb, vec3(0.09, 0.004, 0.008), pool * bk * 0.8);
		rough = mix(rough, 0.05, pool * bk);
	}
	// --- the luminous rime: the aurora's sparkling frost, the ghosts' pale patterns, the wisps' spores, star dust ---
	float gw = c.c.b;
	if (gw > 0.01) {
		float hue = c.d.r;
		vec3 gc = cover_glow_col(hue, xz);
		float ghost_k = smoothstep(0.15, 0.25, hue) * (1.0 - smoothstep(0.35, 0.45, hue));
		float spore_k = smoothstep(0.35, 0.45, hue);
		// rime ferns (aurora, ghosts): curling lines; spores and star dust: points
		vec2 q = xz * 1.1 + vec2(cv_noise(pq * 0.4), cv_noise(pq * 0.4 + 7.0)) * (1.5 + ghost_k * 2.0) + (vec2(cv_noise(pq * 4.3), cv_noise(pq * 4.3 + 6.0)) - 0.5) * 0.4;      // (frost grows jagged and in lengths: smooth closed loops read as neon wire)
		float fern = (1.0 - smoothstep(0.0, 0.026, abs(cv_noise(q) - 0.5))) * smoothstep(0.3, 0.6, cv_noise(pq * 0.9 + 23.0));
		float mat = smoothstep(0.6, 0.85, cv_noise(pq * 2.7 + 5.0) * 0.6 + cv_noise(pq * 9.0) * 0.4);      // crystal mats between the fronds
		float tw = near_k * cv_dots(pq, 26.0, 0.07, 0.25) * (0.5 + 0.5 * sin(TIME * 2.3 + n2 * 40.0));
		float dots = cv_dots(pq, 9.0, 0.07 + gw * 0.08, 0.2) * near_k;
		float pat = mix(clamp(max(fern * 0.8, mat * 0.5) * (0.45 + 0.55 * up) + tw * 0.8, 0.0, 1.0), dots, spore_k * 0.8);
		float reach = smoothstep(0.05, 0.6, gw + (nb - 0.5) * 0.4);
		cv_alb = mix(cv_alb, cv_alb + gc * 0.08, reach * 0.6);
		float pulse = 0.7 + 0.3 * sin(TIME * (1.0 + spore_k * 2.0) + n1 * 14.0);
		emis += gc * pat * reach * gw * pulse * 0.45;
		emis += gc * reach * gw * 0.02;
	}
}

// Vertex lift of the ground under deep snow, metres (only with cover_q.x, High): lying snow is ~0.3 m at its deepest; a trodden way
// is pressed down to half. None on a built site (its floors stand 4 cm over the land: the ground came up through them), in a room or
// under a roof.
float cover_lift(vec3 wp, vec3 gn) {
	if (cover_q.x < 0.5 || cover_on.x < 0.5) {
		return 0.0;
	}
	vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	float snow = cv_tile(uv, 0.0).r * smoothstep(0.35, 0.8, gn.y) * smoothstep(0.05, 0.45, textureLod(cover_land, uv, 0.0).g);
	if (snow <= 0.01 || cover_sheltered(wp, -1000.0)) {
		return 0.0;
	}
	snow *= 1.0 - smoothstep(0.8, 1.0, cover_roofed(wp));      // (a roof, not a tree's crown: 0.8 at most)
	float d = smoothstep(0.2, 1.0, snow) * 0.3 * (0.8 + 0.4 * cv_noise(wp.xz * 0.5));
	return d * (1.0 - 0.6 * cover_trail(wp.xz));
}

// Leaves, blades and foliage cards. `up` 0..1: how much this part faces the sky (a card's free end, a leaf's upper side); it takes the snow
// and the ash. alpha_k: multiply the card's alpha by it (burnt and eaten foliage thins out).
void cover_foliage(Cover c, vec3 wp, float up, inout vec3 cv_alb, inout float alpha_k, inout vec3 emis, inout float rough) {
	if (!cover_any()) {
		return;
	}
	vec2 xz = wp.xz;
	float n1 = cv_noise(wp.xz * 2.1 + wp.y * 1.7);
	float n2 = cv_noise(wp.xz * 7.0 - wp.y * 3.0);
	float lum = dot(cv_alb, vec3(0.299, 0.587, 0.114));
	float drain = c.d.b;
	cv_alb = mix(cv_alb, vec3(lum) * vec3(0.6, 0.6, 0.65), drain * 0.85);
	float vd = c.c.g;
	if (vd > 0.01) {
		float dead = smoothstep(0.35, 0.75, vd + (n1 - 0.5) * 0.5);
		cv_alb = mix(cv_alb, vec3(lum) * vec3(0.5, 0.45, 0.55), dead * 0.85);
		emis += vec3(0.4, 0.06, 0.9) * dead * step(0.9, n2) * vd * 0.4;
	}
	float strip = c.c.a;
	if (strip > 0.01) {
		float sk = smoothstep(0.1, 0.8, strip + (n1 - 0.5) * 0.4);
		cv_alb = mix(cv_alb, vec3(lum) * vec3(1.3, 1.0, 0.55), sk * 0.8);
		alpha_k *= 1.0 - sk * 0.8;
	}
	float ch = c.b.r;
	if (ch > 0.01) {
		float brown = smoothstep(0.05, 0.4, ch);
		cv_alb = mix(cv_alb, vec3(lum) * vec3(1.4, 0.95, 0.5), brown * 0.75);
		float blk = smoothstep(0.35, 0.8, ch + (n1 - 0.5) * 0.3);
		cv_alb = mix(cv_alb, vec3(0.018, 0.015, 0.013), blk);
		alpha_k *= 1.0 - blk * 0.6;
		emis += vec3(1.0, 0.3, 0.05) * blk * smoothstep(0.1, 0.6, c.b.g) * step(0.86, n2) * 1.6;
	}
	float du = c.b.b;
	cv_alb = mix(cv_alb, vec3(0.3, 0.2, 0.1), smoothstep(0.1, 0.8, du) * up * 0.6);
	float ash = c.a.b;
	cv_alb = mix(cv_alb, vec3(0.15, 0.14, 0.13), smoothstep(0.05, 0.7, ash) * (0.3 + 0.7 * up) * 0.85);
	float wet = c.a.g;
	cv_alb *= 1.0 - smoothstep(0.05, 0.5, wet) * 0.28;
	rough = mix(rough, 0.35, smoothstep(0.05, 0.5, wet));
	float ice = c.a.a;
	if (ice > 0.01) {
		float rim = smoothstep(0.2, 0.9, ice) * (0.35 + 0.65 * smoothstep(0.4, 0.75, n2));
		vec3 rime_c = mix(vec3(0.6, 0.68, 0.78), vec3(0.12, 0.1, 0.15), smoothstep(0.2, 0.7, drain));
		cv_alb = mix(cv_alb, rime_c, rim * 0.35);
		rough = mix(rough, 0.2, rim);
	}
	float snow = c.a.r;
	if (snow > 0.01) {
		float sk = smoothstep(0.45, 0.65, snow * 1.5 * (0.25 + 0.75 * up) + (n1 - 0.5) * 0.45);
		cv_alb = mix(cv_alb, vec3(0.7, 0.75, 0.86), sk);
		rough = mix(rough, 0.6, sk);
		emis *= 1.0 - sk;
	}
	float bl = c.c.r;
	if (bl > 0.01) {
		cv_alb = mix(cv_alb, cv_alb * vec3(1.5, 0.35, 0.35), smoothstep(0.1, 0.7, bl) * 0.6);
		float dew = step(0.88, n2) * bl;
		cv_alb = mix(cv_alb, vec3(0.25, 0.01, 0.02), dew * 0.7);
		rough = mix(rough, 0.15, dew);
	}
	float gw = c.c.b;
	if (gw > 0.01) {
		vec3 gc = cover_glow_col(c.d.r, xz);
		float sp = cv_dots(wp.xz + vec2(wp.y * 0.7), 14.0, 0.1 + gw * 0.08, 0.25);
		emis += gc * (sp * 0.6 + 0.04) * gw * (0.7 + 0.3 * sin(TIME * 1.7 + n1 * 12.0));
	}
}

// Vertex offset (world metres) for a grass blade or foliage card at world point wp; w 0..1 its free end (0 at the root).
// Snow bows it and lies it down, rain bends it a little, a gale or a funnel's track lays it flat along the wind in streaks.
vec3 cover_bend(vec3 wp, float w, vec2 wind_d) {
	if (w <= 0.001 || (cover_on.x < 0.5 && cover_on.w < 0.5)) {
		return vec3(0.0);
	}
	if (distance(wp, cover_eye) > 70.0) {
		return vec3(0.0);
	}
	// (vertex work on every blade: only the two tiles it needs, no shelter test)
	vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec3(0.0);
	}
	vec4 ta = cover_on.x > 0.5 ? cv_tile(uv, 0.0) : vec4(0.0);
	float fl = cover_on.w > 0.5 ? cv_tile(uv, 3.0).a : 0.0;
	float snow = ta.r;
	float wet = ta.g;
	vec3 off = vec3(0.0, -1.0, 0.0) * w * (smoothstep(0.1, 0.9, snow) * 0.28 + smoothstep(0.2, 0.8, wet) * 0.07);
	if (fl > 0.01) {
		float streak = smoothstep(0.3, 0.7, cv_noise(vec2(dot(wp.xz, vec2(-wind_d.y, wind_d.x)) * 0.35, dot(wp.xz, wind_d) * 0.04)) + fl * 0.6 - 0.3);
		off += (vec3(wind_d.x, 0.0, wind_d.y) * 0.5 + vec3(0.0, -0.35, 0.0)) * w * fl * streak;
	}
	return off;
}

// People and their gear: snow on the shoulders and hoods while it falls or lies, cloth darkening in the rain, ash dusting. wn the world normal.
void cover_character(Cover c, vec3 wp, vec3 wn, float porous, inout vec3 cv_alb, inout float rough, inout vec3 emis) {
	vec4 fall = cover_fall;
	if (!cover_any() && fall.x + fall.y + fall.z < 0.01) {
		return;
	}
	if (fall.x + fall.y + fall.z + fall.w > 0.01) {
		// nothing falls on who stands under a roof, a stall's awning, in a room or under the land, wherever the eye is
		vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
		fall *= cover_sheltered(wp, c.gy > -999.0 ? c.gy : cover_ground_y(uv)) ? 0.0 : 1.0 - cover_roofed(wp);
	}
	float n1 = cv_noise(wp.xz * 9.0 + wp.y * 7.0);
	float up = clamp(wn.y, 0.0, 1.0);
	float wet = max(fall.y * 0.9, c.a.g * 0.6);
	cv_alb *= 1.0 - smoothstep(0.05, 0.6, wet) * mix(0.15, 0.45, porous);
	rough = mix(rough, 0.3, smoothstep(0.05, 0.6, wet) * porous);
	float ash = max(fall.z, c.a.b * 0.6);
	cv_alb = mix(cv_alb, vec3(0.16, 0.15, 0.14), smoothstep(0.1, 0.8, ash) * smoothstep(0.3, 0.8, up) * 0.7);
	float du = max(fall.w * 0.7, c.b.b * 0.5);
	cv_alb = mix(cv_alb, vec3(0.4, 0.32, 0.2), smoothstep(0.1, 0.8, du) * smoothstep(0.2, 0.8, up) * 0.5);
	float ice = c.a.a;
	cv_alb = mix(cv_alb, vec3(0.6, 0.66, 0.76), smoothstep(0.4, 1.0, ice) * smoothstep(0.6, 0.8, n1) * 0.4);
	float snow = max(fall.x, c.a.r * 0.7);
	if (snow > 0.01) {
		float sk = smoothstep(0.55, 0.8, up + snow * 0.25 + (n1 - 0.5) * 0.25) * smoothstep(0.05, 0.6, snow);
		cv_alb = mix(cv_alb, vec3(0.74, 0.79, 0.9), sk);
		rough = mix(rough, 0.65, sk);
		emis *= 1.0 - sk;
	}
	float bl = c.c.r;
	cv_alb = mix(cv_alb, cv_alb * vec3(1.4, 0.5, 0.5), smoothstep(0.1, 0.8, bl) * 0.4);
}
// Open water (the fen, the mere, the rivers, the lake). thick: the water's depth along the view (0 at the shore). The surface rises in a
// flood (cover_water_rise, vertex), freezes from the shore in a hard frost and takes the snow on its ice, carries a grey film of ash and
// floating leaves, runs red under a blood moon, and glints with spores and star rime.
float cover_water_rise(vec3 wp) {
	if (cover_on.x < 0.5) {
		return 0.0;
	}
	vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return smoothstep(0.55, 0.95, cv_tile(uv, 0.0).g) * 0.38;
}

void cover_water(Cover c, vec3 wp, float thick, inout vec3 cv_alb, inout vec3 emis, inout float alpha, inout float rough, inout vec3 n) {
	if (!cover_any()) {
		return;
	}
	vec2 xz = wp.xz;
	float n1 = cv_noise(xz * 0.9);
	float n2 = cv_noise(xz * 4.3 + 3.0);
	float shore = 1.0 - smoothstep(0.1, 2.2, thick);
	// ice: from the shore outward as the frost deepens
	float ice = c.a.a;
	float ik = smoothstep(0.0, 0.12, ice * 1.3 - 0.35 + shore * 0.5 + (n1 - 0.5) * 0.35) * smoothstep(0.02, 0.15, ice);   // 2 Dec (TB15): shore ice only where the cover holds ice; without this every bank in rain drew an opaque white ice band
	if (ik > 0.001) {
		float icr = 1.0 - smoothstep(0.0, 0.025, abs(cv_noise(xz * 1.7) - 0.5));
		vec3 ice_c = mix(vec3(0.16, 0.22, 0.28), vec3(0.42, 0.5, 0.58), n2 * 0.5 + shore * 0.4) + icr * 0.25;
		ice_c = mix(ice_c, vec3(0.08, 0.07, 0.1), smoothstep(0.2, 0.7, c.d.b));
		cv_alb = mix(cv_alb, ice_c, ik);
		rough = mix(rough, 0.14, ik);
		alpha = mix(alpha, 1.0, ik);
		emis *= 1.0 - ik * 0.85;
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), ik * 0.9));
		float sk = smoothstep(0.2, 0.6, c.a.r * 1.4 + (n1 - 0.5) * 0.4) * ik;
		cv_alb = mix(cv_alb, vec3(0.74, 0.79, 0.9), sk);
		rough = mix(rough, 0.6, sk);
	}
	// a grey film of ash, and leaves afloat
	float ash = smoothstep(0.1, 0.7, c.a.b + (n1 - 0.5) * 0.4) * (1.0 - ik);
	cv_alb = mix(cv_alb, vec3(0.2, 0.19, 0.19), ash * 0.85);
	rough = mix(rough, 0.8, ash);
	emis *= 1.0 - ash * 0.7;
	alpha = mix(alpha, 1.0, ash * 0.8);
	float lit = c.b.a * cv_dots(xz, 3.0, 0.14, 0.22) * (1.0 - ik);
	cv_alb = mix(cv_alb, vec3(0.3, 0.13, 0.04), lit);
	alpha = mix(alpha, 1.0, lit);
	// blood
	float bl = smoothstep(0.1, 0.8, c.c.r);
	cv_alb = mix(cv_alb, vec3(0.12, 0.005, 0.01), bl * 0.7);
	emis = mix(emis, emis * vec3(1.4, 0.25, 0.25), bl * 0.8);
	// spores and star rime afloat
	float gw = c.c.b;
	if (gw > 0.01) {
		float sp = cv_dots(xz + vec2(TIME * 0.05), 6.0, 0.06, 0.2);
		emis += cover_glow_col(c.d.r, xz) * sp * gw * 0.5;
	}
	// a lightning flash in the water
	emis += vec3(0.5, 0.58, 0.75) * cover_light.z * 0.15 * (1.0 - ik);
}
#endif
