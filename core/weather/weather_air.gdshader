shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// THE AIR (weather_fx.gd; Luke, 24 Nov: "weather needs to be triple a", the lead's review: "no rain streaks at all"). ONE full-screen pass
// that draws everything that falls or blows through the air beyond arm's length, in DEPTH LAYERS instead of brute particle counts:
//   DROP LAYERS   `layers` cylinders round the camera (radius r0, 2 r0, 4 r0 ...). Each is intersected analytically along the view ray and
//                 holds a field of drops: rain and sleet streaks stretched along their motion, snow and ash flakes, glowing embers, hail,
//                 insects. A drop's place is a hash of its cell in a frame that FALLS with the drops (travel, wrapped by the script) and
//                 slants with the crosswind seen on screen (slant = crosswind / fall), so every drop moves with real speed and the field
//                 never repeats. Layers behind the scene's depth are skipped (soft over 8 %), so rain stops at walls and roofs.
//                 Width is clamped to a pixel with the alpha scaled down (energy kept): far drops thin to a veil, never alias.
//   SHEETS        two far layers of streaked noise: the curtains of rain (or snow, ash, dust) hanging over the land, swept round by the
//                 wind in bands, lit by every flash.
//   HAZE          the air between the layers, integrated per segment with wind-streaked noise: the whiteout of a blizzard, the dust wall,
//                 the ash murk, the rain mist, a fog bank hugging the ground.
// Premultiplied output (ALBEDO is what it adds, ALPHA what it covers). One draw, no screen copy (the depth texture only).
// Uniforms are eased by the script every frame; the node hides itself when there is nothing to draw.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

uniform int layers = 5;
uniform float r0 = 1.6;
uniform float dens = 0.0;                 // drops 0..1
uniform int mode = 0;                     // 0 streak (rain, sleet, hail), 1 flake (snow, ash, grit), 2 glow (embers), 3 insect
uniform vec4 pcol : source_color = vec4(0.6, 0.7, 0.85, 0.35);
uniform float glow_e = 0.0;               // mode 2: how hot an ember burns (bloom)
uniform float travel = 0.0;               // metres the drops have fallen (script, wrapped at 256 m)
uniform float fall_sign = 1.0;            // 1 falls, -1 rises (embers)
uniform float slant = 0.0;                // crosswind on screen / fall speed
uniform float slen = 0.5;                 // the trail along the motion (m): the motion blur
uniform float rad = 0.0025;               // half-width (m)
uniform float cw0 = 0.02;                 // cell width (radians round the camera)
uniform float ch = 1.0;                   // cell height (m; a power of two)
uniform float wob = 0.0;                  // flakes wander (m)
uniform float sheets = 0.0;               // the far curtains 0..1
uniform vec4 scol : source_color = vec4(0.5, 0.56, 0.66, 0.3);
uniform float clump = 0.0;                // a swarm: drops gather in drifting clouds
uniform float yaw = 0.0;                  // the camera's unwrapped yaw (rad): the field stays put when the view turns
uniform vec3 amb : source_color = vec3(0.3, 0.35, 0.45);
uniform float flash = 0.0;
uniform float haze_gain = 2.0;            // the murk glows with the light it scatters (moon, sky, lamps): pale, never a black veil
uniform float drop_gain = 2.2;            // drops and curtains catch more of the light than the haze between them (they are lit from every side)
uniform vec3 flash_col : source_color = vec3(0.8, 0.85, 1.0);
uniform float clock = 0.0;
// haze
uniform vec3 hcol : source_color = vec3(0.2, 0.22, 0.3);
uniform float hden = 0.0;                 // extinction per metre
uniform float hmax = 0.9;
uniform float hlow = 0.0;                 // 0 everywhere .. 1 hugs the ground (fog bank)
uniform float hstreak = 0.0;              // wind-blown streaks and rolls in it
uniform vec2 hwind = vec2(0.0);           // xz m/s
uniform float hground = 0.0;              // world y of the ground under the camera

float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float seg(vec2 p, vec2 b, out float q) {
	float bb = max(dot(b, b), 1e-8);
	q = clamp(dot(p, b) / bb, 0.0, 1.0);
	return length(p - b * q);
}

// haze extinction at world point p
float haze_at(vec3 p) {
	float s = hden;
	if (hstreak > 0.001) {
		vec2 wd = normalize(hwind + vec2(1e-4, 0.0));
		vec2 w2 = vec2(dot(p.xz, wd), dot(p.xz, vec2(-wd.y, wd.x)));
		float sp = length(hwind);
		float n = texture(noise, vec2(w2.x * 0.006 - clock * sp * 0.006, w2.y * 0.03 + p.y * 0.05)).r;
		float n2 = texture(noise, vec2(w2.x * 0.02 - clock * sp * 0.02, w2.y * 0.09 - p.y * 0.11)).r;
		s *= mix(1.0, clamp((n * 0.7 + n2 * 0.3) * 2.2 - 0.45, 0.0, 2.0), hstreak);
	}
	if (hlow > 0.001) {
		float ht = 400.0 * pow(0.0125, hlow);         // 400 m scale height .. 5 m (a bank lying on the ground)
		s *= exp(-max(p.y - hground, 0.0) / ht);
	}
	return s;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 vh = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 vpos = vh.xyz / vh.w;
	float sd = min(length(vpos), 400.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(normalize(vpos), 0.0)).xyz);
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	vec3 fw3 = -INV_VIEW_MATRIX[2].xyz;
	vec2 f2 = normalize(fw3.xz + vec2(1e-5, 0.0));
	vec2 r2 = vec2(-f2.y, f2.x);
	float th = atan(dot(rd.xz, r2), dot(rd.xz, f2));
	float hl = max(length(rd.xz), 0.04);
	float pxa = 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);     // radians per pixel
	vec3 lit = amb + flash_col * flash * 0.6;

	vec3 C = vec3(0.0);
	float T = 1.0;
	float prev = 0.0;
	float sl = sqrt(1.0 + slant * slant);
	float ly = slen / sl * fall_sign;                  // the trail's height (above a falling drop, below a rising one)
	vec2 tail = vec2(-slant * ly, ly);

	int nl = layers + 2;
	for (int i = 0; i < 9; i++) {
		if (i >= nl) {
			break;
		}
		bool sheet = i >= layers;
		float R = r0 * exp2(float(i)) * (sheet ? 1.4 : 1.0);
		float t = R / hl;
		// the haze from the last layer to this one (or to the scene)
		if (hden > 0.0) {
			float e = min(t, sd);
			if (e > prev) {
				vec3 pm = ro + rd * (prev + e) * 0.5;
				float a = 1.0 - exp(-haze_at(pm) * (e - prev));
				C += T * a * hcol * lit * haze_gain;
				T *= 1.0 - a;
				prev = e;
			}
		}
		if (t >= sd || T < 0.02) {
			break;
		}
		float occ = smoothstep(0.0, 0.08 * t + 0.3, sd - t);
		vec3 p = ro + rd * t;
		float u = R * (yaw + th);
		float vr = p.y - ro.y;
		float xs = u + slant * vr;
		float ys = p.y + travel;
		if (sheet) {
			if (sheets <= 0.001 || dens <= 0.001) {
				continue;
			}
			float n = texture(noise, vec2(xs * 0.045, ys * 0.0021)).r * 0.6 + texture(noise, vec2(xs * 0.11 + 0.3, ys * 0.006)).r * 0.4;
			if (mode == 3) {
				// a swarm far off is a living cloud, not a curtain: blotches that boil and drift
				n = texture(noise, vec2(xs * 0.012 + clock * 0.015, (p.y - travel) * 0.02 + clock * 0.01)).r * 0.7
					+ texture(noise, vec2(xs * 0.04 - clock * 0.03, p.y * 0.06)).r * 0.3;
			}
			float streak = smoothstep(0.42, 0.85, n);
			float band = smoothstep(0.32, 0.72, texture(noise, vec2((yaw + th) * 0.55 + clock * 0.012 + float(i) * 0.37, 0.21 + clock * 0.004)).r);
			float hgt = 1.0 - smoothstep(30.0, 150.0, p.y - hground);
			float a = scol.a * sheets * dens * occ * (0.25 + 0.75 * streak) * (0.35 + 0.65 * band) * hgt;
			vec3 c = scol.rgb * lit * drop_gain * (0.8 + 0.4 * streak);
			if (mode == 2) {
				C += T * c * a * glow_e;
			} else {
				C += T * a * c;
				T *= 1.0 - a;
			}
			continue;
		}
		if (dens <= 0.001) {
			continue;
		}
		// in the falling frame a drop's trail has no width (x' is constant along the motion): a cell must hold only the drop's
		// own sheared width and its wander, so with a hard slant (a blizzard) the cells widen instead of losing their drops
		float wob_l = min(wob, 0.02 * R);
		float mx = rad * sl + wob_l;
		float cw = max(cw0 * R, mx * 3.0);
		float cx = floor(xs / cw);
		float stag = h12(vec2(cx, float(i) * 7.13));
		float yy = ys / ch + stag;
		vec2 cell = vec2(cx, floor(yy));
		float hh = h12(cell + float(i) * 17.31);
		float dk = dens;
		if (clump > 0.001) {
			float m = texture(noise, vec2(u * 0.012 + clock * 0.02, p.y * 0.03 - clock * 0.015)).r;
			dk *= mix(1.0, smoothstep(0.38, 0.7, m) * 1.7, clump);
		}
		if (hh > dk) {
			continue;
		}
		float h2 = h12(cell * 1.37 + 4.1);
		float h3 = h12(cell * 0.71 + 9.7);
		float lx = mx + h2 * max(cw - 2.0 * mx, 0.0);
		float my = rad + max(ly, 0.0);
		float my2 = rad + max(-ly, 0.0);
		float lyh = my2 + h3 * max(ch - my - my2, 0.0);
		vec2 d = vec2(fract(xs / cw) * cw - lx, fract(yy) * ch - lyh);
		if (wob_l > 0.0) {
			d.x -= sin(clock * (1.3 + h2 * 1.7) + h3 * 31.0) * wob_l;
			d.y -= cos(clock * (1.1 + h3 * 1.3) + h2 * 17.0) * wob_l * 0.3;
		}
		vec2 duv = vec2(d.x - slant * d.y, d.y);           // back from the falling frame to the cylinder's metres
		float q;
		float dist = seg(duv, tail, q);
		float pw = t * pxa;
		float w = rad;
		float we = max(w, pw * 0.7);
		float a = smoothstep(we * 1.25, we * 0.2, dist) * (w / we) * occ;
		if (a <= 0.001) {
			continue;
		}
		if (mode == 0) {
			a *= smoothstep(0.0, 0.2, q) * smoothstep(1.0, 0.7, q) * 0.85 + 0.15 * (1.0 - q);
			a *= mix(0.75, 1.0, smoothstep(1.5, 4.0, t));          // a drop at arm's length is a faint blur, not a bar across the view
			a *= pcol.a * (0.55 + 0.45 * h2);
			C += T * a * pcol.rgb * lit * drop_gain;
			T *= 1.0 - a;
		} else if (mode == 1) {
			a *= pcol.a * mix(1.0, 1.0 - q, 0.6) * (0.6 + 0.4 * h3);
			C += T * a * pcol.rgb * lit * drop_gain;
			T *= 1.0 - a;
		} else if (mode == 2) {
			float fl = 0.55 + 0.45 * sin(clock * (9.0 + h2 * 14.0) + h3 * 40.0);
			float life = smoothstep(0.0, 0.25, fract(clock * 0.21 + hh * 5.0)) * smoothstep(1.0, 0.6, fract(clock * 0.21 + hh * 5.0));
			C += T * a * (1.0 - q * 0.8) * pcol.rgb * glow_e * fl * life;
		} else {
			float wing = 0.65 + 0.35 * sin(clock * 70.0 + hh * 300.0);
			a *= pcol.a * wing;
			C += T * a * pcol.rgb * lit * drop_gain;
			T *= 1.0 - a;
		}
	}
	// the haze beyond the last layer, to the scene (the sky takes it to 400 m)
	if (hden > 0.0 && sd > prev && T > 0.02) {
		float mid = mix(prev, sd, 0.35);
		float a = 1.0 - exp(-haze_at(ro + rd * mid) * (sd - prev));
		C += T * a * hcol * lit * haze_gain;
		T *= 1.0 - a;
	}
	float A = 1.0 - T;
	if (hden > 0.0 && A > hmax) {
		float k = hmax / A;
		C *= k;
		A = hmax;
	}
	ALBEDO = C;
	ALPHA = clamp(A, 0.0, 1.0);
}
