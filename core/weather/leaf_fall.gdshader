shader_type particles;
render_mode disable_velocity, disable_force;
// THE LEAVES THAT COME DOWN (leaf_fall.gd). Each particle is one leaf with its state on the GPU: it lets go somewhere in the crown of a
// real tree (`spots`: points in the crowns round the eye), swings and turns down through the same wind the crowns bend in
// (core/weather/wind.gdshaderinc), comes to rest on the land itself (`land`: the Realm's own height grid) or on the water, lies with the
// slope, and is taken up again by a gale, a spell's blast or the wanderer running through it (AirPush's globals). No collision node, no
// physics, no per-frame script.
//   USERDATA1  x = seconds lying (0 in the air), y = the swing's phase, z = heading, w = age (s)
//   CUSTOM     x = kind of leaf (0 lobed, 1 round, 2 long, 3 needle), y = the leaf's own random, z = lying 0..1, w = size (m)
#include "res://core/weather/wind.gdshaderinc"

uniform sampler2D spots : filter_nearest, repeat_disable;     // row 0: xyz a point in a crown, w the leaf's kind (-1 none); row 1: x the water's height there
uniform sampler2D land : filter_nearest, repeat_disable;      // the land's heights (realm_land.gd _h)
uniform vec4 land_rect = vec4(0.0, 0.0, 0.5, 0.0);            // x0, z0, 1 / step, 1 once there is a land
uniform float floor_y = 0.0;                                  // the ground with no land grid (tests)
uniform float wind_ms = 16.0;                                 // m/s of a full gale

global uniform vec4 air_body;
global uniform vec4 air_vel;
global uniform vec4 air_blast;
global uniform float air_blast_k;
global uniform sampler2D cover_shelter;                       // the roofs round the eye (shelter.gd)

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return float((w >> 22u) ^ w) * (1.0 / 4294967296.0);
}

float land_at(vec2 xz) {
	if (land_rect.w < 0.5) {
		return floor_y;
	}
	ivec2 n = textureSize(land, 0);
	vec2 f = clamp((xz - land_rect.xy) * land_rect.z, vec2(0.0), vec2(n) - 1.001);
	ivec2 i = ivec2(floor(f));
	vec2 k = f - vec2(i);
	float b = texelFetch(land, i + ivec2(1, 0), 0).r;
	float c = texelFetch(land, i + ivec2(0, 1), 0).r;
	if (k.x + k.y <= 1.0) {                                     // (GridMesh.tri_height: the drawn triangle)
		float a = texelFetch(land, i, 0).r;
		return a + k.x * (b - a) + k.y * (c - a);
	}
	float d = texelFetch(land, i + ivec2(1, 1), 0).r;
	return d + (1.0 - k.x) * (c - d) + (1.0 - k.y) * (b - d);
}

// under a whole roof (a crown catches only a share)
bool roofed(vec3 p) {
	int n = textureSize(cover_shelter, 0).x;
	if (n < 32) {
		return false;
	}
	vec2 cl = floor(p.xz / 1.25);
	vec4 s = texelFetch(cover_shelter, ivec2(mod(cl, float(n))), 0);
	return abs(s.x - cl.x) < 0.5 && abs(s.y - cl.y) < 0.5 && p.y < s.z && s.w > 0.97;
}

mat3 pose(vec3 up, float yaw, float roll) {
	vec3 fw = normalize(vec3(sin(yaw), 0.0, cos(yaw)) - up * dot(up, vec3(sin(yaw), 0.0, cos(yaw))));
	vec3 rt = normalize(cross(up, fw));
	vec3 u2 = up * cos(roll) + rt * sin(roll);
	return mat3(normalize(cross(u2, fw)), u2, fw);
}

void start() {
	uint sd = NUMBER * 7919u + uint(INDEX) * 104729u + RANDOM_SEED;
	rnd(sd);
	float r0 = rnd(sd);
	float kind = CUSTOM.x;
	float water = -1000.0;
	if (RESTART_POSITION) {
		ivec2 id = ivec2(int(rnd(sd) * float(textureSize(spots, 0).x)), 0);
		vec4 s = texelFetch(spots, id, 0);
		water = texelFetch(spots, id + ivec2(0, 1), 0).x;
		// more of them come down where a gust is passing through the crowns
		if (s.w < -0.5 || r0 > AMOUNT_RATIO * mix(0.55, 1.45, wx_gust_at(s.xz))) {
			ACTIVE = false;
		}
		TRANSFORM[3].xyz = s.xyz + (vec3(rnd(sd), rnd(sd), rnd(sd)) - 0.5) * vec3(1.6, 1.2, 1.6);
		kind = s.w;
		VELOCITY = vec3(0.0);
	} else {
		VELOCITY = vec3(rnd(sd) - 0.5, -rnd(sd), rnd(sd) - 0.5) * 1.4;      // shaken off (emit_particle): thrown a little
	}
	CUSTOM = vec4(kind, rnd(sd), 0.0, (kind > 2.5 ? 0.05 : 0.085) * mix(0.75, 1.35, rnd(sd)));
	USERDATA1 = vec4(0.0, rnd(sd) * TAU, rnd(sd) * TAU, 0.0);
	USERDATA2 = vec4(water, 0.0, 0.0, 0.0);
	// the leaf's own colour, off its tree's kind: copper, gold, olive, brown; a few still green
	vec3 c = kind < 0.5 ? mix(vec3(0.30, 0.13, 0.045), vec3(0.34, 0.21, 0.06), rnd(sd))
		: (kind < 1.5 ? mix(vec3(0.46, 0.32, 0.07), vec3(0.36, 0.27, 0.10), rnd(sd))
		: (kind < 2.5 ? mix(vec3(0.27, 0.27, 0.08), vec3(0.33, 0.28, 0.12), rnd(sd)) : vec3(0.17, 0.10, 0.05)));
	COLOR = vec4(mix(c, vec3(0.10, 0.17, 0.06), step(0.86, rnd(sd))) * mix(0.75, 1.2, rnd(sd)), 0.0);
}

void process() {
	float dt = min(DELTA, 0.05);
	vec3 p = TRANSFORM[3].xyz;
	float rs = CUSTOM.y;
	USERDATA1.w += dt;
	float front = wx_gust_at(p.xz);
	vec2 wd = wx_dir();
	float ws = wind_strength * wind_ms * mix(0.16, 0.46, front);       // (under and among the trees: a good deal less than the open wind)
	float gy = max(land_at(p.xz), USERDATA2.x) + 0.012;
	// what moves the air here: the wanderer, his horse, a blast
	vec3 kick = vec3(0.0);
	vec3 rb = p - air_body.xyz;
	rb.y *= 0.5;
	float reach = air_body.w * 1.5;
	if (air_body.w > 0.0 && air_vel.w > 1.5 && length(rb) < reach) {
		float k = 1.0 - length(rb) / reach;
		kick += (normalize(vec3(rb.x, 0.0, rb.z) + vec3(0.001)) * 0.35 + vec3(0.0, 0.45, 0.0)) * k * min(air_vel.w, 10.0) + air_vel.xyz * 0.3 * k;
	}
	if (air_blast_k > 0.001) {
		vec3 r = p - air_blast.xyz;
		float d = length(r);
		kick += (r / max(d, 0.2) * vec3(1.0, 0.5, 1.0) + vec3(0.0, 0.6, 0.0)) * 7.0 * air_blast_k * (1.0 - smoothstep(air_blast.w * 0.7, air_blast.w + 0.6, d));
	}
	bool lying = USERDATA1.x > 0.0;
	if (lying) {
		// a gale's front lifts what lies loose; so does whatever runs or bursts past
		float lift = max(ws * (0.5 + rs) - 4.6, 0.0) * 0.6;
		if (length(kick) > 0.9 || (lift > 0.0 && USERDATA2.x < -999.0)) {
			USERDATA1.x = 0.0;
			VELOCITY = kick * (0.6 + 0.6 * rs) + vec3(wd.x * lift * 1.5, 0.8 + lift, wd.y * lift * 1.5);
			p.y = gy + 0.03;
			lying = false;
		}
	}
	float yaw = USERDATA1.z;
	mat3 b;
	if (!lying) {
		// the fall: a leaf swings from side to side, quick at the bottom of each swing and hanging at its ends; the loose third roll over
		USERDATA1.y += dt * (2.0 + rs * 1.8 + min(length(VELOCITY), 6.0) * 0.45);
		USERDATA1.z += dt * (rs - 0.5) * 2.4;
		float a = USERDATA1.y;
		vec2 gl = vec2(cos(yaw), -sin(yaw));
		float heavy = CUSTOM.x > 2.5 ? 1.7 : 1.0;
		vec3 want = vec3(wd.x * ws, 0.0, wd.y * ws) + vec3(gl.x, 0.0, gl.y) * cos(a) * 0.95 / heavy
			+ vec3(0.0, -(1.05 + 0.55 * cos(2.0 * a)) * heavy * mix(1.25, 0.8, rs), 0.0);
		want.y += wind_turbulence * front * 1.6 * sin(p.x * 0.7 + p.z * 0.5 + a * 0.7);
		VELOCITY = mix(VELOCITY + kick * dt * 9.0, want, 1.0 - exp(-dt * 2.6));
		p += VELOCITY * dt;
		float roll = rs > 0.66 ? a * 1.6 : cos(a) * 0.95;
		b = pose(normalize(vec3(0.0, 1.0, 0.0) + vec3(VELOCITY.x, 0.0, VELOCITY.z) * 0.06), yaw, roll);
		gy = max(land_at(p.xz), USERDATA2.x) + 0.012;
		if (roofed(p)) {
			USERDATA1.w = max(USERDATA1.w, LIFETIME - 0.3);          // onto a roof: gone
		}
		if (p.y <= gy) {
			p.y = gy;
			USERDATA1.x = 0.001;
			CUSTOM.z = 0.0;
			VELOCITY = vec3(0.0);
		}
	}
	if (USERDATA1.x > 0.0) {
		USERDATA1.x += dt;
		p.y = gy;
		if (USERDATA2.x > -999.0 && USERDATA2.x + 0.012 >= gy - 0.0001) {
			p.xz += wd * ws * 0.03 * dt;                              // on the water it drifts
		}
		vec3 up = normalize(vec3(land_at(p.xz - vec2(0.4, 0.0)) - land_at(p.xz + vec2(0.4, 0.0)), 0.8, land_at(p.xz - vec2(0.0, 0.4)) - land_at(p.xz + vec2(0.0, 0.4))));
		CUSTOM.z = smoothstep(0.0, 0.22, USERDATA1.x);
		mat3 flat_b = pose(up, yaw, (rs - 0.5) * 0.5 + 0.05 * wind_strength * front * sin(TIME * 7.0 + rs * 40.0));
		mat3 was = mat3(normalize(TRANSFORM[0].xyz + vec3(1e-6)), normalize(TRANSFORM[1].xyz + vec3(0.0, 1e-6, 0.0)), normalize(TRANSFORM[2].xyz + vec3(0.0, 0.0, 1e-6)));
		// lie down over the way it hit, whichever face is up
		if (dot(was[1], flat_b[1]) < 0.0) {
			flat_b[1] = -flat_b[1];
			flat_b[0] = -flat_b[0];
		}
		float k = CUSTOM.z >= 1.0 ? 1.0 : 1.0 - exp(-dt * 16.0);
		vec3 y = normalize(mix(was[1], flat_b[1], k));
		vec3 z = normalize(mix(was[2], flat_b[2], k));
		z = normalize(z - y * dot(z, y));
		b = mat3(cross(y, z), y, z);
	}
	// it grows out of the crown over its first half second and is gone into the litter over its last two
	float age = USERDATA1.w;
	float sz = CUSTOM.w * smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(LIFETIME - 2.0, LIFETIME - 0.05, age));
	TRANSFORM[0].xyz = b[0] * sz;
	TRANSFORM[1].xyz = b[1] * sz;
	TRANSFORM[2].xyz = b[2] * sz;
	TRANSFORM[3].xyz = p;
	COLOR.a = sz > 0.002 ? 1.0 : 0.0;
}
