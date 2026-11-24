extends Node3D
## The rock library in a night studio (docs/world_aaa/rocks_blender.md): no Realm, a short window. Per family present, its
## variants in a row for each style; close-ups; two boulders under each weather (dry, wet, frost, snow, ash). Quits itself
## after the last still, or on a time limit.
##   tools/run_capture.sh godot --path . res://zz/rock_studio.tscn -- --out=<dir> [--only=boulders,cliffs]
## Parse check first: godot --headless --path . --check-only --script res://zz/rock_studio.gd
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const STYLES := {"stones": ["granite", "mossy", "chalk"], "boulders": ["granite", "mossy", "ash"], "slabs": ["granite", "mossy"],
	"cliffs": ["granite", "mossy", "ash"], "basalt": ["basalt"], "cairns": ["granite", "mossy"]}

var out := "/tmp"
var only: PackedStringArray = []
var shots: Array = []          # [name, Callable building the subject (returns its AABB), eye dir, distance k, weather]
var cam: Camera3D
var holder: Node3D
var step := -1
var wait := 0
var t0 := 0


func _ready() -> void:
	t0 = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	_stage()
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	for fam: String in RockKit.FAMILIES:
		if not only.is_empty() and not only.has(fam):
			continue
		if not RockKit.families_present().has(fam):
			print("ROCKSTUDIO missing family ", fam)
			continue
		for st: String in STYLES[fam]:
			shots.append(["%s_%s" % [fam, st], _row.bind(fam, st), Vector3(0.25, 0.45, 1.0), 1.0, ""])
		shots.append(["%s_close" % fam, _close.bind(fam), Vector3(0.6, 0.35, 1.0), 1.0, ""])
	if only.is_empty() or only.has("weather"):
		for w: String in ["dry", "wet", "frost", "snow", "ash"]:
			shots.append(["weather_%s" % w, _weather_set, Vector3(0.3, 0.5, 1.0), 1.0, w])


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.16, 0.19, 0.32)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_hdr_threshold = 1.15
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 1.1
	moon.shadow_enabled = true
	moon.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(-30.0), 0.0)
	add_child(moon)
	var fire := OmniLight3D.new()
	fire.name = "Fire"
	fire.light_color = Color(1.0, 0.5, 0.2)
	fire.light_energy = 2.2
	fire.omni_range = 18.0
	fire.shadow_enabled = true
	add_child(fire)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.035, 0.045, 0.03)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)


func _process(_d: float) -> void:
	if float(Time.get_ticks_msec() - t0) > 240000.0:
		print("ROCKSTUDIO FAIL: time limit")
		get_tree().quit(1)
		return
	if wait > 0:
		wait -= 1
		return
	if step >= 0:
		var path := out.path_join("studio_%s.png" % shots[step][0])
		get_viewport().get_texture().get_image().save_png(path)
		print("ROCKSTUDIO ", path)
	step += 1
	if step >= shots.size():
		print("ROCKSTUDIO done, meshes ", RockKit._meshes.size(), " materials ", RockKit._mats.size())
		get_tree().quit()
		return
	if holder != null:
		holder.queue_free()
	holder = Node3D.new()
	add_child(holder)
	var s: Array = shots[step]
	var w := String(s[4])
	RenderingServer.global_shader_parameter_set("wetness", 1.0 if w == "wet" else 0.0)
	RenderingServer.global_shader_parameter_set("frost", 1.0 if w == "frost" else 0.0)
	RenderingServer.global_shader_parameter_set("snow_cover", 0.85 if w == "snow" else 0.0)
	RenderingServer.global_shader_parameter_set("ash_cover", 0.85 if w == "ash" else 0.0)
	var box: AABB = (s[1] as Callable).call()
	var c := box.get_center()
	var r := maxf(box.size.length() * 0.5, 0.5)
	var dir := (s[2] as Vector3).normalized()
	var dist := r / tan(deg_to_rad(cam.fov * 0.5)) * 0.62 * float(s[3])
	cam.global_position = c + dir * dist
	cam.look_at(c, Vector3.UP)
	(get_node("Fire") as OmniLight3D).global_position = c + Vector3(-r * 0.9, r * 0.5, r * 0.8)
	(get_node("Fire") as OmniLight3D).omni_range = r * 3.0
	wait = 12


func _place(m: Mesh, at: Vector3, yaw := 0.0) -> AABB:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	holder.add_child(mi)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return mi.transform * m.get_aabb()


func _variants(fam: String, st: String) -> Array[Mesh]:
	var out_m: Array[Mesh] = []
	var lib: Dictionary = RockKit._family(fam)
	for vn: String in lib:
		var t: Dictionary = lib[vn]
		var e: Vector3 = t.ext
		match fam:
			"stones", "boulders":
				out_m.append(RockKit.boulder(0, e, st))
			"cliffs":
				out_m.append(RockKit.cliff(0, e, st))
			"slabs":
				out_m.append(RockKit.slab(0, e, st, 0.3 if (t.tags as Array).has("tapered") else 0.0, (t.tags as Array).has("flat_front")))
			"cairns":
				out_m.append(RockKit.cairn(0, e, st))
			"basalt":
				if (t.tags as Array).has("columns"):
					out_m.append(RockKit.basalt_columns(0, e.x * 0.5, e.y))
				elif (t.tags as Array).has("wall"):
					out_m.append(RockKit.cliff(0, e, "basalt"))
				else:
					out_m.append(RockKit.boulder(0, e, "basalt"))
	return out_m


func _row(fam: String, st: String) -> AABB:
	var x := 0.0
	var box := AABB()
	var first := true
	for m: Mesh in _variants(fam, st):
		var a := m.get_aabb()
		var b := _place(m, Vector3(x - a.position.x, 0.0, 0.0), 0.3)
		x += a.size.x + maxf(a.size.x * 0.25, 0.3)
		box = b if first else box.merge(b)
		first = false
	return box


func _close(fam: String) -> AABB:
	var ms := _variants(fam, String(STYLES[fam][0]))
	return _place(ms[0], Vector3.ZERO, 0.6)


func _weather_set() -> AABB:
	var box := _place(RockKit.boulder(1, Vector3(2.4, 1.6, 2.0), "granite"), Vector3.ZERO, 0.4)
	box = box.merge(_place(RockKit.boulder(2, Vector3(2.0, 1.3, 1.8), "mossy"), Vector3(3.2, 0, 0.3), 1.2))
	return box

