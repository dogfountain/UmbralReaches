class_name AreaStreamer
extends Node
## Loads areas near the player, frees them far away. An area is a script (an Area subclass)
## or a PackedScene path. Hysteresis (load_r < unload_r) stops a player on the boundary from
## thrashing; `y_max` keeps an area out until the player is below that height (no area uses it now: the Ossuary, the one
## streamed area, moved from under the old rift to the Waiting Field on 14 Nov).
## Respawns into a not-yet-loaded area load it synchronously before the body can fall.

const TICK := 0.25

## {id, source: String (res path to .gd or .tscn), anchor: Vector3, load_r, unload_r, y_max, keep}
## keep: once loaded it stays (never unloaded); when every area is kept and loaded the 4 Hz look stops (respawns still sync).
var table: Array[Dictionary] = []
var _live: Dictionary = {}       # id -> Area
var _t := 0.0
var _failed: Dictionary = {}     # id -> true: a source that would not load is not retried every tick


static func attach(zone: Node3D, entries: Array[Dictionary]) -> AreaStreamer:
	var s := AreaStreamer.new()
	s.name = "AreaStreamer"
	s.table = entries
	zone.add_child(s)
	return s


func _ready() -> void:
	Events.respawned.connect(func(at: Vector3) -> void: _sync(at, true))
	var p := _player()
	if p:
		_sync(p.global_position, true)


func _process(delta: float) -> void:
	_t += delta
	if _t < TICK:
		return
	_t = 0.0
	var p := _player()
	if p:
		_sync(p.global_position, false)
		if _all_kept():
			set_process(false)                       # every area loaded for good: nothing left to stream at 4 Hz (perf audit PERF-15)


func _all_kept() -> bool:
	for e in table:
		if not bool(e.get("keep", false)) or live(String(e.id)) == null:
			return false
	return true


func live(id: String) -> Area:
	var a: Area = _live.get(id)
	return a if is_instance_valid(a) else null


func _sync(pos: Vector3, force: bool) -> void:
	for e in table:
		var id: String = e.id
		var d := Vector2(pos.x - (e.anchor as Vector3).x, pos.z - (e.anchor as Vector3).z).length()
		var below: bool = pos.y <= float(e.get("y_max", INF))
		var want := d < float(e.load_r) and below
		var a := live(id)
		if a == null and not _failed.has(id) and (want or (force and d < float(e.load_r) * 1.2)):
			_load(e, force)
		elif a != null and d > float(e.unload_r) and not bool(e.get("keep", false)):
			_live.erase(id)
			a.queue_free()


func _load(e: Dictionary, force := false) -> void:
	var src: String = e.source
	var node: Node = null
	var res: Resource = load(src) if ResourceLoader.exists(src) else null
	if res is PackedScene:
		node = (res as PackedScene).instantiate()
	elif res is GDScript and (res as GDScript).can_instantiate():
		node = (res as GDScript).new()
	var a := node as Area
	if a == null:
		push_error("AreaStreamer: %s is missing or not an Area; area '%s' stays unloaded" % [src, e.id])
		_failed[e.id] = true
		if node != null:
			node.free()
		return
	a.area_id = e.id
	a.instant = force
	a.name = "Area_" + String(e.id)
	var t0 := Time.get_ticks_usec()
	get_parent().add_child(a)
	_live[e.id] = a
	print("AREA load %s %.1f ms" % [e.id, (Time.get_ticks_usec() - t0) * 0.001])
	_cell_split(a, String(e.id))


## An underground area's candles and bones are batched across the whole place, so one batch's box runs from the
## surface gate down to the pit, and the terrain could never hide it: the Ossuary drew ~165 times from Hearthward.
## Each batch that spans more than a cell is re-bucketed into 12 m x 6 m (tall) cells: one wholly under the ground is
## culled by the terrain occluder; inside, each room draws only its own. Nothing seen changes.
## The batches' boxes and buffers are read on the render thread, a frame after the load (core/util/render_read.gd: read from
## here, each waited for the renderer when it runs on its own thread).
static func _cell_split(a: Node, id: String) -> int:
	if DisplayServer.get_name() == "headless":
		return 0                                     # (split_multimesh needs a renderer)
	var list: Array = []
	for m in a.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := m as MultiMeshInstance3D
		# (16+: the bridge plates and the wheel studs are small batches their scripts animate instance by instance)
		if mmi.multimesh == null or mmi.multimesh.instance_count < 16 or not mmi.visible:
			continue
		list.append(mmi)
	if list.is_empty():
		return 0
	var asks: Array = list.map(func(mmi: MultiMeshInstance3D) -> Array: return [mmi.multimesh.get_rid(), mmi.multimesh.has_meta("cpu_buffer")])
	var got: Variant = await RenderRead.run(a.get_tree(), func() -> Array:
		var out: Array = []
		for q: Array in asks:
			var box := RenderingServer.multimesh_get_aabb(q[0])
			var tall := not (box.size.y < 6.0 and maxf(box.size.x, box.size.z) < 12.0)
			out.append([tall, RenderingServer.multimesh_get_buffer(q[0]) if tall and not bool(q[1]) else PackedFloat32Array()])
		return out)
	if not (got is Array) or not is_instance_valid(a):
		return 0
	var n := 0
	for k in list.size():
		var held: Variant = list[k]
		var ans: Array = (got as Array)[k]
		if not bool(ans[0]) or not is_instance_valid(held):
			continue
		var buf: PackedFloat32Array = ans[1]          # (empty: the builder's cpu_buffer)
		if MeshChunks.split_multimesh(held as MultiMeshInstance3D, 12.0, 6.0, buf) > 0:
			n += 1
	print("AREA %s: %d batches split into height cells" % [id, n])
	return n


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
