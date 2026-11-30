// THE WAVE-2 MODELS' LANTERN GLASS: old amber glass, seen through to the flame behind it (the waystone lanterns, the Chain
// Span's and the Salt Ship's lamps). Lit (`lit`, per MeshInstance3D or per MultiMeshInstance3D: a
// MultiMesh's lamps share it; the shader reads no custom colour) it carries the flame's warmth
// in its mottle and brightest where it faces you (the light through two panes); dark it is a sooted pane with a sheen. Rain beads
// it (the shared cover's rain, core/weather/surface_cover.gdshaderinc: glossier).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec3 glow_col : source_color = vec3(1.0, 0.5, 0.18);
uniform float energy = 1.2;
uniform vec3 glass_col : source_color = vec3(0.35, 0.2, 0.08);
uniform float flick : hint_range(0.0, 1.0) = 0.3;
uniform float alpha_k : hint_range(0.0, 1.0) = 0.5;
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
	float f = 1.0 + flick * (0.2 * sin(TIME * 7.3 + v_seed) + 0.12 * sin(TIME * 12.7 + v_seed * 1.7));
	float m = 0.7 + 0.6 * h1(floor(l_pos * 60.0));
	float face = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = glass_col;
	ALPHA = mix(alpha_k, 0.9, 1.0 - face);
	ROUGHNESS = mix(0.2, 0.06, v_wet);
	SPECULAR = 0.7;
	EMISSION = glow_col * energy * lit * f * m * (0.55 + 0.45 * face);
}
