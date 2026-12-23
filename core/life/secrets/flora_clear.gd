extends RefCounted
## The flora taken off the ground a secret, a camp or a lamp stands on (kit.gd clear_flora / flush_flora). The scan of the instance
## buffers (millions of floats; pure data) runs on the worker pool, one task a buffer; the nodes are touched on the main thread.
## A plant goes whole, by its foot: its drawn parts, then exactly the colliders made for it (a root or a limb's capsule stands up to
## 7 m from its trunk: disabled by where each capsule stood, a felled tree left its roots solid and a kept one lost its own), then
## its entry in the tree list. No class_name: preload by path.

const Flora := preload("res://core/world/realm/realm_flora.gd")
const TreeBody := preload("res://core/world/realm/tree_body.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const TREE_REACH := 34.0               ## a disc's reach to a chunk's middle: a 32 m tree chunk's corner and then some ...
const CELL_REACH := 47.0               ## ... and a far picture's 64 m cell ("Cells_"), whose corner is 45 m out


## Clear `discs` [Vector3(x, z, r)] out of the flora under `host` (RealmFlora). Returns plants hidden.
static func run(host: Node, discs: Array) -> int:
	if host == null or discs.is_empty():
		return 0
	var jobs: Array[Dictionary] = []          ## {mm, buf, stride, count, near, hit, n, id ("" = nothing solid of its own), gone}
	var solids: Array = []                    ## [body, near, chunk origin, first job, end job] of each chunk touched
	for ch in host.get_children():
		var c3 := (ch as Node3D).position if ch is Node3D else Vector3.ZERO
		var reach := CELL_REACH if String(ch.name).begins_with("Cells_") else TREE_REACH
		var near: Array = []
		for d: Vector3 in discs:
			if Vector2(c3.x, c3.z).distance_to(Vector2(d.x, d.y)) < d.z + reach:
				near.append(Vector3(d.x - c3.x, d.y - c3.z, d.z * d.z))     # chunk-local, radius squared
		if near.is_empty():
			continue
		var first := jobs.size()
		var bodies: Array[StaticBody3D] = []
		for mmi_n in ch.get_children():
			if mmi_n is MultiMeshInstance3D:
				var mm := (mmi_n as MultiMeshInstance3D).multimesh
				if mm == null or not mm.has_meta("cpu_buffer"):
					continue
				jobs.append({"mm": mm, "buf": (mm.get_meta("cpu_buffer") as PackedFloat32Array).duplicate(), "stride": 16 if mm.use_colors else 12, "count": mm.instance_count,
					"near": near, "hit": false, "n": 0, "id": _solid_id(String(mmi_n.name)), "gone": []})
			elif mmi_n is StaticBody3D:
				bodies.append(mmi_n)
		for b in bodies:
			solids.append([b, near, c3, first, jobs.size()])
	if not jobs.is_empty():
		var gid := WorkerThreadPool.add_group_task(func(i: int) -> void: _clear_buffer(jobs[i]), jobs.size(), -1, true, "secrets flora clearance")
		WorkerThreadPool.wait_for_group_task_completion(gid)
	var n := 0
	for j: Dictionary in jobs:
		if bool(j.hit):
			var mm: MultiMesh = j.mm
			mm.buffer = j.buf
			mm.set_meta("cpu_buffer", j.buf)
			n += int(j.n)
	for ch in host.get_children():
		if ch.has_meta(&"shell_arrays"):
			_sink_shell(ch as MeshInstance3D, discs)
	var felled := {}                          ## every tree taken out, by its foot (world xz, 5 cm squares)
	for s: Array in solids:
		var caps := {}                        # the centres of the capsules TreeBody.add made for the plants that went
		var feet: Array[Vector3] = []
		for k in range(int(s[3]), int(s[4])):
			var id := String(jobs[k].id)
			for xf: Transform3D in jobs[k].gone:
				feet.append(xf.origin)
				for c: Array in (TreeGen.kind(id).get("col", []) as Array):
					caps[(xf * (c[0] as Vector3) + xf * (c[1] as Vector3)) * 0.5] = true
				var w := xf.origin + (s[2] as Vector3)
				var q := Vector2i(roundi(w.x * 20.0), roundi(w.z * 20.0))
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						felled[q + Vector2i(dx, dz)] = true
		for cs in (s[0] as Node).get_children():
			var shape := (cs as CollisionShape3D).shape if cs is CollisionShape3D else null
			if shape == null:
				continue
			var p := (cs as CollisionShape3D).position
			var off := false
			if shape is CapsuleShape3D:
				off = caps.has(p)
			elif shape is ConvexPolygonShape3D or shape is BoxShape3D:      # a stone in the turf, a cut block, a cairn, a log: at its foot
				off = (s[1] as Array).any(func(d: Vector3) -> bool: return Vector2(p.x - d.x, p.z - d.y).length_squared() < d.z)
			else:                                             # a trunk's core, a stump, a tangle of roots: at or by its foot
				off = feet.any(func(f: Vector3) -> bool: return Vector2(p.x - f.x, p.z - f.z).length_squared() < 0.12)
			if off:
				(cs as CollisionShape3D).disabled = true
	# the birds, the lightning and the rain's cover plan from the tree list: a felled tree's entry keeps its place in it (they hold
	# indices) and stands nowhere
	if not felled.is_empty():
		for t: Array in Flora.trees:
			var b: Vector3 = t[0]
			if felled.has(Vector2i(roundi(b.x * 20.0), roundi(b.z * 20.0))):
				t[0] = Vector3(9999.0, 0.0, 9999.0)
				t[3] = 0.0
	return n


## The canopy shell (the woods past 170 m) keeps a felled crown's bump: its points over a disc are sunk under the land.
static func _sink_shell(mi: MeshInstance3D, discs: Array) -> void:
	var arrays: Array = mi.get_meta(&"shell_arrays")
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := mi.mesh.get_aabb()
	var hit := false
	for d: Vector3 in discs:
		var at := Vector2(d.x - mi.position.x, d.y - mi.position.z)
		if not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(d.z).has_point(at):
			continue
		for i in verts.size():
			if at.distance_squared_to(Vector2(verts[i].x, verts[i].z)) < d.z * d.z:
				verts[i].y -= 40.0
				hit = true
	if not hit:
		return
	arrays[Mesh.ARRAY_VERTEX] = verts
	var m := mi.mesh as ArrayMesh
	var mat := m.surface_get_material(0)
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, mat)


## How far from its foot a tree of kind `id` with a trunk `r` m through stops a walker: its solid wood (TreeGen's capsules) between a
## step's height and the head, the roots' tips he steps over left out.
static func wood_reach(id: String, r: float) -> float:
	var kd: Dictionary = TreeGen.kind(id)
	var sc := r / maxf(float(kd.get("r", 0.0)), 0.01) if float(kd.get("r", 0.0)) > 0.0 else 1.0
	var out := r
	for c: Array in (kd.get("col", []) as Array):
		var cr := float(c[2]) * sc
		for q in 5:
			var p := (c[0] as Vector3).lerp(c[1], float(q) / 4.0) * sc
			if p.y + cr > 0.45 and p.y - cr < 1.7:
				out = maxf(out, Vector2(p.x, p.z).length() + cr)
	return out


## The kind ("oak_3") a flora batch draws when it is the part that stands for the plant (its wood) and the plant has a body; "" else.
static func _solid_id(nm: String) -> String:
	if not nm.begins_with("Flora_") or not nm.ends_with("_s"):
		return ""
	var id := nm.trim_prefix("Flora_").trim_suffix("_s")
	return id if TreeBody.is_wood(id) or id.begins_with("roots_") else ""


## One flora buffer: every instance inside a cleared disc is collapsed to nothing and sunk (the work of a worker: it reads and writes
## its own job's buffer only).
static func _clear_buffer(j: Dictionary) -> void:
	var buf: PackedFloat32Array = j.buf
	var stride: int = j.stride
	var near: Array = j.near
	var gone: Array = j.gone
	var solid := String(j.id) != ""
	var hit := false
	var n := 0
	for i: int in int(j.count):
		var o := i * stride
		var lx := buf[o + 3]
		var lz := buf[o + 11]
		for d: Vector3 in near:
			var dx := lx - d.x
			var dz := lz - d.y
			if dx * dx + dz * dz < d.z:
				if solid and buf[o + 5] != 0.0:           # (its height column: not one an earlier pass took)
					gone.append(Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
						Vector3(lx, buf[o + 7], lz)))
				for k: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
					buf[o + k] = 0.0
				buf[o + 7] -= 50.0
				hit = true
				n += 1
				break
	j.buf = buf
	j.hit = hit
	j.n = n
