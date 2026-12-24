extends Node
## A whole playthrough on the real tables, with no world: what a night pays, what it buys, what level and gear stand at each
## great one's door, and what is left over. The Kindling, the Hearthfire, the gear runtime and the shops' rules are the game's own
## nodes; only the walking is made up (the shares of each country a style of play sees, and the minutes each thing takes).
##   godot --headless --path . res://tools/night_sim.tscn -- [--runs=40] [--style=wanderer] [--deeper=2]
## It saves nothing (Travel._busy).

const DB := preload("res://core/life/progression/upgrade_db.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const HearthDB := preload("res://core/life/progression/hearth_db.gd")
const LevelDB := preload("res://core/life/progression/level.gd")
const Kindling := preload("res://core/life/progression/kindling.gd")
const Hearth := preload("res://core/life/progression/hearth.gd")
const GearDB := preload("res://core/items/gear_db.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const GearRuntime := preload("res://core/items/gear_runtime.gd")
const LootDB := preload("res://core/items/loot_db.gd")
const Acts := preload("res://core/story/acts.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Elites := preload("res://core/life/encounters/elites.gd")
const Guardians := preload("res://core/life/encounters/guardians.gd")
const Rares := preload("res://core/enemy/rares.gd")
const Pages := preload("res://core/life/secrets/pages.gd")
const VState := preload("res://core/life/village/village_state.gd")
const Rewards := preload("res://core/items/rewards.gd")

const CHESTS := "res://tools/night_sim_chests.json"      ## [tier, loot, x, z] of the built world's chests (23 Dec)
## The stage a country is walked in, where Acts.ZONE_STAGE (the tasks' countries) does not name the region.
const REGION_STAGE := {"greyfell": 5, "lanternwood": 5, "kingsbarrows": 5, "reedmere": 5, "fallow": 5, "arches": 5, "southwood": 5,
	"bellfall": 6, "nave": 6, "cairns": 6, "fallmtn": 5, "drowned_tower": 4, "moonbridge": 3}
const SECRET_STAGE := {"pell": 1, "barrow": 2, "cist": 2, "crypt": 2, "oak": 2, "singing": 2, "breath": 2, "company": 2, "cairn": 2, "elite": 2,
	"deep_cells": 3, "deep_sexton": 3, "deep_hoard": 3, "ninth_rank": 3, "corvin_sluice": 3, "last_landing": 3, "oak_crown": 3,
	"cutters_nook": 4, "boathouse": 4, "salt_vault": 4, "well_listener": 4, "star_crater": 4,
	"aldith_walk": 5, "upward_falls": 5, "sky_chain": 6, "bells": 6, "spill": 6}
const FIRES := [0, 4, 6, 8, 6, 6, 3, 0]                   ## braziers a stage's countries hold (33)
const BOSS_AT := {2: "thornwarden", 3: "bone_abbot", 4: "r37_anchoress", 5: "r37_hierarch", 6: "ascended_warden"}

## A style: the share of each thing it does, how often it walks a camp, parcels a stage, the minutes it stands about.
const STYLES := {
	"straight": {"quest": 0.12, "chest": 0.12, "secret": 0.05, "camp": 0.6, "rare": 0.15, "elite": 0.1, "guard": 0.15, "place": 0.45, "fire": 0.7, "gather": 0.05, "event": 0.1},
	"wanderer": {"quest": 0.55, "chest": 0.45, "secret": 0.4, "camp": 1.2, "rare": 0.5, "elite": 0.5, "guard": 0.45, "place": 0.75, "fire": 0.9, "gather": 0.3, "event": 0.3},
	"completist": {"quest": 1.0, "chest": 1.0, "secret": 1.0, "camp": 1.6, "rare": 1.0, "elite": 1.0, "guard": 1.0, "place": 1.0, "fire": 1.0, "gather": 0.8, "event": 0.5},
	"hunter": {"quest": 0.25, "chest": 0.3, "secret": 0.15, "camp": 4.0, "rare": 1.0, "elite": 1.0, "guard": 1.0, "place": 0.75, "fire": 0.9, "gather": 0.1, "event": 0.6},
	"rider": {"quest": 0.2, "chest": 0.15, "secret": 0.05, "camp": 0.7, "rare": 0.2, "elite": 0.15, "guard": 0.15, "place": 0.7, "fire": 0.9, "gather": 0.1, "event": 0.1, "runs": 6},
}
## What a build buys, in order; then whatever is cheapest.
const BUILDS := {
	"bolt": ["bolt", "will", "oath1b", "bolt", "learn:tether", "quick", "core_lodestar", "oath2a", "bolt", "will", "cord", "quick"],
	"lance": ["lance", "will", "oath1b", "lance", "warmth", "oath2b", "core_cinder", "quick", "lance", "will", "cord"],
	"nova": ["nova", "warmth", "oath1a", "nova", "learn:tether", "learn:well", "count", "tether", "well", "core_prism", "nova", "oath3a", "cord"],
	"warden": ["ward", "warmth", "banked", "oath1a", "ward", "learn:familiar", "familiar", "bramble", "cord", "familiar", "ward", "warmth", "banked"],
}
const PATH_OF := {"bolt": ["rift", "road", "hearth"], "lance": ["rift", "hearth", "road"], "nova": ["rift", "hearth", "road"], "warden": ["hearth", "road", "rift"]}
## The lines each build wants on its gear (what the shards left over are reforged for).
const WANT := {"bolt": ["power", "lash_power", "wounds_add", "kill_relief", "cd", "step_cd", "mark_dmg"], "lance": ["power", "lance_charge", "lance_blast", "wounds_add", "gloom_add", "kill_relief", "cd"],
	"nova": ["power", "mark_dmg", "wounds_add", "kill_relief", "cd", "tether_reach", "well_life"], "warden": ["power", "ward_life", "shade_life", "wounds_add", "lit_mult", "cd", "gloom_add", "breath_add"]}
const MIN := {"quest": 6.0, "chest": 1.3, "secret": 5.0, "camp": 1.0, "rare": 2.0, "elite": 3.0, "guard": 3.0, "place": 0.7, "fire": 0.5, "gather": 0.25, "boss": 8.0, "event": 2.5, "run": 1.2}

var k: Node
var h: Node
var g: Node
var rng := RandomNumberGenerator.new()
var world := {}               ## stage -> {camps, chests, rares, elites, guards, quests, places, secrets}
var flow := {}                ## "ash:quest" -> n: what came from where, and what it went to
var mins := 0.0
var kills := 0
var picked := 0               ## pieces picked up / of them better than what was worn
var better := 0
var burnt := 0


func _ready() -> void:
	Travel._busy = true
	Acts.force = 1
	rng.seed = 5
	var a := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--"):
			a[s.trim_prefix("--").get_slice("=", 0)] = s.get_slice("=", 1)
	_census()
	if a.has("dump"):
		_dump(String(a.dump))
	var runs := int(a.get("runs", 24))
	var deeper := int(a.get("deeper", 0))
	for style: String in STYLES:
		if a.has("style") and a.style != style:
			continue
		var sum := {}
		var fl := {}
		var i := 0
		for r in runs:
			var build: String = BUILDS.keys()[i % BUILDS.size()]
			i += 1
			_fresh(r)
			_night(style, build, sum, deeper)
			for f: String in flow:
				fl[f] = float(fl.get(f, 0.0)) + float(flow[f]) / runs
			_clear()
		_print(style, sum, fl)
	print("NIGHT SIM done")
	get_tree().quit()


# --- the world's own tables, by stage -----------------------------------------------------------------

func _stage_of(at: Vector2) -> int:
	var id := Tiers.region_id(Vector3(at.x, 0.0, at.y))
	return int(REGION_STAGE.get(id, Acts.ZONE_STAGE.get(id, 3)))


## The stage a task can be taken up at: its country's, or later when its `avail` waits on a great one or another task.
func _opens(id: String, deep := 0) -> int:
	var out := 9
	for alt: String in String(Chains.QUESTS[id].get("avail", "")).split("|"):
		var at := 1
		for t: String in alt.split(","):
			var v := t.get_slice(":", 1)
			match t.get_slice(":", 0):
				"qd", "q", "qp":
					if deep < 12 and Chains.QUESTS.has(v):
						at = maxi(at, _opens(v, deep + 1))
				"boss":
					at = maxi(at, 1 + ([""] + Acts.BOSSES.keys()).find(v) + 1)
				"bosses":
					at = maxi(at, int(v) + 2)
				"stage":
					at = maxi(at, int(v))
				"flag":
					at = maxi(at, 7 if v.begins_with("ending") else 1)
		out = mini(out, at)
	return clampi(maxi(out, Acts.quest_stage(id)), 1, 7)


func _census() -> void:
	for s in range(1, 8):
		world[s] = {"camps": [], "chests": [], "rares": [], "elites": [], "guards": [], "quests": [], "secrets": [], "countries": 0}
	for c: Dictionary in EnemySpawner.standing():
		world[_stage_of(Vector2(c.at.x, c.at.z))].camps.append(c)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHESTS))
	for id: String in file:
		var c: Array = file[id]
		world[_stage_of(Vector2(c[2], c[3]))].chests.append(c)
	for id: String in Rares.RARES:
		world[_stage_of(Rares.RARES[id].spots[0])].rares.append(id)
	for id: String in Elites.ids(0):
		world[_stage_of(Elites.ELITES[id].haunt[0])].elites.append(id)
	for f: Dictionary in Guardians.FALLBACK:
		world[_stage_of(f.at)].guards.append(f)
	for id: String in Pages.REWARDS:
		world[int(SECRET_STAGE.get(id, 4))].secrets.append(id)
	for r: Dictionary in RealmLayout.REGIONS:
		world[int(REGION_STAGE.get(r.id, Acts.ZONE_STAGE.get(r.id, 3)))].countries += 1
	for id: String in Chains.QUESTS:
		if String(Chains.QUESTS[id].get("repeat", "")) == "daily":
			continue
		world[_opens(id)].quests.append(id)
	for s: int in world:
		var w: Dictionary = world[s]
		var ash := 0
		for id: String in w.quests:
			ash += int((Chains.QUESTS[id].get("reward", {}) as Dictionary).get("ash", 0))
		var foes := 0
		for c: Dictionary in w.camps:
			foes += (c.kinds as Array).size()
		print("STAGE %d  quests %d (table ash %d)  camps %d (%d foes)  chests %d  rares %d  elites %d  guards %d  secrets %d  countries %d" % [s, w.quests.size(), ash, w.camps.size(), foes,
			w.chests.size(), w.rares.size(), w.elites.size(), w.guards.size(), w.secrets.size(), w.countries])


# --- one night ----------------------------------------------------------------------------------------

func _fresh(seed_: int) -> void:
	rng.seed = 1000 + seed_
	Travel.systems = {}
	Travel.items = {}
	Travel.bosses_slain = {}
	Travel.seals_broken = {}
	Travel.story = {"flags": {"met_keep": true}}
	Travel.relics = {}
	flow = {}
	mins = 0.0
	kills = 0
	picked = 0
	better = 0
	burnt = 0
	k = Kindling.new()
	add_child(k)
	h = Hearth.new()
	add_child(h)
	g = GearRuntime.new()
	add_child(g)
	g.rng.seed = rng.randi()
	Travel.system_state("progression")["taught"] = ["lance", "ward", "step"]
	k.refresh()


func _clear() -> void:
	for n: Node in [k, h, g]:
		n.free()


func _night(style: String, build: String, sum: Dictionary, deeper: int) -> void:
	var st: Dictionary = STYLES[style]
	var fires := 0
	for s in range(1, 8):
		fires += _walk(s, st)
		VState.kindled_override = fires
		Travel.seals_broken[str(s)] = true
		_xp(LevelDB.xp_for("seal") if s < 7 else 0, "seal")
		_spend_all(build)
		if BOSS_AT.has(s):
			var boss: String = BOSS_AT[s]
			var short := maxi(0, _need_xp(int(Acts.BOSSES[boss].level)) - h.memory())
			_note(sum, "at %d %s" % [s, boss], short)
			while h.memory() < _need_xp(int(Acts.BOSSES[boss].level)):
				_camp(_any(world[s].camps), st)
				_spend_all(build)
			Travel.bosses_slain[boss] = true
			k._on_boss(boss)
			mins += MIN.boss
			_gain("grave_ash", ItemDB.ASH_PER_BOSS, "boss")
			Travel.give(String(ItemDB.BOSS_TROPHY.get(boss, "abbot_crown")), 1, false)
			if boss == "bone_abbot":
				Travel.give("bone_reliquary", 1, false)
			_xp(LevelDB.xp_for("boss"), "boss")
			for e: Dictionary in g.boss_loot(boss):
				_entry(e, "boss")
			_spend_all(build)
	_note(sum, "end of night one", 0)
	for n in deeper:
		_deeper(n + 1, st, build)
		_note(sum, "end of Deeper Night %d" % (n + 1), 0)


## A stage's countries walked once in this style. Returns the fires kindled.
func _walk(s: int, st: Dictionary) -> int:
	var w: Dictionary = world[s]
	for q: String in w.quests:
		if rng.randf() < float(st.quest) or q in Acts.UNWINDOWED or (q in Chains.BELLS and s <= 4):
			_quest(q, false)
	for c: Array in w.chests:
		if rng.randf() < float(st.chest):
			_chest(c)
	for id: String in w.secrets:
		if rng.randf() < float(st.secret):
			mins += MIN.secret
			for it: String in Pages.REWARDS[id]:
				_gain(it, int(Pages.REWARDS[id][it]), "secret")
	for c: Dictionary in w.camps:
		var v := float(st.camp)
		while rng.randf() < v:
			v -= 1.0
			_camp(c, st)
	for id: String in w.rares:
		if rng.randf() < float(st.rare):
			_rare(id)
	for id: String in w.elites:
		if rng.randf() < float(st.elite):
			_elite(id, 0)
	for gd: Dictionary in w.guards:
		if rng.randf() < float(st.guard):
			_guardian(gd, 0)
	for i in int(w.countries):
		if rng.randf() < float(st.place):
			mins += MIN.place
			_xp(LevelDB.xp_for("discover"), "place")
			for j in 2:
				_xp(LevelDB.xp_for("discover_spot"), "place")
	var fires := 0
	for i in int(FIRES[s]):
		if rng.randf() < float(st.fire):
			fires += 1
			mins += MIN.fire
			_xp(LevelDB.xp_for("kindle"), "fire")
	for i in int(24.0 * float(st.gather)):
		mins += MIN.gather
		_gain("ash_bloom" if rng.randf() < 0.57 else "grave_iron", 1 + int(rng.randf() < 0.5), "gather")
		_xp(LevelDB.xp_for("gather"), "gather")
	for i in roundi(6.0 * float(st.event)):
		mins += MIN.event
		_gain("grave_ash", 14, "event")
		_xp(LevelDB.xp_for("elite"), "event")
	for i in int(st.get("runs", 0)):
		_run(320.0 if i % 2 == 0 else 200.0)
	if s > 1:
		h.armed = true
		h.rest_here()
	return fires


func _deeper(n: int, st: Dictionary, build: String) -> void:
	Travel.system_state("encounters")["ng"] = n
	Travel.bosses_slain.clear()
	for boss: String in ["thornwarden", "bone_abbot", "r37_anchoress", "r37_hierarch", "ascended_warden"]:
		for i in 8:
			_camp(_any(world[rng.randi_range(2, 6)].camps), st)
		for id: String in Elites.ids(n):
			if rng.randf() < 0.2 * float(st.elite):
				_elite(id, n)
		for id: String in Rares.RARES:
			if rng.randf() < 0.1 * float(st.rare):
				_rare(id)
		for i in 2:
			_quest("daily", true)
		var rw := LongLedger.reward({"t": "k_big"})
		for i in 2:
			_gain("grave_ash", rw.x, "ledger")
			_gain("ember_shard", rw.y, "ledger")
		_gain("grave_ash", ItemDB.ASH_PER_BOSS, "boss")
		_xp(LevelDB.xp_for("boss"), "boss")
		Travel.bosses_slain[boss] = true
		for e: Dictionary in g.boss_loot(boss):
			_entry(e, "boss")
		mins += MIN.boss
		_spend_all(build)


# --- what each thing pays -------------------------------------------------------------------------------

func _xp(n: int, why: String) -> void:
	var before: int = h.memory()
	h.give_memory(n, why if why in LevelDB.RESTED_SOURCES else "sim")
	_f("xp:" + why, h.memory() - before)


func _gain(id: String, n: int, why: String) -> void:
	if n <= 0:
		return
	Travel.give(id, n, false)
	_f("%s:%s" % [{"grave_ash": "ash", "ember_shard": "shard", "relic_fragment": "frag"}.get(id, id), why], n)


func _f(key: String, n: int) -> void:
	flow[key] = int(flow.get(key, 0)) + n


func _entry(e: Dictionary, why: String) -> void:
	if String(e.kind) == "item":
		_gain(String(e.id), int(e.n), why)
	else:
		_piece(e.piece, why)


func _piece(p: Dictionary, why: String) -> void:
	if p.is_empty():
		return
	picked += 1
	_f("piece:" + why, 1)
	_f("piece:%s" % GearDB.rarity_name(int(p.rarity)), 1)
	var st := GearStats.state()
	var cur: Dictionary = GearStats.worn(st).get(String(p.slot), {})
	GearRuntime.store(p)
	if cur.is_empty():
		better += 1
	elif _worth(p) > _worth(cur):
		better += 1
		g.equip(int(p.uid))
	# the satchel is kept to what is worn, a legend, and the sets: the rest feeds the fire
	for q: Dictionary in (st.bag as Array).duplicate():
		if not (st.worn as Dictionary).values().has(int(q.uid)) and String(q.get("legend", "")) == "" and String(q.get("set", "")) == "":
			var v := GearDB.salvage_value(q)
			if g.salvage(int(q.uid)) == "":
				_f("shard:salvage", v)


## A piece as a player reads it: its item level less the raises, for a raise is bought again.
func _worth(p: Dictionary) -> int:
	return GearDB.item_level(p) - 1 * int(p.get("level", 0))


func _kill(src: String, tier := 0) -> void:             # (hearth.gd and rewards.gd on a kill)
	kills += 1
	_xp(LevelDB.xp_for(src, tier), src)
	_gain("grave_ash", ItemDB.ASH_PER_ELITE if src in ["elite", "umbral"] else ItemDB.ASH_PER_KILL + tier / Rewards.DEEP_PINCH, "kill")
	var every := int(DB.live.get("pinch_every", 0.0))
	if every > 0 and kills % every == 0:
		_gain("grave_ash", 1, "gleaned")


func _camp(c: Dictionary, _st: Dictionary) -> void:
	mins += MIN.camp
	var tier := Tiers.tier_at(c.at)
	for kind: Variant in c.kinds:
		var src := "tough" if tier > 0 else "kill"
		_kill(src, tier)
		_piece(g.roll_drop(src, tier), src)


func _any(a: Array) -> Dictionary:
	return a[rng.randi_range(0, a.size() - 1)]


func _chest(c: Array) -> void:
	mins += MIN.chest
	for id: String in c[1]:
		var n := int(c[1][id])
		_gain(id, ItemDB.scaled_ash(n, "chest") if id == "grave_ash" else n, "chest")
	var p: Dictionary = g.roll_chest(String(c[0]), "")
	if p.is_empty():
		return
	p.erase("_chest")
	_piece(p, "chest")
	var ex: Dictionary = LootDB.CHEST_EXTRA[String(c[0])]
	for id: String in ex:
		_gain(id, int(ex[id]), "chest")


func _rare(id: String) -> void:
	mins += MIN.rare
	var d: Dictionary = Rares.RARES[id]
	var seen: Dictionary = GearStats.state().get("rares", {})
	var again := seen.has(id)
	_kill("rare")
	var ash := ItemDB.scaled_ash(int(d.ash), "rare")
	_gain("grave_ash", maxi(1, ash / 2) if again else ash, "rare")
	for pair: Array in d.get("loot", []):
		if not (again and String(pair[0]) == "relic_fragment"):
			_gain(String(pair[0]), int(pair[1]), "rare")
	var at := get_tree().current_scene
	get_tree().current_scene = null                       # no scene to lay a bag in: the entries are what is wanted
	var out: Array = g.drop_rare(id, Vector3.ZERO)
	get_tree().current_scene = at
	for e: Dictionary in out:
		if String(e.kind) == "item":
			_f("%s:rare" % {"ember_shard": "shard", "relic_fragment": "frag"}.get(String(e.id), String(e.id)), int(e.n))
		else:
			picked += 1
			_f("piece:rare", 1)
			var w: Dictionary = GearStats.worn(GearStats.state()).get(String(e.piece.slot), {})
			if w.is_empty() or _worth(e.piece) > _worth(w):
				better += 1
				g.equip(int(e.piece.uid))


func _elite(id: String, ng: int) -> void:
	mins += MIN.elite
	var d: Dictionary = Elites.ELITES[id]
	_kill("umbral" if ng > 0 else "elite")
	_gain("grave_ash", int(d.ash) * (2 if ng > 0 else 1), "elite")
	if Travel.count(String(d.loot)) <= 0:
		Travel.give(String(d.loot), 1, false)
		_f("charm", 1)
	_piece(g.roll_drop("umbral" if ng > 0 else "elite"), "elite")
	_gain("ember_shard", 2, "elite")


func _guardian(gd: Dictionary, ng: int) -> void:
	mins += MIN.guard
	var d: Dictionary = Guardians.GUARDIANS.get(String(gd.id), {})
	_kill("tough")
	_gain("grave_ash", ItemDB.ASH_PER_ELITE - ItemDB.ASH_PER_KILL, "kill")
	_gain("grave_ash", int(d.get("ash", 12)) * (2 if ng > 0 else 1), "guard")
	_piece(g.roll_drop("tough"), "guard")
	for e: Variant in d.get("escort", []):
		_kill("tough")
		_piece(g.roll_drop("tough"), "tough")


func _quest(id: String, again: bool) -> void:
	mins += MIN.quest
	var qd: Dictionary = {"reward": {"ash": 40, "items": {"ember_shard": 1}}} if id == "daily" else Chains.QUESTS[id]
	var rw: Dictionary = qd.get("reward", {})
	var ash := int(rw.get("ash", 0))
	_xp(LevelDB.quest_xp(ash, again), "quest")
	_gain("grave_ash", ItemDB.scaled_ash(ceili(ash * 0.5) if again else ash, "quest"), "quest")
	var items: Dictionary = rw.get("items", {})
	for it: String in items:
		_gain(it, int(items[it]), "quest")
	var charm := String(rw.get("charm", ""))
	if charm != "" and Travel.count(charm) <= 0:
		Travel.give(charm, 1, false)
		_f("charm", 1)
	var opts: Array = qd.get("choose", [])
	if not opts.is_empty():
		var best := {}
		var gain := -99
		for o: Dictionary in opts:
			var p := GearDB.make(rng, o)
			var w: Dictionary = GearStats.worn(GearStats.state()).get(String(p.slot), {})
			var d := _worth(p) - (_worth(w) if not w.is_empty() else 0)
			if d > gain:
				gain = d
				best = p
		_piece(best, "quest")
	# the foes a task sends you to
	for stp: Dictionary in qd.get("steps", []):
		if String(stp.get("kind", "")) in ["slay", "collect", "kill"]:
			for i in mini(8, int(stp.get("n", 1))):
				_kill("tough")
				_piece(g.roll_drop("tough"), "tough")


func _run(dist: float) -> void:                       # a parcel at silver (courier.gd _deliver)
	mins += MIN.run
	var pay := Vector2i(roundi(dist * 0.02 * 1.25), roundi(dist / 200.0) + 1)
	_gain("grave_ash", pay.x, "run")
	_gain("ember_shard", pay.y, "run")


# --- what it buys ------------------------------------------------------------------------------------------

func _buy(id: String) -> bool:
	var had := Travel.count("grave_ash")
	var fr := Travel.count("relic_fragment")
	var why := ""
	if id.begins_with("oath"):
		why = k.swear(int(id.substr(4, 1)), id.substr(5, 1), true)
	elif id.begins_with("learn:"):
		why = k.learn(id.trim_prefix("learn:"), true)
	elif id.begins_with("core_"):
		why = k.forge(id, true)
	elif id == "hearth":
		why = h.raise(true)
	elif id.begins_with("work:"):
		why = h.buy_work(id.trim_prefix("work:"))
	elif id == "bells":
		why = h.hang_bells()
	else:
		why = k.buy(id, true)
	if why != "":
		return false
	_f("spent:" + ("hearth" if id == "hearth" or id.begins_with("work") or id == "bells" else "kindling"), had - Travel.count("grave_ash"))
	_f("frag spent", fr - Travel.count("relic_fragment"))
	return true


func _spend_all(build: String) -> void:
	# points on the Paths, the build's own first
	for path: String in PATH_OF[build]:
		for n: Dictionary in PathsDB.on_path(path):
			if not PathsDB.has(Travel.system_state("progression"), n.id):
				if h.take_path(n.id) != "":
					break
	# the hearth and the build's list in turn, then a raise of what is worn, then anything
	var plan: Array = BUILDS[build].duplicate()
	var seen := {}
	for id: String in plan:
		seen[id] = int(seen.get(id, 0)) + 1
		var r := DB.rank(k.state(), id)
		if r >= int(seen[id]):
			continue
		if id.begins_with("oath") and DB.oath(k.state(), int(id.substr(4, 1))) != "":
			continue
		if id.begins_with("learn:") and DB.knows(k.state(), id.trim_prefix("learn:")):
			continue
		if id.begins_with("core_") and (Travel.count(id) > 0 or not DB.core(id).has("forge")):
			continue
		if not _buy(id) and _affordable_later(id):
			break
	_buy("hearth")
	var go := true
	while go:
		go = false
		for w: Dictionary in HearthDB.WORKS:
			go = _buy("work:" + String(w.id)) or go
		go = _raise_gear() or go
		var ids: Array = []
		for e: Dictionary in DB.EMBERS + DB.SPELLS + DB.RITES:
			ids.append(String(e.id))
		ids.sort_custom(func(a: String, b: String) -> bool: return int(DB.next_of(k.state(), a).get("cost", 9999)) < int(DB.next_of(k.state(), b).get("cost", 9999)))
		for id: String in ids:
			if _buy(id):
				go = true
				break
		for t in [1, 2, 3]:
			if DB.oath(k.state(), t) == "":
				go = _buy("oath%da" % t) or go
		for id: String in ["learn:tether", "learn:well", "learn:familiar", "core_prism", "core_lodestar", "hearth", "bells"]:
			go = _buy(id) or go
	_reforge(build)


## True when only the ash (not a great one or a trophy) stands between the wanderer and `id`: worth saving for.
func _affordable_later(id: String) -> bool:
	if id.begins_with("oath"):
		return DB.felled(k.state()).size() >= int(DB.oath_tier(int(id.substr(4, 1))).gate)
	if id.begins_with("learn:"):
		return DB.felled(k.state()).size() >= int((DB.spell(id.trim_prefix("learn:")).learn as Dictionary).get("gate", 9))
	if id.begins_with("core_"):
		return Travel.count("relic_fragment") >= 2
	var nx := DB.next_of(k.state(), id)
	return not nx.is_empty() and DB.felled(k.state()).size() >= int(nx.get("gate", 0)) and Travel.count("relic_fragment") >= int(nx.get("frag", 0)) \
			and (not nx.has("needs") or Travel.count(String(nx.needs)) > 0) and (not DB.TAUGHT_LATER.has(id) or DB.knows(k.state(), id))


func _raise_gear() -> bool:
	var best := {}
	var cost := 1 << 20
	for p: Dictionary in GearStats.worn(GearStats.state()).values():
		var c := GearDB.upgrade_cost(p)
		if not c.is_empty() and int(c.ash) < cost and g.why_not_upgrade(int(p.uid), true) == "":
			cost = int(c.ash)
			best = p
	if best.is_empty():
		return false
	var c2 := GearDB.upgrade_cost(best)
	g.upgrade(int(best.uid), true)
	_f("spent:gear", int(c2.ash))
	_f("shard spent", int(c2.shards))
	return true


## The shards left over: a line the build has no use for, or a poor roll, is reforged while a raise's worth stays in hand.
func _reforge(build: String) -> void:
	for p: Dictionary in GearStats.worn(GearStats.state()).values():
		if String(p.get("named", "")) != "":
			continue
		for i in (p.aff as Array).size():
			while (not String(p.aff[i][0]) in WANT[build] or GearDB.affix_tier(p.aff[i]) < 4) and Travel.count("ember_shard") >= 40 + int(GearDB.reforge_cost(p).shards):
				var had := Travel.count("ember_shard")
				if g.reforge(int(p.uid), i, true) != "":
					return
				_f("shard reforged", had - Travel.count("ember_shard"))
				_f("frag spent", int(GearDB.reforge_cost(p).frag))
				_f("reforges", 1)


# --- the report --------------------------------------------------------------------------------------------

func _need_xp(level: int) -> int:
	var n := 0
	for i in level:
		n += PathsDB.need(i)
	return n


func _note(sum: Dictionary, at: String, short: int) -> void:
	var m := DB.live
	var row := {"n": 1, "hours": mins / 60.0, "level": h.level().level, "ilvl": Acts.gear(), "ash": Travel.count("grave_ash"), "shard": Travel.count("ember_shard"), "frag": Travel.count("relic_fragment"),
		"iron": Travel.count("grave_iron"), "bloom": Travel.count("ash_bloom"), "kills": kills, "power": float(m.power), "cd": float(m.cd), "wounds": 120.0 + float(m.wounds_add), "raw_gloom": float(m.gloom_add_raw), "short": short,
		"pieces": picked, "better": better, "points": h.free_points(), "bought": 100.0 * float(int(flow.get("spent:kindling", 0)) + int(flow.get("spent:hearth", 0))) / _all_cost()}
	if not sum.has(at):
		sum[at] = {}
	for key: String in row:
		sum[at][key] = float(sum[at].get(key, 0.0)) + float(row[key])


## Every one-time thing ash buys: the Kindling's list, the Hearthfire and its works.
func _all_cost() -> float:
	var n := 0
	for e: Dictionary in DB.EMBERS:
		for c: int in e.cost:
			n += c
	for sp: Dictionary in DB.SPELLS:
		n += int(DB.SPELL_COST[0]) + int(DB.SPELL_COST[1]) + int(DB.SPELL_COST[2]) + int((sp.get("learn", {}) as Dictionary).get("cost", 0))
	for o: Dictionary in DB.OATHS:
		n += int(o.cost)
	for r: Dictionary in DB.RITES:
		n += int(r.cost)
	for c: Dictionary in DB.CORES:
		n += int((c.get("forge", {}) as Dictionary).get("ash", 0))
	for t: Dictionary in HearthDB.TIERS:
		n += int(t.get("ash", 0))
	for w: Dictionary in HearthDB.WORKS:
		n += int(w.price)
	return float(n + Hearth.BELLS_PRICE)


func _print(style: String, sum: Dictionary, fl: Dictionary) -> void:
	const COLS := ["hours", "level", "ilvl", "short", "bought", "ash", "shard", "frag", "iron", "bloom", "kills", "power", "cd", "wounds", "raw_gloom", "pieces", "better", "points"]
	print("\n== %s ==" % style.to_upper())
	var head := "%-24s" % ""
	for c: String in COLS:
		head += "%8s" % c.left(7)
	print(head)
	for at: String in sum:
		var r: Dictionary = sum[at]
		var line := "%-24s" % at
		for c: String in COLS:
			var v := float(r[c]) / float(r.n)
			line += ("%8.2f" if c in ["power", "cd"] else "%8.1f" if c in ["hours", "level", "ilvl", "points"] else "%8.0f") % v
		print(line)
	var by := {}
	for f: String in fl:
		var top := f.get_slice(":", 0)
		by[top] = (by.get(top, []) as Array) + ["%s %.0f" % [f.get_slice(":", 1) if f.contains(":") else "", float(fl[f])]]
	for top: String in ["xp", "ash", "spent", "shard", "shard spent", "shard reforged", "reforges", "frag", "frag spent", "grave_iron", "ash_bloom", "piece"]:
		if by.has(top):
			print("   %-14s %s" % [top, ", ".join(PackedStringArray(by[top]))])


func _dump(path: String) -> void:
	var out := {"stages": {}, "quests": {}, "camps": [], "guardians": Guardians.GUARDIANS, "rares": Rares.RARES, "elites": Elites.ELITES}
	for s: int in world:
		out.stages[s] = world[s]
	for s: int in world:
		for c: Dictionary in world[s].camps:
			var at: Vector3 = c.at
			out.camps.append({"stage": s, "region": Tiers.region_id(at), "base": Tiers.base_at(at), "step": Tiers.step_at(at), "kinds": c.kinds, "seal": c.get("seal", ""), "x": at.x, "z": at.z})
	for id: String in Chains.QUESTS:
		var q: Dictionary = Chains.QUESTS[id]
		var slay := 0
		for stp: Dictionary in q.get("steps", []):
			if String(stp.get("kind", "")) in ["slay", "collect", "kill"]:
				slay += int(stp.get("n", 1))
		out.quests[id] = {"stage": Acts.quest_stage(id), "zone": q.get("zone", ""), "reward": q.get("reward", {}), "choose": q.get("choose", []), "repeat": q.get("repeat", ""), "slay": slay, "steps": (q.get("steps", []) as Array).size(), "giver": q.get("giver", ""), "main": id in Acts.UNWINDOWED or id in Chains.BELLS}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("DUMPED ", path)
