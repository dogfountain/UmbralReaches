extends Node
## r36 the living world, end to end in the Realm (docs/critique/r36_plan.md, steps 4-7):
##   HOME=<scratch>/home godot --headless --path . res://zz/r36_world_test.tscn
## The Kindled Watch (posts built, watchmen wake, an assault is met blade to blade), the roaming
## events (each kind starts and spawns its part), horses (stables, buying, riding forward, getting
## down, the call), the night's state (acts, a rung bell's quiet and its light, factions) and the
## keep's bounties. Counts engine errors: any error fails. Never writes the save (Travel._busy).
## Ends: R36WORLD PASS / R36WORLD FAIL n

const Chains := preload("res://core/story/quest_chains.gd")
const Book := preload("res://core/story/quest_book.gd")
const ReachState := preload("res://core/world/night/reach_state.gd")
const Horse := preload("res://core/world/mount/horse.gd")

class Errs extends Logger:
	var n := 0
	var last: Array[String] = []
	func _log_error(_f: String, _file: String, _line: int, code: String, rationale: String, _e: bool, kind: int, _bt: Array[ScriptBacktrace]) -> void:
		if kind == ERROR_TYPE_WARNING:
			return
		n += 1
		if last.size() < 6:
			last.append("%s %s" % [code, rationale])

var errs := Errs.new()
var fails := 0
var main: Node
var p: Player
var _travel := {}


const WatchPosts := preload("res://core/world/watch/watch_posts.gd")

const HorseDB := preload("res://core/world/mount/horse_db.gd")

func _init() -> void:
	Engine.set_meta(&"full_night", true)   # the 30-minute slice hides horses, watch, roaming events, dailies, attunements


func ok(c: bool, what: String) -> void:
	print(("  ok   " if c else "  FAIL ") + what)
	if not c:
		fails += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(errs)
	Travel._busy = true
	for key: String in ["bosses_slain", "items", "relics", "systems", "story"]:
		_travel[key] = (Travel.get(key) as Dictionary).duplicate(true)
		Travel.set(key, {})
	Travel.story = {"flags": {"arrived": true, "met_keep": true}, "picked": {}}
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900000:
		await Phys.frame(get_tree())
		if main.has_meta("realm_done") and main.get_node_or_null("Watches") != null:
			break
	for i in 30:
		await get_tree().physics_frame
	p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		ok(false, "the world and the wanderer came up")
	else:
		await _watch()
		await _roam()
		await _horses()
		_reach()
		_bounties()
	for key: String in _travel:
		Travel.set(key, _travel[key])
	ok(errs.n == 0, "no engine errors (%d)%s" % [errs.n, ("\n        " + "\n        ".join(errs.last)) if errs.n > 0 else ""])
	print("R36WORLD %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, false, true).timeout


func _watch() -> void:
	print("-- the Kindled Watch")
	var posts := get_tree().get_nodes_in_group(&"watch_post")
	ok(posts.size() == WatchPosts.POSTS.size(), "every watch-post stands (%d of %d)" % [posts.size(), WatchPosts.POSTS.size()])
	if posts.is_empty():
		return
	var w: Node3D = posts[0]
	p.teleport(w.global_position + Vector3(0, 0.5, 0) - (w.get("face") as Vector3) * 6.0)
	await _wait(1.6)
	var inf: Dictionary = w.call("info")
	ok(bool(inf.awake) and int(inf.men) == 3, "its three watchmen wake when you come (%s)" % inf)
	# the dark comes; the wanderer stands off and watches
	w.set("_next", 0.0)
	w.set("_present", 99.0)               # (the first dark waits SEE_FIRST s with the post in sight: told, not waited out)
	for _k in 15:                         # (the scan ticks once a second of physics: a loaded machine gets up to 15 s)
		await _wait(1.0)
		if int((w.call("info") as Dictionary).wave) >= 3:
			break
		if p.global_position.distance_to(w.global_position) > 30.0:      # (she fell through ground that had not loaded and was set down at home: back to the post)
			p.teleport(w.global_position + Vector3(0, 0.5, 0) - (w.get("face") as Vector3) * 6.0)
	inf = w.call("info")
	ok(int(inf.wave) >= 3, "an assault comes at the post (%d hollowed; %s next %s present %s in_assault %s fallen_t %s dist %.1f)" % [int(inf.wave), w.get("id"), w.get("_next"), w.get("_present"), w.get("_in_assault"), w.get("_fallen_t"), p.global_position.distance_to(w.global_position)])
	var wave: Array = w.get("_wave")
	var hp0 := 0.0
	for e in wave:
		hp0 += float((e as Enemy).hp)
	p.teleport(w.global_position + Vector3(0, 0.5, 0) - (w.get("face") as Vector3) * 12.0)
	var hp1 := hp0
	for _k in 20:                         # a blow lands within a few swings; under a loaded machine give it up to 20 s
		await _wait(1.0)
		hp1 = 0.0
		for e in w.get("_wave"):
			if is_instance_valid(e):
				hp1 += float((e as Enemy).hp)
		inf = w.call("info")
		if hp1 < hp0 or int(inf.wave) < wave.size():
			break
	ok(hp1 < hp0 or int(inf.wave) < wave.size(), "the watchmen cut at the hollowed (%.1f -> %.1f life left)" % [hp0, hp1])
	# clean up whatever is left so the next checks start quiet
	for e in w.get("_wave"):
		if is_instance_valid(e):
			(e as Enemy).take_hit(999.0, null)
	await _wait(0.6)
	ok(int((w.call("info") as Dictionary).wave) == 0, "the wave is broken")
	var held: Dictionary = (Travel.system_state("watch").get("held", {}) as Dictionary)
	ok(int(held.get(String(w.get("id")), 0)) >= 1 or bool((w.call("info") as Dictionary).fallen), "the post holds (or fell) and remembers it")


func _roam() -> void:
	print("-- roaming events")
	var r := main.get_node_or_null("RoamEvents")
	ok(r != null, "the roaming events run")
	if r == null:
		return
	# out in the Thornwood by west_track: nothing of the dark starts within 100 m of Hearthward's roads (Director.fair_ground)
	var out_at := Vector3(-155.0, 0.0, -68.5)
	out_at.y = RealmLayout.ground(p.get_world_3d().direct_space_state, out_at.x, out_at.z) + 0.3
	for k: String in ["procession", "tear", "pilgrim", "incursion"]:
		# (a procession starts on a way 35 to 70 m off and follows it: west_track bends round this stand)
		var stand := out_at if k != "procession" else Vector3(-215.0, RealmLayout.ground(p.get_world_3d().direct_space_state, -215.0, -40.0) + 0.3, -40.0)
		p.teleport(stand)
		await _wait(0.4)
		var started := bool(r.call("start", k))
		if k == "incursion" and not started:
			print("  (no lit brazier in reach for an incursion)")
			continue
		ok(started, "%s starts" % k)
		await _wait(1.2)
		var inf: Dictionary = r.call("info")
		ok(String(inf.kind) == k and (int(inf.foes) > 0 or k == "pilgrim" or k == "tear"), "%s: it is on (%s)" % [k, inf])
		if k == "procession":
			ok(RealmLayout.path_dist(Vector2((r.get("_at") as Vector3).x, (r.get("_at") as Vector3).z)) < 0.1, "it walks a way")
		r.call("_end", false)
		await _wait(0.2)
	ok(String((r.call("info") as Dictionary).kind) == "", "an event ends and the next waits")


func _horses() -> void:
	print("-- horses")
	var hs := get_tree().get_nodes_in_group(&"horse")
	ok(hs.size() == HorseDB.BREEDS.size(), "every breed at its post (%d of %d)" % [hs.size(), HorseDB.BREEDS.size()])
	if hs.is_empty():
		return
	var h: Node3D = hs[0]
	var stand := h.global_position + Vector3(1.5, 0.5, 0.0)
	p.teleport(stand)
	for k in 12:                          # (a sensor sees an area when one of them moves: a wanderer set down and left still is not noticed, as a standing wanderer is not by a horse that stays: she steps)
		await get_tree().physics_frame
		p.teleport(stand + Vector3(0.04 * float(k % 2), 0.0, 0.0), true)
	for k in 40:                          # the sensor's overlaps come with physics steps: a loaded machine gets up to 10 s
		await _wait(0.25)
		if p.get("_interact_target") == h:
			break
	Travel.items["grave_ash"] = 0
	# through the wanderer's own [E] (the sensor finds it), not a call on the horse
	var hsense := h.get_node_or_null("InteractSense") as Area3D
	if hsense != null:
		print("  horse sense: at %s monitorable %s layer %d radius %s mode %d visible %s dist %.2f" % [hsense.global_position, hsense.monitorable, hsense.collision_layer, (hsense.get_child(0) as CollisionShape3D).shape, h.process_mode, h.is_visible_in_tree(), hsense.global_position.distance_to(p.global_position)])
	else:
		print("  horse has no InteractSense: %s" % [h.get_children()])
	var qp := PhysicsShapeQueryParameters3D.new()
	var qs := SphereShape3D.new()
	qs.radius = 3.2
	qp.shape = qs
	qp.collide_with_areas = true
	qp.collide_with_bodies = false
	qp.collision_mask = Layers.INTERACT
	qp.transform = Transform3D(Basis.IDENTITY, p.global_position)
	var wsp := p.get_world_3d().direct_space_state
	var hits := wsp.intersect_shape(qp, 16)
	var snsr := p.get_node("InteractSensor") as Area3D
	print("  sensor probe: %d areas in 3.2 m; sensor at %s monitoring %s mask %d overlaps %d" % [hits.size(), snsr.global_position, snsr.monitoring, snsr.collision_mask, snsr.get_overlapping_areas().size()])
	var it: Variant = p.get("_interact_target")
	print("  horse %s at %s, wanderer at %s, near %s, can %s" % [h.name, h.global_position, p.global_position, (p.get("interaction").get("_interact_near") as Array).size(), h.call("can_interact")])
	print("  player: physics %s, paused %s, dead %s, riding %s, busy %s, sensor overlaps %s" % [p.is_physics_processing(), get_tree().paused, p.get("dead"), p.get("riding"), p.get("_busy"), (p.get_node("InteractSensor") as Area3D).get_overlapping_areas().size()])
	ok(it == h, "[E] finds the horse beside you (%s)" % (str((it as Node).get_path()) + " " + str((it as Node).get_script().resource_path if (it as Node).get_script() else "") if it is Node else str(it)))
	p.call("_try_interact")
	ok(not bool(h.call("owned")), "no ash, no horse")
	Travel.items["grave_ash"] = 200
	p.call("_try_interact")
	ok(bool(h.call("owned")), "bought with grave ash")
	p.call("_try_interact")
	ok(p.riding == h, "mounted")
	await _wait(1.3)                       # the climb on (horse.gd MOUNT_T): it stands meanwhile
	# ride in open ground (the meadow south of the Rift), whatever stands round the stable
	var sp := h.get_world_3d().direct_space_state
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-60.0, 60.0, 13.5), Vector3(-60.0, -40.0, 13.5), Layers.WORLD))
	if not hit.is_empty():
		h.global_position = hit.position
	await get_tree().physics_frame
	var from := h.global_position
	var away: Vector3 = -h.global_basis.z
	var chest := h.global_position + Vector3.UP * 1.7
	var wall := sp.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + away * 3.0, Layers.WORLD | Layers.PROPS, [p.get_rid()]))
	print("  horse ride probe: ahead %s" % ("clear" if wall.is_empty() else str((wall.collider as Node).name)))
	p.set("_debug_drive", true)            # the player's own loop hands this wish to the horse
	p.set("_debug_wish", away)
	p.set("_debug_sprint", true)
	await _wait(1.5)
	p.set("_debug_drive", false)
	p.set("_debug_wish", Vector3.ZERO)
	var moved := Vector2(h.global_position.x - from.x, h.global_position.z - from.z).length()
	ok(moved > 2.0, "it carries you forward at a gallop (%.1f m)" % moved)
	ok(p.global_position.distance_to(h.global_position) < 3.0, "you sit the saddle")
	# the jump key leaps the horse (it no longer gets you down); [interact] does
	await _wait(0.8)                       # settle after the gallop
	var y0: float = h.global_position.y
	var peak := y0
	h.call("try_jump")
	var airborne := false
	for i in 90:
		await get_tree().physics_frame
		peak = maxf(peak, h.global_position.y)
		airborne = airborne or bool(h.get("_air"))
	ok(airborne and peak - y0 > 0.3, "the horse leaps (%.2f m up)" % (peak - y0))
	ok(not bool(h.get("_air")) and absf(h.global_position.y - y0) < 0.6, "and lands again, softly")
	ok(p.riding == h, "the jump did not get you down")
	await _wait(0.5)                       # the landing cooldown
	for i in 1800:                         # (a scene the harness never ended holds the keys: Player.input_locked)
		if not p.input_locked:
			break
		await get_tree().physics_frame
	h.call("try_jump")
	var iev := InputEventAction.new()
	iev.action = "interact"
	iev.pressed = true
	print("  press: locked %s, riding %s, rider %s, mounted for %.2f, air %s, gather %.2f, mouse %d" % [p.input_locked, p.riding == h, h.get("rider") == p, h.get("_mount_t"), h.get("_air"), h.get("_gather"), Input.mouse_mode])
	p.call("_unhandled_input", iev)
	for k in 3:
		await get_tree().physics_frame
	print("  after 3 ticks: wait %.2f, off %.2f, riding %s" % [h.get("_dis_wait"), h.get("_dis_t"), p.riding == h])
	for i in 240:                          # the horse lands and comes to a walk, then the climb runs backwards (horse-feel, 20 Nov)
		if p.riding == null:
			break
		await get_tree().physics_frame
	ok(p.riding == null, "and [interact] gets you down (locked %s, target %s, wait %.2f, off %.2f, air %s, pace %.1f)" % [p.input_locked,
		p.get("_interact_target"), h.get("_dis_wait"), h.get("_dis_t"), h.get("_air"), h.get("speed")])
	# the call
	p.teleport(p.global_position + Vector3(20.0, 0.0, 0.0))
	await _wait(0.3)
	var ev := InputEventAction.new()
	ev.action = "mount"
	ev.pressed = true
	Input.parse_input_event(ev)
	for _i in 40:                              # r39: the horse runs to the whistle along the ground (no teleport under 300 m)
		await _wait(0.25)
		if h.global_position.distance_to(p.global_position) < 6.0:
			break
	ok(h.global_position.distance_to(p.global_position) < 6.0, "[H] calls your horse to you (%.1f m)" % h.global_position.distance_to(p.global_position))


func _reach() -> void:
	print("-- the night progresses")
	ok(ReachState.act() == 1, "act 1 to begin with")
	Travel.bosses_slain["thornwarden"] = true
	Travel.bosses_slain["bone_abbot"] = true
	ok(ReachState.act() == 3 and ReachState.pressure() > 1.0, "act 3 once both keepers fall; the dark presses harder")      # five acts: both keepers = Act III (acts.gd act(); fix_01_story.md "Tests to run": r36_world_test)
	Book.start("bell_holds")
	Book.choose("bell_holds", "rung")
	ok(ReachState.quiet("holds"), "a rung bell quiets its country")
	var at := Vector3(-254.0, 3.0, 9.0)
	ok(ReachState.respawn_mult(at) >= 3.0, "its camps come back slower (x%.1f)" % ReachState.respawn_mult(at))
	var rs := main.get_node_or_null("ReachState")
	if rs:
		rs.call("refresh")
		ok((rs.call("info") as Dictionary).lit.has("bell_holds"), "the bell stands lit where it hung")
	for id: String in ["holds_turf", "keeper_wards", "keeper_heart"]:
		Book.start(id)
		Book.complete(id)
	ok(ReachState.tier("rooted") >= 1, "the Rooted call you friend (standing %d)" % ReachState.standing("rooted"))
	# one source of truth: every bell, and every region with a bell, belongs to exactly one faction
	for b: String in Chains.BELLS:
		var owners := 0
		for f: String in ReachState.FACTIONS:
			if (ReachState.FACTIONS[f].bells as Array).has(b):
				owners += 1
		ok(owners == 1, "%s belongs to exactly one faction (%d)" % [b, owners])
		var region := String(ReachState.BELL_REGION.get(b, ""))
		var rowners := 0
		for f: String in ReachState.FACTION_REGIONS:
			if (ReachState.FACTION_REGIONS[f] as Array).has(region):
				rowners += 1
		ok(region != "" and rowners == 1 and ReachState.faction_of_region(region) == ReachState.faction_of_bell(b),
			"%s: its region %s is held by the same faction (%d)" % [b, region, rowners])


func _bounties() -> void:
	print("-- the keep's bounties")
	ok(Chains.audit().is_empty(), "the quest audit is clean %s" % [Chains.audit()])
	for id: String in ["keg_tab", "rare_head", "keeper_again"]:
		ok(String(Chains.QUESTS[id].get("repeat", "")) == "daily" and Chains.giver(id) == "keep", "%s: the keep's, every night" % id)
	ok(InputMap.has_action("mount"), "the call has its key")
