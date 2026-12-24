extends RefCounted
## West Marches: the camps' dressing (moved out of realm_pois_west_marches.gd, which builds it with the rest). EnemySpawner.REALM_CAMPS
## holds the foes at the same spots. No class_name: preload by path.

const LK := preload("res://core/world/realm/lore/lore_kit.gd")

## The Marches camps' dressing: lean-to + cold ring + a bedroll or two (EnemySpawner.REALM_CAMPS holds the foes).
const CAMPS := [Vector2(-360.0, -31.5), Vector2(-267.0, -91.5), Vector2(-280.5, -169.5), Vector2(-343.0, 225.5), Vector2(-360.0, 310.5),
	Vector2(-324.0, 322.5), Vector2(-294.0, 325.5)]
const HIDE_FOOT := 4.12                  ## where a lean-to's hide meets the ground, metres from its fire
const BOX := 3                          ## this one has a box (realm_pois_west_marches.gd lays it), across the fire from the lean-to


## Returns the camps' host; its meta "box" is where the box of camp BOX stands.
static func build(holder: Node3D, space: PhysicsDirectSpaceState3D) -> Node3D:
	var host := Node3D.new()
	host.name = "R37WestCamps"
	host.set_meta("site", "r37w_camps")
	holder.add_child(host)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37004
	LK.ensure_mats()
	var k := OssKit.new()
	k.keep_lanes = false
	for c: Vector2 in CAMPS:
		var gy := RealmLayout.ground(space, c.x, c.y)
		var base := Vector3(c.x, gy, c.y)
		# a lean-to: two poles and a slanted hide that runs from their tops down to the ground, a cold ring of stones, a bedroll, a pack
		# (each piece on the ground at its own spot: a slope showed a gap under the poles, the ring and the hide). Of eight ways round it
		# takes the one whose ground lies nearest the fire's, with no trunk or stone in it
		var yaw := _lean_yaw(space, base, rng.randf() * TAU)
		var b := Basis(Vector3.UP, yaw)
		var top_y := gy + 1.8
		for sx: float in [-1.4, 1.4]:
			var pp := base + b * Vector3(sx, 0.0, 2.6)
			top_y = maxf(top_y, RealmLayout.ground(space, pp.x, pp.z) + 1.5)
		for sx: float in [-1.4, 1.4]:
			var pp := base + b * Vector3(sx, 0.0, 2.6)
			var pg := RealmLayout.ground(space, pp.x, pp.z)
			k.box("wood", Vector3(pp.x, (pg - 0.3 + top_y) * 0.5, pp.z), Vector3(0.1, top_y - pg + 0.3, 0.1), b, false, 0.7)
		var lo := base + b * Vector3(0.0, 0.0, HIDE_FOOT)
		var hi := Vector2(2.58, top_y - 0.06)                         # (out from the fire, up): the hide from the poles' tops ...
		var run := Vector2(HIDE_FOOT, RealmLayout.ground(space, lo.x, lo.z) - 0.04) - hi       # ... to the ground at its low edge
		var hm := base + b * Vector3(0.0, 0.0, hi.x + run.x * 0.5)
		k.box("plaster", Vector3(hm.x, hi.y + run.y * 0.5, hm.z), Vector3(3.2, 0.06, run.length()), b * Basis(Vector3.RIGHT, atan2(-run.y, run.x)), false, 0.55)
		for i in 8:
			var a := TAU * float(i) / 8.0
			var sp := base + Vector3(cos(a) * 0.6, 0.0, sin(a) * 0.6)
			k.box("ruin", Vector3(sp.x, RealmLayout.ground(space, sp.x, sp.z) + 0.07, sp.z), Vector3(0.3, 0.3, 0.3), Basis(Vector3.UP, a), false, 0.7)
		var bp := base + b * Vector3(0.6, 0.0, 1.9)
		k.box("wax", Vector3(bp.x, RealmLayout.ground(space, bp.x, bp.z) + 0.05, bp.z), Vector3(0.7, 0.14, 1.9), b * Basis(Vector3.UP, 0.1), false, 0.7)
		var kp := base + b * Vector3(-0.9, 0.0, 1.7)
		k.box("wood", Vector3(kp.x, RealmLayout.ground(space, kp.x, kp.z) + 0.15, kp.z), Vector3(0.5, 0.4, 0.4), b, false, 0.7)
		if c == CAMPS[BOX]:
			var cp := base + b * Vector3(-1.9, 0.0, -1.2)
			host.set_meta("box", Vector3(cp.x, RealmLayout.ground(space, cp.x, cp.z), cp.z))
	k.commit(host, "CampDressing")
	return host


## The way round (of eight, from `yaw0`) a camp's lean-to stands best at `base`: the least rise or fall under it, nothing solid in it.
static func _lean_yaw(space: PhysicsDirectSpaceState3D, base: Vector3, yaw0: float) -> float:
	var best := INF
	var out := yaw0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	(q.shape as BoxShape3D).size = Vector3(3.4, 1.6, 3.4)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	for i in 8:
		var yaw := yaw0 + TAU * float(i) / 8.0
		var b := Basis(Vector3.UP, yaw)
		var cost := 0.0
		for p: Vector3 in [Vector3(-1.4, 0.0, 2.6), Vector3(1.4, 0.0, 2.6), Vector3(-1.4, 0.0, HIDE_FOOT), Vector3(1.4, 0.0, HIDE_FOOT)]:
			var w := base + b * p
			cost = maxf(cost, absf(RealmLayout.ground(space, w.x, w.z) - base.y))
		q.transform = Transform3D(b, base + b * Vector3(0.0, 1.0, 2.6))
		for hit: Dictionary in space.intersect_shape(q, 8):
			if not String((hit.collider as Node).name).begins_with("Terrain"):
				cost += 10.0
		if cost < best - 0.05:
			best = cost
			out = yaw
	return out
