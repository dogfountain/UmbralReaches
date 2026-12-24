extends Node3D
## Weather fronts over the Realm (life system). A slow cycle of fronts (clear, mist, gusts, drizzle,
## a storm), each 100-190 s, easing into the next over ~25 s:
##   mist     FogVolume banks this node owns roll with the wind and sink into the low ground (the
##            Hollow Fen, the Thornwood's hollows, the road plain)
##   drizzle  rain streaks round the camera (off under a roof), splashes on the ground round you,
##            rings on the pools (life_pond), damp fur and feathers; the rain bed changes with what it
##            falls on: leaves in the wood, open water in the fen, a roof over your head, open ground
##   wind     gusts carry leaves (forest), seed fluff (fen, meadow) or ash flakes (the rift) past you,
##            swell a wind bed and sway the Realm's grass and trees (its two foliage materials)
##   storm    lightning: most strikes close enough to see (a branching bolt, a lit cloud, the ground
##            light jumps) and thunder arriving after the flash by distance / 343 m/s, a sharp crack
##            when it is near, a long roll when it is far; far flashes flicker behind the Crowns
## The Environment and the foliage are only nudged by temporary offsets that ease back to nothing:
## fog and volumetric density (mist, rain), ambient energy (a flash, a rift surge: `pulse()`), and
## the foliage's sway/flutter (wind). Applied as deltas, so the base values (`base`) come back
## exactly and other systems' changes are kept. Glow and the grade are never touched. Sky effects
## draw in the sky layer (sky_fx shaders: behind everything, past the 82 m far plane).
## Fronts are deterministic per session seed; `force()` / `speed` are for tests.

const TickPhase := preload("res://core/util/tick_phase.gd")
signal thundered(at: Vector3)

const RL := preload("res://core/world/realm/realm_land.gd")
const Access := preload("res://ui/access.gd")
const Sounds := preload("res://core/weather/weather_sounds.gd")
const BoltMesh := preload("res://core/life/wildlife/bolt_mesh.gd")
const BOLT_SH := preload("res://core/life/wildlife/bolt.gdshader")
const FLASH_SH := preload("res://core/life/wildlife/sky_flash.gdshader")
const VEIL_SH := preload("res://core/life/wildlife/storm_veil.gdshader")
const WxState := preload("res://core/weather/wx_state.gd")
const WxDirector := preload("res://core/weather/weather_director.gd")
const WxWind := preload("res://core/weather/weather_wind.gd")
const WxFx := preload("res://core/weather/weather_fx.gd")
const WxBolts := preload("res://core/weather/weather_bolts.gd")
const WxAudio := preload("res://core/weather/weather_audio.gd")
const WxPlay := preload("res://core/weather/weather_play.gd")
const Shelter := preload("res://core/weather/shelter.gd")
const LEAF_MAT := "res://art/materials/realm_foliage.tres"
const GROUND_MAT := "res://art/materials/realm_foliage_ground.tres"

const FRONTS := {
	"clear": {"mist": 0.0, "rain": 0.0, "wind": 0.2, "thunder": 0.0},
	"mist": {"mist": 1.0, "rain": 0.0, "wind": 0.08, "thunder": 0.0},
	"gusts": {"mist": 0.0, "rain": 0.0, "wind": 1.0, "thunder": 0.0},
	"drizzle": {"mist": 0.45, "rain": 1.0, "wind": 0.35, "thunder": 0.0},
	"storm": {"mist": 0.25, "rain": 0.9, "wind": 0.9, "thunder": 1.0},
	# the night's other weathers (the four state terms are all a front carries; what each does to the light, the ground and the sky is core/world/night_life/weather_life.gd, keyed by name):
	"fogbound": {"mist": 1.0, "rain": 0.0, "wind": 0.04, "thunder": 0.0},       # a fog that takes the far land and the stars
	"windstorm": {"mist": 0.1, "rain": 0.0, "wind": 1.0, "thunder": 0.0},       # a gale: the wind is half again as strong as a gust's (see _step)
	"sleet": {"mist": 0.35, "rain": 0.7, "wind": 0.5, "thunder": 0.0},          # cold rain: the ground slushes white as it wets
	"frost": {"mist": 0.1, "rain": 0.0, "wind": 0.05, "thunder": 0.0},          # a still, clear, freezing night: rime, glittering ground, breath in the air
}
const CYCLE := ["clear", "mist", "clear", "gusts", "drizzle", "storm", "frost", "clear", "mist", "sleet", "drizzle", "clear", "windstorm", "gusts", "fogbound", "storm"]
const EASE_S := 25.0
## Environment offsets at full strength (added on top of whatever the base is)
const OFF_BEGIN_MIST := -26.0      ## m: depth fog starts nearer in mist and rain
const UNDER_BEGIN := 45.0           ## underground the depth fog starts past the pit hall's far wall
## (both are sized to the fog's density at tier factor 1, Atmosphere.VOL_DENSITY 0.011, and are scaled by the tier's factor where
## they are used: since the 24 Nov grid pass the fog is x1.25 at Medium and x1.35 at High, and a room took the same 0.0095 off
## 0.0149 as off 0.011: three and a half times the haze it was meant to keep)
const UNDER_VOL := 0.007            ## and the volumetric fog thins to a trace (candle shafts still read)
const INDOOR_VOL := 0.0095           ## in a room the volumetric fog is almost gone (the candle shafts and the hearth smoke are lit by their own lights)
const INDOOR_AMBIENT := 0.08         ## and a warm fill takes the place of the night's blue ambient (Interiors.FILL)
const OFF_BEGIN_RAIN := -18.0
const OFF_VOL_MIST := 0.004
const SKY_HAZE_M := 36.0           ## m of fog start pulled in at which the sky is fully hazed
const SKY_HAZE_VOL := 0.005        ## volumetric density added at which the sky is fully hazed
const SKY_HAZE_AFFECT := 0.72      ## how much of the sky the froxel fog takes at full (on top of the clear night's 0.15; the depth fog: see fog_sky_affect below)
const OFF_VOL_RAIN := 0.002
const OFF_AMBIENT_FLASH := 0.32
const MIST_REGIONS := [Rect2(63.0, -133.5, 99.0, 165.0), Rect2(-151.0, -96.5, 76, 110), Rect2(-100.0, 48.0, 200, 26),
	# r34 flora: the new low ground: Corvin's Mere, the Waiting Field, the Cinder Orchard (ash haze),
	# the Lanternless Moor's hollows, the west wood round the Rooted Holds
	Rect2(96.0, 118.5, 129.0, 93.0), Rect2(-81.0, 157.0, 86, 58), Rect2(-225.0, 118.5, 123.0, 93.0), Rect2(186.0, -115.5, 46.5, 159.0), Rect2(-193.0, -68.5, 40, 80),
	# the Sorrow's valley, Stillwater, the Fallen Hierarch's moss valley, the White Pans (thin), the siege lines, the downs' hollows
	Rect2(-360.0, -100.5, 90.0, 255.0), Rect2(264.0, -70.5, 90.0, 120.0), Rect2(-375.0, -211.5, 120.0, 90.0), Rect2(255.0, 163.5, 120.0, 165.0), Rect2(-353.0, 177.5, 90, 110), Rect2(-187.0, 244.0, 300, 50),
	# the Far Reaches' wet ground: the Reedmere round Reedholm, the Drowned Nave's shores, the Lanternwood's floor
	Rect2(-510.0, 385.0, 150.0, 150.0), Rect2(410.0, 165.0, 130.0, 140.0), Rect2(-530.0, -75.0, 110.0, 130.0)]
const MIST_BANKS := [4, 3, 3, 3, 2, 2, 2, 2, 3, 3, 2, 1, 2, 2, 4, 3, 3]
const OLD_MIST := 8                 ## the first eight regions draw from the weather's own stream as ever; the Marches' from another
const SOUND_MS := 343.0          ## the speed of sound, m/s
const SKY_R := 60.0              ## sky-layer effects are built at this radius round the camera
const SPLASH_GRID := 20
const SPLASHES := [640, 960, 1300]      ## bursts at once in a downpour, by tier
const SPLASH_SH := preload("res://core/weather/weather_drip.gdshader")
## rain bed tops (dB). r29: +7..10.5 (a storm measured only 1.6 LU over a clear night)
const RAIN_TOPS := {"rain_open": -10.5, "rain_leaves": -12.0, "rain_roof": -9.5, "rain_water": -13.0}
const SPLASH_SPAN := 24.0

var state := {"mist": 0.0, "rain": 0.0, "wind": 0.2, "thunder": 0.0}
var front := "clear"
var speed := 1.0                ## time multiplier (tests)
var gust := 0.0                 ## wind with its gusts, 0..1+
var wind_dir := Vector3(0.8, 0.0, 0.6).normalized()
var flash := 0.0
var outdoor := 1.0              ## the open sky the wanderer hears and feels: his shelter (shelter.gd) x the camera's own sky
var sky := 1.0                  ## the camera's own sky (eased): the lens's drops and frost, the rain heard; the drawn drops do not read it, each drop under a
                                ## roof, stall or crown is taken out by the shelter map itself (weather_mote/weather_air: cover_shelter)
var shelter: Node               ## the shelter measure (core/weather/shelter.gd): WxState.cover, the cover map
var base := {}                  ## the Environment values read at start
var own_flash := 0.0            ## this node's own strike's light now (strike, strike_near), 0..1.25: weather_bolts.gd puts it on the air, the puddles, the clouds and the land with its own
var own_gain := 1.0
var flashes := 0
var strikes := 0                ## near strikes (bolts) so far
var last_strike := {}           ## {at, dist, delay, t_flash, t_sound (s, -1 until heard), near}
var rain_mix := {}              ## rain bed -> gain (tests)
var surface := "open"           ## what the rain falls on round the camera: open, leaves, water, roof
var sway_k := 1.0               ## foliage sway multiplier applied now
var splash_on := false
var off := false                ## --scape-off: r23 weather only (perf A/B)
var director: Variant           ## the intense weather's scheduler (core/weather/weather_director.gd): 23 kinds over the fronts
var wx_fx: Variant              ## its renderer: pools, sky, lens, light, funnel
var wx_bolts: Variant           ## its lightning system (forked bolts, flash light, thunder by distance, scorch, grass fires)
var wx_play: Variant            ## what it does to play (hail, rock, the funnel's pull, fires)

var _env: Environment
var _rng := RandomNumberGenerator.new()
var _cycle_i := 0
var _front_t := 80.0
var _t := 0.0
var _applied := {"fog_depth_begin": 0.0, "volumetric_fog_density": 0.0, "ambient_light_energy": 0.0, "fog_height_density": 0.0, "fog_sky_affect": 0.0, "volumetric_fog_sky_affect": 0.0}
var _roof := false
var _cam_was := Vector3(INF, INF, INF)
var _roof_t := 0.11
var _under := 0.0                ## 0..1: the camera is underground (the crypt, the pit hall at y -32): no weather, no ground haze
var _indoor := 0.0               ## 0..1: the camera is in a warm room (Interiors): warm low ambient, thin fog
var _cold_room := 0.0            ## 0..1: in a cold one (a crypt): only the haze thins
var _amb := {}                   ## the Environment's own ambient colour and sky share (Interiors.warm_ambient)
var _bank_acc := 0.0
var _step_acc := 0.0
var _bed_acc := 0.0
var _rain_dir := Vector3.ZERO
var _debris_dir := Vector3.ZERO
var _veil_sent := Vector2(-1.0, -1.0)
var _pulse := 0.0               ## ambient offset others ask for (rift surge), eased by them
var _rain: GPUParticles3D
var _splash: GPUParticles3D
var splash_mat: ShaderMaterial
var _splash_img: Image
var _splash_tex: ImageTexture
var _splash_at := Vector3.INF
var _splash_job := -1
var _splash_c := Vector3.ZERO
var _splash_y := Vector2(INF, -INF)      ## the lowest and highest point of the job being laid
var _debris: GPUParticles3D
var _debris_mat: StandardMaterial3D
var _banks: Array[Dictionary] = []
var _sky_flash: MeshInstance3D
var _flash_mat: ShaderMaterial
var _flash_t := -1.0
var _flash_gain := 1.0
var _veil: MeshInstance3D       ## r29: rain clouds over the sky (storm_veil.gdshader)
var _veil_mat: ShaderMaterial
var _veil_k := 0.0
var _veil_drift := Vector2.ZERO
var _bolt: MeshInstance3D
var _bolt_mat: ShaderMaterial
var _thunder_t := 25.0
var _rumble_t := -1.0
var _rumble_at := Vector3.ZERO
var _rumble_near := false
var _rumble_dist := 0.0
var _rumble_emit := false
var _beds := {}                 ## rain_light, rain_heavy, rain_torrential (the open ground), rain_leaves, rain_roof, rain_water, wind -> AudioStreamPlayer
var _gust_p: AudioStreamPlayer  ## the gust swells (one-shots, played as a gust arrives)
var _gust_slow := 0.0           ## the gust, slowly followed: a swell plays when the gust runs well above it
const WIND_BUS := &"WxWindBed"     ## 14 Dec: the wind bed's bus; a gust opens its low-pass 0.7 -> 6 kHz (its pitch swung the take 0.85-1.17x)
var _wind_lp: AudioEffectLowPassFilter
var _gust_cd := 3.0
var _rumble: AudioStreamPlayer3D
var _fog_tint_d := Color(0, 0, 0, 0)   ## what _fog_light_tint added to the depth fog's light
var _cam_sky := 1.0             ## 1 open sky over the camera, 0 a roof (no drops drawn inside a porch seen from inside)
var _cover_t := 0.21
var _biome_t := 0.53
var _foliage: Array[Dictionary] = []    ## {mat, sway, flutter}
var _sway_t := 0.0


func setup(root: Node, seed_v: int) -> void:
	name = "Weather"
	_rng.seed = seed_v
	off = "--scape-off" in OS.get_cmdline_user_args()
	# each night opens on another front: the night count is saved, so a reload brings the same weather (night 0: clear, as ever)
	_cycle_i = (int(Travel.story.get("night_no", 0)) * 5) % CYCLE.size()
	front = CYCLE[_cycle_i]
	_front_t = _rng.randf_range(60.0, 100.0)
	var we := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null:
		_env = we.environment
	if _env != null:
		Interiors.warm_ambient(_env, 0.0, _amb)
		for k: String in _applied:
			base[k] = float(_env.get(k))
	shelter = Shelter.new()
	add_child(shelter)
	_build_rain()
	_build_splash()
	_build_debris()
	_build_banks()
	_build_flash()
	_build_bolt()
	if not off:
		_build_intense(seed_v)
		shelter.trees = wx_bolts.trees
	Sounds.warm()
	for k: String in ["rain_light", "rain_heavy", "rain_torrential"]:      # the open ground: crossfaded by the rain's strength (_open_rain)
		_beds[k] = _bed(Sounds.stream(k))
	if not off:
		_beds["rain_leaves"] = _bed(Sounds.stream("rain_leaves"))
		_beds["rain_roof"] = _bed(Sounds.stream("rain_roof"))
		_beds["rain_water"] = _bed(Sounds.stream("rain_water"))
		_grab_foliage()
	_beds["wind"] = _bed(Sounds.stream("wind_bed"))
	_wind_lp = Sounds.lowpass_bus(_beds["wind"], WIND_BUS, _out_bus())
	_gust_p = _bed(null)
	_gust_p.name = "GustSwell"
	_rumble = AudioStreamPlayer3D.new()
	_rumble.name = "Thunder"
	_rumble.bus = _out_bus()
	_rumble.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_rumble.panning_strength = 0.6
	_rumble.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(_rumble)
	Sounds.prepare(_rumble)               # 14 Dec: its low-pass bus and tail now, under the loading cover (as WeatherVoices does), not at the first strike
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):      # (dev switches: not in a release export)
		if a.begins_with("--life-weather="):          # renders / debugging: start in a given front
			force(a.trim_prefix("--life-weather="), true)


## The intense weather (Luke, 24 Nov: weather triple A, 20+ kinds; docs/world_aaa/weather.md). Every part is a child node built once here.
func _build_intense(seed_v: int) -> void:
	var tier := LightingQuality.tier()
	director = WxDirector.new()
	add_child(director)
	director.setup(self, seed_v)
	var wind := WxWind.new()
	wind.name = "WeatherWind"
	wind.weather = self
	add_child(wind)
	wx_bolts = WxBolts.new()
	add_child(wx_bolts)
	wx_bolts.setup(self, director, tier, seed_v)
	wx_fx = WxFx.new()
	add_child(wx_fx)
	wx_fx.setup(self, director, tier)
	var au := WxAudio.new()
	add_child(au)
	au.setup(self)
	wx_play = WxPlay.new()
	add_child(wx_play)
	wx_play.setup(self, director, wx_bolts)
	preload("res://core/weather/cover_sim.gd").build(self, director, seed_v)       # what it LEAVES on the world: snow, flood, ash, scorch (weather_world.md)


## The lightning system tells the Weather of each strike (its tests and the old `last_strike` readers keep working).
func note_strike(info: Dictionary) -> void:
	flashes += 1
	strikes += 1
	last_strike = {"at": info.at, "dist": info.dist, "delay": info.delay, "t_flash": Time.get_ticks_msec(), "t_sound": -1, "near": info.near}


static func _out_bus() -> StringName:
	return &"AmbOut" if AudioServer.get_bus_index("AmbOut") >= 0 else &"Ambience"

## Jump to a front (tests, debug). instant = no easing.
func force(id: String, instant := false) -> void:
	if id == "clear" and director != null:
		director.clear_events()           # a clear night has no intense weather in it either (an aurora's lifted ambient would otherwise stay)
	front = id
	_front_t = 150.0
	if instant:
		for k: String in FRONTS[id]:
			state[k] = float(FRONTS[id][k])
		_veil_k = clampf(float(state.rain) * 0.85 + float(state.thunder) * 0.25 + float(state.mist) * 0.15, 0.0, 1.0)


## Another system's temporary ambient-light offset (the rift surge): 0 .. ~0.15, set every frame
## it changes and back to 0 when done. Added to the flash offset; removed exactly like the others.
func pulse(v: float) -> void:
	_pulse = v


var perf_us := 0.0
var _perf_acc := 0.0
var _perf_n := 0


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	# r29: ~40 steps a second is plenty for fronts, wind, rain and the beds; a lightning flash's
	# flicker and a splash grid being laid run every frame
	_step_acc += delta
	if _step_acc >= 1.0 / 40.0 or _flash_t >= 0.0 or _splash_job >= 0 or _rumble_t >= 0.0:
		_step(_step_acc)
		_step_acc = 0.0
	_perf_acc += float(Time.get_ticks_usec() - t0)
	_perf_n += 1
	if _perf_n >= 120:
		perf_us = _perf_acc / float(_perf_n)
		_perf_acc = 0.0
		_perf_n = 0


func _step(delta: float) -> void:
	var dt := delta * speed
	_t += dt
	_front_t -= dt
	if _front_t <= 0.0:
		_cycle_i = (_cycle_i + 1) % CYCLE.size()
		front = CYCLE[_cycle_i]
		_front_t = _rng.randf_range(100.0, 190.0)
	var want: Dictionary = FRONTS[front]
	var over: Dictionary = director.over if director != null else {}
	for k: String in state:
		# the intense weather only RAISES what the slow fronts ask (its envelope is already eased: the state follows it over EASE_S)
		var wv := maxf(float(want[k]), float(over.get(k, 0.0))) if k != "thunder" else float(want[k])
		state[k] = move_toward(float(state[k]), wv, dt / EASE_S)
	# the wind veers slowly and gusts
	wind_dir = wind_dir.rotated(Vector3.UP, sin(_t * 0.013) * dt * 0.01).normalized()
	gust = float(state.wind) * (0.55 + 0.45 * maxf(0.0, sin(_t * 0.41) * sin(_t * 0.137 + 1.0)) * 1.6) * (1.5 if front == "windstorm" else 1.0)
	Sway.wind = gust                     # r36: lanterns, hooks and bells swing with it
	_thunder(dt, delta)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		_follow(cam, dt)
	# slow things at a slow rate (r29): the banks drift ~1 m/s (a fog volume's froxels hide 10 Hz
	# steps), bed levels ease over seconds; the Environment offsets go out when they have moved
	# enough to matter, the flash's every frame
	_bank_acc += dt
	if _bank_acc >= 0.1:
		_banks_step(_bank_acc)
		_bank_acc = 0.0
	# under the Realm's ground (not the open Rift floor or the Well's sinkhole) the ground haze (it thickens with depth under Atmosphere.HAZE_TOP) filled
	# the Abbot's pit hall 36 m down with a wall of mist; a crypt has still air and no weather
	# a camera that jumps (a load, a respawn, travel, a cut) takes the place's air at once; walking in eases
	var jumped := cam != null and _cam_was.distance_to(cam.global_position) > 6.0
	if cam != null:
		_cam_was = cam.global_position
	if jumped:
		_roof_t = 0.0
	var ease := 1000.0 if jumped else 1.0
	_under = move_toward(_under, 1.0 if _roofed(cam, delta) else 0.0, delta * 1.5 * ease)
	var room := Interiors.at(cam.global_position) if cam != null else 0.0
	_indoor = move_toward(_indoor, 1.0 if room >= 1.0 else 0.0, delta * 2.0 * ease)       # ~0.5 s at the door
	_cold_room = move_toward(_cold_room, 1.0 if room > 0.0 and room < 1.0 else 0.0, delta * 2.0 * ease)
	_apply_env()
	_bed_acc += delta
	if _bed_acc >= 1.0 / 15.0:
		_beds_step(_bed_acc)
		_bed_acc = 0.0
	_sway(delta)


## Below the Realm's ground: more than 4 m under the terrain surface at the camera's xz (the crypt, the pit
## hall, the Counting Stair). The open Rift floor and the Well's sinkhole are carved into the terrain itself,
## so they are not "under". Looked up four times a second.
func _roofed(cam: Camera3D, delta: float) -> bool:
	_roof_t -= delta
	if _roof_t > 0.0:
		return _roof
	_roof_t = TickPhase.next(_roof_t, 0.25)
	_roof = cam != null and cam.global_position.y < RL.height_at(cam.global_position.x, cam.global_position.z) - 4.0
	# the Ossuary's open pit is carved into the land, so it is not "under" by the rule above, but its floor lies 25-33 m down
	# where the ground haze is a wall of fog (map audit, 18 Nov: the pit's far face a pale wall): its air is the crypt's
	if cam != null and not _roof and cam.global_position.y < 2.0 and RealmLayout.in_ossuary(cam.global_position):
		_roof = true
	return _roof


func _apply_env() -> void:
	if _env == null:
		return
	var shut := clampf(_under + _indoor + _cold_room, 0.0, 1.0)       # roofed or walled in: no weather, no ground haze
	WxState.shelter = shut                                             # (the wanderer's robe, lean and soaking read it: wanderer_motion.gd)
	WxState.front_rain = float(state.rain)
	var mist := float(state.mist) * (1.0 - shut)
	var rain := float(state.rain) * (1.0 - shut)
	var wxk := 1.0 - shut
	_env_offset("fog_depth_begin", mist * OFF_BEGIN_MIST + rain * OFF_BEGIN_RAIN + WxState.fog_depth * wxk + (_under + _cold_room) * UNDER_BEGIN + _indoor * UNDER_BEGIN, 0.05)
	# (the three were summed: under the land in a cold room it took 0.014 off a 0.011 fog. The strongest one rules, and a
	# cold room loses its haze like a warm one: the halls and caves were full of blue murk; map audit, 18 Nov)
	_env_offset("volumetric_fog_density", mist * OFF_VOL_MIST + rain * OFF_VOL_RAIN + WxState.fog_vol * wxk - maxf(_under * UNDER_VOL, maxf(_cold_room, _indoor) * INDOOR_VOL) * LightingQuality.fog_density_k(), 0.00002)
	# 25 Nov (Luke: "when there's fog, the trees are grey but the sky is visible"): fog is the farthest thing, it hides the sky first.
	# The sky takes the fog's colour (fog_sky_affect, dark at night and tied to the horizon radiance) as the weather's fog comes in:
	# only the weather's own mist, rain and fog kinds (not the roof or the room), so a clear night's stars stay clear. Free (a fog parameter).
	var haze := clampf((-(mist * OFF_BEGIN_MIST + rain * OFF_BEGIN_RAIN) - minf(WxState.fog_depth, 0.0) * wxk) / SKY_HAZE_M, 0.0, 1.0)
	var haze_v := clampf(WxState.fog_vol * wxk / SKY_HAZE_VOL, 0.0, 1.0)
	# (a tail of the eased fog under a hundredth of the haze is clear sky: the offset lands on exactly 0 and the Environment on its base)
	_env_offset("fog_sky_affect", haze * (0.9 - Atmosphere.FOG_SKY) if haze >= 0.01 else 0.0, 0.01)      # (nine tenths of the sky at full, as before the clear night's share went from 0.18 to 0.06)
	_env_offset("volumetric_fog_sky_affect", minf(haze_v * SKY_HAZE_AFFECT, 1.0 - Atmosphere.VOL_SKY_AFFECT) if haze_v * SKY_HAZE_AFFECT >= 0.01 else 0.0, 0.01)       # (at most a whole sky: the clear night's base already gives it the far land's veil)
	WxState.air_k = clampf(maxf(maxf(mist, rain), maxf(haze, haze_v)), 0.0, 1.0)
	_fog_light_tint()
	_env_offset("fog_height_density", -shut * Atmosphere.HAZE_DENSITY * LightingQuality.ground_mist(), 0.0002)
	_env_offset("ambient_light_energy", (flash * OFF_AMBIENT_FLASH * _flash_gain + _pulse) * wxk + _indoor * INDOOR_AMBIENT, 0.0)      # (no sky, no flash: neither a room, a crypt nor the pit)
	Interiors.warm_ambient(_env, _indoor, _amb)


## The depth fog's light in moon-white as the weather comes in (W81), an offset like _env_offset's: the colour another system set is kept
## under it (Atmosphere, the gloom, the arenas write it absolutely), and leaving takes exactly it off.
func _fog_light_tint() -> void:
	var base := _env.fog_light_color - _fog_tint_d
	var want := WxState.moon_white(base, WxState.air_k) - base
	var moved := absf(want.r - _fog_tint_d.r) + absf(want.g - _fog_tint_d.g) + absf(want.b - _fog_tint_d.b)
	if moved == 0.0 or (moved < 0.002 and want != Color(0, 0, 0, 0)):     # (clearing always lands exactly on the base)
		return
	_env.fog_light_color = base + want
	_fog_tint_d = want


## Move one Environment offset to `want` once it is more than `eps` away (exactly to 0 at the end).
func _env_offset(k: String, want: float, eps: float) -> void:
	if absf(want) <= eps:
		want = 0.0                      # (30 Nov: an easing that never quite reached 0 left the last step applied for good: life_test, fog 29.987)
	var cur := float(_applied[k])
	var d := want - cur                 # clearing (want 0) always lands: it takes off exactly what was applied
	if d == 0.0 or (absf(d) <= eps and want != 0.0):
		return
	_env.set(k, float(_env.get(k)) + d)
	_applied[k] = want


func _exit_tree() -> void:
	# leave the Environment and the foliage exactly as we found them
	if _env != null:
		for k: String in _applied:
			_env.set(k, float(_env.get(k)) - float(_applied[k]))
			_applied[k] = 0.0
		_env.fog_light_color -= _fog_tint_d
		_fog_tint_d = Color(0, 0, 0, 0)
	for f in _foliage:
		var m: ShaderMaterial = f.mat
		m.set_shader_parameter("sway", f.sway)
		m.set_shader_parameter("flutter", f.flutter)
	sway_k = 1.0


# --- rain -----------------------------------------------------------------------------------------

func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "DrizzleStreaks"
	_rain.amount = 1600
	_rain.lifetime = 1.3
	_rain.local_coords = false
	_rain.visibility_aabb = AABB(Vector3(-24, -24, -24), Vector3(48, 40, 48))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.amount_ratio = 0.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(17, 0.5, 17)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 10.0
	pm.initial_velocity_max = 12.5
	pm.gravity = Vector3(0, -3, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	_rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.009, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.5, 0.62, 0.8, 0.15)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.2
	m.distance_fade_max_distance = 7.0     # no bright stripe across the wall at arm's length
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.disable_receive_shadows = true
	q.material = m
	_rain.draw_pass_1 = q
	add_child(_rain)


## Splashes where the rain lands: tiny crowns that flick up and spread, emitted from points laid on
## the ground round the camera (a 20 x 20 jittered grid on RealmLand's heights, re-laid a slice per
## frame when the camera has moved 4 m; on water at the waterline).
func _build_splash() -> void:
	_splash = GPUParticles3D.new()
	_splash.name = "RainSplash"
	_splash.amount = SPLASHES[clampi(LightingQuality.tier(), 0, 2)]      # (24 Dec: a drizzle and a monsoon struck the ground alike: the slow rain keeps its 640, a downpour takes them all)
	_splash.lifetime = 0.28
	_splash.local_coords = false
	_splash.visibility_aabb = AABB(Vector3(-16, -8, -16), Vector3(32, 16, 32))
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.amount_ratio = 0.0
	_splash.emitting = false
	_splash_img = Image.create(SPLASH_GRID * SPLASH_GRID, 1, false, Image.FORMAT_RGBF)
	_splash_tex = ImageTexture.create_from_image(_splash_img)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = _splash_tex
	pm.emission_point_count = SPLASH_GRID * SPLASH_GRID
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3(0, -2, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(0.4, 1.0))
	sc.add_point(Vector2(1.0, 1.2))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_splash.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	# (24 Dec: it was an unlit pale card, the same in a black wood, beside a fire and in a flash; now the drops' own lit burst)
	splash_mat = ShaderMaterial.new()
	splash_mat.shader = SPLASH_SH
	splash_mat.set_shader_parameter("aged", 1.0)
	q.material = splash_mat
	_splash.draw_pass_1 = q
	add_child(_splash)


func _splash_step(cam_p: Vector3, fwd: Vector3, rr: float) -> void:
	var want := rr > 0.02 and not off
	if not want:
		if _splash.emitting:
			_splash.emitting = false
			_splash.amount_ratio = 0.0
		splash_on = false
		return
	var c := cam_p + fwd * 5.0
	if _splash_job < 0 and (_splash_at == Vector3.INF or Vector2(c.x - _splash_at.x, c.z - _splash_at.z).length() > 4.0):
		_splash_job = 0
		_splash_y = Vector2(INF, -INF)
		_splash_c = Vector3(snappedf(c.x, 0.5), 0.0, snappedf(c.z, 0.5))
	if _splash_job >= 0:
		# lay a slice of the grid per frame (100 points); swap it in when the last slice is done
		var n := SPLASH_GRID * SPLASH_GRID
		var r := RandomNumberGenerator.new()
		var step := SPLASH_SPAN / float(SPLASH_GRID)
		var end := mini(_splash_job + 100, n)
		for i in range(_splash_job, end):
			r.seed = i * 7919 + 13
			var gx := float(i % SPLASH_GRID) - float(SPLASH_GRID) * 0.5 + r.randf()
			var gz := float(i / SPLASH_GRID) - float(SPLASH_GRID) * 0.5 + r.randf()
			var x := _splash_c.x + gx * step
			var z := _splash_c.z + gz * step
			var y := RL.height_at(x, z)
			if RL.in_water(x, z):
				y = RL.water_y_at(x, z)             # (the river and the high meres stand over the fen's line)
			# on what stands there, when something does (24 Dec): a roof, a stall's cloth, a bridge's deck, paving, a step. It was the land's
			# height alone: over every deck and floor laid on it the drops burst out of sight underneath, and no roof was ever struck
			var top: float = shelter.top_at(x, z)
			if top > y:
				y = top
			elif shelter.catch_at(x, y, z) > 0.5:
				y = -1000.0                     # under a roof, a stall or a crown: no splash (1 Dec)
			if y > -900.0:
				_splash_y = Vector2(minf(_splash_y.x, y), maxf(_splash_y.y, y))
			_splash_img.set_pixel(i, 0, Color(x - _splash_c.x, y + 0.02, z - _splash_c.z))
		_splash_job = end
		if _splash_job >= n:
			_splash_job = -1
			_splash_at = _splash_c
			_splash_tex.update(_splash_img.duplicate() as Image)     # a copy: the next job's writes raced the render thread's upload (W41)
			_splash.global_position = Vector3(_splash_c.x, 0.0, _splash_c.z)
			# the box it is culled by stands where its points do (24 Dec: it was 8 m either side of the sea's level while the points lie on
			# the land, up to 70 m over it: on high ground the box left the view, and with it every splash and every bouncing hailstone)
			if _splash_y.x <= _splash_y.y:
				_splash.visibility_aabb = AABB(Vector3(-16, _splash_y.x - 1.0, -16), Vector3(32, _splash_y.y - _splash_y.x + 5.0, 32))
	if _splash_at == Vector3.INF:
		return
	var sr := rr * lerpf(float(SPLASHES[0]) / float(_splash.amount), 1.0, smoothstep(0.5, 1.0, WxState.wet))
	if absf(_splash.amount_ratio - sr) > 0.002:
		_splash.amount_ratio = sr
	_splash.emitting = true
	splash_on = true


# --- wind-borne leaves, seed fluff and ash --------------------------------------------------------

func _build_debris() -> void:
	_debris = GPUParticles3D.new()
	_debris.name = "WindDebris"
	_debris.amount = 90
	_debris.lifetime = 4.5
	_debris.local_coords = false
	_debris.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 25, 60))
	_debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debris.amount_ratio = 0.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14, 3, 14)
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0, -0.5, 0)
	pm.angular_velocity_min = -280.0
	pm.angular_velocity_max = 280.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.2
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	_debris.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.075, 0.05)
	_debris_mat = StandardMaterial3D.new()
	_debris_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_debris_mat.alpha_scissor_threshold = 0.5
	_debris_mat.albedo_texture = _leaf_tex()
	_debris_mat.albedo_color = Color(0.42, 0.3, 0.17)
	_debris_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_debris_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_debris_mat.roughness = 0.9
	q.material = _debris_mat
	_debris.draw_pass_1 = q
	add_child(_debris)


static func _leaf_tex() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var u := (float(x) - 15.5) / 15.5
			var v := (float(y) - 15.5) / 15.5
			var inside := u * u + v * v * 2.6 * (1.0 + 0.4 * u) < 0.85
			var vein := 1.0 - 0.3 * exp(-v * v * 60.0)
			var g := (0.8 + 0.2 * sin(u * 9.0)) * vein
			img.set_pixel(x, y, Color(g, g, g, 1.0 if inside else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# --- the foliage in the wind -----------------------------------------------------------------------

## The Realm's grass and tree crowns share two materials; the wind's gusts scale their sway and
## flutter (amplitudes only: the shader's phase and wave are untouched, so nothing jumps).
func _grab_foliage() -> void:
	for path: String in [LEAF_MAT, GROUND_MAT]:
		if not ResourceLoader.exists(path):
			continue
		var m := load(path) as ShaderMaterial
		if m == null:
			continue
		var s: Variant = m.get_shader_parameter("sway")
		var f: Variant = m.get_shader_parameter("flutter")
		if s == null or f == null:
			continue
		_foliage.append({"mat": m, "sway": float(s), "flutter": float(f), "set": 1.0})


func _sway(dt: float) -> void:
	# The wind now reaches every leaf, blade and trunk through the project's wind_* shader globals (weather_wind.gd, eased every frame), so the
	# materials' own `sway` is no longer scaled here (a stepped uniform at 10 Hz was the visible pop). `sway_k` stays as the amplitude the
	# shaders apply (0.6 + 2 x strength / 1.0 at the calm night's 0.2), for the tests and the HUD-free readers.
	_sway_t -= dt
	if _sway_t > 0.0:
		return
	_sway_t = TickPhase.next(_sway_t, 0.1)
	sway_k = 0.6 + 2.0 * WxState.strength


# --- mist banks -------------------------------------------------------------------------------------

func _build_banks() -> void:
	var rng_m := RandomNumberGenerator.new()
	rng_m.seed = 3737
	for ri in MIST_REGIONS.size():
		if off and ri >= 2:
			break
		var r: Rect2 = MIST_REGIONS[ri]
		var rr := _rng if ri < OLD_MIST else rng_m
		for k in MIST_BANKS[ri]:
			var fv := FogVolume.new()
			fv.name = "MistBank%d" % _banks.size()
			fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
			fv.size = Vector3(rr.randf_range(30, 44), 6.0, rr.randf_range(30, 44))
			var fm := FogMaterial.new()
			fm.density = 0.0
			fm.albedo = Color(0.759, 0.807, 0.988)          # (W81: WxState.moon_white of the old 0.6, 0.68, 0.84)
			fm.emission = Color(0.02, 0.035, 0.07)
			fm.edge_fade = 0.75
			fm.height_falloff = 0.12
			fv.material = fm
			# r29: each bank keeps a home hollow (the lowest of a few spots, away from the others):
			# mist that only drifted with the wind piled up along the region's edges and left the
			# fen itself clear (a probe found 3 of the fen's 4 banks on its west edge)
			var home := _bank_home(r, rr)
			fv.position = Vector3(home.x, _bank_bed(home.x, home.y) + 1.6, home.y)
			fv.visible = false
			add_child(fv)
			_banks.append({"node": fv, "mat": fm, "rect": r, "home": home, "phase": rr.randf_range(0, TAU), "dens": rr.randf_range(0.055, 0.085) * (0.7 if ri == 2 or ri == 11 else 1.0)})   # r29: x1.55 (renders barely showed a bank)


## A low spot in r (the lowest of 14 samples) at least 22 m from the region's other bank homes.
func _bank_home(r: Rect2, rng: RandomNumberGenerator) -> Vector2:
	var inner := r.grow(-6.0)
	var best := inner.get_center()
	var best_h := INF
	for k in 14:
		var q := Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y))
		var ok := not (q.y > OssFrame.PIT_WZ.x and q.y < OssFrame.PIT_WZ.y and OssFrame.pit_d(q) < 14.0)       # (never in the Ossuary's quarry: it is the lowest ground there is)
		for b in _banks:
			if b.rect == r and (b.home as Vector2).distance_to(q) < 22.0:
				ok = false
				break
		var h := RL.height_at(q.x, q.y) + (0.0 if ok else 100.0)
		if h < best_h:
			best_h = h
			best = q
	return best


## What a bank lies on: the ground, or the water over it.
static func _bank_bed(x: float, z: float) -> float:
	var h := RL.height_at(x, z)
	return maxf(h, RL.water_y_at(x, z)) if RL.in_water(x, z) else h


const BANK_DRIFT := 10.0           ## m a bank wanders off its hollow before it is held (drizzle and storms blew it out of its region)
const BANK_SEEN := 150.0           ## m from the camera within which a bank is drawn at all


func _banks_step(dt: float) -> void:
	var m := float(state.mist) * (1.0 - clampf(_under + _indoor + _cold_room, 0.0, 1.0))      # (a room or a crypt inside a bank is clear)
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	for b in _banks:
		var fv: FogVolume = b.node
		var p := fv.position
		fv.visible = m > 0.01 and Vector2(p.x - cp.x, p.z - cp.z).length_squared() < BANK_SEEN * BANK_SEEN
		if not fv.visible:
			continue
		# fog runs downhill like water: drift toward the lower ground as well as with the wind
		var gx := RL.height_at(p.x + 4.0, p.z) - RL.height_at(p.x - 4.0, p.z)
		var gz := RL.height_at(p.x, p.z + 4.0) - RL.height_at(p.x, p.z - 4.0)
		var down := Vector3(-gx, 0.0, -gz) * 0.125
		if down.length() > 1.0:
			down = down.normalized()
		# ...and keeps to its hollow: a soft pull home, a firm one past BANK_DRIFT, so it lies downwind of it and sways as
		# the gusts come and go
		var home: Vector2 = b.home
		var off_home := Vector3(home.x - p.x, 0.0, home.y - p.z)
		var pull := off_home * 0.06 + off_home.normalized() * maxf(0.0, off_home.length() - BANK_DRIFT) * 0.5
		p += (wind_dir * (0.5 + gust * 1.2) + down * 0.7 + pull) * dt
		# it settles low in hollows and thins over rises
		var h := _bank_bed(p.x, p.z)
		p.y = lerpf(p.y, h + 1.3, clampf(dt * 0.8, 0.0, 1.0))
		fv.position = p
		var rise := clampf((h - float(b.get("h0", h))) * 0.08, -0.3, 0.4)
		if not b.has("h0"):
			b.h0 = h
		(b.mat as FogMaterial).density = float(b.dens) * m * (0.75 + 0.25 * sin(_t * 0.05 + float(b.phase))) * (1.0 - rise)


func bank_count() -> int:
	return _banks.size()


# --- lightning ----------------------------------------------------------------------------------------

func _build_flash() -> void:
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = FLASH_SH
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.02
	n.fractal_octaves = 5
	var tex := ImageTexture.create_from_image(n.get_seamless_image(128, 128))
	_flash_mat.set_shader_parameter("cloud", tex)
	_sky_flash = MeshInstance3D.new()
	_sky_flash.name = "CloudFlash"
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_sky_flash.mesh = q
	_sky_flash.material_override = _flash_mat
	_sky_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_flash.visible = false
	_sky_flash.extra_cull_margin = 16384.0
	add_child(_sky_flash)
	# the rain clouds: a sphere round the camera in the sky layer, drawn before the flash
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = VEIL_SH
	_veil_mat.set_shader_parameter("cloud", tex)
	_veil_mat.render_priority = -1
	_veil = MeshInstance3D.new()
	_veil.name = "StormVeil"
	var sm := SphereMesh.new()
	sm.radius = SKY_R
	sm.height = SKY_R * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	_veil.mesh = sm
	_veil.material_override = _veil_mat
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.extra_cull_margin = 16384.0
	_veil.visible = false
	add_child(_veil)


func _build_bolt() -> void:
	_bolt_mat = ShaderMaterial.new()
	_bolt_mat.shader = BOLT_SH
	_bolt = MeshInstance3D.new()
	_bolt.name = "LightningBolt"
	_bolt.material_override = _bolt_mat
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	_bolt.extra_cull_margin = 16384.0
	add_child(_bolt)


func _thunder(dt: float, real_dt: float) -> void:
	if float(state.thunder) > 0.3 and not WxState.lightning_active:        # (a thunder kind of the director holds the camera: one lightning system)
		_thunder_t -= dt
		if _thunder_t <= 0.0:
			_thunder_t = _rng.randf_range(9.0, 26.0) / float(state.thunder)
			if off or _rng.randf() < 0.3:
				strike()
			elif wx_bolts != null:
				wx_bolts.front_strike()          # (24 Dec: the storm front's bolts are the storm kinds' own: a bolt standing in the land, its light and shadows, its scar)
			else:
				strike_near()
	if _flash_t >= 0.0:
		_flash_t += real_dt
		# a flicker: on, off, a second return stroke, a dying glow
		var f := 0.0
		if _flash_t < 0.2 and Access.flash() < 1.0:
			f = 0.85                      # Reduce Flashes: one held flash into the glow, no on-off-on (dimmed to a quarter it still strobed)
		elif _flash_t < 0.06:
			f = 1.0
		elif _flash_t < 0.12:
			f = 0.12
		elif _flash_t < 0.2:
			f = 0.85
		elif _flash_t < 0.9:
			f = 0.85 * exp(-(_flash_t - 0.2) * 5.0)
		else:
			_flash_t = -1.0
			_sky_flash.visible = false
			_bolt.visible = false
		f *= Access.flash()               # Reduce Flashes: the lightning is dimmer, and the ambient surge and veil that follow it
		flash = f
		_flash_mat.set_shader_parameter("flash", f)
		_bolt_mat.set_shader_parameter("flash", f if _flash_t < 0.45 else 0.0)
		own_flash = f * own_gain
	else:
		own_flash = 0.0
		_flash_gain = 1.0                    # (it kept the last own strike's: one a kilometre off left every later storm's flash at a third)
		flash = WxState.flash                # the director's lightning (weather_bolts.gd), already scaled by Reduce Flashes
	if _rumble_t >= 0.0:
		_rumble_t -= dt
		if _rumble_t < 0.0:
			_play_thunder()


## A flash somewhere behind the Crowns (far: no bolt in view, a lit cloud, a long rumble a few
## seconds later). Startles the birds at once (the old behaviour tests rely on).
func strike() -> void:
	flashes += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var x := _rng.randf_range(-120.0, 120.0)
	var at := Vector3(x, _rng.randf_range(75.0, 105.0), -260.0)
	_cloud_flash(cp, at, 1.6)
	_flash_gain = 1.0
	own_gain = 0.4                                # (behind the Crowns: a dim light on the land and the rain)
	_flash_t = 0.0
	_rumble_at = at
	_rumble_dist = at.distance_to(cp)
	_rumble_near = false
	_rumble_emit = false
	_rumble_t = _rng.randf_range(1.8, 4.5) / maxf(speed, 1.0)
	last_strike = {"at": at, "dist": _rumble_dist, "delay": _rumble_t, "t_flash": Time.get_ticks_msec(), "t_sound": -1, "near": false}
	thundered.emit(at)


## A bolt you can see: `dist` metres away (default 180-1400) in direction `yaw` (default: mostly in
## front of the camera). Thunder arrives dist / 343 s later; animals react to the sound.
func strike_near(dist := -1.0, yaw := INF) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	flashes += 1
	strikes += 1
	var cp := cam.global_position
	if dist <= 0.0:
		dist = lerpf(180.0, 1400.0, pow(_rng.randf(), 1.3))
	if yaw == INF:
		var f := -cam.global_basis.z
		yaw = atan2(f.x, f.z) + _rng.randf_range(-1.0, 1.0) * (1.1 if _rng.randf() < 0.7 else PI)
	var dir := Vector3(sin(yaw), 0.0, cos(yaw))
	var at := cp + dir * dist
	var ob := RealmLayout.OUTER.grow(-1.0)        # r34 layout: was the r33 OUTER's numbers
	at.y = RL.height_at(clampf(at.x, ob.position.x, ob.end.x), clampf(at.z, ob.position.y, ob.end.y)) if RealmLayout.OUTER.has_point(Vector2(at.x, at.z)) else cp.y - 4.0
	var top := Vector3(at.x, at.y + _rng.randf_range(420.0, 650.0), at.z)
	_build_bolt_mesh(cp, at, top, dist)
	_cloud_flash(cp, top, 2.4)
	_flash_gain = clampf(260.0 / dist, 0.3, 1.25)
	own_gain = _flash_gain
	_flash_t = 0.0
	_rumble_at = at
	_rumble_dist = dist
	_rumble_near = true                           # a placed strike keeps its true distance; only the flash behind the Crowns is forced to the far roll
	_rumble_emit = true
	_rumble_t = dist / SOUND_MS / maxf(speed, 1.0)
	last_strike = {"at": at, "dist": dist, "delay": _rumble_t, "t_flash": Time.get_ticks_msec(), "t_sound": -1, "near": true}


func _play_thunder() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var dir := (_rumble_at - cp)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	_rumble.global_position = cp + dir * 25.0 + Vector3(0, 6, 0)
	# the recorded thunder: a set by distance (a flash behind the Crowns is always the far roll), a variant never twice running
	var sd := _rumble_dist if _rumble_near else maxf(_rumble_dist, 1300.0)
	var kind := Sounds.kind_for(sd)
	Sounds.fit(_rumble, kind, sd, _rng)
	_rumble.pitch_scale = Sounds.pitch_for(kind, sd, _rng)
	_rumble.volume_db = Sounds.volume_for(kind, sd) - 0.5
	_rumble.play()
	last_strike["t_sound"] = Time.get_ticks_msec()
	if _rumble_emit:
		thundered.emit(_rumble_at)


## Place the cloud flash in the sky layer, over `at` as seen from cp.
func _cloud_flash(cp: Vector3, at: Vector3, size_k: float) -> void:
	var d := (at - cp)
	var dist := d.length()
	var dn := d / maxf(dist, 0.001)
	_sky_flash.global_position = cp + dn * SKY_R
	var s := SKY_R * size_k * clampf(300.0 / maxf(dist, 1.0), 0.35, 1.2)
	_sky_flash.global_basis = Basis.looking_at(-dn, Vector3.UP if absf(dn.y) < 0.95 else Vector3.FORWARD).scaled(Vector3(s, s * 0.55, 1.0))
	_flash_mat.set_shader_parameter("at", Vector2(_rng.randf_range(0.4, 0.6), _rng.randf_range(0.35, 0.6)))
	_sky_flash.visible = true


## A branching bolt from cloud to ground (BoltMesh: camera-facing ribbons, pulled in to SKY_R, drawn in the sky layer).
func _build_bolt_mesh(cp: Vector3, ground: Vector3, top: Vector3, dist: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = _rng.randi()
	_bolt.mesh = BoltMesh.bolt(r, cp, ground, top, SKY_R / dist)
	_bolt.global_transform = Transform3D(Basis.IDENTITY, cp)
	_bolt.visible = true


# --- loading-screen warm-up ---------------------------------------------------------------------------

var _warm := {}


## Show every effect this node owns at `at` (in front of the warm-up camera) so its shaders and
## particle processes compile under the loading screen; warm(false) puts everything back.
func warm(on: bool, at := Vector3.ZERO) -> void:
	if on:
		_warm = {"rain": _rain.amount_ratio, "splash": _splash.amount_ratio, "debris": _debris.amount_ratio}
		for p: GPUParticles3D in [_rain, _splash, _debris]:
			p.global_position = at
			p.amount_ratio = 1.0
			p.emitting = true
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		BoltMesh.ribbon(st, at - Vector3(0, 0, 10), PackedVector3Array([at + Vector3(0, 2, 0), at]), 1.0, 0.2, 1.0)
		_bolt.mesh = st.commit()
		_bolt.global_transform = Transform3D(Basis.IDENTITY, at - Vector3(0, 0, 10))
		_bolt.visible = true
		_sky_flash.global_position = at
		_sky_flash.visible = true
		_warm["veil"] = true
		_veil.global_position = at
		_veil_mat.set_shader_parameter("cover", 0.5)
		_veil.visible = true
		for b in _banks:
			(b.node as FogVolume).visible = true
		if wx_fx != null:
			wx_fx.warm(true, at)
			wx_bolts.warm(true, at)
			wx_play.warm(true, at)
	else:
		_rain.amount_ratio = float(_warm.get("rain", 0.0))
		_splash.amount_ratio = float(_warm.get("splash", 0.0))
		_debris.amount_ratio = float(_warm.get("debris", 0.0))
		for p: GPUParticles3D in [_rain, _splash, _debris]:
			p.emitting = p.amount_ratio > 0.01
		_splash_at = Vector3.INF
		_bolt.visible = false
		_sky_flash.visible = false
		_warm.erase("veil")
		_veil.visible = _veil_k > 0.01
		_veil_mat.set_shader_parameter("cover", _veil_k)
		for b in _banks:
			(b.node as FogVolume).visible = float(state.mist) > 0.01
		if wx_fx != null:
			wx_fx.warm(false)
			wx_bolts.warm(false)


# --- following the camera ---------------------------------------------------------------------------

## A roof over the camera itself, looked for by a ray straight up: no drops drawn inside a porch seen from inside. What falls round the
## wanderer is his own shelter's (shelter.gd, 1 Dec: this ray alone decided, so under a porch the rain fell on screen until the camera
## tucked in, then snapped off).
func _cover_look() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var sp := Phys.space(self)
	if cam == null or sp == null:
		return
	var cp := cam.global_position
	# WORLD and PROPS, as the shelter's own rays: a stall's awning, a gate's or a shed's roof are props (1 Dec, under Hearthward's gate)
	_cam_sky = 0.0 if not sp.intersect_ray(PhysicsRayQueryParameters3D.create(cp, cp + Vector3(0, 30, 0), Layers.WORLD | Layers.PROPS)).is_empty() else 1.0


func _follow(cam: Camera3D, dt: float) -> void:
	var cp := cam.global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	_cover_t -= dt
	if _cover_t <= 0.0:
		_cover_t = TickPhase.next(_cover_t, 0.4)
		Phys.at_tick(_cover_look)                # its ray on the physics tick (single-threaded, at once)
	sky = move_toward(sky, _cam_sky, dt / 0.3)
	outdoor = sky * (1.0 - shelter.cover)
	_veil_step(cp, dt)
	_rain.global_position = cp + fwd * 7.0 + Vector3(0, 10, 0)
	# not scaled by the camera's sky (1 Dec: under a porch the square beyond lay dry and ringless): each splash under a roof is taken out
	# by the shelter map (_splash_step, catch_at), so the rings fall past the eave and not under it
	var rr := float(state.rain)
	# 27 Nov: the front's rain is drawn by the weather's renderer (weather_fx.gd _targets: the same streaks, depth layers and far
	# curtains as a storm's, lighter). These streaks are what is left for --scape-off, which builds no renderer (no per-drop shelter: the camera's sky).
	var dz := rr * sky if wx_fx == null else 0.0
	if _rain.amount_ratio != dz:
		_rain.amount_ratio = dz
	if _rain.emitting != (dz > 0.01):
		_rain.emitting = dz > 0.01
	# a material write is a material update: only while there is rain to steer, and only once the slant has changed enough to see
	if _rain.emitting:
		var rd := Vector3(wind_dir.x * gust * 0.25, -1, wind_dir.z * gust * 0.25)
		if rd.distance_squared_to(_rain_dir) > 0.0004:
			_rain_dir = rd
			(_rain.process_material as ParticleProcessMaterial).direction = rd
	_splash_step(cp, fwd, rr)
	_debris.global_position = cp + fwd * 6.0 - wind_dir * 8.0 + Vector3(0, 1.5, 0)
	var dr := clampf((gust - 0.35) * 1.4, 0.0, 1.0) * outdoor
	if _debris.amount_ratio != dr:
		_debris.amount_ratio = dr
	if _debris.emitting != (dr > 0.01):
		_debris.emitting = dr > 0.01
	if _debris.emitting:
		var dd := Vector3(wind_dir.x, 0.15, wind_dir.z)
		if dd.distance_squared_to(_debris_dir) > 0.0004:
			_debris_dir = dd
			(_debris.process_material as ParticleProcessMaterial).direction = dd
	_biome_t -= dt
	if _biome_t <= 0.0:
		_biome_t = TickPhase.next(_biome_t, 1.0)
		var biome := RealmLayout.biome_at(cp.x, cp.z)
		match biome:
			"oldforest", "glade": _debris_mat.albedo_color = Color(0.42, 0.3, 0.16)
			"ash", "crag": _debris_mat.albedo_color = Color(0.32, 0.31, 0.31)
			"fen": _debris_mat.albedo_color = Color(0.72, 0.7, 0.62)
			"salt": _debris_mat.albedo_color = Color(0.82, 0.8, 0.74)         # the White Pans lift salt
			_: _debris_mat.albedo_color = Color(0.45, 0.42, 0.25)
		var amb := get_node_or_null("../../Ambience")
		# the Ambience's room, or simply where the camera is: the crypt and its pit hall lie below the
		# open land, and the rain-surface check must not take a point down there for open sky
		var crypt := RealmLayout.in_ossuary(cp) or (amb != null and String(amb.get("reverb_zone")) == "ossuary")
		if crypt:
			surface = "under"                  # deep in the Ossuary: no rain on any roof you could hear
		elif shelter.roof > 0.5 or sky < 0.5:
			surface = "roof"
		elif biome in ["oldforest", "glade"]:
			surface = "leaves"
		elif biome == "fen":
			surface = "water"
		else:
			surface = "open"


## The cloud deck thickens with the rain (and a storm's thunder), drifts with the wind and is lit
## from within by the flashes. A temporary effect like the others: hidden when the sky is clear.
func _veil_step(cp: Vector3, dt: float) -> void:
	if _veil == null or off:
		return
	var want := clampf(float(state.rain) * 0.85 + float(state.thunder) * 0.25 + float(state.mist) * 0.15, 0.0, 1.0)
	_veil_k = move_toward(_veil_k, want, dt / 6.0)
	var on := _veil_k > 0.01
	if _veil.visible != on and not _warm.has("veil"):
		_veil.visible = on
	if not on:
		return
	_veil.global_position = cp
	_veil_drift -= Vector2(wind_dir.x, wind_dir.z) * (0.004 + gust * 0.006) * dt      # (the shader adds it to where it looks)
	_veil_drift = Vector2(fposmod(_veil_drift.x, 10.0), fposmod(_veil_drift.y, 10.0))      # (whole for the second layer's 1.6 x too)
	_veil_mat.set_shader_parameter("drift", _veil_drift)
	var cf := Vector2(snappedf(_veil_k, 0.004), flash * _flash_gain)
	if cf != _veil_sent:
		_veil_sent = cf
		_veil_mat.set_shader_parameter("cover", cf.x)
		_veil_mat.set_shader_parameter("flash", cf.y)


func _bed(s: AudioStream) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = s
	a.bus = _out_bus()
	a.volume_db = -80.0
	add_child(a)
	return a


## The rain bed follows what the rain falls on (eased over ~2 s); the wind bed swells with gusts.
func _beds_step(dt: float) -> void:
	var rain := float(state.rain)
	var want := {"rain_open": 0.0, "rain_leaves": 0.0, "rain_roof": 0.0, "rain_water": 0.0}
	match surface:
		"roof":
			want.rain_roof = 1.0
			want.rain_open = 0.3          # (the street past the eaves)
		"leaves":
			want.rain_leaves = 0.85
			want.rain_open = 0.35
		"water":
			want.rain_water = 0.8
			want.rain_open = 0.5
		"under":
			pass
		_:
			want.rain_open = 1.0
	if off:
		want = {"rain_open": 0.35 + 0.65 * outdoor}
	# r29: +7..8 dB (a storm measured only 1.6 LU over a clear night: the rain was under the beds)
	var tops := RAIN_TOPS
	for k: String in want:
		if k != "rain_open" and not _beds.has(k):
			continue
		var g := move_toward(float(rain_mix.get(k, 0.0)), float(want[k]), dt / 2.0)
		rain_mix[k] = g
		if k == "rain_open":
			_open_rain(float(tops[k]), g * rain, rain, dt)
		else:
			_level(_beds[k], float(tops[k]), g * rain, dt)
	_level(_beds["wind"], -15.0, clampf(gust, 0.0, 1.3) * 0.8 + 0.08, dt)
	if _wind_lp != null:
		_wind_lp.cutoff_hz = lerpf(700.0, 6000.0, smoothstep(0.0, 1.3, gust))       # 14 Dec: louder and brighter, not higher (WIND_BUS)
	_gust_swell(dt)


## The open-ground rain is three recordings crossfaded (equal power) by the rain's strength: drizzle to about 0.25, the heavy bed through the
## middle, the downpour from about 0.9; `g` is the rain bed's level (the surface mix x the rain), as the one synth bed's was.
func _open_rain(top_db: float, g: float, rain: float, dt: float) -> void:
	var t := clampf(rain, 0.0, 1.3)
	var lo := 1.0 - smoothstep(0.2, 0.6, t)
	var hi := smoothstep(0.6, 1.0, t)
	var mid := maxf(0.0, 1.0 - lo - hi)
	_level(_beds["rain_light"], top_db, g * sqrt(lo), dt)
	_level(_beds["rain_heavy"], top_db, g * sqrt(mid), dt)
	_level(_beds["rain_torrential"], top_db, g * sqrt(hi), dt)


## A gust swell (a recorded one-shot) plays as a gust arrives: the gust runs well above its own slow average, with a pause between.
func _gust_swell(dt: float) -> void:
	_gust_slow = lerpf(_gust_slow, gust, 1.0 - exp(-dt / 6.0))
	_gust_cd -= dt
	if _gust_cd > 0.0 or gust - _gust_slow < 0.12 or gust < 0.45:
		return
	_gust_cd = _rng.randf_range(5.0, 9.0)
	_gust_p.stream = Sounds.gust(_rng)
	_gust_p.pitch_scale = _rng.randf_range(0.92, 1.1)
	_gust_p.volume_db = -14.0 + linear_to_db(clampf(gust, 0.3, 1.3)) + linear_to_db(lerpf(0.3, 1.0, clampf(outdoor, 0.0, 1.0)))
	_gust_p.play()


static func _level(a: AudioStreamPlayer, top_db: float, g: float, _dt: float) -> void:
	if g < 0.02:
		if a.playing:
			a.stop()
		return
	a.volume_db = top_db + linear_to_db(clampf(g, 0.0001, 1.3))
	if not a.playing:
		a.play()
