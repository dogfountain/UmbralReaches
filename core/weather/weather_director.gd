extends Node
## THE WEATHER DIRECTOR (Luke, 24 Nov: more frequent, much more impactful, 20+ intense kinds). Schedules the intense weather of
## weather_kinds.gd over the 1.5x Realm and publishes what it does at the camera to WxState. A child of the Weather node
## (core/life/wildlife/weather.gd), which keeps the slow front cycle underneath: the director only RAISES its rain, mist and wind.
##
## An event is a body of weather: a centre, a radius, a life (ease in, hold, ease out). A ROAMING kind starts upwind and crosses the Realm
## (its centre moves, so a storm wall rises on the horizon first, then the lightning, then the rain: you see it coming); a HOME kind
## builds over its region (the Rift's ash, the fen's wisps) and breathes in and out there; a GLOBAL kind (blood moon, aurora, starfall,
## eclipse) is the whole sky. At the camera: weight = envelope x (1 - smoothstep over the distance to the body's edge).
## Slots: one event of each slot at a time ("air", "sky", "ground"), at most two at once, so the night is never a pile of everything.
## THE NIGHT'S PACE (30 Nov, WX-9: a roll every 35-80 s, three at once and 20-75 s of rest per slot kept intense weather over the hub 72 %
## of the night, about seven kinds in 25 minutes: nothing could build and nothing was rare; docs/world_aaa/weather.md's lesson from RDR2
## is regional weather with a rhythm). Each night has a FORECAST (`plan`): four or five MAJOR events (the storms and fronts, MAJOR) placed
## through the night, and in half the nights one sky WONDER (a blood moon, an aurora, a starfall, an eclipse or a void storm), never more;
## between them only the small ground weathers (fog banks, ghost mist, wisps, tremors, locusts) now and then. After any event ends a LULL
## holds every new one off for a while. Simulated (a Python port of this file, 300 seeded nights, camera still: fix log 09): intense
## weather over the hub 49 % of the night (was 74 %), 3.7 kinds a night (was 6.9), a wonder felt in about a third of nights.
## Deterministic per night (the saved night count). Cost: one pass over at most two events, 10 Hz.

const Kinds := preload("res://core/weather/weather_kinds.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const WxLight := preload("res://core/weather/wx_light.gd")

signal ended(id: String)

const TICK := 0.1
const MAX_EVENTS := 2
const FIRST_GAP := 40.0
const SLOTS := ["air", "sky", "ground"]
## the pace (s, before `frequency`): between rolls after one began / after a roll began nothing; a slot's rest after its event; the lull
## after any event ends
const GAP := [30.0, 70.0]
const IDLE := [25.0, 50.0]
const COOL := [30.0, 90.0]
const LULL := [15.0, 45.0]
const MAJORS := [4, 5]                   ## major events a night (either, evenly)
const WONDER_CHANCE := 0.5               ## nights with a sky wonder
const MINOR_CHANCE := 0.9                ## a roll between majors brings a small ground weather this often (else nothing)
const MAJOR := ["thunderstorm", "torrential_rain", "gale", "hailstorm", "monsoon", "tornado", "dry_lightning", "blizzard", "freezing_sleet",
	"dust_storm", "ash_storm", "ember_hail", "fire_sky"]
const WONDERS := ["blood_moon", "aurora_storm", "starfall", "eclipse_storm", "void_storm"]

var events: Array[Dictionary] = []      ## live bodies: {id, c (xz), vel, t, r, life: [in, hold, out], total, env, s, seed}
var over := {"mist": 0.0, "rain": 0.0, "wind": 0.0}   ## what the events ask of the front machinery now (max over events)
var speed := 1.0                        ## time multiplier (tests, trailer)
var weather: Node                       ## the Weather node (wind_dir, gust)
var only: String = ""                   ## debugging: schedule only this kind (--wx-only=<id>)
var frequency := 1.0                    ## x the roll rate (the trailer asks for more)

var plan := {}                          ## the night's forecast: {"majors": [night-clock times, sorted], "wonder": a time (2.0 = none)}
var _rng := RandomNumberGenerator.new()
var _gap := FIRST_GAP
var _lull := 0.0
var _last_clock := -1.0
var _acc := 0.0
var _cool := {"air": 0.0, "sky": 0.0, "ground": 0.0}
var _cam := Vector3.ZERO
var _t := 0.0
var _raw := {}
var _raw_w := {}
var _wn := Vector2(0.8, 0.6)


func setup(w: Node, seed_v: int) -> void:
	name = "WeatherDirector"
	weather = w
	_rng.seed = seed_v * 31 + 7
	WxState.reset()
	_forecast()
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):      # (dev switches: not in a release export)
		if a.begins_with("--wx="):                 # renders and debugging: begin one kind at the camera at once, at its peak
			force(a.trim_prefix("--wx="))
		elif a.begins_with("--wx-only="):
			only = a.trim_prefix("--wx-only=")


func _exit_tree() -> void:
	WxState.reset()


func _process(delta: float) -> void:
	_ease(delta)
	WxLight.step(delta)
	_acc += delta
	if _acc < TICK:
		return
	var dt := _acc * speed
	_acc = 0.0
	_t += dt
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		_cam = cam.global_position
	_age(dt)
	_roll(dt)
	_publish(dt)


## Begin `id` now. `at` is the body's centre (xz); Vector2.INF puts it over the camera (home and roaming alike) at its peak.
func force(id: String, at := Vector2.INF) -> Dictionary:
	if not Kinds.KINDS.has(id):
		return {}
	var ev := _make(id, Vector2(_cam.x, _cam.z) if at == Vector2.INF else at, Vector2.ZERO)
	if at == Vector2.INF:
		ev.t = float(ev.life[0])                  # skip the ease in
		ev.follow = true                          # a forced event rides with the camera and holds its peak (renders, the trailer, debugging)
		if bool(Kinds.f(id, "funnel", false)):
			# a funnel over the camera is no view: it stands 230 m ahead, the storm round it still over you
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			var f := -cam.global_basis.z if cam != null else Vector3(0, 0, -1)
			var f2 := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2(0, -1)
			var r2 := Vector2(-f2.y, f2.x)
			ev.foff = (f2 * cos(0.38) + r2 * sin(0.38)) * 230.0          # a little right of the view's centre
	events.append(ev)
	return ev


## End every live event at once (the weather's own "clear": tests and debugging) and hold the next roll off for `gap` seconds.
## Their weights ease to nothing over WxState's own ease, so no light, fog or sky is left of them.
func clear_events(gap := 240.0) -> void:
	events.clear()
	_gap = maxf(_gap, gap)


func _make(id: String, c: Vector2, vel: Vector2) -> Dictionary:
	var life: Array = Kinds.f(id, "life", [40.0, 90.0, 40.0])
	return {"id": id, "c": c, "vel": vel, "t": 0.0, "r": float(Kinds.f(id, "r", 0.0)), "life": life,
		"total": float(life[0]) + float(life[1]) + float(life[2]), "env": 0.0, "s": 0.0, "seed": _rng.randi(), "bolt_t": _rng.randf_range(2.0, 8.0)}


func _age(dt: float) -> void:
	var i := events.size() - 1
	while i >= 0:
		var e := events[i]
		e.t = float(e.t) + dt
		e.c = (e.c as Vector2) + (e.vel as Vector2) * dt
		if bool(e.get("follow", false)):
			e.c = Vector2(_cam.x, _cam.z)
			e.t = minf(float(e.t), float((e.life as Array)[0]) + 5.0)
		if float(e.t) >= float(e.total):
			var slot := String(Kinds.f(e.id, "slot", "air"))
			_cool[slot] = _rng.randf_range(COOL[0], COOL[1]) / maxf(frequency, 0.1)
			_lull = maxf(_lull, _rng.randf_range(LULL[0], LULL[1]) / maxf(frequency, 0.1))
			ended.emit(e.id)
			events.remove_at(i)
		i -= 1
	for s in SLOTS:
		_cool[s] = maxf(0.0, float(_cool[s]) - dt)
	_lull = maxf(0.0, _lull - dt)


## The night's forecast: MAJORS events spread over the night (each in its own share of it), and a wonder in half the nights.
func _forecast() -> void:
	var n: int = MAJORS[0] if _rng.randf() < 0.5 else MAJORS[1]
	var times: Array[float] = []
	for i in n:
		times.append(_rng.randf_range(0.12 + 0.82 * float(i) / float(n), 0.12 + 0.82 * (float(i) + 0.7) / float(n)))
	plan = {"majors": times, "wonder": _rng.randf_range(0.25, 0.85) if _rng.randf() < WONDER_CHANCE else 2.0}


## The night clock (Reg's while the night runs; else this director's own time over a night's length, so the forecast still comes due).
func _clock() -> float:
	return Reg.clock if Reg.enabled else fposmod(Reg.START_T + _t / Reg.NIGHT_LEN, 1.0)


func _roll(dt: float) -> void:
	var clock := _clock()
	if clock < _last_clock - 0.5:
		_forecast()                                   # the night came round: a new forecast
	_last_clock = clock
	_gap -= dt * frequency
	if _gap > 0.0 or events.size() >= MAX_EVENTS or _lull > 0.0:
		return
	var busy := {}
	for e in events:
		busy[String(Kinds.f(e.id, "slot", "air"))] = true
	var chosen := ""
	if only != "":
		chosen = _pick(Kinds.IDS, busy, clock)
	else:
		var majors: Array = plan.get("majors", [])
		if not majors.is_empty() and clock >= float(majors[0]):
			chosen = _pick(MAJOR, busy, clock)
			if chosen != "":
				majors.pop_front()
		if chosen == "" and clock >= float(plan.get("wonder", 2.0)):
			chosen = _pick(WONDERS, busy, clock)
			if chosen != "":
				plan["wonder"] = 2.0                  # one a night at most
		if chosen == "" and _rng.randf() < MINOR_CHANCE:
			var minors: Array[String] = []
			for id: String in Kinds.IDS:
				if not MAJOR.has(id) and not WONDERS.has(id):
					minors.append(id)
			chosen = _pick(minors, busy, clock)
	_gap = _rng.randf_range(GAP[0], GAP[1]) if chosen != "" else _rng.randf_range(IDLE[0], IDLE[1])
	if chosen != "":
		_begin(chosen)


## A kind from `ids` by weight, among those whose slot is free and rested and whose night window is open; "" when none.
func _pick(ids: Array, busy: Dictionary, clock: float) -> String:
	var pool: Array[String] = []
	var total := 0.0
	for id: String in ids:
		if only != "" and id != only:
			continue
		var slot := String(Kinds.f(id, "slot", "air"))
		if busy.has(slot) or float(_cool[slot]) > 0.0:
			continue
		var win: Array = Kinds.f(id, "night", [])
		if not win.is_empty() and (clock < float(win[0]) or clock > float(win[1])):
			continue
		pool.append(id)
		total += float(Kinds.f(id, "weight", 1.0))
	if pool.is_empty():
		return ""
	var pick := _rng.randf() * total
	for id in pool:
		pick -= float(Kinds.f(id, "weight", 1.0))
		if pick <= 0.0:
			return id
	return pool[0]


func _begin(id: String) -> void:
	var cam2 := Vector2(_cam.x, _cam.z)
	var homes: Array = Kinds.f(id, "home", [])
	var ev: Dictionary
	if bool(Kinds.f(id, "global", false)):
		ev = _make(id, cam2, Vector2.ZERO)
	elif not homes.is_empty():
		# a home kind builds over one of its regions: the nearest to the wanderer four times in ten, any of them otherwise
		var best := Vector2.INF
		var best_d := INF
		var pickc := Vector2.INF
		var tried := 0
		while pickc == Vector2.INF and tried < 6:
			tried += 1
			pickc = Kinds.home_centre(String(homes[_rng.randi() % homes.size()]))
		for h in homes:
			var hc := Kinds.home_centre(String(h))
			if hc != Vector2.INF and hc.distance_to(cam2) < best_d:
				best_d = hc.distance_to(cam2)
				best = hc
		var c := best if (_rng.randf() < 0.4 and best != Vector2.INF) else pickc
		if c == Vector2.INF:
			return
		var r := float(Kinds.f(id, "r", 100.0))
		c += Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * r * 0.25
		var sp := float(Kinds.f(id, "speed", 0.0))
		var ang := _rng.randf() * TAU
		ev = _make(id, c, Vector2(cos(ang), sin(ang)) * sp)
	else:
		# a roaming front: it crosses the Realm from upwind, passing over (or beside) the wanderer at the middle of its life
		var sp := float(Kinds.f(id, "speed", 6.0))
		var wd := Vector2(0.8, 0.6)
		if weather != null:
			var w3: Vector3 = weather.get("wind_dir")
			wd = Vector2(w3.x, w3.z)
		var ang := wd.angle() + _rng.randf_range(-0.9, 0.9)
		var dir := Vector2(cos(ang), sin(ang))
		var life: Array = Kinds.f(id, "life", [40.0, 90.0, 40.0])
		var total := float(life[0]) + float(life[1]) + float(life[2])
		var aim := cam2 + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * (90.0 if _rng.randf() < 0.65 else 320.0)
		ev = _make(id, aim - dir * sp * total * 0.5, dir * sp)
	events.append(ev)


## 0..1 of an event's life.
static func envelope(e: Dictionary) -> float:
	var life: Array = e.life
	var t := float(e.t)
	var a := float(life[0])
	var h := float(life[1])
	var o := float(life[2])
	if t < a:
		var x := clampf(t / maxf(a, 0.01), 0.0, 1.0)
		x = x * x * (3.0 - 2.0 * x)
		return x * x * x if bool(Kinds.f(e.id, "ramp", false)) else x     # a monsoon is a drizzle for a long while, then the sky opens
	if t < a + h:
		return 1.0
	var y := clampf(1.0 - (t - a - h) / maxf(o, 0.01), 0.0, 1.0)
	return y * y * (3.0 - 2.0 * y)


func _publish(_dt: float) -> void:
	var cam2 := Vector2(_cam.x, _cam.z)
	var w := {}
	var best := 0.0
	var dom := ""
	var ov_rain := 0.0
	var ov_mist := 0.0
	var ov_wind := 0.0
	var wind := Vector2.ZERO
	var shear := 0.0
	var gale := 0.0
	var wet := 0.0
	var ice := 0.0
	var sight := 1.0
	var fire := 1.0
	var speed_k := 1.0
	var regen := 1.0
	var dim := 1.0
	var push := 0.0   # (m/s along the wind)
	var cover := 0.0
	var risk := 0.0
	var lightning := false
	var fogd := 0.0
	var fogv := 0.0
	var base_dir := Vector2(0.8, 0.6)
	if weather != null:
		var w3: Vector3 = weather.get("wind_dir")
		base_dir = Vector2(w3.x, w3.z).normalized()
	for e in events:
		var id: String = e.id
		var env := envelope(e)
		var r: float = e.r
		var s := 1.0
		if r > 0.0:
			s = 1.0 - smoothstep(r * 0.55, r * 1.15, cam2.distance_to(e.c))
		e.env = env
		e.s = s
		var we := env * s
		if we <= 0.01:
			continue
		w[id] = we
		if we > best:
			best = we
			dom = id
		var o: Dictionary = Kinds.f(id, "over", {})
		ov_rain = maxf(ov_rain, float(o.get("rain", 0.0)) * env * s)
		ov_mist = maxf(ov_mist, float(o.get("mist", 0.0)) * env * s)
		var wk := float(o.get("wind", 0.0)) * we
		ov_wind = maxf(ov_wind, wk)
		var dir := base_dir
		if (e.vel as Vector2).length_squared() > 1.0 and r > 0.0 and float(Kinds.f(id, "speed", 0.0)) > 4.0:
			dir = (e.vel as Vector2).normalized()
		wind += dir * wk
		shear = maxf(shear, float(Kinds.f(id, "shear", 0.0)) * we)
		gale = maxf(gale, float(Kinds.f(id, "gale", 0.0)) * we)
		wet = maxf(wet, float(Kinds.f(id, "wet", 0.0)) * we)
		ice = maxf(ice, float(Kinds.f(id, "ice", 0.0)) * we)
		var pl: Dictionary = Kinds.f(id, "play", {})
		sight *= lerpf(1.0, float(pl.get("sight", 1.0)), we)
		fire *= lerpf(1.0, float(pl.get("fire", 1.0)), we)
		speed_k *= lerpf(1.0, float(pl.get("speed", 1.0)), we)
		regen *= lerpf(1.0, float(pl.get("regen", 1.0)), we)
		dim *= lerpf(1.0, float(pl.get("dim", 1.0)), we)
		push = maxf(push, float(pl.get("push", 0.0)) * we)
		cover = maxf(cover, float(pl.get("cover", 0.0)) * we)
		fogd = minf(fogd, float(Kinds.f(id, "fogd", 0.0)) * we)
		fogv = maxf(fogv, float(Kinds.f(id, "fogv", 0.0)) * we)
		if Kinds.f(id, "bolt", null) != null:
			var bk: Dictionary = Kinds.f(id, "bolt", {})
			if env > 0.3:
				lightning = lightning or (we > 0.3 and not bool(bk.get("dry", false)))
			risk = maxf(risk, float(bk.get("high", 0.0)) * we)
	over["rain"] = ov_rain
	over["mist"] = ov_mist
	over["wind"] = ov_wind
	_raw_w = w
	var wn := wind.normalized() if wind.length() > 0.01 else base_dir
	_raw = {"active": best, "wind_x": clampf(wind.x, -1.6, 1.6), "wind_y": clampf(wind.y, -1.6, 1.6), "shear": clampf(shear, 0.0, 1.0), "gale": clampf(gale, 0.0, 1.0),
		"wet": clampf(wet, 0.0, 1.3), "ice": clampf(ice, 0.0, 1.0), "sight": clampf(sight, 0.25, 1.6), "fire": clampf(fire, 0.5, 1.3),
		"speed": clampf(speed_k, 0.7, 1.1), "regen": clampf(regen, 0.6, 1.5), "dim": clampf(dim, 0.4, 1.0), "push": Vector3(push, 0.0, 0.0), "cover": clampf(cover, 0.0, 1.0),
		"risk": clampf(risk, 0.0, 1.0), "fogd": fogd, "fogv": fogv}
	_wn = wn
	WxState.dominant = dom
	WxState.lightning_active = lightning


## Every frame: the published numbers follow the 10 Hz targets with a 0.6 s exponential ease (nothing the renderers read ever steps).
func _ease(dt: float) -> void:
	if _raw.is_empty():
		return
	var k := 1.0 - exp(-dt / 0.6)
	# kind weights: ease each toward its target, those absent from the target fall to zero and are dropped
	var wcur: Dictionary = WxState.w
	for id: String in _raw_w:
		wcur[id] = lerpf(float(wcur.get(id, 0.0)), float(_raw_w[id]), k)
	for id: String in wcur.keys():
		if not _raw_w.has(id):
			var v := lerpf(float(wcur[id]), 0.0, k)
			if v < 0.01:
				wcur.erase(id)
			else:
				wcur[id] = v
	WxState.active = lerpf(WxState.active, float(_raw.active), k)
	WxState.wind = WxState.wind.lerp(Vector2(float(_raw.wind_x), float(_raw.wind_y)), k)
	WxState.shear = lerpf(WxState.shear, float(_raw.shear), k)
	WxState.gale = lerpf(WxState.gale, float(_raw.gale), k)
	WxState.wet = lerpf(WxState.wet, float(_raw.wet), k)
	WxState.ice = lerpf(WxState.ice, float(_raw.ice), k)
	# what it does to play it does to a wanderer who stands in it: in a room, a cave or a hall (WxState.shelter) none of it reaches him
	# (a fog bank on the hill blinded the hollowed in a torchlit hall 30 m under it, a blizzard slowed his walk in the tavern)
	var out := 1.0 - WxState.shelter
	WxState.sight = lerpf(WxState.sight, lerpf(1.0, float(_raw.sight), out), k)
	WxState.fire_reach = lerpf(WxState.fire_reach, lerpf(1.0, float(_raw.fire), out), k)
	WxState.speed = lerpf(WxState.speed, lerpf(1.0, float(_raw.speed), out), k)
	WxState.regen = lerpf(WxState.regen, lerpf(1.0, float(_raw.regen), out), k)
	WxState.dim = lerpf(WxState.dim, float(_raw.dim), k)
	WxState.cover_needed = lerpf(WxState.cover_needed, float(_raw.cover), k)
	WxState.strike_risk = lerpf(WxState.strike_risk, float(_raw.risk), k)
	WxState.fog_depth = lerpf(WxState.fog_depth, float(_raw.fogd), k)
	WxState.fog_vol = lerpf(WxState.fog_vol, float(_raw.fogv), k)
	var pm := _wn * float((_raw.push as Vector3).length()) * out
	WxState.push = WxState.push.lerp(Vector3(pm.x, 0.0, pm.y), k)


## The events that throw lightning (an array of the live dictionaries; the renderer's bolt system picks among them).
func bolt_events() -> Array:
	var out := []
	for e in events:
		if Kinds.f(e.id, "bolt", null) != null and float(e.env) > 0.25:
			out.append(e)
	return out


## The strongest storm wall to draw on the horizon: {dir (xz), width (rad), k, id} or an empty dictionary. Only a body that is not yet over you.
func storm_wall() -> Dictionary:
	var best := {}
	var best_k := 0.0
	var cam2 := Vector2(_cam.x, _cam.z)
	for e in events:
		var wall := float((Kinds.f(e.id, "sky", {}) as Dictionary).get("wall", 0.0))
		if wall <= 0.0 or float(e.r) <= 0.0:
			continue
		var d := cam2.distance_to(e.c)
		var k := float(e.env) * wall * (1.0 - float(e.s)) * (1.0 - smoothstep(900.0, 1500.0, d))
		if k > best_k:
			best_k = k
			var to := ((e.c as Vector2) - cam2)
			best = {"dir": to.normalized() if to.length() > 0.1 else Vector2.RIGHT, "width": clampf(atan2(float(e.r), maxf(d, 1.0)), 0.25, 1.4), "k": k, "id": e.id, "dist": d}
	return best
