shader_type spatial;
// The Star-Fall Crater: glass (moved out of crater_shaders.gd, 30 Nov: a .gdshader resource is one shader shared by every
// material that loads it, and the warm-up can name it by path; built from a code string it was a new Shader per material)
render_mode cull_back, specular_disabled;
uniform vec3 centre = vec3(0.0);
uniform vec3 heart = vec3(0.0);
uniform sampler2D crust_tex : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 wp;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 h22(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.5 + vnoise(p * 2.1) * 0.3 + vnoise(p * 4.3) * 0.2; }
// x: distance to the nearest cell point, y: gap to the second nearest (zero on a crack), zw: the cell id
vec4 vor(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 9.0; float d2 = 9.0; vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = h22(i + g);
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; id = i + g; } else if (d < d2) { d2 = d; }
	}
	return vec4(d1, d2 - d1, id);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = wp.xz;
	float rr = length(q - centre.xz);
	float edge = rr + (fbm(q * 0.31) - 0.5) * 3.0 + (vnoise(q * 1.7) - 0.5) * 1.0;   // (+-9 until 29 Nov: cut the rim itself, a lip in the air)
	// (1 Dec) the skirt lies flat on the salt from r 19.5: over r ~19-27 it breaks into flakes (a world-space noise against the
	// fade, cut at 0.5) so the glass gives out into the salt, never a line; past r ~27.5 nothing is drawn (the mesh drops under there)
	float fade = 1.0 - smoothstep(19.5, 25.5, edge);
	float flake = vnoise(q * 1.3) * 0.55 + vnoise(q * 4.1 + 3.0) * 0.45;
	ALPHA = clamp(fade * 2.0 - flake, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec4 big = vor(q * 0.17);
	vec4 mid = vor(q * 0.55 + 7.0);
	float plate = h21(big.zw);
	float crack = (1.0 - smoothstep(0.0, 0.05, big.y)) + 0.7 * (1.0 - smoothstep(0.0, 0.07, mid.y)) * smoothstep(0.1, 0.5, plate);
	crack = clamp(crack, 0.0, 1.0);
	// glass inside, crust (pale salt fused to a skin) out towards the edge
	float crust = smoothstep(10.5, 18.0, edge);
	vec3 deep = mix(vec3(0.015, 0.05, 0.075), vec3(0.04, 0.11, 0.15), plate);
	deep = mix(deep, vec3(0.05, 0.08, 0.17), h21(mid.zw) * 0.5);
	vec3 skin = mix(vec3(0.36, 0.42, 0.48), vec3(0.58, 0.64, 0.7), fbm(q * 0.8));
	skin *= 0.55 + 0.9 * dot(texture(crust_tex, q * 0.3).rgb, vec3(0.333));         // the crust is salt-grained stone, not a flat paint
	// the outer crust pales to the pans' own salt (white with a lilac cast, a soft grain) where it meets them (1 Dec)
	vec3 salt = vec3(0.74, 0.74, 0.8) * (0.88 + 0.24 * fbm(q * 1.9));
	skin = mix(skin, salt, smoothstep(16.0, 21.0, edge));
	ALBEDO = mix(deep, skin, crust);
	ROUGHNESS = mix(0.08, mix(0.62, 0.85, smoothstep(16.0, 21.0, edge)), crust) + 0.04 * vnoise(q * 3.0);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.3, crust);
	// the star lights the cracks from beneath: bright near the centre, dying out
	float lit = exp(-rr * 0.09) * (0.8 + 0.2 * sin(TIME * 1.2 - rr * 0.25));
	vec3 cyan = vec3(0.3, 0.72, 1.0);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(wn, vw), 0.0, 1.0), 4.0);
	vec3 em = cyan * crack * lit * 0.95 * (1.0 - crust * 0.8);
	em += vec3(0.04, 0.1, 0.2) * fres * (1.0 - crust);
	// the star mirrored in the glass, each plate tilted a hair so the image breaks at the cracks
	vec2 tilt = (h22(big.zw) - 0.5) * 0.05;
	vec3 pn = normalize(wn + vec3(tilt.x, 0.0, tilt.y));
	vec3 R = reflect(-vw, pn);
	float sr = max(dot(R, normalize(heart - wp)), 0.0);
	em += vec3(1.0, 0.86, 0.66) * (pow(sr, 900.0) * 2.4 + pow(sr, 40.0) * 0.16) * (1.0 - crust) * (1.0 - crack);
	// glints: small points of the star's light caught in the facets
	vec2 sp = floor(q * 3.2);
	vec2 so = fract(q * 3.2) - 0.5 - (h22(sp + 5.0) - 0.5) * 0.6;
	float dotm = 1.0 - smoothstep(0.02, 0.07, length(so));
	float tw = step(0.93, h21(sp)) * dotm * (0.5 + 0.5 * sin(TIME * 1.8 + h21(sp + 3.0) * 30.0));
	em += vec3(0.7, 0.9, 1.0) * tw * 2.4 * (1.0 - crust);
	EMISSION = em;
}
