"""Generate the skill-effect textures (art/textures/vfx/*.png) for the real-FX kit (core/vfx/real).
Greyscale shape, flow and erosion maps, a simulated smoke/fire flipbook, a lightning strip and the ground decals.
Nothing here carries colour: the shaders tint by element (real_palette.gd), the way PoE keeps one painted grey
texture per layer and colours it in the material (docs/skills_aaa/basis.md).

Needs numpy only (the PNGs are written with zlib). The system python3 has no numpy on this Mac; Blender's own does:
  "/Applications/Blender 5.app/Contents/Resources/5.3/python/bin/python3.13" tools/gen_vfx_textures.py [name ...]
Names: noise flow shape bolt flip decals (default: all). Deterministic (seeded). Then import:
  godot --headless --path . --import --quit      (never two imports at once)
"""
import os, struct, sys, zlib
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'art', 'textures', 'vfx')
TAU = 2.0 * np.pi


# --- png ---------------------------------------------------------------------------------------------------------------------
def save(name, arr):
	"""arr: HxW (grey), HxWx3 or HxWx4, floats 0..1."""
	a = (np.clip(np.asarray(arr, np.float64), 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
	h, w = a.shape[:2]
	ct = {1: 0, 3: 2, 4: 6}[1 if a.ndim == 2 else a.shape[2]]
	raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], axis=1).tobytes()

	def chunk(tag, data):
		return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
	os.makedirs(OUT, exist_ok=True)
	path = os.path.join(OUT, name + '.png')
	with open(path, 'wb') as f:
		f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, ct, 0, 0, 0))
			+ chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
	print('wrote', os.path.relpath(path), a.shape)


# --- tiling noise ------------------------------------------------------------------------------------------------------------
def grid(n, m=None):
	y, x = np.mgrid[0:(m or n), 0:n]
	return (x + 0.5) / n, (y + 0.5) / (m or n)


def lerp(a, b, t):
	return a + (b - a) * t


def sstep(a, b, x):
	t = np.clip((x - a) / (b - a + 1e-12), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def norm01(a):
	return (a - a.min()) / (a.max() - a.min() + 1e-12)


def perlin(u, v, cx, cy, seed):
	"""Gradient noise at texture coords u, v (any shape), tiling with cx by cy cells. About -0.7..0.7."""
	rng = np.random.default_rng(seed)
	ang = rng.random((cy, cx)) * TAU
	gx, gy = np.cos(ang), np.sin(ang)
	x, y = u * cx, v * cy
	xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
	xf, yf = x - xi, y - yi

	def g(ix, iy, dx, dy):
		return gx[iy % cy, ix % cx] * dx + gy[iy % cy, ix % cx] * dy
	sx = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
	sy = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
	return lerp(lerp(g(xi, yi, xf, yf), g(xi + 1, yi, xf - 1, yf), sx),
		lerp(g(xi, yi + 1, xf, yf - 1), g(xi + 1, yi + 1, xf - 1, yf - 1), sx), sy)


def fbm(u, v, cx, cy, seed, octaves=5, gain=0.5, ridged=False):
	s, amp, tot = 0.0, 1.0, 0.0
	for o in range(octaves):
		p = perlin(u, v, cx * 2 ** o, cy * 2 ** o, seed + o * 131)
		if ridged:
			p = 1.0 - np.abs(p) * 2.0
		s, tot, amp = s + amp * p, tot + amp, amp * gain
	return s / tot


def worley(u, v, cx, cy, seed):
	"""F1 and F2 cell distances (in cells), tiling."""
	rng = np.random.default_rng(seed)
	pts = rng.random((cy, cx, 2))
	x, y = u * cx, v * cy
	xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
	d1 = np.full(x.shape, 9.0)
	d2 = np.full(x.shape, 9.0)
	for oy in (-1, 0, 1):
		for ox in (-1, 0, 1):
			ix, iy = xi + ox, yi + oy
			p = pts[iy % cy, ix % cx]
			d = np.hypot(x - (ix + p[..., 0]), y - (iy + p[..., 1]))
			d2 = np.minimum(d2, np.maximum(d1, d))
			d1 = np.minimum(d1, d)
	return d1, d2


def blur(img, sigma, wrap=True):
	"""Gaussian blur by FFT (sigma in pixels). Not wrapping: the image is padded with its edge first."""
	if not wrap:
		p = int(sigma * 3) + 1
		return blur(np.pad(img, p, mode='edge'), sigma)[p:-p, p:-p]
	h, w = img.shape
	fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None, :]
	return np.fft.ifft2(np.fft.fft2(img) * np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))).real


def stroke(img, pts, w0, w1, amp=1.0):
	"""Draw a polyline (pixel coords, Nx2) into img by max, its half-width tapering w0 -> w1, anti-aliased."""
	h, w = img.shape
	n = len(pts) - 1
	for i in range(n):
		a, b = pts[i], pts[i + 1]
		wa, wb = lerp(w0, w1, i / n), lerp(w0, w1, (i + 1) / n)
		r = max(wa, wb) + 1.5
		x0, x1 = int(max(0, min(a[0], b[0]) - r)), int(min(w, max(a[0], b[0]) + r + 1))
		y0, y1 = int(max(0, min(a[1], b[1]) - r)), int(min(h, max(a[1], b[1]) + r + 1))
		if x1 <= x0 or y1 <= y0:
			continue
		yy, xx = np.mgrid[y0:y1, x0:x1]
		d = b - a
		t = np.clip(((xx - a[0]) * d[0] + (yy - a[1]) * d[1]) / (d @ d + 1e-9), 0.0, 1.0)
		dist = np.hypot(xx - (a[0] + t * d[0]), yy - (a[1] + t * d[1]))
		val = np.clip(lerp(wa, wb, t) + 0.5 - dist, 0.0, 1.0) * amp
		img[y0:y1, x0:x1] = np.maximum(img[y0:y1, x0:x1], val)


def normal_from(height, strength):
	"""A tangent-space normal map (RGB 0..1) from a height field."""
	dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
	dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
	l = np.sqrt(dx * dx + dy * dy + 1.0)
	return np.dstack([-dx / l * 0.5 + 0.5, dy / l * 0.5 + 0.5, 1.0 / l * 0.5 + 0.5])


# --- noise pack: what every layer erodes and distorts by ------------------------------------------------------------------------
def gen_noise():
	n = 256
	u, v = grid(n)
	soft = norm01(fbm(u, v, 4, 4, 11))                                      # R: soft cloud
	d1a, _ = worley(u, v, 6, 6, 21)
	d1b, _ = worley(u, v, 13, 13, 22)
	billow = norm01(1.0 - (0.65 * d1a + 0.35 * d1b * 1.6))                    # G: puffy cells (smoke erosion)
	wu = u + 0.06 * fbm(u, v, 3, 3, 31)
	veins = norm01(fbm(wu, v, 4, 4, 32, 5, 0.55, ridged=True)) ** 2.2        # B: thin veins
	d1, d2 = worley(u + 0.03 * fbm(u, v, 6, 6, 41), v + 0.03 * fbm(u, v, 6, 6, 42), 9, 9, 43)
	crackle = sstep(0.0, 0.32, d2 - d1)                                       # A: cells with dark seams
	save('noise_pack', np.dstack([soft, billow, veins, crackle]))


# --- flow pack: four tiling patterns, all running along V (the scroll direction) ---------------------------------------------
def gen_flow():
	n = 512
	u, v = grid(n)
	# R fire: licks. Ridged noise stretched along V, bent sideways by a slow warp, so the ridges read as tongues.
	wx = 0.10 * fbm(u, v, 3, 2, 101, 3) + 0.035 * fbm(u, v, 9, 5, 102, 2)
	f1 = fbm(u + wx, v, 7, 2, 103, 5, 0.55, ridged=True)
	f2 = fbm(u + wx * 1.6, v, 13, 3, 104, 4, 0.5, ridged=True)
	fire = norm01(sstep(0.45, 0.95, norm01(f1)) * (0.55 + 0.45 * norm01(f2)) + 0.25 * norm01(fbm(u, v, 5, 2, 105)))
	fire = fire ** 1.25
	# G wisp: smoke tendrils. fbm warped twice by itself, then its ridges: curling threads.
	q1, q2 = fbm(u, v, 3, 3, 111, 4), fbm(u, v, 3, 3, 112, 4)
	r1 = fbm(u + 0.35 * q1, v + 0.35 * q2, 3, 2, 113, 4)
	r2 = fbm(u + 0.35 * q2, v + 0.35 * q1, 3, 2, 114, 4)
	w = fbm(u + 0.28 * r1, v + 0.28 * r2, 5, 3, 115, 5, 0.55, ridged=True)
	wisp = norm01(sstep(0.5, 0.97, norm01(w))) * (0.45 + 0.55 * norm01(fbm(u + 0.2 * r2, v + 0.2 * r1, 4, 2, 116)))
	wisp = norm01(wisp) ** 0.9
	# B arc: electric filaments. Seams between warped cells, thin, broken by a slow mask, two scales.
	ax, ay = 0.05 * fbm(u, v, 5, 5, 121, 3), 0.05 * fbm(u, v, 5, 5, 122, 3)
	d1, d2 = worley(u + ax, v + ay, 5, 3, 123)
	e1, e2 = worley(u + ax * 0.6, v + ay * 0.6, 11, 6, 124)
	thick = 1.0 - sstep(0.0, 0.07, d2 - d1)
	thin = 1.0 - sstep(0.0, 0.05, e2 - e1)
	gate = sstep(0.42, 0.62, norm01(fbm(u, v, 3, 3, 125, 3)))
	halo = 1.0 - sstep(0.0, 0.3, d2 - d1)
	arc = np.clip(thick * (0.35 + 0.65 * gate) + 0.5 * thin * (1.0 - gate) * sstep(0.3, 0.7, norm01(fbm(u, v, 6, 6, 126, 2))) + 0.14 * halo * gate, 0.0, 1.0)
	# A streak: speed lines and rays. Very thin columns of differing length and weight.
	c1 = norm01(perlin(u, v * 0 + 0.5, 96, 1, 131)) ** 3.0
	c2 = norm01(perlin(u, v * 0 + 0.5, 37, 1, 132)) ** 2.0
	ln = sstep(0.35, 0.75, norm01(fbm(u, v, 24, 2, 133, 2)))
	ln2 = sstep(0.3, 0.8, norm01(fbm(u, v, 61, 3, 134, 2)))
	streak = np.clip(1.5 * c1 * ln2 + 0.9 * c2 * ln * (0.5 + 0.5 * ln2), 0.0, 1.0) ** 0.8
	save('flow_pack', np.dstack([fire, wisp, arc, streak]))


# --- shape pack: four painted sprites (not tiling) ---------------------------------------------------------------------------------
def gen_shape():
	n = 512
	u, v = grid(n)
	x, y = u * 2.0 - 1.0, 1.0 - v * 2.0                # y up
	r = np.hypot(x, y)
	th = np.arctan2(y, x)
	tu = th / TAU + 0.5                                 # 0..1 round the circle
	# R starburst: rays of very different lengths, thin, round a hot core
	long_ = norm01(perlin(tu, tu * 0 + 0.5, 11, 1, 201)) ** 1.5
	fine = norm01(perlin(tu, tu * 0 + 0.5, 47, 1, 202)) ** 3.0
	hair = norm01(perlin(tu, tu * 0 + 0.5, 151, 1, 203)) ** 4.0
	reach = 0.26 + 0.72 * long_ * (0.45 + 0.55 * fine) + 0.22 * hair
	ray = np.clip(1.0 - r / reach, 0.0, 1.0) ** 1.1
	star = np.clip(ray * (0.4 + 0.7 * fine + 0.4 * hair) + np.exp(-(r / 0.17) ** 2) * 1.2, 0.0, 1.0) * (1.0 - sstep(0.9, 1.0, r))
	# G crescent: a swept blade of energy bulging up: a hard leading (outer) edge, streaks trailing inward, tapered ends
	a = np.abs(th - np.pi * 0.5)                         # angle from straight up
	a = np.minimum(a, TAU - a)
	taper = np.clip(1.0 - a / 1.25, 0.0, 1.0)
	outer = 0.9
	width = 0.34 * taper ** 0.7 + 0.01
	inside = (outer - r) / width                         # 0 at the leading edge, 1 at the trailing
	lines = norm01(fbm(tu, r, 5, 30, 211, 3, ridged=True))
	cres = np.clip(1.0 - inside, 0.0, 1.0) ** 1.6 * (inside > 0.0) * sstep(0.0, 0.25, taper) * (0.45 + 0.75 * lines)
	cres += np.exp(-(inside / 0.07) ** 2) * (inside > -0.05) * sstep(0.0, 0.2, taper) * 0.8          # the bright leading line
	# B torn ring: a shock front: hard outside, shredded into radial streaks inside
	rays = norm01(perlin(tu, tu * 0 + 0.5, 90, 1, 221)) * 0.6 + norm01(perlin(tu, tu * 0 + 0.5, 23, 1, 222)) * 0.4
	depth = 0.12 + 0.5 * rays ** 1.5
	k = (0.9 - r) / depth
	ring = np.clip(1.0 - k, 0.0, 1.0) ** 1.3 * (k > 0.0) * (0.5 + 0.5 * rays) + np.exp(-((r - 0.9) / 0.018) ** 2) * (0.6 + 0.4 * rays)
	ring *= 1.0 - sstep(0.94, 0.99, r)
	# A splat: a blot of matter thrown on a surface: a ragged body, fingers, flecks
	lobe = 0.42 + 0.2 * norm01(perlin(tu, tu * 0 + 0.5, 7, 1, 231)) + 0.3 * norm01(perlin(tu, tu * 0 + 0.5, 19, 1, 232)) ** 3.0
	body = sstep(0.0, 0.18, lobe - r + 0.1 * fbm(u, v, 9, 9, 233, 3))
	finger = np.clip(1.0 - r / (0.25 + 0.72 * norm01(perlin(tu, tu * 0 + 0.5, 31, 1, 234)) ** 4.0), 0.0, 1.0) ** 0.8
	d1, _ = worley(u, v, 14, 14, 235)
	fleck = (1.0 - sstep(0.06, 0.16, d1)) * sstep(0.35, 0.5, r) * (1.0 - sstep(0.7, 0.95, r)) * (perlin(u, v, 14, 14, 236) > 0.1)
	splat = np.clip(np.maximum(body * (0.7 + 0.3 * norm01(fbm(u, v, 12, 12, 237, 3))), np.maximum(finger * 0.85, fleck * 0.7)), 0.0, 1.0)
	save('shape_pack', np.dstack([star, np.clip(cres, 0, 1), np.clip(ring, 0, 1), splat]))


# --- lightning: four strokes side by side, running along V and tiling in V --------------------------------------------------------
def _jag(rng, n, amp, rough=0.62):
	"""A jagged 1D path of n samples by midpoint displacement, 0 at both ends."""
	p = np.zeros(n)
	step, a = n - 1, amp
	while step > 1:
		half = step // 2
		for i in range(half, n - 1, step):
			p[i] = 0.5 * (p[i - half] + p[min(i + half, n - 1)]) + rng.uniform(-a, a)
		step, a = half, a * rough
	return p


def gen_bolt():
	cols, cw, h = 4, 128, 1025
	rng = np.random.default_rng(301)
	core = np.zeros((h - 1, cols * cw))
	X = np.arange(cw)[None, :] + 0.5
	for c in range(cols):
		img = np.zeros((h - 1, cw))
		knots = [0]                                       # straight runs between sharp kinks, then a fine tremor on top
		while knots[-1] < h - 1:
			knots.append(min(h - 1, knots[-1] + int(rng.integers(14, 70))))
		# every stroke crosses the centre line at each quarter (pinned knots, the tremor eased to 0 there): the shader steps its
		# phase by whole quarters, so a fork laid at a quarter (CastFx.lightning) leaves the stroke, whichever one is drawn
		pins = [0, 256, 512, 768, h - 1]
		knots = sorted(set(knots) | set(pins))
		kx = rng.uniform(-34.0, 34.0, len(knots))
		kx[np.isin(knots, pins)] = 0.0
		ease = np.clip(np.min(np.abs(np.arange(h)[:, None] - np.array(pins)[None, :]), axis=1) / 24.0, 0.0, 1.0)
		main = cw * 0.5 + np.interp(np.arange(h), knots, kx)[:h - 1] + (_jag(rng, h, 5.0, 0.7) * ease)[:h - 1]
		slope = np.gradient(main)
		wid = (1.5 + 0.6 * np.abs(perlin(np.arange(h - 1) / (h - 1), np.zeros(h - 1) + 0.5, 12, 1, 310 + c)) * 2.0) * np.sqrt(1.0 + slope * slope)
		img = np.maximum(img, np.exp(-((X - main[:, None]) / wid[:, None]) ** 2))
		for _ in range(11):                             # forks leaving the stroke, thinning to nothing
			y0 = int(rng.integers(0, h - 1))
			ln = int(rng.integers(40, 150))
			side = rng.choice([-1.0, 1.0])
			t = np.arange(ln) / ln
			xs = main[y0] + side * t ** 0.7 * rng.uniform(26.0, 58.0) + _jag(rng, ln + 1, 12.0, 0.7)[:ln] * t
			ys = (y0 + np.arange(ln)) % (h - 1)
			w2 = (1.2 * (1.0 - t) + 0.25) * np.sqrt(1.0 + np.gradient(xs) ** 2)
			img[ys] = np.maximum(img[ys], np.exp(-((X - xs[:, None]) / w2[:, None]) ** 2) * (0.85 * (1.0 - t) ** 0.6)[:, None])
		img *= sstep(0.0, 6.0, X) * sstep(0.0, 6.0, cw - X)
		core[:, c * cw:(c + 1) * cw] = img
	core = core[:1024]
	glow = np.zeros_like(core)
	for c in range(cols):                               # the glow is blurred a column at a time: no bleed into the neighbour
		part = core[:, c * cw:(c + 1) * cw]
		glow[:, c * cw:(c + 1) * cw] = np.clip(blur(part, 5.0) * 4.0 + blur(part, 14.0) * 5.0, 0.0, 1.0) * sstep(0.0, 14.0, X) * sstep(0.0, 14.0, cw - X)
	save('bolt_strip', np.dstack([core, glow, np.zeros_like(core)]))


# --- the flipbook: a 2D smoke simulation of one burst, 8 x 8 frames -------------------------------------------------------------
def _advect(f, ux, uy, dt):
	n = f.shape[0]
	y, x = np.mgrid[0:n, 0:n].astype(np.float64)
	sx, sy = np.clip(x - ux * dt, 0.0, n - 1.001), np.clip(y - uy * dt, 0.0, n - 1.001)
	x0, y0 = sx.astype(int), sy.astype(int)
	fx, fy = sx - x0, sy - y0
	return lerp(lerp(f[y0, x0], f[y0, x0 + 1], fx), lerp(f[y0 + 1, x0], f[y0 + 1, x0 + 1], fx), fy)


def _project(ux, uy, extra=None, iters=50):
	div = 0.5 * (np.roll(ux, -1, 1) - np.roll(ux, 1, 1) + np.roll(uy, -1, 0) - np.roll(uy, 1, 0))
	if extra is not None:
		div = div - extra
	p = np.zeros_like(ux)
	for _ in range(iters):
		p = 0.25 * (np.roll(p, 1, 0) + np.roll(p, -1, 0) + np.roll(p, 1, 1) + np.roll(p, -1, 1) - div)
	return ux - 0.5 * (np.roll(p, -1, 1) - np.roll(p, 1, 1)), uy - 0.5 * (np.roll(p, -1, 0) - np.roll(p, 1, 0))


def gen_flip():
	"""R, G: the puff's normal (x right, y up) for lighting; B: heat (the fire inside, gone by mid-life); A: density.
	One burst: it flashes out, rolls, rises and thins. Frame 0 top-left, row by row. Units are cells and steps."""
	n, cols, frames, cell = 128, 8, 64, 128
	u, v = grid(n)
	cx, cy = 0.5, 0.58                                    # (image y runs down: the burst starts low in the cell and rises)
	r = np.hypot(u - cx, v - cy) * n                      # in cells
	lump = norm01(fbm(u, v, 5, 5, 401, 4))
	den = np.exp(-(r / 11.0) ** 2) * (0.6 + 0.8 * lump) * 2.2
	heat = np.exp(-(r / 10.0) ** 2) * 1.6
	ang = np.arctan2(v - cy, u - cx) + 0.5 * fbm(u, v, 4, 4, 402, 3)
	push = np.exp(-(r / 14.0) ** 2) * 3.0 * (0.75 + 0.5 * lump) * np.clip(r / 5.0, 0.0, 1.0)
	ux, uy = np.cos(ang) * push, np.sin(ang) * push
	sheet = np.zeros((cols * cell, cols * cell, 4))
	sub = 3
	vig = 1.0 - sstep(0.34, 0.49, np.hypot(u - 0.5, v - 0.5))      # round: a puff must never show its cell
	for f in range(frames):
		for s in range(sub):
			t = f * sub + s
			uy -= heat * 0.032                              # buoyancy (up is -y)
			w = 0.5 * (np.roll(uy, -1, 1) - np.roll(uy, 1, 1) - np.roll(ux, -1, 0) + np.roll(ux, 1, 0))      # vorticity confinement
			aw = np.abs(w)
			gx, gy = 0.5 * (np.roll(aw, -1, 1) - np.roll(aw, 1, 1)), 0.5 * (np.roll(aw, -1, 0) - np.roll(aw, 1, 0))
			gl = np.hypot(gx, gy) + 1e-5
			ux += 0.16 * (gy / gl) * w
			uy -= 0.16 * (gx / gl) * w
			tn = fbm(u + t * 0.0015, v - t * 0.002, 6, 6, 410, 3)                                              # curl turbulence where it is dense
			k = np.clip(den, 0.0, 1.0) * 0.55
			ux += (np.roll(tn, -1, 0) - np.roll(tn, 1, 0)) * n * 0.5 * k * 0.06
			uy -= (np.roll(tn, -1, 1) - np.roll(tn, 1, 1)) * n * 0.5 * k * 0.06
			ux, uy = _project(ux, uy, extra=heat * 0.022 if t < 18 else None)                                   # the hot gas expands at first
			ux, uy = _advect(ux, ux, uy, 1.0), _advect(uy, ux, uy, 1.0)
			den, heat = _advect(den, ux, uy, 1.0), _advect(heat, ux, uy, 1.0)
			heat *= 0.972
			den *= 0.9975
			drag = 0.93 if t < 22 else 0.962               # the blast spends itself, then it only rolls
			ux *= drag
			uy *= drag
		thin = 1.0 - 0.55 * sstep(30.0, 63.0, float(f))   # it thins toward the end (the shader erodes the rest)
		a = np.clip(1.0 - np.exp(-den * 4.5 * thin), 0.0, 1.0) * vig
		hgt = blur(den, 2.2) + 0.35 * blur(den, 0.8)
		dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 6.0
		dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 6.0
		ln = np.sqrt(dx * dx + dy * dy + 1.0)
		oy, ox = (f // cols) * cell, (f % cols) * cell
		sheet[oy:oy + cell, ox:ox + cell] = np.dstack([-dx / ln * 0.5 + 0.5, dy / ln * 0.5 + 0.5, np.clip(heat * 1.2, 0, 1) * vig, a])
	save('puff_flip', sheet)


# --- decals: albedo (RGBA), emission mask (grey), normal ------------------------------------------------------------------------
def _walk(rng, img, at, ang, length, w0, depth, wander=0.22, fork=0.07, amp=1.0, step=5.0, home=None, pull=0.0):
	"""A crack / a lightning burn: a wandering line that tapers and forks. `home` (a point) with `pull` 0..1 keeps it running
	outward from that point, so a figure spreads instead of curling back on itself."""
	pts = [np.array(at, float)]
	for _ in range(max(2, int(length / step))):
		ang += rng.uniform(-wander, wander)
		if home is not None:
			out = np.arctan2(pts[-1][1] - home[1], pts[-1][0] - home[0])
			ang += np.arctan2(np.sin(out - ang), np.cos(out - ang)) * pull
		pts.append(pts[-1] + np.array([np.cos(ang), np.sin(ang)]) * step)
	pts = np.array(pts)
	stroke(img, pts, w0, w0 * 0.15, amp)
	if depth > 0:
		for i in range(2, len(pts) - 1):
			if rng.random() < fork:
				k = 1.0 - i / len(pts)
				_walk(rng, img, pts[i], ang + rng.choice([-1, 1]) * rng.uniform(0.35, 0.9), length * k * rng.uniform(0.35, 0.7),
					lerp(w0, w0 * 0.15, i / len(pts)) * 0.7, depth - 1, wander, fork, amp * 0.9, step, home, pull * 0.5)
	return pts


def _polar(n):
	u, v = grid(n)
	x, y = u * 2.0 - 1.0, v * 2.0 - 1.0
	return u, v, x, y, np.hypot(x, y), np.arctan2(y, x) / TAU + 0.5


def _save_decal(name, rgb, alpha, emis, height, nstrength=3.0):
	save('decal_%s_a' % name, np.dstack([rgb, alpha]) if np.ndim(rgb) == 3 else np.dstack([rgb, rgb, rgb, alpha]))
	save('decal_%s_e' % name, emis)
	if height is not None:
		save('decal_%s_n' % name, normal_from(blur(height, 1.0, wrap=False), nstrength))


def decal_crack(n=512):
	"""Stone broken by a blow: a web of plates (cells in log-polar space: radial and ring breaks, finer toward the centre) that
	gives out unevenly with distance, a few long fractures running on past it, rubble at the heart."""
	rng = np.random.default_rng(501)
	u, v, x, y, r, tu = _polar(n)
	h = n * 0.5
	rr = np.maximum(r, 0.02)
	lr = np.log(rr / 0.02) / np.log(1.0 / 0.02)          # 0 at the heart, 1 at the rim
	wob = 0.02 * fbm(u, v, 7, 7, 505, 3)
	web = np.zeros((n, n))
	for nth, nr, sd, wpx in ((13, 5, 502, 1.5), (29, 9, 506, 0.8)):          # big plates, then the fine crazing between them
		d1, d2 = worley(tu + wob, lr + wob, nth, nr, sd)
		wcell = wpx * nth / (rr * h * TAU)                 # a line of wpx pixels, in cells
		line = 1.0 - sstep(0.0, 1.0, (d2 - d1) / (2.0 * wcell))
		web = np.maximum(web, line * (1.0 if nth == 13 else 0.6))
	reach = 0.5 + 0.42 * norm01(perlin(tu, tu * 0 + 0.5, 7, 1, 507)) + 0.1 * fbm(u, v, 9, 9, 508, 3)
	web *= 1.0 - sstep(reach - 0.22, reach, r)
	c = np.zeros((n, n))
	for i in range(8):                                   # the long fractures
		a = TAU * i / 8 + rng.uniform(-0.3, 0.3)
		_walk(rng, c, (h + np.cos(a) * 14, h + np.sin(a) * 14), a, h * rng.uniform(0.7, 0.98), rng.uniform(1.8, 2.8), 2, 0.16, 0.06, 1.0, 6.0, (h, h), 0.25)
	d1, d2 = worley(u, v, 30, 30, 509)
	rubble = (1.0 - sstep(0.0, 0.12, d2 - d1)) * (1.0 - sstep(0.06, 0.2, r))
	c = np.clip(np.maximum(np.maximum(c, web), rubble * 0.9), 0, 1) * (1.0 - sstep(0.9, 0.99, r))
	soft = np.clip(blur(c, 4.0, wrap=False) * 2.0, 0, 1)
	sunk = (1.0 - sstep(0.0, 0.3, r)) * norm01(fbm(u, v, 8, 8, 503, 3))      # the heart is crushed dark
	alpha = np.clip(np.maximum(c, soft * 0.5) + 0.55 * sunk, 0, 0.95) * (1.0 - sstep(0.9, 1.0, r))
	shade = 0.045 + 0.09 * norm01(fbm(u, v, 20, 20, 504, 3)) * (1.0 - c)
	hot = 1.0 - sstep(0.1, 0.85, r)
	emis = np.clip(c * (0.25 + 1.0 * hot) + np.clip(blur(c, 2.5, wrap=False) * 1.5, 0, 1) * 0.5 * hot, 0, 1)
	_save_decal('crack', shade, alpha, emis, -(c + soft * 0.6 + sunk * 0.5), 5.0)


def decal_scorch(n=512):
	"""A burn: soot thrown out in streaks, a char-black heart, embers still alight in the cracks of the char and a few along its
	broken edge. The albedo is near black (the Decal's one modulate tints it, so it stays a dark burn in every element); the
	glow lives in the emission map, mostly inside the char, so a scorch reads as burnt ground, not as a ring of light."""
	u, v, x, y, r, tu = _polar(n)
	ray = norm01(perlin(tu, tu * 0 + 0.5, 60, 1, 511)) * 0.5 + norm01(perlin(tu, tu * 0 + 0.5, 17, 1, 512)) * 0.5
	reach = 0.55 + 0.42 * ray ** 1.6
	body = np.clip(1.0 - r / reach, 0.0, 1.0)
	fb = norm01(fbm(u, v, 7, 7, 513, 5))
	alpha = np.clip(body ** 0.45 * (0.75 + 0.45 * fb) + 0.3 * sstep(0.0, 0.3, body) * fb, 0.0, 0.97) * (1.0 - sstep(0.9, 1.0, r))
	shade = 0.012 + 0.035 * norm01(fbm(u, v, 30, 30, 514, 3))
	d1, d2 = worley(u, v, 15, 15, 518)
	cracks = (1.0 - sstep(0.0, 0.09, d2 - d1)) * (1.0 - sstep(0.15, 0.55, r))           # the char split into plates, alight in the splits
	d1, _ = worley(u, v, 40, 40, 515)
	fleck = (1.0 - sstep(0.05, 0.2, d1)) * (perlin(u, v, 13, 13, 516) > 0.2) * (1.0 - sstep(0.25, 0.6, r))
	rim_r = 0.45 + 0.1 * (ray - 0.5) + 0.05 * (fb - 0.5)
	rim = np.exp(-((r - rim_r) / 0.016) ** 2) * sstep(0.55, 0.8, norm01(fbm(u, v, 9, 9, 517, 3)))  # a few embers on the edge, not a line
	emis = np.clip(cracks * 0.85 * (0.5 + 0.5 * fb) + fleck * 0.8 + rim * 0.45, 0, 1)
	shade = shade * (1.0 - 0.6 * cracks)
	_save_decal('scorch', shade, alpha, emis, fb * alpha * 0.6 - cracks * 0.3, 2.0)


def decal_frost(n=512):
	"""Hoarfrost: ferns of ice growing out from seeds, a crust of small crystals between."""
	rng = np.random.default_rng(521)
	u, v, x, y, r, tu = _polar(n)
	c = np.zeros((n, n))
	h = n * 0.5

	def fern(at, ang, length, w, depth):
		p = np.array(at, float)
		d = np.array([np.cos(ang), np.sin(ang)])
		stroke(c, np.stack([p, p + d * length]), w, w * 0.2, 1.0)
		if depth > 0:
			k = int(length / 9.0)
			for i in range(1, k):
				q = p + d * length * i / k
				for s in (-1, 1):
					fern(q, ang + s * np.pi / 3.0, length * 0.42 * (1.0 - i / k) + 3.0, w * 0.6, depth - 1)
	for _ in range(150):                                  # needles of ice thrown out from the heart
		a = rng.uniform(0, TAU)
		r0, ln = rng.uniform(0.0, 0.5) * h, rng.uniform(0.08, 0.42) * h
		d = np.array([np.cos(a), np.sin(a)])
		stroke(c, np.stack([(h, h) + d * r0, (h, h) + d * (r0 + ln)]), rng.uniform(0.8, 1.9), 0.15, rng.uniform(0.6, 1.0))
	for _ in range(46):                                   # ferns: small, part-grown, each turned its own way
		a, rr = rng.uniform(0, TAU), rng.uniform(0.15, 0.86) * h
		base = rng.uniform(0, TAU)
		for i in rng.choice(6, int(rng.integers(2, 6)), replace=False):
			fern((h + np.cos(a) * rr, h + np.sin(a) * rr), base + TAU * i / 6, rng.uniform(9, 30), 1.3, 1)
	d1, d2 = worley(u, v, 34, 34, 522)
	crust = (1.0 - sstep(0.0, 0.12, d2 - d1)) * 0.5 + (1.0 - sstep(0.0, 0.5, d1)) * 0.25
	fb = norm01(fbm(u, v, 6, 6, 523, 4))
	edge = 1.0 - sstep(0.62 + 0.3 * fb, 0.98, r)
	mask = np.clip(np.maximum(c, crust * (0.4 + 0.6 * fb)), 0, 1) * edge
	alpha = np.clip(mask * 0.9 + 0.28 * edge * fb, 0, 0.9)
	shade = 0.62 + 0.38 * mask
	rgb = np.dstack([shade * 0.86, shade * 0.93, shade])
	emis = np.clip(c * edge * 0.8 + (1.0 - sstep(0.03, 0.09, d1)) * edge * 0.6, 0, 1)        # glints
	_save_decal('frost', rgb, alpha, emis, mask, 4.0)


def decal_lichtenberg(n=512):
	"""Where lightning earthed: a burnt figure branching out over the ground."""
	rng = np.random.default_rng(531)
	u, v, x, y, r, tu = _polar(n)
	c = np.zeros((n, n))
	h = n * 0.5
	for i in range(9):
		a = TAU * i / 9 + rng.uniform(-0.25, 0.25)
		_walk(rng, c, (h, h), a, h * rng.uniform(0.75, 1.0), rng.uniform(2.0, 2.8), 4, 0.3, 0.2, 1.0, 4.0, (h, h), 0.3)
	c *= 1.0 - sstep(0.9, 1.0, r)
	soot = np.clip(blur(c, 4.0, wrap=False) * 2.4, 0, 1)
	heart = (1.0 - sstep(0.0, 0.22, r)) * norm01(fbm(u, v, 9, 9, 532, 4))
	alpha = np.clip(np.maximum(c * 0.95, soot * 0.6) + heart * 0.7, 0, 0.93)
	shade = 0.04 + 0.06 * norm01(fbm(u, v, 24, 24, 533, 3))
	emis = np.clip(c * (0.5 + 0.5 * (1.0 - r)) + np.clip(blur(c, 2.0, wrap=False), 0, 1) * 0.6 + np.exp(-(r / 0.07) ** 2), 0, 1)
	_save_decal('lichtenberg', shade, alpha, emis, -(c + soot * 0.4), 4.0)


def _ring(r, at, w):
	return np.clip(1.0 - np.abs(r - at) / w, 0.0, 1.0)


def _worn(mask, u, v, seed):
	"""Cut, not printed: the line breaks where the stone is worn and its weight wanders."""
	wear = norm01(fbm(u, v, 9, 9, seed, 4))
	return mask * (0.5 + 0.5 * wear) * sstep(0.2, 0.34, wear)


def decal_sigil_lantern(n=512):
	"""The Lantern Ward's circle: thin cut rings, a band of the Order's marks, a rayed star round the lamp."""
	rng = np.random.default_rng(541)
	u, v, x, y, r, tu = _polar(n)
	px = 2.0 / n
	m = _ring(r, 0.94, 2.2 * px) + _ring(r, 0.9, 1.2 * px) + _ring(r, 0.685, 1.6 * px) + _ring(r, 0.2, 1.6 * px) + _ring(r, 0.165, 1.0 * px)
	tick = np.clip(1.6 - np.abs(((tu * 72.0) % 1.0) - 0.5) / 72.0 * TAU * r * n * 0.5, 0.0, 1.0)      # 72 ticks, 1.1 px half-width
	long_ = (np.floor(tu * 72.0) % 3) == 0
	m += tick * ((r > np.where(long_, 0.62, 0.65)) & (r < 0.685))
	c = np.zeros((n, n))
	h = n * 0.5
	cells = 24
	for i in range(cells):                                # the band of marks: each a few strokes on a small lattice
		a0 = TAU * (i + 0.18) / cells
		a1 = TAU * (i + 0.82) / cells
		node = lambda gx, gy: np.array([h + np.cos(lerp(a0, a1, gx / 2.0)) * lerp(0.725, 0.865, gy / 3.0) * h,
			h + np.sin(lerp(a0, a1, gx / 2.0)) * lerp(0.725, 0.865, gy / 3.0) * h])
		p = (int(rng.integers(0, 3)), int(rng.integers(0, 4)))
		for _ in range(int(rng.integers(3, 6))):
			q = (int(np.clip(p[0] + rng.integers(-1, 2), 0, 2)), int(np.clip(p[1] + rng.integers(-2, 3), 0, 3)))
			if q != p:
				stroke(c, np.stack([node(*p), node(*q)]), 1.25, 1.25, 1.0)
			p = q
	for k in range(2):                                    # two squares: the eight-pointed star
		t = TAU * (np.arange(5) / 4.0) + k * np.pi / 4.0 + np.pi / 8.0
		stroke(c, np.stack([h + np.cos(t) * 0.6 * h, h + np.sin(t) * 0.6 * h], 1), 1.3, 1.3, 1.0)
	for i in range(16):                                   # rays from the lamp
		a = TAU * i / 16
		r0, r1 = 0.22, (0.5 if i % 2 == 0 else 0.36)
		stroke(c, np.array([[h + np.cos(a) * r0 * h, h + np.sin(a) * r0 * h], [h + np.cos(a) * r1 * h, h + np.sin(a) * r1 * h]]), 1.5, 0.3, 1.0)
	m = _worn(np.clip(m + c, 0, 1), u, v, 542)
	glow = np.clip(blur(m, 3.0, wrap=False) * 1.6, 0, 1)
	emis = np.clip(m + glow * 0.35, 0, 1)
	alpha = np.clip(m * 0.7 + glow * 0.35, 0, 0.8)
	_save_decal('sigil_lantern', 0.05 + 0.0 * m, alpha, emis, -m, 4.0)


def decal_sigil_umbral(n=512):
	"""The Well's mark: arms drawn into a dark eye, thorns turned inward, a ring that does not close."""
	rng = np.random.default_rng(551)
	u, v, x, y, r, tu = _polar(n)
	px = 2.0 / n
	c = np.zeros((n, n))
	h = n * 0.5
	for i in range(5):                                    # spiral arms, tapering inward
		t = np.linspace(0.0, 1.0, 70)
		rr = lerp(0.93, 0.14, t ** 0.8) * h
		a = TAU * i / 5 + t * 3.3
		pts = np.stack([h + np.cos(a) * rr, h + np.sin(a) * rr], 1)
		stroke(c, pts, 2.6, 0.5, 1.0)
		for j in range(8, 60, 7):                         # barbs off the arm
			b = a[j] + 1.9
			stroke(c, np.stack([pts[j], pts[j] + np.array([np.cos(b), np.sin(b)]) * (16.0 * (1.0 - t[j]) + 4.0)]), 1.2, 0.2, 0.9)
	for i in range(12):                                   # thorns
		a = TAU * (i + 0.5) / 12
		tip = np.array([h + np.cos(a) * 0.4 * h, h + np.sin(a) * 0.4 * h])
		for s in (-0.07, 0.07):
			stroke(c, np.stack([[h + np.cos(a + s) * 0.56 * h, h + np.sin(a + s) * 0.56 * h], tip]), 1.3, 0.4, 1.0)
	gaps = sstep(0.38, 0.5, norm01(perlin(tu, tu * 0 + 0.5, 9, 1, 552)))
	m = np.clip(c + (_ring(r, 0.95, 2.0 * px) + _ring(r, 0.575, 1.3 * px)) * gaps, 0, 1)
	m = _worn(m, u, v, 553)
	eye = 1.0 - sstep(0.1, 0.3, r)
	glow = np.clip(blur(m, 3.0, wrap=False) * 1.6, 0, 1)
	emis = np.clip(m + glow * 0.3, 0, 1) * (1.0 - 0.8 * (1.0 - sstep(0.06, 0.16, r)))
	alpha = np.clip(m * 0.75 + glow * 0.4 + eye * 0.95 + 0.4 * (1.0 - sstep(0.2, 0.9, r)) * norm01(fbm(u, v, 6, 6, 554, 4)), 0, 0.95)
	_save_decal('sigil_umbral', 0.012 + 0.0 * m, alpha, emis, -(m + eye), 4.0)


def gen_decals():
	decal_crack()
	decal_scorch()
	decal_frost()
	decal_lichtenberg()
	decal_sigil_lantern()
	decal_sigil_umbral()


GEN = {'noise': gen_noise, 'flow': gen_flow, 'shape': gen_shape, 'bolt': gen_bolt, 'flip': gen_flip, 'decals': gen_decals}

if __name__ == '__main__':
	for name in (sys.argv[1:] or list(GEN)):
		GEN[name]()
