class_name Realm
extends RefCounted
## Entry point for the redesigned zone (docs/REALM_PLAN.md). Always on; `--realm` is still accepted:
##   godot --path . -- --realm                          everything
##   godot --path . -- --realm --realm-modules=land,flora   only those modules (for working on one)
## Each module is a script with `static func build(root: Node) -> void` (it may await), loaded by
## path, so a module that does not exist yet (or fails to parse) is skipped, not fatal. Order:
##   1 land (terrain, paths, water)
##   2 rift (lava, the crossing)  3 bosses (henge, ward, Ossuary access, camps)  4 tavern (kept)
##   5 lore (landmarks, villages, inscriptions)  6 TerrainStamp.apply (site floors)
##   7 flora (trees, undergrowth, ground cover)  8 summit dress, braziers, kept systems
##   9 assets (quality pass hooks)  10 cull_scatter / chunks
## Modules own their own files; this file and the hooks in glimmers.gd / main.gd belong to the lead.

const FinalSeat := preload("res://core/world/realm/final_seat.gd")
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const GroundFollow := preload("res://core/world/realm/ground_follow.gd")
const FadeGuard := preload("res://core/world/fade_guard.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const PlacementCache := preload("res://core/world/realm/placement_cache.gd")
const DiskHygiene := preload("res://core/util/disk_hygiene.gd")
const EmberPost := preload("res://core/world/ember_post.gd")

const MODULES := {
	"land": "res://core/world/realm/realm_land.gd",
	"rift": "res://core/world/realm/realm_rift.gd",
	"bosses": "res://core/world/realm/realm_bosses.gd",
	"lore": "res://core/world/realm/realm_lore.gd",
	"wonders": "res://core/world/realm/realm_wonders.gd",      # landmarks seen from far off (realm_wonders.gd)
	"explore": "res://core/world/realm/explore/explore_sites.gd",   # the off-road destinations in the gaps (docs/world_aaa/exploration.md), before the waymarks so they count as pulls
	"waymarks": "res://core/world/realm/realm_waymarks.gd",   # the gaps' small landmarks and breadcrumbs, before the flora so the trees keep off
	"flora": "res://core/world/realm/realm_flora.gd",
	"assets": "res://core/world/realm/realm_assets.gd",
	# living-world systems (docs/LIFE_PLAN.md), built last, each owns its own folder
	"progression": "res://core/life/progression/progression.gd",
	"village": "res://core/life/village/village.gd",
	"life": "res://core/life/wildlife/wildlife.gd",
	"secrets": "res://core/life/secrets/secrets.gd",
	"encounters": "res://core/life/encounters/encounters.gd",
	"yards": "res://core/world/realm/settlement_yards.gd",      # the towns' backyards, after the clutter (settlement_yards.gd)
	"dress": "res://core/world/realm/site_dress.gd",            # clutter on the cleared ground, after everything it must avoid exists
	"lamps": "res://core/world/realm/lamps/lamp_places.gd",     # the lamps the wanderer kindles and the lights others keep
	# the navigation mesh enemies path on when flat steering is walled (core/enemy/nav_assist.gd)
	"nav": "res://core/world/realm/realm_nav.gd",
}

static func module_on(id: String) -> bool:
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):      # (dev switches: not in a release export)
		if a.begins_with("--realm-modules="):
			return id in a.trim_prefix("--realm-modules=").split(",")
	return true


## Build-time profile: accumulated microseconds per key (stages and shared generators), printed
## at the end of build. Cheap enough to leave on.
static var prof := {}
static var prof_own := {}     ## stage -> usec of its own synchronous calls (prof's wall time spans its awaits, and other coroutines' work done in them: the camps' 52 s spawn showed as the terrain stamp's; perf audit PERF-6, 30 Nov)
## Build progress for the loading screen (ui/loading_screen.gd): 0..1 and the step now running.
static var progress := 0.0
static var stage := ""
const STEPS := 21
const STAGE_NAMES := {
	"land": "Raising the land", "rift": "Opening the rift", "bosses": "Waking the wardens",
	"tavern": "Lighting the Keg", "lore": "Carving the stones", "wonders": "Raising the wonders", "stamp": "Settling the ground",
	"explore": "Hiding the ruins", "waymarks": "Setting the waymarks", "flora": "Growing the wood", "summit": "Dressing the summit", "assets": "Placing the relics",
	"progression": "Kindling the fires", "village": "Waking the village", "life": "Stirring the wild",
	"secrets": "Hiding what is hidden", "encounters": "Gathering the dark", "dress": "Setting out the yards", "yards": "Hanging the washing", "lamps": "Hanging the lamps", "nav": "Marking the ways",
}
static var _step := 0


static func _mark(id: String) -> void:
	stage = String(STAGE_NAMES.get(id, id))
	progress = float(_step) / float(STEPS)
	_step += 1


## One line per load phase for the lead's measuring: `LOADING_PHASE <name> <ms>` (a module or stage's own time) and
## `LOADING_PHASE at:<name> <ms>` (engine uptime when it ended).
static func phase(name: String, since_usec: int) -> void:
	print("LOADING_PHASE %s %d" % [name, (Time.get_ticks_usec() - since_usec) / 1000])
	print("LOADING_PHASE at:%s %d (heap %d MB, peak %d MB)" % [name, Time.get_ticks_msec(), OS.get_static_memory_usage() >> 20, OS.get_static_memory_peak_usage() >> 20])


static func prof_add(key: String, since_usec: int) -> void:
	prof[key] = int(prof.get(key, 0)) + (Time.get_ticks_usec() - since_usec)


static func own_add(key: String, since_usec: int) -> void:
	prof_own[key] = int(prof_own.get(key, 0)) + (Time.get_ticks_usec() - since_usec)


## Forget what the last build registered (called when its night is torn down: world/main.gd
## _exit_tree). The Deeper Night rebuilds the Realm in the same process (Travel.go to the same
## scene), and the site registry is static: the first build's sites stayed, so the second build's
## lore saw every spot as taken by itself and skipped 35 of 92 inscriptions and 55 of 96 sites
## (road waystones and mileposts, the barrows, Thornwood's relics, field walls, the cart...).
static func reset_registries() -> void:
	WorldLanes.sites.clear()
	WorldLanes.sites_changed()
	WorldLanes.extra_lanes.clear()
	WorldLanes.portals.clear()
	WorldLanes.clear_cache()
	RealmStream.active = false
	prof.clear()
	prof_own.clear()
	progress = 0.0
	stage = ""
	_step = 0


## Engine resources the world's builders keep in static vars (meshes, materials, shapes). Statics
## outlive the renderer at quit ("RID allocations leaked at exit", "resources still in use"), and a
## rebuild should not inherit the last night's. Dropped with the night (world/main.gd _exit_tree);
## rebuilt on next use (GenCache makes that fast).
const _STATIC_CACHES := {
	"res://core/world/props_w2/w2_models.gd": ["_mats", "_scenes"],
	"res://core/world/gothic.gd": ["_gobo"],
	"res://core/world/realm/rift/threshold.gd": ["_watcher_mats"],   # (30 Nov: the Watcher materials outlived the night)
	"res://core/world/realm/realm_assets.gd": ["_mats", "_meshes"],
	"res://core/world/realm/rock_kit.gd": ["_meshes", "_mats", "_shapes", "_lib", "_hull_of", "_fam_of", "_fades"],
	"res://core/world/realm/tree_gen.gd": ["_cache"],
	"res://core/world/realm/tree_body.gd": ["_shapes", "_cyls", "_boxes"],
	"res://core/world/realm/flora_emit.gd": ["_full_hull"],
	"res://core/world/footing.gd": ["_cache"],                     # (keyed by Mesh: last night's rocks and trees stayed alive)
	"res://core/world/realm/flora/flora_assets.gd": ["_kinds", "_ground_read", "_mats", "_ranged"],
	"res://core/world/mesh_chunks.gd": ["_lod_cache"],
	"res://core/world/realm/gen_cache.gd": ["_shapes", "_primed"],
	"res://core/world/far_detail.gd": ["_shell_mat", "_far_mat", "crown_tops"],
	"res://world/areas/ossuary/ossuary.gd": ["_plate", "_ribs"],
	"res://world/areas/ossuary/oss_kit.gd": ["_mats", "_skulls", "_bones", "_candles", "_puddle", "_flame_mesh", "_halo_mesh"],
	"res://core/util/cpu_mesh.gd": ["_cache"],
	# --- south marches ---
	"res://core/world/realm/south_marches_kit.gd": ["_cache"],
	"res://core/world/realm/site_props.gd": ["_meshes", "_cloth"],
	"res://core/world/reactive/breakables.gd": ["_pool", "_float"],
	"res://core/world/reactive/wreck_fire.gd": ["_pool"],
	"res://core/world/reactive/blows.gd": ["_drum"],
	"res://core/enemy/enemy_slam.gd": ["fires"],
	"res://core/world/realm/lamps/lamp.gd": ["_meshes", "_mats", "_kits"],      # (30 Nov: _kits held the glb meshes past the night)
	"res://core/life/village/villager_shadow.gd": ["_mem"],
	# --- the vistas ---
	"res://core/world/realm/vistas/vista_places.gd": ["_mats"],
	"res://core/world/realm/realm_pois_east_reach.gd": ["_mats"],
	"res://core/world/realm/realm_pois_west_reach.gd": ["_mats"],
	"res://core/world/realm/realm_pois_deep_south.gd": ["_sw_mats"],
	"res://core/world/realm/ground_seat.gd": ["_file_pts", "_mesh_pts"],
	"res://core/world/realm/ground_map.gd": ["map_tex", "tint_tex"],
	# --- exit leaks: lazily made engine objects that statics kept past the night (the renderer closes first) ---
	"res://core/enemy/enemy.gd": ["_hp_bar_mesh"],
	"res://core/enemy/spit_orb.gd": ["_looks"],
	"res://core/world/realm/landmark_beacon.gd": ["_mesh", "_mat", "_tex"],
	# (30 Nov: the landmarks' made sounds and soft sprite outlived the night; the assets audit, fix_07)
	"res://core/world/realm/landmarks/landmark_sound.gd": ["_cache"],
	"res://core/world/realm/landmarks/landmark_kit.gd": ["_soft"],
	"res://core/world/realm/unkindled_glow.gd": ["_mesh", "_mat", "_tex"],
	"res://core/world/realm/lore/inscription.gd": ["_glint_mesh", "_glint_mat"],
	"res://core/world/realm/realm_wayside.gd": ["_rng"],
	"res://core/world/realm/flora_layers.gd": ["_rng"],
	"res://core/world/realm/site_dress.gd": ["_rng", "_box", "_q"],
}


static func release_caches() -> void:
	for path: String in _STATIC_CACHES:
		var s := load(path) as GDScript
		if s == null:
			continue
		for v: String in _STATIC_CACHES[path]:
			var cur: Variant = s.get(v)
			if cur is Dictionary:
				(cur as Dictionary).clear()
			elif cur is Array:
				(cur as Array).clear()
			elif cur != null:
				s.set(v, null)


static func build(root: Node) -> void:
	if root.has_meta("realm_built"):
		return
	root.set_meta("realm_built", true)
	PlacementLog.reset()
	PlacementCache.reset()
	prof.clear()
	prof_own.clear()
	_step = 0
	progress = 0.0
	var t0 := Time.get_ticks_msec()
	root.tree_exiting.connect(DwarfRig.warm_abandon_all, CONNECT_ONE_SHOT)
	Endgame.at_home = true                  # the land keeps the endgame's chasm at home too while the rift builds there
	RealmStream.begin(root, _build_centre(root))       # (realm_stream.gd: with a loading screen up, what is far from the wake is built after the cover lifts)
	await _run("land", root)
	# the village's people who still build their own mesh are the longest cache misses (0.6 s of GDScript each): they build
	# on worker threads beside the rift and the wardens (not beside the land, whose own threads they slow)
	var village_script: Variant = load("res://core/life/village/village.gd")      # no preload: a cycle through Realm
	DwarfRig.warm_batches["village"] = village_script.warm_start()
	var t := Time.get_ticks_usec()
	await root.get_tree().physics_frame
	prof_add("stage: frame wait", t)
	await _run("rift", root)
	preload("res://core/world/realm/endgame_ground.gd").relandscape(root)      # the endgame went east: the ground at home again
	await _run("bosses", root)
	t = Time.get_ticks_usec()
	_mark("tavern")
	await Phys.frame(root.get_tree())       # let the loading screen draw this step
	await Phys.window(root.get_tree())      # (that wait ends on a drawn frame: the Keg's rays run in the physics window)
	var w := Time.get_ticks_usec()
	Tavern.build(root)
	own_add("stage: tavern", w)
	prof_add("stage: tavern", t)
	phase("stage_tavern", t)
	await _run("lore", root)
	await _run("wonders", root)
	t = Time.get_ticks_usec()
	_mark("stamp")
	await Phys.frame(root.get_tree())       # let the loading screen draw this step
	await TerrainStamp.apply(root)
	prof_add("stage: terrain stamp", t)
	phase("stage_terrain_stamp", t)
	# the village's people are done before the wood grows (their threads would slow it past its budget)
	await DwarfRig.warm_finish(DwarfRig.warm_batches.get("village", {}), root.get_tree())
	await _run("explore", root)
	await _run("waymarks", root)
	await _run("flora", root)
	t = Time.get_ticks_usec()
	_mark("summit")
	await Phys.frame(root.get_tree())       # let the loading screen draw this step
	w = Time.get_ticks_usec()
	SummitDress.dress(root)
	own_add("stage: summit dress", w)
	prof_add("stage: summit dress", t)
	phase("stage_summit_dress", t)
	await _run("assets", root)
	for id: String in ["progression", "village", "life", "secrets", "encounters"]:
		await _run(id, root)
	await _run("dress", root)
	await _run("yards", root)
	await _run("lamps", root)
	_follow_lamps(root)
	t = Time.get_ticks_usec()
	await TerrainStamp.settle(root)              # the ground yields to the floors as built (after every building and its dress, before the nav)
	await Phys.window(root.get_tree())
	w = Time.get_ticks_usec()
	await FinalSeat.settle(root)                 # props that stood on the ground before the settle moved it
	await FinalSeat.flora(root)                  # and the flora's ground cover (W105)
	await Phys.window(root.get_tree())
	var wk: Variant = load("res://core/world/realm/wonders/r39/kit_batches.gd")        # (by path: no preload cycle through the kits)
	if not ("--no-merge" in OS.get_cmdline_user_args()):          # (zz/collide_audit: each prop keeps its own batch)
		print("WONDER_KIT seated props baked by material: %d draws fewer; far fires gathered by cell: %d batches fewer" % [wk.merge_seated(root), wk.merge_far_fires(root)])
	GroundFollow.settle(root)                    # chests stand on the floors as built and the ground as settled
	print("TERRAIN_STAMP %d cells taken out at the cave and hall mouths" % TerrainStamp.punch_portals(root))
	TerrainStamp.release()                       # the build's copy of the terrain (ground_at() stops answering)
	var ga: Variant = root.get_node_or_null("Gathering")
	if ga != null:
		ga.lay()                                 # the ash-blooms and grave-iron: on the settled ground, before the foes' ways are marked round the boulders
	own_add("stage: terrain settle", w)
	prof_add("stage: terrain settle", t)
	phase("stage_terrain_settle", t)
	preload("res://core/world/realm/flora_beds.gd").through(root)      # no plant through a rock, a stair or a root that was built after it
	await _run("nav", root)                      # after every collider is in; waits a bounded time for the bake
	await Phys.window(root.get_tree())
	t = Time.get_ticks_usec()
	var pois := root.get_node_or_null("RealmPois")
	if pois != null:
		WorldLanes.own(pois)                     # the places' own batches (flames, halos, candles, yards' barrels, kerbs, footings): placed on purpose, not scatter
	print("REALM cull ", WorldLanes.cull_scatter(root))
	own_add("stage: cull scatter", t)
	prof_add("stage: cull scatter", t)
	phase("stage_cull_scatter", t)
	var keys := prof.keys()
	keys.sort_custom(func(a, b) -> bool: return int(prof[a]) > int(prof[b]))
	for k: String in keys:
		print("REALM_PROF %7.1f ms  %s  %s" % [float(prof[k]) / 1000.0, k, ("(own %.1f ms; the rest is its awaits, where other work ran)" % (float(prof_own[k]) / 1000.0)) if prof_own.has(k) else "(wall, across its awaits)"])
	progress = 1.0
	print("FADE_GUARD %d ranged meshes pushed out and faded after the build" % FadeGuard.sweep(root))
	preload("res://core/world/realm/ground_map.gd").apply(root)       # the ground shader's place maps (shore, chalk, bone, towns, tints) and its tier
	preload("res://core/world/realm/terrain_tiles.gd").attach(root)   # the terrain drawn and moon-shadowed in culled tiles
	print("PLACEMENT %d skipped" % PlacementLog.entries.size())
	for b: Node in root.get_tree().get_nodes_in_group(Groups.BRAZIER):
		(b as Brazier).spawn_point()               # found on the ground as built, in the physics window: kept for a call outside it
		var ep := b.get_node_or_null("EmberPost") as EmberPost
		if ep != null:
			ep.seat_now()                            # on the fire's final ground before anyone reads it (it kept its first seat through the build)
	root.set_meta("realm_done", true)              # waiters (camps, tests) can key on this
	Atmosphere.post_build(root)                    # the post-build performance pass (terrain occluder, flora detail, merges): the build's own, not a debug node's (perf audit PERF-10)
	DiskHygiene.start()
	if not root.tree_exiting.is_connected(DiskHygiene.wait):
		root.tree_exiting.connect(DiskHygiene.wait, CONNECT_ONE_SHOT)
	print(PlacementCache.summary())
	print("REALM built in %d ms" % (Time.get_ticks_msec() - t0))
	print("LOADING_PHASE realm_build_total %d" % (Time.get_ticks_msec() - t0))


## A lamp that stands on the bare land goes down with it where the ground is settled under a floor (one hung, set in a wall or stood
## on a deck keeps its place).
static func _follow_lamps(root: Node) -> void:
	var lamps := root.get_node_or_null("Lamps")
	if lamps == null:
		return
	var ground := GroundSeat.fast_fn()
	for c in lamps.get_children():
		var lamp := c as Node3D
		if lamp == null:
			continue
		var at := lamp.global_position
		if absf(at.y - float(ground.call(at.x, at.z))) < 0.25:
			lamp.add_to_group(TerrainStamp.FOLLOW)


# (The big glb scenes used to be requested on worker threads here, ahead of the places that load them. A/B on a
# full build: 37.2-38.4 s with, 37.8-37.9 s without, and every scene left ObjectDB instances (load tokens) leaking at exit.)


## Where the wanderer wakes (the player has placed itself already: a save's checkpoint, a new game's start, a
## Travel arrival). The stream's first ring is round it (realm_stream.gd).
static func _build_centre(root: Node) -> Vector2:
	var p := root.get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p != null:
		return Vector2(p.global_position.x, p.global_position.z)
	return Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z)


static func _run(id: String, root: Node) -> void:
	_mark(id)
	if id != "land":                            # land first, before main.gd's _ready carries on
		await Phys.frame(root.get_tree())       # let the loading screen draw this step; the module runs in the physics window
	if not module_on(id):
		print("REALM skip ", id, " (--realm-modules)")
		return
	var path: String = MODULES[id]
	if not ResourceLoader.exists(path):
		print("REALM skip ", id, " (not written yet)")
		return
	var s := load(path) as GDScript
	if s == null or not s.can_instantiate():
		push_error("REALM %s failed to load" % id)
		return
	var t := Time.get_ticks_msec()
	var tu := Time.get_ticks_usec()
	await s.call("build", root)
	prof_add("module: " + id, tu)
	phase("module_" + id, tu)
	print("REALM %s in %d ms" % [id, Time.get_ticks_msec() - t])
	await Phys.window(root.get_tree())          # a module may end on a drawn frame: what follows it rays the world in the physics window

