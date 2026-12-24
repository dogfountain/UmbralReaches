shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/vfx/real/real_layer.gdshaderinc"
#include "res://core/weather/wx_haze.gdshaderinc"
// A CARD of the real-FX kit: one quad wearing the textured layer (real_layer.gdshaderinc). Three ways to stand:
//   0  facing the lens (a starburst at a hit, a splat), turned by `roll`
//   1  a STRIP from the node to node + axis.xyz, turned round that line to face the lens (a lightning stroke, a beam, a trail):
//      V runs along it, the node's scale is its width
//   2  in the node's own plane (a mark laid on a wall, a rift standing in the air)
// The host (real_host.gd) places and scales the node and drives `life`.

instance uniform vec4 axis = vec4(0.0, 0.0, 0.0, 0.0);      // xyz: a strip's far end, from the node (world); w: the way it stands
instance uniform float roll = 0.0;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	if (axis.w < 0.5) {
		float cs = cos(roll);
		float sn = sin(roll);
		vec2 v = VERTEX.xy * vec2(s, length(MODEL_MATRIX[1].xyz));
		vec2 q = vec2(v.x * cs - v.y * sn, v.x * sn + v.y * cs);
		VERTEX = c + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
		MODELVIEW_MATRIX = VIEW_MATRIX;
	} else if (axis.w < 1.5) {
		float len = max(length(axis.xyz), 1e-4);
		vec3 dir = axis.xyz / len;
		vec3 side = cross(dir, INV_VIEW_MATRIX[3].xyz - (c + axis.xyz * 0.5));
		float sl = length(side);
		side = sl > 1e-5 ? side / sl : INV_VIEW_MATRIX[0].xyz;
		float t = VERTEX.y + 0.5;
		UV = vec2(VERTEX.x + 0.5, t);
		VERTEX = c + dir * t * len + side * VERTEX.x * s;
		MODELVIEW_MATRIX = VIEW_MATRIX;
	}
}

void fragment() {
	vec4 o = real_layer(UV, 1.0, -VERTEX.z, SCREEN_UV, INV_PROJECTION_MATRIX);
	o *= fog_through(length(VERTEX)) * wx_through(VERTEX, INV_VIEW_MATRIX);        // (premultiplied: colour and cover fade together)
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
