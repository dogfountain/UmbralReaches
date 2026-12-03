extends Node3D
## Gait strips of the horse rig (horse_rig.gd) for animation review: idle, walk, trot, canter, gallop, a turn, a start,
## a stop and a climb, each 12 frames over one stride (side and three-quarter), the rig travelling over a 1 m checker so
## a sliding hoof shows. Riderless (the ridden strips are horse_seq). Windowed, through the capture queue:
##   tools/run_capture.sh godot --path . --resolution 640x400 res://zz/horse_anim_cap.tscn -- --out=<dir> [--breed=palfrey]
## -> <dir>/<row>_<side|q34>.png (2 x 6 frames), prints "HANIM done".

const HorseRig := preload("res://core/world/mount/horse_rig.gd")
const DB := preload("res://core/world/mount/horse_db.gd")
const DT := 1.0 / 120.0
const N := 12
const SLOPE := 0.25                        ## rad: the climb row's hill

var out := "res://shots/horse_anim/x"
var breed := "palfrey"
var d: Dictionary
var cam: Camera3D
var ground: MeshInstance3D
var rig: Node3D
var pos := Vector3.ZERO
var ph := 0.0
var spd := 0.0
var tilt := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--breed="):
			breed = a.trim_prefix("--breed=")
		elif a.begins_with("--sheet="):                  # --sheet=<before>,<after>: one side view frame row each, before over after
			_compare(a.trim_prefix("--sheet=").split(","))
			get_tree().quit(0)
			return
	d = DB.BREEDS[breed]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.06, 0.1)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.75)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	for x in 16:
		for y in 16:
			img.set_pixel(x, y, Color(0.32, 0.3, 0.27) if (x / 8 + y / 8) % 2 == 0 else Color(0.18, 0.18, 0.2))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(200, 200, 1)                 # 2 m squares of 1 m checks
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	pm.material = m
	ground = MeshInstance3D.new()
	ground.mesh = pm
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	rig = HorseRig.new()
	rig.setup(breed, d)
	add_child(rig)
	_run.call_deferred()


func _run() -> void:
	var w := float(d.walk)
	var t := float(d.trot)
	var g := float(d.gallop)
	await _row("idle", 0.0, 0.0, 6.0, 0.0)
	await _row("walk", w, w, 0.0, 0.0)
	await _row("trot", t, t, 0.0, 0.0)
	await _row("canter", (t + g) * 0.5, (t + g) * 0.5, 0.0, 0.0)
	await _row("gallop", g, g, 0.0, 0.0)
	await _row("turn", t, t, 0.0, 1.6)
	await _row("start", 0.0, t, 1.2, 0.0)
	await _row("stop", t, 0.0, 1.2, 0.0)
	tilt = SLOPE
	await _row("climb", w, w, 0.0, 0.0)
	tilt = 0.0
	print("HANIM done")
	get_tree().quit(0)


## Warm up at `v0`, then 12 frames from `v0` to `v1` over `span` s (0: one stride at v1), turning at `yaw_rate`.
func _row(nm: String, v0: float, v1: float, span: float, yaw_rate: float) -> void:
	ground.rotation = Vector3(tilt, 0, 0)               # the hill rises toward -z
	pos = Vector3.ZERO
	spd = v0
	for i in 240:
		_step(v0, 0.0, 0.0)
	if span <= 0.0:
		span = 1.0 / maxf(rig.freq(v1), 0.01)
	var frames := {"side": [], "q34": []}
	var steps := int(round(span / DT))
	var every := maxi(steps / N, 1)
	var yaw := 0.0
	for s in steps:
		var a := float(s) / float(steps)
		var vt := lerpf(v0, v1, smoothstep(0.0, 1.0, a))
		yaw += yaw_rate * DT
		_step(vt, yaw_rate, yaw, 0.7 * sin(a * PI) if nm == "idle" else 0.0)
		if s % every == 0 and frames.side.size() < N:
			for v: String in frames:
				frames[v].append(await _shot(v))
	for v: String in frames:
		_sheet(frames[v]).save_png(ProjectSettings.globalize_path("%s/%s_%s.png" % [out, nm, v]))
	print("HANIM ", nm)


func _step(v: float, yaw_rate: float, yaw := 0.0, graze := 0.0) -> void:
	var acc := (v - spd) / DT
	spd = v
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	pos += fwd * spd * DT
	pos.y = -pos.z * tan(tilt)
	rig.turn = yaw_rate
	rig.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), pos)
	ph += TAU * rig.freq(spd) * DT
	rig.pose(ph, spd, graze, DT, Vector2(acc, spd * yaw_rate))


func _shot(view: String) -> Image:
	var s := float(d.seat) / 1.315
	var b := rig.global_basis
	var c := pos + Vector3(0, 0.9 * s, 0)
	if view == "side":
		cam.global_position = c + b.x * 4.6 * s + Vector3(0, 0.15, 0)
	else:
		cam.global_position = c + (b.x * 3.0 - b.z * 3.0) * s + Vector3(0, 0.9 * s, 0)
	cam.look_at(c, Vector3.UP)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(320, 200)
	return img


## Before over after, per row: the first six side frames (half size), into <after>/compare_side.png.
func _compare(dirs: PackedStringArray) -> void:
	const ROWS := ["idle", "walk", "trot", "canter", "gallop", "turn", "start", "stop", "climb"]
	var sh := Image.create(960, 100 * 2 * ROWS.size(), false, Image.FORMAT_RGBA8)
	for r in ROWS.size():
		for k in 2:
			var im := Image.load_from_file("%s/%s_side.png" % [dirs[k], ROWS[r]])
			if im == null or im.is_empty():
				continue
			im.convert(Image.FORMAT_RGBA8)
			im.resize(960, 200)
			sh.blit_rect(im, Rect2i(0, 0, 960, 100), Vector2i(0, (r * 2 + k) * 100))
	sh.save_png("%s/compare_side.png" % dirs[1])
	print("HANIM sheet ", dirs[1], "/compare_side.png")


func _sheet(imgs: Array) -> Image:
	var sh := Image.create(320 * 6, 200 * 2, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var im: Image = imgs[i]
		im.convert(Image.FORMAT_RGBA8)
		sh.blit_rect(im, Rect2i(0, 0, 320, 200), Vector2i((i % 6) * 320, (i / 6) * 200))
	return sh
