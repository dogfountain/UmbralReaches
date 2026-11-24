shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// THE MOON'S LENS FLARE (24 Nov AAA night pass; core/world/night_air.gd draws it). A restrained, physically inspired set, as shipped
// games do it (sprite and ghost flares with real occlusion; Capcom RE Engine's flare talk: ghosts apart from the starburst, occlusion
// from depth): a soft halo round the moon, a faint six-blade starburst (the aperture), four ghosts along the line from the moon through
// the screen's centre in the coatings' tints, a thin anamorphic streak. Visibility: 12 depth taps in a disc round the moon's screen point,
// so a branch crossing the moon thins the flare by the share it covers and a trunk takes it away; it fades at the frame's edges.
// One full-screen triangle pair drawn last; the taps run only on pixels an element covers. `level` 1: halo only (Medium), 2: full (High).

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float gain = 1.0;              // night_air.gd: the moon's light now (key x phase x weather) x the tier
uniform int level = 2;
uniform vec3 tint : source_color = vec3(0.74, 0.82, 1.0);
global uniform vec3 moon_dir_w;

varying vec2 moon_uv;
varying float moon_on;

float bright(vec2 d, float r) {
	return exp(-dot(d, d) / (r * r));
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
	vec3 md = normalize(moon_dir_w);
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(CAMERA_POSITION_WORLD + md * 1000.0, 1.0));
	moon_on = clip.w > 0.0 && md.y > -0.05 ? 1.0 : 0.0;
	vec2 ndc = clip.xy / max(clip.w, 1e-4);
	moon_uv = ndc * vec2(0.5, -0.5) + 0.5;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 asp = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	vec2 d = (uv - moon_uv) * asp;
	// how far into the frame the moon is (fades over the last 15 %, gone 10 % outside)
	vec2 e = min(moon_uv + 0.1, 1.1 - moon_uv);
	float edge = smoothstep(0.0, 0.25, min(e.x, e.y)) * moon_on;
	// the elements, unoccluded
	float halo = bright(d, 0.11) * 0.55 + bright(d, 0.32) * 0.18;
	vec3 col = tint * halo;
	if (level >= 2) {
		float ang = atan(d.y, d.x);
		float r = length(d);
		float blades = pow(abs(cos(ang * 3.0 + 0.4)), 60.0) * exp(-r * 9.0) * 0.5;
		float streak = exp(-abs(d.y) * 420.0) * exp(-abs(d.x) * 3.2) * 0.35;
		col += tint * blades + vec3(0.55, 0.7, 1.0) * streak;
		vec2 axis = vec2(0.5) - moon_uv;
		const vec3 GT[4] = vec3[](vec3(0.5, 0.9, 0.7), vec3(0.85, 0.6, 1.0), vec3(1.0, 0.8, 0.5), vec3(0.6, 0.75, 1.0));
		const float GP[4] = float[](0.3, 0.62, 0.85, 1.15);
		const float GR[4] = float[](0.03, 0.06, 0.022, 0.09);
		for (int i = 0; i < 4; i++) {
			vec2 gd = (uv - (moon_uv + axis * GP[i] * 2.0)) * asp;
			float g = smoothstep(GR[i], GR[i] * 0.55, length(gd));
			col += GT[i] * g * 0.07;
		}
	}
	float m = max(col.r, max(col.g, col.b)) * edge * gain;
	if (m < 0.0015) {
		discard;
	}
	// occlusion: the share of 12 taps round the moon's disc that see the sky (reverse z: the sky is depth 0)
	float vis = 0.0;
	float rad = 0.012;
	for (int k = 0; k < 12; k++) {
		float a = float(k) * 0.5236 + 0.26;
		float rr = rad * (k % 2 == 0 ? 1.0 : 0.45);
		vec2 tp = clamp(moon_uv + vec2(cos(a), sin(a)) * rr / asp, vec2(0.001), vec2(0.999));
		vis += texture(depth_tex, tp).r <= 0.000001 ? 1.0 : 0.0;
	}
	vis /= 12.0;
	ALBEDO = col * edge * gain * vis;
}
