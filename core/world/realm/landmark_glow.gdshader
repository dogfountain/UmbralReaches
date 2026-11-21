shader_type spatial;
// A landmark's far glow (landmark_beacon.gd), all of it on the GPU: the distance fade in and out, the size kept to a point
// of ANGLE radians on screen, a flame's flicker or a cold breath. One material for every beacon; what differs is set per
// instance. It was ~10 us of script per beacon per frame (18 of them in view from Hearthward).
render_mode unshaded, blend_add, cull_disabled, fog_disabled, depth_draw_opaque;

uniform sampler2D spark : source_color, filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float strength = 0.6;
instance uniform float reach = 0.0;      // minor places: thins past reach x 2.2, gone by x 3.4; 0 = never
instance uniform float ember = 0.0;      // 1: taller than wide, a fixed-y billboard, no far thinning
instance uniform float warm = 0.0;       // 1: flickers like a flame (else breathes)
instance uniform float phase = 0.0;

const float NEAR_OFF = 22.0;
const float NEAR_ON = 70.0;
const float ANGLE = 0.011;
const float FAR_A = 300.0;
const float FAR_B = 460.0;

varying float v_alpha;

void vertex() {
	float d = distance(CAMERA_POSITION_WORLD, NODE_POSITION_WORLD);
	float a = smoothstep(NEAR_OFF, NEAR_ON, d);
	if (reach > 0.0) {
		a *= 1.0 - smoothstep(reach * 2.2, reach * 3.4, d);
	}
	if (ember < 0.5) {
		a *= 1.0 - smoothstep(FAR_A, FAR_B, d);
	}
	float t = TIME + phase;
	float breath = 0.88 + 0.12 * sin(t * 0.9) + 0.05 * sin(t * 2.7);
	if (warm > 0.5) {
		breath = 0.8 + 0.1 * sin(t * 7.3) + 0.07 * sin(t * 13.1 + 1.7) + 0.05 * sin(t * 3.1);
	}
	v_alpha = min(a * strength * breath, 1.0);
	float s = d * ANGLE;
	VERTEX.xy *= vec2(s, s * (ember > 0.5 ? 1.7 : 1.0));
	// the billboard StandardMaterial3D made (fixed-y for an ember, else facing the camera), keeping the node's scale
	if (ember > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
	} else {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 tx = texture(spark, UV);
	ALBEDO = tint.rgb * tx.rgb;
	ALPHA = v_alpha * tx.a;
}
