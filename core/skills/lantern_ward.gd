class_name LanternWard
extends Node3D
## A planted warm light (Lantern Ward skill). Registered with LightGrid for its whole life, so
## every existing rule about light applies to it for free: Gloom drains, shades dissipate,
## light-averse enemies slink, spawners hold off. The safe radius is told by the matter (WardFx: motes, cracks of light, a ripple).
## r30: it is a "ward" zone, not a fire: it never counts as a rest (camps do not refill, a tide
## does not break), it drains Gloom at DRAIN/s up to DRAIN_CAP a cast (not the fire's 12/s), and
## bosses and elites walk through it (Enemy._light_barrier skips them). A breather, not a fortress.

const LIFE := 7.0
const RADIUS := 7.0
const DRAIN := 4.0              ## Gloom/s inside it (a fire is 12)
const DRAIN_CAP := 25.0         ## at most this much Gloom drained per cast ...
## (30 Nov, SYS-4) ... and at most DRAIN_SHARE of what the dark gathers over the Ward's own recovery (24 s at 0.75/s: 9 of
## the 18; Close Watch's 17 s: about 6): it drained 25 every 24 s against an 18 s gather, a Ward on cooldown outran the clock
const DRAIN_SHARE := 0.5
const DRAIN_MIN := 4.0
## (30 Nov) the Hearth Path's capstone, Edda's Hands (paths_db.gd h_edda's fx "ward_mend"): Wounds a second mended while the
## wanderer stands in his own Ward's light (0 without it). A behaviour, not a percentage: the Ward becomes a place to stand.
const MEND_R := RADIUS
const WARM := Color("#FFB347")
const LANTERN_GLB := "res://art/models/hand_lantern.glb"
const TaskLedger := preload("res://core/util/task_ledger.gd")

static var _lantern_scene: PackedScene

var _t := 0.0                   ## counts up to LIFE; the Kindling starts it below 0 for a longer ward (Long Wick, gear, charms)
var _age := 0.0                 ## seconds since it was planted, whatever _t started at (the rise, the flicker, the pulses)
var _life := LIFE               ## its whole burn, set when the dome is laid (_plant_fx)
var _light: OmniLight3D
var _totem: Node3D
var _pulses := 0
var _pulse_cd := WardFx.PULSE_EVERY


## One ward at a time: planting again replaces the old one.
static func plant(by: Player) -> LanternWard:
	if by == null or not by.is_inside_tree():
		return null
	var tree := by.get_tree()
	for old in tree.get_nodes_in_group(&"lantern_ward"):
		(old as Node).queue_free()
	var host := tree.current_scene
	if host == null:
		return null
	var w := LanternWard.new()
	w.position = _ground_below(by)       # before add_child: _ready spawns effects at its position
	host.add_child(w)
	by.ward_drain_left = drain_cap(by)
	return w


## The Gloom this cast may drain: DRAIN_SHARE of the gather over the Ward's recovery where he stands, DRAIN_MIN to DRAIN_CAP.
static func drain_cap(by: Player) -> float:
	var cd := 24.0
	var book := by.skills()
	var i := book.slot_of(&"ward") if book != null else -1
	if i >= 0:
		cd = book.slots[i].cooldown
	return clampf(DRAIN_SHARE * cd * by.gloom_rate_dark, DRAIN_MIN, DRAIN_CAP)


static func _ground_below(by: Player) -> Vector3:
	var from := by.global_position + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.exclude = [by.get_rid()]
	var hit := by.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else by.global_position


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its totem turns every rendered frame
	name = "LanternWard"
	add_to_group(&"lantern_ward")
	_ensure_shared()
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.light_energy = 0.0
	_light.omni_range = RADIUS
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 1.4
	_light.set_meta("light_class", "beacon")
	_light.position = Vector3(0.0, 1.3, 0.0)
	add_child(_light)
	# the totem: a lantern that rises out of the ground and hangs, turning
	_totem = Node3D.new()
	_totem.position = Vector3(0.0, 0.2, 0.0)
	add_child(_totem)
	if _lantern_scene:
		var model := _lantern_scene.instantiate() as Node3D
		if model:
			model.scale = Vector3.ONE * 1.6
			_totem.add_child(model)
	_light.reparent(_totem, false)
	_light.position = Vector3(0.0, 0.1, 0.0)
	# the whole look is the real-FX kit's (core/vfx/real/skills/ward_fx.gd): a dome of light with motes, cracks of light on the edge, the ripple
	_plant_fx.call_deferred()      # (after the cast that planted it has set its _t: L-1, 30 Nov)
	Sfx.chime("ward", global_position + Vector3.UP, 1.0)      # its own chime (WX-16: one ward_chime.wav served sixteen things)
	LightGrid.register(self, RADIUS, LightGrid.WARD, DRAIN)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_light, "light_energy", 3.2, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(_totem, "position:y", 1.35, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The dome, its light and its motes for the ward's whole burn. (L-1, 30 Nov) It was laid with LIFE (7 s) from _ready,
## before the Kindling's extension was set, so a Long Wick ward kept working for 3 s and more after its markers were gone;
## and the pulses waited for _t > 0.4, i.e. for the extension to be spent.
func _plant_fx() -> void:
	_life = LIFE - minf(_t, 0.0)
	WardFx.plant(global_position, RADIUS, _life, self)          # its circle goes with it when a new plant replaces it


func _process(delta: float) -> void:
	_t += delta
	_age += delta
	var fade := clampf((LIFE - _t) / 1.2, 0.0, 1.0)
	if _age > 0.35:
		_light.light_energy = 3.2 * fade * (1.0 + sin(_t * 11.0) * 0.05 + sin(_t * 17.3) * 0.04)
	_totem.rotation.y += delta * 0.9
	if _age > 0.6:
		_totem.position.y = 1.35 + sin(_age * 1.8) * 0.08
	_tick_mend(delta)
	_pulse_cd -= delta
	if _pulse_cd <= 0.0 and _age > 0.4:
		_pulse_cd += WardFx.PULSE_EVERY
		WardFx.pulse(global_position, RADIUS, _life, fade, _pulses)
		_pulses += 1
	if _t >= LIFE:
		WardFx.end(_totem.global_position)
		queue_free()


func _exit_tree() -> void:
	LightGrid.unregister(self)


## Edda's Hands (the Path capstone): the wanderer in the light mends (Skill.SpellGrowth.live "ward_mend", Wounds a second).
func _tick_mend(delta: float) -> void:
	var rate := float(Skill.SpellGrowth.live.get("ward_mend", 0.0))
	if rate <= 0.0 or _t >= LIFE:
		return
	if _mender == null or not is_instance_valid(_mender):
		_mender = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if _mender != null and _mender.wounds > 0.0 and _mender.global_position.distance_squared_to(global_position) <= MEND_R * MEND_R:
		_mend_acc += rate * delta
		if _mend_acc >= 0.5:                         # in half-Wound steps: a mend every frame would signal the plate every frame
			_mender.mend(_mend_acc)
			_mend_acc = 0.0


var _mender: Player
var _mend_acc := 0.0


## The lantern model read and decoded on a worker when the skill is made at load, so the first cast does not stall on it.
static func prefetch() -> void:
	if _lantern_scene == null and ResourceLoader.exists(LANTERN_GLB):
		TaskLedger.warm(LANTERN_GLB)


static func _ensure_shared() -> void:
	if _lantern_scene == null and ResourceLoader.exists(LANTERN_GLB):
		_lantern_scene = load(LANTERN_GLB) as PackedScene
