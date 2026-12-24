shader_type particles;
// The kit's one motion shader (core/vfx/real/real_fx.gd). Every pooled emitter of the kit runs this: smoke, dust, sparks, embers and
// debris differ only in the uniforms their pool slot sets before a play (no shader or material is made per cast).
//   start():   a point, sphere or ring in the emitter's place; a velocity in a cone round `aim`.
//   process(): gravity, buoyancy (`lift`, fading with age), drag, a cheap swirl (sines of the particle's own place and time:
//              no texture, no curl field), a pull toward `centre` (sparks drawn in), and a bounce on the flat ground
//              `ground_y` (arcs are computed here, no physics bodies).
// What the draw shaders read (INSTANCE_CUSTOM):
//   stretch_mode on  : xyz = the velocity (a spark is stretched along it), w = age 0..1
//   stretch_mode off : x = spin angle, y = a per-particle seed, z = base size (smoke and debris), w = age 0..1
// COLOR: r = a brightness variation, g = this particle's share of the life (it dies early at that share), b = a seed.
// Ages are normalised to the particle's own span, so a draw shader fades the same however long the emitter lives.

uniform vec3 aim = vec3(0.0, 1.0, 0.0);      // the cone's axis (world)
uniform float cone = 0.6;                    // its half angle (rad)
uniform vec2 speed = vec2(2.0, 6.0);         // initial speed range (m/s)
uniform vec3 gravity = vec3(0.0, -9.8, 0.0);
uniform float drag = 0.0;                    // 1/s
uniform float lift = 0.0;                    // buoyancy: m/s^2 up, fading to 0 with age
uniform float swirl = 0.0;                   // swirl acceleration (m/s^2)
uniform float swirl_freq = 0.8;
uniform float radius = 0.0;                  // spawn inside a box of this half size
uniform float ring = 0.0;                    // > 0: spawn on a horizontal ring of this radius instead
uniform float ring_out = 0.0;                // ring: extra outward speed (m/s)
uniform float flat_k = 0.0;                  // 0..1: squash the vertical velocity (a dust skirt hugs the ground)
uniform float pull = 0.0;                    // m/s^2 toward `centre` (negative pushes away)
uniform vec3 centre = vec3(0.0);
uniform vec2 size = vec2(0.2, 0.4);          // metres
uniform float grow = 1.0;                    // size at the end of life, times the base (smoke billows)
uniform float ground_y = -10000.0;           // world height of the floor under the effect
uniform float bounce = 0.0;                  // 0 = stops dead, 0.4 = a lively spark
uniform float friction = 0.6;                // horizontal speed kept at an impact
uniform float life_var = 0.5;                // how early the shortest-lived particle dies (0 = all live the full span)
uniform float spin = 1.0;
uniform float wind_k = 0.0;                  // 0..1: how much of the night's wind takes it (0 under a roof: the host)
uniform bool stretch_mode = false;
uniform bool mesh_mode = false;               // a real mesh per particle (real_chunk.gdshader): the transform carries its tumble

#include "res://core/vfx/drift.gdshaderinc"

uint hash(uint x) {
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = (x >> uint(16)) ^ x;
	return x;
}

float rand_from_seed(inout uint seed) {
	int k;
	int s = int(seed);
	if (s == 0) {
		s = 305420679;
	}
	k = s / 127773;
	s = 16807 * (s - k * 127773) - 2836 * k;
	if (s < 0) {
		s += 2147483647;
	}
	seed = uint(s);
	return float(seed % uint(65536)) / 65535.0;
}

void start() {
	uint seed = hash(NUMBER + uint(1) + RANDOM_SEED);
	float a = rand_from_seed(seed) * 6.2831853;
	float u = rand_from_seed(seed);
	float sp = mix(speed.x, speed.y, rand_from_seed(seed));
	float r1 = rand_from_seed(seed);
	float r2 = rand_from_seed(seed);
	float r3 = rand_from_seed(seed);
	float r4 = rand_from_seed(seed);
	vec3 dir = normalize(aim);
	vec3 t = vec3(1.0, 0.0, 0.0);
	if (abs(dir.y) < 0.99) {
		t = normalize(cross(dir, vec3(0.0, 1.0, 0.0)));
	}
	vec3 b = cross(dir, t);
	float cz = mix(1.0, cos(cone), u);
	float sz = sqrt(max(0.0, 1.0 - cz * cz));
	vec3 d = dir * cz + (t * cos(a) + b * sin(a)) * sz;
	vec3 pos = vec3(0.0);
	vec3 vel = d * sp;
	if (ring > 0.0) {
		float ra = rand_from_seed(seed) * 6.2831853;
		vec3 rad = vec3(cos(ra), 0.0, sin(ra));
		pos = rad * ring * (0.9 + 0.2 * r3);
		vel += rad * ring_out * (0.6 + 0.8 * r2);
	} else if (radius > 0.0) {
		vec3 rv = vec3(r1, r2, r3) * 2.0 - 1.0;
		pos = rv * radius;
	}
	vel.y *= 1.0 - 0.85 * flat_k;
	float s = mix(size.x, size.y, r4);
	vec3 o = EMISSION_TRANSFORM[3].xyz + pos;
	TRANSFORM = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(o, 1.0));
	VELOCITY = vel;
	COLOR = vec4(0.75 + 0.25 * r1, mix(1.0 - life_var, 1.0, r2), r3, 1.0);
	if (stretch_mode) {
		CUSTOM = vec4(vel, 0.0);
	} else {
		CUSTOM = vec4(r1 * 6.2831853, r3, s, 0.0);
	}
}

void process() {
	float age = CUSTOM.w;
	vec3 v = VELOCITY;
	vec3 p = TRANSFORM[3].xyz;
	v += gravity * DELTA;
	v.y += lift * (1.0 - age) * DELTA;
	if (swirl > 0.0) {
		float sd = COLOR.b * 40.0;
		v += vec3(
			sin(p.y * swirl_freq + TIME * 1.7 + sd),
			sin(p.x * swirl_freq * 0.7 + p.z * swirl_freq * 0.9 + TIME * 1.3 + sd * 1.7) * 0.35,
			cos(p.y * swirl_freq * 1.1 + TIME * 1.5 + sd * 2.3)) * swirl * DELTA;
	}
	if (pull != 0.0) {
		vec3 to = centre - p;
		float l = length(to);
		if (l > 0.05) {
			v += to / l * pull * DELTA;
		}
	}
	// the drag is against the AIR, and the air moves: smoke and embers bend away down the wind (they rose straight up through a gale)
	vec3 wind = vec3(wind_dir.x, 0.0, wind_dir.y) * air_speed() * wind_k;
	v = wind + (v - wind) * exp(-drag * DELTA);
	p += v * DELTA;
	if (p.y < ground_y) {
		p.y = ground_y;
		if (v.y < 0.0) {
			if (-v.y > 1.0) {
				v = vec3(v.x * friction, -v.y * bounce, v.z * friction);
			} else {
				v = vec3(v.x * (1.0 - 5.0 * DELTA), 0.0, v.z * (1.0 - 5.0 * DELTA));
			}
		}
	}
	VELOCITY = v;
	float s = TRANSFORM[0].x;
	if (!stretch_mode) {
		s = CUSTOM.z * mix(1.0, grow, sqrt(clamp(age, 0.0, 1.0)));
	}
	TRANSFORM = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(p, 1.0));
	if (mesh_mode) {
		// a turn of CUSTOM.x round the particle's own axis (Rodrigues): a stone tumbles in three dimensions
		vec3 ax = normalize(vec3(COLOR.b * 2.0 - 1.0, COLOR.r * 4.0 - 3.5, fract(COLOR.b * 7.31) * 2.0 - 1.0));
		float c = cos(CUSTOM.x);
		float sn = sin(CUSTOM.x);
		float ic = 1.0 - c;
		TRANSFORM = mat4(
			vec4(vec3(c + ax.x * ax.x * ic, ax.y * ax.x * ic + ax.z * sn, ax.z * ax.x * ic - ax.y * sn) * s, 0.0),
			vec4(vec3(ax.x * ax.y * ic - ax.z * sn, c + ax.y * ax.y * ic, ax.z * ax.y * ic + ax.x * sn) * s, 0.0),
			vec4(vec3(ax.x * ax.z * ic + ax.y * sn, ax.y * ax.z * ic - ax.x * sn, c + ax.z * ax.z * ic) * s, 0.0), vec4(p, 1.0));
	}
	float na = age + DELTA / (LIFETIME * COLOR.g);
	if (stretch_mode) {
		CUSTOM = vec4(v, na);
	} else {
		CUSTOM = vec4(CUSTOM.x + (COLOR.b - 0.5) * spin * DELTA, CUSTOM.y, CUSTOM.z, na);
	}
	if (na >= 1.0) {
		ACTIVE = false;
	}
}
