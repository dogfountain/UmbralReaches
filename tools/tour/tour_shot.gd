extends "res://tools/spot_shot.gd"
## Review-only (shots/ is gitignored): every named place, four eye-height views. --from=<i> --to=<j> place range.
## Places dumped to tools/tour/places.json on the first run; later runs read it (same order).

var _made := false
var _from := 0
var _to := 40
const PLACES := "res://tools/tour/places.json"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			_from = int(a.trim_prefix("--from="))
		elif a.begins_with("--to="):
			_to = int(a.trim_prefix("--to="))
	super._ready()


func _process(delta: float) -> void:
	if phase == "load" and not _made:
		if p == null:
			super._process(delta)
		return
	super._process(delta)


func _physics_process(dt: float) -> void:          # (Jolt: the direct space state only inside the physics step)
	if not _made and p != null and phase == "load" and main.has_meta("realm_done"):
		_make()
		_made = true
	super._physics_process(dt)


func _add(out: Array, name: String, c: Vector2, y: float = NAN, kind := "") -> void:
	for o: Dictionary in out:
		if Vector2(o.x, o.z).distance_to(c) < 14.0:
			o.alias = String(o.get("alias", "")) + " | " + name
			return
	out.append({"name": name, "x": c.x, "z": c.y, "y": null if is_nan(y) else y, "kind": kind})


func _collect() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("world_poi"):
		if n.has_meta("centre"):
			var c: Vector3 = n.get_meta("centre")
			_add(out, String(n.get_meta("title", n.name)), Vector2(c.x, c.z), c.y, "poi")
		elif n is Node3D:
			var g := (n as Node3D).global_position
			_add(out, String(n.get_meta("title", n.name)), Vector2(g.x, g.z), g.y, "poi")
	var disc := load("res://core/world/realm/realm_discovery.gd") as GDScript
	var sub: Dictionary = disc.get("SUBZONES")
	for id: String in sub:
		var s: Dictionary = sub[id]
		var c := Vector2.ZERO
		if s.has("rect"):
			c = (s.rect as Rect2).get_center()
		elif s.has("c"):
			c = s.c
		else:
			c = ((s.seg[0] as Vector2) + (s.seg[1] as Vector2)) * 0.5
		_add(out, String(s.name), c, NAN, "sub")
	var extra: Dictionary = (load("res://core/world/realm/realm_pois_doubled_realm.gd") as GDScript).get("EXTRA")
	for id: String in extra:
		_add(out, String(extra[id][1]), extra[id][0], NAN, "extra")
	for b in get_tree().get_nodes_in_group(Groups.BRAZIER):
		var g := (b as Node3D).global_position
		_add(out, "fire " + String(b.name), Vector2(g.x, g.z), NAN, "fire")
	for cr in get_tree().root.find_children("Cresset_*", "", true, false):
		var g := (cr as Node3D).global_position
		_add(out, "Wardens' keep " + String(cr.name), Vector2(g.x, g.z), NAN, "keep")
	for reg: String in RealmLayout.SLOTS:
		for s: Dictionary in RealmLayout.SLOTS[reg]:
			if s.kind != "camp":
				_add(out, reg + ": " + String(s.note), s.at, NAN, "slot")
	for r: Dictionary in RealmLayout.RAIDS:
		_add(out, "raid " + String(r.id), r.c, NAN, "raid")
	for reg: Dictionary in RealmLayout.REGIONS:
		var c: Vector2 = reg.c if reg.has("c") else (reg.rect as Rect2).get_center()
		_add(out, String(reg.name), c, NAN, "region")
	for st: Dictionary in WorldLanes.sites:
		if st.has("rect") and (st.rect as Rect2).get_area() > 120.0:
			_add(out, "site " + String(st.name), (st.rect as Rect2).get_center(), NAN, "site")
	return out


func _gy(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -200.0, z))
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return float((hit.position as Vector3).y) if not hit.is_empty() else 0.0


func _make() -> void:
	var places: Array = []
	if FileAccess.file_exists(PLACES):
		places = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
	else:
		places = _collect()
		var f := FileAccess.open(PLACES, FileAccess.WRITE)
		f.store_string(JSON.stringify(places, "\t"))
		f.close()
	print("TOUR %d places" % places.size())
	specs = PackedStringArray()
	var mp := FileAccess.open("res://shots/tour/map_%s.txt" % tag, FileAccess.WRITE)
	specs.append("eye:0:1.7:40:0:1.5:30")       # throwaway (the first shot can be mis-framed)
	mp.store_line("0\t-1\tthrow\t-")
	var space := p.get_world_3d().direct_space_state
	for i in range(_from, mini(_to, places.size())):
		var pl: Dictionary = places[i]
		var c := Vector2(float(pl.x), float(pl.z))
		var gc := _gy(c.x, c.y)
		var cy = pl.get("y")
		var under := cy != null and typeof(cy) == TYPE_FLOAT and not is_nan(float(cy)) and float(cy) < gc - 4.0
		var base := float(cy) if under else gc
		var tgt := Vector3(c.x, base + 1.6, c.y)
		for k in 4:
			var dir := Vector2.from_angle(PI * 0.5 * k)          # E, S(+z), W, N
			var eye := Vector3.ZERO
			var picked := false
			for d: float in ([6.0, 8.0, 4.5, 10.0] if under else [11.0, 9.0, 13.0, 15.0, 8.0, 6.0]):
				var e2 := c + dir * d
				var ey := base + 1.5 if under else _gy(e2.x, e2.y) + 1.5
				if not under and absf(ey - 1.5 - gc) > 3.5:
					continue
				# (1 Dec, tour part D 266-268: eyes stood inside the Charnel Abbey's foundation, under its floor, where no floor collides)
				if not under and WorldLanes.sites.any(func(st: Dictionary) -> bool: return (st.rect as Rect2).has_point(e2) and float(st.floor_y) > ey - 1.0):
					continue
				var e := Vector3(e2.x, ey, e2.y)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(e, tgt))
				var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(e, e + Vector3.UP * 8.0))
				if not under and not roof.is_empty():
					continue
				if hit.is_empty() or e.distance_to(hit.position) > 0.55 * e.distance_to(tgt):
					eye = e
					picked = true
					break
			if not picked:
				var e2 := c + dir * 11.0
				var gy := base if under else _gy(e2.x, e2.y)
				# (1 Dec, tour part C 219/240: the Ossuary's N eye fell to the quarry's bed under the pool, 42 m below its roof target, and
				# shot the masonry's undersides; nobody stands there) an eye far off the target's ground is set at the target's level
				if absf(gy - base) > 3.5:
					gy = base
				eye = Vector3(e2.x, gy + 1.5, e2.y)
			specs.append("wye:%.2f:%.2f:%.2f:%.2f:%.2f:%.2f" % [eye.x, eye.y, eye.z, tgt.x, tgt.y, tgt.z])
			mp.store_line("%d\t%d\t%s\t%s%s" % [specs.size() - 1, i, "ESWN"[k], pl.name, "" if picked else " (fallback eye)"])
	mp.close()
