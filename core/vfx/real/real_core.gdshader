shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://core/weather/wx_haze.gdshaderinc"
#include "res://core/vfx/additive_fog.gdshaderinc"
// The HDR core of the real-FX kit: a tiny over-bright point (white-hot centre, a soft halo, an optional anamorphic streak)
// that blooms through the locked glow (intensity 0.62, bloom 0.06, threshold 1.15: do not change). A camera-facing quad on a
// pooled MeshInstance3D, one material for every core; the host drives `k` (brightness, over 1 on purpose) and `col` per frame.
// Soft against geometry (depth fade), thin in front of the lens.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec3 col = vec3(3.0, 1.5, 0.5);     // the halo's HDR colour
instance uniform vec3 white = vec3(3.4, 3.2, 3.6);   // the centre's
instance uniform float k = 0.0;                      // brightness
instance uniform float star = 0.0;                   // 0..1 anamorphic streak across the core

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 world = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float halo = pow(max(0.0, 1.0 - r), 3.0);
	float core = exp(-r * r * 30.0);
	float streak = exp(-abs(q.y) * 22.0) * exp(-abs(q.x) * 2.4) * star;
	float cross_ = exp(-abs(q.x) * 30.0) * exp(-abs(q.y) * 3.0) * star * 0.5;
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float scene_z = -vp.z / vp.w;
	float soft_f = clamp((scene_z - (-VERTEX.z)) / 0.5, 0.0, 1.0);
	float lens = smoothstep(0.3, 1.5, -VERTEX.z);
	float edge = 1.0 - smoothstep(0.85, 1.0, r);
	vec3 c = col * (halo * 0.9 + streak * 1.4 + cross_) + white * core * 2.0;
	// (30 Nov, the visuals audit VIS-13: drawn with fog_disabled, a far hit in mist was as bright as a near one. Now fogged by the
	// engine, with the whole fade in ALPHA (core/vfx/additive_fog.gdshaderinc), so clear air draws exactly as before and the fog
	// reaches only the pixels the core lights)
	vec4 o = add_rgba(c * k * soft_f * lens * edge);
	ALBEDO = o.rgb;
	ALPHA = o.a;
	ALPHA *= wx_through(VERTEX, INV_VIEW_MATRIX);        // (its own share of a storm's haze: wx_haze.gdshaderinc)
}
