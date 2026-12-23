// THE NEAR WEATHER PARTICLES' SHAPE (weather_fx.gd pools; weather_mote.gdshader lit, weather_mote_add.gdshader additive). Each particle is a
// quad stretched ALONG ITS VELOCITY (the process material aligns the particle's Y to it) and turned about that axis to face the camera:
// a raindrop is a thin streak as long as its motion blur, a flake a small round speck that smears only as fast as it flies, a leaf a turning
// card, an ember a hot point with a short tail. Widths are clamped to about a pixel with the alpha scaled down (energy kept), so nothing
// shimmers far off, and inside `near_fade` metres of the eye a particle fades out (never a blob over the lens).
// COLOR is the process material's colour (a = opacity); INSTANCE_CUSTOM.y its age 0..1.

uniform float len = 0.4;                  // trail along the motion (m, x the particle's scale)
uniform float width = 0.004;              // half-width (m, x scale)
uniform float shape = 0.0;                // 0 streak, 1 round speck, 2 leaf card (tumbles), 3 insect (wings)
uniform float near_fade = 0.5;
uniform float spin = 0.0;                 // leaf tumble (rad/s)

global uniform sampler2D cover_shelter;   // the roofs, stalls, bridges and crowns round the wanderer (core/weather/shelter.gd)

// that map's catch at p (surface_cover.gdshaderinc cover_roofed's twin): a drop under a roof is not drawn, under a crown its share is
float mote_roofed(vec3 p) {
	int n = textureSize(cover_shelter, 0).x;
	if (n < 32) {
		return 0.0;
	}
	vec2 cl = floor(p.xz / 1.25);
	vec4 s = texelFetch(cover_shelter, ivec2(mod(cl, float(n))), 0);
	return (abs(s.x - cl.x) < 0.5 && abs(s.y - cl.y) < 0.5 && p.y < s.z) ? s.w : 0.0;
}

varying float v_a;
varying float v_age;
varying float v_seed;

void mote_vertex(inout vec3 vtx, inout vec3 nrm, mat4 model, mat4 view, mat4 proj, mat4 inv_view, vec3 cam, vec2 vps, vec4 custom, int iid, out float o_a, out float o_age, out float o_seed) {
	vec3 c = model[3].xyz;
	vec3 ax = model[1].xyz;
	float sc = length(model[0].xyz);
	ax = length(ax) > 1e-5 ? normalize(ax) : vec3(0.0, 1.0, 0.0);
	vec3 tc = cam - c;
	float dist = max(length(tc), 1e-3);
	tc /= dist;
	float seed = fract(float(iid) * 0.61803);
	o_seed = seed;
	o_age = custom.y;
	float px = dist * 2.0 / (proj[1][1] * vps.y);
	float w = width * sc;
	float we = max(w, px * 0.75);
	o_a = clamp(w / we, 0.0, 1.0) * smoothstep(near_fade * 0.45, near_fade, dist);
	if (shape < 1.5 && seed < mote_roofed(c)) {
		o_a = 0.0;                        // falling under a roof, a stall or a crown (1 Dec): rain past the eave, none under it
	}
	vec3 side = cross(ax, tc);
	side = length(side) > 1e-4 ? normalize(side) : inv_view[0].xyz;
	vec3 along = ax;
	float L = max(len * sc, we * 2.0);
	if (shape > 1.5 && shape < 2.5) {
		// a leaf: a card about its own centre, turning
		float a = TIME * spin * (0.6 + seed) + seed * 40.0;
		vec3 s2 = normalize(side * cos(a) + along * sin(a));
		vec3 a2 = normalize(cross(tc, s2));
		side = s2 * (0.35 + 0.65 * abs(cos(a * 0.7)));
		along = a2;
		L = w * 2.6;
	}
	vec3 wp = c + side * vtx.x * we * 2.0 + along * vtx.y * L;
	vtx = (view * vec4(wp, 1.0)).xyz;
	nrm = normalize((view * vec4(tc, 0.0)).xyz);
}

// the shape's coverage at UV (UV.y 0 = the head, the leading end)
float mote_cover(vec2 uv) {
	vec2 q = uv * 2.0 - 1.0;
	if (shape < 0.5) {
		float across = smoothstep(1.0, 0.15, abs(q.x));
		float ends = smoothstep(-1.0, -0.75, q.y) * smoothstep(1.0, 0.2, q.y);
		return across * ends * (1.0 - uv.y * 0.35);
	} else if (shape < 1.5) {
		// a speck with a smear: round at the head, fading along the tail
		float across = smoothstep(1.0, 0.25, abs(q.x));
		float head = smoothstep(1.0, 0.55, length(vec2(q.x, (q.y + 0.6) * 2.5)));
		float tail = across * smoothstep(1.0, -0.6, q.y) * 0.65;
		return max(head, tail);
	} else if (shape < 2.5) {
		// a leaf: an almond with a stem line
		float lf = smoothstep(1.0, 0.85, abs(q.x) + q.y * q.y * 0.9);
		return lf * (0.85 + 0.15 * step(0.08, abs(q.x)));
	}
	// an insect: a slim dark body and two narrow wings that beat (a locust, not a confetti cross)
	float body = smoothstep(0.2, 0.08, abs(q.x)) * smoothstep(1.0, 0.45, abs(q.y));
	float fl = 0.5 + 0.5 * sin(TIME * 70.0 + v_seed * 60.0);
	vec2 wq = vec2(abs(q.x) - 0.42, q.y * 0.9 + (abs(q.x) - 0.2) * (0.7 * fl - 0.25));
	float wing = smoothstep(1.0, 0.45, length(wq * vec2(1.5, 2.6))) * (0.25 + 0.4 * fl);
	return max(body, wing);
}
