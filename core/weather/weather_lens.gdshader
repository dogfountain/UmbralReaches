shader_type canvas_item;
render_mode blend_mix;
// RAIN ON THE LENS, done subtly (weather_fx.gd; the lead's review: "the lens drops read as soft white blobs smeared over the frame").
// Small SHARP droplets that refract the frame behind them (each is a tiny lens: the world seen through it upside down and shrunk, a thin
// dark rim, one pin-point highlight), a few bigger drops that gather and run down leaving a thin wet trail, beads that bead up and dry.
// A FEW drops (28 Nov; Luke: "it feels attached to the screen instead of actual rain"): a downpour put about two thousand beads on the
// glass, each with a white pin-point: a screen of dots fixed to the view. A wet lens holds a hundred or so in a monsoon, forty in a
// thunderstorm, and their highlight is half what it was; two or three drops run.
// Reads the screen (one copy of the frame), so it is drawn only while there is rain on the glass and only at High
// (Medium and Low draw no lens drops). `lens` 0 clear .. 1 a downpour; `clock` the script's seconds.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float lens = 0.0;
uniform float clock = 0.0;
uniform float aspect = 1.78;
uniform vec2 px = vec2(0.0008, 0.00125);   // one pixel in UV

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// a field of beads: x,y = the refraction offset (UV), z = the coverage, w = the highlight
vec4 beads(vec2 uv, float cells, float rmin, float rmax, float amount, float t) {
	vec2 g = vec2(uv.x * aspect, uv.y) * cells;
	vec2 id = floor(g);
	float h = h12(id);
	float life = fract(t * (0.03 + 0.04 * h12(id + 7.0)) + h * 9.0);
	if (h > amount) {
		return vec4(0.0);
	}
	vec2 c = vec2(0.2 + 0.6 * h12(id + 3.1), 0.2 + 0.6 * h12(id + 5.3));
	float r = mix(rmin, rmax, h12(id + 1.7)) * smoothstep(0.0, 0.05, life) * (1.0 - smoothstep(0.75, 1.0, life));
	vec2 d = (fract(g) - c) / cells;                      // in screen-height units
	d.x /= 1.0;
	float dist = length(d);
	if (dist > r || r <= 0.0) {
		return vec4(0.0);
	}
	vec2 nrm = d / r;                                     // -1..1 across the bead
	float z = sqrt(max(1.0 - dot(nrm, nrm), 0.0));
	vec2 off = -nrm * r * 2.2 * (1.0 - z * 0.4);          // a tiny lens: the frame behind it flipped and pulled in
	float cover = smoothstep(r, r * 0.86, dist);
	float hl = smoothstep(0.32, 0.0, length(nrm - vec2(-0.35, -0.45))) * z;
	return vec4(off.x / aspect, off.y, cover, hl);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (lens <= 0.002) {
		COLOR = vec4(0.0);
	} else {
		vec4 b = beads(uv, 46.0, 0.0022, 0.0055, lens * 0.015, clock);
		vec4 b2 = beads(uv + vec2(0.31, 0.17), 22.0, 0.004, 0.009, lens * 0.05, clock * 0.8);
		if (b2.z > b.z) {
			b = b2;
		}
		// running drops: a few columns where a gathered drop slides down, its trail a faint smear
		float cols = 13.0;
		float cx = floor(uv.x * cols);
		float ch = h12(vec2(cx, 91.0));
		float run = 0.0;
		vec2 roff = vec2(0.0);
		if (ch < lens * 0.2) {
			float sp = 0.07 + 0.08 * h12(vec2(cx, 3.0));
			float head = fract(clock * sp + ch * 7.0) * 1.3 - 0.15;
			float xw = (fract(uv.x * cols) - 0.5 - 0.15 * sin(uv.y * 23.0 + ch * 9.0)) / cols * aspect;
			float dy = uv.y - head;
			float rr = 0.006;
			float drop = smoothstep(rr, rr * 0.7, length(vec2(xw, dy * 0.8)));
			float trail = smoothstep(0.0015, 0.0005, abs(xw)) * smoothstep(0.0, -0.25, dy) * step(dy, 0.0) * 0.5;
			run = max(drop, trail);
			roff = vec2(-xw * 1.6, -abs(dy) * 0.0) * drop + vec2(xw * 0.4, 0.0) * trail;
		}
		float cover = max(b.z, run);
		vec2 off = b.xy * b.z + roff;
		vec3 behind = textureLod(screen_tex, uv + off, 0.0).rgb;
		vec3 base = textureLod(screen_tex, uv, 0.0).rgb;
		vec3 col = mix(base, behind * 1.06 + 0.012, cover);
		// a thin dark rim and a pin-point highlight
		float rim = cover * (1.0 - cover) * 2.6;
		col *= 1.0 - rim * 0.45;
		col += vec3(0.9, 0.95, 1.0) * b.w * 0.28;
		COLOR = vec4(col, clamp(cover + b.w, 0.0, 1.0));
	}
}
