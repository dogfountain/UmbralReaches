extends RefCounted
## The night's acts as gates (docs/progression_critique.md; Luke, 22 Nov: "progression is shit ... when does the player
## have access to every single quest basically after talking to keep ... deep progression rework"). Pure and static;
## load by path (no class_name): const Acts := preload("res://core/story/acts.gd")
##
## stage(ws)     where the night stands, read from facts (an old save lands where its facts put it):
##                 0 arrival      the keep has not spoken
##                 1 Hearthward   the keep has spoken: Hearthward's and the road's tasks
##                 2 thorn door   ERRANDS tasks done and a valley fire lit, or level ERRAND_LEVEL (or a seal already broken)
##                 3 crypt door   a keeper is down (the Thornwarden, first)
##                 4 the peal     both keepers down: Act II, the bells and the Marches
##                 5 far road     a bell answered: the Siege Lines, the Anchorholds, the rim, the towns and the Far Reaches
##                 6 door shut    the Ascended Warden is down
## quest_stage   the stage a task's country (its `zone`) opens at (ZONE_STAGE). QuestGiver.available asks it, and lets each
##               country show WINDOW of its tasks at a time (windowed()): finishing one reveals the next.
## boss gates    BOSSES: each great one waits for the one before it, a level and an average item level over the four slots
##               (gear_gap.gd worn_level), and is tuned to its place in the order (health and damage). BossArena asks
##               why_not() before it wakes one and tune() when it does; the world map and compass read note().

const Book := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const GearGap := preload("res://core/life/encounters/gear_gap.gd")

const NAMES := ["Arrival", "Hearthward", "The thorn door", "The crypt door", "The peal", "The far road", "The door shut"]
const ERRANDS := 3               ## one-time tasks handed in before the thorn door opens (with a valley fire lit)
const ERRAND_LEVEL := 4          ## ... or this level, whatever was done to reach it
const WINDOW := 2                ## tasks a country offers or has under way at once
const DEFAULT_STAGE := 2         ## a task with no country: after the first door

## The stage a country's tasks open at (the zones of quest_chains.gd ZONES).
const ZONE_STAGE := {
	"hearth": 1, "road": 1,
	"thornwood": 2, "fen": 2, "holds": 2, "moor": 2, "glade": 2, "chapel": 2, "henge": 2,
	"ossuary": 3, "necropolis": 3, "downs": 3, "oak": 3, "well": 3, "orchard": 3, "mere": 3, "barrows": 3,
	"quarry": 4, "foundry": 4, "crags": 4, "summit": 4, "weirford": 4, "sorrow": 4, "plinth": 4,
	"stillwater": 4, "saltmarket": 4, "saltpans": 4,
	"siege": 5, "anchorholds": 5, "rift": 5, "reedholm": 5, "fallowmere": 5, "lastlight": 5,
	"westreach": 5, "deepsouth": 5, "eastreach": 5,
}
## Never held back by a country's window (the main line's tasks): the keep's first errand, the peal, the summit's tasks,
## the Marches' bell's chain (and every bell, Chains.BELLS). They keep their own `avail` lines and stages.
const UNWINDOWED := ["keg_thief", "founders_peal", "crossing_ward", "the_latch", "still_climbing", "names_under", "full_peal",
	"salt_sweep", "salt_widow", "spire_coal"]       # (the last three: the Marches' bell's chain, which the peal's line names first)

## The great ones in the order they are met. after: who must be down first; level / ilvl: the checks; hp / dmg: what is
## made of the fight's own numbers (Thornwarden 600, Bone Abbot 620, Anchoress 560, Crown 640, Warden 760).
const BOSSES := {
	"thornwarden": {"n": 1, "name": "The Thornwarden", "after": [], "level": 5, "ilvl": 6, "hp": 0.5, "dmg": 0.7},
	"bone_abbot": {"n": 2, "name": "The Bone Abbot", "after": ["thornwarden"], "level": 9, "ilvl": 12, "hp": 0.75, "dmg": 0.85},
	"r37_anchoress": {"n": 3, "name": "The Anchoress", "after": ["bone_abbot"], "level": 13, "ilvl": 17, "hp": 0.95, "dmg": 0.95},
	"r37_hierarch": {"n": 4, "name": "The Speaking Crown", "after": ["r37_anchoress"], "level": 15, "ilvl": 20, "hp": 1.0, "dmg": 1.0},
	"ascended_warden": {"n": 5, "name": "The Ascended Warden", "after": ["thornwarden", "bone_abbot"], "level": 18, "ilvl": 23, "hp": 1.0, "dmg": 1.0},
}

## The gates hold in the game; under a zz/ harness they are open (the older tests pull great ones and take up tasks
## straight away, as CodexStore._writable keeps them out of the journal), unless a test sets `force` (1 on, 0 off).
static var force := -1


static func gates_on() -> bool:
	if force >= 0:
		return force == 1
	var tree := Engine.get_main_loop() as SceneTree
	var cs: Node = tree.current_scene if tree else null
	return cs == null or not cs.scene_file_path.begins_with("res://zz/")

static var _key := 0
static var _stage := 0


## The Remembrance (the wanderer's level), from the Paths' memory.
static func level() -> int:
	return int(PathsDB.level_of(int(Travel.system_state("progression").get("memory", 0))).level)


## The average item level of the four slots worn now (an empty slot counts 0).
static func gear() -> int:
	return GearGap.worn_level()


## One-time tasks handed in.
static func errands() -> int:
	var n := 0
	var qs: Variant = Travel.story.get("quests", {})
	if not (qs is Dictionary):
		return 0
	for id: String in qs:
		var d: Variant = (qs as Dictionary)[id]
		if d is Dictionary and bool((d as Dictionary).get("d", false)) and String((Chains.QUESTS.get(id, {}) as Dictionary).get("repeat", "")) != "daily":
			n += 1
	return n


static func stage(ws := {}) -> int:
	if not gates_on():
		return NAMES.size() - 1
	var flags: Variant = ws.get("flags", Travel.story.get("flags", {}))
	var bosses: Variant = ws.get("bosses", Travel.bosses_slain)
	var seals: Variant = ws.get("seals", Travel.seals_broken)
	var mem := int(Travel.system_state("progression").get("memory", 0))
	var key := hash([Engine.get_process_frames(), int(Travel.story.get("tick", 0)), bosses, seals,
		(flags as Dictionary).size() if flags is Dictionary else 0, mem, int(ws.get("kindled", -1))])
	if key == _key:
		return _stage
	_key = key
	_stage = _compute(flags, bosses, seals, ws)
	return _stage


static func _compute(flags: Variant, bosses: Variant, seals: Variant, ws: Dictionary) -> int:
	if bosses.has("ascended_warden"):
		return 6
	if not (flags is Dictionary and bool((flags as Dictionary).get("met_keep", false))):
		return 0                                 # nothing opens before the keep has spoken, whatever else is done
	var s := 1
	if (level() >= ERRAND_LEVEL or (errands() >= ERRANDS and _kindled(ws) >= 1)):
		s = 2
	if seals.has("henge") or seals.has("oss_gallery"):
		s = maxi(s, 2)
	if bosses.has("thornwarden") or bosses.has("bone_abbot"):
		s = maxi(s, 3)
	if bosses.has("thornwarden") and bosses.has("bone_abbot"):
		s = maxi(s, 5 if Book.bells() >= 1 else 4)
	return s


## Valley fires lit: the world state's count when it has one, else the saved fires (a menu, a test without a tree).
static func _kindled(ws: Dictionary) -> int:
	var k := int(ws.get("kindled", 0))
	if k > 0:
		return k
	var names: Array = (load("res://core/story/quest_db.gd") as GDScript).get("BRAZIERS")
	for scene: String in Travel.lit_by_path:
		for b: String in Travel.lit_by_path[scene]:
			if names.has(b):
				k += 1
	return k


static func quest_stage(id: String) -> int:
	var z := String((Chains.QUESTS.get(id, {}) as Dictionary).get("zone", ""))
	return int(ZONE_STAGE.get(z, DEFAULT_STAGE))


## True when `id`'s country is open now.
static func quest_open(id: String, ws := {}) -> bool:
	return not gates_on() or stage(ws) >= quest_stage(id)


## Whether a country's window (WINDOW at a time) holds `id` back: dailies, the main line's tasks and the bells never wait.
static func windowed(id: String) -> bool:
	if not gates_on() or id in UNWINDOWED or id in Chains.BELLS:
		return false
	var qd: Dictionary = Chains.QUESTS.get(id, {})
	return String(qd.get("repeat", "")) != "daily" and not qd.has("found_at") and String(qd.get("zone", "")) != ""


# --- the great ones ---------------------------------------------------------------------------------

## "" when great one `id` may wake now, else the line the arena says.
static func why_not(id: String) -> String:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty() or not gates_on():
		return ""
	for pre: String in b.after:
		if not Travel.bosses_slain.has(pre):
			return "Nothing answers yet. %s falls first." % String((BOSSES.get(pre, {}) as Dictionary).get("name", "Another great one"))
	var lv := level()
	if lv < int(b.level):
		return "It does not wake for you. %s waits for a wanderer of level %d (you are %d)." % [String(b.name), int(b.level), lv]
	var il := gear()
	if il < int(b.ilvl):
		return "It does not wake for you. %s waits for gear of item level %d across your four slots (you wear %d)." % [String(b.name), int(b.ilvl), il]
	return ""


## What the world map and compass say of an arena not yet won: the checks it holds.
static func note(id: String) -> String:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty():
		return ""
	return "The %s great one. Wants level %d and item level %d (you: %d, %d)" % [["first", "second", "third", "fourth", "fifth"][int(b.n) - 1],
		int(b.level), int(b.ilvl), level(), gear()]


## The level a great one is met at (Danger.boss_level reads it): 0 when it is not one of the five.
static func boss_level(id: String) -> int:
	return int((BOSSES.get(id, {}) as Dictionary).get("level", 0))


## Fit a great one to its place in the order as it wakes (BossArena._begin, before its own on_engaged, whose holds and
## attunements multiply what is set here).
static func tune(e: Enemy, id: String) -> void:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty() or e == null or not gates_on():
		return                                   # (a zz/ harness fights the great ones' own numbers: acts_test checks this)
	var k := float(b.hp)
	if not is_equal_approx(k, 1.0):
		e.max_hp = maxi(1, roundi(float(e.max_hp) * k))
		e.hp = float(e.max_hp)
		e.poise *= k
	e.dmg_mult *= float(b.dmg)
