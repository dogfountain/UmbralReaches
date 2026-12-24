extends RefCounted
## THE SETTLEMENTS' ROUTINES AND TRADES (docs/world_aaa/settlements.md; the folk, core/life/folk). Three things on top of
## the folk's own roles (folk_roles.gd), all of them static and called from folk_roles.gd `tick`:
##
##  ROUTINE  (`routine`) the night clock decides each person's hours (settle_clock.gd): to WORK at their role, to GATHER (to the
##           inn's door and in, or to a seat on a log round the settlement's fire, to sit and talk in babble), or to SLEEP (to
##           their own door and in: the stage hides them, `stage_step` brings them out again). The watch keeps its round.
##  REACTIONS a foe within HUSH_R of the person: they fall silent and look at it; within SHELTER_R they run for their door and
##           bolt it, and come out when the foe has gone. A boss falling calls everyone to the fire, cheering (Clock.cheer).
##           A greeting in babble goes with every wave. A stroller steps aside for the wanderer.
##  TRADES   (`tick`) the roles that only a settlement has, each a loop of the acts the folk rig already has:
##           trader    stands behind a counter and calls to whoever passes, in babble, with a hand raised
##           stroller  walks a loop of the settlement's places (a well, a door, the stalls), pausing at each
##           romp      two children chase each other round a spot (the chaser is "it": a tag is a cheer, then they swap)
##           washer    kneels at the well's tub, scrubbing (the net-mender's act)
##           kneeler   kneels at the shrine and rises now and then (the mourner's act)
## Every transition is the actor's own easing (speeds, yaw and the 0.28 s act crossfade): nothing steps. Nothing here
## allocates per frame: the dictionaries are the person's own `data`, the voice is made once. Load by path.
## (30 Nov) One rule for a person in danger, whoever built them: a fight near them (the stage's `fright`: a blow, a spell, the
## wanderer hurt, a kill) is answered as a foe is, nearer (FRIGHT_HUSH, FRIGHT_SHELTER); the rain sends them in by
## settle_clock.gd's rule (RAIN tag: out again when it eases); the race at the Hearthward rail has its watchers
## (`race_at`, set by the stage). The trader sells now (trade_spot.gd), and calls and waves as before.

const Cast := preload("res://core/life/village/village_cast.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")
const Voice := preload("res://core/npc/npc_voice.gd")

const HUSH_R := 34.0                       ## a foe this near: they fall quiet and look at it
const SHELTER_R := 13.0                    ## ...and this near: they run indoors
const SHELTER_FREE := 30.0                 ## a sheltered person comes out when the foe is this far (or gone)
const SHELTER := 9                        ## the `in_shift` tag of a person indoors for a foe (the clock's shifts are 0 .. 2)
const RAIN := 10                          ## ... and indoors for the rain
const TIDE := 11                          ## ... and for the Gloom tide that has just broken: out as soon as the door is free
const DOOR_GAP := [800, 1500]             ## ms between one person coming out of a door and the next
const GREET_S := 3.0                      ## someone spoken to stands and faces the wanderer this long
const FRIGHT_HUSH := 20.0                 ## a fight this near: quiet, and eyes on it
const FRIGHT_SHELTER := 8.0               ## ... this near: the timid run in

## No hiding for these (a watchman stands his ground; a drunk is past caring).
const BRAVE := ["watchman", "lamplighter", "shepherd", "priest", "drunk", "guard"]


static func face_to(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)


# --- the routine ---------------------------------------------------------------------------------------------------------

## Called by folk_roles.gd `tick` before the role's own loop: true if the routine took the person over this frame.
static func routine(a: Variant, dt: float) -> bool:
	var d: Dictionary = a.data
	var role := String(a.role)
	var ctx: Dictionary = a.ctx
	var foe := _foe_state(a, d, role)
	if foe == 2:
		return _go_in(a, d, SHELTER, _home_door(d), 3.2, "run")
	if _answering(a, d, dt):
		return true
	if d.has("race_at"):
		return _watch_race(a, d)
	var sh: int = Clock.shift(String(a.id), role, float(ctx.get("clock", 0.0)))
	d["shift"] = sh
	# the rain: the street goes in (the inn, else home) until it eases; the watch keeps its round
	var wet := Clock.wet(float(ctx.get("rain", 0.0)), bool(d.get("rain_in", false))) and not Clock.WATCH.has(role) and sh != Clock.SLEEP
	d["rain_in"] = wet
	if wet:
		var inn: Vector2 = d.get("inn", Vector2.INF)
		return _go_in(a, d, RAIN, inn if inn != Vector2.INF else _home_door(d), 1.6, "walk")
	if sh == Clock.SLEEP:
		return _go_in(a, d, sh, _home_door(d), 1.5, "walk")
	if sh == Clock.GATHER:
		return _gather(a, d, dt)
	d.erase("sat")
	if bool(d.get("away", false)):                    # back from the fire or the door: to their post before the work resumes
		var post: Vector2 = d.get("post", d.get("home", Vector2.ZERO))
		var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
		if here.distance_to(post) < 0.6 or here.distance_to(post) > 60.0:
			d["away"] = false
			return false
		a.go(post, 1.2, _gait_act(a))
		return true
	return false


static func _home_door(d: Dictionary) -> Vector2:
	return d.get("door", d.get("post", Vector2.ZERO))


## Where a person runs to from the Gloom tide: Hearthward's people to the Keg, a town's to their own door.
static func refuge(a: Variant) -> Vector2:
	var d: Dictionary = a.data
	return d.get("inn", Cast.nodes()["keg_in"]) if String(d.get("group", "h")) == "h" else _home_door(d)


## Someone's walk with what they carry: a sack or a bucket is carried, not swung.
static func _gait_act(a: Variant) -> String:
	var r := String(a.look.get("r", ""))
	return r if r == "sack" or r == "bucket" else "walk"


## Spoken to (folk_talk.gd sets `greet_t`): one who was on their feet stands and faces the wanderer until it runs out.
static func _answering(a: Variant, d: Dictionary, dt: float) -> bool:
	var left := float(d.get("greet_t", 0.0))
	if left <= 0.0:
		return false
	d["greet_t"] = left - dt
	var pp: Vector3 = (a.ctx as Dictionary).get("player", Vector3.INF)
	if pp == Vector3.INF or not a.act in ["stand", "walk", "sack", "bucket", "lantern", "lamp", "lean", "sweep"]:
		return false
	a.has_goal = false
	a.act = "stand"
	a.face = face_to(Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z), Vector2(pp.x, pp.z))
	return true


## 0: no foe near; 1: a foe near (hush: no babble, eyes on it); 2: a foe close (shelter, unless brave). A fight near them
## counts as a foe at the fight's place, at the nearer radii (FRIGHT_HUSH, FRIGHT_SHELTER).
static func _foe_state(a: Variant, d: Dictionary, role: String) -> int:
	var fr: Variant = (a.ctx as Dictionary).get("fright", Vector3.INF)
	if fr is Vector3 and fr != Vector3.INF:
		var fd: float = (a as Node3D).global_position.distance_to(fr as Vector3)
		if fd < FRIGHT_HUSH:
			d["hush"] = true
			a.look_pt = (fr as Vector3) + Vector3.UP * 1.1
			d["had_look"] = true
			if fd < FRIGHT_SHELTER and not BRAVE.has(role) and bool(a.ctx.get("shelter_ok", true)):
				return 2
			return 1
	var foe: Variant = (a.ctx as Dictionary).get("foe", Vector3.INF)
	if not (foe is Vector3) or foe == Vector3.INF:
		d["hush"] = false
		if d.get("had_look", false):
			a.look_pt = Vector3.INF
			d["had_look"] = false
		return 0
	var fp: Vector3 = foe
	var dd: float = (a as Node3D).global_position.distance_to(fp)
	if dd < HUSH_R:
		d["hush"] = true
		a.look_pt = fp + Vector3.UP * 1.3
		d["had_look"] = true
		if dd < SHELTER_R and not BRAVE.has(role) and bool(a.ctx.get("shelter_ok", true)):
			return 2
		return 1
	d["hush"] = false
	if d.get("had_look", false):
		a.look_pt = Vector3.INF
		d["had_look"] = false
	return 0


## Walk to `at` (a door's sill) and go in (the stage hides the person: `hold`). `tag` is why (a clock shift, or SHELTER).
static func _go_in(a: Variant, d: Dictionary, tag: int, at: Vector2, speed: float, act: String) -> bool:
	var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
	if here.distance_to(at) < 0.35:
		d["indoors"] = true
		d["in_shift"] = tag
		d["in_at"] = at
		d["in_t"] = 0.0
		d.erase("sat")
		d["away"] = true
		a.has_goal = false
		a.hold(true)
		return true
	a.go(at, speed * (1.35 if String(a.look.get("age", "")) == "child" else 1.0), act if act == "run" else _gait_act(a))
	return true


## To their seat at the fire while it burns (folk_stage.gd deals the seats), else to the inn, in at the door, else home for the
## night. A boss down: those with a seat are up on their feet by it, the rest cheer where they work.
static func _gather(a: Variant, d: Dictionary, dt: float) -> bool:
	var cheer: bool = Clock.cheering() and not bool(d.get("hush", false))
	var fire: Vector2 = d.get("fire", Vector2.INF)
	var node: Variant = d.get("fire_node")
	var seat: Vector2 = d.get("seat_at", Vector2.INF)
	var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
	var spot := seat
	if seat == Vector2.INF or (is_instance_valid(node) and not bool(node.get("lit"))):
		if not cheer:
			var inn: Vector2 = d.get("inn", Vector2.INF)
			return _go_in(a, d, Clock.GATHER, inn if inn != Vector2.INF else _home_door(d), 1.3, "walk")
		spot = d.get("post", here)
	elif cheer:
		spot = seat + (fire - seat).normalized() * 0.6         # (off the log: they stood up through it)
	d["away"] = true
	if d.get("sat", Vector2.INF) != spot:
		if here.distance_to(spot) > 0.12:
			a.go(spot, 1.2, _gait_act(a))
			return true
		d["sat"] = spot
	a.has_goal = false
	if fire != Vector2.INF:
		a.face = face_to(here, fire)
	if cheer:
		a.act = "caught"                                       # the boss is down: a cheer round the fire
		d["talk"] = 0.0
		return true
	a.act = "sit_talk"
	d["seat"] = 0.4                             # (the modelled seat log's top: camp_log.glb, 0.38 m)
	var h := absi(hash(String(a.id)))
	var want := 1.0 if (sin(float(a._t) * 0.43 + float(h % 11)) > 0.25 and not bool(d.get("hush", false))) else 0.0
	d["talk"] = lerpf(float(d.get("talk", 0.0)), want, 1.0 - exp(-4.0 * dt))
	if float(d.get("talk", 0.0)) > 0.6:
		babble(a, d, dt, 0.7, -10.0)
	return true


# --- the stage's half: coming out -----------------------------------------------------------------------------------------

## Run by the stage on its own tick (0.4 s) for every person: whoever is indoors and whose reason has gone comes out at the door
## they went in by, one at a time from each door (`_door_free`); whoever is out of range at the sleeping hour is put to bed unseen. `place` is the stage's ground-setting.
static func stage_step(place: Callable, folk: Array, ctx: Dictionary) -> void:
	if bool(ctx.get("alarm", false)):
		return
	var c := float(ctx.get("clock", 0.0))
	var foe: Variant = ctx.get("foe", Vector3.INF)
	for f: Variant in folk:
		var d: Dictionary = f.data
		var role := String(f.role)
		if bool(d.get("indoors", false)):
			var tag: int = int(d.get("in_shift", 0))
			var out := false
			if tag == SHELTER:
				d["in_t"] = float(d.get("in_t", 0.0)) + 0.4
				var fr: Variant = ctx.get("fright", Vector3.INF)
				out = float(d["in_t"]) > 6.0 and (foe == Vector3.INF or (f as Node3D).global_position.distance_to(foe as Vector3) > SHELTER_FREE) \
						and (not (fr is Vector3) or fr == Vector3.INF or (f as Node3D).global_position.distance_to(fr as Vector3) > FRIGHT_HUSH)
			elif tag == RAIN:
				if Clock.shift(String(f.id), role, c) == Clock.SLEEP:
					d["in_shift"] = Clock.SLEEP                  # in from the rain and now abed: out at the sleep's end, not the rain's
				else:
					out = not Clock.wet(float(ctx.get("rain", 0.0)), true)
					if out:
						d["rain_in"] = false
			elif tag == TIDE:
				out = true
			else:
				out = Clock.shift(String(f.id), role, c) != tag
			if out and _door_free(d, folk, ctx):
				d["indoors"] = false
				var at: Vector2 = d.get("in_at", d.get("home", Vector2.ZERO))
				place.call(f, at)
				f.hold(false)
		elif not bool(f.awake) and not bool(f.held) and not Clock.WATCH.has(role) and Clock.shift(String(f.id), role, c) == Clock.SLEEP:
			d["indoors"] = true                                # far off and unseen: put to bed where they stand
			d["in_shift"] = Clock.SLEEP
			d["in_at"] = _home_door(d)
			d["in_t"] = 0.0
			d["away"] = true
			f.hold(true)


## Is the door this person went in by free to come out of: a breath since the last one out of it, and nobody still on its step
## (one at work beside it is not in the way)?
## (A dozen came out of the Keg after rain on one tick, all in one body.)
static func _door_free(d: Dictionary, folk: Array, ctx: Dictionary) -> bool:
	var at: Vector2 = d.get("in_at", Vector2.ZERO)
	if not ctx.has("doors"):
		ctx["doors"] = {}
	var doors: Dictionary = ctx["doors"]
	var key := Vector2i(at.round())
	var now := Time.get_ticks_msec()
	if now < int(doors.get(key, 0)):
		return false
	for f: Variant in folk:
		if f.visible and bool(f.data.get("away", false)) and Vector2(f.global_position.x, f.global_position.z).distance_to(at) < 1.0:
			return false
	doors[key] = now + randi_range(DOOR_GAP[0], DOOR_GAP[1])
	return true


## The race's watchers: to their place behind the line, facing the course, and a cheer as the wanderer comes home.
static func _watch_race(a: Variant, d: Dictionary) -> bool:
	var at: Vector2 = d.race_at
	var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
	d["away"] = true
	if here.distance_to(at) > 0.5:
		a.go(at, 1.6 * (1.3 if String(a.look.get("age", "")) == "child" else 1.0), _gait_act(a))
		return true
	a.has_goal = false
	a.face = float(d.get("race_face", 0.0))
	a.act = "caught" if bool(a.ctx.get("race_cheer", false)) else "stand"
	return true


# --- babble -----------------------------------------------------------------------------------------------------------------

## A word or two in the person's own voice (Luke's rule: NPC voices stay babble), every few seconds, only near the camera.
static func babble(a: Variant, d: Dictionary, dt: float, stress: float, vol: float) -> void:
	var left: float = float(d.get("bab", 2.0)) - dt
	if left > 0.0:
		d["bab"] = left
		return
	d["bab"] = randf_range(2.6, 6.5)
	if bool(d.get("hush", false)):
		return
	var cam := (a as Node).get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to((a as Node3D).global_position) > 18.0 * 18.0:
		return
	var sp: Node = (a as Node).get_node_or_null("Voice")
	if sp == null:
		sp = Voice.speaker3d(a as Node3D, 20.0)
	if not d.has("voice"):
		d["voice"] = Voice.profile(Voice.family_of(String(a.look.get("sex", "m")), String(a.look.get("age", "adult"))), hash(String(a.id)))
	Voice.say(sp, d["voice"], randi_range(2, 4), stress, randf() < 0.18, vol)


## The greeting that goes with a wave (folk_roles.gd `_social` calls it after start_wave).
static func greet(a: Variant) -> void:
	var d: Dictionary = a.data
	d["bab"] = 0.0
	if not bool(d.get("hush", false)):
		babble(a, d, 0.0, 0.8, -6.0)


# --- the trades --------------------------------------------------------------------------------------------------------------

## Roles folk_roles.gd does not know (true if handled).
static func tick(a: Variant, dt: float) -> bool:
	var d: Dictionary = a.data
	match String(a.role):
		"trader":
			_trader(a, d, dt)
		"stroller":
			_stroller(a, d, dt)
		"romp":
			_romp(a, d, dt)
		"washer":
			a.has_goal = false
			a.act = "mend"
			a.face = float(d.get("face", 0.0))
		"kneeler":
			a.has_goal = false
			a.face = float(d.get("face", 0.0))
			a.act = "mourn" if fposmod(float(a._t), 64.0) < 52.0 else "stand"
		_:
			return false
	return true


## Behind the counter, facing the street: a call to whoever passes, a hand raised to the near ones.
static func _trader(a: Variant, d: Dictionary, dt: float) -> void:
	a.has_goal = false
	a.act = "stand"
	a.face = float(d.get("face", 0.0))
	var pp: Vector3 = (a.ctx as Dictionary).get("player", Vector3.INF)
	var dist: float = (a as Node3D).global_position.distance_to(pp) if pp != Vector3.INF else 1e9
	if dist < 22.0:
		babble(a, d, dt, 0.95, -4.0)                         # calling the goods
		if dist < 11.0 and float(a.wave_cd) <= 0.0 and float(a.wave_t) <= 0.0 and not bool(d.get("hush", false)):
			a.start_wave(2.2)
			a.wave_cd = 18.0 + randf() * 14.0



## A loop of the settlement's places, pausing at each; steps aside from the wanderer coming by.
static func _stroller(a: Variant, d: Dictionary, dt: float) -> void:
	var pts: Array = d.get("pts", [])
	var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
	var pp: Vector3 = (a.ctx as Dictionary).get("player", Vector3.INF)
	if pp != Vector3.INF and Vector2(pp.x, pp.z).distance_to(here) < 2.1 and float((a.ctx as Dictionary).get("player_speed", 0.0)) > 1.0:
		var away := (here - Vector2(pp.x, pp.z)).normalized()          # the wanderer is coming through: a step aside
		a.goal = here + away * 1.2
		a.has_goal = true
		a.speed = 1.3
		a.act = "walk"
		d["stay"] = maxf(float(d.get("stay", 0.0)), 1.0)
		return
	if pts.size() < 2:
		a.has_goal = false
		a.act = "stand"
		return
	var stay: float = float(d.get("stay", 0.0))
	if stay > 0.0:
		d["stay"] = stay - dt
		a.has_goal = false
		a.act = "stand"
		if float(d.get("talk_stay", 0.0)) > 0.0:
			babble(a, d, dt, 0.5, -11.0)
		return
	var i: int = int(d.get("i", 0)) % pts.size()
	var tgt: Vector2 = pts[i]
	if here.distance_to(tgt) < 0.5:
		d["i"] = i + 1
		d["stay"] = randf_range(3.5, 10.0)
		d["talk_stay"] = 1.0 if randf() < 0.4 else 0.0
		return
	a.go(tgt, 0.95, "walk")


## Two children, one chasing the other round their spot; the tagged one is it next, and counts two while the other gets away.
static func _romp(a: Variant, d: Dictionary, dt: float) -> void:
	var mate: Variant = d.get("mate", null)
	var home: Vector2 = d.get("home", Vector2.ZERO)
	var here := Vector2((a as Node3D).global_position.x, (a as Node3D).global_position.z)
	var cheer: float = float(d.get("cheer", 0.0))
	if cheer > 0.0:
		d["cheer"] = cheer - dt
		a.has_goal = false
		a.act = "caught"
		return
	if mate == null or not is_instance_valid(mate):
		a.has_goal = false
		a.act = "stand"
		return
	var md: Dictionary = (mate as Object).get("data")
	var it: bool = bool(d.get("it", String(a.id) < String((mate as Object).get("id"))))
	d["it"] = it
	var mp := Vector2((mate as Node3D).global_position.x, (mate as Node3D).global_position.z)
	var count: float = float(d.get("count", 0.0))
	if it and count > 0.0:
		d["count"] = count - dt
		a.has_goal = false
		a.act = "count"
		return
	a.speed = 2.9 if it else 2.7               # (30 Nov: the chaser was the slower, and only tagged a runner pinned at the ring's edge)
	a.act = "run"
	a.has_goal = true
	if it:
		a.goal = mp
		if here.distance_to(mp) < 0.9:                       # a tag: both cheer, then swap
			d["it"] = false
			md["it"] = true
			d["cheer"] = 1.8
			md["cheer"] = 1.8
			md["count"] = 1.6
	else:
		var away := (here - mp)
		var dir := away.normalized() if away.length() > 0.05 else Vector2.RIGHT
		var tgt := here + dir * 2.5 + Vector2(-dir.y, dir.x) * sin(float(a._t) * 0.9) * 1.4
		var off := tgt - home
		var r := float(d.get("romp_r", 4.6))
		if off.length() > r:                                 # keep to the ring: turn along it, not out
			tgt = home + off.normalized() * r
		a.goal = tgt
