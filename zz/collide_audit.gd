extends Node
## COLLIDE AUDIT (Luke, 1 Dec: "far too many models I'm just able to walk through. Please actually do an audit of the models").
## Boots the real night (world/main.tscn, no merge, no static draws: every mesh keeps its node, name and file), builds what the
## stream still holds, then measures every drawn solid thing against the colliders the wanderer meets (Layers.WORLD | PROPS):
##   - every visible MeshInstance3D and every MultiMesh instance whose kept surfaces (not grass, leaves, reeds, water, fire, glow,
##     cards: SOFT) stand MIN_H or more, on or near a floor (a thing hanging 1.5 m over everything is out of reach), gets a trimesh
##     PROXY of its own drawn triangles in a private physics space;
##   - horizontal rays at the wanderer's knee, waist and chest cross it from four sides (three lanes each). A ray whose first proxy
##     hit is this thing is a sample; it is COVERED when the real space stops it no more than TOL past the drawn surface. Where
##     it is not, the wanderer's capsule (his own, read off the Player) is stood just inside the surface: free, a walk-in point;
##   - class by covered share: SOLID >= 0.7, PARTIAL, NONE < 0.15;
##   - then every static collider on WORLD|PROPS (not the ground, not the Realm's bounds) is crossed the same way from the other
##     side: a ray it stops first with no drawn proxy within TOL is a thin-air sample; mostly thin air is INVISIBLE.
## Groups by source (the mesh's file or the batch's name, plus the nearest script up the tree that placed it), counts and three
## example spots each. Output: shots/collide_audit/<tag>/groups.jsonl + summary.txt, COLLIDE lines on stdout.
##   tools/run_capture.sh godot --path . res://zz/collide_audit.tscn -- --no-merge --no-static-draws --no-loading [--tag=a]
##   ... -- --probe=x:z[:feet][,..] stands the wanderer's capsule at each (feet 0.12 m over the ground there, or `feet`), prints
##   what it meets (blocked by / free) and saves a still of the spot (probe_<n>.png).
## Not a test (no _test suffix): a scan run on demand.

const RealmLand := preload("res://core/world/realm/realm_land.gd")
const SKIP_ROOTS := ["Player", "Wildlife", "NightLife", "Wayfarers", "Progression", "Folk", "Encounters", "Rares", "EnemySpawner", "BoltPool", "Village"]
const SOFT := ["grass", "flower", "petal", "leaf", "leaves", "canopy", "frond", "fern", "reed", "rush", "cattail", "moss", "ivy", "vine",
	"cobweb", "web", "banner", "cloth", "flag", "curtain", "rug", "carpet", "water", "river", "pool", "brine", "lava", "vfx", "particle",
	"flame", "fire", "smoke", "mist", "fog", "glow", "halo", "godray", "shaft", "decal", "card", "sky", "cloud", "glint", "spark", "puddle",
	"foam", "ripple", "blob", "litter", "terrain", "rain", "snow", "wisp", "aura", "rope", "chain", "cable", "wire", "hair", "shadow",
	"foliage", "bramble", "shrub", "gorse", "deadbush", "stem", "bloom", "candle", "heather", "weed", "clover", "straw", "hay", "drift", "ash", "dust", "beam", "lightcard", "light_card", "pane"]
const MIN_H := 0.35
const TOL := 0.4
const BAND := [0.3, 0.9, 1.5]
const MASK := Layers.WORLD | Layers.PROPS
const PER_TICK := 160

var main: Node
var p: Player
var tag := "a"
var probes := PackedStringArray()
var phase := "load"
var wait := 0
var out_dir := ""
var space := RID()
var gspace := RID()                ## the ground's own triangles alone (the land under a thing, whatever stands on it)
var near: Array = []               ## --near=x:z:r;..: debug lines for what is measured round these points
var cap := CapsuleShape3D.new()
var excl: Array[RID] = []
var recs: Array = []               ## [key, AABB world, body RID, node path]
var by_body := {}                  ## proxy key (body id * 4096 + shape) -> rec index
var _pb := RID()                   ## the proxy body being filled: Jolt holds 10240 bodies a space, so the proxies share bodies (48 a body: a compound's sub-shape id bits run out past that with big meshes)
var _pn := 0
var _pbs: Array[RID] = []
var cols: Array = []               ## [key, AABB world, body RID, node path]
var shapes := {}                   ## Mesh -> [ConcavePolygonShape3D or null, AABB of the kept faces]
var groups := {}                   ## key -> {n, SOLID, PARTIAL, NONE, SKIP, ex_NONE[], ex_PARTIAL[], path, h, INVISIBLE}
var cur := 0
var _re := RegEx.create_from_string("[_\\- .]*\\d+$")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--near="):
			for t in a.trim_prefix("--near=").split(";"):
				var b := t.split(":")
				near.append(Vector3(float(b[0]), float(b[1]), float(b[2])))
		elif a.begins_with("--probe="):
			probes = a.trim_prefix("--probe=").split(",")
	out_dir = "res://shots/collide_audit/%s" % tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _physics_process(_d: float) -> void:
	match phase:
		"load":
			if p == null:
				p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
			if p == null or not main.has_meta("realm_done"):
				return
			var rs := RealmStream.of(main)
			if rs != null:
				rs.drain()                       # (in the physics step: the stream's jobs need the space)
			phase = "settle"
		"settle":
			wait += 1
			if wait < 600 and not main.has_meta("post_done"):
				return
			p.process_mode = Node.PROCESS_MODE_DISABLED
			p.global_position = Vector3(0, -900, 0)
			var pc := p.get("_col") as CollisionShape3D
			cap.radius = (pc.shape as CapsuleShape3D).radius if pc != null and pc.shape is CapsuleShape3D else 0.3
			cap.height = (pc.shape as CapsuleShape3D).height if pc != null and pc.shape is CapsuleShape3D else 1.65
			excl = [p.get_rid()]
			for n in main.find_children("Terrain*", "StaticBody3D", true, false):
				excl.append((n as StaticBody3D).get_rid())
			if not probes.is_empty():
				_ground_space()
				phase = "probe"
				wait = 0
				return
			_collect()
			phase = "step"
			wait = 0
		"probe":
			wait += 1                            # (the ground's space takes its bodies on its next steps)
			if wait >= 3:
				_probe_points()
				phase = "shots"
		"step":
			wait += 1                            # the private space takes its bodies on its next steps
			if wait >= 3:
				phase = "measure"
		"measure":
			var ps := PhysicsServer3D.space_get_direct_state(space)
			var ws := p.get_world_3d().direct_space_state
			for i in PER_TICK:
				if cur >= recs.size():
					print("COLLIDE measured %d placements" % recs.size())
					phase = "cols"
					cur = 0
					return
				_measure(cur, ps, ws)
				cur += 1
			if cur % 8000 < PER_TICK:
				print("COLLIDE %d / %d" % [cur, recs.size()])
		"cols":
			var ps2 := PhysicsServer3D.space_get_direct_state(space)
			var ws2 := p.get_world_3d().direct_space_state
			for i in PER_TICK:
				if cur >= cols.size():
					_report()
					get_tree().quit()
					phase = "done"
					return
				_measure_col(cur, ps2, ws2)
				cur += 1


func _norm(s: String) -> String:
	var t := s.replace("@", "")
	for i in 4:
		t = _re.sub(t, "")
	return t


func _soft_name(s: String) -> bool:
	var l := s.to_lower()
	for w: String in SOFT:
		if l.contains(w):
			return true
	return false


func _soft_mat(m: Material) -> bool:
	if m == null:
		return false
	if _soft_name(m.resource_name) or _soft_name(m.resource_path.get_file()):
		return true
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		return _soft_name((m as ShaderMaterial).shader.resource_path.get_file())
	return false


## The thing's drawn solid triangles as a trimesh (surfaces whose material is soft left out), and their box; null when none.
func _shape_of(mesh: Mesh, mat_of: Callable) -> Array:
	var faces := PackedVector3Array()
	for s in mesh.get_surface_count():
		if _soft_mat(mat_of.call(s)):
			continue
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mesh.surface_get_arrays(s)
		if arr.size() <= Mesh.ARRAY_INDEX or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ix.is_empty():
			faces.append_array(v)
		else:
			for k in ix:
				faces.append(v[k])
	if faces.size() < 3:
		return [null, AABB()]
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var box := AABB(faces[0], Vector3.ZERO)
	for f in faces:
		box = box.expand(f)
	return [sh, box]


func _owner_script(n: Node) -> String:
	var q := n
	while q != null and q != main:
		var sc: Variant = q.get_script()
		if sc is Script and (sc as Script).resource_path != "":
			return (sc as Script).resource_path.get_file()
		q = q.get_parent()
	return "-"


func _collect() -> void:
	space = PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(space, true)
	_ground_space()
	var stack: Array[Node] = [main]
	var t0 := Time.get_ticks_msec()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n != main and String(main.get_path_to(n)).get_slice("/", 0) in SKIP_ROOTS:
			continue
		if n is CharacterBody3D or n is RigidBody3D:
			continue                             # a walker (a foe, a horse, a villager): its own capsule, not scenery
		for c in n.get_children():
			stack.append(c)
		if n is CollisionObject3D and (n is StaticBody3D or n is AnimatableBody3D) and ((n as CollisionObject3D).collision_layer & MASK) != 0:
			_add_col(n as CollisionObject3D)
			continue
		if not (n is GeometryInstance3D) or not (n as Node3D).is_visible_in_tree():
			continue
		var gi := n as GeometryInstance3D
		if gi.visibility_range_begin > 0.0 or _soft_name(String(n.name)):
			continue                             # a far LOD (the near one stands in it), or soft by name
		var mesh: Mesh = null
		var xfs: Array = []
		var mat_of: Callable
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mesh = mi.mesh
			xfs = [mi.global_transform]
			mat_of = func(s: int) -> Material: return mi.get_active_material(s)
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			var mmi := n as MultiMeshInstance3D
			var mm := mmi.multimesh
			mesh = mm.mesh
			if mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
				continue
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			var buf: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer
			var st := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
			var g := mmi.global_transform
			for i in mini(cnt, buf.size() / st):
				var o := i * st
				xfs.append(g * Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
					Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11])))
			mat_of = func(s: int) -> Material: return mmi.material_override if mmi.material_override else mm.mesh.surface_get_material(s)
		if mesh == null:
			continue
		if not shapes.has(mesh):
			shapes[mesh] = _shape_of(mesh, mat_of)
		var sh: Variant = shapes[mesh][0]
		if sh == null:
			continue
		var lbox: AABB = shapes[mesh][1]
		var src := mesh.resource_path.get_slice("::", 0)
		src = (src.trim_prefix("res://") + ":" + mesh.resource_name) if src != "" else (_norm(String(n.name)) + ":" + _norm(mesh.resource_name))
		var key := src + " <- " + _owner_script(n)
		var path := _norm_path(n)
		for xf: Transform3D in xfs:
			var box := xf * lbox
			if box.size.y < 0.15 or box.get_longest_axis_size() > 200.0:
				continue
			if not _pb.is_valid() or _pn >= 48:
				_pb = PhysicsServer3D.body_create()
				PhysicsServer3D.body_set_mode(_pb, PhysicsServer3D.BODY_MODE_STATIC)
				_pbs.append(_pb)                 # (put in the space once filled: a compound rebuilt at each add is slow)
				_pn = 0
			PhysicsServer3D.body_add_shape(_pb, (sh as Shape3D).get_rid(), xf)
			var b := _pb.get_id() * 4096 + _pn
			_pn += 1
			by_body[b] = recs.size()
			var audited := box.size.y >= MIN_H and minf(box.size.x, box.size.z) >= 0.06
			recs.append([key, box, b, path, audited, _is_near(box)])
	for pb in _pbs:
		PhysicsServer3D.body_set_space(pb, space)
	print("COLLIDE collected %d drawn placements (%d meshes), %d colliders in %d ms" % [recs.size(), shapes.size(), cols.size(), Time.get_ticks_msec() - t0])


func _is_near(box: AABB) -> bool:
	for v: Vector3 in near:
		if Vector2(box.get_center().x - v.x, box.get_center().z - v.y).length() < v.z:
			return true
	return false


func _norm_path(n: Node) -> String:
	var parts := String(main.get_path_to(n)).split("/")
	var out := PackedStringArray()
	for i in mini(parts.size(), 4):
		out.append(_norm(parts[i]))
	return "/".join(out)


func _add_col(body: CollisionObject3D) -> void:
	if String(body.name).begins_with("Terrain") or String(body.name) == "RealmBounds":
		return
	for c in body.get_children():
		if not (c is CollisionShape3D) or (c as CollisionShape3D).disabled or (c as CollisionShape3D).shape == null:
			continue
		var cs := c as CollisionShape3D
		var lb := _shape_box(cs.shape)
		if not lb.has_volume():
			continue
		var box := cs.global_transform * lb
		if box.get_longest_axis_size() > 200.0 or box.size.y < MIN_H:
			continue
		var key := "%s/%s [%s] <- %s" % [_norm(String(body.name)), _norm(String(cs.name)), cs.shape.get_class().trim_suffix("Shape3D"), _owner_script(body)]
		cols.append([key, box, body.get_rid(), _norm_path(body), _is_near(box)])


func _shape_box(s: Shape3D) -> AABB:
	if s is BoxShape3D:
		var e := (s as BoxShape3D).size
		return AABB(-e * 0.5, e)
	if s is CylinderShape3D:
		var c := s as CylinderShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if s is CapsuleShape3D:
		var k := s as CapsuleShape3D
		return AABB(Vector3(-k.radius, -k.height * 0.5, -k.radius), Vector3(k.radius * 2.0, k.height, k.radius * 2.0))
	if s is SphereShape3D:
		var r := (s as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	var pts := PackedVector3Array()
	if s is ConvexPolygonShape3D:
		pts = (s as ConvexPolygonShape3D).points
	elif s is ConcavePolygonShape3D:
		pts = (s as ConcavePolygonShape3D).get_faces()
	if pts.is_empty():
		return AABB()
	var b := AABB(pts[0], Vector3.ZERO)
	for v in pts:
		b = b.expand(v)
	return b


func _g(key: String, path: String) -> Dictionary:
	if not groups.has(key):
		groups[key] = {"n": 0, "SOLID": 0, "PARTIAL": 0, "NONE": 0, "SKIP": 0, "INVISIBLE": 0, "VISIBLE": 0, "ex": [], "path": path, "h": 0.0}
	return groups[key]


func _ray(st: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, ex: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, MASK if ex.size() > 0 else 0xFFFFFFFF, ex)
	q.hit_back_faces = true
	return st.intersect_ray(q)


## The ray heights over the floor the thing stands on, inside its box; [] when it hangs out of reach.
func _heights(box: AABB, ws: PhysicsDirectSpaceState3D) -> Array:
	var c := box.get_center()
	var gh := _ray(PhysicsServer3D.space_get_direct_state(gspace), Vector3(c.x, 900.0, c.z), Vector3(c.x, -400.0, c.z), [])
	var land := (gh.position as Vector3).y if not gh.is_empty() else RealmLand.height_at(c.x, c.z)
	var bot := box.position.y
	var down := _ray(ws, Vector3(c.x, bot + 0.05, c.z), Vector3(c.x, bot - 1.5, c.z), [p.get_rid()])
	var floor_y := bot
	if not down.is_empty():
		floor_y = maxf(bot, (down.position as Vector3).y)
	elif bot <= land + 0.2 and box.end.y >= land - 0.1:
		floor_y = maxf(bot, land)               # sunk in the ground: its floor is the land
	else:
		return []                               # hangs 1.5 m over everything (a lamp, a sign, a roof)
	if box.end.y - floor_y < MIN_H:
		return [floor_y, []]                    # under knee height over its floor: stepped over
	var ys: Array = []
	for h: float in BAND:
		var y := floor_y + h
		if y > box.end.y - 0.04:
			y = snappedf(floor_y + (box.end.y - floor_y) * 0.6, 0.05)     # a low thing: once, at 0.6 of its height
		if y > box.position.y + 0.04 and y < box.end.y - 0.04 and not ys.has(y):
			ys.append(y)
	return [floor_y, ys]


func _rays_of(box: AABB, y: float, lanes: Array) -> Array:
	var c := box.get_center()
	var out: Array = []
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var perp := Vector3(d.z, 0.0, -d.x)
		var half_a := absf(d.dot(box.size)) * 0.5
		var half_p := absf(perp.dot(box.size)) * 0.5
		var offs: Array = lanes
		if lanes.size() > 1 and half_p > 1.5:      # a wide thing (a merged run of props, a wall): a lane every 0.6 m, 31 at most
			offs = []
			var nl := mini(int(half_p / 0.3), 31)
			for k in nl:
				offs.append(-0.95 + 1.9 * (float(k) + 0.5) / float(nl))
		for lf: float in offs:
			var o := Vector3(c.x, y, c.z) + perp * half_p * lf - d * (half_a + 0.8)
			out.append([o, o + d * (2.0 * half_a + 1.6), d])
	return out


func _measure(i: int, ps: PhysicsDirectSpaceState3D, ws: PhysicsDirectSpaceState3D) -> void:
	var r: Array = recs[i]
	var g := _g(r[0], r[3])
	if not bool(r[4]):
		return
	var box: AABB = r[1]
	var hy := _heights(box, ws)
	if hy.is_empty() or (hy[1] as Array).is_empty():
		if bool(r[5]):
			print("COLLIDE_NEAR vis %s box %s hangs or no heights %s" % [r[0], box, hy])
		g.SKIP = int(g.SKIP) + 1
		return
	var body: int = r[2]
	var samples := 0
	var covered := 0
	var walk_in: Array = []
	for y: float in hy[1]:
		for ray: Array in _rays_of(box, y, [-0.35, 0.0, 0.35]):
			var vh := _ray(ps, ray[0], ray[1], [])
			if vh.is_empty() or _pkey(vh) != body:
				continue
			samples += 1
			var dv := ((vh.position as Vector3) - (ray[0] as Vector3)).length()
			var rh := _ray(ws, ray[0], ray[1], excl)
			if not rh.is_empty() and ((rh.position as Vector3) - (ray[0] as Vector3)).length() <= dv + TOL:
				covered += 1
			elif walk_in.size() < 2:
				var at: Vector3 = (vh.position as Vector3) + (ray[2] as Vector3) * 0.12
				at.y = float(hy[0]) + cap.height * 0.5 + 0.15
				if _capsule_free(ws, at):
					walk_in.append(at)
	if bool(r[5]):
		print("COLLIDE_NEAR vis %s box %s floor %s ys %s samples %d covered %d walk-in %s" % [r[0], box, hy[0], hy[1], samples, covered, walk_in])
	if samples == 0:
		g.SKIP = int(g.SKIP) + 1
		return
	var share := float(covered) / float(samples)
	var cls := "SOLID" if share >= 0.7 else ("NONE" if share < 0.15 else "PARTIAL")
	g.n = int(g.n) + 1
	g[cls] = int(g[cls]) + 1
	g.h = maxf(float(g.h), box.size.y)
	if cls != "SOLID" and (g.ex as Array).size() < 3:
		var at: Vector3 = walk_in[0] if not walk_in.is_empty() else box.get_center()
		(g.ex as Array).append("%s (%.1f, %.1f, %.1f) %d/%d%s" % [cls, at.x, at.y, at.z, covered, samples, " walk-in" if not walk_in.is_empty() else ""])


func _pkey(h: Dictionary) -> int:
	return (h.rid as RID).get_id() * 4096 + int(h.shape)


func _capsule_free(ws: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = MASK
	q.exclude = excl
	q.transform = Transform3D(Basis.IDENTITY, at)
	return ws.intersect_shape(q, 1).is_empty()


func _measure_col(i: int, ps: PhysicsDirectSpaceState3D, ws: PhysicsDirectSpaceState3D) -> void:
	var r: Array = cols[i]
	var box: AABB = r[1]
	var body: RID = r[2]
	var samples := 0
	var air := 0
	var c := box.get_center()
	var gh := _ray(PhysicsServer3D.space_get_direct_state(gspace), Vector3(c.x, box.end.y + 0.5, c.z), Vector3(c.x, box.position.y - 0.5, c.z), [])
	var y0 := maxf(box.position.y, (gh.position as Vector3).y) if not gh.is_empty() else box.position.y   # (not under the ground)
	for h: float in BAND:
		var y := y0 + h
		if y > box.end.y - 0.04:
			break
		for ray: Array in _rays_of(box, y, [0.0]):
			var rh := _ray(ws, ray[0], ray[1], excl)
			if rh.is_empty() or (rh.rid as RID) != body:
				continue
			samples += 1
			var dr := ((rh.position as Vector3) - (ray[0] as Vector3)).length()
			var vh := _ray(ps, ray[0], ray[1], [])
			if vh.is_empty() or ((vh.position as Vector3) - (ray[0] as Vector3)).length() > dr + TOL:
				air += 1
			if bool(r[4]) and samples <= 2:
				print("COLLIDE_NEAR   ray %s hit %s; proxy %s" % [ray[0], rh.position, "none" if vh.is_empty() else "%s %s" % [vh.position, recs[by_body.get(_pkey(vh), 0)][0]]])
	if bool(r[4]):
		print("COLLIDE_NEAR col %s box %s samples %d air %d" % [r[0], box, samples, air])
	if samples == 0:
		return
	var g := _g("COLLIDER " + String(r[0]), r[3])
	g.n = int(g.n) + 1
	if float(air) / float(samples) >= 0.7:
		g.INVISIBLE = int(g.INVISIBLE) + 1
		if (g.ex as Array).size() < 3:
			(g.ex as Array).append("INVISIBLE (%.1f, %.1f, %.1f) %.1fx%.1fx%.1f %d/%d" % [c.x, c.y, c.z, box.size.x, box.size.y, box.size.z, air, samples])
	else:
		g.VISIBLE = int(g.VISIBLE) + 1


func _report() -> void:
	var keys := groups.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var ga: Dictionary = groups[a]
		var gb: Dictionary = groups[b]
		return int(ga.NONE) + int(ga.PARTIAL) + int(ga.INVISIBLE) > int(gb.NONE) + int(gb.PARTIAL) + int(gb.INVISIBLE))
	var f := FileAccess.open(out_dir + "/groups.jsonl", FileAccess.WRITE)
	var sm := FileAccess.open(out_dir + "/summary.txt", FileAccess.WRITE)
	var tot := {"SOLID": 0, "PARTIAL": 0, "NONE": 0, "INVISIBLE": 0, "SKIP": 0}
	for k: String in keys:
		var g: Dictionary = groups[k]
		for c: String in tot:
			tot[c] = int(tot[c]) + int(g[c])
		var row := g.duplicate()
		row["key"] = k
		f.store_line(JSON.stringify(row))
		if int(g.NONE) + int(g.PARTIAL) + int(g.INVISIBLE) > 0:
			var line := "%5d none %5d partial %5d invisible %5d solid %5d skip  h%.1f  %s  @ %s  %s" % [g.NONE, g.PARTIAL, g.INVISIBLE, g.SOLID, g.SKIP,
				g.h, k, g.path, " | ".join(PackedStringArray(g.ex))]
			sm.store_line(line)
	var head := "COLLIDE totals: SOLID %d  PARTIAL %d  NONE %d  INVISIBLE %d  (skipped: hanging or unmeasured %d)" % [tot.SOLID, tot.PARTIAL, tot.NONE, tot.INVISIBLE, tot.SKIP]
	sm.store_line(head)
	print(head)
	print("COLLIDE wrote ", ProjectSettings.globalize_path(out_dir))


## --probe: the wanderer's capsule at each x:y:z (y over the ground there), and what it meets.
func _ground_space() -> void:
	gspace = PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(gspace, true)
	for tb in main.find_children("Terrain*", "StaticBody3D", true, false):
		for cs in tb.get_children():
			if cs is CollisionShape3D and (cs as CollisionShape3D).shape != null:
				var gb := PhysicsServer3D.body_create()
				PhysicsServer3D.body_set_mode(gb, PhysicsServer3D.BODY_MODE_STATIC)
				PhysicsServer3D.body_add_shape(gb, (cs as CollisionShape3D).shape.get_rid())
				PhysicsServer3D.body_set_state(gb, PhysicsServer3D.BODY_STATE_TRANSFORM, (cs as CollisionShape3D).global_transform)
				PhysicsServer3D.body_set_space(gb, gspace)


func _probe_points() -> void:
	var ws := p.get_world_3d().direct_space_state
	var gs := PhysicsServer3D.space_get_direct_state(gspace)
	for s in probes:
		var b := s.split(":")
		var x := float(b[0])
		var z := float(b[1])
		var gh := _ray(gs, Vector3(x, 900.0, z), Vector3(x, -400.0, z), [])
		var gy := (gh.position as Vector3).y if not gh.is_empty() else RealmLand.height_at(x, z)
		var at := Vector3(x, gy + (float(b[2]) if b.size() > 2 else 0.12) + cap.height * 0.5, z)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.collision_mask = MASK
		q.exclude = excl
		q.transform = Transform3D(Basis.IDENTITY, at)
		var hits := ws.intersect_shape(q, 6)
		print("COLLIDE_PROBE %s at %s: %s" % [s, at, "free (walk-through)" if hits.is_empty() else "blocked by " + str(hits.map(func(h: Dictionary) -> String: return str(main.get_path_to(h.collider as Node))))])
		_shots.append(at - Vector3.UP * cap.height * 0.5)


var _shots: Array = []
var _cam: Camera3D
var _t := 0


## --probe's stills: a camera 3.4 m off each probe point, 1.7 m up, a lamp on it, 90 frames to stream and fade in.
func _process(_d: float) -> void:
	if phase != "shots":
		return
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		get_tree().root.add_child(_cam)
		var lamp := OmniLight3D.new()
		lamp.light_energy = 1.8
		lamp.omni_range = 12.0
		_cam.add_child(lamp)
		for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(cl as CanvasLayer).visible = false
	if _shots.is_empty():
		get_tree().quit()
		return
	var at: Vector3 = _shots[0]
	if _t == 0:
		_cam.global_position = at + Vector3(2.4, 1.7, 2.4)
		_cam.look_at(at + Vector3.UP * 0.6, Vector3.UP)
		_cam.make_current()
	_t += 1
	if _t > 90:
		var path := "%s/probe_%d.png" % [out_dir, probes.size() - _shots.size()]
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		print("COLLIDE_PROBE still ", ProjectSettings.globalize_path(path))
		_shots.pop_front()
		_t = 0
