shader_type spatial;
// The landmark light signatures' ground pools (light_signatures.gd), animated here instead of in GDScript. Each instance is
// one registry row's pool: its transform lies on the ground under the light, scaled to the pool; COLOR.rgb the kind's colour,
// COLOR.a the row's gain; INSTANCE_CUSTOM = (phase, kind, boost, the light's height over the pool), the distance measured
// from the light as it was. A pool out of its band collapses to nothing. Proximity fade as the stock material's
// (proximity_fade_distance 0.6). The same picture the script used to write per instance (Living Night costs, 21 Nov).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 albedo : source_color = vec4(1.2, 1.2, 1.2, 1.0);
uniform sampler2D pool_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float gm = 1.0;
uniform float flash = 0.0;
uniform float pulse = 0.0;
uniform float indoor = 0.0;
uniform float rain = 0.0;
uniform float gust = 0.0;

const float POOL_FADE_A = 34.0;
const float POOL_FADE_B = 72.0;
const float PROXIMITY = 0.6;

varying vec4 v_col;

float shimmer(int k, float ph, float t) {
	if (k == 0) {
		float wind = 1.0 + 0.9 * gust;
		return 0.86 - 0.08 * rain + (0.09 * sin(t * 7.3 + ph) + 0.05 * sin(t * 17.1 + ph * 2.0)) * wind;
	} else if (k == 2) {
		return 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 0.9 + ph)) * (0.7 + 0.3 * sin(t * 0.23 + ph * 3.0));
	} else if (k == 4) {
		return 0.45 + 0.35 * (0.5 + 0.5 * sin(t * 1.3 + ph));
	} else if (k == 3) {
		return 0.9 + 0.1 * sin(t * 0.5 + ph);
	}
	return 0.94 + 0.06 * sin(t * 3.1 + ph);
}

void vertex() {
	float t = TIME;              // (the engine's clock: no uniform written a frame)
	vec3 light = MODEL_MATRIX[3].xyz + vec3(0.0, INSTANCE_CUSTOM.w, 0.0);
	float d = distance(CAMERA_POSITION_WORLD, light);
	float ph = INSTANCE_CUSTOM.x;
	int k = int(INSTANCE_CUSTOM.y + 0.5);
	float g = COLOR.a * gm * (1.0 + INSTANCE_CUSTOM.z + 0.9 * flash + 1.2 * pulse);
	float pa = (1.0 - smoothstep(POOL_FADE_A, POOL_FADE_B, d)) * g * shimmer(k, ph, t) * 0.26 * (1.0 - indoor);
	v_col = vec4(COLOR.rgb, min(pa, 1.0));
	if (d >= POOL_FADE_B || pa <= 0.01) {
		VERTEX = vec3(0.0);       // out of its band: no area, no pixel shaded
	}
}

void fragment() {
	vec4 tex = texture(pool_tex, UV);
	ALBEDO = albedo.rgb * tex.rgb * v_col.rgb;
	float a = albedo.a * tex.a * v_col.a;
	float depth_tex = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 world_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_tex, 1.0);
	world_pos.xyz /= world_pos.w;
	a *= clamp(1.0 - smoothstep(world_pos.z + PROXIMITY, world_pos.z, VERTEX.z), 0.0, 1.0);
	ALPHA = a;
}
