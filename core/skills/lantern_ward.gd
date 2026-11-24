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
const DRAIN_CAP := 25.0         ## at most this much Gloom drained per cast
const WARM := Color("#FFB347")
const LANTERN_GLB := "res://art/models/hand_lantern.glb"
const SFX_CHIME := "res://art/audio/ward_chime.wav"

static var _lantern_scene: PackedScene

var _t := 0.0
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
	by.ward_drain_left = DRAIN_CAP
	return w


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
	WardFx.plant(global_position, RADIUS, LIFE)
	Sfx.play(SFX_CHIME, global_position + Vector3.UP, 1.0)
	LightGrid.register(self, RADIUS, LightGrid.WARD, DRAIN)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_light, "light_energy", 3.2, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(_totem, "position:y", 1.35, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t += delta
	var fade := clampf((LIFE - _t) / 1.2, 0.0, 1.0)
	if _t > 0.35:
		_light.light_energy = 3.2 * fade * (1.0 + sin(_t * 11.0) * 0.05 + sin(_t * 17.3) * 0.04)
	_totem.rotation.y += delta * 0.9
	if _t > 0.6:
		_totem.position.y = 1.35 + sin(_t * 1.8) * 0.08
	_pulse_cd -= delta
	if _pulse_cd <= 0.0 and _t > 0.4:
		_pulse_cd += WardFx.PULSE_EVERY
		WardFx.pulse(global_position, RADIUS, LIFE, fade, _pulses)
		_pulses += 1
	if _t >= LIFE:
		WardFx.end(_totem.global_position)
		queue_free()


func _exit_tree() -> void:
	LightGrid.unregister(self)


## The lantern model read and decoded on a worker when the skill is made at load, so the first cast does not stall on it.
static func prefetch() -> void:
	if _lantern_scene == null and ResourceLoader.exists(LANTERN_GLB):
		ResourceLoader.load_threaded_request(LANTERN_GLB)


static func _ensure_shared() -> void:
	if _lantern_scene == null and ResourceLoader.exists(LANTERN_GLB):
		_lantern_scene = load(LANTERN_GLB) as PackedScene
