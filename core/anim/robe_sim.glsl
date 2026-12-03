#[compute]
#version 450
// The robe's cloth step on the GPU (core/anim/robe_sim.gd hosts it; round 10, Luke: the solver under 0.3 ms of CPU a frame).
// One workgroup, one invocation per particle (COLS x ROWS); the particles live in shared memory for the frame's substeps.
// Per-particle stages (predict, drive and leash, tethers, collision with the body's capsules, the ground) run on every
// invocation at once; the constraints that join particles (edges, bends, buttons, the fronts' overlap) run colour by colour
// (no two constraints of one colour share a free particle: a Gauss-Seidel order, as the CPU solver it replaces), with a
// barrier between colours. Writes the particles as drawn this frame (between the last two steps, in the skeleton's space)
// into the image the cloth shaders read as robe_tex (core/anim/robe_sim.gdshaderinc). No readback.
// Every tunable is the host's (robe_sim.gd constants, sent in the frame buffer and the constraint header).

#define COLS 24
#define ROWS 12
#define N 288
#define MAXCOL 24
#define MAXC 20

layout(local_size_x = N, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict buffer State {
	vec4 x[N];       // world, as last solved
	vec4 xp[N];      // world, the substep before
	vec4 lp[N];      // the hips' rest frame: before the last step and after it (drawn between)
	vec4 lc[N];
} st;

layout(set = 0, binding = 1, std430) restrict readonly buffer Part {
	vec4 rest[N];    // the garment as cut (skeleton space at rest)
	vec4 prm[N];     // inverse mass, leash length, drive (1/s), the air's grip
	vec4 prm2[N];    // the tether's length down the column
	vec4 ride[N];    // the riding cut (the skeleton's space: the saddle carries it; the cut itself until he rides)
} pt;

layout(set = 0, binding = 2, std430) restrict readonly buffer Cons {
	ivec4 c[];       // [0] colours: edge, bend; button offset, count. [1 + k] colour k: edges start, end; bends start, end.
	                 // [1 + MAXCOL] closed rows, passes, final passes, first colliding row. Then the constraints.
} cn;

layout(set = 0, binding = 3, std430) restrict readonly buffer Frame {
	vec4 f[];
} fr;

layout(set = 0, binding = 4, rgba32f) uniform restrict writeonly image2D img;

// the frame buffer (vec4 index)
#define F_HF 0          // 4 substeps' hips (mat4)
#define F_RQ 16         // their turn (mat3 as 3 vec4)
#define F_HC 28         // their centre
#define F_CARRY 32      // the carried share of the frame's turn (quaternion)
#define F_PIVOT 33      // xyz, w: substeps
#define F_LIN 34        // xyz, w: mode (0 draw, 1 step, 2 reset)
#define F_VEL 35        // the hips' velocity, w: step (s)
#define F_WIND 36       // xyz, w: turbulence
#define F_MISC 37       // damp, heavy, calm, time
#define F_MISC2 38      // ground, draw fraction, debug flags, capsules
#define F_H1I 39        // world to the hips' rest frame (mat4)
#define F_DRAW 43       // the hips' rest frame to the skeleton's space as drawn (mat4)
#define F_H1 47         // the hips' rest frame to the world (mat4)
#define F_TUNE 51       // thick, mid thick, friction, wind gain | lift max, aero, compress, stretch limit | overlap, gravity, flap, open
#define F_CAP 54        // per capsule: a0 (w radius), b0 (w side), a1, b1
#define F_RIDE (F_CAP + MAXC * 4)   // x: the seat's weight (0 on foot .. 1 in the saddle), y: the drive toward the riding cut, zw: the croup's y, z
#define F_SX (F_RIDE + 1)           // 4 substeps' skeleton (mat4): what carries the riding cut
#define RIDE_LEE 0.7                // the share of his travel's own air the horse takes off the skirt while he rides

shared vec3 X[N];
shared float SW[N];
shared vec3 CA[MAXC];
shared vec3 CB[MAXC];
shared vec3 CV[MAXC];
shared float CR[MAXC];
shared float CS[MAXC];

#define SYNC memoryBarrierShared(); barrier()

mat4 fmat(int o) {
	return mat4(fr.f[o], fr.f[o + 1], fr.f[o + 2], fr.f[o + 3]);
}

vec3 qrot(vec4 q, vec3 v) {
	vec3 t = 2.0 * cross(q.xyz, v);
	return v + q.w * t + cross(q.xyz, t);
}

// Which way out of a capsule a point inside it goes (robe_sim.gd's rule, unchanged): straight out from the axis, unless that is
// toward his middle (legs keep the skirt outside, arms and hands inside: side -1 turns the rule round); then round the limb.
// The fronts' edge columns go over a leg, not round its side.
vec3 outdir(vec3 x, vec3 d, float l, float r, vec3 ab, float side, bool front, vec3 hc) {
	vec3 rad = vec3(x.x - hc.x, 0.0, x.z - hc.z) * side;
	float rl = length(rad);
	if (rl < 1e-5) {
		return l > 1e-6 ? d / l : vec3(0.0, 1.0, 0.0);
	}
	rad /= rl;
	vec3 n = l > 1e-6 ? d / l : rad;
	float need = (front && side > 0.0) ? 0.3 : -0.15;
	if (l > 0.3 * r && (dot(n, rad) > need || side < 0.0)) {
		return n;
	}
	vec3 ax = dot(ab, ab) > 1e-10 ? normalize(ab) : vec3(0.0, 1.0, 0.0);
	vec3 o = rad - ax * dot(rad, ax);
	if (dot(o, o) < 1e-6) {
		return n;
	}
	return normalize(o);
}

// Which way out of the horse's barrel or back (capsules along the horse under him, side 2), to its surface at radius `rr`: over its upper
// half straight out from its axis (the cloth lies on its back); under that only sideways, at its own height (the cloth hangs
// down its own flank: `flank` +1 the columns of his left half, -1 of his right, whichever side of the middle the particle is on:
// the fronts' edges lie past the middle and were sent down the wrong flanks, across each other; never lifted from below).
vec3 barrel_out(vec3 d, vec3 ab, float rr, float flank) {
	vec3 ax = dot(ab, ab) > 1e-10 ? normalize(ab) : vec3(0.0, 0.0, 1.0);
	vec3 lat = cross(ax, vec3(0.0, 1.0, 0.0));
	float ll = length(lat);
	lat = ll > 1e-4 ? lat / ll : vec3(1.0, 0.0, 0.0);
	float dx = dot(d, lat);
	if (d.y >= 0.0) {
		vec3 o = lat * dx + vec3(0.0, d.y, 0.0) + ax * dot(d, ax);
		return dot(o, o) > 1e-10 ? normalize(o) : vec3(0.0, 1.0, 0.0);
	}
	float out_x = sqrt(max(rr * rr - d.y * d.y, 1e-6));
	return (lat * (flank * out_x) + vec3(0.0, d.y, 0.0)) / rr;
}

// Which way out of a collider: a limb (side 1 a leg, -1 an arm or a hand), the horse's barrel or back (2), its neck, the
// saddle's cantle and pommel (3: straight out).
vec3 leave(float cs, vec3 x, vec3 d, float l, float rr, vec3 ab, bool front, vec3 hc, float flank) {
	if (cs > 2.5) {
		return l > 1e-6 ? d / l : vec3(0.0, 1.0, 0.0);
	}
	return cs > 1.5 ? barrel_out(d, ab, rr, flank) : outdir(x, d, l, rr, ab, cs, front, hc);
}

// A button (round 14): the edge particle of one front held to the place on the other front's cloth it lies on at rest (between
// two of its particles), no further than its length; it holds while they lie together and lets go as they are parted
// (hold: fully to h.x apart, gone at h.y). `last`: the length's last word (only a button that holds fully).
void button(int e, bool last) {
	ivec4 ca = cn.c[e];
	ivec4 cp = cn.c[e + 1];
	float tt = intBitsToFloat(ca.w);
	vec3 d = mix(X[ca.y], X[ca.z], tt) - X[ca.x];
	float l = length(d);
	float lim = intBitsToFloat(cp.x);
	if (l <= lim) {
		return;
	}
	float open = fr.f[F_TUNE + 2].w;                 // 0 his knees together (held firm: cp.w) .. 1 spread: its own hold
	float firm = intBitsToFloat(cp.w);
	float hold = 1.0 - smoothstep(mix(firm, intBitsToFloat(cp.y), open), mix(firm * 1.5, intBitsToFloat(cp.z), open), l);
	if (hold <= 0.0 || (last && hold < 0.999)) {
		return;
	}
	float wa = SW[ca.x];
	float wb = SW[ca.y] * (1.0 - tt);
	float wc = SW[ca.z] * tt;
	float ws = wa + wb * (1.0 - tt) + wc * tt;
	if (ws <= 0.0) {
		return;
	}
	float sc = (l - lim) / (l * ws) * hold;
	X[ca.x] += d * (sc * wa);
	X[ca.y] -= d * (sc * wb);
	X[ca.z] -= d * (sc * wc);
}

// The fronts' layers (round 14): where the inner (right) front lies under the outer, its edge columns stay `sep` under the outer
// front's cloth there (the place on the outer row at the same angle round him, between two of its particles; round 11 compared
// particle with particle 0.2 rad round: the layers swapped between them). `inner_only` (the last word, after the colliders): the
// inner front alone gives way (a hand that pressed the outer front in pressed it through the inner one: the band's edge was eaten).
void layers(int rr, vec3 hc, float sep, bool inner_only) {
	for (int j = COLS - 1; j >= COLS - 4; j--) {
		int ij = rr * COLS + j;
		for (int q = 0; q < 4; q++) {
			int i0 = rr * COLS + q;
			int i1 = i0 + 1;
			vec3 xj = X[ij] - hc;
			vec3 x0 = X[i0] - hc;
			vec3 x1 = X[i1] - hc;
			float a0 = atan(x0.x, x0.z);
			float da = atan(x1.x, x1.z) - a0;
			da = da - 6.28318531 * floor((da + 3.14159265) / 6.28318531);
			float dj = atan(xj.x, xj.z) - a0;
			dj = dj - 6.28318531 * floor((dj + 3.14159265) / 6.28318531);
			if (abs(da) < 1e-4) {
				continue;
			}
			float tq = dj / da;
			if (tq < 0.0 || tq > 1.0) {
				continue;
			}
			float rj = length(xj.xz);
			float r0 = length(x0.xz);
			float r1 = length(x1.xz);
			float over = rj - (mix(r0, r1, tq) - sep);
			if (over <= 0.0) {
				continue;
			}
			float wj = SW[ij];
			float w0 = inner_only ? 0.0 : SW[i0] * (1.0 - tq);
			float w1 = inner_only ? 0.0 : SW[i1] * tq;
			float ws = wj + w0 * (1.0 - tq) + w1 * tq;
			if (ws <= 0.0) {
				continue;
			}
			X[ij] -= vec3(xj.x, 0.0, xj.z) / max(rj, 1e-4) * (over * wj / ws);
			X[i0] += vec3(x0.x, 0.0, x0.z) / max(r0, 1e-4) * (over * w0 / ws);
			X[i1] += vec3(x1.x, 0.0, x1.z) / max(r1, 1e-4) * (over * w1 / ws);
		}
	}
}

void main() {
	int i = int(gl_LocalInvocationIndex);
	int r = i / COLS;
	int k = i % COLS;
	ivec4 hd = cn.c[0];
	ivec4 hx = cn.c[1 + MAXCOL];
	int closed = hx.x;
	int passes = hx.y;
	int finals = hx.z;
	int row0 = hx.w;
	int ns = int(fr.f[F_PIVOT].w);
	int mode = int(fr.f[F_LIN].w);
	vec4 m2 = fr.f[F_MISC2];
	int dbg = int(m2.z);
	int ncap = int(m2.w);
	vec4 rest = vec4(pt.rest[i].xyz, 1.0);
	// in the saddle the cloth's cut is the riding cut, carried by the skeleton (the saddle), from under the belt down
	float ride = fr.f[F_RIDE].x;
	float rw = ride * smoothstep(1.0, 3.5, float(r));
	vec4 rcut = vec4(pt.ride[i].xyz, 1.0);
	// behind him the cut lies on the croup, which the gait moves against the saddle (a gallop's beat drops it a hand): the cut's
	// back goes with it (Horse hands the croup's place each frame; zero in front of his hips)
	rcut.yz += fr.f[F_RIDE].zw * (1.0 - smoothstep(-0.36, -0.10, rcut.z));

	if (mode == 2) {                       // to the cut, on the hips as they are now (a teleport, a respawn, a stall)
		vec3 p = (fmat(F_H1) * rest).xyz;
		if (rw > 0.0) {
			p = mix(p, (fmat(F_SX) * rcut).xyz, rw);
		}
		vec4 l = rw > 0.0 ? fmat(F_H1I) * vec4(p, 1.0) : rest;      // (on foot the cut itself, to the bit)
		st.x[i] = vec4(p, 1.0);
		st.xp[i] = vec4(p, 1.0);
		st.lp[i] = l;
		st.lc[i] = l;
	} else if (mode == 1) {
		vec4 t0 = fr.f[F_TUNE];
		vec4 t1 = fr.f[F_TUNE + 1];
		vec4 t2 = fr.f[F_TUNE + 2];
		float THICK = t0.x;
		float MID_THICK = t0.y;
		float FRICTION = t0.z;
		float WIND_GAIN = t0.w;
		float LIFT_MAX = t1.x;
		float AERO = t1.y;
		float COMPRESS = t1.z;
		float STRETCH_LIM = t1.w;
		float OVERLAP_SEP = t2.x;
		float FLAP = t2.z;
		vec4 prm = pt.prm[i];
		float w = prm.x;
		float maxd = prm.y;
		float tlen = pt.prm2[i].x;
		vec4 misc = fr.f[F_MISC];
		float damp = misc.x;
		float heavy = misc.y;
		float calm = misc.z;
		float t = misc.w;
		float ground = m2.x;
		float h = fr.f[F_VEL].w;
		vec3 vel_h = fr.f[F_VEL].xyz;
		vec4 wind4 = fr.f[F_WIND];
		vec3 wind = wind4.xyz;
		float turb = wind4.w;
		float wn = length(wind);
		vec3 wdir = wn > 0.001 ? wind / wn : vec3(0.0);
		vec3 side = vec3(-wdir.z, 0.0, wdir.x);
		vec3 gacc = vec3(0.0, -t2.y, 0.0);
		st.lp[i] = st.lc[i];
		// the body's frame motion over this frame, a share carried (the rest the cloth answers by itself)
		vec3 xi = st.x[i].xyz;
		vec3 xpi = st.xp[i].xyz;
		if (w > 0.0) {
			vec3 pivot = fr.f[F_PIVOT].xyz;
			vec4 cq = fr.f[F_CARRY];
			vec3 lin = fr.f[F_LIN].xyz;
			xi = pivot + qrot(cq, xi - pivot) + lin;
			xpi = pivot + qrot(cq, xpi - pivot) + lin;
		}
		X[i] = xi;
		SW[i] = w;
		SYNC;
		// each particle's normal from its neighbours along the row and down the column (the air; its sign does not matter)
		int kl = k > 0 ? k - 1 : (r < closed ? COLS - 1 : k);
		int kr = k < COLS - 1 ? k + 1 : (r < closed ? 0 : k);
		int ru = r > 0 ? r - 1 : r;
		int rd = r < ROWS - 1 ? r + 1 : r;
		vec3 nrm = cross(X[r * COLS + kr] - X[r * COLS + kl], X[rd * COLS + k] - X[ru * COLS + k]);
		float nl = length(nrm);
		nrm = nl > 1e-6 ? nrm / nl : vec3(0.0);
		bool front = k < 2 || k > COLS - 3;        // (the front's columns go over a leg; widening this to the columns facing forward
		                                           // covered a sprint's knee but took the back's cloth forward: round 11)
		// the outer (left) front's overlapping columns keep the overlap's gap further off a limb than the inner front's (both rode
		// the same capsule surface over a thigh and z-fought: the interleaved strips the front showed, round 11)
		float outer = (k <= 2 && r >= closed) ? 1.0 : 0.0;
		float innerf = (k >= COLS - 3 && r >= closed) ? 1.0 : 0.0;     // (and the inner front's, under a hand or an arm: it presses in)
		SYNC;
		for (int s = 0; s < ns; s++) {
			float fs = float(s + 1) / float(ns);
			float fs0 = float(s) / float(ns);
			vec3 tg = (fmat(F_HF + s * 4) * rest).xyz;
			mat4 sxm = fmat(F_SX + s * 4);
			if (rw > 0.0) {
				tg = mix(tg, (sxm * rcut).xyz, rw);
			}
			mat3 rq = mat3(fr.f[F_RQ + s * 3].xyz, fr.f[F_RQ + s * 3 + 1].xyz, fr.f[F_RQ + s * 3 + 2].xyz);
			vec3 hc = fr.f[F_HC + s].xyz;
			t += h;
			if (wn > 0.5 && w > 0.0) {
				// THE WIND'S OWN SHAPE (28 Nov; Luke's goal: a shirt flying in the wind). The drive back to the cut is a spring of
				// stiffness drive / h: it held a full gale's push to a few centimetres (a standing gale moved the hem 2 cm in the
				// frames), and letting it go instead (the drive by the wind's square) shredded the skirt on a walk into a gale. So
				// the CUT ITSELF goes with the wind: the skirt's target leans downwind, more toward the hem and more on the lee
				// side (the windward side lies on the legs: the colliders see to that), swells and sinks as a slow billow runs down
				// the wind (about once a second), and ripples faster on top. The cloth is still driven to one whole shape, so it
				// cannot tear; its own dynamics and the flapping force below add the rest.
				float fl = clamp(tlen / 0.95, 0.0, 1.0);
				float wk = smoothstep(1.5, 16.0, wn);
				vec3 ro = tg - hc;
				ro.y = 0.0;
				float rl = length(ro);
				vec3 no = rl > 1e-4 ? ro / rl : vec3(0.0);
				float lee = 0.5 + 0.5 * dot(no, wdir);
				float ph = dot(tg, wdir) * 3.0 + fl * 2.5 - t * (4.5 + wn * 0.2);
				float bil = sin(ph) * 0.65 + sin(ph * 1.7 + dot(tg, side) * 4.0 + 0.8) * 0.35;
				float rp = dot(tg, wdir) * 8.0 + fl * 5.0 - t * (9.0 + wn * 0.5);
				float rip = sin(rp) * 0.6 + sin(rp * 1.9 + dot(tg, side) * 9.0) * 0.4;
				float lean = wk * pow(fl, 1.5) * (0.36 + 0.15 * bil) * (0.15 + 0.85 * lee);      // (the windward side hardly: pressed further into the legs it rode up a knee)
				tg += wdir * lean + vec3(0.0, lean * 0.15, 0.0) + no * (wk * fl * (0.25 + 0.75 * lee) * (0.3 + turb) * (0.07 * bil + 0.045 * rip));
			}
			if (i < ncap) {                    // the colliders this substep, swept between the drawn frames
				vec4 a0 = fr.f[F_CAP + i * 4];
				vec4 b0 = fr.f[F_CAP + i * 4 + 1];
				vec3 a1 = fr.f[F_CAP + i * 4 + 2].xyz;
				vec3 b1 = fr.f[F_CAP + i * 4 + 3].xyz;
				vec3 a = mix(a0.xyz, a1, fs);
				CA[i] = a;
				CB[i] = mix(b0.xyz, b1, fs);
				CV[i] = a - mix(a0.xyz, a1, fs0);
				CR[i] = a0.w;
				CS[i] = b0.w;
			}
			// predict: gravity, the air on each panel's face (the wind's travelling gusts and flutter), the cloth's own damping;
			// then the drive toward the cut and the leash (never further from it than its row allows)
			if (w == 0.0) {
				xpi = X[i];
				X[i] = tg;
			} else {
				vec3 x = X[i];
				vec3 v = (x - xpi) / h;
				v = vel_h + (v - vel_h) * damp;
				vec3 wv = vec3(0.0);
				if (wn > 0.01) {
					float ph = dot(x, wdir) * 4.2 - t * (2.0 + wn * 0.55);
					float gust = 1.0 + 0.3 * sin(ph) + 0.18 * sin(ph * 2.3 + x.y * 5.0 + 1.3);
					wv = wind * gust + side * (wn * turb * 0.9 * sin(ph * 1.7 + x.y * 9.0 + t * 11.0))
						+ vec3(0.0, 1.0, 0.0) * (wn * turb * 0.45 * sin(ph * 2.9 - x.y * 7.0 + t * 15.0))
						+ wdir * (wn * turb * 0.35 * sin(t * 13.0 + x.y * 11.0));
				}
				// (in the saddle the horse and his own legs break the air of the travel: a gallop's 13 m/s got "through" his thigh at
				// the lee face of the cloth over it and blew the flanks' cloth 5-10 cm out and up, over the bag at his hip; on foot
				// the term is as it was)
				vec3 rel = wv * WIND_GAIN - (v - vel_h * (RIDE_LEE * ride));
				vec3 af = nrm * (dot(rel, nrm) * AERO * heavy * prm.w);
				if (wn > 0.5) {
					// THE FLUTTER (W30, 1 Dec: "as if wind is constantly shaking it"). A force at w rad/s moves a panel a / w^2: the
					// old FLAP * wind^2 force moved the hem ~1 mm in a storm's 4-5 m/s. So the flutter is set as the shake it gives a
					// panel (FLAP m at the hem in a strong wind, growing from a breeze) and thrown as that times w^2: ripples running
					// down the panels and downwind, 2.5 Hz in a breeze to 5 Hz in a gale, the hem the most, in patches.
					float hk = clamp(tlen / 0.95, 0.0, 1.0);
					float wq = smoothstep(1.0, 4.0, wn) * (0.65 + 0.35 * smoothstep(5.0, 18.0, wn));
					float om = 6.2832 * (2.5 + 2.5 * smoothstep(4.0, 18.0, wn));
					float fp = tg.y * 7.0 - dot(tg, wdir) * 6.0 + t * om;
					float fp2 = tg.y * 11.0 - dot(tg, side) * 8.0 + t * om * 1.6 + 1.1;
					float pz = 0.6 + 0.4 * sin(t * 1.9 + dot(tg, side) * 3.0 + tg.y * 2.0);
					float amp = FLAP * wq * (0.6 + 0.5 * turb) * pow(hk, 1.3) * pz * mix(1.0, heavy, 0.5) * prm.w;
					af += nrm * (amp * om * om * (0.7 * sin(fp) + 0.3 * 2.56 * sin(fp2)));
				}
				af.y = min(af.y, LIFT_MAX);
				v += (gacc + af) * h;
				xpi = x;
				x = x + v * h;
				x = mix(x, tg, 1.0 - exp(-prm.z * calm * mix(1.0, fr.f[F_RIDE].y, ride) * h));
				vec3 d = x - tg;
				if (dot(d, d) > maxd * maxd) {
					x = tg + normalize(d) * maxd;
				}
				X[i] = x;
			}
			SYNC;
			for (int it = 0; it <= passes; it++) {
				bool last = it == passes;      // (after the passes: the colliders once more, then the length's last word)
				if (!last) {
					// the edges at their cut length (hard; a compression pushed back softly)
					for (int col = 0; col < hd.x; col++) {
						ivec4 cr = cn.c[1 + col];
						for (int e = cr.x + i; e < cr.y; e += N) {
							ivec4 ed = cn.c[e];
							float wa = SW[ed.x];
							float wb = SW[ed.y];
							vec3 d = X[ed.y] - X[ed.x];
							float l = length(d);
							if (l >= 1e-7) {
								float c = l - intBitsToFloat(ed.z);
								if (c < 0.0) {
									c *= COMPRESS * (1.0 - ride);      // (in the saddle the rows bunch: no push back)
								}
								float sc = c / (l * (wa + wb));
								if (wa > 0.0) {
									X[ed.x] += d * (sc * wa);
								}
								if (wb > 0.0) {
									X[ed.y] -= d * (sc * wb);
								}
							}
						}
						SYNC;
					}
					// the buttons: a row's two one after the other (the outer front's edge, then the inner front's: each
					// moves particles of both fronts), a row an invocation
					for (int b2 = 0; b2 < 2; b2++) {
						if (i * 2 + b2 < hd.w && (dbg & 64) == 0) {
							button(hd.z + (i * 2 + b2) * 2, false);
						}
						SYNC;
					}
					// the fronts' layers (one invocation a row)
					if (i < ROWS - closed && (dbg & 32) == 0) {
						layers(closed + i, hc, OVERLAP_SEP, false);
					}
					SYNC;
					// bend: the curvature along each row and down each column held toward the cut's, turned by the hips (first
					// pass only)
					if (it == 0 && (dbg & 2) == 0) {
						for (int col = 0; col < hd.y; col++) {
							ivec4 cr = cn.c[1 + col];
							for (int e = cr.z + i * 2; e < cr.w; e += N * 2) {
								ivec4 tb = cn.c[e];
								ivec4 tk = cn.c[e + 1];
								vec3 kk = vec3(intBitsToFloat(tk.x), intBitsToFloat(tk.y), intBitsToFloat(tk.z));
								vec3 want = rq * kk;
								if (ride > 0.0) {              // (the riding cut's own curvature, turned with the saddle)
									want = mix(want, mat3(sxm) * (pt.ride[tb.x].xyz + pt.ride[tb.z].xyz - 2.0 * pt.ride[tb.y].xyz),
										ride * smoothstep(1.0, 3.5, float(tb.y / COLS)));
								}
								vec3 err = (X[tb.x] + X[tb.z] - X[tb.y] * 2.0 - want) * (intBitsToFloat(tb.w) * mix(0.7, 1.0, calm));      // (a little softer in a wind: it ripples)
								if (SW[tb.x] > 0.0) {
									X[tb.x] -= err * SW[tb.x];
								}
								if (SW[tb.z] > 0.0) {
									X[tb.z] -= err * SW[tb.z];
								}
								if (SW[tb.y] > 0.0) {
									X[tb.y] += err * (2.0 * SW[tb.y]);
								}
							}
							SYNC;
						}
					}
					if ((dbg & 4) == 0 && r >= 2) {   // tethers: no further from the waist than down its own column
						vec3 a = X[COLS + k];
						vec3 d = X[i] - a;
						float l = length(d);
						if (l > tlen) {
							X[i] = a + d * (tlen / l);
						}
					}
					SYNC;
				}
				if ((dbg & 1) == 0) {
					// every free particle out of the body's capsules, with friction (a leg carries the cloth it touches)
					if (w > 0.0 && r >= row0) {
						for (int c = 0; c < ncap; c++) {
							vec3 x = X[i];
							vec3 a = CA[c];
							vec3 ab = CB[c] - a;
							float tt = clamp(dot(x - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
							vec3 p = a + ab * tt;
							vec3 d = x - p;
							float l = length(d);
							float rr = CR[c] + THICK + (CS[c] < 0.0 ? innerf : outer) * OVERLAP_SEP;
							if (l >= rr) {
								continue;
							}
							vec3 n = leave(CS[c], x, d, l, rr, ab, front, hc, k < COLS / 2 ? 1.0 : -1.0);
							x = p + n * rr;
							vec3 rel = (x - xpi) - CV[c];
							x -= (rel - n * dot(rel, n)) * FRICTION;
							X[i] = x;
						}
					}
					SYNC;
					// and every row's and column's edge midpoint (a knee between two particles meets the cloth)
					for (int col = 0; col < hd.x; col++) {
						ivec4 cr = cn.c[1 + col];
						for (int e = cr.x + i; e < cr.y; e += N) {
							ivec4 ed = cn.c[e];
							if ((ed.w & 1) == 0) {
								continue;
							}
							float wa = SW[ed.x];
							float wb = SW[ed.y];
							float ws = wa + wb;
							bool fe = (ed.x % COLS) < 2 || (ed.x % COLS) > COLS - 3;
							float eo = 0.5 * (float((ed.x % COLS) <= 2 && ed.x / COLS >= closed) + float((ed.y % COLS) <= 2 && ed.y / COLS >= closed));
							for (int c = 0; c < ncap; c++) {
								vec3 m = (X[ed.x] + X[ed.y]) * 0.5;
								vec3 a = CA[c];
								vec3 ab = CB[c] - a;
								float tt = clamp(dot(m - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
								vec3 d = m - (a + ab * tt);
								float l = length(d);
								float rr = CR[c] + MID_THICK + eo * OVERLAP_SEP * step(0.0, CS[c]);
								if (l >= rr) {
									continue;
								}
								vec3 n = leave(CS[c], m, d, l, rr, ab, fe, hc, (ed.x % COLS) < COLS / 2 ? 1.0 : -1.0);
								vec3 push = (a + ab * tt) + n * rr - m;
								if (dot(push, push) > 0.0016) {     // at most 4 cm a pass: the next pass and substep finish it
									push = normalize(push) * 0.04;
								}
								X[ed.x] += push * (2.0 * wa / ws);
								X[ed.y] += push * (2.0 * wb / ws);
							}
						}
						SYNC;
					}
					if (w > 0.0 && X[i].y < ground) {
						X[i].y = ground;
					}
					SYNC;
				}
			}
			// the leash once more: whatever pushed it, no particle ends a substep further from the cut than its row allows
			if ((dbg & 16) == 0 && w > 0.0) {
				vec3 d = X[i] - tg;
				float md = maxd * 1.3;
				if (dot(d, d) > md * md) {
					X[i] = tg + normalize(d) * md;
				}
			}
			SYNC;
			// last, the length: no edge longer than its cut by more than STRETCH_LIM (where a leg asks more cloth than the cut
			// has, the cloth keeps its length and the GPU push wraps the wool round the leg as drawn)
			for (int fp = 0; fp < finals; fp++) {
				for (int col = 0; col < hd.x; col++) {
					ivec4 cr = cn.c[1 + col];
					for (int e = cr.x + i; e < cr.y; e += N) {
						ivec4 ed = cn.c[e];
						vec3 d = X[ed.y] - X[ed.x];
						float l = length(d);
						float lim = intBitsToFloat(ed.z) * (1.0 + STRETCH_LIM);
						if (l > lim) {
							float wa = SW[ed.x];
							float wb = SW[ed.y];
							float sc = (l - lim) / (l * (wa + wb));
							if (wa > 0.0) {
								X[ed.x] += d * (sc * wa);
							}
							if (wb > 0.0) {
								X[ed.y] -= d * (sc * wb);
							}
						}
					}
					SYNC;
				}
				// a button that holds fully keeps its fronts together in the last word too
				for (int b2 = 0; b2 < 2; b2++) {
					if (i * 2 + b2 < hd.w && (dbg & 64) == 0) {
						button(hd.z + (i * 2 + b2) * 2, true);
					}
					SYNC;
				}
				if (i < ROWS - closed && (dbg & 32) == 0) {
					layers(closed + i, fr.f[F_HC + ns - 1].xyz, OVERLAP_SEP, true);
				}
				SYNC;
				if ((dbg & 4) == 0 && r >= 2) {
					vec3 a = X[COLS + k];
					vec3 d = X[i] - a;
					float l = length(d);
					if (l > tlen) {
						X[i] = a + d * (tlen / l);
					}
				}
				SYNC;
			}
		}
		st.x[i] = vec4(X[i], 1.0);
		st.xp[i] = vec4(xpi, 1.0);
		st.lc[i] = fmat(F_H1I) * vec4(X[i], 1.0);
	}
	// the particles as drawn this frame: between the last two steps (the hips' frame), into the skeleton's space
	float al = m2.y;
	vec3 lp = st.lp[i].xyz;
	vec3 lc = st.lc[i].xyz;
	vec3 p = (fmat(F_DRAW) * vec4(mix(lp, lc, al), 1.0)).xyz;
	imageStore(img, ivec2(k, r), vec4(p, 1.0));
}
