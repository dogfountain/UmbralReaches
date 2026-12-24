extends Node
## THE WIND DRIVER (Luke, 24 Nov: "confirm the weather changes the way trees and grass sway"; "if animations are not as smooth as butter, you
## must send back"). Turns the Weather node's gust and the director's gales and shears into the project's wind shader globals every
## frame, EASED, so nothing steps and nothing pops when the weather changes:
##   wind_dir         eased by angle (about 3 s), so a veering wind turns the whole field smoothly
##   wind_strength    0 calm .. 1 gale: rises with a 1.6 s time constant, falls with 3 s (a gust arrives faster than it leaves)
##   wind_gust        y = the gusts' travel in metres, INTEGRATED here from the eased speed (so nothing jumps when the speed changes):
##                    the clock a limb or a blade swings by; x = the same for the waves that run over the land, whose phase is
##                    dot(pos, wind_dir) - x: as the wind veers it takes up what the turn adds at the camera (metres from the map's
##                    middle x the turn: at 600 m a slow veer ran the waves upwind, a storm's threw them at 19 m/s).
##   wind_drift       the air's own travel over the land (a vector, integrated here): the gust fronts' place
##   wind_turbulence  0..1, eased
##   wx_shear         0..1, eased (a hard crest running down the wind)
## Also publishes the eased values in WxState (dir, strength) for the particles, the fires and the cloth. A global is written only on a frame
## in which it moved (the gust field moves every frame: two vec2). Child of the Weather node; follows it. Load by path.

const WxState := preload("res://core/weather/wx_state.gd")

var weather: Node

var _ang := 0.6435                         ## atan2(0.6, 0.8): the foliage's old fixed wind
var _str := 0.2
var _turb := 0.1
var _shear := 0.0
var _clock := 0.0
var _drift := Vector2.ZERO                 ## how far the air has gone over the land (m): the gust fronts ride on it (wind.gdshaderinc wx_gust_at)
const GUST_SPAN := 24.0 * 64.0             ## m the fronts' pattern repeats over (WX_GUST_CELL x 64)
var _veer := 0.0                           ## what the wind's turns have added to a wave's phase at the camera (m)
var _sent_dir := Vector2(9.0, 9.0)
var _sent_str := -1.0
var _sent_turb := -1.0
var _sent_shear := -1.0


func _process(delta: float) -> void:
	if weather == null or delta <= 0.0:
		return
	var gust := float(weather.get("gust"))
	var want_s := clampf(0.2 + (gust - 0.2) * 0.55, 0.0, 1.0)
	want_s = maxf(want_s, WxState.gale * 0.95)
	var wd: Vector3 = weather.get("wind_dir")
	var base := Vector2(wd.x, wd.z)
	if base.length_squared() < 0.0001:
		base = Vector2(0.8, 0.6)
	base = base.normalized()
	var ew := WxState.wind
	var want_d := base
	if ew.length() > 0.05:
		want_d = base.lerp(ew.normalized(), clampf(ew.length() * 0.7, 0.0, 0.85)).normalized()
	_ang = lerp_angle(_ang, want_d.angle(), 1.0 - exp(-delta / 3.0))
	_str = lerpf(_str, want_s, 1.0 - exp(-delta / (1.6 if want_s > _str else 3.0)))
	var want_t := clampf(0.1 + WxState.shear * 0.5 + maxf(_str - 0.2, 0.0) * 0.7, 0.0, 1.0)
	_turb = lerpf(_turb, want_t, 1.0 - exp(-delta / 2.0))
	_shear = lerpf(_shear, WxState.shear, 1.0 - exp(-delta / 1.2))
	var speed := 2.4 * (0.6 + 2.0 * _str) * (1.0 + 0.5 * _shear)
	_clock = fposmod(_clock + speed * delta, 100000.0)
	var dir := Vector2(cos(_ang), sin(_ang))
	_drift = (_drift + dir * speed * 1.5 * delta).posmod(GUST_SPAN)        # (a front outruns the ripples inside it)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_veer += Vector2(cam.global_position.x, cam.global_position.z).dot(dir - WxState.dir)
	WxState.dir = dir
	WxState.strength = _str
	WxState.turbulence = _turb
	if dir.distance_squared_to(_sent_dir) > 1e-7:
		_sent_dir = dir
		RenderingServer.global_shader_parameter_set("wind_dir", dir)
	if absf(_str - _sent_str) > 1e-5:
		_sent_str = _str
		RenderingServer.global_shader_parameter_set("wind_strength", _str)
	if absf(_turb - _sent_turb) > 1e-5:
		_sent_turb = _turb
		RenderingServer.global_shader_parameter_set("wind_turbulence", _turb)
	if absf(_shear - _sent_shear) > 1e-5:
		_sent_shear = _shear
		RenderingServer.global_shader_parameter_set("wx_shear", _shear)
	RenderingServer.global_shader_parameter_set("wind_gust", Vector2(_clock + _veer, _clock))
	RenderingServer.global_shader_parameter_set("wind_drift", _drift)


func _exit_tree() -> void:
	# the calm night's own wind again, as the project's defaults
	RenderingServer.global_shader_parameter_set("wind_dir", Vector2(0.8, 0.6))
	RenderingServer.global_shader_parameter_set("wind_strength", 0.2)
	RenderingServer.global_shader_parameter_set("wind_turbulence", 0.1)
	RenderingServer.global_shader_parameter_set("wx_shear", 0.0)
	RenderingServer.global_shader_parameter_set("wind_gust", Vector2.ZERO)
