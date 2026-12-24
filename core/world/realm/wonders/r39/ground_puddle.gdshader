shader_type spatial;
// The puddles beside the ways (ground_marks.gd): a dark glassy pool and the wading rings (ripples.gdshaderinc) on it, so a step through one
// rings it (W29, 30 Nov: the rings were drawn only by the lakes and the weather's cover water, never by these meshes).
// 24 Dec: its edge was the mesh's own, an eight-sided disc thinning to nothing. Now the shoreline wanders in and out of the soil, with a
// band of dark wet mud round it; the wind stirs it, rain rings it, frost skins it over from the rim and snow and ash bury it.
// COLOR.a 1 in the middle .. 0 at the mesh's rim.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.04, 0.06, 0.09, 0.8);
global uniform float frost;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float n1 = cv_noise(p * 2.1 + 3.0);
	float n2 = cv_noise(p * 8.3);
	float depth = COLOR.a + (n1 - 0.5) * 0.75 + (n2 - 0.5) * 0.18;
	float water = smoothstep(0.42, 0.52, depth);
	float mud = smoothstep(0.08, 0.42, depth) * smoothstep(0.0, 0.12, COLOR.a);
	vec3 col = mix(vec3(0.028, 0.022, 0.017) * (0.7 + 0.6 * n2), tint.rgb, water);
	float rough = mix(0.34, 0.03, water);
	float a = max(mud * 0.7, water * mix(tint.a, 0.94, smoothstep(0.5, 0.95, depth)));
	vec2 slope = (vec2(cv_noise(p * 1.7 + TIME * 0.13), cv_noise(p * 1.7 + 5.0 - TIME * 0.11)) - 0.5) * 0.035;
	if (ripple_n > 0.5) {
		slope += ripple_at(p).xy * 6.0;
	}
	float ice = smoothstep(0.35, 0.8, frost);
	if (cover_any()) {
		Cover c = cover_at(v_world);
		if (cover_fall.y > 0.03 && cover_q.z > 0.5) {
			slope += cover_rain_rings(p, 0.6 + cover_fall.y) * cover_fall.y * 0.6 * (1.0 - smoothstep(14.0, 28.0, distance(v_world, cover_eye)));
		}
		ice = max(ice, smoothstep(0.2, 0.6, c.a.a));
		a *= 1.0 - smoothstep(0.15, 0.45, max(c.a.r, c.a.b));
	}
	float skin = water * smoothstep(1.15 - ice * 0.95, 1.4 - ice * 0.95, 1.3 - depth * 0.6 + (n2 - 0.5) * 0.2) * step(0.01, ice);      // (from the rim in)
	float crack = 1.0 - smoothstep(0.0, 0.03, abs(cv_noise(p * 3.7 + 9.0) - 0.5));
	col = mix(col, vec3(0.2, 0.25, 0.31) + 0.16 * crack, skin * 0.75);
	rough = mix(rough, 0.16, skin);
	slope *= 1.0 - skin;
	vec2 bump = cv_noise_grad(p * 8.3) * 0.1 * (1.0 - water);
	vec3 n_world = normalize(vec3(-slope.x * water - bump.x, 1.0, -slope.y * water - bump.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 1.0, water);
}
