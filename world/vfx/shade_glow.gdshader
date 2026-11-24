shader_type spatial;
// The Hollow One's eyes (two cold points deep in the mask's sockets) and the void inside its hood (black that swallows light),
// unshaded; `dissolve` (per instance) puts them out as light unmakes it (core/enemy/shade.gd).
render_mode unshaded, depth_draw_opaque, cull_back;

uniform vec3 col : source_color = vec3(0.0);
uniform float energy = 0.0;
uniform float flicker = 0.0;
instance uniform float dissolve = 0.0;
instance uniform float glow = 1.0;

void fragment() {
	if (dissolve > 0.55) {
		discard;
	}
	float f = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 11.0)) * (0.5 + 0.5 * sin(TIME * 3.7));
	ALBEDO = col * energy * f * glow * (1.0 - dissolve * 1.6);
}
