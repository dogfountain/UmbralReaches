extends Node
## THE WEATHER'S RENDERER (Luke, 24 Nov: "triple A", "extreme visuals"; the lead's 23-kind review sent the first pass back: "no rain streaks
## at all", "lens drops read as soft white blobs", "no funnel", "no fog volume", "giant out-of-focus orbs"). Draws every intense weather
## kind with SHARED systems, driven by the eased weights in WxState (the director's), never a pile of per-kind scenes:
##   THE AIR               weather_air.gdshader: ONE full-screen pass of depth layers round the camera (drops, flakes, embers, hail,
##                         insects; the far curtains of rain, snow, ash and dust over the land; the haze between: whiteout, dust wall,
##                         rain mist, ash murk). Most of what falls is drawn here: thousands of drops for the cost of one draw.
##   THE NEAR PARTICLES    four pooled GPU particle systems round the camera (streak, flake, glow, chunk) for the drops you pass THROUGH:
##                         stretched along their velocity (weather_mote.gdshaderinc), the lit ones lit by every lamp and fire, sized in
##                         millimetres, faded out within half a metre of the eye. Each pool takes the PROFILE of the strongest kind that
##                         wants it; a profile change fades it out, swaps, fades it in.
##   THE BODY OF AIR       one FogVolume riding with the camera inside the volumetric fog (weather_fog.gdshader): fog banks rolling low,
##                         a blizzard's whiteout, the dust storm's brown wall, ash murk, the ghost mist and its pale shapes: lit by the
##                         lamps and fires like real murk.
##   ONE SKY               weather_sky.gdshader on a sphere in the sky layer: cloud deck, fire sky, aurora, blood sky, void veins, the
##                         storm wall, the lightning's light inside the clouds (flash_dir).
##   ONE KEY LIGHT         a shadowless directional light in the weather's colour; it stands down when the lighting system renders
##                         WxState.light itself (WxState.lit_by_director).
##   THE LENS              weather_post.gdshader (tint, frost, vignette: no screen read) and at High weather_lens.gdshader: small sharp
##                         drops that refract the frame, a few running down.
##   THE FUNNEL            a tornado standing on the land in the world (weather_funnel.gdshader): nested bent cones, a debris skirt, a
##                         ring of wreckage whirling round its foot (GPU particles), visible from the far plane.
##   THE WISPS             will-o'-the-wisps: a few small cold flames low over the ground that drift, hesitate and lead on; their light
##                         goes through WxState local lights (the lighting's budget renders it).
##   THE FIGURES           half-seen pale shapes standing in the ghost mist (weather_ghost.gdshader), there and gone.
##   THE TREMOR            dust trickling from roofs and rock in each jolt, a shake of the view, the fine grit in the air.
## Everything eases per frame (exponential, 0.8 to 1.5 s); toggling a node happens only when it has faded to nothing.
## Cost: nothing when clear (every pool stopped, the air, the fog, the sky and the lens hidden). Load by path; weather.gd builds it.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const SKY_SH := preload("res://core/weather/weather_sky.gdshader")
const POST_SH := preload("res://core/weather/weather_post.gdshader")
const LENS_SH := preload("res://core/weather/weather_lens.gdshader")
const AIR_SH := preload("res://core/weather/weather_air.gdshader")
const MOTE_SH := preload("res://core/weather/weather_mote.gdshader")
const MOTE_ADD_SH := preload("res://core/weather/weather_mote_add.gdshader")
const FOG_SH := preload("res://core/weather/weather_fog.gdshader")
const RL := preload("res://core/world/realm/realm_land.gd")
const Access := preload("res://ui/access.gd")
const AirPush := preload("res://core/weather/air_push.gd")
const CANOPY_SHELTER := 0.45           ## the share of the far rain sheets a full wood's crowns catch (the near drops: the crowns in shelter.gd's map)
const AIR_PUSH_LAYER := 1 << 15         ## render layer 16: only the near weather pools feel the air attractors (spell and fire particles keep their own paths)

const SKY_R := 60.0
const WIND_MS := 16.0                     ## m/s of a full gale (WxState.strength 1)

const Tables := preload("res://core/weather/weather_fx_tables.gd")
const WxShapes := preload("res://core/weather/weather_shapes.gd")
const WxLocals := preload("res://core/weather/weather_locals.gd")
const WxDrips := preload("res://core/weather/weather_drips.gd")
const PROFILES := Tables.PROFILES
const POOLS := Tables.POOLS
const AIR := Tables.AIR
const KIND_AIR := Tables.KIND_AIR
const KIND_HAZE := Tables.KIND_HAZE
const KIND_FOG := Tables.KIND_FOG
const AIR_NIGHT := Color(0.26, 0.28, 0.34)        ## the light on the air of a clear night (moon and sky)
## tiers (Low, Medium, High; LightingQuality.tier()): the air's drop layers (+ two far curtain layers each), the body's density share,
## whether the lens drops draw (they read the screen: one copy of the frame)
const AIR_LAYERS := [3, 4, 5]
const BODY := [0.6, 0.85, 1.0]
const LENS_ON := [false, true, true]

var weather: Variant
var director: Variant
var tier := 1
## THE SLOW FRONT'S RAIN (weather.gd CYCLE: drizzle, storm, sleet), drawn by this renderer like a storm's, lighter (27 Nov; Luke:
## "consistent particles, sometimes as a layer on the screen, like rain"). It had a pool of its own in weather.gd (DrizzleStreaks: 1600
## unlit quads in a box ahead of the camera, none inside 2 m, no depth layers, no far curtains, sleet drawn as rain), so a drizzle and
## a thunderstorm looked like two games' weather and the hand-over between them was a cross-fade of two looks. The densities are the
## share of a full storm's: near streaks, the air's drop layers, the far curtains; a front with thunder in it takes FRONT_STORM more.
const FRONT_NEAR := 0.4
const FRONT_AIR := 0.36
const FRONT_SHEETS := 0.3
const FRONT_STORM := 0.3
var front_rain := -1.0           ## a review scene's hold on the front's rain 0..1 (no Weather node); under 0 the node's own is read
var front_kind := ""             ## ... and its kind: "rain" or "sleet"

var _pools := {}                 ## pool name -> {node, pm, mat, cur, ratio, base_dir, windk, yoff, fwd, dir_sent}
var _att_body: GPUParticlesAttractorSphere3D     ## the wanderer's body in the near pools' air (AirPush): flakes and drops swerve round him
var _att_blast: GPUParticlesAttractorSphere3D    ## the live blast (AirPush.blast): throws them out
var _blast_q: Array = []
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _sky_cache := {}
var _drift := Vector2.ZERO
var _key: DirectionalLight3D
var _post: CanvasLayer
var _post_rect: ColorRect
var _post_mat: ShaderMaterial
var _post_cache := {}
var _lens_rect: ColorRect
var _lens_mat: ShaderMaterial
var _air: MeshInstance3D
var _air_mat: ShaderMaterial
var _air_cache := {}
var _air_cur := ""
var _air_k := 0.0                ## the drop field's eased density (fades out across a profile swap)
var _air_sheet := 0.0
var _air_want := {"id": "", "d": 0.0, "s": 0.0}
var _travel := 0.0
var _hphase := Vector2.ZERO      ## the haze streaks' place at the eye (m along and across the wind) and the drops' own shift under their slant (m, xz):
var _slant_off := Vector2.ZERO   ## both summed (weather_air.gdshader)
var _air_eye := Vector3.ZERO     ## the eye at the last step
var _yaw := 0.0
var _yaw_prev := INF
var _haze_t := {"col": Color(0.2, 0.22, 0.3), "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.6}
var _haze := {"col": Color(0.2, 0.22, 0.3), "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.6}
var _air_light := AIR_NIGHT
var _air_light_t := AIR_NIGHT
var _fog: FogVolume
var _fog_mat: ShaderMaterial
var _fog_cache := {}
var _fog_roll := Vector3.ZERO    ## the fog noise's place at the volume's centre, and how far its figures have drifted (m): both summed
var _fog_drift := Vector2.ZERO
var _fog_t := {"d": 0.0, "alb": Color(0.7, 0.75, 0.8), "emit": Color(0, 0, 0), "top": 8.0, "lumpy": 0.6, "scale": 0.05, "shapes": 0.0}
var _fog_c := {"d": 0.0, "alb": Color(0.7, 0.75, 0.8), "emit": Color(0, 0, 0), "top": 8.0, "lumpy": 0.6, "scale": 0.05, "shapes": 0.0}
var shapes: Node                 ## the weather's bodies: funnel, wisps, figures, tremor (weather_shapes.gd)
var drips: Node3D                ## what drips from crowns and eaves, and the rain on the wanderer (weather_drips.gd)
var _splash_l := Color(-1, -1, -1)      ## the air's light the ground splashes were last given
var locals: Node3D               ## the fires', wisps' and meteors' lights (weather_locals.gd)
var _clock := 0.0
var _out := 1.0                   ## 0..1 the camera is under the open sky (eased): the lens's drops, frost, vignette and tint
var _open := 1.0                  ## 0..1 the camera is not in a room (eased): the haze, the leaves and the insects
var _drops := 1.0                 ## 0..1 the camera is not in a room under the land (eased): what falls. In a room above it the shelter map takes out each drop under the roof
var _wall_k := 0.0
var _wall_ang := 0.0
var _wall_w := 0.5
var _tick := 0.0
var _dens := {}                   ## pool -> {id, dens} wanted now (10 Hz)
var _sky_t := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _sky_cur := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _col_a := Color(0.04, 0.05, 0.1)
var _col_b := Color(0.3, 0.36, 0.7)
var _t_col_a := Color(0.04, 0.05, 0.1)
var _t_col_b := Color(0.3, 0.36, 0.7)
var _light_col := Color(0.4, 0.5, 1.0)
var _light_t := 0.0
var _light_e := 0.0
var _light_up := 0.0
var _post_t := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _post_cur := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _warming := false
var _vp_size := Vector2.ZERO
var _wall_want := {}
var _ground_y := 0.0              ## the land round the camera (the mean of a ring, eased): the floor of the haze and of the fog
var _ground_want := 0.0
var _land_y := 0.0                ## the land at the camera itself
var _land_at := Vector3.INF       ## where it was last looked up
var _ground_t := 0.0
static var _noise_tex: ImageTexture
var _debug := "--wx-debug" in OS.get_cmdline_user_args()   ## a WXFX line a second (look-dev)
var _dbg_t := 0.0


func setup(w: Variant, d: Variant, t: int) -> void:
	name = "WeatherFx"
	weather = w
	director = d
	tier = t
	_tick = TickPhase.first(self, 0.1)              # each periodic tick on its own frame phase (core/util/tick_phase.gd)
	_ground_t = TickPhase.first(self, 0.25)
	var counts := {"streak": LightingQuality.wx_streak(), "flake": LightingQuality.wx_flake(), "glow": LightingQuality.wx_glow(), "chunk": LightingQuality.wx_chunk()}
	for p: String in POOLS:
		_build_pool(p, int(counts[p]))
	_build_attractors()
	_build_sky()
	_build_key()
	_build_post()
	_build_air()
	_build_fog()
	shapes = WxShapes.new()
	add_child(shapes)
	shapes.setup(weather, director, tier)
	locals = WxLocals.new()
	add_child(locals)
	drips = WxDrips.new()
	add_child(drips)
	drips.setup(weather, tier)


# --- building --------------------------------------------------------------------------------------------------

## The air's two attractors (core/weather/air_push.gd), on render layer 16 only: the near pools carry that layer.
func _build_attractors() -> void:
	_att_body = GPUParticlesAttractorSphere3D.new()
	_att_body.name = "AirBody"
	_att_body.cull_mask = AIR_PUSH_LAYER
	_att_body.radius = 1.0
	_att_body.strength = 0.0
	_att_body.attenuation = 1.4
	_att_body.directionality = 0.0
	add_child(_att_body)
	_att_blast = GPUParticlesAttractorSphere3D.new()
	_att_blast.name = "AirBlast"
	_att_blast.cull_mask = AIR_PUSH_LAYER
	_att_blast.radius = 1.0
	_att_blast.strength = 0.0
	_att_blast.attenuation = 0.8
	add_child(_att_blast)


## Every frame: the attractors stand where AirPush says. A body pushes out (negative strength) harder the faster it moves; a blast
## pushes out hard and dies with its front.
func _attractors_step() -> void:
	if _att_body == null:
		return
	var b := AirPush.body()
	if b.w > 0.0:
		var v := AirPush.velocity()
		_att_body.global_position = Vector3(b.x, b.y, b.z)
		_att_body.radius = b.w * 2.2
		_att_body.strength = -(6.0 + 2.2 * minf(v.w, 10.0))
	elif _att_body.strength != 0.0:
		_att_body.strength = 0.0
	if AirPush.live_blast(_blast_q):
		_att_blast.global_position = _blast_q[0]
		_att_blast.radius = float(_blast_q[1]) + 1.5
		_att_blast.strength = -60.0 * float(_blast_q[2])
	elif _att_blast.strength != 0.0:
		_att_blast.strength = 0.0


func _build_pool(pool: String, amount: int) -> void:
	var g := GPUParticles3D.new()
	g.name = "Wx" + pool.capitalize()
	g.layers = 1 | AIR_PUSH_LAYER
	g.amount = amount
	g.lifetime = 4.0
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.amount_ratio = 0.0
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 10.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true               # the quad is stretched along the velocity (weather_mote.gdshaderinc)
	pm.turbulence_enabled = true                  # always on, strength per profile (a flag change would be a new shader variant: no mid-play compile)
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_noise_strength = 0.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.25
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = MOTE_ADD_SH if pool == "glow" else MOTE_SH
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_pools[pool] = {"node": g, "pm": pm, "mat": m, "cur": "", "ratio": 0.0, "base_dir": Vector3(0, -1, 0), "windk": 0.0, "yoff": 8.0, "fwd": 0.0, "dir_sent": Vector3.ZERO, "al_sent": Color(-1, -1, -1)}


func _build_sky() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SH
	_sky_mat.set_shader_parameter("cloud", _noise())
	_sky_mat.render_priority = 0
	_sky = MeshInstance3D.new()
	_sky.name = "WeatherSky"
	var sm := SphereMesh.new()
	sm.radius = SKY_R
	sm.height = SKY_R * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky.mesh = sm
	_sky.material_override = _sky_mat
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 16384.0
	_sky.visible = false
	add_child(_sky)


## One seamless 128 px value-noise image shared by the sky and the air.
static func _noise() -> ImageTexture:
	if _noise_tex:
		return _noise_tex
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.02
	n.fractal_octaves = 5
	var img := n.get_seamless_image(128, 128)
	# its mips (1 Dec): the air's far curtains read it minified under a hard crosswind; without mips the samples aliased into a
	# lattice of crossing lines and arcs over the sky (tornado, gale)
	img.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex


func _build_key() -> void:
	_key = DirectionalLight3D.new()
	_key.name = "WeatherKey"
	_key.light_energy = 0.0
	_key.shadow_enabled = false
	_key.light_specular = 0.4
	_key.visible = false
	add_child(_key)


func _build_post() -> void:
	_post = CanvasLayer.new()
	_post.name = "WeatherLens"
	_post.layer = -10                                # over the 3D world, under every HUD layer
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = LENS_SH
	_lens_rect = ColorRect.new()
	_lens_rect.name = "Drops"
	_lens_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_rect.material = _lens_mat
	_lens_rect.visible = false
	_post.add_child(_lens_rect)
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SH
	_post_rect = ColorRect.new()
	_post_rect.name = "Veil"
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.material = _post_mat
	_post_rect.visible = false
	_post.add_child(_post_rect)
	add_child(_post)


func _build_air() -> void:
	_air_mat = ShaderMaterial.new()
	_air_mat.shader = AIR_SH
	_air_mat.set_shader_parameter("noise", _noise())
	_air_mat.set_shader_parameter("layers", AIR_LAYERS[clampi(LightingQuality.tier(), 0, 2)])
	_air_mat.render_priority = 10
	_air = MeshInstance3D.new()
	_air.name = "WeatherAir"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	_air.mesh = q
	_air.material_override = _air_mat
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_air.extra_cull_margin = 16384.0
	_air.ignore_occlusion_culling = true
	_air.visible = false
	add_child(_air)


func _build_fog() -> void:
	_fog = FogVolume.new()
	_fog.name = "WeatherBody"
	_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_fog.size = Vector3(110, 44, 110)
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = FOG_SH
	_fog.material = _fog_mat
	_fog.visible = false
	add_child(_fog)


# --- per frame ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _warming:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, 0.1)
		_targets()
	_ground_t -= delta
	if _ground_t <= 0.0:
		_ground_t = TickPhase.next(_ground_t, 0.25)
		_land_look(cam.global_position)
	_ground_y = lerpf(_ground_y, _ground_want, 1.0 - exp(-delta))
	var roof := float(weather.get("sky")) if weather != null else 1.0      # (the camera's sky: the lens only)
	_out = lerpf(_out, roof * (1.0 - Reg.indoor), 1.0 - exp(-delta / 0.6))
	# the haze reads only a room: under a porch the rain still falls out past the eave (1 Dec, Hearthward's gate), and in a tavern it
	# falls past the door; each drop under a roof is the shelter map's to take out (weather_mote.gdshaderinc, weather_air.gdshader)
	_open = lerpf(_open, 1.0 - Reg.indoor, 1.0 - exp(-delta / 0.6))
	_drops = lerpf(_drops, 1.0 - Reg.indoor if cam.global_position.y < _land_y - 4.0 else 1.0, 1.0 - exp(-delta / 0.6))
	_pools_step(cam, delta)
	_attractors_step()
	_air_step(cam, delta)
	_fog_step(cam, delta)
	_sky_step(cam, delta)
	_post_step(delta)
	shapes.step(cam, delta, _air_light)
	locals.step(cam.global_position, delta)
	var al := _air_light + Color(0.8, 0.85, 1.0) * WxState.flash * 0.8
	drips.step(cam, delta, al)
	if weather != null and weather.splash_on and absf(al.r - _splash_l.r) + absf(al.g - _splash_l.g) + absf(al.b - _splash_l.b) > 0.004:
		_splash_l = al
		weather.splash_mat.set_shader_parameter("air_light", al)
	if _debug:
		_dbg_t -= delta
		if _dbg_t <= 0.0:
			_dbg_t = TickPhase.next(_dbg_t, 1.0)
			var pl := ""
			for p: String in POOLS:
				pl += " %s=%s:%.2f" % [p, String((_pools[p] as Dictionary).cur), float((_pools[p] as Dictionary).ratio)]
			var evs := ""
			if director != null:
				for e: Dictionary in director.events:
					evs += "%s:%.2f:%s " % [e.id, float(e.env), e.get("foff", "-")]
			print("WXEV ", evs, " ", shapes.debug_line())
			print("WXFX w=%s air=%s %s k=%.2f sheet=%.2f haze=%.4f fog=%s %.3f lens=%.2f flash=%.2f out=%.2f%s" % [str(WxState.w.keys()), _air.visible, _air_cur, _air_k, _air_sheet,
				float(_haze.d), _fog.visible, float(_fog_c.d), float(_post_cur.lens), WxState.flash, _out, pl])


## The land round the eye, four times a second: the mean of his own spot and a 12 m ring (at a bluff's or a pit's edge the height under
## the camera alone stepped 12-24 m, and most of the fog went and came back with it). A cut or a load takes the new place's at once.
func _land_look(cp: Vector3) -> void:
	_land_y = RL.height_at(cp.x, cp.z)
	var sum := _land_y
	for i in 6:
		var a := float(i) * TAU / 6.0
		sum += RL.height_at(cp.x + cos(a) * 12.0, cp.z + sin(a) * 12.0)
	var mean := sum / 7.0
	if cp.distance_to(_land_at) > 30.0:
		_ground_y = mean
	_ground_want = mean
	_land_at = cp


## 10 Hz: what the eased weights ask of each pool, the air, the body, the sky, the light and the lens.
func _targets() -> void:
	_dens.clear()
	for p: String in POOLS:
		_dens[p] = {"id": "", "dens": 0.0}
	var sky_sum := 0.0
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for k in _sky_t:
		_sky_t[k] = 0.0
	var lens := 0.0
	var frost := 0.0
	var vig := 0.0
	var tint := Vector4.ZERO
	var tint_sum := 0.0
	var lcol := Vector3.ZERO
	var lsum := 0.0
	var le := 0.0
	var up := 0.0
	var air_best := 0.0
	var air_id := ""
	var air_d := 0.0
	var air_s := 0.0
	var hz := {"col": Vector3.ZERO, "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.0, "w": 0.0}
	var fg := {"d": 0.0, "alb": Vector3.ZERO, "emit": Vector3.ZERO, "top": 0.0, "lumpy": 0.0, "scale": 0.0, "shapes": 0.0, "w": 0.0}
	var alight := Vector3(AIR_NIGHT.r, AIR_NIGHT.g, AIR_NIGHT.b)
	# after a rain the soaked land breathes: a low mist in the hollows and along the ground while it dries (24 Dec: a storm ended with its
	# last drop). Gone when anything falls again; Low keeps clear air (the haze is the air pass's)
	var after := smoothstep(0.3, 0.9, WxState.ground_wet) * (1.0 - smoothstep(0.05, 0.6, maxf(maxf(WxState.front_rain, WxState.wet), WxState.active)))
	if after > 0.01 and LightingQuality.tier() > 0:
		_haze_add(hz, KIND_HAZE["after_rain"], after)
	for id: String in WxState.w:
		var we := float(WxState.w[id])
		if we < 0.01 or not Kinds.KINDS.has(id):
			continue
		for pair in [["pre", "pn"], ["pre2", "pn2"]]:
			var pid := String(Kinds.f(id, pair[0], ""))
			if pid == "" or not PROFILES.has(pid):
				continue
			var d := we * float(Kinds.f(id, pair[1], 1.0))
			var pool := String((PROFILES[pid] as Dictionary).pool)
			if d > float((_dens[pool] as Dictionary).dens):
				_dens[pool] = {"id": pid, "dens": d}
		if KIND_AIR.has(id):
			var ka: Array = KIND_AIR[id]
			if we * float(ka[1]) > air_best:
				air_best = we * float(ka[1])
				air_id = String(ka[0])
				air_d = float(ka[1]) * we
				air_s = float(ka[2]) * we
		if KIND_HAZE.has(id):
			_haze_add(hz, KIND_HAZE[id], we)
		if KIND_FOG.has(id):
			var f: Dictionary = KIND_FOG[id]
			var fa: Color = f.alb
			var fe: Color = f.emit
			fg.d = maxf(float(fg.d), float(f.d) * we)
			fg.alb = (fg.alb as Vector3) + Vector3(fa.r, fa.g, fa.b) * we
			fg.emit = (fg.emit as Vector3) + Vector3(fe.r, fe.g, fe.b) * we
			fg.top = float(fg.top) + float(f.top) * we
			fg.lumpy = float(fg.lumpy) + float(f.lumpy) * we
			fg.scale = float(fg.scale) + float(f.scale) * we
			fg.shapes = maxf(float(fg.shapes), float(f.get("shapes", 0.0)) * we)
			fg.w = float(fg.w) + we
		var sk: Dictionary = Kinds.f(id, "sky", {})
		var strength := maxf(maxf(float(sk.get("cover", 0.0)), float(sk.get("glow", 0.0))), maxf(float(sk.get("aurora", 0.0)), maxf(float(sk.get("blood", 0.0)), float(sk.get("void_k", 0.0)))))
		if not sk.is_empty():
			for key: String in _sky_t:
				_sky_t[key] = maxf(float(_sky_t[key]), float(sk.get(key, 0.0)) * we)
			var sw := we * maxf(strength, 0.05)
			sky_sum += sw
			var a: Color = sk.get("a", Color(0.04, 0.05, 0.1))
			var b: Color = sk.get("b", Color(0.3, 0.36, 0.7))
			ca += Vector3(a.r, a.g, a.b) * sw
			cb += Vector3(b.r, b.g, b.b) * sw
			# the air takes the weather's light: the storm's cold blue, the fire sky's orange, the dust's amber
			alight = alight.lerp(Vector3(b.r, b.g, b.b) * 0.55 + Vector3(0.05, 0.05, 0.06), clampf(we * 0.6, 0.0, 0.6))
		var li: Dictionary = Kinds.f(id, "light", {})
		if li.has("col"):
			var lc: Color = li.col
			var lw := we * float(li.e)
			lsum += lw
			lcol += Vector3(lc.r, lc.g, lc.b) * lw
			le = maxf(le, lw)
			up = maxf(up, we * (1.0 if float(sk.get("glow", 0.0)) > 0.25 else 0.0))
		var po: Dictionary = Kinds.f(id, "post", {})
		if not po.is_empty():
			lens = maxf(lens, float(po.get("lens", 0.0)) * we)
			frost = maxf(frost, float(po.get("frost", 0.0)) * we)
			vig = maxf(vig, float(po.get("vig", 0.0)) * we)
			if po.has("tint"):
				var tc: Color = po.tint
				tint += Vector4(tc.r, tc.g, tc.b, tc.a) * we
				tint_sum += we
	# the slow front underneath: a candidate like any kind's (the strongest ask of a pool and of the air wins, so a storm's own
	# rain takes over from it without a second layer)
	var fr := front_rain
	var fk := front_kind
	var th := 0.0
	if fr < 0.0:
		fr = 0.0
		if weather != null:
			var st: Dictionary = weather.state
			fr = float(st.get("rain", 0.0))
			th = float(st.get("thunder", 0.0))
			fk = "sleet" if String(weather.front) == "sleet" else "rain"
	if fr > 0.01:
		var fid := "sleet" if fk == "sleet" else "rain"
		var fd := fr * (FRONT_NEAR + FRONT_STORM * th)
		if fd > float((_dens["streak"] as Dictionary).dens):
			_dens["streak"] = {"id": fid, "dens": fd}
		var fa := fr * (FRONT_AIR + FRONT_STORM * th)
		if fa > air_best:
			air_best = fa
			air_id = fid
			air_d = fa
			air_s = fr * (FRONT_SHEETS + FRONT_STORM * th)
	if sky_sum > 0.001:
		ca /= sky_sum
		cb /= sky_sum
		_t_col_a = Color(ca.x, ca.y, ca.z)
		_t_col_b = Color(cb.x, cb.y, cb.z)
	if lsum > 0.001:
		lcol /= lsum
		_light_col = Color(lcol.x, lcol.y, lcol.z)
	_light_t = le * LightingQuality.wx_key()
	_light_up = up
	_post_t.lens = lens if LENS_ON[clampi(LightingQuality.tier(), 0, 2)] else 0.0
	_post_t.frost = frost if LightingQuality.wx_frost() else 0.0
	_post_t.vig = vig
	if tint_sum > 0.001:
		var tv := tint / tint_sum
		_post_t.tint = Color(tv.x, tv.y, tv.z, tv.w * minf(tint_sum, 1.0))
	else:
		_post_t.tint = Color(0, 0, 0, 0)
	_air_want = {"id": air_id, "d": air_d, "s": air_s}
	if float(hz.w) > 0.001:
		var hw := float(hz.w)
		var hcv: Vector3 = (hz.col as Vector3) / hw
		_haze_t = {"col": Color(hcv.x, hcv.y, hcv.z), "d": float(hz.d), "low": float(hz.low) / hw, "streak": float(hz.streak) / hw, "max": float(hz.max)}
	else:
		_haze_t.d = 0.0
	if float(fg.w) > 0.001:
		var fw := float(fg.w)
		var av: Vector3 = (fg.alb as Vector3) / fw
		var ev: Vector3 = (fg.emit as Vector3) / fw
		_fog_t = {"d": float(fg.d) * float(BODY[clampi(LightingQuality.tier(), 0, 2)]), "alb": Color(av.x, av.y, av.z), "emit": Color(ev.x, ev.y, ev.z), "top": float(fg.top) / fw, "lumpy": float(fg.lumpy) / fw, "scale": float(fg.scale) / fw, "shapes": float(fg.shapes)}
	else:
		_fog_t.d = 0.0
		_fog_t.shapes = 0.0
	_air_light_t = Color(alight.x, alight.y, alight.z)
	_wall_want = director.storm_wall() if director != null else {}       # (eased per frame in _sky_step)


## One haze `h` (KIND_HAZE) of weight `we` into the sum `hz`.
static func _haze_add(hz: Dictionary, h: Dictionary, we: float) -> void:
	var hc: Color = h.col
	hz.col = (hz.col as Vector3) + Vector3(hc.r, hc.g, hc.b) * we
	hz.d = maxf(float(hz.d), float(h.d) * we)
	hz.low = float(hz.low) + float(h.low) * we
	hz.streak = float(hz.streak) + float(h.streak) * we
	hz.max = maxf(float(hz.max), float(h.max))
	hz.w = float(hz.w) + we


# --- the near particles -----------------------------------------------------------------------------------------------

func _pools_step(cam: Camera3D, delta: float) -> void:
	var fwd := -cam.global_basis.z * Vector3(1.0, 0.0, 1.0)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var wv := Vector3(WxState.dir.x, 0.0, WxState.dir.y) * WxState.strength * WIND_MS
	var al := _air_light + Color(0.8, 0.85, 1.0) * WxState.flash * 0.8
	for p: String in POOLS:
		var pl: Dictionary = _pools[p]
		var want: Dictionary = _dens.get(p, {"id": "", "dens": 0.0})
		var g: GPUParticles3D = pl.node
		if float(pl.ratio) == 0.0 and float(want.dens) <= 0.0 and not g.emitting:
			continue                                    # (nothing falls and nothing is asked for: most of the pools, most of the night)
		var want_id := String(want.id)
		var shape := float((PROFILES[want_id] as Dictionary).get("shape", 0.0)) if want_id != "" else 0.0
		var dens := float(want.dens) * (_drops if shape < 1.5 else _open)      # (the shelter map takes no leaf or insect out: mote_vertex)
		var cur := String(pl.cur)
		# a profile change: fade the pool out, swap while it is empty, fade in
		var goal := dens
		if want_id != cur and dens > 0.01:
			if float(pl.ratio) > 0.02 and cur != "":
				goal = 0.0
			else:
				_apply(pl, want_id)
				cur = want_id
		var tau := 1.0 if goal > float(pl.ratio) else 1.4
		pl.ratio = lerpf(float(pl.ratio), goal, 1.0 - exp(-delta / tau))
		if float(pl.ratio) < 0.004 and goal <= 0.0:
			pl.ratio = 0.0
		var r := float(pl.ratio)
		if g.amount_ratio != r:
			g.amount_ratio = r
		var on := r > 0.01
		if g.emitting != on:
			g.emitting = on
		if not on or cur == "":
			continue
		g.global_position = cam.global_position + fwd * float(pl.fwd) + Vector3(0, float(pl.yoff), 0)
		if p != "glow":
			# a material write is a material update: only when the air's light has moved enough to see (30 Nov, WX-25: every pool was
			# written every frame, against this file's own rule)
			var sent: Color = pl.al_sent
			if absf(sent.r - al.r) + absf(sent.g - al.g) + absf(sent.b - al.b) > 0.004:
				pl.al_sent = al
				(pl.mat as ShaderMaterial).set_shader_parameter("air_light", al)
		# the fall bends with the wind: its velocity, not its sprite, so the streaks slant as they really move
		var base: Vector3 = pl.base_dir
		var sp := float(pl.speed)
		var vel := base * sp + wv * float(pl.windk)
		var dv := vel.normalized() if vel.length() > 0.01 else Vector3(0, 1, 0)
		if dv.distance_squared_to(pl.dir_sent) > 0.0004:
			pl.dir_sent = dv
			var pm: ParticleProcessMaterial = pl.pm
			pm.direction = dv
			var k := vel.length() / maxf(sp, 0.01)
			pm.initial_velocity_min = float(pl.vmin) * k
			pm.initial_velocity_max = float(pl.vmax) * k


func _apply(pl: Dictionary, id: String) -> void:
	var pr: Dictionary = PROFILES[id]
	var pm: ParticleProcessMaterial = pl.pm
	var g: GPUParticles3D = pl.node
	var m: ShaderMaterial = pl.mat
	pm.color = pr.col
	pm.scale_min = (pr.size as Vector2).x
	pm.scale_max = (pr.size as Vector2).y
	pm.initial_velocity_min = (pr.vel as Vector2).x
	pm.initial_velocity_max = (pr.vel as Vector2).y
	pm.gravity = pr.grav
	pm.spread = float(pr.spread)
	pm.turbulence_noise_strength = float(pr.turb)
	pm.emission_box_extents = pr.box
	g.lifetime = float(pr.life)
	m.set_shader_parameter("len", float(pr.get("len", 0.3)))
	m.set_shader_parameter("width", float(pr.get("width", 0.002)))
	m.set_shader_parameter("shape", float(pr.get("shape", 0.0)))
	m.set_shader_parameter("spin", float(pr.get("spin", 0.0)))
	m.set_shader_parameter("near_fade", float(pr.get("near", 0.5)))
	if pr.has("heat"):
		m.set_shader_parameter("heat", float(pr.heat))
	else:
		m.set_shader_parameter("self_lit", float(pr.get("self", 0.3)))
	pl.cur = id
	pl.base_dir = (pr.dir as Vector3).normalized()
	pl.windk = float(pr.windk)
	pl.yoff = float(pr.yoff)
	pl.fwd = float(pr.fwd)
	pl.vmin = (pr.vel as Vector2).x
	pl.vmax = (pr.vel as Vector2).y
	pl.speed = ((pr.vel as Vector2).x + (pr.vel as Vector2).y) * 0.5
	pl.dir_sent = Vector3.ZERO


# --- the air -----------------------------------------------------------------------------------------------------------

func _air_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.0)
	# the drop field: fade out across a profile swap, like a pool
	var want_id := String(_air_want.id)
	var goal := float(_air_want.d) * _drops
	if want_id != _air_cur and goal > 0.01:
		if _air_k > 0.02 and _air_cur != "":
			goal = 0.0
		else:
			_air_cur = want_id
			_air_cache.erase("mode")
	if want_id == "" and _air_cur != "" and _air_k < 0.004:
		_air_cur = ""
	_air_k = lerpf(_air_k, goal, k)
	_air_sheet = lerpf(_air_sheet, float(_air_want.s) if want_id == _air_cur else 0.0, k)
	for key: String in ["d", "low", "streak", "max"]:
		_haze[key] = lerpf(float(_haze[key]), float(_haze_t[key]), k)
	_haze.col = (_haze.col as Color).lerp(_haze_t.col, k)
	_air_light = _air_light.lerp(_air_light_t, k)
	var hd := float(_haze.d) * (0.25 + 0.75 * _open)
	var vis := (_air_k > 0.004 and _air_cur != "") or hd > 0.0002
	if _air.visible != vis:
		_air.visible = vis
	# the camera's unwrapped yaw: the field stays put while the view turns
	var f := -cam.global_basis.z
	var a := atan2(f.z, f.x)
	if _yaw_prev == INF:
		_yaw_prev = a
	_yaw += wrapf(a - _yaw_prev, -PI, PI)
	_yaw_prev = a
	if absf(_yaw) > 4096.0:
		_yaw = wrapf(_yaw, -PI, PI)
	# the same haze for the flames, spells and glows drawn after the pass (wx_haze.gdshaderinc): the streaks' mean, the pass's scale height
	var hz := Vector4(hd * lerpf(1.0, 0.65, float(_haze.streak)), pow(80.0, float(_haze.low)) / 400.0 if float(_haze.low) > 0.001 else 0.0, _ground_y, float(_haze.max)) if vis else Vector4.ZERO
	if hz != _air_cache.get("wx_haze", Vector4.ZERO):
		_air_cache["wx_haze"] = hz
		RenderingServer.global_shader_parameter_set("wx_haze", hz)
	if not vis:
		return
	var eye := cam.global_position
	var walk := eye - _air_eye
	_air_eye = eye
	_air.global_position = cam.global_position - cam.global_basis.z * 1.0
	var m := _air_mat
	var c := _air_cache
	var flash := WxState.flash
	_s(m, c, "clock", _clock)
	_s(m, c, "yaw", _yaw)
	_s(m, c, "flash", flash)
	_s(m, c, "flash_col", WxState.flash_col)
	_s(m, c, "amb", _air_light)
	_s(m, c, "hcol", WxState.moon_white(_haze.col))          # (W81: the murk in the night's moon-white, not grey)
	_s(m, c, "hden", hd)
	_s(m, c, "hmax", float(_haze.max))
	_s(m, c, "hlow", float(_haze.low))
	_s(m, c, "hstreak", float(_haze.streak))
	_s(m, c, "hground", _ground_y)
	var wv := WxState.dir * WxState.strength * WIND_MS
	# (summed, never speed x the time played: a gust, or the wind veering, threw the whole field across the view; anchored at the eye)
	var hd2 := WxState.dir
	_hphase += Vector2(walk.x * hd2.x + walk.z * hd2.y - wv.length() * delta, walk.z * hd2.x - walk.x * hd2.y)
	_hphase = Vector2(fposmod(_hphase.x, 500.0), fposmod(_hphase.y, 500.0))
	_s(m, c, "hdir", hd2)
	_s(m, c, "hphase", _hphase)
	if _air_cur == "":
		_s(m, c, "dens", 0.0)
		_s(m, c, "sheets", 0.0)
		return
	var pr: Dictionary = AIR[_air_cur]
	if not c.has("mode"):
		_s(m, c, "mode", int(pr.mode))
		_s(m, c, "push_k", float(pr.get("push", 0.25 if int(pr.mode) == 0 else 1.0)))   # (rain and hail are heavy: they barely swerve)
		_s(m, c, "pcol", pr.pcol)
		_s(m, c, "scol", WxState.moon_white(pr.get("scol", Color(0.5, 0.55, 0.65, 0.3))))
		_s(m, c, "rad", float(pr.rad))
		_s(m, c, "cw0", float(pr.cw0))
		_s(m, c, "ch", float(pr.ch))
		_s(m, c, "wob", float(pr.get("wob", 0.0)))
		_s(m, c, "glow_e", float(pr.get("glow", 0.0)))
		_s(m, c, "clump", float(pr.get("clump", 0.0)))
	# the wind's push on the drops, in the WORLD: the shader slants and carries each part of the sky by its own share of it (the
	# field stands in the world, not on the screen: weather_air.gdshader). A wind stronger than three times the fall makes the
	# drops fly faster, not flatter (flatter bends into arcs on the cylinders)
	var fall := float(pr.fall)
	var wd: Vector2 = wv * float(pr.windk)
	var af := maxf(absf(fall), wd.length() / 3.0)
	_travel = fposmod(_travel + af * signf(fall) * delta, 512.0)
	_slant_off += wd / maxf(af, 0.01) * walk.y
	var speed := sqrt(af * af + wd.length_squared())
	var slen := float(pr.slen) + (speed / 90.0 * float(pr.get("blur", 1.0)) if int(pr.mode) == 1 or int(pr.mode) == 3 else 0.0)
	_s(m, c, "travel", _travel)
	_s(m, c, "fall_sign", signf(fall))
	_s(m, c, "wdrift", wd)
	_s(m, c, "slant_off", _slant_off)
	_s(m, c, "fall_speed", af)
	_s(m, c, "slen", slen)
	# under a wood's canopy what falls from above is thinned (WxState.forest, NightAir's tree count): the crowns catch it
	_s(m, c, "dens", _air_k * ((1.0 - CANOPY_SHELTER * WxState.forest) if fall > 0.0 else 1.0))
	_s(m, c, "sheets", _air_sheet)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("wx_haze", Vector4.ZERO)


# --- the body of air (the FogVolume) ---------------------------------------------------------------------------------------

func _fog_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.5)
	for key: String in ["d", "top", "lumpy", "scale", "shapes"]:
		_fog_c[key] = lerpf(float(_fog_c[key]), float(_fog_t[key]), k)
	_fog_c.alb = (_fog_c.alb as Color).lerp(_fog_t.alb, k)
	_fog_c.emit = (_fog_c.emit as Color).lerp(_fog_t.emit, k)
	var d := float(_fog_c.d) * (1.0 - Reg.indoor)
	var vis := d > 0.0008
	if _fog.visible != vis:
		_fog.visible = vis
	if not vis:
		return
	var at := Vector3(cam.global_position.x, _ground_y + 14.0, cam.global_position.z)
	var go := WxState.dir * WxState.strength * WIND_MS * 0.6 * delta
	_fog_drift += go
	_fog_roll += (at - _fog.global_position - Vector3(go.x, 0.0, go.y)) * float(_fog_c.scale)
	_fog.global_position = at
	var m := _fog_mat
	var c := _fog_cache
	_s(m, c, "dens", d)
	_s(m, c, "alb", _fog_c.alb)
	_s(m, c, "emit", _fog_c.emit)
	_s(m, c, "top", float(_fog_c.top))
	_s(m, c, "lumpy", float(_fog_c.lumpy))
	_s(m, c, "scale", float(_fog_c.scale))
	_s(m, c, "shapes", float(_fog_c.shapes))
	_s(m, c, "ground", _ground_y)
	_s(m, c, "roll", _fog_roll)
	_s(m, c, "drift", _fog_drift)
	_s(m, c, "clock", _clock)


# --- the sky, the light and the lens ---------------------------------------------------------------------------

func _sky_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.2)
	var any := 0.0
	for key: String in _sky_cur:
		_sky_cur[key] = lerpf(float(_sky_cur[key]), float(_sky_t[key]), k)
		any = maxf(any, float(_sky_cur[key]))
	# the storm wall on the horizon: eased by angle and strength
	var wk := 0.0
	var wang := _wall_ang
	var ww := _wall_w
	if not _wall_want.is_empty():
		wk = float(_wall_want.k)
		var wd: Vector2 = _wall_want.dir
		wang = wd.angle()
		ww = float(_wall_want.width)
	if wk > 0.01 and _wall_k < 0.01:
		_wall_ang = wang
	_wall_k = lerpf(_wall_k, wk, 1.0 - exp(-delta / 1.5))
	_wall_ang = lerp_angle(_wall_ang, wang, 1.0 - exp(-delta / 2.0))
	_wall_w = lerpf(_wall_w, ww, k)
	var flash := WxState.flash
	any = maxf(any, maxf(_wall_k, flash * 0.5))
	var vis := any > 0.008
	if _sky.visible != vis:
		_sky.visible = vis
	if vis:
		_col_a = _col_a.lerp(_t_col_a, k)
		_col_b = _col_b.lerp(_t_col_b, k)
		_sky.global_position = cam.global_position
		var wd2 := Vector2(WxState.dir.x, WxState.dir.y)
		_drift -= wd2 * (0.004 + WxState.strength * 0.02 + WxState.shear * 0.015) * delta
		_drift = Vector2(fposmod(_drift.x, 10.0), fposmod(_drift.y, 10.0))      # (the shader adds it to where it looks: minus goes with the wind; at 10 both its layers have turned whole times)
		_s(_sky_mat, _sky_cache, "cover", float(_sky_cur.cover))
		_s(_sky_mat, _sky_cache, "glow", float(_sky_cur.glow))
		_s(_sky_mat, _sky_cache, "aurora", float(_sky_cur.aurora))
		_s(_sky_mat, _sky_cache, "blood", float(_sky_cur.blood))
		_s(_sky_mat, _sky_cache, "void_k", float(_sky_cur.void_k))
		_s(_sky_mat, _sky_cache, "col_a", Vector3(_col_a.r, _col_a.g, _col_a.b))
		_s(_sky_mat, _sky_cache, "col_b", Vector3(_col_b.r, _col_b.g, _col_b.b))
		_s(_sky_mat, _sky_cache, "wall", _wall_k)
		_s(_sky_mat, _sky_cache, "wall_dir", Vector2(cos(_wall_ang), sin(_wall_ang)))
		_s(_sky_mat, _sky_cache, "wall_w", _wall_w)
		_s(_sky_mat, _sky_cache, "flash", flash)
		_s(_sky_mat, _sky_cache, "flash_dir", WxState.flash_dir)
		_s(_sky_mat, _sky_cache, "drift", _drift)
		_s(_sky_mat, _sky_cache, "clock", _clock)
		_s(_sky_mat, _sky_cache, "calm", Access.flash())
	# the key light: the weather's colour on the land, eased (the lighting system takes it over once it renders WxState.light)
	_light_e = lerpf(_light_e, 0.0 if WxState.lit_by_director or WxState.key_by_air else _light_t, k)
	var lv := _light_e > 0.004
	if _key.visible != lv:
		_key.visible = lv
	if lv:
		_key.light_energy = _light_e
		_key.light_color = _light_col
		var up := clampf(_light_up, 0.0, 1.0)
		var d := Vector3(-0.3, -1.0, -0.2).lerp(Vector3(0.25, 0.9, 0.2), up)
		_key.global_basis = Basis.looking_at(d.normalized(), Vector3.RIGHT if up > 0.5 else Vector3.UP)
		_key.global_position = cam.global_position


func _post_step(delta: float) -> void:
	var k := 1.0 - exp(-delta / 0.9)
	# indoors the weather's screen gives way (30 Nov, WX-20: only the lens drops did; frost crept over the screen and the storm's vignette
	# and tint stayed full in the tavern): frost and vignette go with the open sky, the tint keeps half (the night's colour through a window)
	_post_cur.lens = lerpf(float(_post_cur.lens), float(_post_t.lens) * _out, k)
	_post_cur.frost = lerpf(float(_post_cur.frost), float(_post_t.frost) * _out, k)
	_post_cur.vig = lerpf(float(_post_cur.vig), float(_post_t.vig) * _out, k)
	var tc: Color = _post_cur.tint
	var tt: Color = _post_t.tint
	_post_cur.tint = tc.lerp(Color(tt.r, tt.g, tt.b, tt.a * lerpf(0.5, 1.0, _out)), k)
	var vs := get_viewport().get_visible_rect().size
	if vs != _vp_size and vs.y > 1.0:
		_vp_size = vs
		_post_mat.set_shader_parameter("aspect", vs.x / vs.y)
		_lens_mat.set_shader_parameter("aspect", vs.x / vs.y)
	var lv := float(_post_cur.lens) > 0.006
	if _lens_rect.visible != lv:
		_lens_rect.visible = lv
	if lv:
		_s(_lens_mat, _post_cache, "lens", float(_post_cur.lens))
		_lens_mat.set_shader_parameter("clock", _clock)
	var any := maxf(float(_post_cur.frost), maxf(float(_post_cur.vig), (_post_cur.tint as Color).a))
	var vis := any > 0.006
	if _post_rect.visible != vis:
		_post_rect.visible = vis
	if not vis:
		return
	_s(_post_mat, _post_cache, "frost", float(_post_cur.frost))
	_s(_post_mat, _post_cache, "vig", float(_post_cur.vig))
	_s(_post_mat, _post_cache, "tint", _post_cur.tint)


## A shader parameter written only when it moved (a uniform write is a material update).
func _s(mat: ShaderMaterial, cache: Dictionary, key: String, v: Variant) -> void:
	var old: Variant = cache.get(key)
	if old != null and typeof(old) == typeof(v) and old == v:
		return
	cache[key] = v
	mat.set_shader_parameter(key, v)


# --- the loading cover ------------------------------------------------------------------------------------------------

## Show every pool once with the first of its profiles (each pool's material and process; 30 Nov, WX-24: this said every profile of every
## pool, the loop takes the first and breaks), the air in every mode, the body, the sky, the lens, the funnel, the wisps, a figure and the
## trickle at `at` so their shaders, particle processes and pipelines compile under the loading screen; warm(false) puts everything back.
func warm(on: bool, at := Vector3.ZERO) -> void:
	_warming = on
	if on:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			for id: String in PROFILES:
				if String((PROFILES[id] as Dictionary).pool) == p:
					_apply(pl, id)
					break
			g.global_position = at
			g.amount_ratio = 1.0
			g.emitting = true
		_sky.global_position = at
		_sky_mat.set_shader_parameter("cover", 0.5)
		_sky_mat.set_shader_parameter("aurora", 0.5)
		_sky_mat.set_shader_parameter("wall", 0.5)
		_sky.visible = true
		_air_mat.set_shader_parameter("dens", 0.5)
		_air_mat.set_shader_parameter("sheets", 0.5)
		_air_mat.set_shader_parameter("hden", 0.01)
		_air_mat.set_shader_parameter("hstreak", 0.5)
		_air_mat.set_shader_parameter("hlow", 0.5)
		_air.global_position = at
		_air.visible = true
		_fog_mat.set_shader_parameter("dens", 0.001)
		_fog_mat.set_shader_parameter("shapes", 0.5)
		_fog.global_position = at
		_fog.visible = true
		_post_mat.set_shader_parameter("frost", 0.5)
		_post_mat.set_shader_parameter("tint", Color(0.3, 0.2, 0.1, 0.1))
		_post_rect.visible = true
		_lens_mat.set_shader_parameter("lens", 0.5)
		_lens_rect.visible = true
		_key.visible = true
		_key.light_energy = 0.001
		_key.global_position = at
		shapes.warm(true, at)
		locals.warm(true, at)
		drips.warm(true, at)
	else:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			g.amount_ratio = 0.0
			g.emitting = false
			pl.cur = ""
			pl.ratio = 0.0
		_sky.visible = false
		_sky_cache.clear()
		_post_rect.visible = false
		_lens_rect.visible = false
		_post_cache.clear()
		_post_mat.set_shader_parameter("frost", 0.0)
		_post_mat.set_shader_parameter("tint", Color(0, 0, 0, 0))
		_lens_mat.set_shader_parameter("lens", 0.0)
		_sky_mat.set_shader_parameter("cover", 0.0)
		_sky_mat.set_shader_parameter("aurora", 0.0)
		_sky_mat.set_shader_parameter("wall", 0.0)
		_air.visible = false
		_air_cache.clear()
		_air_mat.set_shader_parameter("dens", 0.0)
		_air_mat.set_shader_parameter("sheets", 0.0)
		_air_mat.set_shader_parameter("hden", 0.0)
		_fog.visible = false
		_fog_cache.clear()
		_fog_mat.set_shader_parameter("dens", 0.0)
		_key.visible = false
		_key.light_energy = 0.0
		shapes.warm(false)
		locals.warm(false)
		drips.warm(false)
