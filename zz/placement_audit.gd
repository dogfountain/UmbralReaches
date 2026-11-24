extends Node
## Everything placed in the night, checked against the physics the wanderer walks in (Luke, 24 Nov: "a full audit of the
## zone ... to make sure things are placed correctly. i.e why are there 2 braziers at thornwood boss ... why are only
## half of trees solid, other half I can walk through"). Boots the night headless, waits for the Realm, then reports:
##   TREE_OPEN   a tree (every RealmFlora tree instance, every tree model placed by a kit) with nothing solid at its trunk:
##               the wanderer walks through it. Grouped by species / source with its height, so the rule that left it
##               open shows (FloraEmit's tall-and-over-4-m test, a kit that never gave its model a body ...)
##   GHOST       a flora trunk collider with no tree drawn at it any more (an editor cleared the tree, the body stayed):
##               an invisible wall
##   SOLID_OPEN  a rock, menhir, pillar, statue, wall, tower or house mesh, knee-high or more, with nothing solid in it
##   FIRES       two fires (braziers, camp / outpost / hearth fires) closer than FIRE_NEAR m: a doubled checkpoint
##   DUP         two interactables of one kind (chests, lamps, notes, posts ...) within DUP_R m, and one mesh drawn twice
##               on the same spot (same mesh, same place, same turn)
##   FLOAT       an interactable standing more than FLOAT_UP m over the ground under it
##   SUNK        an interactable whose centre is inside solid world (a chest in a rock, a fire in a wall)
##   QUEST       every quest, chain, daily, hunt, escort and defend (zz/placement_audit_quests.gd): givers and turn-ins exist and
##               stand on ground; every target, trigger, trail and item point is inside BOUNDS, on ground, not in a solid, not
##               under water; escort and defend routes have a nav path end to end. A per-quest AUDIT_QUEST line is printed.
##   MARKER      MARKER_OFF: a map pin, a compass / trail target or a story trigger more than 6 m from the node or place it names
## Run:  godot --headless --path . res://zz/placement_audit.tscn -- [--out=<tsv>] [--verbose]
## Measurement only: changes nothing in the world.

const TREE_SPECIES := ["oak", "birch", "pine", "willow", "snag", "fruit", "cypress", "yew", "windtree", "sapling"]
const TREE_WORDS := ["tree", "oak", "pine", "birch", "willow", "yew", "cypress", "snag", "trunk", "elm", "ash_tree", "beech"]
const SOLID_WORDS := ["rock", "boulder", "stone", "menhir", "monolith", "pillar", "column", "statue", "obelisk", "crag",
	"wall", "tower", "house", "cottage", "keep", "barn", "hall", "chapel", "well", "cairn", "plinth", "altar", "tomb", "cart"]
const NOT_SOLID := ["card", "glow", "flame", "fire", "shadow", "decal", "moss", "ivy", "grass", "leaf", "leaves", "canopy",
	"far", "shell", "impostor", "billboard", "fog", "mist", "water", "glass", "pane", "rune", "light", "halo", "pool",
	"smoke", "ember", "spark", "dust", "rubble", "pebble", "gravel", "scree", "litter", "chip", "trim", "rope", "vine", "web"]
const MASK := 1 | 16                       ## Layers.WORLD | Layers.PROPS: what the player's body collides with
const FIRE_NEAR := 24.0
const DUP_R := 2.0
const FLOAT_UP := 0.45
const PROBE_R := 0.22
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const PlacementQuests := preload("res://zz/placement_audit_quests.gd")
const NAV_WAIT := 60 * 120                ## frames to wait for the nav after the Realm (the QUEST route checks need it)

var main: Node
var t := 0
var _nav_wait := 0
var out_path := "/tmp/placement_audit.tsv"
var verbose := false
var part_check := true
var unread := 0                          ## MultiMeshes whose instances could not be read headless (left unchecked)
var probes: Array[Vector3] = []          ## --probe=x,y,z;x,y,z: list every collider near each point (any layer) and stop                   ## each tree's roots and low limbs probed (--no-parts: trunks only)
var space: PhysicsDirectSpaceState3D
var rows: Array[String] = []
var counts := {}
var _sphere := SphereShape3D.new()
var _q := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a == "--verbose":
			verbose = true
		elif a == "--no-parts":
			part_check = false
		elif a.begins_with("--probe="):
			for t3 in a.trim_prefix("--probe=").split(";"):
				var f := t3.split(",")
				if f.size() == 3:
					probes.append(Vector3(float(f[0]), float(f[1]), float(f[2])))
	_sphere.radius = PROBE_R
	_q.shape = _sphere
	_q.collision_mask = MASK
	_q.collide_with_areas = false
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)


func _frame_step(_d: float) -> void:
	t += 1
	if t > 60 * 400:
		print("AUDIT FAIL the Realm never finished building")
		get_tree().quit(1)
		return
	if not main.has_meta("realm_done") or t < 300:
		return
	if not NavAssist.ready() and _nav_wait < NAV_WAIT:
		_nav_wait += 1
		return
	set_process(false)
	space = (main as Node3D).get_world_3d().direct_space_state
	get_tree().quit(run())


func run() -> int:
	var t0 := Time.get_ticks_msec()
	if not probes.is_empty():
		var big := SphereShape3D.new()
		big.radius = 1.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = big
		q.collision_mask = 0xFFFFFFFF
		for p in probes:
			q.transform = Transform3D(Basis.IDENTITY, p)
			var res := space.intersect_shape(q, 32)
			print("AUDIT_PROBE %s: %d bodies" % [p, res.size()])
			for r: Dictionary in res:
				var c: Variant = r.get("collider")
				var lay := (c as CollisionObject3D).collision_layer if c is CollisionObject3D else -1
				print("AUDIT_PROBE   %s layer %d" % [_cname(c), lay])
			for g in main.find_children("*", "GeometryInstance3D", true, false):
				var gi := g as GeometryInstance3D
				if gi is MeshInstance3D and gi.is_visible_in_tree() and (gi.global_transform * gi.get_aabb()).grow(0.2).has_point(p):
					print("AUDIT_PROBE   mesh %s" % String(main.get_path_to(gi)))
		return 0
	rows.append("check\twhat\tsource\tx\ty\tz\tdetail")
	var flora := main.get_node_or_null("RealmFlora")
	_trees_flora(flora)
	_ghosts(flora)
	_models(flora)
	_fires()
	_interactables()
	_doubled_meshes()
	PlacementQuests.new(self).run()
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f:
		for r in rows:
			f.store_line(r)
	print("AUDIT %d rows in %d ms -> %s (%d MultiMeshes unreadable headless, unchecked)" % [rows.size() - 1, Time.get_ticks_msec() - t0, out_path, unread])
	var keys := counts.keys()
	keys.sort()
	for k: String in keys:
		print("AUDIT %-60s %d" % [k, int(counts[k])])
	return 0


func _row(check: String, what: String, src: String, p: Vector3, detail := "") -> void:
	rows.append("%s\t%s\t%s\t%.1f\t%.1f\t%.1f\t%s" % [check, what, src, p.x, p.y, p.z, detail])
	var k := "%s %s" % [check, what]
	counts[k] = int(counts.get(k, 0)) + 1
	if verbose:
		print("AUDIT_ROW %s %s %s %s %s" % [check, what, src, p, detail])


## Anything solid (player-colliding) within PROBE_R of p?
func _solid_at(p: Vector3, exclude: Array[RID] = []) -> bool:
	_q.transform = Transform3D(Basis.IDENTITY, p)
	_q.exclude = exclude
	return not space.intersect_shape(_q, 1).is_empty()


# --- trees ---------------------------------------------------------------------------------------------------

func _species(id: String) -> String:
	return id.substr(0, id.rfind("_")) if id.rfind("_") > 0 else id


## Every RealmFlora tree instance: its trunk probed 1 m and 2 m up (a leaning trunk: the second).
func _trees_flora(flora: Node) -> void:
	if flora == null:
		print("AUDIT no RealmFlora")
		return
	var total := {}
	for n in flora.find_children("Flora_*_s", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var nm := String(mmi.name)                          # Flora_<species>_<v>_s
		var id := nm.trim_prefix("Flora_").trim_suffix("_s")
		var sp := _species(id)
		if not sp in TREE_SPECIES or mmi.multimesh == null:
			continue
		var kd: Dictionary = TreeGen.kind(id)
		for li: Transform3D in _xforms(mmi.multimesh):
			var xf := mmi.global_transform * li
			var sc := xf.basis.get_scale().y
			var p := xf.origin
			total[sp] = int(total.get(sp, 0)) + 1
			if _solid_at(p + Vector3.UP * 1.0) or _solid_at(p + Vector3.UP * 2.0):
				continue
			var h := float(kd.get("h", 0.0))
			_row("TREE_OPEN", sp, id, p, "kind_h %.1f scale %.2f drawn_h %.1f tall %s r %.2f" % [h, sc, h * sc, str(kd.get("tall", false)), float(kd.get("r", 0.0))])
		if not part_check:
			continue
		# its wood within body height (TreeGen's col pieces: roots, the trunk's flare, low limbs): each piece's middle
		for li: Transform3D in _xforms(mmi.multimesh):
			var xf := mmi.global_transform * li
			var sc := xf.basis.get_scale().y
			var open := 0
			var all := 0
			for c: Array in kd.get("col", []):
				var a: Vector3 = c[0]
				var b: Vector3 = c[1]
				var r := float(c[2]) * sc
				if maxf(a.y, b.y) * sc + r < 0.4 or minf(a.y, b.y) * sc - r > 2.9 or r < 0.08:
					continue
				all += 1
				if not _solid_at(xf * ((a + b) * 0.5)):
					open += 1
			if open > 0:
				_row("TREE_PART_OPEN", sp, id, xf.origin, "%d of %d root / limb / trunk pieces open" % [open, all])
	for sp: String in total:
		print("AUDIT trees %-10s %d instances" % [sp, int(total[sp])])


## Flora trunk colliders with no tree drawn within 0.6 m: what an editor cleared without its body.
func _ghosts(flora: Node) -> void:
	if flora == null:
		return
	var drawn := {}                                       # Vector2i(round(x*2), round(z*2)) -> true
	for n in flora.find_children("Flora_*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if not String(mmi.name).ends_with("_s") or mmi.multimesh == null:
			continue
		for li: Transform3D in _xforms(mmi.multimesh):
			var p := mmi.global_transform * li.origin
			drawn[Vector2i(roundi(p.x * 2.0), roundi(p.z * 2.0))] = true
	for b in flora.find_children("FloraBody", "StaticBody3D", true, false):
		for c in (b as Node).get_children():
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled or cs.shape is CapsuleShape3D:
				continue                                     # (TreeBody's root and limb pieces stand off the trunk by design)
			var p := cs.global_position
			var base := p
			if cs.shape is CylinderShape3D:
				base = p - Vector3(0, (cs.shape as CylinderShape3D).height * 0.5, 0)
			var k := Vector2i(roundi(base.x * 2.0), roundi(base.z * 2.0))
			var found := false
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					if drawn.has(k + Vector2i(dx, dz)):
						found = true
			if not found:
				_row("GHOST", "flora_collider", String(cs.shape.get_class()), base, "no tree drawn within 0.75 m")


## Tree models and solid-looking meshes placed by the kits (not RealmFlora): nothing solid in them.
func _models(flora: Node) -> void:
	for n in main.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if flora != null and flora.is_ancestor_of(g):
			continue
		if not (g is MeshInstance3D or g is MultiMeshInstance3D) or not g.is_visible_in_tree():
			continue
		if g.visibility_range_begin > 0.0:
			continue                                         # a far stand-in: the near model carries the body
		var path := String(main.get_path_to(g)).to_lower()
		var leaf := String(g.name).to_lower()
		var mesh_name := ""
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			mesh_name = (g as MeshInstance3D).mesh.resource_name.to_lower()
		var label := leaf + " " + mesh_name
		if _has_word(label, NOT_SOLID) or path.contains("enemy") or path.contains("player") or path.contains("villager") or path.contains("wildlife"):
			continue
		var is_tree := _has_word(label, TREE_WORDS)
		var is_solid := not is_tree and _has_word(label, SOLID_WORDS)
		if not is_tree and not is_solid:
			continue
		if g is MultiMeshInstance3D:
			_model_instances(g as MultiMeshInstance3D, is_tree, path)
			continue
		var bb := g.global_transform * g.get_aabb()
		if not _big(bb, is_tree):
			continue
		if not _any_solid(bb, is_tree):
			_row("TREE_OPEN" if is_tree else "SOLID_OPEN", _short(leaf), _src(path), bb.get_center(), "size %.1f x %.1f x %.1f" % [bb.size.x, bb.size.y, bb.size.z])


func _model_instances(mmi: MultiMeshInstance3D, is_tree: bool, path: String) -> void:
	var mm := mmi.multimesh
	if mm == null or mm.mesh == null:
		return
	var mb := mm.mesh.get_aabb()
	var list := _xforms(mm)
	for i in mini(list.size(), 4000):
		var bb := (mmi.global_transform * list[i]) * mb
		if not _big(bb, is_tree):
			continue
		if not _any_solid(bb, is_tree):
			_row("TREE_OPEN" if is_tree else "SOLID_OPEN", _short(String(mmi.name).to_lower()), _src(path), bb.get_center(), "size %.1f x %.1f x %.1f (instance %d)" % [bb.size.x, bb.size.y, bb.size.z, i])


## Tall enough to block a walker: a tree over 2.5 m, a solid thing knee-high (0.9 m) and 0.6 m across or more.
func _big(bb: AABB, is_tree: bool) -> bool:
	if is_tree:
		return bb.size.y > 2.5
	return bb.size.y > 0.9 and minf(bb.size.x, bb.size.z) > 0.6


## Anything solid (not the land) overlapping the middle of the box from knee to chest: a box query 60 % of its footprint,
## 0.4 .. 1.6 m over its foot (a hollow house still has walls in that band; a ray test missed concave bodies).
## A tree: its trunk at the box's middle, 1 and 2 m up, or anything in a 1 m column round it.
func _any_solid(bb: AABB, is_tree: bool) -> bool:
	var c := bb.get_center()
	var y0 := bb.position.y
	if is_tree:
		if _solid_at(Vector3(c.x, y0 + 1.0, c.z)) or _solid_at(Vector3(c.x, y0 + 2.0, c.z)):
			return true
	var box := BoxShape3D.new()
	var foot := Vector2(bb.size.x, bb.size.z) * 0.6
	if is_tree:
		foot = Vector2(1.0, 1.0)
	var top := minf(1.6, bb.size.y * 0.85)
	box.size = Vector3(maxf(foot.x, 0.2), maxf(top - 0.4, 0.2), maxf(foot.y, 0.2))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = MASK
	q.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, y0 + 0.4 + box.size.y * 0.5, c.z))
	for r: Dictionary in space.intersect_shape(q, 8):
		var col: Variant = r.get("collider")
		if col is Node and String((col as Node).name).begins_with("Terrain"):
			continue                                 # the land itself is not the thing's body
		return true
	return false


# --- fires, interactables, doubles -----------------------------------------------------------------------------

func _fires() -> void:
	var fires: Array = []                                # [pos, label]
	for n in get_tree().get_nodes_in_group(Groups.BRAZIER):
		var b := n as Node3D
		if b != null and b.is_inside_tree():
			fires.append([b.global_position, "brazier " + String(b.name)])
	for n in main.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l.has_meta(&"fire") and l.is_visible_in_tree():
			var inside := false
			var p := l.get_parent()
			while p != null:
				if p is Brazier:
					inside = true
					break
				p = p.get_parent()
			if not inside:
				fires.append([l.global_position, "fire " + String(main.get_path_to(l))])
	for i in fires.size():
		for j in range(i + 1, fires.size()):
			var a: Vector3 = fires[i][0]
			var b: Vector3 = fires[j][0]
			var d := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
			if d < FIRE_NEAR:
				_row("FIRES", "%.1f m apart" % d, "%s | %s" % [fires[i][1], fires[j][1]], a, "other at (%.1f, %.1f, %.1f)" % [b.x, b.y, b.z])
	print("AUDIT fires %d" % fires.size())


func _kind_of(n: Node) -> String:
	var s := n.get_script() as Script
	if s != null:
		var g := s.get_global_name()
		if g != &"":
			return String(g)
		return s.resource_path.get_file().get_basename()
	return n.get_class()


func _interactables() -> void:
	var by_kind := {}                                     # kind -> [[pos, node]]
	var seen := {}
	var all: Array = []
	for grp: StringName in [Groups.INTERACTABLE, Groups.BRAZIER, &"loot_chest"]:
		for n in get_tree().get_nodes_in_group(grp):
			if seen.has(n) or not (n is Node3D) or not (n as Node3D).is_inside_tree():
				continue
			if n.is_in_group(Groups.ENEMY) or n.is_in_group(Groups.PLAYER):
				continue
			seen[n] = true
			all.append(n)
	for n: Node3D in all:
		var k := _kind_of(n)
		if not by_kind.has(k):
			by_kind[k] = []
		(by_kind[k] as Array).append(n)
		_seat(n, k)
	for k: String in by_kind:
		var list: Array = by_kind[k]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var a := (list[i] as Node3D).global_position
				var b := (list[j] as Node3D).global_position
				if a.distance_to(b) < DUP_R:
					_row("DUP", k, "%s | %s" % [String(main.get_path_to(list[i])), String(main.get_path_to(list[j]))], a, "%.2f m apart" % a.distance_to(b))
	print("AUDIT interactables %d in %d kinds" % [all.size(), by_kind.size()])


## Floating over its ground, or its middle inside solid world (its own bodies left out).
func _seat(n: Node3D, k: String) -> void:
	var own: Array[RID] = []
	for c in n.find_children("*", "CollisionObject3D", true, false):
		own.append((c as CollisionObject3D).get_rid())
	if n is CollisionObject3D:
		own.append((n as CollisionObject3D).get_rid())
	var p := n.global_position
	if n.has_meta(&"wall_mounted") or k.to_lower().contains("sign") or k.to_lower().contains("plaque") or k.to_lower().contains("lantern"):
		return
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 6.0, MASK, own)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		_row("FLOAT", k, String(main.get_path_to(n)), p, "no ground within 6 m under it")
	else:
		var gap := p.y - float((hit.position as Vector3).y)
		if gap > FLOAT_UP:
			_row("FLOAT", k, String(main.get_path_to(n)), p, "%.2f m over %s" % [gap, _cname(hit.get("collider"))])
	_q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.5)
	_q.exclude = own
	var inside := space.intersect_shape(_q, 4)
	if not inside.is_empty():
		var names: Array[String] = []
		for r: Dictionary in inside:
			names.append(_cname(r.get("collider")))
		_row("SUNK", k, String(main.get_path_to(n)), p, "solid at its middle (0.5 m up): " + ", ".join(names))


func _cname(c: Variant) -> String:
	if c is Node and is_instance_valid(c):
		return _src(String(main.get_path_to(c as Node))) + "/" + String((c as Node).name)
	return "?"


## The same mesh drawn twice on one spot (same mesh, origin within 2 cm, same turn): a prop placed twice.
func _doubled_meshes() -> void:
	var seen := {}
	for n in main.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var x := mi.global_transform
		var key := "%d|%d|%d|%d|%d" % [mi.mesh.get_instance_id(), roundi(x.origin.x * 50.0), roundi(x.origin.y * 50.0), roundi(x.origin.z * 50.0), roundi(x.basis.get_euler().y * 20.0)]
		if seen.has(key):
			_row("DUP", "mesh_twice", "%s | %s" % [_src(String(main.get_path_to(seen[key]))), _src(String(main.get_path_to(mi)))], x.origin, mi.mesh.resource_name)
		else:
			seen[key] = mi


## A MultiMesh's instance transforms: the builder's CPU copy (meta cpu_buffer) when it kept one (a headless renderer keeps
## no instance data), else the renderer's buffer. Collapsed instances (an editor cleared them: scale 0) are left out.
func _xforms(mm: MultiMesh) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if mm == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
		return out
	var buf: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	if buf.size() < cnt * stride:
		unread += 1                                     # a batch with no CPU copy: a headless renderer keeps none to read
		return out
	for i in cnt:
		var o := i * stride
		var b := Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))
		if b.get_scale().length() < 0.05:
			continue
		out.append(Transform3D(b, Vector3(buf[o + 3], buf[o + 7], buf[o + 11])))
	return out


func _has_word(s: String, words: Array) -> bool:
	for w: String in words:
		if s.contains(w):
			return true
	return false


func _short(s: String) -> String:
	var r := ""
	for ch in s:
		if not ch.is_valid_int() and ch != "@":
			r += ch
	return r.strip_edges().trim_suffix("_")


func _src(path: String) -> String:
	var parts := path.split("/")
	return "/".join(parts.slice(0, mini(parts.size(), 3)))
