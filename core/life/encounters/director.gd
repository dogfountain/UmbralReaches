extends Node3D
## Encounters director (docs/LIFE_PLAN.md, system "encounters"): a night that pushes back.
##   tiers     the camps' pawns are scaled and dressed by region and progress (tiers.gd,
##             variants.gd) through EnemySpawner's kind/dress hooks; camps gain a mixed member
##   rest      killed roaming camps stay dead until you rest at a lit fire (stand in it a few
##             seconds, kindle one, or come back from being hollowed): then they refill
##   tide      every few minutes spent away from fires the Gloom tide rises: the sky darkens (an overlay, not
##             the grade), tide-born hunting packs come for you in waves; a lit fire breaks it (or it recedes)
##   ambushes  marked stretches of the roads: walk one and the hollowed rise from the verge ahead
##             and beside you (they take a moment to rise: you see them first)
##   elites    five named hollowed with bounties (elites.gd), notes on stakes and a board at the Crossing's
##             foot; paid once. Deeper Night: after the Ascended Warden the bell at the summit and the
##             Crossing's foot begins NG+ (bosses and seals reset, two tiers deeper, Umbral elites, cold tint)
## Fair: nothing of ours rises in a safe place (the haven, the tavern, the Holds, the towns: SpawnRules.SAFE),
## a building, light, water, on a way, a lip or a slope, or inside a rock (spot_ok); at most CAP enemies near
## the player for anything this adds; every attack keeps its telegraph. Cheap: one 4 Hz tick.
## State: Travel.system_state("encounters") = {ng, slain, looted, trophies, tides, ambushes}.

const TickPhase := preload("res://core/util/tick_phase.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const Elites := preload("res://core/life/encounters/elites.gd")
const EliteKit := preload("res://core/life/encounters/elite_kit.gd")
const Hud := preload("res://core/life/encounters/encounter_hud.gd")
const Post := preload("res://core/life/encounters/bounty_post.gd")
const Bell := preload("res://core/life/encounters/deeper_bell.gd")
const Guardians := preload("res://core/life/encounters/guardians.gd")
const Pilgrim := preload("res://core/enemy/pilgrim.gd")
const Synth := preload("res://core/vfx/synth.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const AmbushSites := preload("res://core/life/encounters/ambush_sites.gd")
const Staging := preload("res://core/life/encounters/staging.gd")
const AmbushPrep := preload("res://core/life/encounters/ambush_prep.gd")

const TICK := 0.25
const CAP := 12                    ## most enemies near the player that tides/ambushes/elites add to
const CAP_R := 38.0
const HAVEN_C := Vector2(4.0, 36.0)
const HAVEN_R := 34.0              ## Hearthward and the spawn clearing: nothing of ours spawns in it
## r34: the Rooted Holds' clearing is safe-ish too (no tide, no ambush, nothing of ours rises in it)
const HOLDS_C := Vector2(-250.0, 1.0)
const HOLDS_R := 21.0
## r34: an ambush laid on purpose (as well as the planned ones along every way): Corvin's Mere's
## causeway, half-way over the water, where the drowned climb up out of the mere.
const FIXED_AMBUSHES := [{"at": Vector2(144.6, 152.5), "dir": Vector2(0.23, 0.97), "path": "mere_causeway"}]
const TIDE_EVERY := 330.0          ## seconds away from fires before a tide (fewer as tiers climb)
const TIDE_MIN := 200.0
const TIDE_WARN := 25.0
const TIDE_MAX := 150.0            ## a tide recedes on its own after this
const TIDE_WAVE := 36.0
const TIDE_WAVES := 3
const TIDE_DY := 6.0               ## a hunter rises within this of the wanderer's height (not on a cliff over him)
const SAFE_STAND := 1.5            ## seconds in a lit fire that break a tide
const REST_STAND := 3.0            ## seconds in a lit fire that count as a rest
const AMBUSH_R := 6.0
const AMBUSH_CD := 360.0
const AMBUSH_GAP := 75.0           ## at least this long between any two ambushes
const AMBUSH_RETRY := 1.0          ## a site with nowhere fair to rise just here looks again this soon, a few steps on
const FIRE_CLEAR := 20.0           ## a named one's ground is this far from a brazier, lit or not (its light reaches 17 at its best)
const CAMP_CLEAR := 14.0           ## ...and a searched one this far from a camp
const ELITE_NEAR := 72.0
const ELITE_FAR := 95.0
## The bell: beside the Crossing's foot (candidates in order) and on the summit platform (the far north-east: Endgame).
const BELLS := [[Vector3(3.4, 0.0, 2.0) + Endgame.O, Vector3(3.0, 0.0, 0.5) + Endgame.O, Vector3(-3.4, 0.0, 1.5) + Endgame.O],
	[Vector3(-4.5, 27.35, -80.0) + Endgame.O, Vector3(4.5, 27.35, -80.0) + Endgame.O]]
const BOARD := Vector2(3.5, 10.5)  ## the bounty board, beside north_lane on the way out of the village
const BRAZIER_NAMES := ["StairFoot", "Shrine", "Landing", "Threshold"]

var root: Node3D
var spawner: EnemySpawner
var hud: Hud
var state: Dictionary
var ready_done := false

var tide_clock := 0.0              ## seconds spent away from fires since the last tide/rest
var tide_on := false
var tide_age := 0.0
var _waves := 0
var _warned := false
var hunters: Array = []           ## Enemy (may hold freed ones until _prune)
var _motes: GPUParticles3D

var _lit_t := 0.0
var _rest_armed := false
var _rest_at := Vector3.INF

var ambushes: Array[Dictionary] = []
var ambushers: Array = []
var _sprung: Dictionary = {}       ## the ambush being sprung: its risers built ahead (ambush_prep.gd)
var _ambush_gap := 30.0

var haunts: Dictionary = {}        ## elite id -> Vector3 (on the ground)
var elite_nodes: Dictionary = {}   ## elite id -> Enemy
var posts: Array[Node3D] = []
var bells: Array[Node3D] = []

const SWEEP := 8                   ## steps between two looks for foes left behind (_left_behind)
var _sweep := 0
var _acc := 0.0
var _player: Player
var _space: PhysicsDirectSpaceState3D
var guardians: Guardians                ## r31: the mini-bosses at points of interest (guardians.gd)
var _cap: CapsuleShape3D


func _ready() -> void:
	name = "Encounters"
	_acc = TickPhase.first(self, TICK)     # its 4 Hz step on frames of its own (tick_phase.gd)
	Synth.prewarm()   # combat sounds built behind the load screen, not on the first hit
	# the root leaves the tree only when the app closes (after every scene node's _exit_tree):
	# drop the combat sound caches then, not on a scene change (they would be rebuilt)
	var rel := Callable(Synth, &"release")
	if not get_tree().root.tree_exiting.is_connected(rel):
		get_tree().root.tree_exiting.connect(rel)
		get_tree().root.tree_exiting.connect(Callable(load("res://core/vfx/staff_sfx.gd"), &"release"))
	state = Travel.system_state("encounters")
	for k: String in ["slain", "looted", "trophies"]:
		if not (state.get(k) is Dictionary):
			state[k] = {}
	if not state.has("ng"):
		state["ng"] = 0
	for t: Variant in (state.trophies as Dictionary).keys():     # (30 Nov, SYS-6: four bounties' trophies were never made;
		if ItemDB.DEFS.has(String(t)):                             # they are charms now, and a save that earned one gets it)
			Travel.give(String(t), 1 - mini(1, Travel.count(String(t))), false)
			(state.trophies as Dictionary).erase(t)
	hud = Hud.new()
	add_child(hud)
	hud.set_deeper(ng())
	Events.enemy_killed.connect(_on_killed)
	Events.brazier_kindled.connect(func(_b: Node3D) -> void: rest("kindled"))
	Events.respawned.connect(func(_at: Vector3) -> void: rest("hollowed"))
	Events.boss_engaged.connect(_on_boss)


func ng() -> int:
	return int(state.get("ng", 0))


## Called by encounters.gd once the Realm's ground exists (may also be called by tests).
func setup(world: Node3D) -> void:
	root = world
	_space = get_world_3d().direct_space_state
	spawner = root.get_node_or_null("EnemySpawner") as EnemySpawner
	EnemySpawner.kind_hook = _kind_hook
	EnemySpawner.dress_hook = _dress_hook
	EnemySpawner.hold_for_rest = true
	_place_bells()
	guardians = Guardians.new()
	guardians.director = self
	add_child(guardians)
	_motes = _make_motes()
	add_child(_motes)
	if spawner:
		if spawner.planted_done:
			_after_planted()
		else:
			spawner.planted.connect(_after_planted, CONNECT_ONE_SHOT)
	# the ambushes, the elites' haunts and their notices go on the ground as it ends up (TerrainStamp.settle and the
	# places built after this module move it and claim it)
	var t0 := Time.get_ticks_msec()
	while is_inside_tree() and root.is_inside_tree() and not root.has_meta("realm_done") and Time.get_ticks_msec() - t0 < Phys.BUILD_WAIT_MS:
		await get_tree().process_frame
	# (and once the camps and the rares stand on it: the haunts and the ambushes keep off both)
	while is_inside_tree() and is_instance_valid(spawner) and spawner._realm and not spawner.settled and Time.get_ticks_msec() - t0 < Phys.BUILD_WAIT_MS:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	_place_elites()
	guardians.refresh_sites()
	_plan_ambushes()
	_place_posts()
	Events.quest_changed.connect(_on_quest)
	ready_done = true
	print("ENCOUNTERS ready: ng %d, depth %d, %d ambush sites, %d elites (%s), %d posts" % [ng(), Tiers.night_depth(),
		ambushes.size(), haunts.size(), ", ".join(haunts.keys()), posts.size()])


func _exit_tree() -> void:
	EnemySpawner.hold_for_rest = false


# --- tiers through the spawner hooks ------------------------------------------------------------

func _kind_hook(slot: Dictionary) -> Variant:
	if String(slot.get("seal", "")) != "" or String(slot.get("key", "")).begins_with("enc"):
		return null
	var at: Vector3 = slot.at
	var tier := Tiers.tier_at(at)
	if tier < 3:
		return null
	var key := String(slot.key)
	var n := int(slot.get("enc_n", 0))
	if Tiers.roll(key, 61 + n) < 0.12 * float(tier - 2):
		return Tiers.script_for(Tiers.extra_kind(at, key + str(n)))
	return null


func _dress_hook(pawn: Node, slot: Dictionary) -> void:
	var at: Vector3 = slot.at
	var n := int(slot.get("enc_n", 0))
	slot["enc_n"] = n + 1
	var tier := Tiers.tier_at(at)
	Tiers.scale_stats(pawn, tier)
	var v := String(slot.get("variant", ""))      # r34: a camp's (or its region's) own look wins
	if v == "":
		v = Tiers.pick_variant(at, String(slot.key), n)
	if v != "":
		Variants.pre(pawn, v)
		pawn.ready.connect(Variants.dress.bind(pawn, v), CONNECT_ONE_SHOT)


## Camps planted before this module loaded: scale and dress the live pawns, then add mixed members.
func _after_planted() -> void:
	if spawner == null or not is_instance_valid(spawner):
		return
	var slots: Array = spawner.slots()
	var camps := {}
	for slot: Dictionary in slots:
		var pawn: Variant = slot.pawn
		if is_instance_valid(pawn) and not (pawn as Node).has_meta(&"enc_tier"):
			var tier := Tiers.tier_at(slot.at)
			Tiers.scale_live(pawn, tier)
			# r34: a pawn the spawner already dressed in its camp's regional look keeps it
			var v := "" if (pawn as Node).has_meta(&"enc_variant") else Tiers.pick_variant(slot.at, String(slot.key), 0)
			if v != "":
				Variants.pre(pawn, v)
				Variants.dress(pawn, v)
				var hp_bar: MeshInstance3D = (pawn as Enemy)._hp_bar
				if hp_bar != null:
					hp_bar.set_instance_shader_parameter(&"segments", Enemy.hp_segments((pawn as Enemy).max_hp))
			slot["enc_n"] = 1
		var ck := String(slot.key).get_slice("#", 0)
		if String(slot.get("seal", "")) == "" and not ck.begins_with("enc") and not camps.has(ck):
			camps[ck] = slot.at
	var added := 0
	var rolled := 0
	for ck: String in camps:
		var at: Vector3 = camps[ck]
		var t := Tiers.info(Tiers.tier_at(at))
		if Tiers.roll(ck, 7 + ng()) >= float(t.extra):
			continue
		rolled += 1
		var spot := _ground_near(at, 3.0)
		if spot == Vector3.INF:
			continue
		var kind := Tiers.extra_kind(at, ck)
		spawner.add_slot(spot, Tiers.script_for(kind), "enc_mix_%s#0" % ck)
		added += 1
	print("ENCOUNTERS camps: %d slots in %d roaming camps; %d drew a mixed member, %d placed" % [slots.size(), camps.size(), rolled, added])


# --- the tick -----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:     # (the clock on the physics tick: its steps raise foes on ground found by ray)
	if not ready_done:
		return
	_acc += delta
	if _acc < TICK:
		return
	step(_acc)
	_acc = 0.0


## One director step of `dt` seconds (tests call this directly with large steps).
func step(dt: float) -> void:
	_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if _player == null:
		return
	var pos := _player.global_position
	var lit := LightGrid.is_lit(pos)
	_rest_tick(dt, pos, LightGrid.is_fire(pos))      # r30: only a fire rests or breaks a tide, not a ward
	_tide_tick(dt, pos, lit)
	_ambush_tick(dt, pos, lit)
	var may_build := guardians == null or not guardians.tick(pos)     # one guardian or elite built a tick at most
	_elite_tick(pos, may_build)
	_prune(pos)
	if _motes:
		_motes.global_position = pos + Vector3.UP * 2.0
		_motes.emitting = tide_on or ng() > 0
		_motes.amount_ratio = 1.0 if tide_on else 0.3


func _busy_fight() -> bool:
	return get_tree().get_nodes_in_group(&"boss_arena").any(func(a: Node) -> bool: return (a as BossArena)._active)


## Hearthward, its tavern, the Rooted Holds and the towns: no tide gathers here and nothing of ours rises in them.
func _in_haven(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(HAVEN_C) < HAVEN_R or SpawnRules.safe_at(Vector2(p.x, p.z)) != ""


# --- rest ---------------------------------------------------------------------------------------

func _rest_tick(dt: float, pos: Vector3, lit: bool) -> void:
	if lit:
		_lit_t += dt
		if _rest_armed and _lit_t >= REST_STAND:
			rest("stood")
		if tide_on and _lit_t >= SAFE_STAND:
			end_tide(true)
	else:
		_lit_t = 0.0
		if not _rest_armed and (_rest_at == Vector3.INF or pos.distance_to(_rest_at) > 25.0):
			_rest_armed = true


## A rest at a fire: the camps refill, any tide breaks, the tide clock starts over, and (standing
## in it) the fire becomes the checkpoint.
func rest(why: String) -> int:
	if why == "stood" and _player:
		var b := Brazier.lit_at(get_tree(), _player.global_position)
		if b:
			b.remember(_player)
	_rest_armed = false
	_rest_at = _player.global_position if _player else Vector3.INF
	tide_clock = 0.0
	_warned = false
	if tide_on:
		end_tide(true)
	var n := 0
	if spawner and is_instance_valid(spawner):
		n = spawner.refill(24.0)
	if n > 0 and why != "hollowed":
		Events.toast.emit("You rest by the fire. Out in the dark, the hollowed gather again.")
	return n


# --- the Gloom tide -----------------------------------------------------------------------------

func tide_period() -> float:     # shorter the deeper the night is where the wanderer stands (Tiers.depth_at, 30 Nov)
	var depth := Tiers.depth_at(_player.global_position) if _player != null and is_instance_valid(_player) else Tiers.night_depth()
	return maxf(TIDE_MIN, TIDE_EVERY - 22.0 * float(depth))


func _tide_tick(dt: float, pos: Vector3, lit: bool) -> void:
	if tide_on:
		tide_age += dt
		hud.status("THE GLOOM TIDE  ·  reach a lit fire")
		for h in hunters:
			if is_instance_valid(h) and h.is_alive():
				h.home = pos                     # they track you: their leash is wherever you are
		if _waves < TIDE_WAVES and tide_age >= float(_waves) * TIDE_WAVE:
			_wave(pos)
		if tide_age >= TIDE_MAX:
			end_tide(false)
		return
	if lit or _busy_fight() or _in_haven(pos) or _shut_in(pos):
		hud.set_tide(0.0)                        # the clock stands: the warning's dark lifts with it
		return
	hud.set_tide(0.25 if _warned else 0.0)
	tide_clock += dt
	var left := tide_period() - tide_clock
	if left <= TIDE_WARN and not _warned:
		_warned = true
		Events.toast.emit("The dark thickens. A Gloom tide is coming: find a fire.")
	if left <= 0.0:
		start_tide()


## Nowhere a pack could come at you: the Ossuary, down the Well, a cave or a hall under the land.
static func _shut_in(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	return RealmLayout.in_ossuary(p) or q.distance_to(RealmLayout.WELL_C) < RealmLayout.WELL_R or p.y < RealmLand.height_at(q.x, q.y) - 3.0


func start_tide() -> void:
	if tide_on:
		return
	tide_on = true
	tide_age = 0.0
	_waves = 0
	state["tides"] = int(state.get("tides", 0)) + 1
	hud.set_tide(1.0)
	hud.banner("THE GLOOM TIDE RISES", "They are hunting you. Reach a lit fire.")
	if _player:
		Sfx.play_stream(Synth.get_stream("roar"), _player.global_position + Vector3(0, 6, -18), 2.0, 0.42)
		Sfx.play_stream(Synth.get_stream("roar"), _player.global_position + Vector3(14, 6, 12), -2.0, 0.36)
	Events.gloom_tide.emit(true)


## `safe`: broken at a fire (the hunters burn away); else it recedes (they melt into the dark).
func end_tide(safe: bool) -> void:
	if not tide_on:
		return
	tide_on = false
	tide_clock = 0.0
	_warned = false
	hud.set_tide(0.0)
	hud.status("")
	hud.banner("THE TIDE BREAKS ON THE FIRE" if safe else "THE TIDE RECEDES", "" if safe else "For now.")
	for h in hunters:
		if is_instance_valid(h) and h.is_alive():
			_unmake(h)
	hunters.clear()
	Events.gloom_tide.emit(false)
	Travel.save_soon()


func _wave(pos: Vector3) -> void:
	_waves += 1
	var tier := clampi(Tiers.tier_at(pos) + 1, 0, Tiers.top())
	var want := 0 if _busy_fight() else mini(2 + (1 if tier >= 2 else 0) + (1 if _waves >= 2 and tier >= 3 else 0), room(pos))   # a wave due in a great one's fight is spent, not raised
	var pool: Array = Tiers.REGION_POOL.get(Tiers.region_id(pos), ["wretch", "crawler"])
	var base := randf() * TAU
	var spots: Array[Vector3] = []
	for i in want * 10:                     # (water, ways, lips, rocks and sites refuse many tries: a pack still comes)
		if spots.size() >= want:
			break
		var a := base + randf_range(-0.9, 0.9) + float(i % 2) * PI
		var d := randf_range(19.0, 28.0)
		var spot := _ground_at(pos + Vector3(cos(a) * d, 0.0, sin(a) * d), pos.y + 30.0)
		if spot != Vector3.INF and absf(spot.y - pos.y) < TIDE_DY and spot_ok(spot):
			spots.append(spot)
	if not spots.is_empty() and _waves == 1:
		Events.toast.emit("Something is coming through the dark.")
	var wave := _waves                      # one hunter a frame, as the ambushes rise (2-5 in one frame was an 8-15 ms hitch)
	for k in spots.size():
		if k > 0:
			await Phys.frame(get_tree())
			if not is_inside_tree() or not tide_on:
				return
		var e := _make(String(pool[(k + wave) % pool.size()]), spots[k], tier, "deeper" if ng() > 0 else "tideborn")
		if e == null:
			continue
		e.set_meta(&"enc_hunter", true)
		e.set_meta(&"enc_spawn", spots[k])      # where it rose (tests judge that ground: it is walking at you by now)
		e.chase_range = 70.0
		e.hunt_leash = 999.0
		e.sleep_range = 90.0
		e.home = pos
		hunters.append(e)


# --- ambushes -----------------------------------------------------------------------------------

## The road ambushes: where the land suggests one (AmbushSites: fords, causeways, cuttings, ruins, woods, blind
## bends and crests), clear of the fires and the safe places, plus the ones laid on purpose (FIXED_AMBUSHES).
func _plan_ambushes() -> void:
	var keep_off: Array[Vector2] = [Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z), Vector2(RealmLayout.OSSUARY_GATE.x, RealmLayout.OSSUARY_GATE.z),
		RealmLayout.HENGE_STAIR_FOOT]
	for n: String in BRAZIER_NAMES:
		keep_off.append(n_at(n))
	for b in get_tree().get_nodes_in_group(Groups.BRAZIER):
		keep_off.append(Vector2((b as Node3D).global_position.x, (b as Node3D).global_position.z))
	for rid: String in RealmLayout.SLOTS:                 # r34: the new regions' fires
		for sl: Dictionary in RealmLayout.SLOTS[rid]:
			if String(sl.kind) == "fire":
				keep_off.append(sl.at)
	keep_off.append(HOLDS_C)
	# the named ones' own fights: the guardians' floors, the elites' and the rares' haunts
	for s: Dictionary in guardians.sites:
		keep_off.append(Vector2((s.at as Vector3).x, (s.at as Vector3).z))
	for at: Vector3 in haunts.values() + _rare_haunts():
		keep_off.append(Vector2(at.x, at.z))
	# where people walk (the village's networks: the towns, the outposts, the travellers on the road)
	var village := root.get_node_or_null("Village")
	var vnav: Variant = village.get("nav") if village != null else null
	if vnav is Object and (vnav as Object).get("nodes") is Dictionary:
		for q: Variant in ((vnav as Object).get("nodes") as Dictionary).values():
			if q is Vector3 and SpawnRules.safe_at(Vector2((q as Vector3).x, (q as Vector3).z)) == "":
				keep_off.append(Vector2((q as Vector3).x, (q as Vector3).z))
	ambushes = AmbushSites.plan_stored(_space, keep_off, _ground_at, spot_ok)
	for f: Dictionary in FIXED_AMBUSHES:
		var c := AmbushSites.fixed_spot(f, _ground_at, spot_ok)
		var g := _ground_at(Vector3(c.x, 0, c.y), RealmLand.height_at(c.x, c.y) + 3.0)  # (30 Nov: from 90 m a ray met arches and roofs first)
		if g == Vector3.INF:
			push_warning("Encounters: no ground for the fixed ambush on %s" % f.path)
			continue
		ambushes = ambushes.filter(func(s: Dictionary) -> bool: return Vector2(s.at.x, s.at.z).distance_to(c) > 30.0)
		ambushes.append({"at": g, "dir": f.dir, "cd": 0.0, "path": String(f.path), "why": String(f.get("why", "causeway"))})


func _rare_haunts() -> Array:
	var r: Variant = spawner.rares if is_instance_valid(spawner) else null
	return (r.haunts as Dictionary).values() if is_instance_valid(r) else []


func n_at(n: String) -> Vector2:
	var b := root.get_node_or_null("Zone/Braziers/" + n) as Node3D if root else null
	return Vector2(b.global_position.x, b.global_position.z) if b else Vector2(1e6, 1e6)


func _ambush_tick(dt: float, pos: Vector3, lit: bool) -> void:
	_ambush_gap = maxf(0.0, _ambush_gap - dt)
	for s: Dictionary in ambushes:
		s.cd = maxf(0.0, float(s.cd) - dt)
	AmbushPrep.step(ambushes, pos, self, int(state.get("ambushes", 0)), _make)     # the nearest site's risers, built ahead
	if tide_on or lit or _ambush_gap > 0.0 or _busy_fight() or hud.elite_shown():      # (its bar is up: an elite or a guardian fights)
		return
	# a horse's gallop covers the trigger ring in a breath: the ring reaches as far as the headlight
	# a rider would have had on foot (it grows with the pace past a jog)
	var pace := Vector2(_player.velocity.x, _player.velocity.z).length() if _player else 0.0
	var reach := AMBUSH_R + maxf(0.0, pace - 5.0)
	for s: Dictionary in ambushes:
		if float(s.cd) > 0.0:
			continue
		var at: Vector3 = s.at
		if Vector2(pos.x - at.x, pos.z - at.z).length() < reach and absf(pos.y - at.y) < 4.0:
			trigger_ambush(s)
			return


func trigger_ambush(s: Dictionary) -> int:
	_sprung = s
	_ambush_gap = AMBUSH_RETRY                   # spent (below) only when something rises
	var pos := _player.global_position if _player else (s.at as Vector3)
	var tier := Tiers.tier_at(pos)
	var want := mini(2 + (1 if tier >= 2 else 0) + (1 if tier >= 4 else 0), room(pos))
	if want <= 0:
		return 0
	var fwd := Vector3(_player.velocity.x, 0, _player.velocity.z) if _player else Vector3.ZERO
	if fwd.length() < 0.5:
		fwd = Vector3((s.dir as Vector2).x, 0, (s.dir as Vector2).y)
	fwd = fwd.normalized()
	var lead := maxf(1.0, (Vector2(_player.velocity.x, _player.velocity.z).length() if _player else 0.0) / 5.0)   # a gallop is met further on
	var pool: Array = AmbushSites.kinds(Tiers.REGION_POOL.get(Tiers.region_id(pos), ["wretch"]))
	var made := 0
	var later: Array = []                    # [kind, spot, variant] of the ones that rise in the next frames
	for spot in AmbushSites.rise_spots(pos + Vector3(fwd.x, 0.0, fwd.z) * 10.0 * (lead - 1.0), Vector2(fwd.x, fwd.z), _ground_at, spot_ok):
		if made + later.size() >= want:
			break
		var n := made + later.size()
		var kind := String(pool[n % pool.size()])
		var rv := Tiers.region_variant(spot, kind)     # r34: the mere's drowned climb out drowned
		var look := rv if rv != "" else Tiers.pick_variant(spot, "amb%d" % n, int(state.get("ambushes", 0)))
		if made > 0:
			later.append([kind, spot, look])     # one a frame (frame pacing, 16 Nov: 2-4 foes built at once, ~2-3 ms each)
			continue
		if _rise(kind, spot, tier, look) != null:
			made += 1
	if not later.is_empty():
		_rise_later(later, tier)
		made += later.size()
	if made > 0:
		s.cd = AMBUSH_CD
		_ambush_gap = AMBUSH_GAP
		state["ambushes"] = int(state.get("ambushes", 0)) + 1
		hud.banner("AMBUSH", AmbushSites.line(Tiers.region_id(pos), String(s.path), String(s.get("why", ""))), Color(1.0, 0.55, 0.4))
		Sfx.play_stream(Synth.get_stream("growl"), pos + fwd * 8.0, 2.0, 0.6)
	return made


## One of an ambush: it rises asleep (a breath to see it), wakes 0.9 s later.
func _rise(kind: String, spot: Vector3, tier: int, look: String) -> Enemy:
	var e := AmbushPrep.next(_sprung)               # built ahead at the site (ambush_prep.gd), else built now
	if e != null:
		AmbushPrep.place(e, spot)
		SpellFx.rift_in(spot)
	else:
		e = _make(kind, spot, tier, look)
	if e == null:
		return null
	e.set_meta(&"enc_ambush", true)
	e.sleep()                            # they rise first: a breath to see them
	var eid := e.get_instance_id()
	get_tree().create_timer(0.9, false, true).timeout.connect(func() -> void:
		var e2 := instance_from_id(eid) as Enemy
		if e2 != null:
			e2.wake())
	Vfx.burst(spot + Vector3.UP * 0.2, Color(0.12, 0.09, 0.08, 0.9), {"count": 22, "life": 0.9, "speed": Vector2(1.0, 3.0), "size": 0.12, "gravity": -6.0, "additive": false, "radius": 0.5})
	ambushers.append(e)
	return e


func _rise_later(plan: Array, tier: int) -> void:
	for r: Array in plan:
		await Phys.frame(get_tree())
		if not is_inside_tree():
			return
		_rise(String(r[0]), r[1] as Vector3, tier, String(r[2]))


# --- elites -------------------------------------------------------------------------------------

func _place_elites() -> void:
	haunts.clear()
	for id: String in Elites.ids(ng()):
		var wade := float((Elites.ELITES[id] as Dictionary).get("wade", SpawnRules.WADE))
		for c: Vector2 in Elites.ELITES[id].haunt:
			var g := _land_at(c)
			if g != Vector3.INF and _clear_of_fires(c) and spot_ok(g, true, wade):
				haunts[id] = g
				break
		if not haunts.has(id):
			var g := _search(Elites.ELITES[id].haunt[0], 21.0, true, wade)
			if g != Vector3.INF:
				haunts[id] = g
		if not haunts.has(id):
			push_warning("Encounters: no clear haunt for elite %s" % id)
			var hc: Vector2 = Elites.ELITES[id].haunt[0]
			PlacementLog.skip("encounters", "haunt_" + id, Vector3(hc.x, 0, hc.y), "no clear haunt")


## Put down, or (Hobb) let in at his mother's door and never on the road again.
func slain(id: String) -> bool:
	return (state.slain as Dictionary).has(id) or (id == "hobb" and (load("res://core/story/quest_book.gd") as GDScript).pick("three_knocks") == "open")


## Hobb let in by his mother's fire is gone from the road, also where he already stood waiting on it.
func _on_quest(id: String, _step: int, _done: bool) -> void:
	if id != "three_knocks" or not slain("hobb"):
		return
	var h: Variant = elite_nodes.get("hobb")
	if h != null and is_instance_valid(h) and (h as Enemy).is_alive():
		_unmake(h as Enemy, false)
		_unmake_summons("hobb")
		elite_nodes.erase("hobb")


func _elite_tick(pos: Vector3, may_build := true) -> void:
	var near: Enemy = null
	var near_d := 18.0
	for id: String in haunts:
		var at: Vector3 = haunts[id]
		var ev: Variant = elite_nodes.get(id)
		var e: Enemy = null
		if ev != null and is_instance_valid(ev):
			e = ev as Enemy
		elif ev != null:
			elite_nodes.erase(id)
		var d := pos.distance_to(at)
		var rise := d < ELITE_NEAR and not LightGrid.is_lit(at) and not _busy_fight()
		if e == null:      # built where the old rule did if the builder has not built it ahead (staging.gd)
			if may_build and not slain(id) and rise:
				spawn_elite(id)
				may_build = false
			continue
		if Staging.waits(e, rise):
			continue
		var de := pos.distance_to(e.global_position)
		if d > ELITE_FAR and de > ELITE_FAR and not Staging.finishing(e, de):
			if not Staging.stand_down([e]):      # untouched: waiting again where it stands; else back to its haunt, healed
				_unmake(e, false)
				_unmake_summons(id)
				elite_nodes.erase(id)
			continue
		Staging.tend(e, de)
		if e.is_alive() and de < near_d and (e._state != Enemy.IDLE or e.hp < float(e.max_hp)):
			near = e
			near_d = de
	var guard: Enemy = guardians.shown(pos) if guardians and near == null else null
	if near:
		hud.show_elite(Elites.title(String(near.get_meta(&"elite_id")), near.has_meta(&"enc_umbral")), near.hp, float(near.max_hp))
	elif guard:
		hud.show_elite(Guardians.title(guard), guard.hp, float(guard.max_hp))
	elif hud.elite_shown():
		hud.hide_elite()


func spawn_elite(id: String) -> Enemy:
	if not haunts.has(id) or slain(id):
		return null
	var d: Dictionary = Elites.ELITES[id]
	var e := (load(String(d.script)) as GDScript).new() as Enemy
	EliteKit.scale(e, Tiers.tier_at(haunts[id]), ng() > 0)
	e.set_meta(&"display_name", Elites.title(id, ng() > 0))   # r33: Enemy.display_name()
	root.add_child(e)
	e.global_position = haunts[id] + Vector3.UP * 0.05
	e.home = haunts[id]
	elite_nodes[id] = e
	return e


func _on_killed(e: Node) -> void:
	if e == null or not e.has_meta(&"elite_id"):
		return
	var id := String(e.get_meta(&"elite_id"))
	if slain(id):
		return
	(state.slain as Dictionary)[id] = true
	var d: Dictionary = Elites.ELITES.get(id, {})
	var ash := int(d.get("ash", 20)) * (2 if ng() > 0 else 1)
	Travel.give("grave_ash", ash, false)
	var loot := String(d.get("loot", ""))
	var got := ""
	if loot != "" and not (state.looted as Dictionary).has(loot):
		(state.looted as Dictionary)[loot] = true
		Travel.give(loot, 1, false)               # (every elites.gd LOOT id is an ItemDB charm: SYS-6)
		got = String(Elites.LOOT.get(loot, {}).get("name", loot))
	hud.banner("BOUNTY: " + Elites.title(id, e.has_meta(&"enc_umbral")).to_upper(),
		"%d grave ash%s" % [ash, ("  ·  " + got) if got != "" else ""], Color(1.0, 0.75, 0.45))
	hud.hide_elite()
	_unmake_summons(id)
	Travel.save_next()                         # a breath after the kill, not in its frame


func _unmake_summons(id: String) -> void:
	for m in get_tree().get_nodes_in_group(Groups.ENEMY):
		if (m as Node).get_meta(&"summoned_by", "") == "elite_" + id:
			_unmake(m as Enemy)


# --- notes, the board, the bell -----------------------------------------------------------------

func _place_posts() -> void:
	for p in posts:
		if is_instance_valid(p):
			p.queue_free()
	posts.clear()
	var board := _post("", Vector3(BOARD.x, 0, BOARD.y))
	if board:
		board.rotation.y = -PI * 0.5               # facing the path
	for id: String in haunts:
		var at: Vector3 = haunts[id]
		# the nearest point of a path, then a step off it towards the haunt
		var best := Vector2(at.x, at.z)
		var bd := INF
		for path: Dictionary in RealmLayout.PATHS:
			var pts: Array = path.pts
			for i in pts.size() - 1:
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[i + 1]
				var ab := b - a
				var t := clampf((Vector2(at.x, at.z) - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
				var q := a + ab * t
				var dd := q.distance_to(Vector2(at.x, at.z))
				if dd < bd:
					bd = dd
					best = q + (Vector2(at.x, at.z) - q).normalized() * minf(3.5, dd * 0.5) if dd > 0.01 else q
		if bd > 40.0:
			best = Vector2(at.x, at.z) + (Vector2(0, 0) - Vector2(at.x, at.z)).normalized() * 12.0
		var post := _post(id, Vector3(best.x, 0, best.y))
		var f := 0.25
		while post == null and f < 0.8:                # the path's spot is built over or lit (a works, a market): further along the way in
			var q2 := best.lerp(Vector2(at.x, at.z), f)
			post = _post(id, Vector3(q2.x, 0, q2.y))
			f += 0.25
		if post == null:
			push_warning("Encounters: no clear spot for the %s post near %s" % [id, Vector3(best.x, 0, best.y).snapped(Vector3.ONE * 0.1)])
			PlacementLog.skip("encounters", "post_" + (id if id != "" else "board"), Vector3(best.x, 0, best.y), "no clear spot for the post")
		if post and Vector2(post.global_position.x - at.x, post.global_position.z - at.z).length() > 0.2:
			post.look_at(Vector3(at.x, post.global_position.y, at.z), Vector3.UP)     # notice (+Z) faces the path


func _post(id: String, at: Vector3) -> Node3D:
	var spot := Vector3.INF
	for k in 20:                                  # rings out to about 9 m: a new site (a pan field, a wonder) may sit on the first spot
		var a := float(k) * 0.9
		var r := 0.0 if k == 0 else 1.2 + 0.4 * float(k)
		var q := Vector2(at.x + cos(a) * r, at.z + sin(a) * r)
		var g := _land_at(q)
		if g == Vector3.INF or id != "" and not _clear_of_fires(q, 12.0):      # (a stake is never beside a fire you wake at)
			continue
		if not WorldLanes.site_at(Vector2(g.x, g.z), 0.6).is_empty():
			continue
		spot = g
		break
	if spot == Vector3.INF:
		return null
	var p := Post.new()
	p.director = self
	p.elite_id = id
	p.name = "Bounty_" + (id if id != "" else "board")
	root.add_child(p)
	p.global_position = spot - Vector3.UP * 0.08
	posts.append(p)
	return p


func _place_bells() -> void:
	for cands: Array in BELLS:
		var spot := Vector3.INF
		for at: Vector3 in cands:
			var g := _land_at(Vector2(at.x, at.z)) if at.y == 0.0 else _ground_at(at, at.y + 6.0)
			if g != Vector3.INF and WorldLanes.site_at(Vector2(g.x, g.z), 1.4).is_empty() and _clear_box(g, Vector3(2.6, 2.6, 0.8)):
				spot = g
				break
		if spot == Vector3.INF:                   # every listed spot is taken (the gate's landing grew): look round the first one
			var c0: Vector3 = cands[0]
			for k in 36:
				var a := float(k) * 0.7
				var r := 3.0 + 0.25 * float(k)
				var at2 := Vector3(c0.x + cos(a) * r, c0.y, c0.z + sin(a) * r)
				var g2 := _land_at(Vector2(at2.x, at2.z)) if at2.y == 0.0 else _ground_at(at2, at2.y + 6.0)
				if g2 != Vector3.INF and WorldLanes.site_at(Vector2(g2.x, g2.z), 1.4).is_empty() and _clear_box(g2, Vector3(2.6, 2.6, 0.8)):
					spot = g2
					break
		if spot == Vector3.INF:
			push_warning("Encounters: no clear spot for a bell near %s" % cands[0])
			PlacementLog.skip("encounters", "bell_%d" % BELLS.find(cands), cands[0], "no clear spot for a bell")
			continue
		var b := Bell.new()
		b.director = self
		b.name = "DeeperBell"
		root.add_child(b)
		b.global_position = spot - Vector3.UP * 0.05
		bells.append(b)


## [E] on a post: returns the next page (the board turns pages; a stake shows its one notice).
func read_post(post: Node3D, page: int) -> int:
	var id := (post as Post).elite_id if post is Post else ""
	if id != "":
		_show_notice(id, post, "")
		return 0
	var ids := Elites.ids(ng())
	if page == 0:
		var lines := PackedStringArray()
		for e: String in ids:
			var d: Dictionary = Elites.ELITES[e]
			lines.append("%s  —  %s" % [Elites.title(e, ng() > 0), "ended" if slain(e) else "at large, " + String(d.where)])
		var foot := "[%s] next notice" % Interactable.prompt_key()     # (every bounty's trophy is a charm in the satchel now)
		hud.show_note("Bounties of the Kindled Keg" + ("  ·  the Deeper Night" if ng() > 0 else ""), "\n".join(lines), foot, post)
		return 1
	if page > ids.size():
		hud.close_note()
		return 0
	_show_notice(ids[page - 1], post, "notice %d of %d  ·  [%s] next" % [page, ids.size(), Interactable.prompt_key()])
	return page + 1


func _show_notice(id: String, post: Node3D, foot: String) -> void:
	var d: Dictionary = Elites.ELITES[id]
	var status := "ENDED" if slain(id) else "AT LARGE"
	var f := "%s  ·  %s  ·  %d grave ash%s" % [status, String(d.trait), int(d.ash) * (2 if ng() > 0 else 1), ("\n" + foot) if foot != "" else ""]
	hud.show_note(Elites.title(id, ng() > 0), String(d.note), f, post)


func bell_note(bell: Node3D, awake: bool) -> void:
	if not awake:
		hud.show_note("A silent bell", "Cracked iron on a black frame. It will not move. Above the Crowns the sky is still turning.", "", bell)
		return
	var fl: Variant = Travel.story.get("flags", {})
	var told: bool = fl is Dictionary and bool((fl as Dictionary).get("ending_told", false))
	hud.show_note("The Bell of the Deeper Night",
		"Cracked iron, hung mouth up. The keep told it to you plainly once: ring it top first, the way the Stair's bells stopped, and the door comes ajar. The five great ones rise, their seals close, the hollowed come back harder and the dark deeper, and the great ones' hoards are theirs to give again. Your items, your fires, your journal and your story you keep. It is not a punishment. It is the valley asking whether you would walk it again. "
		+ ("He will not stop you. He will pour for you either way." if told
		else "Not yet: the keeper is pouring at the keg, and the last mug is his to give first. Then ring it."),
		"[%s] again to ring it" % Interactable.prompt_key() if told else "", bell)


## NG+: the bosses and seals reset (Travel progress for them only), the night deepens two tiers,
## elites come back Umbral. Items, relics, kindled fires, the journal and the story are kept.
## `reload`: carry the wanderer back to Hearthward and rebuild the world for it.
func begin_deeper_night(reload: bool) -> void:
	state["ng"] = ng() + 1
	state["slain"] = {}
	state["cycles"] = int(state.get("cycles", 0)) + 1
	Travel.bosses_slain.clear()
	Travel.seals_broken.clear()
	EnemySpawner._seal_kills.clear()
	# the story's side (r30): this cycle's ending is filed away (ending_seen_ng1 ...) so the next
	# Warden gets his own narration, last talk and card, and the keep greets the wrong-way bell
	var fl: Dictionary = Travel.story.get_or_add("flags", {})
	# (30 Nov, camera fixer's note: the great ones' first-rise scenes, cine_boss_*, play again once a cycle: they rise again)
	# and Aurel says again what comes round again (aurel_voice.gd): the great ones' falls, the Rift and the summit (their scenes speak
	# those two), a hollowing, the long quiet, the bell. Not the fires, the bells and the edicts: they are kept, so nothing brings them.
	for k: String in ["ending_seen", "ending_rung", "ending_told", "ending_card", "deeper_met", "ending_mid", "aurel_rift", "cine_rift_first",
			"aurel_summit", "cine_aurel_summit", "aurel_hollowed", "aurel_idle", "aurel_deeper"] + fl.keys().filter(func(f: Variant) -> bool:
				return (String(f).begins_with("cine_boss_") or String(f).begins_with("aurel_boss_")) and not String(f).contains("_ng")):
		if fl.has(k):
			fl["%s_ng%d" % [k, ng()]] = true
			fl.erase(k)
	fl["deeper"] = true
	Travel.system_state("rares").erase("fell")          # a new cycle: a rare's first fall pays in full again (rares.gd)
	preload("res://core/story/quest_book.gd").new_cycle()   # and a daily's first hand-in
	Travel.save_game()                         # at once: a rare turn of the night, and a reload may follow straight after
	hud.set_deeper(ng())
	hud.close_note()
	hud.banner("THE DEEPER NIGHT", "The cracked bell rings top first. Something holds the door again.", Hud.COLD)
	if reload and _player and is_inside_tree():
		var path := get_tree().current_scene.scene_file_path if get_tree().current_scene else ""
		if path != "":
			await get_tree().create_timer(2.5, true, true).timeout
			if is_inside_tree() and get_tree().get_first_node_in_group(Groups.PLAYER) != null:   # re-found after the wait
				Travel.go(path, RealmLayout.PLAYER_START, RealmLayout.start_yaw(), get_tree().get_first_node_in_group(Groups.PLAYER))


## The Deeper Night's great ones: +30 % health and +20 % to every blow a cycle. (30 Nov, EN-15: only strike_gloom was
## raised; a great one's zones and named blows read dmg_mult (boss_kit.gd), which the melee multiplies in too.)
func _on_boss(boss: Node, _title: String) -> void:
	if ng() <= 0 or not (boss is Enemy):
		return
	var e := boss as Enemy
	e.max_hp = roundi(float(e.max_hp) * (1.0 + 0.3 * float(ng())))
	e.hp = float(e.max_hp)
	e.dmg_mult *= 1.0 + 0.2 * float(ng())
	e.set_meta(&"ng_dmg", 1.0 + 0.2 * float(ng()))       # the Deeper Night's share (not an enrage: enemy_status.gd)
	for a in get_tree().get_nodes_in_group(&"boss_arena"):
		var arena := a as BossArena
		if arena._boss == e:
			var bar := arena._bar
			if bar != null:
				bar.max_value = float(e.max_hp)
				bar.value = e.hp


# --- spawning helpers ---------------------------------------------------------------------------

## How many more enemies may come near `pos` (CAP alive within CAP_R).
func room(pos: Vector3) -> int:
	return maxi(0, CAP - near_count(pos))


func near_count(pos: Vector3, r := CAP_R) -> int:
	var n := 0
	for e in FoeIndex.around(get_tree(), pos, r):
		if e is Enemy and (e as Enemy).is_alive() and e.global_position.distance_to(pos) < r:
			n += 1
	return n


## Ground a foe may appear on, for every spawner: out of the havens and the towns (SpawnRules.SAFE), in bounds, never
## on a way (nothing at all within HUB_ROAD_R of Hearthward's ways), never in water, lava or the Ossuary. on_way_ok: a
## procession may walk a way. wade: the water a drowned one stands in. Static and cheap (no physics): spot_ok adds the floor itself (slope, lips, rocks).
const HUB_ROAD_R := SpawnRules.HUB_ROADS_R


static func fair_ground(p: Vector3, on_way_ok := false, wade := 0.0) -> bool:
	var q := Vector2(p.x, p.z)
	if q.distance_to(HAVEN_C) < HAVEN_R or SpawnRules.safe_at(q) != "":
		return false
	if not RealmLayout.BOUNDS.grow(-4.0).has_point(q):
		return false
	var pd := RealmLayout.path_dist(q)
	if (q.distance_to(HAVEN_C) < HUB_ROAD_R and (pd < SpawnRules.HUB_BERTH or on_way_ok)) or (pd < SpawnRules.WAY_BERTH and not on_way_ok):
		return false
	if SpawnRules.over_lava(p) or RealmLayout.in_ossuary(p):
		return false
	if wade > SpawnRules.WADE:
		return SpawnRules.water_depth(p) <= wade
	var wl := RealmLayout.water_level_at(p.x, p.z)
	return not RealmLand.in_water(p.x, p.z) and (is_nan(wl) or p.y > wl + 0.15)


## A fair place for something of ours to stand now: fair ground (above), not in or near light, not in a building
## (a site), on a floor a body stands on (SpawnRules: no slope past ~39 degrees, no lip, no rock), not in a boss's ring.
func spot_ok(p: Vector3, ignore_light := false, wade := SpawnRules.WADE) -> bool:
	if not fair_ground(p, false, wade):
		return false
	if not ignore_light and LightGrid.repel(p, 4.0) != Vector3.ZERO:
		return false
	if not WorldLanes.site_at(Vector2(p.x, p.z), 0.8).is_empty():
		return false
	if not SpawnRules.ok(_space, p, {"wade": wade}):
		return false
	for a in get_tree().get_nodes_in_group(&"boss_arena"):
		var r := (a as BossArena).radius + 4.0
		var c := (a as Node3D).global_position
		if Vector2(p.x - c.x, p.z - c.z).length() < r and absf(p.y - c.y) < 12.0:
			return false
	return true


## Open ground at xz, from just over the land (from 90 m up a ray met arches, gates and roofs first). INF if none.
func _land_at(c: Vector2) -> Vector3:
	return _ground_at(Vector3(c.x, 0.0, c.y), RealmLand.height_at(c.x, c.y) + 3.0)


## Open ground under xz (a ray from `from_y` down, through the trees and rocks; walkable slope; a body fits). INF if none.
func _ground_at(p: Vector3, from_y: float) -> Vector3:
	if _space == null:
		_space = get_world_3d().direct_space_state
	var at := SpawnRules.floor_at(_space, Vector2(p.x, p.z), from_y, 140.0, 0.72)
	if at == Vector3.INF:
		return at
	if _cap == null:
		_cap = CapsuleShape3D.new()
		_cap.radius = 0.4
		_cap.height = 1.7
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = _cap
	sq.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.95, 0))
	sq.collision_mask = Layers.WORLD
	if not _space.intersect_shape(sq, 1).is_empty():
		return Vector3.INF
	return at


func _clear_box(at: Vector3, size: Vector3) -> bool:
	var sq := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	sq.shape = bs
	sq.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5 + 0.25, 0))
	sq.collision_mask = Layers.WORLD | Layers.PROPS
	return _space.intersect_shape(sq, 1).is_empty()


func _ground_near(at: Vector3, r: float) -> Vector3:
	for rr: float in [r, r * 1.5, r * 2.2]:
		for k in 8:
			var a := float(k) * TAU / 8.0 + 0.4
			var g := _ground_at(at + Vector3(cos(a) * rr, 0, sin(a) * rr), at.y + 8.0)
			if g != Vector3.INF and spot_ok(g) and absf(g.y - at.y) < 3.0:
				return g
	return Vector3.INF


## Off every brazier, lit or not: a haunt inside one's reach is lost the night it is kindled.
func _clear_of_fires(c: Vector2, r := FIRE_CLEAR) -> bool:
	return not get_tree().get_nodes_in_group(Groups.BRAZIER).any(func(b: Node) -> bool:
		return Vector2((b as Node3D).global_position.x, (b as Node3D).global_position.z).distance_to(c) < r)


## Off every camp as the spawner stood it (a guardian and a camp on one floor were six foes at once).
func _clear_of_camps(c: Vector2) -> bool:
	return not is_instance_valid(spawner) or not spawner.slots().any(func(s: Dictionary) -> bool:
		return Vector2((s.at as Vector3).x, (s.at as Vector3).z).distance_to(c) < CAMP_CLEAR)


## The first clear, fair point near `c` (the point itself, then rings out to `reach` metres), off the fires and the camps.
func _search(c: Vector2, reach: float, ignore_light := false, wade := SpawnRules.WADE) -> Vector3:
	var r := 0.0
	while r <= reach:
		var n := 1 if r == 0.0 else int(r * 1.5) + 6
		for k in n:
			var a := TAU * float(k) / float(n)
			var q := c + Vector2(cos(a), sin(a)) * r
			if not _clear_of_fires(q) or not _clear_of_camps(q):
				continue
			var g := _land_at(q)
			if g != Vector3.INF and spot_ok(g, ignore_light, wade):
				return g
		r += 3.0
	return Vector3.INF


func _make(kind: String, at: Vector3, tier: int, variant: String, fx := true) -> Enemy:
	var e := Tiers.script_for(kind).new() as Enemy
	if e == null:
		return null
	if e is Pilgrim:
		(e as Pilgrim).dormant = false                 # r34: a Pilgrim the night sends is already up
	Tiers.scale_stats(e, tier)
	if variant != "":
		Variants.pre(e, variant)
	root.add_child(e)
	if variant != "":
		Variants.dress(e, variant)
	e.global_position = at + Vector3.UP * 0.05
	e.home = at
	if fx: SpellFx.rift_in(at)
	return e


## Take one of ours out of the world without a kill (no ash): it burns away into the dark.
func _unmake(e: Enemy, fx := true) -> void:
	if not is_instance_valid(e):
		return
	if fx:
		var at := e.global_position + Vector3.UP
		Vfx.burst(at, Color(0.04, 0.02, 0.06, 0.85), {"count": 18, "life": 1.0, "speed": Vector2(0.3, 1.2), "size": 0.3, "gravity": 0.8, "additive": false, "turbulence": true})
		SpellFx.rift_out(e.global_position)
	e.remove_from_group(Groups.ENEMY)
	e.queue_free()


func _prune(pos: Vector3) -> void:
	var keep: Array = []
	for e in ambushers:
		if not is_instance_valid(e) or not e.is_alive():
			continue
		if e.global_position.distance_to(pos) > Staging.SEEN_R:
			_unmake(e, false)
			continue
		keep.append(e)
	ambushers = keep
	hunters = hunters.filter(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Enemy).is_alive())
	_sweep = (_sweep + 1) % SWEEP
	if _sweep == 0 and not _busy_fight():
		for n in get_tree().get_nodes_in_group(Groups.ENEMY):
			var e := n as Enemy
			if e == null:
				continue
			var d := e.global_position.distance_to(pos)
			if e.has_meta(&"secret_elite"):
				Staging.tend(e, d)               # (a secret's keeper rises once: put to sleep, not taken away)
			elif d > Staging.SEEN_R and _left_behind(e):
				_unmake(e, false)


## A foe nobody keeps any more: called kin, a felled guardian's escort. Only an owner puts a foe to sleep, so these ran for the rest of
## the session.
func _left_behind(e: Enemy) -> bool:
	if e.has_meta(&"summoned_by"):
		return true
	return e.has_meta(&"guardian_escort") and not guardians.stands(String(e.get_meta(&"guardian_escort")))


func _make_motes() -> GPUParticles3D:
	var col := Color(0.45, 0.62, 1.0, 0.55) if ng() > 0 else Color(0.08, 0.05, 0.1, 0.7)
	var p := Vfx.emitter(col, {"count": 90, "life": 6.0, "size": 0.07, "radius": 14.0, "speed": Vector2(0.05, 0.35), "gravity": -0.15, "additive": ng() > 0, "turbulence": true})
	p.name = "TideMotes"
	p.visibility_aabb = AABB(Vector3(-20, -8, -20), Vector3(40, 20, 40))
	p.emitting = false
	return p
