#[compute]
#version 450

// THE NIGHT'S GRADE BEFORE THE TONEMAP (30 Nov, the visuals audit VIS-1, the long-term half; world/post/grade_hdr.gd runs it).
// grade.gdshader does its hue pull, saturation, split tone and contrast on the 8-bit screen after AgX: the darks were already
// quantised there, and the curve could only stretch the few codes left. This does the same steps on the HDR scene colour (16-bit
// float) before the tonemap, so nothing is clipped or banded by them; grade.gdshader then skips those steps (`pre_tonemap`).
// The masks (warm, teal, violet, the pull's fade with value) were tuned on display values: here they read the scene colour
// encoded with a 2.2 gamma, a fair stand-in below ~0.8 (scene 0.18 grey -> 0.46; AgX puts it near 0.42), and the colour goes back
// to linear after. Over 1 (fires, the moon) it is left as it is apart from the hue steps. black_crush is not applied here: AgX's
// toe does that job in this space. OFF by default: switched on by project setting umbral/rendering/grade_pre_tonemap or
// --grade-hdr, once it has been looked at in a run (fix2_l3_render.md).

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform image2D color_image;

// 32 floats (128 bytes, the guaranteed push constant size), in grade_hdr.gd PARAMS order
layout(push_constant, std430) uniform Params {
	vec2 size;
	float hue_pull;
	float pull_lit;
	float band_lo;
	float band_hi;
	float saturation;
	float warm_saturation;
	float split_amount;
	float contrast;
	float pivot;
	float highlight_gain;
	float warm_min_v;
	float warm_lean_lo;
	float warm_lean;
	float violet_protect;
	float green_lo;
	float warm_protect;
	float jewel;
	float jewel_min_s;
	vec4 shadow_tint;          // w unused
	vec4 mid_tint;
	float high_r;
	float high_g;
	float high_b;
	float pad0;
} p;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 a = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(a.xyw, c.r), vec4(c.r, a.yzx), step(a.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 k = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(k - 1.0, 0.0, 1.0), c.y);
}
float wrapd(float a) { return a - 360.0 * round(a / 360.0); }

void main() {
	ivec2 uv = ivec2(gl_GlobalInvocationID.xy);
	if (uv.x >= int(p.size.x) || uv.y >= int(p.size.y)) {
		return;
	}
	vec4 src = imageLoad(color_image, uv);
	vec3 lin = max(src.rgb, vec3(0.0));
	vec3 col = pow(lin, vec3(1.0 / 2.2));          // the display stand-in the masks were tuned on

	// the same steps as grade.gdshader lines "warm" .. "contrast" (keep the two in step)
	vec3 hsv = rgb2hsv(col);
	float h = hsv.x * 360.0;
	float warm = smoothstep(8.0, 16.0, h) * (1.0 - smoothstep(58.0, 66.0, h))
		* smoothstep(0.12, 0.35, hsv.y) * smoothstep(p.warm_min_v, p.warm_min_v + 0.28, hsv.z);
	warm = max(warm, smoothstep(0.62, 0.9, hsv.z) * smoothstep(0.015, 0.08, col.r - col.b) * step(col.g, col.r * 1.08));
	warm = max(warm, smoothstep(p.warm_lean_lo, p.warm_lean_lo + 0.3, col.r / max(col.b, 1e-3))
		* step(col.g, col.r * 1.05) * smoothstep(0.03, 0.09, hsv.z) * p.warm_lean);
	float hr = h > 180.0 ? h - 360.0 : h;
	warm = max(warm, smoothstep(-26.0, -18.0, hr) * (1.0 - smoothstep(10.0, 16.0, hr))
		* smoothstep(0.5, 0.65, hsv.y) * smoothstep(0.28, 0.45, hsv.z));
	float teal = smoothstep(p.green_lo - 12.0, p.green_lo, h) * (1.0 - smoothstep(188.0, 200.0, h))
		* smoothstep(0.18, 0.4, hsv.y) * smoothstep(0.1, 0.3, hsv.z);
	float d_lo = wrapd(p.band_lo - h);
	float d_hi = wrapd(p.band_hi - h);
	float dh = abs(d_lo) < abs(d_hi) ? d_lo : d_hi;
	dh = (h >= p.band_lo && h <= p.band_hi) ? 0.0 : dh;
	float violet = smoothstep(244.0, 252.0, h) * (1.0 - smoothstep(296.0, 304.0, h))
		* smoothstep(0.55, 0.7, hsv.y) * smoothstep(0.45, 0.65, hsv.z) * p.violet_protect;
	float k = (1.0 - warm * p.warm_protect) * (1.0 - teal) * (1.0 - violet);
	float green_k = smoothstep(70.0, 100.0, h) * (1.0 - smoothstep(150.0, 170.0, h));
	float jw = p.jewel * smoothstep(0.035, 0.12, hsv.z) * (1.0 - smoothstep(0.32, 0.62, hsv.z)) * smoothstep(p.jewel_min_s, p.jewel_min_s + 0.2, hsv.y);
	hsv.y = min(hsv.y * mix(p.saturation, p.warm_saturation, warm) * (1.0 - 0.24 * green_k) * (1.0 + jw * (1.0 - 0.5 * green_k)), 1.0);
	vec3 kept = hsv2rgb(hsv);
	float hp = p.hue_pull * mix(1.0, p.pull_lit, smoothstep(0.08, 0.34, hsv.z));
	col = kept;
	if (dh != 0.0 && k > 0.0) {
		vec3 pulled = hsv2rgb(vec3(fract((h + dh * hp) / 360.0), hsv.y, hsv.z));
		col = mix(kept, pulled, k);
	}
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 tint = mix(p.shadow_tint.rgb, p.mid_tint.rgb, smoothstep(0.0, 0.32, l));
	tint = mix(tint, vec3(p.high_r, p.high_g, p.high_b), smoothstep(0.42, 0.88, l));
	col = mix(col, l * tint * 2.35, p.split_amount * (1.0 - warm) * (1.0 - teal) * (1.0 - violet));
	// contrast on luminance about the pivot, below 1 only (HDR highlights are the tonemap's)
	float lc = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 1e-5);
	if (lc < 1.0) {
		float lt = lc < p.pivot ? p.pivot * pow(lc / p.pivot, p.contrast)
			: 1.0 - (1.0 - p.pivot) * pow(max(1.0 - lc, 0.0) / (1.0 - p.pivot), p.contrast);
		lt += p.highlight_gain * smoothstep(0.35, 0.9, lc) * (1.0 - lc);
		col *= lt / lc;
	}
	imageStore(color_image, uv, vec4(pow(max(col, vec3(0.0)), vec3(2.2)), src.a));
}
