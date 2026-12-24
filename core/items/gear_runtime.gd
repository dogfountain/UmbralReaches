extends Node
## Gear runtime (docs/enshrouded/equipment.md). One per Realm, added by progression.gd beside the
## Kindling. It owns Travel.system_state("gear") and does four things:
##   - drops: foes, elites and the great ones drop gear (gear_drop.gd: a rarity-coloured shaft of
##     light you walk through to take); chances and rarities are GearDB.drop_chance / drop_rarity,
##     with a pity that builds between drops of common foes
##   - acts for the gear panel (ui/gear_panel.gd): wear, take off, raise (ash + ember shards, at a
##     kindled fire), reforge an affix (shards, relic fragments for Hallowed+, at a fire), salvage
##   - after any change it has the progression runtime recompute the live modifiers (gear lands in
##     them through gear_stats.gd, the one hook) and saves
##   - the look: the lantern's light takes the worn glass's rarity (wanderer_lantern's own light;
##     nothing on the wanderer is remodelled), and a full set or an Umbral glass adds faint motes
## Load by path (no class_name).
##
## r33 loot (WoW-style): elites, rares, the great ones and chests leave a LOOT BAG (loot_bag.gd: a
## quality-coloured shaft of light; [E] opens ui/loot_window.gd: take one / take all). Common foes
## still drop a single walk-in shaft (gear_drop.gd). Tables: loot_db.gd.
##
## FOR THE ENEMIES PASS (rares): either
##   - set meta on the rare before it dies:  enemy.set_meta(&"rare_id", "the_tollman")
##     (and optionally &"rare_name", "The Tollman"); its death lays the rare's bag by itself, or
##   - call it yourself:  get_tree().get_first_node_in_group("gear").call("drop_rare", "the_tollman", at)
##     (at: Vector3; opts {"name": String} titles the bag). Returns the entries laid.
## A rare's FIRST fall (per rare_id, saved in gear.rares) adds a named piece from LootDB.RARE_TABLE
## (or LootDB.RARE_OWN[rare_id]) and gives a Hallowed-or-better piece; every fall gives ember shards, and a later one
## a piece a step plainer (Kindled, 3 in 10 Hallowed) and no relic fragment.
## XP: hearth.gd gives LevelDB.XP.rare for a kill that carries &"rare_id".

const GearDB := preload("res://core/items/gear_db.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const GearDrop := preload("res://core/items/gear_drop.gd")
const LootDB := preload("res://core/items/loot_db.gd")
const LootBag := preload("res://core/items/loot_bag.gd")
const AUTO_OPEN_R := 3.5          ## a chest's bag opens its window at once when you stand this close
const SID := "gear"
const PITY_STEP := 0.004

var rng := RandomNumberGenerator.new()
var _lantern_base := {}                ## LanternLight instance id -> [colour, energy]
var _look_key := "?"
var _lantern: OmniLight3D                ## the wanderer's lantern light (apply_look)
var _motes: GPUParticles3D               ## the motes at it (one emitter: they were found by name, and a renamed one stayed for good)
var _scan := 0.0
const LOOK_S := 0.6
const TickPhase := preload("res://core/util/tick_phase.gd")


func _ready() -> void:
	name = "Gear"
	add_to_group("gear")
	_scan = TickPhase.first(self, LOOK_S)      # (30 Nov, L-11: "= 0.6" kept it on everyone's phase)
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	GearStats.state()
	Events.enemy_killed.connect(_on_killed)
	Events.boss_slain.connect(_on_boss)
	# what still lay as a shaft of light when the last night was left (a quit, a crash): the satchel has it
	var names := PackedStringArray()
	var left := ground().duplicate()
	ground().clear()
	for p: Variant in left:
		if p is Dictionary and GearDB.SLOTS.has(String((p as Dictionary).get("slot", ""))):
			names.append(String((p as Dictionary).get("name", "gear")))
			store(p)
	if not names.is_empty():
		Events.toast.emit("What you left lying is in your satchel: %s." % ", ".join(names))


## The pieces lying in the world as shafts of light (gear_drop.gd), kept in the save until they are stored.
static func ground() -> Array:
	var st := GearStats.state()
	if not (st.get("ground") is Array):
		st["ground"] = []
	return st.ground


func _process(delta: float) -> void:
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = TickPhase.next(_scan, LOOK_S)
	apply_look()


func state() -> Dictionary:
	return GearStats.state()


# --- drops --------------------------------------------------------------------------------------

## What kind of foe `e` was, for the drop tables.
static func source_of(e: Node) -> String:
	if e == null:
		return "kill"
	if e.has_meta(&"boss_id"):
		return "boss"
	if e.has_meta(&"rare_id"):
		return "rare"
	if e.has_meta(&"elite_id") or e.has_meta(&"elite"):     # ("elite": what stands at the end of a secret, core/life/secrets)
		return "umbral" if e.has_meta(&"enc_umbral") else "elite"
	if e.has_meta(&"enc_variant") or int(e.get_meta(&"enc_tier", 0)) > 0:
		return "tough"
	return "kill"


func _on_killed(e: Node) -> void:
	if not is_instance_valid(e) or not (e is Node3D):
		return
	if e.has_meta(&"summoned_by"):
		return                                     # (14 Dec: audit 11) a summoned add rolls no loot (a hatching brood was a loot fountain)
	var src := source_of(e)
	if src == "boss":
		return                                     # the arena's boss_slain drops its piece
	var at: Vector3 = e.get_meta(&"loot_at", (e as Node3D).global_position)       # (thrown into the lava: at the edge it went over)
	if src == "rare":
		drop_rare(String(e.get_meta(&"rare_id")), at, {"name": String(e.get_meta(&"rare_name", ""))})
		return
	var piece := roll_drop(src, int(e.get_meta(&"enc_tier", 0)))
	if piece.is_empty():
		return
	if src == "elite" or src == "umbral":
		# r33 loot: an elite's remains are a bag: its piece and a few shards
		drop_bag([{"kind": "gear", "piece": piece}, {"kind": "item", "id": "ember_shard", "n": 1 + rng.randi_range(0, 2)}], at, "the remains")
		return
	drop_at(piece, at)


## The Deeper Night's cycle (0 on the first night).
static func ng() -> int:
	return GearDB.ng()


## A great one's hoard, once a cycle. (30 Nov, SYS-2: boss_drops was never cleared, so the Deeper Night's great ones
## dropped nothing but 50 ash; `got[id]` holds the cycle it was paid in now, an old save's `true` reads as the first.)
func _on_boss(id: String) -> void:
	var st := state()
	var got: Dictionary = st.get("boss_drops", {}) if st.get("boss_drops") is Dictionary else {}
	var paid: Variant = got.get(id)
	if paid != null and (int(paid) if paid is int else 0) >= ng():
		return
	got[id] = ng()
	st["boss_drops"] = got
	var entries := boss_loot(id)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p:
		drop_bag(entries, _before(p), "the great one's hoard")
	else:
		for e: Dictionary in entries:
			Events.toast.emit(LootBag._store(e))


## A step or two in front of the wanderer as the view looks (his body never turns, only his model and the camera do), short of
## a wall. drop_bag seats it on the ground.
func _before(p: Node3D) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var fwd := -(cam.global_basis.z if cam != null else p.global_basis.z)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD
	var from := p.global_position + Vector3.UP * 0.8
	var space := Phys.try_space(self)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * 3.0, Layers.WORLD)) if space != null else {}
	var room := 2.5 if hit.is_empty() else maxf(0.0, from.distance_to(hit.position) - 0.5)
	return p.global_position + fwd * room


## The ground under `at`: a Leaper dies at the top of its leap, a last blow lands in a jump, and loot hung there is out of
## reach. `at` as it is outside the physics tick (a saved bag laid back on its own spot) and over a drop.
func _seat(at: Vector3) -> Vector3:
	var hit := Phys.floor_under(self, at, 0.5, 8.0)
	return hit.position if not hit.is_empty() else at


# --- r33 loot: tables, bags, rares, chests ------------------------------------------------------

## A great one's hoard (once a cycle): a named piece off its table you do not own yet, a set piece,
## ember shards, and a LootDB.LEGEND_CHANCE chance at an Umbral legend you have not found. In the Deeper Night the
## legend comes first and always while one is missing, and the second piece rolls at a Deeper Night elite's odds.
func boss_loot(id: String) -> Array:
	var st := state()
	var out: Array = []
	var deeper := ng() > 0
	var table: Array = LootDB.BOSS_TABLE.get(id, LootDB.BOSS_FALLBACK)
	var nm := _pick_named(st, table)
	if nm != "":
		out.append({"kind": "gear", "piece": GearDB.make(rng, {"named": nm, "uid": _next_uid()})})
	var piece := roll_drop("umbral" if deeper else "boss")
	out.append({"kind": "gear", "piece": piece})
	if deeper or rng.randf() < LootDB.LEGEND_CHANCE:
		# (30 Nov: the roll above can already be a legend, and it is not in the bag yet, so the same one came twice)
		var lg := _missing_legend(st, [String(piece.get("legend", ""))])
		if lg != "":
			out.push_front({"kind": "gear", "piece": GearDB.make(rng, {"legend": lg, "uid": _next_uid()})})
	out.append({"kind": "item", "id": "ember_shard", "n": LootDB.BOSS_SHARDS * (2 if deeper else 1)})
	return out


## A named id from `table` that is not in the bag yet (any when all are owned).
func _pick_named(st: Dictionary, table: Array) -> String:
	var open: Array = []
	for nm: Variant in table:
		if GearDB.NAMED.has(String(nm)) and not _owned(st, "named", String(nm)):
			open.append(String(nm))
	if open.is_empty():
		open = table.filter(func(x: Variant) -> bool: return GearDB.NAMED.has(String(x)))
	return "" if open.is_empty() else String(open[rng.randi_range(0, open.size() - 1)])


## A rare's bag (see the header). Returns the entries laid.
func drop_rare(rare_id: String, at: Vector3, opts := {}) -> Array:
	var st := state()
	var seen: Dictionary = st.get("rares", {}) if st.get("rares") is Dictionary else {}
	var first := not seen.has(rare_id)
	seen[rare_id] = int(seen.get(rare_id, 0)) + 1
	st["rares"] = seen
	var out: Array = []
	if first:
		var own := String(LootDB.RARE_OWN.get(rare_id, ""))
		# the pool holds half as many names as the rares that draw from it: each is given once, and after the last a set piece
		# still wanting takes its place (a second copy of a name was half of all first falls)
		var given: Array = st.get("rare_names", []) if st.get("rare_names") is Array else []
		var nm := own if GearDB.NAMED.has(own) else _pick_named(st, LootDB.RARE_TABLE.filter(func(x: String) -> bool: return not given.has(x) and not _owned(st, "named", x)))
		if nm != "":
			given.append(nm)
			st["rare_names"] = given
			out.append({"kind": "gear", "piece": GearDB.make(rng, {"named": nm, "uid": _next_uid()})})
		else:
			var want := _missing_set_piece(st)
			out.append({"kind": "gear", "piece": GearDB.make(rng, {"rarity": 3, "set": want[0], "slot": want[1], "uid": _next_uid()})})
	# (9 Dec) a rare that comes back (every 8 minutes of play) gave what its first fall gave, less the name: a repeat is a step plainer
	var r := (3 if rng.randf() < 0.3 else 2) - (0 if first else 1)
	var o2 := {"rarity": r, "uid": _next_uid()}
	if rng.randf() < 0.4:
		var pick := _missing_set_piece(st)
		o2["set"] = pick[0]
		o2["slot"] = pick[1]
	out.append({"kind": "gear", "piece": GearDB.make(rng, o2)})
	out.append({"kind": "item", "id": "ember_shard", "n": rng.randi_range(LootDB.RARE_SHARDS.x, LootDB.RARE_SHARDS.y)})
	if first and rng.randf() < LootDB.RARE_FRAG_CHANCE:
		out.append({"kind": "item", "id": "relic_fragment", "n": 1})
	var title := String(opts.get("name", ""))
	drop_bag(out, at, title if title != "" else "the rare one's remains")
	Travel.save_soon()
	return out


## Called by loot_chest.gd when it opens: the chest's piece (iron and reliquary always, wood often),
## marked so drop_at lays it as a bag with the chest's extras (LootDB.CHEST_EXTRA).
func roll_chest(tier: String, _chest_id: String) -> Dictionary:
	var src := String(LootDB.CHEST_SRC.get(tier, "tough"))
	var piece := {}
	if tier != "wood" or rng.randf() < 0.6:
		var opts := {"rarity": maxi(1, GearDB.drop_rarity(src, rng.randf())), "uid": _next_uid()}
		if int(opts.rarity) == 4:
			_umbral(state(), opts)                # an Umbral piece is a legend (gear_db.gd), as a drop's is
		if int(opts.rarity) >= 2 and not opts.has("legend") and rng.randf() < 0.5:
			var pick := _missing_set_piece(state())
			opts["set"] = pick[0]
			opts["slot"] = pick[1]
		piece = GearDB.make(rng, opts)
	else:
		return {}                                 # a burner's box sometimes holds only its ash
	piece["_chest"] = tier
	return piece


## Lay a loot bag at `at` (see loot_bag.gd). `auto_open`: show the window at once when the
## wanderer stands within AUTO_OPEN_R.
func drop_bag(entries: Array, at: Vector3, title := "the remains", auto_open := false) -> Node3D:
	var clean: Array = entries.filter(func(e: Variant) -> bool:
		return e is Dictionary and (String(e.get("kind", "")) != "gear" or not (e.get("piece", {}) as Dictionary).is_empty()))
	if clean.is_empty():
		return null
	var root := get_tree().current_scene if is_inside_tree() else null
	if root == null:
		for e: Dictionary in clean:
			Events.toast.emit(LootBag._store(e))
		return null
	var b: Node3D = LootBag.new()
	b.set("entries", clean)
	b.set("title", title)
	root.add_child(b)
	at = _seat(at)
	b.global_position = at + Vector3(0, 0.05, 0)
	if auto_open:
		var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		if p and p.global_position.distance_to(at) <= AUTO_OPEN_R and not get_tree().paused:
			b.call_deferred("open_window")
	return b


## Roll a drop for a source, or {} for nothing. Elites and bosses always drop; Hallowed and better
## are set pieces half the time (bosses: always), favouring a set piece you do not have yet; an
## Umbral roll is a legend you have not found while any remain.
func roll_drop(src: String, tier := 0) -> Dictionary:
	var st := state()
	var chance := GearDB.drop_chance(src)
	if chance < 1.0:
		chance += PITY_STEP * float(st.get("pity", 0))
		if rng.randf() >= chance:
			st["pity"] = int(st.get("pity", 0)) + 1
			return {}
		st["pity"] = 0
	var rarity := GearDB.drop_rarity(src, rng.randf(), tier)
	var opts := {"rarity": rarity, "uid": _next_uid()}
	if rarity == 4:
		_umbral(st, opts)
	if int(opts.rarity) >= 2 and not opts.has("legend") and (src == "boss" or rng.randf() < 0.5):
		var pick := _missing_set_piece(st)
		opts["set"] = pick[0]
		opts["slot"] = pick[1]
	return GearDB.make(rng, opts)


func _next_uid() -> int:
	var st := state()
	var n := int(st.get("next_uid", 1))
	st["next_uid"] = n + 1
	return n


func _owned(st: Dictionary, key: String, val: String, slot := "") -> bool:
	for p: Variant in st.get("bag", []):
		if p is Dictionary and String((p as Dictionary).get(key, "")) == val and (slot == "" or String(p.slot) == slot):
			return true
	return false


## An Umbral roll is a legend not yet found; once all four are, it is a Reliquary piece instead. (30 Nov: a plain Umbral
## piece without a legend came out of reliquary chests and late drops, though "Umbral pieces are four uniques".)
func _umbral(st: Dictionary, opts: Dictionary) -> void:
	var lg := _missing_legend(st)
	if lg != "":
		opts["legend"] = lg
	else:
		opts["rarity"] = 3


## A legend not in the bag, not lying untaken on the ground and not in `except` (the ones already in this hoard), or "".
func _missing_legend(st: Dictionary, except: Array = []) -> String:
	var skip := except + _lying_legends()
	var open: Array = []
	for lg: String in GearDB.LEGEND_ORDER:
		if not _owned(st, "legend", lg) and not skip.has(lg):
			open.append(lg)
	return "" if open.is_empty() else String(open[rng.randi_range(0, open.size() - 1)])


## The legends in the loot bags and drops still on the ground (9 Dec: only the satchel was asked, so a second hoard rolled
## the "unique" that lay unopened beside it).
func _lying_legends() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for b: Node in get_tree().get_nodes_in_group("loot_bag"):
		for e: Variant in b.get("entries"):
			if e is Dictionary and (e as Dictionary).get("piece") is Dictionary:
				out.append(String(((e as Dictionary).piece as Dictionary).get("legend", "")))
	for d: Node in get_tree().get_nodes_in_group("gear_drop"):
		out.append(String((d.get("piece") as Dictionary).get("legend", "")))
	return out


## [set id, slot]: a piece not yet owned (any set) if one is left, else any.
func _missing_set_piece(st: Dictionary) -> Array:
	var open: Array = []
	for s: String in GearDB.SET_ORDER:
		for slot: String in GearDB.SLOTS:
			if not _owned(st, "set", s, slot):
				open.append([s, slot])
	if open.is_empty():
		return [GearDB.SET_ORDER[rng.randi_range(0, GearDB.SET_ORDER.size() - 1)], GearDB.SLOTS[rng.randi_range(0, GearDB.SLOTS.size() - 1)]]
	return open[rng.randi_range(0, open.size() - 1)]


## Lay `piece` in the world at `at` as a shaft of light (walk through it to take it).
func drop_at(piece: Dictionary, at: Vector3) -> void:
	if piece.has("_chest"):                       # r33 loot: a chest's piece comes as a bag
		var tier := String(piece.get("_chest", "wood"))
		var pc := piece.duplicate(true)
		pc.erase("_chest")
		var entries: Array = [{"kind": "gear", "piece": pc}]
		var ex: Dictionary = LootDB.CHEST_EXTRA.get(tier, {})
		for id: String in ex:
			entries.append({"kind": "item", "id": id, "n": int(ex[id])})
		drop_bag(entries, at, "the chest", true)
		return
	var root := get_tree().current_scene
	if root == null:
		Events.toast.emit(store(piece))
		return
	var d: Node3D = GearDrop.new()
	d.piece = piece
	ground().append(piece)
	root.add_child(d)
	d.global_position = _seat(at) + Vector3(0, 0.1, 0)


## What a full bag burns first: a plain piece, or a second copy of a named or set piece, before the only one of its name or
## its place in a set, whatever their rarity (a collected Hallowed set went into the fire for a random Reliquary cord).
static func _keepsake(q: Dictionary, bag: Array) -> int:
	var nm := String(q.get("named", ""))
	var sid := String(q.get("set", ""))
	if nm == "" and sid == "":
		return 0
	for o: Dictionary in bag:
		if not is_same(o, q) and String(o.get("named", "")) == nm and String(o.get("set", "")) == sid and (nm != "" or String(o.get("slot", "")) == String(q.get("slot", ""))):
			return 0
	return 1


## Put a piece in the bag (from a drop, a test or a reward). A full bag salvages the least of them into shards: the cheapest
## unworn piece that is no legend and not marked to keep, keepsakes last (_keepsake), or the new one if it is worth no more than that (never a legend: salvage()'s own rule;
## a full satchel burned whatever arrived, a hoard's legend and a chosen quest reward with it).
## A piece for an empty slot is worn at once. Returns a line for the toast.
static func store(piece: Dictionary) -> String:
	piece.erase("_chest")
	var st := GearStats.state()
	ground().erase(piece)
	var bag: Array = st.bag
	var nm := String(piece.get("name", "gear"))
	if int(piece.get("uid", 0)) <= 0:
		var n := int(st.get("next_uid", 1))
		st["next_uid"] = n + 1
		piece["uid"] = n
	var line := ""
	GearStats.seen_init(st)                  # a piece that arrives after this is new to the gear screen until looked at
	var burnt := ""
	# a legend with nothing plain to burn for it is kept, one over the cap
	# shortcut: the gear screen draws BAG_CAP slots, so that piece shows once another leaves; give the screen a row if it comes up
	var over := false
	var gone := false                        # the newcomer itself went to the fire
	if bag.size() >= GearDB.BAG_CAP:
		var out := piece
		var keep := String(piece.get("legend", "")) != ""
		var v := GearDB.salvage_value(piece)
		var k := _keepsake(piece, bag)
		var on: Array = (st.worn as Dictionary).values().map(func(u: Variant) -> int: return int(u))
		for q: Dictionary in bag:
			if String(q.get("legend", "")) != "" or on.has(int(q.get("uid", 0))) or q.get("keep", false):
				continue
			var qk := _keepsake(q, bag)
			if keep or qk < k or (qk == k and GearDB.salvage_value(q) < v):
				out = q
				v = GearDB.salvage_value(q)
				k = qk
				keep = false
		over = is_same(out, piece) and String(piece.get("legend", "")) != ""
		if not over:
			Travel.give("ember_shard", v, false)
			burnt = "the satchel is full, so the fire took %s. +%d Ember Shards." % ["it" if is_same(out, piece) else String(out.get("name", "gear")), v]
			gone = is_same(out, piece)
			if not gone:
				bag.erase(out)
	if gone:
		line = "%s: %s" % [nm, burnt]
	else:
		bag.append(piece)
		var w: Dictionary = st.worn
		var slot := String(piece.get("slot", ""))
		if not w.has(slot) or GearStats.find(st, int(w[slot])).is_empty():
			w[slot] = int(piece.uid)
			line = "%s %s. You wear it." % [GearDB.rarity_name(int(piece.rarity)), nm]
		else:
			line = "%s %s." % [GearDB.rarity_name(int(piece.rarity)), nm]
		if burnt != "":
			line += " T" + burnt.substr(1)
		if not st.get("told", false):
			st["told"] = true
			line += " [%s] to see your gear." % _gear_key()
	_changed()
	return line


static func _gear_key() -> String:
	if not InputMap.has_action("gear"):
		return "O"
	for e: InputEvent in InputMap.action_get_events("gear"):
		if e is InputEventKey:
			return InputSetup.key_name(e as InputEventKey)     # (30 Nov, UI-13: the layout's own letter)
	return "O"


## After any change: recompute the live modifiers (gear rides in through gear_stats.gd), save.
static func _changed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		var k := tree.get_first_node_in_group("progression")
		if k and k.has_method("refresh"):
			k.call("refresh")
		var g := tree.get_first_node_in_group("gear")
		if g and g.has_method("apply_look"):
			g.set("_look_key", "?")
			g.call("apply_look")
	Travel.save_soon()


# --- acting for the panel -----------------------------------------------------------------------

func equip(uid: int) -> String:
	var st := state()
	var p := GearStats.find(st, uid)
	if p.is_empty():
		return "That is not in the satchel."
	(st.worn as Dictionary)[String(p.slot)] = uid
	_changed()
	return ""


func unequip(slot: String) -> String:
	var st := state()
	(st.worn as Dictionary).erase(slot)
	_changed()
	return ""


func why_not_upgrade(uid: int, at_fire: bool) -> String:
	var p := GearStats.find(state(), uid)
	if p.is_empty():
		return "That is not in the satchel."
	var c := GearDB.upgrade_cost(p)
	if c.is_empty():
		return "It will take no more%s. (%s pieces stop at +%d.)" % ["" if GearDB.ng() >= 3 else " tonight", GearDB.rarity_name(int(p.rarity)), GearDB.max_level(p)]
	if Travel.count("grave_ash") < int(c.ash):
		return "Needs %d grave ash (you carry %d)." % [c.ash, Travel.count("grave_ash")]
	if Travel.count("ember_shard") < int(c.shards):
		return "Needs %d ember shards (you carry %d). Salvage gear for them." % [c.shards, Travel.count("ember_shard")]
	if not at_fire:
		return "Only at a kindled fire."
	return ""


func upgrade(uid: int, at_fire: bool) -> String:
	var why := why_not_upgrade(uid, at_fire)
	if why != "":
		return why
	var p := GearStats.find(state(), uid)
	var c := GearDB.upgrade_cost(p)
	_spend("grave_ash", int(c.ash))
	_spend("ember_shard", int(c.shards))
	p["level"] = int(p.get("level", 0)) + 1
	_changed()
	return ""


func why_not_reforge(uid: int, at_fire: bool) -> String:
	var p := GearStats.find(state(), uid)
	if p.is_empty():
		return "That is not in the satchel."
	if String(p.get("named", "")) != "":          # (30 Nov, L-33: it rewrote a named piece's fixed lines under its fixed name)
		return "Its lines are its name: a named piece is not reforged."
	var c := GearDB.reforge_cost(p)
	if c.is_empty():
		return "Worn pieces carry nothing to reforge."
	if Travel.count("ember_shard") < int(c.shards):
		return "Needs %d ember shards (you carry %d)." % [c.shards, Travel.count("ember_shard")]
	if Travel.count("relic_fragment") < int(c.frag):
		return "Needs a relic fragment."
	if not at_fire:
		return "Only at a kindled fire."
	return ""


## Reroll affix `idx` of a piece: a new affix the piece does not carry, or the same one rerolled.
func reforge(uid: int, idx: int, at_fire: bool) -> String:
	var why := why_not_reforge(uid, at_fire)
	if why != "":
		return why
	var p := GearStats.find(state(), uid)
	var aff: Array = p.aff
	idx = clampi(idx, 0, aff.size() - 1)
	var c := GearDB.reforge_cost(p)
	_spend("ember_shard", int(c.shards))
	_spend("relic_fragment", int(c.frag))
	var pool: Array = []
	for a: String in GearDB.SLOT_AFFIX[String(p.slot)]:
		var held := false
		for i in aff.size():
			if i != idx and String(aff[i][0]) == a:
				held = true
		if not held:
			pool.append(a)
	var pick := String(pool[rng.randi_range(0, pool.size() - 1)])
	aff[idx] = [pick, GearDB.roll_value(rng, pick)]
	p["name"] = GearDB.name_of(p)
	_changed()
	return ""


## Break a piece into shards (the gear panel asks twice; a worn piece comes off first). A legend is refused: there are
## four in the world, and the fire will not break the only one of its name (30 Nov, L-33: there was no guard at all).
func toggle_keep(uid: int) -> void:
	var p := GearStats.find(state(), uid)
	if p.is_empty():
		return
	if p.get("keep", false):
		p.erase("keep")
	else:
		p["keep"] = true
	_changed()


func salvage(uid: int) -> String:
	var st := state()
	var p := GearStats.find(st, uid)
	if p.is_empty():
		return "That is not in the satchel."
	if GearStats.only_legend(p):
		return "The fire will not break a legend."
	if p.get("keep", false):
		return "You are keeping that. Let it go first."
	var w: Dictionary = st.worn
	for slot: String in w.keys():
		if int(w[slot]) == uid:
			w.erase(slot)
	(st.bag as Array).erase(p)
	Travel.give("ember_shard", GearDB.salvage_value(p), false)
	_changed()
	return ""


func _spend(id: String, n: int) -> void:
	if n <= 0:
		return
	Travel.take(id, n, false)                       # (14 Dec: Travel.take; _changed saves)


# --- the look -----------------------------------------------------------------------------------

## The lantern's own light takes the worn glass's rarity colour; a full set or an Umbral glass
## adds a few motes round it. Nothing is remodelled (umbral-donts).
func apply_look() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node
	if p == null:
		return
	if not is_instance_valid(_lantern):          # looked for once: this runs every 0.6 s, and the search walked the wanderer's whole rig
		_lantern = p.find_child("LanternLight", true, false) as OmniLight3D
	var light := _lantern
	if light == null:
		return
	var st := state()
	var w := GearStats.worn(st)
	var glass: Dictionary = w.get("lantern", {})
	var full := false
	for n: int in GearStats.set_counts(st).values():
		full = full or n >= 4
	var key := "%d|%d|%s|%s" % [light.get_instance_id(), int(glass.get("rarity", -1)), str(full), String(glass.get("legend", ""))]
	if key == _look_key:
		return
	_look_key = key
	var id := light.get_instance_id()
	if not _lantern_base.has(id):
		_lantern_base[id] = [light.light_color, light.light_energy]
	var base: Array = _lantern_base[id]
	var r := int(glass.get("rarity", -1))
	# (30 Nov, WAN-15: the rig and GloomWorld write the lantern's energy every tick, so the glass's brightness written here
	# was overwritten; it is a meta now, which they multiply in (core/world/gloom_world.gd). The tint stays written here.)
	if r < 0:
		light.light_color = base[0]
		light.set_meta(&"gear_energy", 1.0)
	else:
		light.light_color = (base[0] as Color).lerp(GearDB.rarity_color(r), 0.18 + 0.06 * float(r))
		light.set_meta(&"gear_energy", 1.0 + 0.04 * float(r))
	if is_instance_valid(_motes):
		_motes.get_parent().remove_child(_motes)      # out now: the name is free for the next
		_motes.queue_free()
	_motes = null
	if full or String(glass.get("legend", "")) != "":
		var col := GearDB.rarity_color(r if r >= 0 else 3)
		_motes = Vfx.emitter(Color(col.r * 2.2, col.g * 2.2, col.b * 2.2), {"count": 10, "life": 1.1, "speed": Vector2(0.03, 0.15), "size": 0.022, "gravity": -0.25, "radius": 0.08, "turbulence": true})
		_motes.name = "GearMotes"
		_motes.position = light.position
		light.get_parent().add_child(_motes)
		_motes.emitting = true
