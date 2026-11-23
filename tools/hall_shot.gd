extends Node
## The Bone Abbot's pit hall from its floor (the vault overhead): boots the night, sets the wanderer down in the
## hall (world/areas/ossuary/oss_hall.gd), waits for the area to stream in, and saves two views to
## shots/hall_<tag>_<n>.png (up at the vault, and the way the arena reads walking in). Quits when done.
##   godot --path . --resolution 1920x1200 res://tools/hall_shot.tscn -- [--tag=a]
const OssHall := preload("res://world/areas/ossuary/oss_hall.gd")
const VIEWS := [[0.4, 0.75], [2.2, 0.35]]          ## [yaw, pitch] (pitch up)

var main: Node
var p: Player
var t := 0.0
var phase := "load"
var shot := 0
var tag := "a"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	t += delta
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	match phase:
		"load":
			if main.has_meta("realm_done"):
				p.teleport(OssHall.wat(200.0, 14.0) + Vector3.UP * 0.4)
				phase = "stream"
				t = 0.0
		"stream":
			if t > 12.0:
				phase = "view"
				t = 0.0
				p.set_view(float(VIEWS[shot][0]), float(VIEWS[shot][1]))
		"view":
			if t > 1.5:
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/hall_%s_%d.png" % [tag, shot]))
				shot += 1
				t = 0.0
				if shot >= VIEWS.size():
					print("HALL_SHOT saved")
					get_tree().quit()
					return
				p.set_view(float(VIEWS[shot][0]), float(VIEWS[shot][1]))
