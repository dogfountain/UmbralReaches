extends RefCounted
## The seam between the rest of the game and the faces (core/face): a registry of the FaceRigs by the node they were fitted to, and the
## calls the voices, the dialogue and the cutscene director make. Nothing here holds a node but weakly (by instance id); a rig leaves the
## registry when its host leaves the tree. A static class: no class_name (project rule): const FaceBus := preload("res://core/face/face_bus.gd")
##
## Voices:    FaceBus.syllable(player, vol_add, pace)   npc_voice.syllable calls it for every babbled syllable: the speaker's mouth,
##                                                      brows and hands follow the same rhythm the ear hears (no second timer)
## Dialogue:  FaceBus.set_talker(npc, listener)         the speaker looks at the wanderer, babbles with the voice, gestures; kept awake
##            FaceBus.clear_talker()                    through the dialogue's pause; closing the box calls it
## Cutscenes: FaceBus.cue(actor, "look", target) ...    the actor's face and hands by name (CUES below); true when the actor has a face
##   look       a Node3D, a Vector3 point, "player" (the wanderer), or null/"ahead"      look_away   a glance aside and back
##   speak      seconds of babble with no audio                                           stop        be quiet
##   emote      "fear" or ["fear", 0.8, 3.0] (name, intensity, seconds held; -1 stays)    blink       one blink now
##   gesture    a kind 0..3 or [side, kind, amp]  (0 beat, 1 palm turned, 2 open, 3 flick)
##   hold       [side, "staff"|"lantern"|"tool"|"weapon"|"none"]    side 0 left, 1 right, 2 both     pose  [side, "point"] or [side, ""]
##   state      the body's state ("attack", "hurt", "idle" ...) for the free hands

const Director := preload("res://core/face/face_director.gd")

const CUES: Array[String] = ["look", "look_away", "speak", "stop", "emote", "blink", "gesture", "hold", "pose", "state"]

static var _by_host := {}          # host instance id -> rig
static var _rigs: Array = []
static var _talker: Variant = null


static func register(host: Node, rig: Node) -> void:
	_by_host[host.get_instance_id()] = rig
	if not _rigs.has(rig):
		_rigs.append(rig)
	var cb := _on_host_exit.bind(host, rig)
	if not host.tree_exiting.is_connected(cb):
		host.tree_exiting.connect(cb, CONNECT_ONE_SHOT)
	Director.ensure(host)


static func _on_host_exit(host: Node, rig: Node) -> void:
	_by_host.erase(host.get_instance_id())
	_rigs.erase(rig)
	if _talker == rig:
		_talker = null


## The rigs now registered (the director ranks them). Do not modify.
static func rigs() -> Array:
	return _rigs


## The face fitted to `n` or one of its ancestors (up to four up), or null.
static func of(n: Node) -> Node:
	var k := 0
	while n != null and k < 5:
		var r: Variant = _by_host.get(n.get_instance_id())
		if r != null and is_instance_valid(r):
			return r
		n = n.get_parent()
		k += 1
	return null


## One syllable of voice from `player` (an AudioStreamPlayer under the speaker, or the dialogue's own 2D one).
static func syllable(player: Node, vol_add := 0.0, pace := 1.0) -> void:
	if _by_host.is_empty() or player == null:
		return
	var r: Variant = of(player)
	if r == null and _talker != null and is_instance_valid(_talker) and player.get_parent() is CanvasLayer:
		r = _talker
	if r == null:
		return
	r.pulse(0.13 / maxf(pace, 0.3), clampf(0.62 + vol_add * 0.07, 0.3, 1.0), clampf(vol_add / 3.0, 0.0, 1.0))


## The dialogue's speaker: it looks at `listener`, talks with the voice, and stays awake through the box's pause.
static func set_talker(npc: Node, listener: Node3D = null) -> void:
	clear_talker()
	var r := of(npc)
	if r == null:
		return
	_talker = r
	r.set_awake(true)
	r.talking = true
	r.look_at_node(listener if listener != null else _player(npc))
	if r.hands != null:
		r.hands.set_state("talk")


static func clear_talker() -> void:
	if _talker != null and is_instance_valid(_talker):
		_talker.talking = false
		_talker.set_awake(false)
		_talker.look_ahead()
		if _talker.hands != null:
			_talker.hands.set_state("idle")
	_talker = null


static func talker() -> Node:
	return _talker if _talker != null and is_instance_valid(_talker) else null


static func _player(n: Node) -> Node3D:
	return n.get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


## A cutscene cue by name for `actor` (its face rig is found on it or an ancestor). False when it has no face or the cue is unknown.
static func cue(actor: Node, what: String, arg: Variant = null) -> bool:
	var r: Variant = of(actor)
	if r == null:
		return false
	match what:
		"look":
			if arg is Node3D:
				r.look_at_node(arg)
			elif arg is Vector3:
				r.look_at_point(arg)
			elif arg is String and arg == "player":
				r.look_at_node(_player(actor))
			else:
				r.look_ahead()
		"look_away":
			r.glance_away()
		"speak":
			r.speak_for(float(arg) if arg != null else 2.0)
		"stop":
			r.shut_up()
		"emote":
			if arg is Array:
				r.emote(String(arg[0]), float(arg[1]) if arg.size() > 1 else 1.0, float(arg[2]) if arg.size() > 2 else -1.0)
			else:
				r.emote(String(arg))
		"blink":
			r.blink_now()
		"gesture":
			if r.hands == null:
				return false
			if arg is Array:
				r.hands.gesture(int(arg[0]), int(arg[1]), float(arg[2]) if arg.size() > 2 else 0.6)
			else:
				r.hands.gesture(2, int(arg) if arg != null else 0, 0.6)
		"hold":
			if r.hands == null or not arg is Array:
				return false
			r.hands.hold(int(arg[0]), String(arg[1]))
		"pose":
			if r.hands == null or not arg is Array:
				return false
			if String(arg[1]) == "":
				r.hands.clear_pose(int(arg[0]))
			else:
				r.hands.pose(int(arg[0]), String(arg[1]))
		"state":
			if r.hands == null:
				return false
			r.hands.set_state(String(arg))
		_:
			return false
	return true


## Drop every reference (the night's teardown; statics outlive the scene).
static func release() -> void:
	_by_host.clear()
	_rigs.clear()
	_talker = null
	Director.release()
