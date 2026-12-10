shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/vfx/real/real_layer.gdshaderinc"
// A SURFACE of the real-FX kit: a ring, an arc, a tube, a cone or a dome wearing the textured layer (real_layer.gdshaderinc).
// One flat grid mesh for all of them: the vertex shader bends it into a surface of revolution from four numbers, so the same
// pooled node is a shock ring on the ground, a pillar of fire, a vortex funnel or a ward's dome, and its shape can change
// through its life. U runs round the axis (the node's Y), V along the profile: outward on a ring, up a tube.
// The host (real_host.gd) scales the node (unit shapes) and drives `life`.

instance uniform vec4 shape = vec4(0.6, 1.0, 0.0, 6.2831853);   // radius at v = 0, at v = 1, height, arc (radians; 2 pi closes it)
instance uniform vec4 form = vec4(0.0, 0.0, 0.0, 0.0);           // bulge (1: a dome's profile), twist (radians over v), fresnel (+ soft silhouette, - bright rim)

vec3 surf(vec2 uv) {
	float th = (uv.x - 0.5) * shape.w + form.y * uv.y;
	float kr = mix(uv.y, 1.0 - cos(uv.y * 1.5707963), form.x);
	float ky = mix(uv.y, sin(uv.y * 1.5707963), form.x);
	float rr = mix(shape.x, shape.y, kr);
	return vec3(sin(th) * rr, shape.z * ky, -cos(th) * rr);
}

void vertex() {
	vec3 p = surf(UV);
	vec3 du = surf(UV + vec2(0.01, 0.0)) - p;
	vec3 dv = surf(UV + vec2(0.0, 0.01)) - p;
	vec3 n = cross(dv, du);
	NORMAL = length(n) > 1e-7 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	VERTEX = p;
}

void fragment() {
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fk = form.z >= 0.0 ? mix(1.0, smoothstep(0.0, 0.55, ndv), form.z) : mix(1.0, 0.1 + 1.7 * pow(max(0.0, 1.0 - ndv), 2.2), -form.z);
	vec4 o = real_layer(UV, fk, -VERTEX.z, SCREEN_UV, INV_PROJECTION_MATRIX);
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
