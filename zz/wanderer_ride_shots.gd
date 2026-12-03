extends Node3D
## The wanderer on a real Horse under a real Player, seen from every side at the same moments (W96, 2 Dec: the robe in the
## saddle). A lit studio (zz/horse_seq.gd's), eight lenses round the rider at once (each its own SubViewport on the one world):
## his right side, his left, the back, the front, a front 3/4 and a back 3/4, one from low in front and one from high behind; a still of each through the climb on, at a halt, a
## walk, a trot, a gallop, the halt after it and the climb down.
##   tools/run_capture.sh godot --path . res://zz/wanderer_ride_shots.tscn -- [--tag=x] [--breed=palfrey] [--dist=3.2] [--px=800]
## -> shots/robe_ride/<tag>_<moment>_<view>.png and shots/robe_ride/<tag>_sheet.png (a row a moment, a column a view);
## prints "WRS <moment>" lines (his feet against the stirrups, his knees, the cloth's hem against the horse) and "WRS done".
## Never writes the save. Load by path.

const HorseScript := preload("res://core/world/mount/horse.gd")
const WORLD := 1
const VIEWS := [["right", Vector3(1, 0, 0)], ["left", Vector3(-1, 0, 0)], ["back", Vector3(0, 0, 1)], ["front", Vector3(0, 0, -1)],
	["q34f", Vector3(0.7, 0, -0.7)], ["q34b", Vector3(-0.7, 0, 0.7)], ["low", Vector3(0.62, -0.32, -0.72)], ["high", Vector3(-0.5, 0.72, 0.48)]]
## [name, at s]: the horse stands 0-3, walks 3-6, trots 6-9.5, gallops 9.5-13, is reined in, stands from ~15
const MOMENTS := [["mount_a", 0.6], ["mount_b", 0.95], ["seat", 1.4], ["halt", 2.8], ["walk_a", 4.6], ["walk_b", 5.25], ["trot", 8.0],
	["gallop_a", 11.6], ["gallop_b", 12.3], ["halt2", 17.0], ["down_a", 17.9], ["down_b", 18.3], ["stand", 19.6]]
const DOWN_AT := 17.1                     ## s: he gets down (the horse has stood since ~15)

var p: Player
var horse: Node3D
var tag := "x"
var breed := "palfrey"
var dist := 3.2
var px := 800
var t := 0.0
var started := false
var mounted := false
var _mi := 0
var _svs: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _cells: Array = []
var _wait := 0
var _hide := PackedStringArray()      ## --hide=G_Coat,G_Mantle: his meshes of those names (prefixes) not drawn (the legs under the robe)
var _caps := false                    ## --caps: the cloth's colliders drawn (RobeSim.colliders(): the legs, the arms, the horse's)
var _cap_mi: Array[MeshInstance3D] = []
var _until := ""                      ## --until=walk_a: stop after that moment
var _hidden := false
var _down := false
var _only := PackedStringArray()      ## --only=halt,gallop_a: those moments alone
var _hmin := Vector3.INF              ## his Hips in the saddle's frame since the last moment: least and most (the pelvis must stay in the saddle)
var _hmax := -Vector3.INF
var _dump := ""                       ## --dump=/abs/file.json: at each moment (file_<moment>.json), the cloth's cut and its particles, its colliders, the bag and his
                                      ## bones, all in his skeleton's space (the saddle carries it)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--breed="):
			breed = a.trim_prefix("--breed=")
		elif a.begins_with("--dist="):
			dist = float(a.trim_prefix("--dist="))
		elif a.begins_with("--px="):
			px = int(a.trim_prefix("--px="))
		elif a.begins_with("--hide="):
			_hide = a.trim_prefix("--hide=").split(",")
		elif a == "--caps":
			_caps = true
		elif a.begins_with("--dump="):
			_dump = a.trim_prefix("--dump=")
		elif a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--until="):
			_until = a.trim_prefix("--until=")
	Travel._busy = true
	Engine.max_fps = 60
	get_window().size = Vector2i(640, 480)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/robe_ride"))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.3, 0.31, 0.34)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.6, 0)
	key.light_energy = 1.2
	add_child(key)
	var fill := DirectionalLight3D.new()          # (a second light from the other side: both flanks readable)
	fill.rotation = Vector3(-0.5, 0.6 + PI, 0)
	fill.light_energy = 0.7
	add_child(fill)
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			img.set_pixel(x, y, Color(0.34, 0.34, 0.36) if ((x / 32) + (y / 32)) % 2 == 0 else Color(0.2, 0.2, 0.22))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 2.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var b := StaticBody3D.new()
	b.collision_layer = WORLD
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(80, 1, 600)
	cs.shape = sh
	b.add_child(cs)
	var gm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sh.size
	gm.mesh = bm
	gm.material_override = mat
	b.add_child(gm)
	add_child(b)
	b.position = Vector3(0, -0.5, -250)
	_spawn_player()
	horse = HorseScript.new()
	horse.breed = breed
	add_child(horse)
	horse.global_position = Vector3.ZERO
	horse.reset_physics_interpolation()
	for v: Array in VIEWS:
		var sv := SubViewport.new()
		sv.size = Vector2i(px, px)
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sv.msaa_3d = Viewport.MSAA_4X
		add_child(sv)
		var c := Camera3D.new()
		c.fov = 38.0
		sv.add_child(c)
		c.current = true
		_svs.append(sv)
		_cams.append(c)
	var main := Camera3D.new()
	main.fov = 38.0
	add_child(main)
	main.current = true
	_cams.append(main)


func _spawn_player() -> void:
	var pl := CharacterBody3D.new()
	pl.name = "Player"
	pl.set_script(load("res://core/player/player.gd"))
	pl.floor_max_angle = 0.80285144
	pl.floor_snap_length = 0.5
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	pl.add_child(col)
	var vis := Node3D.new()
	vis.name = "Visual"
	vis.set_script(load("res://core/player/character_rig.gd"))
	pl.add_child(vis)
	var r := Node3D.new()
	r.name = "CameraRig"
	r.position.y = 1.55
	pl.add_child(r)
	var pitch := Node3D.new()
	pitch.name = "Pitch"
	r.add_child(pitch)
	var arm := SpringArm3D.new()
	arm.name = "SpringArm"
	pitch.add_child(arm)
	var pcam := Camera3D.new()
	pcam.name = "Camera"
	arm.add_child(pcam)
	pl.position = Vector3(-1.4, 0.05, 1.0)
	add_child(pl)
	p = pl as Player


func _physics_process(delta: float) -> void:
	if p == null:
		return
	p.gloom = 0.0
	p.wounds = 0.0
	if not started:
		t += delta
		if t > 0.5:
			started = true
			t = 0.0
		return
	t += delta
	if not mounted:
		mounted = true
		horse.mount(p)
	var w := Vector3.ZERO
	var sprint := false
	if t >= 3.0 and t < 6.0:
		w = Vector3(0, 0, -0.5)
	elif t >= 6.0 and t < 9.5:
		w = Vector3(0, 0, -1)
	elif t >= 9.5 and t < 13.0:
		w = Vector3(0, 0, -1)
		sprint = true
	p.debug_drive(w, sprint)
	if t > DOWN_AT and not _down:
		_down = true
		horse.dismount(true)


func _process(_d: float) -> void:
	if p == null or not started or not is_instance_valid(horse):
		return
	var hx := horse.get_global_transform_interpolated()
	var at := hx.origin + Vector3.UP * (float((horse.get("_d") as Dictionary).seat) - 0.2)     # (his seat, whatever the breed's height)
	for i in _cams.size():
		var dir: Vector3 = (VIEWS[mini(i, VIEWS.size() - 1)][1] as Vector3).normalized()
		_cams[i].global_position = at + dir * dist + Vector3.UP * (0.25 if absf(dir.y) < 0.01 else 0.0)
		_cams[i].look_at(at)
	_dress()
	_hips_range()
	if _mi >= MOMENTS.size():
		return
	if t < float(MOMENTS[_mi][1]):
		return
	_wait += 1
	if _wait < 2:                             # (the lenses were set this frame: the picture read next frame is of this moment)
		return
	_wait = 0
	var nm := String(MOMENTS[_mi][0])
	if not _only.is_empty() and not _only.has(nm):
		_mi += 1
		if _mi >= MOMENTS.size():
			_finish()
		return
	var row: Array[Image] = []
	for i in _svs.size():
		var im := _svs[i].get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_png("res://shots/robe_ride/%s_%s_%s.png" % [tag, nm, String(VIEWS[i][0])])
		row.append(im)
	_cells.append(row)
	_numbers(nm)
	_mi += 1
	if _mi >= MOMENTS.size() or nm == _until:
		_mi = MOMENTS.size()
		_finish()


func _hips_range() -> void:
	var vis := p.get_node_or_null("Visual") as Node3D
	if vis == null or vis.get("wclips") == null or vis.get("wclips").skel == null or horse.get("_vis") == null:
		return
	var sk: Skeleton3D = vis.get("wclips").skel
	var hr: Node3D = horse.get("_rig")
	var q := (hr.global_transform * (hr.call("saddle") as Transform3D)).affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin)
	_hmin = _hmin.min(q)
	_hmax = _hmax.max(q)


## --hide and --caps: his named meshes off; the cloth's colliders as it has them this frame, drawn as capsules.
func _dress() -> void:
	var vis := p.get_node_or_null("Visual") as Node3D
	if vis == null or vis.get("wclips") == null:
		return
	var wc: Variant = vis.get("wclips")
	if not _hidden and not _hide.is_empty() and wc.model != null:
		_hidden = true
		for mi: MeshInstance3D in (wc.model as Node3D).find_children("*", "MeshInstance3D", true, false):
			for h in _hide:
				if String(mi.name).begins_with(h):
					mi.visible = false
	if not _caps or wc.robe == null:
		return
	var cs: Array = wc.robe.colliders()
	var ca: PackedVector3Array = cs[0]
	var cb: PackedVector3Array = cs[1]
	var cr: PackedFloat32Array = cs[2]
	for i in ca.size():
		if i >= _cap_mi.size():
			var mi := MeshInstance3D.new()
			mi.mesh = CapsuleMesh.new()
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.2, 0.9, 0.4, 0.45) if i < (cs[3] as PackedInt32Array).size() else Color(0.2, 0.5, 1.0, 0.45)
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mi.material_override = sm
			mi.top_level = true
			add_child(mi)
			_cap_mi.append(mi)
		var m := _cap_mi[i]
		var r := cr[i] if i < cr.size() else 0.0
		m.visible = r > 0.0 and ca[i].distance_to(cb[i]) < 5.0 and (ca[i] != Vector3.ZERO or cb[i] != Vector3.ZERO)
		if not m.visible:
			continue
		var ax := cb[i] - ca[i]
		var l := ax.length()
		(m.mesh as CapsuleMesh).radius = r
		(m.mesh as CapsuleMesh).height = l + 2.0 * r
		var y := ax / l if l > 1e-5 else Vector3.UP
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
		m.global_transform = Transform3D(Basis(x, y, x.cross(y)), (ca[i] + cb[i]) * 0.5)


## His feet against the stirrups and his knees, in the saddle's own frame (the horse's, as its back is posed: x right, y up, z back), and the cloth's reach.
func _numbers(nm: String) -> void:
	var vis := p.get_node_or_null("Visual") as Node3D
	var sk: Skeleton3D = null
	if vis != null and vis.get("wclips") != null:
		sk = vis.get("wclips").skel as Skeleton3D
	if sk == null:
		print("WRS %s: no skeleton" % nm)
		return
	var hr: Node3D = horse.get("_rig")
	var hi := (hr.global_transform * (hr.call("saddle") as Transform3D)).affine_inverse()      # (the saddle's own frame: what carries him)
	var d: Dictionary = horse.get("_d")
	var out := "WRS %s speed %.1f stirrup x %.3f y %.3f |" % [nm, float(horse.get("speed")), float(d.stirrup_x), float(d.stirrup_y)]
	for bn in ["Hips", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var bi := sk.find_bone(bn)
		if bi < 0:
			continue
		var q := hi * (sk.global_transform * sk.get_bone_global_pose(bi).origin)
		out += " %s (%.3f %.3f %.3f)" % [bn, q.x, q.y, q.z]
	print(out)
	if hr.has_method("croup"):          # (the croup against the saddle, as Horse hands it to his rig: the cloth's back lies on it)
		var cr: Vector3 = hr.call("croup")
		print("WRS %s: the croup against the saddle (%.3f %.3f %.3f) m; handed %s" % [nm, cr.x, cr.y, cr.z, str(vis.get("croup"))])
	var eq: Dictionary = vis.get("_equipped") if vis.get("_equipped") is Dictionary else {}
	var bag := eq.get("satchel") as Node3D
	if bag != null:                        # (the bag at his hip and his pelvis' own turn, in the saddle's frame: the bag must lie on the cloth)
		var bx := hi * bag.global_transform
		var hq := (hi.basis * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))).basis).get_euler()
		var be := bx.basis.get_euler()
		print("WRS %s: his Hips turned (%.2f %.2f %.2f) rad; the satchel at (%.3f %.3f %.3f) turned (%.2f %.2f %.2f)" % [nm, hq.x, hq.y, hq.z,
			bx.origin.x, bx.origin.y, bx.origin.z, be.x, be.y, be.z])
	if _hmin != Vector3.INF:
		print("WRS %s: his Hips in the saddle's frame since the last moment moved x %.3f y %.3f z %.3f m" % [nm, _hmax.x - _hmin.x, _hmax.y - _hmin.y, _hmax.z - _hmin.z])
	_hmin = Vector3.INF
	_hmax = -Vector3.INF
	if _dump != "" and vis.get("wclips").robe != null:
		var rs: Variant = vis.get("wclips").robe
		rs.readback = true
		rs.sync()
		var inv := sk.global_transform.affine_inverse()
		var cs: Array = rs.colliders()
		var caps: Array = []
		for i in (cs[0] as PackedVector3Array).size():
			var a: Vector3 = inv * (cs[0] as PackedVector3Array)[i]
			var b: Vector3 = inv * (cs[1] as PackedVector3Array)[i]
			var bi: int = (cs[3] as PackedInt32Array)[i] if i < (cs[3] as PackedInt32Array).size() else -1
			caps.append([sk.get_bone_name(bi) if bi >= 0 else "horse", [a.x, a.y, a.z], [b.x, b.y, b.z], (cs[2] as PackedFloat32Array)[i] / sk.global_basis.get_scale().y])
		var bones := {}
		for i in sk.get_bone_count():
			var o := sk.get_bone_global_pose(i).origin
			bones[sk.get_bone_name(i)] = [o.x, o.y, o.z]
		var pts := func(a: PackedVector3Array) -> Array:
			var o: Array = []
			for q in a:
				o.append([q.x, q.y, q.z])
			return o
		var body: Array = []                 # (the body as every garment's push has it: core/anim/cloth_body.gd, at rest)
		for c: Array in preload("res://core/anim/cloth_body.gd").capsules(sk):
			body.append([String(c[0]), [(c[1] as Vector3).x, (c[1] as Vector3).y, (c[1] as Vector3).z], [(c[2] as Vector3).x, (c[2] as Vector3).y, (c[2] as Vector3).z], float(c[3])])
		var sad: Vector3 = vis.get("saddle")
		var f := FileAccess.open(_dump.trim_suffix(".json") + "_" + nm + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"cols": rs.cols(), "rows": rs.rows(), "closed": rs.closed_rows(), "rest": pts.call(rs.grid_points(false)),
			"now": pts.call(rs.grid_points(true)), "caps": caps, "body": body, "bones": bones, "saddle": [sad.x, sad.y, sad.z], "scale": sk.global_basis.get_scale().y,
			"saddle_in_skel": _xf_list(inv * hr.global_transform * (hr.call("saddle") as Transform3D)),
			"bag": _xf_list(inv * bag.global_transform) if bag != null else []}))
		f.close()
		print("WRS dumped ", _dump, " ", nm)


func _xf_list(x: Transform3D) -> Array:
	return [x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z, x.basis.z.x, x.basis.z.y, x.basis.z.z, x.origin.x, x.origin.y, x.origin.z]


func _finish() -> void:
	set_physics_process(false)
	var cw := px / 2
	var sheet := Image.create(cw * VIEWS.size(), cw * _cells.size(), false, Image.FORMAT_RGB8)
	for r in _cells.size():
		for c in (_cells[r] as Array).size():
			var im := (_cells[r][c] as Image).duplicate() as Image
			im.resize(cw, cw, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(im, Rect2i(0, 0, cw, cw), Vector2i(c * cw, r * cw))
	sheet.save_png("res://shots/robe_ride/%s_sheet.png" % tag)
	print("WRS sheet res://shots/robe_ride/%s_sheet.png" % tag)
	print("WRS done")
	get_tree().quit()
