extends Node3D
## Frame strips of a foe on the shared animation library, in the game's own Wretch with the game's ClipRig: every clip across
## one PNG, from the side and from the front three-quarter, the foe really travelling on a striped floor so skating shows.
##   godot --path . --resolution 900x700 res://tools/foe_reel.tscn -- --out=shots/aaa/anim [--only=idle,walk] [--model=res://art/models/aaa/mannequin_wretch.glb]
##       [--kind=gaunt]   another humanoid kind's shared body (its GruntModel.AAA glb unless --model) on its own archetype
## Without --model the Wretch's own body is used (art/models/aaa/wretch.glb), or the plain mannequin until that exists.
## Tiles are 1/30 s apart (the strike's contact, STRIKE_AT, is the 7th tile) except the loops and the long clips, which are
## spread over their length; the names say which.

const ClipRig := preload("res://core/enemy/clip_rig.gd")
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const GruntModel := preload("res://core/enemy/grunt_model.gd")
const MANNEQUIN := "res://art/models/aaa/mannequin_wretch.glb"
const SIZE := Vector2i(300, 400)
const TILES := 10
const DT := 1.0 / 60.0

var foe: Wretch
var rig: Node3D
var out := "shots/aaa/anim"
var only := PackedStringArray()
var model := ""
var kind := &""                            ## --kind: the body and archetype of that kind (the Wretch's otherwise)
var arch := &"shambler"
var cams: Array[Camera3D] = []
var views: Array[SubViewport] = []
var travel := 0.0                          ## metres the foe has walked (it moves for real)


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",", false)
		elif a.begins_with("--model="):
			model = a.trim_prefix("--model=")
		elif a.begins_with("--kind="):
			kind = StringName(a.trim_prefix("--kind="))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out) if out.begins_with("res://") else out)
	_stage()
	await get_tree().process_frame
	_spawn()
	await get_tree().process_frame
	await _run()
	get_tree().quit()


func _stage() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.22, 0.23, 0.26)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.62, 0.68)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.6, 0.0)
	key.light_energy = 1.3
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0.0)
	fill.light_energy = 0.5
	add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	ground.mesh = pm
	var im := Image.create(128, 128, true, Image.FORMAT_RGB8)
	im.fill(Color(0.19, 0.185, 0.18))
	for k in 128:
		for w in 4:
			im.set_pixel(k, w, Color(0.55, 0.5, 0.4))          # a bright line every metre across the way
			im.set_pixel(w, k, Color(0.3, 0.28, 0.26))
	im.generate_mipmaps()
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(im)
	gm.uv1_triplanar = true
	gm.uv1_scale = Vector3.ONE
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)
	for i in 2:
		var sv := SubViewport.new()
		sv.size = SIZE
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(sv)
		var cam := Camera3D.new()
		cam.fov = 34.0
		sv.add_child(cam)
		cam.current = true
		views.append(sv)
		cams.append(cam)


func _spawn() -> void:
	foe = Wretch.new()
	add_child(foe)
	foe.set_physics_process(false)
	foe.set_process(false)
	rig = foe._rig
	if kind != &"":
		arch = GruntModel.aaa_archetype(kind)
		var path := model if model != "" else GruntModel.aaa_model(kind)
		foe._rig.queue_free()
		foe._rig = null
		ClipRig.fit(foe, path, kind, Wretch.AAA_SOCKETS, {"archetype": arch, "keep_look": true})
		rig = foe._rig
		var grip: Variant = load("res://core/enemy/aaa_grip.gd")
		if kind == &"pilgrim":
			grip.fit(rig, "Right", "Prop_staff")
		elif kind == &"bulwark":
			grip.fit(rig, "Left", "")
	elif not (rig is ClipRig):
		var path := model if model != "" else MANNEQUIN
		foe._rig.queue_free()
		foe._rig = null
		ClipRig.fit(foe, path, &"wretch", Wretch.AAA_SOCKETS, {"archetype": &"shambler", "keep_look": true})
		rig = foe._rig
	elif model != "":
		push_warning("foe_reel: the Wretch already wears its own model; --model ignored")
	print("FOE rig ", rig.get_script().resource_path, " hips k ", rig.walk_stride)


func _cam(c: float, h: float) -> void:
	# camera 0 from the foe's left, camera 1 from the front three-quarter; both track the foe
	var at := Vector3(0.0, h, foe.position.z)
	cams[0].look_at_from_position(at + Vector3(-5.2, 0.15, -c * 0.0), at)
	cams[1].look_at_from_position(at + Vector3(3.0, 0.5, -4.2), at)


## Step the foe `n` ticks, walking `speed` m/s (0: standing).
func _step(n: int, speed: float, on_floor := true) -> void:
	for i in n:
		foe.position.z -= speed * DT
		travel += speed * DT
		rig.animate(Vector3(0.0, 0.0, -speed), on_floor, DT)
		_cam(0.0, 1.0)


func _shot(tiles: Array[Array]) -> void:
	await RenderingServer.frame_post_draw
	for v in 2:
		tiles[v].append(views[v].get_texture().get_image())


func _save(name_: String, tiles: Array[Array]) -> void:
	for v in 2:
		var im := Image.create(SIZE.x * tiles[v].size(), SIZE.y, false, Image.FORMAT_RGBA8)
		for i in tiles[v].size():
			var t: Image = tiles[v][i]
			t.convert(Image.FORMAT_RGBA8)
			im.blit_rect(t, Rect2i(Vector2i.ZERO, SIZE), Vector2i(SIZE.x * i, 0))
		var path := out.path_join("%s_%s.png" % [name_, ["side", "front"][v]])
		im.save_png(path)
	print("FOE strip ", name_, " ", tiles[0].size(), " tiles")


## Capture `tiles` tiles, `gap` ticks apart, calling `act` first on tile `at_tile` (-1: never), the foe walking `speed`.
func _take(name_: String, gap: int, speed := 0.0, count := TILES, on_floor := true) -> void:
	var tiles: Array[Array] = [[], []]
	for i in count:
		await _shot(tiles)
		_step(gap, speed, on_floor)
	_save(name_, tiles)


func _want(n: String) -> bool:
	return only.is_empty() or n in only


func _run() -> void:
	var k: float = rig.walk_stride / maxf(float(AaaClips.clip_info(arch, &"walk").get(&"stride", 1.0)), 0.01)
	var walk_v := float(AaaClips.clip_info(arch, &"walk").get(&"speed", 1.0)) * k
	var run_v := float(AaaClips.clip_info(arch, &"run").get(&"speed", 3.0)) * k
	var sprint_v := float(AaaClips.clip_info(arch, &"sprint").get(&"speed", 6.0)) * k
	_cam(0.0, 1.0)
	_step(30, 0.0)
	if _want("idle"):
		await _take("idle", 29)                          # 10 tiles over the 4.8 s loop
	if _want("walk"):
		_step(120, walk_v)
		await _take("walk", 10, walk_v)                  # a cycle in 10 tiles (1.6 s)
	if _want("run"):
		_step(80, run_v)
		await _take("run", 4, run_v)
	if _want("sprint"):
		_step(80, sprint_v)
		await _take("sprint", 3, sprint_v)
	if _want("windup") or _want("strike"):
		_step(60, 0.0)
		rig.telegraph(0.42)
		await _take("windup", 3, 0.0, 8)                # 0.42 s of tell, then the hold
		rig.strike()
		await _take("strike", 2, 0.0, 12)               # 1/30 s tiles: contact is the 7th
		_step(60, 0.0)
		rig.strike()
		await _take("strike_chain", 2, 0.0, 12)         # a chained rake: the other claw
	if _want("windup_hold"):
		rig.telegraph(0.42)
		_step(60, 0.0)
		await _take("windup_hold", 8, 0.0)
		rig.strike()
		_step(90, 0.0)
	if _want("stagger"):
		rig.stagger()
		await _take("stagger", 5, 0.0)
		_step(60, 0.0)
	if _want("howl"):
		rig.howl(1.2)
		await _take("howl", 8, 0.0)
		_step(60, 0.0)
	if _want("hit"):
		rig.flinch(0.9, 1.0)
		await _take("hit_front", 3, 0.0)
		_step(60, 0.0)
	if _want("air"):
		await _take("air", 5, 0.0, 6, false)
		await _take("land", 3, 0.0, 10, true)
		_step(40, 0.0)
	if _want("turn"):
		rig.boss_move(&"turn_l", 0.0)
		await _take("turn_l", 3, 0.0)
		_step(60, 0.0)
		rig.boss_move(&"turn_r", 0.0)
		await _take("turn_r", 3, 0.0)
		_step(60, 0.0)
	if _want("death"):
		rig.collapse()
		await _take("death", 11, 0.0)
	print("FOE REEL done")
