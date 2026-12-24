class_name PlayerInteraction
extends Node
## Interact sensor, the nearest usable thing and the use key.
## Part of Player (core/player/player.gd): Player owns this node and keeps its public surface;
## the state lives on Player unless declared here.

var player: Player

var _interact_near: Array[Interactable] = []
var _hold: Interactable = null      ## pressed on a thing with a second action: tap or hold decided on release / HOLD_ALT (SYS-9)
var _hold_t := 0.0

## Between a prompt's first action and its second (Interactable.can_alt): ui/hud.gd cuts the prompt here and draws the second
## action on its own key cap with a fill ring (30 Nov).
const HOLD_SEP := "      hold: "


func _init(p: Player) -> void:
	player = p


# --- Interaction -------------------------------------------------------------

func _setup_interact_sensor() -> void:
	var sense := Area3D.new()
	sense.name = "InteractSensor"
	sense.collision_layer = 0
	sense.collision_mask = Layers.INTERACT
	sense.monitoring = true
	sense.monitorable = false
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 3.2
	cs.shape = sph
	sense.add_child(cs)
	player.add_child(sense)
	sense.area_entered.connect(_on_interact_in)
	sense.area_exited.connect(_on_interact_out)
	Events.interact_hint.connect(_on_hint)


## A talk, a shop or a bag wiped the prompt as it opened: the scan says it again when he is back, though it is the same words.
func _on_hint(text: String) -> void:
	if text == "":
		player._hint = ""


func _on_interact_in(area: Area3D) -> void:
	var it := area.get_parent() as Interactable
	if it and not _interact_near.has(it):
		_interact_near.append(it)


func _on_interact_out(area: Area3D) -> void:
	var it := area.get_parent() as Interactable
	if it:
		_interact_near.erase(it)


func _scan_interactables() -> void:
	var best: Interactable = null
	var best_d := INF
	var i := 0
	while i < _interact_near.size():
		var it := _interact_near[i]
		if not is_instance_valid(it):
			_interact_near.remove_at(i)
			continue
		i += 1
		if not it.can_interact():
			continue
		var reach := it.interact_reach()
		if reach <= 0.0:
			reach = player.interact_range
		var d := player.global_position.distance_squared_to(it.global_position)
		var rank := d + (1e4 if it.yields_prompt() else 0.0)
		if d < reach * reach and rank < best_d and _seen(it):
			best_d = rank
			best = it
	player._interact_target = best
	_hold_tick(best)
	var hint := best.interact_text() if best else ""
	if hint != "" and best.can_alt():
		hint += HOLD_SEP + best.alt_text()
	if hint != player._hint:
		player._hint = hint
		Events.interact_hint.emit(hint)


## No wall between your chest and its chest: a person on the far side of the Keg's wall is not yours to nod at.
func _seen(it: Interactable) -> bool:
	if not player.is_inside_tree():
		return true
	var h := it.sight_height()
	var a := player.global_position + Vector3.UP * ((1.2 if h <= 1.0 else 1.65) * Player.BODY_SCALE)
	var b := it.global_position + Vector3.UP * h
	if a.distance_squared_to(b) < 0.64 or it.ignores_sight():
		return true
	var hit := player.locomotion._ray(a, b)
	return hit.is_empty() or (hit.position as Vector3).distance_to(b) < 0.7


## Nothing to use from here (hanging, climbing, hauled): the scan does not run then, and what he passed last could still be used.
func drop_target() -> void:
	player._interact_target = null
	_hold = null
	if player._hint != "":
		player._hint = ""
		Events.interact_hint.emit("")


func _try_interact() -> void:
	if is_instance_valid(player._interact_target) and player._interact_target.can_interact():
		if player._interact_target.can_alt():
			_hold = player._interact_target     # a tap or a hold: decided in _hold_tick
			_hold_t = 0.0
			return
		_act(player._interact_target, false)


func _act(it: Interactable, alt: bool) -> void:
	if alt:                                     # (the held action, a camp made at a fire, has a gesture of its own: camp_rite.gd)
		it.alt_interact(player)
		return
	match it.interact_feel():
		&"cast":
			player._visual.cast()               # fires, wards and bells take the staff's magic
		&"talk":
			player._visual.cast_pose(&"greet")  # people get a nod, not a spell in the face
		_:
			player._visual.cast_pose(&"reach")
	it.interact(player)


## How far a press on the prompt's thing has gone toward its second action, 0..1; 0 when nothing is held (ui/hud.gd's ring).
func hold_k() -> float:
	if not is_instance_valid(_hold):
		return 0.0
	return clampf(_hold_t / Interactable.HOLD_ALT, 0.0, 1.0)


## A press held on a thing with a second action (SYS-9): released before HOLD_ALT it is the tap (interact), held that long it
## is the second action. Walking off it, or it going out, drops the press.
func _hold_tick(best: Interactable) -> void:
	if _hold == null:
		return
	if not is_instance_valid(_hold) or _hold != best or player.input_locked:
		_hold = null
		return
	_hold_t += get_physics_process_delta_time()
	var down := Input.is_action_pressed("interact")
	if down and _hold_t < Interactable.HOLD_ALT:
		return
	var it := _hold
	_hold = null
	if not down and it.can_interact():
		_act(it, false)
	elif down and it.can_alt():
		_act(it, true)
