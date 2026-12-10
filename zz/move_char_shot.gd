extends Node3D
## Studio render of the wanderer (CharacterRig + DefaultLoadout): idle / walk / sprint poses from
## several angles, plus a close-up of the hood and torso. One contact sheet per run.
##   godot --path . res://zz/move_char_shot.tscn [-- --tag=before] [--night] [--casts] [--staff] [--hood]
## -> shots/char_<tag>_<pose>_<view>.png and shots/char_<tag>_sheet.png
##   --casts  one row per skill pose instead (bolt flick, lance charge + throw, nova raise + slam,
##            ward, rift step, hit react, turning in place), three views each
##   --staff  close-ups of the staff head (orb, claws, runes) and the bound grip
##   --hood   the hood and the void face from seven sides (how the cowl sits on his head; into it from below and above)
##   --shoulders  the idle, from ACT_VIEWS (hood and shoulders, the camera follows the head)
##   --acts   the ten idle acts (wanderer_idles.gd, played as clips by wanderer_clips.gd _acts) at their held beats, ACT_VIEWS
##   --bows   the deepest forward bends and head-down poses (BOW_SHOTS), ACT_VIEWS
##   --lod=N  draw only level N (0..2) of every part, wherever the camera is: what each level looks like close up
##   --sweep  the camera out from 8 to 32 m and back in, 1 m a shot, on the hood and shoulders: where the engine swaps the levels (hysteresis, holes)
##   --only=a,b  of --acts / --bows only the shots whose name holds a or b (a re-run of a few)
##   --body   of --acts / --bows the whole figure (VIEWS) instead of the hood and shoulders (the legs under the coat)
##   --dist=M the camera M metres out on each view's own line, the lens narrowed to keep the framing: the engine's own pick of the
##            level by distance (LOD1 from 12 m, LOD2 from 26 m: core/player/wanderer_look.gd D1, D2)
const POSES := [["idle", 0.0], ["walk", 4.5], ["sprint", 7.5]]
## [name, speed, action, frames before the shot that the action fires (60 Hz)]
const CAST_POSES := [
	["bolt", 0.0, "bolt", 7], ["lance_charge", 0.0, "charge", 40], ["lance_throw", 0.0, "lance", 6],
	["nova_raise", 0.0, "nova", 20], ["nova_slam", 0.0, "nova", 34], ["ward", 0.0, "ward", 22],
	["step", 0.0, "step", 8], ["hurt", 0.0, "hurt", 6], ["turn", 0.0, "turn", 30],
	["tether_throw", 0.0, "tether", 18], ["tether_haul", 0.0, "tether", 40], ["well", 0.0, "well", 38],
	["familiar", 0.0, "familiar", 26],
]
const STAFF_VIEWS := [
	["orb_front", "@orb", Vector3(-0.4, 0.1, -0.75), 30.0],
	["orb_side", "@orb", Vector3(0.75, -0.05, -0.35), 30.0],
	["runes", "@shaft", Vector3(-0.15, 0.05, -0.85), 30.0],
	["grip", "@grip", Vector3(0.05, 0.05, -0.75), 32.0],
	["lantern", "@lantern", Vector3(-0.25, 0.1, -0.8), 30.0],
]
const HOOD_VIEWS := [
	["hood_front", Vector3(0.0, 1.68, -1.3), 1.66, 30.0], ["hood_q34", Vector3(-0.9, 1.7, -0.95), 1.66, 30.0],
	["hood_q34r", Vector3(0.9, 1.7, -0.95), 1.66, 30.0], ["hood_side", Vector3(-1.3, 1.68, 0.0), 1.66, 30.0],
	["hood_back", Vector3(0.0, 1.72, 1.3), 1.66, 30.0], ["hood_low", Vector3(-0.45, 1.25, -1.1), 1.66, 30.0],
	["hood_high", Vector3(-0.5, 2.3, -1.0), 1.66, 30.0],
]
## Hood and shoulders, the camera following the head: [name, "@head", offset from it (rig faces -Z), fov]
const ACT_VIEWS := [
	["front", "@head", Vector3(0.0, 0.15, -1.6), 34.0], ["q34", "@head", Vector3(-1.1, 0.2, -1.2), 34.0],
	["q34r", "@head", Vector3(1.1, 0.2, -1.2), 34.0], ["side", "@head", Vector3(-1.6, 0.1, 0.0), 34.0],
	["back", "@head", Vector3(0.0, 0.15, 1.6), 34.0], ["high", "@head", Vector3(-0.6, 1.0, -1.1), 34.0],
]
## The idle acts by index (wanderer_idles.gd) and the held beats [act, seconds into it] shot of each (the clips' keys: wanderer_acts.py)
const ACT_NAMES := ["look", "lantern", "staff", "glance", "warm", "shiver", "shake", "breath", "landmark", "stretch"]
const ACT_AT := [[0, 1.3], [0, 2.8], [1, 1.3], [1, 2.2], [2, 2.0], [3, 1.1], [4, 1.8], [4, 3.0], [5, 2.0], [6, 0.4], [6, 1.0],
	[7, 2.0], [8, 2.0], [9, 1.5]]
## [name, 0, kind, frames in, arg]: kind "clip" plays the clip `arg` once from rest, "cast" a cast pose, "die" the collapse; the shot is `frames` later
const BOW_SHOTS := [
	["breath", 0.0, "clip", 120, "idle_breath"], ["tired", 0.0, "clip", 40, "idle_tired"], ["slam", 0.0, "cast", 34, "nova"],
	["hitb", 0.0, "clip", 19, "hit_heavy_b"], ["land_a", 0.0, "clip", 15, "land_hard"], ["land_b", 0.0, "clip", 30, "land_hard"],
	["roll_a", 0.0, "clip", 9, "move_roll"], ["roll_b", 0.0, "clip", 15, "move_roll"], ["roll_c", 0.0, "clip", 21, "move_roll"],
	["roll_d", 0.0, "clip", 27, "move_roll"], ["crouch", 0.0, "clip", 20, "slide_crouch"], ["greet", 0.0, "clip", 22, "greet"],
	["death_a", 0.0, "die", 60, ""], ["death_b", 0.0, "die", 80, ""], ["death_c", 0.0, "die", 100, ""], ["death_d", 0.0, "die", 130, ""],
]
const REST := 40                   # physics frames of idle before a held beat's clip starts
## [name, camera offset (rig faces -Z), look-at height, fov]
const VIEWS := [
	["front", Vector3(0.0, 1.0, -3.9), 0.95, 34.0],
	["q34", Vector3(-2.6, 1.2, -2.8), 0.95, 34.0],
	["side", Vector3(-3.9, 1.0, 0.0), 0.95, 34.0],
	["back", Vector3(1.4, 1.3, 3.6), 0.95, 34.0],
	["face", Vector3(-0.45, 1.62, -1.25), 1.4, 32.0],
]
const SETTLE := 70                 # physics frames of motion before the shots
var rig: CharacterRig
var cam: Camera3D
var tag := "now"
var night := false
var pose_i := 0
var view_i := 0
var f := 0
var phase := "settle"
var files: Array = []            # [path, row, col]
var casts := false
var staff := false
var hood := false
var acts := false
var bows := false
var shoulders := false
var sweep := false
var only := PackedStringArray()
var body_views := false
var sweep_views: Array = []
var force_lod := -1
var last_sum := 0                  ## hash of the last frame saved: a view is never the same picture as the one before it
var stale := 0
var stale_ms := 0
var cam_dist := 0.0
var poses: Array = POSES


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a == "--night":
			night = true
		elif a == "--legacy":
			DefaultLoadout.use_legacy = true
		elif a == "--casts":
			casts = true
			poses = CAST_POSES
		elif a == "--staff":
			staff = true
			poses = [["idle", 0.0]]
		elif a == "--hood":
			hood = true
			poses = [["idle", 0.0]]
		elif a == "--shoulders":
			shoulders = true
			poses = [["idle", 0.0]]
		elif a == "--sweep":
			sweep = true
			poses = [["idle", 0.0]]
			var ds: Array = range(8, 33) + range(31, 7, -1)
			for d: int in ds:
				var nm := "%s%02d" % ["out" if sweep_views.size() < 25 else "in", d]
				sweep_views.append([nm, Vector3(0.0, 1.5, -float(d)), 1.5, rad_to_deg(2.0 * atan(0.55 / float(d)))])
		elif a == "--acts":
			acts = true
		elif a == "--bows":
			bows = true
		elif a == "--body":
			body_views = true
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--lod="):
			force_lod = int(a.trim_prefix("--lod="))
		elif a.begins_with("--dist="):
			cam_dist = float(a.trim_prefix("--dist="))
	if acts or bows:                       # one run may hold both (--acts --bows): the beats of the acts, then the bows
		poses = []
		if acts:
			for e: Array in ACT_AT:
				poses.append(["act%d_%s_t%02d" % [e[0], ACT_NAMES[e[0]], int(float(e[1]) * 10.0)], 0.0, "act", int(float(e[1]) * 60.0), e[0]])
		if bows:
			poses.append_array(BOW_SHOTS)
	if not only.is_empty():
		poses = poses.filter(_wanted)
	Travel._busy = true                    # never write the save
	get_window().size = Vector2i(900, 1100)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if night:
		e.background_color = Color(0.03, 0.045, 0.08)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.25, 0.35, 0.6)
		e.ambient_light_energy = 0.35
	else:
		e.background_color = Color(0.3, 0.31, 0.34)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.6, 0.6, 0.65)
		e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 0.7, 0)
	key.light_energy = 0.7 if night else 1.4
	key.light_color = Color(0.55, 0.75, 1.0) if night else Color(1, 0.98, 0.95)
	key.shadow_enabled = true
	# A/B of the key shadow's filter (the screen-door dither on the coat, 9 Dec): --shadow-filter=0..5 (RenderingServer.ShadowQuality,
	# the project's is 1), --key-angular=0.42 (the game's moon softness), --atlas=N, --taa
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shadow-filter="):
			RenderingServer.directional_soft_shadow_filter_set_quality(int(a.get_slice("=", 1)) as RenderingServer.ShadowQuality)
		elif a.begins_with("--key-angular="):
			key.light_angular_distance = float(a.get_slice("=", 1))
		elif a.begins_with("--atlas="):
			RenderingServer.directional_shadow_atlas_set_size(int(a.get_slice("=", 1)), true)
		elif a == "--taa":
			get_viewport().use_taa = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0)
	fill.light_energy = 0.15 if night else 0.55
	add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.2, 0.22)
	fm.roughness = 0.95
	floor_mi.material_override = fm
	add_child(floor_mi)
	rig = (load("res://core/player/character_rig.gd") as GDScript).new() as CharacterRig
	rig.name = "Wanderer"
	rig.driven = true
	add_child(rig)
	rig._ia_next = 1.0e9                   # no idle act of its own while he stands for the shots (--acts starts them itself)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true


func _physics_process(delta: float) -> void:
	if force_lod >= 0 and rig.wclips != null and rig.wclips.active:
		_force_lod(force_lod)
		force_lod = -1
	if pose_i >= poses.size():
		return
	var e: Array = poses[pose_i]
	var speed: float = e[1]
	if phase == "settle":
		var act := String(e[2]) if e.size() > 2 else ""
		var held := acts or bows
		var lead := int(e[3]) if e.size() > 3 else 0
		var total := REST + lead if held else SETTLE
		var at := REST if held else SETTLE - lead
		if f == 0:
			rig.rotation.y = 0.0
			if held:
				var wc: Variant = rig.wclips
				wc.revive()
				wc.cancel()
				wc._act = null
				wc._act_w = 0.0
				wc._act_wv = 0.0
		if act == "charge":
			rig.charge = clampf(float(f - at) / 30.0, 0.0, 1.0) if f >= at else 0.0
		elif act == "turn" and f >= at:
			rig.rotation.y += 2.4 * delta              # turning on the spot
		elif act != "" and f == at:
			if act == "hurt":
				rig.hurt_react(rig.global_position + Vector3(0.6, 1.0, -2.0), 25.0)
			elif act == "act":
				var wc: Variant = rig.wclips
				wc._act = wc.clips[StringName("idle_" + ACT_NAMES[int(e[4])])]
				wc._act_t = 0.0
			elif act == "clip":
				rig.wclips._begin_one(StringName(e[4]), 1.0, 0.05, delta)
			elif act == "die":
				rig.wclips.die()
			elif act == "cast":
				rig.cast()
				rig.cast_pose(StringName(e[4]))
			else:
				rig.cast()
				rig.cast_pose(StringName(act))
		rig.animate(Vector3(0, 0, -speed), true, delta)
		f += 1
		if f >= total:
			phase = "shoot"
			f = 0
	# shots: hold the pose (no animate) so every view sees the same frame


func _wanted(p: Array) -> bool:
	for k in only:
		if String(p[0]).contains(k):
			return true
	return false


## Draw only level `lv` of every part (0 = the full G_<part>), whatever the camera distance; a part without that level keeps its full mesh.
func _force_lod(lv: int) -> void:
	var m: Node = rig.wclips.model
	for mi: MeshInstance3D in m.find_children("G_*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var own := 2 if n.ends_with("_LOD2") else (1 if n.ends_with("_LOD1") else 0)
		var has := m.find_child("%s_LOD%d" % [n.get_slice("_LOD", 0), lv], true, false) != null
		var wanted := own == lv or (own == 0 and not has)
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.visibility_range_begin = 0.0 if wanted else 1.0e6
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end = 0.0
		mi.visibility_range_end_margin = 0.0


func _views() -> Array:
	if staff:
		return STAFF_VIEWS
	if sweep:
		return sweep_views
	if hood:
		return HOOD_VIEWS
	if (shoulders or acts or bows) and not body_views:
		return ACT_VIEWS
	if casts:
		return [VIEWS[0], VIEWS[1], VIEWS[2]]
	return VIEWS


func _process(_d: float) -> void:
	if pose_i >= poses.size() or phase != "shoot":
		return
	var vs := _views()
	var v: Array = vs[view_i]
	var pos: Vector3
	var at_pt: Vector3
	if v[1] is String:
		at_pt = _focus(String(v[1]))
		pos = at_pt + (v[2] as Vector3)
	else:
		pos = v[1]
		at_pt = Vector3(0, v[2], 0)
	cam.fov = v[3]
	if cam_dist > 0.0:                         # the same framing from afar: out along the view's line, the lens narrowed to match
		var d0 := pos.distance_to(at_pt)
		cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(float(v[3])) * 0.5) * d0 / cam_dist))
		pos = at_pt + (pos - at_pt) / d0 * cam_dist
	cam.global_position = pos
	cam.look_at(at_pt)
	f += 1
	if f < (10 if last_sum != 0 else 90):      # (the first still waits longer: after 10 frames the window can still be the empty grey of its clear colour)
		return
	var path := ProjectSettings.globalize_path("res://shots/char_%s_%s_%s.png" % [tag, poses[pose_i][0], v[0]])
	var img := get_viewport().get_texture().get_image()
	var sum := hash(img.get_data())
	if sum == last_sum:                        # the window stopped drawing (a second Godot window beside it): ask for the front, wait for a new frame
		if stale == 0:
			stale_ms = Time.get_ticks_msec()
			print("CHARSHOT stale ", poses[pose_i][0], " ", v[0], " frames drawn ", Engine.get_frames_drawn())
		stale += 1
		if stale % 30 == 0:
			DisplayServer.window_move_to_foreground()
		if Time.get_ticks_msec() - stale_ms < 120000:
			return
		print("CHARSHOT gave up on a new frame for ", poses[pose_i][0], " ", v[0])
	elif stale > 0:
		print("CHARSHOT drawing again after ", stale, " frames, ", Time.get_ticks_msec() - stale_ms, " ms")
	stale = 0
	last_sum = sum
	img.save_png(path)
	files.append([path, pose_i, view_i])
	f = 0
	view_i += 1
	if view_i >= vs.size() or (not casts and not staff and not acts and not bows and pose_i > 0 and view_i >= 3):
		view_i = 0
		pose_i += 1
		phase = "settle"
	if pose_i >= poses.size():
		if not sweep:
			_sheet()
		print("CHARSHOT done ", tag)
		get_tree().quit()


func _focus(what: String) -> Vector3:
	match what:
		"@head":
			return rig.socket("head").global_position + Vector3(0.0, -0.1, 0.0)
		"@orb":
			var trail := rig.find_child("Trail", true, false) as Node3D
			if trail:
				trail.visible = false              # the motes would hide the orb this close
			return rig.muzzle()
		"@shaft":
			var h := rig.socket("hand_r")
			return h.global_position + (rig.muzzle() - h.global_position) * 0.55
		"@grip":
			return rig.socket("hand_r").global_position
		"@lantern":
			return rig.socket("hand_l").global_position + Vector3(0.0, -0.33, 0.0)
	return Vector3.ZERO


func _sheet() -> void:
	var tw := 360
	var th := 440
	var cols := maxi(5, _views().size())
	var sheet := Image.create(tw * cols, th * poses.size(), false, Image.FORMAT_RGB8)
	for e: Array in files:
		var im := Image.load_from_file(e[0])
		im.convert(Image.FORMAT_RGB8)
		im.resize(tw, th, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i(int(e[2]) * tw, int(e[1]) * th))
	sheet.save_png(ProjectSettings.globalize_path("res://shots/char_%s_sheet.png" % tag))
