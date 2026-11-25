extends "res://zz/free_shots.gd"
## Debug probe: once the Realm is built, prints every world_poi (name, centre, radius, ground height) and quits.
##   godot --headless --path . res://zz/probe_pois.tscn
## Lists the landmarks the weather reel (zz/weather_reel.gd) picks its places from, in the live (spread) layout.

const RL := preload("res://core/world/realm/realm_land.gd")
var probed := false


func _ready() -> void:
	get_tree().create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		push_error("probe_pois: timed out")
		get_tree().quit(1))
	super._ready()


func _frame_step(_d: float) -> void:
	t += 1
	if probed or main == null or not main.has_meta("realm_done") or t < 60:
		return
	probed = true
	for n: Node in get_tree().get_nodes_in_group("world_poi"):
		var c: Variant = n.get_meta("centre", null)
		var at: Vector3 = (c as Vector3) if c is Vector3 else ((n as Node3D).global_position if n is Node3D else Vector3.ZERO)
		print("POI %s %.1f %.1f r=%.0f gy=%.1f" % [n.name, at.x, at.z, float(n.get_meta("radius", 0.0)), RL.height_at(at.x, at.z)])
	print("POI_DONE")
	get_tree().quit(0)
