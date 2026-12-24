extends RefCounted
## West Marches: the Sorrow's hidden thing, beside the place the player already has a reason to wade
## to (realm_pois_west_marches.gd's drowned shrine), in the manner of site_doubled_realm.gd:
##   aldith_walk   ALDITH'S WALK (the Sorrow's Banks): an iron ring set in the shrine's plinth. Pulled, a sunk
##                 stone walk comes up through the river from the shrine's step to a round islet in
##                 the deeper water upstream, where Saint Aldith kept her last lamp and a box of what the
##                 pilgrims paid her. Out of reach of the water round it (a grab is 2.25), so only the walk
##                 gets you there. The three votive boats of Ennis's task are set on the same altar.
## State: secrets' own (State: open.aldith, looted.aldith_walk, pages). Texts: pages.gd (sc_aldith, sc_aldith_ring).

const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const State := preload("res://core/life/secrets/state.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const PropModels := preload("res://core/world/realm/prop_models.gd")
const WATER := 0.6        ## the Sorrow's head reach (RealmLayout.river_level at the shrine)


static func release() -> void:
	pass


static func _bx(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _camp_near(q: Vector2, r: float) -> bool:
	for c: Dictionary in EnemySpawner.REALM_CAMPS:
		var a: Vector3 = c.at
		if Vector2(a.x, a.z).distance_to(q) < r:
			return true
	return false


static func build(root: Node, host: Node3D) -> void:
	var pois := root.get_node_or_null("RealmPois")
	if pois == null:
		print("SECRETS r37 west: no places built")
		return
	_walk(root, host, pois.get_node_or_null("Poi_sorrow_shrine") as Node3D)


static func _walk(root: Node, host: Node3D, shrine: Node3D) -> void:
	if shrine == null:
		print("SECRETS aldith's walk: no shrine")
		return
	var sp := Kit.space(root)
	var sc: Vector3 = shrine.get_meta("centre")
	var sy: float = float(shrine.get_meta("plinth_y", sc.y))
	var s0 := Vector2(sc.x, sc.z)
	# the islet: round, in the deeper water upstream or downstream of the shrine, off the sites and the camps
	var isle := Vector2.INF
	var deepest := WATER - 0.05
	for d: float in [12.0, 10.0, 14.0, 8.0, 16.0]:       # (a walk of some length first: at 8 m its ramp stood at 33 degrees)
		for dz: float in [-1.0, 1.0]:
			for dx: float in [-2.0, 0.0, 2.0]:
				var q := s0 + Vector2(dx, dz * d)
				var g := Kit.low(sp, q, 1.6)
				if g < deepest - 0.05 and WorldLanes.site_at(q, 2.0).is_empty() and not _camp_near(q, 9.0):
					deepest = g
					isle = q
	if isle == Vector2.INF:
		print("SECRETS aldith's walk: no open water for the islet")
		return
	var node := Node3D.new()
	node.name = "AldithWalk"
	node.set_meta("site", "secrets_aldith")
	host.add_child(node)
	var bottom := Kit.low(sp, isle, 2.0)
	var high := bottom
	for i in 12:
		var a2 := TAU * float(i) / 12.0
		for rr: float in [2.4, 3.4]:
			high = maxf(high, Kit.gy(sp, isle.x + cos(a2) * rr, isle.y + sin(a2) * rr))
	var top := maxf(bottom + 2.8, high + 2.6)
	var k := GroundedKit.make()
	k.set("blocks", true)             # stone and wood boxes are drawn as worn block / plank models (grounded_kit.gd)
	k.keep_lanes = false
	LK.ensure_mats()
	var ic := Vector3(isle.x, top, isle.y)
	# the islet is the Drowned Shrine's masonry at half its width (a battered pier paved with flags); the collider is the box it was
	var pm := PropModels.new()
	pm.add("ruin_drowned.glb", Transform3D(Basis(Vector3.UP, 0.2).scaled(Vector3(0.53, maxf(1.0, (top - bottom + 0.7) / 3.1), 0.53)), ic + Vector3.UP * 0.11), "Plinth")
	k.collider(Vector3(isle.x, (top + bottom) * 0.5 - 0.3, isle.y), Vector3(3.4, top - bottom + 0.6, 3.4), Basis(Vector3.UP, 0.2))
	# Aldith's last lamp on an iron post, still burning (lit glass in a cage, no light), and her box
	pm.add("lamp_street.glb", Transform3D(Basis(Vector3.UP, 0.5), ic + Vector3(-0.9, 0.1, -0.9)), "PostLantern")
	k.collider(ic + Vector3(-0.9, 0.9, -0.9), Vector3(0.08, 1.8, 0.08))
	k.box("glow", ic + Vector3(-0.9, 1.8, -0.9), Vector3(0.1, 0.2, 0.1), Basis(Vector3.UP, 0.5), false, 0.55)
	pm.commit(node, "Aldith")
	# the ring: a stone set on the shrine's paving by its edge, an iron ring on a hook, a plate on its inner face
	var lv := Vector3(sc.x + 2.85, sy + 0.25, sc.z + 1.35)
	k.box("stone", lv, Vector3(0.5, 0.5, 0.5), Basis.IDENTITY, true, 0.8)
	k.box("iron", lv + Vector3(-0.26, 0.02, 0.0), Vector3(0.03, 0.22, 0.32), Basis.IDENTITY, false, 0.9)
	k.commit(node, "WalkBody")
	var ring := Kit.mi(node, _bx(Vector3(0.34, 0.34, 0.05)), OssKit.mat("iron"), Transform3D(Basis(Vector3.RIGHT, 0.4), lv + Vector3(0.0, 0.4, 0.0)), 50.0)
	# the sunk walk: a ramp of stone from the shrine's step to the islet, under the water until raised
	var a := Vector3(sc.x + 1.0, sy - 0.1, sc.z + (3.4 if isle.y > s0.y else -3.4))
	var e := ic + Vector3(0, 0.05, 0) + (Vector3(a.x, 0, a.z) - Vector3(ic.x, 0, ic.z)).normalized() * 1.6
	var mid := (a + e) * 0.5
	var run := Vector3(e.x - a.x, e.y - a.y, e.z - a.z)
	var rb := Basis.looking_at(run.normalized(), Vector3.UP)
	var ramp_size := Vector3(1.5, 0.3, run.length() + 0.4)
	var sunk := Vector3.DOWN * (e.y - WATER + 1.2)
	var walk := Kit.mi(node, _bx(ramp_size), OssKit.mat("stone"), Transform3D(rb, mid + sunk), 90.0)
	var walk_body := Kit.box_body(node, mid, ramp_size, rb)
	var lever := Kit.touch(node, lv + Vector3.UP * 0.3, "", func(_by: Node) -> void: pull(lv), 2.0)
	lever.name = "Ring"
	lever.set("prompt_fn", func() -> String: return "" if State.has("open", "aldith") else "Pull the iron ring")
	# (30 Nov: the cache had no mesh -- the prompt hung over bare flags: her box now stands there, and opens when taken)
	var box_xf := Transform3D(Basis(Vector3.UP, -0.4), ic + Vector3(0.6, 0.2, 0.6))
	var box := Kit.mi(node, _bx(Vector3(0.55, 0.36, 0.4)), OssKit.mat("wood"), box_xf, 60.0)
	var lid := Kit.mi(node, _bx(Vector3(0.58, 0.06, 0.43)), OssKit.mat("iron"), Transform3D(box_xf.basis, box_xf.origin + Vector3.UP * 0.21), 60.0)
	var hinge := box_xf.origin + Vector3.UP * 0.18 + box_xf.basis * Vector3(0.0, 0.0, -0.215)
	var opened := func(_animate: bool) -> void:
		var r := box_xf.basis * Basis(Vector3.RIGHT, -1.2)
		lid.global_transform = Transform3D(r, hinge + r * Vector3(0.0, 0.03, 0.215))
	box.name = "AldithBox"
	State.cache(node, "aldith_walk", ic + Vector3(0.6, 0.5, 0.6), "Aldith's box", opened)
	State.reading(node, "sc_aldith", ic + Vector3(-0.75, 1.0, -0.75))            # on the lamp-post
	State.reading(node, "sc_aldith_ring", lv + Vector3(-0.35, 0.4, 0.0))          # on the plate
	Kit.site(root, "secrets_aldith", Rect2(isle.x - 2.0, isle.y - 2.0, 4.0, 4.0), top)
	var sync := func(animate: bool) -> void:
		var open := State.has("open", "aldith")
		if State.has("looted", "aldith_walk"):
			opened.call(false)
		Kit.set_body(walk_body, open)
		ring.global_transform = Transform3D(Basis(Vector3.RIGHT, -0.9 if open else 0.4), lv + Vector3(0.0, 0.4 if not open else 0.27, 0.0))
		var to := Transform3D(rb, mid if open else mid + sunk)
		if open and animate:
			Kit.play("grind", mid, -2.0, 0.8)
			walk.create_tween().tween_property(walk, "global_transform", to, 2.4).set_trans(Tween.TRANS_SINE)
		else:
			walk.global_transform = to
	State.register({"id": "aldith_walk", "name": "Aldith's Walk", "at": ic, "r": 4.0, "node": node, "sync": sync,
		"lever": lv, "walk": [a, e], "door": walk_body,
		"route": {"from": Vector3(a.x, a.y + 0.9, a.z), "pts": [e, ic] as Array[Vector3]}, "goal": ic})
	sync.call(false)


static func pull(at: Vector3) -> void:
	if State.has("open", "aldith"):
		return
	State.mark("open", "aldith")
	Kit.play("clank", at, -2.0)
	State.toast("Under the shrine a chain runs out. Out in the river, stone comes up through the water.")
	State.refresh(true)
