extends Node3D
## TELLS YOU CAN SEE IN THE DARK. The ground zones (danger_zone.gdshader) say where; this says who, and when.
## When a foe begins a cast (Events.enemy_cast_started):
##   the caster is lit from below in amber, the light swelling over the whole wind-up and pulsing fast in the last
##   quarter, so the eye is drawn to the one about to strike even at the edge of the screen (one shared, unshadowed
##   light: the caster nearest the wanderer holds it);
##   a ring closes on its feet over the cast time, amber for a tell, cold white-blue for one that can be interrupted
##   (the cue to answer it);
## and when a cast is broken (enemy_cast_ended, interrupted) a white snap: sparks, a ring, a flash. A cast that lands
## fades the light out in a blink. Cost: one omni, at most one ring per cast.

const Reg := preload("res://core/world/night_life/night_registry.gd")
const Access := preload("res://ui/access.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")

const AMBER := Color(1.0, 0.62, 0.2)
const COLD := Color(0.7, 0.88, 1.0)

var _light: OmniLight3D
var _casts: Array[Dictionary] = []         ## the wind-ups running now: {e: Node3D, dur, t, cold}
var _held := {}                             ## the one of them the light stands under ({}: none)
var _land_budget := 3.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_light = OmniLight3D.new()
	_light.name = "TellLight"
	_light.shadow_enabled = false
	_light.omni_range = 7.0
	_light.omni_attenuation = 1.2
	_light.light_energy = 0.0
	_light.light_volumetric_fog_energy = 0.6
	_light.set_meta("light_class", "player_orb")
	_light.visible = false
	add_child(_light)
	Events.enemy_cast_started.connect(_on_start)
	Events.enemy_cast_ended.connect(_on_end)


func _on_start(enemy: Node, _cast: String, time: float, interruptible: bool) -> void:
	if not Reg.enabled or not (enemy is Node3D) or time <= 0.05:
		return
	var e := enemy as Node3D
	_drop(e)
	_casts.append({"e": e, "dur": time, "t": 0.0, "cold": interruptible})
	var col := _tell(interruptible)
	Vfx.ring(e.global_position, 2.6, Color(col.r * 1.8, col.g * 1.8, col.b * 1.8), time, 0.09)


static func _tell(cold: bool) -> Color:
	return Access.telegraph(COLD if cold else AMBER)          # the colour-blind palette moves the amber tell to violet


func _drop(e: Node) -> void:
	for i in range(_casts.size() - 1, -1, -1):
		if not is_instance_valid(_casts[i].e) or _casts[i].e == e:
			_casts.remove_at(i)


## The light goes to the caster nearest the wanderer, and stays with it until another is well nearer or it is done.
func _hold() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var at := p.global_position if p != null else global_position
	var best := {}
	var bd := INF
	for c in _casts:
		var d := (c.e as Node3D).global_position.distance_to(at) * (0.75 if is_same(c, _held) else 1.0)
		if d < bd:
			bd = d
			best = c
	if is_same(best, _held):
		return
	_held = best
	if _held.is_empty():
		return
	_light.light_color = _tell(_held.cold)
	_light.global_position = (_held.e as Node3D).global_position + Vector3(0.0, 0.25, 0.0)
	_light.reset_physics_interpolation()


## What a cast that was not broken does where it lands, by the shape of the ground it was shown to hit (SpellFx.danger marks
## each zone with when it lands): a lane is a streak of dust down it, a disc or a cone a ring as wide as it is, with a
## ground-hugging cloud under a broad one; a cast with no ground of its own (a hurled thing, a hymn) a small ring at the
## foe. Three a second at most.
func _landing(e: Node3D) -> void:
	var p := e.global_position
	var dust := Color(0.4, 0.36, 0.32, 0.55)
	var warm := Access.telegraph(Color(2.0, 1.2, 0.6))
	var now := Time.get_ticks_msec()
	var zone: Node3D = null
	var bd := 25.0
	for n: Node in get_tree().get_nodes_in_group(&"danger_zone"):
		var z := n as Node3D
		if z != null and absi(int(z.get_meta(&"lands", 0)) - now) < 400:
			var d := z.global_position.distance_to(p)
			if d < bd:
				bd = d
				zone = z
	if zone == null:
		var fwd := -e.global_basis.z * Vector3(1.0, 0.0, 1.0)
		Vfx.ring(p + (fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD) * 1.2, 1.8, warm, 0.35, 0.09)
		return
	var c := zone.global_position
	var half := zone.global_basis.get_scale()                # its half size: a zone is a 2 m plane stretched
	var ahead := -zone.global_basis.z.normalized()
	if bool(zone.get_meta(&"lane", false)):
		NightFx.burst(c - ahead * half.z * 0.6 + Vector3(0.0, 0.2, 0.0), dust, "dust", ahead)
		return
	var r := half.x
	if float(zone.get_meta(&"half_angle", PI)) < PI - 0.01:
		c += ahead * r * 0.55
		r *= 0.55
	Vfx.ring(c, clampf(r, 1.2, 9.0), warm, clampf(0.3 + 0.06 * r, 0.35, 0.8), 0.12)
	if r > 2.5:
		NightFx.burst(c + Vector3(0.0, 0.2, 0.0), dust, "dust")


func _on_end(enemy: Node, _cast: String, interrupted: bool) -> void:
	if not Reg.enabled or not is_instance_valid(enemy) or not (enemy is Node3D):
		_drop(enemy)
		return
	if not interrupted and _land_budget >= 1.0:
		_land_budget -= 1.0
		_landing(enemy as Node3D)
	elif interrupted and not _held.is_empty() and is_same(_held.e, enemy):
		var p := (enemy as Node3D).global_position
		NightFx.burst(p + Vector3(0.0, 1.0, 0.0), Color(1.6, 1.9, 2.4), "snap")
		Vfx.ring(p, 3.2, Color(1.6, 1.9, 2.4), 0.35, 0.12)
		Vfx.light(p + Vector3(0.0, 1.0, 0.0), COLD, 2.4, 6.0, 0.2, 2)
	_drop(enemy)


## The light follows the caster on the physics tick, so the engine interpolates it with the body it stands under.
func _physics_process(_delta: float) -> void:
	if not _held.is_empty() and is_instance_valid(_held.e):
		_light.global_position = (_held.e as Node3D).global_position + Vector3(0.0, 0.25, 0.0)


func _process(delta: float) -> void:
	_land_budget = minf(3.0, _land_budget + delta * 3.0)
	if not _casts.is_empty():
		for i in range(_casts.size() - 1, -1, -1):
			var c := _casts[i]
			c.t = float(c.t) + delta
			if not is_instance_valid(c.e) or not (c.e as Node).is_inside_tree() or float(c.t) > float(c.dur) + 0.3:
				_casts.remove_at(i)
		_hold()
	elif not _held.is_empty():
		_held = {}
	if _held.is_empty() or not Reg.enabled:
		if not _light.visible:
			return                                # (30 Nov: idle between fights, it set two light properties every frame)
		_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 14.0)
		_light.visible = _light.light_energy > 0.02
		return
	var t := float(_held.t)
	var u := clampf(t / float(_held.dur), 0.0, 1.0)
	var pulse := 1.0
	if u > 0.75:
		pulse = 1.0 - (0.35 - 0.35 * sin(t * 38.0)) * Access.flash()           # Reduce Flashes: the last-quarter flicker is shallow
	_light.visible = true
	_light.light_energy = (0.4 + 2.6 * u * u) * pulse * (1.3 if bool(_held.cold) else 1.0)
