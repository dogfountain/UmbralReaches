extends WardTarget
## A task step that walks somebody (story; no class_name): kind "escort" with a `path` of points.
## The quest runner (quest_runner.gd) adds one while the step is current and frees it when the step
## moves on. A villager-rig walker follows `path` at a walking pace:
##   - it stops when the wanderer is further than FAR, or while a foe is close (it is under attack),
##   - the foes sent at it (Enemy.ward) go for it and wound it with their real blows (WardTarget);
##     a foe the wanderer hits, or one she comes close to, turns on her instead; the small frame
##     shows its health,
##   - an `ambush` ({waypoint index: {"kinds": [...], "n": 3}}) puts foes in its way as it reaches a point,
##   - it falls: after a pause it stands again at the last waypoint it reached (the task never
##     dead-ends), the ambush there waiting again,
##   - the last point reached ends the step (`arrived`).
## The checkpoint is kept in the task's save dictionary by the runner, so a reload resumes there.
## Step data: path [Vector2], hp, label (the frame's title), rig (villager_rig options), ambush.

signal arrived
signal reached(checkpoint: int)

const Kit := preload("res://core/story/encounter_kit.gd")
const Rig := preload("res://core/life/village/villager_rig.gd")
const Life := preload("res://core/npc/npc_life.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const SPEED := 1.55            ## m/s: a walking pace the wanderer can keep beside
const FAR := 14.0              ## the wanderer further than this: it stops and waits
const GAP := 5.0               ## a foe inside this: it is under attack, it stops
const REGEN := 0.6             ## hp a second when nothing is near
const WP_R := 1.1
const DOWN_S := 4.0
const SINK_S := 0.7            ## going down on his knees, and up off them again
const FRAME_R := 40.0          ## the frame is up while the wanderer is this near
const SCAN_S := 0.25
const LAMP_E := 0.85
const DEFAULT_RIG := {"seed": 7101, "sex": "m", "age": "adult", "garment": "coat", "hat": "brim", "hair": "short", "beard": "short"}

var quest := ""
var step: Dictionary = {}
var path: Array[Vector2] = []
var next_wp := 1               ## index of the point it walks to
var checkpoint := 0            ## index of the last point reached
var down := 0.0                ## seconds until it stands again (> 0 = fallen)
var waiting := false           ## stopped because the wanderer is far
var attacked := 0.0            ## seconds left of "under attack"
var done := false
var falls := 0                 ## times it has fallen (tests)
var walked := 0.0
var foes: Array[Enemy] = []
var rig: Rig
var _frame: Dictionary = {}
var _ambushed := {}
var _scan_t := 0.0
var _gait := 0.0
var _amt := 0.0
var _told_wait := true         ## the wanderer knows it is waiting for her (not said before she has once been beside it)
var _lantern := false
var _lamp: OmniLight3D
var _sink := 0.0               ## 0 on its feet .. 1 down over its knees
var _over := false             ## the step has moved on: only its last foes are left (leave)
var _player: Node3D


## Set the step in before adding to the tree. `from` = the checkpoint to stand at.
func setup(qid: String, stp: Dictionary, from := 0) -> void:
	quest = qid
	step = stp
	for p: Variant in stp.get("path", []):
		path.append(p as Vector2)
	max_hp = float(stp.get("hp", 24.0)) * (Kit.toughness(path[0]) if not path.is_empty() else 1.0)
	hp = max_hp
	checkpoint = clampi(from, 0, maxi(path.size() - 2, 0))
	next_wp = checkpoint + 1
	name = "Escort_" + qid


func _ready() -> void:
	add_to_group("escort")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var opts: Dictionary = (step.get("rig", DEFAULT_RIG) as Dictionary).duplicate()
	opts["name"] = quest
	rig = Rig.create(opts) as Rig
	add_child(rig)
	_lantern = String(opts.get("l", "")) == "lantern"
	if _lantern:
		_lamp = OmniLight3D.new()
		_lamp.name = "LanternLight"
		_lamp.light_color = Color(1.0, 0.64, 0.32)
		_lamp.light_energy = LAMP_E
		_lamp.omni_range = 5.5
		_lamp.omni_attenuation = 1.2
		_lamp.shadow_enabled = false
		_lamp.position = Vector3(-0.3, 0.9, -0.2)
		_lamp.set_meta(&"light_class", &"realm")
		add_child(_lamp)
	_frame = Kit.make_frame(String(step.get("label", "Escort")), max_hp)
	add_child(_frame.layer as Node)
	_stand_at(checkpoint)


func _exit_tree() -> void:
	Kit.clear_foes(foes)


## The step has moved on (as defend.gd leave): the walker is gone, and this node goes with the last of the foes.
func leave() -> void:
	if _over:
		return
	_over = true
	remove_from_group("escort")
	Kit.let_go(foes, done)
	for c: Node in get_children():
		if not (c is Enemy):
			c.queue_free()


func _stand_at(i: int) -> void:
	var p := path[clampi(i, 0, path.size() - 1)]
	global_position = Vector3(p.x, Kit.ground_y(self, p.x, p.y), p.y)
	if not Phys.open():
		Phys.at_tick(_stand_at.bind(i))          # stood on the terrain's heights now, on the floor by ray at the tick
	if i + 1 < path.size():
		var d := path[i + 1] - p
		rotation.y = atan2(-d.x, -d.y)


func ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0)


func _process(delta: float) -> void:
	tick(delta)


## One step of time (the test drives this directly).
func tick(delta: float) -> void:
	if _over and not get_children().any(func(c: Node) -> bool: return c is Enemy):
		queue_free()
	if done or _over or path.size() < 2:
		return
	if down > 0.0:
		down -= delta
		_sink = move_toward(_sink, 1.0, delta / SINK_S)
		_pose_down()
		if down <= 0.0:
			_revive()
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = TickPhase.next(_scan_t, SCAN_S)
		_scan(SCAN_S)
		var by := _wanderer()
		Kit.show_frame(_frame, by == null or Vector2(by.global_position.x - global_position.x, by.global_position.z - global_position.z).length() < FRAME_R)
	attacked = maxf(attacked - delta, 0.0)
	hurt_t += delta
	var pl := _wanderer()
	waiting = pl != null and Vector2(pl.global_position.x - global_position.x, pl.global_position.z - global_position.z).length() > FAR
	if waiting and not _told_wait:
		_told_wait = true
		Events.toast.emit("%s waits for you." % String(step.get("label", "The walker")))
	elif not waiting:
		_told_wait = false
	if down > 0.0:
		return                                   # (it fell on this scan)
	var low := _sink > 0.0
	_sink = move_toward(_sink, 0.0, delta / SINK_S)
	var moving := not waiting and attacked <= 0.0 and _sink <= 0.0
	if moving:
		_advance(delta)
	_amt = move_toward(_amt, 1.0 if moving else 0.0, delta * 4.0)
	if low:
		_pose_down()
	else:
		_pose()
	_show()


func _wanderer() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	return _player


func _advance(delta: float) -> void:
	var to := path[next_wp]
	var here := Vector2(global_position.x, global_position.z)
	var d := to - here
	if d.length() <= WP_R:
		_reached(next_wp)                        # (at once: only its ambush waits for the physics window, _ambush_due)
		return
	var sv := d.normalized() * minf(SPEED * delta, d.length())
	var nx := here + sv
	global_position = Vector3(nx.x, _late.ground(1, _walk_y, nx.x, nx.y, global_position.y, 1.0), nx.y)   # (not the floor of where it fell)
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.y), minf(1.0, delta * 6.0))
	walked += sv.length()
	_gait = fposmod(_gait + sv.length() / 1.35, 1.0)


@onready var _late := PhysLate.new(self)    ## the walker's ground each rendered frame: from the latest tick off it


func _walk_y(x: float, z: float) -> float:
	return Kit.walk_y(self, x, z)


func _reached(i: int) -> void:
	checkpoint = i
	reached.emit(i)
	if i >= path.size() - 1:
		done = true
		Events.toast.emit("%s has come to the end of the road." % String(step.get("label", "The walker")))
		arrived.emit()
		return
	next_wp = i + 1
	var amb: Dictionary = step.get("ambush", {})
	if amb.has(i) and not _ambushed.has(i):
		_ambushed[i] = true
		_ambush_q.append(i)
		Phys.at_tick(_ambush_due)


## Waypoints reached whose ambush has not risen yet. It rises on ground found by ray, so in the physics window: at once
## single-threaded; with physics on its own thread on the next physics tick (the walk itself moved on at the waypoint:
## a walker ticked with no frame between, the quest test's, came to the end of its road).
var _ambush_q: Array[int] = []
var _rearm := false            ## the fall came after the checkpoint's ambush rose: it rises again on the revive


func _ambush_due() -> void:
	var due := _ambush_q.duplicate()
	_ambush_q.clear()
	if done or down > 0.0 or not is_inside_tree():
		return
	for i: int in due:
		var a: Dictionary = (step.get("ambush", {}) as Dictionary)[i]
		var ahead := path[mini(i + 1, path.size() - 1)] - path[i]
		var a0 := atan2(ahead.y, ahead.x) - 0.9
		foes.append_array(Kit.spawn_ring(self, a.get("kinds", ["wretch"]), int(a.get("n", 2)), global_position, 8.0, a0, quest, 1.8, self))
		Events.toast.emit("Something is in the road ahead.")


func _scan(dt: float) -> void:
	Kit.prune(foes)
	var near := Kit.foes_near(get_tree(), global_position, GAP)
	if not near.is_empty():
		attacked = 1.5
	elif hurt_t > 3.0:
		hp = minf(hp + REGEN * dt, max_hp)
	if hp <= 0.0:
		_fall()


## Threat target: down, or at the road's end, it draws no foe.
func threat_alive() -> bool:
	return hp > 0.0 and down <= 0.0 and not done


func _on_blow(_from: Node) -> void:
	attacked = 1.5


func _fall() -> void:
	falls += 1
	down = DOWN_S
	Kit.let_go(foes, false)
	_rearm = _ambushed.has(checkpoint)
	_ambushed.erase(checkpoint)
	_show()
	Events.toast.emit("%s has fallen. They get up again at the last waymark." % String(step.get("label", "The walker")))


func _revive() -> void:
	hp = max_hp
	attacked = 0.0
	next_wp = checkpoint + 1
	# the dark closes over it where it lies, and it gets up off its knees at the waymark
	Vfx.burst(global_position + Vector3.UP * 0.6, Color(0.03, 0.02, 0.05, 0.8), {"count": 26, "life": 1.4, "speed": Vector2(0.3, 1.4), "size": 0.32, "gravity": 0.9, "radius": 0.45, "additive": false, "turbulence": true})
	_stand_at(checkpoint)
	# (14 Dec: code audit) "the ambush there waiting again": the fall erased it from _ambushed, but only _reached rises an
	# ambush and the walker stands up already past that point, so it never came. The one that met it there rises again.
	if _rearm:
		_rearm = false
		_ambushed[checkpoint] = true
		_ambush_q.append(checkpoint)
		Phys.at_tick(_ambush_due)


func _show() -> void:
	(_frame.bar as ProgressBar).value = hp
	var nm := String(step.get("label", "Escort"))
	(_frame.label as Label).text = nm + ("  (down)" if down > 0.0 else "  (waits)" if waiting else "")


func _pose() -> void:
	var r := rig
	r.reset()
	var drop := Life.walk_legs(r, _gait, _amt, 0.36, 0.88, 0.02 * r.k)
	var sw := cos(TAU * _gait) * _amt * 0.3
	r.q(5, Quaternion(Vector3.RIGHT, -sw))
	r.q(6, Quaternion(Vector3.RIGHT, 0.2))
	if _lantern:
		r.hold(1, Vector3(-0.24, 0.8 + 0.02 * absf(sw), -0.14 + 0.05 * sw) * r.k, Vector3(0, 0, -1), Vector3(0, -1, 0))
	else:
		r.q(8, Quaternion(Vector3.RIGHT, sw))
		r.q(9, Quaternion(Vector3.RIGHT, 0.2))
	if attacked > 0.0:
		r.q(3, Quaternion(Vector3.RIGHT, -0.15))
	rig.position = Vector3(0.0, drop, 0.0)
	r.apply()
	r.update_glow()


## Down over its knees by `_sink`, its light with it.
func _pose_down() -> void:
	var r := rig
	var s := smoothstep(0.0, 1.0, _sink)
	r.reset()
	for side in 2:
		r.q(11 + side * 2, Quaternion(Vector3.RIGHT, 0.1 * s))
		r.q(12 + side * 2, Quaternion(Vector3.RIGHT, -1.52 * s))
		r.q(5 + side * 3, Quaternion(Vector3.RIGHT, 0.55 * s))
	r.q(1, Quaternion(Vector3.RIGHT, -0.6 * s))
	r.q(2, Quaternion(Vector3.RIGHT, -0.35 * s))
	r.q(3, Quaternion(Vector3.RIGHT, -0.45 * s))
	rig.position = Vector3(0.0, -((r.rests[12] as Vector3).y - 0.05 * r.k) * Rig.SCALE * s, 0.0)
	r.apply()
	r.update_glow()
	if _lamp != null:
		_lamp.light_energy = LAMP_E * (1.0 - s)
	if r.glow != null:
		r.glow.visible = s < 0.5
