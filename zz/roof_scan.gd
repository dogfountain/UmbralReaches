extends Node
## Drawn roofs with no collider (1 Dec, Luke under Hearthward's gate in a storm: "underneath shelter, but rain"). The shelter
## (core/weather/shelter.gd) sees only colliders, so a roof, porch, canopy or gate drawn with posts alone lets the rain fall under it.
## Boots the real night, copies every drawn mesh (bar foliage, water, glow and FX) into a private physics space, then on a 0.5 m grid
## under each mesh that rises over 2 m: from the land's top (or a floor under 2 m) with 2 m clear to stand in, a ray up through the
## drawn faces and one up through the colliders the shelter casts against (WORLD | PROPS). Drawn over, nothing collided over: a cell.
## Cells are joined into patches; a patch of 2 m2 or more prints as ROOF_SCAN gap (centre, size, the drawn underside's height over the
## floor, the mesh nodes over it). Registered rooms (Interiors) are skipped: the weather shuts inside them. Ends ROOF_SCAN done n. Not a test: run on demand.
##   godot --headless --path . res://zz/roof_scan.tscn [-- --min=8] [--only=x0:z0:x1:z1]

const RL := preload("res://core/world/realm/realm_land.gd")
const STEP := 0.5
const SKIP := ["leaf", "grass", "water", "brine", "flora", "card", "glow", "halo", "fern", "reed", "petal", "web", "flame", "smoke",
	"mist", "decal", "ivy", "vine", "foliage", "heather", "litter", "brush", "twig", "shrub", "bush", "tuft", "flower", "herb", "weed",
	"tree", "crown", "canopy_l", "sky", "fog", "cloud", "rain", "snow", "weather", "terrain", "land", "lava", "ember", "fire", "light",
	"wanderer", "player", "rig", "shade", "villager", "folk", "beam_fx", "trail", "ripple", "puddle", "ocean", "lake", "river", "sea",
	"haze", "farmesh", "farmodel", "_far", "_lod"]

var main: Node
var started := false
var min_cells := 8
var only := Rect2()
var _space := RID()
var _names := {}              # render body RID -> mesh node name


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--min="):
			min_cells = int(a.trim_prefix("--min="))
		elif a.begins_with("--only="):
			var g := a.trim_prefix("--only=").split(":")
			only = Rect2(float(g[0]), float(g[1]), float(g[2]) - float(g[0]), float(g[3]) - float(g[1]))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _physics_process(_d: float) -> void:
	if started or main == null or not main.has_meta("realm_done"):
		return
	started = true
	await _run()
	print("ROOF_SCAN quit")
	get_tree().quit()


func _skip(n: Node) -> bool:
	var p := String(n.get_path()).to_lower()
	for s: String in SKIP:
		if p.contains(s):
			return true
	return false


func _run() -> void:
	_space = PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(_space, true)
	var boxes: Array[AABB] = []
	var tris := 0
	for gi: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not (gi is MeshInstance3D or gi is MultiMeshInstance3D) or not (gi as Node3D).is_visible_in_tree() or _skip(gi):
			continue
		var xfs: Array[Transform3D] = []
		var mesh: Mesh
		var g3 := gi as Node3D
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			xfs.append(g3.global_transform)
		else:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.instance_count > 400:
				continue                                    # scatter (stones, flora): not roofs
			mesh = mm.mesh
			for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
				xfs.append(g3.global_transform * mm.get_instance_transform(i))
		if mesh == null or _skip_mesh(mesh):
			continue
		var faces := mesh.get_faces()
		if faces.is_empty():
			continue
		var la := mesh.get_aabb()
		for xf in xfs:
			var bb := xf * la
			if bb.size.x > 400.0 or bb.size.z > 400.0:
				continue
			var gy := RL.height_at(bb.get_center().x, bb.get_center().z)
			if bb.end.y < gy + 2.0:
				continue
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(faces)
			var body := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(body, _space)
			PhysicsServer3D.body_add_shape(body, sh.get_rid(), xf)
			PhysicsServer3D.body_set_collision_layer(body, 1)
			set_meta("sh_%d" % body.get_id(), sh)           # keep the shape alive
			_names[body.get_id()] = _label(gi)
			boxes.append(bb)
			tris += faces.size() / 3
	print("ROOF_SCAN render space: %d placements, %d tris" % [boxes.size(), tris])
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rs := PhysicsServer3D.space_get_direct_state(_space)
	var ws := (main as Node3D).get_world_3d().direct_space_state
	var qr := PhysicsRayQueryParameters3D.new()
	qr.hit_back_faces = true
	var qw := PhysicsRayQueryParameters3D.new()
	qw.collision_mask = Layers.WORLD | Layers.PROPS
	qw.hit_from_inside = true
	var p := get_tree().get_first_node_in_group(Groups.PLAYER)
	if p is CollisionObject3D:
		qw.exclude = [(p as CollisionObject3D).get_rid()]
	var seen := {}
	var flagged := {}                                       # cell -> [x, z, floor, drawn y, name]
	var cells := 0
	for bb in boxes:
		var x0 := floori(bb.position.x / STEP)
		var z0 := floori(bb.position.z / STEP)
		for cx in range(x0, floori(bb.end.x / STEP) + 1):
			for cz in range(z0, floori(bb.end.z / STEP) + 1):
				var c := Vector2i(cx, cz)
				if seen.has(c):
					continue
				seen[c] = true
				var x := (cx + 0.5) * STEP
				var z := (cz + 0.5) * STEP
				if only.has_area() and not only.has_point(Vector2(x, z)):
					continue
				cells += 1
				var g := RL.height_at(x, z)
				qr.from = Vector3(x, g + 2.0, z)
				qr.to = Vector3(x, g + 30.0, z)
				var dr := rs.intersect_ray(qr)
				if dr.is_empty():
					continue
				# the floor: the land, or a deck or floor under 2 m over it
				qw.hit_from_inside = false
				qw.from = Vector3(x, g + 1.9, z)
				qw.to = Vector3(x, g - 0.5, z)
				var fl := ws.intersect_ray(qw)
				var f := (fl.position as Vector3).y if not fl.is_empty() else g
				if (dr.position as Vector3).y < f + 2.0:
					continue
				if Interiors.at(Vector3(x, f + 1.0, z)) > 0.0:
					continue                                # a registered room: the weather is shut off inside it
				qr.from = Vector3(x, f + 0.25, z)            # nothing drawn where he stands (inside a drawn rock or wall: not a roof)
				qr.to = Vector3(x, f + 2.0, z)
				if not rs.intersect_ray(qr).is_empty():
					continue
				qw.hit_from_inside = true                   # 2 m clear to stand in (not inside a wall, a crate, a post)
				qw.from = Vector3(x, f + 0.25, z)
				qw.to = Vector3(x, f + 2.0, z)
				if not ws.intersect_ray(qw).is_empty():
					continue
				qw.hit_from_inside = false
				qw.from = Vector3(x, f + 1.7, z)
				qw.to = Vector3(x, f + 30.0, z)
				if not ws.intersect_ray(qw).is_empty():
					continue                                # a collider over: the shelter sees it
				flagged[c] = [x, z, f, (dr.position as Vector3).y, _names.get((dr.rid as RID).get_id(), "?")]
	print("ROOF_SCAN cells %d, flagged %d" % [cells, flagged.size()])
	var done := {}
	var n := 0
	for c: Vector2i in flagged:
		if done.has(c):
			continue
		var patch: Array[Vector2i] = []
		var todo: Array[Vector2i] = [c]
		done[c] = true
		while not todo.is_empty():
			var q: Vector2i = todo.pop_back()
			patch.append(q)
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if flagged.has(q + d) and not done.has(q + d):
					done[q + d] = true
					todo.append(q + d)
		if patch.size() < min_cells:
			continue
		n += 1
		var lo := Vector2(INF, INF)
		var hi := -lo
		var hmin := INF
		var nm := {}
		for q in patch:
			var v: Array = flagged[q]
			lo = Vector2(minf(lo.x, v[0]), minf(lo.y, v[1]))
			hi = Vector2(maxf(hi.x, v[0]), maxf(hi.y, v[1]))
			hmin = minf(hmin, float(v[3]) - float(v[2]))
			nm[v[4]] = int(nm.get(v[4], 0)) + 1
		print("ROOF_SCAN gap %d: centre (%.1f, %.1f) x %.1f..%.1f z %.1f..%.1f, %.1f m2, drawn %.2f m over the floor, %s" % [n,
			(lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.x, hi.x, lo.y, hi.y, patch.size() * STEP * STEP, hmin, nm])
	print("ROOF_SCAN done %d" % n)
	PhysicsServer3D.free_rid(_space)


func _skip_mesh(m: Mesh) -> bool:
	var s := m.resource_name.to_lower() + " " + m.resource_path.to_lower()
	for k: String in ["leaf", "grass", "tree", "flora", "fern", "glow", "halo"]:
		if s.contains(k):
			return true
	return false


## The model file a mesh came from (a placed glb's root), else its parent's and its own name (merged meshes).
func _label(gi: Node) -> String:
	var n := gi
	while n != null and n != main:
		if n.scene_file_path.ends_with(".glb"):
			return n.scene_file_path.get_file() + ":" + String(gi.name).get_slice("__", 0)
		n = n.get_parent()
	return String(gi.get_parent().name) + "/" + String(gi.name)
