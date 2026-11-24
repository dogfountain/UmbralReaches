extends "res://zz/free_shots.gd"
## The Blender rock library in the real night (docs/world_aaa/rocks_blender.md): a border cliff line, the Thorn Henge, the
## rift rim's basalt, open ground with its scatter stones (the moor, the chalk Downs), a close boulder, and the cliff line wet, under snow and under ash.
## Windowed, quits itself: on a realm that never finishes (a time limit) and after the last still. Prints the library's state.
##   godot --path . res://zz/rock_shots.tscn -- --out=<dir> [--tag=a] [--only=cliffs,henge]
## Check it parses first:  godot --headless --path . --check-only --script res://zz/rock_shots.gd
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const LIMIT_S := 420.0

## name, look-at xz, look-at height over ground, distance back, eye up, bearing (deg: 0 = camera south of the point), weather
var plan := [
	["cliffs", Vector2(200.0, 571.0), 4.0, 26.0, 2.0, 180.0, ""],
	["cliffs_close", Vector2(200.0, 571.0), 2.5, 9.0, 0.6, 195.0, ""],
	["henge", RealmLayout.HENGE_C, 3.0, 24.0, 3.0, 35.0, ""],
	["rift_rim", Vector2(-41.0, -100.0) + Endgame.O2, 2.5, 15.0, 2.5, 200.0, ""],
	["moor", Vector2(209.0, -30.0), 0.0, 10.0, 1.6, 160.0, ""],
	["downs", Vector2(0.0, 300.0), 0.0, 10.0, 1.6, 160.0, ""],
	["cliffs_wet", Vector2(200.0, 571.0), 3.0, 14.0, 1.0, 185.0, "wet"],
	["cliffs_snow", Vector2(200.0, 571.0), 3.0, 14.0, 1.0, 185.0, "snow"],
	["cliffs_ash", Vector2(200.0, 571.0), 3.0, 14.0, 1.0, 185.0, "ash"],
]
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
			var at: Vector2 = p[1]
			views.append([p[0], Vector3(at.x, float(p[3]), at.y), Vector3(at.x, float(p[2]), at.y), float(p[4]), float(p[5])])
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
	for wl in get_tree().root.find_children("*", "Node", true, false):
		var sc: Script = wl.get_script()
		if sc != null and sc.resource_path.ends_with("night_life/weather_life.gd"):
			wl.process_mode = Node.PROCESS_MODE_DISABLED       # the stills set the weather themselves


func _hold() -> void:
	super._hold()
	var w := wx[i] if i >= 0 and i < wx.size() else ""
	RenderingServer.global_shader_parameter_set("wetness", 1.0 if w == "wet" else 0.0)
	RenderingServer.global_shader_parameter_set("snow_cover", 0.85 if w == "snow" else 0.0)
	RenderingServer.global_shader_parameter_set("ash_cover", 0.85 if w == "ash" else 0.0)
	RenderingServer.global_shader_parameter_set("frost", 0.0)
