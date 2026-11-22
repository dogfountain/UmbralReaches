// Lit glass, ONE look for every lit window and lamp pane in the Realm (lit_glass.gd; Luke, 22 Nov: "if there is a certain type of
// thing, it needs to be universal"). The map audit found Saltmarket's windows as flat orange cards: a plain emissive colour over
// the whole pane, no glazing. Here the pane is leaded: a diamond lattice of lead cames (world-space, so a scaled house keeps its
// quarries the same size), each quarry its own warmth (old glass), the hearth behind it breathing a little; dark glossy glass
// where the light is not, so a pane still reads as glass in the moonlight.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.28);
uniform float energy = 0.9;
uniform float pitch = 0.3;          // the lattice's diamond (m)
uniform float leaded = 1.0;         // 0: clear lamp glass (no cames)

varying vec3 wpos;
varying vec3 wnrm;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(wnrm);
	vec2 uv = n.x > n.z ? wpos.zy : wpos.xy;
	if (n.y > 0.7) {
		uv = wpos.xz;
	}
	vec2 q = vec2(uv.x + uv.y, uv.x - uv.y) / pitch;
	vec2 f = abs(fract(q) - 0.5);
	float came = smoothstep(0.41, 0.47, max(f.x, f.y)) * leaded;
	float quarry = mix(1.0, 0.72 + 0.56 * h21(floor(q)), leaded);
	float ph = h21(floor(wpos.xz * 0.5)) * 6.2832;                       // each house its own fire
	float hearth = 0.9 + 0.07 * sin(TIME * 2.1 + ph) + 0.04 * sin(TIME * 6.7 + ph * 1.7);
	ALBEDO = vec3(0.025, 0.022, 0.02);
	ROUGHNESS = mix(0.12, 0.7, came);
	SPECULAR = 0.6;
	EMISSION = glow * energy * quarry * hearth * (1.0 - came);
}
