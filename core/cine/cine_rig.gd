class_name CineRig
extends RefCounted
## What a scene's specs are measured against. Anchors are named things in the world: a node (read live, so a boss that rises or
## a wanderer that turns is followed), or a fixed point. A scene's `anchors` table says how to find each one; positions are
## never written into a scene, they are read here from the nodes, the groups and RealmLayout.
##
## An anchor definition (CineScene.anchors[name]) is one of
##   {ctx: "boss"}                      the node the caller handed Cine.play in its context under that key
##   {group: "brazier", name: "StairFoot"}   a node of a group (by node name, if given; else the one nearest the wanderer)
##   {boss_arena: "ascended_warden"}    the BossArena with that id (the anchor is its centre)
##   {raid: "anchorhold", key: "gate"}  a Vector2 of RealmLayout.raid(id), put on the ground at the wanderer's height
##   {point: Vector3}                   a place
##   {above: "player", up: 300.0}       another anchor's place, lifted (the sky over something)
## and any of them may carry `h` (its height in metres, default 1.7; a boss's is measured from its meshes) and `dy` (a lift
## added to a node's origin: the eye of a figure whose origin is its feet).
## The wanderer is always "player" (1.8 m), and every Node3D in the caller's context is an anchor under its own key.

var _a := {}                      ## name -> {node, pos, h, dy}


## Build the anchor table: the wanderer always, then the caller's context, then the scene's own.
func setup(tree: SceneTree, player: Node3D, ctx: Dictionary, defs: Dictionary) -> void:
	_a.clear()
	_put("player", player, player.global_position, 1.8, 0.0)
	for k: Variant in ctx:
		if ctx[k] is Node3D:
			var cn := ctx[k] as Node3D
			_put(String(k), cn, cn.global_position, _height(cn), 0.0)
	for name: String in defs:
		var d: Dictionary = defs[name]
		var h := float(d.get("h", 1.7))
		var dy := float(d.get("dy", 0.0))
		if d.has("ctx"):
			var cx: Variant = ctx.get(String(d.ctx))
			if cx is Node3D:
				_put(name, cx as Node3D, (cx as Node3D).global_position, float(d.get("h", _height(cx as Node3D))), dy)
		elif d.has("group"):
			var gn := _from_group(tree, String(d.group), String(d.get("name", "")), player.global_position)
			if gn != null:
				_put(name, gn, gn.global_position, h, dy)
		elif d.has("boss_arena"):
			for a: Node in tree.get_nodes_in_group(&"boss_arena"):
				if (a as BossArena).boss_id == String(d.boss_arena):
					_put(name, a as Node3D, (a as Node3D).global_position, h, dy)
		elif d.has("raid"):
			var r: Dictionary = RealmLayout.raid(String(d.raid))
			var v: Variant = r.get(String(d.get("key", "gate")))
			if v is Vector2:
				_put(name, null, Vector3(v.x, player.global_position.y, v.y), h, dy)
		elif d.has("point"):
			_put(name, null, d.point, h, dy)
	for name: String in defs:                                    # lifts of another anchor (the sky), once the rest are known
		var d2: Dictionary = defs[name]
		if d2.has("above") and _a.has(String(d2.above)):
			_put(name, null, where(String(d2.above)) + Vector3.UP * float(d2.get("up", 100.0)), float(d2.get("h", 1.0)), 0.0)


func _put(name: String, node: Node3D, pos: Vector3, h: float, dy: float) -> void:
	_a[name] = {"node": node, "pos": pos, "h": h, "dy": dy}


func has(name: String) -> bool:
	return _a.has(name)


## The node behind an anchor (null for a fixed point or one that is gone).
func node_of(name: String) -> Node3D:
	var a: Dictionary = _a.get(name, {})
	var n: Variant = a.get("node")
	return n as Node3D if n != null and is_instance_valid(n) else null


func height_of(name: String) -> float:
	return float((_a.get(name, {}) as Dictionary).get("h", 1.0))


## The anchor's place now (its last known place when its node is gone).
func where(name: String) -> Vector3:
	var a: Dictionary = _a.get(name, {})
	if a.is_empty():
		return Vector3.ZERO
	var n: Variant = a.node
	if n != null and is_instance_valid(n):
		a.pos = (n as Node3D).global_position
	return (a.pos as Vector3) + Vector3.UP * float(a.dy)


## A point spec, evaluated now.
func eval(spec: Dictionary) -> Vector3:
	var an := String(spec.get("a", ""))
	var base := where(an) if an != "" else Vector3.ZERO
	var o: Vector3 = spec.get("o", Vector3.ZERO)
	if spec.get("k", false) and an != "":
		o *= height_of(an)
	var f := String(spec.get("f", ""))
	if f != "" and an != "" and _a.has(f):
		var d := where(f) - base
		d.y = 0.0
		if d.length_squared() > 0.0001:
			d = d.normalized()
			return base + d.cross(Vector3.UP) * o.x + Vector3.UP * o.y + d * o.z
	return base + o


static func _from_group(tree: SceneTree, group: String, name: String, near: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for n: Node in tree.get_nodes_in_group(group):
		var n3 := n as Node3D
		if n3 == null or (name != "" and String(n3.name) != name):
			continue
		var d := n3.global_position.distance_squared_to(near)
		if d < bd:
			bd = d
			best = n3
	return best


## A figure's height: a boss from its meshes (BossFrame's measure), anyone else from a `cine_h` meta or 1.7 m.
static func _height(n: Node3D) -> float:
	if n.has_meta(&"cine_h"):
		return float(n.get_meta(&"cine_h"))
	if n is Enemy and n.has_meta(&"boss_id"):
		return clampf(BossFrame._measure(n), 1.6, 9.0)
	return 1.7
