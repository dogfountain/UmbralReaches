// WHAT PUSHES A PLANT (24 Dec): the wanderer (push_pos), everything that walks or strikes the ground (the trample field: foes, horses, blows,
// core/world/reactive) and a spell's blast (AirPush's globals). The grass has read the first two all along; the bushes did until they were
// remodelled in Blender and stood like iron since. `g` is how free the point is: 0 at the root .. 1 at the tip. The bark and the leaf
// cards of one plant call these with the same point and g, so leaves stay on their twigs.
#ifndef UMBRAL_FLORA_PUSH_INC
#define UMBRAL_FLORA_PUSH_INC
#include "res://core/world/reactive/trample.gdshaderinc"
global uniform vec3 push_pos;
global uniform vec4 air_blast;           // centre xyz, the front's radius now (core/weather/air_push.gd)
global uniform float air_blast_k;        // its strength now (0 none)

// the blast's front bows a plant away from it, and it shudders as the air closes again
vec3 flora_blast(vec3 wp, float g) {
	if (air_blast_k < 0.001 || g < 0.01) {
		return vec3(0.0);
	}
	vec3 r = wp - air_blast.xyz;
	float d = length(r);
	float k = air_blast_k * (1.0 - smoothstep(air_blast.w - 1.4, air_blast.w + 0.2, d)) / (1.0 + d * 0.18);
	return vec3(r.x, 0.0, r.z) / max(d, 0.3) * k * g * (0.42 + 0.14 * sin(TIME * 34.0 + d * 2.5));
}

// a bush parts round a body and leans out of a trodden way
vec3 flora_push(vec3 wp, vec3 org, float g, vec3 cam) {
	if (g < 0.01) {
		return vec3(0.0);
	}
	vec3 off = vec3(0.0);
	vec2 to = wp.xz - push_pos.xz;
	float d = length(to);
	if (d < 1.3 && abs(org.y - push_pos.y) < 2.2) {
		float f = 1.0 - d / 1.3;
		off.xz += to / max(d, 0.12) * f * f * (3.0 - 2.0 * f) * smoothstep(0.0, 0.12, d) * 0.62;
	}
	vec3 tr = trample_at(wp.xz, cam);
	off.xz += tr.xy * 0.34;
	float lat = length(off.xz);
	off.y -= lat * lat * 0.45 + tr.z * 0.1;
	return off * g;
}
#endif
