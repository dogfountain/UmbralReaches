extends Node
## Keeps the faces cheap: of every FaceRig in the night only the nearest few (FaceDirector.AWAKE, in front of the camera, within REACH
## metres) are live; the rest hold the pose the clip gave them (set_live(false) puts the bones back once and switches the modifier off).
## One per scene, made on first use by FaceBus.register, ranking at 4 Hz with a fixed scratch (no allocation per tick). A rig with
## `always` set (the dialogue's speaker, a cutscene actor) is live whatever its rank. No class_name:
## const Director := preload("res://core/face/face_director.gd")

const AWAKE := 4
const REACH := 28.0
const HOLD_BONUS := 2.5            ## a live rig keeps its place against one this much (metres) farther: no flicker at the edge
const EVERY := 0.25
const TickPhase := preload("res://core/util/tick_phase.gd")

static var _inst: Node = null

var _acc := 0.0
var _bd := PackedFloat32Array()
var _br: Array = []


static func ensure(from: Node) -> void:
	if _inst != null and is_instance_valid(_inst):
		return
	var d: Node = (load("res://core/face/face_director.gd") as GDScript).new()
	d.name = "FaceDirector"
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	_inst = d
	var tree := from.get_tree()
	if tree.current_scene != null:
		tree.current_scene.add_child.call_deferred(d)
	else:
		tree.root.add_child.call_deferred(d)


static func release() -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst.queue_free()
	_inst = null


func _ready() -> void:
	_bd.resize(AWAKE)
	_br.resize(AWAKE)
	_acc = TickPhase.first(self, EVERY)       # (30 Nov: a random phase and a reset to 0 broke the ticks rule: umbral-donts)


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _process(delta: float) -> void:
	_acc += delta
	if _acc < EVERY:
		return
	_acc = TickPhase.carry(_acc, EVERY)
	var cam := get_viewport().get_camera_3d()
	var rigs: Array = load("res://core/face/face_bus.gd").rigs()
	if cam == null:
		return
	var cp := cam.global_position
	var fwd := -cam.global_transform.basis.z
	_bd.fill(INF)
	_br.fill(null)
	for r in rigs:
		if not is_instance_valid(r) or r.host == null or not is_instance_valid(r.host):
			continue
		var off: Vector3 = r.host.global_position - cp
		var d := off.length()
		if d > REACH or (d > 3.0 and off.dot(fwd) < -0.1 * d):
			continue
		if r.live:
			d -= HOLD_BONUS
		# insertion into the K best (smallest d first)
		var i := AWAKE - 1
		if d >= _bd[i]:
			continue
		while i > 0 and d < _bd[i - 1]:
			_bd[i] = _bd[i - 1]
			_br[i] = _br[i - 1]
			i -= 1
		_bd[i] = d
		_br[i] = r
	for r in rigs:
		if is_instance_valid(r):
			r.live = r.always or _br.has(r)
