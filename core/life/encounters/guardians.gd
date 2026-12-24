extends Node
## Encounters: GUARDIANS -- the mini-bosses that hold points of interest (r31, docs/enshrouded/
## enemies.md). Where Enshrouded sets a brute or a queen over each well and root, the Reaches set
## a guardian over a nest, a barrow, a shrine: a named, bigger, harder one of the night's own kinds
## with an escort, a name bar, a turn at half health (it enrages and calls help), and a payment
## of grave ash when it falls. A felled guardian stays down until the Deeper Night.
##
## API for the WORLD (points of interest):
##   - put any Node3D in the group &"guardian_site" (Guardians.GROUP) where a guardian should stand;
##     optional metas: "guardian" (an id from GUARDIANS; default: picked by the site's region) and
##     "site_key" (a stable save key; default: the position, snapped to a metre). Sites are read
##     on every tick, so a site added after the world is built still gets its guardian.
##   - or call Guardians.add_site(at, id, key) (static) before or after the director is up.
## FALLBACK sites below hold the night until the world names its own (one is skipped when any
## other site is within 45 m of it).
## The director owns this node (director.gd adds it as "Guardians" and asks it for the name bar).
## Load by path (no class_name).

const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const Staging := preload("res://core/life/encounters/staging.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const ESCORT_GROUND := {"ways": false}             ## an escort stands on its guardian's floor (a place's ground may hold a way)
const GROUP := &"guardian_site"
const NEAR := 55.0                 ## the guardian rises when you come this close to its site
const FAR := 95.0                  ## ...and goes back to it, healed, past this
const ESCORT_R := 3.2
const BAR_R := 22.0

## id -> {title, script (own kind) or base (a kind made champion), scale, hp, escort, ash, regions,
##        enrage_call (kind it calls at half health), trait (its own move: Trait below)}
const GUARDIANS := {
	"brood_mother": {"title": "The Brood-Mother", "script": "res://core/enemy/brood_mother.gd", "hp": 44,
		"escort": ["mite", "mite", "mite"], "ash": 14, "regions": ["thornwood", "glade", "fen", "crags", "orchard"]},
	"tithe_knight": {"trait": "frenzy", "title": "The Tithe-Knight", "base": "bulwark", "scale": 1.45, "hp": 34,
		"escort": ["chanter", "wretch", "tollman"], "ash": 16, "regions": ["road", "chapel", "rift", "summit", "hearth"], "enrage_call": "wretch"},
	"sexton": {"trait": "graves", "title": "The Sexton of the Barrows", "base": "ossuant", "scale": 1.4, "hp": 30,
		"escort": ["quiller", "quiller"], "ash": 16, "regions": ["barrows", "fen", "ossuary"], "enrage_call": "ossuant"},
	"pale_stalker": {"trait": "blink", "title": "The Pale Stalker", "base": "gaunt", "scale": 1.35, "hp": 18,
		"escort": ["gaunt", "gaunt"], "ash": 14, "regions": ["henge", "thornwood", "crags", "moor", "holds"], "enrage_call": "gaunt"},
	# r34: the new ground's own (a champion of the region's roster, its regional look via "variant")
	"stonewright": {"trait": "quake", "title": "The Stonewright", "base": "husk", "variant": "stonebound", "scale": 1.5, "hp": 40,
		"escort": ["leaper", "leaper"], "ash": 18, "regions": ["quarry"], "enrage_call": "leaper"},
	"bell_founder": {"trait": "ember", "title": "The Bell-Founder", "base": "bulwark", "scale": 1.5, "hp": 42,
		"escort": ["cinder", "cinder"], "ash": 18, "regions": ["foundry"], "enrage_call": "cinder"},
	"vigil_keeper": {"trait": "vigil", "title": "The Vigil-Keeper", "base": "chanter", "scale": 1.45, "hp": 30,
		"escort": ["pilgrim", "pilgrim", "pilgrim"], "ash": 16, "regions": ["necropolis"], "enrage_call": "pilgrim"},
	"drowned_deacon": {"trait": "pull", "title": "The Drowned Deacon", "base": "husk", "variant": "drowned", "scale": 1.45, "hp": 36,
		"escort": ["spitter", "spitter"], "ash": 16, "regions": ["mere"], "enrage_call": "wretch"},
	"ash_sow": {"trait": "rot", "title": "The Ash-Sow", "base": "burrower", "scale": 1.5, "hp": 36,
		"escort": ["burrower", "mite", "mite"], "ash": 16, "regions": ["orchard"], "enrage_call": "mite"},
	"sedge_mother": {"trait": "volley", "title": "The Sedge-Mother", "base": "spitter", "scale": 1.45, "hp": 22,
		"escort": ["wretch", "wretch"], "ash": 16, "regions": ["mere"], "enrage_call": "spitter"},
	# --- the Far Reaches (enemies pass): a champion of each region's roster on its landmark, a step past the
	# Marches' (more health and ash: the outer ring is the curve's next step)
	"castellan": {"trait": "quake", "title": "The Castellan of the Broken Keep", "base": "bulwark", "variant": "stonebound", "scale": 1.6, "hp": 48,
		"escort": ["chanter", "husk", "husk"], "ash": 22, "regions": ["greyfell"], "enrage_call": "husk"},
	"cap_mother": {"trait": "rot", "title": "The Cap-Mother", "script": "res://core/enemy/brood_mother.gd", "hp": 52,
		"escort": ["mite", "mite", "crawler"], "ash": 20, "regions": ["lanternwood"]},
	"barrow_king": {"trait": "graves", "title": "The Barrow-King", "base": "ossuant", "scale": 1.6, "hp": 42,
		"escort": ["ossuant", "quiller", "chanter"], "ash": 20, "regions": ["kingsbarrows"], "enrage_call": "ossuant"},
	"reed_reeve": {"trait": "pull", "title": "The Reed-Reeve", "base": "husk", "variant": "drowned", "scale": 1.5, "hp": 42,
		"escort": ["spitter", "spitter", "wretch"], "ash": 20, "regions": ["reedmere"], "enrage_call": "wretch"},
	"scarecrow": {"trait": "blink", "title": "The Scarecrow of Fallowmere", "base": "gaunt", "scale": 1.45, "hp": 26,
		"escort": ["wretch", "wretch", "crawler"], "ash": 18, "regions": ["fallow"], "enrage_call": "crawler"},
	"water_bailiff": {"trait": "frenzy", "title": "The Water-Bailiff", "base": "bulwark", "scale": 1.55, "hp": 46,
		"escort": ["quiller", "husk"], "ash": 20, "regions": ["arches"], "enrage_call": "husk"},
	"hollow_witch": {"trait": "rot", "title": "The Hollow-Witch", "base": "chanter", "scale": 1.5, "hp": 36,
		"escort": ["spitter", "gaunt", "crawler"], "ash": 20, "regions": ["southwood"], "enrage_call": "crawler"},
	"eighth_ringer": {"trait": "bellow", "title": "The Eighth Ringer", "base": "tollman", "scale": 1.6, "hp": 44,
		"escort": ["cinder", "bulwark"], "ash": 22, "regions": ["bellfall"], "enrage_call": "cinder"},
	"precentor": {"trait": "vigil", "title": "The Drowned Precentor", "base": "ossuant", "variant": "drowned", "scale": 1.5, "hp": 40,
		"escort": ["chanter", "pilgrim", "pilgrim"], "ash": 20, "regions": ["nave"], "enrage_call": "pilgrim"},
	"cairn_warden": {"trait": "graves", "title": "The Cairn-Warden", "base": "chanter", "scale": 1.5, "hp": 38,
		"escort": ["pilgrim", "pilgrim", "gaunt"], "ash": 22, "regions": ["cairns"], "enrage_call": "pilgrim"},
}
## r34: no guardian holds a place here (the Rooted Holds' clearing is safe-ish; a site there is left
## empty, and the director spawns nothing in it either).
const NO_GUARDIAN := ["holds", "lastlight"]

## Until the world places its own: a nest in the deep Thornwood, a barrow-keeper on the Barrow
## Field's far side, a knight on the west of the Pilgrims' Road, a stalker on the Crowns.
const FALLBACK := [
	{"at": Vector2(-45.0, -115.5), "id": "brood_mother", "key": "fb_thornwood_nest"},     # (18 Nov: off the henge's 1.6x floor)
	{"at": Vector2(131.0, -91.5), "id": "sexton", "key": "fb_barrow_keeper"},
	{"at": Vector2(-116.0, 83.5), "id": "tithe_knight", "key": "fb_west_road"},
	{"at": Vector2(-105.0, -193.5), "id": "pale_stalker", "key": "fb_crowns"},
	# r34: one for each new region (skipped where the places pass set a site within 45 m)
	{"at": Vector2(-191.5, -172.5), "id": "stonewright", "key": "fb_quarry_floor", "r34": true},
	{"at": Vector2(198.0, -151.5), "id": "bell_founder", "key": "fb_casting_pits", "r34": true},
	{"at": Vector2(211.0, -58.5), "id": "pale_stalker", "key": "fb_moor_tor", "r34": true},
	{"at": Vector2(-133.0, 168.5), "id": "ash_sow", "key": "fb_orchard_heart", "r34": true},
	{"at": Vector2(-37.0, 201.0), "id": "vigil_keeper", "key": "fb_mausoleum", "r34": true},
	{"at": Vector2(194.0, 167.5), "id": "drowned_deacon", "key": "fb_mere_landing", "r34": true},
	# --- the Far Reaches (enemies pass): on each region's landmark (RealmReaches.SLOTS' places), skipped when its
	# place builder sets its own site within 45 m (a group site with no "guardian" meta picks the region's own)
	{"at": Vector2(-438.0, -145.5), "id": "castellan", "key": "fb_broken_keep", "r34": true},
	{"at": Vector2(-495.0, -28.5), "id": "cap_mother", "key": "fb_ring_of_caps", "r34": true},
	{"at": Vector2(-510.5, 211.5), "id": "barrow_king", "key": "fb_kings_barrow", "r34": true},
	{"at": Vector2(-500.0, 518.5), "id": "reed_reeve", "key": "fb_heron_stones", "r34": true},      # (15 Dec: 3 m north, onto the nav mesh: the scanned stones carve wider)
	{"at": Vector2(-178.0, 511.5), "id": "scarecrow", "key": "fb_scarecrow_field", "r34": true},
	{"at": Vector2(-86.0, 505.5), "id": "water_bailiff", "key": "fb_castellum", "r34": true},
	{"at": Vector2(335.0, 520.5), "id": "hollow_witch", "key": "fb_witchs_hollow", "r34": true},
	{"at": Vector2(505.25, 111.25), "id": "eighth_ringer", "key": "fb_fallen_bell", "r34": true},
	{"at": Vector2(445.0, 177.0), "id": "precentor", "key": "fb_drowned_nave", "r34": true},      # between the fire on the north shore and the nave's door, 25 m off the fire
	{"at": Vector2(485.5, 465.5), "id": "cairn_warden", "key": "fb_cairn_tower", "r34": true},
]

## A kind that holds two places is two foes: the second has a name of its own (site key -> title).
const NAMES := {
	"poi_belfry_fen": "The Sexton of the Fen", "poi_orchard_ring": "The Cinder Brood-Mother", "poi_moor_foot": "The Moor Stalker",
	"fb_thornwood_nest": "The Briar Brood-Mother", "fb_west_road": "The Knight of the West Road",
}

static var _extra: Array[Dictionary] = []

var director: Node                 ## the encounters director (spot_ok, _search, hud, state)
var sites: Array[Dictionary] = []  ## {at: Vector3, id, key, from: "group"|"api"|"fallback"}
var nodes: Dictionary = {}         ## key -> Enemy (the guardian)
var escorts: Dictionary = {}       ## key -> Array[Enemy]
var _fallback_done := false
var staging: Staging               ## builds guardians, escorts, elites and rares ahead, unseen (staging.gd)
var _filling := {}                 ## key -> its escort array while the rest of it is being built (_escort_later)
var _site_n := -1                  ## the group's size and the API's at the last refresh (a refresh is a walk of both)
var _extra_n := -1


## Register a site by code (the world's builders may call this any time).
static func add_site(at: Vector3, id := "", key := "") -> void:
	for s: Dictionary in _extra:
		if (s.at as Vector3).distance_to(at) < 1.0:
			return
	_extra.append({"at": at, "id": id, "key": key})


static func reset_sites() -> void:
	_extra.clear()


func _ready() -> void:
	name = "Guardians"
	if not Events.enemy_killed.is_connected(_on_killed):
		Events.enemy_killed.connect(_on_killed)
	staging = Staging.new()
	staging.guardians = self
	staging.director = director
	add_child(staging)


func _state() -> Dictionary:
	var st: Variant = director.get("state") if director else null
	if st is Dictionary:
		if not ((st as Dictionary).get("slain") is Dictionary):
			(st as Dictionary)["slain"] = {}
		return st
	return {"slain": {}}


func slain(key: String) -> bool:
	return (_state().slain as Dictionary).has("g:" + key)


static func pick_id(at: Vector3, key: String, taken: Array = []) -> String:
	var region := Tiers.region_id(at)
	var fits: Array[String] = []
	for id: String in GUARDIANS:
		if region in (GUARDIANS[id].regions as Array):
			fits.append(id)
	if fits.is_empty():
		return "tithe_knight"
	# r34: a region's own first (a new region's champion before an old kind that also roams there),
	# and a second site in the same region draws a different one while one is left
	var own: Array[String] = []
	for id in fits:
		if (GUARDIANS[id].regions as Array).size() == 1 and not (id in taken):
			own.append(id)
	if not own.is_empty():
		return own[absi(hash(key)) % own.size()]
	var free: Array[String] = []
	for id in fits:
		if not (id in taken):
			free.append(id)
	if not free.is_empty():
		return free[absi(hash(key)) % free.size()]
	return fits[absi(hash(key)) % fits.size()]


## Gather every site: the group, the API, then the fallbacks (once, on clear ground, if nothing
## else is near them).
func refresh_sites() -> void:
	var n_group := get_tree().get_node_count_in_group(GROUP)
	if _fallback_done and n_group == _site_n and _extra.size() == _extra_n:
		return                                         # nothing new: the tick's refresh walked every site 4 times a second
	_site_n = n_group
	_extra_n = _extra.size()
	var have := {}
	for s: Dictionary in sites:
		have[s.key] = true
	var add := func(at: Vector3, id: String, key: String, from: String) -> void:
		if key == "":
			key = "%d_%d_%d" % [roundi(at.x), roundi(at.y), roundi(at.z)]
		if have.has(key):
			return
		if Tiers.region_id(at) in NO_GUARDIAN or SpawnRules.safe_at(Vector2(at.x, at.z)) != "":
			return                                     # a town or the Holds: no fighting floor of ours
		if id == "" or not GUARDIANS.has(id):
			var taken: Array = []
			var reg := Tiers.region_id(at)
			for s2: Dictionary in sites:
				if Tiers.region_id(s2.at) == reg:
					taken.append(String(s2.id))
			id = pick_id(at, key, taken)
		have[key] = true
		sites.append({"at": at, "id": id, "key": key, "from": from})
	for n in get_tree().get_nodes_in_group(GROUP):
		if n is Node3D and (n as Node3D).is_inside_tree():
			var g := n as Node3D
			add.call(g.global_position, String(g.get_meta("guardian", "")), String(g.get_meta("site_key", "")), "group")
	for s: Dictionary in _extra:
		add.call(s.at, String(s.id), String(s.key), "api")
	if _fallback_done or director == null:
		return
	_fallback_done = true
	for f: Dictionary in FALLBACK:
		var c: Vector2 = f.at
		var crowded := false
		var reg := Tiers.region_id(Vector3(c.x, 0.0, c.y))
		for s: Dictionary in sites:
			var dd := Vector2((s.at as Vector3).x - c.x, (s.at as Vector3).z - c.y).length()
			# r34: for a new region's fallback, a site nearby whose guardian is not this region's own does
			# not stand in for it (the Charcoal Hollow's Brood-Mother sits by the quarry since the henge moved)
			if dd < 45.0 and (not f.get("r34", false) or reg in (GUARDIANS[s.id].regions as Array)):
				crowded = true
		if crowded:
			continue
		var g: Vector3 = director.call("_search", c, 18.0, false)
		if g == Vector3.INF:
			push_warning("Guardians: no clear ground for fallback site %s" % f.key)
			PlacementLog.skip("guardians", String(f.key), Vector3(c.x, 0, c.y), "no clear ground for fallback site")
			continue
		add.call(g, String(f.id), String(f.key), "fallback")


## Builds at most one guardian a tick, and none when `may_build` is false (the director's tick built one already): two
## or three built in one frame after a teleport or a respawn were the encounters' 10-27 ms frames. Returns whether it built.
## Every guardian is built ahead, asleep (staging.gd): within NEAR one rises (it was built there before); a missing one
## (felled groups excepted) is built again asleep once the wanderer is well out of reach.
func tick(pos: Vector3, may_build := true) -> bool:
	refresh_sites()
	_one_fight(pos)
	var built := false
	var busy := bool(director.call("_busy_fight"))
	for s: Dictionary in sites:
		var key: String = s.key
		var at: Vector3 = s.at
		var e: Enemy = nodes.get(key) as Enemy if is_instance_valid(nodes.get(key)) else null
		var d := pos.distance_to(at)
		if e == null:
			nodes.erase(key)
			if may_build and not built and not slain(key) and d < NEAR and not busy and not LightGrid.is_lit(at):
				spawn(s, true)                           # (the builder had not built it ahead: staging.gd)
				built = true
			continue
		var group: Array = [e]
		group.append_array(escorts.get(key, []))
		if Staging.waits_group(group, d < NEAR and not busy and not LightGrid.is_lit(at)):
			continue
		if escort_missing(key) and not _filling.has(key):           # risen before the builder stood its whole escort: the rest now
			_escort_later(key, at, Tiers.tier_at(at), GUARDIANS[String(s.id)].get("escort", []), escorts[key], (escorts[key] as Array).size())
		var de := pos.distance_to(e.global_position)
		if d > FAR and de > FAR and not group.any(func(m: Variant) -> bool:
				return is_instance_valid(m) and Staging.finishing(m as Enemy, pos.distance_to((m as Enemy).global_position))):
			if not Staging.stand_down(group):
				_dismiss(key)
			continue
		for m: Variant in group:
			if is_instance_valid(m) and (m as Enemy).is_alive():
				Staging.tend(m as Enemy, pos.distance_to((m as Enemy).global_position))
		if e.is_alive():
			if not bool(e.get_meta(&"guardian_enraged", false)) and e.hp <= float(e.max_hp) * 0.5:
				enrage(e)
	return built


## One named fight at a time: the bells' keepers and the other rares walk the guardians' own floors (the moor's tor, the quarry, the
## orchard), and two of them with an escort came at once. While one fights the wanderer, the others about it that are not in it keep to
## their posts, until he strikes them or the fight has been over for a breath.
const FIGHT_R := 40.0
const BREATH := 24                 ## ticks (6 s)
const BACK := &"stood_back"        ## meta: the chase_range a foe standing back had
var _calm := BREATH

func _one_fight(pos: Vector3) -> void:
	var groups: Array[Array] = []
	for key: String in nodes:
		groups.append([nodes[key]] + (escorts.get(key, []) as Array))
	for e: Variant in (director.elite_nodes as Dictionary).values() + _rares():
		groups.append([e])
	var fighting := -1
	for i in groups.size():
		groups[i] = groups[i].filter(func(m: Variant) -> bool: return is_instance_valid(m) and (m as Enemy).is_alive() and not Staging.waiting(m as Enemy))
		if fighting < 0 and groups[i].any(func(m: Enemy) -> bool: return m._state != Enemy.IDLE and m.global_position.distance_to(pos) < FIGHT_R):
			fighting = i
	_calm = 0 if fighting >= 0 else _calm + 1
	for i in groups.size():
		var idle: bool = groups[i].all(func(m: Enemy) -> bool: return Staging.untouched(m))
		for m: Enemy in groups[i]:
			if m.has_meta(BACK):
				if not idle or _calm >= BREATH:
					m.chase_range = float(m.get_meta(BACK))
					m.remove_meta(BACK)
			elif idle and fighting >= 0 and m.global_position.distance_to(pos) < FIGHT_R:
				m.set_meta(BACK, m.chase_range)
				m.chase_range = 0.0


func _rares() -> Array:
	var sp: Variant = director.spawner
	return (sp.rares.nodes as Dictionary).values() if is_instance_valid(sp) and is_instance_valid(sp.rares) else []


## Is this site's guardian up, or waiting to rise? (its escort is its own to keep: director.gd _left_behind)
func stands(key: String) -> bool:
	return is_instance_valid(nodes.get(key)) and (nodes[key] as Enemy).is_alive()


## The guardian nearest the wanderer worth a name bar (fighting, or hurt), or null.
func shown(pos: Vector3) -> Enemy:
	var best: Enemy = null
	var bd := BAR_R
	for key: String in nodes:
		var e := nodes[key] as Enemy if is_instance_valid(nodes[key]) else null
		if e == null or not e.is_alive():
			continue
		var d := pos.distance_to(e.global_position)
		if d < bd and (e.get("_state") != Enemy.IDLE or e.hp < float(e.max_hp)):
			best = e
			bd = d
	return best


static func title(e: Enemy) -> String:
	return String(e.get_meta(&"display_name", "Guardian"))


## `spread`: the escort rises over the next frames, one every third frame (the tick's path: a guardian and its whole escort built in
## one frame were a 20 ms frame at 55 m, perf tour probe 16 Nov); a direct call builds them all now, as before.
## `escort` false: the guardian alone; the caller builds its escort with escort_next (staging.gd, inside its frame budget).
func spawn(s: Dictionary, spread := false, escort := true) -> Enemy:
	var key: String = s.key
	var id: String = s.id
	var d: Dictionary = GUARDIANS[id]
	var at: Vector3 = s.at
	var tier := Tiers.tier_at(at)
	var e: Enemy
	if d.has("script"):
		e = (load(String(d.script)) as GDScript).new() as Enemy
	else:
		e = Tiers.script_for(String(d.base)).new() as Enemy
		champion(e, d)
	if "dormant" in e:
		e.set("dormant", false)                      # r34: a Pilgrim champion stands waiting
	_scale(e, tier, int(d.get("hp", e.max_hp)))
	var look := String(d.get("variant", ""))
	if look != "":
		Variants.pre(e, look)                        # r34: the region's own look (stone-bound, drowned)
	e.set_meta(&"guardian_id", id)
	e.set_meta(&"display_name", String(NAMES.get(key, d.get("title", "Guardian"))))   # r33: Enemy.display_name()
	e.set_meta(&"guardian_key", key)
	director.get("root").add_child(e)
	if look != "":
		Variants.dress(e, look)
	e.global_position = at + Vector3.UP * 0.05
	e.home = at
	if d.has("scale"):
		_grow(e, float(d.scale))
	if d.has("trait"):
		_add_trait(e, String(d.trait), key, String(d.get("enrage_call", "")), tier)
	nodes[key] = e
	var esc: Array[Enemy] = []
	escorts[key] = esc
	var kinds: Array = d.get("escort", [])
	if not escort:
		return e
	if spread:
		_escort_later(key, at, tier, kinds, esc)
	else:
		for i in kinds.size():
			_escort_one(key, at, tier, kinds, i, esc)
	return e


## Whether a guardian's escort still lacks a member it would have had (none yet built, or the builder is part way).
func escort_missing(key: String) -> bool:
	var esc: Variant = escorts.get(key)
	if not (esc is Array) or not is_instance_valid(nodes.get(key)):
		return false
	var id := String((nodes[key] as Node).get_meta(&"guardian_id", ""))
	return (esc as Array).size() < (GUARDIANS.get(id, {}).get("escort", []) as Array).size()


## The next of a guardian's escort built now (staging.gd builds them one at a time, on frames with room); false once the
## whole escort stands (or the guardian is gone).
func escort_next(key: String) -> bool:
	var esc: Variant = escorts.get(key)
	if not (esc is Array) or not is_instance_valid(nodes.get(key)):
		return false
	for s: Dictionary in sites:
		if String(s.key) == key:
			var kinds: Array = GUARDIANS[String(s.id)].get("escort", [])
			var i := (esc as Array).size()
			if i >= kinds.size():
				return false
			var typed: Array[Enemy] = escorts[key]
			_escort_one(key, s.at, Tiers.tier_at(s.at), kinds, i, typed)
			return true
	return false


## The escort one every third frame (a build is a heavy frame: back to back they read as one long stall); stops if
## the guardian was dismissed or replaced meanwhile.
func _escort_later(key: String, at: Vector3, tier: int, kinds: Array, esc: Array[Enemy], from := 0) -> void:
	_filling[key] = esc
	for i in range(from, kinds.size()):
		for _f in 3:
			await get_tree().process_frame
		await Phys.window(get_tree())            # (its ring is found by ray)
		if not is_inside_tree() or not is_same(escorts.get(key), esc) or not is_instance_valid(nodes.get(key)):
			if is_same(_filling.get(key), esc):
				_filling.erase(key)
			return
		_escort_one(key, at, tier, kinds, i, esc)
	if is_same(_filling.get(key), esc):
		_filling.erase(key)


func _escort_one(key: String, at: Vector3, tier: int, kinds: Array, i: int, esc: Array[Enemy]) -> void:
	var a := TAU * float(i) / float(maxi(kinds.size(), 1)) + 0.4
	var p := at + Vector3(cos(a), 0.0, sin(a)) * ESCORT_R
	var g: Vector3 = director.call("_ground_at", p, at.y + 6.0)
	if g == Vector3.INF or absf(g.y - at.y) > 2.5 or not SpawnRules.ok(get_viewport().world_3d.direct_space_state, g, ESCORT_GROUND):
		# its place in the ring is water, a lip or a rock: fair floor beside it, else a step from the guardian
		g = SpawnRules.find(get_viewport().world_3d.direct_space_state, Vector2(p.x, p.z), 2.5, at.y + 6.0, ESCORT_GROUND, at.y, 2.5)
		if g == Vector3.INF:
			g = at + Vector3(cos(a), 0.0, sin(a)) * 1.2
	var m := Tiers.script_for(String(kinds[i])).new() as Enemy
	Tiers.scale_stats(m, tier)
	var rv := Tiers.region_variant(g, String(kinds[i]))
	if rv != "":
		Variants.pre(m, rv)
	m.set_meta(&"guardian_escort", key)
	director.get("root").add_child(m)
	if rv != "":
		Variants.dress(m, rv)
	m.global_position = g + Vector3.UP * 0.05
	m.home = g
	esc.append(m)
	var lead: Variant = nodes.get(key)
	if Staging.waiting(lead as Enemy if is_instance_valid(lead) else null):
		Staging.stage(m)                                 # its guardian waits (built ahead): so does it


## A base kind made a champion: more of everything but its tells (never a shorter telegraph).
static func champion(e: Enemy, d: Dictionary) -> void:
	e.max_hp = int(d.get("hp", 24))
	e.hp = float(e.max_hp)
	e.poise += 4.0
	e.strike_gloom *= 1.3
	e.chase_range = maxf(e.chase_range, 15.0)
	e.hunt_leash = 16.0
	e.sleep_range = 60.0
	e.can_flee = false
	e.can_call = false
	e.mass *= 1.8
	e.feint_chance = maxf(e.feint_chance, 0.12)


## The rig and capsule at `s` (after _ready built them), the bar raised to match.
static func _grow(e: Enemy, s: float) -> void:
	if e._rig:
		e._rig.scale *= s
	var col := e.get_node_or_null("Collision") as CollisionShape3D
	if col and col.shape is CapsuleShape3D:
		var cap := (col.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
		cap.radius *= minf(s, 1.4)
		cap.height *= s
		col.shape = cap
		col.position.y = cap.height * 0.5
	e.hp_bar_y *= s
	e.strike_range *= minf(s, 1.35)
	if e._hp_bar:
		e._hp_bar.position.y = e.hp_bar_y
		e._hp_bar.set_instance_shader_parameter(&"segments", Enemy.hp_segments(e.max_hp))
	for pip in e._pips:
		pip.position.y = e.hp_bar_y + 0.16


## Region tier: health climbs half as fast as a camp pawn's (as the named elites'), damage the same.
static func _scale(e: Enemy, tier: int, base_hp: int) -> void:
	var t := Tiers.info(tier)
	e.max_hp = roundi(float(base_hp) * Tiers.NAMED_HP * (0.5 + 0.5 * float(t.hp)))
	e.hp = float(e.max_hp)
	e.strike_gloom *= float(t.dmg)
	if "spit_gloom" in e:
		e.set("spit_gloom", float(e.get("spit_gloom")) * float(t.dmg))
	e.set_meta(&"enc_tier", tier)


## Half health: it shrieks, the escort is called again (two of `enrage_call`), and it comes on
## harder -- chains and feints, never shorter tells. (The Brood-Mother has her own enrage.)
func enrage(e: Enemy) -> void:
	e.set_meta(&"guardian_enraged", true)
	var id := String(e.get_meta(&"guardian_id", ""))
	var d: Dictionary = GUARDIANS.get(id, {})
	if not d.has("enrage_call"):
		return
	e.walk_speed *= 1.12
	e.combo_max = maxi(e.combo_max, 1)
	e.combo_chance = maxf(e.combo_chance, 0.4)
	e.feint_chance = maxf(e.feint_chance, 0.2)
	e._glint = 1.0
	BossKit.roar(e, "", Color(1.8, 0.7, 0.25))
	HitText.pop(e.global_position + Vector3.UP * (e.hp_bar_y + 0.9), "it calls its kin", Color(1.2, 0.6, 0.3), true)
	# the two kin rise a frame apart (both in one frame of the fight were two builds at once)
	var tier := int(e.get_meta(&"enc_tier", 0))
	var kind := String(d.enrage_call)
	BossKit.summon_spread(e.get_parent(), Tiers.script_for(kind), e.global_position, 2, 3.5, "guardian_" + String(e.get_meta(&"guardian_key", "")),
		func(m: Enemy) -> void:
			scale_summoned([m], tier, kind)
			if is_instance_valid(e):
				m.alerted(e))


## Kin that rose in the tree (a summon) take the same two calls the escort loop makes: the
## tier's stats (scale_live also raises the bar) and the region's own look at the spot.
static func scale_summoned(got: Array, tier: int, kind: String) -> void:
	for m: Enemy in got:
		if not is_instance_valid(m):
			continue
		Tiers.scale_live(m, tier)
		var rv := Tiers.region_variant(m.global_position, kind)
		if rv != "":
			Variants.pre(m, rv)
			Variants.dress(m, rv)
			if m._hp_bar:
				m._hp_bar.set_instance_shader_parameter(&"segments", Enemy.hp_segments(m.max_hp))
			m._refresh_hp(false)


func _on_killed(e: Node) -> void:
	if e == null or not e.has_meta(&"guardian_id") or not e.has_meta(&"guardian_key"):
		return
	var key := String(e.get_meta(&"guardian_key"))
	if slain(key):
		return
	(_state().slain as Dictionary)["g:" + key] = true
	var d: Dictionary = GUARDIANS.get(String(e.get_meta(&"guardian_id")), {})
	var ng := int(director.call("ng")) if director else 0
	var ash := int(d.get("ash", 12)) * (2 if ng > 0 else 1)
	Travel.give("grave_ash", ash, false)
	var hud: Variant = director.get("hud") if director else null
	if hud is Object:
		(hud as Object).call("banner", "GUARDIAN FELLED", "%s  ·  %d grave ash" % [title(e as Enemy), ash], Color(1.0, 0.75, 0.45))
		(hud as Object).call("hide_elite")
	# what it bred or called goes back into the dark with it; the escort stays to be dealt with
	for m in get_tree().get_nodes_in_group(Groups.ENEMY):
		var tag := String((m as Node).get_meta(&"summoned_by", ""))
		if tag == "guardian_" + key:
			_unmake(m as Enemy)
	Travel.save_next()


## Out of reach: the guardian and its escort go back into the dark (healed when it rises again).
func _dismiss(key: String) -> void:
	_unmake(nodes.get(key) as Enemy if is_instance_valid(nodes.get(key)) else null)
	for m in escorts.get(key, []):
		if is_instance_valid(m):
			_unmake(m as Enemy)
	for m in get_tree().get_nodes_in_group(Groups.ENEMY):
		if String((m as Node).get_meta(&"summoned_by", "")) == "guardian_" + key:
			_unmake(m as Enemy)
	nodes.erase(key)
	escorts.erase(key)


func _unmake(e: Enemy) -> void:
	if e == null or not is_instance_valid(e):
		return
	if director and director.has_method("_unmake"):
		director.call("_unmake", e, false)
	else:
		e.queue_free()


# --- (30 Nov: audit EN-9) each guardian's own trait ----------------------------------------------------------------
# Eighteen of the twenty were a base kind made bigger, with more health and an escort: nothing a wanderer could tell from
# the kind it was. Each now carries one move its base kind does not have (GUARDIANS "trait"), told on the ground first
# (the zone's red, BossKit's contract) and named over it the first time it shows. The Brood-Mother and the Cap-Mother's
# own script is kept; the Cap-Mother adds her spores.
const TRAIT_COL := {"quake": Color(2.2, 1.1, 0.4), "rot": Color(0.7, 1.4, 0.35), "blink": Color(1.3, 0.6, 2.4),
	"pull": Color(0.5, 1.2, 1.5), "graves": Color(2.2, 1.9, 1.4), "vigil": Color(0.75, 1.9, 0.45), "volley": Color(0.4, 1.6, 1.0),
	"ember": Color(2.6, 0.9, 0.2), "frenzy": Color(2.4, 0.6, 0.3), "bellow": Color(2.2, 1.5, 0.5)}
const TRAIT_EVERY := {"quake": 9.0, "rot": 7.0, "blink": 10.0, "pull": 13.0, "graves": 9.0, "vigil": 0.5, "volley": 8.0,
	"ember": 9.0, "frenzy": 0.25, "bellow": 18.0}
const TRAIT_NAME := {"quake": "the ground heaves", "rot": "the ground festers", "blink": "it is not where it was",
	"pull": "the water drags you", "graves": "the dead reach up", "vigil": "it keeps a vigil over its own",
	"volley": "it spits a volley", "ember": "molten bronze pours", "frenzy": "it rounds on you", "bellow": "it rings for its kin"}


func _add_trait(e: Enemy, kind: String, key: String, call_kind: String, tier: int) -> void:
	if not TRAIT_COL.has(kind):
		return
	var t := Trait.new()
	t.name = "GuardianTrait"
	t.kind = StringName(kind)
	t.key = key
	t.col = TRAIT_COL[kind]
	t.every = float(TRAIT_EVERY[kind])
	t.title = String(TRAIT_NAME[kind])
	t.t_left = TickPhase.first(t, t.every) + 2.5          # spread over the frames, and not in its first breath
	if call_kind != "":
		t.call_script = Tiers.script_for(call_kind)
		t.on_summon = func(m: Enemy) -> void: scale_summoned([m], tier, call_kind)
	e.add_child(t)


## One guardian's trait, on a child of it: it ticks while the guardian fights (asleep, staged or dismissed, it stops with
## it). Every hurt it does is a zone with its red shown first, or a lingering pool you can see.
class Trait extends Node:
	var kind := &""
	var key := ""
	var col := Color.WHITE
	var every := 9.0
	var title := ""
	var t_left := 9.0
	var call_script: GDScript = null
	var on_summon: Callable
	var _named := false
	var _pull_left := 0.0
	var _hit_ms: Array[int] = []
	var _last_hp := -1.0
	var _frenzy_cd := 0.0
	var _arc_t := 0.0

	func _physics_process(delta: float) -> void:
		var e := get_parent() as Enemy
		if e == null or not e.is_alive() or e._p == null or e._state == Enemy.IDLE:
			_last_hp = -1.0
			return
		var p := e._p
		if _pull_left > 0.0:
			_pull_left -= delta
			var d := e.global_position - p.global_position
			d.y = 0.0
			if d.length() > 2.4 and not p.is_evading():
				BossKit.push(p, d, 3.4, delta)
		if kind == &"frenzy":
			_watch_hits(e)
		elif kind == &"vigil":
			_arc_t -= delta
		t_left -= delta
		if t_left > 0.0:
			return
		t_left += every
		if t_left <= 0.0:
			t_left = every
		if e._state != Enemy.CHASE and kind != &"vigil":
			t_left = minf(t_left, 0.8)                       # mid-blow or reeling: soon, not now
			return
		var dist := e._dist
		var did := false
		match kind:
			&"quake": did = _quake(e, dist)
			&"rot": did = _rot(e, dist)
			&"blink": did = _blink(e, p, dist)
			&"pull": did = _pull(e, p, dist)
			&"graves": did = _graves(e, p, dist)
			&"vigil": did = _vigil(e)
			&"volley": did = _volley(e, p, dist)
			&"ember": did = _ember(e, p, dist)
			&"bellow": did = _bellow(e)
		if did and not _named:
			_named = true
			HitText.pop(e.global_position + Vector3.UP * (e.hp_bar_y + 1.0), title, col, true)
		elif not did and kind != &"vigil":
			t_left = minf(t_left, 1.0)                       # not placed for it: look again shortly

	func _dmg(e: Enemy, k: float) -> float:
		return e.strike_gloom * k

	## Stood still through a tell on its own feet (as the elites are: it walked on with its legs locked in the wind-up).
	func _hold(e: Enemy, t: float) -> void:
		e._set_state(Enemy.RECOVER)
		e._state_t = -t

	## A ring round itself, a stamp that heaves the ground (only when you are close enough to be in it).
	func _quake(e: Enemy, dist: float) -> bool:
		var r := 2.4 + 2.4 * maxf(e._rig.scale.x if e._rig else 1.0, 1.0)
		if dist > r + 2.0:
			return false
		_hold(e, 1.3)
		e.special_tell(&"slam", 1.3)
		Enemy.AttackKit.zone(e, e.global_position, 1.3, _dmg(e, 1.0), {"radius": r, "fx": "slam", "color": col})
		return true

	## A pool where it stands that festers for six seconds (shown at once; it hurts from its first half second on).
	func _rot(e: Enemy, dist: float) -> bool:
		if dist > 12.0:
			return false
		Enemy.AttackKit.linger(e.global_position, 2.6, 6.0, _dmg(e, 0.12), 0.5, col)
		Vfx.burst(e.global_position + Vector3.UP * 0.4, col, {"count": 24, "life": 1.2, "speed": Vector2(0.3, 1.2), "size": 0.08, "gravity": 0.6, "radius": 1.6, "turbulence": true})
		return true

	## It steps through the dark to your flank: the tear opens where it will come out 0.6 s before it does.
	func _blink(e: Enemy, p: Player, dist: float) -> bool:
		if dist < 6.0 or dist > 16.0:
			return false
		var to := e.global_position - p.global_position
		to.y = 0.0
		var side := to.normalized().rotated(Vector3.UP, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0)) * 3.0
		var space := e.get_world_3d().direct_space_state
		var land := SpawnRules.beside(space, p.global_position, side)
		if land == Vector3.INF:
			land = SpawnRules.beside(space, p.global_position, -side)     # a wall, a tomb or water on that flank: the other
		if land == Vector3.INF or LightGrid.is_lit(land):
			return false
		SpellFx.tear(land, 1.6, 0.9)
		var eid := e.get_instance_id()
		e.get_tree().create_timer(0.6, false, true).timeout.connect(func() -> void:
			var en := instance_from_id(eid) as Enemy
			if en == null or not en.is_alive() or en._state == Enemy.DEAD:
				return
			SpellFx.rift_in(en.global_position)
			en.global_position = land + Vector3.UP * 0.05
			en.velocity = Vector3.ZERO
			en.reset_physics_interpolation()
			SpellFx.rift_in(land))
		return true

	## A ring tightens round you (1.2 s), then the water drags you toward it for 1.4 s: no blow, its own comes after.
	func _pull(e: Enemy, p: Player, dist: float) -> bool:
		if dist < 4.0 or dist > 14.0:
			return false
		e.special_tell(&"toll", 1.2)
		Vfx.ring(p.global_position + Vector3.UP * 0.1, 2.2, col, 1.2, 0.12, Vector3.UP, 1.3)
		var tid := get_instance_id()
		e.get_tree().create_timer(1.2, false, true).timeout.connect(func() -> void:
			var me := instance_from_id(tid) as Trait
			if me != null:
				me._pull_left = 1.4)
		return true

	## Three discs, one under you and two beside: the dead (or the cairn's stones) come up through them.
	func _graves(e: Enemy, p: Player, dist: float) -> bool:
		if dist > 16.0:
			return false
		e.special_tell(&"sigil", 1.3)
		var base := randf() * TAU
		for i in 3:
			var at := p.global_position + (Vector3.ZERO if i == 0 else Vector3(cos(base + PI * float(i)), 0.0, sin(base + PI * float(i))) * 2.8)
			BossKit.zone(e.get_parent(), at, 1.3, _dmg(e, 0.8), {"by": e, "radius": 1.7, "spikes": "bone", "color": col})
		return true

	## While it stands, its escort is shrouded (half damage), a thread of light from it to each: fell it first.
	func _vigil(e: Enemy) -> bool:
		var any := false
		for m in e.get_tree().get_nodes_in_group(Groups.ENEMY):
			var en := m as Enemy
			if en == null or not en.is_alive() or String(en.get_meta(&"guardian_escort", "")) != key:
				continue
			if en.global_position.distance_squared_to(e.global_position) > 196.0:
				continue
			en._shroud_t = maxf(en._shroud_t, every + 0.2)
			any = true
			if _arc_t <= 0.0:
				Vfx.arc(e.global_position + Vector3.UP * e.hp_bar_y * 0.7, en.global_position + Vector3.UP * 1.4, col, 0.3, 0.3)
		if _arc_t <= 0.0:
			_arc_t = 1.2
		return any

	## Three globs lobbed onto you and beside you, each landing where its disc fills.
	func _volley(e: Enemy, p: Player, dist: float) -> bool:
		if dist < 5.0 or dist > 18.0:
			return false
		e.special_tell(&"lob", 0.9)
		var from := e.global_position + Vector3.UP * e.hp_bar_y * 0.8
		for i in 3:
			var at := p.global_position + (Vector3.ZERO if i == 0 else Vector3(randf_range(-3.5, 3.5), 0.0, randf_range(-3.5, 3.5)))
			Enemy.AttackKit.lob(from, at + Vector3.UP * 0.3, 1.2, col)
			Enemy.AttackKit.zone(e, at, 1.2, _dmg(e, 0.7), {"radius": 1.9, "color": col})
		return true

	## A lane of molten bronze poured toward you from its feet.
	func _ember(e: Enemy, p: Player, dist: float) -> bool:
		if dist > 14.0:
			return false
		var to := p.global_position - e.global_position
		to.y = 0.0
		if to.length() < 0.5:
			return false
		e.special_tell(&"hurl", 1.2)
		Enemy.AttackKit.zone(e, e.global_position, 1.2, _dmg(e, 0.9), {"rect": Vector2(1.3, 9.0), "yaw": atan2(-to.x, -to.z), "color": col})
		return true

	## It rings for its kin: one of its call answers (three of them about it at most).
	func _bellow(e: Enemy) -> bool:
		if call_script == null:
			return false
		var tag := "guardian_" + key
		var n := 0
		for m in e.get_tree().get_nodes_in_group(Groups.ENEMY):
			if String((m as Node).get_meta(&"summoned_by", "")) == tag and (m as Enemy).is_alive():
				n += 1
		if n >= 3:
			return false
		e.special_tell(&"toll", 1.6)
		BossKit.roar(e, "", col)
		BossKit.summon_spread(e.get_parent(), call_script, e.global_position, 1, 3.5, tag, func(m: Enemy) -> void:
			if on_summon.is_valid():
				on_summon.call(m)
			m.alerted(e))
		return true

	## Struck three times inside two seconds, it rounds on you: a ring of its fury round it (0.8 s), then a breath.
	func _watch_hits(e: Enemy) -> void:
		_frenzy_cd = maxf(0.0, _frenzy_cd - get_physics_process_delta_time())
		if _last_hp >= 0.0 and e.hp < _last_hp - 0.01:
			_hit_ms.append(Time.get_ticks_msec())
		_last_hp = e.hp
		var now := Time.get_ticks_msec()
		while not _hit_ms.is_empty() and now - _hit_ms[0] > 2000:
			_hit_ms.pop_front()
		if _hit_ms.size() < 3 or _frenzy_cd > 0.0 or e._state == Enemy.AIRBORNE:
			return
		_hit_ms.clear()
		_frenzy_cd = 6.0
		_hold(e, 0.8)
		e.special_tell(&"slam", 0.8)
		Enemy.AttackKit.zone(e, e.global_position, 0.8, _dmg(e, 0.9), {"radius": 3.6, "fx": "slam", "color": col})
		if not _named:
			_named = true
			HitText.pop(e.global_position + Vector3.UP * (e.hp_bar_y + 1.0), title, col, true)
