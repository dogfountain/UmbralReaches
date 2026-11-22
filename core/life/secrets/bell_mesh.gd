extends RefCounted
## (No class_name: Kit.bell_mesh caches it; const BellMesh := preload("res://core/life/secrets/bell_mesh.gd").)
## A bell as a surface of revolution, axis +Y from the crown: ONE profile down the outer wall, under the lip and back up the
## inner wall to the solid crown, lathed with its normals from the profile (the map audit, 22 Nov: the inner wall was the outer
## one run backwards, its normals out, so a fallen bell's open mouth drew as a smeared solid disc), and the canons' loop on top.
static func build(size: float) -> ArrayMesh:
	# (depth below the crown, radius), in bell sizes
	var outer := [[0.0, 0.0], [0.04, 0.2], [0.1, 0.3], [0.3, 0.33], [0.55, 0.38], [0.75, 0.47], [0.88, 0.6], [0.97, 0.7], [1.0, 0.72]]
	var prof: Array[Vector2] = []                                  # (radius, y)
	for p: Array in outer:
		prof.append(Vector2(float(p[1]), -float(p[0])) * size)
	prof.append(Vector2(0.67, -1.0) * size)                        # the lip's underside
	for k in range(outer.size() - 2, 2, -1):                       # the inner wall, a bell's thickness in, up to the crown's ceiling
		var p2: Array = outer[k]
		prof.append(Vector2(float(p2[1]) - 0.05, -float(p2[0]) + 0.03) * size)
	prof.append(Vector2(0.0, -0.27) * size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	for i in prof.size() - 1:
		var a := prof[i]
		var b := prof[i + 1]
		var na := _prof_normal(prof, i)
		var nb := _prof_normal(prof, i + 1)
		for j in seg:
			var t0 := TAU * float(j) / float(seg)
			var t1 := TAU * float(j + 1) / float(seg)
			var q := [_lathe(a, t0), _lathe(b, t0), _lathe(b, t1), _lathe(a, t1)]
			var n := [_lathe_n(na, t0), _lathe_n(nb, t0), _lathe_n(nb, t1), _lathe_n(na, t1)]
			_tri(st, q, n, [0, 1, 2])
			_tri(st, q, n, [0, 2, 3])
	# the canons: a half loop of round bar over the crown
	var loop: Array[Vector3] = []
	for k in 9:
		var a2 := PI * float(k) / 8.0
		loop.append(Vector3(cos(a2) * 0.12 * size, sin(a2) * 0.14 * size + 0.02 * size, 0.0))
	var rr := 0.03 * size
	for k in loop.size() - 1:
		var d := (loop[k + 1] - loop[k]).normalized()
		var u := d.cross(Vector3.BACK).normalized()
		var w := d.cross(u).normalized()
		for j in 6:
			var t0 := TAU * float(j) / 6.0
			var t1 := TAU * float(j + 1) / 6.0
			var r0 := u * cos(t0) + w * sin(t0)
			var r1 := u * cos(t1) + w * sin(t1)
			var q2 := [loop[k] + r0 * rr, loop[k + 1] + r0 * rr, loop[k + 1] + r1 * rr, loop[k] + r1 * rr]
			var n2 := [r0, r0, r1, r1]
			_tri(st, q2, n2, [0, 1, 2])
			_tri(st, q2, n2, [0, 2, 3])
	return st.commit()


static func _lathe(p: Vector2, t: float) -> Vector3:
	return Vector3(p.x * cos(t), p.y, p.x * sin(t))


static func _lathe_n(n: Vector2, t: float) -> Vector3:
	return Vector3(n.x * cos(t), n.y, n.x * sin(t)).normalized()


## The profile's outward normal at point i ((radius, y) tangent turned: down the outer wall it faces out, up the inner wall in).
static func _prof_normal(prof: Array[Vector2], i: int) -> Vector2:
	var t := prof[mini(i + 1, prof.size() - 1)] - prof[maxi(i - 1, 0)]
	var n := Vector2(-t.y, t.x)
	return n.normalized() if n.length() > 1e-6 else Vector2.UP


## One triangle of quad q (normals n) by the corner indices `o`, wound so its face is on its normals' side (Godot: clockwise front).
static func _tri(st: SurfaceTool, q: Array, n: Array, o: Array) -> void:
	var v0: Vector3 = q[o[0]]
	var v1: Vector3 = q[o[1]]
	var v2: Vector3 = q[o[2]]
	var nm: Vector3 = (n[o[0]] as Vector3) + (n[o[1]] as Vector3) + (n[o[2]] as Vector3)
	if (v1 - v0).cross(v2 - v0).length_squared() < 1e-12:
		return
	var order := o if (v1 - v0).cross(v2 - v0).dot(nm) < 0.0 else [o[0], o[2], o[1]]
	for c: int in order:
		st.set_normal(n[c])
		st.add_vertex(q[c])
