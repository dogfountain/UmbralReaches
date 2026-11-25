shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A forked lightning bolt, or a meteor's burning trail (weather_bolts.gd builds the ribbons per strike: UV.x across, UV.y top to bottom
// along each ribbon's own length, COLOR.a = that branch's strength, COLOR.r = its depth (0 the main stroke, 1 the finest twig)).
// `sky` 1: the sky layer (a far strike: pushed to the far end of the depth range, the hills in front hide its foot); 0: in the world with
// real depth (a near strike in the open land, a meteor coming down: the trees in front hide it, the land behind does not).
// A white-hot core in a coloured halo; each branch fades toward its tip; the finer the twig the thinner its core.
// `head` >= 0 draws only a moving stretch of the ribbon: a meteor's burning head at `head` (0..1 along it) and its tail behind (`tail`).
uniform vec3 tint : source_color = vec3(0.85, 0.9, 1.4);
uniform float flash = 0.0;
uniform float sky = 1.0;
uniform float head = -1.0;
uniform float tail = 0.25;

void vertex() {
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (sky > 0.5) {
		POSITION.z = POSITION.w * 0.000001;
	}
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float thin = mix(0.4, 0.18, COLOR.r);
	float core = smoothstep(thin, 0.0, x);
	float halo = exp(-x * x * 3.0) * mix(0.65, 0.3, COLOR.r);
	float k = COLOR.a * mix(1.0, 0.3, step(COLOR.a, 0.9) * UV.y);
	if (head >= 0.0) {
		// a meteor: the head white-hot, the tail cooling to the tint and thinning to smoke-dark nothing
		float d = head - UV.y;
		float on = step(0.0, d) * (1.0 - smoothstep(0.0, tail, d));
		float hot = exp(-d / max(tail * 0.12, 0.002));
		core *= mix(0.35, 1.0, hot);
		halo *= mix(0.5, 1.6, hot);
		k = on * (0.25 + 0.75 * hot) * smoothstep(1.0, 0.25, x + d / max(tail, 0.001) * 0.6);
		vec3 c = vec3(1.0, 0.95, 0.85) * core * 2.5 * hot + tint * (core * 0.6 + halo) * (0.4 + hot);
		ALBEDO = c * k * flash;
	} else {
		vec3 c = vec3(1.0, 1.0, 1.15) * core * 2.0 + tint * (core * 0.8 + halo);
		ALBEDO = c * k * flash;
	}
}
