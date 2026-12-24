// THE CLOUD SHADOW AND THE HILLS' SHADOW AT A POINT OF THE LAND, FOR WHAT STANDS PAST THE MOON'S SHADOW MAP (24 Dec). The ground has read both itself
// since 30 Nov (realm_ground.gdshaderinc cloud_far_* / far_shadow_*); the woods on it did not, so a cloud's shade ran over a far hill
// and left the forest on it fully lit. Same field, same edge, same projection along the moon (cloud_shadow.gdshader).
// Call it in vertex(): the cells are ~120 m and a crown is a few metres, so a vertex's value is enough; use it in light() on the moon only.
#ifndef UMBRAL_CLOUD_LAND_INC
#define UMBRAL_CLOUD_LAND_INC
global uniform vec4 cloud_land;          // xy the field's drift (m), z the cover of its shadows (0: none), w unused (night_air.gd)
global uniform vec3 moon_dir_w;          // toward the moon
global uniform sampler2D far_shadow_tex; // core/world/realm/far_shadow.gd
global uniform vec4 far_shadow_rect;
global uniform float far_shadow_on;

float cl_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float cl_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cl_hash(i), cl_hash(i + vec2(1, 0)), f.x), mix(cl_hash(i + vec2(0, 1)), cl_hash(i + vec2(1, 1)), f.x), f.y);
}

// the share of the moon's light that reaches `wp` (world): 1 in the open .. 0 under the thick of a cloud or behind a hill
float moon_reaches(vec3 wp) {
	vec3 md = normalize(moon_dir_w);
	float lit = 1.0;
	if (md.y < 0.08) {
		return lit;
	}
	if (cloud_land.z > 0.01) {
		vec2 p = (wp.xz - wp.y * md.xz / md.y - cloud_land.xy) * 0.0085;
		float n = cl_noise(p) * 0.55 + cl_noise(p * 2.3 + 3.7) * 0.3 + cl_noise(p * 5.1 + 1.3) * 0.15;
		lit = 1.0 - smoothstep(1.0 - cloud_land.z - 0.16, 1.0 - cloud_land.z + 0.16, n);
	}
	if (far_shadow_on > 0.5) {
		vec2 uv = (wp.xz - far_shadow_rect.xy) * far_shadow_rect.zw;
		if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
			vec2 sg = textureLod(far_shadow_tex, uv, 0.0).rg;
			lit *= smoothstep(-1.5, 1.5, (wp.y - sg.y) - sg.x - 0.4);
		}
	}
	return lit;
}
#endif
