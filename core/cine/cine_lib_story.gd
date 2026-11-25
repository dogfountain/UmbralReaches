extends RefCounted
## The story's scenes (CineLib's second table): the first fire, Aurel at the summit, the sky after the Warden, the keep's last
## night. Offsets from nodes only: the brazier the wanderer kindled (the context's "fire"), the wanderer, the Warden's arena (found
## by id in its group), the nearest fire to the keep. Subtitles are read from the story's own tables (AurelVoice.LINES,
## DialogueDB.ENDING), never copied here. Load by path (no class_name); CineLib is the front door.

const SCENES := {"first_fire": &"_first_fire", "aurel_summit": &"_aurel_summit", "ending_sky": &"_ending_sky", "ending_door": &"_ending_door"}


static func has(id: String) -> bool:
	return SCENES.has(id)


static func scene(id: String, ctx: Dictionary) -> CineScene:
	return CineScene.from_table(Callable(load("res://core/cine/cine_lib_story.gd"), SCENES[id]).call(ctx))


static func _aurel_lines() -> Dictionary:
	return (load("res://core/story/aurel_voice.gd") as GDScript).get_script_constant_map().get("LINES", {})


## Aurel's line as subtitles from t0, split at its own "..." and timed by length over `total` seconds, plus the voice cue.
static func _aurel(id: String, t0: float, total: float) -> Dictionary:
	var line := String(_aurel_lines().get(id, ""))
	var parts := line.split("...", false)
	var chars := 0.0
	for p: String in parts:
		chars += p.length()
	var subs: Array = []
	var t := t0
	for i in parts.size():
		var txt := (parts[i].strip_edges() if i == 0 else "..." + parts[i].strip_edges())
		var span := total * float(parts[i].length()) / maxf(chars, 1.0)
		subs.append({"t": t, "len": maxf(span - 0.2, 1.4), "text": txt, "who": "Aurel"})
		t += span
	return {"subs": subs, "cue": {"t": t0, "do": "aurel", "id": id}}


## The first fire: the flame from the ground (low, the heat of it), up the sparks to where the Stair stands, Aurel's line from there,
## and down to the wanderer's face in its light. World running (the fire is catching); 12 s.
static func _first_fire(ctx: Dictionary) -> Dictionary:
	var au := _aurel("fire_1", 4.6, 7.0)
	return {
		"id": "first_fire", "bars": 0.11, "flag": "cine_first_fire", "give_back": 1.2, "life": ["player"],
		"anchors": {"fire": {"ctx": "fire", "h": 1.2}, "door": {"boss_arena": "ascended_warden", "h": 1.0}},
		"shots": [
			CineLib.shot(2.4, CineLib.P("fire", Vector3(0.75, 0.2, 0.95), "player"), CineLib.P("fire", Vector3(0.0, 1.1, 0.0)), 58.0,
				{"pos_to": CineLib.P("fire", Vector3(0.55, 0.32, 0.72), "player"), "look_to": CineLib.P("fire", Vector3(0.0, 1.6, 0.0)), "fov_to": 52.0,
				"dof": 0.5, "focus": CineLib.P("fire", Vector3(0.0, 1.0, 0.0))}),
			{"len": 3.2, "path": [CineLib.P("fire", Vector3(0.55, 0.32, 0.72), "player"), CineLib.P("fire", Vector3(1.6, 2.2, 2.2), "player"), CineLib.P("fire", Vector3(3.0, 5.6, 4.2), "player")],
				"look": CineLib.P("fire", Vector3(0.0, 1.6, 0.0)), "look_to": CineLib.P("fire", Vector3(0.0, 14.0, -6.0), "player"), "fov": 52.0, "fov_to": 46.0, "shake": 0.04},
			CineLib.shot(3.8, CineLib.P("fire", Vector3(3.0, 5.6, 4.2), "player"), CineLib.P("fire", Vector3(0.0, 14.0, -6.0), "player"), 46.0,
				{"look_to": CineLib.P("door", Vector3(0.0, 30.0, 0.0)), "fov_to": 40.0, "pos_to": CineLib.P("fire", Vector3(2.4, 5.2, 3.6), "player")}),
			CineLib.shot(2.6, CineLib.P("player", Vector3(0.5, 1.7, 2.1), "fire"), CineLib.P("player", Vector3(0.0, 1.55, 0.0)), 40.0,
				{"pos_to": CineLib.P("player", Vector3(0.36, 1.62, 1.55), "fire"), "fov_to": 34.0, "dof": 0.7, "focus": CineLib.P("player", Vector3(0.0, 1.55, 0.0))}),
		],
		"cues": [au.cue, {"t": 0.0, "do": "stinger", "music": -8.0, "amb": -4.0, "hold": 4.0, "release": 3.0}, {"t": 1.0, "do": "music", "kind": "bed", "secs": 12.0}],
		"subs": au.subs,
	}


## Aurel at the summit: over the wanderer's shoulder up the dais, the tilt up the sky, the sky held. The door listens; 9 s.
static func _aurel_summit(_ctx: Dictionary) -> Dictionary:
	var au := _aurel("summit", 2.4, 6.0)
	return {
		"id": "aurel_summit", "bars": 0.11, "flag": "cine_aurel_summit", "give_back": 1.2, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			CineLib.shot(3.0, CineLib.P("player", Vector3(0.55, 1.9, -1.7), "door"), CineLib.P("door", Vector3(0.0, 5.0, 0.0)), 54.0,
				{"pos_to": CineLib.P("player", Vector3(0.45, 1.85, -1.1), "door"), "fov_to": 50.0}),
			CineLib.shot(3.4, CineLib.P("player", Vector3(0.45, 1.85, -1.1), "door"), CineLib.P("door", Vector3(0.0, 5.0, 0.0)), 50.0,
				{"pos_to": CineLib.P("player", Vector3(0.4, 2.7, -1.5), "door"), "look_to": CineLib.P("sky", Vector3(0.0, -30.0, 0.0)), "fov_to": 56.0}),
			CineLib.shot(2.6, CineLib.P("player", Vector3(0.4, 2.7, -1.5), "door"), CineLib.P("sky", Vector3(0.0, -30.0, 0.0)), 56.0,
				{"pos_to": CineLib.P("player", Vector3(0.34, 3.0, -1.9), "door"), "fov_to": 60.0}),
		],
		"cues": [au.cue, {"t": 0.0, "do": "music", "kind": "dread", "secs": 9.0}],
		"subs": au.subs,
	}


## After the Warden: the wanderer small on the dais under the sky, a slow crane up as it stops turning, the one bell, the three
## lines of the ending (DialogueDB.ENDING), the descent to the wanderer. 15 s.
static func _ending_sky(_ctx: Dictionary) -> Dictionary:
	var lines: Array = (load("res://core/story/dialogue_db.gd") as GDScript).get_script_constant_map().get("ENDING", [])
	var subs: Array = []
	var at := [1.2, 8.4, 12.0]
	var len_s := [3.2, 3.2, 3.4]
	for i in mini(lines.size(), 3):
		subs.append({"t": at[i], "len": len_s[i], "text": String(lines[i])})
	return {
		"id": "ending_sky", "bars": 0.115, "give_back": 1.6, "skippable": true, "life": ["player"], "fade_in": 0.0,
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			CineLib.shot(4.0, CineLib.P("player", Vector3(0.6, 1.5, -2.3), "door"), CineLib.P("sky", Vector3(0.0, -35.0, 0.0)), 56.0,
				{"pos_to": CineLib.P("player", Vector3(0.5, 1.9, -1.8), "door"), "fov_to": 60.0}),
			CineLib.shot(5.0, CineLib.P("player", Vector3(0.5, 1.9, -1.8), "door"), CineLib.P("sky", Vector3(0.0, -35.0, 0.0)), 60.0,
				{"pos_to": CineLib.P("player", Vector3(0.0, 8.5, -4.5), "door"), "look_to": CineLib.P("sky", Vector3(0.0, 0.0, 0.0)), "fov_to": 66.0, "ease": "inout"}),
			CineLib.shot(3.4, CineLib.P("player", Vector3(0.0, 8.5, -4.5), "door"), CineLib.P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": CineLib.P("player", Vector3(0.0, 9.2, -5.0), "door"), "shake": 0.0}),
			CineLib.shot(2.6, CineLib.P("player", Vector3(0.0, 9.2, -5.0), "door"), CineLib.P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": CineLib.P("player", Vector3(0.45, 1.9, 1.6), "door"), "look_to": CineLib.P("player", Vector3(0.0, 1.55, 0.0)), "fov_to": 38.0, "ease": "inout"}),
		],
		"cues": [{"t": 0.3, "do": "silence", "secs": 9.0}, {"t": 5.6, "do": "bell", "must": true}, {"t": 9.6, "do": "music", "kind": "grief", "secs": 5.0}],
		"subs": subs,
	}


## The keep's last night: the wanderer's face, a dolly back to the door and the fire of Hearthward through it, the focus pulled
## out to it. 12 s. (The card THE DOOR IS SHUT is the story's own, shown when this ends.)
static func _ending_door(_ctx: Dictionary) -> Dictionary:
	return {
		"id": "ending_door", "bars": 0.115, "give_back": 1.4, "life": ["player"],
		"anchors": {"hearth": {"group": "brazier", "h": 1.2}},
		"shots": [
			CineLib.shot(3.8, CineLib.P("player", Vector3(0.45, 1.62, 1.35), "hearth"), CineLib.P("player", Vector3(0.0, 1.55, 0.0)), 36.0,
				{"pos_to": CineLib.P("player", Vector3(0.38, 1.6, 1.1), "hearth"), "fov_to": 32.0, "dof": 0.8, "focus": CineLib.P("player", Vector3(0.0, 1.55, 0.0))}),
			CineLib.shot(4.6, CineLib.P("player", Vector3(0.38, 1.6, 1.1), "hearth"), CineLib.P("player", Vector3(0.0, 1.55, 0.0)), 32.0,
				{"pos_to": CineLib.P("player", Vector3(0.2, 1.7, -1.6), "hearth"), "look_to": CineLib.P("hearth", Vector3(0.0, 1.4, 0.0)), "fov_to": 44.0,
				"dof": 0.8, "focus": CineLib.P("player", Vector3(0.0, 1.55, 0.0)), "focus_to": CineLib.P("hearth", Vector3(0.0, 1.2, 0.0)), "ease": "inout"}),
			CineLib.shot(3.6, CineLib.P("player", Vector3(0.2, 1.7, -1.6), "hearth"), CineLib.P("hearth", Vector3(0.0, 1.4, 0.0)), 44.0,
				{"pos_to": CineLib.P("player", Vector3(0.1, 1.75, -1.0), "hearth"), "fov_to": 40.0, "dof": 0.6, "focus": CineLib.P("hearth", Vector3(0.0, 1.2, 0.0))}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 5.0}, {"t": 5.0, "do": "music", "kind": "bed", "secs": 8.0}],
		"subs": [],
	}
