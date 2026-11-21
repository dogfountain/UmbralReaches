shader_type spatial;
// The cold coal glint over an unlit brazier (unkindled_glow.gd): its slow flicker on the GPU. It was a script call per glint
// per frame (34 of them). A fixed-y billboard as StandardMaterial3D drew it (without keep-scale: the node's scale never showed).
render_mode unshaded, blend_add, cull_disabled, fog_disabled, depth_draw_opaque;

uniform sampler2D tongue : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(0.74, 0.76, 0.84, 1.0);
instance uniform float phase = 0.0;

varying float v_alpha;

void vertex() {
	float t = TIME + phase;
	float k = 0.8 + 0.2 * sin(t * 1.7) + 0.08 * sin(t * 5.3);
	v_alpha = 0.6 + 0.3 * k;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 tx = texture(tongue, UV);
	ALBEDO = albedo.rgb * tx.rgb;
	ALPHA = v_alpha * tx.a;
}
