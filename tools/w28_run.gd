extends Node
## W28 probe (temporary): the real wanderer running back and forth and in circles just outside the Kindled Keg's
## south door with his own follow camera, a frame every 0.1 s -> shots/w28_<tag>_NNN.png and a sheet.
##   tools/run_capture.sh godot --path . res://tools/w28_run.tscn -- --tag=a [--hide=Glob1,Glob2] [--wx=clear] [--dur=16]
var p: Player
var t := 0.0
var started := false
var tag := "a"
var hides := PackedStringArray()
var wx := "clear"
var dur := 16.0
var at := Vector2(16.5, 19.5)      ## just off the Keg's porch (its door at x 17.6, z 25.6, facing -z)
var next_shot := 0.0
var shot_i := 0
var files: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -10
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--hide="):
			hides = a.trim_prefix("--hide=").split(",")
		elif a.begins_with("--wx="):
			wx = a.trim_prefix("--wx=")
		elif a.begins_with("--dur="):
			dur = float(a.trim_prefix("--dur="))
	Travel._busy = true
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var main: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _weather() -> Node:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path == "res://core/life/wildlife/weather.gd":
			return n
	return null


func _hide() -> void:
	for g in hides:
		if g == "":
			continue
		for n in get_tree().root.find_children(g, "", true, false):
			if n is Node3D:
				(n as Node3D).visible = false


func _physics_process(delta: float) -> void:
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not started:
		if not p.get_parent().has_meta("realm_done"):
			return
		t += delta
		if t < 1.5:
			return
		started = true
		t = 0.0
		var w := _weather()
		if w != null and wx != "":
			w.call("force", wx, true)
		var space := p.get_world_3d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 80.0, at.y), Vector3(at.x, -80.0, at.y), Layers.WORLD))
		var y: float = (hit.position as Vector3).y + 0.05 if not hit.is_empty() else 1.0
		p.global_position = Vector3(at.x, y, at.y)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		p.set_view(PI, -0.16)               # facing the door (+z)
		start_pos = p.global_position
		print("W28 start ", p.global_position)
		return
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		(n as Node).queue_free()
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if String(c.name) != "Grade":
			(c as CanvasLayer).visible = false
	p.gloom = 0.0; p.wounds = 0.0
	_hide()
	_free_him()
	if not moved and p.global_position.distance_to(start_pos) > 1.5:
		moved = true
		print("W28 moving at t %.2f" % t)
	t += delta
	var wish := Vector3.ZERO
	var sprint := true
	if t < 2.0:
		wish = Vector3.RIGHT
	elif t < 4.0:
		wish = Vector3.LEFT
	elif t < 5.5:
		wish = Vector3.RIGHT
		sprint = false
	else:
		var a := (t - 5.5) * 1.9
		wish = Vector3(cos(a), 0.0, sin(a))
		sprint = int(t) % 4 != 0
	if bis_on:
		p.debug_drive(Vector3.ZERO, false)
		return
	p.set_view(PI + sin(t * 0.35) * 1.3, -0.16)
	p.debug_drive(wish if t < dur else Vector3.ZERO, sprint)
	if t > dur + 0.5:
		_sheet()
		print("W28 done ", tag, " ", shot_i)
		get_tree().quit()


func _process(_d: float) -> void:
	if bis_on:
		_bisect_step()
		return
	if not started or t < next_shot or t > dur:
		return
	next_shot = t + 0.1
	var path := ProjectSettings.globalize_path("res://shots/w28_%s_%03d.png" % [tag, shot_i])
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	files.append(path)
	var s := _static(img)
	print("W28 frame %d t %.2f static %d at %s" % [shot_i, t, s, p.global_position])
	if moved and s > 60 and dumps < 1:
		dumps += 1
		_dump()
		_bisect_start()
	shot_i += 1


var dumps := 0
var moved := false                     ## he has run 1.5 m from the start: only then is the static looked for
var start_pos := Vector3.ZERO
var _freed := {}


## The run stood still once (2 Dec): the new game's opening shot holds the wanderer (process DISABLED) for ~46 s, a dialogue or
## a scene pauses the tree. Whatever holds him is let go (the opening ended as a skip), and said once.
func _free_him() -> void:
	if p.process_mode == Node.PROCESS_MODE_DISABLED:
		for n in get_tree().root.find_children("*", "Node", true, false):
			var sc: Script = n.get_script()
			if sc != null and sc.resource_path == "res://core/story/opening_shot.gd" and n.has_method("_end"):
				n.call("_end", true)
		p.process_mode = Node.PROCESS_MODE_INHERIT
		if not _freed.has("held"):
			_freed["held"] = true
			print("W28 the wanderer was held (process disabled): let go at t %.2f" % t)
	if get_tree().paused:
		get_tree().paused = false
		if not _freed.has("paused"):
			_freed["paused"] = true
			print("W28 the tree was paused: unpaused at t %.2f" % t)


## Adjacent pixel pairs where one is near white and the other near black (TV static), out of 6000 samples.
func _static(img: Image) -> int:
	var n := 0
	var w := img.get_width() - 2
	var h := img.get_height()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 6000:
		var x := rng.randi_range(0, w)
		var y := rng.randi_range(0, h - 1)
		var a := img.get_pixel(x, y).get_luminance()
		var b := img.get_pixel(x + 1, y).get_luminance()
		if (a > 0.8 and b < 0.12) or (b > 0.8 and a < 0.12):
			n += 1
	return n


## Every visible drawable within 10 m of the wanderer, with its material.
func _dump() -> void:
	var at := p.global_position
	print("W28 DUMP t %.2f at %s" % [t, at])
	for n in get_tree().root.find_children("*", "VisualInstance3D", true, false):
		var v := n as VisualInstance3D
		if not v.is_visible_in_tree():
			continue
		if v is Light3D or v is ReflectionProbe or v is VoxelGI or v is LightmapGI or v is OccluderInstance3D:
			continue
		var aabb := v.global_transform * v.get_aabb()
		var c := aabb.get_center()
		var near := aabb.grow(10.0).has_point(at) and aabb.size.length() < 400.0
		if not near:
			continue
		var mat := ""
		if v is GeometryInstance3D and (v as GeometryInstance3D).material_override:
			mat = _mname((v as GeometryInstance3D).material_override)
		if v is MeshInstance3D and (v as MeshInstance3D).mesh and mat == "":
			var m := (v as MeshInstance3D).mesh
			for i in mini(m.get_surface_count(), 3):
				mat += _mname(m.surface_get_material(i)) + ";"
		if v is GPUParticles3D:
			var gp := v as GPUParticles3D
			mat = "emit=%s amt=%d pass=%s" % [gp.emitting, gp.amount, _mname(gp.draw_pass_1.surface_get_material(0)) if gp.draw_pass_1 and gp.draw_pass_1.get_surface_count() > 0 else "-"]
		if v is Decal:
			var d := v as Decal
			mat = "decal alb=%s em=%s size=%s" % [d.texture_albedo.resource_path if d.texture_albedo else "-", d.texture_emission, d.size]
		print("W28 VI %s %s c=%s size=%s %s" % [v.get_class(), v.get_path(), c, aabb.size, mat])


func _mname(m: Material) -> String:
	if m == null:
		return "null"
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		return "SM:" + ((m as ShaderMaterial).shader.resource_path if (m as ShaderMaterial).shader.resource_path != "" else "inline")
	return m.get_class() + ":" + m.resource_path


func _sheet() -> void:
	var tw := 320
	var th := 200
	var cols := 8
	var per := 48
	for s in ceili(float(files.size()) / per):
		var part := files.slice(s * per, (s + 1) * per)
		var rows := ceili(float(part.size()) / cols)
		var sheet := Image.create(tw * cols, th * rows, false, Image.FORMAT_RGB8)
		for i in part.size():
			var im := Image.load_from_file(part[i])
			im.convert(Image.FORMAT_RGB8)
			im.resize(tw, th, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
		sheet.save_png(ProjectSettings.globalize_path("res://shots/w28_%s_sheet%d.png" % [tag, s]))


# --- bisect: once the static shows, the wanderer stops and each suspect is hidden for a few frames, the static measured ---
var bis_on := false
var bis_list: Array = []        ## [name, apply: Callable -> revert: Callable]
var bis_i := -1
var bis_wait := 0
var bis_revert := Callable()
var bis_phase := "base"


func _near(cls: String, r: float) -> Array:
	var out: Array = []
	var at := p.global_position
	for n in get_tree().root.find_children("*", cls, true, false):
		var v := n as Node3D
		if v != null and v.is_visible_in_tree() and v.global_position.distance_to(at) < r:
			out.append(v)
	return out


func _hider(nodes: Array) -> Callable:
	return func() -> Callable:
		for n: Node3D in nodes:
			n.visible = false
		return func() -> void:
			for n: Node3D in nodes:
				if is_instance_valid(n):
					n.visible = true


func _env() -> Environment:
	var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	return we.environment if we else null


func _bisect_start() -> void:
	bis_on = true
	var env := _env()
	var vp := get_viewport()
	var cam := vp.get_camera_3d()
	print("W28 BIS cam %s taa %s scaling %d msaa %d ssaa %d" % [cam.global_position if cam else Vector3.ZERO, vp.use_taa, vp.scaling_3d_mode, vp.msaa_3d, vp.screen_space_aa])
	var lights := _near("Light3D", 14.0)
	for l: Light3D in lights:
		print("W28 LIGHT %s %s e=%.2f r=%s shadow=%s size=%.2f" % [l.get_path(), l.get_class(), l.light_energy, (l as OmniLight3D).omni_range if l is OmniLight3D else 0.0, l.shadow_enabled, l.light_size])
	bis_list.append(["lights_14m", _hider(lights)])
	bis_list.append(["player", _hider([p._visual])])
	bis_list.append(["particles_20m", _hider(_near("GPUParticles3D", 20.0) + _near("CPUParticles3D", 20.0))])
	bis_list.append(["decals_all", _hider(_near("Decal", 1e6))])
	var mb: Array = []
	for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		if n is MotionBlur:
			mb.append(n)
	bis_list.append(["motion_blur_cls", _hider(mb)])
	bis_list.append(["geom_8m", _hider(_near("GeometryInstance3D", 8.0).filter(func(g: Node3D) -> bool: return not p.is_ancestor_of(g)))])
	if env:
		for f: String in ["glow_enabled", "volumetric_fog_enabled", "fog_enabled", "ssr_enabled", "sdfgi_enabled", "ssao_enabled", "ssil_enabled"]:
			var nm := f
			bis_list.append([nm, func() -> Callable:
				var was: bool = env.get(nm)
				env.set(nm, false)
				return func() -> void: env.set(nm, was)])
	bis_list.append(["taa", func() -> Callable:
		var was := vp.use_taa
		var sm := vp.scaling_3d_mode
		vp.use_taa = false
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		return func() -> void:
			vp.scaling_3d_mode = sm
			vp.use_taa = was])
	for l: Light3D in lights:
		bis_list.append(["light:" + String(l.name), _hider([l])])
	bis_wait = 6


func _bisect_step() -> void:
	bis_wait -= 1
	if bis_wait > 0:
		return
	var img := get_viewport().get_texture().get_image()
	var s := _static(img)
	var nm: String = "base" if bis_i < 0 or bis_phase == "base" else String(bis_list[bis_i][0])
	img.save_png(ProjectSettings.globalize_path("res://shots/w28_%s_bis_%02d_%s.png" % [tag, maxi(bis_i, 0), nm.replace(":", "_").replace("/", "_")]))
	print("W28 BIS %s static %d" % [nm, s])
	if bis_phase == "test":
		bis_revert.call()
		bis_phase = "base"
		bis_wait = 6
		return
	bis_i += 1
	if bis_i >= bis_list.size():
		print("W28 done ", tag, " bisect")
		get_tree().quit()
		return
	bis_revert = (bis_list[bis_i][1] as Callable).call()
	bis_phase = "test"
	bis_wait = 6
