extends Node3D
## WANDERER CLIPS REVIEW: the authored clips (archetype "wanderer", core/player/wanderer_clips.gd) played through the real
## runtime on a CharacterRig, driven by a scripted run of the Player's moves (starts, cycles, stops, turns, a pivot, jumps
## and landings, the staff chain and casts, blows taken, lock-on strafes, overlays, moves, the seat, idle acts), the body
## moved at the Player's own rates (accel 14/s, decel 14/s + 8 m/s^2, facing 15/s). The whole run plays twice: rendered at
## 60 Hz, then at 144 Hz (vsync off; physics at its project rate, the bones drawn between ticks). Every rendered frame it
## measures the feet's slip while down, the pelvis', hands' and orb's accelerations, and every major bone's angular
## acceleration (a pop is a spike there); one line per segment ("WCR ..."), a summary per pass.
##   tools/run_capture.sh godot --path . res://zz/wanderer_clips_review.tscn -- [--out=/abs/numbers.json]
## Needs art/models/aaa/wanderer.glb (or a stand-in skinned to UmbralHumanoid with the Prop_ bones). Quits by itself, on
## failure too (exit 1; a watchdog after 200 s). Load by path.
## The robe (round 9): `--robe=2 --robe-vis=2` measures the coat as drawn (its skirt's stretch against the cut, vertices inside
## the body, the legs seen from behind and through the front opening); `--chains` runs round 8's robe chains for a before.
## Run it under `--fixed-fps 60`: the measures cost tens of ms a frame and the clock must not run ahead of them. The cloth steps
## on the GPU (round 10): its measures need a window (tools/run_capture.sh); headless runs have round 8's robe chains. The
## "WCR ROBE COST" line is the cloth's CPU a frame (main and render thread); take it with `--robe=100000`
## (no readback stalls).

const WClips := preload("res://core/player/wanderer_clips.gd")
const ClothBody := preload("res://core/anim/cloth_body.gd")
const RobeGrid := preload("res://core/anim/robe_grid.gd")

const ACCEL := 14.0
const DECEL := 14.0
const BITE := 8.0
const GRAV := 16.0
const BONES := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftUpperArm", "RightUpperArm", "LeftLowerArm",
	"RightLowerArm", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "Prop_Staff"]
const POINTS := {"hips": "Hips", "handL": "LeftHand", "handR": "RightHand", "orb": "Prop_Orb", "head": "Head"}

var rig: CharacterRig
var skel: Skeleton3D
var cam: Camera3D
var _out := ""
var _pass := 0
var _rates: Array[int] = [60, 144]
var _only := PackedStringArray()
var _strip_seg := ""
var _strip_n := 12
var _strip_dir := ""
var _strip_imgs: Array[Image] = []
var _strip_t0 := 0.0
var _strip_every := 1
var _strip_k := 0
var _strip_specs := {}
var _trace := ""
var _cam_mode := "q34"            ## --cam=q34|side|lside|front|back|tq|tqb|low|high: where the lens sits against his facing (side: side-on, tracking)
var _strip_w := 180               ## --strip-w=: each strip frame's width in px (height twice that)
var _night := false               ## --night: a moon key, dark ground and sky, his lantern the warm light (game light)
var _pose := PackedStringArray()  ## --pose=seg,seg: every drawn frame of those segments, the body's telling numbers ("WCR POSE")
var _hitch_ms := 0                ## --hitch=ms: a stalled frame of that length every 1.1 s (a load, a GC): nothing may ring after it
var _hitch_t := 0.0
var _cam_dist := 3.0              ## --cam-dist=: the side / front / back lens' distance (m)
var _look_y := 0.95               ## --look-y=: the height it looks at (0.5: the legs and the hem)
var _stretch := 0                 ## --stretch=n: every n-th drawn frame, the cloth meshes skinned on the CPU and each edge's length
                                  ## against its rest ("WCR STRETCH" per segment: worst and 99th-percentile stretch and squeeze by region)
var _st_mesh: Array = []          ## [name, rest vertices, bones (4/vertex, skeleton indices), weights, bind poses per skin bind, edges]
var _st_seg := {}                 ## region -> [max stretch, max squeeze, samples of stretch]
var _st_k := 0
var _st_bind := false                ## --stretch-ref=bind: against the garment's own cut (its bind lengths): only what grows past it
var _st_worst := [1.0, ""]
var _pierce := 0                  ## --pierce=n: every n-th drawn frame, the legs' garments (thighs, shins, boots) tested against the
                                  ## coat as drawn ("WCR PIERCE" per segment): a leg vertex outside the coat where the coat hangs is
                                  ## drawn through the cloth; one in an opening of it (the split, a lifted hem) is a glimpse
var _pc_coat: Array = []          ## the coat: [rest vertices, bones, weights, per, bmap, bind]
var _pc_legs: Array = []          ## per leg garment: [same..., part (0 thigh, 1 shin, 2 boot)]
var _pc := {}                     ## per segment: counts and the worst frame
var _pc_k := 0
var _clip := 0                    ## --clip=n: every n-th drawn frame, every garment's vertices (every 2nd) against the body's capsules
                                  ## (core/anim/cloth_body.gd), raw (as the bones put them) and drawn (after the GPU push): "WCR CLIP"
var _cl_mesh: Array = []          ## per garment: mesh record + [name, pad]
var _cl := {}                     ## per segment: per garment [samples, raw > 1 cm, drawn > 1 cm, raw max, drawn max], worst capsule
var _cl_k := 0
var _cl_tot := {}                 ## the whole run: per garment the same
var _robe := 0                    ## --robe=n: every n-th drawn frame, the coat as drawn: the skirt's stretch against its cut, its
                                  ## vertices inside the body's capsules, the legs seen from behind and through the front split
var _robe_vis := 1                ## --robe-vis=n: the visibility (a depth raster per lens) on every n-th of those samples
var _rb_coat: Array = []          ## the coat: mesh record, cut positions, skirt edges (a, b, cut), triangles, embed records, blends
var _rb_legs: Array = []          ## per leg garment: mesh record, side (0 left, 1 right), part (0 thigh, 1 shin, 2 boot)
var _rb := {}                     ## per segment: the numbers
var _rb_tot := {}
var _rb_k := 0
var _rb_hips := Vector3.ZERO      ## the hips this sample (skeleton space)
var _rb_main := 0               ## the cloth's CPU cost summed over the frames: the main thread's share, the render thread's
var _rb_rt := 0
var _rb_frames := 0
var _rb_map := PackedVector3Array()   ## the coat's grid map (u, row, blend) per vertex
var _rb_v := 0
var _wx := ""                     ## --wx=gale|rain|blizzard: that weather over every segment (the weather segments keep their own)
var _proj_prev := NAN             ## where he stood on screen in the frame last drawn (the strips crop round it)
var _frames_dir := ""       ## --frames-dir=: every strip frame also saved alone at full size (for a video)
var _st_pairs := {}                  ## edges stretched past 10%, counted by their two vertices' main bones           ## the worst edge of the segment: ratio, and where
var _vid_dir := ""               ## --vid=DIR: every drawn frame of the --vid-segs segments saved as DIR/<seg>/<n>.png (run with
                                  ## Godot's --fixed-fps 30 so the frames are consecutive in game time: a 30 fps video)
var _vid_segs := PackedStringArray()
var _vid_n := 0
var _vid_seg := ""
var _vid_yaw := NAN               ## the side lens' heading eased by game time (the wall clock is not the game's under --fixed-fps)
var _cam_yaw := NAN               ## the lens' heading, eased (a lens turned with every tick of his facing would swing)
var _snap := {}                   ## bone name -> world position as last drawn (skeleton_updated)
var _rest := {}
var _last_us := 0
var _tp_shown := 0.0
var _tp_before := 0.0
var _wall_min := 1.0
var _wall_max := 0.0
var _sx_prev := Transform3D.IDENTITY
var _segs: Array = []
var _si := -1
var _st := 0.0
var _seg_len := 0.0
# the body
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _yaw := 0.0
var _vy := 0.0
var _floor := true
var _target := Vector3.ZERO
var _lock_yaw := NAN
var _spin := 0.0
var _ride_ph := 0.0
# the samples of the segment
var _bi := {}
var _prev_q := {}
var _prev_w := {}
var _prev_p := {}
var _prev_v := {}
var _foot_prev := {}
var _m := {}
var _report: Array = []
var _frames := 0
var _dt_sum := 0.0
var _t_all := 0.0


func _ready() -> void:
	process_priority = -100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--rates="):
			_rates.clear()
			for r in a.substr(8).split(","):
				_rates.append(int(r))
		elif a.begins_with("--segs="):
			_only = a.substr(7).split(",")
		elif a.begins_with("--strip="):
			var parts := a.substr(8).split(",")
			_strip_specs[parts[0]] = parts                 # segment, frames, seconds into it, every n-th frame (repeatable)
		elif a.begins_with("--strip-dir="):
			_strip_dir = a.substr(12)
		elif a.begins_with("--cam="):
			_cam_mode = a.substr(6)
		elif a.begins_with("--strip-w="):
			_strip_w = int(a.substr(10))
		elif a.begins_with("--pose="):
			_pose = a.substr(7).split(",")
		elif a.begins_with("--hitch="):
			_hitch_ms = int(a.substr(8))
		elif a.begins_with("--cam-dist="):
			_cam_dist = float(a.substr(11))
		elif a.begins_with("--look-y="):
			_look_y = float(a.substr(9))
		elif a.begins_with("--stretch="):
			_stretch = int(a.substr(10))
		elif a.begins_with("--pierce="):
			_pierce = int(a.substr(9))
		elif a.begins_with("--clip="):
			_clip = int(a.substr(7))
		elif a.begins_with("--wx="):
			_wx = a.substr(5)
		elif a.begins_with("--robe="):
			_robe = int(a.substr(7))
		elif a.begins_with("--robe-vis="):
			_robe_vis = maxi(int(a.substr(11)), 1)
		elif a.begins_with("--frames-dir="):
			_frames_dir = a.substr(13)
		elif a == "--stretch-ref=bind":
			_st_bind = true
		elif a == "--no-cover":
			pass                                       # (handled after the rig is built)
		elif a == "--night":
			_night = true
		elif a.begins_with("--vid="):
			_vid_dir = a.substr(6)
		elif a.begins_with("--vid-segs="):
			_vid_segs = a.substr(11).split(",")
			if _vid_segs.has("idle_10"):
				_vid_idle.call_deferred()
		elif a.begins_with("--trace="):                     # every drawn frame of one segment: each foot's ball and hold
			_trace = a.substr(8)
	get_tree().create_timer(600.0, true, false, true).timeout.connect(_fail.bind("watchdog: the review ran past 600 s"))
	if not WClips.available():
		_fail("WandererClips.available() is false: no art/models/aaa/wanderer.glb or no \"wanderer\" archetype in the library")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_stage()
	WClips.unweight_legs = not OS.get_cmdline_user_args().has("--leg-weights")
	WClips.robe_sim = not OS.get_cmdline_user_args().has("--chains")      # --chains: round 8's robe chains and RobeCover (the before)
	rig = CharacterRig.new()
	rig.hero = true
	add_child(rig)
	if rig.wclips == null or not rig.wclips.active:
		_fail("the rig did not take the authored clips (WandererClips.setup failed)")
		return
	skel = rig.wclips.skel
	rig.wclips.life = not OS.get_cmdline_user_args().has("--no-life")     # --no-life: the clips without WandererMotion
	if OS.get_cmdline_user_args().has("--studio") and rig._lantern_light != null:
		rig._lantern_light.set_meta(&"gear_energy", 0.12)                   # (its glow does not wash the cloth out)
	for side: String in ["Left", "Right"]:                # contact is judged over this model's own rest heights
		var x: Transform3D = rig.wclips._skel_in_rig
		_rest[side] = Vector2((x * skel.get_bone_global_rest(skel.find_bone(side + "Toes"))).origin.y,
			(x * skel.get_bone_global_rest(skel.find_bone(side + "Foot"))).origin.y)
	print("WCR REST ball/ankle heights ", _rest, " hips_k ", rig.wclips._hips_k)
	for c: Array in ClothBody.capsules(skel):              # the body's leg capsules as fitted (skeleton space, rest)
		if String(c[0]).ends_with("Leg"):
			print("WCR CAP %s a %s b %s r %.4f" % [c[0], c[1], c[2], c[3]])
	for b: String in BONES + POINTS.values() + ["LeftToes", "RightToes"]:
		_bi[b] = skel.find_bone(b)
		if _bi[b] < 0 and b != "Prop_Orb" and b != "Prop_Staff":
			_fail("the model has no bone " + b)
			return
	if OS.get_cmdline_user_args().has("--no-cover"):      # the robe without RobeCover (the before of the leg-cover fix)
		var rc := skel.get_node_or_null(^"RobeCover")
		if rc != null:
			rc.queue_free()
	for a3 in OS.get_cmdline_user_args():
		if a3.begins_with("--hide="):                      # garments left out of the picture (which layer shows through)
			for nm in a3.substr(7).split(","):
				for mi: MeshInstance3D in rig.wclips.model.find_children(nm + "*", "MeshInstance3D", true, false):
					mi.visible = false
		elif a3 == "--no-push":                            # no garment pushed out of the body (ClothBody off)
			var cb := skel.get_node_or_null(^"ClothBody")
			if cb != null:
				cb.queue_free()
			for m: ShaderMaterial in skel.get_meta(&"cloth_push_mats", []):
				m.set_shader_parameter(&"cap_n", 0)
	if _stretch > 0:
		_stretch_setup()
	if _pierce > 0 or _clip > 0:
		_pierce_setup()
	if _robe > 0:
		_robe_setup()
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--robe-flags=") and rig.wclips.robe != null:
			rig.wclips.robe.dbg = int(a2.substr(13))
	if OS.get_cmdline_user_args().has("--robe-freeze") and rig.wclips.robe != null:
		rig.wclips.robe.enabled = false                 # the skirt held as cut on the hips (the embedding's own check)
	_build_segments()
	skel.skeleton_updated.connect(_on_skel)                # the pose as drawn: after the modifiers (foot IK, locks)
	_begin_pass()


## CharacterRig ticks itself from _process (an idle preview fallback) unless its parent is a Player, which it knows by
## this method: without it the runtime was ticked twice, once by this scene at the physics rate and once standing still
## every rendered frame (every number of the first two runs was spoiled by it).
func hollow() -> void:
	pass


func _fail(why: String) -> void:
	push_error("WCR FAIL " + why)
	print("WCR FAIL ", why)
	get_tree().quit(1)


const STAIR_X := 40.0                ## --segs=stairs: the flight's line (well aside of the run, which heads -z from the origin), its
const STAIR_Z0 := -1.6               ## first riser (m, along -z), each riser, each tread, its steps
const STAIR_RISE := 0.2
const STAIR_TREAD := 0.32
const STAIR_N := 14


## The stairs' height under a point (the flight of --segs=stairs).
func _stair_h(p: Vector3) -> float:
	var d := STAIR_Z0 - p.z
	if d < 0.0 or absf(p.x - STAIR_X) > 1.2:
		return 0.0
	return mini(int(d / STAIR_TREAD) + 1, STAIR_N) * STAIR_RISE


func _stage() -> void:
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	col.shape = box
	col.position.y = -0.5
	ground.add_child(col)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.33, 0.3) if not _night else Color(0.09, 0.1, 0.085)
	mi.material_override = mat
	ground.add_child(mi)
	add_child(ground)
	if _only.has("stairs"):                            # --segs=stairs: a flight straight ahead of the settle's facing (-z)
		for k in STAIR_N:
			var sb := StaticBody3D.new()
			var sc := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			var deep := STAIR_TREAD if k < STAIR_N - 1 else 12.0
			bx.size = Vector3(2.4, (k + 1) * STAIR_RISE, deep)
			sc.shape = bx
			sb.add_child(sc)
			var sm := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = bx.size
			sm.mesh = bm
			sm.material_override = mat
			sb.add_child(sm)
			sb.position = Vector3(STAIR_X, (k + 1) * STAIR_RISE * 0.5, STAIR_Z0 - k * STAIR_TREAD - deep * 0.5)
			add_child(sb)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	if _night:                                         # a pale moon from behind, the lantern the warm key
		sun.rotation_degrees = Vector3(-38, 150, 0)
		sun.light_color = Color(0.62, 0.7, 0.95)
		sun.light_energy = 0.45
		sun.shadow_enabled = true
	add_child(sun)
	var studio := OS.get_cmdline_user_args().has("--studio")    # --studio: even light from both sides, his lantern dimmed (a model's still)
	if studio:
		sun.light_energy = 1.1
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-40, 210, 0)
		fill.light_energy = 0.9
		add_child(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.18, 0.22)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	if _night:
		env.environment.background_color = Color(0.025, 0.03, 0.05)
		env.environment.ambient_light_color = Color(0.16, 0.18, 0.26)
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment.tonemap_exposure = 1.6
	if studio:
		env.environment.background_color = Color(0.3, 0.31, 0.34)
		env.environment.ambient_light_color = Color(0.62, 0.62, 0.66)
		env.environment.ambient_light_energy = 0.9
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	cam.make_current()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # placed every drawn frame: an interpolated lens lagged him


# --- the run -----------------------------------------------------------------------------------------------------------

func _seg(nm: String, len: float, on_begin: Callable) -> void:
	if _only.is_empty() or nm == "settle" or _only.has(nm):
		_segs.append([nm, len, on_begin])


func _go(speed: float, deg: float) -> void:
	_target = Basis(Vector3.UP, deg_to_rad(deg)) * Vector3(0, 0, -speed)


func _build_segments() -> void:
	_seg("settle", 1.0, func() -> void: _go(0.0, 0.0))
	_seg("idle", 1.5, func() -> void: _go(0.0, 0.0))
	_seg("start_walk", 2.0, func() -> void: _go(1.5, 0.0))
	_seg("walk_run", 2.0, func() -> void: _go(4.5, 0.0))
	_seg("run_sprint", 2.0, func() -> void: _go(7.5, 0.0))
	_seg("sprint_run", 1.0, func() -> void: _go(4.5, 0.0))
	_seg("stop_run", 1.5, func() -> void: _go(0.0, 0.0))
	_seg("turn_spot", 1.4, func() -> void: _spin = 3.2)
	_seg("still", 0.6, func() -> void: _spin = 0.0)
	_seg("start_back", 1.6, func() -> void: _go(4.5, rad_to_deg(_yaw) + 180.0))
	_seg("pivot", 1.6, func() -> void: _go(4.5, rad_to_deg(_yaw) + 178.0))
	_seg("stop_2", 1.2, func() -> void: _go(0.0, 0.0))
	_seg("start_left", 1.4, func() -> void: _go(4.5, rad_to_deg(_yaw) + 90.0))
	_seg("stop_3", 1.2, func() -> void: _go(0.0, 0.0))
	_seg("jump_stand", 1.5, func() -> void: _jump(5.2))
	_seg("run_up", 1.0, func() -> void: _go(4.5, rad_to_deg(_yaw)))
	_seg("jump_run", 1.4, func() -> void: _jump(5.2))
	_seg("stop_4", 1.2, func() -> void: _go(0.0, 0.0))
	_seg("drop_hard", 1.8, func() -> void:
		_pos.y = 4.2
		_floor = false
		_vy = 0.0)
	for k: String in ["bolt", "strike_a", "strike_b", "strike_c", "heavy", "parry", "nova", "ward", "familiar", "greet"]:
		_seg("cast_" + k, 1.1, func() -> void: rig.cast_pose(StringName(k)))
	_seg("cast_hit", 1.0, func() -> void:
		rig.cast_pose(&"lance")
		get_tree().create_timer(0.1).timeout.connect(func() -> void: rig.hurt_react(_pos + Vector3(0, 1, -3), 10.0)))
	_seg("hit_heavy", 1.4, func() -> void: rig.hurt_react(_pos + Vector3(-3, 1, 0), 25.0))
	_seg("lock_left", 1.8, func() -> void:
		_lock_yaw = _yaw
		rig.lock = true
		_go(4.5, rad_to_deg(_yaw) + 90.0))
	_seg("lock_back", 1.5, func() -> void: _go(4.5, rad_to_deg(_lock_yaw) + 180.0))
	_seg("lock_right", 1.5, func() -> void: _go(4.5, rad_to_deg(_lock_yaw) - 90.0))
	_seg("lock_diag", 1.5, func() -> void: _go(4.5, rad_to_deg(_lock_yaw) + 45.0))
	_seg("lock_stop", 1.2, func() -> void: _go(0.0, 0.0))
	_seg("guard", 1.6, func() -> void:
		_lock_yaw = NAN
		rig.lock = false
		rig.guard = 1.0)
	_seg("guard_off", 0.8, func() -> void: rig.guard = 0.0)
	_seg("roll", 1.2, func() -> void:
		_vel = Basis(Vector3.UP, _yaw) * Vector3(0, 0, -6.0)
		rig.play_move(&"roll", 0.55))
	_seg("hop", 1.0, func() -> void: rig.play_move(&"hop", 0.36))
	_seg("mantle", 1.0, func() -> void: rig.play_move(&"mantle", 0.6))
	if _only.has("stairs"):                             # (only asked for: it needs the flight _stage builds for it)
		_seg("stairs", 2.6, func() -> void:
			_pos = Vector3(STAIR_X, 0.0, 0.0)              # (to the flight's foot, standing, facing up it)
			_vel = Vector3.ZERO
			_yaw = 0.0
			_cam_yaw = NAN
			rig.global_position = _pos
			rig.rotation.y = 0.0
			rig.reset_physics_interpolation()
			_go(4.5, 0.0))
	_seg("vault", 1.0, func() -> void: rig.play_move(&"vault", 0.45, 1.0))
	_seg("hang", 1.6, func() -> void: rig.hang = 1.0)
	_seg("hang_off", 0.8, func() -> void: rig.hang = 0.0)
	_seg("beam_walk", 1.6, func() -> void:
		rig.beam = 1.0
		_go(1.4, rad_to_deg(_yaw)))
	_seg("beam_off", 1.0, func() -> void:
		rig.beam = 0.0
		_go(0.0, 0.0))
	_seg("mount", 1.3, func() -> void:
		rig.ride = 1.0
		rig.mount = 0.0
		_horse(true))
	_seg("ride", 4.5, func() -> void: rig.mount = -1.0)
	_seg("dismount", 1.0, func() -> void:
		rig.ride = 0.0
		_horse(false))
	_seg("death", 2.6, func() -> void: rig.play_death())
	_seg("revive", 1.2, func() -> void: rig.revive())
	_seg("idle_long", 9.0, func() -> void: _go(0.0, 0.0))
	# the walk he is seen in most (the weather reel's ~1.7 m/s): its start, the cycle, a turn, a stop; then weather on the
	# body (WandererClips.wx_force stands in for WxState, which only the weather director writes)
	_seg("walk_start", 1.0, func() -> void: _go(1.7, rad_to_deg(_yaw)))
	_seg("walk", 3.0, func() -> void: _go(1.7, rad_to_deg(_yaw)))
	_seg("walk_turn", 1.6, func() -> void: _go(1.7, rad_to_deg(_yaw) + 90.0))
	_seg("walk_stop", 2.2, func() -> void: _go(0.0, 0.0))
	_seg("walk_gale", 2.6, func() -> void:
		var back := Basis(Vector3.UP, _yaw) * Vector3.BACK          # a head wind: it blows from where he walks to
		rig.wclips.wx_force = {"dir": Vector2(back.x, back.z), "strength": 1.0, "gale": 1.0, "turbulence": 0.6, "w": {"gale": 1.0}}
		_go(1.7, rad_to_deg(_yaw)))
	_seg("walk_blizzard", 6.0, func() -> void:
		var back := Basis(Vector3.UP, _yaw) * Vector3.BACK
		rig.wclips.wx_force = {"dir": Vector2(back.x, back.z), "strength": 0.8, "gale": 0.3, "turbulence": 0.5, "w": {"blizzard": 1.0},
			"snowfall": 1.0})                                          # (snow settles by itself: ~5 s)
	_seg("walk_rain", 2.4, func() -> void:
		var back := Basis(Vector3.UP, _yaw) * Vector3.BACK
		rig.wclips.wx_force = {"dir": Vector2(back.x, back.z), "strength": 0.6, "gale": 0.0, "turbulence": 0.4,
			"w": {"torrential_rain": 1.0}, "soak_set": 1.0, "snow_set": 0.0})
	_seg("walk_fog", 2.4, func() -> void: rig.wclips.wx_force = {"dir": Vector2(0.0, 1.0), "strength": 0.05, "gale": 0.0, "turbulence": 0.05, "w": {"fog_bank": 1.0}, "soak_set": 0.0})
	_seg("stand_fog", 2.4, func() -> void: _go(0.0, 0.0))
	_seg("stand_gale", 2.4, func() -> void:
		var side := Basis(Vector3.UP, _yaw) * Vector3.RIGHT          # a cross wind from his left
		rig.wclips.wx_force = {"dir": Vector2(side.x, side.z), "strength": 1.0, "gale": 1.0, "turbulence": 0.6, "w": {"gale": 1.0}})


func _jump(v: float) -> void:
	_vy = v
	_floor = false
	rig.jump_start()


func _begin_pass() -> void:
	Engine.max_fps = _rates[_pass]
	_strip_imgs.clear()
	_strip_k = 0
	_si = -1
	_pos = Vector3.ZERO
	_vel = Vector3.ZERO
	_yaw = 0.0
	_vy = 0.0
	_floor = true
	_lock_yaw = NAN
	_spin = 0.0
	rig.lock = false
	rig.guard = 0.0
	rig.hang = 0.0
	rig.beam = 0.0
	rig.ride = 0.0
	rig.mount = -1.0
	if "wx_force" in rig.wclips:
		rig.wclips.wx_force = {}
	_report.append({"rate": _rates[_pass], "segments": []})
	_next()


func _next() -> void:
	if _si >= 0:
		_close_segment()
	_si += 1
	if _si >= _segs.size():
		_end_pass()
		return
	_st = 0.0
	_seg_len = float(_segs[_si][1])
	_m = {"slip": 0.0, "slip_at": "", "acc": {}, "ang": 0.0, "ang_bone": "", "frames": 0}
	for k: String in POINTS:
		_m["acc"][k] = 0.0
	_strip_seg = ""
	var sp: PackedStringArray = _strip_specs.get(_segs[_si][0], PackedStringArray())
	if sp.size() > 0:
		_strip_seg = sp[0]
		_strip_n = int(sp[1]) if sp.size() > 1 else 12
		_strip_t0 = float(sp[2]) if sp.size() > 2 else 0.0
		_strip_every = int(sp[3]) if sp.size() > 3 else 1
		_strip_imgs.clear()
		_strip_k = 0
	(_segs[_si][2] as Callable).call()
	if _wx != "" and not String(_segs[_si][0]).contains("gale") and not String(_segs[_si][0]).contains("rain") \
			and not String(_segs[_si][0]).contains("blizzard") and not String(_segs[_si][0]).contains("fog"):
		var back := Basis(Vector3.UP, _yaw) * Vector3.BACK          # a head wind where he faces as the segment starts
		var d := Vector2(back.x, back.z)
		rig.wclips.wx_force = {
			"gale": {"dir": d, "strength": 1.0, "gale": 1.0, "turbulence": 0.6, "w": {"gale": 1.0}},
			"rain": {"dir": d, "strength": 0.6, "gale": 0.0, "turbulence": 0.4, "w": {"torrential_rain": 1.0}, "soak_set": 1.0, "snow_set": 0.0},
			"blizzard": {"dir": d, "strength": 0.8, "gale": 0.3, "turbulence": 0.5, "w": {"blizzard": 1.0}, "snowfall": 1.0, "snow_set": 1.0},
		}.get(_wx, {})


func _end_pass() -> void:
	var r: Dictionary = _report[_pass]
	r["fps"] = float(_frames) / maxf(_dt_sum, 0.001)
	print("WCR PASS %d Hz: %d frames, %.1f fps measured, wall frame times %.1f..%.1f ms" % [_rates[_pass], _frames, r["fps"],
		_wall_min * 1000.0, _wall_max * 1000.0])
	for mn: String in _cl_tot:
		var t: Array = _cl_tot[mn]
		print("WCR CLIP TOTAL %3d Hz %-9s %s samples %d | raw > 1 cm %.2f%% max %.1f cm | drawn > 1 cm %d (%.3f%%) max %.2f cm" % [
			_rates[_pass], _wx if _wx != "" else "clear", mn, t[0], 100.0 * t[1] / maxf(t[0], 1), t[3] * 100.0, t[2], 100.0 * t[2] / maxf(t[0], 1), t[4] * 100.0])
	_cl_tot.clear()
	if _robe > 0:
		_robe_total()
	_wall_min = 1.0
	_wall_max = 0.0
	_frames = 0
	_dt_sum = 0.0
	_pass += 1
	if _pass >= _rates.size():
		if _out != "":
			var f := FileAccess.open(_out, FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(_report, " "))
		print("WCR DONE")
		get_tree().quit(0)
		return
	_begin_pass()


# --- the body, at the physics rate ----------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if rig == null or _si < 0 or _si >= _segs.size():
		return
	_st += dt
	var hv := Vector3(_vel.x, 0.0, _vel.z)
	if _floor:
		if _target.length() > 0.01:
			hv = hv.lerp(_target, 1.0 - exp(-ACCEL * dt))
		else:
			var sp := hv.length()
			var ns := maxf(sp * exp(-DECEL * dt) - BITE * dt, 0.0)
			hv = hv * (ns / sp) if sp > 0.0001 else Vector3.ZERO
	else:
		_vy -= GRAV * dt
	_vel = Vector3(hv.x, _vy if not _floor else 0.0, hv.z)
	_pos += _vel * dt
	if _segs[_si][0] == "stairs":                       # up the flight: the body steps up each riser, eased as the Player's skin
		_pos.y = lerpf(_pos.y, _stair_h(_pos), 1.0 - exp(-14.0 * dt))
	if not _floor and _pos.y <= 0.0:
		_pos.y = 0.0
		_floor = true
		_vy = 0.0
	if _spin != 0.0:
		_yaw += _spin * dt
	elif not is_nan(_lock_yaw):
		_yaw = lerp_angle(_yaw, _lock_yaw, 1.0 - exp(-14.0 * dt))
	elif hv.length() > 0.3:
		_yaw = PlayerTargeting.turn_toward(_yaw, atan2(-hv.x, -hv.z), 15.0, dt)     # (the Player's facing, its turn capped)
	rig.global_position = _pos
	rig.rotation.y = _yaw
	if rig.ride > 0.5:
		var gait := clampf(_st / _seg_len * 4.0, 0.0, 4.0) if _segs[_si][0] == "ride" else 0.0
		rig.ride_gait = gait
		_ride_ph = fposmod(_ride_ph + dt * lerpf(0.9, 2.2, gait / 4.0), 1.0)
		rig.ride_phase = _ride_ph
		if rig.mount >= 0.0:
			rig.mount = minf(rig.mount + dt / 1.15, 1.0)
	rig.animate(_vel if rig.ride < 0.5 else Vector3.ZERO, _floor, dt)
	if _st >= _seg_len:
		_next()


# --- the samples, every rendered frame ----------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if rig == null or skel == null or _si < 0 or _si >= _segs.size():
		return
	if rig.wclips != null and rig.wclips.robe != null and _robe > 0:     # the cloth's CPU cost each frame (the step is the GPU's)
		_rb_main += rig.wclips.robe.last_us
		_rb_rt += rig.wclips.robe.rt_us
		_rb_frames += 1
	# this runs BEFORE the rig writes this frame's pose (process_priority -100): the bones still hold what was drawn last
	# frame, foot IK and locks included, and the skeleton's place is the one stored then; times are the real clock's
	# the time base is the animation time each drawn pose stands for (physics tick + interpolation fraction): a burst of
	# two frames 1 ms apart on the wall clock, which Godot's frame pacing makes, is not the pose stepping; the wall
	# clock's spread is reported apart (pacing)
	if _hitch_ms > 0:
		_hitch_t += _delta
		if _hitch_t > 1.1:
			_hitch_t = 0.0
			OS.delay_msec(_hitch_ms)
	var now := Time.get_ticks_usec()
	var wall := float(now - _last_us) / 1000000.0
	_last_us = now
	var tp := (float(Engine.get_physics_frames()) + Engine.get_physics_interpolation_fraction()) / float(Engine.physics_ticks_per_second)
	var dt := _tp_shown - _tp_before                     # the pose drawn last frame against the last one measured
	var shown := _tp_shown
	_tp_shown = tp
	if dt > 0.00001:
		_tp_before = shown
	if wall > 0.0:
		_dt_sum += wall
	if wall > 0.0 and wall < 0.1:
		_wall_min = minf(_wall_min, wall)
		_wall_max = maxf(_wall_max, wall)
	var sx := _sx_prev
	_sx_prev = skel.get_global_transform_interpolated()
	var cxf := rig.get_global_transform_interpolated()
	var cp := cxf.origin
	if _cam_mode == "q34":
		cam.global_position = cp + Vector3(4.2, 1.6, 2.4)
	else:
		var fy := cxf.basis.get_euler().y
		_cam_yaw = fy if is_nan(_cam_yaw) else lerp_angle(_cam_yaw, fy, 1.0 - exp(-2.0 * clampf(wall, 0.0, 0.1)))
		# (tqb: a back three-quarter; low: from knee height, looking up; high: from over his head, looking down)
		var off: Vector3 = {"side": Vector3(1, 0, 0), "lside": Vector3(-1, 0, 0), "front": Vector3(0, 0, -1), "back": Vector3(0, 0, 1), "tq": Vector3(0.7, 0, -0.72),
			"tqb": Vector3(-0.7, 0, 0.72), "low": Vector3(0.62, -0.1, -0.78), "high": Vector3(0.48, 0.72, -0.5)}.get(_cam_mode, Vector3(1, 0, 0))
		cam.global_position = cp + Basis(Vector3.UP, _cam_yaw) * off * _cam_dist + Vector3(0, _look_y - 0.5, 0)
	cam.look_at(cp + Vector3(0, _look_y, 0))
	_strip_frame()
	_vid_frame(_delta)
	_frames += 1
	if dt <= 0.00001 or dt > 0.1:                       # the same pose drawn again (or a stall): nothing to measure
		return
	_t_all += dt
	_m["frames"] += 1
	_jumps(sx, dt)
	# points: accelerations
	for k: String in POINTS:
		var bi: int = _bi.get(POINTS[k], -1)
		if bi < 0:
			continue
		var p: Vector3 = sx * skel.get_bone_global_pose(bi).origin
		if _prev_p.has(k):
			var v: Vector3 = (p - _prev_p[k]) / dt
			if _prev_v.has(k) and _m["frames"] > 2:
				var a: float = ((v - _prev_v[k]) / dt).length()
				_m["acc"][k] = maxf(_m["acc"][k], a)
			_prev_v[k] = v
		_prev_p[k] = p
	# bones: angular velocity as a vector, its change a frame (a pop is a spike)
	for b: String in BONES:
		var bi: int = _bi.get(b, -1)
		if bi < 0:
			continue
		var q: Quaternion = (sx.basis * skel.get_bone_global_pose(bi).basis).get_rotation_quaternion()
		if _prev_q.has(b):
			var d: Quaternion = q * (_prev_q[b] as Quaternion).inverse()
			if d.w < 0.0:
				d = -d
			var w := d.get_axis() * d.get_angle() / dt if d.get_angle() > 0.00001 else Vector3.ZERO
			if _prev_w.has(b) and _m["frames"] > 2:
				var alpha: float = ((w - _prev_w[b]) / dt).length()
				if alpha > _m["ang"]:
					_m["ang"] = alpha
					_m["ang_bone"] = b
			_prev_w[b] = w
		_prev_q[b] = q
	# feet: the ball's slip while it is down
	for side: String in ["Left", "Right"]:
		var bt: int = _bi[side + "Toes"]
		var bf: int = _bi[side + "Foot"]
		var ball: Vector3 = _snap[side + "Toes"] if _snap.has(side + "Toes") else sx * skel.get_bone_global_pose(bt).origin
		var ank: Vector3 = _snap[side + "Foot"] if _snap.has(side + "Foot") else sx * skel.get_bone_global_pose(bf).origin
		var r: Vector2 = _rest[side]
		# a foot the runtime held planted when this pose was drawn (the lock state now is a tick later than the pose)
		var planted: bool = _snap.get(side + "On", rig.wclips._locks.on[0 if side == "Left" else 1] == 1)
		var down := planted and ball.y < r.x + 0.025 and ank.y < r.y + 0.06 and _floor and rig.ride < 0.1 and rig.hang < 0.1
		if _trace != "" and _segs[_si][0] == _trace:
			var li := 0 if side == "Left" else 1
			var lk = rig.wclips._locks
			print("WCR TRACE t=%.3f %s ball=(%.3f %.3f %.3f) planted=%d down=%s off=(%.3f %.3f %.3f) step=%.2f state=%d os=%s yaw=%.1f yr=%.2f r=%.3f clip=(%.3f %.3f %.3f) at=(%.3f %.3f)" % [
				_st, side, ball.x, ball.y, ball.z, lk.on[li], down, lk.off[li].x, lk.off[li].y, lk.off[li].z, lk.step_t[li],
				rig.wclips._state, rig.wclips._os.resource_name if rig.wclips._os != null else "-", rad_to_deg(_yaw), rig.wclips._yaw_rate, lk.ratio[li], lk.seen[li].x, lk.seen[li].y, lk.seen[li].z, lk.at[li].x, lk.at[li].z])
			var ca: Vector3 = rig.global_transform * rig.wclips._bone_xf(rig.wclips._b_foot[li]).origin
			print("WCR TRACE2 %s drawn_ankle=(%.3f %.3f %.3f) clip_ankle+off=(%.3f %.3f %.3f) ikw=%.2f" % [side, ank.x, ank.y, ank.z,
				ca.x + lk.off[li].x, ca.y + lk.off[li].y, ca.z + lk.off[li].z, rig.wclips.ik.get_influence()])
		if down and _foot_prev.has(side) and bool(_foot_prev[side][1]):
			var d2: Vector3 = ball - (_foot_prev[side][0] as Vector3)
			var slip := Vector2(d2.x, d2.z).length() / dt
			if slip > _m["slip"]:
				_m["slip"] = slip
				_m["slip_at"] = "%s %.2fs" % [side, _st]
		_foot_prev[side] = [ball, down]


## One line of the body's numbers as drawn, in the rig's frame (x right, y up, -z forward; degrees and cm): the pelvis' and
## head's height, the upper chest's pitch / yaw / roll, the head's pitch and yaw, each hand fore-aft, the staff's lean (orb
## over its grip), the lantern's swing (its foot under its bail), the robe's back and front hem and the hood tip, fore-aft.
func _pose_line(sx: Transform3D) -> void:
	var inv := rig.get_global_transform_interpolated().affine_inverse() * sx
	var P := func(b: String) -> Vector3: return inv * skel.get_bone_global_pose(skel.find_bone(b)).origin
	var B := func(b: String) -> Basis: return (inv.basis * skel.get_bone_global_pose(skel.find_bone(b)).basis).orthonormalized()
	var uc: Basis = B.call("UpperChest")
	var hd: Basis = B.call("Head")
	# the model faces +z in its own space (turned round in the rig): a bone's +z is the body's forward
	var ang := func(bs: Basis) -> Vector3:
		var f: Vector3 = bs * Vector3(0, 0, 1)
		var u: Vector3 = bs * Vector3(0, 1, 0)
		return Vector3(rad_to_deg(atan2(f.y, Vector2(f.x, f.z).length())), rad_to_deg(atan2(-f.x, -f.z)), rad_to_deg(atan2(u.x, u.y)))
	var a1: Vector3 = ang.call(uc)
	var a2: Vector3 = ang.call(hd)
	var stf: Vector3 = (P.call("Prop_Orb") as Vector3) - (P.call("Prop_Staff") as Vector3)
	var ln: Vector3 = (P.call("Cloth_lantern_0_1") as Vector3) - (P.call("Cloth_lantern_0_0") as Vector3)
	var hp: Vector3 = P.call("Hips")
	print("WCR POSE %s t=%.4f hips_y=%.2f headh=%.2f chest_p=%.2f chest_y=%.2f chest_r=%.2f head_p=%.2f head_y=%.2f handL_z=%.2f handR_z=%.2f staff=%.2f staff_x=%.2f lantern=%.2f lantern_x=%.2f hem_b=%.2f hem_f=%.2f hood=%.2f" % [
		_segs[_si][0], _st, hp.y * 100.0, (P.call("Head") as Vector3).y * 100.0, a1.x, a1.y, a1.z, a2.x, a2.y,
		-(P.call("LeftHand") as Vector3).z * 100.0, -(P.call("RightHand") as Vector3).z * 100.0,
		rad_to_deg(atan2(-stf.z, stf.y)), rad_to_deg(atan2(stf.x, stf.y)), rad_to_deg(atan2(-ln.z, -ln.y)), rad_to_deg(atan2(ln.x, -ln.y)),
		-((P.call("Cloth_robe_3_2") as Vector3) - hp).z * 100.0, -((P.call("Cloth_robe_0_2") as Vector3) - hp).z * 100.0,
		-((P.call("Cloth_hood_0_2") as Vector3) - (P.call("Head") as Vector3)).z * 100.0])


## The cloth meshes (coat, mantle, hood, tail, tunic: LOD0) with their skin, read once.
func _stretch_setup() -> void:
	for mi: MeshInstance3D in rig.wclips.model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if nm.contains("LOD") or not (nm.contains("Coat") or nm.contains("Mantle") or nm.contains("Hood") or nm.contains("Tail") or nm.contains("Tunic")):
			continue
		var sk := mi.skin
		if sk == null or mi.mesh == null:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var per := bo.size() / maxi(v.size(), 1)
		var bmap := PackedInt32Array()
		var bind: Array[Transform3D] = []
		for b in sk.get_bind_count():
			var bn := sk.get_bind_name(b)
			bmap.append(skel.find_bone(bn) if bn != &"" else sk.get_bind_bone(b))
			bind.append(sk.get_bind_pose(b))
		var seen := {}
		var edges := PackedInt32Array()
		var rest := PackedFloat32Array()
		var reg := PackedByteArray()
		for t in range(0, ix.size(), 3):
			for e in 3:
				var a := ix[t + e]
				var c := ix[t + (e + 1) % 3]
				var key := mini(a, c) * 1000000 + maxi(a, c)
				if seen.has(key):
					continue
				seen[key] = true
				var l := v[a].distance_to(v[c])
				if l < 0.01:                     # (a few-mm edge between two near-coincident vertices says nothing of the cloth)
					continue
				edges.append(a)
				edges.append(c)
				rest.append(l)
				var y := (v[a].y + v[c].y) * 0.5
				reg.append(0 if y > 1.3 else (1 if y > 0.85 else (2 if y > 0.55 else (3 if y > 0.3 else 4))))
		_st_mesh.append([nm, v, bo, we, per, bmap, bind, edges, rest, reg, mi, rest.duplicate()])
		print("WCR STRETCH mesh %s: %d vertices, %d edges, %d weights a vertex" % [nm, v.size(), rest.size(), per])
	# the check of the CPU skinning itself: at the skeleton's rest every edge must come out at its rest length
	var g0: Array[Transform3D] = []
	for i in skel.get_bone_count():
		g0.append(skel.get_bone_global_rest(i))
	_stretch_sample(g0)
	for key: String in _st_seg:
		print("WCR STRETCH rest check %s: %.4f .. %.4f" % [key, _st_seg[key][1], _st_seg[key][0]])
	_st_seg.clear()


const ST_REG := ["shoulders", "hips", "thighs", "knees", "hem"]


func _stretch_sample(g: Array[Transform3D] = []) -> void:
	var g_rest := not g.is_empty()           # (the rest check: no push)
	if g.is_empty():
		g.resize(skel.get_bone_count())
		for i in skel.get_bone_count():
			g[i] = skel.get_bone_global_pose(i)
	for m: Array in _st_mesh:
		var v: PackedVector3Array = m[1]
		var bo: PackedInt32Array = m[2]
		var we: PackedFloat32Array = m[3]
		var per: int = m[4]
		var bmap: PackedInt32Array = m[5]
		var bind: Array[Transform3D] = m[6]
		var mi: MeshInstance3D = m[10]
		var mt: Array[Transform3D] = []
		for b in bind.size():
			mt.append(g[bmap[b]] * bind[b] if bmap[b] >= 0 else Transform3D.IDENTITY)
		var out := PackedVector3Array()
		out.resize(v.size())
		for i in v.size():
			var p := Vector3.ZERO
			var ws := 0.0
			for k in per:
				var w := we[i * per + k]
				if w > 0.0:
					p += (mt[bo[i * per + k]] * v[i]) * w
					ws += w
			out[i] = p / ws if ws > 0.0001 else v[i]
		# as drawn: the garment pushed out of the body the way the GPU does (ClothBody.push), unless --stretch-bones
		var body := skel.get_node_or_null(^"ClothBody")
		if body != null and not g_rest and not OS.get_cmdline_user_args().has("--stretch-bones"):
			var pads: Dictionary = skel.get_meta(&"cloth_push_pads", {})
			var pad := -1.0
			for k: String in pads:
				if String(m[0]).begins_with(k):
					pad = pads[k]
			if pad >= 0.0:
				for i in out.size():
					out[i] = ClothBody.push(out[i], pad, body.cap_a, body.cap_b)
		var edges: PackedInt32Array = m[7]
		var rest: PackedFloat32Array = m[8]
		var reg: PackedByteArray = m[9]
		# the reference is the cloth as he stands (the last frame of "settle", the idle): the bind pose is an A-pose, and the
		# arms down already fold the armpits and the collar against it; what a move does is measured against standing
		if _si >= 0 and _si < _segs.size() and _segs[_si][0] == "settle" and not _st_bind:
			var ref: PackedFloat32Array = m[11]
			for e in rest.size():
				ref[e] = out[edges[e * 2]].distance_to(out[edges[e * 2 + 1]])
			m[11] = ref
			continue
		rest = m[11]
		for e in rest.size():
			var r := out[edges[e * 2]].distance_to(out[edges[e * 2 + 1]]) / maxf(rest[e], 0.001)
			var key: String = ST_REG[reg[e]]
			if not _st_seg.has(key):
				var h: Array = []
				h.resize(600)
				h.fill(0)
				_st_seg[key] = [1.0, 1.0, h]           # max, min, a histogram of the ratio (0.5 .. 3.5 by 0.005)
			var rec: Array = _st_seg[key]
			if r > _st_worst[0]:
				var a := edges[e * 2]
				var c := edges[e * 2 + 1]
				var bn := func(i: int) -> String:
					var t := ""
					for k in per:
						if we[i * per + k] > 0.01:
							t += "%s:%.2f " % [skel.get_bone_name(bmap[bo[i * per + k]]), we[i * per + k]]
					return t
				_st_worst = [r, "%s rest %s-%s (%.3f m) | %s| %s" % [m[0], v[a], v[c], rest[e], bn.call(a), bn.call(c)]]
			rec[0] = maxf(rec[0], r)
			rec[1] = minf(rec[1], r)
			var hist: Array = rec[2]
			hist[clampi(int((r - 0.5) / 0.005), 0, 599)] += 1
			if r > 1.1:
				var pa := ""
				for vi in [edges[e * 2], edges[e * 2 + 1]]:
					var bk := 0
					for k in per:
						if we[vi * per + k] > we[vi * per + bk]:
							bk = k
					pa += skel.get_bone_name(bmap[bo[vi * per + bk]]) + "/"
				_st_pairs[pa] = int(_st_pairs.get(pa, 0)) + 1


func _stretch_report() -> void:
	var line := "WCR STRETCH %3d Hz %-13s" % [_rates[_pass], _segs[_si][0]]
	for key: String in ST_REG:
		if not _st_seg.has(key):
			continue
		var rec: Array = _st_seg[key]
		var hist: Array = rec[2]
		var n := 0
		for c in hist:
			n += int(c)
		var p999 := 1.0
		var p001 := 1.0
		var over := 0
		var acc := 0
		for i in hist.size():
			var c: int = hist[i]
			var r := 0.5 + (float(i) + 0.5) * 0.005
			if acc < n * 0.001 and acc + c >= n * 0.001:
				p001 = r
			if acc < n * 0.999 and acc + c >= n * 0.999:
				p999 = r
			if r > 1.05:
				over += c
			acc += c
		line += " | %s max %+.0f%% p99.9 %+.1f%% >5%% %.2f%% squeeze p0.1 %+.1f%% min %+.0f%%" % [key, (rec[0] - 1.0) * 100.0, (p999 - 1.0) * 100.0,
			100.0 * over / maxf(n, 1), (p001 - 1.0) * 100.0, (rec[1] - 1.0) * 100.0]
	print(line)
	print("WCR STRETCH worst %+.0f%% %s" % [(_st_worst[0] - 1.0) * 100.0, _st_worst[1]])
	_st_worst = [1.0, ""]
	var ks := _st_pairs.keys()
	ks.sort_custom(func(a, b) -> bool: return int(_st_pairs[a]) > int(_st_pairs[b]))
	var top := ""
	for i in mini(6, ks.size()):
		top += "%s %d  " % [ks[i], _st_pairs[ks[i]]]
	print("WCR STRETCH pairs >10%%: %s" % top)
	_st_pairs.clear()
	_st_seg.clear()


## The skinned vertices of a mesh record ([rest vertices, bones, weights, per, bmap, bind]) under the pose `g`.
func _skin(m: Array, g: Array[Transform3D]) -> PackedVector3Array:
	var v: PackedVector3Array = m[0]
	var bo: PackedInt32Array = m[1]
	var we: PackedFloat32Array = m[2]
	var per: int = m[3]
	var bmap: PackedInt32Array = m[4]
	var bind: Array = m[5]
	var mt: Array[Transform3D] = []
	for b in bind.size():
		mt.append(g[bmap[b]] * (bind[b] as Transform3D) if bmap[b] >= 0 else Transform3D.IDENTITY)
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in v.size():
		var p := Vector3.ZERO
		var ws := 0.0
		for k in per:
			var w := we[i * per + k]
			if w > 0.0:
				p += (mt[bo[i * per + k]] * v[i]) * w
				ws += w
		out[i] = p / ws if ws > 0.0001 else v[i]
	return out


func _mesh_rec(mi: MeshInstance3D) -> Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var bmap := PackedInt32Array()
	var bind: Array = []
	for b in mi.skin.get_bind_count():
		var bn := mi.skin.get_bind_name(b)
		bmap.append(skel.find_bone(bn) if bn != &"" else mi.skin.get_bind_bone(b))
		bind.append(mi.skin.get_bind_pose(b))
	return [v, bo, arr[Mesh.ARRAY_WEIGHTS], bo.size() / maxi(v.size(), 1), bmap, bind]


func _pierce_setup() -> void:
	if not skel.has_meta(&"cloth_push_pads"):       # a build before ClothBody: its garments and body, as core/player/wanderer_look.gd names them
		skel.set_meta(&"cloth_push_pads", {"G_Coat": 0.014, "G_Tunic": 0.006, "G_Mantle": 0.012, "G_Hood": 0.012, "G_Tail": 0.01, "G_Sleeve": 0.008, "G_Bell": 0.008})
		skel.set_meta(&"cloth_body_meshes", PackedStringArray(["G_BodyHead", "G_Hair", "G_Thigh", "G_Shin", "G_Boot", "G_Glove"]))
	for mi: MeshInstance3D in rig.wclips.model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		if nm.contains("LOD") or mi.skin == null or mi.mesh == null:
			continue
		if nm == "G_Coat":
			_pc_coat = _mesh_rec(mi)
		var pads: Dictionary = skel.get_meta(&"cloth_push_pads", {})
		for k: String in pads:
			if nm.begins_with(k):
				_cl_mesh.append(_mesh_rec(mi) + [nm, float(pads[k])])
		for part in 3:
			if nm.begins_with(["G_Thigh", "G_Shin", "G_Boot"][part]):
				_pc_legs.append(_mesh_rec(mi) + [part])
	for c: Array in ClothBody.capsules(skel):
		print("WCR CAPS %s r %.3f %s %s" % [c[0], c[3], c[1], c[2]])
	if skel.has_meta(&"robe_cover_geo"):
		print("WCR ROBE inset per chain and joint (m): ", (skel.get_meta(&"robe_cover_geo") as Array)[1])
	print("WCR PIERCE coat %d vertices, %d leg garments" %[(_pc_coat[0] as PackedVector3Array).size() if not _pc_coat.is_empty() else 0,
		_pc_legs.size()])


const PC_NA := 48           ## angle bins (7.5 degrees) and height bins (2.5 cm, -1.0 .. +0.2 m about the hips)
const PC_NH := 48


## One drawn frame: the coat binned round the hips' own axis (its outermost radius per angle and height, its lowest point per
## angle); each leg vertex within the coat's reach is pierced when it lies further out than the coat there (by 5 mm), a glimpse
## when the coat has no cloth there (the split, a hem lifted off it).
func _pierce_sample() -> void:
	if _pc_coat.is_empty():
		return
	var g: Array[Transform3D] = []
	g.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		g[i] = skel.get_bone_global_pose(i)
	var hb := skel.find_bone("Hips")
	var q := g[hb].basis.get_rotation_quaternion() * skel.get_bone_global_rest(hb).basis.get_rotation_quaternion().inverse()
	var up := q * Vector3.UP
	var fw := q * Vector3(0, 0, 1)
	var rt := up.cross(fw).normalized()
	fw = rt.cross(up).normalized()
	var o := g[hb].origin
	var rmax := PackedFloat32Array()
	rmax.resize(PC_NA * PC_NH)
	rmax.fill(-1.0)
	var low := PackedFloat32Array()
	low.resize(PC_NA)
	low.fill(9.0)
	var body := skel.get_node_or_null(^"ClothBody")
	var coat := _skin(_pc_coat, g)
	if body != null and not OS.get_cmdline_user_args().has("--pierce-raw"):     # the coat as drawn: pushed out of the body
		var pad: float = (skel.get_meta(&"cloth_push_pads", {}) as Dictionary).get("G_Coat", 0.0)
		for i in coat.size():
			coat[i] = ClothBody.push(coat[i], pad, body.cap_a, body.cap_b)
	for p in coat:
		var d := p - o
		var h := d.dot(up)
		var x := d.dot(rt)
		var z := d.dot(fw)
		var a := int(floor((atan2(x, z) + PI) / TAU * PC_NA)) % PC_NA
		var r := int(floor((h + 1.0) / 0.025))
		if r < 0 or r >= PC_NH:
			continue
		var i := a * PC_NH + r
		rmax[i] = maxf(rmax[i], sqrt(x * x + z * z))
		low[a] = minf(low[a], h)
	var nm: String = _segs[_si][0]
	if not _pc.has(nm):
		_pc[nm] = {"n": 0, "pierce": [0, 0, 0], "gap_f": [0, 0, 0], "gap_b": [0, 0, 0], "tot": [0, 0, 0], "depth": 0.0, "worst_t": 0.0,
			"worst_n": 0, "worst_part": ""}
	var rec: Dictionary = _pc[nm]
	rec["n"] += 1
	var frame_n := 0
	for m: Array in _pc_legs:
		var part: int = m[6]
		for p in _skin(m, g):
			var d := p - o
			var h := d.dot(up)
			var x := d.dot(rt)
			var z := d.dot(fw)
			var ang := atan2(x, z)
			var a := int(floor((ang + PI) / TAU * PC_NA)) % PC_NA
			var hem := minf(low[a], minf(low[(a + 1) % PC_NA], low[(a + PC_NA - 1) % PC_NA]))
			if h < hem + 0.03 or h > 0.05:
				continue                                      # below the hem (the boots walk under it) or up at the belt
			rec["tot"][part] += 1
			var r := int(floor((h + 1.0) / 0.025))
			var best := -1.0
			for da in [-1, 0, 1]:
				for dr in [-1, 0, 1]:
					var rr: int = r + dr
					if rr >= 0 and rr < PC_NH:
						best = maxf(best, rmax[((a + da + PC_NA) % PC_NA) * PC_NH + rr])
			var rv := sqrt(x * x + z * z)
			var over := false                 # a panel lifted over it (cloth as far out within 15 cm above): seen from under the hem
			if best >= 0.0 and rv > best + 0.005:
				for dr in range(1, 7):
					for da in [-1, 0, 1]:
						var rr: int = r + dr
						if rr < PC_NH and rmax[((a + da + PC_NA) % PC_NA) * PC_NH + rr] >= rv - 0.02:
							over = true
			if best < 0.0 or over:
				rec["gap_f" if absf(ang) < 1.4 else "gap_b"][part] += 1
			elif rv > best + 0.005:
				rec["pierce"][part] += 1
				frame_n += 1
				if rv - best > rec["depth"]:
					rec["depth"] = rv - best
					rec["worst_part"] = "%s at h %.2f, %.0f deg, r %.2f vs coat %.2f, t=%.2f" % [["thigh", "shin", "boot"][part], h, rad_to_deg(ang), rv, best, _st]
	if frame_n > rec["worst_n"]:
		rec["worst_n"] = frame_n
		rec["worst_t"] = _st


## One drawn frame: every 3rd vertex of every garment against the body's capsules as ClothBody wrote them for this pose. Raw: where
## the bones (springs, wind, RobeCover...) put it; drawn: after the push the GPU gives it (ClothBody.push, the shader's twin).
## Depth is measured against the body's own skin (the capsule's radius), not the garment's thickness over it.
func _clip_sample() -> void:
	var body := skel.get_node_or_null(^"ClothBody")
	if _cl_mesh.is_empty():
		return
	var ca := PackedVector4Array()
	var cb := PackedVector4Array()
	if body != null:
		ca = body.cap_a
		cb = body.cap_b
	else:                                   # a build without ClothBody (the before): the same capsules, from the bones here
		for c: Array in ClothBody.capsules(skel):
			var bi := skel.find_bone(c[0])
			var x := skel.get_bone_global_pose(bi) * skel.get_bone_global_rest(bi).affine_inverse()
			var a: Vector3 = x * (c[1] as Vector3)
			var b: Vector3 = x * (c[2] as Vector3)
			ca.append(Vector4(a.x, a.y, a.z, c[3]))
			cb.append(Vector4(b.x, b.y, b.z, ClothBody.SOFT))
	var g: Array[Transform3D] = []
	g.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		g[i] = skel.get_bone_global_pose(i)
	var nm: String = _segs[_si][0]
	if not _cl.has(nm):
		_cl[nm] = {}
	var rec: Dictionary = _cl[nm]
	for m: Array in _cl_mesh:
		var mn: String = m[6]
		var pad: float = m[7]
		if not rec.has(mn):
			rec[mn] = [0, 0, 0, 0.0, 0.0, {}, 0]
		var r: Array = rec[mn]
		var pts := _skin(m, g)
		var fr_raw := 0
		for i in range(0, pts.size(), 3):
			var p := pts[i]
			var d0 := ClothBody.depth(p, ca, cb)
			var q := ClothBody.push(p, pad, ca, cb) if d0.x > -1.0 else p
			var d1 := ClothBody.depth(q, ca, cb)
			r[0] += 1
			if d0.x > 0.01:
				r[1] += 1
				fr_raw += 1
				var cn: String = body.call("cap_name", int(d0.y)) if body != null else String(ClothBody.capsules(skel)[int(d0.y)][0])
				r[5][cn] = int(r[5].get(cn, 0)) + 1
			if d1.x > 0.01:
				r[2] += 1
			r[3] = maxf(r[3], d0.x)
			r[4] = maxf(r[4], d1.x)
		r[6] = maxi(r[6], fr_raw)


func _clip_report() -> void:
	var nm: String = _segs[_si][0]
	if not _cl.has(nm):
		return
	var line := "WCR CLIP %3d Hz %-13s" % [_rates[_pass], nm]
	for mn: String in _cl[nm]:
		var r: Array = _cl[nm][mn]
		var caps: Dictionary = r[5]
		var ks := caps.keys()
		ks.sort_custom(func(a, b) -> bool: return int(caps[a]) > int(caps[b]))
		var top := ""
		for i in mini(2, ks.size()):
			top += "%s " % ks[i]
		line += " | %s raw %.2f%% max %.1f cm (%s) drawn %.3f%% max %.2f cm" % [mn.substr(2), 100.0 * r[1] / maxf(r[0], 1), r[3] * 100.0,
			top.strip_edges(), 100.0 * r[2] / maxf(r[0], 1), r[4] * 100.0]
		if not _cl_tot.has(mn):
			_cl_tot[mn] = [0, 0, 0, 0.0, 0.0]
		var t: Array = _cl_tot[mn]
		for k in 3:
			t[k] += r[k]
		t[3] = maxf(t[3], r[3])
		t[4] = maxf(t[4], r[4])
	print(line)
	_cl.erase(nm)


func _pierce_report() -> void:
	var nm: String = _segs[_si][0]
	if not _pc.has(nm):
		return
	var rec: Dictionary = _pc[nm]
	var pct := func(key: String, part: int) -> float: return 100.0 * float(rec[key][part]) / maxf(float(rec["tot"][part]), 1.0)
	print("WCR PIERCE %3d Hz %-13s frames %d | through thigh %.2f%% shin %.2f%% boot %.2f%% deepest %.1f cm (%s) worst t=%.2f (%d verts) | glimpse front thigh %.2f%% shin %.2f%% boot %.2f%% | back thigh %.2f%% shin %.2f%% boot %.2f%%" % [
		_rates[_pass], nm, rec["n"], pct.call("pierce", 0), pct.call("pierce", 1), pct.call("pierce", 2), rec["depth"] * 100.0,
		rec["worst_part"], rec["worst_t"], rec["worst_n"], pct.call("gap_f", 0), pct.call("gap_f", 1), pct.call("gap_f", 2),
		pct.call("gap_b", 0), pct.call("gap_b", 1), pct.call("gap_b", 2)])
	_pc.erase(nm)


## Any point of the body that moves more in one frame than its last speed carries it (by 5 cm) is a jump: named.
func _jumps(sx: Transform3D, dt: float) -> void:
	for k: String in ["hips", "head", "handR"]:
		var bi: int = _bi.get(POINTS[k], -1)
		if bi < 0 or not _prev_p.has(k) or not _prev_v.has(k):
			continue
		var p: Vector3 = sx * skel.get_bone_global_pose(bi).origin
		var d: float = (p - (_prev_p[k] as Vector3)).length()
		var expect: float = (_prev_v[k] as Vector3).length() * dt
		if d > expect + 0.05 and _m["frames"] > 3:
			print("WCR JUMP %d Hz %s t=%.3f %s moved %.3f m (expected %.3f) rig_y=%.3f phys=%d frac=%.2f" % [_rates[_pass],
				_segs[_si][0], _st, k, d, expect, _pos.y, Engine.get_physics_frames(), Engine.get_physics_interpolation_fraction()])
			if k == "hips" and OS.get_cmdline_user_args().has("--diag"):
				var w = rig.wclips
				var hb: int = w.mx.bone("Hips")
				print("WCR JUMPDIAG state=%d os=%s hips_pos=%s hips_rot=%s root_rot=%s skel_hips=%s" % [w._state,
					w._os.resource_name if w._os != null else "-", w.mx.pos[hb], w.mx.rot[hb], w.mx.rot[0],
					skel.get_bone_pose_position(hb)])


## Video frames: the frame last drawn (this runs before the rig poses the next), one PNG per drawn frame of each listed
## segment, numbered from 0 within the segment.
func _vid_frame(delta: float) -> void:
	if _vid_dir == "":
		return
	if _cam_mode != "q34":                               # the side lens eased by game time, set for the next frame
		var cxf := rig.get_global_transform_interpolated()
		var fy := cxf.basis.get_euler().y
		_vid_yaw = fy if is_nan(_vid_yaw) else lerp_angle(_vid_yaw, fy, 1.0 - exp(-2.0 * delta))
		var off: Vector3 = {"side": Vector3(1, 0, 0), "lside": Vector3(-1, 0, 0), "front": Vector3(0, 0, -1), "back": Vector3(0, 0, 1)}.get(_cam_mode, Vector3(1, 0, 0))
		cam.global_position = cxf.origin + Basis(Vector3.UP, _vid_yaw) * off * _cam_dist + Vector3(0, _look_y - 0.5, 0)
		cam.look_at(cxf.origin + Vector3(0, _look_y, 0))
	var nm: String = _segs[_si][0]
	if not _vid_segs.has(nm):
		return
	if nm != _vid_seg:
		_vid_seg = nm
		_vid_n = 0
		DirAccess.make_dir_recursive_absolute("%s/%s" % [_vid_dir, nm])
	get_viewport().get_texture().get_image().save_jpg("%s/%s/%04d.jpg" % [_vid_dir, nm, _vid_n], 0.9)
	_vid_n += 1


## --horse: the palfrey under him while he rides: its barrel as Horse sets it (CharacterRig.saddle: horse_db.gd bw / bc / bl / seat)
## and the palfrey's own model standing under the saddle (art/models/horse_palfrey.glb; --horse=capsule: a plain capsule of the
## barrel's size instead; --horse-yaw=deg turns the model). The review has no Horse: this is for stills of the cloth on it.
var _horse_node: Node3D
func _horse(on: bool) -> void:
	var mode := ""
	var yaw := PI                              # (the model's own front is -Z, his is +Z)
	for a in OS.get_cmdline_user_args():
		if a == "--horse" or a.begins_with("--horse="):
			mode = "model" if a == "--horse" else a.substr(8)
		elif a.begins_with("--horse-yaw="):
			yaw = deg_to_rad(float(a.substr(12)))
	if mode == "":
		return
	rig.saddle = Vector3(0.278, -0.340, 0.342) if on else Vector3.ZERO
	var hips := skel.get_bone_global_rest(skel.find_bone("Hips")).origin
	if _horse_node == null:
		if mode == "model" and ResourceLoader.exists("res://art/models/horse_palfrey.glb"):
			_horse_node = (load("res://art/models/horse_palfrey.glb") as PackedScene).instantiate() as Node3D
			skel.add_child(_horse_node)
			var k := 1.0 / skel.global_basis.get_scale().y            # (the horse is the world's size, he is 0.92)
			_horse_node.scale = Vector3.ONE * k
			_horse_node.rotation = Vector3(0.0, yaw, 0.0)
			_horse_node.position = Vector3(0.0, hips.y - (1.502 - 0.075) * k, 0.04)      # (the seat's top under his pelvis: horse.gd SINK)
		else:
			var mi := MeshInstance3D.new()
			var cm := CapsuleMesh.new()
			cm.radius = 0.268
			cm.height = 1.9
			mi.mesh = cm
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.42, 0.33, 0.26)
			mi.material_override = sm
			mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			mi.position = hips + Vector3(0.0, -0.340, 0.15)
			skel.add_child(mi)
			_horse_node = mi
	_horse_node.visible = on


## --vid-segs=...,idle_10: ten seconds standing at the end of the run (appended once the segments are built).
func _vid_idle() -> void:
	_segs.append(["idle_10", 10.0, func() -> void: _go(0.0, 0.0)])


## Frame strips: --strip=<segment>,<n> saves n consecutive frames from the middle of that segment into one PNG per rate.
func _strip_frame() -> void:
	var cx := _proj_prev                # the frame read back is the last one drawn: crop round where he was drawn in it (_on_skel)
	if _strip_seg == "" or _segs[_si][0] != _strip_seg or _st < _strip_t0 or _strip_imgs.size() >= _strip_n:
		return
	_strip_k += 1
	if (_strip_k - 1) % _strip_every != 0:
		return
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var cw := int(h * 0.5)
	var x0 := w / 2 - cw / 2
	if not is_nan(cx):
		x0 = clampi(int(cx * float(w) / get_viewport().get_visible_rect().size.x) - cw / 2, 0, w - cw)
	img = img.get_region(Rect2i(x0, 0, cw, h))
	var sw := _strip_w
	if _frames_dir != "":
		img.save_png("%s/%s_%d_%03d.png" % [_frames_dir, _strip_seg, _rates[_pass], _strip_imgs.size()])
	img.resize(sw, sw * 2)
	_strip_imgs.append(img)
	if _strip_imgs.size() == _strip_n and _strip_dir != "":
		var cols := mini(_strip_n, maxi(6, 1440 / sw))
		var rows := int(ceil(float(_strip_n) / cols))
		var out := Image.create(sw * cols, sw * 2 * rows, false, _strip_imgs[0].get_format())
		for i in _strip_imgs.size():
			out.blit_rect(_strip_imgs[i], Rect2i(0, 0, sw, sw * 2), Vector2i((i % cols) * sw, (i / cols) * sw * 2))
		out.save_png("%s/strip_%s_%d.png" % [_strip_dir, _strip_seg, _rates[_pass]])
		print("WCR STRIP saved ", _strip_seg, " ", _rates[_pass])


func _diag() -> void:
	var w = rig.wclips
	var hb: int = w.mx.bone("Hips")
	print("WCR DIAG seg=%s motion_scale=%.4f hips_pos=%s hips_rest=%s locks=%s lock_off=%s" % [_segs[_si][0],
		w.mx.motion_scale, w.mx.pos[hb], w.mx.rest_pos[hb], w._locks.on, w._locks.off])


func _close_segment() -> void:
	if OS.get_cmdline_user_args().has("--diag"):
		_diag()
	if _stretch > 0:
		_stretch_report()
	if _pierce > 0:
		_pierce_report()
	if _clip > 0:
		_clip_report()
	if _robe > 0:
		_robe_report()
	var nm: String = _segs[_si][0]
	var a: Dictionary = _m["acc"]
	var line := "WCR %3d Hz %-12s slip %.3f m/s (%s) | acc hips %.1f head %.1f handL %.1f handR %.1f orb %.1f | ang %.0f rad/s2 (%s)" % [
		_rates[_pass], nm, _m["slip"], _m["slip_at"], a.get("hips", 0.0), a.get("head", 0.0), a.get("handL", 0.0),
		a.get("handR", 0.0), a.get("orb", 0.0), _m["ang"], _m["ang_bone"]]
	print(line)
	(_report[_pass]["segments"] as Array).append({"name": nm, "slip": _m["slip"], "slip_at": _m["slip_at"], "acc": a,
		"ang": _m["ang"], "ang_bone": _m["ang_bone"], "frames": _m["frames"]})


## The feet as drawn, read when the skeleton has run its modifiers (foot IK and holds, cloth): read in _process the bones
## carry the clips' pose without them on some frames (the modifiers run deferred, at the end of the frame).
func _on_skel() -> void:
	var sx := skel.get_global_transform_interpolated()
	if cam != null and _bi.has("Hips"):
		_proj_prev = cam.unproject_position(sx * skel.get_bone_global_pose(_bi["Hips"]).origin).x
	if not _pose.is_empty() and _si >= 0 and _si < _segs.size() and _pose.has(_segs[_si][0]):
		_pose_line(sx)
	if _stretch > 0 and _si >= 0 and _si < _segs.size():
		_st_k += 1
		if _st_k % _stretch == 0:
			_stretch_sample()
	if _pierce > 0 and _si >= 0 and _si < _segs.size():
		_pc_k += 1
		if _pc_k % _pierce == 0:
			_pierce_sample()
	if _clip > 0 and _si >= 0 and _si < _segs.size():
		_cl_k += 1
		if _cl_k % _clip == 0:
			_clip_sample()
	if _robe > 0 and _si >= 0 and _si < _segs.size():
		_rb_k += 1
		if _rb_k % _robe == 0:
			_robe_sample()
	for side: String in ["Left", "Right"]:
		for b: String in ["Toes", "Foot"]:
			_snap[side + b] = sx * skel.get_bone_global_pose(_bi[side + b]).origin
		_snap[side + "On"] = rig.wclips._locks.on[0 if side == "Left" else 1] == 1



# --- the robe as drawn (--robe=n) -----------------------------------------------------------------------------------------

const RB_HIST := 400                 ## stretch histogram: ratio 0.8 .. 1.6 by 0.002
const RB_W := 200                    ## the visibility raster: pixels (1.2 cm at the lens' target)
const RB_H := 170
const RB_PX := 0.012
## The lenses: [name, yaw from his back (deg; 180 = in front of him), height (m), distance (m)]. "back*" judge the back leg (must
## never show), "front" the split.
const RB_CAMS := [["back", 0.0, 1.9, 3.6], ["back_l", 35.0, 1.9, 3.6], ["back_r", -35.0, 1.9, 3.6], ["back_low", 0.0, 1.15, 3.2],
	["front", 180.0, 1.7, 3.4]]


func _robe_setup() -> void:
	if rig.wclips.robe != null:
		rig.wclips.robe.readback = true          # (sync() reads the particles back on the frames sampled)
	var mi := rig.wclips.model.find_child("G_Coat", true, false) as MeshInstance3D
	if mi == null:
		push_warning("WCR ROBE no G_Coat")
		_robe = 0
		return
	var rec := _mesh_rec(mi)
	var g0: Array[Transform3D] = []
	for i in skel.get_bone_count():
		g0.append(skel.get_bone_global_rest(i))
	var cut := _skin(rec, g0)
	var ix: PackedInt32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var top := skel.get_bone_global_rest(skel.find_bone("Hips")).origin.y - 0.02
	var seen := {}
	var ea := PackedInt32Array()
	var eb := PackedInt32Array()
	var el := PackedFloat32Array()
	for t in range(0, ix.size(), 3):
		for e in 3:
			var a := ix[t + e]
			var c := ix[t + (e + 1) % 3]
			var key := mini(a, c) * 100000 + maxi(a, c)
			if seen.has(key):
				continue
			seen[key] = true
			if cut[a].y > top or cut[c].y > top:
				continue
			var l := cut[a].distance_to(cut[c])
			if l < 0.005:
				continue
			ea.append(a)
			eb.append(c)
			el.append(l)
	var recs: Array = []
	var blend := PackedFloat32Array()
	blend.resize(cut.size())
	var rs = rig.wclips.robe
	var n_emb := 0
	if rs != null:
		var mm: Array = RobeGrid.mesh_map(mi)
		if not mm.is_empty():
			var mp: PackedVector3Array = mm[0]
			var rp: PackedVector3Array = mm[1]
			recs.resize(mp.size())
			for i in mp.size():
				blend[i] = mp[i].z
				if mp[i].z > 0.0:
					recs[i] = rs.embed_weights(mp[i], rp[i])
					n_emb += 1
	_rb_coat = [rec, cut, ea, eb, el, ix, recs, blend]
	if rs != null:
		_rb_map = RobeGrid.mesh_map(mi)[0]
	if rs != null and OS.get_cmdline_user_args().has("--robe-diag"):
		var ol: Array = []
		var us: Array = []
		var rws: Array = []
		var mp2: PackedVector3Array = RobeGrid.mesh_map(mi)[0]
		for i in recs.size():
			if recs[i] != null:
				ol.append(((recs[i] as Array)[2] as Vector3).length())
				us.append(mp2[i].x)
				rws.append(mp2[i].y)
		var big: Array = []
		for i in recs.size():
			if recs[i] != null and ((recs[i] as Array)[2] as Vector3).length() > 0.12:
				big.append(i)
		var labs: PackedByteArray = (mi.mesh.get_meta(&"robe_map") as Array)[1]
		for k in mini(big.size(), 14):
			var i: int = big[k * big.size() / mini(big.size(), 14)]
			print("WCR ROBE BIG off %.3f rest %s ang %.1f lab %d u %.2f row %.2f" % [((recs[i] as Array)[2] as Vector3).length(), cut[i],
				rad_to_deg(atan2(cut[i].x, cut[i].z - 0.0056)), labs[i], mp2[i].x, mp2[i].y])
		print("WCR ROBE BIG count %d" % big.size())
		print("WCR ROBE CUT webs dropped, faces split, copies: ", mi.mesh.get_meta(&"robe_cut", []))
		for gk in RobeGrid._grid_cache:
			var gd: Dictionary = RobeGrid._grid_cache[gk]
			var gl: PackedFloat32Array = gd["gl"]
			var gr: PackedFloat32Array = gd["gr"]
			var gline := "WCR ROBE EDGES split %.2f:" % float(gd["split"])
			for b2 in range(0, mini(gl.size(), int(float(gd["split"]) / 0.02) + 1), 2):
				gline += " %.2f %+.0f/%+.0f" % [b2 * 0.02, rad_to_deg(gl[b2]), rad_to_deg(gr[b2])]
			print(gline)
		ol.sort()
		us.sort()
		rws.sort()
		print("WCR ROBE DIAG offset p50 %.3f p90 %.3f p99 %.3f max %.3f | u %.2f..%.2f | row %.2f..%.2f | closed rows %d split %s" % [ol[ol.size() / 2],
			ol[int(ol.size() * 0.9)], ol[int(ol.size() * 0.99)], ol[-1], us[0], us[-1], rws[0], rws[-1], rs.closed_rows(), str(rs.get(&"_closed_rows"))])
		var gp: PackedVector3Array = rs.grid_points(false)
		for r in rs.rows():
			var line := "WCR ROBE GRID row %d:" % r
			for k in range(0, rs.cols(), 3):
				var p: Vector3 = gp[r * rs.cols() + k]
				line += " (%.2f %.2f %.2f)" % [p.x, p.y, p.z]
			print(line)
		# a rigid turn of every particle about the hips must turn the drawn coat rigidly: its edges keep their lengths
		var keep: PackedVector3Array = rs.model_x.duplicate()
		var q := Basis(Vector3(0.3, 1, 0.2).normalized(), 0.5)
		var o := skel.get_bone_global_rest(skel.find_bone("Hips")).origin
		for i in rs.model_x.size():
			rs.model_x[i] = o + q * (gp[i] - o)
		var worst := 0.0
		for e in el.size():
			var pa: Vector3 = rs.embed_fast(recs[ea[e]]) if recs[ea[e]] != null else o + q * (cut[ea[e]] - o)
			var pb: Vector3 = rs.embed_fast(recs[eb[e]]) if recs[eb[e]] != null else o + q * (cut[eb[e]] - o)
			if blend[ea[e]] < 1.0 or blend[eb[e]] < 1.0:
				continue
			worst = maxf(worst, absf(pa.distance_to(pb) / el[e] - 1.0))
		print("WCR ROBE DIAG rigid turn: worst edge change %.4f" % worst)
		rs.model_x = keep
	for m2: MeshInstance3D in rig.wclips.model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(m2.name)
		if nm.contains("LOD") or m2.skin == null:
			continue
		for part in 3:
			if nm.begins_with(["G_Thigh", "G_Shin", "G_Boot"][part]):
				_rb_legs.append([_mesh_rec(m2), 0 if nm.ends_with("L") else 1, part])
	print("WCR ROBE coat %d vertices, %d skirt edges, %d triangles, %s, %d leg garments" % [cut.size(), el.size(), ix.size() / 3,
		("robe sim (%d embedded)" % n_emb) if rs != null else "robe chains (round 8)", _rb_legs.size()])


## The coat as drawn this frame (skeleton space): skinned, on its cloth (the shader's twin), pushed out of the body.
func _robe_coat(g: Array[Transform3D]) -> PackedVector3Array:
	var pts := _skin(_rb_coat[0], g)
	_rb_hips = g[skel.find_bone("Hips")].origin
	var rs = rig.wclips.robe
	var recs: Array = _rb_coat[6]
	var blend: PackedFloat32Array = _rb_coat[7]
	if rs != null and not recs.is_empty():
		for i in pts.size():
			if blend[i] > 0.0:
				pts[i] = pts[i].lerp(rs.embed_fast(recs[i]), blend[i])
	var body := skel.get_node_or_null(^"ClothBody")
	if body != null and not OS.get_cmdline_user_args().has("--robe-nopush"):
		var ca: PackedVector4Array = body.cap_a
		var cb: PackedVector4Array = body.cap_b
		var pad: float = (skel.get_meta(&"cloth_push_pads", {}) as Dictionary).get("G_Coat", 0.004)
		# (a quick reject per capsule: most of the coat is nowhere near most of the body)
		var cc := PackedVector3Array()
		var cr := PackedFloat32Array()
		for c in ca.size():
			var a := Vector3(ca[c].x, ca[c].y, ca[c].z)
			var b := Vector3(cb[c].x, cb[c].y, cb[c].z)
			cc.append((a + b) * 0.5)
			var rr := a.distance_to(b) * 0.5 + ca[c].w + pad + absf(cb[c].w) + 0.035
			cr.append(rr * rr)
		var sub_a := PackedVector4Array()
		var sub_b := PackedVector4Array()
		for i in pts.size():
			var p := pts[i]
			sub_a.clear()
			sub_b.clear()
			for c in ca.size():
				if p.distance_squared_to(cc[c]) < cr[c]:
					sub_a.append(ca[c])
					sub_b.append(cb[c])
			if not sub_a.is_empty():
				var pw: float = RobeGrid.push_weight(_rb_map[i]) if rs != null and not _rb_map.is_empty() else 1.0
				# (the skirt leaves a limb along its normal when deep inside: here the outward horizontal from the hips' axis, the
				# shader's normal's stand-in)
				var on := rs != null
				var nr := Vector3(p.x - _rb_hips.x, 0.0, p.z - _rb_hips.z).normalized() if on else Vector3.ZERO
				pts[i] = p.lerp(ClothBody.push(p, pad, sub_a, sub_b, nr), pw)
	return pts


## (--robe-front) The fronts' edge columns this sample: per row, each column's angle round the hips (deg, + his left) and radius
## (cm), and the two edges' distance against the cut's.
func _robe_front_dump(g: Array[Transform3D]) -> void:
	var rs = rig.wclips.robe
	var gp: PackedVector3Array = rs.grid_points(true)
	var rp: PackedVector3Array = rs.grid_points(false)
	var hb := skel.find_bone("Hips")
	var hinv := (g[hb] * skel.get_bone_global_rest(hb).affine_inverse()).affine_inverse()
	var o := skel.get_bone_global_rest(hb).origin
	var c: int = rs.cols()
	var line := "WCR FRONT %s t=%.2f" % [_segs[_si][0], _st]
	for r in range(2, rs.rows()):
		line += " | r%d" % r
		for k in [0, 1, 2, c - 3, c - 2, c - 1]:
			var p: Vector3 = hinv * gp[r * c + k] - o
			line += " %+.0f/%.0f" % [rad_to_deg(atan2(p.x, p.z)), Vector2(p.x, p.z).length() * 100.0]
		line += " d %.1f>%.1f" % [rp[r * c].distance_to(rp[r * c + c - 1]) * 100.0, gp[r * c].distance_to(gp[r * c + c - 1]) * 100.0]
	print(line)


func _robe_sample() -> void:
	if _rb_coat.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	if rig.wclips.robe != null:
		rig.wclips.robe.sync()                    # (its step runs on the GPU: the particles as drawn this frame read back)
	var g: Array[Transform3D] = []
	g.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		g[i] = skel.get_bone_global_pose(i)
	var coat := _robe_coat(g)
	if OS.get_cmdline_user_args().has("--robe-front") and rig.wclips.robe != null:
		_robe_front_dump(g)
	var nm: String = _segs[_si][0]
	if not _rb.has(nm):
		var h := PackedInt32Array()
		h.resize(RB_HIST)
		_rb[nm] = {"n": 0, "hist": h, "max": 1.0, "max_at": "", "inside": 0, "inside_max": 0.0, "inside_cap": {}, "verts": 0,
			"vis_n": 0, "back": 0, "back_frames": 0, "back_worst": 0, "back_worst_t": 0.0, "back_leg": 0, "front_leg": 0,
			"front_peek": 0, "front_tot": 0, "ms": 0.0, "sim_us": 0, "sub": 0, "resets": 0}
	var rec: Dictionary = _rb[nm]
	rec["n"] += 1
	# stretch of the skirt as drawn against its cut
	var ea: PackedInt32Array = _rb_coat[2]
	var eb: PackedInt32Array = _rb_coat[3]
	var el: PackedFloat32Array = _rb_coat[4]
	var hist: PackedInt32Array = rec["hist"]
	var mpd: PackedVector3Array = PackedVector3Array()
	if OS.get_cmdline_user_args().has("--robe-diag") and rig.wclips.robe != null:
		mpd = RobeGrid.mesh_map(rig.wclips.model.find_child("G_Coat", true, false))[0]
		if not rec.has("where"):
			rec["where"] = {}
	for e in el.size():
		var r := coat[ea[e]].distance_to(coat[eb[e]]) / el[e]
		hist[clampi(int((r - 0.8) / 0.002), 0, RB_HIST - 1)] += 1
		if not mpd.is_empty() and r > 1.05:
			var m0 := mpd[ea[e]]
			var key := "row%d %s" % [int(m0.y), "edge" if (m0.x < 1.0 or m0.x > 22.0) else ("band" if m0.z < 1.0 else "in")]
			rec["where"][key] = int(rec["where"].get(key, 0)) + 1
		if r > rec["max"]:
			rec["max"] = r
			var mm := ""
			var rs0 = rig.wclips.robe
			if rs0 != null and (_rb_coat[6] as Array).size() > ea[e] and (_rb_coat[6] as Array)[ea[e]] != null:
				var mp0: PackedVector3Array = RobeGrid.mesh_map(rig.wclips.model.find_child("G_Coat", true, false))[0]
				mm = " u %.2f row %.2f b %.2f / u %.2f row %.2f" % [mp0[ea[e]].x, mp0[ea[e]].y, mp0[ea[e]].z, mp0[eb[e]].x, mp0[eb[e]].y]
			rec["max_at"] = "t=%.2f y %.2f%s" % [_st, (_rb_coat[1] as PackedVector3Array)[ea[e]].y, mm]
	rec["hist"] = hist
	# inside the body: every vertex of the coat as drawn against the body's own skin (the capsules' radii)
	var body := skel.get_node_or_null(^"ClothBody")
	if body != null:
		var ca: PackedVector4Array = body.cap_a
		var cb: PackedVector4Array = body.cap_b
		for p in coat:
			var d := ClothBody.depth(p, ca, cb)
			rec["verts"] += 1
			if d.x > 0.001:
				rec["inside"] += 1
				rec["inside_max"] = maxf(rec["inside_max"], d.x)
				var cn: String = body.call("cap_name", int(d.y))
				rec["inside_cap"][cn] = int(rec["inside_cap"].get(cn, 0)) + 1
	_rb_v += 1
	if _rb_v % _robe_vis == 0:
		_robe_vis_sample(g, coat, rec)
	var rs = rig.wclips.robe
	if rs != null and OS.get_cmdline_user_args().has("--robe-diag") and rec["n"] % 10 == 1:
		# how far each particle is from the cut carried by the hips, per row (cm), and the row's worst second difference (a kink)
		var hb := skel.find_bone("Hips")
		var hx := g[hb] * skel.get_bone_global_rest(hb).affine_inverse()
		var gp0: PackedVector3Array = rs.grid_points(true)
		var gr0: PackedVector3Array = rs.grid_points(false)
		var line := "WCR ROBE DEV %s t=%.2f" % [nm, _st]
		for r in rs.rows():
			var dmax := 0.0
			var kmax := 0.0
			for k in rs.cols():
				var i: int = r * rs.cols() + k
				dmax = maxf(dmax, gp0[i].distance_to(hx * gr0[i]))
				if k > 0 and k < rs.cols() - 1:
					var dd: Vector3 = (gp0[i - 1] + gp0[i + 1] - gp0[i] * 2.0) - (hx.basis * (gr0[i - 1] + gr0[i + 1] - gr0[i] * 2.0))
					kmax = maxf(kmax, dd.length())
			line += " | r%d %.1f/%.1f" % [r, dmax * 100.0, kmax * 100.0]
		print(line)
	if rs != null:
		var ge: Array = rs.edges()
		var gp: PackedVector3Array = rs.grid_points(true)
		var gmax := 1.0
		var gat := ""
		for e in (ge[2] as PackedFloat32Array).size():
			var ia: int = (ge[0] as PackedInt32Array)[e]
			var ib: int = (ge[1] as PackedInt32Array)[e]
			var gr := gp[ia].distance_to(gp[ib]) / (ge[2] as PackedFloat32Array)[e]
			if gr > gmax:
				gmax = gr
				gat = "r%d c%d - r%d c%d" % [ia / rs.cols(), ia % rs.cols(), ib / rs.cols(), ib % rs.cols()]
		if gmax > maxf(1.25, float(rec.get("dumped", 0.0)) + 0.1) and OS.get_cmdline_user_args().has("--robe-diag"):
			rec["dumped"] = gmax
			var cl: Array = rs.colliders()
			var sxi := skel.get_global_transform_interpolated()
			for k in [ -1, 0, 1, 2]:
				pass
			for part in gat.split(" - "):
				var rr := int(part.get_slice(" ", 0).substr(1))
				var cc := int(part.get_slice(" ", 1).substr(1))
				var i: int = rr * rs.cols() + cc
				var wp: Vector3 = sxi * gp[i]
				var near := ""
				for c in (cl[2] as PackedFloat32Array).size():
					var a2: Vector3 = (cl[0] as PackedVector3Array)[c]
					var b2: Vector3 = (cl[1] as PackedVector3Array)[c]
					var ab2 := b2 - a2
					var dd := wp.distance_to(a2 + ab2 * clampf((wp - a2).dot(ab2) / maxf(ab2.length_squared(), 1e-9), 0.0, 1.0)) - (cl[2] as PackedFloat32Array)[c]
					if dd < 0.08:
						near += "%s %.3f " % [skel.get_bone_name((cl[3] as PackedInt32Array)[c]), dd]
				print("WCR ROBE DUMP t=%.2f r%d c%d model %s rest %s | %s" % [_st, rr, cc, gp[i], rs.grid_points(false)[i], near])
				if rr >= 1:
					var iu: int = i - rs.cols()
					print("WCR ROBE DUMP   above r%d c%d model %s rest %s | d %.4f rest %.4f" % [rr - 1, cc, gp[iu], rs.grid_points(false)[iu],
						gp[i].distance_to(gp[iu]), rs.grid_points(false)[i].distance_to(rs.grid_points(false)[iu])])
		if gmax > float(rec.get("grid", 1.0)):
			rec["grid"] = gmax
			rec["grid_at"] = "%s t=%.2f" % [gat, _st]
		rec["sim_us"] = maxi(rec["sim_us"], rs.last_us)
		rec["solve_us"] = maxi(int(rec.get("solve_us", 0)), rs.rt_us)
		rec["main_sum"] = int(rec.get("main_sum", 0)) + rs.last_us
		rec["main_n"] = int(rec.get("main_n", 0)) + 1
		rec["wind"] = maxf(float(rec.get("wind", 0.0)), (rs.wind as Vector3).length())
		rec["sub"] = maxi(rec["sub"], rs.substeps_last)
		rec["resets"] = rs.reset_count
	rec["ms"] += float(Time.get_ticks_usec() - t0) / 1000.0


## The legs as the player's lens would see them past the coat: every 2nd leg vertex facing the lens, against a depth raster of
## the coat as drawn. From behind (four lenses) any leg vertex seen counts (the back leg must never show through or below the
## robe); from the front, only what shows with coat below it (through the split, not under the hem) counts as a peek.
func _robe_vis_sample(g: Array[Transform3D], coat: PackedVector3Array, rec: Dictionary) -> void:
	var hb := skel.find_bone("Hips")
	var hq := g[hb].basis.get_rotation_quaternion() * skel.get_bone_global_rest(hb).basis.get_rotation_quaternion().inverse()
	var fw := hq * Vector3(0, 0, 1)
	fw.y = 0.0
	fw = fw.normalized() if fw.length() > 0.01 else Vector3(0, 0, 1)
	var hips := g[hb].origin
	var ground := minf(g[skel.find_bone("LeftToes")].origin.y, g[skel.find_bone("RightToes")].origin.y) - 0.03
	# which leg trails: its ball further back along his facing
	var zl := (g[skel.find_bone("LeftToes")].origin - hips).dot(fw)
	var zr := (g[skel.find_bone("RightToes")].origin - hips).dot(fw)
	var back_side := 0 if zl < zr else 1
	var legs: Array = []                         # [point, outward, side, part]
	var axis := {0: ["UpperLeg", "LowerLeg"], 1: ["LowerLeg", "Foot"], 2: ["Foot", "Toes"]}
	for m: Array in _rb_legs:
		var side: int = m[1]
		var part: int = m[2]
		var sn := "Left" if side == 0 else "Right"
		var a := g[skel.find_bone(sn + String(axis[part][0]))].origin
		var b := g[skel.find_bone(sn + String(axis[part][1]))].origin
		var pts := _skin(m[0], g)
		for i in range(0, pts.size(), 2):
			var p := pts[i]
			if p.y < ground + 0.005:
				continue
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
			legs.append([p, (p - (a + ab * t)).normalized(), side, part])
	var tris: PackedInt32Array = _rb_coat[5]
	rec["vis_n"] += 1
	var back_frame := 0
	for cam_def: Array in RB_CAMS:
		var yaw := deg_to_rad(float(cam_def[1]))
		var dir := Basis(Vector3.UP, yaw) * (-fw)          # from him toward the lens
		var target := Vector3(hips.x, hips.y - 0.15, hips.z)
		var cam_p := Vector3(hips.x, hips.y - 0.95 + float(cam_def[2]), hips.z) + dir * float(cam_def[3])
		var f := (target - cam_p).normalized()
		var rgt := f.cross(Vector3.UP).normalized()
		var up := rgt.cross(f)
		var sc := cam_p.distance_to(target) / RB_PX
		var depth := PackedFloat32Array()
		depth.resize(RB_W * RB_H)
		depth.fill(INF)
		var px := PackedVector3Array()
		px.resize(coat.size())
		for i in coat.size():
			var d := coat[i] - cam_p
			var z := d.dot(f)
			px[i] = Vector3(d.dot(rgt) / z * sc + RB_W * 0.5, -d.dot(up) / z * sc + RB_H * 0.5, z)
		for t in range(0, tris.size(), 3):
			var p0 := px[tris[t]]
			var p1 := px[tris[t + 1]]
			var p2 := px[tris[t + 2]]
			var x0 := maxi(int(ceil(minf(p0.x, minf(p1.x, p2.x)) - 0.5)), 0)
			var x1 := mini(int(floor(maxf(p0.x, maxf(p1.x, p2.x)) - 0.5)), RB_W - 1)
			var y0 := maxi(int(ceil(minf(p0.y, minf(p1.y, p2.y)) - 0.5)), 0)
			var y1 := mini(int(floor(maxf(p0.y, maxf(p1.y, p2.y)) - 0.5)), RB_H - 1)
			if x0 > x1 or y0 > y1:
				continue
			var area := (p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y)
			if absf(area) < 1e-9:
				continue
			var ia := 1.0 / area
			for yy in range(y0, y1 + 1):
				var cy := yy + 0.5
				for xx in range(x0, x1 + 1):
					var cx := xx + 0.5
					var w0 := ((p1.x - cx) * (p2.y - cy) - (p2.x - cx) * (p1.y - cy)) * ia
					var w1 := ((p2.x - cx) * (p0.y - cy) - (p0.x - cx) * (p2.y - cy)) * ia
					var w2 := 1.0 - w0 - w1
					if w0 < -0.001 or w1 < -0.001 or w2 < -0.001:
						continue
					var z := w0 * p0.z + w1 * p1.z + w2 * p2.z
					var k := yy * RB_W + xx
					if z < depth[k]:
						depth[k] = z
		var seen := 0
		var seen_back := 0
		var front_ok := 0
		for L: Array in legs:
			var p: Vector3 = L[0]
			var d := p - cam_p
			var z := d.dot(f)
			if (L[1] as Vector3).dot(-d) <= 0.0:
				continue                                # the far side of the leg (it hides itself)
			var xx := int(d.dot(rgt) / z * sc + RB_W * 0.5)
			var yy := int(-d.dot(up) / z * sc + RB_H * 0.5)
			if xx < 0 or yy < 0 or xx >= RB_W or yy >= RB_H:
				continue
			var vis := depth[yy * RB_W + xx] > z + 0.015
			if cam_def[0] == "front":
				# through the split: coat below it on screen (under the hem the boots are meant to show)
				var cov := false
				for dy in range(1, 12):
					var y2 := yy + dy
					if y2 < RB_H and depth[y2 * RB_W + xx] < INF:
						cov = true
				if not cov:
					continue
				front_ok += 1
				if vis:
					seen += 1
			elif vis:
				seen += 1
				if int(L[2]) == back_side:
					seen_back += 1
		if cam_def[0] == "front":
			rec["front_peek"] += seen
			rec["front_tot"] += front_ok
		else:
			rec["back"] += seen
			rec["back_leg"] += seen_back
			rec["front_leg"] += seen - seen_back
			back_frame += seen
	if back_frame > 0:
		rec["back_frames"] += 1
		if back_frame > rec["back_worst"]:
			rec["back_worst"] = back_frame
			rec["back_worst_t"] = _st


func _robe_report() -> void:
	var nm: String = _segs[_si][0]
	if not _rb.has(nm):
		return
	var rec: Dictionary = _rb[nm]
	var hist: PackedInt32Array = rec["hist"]
	var n := 0
	for c in hist:
		n += c
	var acc := 0
	var p99 := 1.0
	var p999 := 1.0
	var o3 := 0
	var o5 := 0
	for i in RB_HIST:
		var r := 0.8 + (i + 0.5) * 0.002
		if acc < n * 0.99 and acc + hist[i] >= n * 0.99:
			p99 = r
		if acc < n * 0.999 and acc + hist[i] >= n * 0.999:
			p999 = r
		if r > 1.03:
			o3 += hist[i]
		if r > 1.05:
			o5 += hist[i]
		acc += hist[i]
	var caps: Dictionary = rec["inside_cap"]
	var ks := caps.keys()
	ks.sort_custom(func(a, b) -> bool: return int(caps[a]) > int(caps[b]))
	var top := ""
	for i in mini(3, ks.size()):
		top += "%s:%d " % [ks[i], caps[ks[i]]]
	print("WCR ROBE %3d Hz %-13s %s n %d | stretch max %+.1f%% (%s) p99 %+.1f%% p99.9 %+.1f%% >3%% %.2f%% >5%% %.2f%% | inside %d of %d max %.1f mm (%s) | back seen %d samples in %d/%d frames (back leg %d, front leg %d) worst %d at t=%.2f | front peek %.2f%% | wind %.1f | grid max %+.1f%% (%s) | sim main %d us (mean %d) solve %d us %d sub resets %d | %.0f ms/sample" % [
		_rates[_pass], nm, _wx if _wx != "" else "clear", rec["n"], (rec["max"] - 1.0) * 100.0, rec["max_at"], (p99 - 1.0) * 100.0, (p999 - 1.0) * 100.0,
		100.0 * o3 / maxf(n, 1), 100.0 * o5 / maxf(n, 1), rec["inside"], rec["verts"], rec["inside_max"] * 1000.0, top.strip_edges(),
		rec["back"], rec["back_frames"], rec["vis_n"], rec["back_leg"], rec["front_leg"], rec["back_worst"], rec["back_worst_t"],
		100.0 * rec["front_peek"] / maxf(rec["front_tot"], 1), float(rec.get("wind", 0.0)), (float(rec.get("grid", 1.0)) - 1.0) * 100.0, rec.get("grid_at", ""), rec["sim_us"], int(rec.get("main_sum", 0)) / maxi(int(rec.get("main_n", 1)), 1), rec.get("solve_us", 0), rec["sub"], rec["resets"], rec["ms"] / maxf(rec["n"], 1)])
	if rec.has("where"):
		var wk: Array = (rec["where"] as Dictionary).keys()
		wk.sort_custom(func(x, y) -> bool: return int(rec["where"][x]) > int(rec["where"][y]))
		var line := "WCR ROBE WHERE %s:" % nm
		for k in mini(12, wk.size()):
			line += " %s=%d" % [wk[k], rec["where"][wk[k]]]
		print(line)
	if not _rb_tot.has("n"):
		_rb_tot = {"n": 0, "max": 1.0, "max_seg": "", "o3": 0, "o5": 0, "edges": 0, "inside": 0, "verts": 0, "inside_max": 0.0, "back": 0,
			"back_frames": 0, "vis_n": 0, "peek": 0, "peek_tot": 0, "p999": 1.0, "p999_seg": ""}
	var t := _rb_tot
	t["n"] += rec["n"]
	if rec["max"] > t["max"]:
		t["max"] = rec["max"]
		t["max_seg"] = nm
	if p999 > t["p999"]:
		t["p999"] = p999
		t["p999_seg"] = nm
	t["o3"] += o3
	t["o5"] += o5
	t["edges"] += n
	t["inside"] += rec["inside"]
	t["verts"] += rec["verts"]
	t["inside_max"] = maxf(t["inside_max"], rec["inside_max"])
	t["back"] += rec["back"]
	t["back_frames"] += rec["back_frames"]
	t["vis_n"] += rec["vis_n"]
	t["peek"] += rec["front_peek"]
	t["peek_tot"] += rec["front_tot"]
	_rb.erase(nm)


func _robe_total() -> void:
	print("WCR ROBE COST main thread %.1f us a frame, render thread %.1f us a frame, CPU %.1f us a frame (%d frames)" % [float(_rb_main) / maxi(_rb_frames, 1),
		float(_rb_rt) / maxi(_rb_frames, 1), float(_rb_main + _rb_rt) / maxi(_rb_frames, 1), _rb_frames])
	_rb_main = 0
	_rb_rt = 0
	_rb_frames = 0
	var t := _rb_tot
	if not t.has("n"):
		return
	print("WCR ROBE TOTAL %3d Hz %s samples %d | stretch max %+.1f%% (%s) worst p99.9 %+.1f%% (%s) >3%% %.2f%% >5%% %.2f%% | inside %d of %d (max %.1f mm) | back seen %d samples in %d of %d frames | front peek %.2f%%" % [
		_rates[_pass], _wx if _wx != "" else "clear", t["n"], (t["max"] - 1.0) * 100.0, t["max_seg"], (t["p999"] - 1.0) * 100.0, t["p999_seg"],
		100.0 * t["o3"] / maxf(t["edges"], 1), 100.0 * t["o5"] / maxf(t["edges"], 1), t["inside"], t["verts"], t["inside_max"] * 1000.0,
		t["back"], t["back_frames"], t["vis_n"], 100.0 * t["peek"] / maxf(t["peek_tot"], 1)])
	_rb_tot = {}
