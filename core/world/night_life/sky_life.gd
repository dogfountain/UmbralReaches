extends Node
## THE LIVING SKY (the vortex sky shader's new terms, world/sky/vortex.gdshader). Set once or twice a second; per frame only the
## cloud deck's drift (one global):
##   MOON PHASE      eight nights to a cycle, tied to the saved night count (Days.current()): night 0 is a full moon, then it
##                   wanes to a new moon on night 4 and waxes again. The disc is drawn as a lit sphere (the terminator by
##                   a dot product) and the moon's light scales with it (0.6 of the full at a new moon): the dark nights
##                   are darker, and every landmark shines the more.
##   ECLIPSE SKY     during the eclipse (night_registry gain_mul) the disc, corona and streaks fall to a tenth and turn copper,
##                   the stars and the constellations come up half again, the aurora swells.
##   CONSTELLATIONS  five patterns of the Realm's own lore (the Lantern, the Crown, the Bell, the Anchor, the Long Road) baked once into
##                   a small equirect texture (stars and faint lines): the sky pass pays one texture fetch.
##   AURORA NIGHTS   the veils' strength is a hash of the night count: some nights a faint thread, some a great curtain.
##   CLOUD           a deck of cloud overhead: a base cover a hash of the night count, raised by the weather's mist and rain, lit by the
##                   moon and stained warm from below over the fires on the ground (the six strongest within 260 m, their directions
##                   given as globals), darkening the stars behind it. (24 Dec) Its shape and drift are the ground's cloud shadows'
##                   (night_air.gd _sky_deck writes `sky_cloud_off`), and both take one cover from here: Reg.cloud_sky / cloud_land.
## Settings.night_life off puts every term back to the old sky. Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Days := preload("res://core/story/days.gd")
const WxState := preload("res://core/weather/wx_state.gd")

const CYCLE_NIGHTS := 8
const FIRE_R := 260.0
const COPPER := Vector3(1.0, 0.42, 0.22)
const LAND_RAIN_COVER := 0.45             ## the shadows a rain front's deck throws at most (a director's weather says its own): the thin places still let the moon down

## [name, azimuth, elevation (degrees; azimuth 0 is north, the vortex), stars [x, y] in degrees about the centre, lines [a, b]]
const SHAPES := [
	["lantern", 118.0, 48.0, [[0, 7], [-3, 4], [3, 4], [-3, 0], [3, 0], [-4, -4], [4, -4], [0, -7]], [[0, 1], [0, 2], [1, 3], [2, 4], [3, 5], [4, 6], [5, 6], [5, 7], [6, 7]]],
	["crown", 205.0, 56.0, [[-8, -2], [-4, 2], [0, -1], [4, 2], [8, -2], [0, -5]], [[0, 1], [1, 2], [2, 3], [3, 4], [2, 5]]],
	["bell", 270.0, 38.0, [[0, 8], [-4, 2], [4, 2], [-6, -4], [6, -4], [0, -6]], [[0, 1], [0, 2], [1, 3], [2, 4], [3, 5], [4, 5]]],
	["anchor", 160.0, 30.0, [[0, 8], [0, 2], [0, -5], [-6, -2], [6, -2], [-3, 5], [3, 5]], [[0, 1], [1, 2], [2, 3], [2, 4], [5, 6]]],
	["road", 312.0, 62.0, [[-9, -4], [-5, 1], [-1, -2], [3, 3], [7, 0], [10, 5]], [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5]]],
]

var env: Environment
var moon: DirectionalLight3D
var _mat: ShaderMaterial
var _tex: ImageTexture
var _tick := 0.0
var _cloud := 0.0
var _cloud_goal := 0.0
var _cloud_set := false                   ## the first cover is taken at once (it grew from a bare sky at every load)
var _weather: Variant
var _fire := PackedVector4Array()
var _night := -1
var _clock := 0.0
var _surge_next := 420.0                  ## seconds of the run until the next aurora surge
var _surge_t := -1.0                      ## seconds into a surge (-1: none)


func _ready() -> void:
	_tick = TickPhase.first(self, 0.5)
	_fire.resize(6)
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		_mat = env.sky.sky_material as ShaderMaterial
	if _mat == null:
		return
	_tex = _bake()
	_mat.set_shader_parameter("constellations", _tex)
	_set_stars()


func _process(delta: float) -> void:
	if _mat == null:
		return
	_clock += delta
	if Reg.enabled and _cloud != _cloud_goal:
		# (24 Dec: written as it moves; at the half-second tick alone a front's cloud closed in visible steps)
		_cloud = lerpf(_cloud, _cloud_goal, 1.0 - exp(-0.15 * delta))
		if absf(_cloud - _cloud_goal) < 0.0005:
			_cloud = _cloud_goal
		Reg.cloud_sky = _cloud
		_g("cloud_cover", _cloud)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.5)
	if not Reg.enabled:
		_reset()
		return
	var n := Days.current()
	var e := clampf((Reg.gain_mul - 1.0) / 0.55, 0.0, 1.0)
	# the phase and the light it gives
	var phase := fposmod(float(n) / float(CYCLE_NIGHTS) + 0.5, 1.0)
	var bright := 0.5 - 0.5 * cos(phase * TAU)
	Reg.moon_gain = lerpf(0.6, 1.0, bright)
	_g("moon_phase", phase)
	_g("moon_glow", lerpf(1.0, 0.08, e))
	# (24 Dec) the disc takes the weather's colour as its light does (a blood moon's light was red under a silver moon; dust and ash turn it amber)
	var lt := Reg.light_tint
	_g("moon_tint", (Vector3(lt.r, lt.g, lt.b) / maxf(maxf(lt.r, lt.g), maxf(lt.b, 0.01))).lerp(COPPER, e).snappedf(0.004))
	_g("const_vis", (1.0 + 0.6 * e + 0.4 * float(Reg.fx.frost)) * (1.0 - 0.9 * float(Reg.fx.fogbound)))
	if n != _night:
		_night = n
	# the aurora of the night and the cloud of the night
	var aur := 0.3 + 0.7 * fposmod(sin(float(n) * 12.9898) * 43758.5453, 1.0)       # (0.5-1.8 outshone the landmarks' fires: the sky stays behind them)
	# an aurora SURGE every seven to fourteen minutes: the veils swell over fifteen seconds, hold, and ease away over twenty-five (a moment of the sky)
	var surge := 0.0
	if _surge_t >= 0.0:
		_surge_t += 0.5
		surge = smoothstep(0.0, 15.0, _surge_t) * (1.0 - smoothstep(55.0, 80.0, _surge_t))
		if _surge_t > 80.0:
			_surge_t = -1.0
			_surge_next = _clock + randf_range(420.0, 840.0)
	elif _clock > _surge_next and e < 0.1:
		_surge_t = 0.0
		Events.toast.emit("The sky ripples with light")
	_g("aurora", aur * (1.0 + 0.6 * e + 1.4 * surge + 0.5 * float(Reg.fx.frost)))
	# (24 Dec) the night's own cloud: from a few wisps to broken cloud. Under 0.4 the old deck drew nothing at all, so most nights had none;
	# a weather with a clear sky of its own (the aurora, the falling stars: cover under the clear night's 0.2) takes it away
	var said := float(WxState.light.get("cloud_cover", 0.2))
	var base := (0.16 + 0.24 * fposmod(sin(float(n) * 78.233) * 43758.5453, 1.0)) * clampf(said / 0.2, 0.0, 1.0)
	var wet := 0.0
	var deck := 0.0
	_weather = Reg.weather(get_tree())
	if _weather != null:
		var st: Dictionary = _weather.get("state")
		wet = float(st.get("mist", 0.0)) * 0.45 + float(st.get("rain", 0.0)) * 0.6
		# rain falls from a deck (14 Dec, the visual audit 9: a shower at rain 0.13 gave the sky 0.08 of cover, and the rain fell out
		# of a field of stars): any rain worth seeing closes most of the sky
		deck = smoothstep(0.02, 0.15, float(st.get("rain", 0.0))) * 0.9
	# and the director's weathers (WxState.light, the contract NightAir's cloud shadows already read: a thunderstorm 0.88, a blizzard
	# 0.8 against a clear night's 0.2) never reached the sky's own deck
	var own := said if said > 0.2 else 0.0
	_cloud_goal = clampf(maxf(maxf(base + wet + 0.8 * float(Reg.fx.fogbound) + 0.5 * float(Reg.fx.sleet) + 0.3 * float(Reg.fx.windstorm), deck), own), 0.0, 1.0)
	if not _cloud_set:
		_cloud_set = true
		_cloud = _cloud_goal
		Reg.cloud_sky = _cloud
		_g("cloud_cover", _cloud)
	Reg.cloud_land = minf(_cloud, maxf(own, LAND_RAIN_COVER))
	_fires()


## The six strongest fires within reach, as directions from the camera.
func _fires() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var best := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for j in 6:
		_fire[j] = Vector4(0, 1, 0, 0)
	for i in Reg.rows_near(cp, FIRE_R):
		if Reg.on[i] == 0 or int(Reg.kind[i]) != Reg.Kind.FIRE:
			continue
		var d: Vector3 = (Reg.pos[i] as Vector3) - cp
		var dist := d.length()
		if dist > FIRE_R or dist < 8.0:
			continue
		var s := clampf(float(Reg.gain[i]) * (1.0 - dist / FIRE_R) * 0.9 * (1.0 + float(Reg.boost[i])), 0.0, 1.2)
		# keep the six strongest (a small insertion)
		for j in 6:
			if s > float(best[j]):
				var k := 5
				while k > j:
					best[k] = best[k - 1]
					_fire[k] = _fire[k - 1]
					k -= 1
				best[j] = s
				var dn := d / dist
				_fire[j] = Vector4(dn.x, dn.y, dn.z, s)
				break
	for j in 6:
		_g("fire%d" % j, _fire[j])


## A living term of the sky, as its global (sky_<name>, project.godot): a material uniform written made QUALITY re-bake the
## radiance cubemap in one frame, and the cubemap pass reads none of these (Living Night costs, 21 Nov). Only on change.
var _gv := {}


func _g(nm: String, v: Variant) -> void:
	if _gv.has(nm) and _gv[nm] == v:
		return
	_gv[nm] = v
	RenderingServer.global_shader_parameter_set(StringName("sky_" + nm), v)


func _reset() -> void:
	_g("moon_phase", 0.5)
	_g("moon_glow", 1.0)
	_g("moon_tint", Vector3(1, 1, 1))
	_g("aurora", 1.0)
	_g("cloud_cover", 0.0)
	_cloud_set = false
	Reg.cloud_land = -1.0
	_g("const_vis", 0.0)
	Reg.moon_gain = 1.0


## The constellations' stars, drawn by the sky shader itself (30 Nov, the visuals audit VIS-10 / the tour's TOUR-11): in the 512 x 256
## equirect a star was a 0.7 degree texel, a 12-pixel soft square on screen. Each shape's centre and reach (const_shape: direction,
## cos of its radius), its stars (const_star: direction, magnitude) and where they sit in that list (const_span: first, count).
## Written once, beside the texture (a sky uniform written re-bakes the radiance: this is the same one frame as before).
func _set_stars() -> void:
	var shapes := PackedVector4Array()
	var stars := PackedVector4Array()
	var spans := PackedVector2Array()
	for shape: Array in SHAPES:
		var c_az: float = shape[1]
		var c_el: float = shape[2]
		var pts: Array = shape[3]
		var first := stars.size()
		var reach := 0.0
		var centre := _dir(c_az, c_el)
		for i in pts.size():
			var p: Array = pts[i]
			var el := c_el + float(p[1])
			var az := c_az + float(p[0]) / maxf(cos(deg_to_rad(el)), 0.2)
			var d := _dir(az, el)
			reach = maxf(reach, centre.angle_to(d))
			stars.append(Vector4(d.x, d.y, d.z, 1.0 if i % 3 == 0 else 0.7))
		spans.append(Vector2(first, pts.size()))
		shapes.append(Vector4(centre.x, centre.y, centre.z, cos(reach + deg_to_rad(1.5))))
	_mat.set_shader_parameter("const_shape", shapes)
	_mat.set_shader_parameter("const_star", stars)
	_mat.set_shader_parameter("const_span", spans)


## Azimuth (degrees, 0 = north, growing east) and elevation to the direction the sky shader's EYEDIR has there: its equirect reads
## atan(x, -z) as the azimuth and acos(y) as the polar angle (vortex.gdshader).
static func _dir(az: float, el: float) -> Vector3:
	var a := deg_to_rad(az)
	var e := deg_to_rad(el)
	return Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a))


## The constellations' faint lines in a 512 x 256 equirect (azimuth across, polar angle down): built once. (The stars: _set_stars.)
func _bake() -> ImageTexture:
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for shape: Array in SHAPES:
		var c_az: float = shape[1]
		var c_el: float = shape[2]
		var pts: Array = shape[3]
		var px := PackedVector2Array()
		for p: Array in pts:
			var el := c_el + float(p[1])
			var az := c_az + float(p[0]) / maxf(cos(deg_to_rad(el)), 0.2)
			px.append(_uv(az, el, w, h))
		for ln: Array in shape[4]:
			_line(img, px[int(ln[0])], px[int(ln[1])], Color(0.28, 0.4, 0.62, 0.0))
	return ImageTexture.create_from_image(img)


## Azimuth (degrees, 0 = north, growing east) and elevation to a pixel of the equirect the sky shader samples.
static func _uv(az: float, el: float, w: int, h: int) -> Vector2:
	var a := wrapf(az, -180.0, 180.0)
	var u := a / 360.0 + 0.5
	var v := (90.0 - el) / 180.0
	return Vector2(u * float(w), v * float(h))


static func _line(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	for i in n + 1:
		var q := a.lerp(b, float(i) / float(maxi(n, 1)))
		var x := int(q.x)
		var y := int(q.y)
		if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
			continue
		var c := img.get_pixel(x, y)
		img.set_pixel(x, y, Color(maxf(c.r, 0.1), maxf(c.g, 0.16), maxf(c.b, 0.26), 1.0))
