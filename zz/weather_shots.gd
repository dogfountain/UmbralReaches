extends "res://zz/vista_shots.gd"
## Every weather kind at its peak from one stand-off view, one run (Luke, 24 Nov: "show me the weather"). Windowed:
##   godot --path . res://zz/weather_shots.tscn -- --out=<dir> --tag=wx --stand=name:tx:tz:ty:dist:up:yawdeg [--only=a,b] [--hold=s]
## For each kind in WeatherKinds.KINDS (or --only), the director's events are cleared and the kind is forced over the camera at its
## peak, held --hold seconds (default 7: rain, flakes and the sky settle), then the still is saved as <kind>_<tag>.png.

const Kinds := preload("res://core/weather/weather_kinds.gd")
const WEATHER_SCRIPT := "res://core/life/wildlife/weather.gd"

var _kinds: Array = []
var _last := -1
var _since := 0
var _hold_frames := 420


func _ready() -> void:
	super._ready()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a.begins_with("--hold="):
			_hold_frames = int(float(a.trim_prefix("--hold=")) * 60.0)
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
	if i != _last:
		_last = i
		_since = 0
		var d: Variant = _director()
		if d != null:
			(d.events as Array).clear()
			d.force(String(views[i][0]))
		print("WXSHOT %s forced (director %s)" % [views[i][0], d != null])
	_since += 1
	if _since < _hold_frames and wait < 2:
		wait = 2


func _director() -> Variant:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == WEATHER_SCRIPT:
			return n.get("director")
	return null
