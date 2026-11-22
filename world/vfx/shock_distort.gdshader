shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// The air bending round a blast (core/vfx/cast_fx.gd distort): an expanding sphere that refracts the
// scene behind it in a band just inside its silhouette, strongest as it is born, gone as it dies.
// One screen copy read; draws nothing of its own colour.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.035;
instance uniform float progress = 0.0;

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float band = smoothstep(0.05, 0.4, rim) * (1.0 - smoothstep(0.7, 0.98, rim));
	float k = band * (1.0 - progress) * (1.0 - progress);
	vec2 off = NORMAL.xy * strength * k;
	ALBEDO = texture(screen_tex, SCREEN_UV - off).rgb;
	ALPHA = smoothstep(0.0, 0.02, k);
}
