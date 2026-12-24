extends Node
## THE MOON'S COURSE AND THE ECLIPSE. The night is one long hour (Reg.NIGHT_LEN, 25 minutes, then it comes round
## again): the moon sets its course slowly across the sky, so every shadow in the Realm creeps round the things that cast
## it (out across the sky until the middle of the night and back after it, so it stands where it began when the night comes
## round); it rides higher and whiter at midnight and lower and bluer at the ends; slow cloud veils pass over it (its light
## breathes a tenth, now and then a quarter). Landmarks are the point of the night, so the moon only ever shows the shape
## of the dark.
##
## THE ECLIPSE: once per run, at half the night (a fraction of a second never seen twice), the moon goes out:
##   a warning toast and the moon's light turning copper over 25 s;
##   TOTALITY (45 s): the moon at a tenth, the fill halved, the sky dimmed, the whole land black but for its lights:
##   every landmark card and lent light blooms to half again, so the Realm is a scatter of fires, windows and cold
##   mysteries to be walked toward;
##   the moon returning over 20 s, the sky's colour with it, a toast.
## Held while a boss is engaged (the fight is its own moment), and not played at all with the Living Night off.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const FILL_SHUT := 0.3                    ## the fill's share under a roof or the land (24 Dec: it casts no shadow, so its cold light from the
                                          ## north-west lay on every room's and crypt's walls through the stone; a little stays, for form)

const ECLIPSE_AT := 0.5
const APPROACH := 25.0 / Reg.NIGHT_LEN
const TOTAL := 45.0 / Reg.NIGHT_LEN
const RETURN := 20.0 / Reg.NIGHT_LEN
const BEARING_SWING := 20.0               ## degrees either side of the old fixed bearing
const COPPER := Color(0.95, 0.42, 0.24)

static var eclipse_done := false          ## this run has had its eclipse (kept in the save with the clock: night_life.gd)

var moon: DirectionalLight3D
var env: Environment
var fill: DirectionalLight3D
var _sky_dim := -1.0
var _air := 1.0                           ## the depth haze's share of the moon's light last set (air_level)
var _air_ecl := 0.0
var _t := 0.0
var _tick := 0.0
var _boss := false
var _last := 0.0                          ## the energy this node set last
var _yield := 0.0
var _bk := 0.0                            ## a boss fight eases the eclipse out
var _eclipse := 0.0                       ## 0 none .. 1 totality
var _told := 0                            ## toasts given: 1 warning, 2 totality, 3 return


## The night's hour in the game's voice (the minimap's tab reads it from the group `night_clock`): Reg.clock 0 is dusk, 1 the
## grey before dawn.
func clock_text() -> String:
	if not Reg.enabled:
		return ""
	var c := Reg.clock
	if _eclipse > 0.5:
		return "The moon is out"
	if c < 0.12:
		return "Dusk"
	if c < 0.35:
		return "First dark"
	if c < 0.65:
		return "Deep night"
	if c < 0.88:
		return "The small hours"
	return "Grey before dawn"


func _ready() -> void:
	add_to_group(Groups.NIGHT_CLOCK)
	_tick = TickPhase.first(self, 0.1)


func _process(delta: float) -> void:
	_t += delta
	_bk = move_toward(_bk, 1.0 if _boss else 0.0, delta * 0.5)
	# the night's hours run whether or not the Living Night is on (NPC-5, fix_03_npcs.md "Needs from others": with it off the
	# towns' routines and the clock stopped). The clock waits just before the eclipse while a boss is fought: the eclipse is
	# its own moment
	var start := ECLIPSE_AT - APPROACH
	var hold := _boss and not eclipse_done and Reg.clock > start - 0.004 and Reg.clock < start
	if not hold:
		Reg.clock += delta / Reg.NIGHT_LEN
	if Reg.clock >= 1.0:
		Reg.clock -= 1.0
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.1)
	_boss = Player.boss_fight_active(get_tree())      # (asked, not kept from the events: a fight walked out of or rested off sends none, and the clock stood still)
	_apply()


## 0 (no eclipse) .. 1 (totality). Played once per run: the night coming round shows the moon whole.
func _eclipse_amount(c: float) -> float:
	if eclipse_done:
		return 0.0
	var a := ECLIPSE_AT - APPROACH
	var z := ECLIPSE_AT + TOTAL + RETURN
	if c >= z:
		eclipse_done = true
		return 0.0
	if c < a:
		return 0.0
	if c < ECLIPSE_AT:
		return smoothstep(a, ECLIPSE_AT, c) * 0.55
	if c < ECLIPSE_AT + TOTAL:
		return lerpf(0.55, 1.0, smoothstep(ECLIPSE_AT, ECLIPSE_AT + 0.004, c))
	return 1.0 - smoothstep(ECLIPSE_AT + TOTAL, z, c)


## Degrees east of north the moon stands at, at hour `c`.
static func bearing_at(c: float) -> float:
	return Atmosphere.MOON_BEARING - BEARING_SWING * cos(TAU * c)


func _apply() -> void:
	if moon == null or not is_instance_valid(moon):
		return
	var c := Reg.clock
	if not Reg.enabled:
		_restore()
		return
	# someone else drives the moon (the Henge raid's brighter moon and its tweens): leave it be for a while
	if _last > 0.0 and absf(moon.light_energy - _last) > 0.03:
		_yield = 25.0
	if _yield > 0.0:
		_yield -= 0.1
		_last = moon.light_energy
		return
	var e := _eclipse_amount(c) * (1.0 - _bk)
	_toasts(c)
	_eclipse = e
	# the course: bearing swings out and back over the night (straight across, it jumped 40 degrees back in one tick when the
	# night came round, and every shadow with it), the moon rides highest at midnight
	var bearing := bearing_at(c)
	var elev := Atmosphere.MOON_ELEVATION - 6.0 + 9.0 * sin(PI * c)
	var el := deg_to_rad(elev)
	var b := deg_to_rad(bearing)
	var to_moon := Vector3(sin(b) * cos(el), sin(el), -cos(b) * cos(el))
	moon.global_basis = Basis.looking_at(-to_moon, Vector3.UP)
	# whiter high, bluer low
	var high := sin(PI * c)
	var col := Atmosphere.MOON_COLOR.lerp(Color(0.8, 0.88, 1.0), 0.35 * high)
	# a veil: the light breathes a tenth, and slow clouds take a quarter now and then
	var veil := 1.0 - 0.08 * (0.5 + 0.5 * sin(_t * 0.09)) - 0.17 * pow(maxf(0.0, sin(_t * 0.023 + 1.7) * sin(_t * 0.061)), 2.0)
	moon.light_energy = Atmosphere.MOON_ENERGY * veil * Reg.moon_gain * Reg.arena_dim * Reg.weather_dim * Reg.light_key * lerpf(1.0, 0.1, e)
	_last = moon.light_energy
	moon.light_color = (col * Reg.light_tint).lerp(COPPER, e)
	moon.light_volumetric_fog_energy = LightingQuality.moon_fog(Atmosphere.MOON_FOG) * Reg.shaft_mul * lerpf(1.0, 0.2, e)
	if fill != null and is_instance_valid(fill):
		var fb := deg_to_rad(bearing + 180.0)
		var fe := deg_to_rad(Atmosphere.FILL_ELEVATION)
		var to_fill := Vector3(sin(fb) * cos(fe), sin(fe), -cos(fb) * cos(fe))
		fill.global_basis = Basis.looking_at(-to_fill, Vector3.UP)
		fill.light_energy = Atmosphere.FILL_ENERGY * lerpf(1.0, 0.45, e) * lerpf(1.0, FILL_SHUT, WxState.shelter)
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		# (F0, 2 Dec) the sky follows the moon through the global `moon_dir_w` (light_director.gd), not its `moon_dir` uniform:
		# a uniform write re-baked the radiance, and the half-degree writes here were the ~20 ms frame about every 32 s of play.
		# The uniform keeps the build's direction (atmosphere.gd _aim_sky_moon) for the frames before the global is first set.
		# the eclipse dims the vortex: a global (sky_dim) times the material's own intensity, so nothing re-bakes for it
		var dim := lerpf(1.0, 0.62, e)
		if absf(dim - _sky_dim) > 0.0005:
			_sky_dim = dim
			RenderingServer.global_shader_parameter_set("sky_dim", dim)
	_haze(air_level(e, Reg.moon_gain), e)
	Reg.gain_mul = 1.0 + 0.55 * e


## How much of its light the night's air keeps: 1 under a full moon, 0.75 on a moonless night, 0.3 in the eclipse (vortex.gdshader sky_air is
## its twin for the sky). `gain` is Reg.moon_gain, 0.6 at a new moon to 1 at a full one.
static func air_level(e: float, gain: float) -> float:
	return lerpf(1.0, 0.3, e) * lerpf(0.75, 1.0, clampf((gain - 0.6) / 0.4, 0.0, 1.0))


## (24 Dec) The depth haze is moonlit air, and it stood at one brightness whatever the moon did: in the eclipse the land went black and
## every far hill glowed a flat blue, brighter than the ground at your feet. Its own light follows the moon, and its share of the sky's
## radiance (a bake no eclipse reaches) gives way with it. Nothing else writes these two.
func _haze(air: float, e: float) -> void:
	if env == null or (absf(air - _air) < 0.002 and absf(e - _air_ecl) < 0.002):
		return
	_air = air
	_air_ecl = e
	env.fog_light_energy = Atmosphere.FOG_LIGHT_ENERGY * air * lerpf(1.0, 0.7, e)
	env.fog_aerial_perspective = lerpf(Atmosphere.FOG_AERIAL, 0.2, e)


func _toasts(c: float) -> void:
	if eclipse_done and _told == 0:
		return
	if _boss:
		return
	if _told < 1 and c >= ECLIPSE_AT - APPROACH and c < ECLIPSE_AT:
		_told = 1
		Events.toast.emit("The moon's light turns to copper")
	elif _told < 2 and c >= ECLIPSE_AT and c < ECLIPSE_AT + TOTAL:
		_told = 2
		Events.toast.emit("The moon goes out. Follow the lights")
	elif _told < 3 and c >= ECLIPSE_AT + TOTAL:
		_told = 3
		Events.toast.emit("The moon returns")


## The Living Night switched off mid-night: the moon goes back to its fixed place and colour.
func _restore() -> void:
	var el := deg_to_rad(Atmosphere.MOON_ELEVATION)
	var b := deg_to_rad(Atmosphere.MOON_BEARING)
	var to_moon := Vector3(sin(b) * cos(el), sin(el), -cos(b) * cos(el))
	moon.global_basis = Basis.looking_at(-to_moon, Vector3.UP)
	moon.light_energy = Atmosphere.MOON_ENERGY
	moon.light_color = Atmosphere.MOON_COLOR
	moon.light_volumetric_fog_energy = LightingQuality.moon_fog(Atmosphere.MOON_FOG)
	if fill != null and is_instance_valid(fill):
		fill.light_energy = Atmosphere.FILL_ENERGY
	if _sky_dim != 1.0:
		_sky_dim = 1.0
		RenderingServer.global_shader_parameter_set("sky_dim", 1.0)
	_haze(1.0, 0.0)
	Reg.gain_mul = 1.0
