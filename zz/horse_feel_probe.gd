extends Node3D
## Numbers for the horse's feel: a scripted ride (real Horse under a real Player) over a studio course, sampled every
## RENDERED frame at a fixed 144 fps with 60 Hz physics (the worst case for stepping), and measured:
##   slide   a planted hoof's horizontal speed over the ground (m/s; 0 is a still hoof) per phase
##   sink    how far the fetlock height above the ground under it varies (std, cm) while planted: floating or sinking
##   hoofpop the biggest one-frame jump of a hoof beyond its smooth motion (cm)
##   rider   the pelvis against the barrel bone, in the horse's frame: std (cm) and biggest one-frame jump (cm)
##   cam     camera height: the part that is not the trend (peak of the 0.4 s high-pass, cm); biggest frame jerk
##   pitch   the body's pitch range (deg): how well the horse follows a slope
##   yaw     the horse's yaw rate: biggest one-frame change of it (deg/s per frame): a snap
##   body    the barrel (the saddle's bone) in the world: its biggest one-frame vertical move and the biggest change of that move
##           (the jolt, cm), and `beats`, how many times a stride it rises (walk 4 small, trot 2, canter and gallop 1)
##   ground  the root against the ground under it: how far below (sink) and above (float) it gets (cm; half a ledge's height as
##           the horse stands across its edge is no fault), the deepest any hoof's sole goes into the ground at any time
##           (hoof_in: a swinging hoof cutting a ledge's corner too) and how far a hoof in the middle of its stance is drawn
##           under the ground and over it (stand_in, stand_over)
##   godot --headless --fixed-fps 144 --path . res://zz/horse_feel_probe.tscn -- [--mode=straight|turns|course|dismount|gaits|ledge] [--breed=palfrey] [--shift=m]
## (--shift: the start set back by so many metres. A hop's push-off or a wall's stop throws whichever hoof is planting just then:
## one run's biggest hoof pop there is one draw; compare over a few shifts.)
## --mode=gaits: walk, trot, a held canter and the gallop on the flat, with the body's height through the stride (HCURVE lines).
## --mode=ledge: a leap landed just short of a 54 cm ledge, a walk and a trot onto it, a 30 cm step and a 15 cm kerb up and down,
## and a 12 degree rise at a trot and a gallop (each on its own lane; LANES).
## Prints "HFEEL ..." lines and "HFEEL done". Never writes the save.

const HorseScript := preload("res://core/world/mount/horse.gd")
const WORLD := 1
const FPS := 144.0

var mode := "straight"
var breed := "palfrey"
var shift := 0.0                         ## --shift=m: the ride starts this far back, so a hop or a stop finds the stride at another point
var p: Player
var horse: Node3D
var cam: Camera3D
var t := 0.0
var started := false
var mounted := false
var dismounted := false
var end_t := 20.0
var heading := 0.0                       ## the wish's heading (rad, 0 = -z, + left)
var _ph := ""                            ## the phase label now
var _hold := 0.0                         ## > 0: the horse's speed is held to this (the canter has no stick of its own)
var _lane := -1                          ## --mode=ledge: the lane being ridden
var _lane_t := 0.0
var _leapt := false
## --mode=ledge: [label, stick, sprint, seconds, the z to leap at (-INF: never), the rise met at z -40 (m; 0: the 12 degree ramp), the z it starts from]
const LANES := [["leap_ledge54", 1.0, true, 6.5, -29.4, 0.54, 0.0], ["walk_ledge54", 0.5, false, 16.0, -INF, 0.54, -28.0], ["trot_ledge54", 1.0, false, 9.0, -INF, 0.54, 0.0],
	["walk_step30", 0.5, false, 16.0, -INF, 0.3, -28.0], ["trot_kerb15", 1.0, false, 9.0, -INF, 0.15, 0.0], ["gallop_kerb15", 1.0, true, 6.5, -INF, 0.15, 0.0],
	["trot_slope12", 1.0, false, 10.0, -INF, 0.0, 0.0], ["gallop_slope12", 1.0, true, 7.0, -INF, 0.0, 0.0]]
const LANE_W := 9.0
var _phases := {}                        ## label -> array of sample dictionaries


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.trim_prefix("--mode=")
		elif a.begins_with("--breed="):
			breed = a.trim_prefix("--breed=")
		elif a.begins_with("--shift="):
			shift = float(a.trim_prefix("--shift="))
	Travel._busy = true
	Engine.max_fps = int(FPS)
	_box(Vector3(0, -0.5, -150), Vector3(80, 1, 400), Basis.IDENTITY)
	if mode == "course":
		# a kerb (0.22 m), a rise of 12 degrees up and down, a wall
		_box(Vector3(0, 0.11, -40), Vector3(30, 0.22, 3.0), Basis.IDENTITY)
		_box(Vector3(0, 1.1, -70), Vector3(30, 0.4, 30.0), Basis(Vector3.RIGHT, deg_to_rad(12.0)))
		_box(Vector3(0, 1.1, -108), Vector3(30, 0.4, 30.0), Basis(Vector3.RIGHT, deg_to_rad(-12.0)))
		_box(Vector3(0, 1.5, -150), Vector3(30, 3.0, 1.0), Basis.IDENTITY)
	if mode == "ledge":
		for i in LANES.size():
			var x := _lane_x(i)
			var h := float(LANES[i][5])
			if h > 0.0:
				_box(Vector3(x, h * 0.5, -50.0), Vector3(LANE_W - 1.0, h, 20.0), Basis.IDENTITY)      # up at z -40, down again at z -60
			else:
				var th := deg_to_rad(12.0)                # 12 degrees up from z -40 to a 3 m top, and down again
				var run := 3.0 / tan(th)
				var ln := 3.0 / sin(th)
				_box(Vector3(x, 1.5, -40.0 - run - 4.0), Vector3(LANE_W - 1.0, 3.0, 8.0), Basis.IDENTITY)
				_box(Vector3(x, 1.5 - 0.2 * cos(th), -40.0 - run * 0.5 - 0.2 * sin(th)), Vector3(LANE_W - 1.0, 0.4, ln), Basis(Vector3.RIGHT, th))
				_box(Vector3(x, 1.5 - 0.2 * cos(th), -48.0 - run * 1.5 + 0.2 * sin(th)), Vector3(LANE_W - 1.0, 0.4, ln), Basis(Vector3.RIGHT, -th))
	_spawn_player()
	horse = HorseScript.new()
	horse.breed = breed
	add_child(horse)
	horse.global_position = Vector3(0.0, 0.0, shift)
	horse.reset_physics_interpolation()
	cam = p.get_node("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	cam.current = true
	end_t = float({"straight": 22.0, "turns": 22.0, "course": 24.0, "dismount": 14.0, "gaits": 24.0, "ledge": 1.0e9}.get(mode, 22.0))


func _lane_x(i: int) -> float:
	return (float(i) - float(LANES.size() - 1) * 0.5) * LANE_W


func _box(pos: Vector3, size: Vector3, basis: Basis) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = WORLD
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	b.transform = Transform3D(basis, pos)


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


## [label, from, to, w (stick length), sprint, heading deg]
func _script() -> Array:
	match mode:
		"turns":
			return [["stand", 0.0, 2.0, 0.0, false, 0.0], ["walk", 2.0, 4.0, 0.5, false, 0.0], ["trot", 4.0, 7.0, 1.0, false, 0.0],
				["trot_turn90", 7.0, 9.0, 1.0, false, 90.0], ["gallop", 9.0, 12.0, 1.0, true, 90.0], ["gallop_turn90", 12.0, 14.0, 1.0, true, 0.0],
				["gallop_turn180", 14.0, 17.0, 1.0, true, 180.0], ["halt", 17.0, 22.0, 0.0, false, 180.0]]
		"course":
			return [["stand", 0.0, 2.0, 0.0, false, 0.0], ["walk", 2.0, 3.0, 0.5, false, 0.0], ["canter", 3.0, 24.0, 1.0, true, 0.0]]
		"dismount":
			return [["stand", 0.0, 2.0, 0.0, false, 0.0], ["gallop", 2.0, 7.0, 1.0, true, 0.0], ["halt", 7.0, 14.0, 0.0, false, 0.0]]
		"gaits":       # (each gait's first 2 s are its settling, unlabelled; the canter is the gallop's wish with the speed held)
			return [["", 2.0, 4.0, 0.5, false, 0.0], ["walk", 4.0, 8.0, 0.5, false, 0.0], ["", 8.0, 10.0, 1.0, false, 0.0], ["trot", 10.0, 13.0, 1.0, false, 0.0],
				["", 13.0, 15.0, 1.0, true, 0.0], ["canter", 15.0, 18.0, 1.0, true, 0.0], ["", 18.0, 20.5, 1.0, true, 0.0], ["gallop", 20.5, 23.5, 1.0, true, 0.0]]
	return [["stand", 0.0, 2.0, 0.0, false, 0.0], ["walk", 2.0, 5.0, 0.5, false, 0.0], ["trot", 5.0, 8.0, 1.0, false, 0.0], ["gallop", 8.0, 12.0, 1.0, true, 0.0],
		["hardstop", 12.0, 14.0, 0.0, false, 0.0], ["gallop2", 14.0, 17.0, 1.0, true, 0.0], ["to_walk", 17.0, 19.0, 0.5, false, 0.0], ["halt", 19.0, 22.0, 0.0, false, 0.0]]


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
	_ph = ""
	if mode == "ledge":
		_lanes(delta)
		return
	for s: Array in _script():
		if t >= float(s[1]) and t < float(s[2]):
			_ph = String(s[0])
			heading = deg_to_rad(float(s[5]))
			w = Vector3(-sin(heading), 0, -cos(heading)) * float(s[3])
			sprint = bool(s[4])
	_hold = 0.0
	if mode == "gaits" and t >= 13.0 and t < 18.0:
		var d: Dictionary = horse.get("_d")
		_hold = (float(d.trot) + float(d.gallop)) * 0.5        # the canter's own speed (horse_rig._blend)
		horse.set("speed", minf(float(horse.get("speed")), _hold))
	p.debug_drive(w, sprint)
	if mode == "dismount" and t > 8.0 and not dismounted:
		dismounted = true
		horse.dismount()
	if t > end_t:
		_finish()


## --mode=ledge: each lane from a stand at z 0 (1.6 s after the last one's halt), ridden straight down -z; recorded from z -30 to -76.
func _lanes(delta: float) -> void:
	if _lane < 0 or _lane_t > float(LANES[_lane][3]) + 1.6:
		_lane += 1
		_lane_t = 0.0
		_leapt = false
		_down = false
		if _lane >= LANES.size():
			_finish()
			return
	_lane_t += delta
	var L: Array = LANES[_lane]
	if _lane_t < 1.6:
		p.debug_drive(Vector3.ZERO)
		if _lane_t > 1.4:
			horse.global_position = Vector3(_lane_x(_lane), 0.0, float(L[6]))
			horse.face(0.0)
			horse.reset_physics_interpolation()
		return
	p.debug_drive(Vector3(0, 0, -1) * float(L[1]), bool(L[2]))
	var z := horse.global_position.z
	if not _leapt and z < float(L[4]):
		_leapt = true
		horse.try_jump()
	var air := bool(horse.get("_air"))
	if air != _was_air:
		_was_air = air
		print("HFEEL   %s %s at z %.2f y %.2f speed %.1f" % [String(L[0]), "off the ground" if air else "landed", z, horse.global_position.y, float(horse.get("speed"))])
	# the way up (the ledge, the kerb, the rise and its crest) and the way down (the far edge, the fall of the slope) apart; the
	# leap's lane from its landing on, so its numbers are the ledge's and not the leap's own
	if _leapt and not air and z < float(L[4]) - 4.0:
		_down = true
	if z < -30.0 and z > -76.0 and (float(L[4]) == -INF or _down):
		_ph = String(L[0]) + ("_up" if z > (-58.0 if float(L[5]) == 0.0 else -56.0) else "_down")


var _was_air := false
var _down := false                       ## the leap's lane: it has come down from its leap


func _ground_y(at: Vector3) -> float:
	var sp := get_world_3d().direct_space_state
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 8.0, WORLD))
	return (hit.position as Vector3).y if not hit.is_empty() else at.y


## The course's top under a hoof (its boxes stand under 4 m): asked each drawn frame, so through PhysLate.ground with physics
## on its own thread (the latest tick's answer carried along the slope to where the hoof is now).
func _top_y(x: float, z: float) -> float:
	return _ground_y(Vector3(x, 3.0, z))


@onready var _late := PhysLate.new(self)


func _process(dt: float) -> void:
	if p == null or not started or not mounted or dt <= 0.0:
		return
	var rig: Node3D = horse.get("_rig")
	var skel: Skeleton3D = rig.get("skel")
	if skel == null:
		return
	var s := {"t": t, "dt": dt}
	var xf := rig.global_transform
	s["root"] = xf.origin
	s["yaw"] = atan2(xf.basis.z.x, xf.basis.z.z)
	s["pitch"] = xf.basis.get_euler().x
	var hoof := []
	for l: String in ["fl", "fr", "hl", "hr"]:
		var bp := skel.get_bone_global_pose(skel.find_bone(l + "_fet")).origin
		var wp := skel.global_transform * bp
		hoof.append([wp, wp.y - (_ground_y(wp) if not _late.late() else _late.ground(hoof.size(), _top_y, wp.x, wp.z, wp.y, 0.5))])
	s["hoof"] = hoof
	var barrel := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("barrel")).origin
	s["body"] = barrel
	s["gy"] = _ground_y(xf.origin) if not _late.late() else _late.ground(4, _top_y, xf.origin.x, xf.origin.z, xf.origin.y, 0.5)
	s["ph"] = lerpf(float(horse.get("_phase_prev")), float(horse.get("_phase")), Engine.get_physics_interpolation_fraction())
	s["air"] = bool(horse.get("_air"))
	s["dy"] = float(rig.get("last_dy"))
	var gait: Dictionary = rig.call("_blend", float(horse.get("speed")))
	s["off"] = gait.off
	s["duty"] = float(gait.duty)
	var vis: Node3D = horse.get("_vis")
	if vis != null:
		s["rider"] = xf.basis.inverse() * (vis.global_position - barrel)
		s["parts"] = [vis.global_position.y, barrel.y, xf.origin.y, float(rig.get("last_dy"))]
	s["rider_w"] = p.get_node("Visual").global_position
	s["cam"] = cam.global_position
	s["speed"] = float(horse.get("speed"))
	var key := _ph
	if mode == "dismount" and dismounted:
		key = "dismount"
	if mode == "course" and key == "canter":       # the kerb, the rise, and the leap off its end (4.4 m down) each by itself
		key = "kerb" if xf.origin.z > -55.0 else ("rise" if xf.origin.z > -83.0 else "off_the_end")
	if key == "":
		return
	if not _phases.has(key):
		_phases[key] = []
	(_phases[key] as Array).append(s)


func _stats(arr: Array) -> Dictionary:
	var n := arr.size()
	var out := {}
	if n < 6:
		return out
	var slide_sum := 0.0
	var slide_max := 0.0
	var slide_n := 0
	var hop_max := 0.0
	var sink_acc: Array[float] = []
	for li in 4:
		var lo := INF
		for s: Dictionary in arr:
			lo = minf(lo, float((s.hoof[li] as Array)[1]))
		for i in range(2, n):
			var a: Dictionary = arr[i - 1]
			var b: Dictionary = arr[i]
			var ha: Array = a.hoof[li]
			var hb: Array = b.hoof[li]
			if float(hb[1]) < lo + 0.035 and float(ha[1]) < lo + 0.035:
				var d: Vector3 = (hb[0] as Vector3) - (ha[0] as Vector3)
				d.y = 0.0
				var v := d.length() / float(b.dt)
				slide_sum += v
				slide_max = maxf(slide_max, v)
				slide_n += 1
				sink_acc.append(float(hb[1]))
			var c: Dictionary = arr[i - 2]
			var hc: Array = c.hoof[li]
			var d1: Vector3 = (hb[0] as Vector3) - (ha[0] as Vector3)
			var d0: Vector3 = (ha[0] as Vector3) - (hc[0] as Vector3)
			if (d1 - d0).length() > hop_max:
				hop_max = (d1 - d0).length()
				# which hoof, where in its own stride (0 = it plants) and which way (in the horse's frame: x side, y up, z aft; cm)
				var yw := float(b.yaw)
				var jv := Basis(Vector3.UP, yw).inverse() * (d1 - d0) * 100.0
				out["hoofpop_at"] = "%s@%.2f(%.1f,%.1f,%.1f)" % [["fl", "fr", "hl", "hr"][li], fposmod(float(b.ph) / TAU + float((b.off as Array)[li]), 1.0), jv.x, jv.y, jv.z]
	out["slide_mean"] = slide_sum / maxf(slide_n, 1)
	out["slide_max"] = slide_max
	out["hoofpop_cm"] = hop_max * 100.0
	var mean := 0.0
	for v in sink_acc:
		mean += v
	mean /= maxf(sink_acc.size(), 1)
	var var_s := 0.0
	for v in sink_acc:
		var_s += (v - mean) * (v - mean)
	out["sink_std_cm"] = sqrt(var_s / maxf(sink_acc.size(), 1)) * 100.0
	if (arr[0] as Dictionary).has("rider"):
		var m := Vector3.ZERO
		var rn := 0
		for s: Dictionary in arr:
			if s.has("rider"):
				m += s.rider
				rn += 1
		m /= maxf(rn, 1)
		var sd := Vector3.ZERO
		var jump := 0.0
		var jump_i := 0
		for i in n:
			if not (arr[i] as Dictionary).has("rider"):
				continue
			var r: Vector3 = (arr[i] as Dictionary).rider
			sd += (r - m) * (r - m)
			if i > 0 and (arr[i - 1] as Dictionary).has("rider"):
				var jd := (r - ((arr[i - 1] as Dictionary).rider as Vector3)).length()
				if jd > jump:
					jump = jd
					jump_i = i
		out["rider_std_cm"] = Vector3(sqrt(sd.x / rn), sqrt(sd.y / rn), sqrt(sd.z / rn)) * 100.0
		out["rider_jump_cm"] = jump * 100.0
		var around := []
		for k in range(maxi(jump_i - 3, 0), mini(jump_i + 3, n)):
			around.append(snappedf(((arr[k] as Dictionary).rider as Vector3).y * 100.0, 0.1))
		out["rider_y_around_jump_cm"] = str(around)
		var parts := []
		for k in range(maxi(jump_i - 3, 0), mini(jump_i + 3, n)):
			var pr: Array = (arr[k] as Dictionary).get("parts", [])
			parts.append(pr.map(func(v: float) -> float: return snappedf(v * 100.0, 0.1)))
		out["parts_visy_barrely_rooty_lastdy"] = str(parts)
	var win := int(0.4 * FPS)
	var pp := 0.0
	var pp_root := 0.0
	var cjerk := 0.0
	for i in range(win, n):
		var avg := 0.0
		var avg_r := 0.0
		for j in range(i - win, i):
			avg += (arr[j].cam as Vector3).y
			avg_r += (arr[j].root as Vector3).y
		avg /= win
		avg_r /= win
		pp = maxf(pp, absf((arr[i].cam as Vector3).y - avg))
		pp_root = maxf(pp_root, absf((arr[i].root as Vector3).y - avg_r))
	for i in range(2, n):
		var c0: Vector3 = arr[i - 2].cam
		var c1: Vector3 = arr[i - 1].cam
		var c2: Vector3 = arr[i].cam
		cjerk = maxf(cjerk, ((c2 - c1) - (c1 - c0)).length())
	out["cam_hp_cm"] = pp * 100.0
	out["root_hp_cm"] = pp_root * 100.0
	out["cam_jerk_cm"] = cjerk * 100.0
	var ysnap := 0.0
	var pmax := -999.0
	var pmin := 999.0
	var rj := 0.0
	for i in range(2, n):
		var y0: float = arr[i - 2].yaw
		var y1: float = arr[i - 1].yaw
		var y2: float = arr[i].yaw
		var r1 := angle_difference(y1, y2) / float((arr[i] as Dictionary).dt)
		var r0 := angle_difference(y0, y1) / float((arr[i - 1] as Dictionary).dt)
		ysnap = maxf(ysnap, absf(rad_to_deg(r1 - r0)))
		pmax = maxf(pmax, rad_to_deg((arr[i] as Dictionary).pitch))
		pmin = minf(pmin, rad_to_deg((arr[i] as Dictionary).pitch))
		var q0: Vector3 = arr[i - 2].root
		var q1: Vector3 = arr[i - 1].root
		var q2: Vector3 = arr[i].root
		rj = maxf(rj, ((q2 - q1) - (q1 - q0)).length())
	out["yaw_snap"] = ysnap
	out["pitch_min"] = pmin
	out["pitch_max"] = pmax
	out["root_jerk_cm"] = rj * 100.0
	# the body (the barrel bone, where the saddle is) and the root, vertically: the biggest one-frame move and the biggest
	# change of it; the root against the ground under it (on the ground only); the deepest a hoof goes in; rises a stride
	var bdy := 0.0
	var bj := 0.0
	var rdy := 0.0
	var ryj := 0.0
	var sink := 0.0
	var flt := 0.0
	var hin := 0.0
	var hup := 0.0
	var sin_ := 0.0
	var rest_h := 0.2 * float(horse.get("_d").size)      # (the fetlock joint over the ground on a standing horse)
	var ups := 0
	var rel: Array[float] = []
	for i in n:
		var e: Dictionary = arr[i]
		rel.append((e.body as Vector3).y - (e.root as Vector3).y)
		if not bool(e.air):
			sink = maxf(sink, float(e.gy) - (e.root as Vector3).y)
			flt = maxf(flt, (e.root as Vector3).y - float(e.gy))
			for li in 4:
				hin = maxf(hin, rest_h - float((e.hoof[li] as Array)[1]))
				# a hoof in the middle of its stance (a fifth to three fifths of it: clear of its plant and of the heel's lift)
				# stands on the ground: how far over it and under it it is drawn (the fetlock's own height at rest taken off; a
				# hoof set down within 15 cm of a ledge's face is astride it, neither)
				var u := fposmod(float(e.ph) / TAU + float((e.off as Array)[li]), 1.0) / maxf(float(e.duty), 0.01)
				var hz := ((e.hoof[li] as Array)[0] as Vector3).z
				if u > 0.2 and u < 0.6 and float(e.speed) > 1.0 and (mode != "ledge" or (absf(hz + 40.0) > 0.15 and absf(hz + 60.0) > 0.15)):
					hup = maxf(hup, float((e.hoof[li] as Array)[1]) - rest_h)
					sin_ = maxf(sin_, rest_h - float((e.hoof[li] as Array)[1]))
		if i > 0:
			var a: Dictionary = arr[i - 1]
			var d1 := (e.body as Vector3).y - (a.body as Vector3).y
			var r1 := (e.root as Vector3).y - (a.root as Vector3).y
			bdy = maxf(bdy, absf(d1))
			rdy = maxf(rdy, absf(r1))
			if i > 1:
				var z: Dictionary = arr[i - 2]
				bj = maxf(bj, absf(d1 - ((a.body as Vector3).y - (z.body as Vector3).y)))
				ryj = maxf(ryj, absf(r1 - ((a.root as Vector3).y - (z.root as Vector3).y)))
	var lo := INF
	var armed := false
	var top := -INF
	for v in rel:                    # a rise is counted when the body has come up 4 mm off a low, the next once it has dropped 4 mm again
		lo = minf(lo, v)
		top = maxf(top, v)
		if not armed and v > lo + 0.004:
			armed = true
			ups += 1
			top = v
		elif armed and v < top - 0.004:
			armed = false
			lo = v
	var strides := (float((arr[n - 1] as Dictionary).ph) - float((arr[0] as Dictionary).ph)) / TAU
	out["body_dy_cm"] = bdy * 100.0
	out["body_jolt_cm"] = bj * 100.0
	out["root_dy_cm"] = rdy * 100.0
	out["root_yjolt_cm"] = ryj * 100.0
	out["sink_cm"] = sink * 100.0
	out["float_cm"] = flt * 100.0
	out["hoof_in_cm"] = hin * 100.0                      # (the hoof's sole under the ground)
	out["stand_in_cm"] = sin_ * 100.0
	out["stand_over_cm"] = hup * 100.0
	out["beats"] = float(ups) / maxf(strides, 0.01)
	return out


## The body's height on the root through the stride, in 16ths of it (cm off its mean), and where each hoof plants: the
## bounce against the footfalls it should follow.
func _curve(label: String, arr: Array) -> void:
	var sum: Array[float] = []
	var sum_r: Array[float] = []
	var cnt: Array[int] = []
	sum.resize(16)
	sum_r.resize(16)
	cnt.resize(16)
	var mean := 0.0
	var mean_r := 0.0
	for e: Dictionary in arr:
		var v := (e.body as Vector3).y - (e.root as Vector3).y
		var b := int(fposmod(float(e.ph) / TAU, 1.0) * 16.0) % 16
		sum[b] += v
		sum_r[b] += float(e.dy)
		cnt[b] += 1
		mean += v
		mean_r += float(e.dy)
	mean /= maxf(arr.size(), 1)
	mean_r /= maxf(arr.size(), 1)
	var line := "HCURVE %-7s" % label
	for b in 16:
		line += " %+5.1f" % ((sum[b] / maxf(cnt[b], 1) - mean) * 100.0)
	line += "   the rig's root (mean %.1f)" % (mean_r * 100.0)
	for b in 16:
		line += " %+.1f" % ((sum_r[b] / maxf(cnt[b], 1) - mean_r) * 100.0)
	var rig: Node3D = horse.get("_rig")
	var off: Array = rig.call("_blend", float((arr[arr.size() / 2] as Dictionary).speed)).off
	line += "   plants (16ths) fl %.1f fr %.1f hl %.1f hr %.1f" % [fposmod(-float(off[0]), 1.0) * 16.0, fposmod(-float(off[1]), 1.0) * 16.0, fposmod(-float(off[2]), 1.0) * 16.0, fposmod(-float(off[3]), 1.0) * 16.0]
	print(line)


func _finish() -> void:
	set_physics_process(false)
	set_process(false)
	for k: String in _phases:
		var st := _stats(_phases[k])
		var line := "HFEEL %s %-14s n=%4d" % [breed, k, (_phases[k] as Array).size()]
		for f: String in st:
			var v: Variant = st[f]
			line += "  %s=%s" % [f, ("%.2f" % v) if v is float else str(v)]
		print(line)
		if mode == "gaits":
			_curve(k, _phases[k])
	if mode == "dismount" and _phases.has("dismount"):
		var arr: Array = _phases["dismount"]
		var worst := 0.0
		var cw := 0.0
		for i in range(1, arr.size()):
			worst = maxf(worst, ((arr[i].rider_w as Vector3) - (arr[i - 1].rider_w as Vector3)).length())
			cw = maxf(cw, ((arr[i].cam as Vector3) - (arr[i - 1].cam as Vector3)).length())
		print("HFEEL dismount: biggest one-frame move of the rider %.1f cm, of the camera %.1f cm (frames %d)" % [worst * 100.0, cw * 100.0, arr.size()])
	print("HFEEL done")
	get_tree().quit()
