// The body is solid to the cloth (Luke, 26 Nov: "No clipping, only the body moving the robe"). The LAST step of the cloth, per drawn
// vertex: after the skinning (springs, wind, rain, RobeCover, ClothCollide all done), every vertex of a cloth mesh is pushed out of
// the body's capsules (core/anim/cloth_body.gd writes them each drawn frame, in the model's space: thighs, knees, shins, boots,
// pelvis, torso, arms, hands, neck, head), each capsule grown by the garment's own thickness (push_pad). A vertex inside is put on
// the capsule's surface along the capsule's radius: cloth pressed against a leg wraps it and outlines it, never cuts through. The
// push is a smooth maximum (iq's polynomial smax, width cap_b.w): no crease where the contact starts, and the drawn surface is
// continuous as a leg comes and goes. The normal leans toward the capsule's radius as far as the vertex was pushed (on its own
// side: the coat is double-sided). core/anim/cloth_body.gd push() is this function on the CPU (the review's clipping check).
uniform vec4 cap_a[24];            // xyz: one end (model space), w: the capsule's radius (the body's)
uniform vec4 cap_b[24];            // xyz: the other end, w: the softness of the contact (m; negative: a leg's capsule)
uniform int cap_n = 0;
// the simulated skirt keeps this much more off a limb (m): the capsules are fitted to the trousers' inner surface and the knee's
// wrap stood out of them through the coat (round 11; ClothBody.ROBE_WRAP on the CPU)
const float ROBE_WRAP = 0.025;
// (28 Nov; Luke: "small transparent triangles that sometimes pop up on the dress"): the clearance above folded a few triangles of
// the coat's thin shell inside out over the thighs in a WALK (the dark pits; none with no push, nearly none at -0.02). A sprint's
// thigh needs all of it (at -0.02 it came through the skirt's front). So the coat's clearance follows his pace: RobeSim sets
// `robe_wrap_k` (0 standing and walking, 1 from a run), and every other garment keeps the default.
// (9 Dec) At -0.02 the legs came through the coat in a stop, a landing, a crouch, a death (the trousers and the boots' cuffs
// stand up to 3.7 cm out of their capsules): the walk's clearance is now per capsule, `cap_ww` (ClothBody writes it: 0.012 off
// the thighs, ROBE_WRAP below the knee).
uniform float cap_ww[24];
uniform float robe_wrap_k = 1.0;
instance uniform float push_pad = -1.0;     // the garment's thickness over the body (m); below 0: not pushed (the body's own garments)

// `pw` scales the push (1: all of it; the coat's rows next to the belt take less: robe_sim.gdshaderinc robe_push_weight).
// `deep_out` 1 (the coat, robe_deep_out): a vertex inside a leg leaves it along the cloth's own outward normal (round 11 did this
// deep inside only: a sprint's thigh raised into the coat's hips stood out through it as a block; round 12 everywhere: the radial
// push parted the fronts round a leg; the coat's normal faces away from the legs, so it goes over the limb, never to its far
// side), and keeps ROBE_WRAP more off it.
// `layer` (the coat, robe_layer): the vertex's depth off the simulated surface, kept off a leg too (the outer front stays outside the
// inner one where both are pushed); robe_embed clamps it to -0.015..0.05 and takes the covered inner front ROBE_UNDER_PUSH deeper.
// `out_n`: which way is out of a leg for this vertex (the coat: its surface's outward normal, robe_embed; else its own normal).
// `lim` (the coat, robe_embed): the most the vertex moves (m), all capsules together.
void cloth_push(inout vec3 v, inout vec3 n, inout vec3 tg, inout vec3 bn, float pw, float deep_out, float layer, vec3 out_n, float lim) {
	if (push_pad < 0.0 || cap_n <= 0 || pw <= 0.0) {
		return;
	}
	vec3 p = v;
	vec3 nacc = vec3(0.0);
	float wacc = 0.0;
	for (int it = 0; it < 3; it++) {           // three rounds: a fold caught between two capsules (the thighs, an arm on the chest)
		bool touched = false;                   // a round that reached no capsule leaves p as it was: the next would reach none either (same output, ~2/3 of the loop off an untouched vertex)
		for (int i = 0; i < cap_n; i++) {
			vec3 a = cap_a[i].xyz;
			vec3 ab = cap_b[i].xyz - a;
			float leg = cap_b[i].w < 0.0 ? deep_out : 0.0;     // (the coat's deep push and wrap are for the legs only)
			float r = cap_a[i].w + push_pad + leg * (mix(cap_ww[i], ROBE_WRAP, robe_wrap_k) + clamp(layer, -0.05, 0.05));
			float k = abs(cap_b[i].w);
			float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
			vec3 c = a + ab * t;
			vec3 d = p - c;
			float l = length(d);
			if (l >= r + k) {
				continue;
			}
			float h = max(k - abs(l - r), 0.0) / k;
			vec3 q;
			vec3 dir;
			if (leg > 0.0) {
				// the simulated coat leaves a leg along its own surface's outward normal, always (round 12): marched to where the
				// ray p + n t leaves the capsule (its side or its round end), then the smooth contact. Pushed radially, each vertex
				// went to its own side of the limb: over a knee or a shin under the coat's front the two wrapped fronts, their
				// trims and lining parted round it (the split at the centre line, the leg through it) and the triangles between
				// neighbours pushed different ways tore into shards. Along the surface's normal neighbours move together: the
				// cloth tents over the leg, always outward (the legs are inside the robe)
				float tn = 0.0;
				for (int j = 0; j < 6; j++) {
					vec3 qq = p + out_n * tn;
					vec3 cq = a + ab * clamp(dot(qq - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
					float dq = length(qq - cq);
					if (dq >= r) {
						break;
					}
					tn += r - dq + 0.002;
				}
				tn = min(tn, r + k);                    // (a normal grazing the limb's side: no further than across it)
				q = p + out_n * (tn + (l < r ? k * 0.25 : h * h * k * 0.25));
				dir = out_n;
			} else {
				// deep inside (nearer the axis than DEEP of the radius) the push fades out smoothly: pushing a vertex there to the
				// far side tore the cloth across the limb, and a hard cut at that depth tore it between neighbours either side of
				// it (a vertex just outside it moved centimetres, one just inside not at all); ClothBody.DEEP / DEEP_FADE
				float fade = smoothstep(0.15 * cap_a[i].w, 0.45 * cap_a[i].w, l);
				if (fade <= 0.0) {
					continue;
				}
				dir = l > 1e-5 ? d / l : n;
				float nr = max(l, r) + h * h * k * 0.25;
				q = c + dir * mix(l, nr, fade);
			}
			touched = true;
			float nl = length(q - c);
			p = q;
			float w = clamp((nl - l) / k, 0.0, 1.0);
			nacc += dir * w;
			wacc = max(wacc, w);
		}
		if (!touched) {
			break;
		}
	}
	float ml = length(p - v);
	if (ml > lim) {
		p = v + (p - v) * (lim / ml);
		wacc *= lim / ml;
	}
	v = mix(v, p, pw);
	wacc *= pw;
	if (wacc > 0.0 && dot(nacc, nacc) > 1e-8) {
		vec3 rn = normalize(nacc);
		rn *= sign(dot(rn, n) + 1e-4);              // on the normal's own side (the inner face of a double-sided cloth faces in)
		vec3 nn = normalize(mix(n, rn, 0.75 * wacc));
		float s = sign(dot(cross(n, tg), bn) + 1e-6);
		tg = normalize(tg - nn * dot(tg, nn));
		bn = cross(nn, tg) * s;
		n = nn;
	}
}
