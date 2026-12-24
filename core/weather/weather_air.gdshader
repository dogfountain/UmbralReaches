shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// THE AIR (weather_fx.gd; Luke, 24 Nov: "weather needs to be triple a", the lead's review: "no rain streaks at all"). ONE full-screen pass
// that draws everything that falls or blows through the air beyond arm's length, in DEPTH LAYERS instead of brute particle counts:
//   DROP LAYERS   `layers` cylinders round the camera (radius r0, 2 r0, 4 r0 ...). Each is intersected analytically along the view ray and
//                 holds a field of drops: rain and sleet streaks stretched along their motion, snow and ash flakes, glowing embers, hail,
//                 insects. THE FIELD STANDS IN THE WORLD (28 Nov; Luke: "it feels attached to the screen instead of actual rain"): a
//                 drop's place is a hash of its cell in WORLD metres (across: the world's own metres along the tangent of its part of
//                 the sky, sixteen parts round the compass, each layer's lattice turned so no two seams line up and drops fading out
//                 at a seam; up: world height in a frame that FALLS with the drops, `travel`). So a step sideways slides the near
//                 layer far across the view and the far one hardly at all (parallax), a run sends the near rain streaming past, and
//                 turning or tilting the view moves nothing. Before, across was the ANGLE round the camera: the whole field walked with
//                 the wanderer. The wind slants and carries each part of the sky by its own share (`wdrift`): looked at across the
//                 wind the rain leans, looked at along it the rain falls straight. Layers behind the scene's depth are skipped (soft
//                 over 8 %), so rain stops at walls and roofs. Width is clamped to a pixel with the alpha scaled down (energy kept):
//                 far drops thin to a veil, never alias. NO TWO DROPS ALIKE (Luke: "it looks cartoonish"): each has its own length,
//                 size, lean and brightness (many faint, a few bright), a soft round profile, and near the eye it is out of focus:
//                 wide and faint, never a hard bar across the view.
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
uniform float travel = 0.0;               // metres the drops have fallen (script, wrapped at 512 m)
uniform float fall_sign = 1.0;            // 1 falls, -1 rises (embers)
uniform vec2 wdrift = vec2(0.0);          // the wind's push on the drops, world xz (m/s): it slants and carries them
uniform float fall_speed = 9.0;           // m/s the field falls at (what `travel` is the sum of)
uniform float slen = 0.5;                 // the trail along the motion (m): the motion blur
uniform float rad = 0.0025;               // half-width (m)
uniform float cw0 = 0.02;                 // cell width (radians round the camera)
uniform float ch = 1.0;                   // cell height (m; a power of two)
uniform float wob = 0.0;                  // flakes wander (m)
uniform float sheets = 0.0;               // the far curtains 0..1
uniform vec4 scol : source_color = vec4(0.5, 0.56, 0.66, 0.3);
uniform float clump = 0.0;                // a swarm: drops gather in drifting clouds
uniform float yaw = 0.0;                  // the camera's unwrapped yaw (rad): the far curtains stay put when the view turns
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
uniform vec2 hdir = vec2(1.0, 0.0);       // the wind's direction (xz, unit)
uniform vec2 hphase = vec2(0.0);          // the streaks' place at the eye, metres along and across the wind, SUMMED by the script (wrapped at 500 m, a whole number of the noise at every scale below)
uniform vec2 slant_off = vec2(0.0);       // metres (xz) the drops' field has shifted as the eye rose and sank under their slant (summed)
uniform float hground = 0.0;              // world y of the ground under the camera

// THE AIR ANSWERS THE BODY (core/weather/air_push.gd; 28 Nov): the wanderer's body holds the drops aside, wider the faster he goes,
// and drags a wake; a spell blast throws a ring of air out. Each drop layer is looked up where its drops CAME from (p - the push),
// so the field stretches open round him instead of drops passing through him, and inside the body or a blast's heart it thins.
global uniform vec4 air_body;             // centre xyz, reach (m; 0 none)
global uniform vec4 air_vel;              // velocity xyz, speed
global uniform vec4 air_blast;            // centre xyz, the front's radius now
global uniform float air_blast_k;         // its strength now (0 none)
global uniform sampler2D cover_shelter;   // the roofs, stalls, bridges and crowns round the wanderer (core/weather/shelter.gd): no drop under them
uniform float push_k = 1.0;               // how far this kind swerves (weather_fx.gd: rain and hail 0.25, they are heavy; flakes, ash, embers 1)

vec3 air_disp(vec3 p, out float core) {
	vec3 d = vec3(0.0);
	core = 0.0;
	if (air_body.w > 0.0) {
		vec3 r = p - air_body.xyz;
		r.y = max(abs(r.y) - 0.75, 0.0);      // a body is a capsule: as tall as he is, then a reach above his head and below his feet
		float R = air_body.w;
		float k = exp(-dot(r, r) / (R * R));
		vec2 o = r.xz / max(length(r.xz), 0.08);
		d.xz += o * k * R * (0.3 + 0.04 * min(air_vel.w, 10.0)) * push_k;
		d += air_vel.xyz * k * 0.07 * push_k; // the wake: what he passes is dragged after him (0.7 m at a 10 m/s dash)
		core = max(core, k * smoothstep(0.3, 3.0, air_vel.w + 0.6) * mix(0.6, 1.0, push_k));
	}
	if (air_blast_k > 0.001) {
		vec3 r = p - air_blast.xyz;
		float dist = length(r);
		float front = air_blast.w;
		float wdt = front * 0.35 + 0.5;
		float band = exp(-(dist - front) * (dist - front) / (wdt * wdt));
		float inside = 1.0 - smoothstep(0.0, front, dist);
		d += r / max(dist, 0.08) * air_blast_k * (band * 1.2 + inside * 0.6) * push_k;
		core = max(core, air_blast_k * inside);
	}
	return d;
}

const float SECTORS = 16.0;               // the parts of the sky a drop layer is cut in (each has its own world axis)
const float SECT_W = 0.39269908;          // TAU / SECTORS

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

// haze extinction at world point p, `dist` metres along the view ray. The wind's streaks thin out from 60 m (1 Dec: one sample
// per long far segment painted the streak noise over the sky as hard parallel bands in a tornado or a gale); their mean is kept
float haze_at(vec3 p, vec2 eye, float dist) {
	float s = hden;
	float sk = hstreak * (1.0 - smoothstep(60.0, 200.0, dist));
	s *= mix(1.0, 0.65, hstreak - sk);
	if (sk > 0.001) {
		vec2 o = p.xz - eye;
		vec2 w2 = vec2(dot(o, hdir), dot(o, vec2(-hdir.y, hdir.x))) + hphase;
		float n = texture(noise, vec2(w2.x * 0.006, w2.y * 0.03 + p.y * 0.05)).r;
		float n2 = texture(noise, vec2(w2.x * 0.02, w2.y * 0.09 - p.y * 0.11)).r;
		s *= mix(1.0, clamp((n * 0.7 + n2 * 0.3) * 2.2 - 0.45, 0.0, 2.0), sk);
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
	float az = atan(rd.z, rd.x);                       // the ray's own bearing in the world
	float fsp = max(fall_speed, 0.01);
	float cslant = clamp(dot(wdrift, r2) / fsp, -3.0, 3.0);      // (the far curtains: the crosswind as the camera faces it)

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
				float a = 1.0 - exp(-haze_at(pm, ro.xz, (prev + e) * 0.5) * (e - prev));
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
		if (sheet) {
			if (sheets <= 0.001 || dens <= 0.001) {
				continue;
			}
			// (a curtain a hundred metres off: the angle round the camera is its place, a step does not move it)
			// (a curtain leans at most ~50 degrees: a slow fall in a gale leaned it to 3:1, its streaks lay across the sky as bands)
			float xs = R * (yaw + th) + clamp(cslant, -1.2, 1.2) * (p.y - ro.y);
			float ys = p.y + travel;
			float n = texture(noise, vec2(xs * 0.045, ys / 512.0)).r * 0.6 + texture(noise, vec2(xs * 0.11 + 0.3, ys * 3.0 / 512.0)).r * 0.4;      // (whole turns in `travel`'s 512 m: no jump where it wraps)
			if (mode == 3) {
				// a swarm far off is a living cloud, not a curtain: blotches that boil and drift
				n = texture(noise, vec2(xs * 0.012 + clock * 0.015, (p.y - travel) * 10.0 / 512.0 + clock * 0.01)).r * 0.7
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
		// this part of the sky's own world axis (its tangent at the part's middle): the drops stand along it in the world's metres
		float so = float(i) * 0.37 * SECT_W;
		float sk = floor((az - so) / SECT_W + 0.5);
		float azk = sk * SECT_W + so;
		float sfade = 1.0 - smoothstep(0.75, 1.0, abs(az - azk) / (0.5 * SECT_W));
		if (sfade <= 0.001) {
			continue;
		}
		vec2 ax = vec2(-sin(azk), cos(azk));
		sk = mod(sk, SECTORS);
		float slant = clamp(dot(wdrift, ax) / fsp, -3.0, 3.0);
		float sl = sqrt(1.0 + slant * slant);
		float acore;
		p -= air_disp(p, acore);
		// (the lean pivots at the eye: about the sea's level a gust swung the whole field sideways, 60 m up in the hills most of all)
		float xs = dot(p.xz, ax) + slant * (p.y - ro.y) + dot(slant_off, ax);
		float ys = p.y + travel;
		// near the eye a drop is out of focus: wider and fainter by as much (a camera in rain shows no hard lines at arm's length)
		float nearf = clamp(1.0 - (t - 1.2) / 5.0, 0.0, 1.0);
		float blur = 1.0 + 2.5 * nearf * nearf;
		// in the falling frame a drop's trail has no width (x' is constant along the motion): a cell must hold only the drop's
		// own sheared width and its wander, so with a hard slant (a blizzard) the cells widen instead of losing their drops
		float wob_l = min(wob, 0.02 * R);
		// the cell is sized for the layer's most blurred drop (its nearest point, t = R), never by this pixel's own blur (30 Nov; Luke:
		// "rain is broken, the particles are jank"): with `blur` here the cell width changed down the screen with t, and against a
		// world-sized xs (hundreds of metres) floor(xs / cw) swept through cells: the drops fell apart into rings and arcs that crawled
		// as the camera moved (the field was right only near the world's origin)
		float nf_r = clamp(1.0 - (R - 1.2) / 5.0, 0.0, 1.0);
		float mx = rad * 1.5 * (1.0 + 2.5 * nf_r * nf_r) * sl + wob_l;      // (the largest drop's)
		float cw = max(cw0 * R, mx * 3.0);
		float cx = floor(xs / cw);
		float stag = h12(vec2(cx, float(i) * 7.13 + sk * 1.91));
		float yy = ys / ch + stag;
		// (rows wrap every 256 m, half of `travel`'s turn: the field is the same field when the script's sum wraps)
		vec2 cell = vec2(cx, mod(floor(yy), 256.0 / ch));
		float hh = h12(cell + float(i) * 17.31 + sk * 5.77);
		float dk = dens * (1.0 - 0.85 * acore);
		int shn = textureSize(cover_shelter, 0).x;
		if (shn >= 32) {           // (1 Dec) under a roof, a stall or a crown in the shelter map: thinned by its catch
			vec2 rc = floor(p.xz / 1.25);
			vec4 rs = texelFetch(cover_shelter, ivec2(mod(rc, float(shn))), 0);
			dk *= (abs(rs.x - rc.x) < 0.5 && abs(rs.y - rc.y) < 0.5 && p.y < rs.z) ? 1.0 - rs.w : 1.0;
		}
		if (clump > 0.001) {
			float m = texture(noise, vec2(xs * 0.012 + clock * 0.02, p.y * 0.03 - clock * 0.015)).r;
			dk *= mix(1.0, smoothstep(0.38, 0.7, m) * 1.7, clump);
		}
		if (hh > dk) {
			continue;
		}
		float h2 = h12(cell * 1.37 + 4.1);
		float h3 = h12(cell * 0.71 + 9.7);
		float h4 = fract((h2 + h3) * 5.37);
		// its own length (a streak's: 0.55 to 1.45 of the kind's) and its own lean, a degree or two off its neighbours'
		float ly = slen * (mode == 0 ? 0.55 + 0.9 * h4 : 1.0) / sl * fall_sign;
		ly = clamp(ly, -max(ch - 3.0 * rad, 0.0), max(ch - 3.0 * rad, 0.0));
		vec2 tail = vec2(-slant * ly + (h2 - 0.5) * 0.07 * abs(ly), ly);
		float lx = mx + h2 * max(cw - 2.0 * mx, 0.0);
		float my = rad * 1.5 + max(ly, 0.0);
		float my2 = rad * 1.5 + max(-ly, 0.0);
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
		float w = rad * (mode == 0 ? 0.8 + 0.4 * h4 : 0.6 + 0.9 * h4);      // flakes come in sizes
		float we = max(w * blur, pw * 0.7);
		float g = dist / we;
		if (g > 1.7) {
			continue;
		}
		float a = exp(-1.8 * g * g) * (w / we) * occ * sfade;      // a soft round profile, its light kept when it is spread
		if (a <= 0.001) {
			continue;
		}
		if (mode == 0) {
			a *= smoothstep(0.0, 0.2, q) * smoothstep(1.0, 0.7, q) * 0.85 + 0.15 * (1.0 - q);
			a *= mix(0.75, 1.0, smoothstep(1.5, 4.0, t));          // a drop at arm's length is a faint blur, not a bar across the view
			a = min(a * pcol.a * (0.3 + 1.4 * h2 * h2), 1.0);      // many faint, a few bright (the mean is what it was)
			C += T * a * pcol.rgb * lit * drop_gain;
			T *= 1.0 - a;
		} else if (mode == 1) {
			a = min(a * pcol.a * mix(1.0, 1.0 - q, 0.6) * (0.4 + 0.8 * h3), 1.0);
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
		float a = 1.0 - exp(-haze_at(ro + rd * mid, ro.xz, mid) * (sd - prev));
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
