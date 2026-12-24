extends Node3D
## Ember Lance rank III (progression): where a full charge bursts, the ground keeps burning for
## LIFE seconds. Every TICK it scorches whatever stands in it (damage x spell power) and Marks it
## every other tick (the Ember Rosary: every tick). `burn_under(near, at)` lights one on the ground under a burst.

const LIFE := 3.0
const RADIUS := 2.6
const TICK := 0.5
const DMG := 0.5
const DB := preload("res://core/life/progression/upgrade_db.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

var _t := 0.0
var _tick := 0.0
var _n := 0
var _light: OmniLight3D
var _embers: GPUParticles3D


## The Lance has burst at `at`: a scar on the ground under it (none over a drop or on a wall). On the physics tick, as the bolt is.
static func burn_under(near: Node3D, at: Vector3) -> void:
	if not is_instance_valid(near) or not near.is_inside_tree():
		return
	var hit := Phys.floor_under(near, at)
	if not hit.is_empty() and (hit.normal as Vector3).y >= 0.55:
		light_at(near.get_tree().current_scene, hit.position)


## Light one directly (tests, renders): `at` is on the ground.
static func light_at(host: Node, at: Vector3) -> Node3D:
	var s := new()
	s.name = "CinderScar"
	host.add_child(s)
	s.global_position = at
	s._light_up()
	return s


func _physics_process(delta: float) -> void:
	_t += delta
	_tick -= delta
	_light.light_energy = 2.2 * clampf((LIFE - _t) / 0.8, 0.0, 1.0) * (1.0 + sin(_t * 19.0) * 0.08)
	if _tick <= 0.0 and _t < LIFE:
		_tick = TickPhase.next(_tick, TICK)
		_n += 1
		_scorch()
	if _t >= LIFE:
		_embers.emitting = false
		if _t >= LIFE + 1.2:
			queue_free()


func _light_up() -> void:
	SpellFx.disc(global_position, RADIUS, 1, SpellFx.EMBER * 0.5, SpellFx.EMBER_HOT * 0.7, LIFE + 0.4)
	Vfx.scorch(global_position + Vector3.UP * 0.3, RADIUS * 1.1, Color(2.4, 0.8, 0.25), LIFE + 1.5)
	_embers = Vfx.emitter(Color(2.4, 0.85, 0.25), {"count": 50, "life": 1.1, "speed": Vector2(0.4, 1.6), "size": 0.05, "gravity": -1.2, "ring": RADIUS * 0.85, "turbulence": true, "trail": 0.06})
	add_child(_embers)
	_embers.emitting = true
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.2)
	_light.light_energy = 2.2
	_light.omni_range = RADIUS   # the light ends where the burn does
	_light.distance_fade_enabled = true   # a scar walked away from fades with distance
	_light.distance_fade_begin = 24.0
	_light.distance_fade_length = 8.0
	_light.shadow_enabled = false
	_light.position = Vector3.UP * 0.6
	_light.set_meta("light_class", "player_orb")
	add_child(_light)


func _scorch() -> void:
	var hurt := false
	var rosary := bool(DB.get_mod("rosary", false))      # a foe that burns takes a Mark a second more: here, one on every tick
	for node in FoeIndex.around(get_tree(), global_position, RADIUS):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - global_position
		if Vector2(d.x, d.z).length() <= RADIUS and absf(d.y) < 2.2:
			if _n % 2 == 1 or rosary:
				e.add_mark(1)
			var cs: Variant = CombatState.of(self)
			if cs != null:
				cs.deal(e, DMG * float(DB.get_mod("power", 1.0)), &"ember", self, {"dot": true, "crit": false})     # Sundered and the damage feed hear it; a burn never crits (L-5)
			else:
				e.take_hit(DMG * float(DB.get_mod("power", 1.0)), self)
			Vfx.burst(e.global_position + Vector3.UP * 0.4, Color(2.6, 1.0, 0.3), {"count": 10, "life": 0.4, "speed": Vector2(1.0, 3.0), "size": 0.04, "gravity": -3.0, "dir": Vector3.UP, "spread": 40.0})
			hurt = true
	if hurt:
		Vfx.ring(global_position + Vector3.UP * 0.05, RADIUS, Color(2.4, 0.8, 0.25), 0.3, 0.06)
