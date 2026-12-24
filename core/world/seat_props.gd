class_name SeatProps
extends RefCounted
## MultiMesh buffer helpers for seating scattered instances on the ground (core/world/realm/final_seat.gd), and the vertex
## island finder the ground probes use (zz/ground_probe.gd, zz/building_ground.gd).
## (30 Nov: `seat()` and everything under it (the old stair's glow-cap, grass and pebble cells, the "Hero*" mushrooms rebuilt
## by mushroom_mesh.gd, the island-to-piece grouping and a terrain height field) was only ever called on the Glimmers node,
## which holds lights and nothing it matched: it did nothing in any build. Removed with mushroom_mesh.gd, its only user; the
## world has no glowing mushrooms (Luke, 16 Nov).)


## Union-find over vertices welded by position: one id per connected island (index = vertex).
static func island_of(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var weld := {}
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		var key := Vector3i((verts[i] * 500.0).round())
		parent[i] = weld.get(key, i)
		if not weld.has(key):
			weld[key] = i
	var find := func(a: int) -> int:
		while parent[a] != a:
			a = parent[a]
		return a
	for t in range(0, idx.size(), 3):
		var r0: int = find.call(idx[t])
		for k in [1, 2]:
			var rk: int = find.call(idx[t + k])
			if rk != r0:
				parent[rk] = r0
	var used := PackedByteArray()
	used.resize(verts.size())
	for i in idx:
		used[i] = 1
	var out := PackedInt32Array()
	out.resize(verts.size())
	for i in verts.size():
		out[i] = find.call(i) if used[i] == 1 else -1
	return out


## Write the edited buffer and keep the CPU copy on the MultiMesh: reading `buffer` back in the
## same frame returns the GPU's stale data (seen on Metal), so WorldLanes.cull_scatter used to
## write the old heights straight back. custom_aabb grows to the moved instances so the cell is
## not frustum-culled where its foliage dropped with the terraces.
static func _commit(mm: MultiMesh, buf: PackedFloat32Array) -> void:
	mm.buffer = buf
	mm.set_meta("cpu_buffer", buf)
	if mm.custom_aabb.size == Vector3.ZERO:
		return
	var box := mm.custom_aabb
	var stride := _stride(mm)
	for i in mm.instance_count:
		var o := i * stride
		box = box.expand(Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
	mm.custom_aabb = box


## Copy of a MultiMesh with its layout set before its buffer (Resource.duplicate() restores the
## buffer first on some, which fails with "different size from the existing buffer").
static func _clone_mm(src: MultiMesh, filled := true) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = src.transform_format
	mm.use_colors = src.use_colors
	mm.use_custom_data = src.use_custom_data
	mm.mesh = src.mesh
	mm.custom_aabb = src.custom_aabb
	mm.instance_count = src.instance_count
	mm.visible_instance_count = src.visible_instance_count
	if not filled or DisplayServer.get_name() == "headless":
		return mm                               # the dummy renderer refuses its own buffer back
	var b := src.buffer
	if b.size() == mm.buffer.size():
		mm.buffer = b
	return mm


static func _stride(mm: MultiMesh) -> int:
	return 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)


## MultiMesh buffer rows: basis row + origin component, three times (TRANSFORM_3D).
static func _xf_at(buf: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(
		Vector3(buf[o], buf[o + 4], buf[o + 8]),
		Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
		Vector3(buf[o + 2], buf[o + 6], buf[o + 10]),
		Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))


static func _put_xf(buf: PackedFloat32Array, o: int, t: Transform3D) -> void:
	var b := t.basis
	buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = t.origin.x
	buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = t.origin.y
	buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = t.origin.z
