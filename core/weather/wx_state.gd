extends RefCounted
## THE WEATHER'S PUBLISHED STATE (Luke, 24 Nov: weather triple A, 20+ intense kinds). One static table the weather director writes and every
## other system reads: what blows, falls and glows at the camera now, and what that does to play. Nothing here is a node. Load by path:
##   const WxState := preload("res://core/weather/wx_state.gd")
## Read it from the renderers (weather_fx.gd), the sound (weather_synth beds), the foes and the wanderer (the gameplay terms below).

static var enabled := true
static var w := {}                       ## kind id -> 0..1 weight of that weather AT THE CAMERA (envelope x distance), only kinds above 0.01
static var active := 0.0                 ## 0..1 the strongest weight present: how intense the night is now
static var dominant := ""                ## the kind with the strongest weight
static var wind := Vector2.ZERO          ## world xz wind: direction * strength 0..1.6 (the gust stays in Weather.gust)
static var dir := Vector2(0.8, 0.6)      ## the EASED wind direction the wind shader globals carry (weather_wind.gd): particles, fires, cloth lean with it
static var strength := 0.2               ## the eased wind_strength 0..1
static var turbulence := 0.1             ## the eased wind_turbulence 0..1
static var shear := 0.0                  ## 0..1 a wind shear sweeping the land now (the foliage's wx_shear)
static var gale := 0.0                   ## 0..1 the wind at its hardest (the foliage's wx_wind.z)
static var flash := 0.0                  ## 0..1 lightning's light, this frame (Access.flash applied): the sky, the key light and the ambient follow it
static var flash_dir := Vector3(0.0, 0.5, -1.0)   ## unit vector from the camera TOWARD this frame's flash (a bolt, sheet lightning, a meteor)
static var flash_col := Color(0.8, 0.86, 1.0)     ## its colour
static var funnel := Vector3.INF         ## a tornado's foot (world), INF when none stands
static var shake := 0.0                  ## the last tremor jolt's strength 0..1 (weather_fx)
static var lightning_active := false     ## a thunder kind holds the camera: the old front's strikes stand down (one lightning system)
static var wet := 0.0                    ## 0..1 the sky's wish for the ground: rain, hail melt, fog drip (weather_life eases the ground to it)
static var ice := 0.0                    ## 0..1 the sky's wish for frost and glaze
static var ground_wet := 0.0             ## 0..1 the ground's wetness now (weather_life eases it; the "wetness" shader global carries the same)
static var ground_frost := 0.0           ## 0..1 the ground's frost now (the "frost" shader global carries the same)
# what the weather has LEFT on the world (core/weather/cover_sim.gd: the cover map; docs/world_aaa/weather_world.md)
static var shelter := 0.0                ## 0..1 the camera is roofed or walled in (a room, a crypt, underground: Weather's own `shut`): no wind, rain or snow reaches the wanderer
static var air_k := 0.0                  ## 0..1 how much weather is in the air at the camera (weather.gd _apply_env): how far the fog takes MOON_WHITE
static var cover := 0.0                  ## 0..1 what is over the WANDERER catches of what falls: roofs, stalls, bridges, tree crowns (shelter.gd, eased)
static var front_rain := 0.0             ## 0..1 the slow front's ordinary rain (Weather.state.rain): it wets him too, more slowly than a downpour
static var forest := 0.0                 ## 0..1 how wooded the camera's surroundings are (NightAir counts the trees twice a second): calm-night leaf fall, canopy haze
static var snowfall := 0.0               ## 0..1 snow falling at the camera now (prints fill, the trodden trail fills faster)
static var ashfall := 0.0                ## 0..1 ash falling at the camera now (prints in ash are hidden sooner)
static var here := PackedFloat32Array()  ## the 16 cover channels under the wanderer (surface_cover.gdshaderinc order), read back twice a second
static var underfoot := ""               ## what lies under his feet: "", "snow", "puddle", "ice", "ash", "mud", "dust"
static var ground_speed := 1.0           ## x his ground speed from what he wades through (deep snow, flood): 0.85..1
static var heard := 1.0                  ## x how far the foes hear him come (puddles and mud splash louder, snow and ash muffle): 0.8..1.25
static var slip := Vector3.ZERO          ## m/s added to his footing: down a slope while he stands on ice, and a tornado's drag (cover_sim.gd _ground_from)
static var drag := Vector3.ZERO          ## m/s a tornado's wind asks of his footing (weather_play.gd)

# gameplay (readable and fair: each is a smooth multiplier of something the world already shows: fog you can see, wind you can hear)
static var sight := 1.0                  ## x the foes' chase range (fog, blizzard, ash shorten it, a blood moon lengthens it)
static var fire_reach := 1.0             ## x a fire's sanctuary radius (rain and hail dampen it, a fire sky feeds it)
static var push := Vector3.ZERO          ## m/s added to a glide: a tail wind carries, a head wind holds you
static var speed := 1.0                  ## x the wanderer's ground speed (blizzard, the mud of a downpour)
static var cover_needed := 0.0           ## 0..1 how much the open sky hurts now (hail, ember hail, rocks): under a roof or a tree it does not
                                         ## (30 Nov: that is `open_sky`, weather_play.gd's own test; this field only says how much it matters)
static var open_sky := 1.0               ## 1 the wanderer's HEAD has open sky over it, 0 a roof, an archway or a tree's crown is over him or he
                                         ## is walled in (weather_play.gd, four times a second; 30 Nov, WX-5: the cover test was the camera's)
static var regen := 1.0                  ## x the Breath's regeneration (an aurora quickens it, a blood moon and locusts sour it)
static var dim := 1.0                    ## x the moon's light (an eclipse storm takes half of it)
static var fog_depth := 0.0              ## m added to the depth fog's start (negative = nearer), eased (Weather._apply_env reads it)
static var fog_vol := 0.0                ## volumetric fog density added, eased
static var strike_risk := 0.0            ## 0..1 how likely a strike seeks the high ground near the wanderer

# THE LIGHT (docs/world_aaa/weather_lighting.md, the contract): what the weather asks of the lighting this frame, blended over the kinds
# at the camera by their weight and eased (wx_light.gd, every frame). The lighting system (atmosphere.gd, light_director.gd) renders it;
# the surfaces (surface_cover) read wet_spec, sparkle and flash. Clear night = these identity values. Colours named *_tint / *_color /
# fog_albedo are MULTIPLIERS on the lighting's own (white = unchanged); fog_emission and sky_tint are added light; fog_aniso is added to
# the base anisotropy; cloud_speed is m/s of the cloud shadows; sky_dir and flash_dir point FROM the camera TOWARD the light;
# wet_spec, sparkle and ember multiply the cover's own shine, glitter and ember glow (ember: not in the lighting doc's table).
# local_lights: [{pos, color, energy, range}] short-lived real lights the weather wants (wisps, a meteor's head and its glowing stone,
# a burning struck tree); the LightDirector's budget decides which it renders. Set `lit_by_director` true once the lighting renders
# this contract: the weather's own stand-in lights (weather_fx's key and fallback omnis, the bolts' flash key) then stand down.
const LIGHT_CLEAR := {
	"key_mul": 1.0, "key_color": Color(1, 1, 1), "cloud_cover": 0.2, "cloud_speed": 1.5, "cloud_dir": Vector2(0.8, 0.6),
	"ambient_mul": 1.0, "ambient_tint": Color(1, 1, 1), "sky_emission": 0.0, "sky_tint": Color(0, 0, 0), "sky_dir": Vector3(0, 1, 0),
	"fog_density_add": 0.0, "fog_albedo": Color(1, 1, 1), "fog_emission": Color(0, 0, 0), "fog_aniso": 0.0, "shaft_mul": 1.0,
	"flash": 0.0, "flash_dir": Vector3(0, 0.5, -1), "flash_color": Color(0.8, 0.86, 1.0), "exposure_bias": 0.0,
	"fire_mul": 1.0, "lamp_flicker": 1.0, "wet_spec": 1.0, "sparkle": 1.0, "ember": 1.0, "local_lights": [],
}
static var light := LIGHT_CLEAR.duplicate(true)
static var light_rev := 0                ## counts the frames on which an eased field of `light` moved (wx_light.gd): a reader that eases it again can rest while it holds
static var lit_by_director := false      ## (still false, 28 Nov: no lighting system renders `local_lights` or the flash yet: weather_fx's two
                                         ## fallback omnis and the bolts' flash light carry them)
static var key_by_air := false           ## NightAir renders the contract's key, ambient and sky light (set while it runs): weather_fx's own
                                         ## stand-in key stands down (28 Nov: both lit a fire sky, aurora or blood moon at once)
static var _locals := {}                 ## owner key -> {pos, color, energy, range}


## A short-lived real light the weather wants (key: who owns it). An empty dictionary takes it away. Owners keep ONE dictionary per light
## and change its fields in place each frame: the published list is rebuilt only when a light comes or goes (no per-frame allocation).
static func set_local(key: String, info: Dictionary) -> void:
	if info.is_empty():
		if _locals.has(key):
			_locals.erase(key)
			_rebuild_locals()
		return
	if _locals.has(key) and is_same(_locals[key], info):
		return
	_locals[key] = info
	_rebuild_locals()


static func _rebuild_locals() -> void:
	var arr: Array = light.get("local_lights", [])
	arr.clear()
	for k: String in _locals:
		arr.append(_locals[k])
	light["local_lights"] = arr


static func get_w(id: String) -> float:
	return float(w.get(id, 0.0))


## What lies under the wanderer, back to bare ground.
static func reset_ground() -> void:
	snowfall = 0.0
	ashfall = 0.0
	here = PackedFloat32Array()
	underfoot = ""
	ground_speed = 1.0
	heard = 1.0
	slip = Vector3.ZERO


static func reset() -> void:
	w.clear()
	shelter = 0.0
	cover = 0.0
	air_k = 0.0
	front_rain = 0.0
	active = 0.0
	dominant = ""
	wind = Vector2.ZERO
	shear = 0.0
	gale = 0.0
	flash = 0.0
	lightning_active = false
	wet = 0.0
	ice = 0.0
	sight = 1.0
	fire_reach = 1.0
	push = Vector3.ZERO
	speed = 1.0
	cover_needed = 0.0
	strike_risk = 0.0
	regen = 1.0
	dim = 1.0
	fog_depth = 0.0
	fog_vol = 0.0
	funnel = Vector3.INF
	shake = 0.0
	open_sky = 1.0
	drag = Vector3.ZERO
	_locals.clear()
	light = LIGHT_CLEAR.duplicate(true)
	light_rev += 1


## HOW MUCH OF THE NIGHT'S SMALL LIFE SINGS UNDER THIS WEATHER (30 Nov, WX-4: the soundscape answered rain and nothing else: crickets
## sang in the frost and in a gale, a dawn chorus in a thunderstorm, owls in hail). One law for every reader (the Ambience's beds and
## spot calls, the cue router's small things, the ponds' frogs), 0 (silent) .. 1 (as the hour has it):
##   "insects"  crickets and the meadow's chirr: they stop in the cold (frost, sleet, a blizzard), in a hard wind, under ash or dust, and
##              thin in the rain (the rain's own share is the Ambience's older rule, applied there)
##   "birds"    owls, nightjars, the dawn chorus: hushed by a storm's thunder and hail, a hard wind, a downpour; a still frost does not stop
##              an owl
##   "frogs"    the ponds: the cold stops them, a gale thins them, rain does not (it is their weather)
##   "dread"    the nights that hush everything a little (a blood moon, a void or eclipse storm): read by all three above
## Reads only this table (the eased weights and fields), so it costs a few lookups; call it on a tick, not per sample.
static func life(kind: String) -> float:
	var cold := maxf(ground_frost, maxf(ice, maxf(get_w("blizzard"), get_w("freezing_sleet"))))
	var wind_k := maxf(gale, maxf(get_w("gale"), maxf(get_w("tornado"), get_w("dust_storm"))))
	var grit := maxf(get_w("ash_storm"), maxf(get_w("dust_storm"), get_w("locust_swarm")))
	var storm := maxf(get_w("thunderstorm"), maxf(get_w("hailstorm"), maxf(get_w("monsoon"), maxf(get_w("torrential_rain"), get_w("eclipse_storm")))))
	var dread := maxf(get_w("blood_moon"), maxf(get_w("void_storm"), get_w("eclipse_storm")))
	var k := 1.0 - 0.45 * smoothstep(0.2, 0.8, dread)
	match kind:
		"insects":
			k *= 1.0 - smoothstep(0.25, 0.7, cold)
			k *= 1.0 - smoothstep(0.35, 0.85, wind_k)
			k *= 1.0 - smoothstep(0.2, 0.7, grit)
			k *= 1.0 - 0.7 * smoothstep(0.3, 0.8, storm)
		"birds":
			k *= 1.0 - smoothstep(0.25, 0.7, storm)
			k *= 1.0 - smoothstep(0.4, 0.85, wind_k)
			k *= 1.0 - 0.8 * smoothstep(0.2, 0.7, grit)
			k *= 1.0 - 0.3 * smoothstep(0.5, 1.0, cold)
		"frogs":
			k *= 1.0 - smoothstep(0.2, 0.6, cold)
			k *= 1.0 - 0.6 * smoothstep(0.4, 0.9, wind_k)
			k *= 1.0 - 0.8 * smoothstep(0.2, 0.7, grit)
	return clampf(k, 0.0, 1.0)


## The weather's air in the night's own light (W81, Luke's pick 1 Dec: "the fog is grey, and not white and blue/purple like the
## night"): a fog, haze, sheet or bank colour keeps its luminance and goes MOON_WHITE_S of the way to the moon-white hue, x MOON_WHITE_LIFT,
## by k. Coloured air (saturation 0.45 and over, or warm: dust, embers, a blood moon) keeps its own.
const MOON_WHITE := Color(0.86, 0.9, 1.1)
const MOON_WHITE_S := 0.8
const MOON_WHITE_LIFT := 1.2


static func moon_white(c: Color, k := 1.0) -> Color:
	if k <= 0.0 or c.s >= 0.45 or c.r > c.b:
		return c
	var l := maxf(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b, 1e-4)
	var hl := 0.2126 * MOON_WHITE.r + 0.7152 * MOON_WHITE.g + 0.0722 * MOON_WHITE.b
	var own := Color(c.r / l, c.g / l, c.b / l)
	var to := Color(MOON_WHITE.r / hl, MOON_WHITE.g / hl, MOON_WHITE.b / hl)
	var t := own.lerp(to, MOON_WHITE_S) * (l * MOON_WHITE_LIFT)
	return c.lerp(Color(t.r, t.g, t.b, c.a), clampf(k, 0.0, 1.0))
