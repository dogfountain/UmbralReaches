shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// The Sky Chain's high links, seen from the village against the vortex: dark iron that takes the sky's violet at its
// edges, drifts a little in the turning air, and thins out into the sky above fade_end (no cut, no pop).
// Every link carries its own height in its model matrix, so the fade is in world space.
// (30 Nov, the assets audit: the mid links were the near links' rust iron and these violet ones started at a hard seam. The mid
// links draw with this shader too now: low down the iron is the near links' rust (iron_low) with none of the sky's light, and both
// the sky's colour and its rim come in with height, so the chain turns from rust to the vortex's violet along its length.)
uniform vec3 iron : source_color = vec3(0.3, 0.3, 0.36);
uniform vec3 iron_low : source_color = vec3(0.15, 0.08, 0.06);   // the near links' rust (WestKit's iron set at LM.EXPOSURE), linear ~0.02
uniform float sky_from = 60.0;            // the sky's light on the iron starts here (m) ...
uniform float sky_to = 300.0;             // ... and is whole from here
uniform vec3 sky_tint : source_color = vec3(0.34, 0.24, 0.62);
uniform float fade_start = 150.0;
uniform float fade_end = 470.0;
uniform float sway = 1.6;
uniform float metal = 0.5;
uniform float rough = 0.62;
uniform float rim_gain = 2.0;
uniform float glow = 1.0;
uniform float lift = 0.0;
varying float v_h;
varying float v_up;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = smoothstep(30.0, 300.0, w.y);
	// a slow, tall wave: neighbours move together, so the links do not tear apart
	vec3 off = vec3(sin(TIME * 0.21 + w.y * 0.011), 0.0, cos(TIME * 0.17 + w.y * 0.013)) * sway * k;
	// back to model space: the links are rotated and uniformly scaled, so the inverse is the transpose over the scale squared
	// (30 Nov, the visuals audit LL-60: a full inverse() per vertex)
	VERTEX += transpose(mat3(MODEL_MATRIX)) * off / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-6);
	v_h = w.y;
	v_up = clamp((MODEL_NORMAL_MATRIX * NORMAL).y, -1.0, 1.0);
}

void fragment() {
	float f = 1.0 - smoothstep(fade_start, fade_end, v_h);
	f *= 1.0 - smoothstep(340.0, 415.0, length(VERTEX));          // and by distance: the camera ends at 420 m (FarDetail.VIEW_FAR)
	float sky_k = smoothstep(sky_from, sky_to, v_h);
	vec3 base = COLOR.rgb * mix(iron_low, iron, sky_k) * 2.6;
	// the higher, the more of the vortex's colour: it is lit from behind by the sky
	float sky = smoothstep(40.0, 420.0, v_h);
	ALBEDO = mix(base, sky_tint * 0.5, sky * 0.5);
	METALLIC = metal;
	ROUGHNESS = rough;
	RIM = 0.75;
	RIM_TINT = 0.5;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	// capped under the locked 1.15 HDR threshold (LL-60: the rim reached 1.36 in blue at the silhouette and bloomed)
	EMISSION = min(sky_tint * ((0.2 + 0.2 * max(v_up, 0.0)) * (0.6 + sky) * glow + rim * rim_gain) * sky_k + ALBEDO * lift, vec3(1.1));
	// the fade into the sky by a screen-space dither, not ALPHA (LL-60: writing ALPHA put every link, the ones at alpha 1 too, in the
	// sorted transparent pass with no moon shadow)
	if (f < 0.999) {
		float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (ign > f) {
			discard;
		}
	}
}
