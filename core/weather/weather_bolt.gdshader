shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A forked lightning bolt, a starfall streak or a spirit's trail (weather_bolts.gd builds the ribbons per strike: UV.x across, UV.y top to
// bottom along each ribbon's own length, COLOR.a = that branch's strength, COLOR.r = its depth (0 the main stroke, 1 the finest twig)).
// Sky layer like weather_sky.gdshader: pushed to the far end of the depth range, so hills in front of the strike hide its foot.
// A white-hot core in a coloured halo; each branch fades toward its tip; the finer the twig the thinner its core.
uniform vec3 tint : source_color = vec3(0.85, 0.9, 1.4);
uniform float flash = 0.0;

void vertex() {
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z = POSITION.w * 0.000001;
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float thin = mix(0.4, 0.18, COLOR.r);
	float core = smoothstep(thin, 0.0, x);
	float halo = exp(-x * x * 3.0) * mix(0.65, 0.3, COLOR.r);
	float k = COLOR.a * mix(1.0, 0.3, step(COLOR.a, 0.9) * UV.y);
	vec3 c = vec3(1.0, 1.0, 1.15) * core * 2.0 + tint * (core * 0.8 + halo);
	ALBEDO = c * k * flash;
}
