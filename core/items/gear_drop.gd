extends Node3D
## A piece of gear lying where it fell (gear_runtime.gd lays it): a thin shaft of light in the
## piece's rarity colour, tall for the rare ones, with a few motes rising. Walk through it (it drifts
## to you inside a few metres) and it goes in the satchel. A drop the world frees before you reach
## it (an area streamed out, the night left) is kept anyway: gear is never lost. A save lists what lies on the ground
## (gear_runtime.gd ground()), so a quit before you reach it keeps it too. Load by path.

const GearDB := preload("res://core/items/gear_db.gd")
const TAKE_R := 1.3
const DRIFT_R := 4.5
const SETTLE_S := 0.7
const SAME_LEVEL := 1.2                ## metres of height between drop and wanderer past which it neither drifts nor is taken
const LIVE_CAP := 24                  ## drops on the ground at once: past it the oldest is banked (never lost)
const NAP_R := 60.0                   ## farther than this from the wanderer a drop sleeps (no particles, no _process)
const NAP_CHECK_S := 0.5

var piece: Dictionary = {}
var _t := 0.0
var _taken := false
var _beam: MeshInstance3D
var _motes: GPUParticles3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # it drifts to the wanderer and turns every rendered frame
	add_to_group("gear_drop")
	var r := int(piece.get("rarity", 0))
	var col := GearDB.rarity_color(r)
	var h := 1.4 + 0.7 * float(r)
	var mat := ProcMesh.glow_mat(Color(col.r * 1.6, col.g * 1.6, col.b * 1.6, 0.55))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam = ProcMesh.mesh(self, "Beam", ProcMesh.cyl(0.035, 0.07, h, 8), mat, Vector3(0, h * 0.5, 0), Vector3.ZERO, false)
	var core := ProcMesh.glow_mat(Color(col.r * 2.4, col.g * 2.4, col.b * 2.4))
	ProcMesh.mesh(self, "Mote", ProcMesh.sphere(0.07, 0.14, 8, 4), core, Vector3(0, 0.25, 0), Vector3.ZERO, false)
	var motes := Vfx.emitter(Color(col.r * 2.0, col.g * 2.0, col.b * 2.0), {"count": 8 + 4 * r, "life": 1.2, "speed": Vector2(0.2, 0.6), "size": 0.03, "gravity": -0.6, "radius": 0.15})
	motes.name = "Motes"
	add_child(motes)
	motes.emitting = true
	_motes = motes
	# r33 loot: the piece's name hangs over the shaft in its quality colour (WoW's ground names)
	var lab := Label3D.new()
	lab.name = "Name"
	lab.text = String(piece.get("name", ""))
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.font_size = 36
	lab.pixel_size = 0.004
	lab.outline_size = 9
	lab.modulate = col.lightened(0.15)
	lab.position = Vector3(0, h + 0.2, 0)
	lab.visibility_range_end = 18.0
	add_child(lab)
	var nap := Timer.new()
	nap.name = "Nap"
	nap.wait_time = NAP_CHECK_S
	nap.timeout.connect(_nap_check)
	add_child(nap)
	nap.start()
	_cap_live()


## Far from the wanderer a drop sleeps: no particles, no per-frame turn. Woken when he comes back.
func _nap_check() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null or _taken:
		return
	var near := p.global_position.distance_squared_to(global_position) <= NAP_R * NAP_R
	if near == is_processing():
		return
	set_process(near)
	_motes.emitting = near
	_beam.visible = near


## Over LIVE_CAP, the oldest drops are banked through _exit_tree (store), so nothing is lost.
func _cap_live() -> void:
	var live: Array[Node] = []
	for n: Node in get_tree().get_nodes_in_group("gear_drop"):
		if not n.has_meta("culled"):
			live.append(n)
	live.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())     # oldest first (30 Nov)
	while live.size() > LIVE_CAP:
		var old: Node = live.pop_front()
		old.set_meta("culled", true)
		old.queue_free()


func _process(delta: float) -> void:
	_t += delta
	if _beam:
		_beam.rotation.y += delta * 0.8
		_beam.scale = Vector3.ONE * (1.0 + 0.06 * sin(_t * 3.0))
	if _taken or _t < SETTLE_S:
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return
	var to := p.global_position - global_position
	if absf(to.y) > SAME_LEVEL:
		return                                    # (30 Nov, L-26: it drifted to him through floors and was taken through them)
	to.y = 0.0
	var d := to.length()
	if d <= TAKE_R:
		take()
	elif d <= DRIFT_R:
		global_position += to.normalized() * minf(d, delta * 6.0)     # along the ground only


func take() -> void:
	if _taken:
		return
	_taken = true
	var GearRuntime: GDScript = load("res://core/items/gear_runtime.gd")
	Events.toast.emit(String(GearRuntime.call("store", piece)))
	queue_free()


func _exit_tree() -> void:
	if Travel.leaving or Travel.forced_title:
		return                                    # the game or the run is closing: the save lists this piece, and the next Continue puts it in the satchel
	if not _taken and not piece.is_empty():
		_taken = true
		var GearRuntime: GDScript = load("res://core/items/gear_runtime.gd")
		var line := String(GearRuntime.call("store", piece))
		if has_meta("culled") and line != "":       # (30 Nov: banked, or salvaged by a full bag, without a word)
			Events.toast.emit(line)
