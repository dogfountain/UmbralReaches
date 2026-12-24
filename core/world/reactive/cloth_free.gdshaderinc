// HOW THE WORLD'S CLOTH ANSWERS THE WIND: banners, awnings, washing, tents, hides, scarecrows' coats, flags on poles. All of them are drawn
// with the one cloth material (west_marches_kit.gd "cloth"; cover_materials.gd gives its shader COVER_CLOTH), and which vertex may move, how
// far and in what manner is in the vertex colour's alpha, laid there as the model is first read (cloth_free.gd): 1 = sewn, tied or folded (a
// sack, a book: the great part of it), less = code 1..255 counted down from 1: two bits the manner, six bits how free it is.
//   0 AIR   hangs in the open from its top edge: it leans down the wind, shivers, rolls with the gusts
//   1 WALL  hangs against a wall (a MultiMesh of its own, its +z off the wall): along the wall it streams, off it it lifts and slaps, into it never
//   2 ROOF  a taut skin over a frame (an awning, a tent's back): it only ever lifts off the frame
//   3 FLAG  a flag held by its edge at x 0, its node turned down the wind (sway.gd): a wave runs out along it; in still air it droops
// Everything runs on the gusts' own travel (wx_clock, wx_swing: they never jump as the wind changes), so a banner and the tree beside it take
// the same gust. Offsets depend on the place alone, never on NORMAL, so a cloth's two faces and its hem stay together and the depth prepass agrees.
// Under a roof near the camera or below ground the air barely stirs. A few sines a cloth vertex; nothing for a sewn one.
#ifndef UMBRAL_CLOTH_FREE_INC
#define UMBRAL_CLOTH_FREE_INC
#include "res://core/weather/wind.gdshaderinc"

global uniform vec4 air_blast;        // centre xyz, the front's radius now (core/weather/air_push.gd)
global uniform float air_blast_k;

// how much of the wind reaches `wp`
float cloth_air(vec3 wp) {
	vec2 uv = (wp.xz - cover_rect.xy) * cover_rect.zw;
	float gy = (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) ? cover_ground_y(uv) : -1000.0;
	// (69.5 and over: no land is laid yet, the blank map reads as 70 m, and every cloth in the world would hang as if buried)
	float k = gy > -9.5 && gy < 69.5 ? smoothstep(gy - 4.0, gy - 2.0, wp.y) : 1.0;
	return cover_sheltered(wp, -1000.0) ? 0.0 : k;
}

// The world offset of a cloth vertex at `wp` (`lp` in its mesh, `xf` its model matrix), and its normal `n` turned with the cloth.
vec3 cloth_free(vec3 wp, vec3 lp, mat4 xf, float a, inout vec3 n) {
	float code = floor((1.0 - a) * 255.0 + 0.5);
	float how = floor(code / 64.0);
	float q = (code - how * 64.0) / 62.0;
	if (q <= 0.0) {
		return vec3(0.0);
	}
	float f = q * q;
	vec2 d = wx_dir();
	float air = cloth_air(wp);
	float s = max(wind_strength * air, 0.03);
	float tg = wx_clock(TIME);
	float ts = wx_swing() * mix(0.25, 1.0, air);
	float along = dot(wp.xz, d);
	float own = flora_keep(floor(xf[3].xz * 2.0)) * 6.2832;
	float gust = 0.6 + 0.4 * sin((along - tg) * 0.21);                      // the trees' own gust
	float roll = sin((along - tg) * 0.85 + wp.y * 1.4 + own);               // a shorter one that runs down through the cloth
	float shiver = sin(ts * 2.3 + wp.y * 5.0 + along * 3.1 + own) * 0.6 + sin(ts * 3.7 + wp.y * 8.3 - along * 4.7 + own * 2.0) * 0.4;
	float push = s * s * gust + 0.08 * s;
	float sh = (0.02 + 0.13 * s * (0.4 + wind_turbulence)) * shiver;
	vec3 down = vec3(d.x, 0.0, d.y);
	vec3 side = vec3(-d.y, 0.0, d.x);
	vec3 off;
	if (how < 0.5) {
		off = (down * (push * 0.85 + 0.14 * s * roll) + side * sh) * f;
		off.y += dot(off, off) * 0.45 + f * 0.05 * s * roll;
	} else if (how < 1.5) {
		vec3 o = normalize(xf[2].xyz);
		float into = dot(down, o);
		vec3 t = down - o * into;
		off = (t * (push * 0.6 + 0.1 * s * roll) + o * (max(into, 0.0) * push * 0.8 + (0.015 + 0.3 * s * s + 0.06 * s) * (0.5 + 0.5 * roll) + sh * 0.4 + 0.4 * abs(sh))) * f;
		off.y += dot(off, off) * 0.45;
	} else if (how < 2.5) {
		off = vec3(0.0, f * 0.15 * (s * s * gust * 0.7 + 0.35 * s * (0.5 + 0.5 * roll) + 0.12 * s * s * (0.5 + 0.5 * shiver)), 0.0);
	} else {
		// (lp.x metres out from the pole: the node carries no scale)
		vec3 x = normalize(xf[0].xyz);
		vec3 z = normalize(xf[2].xyz);
		float e = abs(lp.x);
		float hang = mix(1.05, 0.06, smoothstep(0.12, 0.7, s * (0.75 + 0.4 * gust)));      // how far it droops (radians)
		float ph = e * 5.2 - ts * 1.15 + lp.y * 1.1 + own;
		float w1 = min(e, 0.8) * (0.09 + 0.12 * s);
		float slope = w1 * 5.2 * cos(ph) + w1 * 0.45 * 9.4 * cos(ph * 1.8 + 1.3);
		off = x * (cos(hang) - 1.0) * e + z * (w1 * sin(ph) + w1 * 0.45 * sin(ph * 1.8 + 1.3) + sh * 0.25 * min(e, 1.0));
		off.y -= sin(hang) * e;
		n = normalize(n - x * slope * (dot(n, z) < 0.0 ? -1.0 : 1.0) * 0.8);
	}
	if (air_blast_k > 0.001 && how < 1.5) {
		vec3 r = wp - air_blast.xyz;                                         // a Nova's front throws the hem out
		float dist = length(r);
		off += r / max(dist, 0.3) * air_blast_k * f * 0.6 * (1.0 - smoothstep(air_blast.w * 0.8, air_blast.w * 1.5 + 0.5, dist));
	}
	if (how < 1.5) {
		n = normalize(n + vec3(0.0, 1.0, 0.0) * dot(off, n) * 1.4 - (down * roll + side * shiver) * q * 0.12 * s);
	}
	return off;
}
#endif
