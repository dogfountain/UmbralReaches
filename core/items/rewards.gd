extends Node
## The night's reward rules, which used to live in Travel: what a boss kill pays (trophy, grave ash,
## the Thorn Heart's attunement), what an ordinary kill pays (more on deep ground, more to an Ash-Gleaner), and that a bell
## keeper's relic arrives attuned to its first variant. Travel keeps the inventory and the save; this node only decides what
## to hand it. One instance per night (world/main.gd); a test without a night adds its own.

const UpgradeDB := preload("res://core/life/progression/upgrade_db.gd")
const DEEP_PINCH := 4          ## a pinch more for every so many tiers of the ground it stood on (Tiers.TIERS): 2 on Hollow Night ground, 3 in the Long Dark


func _ready() -> void:
	Events.boss_slain.connect(_on_boss_slain)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.item_gained.connect(_on_item_gained)


func _on_boss_slain(id: String) -> void:
	if ItemDB.BOSS_TROPHY.has(id):
		Travel.give(ItemDB.BOSS_TROPHY[id], 1, false)
	if id == "thornwarden" and not Travel.relics.has("thorn"):
		Travel.relics["thorn"] = &"splinter"          # the Thorn Heart arrives attuned to Splinter
	Travel.give("grave_ash", ItemDB.ASH_PER_BOSS, false)
	Travel.save_next()


func _on_enemy_killed(e: Node) -> void:
	# (14 Dec: audit 11) a summoned add (a brood's mites, a boss's wave: BossKit `summoned_by`) pays no ash: a Brood
	# Mother left to hatch was an ash farm
	if e.has_meta(&"boss_id") or e.has_meta(&"summoned_by"):
		return
	var n := ItemDB.ASH_PER_KILL + int(e.get_meta(&"enc_tier", 0)) / DEEP_PINCH
	if e.has_meta(&"elite_id") or e.has_meta(&"guardian_id"):
		n = ItemDB.ASH_PER_ELITE
	var every := int(UpgradeDB.live.get("pinch_every", 0.0))       # the Ash-Gleaner (paths_db.gd)
	if every > 0:
		var h := Travel.system_state("hearth")
		h["gleaned"] = int(h.get("gleaned", 0)) + 1
		if int(h.gleaned) % every == 0:
			n += 1
	Travel.give("grave_ash", n, false, false)
	Travel.save_lazy()


func _on_item_gained(id: String, amount: int, _total: int) -> void:
	if amount > 0:
		attune_relic(id)


## A bell keeper's relic arrives attuned to its first variant (the Thorn Heart's way).
static func attune_relic(id: String) -> void:
	var rk := String(ItemDB.def(id).get("relic", ""))
	if rk != "" and not rk in ["bone", "thorn"] and not Travel.relics.has(rk) and Reliquary.VARIANTS.has(rk):
		Travel.relics[rk] = (Reliquary.VARIANTS[rk] as Array)[0]
		Travel.save_soon()
