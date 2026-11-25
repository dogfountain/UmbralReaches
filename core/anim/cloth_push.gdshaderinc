// The body is solid to the cloth (Luke, 26 Nov: "No clipping, only the body moving the robe"). The LAST step of the cloth, per drawn
// vertex: after the skinning (springs, wind, rain, RobeCover, ClothCollide all done), every vertex of a cloth mesh is pushed out of
// the body's capsules (core/anim/cloth_body.gd writes them each drawn frame, in the model's space: thighs, knees, shins, boots,
// pelvis, torso, arms, hands, neck, head), each capsule grown by the garment's own thickness (push_pad). A vertex inside is put on
// the capsule's surface along the capsule's radius: cloth pressed against a leg wraps it and outlines it, never cuts through. The
// push is a smooth maximum (iq's polynomial smax, width cap_b.w): no crease where the contact starts, and the drawn surface is
// continuous as a leg comes and goes. The normal leans toward the capsule's radius as far as the vertex was pushed (on its own
// side: the coat is double-sided). core/anim/cloth_body.gd push() is this function on the CPU (the review's clipping check).
uniform vec4 cap_a[24];            // xyz: one end (model space), w: the capsule's radius (the body's)
uniform vec4 cap_b[24];            // xyz: the other end, w: the softness of the contact (m)
uniform int cap_n = 0;
instance uniform float push_pad = -1.0;     // the garment's thickness over the body (m); below 0: not pushed (the body's own garments)

// `pw` scales the push (1: all of it; the coat's rows next to the belt take less: robe_sim.gdshaderinc robe_push_weight)
void cloth_push(inout vec3 v, inout vec3 n, inout vec3 tg, inout vec3 bn, float pw) {
	if (push_pad < 0.0 || cap_n <= 0 || pw <= 0.0) {
		return;
	}
	vec3 p = v;
	vec3 nacc = vec3(0.0);
	float wacc = 0.0;
	for (int it = 0; it < 3; it++) {           // three rounds: a fold caught between two capsules (the thighs, an arm on the chest)
		for (int i = 0; i < cap_n; i++) {
			vec3 a = cap_a[i].xyz;
			vec3 ab = cap_b[i].xyz - a;
			float r = cap_a[i].w + push_pad;
			float k = cap_b[i].w;
			float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
			vec3 c = a + ab * t;
			vec3 d = p - c;
			float l = length(d);
			if (l >= r + k) {
				continue;
			}
			// deep inside (nearer the axis than DEEP of the radius) the push fades out smoothly: pushing a vertex there to the
			// far side tore the cloth across the limb, and a hard cut at that depth tore it between neighbours either side of it
			// (a vertex just outside it moved centimetres, one just inside not at all); ClothBody.DEEP / DEEP_FADE
			float fade = smoothstep(0.15 * cap_a[i].w, 0.45 * cap_a[i].w, l);
			if (fade <= 0.0) {
				continue;
			}
			vec3 dir = l > 1e-5 ? d / l : n;
			float h = max(k - abs(l - r), 0.0) / k;
			float nl = max(l, r) + h * h * k * 0.25;
			nl = mix(l, nl, fade);
			p = c + dir * nl;
			float w = clamp((nl - l) / k, 0.0, 1.0);
			nacc += dir * w;
			wacc = max(wacc, w);
		}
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
