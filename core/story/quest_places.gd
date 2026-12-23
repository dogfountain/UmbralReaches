extends RefCounted
## Where the tasks' places stand in the world that was built (story; no class_name). Every step, clue, pickup and left prop
## has a typed position, and the places have moved under them more than once (the Glade, the henge, Hearthward's houses). So
## a point that belongs to a place names it, and settle() writes the built position over the typed one before the village
## looks for floors (quest_world.gd prepare). A place that was not built leaves the typed number.
##   "by": "nc_camp"              a site: the middle of its ground (WorldLanes.sites)
##         "lore:hw_maud_1"       an inscription: where its reader stands
##         "node:reed_door"       a node of the village's walking network
##         "wonder:hollow_king"   a wonder, by the SITE its script names (WONDERS)
##         "haunt:brine_wife"     the ground an elite would sooner rise on (elites.gd)
##   "off": Vector2(x, z)         metres from it, in the world's axes
## `by` belongs to the position beside it: at, to, near or found_at.
## Also here: where a hunt's pin stands (hunt()).
## Load by path: const Places := preload("res://core/story/quest_places.gd")

const Chains := preload("res://core/story/quest_chains.gd")
const Runner := preload("res://core/story/quest_runner.gd")

const KEYS := ["at", "to", "near", "found_at"]
const WONDERS := {
	"hollow_king": "res://core/world/realm/wonders/r39/hollow_king.gd",
	"salt_ship": "res://core/world/realm/wonders/r39/salt_ship.gd",
}
const ELITES := "res://core/life/encounters/elites.gd"

static var _built := {}            ## name -> Vector2, while settle() runs
static var _fits := {}             ## "task:step" -> the camp slots that count for a hunt
static var _aim := {}              ## "task:step" -> the camp its pin stands at
static var _camps := 0             ## the spawner those belong to (instance id)


# --- the places ------------------------------------------------------------------------------------

## Write the built positions over the typed ones, in every task and pickup. `village`: the village, for its nodes and the tree.
static func settle(village: Node) -> void:
	_built.clear()
	for s: Dictionary in WorldLanes.sites:
		_built[String(s.name)] = (s.rect as Rect2).get_center()
	var nodes: Dictionary = (village.get("nav") as Object).get("nodes")
	for n: String in nodes:
		var p: Vector3 = nodes[n]
		_built["node:" + n] = Vector2(p.x, p.z)
	for i: Node in village.get_tree().get_nodes_in_group(Groups.INTERACTABLE):
		if i is Node3D and String(i.name).begins_with("Lore_"):
			_built["lore:" + String(i.name).trim_prefix("Lore_")] = Vector2((i as Node3D).global_position.x, (i as Node3D).global_position.z)
	for table: Dictionary in [Chains.QUESTS, Chains.PICKUPS]:
		for id: String in table:
			if _names_a_place(table[id]):
				table[id] = (table[id] as Dictionary).duplicate(true)       # (the task files' tables are constants)
				_move(table[id])
	_built.clear()


static func _names_a_place(v: Variant) -> bool:
	if v is Dictionary:
		return (v as Dictionary).has("by") or (v as Dictionary).values().any(_names_a_place)
	return v is Array and (v as Array).any(_names_a_place)


static func _move(v: Variant) -> void:
	if v is Array:
		for e: Variant in v:
			_move(e)
	if not (v is Dictionary):
		return
	var d: Dictionary = v
	if d.has("by"):
		var c := place(String(d.by))
		if c == Vector2.INF:
			push_warning("QuestPlaces: '%s' was not built: a task keeps its typed position" % d.by)
		else:
			for k: String in KEYS:
				if d.get(k) is Vector2:
					d[k] = c + (d.get("off", Vector2.ZERO) as Vector2)
	for k: Variant in d:
		_move(d[k])


## Where `name` stands (INF: not built, or not known). The wonders and haunts are constants and answer in any scene; the
## rest only while settle() runs.
static func place(name: String) -> Vector2:
	var key := name.get_slice(":", 1)
	match name.get_slice(":", 0):
		"wonder":
			return (load(String(WONDERS[key])) as GDScript).get_script_constant_map().get("SITE", Vector2.INF) if WONDERS.has(key) else Vector2.INF
		"haunt":
			var all: Dictionary = (load(ELITES) as GDScript).get_script_constant_map().get("ELITES", {})
			var at: Array = (all.get(key, {}) as Dictionary).get("haunt", [])
			return at[0] if not at.is_empty() else Vector2.INF
	return _built.get(name, Vector2.INF)


# --- the hunts -------------------------------------------------------------------------------------

## The place a hunt's pin stands: the nearest camp that still has a foe up that counts for the step. It stays there until
## that camp is cleared, then goes to the next. INF for a step that is no hunt, and when nothing that counts is standing.
static func hunt(tree: SceneTree, id: String, s: int, stp: Dictionary) -> Vector2:
	if not String(stp.get("kind", "")) in ["slay", "collect"] or stp.has("rares") or stp.has("rare"):
		return Vector2.INF
	var sp := tree.get_first_node_in_group(&"enemy_spawner")
	if sp == null or sp.get("planted_done") != true:
		return Vector2.INF
	if _camps != sp.get_instance_id():
		_camps = sp.get_instance_id()
		_fits.clear()
		_aim.clear()
	var key := "%s:%d" % [id, s]
	if not _fits.has(key):
		_fits[key] = (sp.get("_slots") as Array).filter(func(sl: Dictionary) -> bool:
			var c: Vector3 = sl.at
			return Runner.counts(stp, (sl.kind as GDScript).resource_path.get_file().get_basename(), Vector2(c.x, c.z)))
	var pl := tree.get_first_node_in_group(Groups.PLAYER) as Node3D
	var from := pl.global_position if pl != null else RealmLayout.SPAWN
	var best := Vector3.INF
	for sl: Dictionary in _fits[key]:
		if not _up(sl):
			continue
		var c: Vector3 = sl.get("center", sl.at)
		if c == _aim.get(key):
			best = c
			break
		if from.distance_squared_to(c) < from.distance_squared_to(best):
			best = c
	_aim[key] = best
	return Vector2.INF if best == Vector3.INF else Vector2(best.x, best.z)


## Is a camp slot's foe standing (or waiting to be raised as you come near)?
static func _up(sl: Dictionary) -> bool:
	return bool(sl.get("lazy", false)) or (is_instance_valid(sl.pawn) and sl.pawn is Enemy and (sl.pawn as Enemy).is_alive())
