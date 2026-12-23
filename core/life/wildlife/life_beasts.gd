extends "res://core/life/wildlife/life_group.gd"
## Ground animals (life system): red deer at the Thornwood's edges (hinds and a stag), foxes by the
## village and the chapel, rats in the Ossuary, and the great elk standing on a ridge. Each is a small
## state machine written into one MultiMesh per mesh kind (custom: head yaw, gait phase, head pitch):
##   GRAZE  head down, a step now and then, looks up and about
##   ALERT  head up and turned to the threat (you, or a hollowed thing), ears and eyes on it
##   FLEE   the whole herd bolts away from it, bounding, and settles 35-55 m off
##   HIDE   rats vanish into the wall's cracks and come out of them again; the elk is over its ridge, out of sight
##   STALK / POUNCE / EAT   foxes hunting voles: a slow creep, a freeze with the head cocked, a high
##          arcing leap nose-first into the grass, and either a meal or a shake of the head
## Fright is graded: a disturbance far off (a spell, thunder, a kill, the rift surging) only brings
## heads up toward it for a few seconds (`startle`); close, the herd bolts. One hind in each herd is the
## sentinel and spends more time head-up; the stag bellows now and then; an undisturbed herd drifts
## slowly to new grass. Running and walking animals leave hoof- and paw-prints (tracks.gd).
## Ground height: RealmLand's grid, corrected by a ray now and then while moving; the body lies along the slope.
## Ways: a run, a stroll and a stalk are looked along by ray before they start (_free_way), so nothing runs through a
## trunk, a rock or a wall; that is done in the physics window, a frame or two after the fright.

enum { GRAZE, ALERT, WALK, FLEE, HIDE, STALK, POUNCE, EAT }

const STEP_UP := 0.9              ## the most ground can rise under a running animal between probes
var animals: Array[Dictionary] = []
var mmis := {}                  ## mesh kind -> MultiMeshInstance3D
var alert_r := 26.0
var flee_r := 15.0
var run_speed := 7.5
var walk_speed := 0.7
var graze_pitch := -1.65
var bound := 0.16
var leg := 0.92                 ## hip height (m) and leg swing (rad), from the rig: they set the stride (_gait_rate)
var leg_amp := 0.55
var reach := 0.37               ## metres from the middle to a foot, fore and aft: how far the slope tilts it
var home_r := 4.0
var floor_y := NAN              ## rats: the crypt floor they live on (NAN = terrain)
var holes: Array[Vector3] = []  ## rats: the feet of the walls round them (find_holes): where they run to
var stride := 0.8               ## metres between prints
var startles := 0               ## times heads came up at something far off (tests)
var pounces := 0                ## fox leaps (tests)
var catches := 0
var bellows := 0
var drifts := 0
var _snort: AudioStreamPlayer3D
var _call: AudioStreamPlayer3D
var _feet: AudioStreamPlayer3D
var _herd_flee := 0.0
var _sentinel := 0
var _sent_t := 20.0
var _drift_t := 60.0
var _home0 := Vector3.ZERO


func setup(k: String, spots: Array[Vector3], seed_v: int, facing := NAN) -> void:
	kind = k
	rng.seed = seed_v
	var s := Vector3.ZERO
	for p in spots:
		s += p
	center = s / float(maxi(spots.size(), 1))
	position = center
	var kinds: Array[String] = []
	match kind:
		"deer":
			for i in spots.size():
				kinds.append("stag" if i == 0 and rng.randf() < 0.75 else "deer")
			active_r = 110.0
			_snort = voice("snort", -10.0, 8.0, 70.0)
			_call = voice("scape:bellow", -9.0, 14.0, 140.0)
			_feet = voice("scape:hooves", -12.0, 7.0, 60.0)
		"fox":
			kinds.assign(Array(spots.map(func(_p: Vector3) -> String: return "fox")))
			alert_r = 18.0
			flee_r = 9.0
			run_speed = 6.5
			walk_speed = 0.9
			graze_pitch = -0.7
			bound = 0.08
			active_r = 80.0
			stride = 0.35
			_call = voice("scape:vixen", -12.0, 10.0, 110.0)
			_feet = voice("scape:pounce", -14.0, 4.0, 30.0)
		"rat":
			kinds.assign(Array(spots.map(func(_p: Vector3) -> String: return "rat")))
			alert_r = 6.0
			flee_r = 3.5
			run_speed = 2.6
			walk_speed = 0.5
			graze_pitch = -0.35
			bound = 0.01
			home_r = 2.5
			active_r = 40.0
			_snort = voice("squeak", -16.0, 3.0, 25.0)
		"hare":                          # r33 world: the heath's hares, a small skittish herd
			kinds.assign(Array(spots.map(func(_p: Vector3) -> String: return "hare")))
			alert_r = 16.0
			flee_r = 8.5
			run_speed = 9.0
			walk_speed = 0.45
			graze_pitch = -0.55
			bound = 0.1
			home_r = 3.0
			active_r = 70.0
			stride = 0.5
		"elk":
			kinds.assign(Array(spots.map(func(_p: Vector3) -> String: return "elk")))
			alert_r = 60.0
			flee_r = 48.0
			run_speed = 1.6
			walk_speed = 0.5
			graze_pitch = -1.2
			bound = 0.02
			active_r = 260.0
			stride = 1.1
			_call = voice("scape:bellow", -6.0, 20.0, 220.0)
	var rig: Dictionary = LifeKit.RIG[kind]
	var hf: Vector2 = rig.hip_front
	var hb: Vector2 = rig.hip_back
	leg = (hf.x + hb.x) * 0.5
	reach = (hb.y - hf.y) * 0.5
	leg_amp = float(rig.leg_amp)
	var counts := {}
	for kk in kinds:
		counts[kk] = int(counts.get(kk, 0)) + 1
	for kk: String in counts:
		var g := LifeKit.group(kk, int(counts[kk]))
		# no visibility range: on a MultiMesh whose node moves every frame it hid the whole herd in
		# plain view (renders 2026-11-04). The director already hides and freezes far groups.
		if kk == "elk":                 # herds stay shadowless: 4 cascades of 3-4k-tri deer cost more than they show
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(g)
		mmis[kk] = g
	var idx := {}
	for i in spots.size():
		var kk: String = kinds[i]
		var slot := int(idx.get(kk, 0))
		idx[kk] = slot + 1
		animals.append({"mesh": kk, "slot": slot, "i": i, "pos": spots[i], "home": spots[i], "yaw": rng.randf_range(-PI, PI),
			"state": GRAZE, "t": rng.randf_range(0.5, 4.0), "head": 0.0, "head_to": 0.0, "pitch": graze_pitch, "pitch_to": graze_pitch,
			"gait": 0.0, "mv": 0.0, "target": spots[i], "speed": 0.0, "ray_t": 0.0, "gy": spots[i].y, "hide_t": 0.0,
			"look_t": 0.0, "roar_t": rng.randf_range(30.0, 110.0), "k": 0.0, "from": spots[i], "step_d": 0.0, "foot": 0, "hunt_t": rng.randf_range(8.0, 25.0),
			"first": spots[i], "sc": 1.0, "face": NAN, "hop_t": 0.0, "hop_l": 0.0, "hop_g": 0.0, "gr": Vector2.ZERO, "gr_to": Vector2.ZERO})
	for _i in 30:
		_keep_apart(1.0)                        # the spots can sit a body apart or less: space the herd before it is drawn
	for a in animals:
		_settle_at(a, a.pos)
		if not is_nan(facing):
			a.yaw = facing
	_home0 = center
	_sent_t = rng.randf_range(15.0, 35.0)
	_drift_t = rng.randf_range(40.0, 90.0)
	_write(true)


func positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for a in animals:
		if int(a.state) != HIDE:
			out.append(a.pos)
	return out


## Put an animal at p for good: its own ground from now on, its body along the slope there.
func _settle_at(a: Dictionary, p: Vector3) -> void:
	a.pos = p
	a.first = p
	a.home = p
	a.target = p
	a.gy = p.y
	a.gr = _slope(p)
	a.gr_to = a.gr


## The Realm is finished (the ground settled, the towns' clutter and lamps out, all after these were placed): every animal is
## stood on the ground as it is now, and beside whatever has been built where it stood. In the physics window.
func reseat(sp: PhysicsDirectSpaceState3D) -> void:
	if not is_nan(floor_y):
		return
	for a in animals:
		var q := LifePlace.clear_spot(sp, a.first, 0.2 if kind != "elk" else 0.9)
		_settle_at(a, Vector3(q.x, _ground(q.x, q.z, q.y, 1.2), q.z))
	if kind == "rat":
		holes = find_holes(sp, center)
	_write(true)


func busy() -> bool:
	for a in animals:
		var st := int(a.state)
		if st == FLEE or st == WALK or st == STALK or st == POUNCE:
			return true
	return false


func fleeing() -> int:
	var n := 0
	for a in animals:
		if int(a.state) == FLEE or int(a.state) == HIDE:
			n += 1
	return n


## Unwatched, the herd goes back to its own ground, however far it was driven off it (unless that ground is in sight: then
## it stays where it is).
func rest() -> void:
	var back := not seen(_home0, 2.0)
	for a in animals:
		var st := int(a.state)
		if back:
			_settle_at(a, a.first)
		elif st == HIDE:
			continue
		elif st == POUNCE:
			a.pos = a.target
		elif st == FLEE:
			a.pos = a.target
			a.home = a.pos
		a.state = GRAZE
		a.speed = 0.0
		a.mv = 0.0
		a.sc = 1.0
		a.face = NAN
		a.pitch = graze_pitch
		a.pitch_to = graze_pitch
	_bolt_from = Vector3.INF
	_write(true)


## Graded: close, they bolt; further off, heads come up toward it and they watch a while.
func alarm(at: Vector3, strength: float) -> void:
	var d := _lead_pos().distance_to(at)
	if d < 18.0 + 30.0 * strength:
		_bolt(at)
	elif d < 60.0 + 110.0 * strength:
		startle(at, strength)


## Heads up toward `at` (a far sound, a flash): ALERT for a few seconds, no running.
func startle(at: Vector3, strength := 0.5) -> void:
	var any := false
	for a in animals:
		var st := int(a.state)
		if st == HIDE or st == FLEE:
			continue
		if st == POUNCE:
			continue
		if st == STALK and strength < 0.7:      # r34 merge: a fox on a hunt ignores a far, faint sound
			continue
		a.state = ALERT
		a.speed = 0.0
		a.look_t = rng.randf_range(3.0, 6.0) + strength * 4.0
		var to := yaw_to(at - (a.pos as Vector3))
		var rel := wrap_angle(to - float(a.yaw))
		a.head_to = clampf(rel, -1.4, 1.4)
		a.pitch_to = 0.25 if kind != "rat" else 0.1
		a.face = to if absf(rel) > 1.3 else NAN       # and steps round until its head can face it (_step's ALERT)
		any = true
	if any:
		startles += 1


func tick(dt: float, ctx: Dictionary) -> void:
	_herd_flee = maxf(0.0, _herd_flee - dt)
	var bolt_from := Vector3.INF
	var pl: Vector3 = ctx.player
	var fast := float(ctx.player_speed) > 8.0   # a trot is a pass; a gallop lifts heads
	for a in animals:
		var st := int(a.state)
		var p: Vector3 = a.pos
		var tp := threat_at(p, ctx, 1.9)
		var td := _td
		var fr := flee_r * (1.5 if fast and tp == pl else 1.0)
		if st == HIDE:
			_hidden(a, dt, pl)
			continue
		if float(a.sc) < 1.0:                    # a rat coming out of its crack
			a.sc = minf(1.0, float(a.sc) + dt * 4.0)
		a.look_t = maxf(0.0, float(a.look_t) - dt)
		if st != FLEE and td < fr and _herd_flee <= 0.0 and _bolt_from == Vector3.INF:
			bolt_from = tp
		elif st == GRAZE or st == WALK or st == ALERT or st == STALK or st == EAT:
			if td < alert_r:
				if st != ALERT:
					a.state = ALERT
					a.speed = 0.0
				a.face = NAN
				var rel := wrap_angle(yaw_to(tp - p) - float(a.yaw))
				a.head_to = clampf(rel, -1.4, 1.4)
				a.pitch_to = 0.2 if kind != "rat" else 0.1
				# turn the body a little toward it too, ready to run
				if absf(rel) > 1.2:
					a.yaw = turn(float(a.yaw), yaw_to(tp - p), dt * 0.8)
					_dirty = true
			elif st == ALERT and float(a.look_t) <= 0.0:
				a.state = GRAZE
				a.face = NAN
				a.t = rng.randf_range(2.0, 5.0)
		_step(a, dt, ctx)
	if _bolt_from != Vector3.INF:
		Phys.at_tick(_run_from)                  # still looking for a way
	elif bolt_from != Vector3.INF:
		_bolt(bolt_from)
	_keep_apart(dt)
	_herd_life(dt, ctx)
	# a herd standing still that stays still has nothing new to draw
	# (_bm: animals whose last two ticks differ. The glide crosses that span again every tick until a write lands it, so a
	# herd that stopped is written once more: without it the last movement was replayed 20-30 times a second)
	var was := _still
	_still = _is_still()
	if not (was and _still) or _dirty or not _bm.is_empty():
		_write()
	_dirty = false


## Out of sight: a rat in its crack, the elk over its ridge. Nothing is drawn once `sc` has shrunk to nothing.
func _hidden(a: Dictionary, dt: float, pl: Vector3) -> void:
	if float(a.sc) > 0.001:
		a.sc = maxf(0.001, float(a.sc) - dt * 4.0)
		_dirty = true
	a.hide_t = float(a.hide_t) - dt
	if float(a.hide_t) > 0.0:
		return
	a.hide_t = 0.5                               # (looked at twice a second)
	var home: Vector3 = a.home
	if kind == "rat":
		# out of the same crack, and home on foot
		if home.distance_to(pl) > 8.0 and (a.pos as Vector3).distance_to(pl) > 8.0:
			a.target = home
			a.state = WALK
			a.t = 8.0
	elif home.distance_to(pl) > 110.0 and not seen(home, 3.5):
		_settle_at(a, home)
		a.state = GRAZE
		a.t = rng.randf_range(1.0, 3.0)
		a.sc = 1.0
		_dirty = true


## Deer and elk keep a body's length between them: a stroll could end inside another grazer (a hind's body through
## the stag's legs). Two standing too close step apart slowly, as a herd shuffles on its grass.
var _apart_wait := 0.0           ## seconds until the next try, after a tick in which no crowded pair could step


func _keep_apart(dt: float) -> void:
	if kind != "deer" and kind != "elk":
		return
	# two grazers too close on ground neither may step onto (a site's edge, a bank, the water's side) tried again
	# every tick for ever: two open-ground tests a pair a tick (each scans every site), 80 % of a herd's tick.
	# A tick in which nobody could step is followed by two seconds' rest.
	_apart_wait -= dt
	if _apart_wait > 0.0:
		return
	var crowded := false
	var moved := false
	var gap := 3.4 if kind == "elk" else 2.4             # a body and a head: a deer is about 2 m nose to tail
	for i in animals.size():
		var a: Dictionary = animals[i]
		var sa := int(a.state)
		if sa == HIDE or sa == FLEE:
			continue
		for j in range(i + 1, animals.size()):
			var b: Dictionary = animals[j]
			var sb := int(b.state)
			if sb == HIDE or sb == FLEE:
				continue
			var d: Vector3 = (b.pos as Vector3) - (a.pos as Vector3)
			d.y = 0.0
			var l := d.length()
			if l >= gap:
				continue
			crowded = true
			var dir := d / l if l > 0.01 else Vector3(cos(float(i)), 0.0, sin(float(i)))
			var step := minf((gap - l) * 0.5, dt * 0.6)
			for e: Array in [[a, -dir], [b, dir]]:
				var an: Dictionary = e[0]
				var np: Vector3 = (an.pos as Vector3) + (e[1] as Vector3) * step
				if _ok(np.x, np.z):
					moved = true
					an.pos = Vector3(np.x, _ground(np.x, np.z, np.y, 6.0, 10 + int(an.i)), np.z)
					if int(an.state) == WALK:
						an.target = Vector3((an.target as Vector3).x, np.y, (an.target as Vector3).z)
			_dirty = true
	if crowded and not moved:
		_apart_wait = 2.0


## Nothing would move between ticks: everyone standing, heads, pitch and feet settled.
func _is_still() -> bool:
	for a in animals:
		var st := int(a.state)
		if st == HIDE:
			if float(a.sc) > 0.001:
				return false
			continue
		if st == FLEE or st == WALK or st == STALK or st == POUNCE:
			return false
		if float(a.head) != float(a.head_to) or float(a.pitch) != float(a.pitch_to) or float(a.mv) > 0.0 or float(a.sc) < 1.0:
			return false
		if not is_nan(float(a.face)) or (a.gr as Vector2) != (a.gr_to as Vector2):
			return false
		var g := float(a.gait)
		if g != roundf(g / PI) * PI:
			return false
	return true


## The herd as a whole: a sentinel that keeps watch, the stag's bellow, a slow drift to new grass.
func _herd_life(dt: float, ctx: Dictionary) -> void:
	if animals.is_empty() or kind == "rat":
		return
	_sent_t -= dt
	if _sent_t <= 0.0:
		_sent_t = rng.randf_range(18.0, 40.0)
		_sentinel = (_sentinel + 1) % animals.size()
		for i in animals.size():
			animals[i].sent = animals.size() > 1 and i == _sentinel
	var calm := true
	for a in animals:
		if int(a.state) != GRAZE and int(a.state) != WALK:
			calm = false
			break
	var quiet := bool(ctx.get("quiet", false))
	# the bellow: a stag (or the elk) raises its head and roars, the others look up
	for a in animals:
		if String(a.mesh) != "stag" and String(a.mesh) != "elk":
			continue
		a.roar_t = float(a.roar_t) - dt
		if float(a.roar_t) <= 0.0:
			a.roar_t = rng.randf_range(60.0, 140.0)
			if calm and not quiet and _call != null and int(a.state) == GRAZE:
				a.pitch_to = 0.6
				a.head_to = 0.0
				a.t = 3.2
				bellows += 1
				say(_call, (a.pos as Vector3) + Vector3(0, 1.4, 0), "", rng.randf_range(0.92, 1.05))
	if kind == "fox" and not quiet:
		var f: Dictionary = animals[0]
		f.roar_t = float(f.roar_t) - dt
		if float(f.roar_t) <= 0.0:
			f.roar_t = rng.randf_range(70.0, 160.0)
			if int(f.state) == GRAZE and _call != null and (f.pos as Vector3).distance_to(ctx.player) > 15.0:
				say(_call, (f.pos as Vector3) + Vector3(0, 0.4, 0), "", rng.randf_range(0.95, 1.08))
				f.pitch_to = 0.4
				f.t = 2.0
	# drift: an undisturbed herd wanders on to new grass, staying near where it lives
	if kind == "deer" and calm:
		_drift_t -= dt
		if _drift_t <= 0.0:
			_drift_t = rng.randf_range(50.0, 110.0)
			var lead := _lead_pos()
			for k in 8:
				var ang := rng.randf_range(-PI, PI)
				var off := Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(4.0, 9.0)
				var q := lead + off
				if q.distance_to(_home0) > 26.0 or not _ok(q.x, q.z):
					continue
				drifts += 1
				for a in animals:
					var h: Vector3 = (a.home as Vector3) + off
					if _ok(h.x, h.z):
						a.home = Vector3(h.x, a.pos.y, h.z)
						a.target = a.home
						a.state = WALK
				break


func _bolt(from: Vector3) -> void:
	if _herd_flee > 0.0 or _bolt_from != Vector3.INF:
		return
	_bolt_from = from
	_looks = 0
	Phys.at_tick(_run_from)


var _bolt_from := Vector3.INF    ## what they are about to run from (_run_from looks for the way, a bearing a tick)


## The herd runs together: one direction away from the threat, each to its own spot near the end, by a way that is clear.
func _run_from() -> void:
	var from := _bolt_from
	var sp := Phys.space(self)
	if sp == null or from == Vector3.INF:
		return
	var lead := _lead_pos()
	var away := lead - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var goal := lead
	if kind != "rat" or holes.is_empty():
		if _looks == 0:
			_run = rng.randf_range(35.0, 55.0)
			match kind:
				"rat":
					_run = rng.randf_range(2.0, 4.0)
				"elk":
					_run = 30.0
				"fox":
					_run = rng.randf_range(25.0, 40.0)
				"hare":
					_run = rng.randf_range(22.0, 34.0)
			_best = lead
			_best_ln = minf(4.0, _run * 0.5)
		if not _look_for_way(sp, lead, away) and _looks < 4:
			return                               # (the next bearing at the next tick)
		goal = _best
	_bolt_from = Vector3.INF
	if goal == lead:
		if kind != "rat" or holes.is_empty():
			_herd_flee = 12.0                    # cornered: it stands and watches, and looks for another way out later
			return
	_herd_flee = 4.0
	alarms += 1
	if OS.has_feature("editor") and "--life-debug" in OS.get_cmdline_user_args():
		print("LIFE_BOLT %s %s from %s" % [name, kind, from])
	for a in animals:
		if int(a.state) == HIDE:
			continue
		if int(a.state) == POUNCE:
			a.pos = a.target
		var p: Vector3 = a.pos
		var off := Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4)) if kind != "rat" else Vector3.ZERO
		if kind == "hare":                   # hares scatter: each its own way off the line
			off = away.rotated(Vector3.UP, rng.randf_range(-1.0, 1.0)) * rng.randf_range(4.0, 9.0)
		var g := goal + off
		a.hole = false
		if kind == "rat" and not holes.is_empty():
			g = _hole_for(p, from)
			a.hole = true
		else:
			for to: Vector3 in [goal + off, goal]:      # its own spot, else the herd's: as far as its own way there is clear
				var way := (to - p) * Vector3(1, 0, 1)
				var free := _free_way(sp, p, to)
				g = to if free >= way.length() - 0.01 else p + way.normalized() * maxf(0.0, free - 0.6)
				if _ok(g.x, g.z):
					break
		a.target = Vector3(g.x, _ground(g.x, g.z, g.y), g.z)
		a.state = FLEE
		a.face = NAN
		a.head_to = 0.0
		a.pitch_to = 0.25 if kind == "deer" else 0.0
		a.t = 0.0
	if _snort != null:
		say(_snort, _lead_pos(), "", rng.randf_range(0.9, 1.15))
	if _feet != null and kind != "fox":
		say(_feet, _lead_pos(), "", rng.randf_range(0.9, 1.1))


## The crack a rat at p runs for: the nearest, but not past what frightened it.
func _hole_for(p: Vector3, from: Vector3) -> Vector3:
	var best := holes[0]
	var bs := INF
	for h in holes:
		var s := p.distance_to(h) + (4.0 if (h - p).dot(from - p) > 0.0 else 0.0)
		if s < bs:
			bs = s
			best = h
	return best


## The feet of the walls and big props round c: rays a hand over the floor, twelve ways. In the physics window.
func find_holes(sp: PhysicsDirectSpaceState3D, c: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var y := (c.y if is_nan(floor_y) else floor_y) + 0.12
	for k in 12:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 12.0)
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, y, c.z), Vector3(c.x, y, c.z) + d * 6.0, Layers.WORLD | Layers.PROPS))
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.5 or String((hit.collider as Node).name).begins_with("Terrain"):
			continue
		var h: Vector3 = (hit.position as Vector3) - d * 0.05
		var fy := LifePlace.floor_below(sp, h.x - d.x * 0.1, y + 0.3, h.z - d.z * 0.1, 1.2)
		if not is_nan(fy) and absf(fy - y) < 0.4:
			out.append(Vector3(h.x, fy, h.z))
	return out


func _lead_pos() -> Vector3:
	for a in animals:
		if int(a.state) != HIDE:
			return a.pos
	return center


## How far a run from p goes one way of nine, straight away from the threat to ~80 degrees either side: open ground all
## along it (tried every 5 m) and nothing solid in it. True when it is good for half the run wanted; the longest of four is
## taken otherwise, one looked at a tick (each asks the ground's sites and biome a few times over, a fraction of a
## millisecond apiece). The next fright goes on from the next bearing, so a cornered animal looks at others.
var _try := 0
var _looks := 0
var _run := 0.0
var _best := Vector3.ZERO
var _best_ln := 0.0


func _look_for_way(sp: PhysicsDirectSpaceState3D, p: Vector3, dir: Vector3) -> bool:
	var k := _try % 9
	_try += 1
	_looks += 1
	var d := dir.rotated(Vector3.UP, (float((k + 1) / 2) * 0.35) * (1.0 if k % 2 == 0 else -1.0))
	var free := _free_way(sp, p, p + d * _run)
	if free < _run:
		free -= 0.6
	var ln := 0.0
	while ln < free:
		var nx := minf(ln + 5.0, free)
		var q := p + d * nx
		if not _ok(q.x, q.z):
			break
		ln = nx
	if ln > _best_ln:
		_best_ln = ln
		_best = p + d * ln
		_best.y = _ground(_best.x, _best.z, p.y)
	if ln < _run * 0.5:
		return false
	_try = 0
	return true


## Metres of the straight way from a to b a body can go before it meets anything solid (trunks, rocks, walls, props): a ball
## as wide as it is, swept 4 m at a time at its own height over the ground. The land itself is not in the way. In the
## physics window.
var _land: Array[RID] = []
var _ball: PhysicsShapeQueryParameters3D


func _free_way(sp: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	var ln := Vector2(b.x - a.x, b.z - a.z).length()
	if ln < 0.05:
		return ln
	if _ball == null:
		_find_land(sp, a)
		var sh := SphereShape3D.new()
		sh.radius = clampf(leg * 0.9, 0.04, 0.5)
		_ball = PhysicsShapeQueryParameters3D.new()
		_ball.shape = sh
		_ball.collision_mask = Layers.WORLD | Layers.PROPS
		_ball.exclude = _land
	var up := (_ball.shape as SphereShape3D).radius + clampf(leg * 0.4, 0.03, 0.3)
	var n := maxi(1, ceili(ln / 4.0))
	var p0 := Vector3(a.x, _bed(a.x, a.z) + up, a.z)
	for i in n:
		var c := a.lerp(b, float(i + 1) / float(n))
		var p1 := Vector3(c.x, _bed(c.x, c.z) + up, c.z)
		_ball.transform = Transform3D(Basis.IDENTITY, p0)
		_ball.motion = p1 - p0
		var f := sp.cast_motion(_ball)
		if not f.is_empty() and f[0] < 1.0:
			if i > 0 or f[0] > 0.0:
				return ln * (float(i) + f[0]) / float(n)
			# (it stands against something: the way is as clear as a thin ray finds it, so it can leave)
			var q := PhysicsRayQueryParameters3D.create(p0, p1, Layers.WORLD | Layers.PROPS, _land)
			var hit := sp.intersect_ray(q)
			if not hit.is_empty():
				return p0.distance_to(hit.position)
		p0 = p1
	return ln


## The terrain's own bodies, under a: never an obstacle.
func _find_land(sp: PhysicsDirectSpaceState3D, a: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3(0.0037, 60.0, 0.0029), a + Vector3(0.0037, -60.0, 0.0029), Layers.WORLD)
	var past: Array[RID] = []
	for _k in 12:
		q.exclude = past
		var hit := sp.intersect_ray(q)
		if hit.is_empty():
			break
		past.append(hit.rid)
		if String((hit.collider as Node).name).begins_with("Terrain"):
			_land.append(hit.rid)


## The ground's height without a query: as the grid has it; a crypt rat's floor; about where a town's rats are (the grid does
## not know a site's levelled ground).
func _bed(x: float, z: float) -> float:
	if not is_nan(floor_y):
		return floor_y
	return center.y if kind == "rat" else RL.height_at(x, z)


## The fall of the ground at p, rise per metre along x and z (0 on a floor or anything else built: the grid does not know it).
func _slope(p: Vector3) -> Vector2:
	if not is_nan(floor_y) or absf(p.y - RL.height_at(p.x, p.z)) > 0.4:
		return Vector2.ZERO
	var g := Vector2(RL.height_at(p.x + 0.5, p.z) - RL.height_at(p.x - 0.5, p.z), RL.height_at(p.x, p.z + 0.5) - RL.height_at(p.x, p.z - 0.5))
	return g.limit_length(0.7)


func _ok(x: float, z: float) -> bool:
	if kind == "rat":
		if space == null:
			return true
		# (a rat's floor never moves: off the physics tick it is read from the cells found on ticks before, a cell not yet
		# read is not walked onto this time. Outdoors it is the ground, not the top of a barrel standing on it)
		var bed := _bed(x, z)
		var y := _floor((1 << 40) + roundi(x * 4.0) * 8192 + roundi(z * 4.0), x, bed + 1.2, z, 3.0)
		return not is_nan(y) and absf(y - bed) < (0.35 if not is_nan(floor_y) else 0.15 + 0.15 * Vector2(x - center.x, z - center.z).length())
	if kind == "elk" and not RealmLayout.BOUNDS.grow(-8.0).has_point(Vector2(x, z)):
		return RealmLayout.OUTER.has_point(Vector2(x, z))      # off over the edge of the world
	return LifePlace.open_ground(x, z)


## The floor under (x, z): probed from `up` above `fallback`. Running, that is a body's step-up:
## probed from 6 m, a deer passing a boulder or a wall took its top for the ground and leapt 5 m.
func _ground(x: float, z: float, fallback: float, up := 6.0, key := -1) -> float:
	if not is_nan(floor_y):
		return floor_y
	if space != null:
		var y := _floor(key, x, fallback + (up if kind != "rat" else 0.25), z, up + 8.0)
		if not is_nan(y):
			return y
	return RL.height_at(x, z)


## LifePlace.floor_below in the physics window (or single-threaded). Off it (the director ticks groups on rendered frames,
## physics on its own thread): a probe asked under `key` gets what that key's probe found on the latest tick (one or two
## frames old: an animal's own ground, asked every 0.15 s); one without a key, or not answered yet, gets NAN (the terrain).
func _floor(key: int, x: float, y_from: float, z: float, depth: float) -> float:
	if Phys.open():
		var sp := Phys.space(self)
		return LifePlace.floor_below(sp, x, y_from, z, depth) if sp != null else NAN
	if key < 0:
		return NAN
	if _late == null:
		_late = PhysLate.new(self)
	return float(_late.fn(key, _floor_now, [x, y_from, z, depth], NAN))


var _late: PhysLate


func _floor_now(x: float, y_from: float, z: float, depth: float) -> float:
	var sp := Phys.space(self)
	return LifePlace.floor_below(sp, x, y_from, z, depth) if sp != null else NAN


func _step(a: Dictionary, dt: float, ctx: Dictionary) -> void:
	var st := int(a.state)
	a.t = float(a.t) - dt
	var p: Vector3 = a.pos
	match st:
		GRAZE:
			a.speed = 0.0
			if kind == "fox":
				a.hunt_t = float(a.hunt_t) - dt
				if float(a.hunt_t) <= 0.0 and float(a.t) <= 0.0:
					a.hunt_t = rng.randf_range(14.0, 35.0)
					Phys.at_tick(_stalk.bind(a))
					return
			if float(a.t) <= 0.0:
				var r := rng.randf()
				var sentinel := bool(a.get("sent", false))
				if sentinel and r < 0.6:
					a.pitch_to = 0.2                    # the sentinel: head up, scanning
					a.head_to = rng.randf_range(-1.3, 1.3)
					a.t = rng.randf_range(2.0, 4.5)
				elif r < 0.35:
					a.pitch_to = 0.1                    # head up, a look round
					a.head_to = rng.randf_range(-1.0, 1.0)
					a.t = rng.randf_range(1.5, 4.0)
				elif r < 0.65 and kind != "elk":
					var ang := rng.randf_range(-PI, PI)
					var q := (a.home as Vector3) + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.5, home_r)
					if _ok(q.x, q.z):
						Phys.at_tick(_stroll.bind(a, q))
					a.t = rng.randf_range(3.0, 7.0)
				else:
					a.pitch_to = graze_pitch * rng.randf_range(0.85, 1.0)
					a.head_to = rng.randf_range(-0.3, 0.3)
					a.t = rng.randf_range(3.0, 8.0)
		WALK:
			a.pitch_to = graze_pitch * 0.4
			if _move(a, dt, walk_speed) or float(a.t) < -10.0:      # a stroll that cannot arrive is given up
				a.state = GRAZE
				a.t = rng.randf_range(1.0, 3.0)
				a.pitch_to = graze_pitch
		FLEE:
			if _move(a, dt, run_speed):
				if kind == "rat" and bool(a.get("hole", false)):
					a.state = HIDE
					a.hide_t = rng.randf_range(12.0, 25.0)
				elif kind == "elk" and not seen(p, 3.5):       # over its ridge: back to the old haunt once it is quiet
					a.state = HIDE
					a.hide_t = 40.0
				else:
					if kind != "elk" and kind != "rat":
						a.home = a.pos
					a.state = ALERT
					a.t = 2.0
					if kind == "elk":                    # still in plain view: it walks on
						_herd_flee = 0.0
						_bolt(ctx.player)
		ALERT:
			a.speed = move_toward(float(a.speed), 0.0, dt * 6.0)
			if not is_nan(float(a.face)):
				var rel := wrap_angle(float(a.face) - float(a.yaw))
				if absf(rel) < 0.7:
					a.face = NAN
				else:
					a.yaw = turn(float(a.yaw), float(a.face), dt * 2.5)
					a.gait = float(a.gait) + dt * 9.0       # small steps on the spot
				a.head_to = clampf(rel, -1.4, 1.4)
		STALK:
			# creep low toward the rustle, then freeze with the head cocked, then leap
			a.pitch_to = -0.55
			if float(a.k) < 0.0:
				a.head_to = sin(float(a.t) * 5.0) * 0.12 + 0.3 * signf(sin(float(a.from.x)))
				if float(a.t) <= 0.0:
					_pounce(a)
			elif _move(a, dt, 0.28):
				a.k = -1.0
				a.t = rng.randf_range(0.8, 1.8)
				a.speed = 0.0
		POUNCE:
			a.k = float(a.k) + dt / 0.72
			var k := minf(float(a.k), 1.0)
			var from: Vector3 = a.from
			var to: Vector3 = a.target
			a.pos = from.lerp(to, k)
			a.pitch_to = lerpf(0.5, -1.2, k)
			a.pitch = float(a.pitch_to)
			if k >= 1.0:
				pounces += 1
				say(_feet, to, "", rng.randf_range(0.9, 1.1))
				if tracks != null:
					for side: float in [-1.0, 1.0]:
						tracks.print_at(to + Vector3(-cos(float(a.yaw)), 0, sin(float(a.yaw))) * 0.06 * side, float(a.yaw), 1, 120.0)
				a.state = EAT
				if rng.randf() < 0.45:
					catches += 1
					a.t = rng.randf_range(2.5, 4.0)
					a.pitch_to = -1.35
					a.head_to = 0.0
					a.roar_t = maxf(float(a.roar_t), 20.0)
				else:
					a.t = 1.4                           # missed: a shake of the head
					a.pitch_to = -0.2
		EAT:
			if float(a.pitch_to) > -1.0:
				a.head_to = sin(float(a.t) * 18.0) * 0.5 * clampf(float(a.t) - 0.4, 0.0, 1.0)
			if float(a.t) <= 0.0:
				a.state = GRAZE
				a.home = a.pos
				a.head_to = 0.0
				a.t = rng.randf_range(2.0, 5.0)
	var hd := float(a.head)
	var ht := float(a.head_to)
	if hd != ht:
		a.head = turn(hd, ht, dt * 2.5)
	var pt := float(a.pitch)
	var ptt := float(a.pitch_to)
	if pt != ptt:
		a.pitch = move_toward(pt, ptt, dt * 1.6)
	var st2 := int(a.state)
	# how much it is walking (the legs' knees fold only while it moves; eased so they never pop)
	var stepping := st2 == FLEE or st2 == WALK or st2 == STALK or not is_nan(float(a.face))
	a.mv = move_toward(float(a.mv), 1.0 if stepping else 0.0, dt * 3.0)
	if not stepping:
		# feet settle: ease the gait to a standing pose (legs straight at sin = 0; a hare's hop starts from a whole turn)
		var g := float(a.gait)
		var turn_g := TAU if kind == "hare" else PI
		var gs := roundf(g / turn_g) * turn_g
		if g != gs:
			a.gait = move_toward(g, gs, dt * 4.0)
	a.gr = (a.gr as Vector2).move_toward(a.gr_to, dt * 0.8)


## A stroll to q, once the way there is seen to be clear (in the physics window).
func _stroll(a: Dictionary, q: Vector3) -> void:
	var sp := Phys.space(self)
	if sp == null or int(a.state) != GRAZE:
		return
	var p: Vector3 = a.pos
	if _free_way(sp, p, q) < Vector2(q.x - p.x, q.z - p.z).length() - 0.01:
		return
	a.target = Vector3(q.x, p.y, q.z)
	a.state = WALK


## In the physics window (the creep and the leap after it are looked along).
func _stalk(a: Dictionary) -> void:
	var sp := Phys.space(self)
	if sp == null or int(a.state) != GRAZE:
		return
	var q := Vector3.INF
	for k in 8:
		var fwd := Vector3(-sin(float(a.yaw)), 0, -cos(float(a.yaw))).rotated(Vector3.UP, rng.randf_range(-0.8, 0.8) + float(k) * 0.8)
		var c: Vector3 = (a.pos as Vector3) + fwd * rng.randf_range(1.2, 2.6)
		var c2: Vector3 = c + fwd * 1.7
		if _ok(c.x, c.z) and _ok(c2.x, c2.z) and _free_way(sp, a.pos, c2) > (c2 - (a.pos as Vector3)).length() - 0.1:
			q = c
			break
	if q == Vector3.INF:
		a.hunt_t = 3.0
		return
	a.target = Vector3(q.x, (a.pos as Vector3).y, q.z)
	a.state = STALK
	a.k = 0.0
	a.from = a.pos
	# r34 merge: time for the whole creep (0.28 m/s from a standstill over up to 2.6 m took longer than
	# the old flat 6 s, so most stalks ran out a metre short and the fox never leapt)
	a.t = 4.0 + Vector2(q.x - (a.pos as Vector3).x, q.z - (a.pos as Vector3).z).length() / 0.28


func _pounce(a: Dictionary) -> void:
	# r34 merge: a few angles round the head's line before giving up (the busier r34 ground put a site
	# margin dead ahead of most finished stalks, so foxes stalked and never leapt)
	var q := Vector3.INF
	for off: float in [0.0, 0.45, -0.45, 0.9, -0.9]:
		var fwd := Vector3(-sin(float(a.yaw) + off), 0, -cos(float(a.yaw) + off))
		var c: Vector3 = (a.pos as Vector3) + fwd * rng.randf_range(1.1, 1.7)
		if _ok(c.x, c.z):
			q = c
			if off != 0.0:
				a.yaw = float(a.yaw) + off
			break
	if q == Vector3.INF:
		a.state = GRAZE
		a.t = 1.0
		return
	a.from = a.pos
	a.target = Vector3(q.x, _ground(q.x, q.z, (a.pos as Vector3).y), q.z)
	a.k = 0.0
	a.state = POUNCE
	if tracks != null:
		tracks.print_at(a.pos, float(a.yaw), 1, 120.0)


## Gait radians per metre at speed v. At a walk the feet sweep back over exactly the ground the body covers (the planted
## half of the shader's cycle is even: creature_rig.gdshaderinc); faster, the stride lengthens with speed over leg length
## as it does in all four-legged runners (stride / leg = 2.3 (v^2 / gl)^0.3), the feet off the ground between.
func _gait_rate(v: float) -> float:
	return TAU / maxf(4.0 * leg * sin(leg_amp), 2.3 * leg * pow(v * v / (9.8 * leg), 0.3))


const HOP_V := 1.4               ## a hare's pace in a hop (m/s); between hops it sits


## Move toward target; true when there.
func _move(a: Dictionary, dt: float, sp: float) -> bool:
	var p: Vector3 = a.pos
	var to: Vector3 = a.target - p
	to.y = 0.0
	var d := to.length()
	var hops := kind == "hare" and int(a.state) == WALK
	if hops:
		# a hare does not walk: a hop of up to half a metre, then it sits a moment
		if float(a.hop_t) > 0.0:
			a.hop_t = float(a.hop_t) - dt
			a.speed = 0.0
			return false
		if float(a.hop_l) <= 0.0:
			if d < 0.25:
				return true
			a.hop_l = clampf(d, 0.25, 4.0 * leg * sin(leg_amp))
			a.gait = roundf(float(a.gait) / TAU) * TAU
			a.hop_g = a.gait
	elif d < 0.3:
		return true
	var want := yaw_to(to)
	# ease off while facing away: at full pace a target inside the turning circle was orbited for ever
	# (a fox circled its walk target a minute and never hunted again)
	var face := cos(wrap_angle(want - float(a.yaw)))
	var pace := sp
	if hops:
		pace = HOP_V
	elif int(a.state) == FLEE and kind != "rat":       # (a rat goes into its hole flat out)
		pace = minf(sp, 0.5 + sqrt(12.0 * maxf(0.0, d - 0.3)))      # a run slows down over its last metres
	# (a bolt starts with a turn on the spot: in an arc it ran into the trunk beside the way it had chosen)
	var bolt := int(a.state) == FLEE
	if bolt and face < 0.5:
		a.gait = float(a.gait) + dt * 9.0
	a.speed = move_toward(float(a.speed), pace * clampf(face if not bolt else (face - 0.5) * 2.0, 0.15 if not bolt else 0.03, 1.0), dt * (sp * 1.5 if not hops else 14.0))
	a.yaw = turn(float(a.yaw), want, dt * ((7.0 if bolt and kind != "elk" else 4.0) if sp > 2.0 or hops else 1.6))
	var fwd := Vector3(-sin(float(a.yaw)), 0, -cos(float(a.yaw)))
	var step := minf(float(a.speed) * dt, d if not hops else INF)
	if hops:
		var left := float(a.hop_l) * (1.0 - (float(a.gait) - float(a.hop_g)) / TAU)
		step = minf(step, left)
		a.gait = float(a.gait) + step / float(a.hop_l) * TAU
		if step >= left - 0.001:                    # down again
			a.gait = fmod(float(a.hop_g) + TAU, TAU * 64.0)
			a.hop_l = 0.0
			a.hop_t = rng.randf_range(0.3, 1.1)
	else:
		a.gait = fmod(float(a.gait) + step * _gait_rate(float(a.speed)), TAU * 64.0)
	p += fwd * step
	a.ray_t = float(a.ray_t) - dt
	if float(a.ray_t) <= 0.0:
		a.ray_t = 0.15
		a.gy = _ground(p.x, p.z, p.y, STEP_UP, 50000 + int(a.i))
		a.gr_to = _slope(p)
	# height eases to the ground at a rate a body can manage (not a fraction per tick: at 7.5 Hz far
	# off that was the whole way in one tick, so a deer jumped onto whatever the probe found)
	var dy := float(a.gy) - p.y
	p.y += clampf(dy * clampf(dt * 8.0, 0.0, 1.0), -dt * 6.0, dt * 3.0)
	a.pos = p
	if tracks != null and kind != "rat":
		a.step_d = float(a.step_d) + step
		var sl := stride * (1.6 if sp > 2.0 else 1.0)
		if float(a.step_d) >= sl:
			a.step_d = 0.0
			a.foot = 1 - int(a.foot)
			var right := Vector3(cos(float(a.yaw)), 0, -sin(float(a.yaw)))
			var w := (0.12 if kind != "elk" else 0.22) * (1.0 if int(a.foot) == 0 else -1.0)
			tracks.print_at(p + right * w, float(a.yaw), 1 if kind == "fox" or kind == "hare" else 0, 150.0 if sp > 2.0 else 90.0)
	return false


var _bufs := {}                  ## mesh kind -> PackedFloat32Array (kept: no allocation per tick)
var _still := false              ## nothing to redraw between ticks (see _is_still)
var _bl: Array = []              ## the buffers (same order as _bmm), their MultiMeshes, kinds
var _bmm: Array[MultiMesh] = []
var _bkn: Array[String] = []
var _bm := PackedInt32Array()    ## animals whose last two ticks differ: drawn part way between them
var _dirty := true
var _slots := {}                 ## mesh kind -> instance count
## The pose of every animal at the last two ticks. Between ticks the herd is drawn part way from the
## older to the newer: interpolation, one tick (33 ms near) behind. It used to be drawn guessed ahead
## along its heading, but the guess kept height and turn for the next tick to fix, so every tick on a
## slope or in a turn popped the deer up or round: the "jumping" the trailer caught (r30).
var _pp := PackedVector3Array()  ## older tick: world position with the gallop's lift
var _pc := PackedVector3Array()  ## newer tick
var _ap := PackedFloat32Array()  ## older tick, 7 per animal: yaw, tilt, head, gait, pitch, scale, moving
var _ac := PackedFloat32Array()  ## newer tick
var _amk := PackedInt32Array()   ## per animal: index into _bl / _bmm
var _tick_dt := 1.0 / 30.0       ## the span the last glide drew across (zz/herd_smooth_probe reads it)


func near_interval(_moving: bool) -> float:
	return 1.0 / 30.0


## Between ticks: every animal whose last two ticks differ is drawn `ahead / span` of the way from
## the older to the newer (position, heading, gallop tilt, head, stride, pitch), so motion is
## continuous at any frame rate and a tick never shows as a step. `span` is the interval the director
## uses until the NEXT tick (not the last one's), so crossing a rate band neither stalls nor pops.
## (life_group.gd glide: the prep here on the main thread, the rows on the worker pool, the buffers sent after.)
var _g_al := 0.0
var _g_o := Vector3.ZERO
var _g_touched := 0


func glide_prep() -> bool:
	if _bm.is_empty() or _bl.is_empty():
		return false
	_tick_dt = maxf(_g_span, 1.0 / 480.0)
	_g_al = clampf(_g_ahead / _tick_dt, 0.0, 1.0)
	_g_o = position
	return true


func glide_calc() -> void:
	var touched := 0
	for i in _bm:
		var mk := _amk[i]
		_draw_row(_bl[mk], int(animals[i].slot), i, _g_al, _g_o)
		touched |= 1 << mk
	_g_touched = touched


func glide_put() -> void:
	for mk in _bmm.size():
		if _g_touched & (1 << mk):
			send(_bmm[mk], _bl[mk])
	if _g_al >= 1.0 and _still:
		_bm.clear()                     # settled at the newer tick: nothing more to draw till the next


## One animal's row in its buffer, `al` of the way from the older tick to the newer.
func _draw_row(buf: PackedFloat32Array, slot: int, i: int, al: float, o: Vector3) -> void:
	var q := i * 7
	var pos := (_pp[i].lerp(_pc[i], al) if al > 0.0 else _pp[i]) - o
	var yw := lerp_angle(_ap[q], _ac[q], al)
	var tilt := lerpf(_ap[q + 1], _ac[q + 1], al)
	var cd := Color(lerpf(_ap[q + 6], _ac[q + 6], al), lerp_angle(_ap[q + 2], _ac[q + 2], al), lerpf(_ap[q + 3], _ac[q + 3], al), lerpf(_ap[q + 4], _ac[q + 4], al))
	var sc := lerpf(_ap[q + 5], _ac[q + 5], al)
	if absf(tilt) > 0.0001:
		put(buf, slot, Basis(Vector3.UP, yw) * Basis(Vector3.RIGHT, tilt).scaled(Vector3.ONE * sc), pos, cd)
	else:
		put_yaw(buf, slot, yw, sc, pos, cd)


## A tick's pose for every animal becomes the newer tick (the old newer becomes the older) and the
## buffers are drawn at the older one, where the last glide left them. `snap` (setup, rest) puts both
## at the new pose: nothing to cross.
func _write(snap := false) -> void:
	# the node follows the herd: visibility range and culling are judged from the node, and a herd
	# that grazed or fled 40 m from its spawn point stopped drawing while it stood in plain view
	var mid := Vector3.ZERO
	for a in animals:
		mid += a.pos as Vector3
	if not animals.is_empty():
		mid /= float(animals.size())
		if not mid.is_equal_approx(position):
			position = mid
			center = mid                    # (and the reach the director shows it by: a fox chased off its ground vanished beside you)
	var o := position
	if _bufs.is_empty():
		for a in animals:
			_slots[a.mesh] = int(_slots.get(a.mesh, 0)) + 1
		for k: String in mmis:
			var b := PackedFloat32Array()
			b.resize(int(_slots.get(k, 0)) * 16)
			_bufs[k] = b
	if _bl.is_empty():
		for k: String in mmis:
			_bl.append(_bufs[k])
			_bmm.append((mmis[k] as MultiMeshInstance3D).multimesh)
			_bkn.append(k)
	var na := animals.size()
	if _pc.size() != na:
		_pp.resize(na)
		_pc.resize(na)
		_ap.resize(na * 7)
		_ac.resize(na * 7)
		_amk.resize(na)
		snap = true
	# our own boxes from the positions we know (the automatic box can go stale on Metal)
	var box := {}
	_bm.clear()
	for i in na:
		var a: Dictionary = animals[i]
		var p: Vector3 = a.pos
		var st := int(a.state)
		var gait := float(a.gait)
		var lift := 0.0
		var tilt := 0.0
		if kind == "hare" and (st == FLEE or st == WALK):
			# one leap a stride: up and out while the hind legs trail, down on the forefeet as the hind come through
			var up := maxf(0.0, sin(gait))
			lift = up * bound * (clampf(float(a.speed) / 3.0, 0.0, 1.0) if st == FLEE else 0.6)
			tilt = up * cos(gait) * 0.3
		elif st == FLEE:
			lift = absf(sin(gait)) * bound * clampf(float(a.speed) / maxf(run_speed, 0.1), 0.0, 1.0)
			tilt = sin(gait + 1.2) * 0.08 * float(a.mv)
		elif st == POUNCE:
			var k := clampf(float(a.k), 0.0, 1.0)
			lift = sin(k * PI) * 0.85
			tilt = lerpf(0.75, -1.1, k)
		elif st == STALK:
			lift = -0.04
		var yaw := float(a.yaw)
		var gr: Vector2 = a.gr
		if gr != Vector2.ZERO:
			tilt += atan(-sin(yaw) * gr.x - cos(yaw) * gr.y)      # nose up the slope: all four feet on it
		var wp := p + Vector3(0.0, lift, 0.0)
		var q := i * 7
		# the older tick is the newer one we had; a long jump (back from hiding, a reset) is not crossed
		if snap or _pc[i].distance_to(wp) > 3.0:
			_pp[i] = wp
			_ap[q] = float(a.yaw)
			_ap[q + 1] = tilt
			_ap[q + 2] = float(a.head)
			_ap[q + 3] = gait
			_ap[q + 4] = float(a.pitch)
			_ap[q + 5] = float(a.sc)
			_ap[q + 6] = float(a.mv)
		else:
			_pp[i] = _pc[i]
			for c in 7:
				_ap[q + c] = _ac[q + c]
			if absf(gait - _ap[q + 3]) > PI * 8.0:
				_ap[q + 3] = gait               # the stride counter wrapped: do not spin the legs back
		_pc[i] = wp
		_ac[q] = float(a.yaw)
		_ac[q + 1] = tilt
		_ac[q + 2] = float(a.head)
		_ac[q + 3] = gait
		_ac[q + 4] = float(a.pitch)
		_ac[q + 5] = float(a.sc)
		_ac[q + 6] = float(a.mv)
		var mk: String = a.mesh
		var mi := _bkn.find(mk)
		_amk[i] = mi
		_draw_row(_bufs[mk], int(a.slot), i, 0.0, o)
		var moved := not _pp[i].is_equal_approx(_pc[i])
		if not moved:
			for c in 7:
				if not is_equal_approx(_ap[q + c], _ac[q + c]):
					moved = true
					break
		if moved:
			_bm.append(i)
		for v: Vector3 in [_pp[i] - o, _pc[i] - o]:
			box[mk] = AABB(v, Vector3.ZERO) if not box.has(mk) else (box[mk] as AABB).expand(v)
	var grow := 1.2 if kind != "rat" and kind != "fox" else 0.5
	var tall := 2.6 * (1.75 if kind == "elk" else 1.0)
	for k: String in mmis:
		var b: AABB = box.get(k, AABB())
		commit((mmis[k] as MultiMeshInstance3D).multimesh, _bufs[k], AABB(b.position - Vector3(grow, 0.3, grow), b.size + Vector3(grow * 2.0, tall, grow * 2.0)))


const LifePlace := preload("res://core/life/wildlife/life_place.gd")
