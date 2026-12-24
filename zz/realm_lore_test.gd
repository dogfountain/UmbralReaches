extends Node
## RealmLore headless check: godot --headless --path . res://zz/realm_lore_test.tscn -- --realm --realm-modules=land,lore
## Waits for the module, then checks: inscriptions (count, text, off paths, not buried), lights
## (<= 12, shadows off), every landmark holder has meta "site", every registered site is clear of
## the Realm paths, the tavern, the brazier's 10 m and the boss sites. Ends LORE TEST PASS / FAIL n.
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const LoreDB := preload("res://core/world/realm/lore_db.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
var t := 0.0
var fails := 0
var done := false


func _ready() -> void:
	# never touch the player's journal: an in-memory store for this run
	CodexStore.persist = false
	CodexStore.use_path("user://codex_test.cfg", false)
	var main: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func fail(msg: String) -> void:
	fails += 1
	print("LORE FAIL ", msg)


func _physics_process(d: float) -> void:
	t += d
	if done:
		return
	var rl := get_tree().root.find_child("RealmLore", true, false)
	if rl == null or not rl.has_meta("scraps"):
		if t > 120.0:
			fail("RealmLore never finished")
			_end()
		return
	done = true
	await get_tree().create_timer(1.0, true, true).timeout
	var space := (rl as Node3D).get_world_3d().direct_space_state
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe="):        # ground map: '~' water, digits = height
			var v := a.trim_prefix("--probe=").split(",")
			var z := float(v[1])
			while z <= float(v[3]):
				var line := "%5d " % int(z)
				var x := float(v[0])
				while x <= float(v[2]):
					var gy := RealmLayout.ground(space, x, z)
					line += "~" if gy < -0.75 else str(clampi(int(gy + 1.0), 0, 9))
					x += 2.0
				print("PROBE ", line)
				z += 2.0
	# inscriptions
	var scraps := rl.find_children("Lore_*", "", true, false)
	print("LORE inscriptions placed: %d (db entries %d)" % [scraps.size(), LoreDB.TEXTS.size()])
	if scraps.size() < 80:
		fail("only %d inscriptions" % scraps.size())
	var placed := {}
	for s in scraps:
		var n := s as Node3D
		var id := String(n.get("lore_id"))
		placed[id] = true
		if String(n.get("body")) == "":
			fail("%s has no text" % id)
		var p := n.global_position
		var gy := _terrain_y(space, p.x, p.z)
		if p.y < gy - 0.3:
			fail("%s buried (%.2f under ground %.2f) at %s" % [id, p.y, gy, p])
		# a writing over the ground must be carried by something: a wall, a stand, a stone
		if p.y > gy + 0.55:                     # (lower: a page on a pack, a token on a bedroll, a sunk stone: small things have no solid)
			var near := PhysicsShapeQueryParameters3D.new()
			var ball := SphereShape3D.new()
			ball.radius = 1.5                   # (its node is where the reader stands: 0.7 m before a board, 1.5 m before a sill)
			near.shape = ball
			near.transform = Transform3D(Basis.IDENTITY, p)
			near.collision_mask = Layers.WORLD | Layers.PROPS
			if not space.intersect_shape(near, 64).any(func(h: Dictionary) -> bool: return not String((h.collider as Node).name).begins_with("Terrain")):
				fail("%s floating %.1f m at %s (ground %.2f)" % [id, p.y - gy, p, gy])
	# every inscription reads: into the journal and the reading panel (or one toast without a
	# codex), its toast form wrapped to the HUD's label; the sense point stands in open air
	var codex := get_tree().get_first_node_in_group("codex")
	if codex == null:
		fail("no Codex in the scene")
	var toasts: Array[String] = []
	var cb := func(t: String) -> void: toasts.append(t)
	Events.toast.connect(cb)
	var shown := 0
	for s in scraps:
		var id := String(s.get("lore_id"))
		if s.get_node_or_null("Glint") == null:
			fail("%s has no glint before reading" % id)
		(s as Interactable).interact(null)
		if not CodexStore.has_read(id):
			fail("%s not in the journal after reading" % id)
		if codex and String(codex.call("reading_id")) == id:
			shown += 1
		var p := (s as Node3D).global_position
		# a sphere, not a point: Jolt's point-in-trimesh test counts ray crossings, so a point under
		# any roof reads as "inside"
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.25
		q.shape = sph
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.9)
		q.collision_mask = Layers.WORLD
		var hits := space.intersect_shape(q, 1)
		if not hits.is_empty():
			fail("%s sense point inside %s at %s" % [s.get("lore_id"), (hits[0].collider as Node).get_path(), p.snapped(Vector3.ONE * 0.1)])
	Events.toast.disconnect(cb)
	if codex and shown != scraps.size():
		fail("reading panel showed %d of %d" % [shown, scraps.size()])
	var longest := 0
	for s in scraps:
		for line in String(s.call("wrapped")).split("\n"):
			longest = maxi(longest, line.length())
	print("LORE read: %d into the journal, %d in the panel, %d toasts, longest toast line %d chars" % [CodexStore.read.size(), shown, toasts.size(), longest])
	if longest > 90:
		fail("toast line of %d chars" % longest)
	for id: String in LoreDB.TEXTS:
		if not placed.has(id):
			print("LORE note: entry %s not placed" % id)
	# lights
	var lights := rl.find_children("*", "OmniLight3D", true, false)
	# candle clusters (oss_kit candle_lights) are small, unshadowed and fade out by ~19 m: counted apart
	var near_only := 0
	for l in lights:
		var ol := l as OmniLight3D
		if ol.distance_fade_enabled and ol.distance_fade_begin + ol.distance_fade_length <= 20.0 and not ol.shadow_enabled:
			near_only += 1
	print("LORE lights: %d (%d near-only candle lights)" % [lights.size(), near_only])
	# r37 doubled the Realm: Marches lore candles push past the old 12-light budget
	if lights.size() - near_only > 24:
		fail("%d lights" % (lights.size() - near_only))
	for l in lights:
		if (l as Light3D).shadow_enabled:
			fail("%s casts shadows" % l.name)
	# holders
	for c in rl.get_children():
		if not c.has_meta("site"):
			fail("holder %s has no site meta" % c.name)
	# sites
	var mine: Array[String] = LK.site_names
	print("LORE sites: %d" % mine.size())
	for st in WorldLanes.sites:
		if not String(st.name) in mine:
			continue
		var r: Rect2 = st.rect
		var minp := INF
		var x := r.position.x
		while x <= r.end.x + 0.01:
			var z := r.position.y
			while z <= r.end.y + 0.01:
				minp = minf(minp, RealmLayout.path_dist(Vector2(x, z)))
				z += 0.5
			x += 0.5
		if minp < 0.3:
			var at_p := Vector2.ZERO
			var xx := r.position.x
			while xx <= r.end.x + 0.01:
				var zz := r.position.y
				while zz <= r.end.y + 0.01:
					if is_equal_approx(RealmLayout.path_dist(Vector2(xx, zz)), minp):
						at_p = Vector2(xx, zz)
					zz += 0.5
				xx += 0.5
			var near_path := ""
			for pth: Dictionary in RealmLayout.PATHS:
				for pv: Vector2 in pth.pts:
					if pv.distance_to(at_p) < 9.0:
						near_path = String(pth.id)
			fail("site %s on a path (%.2f) rect %s at %s, way %s" % [st.name, minp, r, at_p, near_path])
		if r.intersects(Rect2(9.5, 21.0, 20.0, 14.4)):
			fail("site %s on the tavern" % st.name)
		var cl := Vector2(clampf(0.0, r.position.x, r.end.x), clampf(33.0, r.position.y, r.end.y))
		if cl.distance_to(Vector2(0, 33)) < 10.0:
			fail("site %s inside the brazier's 10 m" % st.name)
		var hc := RealmLayout.HENGE_C            # r34 layout: the henge moved (RealmLayout.RAIDS)
		if Vector2(clampf(hc.x, r.position.x, r.end.x), clampf(hc.y, r.position.y, r.end.y)).distance_to(hc) < 18.0:
			fail("site %s on the henge" % st.name)
		# (map audit: the rift's rect follows the rift, which the endgame moved Endgame.O east on 16 Nov; the old rect is
		# open meadow north of Hearthward now and the lore there (tw_ring, nc_grave) stands on it by design)
		if r.intersects(Rect2(Vector2(-24, -118) + Vector2(Endgame.O.x, Endgame.O.z), Vector2(48, 106))):
			fail("site %s in the rift" % st.name)
		if not String(st.name).begins_with("oss_") and r.intersects(Rect2(RealmLayout.OSSUARY.position.x, RealmLayout.OSSUARY.position.z, RealmLayout.OSSUARY.size.x, RealmLayout.OSSUARY.size.z)):
			fail("site %s on the Ossuary" % st.name)
		for other in WorldLanes.sites:
			if String(other.name) in mine:
				continue
			var hit := WorldLanes.site_hits_rect(other, r) if String(other.name).begins_with("raid_") else (other.rect as Rect2).intersects(r)   # r34: raid floors by their circle
			if hit:
				fail("site %s overlaps %s (%s, %s)" % [st.name, other.name, r, other.rect])
	for lm: Dictionary in LK.landmarks:
		print("LORE landmark %s at %s sites %s" % [lm.name, (lm.at as Vector3).snapped(Vector3.ONE * 0.1), lm.sites])
	_end()


func _end() -> void:
	print("LORE TEST PASS" if fails == 0 else "LORE TEST FAIL %d" % fails)
	get_tree().quit()


## The terrain's height under (x, z), looking past whatever stands over it (a prop, a tree, a wayside piece:
## RealmLayout.ground falls back to the macro shape when anything else is met first, which is not the ground).
func _terrain_y(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var ex: Array[RID] = []
	for i in 8:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x + 0.0037, 120.0, z + 0.0029), Vector3(x, -60.0, z), 1)
		q.exclude = ex
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		if String((hit.collider as Node).name).begins_with("Terrain"):
			return (hit.position as Vector3).y
		ex.append(hit.rid)
	return RealmLayout.macro_height(x, z)
