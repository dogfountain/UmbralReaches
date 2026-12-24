extends Node
## Puts the story seat's readables (story_texts.gd PLACES) in the world, only while the wanderer is near. Every two seconds: a place
## within 90 m that has no carrier yet gets one (a slate for a stone, a notice, a grave, a page for a letter or a ledger, found on the
## ground with a ray), at most two a tick; a carrier more than 130 m away is freed. So nothing stands, draws or is built at rest and the
## net cost is a handful of small props near the player. Reading is the existing Inscription (E, the reading panel, the journal).
## Added by the story director. No class_name.

const StoryTexts := preload("res://core/world/realm/lore/story_texts.gd")
const LoreMore := preload("res://core/world/realm/lore/lore_more.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const QuestProps := preload("res://core/story/quest_props.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const NEAR := 90.0
const FAR := 130.0
const PER_TICK := 2
const PERIOD := 2.0

var _live := {}                 ## place index -> holder
var _t := 0.0
var _lm_done := {}              ## landmark host instance id -> {the ids of its readables that stand: true}
var _lm_t := 3.0
var _dead := {}                 ## place index -> true: no ground there (water, a cliff face); not tried again
var _steep := false             ## set by _spawn_at: the ray found ground, but steep or in water (a miss is tried again)


func _ready() -> void:
	_t = TickPhase.first(self, PERIOD)


## (on the physics tick: each carrier is set on the ground by a ray, and physics runs on its own thread)
func _physics_process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, PERIOD)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var root := get_tree().current_scene
	if pl == null or root == null:
		return
	_lm_t -= PERIOD
	if _lm_t <= 0.0:
		_lm_t = 6.0
		_landmarks(pl, root)
	var p2 := Vector2(pl.global_position.x, pl.global_position.z)
	var made := 0
	var places: Array = StoryTexts.all_places()
	for i in places.size():
		var at: Vector2 = (places[i] as Array)[1]
		var d := p2.distance_to(at)
		if _live.has(i):
			if d > FAR or not is_instance_valid(_live[i]):
				if is_instance_valid(_live[i]):
					(_live[i] as Node).queue_free()
				_live.erase(i)
			continue
		if d < NEAR and made < PER_TICK and not _dead.has(i):
			if _spawn(i, String((places[i] as Array)[0]), at, root, pl):
				made += 1
			elif _steep:
				_dead[i] = true          # (30 Nov: a ray that hit nothing, its ground not streamed in yet, struck the place off for the session)


## The landmarks' readables: each landmark host (the group world_poi, meta wonder) gets its texts beside it, on the side the wanderer comes
## from, once the wanderer is within 70 m of its walls. Checked every six seconds.
func _landmarks(pl: Node3D, root: Node) -> void:
	for n: Node in get_tree().get_nodes_in_group("world_poi"):
		if not n.has_meta("wonder"):
			continue
		var nm := String(n.get_meta("wonder"))
		var ids: Array = []
		for pre: String in StoryTexts.LANDMARKS:
			if nm.begins_with(pre):
				ids = StoryTexts.LANDMARKS[pre]
		var stood: Dictionary = _lm_done.get(n.get_instance_id(), {})
		if stood.size() == ids.size():
			continue
		var box := _bounds(n)
		if box.size == Vector3.ZERO:
			continue
		var p := pl.global_position
		var edge := Vector3(clampf(p.x, box.position.x, box.end.x), 0.0, clampf(p.z, box.position.z, box.end.z))
		var out := Vector3(p.x - edge.x, 0.0, p.z - edge.z)
		if out.length() < 0.01:
			out = Vector3(1.0, 0.0, 0.0)
		if Vector2(p.x - edge.x, p.z - edge.z).length() > 70.0:
			continue
		var tang := out.normalized().cross(Vector3.UP)
		for k in ids.size():
			if stood.has(ids[k]):
				continue               # (one refused is tried again as the wanderer comes round to another side)
			var at := edge + out.normalized() * 4.0 + tang * (float(k) - float(ids.size() - 1) * 0.5) * 2.2
			if _spawn_at(String(ids[k]), Vector2(at.x, at.z), root, pl, "L%d_%d" % [n.get_instance_id(), k]) != null:
				stood[ids[k]] = true
		_lm_done[n.get_instance_id()] = stood


func _spawn(i: int, id: String, at: Vector2, root: Node, pl: Node3D) -> bool:
	var h := _spawn_at(id, at, root, pl, "P%d" % i)
	if h == null:
		return false
	_live[i] = h
	return true


## The floor a readable asked for at `at` lies on: there, or a step or two aside (off a boulder's side, a way's paving, a pool's edge, a
## tree); null where none of it will do, Vector3.INF where nothing is under it yet. Vector3 or null. (Static: lore_codex_test asks it.)
static func ground(space: PhysicsDirectSpaceState3D, at: Vector2) -> Variant:
	for k in 17:
		var c := at + (Vector2.ZERO if k == 0 else Vector2.from_angle(TAU * float(k) / 8.0) * (1.6 if k < 9 else 3.4))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, 400.0, c.y), Vector3(c.x, -120.0, c.y), Layers.WORLD))
		if hit.is_empty():
			return Vector3.INF
		if (hit.normal as Vector3).y >= 0.75 and not String((hit.collider as Node).name).begins_with("FloraBody") and not RealmLand.in_water(c.x, c.y) and RealmLayout.path_dist(c) >= 0.4:
			return hit.position
	return null


func _spawn_at(id: String, at: Vector2, root: Node, pl: Node3D, tag: String) -> Node3D:
	_steep = false
	var space := pl.get_world_3d().direct_space_state
	var found: Variant = ground(space, at)
	if found == null:
		_steep = true                                 # a steep face, or water: no carrier here
	if not (found is Vector3) or found == Vector3.INF:
		return null
	var pos: Vector3 = found
	var kind := String(LoreIndex.entry(id).get("kind", "tablet"))
	var prop := "page" if kind in ["letter", "ledger", "page"] else "slate"
	var xf := Transform3D(Basis(Vector3.UP, float(hash(id) % 628) * 0.01), pos)
	var holder := QuestProps.make(root, "Readable_" + tag + "_" + id, prop, xf)
	if holder == null:
		return null
	LoreMore.place(holder, id, Vector3(0.0, 0.45, 0.0))
	return holder


## The box round a landmark's own meshes, in the world.
static func _bounds(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for c: Node in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mi := c as MeshInstance3D
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box
