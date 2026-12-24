// A FISH LEAPING, worked out alike by the fish (fish.gdshader) and by the two rings it leaves (ripple.gdshader): the same INSTANCE_CUSTOM row
// (x period s, y phase 0..1, z the fish's length m) on the same origin gives the same leap at the same moment, with no script between them.
const float LEAP_T = 0.78;               // seconds out of the water
const float LEAP_L = 3.0;                // its reach over the water, in fish lengths
const float LEAP_H = 1.35;               // and its height

float leap_h(float n) { return fract(sin(n * 91.345) * 47453.5453); }

// t: seconds since this leap began; at: its middle, off the origin (m); dir: which way it goes; on: 1 if it leaps this time round
void leap(vec4 c, float time, out float t, out vec2 at, out vec2 dir, out float on) {
	float cyc = time / max(c.x, 1.0) + c.y;
	float k = floor(cyc);
	t = fract(cyc) * max(c.x, 1.0);
	float id = c.y * 17.3 + mod(k, 977.0) * 7.13;
	float a = leap_h(id) * TAU;
	dir = vec2(cos(a), sin(a));
	at = (vec2(leap_h(id + 3.1), leap_h(id + 5.7)) * 2.0 - 1.0) * 0.9;
	on = step(0.45, leap_h(id + 9.0));
}
