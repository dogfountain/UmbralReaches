extends "res://zz/free_shots.gd"
## The Blender rock library in the real night (docs/world_aaa/rocks_blender.md): a border cliff line, the Thorn Henge, the
## rift rim's basalt, open ground with its scatter stones (the moor, the chalk Downs), a close boulder, and the cliff line wet, under snow and under ash.
## Windowed, quits itself: on a realm that never finishes (a time limit) and after the last still. Prints the library's state.
##   godot --path . res://zz/rock_shots.tscn -- --out=<dir> [--tag=a] [--only=cliffs,henge]
## Check it parses first:  godot --headless --path . --check-only --script res://zz/rock_shots.gd
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const LIMIT_S := 420.0

## name, look-at (an xz, or a placed rock found once the night is built: edge_cliff = the border cliff nearest a way, so the
## line of sight is open; edge_boulder = a boulder spilled in front of it; henge_stone = the Thorn Henge's tallest stone;
## basalt_tor = the rift rim's first tor), look-at height over ground, distance back, eye up, bearing (deg: 0 = camera south
## of the point; for a found rock, its front), weather
var plan := [
	["cliffs", "edge_cliff", 4.0, 22.0, 3.0, 0.0, ""],
	["cliffs_close", "edge_cliff", 3.0, 9.0, 0.5, 20.0, ""],
	["boulder_close", "edge_boulder", 0.8, 4.5, 0.8, 30.0, ""],
	["henge", "henge_stone", 2.5, 15.0, 2.0, 0.0, ""],
	["rift_rim", "basalt_tor", 2.5, 15.0, 2.0, 0.0, ""],
	["moor", Vector2(209.0, -30.0), 0.0, 10.0, 1.6, 160.0, ""],
	["downs", Vector2(0.0, 300.0), 0.0, 10.0, 1.6, 160.0, ""],
	["cliffs_wet", "edge_cliff", 3.0, 12.0, 1.0, 10.0, "wet"],
	["cliffs_snow", "edge_cliff", 3.0, 12.0, 1.0, 10.0, "snow"],
	["cliffs_ash", "edge_cliff", 3.0, 12.0, 1.0, 10.0, "ash"],
]
var _found := {}                   ## key -> [xz, front yaw deg]
var wx: Array[String] = []
var _t0 := 0
var _told := false


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	super._ready()
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	if views.is_empty():
		for p: Array in plan:
			if not only.is_empty() and not only.has(String(p[0])):
				continue
			var at: Vector2 = p[1] if p[1] is Vector2 else Vector2.ZERO
			views.append([p[0], Vector3(at.x, float(p[3]), at.y), Vector3(at.x, float(p[2]), at.y), float(p[4]), float(p[5]), p[1]])
			wx.append(String(p[6]))


func _process(delta: float) -> void:
	if float(Time.get_ticks_msec() - _t0) / 1000.0 > LIMIT_S:
		print("ROCKSHOTS FAIL: the night did not finish within %d s" % int(LIMIT_S))
		get_tree().quit(1)
		return
	super._process(delta)
	if not _told and main != null and main.has_meta("realm_done"):
		_told = true
		_report()


func _report() -> void:
	print("ROCKSHOTS families present: ", RockKit.families_present())
	var per := {}
	for k: String in RockKit._meshes:
		var f := k.split("|")[0]
		per[f] = int(per.get(f, 0)) + 1
	print("ROCKSHOTS meshes built per family: ", per, " materials: ", RockKit._mats.size(), " hulls: ", RockKit._hull_of.size())
	_find_rocks()
	for v: Array in views:
		if v.size() > 5 and v[5] is String:
			var f: Array = _found.get(String(v[5]), [])
			if f.is_empty():
				print("ROCKSHOTS no ", v[5], " found")
				continue
			var xz: Vector2 = f[0]
			v[1] = Vector3(xz.x, (v[1] as Vector3).y, xz.y)
			v[2] = Vector3(xz.x, (v[2] as Vector3).y, xz.y)
			v[4] = float(f[1]) + float(v[4])
			print("ROCKSHOTS ", v[0], " at ", xz)
	for wl in get_tree().root.find_children("*", "Node", true, false):
		var sc: Script = wl.get_script()
		if sc != null and sc.resource_path.ends_with("night_life/weather_life.gd"):
			wl.process_mode = Node.PROCESS_MODE_DISABLED       # the stills set the weather themselves


## The placed rocks the views look at (by their meshes' library keys and node names).
func _find_rocks() -> void:
	var edge := get_tree().root.find_child("EdgeRocks", true, false)
	if edge != null:
		var best := INF
		var cliff: MeshInstance3D = null
		for mi: Node in edge.get_children():
			if mi is MeshInstance3D and (mi as MeshInstance3D).mesh != null and String((mi as MeshInstance3D).mesh.resource_name).begins_with("cliffs|"):
				var o := (mi as MeshInstance3D).global_position
				var d := RealmLayout.path_dist(Vector2(o.x, o.z))
				if d < best:
					best = d
					cliff = mi
		if cliff != null:
			var fz := cliff.global_basis.z
			_found["edge_cliff"] = [Vector2(cliff.global_position.x, cliff.global_position.z), rad_to_deg(atan2(fz.x, fz.z))]
			var bb := INF
			for mi: Node in edge.get_children():
				if mi is MeshInstance3D and String((mi as MeshInstance3D).mesh.resource_name).begins_with("boulders|"):
					var d2 := (mi as MeshInstance3D).global_position.distance_to(cliff.global_position)
					if d2 < bb:
						bb = d2
						_found["edge_boulder"] = [Vector2((mi as MeshInstance3D).global_position.x, (mi as MeshInstance3D).global_position.z), rad_to_deg(atan2(fz.x, fz.z))]
	var tall := 0.0
	for mi: Node in get_tree().root.find_children("*Rock*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		var o2 := (mi as MeshInstance3D).global_position
		if m != null and String(m.resource_name).begins_with("slabs|") and Vector2(o2.x, o2.z).distance_to(RealmLayout.HENGE_C) < 40.0:
			var h := m.get_aabb().size.y
			if h > tall:
				tall = h
				var fz2 := (mi as MeshInstance3D).global_basis.z
				_found["henge_stone"] = [Vector2(o2.x, o2.z), rad_to_deg(atan2(fz2.x, fz2.z))]
	var tor := get_tree().root.find_child("BasaltTor0", true, false) as Node3D
	if tor != null:
		_found["basalt_tor"] = [Vector2(tor.global_position.x, tor.global_position.z), 0.0]
	# the henge stone and the tor: the first bearing (from its front, in eighths) with a clear line of sight to the rock
	var space := (main as Node3D).get_world_3d().direct_space_state
	for key: String in ["henge_stone", "basalt_tor"]:
		if not _found.has(key):
			continue
		var xz: Vector2 = _found[key][0]
		var tgt := Vector3(xz.x, _ground(xz.x, xz.y) + 2.5, xz.y)
		for k in 8:
			var yaw := deg_to_rad(float(_found[key][1]) + 45.0 * float(k))
			var eye := tgt + Vector3(sin(yaw) * 15.0, 2.0, cos(yaw) * 15.0)
			var q := PhysicsRayQueryParameters3D.create(eye, tgt)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.position as Vector3).distance_to(tgt) < 3.0:
				_found[key][1] = rad_to_deg(yaw)
				break


func _hold() -> void:
	super._hold()
	if cam != null and cam.attributes == null:
		cam.attributes = CameraAttributesPractical.new()      # no depth of field: the stills judge the stone, not a focus pull
	if cam != null and not cam.current:
		cam.make_current()           # a place's discovery cinematic (Cine, with its own focus pull) takes the view at the henge
	var w := wx[i] if i >= 0 and i < wx.size() else ""
	RenderingServer.global_shader_parameter_set("wetness", 1.0 if w == "wet" else 0.0)
	RenderingServer.global_shader_parameter_set("snow_cover", 0.85 if w == "snow" else 0.0)
	RenderingServer.global_shader_parameter_set("ash_cover", 0.85 if w == "ash" else 0.0)
	RenderingServer.global_shader_parameter_set("frost", 0.0)
