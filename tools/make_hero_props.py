"""Dedicated hero props. Bevelled primary/secondary forms, sized to live sockets.

Run: blender --background --python tools/make_hero_props.py
Writes art/blender/hero_props.blend and art/models/*.glb

Does not rewrite robe pieces, Shade, gothic_bay, toad, or the portal frames.
"""

from __future__ import annotations

import math
import os

import bpy
import bmesh
from mathutils import Vector


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BLEND = os.path.join(ROOT, "art", "blender", "hero_props.blend")
MODELS = os.path.join(ROOT, "art", "models")


def clear_scene() -> None:
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete()
	for block in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
		for data in list(block):
			if data.users == 0:
				block.remove(data)


def mat(name: str, color, rough: float, metal: float = 0.0, emit=None, alpha: float = 1.0) -> bpy.types.Material:
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
	bsdf.inputs["Roughness"].default_value = rough
	bsdf.inputs["Metallic"].default_value = metal
	if emit is not None:
		bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
		if "Emission Strength" in bsdf.inputs:
			bsdf.inputs["Emission Strength"].default_value = emit[3] if len(emit) > 3 else 2.0
	if alpha < 1.0:
		bsdf.inputs["Alpha"].default_value = alpha
		if hasattr(m, "surface_render_method"):
			m.surface_render_method = "BLENDED"
		m.use_backface_culling = False
	tex = m.node_tree.nodes.new("ShaderNodeTexNoise")
	tex.inputs["Scale"].default_value = 6.0 if metal < 0.5 else 18.0
	tex.inputs["Detail"].default_value = 4.0
	bump = m.node_tree.nodes.new("ShaderNodeBump")
	bump.inputs["Strength"].default_value = 0.16 if metal < 0.5 else 0.05
	m.node_tree.links.new(tex.outputs["Fac"], bump.inputs["Height"])
	m.node_tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
	return m


def empty(name: str, loc=(0.0, 0.0, 0.0)) -> bpy.types.Object:
	o = bpy.data.objects.new(name, None)
	o.empty_display_size = 0.08
	o.location = loc
	bpy.context.scene.collection.objects.link(o)
	return o


def finish(obj: bpy.types.Object, bevel_w: float) -> None:
	for poly in obj.data.polygons:
		poly.use_smooth = True
	if bevel_w <= 0.0:
		return
	mod = obj.modifiers.new("Bevel", "BEVEL")
	mod.width = bevel_w
	mod.segments = 2
	mod.limit_method = "ANGLE"
	mod.angle_limit = math.radians(40)
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	bpy.ops.object.modifier_apply(modifier=mod.name)
	obj.select_set(False)


def mesh_object(name: str, bm: bmesh.types.BMesh, parent: bpy.types.Object, material, bevel_w: float = 0.0) -> bpy.types.Object:
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
	bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.validate()
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	obj.parent = parent
	obj.data.materials.append(material)
	finish(obj, bevel_w)
	return obj


def lathe(bm, profile, segments, close_loop=False, cap=True):
	rings = []
	for radius, z in profile:
		ring = []
		for i in range(segments):
			angle = math.tau * i / segments
			ring.append(bm.verts.new((radius * math.cos(angle), radius * math.sin(angle), z)))
		rings.append(ring)

	def bridge(r0, r1):
		for s in range(segments):
			a = r0[s]
			b = r0[(s + 1) % segments]
			c = r1[(s + 1) % segments]
			d = r1[s]
			bm.faces.new((a, b, c, d))

	for i in range(len(rings) - 1):
		bridge(rings[i], rings[i + 1])
	if close_loop and len(rings) > 2:
		bridge(rings[-1], rings[0])
	elif cap:
		for ring, flip in ((rings[0], True), (rings[-1], False)):
			if ring[0].co.xy.length < 1e-5:
				continue
			acc = Vector((0, 0, 0))
			for v in ring:
				acc += v.co
			center = bm.verts.new(acc / len(ring))
			for s in range(segments):
				a = ring[s]
				b = ring[(s + 1) % segments]
				bm.faces.new((center, b, a) if flip else (center, a, b))
	return rings


def bar(bm, a, b, radius, sides=6):
	a = Vector(a)
	b = Vector(b)
	axis = b - a
	length = axis.length
	if length < 1e-6:
		return
	axis.normalize()
	up = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
	side = axis.cross(up).normalized()
	lift = side.cross(axis).normalized()
	rings = []
	for p in (a, b):
		ring = []
		for i in range(sides):
			ang = math.tau * i / sides
			ring.append(bm.verts.new(p + side * math.cos(ang) * radius + lift * math.sin(ang) * radius))
		rings.append(ring)
	for s in range(sides):
		bm.faces.new((rings[0][s], rings[0][(s + 1) % sides], rings[1][(s + 1) % sides], rings[1][s]))
	bm.faces.new(rings[0])
	bm.faces.new(list(reversed(rings[1])))


def sphere(bm, radius, loc, u=12, v=8, sx=1.0, sy=1.0, sz=1.0):
	bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
	for vert in bm.verts:
		vert.co.x *= sx
		vert.co.y *= sy
		vert.co.z *= sz
		vert.co += Vector(loc)


def box(bm, loc, size):
	bmesh.ops.create_cube(bm, size=1.0)
	for v in bm.verts:
		v.co.x *= size[0]
		v.co.y *= size[1]
		v.co.z *= size[2]
		v.co += Vector(loc)


def export_glb(root: bpy.types.Object, filename: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	root.select_set(True)
	for child in root.children_recursive:
		child.select_set(True)
	bpy.context.view_layer.objects.active = root
	path = os.path.join(MODELS, filename)
	os.makedirs(MODELS, exist_ok=True)
	bpy.ops.export_scene.gltf(
		filepath=path,
		use_selection=True,
		export_format="GLB",
		export_apply=True,
		export_lights=False,
		export_cameras=False,
		export_yup=True,
	)
	print("EXPORTED", path, "bytes", os.path.getsize(path))


# --- world props -------------------------------------------------------------

def build_brazier(stone, iron, coals_mat) -> bpy.types.Object:
	root = empty("SM_Brazier")
	plinth = bmesh.new()
	lathe(plinth, [
		(0.50, -0.80), (0.52, 0.00), (0.52, 0.08), (0.46, 0.10),
		(0.38, 0.12), (0.36, 0.22),
		(0.22, 0.24), (0.16, 0.78),
		(0.18, 0.86), (0.28, 0.92), (0.34, 0.96),
	], 16)
	mesh_object("Plinth", plinth, root, stone, 0.008)
	bowl = bmesh.new()
	lathe(bowl, [
		(0.18, 0.96), (0.26, 1.02), (0.36, 1.14), (0.48, 1.26),
		(0.58, 1.34), (0.60, 1.38), (0.52, 1.38), (0.42, 1.26),
		(0.30, 1.14), (0.22, 1.04),
	], 20, close_loop=True, cap=False)
	for side in (-1, 1):
		bar(bowl, (0.0, side * 0.54, 1.34), (0.0, side * 0.72, 1.30), 0.016, 8)
		bar(bowl, (side * 0.54, 0.0, 1.34), (side * 0.70, 0.0, 1.31), 0.012, 6)
	mesh_object("Bowl", bowl, root, iron, 0.004)
	rim = bmesh.new()
	lathe(rim, [(0.61, 1.36), (0.63, 1.38), (0.61, 1.40), (0.58, 1.38)], 20)
	mesh_object("IronRim", rim, root, iron, 0.002)
	for i in range(4):
		a = i * math.pi * 0.5 + 0.4
		leg = bmesh.new()
		bar(leg, (math.cos(a) * 0.44, math.sin(a) * 0.44, 0.06), (math.cos(a) * 0.50, math.sin(a) * 0.50, 1.18), 0.018, 6)
		mesh_object("IronLeg%d" % i, leg, root, iron, 0.003)
	bed = bmesh.new()
	sphere(bed, 1.0, (0.0, 0.0, 1.18), 16, 10, 0.32, 0.32, 0.13)
	for v in bed.verts:
		if v.co.z < 1.18:
			v.co.z = 1.18 - (1.18 - v.co.z) * 0.25
	mesh_object("EmberCoals", bed, root, coals_mat, 0.0)
	return root


def build_lantern(wood, iron, glass, ember) -> bpy.types.Object:
	root = empty("SM_Lantern")
	root.rotation_euler[2] = math.pi
	post = bmesh.new()
	lathe(post, [
		(0.14, 0.00), (0.14, 0.05), (0.10, 0.07),
		(0.068, 0.55), (0.050, 2.02), (0.060, 2.26), (0.062, 2.38),
	], 12)
	mesh_object("Post", post, root, wood, 0.005)
	bands = bmesh.new()
	for z, radius in ((0.72, 0.074), (1.72, 0.058)):
		lathe(bands, [(radius, z), (radius + 0.01, z + 0.01), (radius + 0.01, z + 0.04), (radius, z + 0.05)], 12)
	mesh_object("IronBand", bands, root, iron, 0.002)
	metal = bmesh.new()
	bar(metal, (0, 0.04, 2.34), (0, 0.40, 2.30), 0.016, 8)
	bar(metal, (0, 0.05, 2.16), (0, 0.34, 2.28), 0.010, 6)
	bar(metal, (0, 0.40, 2.30), (0, 0.40, 2.16), 0.010, 6)
	half = 0.108
	z0, z1 = 1.78, 2.14
	corners = [(sx * half, 0.40 + sy * half) for sx in (-1, 1) for sy in (-1, 1)]
	for x, y in corners:
		bar(metal, (x, y, z0), (x, y, z1), 0.012, 6)
	def frame(z):
		pts = [(-half, 0.40 - half, z), (half, 0.40 - half, z), (half, 0.40 + half, z), (-half, 0.40 + half, z)]
		for i in range(4):
			bar(metal, pts[i], pts[(i + 1) % 4], 0.010, 6)
	frame(z0)
	frame(z1)
	frame((z0 + z1) * 0.5)
	apex = (0.0, 0.40, 2.32)
	top = [(-half, 0.40 - half, z1), (half, 0.40 - half, z1), (half, 0.40 + half, z1), (-half, 0.40 + half, z1)]
	for i in range(4):
		metal.faces.new((metal.verts.new(top[i]), metal.verts.new(top[(i + 1) % 4]), metal.verts.new(apex)))
	bar(metal, apex, (0.0, 0.40, 2.42), 0.010, 6)
	floor = [(-half, 0.40 - half, z0), (half, 0.40 - half, z0), (half, 0.40 + half, z0), (-half, 0.40 + half, z0)]
	below = [(p[0] * 0.55, 0.40 + (p[1] - 0.40) * 0.55, z0 - 0.045) for p in floor]
	for i in range(4):
		metal.faces.new((
			metal.verts.new(floor[i]), metal.verts.new(floor[(i + 1) % 4]),
			metal.verts.new(below[(i + 1) % 4]), metal.verts.new(below[i]),
		))
	mesh_object("Ironwork", metal, root, iron, 0.0018)
	panes = bmesh.new()
	inset = half - 0.012
	for sx in (-1, 1):
		x = sx * inset
		panes.faces.new((
			panes.verts.new((x, 0.40 - inset, z0 + 0.02)),
			panes.verts.new((x, 0.40 + inset, z0 + 0.02)),
			panes.verts.new((x, 0.40 + inset, z1 - 0.02)),
			panes.verts.new((x, 0.40 - inset, z1 - 0.02)),
		))
	for sy in (-1, 1):
		y = 0.40 + sy * inset
		panes.faces.new((
			panes.verts.new((-inset, y, z0 + 0.02)),
			panes.verts.new((inset, y, z0 + 0.02)),
			panes.verts.new((inset, y, z1 - 0.02)),
			panes.verts.new((-inset, y, z1 - 0.02)),
		))
	mesh_object("Glass", panes, root, glass, 0.0)
	glow = bmesh.new()
	sphere(glow, 0.048, (0.0, 0.40, 1.96), 14, 10)
	mesh_object("Ember", glow, root, ember, 0.0)
	return root


def build_menhir(stone) -> bpy.types.Object:
	"""A rough standing stone, 3.2 m. s3 fix (1 Dec: a coarse 10-sided extrusion, flat boxes glued on as chips, one hanging a hand
	off the stone): an 18-sided, 14-ring body weathered by noise, wide at the shoulder, its top broken on a slant; the four extra
	parts (the game hides them on the realm's menhirs and paints them stone elsewhere) are knobs of the same rock grown out of the
	body, half sunk in it, and a band of raised runes on the face."""
	from mathutils import noise
	root = empty("SM_Menhir")
	sections = [                                    # (z, half width x, half depth y, lean shift x)
		(0.00, 0.42, 0.21, 0.00),
		(0.22, 0.44, 0.23, 0.00),
		(0.90, 0.35, 0.18, 0.02),
		(1.55, 0.31, 0.16, 0.04),
		(2.15, 0.27, 0.145, 0.06),
		(2.75, 0.22, 0.125, 0.10),
		(3.05, 0.17, 0.1, 0.13),
	]

	def sec(z):
		for (z0, a0, b0, s0), (z1, a1, b1, s1) in zip(sections, sections[1:]):
			if z <= z1:
				t = (z - z0) / (z1 - z0)
				t = t * t * (3 - 2 * t) * 0.5 + t * 0.5
				return a0 + (a1 - a0) * t, b0 + (b1 - b0) * t, s0 + (s1 - s0) * t
		return sections[-1][1:]

	def surf(z, ang, push=0.0):
		rx, ry, sh = sec(z)
		p = Vector((math.cos(ang), math.sin(ang), 0.0))
		n = noise.fractal(Vector((math.cos(ang) * 1.3, math.sin(ang) * 1.3, z * 0.9)), 1.0, 2.0, 4) * 0.1
		n += noise.noise(Vector((math.cos(ang) * 4.0, math.sin(ang) * 4.0, z * 3.0))) * 0.018
		k = 1.0 + n + push
		return Vector((p.x * rx * k + sh + z * 0.035, p.y * ry * k, z))
	bm = bmesh.new()
	sides = 18
	zs = [0.0, 0.1, 0.22, 0.45, 0.7, 0.95, 1.25, 1.55, 1.85, 2.15, 2.45, 2.75, 2.95, 3.05]
	rings = []
	for z in zs:
		ring = []
		for i in range(sides):
			ang = -math.pi / 2 + math.tau * i / sides
			p = surf(z, ang)
			if z == zs[-1]:
				p.z = 3.04 + 0.1 * math.cos(ang) + 0.03 * noise.noise(p * 5.0)          # the broken top, on a slant
			ring.append(bm.verts.new(p))
		rings.append(ring)
	for i in range(len(rings) - 1):
		for s in range(sides):
			bm.faces.new((rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][(s + 1) % sides], rings[i + 1][s]))
	for ring, flip in ((rings[0], True), (rings[-1], False)):
		acc = Vector((0, 0, 0))
		for v in ring:
			acc += v.co
		center = bm.verts.new(acc / len(ring) + Vector((0, 0, 0.0 if flip else 0.04)))
		for s in range(sides):
			bm.faces.new((center, ring[(s + 1) % sides], ring[s]) if flip else (center, ring[s], ring[(s + 1) % sides]))

	def knob(z, ang, size, seed):                  # a lump of the same rock, its middle a little inside the surface
		k = bmesh.new()
		bmesh.ops.create_icosphere(k, subdivisions=2, radius=1.0)
		c = surf(z, ang, -0.2)
		out = Vector((math.cos(ang), math.sin(ang) * 1.6, 0.0)).normalized()
		for v in k.verts:
			d = 1.0 + 0.18 * noise.noise(v.co * 1.6 + Vector((seed, 0, 0)))
			q = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) * d
			v.co = c + out * q.x + Vector((-out.y, out.x, 0.0)) * q.y + Vector((0, 0, q.z))
		return k
	sh = knob(2.45, 0.15, (0.08, 0.2, 0.38), 3.0)                      # the shoulder: low bulges of the rock, 2-4 cm proud
	bite = knob(1.35, math.pi + 0.5, (0.07, 0.17, 0.3), 7.0)
	foot = knob(0.4, 0.9, (0.09, 0.2, 0.3), 11.0)
	carve = bmesh.new()                             # raised runes on the face (+y): short strokes standing 1.7 cm proud
	for (dz, ax, h, w, tilt) in ((0.0, -0.06, 0.2, 0.025, 0.0), (0.02, 0.0, 0.16, 0.025, 0.5), (0.0, 0.07, 0.2, 0.025, 0.0),
	                             (0.28, -0.03, 0.14, 0.025, -0.6), (0.3, 0.05, 0.16, 0.025, 0.0), (-0.28, 0.0, 0.18, 0.025, 0.0),
	                             (-0.28, 0.0, 0.08, 0.025, 1.57)):
		z = 1.85 + dz
		ang = math.pi / 2 + ax / 0.17
		c = surf(z, ang)
		t = bmesh.ops.create_cube(carve, size=1.0)["verts"]
		ca, sa = math.cos(tilt), math.sin(tilt)
		for v in t:
			x, zz = v.co.x * w, v.co.z * h
			v.co = Vector((c.x + x * ca - zz * sa, c.y + v.co.y * 0.034, c.z + x * sa + zz * ca))
	mesh_object("Stone", bm, root, stone, 0.010)
	mesh_object("StoneShoulder", sh, root, stone, 0.0)
	mesh_object("StoneBite", bite, root, stone, 0.0)
	mesh_object("StoneFootChip", foot, root, stone, 0.0)
	mesh_object("StoneCarve", carve, root, stone, 0.0)
	return root


def build_staff(wood, iron, grip_m) -> bpy.types.Object:
	root = empty("SM_Staff")
	shaft = bmesh.new()
	lathe(shaft, [
		(0.042, -0.66), (0.036, -0.15), (0.032, 0.25),
		(0.028, 0.75), (0.024, 1.12),
	], 12)
	mesh_object("Shaft", shaft, root, wood, 0.003)
	grip = bmesh.new()
	lathe(grip, [(0.040, -0.12), (0.042, 0.00), (0.040, 0.18)], 12)
	mesh_object("ShaftGrip", grip, root, grip_m, 0.003)
	for z, r, h, name in ((-0.62, 0.055, 0.08, "IronFerrule"), (0.48, 0.040, 0.045, "IronBand"), (1.08, 0.058, 0.10, "IronCollar")):
		part = bmesh.new()
		lathe(part, [(r, z - h * 0.5), (r, z + h * 0.5)], 12)
		mesh_object(name, part, root, iron, 0.002)
	butt = bmesh.new()
	lathe(butt, [(0.062, -0.72), (0.034, -0.64)], 12)
	mesh_object("IronButt", butt, root, iron, 0.002)
	setting = bmesh.new()
	pts = []
	for i in range(18):
		u = i / 17.0
		pts.append(Vector((-math.sin(u * math.pi) * 0.13, 0.0, 1.22 + u * 0.48)))
	for i in range(1, 18):
		u = i / 17.0
		pts.append(Vector((math.sin(u * math.pi) * 0.13, 0.0, 1.70 - u * 0.48)))
	for i in range(len(pts) - 1):
		bar(setting, pts[i], pts[i + 1], 0.012, 6)
	bar(setting, (0.0, 0.0, 1.08), (0.0, 0.0, 1.24), 0.016, 8)
	bar(setting, (-0.16, 0.0, 1.36), (0.16, 0.0, 1.36), 0.014, 6)
	mesh_object("IronCradle", setting, root, iron, 0.002)
	return root


# --- carried kit helpers (hand lantern, boot, gauntlet) -----------------------

def _sp(u: float, n: float) -> float:
	# superellipse axis term: n=2 a circle, higher n squarer
	return math.copysign(abs(u) ** (2.0 / n), u)


def _interp(x: float, keys) -> float:
	"""Smoothstep between (x, value) keys, clamped at the ends."""
	if x <= keys[0][0]:
		return keys[0][1]
	for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
		if x <= x1:
			t = (x - x0) / (x1 - x0)
			return v0 + (v1 - v0) * t * t * (3.0 - 2.0 * t)
	return keys[-1][1]


def path_frames(pts, closed=False, n0=None):
	"""(point, tangent, normal, binormal) per point: bisector tangents, normal carried along without twist."""
	pts = [Vector(p) for p in pts]
	k = len(pts)
	ts = []
	for i in range(k):
		d = Vector((0.0, 0.0, 0.0))
		if closed or i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if closed or i < k - 1:
			d += (pts[(i + 1) % k] - pts[i]).normalized()
		ts.append(d.normalized())
	n = Vector(n0) if n0 is not None else ts[0].orthogonal()
	out = []
	for p, t in zip(pts, ts):
		n = (n - t * n.dot(t)).normalized()
		out.append((p, t, n, t.cross(n)))
	return out


def section(frame, rn, rb, sides, n=2.0, off=0.0):
	p, _t, nn, bb = frame
	return [p + nn * (rn + off) * _sp(math.cos(math.tau * i / sides), n)
			+ bb * (rb + off) * _sp(math.sin(math.tau * i / sides), n) for i in range(sides)]


def shell_section(frame, rn, rb, phi, n, off_in, off_out, steps=6):
	"""A closed arc-band cross-section (+-phi around the frame normal) for plates and straps laid on a body."""
	p, _t, nn, bb = frame
	arc = [phi * (2.0 * i / steps - 1.0) for i in range(steps + 1)]

	def pt(a, o):
		return p + nn * (rn + o) * _sp(math.cos(a), n) + bb * (rb + o) * _sp(math.sin(a), n)
	return [pt(a, off_out) for a in arc] + [pt(a, off_in) for a in reversed(arc)]


def loft(bm, rings, closed=False):
	"""Bridge equal-count rings; a closed loop, or flat n-gon caps at both ends (always a shut solid)."""
	vs = [[bm.verts.new(p) for p in r] for r in rings]
	k = len(vs[0])
	pairs = list(zip(vs, vs[1:]))
	if closed:
		pairs.append((vs[-1], vs[0]))
	for r0, r1 in pairs:
		for s in range(k):
			bm.faces.new((r0[s], r0[(s + 1) % k], r1[(s + 1) % k], r1[s]))
	if not closed:
		bm.faces.new(list(reversed(vs[0])))
		bm.faces.new(vs[-1])


def tube(bm, pts, radii, sides=8, closed=False, dome=False, n0=None):
	"""Round tube along a path (radius per point); open paths are capped, `dome` rounds the far end."""
	fr = path_frames(pts, closed, n0)
	rings = [section(f, r, r, sides) for f, r in zip(fr, radii)]
	if dome:
		p, t, nn, bb = fr[-1]
		r = radii[-1]
		for deg in (35.0, 62.0, 82.0):
			a = math.radians(deg)
			rings.append(section((p + t * r * math.sin(a), t, nn, bb), r * math.cos(a), r * math.cos(a), sides))
	loft(bm, rings, closed)


def stadium(center, u, w, r, half_len, steps=8):
	"""Closed chain-link path: two half circles of radius r joined by straights, long axis w, short axis u."""
	c = Vector(center)
	u = Vector(u)
	w = Vector(w)
	pts = []
	for end, sign in ((half_len, 1.0), (-half_len, -1.0)):
		for i in range(steps + 1):
			a = math.pi * i / steps
			pts.append(c + w * (end + sign * r * math.sin(a)) + u * (sign * r * math.cos(a)))
	return pts


def ball(bm, radius, loc, u=8, v=5):
	made = bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
	for vert in made["verts"]:
		vert.co += Vector(loc)


def build_hand_lantern(iron, glass, ember) -> bpy.types.Object:
	# Origin at the top of the bail ring (the hand socket); Z up. Ember / glass / light height as before.
	root = empty("SM_HandLantern")
	X = Vector((1, 0, 0))
	Y = Vector((0, 1, 0))
	Z = Vector((0, 0, 1))
	chain = bmesh.new()
	# Bail ring (XZ plane), then two links each resting on the bar above it: wire radii touch, so every piece hangs on the next.
	ring_c, ring_r, ring_w = -0.030, 0.018, 0.004
	tube(chain, [Vector((math.cos(a) * ring_r, 0.0, ring_c + math.sin(a) * ring_r)) for a in (math.tau * i / 28 for i in range(28))],
		[ring_w] * 28, 8, closed=True)
	link_r, link_half, link_w = 0.008, 0.007, 0.0028
	bar_z, bar_w = ring_c - ring_r, ring_w
	for u in (Y, X):
		top = bar_z + bar_w + link_w
		centre = (0.0, 0.0, top - link_r - link_half)
		pts = stadium(centre, u, Z, link_r, link_half)
		tube(chain, pts, [link_w] * len(pts), 8, closed=True)
		bar_z, bar_w = centre[2] - link_half - link_r, link_w
	mesh_object("IronChain", chain, root, iron, 0.0)

	cap = bmesh.new()
	# Eye on the finial (YZ plane), through the last link: its top bar rests on the link's bottom bar (2 Dec: it sat wholly
	# under the link, the two only touching at a point, and read as a chain floating over the cap), its lower half sunk in a
	# forged neck that rises from the knob.
	eye_w, eye_r = 0.003, 0.007
	eye_c = bar_z + bar_w + eye_w - eye_r
	tube(cap, [Vector((0.0, math.cos(a) * eye_r, eye_c + math.sin(a) * eye_r)) for a in (math.tau * i / 20 for i in range(20))],
		[eye_w] * 20, 6, closed=True)
	neck_top = eye_c - eye_r + 0.0015
	# Neck, finial knob, vent roof over a pierced chimney, stepped crown, flared hood with a rolled brim.
	lathe(cap, [
		(0.001, neck_top), (0.0040, neck_top - 0.0005), (0.0045, neck_top - 0.003), (0.0034, -0.1066), (0.0034, -0.1090),
		(0.004, -0.1100), (0.0075, -0.1125), (0.0090, -0.1165), (0.0080, -0.1205), (0.0045, -0.1230),
		(0.0040, -0.1255), (0.0110, -0.1260), (0.0155, -0.1272), (0.0165, -0.1290), (0.0135, -0.1300),
		(0.0085, -0.1300), (0.0085, -0.1420),
		(0.0175, -0.1420), (0.0285, -0.1428), (0.0298, -0.1445), (0.0302, -0.1462),
		(0.0420, -0.1510), (0.0560, -0.1570), (0.0670, -0.1625), (0.0735, -0.1650), (0.0748, -0.1672), (0.0722, -0.1692),
		(0.001, -0.1692),
	], 24)
	for k in range(10):
		a = math.tau * (k + 0.5) / 10.0
		bar(cap, (math.cos(a) * 0.0115, math.sin(a) * 0.0115, -0.1305), (math.cos(a) * 0.0115, math.sin(a) * 0.0115, -0.1415), 0.0024, 5)
	mesh_object("IronCap", cap, root, iron, 0.0)

	cage = bmesh.new()
	# Top band under the hood, six posts, and a stepped foot that seats the glass; a pricket cup holds the flame.
	lathe(cage, [(0.044, -0.1688), (0.0645, -0.1688), (0.0665, -0.1715), (0.0665, -0.1800), (0.0645, -0.1830), (0.044, -0.1830)],
		24, close_loop=True)
	for k in range(6):
		a = math.tau * k / 6.0
		c, s = math.cos(a) * 0.0595, math.sin(a) * 0.0595
		bar(cage, (c, s, -0.1820), (c, s, -0.3180), 0.0045, 6)
	lathe(cage, [
		(0.001, -0.3210), (0.044, -0.3210), (0.044, -0.3170), (0.0645, -0.3170), (0.0665, -0.3200), (0.0665, -0.3320),
		(0.0650, -0.3340), (0.0705, -0.3380), (0.0730, -0.3420), (0.0730, -0.3520), (0.0700, -0.3570), (0.0600, -0.3600),
		(0.001, -0.3600),
	], 24)
	lathe(cage, [
		(0.001, -0.3205), (0.0140, -0.3205), (0.0160, -0.3120), (0.0130, -0.3105), (0.0045, -0.3090),
		(0.0032, -0.2730), (0.001, -0.2700),
	], 10)
	mesh_object("IronCage", cage, root, iron, 0.0)

	panes = bmesh.new()
	# One shut, gently bellied drum of glass between hood and foot.
	lathe(panes, [(0.001, -0.3200), (0.0460, -0.3200), (0.0490, -0.2900), (0.0500, -0.2450), (0.0490, -0.2000),
		(0.0460, -0.1700), (0.001, -0.1700)], 24)
	mesh_object("GlassPane", panes, root, glass, 0.0)
	glow = bmesh.new()
	sphere(glow, 0.026, (0.0, 0.0, -0.245), 12, 8)
	mesh_object("Ember", glow, root, ember, 0.0)
	return root


def build_boot(leather, sole, metal) -> bpy.types.Object:
	# Socket: +Z Blender = +Y Godot (up shin). +Y Blender = -Z Godot (toe forward).
	root = empty("SM_Boot")
	yb, yt = -0.062, 0.132

	def width(y):  # outsole half width: heel, waist, ball, toe, rounded at both ends
		w = _interp(y, [(-0.062, 0.037), (-0.030, 0.040), (0.010, 0.036), (0.062, 0.050), (0.100, 0.045), (0.132, 0.034)])
		for edge, rad, d in ((yb, 0.026, yb + 0.026 - y), (yt, 0.034, y - (yt - 0.034))):
			if d > 0.0:
				w *= math.sqrt(max(0.02, 1.0 - (d / rad) ** 2))
		return w

	def bottom(y):  # tread line: heel lift, shank arch, flat ball, toe spring
		return _interp(y, [(-0.062, 0.0065), (-0.004, 0.0065), (0.050, -0.010), (0.092, -0.010), (0.132, -0.003)])

	def top(y):  # upper: heel counter, instep falling to a rounded toe box
		return _interp(y, [(-0.062, 0.034), (-0.030, 0.060), (0.000, 0.080), (0.020, 0.075), (0.045, 0.065), (0.075, 0.054), (0.100, 0.045), (0.132, 0.034)])

	stations = [yb + (yt - yb) * 0.5 * (1.0 - math.cos(math.pi * i / 30)) for i in range(31)]

	def foot_frame(y, zc):
		return (Vector((0.0, y, zc)), Vector((0, 1, 0)), Vector((0, 0, 1)), Vector((1, 0, 0)))

	sol = bmesh.new()
	loft(sol, [section(foot_frame(y, bottom(y) + 0.0058), 0.0058, width(y), 20, 4.0) for y in stations])
	mesh_object("Sole", sol, root, sole, 0.0)

	heel = bmesh.new()
	hy = [s for s in stations if s <= -0.004]
	hy[-1] = -0.004
	heel_rings = []
	for y in hy:
		w = width(y) - 0.001
		ring = []
		for i in range(20):
			a = math.tau * i / 20
			ring.append(Vector((w * _sp(math.sin(a), 4.0), y, 0.0)))
		heel_rings.append(ring)
	# A heel block: the sole's heel outline run straight down to the ground, slightly tapered (built as one prism).
	outline = [r[5] for r in heel_rings] + [r[15] for r in reversed(heel_rings)]
	top_v = [heel.verts.new((p.x, p.y, 0.0075)) for p in outline]
	bot_v = [heel.verts.new((p.x * 0.94, p.y * 0.97, -0.0100)) for p in outline]
	k = len(outline)
	for s in range(k):
		heel.faces.new((top_v[s], top_v[(s + 1) % k], bot_v[(s + 1) % k], bot_v[s]))
	heel.faces.new(top_v)
	heel.faces.new(list(reversed(bot_v)))
	mesh_object("SoleHeel", heel, root, sole, 0.0015)

	def upper_ring(y, off=0.0, n=2.8):
		zb = bottom(y) + 0.009
		zt = top(y)
		d = y - (yt - 0.030)
		if d > 0.0:  # round the toe box in side view too
			zt = zb + (zt - zb) * math.sqrt(max(0.05, 1.0 - (d / 0.030) ** 2))
		heel_in = 0.007 * min(1.0, max(0.0, (-0.015 - y) / 0.035))  # the heel counter stays inside the shaft
		return section(foot_frame(y, (zb + zt) * 0.5), (zt - zb) * 0.5, max(0.004, width(y) - 0.0035 - heel_in), 24, n, off)

	last = bmesh.new()
	loft(last, [upper_ring(y) for y in stations[1:-1] if y > -0.030])  # the heel counter is the shaft's
	mesh_object("LeatherLast", last, root, leather, 0.0)

	toe = bmesh.new()
	toe_y = [0.072, 0.0745] + [s for s in stations[1:-1] if s > 0.0745]
	loft(toe, [upper_ring(y, 0.0 if i == 0 else 0.0016) for i, y in enumerate(toe_y)])
	mesh_object("LeatherToe", toe, root, leather, 0.0)

	# Shaft: leans forward 12 mm over its height; hollow mouth (rim, inner wall, floor) under a turned-down cuff.
	lean = Vector((0.0, 0.12, 1.0)).normalized()

	def shaft_ring(z, off, sides=24):
		cy = -0.010 + 0.12 * (z - 0.012)
		t = (z - 0.012) / 0.14
		rx = _interp(t, [(0.0, 0.041), (0.30, 0.0368), (1.0, 0.0495)])
		ry = _interp(t, [(0.0, 0.048), (0.30, 0.0465), (1.0, 0.0530)])
		nn = Vector((1, 0, 0)).cross(lean)
		return section((Vector((0.0, cy, z)), lean, nn, lean.cross(nn)), ry, rx, sides, 2.2, off)

	shaft = bmesh.new()
	loft(shaft, [shaft_ring(z, 0.0) for z in (0.012, 0.030, 0.050, 0.075, 0.100, 0.125, 0.152)]
		+ [shaft_ring(0.152, -0.0065), shaft_ring(0.125, -0.0065)])
	mesh_object("LeatherShaft", shaft, root, leather, 0.0)

	cuff = bmesh.new()
	loft(cuff, [shaft_ring(z, o) for z, o in (
		(0.134, -0.002), (0.1325, 0.0045), (0.1355, 0.0062), (0.162, 0.0068), (0.1675, 0.0060), (0.1712, 0.0034),
		(0.1722, 0.0), (0.1705, -0.0035), (0.166, -0.0056), (0.150, -0.0056))], closed=True)
	mesh_object("LeatherCuff", cuff, root, leather, 0.0)

	# Instep strap over the vamp, buckled on the outer side.
	strap = bmesh.new()
	sy = (0.044, 0.051, 0.058)
	rings = []
	for y in sy:
		zb = bottom(y) + 0.009
		zt = top(y)
		rings.append(shell_section(foot_frame(y, (zb + zt) * 0.5), (zt - zb) * 0.5, width(y) - 0.0035, math.radians(150), 2.8,
			-0.001, 0.0032, 16))
	loft(strap, rings)
	mesh_object("LeatherStrap", strap, root, leather, 0.0)

	buckle = bmesh.new()
	y = sy[1]
	zb = bottom(y) + 0.009
	zc = (zb + top(y)) * 0.5
	bx = width(y) - 0.0035 + 0.0032 + 0.0012
	frame_pts = stadium((bx, y, zc), Vector((0, 0, 1)), Vector((0, 1, 0)), 0.0065, 0.0045, 6)
	tube(buckle, frame_pts, [0.0012] * len(frame_pts), 6, closed=True)
	bar(buckle, (bx, y, zc - 0.0065), (bx + 0.0006, y, zc + 0.0045), 0.0009, 5)
	mesh_object("MetalBuckle", buckle, root, metal, 0.0)
	return root


def build_gauntlet(leather, metal) -> bpy.types.Object:
	# Forearm up +Z into the cuff; the hand bends forward, back of hand up, fingers toward +Y Blender = Godot -Z
	# curled into a loose grip, thumb tucked under the index (one mesh serves both hands, so it sits near the middle).
	root = empty("SM_Gauntlet")
	X = Vector((1, 0, 0))

	palm_path = [Vector(p) for p in ((0, -0.004, 0.046), (0, -0.004, 0.030), (0, -0.002, 0.016), (0, 0.006, 0.004),
		(0, 0.018, -0.002), (0, 0.028, -0.004), (0, 0.037, -0.005))]
	palm_r = [(0.029, 0.033), (0.029, 0.034), (0.025, 0.036), (0.018, 0.038), (0.015, 0.038), (0.0135, 0.037), (0.010, 0.032)]
	pf = path_frames(palm_path, n0=X.cross(Vector((0, 0, -1))))
	palm = bmesh.new()
	loft(palm, [section(f, rn, rb, 20, 2.6) for f, (rn, rb) in zip(pf, palm_r)])
	# Thumb: from the heel of the hand, curled under to rest against the index finger.
	thumb_pts = [Vector(p) for p in ((-0.020, 0.004, -0.004), (-0.029, 0.015, -0.015), (-0.026, 0.029, -0.025), (-0.016, 0.039, -0.030))]
	tube(palm, thumb_pts, [0.0100, 0.0095, 0.0088, 0.0080], 10, dome=True)
	mesh_object("LeatherPalm", palm, root, leather, 0.0)

	cuff = bmesh.new()
	lathe(cuff, [(r * 0.92, z - 0.003) for r, z in (
		(0.027, 0.026), (0.034, 0.0205), (0.0405, 0.0185), (0.0430, 0.0215), (0.0418, 0.0260), (0.0440, 0.0400),
		(0.0450, 0.0455), (0.0462, 0.0470), (0.0458, 0.0490),
		(0.0480, 0.0540), (0.0520, 0.0605), (0.0540, 0.0632), (0.0522, 0.0660), (0.0480, 0.0652), (0.0460, 0.0610),
		(0.0420, 0.0500), (0.0400, 0.0470))], 28)
	for k in range(8):
		a = math.tau * (k + 0.5) / 8.0
		ball(cuff, 0.0024, (math.cos(a) * 0.0412, math.sin(a) * 0.0412, 0.036))
	mesh_object("MetalCuff", cuff, root, metal, 0.0)

	def palm_frame(i, t):  # a frame between palm path points i and i+1
		p0, t0, n0, b0 = pf[i]
		p1, t1, n1, b1 = pf[i + 1]
		tt = (t0.lerp(t1, t)).normalized()
		nn = (n0.lerp(n1, t)).normalized()
		rn = palm_r[i][0] + (palm_r[i + 1][0] - palm_r[i][0]) * t
		rb = palm_r[i][1] + (palm_r[i + 1][1] - palm_r[i][1]) * t
		return (p0.lerp(p1, t), tt, nn, tt.cross(nn)), rn, rb

	def palm_shell(bm, spots, phi, off_in):
		rings = []
		for i, t, off_out in spots:  # thin at the ends, domed between: plates lie on the leather, no tile edges
			f, rn, rb = palm_frame(i, t)
			rings.append(shell_section(f, rn, rb, math.radians(phi), 2.6, off_in, off_out, 12))
		loft(bm, rings)

	plate = bmesh.new()
	palm_shell(plate, [(2, 0.15, 0.0006), (2, 0.6, 0.0022), (3, 0.0, 0.0026), (3, 0.5, 0.0026), (4, 0.0, 0.0024), (4, 0.6, 0.0008)],
		76, -0.0012)
	mesh_object("MetalPlate", plate, root, metal, 0.0)

	knuckle = bmesh.new()
	palm_shell(knuckle, [(4, 0.45, 0.0012), (4, 0.75, 0.0040), (5, 0.1, 0.0042), (5, 0.6, 0.0012)], 76, -0.0010)

	fingers = (  # x, radius, length scale, knuckle y
		(-0.0255, 0.0080, 0.95, 0.031),
		(-0.0085, 0.0085, 1.00, 0.034),
		(0.0085, 0.0082, 0.95, 0.032),
		(0.0255, 0.0072, 0.80, 0.028),
	)
	for i, (x, r, sc, ky) in enumerate(fingers):
		pts = [Vector((x, ky - 0.010, -0.001)), Vector((x, ky, -0.002))]
		for length, deg in ((0.024, -20.0), (0.017, -70.0), (0.013, -116.0)):
			a = math.radians(deg)
			pts.append(pts[-1] + Vector((0.0, math.cos(a), math.sin(a))) * length * sc)
		radii = [r, r, r * 0.97, r * 0.90, r * 0.84]
		finger = bmesh.new()
		tube(finger, pts, radii, 10, dome=True, n0=Vector((0, 0, 1)))
		mesh_object("LeatherFinger%d" % i, finger, root, leather, 0.0)
		# Jointed plate lames over the first two phalanges; a tip plate over the last.
		for s in range(1, 4):
			a, b = pts[s], pts[s + 1]
			t = (b - a).normalized()
			nn = X.cross(t)
			ra, rb_ = radii[s], radii[s + 1]
			lo, hi = (0.06, 0.94) if s < 3 else (0.12, 1.0)
			rings = []
			for u, o in ((lo, 0.0003), (lo + (hi - lo) * 0.3, 0.0012), (lo + (hi - lo) * 0.7, 0.0012), (hi, 0.0003 if s < 3 else 0.0008)):
				rr = ra + (rb_ - ra) * u
				rings.append(shell_section((a.lerp(b, u), t, nn, t.cross(nn)), rr, rr, math.radians(66), 2.0, -0.0009, o, 8))
			if s < 3:
				loft(knuckle, rings)
			else:
				nail = bmesh.new()
				loft(nail, rings)
				mesh_object("MetalNail%d" % i, nail, root, metal, 0.0)
	# Thumb tip plate.
	ta, tb = thumb_pts[2], thumb_pts[3]
	t = (tb - ta).normalized()
	nn = Vector((-0.6, 0.0, -0.8))
	nn = (nn - t * nn.dot(t)).normalized()
	loft(knuckle, [shell_section((ta.lerp(tb, u), t, nn, t.cross(nn)), 0.0084, 0.0084, math.radians(60), 2.0, -0.0009, 0.0016, 8)
		for u in (0.15, 0.6, 1.0)])
	mesh_object("MetalKnuckle", knuckle, root, metal, 0.0)
	return root


def build_rock(name: str, seed: float, squash: float, stone) -> bpy.types.Object:
	root = empty("SM_" + name)
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.72)
	for v in bm.verts:
		n = math.sin(v.co.x * 3.1 + seed) * math.cos(v.co.y * 2.4 + seed * 1.7) * math.sin(v.co.z * 2.8)
		n2 = math.sin(v.co.x * 7.4 + seed * 2.2) * math.cos(v.co.z * 6.1)
		v.co *= 1.0 + 0.22 * n + 0.08 * n2
		v.co.z *= squash
	bottom = min(v.co.z for v in bm.verts)
	for v in bm.verts:
		v.co.z -= bottom
		if v.co.z < 0.08:
			v.co.z *= 0.35
	mesh_object("Stone", bm, root, stone, 0.012)
	return root


def build_step(stone) -> bpy.types.Object:
	root = empty("SM_Step")
	bm = bmesh.new()
	bmesh.ops.create_grid(bm, x_segments=10, y_segments=4, size=1.0)
	for v in bm.verts:
		v.co.x *= 5.0
		v.co.y *= 1.1
		edge = max(0.0, abs(v.co.x) - 1.8)
		v.co.z += math.sin(v.co.x * 1.6) * math.cos(v.co.y * 3.5) * 0.03
		v.co.z -= edge * 0.035
		if v.co.y < -0.35:
			v.co.y -= 0.05
			v.co.z += 0.035
	top = list(bm.faces)
	ret = bmesh.ops.extrude_face_region(bm, geom=top)
	pushed = [v for v in ret["geom"] if isinstance(v, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=pushed, vec=(0.0, 0.0, -0.9))
	mesh_object("Stone", bm, root, stone, 0.014)
	nosing = bmesh.new()
	box(nosing, (0.0, -0.58, -0.04), (4.6, 0.08, 0.10))
	mesh_object("StoneNosing", nosing, root, stone, 0.008)
	return root


def build_column(stone) -> bpy.types.Object:
	root = empty("SM_Column")
	bm = bmesh.new()
	profile = [
		(0.0005, -1.0), (0.56, -1.0), (0.52, -0.88), (0.40, -0.72),
		(0.36, -0.50), (0.34, 0.10), (0.36, 0.55),
		(0.42, 0.78), (0.54, 0.92), (0.50, 1.0), (0.0005, 1.0),
	]	# (the foot and the top closed, 1 Dec: a hole through the base, no top cap)
	lathe(bm, profile, 14)
	mesh_object("Stone", bm, root, stone, 0.010)
	return root


def build_platform(stone) -> bpy.types.Object:
	root = empty("SM_Platform")
	bm = bmesh.new()
	lathe(bm, [(5.2, -0.7), (5.4, -0.55), (5.6, 0.55), (5.3, 0.70)], 20)
	mesh_object("Stone", bm, root, stone, 0.022)
	return root


def build_wretch_torso(flesh, rag, bone) -> bpy.types.Object:
	root = empty("SM_WretchTorso")
	rib = bmesh.new()
	lathe(rib, [(0.14, -0.22), (0.16, -0.04), (0.15, 0.18), (0.10, 0.26)], 12)
	mesh_object("FleshRib", rib, root, flesh, 0.006)
	belly = bmesh.new()
	sphere(belly, 0.13, (0.0, 0.04, -0.14), 10, 6, 1.0, 0.9, 0.85)
	mesh_object("FleshBelly", belly, root, flesh, 0.005)
	wrap = bmesh.new()
	lathe(wrap, [(0.175, -0.12), (0.18, 0.02), (0.16, 0.12)], 12)
	mesh_object("RagWrap", wrap, root, rag, 0.004)
	sash = bmesh.new()
	lathe(sash, [(0.185, -0.18), (0.17, -0.10)], 10)
	mesh_object("RagSash", sash, root, rag, 0.003)
	neck = bmesh.new()
	lathe(neck, [(0.05, 0.22), (0.058, 0.34)], 10)
	mesh_object("FleshNeck", neck, root, flesh, 0.003)
	spine = bmesh.new()
	bar(spine, (0.0, 0.09, -0.12), (0.0, 0.09, 0.22), 0.032, 8)
	mesh_object("BoneSpine", spine, root, bone, 0.002)
	return root


def build_wretch_head(flesh, rag, bone, void_m) -> bpy.types.Object:
	# Face +Y Blender = Godot -Z.
	root = empty("SM_WretchHead")
	skull = bmesh.new()
	sphere(skull, 0.11, (0.0, 0.01, 0.04), 14, 8, 1.0, 0.95, 1.15)
	mesh_object("FleshSkull", skull, root, flesh, 0.005)
	jaw = bmesh.new()
	sphere(jaw, 0.07, (0.0, 0.04, -0.05), 10, 6)
	mesh_object("FleshJaw", jaw, root, flesh, 0.004)
	brow = bmesh.new()
	box(brow, (0.0, 0.07, 0.07), (0.16, 0.04, 0.03))
	mesh_object("FleshBrow", brow, root, flesh, 0.002)
	cowl = bmesh.new()
	lathe(cowl, [(0.08, 0.00), (0.14, 0.18)], 12)
	# tilt cowl toward +Y (face)
	for v in cowl.verts:
		v.co.y += 0.02
	mesh_object("RagCowl", cowl, root, rag, 0.005)
	drape = bmesh.new()
	lathe(drape, [(0.13, -0.08), (0.08, 0.06)], 10)
	mesh_object("RagDrape", drape, root, rag, 0.004)
	for name, loc in (("VoidEyeL", (-0.035, 0.085, 0.04)), ("VoidEyeR", (0.035, 0.085, 0.04))):
		eye = bmesh.new()
		sphere(eye, 0.022, loc, 8, 6)
		mesh_object(name, eye, root, void_m, 0.0)
	for name, loc in (("BoneFangL", (-0.02, 0.07, -0.07)), ("BoneFangR", (0.02, 0.07, -0.07))):
		fang = bmesh.new()
		bar(fang, loc, (loc[0], loc[1] + 0.01, loc[2] - 0.04), 0.006, 6)
		mesh_object(name, fang, root, bone, 0.001)
	return root


def build_husk_torso(flesh, rag, bone, void_m) -> bpy.types.Object:
	root = empty("SM_HuskTorso")
	rib = bmesh.new()
	lathe(rib, [(0.13, -0.20), (0.17, 0.00), (0.13, 0.22)], 12)
	mesh_object("FleshRib", rib, root, flesh, 0.006)
	wrap = bmesh.new()
	lathe(wrap, [(0.18, -0.12), (0.16, 0.08)], 12)
	mesh_object("RagWrap", wrap, root, rag, 0.004)
	skirt = bmesh.new()
	lathe(skirt, [(0.16, -0.28), (0.22, -0.08)], 12)
	mesh_object("RagSkirt", skirt, root, rag, 0.005)
	show = bmesh.new()
	lathe(show, [(0.14, 0.04), (0.13, 0.12)], 12)
	mesh_object("BoneRibShow", show, root, bone, 0.003)
	hollow = bmesh.new()
	sphere(hollow, 0.055, (0.0, 0.12, 0.06), 8, 6)
	mesh_object("VoidHollow", hollow, root, void_m, 0.0)
	return root


def build_husk_head(flesh, bone, void_m) -> bpy.types.Object:
	root = empty("SM_HuskHead")
	skull = bmesh.new()
	sphere(skull, 0.10, (0.0, 0.0, 0.04), 14, 8, 1.05, 0.92, 1.05)
	mesh_object("FleshSkull", skull, root, flesh, 0.005)
	jaw = bmesh.new()
	sphere(jaw, 0.065, (0.0, 0.03, -0.05), 10, 6)
	mesh_object("FleshJaw", jaw, root, flesh, 0.004)
	for name, loc in (("VoidEyeL", (-0.032, 0.08, 0.035)), ("VoidEyeR", (0.032, 0.08, 0.035))):
		eye = bmesh.new()
		sphere(eye, 0.02, loc, 8, 6)
		mesh_object(name, eye, root, void_m, 0.0)
	teeth = bmesh.new()
	bar(teeth, (-0.03, 0.06, -0.04), (0.03, 0.06, -0.04), 0.01, 8)
	mesh_object("BoneTeeth", teeth, root, bone, 0.001)
	return root


def main() -> None:
	clear_scene()
	stone = mat("HeroStone", (0.52, 0.44, 0.46), 0.78)
	iron = mat("HeroIron", (0.14, 0.12, 0.13), 0.38, 0.9)
	wood = mat("HeroWood", (0.24, 0.13, 0.08), 0.78)
	glass = mat("HeroGlass", (0.85, 0.42, 0.14), 0.18, 0.1, emit=(1.0, 0.42, 0.12, 1.4), alpha=0.38)
	ember = mat("HeroEmber", (1.0, 0.42, 0.12), 0.35, 0.0, emit=(1.0, 0.38, 0.08, 6.0))
	coals = mat("HeroCoals", (0.08, 0.03, 0.015), 0.8, 0.0, emit=(1.0, 0.32, 0.06, 3.5))
	leather = mat("HeroLeather", (0.07, 0.06, 0.07), 0.9)
	sole = mat("HeroSole", (0.04, 0.035, 0.04), 0.95)
	metal = mat("HeroMetal", (0.36, 0.34, 0.32), 0.34, 1.0)
	staff_wood = mat("StaffWood", (0.32, 0.22, 0.16), 0.72)
	grip = mat("StaffGrip", (0.16, 0.10, 0.08), 0.82)
	w_flesh = mat("WretchFlesh", (0.82, 0.64, 0.50), 0.72)
	w_rag = mat("WretchRag", (0.36, 0.22, 0.14), 0.9)
	w_bone = mat("WretchBone", (0.84, 0.72, 0.56), 0.42)
	h_flesh = mat("HuskFlesh", (0.42, 0.34, 0.30), 0.78)
	h_rag = mat("HuskRag", (0.16, 0.12, 0.10), 0.92)
	h_bone = mat("HuskBone", (0.58, 0.50, 0.40), 0.5)
	void_m = mat("VoidBlack", (0.02, 0.015, 0.02), 1.0)

	jobs = [
		(build_brazier(stone, iron, coals), "brazier.glb"),
		(build_lantern(wood, iron, glass, ember), "lantern.glb"),
		(build_menhir(stone), "menhir.glb"),
		(build_staff(staff_wood, iron, grip), "staff.glb"),
		(build_hand_lantern(iron, glass, ember), "hand_lantern.glb"),
		(build_boot(leather, sole, metal), "boot.glb"),
		(build_gauntlet(leather, metal), "gauntlet.glb"),
		(build_rock("RockA", 0.4, 0.72, stone), "rock_a.glb"),
		(build_rock("RockB", 2.1, 0.95, stone), "rock_b.glb"),
		(build_step(stone), "stair_step.glb"),
		(build_column(stone), "stair_column.glb"),
		(build_platform(stone), "stair_platform.glb"),
		(build_wretch_torso(w_flesh, w_rag, w_bone), "wretch_torso.glb"),
		(build_wretch_head(w_flesh, w_rag, w_bone, void_m), "wretch_head.glb"),
		(build_husk_torso(h_flesh, h_rag, h_bone, void_m), "husk_torso.glb"),
		(build_husk_head(h_flesh, h_bone, void_m), "husk_head.glb"),
	]
	# Spread in the .blend so a later inspect isn't a pile at the origin.
	for i, (root, _name) in enumerate(jobs):
		root.location.x = (i % 6) * 3.4
		root.location.y = (i // 6) * 4.2

	if not os.environ.get("HERO_ONLY"):
		os.makedirs(os.path.dirname(BLEND), exist_ok=True)
		bpy.ops.wm.save_as_mainfile(filepath=BLEND)
		print("SAVED", BLEND)
	only = os.environ.get("HERO_ONLY", "")      # HERO_ONLY=brazier.glb[,boot.glb]: export just those models (the others are left as they are)
	for root, name in jobs:
		if only and name not in only.split(","):
			continue
		kept = root.location.copy()
		root.location = (0.0, 0.0, 0.0)
		export_glb(root, name)
		root.location = kept


if __name__ == "__main__":
	main()
