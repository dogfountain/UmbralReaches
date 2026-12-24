class_name EnemySpawner
extends Node3D
## Plants enemies on a zone. Packs are several pawns around one camp.

const RESPAWN := 10.0            ## a seal guard gone WITHOUT a kill (unmade, freed) is back this soon; one killed stays down (sealed_dead)
const RESPAWN_ROAM := 90.0       ## a cleared road camp stays down long enough to leave and come back on foot
const RETRY := 1.5
const REST_CLEAR := 20.0          ## m: a rest's risen keep this far (a fire's camps stand 24 m off it and more; the wanderer may have walked since)
const KEEP_CLEAR := 40.0          ## m: nothing rises nearer the wanderer than this (at 7 a Husk stood up behind one who lingered, inside its own chase range)
const HAVEN := Vector3(-3.4, 0.0, -8.5) + Endgame.O       ## the Crossing fire's ground (the far north-east: Endgame)
const HAVEN_R := 12.0

const ReachCamps := preload("res://core/enemy/realm_camps_reaches.gd")
const ExploreCamps := preload("res://core/enemy/realm_camps_explore.gd")      ## the exploration sites' guards, set at Realm build
const CampDress := preload("res://core/world/realm/camp_dress.gd")
const Staging := preload("res://core/life/encounters/staging.gd")

const RealmCamps := preload("res://core/enemy/realm_camps.gd")
const REALM_CAMPS: Array[Dictionary] = RealmCamps.CAMPS + ReachCamps.CAMPS     ## the valley's own packs, then the Far Reaches'


## Realm entry (world/main.gd calls this when --realm is on). The camps are counted for their seals
## now (a WardSeal built in the same frame already knows its guards); they are planted once the
## Realm has finished building its ground (`_plant` waits for it).
static func seed_realm(root: Node) -> void:
	var table := CampThin.split(REALM_CAMPS.duplicate(true))
	_standing = table[0]
	_seed(root, table[0])
	var n := root.get_node_or_null("EnemySpawner") as EnemySpawner
	if n:
		n._realm = true
		n._empty = table[1]


## Luke, 22 Nov: 40% fewer foes: the camps the spawner plants (core/enemy/camp_thin.gd).
const CampThin := preload("res://core/enemy/camp_thin.gd")
const KEEP := CampThin.KEEP
static func thinned(camps: Array) -> Array:
	return CampThin.split(camps)[0]


## The camps someone stands at (the table less the ones thinned out), for whatever keeps off foes: the roads the wayfarers walk,
## the ambushes. What is built on the ground reads REALM_CAMPS: an empty camp is still a camp.
static var _standing: Array = []
static func standing() -> Array:
	if _standing.is_empty():
		_standing = thinned(REALM_CAMPS.duplicate(true))
	return _standing


## Seal bookkeeping (static, filled synchronously when camps are seeded so a WardSeal built in the
## same frame already knows its guard count): seal id -> {camp key -> pawn count}.
static var _seal_camps: Dictionary = {}
static var _seal_kills: Dictionary = {}     # seal id -> {slot key -> true}: the save's own (Travel.system_state("seal_guards"))

## Encounters hooks (core/life/encounters, docs/LIFE_PLAN.md). Unset = the old behaviour exactly.
## `kind_hook(slot) -> GDScript|null` may swap the kind a slot spawns (tiers, mixed packs);
## `dress_hook(pawn, slot)` runs on the new pawn before it enters the tree (stats, variant looks).
static var kind_hook: Callable
static var dress_hook: Callable
## Rest rhythm: when on, roaming (non-seal) camps stay dead until `refill()` (a rest at a fire),
## with REST_HOLD as a long fallback. Seal guards never come back either way.
static var hold_for_rest := false
const REST_HOLD := 420.0
signal planted                            ## the camps are in the world (encounters waits on it)
var planted_done := false


static func seal_total(id: String) -> int:
	if id == "" or not _seal_camps.has(id):
		return 0
	var n := 0
	for k in _seal_camps[id]:
		n += int(_seal_camps[id][k])
	return n


static func _seed(root: Node, camps: Array) -> void:
	if root == null or root.get_node_or_null("EnemySpawner") != null:
		return
	var fresh := {}                      # the seals this seeding guards
	_seal_kills = Travel.system_state("seal_guards")
	var fallen := _seal_kills.duplicate(true)
	for c: Dictionary in camps:
		var sid := String(c.get("seal", ""))
		if sid == "":
			continue
		if not fresh.has(sid):
			fresh[sid] = true
			_seal_camps[sid] = {}
			_seal_kills.erase(sid)       # counted again below: only this save's kills of guards the table still names
		_seal_camps[sid][str(c.at)] = (c.kinds as Array).size()
		for i in (c.kinds as Array).size():      # a guard put down stays down over a quit (_plant leaves its place empty)
			var key := "%s#%d" % [str(c.at), i]
			if (fallen.get(sid, {}) as Dictionary).has(key):
				(_seal_kills.get_or_add(sid, {}) as Dictionary)[key] = true
	var n := new()
	n.name = "EnemySpawner"
	n._camps = camps
	root.add_child(n)


## r28 kin (no class_name: loaded by path).
const KIN := {
	"bulwark": "res://core/enemy/bulwark.gd", "chanter": "res://core/enemy/chanter.gd",
	"burrower": "res://core/enemy/burrower.gd", "mite": "res://core/enemy/mite.gd",
	"gaunt": "res://core/enemy/gaunt.gd", "quiller": "res://core/enemy/quiller.gd", "tollman": "res://core/enemy/tollman.gd",
	# r34
	"pilgrim": "res://core/enemy/pilgrim.gd", "cinder": "res://core/enemy/cinder_caster.gd",
}
const PlacementCacheRef := preload("res://core/world/realm/placement_cache.gd")
const FloraRef := preload("res://core/world/realm/realm_flora.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const PATROL_PACE := 1.5           ## m/s a roaming camp walks its round at (every member alike: in step)
const UNSETTLED_R := 135.0         ## a hunting or homeward pawn is not put to sleep nearer than this (just past where bodies are drawn)
const PATROL_SEEN := 95.0          ## a roaming pack walks its round this far off (two or three bodies): over open ground it stood like statues till 46 m
const HIDE_R := 170.0              ## a sleeping pawn further than this is hidden (the bodies' draw range ends ~130 m)
var _camps: Array = []
var _empty: Array = []             ## the camps thinned out: no one stands there, their place is dressed
var _empty_view: Array = []        ## ...as the dressing sees them (_camp_view)
var _realm := false
var _slots: Array[Dictionary] = []
var _scripts: Dictionary = {}
static var _cap: CapsuleShape3D


func _ready() -> void:
	add_to_group(&"enemy_spawner")             # the minimap (ui/minimap.gd) lists seal guards from here
	_scripts["wretch"] = Wretch
	_scripts["husk"] = Husk
	_scripts["crawler"] = Crawler
	_scripts["leaper"] = Leaper
	_scripts["spitter"] = Spitter
	_scripts["ossuant"] = Ossuant
	for k: String in KIN:
		_scripts[k] = load(KIN[k])
	if Events.enemy_killed.is_connected(_on_killed) == false:
		Events.enemy_killed.connect(_on_killed)
	_plant()


func _plant() -> void:
	await get_tree().physics_frame
	if _realm:
		# the Realm builds its ground over many frames after this node exists: wait until its last
		# pass that shapes the ground (SummitDress runs after land, sites, the stamp and flora)
		var t0 := Time.get_ticks_msec()
		var host := get_parent()
		while is_inside_tree() and not host.has_meta("summit_dressed") and Time.get_ticks_msec() - t0 < Phys.BUILD_WAIT_MS:
			await get_tree().process_frame
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var t_plant := Time.get_ticks_usec()
	if _realm:
		_camps.append_array(ExploreCamps.camps.duplicate(true))        # the off-road destinations' own guards (explore_sites.gd), never thinned
		for camp: Dictionary in _empty:
			camp["empty"] = true
		_camps.append_array(_empty)
	var sols := _camp_picks(space)
	for ci in _camps.size():
		var camp: Dictionary = _camps[ci]
		var sol: Dictionary = sols[ci]
		var center: Vector3 = sol.center
		var why := String(sol.why)
		if camp.get("empty", false):
			if why == "":
				_empty_view.append({"center": center, "ats": [], "kinds": PackedStringArray(camp.kinds), "seal": "", "route": [], "empty": true})
			continue
		if why != "":
			var skip := String(camp.get("seal", ""))
			if skip != "" and _seal_camps.has(skip):
				(_seal_camps[skip] as Dictionary).erase(str(camp.at))   # a camp that never spawns guards nothing
				for i in (camp.kinds as Array).size():
					(_seal_kills.get(skip, {}) as Dictionary).erase("%s#%d" % [str(camp.at), i])
			push_warning("EnemySpawner: camp at %s skipped (%s)" % [camp.at, why])
			PlacementLog.skip("camps", "camp_%d_%d" % [int((camp.at as Vector3).x), int((camp.at as Vector3).z)], camp.at, why)
			continue
		var kinds: Array = camp.kinds
		var n := kinds.size()
		var sid := String(camp.get("seal", ""))
		if sid != "" and Travel.seals_broken.has(sid):
			continue                                  # a broken seal's guardians stay dead
		var route: Array = sol.route
		for i in n:
			var a := TAU * float(i) / float(maxi(n, 1)) + 0.15
			var ring: float = float(camp.get("r", 2.5)) if n > 1 else float(camp.get("r", 0.0))
			var off := Vector3(cos(a) * ring, 0.0, sin(a) * ring)
			var at: Vector3 = (sol.ats as Array)[i]
			var key := String(kinds[i])
			var look := ""
			if key.contains("@"):
				look = key.get_slice("@", 1)
				key = key.get_slice("@", 0)
			elif _realm:
				look = Tiers.region_variant(at, key)      # r34: the quarry's stone-bound, the mere's drowned
			var kind: GDScript = _scripts.get(key, _scripts.get("wretch"))
			if kind == null:
				continue
			var slot := {"at": at, "pawn": null, "pending": false, "kind": kind, "seal": sid, "key": "%s#%d" % [str(camp.at), i], "variant": look,
				"strict": bool(camp.get("strict", false)), "center": center}
			if route.size() > 1:
				var pts: Array[Vector3] = []
				for g3: Vector3 in route:
					pts.append(g3 + off)
				slot["patrol"] = pts
			if sid != "" and (_seal_kills.get(sid, {}) as Dictionary).has(slot.key):
				slot["sealed_dead"] = true
			_slots.append(slot)
	PlacementCacheRef.lap("camps plant", t_plant)
	var t_spawn := Time.get_ticks_usec()
	var heap0 := OS.get_static_memory_usage()
	var lazy_n := 0
	var near_c := _lazy_centre()
	for slot in _slots:
		if _is_lazy(slot, near_c):
			slot["lazy"] = true                  # raised when the wanderer comes within LAZY_R (_lazy_step), not under the cover
			_lazy.append(slot)
			lazy_n += 1
			continue
		if not slot.get("sealed_dead", false):
			_spawn(slot)
	print("LOADING_PHASE camps_lazy %d of %d slots left for the play" % [lazy_n, _slots.size()])
	# (the heap either side of the pawns: the build's step lines fold the camps into whichever stage was running)
	print("LOADING_PHASE camps_spawned %d pawns, heap %d MB before, %d MB after" % [_slots.size() - lazy_n, heap0 >> 20, OS.get_static_memory_usage() >> 20])
	PlacementCacheRef.lap("camps spawn", t_spawn)
	if _realm:
		_settle.call_deferred()            # the rares and a second look at every slot once the Realm's ground is final
		if Slice.full():                    # the Kindled Watch is outside the 30-minute slice (docs/DECISIONS.md)
			var t_wp := Time.get_ticks_usec()
			(load("res://core/world/watch/watch_posts.gd") as GDScript).call("build", get_parent() as Node3D)
			PlacementCacheRef.lap("watch posts", t_wp)
		var t_st := Time.get_ticks_usec()
		(load("res://core/world/mount/stables.gd") as GDScript).call("build", get_parent() as Node3D)   # r36 horses
		PlacementCacheRef.lap("stables", t_st)
		if get_parent().get_node_or_null("ReachState") == null:            # r36 the night progresses
			var rs: Node = ReachState.new()
			rs.name = "ReachState"
			get_parent().add_child(rs)
		if get_parent().get_node_or_null("RoamEvents") == null:            # r36 roaming events
			var roam: Node = (load("res://core/world/roam/roam_events.gd") as GDScript).new()
			roam.name = "RoamEvents"
			get_parent().add_child(roam)
	planted_done = true
	planted.emit()
	for sid: String in _seal_kills.keys():       # (every guard left standing fell in an earlier sitting: a camp was dropped from the table since)
		if seal_total(sid) > 0:
			_tally_seal(sid)


## The camps are planted before the Realm's last passes: the places built after them register their own ground,
## and TerrainStamp.settle moves the ground under the floors (up to a metre). Once the Realm is done every slot
## and patrol stop is set on the ground as it is and checked against the spawn rules again (a pawn standing far
## off is moved with its slot), then the rares find their haunts on it. `settled` is set when that is done.
var settled := false


func _settle() -> void:
	var host := get_parent()
	var t0 := Time.get_ticks_msec()
	while is_inside_tree() and not host.has_meta("realm_done") and Time.get_ticks_msec() - t0 < Phys.BUILD_WAIT_MS:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var t_settle := Time.get_ticks_usec()
	var player := _player()
	var moved := 0
	var fixes := _settle_picks(space)
	for si in _slots.size():
		var slot: Dictionary = _slots[si]
		if bool(slot.get("strict", false)):
			continue
		var at: Vector3 = slot.at
		var fix: Dictionary = fixes[si]
		var g: Vector3 = fix.g
		var pawn: Variant = slot.pawn
		if slot.has("patrol"):
			# each pawn walks its own line of the round (the camp's stops plus its place in the ring): every stop
			# on the ground as settled and on fair floor, else beside it
			var pts: Array[Vector3] = []
			pts.assign(fix.pts as Array)
			slot.patrol = pts
			if is_instance_valid(pawn) and pawn is Enemy:
				(pawn as Enemy).patrol.assign(pts)
		if g == Vector3.INF or g.distance_to(at) < 0.03:
			continue
		slot.at = g
		moved += 1
		if is_instance_valid(pawn) and pawn is Enemy and (pawn as Enemy).is_alive() and (player == null or player.global_position.distance_to(g) > 40.0):
			(pawn as Enemy).station(g)
	PlacementCacheRef.lap("camps settle", t_settle)
	print("ENEMYSPAWNER settled: %d of %d slots set on the final ground" % [moved, _slots.size()])
	_make_rares()
	settled = true
	CampDress.build(host as Node3D, _camp_view())      # every camp a place (core/world/realm/camp_dress.gd)


## The camps as the dressing sees them: [{center, ats (where each foe stands), kinds, seal, route}] (strict slots, the Crossing's, are left out).
func _camp_view() -> Array:
	var by_at := {}
	for camp: Dictionary in _camps:
		by_at[str(camp.at)] = camp
	var out := {}
	for slot: Dictionary in _slots:
		var ck := String(slot.key).get_slice("#", 0)
		if not by_at.has(ck) or bool(slot.get("strict", false)):
			continue
		if not out.has(ck):
			var camp: Dictionary = by_at[ck]
			var route: Array = []
			if slot.has("patrol"):
				route.assign(slot.patrol)
			out[ck] = {"center": slot.get("center", slot.at), "ats": [], "kinds": PackedStringArray(camp.kinds), "seal": String(camp.get("seal", "")), "route": route}
		(out[ck].ats as Array).append(slot.at)
	return out.values() + _empty_view


## Each slot's final footing once the Realm's ground is final: [{g: where it stands (INF: nowhere better), pts: its patrol's stops}] by
## slot (strict slots are left as they are). The same search as the planting's, on the finished ground: stored and read back the same way.
func _settle_picks(space: PhysicsDirectSpaceState3D) -> Array:
	var seed_view: Array = []
	for slot: Dictionary in _slots:
		seed_view.append([slot.at, slot.get("strict", false), slot.seal, slot.get("patrol", [])])
	var k := PlacementCacheRef.key("camps_settle", [seed_view, FloraRef.last_fp])
	var hit: Variant = PlacementCacheRef.load_picks("camps_settle", k)
	if hit != null and not PlacementCacheRef.verify and ((hit as Dictionary).fixes as Array).size() == _slots.size():
		PlacementCacheRef.note("camps_settle", "hit")
		return (hit as Dictionary).fixes as Array
	var fixes := _solve_settle(space)
	var picks := {"fixes": fixes}
	if hit == null:
		PlacementCacheRef.save_picks(k, picks)
		PlacementCacheRef.note("camps_settle", "miss")
		if PlacementCacheRef.verify:
			PlacementCacheRef.compare("camps_settle", k, picks, PlacementCacheRef.load_picks("camps_settle", k))
	else:
		PlacementCacheRef.compare("camps_settle", k, picks, hit)
	return fixes


## (30 Nov: audit EN-14) The stops were checked but the legs between them were walked straight over whatever lay there
## (a lip, deep water, a slope too steep, the rift's lava). Each leg of the round is felt in 3 m steps on the spawn rules'
## ground tests (a road and a crowded spot are fine to walk through); a stop whose leg in fails is dropped from the round,
## and a round left with fewer than two stops is none (the pawn holds its post).
static func _fair_round(space: PhysicsDirectSpaceState3D, pts: Array) -> Array:
	var out := pts.duplicate()
	var i := 0
	while out.size() >= 2 and i < out.size():
		if _leg_ok(space, out[i] as Vector3, out[(i + 1) % out.size()] as Vector3):
			i += 1
		else:
			out.remove_at((i + 1) % out.size())
	return out if out.size() >= 2 else []


static func _leg_ok(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var n := int(Vector2(b.x - a.x, b.z - a.z).length() / 3.0)
	for k in range(1, n + 1):
		var q := a.lerp(b, float(k) / float(n + 1))
		var h := SpawnRules.floor_at(space, Vector2(q.x, q.z), q.y + 3.0, 6.0)
		if h == Vector3.INF or absf(h.y - q.y) > 2.5:
			return false
		var r := SpawnRules.assess(space, h, {"ways": false, "safe": false})
		if float(r.water) > SpawnRules.WADE or float(r.drop) > SpawnRules.LIP_DROP or float(r.ny) < SpawnRules.MAX_SLOPE or String(r.why).contains("lava"):
			return false
	return true


func _solve_settle(space: PhysicsDirectSpaceState3D) -> Array:
	var out: Array = []
	for slot: Dictionary in _slots:
		var fix := {"g": Vector3.INF, "pts": []}
		out.append(fix)
		if bool(slot.get("strict", false)):
			continue
		var at: Vector3 = slot.at
		var opts := {"ways": String(slot.get("seal", "")) == ""}
		var g := SpawnRules.floor_at(space, Vector2(at.x, at.z), at.y + 3.0, 7.0)
		if g == Vector3.INF or not SpawnRules.ok(space, g, opts) or not WorldLanes.site_at(Vector2(g.x, g.z), 0.4).is_empty():
			var near := SpawnRules.find(space, Vector2(at.x, at.z), 4.0, at.y + 4.0, opts, at.y, 3.0)
			g = near if near != Vector3.INF else g
		fix.g = g
		if slot.has("patrol"):
			var pts: Array = []
			for q: Vector3 in slot.patrol:
				var h := SpawnRules.floor_at(space, Vector2(q.x, q.z), q.y + 3.0, 7.0)
				if h == Vector3.INF or not SpawnRules.ok(space, h, opts):
					var near := SpawnRules.find(space, Vector2(q.x, q.z), 3.5, q.y + 4.0, opts, q.y, 3.0)
					h = near if near != Vector3.INF else h
				pts.append(h if h != Vector3.INF else q)
			fix.pts = _fair_round(space, pts)
	return out


## Where every camp stands and each of its members: [{why, center, route, ats}] by camp. A search over the ground (rays, the spawn rules, the
## nearest fair floor), so a Realm build stores it (placement_cache.gd) under a key of the camps, the world and the sites registered so far
## (the ground a place was built over is a site) and reads it back after; a rebuild in the same night (tests, the Deeper Night) solves again.
func _camp_picks(space: PhysicsDirectSpaceState3D) -> Array:
	if not _realm:
		return _solve_camps(space)
	var k := PlacementCacheRef.key("camps_plant", [_camps, FloraRef.last_fp])
	var hit: Variant = PlacementCacheRef.load_picks("camps_plant", k)
	if hit != null and not PlacementCacheRef.verify and ((hit as Dictionary).sols as Array).size() == _camps.size():
		PlacementCacheRef.note("camps_plant", "hit")
		return (hit as Dictionary).sols as Array
	var sols := _solve_camps(space)
	var picks := {"sols": sols}
	if hit == null:
		PlacementCacheRef.save_picks(k, picks)
		PlacementCacheRef.note("camps_plant", "miss")
		if PlacementCacheRef.verify:
			PlacementCacheRef.compare("camps_plant", k, picks, PlacementCacheRef.load_picks("camps_plant", k))
	else:
		PlacementCacheRef.compare("camps_plant", k, picks, hit)
	return sols


func _solve_camps(space: PhysicsDirectSpaceState3D) -> Array:
	var out: Array = []
	for camp: Dictionary in _camps:
		var sol := {"why": "", "center": Vector3.ZERO, "route": [], "ats": []}
		var center := _ground(space, camp.at, float(camp.get("probe", 24.0)), bool(camp.get("strict", false)))
		var why := ""
		if Vector2(center.x - HAVEN.x, center.z - HAVEN.z).length() < HAVEN_R or Vector2(center.x - Endgame.O.x, center.z + 10.0).length() < 12.0:
			why = "haven"
		elif _realm and is_nan(_last_hit_y):
			why = "no ground"                       # e.g. the Crossing's head is not built
		elif _realm and not camp.get("strict", false) and not _camp_ground_ok(space, center, String(camp.get("seal", ""))):
			# a place built over it since it was set down (a site), or ground the spawn rules refuse (water, a lip, a
			# rock): the nearest fair ground within CAMP_MOVE keeps the camp where it was meant to be
			var moved := _camp_move(space, center, String(camp.get("seal", "")))
			if moved == Vector3.INF:
				var st := WorldLanes.site_at(Vector2(center.x, center.z), 1.0)
				why = ("inside site " + String(st.name)) if not st.is_empty() else "no fair ground: " + String(SpawnRules.assess(space, center).why)
			else:
				center = moved
		sol.why = why
		sol.center = center
		out.append(sol)
		if why != "":
			continue
		var kinds: Array = camp.kinds
		var n := kinds.size()
		var sid := String(camp.get("seal", ""))
		var route: Array = []
		for c2: Vector2 in camp.get("patrol", []):
			var g2 := _ground(space, Vector3(c2.x, float(camp.at.y), c2.y), float(camp.get("probe", 24.0)))
			if is_nan(_last_hit_y):
				continue
			if _realm and not SpawnRules.ok(space, g2):
				g2 = SpawnRules.find(space, Vector2(c2.x, c2.y), 6.0, g2.y + 8.0)   # a stop on a way, in a pool, on a lip: beside it
			if g2 != Vector3.INF:
				route.append(g2)
		sol.route = route
		var opts := {"ways": sid == ""}
		var ats: Array = []
		for i in n:
			var a := TAU * float(i) / float(maxi(n, 1)) + 0.15
			var ring: float = float(camp.get("r", 2.5)) if n > 1 else float(camp.get("r", 0.0))
			var off := Vector3(cos(a) * ring, 0.0, sin(a) * ring)
			var probe := center + off
			if _realm and not camp.get("strict", false):
				probe.y = float(camp.at.y)               # realm ground camps probe from high above
			var at := _ground(space, probe, float(camp.get("probe", 24.0)), bool(camp.get("strict", false)))
			if _realm and is_nan(_last_hit_y):
				at = center                               # no floor there (a cliff edge): stand at the camp
			elif _realm and not camp.get("strict", false) and not SpawnRules.ok(space, at, opts):
				# its place in the ring is water, a lip, a rock or the way: the nearest fair floor beside it, else the camp's
				var near := SpawnRules.find(space, Vector2(at.x, at.z), 3.0, center.y + 8.0, opts, center.y, 2.5)
				if near == Vector3.INF:
					near = SpawnRules.find(space, Vector2(center.x, center.z), ring + 2.5, center.y + 8.0, opts, center.y, 2.5)
				at = near if near != Vector3.INF else center
			ats.append(at)
		sol.ats = ats
	return out


## A camp's centre: off sites, off the ways (CAMP_BERTH; a seal guard's way is its post) and on ground the spawn
## rules take (core/life/encounters/spawn_rules.gd).
const CAMP_BERTH := 4.0
const CAMP_MOVE := 12.0


func _camp_ground_ok(space: PhysicsDirectSpaceState3D, at: Vector3, sid: String) -> bool:
	var q := Vector2(at.x, at.z)
	if not WorldLanes.site_at(q, 1.0).is_empty():
		return false
	if sid == "" and RealmLayout.path_dist(q) < CAMP_BERTH:
		return false
	var gap: Array = SpawnRules.safe_gap(q)
	if sid == "" and float(gap[0]) < float(gap[2]):
		return false                                    # never nearer a town (or the hub) than its camp margin
	return SpawnRules.ok(space, at, {"ways": sid == ""})


func _camp_move(space: PhysicsDirectSpaceState3D, at: Vector3, sid: String) -> Vector3:
	var r := 1.5
	while r <= CAMP_MOVE:
		var n := int(r * 1.6) + 6
		for k in n:
			var a := TAU * float(k) / float(n) + r * 0.37
			var g := SpawnRules.floor_at(space, Vector2(at.x + cos(a) * r, at.z + sin(a) * r), at.y + 10.0)
			if g != Vector3.INF and absf(g.y - at.y) < 4.0 and _camp_ground_ok(space, g, sid):
				return g
		r += 1.5
	return Vector3.INF


## r33: the named rares walk their haunts (core/enemy/rares.gd); their haunts are map markers.
const RARES := "res://core/enemy/rares.gd"
var rares: Node3D


func _make_rares() -> void:
	var host := get_parent() as Node3D
	if host == null or host.get_node_or_null("Rares") != null:
		return
	rares = (load(RARES) as GDScript).new() as Node3D
	host.add_child(rares)
	rares.call("setup", _scripts)


## The living guards of unbroken seals: [{pos: Vector3, seal: String, node: Enemy}] (the minimap's red rings).
func seal_guards() -> Array:
	var out: Array = []
	for slot in _slots:
		var sid := String(slot.get("seal", ""))
		if sid == "" or Travel.seals_broken.has(sid):
			continue
		var pawn: Variant = slot.pawn
		if is_instance_valid(pawn) and pawn is Node3D and (pawn as Node).is_inside_tree():
			out.append({"pos": (pawn as Node3D).global_position, "seal": sid, "node": pawn})
	return out


## The slots are looked at in turn, a share each frame (a whole pass every PASS seconds, as the half-second tick did), and
## at most one pawn a frame is woken, put to sleep or shown: the tick looked at all ~400 slots on one frame and woke a
## whole camp in it as the wanderer came within its range (each wake switches the processing of the pawn's ~70 nodes
## and its meshes' ranges, and the next frame starts them all at once). A camp now wakes over a few frames at 46 m.
const PASS := 0.5
const SHOWS := 4
var _cursor := 0

## Far camps are raised in play (Luke, 25 Nov, the load took too long: all ~340 pawns built under the cover were ~3.5 s). Only under
## the loading cover, and not seal guards or strict slots (the minimap, the seals' counts and the Crossing read them at once): a slot
## farther than LAZY_EAGER_R from where the wanderer starts waits as data (slot.lazy, pawn null) until the wanderer is within
## LAZY_R of it (past the bodies' draw range, so nothing rises in view), nearest first, one a frame. --no-lazy-camps: none.
const LAZY_EAGER_R := 220.0
const LAZY_R := 150.0
var _lazy: Array[Dictionary] = []


func _lazy_centre() -> Vector3:
	# (a headless run has no cover to shorten and the tests count every camp's pawns and their parts: all eager)
	if (OS.is_debug_build() and "--no-lazy-camps" in OS.get_cmdline_user_args()) or DisplayServer.get_name() == "headless" or get_tree().get_first_node_in_group(&"loading_screen") == null:
		return Vector3.INF
	var p := _player()
	return p.global_position if p != null else RealmLayout.SPAWN


func _is_lazy(slot: Dictionary, centre: Vector3) -> bool:
	if centre == Vector3.INF or bool(slot.get("strict", false)) or String(slot.get("seal", "")) != "":
		return false
	return (slot.at as Vector3).distance_to(centre) > LAZY_EAGER_R


func _lazy_step() -> void:
	if _lazy.is_empty() or get_tree().get_first_node_in_group(&"loading_screen") != null:
		return
	var player := _player()
	if player == null:
		return
	var pp := player.global_position
	var best := -1
	var bd := LAZY_R * LAZY_R
	for i in _lazy.size():
		var d2 := pp.distance_squared_to(_lazy[i].at)
		if d2 < bd:
			bd = d2
			best = i
	if best < 0:
		return
	# on a frame with room, a few frames after the last build (Staging.claim, as the respawns' prebuild): a camp coming inside
	# LAZY_R was raised one pawn a frame on consecutive frames (1.4-7 ms each) whatever the frame had to spare. At 150 m nothing
	# of it is in view, so waiting costs nothing; inside the bodies' draw range it is raised at once.
	if bd > 130.0 * 130.0 and not Staging.OFF and not Staging.claim(self):
		return
	var slot: Dictionary = _lazy[best]
	_lazy.remove_at(best)
	if bool(slot.get("lazy", false)):               # (a rest's refill may have raised it already)
		_spawn(slot)


func _process(delta: float) -> void:
	if not _refill_q.is_empty():
		_refill_step(delta)
	_lazy_step()
	var n := _slots.size()
	if n == 0:
		return
	var player := _player()
	# under the loading cover the pass is whole and nothing waits (as the tick was): the ~340 pawns planted awake sleep
	# at once there, not one a frame through the cover's first seconds (each awake pawn's AI and pose ran every frame)
	var covered := get_tree().get_first_node_in_group(&"loading_screen") != null
	var share := n if covered else mini(n, ceili(float(n) * minf(delta, 0.1) / PASS))
	var switched := false                                  # a pawn woken or put to sleep this frame
	var shown := 0                                         # pawns shown or hidden (cheaper: SHOWS a frame)
	for _j in share:
		if _cursor >= n:
			_cursor = 0
		var slot: Dictionary = _slots[_cursor]
		var pawn: Variant = slot.pawn
		if not is_instance_valid(pawn):
			if slot.get("lazy", false):
				_cursor += 1                          # not raised yet: nothing died, nothing to respawn
				continue
			# freed (killed and dissolved): `pawn is Enemy` on a freed object is a script error
			if not slot.get("sealed_dead", false) and not slot.pending:
				_schedule(slot, _respawn_delay(slot))
			elif slot.pending and not is_instance_valid(slot.get("ready")) and Staging.claim(self):
				_prebuild(slot)
			_cursor += 1
			continue
		if player == null or not (pawn is Enemy):
			_cursor += 1
			continue
		var enemy := pawn as Enemy
		var d2 := player.global_position.distance_squared_to(enemy.global_position)
		var awake := enemy.process_mode != Node.PROCESS_MODE_DISABLED
		# one that hunts (a bolt reaches 88 m) or walks home is let finish while its body is drawn: put to sleep by distance alone it froze
		# in mid-stride on the road where you outran it, and stood there till you came back
		var busy := awake and enemy.unsettled()
		var reach := maxf(enemy.sleep_range, UNSETTLED_R) if busy else enemy.sleep_range
		if d2 > reach * reach:
			# far past its body's draw range it is not shown at all, so its skin stops at its first check each frame
			# (the doubled Realm keeps a few hundred camp pawns asleep at any spot). Visibility flips only when it
			# changes (sleep() shows it): asleep, hidden and far, it is left alone.
			var far := d2 > HIDE_R * HIDE_R
			var show := not far and not enemy.visible
			var flip := show or (far and enemy.visible)
			if not covered and ((awake and switched) or (flip and shown >= SHOWS)):
				break                                   # this slot is the next frame's first
			if busy:
				enemy.rest_at_home()
			elif awake or show:
				enemy.sleep()
			if far and enemy.visible:
				enemy.visible = false
			switched = switched or awake
			shown += 1 if flip else 0
		elif not awake or not enemy.visible:
			if switched and not covered:
				break                                   # one wake a frame: this slot is the next frame's first
			enemy.wake()
			switched = true
		_cursor += 1


func _on_killed(enemy: Node) -> void:
	for slot in _slots:
		if slot.pawn == enemy:
			var sid: String = slot.get("seal", "")
			if sid != "":
				_count_seal_kill(sid, String(slot.key))
				slot["sealed_dead"] = true              # guardians of a seal do not come back
				return
			_schedule(slot, _respawn_delay(slot))
			return


func _count_seal_kill(sid: String, key: String) -> void:
	if Travel.seals_broken.has(sid):
		return
	if not _seal_kills.has(sid):
		_seal_kills[sid] = {}
	_seal_kills[sid][key] = true
	if not _tally_seal(sid):
		Events.seal_progress.emit(sid, (_seal_kills[sid] as Dictionary).size(), seal_total(sid))
		Travel.save_lazy()


## Every guard of it down: the seal breaks.
func _tally_seal(sid: String) -> bool:
	if Travel.seals_broken.has(sid) or (_seal_kills[sid] as Dictionary).size() < seal_total(sid):
		return false
	Events.seal_broken.emit(sid)
	_seal_kills.erase(sid)                       # (Travel.seals_broken says it now)
	return true


func _schedule(slot: Dictionary, delay: float) -> void:
	if slot.pending:
		return
	slot.pending = true
	get_tree().create_timer(delay, false, true).timeout.connect(_respawn.bind(slot))


func _respawn(slot: Dictionary) -> void:
	slot.pending = false
	if is_instance_valid(slot.pawn) and slot.pawn is Enemy and (slot.pawn as Enemy).is_alive():
		return                                    # refilled meanwhile (a rest): no second pawn
	var player := _player()
	var near_player := player != null and player.global_position.distance_to(slot.at) < KEEP_CLEAR
	if near_player or LightGrid.is_lit(slot.at) or _in_sight(slot.at):
		_schedule(slot, RETRY)
		return
	_spawn(slot)


## A refill never appears in plain view (Luke, 9 Nov: things pop in): within UNSEEN_R of the camera and inside its
## view, the slot waits and tries again (RETRY) until you have turned away or walked off.
const UNSEEN_R := 55.0
func _in_sight(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	return cam.global_position.distance_to(at) < UNSEEN_R and cam.is_position_in_frustum(at + Vector3.UP)


## The pawn a dead slot's respawn will raise, built now, unseen (Staging.stage: asleep, hidden, no collision, out of the
## foes' group), on a frame with room (Staging.claim): the respawn (or a rest's refill) only shows it. It was built in the
## frame it rose (1.4-7 ms warm).
func _prebuild(slot: Dictionary) -> void:
	var pawn := _make_pawn(slot)
	if pawn is Enemy:
		Staging.stage(pawn as Enemy)
		slot["ready"] = pawn
	elif pawn != null:
		pawn.queue_free()


func _spawn(slot: Dictionary) -> void:
	slot.erase("lazy")
	var ahead: Variant = slot.get("ready")
	slot.erase("ready")
	var pawn: Node = ahead as Node if is_instance_valid(ahead) else _make_pawn(slot)
	if pawn is Enemy and Staging.waiting(pawn as Enemy):
		Staging.rise(pawn as Enemy)
	if pawn != null:
		slot.pawn = pawn


func _make_pawn(slot: Dictionary) -> Node:
	var kind: GDScript = slot.kind
	if kind_hook.is_valid():
		var swap: Variant = kind_hook.call(slot)
		if swap is GDScript:
			kind = swap
	if kind == null:
		kind = _scripts.get("wretch")
	if kind == null:
		return null
	var host := get_parent()
	if host == null:
		return null
	var pawn: Node = kind.new()
	var look := String(slot.get("variant", ""))
	if dress_hook.is_valid():
		dress_hook.call(pawn, slot)                    # the director applies the slot's look itself
	elif look != "":
		Variants.pre(pawn, look)
		pawn.ready.connect(Variants.dress.bind(pawn, look), CONNECT_ONE_SHOT)
	host.add_child(pawn)
	if pawn.has_method("station"):
		pawn.station(slot.at)
	else:
		pawn.global_position = slot.at + Vector3(0.0, 0.05, 0.0)
	if slot.has("patrol") and pawn is Enemy:
		var en := pawn as Enemy
		en.patrol.assign(slot.patrol)
		en.roam = true
		en.patrol_speed = PATROL_PACE
		en.sleep_range = maxf(en.sleep_range, PATROL_SEEN)
	return pawn


## --- encounters additions -----------------------------------------------------------------------

func _respawn_delay(slot: Dictionary) -> float:
	var roams := String(slot.get("seal", "")) == ""
	var base := (REST_HOLD if hold_for_rest else RESPAWN_ROAM) if roams else RESPAWN
	# r36 the night progresses: a quiet country (its bell rung) and a kin faction's country wait longer
	return base * ReachState.respawn_mult(slot.at) if _realm else base


const ReachState := preload("res://core/world/night/reach_state.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")


## A rest at a fire: the dead roaming camp pawns come back (not seal guards, not within `min_dist` of the player, not in light:
## those keep their normal retry), all of them, or in a quiet country a share a rest (a third where its bell was rung). Returns how many will.
func refill(min_dist := 22.0) -> int:
	var player := _player()
	var n := 0
	_rests += 1
	for si in _slots.size():
		var slot: Dictionary = _slots[si]
		if slot.get("sealed_dead", false) or String(slot.get("seal", "")) != "" or bool(slot.get("queued", false)) or bool(slot.get("lazy", false)):
			continue                              # (lazy: whole, only not built yet; the first rest built every far camp of the Realm)
		if is_instance_valid(slot.pawn) and slot.pawn is Enemy and (slot.pawn as Enemy).is_alive():
			continue
		if player != null and player.global_position.distance_to(slot.at) < min_dist:
			continue
		if LightGrid.is_lit(slot.at) or (_realm and (si + _rests) % maxi(roundi(ReachState.respawn_mult(slot.at)), 1) != 0):
			continue
		slot["queued"] = true
		_refill_q.append(slot)
		n += 1
	return n


## A rest's refill raises its pawns one at a time, out of your sight, each on a frame with room (Staging.claim; at the latest every
## REFILL_WAIT s): every camp's dead rose in the frame you sat down at a fire, a 13.5 ms frame of scripts, and a camp in view of the
## fire blinked back into place, foe after foe.
const REFILL_WAIT := 0.25
var _refill_q: Array[Dictionary] = []
var _refill_t := 0.0
var _rests := 0


func _refill_step(delta: float) -> void:
	_refill_t += delta
	var slot: Dictionary = _refill_q.pop_front()
	if is_instance_valid(slot.pawn) and slot.pawn is Enemy and (slot.pawn as Enemy).is_alive():
		slot["queued"] = false
		return
	var player := _player()
	if _in_sight(slot.at) or (player != null and player.global_position.distance_to(slot.at) < REST_CLEAR):
		_refill_q.append(slot)                    # looked at again after the others, until you have turned away or gone
		return
	if _refill_t < REFILL_WAIT and not Staging.claim(self):
		_refill_q.push_front(slot)
		return
	_refill_t = 0.0
	slot["queued"] = false
	_spawn(slot)


## Encounters' mixed packs: one more roaming pawn at `at` (already on the ground), of `kind`.
## It respawns like any roaming slot. Returns the slot.
func add_slot(at: Vector3, kind: GDScript, key: String) -> Dictionary:
	var slot := {"at": at, "pawn": null, "pending": false, "kind": kind, "seal": "", "key": key}
	_slots.append(slot)
	if planted_done and _is_lazy(slot, _lazy_centre()):
		slot["lazy"] = true                       # (under the cover a far camp's own pawns are still data: so is this one)
		_lazy.append(slot)
	elif planted_done:
		_spawn(slot)
	return slot


## Live pawns of the camps (encounters retrofits tier looks onto ones planted before it loaded).
func slots() -> Array[Dictionary]:
	return _slots


## The Realm's tree colliders (RealmFlora's chunks).
static func _is_flora_body(n: Node) -> bool:
	if n == null:
		return false
	var nm := String(n.name)
	if nm == "FloraBody":
		return true
	var par := n.get_parent()
	return par != null and String(par.name).begins_with("Trees_")


var _last_hit_y := NAN     ## y of the last `_ground` hit (NAN when the probe found no floor)


## `up`: how far above `from` the probe starts (indoor camps pass ~1.5 so roofs aren't floors).
## `strict`: only probe straight down (no sideways search) and only accept ground within 4 m of
## `from` -- on the 5 m-wide stair the search used to drift off the edge into the chasm.
func _ground(space: PhysicsDirectSpaceState3D, from: Vector3, up := 24.0, strict := false) -> Vector3:
	if space == null:
		return Vector3(from.x, 0.6, from.z)
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(2.2, 0.0, 0.0), Vector3(-2.2, 0.0, 0.0),
		Vector3(0.0, 0.0, 2.2), Vector3(0.0, 0.0, -2.2),
		Vector3(3.4, 0.0, 2.0), Vector3(-3.4, 0.0, 2.0),
		Vector3(2.0, 0.0, -3.0), Vector3(-2.0, 0.0, -3.0),
	]
	var fallback := Vector3(from.x, 0.6, from.z)
	_last_hit_y = NAN
	if _cap == null:
		_cap = CapsuleShape3D.new()
		_cap.radius = 0.35
		_cap.height = 1.7
	if strict:
		offsets = [Vector3.ZERO]
	for off in offsets:
		var probe := from + off
		var q := PhysicsRayQueryParameters3D.create(
			probe + Vector3(0.0, up, 0.0),
			probe + Vector3(0.0, -80.0, 0.0)
		)
		q.collision_mask = Layers.WORLD
		var hit := space.intersect_ray(q)
		# a tree's trunk or the top of a rock face is no floor: a pawn set on one stood metres up in the wood
		var skipped: Array[RID] = []
		while not hit.is_empty() and skipped.size() < 6 and _is_flora_body(hit.collider as Node):
			skipped.append(hit.rid)
			q.exclude = skipped
			hit = space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit.get("normal", Vector3.UP)
		if n.y < 0.55:
			continue
		var at: Vector3 = hit.position
		if strict and absf(at.y - from.y) > 14.0:
			continue                                          # was 4: summit camps sat just off the band and never spawned
		fallback = at
		_last_hit_y = at.y
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _cap
		sq.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.86, 0.0))
		sq.collision_mask = Layers.WORLD
		if space.intersect_shape(sq, 1).is_empty():
			return at
	return fallback


func _player() -> Player:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Player
