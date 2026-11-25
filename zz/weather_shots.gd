extends "res://zz/vista_shots.gd"
## Every weather kind at its peak from one stand-off view, one run (Luke, 24 Nov: "show me the weather"). Windowed (through
## tools/run_capture.sh):
##   godot --path . res://zz/weather_shots.tscn -- --out=<dir> --tag=wx --stand=name:tx:tz:ty:dist:up:yawdeg [--only=a,b] [--hold=s]
##     [--no-event]
## For each kind in WeatherKinds.KINDS (or --only), the director's events are cleared and the kind is forced over the camera at its
## peak, held --hold seconds (default 7: rain, flakes and the sky settle), then the still is saved as <kind>_<tag>.png. A kind that throws
## lightning gets a strike in view a moment before the still (in play they land in view most of the time, but a still is one frame);
## starfall gets a meteor coming down in view and the still is taken just after it lands. --no-event leaves the timing to chance.

const Kinds := preload("res://core/weather/weather_kinds.gd")
const WEATHER_SCRIPT := "res://core/life/wildlife/weather.gd"
const RL := preload("res://core/world/realm/realm_land.gd")

var _kinds: Array = []
var _last := -1
var _since := 0
var _hold_frames := 420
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
		elif a == "--no-event":
			_events = false
		elif a.begins_with("--preset="):
			Settings.quality_preset = int(a.trim_prefix("--preset="))      # in memory only (never saved)
	_kinds = only.split(",") if only != "" else Kinds.KINDS.keys()
	var base: Array = views[0] if not views.is_empty() else []
	views.clear()
	for k: String in _kinds:
		var v := base.duplicate()
		v[0] = k
		views.append(v)


func _hold() -> void:
	super._hold()
	if i < 0 or i >= views.size():
		return
	var kind := String(views[i][0])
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
		var d: Variant = _director()
		if d != null:
			(d.events as Array).clear()
			d.only = kind                    # no other kind rolled in while this one is held
			d.force(kind)
		print("WXSHOT %s forced (director %s)" % [kind, d != null])
	_since += 1
	if _events:
		var w: Variant = _weather()
		var b: Variant = w.get("wx_bolts") if w != null else null
		if b != null and cam != null:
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
	if _since < _hold_frames and wait < 2:
		wait = 2


func _weather() -> Variant:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == WEATHER_SCRIPT:
			return n
	return null


func _director() -> Variant:
	var w: Variant = _weather()
	return w.get("director") if w != null else null
