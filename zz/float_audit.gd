extends Node
## W105 (Luke, 2 Dec: "floating items, audit"): does every placed thing sit on something? Boots the night headless, waits for
## the Realm, then walks every drawn mesh (MeshInstance3D: small props whole, merged batches split into welded islands) and every
## MultiMesh instance (flora included), and rays down from each one's footing against what the wanderer walks on (WORLD | PROPS):
##   FLOAT    its whole footing clear of whatever is under it by more than GAP (and less than HIGH: higher is meant to hang)
##   BURIED   the terrain at its middle over its lowest point by more than BURY of its height
##   ONBUILT  a plant (grass, fern, flower, reed ...) whose root stands on a built thing (a plinth ledge, a wall top, a step), not
##            on the land: the first collider under its root is not the terrain and stands more than LIFT over it
##   INWALL   a prop (at most PROP_MAX across) whose middle has a building's face (a large static shape) closer than half its width:
##            part of it is inside the wall
## Prints FLOAT_AUDIT counts per system (the node path's first segments, numbers stripped) and the worst 50 of each flag with
## positions; every flagged row goes to --out (TSV). Measurement only: changes nothing.
##   HOME=<scratch> godot --headless --render-thread safe --path . res://zz/float_audit.tscn -- --out=<tsv> [--worst=50]
const SeatP := preload("res://core/world/seat_props.gd")
const Footing := preload("res://core/world/footing.gd")
const GAP := 0.05
const HIGH := 2.0
const BURY := 0.3
const LIFT := 0.3
const PROP_MAX := 2.0
const ITEM_MAX := 8.0                  ## a mesh wider than this is a support (a house, a wall), not an item
const MM_CAP := 60000                  ## instances measured per MultiMesh at most (a stride past it; the counts are scaled)
const SKIP_NAMES := ["terrain", "water", "river", "lava", "sky", "mist", "fog", "cloud", "star", "moon", "plume", "beacon", "shaft",
	"decal", "ripple", "foam", "fall", "glimmer", "moth", "wisp", "halo", "flame", "smoke", "ember", "spark", "card_far", "impostor",
	"rain", "snow", "weather", "pool", "far", "rope", "chain", "glint", "glow", "bloom", "mote", "wax", "wick", "banner", "rune",
	"letters", "cloth", "coals", "tail", "_lod"]
const SKIP_UNDER := ["Wildlife", "NightLife", "Wayfarers", "Player", "Weather"]
const PLANT := ["grass", "fern", "flower", "reed", "tuft", "weed", "bloom", "clover", "shroom", "mushroom", "bush", "shrub", "nettle",
	"thistle", "heather", "bracken", "sedge", "rush", "plant", "herb", "flora_", "sprig", "lily", "cattail", "foxglove", "daisy"]
const WALL_PLANT := ["moss", "ivy", "lichen", "vine", "creeper", "root"]     ## grow on walls by design
var main: Node
var t := 0
var out_path := "/tmp/float_audit.tsv"
var worst_n := 50
var space: PhysicsDirectSpaceState3D
var rows: Array = []                   ## [flag, score, sys, kind, pos, detail]
var counts := {}                       ## sys -> {checked, FLOAT, BURIED, ONBUILT, INWALL}
var _big_cache := {}
var _group_low := {}                   ## parent id -> the lowest point of its meshes (a model split into parts: only its foot is judged)
var _t0 := 0
var n_rays := 0
var _re_num: RegEx


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a.begins_with("--worst="):
			worst_n = int(a.trim_prefix("--worst="))
	_re_num = RegEx.new()
	_re_num.compile("(_cell)?[-0-9_@]+$")
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)


func _frame_step(_d: float) -> void:
	t += 1
	if not main.has_meta("realm_done") or t < 240:
		return
	set_process(false)
	run(main, out_path)
	get_tree().quit()


func run(night: Node, path: String) -> void:
	main = night
	out_path = path
	_t0 = Time.get_ticks_msec()
	space = (main as Node3D).get_world_3d().direct_space_state
	_walk()
	_report()
	print("FLOAT_AUDIT done rays %d in %d ms -> %s" % [n_rays, Time.get_ticks_msec() - _t0, out_path])


func _strip(s: String) -> String:
	return _re_num.sub(s, "")


func _sys_of(n: Node) -> String:
	var parts := String(main.get_path_to(n)).split("/")
	var keep: Array = []
	for i in mini(3, parts.size() - 1):
		keep.append(_strip(parts[i]))
	return "/".join(keep)


func _skip(n: Node) -> bool:
	var nm := String(n.name).to_lower()
	if n.has_meta(&"live_pool") and not n.is_in_group(&"final_seat"):      # (a square's crates are written in play too, but stand)
		return true
	for k: String in SKIP_NAMES:
		if nm.contains(k):
			return true
	var top := String(main.get_path_to(n)).get_slice("/", 0)
	if top in SKIP_UNDER:
		return true
	var p := n.get_parent()
	while p != null and p != main:
		if p is CharacterBody3D or p is Player or p.is_in_group(Groups.ENEMY) or p is AnimatableBody3D or p is RigidBody3D or p is Skeleton3D:
			return true
		var pn := String(p.name).to_lower()
		if pn.begins_with("terrain") or pn.contains("weather") or pn.contains("sky"):
			return true
		p = p.get_parent()
	return false


func _kind(n: Node, mesh: Mesh) -> String:
	var k := _strip(String(n.name))
	if mesh != null:
		if mesh.resource_path != "":
			k += "|" + mesh.resource_path.get_file().get_basename()
		elif mesh.resource_name != "":
			k += "|" + mesh.resource_name
	return k


func _plant(kind: String) -> int:     ## 0 not a plant, 1 a ground plant, 2 a wall plant (moss, ivy)
	var k := kind.to_lower()
	for w: String in WALL_PLANT:
		if k.contains(w):
			return 2
	for p: String in PLANT:
		if k.contains(p):
			return 1
	return 0


func _walk() -> void:
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or _skip(n):
				continue
			_mm(mmi)
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.layers == 0 or _skip(n):
				continue
			_mi(mi)


func _mm(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	if mm.transform_format != MultiMesh.TRANSFORM_3D:
		return
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var count := mm.instance_count if mm.visible_instance_count < 0 else mini(mm.visible_instance_count, mm.instance_count)
	var buf: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer
	if count <= 0 or buf.size() < count * stride:
		return
	var bb := mm.mesh.get_aabb()
	var kind := _kind(mmi, mm.mesh)
	var sysn := _sys_of(mmi)
	var plant := _plant(kind)
	var feet := PackedVector3Array()
	if plant == 0:
		feet = Footing.base_points(mm.mesh)
		if feet.size() > 8:
			var thin := PackedVector3Array()
			var stp := ceili(float(feet.size()) / 8.0)
			for k in range(0, feet.size(), stp):
				thin.append(feet[k])
			feet = thin
	var step := maxi(1, ceili(float(count) / float(MM_CAP)))
	var gx := mmi.global_transform
	for i in range(0, count, step):
		var o := i * stride
		var xf := gx * Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
		if xf.basis.determinant() == 0.0:
			continue                                   # a hidden slot (scaled to zero)
		var ext := Vector3(xf.basis.x.length() * bb.size.x, xf.basis.y.length() * bb.size.y, xf.basis.z.length() * bb.size.z)
		if maxf(ext.x, ext.z) > ITEM_MAX:
			continue
		var base := PackedVector3Array()
		if plant > 0:
			base.append(xf.origin)                     # a plant's root is its origin
		elif feet.size() >= 3:
			for f in feet:
				base.append(xf * f)
		else:
			base.append(xf * Vector3(bb.get_center().x, bb.position.y, bb.get_center().z))
		_item(base, xf * bb.get_center(), ext, kind, sysn, plant, step, "%s#%d" % [String(main.get_path_to(mmi)).right(70), i])


func _mi(mi: MeshInstance3D) -> void:
	var bb := mi.get_aabb()
	var xf := mi.global_transform
	var wb := xf * bb
	var kind := _kind(mi, mi.mesh)
	var sysn := _sys_of(mi)
	var plant := _plant(kind)
	if maxf(wb.size.x, wb.size.z) <= ITEM_MAX:
		if wb.position.y > _low_of(mi.get_parent()) + 0.15:
			return                                     # an upper part of a model (a bowl on its plinth, a stone's shoulder)
		var feet := Footing.base_points(mi.mesh) if plant == 0 and not (mi.mesh is PrimitiveMesh) else PackedVector3Array()
		var base := PackedVector3Array()
		var stp := maxi(1, ceili(float(feet.size()) / 8.0))
		for k in range(0, feet.size(), stp):
			base.append(xf * feet[k])
		if base.size() < 3:
			base = PackedVector3Array([xf * Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)])
		var e2 := Vector3(xf.basis.x.length() * bb.size.x, xf.basis.y.length() * bb.size.y, xf.basis.z.length() * bb.size.z)
		_item(base, wb.get_center(), e2, kind, sysn, plant, 1, String(main.get_path_to(mi)).right(90))
		return
	if Time.get_ticks_msec() - _t0 > 240000 or maxf(wb.size.x, wb.size.z) > 220.0:
		return
	# a merged batch: each welded island is an item
	for s in mi.mesh.get_surface_count():
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if vs.size() > 120000 or vs.is_empty():
			continue
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(vs.size())
			for k in vs.size():
				idx[k] = k
		var comp := SeatP.island_of(vs, idx)
		var groups := {}
		for vi in vs.size():
			if comp[vi] >= 0:
				if not groups.has(comp[vi]):
					groups[comp[vi]] = PackedVector3Array()
				(groups[comp[vi]] as PackedVector3Array).append(xf * vs[vi])
		for c: int in groups:
			var pts: PackedVector3Array = groups[c]
			if pts.size() < 8:
				continue
			var lo := pts[0]
			var hi := pts[0]
			for p in pts:
				lo = lo.min(p)
				hi = hi.max(p)
			var sz := hi - lo
			if maxf(sz.x, sz.z) > ITEM_MAX:
				continue
			var cells := {}
			for p in pts:
				if p.y < lo.y + 0.12:
					var key := Vector2i(floori(p.x / 0.5), floori(p.z / 0.5))
					if not cells.has(key):
						cells[key] = p
			var base := PackedVector3Array()
			var ks := cells.keys()
			var stp2 := maxi(1, ceili(float(ks.size()) / 8.0))
			for k in range(0, ks.size(), stp2):
				base.append(cells[ks[k]])
			_item(base, (lo + hi) * 0.5, sz, kind, sysn, plant, 1, "%s#isl%d" % [String(main.get_path_to(mi)).right(80), c])


func _low_of(par: Node) -> float:
	if par == null or not (par is Node3D):
		return -INF
	var id := par.get_instance_id()
	if _group_low.has(id):
		return _group_low[id]
	var low := INF
	for c in par.get_children():
		var m := c as MeshInstance3D
		if m != null and m.mesh != null:
			low = minf(low, (m.global_transform * m.get_aabb()).position.y)
	_group_low[id] = low
	return low


## The first thing under p (from `up` m over it): [y, collider] or [] when nothing within 3 m.
func _down(p: Vector3, up: float) -> Array:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0031, up, 0.0023), p + Vector3(0.0031, -3.0, 0.0023), Layers.WORLD | Layers.PROPS)
	q.hit_back_faces = false
	var h := space.intersect_ray(q)
	n_rays += 1
	if h.is_empty():
		return []
	return [(h.position as Vector3).y, h.collider, h.rid, h.shape]


func _terrain(c: Object) -> bool:
	return c is Node and String((c as Node).name).begins_with("Terrain")


## A building's face: a static shape at least 2.5 m across (a box), or a mesh shape that is not the terrain.
func _big(rid: RID, shape_i: int, col: Object) -> bool:
	if _terrain(col) or not (col is StaticBody3D):
		return false
	var key := "%d:%d" % [rid.get_id(), shape_i]
	if _big_cache.has(key):
		return _big_cache[key]
	var big := false
	if shape_i < PhysicsServer3D.body_get_shape_count(rid):
		var sh := PhysicsServer3D.body_get_shape(rid, shape_i)
		var ty := PhysicsServer3D.shape_get_type(sh)
		var data: Variant = PhysicsServer3D.shape_get_data(sh)
		if ty == PhysicsServer3D.SHAPE_BOX:
			var he: Vector3 = data
			big = maxf(he.x, maxf(he.y, he.z)) * 2.0 >= 2.5 and minf(he.x, he.z) * 2.0 >= 0.4
		elif ty == PhysicsServer3D.SHAPE_CONCAVE_POLYGON:
			big = true
		elif ty == PhysicsServer3D.SHAPE_CONVEX_POLYGON:
			var vs: PackedVector3Array = data
			if not vs.is_empty():
				var lo := vs[0]
				var hi := vs[0]
				for v in vs:
					lo = lo.min(v)
					hi = hi.max(v)
				big = maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z)) >= 2.5
	_big_cache[key] = big
	return big


func _count(sysn: String, flag: String, w: int) -> void:
	if not counts.has(sysn):
		counts[sysn] = {"checked": 0, "FLOAT": 0, "BURIED": 0, "ONBUILT": 0, "INWALL": 0}
	counts[sysn][flag] = int(counts[sysn][flag]) + w


func _item(base: PackedVector3Array, centre: Vector3, ext: Vector3, kind: String, sysn: String, plant: int, w: int, src: String) -> void:
	_count(sysn, "checked", w)
	var low := INF
	for p in base:
		low = minf(low, p.y)
	var h := maxf(ext.y, 0.02)
	var up := clampf(h * 0.5, 0.08, 0.6)
	# what is under the footing
	var gap := INF
	var sup: Object = null
	for p in base:
		var d := _down(p, up)
		if d.is_empty():
			continue
		var g: float = p.y - float(d[0])
		if g < gap:
			gap = g
			sup = d[1]
	var at := Vector3(centre.x, low, centre.z)
	if plant == 2:
		return                                     # moss and ivy grow on walls
	if plant == 1:
		if sup != null and not _terrain(sup):
			var ty := Footing.terrain_y(space, base[0].x, base[0].z, NAN)
			n_rays += 2
			if not is_nan(ty) and base[0].y - ty > LIFT:
				_flag("ONBUILT", base[0].y - ty, sysn, kind, at, "on %s, %.2f m over the land" % [String((sup as Node).name), base[0].y - ty], w, src)
				return
		if gap != INF and gap > GAP and gap < HIGH:
			_flag("FLOAT", gap, sysn, kind, at, "root %.2f m over %s" % [gap, String((sup as Node).name) if sup != null else "?"], w, src)
		return
	if gap != INF and gap > GAP and gap < HIGH:
		_flag("FLOAT", gap, sysn, kind, at, "footing %.2f m over %s" % [gap, String((sup as Node).name) if sup != null else "?"], w, src)
	if h > 0.15:
		var ty2 := Footing.terrain_y(space, centre.x, centre.z, NAN)
		n_rays += 2
		if not is_nan(ty2) and (ty2 - low) / h > BURY and ty2 - low < h * 1.5:
			_flag("BURIED", (ty2 - low) / h, sysn, kind, at, "%.0f%% of %.2f m under the land" % [(ty2 - low) / h * 100.0, h], w, src)
	var r := maxf(ext.x, ext.z) * 0.5
	if r >= 0.1 and r * 2.0 <= PROP_MAX:
		var mid := Vector3(centre.x, low + h * 0.5, centre.z)
		var deep := 0.0
		var wall := ""
		for dv: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var rr := (ext.x if absf(dv.x) > 0.0 else ext.z) * 0.5 * 0.85
			if rr < 0.08:
				continue
			var q := PhysicsRayQueryParameters3D.create(mid, mid + dv * rr, Layers.WORLD | Layers.PROPS)
			var hh := space.intersect_ray(q)
			n_rays += 1
			if hh.is_empty() or not _big(hh.rid, int(hh.shape), hh.collider):
				continue
			var dd := rr / 0.85 - mid.distance_to(hh.position)
			if (hh.normal as Vector3).dot(dv) > 0.2:
				dd = rr / 0.85 + mid.distance_to(hh.position)     # a back face: its middle is inside the wall
			if dd > deep:
				deep = dd
				wall = String((hh.collider as Node).name)
		if deep > 0.05:
			_flag("INWALL", deep, sysn, kind, at, "%.2f m into %s" % [deep, wall], w, src)


func _flag(flag: String, score: float, sysn: String, kind: String, at: Vector3, detail: String, w: int, src: String) -> void:
	_count(sysn, flag, w)
	rows.append([flag, score, sysn, kind, at, detail, src])


func _report() -> void:
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_line("flag\tscore\tsys\tkind\tx\ty\tz\tdetail\tsrc")
		for r: Array in rows:
			var at: Vector3 = r[4]
			f.store_line("%s\t%.3f\t%s\t%s\t%.2f\t%.2f\t%.2f\t%s\t%s" % [r[0], r[1], r[2], r[3], at.x, at.y, at.z, r[5], r[6]])
		f.close()
	var syss := counts.keys()
	syss.sort()
	for s: String in syss:
		var c: Dictionary = counts[s]
		if int(c.FLOAT) + int(c.BURIED) + int(c.ONBUILT) + int(c.INWALL) == 0:
			continue
		print("FLOAT_AUDIT sys %s checked %d FLOAT %d BURIED %d ONBUILT %d INWALL %d" % [s, c.checked, c.FLOAT, c.BURIED, c.ONBUILT, c.INWALL])
	var tot := {"checked": 0, "FLOAT": 0, "BURIED": 0, "ONBUILT": 0, "INWALL": 0}
	for s2: String in syss:
		for k: String in tot:
			tot[k] = int(tot[k]) + int(counts[s2][k])
	print("FLOAT_AUDIT total %s" % [tot])
	for flag: String in ["FLOAT", "ONBUILT", "INWALL", "BURIED"]:
		var lst := rows.filter(func(r: Array) -> bool: return r[0] == flag)
		lst.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
		for i in mini(worst_n, lst.size()):
			var r2: Array = lst[i]
			var at2: Vector3 = r2[4]
			print("FLOAT_AUDIT worst %s %d %.2f (%.1f, %.2f, %.1f) %s %s: %s" % [flag, i, r2[1], at2.x, at2.y, at2.z, r2[2], r2[3], r2[5]])
