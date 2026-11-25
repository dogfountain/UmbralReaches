extends Node
## THE LIGHTNING SYSTEM (Luke, 24 Nov: "forked lightning bolts in the sky (a real branching mesh), the land lit for a frame with sharp shadows,
## thunder delayed by the bolt's distance, occasional strikes on high ground that scorch it"). ONE system for every weather that throws
## lightning (thunderstorm, hail, monsoon, tornado, void, eclipse, dry lightning) and the starfall's streaks:
##   BOLTS     a pool of three slots. A strike builds a branching ribbon mesh (a main stroke, three to five branches, each with its own twigs) in
##             the sky layer, drawn with weather_bolt.gdshader in the weather's colour (white-blue, violet, copper, dry gold). The flash flickers:
##             on, off, a return stroke, a dying glow, the strike's gain falling with its distance.
##   LIGHT     the land lit for the flash: a pooled omni at the foot of a near strike (two in the pool), and ONE directional "flash" light from the
##             strike's side (sharp shadows at High, none below), plus WxState.flash for the sky, the ambient and the old Reg.flash cards.
##   THUNDER   arrives after the flash by distance / 343 m/s (scaled by the director's time scale): a sharp crack near, a long roll far
##             (the existing synths), the Weather's `thundered` signal on arrival so the animals react as they always did.
##   STRIKES   a strike seeks HIGH ground: of five points near the storm's pick the highest wins; it scorches it (a dark ring that fades over a
##             minute, an ember rim) and, for dry lightning, starts a grass fire (embers, glow, a hazard the wanderer can see and avoid).
##             If the wanderer stands exposed on a rise in a storm, a strike may come for him: the air whines and sparks gather at the spot
##             1.4 s before it, and it hurts only if he is still within 3 m (step off the rise or under a roof: fair, readable).
##   STREAKS   the starfall: a falling star's ribbon across the sky, now and then a crater glowing where it landed.
## Cost: nothing when no storm is on; a strike builds one small mesh (about 600 vertices) and sets a light or two. All nodes are made once.

const WxState := preload("res://core/weather/wx_state.gd")
const CoverSim := preload("res://core/weather/cover_sim.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const BOLT_SH := preload("res://core/weather/weather_bolt.gdshader")
const RL := preload("res://core/world/realm/realm_land.gd")
const Access := preload("res://ui/access.gd")
const LifeSynth := preload("res://core/life/wildlife/life_synth.gd")
const ScapeSynth := preload("res://core/life/wildlife/scape_synth.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")

const SKY_R := 60.0
const SOUND_MS := 343.0
const SLOTS := 3
const SCORCHES := 6
const HIGH_LOOKS := 5

var weather: Variant                         ## the Weather node (core/life/wildlife/weather.gd)
var director: Variant                        ## the WeatherDirector
var tier := 1
var rng := RandomNumberGenerator.new()
var fires: Array[Dictionary] = []           ## live grass fires: {pos, t, life} (the play seat reads them)
var strikes := 0                            ## all strikes so far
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
var _fire_t := 0.0
var _tex: ImageTexture
var _warming := false


func setup(w: Variant, d: Variant, t: int, seed_v: int) -> void:
	name = "WeatherBolts"
	weather = w
	director = d
	tier = t
	rng.seed = seed_v + 99
	for i in SLOTS:
		var mat := ShaderMaterial.new()
		mat.shader = BOLT_SH
		var mi := MeshInstance3D.new()
		mi.name = "Bolt%d" % i
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		mi.visible = false
		add_child(mi)
		_slots.append({"mi": mi, "mat": mat, "t": -1.0, "gain": 1.0, "dist": 0.0, "at": Vector3.ZERO, "snd": -1.0, "near": false, "kind": 0})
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
	for i in 2:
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
	if director == null:
		return
	var dt := delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	_auto(dt, cp)
	_pending(dt)
	_streaks(dt, cp)
	_animate(dt, cp)
	_scorches(dt)
	_fire_step(dt)


# --- calling strikes ---------------------------------------------------------------------------------------------

func _auto(dt: float, cp: Vector3) -> void:
	_auto_t -= dt
	if _auto_t > 0.0:
		return
	_auto_t = 0.25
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
			var at := _pick(e, cp, bk)
			if at != Vector3.INF:
				strike(at, bk.get("col", Color(0.85, 0.9, 1.4)), {"fire": bool(bk.get("fire", false)), "delay": 0.0 if k == 0 else rng.randf_range(0.2, 0.7)})


## Where this storm's next strike lands: in its body, on the highest of five looks; near the wanderer when he is under it; and for the
## exposed wanderer on a rise, now and then at him (telegraphed).
func _pick(e: Dictionary, cp: Vector3, bk: Dictionary) -> Vector3:
	var c := Vector2(cp.x, cp.z)
	var r: float = e.r
	var body: Vector2 = e.c
	var base := c
	if r > 0.0:
		var under := c.distance_to(body) < r * 1.05
		if under and rng.randf() < 0.55:
			var a := rng.randf() * TAU
			base = c + Vector2(cos(a), sin(a)) * rng.randf_range(35.0, 190.0)       # a strike you can see land
		else:
			var a2 := rng.randf() * TAU
			base = body + Vector2(cos(a2), sin(a2)) * r * sqrt(rng.randf()) * 0.95
	else:
		var a3 := rng.randf() * TAU
		base = c + Vector2(cos(a3), sin(a3)) * rng.randf_range(200.0, 1100.0)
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
		get_tree().create_timer(dl).timeout.connect(func() -> void: strike(at, col, {"fire": opts.get("fire", false), "seek": opts.get("seek", false)}))
		return {}
	var slot := _free_slot()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var dist := maxf(Vector2(at.x - cp.x, at.z - cp.z).length(), 25.0)
	var top := Vector3(at.x, at.y + rng.randf_range(420.0, 650.0), at.z)
	var mi: MeshInstance3D = slot.mi
	mi.mesh = _bolt_mesh(cp, at, top, dist)
	mi.global_transform = Transform3D(Basis.IDENTITY, cp)
	var mat: ShaderMaterial = slot.mat
	mat.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	slot.t = 0.0
	slot.gain = clampf(260.0 / dist, 0.3, 1.25)
	slot.dist = dist
	slot.at = at
	slot.snd = dist / SOUND_MS / maxf(float(director.get("speed")), 1.0)
	slot.near = dist < 650.0
	slot.kind = 1 if bool(opts.get("fire", false)) else 0
	mi.visible = true
	strikes += 1
	var high := WxState.strike_risk > 0.0 and at.y > cp.y + 3.0
	last = {"at": at, "dist": dist, "delay": float(slot.snd), "near": slot.near, "high": high}
	if weather != null:
		weather.note_strike(last)
	# the foot of the bolt scorches the ground (near ones; far ones are too far to see their mark), and may light the grass
	if dist < 700.0:
		_scorch_at(at, 7.0 if bool(opts.get("fire", false)) else 4.5, bool(opts.get("fire", false)))
	if bool(opts.get("seek", false)):
		var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
		if player != null and Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < 3.0:
			var v: Variant = player.get("vitals")
			if v != null:
				v.take_wound(32.0, at + Vector3(0, 6, 0))
	if bool(opts.get("fire", false)) and rng.randf() < 0.65 and dist < 700.0:
		fires.append({"pos": at, "t": 0.0, "life": rng.randf_range(22.0, 34.0)})
		if fires.size() > 4:
			fires.remove_at(0)
	return last


## A grass fire at `at` with no bolt (ember hail's spots: core/weather/cover_sim.gd): it spreads over 20-30 s and burns out to a black ring.
func grass_fire(at: Vector3) -> void:
	fires.append({"pos": at, "t": 0.0, "life": rng.randf_range(20.0, 30.0), "rate": rng.randf_range(0.2, 0.34)})
	if fires.size() > 6:
		fires.remove_at(0)
	CoverSim.mark(Vector2(at.x, at.z), 1.5, {"char": 1.0, "heat": 1.0})


func _free_slot() -> Dictionary:
	var best: Dictionary = _slots[0]
	for s in _slots:
		if float(s.t) < 0.0:
			return s
		if float(s.t) > float(best.t):
			best = s
	return best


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


func _animate(dt: float, cp: Vector3) -> void:
	var flash := 0.0
	var near_i := -1
	var near_f := 0.0
	var side := Vector3.ZERO
	var side_f := 0.0
	var acc := Access.flash()
	for i in _slots.size():
		var s := _slots[i]
		var mi: MeshInstance3D = s.mi
		if float(s.t) < 0.0:
			continue
		s.t = float(s.t) + dt
		var f := pattern(float(s.t)) * float(s.gain) * acc
		(s.mat as ShaderMaterial).set_shader_parameter("flash", f if float(s.t) < 0.5 else 0.0)
		mi.global_position = cp                      # the sky rides with the camera: the bolt keeps its direction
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
		if float(s.dist) < 230.0 and f > near_f:
			near_f = f
			near_i = i
	WxState.flash = minf(flash, 1.0)
	for l in _lights:
		l.light_energy = 0.0
		l.visible = false
	if near_i >= 0 and not _lights.is_empty():
		var l := _lights[0]
		l.global_position = (_slots[near_i].at as Vector3) + Vector3(0, 9.0, 0)
		l.light_energy = 22.0 * near_f
		l.light_color = Color(0.72, 0.8, 1.0)
		l.visible = true
	if side_f > 0.02:
		var toward := cp - side
		toward.y = 0.0
		var to := toward.normalized() if toward.length() > 0.5 else Vector3.FORWARD
		_key.visible = true
		_key.light_energy = 0.9 * side_f
		_key.light_color = Color(0.72, 0.8, 1.0)
		_key.global_basis = Basis.looking_at(Vector3(to.x, -0.55, to.z).normalized(), Vector3.UP)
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
	# the scar stays on the world long after the decal fades (core/weather/cover_sim.gd): black, with embers while it is fresh
	CoverSim.mark(Vector2(pos.x, pos.z), size * 0.75, {"char": 1.0, "heat": 1.0, "cracks": 0.4, "ash": 0.2})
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
	_fire_t = 0.45
	var i := fires.size() - 1
	while i >= 0:
		var f := fires[i]
		f.t = float(f.t) + 0.45
		var fade := 1.0 - smoothstep(float(f.life) * 0.7, float(f.life), float(f.t))
		# a grass fire SPREADS: its front runs out over the dry ground and leaves a black ring behind (the cover map keeps it)
		var fr := 1.8 + float(f.t) * float(f.get("rate", 0.3))
		var p0: Vector3 = f.pos
		CoverSim.mark(Vector2(p0.x, p0.z), fr, {"char": 1.0, "heat": 0.85 * fade, "ash": 0.35})
		if float(f.t) >= float(f.life):
			fires.remove_at(i)
		elif rng.randf() < fade:
			for _j in 2:
				var a := rng.randf() * TAU
				var q := p0 + Vector3(cos(a), 0.0, sin(a)) * fr * rng.randf_range(0.75, 1.0)
				q.y = RL.height_at(q.x, q.z)
				NightFx.burst(q + Vector3(0, 0.2, 0), Color(1.9, 0.75, 0.2), "kindle", Vector3.UP, 0.6)
		i -= 1


# --- starfall --------------------------------------------------------------------------------------------------------

func _streaks(dt: float, cp: Vector3) -> void:
	var w := WxState.get_w("starfall")
	if w < 0.05:
		return
	_streak_t -= dt
	if _streak_t > 0.0:
		return
	_streak_t = 60.0 / (float(Kinds.f("starfall", "streaks", 30.0)) * w) * rng.randf_range(0.4, 1.6)
	var slot := _free_slot()
	var az := rng.randf() * TAU
	var el := rng.randf_range(0.35, 1.2)
	var d := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
	var tangent := d.cross(Vector3.UP).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
	var a := cp + d * SKY_R
	var b := a + (tangent * rng.randf_range(10.0, 26.0) + Vector3(0, -rng.randf_range(4.0, 14.0), 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector3Array()
	for i in 7:
		pts.append(a.lerp(b, float(i) / 6.0))
	_ribbon(st, cp, pts, 1.0, 0.55, 1.0, 0.1)
	(slot.mi as MeshInstance3D).mesh = st.commit()
	(slot.mi as MeshInstance3D).global_transform = Transform3D(Basis.IDENTITY, cp)
	(slot.mat as ShaderMaterial).set_shader_parameter("tint", Vector3(0.7, 0.85, 1.6))
	slot.t = 0.0
	slot.gain = 0.9
	slot.dist = 99999.0
	slot.snd = -1.0
	slot.near = false
	(slot.mi as MeshInstance3D).visible = true
	# now and then one lands: a crater glowing on the far ground
	if rng.randf() < 0.18:
		var ang := rng.randf() * TAU
		var pos := cp + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(60.0, 260.0)
		pos.y = RL.height_at(pos.x, pos.z)
		_scorch_at(pos, 5.0, true)
		# a star lands: a crater of shards glowing white-blue that cool over the night (the cover's star rime; weather_litter.gd's shards)
		CoverSim.mark(Vector2(pos.x, pos.z), 7.0, {"glow": 1.0, "hue": 0.7, "char": 0.7, "cracks": 1.0})
		CoverSim.leave("crater", pos)


# --- the bolt's mesh ------------------------------------------------------------------------------------------------

func _bolt_mesh(cp: Vector3, ground: Vector3, top: Vector3, dist: float) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = rng.randi()
	var k := SKY_R / dist
	var wd := clampf(dist * 0.016, 1.6, 13.0)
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
	return st.commit()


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


## Camera-facing ribbon through world points, scaled about the camera by k. COLOR: r = depth (0 main .. 1 twig), a = strength.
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

## Show a bolt, a scorch and the flash light at `at` so their shaders and pipelines compile under the loading screen; warm(false) hides them.
func warm(on: bool, at := Vector3.ZERO) -> void:
	_warming = on
	var s: Dictionary = _slots[0]
	var mi: MeshInstance3D = s.mi
	if on:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ribbon(st, at - Vector3(0, 0, 10), PackedVector3Array([at + Vector3(0, 2, 0), at]), 1.0, 0.2, 1.0, 0.0)
		mi.mesh = st.commit()
		mi.global_transform = Transform3D(Basis.IDENTITY, at - Vector3(0, 0, 10))
		(s.mat as ShaderMaterial).set_shader_parameter("flash", 0.01)
		mi.visible = true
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
	else:
		if float(s.t) < 0.0:
			mi.visible = false
		(_scorch[0].mi as MeshInstance3D).visible = float(_scorch[0].t) >= 0.0
		_key.visible = false
		_key.light_energy = 0.0
		if not _lights.is_empty():
			_lights[0].visible = false
			_lights[0].light_energy = 0.0
