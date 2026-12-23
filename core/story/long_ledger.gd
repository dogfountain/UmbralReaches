class_name LongLedger
extends Node
## The endgame after the Warden: the Long Ledger. Once the door is shut (the ending seen, or any Deeper Night rung), Hearthward posts
## three bounties each night (a fourth from the first ringing of the cracked bell), drawn from core/story/long_ledger_data.gd and
## seeded by the night's number, so a night's list is the same on every reload. A bounty is progress against what the Count already
## keeps: nothing is hooked, nothing is counted twice; its progress is the counter now less the counter when it was posted. A
## finished bounty pays at once (grave ash and ember shards, more with each Deeper Night and each rank) and earns marks; marks make
## ranks (ten, from Unlisted to The Last Lantern), a rank gained pays shards, writes the Chronicle and, at five of them, unlocks
## something the night cannot buy (UNLOCKS: three Path points that finish the tree, a fourth and a fifth charm cord; 30 Nov,
## SYS-2: the ranks were titles and shards, and the ash and shards had nothing left to buy). "Clean" bounties fail on a
## fall. The list renews when a camp turns the night. Every Deeper Night makes the ledger ask more (x 1 + 0.35 each) and pay more,
## which is the reason to ring the bell again. The Count's fourth page shows it (ui/tally_ledger.gd). Saved in Travel.story["ledger"].
## Cost: a two-second tick (TickPhase) that reads a few dictionary entries; with the door still open it returns on the first line.
## A child of the story director (class LongLedger).

const Data := preload("res://core/story/long_ledger_data.gd")
const Tally := preload("res://core/story/tally.gd")
const Chronicle := preload("res://core/story/chronicle.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const LedgerVoice := preload("res://core/story/ledger_voice.gd")
const Days := preload("res://core/story/days.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Acts := preload("res://core/story/acts.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")


## What a rank unlocks (rank index in Data.RANKS -> "path" a Path point, "cord" a charm cord). Written into the progression
## state as ledger_pts / ledger_cords (paths_db.gd earned(), upgrade_db.gd slots()), so the rest of the game reads them.
const UNLOCKS := {2: "path", 3: "cord", 5: "path", 7: "path", 9: "cord"}
const UNLOCK_LINES := {"path": "A step on the Paths comes back to you [%s].", "cord": "Nan knots you another cord for a charm."}
const CHECK_S := 2.0
var _t := CHECK_S


static func unlocked() -> bool:
	var fl: Variant = Travel.story.get("flags", null)
	if fl is Dictionary and (bool((fl as Dictionary).get("ending_seen", false)) or bool((fl as Dictionary).get("deeper", false))):
		return true
	return Tiers.ng_level() > 0


static func ng() -> int:
	return Tiers.ng_level()


static func st() -> Dictionary:
	var d: Variant = Travel.story.get("ledger", null)
	if not (d is Dictionary):
		d = {}
		Travel.story["ledger"] = d
	var s := d as Dictionary
	if not (s.get("list") is Array):
		s["list"] = []
	if not s.has("marks"):
		s["marks"] = 0
		s["night"] = -1
		s["done"] = 0
	return s


static func marks() -> int:
	return int(st().get("marks", 0))


static func rank() -> int:
	return Data.rank_of(marks())


static func rank_name() -> String:
	return String((Data.RANKS[rank()] as Array)[1])


## The progression state's share of the ranks reached (`r`): Path points and charm cords. Idempotent; an older save is
## brought up to its rank the first time the ledger checks.
static func sync_unlocks(r: int) -> void:
	var pts := 0
	var cords := 0
	for k: int in UNLOCKS:
		if r >= k:
			if String(UNLOCKS[k]) == "path":
				pts += 1
			else:
				cords += 1
	var ps := Travel.system_state("progression")
	ps["ledger_pts"] = pts
	ps["ledger_cords"] = cords


## What the Count keeps for a counter name.
static func counter(kind: String) -> int:
	var d := Tally.data()
	if kind == "kills" or kind == "clean":
		return int(d.get("total", 0))
	if kind.begins_with("kind:"):
		return int((d.get("kills", {}) as Dictionary).get(kind.substr(5), 0))
	match kind:
		"great":
			return int(d.get("great", 0))
		"camps":
			return int(d.get("camps", 0))
		"places":
			return int(d.get("places", 0))
		"runs":
			return int(d.get("runs", 0))
		"races":
			return int(d.get("races", 0))
		"wins":
			return int(d.get("race_wins", 0))
	return 0


static func progress(b: Dictionary) -> int:
	return maxi(0, counter(String(Data.POOL[String(b.t)][0])) - int(b.base))


static func text_of(b: Dictionary) -> String:
	var forms := String(Data.POOL[String(b.t)][2]).split("|")          # (one, and more than one)
	return (forms[0] if int(b.n) == 1 else forms[-1]).replace("{n}", str(int(b.n)))


## Can `n` more of a counter still be had tonight? The great ones fall once a cycle, and there are only so many places to find.
static func _left(kind: String, n: int) -> bool:
	match kind:
		"great":
			return Acts.BOSSES.keys().filter(func(id: String) -> bool: return not Travel.bosses_slain.has(id)).size() >= n
		"places":
			var map := (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"realm_discovery")
			if map == null:
				return true
			var sub: Dictionary = Travel.system_state("world_discovery").get("sub", {})
			var spots: Array = (map.call("spot_ids") as Array).filter(func(id: String) -> bool: return not sub.has(id))
			return spots.size() + RealmLayout.REGIONS.filter(func(r: Dictionary) -> bool: return not CodexStore.discovered(String(r.id))).size() >= n
	return true


## The ground for a bounty's n and purse: the Deeper Nights rung so far.
static func _target(tpl: Array) -> int:
	return maxi(1, roundi(float(tpl[1]) * Data.scale(ng())))


## Pick tonight's list: seeded by the night's number and the ringings, so a reload keeps it. Distinct counters where it can.
func post() -> void:
	var s := st()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ledger_%d_%d" % [Days.current(), ng()])
	var ids: Array = Data.POOL.keys()
	ids.sort()
	var pool: Array = []
	for id: String in ids:
		if int((Data.POOL[id] as Array)[4]) <= ng():
			pool.append(id)
	# a bounty of camps already begun goes on into the new night (each camp turns it, so two in one night could not be made)
	var list: Array = (s.list as Array).filter(func(b: Dictionary) -> bool:
		return int(b.s) == 0 and String(Data.POOL[String(b.t)][0]) == "camps" and progress(b) > 0)
	var used: Array = list.map(func(b: Dictionary) -> String: return String(b.t)) + (["camps"] if not list.is_empty() else [])
	var want := Data.POSTED + (1 if ng() > 0 else 0)
	var tries := 0
	while list.size() < want and tries < 60 and not pool.is_empty():
		tries += 1
		var id := String(pool[rng.randi() % pool.size()])
		var tpl: Array = Data.POOL[id]
		var key := String(tpl[0])
		if used.has(id) or (used.has(key) and tries < 40) or not _left(key, _target(tpl)):
			continue
		var hard := int(tpl[3]) == 1
		if list.size() == want - 1 and ng() > 0 and int(tpl[4]) == 0 and tries < 55:
			continue                                          # the last posting of a Deeper Night is a Deeper one
		used.append(id)                                   # (30 Nov: added before the check above, so a rejected one was lost)
		used.append(key)
		list.append({"t": id, "n": _target(tpl), "base": counter(key), "fb": int(Tally.data().get("falls", 0)), "s": 0, "hard": hard})
	s["list"] = list
	s["night"] = Days.current()
	Travel.save_soon()
	if not list.is_empty():
		Events.toast.emit("The Long Ledger is posted at the Keg: %d bounties for tonight." % list.size())
		if LedgerVoice.posted(self, list.size(), ng() if int(s.get("told", 0)) != ng() else 0):
			s["told"] = ng()                     # (what the cracked bell does to the numbers: said once a ringing)


func _ready() -> void:
	name = "LongLedger"
	add_to_group(&"long_ledger")
	_t = CHECK_S + TickPhase.first(self, CHECK_S)        # (30 Nov: a plain Timer, against the tick-phase rule)
	Events.boss_slain.connect(_on_great)         # (a method: a lambda that touches nothing of this node outlives it and counts again)


func _on_great(_id: String) -> void:
	var d := Tally.data()
	d["great"] = int(d.get("great", 0)) + 1


## What a finished bounty pays now: Vector2i(grave ash, ember shards).
static func reward(b: Dictionary) -> Vector2i:
	var hard := int(Data.POOL[String(b.t)][3]) == 1
	var mult := Data.scale(ng()) * (1.0 + 0.05 * float(rank()))
	return Vector2i(roundi((30.0 + (30.0 if hard else 0.0)) * mult), roundi((2.0 + (2.0 if hard else 0.0)) * mult))


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = TickPhase.next(_t, CHECK_S)
		_check()


func _check() -> void:
	if not unlocked():
		return
	var s := st()
	var ps := Travel.system_state("progression")
	if not ps.has("ledger_pts"):
		sync_unlocks(rank())
	# (what is done is paid before a new night's list takes the old one's place: a camp counts and turns the night in one stroke)
	var falls := int(Tally.data().get("falls", 0))
	for b: Dictionary in (s.list as Array):
		if int(b.s) != 0:
			continue
		if String(Data.POOL[String(b.t)][0]) == "clean" and falls > int(b.fb):
			b["s"] = 2
			Events.toast.emit("The ledger strikes a bounty: you fell.")
			continue
		if progress(b) >= int(b.n):
			_pay(b, s)
	if int(s.night) != Days.current() or (s.list as Array).is_empty():
		post()


func _pay(b: Dictionary, s: Dictionary) -> void:
	b["s"] = 1
	var tpl: Array = Data.POOL[String(b.t)]
	var hard := int(tpl[3]) == 1
	var rw := reward(b)
	var ash := rw.x
	var shard := rw.y
	Travel.give("grave_ash", ash, false)
	Travel.give("ember_shard", shard, false)
	var before := rank()
	s["marks"] = int(s.marks) + (2 if hard else 1)
	s["done"] = int(s.done) + 1
	Events.toast.emit("Ledger: %s  +%d grave ash, +%d ember shards, %d mark%s." % [text_of(b), ash, shard, 2 if hard else 1, "s" if hard else ""])
	LedgerVoice.paid(self, String(tpl[0]), hard)
	var tally := Tally.data()
	tally["ledger"] = int(s.done)
	if rank() > before:
		var r := rank()
		Travel.give("ember_shard", 5 * r, false)
		Events.toast.emit("Rank: %s. %s  +%d ember shards." % [rank_name(), String(Data.RANK_LINES[r]), 5 * r])
		Chronicle.write("ledger_rank:%d" % r, "road", "The Long Ledger named the wanderer %s." % rank_name())
		LedgerVoice.rank(self, r, String(Data.RANK_LINES[r]), ng())
		sync_unlocks(r)
		for k: int in UNLOCKS:
			if k > before and k <= r:
				Events.toast.emit(String(UNLOCK_LINES[UNLOCKS[k]]) % InputSetup.live_label("kindling", Settings.using_pad, "K") if String(UNLOCKS[k]) == "path" else String(UNLOCK_LINES[UNLOCKS[k]]))
		var k2 = get_tree().get_first_node_in_group("progression")      # the Kindling's numbers: a cord more (kindling.gd)
		if k2 != null:
			k2.refresh()
	Travel.save_soon()
