shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Fish that jump (core/life/wildlife/life_pond.gd): now and then one comes clear of the water in a low arc and goes back in nose first,
// a flank flashing in the moon, and the rings of its going and coming are drawn by the pool's own ring shader (leap.gdshaderinc ties the
// two). One MultiMesh a pool, zero CPU. INSTANCE_CUSTOM: x period (s), y phase, z length (m). The mesh is one long, head at -Z.
#include "res://core/life/wildlife/leap.gdshaderinc"

instance uniform float calm = 1.0;       // life_pond.gd: something wading in sends them deep

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t;
	vec2 at;
	vec2 dir;
	float on;
	leap(c, TIME, t, at, dir, on);
	float u = t / LEAP_T;
	float s = c.z * on * step(0.5, calm) * step(u, 1.0);
	// the body bends as it goes: a slow flex along it, the tail beating hardest as it leaves the water
	float back = VERTEX.z + 0.5;
	vec3 p = VERTEX;
	p.x += sin(t * 19.0 - back * 3.2) * back * back * 0.16 * (1.0 - 0.5 * u);
	float slope = 4.0 * LEAP_H * (1.0 - 2.0 * u) / LEAP_L;
	vec3 fwd = normalize(vec3(dir.x, slope, dir.y));
	vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, fwd);
	mat3 b = mat3(right, up, -fwd);
	float roll = 0.7 * sin(c.y * 40.0) * u;      // it falls a little on its side
	float cr = cos(roll);
	float sr = sin(roll);
	mat3 r = mat3(vec3(cr, sr, 0.0), vec3(-sr, cr, 0.0), vec3(0.0, 0.0, 1.0));
	vec3 arc = vec3(at.x + dir.x * (u - 0.5) * LEAP_L * c.z, (4.0 * LEAP_H * u * (1.0 - u) - 0.25) * c.z, at.y + dir.y * (u - 0.5) * LEAP_L * c.z);
	VERTEX = arc + b * (r * p) * s;
	NORMAL = b * (r * NORMAL);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.1;                      // (0.35 left a black cut-out against the water: a night sky gives metal nothing to mirror)
	SPECULAR = 0.9;
	ROUGHNESS = 0.24;
	RIM = 0.6;
	RIM_TINT = 0.2;
}
