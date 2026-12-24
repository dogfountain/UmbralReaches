shader_type particles;
// WHAT DRIPS (weather_drips.gd): one drop a particle, from a point under a crown or off an eave down to what lies under it, where it
// bursts. `points` (two rows): row 0 = where it lets go (world xyz) and the height it lands at (w); row 1 = how far round the point it may
// start (x, z) and how long it hangs there first (y, s). On the wanderer (`worn` 1) a point is a place on his hood or shoulders in the
// emitter's own frame and the drop is born bursting: the rain striking him.
// weather_drip.gdshader draws it from CUSTOM: x the height it lands at, y the seconds it still hangs, z the seconds since it landed
// (0 in the air), w its own random; COLOR.g its speed (m/s).
uniform sampler2D points : filter_nearest, repeat_disable;
uniform int count = 0;
uniform vec2 push = vec2(0.0);            // the wind's pull on a falling drop (m/s2, world xz)
uniform float worn = 0.0;
uniform float burst_s = 0.24;             // how long the burst lasts

float h11(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / float(0x7fffffff);
}

void start() {
	uint s = NUMBER * 1973u + INDEX * 9277u + RANDOM_SEED;
	float a = h11(s);
	float b = h11(s + 17u);
	float c = h11(s + 101u);
	VELOCITY = vec3(0.0);
	COLOR = vec4(1.0);
	if (count <= 0) {
		ACTIVE = false;
	} else {
		int i = min(int(a * float(count)), count - 1);
		vec4 p = texelFetch(points, ivec2(i, 0), 0);
		vec4 j = texelFetch(points, ivec2(i, 1), 0);
		vec3 at = p.xyz + vec3((b - 0.5) * 2.0 * j.x, 0.0, (c - 0.5) * 2.0 * j.z);
		TRANSFORM = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(at, 1.0));
		CUSTOM = vec4(p.w, j.y * (0.4 + b), worn > 0.5 ? 0.0001 : 0.0, c);
	}
}

void process() {
	if (CUSTOM.z > 0.0) {
		CUSTOM.z += DELTA;
		VELOCITY = vec3(0.0);
		if (CUSTOM.z > burst_s) {
			ACTIVE = false;
		}
	} else if (CUSTOM.y > 0.0) {
		CUSTOM.y -= DELTA;
	} else {
		VELOCITY += vec3(push.x, -9.8, push.y) * DELTA;
		if (TRANSFORM[3].y + VELOCITY.y * DELTA <= CUSTOM.x) {
			TRANSFORM[3].y = CUSTOM.x;
			VELOCITY = vec3(0.0);
			CUSTOM.z = 0.0001;
		}
	}
	COLOR.g = length(VELOCITY);
}
