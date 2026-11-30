extends RefCounted
## The story's scenes (CineLib's second table). Offsets from nodes and records only: the brazier the wanderer kindled (the
## context's "fire"), the wanderer, the Warden's arena (found by id in its group), the nearest fire, a fallen great one's last
## place, a ward, an NPC, a town's or a wonder's middle (read from their own tables, never written here). Subtitles are read
## from the story's own tables (AurelVoice.LINES, DialogueDB), never copied here. Load by path (no class_name); CineLib is the
## front door. Who triggers which scene: core/cine/cine_triggers.gd (every one a signal or a record can start), the story's own
## beats (story.gd: the two endings, and Brannoc's bell as his conversation opens once both keepers are down).
##
## (30 Nov, the story audit's section 7.2 and the camera audit's CAM-27: the keepers' falls, the first bell answered, the summit
## ward answering, the first sight of the Rift, the latch, arriving at each Reach town, Maud's door, Iorweth going home, the
## first hollowing, the three wonders and Brannoc's bell were text or nothing; each is a short scene now, once per save.)

const SCENES := {
	"first_fire": &"_first_fire", "aurel_summit": &"_aurel_summit", "ending_sky": &"_ending_sky", "ending_door": &"_ending_door",
	"fall_thornwarden": &"_fall", "fall_bone_abbot": &"_fall", "fall_r37_anchoress": &"_fall", "fall_r37_hierarch": &"_fall",
	"bell_first": &"_bell_first", "summit_ward": &"_summit_ward", "rift_first": &"_rift_first", "latch": &"_latch",
	"town_reedholm": &"_town", "town_fallowmere": &"_town", "town_lastlight": &"_town",
	"maud_door": &"_maud_door", "iorweth_home": &"_iorweth_home", "first_hollowed": &"_first_hollowed",
	"wonder_sky_chain": &"_wonder", "wonder_upward_falls": &"_wonder", "wonder_star_crater": &"_wonder",
	"brannoc_bell": &"_brannoc_bell",
}

## The wonders: the WorldLanes site each stands on (its middle is the anchor) and how tall it reads (the tilt climbs that far).
const WONDERS := {
	"sky_chain": {"site": "sky_chain", "h": 60.0},
	"upward_falls": {"site": "upward_falls_weir", "h": 44.0},
	"star_crater": {"site": "star_crater_ground", "h": 14.0},
}

const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const TownPlan := preload("res://core/world/realm/reach_towns_plan.gd")


static func has(id: String) -> bool:
	return SCENES.has(id)


static func scene(id: String, ctx: Dictionary) -> CineScene:
	var c := ctx.duplicate()
	c["scene_id"] = id
	return CineScene.from_table(Callable(load("res://core/cine/cine_lib_story.gd"), SCENES[id]).call(c))


static func _aurel_lines() -> Dictionary:
	return (load("res://core/story/aurel_voice.gd") as GDScript).get_script_constant_map().get("LINES", {})


static func _dialogue() -> Dictionary:
	return (load("res://core/story/dialogue_db.gd") as GDScript).get_script_constant_map()


## Who the voice from the sky is, on screen (30 Nov, the story audit's ST-7): his name is the phase-III reveal (LORE.md, "Staged
## reveal"), so until a great one has fallen or the third edict has been read he is only "A voice from the sky".
static func aurel_who() -> String:
	return "Aurel" if not Travel.bosses_slain.is_empty() or CodexStore.has_read("rim_edict_3") else "A voice from the sky"


## Aurel's line as subtitles from t0, split at its own "..." and timed by length over `total` seconds, plus the voice cue. With
## ctx "lines" false (the line was already said by the quiet-moment queue) the scene is wordless: no subtitles, no cue.
static func _aurel(id: String, t0: float, total: float, ctx := {}) -> Dictionary:
	if not bool(ctx.get("lines", true)):
		return {"subs": [], "cues": []}
	var line := String(_aurel_lines().get(id, ""))
	if line == "":
		return {"subs": [], "cues": []}
	var parts := line.split("...", false)
	var chars := 0.0
	for p: String in parts:
		chars += p.length()
	var subs: Array = []
	var t := t0
	var who := aurel_who()
	for i in parts.size():
		var txt := (parts[i].strip_edges() if i == 0 else "..." + parts[i].strip_edges())
		var span := total * float(parts[i].length()) / maxf(chars, 1.0)
		subs.append({"t": t, "len": maxf(span - 0.2, 1.4), "text": txt, "who": who})
		t += span
	return {"subs": subs, "cues": [{"t": t0, "do": "aurel", "id": id}]}


## A spoken line as subtitles: split at its sentences and timed by length over `total` seconds from t0.
static func _said(text: String, who: String, t0: float, total: float) -> Array:
	var out: Array = []
	if text == "":
		return out
	var parts: Array[String] = []
	var cur := ""
	for ch: String in text:
		cur += ch
		if ch in [".", "?", "!"] and cur.strip_edges().length() > 12:
			parts.append(cur.strip_edges())
			cur = ""
	if cur.strip_edges() != "":
		parts.append(cur.strip_edges())
	var chars := 0.0
	for p: String in parts:
		chars += p.length()
	var t := t0
	for p: String in parts:
		var span := total * float(p.length()) / maxf(chars, 1.0)
		out.append({"t": t, "len": maxf(span - 0.15, 1.3), "text": p, "who": who})
		t += span
	return out


static func P(a: String, o := Vector3.ZERO, f := "", k := false) -> Dictionary:
	return CineLib.P(a, o, f, k)


static func S(len_s: float, pos: Dictionary, look: Dictionary, fov: float, extra := {}) -> Dictionary:
	return CineLib.shot(len_s, pos, look, fov, extra)


## The first fire: the flame from the ground (low, the heat of it), up the sparks toward where the Stair stands, Aurel's line from
## there, and down to the wanderer's face in its light. World running (the fire is catching); 12 s. The focus pulls are near-only.
static func _first_fire(ctx: Dictionary) -> Dictionary:
	var au := _aurel("fire_1", 4.6, 7.0, ctx)
	return {
		"id": "first_fire", "bars": 0.11, "flag": "cine_first_fire", "give_back": 1.2, "life": ["player"],
		"anchors": {"fire": {"ctx": "fire", "h": 1.2}, "door": {"boss_arena": "ascended_warden", "h": 1.0}},
		"shots": [
			S(2.4, P("fire", Vector3(0.75, 0.2, 0.95), "player"), P("fire", Vector3(0.0, 1.1, 0.0)), 58.0,
				{"pos_to": P("fire", Vector3(0.55, 0.32, 0.72), "player"), "look_to": P("fire", Vector3(0.0, 1.6, 0.0)), "fov_to": 52.0,
				"dof": 0.5, "focus": P("fire", Vector3(0.0, 1.0, 0.0))}),
			# (30 Nov, story audit ST-6: the sparks' tilt climbs toward the Stair, not toward whatever lay past the fire from the wanderer)
			{"len": 3.2, "path": [P("fire", Vector3(0.55, 0.32, 0.72), "player"), P("fire", Vector3(1.6, 2.2, 2.2), "player"), P("fire", Vector3(3.0, 5.6, 4.2), "player")],
				"look": P("fire", Vector3(0.0, 1.6, 0.0)), "look_to": P("fire", Vector3(0.0, 14.0, 6.0), "door"), "fov": 52.0, "fov_to": 46.0, "shake": 0.04},
			S(3.8, P("fire", Vector3(3.0, 5.6, 4.2), "player"), P("fire", Vector3(0.0, 14.0, 6.0), "door"), 46.0,
				{"look_to": P("door", Vector3(0.0, 30.0, 0.0)), "fov_to": 40.0, "pos_to": P("fire", Vector3(2.4, 5.2, 3.6), "player")}),
			S(2.6, P("player", Vector3(0.5, 1.7, 2.1), "fire"), P("player", Vector3(0.0, 1.55, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(0.36, 1.62, 1.55), "fire"), "fov_to": 34.0, "dof": 0.7, "focus": P("player", Vector3(0.0, 1.55, 0.0))}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "stinger", "music": -8.0, "amb": -4.0, "hold": 4.0, "release": 3.0}, {"t": 1.0, "do": "music", "kind": "bed", "secs": 12.0}],
		"subs": au.subs,
	}


## Aurel at the summit: over the wanderer's shoulder up the dais, the tilt up the sky, the sky held. The door listens; 9 s.
static func _aurel_summit(ctx: Dictionary) -> Dictionary:
	var au := _aurel("summit", 2.4, 6.0, ctx)
	return {
		"id": "aurel_summit", "bars": 0.11, "flag": "cine_aurel_summit", "give_back": 1.2, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			S(3.0, P("player", Vector3(0.55, 1.9, -1.7), "door"), P("door", Vector3(0.0, 5.0, 0.0)), 54.0,
				{"pos_to": P("player", Vector3(0.45, 1.85, -1.1), "door"), "fov_to": 50.0}),
			S(3.4, P("player", Vector3(0.45, 1.85, -1.1), "door"), P("door", Vector3(0.0, 5.0, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(0.4, 2.7, -1.5), "door"), "look_to": P("sky", Vector3(0.0, -30.0, 0.0)), "fov_to": 56.0}),
			S(2.6, P("player", Vector3(0.4, 2.7, -1.5), "door"), P("sky", Vector3(0.0, -30.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(0.34, 3.0, -1.9), "door"), "fov_to": 60.0}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "music", "kind": "dread", "secs": 9.0}],
		"subs": au.subs,
	}


## After the Warden: the wanderer small on the dais under the sky, a slow crane up as it stops turning, the one bell, the three
## lines of the ending (DialogueDB.ENDING), the descent to the wanderer. 15 s.
static func _ending_sky(_ctx: Dictionary) -> Dictionary:
	var lines: Array = _dialogue().get("ENDING", [])
	var subs: Array = []
	var at := [1.2, 8.4, 12.0]
	var len_s := [3.2, 3.2, 3.4]
	for i in mini(lines.size(), 3):
		subs.append({"t": at[i], "len": len_s[i], "text": String(lines[i])})
	return {
		"id": "ending_sky", "bars": 0.115, "give_back": 1.6, "skippable": true, "life": ["player"], "fade_in": 0.0,
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			S(4.0, P("player", Vector3(0.6, 1.5, -2.3), "door"), P("sky", Vector3(0.0, -35.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(0.5, 1.9, -1.8), "door"), "fov_to": 60.0}),
			S(5.0, P("player", Vector3(0.5, 1.9, -1.8), "door"), P("sky", Vector3(0.0, -35.0, 0.0)), 60.0,
				{"pos_to": P("player", Vector3(0.0, 8.5, -4.5), "door"), "look_to": P("sky", Vector3(0.0, 0.0, 0.0)), "fov_to": 66.0, "ease": "inout"}),
			S(3.4, P("player", Vector3(0.0, 8.5, -4.5), "door"), P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": P("player", Vector3(0.0, 9.2, -5.0), "door"), "shake": 0.0}),
			S(2.6, P("player", Vector3(0.0, 9.2, -5.0), "door"), P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": P("player", Vector3(0.45, 1.9, 1.6), "door"), "look_to": P("player", Vector3(0.0, 1.55, 0.0)), "fov_to": 38.0, "ease": "inout"}),
		],
		"cues": [{"t": 0.3, "do": "silence", "secs": 9.0}, {"t": 5.6, "do": "bell", "must": true}, {"t": 9.6, "do": "music", "kind": "grief", "secs": 5.0}],
		"subs": subs,
	}


## The keep's last night: the wanderer's face, a dolly back to the door and the fire of Hearthward through it, the focus pulled
## out to it (near DoF: the wanderer in the foreground softens as the fire sharpens; nothing past the fire is ever blurred). 12 s.
## (The card THE DOOR IS SHUT is the story's own, shown when this ends. It starts from the conversation's lens: TalkFrame.release_now.)
static func _ending_door(_ctx: Dictionary) -> Dictionary:
	return {
		"id": "ending_door", "bars": 0.115, "give_back": 1.4, "life": ["player"],
		"anchors": {"hearth": {"group": "brazier", "h": 1.2}},
		"shots": [
			S(3.8, P("player", Vector3(0.45, 1.62, 1.35), "hearth"), P("player", Vector3(0.0, 1.55, 0.0)), 36.0,
				{"pos_to": P("player", Vector3(0.38, 1.6, 1.1), "hearth"), "fov_to": 32.0, "dof": 0.8, "focus": P("player", Vector3(0.0, 1.55, 0.0))}),
			S(4.6, P("player", Vector3(0.38, 1.6, 1.1), "hearth"), P("player", Vector3(0.0, 1.55, 0.0)), 32.0,
				{"pos_to": P("player", Vector3(0.2, 1.7, -1.6), "hearth"), "look_to": P("hearth", Vector3(0.0, 1.4, 0.0)), "fov_to": 44.0,
				"dof": 0.8, "focus": P("player", Vector3(0.0, 1.55, 0.0)), "focus_to": P("hearth", Vector3(0.0, 1.2, 0.0)), "ease": "inout"}),
			S(3.6, P("player", Vector3(0.2, 1.7, -1.6), "hearth"), P("hearth", Vector3(0.0, 1.4, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.1, 1.75, -1.0), "hearth"), "fov_to": 40.0, "dof": 0.6, "focus": P("hearth", Vector3(0.0, 1.2, 0.0))}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 5.0}, {"t": 5.0, "do": "music", "kind": "bed", "secs": 8.0}],
		"subs": [],
	}


# --- the great ones' falls (CineTriggers: Events.boss_slain, the Warden's is the ending's) ----------------------------------

## A keeper falls: low on the body as it settles, the crane up off it to the sky, the sky held while Aurel speaks of it. 9.4 s.
## ctx: "boss" (the node, if it still stands), "boss_at" (where it fell) and "boss_h" (its height, measured as it fell). The
## great one's last words are the arena's own line at the top of the screen (boss_arena.gd emote), not repeated here. The
## Anchoress's opens on her face ("I can stop"); the Crown's holds longer on the empty throat of the horn.
static func _fall(ctx: Dictionary) -> Dictionary:
	var id := String(ctx.get("scene_id", "fall_thornwarden"))
	var boss_id := id.trim_prefix("fall_")
	var h := clampf(float(ctx.get("boss_h", 3.0)), 1.6, 9.0)
	var at: Vector3 = ctx.get("boss_at", Vector3.ZERO)
	var bn: Variant = ctx.get("boss")
	if is_instance_valid(bn):
		at = (bn as Node3D).global_position
	var au := _aurel("boss_" + boss_id, 4.6, 4.8, ctx)
	var first: Dictionary
	if boss_id == "r37_anchoress":
		first = S(2.8, P("fell", Vector3(-0.12, 0.78, 0.62), "player", true), P("fell", Vector3(0.0, 0.78, 0.0), "", true), 34.0,
			{"pos_to": P("fell", Vector3(-0.06, 0.76, 0.5), "player", true), "fov_to": 30.0, "dof": 0.6, "focus": P("fell", Vector3(0.0, 0.78, 0.0), "", true), "shake": 0.02})
	else:
		first = S(2.8, P("fell", Vector3(-0.55, 0.12, 0.7), "player", true), P("fell", Vector3(0.0, 0.15, 0.0), "", true), 46.0,
			{"pos_to": P("fell", Vector3(-0.45, 0.16, 0.55), "player", true), "fov_to": 42.0, "dof": 0.5, "focus": P("fell", Vector3(0.0, 0.15, 0.0), "", true)})
	var hold := 3.8 if boss_id != "r37_hierarch" else 4.6
	return {
		"id": id, "bars": 0.11, "flag": "cine_" + id, "give_back": 1.3, "hold_boss": false, "life": ["player"],
		"anchors": {"fell": {"point": at, "h": h}, "sky": {"above": "fell", "up": 60.0}},
		"shots": [
			first,
			S(2.8, P("fell", Vector3(0.5, 0.3, 1.1), "player", true), P("fell", Vector3(0.0, 0.3, 0.0), "", true), 50.0,
				{"pos_to": P("fell", Vector3(0.3, 1.5, 1.5), "player", true), "look_to": P("sky", Vector3(0.0, -20.0, 0.0)), "fov_to": 58.0, "ease": "inout"}),
			S(hold, P("fell", Vector3(0.3, 1.5, 1.5), "player", true), P("sky", Vector3(0.0, -20.0, 0.0)), 58.0,
				{"pos_to": P("fell", Vector3(0.24, 1.62, 1.7), "player", true), "fov_to": 54.0, "shake": 0.0}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "music", "kind": "grief", "secs": 9.0}],
		"subs": au.subs,
	}


# --- the peal and the climb --------------------------------------------------------------------------------------------

## The first of the Founder's bells answered: the wanderer at the bell, low, looking up the frame it hangs in; a cut to the
## summit's sky from where he stands, the stroke heard there (Aurel's bell); held while Aurel speaks of it. 8 s.
static func _bell_first(ctx: Dictionary) -> Dictionary:
	var au := _aurel("bell", 3.0, 4.8, ctx)
	return {
		"id": "bell_first", "bars": 0.11, "flag": "cine_bell_first", "give_back": 1.2, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			S(2.8, P("player", Vector3(1.3, 0.5, 2.0), "door"), P("player", Vector3(0.0, 1.8, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(1.0, 0.6, 1.7), "door"), "look_to": P("player", Vector3(0.0, 4.0, 0.4), "door"), "fov_to": 56.0}),
			S(2.4, P("player", Vector3(0.45, 1.9, -1.4), "door"), P("sky", Vector3(0.0, -40.0, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.4, 2.0, -1.2), "door"), "fov_to": 40.0, "cut": true}),
			S(2.8, P("player", Vector3(0.4, 2.0, -1.2), "door"), P("sky", Vector3(0.0, -40.0, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(0.35, 2.1, -1.0), "door"), "fov_to": 36.0, "shake": 0.0}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "stinger", "music": -9.0, "amb": -5.0, "hold": 6.0, "release": 2.5}],
		"subs": au.subs,
	}


## The summit ward answers (heart and crown carried to it): the veil lifting from the wanderer's side, then the look up the Ward
## Stair to the dais. 6 s, wordless (the Chronicle writes it; the ward's own release tween is the event). ctx "ward": the seal.
static func _summit_ward(_ctx: Dictionary) -> Dictionary:
	return {
		"id": "summit_ward", "bars": 0.11, "flag": "cine_summit_ward", "give_back": 1.1, "life": ["player"],
		"anchors": {"ward": {"ctx": "ward", "h": 3.0}, "door": {"boss_arena": "ascended_warden", "h": 1.0}},
		"shots": [
			S(2.6, P("player", Vector3(0.7, 1.7, -1.6), "ward"), P("ward", Vector3(0.0, 1.8, 0.0)), 48.0,
				{"pos_to": P("player", Vector3(0.55, 1.8, -1.2), "ward"), "look_to": P("ward", Vector3(0.0, 3.6, 0.0)), "fov_to": 44.0}),
			S(3.4, P("player", Vector3(0.55, 1.8, -1.2), "door"), P("door", Vector3(0.0, 6.0, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(0.3, 2.6, -2.0), "door"), "look_to": P("door", Vector3(0.0, 18.0, 0.0)), "fov_to": 46.0, "ease": "inout"}),
		],
		"cues": [{"t": 0.0, "do": "stinger", "music": -6.0, "amb": -4.0, "hold": 4.0, "release": 2.0}],
		"subs": [],
	}


## The first sight of the Rift (the region first walked, from the Crossing's lip): over the wanderer's shoulder to the summit,
## the crane up and back over the burning ground, the turning sky held while Aurel speaks. 10 s.
static func _rift_first(ctx: Dictionary) -> Dictionary:
	var au := _aurel("rift", 2.2, 7.2, ctx)
	return {
		"id": "rift_first", "bars": 0.11, "flag": "cine_rift_first", "give_back": 1.3, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			S(3.4, P("player", Vector3(0.6, 1.8, -1.9), "door"), P("door", Vector3(0.0, 8.0, 0.0)), 54.0,
				{"pos_to": P("player", Vector3(0.5, 1.8, -1.4), "door"), "fov_to": 48.0}),
			S(3.4, P("player", Vector3(0.5, 1.8, -1.4), "door"), P("door", Vector3(0.0, 8.0, 0.0)), 48.0,
				{"pos_to": P("player", Vector3(0.0, 6.5, -5.0), "door"), "look_to": P("sky", Vector3(0.0, -45.0, 0.0)), "fov_to": 56.0, "ease": "inout"}),
			S(3.2, P("player", Vector3(0.0, 6.5, -5.0), "door"), P("sky", Vector3(0.0, -45.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(0.0, 7.0, -5.6), "door"), "fov_to": 52.0, "shake": 0.0}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "music", "kind": "dread", "secs": 10.0}],
		"subs": au.subs,
	}


## The latch, chosen (quest the_latch): low behind the wanderer on the dais, the door in the sky over him; the crane up toward
## it; held. 9 s, wordless (the choice's own words were just read in the box).
static func _latch(_ctx: Dictionary) -> Dictionary:
	return {
		"id": "latch", "bars": 0.115, "flag": "cine_latch", "give_back": 1.4, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "sky": {"above": "door", "up": 90.0}},
		"shots": [
			S(3.0, P("player", Vector3(0.5, 0.6, -1.6), "door"), P("sky", Vector3(0.0, -50.0, 0.0)), 58.0,
				{"pos_to": P("player", Vector3(0.4, 0.7, -1.3), "door"), "fov_to": 54.0}),
			S(3.4, P("player", Vector3(0.4, 0.7, -1.3), "door"), P("sky", Vector3(0.0, -50.0, 0.0)), 54.0,
				{"pos_to": P("player", Vector3(0.0, 6.0, -4.0), "door"), "look_to": P("sky", Vector3(0.0, -30.0, 0.0)), "fov_to": 60.0, "ease": "inout"}),
			S(2.6, P("player", Vector3(0.0, 6.0, -4.0), "door"), P("sky", Vector3(0.0, -30.0, 0.0)), 60.0,
				{"pos_to": P("player", Vector3(0.0, 6.4, -4.4), "door"), "shake": 0.0}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 7.0}],
		"subs": [],
	}


# --- arrivals ----------------------------------------------------------------------------------------------------------

## Arriving at a Reach town (Reedholm, Fallowmere, Lastlight): over the wanderer's shoulder toward its middle, the rise up and over
## it, held; its name and its line on a card (reach_towns_plan.gd's own words). 8 s. ctx "at": the town's middle on the ground.
static func _town(ctx: Dictionary) -> Dictionary:
	var id := String(ctx.get("scene_id", "town_reedholm"))
	var t: Dictionary = TownPlan.TOWNS.get(id.trim_prefix("town_"), {})
	var at: Vector3 = ctx.get("at", Vector3.ZERO)
	var line := String(t.get("line", ""))
	return {
		"id": id, "bars": 0.11, "flag": "cine_" + id, "give_back": 1.3, "life": ["player"],
		"anchors": {"town": {"point": at, "h": 1.0}},
		"shots": [
			S(3.0, P("player", Vector3(0.7, 1.8, -2.0), "town"), P("town", Vector3(0.0, 3.0, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(0.55, 1.9, -1.4), "town"), "fov_to": 44.0}),
			S(3.2, P("player", Vector3(0.55, 1.9, -1.4), "town"), P("town", Vector3(0.0, 3.0, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.0, 7.0, -4.5), "town"), "look_to": P("town", Vector3(0.0, 1.5, 0.0)), "fov_to": 52.0, "ease": "inout"}),
			S(1.8, P("player", Vector3(0.0, 7.0, -4.5), "town"), P("town", Vector3(0.0, 1.5, 0.0)), 52.0,
				{"pos_to": P("player", Vector3(0.0, 7.3, -4.9), "town"), "shake": 0.0}),
		],
		"cues": [{"t": 3.4, "do": "title", "text": String(t.get("name", "")).to_upper(), "sub": line[0].to_upper() + line.substr(1) if line != "" else "", "secs": 3.4},
			{"t": 0.0, "do": "music", "kind": "bed", "secs": 8.0}],
		"subs": [],
	}


## A wonder first seen (the Sky Chain, the Upward Falls, the Star-fall Crater): over the wanderer's shoulder, the tilt up the
## height of it, held. 8 s, wordless. ctx "at": the middle of its site on its floor (WorldLanes, the wonder's own record).
static func _wonder(ctx: Dictionary) -> Dictionary:
	var id := String(ctx.get("scene_id", "wonder_sky_chain"))
	var w: Dictionary = WONDERS.get(id.trim_prefix("wonder_"), {"h": 20.0})
	var h := float(w.get("h", 20.0))
	var at: Vector3 = ctx.get("at", Vector3.ZERO)
	return {
		"id": id, "bars": 0.11, "flag": "cine_" + id, "give_back": 1.3, "life": ["player"],
		"anchors": {"wonder": {"point": at, "h": h}},
		"shots": [
			S(3.0, P("player", Vector3(0.6, 1.8, -1.8), "wonder"), P("wonder", Vector3(0.0, 0.25, 0.0), "", true), 50.0,
				{"pos_to": P("player", Vector3(0.5, 1.9, -1.4), "wonder"), "fov_to": 46.0}),
			S(3.4, P("player", Vector3(0.5, 1.9, -1.4), "wonder"), P("wonder", Vector3(0.0, 0.25, 0.0), "", true), 46.0,
				{"pos_to": P("player", Vector3(0.3, 3.0, -3.2), "wonder"), "look_to": P("wonder", Vector3(0.0, 0.95, 0.0), "", true), "fov_to": 58.0, "ease": "inout"}),
			S(1.6, P("player", Vector3(0.3, 3.0, -3.2), "wonder"), P("wonder", Vector3(0.0, 0.95, 0.0), "", true), 58.0,
				{"pos_to": P("player", Vector3(0.25, 3.2, -3.5), "wonder"), "shake": 0.0}),
		],
		"cues": [{"t": 0.0, "do": "stinger", "music": -6.0, "amb": -3.0, "hold": 5.0, "release": 2.5}],
		"subs": [],
	}


# --- people ------------------------------------------------------------------------------------------------------------

## Maud's door, answered or not (quest three_knocks, its pick): the door close, the wanderer before it, the pull back to the house
## and its lit window. 8 s, wordless (the choice's words were just read). ctx "at": the door (the task's own record).
static func _maud_door(ctx: Dictionary) -> Dictionary:
	var at: Vector3 = ctx.get("at", Vector3.ZERO)
	return {
		"id": "maud_door", "bars": 0.11, "flag": "cine_maud_door", "give_back": 1.3, "life": ["player"],
		"anchors": {"door": {"point": at, "h": 1.0}},
		"shots": [
			S(3.0, P("door", Vector3(0.6, 1.5, 1.6), "player"), P("door", Vector3(0.0, 1.3, 0.0)), 40.0,
				{"pos_to": P("door", Vector3(0.45, 1.5, 1.25), "player"), "fov_to": 36.0, "dof": 0.4, "focus": P("door", Vector3(0.0, 1.3, 0.0))}),
			S(2.6, P("player", Vector3(1.8, 1.5, 0.3), "door"), P("player", Vector3(0.0, 1.5, 0.5), "door"), 40.0,
				{"pos_to": P("player", Vector3(1.6, 1.55, 0.4), "door"), "cut": true}),
			S(2.4, P("player", Vector3(1.6, 1.55, 0.4), "door"), P("door", Vector3(0.0, 1.6, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(1.2, 2.6, -4.0), "door"), "fov_to": 48.0, "ease": "inout"}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 6.0}, {"t": 2.0, "do": "music", "kind": "grief", "secs": 6.0}],
		"subs": [],
	}


## Iorweth goes home (quest last_ringer done): him in the road, the lens holding behind the wanderer as he goes (his own routine
## walks him; the world runs), the rise to the road and its lamps. 10 s, wordless. ctx "npc": the pilgrim.
static func _iorweth_home(_ctx: Dictionary) -> Dictionary:
	return {
		"id": "iorweth_home", "bars": 0.11, "flag": "cine_iorweth_home", "give_back": 1.3, "life": ["player", "npc"],
		"anchors": {},
		"shots": [
			S(3.2, P("player", Vector3(0.7, 1.8, -1.8), "npc"), P("npc", Vector3(0.0, 1.5, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(0.6, 1.85, -1.5), "npc"), "fov_to": 36.0}),
			S(3.6, P("player", Vector3(0.6, 1.85, -1.5), "npc"), P("npc", Vector3(0.0, 1.4, 0.0)), 36.0,
				{"pos_to": P("player", Vector3(0.3, 3.2, -3.5), "npc"), "fov_to": 44.0, "ease": "inout"}),
			S(3.2, P("player", Vector3(0.3, 3.2, -3.5), "npc"), P("npc", Vector3(0.0, 1.0, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.0, 4.5, -5.0), "npc"), "shake": 0.0}),
		],
		"cues": [{"t": 0.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 2.0}, {"t": 0.5, "do": "music", "kind": "bed", "secs": 10.0}],
		"subs": [],
	}


## The first time the wanderer is hollowed: back at the fire, low on him as he rises in its light, then behind him and the way
## back out into the dark; Aurel's "You came back from that". 6 s.
static func _first_hollowed(ctx: Dictionary) -> Dictionary:
	var au := _aurel("hollowed", 0.8, 5.0, ctx)
	return {
		"id": "first_hollowed", "bars": 0.11, "flag": "cine_first_hollowed", "give_back": 1.2, "life": ["player"],
		"anchors": {"fire": {"group": "brazier", "h": 1.2}},
		"shots": [
			S(2.6, P("player", Vector3(0.8, 0.5, 1.6), "fire"), P("player", Vector3(0.0, 1.2, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.7, 0.6, 1.4), "fire"), "look_to": P("player", Vector3(0.0, 1.6, 0.0)), "fov_to": 40.0,
				"dof": 0.4, "focus": P("player", Vector3(0.0, 1.5, 0.0))}),
			S(3.4, P("player", Vector3(0.5, 2.2, -2.4), "fire"), P("fire", Vector3(0.0, 1.0, 0.0)), 46.0,
				{"pos_to": P("player", Vector3(0.4, 2.4, -2.9), "fire"), "look_to": P("player", Vector3(0.0, 1.2, -6.0), "fire"), "fov_to": 50.0, "ease": "inout"}),
		],
		"cues": au.cues + [{"t": 0.0, "do": "music", "kind": "grief", "secs": 6.0}],
		"subs": au.subs,
	}


## Brannoc's bell (both keepers down, the act turning: the door is hung to a bell, not a crown): his face, close; over his
## shoulder to the wanderer; the pull back to the room, the Keg going on round them. 12 s. ctx "npc": Brannoc. His words are
## DialogueDB brannoc's node "reveal" when the story has one (subtitled), else the scene is wordless and his conversation says it.
static func _brannoc_bell(ctx: Dictionary) -> Dictionary:
	var npc := ctx.get("npc") as Node3D
	var eye := 1.38
	if npc != null and npc.has_meta(&"cine_eye"):
		eye = float(npc.get_meta(&"cine_eye"))
	var conv: Dictionary = (_dialogue().get("CONV", {}) as Dictionary).get("brannoc", {})
	var reveal: Dictionary = (conv.get("nodes", {}) as Dictionary).get("reveal", {})
	var subs := _said(String(reveal.get("say", "")), String(conv.get("name", "Brannoc")), 0.8, 10.4)
	return {
		"id": "brannoc_bell", "bars": 0.11, "flag": "cine_brannoc_bell", "give_back": 1.2, "life": ["player", "npc"],
		"anchors": {"face": {"ctx": "npc", "dy": eye, "h": 1.0}},
		"shots": [
			S(4.0, P("face", Vector3(0.32, 0.05, 0.95), "player"), P("face", Vector3(0.0, 0.0, 0.0)), 32.0,
				{"pos_to": P("face", Vector3(0.26, 0.04, 0.78), "player"), "fov_to": 28.0, "dof": 0.5, "focus": P("face", Vector3.ZERO), "shake": 0.015}),
			S(4.0, P("face", Vector3(0.45, 0.1, -0.9), "player"), P("player", Vector3(0.0, 1.6, 0.0)), 34.0,
				{"pos_to": P("face", Vector3(0.4, 0.1, -0.8), "player"), "fov_to": 31.0, "cut": true}),
			S(4.0, P("face", Vector3(1.6, 0.9, 1.8), "player"), P("face", Vector3(0.0, -0.2, 0.0)), 40.0,
				{"pos_to": P("face", Vector3(2.2, 1.3, 2.6), "player"), "fov_to": 46.0, "cut": true}),
		],
		"cues": [{"t": 0.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 4.0}, {"t": 0.8, "do": "speak", "actor": "npc", "secs": 3.0},
			{"t": 4.0, "do": "music", "kind": "bed", "secs": 8.0}],
		"subs": subs,
	}
