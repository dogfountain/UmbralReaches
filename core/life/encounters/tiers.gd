extends RefCounted
## Encounters: regional danger tiers. A place has a base danger (the Hearthward road is gentle, the
## Rift and the summit are not); a great one felled deepens its own country two steps and the countries round it one
## (BOSS_COUNTRY), and the Ascended Warden's fall deepens every country one; the Deeper Night (NG+) counts every great
## one as felled and adds two more per cycle (depth_at). A tier scales the camps' pawns (health, how much Gloom a
## blow fills, a little pace -- never the telegraph times), decides how often a pawn wears a
## variant (scarred, iron-scrapped) and whether a camp gets a mixed-in extra member.
## Pure/static: everything reads Travel and the encounters state; nothing here holds state.

## Base danger by RealmLayout region id.
const REGION_BASE := {
	"hearth": 0, "road": 0, "glade": 0, "chapel": 1, "thornwood": 1, "henge": 1, "fen": 1,
	"barrows": 2, "ossuary": 2, "rift": 4, "crags": 2, "summit": 4,       # (the rift and the summit: the far north-east, the night's end)
	# r34: the new ground, at the tiers RealmLayout.REGIONS suggests (the far quarry and the
	# Founder's Pits under the Crowns are the hard ones; the Rooted Holds stay gentle)
	"quarry": 2, "foundry": 2, "holds": 1, "moor": 1, "orchard": 1, "necropolis": 1, "mere": 1,
	# the Outer Marches and the downs, at the tiers RealmLayout.REGIONS suggests (Weirford and Saltmarket
	# are the safe towns; the Siege Lines round the fallen Hierarch and the Anchorholds, each under a boss, are the hard ones)
	"weirford": 1, "sorrow": 2, "plinth": 2, "siege": 3, "stillwater": 2, "anchorholds": 3, "saltmarket": 1,
	"saltpans": 2, "downs": 1, "oak": 2, "well": 2,
	# the Far Reaches (RealmReaches), the outer ring past the Marches and the next step of the curve: the country
	# round the two towns is 2 (the towns themselves are safe: SpawnRules.SAFE), the wild between them 3, the far
	# corners 4 (the Greyfell's keep, the Bellfall's crater, the Thousand Cairns: the furthest walks from the hub)
	"greyfell": 4, "lanternwood": 3, "kingsbarrows": 3, "reedmere": 3, "fallow": 2, "arches": 3, "southwood": 3,
	"bellfall": 3, "lastlight": 2, "nave": 3, "cairns": 4,
}
## The Pilgrims' Road is Hearthward's gentle road only inside the March Wall: past its gates the road's own
## strip takes this tier (the Marches' country on either side is 2).
const ROAD_OUTSIDE := 1
## A border eases: this near ground two or more tiers gentler, a place is a tier gentler itself, so no track goes from the hub's
## foes to the Siege Lines' in one step. Not the night's end: the rift and the summit are meant to be a wall.
const EASE := 48.0                 ## m from the gentler region's own ground (its edge blends over the first ~18 of them)
const ABRUPT := ["rift", "summit"]

## The level a plain pawn shows (Enemy.level(), the name plate): the first level of each tier's band, so the number
## always reads the danger it stands for (tier 0 levels 1-3 ... tier 6 levels 28-31), and within a band a place
## further from the hub reads a step or two higher (STEP_M: one step a ring of this many metres, up to STEPS).
## The night's depth lifts the tier, so the plate climbs with the bosses felled.
const LEVEL_BAND := [1, 4, 9, 14, 19, 24, 28, 32, 35, 38]
const STEP_M := 110.0
const STEPS := 3
const HUB := Vector2(4.0, 36.0)

## Per tier: health x, Gloom per blow x, pace x, chance a pawn wears a variant, chance a camp gets
## one more (mixed) member, which variants it may draw. Night one stops at NIGHT_ONE_TOP (the Umbral Night); the three
## past it are the Deeper Night's (30 Nov, EN-7: the table ended at 6, so from the second Deeper Night on NG added nothing).
const NIGHT_ONE_TOP := 6
const TIERS: Array[Dictionary] = [
	{"name": "Dusk", "hp": 1.0, "dmg": 1.0, "pace": 1.0, "variant": 0.0, "extra": 0.0, "pool": []},
	{"name": "Night", "hp": 1.25, "dmg": 1.1, "pace": 1.03, "variant": 0.25, "extra": 0.2, "pool": ["scarred"]},
	{"name": "Deep Night", "hp": 1.5, "dmg": 1.2, "pace": 1.05, "variant": 0.45, "extra": 0.35, "pool": ["scarred", "scarred", "ironclad"]},
	{"name": "Black Night", "hp": 1.8, "dmg": 1.3, "pace": 1.07, "variant": 0.6, "extra": 0.5, "pool": ["scarred", "ironclad"]},
	{"name": "Hollow Night", "hp": 2.1, "dmg": 1.4, "pace": 1.09, "variant": 0.7, "extra": 0.6, "pool": ["scarred", "ironclad", "ironclad"]},
	{"name": "Deeper Night", "hp": 2.5, "dmg": 1.5, "pace": 1.11, "variant": 0.85, "extra": 0.7, "pool": ["ironclad", "deeper"]},
	{"name": "Umbral Night", "hp": 3.0, "dmg": 1.6, "pace": 1.13, "variant": 1.0, "extra": 0.8, "pool": ["ironclad", "deeper", "deeper"]},
	{"name": "Starless Night", "hp": 3.5, "dmg": 1.8, "pace": 1.15, "variant": 1.0, "extra": 0.85, "pool": ["deeper", "deeper", "ironclad"]},
	{"name": "The Long Dark", "hp": 4.1, "dmg": 2.05, "pace": 1.17, "variant": 1.0, "extra": 0.9, "pool": ["deeper"]},
	{"name": "Night Without End", "hp": 4.8, "dmg": 2.35, "pace": 1.19, "variant": 1.0, "extra": 1.0, "pool": ["deeper"]},
]

## (30 Nov, EN-7 / EN-6: every felled great one deepened the WHOLE map a step, so by the fourth most of the map sat at the
## top tier, the wanderer's growth was never felt (WAN-1), and killing the optional great ones was punished everywhere.)
## Where each great one's fall is felt: its own country two steps, the countries round it one. The Warden's door is the
## whole night's: every country one, his own two more (the summit and the rift are already the hardest ground).
const BOSS_COUNTRY := {
	"thornwarden": {"own": ["henge"], "near": ["thornwood", "chapel", "glade", "holds"]},     # (23 Dec: not the quarry: it opens two acts later, and stood at level 17 beside the Pits' 12)
	"bone_abbot": {"own": ["ossuary"], "near": ["necropolis", "orchard", "oak", "downs", "barrows", "fen"]},
	"r37_anchoress": {"own": ["anchorholds"], "near": ["stillwater", "foundry", "moor", "crags"]},
	"r37_hierarch": {"own": ["siege"], "near": ["plinth", "sorrow", "weirford", "downs"]},
	"ascended_warden": {"own": ["summit", "rift"], "near": []},
}
const OWN_STEPS := 2
const NEAR_STEPS := 1

## Mixed packs: what joins a camp in each region (heavier kinds as the tier climbs).
const REGION_POOL := {
	"road": ["wretch", "crawler", "husk", "burrower", "gaunt"], "hearth": ["wretch", "crawler"], "chapel": ["wretch", "husk", "spitter", "chanter", "tollman"],
	"glade": ["crawler", "wretch"], "thornwood": ["crawler", "leaper", "wretch", "spitter", "chanter", "gaunt"], "henge": ["leaper", "crawler", "gaunt"],
	"fen": ["ossuant", "spitter", "wretch", "burrower", "quiller"], "barrows": ["ossuant", "husk", "spitter", "bulwark", "quiller"], "rift": ["husk", "spitter", "leaper", "bulwark", "chanter", "tollman"],
	"summit": ["husk", "spitter", "leaper", "bulwark", "chanter", "quiller"], "crags": ["leaper", "husk", "burrower", "gaunt"], "ossuary": ["ossuant", "husk", "bulwark", "quiller", "chanter", "pilgrim"],
	# r34: each new region's own roster (docs/r34/layout.md; the camps in EnemySpawner.REALM_CAMPS)
	"quarry": ["husk", "leaper", "leaper", "wretch", "bulwark"], "foundry": ["cinder", "bulwark", "wretch", "cinder", "gaunt"],
	"moor": ["gaunt", "gaunt", "wretch", "crawler", "husk"], "orchard": ["burrower", "mite", "crawler", "burrower", "wretch"],
	"necropolis": ["pilgrim", "pilgrim", "ossuant", "chanter", "quiller"], "mere": ["husk", "spitter", "wretch", "spitter", "ossuant"],
	"holds": ["crawler", "wretch"],
	# --- south marches ---
	"downs": ["gaunt", "gaunt", "wretch", "crawler", "leaper"], "oak": ["burrower", "mite", "crawler", "wretch"],
	"well": ["spitter", "husk", "wretch", "spitter", "ossuant"],
	# --- west marches ---
	"weirford": ["wretch", "crawler"], "sorrow": ["wretch", "spitter", "crawler", "husk", "gaunt"],
	"plinth": ["husk", "bulwark", "chanter", "leaper", "husk"], "siege": ["bulwark", "husk", "chanter", "gaunt", "cinder"],
	# --- the east marches ---
	"stillwater": ["husk", "spitter", "wretch", "gaunt", "husk"], "anchorholds": ["bulwark", "chanter", "leaper", "husk", "quiller"],
	"saltmarket": ["wretch", "crawler"], "saltpans": ["husk", "burrower", "cinder", "gaunt", "crawler"],
	# --- the Far Reaches ---
	"greyfell": ["bulwark", "chanter", "leaper", "husk", "quiller"], "lanternwood": ["crawler", "spitter", "leaper", "mite", "wretch"],
	"kingsbarrows": ["ossuant", "pilgrim", "husk", "chanter", "bulwark"], "reedmere": ["husk", "spitter", "wretch", "burrower", "spitter"],
	"fallow": ["wretch", "crawler", "burrower"], "arches": ["husk", "leaper", "gaunt", "quiller", "chanter"],
	"southwood": ["gaunt", "leaper", "crawler", "mite", "spitter"], "bellfall": ["cinder", "bulwark", "husk", "cinder", "tollman"],
	"lastlight": ["wretch", "crawler"], "nave": ["husk", "ossuant", "chanter", "spitter", "pilgrim"], "cairns": ["gaunt", "pilgrim", "husk", "quiller", "leaper"],
	# --- the landmarks (LandmarkSites.REGIONS): each its country's roster
	"fallmtn": ["husk", "bulwark", "chanter", "leaper", "husk"], "drowned_tower": ["husk", "spitter", "wretch", "gaunt", "husk"],
	"moonbridge": ["gaunt", "gaunt", "wretch", "crawler", "leaper"],
}

## r34: a region's own look for some kinds (Variants.REGIONAL): what the quarry and the mere make of
## the hollowed that walk there. Camps, tides and ambushes in the region wear it.
const REGION_VARIANT := {
	"quarry": {"husk": "stonebound", "bulwark": "stonebound", "leaper": "stonebound"},
	"mere": {"husk": "drowned", "wretch": "drowned", "ossuant": "drowned"},
	# --- west marches ---
	"sorrow": {"husk": "drowned", "wretch": "drowned"},
	"plinth": {"husk": "stonebound", "bulwark": "stonebound", "leaper": "stonebound"},
	"siege": {"husk": "stonebound", "bulwark": "stonebound"},
	# --- the east marches ---
	"stillwater": {"husk": "drowned", "wretch": "drowned"},
	"anchorholds": {"husk": "stonebound", "bulwark": "stonebound"},
	# --- the Far Reaches ---
	"greyfell": {"husk": "stonebound", "bulwark": "stonebound", "leaper": "stonebound"},
	"reedmere": {"husk": "drowned", "wretch": "drowned"},
	"nave": {"husk": "drowned", "wretch": "drowned", "ossuant": "drowned"},
	# --- the landmarks ---
	"fallmtn": {"husk": "stonebound", "bulwark": "stonebound", "leaper": "stonebound"},
	"drowned_tower": {"husk": "drowned", "wretch": "drowned"},
}

const KIND_PATHS := {
	"wretch": "res://core/enemy/wretch.gd", "husk": "res://core/enemy/husk.gd", "crawler": "res://core/enemy/crawler.gd",
	"leaper": "res://core/enemy/leaper.gd", "spitter": "res://core/enemy/spitter.gd", "ossuant": "res://core/enemy/ossuant.gd",
	"bulwark": "res://core/enemy/bulwark.gd", "chanter": "res://core/enemy/chanter.gd",
	"burrower": "res://core/enemy/burrower.gd", "mite": "res://core/enemy/mite.gd",
	# r31 (docs/enshrouded/enemies.md)
	"gaunt": "res://core/enemy/gaunt.gd", "quiller": "res://core/enemy/quiller.gd", "tollman": "res://core/enemy/tollman.gd",
	# r34
	"pilgrim": "res://core/enemy/pilgrim.gd", "cinder": "res://core/enemy/cinder_caster.gd",
}


static func region_id(at: Vector3) -> String:
	return String(region(at).id)


## The region `at` belongs to: the one it stands in, else the nearest. A twenty-fifth of the land lies between the regions' edges
## (the old meadow north of the village, the shelf east of the Anchorholds); it read as Hearthward, so the ground beside the rift
## fell to the hub's tier and pool.
static func region(at: Vector3) -> Dictionary:
	var r := RealmLayout.region_at(at.x, at.z)
	if not r.is_empty():
		return r
	var p := Vector2(at.x, at.z)
	var cell := Vector2i((p / CELL).floor())
	if not _nearest.has(cell):
		var best := INF
		for q: Dictionary in RealmLayout.REGIONS:
			var d := _off(q, p)
			if d < best:
				best = d
				_nearest[cell] = q
	return _nearest[cell]


const CELL := 8.0                  ## m: the two answers below are kept a cell (a region never moves)
static var _nearest := {}          ## Vector2i -> the region nearest a cell that is in none
static var _by_gentle := {}        ## Vector3i(cell, tier) -> whether ground of that tier or gentler lies within EASE


## How far `p` is outside a region's own ground (0 in it): its rect or circle (0.8 r, place_weight's plateau), or a blob of it.
static func _off(r: Dictionary, p: Vector2) -> float:
	var d := INF
	if r.has("rect"):
		var b: Rect2 = r.rect
		d = p.distance_to(p.clamp(b.position, b.end))
	else:
		d = maxf(0.0, p.distance_to(r.c) - 0.8 * float(r.get("name_r", r.r)))
	for o: Dictionary in r.get("blobs", []):
		d = minf(d, maxf(0.0, p.distance_to(o.c) - 0.8 * float(o.r)))
	return d


## Is there ground of base tier `tier` or gentler within EASE of `p`?
static func _gentle_near(p: Vector2, tier: int) -> bool:
	var c := (p / CELL).floor()
	var k := Vector3i(int(c.x), int(c.y), tier)
	if not _by_gentle.has(k):
		_by_gentle[k] = RealmLayout.REGIONS.any(func(r: Dictionary) -> bool:
			var t := region_base(String(r.id))
			if String(r.id) == "road" and absf(p.x) > RealmLayout.MARCH_WALL_X:
				t = ROAD_OUTSIDE
			return t <= tier and _off(r, p) < EASE)
	return _by_gentle[k]


## How many steps the WHOLE night has deepened: the Warden's door (one) and the Deeper Night's floor (every great one
## counted, two a cycle). r31 (r30 critique 12): the wanderer's own growth never deepens it -- spending ash must not make
## the world tougher. Depth buys behaviour as well as numbers (`behave`). A country's own depth is depth_at().
static func night_depth() -> int:
	var ng := ng_level()
	var warden := ng > 0 or Travel.bosses_slain.has("ascended_warden")
	return (1 if warden else 0) + 2 * ng


## How deep the night is at `at`: the whole night's depth, and each great one felled whose country this is (OWN_STEPS)
## or borders (NEAR_STEPS). In the Deeper Night every great one counts as felled, so it starts where night one ended and
## two steps deeper (30 Nov, SYS-2: the bell cleared the kills and every country fell three tiers).
static func depth_at(at: Vector3) -> int:
	return night_depth() + country_depth(region_id(at))


## The great ones' share of a country's depth (`id` a RealmLayout region id).
static func country_depth(id: String) -> int:
	var all := ng_level() > 0
	var d := 0
	for boss: String in BOSS_COUNTRY:
		if not all and not Travel.bosses_slain.has(boss):
			continue
		var c: Dictionary = BOSS_COUNTRY[boss]
		if (c.own as Array).has(id):
			d += OWN_STEPS
		elif (c.near as Array).has(id):
			d += NEAR_STEPS
	return d


static func ng_level() -> int:
	var st: Variant = Travel.systems.get("encounters", {})
	return int((st as Dictionary).get("ng", 0)) if st is Dictionary else 0


static func tier_at(at: Vector3) -> int:
	return clampi(base_at(at) + depth_at(at), 0, top())


## The deepest tier tonight: the Umbral Night on night one, the table's last in the Deeper Night.
static func top() -> int:
	return (TIERS.size() - 1) if ng_level() > 0 else NIGHT_ONE_TOP


## The base danger where `at` stands: its region's, but the road beyond the March Wall is not Hearthward's road, and a border with
## much gentler ground is eased (EASE).
static func base_at(at: Vector3) -> int:
	var id := region_id(at)
	if id == "road" and absf(at.x) > RealmLayout.MARCH_WALL_X:
		return ROAD_OUTSIDE
	var t := region_base(id)
	return t - 1 if t >= 2 and not (id in ABRUPT) and _gentle_near(Vector2(at.x, at.z), t - 2) else t


## How far into its band a place at `at` reads: a step a STEP_M ring out from the hub (0 .. STEPS).
static func step_at(at: Vector3) -> int:
	return clampi(int(Vector2(at.x, at.z).distance_to(HUB) / STEP_M), 0, STEPS)


## The level a pawn of tier `tier` shows at `at` (`weight` 1 for a full-bodied kind, rank bonus by the caller).
static func level_for(tier: int, at: Vector3, weight := 1) -> int:
	return int(LEVEL_BAND[clampi(tier, 0, LEVEL_BAND.size() - 1)]) + step_at(at) + weight


## Base danger of a region id: REGION_BASE, else the tier RealmLayout.REGIONS suggests, else 1.
static func region_base(id: String) -> int:
	if REGION_BASE.has(id):
		return int(REGION_BASE[id])
	for r: Dictionary in RealmLayout.REGIONS:
		if String(r.id) == id:
			return int(r.get("tier", 1))
	return 1


## r34: the regional variant a pawn of `kind` wears at `at` ("" = none).
static func region_variant(at: Vector3, kind: String) -> String:
	var m: Dictionary = REGION_VARIANT.get(region_id(at), {})
	return String(m.get(kind, ""))


static func info(tier: int) -> Dictionary:
	return TIERS[clampi(tier, 0, TIERS.size() - 1)]


## Deterministic per-slot dice (the same camp rolls the same way until the night deepens).
static func roll(key: String, salt: int) -> float:
	var h := hash(key + "#" + str(salt))
	return float(absi(h) % 10007) / 10007.0


## The variant a pawn at `at` wears ("" = plain). Seal guards and roamers alike.
static func pick_variant(at: Vector3, key: String, salt := 0) -> String:
	var t := info(tier_at(at))
	var pool: Array = t.pool
	if pool.is_empty() or roll(key, 11 + salt) >= float(t.variant):
		return ""
	return String(pool[int(roll(key, 23 + salt) * float(pool.size())) % pool.size()])


## A named elite's and a guardian's health over its table's (rares.gd HP_K is the same): at the table's own they fell in 2 to 5 s of the
## usual fire, before their second move.
const NAMED_HP := 2.5


## Scale a fresh pawn (before it enters the tree: _ready sets hp from max_hp).
static func scale_stats(e: Node, tier: int) -> void:
	var t := info(tier)
	var base_hp := int(e.get("max_hp"))
	var hp := maxi(base_hp, roundi(float(base_hp) * float(t.hp)))
	if tier >= 2 and hp == base_hp:
		hp += 1
	e.set("max_hp", hp)
	e.set("hp", float(hp))
	e.set("strike_gloom", float(e.get("strike_gloom")) * float(t.dmg))
	if "spit_gloom" in e:
		e.set("spit_gloom", float(e.get("spit_gloom")) * float(t.dmg))
	e.set("walk_speed", float(e.get("walk_speed")) * float(t.pace))
	behave(e, tier)
	e.set_meta(&"enc_tier", tier)


## The `dmg` multiplier of the tier stored on a pawn (`enc_tier`), 1.0 when it was never scaled.
## For the literal blows (pools, slag, a tollman's clang) that scale_stats does not reach.
static func dmg_of(e: Node) -> float:
	if e == null or not e.has_meta(&"enc_tier"):
		return 1.0
	return float(info(int(e.get_meta(&"enc_tier"))).dmg)


## r31: the deeper the night, the cannier the pack -- more chains and feints, never shorter tells.
## Tier 0-1 as built; each tier past 1 adds a little (capped), so the late game has teeth that are
## not just a longer health bar.
static func behave(e: Node, tier: int) -> void:
	var k := clampi(tier - 1, 0, 8)
	if k == 0 or not (e is Enemy):
		return
	var en := e as Enemy
	if en.combo_max > 0 or en.role == &"flanker":
		en.combo_max = maxi(en.combo_max, 1)
		en.combo_chance = minf(en.combo_chance + 0.06 * float(k), 0.6)
	if en.strike_range > 0.0:
		en.feint_chance = minf(en.feint_chance + 0.04 * float(k), 0.35)
		en.attack_gap = maxf(0.6, en.attack_gap - 0.08 * float(k))     # and less breath between its blows


## A pawn already in the world (planted before encounters loaded): same scaling, bar refreshed.
static func scale_live(e: Node, tier: int) -> void:
	if e.has_meta(&"enc_tier"):
		return
	scale_stats(e, tier)
	var bar: Variant = e.get("_hp_bar")
	if bar is MeshInstance3D:
		(bar as MeshInstance3D).set_instance_shader_parameter(&"segments", Enemy.hp_segments(int(e.get("max_hp"))))
	if e is Enemy:
		(e as Enemy)._refresh_hp(false)


## The mixed-pack kind a camp in this region would gain at this tier.
static func extra_kind(at: Vector3, key: String) -> String:
	var pool: Array = REGION_POOL.get(region_id(at), ["wretch"])
	var tier := tier_at(at)
	# heavier picks from the pool's tail as the night deepens
	var i := int(roll(key, 41) * float(pool.size()) + float(tier) * 0.35) % pool.size()
	return String(pool[i])


static func script_for(kind: String) -> GDScript:
	return load(KIND_PATHS.get(kind, KIND_PATHS.wretch)) as GDScript
