extends Node3D
## The horse and its rider are drawn as one body at the same moment every rendered frame. A real Player
## rides a palfrey over a flat floor at walk, trot and gallop; for display/physics rates 120/60, 144/60
## and 60/60 each RENDERED frame logs the horse's interpolated root, the saddle as its skeleton draws it and the
## rider's seat (his rig's own pelvis point), and asserts:
##   (a) the pair's own motion on the horse's root (the gait's bounce, the back's sink) is continuous: no frame-to-frame
##       step beyond the gait's own speed, and no tick-rate stutter (the second difference stays small)
##   (b) the pelvis never sinks below the saddle surface (the barrel)
##   (c) the horse root and the rider both move on every rendered frame (no duplicated frames)
##   (d) the rider is BOUND to the saddle (Luke, 2 Dec: "why does the horse and player not move at once, as a uniform
##       object"): his seat (the rig's origin) keeps one place and one facing in the saddle's own frame, as the saddle is
##       drawn that frame (the barrel bone carries the saddle whole), at the walk, trot and gallop and, at 144/60, through
##       a hard turn, a hard stop, two leaps and a ride up and down a 12 degree slope
##   (e) getting down and getting on again (the animated climb, on the slope, where the saddle is tilted) moves and turns
##       the drawn rider without a step: where the horse lets go of him and where it takes him up again
##   godot --headless --path . res://zz/ride_sync_test.tscn
##   godot --headless --fixed-fps 144 --path . res://zz/ride_sync_test.tscn -- --only=144     (the bind's numbers, every
##       frame 1/144 s whatever the machine does; RIDE_BIND lines)

const HorseScript := preload("res://core/world/mount/horse.gd")
const WORLD := 1
const CONFIGS := [[120, 60], [144, 60], [60, 60]]
const GAITS := [["walk", 0.5, false], ["trot", 1.0, false], ["gallop", 1.0, true]]
const SETTLE := 2.0
const SPAN := 2.0
const MAX_REL_SPEED := 3.5          ## m/s: the bound pair's own motion on the horse's root (the gallop's bound and sink read 2.5)
const CLIMB_SPEED := 12.0           ## m/s: the most the drawn rider may move through the climb down and up (the swing down peaks at 7.9; a step of the slope's tilt in one frame is 45)
const CLIMB_TURN := 300.0           ## degrees/s, the same (laid to the saddle's tilt he turns 80; let go or taken up with a step, the slope's 12 degrees in a frame: 1,700)
const BIND_MAX := 0.003             ## m: how far the rider's seat may wander in the saddle's frame over a phase (peak to peak): bound, it does not
const BIND_TURN := 0.5              ## degrees: the most the rider's frame may turn against the saddle's
## the 144/60 extras: [label, settle s, [[seconds, heading deg (0 = -z, + left), stick, sprint, leap], ...]] (the settle rides
## the first step's wish at a gallop; "slope" starts at the foot of the ramp)
const EXTRAS := [
	["turn", 2.0, [[1.5, 90.0, 1.0, true, false], [2.5, 180.0, 1.0, true, false]]],
	["stop", 2.0, [[3.0, 0.0, 0.0, false, false]]],
	["jump", 2.0, [[0.3, 0.0, 1.0, true, false], [1.3, 0.0, 1.0, true, true], [1.4, 0.0, 1.0, true, true]]],
	["slope", 1.5, [[8.0, 0.0, 1.0, false, false]]],
]
const SLOPE_X := 100.0
const MAX_ACCEL := 200.0            ## m/s^2: change of the pair's velocity on the horse's root between consecutive frames (a 3 Hz bounce of 7 cm is ~25). The gaits read 30-65 at 144/60 since the back's sink is followed, not taken in a frame (2 Dec; bound to the old back the trot read 370, the gallop 510)

var bad := 0
var p: Player
var horse: Node3D
var _log: Array = []
var _recording := false
var _only := 0                      ## --only=144: that display rate alone (with --fixed-fps 144: the bind measured on exact frames)


func _ready() -> void:
	Travel._busy = true
	process_priority = 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = int(a.trim_prefix("--only="))
	_floor()
	_run.call_deferred()


func _floor() -> void:
	_box(Vector3(0, -0.5, -500), Vector3(400, 1.0, 1200), 0.0)
	# the slope, off to the side: 12 degrees up to a 3 m flat, and down again (tops meet, no step)
	var th := deg_to_rad(12.0)
	var run := 3.0 / tan(th)
	var ln := 3.0 / sin(th)
	_box(Vector3(SLOPE_X, 1.5, -97.0), Vector3(30, 3.0, 14.0), 0.0)
	_box(Vector3(SLOPE_X, 1.5 - 0.2 * cos(th), -90.0 + run * 0.5 - 0.2 * sin(th)), Vector3(30, 0.4, ln), th)
	_box(Vector3(SLOPE_X, 1.5 - 0.2 * cos(th), -104.0 - run * 0.5 + 0.2 * sin(th)), Vector3(30, 0.4, ln), -th)


func _box(pos: Vector3, size: Vector3, tilt: float) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = WORLD
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	b.transform = Transform3D(Basis(Vector3.RIGHT, tilt), pos)


func _spawn(breed: String) -> void:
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
	pl.position = Vector3(0, 0.05, 2)
	add_child(pl)
	p = pl as Player
	horse = HorseScript.new()
	horse.breed = breed
	add_child(horse)
	horse.global_position = Vector3(0, 0.0, 0)


func _clear() -> void:
	if is_instance_valid(horse):
		horse.queue_free()
	if is_instance_valid(p):
		p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	for cfg: Array in CONFIGS:
		if _only > 0 and int(cfg[0]) != _only:
			continue
		Engine.max_fps = int(cfg[0])
		Engine.physics_ticks_per_second = int(cfg[1])
		await _spawn("palfrey")
		await get_tree().create_timer(0.5).timeout
		horse.mount(p)
		await get_tree().create_timer(1.6).timeout
		for g: Array in GAITS:
			var fwd := Vector3(0, 0, -1)
			p.debug_drive(fwd * float(g[1]), bool(g[2]))
			await get_tree().create_timer(SETTLE).timeout
			_log.clear()
			_recording = true
			await get_tree().create_timer(SPAN).timeout
			_recording = false
			_check("%d/%d %s" % [cfg[0], cfg[1], g[0]], _log.duplicate())
			if horse.global_position.z < -380.0:
				_set_down(Vector3.ZERO)
		if int(cfg[0]) == 144:
			for x: Array in EXTRAS:
				await _extra("%d/%d %s" % [cfg[0], cfg[1], x[0]], x)
			await _climb("%d/%d climb" % [cfg[0], cfg[1]])
		p.debug_drive(Vector3.ZERO)
		await _clear()
	print("ride_sync_test: ", "FAIL %d" % bad if bad > 0 else "PASS")
	get_tree().quit(1 if bad > 0 else 0)


## The horse (and its rider) set down at `at`, facing -z, at a stand.
func _set_down(at: Vector3) -> void:
	horse.global_position = at
	horse.face(0.0)
	horse.reset_physics_interpolation()


## One of the 144/60 extras: from a stand at the start, a gallop (the slope: a trot) for the settle, then its steps, recorded.
func _extra(label: String, x: Array) -> void:
	p.debug_drive(Vector3.ZERO)
	await get_tree().create_timer(1.6).timeout                        # down to a stand
	_set_down(Vector3(SLOPE_X, 0.0, -50.0) if String(x[0]) == "slope" else Vector3.ZERO)
	var steps: Array = x[2]
	p.debug_drive(Vector3(0, 0, -1), String(x[0]) != "slope")
	await get_tree().create_timer(float(x[1])).timeout
	_log.clear()
	_recording = true
	for st: Array in steps:
		var h := deg_to_rad(float(st[1]))
		p.debug_drive(Vector3(-sin(h), 0.0, -cos(h)) * float(st[2]), bool(st[3]))
		if bool(st[4]):
			horse.try_jump()
		await get_tree().create_timer(float(st[0])).timeout
	_recording = false
	_bind(label, _log.duplicate())


## (e) On the slope, at a stand: down by the animated climb, a moment on foot, up again. The drawn rider's biggest move and
## turn in one frame, over the whole of it.
func _climb(label: String) -> void:
	p.debug_drive(Vector3.ZERO)
	await get_tree().create_timer(1.6).timeout
	_set_down(Vector3(SLOPE_X, 1.5, -83.0))                             # on the rise: the saddle is tilted with the ground
	await get_tree().create_timer(1.5).timeout
	_log.clear()
	_recording = true
	horse.dismount(true)
	await get_tree().create_timer(1.8).timeout
	_ok(p.riding == null, "%s: the rider did not get down" % label)
	_ok(_lean_deg() < 0.5, "%s: down by the climb, the rider is left leaning %.1f degrees" % [label, _lean_deg()])
	horse.mount(p)
	await get_tree().create_timer(2.0).timeout
	_recording = false
	_ok(_lean_deg() > 8.0, "%s: seated on the slope the rider is not laid to the saddle (%.1f degrees off upright)" % [label, _lean_deg()])
	horse.dismount()                                                    # at once (a hollowing, a lift), out of the tilted saddle
	await get_tree().create_timer(0.2).timeout
	_ok(_lean_deg() < 0.5, "%s: put down at once, the rider is left leaning %.1f degrees" % [label, _lean_deg()])
	var step := 0.0
	var turn := 0.0
	for i in range(1, _log.size()):
		var a: Transform3D = (_log[i - 1] as Dictionary).vis
		var b: Transform3D = (_log[i] as Dictionary).vis
		var dt := maxf(float((_log[i] as Dictionary).dt), 1e-4)
		step = maxf(step, a.origin.distance_to(b.origin) / dt)
		turn = maxf(turn, rad_to_deg((a.basis.orthonormalized().inverse() * b.basis.orthonormalized()).get_rotation_quaternion().get_angle()) / dt)
	print("RIDE_CLIMB %-12s frames %4d  down and up again on the slope: the drawn rider's top speed %.2f m/s, top turn %.0f deg/s" % [label, _log.size(), step, turn])
	_ok(step <= CLIMB_SPEED, "%s: the rider jumps getting down or on (%.1f m/s between two frames)" % [label, step])
	_ok(turn <= CLIMB_TURN, "%s: the rider snaps round getting down or on (%.0f degrees/s between two frames)" % [label, turn])


## How far the rider's body is off upright (degrees). On foot only his heading is ever set: the horse must hand him back upright.
func _lean_deg() -> float:
	return rad_to_deg((p.get_node("Visual") as Node3D).global_basis.y.normalized().angle_to(Vector3.UP))


## Where the saddle is DRAWN this frame, as a frame that is the horse rig's own while the horse stands: the barrel bone
## carries the saddle whole (tools/blender/horse_build.py weighs the tack to it alone), so the saddle goes where it goes.
func _saddle(hrig: Node3D) -> Transform3D:
	var sk: Skeleton3D = hrig.get("skel")
	var b := sk.find_bone("barrel")
	var in_rig := hrig.global_transform.affine_inverse() * sk.global_transform
	return sk.global_transform * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse() * in_rig.affine_inverse()


func _process(_dt: float) -> void:
	if not _recording or not is_instance_valid(horse) or not is_instance_valid(p):
		return
	var rig := p.get_node("Visual") as CharacterRig
	var hrig: Node3D = horse.get("_rig")
	var xf := hrig.global_transform
	# his seat: the rig's own pelvis point (H_PELVIS up its own axis, at its scale), which the horse sets on the saddle. (The
	# drawn Hips bone moves about it with the seat clips: printed by _bind, not judged here.)
	var pel := rig.global_transform * Vector3(0.0, CharacterRig.H_PELVIS, 0.0)
	var sad := _saddle(hrig).affine_inverse()
	_log.append({
		"dt": get_process_delta_time(), "root": xf.origin, "pel": pel, "rel": xf.affine_inverse() * pel,
		"pel_y_rel": (sad * pel).y - float(horse.get("_d").seat), "dy": float(hrig.get("last_dy")),      # (over the seat's top, in the saddle's frame)
		# where he is DRAWN: on the physics interpolation (the Player's child, climbing) its interpolated transform; off it (bound) its own
		"vis": rig.get_global_transform_interpolated() if rig.is_physics_interpolated_and_enabled() else rig.global_transform,
		# both face -Z: the rider must face where the horse faces (a sign slip once sat the rider facing the tail)
		"face": (-rig.global_basis.z).normalized().dot((-xf.basis.z).normalized()),
		# the bind: the rider's seat (the rig's origin) and his drawn pelvis in the saddle's frame, and the turn between the two frames
		"seat": sad * rig.global_position,
		"sad_rel": (sad * xf).affine_inverse() * Vector3(0.0, float(horse.get("_d").seat), 0.0),      # the saddle's top on the horse's root
		"pel_s": sad * _hips(rig, pel),
		"turn": (sad.basis.orthonormalized() * rig.global_basis.orthonormalized()).get_rotation_quaternion().get_angle(),
	})


## The wanderer's drawn hips (the clip model's own Hips bone); `fallback` on the procedural body.
func _hips(rig: CharacterRig, fallback: Vector3) -> Vector3:
	var wc: Variant = rig.wclips
	if wc == null or not bool(wc.active) or int(wc._b_hips) < 0:
		return fallback
	var sk: Skeleton3D = wc.skel
	return sk.global_transform * sk.get_bone_global_pose(int(wc._b_hips)).origin


## (d) the bind: over a phase the seat's place in the saddle's frame is one place (peak to peak under BIND_MAX) and the
## rider's frame turns with the saddle's. Prints the numbers; the drawn pelvis's own wander (the seat clips move the hips)
## is printed beside it, not asserted.
func _bind(label: String, log: Array) -> void:
	if log.size() < 2:
		return
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var plo := Vector3.INF
	var phi := -Vector3.INF
	var step := 0.0
	var turn := 0.0
	var own_v := 0.0                    # the rider's seat on the horse's root (bound: the saddle's own motion, the gait's bounce, the back's sink, the leap)
	var own_j := 0.0
	var sad_v := 0.0                    # the saddle itself on the horse's root
	var sad_j := 0.0
	for i in log.size():
		var e: Dictionary = log[i]
		lo = lo.min(e.seat)
		hi = hi.max(e.seat)
		plo = plo.min(e.pel_s)
		phi = phi.max(e.pel_s)
		turn = maxf(turn, rad_to_deg(float(e.turn)))
		if i > 0:
			var a: Dictionary = log[i - 1]
			step = maxf(step, ((e.seat as Vector3) - (a.seat as Vector3)).length())
			var d1: Vector3 = (e.rel as Vector3) - (a.rel as Vector3)
			var s1: Vector3 = (e.sad_rel as Vector3) - (a.sad_rel as Vector3)
			own_v = maxf(own_v, d1.length() / maxf(float(e.dt), 1e-4))
			sad_v = maxf(sad_v, s1.length() / maxf(float(e.dt), 1e-4))
			if i > 1:
				var z: Dictionary = log[i - 2]
				own_j = maxf(own_j, (d1 - ((a.rel as Vector3) - (z.rel as Vector3))).length())
				sad_j = maxf(sad_j, (s1 - ((a.sad_rel as Vector3) - (z.sad_rel as Vector3))).length())
	var pp := hi - lo
	var ppp := phi - plo
	print("RIDE_BIND %-13s frames %4d  seat wanders (peak to peak, cm) side %.2f up %.2f fore-aft %.2f  biggest one-frame move %.2f cm  turn against the saddle %.2f deg  |  drawn pelvis %.2f %.2f %.2f cm  |  on the horse's root, top speed and biggest one-frame jolt: the saddle %.2f m/s %.2f cm, the rider's seat %.2f m/s %.2f cm" % [
		label, log.size(), pp.x * 100.0, pp.y * 100.0, pp.z * 100.0, step * 100.0, turn, ppp.x * 100.0, ppp.y * 100.0, ppp.z * 100.0, sad_v, sad_j * 100.0, own_v, own_j * 100.0])
	_ok(pp.length() <= BIND_MAX, "%s: the rider's seat wanders %.1f cm against the saddle (not bound to it)" % [label, pp.length() * 100.0])
	_ok(turn <= BIND_TURN, "%s: the rider turns %.1f degrees against the saddle" % [label, turn])


func _check(label: String, log: Array) -> void:
	_bind(label, log)
	var n := log.size()
	var max_step := 0.0
	var max_jerk := 0.0
	var min_y := 1e9
	var dup_root := 0
	var dup_rider := 0
	var prev_v := Vector3.ZERO
	# the suite runs 8 games at once: a frame the OS starved (well over the frame's own time) measures the
	# machine, not the ride. Those and the frame after them are left out of the stutter measure, and counted.
	var dts: Array[float] = []
	for e: Dictionary in log:
		dts.append(float(e.dt))
	var sorted_dt := dts.duplicate()
	sorted_dt.sort()
	var dt_med: float = sorted_dt[sorted_dt.size() / 2] if not sorted_dt.is_empty() else 0.0
	var starved := 0
	var jerks: Array[float] = []
	for i in range(1, n):
		var a: Dictionary = log[i - 1]
		var b: Dictionary = log[i]
		var step: Vector3 = (b.rel as Vector3) - (a.rel as Vector3)
		var rate := step.length() / maxf(float(b.dt), 1e-4)
		max_step = maxf(max_step, rate)
		var v := step / maxf(float(b.dt), 1e-4)
		var long_frame := float(b.dt) > dt_med * 1.8 or float(a.dt) > dt_med * 1.8
		if long_frame:
			starved += 1
		if i > 1 and not long_frame:
			var j := (v - prev_v).length() / maxf(float(b.dt), 1e-4)
			max_jerk = maxf(max_jerk, j)
			jerks.append(j)
		prev_v = v
		if (b.root as Vector3).distance_to(a.root as Vector3) < 1e-5:
			dup_root += 1
		if (b.pel as Vector3).distance_to(a.pel as Vector3) < 1e-5:
			dup_rider += 1
		min_y = minf(min_y, float(b.pel_y_rel))
	if OS.get_environment("RIDE_DUMP") == label:
		for i in mini(n, 60):
			var e: Dictionary = log[i]
			print("  f%d dt %.4f rel_y %.4f dy %.4f" % [i, e.dt, (e.rel as Vector3).y, e.dy])
	# a tick-rate stutter repeats every tick (30+ times a gallop); one frame the suite's other games jostled is the machine
	# (21 Nov: 873 then 201 with no ride code changed, 40 starved frames): the stutter measure is the 98th percentile
	jerks.sort()
	var p98: float = jerks[int(0.98 * float(jerks.size() - 1))] if not jerks.is_empty() else 0.0
	var seat_pel := -float(HorseScript.SINK) + 0.02
	print("RIDE %-12s frames %d  max rel speed %.2f m/s  max accel %.0f m/s2 (p98 %.0f)  min pelvis-saddle %.1f cm  dup root %d rider %d  starved frames %d" % [
		label, n, max_step, max_jerk, p98, min_y * 100.0, dup_root, dup_rider, starved])
	_ok(starved <= n / 4, "%s: %d of %d frames were starved (the run measured the machine)" % [label, starved, n])
	_ok(n >= int(SPAN * 40.0), "%s: only %d rendered frames" % [label, n])
	_ok(max_step <= MAX_REL_SPEED, "%s: the pair moves on the horse's root at %.2f m/s" % [label, max_step])
	_ok(p98 <= MAX_ACCEL, "%s: the pair stutters on the horse's root (%.0f m/s2, 98th percentile)" % [label, p98])
	_ok(min_y >= seat_pel - 0.06, "%s: the pelvis sank %.1f cm below the saddle" % [label, min_y * 100.0])
	var min_face := 1.0
	for e: Dictionary in log:
		min_face = minf(min_face, float(e.face))
	_ok(min_face > 0.95, "%s: the rider does not face the horse's way (dot %.2f)" % [label, min_face])
	_ok(dup_root == 0, "%s: %d rendered frames did not move the horse" % [label, dup_root])
	_ok(dup_rider == 0, "%s: %d rendered frames did not move the rider" % [label, dup_rider])


func _ok(c: bool, msg: String) -> void:
	if not c:
		bad += 1
		print("FAIL ", msg)
