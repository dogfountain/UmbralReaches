shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/vfx/additive_fog.gdshaderinc"
// Sparks and embers for the real-FX kit: a billboard stretched along the particle's own velocity (a short motion-blur streak,
// longer the faster it moves), white-hot at the head, cooling to `cool` along the tail and with age. Embers use the same shader
// with a tiny streak and `flicker`. Drawn from real_motion.gdshader particles in stretch_mode (INSTANCE_CUSTOM: xyz velocity,
// w age). HDR: `hot` and `white` are over 1 on purpose so the head blooms through the locked glow (threshold 1.15).
// Per pool slot: hot, cool, white, energy, streak (seconds of velocity the streak spans), flicker.

uniform vec3 hot = vec3(3.4, 1.8, 0.6);
uniform vec3 cool = vec3(0.9, 0.2, 0.04);
uniform vec3 white = vec3(3.0, 2.8, 3.2);
uniform float energy = 1.6;
uniform float streak = 0.035;
uniform float flicker = 0.0;

varying float v_age;
varying float v_seed;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 vel = INSTANCE_CUSTOM.xyz;
	float sp = length(vel);
	vec3 ax = vec3(0.0, 1.0, 0.0);
	if (sp > 0.05) {
		ax = vel / sp;
	}
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - c;
	vec3 side = cross(ax, to_cam);
	float sl = length(side);
	if (sl > 0.0001) {
		side /= sl;
	} else {
		side = INV_VIEW_MATRIX[0].xyz;
	}
	float len = s * 1.6 + min(sp, 30.0) * streak;
	float t = VERTEX.y + 0.5;
	vec3 world = c + side * VERTEX.x * s * 1.4 + ax * (t - 1.0) * len;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
	v_age = INSTANCE_CUSTOM.w;
	v_seed = COLOR.b;
}

void fragment() {
	// (clamped: an interpolated UV a hair outside 0..1 made pow() of a negative, a NaN pixel the glow spread into a white square)
	float across = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float head = clamp(1.0 - UV.y, 0.0, 1.0);
	float nose = smoothstep(0.0, 0.14, UV.y);        // (10 Dec: the head ended on the card's edge, a hard blunt end: round it off)
	across *= nose;
	float body = pow(across, 1.6) * pow(head, 1.2);
	float tip = pow(head, 7.0) * pow(across, 1.1);
	float cool_t = smoothstep(0.0, 1.0, v_age);
	vec3 col = mix(hot, cool, clamp(cool_t + (1.0 - head) * 0.5, 0.0, 1.0));
	float fade = max(0.0, 1.0 - v_age * v_age);
	float blink = 1.0 - flicker * 0.7 * step(0.5, fract(TIME * 14.0 + v_seed * 9.0));
	float lens = smoothstep(0.25, 1.4, -VERTEX.z);
	// (fogged since 30 Nov, the visuals audit VIS-13; the whole fade in ALPHA: core/vfx/additive_fog.gdshaderinc)
	vec4 o = add_rgba((col * body + white * tip * (1.0 - cool_t)) * energy * fade * blink * clamp(body + tip, 0.0, 1.0) * fade * lens);
	ALBEDO = o.rgb;
	ALPHA = o.a;
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
