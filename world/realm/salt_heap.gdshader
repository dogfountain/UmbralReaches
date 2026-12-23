shader_type spatial;
// A heap of raked coarse salt: the yards' heaps (site_dress.gd "saltheap") and the works' drifts (realm_pois_east_marches.gd
// "Salt_Heap"). (15 Dec, the visual audit of 14 Dec, item 12: the first wore the plaster set and the second the pans' cracked
// crust, and both read as flagstones wrapped round a mound.) Salt in a heap has no pattern larger than a clod, so its value and
// relief come from 3D noise on the world point: no UVs, no seams, no tiling. The grains show near the eye only (past that they
// would shimmer), the foot is damp and grey, and the heap is a pale grey under the moon, not the white of a lit egg.

#include "res://core/weather/surface_cover.gdshaderinc"

uniform vec3 salt : source_color = vec3(0.85, 0.84, 0.8);      // (sRGB: 0.6 was a third of the light, a blue tarpaulin under the moon)
uniform float foot_h = 0.26;           // m (the model's own) of damp, greyer salt at the foot
uniform float relief = 1.0;            // how far the clods and grains tilt the light

varying vec3 v_wp;
varying float v_h;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vn3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash31(i + vec3(0.0, 1.0, 0.0)), hash31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0.0, 0.0, 1.0)), hash31(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash31(i + vec3(0.0, 1.0, 1.0)), hash31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// the skin's height in metres: slumps a pace across, clods a hand across, crumbs, and (near) the grains
float skin(vec3 p, float mid, float near) {
	return 0.03 * vn3(p * 1.7) + 0.03 * vn3(p * 5.0 + 3.0) + 0.018 * vn3(p * 13.0 + 7.0) * mid + 0.0024 * vn3(p * 75.0) * near;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_h = VERTEX.y;
}

void fragment() {
	float dist = length(CAMERA_POSITION_WORLD - v_wp);
	float near = 1.0 - smoothstep(3.0, 9.0, dist);
	float mid = 1.0 - smoothstep(14.0, 34.0, dist);
	float s = skin(v_wp, mid, near);
	const float STEP_M = 0.01;       // (E is the engine's own constant)
	vec3 g = (vec3(skin(v_wp + vec3(STEP_M, 0.0, 0.0), mid, near), skin(v_wp + vec3(0.0, STEP_M, 0.0), mid, near), skin(v_wp + vec3(0.0, 0.0, STEP_M), mid, near)) - s) / STEP_M;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	g -= wn * dot(g, wn);                                  // the slope along the skin only
	wn = normalize(wn - g * relief);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float foot = smoothstep(0.0, foot_h, v_h);
	// hollows between the clods and the crumbs are a little darker (the light does not reach into them: by the clods' own
	// scale, not the heap's slumps, which read as stains); the foot draws the ground's damp
	float clod = 0.55 * vn3(v_wp * 5.0 + 3.0) + 0.45 * vn3(v_wp * 13.0 + 7.0) * mid + 0.225 * (1.0 - mid);
	ALBEDO = salt * mix(0.8, 1.06, smoothstep(0.3, 0.7, clod)) * mix(vec3(0.66, 0.68, 0.7), vec3(1.0), foot);
	// one grain in a dozen turns a face to the light: a glint near the eye, a matt heap far off
	ROUGHNESS = mix(0.93, 0.45, near * step(0.915, vn3(v_wp * 75.0 + 11.0)));
	SPECULAR = 0.4;
	if (cover_any()) {
		vec3 a = ALBEDO;
		float r = ROUGHNESS;
		float m = 0.0;
		vec3 e = vec3(0.0);
		vec3 cn = wn;
		cover_surface(cover_at(v_wp), v_wp, wn, 1.0 - clod, 0.7, 0.1, a, r, m, e, cn);
		ALBEDO = a;
		ROUGHNESS = r;
		EMISSION = e;
		NORMAL = normalize((VIEW_MATRIX * vec4(cn, 0.0)).xyz);
	}
}
