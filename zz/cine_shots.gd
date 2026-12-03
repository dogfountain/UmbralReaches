extends Node
## The story's scenes in the real night with real anchors (30 Nov: the camera audit's section 4.6 and CAM-27; the boss rises
## have their own harness, zz/boss_intro_shots.gd). For each scene: the wanderer is put where the scene's moment happens, the
## world is given a few seconds to stream, the scene is played, and a frame is saved every 0.4 s through its hand-back.
##   godot --path . res://zz/cine_shots.tscn -- --out=/tmp/cine [--only=first_fire,town_reedholm]
## Windowed (headless cannot render). Hard watchdog 600 s. Never writes the save. Prints CINE_SHOT <id> <frames> or why skipped.
const TownPlan := preload("res://core/world/realm/reach_towns_plan.gd")
const StoryScenes := preload("res://core/cine/cine_lib_story.gd")
const DeepenA := preload("res://core/story/quest_chains_deepen_a.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const IDS := ["first_fire", "first_hollowed", "bell_first", "maud_door", "brannoc_bell", "town_reedholm",
	"town_fallowmere", "town_lastlight", "wonder_sky_chain", "wonder_upward_falls", "wonder_star_crater", "rift_first",
	"summit_ward", "aurel_summit", "latch", "fall_thornwarden", "ending_sky", "ending_door"]   # ending_door last: the night plays no scene after it
var main: Node
var out := "/tmp/cine"
var only: Array[String] = []
var t := 0.0
var _ran := false
var _late := PhysLate.new(self)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	Travel.story = {"flags": {"arrived": true, "met_keep": true}, "picked": {}}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			for x in a.trim_prefix("--only=").split(","):
				only.append(x)
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1600, 900)
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(d: float) -> void:
	Travel._busy = true
	t += d
	if t > 600.0:
		print("CINE_SHOT timeout")
		get_tree().quit(1)
	if not _ran and is_instance_valid(main) and main.has_meta("realm_done") and t > 9.0:
		_ran = true
		_run()


func _secs(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _arena(id: String) -> Node3D:
	for a: Node in get_tree().get_nodes_in_group(&"boss_arena"):
		if (a as BossArena).boss_id == id:
			return a as Node3D
	return null


func _talker(id: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group(Groups.INTERACTABLE):
		if "talk_id" in n and String(n.get("talk_id")) == id:
			return n as Node3D
	return null


## Where to stand and what the scene is handed, for each scene ({} = not in this world).
func _setup(id: String, pl: Node3D) -> Dictionary:
	var fire := main.get_node_or_null("Zone/Braziers/StairFoot") as Node3D
	var warden := _arena("ascended_warden")
	match id:
		"first_fire", "first_hollowed":
			return {} if fire == null else {"at": fire.global_position + Vector3(0, 0.5, 2.6), "ctx": {"fire": fire}}
		"bell_first":
			return {"at": pl.global_position, "ctx": {}}
		"maud_door":
			var nr: Vector2 = (DeepenA.PICKUPS.get("maud_door", {}) as Dictionary).get("near", Vector2.ZERO)
			return {"at": Vector3(nr.x, pl.global_position.y + 1.0, nr.y + 1.6), "ctx": {"at": Vector3(nr.x, pl.global_position.y, nr.y)}, "ground": "at"}
		"brannoc_bell", "ending_door":
			var who := _talker("brannoc" if id == "brannoc_bell" else "keep")
			return {} if who == null else {"at": who.global_position - who.global_basis.z * 1.6 + Vector3.UP * 0.3, "ctx": {"npc": who}}
		"rift_first":       # where the region is first walked: the Descent's second flight under the south-west wall (rift_way_layout.json)
			var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/models/rift_way_layout.json"))
			for fl: Dictionary in lay.flights:
				if String(fl.name) == "rift_d2":
					var a := Vector3(fl.b[0], fl.b[1], fl.b[2])
					var b := Vector3(fl.a[0], fl.a[1], fl.a[2])
					return {} if warden == null else {"at": a.lerp(b, 0.2) + Endgame.O + Vector3.UP * 1.2, "ctx": {}}
			return {}
		"aurel_summit", "latch", "ending_sky":
			return {} if warden == null else {"at": warden.global_position + Vector3(0, 1.0, 9.0), "ctx": {}}
		"summit_ward":
			for w: Node in get_tree().get_nodes_in_group(&"ward_seal"):
				if String(w.get("seal_id")) == "summit":
					return {"at": (w as Node3D).global_position + Vector3(0, 1.0, 5.0), "ctx": {"ward": w}}
			return {}
		"fall_thornwarden":
			var ar := _arena("thornwarden")
			return {} if ar == null else {"at": ar.global_position + Vector3(0, 1.0, 9.0), "ctx": {"boss_at": ar.global_position, "boss_h": 4.0}}
	if id.begins_with("town_"):
		var d: Dictionary = TownPlan.TOWNS.get(id.trim_prefix("town_"), {})
		if d.is_empty():
			return {}
		var c: Vector2 = d.c
		var tz := c.y + float(d.r) + 4.0                   # dropped from 2.5 m over the land, not 30 (a long drop wakes the fall tip, which pauses): the town's ground is read once he stands
		return {"at": Vector3(c.x, Land.height_at(c.x, tz) + 2.5, tz), "ctx": {"at": Vector3(c.x, 0.0, c.y)}, "ground": "at"}
	if id.begins_with("wonder_"):
		var site := String((StoryScenes.WONDERS.get(id.trim_prefix("wonder_"), {}) as Dictionary).get("site", ""))
		for s: Dictionary in WorldLanes.sites:
			if String(s.get("name", "")) == site:
				var r: Rect2 = s.rect
				var mid := Vector3(r.get_center().x, float(s.get("floor_y", 0.0)), r.get_center().y)
				return {"at": Vector3(mid.x, Land.height_at(mid.x, mid.z + 40.0) + 2.5, mid.z + 40.0), "ctx": {"at": mid}}
	return {}


## The lens at `p`: under the ground (RealmLand), or inside a collider of the world's layer. "" when clear.
func _probe(p: Vector3, pl: Node3D) -> String:
	var g := Land.height_at(p.x, p.z)
	if p.y < g + 0.3:
		return "under ground %.1f m" % (g - p.y)
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = Layers.WORLD
	var ex: Array[RID] = [(pl as CollisionObject3D).get_rid()]
	q.exclude = ex
	var hit: Array = await _asked(func() -> Variant: return _late.shape(1, q, 1))
	return "" if hit.is_empty() else "in %s" % (hit[0].collider as Node).name


## A PhysLate question asked, then asked again after two physics ticks (physics runs on its own thread: the answer is a tick late).
func _asked(q: Callable) -> Variant:
	q.call()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return q.call()


## The last pose's line of sight to what it looks at: the first thing the ray meets short of the target (within 2 m of it is the target).
func _sight(from: Vector3, to: Vector3, pl: Node3D) -> String:
	var rq := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD, [(pl as CollisionObject3D).get_rid()])
	var h: Dictionary = await _asked(func() -> Variant: return _late.ray(2, rq))
	if not h.is_empty() and (h.position as Vector3).distance_to(to) > 2.0:
		return "blocked by %s %.0f m out of %.0f" % [(h.collider as Node).name, from.distance_to(h.position), from.distance_to(to)]
	var n := 24                                         # the ground between (RealmLand) where the land has no collider streamed in
	for i in range(1, n):
		var p := from.lerp(to, float(i) / n)
		if p.y < Land.height_at(p.x, p.z) - 0.5:
			return "blocked by the land %.0f m out of %.0f" % [from.distance_to(p), from.distance_to(to)]
	return ""


func _run() -> void:
	await _secs(1.0)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var story := get_tree().get_first_node_in_group(&"story")
	for id: String in IDS:
		if not only.is_empty() and not only.has(id):
			continue
		var st := _setup(id, pl)
		if st.is_empty():
			print("CINE_SHOT %s skipped: no anchor in this world" % id)
			continue
		story.call("set_flag", "cine_" + id, false)
		pl.global_position = st.at
		pl.reset_physics_interpolation()
		var w := 0.0
		while w < 4.0 and not Cine.scene_up():           # streaming, and the fall to the ground; or the game's own trigger (CineTriggers) plays it
			await _secs(0.1)
			w += 0.1
		var ctx: Dictionary = st.ctx
		if get_tree().paused:                            # a level's vow panel (or a tip) the harness cannot answer paused the night: every later scene was refused
			print("CINE_SHOT %s: the night was paused, closed its panel" % id)
			get_tree().call_group(&"vow_panel", &"close")
			get_tree().paused = false
		if String(st.get("ground", "")) == "at":
			var g: Vector3 = ctx.at
			ctx["at"] = Vector3(g.x, pl.global_position.y, g.z)
		var c: Cine = Cine._active if Cine.scene_up() else Cine.play(story, id, ctx)
		if c != null:
			print("CINE_AT %s wanderer %s door %s" % [id, pl.global_position, c.rig.where("door") if c.rig.has("door") else "-"])
		if c != null and c.scene.id != id:
			print("CINE_SHOT %s: the game played %s instead" % [id, c.scene.id])
		if c == null:
			var tr := get_tree()
			print("CINE_SHOT %s skipped: Cine.play refused (playing %s enabled %s has %s opening %s dialogue %s paused %s)" % [id, Cine.playing(),
				Cine.enabled(), CineLib.has(id), tr.get_first_node_in_group(&"opening_shot") != null, tr.get_first_node_in_group(&"dialogue_open") != null, tr.paused])
			continue
		var k := 0
		var bad: Array[String] = []
		var last := {}
		while is_instance_valid(c) and k < 60:
			await RenderRead.drawn()
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, id, k])
			if is_instance_valid(c) and c._cam != null and c._t < c._end_t:
				last = {"pos": c._cam.global_position, "look": c._sl}
				var why := await _probe(c._cam.global_position, pl)
				if why != "":
					bad.append("%02d %s" % [k, why])
			k += 1
			await _secs(0.4)
		var los := "" if last.is_empty() else await _sight(last.pos, last.look, pl)
		if not last.is_empty():
			print("CINE_END %s lens %s look %s" % [id, last.pos, last.look])
		print("CINE_CHECK %s %s%s" % [id, "ok" if bad.is_empty() and los == "" else "BAD", "" if bad.is_empty() else " lens: " + ", ".join(bad)] + ("" if los == "" else " end: " + los))
		print("CINE_SHOT %s %d frames" % [id, k])
		await _secs(1.0)
	get_tree().quit(0)
