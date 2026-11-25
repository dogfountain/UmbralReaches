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
static var lightning_active := false     ## a thunder kind holds the camera: the old front's strikes stand down (one lightning system)
static var wet := 0.0                    ## 0..1 the sky's wish for the ground: rain, hail melt, fog drip (weather_life eases the ground to it)
static var ice := 0.0                    ## 0..1 the sky's wish for frost and glaze
static var ground_wet := 0.0             ## 0..1 the ground's wetness now (weather_life eases it; the "wetness" shader global carries the same)
static var ground_frost := 0.0           ## 0..1 the ground's frost now (the "frost" shader global carries the same)
# what the weather has LEFT on the world (core/weather/cover_sim.gd: the cover map; docs/world_aaa/weather_world.md)
static var snowfall := 0.0               ## 0..1 snow falling at the camera now (prints fill, the trodden trail fills faster)
static var ashfall := 0.0                ## 0..1 ash falling at the camera now (prints in ash are hidden sooner)
static var here := PackedFloat32Array()  ## the 16 cover channels under the wanderer (surface_cover.gdshaderinc order), read back twice a second
static var underfoot := ""               ## what lies under his feet: "", "snow", "puddle", "ice", "ash", "mud", "dust"
static var ground_speed := 1.0           ## x his ground speed from what he wades through (deep snow, flood): 0.85..1
static var heard := 1.0                  ## x how far the foes hear him come (puddles and mud splash louder, snow and ash muffle): 0.8..1.25
static var slip := Vector3.ZERO          ## m/s down a slope while he stands on ice

# gameplay (readable and fair: each is a smooth multiplier of something the world already shows: fog you can see, wind you can hear)
static var sight := 1.0                  ## x the foes' chase range (fog, blizzard, ash shorten it, a blood moon lengthens it)
static var fire_reach := 1.0             ## x a fire's sanctuary radius (rain and hail dampen it, a fire sky feeds it)
static var push := Vector3.ZERO          ## m/s added to a glide: a tail wind carries, a head wind holds you
static var speed := 1.0                  ## x the wanderer's ground speed (blizzard, the mud of a downpour)
static var cover_needed := 0.0           ## 0..1 how much the open sky hurts now (hail, ember hail, rocks): under a roof or a tree it does not
static var regen := 1.0                  ## x the Breath's regeneration (an aurora quickens it, a blood moon and locusts sour it)
static var dim := 1.0                    ## x the moon's light (an eclipse storm takes half of it)
static var fog_depth := 0.0              ## m added to the depth fog's start (negative = nearer), eased (Weather._apply_env reads it)
static var fog_vol := 0.0                ## volumetric fog density added, eased
static var strike_risk := 0.0            ## 0..1 how likely a strike seeks the high ground near the wanderer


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
