shader_type spatial;
// The landmark light signatures' far cards (light_signatures.gd), animated here instead of in GDScript. Each instance is one
// registry row: its transform's origin is where the light is, COLOR.rgb the kind's colour and COLOR.a the row's gain,
// INSTANCE_CUSTOM = (phase, kind, boost, size factor). The card's distance fade, its angular size (a point, like a star), the
// shimmer of its kind and a mystery's slow drift are worked out per vertex. A card out of its band collapses to nothing.
// The same picture the script used to write per instance 16 times a second (Living Night costs, 21 Nov).
render_mode unshaded, blend_add, cull_disabled, fog_disabled, depth_draw_never, skip_vertex_transform;
#include "res://core/weather/wx_haze.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.5, 1.5, 1.5, 1.0);   // over 1: the glow pass (threshold 1.15) blooms the point
uniform sampler2D spark : source_color, filter_linear, repeat_disable;
uniform float gm = 1.0;          // the whole set's brightness (night_registry gain_mul)
uniform float flash = 0.0;
uniform float pulse = 0.0;
uniform float haze = 0.0;
uniform float vis = 1.0;
uniform float rain = 0.0;
uniform float gust = 0.0;

const float NEAR_OFF = 24.0;
const float NEAR_ON = 90.0;
const float FAR_FADE_A = 330.0;
const float FAR_FADE_B = 410.0;
const float ANGLE = 0.019;

varying vec4 v_col;

float shimmer(int k, float ph, float t) {
	if (k == 0) {                // fire: gutters, harder in the wind, lower in the rain
		float wind = 1.0 + 0.9 * gust;
		return 0.86 - 0.08 * rain + (0.09 * sin(t * 7.3 + ph) + 0.05 * sin(t * 17.1 + ph * 2.0)) * wind;
	} else if (k == 2) {         // mystery: breathes
		return 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 0.9 + ph)) * (0.7 + 0.3 * sin(t * 0.23 + ph * 3.0));
	} else if (k == 4) {         // cold: an unkindled glint
		return 0.45 + 0.35 * (0.5 + 0.5 * sin(t * 1.3 + ph));
	} else if (k == 3) {         // tower
		return 0.9 + 0.1 * sin(t * 0.5 + ph);
	}
	return 0.94 + 0.06 * sin(t * 3.1 + ph);   // window: steady
}

void vertex() {
	float t = TIME;              // (the engine's clock: no uniform written a frame)
	vec3 p = MODEL_MATRIX[3].xyz;
	float ph = INSTANCE_CUSTOM.x;
	int k = int(INSTANCE_CUSTOM.y + 0.5);
	if (k == 2) {
		p += vec3(sin(t * 0.37 + ph) * 0.6, sin(t * 0.61 + ph * 2.0) * 0.7, cos(t * 0.29 + ph) * 0.6);
	}
	float d = distance(CAMERA_POSITION_WORLD, p);
	float g = COLOR.a * gm * (1.0 + INSTANCE_CUSTOM.z + 0.9 * flash + 1.2 * pulse);
	float a = smoothstep(NEAR_OFF, NEAR_ON, d) * (1.0 - smoothstep(FAR_FADE_A * vis, FAR_FADE_B * vis, d)) * g * shimmer(k, ph, t);
	v_col = vec4(COLOR.rgb, min(a, 1.0));
	if (d <= NEAR_OFF || d >= FAR_FADE_B || a <= 0.01) {
		VERTEX = vec3(0.0);       // out of its band: a card of no area (no pixel shaded)
	} else {
		float s = d * ANGLE * (1.0 + 0.7 * haze) * INSTANCE_CUSTOM.w;
		vec3 wp = p + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 tex = texture(spark, UV);
	ALBEDO = albedo.rgb * tex.rgb * v_col.rgb;
	ALPHA = albedo.a * tex.a * v_col.a;
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
