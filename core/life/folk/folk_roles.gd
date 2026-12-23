extends RefCounted
## What each of the folk does (folk_actor.gd asks `tick` every frame it is awake). A role sets the person's goal and
## speed, the act to pose, where to face; the actor does the rest. Roles:
##   sweeper     sweeps a doorstep in long strokes, pauses to straighten and look out
##   porter      carries a sack between two points, waits at each end
##   waterbearer carries a bucket between the well and a door
##   kid_*       three children: a game of tag round the green (the one who is it chases, the others dodge and flip
##               direction; a tag is a cheer) alternating with hide and seek (the seeker counts with eyes covered,
##               the others run to the braziers and crouch, the seeker visits each spot and finds them)
##   watchman    a slow round of the green with a lantern by the villagers' own walks (folk_stage.gd _green_round), stopping at every
##               second turn to raise it and peer out over the dark
##   fiddler     plays a reel on the Keg's step, rests between tunes: heard (village_audio.gd "fiddle", a phrase after
##               a phrase while he plays, within FIDDLE_HEAR of the camera; 30 Nov, NPC-1: he played in silence)
##   dancer      dances to the fiddle round a small ring, stands and listens when he rests
##   mourner     kneels at the graves, now and then rises and stands a while
##   netmender   mends a net on her knees
##   talk_a/b    two people on logs, in talk: the speaker's hands tell it (and their voice: babble on their turn), the other nods
## Every person: a wave at the wanderer in front and near (more often the better the village regards him), a nod to
## anyone passing, the eclipse (a look up, a hand to the chest), and the alarm (everyone runs for the Keg). Static.
const Cast := preload("res://core/life/village/village_cast.gd")
const More := preload("res://core/life/folk/folk_more.gd")
const Trades := preload("res://core/life/folk/folk_trades.gd")          ## the settlements' routines, reactions and trades (docs/world_aaa/settlements.md)
const VAudio := preload("res://core/life/village/village_audio.gd")     ## the fiddler's reel

const FIDDLE_HEAR := 40.0                  ## the reel is played within this of the camera

const GREEN := Vector2(0.0, 33.0)          ## the green round the spawn brazier
const RING := 4.7                          ## the children's ring: outside the seat logs (3.7 m) and whoever sits on them
const TRACK := 0.5                         ## ... each child half a metre further out than the last


## A walking node of Hearthward's where it is now (village_cast.gd nodes(): they moved with the houses when those grew).
static func node_pos(id: String, fallback: Vector2) -> Vector2:
	return Cast.nodes().get(id, fallback)


static func ring_point(r: float, ang: float) -> Vector2:
	return GREEN + Vector2(cos(ang), sin(ang)) * r


static func init(a: Variant) -> void:
	a.act = "stand"
	a.data["soc_t"] = float(absi(hash(a.id)) % 100) * 0.01


static func tick(a: Variant, dt: float) -> void:
	var ctx: Dictionary = a.ctx
	if bool(ctx.get("alarm", false)):
		_flee(a)
		return
	_social(a, dt)
	if float(ctx.get("eclipse", 0.0)) > 0.5:
		a.has_goal = false
		a.act = "eclipse"
		a.face = float(ctx.get("moon_yaw", 0.0))
		return
	if Trades.routine(a, dt):                    # the night clock's hours (work / gather / sleep) and the foe's reactions
		return
	match String(a.role):
		"sweeper":
			_sweeper(a)
		"porter":
			_shuttle(a, "sack")
		"waterbearer":
			_shuttle(a, "bucket")
		"watchman":
			_watchman(a, dt)
		"fiddler":
			_fiddler(a, dt)
		"dancer":
			_dancer(a, dt)
		"mourner":
			_mourner(a)
		"netmender":
			a.act = "mend"
			a.has_goal = false
		"talk_a", "talk_b":
			_talker(a, dt)
		"drunk", "woodcutter", "smith", "lamplighter", "shepherd", "priest", "guard":
			More.tick(a, dt)
		"kid":
			pass                                     # the game moves the children (Roles.game, run by the stage)
		_:
			Trades.tick(a, dt)                       # trader, stroller, romp, washer, kneeler (folk_trades.gd)


## Everyone runs for the Keg's door when the alarm is up (the Gloom tide); the stage hides whoever arrives.
static func _flee(a: Variant) -> void:
	var door := Trades.refuge(a)
	a.go(door, 3.4, "run")
	if Vector2(a.global_position.x, a.global_position.z).distance_to(door) < 0.5:
		a.hold(true)


## The wave and the nod, decided twice a second (a few distance tests), played as overlays.
static func _social(a: Variant, dt: float) -> void:
	var soc: float = float(a.data.get("soc_t", 0.0)) - dt
	if soc > 0.0:
		a.data["soc_t"] = soc
		return
	a.data["soc_t"] = 0.5
	var ctx: Dictionary = a.ctx
	var pp: Vector3 = ctx.get("player", Vector3.INF)
	var me: Vector3 = (a as Node3D).global_position
	if pp != Vector3.INF and float(a.wave_cd) <= 0.0 and float(a.wave_t) <= 0.0 and String(a.act) != "run" and String(a.act) != "mourn":
		var d := me.distance_to(pp)
		var front: float = (pp - me).normalized().dot(-(a as Node3D).global_basis.z)
		if d < 9.0 and d > 2.0 and front > 0.2:
			# the better the village regards him, the readier the wave (0.3 of the time with no regard, nearly always at full)
			var chance := 0.3 + 0.65 * float(ctx.get("regard", 0.0))
			if randf() < chance:
				if String(a.look.get("r", "")) == "" or String(a.look.get("l", "")) == "":
					a.start_wave()
				else:
					a.start_nod()                 # both hands full (the watchman's staff and lantern, a lamplighter's pole): a nod, not a mute wave
					a.wave_cd = 50.0 + randf() * 40.0
				Trades.greet(a)                   # a word of babble with the wave
			else:
				a.wave_cd = 20.0
	if float(a.nod_t) <= 0.0:
		var now := Time.get_ticks_msec()
		for o: Variant in ctx.get("folk", []):
			if o != a and o.awake and not o.held and (o as Node3D).global_position.distance_to(me) < 2.6 and (o.spd > 0.3 or a.spd > 0.3):
				# (one nod to each in half a minute: two who walk side by side nodded at each other without end)
				var met: Dictionary = a.data.get_or_add("met", {})
				if now < int(met.get(o.id, 0)):
					continue
				met[o.id] = now + 30000
				a.start_nod()
				break


# --- the roles -------------------------------------------------------------------------------------

static func _sweeper(a: Variant) -> void:
	a.has_goal = false
	a.face = float(a.data.get("face", PI))                 # her step's way out (a town's: folk_stage.gd _sweep_face), not always south
	var c := fposmod(float(a._t), 30.0)
	a.act = "sweep" if c < 22.0 else "stand"


## Between two points with a wait at each: `home` (where it starts) and `other` (set by the stage).
static func _shuttle(a: Variant, carry: String) -> void:
	var d: Dictionary = a.data
	var home: Vector2 = d.get("home", Vector2.ZERO)
	var other: Vector2 = d.get("other", home)
	var here := Vector2(a.global_position.x, a.global_position.z)
	var to_other: bool = bool(d.get("to_other", true))
	var tgt := other if to_other else home
	var wait: float = float(d.get("wait", 0.0))
	if wait > 0.0:
		d["wait"] = wait - get_dt(a)
		a.has_goal = false
		a.act = carry                         # (he stands holding it as he carries it: at rest the sack hung through his leg)
		return
	if here.distance_to(tgt) < 0.25:
		d["to_other"] = not to_other
		d["wait"] = 4.0 + float(absi(hash(a.id)) % 5)
		a.has_goal = false
		a.act = carry
		return
	a.go(tgt, 1.15, carry)


static func get_dt(a: Variant) -> float:
	return minf(float((a as Node).get_process_delta_time()), 0.1)


static func _watchman(a: Variant, dt: float) -> void:
	var d: Dictionary = a.data
	var pts: Array = d.get("pts", [])
	var here := Vector2(a.global_position.x, a.global_position.z)
	var stop: float = float(d.get("stop", 0.0))
	if stop > 0.0 or pts.is_empty():
		d["stop"] = stop - dt
		a.has_goal = false
		a.act = "lantern"
		d["len"] = 4.4
		a.face = Trades.face_to(GREEN, here)             # looking outward over the green
		return
	var i: int = int(d.get("i", 0)) % pts.size()
	if here.distance_to(pts[i]) < 0.4:
		d["i"] = i + 1
		if i % 2 == 0:
			d["stop"] = 4.4
		return
	a.go(pts[i], 0.85, "walk")


static func _fiddler(a: Variant, dt: float) -> void:
	a.has_goal = false
	a.act = "fiddle"
	var c := fposmod(float(a._t), 54.0)
	var playing := c < 42.0
	a.phase = move_toward(float(a.phase), 1.0 if playing else 0.0, dt * 0.9)
	a.ctx["music_" + String(a.data.get("group", "h"))] = float(a.phase)
	a.face = float(a.data.get("face", 0.0))
	# the reel, a phrase at a time while the bow is up (each town's fiddler a little higher or lower than Hearthward's)
	var d: Dictionary = a.data
	var left: float = float(d.get("tune", 0.0)) - dt
	if left <= 0.0:
		left = 0.0
		if playing and float(a.phase) > 0.8 and c < 42.0 - VAudio.FIDDLE_LEN * 0.5 and not bool(d.get("hush", false)):
			var cam := (a as Node).get_viewport().get_camera_3d()
			if cam != null and cam.global_position.distance_squared_to((a as Node3D).global_position) < FIDDLE_HEAR * FIDDLE_HEAR:
				var pitch := 1.0 + 0.06 * float(absi(hash(String(d.get("group", "h")))) % 5 - 2)
				VAudio.play("fiddle", (a as Node3D).global_position + Vector3.UP * 1.4, -11.0, pitch)
				left = VAudio.FIDDLE_LEN / pitch
	d["tune"] = left


static func _dancer(a: Variant, dt: float) -> void:
	var d: Dictionary = a.data
	var home: Vector2 = d.get("home", Vector2.ZERO)
	var music: float = float(a.ctx.get("music_" + String(d.get("group", "h")), 0.0))
	if music > 0.5:
		var ang: float = float(d.get("ang", 0.0)) + dt * 0.8
		d["ang"] = ang
		a.goal = home + Vector2(cos(ang), sin(ang)) * 0.9
		a.has_goal = true
		a.speed = 0.75
		a.act = "dance"
	else:
		a.goal = home
		a.has_goal = true
		a.speed = 0.6
		a.act = "stand"
		a.face = float(d.get("face", 0.0))


static func _mourner(a: Variant) -> void:
	a.has_goal = false
	a.face = float(a.data.get("face", 0.0))
	var c := fposmod(float(a._t), 70.0)
	a.act = "mourn" if c < 58.0 else "stand"


## A seated pair: one speaks for a few seconds while the other listens, then they swap.
static func _talker(a: Variant, dt: float) -> void:
	var d: Dictionary = a.data
	a.has_goal = false
	a.act = "sit_talk"
	a.face = float(d.get("face", 0.0))
	d["seat"] = 0.4                             # (the modelled seat log's top: camp_log.glb, 0.38 m)
	if String(a.role) == "talk_a":
		var left: float = float(d.get("turn", 3.0)) - dt
		var a_speaks: bool = bool(d.get("a_speaks", true))
		if left <= 0.0:
			a_speaks = not a_speaks
			left = randf_range(3.5, 7.0)
			d["a_speaks"] = a_speaks
		d["turn"] = left
		a.ctx["talk_" + String(d.get("group", "h"))] = a_speaks
	var speaks: bool = bool(a.ctx.get("talk_" + String(d.get("group", "h")), true)) == (String(a.role) == "talk_a")
	var tgt := 1.0 if speaks else 0.0
	d["talk"] = lerpf(float(d.get("talk", 0.0)), tgt, 1.0 - exp(-4.0 * dt))
	if float(d.talk) > 0.6:
		Trades.babble(a, d, dt, 0.6, -12.0)              # the speaker's voice (30 Nov, NPC-1: they gestured in silence)


# --- the children's games --------------------------------------------------------------------------

## Run by the stage every frame the children are awake. `kids` are the three FolkActors (role "kid"); `g` is the game's
## state (a Dictionary kept by the stage). Tag, then hide and seek, then tag.
static func game(kids: Array, g: Dictionary, dt: float) -> void:
	if bool(kids[0].ctx.get("alarm", false)):
		return
	g["t"] = float(g.get("t", 0.0)) + dt
	if float(kids[0].ctx.get("eclipse", 0.0)) > 0.5:
		for k: Variant in kids:
			k.has_goal = false
			k.act = "eclipse"
			k.face = float(k.ctx.get("moon_yaw", 0.0))
		return
	var mode: String = g.get("mode", "tag")
	if mode == "tag":
		_tag(kids, g, dt)
		if float(g.t) > 70.0:
			g["mode"] = "seek"
			g["t"] = 0.0
			g["stage"] = "count"
			g["spot"] = 0
			g["count"] = 0.0                    # (30 Nov, B2.1: never reset, so from the second round the seeker counted nothing)
	else:
		_seek(kids, g, dt)
		if float(g.t) > 80.0 or String(g.get("stage", "")) == "done":
			g["mode"] = "tag"
			g["t"] = 0.0
			g["it"] = (int(g.get("it", 0)) + 1) % 3
			g["pause"] = 0.0


static func _pos2(k: Variant) -> Vector2:
	return Vector2(k.global_position.x, k.global_position.z)


## The children's ring runs from one side of the market cross round the green to the other: the cross stands on it.
const ARC := Vector2(2.95, 7.85)           ## its ends (rad about GREEN, x to z; the cross lies between them, the other way)
const LEAD := 0.28                         ## a runner heads for a point this far on (rad): it keeps to the ring, not inside it
const START := 1.6                         ## s the one who is it counts before the chase


static func _arc(k: Variant) -> float:
	var at := _pos2(k) - GREEN
	var ang := fposmod(at.angle(), TAU)
	return ang if ang > (ARC.x + ARC.y - TAU) * 0.5 else ang + TAU


## A step along the ring of radius `r` from `k`, `dir` way; from inside it (a hiding place by the fire) first straight out to it.
static func _along(k: Variant, dir: float, r: float) -> Vector2:
	return ring_point(r, clampf(_arc(k) + (dir * LEAD if _pos2(k).distance_to(GREEN) > RING - 0.6 else 0.0), ARC.x, ARC.y))


## Tag: the one who is it runs after the nearest child who did not just tag them; the others run from them along the ring and double
## back past them at its ends. A tag is a cheer, then the tagged child counts while the rest get away (they stood within reach of
## each other as the cheer ended, so the next tag came on the same frame, and the three cheered for ever).
static func _tag(kids: Array, g: Dictionary, dt: float) -> void:
	var it: int = int(g.get("it", 0))
	var pause: float = float(g.get("pause", 0.0))
	if pause > 0.0:
		g["pause"] = pause - dt
		for k: Variant in kids:
			k.has_goal = false
			k.act = "caught"
		if pause - dt <= 0.0:
			g["count_it"] = START
		return
	var chaser: Variant = kids[it]
	var ac := _arc(chaser)
	var counting: float = float(g.get("count_it", 0.0))
	g["count_it"] = counting - dt
	var last: int = int(g.get("last", -1))
	var best := INF
	var prey := -1
	for i in kids.size():
		if i == it:
			continue
		var kid: Variant = kids[i]
		var ak := _arc(kid)
		var gap := absf(ak - ac)
		var run: Dictionary = kid.data
		var dir: float = float(run.get("tag_dir", 1.0 if ak >= ac else -1.0))
		if gap < 1.2 and gap > 0.35 and (ak - ac) * dir < 0.0:
			dir = -dir                                       # running at the one who is it: about turn
		if (ak > ARC.y - 0.2 and dir > 0.0) or (ak < ARC.x + 0.2 and dir < 0.0):
			dir = -dir                                       # the ring's end: back the other way, past them if need be
		run["tag_dir"] = dir
		kid.goal = _along(kid, dir, RING + TRACK * float(i))
		kid.has_goal = true
		kid.speed = 2.7
		kid.act = "run"
		var d2 := _pos2(chaser).distance_to(_pos2(kid))
		if d2 < best and not (i == last and kids.size() > 2):
			best = d2
			prey = i
	if counting > 0.0:
		chaser.has_goal = false
		chaser.act = "count"
		return
	var to := _arc(kids[prey]) - ac
	chaser.goal = _pos2(kids[prey]) if absf(to) < 0.45 else _along(chaser, signf(to), RING + TRACK)
	chaser.has_goal = true
	chaser.speed = 3.0
	chaser.act = "run"
	if best < 0.9:
		g["pause"] = 1.8
		g["last"] = it
		g["it"] = prey


const HIDES := ["brazier_w", "brazier_n", "brazier_e"]                 ## the places by the fire they hide at, each with ...
const HIDES_FROM := ["green_w", "green_n", "green_e"]                  ## ... the walk that leads there: clear of the seat logs

## The inside of the ring, round the brazier: the next step from `here` to `to` that keeps `r` metres off the fire.
static func _round_fire(here: Vector2, to: Vector2, r := 2.2) -> Vector2:
	if Geometry2D.get_closest_point_to_segment(GREEN, here, to).distance_to(GREEN) > 1.4:
		return to
	var at := (here - GREEN).angle()
	return ring_point(r, at + signf(angle_difference(at, (to - GREEN).angle())) * 0.6)


static func _seek(kids: Array, g: Dictionary, dt: float) -> void:
	var it: int = int(g.get("it", 0))
	var seeker: Variant = kids[it]
	var stage: String = g.get("stage", "count")
	var spots: Array = []
	for i in HIDES.size():
		var bp := node_pos(HIDES[i], GREEN)
		spots.append(bp + (node_pos(HIDES_FROM[i], bp) - bp).normalized() * 1.1)
	var hiders: Array = []
	for i in 3:
		if i != it:
			hiders.append(kids[i])
	match stage:
		"count":
			var cp := node_pos("brazier_s", GREEN + Vector2(-0.6, -2.3))
			seeker.face = Trades.face_to(cp, GREEN)
			if _pos2(seeker).distance_to(cp) < 0.5:
				seeker.has_goal = false
				seeker.act = "count"
				g["count"] = float(g.get("count", 0.0)) + dt
			else:
				seeker.go(cp, 2.2, "run")
			for j in hiders.size():
				var h: Variant = hiders[j]
				if _pos2(h).distance_to(spots[j]) < 0.35:
					h.has_goal = false
					h.act = "hide"
					h.face = Trades.face_to(spots[j], GREEN)
				else:
					h.go(spots[j], 3.0, "run")
			if float(g.get("count", 0.0)) > 9.0:
				g["stage"] = "search"
				g["spot"] = 0
				g["wait"] = 0.0
		"search":
			var si: int = int(g.get("spot", 0))
			if si >= spots.size():
				g["stage"] = "found"
				g["wait"] = 0.0
				return
			var sp: Vector2 = spots[si]
			var beside := sp + (GREEN - sp).normalized() * 1.0
			seeker.goal = _round_fire(_pos2(seeker), beside)
			seeker.has_goal = true
			seeker.speed = 1.5
			var close := _pos2(seeker).distance_to(beside) < 0.45
			seeker.act = "stand" if close else "walk"
			if close:
				var w: float = float(g.get("wait", 0.0)) + dt
				g["wait"] = w
				seeker.face = atan2(-(sp.x - seeker.global_position.x), -(sp.y - seeker.global_position.z))
				if w > 2.2:
					var h2: Variant = hiders[si] if si < hiders.size() else null
					if h2 != null:
						h2.act = "caught"
						h2.has_goal = false
					g["wait"] = 0.0
					g["spot"] = si + 1
		"found":
			var w2: float = float(g.get("wait", 0.0)) + dt
			g["wait"] = w2
			for i in 3:
				kids[i].has_goal = false
				kids[i].act = "caught"
			if w2 > 2.5:
				g["stage"] = "done"
