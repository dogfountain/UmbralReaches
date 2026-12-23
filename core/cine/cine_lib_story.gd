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
const Crossing := preload("res://core/world/realm/rift/crossing.gd")
const WanderCast := preload("res://core/life/village/village_cast_wanderer.gd")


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


## A place first seen (1 Dec, Luke: "all the panning shots, wherever they happen, are bad": the old reveals were three stop-start
## lerps over the right shoulder, the staff's light flaring in the lens, then a climb into the trees looking at the sky). One eased
## Catmull-Rom move: it opens on the wanderer from his left (the staff's light off the lens), him on the left third looking into
## the frame; the crane rises and swings up behind him to his right while the look climbs off his hood to the place, so he slides
## down the frame as the foreground the place is measured against (parallax); it settles on a held, composed view: the place right
## of centre, him low on the left. The hand-back's arc brings the lens down behind him. `up`: how high the crane ends (m).
static func _reveal(place: String, look: Dictionary, up: float, move: float, hold: float, fov := 52.0) -> Array:
	var end := P("player", Vector3(0.55, up, -up * 1.2), place)   # (behind him: a swing out to his side met walls and towers)
	return [
		{"len": move, "ease": "inout", "fov": fov - 8.0, "fov_to": fov, "shake": 0.015, "third": Vector2(-0.5, 0.0), "third_to": Vector2(0.55, 0.0),
			"path": [P("player", Vector3(-1.25, 1.55, -1.25), place), P("player", Vector3(-0.2, 1.1 + up * 0.5, -0.8 - up * 0.7), place), end],
			"look_path": [P("player", Vector3(0.0, 1.45, 0.0)), P("player", Vector3(0.0, 1.9, 6.0), place), look]},
		S(hold, end, look, fov, {"pos_to": P("player", Vector3(0.5, up + 0.12, -up * 1.2 + 0.45), place), "fov_to": fov - 3.0, "third": Vector2(0.55, 0.0), "shake": 0.0}),
	]


## The first fire: the flame from the ground (low, the heat of it), round the fire to its far side, the wanderer held through the
## flame while Aurel speaks, and a cut to his face in its light. World running (the fire is catching); 12 s. The focus pulls are near-only.
static func _first_fire(ctx: Dictionary) -> Dictionary:
	var au := _aurel("fire_1", 4.6, 7.0, ctx)
	return {
		"id": "first_fire", "bars": 0.11, "flag": "cine_first_fire", "give_back": 1.2, "life": ["player"],
		"anchors": {"fire": {"ctx": "fire", "h": 1.2}, "door": {"boss_arena": "ascended_warden", "h": 1.0}},
		"shots": [
			# (1 Dec: it opened inside the bowl; it starts beside the fire now, the flame filling the right of the frame)
			S(2.4, P("fire", Vector3(1.5, 0.55, 1.9), "player"), P("fire", Vector3(0.0, 1.1, 0.0)), 58.0,
				{"pos_to": P("fire", Vector3(1.2, 0.65, 1.5), "player"), "look_to": P("fire", Vector3(0.0, 1.6, 0.0)), "fov_to": 52.0,
				"dof": 0.5, "focus": P("fire", Vector3(0.0, 1.0, 0.0)), "ease": "in"}),
			# (30 Nov, story audit ST-6: the sparks' tilt climbs toward the Stair, not toward whatever lay past the fire from the wanderer)
			# (1 Dec: the tilt to the Stair rose into the birch over the fire and held on its leaves for 8 s. It circles the fire at
			# its own height now, to the far side of it, and holds the wanderer through the flame while Aurel speaks)
			{"len": 3.2, "ease": "out", "path": [P("fire", Vector3(1.2, 0.65, 1.5), "player"), P("fire", Vector3(1.8, 1.2, 0.1), "player"), P("fire", Vector3(0.9, 1.6, -1.6), "player")],
				"look": P("fire", Vector3(0.0, 1.6, 0.0)), "look_to": P("player", Vector3(0.0, 1.45, 0.0)), "fov": 52.0, "fov_to": 46.0, "shake": 0.03},
			S(3.8, P("fire", Vector3(0.9, 1.6, -1.6), "player"), P("player", Vector3(0.0, 1.45, 0.0)), 46.0,
				{"pos_to": P("fire", Vector3(0.6, 1.65, -1.95), "player"), "fov_to": 40.0, "third": Vector2(0.3, 0.2), "ease": "out", "shake": 0.015}),
			# a cut down to his face (from his left, the fire's side of the line: the staff's light is off the lens)
			S(2.6, P("player", Vector3(-0.55, 1.68, 2.1), "fire"), P("player", Vector3(0.0, 1.43, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(-0.4, 1.62, 1.55), "fire"), "fov_to": 34.0, "dof": 0.7, "focus": P("player", Vector3(0.0, 1.43, 0.0)),
				"cut": true, "third": Vector2(0.35, 0.25)}),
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
		# (1 Dec: it tilted off the dais into 60 m of empty sky and held there. From his left it sinks low behind him, the look
		# climbing off his hood to the summit over the dais: he is held small at the foot of the frame against it while Aurel speaks)
		"shots": [
			{"len": 5.0, "ease": "inout", "fov": 50.0, "fov_to": 56.0, "shake": 0.015, "third": Vector2(-0.5, 0.0), "third_to": Vector2(0.3, 0.0),
				"path": [P("player", Vector3(-1.25, 1.55, -1.25), "door"), P("player", Vector3(-0.7, 1.1, -2.4), "door"), P("player", Vector3(0.4, 0.8, -3.2), "door")],
				"look_path": [P("player", Vector3(0.0, 1.45, 0.0)), P("door", Vector3(0.0, 6.0, 0.0)), P("door", Vector3(0.0, 10.0, 0.0))]},
			S(4.0, P("player", Vector3(0.4, 0.8, -3.2), "door"), P("door", Vector3(0.0, 10.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(0.5, 0.85, -3.6), "door"), "fov_to": 53.0, "third": Vector2(0.3, 0.0), "shake": 0.0}),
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
			S(4.0, P("player", Vector3(-0.6, 1.5, -2.3), "door"), P("sky", Vector3(0.0, -35.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(-0.5, 1.9, -1.8), "door"), "fov_to": 60.0, "ease": "in"}),
			S(5.0, P("player", Vector3(-0.5, 1.9, -1.8), "door"), P("sky", Vector3(0.0, -35.0, 0.0)), 60.0,
				{"pos_to": P("player", Vector3(0.0, 8.5, -4.5), "door"), "look_to": P("sky", Vector3(0.0, 0.0, 0.0)), "fov_to": 66.0, "ease": "inout"}),
			S(3.4, P("player", Vector3(0.0, 8.5, -4.5), "door"), P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": P("player", Vector3(0.0, 9.2, -5.0), "door"), "shake": 0.0}),
			S(2.6, P("player", Vector3(0.0, 9.2, -5.0), "door"), P("sky", Vector3(0.0, 0.0, 0.0)), 66.0,
				{"pos_to": P("player", Vector3(-0.45, 1.9, 1.6), "door"), "look_to": P("player", Vector3(0.0, 1.43, 0.0)), "fov_to": 38.0, "ease": "inout"}),
		],
		"cues": [{"t": 0.3, "do": "silence", "secs": 9.0}, {"t": 5.6, "do": "bell", "must": true}, {"t": 9.6, "do": "music", "kind": "grief", "secs": 5.0}],
		"subs": subs,
	}


## The keep's last night: the wanderer's face, a dolly round him to the Keg's open door and the night past it, the focus pulled
## out to it (near DoF: the wanderer in the foreground softens as the door sharpens; nothing past it is ever blurred). 12 s.
## (It looked for Hearthward's fire, which stands west of the inn: the shot ended on the inside of the west wall. The door is the thing.)
## (The card THE DOOR IS SHUT is the story's own, shown when this ends. It starts from the conversation's lens: TalkFrame.release_now.)
static func _ending_door(_ctx: Dictionary) -> Dictionary:
	var way := {"group": "brazier", "h": 1.2}                       # (a world with no Keg, a test's: its fire)
	for p: Dictionary in WorldLanes.portals:
		if String(p.name) == "tavern_door":
			way = {"point": p.at, "h": 1.0}
	return {
		"id": "ending_door", "bars": 0.115, "give_back": 1.4, "life": ["player"],
		"anchors": {"door": way},
		"shots": [
			S(3.8, P("player", Vector3(-0.45, 1.62, 1.35), "door"), P("player", Vector3(0.0, 1.43, 0.0)), 36.0,
				{"pos_to": P("player", Vector3(-0.38, 1.6, 1.1), "door"), "fov_to": 32.0, "dof": 0.8, "focus": P("player", Vector3(0.0, 1.43, 0.0)), "ease": "in"}),
			# (1 Dec: the dolly went straight from before his face to behind him, through his hood; it swings round his left side now)
			{"len": 4.6, "ease": "inout", "fov": 32.0, "fov_to": 44.0, "look": P("player", Vector3(0.0, 1.43, 0.0)), "look_to": P("door", Vector3(0.0, 1.4, 0.0)),
				"path": [P("player", Vector3(-0.38, 1.6, 1.1), "door"), P("player", Vector3(-1.3, 1.68, -0.2), "door"), P("player", Vector3(-0.2, 1.7, -1.6), "door")],
				"dof": 0.8, "focus": P("player", Vector3(0.0, 1.43, 0.0)), "focus_to": P("door", Vector3(0.0, 1.2, 0.0))},
			S(3.6, P("player", Vector3(-0.2, 1.7, -1.6), "door"), P("door", Vector3(0.0, 1.4, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(-0.1, 1.75, -1.0), "door"), "fov_to": 40.0, "dof": 0.6, "focus": P("door", Vector3(0.0, 1.2, 0.0)), "ease": "out"}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 5.0}, {"t": 5.0, "do": "music", "kind": "bed", "secs": 8.0}],
		"subs": [],
	}


# --- the great ones' falls (CineTriggers: Events.boss_slain, the Warden's is the ending's) ----------------------------------

## A keeper falls: low on the body as it settles, the crane back and up off it until the place it kept stands over it, held while Aurel
## speaks of it (it tilted to a point 40 m up and held there: black sky, or the pit hall's vault). 9.4 s.
## ctx: "boss" (the node, if it still stands), "boss_at" (where it fell) and "boss_h" (its height, measured as it fell). The
## great one's last words are the arena's own line at the top of the screen (boss_arena.gd emote), not repeated here. The
## Anchoress's opens on her face ("I can stop"); the Crown's holds longer.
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
	var from := Vector3(-0.06, 0.76, 0.5) if boss_id == "r37_anchoress" else Vector3(-0.45, 0.16, 0.55)      # where the first shot leaves the lens
	if boss_id == "r37_anchoress":
		first = S(2.8, P("fell", Vector3(-0.12, 0.78, 0.62), "player", true), P("fell", Vector3(0.0, 0.78, 0.0), "", true), 34.0,
			{"pos_to": P("fell", from, "player", true), "fov_to": 30.0, "dof": 0.6, "focus": P("fell", Vector3(0.0, 0.78, 0.0), "", true), "shake": 0.02})
	else:
		first = S(2.8, P("fell", Vector3(-0.55, 0.12, 0.7), "player", true), P("fell", Vector3(0.0, 0.15, 0.0), "", true), 46.0,
			{"pos_to": P("fell", from, "player", true), "fov_to": 42.0, "dof": 0.5, "focus": P("fell", Vector3(0.0, 0.15, 0.0), "", true)})
	var hold := 3.8 if boss_id != "r37_hierarch" else 4.6
	return {
		"id": id, "bars": 0.11, "flag": "cine_" + id, "give_back": 1.3, "hold_boss": false, "life": ["player"],
		"anchors": {"fell": {"point": at, "h": h}},
		"shots": [
			first,
			S(2.8, P("fell", from, "player", true), P("fell", Vector3(0.0, 0.2, 0.0), "", true), 46.0,
				{"pos_to": P("fell", Vector3(-0.5, 0.85, 1.75), "player", true), "fov_to": 56.0, "third": Vector2.ZERO, "third_to": Vector2(0.4, -0.9), "ease": "inout"}),
			S(hold, P("fell", Vector3(-0.5, 0.85, 1.75), "player", true), P("fell", Vector3(0.0, 0.2, 0.0), "", true), 56.0,
				{"pos_to": P("fell", Vector3(-0.52, 0.95, 2.0), "player", true), "fov_to": 53.0, "third": Vector2(0.4, -0.9), "shake": 0.0}),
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
			# (1 Dec: both shots sat on his right, the staff's light blooming over half the frame; his left side now, one side of the line)
			S(2.8, P("player", Vector3(-1.3, 0.5, 2.0), "door"), P("player", Vector3(0.0, 1.8, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(-1.0, 0.6, 1.7), "door"), "look_to": P("player", Vector3(0.0, 4.0, 0.4), "door"), "fov_to": 56.0, "ease": "in"}),
			S(2.4, P("player", Vector3(-0.9, 2.5, -3.0), "door"), P("sky", Vector3(0.0, -40.0, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(-0.85, 2.6, -2.7), "door"), "fov_to": 40.0, "cut": true, "ease": "out", "third": Vector2(0.4, 0.0)}),
			S(2.8, P("player", Vector3(-0.85, 2.6, -2.7), "door"), P("sky", Vector3(0.0, -40.0, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(-0.8, 2.7, -2.4), "door"), "fov_to": 36.0, "shake": 0.0, "third": Vector2(0.4, 0.0)}),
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
			S(2.6, P("player", Vector3(-0.7, 1.7, -1.6), "ward"), P("ward", Vector3(0.0, 1.8, 0.0)), 48.0,
				{"pos_to": P("player", Vector3(-0.55, 1.8, -1.2), "ward"), "look_to": P("ward", Vector3(0.0, 3.6, 0.0)), "fov_to": 44.0, "ease": "in"}),
			S(3.4, P("player", Vector3(-0.55, 1.8, -1.2), "door"), P("door", Vector3(0.0, 6.0, 0.0)), 50.0,
				{"pos_to": P("player", Vector3(-0.3, 2.6, -2.0), "door"), "look_to": P("door", Vector3(0.0, 18.0, 0.0)), "fov_to": 46.0, "ease": "out"}),
		],
		"cues": [{"t": 0.0, "do": "stinger", "music": -6.0, "amb": -4.0, "hold": 4.0, "release": 2.0}],
		"subs": [],
	}


## The first sight of the Rift (the region first walked, the Descent under its south-west wall): over the wanderer's shoulder to the
## summit, then the crane up and out over the chasm (right of him: the wall is behind), held on the lava, the lavafall out of the Ward
## Crag and the summit beyond while Aurel speaks. 10 s. (1 Dec, Luke: the crane looked at the sky 90 m over the summit, and the lens's
## wall cast from there pulled it across the chasm into the dais; it frames the place itself now: the lavafall's foot is the rift's
## own record, rift_way_layout.json, put where the endgame stands.)
static func _rift_first(ctx: Dictionary) -> Dictionary:
	var au := _aurel("rift", 2.2, 7.2, ctx)
	var lf: Array = (Crossing.read_layout().get("lavafall", {}) as Dictionary).get("foot", [0.0, -16.0, -48.0])
	return {
		"id": "rift_first", "bars": 0.11, "flag": "cine_rift_first", "give_back": 1.3, "life": ["player"],
		"anchors": {"door": {"boss_arena": "ascended_warden", "h": 1.0}, "fall": {"point": Vector3(lf[0], lf[1], lf[2]) + Endgame.O}},
		# (1 Dec: one eased crane now, from his left shoulder up over his head and out over the chasm, not two stop-start lerps)
		"shots": [
			{"len": 5.2, "ease": "inout", "fov": 50.0, "fov_to": 58.0, "shake": 0.015,
				"path": [P("player", Vector3(-0.9, 1.65, -1.7), "door"), P("player", Vector3(0.6, 3.8, -1.4), "door"), P("player", Vector3(4.0, 9.0, 2.0), "door")],
				"look_path": [P("door", Vector3(0.0, 8.0, 0.0)), P("door", Vector3(0.0, 4.0, 0.0)), P("fall", Vector3(-6.0, 8.0, 4.0))]},
			S(4.2, P("player", Vector3(4.0, 9.0, 2.0), "door"), P("fall", Vector3(-6.0, 8.0, 4.0)), 58.0,
				{"pos_to": P("player", Vector3(4.4, 9.4, 2.8), "door"), "fov_to": 55.0, "shake": 0.0}),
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
		# (1 Dec: it looked at the sky 40-60 m over the dais the whole time: rain and nothing; a crane up lost him off the bottom of
		# the frame. Low behind him, his hood against the summit over the dais, and one slow low dolly across (the braziers slide
		# past him: the parallax) that ends with him on the left third under the door he has chosen)
		"shots": [
			{"len": 5.4, "ease": "inout", "fov": 58.0, "fov_to": 56.0, "shake": 0.015, "third": Vector2(0.4, 0.0), "third_to": Vector2(0.35, 0.0),
				"path": [P("player", Vector3(-0.9, 0.75, -1.8), "door"), P("player", Vector3(0.1, 0.85, -2.6), "door"), P("player", Vector3(1.0, 1.0, -3.3), "door")],
				"look_path": [P("door", Vector3(0.0, 13.0, 0.0)), P("door", Vector3(0.0, 11.5, 0.0)), P("door", Vector3(0.0, 10.0, 0.0))]},
			S(3.6, P("player", Vector3(1.0, 1.0, -3.3), "door"), P("door", Vector3(0.0, 10.0, 0.0)), 56.0,
				{"pos_to": P("player", Vector3(1.1, 1.05, -3.7), "door"), "third": Vector2(0.35, 0.0), "shake": 0.0}),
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
		"shots": _reveal("town", P("town", Vector3(0.0, 2.5, 0.0)), 5.0, 3.9, 2.0),   # 5 m: over a town wall, under its trees
		"cues": [{"t": 2.6, "do": "title", "text": String(t.get("name", "")).to_upper(), "sub": line[0].to_upper() + line.substr(1) if line != "" else "", "secs": 3.2},
			{"t": 0.0, "do": "music", "kind": "bed", "secs": 7.0}],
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
		# (1 Dec: the tilt climbed to 0.95 of its height: sky and the dark. The hold frames the body of it, its top in the frame's upper third)
		"shots": _reveal("wonder", P("wonder", Vector3(0.0, 0.4, 0.0), "", true), 3.0, 4.2, 2.2, 58.0),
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
			# (1 Dec: the cut to his profile was from his right: across the line from the door shot. His left now, the door shot's side)
			S(2.6, P("player", Vector3(-1.8, 1.5, 0.3), "door"), P("player", Vector3(0.0, 1.5, 0.5), "door"), 40.0,
				{"pos_to": P("player", Vector3(-1.6, 1.55, 0.4), "door"), "cut": true, "ease": "in"}),
			S(2.4, P("player", Vector3(-1.6, 1.55, 0.4), "door"), P("door", Vector3(0.0, 1.6, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(-1.2, 2.6, -4.0), "door"), "fov_to": 48.0, "ease": "out"}),
		],
		"cues": [{"t": 0.0, "do": "silence", "secs": 6.0}, {"t": 2.0, "do": "music", "kind": "grief", "secs": 6.0}],
		"subs": [],
	}


## Iorweth goes home (quest last_ringer done): a look back at the wanderer, then he sets off for his daughter's fire in the Glade, the lens
## holding behind the wanderer as he goes, the rise to the road and its lamps. 10 s, wordless. ctx "npc": the pilgrim.
static func _iorweth_home(_ctx: Dictionary) -> Dictionary:
	var home: Vector2 = (WanderCast.NODES["iw5_a"] as Vector2).lerp(WanderCast.NODES["iw6_a"], 0.3)      # as far as the green's west side: open ground (the stalls stand past it)
	return {
		"id": "iorweth_home", "bars": 0.11, "flag": "cine_iorweth_home", "give_back": 1.3, "life": ["player", "npc"],
		"anchors": {},
		"shots": [
			S(3.2, P("player", Vector3(-0.7, 1.75, -1.8), "npc"), P("npc", Vector3(0.0, 1.5, 0.0)), 40.0,
				{"pos_to": P("player", Vector3(-0.6, 1.8, -1.5), "npc"), "fov_to": 36.0, "ease": "in", "third": Vector2(0.4, 0.0)}),
			S(3.6, P("player", Vector3(-0.6, 1.8, -1.5), "npc"), P("npc", Vector3(0.0, 1.4, 0.0)), 36.0,
				{"pos_to": P("player", Vector3(-0.3, 3.2, -3.5), "npc"), "fov_to": 44.0, "ease": "linear", "third": Vector2(0.4, 0.0)}),
			S(3.2, P("player", Vector3(-0.3, 3.2, -3.5), "npc"), P("npc", Vector3(0.0, 1.0, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(0.0, 4.5, -5.0), "npc"), "shake": 0.0, "ease": "out", "third": Vector2(0.4, 0.0)}),
		],
		"cues": [{"t": 0.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 1.8}, {"t": 0.5, "do": "music", "kind": "bed", "secs": 10.0},
			{"t": 2.0, "do": "move", "actor": "npc", "to": P("", Vector3(home.x, 0.0, home.y)), "speed": 1.1}],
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
			S(2.6, P("player", Vector3(-0.8, 0.5, 1.6), "fire"), P("player", Vector3(0.0, 1.2, 0.0)), 44.0,
				{"pos_to": P("player", Vector3(-0.7, 0.6, 1.4), "fire"), "look_to": P("player", Vector3(0.0, 1.6, 0.0)), "fov_to": 40.0,
				"dof": 0.4, "focus": P("player", Vector3(0.0, 1.5, 0.0))}),
			# a cut behind him (it was a glide from before him to behind him: through his body), his left side as before
			S(3.4, P("player", Vector3(-0.5, 2.2, -2.4), "fire"), P("fire", Vector3(0.0, 1.0, 0.0)), 46.0,
				{"pos_to": P("player", Vector3(-0.4, 2.4, -2.9), "fire"), "look_to": P("player", Vector3(0.0, 1.2, -6.0), "fire"), "fov_to": 50.0, "ease": "inout", "cut": true}),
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
		"cues": [{"t": 0.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 3.9}, {"t": 4.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 3.9},
			{"t": 8.0, "do": "look_at", "actor": "npc", "at": "player", "secs": 3.9}, {"t": 4.0, "do": "music", "kind": "bed", "secs": 8.0}] \
			+ subs.map(func(l: Dictionary) -> Dictionary: return {"t": l.t, "do": "speak", "actor": "npc", "text": l.text, "secs": l.len}),       # his mouth and his voice with every line of it
		"subs": subs,
	}
