shader_type spatial;
render_mode cull_back, specular_disabled;
// The far canopy shell (far_detail.gd): vertex colour carries the crown's value; leaf masses are added here in
// world space (two octaves of value noise: lumps a few metres across and a finer grain), as albedo mottling and a
// small normal tilt, so a crown reads as foliage and not as a smooth moulded dome. No texture, no screen reads.

#include "res://core/weather/cloud_land.gdshaderinc"

varying vec3 wpos;
varying float moon_k;          // the moon's light left by the clouds and the hills up-moon (24 Dec; per vertex)

float h3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	moon_k = moon_reaches(wpos + vec3(0.0, 3.0, 0.0));       // (3 m up: the crowns are in the far shadow's own occluders, a wood would shade itself)
}

void fragment() {
	float a = vn(wpos * vec3(0.55, 0.9, 0.55));
	// the finer octave (a 0.6 m grain) is under 2-4 pixels from the shell's 150 m onward and sparkled in motion (30 Nov, the visuals
	// audit LL-31): it fades to its mean with distance, and is not computed past 200 m
	float fine = 1.0 - smoothstep(110.0, 200.0, length(VERTEX));
	float b = fine > 0.0 ? mix(0.5, vn(wpos * 1.7 + 11.0), fine) : 0.5;
	float m = 0.68 + 0.6 * (0.62 * a + 0.38 * b);
	ALBEDO = COLOR.rgb * m;
	vec3 tilt = vec3(a - 0.5, 0.0, b - 0.5) * 0.9;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt, 0.0)).xyz);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

// The engine's own diffuse (Burley at full roughness; there is no highlight), with the moon taken down by the clouds' shadows and the hills'
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0001, 1.0);
	float ldh = clamp(dot(LIGHT, normalize(VIEW + LIGHT)), 0.0, 1.0);
	float fd90 = 0.5 + 2.0 * ldh * ldh;
	float k = (1.0 + (fd90 - 1.0) * pow(1.0 - ndl, 5.0)) * (1.0 + (fd90 - 1.0) * pow(1.0 - ndv, 5.0));
	if (LIGHT_IS_DIRECTIONAL && dot(LIGHT, normalize((VIEW_MATRIX * vec4(moon_dir_w, 0.0)).xyz)) > 0.995) {
		k *= moon_k;
	}
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * k / PI;
}
