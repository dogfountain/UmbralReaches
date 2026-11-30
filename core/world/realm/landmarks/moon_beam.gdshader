shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
#include "res://core/vfx/additive_fog.gdshaderinc"
// The Moonbridge's beam: `mode` 0 a slanted shaft of moonlight through the arch (UV.y up the shaft), 1 the lit
// ground where it lands (UV the disc: a pale lake of light with the ring's shadows cut into it). Silver-violet.

uniform int mode = 0;
uniform vec3 tint : source_color = vec3(0.62, 0.58, 1.0);
uniform float strength = 1.0;

float hs(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ns(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hs(i), hs(i + vec2(1.0, 0.0)), f.x), mix(hs(i + vec2(0.0, 1.0)), hs(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float a;
	if (mode == 0) {
		float across = sin(UV.x * 3.14159);
		float along = smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.5, 1.0, UV.y));      // (was smoothstep(1.0, 0.5, ..): reversed edges are undefined in GLSL)
		float facing = abs(dot(NORMAL, VIEW));
		float dust = 0.7 + 0.3 * ns(vec2(UV.x * 7.0, UV.y * 3.0 - TIME * 0.06));
		a = across * across * along * (0.35 + 0.65 * facing) * dust * 0.16;
	} else {
		vec2 c = (UV - 0.5) * 2.0;
		float r = length(c);
		float body = 1.0 - smoothstep(0.35, 1.0, r);
		float mott = 0.75 + 0.25 * ns(c * 5.0 + vec2(TIME * 0.04, 0.0));
		a = body * body * mott * 0.30;
	}
	vec4 o = add_rgba(tint * a * strength);      // (the fade is in ALPHA: additive_fog.gdshaderinc)
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
