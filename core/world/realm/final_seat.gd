extends RefCounted
## (No class_name: const FinalSeat := preload("res://core/world/realm/final_seat.gd").)
## Props that were set down on the ground as it was and then stood on ground the terrain settle moved (TerrainStamp.settle lowers and raises the land under
## the floors by up to a metre): the Keg's barrels hung 0.9 m over the new turf beside it. Run after the settle with the Realm's other floors in: every
## instance of a MultiMesh in group `final_seat` whose first thing below is the terrain (not a floor, a deck, a step: those hold it up) is put on the ground
## as it now is, never moved more than MAX_MOVE, and a prop buried by more than BURIED is raised to a hand under. Build-time only.

const SeatProps := preload("res://core/world/seat_props.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Phys := preload("res://core/util/phys.gd")
const MAX_MOVE := 1.3
const FLOAT_OVER := 0.07
const BURIED := 0.45

static var last := ""


static func settle(root: Node) -> int:
	var list: Array[MultiMeshInstance3D] = []
	var asks: Array = []                           # the batches whose placer kept no copy of its buffer: read in one call on the render thread
	for n in root.get_tree().get_nodes_in_group(&"final_seat"):
		var c := n as MultiMeshInstance3D
		if c == null or c.multimesh == null or not root.is_ancestor_of(c) or c.multimesh.transform_format != MultiMesh.TRANSFORM_3D:
			continue
		list.append(c)
		asks.append(RID() if c.multimesh.has_meta("cpu_buffer") else c.multimesh.get_rid())
	var got: Variant = await RenderRead.run(root.get_tree(), func() -> Array:
		return asks.map(func(r: RID) -> PackedFloat32Array: return RenderingServer.multimesh_get_buffer(r) if r.is_valid() else PackedFloat32Array()))
	await Phys.window(root.get_tree())
	var space := (root as Node3D).get_world_3d().direct_space_state
	var moved := 0
	var seen := 0
	for k in list.size():
		var mmi := list[k]
		var mm := mmi.multimesh
		var buf: PackedFloat32Array = (mm.get_meta("cpu_buffer") as PackedFloat32Array).duplicate() if mm.has_meta("cpu_buffer") else (got as Array)[k]
		var stride := SeatProps._stride(mm)
		if buf.size() != mm.instance_count * stride:
			mmi.remove_meta(&"solids")
			continue
		var gx := mmi.global_transform
		var inv := gx.affine_inverse()
		var changed := 0
		var rest: PackedByteArray = mmi.multimesh.get_meta(&"rest") if mmi.multimesh.has_meta(&"rest") else PackedByteArray()
		for i in mm.instance_count:
			var o := i * stride
			var xf := gx * SeatProps._xf_at(buf, o)
			var p := xf.origin
			seen += 1
			# how a kit's piece rests (WonderKit's meta `rest`): 0 on the land, 1 where it was put, 2 on another piece (a crate on a crate, the
			# crocks on a stall): that one goes with the land, it is not put down on it
			var how := rest[i] if i < rest.size() else 0
			if how == 1:
				continue
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * (MAX_MOVE + 0.3), Layers.WORLD))
			var g := NAN
			if h.is_empty():
				h = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * (MAX_MOVE + 0.2), p + Vector3.UP * 0.6, Layers.WORLD))      # buried: the ground is over it
				if not h.is_empty() and String((h.collider as Node).name).begins_with("Terrain"):
					g = (h.position as Vector3).y
			elif String((h.collider as Node).name).begins_with("Terrain"):
				g = (h.position as Vector3).y
			if is_nan(g) and (how == 0 or not h.is_empty()):
				continue
			var dy := g - p.y
			var ny := p.y
			if how == 2:
				var went := TerrainStamp.settle_delta_at(p.x, p.z)
				ny = p.y + went if absf(went) > FLOAT_OVER else p.y
			elif dy < -FLOAT_OVER and dy >= -MAX_MOVE:
				ny = g - 0.02
			elif dy > BURIED and dy <= MAX_MOVE and not _sunk(p):
				ny = g - 0.1
			if ny != p.y:
				SeatProps._put_xf(buf, o, inv * Transform3D(xf.basis, Vector3(p.x, ny, p.z)))
				PropSolids.follow(mmi, i, ny - p.y)       # (its collider, when the placer gave it one)
				changed += 1
		mmi.remove_meta(&"solids")                     # (read only here: a meta left on would keep the batch out of the merges)
		if changed > 0:
			mm = SeatProps._clone_mm(mm, false)
			SeatProps._commit(mm, buf)
			mmi.multimesh = mm
			moved += changed
	last = "%d of %d instances put on the settled ground" % [moved, seen]
	print("FINAL_SEAT ", last)
	return moved


## A piece sunk into a slope on purpose: a builder sets a wide one on the lowest ground under its footprint, so the land at its middle
## covers its foot (the hidden caches' stumps and slabs were lifted half a metre out from under their chests). The ground there has not
## risen since, and the lowest of it a step round is no higher than its foot.
static func _sunk(p: Vector3) -> bool:
	if TerrainStamp.delta_at(p.x, p.z) > 0.1:
		return false
	for k in 8:
		var a := TAU * float(k) / 8.0
		if TerrainStamp.ground_at(p.x + cos(a) * 1.3, p.z + sin(a) * 1.3) - p.y <= BURIED:
			return true
	return false


## The flora's ground cover on the settled ground (W105, 2 Dec). RealmFlora (and flora_layers, ground_detail into its chunks) grows
## before TerrainStamp.settle moves the land under the floors; grass, ferns and flowers next to a floor were left at the old ground,
## in the air or under the turf. Each chunk batch that meets a settled square has every instance moved by the settle's own change
## there (TerrainStamp.settle_delta_at: no rays). Run right after settle(), before the merges.
const FOLLOW_CELL := 16.0
static func flora(root: Node) -> int:
	var cells := TerrainStamp.settled_cells(FOLLOW_CELL)
	var host := root.find_child("RealmFlora", true, false)
	if cells.is_empty() or host == null:
		return 0
	var moved := 0
	var list: Array[MultiMeshInstance3D] = []
	var rids: Array = []
	for n in host.find_children("*", "MultiMeshInstance3D", true, false):
		var c := n as MultiMeshInstance3D
		if c.multimesh == null or c.multimesh.transform_format != MultiMesh.TRANSFORM_3D or c.multimesh.instance_count == 0:
			continue
		list.append(c)
		rids.append(c.multimesh.get_rid())
	# (every batch's box in one call: asked one by one, each of the 46,000 waited for the renderer)
	var boxes: Variant = await RenderRead.run(root.get_tree(), func() -> Array: return rids.map(RenderingServer.multimesh_get_aabb))
	for k in list.size():
		var mmi := list[k]
		var wb := mmi.global_transform * ((boxes as Array)[k] as AABB)
		var hit := false
		for cx in range(floori(wb.position.x / FOLLOW_CELL), floori(wb.end.x / FOLLOW_CELL) + 1):
			for cz in range(floori(wb.position.z / FOLLOW_CELL), floori(wb.end.z / FOLLOW_CELL) + 1):
				if cells.has(Vector2i(cx, cz)):
					hit = true
		if not hit:
			continue
		var mm := mmi.multimesh
		var buf: PackedFloat32Array = (mm.get_meta("cpu_buffer") as PackedFloat32Array).duplicate() if mm.has_meta("cpu_buffer") else mm.buffer
		var stride := SeatProps._stride(mm)
		if buf.size() != mm.instance_count * stride:
			continue
		var gx := mmi.global_transform
		var inv := gx.affine_inverse()
		var changed := 0
		for i in mm.instance_count:
			var o := i * stride
			var xf := gx * SeatProps._xf_at(buf, o)
			if not cells.has(Vector2i(floori(xf.origin.x / FOLLOW_CELL), floori(xf.origin.z / FOLLOW_CELL))):
				continue
			var dy := TerrainStamp.settle_delta_at(xf.origin.x, xf.origin.z)
			if absf(dy) < 0.02:
				continue
			SeatProps._put_xf(buf, o, inv * Transform3D(xf.basis, xf.origin + Vector3(0.0, dy, 0.0)))
			changed += 1
		if changed > 0:
			mm = SeatProps._clone_mm(mm, false)
			SeatProps._commit(mm, buf)
			mmi.multimesh = mm
			moved += changed
	print("FINAL_SEAT flora %d instances and %d solids follow the settled ground" % [moved, _flora_solids(host, cells)])
	return moved


## The flora's solids (each chunk's FloraBody: trunks, limbs, logs, stones) and RealmFlora.trees moved as the plants they belong to: a
## limb's shape hangs metres off its trunk, so a shape within a tree's reach takes the change at that tree's foot, any other its own.
static func _flora_solids(host: Node, cells: Dictionary) -> int:
	var feet := {}                                 # 4 m cell -> [[foot (xz), the change there], ..]: the trees in the settled squares
	for t: Array in Flora.trees:
		var b: Vector3 = t[0]
		if not cells.has(Vector2i(floori(b.x / FOLLOW_CELL), floori(b.z / FOLLOW_CELL))):
			continue
		var dy := TerrainStamp.settle_delta_at(b.x, b.z)
		t[0] = b + Vector3(0.0, dy, 0.0)
		var c := Vector2i(floori(b.x / 4.0), floori(b.z / 4.0))
		if not feet.has(c):
			feet[c] = []
		(feet[c] as Array).append([Vector2(b.x, b.z), dy])
	var n := 0
	for body in host.find_children("FloraBody", "StaticBody3D", true, false):
		for cs: Node in body.get_children():
			var p := (cs as Node3D).global_position
			if not cells.has(Vector2i(floori(p.x / FOLLOW_CELL), floori(p.z / FOLLOW_CELL))):
				continue
			var dy := TerrainStamp.settle_delta_at(p.x, p.z)
			var sh := (cs as CollisionShape3D).shape
			if sh is CapsuleShape3D or sh is CylinderShape3D:                # (a tree's wood; the logs' and stones' own are boxes and hulls)
				var best := 4.0
				for i in range(-1, 2):
					for j in range(-1, 2):
						for f: Array in feet.get(Vector2i(floori(p.x / 4.0) + i, floori(p.z / 4.0) + j), []):
							var d := (f[0] as Vector2).distance_to(Vector2(p.x, p.z))
							if d < best:
								best = d
								dy = float(f[1])
			if absf(dy) >= 0.02:
				(cs as Node3D).global_position.y = p.y + dy
				n += 1
	return n
