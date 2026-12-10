// The robe drawn on its cloth simulation (core/anim/robe_sim.gd). Every coat vertex below the waist was embedded once in the
// simulation's grid: CUSTOM0 = (u: columns round him, row: from the ghost row above the waist down to the hem, blend: 0 the
// skinned torso .. 1 the grid), CUSTOM1 its rest position, CUSTOM2 its rest normal, CUSTOM3 its rest tangent (w: the binormal's
// sign); all in the skeleton's space at rest. Drawn: the grid's cubic B-spline surface at (u, row) as simulated, plus the vertex's
// own offset from the surface as cut, carried in the surface's frame (its folds, its thickness; a fold on the outside of a bend
// tighter than the cut's flattened as wool does, not stretched); normal and tangent turned with that frame. The grid lives in robe_tex (RGBA32F, robe_cols x 2 robe_rows: the particles as simulated in the skeleton's space,
// then the cut). Columns past an open row's edge (the front split below its top) are extended along the row's last step;
// rows at or above robe_closed wrap round. robe_sim.gd embed_weights() / embed_fast() are this function on the CPU (the review's twin).
const float ROBE_UNDER = 0.012;      // m: the inner front drawn at least this far behind the outer front's cloth where it is covered
// (9 Dec) ... and kept this much deeper than its own place in the body's push (the layer robe_embed returns): pushed off a leg onto
// the same radius as the outer front's shell (both 0 off their own surfaces) it came through the outer front's band and lining as
// dark and green shards by the trim (walk, sprint, crouch, the hit from behind; none with the push off)
const float ROBE_UNDER_PUSH = 0.025;
const float ROBE_BEND_KEEP = 0.35;    // the least share of its length a fold's cloth keeps under the body's push (robe_embed `lim`)
uniform sampler2D robe_tex : filter_nearest, repeat_disable;
uniform int robe_cols = 0;
uniform int robe_rows = 0;
uniform int robe_closed = 0;
instance uniform float robe_on = 0.0;

vec3 robe_fetch(int c, int r, int layer) {
	return texelFetch(robe_tex, ivec2(c, r + layer * robe_rows), 0).xyz;
}

vec3 robe_row(int c, int r, int layer) {
	if (c >= 0 && c < robe_cols) {
		return robe_fetch(c, r, layer);
	}
	if (r < robe_closed) {
		return robe_fetch((c % robe_cols + robe_cols) % robe_cols, r, layer);
	}
	if (c < 0) {
		vec3 e0 = robe_fetch(0, r, layer);
		return e0 + (e0 - robe_fetch(1, r, layer)) * float(-c);
	}
	vec3 e1 = robe_fetch(robe_cols - 1, r, layer);
	return e1 + (e1 - robe_fetch(robe_cols - 2, r, layer)) * float(c - robe_cols + 1);
}

vec3 robe_point(int c, int r, int layer) {
	if (r < 0) {
		return robe_row(c, 0, layer) * 2.0 - robe_row(c, 1, layer);
	}
	if (r > robe_rows - 1) {
		vec3 e = robe_row(c, robe_rows - 1, layer);
		return e + (e - robe_row(c, robe_rows - 2, layer)) * float(r - robe_rows + 1);
	}
	return robe_row(c, r, layer);
}

// the uniform cubic B-spline (C2: a one-particle kink is smoothed, not followed with a turned frame)
vec4 robe_w(float t) {
	float t2 = t * t;
	float t3 = t2 * t;
	float u = 1.0 - t;
	return vec4(u * u * u / 6.0, (3.0 * t3 - 6.0 * t2 + 4.0) / 6.0, (-3.0 * t3 + 3.0 * t2 + 3.0 * t + 1.0) / 6.0, t3 / 6.0);
}

vec4 robe_dw(float t) {
	float t2 = t * t;
	float u = 1.0 - t;
	return vec4(-u * u * 0.5, (3.0 * t2 - 4.0 * t) * 0.5, (-3.0 * t2 + 2.0 * t + 1.0) * 0.5, t2 * 0.5);
}

vec4 robe_ddw(float t) {
	return vec4(1.0 - t, 3.0 * t - 2.0, 1.0 - 3.0 * t, t);
}

// the surface of one layer at (u, row): its point, its frame (tangent along the row, binormal, normal) and its curvature along
// the row and down the column
void robe_surface(float u, float rr, int layer, out vec3 s, out mat3 f, out vec2 k) {
	int i = int(floor(u));
	int j = int(floor(rr));
	vec4 wu = robe_w(u - float(i));
	vec4 du = robe_dw(u - float(i));
	vec4 uu = robe_ddw(u - float(i));
	vec4 wv = robe_w(rr - float(j));
	vec4 dv = robe_dw(rr - float(j));
	vec4 vv = robe_ddw(rr - float(j));
	s = vec3(0.0);
	vec3 su = vec3(0.0);
	vec3 sv = vec3(0.0);
	vec3 suu = vec3(0.0);
	vec3 svv = vec3(0.0);
	for (int b = 0; b < 4; b++) {
		vec3 ru = vec3(0.0);
		vec3 rd = vec3(0.0);
		vec3 r2 = vec3(0.0);
		for (int a = 0; a < 4; a++) {
			vec3 p = robe_point(i - 1 + a, j - 1 + b, layer);
			ru += p * wu[a];
			rd += p * du[a];
			r2 += p * uu[a];
		}
		s += ru * wv[b];
		su += rd * wv[b];
		sv += ru * dv[b];
		suu += r2 * wv[b];
		svv += ru * vv[b];
	}
	vec3 t = normalize(su);
	vec3 n = normalize(cross(su, sv));
	f = mat3(t, cross(n, t), n);
	k = vec2(dot(suu, n) / max(dot(su, su), 1e-8), dot(svv, n) / max(dot(sv, sv), 1e-8));
}

// how much of its offset off the surface a vertex keeps where the surface bends tighter than as cut: a fold's crest on the
// outside of a bend would grow by (1 + k1 o) / (1 + k0 o); real wool flattens the fold there (robe_sim.gd flatten())
float robe_flatten(float o, vec2 k0, vec2 k1) {
	float g = 1.0;
	for (int d = 0; d < 2; d++) {
		float s = max(1.0 + k1[d] * o, 0.2) / max(1.0 + k0[d] * o, 0.2);
		g = min(g, 1.0 / s);
	}
	return g;
}

// Returns the drawn vertex's depth off the cloth's surface (m, + outside), and `sn` the surface's outward normal there (the
// vertex's own normal off the skirt): the body's push keeps a vertex's layer and lifts it out of a leg along `sn` (round 11: where
// the fronts overlap the outer front lies ~5 cm over the inner; pushed onto one surface over a thigh they z-fought). The surface
// frame's third axis (du x drow) points in, toward him.
float robe_embed(inout vec3 v, inout vec3 n, inout vec3 tg, inout vec3 bn, vec4 c0, vec4 c1, vec4 c2, vec4 c3, out vec3 sn,
		out float lim) {
	sn = n;
	lim = 1.0;
	if (robe_on < 0.5 || robe_cols <= 0 || c0.z <= 0.0) {
		return 0.0;
	}
	vec3 s0;
	vec3 s1;
	mat3 f0;
	mat3 f1;
	vec2 k0;
	vec2 k1;
	robe_surface(c0.x, c0.y, 1, s0, f0, k0);
	robe_surface(c0.x, c0.y, 0, s1, f1, k1);
	mat3 rot = f1 * transpose(f0);
	vec3 o = transpose(f0) * (c1.xyz - s0);
	o.z *= robe_flatten(o.z, k0, k1);
	vec3 p = s1 + f1 * o;
	float under = 0.0;
	if (c0.w > 32.0) {
		// (round 14) the inner front under the outer front: never nearer the eye than ROBE_UNDER behind the outer front's cloth
		// where that cloth covers it. Its place on the outer front as cut (c0.w - 64), moved along the outer row to where this
		// vertex now lies under it (the fronts slide over each other); past the outer front's edge nothing covers it.
		float u0 = c0.w - 64.0;
		vec3 sa;
		vec3 sb;
		vec3 so;
		mat3 fa;
		mat3 fo;
		vec2 ka;
		robe_surface(u0, c0.y, 0, sa, fa, ka);
		robe_surface(u0 + 0.25, c0.y, 0, sb, fa, ka);
		vec3 tu = (sb - sa) * 4.0;
		float un = u0 + clamp(dot(p - sa, tu) / max(dot(tu, tu), 1e-6), -2.0, 2.0);
		robe_surface(max(un, 0.0), c0.y, 0, so, fo, ka);
		vec3 dd = p - so;
		float depth = dot(dd, fo[2]);                  // (+ toward him)
		float lat = length(dd - fo[2] * depth);
		float cover = smoothstep(-0.2, 0.0, un) * (1.0 - smoothstep(0.04, 0.10, lat));
		p += fo[2] * (max(ROBE_UNDER - depth, 0.0) * cover);
		under = cover * ROBE_UNDER_PUSH;
	}
	vec3 rn = normalize(rot * c2.xyz);
	vec3 rt = normalize(rot * c3.xyz);
	float w = c0.z;
	v = mix(v, p, w);
	vec3 nn = normalize(mix(n, rn, w));
	vec3 nt = normalize(mix(tg, rt, w));
	nt = normalize(nt - nn * dot(nt, nn));
	n = nn;
	tg = nt;
	bn = cross(nn, nt) * (c3.w < 0.0 ? -1.0 : 1.0);
	sn = normalize(mix(sn, -f1[2], w));
	// (10 Dec, W1) how far the body's push may lift this vertex off its surface: an offset along the normal turns the cloth inside
	// out where it passes the centre of the surface's bend on its outer side (1 + k t < 0: a fold between the thighs, the cloth caught
	// between a folded leg's thigh and shin), and the push marched such folds 5-17 cm out (the torn, dark patches of a fall, a roll,
	// a kneel); kept to ROBE_BEND_KEEP of that, its own place off the surface counted
	for (int d = 0; d < 2; d++) {
		if (k1[d] < -1e-3) {
			lim = min(lim, (1.0 - ROBE_BEND_KEEP) / -k1[d] + o.z);
		}
	}
	lim = mix(1.0, max(lim, 0.0), w);
	return clamp(-o.z * w, -0.015, 0.05) - under * w;     // (the push's own clamp of a layer, then the inner front's depth under the outer)
}

// how much of the body's push (cloth_push.gdshaderinc) a coat vertex takes: all of it from just above the belt down (round 11: a
// sprint's thigh rises into the rows by the belt; the thighs' capsules now start low at rest and reach up only as a thigh rises),
// fading out over the waist's blend band above; every other garment all of it
float robe_push_weight(vec4 c0) {
	if (robe_on < 0.5 || c0.z <= 0.0) {
		return 1.0;
	}
	return smoothstep(-0.5, 0.3, c0.y);           // (round 11: the whole skirt and its blend band; from row 0.9 a raised thigh stood through)
}


// The coat (the simulated skirt and its skinned hips above the belt) leaves a leg along its own normal when deep inside it
// (cloth_push.gdshaderinc deep_out).
float robe_deep_out(vec4 c0) {
	return robe_on > 0.5 ? 1.0 : 0.0;
}
