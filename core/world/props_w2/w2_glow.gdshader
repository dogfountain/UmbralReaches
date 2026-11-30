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
instance uniform float lit : hint_range(0.0, 1.0) = 1.0;

varying vec3 l_pos;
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
	v_seed = h1(floor(w_org * 3.0)) * 40.0;
	// the rain on it: falling now, or still lying where it stands (the cover's water), read once per lamp
	v_wet = cover_any() ? clamp(max(cover_fall.y, cover_at(w_org).a.g * 2.0), 0.0, 1.0) : 0.0;
}

void fragment() {
	float f = 1.0 + flick * (0.18 * sin(TIME * 7.3 + v_seed) + 0.11 * sin(TIME * 13.1 + v_seed * 1.7) + 0.07 * sin(TIME * 2.3 + v_seed * 0.3));
	vec3 c = floor(l_pos * 22.0);
	float m = mix(1.0, 0.65 + 0.7 * h1(c), grain);
	ALBEDO = glass_col;
	ROUGHNESS = mix(0.18, 0.08, v_wet);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = glow_col * energy * lit * f * m;
}
