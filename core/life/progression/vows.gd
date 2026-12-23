class_name Vows
extends Node
## Vows: at level 5, 10, 15, 20, 25 and 30 the wanderer swears one of three vows. Each changes how the night is played;
## none is a flat number. Eighteen in all, three to a tier, drawn from the Hearth (fire and rest), the Road (travel, horse, courier)
## and the Rift (the dark and the dead). A vow is chosen once, at the panel (ui/vow_panel.gd), which opens by itself once when
## the wanderer is safe after a tier is reached, and at every camp while one waits (camp_rite.gd; 30 Nov: it re-opened every
## two minutes until a choice was made, wherever the wanderer was); the choice is saved
## (Travel.story["vows"] = {"5": id, ...}) and the Count lists them. The Paths' point-per-level tree is unchanged.
## Effects are signals and what other systems ask: `Vows.has(id)` (GatherNode the Hand's one more), `Vows.gather_mult(p)`
## (the Kindling: how much slower the Gloom gathers).
## A child of the story director (class Vows).

const TickPhase := preload("res://core/util/tick_phase.gd")
const Danger := preload("res://core/life/encounters/danger.gd")
const Tally := preload("res://core/story/tally.gd")
const Chronicle := preload("res://core/story/chronicle.gd")
const VowVoice := preload("res://core/story/vow_voice.gd")
const Days := preload("res://core/story/days.gd")
const Hearth := preload("res://core/life/progression/hearth.gd")
const FireRoad := preload("res://core/world/fire_road.gd")

const TIERS := [5, 10, 15, 20, 25, 30]
## id -> [tier index, path, name, text]
const DEFS := {
	"tithe": [0, "Hearth", "Tithe of Embers", "Every foe that falls within 28 m of a lit fire leaves a grave ash more. Fight where you can see your fire."],
	# (30 Nov, SYS-3: "Pilgrim's Appetite" was also a Hearth Path step, and "Banked Fire" sat beside the ember "Banked Coals")
	"roads": [0, "Road", "Wayfarer's Memory", "Every country you walk for the first time gives you 12 memory. The map is a thing to fill."],
	"banked": [0, "Rift", "Afterglow", "For 90 seconds after you kindle or rest at a fire, the Gloom gathers a third slower. Go out while it burns."],
	"lore": [1, "Hearth", "Fireside Lore", "A camp also gives you Rested. Sit more often."],
	"horse": [1, "Road", "Horse-Lord", "Your horse tires a third as fast and learns you half again as fast."],
	"coin": [1, "Rift", "The Bearers' Coin", "Every twelfth foe you put down leaves an ember shard, paid by the Bearers who count them."],
	"waiver": [2, "Hearth", "Light Step", "When you fall, the fire takes you back without its tithe of your ash."],     # (30 Nov, SYS-7: read as the road's toll)
	"luck": [2, "Road", "Courier's Luck", "Parcels pay forty percent more, and the gold time is kinder by a seventh."],
	"hand": [2, "Rift", "Scavenger's Hand", "What you gather, you gather one more of."],
	"lantern": [3, "Hearth", "Lantern-Bearer", "While you ride or carry a parcel, the Gloom gathers two fifths slower."],
	"emberroad": [3, "Road", "Kin of the Ember Road", "The Ember Road sets you down clean: Gloom gone, Wounds mended."],
	"unburdened": [3, "Rift", "The Unburdened Dead", "Every twenty-fifth foe you put down mends all your Wounds."],
	"spoils": [4, "Hearth", "Keeper's Spoils", "For three minutes after a great one falls, every kill leaves 3 more of its memory."],
	# (30 Nov, SYS-10: "Cartographer's Eye" (level 25) paid for countries first walked, mostly walked by then, and "Keeper of
	# the Door" (level 30, the Deeper Night's) paid for bells, which do not ring again. Both pay for what comes back now.)
	"bounty": [4, "Road", "Bounty-Taker", "Every named foe you put down (an elite or a rare) clears the dark from you and mends you whole. In the Deeper Night they all walk again."],
	"hardened": [4, "Rift", "Night-Hardened", "In Perilous and Deadly country the Gloom gathers a third slower."],
	"count": [5, "Hearth", "The Count's Lantern", "Every foe you put down mends a Wound. The fire remembers them, and gives something back."],
	"longnight": [5, "Road", "The Long Night's End", "A camp turns the night after five minutes of play, not ten: the dailies open sooner."],
	"seals": [5, "Rift", "Breaker of Seals", "Every seal you break clears the dark from you, mends you whole and leaves three ember shards. The Deeper Night closes them again."],
}

var _poll := 2.0
static var _slow_until := 0.0    ## Afterglow and the Spoils run on the save's played seconds: a pause or an open map does not spend them
var _spoils_until := 0.0
var _offer_cd := 20.0
var _hearth: Hearth
## Vows that were swapped out (30 Nov): an older save's choice is read as the vow that took its place.
const RENAMED := {"cartographer": "bounty", "keeper": "seals"}


static func _st() -> Dictionary:
	var d: Variant = Travel.story.get("vows", null)
	if not (d is Dictionary):
		d = {}
		Travel.story["vows"] = d
	for t: Variant in (d as Dictionary).keys():
		var v := String((d as Dictionary)[t])
		if RENAMED.has(v):
			(d as Dictionary)[t] = RENAMED[v]
	return d as Dictionary


static func chosen() -> Array[String]:
	var out: Array[String] = []
	for t: Variant in _st().values():
		out.append(String(t))
	return out


static func has(id: String) -> bool:
	return _st().values().has(id)


## What the vows leave of the Gloom's gather where `p` stands (1: no vow slows it). A share, for the Kindling to put under
## its own floor: taken off the bar as flat amounts, three of them together stopped it dead in Perilous country.
static func gather_mult(p: Player) -> float:
	var m := 1.0
	if Days.played() < _slow_until:
		m *= 2.0 / 3.0
	if p == null:
		return m
	if has("lantern") and (p.riding != null or Courier.active()):
		m *= 0.6
	if has("hardened") and Danger.band(p.global_position) >= 3:
		m *= 2.0 / 3.0
	return m


static func tier_for(level: int) -> int:
	var n := 0
	for i in TIERS.size():
		if level >= int(TIERS[i]):
			n = i + 1
	return n


## The tier index (0..5) a vow is waiting for, or -1.
static func pending() -> int:
	var reached := tier_for(Danger.player_level())
	for i in reached:
		if not _st().has(str(TIERS[i])):
			return i
	return -1


static func options(tier: int) -> Array[String]:
	var out: Array[String] = []
	for id: String in DEFS:
		if int((DEFS[id] as Array)[0]) == tier:
			out.append(id)
	return out


static func choose(tier: int, id: String) -> void:
	if tier < 0 or tier >= TIERS.size() or not DEFS.has(id) or int((DEFS[id] as Array)[0]) != tier or _st().has(str(TIERS[tier])):
		return
	_st()[str(TIERS[tier])] = id
	Events.toast.emit("A vow is sworn: %s." % String((DEFS[id] as Array)[2]))
	VowVoice.sworn(id)                                  # a bell, a held chord and one plain line
	Chronicle.write("vow:" + id, "level", "Sworn at level %d: %s." % [int(TIERS[tier]), String((DEFS[id] as Array)[2])])
	Travel.save_soon()


func _ready() -> void:
	_poll += TickPhase.first(self, 0.5)
	name = "Vows"
	_slow_until = 0.0
	add_to_group(&"vows")
	Events.enemy_killed.connect(_on_kill)
	Events.region_discovered.connect(func(_id: String, kind: String) -> void:
		if kind != "region":
			return
		if has("roads"):
			_memory(12, "discover"))
	Events.brazier_kindled.connect(func(_b: Node3D) -> void: banked())
	Events.fire_travelled.connect(func(_a: String, _b: String) -> void:
		if has("emberroad"):
			_clean.call_deferred())
	Events.boss_slain.connect(func(_id: String) -> void:
		_spoils_until = Days.played() + 180.0)
	Events.seal_broken.connect(func(_id: String) -> void:
		if has("seals"):
			Travel.give("ember_shard", 3, false)
			_clean.call_deferred())


## Called by the camp rite and by a lit fire.
func banked() -> void:
	if has("banked"):
		_slow_until = Days.played() + 90.0


func on_camp() -> void:
	banked()
	if has("lore"):
		var h := _find_hearth()
		if h != null:
			h.rest_here()


func _find_hearth() -> Hearth:
	if _hearth == null or not is_instance_valid(_hearth):
		_hearth = get_tree().get_first_node_in_group("hearth") as Hearth
	return _hearth


func _memory(n: int, why: String) -> void:
	var h := _find_hearth()
	if h != null:
		h.give_memory(n, why)


func _clean() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p != null:
		p.add_gloom(-p.gloom_max)
		p.mend(p.wounds_max)


func _on_kill(e: Node) -> void:
	if e != null and e.has_meta(&"summoned_by"):
		return                                          # a great one's called adds pay no vow, as they pay no loot
	var tree := get_tree()
	var n3 := e as Node3D
	var total := Tally.total()
	if has("tithe") and n3 != null:
		for b in tree.get_nodes_in_group(Groups.BRAZIER):
			var br := b as Brazier
			if br != null and br.lit and br.global_position.distance_to(n3.global_position) < 28.0:
				Travel.give("grave_ash", 1, false)
				break
	if has("coin") and total > 0 and total % 12 == 0:
		Travel.give("ember_shard", 1, false)
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player
	if p != null:
		if has("unburdened") and total > 0 and total % 25 == 0:
			p.mend(p.wounds_max)
		if has("count"):
			p.mend(1.0)
		if has("bounty") and e != null and (e.has_meta(&"elite_id") or e.has_meta(&"rare_id")):
			_clean.call_deferred()
	if has("spoils") and Days.played() < _spoils_until:
		_memory(3, "kill")


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = TickPhase.next(_poll, 0.5)
	var tree := get_tree()
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player
	_offer_cd -= 0.5
	var due := pending()
	if _offer_cd <= 0.0 and due > int(Travel.story.get("vow_offered", -1)) and p != null and not tree.paused \
			and FireRoad.blocked_reason(tree) == "" and not CampRite.running(tree):
		_offer_cd = 20.0                                   # (a refused open, a menu up: try again in a while)
		if offer(tree):
			Travel.story["vow_offered"] = due              # offered once; after this a camp offers it, or the Count says it waits


## Open the vow panel for the vow that waits. True when it opened (the panel pauses the night when it does).
static func offer(tree: SceneTree) -> bool:
	var panel := tree.get_first_node_in_group(&"vow_panel") as VowPanel
	if panel == null or pending() < 0 or tree.paused:
		return false
	panel.open_for(pending())
	return tree.paused
