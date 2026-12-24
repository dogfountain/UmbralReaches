// THE WIND ON WHAT HANGS IN THE AIR (smoke, dust, embers): how far a particle of age `t` seconds has been carried from where still air
// would have it. It takes up the wind over its first half second and then goes with it, so a column rises off its fire and bends over,
// the older the farther. For draw shaders (the engine's own particle motion cannot read the weather's globals); the kit's own motion
// shader (core/vfx/real/real_motion.gdshader) takes air_speed() instead. `share` 0..1: how much of the wind reaches it (none under a roof).
#ifndef UMBRAL_DRIFT_INC
#define UMBRAL_DRIFT_INC
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform vec2 wind_gust;
global uniform float wx_shear;

// m/s a hand above the ground: 0.4 on a clear night (strength 0.2), 3.2 in a gale
float air_speed() {
	return 3.2 * pow(max(wind_strength, 0.0), 1.3) + 1.5 * wx_shear;
}

vec3 air_drift(float t, float share) {
	float went = t - 0.6 * (1.0 - exp(-t / 0.6));
	float gust = 1.0 + 0.16 * sin(wind_gust.y * 0.45) + 0.08 * sin(wind_gust.y * 1.13 + 1.7);
	return vec3(wind_dir.x, 0.0, wind_dir.y) * (air_speed() * went * share * gust);
}
#endif
