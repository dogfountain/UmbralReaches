shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
// Shaped ability energy (core/vfx/cast_fx.gd): the one material every signature effect is built from,
// the way modern action games build their abilities. A colour ramp from a deep fringe through the
// skill's hue to a white-hot core, turbulence that flows through it, a dissolve that eats it from its
// thin parts as it dies (`progress` 0 -> 1), and a soft fade where it meets the world.
//   style 0  orb / dome      bright rim, turbulent wisps inside, a hot core flash as it is born
//   style 1  slash crescent  UV.x along the arc (1 = the leading edge), UV.y across the band
//   style 2  crystal shard   hard faceted glow, brighter at the silhouette
//   style 3  beam / pillar   a hot core along the axis, energy flowing along UV.y

uniform vec3 color : source_color = vec3(0.7, 0.3, 1.6);
uniform vec3 deep : source_color = vec3(0.12, 0.02, 0.35);
uniform float energy = 3.0;
uniform int style = 0;
uniform float noise_scale = 2.5;
uniform vec3 flow = vec3(0.0, 0.8, 0.0);
uniform float soft = 0.35;
uniform float core = 1.0;          // the white flash at an orb's birth (flares 1, big domes 0)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
instance uniform float progress = 0.0;
instance uniform float seed = 0.0;

varying vec3 lp;
varying float cam_in;               // 1 when the camera is inside the (unit) sphere: a dome round the player

float h3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float n3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * n3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 4.1);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	lp = VERTEX;
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	cam_in = 1.0 - smoothstep(0.8, 1.1, length(cam));
}

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fres = 1.0 - ndv;
	float f = fbm(lp * noise_scale + flow * TIME + vec3(seed * 17.0));
	float body = 0.0;
	if (style == 0) {
		float born = 1.0 - smoothstep(0.0, 0.25, progress);
		body = pow(fres, 1.6) * 1.35 + smoothstep(0.45, 0.85, f) * 0.5 * ndv + born * pow(ndv, 4.0) * 1.6 * core * (1.0 - cam_in);
		body *= 1.0 - 0.75 * cam_in;      // from inside a dome only its far wall shows, thin
	} else if (style == 1) {
		float across = abs(UV.y - 0.5) * 2.0;
		float band = 1.0 - smoothstep(0.35, 1.0, across);
		float trail = pow(clamp(UV.x, 0.0, 1.0), 0.75);
		float lead = smoothstep(0.8, 0.97, UV.x) * (1.0 - smoothstep(0.0, 0.85, across));
		body = band * (0.3 + 0.7 * trail) * (0.6 + 1.0 * f) + lead * 2.4;
	} else if (style == 2) {
		body = 0.16 + pow(fres, 2.0) * 1.25 + f * 0.25;    // dark crystal, burning at its edges
	} else {
		float pulse = fbm(vec3(UV.x * 5.0, UV.y * 7.0 - TIME * 5.0, seed));
		body = (pow(ndv, 3.0) * 1.5 + pow(fres, 2.0) * 0.35) * (0.5 + pulse);
	}
	// the dissolve: the noise eats it from its thin parts first as it dies
	float erode = smoothstep(progress * 1.2 - 0.2, progress * 1.2 + 0.02, f + 0.1);
	float k = body * erode;
	vec3 col = mix(deep, color, smoothstep(0.05, 0.55, k));
	float peak = max(max(color.r, color.g), color.b);
	col = mix(col, vec3(peak * 1.15), smoothstep(0.95, 1.7, k));
	// soft where it meets the opaque world (reverse-z, Godot 4.3+)
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = max(-sv.z / sv.w + VERTEX.z, 0.0);
	float s = smoothstep(0.0, soft, gap);
	ALBEDO = col * energy;
	float lens = smoothstep(0.8, 3.0, -VERTEX.z);     // nothing burns a white sheet across the view up close
	ALPHA = clamp(k * s * lens, 0.0, 1.0);
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
