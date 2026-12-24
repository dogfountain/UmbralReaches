extends RefCounted
## The people that can be near a point, for the scans a villager makes as it walks (villager.gd: who blocks the
## way, whom to step apart from, who walks past): every villager in the Realm (~60 with the Far Reaches' towns and the
## roads' parties) and the settlements' folk who are awake (group `street_folk`), and each scan walked all of them, every step of every walker. Their places
## are taken once a frame; `near()` gives those that stood within reach, plus MARGIN (far more than a villager walks
## in a frame), in the group's own order, and the caller tests each one live as before: the same one is found
## first and the same pushes add up. One per scene (its meta), freed with it. Load by path (no class_name).

const MARGIN := 1.0
const CELL := 8.0

var _frame := -1
var _nodes: Array = []
var _pos := PackedVector3Array()
var _grid := {}                         ## Vector2i cell -> PackedInt32Array of villager indices


## The scene's (made on first use).
static func of(tree: SceneTree) -> RefCounted:
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var vn: Variant = host.get_meta(&"villager_near") if host.has_meta(&"villager_near") else null
	if vn == null:
		vn = (load("res://core/life/village/villager_near.gd") as GDScript).new()
		host.set_meta(&"villager_near", vn)
	return vn


## The villagers whose place this frame was within `r` (flat) of `at`, plus MARGIN, in the group's order.
## A grid of CELL metres is filled with the frame's places (a walker's scans each walked all ~60 of them), so a scan meets
## only the few in the cells round it; the same distance test is made on each, and the hits are put back in group order.
func near(tree: SceneTree, at: Vector3, r: float) -> Array:
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_nodes = tree.get_nodes_in_group(&"villager")
		_nodes.append_array(tree.get_nodes_in_group(&"street_folk"))
		_pos.resize(_nodes.size())
		_grid.clear()
		for i in _nodes.size():
			var n := _nodes[i] as Node3D
			if n == null:
				_pos[i] = Vector3(INF, INF, INF)
				continue
			var p := n.global_position
			_pos[i] = p
			if not is_finite(p.x) or not is_finite(p.z):
				continue
			var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			var cell: PackedInt32Array = _grid.get(c, PackedInt32Array())
			cell.append(i)
			_grid[c] = cell
	var rm := r + MARGIN
	var rr := rm * rm
	var hits := PackedInt32Array()
	for cx in range(floori((at.x - rm) / CELL), floori((at.x + rm) / CELL) + 1):
		for cz in range(floori((at.z - rm) / CELL), floori((at.z + rm) / CELL) + 1):
			var got: Variant = _grid.get(Vector2i(cx, cz))
			if got == null:
				continue
			for i: int in (got as PackedInt32Array):
				var d := _pos[i] - at
				if d.x * d.x + d.z * d.z <= rr:
					hits.append(i)
	if hits.size() > 1:
		hits.sort()
	var out: Array = []
	for i: int in hits:
		out.append(_nodes[i])
	return out
