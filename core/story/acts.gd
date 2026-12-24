extends RefCounted
## The night's five acts, one a great one (Luke: "five acts, one per boss"), and the gates they hold (docs/progression_critique.md;
## Luke, 22 Nov: "when does the player have access to every single quest basically after talking to keep"). Pure and static;
## load by path (no class_name): const Acts := preload("res://core/story/acts.gd")
##
##   Act I    the Thorn Door     Hearthward, the road, the Thornwood: ends when the Thornwarden falls
##   Act II   the Crypt's Crown  the Waiting Field and the Ossuary under it, the south: ends when the Bone Abbot falls
##   Act III  the Vow            the Founder's peal (Brannoc), the rim and the east: ends when the Anchoress falls
##   Act IV   the Voice          the West Marches and the far west and south: ends when the Speaking Crown falls
##   Act V    the Door           Lastlight, the Rift and the summit: ends when the Ascended Warden falls (after the other four)
## act(bosses)  1..5 the act under way, read from the great ones down (6: the door is shut). ReachState reads it.
## stage(ws)    the finer clock the tasks open by, read from facts (an old save lands where its facts put it):
##                 0 arrival      the keep has not spoken
##                 1 Hearthward   the keep has spoken: Hearthward's and the road's tasks (Act I)
##                 2 thorn door   ERRANDS of Hearthward's tasks and a valley fire, or level ERRAND_LEVEL, or a seal broken (Act I)
##                 3 Act II       the Thornwarden is down
##                 4 Act III      both keepers are down: the peal, and the Vow
##                 5 Act IV       the Anchoress is down
##                 6 Act V        the Speaking Crown is down
##                 7 door shut    the Ascended Warden is down
## quest_stage   the stage a task's country (its `zone`) opens at (ZONE_STAGE). QuestGiver.available asks it, and lets each
##               person offer or have under way WINDOW of their tasks at a time (windowed()): finishing one reveals the next.
## boss gates    BOSSES: each great one waits for the ones before it, a level and an average item level over the four slots
##               (gear_gap.gd worn_level), and is tuned to its place in the order (health and damage). BossArena asks
##               why_not() before it wakes one and tune() when it does; the world map and compass read note().

const Chains := preload("res://core/story/quest_chains.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const GearGap := preload("res://core/life/encounters/gear_gap.gd")

const NAMES := ["Arrival", "Hearthward", "The thorn door", "The crypt's crown", "The Vow", "The Voice", "The door", "The door shut"]
## The five acts in order: the great one that ends each, and its name.
const ACTS := [
	{"n": 1, "name": "The Thorn Door", "boss": "thornwarden"},
	{"n": 2, "name": "The Crypt's Crown", "boss": "bone_abbot"},
	{"n": 3, "name": "The Vow", "boss": "r37_anchoress"},
	{"n": 4, "name": "The Voice", "boss": "r37_hierarch"},
	{"n": 5, "name": "The Door", "boss": "ascended_warden"},
]
const ERRANDS := 3               ## Hearthward's and the road's tasks handed in before the thorn door opens (with a valley fire lit)
const ERRAND_LEVEL := 4          ## ... or this level, whatever was done to reach it
const WINDOW := 1                ## tasks one person offers or has under way at once: each giver one thing at a time
const DEFAULT_STAGE := 2         ## a task with no country: after the first door

## The stage a country's tasks open at (the zones of quest_chains.gd ZONES), act by act and country by country.
const ZONE_STAGE := {
	"hearth": 1, "road": 1,
	"thornwood": 2, "fen": 2, "holds": 2, "moor": 2, "glade": 2, "chapel": 2, "henge": 2,
	"ossuary": 3, "necropolis": 3, "downs": 3, "oak": 3, "well": 3, "orchard": 3, "mere": 3, "barrows": 3, "crags": 3,
	"quarry": 4, "foundry": 4, "stillwater": 4, "saltmarket": 4, "saltpans": 4, "anchorholds": 4,
	"weirford": 5, "sorrow": 5, "plinth": 5, "siege": 5, "reedholm": 5, "fallowmere": 5, "westreach": 5, "deepsouth": 5,
	"rift": 6, "summit": 6, "lastlight": 6, "eastreach": 6,
}
## Never held back by a giver's window: the main line's tasks (the keep's first errand, the peal, the summit's, the finale),
## the Marches' bell's chain (and every bell, Chains.BELLS), and the story's long tasks, which the ending reads. They keep
## their own `avail` lines and stages.
const UNWINDOWED := ["keg_thief", "founders_peal", "crossing_ward", "the_latch", "still_climbing", "names_under", "full_peal",
	"long_walk", "salt_sweep", "salt_widow", "spire_coal",
	"aurel_edicts", "lamp_road", "name_on_roll", "horn_end", "vow_cell", "last_ringer"]

## The great ones in the order they are met. after: who must be down first; level / ilvl: the checks; hp / dmg: what is
## made of the fight's own numbers (Thornwarden 600, Bone Abbot 620, Anchoress 560, Crown 640, Warden 760). held: what the
## arena says while one of `after` still stands (else "Nothing answers yet. <name> falls first.").
## (23 Dec: health was 300, 465, 532, 640, 760, weighed against a bare staff, and the wanderer comes to the last door hitting
## twice as hard. Now 300, 558, 812, 1,056, 1,330: about 50, 80, 100, 120 and 145 s of held bolts that all land.)
const BOSSES := {
	"thornwarden": {"n": 1, "name": "The Thornwarden", "after": [], "level": 5, "ilvl": 14, "hp": 0.5, "dmg": 0.7},
	"bone_abbot": {"n": 2, "name": "The Bone Abbot", "after": ["thornwarden"], "level": 9, "ilvl": 22, "hp": 0.9, "dmg": 0.85},
	"r37_anchoress": {"n": 3, "name": "The Anchoress", "after": ["thornwarden", "bone_abbot"], "level": 13, "ilvl": 26, "hp": 1.45, "dmg": 0.95},
	"r37_hierarch": {"n": 4, "name": "The Speaking Crown", "after": ["r37_anchoress"], "level": 15, "ilvl": 29, "hp": 1.65, "dmg": 1.0},
	"ascended_warden": {"n": 5, "name": "The Ascended Warden", "after": ["thornwarden", "bone_abbot", "r37_anchoress", "r37_hierarch"],
		"level": 17, "ilvl": 32, "hp": 1.75, "dmg": 1.0,
		"held": {"r37_anchoress": "Nothing answers. On the Crowns' face, in the Anchorholds, someone is still praying the door open.",
			"r37_hierarch": "Nothing answers. Out in the Siege Lines the Hierarch's voice still reads his edicts, and the door listens."}},
}

const DEEP_HP := 1.6             ## a great one's health in a Deeper Night, as its elites' (elites.gd UMBRAL_HP)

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


## Hearthward's trust: one-time tasks of Hearthward and the road (the first act's countries) handed in. A task found far
## away does not count: it is the yard's trust the doors wait for.
static func errands() -> int:
	var n := 0
	var qs: Variant = Travel.story.get("quests", {})
	if not (qs is Dictionary):
		return 0
	for id: String in qs:
		var d: Variant = (qs as Dictionary)[id]
		var qd: Dictionary = Chains.QUESTS.get(id, {})
		if d is Dictionary and bool((d as Dictionary).get("d", false)) and String(qd.get("repeat", "")) != "daily" \
				and int(ZONE_STAGE.get(String(qd.get("zone", "")), DEFAULT_STAGE)) <= 1:
			n += 1
	return n


## The act under way (1..5; 6 once the Warden is down), from the great ones down. A pure read of facts: the gates do not
## change it. The keepers go in order (an old save with only the Abbot down counts one keeper); past both, each of the
## Marches' two great ones down moves the night one act on.
static func act(bosses: Variant = null) -> int:
	var b: Variant = Travel.bosses_slain if bosses == null else bosses
	if b.has("ascended_warden"):
		return 6
	var keepers := int(b.has("thornwarden")) + int(b.has("bone_abbot"))
	if keepers < 2:
		return 1 + keepers
	return 3 + int(b.has("r37_anchoress")) + int(b.has("r37_hierarch"))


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
		return 7
	if not (flags is Dictionary and bool((flags as Dictionary).get("met_keep", false))):
		return 0                                 # nothing opens before the keep has spoken, whatever else is done
	if ng() > 0:
		return NAMES.size() - 1                  # the Deeper Night: the bell clears the great ones, not the countries' tasks
	var s := 1
	if (level() >= ERRAND_LEVEL or (errands() >= ERRANDS and _kindled(ws) >= 1)):
		s = 2
	if seals.has("henge") or seals.has("oss_gallery"):
		s = maxi(s, 2)
	var a := act(bosses)
	if a >= 2:
		s = maxi(s, a + 1)                       # Act II opens stage 3, Act III 4, Act IV 5, Act V 6
	return s


## The Deeper Nights rung (the encounter director's count, core/life/encounters/director.gd): 0 on the first night.
static func ng() -> int:
	var st: Variant = Travel.systems.get("encounters", {})
	return int((st as Dictionary).get("ng", 0)) if st is Dictionary else 0


## Has any valley fire been lit (by the saved fires)?
static func valley_fire_lit() -> bool:
	return _kindled({}) >= 1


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


## Whether a giver's window (WINDOW at a time) holds `id` back: dailies, found tasks, the main line's and the story's long
## tasks and the bells never wait.
static func windowed(id: String) -> bool:
	if not gates_on() or id in UNWINDOWED or id in Chains.BELLS:
		return false
	var qd: Dictionary = Chains.QUESTS.get(id, {})
	return String(qd.get("repeat", "")) != "daily" and not qd.has("found_at") and String(qd.get("giver", "")) != ""


# --- the great ones ---------------------------------------------------------------------------------

## "" when great one `id` may wake now, else the line the arena says. The order and the level hold; the gear does not (a
## wanderer under-dressed for a great one is warned, gear_warning(), and the fight is theirs to take).
static func why_not(id: String) -> String:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty() or not gates_on():
		return ""
	for pre: String in b.after:
		if not Travel.bosses_slain.has(pre):
			var held: Dictionary = b.get("held", {})
			if held.has(pre):
				return String(held[pre])
			return "Nothing answers yet. %s falls first." % String((BOSSES.get(pre, {}) as Dictionary).get("name", "Another great one"))
	var lv := level()
	if lv < int(b.level):
		return "It does not wake for you. %s waits for a wanderer of level %d (you are %d)." % [String(b.name), int(b.level), lv]
	return ""


## The warning for gear below a great one's item level ("" when the four slots are dressed for it): said, not enforced.
static func gear_warning(id: String) -> String:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty() or not gates_on():
		return ""
	var il := gear()
	if il >= int(b.ilvl):
		return ""
	return "%s wakes, and you are dressed light for it: it is made for gear of item level %d across your four slots (you wear %d)." % [String(b.name), int(b.ilvl), il]


## What the world map and compass say of an arena not yet won: the checks it holds.
static func note(id: String) -> String:
	var b: Dictionary = BOSSES.get(id, {})
	if b.is_empty():
		return ""
	return "The %s great one, the end of the %s act. Wakes at level %d; made for item level %d (you: %d, %d)" % [["first", "second", "third", "fourth", "fifth"][int(b.n) - 1],
		["first", "second", "third", "fourth", "fifth"][int(b.n) - 1], int(b.level), int(b.ilvl), level(), gear()]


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
	var hit := float(b.dmg)
	if ng() > 0:                                 # a Deeper Night is walked with the whole kit: the early ones are not softened for a first fight again
		k = maxf(k, 1.0) * DEEP_HP
		hit = maxf(hit, 1.0)
	if not is_equal_approx(k, 1.0):
		e.max_hp = maxi(1, roundi(float(e.max_hp) * k))
		e.hp = float(e.max_hp)
		e.poise *= k
	e.dmg_mult *= hit
