// THE WAVE-2 MODELS' LIGHT PARTS: lit window panes, lantern glass, a flame's core, the summit's runes and orb, a forge's
// coals. The lighting code drives each instance: `lit` 0 (dark glass, a cold pane) .. 1 (burning), set per MeshInstance3D with
// set_instance_shader_parameter (a lantern the wanderer kindles, a window whose room goes to bed). `flick` > 0 makes it breathe
// like a flame behind it (its own phase from where it stands, so a row of lanterns never pulses together). Dark glass keeps
// a faint sheen of the sky (it is still glass); the rain beads it (the shared cover's rain, core/weather/surface_cover.gdshaderinc: glossier).
shader_type spatial;
// cull_disabled: the wave-2 models are open pieces with doubleSided glTF materials; culled, each was a hole from behind (27 Nov)
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec3 glow_col : source_color = vec3(1.0, 0.56, 0.22);
uniform float energy = 3.0;
uniform vec3 glass_col : source_color = vec3(0.08, 0.06, 0.05);
uniform float flick : hint_range(0.0, 1.0) = 0.25;
uniform float grain : hint_range(0.0, 1.0) = 0.35;        // the mottle of old glass, of coals, of a rune's cut
uniform float panes = 0.0;    // > 0: a lit window's leaded lights, this many per metre across (1 Dec: a window was one flat orange slab):
                              // dark cames, each pane its own warmth and tint, grime low in each, a faint uneven room behind
instance uniform float lit : hint_range(0.0, 1.0) = 1.0;

varying vec3 l_pos;
varying vec3 l_nrm;
varying float v_wet;
varying flat float v_seed;     // the lamp's flicker phase, 0..40, once per lamp (30 Nov, LL-63)

// (30 Nov, LL-63: was fract(sin(dot(p, ...)) * 43758.5453): on world positions far from the origin the sine's argument lost its
// precision and neighbouring lamps could share a phase. The sin-free Hoskins hash, as the ground and the flora use.)
float h1(vec3 p) {
	vec3 q = fract(p * 0.1031);
	q += dot(q, q.zyx + 31.32);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	vec3 w_org = MODEL_MATRIX[3].xyz;
	l_pos = VERTEX;
	l_nrm = NORMAL;
	v_seed = h1(floor(w_org * 3.0)) * 40.0;
	// the rain on it: falling now, or still lying where it stands (the cover's water), read once per lamp
	v_wet = cover_any() ? clamp(max(cover_fall.y, cover_at(w_org).a.g * 2.0), 0.0, 1.0) : 0.0;
}

void fragment() {
	float f = 1.0 + flick * (0.18 * sin(TIME * 7.3 + v_seed) + 0.11 * sin(TIME * 13.1 + v_seed * 1.7) + 0.07 * sin(TIME * 2.3 + v_seed * 0.3));
	vec3 c = floor(l_pos * 22.0);
	float m = mix(1.0, 0.65 + 0.7 * h1(c), grain);
	vec3 tint = vec3(1.0);
	if (panes > 0.0) {
		vec3 an = abs(l_nrm);
		vec2 q = an.x > an.y && an.x > an.z ? l_pos.yz : (an.y > an.z ? l_pos.xz : l_pos.xy);
		vec2 pc = q * vec2(panes, panes * 0.72);
		vec2 cell = floor(pc);
		vec2 fq = fract(pc);
		vec2 w2 = fwidth(pc);
		float came = 1.0 - smoothstep(0.06, 0.06 + 1.5 * max(w2.x, w2.y), min(min(fq.x, 1.0 - fq.x), min(fq.y, 1.0 - fq.y)));
		came *= 1.0 - smoothstep(0.3, 0.8, max(w2.x, w2.y));
		float hp = h1(vec3(cell, 3.0));
		tint = mix(vec3(1.0, 0.86, 0.72), vec3(1.0, 1.04, 1.1), h1(vec3(cell, 9.0)));
		float grime = (1.0 - smoothstep(0.0, 0.55, fq.y)) * 0.25 + 0.25 * h1(floor(vec3(q.x * 30.0, q.y * 3.0, 1.0)));
		float room = 0.7 + 0.3 * sin(q.x * 3.1 + v_seed) * sin(q.y * 2.3 + v_seed * 0.7);
		m = mix((0.6 + 0.4 * hp) * room * (1.0 - grime), 0.03, came);
	}
	ALBEDO = glass_col;
	ROUGHNESS = mix(0.18, 0.08, v_wet);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = glow_col * tint * energy * lit * f * m;
}
