"""Generate the skill-effect meshes (art/models/vfx/*.obj) for the real-FX kit (core/vfx/real): the solid matter an effect
throws about, as real faceted geometry lit by the scene (PoE's mesh particles), not billboards.
  chunk.obj   a broken piece of stone (debris off a blast, 20 faces)
  shard.obj   a sliver of crystal or ice, long and sharp (frozen foes shattering, void splinters)
  blade.obj   the Shade Knife: a leaf blade with a ridge, a guard and a grip, flying toward -Z
Flat facets (a normal per face), stdlib only, deterministic:  python3 tools/gen_vfx_meshes.py
Then import:  godot --headless --path . --import --quit      (never two imports at once)
"""
import math, os, random

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'art', 'models', 'vfx')


def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def write(name, tris, centre=(0.0, 0.0, 0.0)):
	"""tris: a list of 3 points each. Faces are turned to look away from `centre` and get one flat normal."""
	os.makedirs(OUT, exist_ok=True)
	lines = ['# %s: tools/gen_vfx_meshes.py' % name, 'o ' + name]
	faces = []
	for i, t in enumerate(tris):
		n = cross(sub(t[1], t[0]), sub(t[2], t[0]))
		mid = tuple(sum(p[k] for p in t) / 3.0 for k in range(3))
		if dot(n, sub(mid, centre)) < 0.0:
			t = (t[0], t[2], t[1])
			n = (-n[0], -n[1], -n[2])
		l = math.sqrt(dot(n, n)) or 1.0
		for p in t:
			lines.append('v %.5f %.5f %.5f' % p)
			lines.append('vt %.5f %.5f' % (p[0] + 0.5, p[2] + 0.5))
		lines.append('vn %.5f %.5f %.5f' % (n[0] / l, n[1] / l, n[2] / l))
		a = i * 3 + 1
		faces.append('f %d/%d/%d %d/%d/%d %d/%d/%d' % (a, a, i + 1, a + 1, a + 1, i + 1, a + 2, a + 2, i + 1))
	path = os.path.join(OUT, name + '.obj')
	with open(path, 'w') as f:
		f.write('\n'.join(lines + ['s off'] + faces) + '\n')
	print('wrote', os.path.relpath(path), len(tris), 'faces')


def chunk():
	rnd = random.Random(11)
	g = (1.0 + math.sqrt(5.0)) / 2.0
	vs = [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]
	fs = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
		(3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
	out = []
	for v in vs:
		l = math.sqrt(dot(v, v))
		k = rnd.uniform(0.55, 1.2) * 0.5 / l
		out.append((v[0] * k, v[1] * k * 0.72, v[2] * k * 0.88))        # squat: a slab, not a ball
	write('chunk', [(out[a], out[b], out[c]) for a, b, c in fs])


def shard():
	rnd = random.Random(23)
	top, bot = (0.02, 0.5, -0.01), (0.0, -0.5, 0.0)
	ring = []
	for i in range(5):
		a = math.tau * i / 5 + rnd.uniform(-0.25, 0.25)
		r = rnd.uniform(0.09, 0.17)
		ring.append((math.cos(a) * r, -0.22 + rnd.uniform(-0.06, 0.06), math.sin(a) * r))
	tris = []
	for i in range(5):
		a, b = ring[i], ring[(i + 1) % 5]
		tris += [(top, a, b), (bot, b, a)]
	write('shard', tris, (0.0, -0.1, 0.0))


def blade():
	"""Along -Z. Blade tip -0.62, shoulders -0.12; guard; grip to +0.16; a pommel."""
	tris = []

	def solid(pts, c):                                   # a closed fan-solid: tip, a ring of 4 (left, top, right, bottom), tail
		tip, l, u, r, d, tail = pts
		for a, b in ((l, u), (u, r), (r, d), (d, l)):
			tris.append((tip, a, b))
			tris.append((tail, b, a))
		return c
	parts = [
		((0.0, 0.0, -0.62), (-0.058, 0.0, -0.2), (0.0, 0.017, -0.22), (0.058, 0.0, -0.2), (0.0, -0.017, -0.22), (0.0, 0.0, -0.1)),      # the leaf
		((0.0, 0.0, -0.125), (-0.12, 0.0, -0.1), (0.0, 0.02, -0.1), (0.12, 0.0, -0.1), (0.0, -0.02, -0.1), (0.0, 0.0, -0.075)),          # the guard
		((0.0, 0.0, -0.09), (-0.017, 0.0, 0.03), (0.0, 0.017, 0.03), (0.017, 0.0, 0.03), (0.0, -0.017, 0.03), (0.0, 0.0, 0.15)),         # the grip
		((0.0, 0.0, 0.13), (-0.03, 0.0, 0.165), (0.0, 0.03, 0.165), (0.03, 0.0, 0.165), (0.0, -0.03, 0.165), (0.0, 0.0, 0.2)),           # the pommel
	]
	centres = [(0, 0, -0.3), (0, 0, -0.1), (0, 0, 0.03), (0, 0, 0.165)]
	os.makedirs(OUT, exist_ok=True)
	all_tris = []
	for p, c in zip(parts, centres):
		tris.clear()
		solid(p, c)
		all_tris += [(t, c) for t in tris]
	# each part is turned outward from its own centre: write them as one object
	lines, faces, vi, ni = ['# blade: tools/gen_vfx_meshes.py', 'o blade'], [], 0, 0
	for t, c in all_tris:
		n = cross(sub(t[1], t[0]), sub(t[2], t[0]))
		mid = tuple(sum(p[k] for p in t) / 3.0 for k in range(3))
		if dot(n, sub(mid, c)) < 0.0:
			t = (t[0], t[2], t[1])
			n = (-n[0], -n[1], -n[2])
		l = math.sqrt(dot(n, n)) or 1.0
		for p in t:
			lines.append('v %.5f %.5f %.5f' % p)
			lines.append('vt %.5f %.5f' % (p[0] * 4.0 + 0.5, (p[2] + 0.62) / 0.82))
		lines.append('vn %.5f %.5f %.5f' % (n[0] / l, n[1] / l, n[2] / l))
		ni += 1
		faces.append('f %d/%d/%d %d/%d/%d %d/%d/%d' % (vi + 1, vi + 1, ni, vi + 2, vi + 2, ni, vi + 3, vi + 3, ni))
		vi += 3
	path = os.path.join(OUT, 'blade.obj')
	with open(path, 'w') as f:
		f.write('\n'.join(lines + ['s off'] + faces) + '\n')
	print('wrote', os.path.relpath(path), len(all_tris), 'faces')


if __name__ == '__main__':
	chunk()
	shard()
	blade()
