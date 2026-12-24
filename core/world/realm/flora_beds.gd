extends RefCounted
## (No class_name: const FloraBeds := preload("res://core/world/realm/flora_beds.gd").)
## No plant stands up through a thing that was built (24 Dec). The flora grows before most of the places are built (the edge's rocks, the
## landmarks, the March Wall, the camps, the towns' boats) and is told only the ground they reserved, so grass came out of the tops of
## boulders and cairns, out of the great oak's roots, the wall's skirts and the bedrolls in the camps' tents. Two ways in:
##   through(root)      once, on the settled ground with every place standing: a low plant with a hard top between its foot and its tip goes
##   under(from, beds)  a builder that lays its things down later than that names what it laid
## A plant that goes is closed to nothing in its own batch (all its parts, near and far): the scatter is not rolled again, so every other plant,
## tree and log stands where it stood, and the open country keeps all of its grass. A top less than CRACK over the turf is a flagstone or a kerb
## sunk in it: the tufts in its cracks stay.
## The first is a search over the finished world, stored by placement_cache.gd (its key holds every placement script's source and the
## flora's own fingerprint, so a change of either solves it again); a warm boot only closes the plants it names. Build-time only.

const PlacementCache := preload("res://core/world/realm/placement_cache.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")

const PASS := "flora_beds"
const LOW := ["grass", "tallgrass", "flowers", "heather", "fern", "shrub", "gorse", "bramble", "mushroom", "glowcap", "reeds", "cattail", "deadbush"]
const PARTS := ["s", "c", "cn", "cf"]  ## flora_emit.gd's parts of a low plant (one buffer order for all of them)
const CRACK := 0.08                    ## m over the plant's foot: a top lower than this is grown through
const TIP := 0.03                      ## m of a plant that may show through a top before it goes
const REACH := 1.2                     ## m of a plant that is looked at: a shrub's crown over a low wall's top is a shrub behind a wall
const FLAT := 0.5                      ## the least up-facing a top is (its normal's y): grass at the foot of a steep face stays
const CELLS := 6                       ## a chunk is felt in CELLS x CELLS squares for anything solid before its plants are
## what the first pass looks at: places every night builds alike. (Not the wayside's ruins, which a streamed night builds late, nor what is
## dressed round them, nor what a save changes: the gathering spots.)
const HOSTS := ["RealmPois", "RealmWayfinding", "RealmLore", "RealmRift", "Outcrops"]
const HOST_KINDS := ["Cave", "Hall_", "TitanGate_"]
const LATE := "Wayside"
## places whose solids are smaller than what is drawn (the edge rocks' hulls, the wall's battered skirts): asked by their drawn faces too
const DRAWN := [^"RealmWayfinding/EdgeRocks", ^"RealmPois/R37South/MarchWall"]


## Every low plant that stands up through one of the places closed. Returns how many. Call it in the physics window.
static func through(root: Node) -> int:
	var host := root.get_node_or_null(^"RealmFlora")
	if host == null or "--no-flora-beds" in OS.get_cmdline_user_args():
		return 0
	var t := Time.get_ticks_usec()
	var k := PlacementCache.key(PASS, [Flora.last_fp])
	var hit: Variant = PlacementCache.load_picks(PASS, k)
	var picks: Dictionary
	if hit != null and not PlacementCache.verify:
		picks = (hit as Dictionary).get("gone", {})
		PlacementCache.note(PASS, "hit")
	else:
		picks = _solve(root, host)
		var store := {"gone": picks}
		if hit == null:
			PlacementCache.save_picks(k, store)
			PlacementCache.note(PASS, "miss")
			if PlacementCache.verify:
				PlacementCache.compare(PASS, k, store, PlacementCache.load_picks(PASS, k))
		else:
			PlacementCache.compare(PASS, k, store, hit)
	var n := _close(host, picks)
	PlacementCache.lap(PASS, t)
	print("FLORA beds: %d plants stood up through what was built, closed in %d batches" % [n, picks.size()])
	return n


## The low plants whose foot is inside one of `beds` closed: [Transform3D of the thing, Rect2 its footprint (its own x and z), its height].
## `from` is any node of the night (the flora is found above it). Returns how many.
static func under(from: Node, beds: Array) -> int:
	var host: Node = null
	var up := from
	while up != null and host == null:
		host = up.get_node_or_null(^"RealmFlora")
		up = up.get_parent()
	if host == null or beds.is_empty():
		return 0
	var by_chunk := {}                             # a chunk's name -> [[world bounds, the thing's inverse, footprint, height]]
	for b: Array in beds:
		var xf: Transform3D = b[0]
		var foot: Rect2 = b[1]
		var wb := xf * AABB(Vector3(foot.position.x, 0.0, foot.position.y), Vector3(foot.size.x, float(b[2]), foot.size.y))
		_file(by_chunk, Rect2(wb.position.x, wb.position.z, wb.size.x, wb.size.z), [xf.affine_inverse(), foot, float(b[2])])
	var picks := {}
	for cn: String in by_chunk:
		var ch := host.get_node_or_null(NodePath(cn))
		if ch == null:
			continue
		var c := (ch as Node3D).global_position
		var near: Array = by_chunk[cn]
		for pl: Array in _plants(ch):
			var buf: PackedFloat32Array = pl[1]
			var stride: int = pl[2]
			var gone := PackedInt32Array()
			for i in buf.size() / stride:
				var o := i * stride
				if buf[o + 5] == 0.0:
					continue                       # (one an earlier clearing took)
				var x := c.x + buf[o + 3]
				var z := c.z + buf[o + 11]
				for e: Array in near:
					if not (e[0] as Rect2).has_point(Vector2(x, z)):
						continue
					var q := (e[1] as Transform3D) * Vector3(x, c.y + buf[o + 7], z)
					if (e[2] as Rect2).has_point(Vector2(q.x, q.z)) and q.y > -REACH and q.y < float(e[3]):
						gone.append(i)
						break
			if not gone.is_empty():
				picks["%s|%s" % [cn, pl[0]]] = gone
	return _close(host, picks)


# --- the search ------------------------------------------------------------------------------------

## "chunk's name|plant's kind" -> the instances (by their place in the batch) that stand up through something.
static func _solve(root: Node, host: Node) -> Dictionary:
	var space := (root as Node3D).get_world_3d().direct_space_state
	var own: Array[RID] = []                       # the land and the wood itself
	for b: Node in root.find_children("*", "StaticBody3D", true, false):
		if String(b.name).begins_with("Terrain") or b.name == &"FloraBody":
			own.append((b as StaticBody3D).get_rid())
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Layers.WORLD | Layers.PROPS, own)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.exclude = own
	var drawn := _drawn(root)
	var known := {}                                # a body's id -> is it one of the places'
	var picks := {}
	for ch: Node in host.get_children():
		if not String(ch.name).begins_with("Chunk_"):
			continue
		var c := (ch as Node3D).global_position
		var near: Array = drawn.get(String(ch.name), [])
		var felt := _felt(space, q, c)
		if felt.is_empty() and near.is_empty():
			continue
		for pl: Array in _plants(ch):
			var buf: PackedFloat32Array = pl[1]
			var stride: int = pl[2]
			var tall := Flora.mesh_aabb(pl[0]).end.y
			var gone := PackedInt32Array()
			for i in buf.size() / stride:
				var o := i * stride
				var h := minf(tall * Vector3(buf[o + 1], buf[o + 5], buf[o + 9]).length(), REACH) - TIP
				if h <= CRACK:
					continue
				var lx := buf[o + 3]
				var lz := buf[o + 11]
				var p := Vector3(c.x + lx, c.y + buf[o + 7], c.z + lz)
				if (not felt.is_empty() and felt[_cell(lz) * CELLS + _cell(lx)] == 1 and _under_solid(root, space, ray, known, p, h)) or _under_drawn(near, p, h):
					gone.append(i)
			if not gone.is_empty():
				picks["%s|%s" % [ch.name, pl[0]]] = gone
	return picks


## The low plants of a chunk, each kind once whatever its parts: [kind ("grass_17"), its buffer, floats an instance].
static func _plants(ch: Node) -> Array:
	var out: Array = []
	var seen := {}
	for n: Node in ch.get_children():
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or not mmi.has_meta(&"flora") or not String((mmi.get_meta(&"flora") as Array)[0]) in LOW:
			continue
		var id := String(mmi.name).trim_prefix("Flora_")
		id = id.substr(0, id.rfind("_"))
		if seen.has(id):
			continue
		seen[id] = true
		var mm := mmi.multimesh
		out.append([id, mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer, 16 if mm.use_colors else 12])
	return out


static func _cell(along: float) -> int:
	return clampi(int((along / Flora.CHUNK + 0.5) * CELLS), 0, CELLS - 1)


## Which of a chunk's squares hold anything solid near the ground (1 each), empty when none does.
static func _felt(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, c: Vector3) -> PackedByteArray:
	const W := Flora.CHUNK / CELLS
	var g := PackedFloat32Array()                  # the land at the squares' corners
	var lo := INF
	var hi := -INF
	for j in CELLS + 1:
		for i in CELLS + 1:
			var y := Flora.ground_y(c.x + (i - CELLS * 0.5) * W, c.z + (j - CELLS * 0.5) * W)
			g.append(y)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	if not _solid_in(space, q, Vector2(c.x, c.z), Flora.CHUNK, lo, hi):
		return PackedByteArray()
	var out := PackedByteArray()
	for j in CELLS:
		for i in CELLS:
			var a := j * (CELLS + 1) + i
			var b := a + CELLS + 1
			var at := Vector2(c.x + (i + 0.5 - CELLS * 0.5) * W, c.z + (j + 0.5 - CELLS * 0.5) * W)
			out.append(1 if _solid_in(space, q, at, W, minf(minf(g[a], g[a + 1]), minf(g[b], g[b + 1])), maxf(maxf(g[a], g[a + 1]), maxf(g[b], g[b + 1]))) else 0)
	return out


## Anything solid over a square `w` m wide whose land runs from `lo` to `hi` (a metre of slack each way: the settle moved some of it).
static func _solid_in(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, at: Vector2, w: float, lo: float, hi: float) -> bool:
	(q.shape as BoxShape3D).size = Vector3(w, hi - lo + REACH + 2.0, w)
	q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, (lo + hi + REACH) * 0.5, at.y))
	return not space.intersect_shape(q, 1).is_empty()


static func _under_solid(root: Node, space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, known: Dictionary, p: Vector3, h: float) -> bool:
	ray.from = p + Vector3.UP * h
	ray.to = p + Vector3.UP * CRACK
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y < FLAT:
		return false
	var id: int = hit.collider_id
	if not known.has(id):
		known[id] = _of_a_place(root, hit.collider as Node)
	return known[id]


static func _of_a_place(root: Node, body: Node) -> bool:
	if not (body is StaticBody3D) or body is AnimatableBody3D:
		return false
	var n := body
	while n != null and n.get_parent() != root:
		if n.name == LATE:
			return false
		n = n.get_parent()
	if n == null:
		return false
	var top := String(n.name)
	return top in HOSTS or HOST_KINDS.any(func(kind: String) -> bool: return top.begins_with(kind))


## DRAWN's near meshes by the chunks they reach: a chunk's name -> [[world bounds, world to mesh, its faces]].
static func _drawn(root: Node) -> Dictionary:
	var out := {}
	var faces := {}                                # Mesh -> TriangleMesh (the edge's 500 rocks are a couple of dozen meshes)
	for path: NodePath in DRAWN:
		var h := root.get_node_or_null(path)
		if h == null:
			continue
		for n: Node in h.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.visibility_range_begin > 0.0:      # (a far silhouette)
				continue
			if not faces.has(mi.mesh):
				faces[mi.mesh] = mi.mesh.generate_triangle_mesh()
			if faces[mi.mesh] == null:
				continue
			var b := mi.global_transform * mi.get_aabb()
			_file(out, Rect2(b.position.x, b.position.z, b.size.x, b.size.z), [mi.global_transform.affine_inverse(), faces[mi.mesh]])
	return out


static func _under_drawn(near: Array, p: Vector3, h: float) -> bool:
	for e: Array in near:
		if not (e[0] as Rect2).has_point(Vector2(p.x, p.z)):
			continue
		var inv: Transform3D = e[1]
		var hit := (e[2] as TriangleMesh).intersect_segment(inv * (p + Vector3.UP * h), inv * (p + Vector3.UP * CRACK))
		if not hit.is_empty() and absf((inv.basis.transposed() * (hit.get("normal", Vector3.UP) as Vector3)).normalized().y) >= FLAT:
			return true
	return false


## `what` filed under every chunk its bounds `r` reach, the bounds in front.
static func _file(by_chunk: Dictionary, r: Rect2, what: Array) -> void:
	var e: Array = [r]
	e.append_array(what)
	for j in range(floori(r.position.y / Flora.CHUNK), floori(r.end.y / Flora.CHUNK) + 1):
		for i in range(floori(r.position.x / Flora.CHUNK), floori(r.end.x / Flora.CHUNK) + 1):
			var cn := "Chunk_%d_%d" % [i, j]
			if not by_chunk.has(cn):
				by_chunk[cn] = []
			(by_chunk[cn] as Array).append(e)


# --- the plants themselves -------------------------------------------------------------------------

## The named instances closed to nothing where they stand (not sunk: a batch's box, and with it its range, stays as it was), written whole.
static func _close(host: Node, picks: Dictionary) -> int:
	var n := 0
	for key: String in picks:
		var ch := host.get_node_or_null(NodePath(key.get_slice("|", 0)))
		if ch == null:
			continue
		var gone: PackedInt32Array = picks[key]
		var met := false
		for part: String in PARTS:
			var mmi := ch.get_node_or_null(NodePath("Flora_%s_%s" % [key.get_slice("|", 1), part])) as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var mm := mmi.multimesh
			var buf: PackedFloat32Array = (mm.get_meta("cpu_buffer") as PackedFloat32Array).duplicate() if mm.has_meta("cpu_buffer") else mm.buffer
			var stride := 16 if mm.use_colors else 12
			for i in gone:
				var o := i * stride
				if o + stride > buf.size():
					continue
				for k: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
					buf[o + k] = 0.0
			mm.buffer = buf
			mm.set_meta("cpu_buffer", buf)
			met = true
		if met:
			n += gone.size()
	return n
