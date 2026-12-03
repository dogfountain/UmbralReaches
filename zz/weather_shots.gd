extends "res://zz/vista_shots.gd"
## Every weather kind at its peak from one stand-off view, one run (Luke, 24 Nov: "show me the weather"). Windowed:
##   tools/run_capture.sh godot --path . res://zz/weather_shots.tscn -- --out=<dir> --tag=wx --stand=name:tx:tz:ty:dist:up:yawdeg [--only=a,b] [--hold=s]
##     [--preset=0|1|2] [--no-event]
## For each kind in WeatherKinds.KINDS (or --only), the director's events are cleared and the kind is forced over the camera at its
## peak (no other kind rolled in while it is held), held --hold seconds (default 7: rain, flakes and the sky settle), then the still is
## saved as <kind>_<tag>.png. The weather's lens layer (drops, frost, tint) stays shown. A kind that throws lightning gets a strike in view
## and the still is taken at its return stroke (in play strikes land in view most of the time, but a still is one frame); dry lightning
## strikes a tree when one stands near; starfall gets a meteor coming down in view, the still 0.35 s after it lands. --no-event leaves
## the timing to chance. --preset sets the quality preset in memory (never saved).
##
## WHAT THE WEATHER LEAVES (core/weather/cover_sim.gd, docs/world_aaa/weather_world.md): with --build=<minutes> each kind is shot three
## times instead: <kind>_built after it has held over bare ground for that many in-game minutes (the cover's clock fast-forwarded by
## --ff=<x>, default 40), <kind>_close a close-up of the ground at --close=x:z (default: the stand's target) while the wanderer walks
## across it (prints, the trail, splashes), and <kind>_after once the weather has gone and --after=<minutes> in-game minutes have passed.
##   tools/run_capture.sh godot --path . res://zz/weather_shots.tscn -- --out=<dir> --tag=c --stand=hearthward:0:33:3:42:9:200 \
##       --only=blizzard,ash_storm,torrential_rain --build=6 --after=8

const Kinds := preload("res://core/weather/weather_kinds.gd")
const WEATHER_SCRIPT := "res://core/life/wildlife/weather.gd"
const CoverSim := preload("res://core/weather/cover_sim.gd")
const RL := preload("res://core/world/realm/realm_land.gd")

var _kinds: Array = []
var _last := -1
var _since := 0
var _hold_frames := 420
var _build := 0.0
var _after := 8.0
var _ff := 40.0
var _close := Vector2.INF
var _t0 := 0.0
var _need := 0.0
var _events := true
var _lens: CanvasLayer
var _land_ms := -1
var _fall_from := 0


func _ready() -> void:
	super._ready()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a.begins_with("--hold="):
			_hold_frames = int(float(a.trim_prefix("--hold=")) * 60.0)
		elif a.begins_with("--build="):
			_build = float(a.trim_prefix("--build="))
		elif a.begins_with("--after="):
			_after = float(a.trim_prefix("--after="))
		elif a.begins_with("--ff="):
			_ff = float(a.trim_prefix("--ff="))
		elif a.begins_with("--close="):
			var g := a.trim_prefix("--close=").split(":")
			_close = Vector2(float(g[0]), float(g[1]))
		elif a == "--no-event":
			_events = false
		elif a.begins_with("--preset="):
			Settings.quality_preset = int(a.trim_prefix("--preset="))      # in memory only (never saved)
	_kinds = only.split(",") if only != "" else Kinds.KINDS.keys()
	var bases: Array = views.duplicate()
	var base: Array = views[0] if not views.is_empty() else []
	views.clear()
	for k: String in _kinds:
		if _build <= 0.0:
			# every --stand in turn (two stands: <kind>_<stand>; one: <kind>, as before)
			for bs: Array in bases:
				var v := bs.duplicate()
				v[0] = k if bases.size() == 1 else "%s_%s" % [k, bs[0]]
				v.append(k)                      # v[5]: the kind (the name carries the stand)
				views.append(v)
			continue
		var vb := base.duplicate()
		vb[0] = k + "_built"
		views.append(vb)
		var tgt: Vector3 = base[2]
		var c := _close if _close != Vector2.INF else Vector2(tgt.x, tgt.z)
		views.append([k + "_close", Vector3(c.x, 3.2, c.y), Vector3(c.x, 0.0, c.y), 2.2, float(base[4])])
		var va := base.duplicate()
		va[0] = k + "_after"
		views.append(va)


func _hold() -> void:
	super._hold()
	if i < 0 or i >= views.size():
		return
	var name_i := String(views[i][0])
	var kind_i := String(views[i][5]) if (views[i] as Array).size() > 5 else name_i
	var now := Time.get_ticks_msec() * 0.001
	# free_shots hides every canvas layer (the HUD) each frame: the weather's lens (drops, frost, tint) is part of the look
	if _lens == null:
		var found := get_tree().root.find_children("WeatherLens", "CanvasLayer", true, false)
		if not found.is_empty():
			_lens = found[0]
	if _lens != null and not _lens.visible:
		_lens.visible = true
	if i != _last:
		_last = i
		_since = 0
		_t0 = now
		var d: Variant = _director()
		var cs: Node = CoverSim.live
		if _build <= 0.0:
			if d != null:
				(d.events as Array).clear()
				d.only = kind_i                  # no other kind rolled in while this one is held
				d.force(kind_i)
			print("WXSHOT %s forced (director %s)" % [name_i, d != null])
		elif name_i.ends_with("_built"):
			var kind := name_i.trim_suffix("_built")
			if d != null:
				(d.events as Array).clear()
				d.force(kind)
			if cs != null:
				cs.wipe()
				cs.speed = _ff
			_need = maxf(_build * 60.0 / _ff, 3.0)
			print("WXSHOT %s building %.1f min (cover %s)" % [kind, _build, cs != null])
		elif name_i.ends_with("_close"):
			if cs != null:
				cs.speed = 1.0
			_need = 4.0
		elif name_i.ends_with("_after"):
			if d != null:
				(d.events as Array).clear()
			if cs != null:
				cs.speed = _ff
			_need = maxf(_after * 60.0 / _ff, 3.0)
	_since += 1
	if _build > 0.0 and name_i.ends_with("_close") and p != null:
		# the wanderer walks across the close-up, back and forth, so the ground takes his prints, trail and splashes
		var tgt: Vector3 = views[i][2]
		var yaw := deg_to_rad(float(views[i][4]))
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		var ph := fmod((now - _t0) / 3.0, 2.0)
		var k := ph if ph < 1.0 else 2.0 - ph
		var at := tgt + side * lerpf(-3.5, 3.5, k) + Vector3(sin(yaw), 0.0, cos(yaw)) * 0.8
		p.global_position = Vector3(at.x, _ground(at.x, at.z) + 0.05, at.z)
		p.velocity = Vector3.ZERO
	if _build <= 0.0 and _events:
		_peak_event(kind_i)
	var done_k := (now - _t0) >= _need if _build > 0.0 else _since >= _hold_frames
	if not done_k and wait < 2:
		wait = 2


## A strike in view for the kinds that throw lightning (the still at its return stroke), a meteor coming down for starfall.
func _peak_event(kind: String) -> void:
	var w: Variant = _weather()
	var b: Variant = w.get("wx_bolts") if w != null else null
	if b == null or cam == null:
		return
	var f := -cam.global_basis.z
	f.y = 0.0
	f = f.normalized()
	var side := Vector3(-f.z, 0.0, f.x)
	if kind == "starfall":
		if _since == _hold_frames:
			var at := cam.global_position + f * 75.0 + side * 12.0
			at.y = RL.height_at(at.x, at.z)
			_land_ms = -1
			_fall_from = int(b.get("landed_ms"))
			b.fall_meteor(at, false, 2.0)
		# hold the still until 0.35 s after it lands (the flash dying, the fireball, the ring)
		if _since >= _hold_frames and int(b.get("landed_ms")) != _fall_from:
			if _land_ms < 0:
				_land_ms = Time.get_ticks_msec()
			if Time.get_ticks_msec() - _land_ms < 350:
				wait = 2
		elif _since >= _hold_frames and _since < _hold_frames + 600:
			wait = 2
	elif Kinds.f(kind, "bolt", null) != null and _since > _hold_frames + 1:
		# the still at the return stroke (0.13-0.2 s after the strike: the frame read back is the last one drawn)
		if Time.get_ticks_msec() - _land_ms < 150:
			wait = 2
	elif Kinds.f(kind, "bolt", null) != null and _since == _hold_frames + 1:
		_land_ms = Time.get_ticks_msec()
		wait = 2
		var bk: Dictionary = Kinds.f(kind, "bolt", {})
		var at2 := cam.global_position + f * 130.0 - side * 30.0
		at2.y = RL.height_at(at2.x, at2.z)
		var tr: Node = b.get("trees")
		var ti: int = tr.near(Vector2(at2.x, at2.z), 60.0) if kind == "dry_lightning" and tr != null else -1
		if ti >= 0:
			tr.strike(ti, bk.get("col", Color(1.4, 1.1, 0.8)))
		else:
			b.strike(at2, bk.get("col", Color(0.85, 0.9, 1.4)), {})


func _weather() -> Variant:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == WEATHER_SCRIPT:
			return n
	return null


func _director() -> Variant:
	var w: Variant = _weather()
	return w.get("director") if w != null else null
