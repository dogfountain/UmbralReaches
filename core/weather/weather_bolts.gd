extends Node
## THE LIGHTNING SYSTEM AND WHAT FALLS FROM THE SKY (Luke, 24 Nov: "forked lightning bolts in the sky (a real branching mesh), the land lit for
## a frame with sharp shadows, thunder delayed by the bolt's distance, occasional strikes on high ground that scorch it"; "for things like
## meteors they can visibly strike the ground and produce explosion here and there"). ONE system for every weather that throws lightning
## (thunderstorm, hail, monsoon, tornado, void, eclipse, dry lightning), the starfall's meteors and the ember hail's falling bombs:
##   BOLTS     a pool of three slots. A strike builds a branching ribbon mesh (a main stroke, three to five branches, each with its own twigs)
##             drawn with weather_bolt.gdshader in the weather's colour. A NEAR strike (within 300 m) stands in the world with real depth from
##             the cloud base to the ground (the trees in front hide it, the land behind does not); a far one is drawn in the sky layer.
##             Strikes favour the view (most land where you look) and a tornado's foot. The flash flickers: on, off, a return stroke, a
##             dying glow, its gain falling with distance.
##   SHEETS    sheet lightning inside the clouds between strikes: a flicker that lights the deck from within toward one side, a far roll.
##   LIGHT     WxState.flash / flash_dir / flash_col every frame (the sky, the air, the lighting's contract read them), a pooled omni at the
##             foot of a near strike, and the "flash" directional light from the strike's side (sharp shadows at High), which stands down
##             when the lighting system renders the contract (WxState.lit_by_director).
##   THUNDER   arrives after the flash by distance / 343 m/s: a sharp crack near, a long roll far, the Weather's `thundered` signal.
##   STRIKES   a strike seeks HIGH ground (of five looks near its pick the highest); it scorches it and, for dry lightning, starts a grass
##             fire. If the wanderer stands exposed on a rise in a storm, a strike may come for him, telegraphed 1.4 s ahead.
##   METEORS   the starfall: streaks across the sky (a burning head, a tail that burns out) and now and then one that comes DOWN in view:
##             its head lights the land as it passes (a moving light), it strikes with a blinding flash, a fireball, a shockwave ring, debris
##             and burning fragments thrown out, a smoke column drifting on the wind, a boom by distance, a jolt of the view by distance, a
##             cooling stone glowing in the crater (a local light, for a minute). Mostly far; now and then close, and then fair: a rising
##             glow and a marked spot 2.6 s ahead, and it hurts only within 4.5 m.
##   BOMBS     the ember hail's bigger embers striking near: a burst of fire and sparks, a small burn.
##   IMPACTS   every ground strike is announced: the Weather's `impact(pos, radius, kind)` signal and, when the surface cover runs,
##             cover_sim.gd's static impact() (the crater, scorch and cracks are the surface cover's).
## Cost: nothing when no storm is on; a strike builds one small mesh (about 600 vertices); an impact a few pooled bursts. All nodes are
## made once; every burst's emitter is built under the loading cover (warm).

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const BOLT_SH := preload("res://core/weather/weather_bolt.gdshader")
const RL := preload("res://core/world/realm/realm_land.gd")
const Access := preload("res://ui/access.gd")
const LifeSynth := preload("res://core/life/wildlife/life_synth.gd")
const ScapeSynth := preload("res://core/life/wildlife/scape_synth.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const COVER_SIM := "res://core/weather/cover_sim.gd"
const Flora := preload("res://core/world/realm/realm_flora.gd")
const TREE_CELL := 32.0                      ## the struck-tree lookup grid (m)
const BURNING := 3                           ## trees burning at once at most

const SKY_R := 60.0
const SOUND_MS := 343.0
const SLOTS := 3
const SCORCHES := 6
const HIGH_LOOKS := 5
const REAL_D := 300.0                        ## a strike nearer than this stands in the world (the far plane is 420 m)
const METEOR_SLOTS := 2

## the impact's bursts (Vfx pools an emitter per colour and options: these exact ones are built under the loading cover)
const FIREBALL := {"count": 46, "life": 1.1, "speed": Vector2(5.0, 18.0), "size": 0.9, "gravity": -5.0, "spread": 75.0, "damping": 1.8}
const FRAGMENTS := {"count": 34, "life": 2.2, "speed": Vector2(7.0, 19.0), "size": 0.16, "gravity": 9.0, "spread": 65.0, "damping": 0.25, "trail": 0.35}
const DEBRIS := {"count": 40, "life": 2.0, "speed": Vector2(6.0, 17.0), "size": 0.35, "gravity": 9.5, "spread": 60.0, "damping": 0.3, "additive": false}
const SMOKE := {"count": 22, "life": 7.0, "speed": Vector2(2.0, 7.0), "size": 5.0, "gravity": -1.1, "spread": 22.0, "damping": 0.7, "additive": false}
const CORE := {"count": 8, "life": 0.55, "speed": Vector2(0.5, 3.0), "size": 3.2, "gravity": -3.0, "spread": 180.0, "damping": 2.0, "scale_var": 0.4}
const COL_CORE := Color(3.2, 2.2, 1.2)
const BOMB := {"count": 26, "life": 0.9, "speed": Vector2(3.0, 9.0), "size": 0.12, "gravity": 7.0, "spread": 70.0, "damping": 0.6, "trail": 0.2}
const COL_FIRE := Color(2.6, 1.25, 0.45)
const COL_FRAG := Color(2.4, 0.9, 0.25)
const COL_DEBRIS := Color(0.12, 0.1, 0.08, 1.0)
const COL_SMOKE := Color(0.16, 0.145, 0.135, 0.55)

var weather: Variant                         ## the Weather node (core/life/wildlife/weather.gd)
var director: Variant                        ## the WeatherDirector
var tier := 1
var rng := RandomNumberGenerator.new()
var fires: Array[Dictionary] = []           ## live grass fires: {pos, t, life} (the play seat reads them)
var strikes := 0                            ## all strikes so far
var meteors := 0                            ## meteors that came down
var landed_ms := 0                          ## when the last one struck (Time.get_ticks_msec)
var last := {}                              ## the last strike: {at, dist, delay, near, high}

var _slots: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _key: DirectionalLight3D
var _scorch: Array[Dictionary] = []
var _scorch_i := 0
var _snd: Array[AudioStreamPlayer3D] = []
var _snd_i := 0
var _pend: Array[Dictionary] = []           ## strikes called for the wanderer: {t, at}
var _auto_t := 0.0
var _streak_t := 4.0
var _fall_t := 8.0                          ## the next meteor to come down
var _bomb_t := 3.0
var _fire_t := 0.0
var _sheet_t := 3.0
var _sheet := {"t": -1.0, "gain": 0.0, "dir": Vector3.UP, "len": 0.5}
var _met: Array[Dictionary] = []            ## meteor slots: {mi, mat, t, dur, a, b, at, land, near, dist, warned}
var _booms: Array[Dictionary] = []          ## impacts whose sound and shock are still on their way: {t, at, dist, big}
var _stones: Array[Dictionary] = []         ## cooling stones: {at, t, life, key}
var _flash_imp := {"t": -1.0, "gain": 0.0, "at": Vector3.ZERO}
var _tex: ImageTexture
var _warming := false
var _warn_l := {}                           ## the warning glow's local light (one dictionary, reused)
var _roll_t := -1.0                         ## a far roll of thunder after sheet lightning (seconds to go)
var _roll_dir := Vector3.FORWARD
var _queue: Array[Dictionary] = []          ## second strikes of a pair, a beat later: {t, at, col, fire} (at most four)
var _sizes := {}                            ## burst options per size, built once
var _debug := "--wx-debug" in OS.get_cmdline_user_args()   ## a WXBOLT line per strike (look-dev)
var _tree_grid := {}                        ## Vector2i cell -> PackedInt32Array of RealmFlora.trees indices (built in slices)
var _tree_i := 0
var _burning: Array[Dictionary] = []        ## struck trees on fire: {top, base, h, t, life, tick, smoke, key, light}


func setup(w: Variant, d: Variant, t: int, seed_v: int) -> void:
	name = "WeatherBolts"
	weather = w
	director = d
	tier = t
	rng.seed = seed_v + 99
	_auto_t = TickPhase.first(self, 0.25)           # each periodic tick on its own frame phase (core/util/tick_phase.gd)
	_fire_t = TickPhase.first(self, 0.45)
	for i in SLOTS:
		var mat := ShaderMaterial.new()
		mat.shader = BOLT_SH
		var mi := MeshInstance3D.new()
		mi.name = "Bolt%d" % i
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		var bm := ArrayMesh.new()
		mi.mesh = bm
		_slots.append({"mi": mi, "mat": mat, "mesh": bm, "t": -1.0, "gain": 1.0, "dist": 0.0, "at": Vector3.ZERO, "snd": -1.0, "near": false, "kind": 0, "real": false})
	for i in METEOR_SLOTS:
		var mat2 := ShaderMaterial.new()
		mat2.shader = BOLT_SH
		var mi2 := MeshInstance3D.new()
		mi2.name = "Meteor%d" % i
		mi2.material_override = mat2
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi2.extra_cull_margin = 16384.0
		mi2.top_level = true
		mi2.visible = false
		add_child(mi2)
		var mm := ArrayMesh.new()
		mi2.mesh = mm
		_met.append({"mi": mi2, "mat": mat2, "mesh": mm, "light": {}, "t": -1.0, "dur": 2.0, "a": Vector3.ZERO, "b": Vector3.ZERO, "at": Vector3.ZERO, "land": false, "near": false, "dist": 0.0, "warned": false})
	for i in LightingQuality.WX_STRIKE_LIGHTS[clampi(t, 0, 2)]:
		var l := OmniLight3D.new()
		l.name = "StrikeLight%d" % i
		l.omni_range = 70.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.light_specular = 0.6
		l.visible = false
		add_child(l)
		_lights.append(l)
	_key = DirectionalLight3D.new()
	_key.name = "FlashKey"
	_key.light_energy = 0.0
	_key.shadow_enabled = LightingQuality.WX_FLASH_SHADOW[clampi(t, 0, 2)]
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key.directional_shadow_max_distance = 90.0
	_key.light_angular_distance = 0.15
	_key.visible = false
	add_child(_key)
	_tex = _ring_tex()
	for i in SCORCHES:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		qm.orientation = PlaneMesh.FACE_Y
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = _tex
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visible = false
		q.top_level = true
		add_child(q)
		_scorch.append({"mi": q, "mat": m, "t": -1.0, "life": 60.0, "pos": Vector3.ZERO, "fire": false})
	for i in 3:
		var p := AudioStreamPlayer3D.new()
		p.name = "Thunder%d" % i
		p.bus = &"AmbOut" if AudioServer.get_bus_index("AmbOut") >= 0 else &"Ambience"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength = 0.6
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_snd.append(p)
	# the synths build once, here (behind the loading cover), never at the first strike
	ScapeSynth.stream("crack")
	LifeSynth.stream("thunder")


func _process(delta: float) -> void:
	if director == null or _warming:
		return
	var dt := delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var fwd := -cam.global_basis.z if cam != null else Vector3.FORWARD
	_auto(dt, cp, fwd)
	_pending(dt)
	_streaks(dt, cp, fwd)
	_meteors_step(dt, cp)
	_bombs(dt, cp, fwd)
	_booms_step(dt, cp)
	_stones_step(dt)
	_sheets(dt, cp, fwd)
	_trees_index()
	_burn_step(dt)
	_animate(dt, cp)
	_scorches(dt)
	_fire_step(dt)


# --- calling strikes ---------------------------------------------------------------------------------------------

func _auto(dt: float, cp: Vector3, fwd: Vector3) -> void:
	_auto_t -= dt
	if _auto_t > 0.0:
		return
	_auto_t = TickPhase.next(_auto_t, 0.25)
	var sp: float = director.get("speed")
	for e: Dictionary in director.bolt_events():
		var bk: Dictionary = Kinds.f(e.id, "bolt", {})
		e.bolt_t = float(e.bolt_t) - 0.25 * sp
		if float(e.bolt_t) > 0.0:
			continue
		var rate := float(bk.get("rate", 6.0)) * float(e.env)
		e.bolt_t = (60.0 / maxf(rate, 0.5)) * rng.randf_range(0.35, 1.7)
		var n := 1 + (1 if rng.randf() < 0.22 else 0)       # now and then a pair, a beat apart
		for k in n:
			var at := _pick(e, cp, fwd, bk)
			if at == Vector3.INF:
				continue
			# a fire-starting bolt (dry lightning) often finds a tree: it splits, burns and smokes
			if bool(bk.get("fire", false)) and k == 0 and rng.randf() < 0.45 and at.distance_to(cp) < 380.0:
				var ti := tree_near(Vector2(at.x, at.z), 45.0)
				if ti >= 0:
					strike_tree(ti, bk.get("col", Color(1.4, 1.1, 0.8)))
					continue
			strike(at, bk.get("col", Color(0.85, 0.9, 1.4)), {"fire": bool(bk.get("fire", false)), "delay": 0.0 if k == 0 else rng.randf_range(0.2, 0.7)})


## Where this storm's next strike lands: in its body, on the highest of five looks; near the wanderer when he is under it, mostly in the
## half of the land he is looking at (lightning seen is half the drama); round a tornado's foot; and for the exposed wanderer on a rise,
## now and then at him (telegraphed).
func _pick(e: Dictionary, cp: Vector3, fwd: Vector3, bk: Dictionary) -> Vector3:
	var c := Vector2(cp.x, cp.z)
	var fa := atan2(fwd.z, fwd.x)
	var r: float = e.r
	var body: Vector2 = e.c
	var base := c
	if WxState.funnel != Vector3.INF and bool(Kinds.f(e.id, "funnel", false)) and rng.randf() < 0.45:
		var af := rng.randf() * TAU
		base = Vector2(WxState.funnel.x, WxState.funnel.z) + Vector2(cos(af), sin(af)) * rng.randf_range(15.0, 70.0)
	elif r > 0.0:
		var under := c.distance_to(body) < r * 1.05
		if under and rng.randf() < 0.6:
			var a := fa + rng.randf_range(-0.9, 0.9) if rng.randf() < 0.7 else rng.randf() * TAU
			base = c + Vector2(cos(a), sin(a)) * rng.randf_range(45.0, 260.0)       # a strike you can see land
		else:
			var a2 := rng.randf() * TAU
			base = body + Vector2(cos(a2), sin(a2)) * r * sqrt(rng.randf()) * 0.95
	else:
		var a3 := fa + rng.randf_range(-1.0, 1.0) if rng.randf() < 0.65 else rng.randf() * TAU
		base = c + Vector2(cos(a3), sin(a3)) * rng.randf_range(150.0, 1100.0)
	var ob := RealmLayout.OUTER.grow(-8.0)
	base = Vector2(clampf(base.x, ob.position.x, ob.end.x), clampf(base.y, ob.position.y, ob.end.y))
	# the wanderer on a rise, in the open, under this storm: the sky may come for him
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
	if player != null and float(e.s) > 0.5 and rng.randf() < 0.3 * float(bk.get("high", 0.3)) * WxState.strike_risk * 2.0 and _exposed(player):
		_pend.append({"t": 1.4, "at": player.global_position, "told": false})
		return Vector3.INF
	var best := Vector3.INF
	for i in HIGH_LOOKS:
		var q := base + Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-45.0, 45.0)) * (1.0 if i > 0 else 0.0)
		var h := RL.height_at(q.x, q.y)
		if best == Vector3.INF or h > best.y:
			best = Vector3(q.x, h, q.y)
	return best


## The wanderer stands in the open on a rise: his ground is 2.5 m above the mean of eight points 22 m round him, and no roof is over him.
func _exposed(p: Node3D) -> bool:
	if float(weather.get("outdoor")) < 0.5:
		return false
	var pos := p.global_position
	var sum := 0.0
	for i in 8:
		var a := float(i) * TAU / 8.0
		sum += RL.height_at(pos.x + cos(a) * 22.0, pos.z + sin(a) * 22.0)
	return pos.y - sum / 8.0 > 2.5


func _pending(dt: float) -> void:
	var i := _pend.size() - 1
	while i >= 0:
		var p := _pend[i]
		p.t = float(p.t) - dt
		var at: Vector3 = p.at
		if not bool(p.told):
			p.told = true
			NightFx.burst(at + Vector3(0, 0.3, 0), Color(0.7, 0.8, 1.6), "arena_mark", Vector3.UP)
		elif float(p.t) < 0.7 and not bool(p.get("told2", false)):
			p.told2 = true
			NightFx.burst(at + Vector3(0, 1.2, 0), Color(1.0, 1.2, 2.0), "kindle", Vector3.UP)
		if float(p.t) <= 0.0:
			_pend.remove_at(i)
			strike(at, Color(0.85, 0.9, 1.4), {"seek": true})
		i -= 1


## A forked bolt at `at` (a world point on the ground). opts: fire (start a grass fire), seek (called for the wanderer: hurts within 3 m),
## delay (seconds to wait first).
func strike(at: Vector3, col: Color, opts := {}) -> Dictionary:
	var dl := float(opts.get("delay", 0.0))
	if dl > 0.0:
		if _queue.size() < 4:
			_queue.append({"t": dl, "at": at, "col": col, "fire": bool(opts.get("fire", false))})
		return {}
	var slot := _free_slot()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var dist := maxf(Vector2(at.x - cp.x, at.z - cp.z).length(), 25.0)
	var real := dist < REAL_D
	var top := Vector3(at.x, at.y + (rng.randf_range(190.0, 260.0) if real else rng.randf_range(420.0, 650.0)), at.z)
	var mi: MeshInstance3D = slot.mi
	_bolt_mesh(cp, at, top, dist, real, slot.mesh)
	mi.mesh = slot.mesh
	mi.global_transform = Transform3D(Basis.IDENTITY, cp)
	var mat: ShaderMaterial = slot.mat
	mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	mat.set_shader_parameter("sky", 0.0 if real else 1.0)
	mat.set_shader_parameter("head", -1.0)
	slot.t = 0.0
	slot.gain = clampf(260.0 / dist, 0.3, 1.25)
	slot.dist = dist
	slot.at = at
	slot.real = real
	slot.col = col
	slot.snd = dist / SOUND_MS / maxf(float(director.get("speed")), 1.0)
	slot.near = dist < 650.0
	slot.kind = 1 if bool(opts.get("fire", false)) else 0
	mi.visible = true
	strikes += 1
	if _debug:
		print("WXBOLT strike at %s dist %.0f real %s gain %.2f" % [at, dist, real, float(slot.gain)])
	var high := WxState.strike_risk > 0.0 and at.y > cp.y + 3.0
	last = {"at": at, "dist": dist, "delay": float(slot.snd), "near": slot.near, "high": high}
	if weather != null:
		weather.note_strike(last)
	# the foot of the bolt scorches the ground (near ones; far ones are too far to see their mark), and may light the grass
	if dist < 700.0:
		_scorch_at(at, 7.0 if bool(opts.get("fire", false)) else 4.5, bool(opts.get("fire", false)))
		ground_impact(at, 3.0 if bool(opts.get("fire", false)) else 2.0, "lightning")
	if real and dist < 240.0:
		# a near strike throws up sparks and earth where it lands
		Vfx.burst(at + Vector3(0, 0.4, 0), Color(1.6, 1.7, 2.4), BOMB)
	if bool(opts.get("seek", false)):
		var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
		if player != null and Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < 3.0:
			var v: Variant = player.get("vitals")
			if v != null:
				v.take_wound(32.0, at + Vector3(0, 6, 0))
	if bool(opts.get("fire", false)) and rng.randf() < 0.65 and dist < 700.0:
		fires.append({"pos": at, "t": 0.0, "life": rng.randf_range(22.0, 34.0), "key": "fire%d" % (strikes % 5), "light": {}})
		if fires.size() > 4:
			WxState.set_local(String(fires[0].key), {})
			fires.remove_at(0)
	return last


func _free_slot() -> Dictionary:
	var best: Dictionary = _slots[0]
	for s in _slots:
		if float(s.t) < 0.0:
			return s
		if float(s.t) > float(best.t):
			best = s
	return best


## A ground strike, announced: the Weather's `impact` signal, and the surface cover's static entry when it is in the build.
func ground_impact(pos: Vector3, radius: float, kind: String) -> void:
	if weather != null and weather.has_signal("impact"):
		weather.emit_signal("impact", pos, radius, kind)
	if ResourceLoader.exists(COVER_SIM):
		var cs: Variant = load(COVER_SIM)
		if cs != null and (cs as Script).has_method("impact"):
			cs.impact(pos, radius, kind)


# --- the flash and the light --------------------------------------------------------------------------------------

## The flicker: on, off, a return stroke, a dying glow.
static func pattern(t: float) -> float:
	if t < 0.06:
		return 1.0
	if t < 0.12:
		return 0.12
	if t < 0.2:
		return 0.85
	if t < 0.9:
		return 0.85 * exp(-(t - 0.2) * 5.0)
	return 0.0


## Sheet lightning: a few flickers inside the cloud over half a second.
static func sheet_pattern(t: float, ln: float) -> float:
	if t < 0.0 or t > ln:
		return 0.0
	var x := t / ln
	return clampf(sin(x * PI) * (0.55 + 0.45 * sin(t * 47.0) * sin(t * 23.0 + 1.0)), 0.0, 1.0)


func _sheets(dt: float, cp: Vector3, fwd: Vector3) -> void:
	if _roll_t >= 0.0:
		_roll_t -= dt
		if _roll_t < 0.0:
			var p := _snd[_snd_i]
			_snd_i = (_snd_i + 1) % _snd.size()
			p.stream = LifeSynth.stream("thunder")
			p.pitch_scale = rng.randf_range(0.72, 0.9)
			p.volume_db = rng.randf_range(-17.0, -13.0)
			p.global_position = cp + _roll_dir * 25.0
			p.play()
	var i := _queue.size() - 1
	while i >= 0:
		var q := _queue[i]
		q.t = float(q.t) - dt
		if float(q.t) <= 0.0:
			_queue.remove_at(i)
			strike(q.at, q.col, {"fire": q.fire})
		i -= 1
	var env := 0.0
	for e: Dictionary in director.bolt_events():
		env = maxf(env, float(e.env) * maxf(float(e.s), 0.35))
	if float(_sheet.t) >= 0.0:
		_sheet.t = float(_sheet.t) + dt
		if float(_sheet.t) > float(_sheet.len):
			_sheet.t = -1.0
	if env < 0.2:
		return
	_sheet_t -= dt
	if _sheet_t > 0.0 or float(_sheet.t) >= 0.0:
		return
	_sheet_t = rng.randf_range(1.2, 5.5) / env
	var a := atan2(fwd.z, fwd.x) + (rng.randf_range(-1.0, 1.0) if rng.randf() < 0.7 else rng.randf() * TAU)
	var el := rng.randf_range(0.18, 0.7)
	_sheet = {"t": 0.0, "gain": rng.randf_range(0.12, 0.38) * env * Access.flash(), "dir": Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)), "len": rng.randf_range(0.35, 0.9)}
	# a far roll some seconds later
	if _roll_t < 0.0:
		_roll_t = rng.randf_range(2.5, 7.0)
		_roll_dir = _sheet.dir


func _animate(dt: float, cp: Vector3) -> void:
	var flash := 0.0
	var near_i := -1
	var near_f := 0.0
	var side := Vector3.ZERO
	var side_f := 0.0
	var fcol := Color(0.8, 0.86, 1.0)
	var fdir := WxState.flash_dir
	var acc := Access.flash()
	for i in _slots.size():
		var s := _slots[i]
		var mi: MeshInstance3D = s.mi
		if float(s.t) < 0.0:
			continue
		s.t = float(s.t) + dt
		var f := pattern(float(s.t)) * float(s.gain) * acc
		(s.mat as ShaderMaterial).set_shader_parameter("flash", f if float(s.t) < 0.5 else 0.0)
		if not bool(s.real):
			mi.global_position = cp                  # the sky rides with the camera: the bolt keeps its direction
		if float(s.snd) >= 0.0:
			s.snd = float(s.snd) - dt
			if float(s.snd) < 0.0:
				_thunder(s)
		if float(s.t) > 1.0:
			s.t = -1.0
			mi.visible = false
			continue
		flash = maxf(flash, f)
		if f > side_f:
			side_f = f
			side = (s.at as Vector3)
			var c: Color = s.get("col", fcol)
			fcol = Color(0.55, 0.62, 0.8).lerp(Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)), 0.5) + Color(0.3, 0.3, 0.3)
			fdir = ((s.at as Vector3) + Vector3(0, 140.0, 0) - cp).normalized()
		if float(s.dist) < 230.0 and f > near_f:
			near_f = f
			near_i = i
	# sheet lightning inside the clouds
	var sf := sheet_pattern(float(_sheet.t), float(_sheet.len)) * float(_sheet.gain)
	if sf > flash:
		fdir = _sheet.dir
		fcol = Color(0.72, 0.78, 1.0)
	flash = maxf(flash, sf)
	# a meteor's impact
	if float(_flash_imp.t) >= 0.0:
		_flash_imp.t = float(_flash_imp.t) + dt
		var fi := pattern(float(_flash_imp.t) * 0.7) * float(_flash_imp.gain) * acc
		if fi > flash:
			fdir = ((_flash_imp.at as Vector3) + Vector3(0, 20.0, 0) - cp).normalized()
			fcol = Color(1.0, 0.82, 0.6)
			side = _flash_imp.at
			side_f = maxf(side_f, fi)
		flash = maxf(flash, fi)
		if float(_flash_imp.t) > 1.3:
			_flash_imp.t = -1.0
	# a meteor's head passing over: a moving light
	for m in _met:
		if float(m.t) >= 0.0 and bool(m.land):
			var hf := 0.12 * clampf(200.0 / maxf(float(m.dist), 1.0), 0.3, 1.0) * acc
			if hf > flash:
				var hp := (m.a as Vector3).lerp(m.b, clampf(float(m.t) / float(m.dur), 0.0, 1.0))
				fdir = (hp - cp).normalized()
				fcol = Color(1.0, 0.85, 0.65)
				side = hp
				side_f = maxf(side_f, hf)
			flash = maxf(flash, hf)
	WxState.flash = minf(flash, 1.0)
	WxState.flash_dir = fdir
	WxState.flash_col = fcol
	for l in _lights:
		l.light_energy = 0.0
		l.visible = false
	var own := not WxState.lit_by_director
	if own and near_i >= 0 and not _lights.is_empty():
		var l := _lights[0]
		l.global_position = (_slots[near_i].at as Vector3) + Vector3(0, 9.0, 0)
		l.light_energy = 22.0 * near_f
		l.light_color = Color(0.72, 0.8, 1.0)
		l.visible = true
	if own and side_f > 0.02:
		var toward := cp - side
		var to := toward.normalized() if toward.length() > 0.5 else Vector3.FORWARD
		to.y = minf(to.y, -0.35)
		_key.visible = true
		_key.light_energy = 2.2 * side_f
		_key.light_color = fcol
		_key.global_basis = Basis.looking_at(to.normalized(), Vector3.UP if absf(to.normalized().y) < 0.95 else Vector3.RIGHT)
		_key.global_position = cp
	else:
		_key.light_energy = 0.0
		_key.visible = false


func _thunder(s: Dictionary) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var at: Vector3 = s.at
	var dir := at - cp
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	var p := _snd[_snd_i]
	_snd_i = (_snd_i + 1) % _snd.size()
	var dist := float(s.dist)
	p.global_position = cp + dir * 25.0 + Vector3(0, 6, 0)
	if bool(s.near):
		p.stream = ScapeSynth.stream("crack")
		p.pitch_scale = rng.randf_range(0.92, 1.05)
		p.volume_db = lerpf(0.0, -7.0, clampf((dist - 180.0) / 470.0, 0.0, 1.0))
	else:
		p.stream = LifeSynth.stream("thunder")
		p.pitch_scale = rng.randf_range(0.8, 1.02) * lerpf(1.0, 0.85, clampf((dist - 650.0) / 800.0, 0.0, 1.0))
		p.volume_db = lerpf(-7.0, -13.0, clampf((dist - 650.0) / 800.0, 0.0, 1.0))
	p.play()
	if weather != null:
		weather.thundered.emit(at)


# --- scorch and fire -----------------------------------------------------------------------------------------------

func _scorch_at(pos: Vector3, size: float, fire: bool) -> void:
	var s := _scorch[_scorch_i]
	_scorch_i = (_scorch_i + 1) % SCORCHES
	s.t = 0.0
	s.life = 70.0 if fire else 45.0
	s.fire = fire
	s.pos = pos
	var mi: MeshInstance3D = s.mi
	mi.global_position = pos + Vector3(0, 0.07, 0)
	mi.scale = Vector3(size, 1.0, size)
	mi.visible = true


func _scorches(dt: float) -> void:
	for s in _scorch:
		if float(s.t) < 0.0:
			continue
		s.t = float(s.t) + dt
		var life: float = s.life
		var k := float(s.t) / life
		var m: StandardMaterial3D = s.mat
		if k >= 1.0:
			s.t = -1.0
			(s.mi as MeshInstance3D).visible = false
			continue
		var hot := exp(-float(s.t) * 0.35) if bool(s.fire) else exp(-float(s.t) * 0.9)
		# a dark char ring that fades slowly, an ember glow that cools fast (a fire's lasts as the fire does)
		var char_a := (1.0 - smoothstep(0.55, 1.0, k)) * 0.55
		m.albedo_color = Color(0.03 + 0.97 * hot * 0.9, 0.02 + 0.45 * hot * 0.7, 0.02 + 0.05 * hot, char_a + hot * 0.3)


func _fire_step(dt: float) -> void:
	_fire_t -= dt
	if _fire_t > 0.0:
		return
	_fire_t = TickPhase.next(_fire_t, 0.45)
	var i := fires.size() - 1
	while i >= 0:
		var f := fires[i]
		f.t = float(f.t) + 0.45
		var fade := 1.0 - smoothstep(float(f.life) * 0.7, float(f.life), float(f.t))
		if float(f.t) >= float(f.life):
			WxState.set_local(String(f.get("key", "")), {})
			fires.remove_at(i)
		elif rng.randf() < fade:
			var p: Vector3 = f.pos
			NightFx.burst(p + Vector3(rng.randf_range(-1.8, 1.8), 0.2, rng.randf_range(-1.8, 1.8)), Color(1.9, 0.75, 0.2), "kindle", Vector3.UP, 0.6)
			if f.has("light"):
				var fl: Dictionary = f.light
				fl.pos = p + Vector3(0, 1.0, 0)
				fl.color = Color(1.0, 0.55, 0.22)
				fl.energy = 2.2 * fade
				fl.range = 10.0
				WxState.set_local(String(f.key), fl)
		i -= 1


# --- starfall: streaks and meteors ---------------------------------------------------------------------------------------

## Streaks across the sky: a burning head that runs along its path with a tail behind it, then burns out (sky layer).
func _streaks(dt: float, cp: Vector3, fwd: Vector3) -> void:
	var w := WxState.get_w("starfall")
	if w < 0.05:
		return
	_streak_t -= dt
	if _streak_t > 0.0:
		return
	_streak_t = 60.0 / (float(Kinds.f("starfall", "streaks", 30.0)) * w) * rng.randf_range(0.4, 1.6)
	var m := _free_meteor()
	if m.is_empty():
		return
	var az := atan2(fwd.z, fwd.x) + (rng.randf_range(-1.0, 1.0) if rng.randf() < 0.7 else rng.randf() * TAU)
	var el := rng.randf_range(0.3, 1.1)
	var d := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
	var tangent := d.cross(Vector3.UP).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
	var a := d * SKY_R
	var b := a + (tangent * rng.randf_range(10.0, 30.0) + Vector3(0, -rng.randf_range(5.0, 16.0), 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector3Array()
	for i in 13:
		pts.append(a.lerp(b, float(i) / 12.0))
	_ribbon(st, Vector3.ZERO, pts, 1.0, rng.randf_range(0.35, 0.7), 1.0, 0.1)
	var mi: MeshInstance3D = m.mi
	(m.mesh as ArrayMesh).clear_surfaces()
	st.commit(m.mesh)
	mi.mesh = m.mesh
	mi.global_transform = Transform3D(Basis.IDENTITY, cp)
	var mat: ShaderMaterial = m.mat
	mat.set_shader_parameter("tint", Vector3(0.75, 0.88, 1.6))
	mat.set_shader_parameter("sky", 1.0)
	mat.set_shader_parameter("tail", rng.randf_range(0.25, 0.45))
	m.t = 0.0
	m.on = true
	m.dur = rng.randf_range(0.6, 1.4)
	m.land = false
	m.dist = 99999.0
	mi.visible = true


func _free_meteor() -> Dictionary:
	for m in _met:
		if not bool(m.get("on", false)):
			return m
	return {}


## Now and then a meteor comes DOWN in view (starfall): mostly 120-330 m off, sometimes close (then telegraphed).
func _falls(cp: Vector3, fwd: Vector3) -> void:
	var m := _free_meteor()
	if m.is_empty():
		return
	var fa := atan2(fwd.z, fwd.x) + rng.randf_range(-0.6, 0.6)
	var near := rng.randf() < 0.12
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
	var dist := rng.randf_range(35.0, 70.0) if near else rng.randf_range(120.0, 320.0)
	var at := cp + Vector3(cos(fa), 0.0, sin(fa)) * dist
	if near and player != null:
		var pp := player.global_position
		var a2 := rng.randf() * TAU
		at = pp + Vector3(cos(a2), 0.0, sin(a2)) * rng.randf_range(6.0, 22.0)
	var ob := RealmLayout.OUTER.grow(-10.0)
	at.x = clampf(at.x, ob.position.x, ob.end.x)
	at.z = clampf(at.z, ob.position.y, ob.end.y)
	at.y = RL.height_at(at.x, at.z)
	fall_meteor(at, near)


## A meteor coming down on `at` (world, on the ground). `warn`: a fair warning at the spot first (close to the wanderer).
func fall_meteor(at: Vector3, warn := false, dur := -1.0) -> void:
	var m := _free_meteor()
	if m.is_empty():
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var dist := maxf(Vector2(at.x - cp.x, at.z - cp.z).length(), 10.0)
	# it comes in steep across the view from high up, from the side away from the camera
	var side := Vector3(-(at.z - cp.z), 0.0, at.x - cp.x).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
	var away := Vector3(at.x - cp.x, 0.0, at.z - cp.z).normalized()
	var a := at + side * rng.randf_range(80.0, 130.0) + away * rng.randf_range(10.0, 50.0) + Vector3(0, rng.randf_range(150.0, 200.0), 0)
	var pts := PackedVector3Array()
	for i in 25:
		var t := float(i) / 24.0
		pts.append(a.lerp(at, t) + Vector3(0, sin(t * PI) * 8.0, 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(st, cp, pts, 1.0, clampf(dist * 0.012, 1.0, 4.0), 1.0, 0.0)
	var mi: MeshInstance3D = m.mi
	(m.mesh as ArrayMesh).clear_surfaces()
	st.commit(m.mesh)
	mi.mesh = m.mesh
	mi.global_transform = Transform3D(Basis.IDENTITY, cp)
	var mat: ShaderMaterial = m.mat
	mat.set_shader_parameter("tint", Vector3(1.6, 0.75, 0.3))
	mat.set_shader_parameter("sky", 0.0)
	mat.set_shader_parameter("tail", 0.35)
	m.a = a
	m.b = at
	m.at = at
	m.land = true
	m.near = warn
	m.dist = dist
	m.warned = false
	m.dur = dur if dur > 0.0 else rng.randf_range(1.6, 2.4)
	m.t = -2.6 if warn else 0.0                  # a warned fall waits at the spot first
	m.on = true
	if warn:
		NightFx.burst(at + Vector3(0, 0.3, 0), Color(2.4, 1.1, 0.4), "arena_mark", Vector3.UP)
		WxState.set_local("warn", {"pos": at + Vector3(0, 1.0, 0), "color": Color(1.0, 0.55, 0.25), "energy": 1.5, "range": 9.0})
	mi.visible = not warn
	meteors += 1


func _meteors_step(dt: float, cp: Vector3) -> void:
	var w := WxState.get_w("starfall")
	if w > 0.3:
		_fall_t -= dt
		if _fall_t <= 0.0:
			_fall_t = rng.randf_range(10.0, 24.0) / w
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			if cam != null:
				_falls(cp, -cam.global_basis.z)
	var acc := Access.flash()
	for m in _met:
		var mi: MeshInstance3D = m.mi
		if not bool(m.get("on", false)):
			continue
		var t0 := float(m.t)
		m.t = t0 + dt
		var t := float(m.t)
		if bool(m.land) and bool(m.near) and t < 0.0:
			# the warning: a rising glow at the spot
			_warn_l.pos = (m.at as Vector3) + Vector3(0, 1.0, 0)
			_warn_l.color = Color(1.0, 0.55, 0.25)
			_warn_l.energy = 1.5 + (2.6 + t) * 2.0
			_warn_l.range = 9.0
			WxState.set_local("warn", _warn_l)
			if t > -1.0 and not bool(m.warned):
				m.warned = true
				NightFx.burst((m.at as Vector3) + Vector3(0, 1.0, 0), Color(2.4, 1.2, 0.5), "kindle", Vector3.UP)
			continue
		if t >= 0.0 and t0 < 0.0:
			mi.visible = true
			WxState.set_local("warn", {})
		var dur := float(m.dur)
		var head := clampf(t / dur, 0.0, 1.0)
		if not bool(m.land):
			mi.global_position = cp                  # a streak in the sky layer rides with the camera
		var mat: ShaderMaterial = m.mat
		mat.set_shader_parameter("head", head + (0.0 if bool(m.land) else t / dur * 0.25))
		var burn := 1.0 if bool(m.land) else (1.0 - smoothstep(0.75, 1.15, t / dur))
		mat.set_shader_parameter("flash", burn * acc * (1.6 if bool(m.land) else 1.0))
		if bool(m.land):
			var hp := (m.a as Vector3).lerp(m.b, head)
			var ml: Dictionary = m.light
			ml.pos = hp
			ml.color = Color(1.0, 0.78, 0.5)
			ml.energy = 7.0
			ml.range = 70.0
			WxState.set_local("meteor", ml)
			if t >= dur:
				_land(m, cp)
				m.t = -1.0
				m.on = false
				mi.visible = false
				WxState.set_local("meteor", {})
		elif t > dur * 1.3:
			m.t = -1.0
			m.on = false
			mi.visible = false


## The strike of a meteor: flash, fireball, shockwave, debris and burning fragments, a smoke column, a stone left glowing; the boom and the
## jolt come by distance.
func _land(m: Dictionary, cp: Vector3) -> void:
	var at: Vector3 = m.at
	landed_ms = Time.get_ticks_msec()
	var dist := maxf(at.distance_to(cp), 5.0)
	var big := clampf(220.0 / dist, 0.35, 1.0)
	_flash_imp = {"t": 0.0, "gain": clampf(260.0 / dist, 0.45, 1.0), "at": at}
	var k := 1.0 if dist < 90.0 else (1.8 if dist < 200.0 else 2.6)          # far impacts drawn bigger, so they read (three sizes, all warmed)
	Vfx.burst(at + Vector3(0, 1.2, 0), COL_CORE, _sized(CORE, k))          # the fireball's white-hot heart
	Vfx.burst(at + Vector3(0, 0.6, 0), COL_FIRE, _sized(FIREBALL, k))
	Vfx.burst(at + Vector3(0, 0.5, 0), COL_FRAG, _sized(FRAGMENTS, k))
	Vfx.burst(at + Vector3(0, 0.4, 0), COL_DEBRIS, _sized(DEBRIS, k))
	Vfx.burst(at + Vector3(0, 1.0, 0), COL_SMOKE, _sized(SMOKE, k))
	Vfx.ring(at + Vector3(0, 0.4, 0), 14.0 * k, Color(1.8, 1.0, 0.5), 0.7, 0.9 * k, Vector3.UP, 1.4)
	_scorch_at(at, 7.0, true)
	_stones.append({"at": at + Vector3(0, 0.6, 0), "t": 0.0, "life": 75.0, "key": "stone%d" % (meteors % 3), "light": {}})
	if _stones.size() > 3:
		WxState.set_local(String(_stones[0].key), {})
		_stones.remove_at(0)
	ground_impact(at, 6.0, "meteor")
	_booms.append({"t": dist / SOUND_MS, "at": at, "dist": dist, "big": big})
	if bool(m.near):
		var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
		if player != null and player.global_position.distance_to(at) < 4.5:
			var v: Variant = player.get("vitals")
			if v != null:
				v.take_wound(30.0, at + Vector3(0, 4, 0))
	if weather != null:
		weather.note_strike({"at": at, "dist": dist, "delay": dist / SOUND_MS, "near": dist < 650.0})


## The burst's options at size k (three sizes, built once and kept: the same dictionaries every impact).
func _sized(o: Dictionary, k: float) -> Dictionary:
	if k == 1.0:
		return o
	var key := "%s:%s:%s" % [o.count, o.size, k]
	if _sizes.has(key):
		return _sizes[key]
	var d := o.duplicate()
	d.size = float(o.size) * k
	d.speed = (o.speed as Vector2) * sqrt(k)
	_sizes[key] = d
	return d


func _booms_step(dt: float, cp: Vector3) -> void:
	var i := _booms.size() - 1
	while i >= 0:
		var b := _booms[i]
		b.t = float(b.t) - dt
		if float(b.t) <= 0.0:
			var at: Vector3 = b.at
			var dist := float(b.dist)
			var p := _snd[_snd_i]
			_snd_i = (_snd_i + 1) % _snd.size()
			var dir := at - cp
			dir.y = 0.0
			p.global_position = cp + (dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD) * 25.0
			p.stream = ScapeSynth.stream("crack")
			p.pitch_scale = rng.randf_range(0.5, 0.62)
			p.volume_db = lerpf(2.0, -9.0, clampf((dist - 40.0) / 300.0, 0.0, 1.0))
			p.play()
			var player := get_tree().get_first_node_in_group(Groups.PLAYER) if is_inside_tree() else null
			if player != null:
				var cc: Variant = player.get("camera_ctl")
				if cc != null:
					cc.kick_dir(clampf(70.0 / dist, 0.08, 1.0), (cp - at).normalized())
			if weather != null:
				weather.thundered.emit(at)
			_booms.remove_at(i)
		i -= 1


## The stones a meteor leaves: glowing in the crater, cooling over a minute (a local light, through the lighting's budget).
func _stones_step(dt: float) -> void:
	var i := _stones.size() - 1
	while i >= 0:
		var s := _stones[i]
		s.t = float(s.t) + dt
		var k := float(s.t) / float(s.life)
		if k >= 1.0:
			WxState.set_local(String(s.key), {})
			_stones.remove_at(i)
		else:
			var heat := exp(-k * 3.0)
			var sl: Dictionary = s.light
			sl.pos = s.at
			sl.color = Color(1.0, 0.45 + 0.2 * heat, 0.18)
			sl.energy = 3.5 * heat
			sl.range = 6.0 + 6.0 * heat
			WxState.set_local(String(s.key), sl)
		i -= 1


## The ember hail's bigger embers striking near: a burst of fire and sparks where they land, a small burn.
func _bombs(dt: float, cp: Vector3, fwd: Vector3) -> void:
	var w := WxState.get_w("ember_hail")
	if w < 0.3:
		return
	_bomb_t -= dt
	if _bomb_t > 0.0:
		return
	_bomb_t = rng.randf_range(1.5, 4.0) / w
	var a := atan2(fwd.z, fwd.x) + rng.randf_range(-0.8, 0.8)
	var r := rng.randf_range(10.0, 55.0)
	var at := cp + Vector3(cos(a), 0.0, sin(a)) * r
	at.y = RL.height_at(at.x, at.z)
	Vfx.burst(at + Vector3(0, 0.3, 0), COL_FRAG, BOMB)
	Vfx.light(at + Vector3(0, 0.8, 0), Color(1.0, 0.5, 0.2), 3.0, 8.0, 0.5)
	ground_impact(at, 1.0, "ember")


# --- struck trees ------------------------------------------------------------------------------------------------------

## The lookup grid over RealmFlora.trees, built a slice per frame (1500 trees) once the Realm's flora exists: no hitch.
func _trees_index() -> void:
	var tr: Array = Flora.trees
	if _tree_i >= tr.size():
		return
	var end := mini(_tree_i + 1500, tr.size())
	for i in range(_tree_i, end):
		var b: Vector3 = (tr[i] as Array)[0]
		var c := Vector2i(floori(b.x / TREE_CELL), floori(b.z / TREE_CELL))
		var arr: PackedInt32Array = _tree_grid.get(c, PackedInt32Array())
		arr.append(i)
		_tree_grid[c] = arr
	_tree_i = end


## The tallest tree within r of p (an index into RealmFlora.trees), -1 when none.
func tree_near(p: Vector2, r: float) -> int:
	var best := -1
	var best_h := 0.0
	var c0 := Vector2i(floori((p.x - r) / TREE_CELL), floori((p.y - r) / TREE_CELL))
	var c1 := Vector2i(floori((p.x + r) / TREE_CELL), floori((p.y + r) / TREE_CELL))
	var tr: Array = Flora.trees
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var arr: Variant = _tree_grid.get(Vector2i(cx, cz))
			if arr == null:
				continue
			for i: int in arr:
				if i >= tr.size():
					continue
				var t: Array = tr[i]
				var b: Vector3 = t[0]
				if Vector2(b.x, b.z).distance_to(p) < r and float(t[3]) > best_h:
					best_h = float(t[3])
					best = i
	return best


## Lightning finds tree `i` (RealmFlora.trees): the bolt to its crown, the trunk split with a burst of splinters and sparks, then it
## burns: flames licking up the crown, a smoke column leaning on the wind, a fire's light (a local light) for most of a minute.
func strike_tree(i: int, col: Color) -> void:
	var t: Array = Flora.trees[i]
	var base: Vector3 = t[0]
	var h := float(t[3])
	var top := base + Vector3(0, h * 0.92, 0)
	strike(top, col, {"fire": true})
	Vfx.burst(base + Vector3(0, h * 0.55, 0), Color(2.2, 1.4, 0.6), FRAGMENTS)
	Vfx.burst(base + Vector3(0, h * 0.45, 0), Color(0.2, 0.15, 0.1, 1.0), DEBRIS)
	if _burning.size() >= BURNING:
		WxState.set_local(String(_burning[0].key), {})
		_burning.remove_at(0)
	_burning.append({"top": top, "base": base, "h": h, "t": 0.0, "life": rng.randf_range(40.0, 60.0), "tick": 0.0, "smoke": 0.0, "key": "tree%d" % (strikes % 4), "light": {}})


func _burn_step(dt: float) -> void:
	var i := _burning.size() - 1
	while i >= 0:
		var b := _burning[i]
		b.t = float(b.t) + dt
		var life := float(b.life)
		if float(b.t) >= life:
			WxState.set_local(String(b.key), {})
			_burning.remove_at(i)
			i -= 1
			continue
		var k := smoothstep(0.0, 3.0, float(b.t)) * (1.0 - smoothstep(life * 0.7, life, float(b.t)))
		var h := float(b.h)
		var base: Vector3 = b.base
		b.tick = float(b.tick) - dt
		if float(b.tick) <= 0.0:
			b.tick = 0.22
			var y := h * rng.randf_range(0.45, 0.95)
			var r := h * 0.12
			NightFx.burst(base + Vector3(rng.randf_range(-r, r), y, rng.randf_range(-r, r)), Color(2.2, 0.85, 0.25), "kindle", Vector3.UP, clampf(k, 0.2, 1.0))
		b.smoke = float(b.smoke) - dt
		if float(b.smoke) <= 0.0:
			b.smoke = 1.4
			Vfx.burst(base + Vector3(0, h, 0), COL_SMOKE, SMOKE)
		var bl: Dictionary = b.light
		bl.pos = base + Vector3(0, h * 0.7, 0)
		bl.color = Color(1.0, 0.5, 0.18)
		bl.energy = 4.0 * k * (0.8 + 0.2 * sin(float(b.t) * 13.0))
		bl.range = 14.0 + h * 0.6
		WxState.set_local(String(b.key), bl)
		i -= 1


# --- the bolt's mesh ------------------------------------------------------------------------------------------------

## Builds the bolt INTO `into` (the slot's own mesh, its surfaces replaced: no new mesh per strike).
func _bolt_mesh(cp: Vector3, ground: Vector3, top: Vector3, dist: float, real: bool, into: ArrayMesh) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = rng.randi()
	var k := 1.0 if real else SKY_R / dist
	var wd := clampf(dist * 0.011, 1.2, 13.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := _path(r, top, ground, 30, 0.085)
	_ribbon(st, cp, main, k, wd, 1.0, 0.0)
	var nb := r.randi_range(3, 5)
	for b in nb:
		var i := r.randi_range(5, main.size() - 9)
		var from: Vector3 = main[i]
		var side := Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized()
		var ln := (top.y - ground.y) * r.randf_range(0.15, 0.38)
		var to := from + side * ln * 0.8 + Vector3(0, -ln, 0)
		var bp := _path(r, from, to, 12, 0.12)
		_ribbon(st, cp, bp, k, wd * 0.55, 0.6, 0.5)
		# twigs off the branch
		for t in r.randi_range(1, 2):
			var j := r.randi_range(3, bp.size() - 4)
			var f2: Vector3 = bp[j]
			var to2 := f2 + Vector3(r.randf_range(-1, 1), -r.randf_range(0.4, 1.0), r.randf_range(-1, 1)).normalized() * ln * 0.3
			_ribbon(st, cp, _path(r, f2, to2, 6, 0.15), k, wd * 0.3, 0.4, 1.0)
	into.clear_surfaces()
	st.commit(into)


func _path(r: RandomNumberGenerator, a: Vector3, b: Vector3, n: int, jag: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ln := a.distance_to(b)
	var o := Vector3.ZERO
	for i in n + 1:
		var t := float(i) / float(n)
		if i > 0 and i < n:
			o += Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 0.3), r.randf_range(-1, 1)) * ln * jag / sqrt(float(n))
			o *= 0.85
		out.append(a.lerp(b, t) + (o if i < n else Vector3.ZERO))
	return out


## Camera-facing ribbon through world points, relative to cp and scaled about it by k. COLOR: r = depth (0 main .. 1 twig), a = strength.
func _ribbon(st: SurfaceTool, cp: Vector3, pts: PackedVector3Array, k: float, width: float, strength: float, depth: float) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var along := (b - a).normalized()
		var view := ((a + b) * 0.5 - cp).normalized()
		var side := along.cross(view).normalized() * width * 0.5
		var va := [(a - side - cp) * k, (a + side - cp) * k, (b + side - cp) * k, (b - side - cp) * k]
		var ty := float(i) / float(pts.size() - 1)
		var ty2 := float(i + 1) / float(pts.size() - 1)
		var uvs := [Vector2(0, ty), Vector2(1, ty), Vector2(1, ty2), Vector2(0, ty2)]
		var col := Color(depth, 0.0, 0.0, strength)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(uvs[idx])
			st.add_vertex(va[idx])


## A scorch: a dark ring with a soft heart (one 64 px texture shared by every mark).
static func _ring_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var core := clampf(1.0 - r, 0.0, 1.0)
			var ring := exp(-pow((r - 0.62) * 5.0, 2.0))
			var a := clampf(core * 0.6 + ring * 0.6, 0.0, 1.0) * smoothstep(1.0, 0.82, r)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# --- the loading cover ---------------------------------------------------------------------------------------------

## Show a bolt (world and sky), a meteor trail, a scorch and the flash light at `at`, and fire every impact burst once (each size), so
## their shaders, pipelines and pooled emitters exist before play; warm(false) hides them.
func warm(on: bool, at := Vector3.ZERO) -> void:
	_warming = on
	var s: Dictionary = _slots[0]
	var mi: MeshInstance3D = s.mi
	if on:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ribbon(st, at - Vector3(0, 0, 10), PackedVector3Array([at + Vector3(0, 2, 0), at]), 1.0, 0.2, 1.0, 0.0)
		var mesh := st.commit()
		mi.mesh = mesh
		mi.global_transform = Transform3D(Basis.IDENTITY, at - Vector3(0, 0, 10))
		(s.mat as ShaderMaterial).set_shader_parameter("flash", 0.01)
		(s.mat as ShaderMaterial).set_shader_parameter("sky", 0.0)
		mi.visible = true
		var s1: Dictionary = _slots[1]
		(s1.mi as MeshInstance3D).mesh = mesh
		(s1.mi as MeshInstance3D).global_transform = Transform3D(Basis.IDENTITY, at - Vector3(0, 0, 10))
		(s1.mat as ShaderMaterial).set_shader_parameter("flash", 0.01)
		(s1.mat as ShaderMaterial).set_shader_parameter("sky", 1.0)
		(s1.mi as MeshInstance3D).visible = true
		var m0: Dictionary = _met[0]
		(m0.mi as MeshInstance3D).mesh = mesh
		(m0.mi as MeshInstance3D).global_transform = Transform3D(Basis.IDENTITY, at - Vector3(0, 0, 10))
		(m0.mat as ShaderMaterial).set_shader_parameter("head", 0.5)
		(m0.mat as ShaderMaterial).set_shader_parameter("flash", 0.01)
		(m0.mi as MeshInstance3D).visible = true
		var sc: Dictionary = _scorch[0]
		(sc.mi as MeshInstance3D).global_position = at
		(sc.mi as MeshInstance3D).visible = true
		(sc.mat as StandardMaterial3D).albedo_color = Color(0, 0, 0, 0.01)
		_key.visible = true
		_key.light_energy = 0.001
		_key.global_position = at
		if not _lights.is_empty():
			_lights[0].visible = true
			_lights[0].light_energy = 0.001
			_lights[0].global_position = at
		var deep := at - Vector3(0, 200, 0)              # out of sight under the warm-up camera
		for k: float in [1.0, 1.8, 2.6]:
			Vfx.burst(deep, COL_CORE, _sized(CORE, k))
			Vfx.burst(deep, COL_FIRE, _sized(FIREBALL, k))
			Vfx.burst(deep, COL_FRAG, _sized(FRAGMENTS, k))
			Vfx.burst(deep, COL_DEBRIS, _sized(DEBRIS, k))
			Vfx.burst(deep, COL_SMOKE, _sized(SMOKE, k))
		Vfx.burst(deep, COL_FRAG, BOMB)
		Vfx.burst(deep, Color(1.6, 1.7, 2.4), BOMB)
		Vfx.ring(deep, 14.0, Color(1.8, 1.0, 0.5), 0.2, 0.9, Vector3.UP, 1.4)
		NightFx.burst(deep, Color(2.4, 1.1, 0.4), "arena_mark", Vector3.UP)
		NightFx.burst(deep, Color(2.4, 1.2, 0.5), "kindle", Vector3.UP)
		NightFx.burst(deep, Color(2.2, 0.85, 0.25), "kindle", Vector3.UP)
		NightFx.burst(deep, Color(1.9, 0.75, 0.2), "kindle", Vector3.UP, 0.6)
		Vfx.burst(deep, Color(2.2, 1.4, 0.6), FRAGMENTS)
		Vfx.burst(deep, Color(0.2, 0.15, 0.1, 1.0), DEBRIS)
		Vfx.light(deep, Color(1.0, 0.5, 0.2), 0.01, 8.0, 0.1)
	else:
		for sl in _slots:
			if float(sl.t) < 0.0:
				(sl.mi as MeshInstance3D).visible = false
		for m in _met:
			if float(m.t) < 0.0:
				(m.mi as MeshInstance3D).visible = false
			(m.mat as ShaderMaterial).set_shader_parameter("head", -1.0)
		(_scorch[0].mi as MeshInstance3D).visible = float(_scorch[0].t) >= 0.0
		_key.visible = false
		_key.light_energy = 0.0
		if not _lights.is_empty():
			_lights[0].visible = false
			_lights[0].light_energy = 0.0
