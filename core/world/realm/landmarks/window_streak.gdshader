shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
#include "res://core/vfx/additive_fog.gdshaderinc"
// The Drowned Tower's window on the black water: a long streak (UV.y runs away from the tower) broken into
// wobbling bars, amber over sapphire, thinning with distance. A flat card laid on the lake.

uniform vec3 amber : source_color = vec3(1.0, 0.62, 0.22);
uniform float strength = 0.55;

float hs(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ns(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hs(i), hs(i + vec2(1.0, 0.0)), f.x), mix(hs(i + vec2(0.0, 1.0)), hs(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float along = UV.y;
	float wob = (ns(vec2(along * 14.0, TIME * 0.8)) - 0.5) * 0.35;
	float w = (1.0 - along * 0.55) * (0.5 + 0.5 * ns(vec2(along * 9.0, TIME * 0.5)));
	float bar = smoothstep(w, w * 0.2, abs((UV.x - 0.5) * 2.0 + wob));
	float cut = step(0.32, ns(vec2(along * 26.0, TIME * 0.35 + 3.0)));
	float fade = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.35, 1.0, along));
	float a = bar * (0.35 + 0.65 * cut) * fade * strength;
	vec4 o = add_rgba(amber * a);      // (the fade is in ALPHA: additive_fog.gdshaderinc)
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
