extends Node
## THE WEATHER'S BODIES (weather_fx.gd builds and steps it; Luke, 24 Nov: "a real funnel", "wisps ... that drift, hesitate and lead
## somewhere", "ghost mist ... with half-seen figures", "tremors as camera shake, dust falling from roofs and rocks"):
##   THE FUNNEL    a tornado standing on the land in the world (weather_funnel.gdshader): nested bent cones, a debris skirt, a ring of
##                 wreckage whirling round its foot (GPU particles, orbit velocity); scaled about the camera past FUNNEL_REAL.
##   THE WISPS     will-o'-the-wisps: a few small cold flames low over the ground that drift, hesitate and lead on; their light goes
##                 through WxState local lights (the lighting's budget renders it).
##   THE FIGURES   half-seen pale shapes standing in the ghost mist (weather_ghost.gdshader), there and gone.
##   THE HAIL      stones that strike the ground round the camera and bounce, from the rain splash's own ground points (the Weather's
##                 RainSplash emitter: its point texture and place).
##   THE TREMOR    a jolt every few seconds, all of it at once: a crack and a rumble in the ground, the view kicks (the camera's own spring),
##                 dust trickles from roofs and rock (downward rays on the physics tick) and is kicked up off the ground in view.
## Everything is built once and only shown, moved and faded. Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
const FUNNEL_SH := preload("res://core/weather/weather_funnel.gdshader")
const GHOST_SH := preload("res://core/weather/weather_ghost.gdshader")
const WISP_SH := preload("res://core/weather/weather_wisp.gdshader")
const MOTE_SH := preload("res://core/weather/weather_mote.gdshader")
const FUNNEL_REAL := 360.0                ## past this a funnel is scaled about the camera (the far plane is 420 m)
const QUAKE_DUST := {"count": 14, "life": 3.4, "speed": Vector2(0.8, 3.0), "size": 2.0, "gravity": -0.25, "spread": 70.0, "damping": 1.2, "additive": false}
const QUAKE_DUST_COL := Color(0.34, 0.3, 0.25, 0.5)
const WISP_KEYS := ["wisp0", "wisp1"]

var weather: Node
var director: Variant
var tier := 1
var _bounce: GPUParticles3D
var _splash: GPUParticles3D
var _funnel: Array[MeshInstance3D] = []
var _funnel_mats: Array[ShaderMaterial] = []
var _funnel_sent: Array[Dictionary] = []      ## per funnel material: the last value of each parameter sent (only a change is a call)
var _funnel_debris: GPUParticles3D
var _funnel_k := 0.0
var _funnel_at := Vector2.ZERO
var _wisps: MultiMeshInstance3D
var _wisp := []                  ## per wisp: {p (Vector3), home (Vector2 offset), seed, b, on_t, pace}
var _wisp_k := 0.0
var _wisp_anchor := Vector2.INF
var _wisp_head := Vector2(1, 0)
var _wisp_tick := 0.0
var _wisp_l := [{}, {}]          ## the two nearest wisps' local lights (reused dictionaries)
var _ghosts: Array[MeshInstance3D] = []
var _ghost := []                 ## per figure: {t, life, p, drift}
var _ghost_mats: Array[ShaderMaterial] = []
var _trickle: GPUParticles3D
var _quake_t := 2.0
var _quake_at := Vector3.ZERO
var _quake_amt := 0.0
var _quake_fwd := Vector3.FORWARD
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _air_light := Color(0.26, 0.28, 0.34)


func setup(w: Node, d: Variant, t: int) -> void:
	name = "WeatherShapes"
	weather = w
	director = d
	tier = t
	_rng.seed = 4242
	_wisp_tick = TickPhase.first(self, 0.2)
	_build_funnel()
	_build_wisps()
	_build_ghosts()
	_build_trickle()
	_build_bounce()


func step(cam: Camera3D, delta: float, air_light: Color) -> void:
	_clock += delta
	_air_light = air_light
	_funnel_step(cam, delta)
	_wisps_step(cam, delta)
	_ghosts_step(cam, delta)
	_quake_step(cam, delta)
	_bounce_step()


func debug_line() -> String:
	return "funnel_k %.2f at %s" % [_funnel_k, _funnel_at]


static var _funnel_noise: ImageTexture

## The funnel's three tiling noises (R, G, B: 256 px, one cell about 16 px), baked once and shared: the funnel shader samples it instead of
## hashing a value noise per fragment.
static func funnel_noise() -> ImageTexture:
	if _funnel_noise != null:
		return _funnel_noise
	var chans: Array[Image] = []
	for c in 3:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.seed = 71 + c * 19
		fn.frequency = 1.0 / 16.0
		fn.fractal_type = FastNoiseLite.FRACTAL_NONE
		var im := fn.get_seamless_image(256, 256, false, false, 0.1)
		im.convert(Image.FORMAT_L8)
		chans.append(im)
	var rgb := PackedByteArray()
	rgb.resize(256 * 256 * 3)
	var d0 := chans[0].get_data()
	var d1 := chans[1].get_data()
	var d2 := chans[2].get_data()
	for i in 256 * 256:
		rgb[i * 3] = d0[i]
		rgb[i * 3 + 1] = d1[i]
		rgb[i * 3 + 2] = d2[i]
	var img := Image.create_from_data(256, 256, false, Image.FORMAT_RGB8, rgb)
	img.generate_mipmaps()
	_funnel_noise = ImageTexture.create_from_image(img)
	return _funnel_noise


func _build_funnel() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 32
	cyl.rings = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	var n := LightingQuality.wx_funnel()
	for i in n + 1:
		var skirt := i == n
		var m := ShaderMaterial.new()
		m.shader = FUNNEL_SH
		m.set_shader_parameter("spin", 1.1 + 0.6 * float(i) if not skirt else 0.6)
		m.set_shader_parameter("skirt", 1.0 if skirt else 0.0)
		m.set_shader_parameter("seed", float(i) * 1.7)
		m.set_shader_parameter("noise_tex", funnel_noise())
		m.set_shader_parameter("col_b", Vector3(0.3, 0.31, 0.3).lerp(Vector3(0.2, 0.22, 0.25), float(i) / maxf(float(n), 1.0)) if not skirt else Vector3(0.5, 0.42, 0.32))
		m.render_priority = i
		var mi := MeshInstance3D.new()
		mi.name = "FunnelSkirt" if skirt else "Funnel%d" % i
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 400.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_funnel.append(mi)
		_funnel_mats.append(m)
		_funnel_sent.append({})
	# the wreckage whirling round the foot: boards, branches, sods, flung out and drawn in
	var g := GPUParticles3D.new()
	g.name = "FunnelDebris"
	g.amount = [140, 280, 460][clampi(tier, 0, 2)]
	g.lifetime = 5.0
	g.local_coords = true
	g.top_level = true
	g.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 90, 120))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 16.0
	pm.emission_ring_inner_radius = 3.0
	pm.emission_ring_height = 3.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 16.0
	pm.orbit_velocity_min = 0.18
	pm.orbit_velocity_max = 0.42
	pm.radial_accel_min = -4.0
	pm.radial_accel_max = 2.5
	pm.gravity = Vector3(0, -5.0, 0)
	pm.scale_min = 6.0
	pm.scale_max = 18.0
	pm.color = Color(0.34, 0.28, 0.22, 1.0)
	pm.particle_flag_align_y = true
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.5
	pm.turbulence_noise_scale = 6.0
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var dm := ShaderMaterial.new()
	dm.shader = MOTE_SH
	dm.set_shader_parameter("shape", 2.0)
	dm.set_shader_parameter("width", 0.03)
	dm.set_shader_parameter("len", 0.0)
	dm.set_shader_parameter("spin", 5.0)
	dm.set_shader_parameter("self_lit", 1.0)
	dm.set_shader_parameter("near_fade", 2.0)
	q.material = dm
	g.draw_pass_1 = q
	g.visible = false
	add_child(g)
	_funnel_debris = g


func _build_wisps() -> void:
	var n: int = [5, 8, 11][clampi(tier, 0, 2)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = n
	_wisps = MultiMeshInstance3D.new()
	_wisps.name = "Wisps"
	_wisps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its instances are rewritten every rendered frame
	_wisps.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = WISP_SH
	_wisps.material_override = m
	_wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wisps.top_level = true
	_wisps.visible = false
	mm.custom_aabb = AABB(Vector3(-900, -100, -900), Vector3(1800, 400, 1800))      # (the node is top_level at the origin and its instances sit at world positions: a 160 m box round the origin culled every wisp beyond it)
	add_child(_wisps)
	for i in n:
		_wisp.append({"p": Vector3.ZERO, "home": Vector2.ZERO, "seed": _rng.randf(), "b": 0.0, "on_t": _rng.randf_range(-6.0, 10.0), "gy": 0.0})
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))


func _build_ghosts() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	for i in [2, 4, 5][clampi(tier, 0, 2)]:
		var mi := MeshInstance3D.new()
		mi.name = "Figure%d" % i
		mi.mesh = q
		var gm := ShaderMaterial.new()                 # one material per figure (no instance uniforms: the project's buffer is full)
		gm.shader = GHOST_SH
		gm.set_shader_parameter("seed", float(i) * 3.7)
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.extra_cull_margin = 4.0
		mi.visible = false
		add_child(mi)
		_ghosts.append(mi)
		_ghost_mats.append(gm)
		_ghost.append({"t": -_rng.randf_range(0.0, 6.0), "life": 12.0, "p": Vector3.ZERO, "drift": Vector3.ZERO})


func _build_trickle() -> void:
	var g := GPUParticles3D.new()
	g.name = "QuakeDust"
	g.amount = [60, 120, 200][clampi(tier, 0, 2)]
	g.lifetime = 2.2
	g.local_coords = false
	g.one_shot = false
	g.explosiveness = 0.0
	g.visibility_aabb = AABB(Vector3(-50, -30, -50), Vector3(100, 60, 100))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.emitting = false
	g.amount_ratio = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -6.0, 0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.color = Color(0.55, 0.47, 0.37, 0.7)
	pm.scale_min = 0.8
	pm.scale_max = 2.4
	pm.particle_flag_align_y = true
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = MOTE_SH
	m.set_shader_parameter("shape", 1.0)
	m.set_shader_parameter("width", 0.004)
	m.set_shader_parameter("len", 0.12)
	m.set_shader_parameter("self_lit", 1.4)
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_trickle = g


# --- the funnel ------------------------------------------------------------------------------------------------------

func _funnel_step(cam: Camera3D, delta: float) -> void:
	var want := 0.0
	var at := _funnel_at
	var near_d := 1.0e9
	var cp := cam.global_position
	if director != null:
		for e: Dictionary in director.events:
			if bool(Kinds.f(e.id, "funnel", false)) and float(e.env) > 0.05:
				var c: Vector2 = (e.c as Vector2) + (e.get("foff", Vector2.ZERO) as Vector2)
				var d := Vector2(cp.x, cp.z).distance_to(c)
				if d < near_d:
					near_d = d
					at = c
					want = float(e.env) * (1.0 - smoothstep(1100.0, 1700.0, d))
	_funnel_at = at
	_funnel_k = lerpf(_funnel_k, want, 1.0 - exp(-delta / 2.0))
	WxState.funnel = Vector3(at.x, RL.height_at(at.x, at.y), at.y) if _funnel_k > 0.05 else Vector3.INF
	var vis := _funnel_k > 0.02
	if _funnel_debris.visible != vis:
		_funnel_debris.visible = vis
		_funnel_debris.emitting = vis
	if not vis:
		for mi in _funnel:
			mi.visible = false
		return
	var ground := Vector3(at.x, RL.height_at(at.x, at.y) - 1.0, at.y)
	var rel := ground - cp
	var dist := Vector2(rel.x, rel.z).length()
	var k := 1.0 if dist < FUNNEL_REAL else FUNNEL_REAL / dist           # past the far plane: scaled about the camera
	var foot := cp + rel * k
	var wd := WxState.dir
	var n := _funnel.size() - 1
	var fl := WxState.flash
	var amb := Vector3(_air_light.r, _air_light.g, _air_light.b)
	for i in _funnel.size():
		var mi := _funnel[i]
		if not mi.visible:
			mi.visible = true
		var m := _funnel_mats[i]
		var sent := _funnel_sent[i]
		if i == n:
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(30.0, 26.0, 30.0) * k), foot + Vector3(0, 13.0 * k, 0))
			_send(m, sent, &"alpha", 0.9 * _funnel_k)
		else:
			var s := 1.0 - 0.1 * float(i)
			var h := 250.0 * (1.0 - 0.04 * float(i))
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(75.0 * s, h, 75.0 * s) * k), foot + Vector3(0, h * 0.5 * k, 0))
			_send(m, sent, &"alpha", (0.9 - 0.14 * float(i)) * _funnel_k)
			_send(m, sent, &"bend", 0.35 + 0.15 * WxState.strength)
			_send(m, sent, &"lean_dir", wd)
		m.set_shader_parameter(&"clock", _clock)
		_send(m, sent, &"flash", fl)
		_send(m, sent, &"amb", amb)
	_funnel_debris.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), foot + Vector3(0, 1.0, 0))


## A shader parameter, sent only when it changed (the funnel's layers hold most of theirs for minutes).
static func _send(m: ShaderMaterial, sent: Dictionary, key: StringName, v: Variant) -> void:
	if sent.get(key) == v:
		return
	sent[key] = v
	m.set_shader_parameter(key, v)


# --- the wisps ----------------------------------------------------------------------------------------------------------

## Will-o'-the-wisps: a few cold flames low over the ground ahead of the wanderer. They keep together and LEAD: when he comes within
## 16 m the group drifts on along its heading (curving slowly), when he falls behind it waits; each one wanders round its place in the
## group on its own slow path, hesitates (stops dead for a breath), goes out and kindles again. Their light goes through WxState local
## lights (the two nearest), small and cold, touching the reeds and the water.
func _wisps_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("wisp_swarm") * (1.0 - Reg.indoor)
	_wisp_k = lerpf(_wisp_k, w, 1.0 - exp(-delta / 2.0))
	var vis := _wisp_k > 0.02
	if _wisps.visible != vis:
		_wisps.visible = vis
	if not vis:
		_wisp_anchor = Vector2.INF
		WxState.set_local(WISP_KEYS[0], {})
		WxState.set_local(WISP_KEYS[1], {})
		return
	var cp := cam.global_position
	var c2 := Vector2(cp.x, cp.z)
	var f := -cam.global_basis.z
	var f2 := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2(1, 0)
	if _wisp_anchor == Vector2.INF or _wisp_anchor.distance_to(c2) > 90.0:
		_wisp_anchor = c2 + f2.rotated(_rng.randf_range(-0.4, 0.4)) * 13.0
		_wisp_head = f2
		for i in _wisp.size():
			var o: Dictionary = _wisp[i]
			o.home = Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-5.0, 5.0))
			o.p = Vector3(_wisp_anchor.x + (o.home as Vector2).x, 0.0, _wisp_anchor.y + (o.home as Vector2).y)
	# lead: drift on when he is close, wait when he lags
	var gap := _wisp_anchor.distance_to(c2)
	var pace := clampf((16.0 - gap) / 6.0, 0.0, 1.0) * 1.2
	_wisp_head = _wisp_head.rotated(sin(_clock * 0.05) * 0.04 * delta)
	_wisp_anchor += _wisp_head * pace * delta
	_wisp_tick -= delta
	var heights := _wisp_tick <= 0.0
	if heights:
		_wisp_tick = TickPhase.next(_wisp_tick, 0.2)
	var mm := _wisps.multimesh
	var best := [-1, -1]
	var best_s := [0.0, 0.0]
	for i in _wisp.size():
		var o: Dictionary = _wisp[i]
		var sd := float(o.seed)
		o.on_t = float(o.on_t) + delta
		# lit for 9-20 s, out for 3-9 s: never all at once
		var cyc := 12.0 + sd * 14.0
		var ph := fposmod(float(o.on_t), cyc) / cyc
		var lit := smoothstep(0.0, 0.1, ph) * (1.0 - smoothstep(0.62, 0.72, ph))
		o.b = lerpf(float(o.b), lit * _wisp_k, 1.0 - exp(-delta / 0.8))
		# wander round its place, with hesitations: the speed gate shuts now and then
		var gate := smoothstep(0.1, 0.5, sin(_clock * (0.31 + sd * 0.2) + sd * 30.0) * 0.5 + 0.5)
		var hm: Vector2 = o.home
		var tgt := _wisp_anchor + hm + Vector2(sin(_clock * 0.13 + sd * 9.0), cos(_clock * 0.11 + sd * 5.0)) * 3.0
		var p: Vector3 = o.p
		var p2 := Vector2(p.x, p.z)
		p2 = p2.lerp(tgt, 1.0 - exp(-delta * 0.35 * gate))
		if heights:
			o.gy = _top(p2.x, p2.y)
		var y := float(o.gy) + 0.55 + 0.35 * sin(_clock * 0.4 + sd * 12.0) + sd * 0.5
		p = Vector3(p2.x, lerpf(p.y if p.y != 0.0 else y, y, 1.0 - exp(-delta * 1.5)), p2.y)
		o.p = p
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(float(o.b), sd, 0.0, 0.0))
		var score := float(o.b) / (1.0 + p.distance_to(cp) * 0.05)
		if score > best_s[0]:
			best_s[1] = best_s[0]
			best[1] = best[0]
			best_s[0] = score
			best[0] = i
		elif score > best_s[1]:
			best_s[1] = score
			best[1] = i
	for j in 2:
		if best[j] >= 0 and float((_wisp[best[j]] as Dictionary).b) > 0.05:
			var o2: Dictionary = _wisp[best[j]]
			var wl: Dictionary = _wisp_l[j]
			wl.pos = o2.p
			wl.color = Color(0.55, 0.95, 0.82)
			wl.energy = 0.9 * float(o2.b)
			wl.range = 6.0
			WxState.set_local(WISP_KEYS[j], wl)
		else:
			WxState.set_local(WISP_KEYS[j], {})


## The land at (x, z), or the water lying over it (they led along the bed of the lake).
static func _top(x: float, z: float) -> float:
	var y := RL.height_at(x, z)
	return maxf(y, RL.water_y_at(x, z)) if RL.water_cell(x, z) else y


# --- the figures in the ghost mist -----------------------------------------------------------------------------------------

func _ghosts_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("ghost_mist") * (1.0 - Reg.indoor)
	var on := w > 0.2
	var cp := cam.global_position
	var f := -cam.global_basis.z
	var fa := atan2(f.z, f.x)
	for i in _ghosts.size():
		var g: Dictionary = _ghost[i]
		var mi := _ghosts[i]
		if not on:
			if mi.visible:
				mi.visible = false
			g.t = -_rng.randf_range(0.0, 4.0)
			continue
		g.t = float(g.t) + delta
		if float(g.t) < 0.0:
			continue
		if float(g.t) < delta * 1.5:
			# a new figure: somewhere ahead, 14-34 m off, on the ground
			var a := fa + _rng.randf_range(-1.1, 1.1)
			var r := _rng.randf_range(14.0, 34.0)
			var x := cp.x + cos(a) * r
			var z := cp.z + sin(a) * r
			var h := _rng.randf_range(1.75, 2.05)
			g.p = Vector3(x, _top(x, z) + h * 0.5, z)
			g.life = _rng.randf_range(9.0, 16.0)
			var side := Vector3(-sin(a), 0.0, cos(a)) * _rng.randf_range(-0.35, 0.35)
			g.drift = side
			mi.scale = Vector3(h * 0.48, h, 1.0)
			mi.visible = true
		var life := float(g.life)
		var t := float(g.t)
		var fade := smoothstep(0.0, 3.0, t) * (1.0 - smoothstep(life - 3.0, life, t)) * clampf(w * 1.3, 0.0, 1.0)
		g.p = (g.p as Vector3) + (g.drift as Vector3) * delta
		mi.global_position = g.p
		_ghost_mats[i].set_shader_parameter("fade", fade)
		_ghost_mats[i].set_shader_parameter("clock", _clock)
		if t >= life:
			mi.visible = false
			g.t = -_rng.randf_range(2.0, 7.0)


# --- the tremor -----------------------------------------------------------------------------------------------------------

## Volcanic tremors: every few seconds a jolt. The view shakes (the camera's own kick, scaled by the Access setting) and dust lets go
## from roofs and rock round the wanderer: a handful of short-lived falling trickles at the edges of whatever stands over the ground.
func _quake_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("tremors")
	if w < 0.25:
		if _trickle.emitting:
			_trickle.emitting = false
		return
	_quake_t -= delta
	if _quake_t > 0.0:
		return
	_quake_t = _rng.randf_range(2.0, 6.0) / w
	var amt := _rng.randf_range(0.25, 0.75) * w
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) if is_inside_tree() else null
	if player != null:
		var pc: Variant = player.get("camera_ctl")
		if pc != null:
			pc.kick_dir(amt, Vector3.ZERO)
	WxState.shake = amt
	_quake_at = cam.global_position
	var qa := _rng.randf() * TAU
	CueBank.play_at("rock_crunch", _quake_at + Vector3(cos(qa) * 9.0, -2.0, sin(qa) * 9.0), lerpf(-12.0, -2.0, clampf(amt / 0.75, 0.0, 1.0)), 0.5)      # (an octave down it is a crack and a long rumble)
	_quake_amt = amt
	_quake_fwd = -cam.global_basis.z
	Phys.at_tick(_quake_rays)                   # the rays on the physics tick (physics runs on its own thread)
	# dust kicked up off the ground where the land shudders, in the half of the land in view
	var fa := atan2(_quake_fwd.z, _quake_fwd.x)
	for i in 5:
		var a := fa + _rng.randf_range(-0.7, 0.7)
		var r := _rng.randf_range(8.0, 45.0)
		var x := _quake_at.x + cos(a) * r
		var z := _quake_at.z + sin(a) * r
		Vfx.burst(Vector3(x, RL.height_at(x, z) + 0.3, z), QUAKE_DUST_COL, QUAKE_DUST)


func _quake_rays() -> void:
	quake_dust(_quake_at, _quake_amt)


## Dust trickles from whatever stands over the ground within 30 m of `at` (roofs, ledges, rock): a few downward rays find their edges.
func quake_dust(at: Vector3, amt: float) -> void:
	var sp := Phys.space(self)
	if sp == null:
		return
	# emit_particle only spawns while the node is NOT emitting (the engine's sub-emit mode is `!emitting and a request`): emitting with
	# amount_ratio 0, as this was, drew no dust at all (1 Dec). The node sits at the quake so its culling box holds the roofs round it.
	_trickle.emitting = false
	_trickle.amount_ratio = 1.0
	_trickle.global_position = at
	var found := 0
	for i in 10:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(5.0, 30.0)
		var x := at.x + cos(a) * r
		var z := at.z + sin(a) * r
		var gy := RL.height_at(x, z)
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, gy + 30.0, z), Vector3(x, gy - 1.0, z), 1))
		if hit.is_empty():
			continue
		var hp: Vector3 = hit.position
		if hp.y < gy + 1.6:
			continue
		found += 1
		var n := int(10 + 14 * amt)
		for k in n:
			var o := Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.1, 0.05), _rng.randf_range(-0.9, 0.9))
			var v := Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.8, 0.0), _rng.randf_range(-0.3, 0.3))
			_trickle.emit_particle(Transform3D(Basis.IDENTITY, hp + o), v, Color(0.55, 0.47, 0.37, 0.75), Color(0, 0, 0, 0),
				GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)
		if found >= 4:
			break


# --- the hail ------------------------------------------------------------------------------------------------------------

func _build_bounce() -> void:
	_splash = weather.get_node_or_null("RainSplash") as GPUParticles3D if weather != null else null
	if _splash == null:
		return
	var sm := _splash.process_material as ParticleProcessMaterial
	var g := GPUParticles3D.new()
	g.name = "HailBounce"
	g.amount = [100, 180, 260][clampi(tier, 0, 2)]
	g.lifetime = 0.7
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-16, -8, -16), Vector3(32, 16, 32))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.amount_ratio = 0.0
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = sm.emission_point_texture
	pm.emission_point_count = sm.emission_point_count
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	pm.color = Color(0.9, 0.95, 1.0, 0.95)
	pm.particle_flag_align_y = true
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = MOTE_SH
	m.set_shader_parameter("shape", 1.0)
	m.set_shader_parameter("width", 0.005)
	m.set_shader_parameter("len", 0.06)
	m.set_shader_parameter("self_lit", 2.0)
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_bounce = g


## The hail's bounce rides where the splash grid lies, as strong as the hail over the open sky.
func _bounce_step() -> void:
	if _bounce == null:
		return
	# (24 Dec: not scaled by what is over the wanderer: standing in a porch he watched the hail fall past the eave and strike nothing. The
	# points under a roof are out already: Weather's _splash_step)
	var w := WxState.get_w("hailstorm") * float(_splash.emitting)
	if _bounce.amount_ratio != w:
		_bounce.amount_ratio = w
	var on := w > 0.02
	if _bounce.emitting != on:
		_bounce.emitting = on
	if on:
		_bounce.global_position = _splash.global_position
		if _bounce.visibility_aabb != _splash.visibility_aabb:
			_bounce.visibility_aabb = _splash.visibility_aabb


# --- the loading cover ------------------------------------------------------------------------------------------------

## Show the funnel, its debris, the wisps, a figure and the tremor's dust at `at` so their shaders and pipelines compile under the loading
## screen; warm(false) hides them.
func warm(on: bool, at := Vector3.ZERO) -> void:
	if on:
		for mi in _funnel:
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(0.05, 0.05, 0.05)), at)
			mi.visible = true
		_funnel_debris.global_position = at
		_funnel_debris.visible = true
		_funnel_debris.emitting = true
		for i in _wisps.multimesh.instance_count:
			_wisps.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			_wisps.multimesh.set_instance_custom_data(i, Color(0.01, 0.5, 0, 0))
		_wisps.visible = true
		if not _ghosts.is_empty():
			_ghosts[0].global_position = at
			_ghost_mats[0].set_shader_parameter("fade", 0.01)
			_ghosts[0].visible = true
		_trickle.global_position = at
		_trickle.emitting = true
		if _bounce != null:
			_bounce.global_position = at
			_bounce.amount_ratio = 1.0
			_bounce.emitting = true
		Vfx.burst(at - Vector3(0, 200, 0), QUAKE_DUST_COL, QUAKE_DUST)
	else:
		for mi in _funnel:
			mi.visible = false
		_funnel_debris.visible = false
		_funnel_debris.emitting = false
		_wisps.visible = false
		for mi in _ghosts:
			mi.visible = false
		_trickle.emitting = false
		if _bounce != null:
			_bounce.amount_ratio = 0.0
			_bounce.emitting = false
