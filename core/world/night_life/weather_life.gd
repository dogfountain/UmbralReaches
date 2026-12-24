extends Node3D
## WHAT THE WEATHER DOES TO THE WORLD (the Weather node's fronts, core/life/wildlife/weather.gd, are the cause; this is
## the effect on the lit night). Read from the weather's `state` and `flash` twice a second and every frame where it eases:
##   WET GROUND      the global shader term `wetness` (realm_ground and terrain shaders) rises with rain over a minute and dries
##                   over several: rougher to glossy, a little darker; the lamps' and fires' own highlights show in it;
##   PUDDLE GLINTS   a ring of flat reflections on the ground round the wanderer (a MultiMesh of 28 soft quads on a 3 m grid, each cell
##                   with its own puddle or none, stable as he walks): pale sky blue, and where a fire or lit window stands within reach
##                   the puddle takes its colour and a bright elongated streak towards the camera;
##   DRIPS           small drops let go from the eaves of the lit windows and towers within 18 m (two a second at most), each with a
##                   small plink where it lands, and the eaves keep dripping a while after the rain stops (DRIP_AFTER);
##   FIRES IN RAIN   the fire cards gutter lower and flicker harder (night_registry rain, gust), and the nearest fire within 12 m
##                   hisses: a puff of steam and a sizzle now and then (a brazier's steady hiss is its own, brazier.gd);
##   BREATH          in the cold (the frost and sleet fronts, a blizzard, freezing sleet, ice or snow falling) a pale puff from the
##                   wanderer's mouth and the folk's (30 Nov, WX-22: it came with the frost front only);
##   HALOS           mist and rain swell every far card into a halo (night_registry haze);
##   LIGHTNING       a flash lights every landmark card (registry flash) for the length of the flash;
##   DAWN MIST       at the end of the night (clock past 0.9) the Weather is told to bring in mist, and the sky pass a pale grey
##                   band low in the east (`dawn`).
## Cost: one MultiMesh draw (28 instances, rewritten at 12 Hz only while it is wet), a global shader float, a handful of pooled
## bursts a second in rain, nothing when it is dry. Settings.night_life off puts every term back to dry. The plink and the sizzle
## are two short streams made in code once (no file), played through Sfx's pool.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const WxState := preload("res://core/weather/wx_state.gd")

const GLINTS := 28
const CELL := 3.0
const REACH := 13.0
const FRONT_FX := ["fogbound", "windstorm", "sleet", "frost"]
const COLD_KINDS := ["blizzard", "freezing_sleet"]   ## the intense weathers (core/weather) cold enough to see breath in
const DRIP_AFTER := 90.0                  ## s the eaves keep dripping once the rain has stopped (the drips thin out over it)

var env: Environment
var _weather: Variant
var _tick := 0.0
var _wet := 0.0
var _mm: MultiMeshInstance3D
var _glint_t := 0.0
var _drip_t := 0.0
var _hiss_t := 4.0
var _ys := {}                              ## cell -> ground y (cached, filled a few rays a frame)
var _dawn_told := false
var _dawn_sent := -1.0
var _breath_t := 0.0
var _rained := DRIP_AFTER                         ## s since rain last fell hard enough to drip (DRIP_AFTER)
static var _plink: AudioStreamWAV
static var _sizzle: AudioStreamWAV
var _sky: ShaderMaterial
static var _tex: ImageTexture


func _ready() -> void:
	_drip_t = TickPhase.first(self, 0.5)
	_plink_wav()                                   # (made now: on the first drip or the first hiss it cost that frame)
	_sizzle_wav()
	top_level = true
	global_transform = Transform3D.IDENTITY
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	var mat := material()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = GLINTS
	mm.visible_instance_count = 0
	_mm = MultiMeshInstance3D.new()
	_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its glints are rewritten from _process
	_mm.set_meta(&"live_pool", true)            # (WorldLanes.cull_scatter leaves a runtime pool alone)
	_mm.name = "Glints"
	_mm.multimesh = mm
	_mm.material_override = mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
	_mm.add_to_group(Groups.CULL_SKIP)
	_mm.visible = false
	add_child(_mm)
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		_sky = env.sky.sky_material as ShaderMaterial


## The puddle glints' material: flat additive soft discs (NightWarm draws one behind the loading cover).
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glint_tex()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _process(delta: float) -> void:
	if not Reg.enabled:
		if _wet > 0.0 or Reg.rain > 0.0 or float(Reg.fx.frost) > 0.0 or float(Reg.fx.fogbound) > 0.0:
			_wet = 0.0
			_publish(0.0, 0.0, 0.0, 0.0)
			_mm.visible = false
		return
	_weather = Reg.weather(get_tree())
	var rain := 0.0
	var mist := 0.0
	var gust := 0.0
	var flash := 0.0
	if _weather != null:
		var st: Dictionary = _weather.get("state")
		rain = float(st.get("rain", 0.0))
		mist = float(st.get("mist", 0.0))
		gust = clampf(float(_weather.get("gust")), 0.0, 1.5)
		flash = clampf(float(_weather.get("flash")), 0.0, 1.0)
	# the night's other weathers: each weight eases to 1 while its front holds, as the front's own state does
	var front_name := String(_weather.get("front")) if _weather != null else "clear"
	for fxn: String in FRONT_FX:
		Reg.fx[fxn] = move_toward(float(Reg.fx[fxn]), 1.0 if front_name == fxn else 0.0, delta / 25.0)
	var fog := float(Reg.fx.fogbound)
	var sleet := float(Reg.fx.sleet)
	var frost := float(Reg.fx.frost)
	Reg.vis = minf(lerpf(1.0, 0.45, fog), 1.0 - clampf(-WxState.fog_depth / 60.0, 0.0, 0.55))       # the intense weather's fog and ash take the far cards too (core/weather)
	Reg.weather_dim = lerpf(1.0, 0.65, fog) * lerpf(1.0, 0.85, sleet) * WxState.dim
	rain = maxf(rain, sleet * 0.9)            # sleet wets the ground as rain does
	rain = maxf(rain, minf(WxState.wet, 1.0))            # and every intense weather that wets the land (torrential rain, monsoon, hail melt)
	mist = maxf(mist, fog)
	# wet: up over about a minute of rain, dry over several
	if rain > _wet:
		_wet = minf(rain, _wet + delta / 60.0)
	else:
		_wet = maxf(rain, _wet - delta / 320.0)
	Reg.rain = rain
	Reg.gust = gust
	Reg.flash = flash
	Reg.haze = clampf(rain * 0.7 + mist * 0.5 + fog, 0.0, 1.0)
	WxState.ground_frost = clampf(maxf(frost + sleet * 0.5, WxState.ice), 0.0, 1.0)
	if WxState.ground_frost != _frost_sent:             # (a global written re-uploads the globals' buffer: only when it moved)
		_frost_sent = WxState.ground_frost
		RenderingServer.global_shader_parameter_set("frost", _frost_sent)
	var cold := maxf(maxf(frost, sleet), maxf(WxState.ice, WxState.snowfall))
	for ck: String in COLD_KINDS:
		cold = maxf(cold, float(WxState.w.get(ck, 0.0)))
	if cold > 0.5 and Reg.indoor < 0.5:
		_breath(delta)
	WxState.ground_wet = _wet
	if _wet != _wet_sent:
		_wet_sent = _wet
		RenderingServer.global_shader_parameter_set("wetness", _wet)
	_dawn()
	if _wet < 0.05:
		_mm.visible = false
		return
	_mm.visible = true
	_glint_t -= delta
	if _glint_t <= 0.0:
		_glint_t = TickPhase.next(_glint_t, 1.0 / 12.0)
		_glints()
	_drip_t -= delta
	if _drip_t <= 0.0:
		_drip_t = TickPhase.next(_drip_t, 0.5)
		_rained = 0.0 if rain > 0.3 else _rained + 0.5
		# after the rain the eaves go on dripping, fewer and fewer (30 Nov, WX-22: they stopped with the rain)
		if _rained < DRIP_AFTER and Reg.indoor < 0.4 and randf() < 1.0 - _rained / DRIP_AFTER:
			_drip()
	_hiss_t -= delta
	if _hiss_t <= 0.0:
		_hiss_t = randf_range(2.5, 5.0)
		if rain > 0.4 and Reg.indoor < 0.4:
			_hiss()


## Breath in the frost: every few seconds a pale puff leaves the wanderer's mouth and the mouths of the folk awake within 14 m (each on its own beat).
func _breath(delta: float) -> void:
	_breath_t -= delta
	if _breath_t > 0.0:
		return
	_breath_t = randf_range(0.7, 1.4)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if player != null and randf() < 0.45:
		var body := player.get_node_or_null("Visual") as Node3D         # (the root never turns: the body does)
		var ahead := -(body if body != null else player).global_basis.z.normalized()
		NightFx.burst(player.global_position + Vector3(0.0, 1.55, 0.0) + ahead * 0.25, Color(0.8, 0.85, 0.95, 0.35), "breath", ahead)
	for f: Variant in Reg.breathers:
		if not is_instance_valid(f):
			continue                    # (14 Dec: code audit) a folk freed with a village or the night
		if randf() < 0.3 and f.awake and not f.held and cp.distance_to((f as Node3D).global_position) < 14.0:
			NightFx.burst((f as Node3D).global_position + Vector3(0.0, 1.55, 0.0), Color(0.8, 0.85, 0.95, 0.35), "breath", -(f as Node3D).global_basis.z)


func _publish(rain: float, mist: float, gust: float, flash: float) -> void:
	Reg.rain = rain
	Reg.gust = gust
	Reg.flash = flash
	Reg.haze = mist
	WxState.ground_wet = 0.0
	WxState.ground_frost = 0.0
	_wet_sent = 0.0
	_frost_sent = 0.0
	RenderingServer.global_shader_parameter_set("wetness", 0.0)
	RenderingServer.global_shader_parameter_set("frost", 0.0)
	Reg.vis = 1.0
	Reg.weather_dim = 1.0
	for fxn: String in FRONT_FX:
		Reg.fx[fxn] = 0.0
	if _sky != null:
		RenderingServer.global_shader_parameter_set("sky_dawn", 0.0)
		_dawn_sent = 0.0


## The end of the night: a pale grey band low in the east and the Weather asked for mist, once.
func _dawn() -> void:
	var c := Reg.clock
	var dawn := maxf(smoothstep(0.88, 1.0, c), smoothstep(0.08, 0.0, c))
	if _sky != null and absf(dawn - _dawn_sent) > 0.002:
		_dawn_sent = dawn
		RenderingServer.global_shader_parameter_set("sky_dawn", dawn)          # (a global: a sky uniform written re-baked the radiance)
	if c > 0.9 and not _dawn_told:
		_dawn_told = true
		if _weather != null:
			_weather.force("mist")
	elif c < 0.5:
		_dawn_told = false


## A ring of puddles on a 3 m grid round the wanderer. A cell has a puddle if its hash says so, at a place and size its hash gives:
## so they stay where they are as he walks, and come and go at the edge. Their colour is the sky's, or the nearest fire's.
func _glints() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var mm := _mm.multimesh
	var cx := floori(cp.x / CELL)
	var cz := floori(cp.z / CELL)
	var n := 0
	var rays := 4
	var lits := 4
	var t := Time.get_ticks_msec() * 0.001
	var reach_cells := int(REACH / CELL) + 1
	for ix in range(cx - reach_cells, cx + reach_cells + 1):
		for iz in range(cz - reach_cells, cz + reach_cells + 1):
			var h := _hash(ix, iz)
			if h < 0.5 or n >= GLINTS:
				continue
			var cell := Vector2i(ix, iz)
			var px := (float(ix) + 0.2 + 0.6 * fposmod(h * 7.0, 1.0)) * CELL
			var pz := (float(iz) + 0.2 + 0.6 * fposmod(h * 13.0, 1.0)) * CELL
			var d2 := (px - cp.x) * (px - cp.x) + (pz - cp.z) * (pz - cp.z)
			if d2 > REACH * REACH:
				continue
			if not _ys.has(cell):
				if rays <= 0:
					continue
				rays -= 1
				if not Phys.open():                  # (physics on its own thread: the cell's ground is found on the next tick)
					_ys_want[cell] = Vector3(px, pz, cp.y)
					Phys.at_tick(_ys_fill)
					continue
				_ys[cell] = _ground(px, pz, cp.y)
			var y: float = _ys[cell]
			if y == INF:
				continue
			var fade := 1.0 - smoothstep(REACH * 0.6, REACH, sqrt(d2))
			var size := 0.9 + 1.6 * fposmod(h * 3.0, 1.0)
			var pos := Vector3(px, y + 0.05, pz)
			# a lit thing within 8 m of the puddle shows in it: warm, and a bright streak drawn towards the camera. The nearest lit row
			# of a cell is kept (a puddle never moves; the rows only change when a fire is lit or put out) and looked at again every
			# 2-4 s, a few cells a tick: it was a pass over every row of the registry for each of up to 28 puddles at 12 Hz.
			var lit: Variant = _lit.get(cell)
			if lit == null or t >= float(_lit_until.get(cell, 0.0)):
				if lits > 0:
					lits -= 1
					lit = _nearest_lit(px, pz)
					_lit[cell] = lit
					_lit_until[cell] = t + 2.0 + 2.0 * fposmod(h * 5.0, 1.0)
				elif lit == null:
					continue                         # its turn comes in a following tick (as the ground rays do)
			var lv: Vector4 = lit
			var col := Color(lv.x, lv.y, lv.z)
			var streak := lv.w
			var shimmer := 0.65 + 0.35 * sin(t * 1.3 + h * 40.0)
			var a := _wet * fade * (0.1 + 0.28 * streak) * shimmer * (1.0 - Reg.indoor)
			var yaw := atan2(cp.x - px, cp.z - pz)
			var sx := size * (1.0 + 0.9 * streak)
			var sz := size * (1.0 - 0.25 * streak)
			mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sz, 1.0, sx)), pos))      # (its own z is the line to the camera)
			mm.set_instance_color(n, Color(col.r, col.g, col.b, a))
			n += 1
	mm.visible_instance_count = n
	if _ys.size() > 400 or _lit.size() > 400:
		var mid := Vector2i(cx, cz)
		for d: Dictionary in [_ys, _lit, _lit_until]:
			for cell: Vector2i in d.keys():
				var off := cell - mid
				if maxi(absi(off.x), absi(off.y)) > reach_cells:           # (only those he has left behind: the ones round him stay as they lie)
					d.erase(cell)


var _wet_sent := -1.0                    ## the "wetness" and "frost" globals as last written
var _frost_sent := -1.0
var _lit := {}                          ## cell -> Vector4(colour rgb, streak): the nearest lit row's reflection in its puddle
var _lit_until := {}                     ## cell -> the clock (s) after which it is looked at again


## The reflection a puddle at (px, pz) takes from the nearest lit row within 8 m: Vector4(colour rgb, streak), the sky's blue and no streak when none.
func _nearest_lit(px: float, pz: float) -> Vector4:
	var col := Color(0.42, 0.56, 0.92)
	var streak := 0.0
	var best := 64.0
	for i in Reg.rows_near(Vector3(px, 0.0, pz), 8.0):
		if Reg.on[i] == 0 or int(Reg.kind[i]) == Reg.Kind.COLD:
			continue
		var q: Vector3 = Reg.pos[i]
		var dd := (q.x - px) * (q.x - px) + (q.z - pz) * (q.z - pz)
		if dd < best:
			best = dd
			col = Reg.row_colour(i)
			streak = 1.0 - sqrt(dd) / 8.0
	return Vector4(col.r, col.g, col.b, streak)


var _ys_want := {}                      ## cell -> (x, z, ref y): puddles waiting for their ground, found on the physics tick


func _ys_fill() -> void:
	for cell: Vector2i in _ys_want:
		var w: Vector3 = _ys_want[cell]
		_ys[cell] = _ground(w.x, w.y, w.z)
	_ys_want.clear()


## The height a puddle would lie at, or INF where none would: water stands only on ground that is level for as far as the
## glint reaches (a bank, a boulder's top, a low roof's edge: a pale sheet with one side in the air).
func _ground(x: float, z: float, ref_y: float) -> float:
	var world := get_world_3d()
	if world == null:
		return INF
	var space := world.direct_space_state
	var y := INF
	for o: Vector2 in [Vector2.ZERO, Vector2(1.4, 0.0), Vector2(-1.4, 0.0), Vector2(0.0, 1.4), Vector2(0.0, -1.4)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x + o.x, ref_y + 4.0, z + o.y), Vector3(x + o.x, ref_y - 6.0, z + o.y), Layers.WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.995:
			return INF
		var h := (hit.position as Vector3).y
		if y == INF:
			y = h
		elif absf(h - y) > 0.08:
			return INF
	return y


static func _hash(ix: int, iz: int) -> float:
	return fposmod(sin(float(ix) * 127.1 + float(iz) * 311.7) * 43758.5453, 1.0)


## A drop from a lit eave near the wanderer.
func _drip() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var pick := -1
	var seen := 0
	for i in Reg.rows_near(cp, 18.0):
		var k := int(Reg.kind[i])
		if Reg.on[i] == 0 or (k != Reg.Kind.WINDOW and k != Reg.Kind.TOWER):
			continue
		if cp.distance_squared_to(Reg.pos[i]) < 18.0 * 18.0:
			seen += 1
			if randi() % seen == 0:
				pick = i
	if pick >= 0:
		var at := (Reg.pos[pick] as Vector3) + Vector3(randf_range(-0.8, 0.8), -0.4, randf_range(-0.8, 0.8))
		NightFx.burst(at, Color(0.7, 0.82, 1.0, 0.8), "drip", Vector3.DOWN)
		# its plink where it lands, a moment later (the drop falls a metre or two): a window's sill or a tower's footing
		if cp.distance_squared_to(at) < 12.0 * 12.0:
			var land := at + Vector3.DOWN * 1.6
			get_tree().create_timer(0.45, false).timeout.connect(func() -> void: Sfx.play_stream(_plink_wav(), land, -20.0, randf_range(0.85, 1.2), 0.05, 16.0), CONNECT_ONE_SHOT)


## Rain on the nearest fire: steam.
func _hiss() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var best := 12.0 * 12.0
	var at := Vector3.INF
	for i in Reg.rows_near(cp, 12.0):
		if Reg.on[i] == 0 or int(Reg.kind[i]) != Reg.Kind.FIRE:
			continue
		var d2 := cp.distance_squared_to(Reg.pos[i])
		if d2 < best:
			best = d2
			at = Reg.pos[i]
	if at != Vector3.INF:
		NightFx.burst(at + Vector3(0.0, 0.3, 0.0), Color(0.8, 0.82, 0.88, 0.45), "steam", Vector3.UP)
		Sfx.play_stream(_sizzle_wav(), at + Vector3(0.0, 0.3, 0.0), -17.0, randf_range(0.9, 1.15), 0.05, 18.0)


## A drop landing: a short damped ping falling in pitch over a tick of noise (0.14 s, mono 22 kHz). Made once.
static func _plink_wav() -> AudioStreamWAV:
	if _plink == null:
		_plink = _wav(0.14, func(t: float, rng: RandomNumberGenerator) -> float:
			var f := lerpf(1700.0, 950.0, minf(1.0, t / 0.08))
			return 0.7 * sin(TAU * f * t + 2.0 * sin(TAU * 40.0 * t)) * exp(-t * 34.0) + 0.25 * rng.randf_range(-1.0, 1.0) * exp(-t * 400.0))
	return _plink


## Rain spitting on coals: a burst of bright noise that dies over a third of a second. Made once.
static func _sizzle_wav() -> AudioStreamWAV:
	if _sizzle == null:
		_sizzle = _wav(0.35, func(t: float, rng: RandomNumberGenerator) -> float:
			var crackle := 1.0 if rng.randf() < 0.004 else 0.0
			return (0.45 * rng.randf_range(-1.0, 1.0) * (1.0 - exp(-t * 60.0)) * exp(-t * 9.0)) + 0.5 * crackle)
	return _sizzle


## A mono 16-bit stream of `secs` from `fn(t, rng)` (-1..1), its low end taken out by a one-pole high-pass (it is all hiss and ping).
static func _wav(secs: float, fn: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(secs * float(rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var data := PackedByteArray()
	data.resize(n * 2)
	var prev_x := 0.0
	var prev_y := 0.0
	for i in n:
		var x: float = fn.call(float(i) / float(rate), rng)
		var y := 0.92 * (prev_y + x - prev_x)
		prev_x = x
		prev_y = y
		data.encode_s16(i * 2, int(clampf(y, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


static func _glint_tex() -> ImageTexture:
	if _tex:
		return _tex
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	_tex = ImageTexture.create_from_image(img)
	return _tex
