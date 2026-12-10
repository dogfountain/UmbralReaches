// The authored wanderer's merged shadow proxies (WandererLook.shadow_proxies): drawn only into shadow maps, never seen. Double-sided
// as the woollens are (the skirt, hood, mantle and bells are single sheets), and with their near-lens fade: in a perspective
// shadow view (the hand lantern's cube map) what lies within near_full of the light dithers out and within near_gone is gone, as
// the real parts' materials did there (wanderer_cloth.gdshader, the gear's pixel dither). The moon's orthographic view keeps all.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform float near_gone = 0.3;
uniform float near_full = 0.7;

void fragment() {
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		float near_fade = smoothstep(near_gone, near_full, length(VERTEX));
		const vec3 magic = vec3(0.06711056, 0.00583715, 52.9829189);
		if (near_fade < fract(magic.z * fract(dot(FRAGCOORD.xy, magic.xy)))) {
			discard;
		}
	}
	ALBEDO = vec3(0.0);
}
