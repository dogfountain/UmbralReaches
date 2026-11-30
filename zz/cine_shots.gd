extends Node
## The story's scenes in the real night with real anchors (30 Nov: the camera audit's section 4.6 and CAM-27; the boss rises
## have their own harness, zz/boss_intro_shots.gd). For each scene: the wanderer is put where the scene's moment happens, the
## world is given a few seconds to stream, the scene is played, and a frame is saved every 0.4 s through its hand-back.
##   godot --path . res://zz/cine_shots.tscn -- --out=/tmp/cine [--only=first_fire,town_reedholm]
## Windowed (headless cannot render). Hard watchdog 600 s. Never writes the save. Prints CINE_SHOT <id> <frames> or why skipped.
const TownPlan := preload("res://core/world/realm/reach_towns_plan.gd")
const StoryScenes := preload("res://core/cine/cine_lib_story.gd")
const DeepenA := preload("res://core/story/quest_chains_deepen_a.gd")
const IDS := ["first_fire", "first_hollowed", "bell_first", "maud_door", "brannoc_bell", "ending_door", "town_reedholm",
	"town_fallowmere", "town_lastlight", "wonder_sky_chain", "wonder_upward_falls", "wonder_star_crater", "rift_first",
	"summit_ward", "aurel_summit", "latch", "fall_thornwarden", "ending_sky"]
var main: Node
var out := "/tmp/cine"
var only: Array[String] = []
var t := 0.0
var _ran := false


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
		"rift_first", "aurel_summit", "latch", "ending_sky":
			return {} if warden == null else {"at": warden.global_position + Vector3(0, 1.0, 26.0 if id == "rift_first" else 9.0), "ctx": {}}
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
		return {"at": Vector3(c.x, pl.global_position.y + 30.0, c.y + float(d.r) + 4.0), "ctx": {"at": Vector3(c.x, 0.0, c.y)}, "ground": "at"}
	if id.begins_with("wonder_"):
		var site := String((StoryScenes.WONDERS.get(id.trim_prefix("wonder_"), {}) as Dictionary).get("site", ""))
		for s: Dictionary in WorldLanes.sites:
			if String(s.get("name", "")) == site:
				var r: Rect2 = s.rect
				var mid := Vector3(r.get_center().x, float(s.get("floor_y", 0.0)), r.get_center().y)
				return {"at": mid + Vector3(0, 30.0, 40.0), "ctx": {"at": mid}}
	return {}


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
		pl.global_position = st.at
		pl.reset_physics_interpolation()
		await _secs(4.0)                                  # streaming, and the fall to the ground
		var ctx: Dictionary = st.ctx
		if String(st.get("ground", "")) == "at":
			var g: Vector3 = ctx.at
			ctx["at"] = Vector3(g.x, pl.global_position.y, g.z)
		story.call("set_flag", "cine_" + id, false)
		var c := Cine.play(story, id, ctx)
		if c == null:
			print("CINE_SHOT %s skipped: Cine.play refused" % id)
			continue
		var k := 0
		while is_instance_valid(c) and k < 60:
			await RenderRead.drawn()
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, id, k])
			k += 1
			await _secs(0.4)
		print("CINE_SHOT %s %d frames" % [id, k])
		await _secs(1.0)
	get_tree().quit(0)
