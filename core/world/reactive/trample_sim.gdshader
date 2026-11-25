shader_type canvas_item;
render_mode blend_disabled;
// One step of the trample field (trample_sim.gd), drawn into a float SubViewport and ping-ponged with its twin: new = old
// decayed, then every stamp this step lays its push (away from the segment it moved along) and its flattening, keeping the larger.
// The texture is a torus 64 m across (u = fract(x / 64)): each texel works out the world spot nearest the camera that maps
// to it, so a trail written ahead of the walker is still there when he comes back round, and one 64 m behind is long gone.
// RGBA16F: R,G the lean (signed), B the flattening (0..1), A the trodden TRAIL in snow, ash and mud (0..1: the weather cover's
// surface_cover.gdshaderinc presses its snow down along it; it fills back in over minutes, faster while snow falls: keep_trail).

uniform sampler2D prev : filter_linear;
uniform vec2 cam_xz = vec2(0.0);
uniform float win = 64.0;
uniform float keep_lean = 0.9;       // per step: exp(-dt / lean_tau)
uniform float keep_flat = 0.99;      // per step: exp(-dt / flat_tau)
uniform float keep_trail = 0.999;    // per step: exp(-dt / trail_tau)
uniform vec4 seg[16];                // x0 z0 x1 z1 (where the pusher was, where it is)
uniform vec4 prm[16];                // radius, lean strength (0 = unused), flatten, trail

void fragment() {
	vec4 p = texture(prev, UV);
	vec3 cur = vec3(p.rg * keep_lean, p.b * keep_flat);
	float trail = p.a * keep_trail;
	vec2 w = UV * win;
	vec2 pw = w + win * round((cam_xz - w) / win);
	// the texels at the window's rim (past what the shaders read, 29 m) are wiped each step, so a trail written 64 m behind is
	// never there to slide in ahead: nothing pops when the camera moves and the torus wraps
	if (distance(pw, cam_xz) > 30.0) {
		cur = vec3(0.0);
		trail = 0.0;
	}
	for (int i = 0; i < 16; i++) {
		float s = prm[i].y;
		if (s <= 0.0) {
			continue;
		}
		vec2 a = seg[i].xy;
		vec2 b = seg[i].zw;
		vec2 ab = b - a;
		float len2 = dot(ab, ab);
		float h = len2 > 0.0001 ? clamp(dot(pw - a, ab) / len2, 0.0, 1.0) : 1.0;
		vec2 c = a + ab * h;
		vec2 d = pw - c;
		float dist = length(d);
		float r = prm[i].x;
		if (dist >= r) {
			continue;
		}
		float f = 1.0 - smoothstep(0.0, r, dist);
		vec2 dir = dist > 0.001 ? d / dist : (len2 > 0.0001 ? normalize(vec2(-ab.y, ab.x)) : vec2(0.0, 1.0));
		vec2 lean = dir * f * s;
		if (dot(lean, lean) > dot(cur.xy, cur.xy)) {
			cur.xy = lean;
		}
		cur.z = max(cur.z, f * prm[i].z);
		trail = max(trail, (1.0 - smoothstep(r * 0.12, r * 0.42, dist)) * prm[i].w);
	}
	COLOR = vec4(cur, trail);
}
