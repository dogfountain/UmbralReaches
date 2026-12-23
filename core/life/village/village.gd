extends Node3D
## Hearthward comes back to life (village system, docs/LIFE_PLAN.md). Realm module "village":
## `build(root)` adds this director ("Village") last-but-three in Realm.build. It owns:
##   - the village clock: a night of CYCLE seconds in four phases (dusk, work, midnight, late);
##     each villager's schedule picks a routine per phase (village_cast.gd)
##   - the walking network (village_nav.gd), checked against the built world: floors, walls,
##     fences, barrels, trunks; villagers only walk its kept edges
##   - the people (villager.gd on villager_rig.gd): Hild at Edda's forge, Old Fennick the
##     lamplighter, Joram the pilgrim, Nan Wright, Grisel the ash-wife (trader), Wyck the hermit
##     in the Thornwood, Abel the sexton by the Kindlers' Yard; and, as the valley is won back,
##     Col Wright, Bet Reed, Wenna Ashby (out of the Ossuary) and Pell (down from the light)
##   - the lamplighter's lamps (glass and halo per lamp, no lights), the forge's flare, the
##     camps and props (village_props.gd), the conversations (village_talk.gd)
##   - restoration (village_state.gd): checked at load and on boss_slain, seal_broken,
##     brazier_kindled and every trade; what comes true is built at once, announced with a toast
##     and remembered in Travel.system_state("village")
## Lights: forge flare, the lamplighter's lantern, the cart lamp, the hermit's fire, the grave
## lantern, the Wrights' window: six omnis, no shadows, distance-faded (LightPolicy class "realm");
## r34: one more per outpost fire (seven, one per new region, never two in view).
## r34: the doubled world's givers (Gammer Ruan, Jory Quell, Ysolt, Elspeth Fane, Linnet, Sister
## Agathe, Cadoc) camp at outpost fires in their regions (village_cast.gd OUTPOSTS, _outposts()).
## (30 Nov, NPC-2/NPC-9) One night and one set of rules with the folk and the crowd: the village's clock is the night clock
## (night_registry.gd `clock`, its four phases placed on it by village_cast.gd PHASES; tests that drive `time_scale` still run
## their own), the rain is settle_clock.gd's one rule on the registry's rain, and danger is per person: a hollowed thing within
## DANGER_R of a villager (not only of Hearthward's green, with every villager in the Realm hurried for it), or a fight near him
## (a blow struck, the wanderer hurt, a kill: FRIGHT_R for FRIGHT_MS), sends him to his flee routine (the Keg, or a town's own
## people to their own door: villager.gd) with a hurry; the Gloom tide sends everyone. Fennick comes to the race (`race`).

const SELF := "res://core/life/village/village.gd"
const Cast := preload("res://core/life/village/village_cast.gd")
const WestCast := preload("res://core/life/village/village_cast_west_marches.gd")      # --- west marches --- Weirford's people
const WanderCast := preload("res://core/life/village/village_cast_wanderer.gd")        # the Late Ringer's walk islands
const Travellers := preload("res://core/life/village/village_cast_travellers.gd")       # the road's walkers (docs/far_reaches.md)
const Towns := preload("res://core/life/village/village_reach_towns.gd")                # --- the towns --- Reedholm, Fallowmere, Lastlight
const VState := preload("res://core/life/village/village_state.gd")
const VNav := preload("res://core/life/village/village_nav.gd")
const Props := preload("res://core/life/village/village_props.gd")
const Talk := preload("res://core/life/village/village_talk.gd")
const VAudio := preload("res://core/life/village/village_audio.gd")
const VillagerScript := preload("res://core/life/village/villager.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const Rig := preload("res://core/life/village/villager_rig.gd")
const Watch := preload("res://core/world/watch/watch.gd")
const RoamEvents := preload("res://core/world/roam/roam_events.gd")
const QuestWorld := preload("res://core/story/quest_world.gd")
const WayfarerDB := preload("res://core/life/wayfarers/wayfarer_db.gd")

const CYCLE := 600.0                  ## the clock's span: `clock` runs 0 .. CYCLE over one night (the night clock's 0 .. 1 in play)
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")
const DANGER_R := 30.0                ## a hollowed thing this near a villager: he takes cover (or stands, if fearless)
const FRIGHT_R := 12.0                ## a fight this near: the same
const FRIGHT_MS := 4000               ## for this long after the blow
const BEGINS := 2                     ## people who begin a new routine in one frame (_process)
const TickPhase := preload("res://core/util/tick_phase.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Staging := preload("res://core/life/encounters/staging.gd")
const COME_WAIT := 2.0                ## s a person who is due waits at most for a frame with room to be built in (_process)
const FORGE := Vector2(11.0, 60.0)
const WELL := Vector2(-10.0, 48.5)
const WEIRFORD_FLOOR := 0.71          ## the smithy's floor (realm_pois_west_marches.gd: its slab)
## Wyck's fire: the Thornwood's south edge, clear ground 30 m from the nearest foe camp (it was across the road from the wood, 3 m from one,
## and was pushed only as far as that camp's own reach: a talk with him was a fight). HERMIT_CAMP_R: no camp nearer than this, wherever it settles.
const HERMIT_NEAR := Vector2(-105.5, 28.5)
const HERMIT_CAMP_R := 26.0
const SEXTON_NEAR := Vector2(-93.0, 50.1)

var time_scale := 1.0                 ## tests speed the village up
var clock := CYCLE * 0.16
var phase := ""
var nav: RefCounted
var villagers := {}                   ## id -> villager node
var lamps := {}                       ## id -> {pos, glass, halo, lit, want, fuel}
var lamp_spots := {}                  ## id -> node id
var anchors := {}                     ## "@x" -> Vector3
var overlays := {}                    ## restoration id -> Node3D
var doors := {}                       ## node by a door -> the doorway itself (Vector3), where who goes in there is lost to sight
var lights: Array[OmniLight3D] = []
var talker: Node
var forge_flare: OmniLight3D
var report: Array[String] = []
var build_ms := 0
var _flare := 0.0
var _lamp_acc := 0.0
var _burning := {}                    ## lamp ids lit (their fuel burns: lamp_wake)
var _easing := {}                     ## lamp ids whose glow is moving toward its target
var _pending := {}
var _well := {}
var _shut := {}                       ## the shuttered cottages' models (Props.windows hides one for its lit twin; held here, so the merges leave them whole)
var _coming: Array[String] = []       ## people who are due, not built yet: one a frame that has room for it (_process)
var _come_t := 0.0
var _ready_done := false
var quests: Node                      ## the tasks' world side (core/story/quest_world.gd)
var outpost_at := {}                  ## r34: giver id -> their outpost fire (Vector3)
var mode := ""                        ## "" / "rain" / "danger": what the routines answer to now
var nights := 0                       ## village nights passed this session (the ash-wife restocks)
var _tide := false
var _mode_t := 0.0
var _weather: Node                    ## a front's state to read the rain from (tests put one here), with the registry's rain
var _danger := {}                     ## villager id -> true: a foe or a fight near him (his own danger, not the whole Realm's)
var _frights: Array = []              ## [where (Vector3), until (msec)] of fights near people: blows, hurts, kills
var _race := false                    ## the Hearthward race is on (Fennick at the rail)

static func build(root: Node) -> void:
	if root.get_node_or_null("Village") != null:
		return
	var v := new()
	v.name = "Village"
	v.add_to_group(&"village_root")           # found by group: a search of the tree by name walked ~100,000 nodes to reach it
	v.set_meta("site", "village")
	root.add_child(v)
	await v._build()


func _build() -> void:
	var t0 := Time.get_ticks_msec()
	var space := get_world_3d().direct_space_state
	# restorations that came true while the village was not loaded: built, not announced
	VState.refresh(get_tree())
	for id: String in VState.data().restored:
		(VState.data().announced as Dictionary)[id] = true
	# --- props first (the walking network then avoids the solid ones) ---------------------------
	nav = VNav.new()
	nav.call("use_space", space)
	var west_pois: Variant = load("res://core/world/realm/realm_pois_west_marches.gd")      # no preload: a cycle
	var towns_pois: Variant = load("res://core/world/realm/reach_towns.gd")              # --- the towns --- their boards over the meres
	nav.set("decks", west_pois.decks() + towns_pois.decks())
	var node_xz: Dictionary = Cast.nodes().duplicate()
	var edges: Array = Cast.edges().duplicate()
	var spots := {}
	for l: Dictionary in Cast.lamps():
		spots[String(l.spot)] = Cast.nodes().get(String(l.spot), Vector2.ZERO)
		lamp_spots[String(l.id)] = String(l.spot)
	lamps = Props.lamps(self, space, Cast.lamps(), Cast.nodes())
	var cart_xz: Vector2 = Cast.nodes().cart
	var to_b := (Vector2(0, 33) - cart_xz).normalized()
	var cart: Dictionary = Props.cart(self, space, cart_xz + to_b * 1.05, atan2(-to_b.x, -to_b.y))
	anchors["@cart"] = cart.anchor
	lights.append(cart.light)
	var fy := Props.site_y("hw_forge", 0.4)
	# where each smith's work is, on the forge as it is modelled (hw_forge.glb, Weirford's works_smithy.glb; measured on the built
	# world): the anvil's face, the near edge of the coals, the trough's water, the grindstone's rim. "@anvil_<id>" is that person's
	# (villager.gd work_at); the bare names are Hearthward's
	anchors["@anvil"] = Vector3(12.0, fy + 1.24, 60.25)
	anchors["@coals"] = Vector3(9.25, fy + 1.29, 61.45)
	anchors["@water"] = Vector3(13.5, fy + 0.91, 60.55)
	anchors["@wheel"] = Vector3(14.0, fy + 1.07, 58.42)
	for key: String in ["@anvil", "@coals", "@water", "@wheel"]:
		anchors[key + "_hild"] = anchors[key]
	if Pilot.on():
		anchors["@anvil_bryn"] = Vector3(-272.2, WEIRFORD_FLOOR + 1.0, 95.05)
		anchors["@coals_bryn"] = Vector3(-276.5, WEIRFORD_FLOOR + 1.25, 98.25)
	doors = {"keg_in": Vector3(17.6, Props.site_y("tavern", -0.7), 25.6), "reed_door": Props.cottage_door("reed"), "wright_door": Props.cottage_door("south")}
	forge_flare = Props.forge_flare(self, Vector3(11.95, fy + 1.75, 60.25))
	lights.append(forge_flare)
	var chop: Vector2 = Cast.nodes().chop
	anchors["@block_col"] = Props.block(self, space, chop + Vector2(0, 0.85))
	_well = Props.well(self, space, WELL)
	for cid: String in ["south", "reed"]:
		_shut[cid] = get_parent().get_node_or_null("RealmLore/Hearthward/Cottage_" + cid)
	await Phys.frame(get_tree())                    # (the build carries on in the physics window: its rays)
	# camps: the hermit's in the Thornwood, the sexton's grave by the Kindlers' Yard
	# the camp's own walks (fire to grave, fire to seat) must be clear too, not just its ring
	# ... and his walk round the fire (h_w1, h_w2, h_w3 below): with bigger trees a stop was walled off wherever the wood shifted
	var hw: Array[Vector2] = [Vector2(0.2, 1.05), Vector2(4.0, -3.0), Vector2(6.0, 2.0), Vector2(2.5, 4.0)]
	var hc := _find_clear(HERMIT_NEAR, 3.0, 3.5, HERMIT_CAMP_R, [[Vector2.ZERO, Vector2(-2.1, 2.35)], [Vector2.ZERO, Vector2(1.5, 0.3)], [Vector2(-2.1, 2.35), Vector2(1.5, 0.3)],
		[hw[0], hw[1]], [hw[1], hw[2]], [hw[2], hw[3]], [hw[3], hw[0]]], "", true)
	if hc != Vector2.INF:
		var camp: Dictionary = Props.hermit(self, space, hc)
		lights.append(camp.light)
		var f: Vector3 = camp.fire
		var seat: Vector3 = camp.seat
		var g: Vector3 = camp.grave
		anchors["@fire"] = f + Vector3.UP * 0.2
		anchors["@grave"] = g
		anchors["@out"] = f + Vector3(8, 0, 6)
		node_xz["h_fire"] = Vector2(f.x + 0.2, f.z + 1.05)
		node_xz["h_seat"] = Vector2(seat.x, seat.z)
		node_xz["h_round"] = Vector2(f.x, f.z) + OUT_ROUND
		node_xz["h_grave"] = Vector2(g.x + 0.1, g.z + 0.75)
		# his walk's three stops: each the first of a few spots the network can walk to from the fire (the Thornwood's
		# trees and boulders are big: a fixed stop was walled off wherever the wood shifted)
		var hf := Vector2(f.x + 0.2, f.z + 1.05)
		var stops := {"h_w1": [Vector2(4.0, -3.0), Vector2(3.0, -2.0), Vector2(4.5, -1.2), Vector2(2.2, -3.2)],
			"h_w2": [Vector2(6.0, 2.0), Vector2(5.0, 1.0), Vector2(4.5, 2.6), Vector2(5.5, -0.2)],
			"h_w3": [Vector2(2.5, 4.0), Vector2(3.4, 2.6), Vector2(1.2, 3.4), Vector2(4.0, 3.4), Vector2(2.0, 2.4)]}
		var floor_fn := Callable(nav, &"floor_at")
		var edge_fn := Callable(nav, &"_edge_ok")
		for sid: String in stops:
			var pick: Vector2 = (stops[sid] as Array)[0]
			for o: Vector2 in stops[sid]:
				var q := Vector2(f.x, f.z) + o
				var e0 := Vector3(hf.x, float(floor_fn.call(hf.x, hf.y)), hf.y)
				var e1 := Vector3(q.x, float(floor_fn.call(q.x, q.y)), q.y)
				if String(edge_fn.call(e0, e1)) == "":
					pick = o
					break
			node_xz[sid] = Vector2(f.x, f.z) + pick
		edges.append_array([["h_fire", "h_seat"], ["h_fire", "h_grave"], ["h_fire", "h_round"], ["h_round", "h_w1"], ["h_round", "h_w2"], ["h_w1", "h_w2"], ["h_w2", "h_w3"], ["h_w3", "h_fire"],
			["h_grave", "h_seat"], ["h_grave", "h_w3"]])      # spare ways to the grave: the Thornwood fills up
	else:
		report.append("no clear spot for the hermit's camp")
	var sc := _find_clear(SEXTON_NEAR, 2.2, 0.8, 10.0)
	if sc != Vector2.INF:
		var dig: Dictionary = Props.sexton(self, space, sc, 0.0)
		lights.append(dig.light)
		anchors["@pit"] = dig.pit
		anchors["@pit_abel"] = dig.pit
		node_xz["s_dig"] = sc + Vector2(-1.0, 0.25)
		node_xz["s_gate_out"] = Vector2(-97.2, 53.2)
		node_xz["s_gate_in"] = Vector2(-102.2, 53.6)
		node_xz["s_yard"] = Vector2(-111.0, 53.7)
		node_xz["s_edda"] = Vector2(-119.6, 53.7)
		edges.append_array([["s_dig", "s_gate_out"], ["s_gate_out", "s_gate_in"], ["s_gate_in", "s_yard"], ["s_yard", "s_edda"]])
	else:
		report.append("no clear spot for the sexton's grave")
	# r34: the outposts of the doubled world, one giver camped in each new region
	_outposts(space, node_xz, edges)
	# --- west marches --- Weirford's walks (its own island of the network; the nav drops what the town stands on)
	node_xz.merge(WestCast.nodes())
	edges.append_array(WestCast.edges())
	node_xz.merge(Travellers.NODES)                 # the road's walkers: two islands on the Pilgrims' Road
	edges.append_array(Travellers.EDGES)
	node_xz.merge(WanderCast.NODES)                 # the Late Ringer: five small islands where he meets the wanderer
	edges.append_array(WanderCast.EDGES)
	node_xz.merge(Towns.NODES)                      # --- the towns --- each its own island
	edges.append_array(Towns.EDGES)
	# --- the east marches ---
	var east_pois: Variant = load("res://core/world/realm/realm_pois_east_marches.gd")    # no preload: a cycle
	east_pois.hamlet(self, space, node_xz, edges)
	_chop_blocks(space, node_xz)
	await Phys.frame(get_tree())
	# --- the walking network ------------------------------------------------------------------
	nav.call("build", space, node_xz, edges)
	report.append("nav: %d nodes, %d edges kept of %d" % [(nav.get("nodes") as Dictionary).size(), _edge_count(), edges.size()])
	for d: String in nav.get("dropped"):
		report.append("  dropped " + d)
	for m: String in nav.get("moved"):
		report.append("  moved " + m)
	# restorations already true (no toasts, no fades)
	for id: String in VState.data().restored:
		_apply(id)
	(_well.open as Node3D).visible = VState.restored("well")
	(_well.shut as Node3D).visible = not VState.restored("well")
	_lamps_init()
	QuestWorld.prepare(self)
	# --- the people ---------------------------------------------------------------------------
	if time_scale == 1.0:
		clock = Reg.clock * CYCLE                   # the night clock's hour (one night with the folk, the windows, the smoke)
	phase = _phase_name()
	await _prewarm_rigs()
	await Phys.window(get_tree())
	_spawn_present(true)
	talker = Talk.new()
	talker.name = "VillageTalk"
	talker.set("director", self)
	add_child(talker)
	quests = QuestWorld.new()
	quests.name = "Quests"
	quests.set("village", self)
	add_child(quests)
	Events.gloom_tide.connect(func(on: bool) -> void:
		_tide = on
		_mode_t = 0.0)
	# a fight is a fright for whoever stands near it (30 Nov, NPC-9: the village ignored the wanderer's violence)
	Events.combat_damage.connect(func(_t: Node, _a: float, _c: bool, _s: StringName, at: Vector3) -> void: _fright(at))
	Events.player_hurt.connect(func(_a: float, _f: Vector3) -> void: _fright_at_player())
	Events.enemy_killed.connect(func(e: Node) -> void:
		if is_instance_valid(e) and e is Node3D:
			_fright((e as Node3D).global_position))
	Events.boss_slain.connect(func(_id: String) -> void: Phys.at_tick(refresh.bind(true, false)))      # (a restoration's rays: on the tick)
	Events.seal_broken.connect(func(_id: String) -> void: Phys.at_tick(refresh.bind(true, false)))
	Events.brazier_kindled.connect(func(_b: Node3D) -> void: _later_refresh())
	# a task that moves on changes who is where (Iorweth's six stages are `when` q:/qat:): only a boss, a seal or a brazier
	# looked again, so his next stage never stood where the task sent you
	Events.quest_changed.connect(func(_id: String, _s: int, _d: bool) -> void: _later_refresh())
	VAudio.prewarm()
	(load("res://core/npc/npc_voice.gd") as GDScript).call("prewarm")   # every voice family, behind the loading screen
	build_ms = Time.get_ticks_msec() - t0
	_ready_done = true
	set_meta("village_done", true)
	print("REALM_VILLAGE %d villagers, %d lamps (%d lit), %d lights, restored %s in %d ms" % [villagers.size(), lamps.size(), _lit_count(), lights.size(), str((VState.data().restored as Dictionary).keys()), build_ms])
	for line in report:
		print("REALM_VILLAGE ", line)


## The night is torn down: the village's static caches (sounds, lamp glass, people's meshes) go.
func _exit_tree() -> void:
	VAudio.release()
	VillagerScript.Idle.Fidgets.release()
	Props.release()
	(load("res://core/life/village/villager_rig.gd") as GDScript).call("release")


func _edge_count() -> int:
	var n := 0
	for a: String in nav.get("edges"):
		n += (nav.get("edges")[a] as Dictionary).size()
	return n / 2


## r34: each OUTPOSTS giver's camp (village_props.gd outpost): a fire, a seat, the style's dressing,
## and a small loop of walks round it. The fire's walks are checked clear before the spot is taken.
## The walks round an outpost's fire: [the fire's spot, w1, w2, w3] (offsets from the fire). A
## compact loop is tried where the full one does not fit (the Holds are packed with the Rooted's
## houses, the quarry's floor with its places).
const OUT_WALKS := [Vector2(0.2, 1.05), Vector2(3.4, -2.4), Vector2(4.8, 1.4), Vector2(2.2, 3.6)]
const OUT_WALKS_SMALL := [Vector2(0.2, 1.05), Vector2(2.4, -1.5), Vector2(3.2, 1.0), Vector2(1.4, 2.5)]
const OUT_SEAT := Vector2(1.5, 0.3)
const OUT_ROUND := Vector2(2.1, 1.75)         ## round the log's end: straight from the fire to w1 is through the seat
const OUT_BLOCK := Vector2(-1.9, 2.2)          ## the quarry's dressing spot (the block is 0.85 m on)

func _outposts(space: PhysicsDirectSpaceState3D, node_xz: Dictionary, edges: Array) -> void:
	if "--no-r34-outposts" in OS.get_cmdline_user_args():
		return                                     # perf A/B: the doubled world without its givers
	for id: String in Cast.OUTPOSTS:
		var o: Dictionary = Cast.OUTPOSTS[id]
		var nears: Array = o.near if o.near is Array else [o.near]
		var c := Vector2.INF
		var walks: Array = OUT_WALKS
		for wset: Array in [OUT_WALKS, OUT_WALKS_SMALL]:
			var lines: Array = [[wset[0], OUT_SEAT], [wset[0], wset[1]], [wset[1], wset[2]],
				[wset[2], wset[3]], [wset[3], wset[0]], [OUT_SEAT, wset[1]]]
			if String(o.style) == "quarry":
				lines.append_array([[wset[0], OUT_BLOCK], [OUT_BLOCK, wset[3]]])
			for nv: Variant in nears:
				c = _find_clear(nv as Vector2, 2.9, 3.0, 14.0, lines, String(o.region))
				if c != Vector2.INF:
					break
			if c != Vector2.INF:
				walks = wset
				break
		if c == Vector2.INF:
			report.append("no clear spot for %s's outpost" % id)
			continue
		var camp: Dictionary = Props.outpost(self, space, c, String(o.style))
		lights.append(camp.light)
		var f: Vector3 = camp.fire
		var seat: Vector3 = camp.seat
		anchors["@fire_" + id] = f + Vector3.UP * 0.2
		var look: Vector2 = o.get("look", Vector2(f.x + 8.0, f.z + 6.0))
		var dir := (look - Vector2(f.x, f.z)).normalized()
		anchors["@out_" + id] = f + Vector3(dir.x, 0.0, dir.y) * 12.0 + Vector3.UP * 1.2
		node_xz[id + "_fire"] = Vector2(f.x, f.z) + (walks[0] as Vector2)
		node_xz[id + "_seat"] = Vector2(seat.x, seat.z)
		node_xz[id + "_round"] = Vector2(f.x, f.z) + OUT_ROUND
		for i in 3:
			node_xz["%s_w%d" % [id, i + 1]] = Vector2(f.x, f.z) + (walks[i + 1] as Vector2)
		edges.append_array([[id + "_fire", id + "_seat"], [id + "_fire", id + "_round"], [id + "_round", id + "_w1"], [id + "_w1", id + "_w2"],
			[id + "_w2", id + "_w3"], [id + "_w3", id + "_fire"]])
		# the outpost's walk is claimed, so what is placed after the village keeps off it (the Singing Stones landed on
		# Perrin's round and he climbed over them: village_test, 23 Nov). A claim only, no terrain cut: TerrainStamp cuts a
		# site's ground DOWN to cut_y and skips any point already below it, so cut_y sits far above (a far-below one dug a pit).
		var claim := Rect2(Vector2(f.x, f.z), Vector2.ZERO).expand(Vector2(seat.x, seat.z))
		for i in 4:
			claim = claim.expand(Vector2(f.x, f.z) + (walks[i] as Vector2))
		WorldLanes.register_site("outpost_" + id, claim.grow(1.5), f.y, 1000.0, false)
		if id == "ione":                             # the seat across her fire, for whoever comes to it (iorweth_6)
			var s2 := Vector3(f.x + 0.15, 0.0, f.z - 1.9)
			s2.y = Props.ground(space, s2.x, s2.z)
			Props.log_seat(self, Transform3D(Basis(Vector3.UP, PI * 0.5 - 0.1), s2))
			node_xz["ione_seat2"] = Vector2(s2.x, s2.z)
			edges.append(["ione_w1", "ione_seat2"])
		if camp.has("block"):
			var b: Vector3 = camp.block
			anchors["@block_" + id] = b
			node_xz[id + "_block"] = Vector2(b.x, b.z - 0.85)
			edges.append_array([[id + "_fire", id + "_block"], [id + "_block", id + "_w3"]])
		outpost_at[id] = f
		# r34 flora: no grass through the camp wherever it settled (RealmFlora grows before the village;
		# secrets.gd flushes this queue after its own sites)
		(load("res://core/life/secrets/kit.gd") as GDScript).call("clear_flora", null, [Vector3(f.x, f.z, 4.2), Vector3(f.x + 2.4, f.z + 0.6, 4.2)])


## A round to split wood on before everyone else whose night has a `chop` in it, 0.85 m from where he stands (as Col's), on the floor there:
## the axe swung, chips flew and nothing stood in front of him.
func _chop_blocks(space: PhysicsDirectSpaceState3D, node_xz: Dictionary) -> void:
	var everyone := cast_all()
	for id: String in everyone:
		if anchors.has("@block_" + id):
			continue
		for steps: Array in ((everyone[id] as Dictionary).get("routines", {}) as Dictionary).values():
			for s: Dictionary in steps:
				if String(s.get("act", "")) == "chop" and s.get("face") is Vector2 and node_xz.has(s.at) and not anchors.has("@block_" + id):
					var from: Vector2 = node_xz[s.at]
					var at := from + ((s.face as Vector2) - from).normalized() * 0.85
					anchors["@block_" + id] = Props.block(self, space, at, float(nav.call("floor_at", at.x, at.y)))


## A spot near `near` whose `r`-metre disc is clear floor, `path_off` off every Realm path and out
## of every registered site.
func _find_clear(near: Vector2, r: float, path_off: float, camp_r := 15.0, lines: Array = [], region := "", strict := false) -> Vector2:
	var fallback := Vector2.INF            # the first spot whose ring is clear, if none has clear walks too
	var flat := 0.9 if region == "" else 2.2      # r34 outposts: each piece sits on its own ground (the walks are checked step by step)
	var rings: Array = [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0, 12.0, 15.0, 18.0]
	if region != "" or strict:
		rings.append_array([21.0, 24.0, 28.0])      # r34 outposts: a region's ground can be broken (the hermit: the Thornwood's trees are big)
	for ring: float in rings:
		var n := 1 if ring == 0.0 else (10 if ring < 19.0 else 16)
		for i in n:
			var a := TAU * float(i) / float(n) + ring
			var p := near + Vector2(cos(a), sin(a)) * ring
			if RealmLayout.path_dist(p) < path_off or not WorldLanes.site_at(p, r).is_empty() or _near_camp(p, camp_r):
				continue
			if region != "" and (not RealmLayout.BOUNDS.grow(-6.0).has_point(p) or String(RealmLayout.region_at(p.x, p.y).get("id", "")) != region or _near_slot(p)):
				continue
			var ok := true
			var lo := INF
			var hi := -INF
			for j in 9:
				var q := p if j == 0 else p + Vector2(cos(TAU * float(j) / 8.0), sin(TAU * float(j) / 8.0)) * r
				var y: float = nav.call("floor_at", q.x, q.y)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				if not bool(nav.call("clear", Vector3(q.x, y, q.y))) or y < -0.8:
					ok = false
					break
			if ok and hi - lo < flat:
				if fallback == Vector2.INF:
					fallback = p
				for ln: Array in lines:
					var a0: Vector2 = p + (ln[0] as Vector2)
					var a1: Vector2 = p + (ln[1] as Vector2)
					if region != "" or strict:
						# r34 outposts (and the hermit's camp): the walk must pass the network's own test (steps, water, props)
						var e0 := Vector3(a0.x, float(nav.call("floor_at", a0.x, a0.y)), a0.y)
						var e1 := Vector3(a1.x, float(nav.call("floor_at", a1.x, a1.y)), a1.y)
						if String(nav.call("_edge_ok", e0, e1)) != "":
							ok = false
							break
					var nseg := maxi(2, ceili(a0.distance_to(a1) / 0.35))
					for k in nseg + 1:
						var q2 := a0.lerp(a1, float(k) / float(nseg))
						if not bool(nav.call("clear", Vector3(q2.x, float(nav.call("floor_at", q2.x, q2.y)), q2.y))):
							ok = false
							break
					if not ok:
						break
			if ok and hi - lo < flat:
				return p
	if strict:
		print("REALM_VILLAGE camp near %s: no spot with clear walks, fallback %s" % [near, fallback])
	return fallback if region == "" else Vector2.INF       # r34 outposts: walks that hold, or none


## r34: too near a region's fire (RealmLayout.SLOTS "fire": the places agent's brazier; its built
## places are WorldLanes sites, the camps really planted are _near_camp's).
func _near_slot(p: Vector2) -> bool:
	for rid: String in RealmLayout.SLOTS:
		for sl: Dictionary in RealmLayout.SLOTS[rid]:
			if String(sl.kind) == "fire" and (sl.at as Vector2).distance_to(p) < 7.0:
				return true
	return false


## Near one of the encounter camps (EnemySpawner.REALM_CAMPS): a hermit there would be in the
## middle of a fight, and a site there would stop the camp from being placed.
func _near_camp(p: Vector2, r: float) -> bool:
	for c: Dictionary in EnemySpawner.REALM_CAMPS:
		var at: Vector3 = c.get("at", Vector3.INF)
		if Vector2(at.x, at.z).distance_to(p) < r:
			return true
	return false


# --- people -------------------------------------------------------------------------------------

## Hearthward's cast and the outposts' and Weirford's (west marches: village_cast_west_marches.gd), as one table.
static var _cast_all: Dictionary = {}


static func cast_all() -> Dictionary:
	if _cast_all.is_empty():
		_cast_all = Cast.cast().duplicate()
		_cast_all.merge(WestCast.cast())
		_cast_all.merge(Travellers.CAST)
		_cast_all.merge(WanderCast.CAST)           # the Late Ringer: present by his task's step
		_cast_all.merge(Towns.cast())
	return _cast_all


func _present(id: String) -> bool:
	var d: Dictionary = cast_all()[id]
	var when := String(d.get("when", ""))
	if when == "":
		return true
	return VState.test(when, VState.world(get_tree()), get_tree())


## Start making the meshes of the people who are always there (and the Watch's and the pilgrims'
## looks) on worker threads; the Realm starts it with the load and _prewarm_rigs() collects it.
static func warm_start() -> Dictionary:
	var warm: Array = []
	var everyone := cast_all()
	for id: String in everyone:
		var rd: Variant = (everyone[id] as Dictionary).get("rig")
		if rd is Dictionary and String((everyone[id] as Dictionary).get("when", "")) == "":
			var o: Dictionary = (rd as Dictionary).duplicate()
			o["name"] = id
			warm.append(o)
	for look: Dictionary in Watch.LOOKS:
		warm.append(look.duplicate())
	for look: Dictionary in RoamEvents.PILGRIMS:
		warm.append(look.duplicate())
	warm.append_array(WayfarerDB.rig_looks())         # the roads' people (core/life/wayfarers)
	warm = warm.filter(func(o: Dictionary) -> bool: return Rig.FolkModel.body_of(o) == &"")      # (an authored body has no mesh to build)
	return DwarfRig.warm_begin(warm, func() -> Node: return Rig.new(), Rig.SELF_V)


func _prewarm_rigs() -> void:
	var h: Dictionary = DwarfRig.warm_batches.get("village", {})
	if h.is_empty():
		h = warm_start()
	await DwarfRig.warm_finish(h, get_tree())
	# whoever comes later in the night, made once here and let go: their hats, shawls, aprons and shadows stay in the rigs' own caches, and
	# the frame they come in only hangs them on
	var everyone := cast_all()
	var made := {}
	var t := Time.get_ticks_msec()
	for id: String in everyone:
		var rd: Variant = (everyone[id] as Dictionary).get("rig")
		if rd is Dictionary and not _present(id) and not made.has(str(rd)):
			made[str(rd)] = true
			Rig.create((rd as Dictionary).duplicate()).free()
			if Time.get_ticks_msec() - t > 60:
				await Phys.frame(get_tree())       # (the loading screen draws)
				t = Time.get_ticks_msec()


var _gone: Array = []                  ## ids whose `when` no longer holds: freed by the 1 s tick once out of the wanderer's sight

## Who is due comes: all of them now while the world is built, else one a frame with room for it (_process).
func _spawn_present(now := false) -> void:
	var everyone := cast_all()
	for vid: String in villagers:          # (a `when` of the moment, "@...", is a bark's kind: never a reason to leave)
		if everyone.has(vid) and not _gone.has(vid) and not String((everyone[vid] as Dictionary).get("when", "")).contains("@") and not _present(vid):
			_gone.append(vid)
	for id: String in everyone:
		if villagers.has(id) or _coming.has(id) or not _present(id):
			continue
		var nm := String((everyone[id] as Dictionary).get("name", ""))
		if _gone.any(func(g: String) -> bool: return String((everyone[g] as Dictionary).get("name", "")) == nm):
			continue                               # his other self is still walking off in sight (Iorweth): once he is gone
		if now:
			_spawn(id)
		else:
			_coming.append(id)


func _spawn(id: String) -> void:
	var d: Dictionary = QuestWorld.override(id, cast_all()[id])
	if d.is_empty() or villagers.has(id) or not _present(id):
		return
	if d.has("camp") and not nav.call("has", String(d.home)):
		report.append("%s: camp not built, not spawned" % id)
		return
	var v: Node3D = VillagerScript.new()
	v.call("setup", id, d, self)
	add_child(v)
	villagers[id] = v
	v.call("begin", routine_for(id), true)


var _ph_lo := 1.0
var _ph_hi := 0.0                      ## the clock range (seconds) the cached phase name holds for: lo > hi = none yet
var _ph_name := ""


func _phase_name() -> String:
	if clock >= _ph_lo and clock < _ph_hi:
		return _ph_name                # (the phase of a cycle lasts minutes: its name is not rebuilt every frame)
	var f := clock / CYCLE
	var name_now := String(Cast.PHASES[0][1])
	var lo := -INF
	var hi := INF
	for p: Array in Cast.PHASES:
		if f >= float(p[0]):
			name_now = String(p[1])
			lo = float(p[0]) * CYCLE
		else:
			hi = float(p[0]) * CYCLE
			break
	_ph_lo = lo
	_ph_hi = hi
	_ph_name = name_now
	return name_now


## Every walk's floor heights read ahead (village_nav.gd), a sliver a tick (4 ms a frame under the cover lengthened the load):
## on the physics tick, where its rays may run with physics on its own thread.
func _physics_process(_delta: float) -> void:
	if _ready_done:
		(nav as VNav).warm(300)


func _process(delta: float) -> void:
	if not _ready_done:
		return
	_park_step(delta)
	var dt := delta * time_scale
	if time_scale == 1.0:
		# (30 Nov, NPC-2) the night clock's hour: it ran its own 600 s night here, two and a half to the folk's, the windows' and
		# the smoke's one; the shop's restock and the night-wards count its turns (`nights`)
		var c := Reg.clock * CYCLE
		if c < clock - CYCLE * 0.5:
			nights += 1
		clock = c
		dt = delta * CYCLE / Reg.NIGHT_LEN                 # (the lamps' fuel burns over the night it is)
	else:
		if clock + dt >= CYCLE:
			nights += 1
		clock = fposmod(clock + dt, CYCLE)
	var ph := _phase_name()
	if ph != phase:
		phase = ph
		for id: String in villagers:
			_pending[id] = true
	_mode_t -= delta
	if _mode_t <= 0.0:
		_mode_t = TickPhase.next(_mode_t, 1.0)
		var m := _mode_now()
		var hot := _danger_now()
		var race := HorseRace.line_at != Vector3.INF
		var all := m != mode or race != _race
		mode = m
		_race = race
		for id2: String in villagers:
			var was := _danger.has(id2)
			var now := hot.has(id2)
			if all or was != now:
				var rt := routine_for(id2, now)
				if rt != String((villagers[id2] as Node).get("routine")):
					_pending[id2] = true
				(villagers[id2] as Node).set("hurry", 1.9 if rt == "flee" else 1.0)      # (who takes no cover does not run about either)
		_danger = hot
		var cam := get_viewport().get_camera_3d()
		var left := false
		for gid: String in _gone.duplicate():
			var gv := villagers.get(gid) as Node3D
			var gd := cam.global_position.distance_to(gv.global_position) if gv != null and cam != null else INF
			if gd > 60.0 or (gd > 25.0 and not cam.is_position_in_frustum(gv.global_position + Vector3.UP)):      # (not the moment you turn your back on him)
				_gone.erase(gid)
				villagers.erase(gid)
				if gv != null:
					gv.queue_free()
				left = true
		if left:
			_spawn_present()
	if not _coming.is_empty():
		_come_t += delta
		if Staging.claim(self) or _come_t > COME_WAIT:
			_come_t = 0.0
			_spawn(_coming.pop_front())
	# a few a frame: at a change of phase all ~85 people began their next routine in one frame (each a walk planned over the
	# network, villager.gd _walk_to), every few minutes; the rest begin in the next frames
	var begun := 0
	for id: String in _pending.keys():
		var v: Node3D = villagers.get(id)
		if v == null:
			_pending.erase(id)
			continue
		if bool(v.call("busy")) or v.get("attend") != null:
			continue
		if begun >= BEGINS:
			break
		begun += 1
		_pending.erase(id)
		v.call("begin", routine_for(id))
	# lamps burn down (twice a second: a cycle is minutes) and ease toward lit / out (only the ones whose glow is moving)
	_lamp_acc += dt
	if _lamp_acc >= 0.5:
		for lid: String in _burning.keys():
			var l: Dictionary = lamps[lid]
			if float(l.want) > 0.5:
				l.fuel = float(l.fuel) - _lamp_acc / (CYCLE * 0.95)        # (_lamp_acc counts the clock's seconds: a lamp burns 0.95 of a night)
				if float(l.fuel) <= 0.0:
					l.want = 0.0
			else:
				_burning.erase(lid)
			_easing[lid] = true
		_lamp_acc = 0.0
	for lid: String in _easing.keys():
		var l: Dictionary = lamps[lid]
		var target := float(l.want) * (0.55 + 0.45 * clampf(float(l.fuel) * 4.0, 0.0, 1.0))
		if absf(float(l.lit) - target) > 0.002:
			l.lit = move_toward(float(l.lit), target, delta * 0.8)
			Props.set_lit(l, float(l.lit))
		elif float(l.want) < 0.5 or float(l.fuel) > 0.25:
			_easing.erase(lid)               # (settled; a burning lamp's target moves again only once its fuel is under a quarter)
	# the forge flare dies back after each strike
	if forge_flare:
		_flare = maxf(0.0, _flare - delta * 4.0)
		# the hearth keeps the forge warm between blows (it read near black under the grade)
		forge_flare.light_energy = 0.22 + 1.1 * _flare
		forge_flare.visible = true


## A villager past PARK_R from the camera does not process: he is stepped from here on his own far schedule (villager.gd:
## every fourth frame past 55 m, every sixteenth past 150 m, by his instance id) with the time saved up, exactly as his own
## _process stepped him that far out, without the calls a frame that only counted the time (the whole Realm's people,
## most of them far off). Back inside 55 m his own frames go on: the step that frame is that frame's (his own code drops
## the saved far time there too).
const PARK_R := 55.0                  ## (his own far stepping begins here: villager.gd _process)
const FAR16_R := 150.0                ## (and every sixteenth frame from here)
## The villagers in the dict's order and the clock (_park_t) at each one's last step while parked (-1: not parked): packed, since
## this walk runs over a quarter of the Realm's villagers every frame (a dict walk and two dict lookups a villager were most of its cost).
var _pv: Array[Object] = []
var _pacc := PackedFloat64Array()
var _park_t := 0.0


func _park_step(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _pv.size() != villagers.size():
		_park_list()
	var cp := cam.global_position
	var f := Engine.get_process_frames()
	_park_t += delta
	# a quarter of them a frame, each on his own fourth: the look at one who is only waiting was most of what he cost
	for i in range(f % 4, _pv.size(), 4):
		var o: Object = _pv[i]
		if o == null or not is_instance_valid(o):
			continue
		var v := o as Node3D
		var d2 := cp.distance_squared_to(v.global_position)
		var far := d2 > PARK_R * PARK_R
		if _pacc[i] < 0.0:
			if not (far and v.is_processing() and v.get(&"attend") == null):     # (talking, attend, is never this far)
				continue
			v.set_process(false)              # (he comes after the village in the frame: this frame is stepped from here)
			_pacc[i] = _park_t - delta
		elif v.is_processing():
			_pacc[i] = -1.0                   # woken by another hand: his own frames from here
			continue
		if not far:
			var since := _park_t - _pacc[i]
			_pacc[i] = -1.0                   # near again: his own frames from here
			v.set_process(true)
			v._process(since)
		elif d2 <= FAR16_R * FAR16_R or (f / 4 + i / 4) % 4 == 0:
			var since := _park_t - _pacc[i]
			_pacc[i] = _park_t
			v._process(since)


## (Re)list the villagers for _park_step; one already parked keeps his clock.
func _park_list() -> void:
	var kept := {}
	for i in _pv.size():
		if _pacc[i] >= 0.0 and is_instance_valid(_pv[i]):
			kept[_pv[i]] = _pacc[i]
	_pv.clear()
	_pacc.clear()
	for id: String in villagers:
		var v: Variant = villagers[id]
		var ok := is_instance_valid(v)
		_pv.append(v if ok else null)
		_pacc.append(float(kept.get(v, -1.0)) if ok else -1.0)


## The routine a villager follows now: the phase's, unless it rains (a "rain" routine), he is in danger (the tide, or a
## foe or a fight near him: "flee", into the Keg or his own door) or the race is on and he has a part in it ("race").
## `hot` is his own danger (default: as last measured).
func routine_for(id: String, hot: Variant = null) -> String:
	var v: Node = villagers.get(id)
	var d: Dictionary = v.get("data") if v else cast_all().get(id, {})
	var sch: Dictionary = d.get("schedule", {})
	var base := String(sch.get(phase, ""))
	var near: bool = _danger.has(id) if hot == null else bool(hot)
	var rts: Dictionary = d.get("routines", {})
	if (mode == "danger" or near) and rts.has("flee"):
		return "flee"
	if HorseRace.line_at != Vector3.INF and rts.has("race"):
		return "race"
	if mode == "rain" and sch.has("rain") and not base in d.get("all_weather", []):
		return String(sch.rain)
	return base


## "danger" while the Gloom tide is up (everyone); "rain" by the settlements' one rain rule (settle_clock.gd wet, on the
## registry's rain and a front's own); else "". A foe or a fight near one person is that person's danger (_danger_now).
func _mode_now() -> String:
	if _tide:
		return "danger"
	if _weather == null or not is_instance_valid(_weather):
		var w := get_parent().get_node_or_null("Wildlife") if get_parent() else null
		var wm: Variant = w.get_meta("weather") if w and w.has_meta("weather") else null
		_weather = wm if is_instance_valid(wm) else null        # (the meta can outlive its weather at a night's end)
	var rain := Reg.rain
	if _weather:
		var st: Variant = _weather.get("state")
		if st is Dictionary:
			rain = maxf(rain, float((st as Dictionary).get("rain", 0.0)))
	return "rain" if Clock.wet(rain, mode == "rain") else ""


## The villagers with a hollowed thing (alive, seen) within DANGER_R of them, or a fight within FRIGHT_R lately: each his own
## danger (30 Nov, NPC-2: the danger was measured only round Hearthward's green and hurried every villager in the Realm, Lastlight's
## 480 m off included, while a town's own people took no cover from a foe in their street). The foes are the index's awake ones
## and the resting ones near the camera (FoeIndex: not the whole group), measured once against every villager.
func _danger_now() -> Dictionary:
	var out := {}
	var now := Time.get_ticks_msec()
	var spots: Array[Vector3] = []
	var cam := get_viewport().get_camera_3d()
	var tree := get_tree()
	for n in FoeIndex.around(tree, cam.global_position if cam != null else Vector3.ZERO, 60.0):
		var e := n as Enemy
		if e != null and e.is_alive() and e.visible and not e.is_queued_for_deletion():
			spots.append(e.global_position)
	var live: Array = []
	for f: Array in _frights:
		if int(f[1]) > now:
			live.append(f)
	_frights = live
	if spots.is_empty() and _frights.is_empty():
		return out
	for id: String in villagers:
		var v := villagers[id] as Node3D
		if v == null or not is_instance_valid(v):
			continue
		var p := v.global_position
		for s: Vector3 in spots:
			if Vector2(s.x - p.x, s.z - p.z).length_squared() < DANGER_R * DANGER_R:
				out[id] = true
				break
		if not out.has(id):
			for f: Array in _frights:
				if (f[0] as Vector3).distance_squared_to(p) < FRIGHT_R * FRIGHT_R:
					out[id] = true
					break
	return out


func _fright(at: Vector3) -> void:
	if _frights.size() < 24:
		_frights.append([at, Time.get_ticks_msec() + FRIGHT_MS])


func _fright_at_player() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p != null:
		_fright(p.global_position)


# --- lamps ------------------------------------------------------------------------------------------

func _lamps_init() -> void:
	var on := VState.lamps()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for lid: String in lamps:
		var l: Dictionary = lamps[lid]
		if lid in on:
			l.want = 1.0
			l.fuel = rng.randf_range(0.35, 1.0)
			l.lit = 1.0
			_lamp_wake(lid)
		Props.set_lit(l, float(l.lit))


func _lamp_wake(lid: String) -> void:
	_burning[lid] = true
	_easing[lid] = true


func round_lamps() -> Array[String]:
	return VState.lamps()


func lamp_spot(lid: String) -> String:
	return String(lamp_spots.get(lid, ""))


func lamp_pos(lid: String) -> Vector3:
	return (lamps[lid] as Dictionary).pos if lamps.has(lid) else Vector3.INF


func lamp_needs(lid: String) -> bool:
	return lamps.has(lid) and (float(lamps[lid].want) < 0.5 or float(lamps[lid].fuel) < 0.5)


func light_lamp(lid: String) -> void:
	if not lamps.has(lid):
		return
	var l: Dictionary = lamps[lid]
	l.want = 1.0
	l.fuel = 1.0
	_lamp_wake(lid)
	Vfx.burst(l.pos, Color(1.0, 0.65, 0.3), {"count": 8, "life": 0.5, "speed": Vector2(0.3, 1.2), "size": 0.03, "gravity": -2.0, "spread": 90.0})


func _lit_count() -> int:
	var n := 0
	for lid: String in lamps:
		if float(lamps[lid].want) > 0.5:
			n += 1
	return n


# --- anchors and work events -----------------------------------------------------------------------

## The doorway behind a node people go in at (INF: none known; they are gone on the spot).
func door_of(node: String) -> Vector3:
	return doors.get(node, Vector3.INF)


func anchor(key: String) -> Vector3:
	return anchors.get(key, Vector3.INF)


func strike(v: Node3D) -> void:
	var at: Vector3 = v.call("work_at", "@anvil") + Vector3.UP * 0.03
	Vfx.burst(at, Color(1.0, 0.62, 0.22), {"count": 16, "life": 0.55, "speed": Vector2(1.5, 4.2), "size": 0.022, "gravity": -9.0, "spread": 75.0, "dir": Vector3.UP, "damping": 0.6})
	VAudio.play("anvil", at, -7.0, randf_range(0.96, 1.04))
	if String(v.get("id")) == "hild":
		_flare = 1.0                       # (the light over her anvil)


func quench(v: Node3D) -> void:
	var at: Vector3 = v.call("work_at", "@water")
	Vfx.burst(at + Vector3.UP * 0.05, Color(0.82, 0.84, 0.9, 0.45), {"count": 22, "life": 1.8, "speed": Vector2(0.3, 1.1), "size": 0.28, "gravity": 0.5, "spread": 25.0, "dir": Vector3.UP, "additive": false, "grow": 2.0})
	VAudio.play("quench", at, -8.0)


func grind_sparks(v: Node3D) -> void:
	var at: Vector3 = v.call("work_at", "@wheel")
	Vfx.burst(at, Color(1.0, 0.75, 0.35), {"count": 10, "life": 0.4, "speed": Vector2(2.0, 4.0), "size": 0.015, "gravity": -9.0, "spread": 25.0, "dir": Vector3(0, 0.3, -1).normalized()})


func chop(v: Node3D) -> void:
	var at: Vector3 = anchors.get("@block_" + String(v.get("id")), v.global_position)
	Vfx.burst(at, Color(0.6, 0.47, 0.32), {"count": 8, "life": 0.7, "speed": Vector2(1.0, 3.0), "size": 0.04, "gravity": -9.0, "spread": 60.0, "additive": false})
	VAudio.play("chop", at, -6.0, randf_range(0.92, 1.06))


## Jory at his stone: a hammer's tick on it, grey chips.
func dress(v: Node3D) -> void:
	var at: Vector3 = anchors.get("@block_" + String(v.get("id")), v.global_position)
	Vfx.burst(at, Color(0.56, 0.55, 0.52), {"count": 5, "life": 0.5, "speed": Vector2(0.8, 2.4), "size": 0.022, "gravity": -9.0, "spread": 55.0, "additive": false})
	VAudio.play("dress", at, -9.0, randf_range(0.9, 1.1))


func dig(v: Node3D) -> void:
	var at: Vector3 = anchors.get("@pit_" + String(v.get("id")), v.global_position - v.global_basis.z * 0.55)
	Vfx.burst(at + Vector3.UP * 0.1, Color(0.38, 0.31, 0.24), {"count": 10, "life": 0.8, "speed": Vector2(0.8, 2.2), "size": 0.05, "gravity": -9.0, "spread": 40.0, "dir": Vector3(1, 1, 0).normalized(), "additive": false})
	VAudio.play("dig", at, -8.0, randf_range(0.9, 1.05))


# --- talking ----------------------------------------------------------------------------------------

func talk(v: Node3D, by: Node) -> void:
	if talker == null or not bool(talker.call("start", v, by)):
		v.set("attend", null)


# --- restoration ------------------------------------------------------------------------------------

func _later_refresh() -> void:
	# the story director counts the brazier on the same signal: look once it has (in the physics window: its rays)
	await Phys.frame(get_tree())
	refresh(true, false)


## Check the world against what can come back; build and announce what just did. `now`: whoever is due stands there at once (in play they
## come one a frame: _spawn_present).
func refresh(announce := true, now := true) -> void:
	var fresh := VState.refresh(get_tree())
	for id: String in fresh:
		_apply(id, true)
		var ann: Dictionary = VState.data().announced
		if announce and not ann.has(id):
			ann[id] = true
			for r: Dictionary in Cast.RESTORE:
				if String(r.id) == id:
					Events.toast.emit(String(r.toast))
	if not fresh.is_empty():
		VState.save()
		(nav as VNav).forget()             # what was restored may stand on a walk: its floors are read again
	_spawn_present(now)
	for v: Node in villagers.values():
		v.call("relight")                      # (Odile's lantern, Wenna's candle: lit once their task is done)


func _apply(id: String, live := false) -> void:
	if overlays.has(id):
		return
	var space := get_world_3d().direct_space_state
	match id:
		"wrights_home":
			var h := Props.windows(self, "south", _shut.get("south") as Node3D)
			var xf := Props.cottage_xf("south")
			var c: Dictionary = Props.COTTAGES.south
			var l := Props.light(h, "WrightsWindow", xf * Vector3(-float(c.w) * 0.5 + float(c.w) * 0.72, 1.35, -float(c.d) * 0.5 - 0.7), Color(1.0, 0.58, 0.27), 0.55, 4.0)
			lights.append(l)
			overlays[id] = h
		"reed_home":
			overlays[id] = Props.windows(self, "reed", _shut.get("reed") as Node3D)
		"reed_roof":
			overlays[id] = Props.reed_roof(self, space)
		"well":
			if _well.has("open"):
				(_well.shut as Node3D).visible = false
				overlays[id] = _well.open
		"harrow_frame":
			overlays[id] = Props.harrow_frame(self, space)
		"harrow_roof":
			overlays[id] = Props.harrow_roof(self)
		"lamps_more", "lamps_all":
			overlays[id] = self
			if live:
				for lid: String in VState.lamps():
					var l2: Dictionary = lamps.get(lid, {})
					if not l2.is_empty() and float(l2.want) < 0.5:
						light_lamp(lid)
		_:
			overlays[id] = self
	if _well.has("open"):
		(_well.open as Node3D).visible = VState.restored("well")
		(_well.shut as Node3D).visible = not VState.restored("well")
