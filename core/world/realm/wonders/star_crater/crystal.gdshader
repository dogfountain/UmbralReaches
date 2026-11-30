shader_type spatial;
// The Star-Fall Crater: crystal (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode cull_disabled, specular_disabled;      // (cull_back until 29 Nov: the shards' facets are open at their seams and the far meshes' LODs fold, so the sky showed through slivers of them; a crystal may show its inside)
uniform vec3 heart = vec3(0.0);
uniform vec3 moon = vec3(0.3, 0.75, 0.4);
uniform float strength = 1.0;
uniform float ripple = 0.0;
uniform float edge_field = 1.0;           // 0 on the far meshes (their LODs fold the fan points away)
uniform sampler2D crust_tex : source_color, repeat_enable, filter_linear_mipmap;    // the fused skirts, the fractures and the walking tops are stone-grained
varying vec3 wp;
varying float cr;
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cr = UV2.x;
}
void fragment() {
	float up = clamp(UV.x, 0.0, 1.0);
	float kind = UV.y;
	float e = mix(0.55, UV2.y, edge_field);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fk = h31(floor(wn * 6.0 + 0.5) + cr * 13.0);
	float dist = length(VERTEX);
	// walking tops are fused and rippled
	if (ripple > 0.5 && wn.y > 0.75) {
		vec3 bump = vec3(cos(wp.x * 3.1 + sin(wp.z * 1.7) * 1.6), 0.0, cos(wp.z * 2.9 + sin(wp.x * 1.3) * 1.6)) * 0.18;
		wn = normalize(wn + bump);
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	float ndv = clamp(dot(wn, vw), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	vec3 tl = heart - wp;
	float d = length(tl);
	vec3 L = tl / max(d, 0.001);
	float reach = 1.0 / (1.0 + d * d * 0.003);
	float pulse = 0.9 + 0.1 * sin(TIME * 0.9 - d * 0.12);
	vec3 milk = mix(vec3(0.58, 0.86, 1.0), vec3(0.82, 0.7, 1.0), cr);
	vec3 tint = mix(vec3(0.16, 0.48, 1.0), vec3(0.5, 0.26, 1.0), cr);
	vec3 deep = tint * 0.2;
	float m = 1.0 - smoothstep(0.0, 0.38, up);
	m *= m * mix(1.0, 0.55, ripple);
	float core = smoothstep(0.02, 0.4, e);
	float px = max(fwidth(e), 1e-4);
	// a fine line where faces meet: a pixel or two wide, gone with distance and on a face seen edge-on (where the
	// whole face would fall inside two pixels of its edge)
	float line = (1.0 - smoothstep(px * 0.7, px * 2.0, e)) * (1.0 - smoothstep(14.0, 45.0, dist)) * (1.0 - smoothstep(0.03, 0.1, px));
	float band = 1.0 - smoothstep(0.0, 0.22, e);
	float lam = max(dot(wn, L), 0.0);
	vec3 R = reflect(-vw, wn);
	float gs = max(dot(R, L), 0.0);
	float gm = max(dot(R, normalize(moon)), 0.0);
	// (AgX lifts the low end a long way: 0.03 already reads as a mid blue, so the clear glass sits near 0.01 and
	// only the root, the edges and the glints climb towards 1)
	// the body lit from within: the crystal's own colour, every facet its own value, darkest in the thick middle
	// of a face (AgX lifts the low end a long way: 0.05 already reads as a clear mid blue)
	vec3 em = tint * (0.045 + 0.07 * fk) * mix(1.45, 0.55, smoothstep(0.0, 0.9, e)) * mix(0.85, 1.4, fres) * mix(1.0, 1.9, (1.0 - up) * (1.0 - up));
	em += milk * (m * (0.3 + 0.25 * fk) * mix(0.8, 1.15, core) + 0.006 * mix(1.0, 0.6, core));
	em += milk * (band * (0.02 + 0.1 * m) + line * (0.2 + 0.35 * fk)) * (0.6 + 0.4 * (1.0 - up));
	em += milk * fres * 0.025;
	em += vec3(1.0, 0.86, 0.66) * lam * reach * (0.025 + 0.07 * fk);
	// the star in a facet: the facet warms as it turns to it (its mirrored image, the star being close and large,
	// was a soft white blob on the glass); the moon, far and small, is a crisp image with a little sheen
	em += vec3(1.0, 0.86, 0.66) * pow(gs, 24.0) * reach * 0.07;
	em += vec3(0.7, 0.78, 1.0) * (pow(gm, 2400.0) * 2.0 + pow(gm, 160.0) * 0.08);
	// from afar the facets merge: the cluster reads as luminous glass, not black
	float far = smoothstep(18.0, 60.0, dist);
	em += far * (tint * (0.04 + 0.05 * fk) + milk * m * 0.12);
	em += milk * smoothstep(0.88, 1.0, up) * 0.14;
	if (kind > 0.75) {
		// a fracture: glass gone frosted at its broken face; a walking top is dark fused glass with flow lines frozen
		// in it, the star's image broken up in its ripples
		em = deep * (0.12 + 0.14 * fk) + milk * (0.012 + 0.016 * fk + 0.3 * m) * mix(1.0, 0.7, core) + milk * band * 0.025;
		em += vec3(1.0, 0.86, 0.66) * (lam * reach * 0.015 + pow(gs, 10.0) * reach * 0.06);
		if (ripple > 0.5) {
			// fused glass: dark bands where it flowed and set, paler ones between, a few cracks lit cold from inside
			float flow = sin((wp.x * 0.8 + wp.z * 0.6) * 4.0 + 1.8 * sin(wp.z * 1.1) + 1.5 * sin(wp.x * 0.7));
			float band = smoothstep(-0.2, 0.9, flow);
			em = mix(em * 0.55, em * 1.25 + milk * 0.025, band);
			em += milk * smoothstep(0.86, 1.0, flow) * 0.06;
			// a crack or two: the borders between a few big cells, only those of the cells picked to have split
			vec2 cq = wp.xz * 0.32 + 3.1;
			vec2 ci = floor(cq);
			float d1 = 9.0; float d2 = 9.0; vec2 id1 = vec2(0.0); vec2 id2 = vec2(0.0);
			for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
				vec2 g = vec2(float(x), float(y));
				vec2 o = fract(sin(vec2(dot(ci + g, vec2(127.1, 311.7)), dot(ci + g, vec2(269.5, 183.3)))) * 43758.5453);
				float dd = length(g + o - fract(cq));
				if (dd < d1) { d2 = d1; id2 = id1; d1 = dd; id1 = ci + g; } else if (dd < d2) { d2 = dd; id2 = ci + g; }
			}
			float pick = fract(sin(dot(id1 + id2, vec2(41.3, 17.9))) * 43758.5453);
			float crack = (1.0 - smoothstep(0.0, 0.012, d2 - d1)) * step(0.62, pick);
			float halo = (1.0 - smoothstep(0.0, 0.06, d2 - d1)) * step(0.62, pick);
			em = mix(em, vec3(0.4, 0.62, 1.0) * 0.7, crack * 0.8) + vec3(0.04, 0.07, 0.14) * halo;
		}
	} else if (kind > 0.25) {
		// the fused skirt round a root: dark glass, the root's light bleeding into it
		em = deep * (0.15 + 0.15 * fk) + milk * pow(1.0 - up, 2.5) * 0.28 + vec3(1.0, 0.9, 0.75) * pow(gs, 24.0) * reach * 0.07;
	}
	ALBEDO = deep * 0.3;
	ROUGHNESS = 0.2;
	// the sky in the facets, faint; a walking top keeps a little of it in its ripples (its form)
	SPECULAR = kind > 0.75 ? (ripple > 0.5 ? 0.18 : 0.02) : 0.12;
	if (kind > 0.75 && ripple > 0.5) {
		ALBEDO = deep * 0.12;
		ROUGHNESS = 0.14;
	}
	if (kind > 0.25) {
		// not the clear body: fused glass, frost and walking tops take the stone's grain (triplanar), in albedo and in how much of the light shows
		vec3 aw = abs(wn);
		aw /= (aw.x + aw.y + aw.z);
		vec3 tx = texture(crust_tex, wp.zy * 0.35).rgb * aw.x + texture(crust_tex, wp.xz * 0.35).rgb * aw.y + texture(crust_tex, wp.xy * 0.35).rgb * aw.z;
		float lum = dot(tx, vec3(0.333));
		ALBEDO = mix(ALBEDO, tx * vec3(0.42, 0.5, 0.58) * (kind > 0.75 ? 0.5 : 0.35), 0.75);
		ROUGHNESS = mix(ROUGHNESS, 0.7, 0.5);
		em *= 0.7 + 0.7 * lum;
	}
	EMISSION = em * pulse * strength;
}
