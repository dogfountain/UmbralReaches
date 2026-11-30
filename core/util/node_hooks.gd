extends RefCounted
## One SceneTree.node_added hook for every system that watches nodes arrive (30 Nov, perf audit PERF-8). Nine systems each
## connected node_added, so every node the build added (117,971 counted in one run) made nine GDScript calls, each to
## ask the node's class, plus a weakref and a deferred call for every mesh (fade_guard, cover_materials); and two static
## hooks (realm_wayfinding, realm_assets) were never disconnected, so they outlived the night (the SceneTree persists).
## Here one call per node looks its engine class up (the matching watches are worked out once per class) and calls only
## the handlers that asked for that class, a class under it, or a script it is an instance of; a watch ends when its
## owner leaves the tree, and the hook goes with the last watch.
##   NodeHooks.watch(self, &"Light3D", _on_light)            # _on_light(n) for each Light3D (or subclass) added while self is in the tree
##   NodeHooks.watch(root, Brazier, _on_brazier)             # a script class: its instances only (checked natively, no call for others)
##   NodeHooks.watch(root, &"Node3D", _on_scene, true)       # scenes_only: only nodes that are an instanced scene's root
##   NodeHooks.unwatch(self)                                 # stop early (leaving the tree does it anyway)
## A handler keeps its own checks; it is never called for a node outside its filter. Main thread only.
## Load by path (no class_name): const NodeHooks := preload("res://core/util/node_hooks.gd")

static var _watch: Array = []           ## [owner id, engine class, handler, script or null, scenes_only]
static var _by_class := {}              ## engine class -> the watches that apply to it (worked out on the first node of it)


## Call `handler(node)` for every node added under the tree whose engine class is `filter` (a StringName) or under it,
## or that is an instance of `filter` (a Script), while `owner` is in the tree.
static func watch(owner: Node, filter: Variant, handler: Callable, scenes_only := false) -> void:
	assert(owner.is_inside_tree(), "NodeHooks.watch: the owner must be in the tree")
	var script: Script = filter if filter is Script else null    # (`as` on a StringName is a runtime cast error)
	var cls: StringName = script.get_instance_base_type() if script != null else StringName(filter)
	var oid := owner.get_instance_id()
	_watch.append([oid, cls, handler, script, scenes_only])
	_by_class.clear()
	var bye := unwatch_id.bind(oid)
	if not owner.tree_exiting.is_connected(bye):
		owner.tree_exiting.connect(bye, CONNECT_ONE_SHOT)
	var tree := owner.get_tree()
	if not tree.node_added.is_connected(_added):
		tree.node_added.connect(_added)


## End every watch `owner` holds.
static func unwatch(owner: Node) -> void:
	unwatch_id(owner.get_instance_id())


static func unwatch_id(oid: int) -> void:
	var kept: Array = []
	for w: Array in _watch:
		if int(w[0]) != oid:
			kept.append(w)
	if kept.size() == _watch.size():
		return
	_watch = kept
	_by_class.clear()
	var tree := Engine.get_main_loop() as SceneTree
	if _watch.is_empty() and tree != null and tree.node_added.is_connected(_added):
		tree.node_added.disconnect(_added)


## How many watches are live (tests).
static func count() -> int:
	return _watch.size()


static func _added(n: Node) -> void:
	var cls := n.get_class()
	var ws: Variant = _by_class.get(cls)
	if ws == null:
		var list: Array = []
		for w: Array in _watch:
			if ClassDB.is_parent_class(cls, w[1]):
				list.append(w)
		_by_class[cls] = list
		ws = list
	for w: Array in ws:
		if w[3] != null and not is_instance_of(n, w[3]):
			continue
		if w[4] and n.scene_file_path.is_empty():
			continue
		var h: Callable = w[2]
		if h.is_valid():
			h.call(n)
