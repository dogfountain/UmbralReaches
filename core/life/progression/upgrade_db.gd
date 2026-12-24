extends RefCounted
## Progression data: everything grave ash buys at a kindled fire (the Kindling, ui/growth.gd), and
## the one function that turns a save into live modifiers (`mods`). Pure and static; preload it.
##
## Prices (30 Nov, SYS-1 and WAN-10; the targets are in /home/claude/audit_reports/fix_11_systems.md): the old note
## said "everything costs about 620 ash; a full run earns about a third of it". It cost 1,064 and a run earned about
## 8,000, so everything was bought by Act II. Now everything here costs about 3,800 ash and 41 relic fragments (3,830
## and 41 by count; the hearth's tiers and works, hearth_db.gd, are 620 and 11 more: about 4,450 and 52 in all).
## (9 Dec: this note said a night of five acts earns about 5,500. Counted from the tables, not measured in play, every
## one-time source taken once pays about 3,200 at ItemDB.scaled_ash: the tasks 1,340 (3,833 at 0.35), the chests and
## hidden places 830 (1,662 at 0.5), the 37 rares' first falls 755 (1,510 at 0.5), the five great ones 250, and a
## pinch a kill on top.) (23 Dec: tools/night_sim.tscn plays it on the tables: night one buys 27 % of it for one who only
## follows the story, 49 % for a wanderer, 88 % for one who does everything, sold gear aside.) Repeats pay half (a daily
## handed in again, a rare's later falls). Relic fragments are not short: the tasks give 126, the rares' first falls 75
## and the chest tables about 125, against the 52. Gates count great ones felled in any cycle (felled(), so the Deeper Night does not re-lock the menu):
## 0 Act I, 1 Act II (after the Thornwarden), 2 Act III, 3 Act IV, 4 Act V, 5 after the Warden. Each act opens
## something: ranks II at 1, the Cord and the second vow at 2, ranks III (and the third embers) at 3, the last vow at 4;
## the Anchoress's and the Crown's trophies teach a spell each (RITES).
##
## State (Travel.system_state("progression")):
##   ranks  {upgrade id -> rank}      embers, spells ("bolt".."step") and rites (rank 1)
##   oaths  {"1"|"2"|"3" -> "a"|"b"}  one vow per tier (forswearing clears it, no refund)
##   worn   [charm item ids]          charms worn (slots: 2, +1 with the Charm Cord)
##   known  [spell ids]               spells learned beyond the stock five (tether, well, familiar)
##   loadout [4 spell ids]            hotbar slots 1..4 (slot 0 is Rift Bolt), swapped at a fire
##   core   "core_*" | ""             the staff core in the orb (Prism, Lodestar, Cinder, Rime)
##   spent  int                       ash fed to the fire, all time (other systems may read it)
##   felled [boss ids]                great ones ever felled, kept through the Deeper Night (felled())
##   tier   int                       upgrades owned (ranks + oaths), a coarse power level

## Live modifiers, recomputed by the runtime (kindling.gd) whenever the state changes. The skill
## subclasses under skills/ read this at cast time.
static var live: Dictionary = {}

const EMBERS: Array[Dictionary] = [
	{"id": "warmth", "name": "Hearth-Warmth", "glyph": "hearth", "max": 3, "cost": [15, 45, 100], "gate": [0, 1, 3], "frag": [0, 0, 2],
		"per": "+15 Gloom held before the dark takes shape.",
		"lore": "Edda's coals kept a whole village warm one night. A pinch of them keeps you."},
	{"id": "banked", "name": "Banked Coals", "glyph": "coals", "max": 3, "cost": [20, 50, 110], "gate": [0, 2, 4], "frag": [0, 0, 2],
		"per": "Gloom gathers 12% slower in the dark and by the Rift.",
		"lore": "A fire banked at dusk is still alive at dawn. So are you, longer."},
	{"id": "will", "name": "Kindled Will", "glyph": "will", "max": 3, "cost": [25, 60, 120], "gate": [0, 2, 3], "frag": [0, 0, 2],
		"per": "+10% damage from every spell and the staff.",
		"lore": "Ash to ember, ember to flame. The hollowed gave this warmth up; spend it hard."},
	{"id": "quick", "name": "Quickened Flame", "glyph": "quick", "max": 2, "cost": [45, 110], "gate": [1, 3], "frag": [0, 2],
		"per": "Every spell recovers 7% sooner.",
		"lore": "Dry tinder catches at a breath."},
	{"id": "cord", "name": "Charm Cord", "glyph": "cord", "max": 1, "cost": [70], "gate": [2],
		"per": "Wear a third charm.",
		"lore": "A bootlace from Edda's forge, blackened, strong enough for one more keepsake."},
]

## Skill ranks: [name, effect] per rank. Costs and gates are shared by every spell; rank III also takes relic fragments.
const SPELL_COST := [20, 55, 120]
const SPELL_GATE := [0, 1, 3]
const SPELL_FRAG := [0, 0, 2]
const SPELLS: Array[Dictionary] = [
	{"id": "bolt", "name": "Rift Bolt", "glyph": "bolt", "color": Color("#A98BFF"), "ranks": [
		["Keen", "Bolts fly 20% faster, burst wider (1.8 to 2.3 m) and bend toward a foe near your aim."],
		["Deep Marks", "The Rift Lash leaves 3 Marks, bursts 0.8 m wider, and its rune drags foes in to the burst."],
		["Through", "Ordinary bolts burst on a body and fly on through it, Marking each one. The Lash still bursts."]]},
	{"id": "lance", "name": "Ember Lance", "glyph": "lance", "color": Color("#FF7A4A"), "ranks": [
		["Quick Draw", "Charges 25% faster. Let go on the white snap of a full charge for a Perfect throw: +30% damage."],
		["Wide Ember", "Bursts 1 m wider; a tap hits 25% harder; the burst throws three cinders that burst again where they land."],
		["Cinder Scar", "A full charge leaves the ground burning for 3 s: it scorches and Marks whatever stands in it."]]},
	{"id": "nova", "name": "Umbral Nova", "glyph": "nova", "color": Color("#C04DFF"), "ranks": [
		["Wider Ring", "The ring reaches 7.2 m (was 6), and an echo follows it half a second later: 0.5 damage and another shove."],
		["Short Wick", "Recovers in 5.5 s (was 7). Every Mark it detonates sends a mote home to you: it mends 2 Wounds."],
		["Undertow", "Whatever the ring catches past 2.5 m is dragged in to you instead of thrown out."]]},
	{"id": "ward", "name": "Lantern Ward", "glyph": "ward", "color": Color("#FFB347"), "ranks": [
		["Long Wick", "Burns 3 s longer (10 s), and its flame pulses every 2 s, throwing foes back off its edge."],
		["Close Watch", "Recovers in 17 s (was 24). While you stand in its light, your other spells recover 30% faster."],
		["Mirror Flame", "Spit that reaches the ward's light is turned back on the nearest spitter, and Marks it."]]},
	{"id": "step", "name": "Rift Step", "glyph": "step", "color": Color("#7FA8FF"), "ranks": [
		["Long Stride", "Reaches 9.5 m (was 7.5), and you arrive with a shock that throws back every foe within 2.5 m."],
		["Slip", "Untouchable for 0.6 s after the tear (was 0.35), and your first bolt within 1.5 s is a Rift Lash."],
		["Rend", "The tear you leave bursts a moment later: 1.5 damage and a Mark to all within 3 m."]]},
	# learned at the Kindling (LEARN), then ranked like the five; they take a hotbar slot (LOADOUT)
	{"id": "tether", "name": "Rift Tether", "glyph": "tether", "color": Color("#5FE3D0"), "learn": {"cost": 25, "gate": 0},
		"text": "Throw a rift chain at the foe nearest your aim (18 m at first): it is Marked and dragged to you. Use it again as the foe lands and it is thrown where you look. The great ones drag you to them instead.",
		"lore": "The ferrymen of the fen kept a hooked chain for the dead who would not lie down. The Rift kept the chain.",
		"ranks": [
		["Long Chain", "Reaches 24 m, and what it drags arrives staggered."],
		["Fork", "The chain forks to a second foe within 6 m of the first and drags both."],
		["Reel", "A foe dragged in with Marks on it bursts at your feet: 1 damage per Mark to all within 2.5 m (the Marks are spent)."]]},
	{"id": "well", "name": "Umbral Well", "glyph": "well", "color": Color("#8A6CFF"), "learn": {"cost": 45, "gate": 1},
		"text": "Open a well of dark where you aim (22 m). At first, for 3 s it drags foes to its heart, slows them, Marks them each second and leaves them Sundered (you strike them 15% harder); then it collapses: 7 damage, +1 per Mark. An Ember Lance burst over it lights a Maelstrom.",
		"lore": "Brother Anselm wrote that the Rift is not a hole but a mouth. He wrote it twice, the second time smaller.",
		"ranks": [
		["Deeper Pull", "Wider (5.5 m, was 4.5) and stronger, and it holds 4 s."],
		["Hungry Dark", "It swallows spit that comes near, and the collapse throws it back as shards at the nearest foes."],
		["Event Horizon", "The collapse detonates every Mark inside it, as Umbral Nova does."]]},
	{"id": "familiar", "name": "Bound Shade", "glyph": "familiar", "color": Color("#C9B8FF"), "learn": {"cost": 55, "gate": 1},
		"text": "Bind a shade for 14 s. At first it circles you and darts at the foe nearest your aim every 1.1 s: 1 damage and a Mark.",
		"lore": "Not every shade is hungry. Some only want to be useful again.",
		"ranks": [
		["Keen Eyes", "It darts every 0.75 s, and its darts curve home."],
		["Twin Shades", "Bind two."],
		["Last Breath", "When its time runs out, or you bind it again, it dives at the nearest foe and bursts: 3 damage, and every Mark within 3 m detonates."]]},
	# r36 Act II: Brannoc teaches it when the peal is answered (The Founder's Peal turn-in); the
	# Kindling teaches it after that too, should the gift be lost to an old save
	{"id": "peal", "name": "Founder's Peal", "glyph": "peal", "color": Color("#E8C27A"), "learn": {"cost": 45, "gate": 2, "story": "founders_peal"},
		"text": "Strike the bell in you: a stroke goes out in a 75-degree cone, 9 m. Every foe in it takes 2.5 damage and a Mark, and a lesser foe is staggered while a great one keeps its feet; spit in it is knocked from the air.",
		"lore": "\"Mother said every bell has one note it was cast for, and one it learns. The one it learns is the one you hear.\" Brannoc Bellwright.",
		"ranks": [
		["Wide Stroke", "The cone opens to 110 degrees and reaches 11 m."],
		["Resonance", "A foe already Marked takes a second Mark, and 0.5 more damage for each Mark it carried."],
		["Great Bell", "The stroke rings twice as hard on the great ones, and every foe it strikes is slowed by half for 2 s."]]},
	# (30 Nov, SYS-10 / EN-6: every learnable spell but the Peal opened by the first great one, and Acts III-V added only
	# numbers. Rift Storm and Shade Knives are now taught by the Crown's and the Anchoress's trophies, as rites.)
	{"id": "storm", "name": "Rift Storm", "glyph": "storm", "color": Color("#9FB4FF"), "learn": {"rite": "edict"},
		"text": "Hurl lightning from the staff into the foe nearest your aim (16 m). It leaps to the nearest foe it has not struck, and the next: three in all, each a little softer, each a blow and a Mark.",
		"lore": "The tower at Lastlight was struck so often the Wardens stopped mending it, and began to listen to it instead.",
		"ranks": [
		["Forked Sky", "Four links, and it leaps 9 m between them (was 7)."],
		["Overcharge", "Every foe it strikes takes two Marks."],
		["Thunderhead", "The last foe struck bursts: a blow to it and to every foe within 3 m."]]},
	{"id": "knives", "name": "Shade Knives", "glyph": "knives", "color": Color("#B48CFF"), "learn": {"rite": "anchor"},
		"text": "Sweep the staff and fling five void blades across your aim. Each bends toward a foe ahead of it and strikes the first it meets: a blow and a Mark.",
		"lore": "Shades do not carry blades. They become them, for as long as it takes to be thrown.",
		"ranks": [
		["Seven Blades", "Seven knives, flung wider."],
		["Hunting Blades", "The knives seek hard: a foe that steps aside is still found."],
		["Barrage", "Every knife bursts where it lands, half its blow to every foe within 2 m."]]},
]
## Hotbar: slot 0 is always Rift Bolt; the other four take any known spell (swapped at a fire).
const SLOT_ACTIONS: Array[StringName] = [&"skill_bolt", &"skill_lance", &"skill_nova", &"skill_ward", &"skill_step"]
const SLOT_KEYS := ["LMB", "RMB / R", "Q", "F", "C"]


## The key (or, on a pad, the button) a loadout slot casts with, as rebound: SLOT_KEYS are only the defaults.
static func slot_key(i: int) -> String:
	if i < 0 or i >= SLOT_KEYS.size():
		return "?"
	return InputSetup.live_label(String(SLOT_ACTIONS[i]), Settings.using_pad, String(SLOT_KEYS[i]))


const LOADOUT_DEFAULT := ["lance", "nova", "ward", "step"]

## Staff cores: one sits in the orb and changes every Rift Bolt. Forged at a fire from relic
## fragments and ash, or found. "" is the Hollow Core the staff was cut with.
const CORES: Array[Dictionary] = [
	{"id": "", "name": "Hollow Core", "glyph": "core", "tint": Color("#A98BFF"),
		"text": "The violet the staff was cut with. Bolts mark and burst; nothing more, nothing less.",
		"lore": "The orb was empty when you woke with it. Something in the Rift filled it."},
	{"id": "core_prism", "name": "Prism Core", "glyph": "prism", "tint": Color("#BDF2FF"), "forge": {"frag": 2, "ash": 45},
		"text": "Each bolt splits into three a few strides out: the fan strikes for 0.45 damage and a Mark each. The Lash flies whole.",
		"lore": "Ground from a reliquary's crystal. Light that goes in once comes out three times."},
	{"id": "core_lodestar", "name": "Lodestar Core", "glyph": "lodestar", "tint": Color("#FFD86A"), "forge": {"frag": 2, "ash": 60},
		"text": "A bolt that strikes a foe leaps on to the next within 9 m, twice, at 70% damage each leap.",
		"lore": "Pilgrims followed a star to the Stair. This one follows them back."},
	{"id": "core_cinder", "name": "Cinder Core", "glyph": "cinder", "tint": Color("#FF7A3A"),
		"text": "Bolts set foes burning: 0.3 damage every half second for 2 s, on top of a hotter fire.",     # (30 Nov, L-20: Kindled Rift is every Lance's, not the core's)
		"lore": "A coal from the Rift that will not go out, and would rather not be held."},
	{"id": "core_rime", "name": "Rime Core", "glyph": "rime", "tint": Color("#9FD8FF"),
		"text": "Bolts chill: foes slow by 30% for 2 s, and the third chill freezes them where they stand for 2 s; frozen again soon, it takes more. The great ones only slow. The Lance and Nova hit a frozen foe twice as hard (Shatter).",
		"lore": "Fen ice from under the drowned graves, that does not melt in the hand."},
]
## Cores that are found, not forged: each is a hidden place's reward (core/life/secrets/pages.gd REWARDS, `secret`).
## (30 Nov, SYS-5: they lay on open ground, and the Cinder Core's spot was ~460 m from the Rift it named, WAN-11.)
const CORE_SPOTS := {
	"core_cinder": {"secret": "spill", "where": "the Founder's Spill, on the Ashen Rift's rim"},
	"core_rime": {"secret": "corvin_sluice", "where": "Corvin's Sluice, on the Mere (a chain could reach the box)"},
}

## Oaths: one of two per tier. Swearing costs ash; forswearing is free but the ash is gone.
const OATHS: Array[Dictionary] = [
	{"tier": 1, "cost": 30, "gate": 0,
		"a": {"id": "hearth", "name": "Oath of the Hearth", "glyph": "hearth",
			"text": "A fire takes the Gloom off you and mends the plate 60% faster; a ward takes the Gloom off faster, and does not mend.",
			"lore": "Stay by the fire. That is the whole of the Kindlers' teaching."},
		"b": {"id": "hollow", "name": "Oath of the Hollow", "glyph": "hollow",
			"text": "A kill beside you, within 28 m, mends 4 more Wounds.",
			"lore": "Take back from them what the sky took from them."}},
	{"tier": 2, "cost": 70, "gate": 2,
		"a": {"id": "lash", "name": "Oath of the Lash", "glyph": "bolt",
			"text": "Rift Bolt's Lash comes every 2nd bolt in a chain, not every 3rd.",
			"lore": "Strike, and strike harder. The Rift does not wait."},
		"b": {"id": "pyre", "name": "Oath of the Pyre", "glyph": "lance",
			"text": "Ember Lance charges 30% faster, and a full charge hits 25% harder.",
			"lore": "One great fire, not many small ones."}},
	{"tier": 3, "cost": 120, "gate": 4,
		"a": {"id": "tally", "name": "Oath of the Tally", "glyph": "tally",
			"text": "Umbral Nova deals 0.5 more for every Mark it detonates (2 a Mark, was 1.5).",
			"lore": "Count them, as the Abbot did. Then make the count mean something."},
		"b": {"id": "door", "name": "Oath of the Open Door", "glyph": "door",
			"text": "Rift Step recovers twice as fast, and every step mends 3 Wounds.",
			"lore": "Aurel held the door. Walk through it, and back, and through."}},
]

## Rites: one per relic or trophy, bought once, needing it in the satchel. `frag`: relic fragments as well; `teach`: the
## rite teaches that spell (it is known from then on, ranked like the rest).
const RITES: Array[Dictionary] = [
	{"id": "bramble", "needs": "thorn_heart", "name": "Bramble Ward", "glyph": "bramble", "cost": 40,
		"text": "Lantern Ward snags what crosses its light in brambles: slowed hard for a moment, and Marked once.",
		"lore": "The Thorn Heart still beats. Plant it by a fire and see what grows."},
	{"id": "deep", "needs": "bone_reliquary", "name": "Deep Reliquary", "glyph": "skull", "cost": 55,
		"text": "Implosion drags from 13 m (was 9.5). Wake lingers 5 s (was 3) over a wider field.",
		"lore": "The reliquary holds more than one count. Open it further."},
	{"id": "count", "needs": "abbot_crown", "name": "The Count", "glyph": "crown", "cost": 55,
		"text": "Every Mark Umbral Nova detonates takes 0.6 s off its recovery, five Marks a cast at most.",
		"lore": "Osric never lost count. Neither will you."},
	# (30 Nov, EN-6: the Anchoress's and the Crown's trophies had no rite, so bosses 3 and 4 unlocked nothing)
	{"id": "anchor", "needs": "anchor_stone", "name": "The Anchor's Cut", "glyph": "knives", "cost": 70, "frag": 2, "teach": "knives",
		"text": "Learn Shade Knives: five void blades flung across your aim, each bending to the first foe it meets.",
		"lore": "Every hermit in the Anchorholds was walled in with a knife, for bread and nothing else. She kept all of theirs."},
	{"id": "edict", "needs": "crown_shard", "name": "The Unspoken Edict", "glyph": "storm", "cost": 80, "frag": 2, "teach": "storm",
		"text": "Learn Rift Storm: lightning from the staff that leaps foe to foe, three in all.",
		"lore": "The Crown's edicts went from mouth to mouth faster than anyone could run. The shard still has the first word."},
	{"id": "sky", "needs": "ascension_seal", "name": "Open Sky", "glyph": "sigil", "cost": 120, "frag": 3,
		"text": "Every spell recovers 15% sooner, and you hold 20 more Gloom.",
		"lore": "The door is shut. What it was holding back is yours to spend."},
]

## Charms (ItemDB kind "charm"): effect per charm, applied while worn.
const CHARM_FX := {
	"charm_candle": {"dark_mult": 0.9},
	"charm_thread": {"step_range": 1.5},
	"charm_lampglass": {"ward_life": 2.0},
	"charm_bead": {"kill_relief": 2.0},
	"charm_clapper": {"power": 0.08},
	"charm_ring": {"lance_charge": 0.85},
	# elite bounties (encounters system pays them out; they are never laid in the world)
	"hobbs_knuckles": {"lash_power": 0.25},
	"lisles_tally": {"mark_dmg": 0.25},
	"briar_antler": {"step_briar": 1.0},
	"heart_stone": {"gloom_add": 10.0, "lit_mult": 1.15},
	"cinder_censer": {"lance_blast": 0.6},
	"scraped_face": {"cd": -0.05},
	"oak_heartwood": {"lit_mult": 1.25, "reach_add": 1.0},
	"echo_bell": {"peal_echo": 1.0},
	"varrs_signet": {"kill_spark": 1.0},
	"brine_censer": {"wounds_add": 20.0},
	# build charms (found in the world): each bends a spell toward a way of fighting
	"charm_hook": {"hook": 1.0},
	"charm_rosary": {"rosary": 1.0},
	"charm_jar": {"jar": 1.0},
	# quest charms (the village's quests award them; never laid in the world)
	"charm_ferrule": {"step_cd": 0.8, "ferrule": 1.0},
	"charm_waystone": {"ward_life": 1.5, "well_life": 1.5},
	"charm_chalk": {"chalk": 1.0},
}
## Charms the village's quests award (core/story, agent E): who gives them, shown while unearned.
const QUEST_CHARMS := {
	"charm_ferrule": "Quest: Hild, at the forge",
	"charm_waystone": "Quest: Joram, on the Pilgrims' Road",
	"charm_chalk": "Quest: the Kindled Keg's missing ale",
}
## The two a task's choice can lose for good: [task, the pick that earns it, what became of it otherwise].
const QUEST_CHARM_LOST := {
	"charm_ferrule": ["edda_tongs", "forge", "Given up: the tongs lie on Edda's stone"],
	"charm_chalk": ["keg_thief", "covered", "Given up: you did not square it with the keep for Nan"],
}


## Has the wanderer chosen the other way? Then the charm is not there to earn.
static func quest_charm_lost(id: String) -> bool:
	var row: Array = QUEST_CHARM_LOST.get(id, [])
	if row.is_empty() or Travel.count(id) > 0:
		return false
	var q: Variant = (Travel.story.get("quests", {}) as Dictionary).get(row[0])
	var pick := String((q as Dictionary).get("p", "")) if q is Dictionary else ""
	return pick != "" and pick != String(row[1])


## An unearned quest charm's line on its card.
static func quest_charm_line(id: String) -> String:
	return String(QUEST_CHARM_LOST[id][2]) if quest_charm_lost(id) else String(QUEST_CHARMS.get(id, ""))


## Charms won from the encounters system's elites: where the bounty walks (shown while unclaimed).
const ELITE_CHARMS := {
	"hobbs_knuckles": "Bounty: Hobb, Who Knocks Thrice, on the east road",
	"lisles_tally": "Bounty: Brother Lisle, the Counted, on the fen descent",
	"briar_antler": "Bounty: the Briar Hart, in the deep Thornwood",
	"heart_stone": "Bounty: Old Sunk, Three Stones, in the south fen pools",
	"cinder_censer": "Bounty: the Cinder Cantor, on the Rift's rim",
	"scraped_face": "Bounty: the Faceless Penitent, in the Deeper Night",
	"oak_heartwood": "Bounty: the Root-Wife, at the roots of the Grandmother Oak",
	"echo_bell": "Bounty: the Answerer, at the foot of the Well of Echoes",
	"varrs_signet": "Bounty: Captain Varr, in the Siege Lines",
	"brine_censer": "Bounty: the Brine-Wife, on the White Pans",
}
## Where each found charm is, and the place named while it is still lost. (30 Nov, SYS-5: eight of the nine lay on open
## ground and the hand-built puzzles paid only ash; each is now a hidden place's reward (`secret`: pages.gd REWARDS), and
## only Maud's candle, the first and teaching one, lies in the open (`at`, x and z on the Realm map). The Clapper's old
## spot was ~460 m from the Rift it named, WAN-11; it is in the Fallen Bells' coffer, on the rim, now.)
const CHARM_SPOTS := {
	"charm_candle": {"at": Vector2(-20.6, 46.6), "where": "Hearthward, by Maud's window"},
	"charm_thread": {"secret": "pell", "where": "Pell's Den, in Hearthward"},
	"charm_lampglass": {"secret": "crypt", "where": "Corvin's Drowned Crypt, in the Hollow Fen"},
	"charm_bead": {"secret": "barrow", "where": "the Upturned Barrow, in the Barrow Field"},
	"charm_clapper": {"secret": "bells", "where": "the Fallen Bells, on the Ashen Rift's rim"},
	"charm_ring": {"secret": "oak", "where": "the Hollow Oak, in the Thornwood"},
	"charm_hook": {"secret": "boathouse", "where": "the Sunken Boat-House, at Stillwater (something must cut it free)"},
	"charm_rosary": {"secret": "cist", "where": "Ansel's Cist, by the Chapel of the First Kindling"},
	"charm_jar": {"secret": "singing", "where": "the Singing Stones, in the Glimmer Glade"},
}
const BASE_SLOTS := 2
## Charm effects that switch a behaviour on (the rest add, or multiply for the *_mult keys and the two charges).
## (30 Nov, SYS-3: charms, cores and legends are the only things that switch behaviours on; the gear traits that
## copied them are gone, gear_db.gd TRAITS.)
const CHARM_FLAGS := ["hook", "rosary", "jar", "ferrule", "chalk", "step_briar", "peal_echo", "kill_spark"]
const GearStats := preload("res://core/items/gear_stats.gd")   # gear: the one hook (mods, below)


static func ember(id: String) -> Dictionary:
	for e: Dictionary in EMBERS:
		if e.id == id:
			return e
	return {}


static func spell(id: String) -> Dictionary:
	for s: Dictionary in SPELLS:
		if s.id == id:
			return s
	return {}


static func core(id: String) -> Dictionary:
	for c: Dictionary in CORES:
		if String(c.id) == id:
			return c
	return {}


## A spell that is learned at the Kindling before it can be ranked or slotted.
static func learnable(id: String) -> bool:
	return spell(id).has("learn")


## r35: the stock spells after Rift Bolt are taught by the story (kindling.gd teach(): the Keep,
## the first kill, the first seal, the first great one). Progression state "taught" holds them; a
## save from before staging (no "taught" key) knows all four. zz/ harness scenes know all four too,
## unless one opts in to staging with Engine meta "staged_spells".
const TAUGHT_LATER := ["lance", "nova", "ward", "step"]


static func taught(st: Dictionary) -> Array:
	var t: Variant = st.get("taught", null)
	if not (t is Array) or _harness_all():
		return TAUGHT_LATER.duplicate()
	var out: Array = []
	for id: String in TAUGHT_LATER:
		if (t as Array).has(id):
			out.append(id)
	return out


static func _harness_all() -> bool:
	if Engine.has_meta(&"staged_spells"):
		return false
	var tree := Engine.get_main_loop() as SceneTree
	var cs := tree.current_scene if tree else null
	return cs != null and cs.scene_file_path.begins_with("res://zz/")


## Spells the wanderer can cast: Rift Bolt, the stock spells the story has taught, and any learned.
static func known(st: Dictionary) -> Array:
	var out: Array = ["bolt"] + taught(st)
	var k: Variant = st.get("known", [])
	if k is Array:
		for id: Variant in k:
			if not out.has(String(id)) and not spell(String(id)).is_empty():
				out.append(String(id))
	return out


static func knows(st: Dictionary, id: String) -> bool:
	return known(st).has(id)


## The four swappable hotbar slots (1..4), validated: unknown or doubled ids fall back.
static func loadout(st: Dictionary) -> Array:
	var raw: Variant = st.get("loadout", [])
	var out: Array = []
	var k := known(st)
	for i in 4:
		var id := String((raw as Array)[i]) if raw is Array and i < (raw as Array).size() else ""
		if id == "" or id == "bolt" or not k.has(id) or out.has(id):
			id = ""
		out.append(id)
	# fill gaps with the defaults first, then anything known and unslotted
	for i in 4:
		if out[i] != "":
			continue
		for cand: String in [LOADOUT_DEFAULT[i]] + LOADOUT_DEFAULT + k:
			if cand != "bolt" and k.has(cand) and not out.has(cand):
				out[i] = cand
				break
	return out


## The core in the orb ("" = the Hollow Core). Only an owned core counts.
static func core_of(st: Dictionary) -> String:
	var c := String(st.get("core", ""))
	if c == "" or core(c).is_empty() or Travel.count(c) <= 0:
		return ""
	return c


static func rite(id: String) -> Dictionary:
	for r: Dictionary in RITES:
		if r.id == id:
			return r
	return {}


static func oath_tier(tier: int) -> Dictionary:
	for o: Dictionary in OATHS:
		if int(o.tier) == tier:
			return o
	return {}


static func rank(st: Dictionary, id: String) -> int:
	return int((st.get("ranks", {}) as Dictionary).get(id, 0))


static func oath(st: Dictionary, tier: int) -> String:
	return String((st.get("oaths", {}) as Dictionary).get(str(tier), ""))


static func has_oath(st: Dictionary, oath_id: String) -> bool:
	for o: Dictionary in OATHS:
		var pick := oath(st, int(o.tier))
		if pick != "" and String((o[pick] as Dictionary).id) == oath_id:
			return true
	return false


## Cords for charms: two, the Kindling's Charm Cord, and the Long Ledger's (core/story/long_ledger.gd UNLOCKS).
static func slots(st: Dictionary) -> int:
	return BASE_SLOTS + rank(st, "cord") + int(st.get("ledger_cords", 0))


static func worn(st: Dictionary) -> Array:
	var w: Variant = st.get("worn", [])
	return w if w is Array else []


## Cost and gate of the next rank of an ember / spell / rite id. {} when maxed.
static func next_of(st: Dictionary, id: String) -> Dictionary:
	var r := rank(st, id)
	var e := ember(id)
	if not e.is_empty():
		if r >= int(e.max):
			return {}
		return {"cost": int(e.cost[r]), "gate": int(e.gate[r]), "rank": r + 1, "frag": int((e.get("frag", []) as Array)[r]) if r < (e.get("frag", []) as Array).size() else 0}
	if not spell(id).is_empty():
		if r >= 3:
			return {}
		return {"cost": int(SPELL_COST[r]), "gate": int(SPELL_GATE[r]), "rank": r + 1, "frag": int(SPELL_FRAG[r])}
	var ri := rite(id)
	if not ri.is_empty():
		if r >= 1:
			return {}
		return {"cost": int(ri.cost), "gate": 0, "rank": 1, "needs": String(ri.needs), "frag": int(ri.get("frag", 0))}
	return {}


## Great ones ever felled, in any cycle (30 Nov, SYS-2: the Deeper Night clears Travel.bosses_slain, and the Kindling's
## gates, the Path points and the Hearthfire read that count, so ringing the bell re-locked the menu and left a full
## tree five points in debt). Kept in this state as ids; an older save is seeded from this cycle's kills and from the
## trophies it holds (a trophy is proof of its keeper's fall).
static func felled(st: Dictionary) -> Array:
	var f: Array = st.get("felled", []) if st.get("felled", []) is Array else []
	for id: String in Travel.bosses_slain:
		if not f.has(id):
			f.append(id)
	for boss: String in ItemDB.BOSS_TROPHY:
		if not f.has(boss) and Travel.count(String(ItemDB.BOSS_TROPHY[boss])) > 0:
			f.append(boss)
	st["felled"] = f
	return f


## Everything the save buys, as numbers the runtime and the skills apply.
static func mods(st: Dictionary) -> Dictionary:
	var m := {
		"power": 1.0 + 0.1 * rank(st, "will"),
		"cd": 1.0 - 0.07 * rank(st, "quick"),
		"gloom_add": 15.0 * rank(st, "warmth"),
		"dark_mult": 1.0 - 0.12 * rank(st, "banked"),
		"lit_mult": 1.0,
		"kill_relief": 0.0,
		"step_range": 0.0,
		"ward_life": 0.0,
		"lance_charge": 1.0,
		"lance_blast": 0.0,
		"lash_power": 1.0,
		"mark_dmg": 0.0,
		"step_briar": false,
		"lash_every": 3,
		"pyre": false, "tally": false, "door": false,
		"bramble": rank(st, "bramble") > 0,
		"deep": rank(st, "deep") > 0,
		"count": rank(st, "count") > 0,
		"core": core_of(st),
		"hook": false, "rosary": false, "jar": false, "ferrule": false, "chalk": false,
		"step_cd": 1.0, "well_life": 0.0,
		"wounds_add": 0.0, "breath_add": 0.0,
	}
	for s: Dictionary in SPELLS:
		m[String(s.id)] = rank(st, String(s.id))
	if rank(st, "sky") > 0:
		m.cd -= 0.15
		m.gloom_add += 20.0
	if has_oath(st, "hearth"):
		m.lit_mult = 1.6
	if has_oath(st, "hollow"):
		m.kill_relief += 4.0
	if has_oath(st, "lash"):
		m.lash_every = 2
	if has_oath(st, "pyre"):
		m.pyre = true
		m.lance_charge *= 0.7
	if has_oath(st, "tally"):
		m.tally = true
	if has_oath(st, "door"):
		m.door = true
	for c in worn(st):
		if Travel.count(String(c)) <= 0:
			continue
		var fx: Dictionary = CHARM_FX.get(String(c), {})
		for key: String in fx:
			var v := float(fx[key])
			if key in CHARM_FLAGS:
				if v > 0.0:
					m[key] = true
			elif key in ["dark_mult", "lit_mult", "lance_charge", "step_cd"]:
				m[key] = float(m.get(key, 1.0)) * v
			else:
				m[key] = float(m.get(key, 0.0)) + v
	GearStats.apply(m)   # gear (core/items/gear_stats.gd): worn gear folds in here, last
	return m


## A modifier from the live table, or `d` before the runtime has filled it.
static func get_mod(key: String, d: Variant) -> Variant:
	return live.get(key, d)


## Number of things owned: every rank, rite, oath and learned spell (a coarse power level for other systems).
## (30 Nov, WAN-14: it subtracted the five stock spells from what was known, so a new game sat at -4 and a rank bought
## before the first worn piece left the untuned stock skills in the hotbar; the spells learned are counted instead.)
static func tier_of(st: Dictionary) -> int:
	var n := 0
	for k in (st.get("ranks", {}) as Dictionary):
		n += int(st.ranks[k])
	n += (st.get("oaths", {}) as Dictionary).size()
	n += (st.get("known", []) as Array).size() if st.get("known", []) is Array else 0
	return n
