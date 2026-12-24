extends Node3D
## A crate, a barrel or a bench broken by FIRE burns where it lay for a few seconds: ragged flames on the boards, a small light, a
## crackle. A foe that steps into it, or is thrown across it, takes light; the wanderer is not hurt, and it is no hearth: the Gloom
## minds it no more than it minds a spell (warmth is earned). Rain halves it; in water nothing catches. The Lance, a Cinder Caster's
## fire and a burning body thrown into the wood light one (breakables.gd). It catches the wood that stands against it, once, and that
## the next: a stack goes up piece by piece, never a whole yard (STEPS). Not in the rain.
## A pool of three, made with the boards behind the loading screen and used again: the longest burning gives way.
## Load by path (no class_name).

const Lamp := preload("res://core/world/realm/lamps/lamp.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const LOOP := preload("res://art/audio/brazier_loop.wav")

const POOL := 3
const LIFE := 7.0               ## s it burns
const UP := 0.35                ## s the flames take to stand
const DOWN := 1.6               ## s they sink over at the end
const REACH := 1.1              ## m round it a foe takes light
const TICK := 0.4
const BURN_S := 2.5
const ENERGY := 1.7
const SPREAD_T := 2.4           ## s after which what stands against it has burned through
const SPREAD_R := 0.85          ## m from its middle
const STEPS := 2                ## how many times it is passed on

static var _pool: Array[Node3D] = []
static var _from := 0           ## while a fire passes itself on: the next one's step

var _t := INF
var _life := LIFE
var _tick := 0.0
var _cards: Array[MeshInstance3D] = []
var _size: Array[float] = []
var _light: OmniLight3D
var _voice: AudioStreamPlayer3D
var _embers: GPUParticles3D
var _at := Vector3.INF
var _step := 0
var _passed := false            ## it has caught what it will


static func warm(host: Node) -> void:
	if not _pool.is_empty() and is_instance_valid(_pool[0]):
		return
	_pool.clear()
	for i in POOL:
		var f := new()
		f.name = "WreckFire%d" % i
		f._make(i)
		host.add_child(f)
		_pool.append(f)


static func release() -> void:
	_pool.clear()


## Light one on the ground under `at`, where `body`'s prop stood a moment ago (asked in the physics window: breakables.gd is there
## already; the prop's own shape goes only after this step, so the ray looks through it).
static func light_at(body: CollisionObject3D, at: Vector3) -> void:
	if _pool.is_empty() or not is_instance_valid(_pool[0]):
		warm(body.get_tree().current_scene)
	var space := Phys.try_space(body)
	if space == null:
		return
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 1.5, Layers.WORLD | Layers.PROPS, [body.get_rid()]))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
		return
	var p: Vector3 = hit.position
	if RL.in_water(p.x, p.z) and p.y < RL.water_y_at(p.x, p.z) + 0.05:
		return
	var pick: Node3D = null
	for f in _pool:
		if f._at != Vector3.INF and f._at.distance_squared_to(p) < 0.6:
			f._t = minf(f._t, UP)                   # (one burns there already: it is fed)
			return
		if pick == null or f._t > pick._t:
			pick = f
	pick._start(p)


func _make(i: int) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for c: Array in [[Vector3(0.0, 0.02, 0.0), Vector2(0.85, 0.95), 3.0], [Vector3(0.34, 0.0, 0.16), Vector2(0.5, 0.55), 2.0],
			[Vector3(-0.3, 0.0, -0.2), Vector2(0.55, 0.62), 2.0]]:
		var m: MeshInstance3D = Lamp.flame_card(c[1], c[2], 1.0)
		m.position = c[0]
		m.visibility_range_end = 70.0
		add_child(m)
		_cards.append(m)
		_size.append(1.0)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.24)
	_light.light_energy = 0.0
	_light.omni_range = 5.5
	_light.shadow_enabled = false
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 26.0
	_light.distance_fade_length = 8.0
	_light.position = Vector3.UP * 0.7
	_light.set_meta("light_class", "player_orb")
	add_child(_light)
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = LOOP
	_voice.bus = &"SFX"
	Brazier.fire_voice(_voice)
	add_child(_voice)
	_embers = Vfx.emitter(Color(2.2, 0.85, 0.28), {"count": 16, "life": 1.4, "speed": Vector2(0.4, 1.3), "size": 0.03, "gravity": 0.8, "radius": 0.35,
		"dir": Vector3.UP, "spread": 24.0, "turbulence": true})
	_embers.emitting = false
	_embers.visibility_range_end = 45.0
	add_child(_embers)
	visible = false
	set_process(false)
	set_physics_process(false)
	_tick = TickPhase.first(self, TICK)


func _start(p: Vector3) -> void:
	_forget()
	_at = p
	_t = 0.0
	var damp := maxf(WxState.wet, WxState.front_rain) > 0.35 and WxState.shelter < 0.5
	_life = LIFE * (0.5 if damp else 1.0)
	_step = _from
	_passed = damp or _step >= STEPS
	global_position = p
	rotation.y = randf() * TAU
	_fires().append(p)                         # (a body thrown across it takes light between two ticks)
	_pose()
	visible = true
	_embers.restart()
	_embers.emitting = true
	_voice.play(randf() * maxf(LOOP.get_length() - 0.1, 0.0))
	set_process(true)
	set_physics_process(true)


func _forget() -> void:
	if _at != Vector3.INF:
		_fires().erase(_at)
		_at = Vector3.INF


func _exit_tree() -> void:
	_forget()


## The fires a thrown foe takes light in (enemy_slam.gd: asked for by path as it runs, that script loads this one).
func _fires() -> Array:
	return (load("res://core/enemy/enemy_slam.gd") as GDScript).get(&"fires")


func _process(dt: float) -> void:
	_t += dt
	if _t >= _life:
		_t = INF
		_forget()
		visible = false
		_light.light_energy = 0.0
		_voice.stop()
		_embers.emitting = false
		set_process(false)
		set_physics_process(false)
		return
	if _t > _life - DOWN and _embers.emitting:
		_embers.emitting = false
	_pose()


## How high the flames stand now: up fast, down slowly, each tongue a little after the one before.
func _pose() -> void:
	var k := 0.0
	for i in _cards.size():
		k = smoothstep(0.0, UP + 0.12 * float(i), _t) * (1.0 - smoothstep(_life - DOWN - 0.25 * float(i), _life - 0.1 * float(i), _t))
		_cards[i].scale = Vector3(0.55 + 0.45 * k, maxf(k, 0.02), 1.0)
		_cards[i].visible = k > 0.02
	var all := smoothstep(0.0, UP, _t) * (1.0 - smoothstep(_life - DOWN, _life, _t))
	_light.light_energy = ENERGY * all * (1.0 + sin(_t * 17.0) * 0.06 + sin(_t * 9.3 + 1.0) * 0.07)
	_voice.volume_db = Brazier.CRACKLE_DB + linear_to_db(maxf(all, 0.01))


func _physics_process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0 or _t > _life - DOWN * 0.6:
		return
	_tick = TickPhase.next(_tick, TICK)
	if not _passed and _t >= SPREAD_T:
		_passed = true
		_from = _step + 1
		(load("res://core/world/reactive/breakables.gd") as GDScript).call(&"strike", self, _at + Vector3.UP * 0.45, SPREAD_R, 1.6, Vector3.ZERO, true)
		_from = 0
	for n in FoeIndex.around(get_tree(), global_position, REACH + 0.6):
		var e := n as Enemy
		if e == null or not e.is_alive() or Afflict.is_burning(e):
			continue
		var d := e.global_position - global_position
		if absf(d.y) < 1.4 and Vector2(d.x, d.z).length() < REACH:
			Afflict.burn(e, BURN_S)
