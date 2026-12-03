extends Node3D
## Close stills of villagers' bodies (1 Dec, the sculpted-bodies pass): each person standing in their idle under a warm key and
## a cool rim, at 2.2 m from the front three-quarter, the side and the back three-quarter, one sheet per person. World-free
## (seconds, not a night's load): for iterating on villager_rig / villager_body / villager_mesh. Never writes the save.
##   godot --path . res://zz/villager_close.tscn -- --who=hild,abel [--tag=x] [--act=idle]
## -> shots/villagers/close_<tag>_<who>.png ; "VCLOSE done".
const Cast := preload("res://core/life/village/village_cast.gd")
const Villager := preload("res://core/life/village/villager.gd")
const Studio := preload("res://zz/villager_studio.gd")
var who: PackedStringArray = ["hild"]
var tag := "x"
var act := "idle"
var cam: Camera3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.split("=")
		match v[0]:
			"--who":
				who = v[1].split(",")
			"--tag":
				tag = v[1]
			"--act":
				act = v[1]
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.09, 0.1, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.32, 0.38)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.86, 0.7)
	key.light_energy = 1.6
	key.rotation = Vector3(-0.6, -0.7, 0.0)
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.6, 0.7, 1.0)
	rim.light_energy = 0.7
	rim.rotation = Vector3(-0.3, 2.6, 0.0)
	add_child(rim)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.2, 0.19)
	pm.material = fm
	fl.mesh = pm
	add_child(fl)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/villagers"))
	_run.call_deferred()


func _run() -> void:
	for id: String in who:
		var stub := Studio.Stub.new()
		stub.name = "Village"
		var holder := Node3D.new()
		add_child(holder)
		holder.add_child(stub)
		var v := Villager.new()
		v.setup(id, Cast.CAST[id], stub)
		holder.add_child(v)
		v.hold(act, Vector3.INF, 1.0e6)
		for i in 40:
			await get_tree().process_frame
		var sheet := Image.create(3 * 560, 900, false, Image.FORMAT_RGBA8)
		var col := 0
		for deg: float in [-35.0, -90.0, 150.0]:
			var a := deg_to_rad(deg)
			cam.global_position = Vector3(sin(a) * 2.4, 1.25, -cos(a) * 2.4)
			cam.look_at(Vector3(0, 1.0, 0))
			for i in 4:
				await get_tree().process_frame
			var im := get_viewport().get_texture().get_image()
			var c := im.get_size() / 2
			var r := im.get_region(Rect2i(c.x - 280, c.y - 450, 560, 900))
			r.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(r, Rect2i(0, 0, 560, 900), Vector2i(col * 560, 0))
			col += 1
		var path := "res://shots/villagers/close_%s_%s.png" % [tag, id]
		sheet.save_png(ProjectSettings.globalize_path(path))
		print("VCLOSE saved ", path)
		holder.queue_free()
		await get_tree().process_frame
	print("VCLOSE done")
	get_tree().quit()
