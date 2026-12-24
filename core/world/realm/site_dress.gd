extends RefCounted
## Realm module "dress": the clutter of lived-in and fought-over ground, stood after everything else
## is built (so every collider, lane, interactable and nav edge is known): barrels, crates, sacks,
## firewood, benches, troughs, buckets, a handcart, hay, straw and fallen leaves in the squares and
## yards (dress_zones.gd); stones, kindling and leaves round the fire pads; rubble, cracked flagstones,
## bones and dead leaves round the rims of the boss floors; rubble and leaves at the wall's breaches.
## Nothing is placed on a walk lane (the villagers' nav edges, a path, the squares' lanes), near an
## interactable or a fire, on anything that is not bare terrain, or where a collider is. One
## MultiMesh per (zone, kind), a box or cylinder each on PROPS (prop_solids.gd; not the flat and the bones), visibility range with fade. Meshes: site_props.gd.
##   godot --path . -- --realm-modules=...,dress   (it needs the village for the lanes)

const Breakables := preload("res://core/world/reactive/breakables.gd")
const Footing := preload("res://core/world/footing.gd")
const Props := preload("res://core/world/realm/site_props.gd")
const ScalePilot := preload("res://core/world/realm/scale_pilot.gd")
const Zones := preload("res://core/world/realm/dress_zones.gd")
const VillageScript := preload("res://core/life/village/village.gd")
const PlacementCacheRef := preload("res://core/world/realm/placement_cache.gd")
const FloraRef := preload("res://core/world/realm/realm_flora.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Shelter := preload("res://core/weather/shelter.gd")
const ClothFree := preload("res://core/world/reactive/cloth_free.gd")
const Land := preload("res://core/world/realm/realm_land.gd")

const LANE_MARGIN := 0.9               ## clear of a walk lane's centreline by this plus the prop's radius
const KEEP_OFF := 1.7                  ## from an interactable, a fire, a lamp, a stall
const FOOT := {"crate": 0.45, "barrel": 0.36, "sack": 0.3, "firewood": 0.62, "bench": 0.85, "trough": 0.8, "bucket": 0.2,
	"cart": 1.3, "log": 0.55, "hay": 0.5, "kindling": 0.25, "straw": 0.2, "leaf": 0.2, "flag": 0.55, "flag2": 0.45,
	"rubble": 0.25, "rubble2": 0.25, "stone": 0.32, "stone2": 0.32, "bone": 0.3, "rib": 0.3, "skull": 0.15,
	"stall": 1.5, "stall2": 1.5, "stall3": 1.5, "cross": 1.9, "saltheap": 0.9, "trestle": 0.95, "goods": 1.0, "loadcart": 1.3}
const SMALL := ["straw", "leaf", "kindling", "bucket", "bone", "rib", "skull", "stone", "stone2", "rubble", "rubble2", "flag", "flag2"]
const FLAT := ["straw", "leaf", "flag", "flag2", "kindling"]      ## lie on the ground: slopes do not matter
const SOFT := ["bone", "rib", "skull"]                            ## (with FLAT) walked over: no collider (PropSolids)

static var stats: Dictionary = {}      ## zone id -> {kind: count} (last build; tests)
static var build_ms := 0
static var total := 0

static var _space: PhysicsDirectSpaceState3D
static var _walk: Array = []           ## [a Vector2, b Vector2, Rect2 bbox] lane segments (nav edges, the squares' lanes)
static var _avoid: Array[Vector2] = [] ## interactables, fires, lamps, stalls
static var _box: BoxShape3D
static var _q: PhysicsShapeQueryParameters3D
static var _made: Array = []           ## footprints placed in the zone being dressed: [Vector2, radius]
static var _out: Dictionary = {}       ## kind -> Array of [Transform3D, Color] (world)
static var _rng: RandomNumberGenerator          ## made per build, dropped with the night (Realm.release_caches)


static func build(root: Node) -> void:
	Breakables.warm(root)                       # (its boards wait for the first blow)
	if Zones.off():
		return
	var t0 := Time.get_ticks_msec()
	stats.clear()
	_feet.clear()
	total = 0
	var old := root.get_node_or_null("SiteDress")
	if old:
		old.free()
	await root.get_tree().physics_frame
	_space = (root as Node3D).get_world_3d().direct_space_state
	_ensure()
	_gather(root)
	var host := Node3D.new()
	host.name = "SiteDress"
	root.add_child(host)
	# every zone's search (what stands where) is stored (placement_cache.gd) under a key of the lanes and the fires it keeps clear of,
	# the world and the sites registered so far; a warm boot emits the stored spots
	var pk := PlacementCacheRef.key("site_dress", [_walk, _avoid, FloraRef.last_fp])
	var hit: Variant = PlacementCacheRef.load_picks("site_dress", pk)
	_zones_hit = (hit as Dictionary).zones as Dictionary if hit != null and not PlacementCacheRef.verify else null
	_zones_solved = {}
	for sq: Dictionary in Zones.squares():
		_zone(host, String(sq.id), sq.c, _search_square.bind(sq))
	var fires: Array[Vector2] = Zones.fire_points()
	for i in fires.size():
		var inside := false
		for sq: Dictionary in Zones.squares():
			if fires[i].distance_to(sq.c) < float(sq.r) + 2.0:
				inside = true
		if inside:
			continue
		_zone(host, "fire_%d" % i, fires[i], _fire_pad.bind(fires[i]))
	for rd: Dictionary in RealmLayout.RAIDS:
		if String(rd.id) == "summit":
			continue                                     # its floor is a deck over the chasm: the ring's "ground" is the cliff far below
		_zone(host, "raid_" + String(rd.id), rd.c, _raid.bind(rd))
	var bi := 0
	for b: Array in Zones.breaches():
		_zone(host, "breach_%d" % bi, b[0], _breach.bind(b[0]))
		bi += 1
	var picks := {"zones": _zones_solved}
	if hit == null:
		PlacementCacheRef.save_picks(pk, picks)
		PlacementCacheRef.note("site_dress", "miss")
		if PlacementCacheRef.verify:
			PlacementCacheRef.compare("site_dress", pk, picks, PlacementCacheRef.load_picks("site_dress", pk))
	elif PlacementCacheRef.verify:
		PlacementCacheRef.compare("site_dress", pk, picks, hit)
	else:
		PlacementCacheRef.note("site_dress", "hit")
	_zones_hit = null
	_zones_solved = {}
	_settle_life(host)
	build_ms = Time.get_ticks_msec() - t0
	var line := ""
	for id: String in stats:
		var n := 0
		for k: String in stats[id]:
			n += int(stats[id][k])
		line += "%s %d  " % [id, n]
		total += n
	print("SITE_DRESS %d props in %d ms: %s" % [total, build_ms, line])


## Does `n` (or the person it rides on: a peddler's Trade spot) walk about? (2 Dec, zz/rebuild_test: bodies 5629 then 5630) The
## wayfarers, the watch's patrols and the roaming folk are villager.gd people taken out of the "villager" group, and a horse strolls
## its paddock: where they stood when the dress ran moved its keep-outs, so the stored spots never matched (site_dress missed on every
## boot) and the fire by Reedholm's landing was dressed with 19 props on one build and 25 on another (with its solids since 1 Dec).
## (T-FLAKY-1, 2 Dec, probed: still 19 then 25 at ReedFire. The one keep-out that differed between the builds was an interactable
## at (-476, 438), by Reedholm's landing, kept on the first and gone on the second: Reedholm's stall-keeper's Trade spot (trade_spot.gd,
## a child of the person). folk_actor.gd people are plain Node3Ds the clock moves about (indoors at night, out by day), so where
## the spot stood, or whether it stood at all, went with the hour and the build's timing.)
const WALKERS := ["res://core/life/village/villager.gd", "res://core/world/mount/horse.gd", "res://core/items/loot_bag.gd",
	"res://core/life/folk/folk_actor.gd"]
static func _walker(n: Node) -> bool:
	for q: Node in [n, n.get_parent()]:
		var sc := q.get_script() as Script if q != null else null
		while sc != null:
			if sc.resource_path in WALKERS:
				return true
			sc = sc.get_base_script()
	return false


static var _zones_hit: Variant = null     ## the stored spots by zone id, or null (search)
static var _zones_solved := {}             ## zone id -> the spots a search found (stored when the build ends)
## zone id -> [xz, radius] of the props it stood: the settle life (lines, banners) keeps off them (30 Nov sweep: _free
## read only colliders and these have none, so a washing-line post or a banner pole could stand in a crate or a barrel)
static var _feet := {}


## One zone: its spots from the store or from `search`, then its meshes.
static func _zone(host: Node3D, id: String, c: Vector2, search: Callable) -> void:
	_begin(id)
	if _zones_hit != null and (_zones_hit as Dictionary).has(id):
		_out = ((_zones_hit as Dictionary)[id] as Dictionary).duplicate(true)
	else:
		search.call()
	_zones_solved[id] = _out.duplicate(true)
	_emit(host, id, c)
	var feet: Array = []
	for kind: String in _out:
		var r0 := float(FOOT.get(kind, 0.4))
		for e: Array in _out[kind]:
			var xf: Transform3D = e[0]
			feet.append([Vector2(xf.origin.x, xf.origin.z), r0 * xf.basis.get_scale().x])
	_feet[id] = feet


static func _search_square(sq: Dictionary) -> void:
	if int(sq.get("market", 0)) > 0:
		_market(sq)
	_square(sq)


# --- what must stay clear ------------------------------------------------------------------------

static func _gather(root: Node) -> void:
	_walk.clear()
	_avoid.clear()
	for l: Array in Zones.lanes():
		_walk.append([l[0], l[1], l[2]])
	var v := root.get_node_or_null("Village") as VillageScript
	if v and v.nav:
		var nav: RefCounted = v.nav
		var nodes: Dictionary = nav.get("nodes")
		var edges: Dictionary = nav.get("edges")
		var seen := {}
		for a: String in edges:
			for b: String in edges[a]:
				if seen.has(b + a):
					continue
				seen[a + b] = true
				var pa := Vector2((nodes[a] as Vector3).x, (nodes[a] as Vector3).z)
				var pb := Vector2((nodes[b] as Vector3).x, (nodes[b] as Vector3).z)
				_walk.append([pa, pb, Rect2(pa.min(pb), (pb - pa).abs()).grow(LANE_MARGIN + 1.6)])
		for id: String in nodes:
			var p := Vector2((nodes[id] as Vector3).x, (nodes[id] as Vector3).z)
			_walk.append([p, p, Rect2(p, Vector2.ZERO).grow(LANE_MARGIN + 1.6)])       # a seat or a post is a lane of length 0
		for key: String in v.anchors:
			var a3: Vector3 = v.anchors[key]
			_avoid.append(Vector2(a3.x, a3.z))
		for id: String in v.lamps:
			var lp: Vector3 = (v.lamps[id] as Dictionary).get("pos", Vector3.INF)
			if lp != Vector3.INF:
				_avoid.append(Vector2(lp.x, lp.z))
	# (the villagers are not kept clear of: they walk the lanes and stand at the nav nodes, both already kept clear of, and where one stands
	# when the dress runs depends on the clock, so a result that read them could never be stored and found again)
	# (T-FLAKY-1, 2 Dec: a light or a pickup carried by anything that moves (a folk actor's lantern, a body on a path) stood somewhere
	# else on each build, and the group's order is the order things were added: the kept-clear list, and so the stored key and the
	# fire by Reedholm's landing, changed between builds. Only things that stay put are kept clear of, snapped and sorted.)
	var still: Array[Vector2] = []
	for g: String in [Groups.INTERACTABLE, Groups.BRAZIER, Groups.LIGHT_SOURCE]:
		for n in root.get_tree().get_nodes_in_group(g):
			if n is Node3D and not n.is_in_group(&"villager") and not _moves(n):
				var gp := (n as Node3D).global_position
				still.append(Vector2(gp.x, gp.z).snapped(Vector2.ONE * 0.25))
	still.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	_avoid.append_array(still)
	# what a task will ask for or leave standing here later (a pickup, a left lantern, the peal's bell at the Keg) is not in the tree
	# yet: its floor is kept (both filled by the village, built before the dress)
	for path: String in ["res://core/story/quest_world.gd", "res://core/story/verb_world.gd"]:
		for sp: Variant in ((load(path) as GDScript).get("spots") as Dictionary).values():
			if sp is Vector3 and sp != Vector3.INF:
				_avoid.append(Vector2((sp as Vector3).x, (sp as Vector3).z).snapped(Vector2.ONE * 0.25))
	for p: Dictionary in WorldLanes.portals:
		var at: Vector3 = p.at
		_avoid.append(Vector2(at.x, at.z))
	for f in Zones.fire_points():
		_avoid.append(f)


static func _lane_d(p: Vector2) -> float:
	var best := INF
	for w: Array in _walk:
		if not (w[2] as Rect2).has_point(p):
			continue
		var a: Vector2 = w[0]
		var ab: Vector2 = (w[1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


# --- placing -------------------------------------------------------------------------------------

## The search objects (made per build; Realm.release_caches drops them with the night).
static func _ensure() -> void:
	if _q == null:
		_box = BoxShape3D.new()
		_q = PhysicsShapeQueryParameters3D.new()
		_q.shape = _box
		_q.collision_mask = Layers.WORLD | Layers.PROPS
	if _rng == null:
		_rng = RandomNumberGenerator.new()


static func _begin(id: String) -> void:
	_ensure()
	_made.clear()
	_out.clear()
	stats[id] = {}
	_rng.seed = hash(id) + 20261107


## Put one prop at xz if the spot is bare terrain, clear of lanes, interactables, colliders and the other
## props. `lift` stands it on something (a second crate); `v_fix` 0 or more takes that variant of its model, not the next in turn.
## Returns whether it was placed.
static func _put(kind: String, p: Vector2, yaw: float, scale := 1.0, lift := 0.0, tint := 0.1, v_fix := -1) -> bool:
	var pk := lerpf(1.0, ScalePilot.PROP, ScalePilot.flora_w(p.x, p.y))      # the Realm's scale: a yard's props are bigger (and what stands on them higher); each still passes every test below
	scale *= pk
	lift *= pk
	var rad: float = float(FOOT.get(kind, 0.4)) * scale
	if lift == 0.0:
		if _lane_d(p) < LANE_MARGIN + rad:
			return false
		for a: Vector2 in _avoid:
			if p.distance_squared_to(a) < (KEEP_OFF + rad * 0.5) * (KEEP_OFF + rad * 0.5):
				return false
		if RealmLayout.path_dist(p) < 1.2 + rad:
			return false
		for m: Array in _made:
			var lim := rad + float(m[1]) * 0.8
			if p.distance_squared_to(m[0] as Vector2) < lim * lim:
				return false
	var hit := _ground(p)
	if hit.is_empty():
		return false
	var nrm: Vector3 = hit.normal
	var y: float = hit.y
	if nrm.y < (0.8 if kind in FLAT else 0.9):
		return false                                   # (a slab on a cliff's face stands on edge)
	if Land.in_water(p.x, p.y):
		return false
	if lift == 0.0 and kind not in FLAT and _blocked(Vector3(p.x, y, p.y), rad, kind.begins_with("stall")):
		return false
	# the ground under the whole footprint, not the one ray at its middle: it sits on its lowest corner (the high side buried), and
	# ground that falls more than 0.5 m under it is no place for a stall or a crate (re-placed: the caller tries another spot)
	var drop := 0.0
	if kind not in FLAT and lift == 0.0:
		var ex := Vector2(cos(yaw), -sin(yaw)) * rad * 0.75
		var ez := Vector2(sin(yaw), cos(yaw)) * rad * 0.75
		var lo := y
		var hi := y
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var q := p + ex * sx + ez * sz
				var gq := Footing.terrain_y(_space, q.x, q.y, y)
				lo = minf(lo, gq)
				hi = maxf(hi, gq)
		if hi - lo > 0.5:
			return false
		drop = lo - y
	var bas := Basis(Vector3.UP, yaw)
	if kind in FLAT or kind in SMALL:
		bas = Basis(Quaternion(Vector3.UP, nrm.lerp(Vector3.UP, 0.3).normalized())) * bas
	var sink := 0.0
	match kind:
		"rubble", "rubble2", "stone", "stone2":
			sink = -0.09 * scale
		"flag", "flag2":
			sink = -0.05
			bas = bas * Basis(Vector3.RIGHT, _rng.randf_range(-0.12, 0.12)) * Basis(Vector3.FORWARD, _rng.randf_range(-0.12, 0.12))
	var v := _rng.randf_range(1.0 - tint, 1.0 + tint * 0.5)
	var col := Color(v, v, v, 1.0)
	if kind == "sack":
		col = Color(v * _rng.randf_range(0.9, 1.1), v, v * 0.9, 1.0)
	if not _out.has(kind):
		_out[kind] = []
	(_out[kind] as Array).append([Transform3D(bas.scaled(Vector3.ONE * scale), Vector3(p.x, y + drop + sink + lift, p.y)), col, v_fix])
	if lift == 0.0:
		_made.append([p, rad])
	return true


## {y, normal} of the bare terrain at p, or {} when the first thing hit going down is anything else.
static func _ground(p: Vector2) -> Dictionary:
	var gy := RealmLayout.ground(_space, p.x, p.y)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, gy + 2.2, p.y), Vector3(p.x, gy - 1.2, p.y), Layers.WORLD | Layers.PROPS)
	var h := _space.intersect_ray(ray)
	var past: Array[RID] = []
	for k in 3:                                    # (through a passer-by: where one walked when the dress ran is the clock's, not the land's)
		if h.is_empty() or not _passing(h.collider as Node):
			break
		past.append(h.rid)
		ray.exclude = past
		h = _space.intersect_ray(ray)
	if h.is_empty():
		return {}
	var c := h.collider as Node
	if c == null or not String(c.name).begins_with("Terrain"):
		return {}
	return {"y": (h.position as Vector3).y, "normal": h.normal}


## `awning`: a stall's cloth and posts stand to 2.6 m and reach out beyond its footprint, so its test box is tall and wide
## (an awning ran into a house's eave and left a 1.5 m lane between a post and the wall).
static func _blocked(p: Vector3, rad: float, awning := false) -> bool:
	if awning:
		_box.size = Vector3(rad * 2.0 + 0.9, 3.0, rad * 2.0 + 0.9)
		_q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 2.1)
	else:
		_box.size = Vector3(rad * 2.0 + 0.2, 1.1, rad * 2.0 + 0.2)
		_q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.95)
	for h in _space.intersect_shape(_q, 64):                  # (room for the terrain's faces and a rock: with a few, which came first was Jolt's order)
		var c := h.collider as Node
		if c and not String(c.name).begins_with("Terrain") and not _passing(c):
			return true
	return false


## A body that moves about (a person's or a horse's capsule, a foe): not the land's, so not what the dress keeps off (its spots are
## stored and must come out the same whatever the clock was).
## Does `n` ride on something that moves (a walker, a body the physics or a script moves, a path follower)?
static func _moves(n: Node) -> bool:
	var q := n
	while q != null:
		if q is CharacterBody3D or q is AnimatableBody3D or q is RigidBody3D or q is PathFollow3D or q.is_in_group(&"villager") or _walker(q):
			return true
		q = q.get_parent()
	return false


static func _passing(c: Node) -> bool:
	return c is CharacterBody3D or c is AnimatableBody3D or c is RigidBody3D or (c != null and _walker(c.get_parent()))


static func _ring(c: Vector2, d: float, ang: float) -> Vector2:
	return c + Vector2(cos(ang), sin(ang)) * d


# --- recipes -------------------------------------------------------------------------------------

## A square or yard: stores, firewood, benches and troughs on the rim, straw, leaves and stones over the rest.
static func _square(sq: Dictionary) -> void:
	var c: Vector2 = sq.c
	var r: float = sq.r
	var yard: bool = sq.kind == "yard"
	var clusters := 22 if yard else 16
	var cart_done := String(sq.id) == "hearthward"            # the ash-wife's cart stands there already
	for i in clusters * 3:
		if clusters <= 0:
			break
		var ang := _rng.randf() * TAU
		var p := _ring(c, r * _rng.randf_range(0.45, 1.06), ang)
		var yaw := ang + PI * 0.5 + _rng.randf_range(-0.4, 0.4)
		var pick := _rng.randf()
		var ok := false
		if pick < (0.4 if yard else 0.32):
			ok = _stores(p, yaw, yard)
		elif pick < 0.55:
			ok = _put("firewood", p, yaw) and (_put("log", p + Vector2(1.0, 0.4).rotated(yaw), yaw + 0.5, 0.8) or true)
		elif pick < 0.7:
			ok = _put("bench", p, yaw) and (_put("bucket", p + Vector2(1.1, 0.2).rotated(yaw), 0.0) or true)
		elif pick < 0.8:
			ok = _put("trough", p, yaw) and (_put("bucket", p + Vector2(-1.1, 0.1).rotated(yaw), 0.0) or true)
		elif pick < 0.9 and yard:
			ok = _put("hay", p, yaw) and (_put("hay", p + Vector2(0.9, 0.2).rotated(yaw), yaw + 0.4) or true)
		elif pick < 0.95 and not cart_done:
			cart_done = _put("cart", p, yaw)
			ok = cart_done
		else:
			ok = _put("sack", p, yaw)
		if ok:
			clusters -= 1
	# the loose litter of a used place: straw where goods were handled, leaves in the corners, small stones
	_scatter("straw", c, r * 1.05, 16 if yard else 10, 0.9, 1.7)      # a few wisps: 42-58 lay across the paving like map marks
	_scatter("leaf", c, r * 1.1, 58, 1.1, 1.9)
	var traded := int(sq.get("market", 0)) > 0
	_scatter("stone", c, r * 1.05, 7 if traded else 28, 0.9, 1.4)      # a market's cobbles are swept: a few stones, not a field of eggs
	_scatter("stone2", c, r * 1.05, 4 if traded else 14, 0.9, 1.3)
	_scatter("kindling", c, r * 0.95, 9, 1.1, 1.5)


## A trading square: a stepped cross near the middle, `market` awninged stalls ringed round it facing in, each with
## a table or a stack of goods in front and salt or sacks beside, a loaded cart or two. Placed before the rest of
## the dressing so the big pieces take their ground first; every one still keeps off lanes, fires and colliders.
static func _market(sq: Dictionary) -> void:
	var c: Vector2 = sq.c
	var r: float = sq.r
	var n := int(sq.market)
	var kinds := ["stall", "stall2", "stall3"]
	for i in 30:
		var q := c + Vector2(_rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5))
		if _put("cross", q, _rng.randf() * TAU, 1.0, 0.0, 0.05):
			break
	var a0 := _rng.randf() * TAU
	var placed := 0
	for i in n * 60:
		if placed >= n:
			break
		var ang := a0 + float(placed) * TAU / float(n) + _rng.randf_range(-0.6, 0.6)
		var p := _ring(c, r * _rng.randf_range(0.5, 0.95), ang)
		var inward := (c - p).normalized()
		var yaw := atan2(inward.x, inward.y) + _rng.randf_range(-0.2, 0.2)
		if not _put(kinds[placed % 3], p, yaw, 1.0, 0.0, 0.06):
			continue
		placed += 1
		var side := Vector2(inward.y, -inward.x)
		_put("trestle" if placed % 2 == 0 else "goods", p + inward * 2.7 + side * _rng.randf_range(-0.6, 0.6), yaw + _rng.randf_range(-0.4, 0.4))
		_put("saltheap" if placed % 3 != 1 else "goods", p + side * (2.5 if placed % 2 == 0 else -2.5) + inward * 0.8, _rng.randf() * TAU)
		_put("sack", p - inward * 1.7 + side * 0.9, _rng.randf() * TAU)
	for i in 2:
		for t in 30:
			if _put("loadcart", _ring(c, r * _rng.randf_range(0.4, 0.8), _rng.randf() * TAU), _rng.randf() * TAU):
				break
	print("MARKET %s: %d of %d stalls stood" % [sq.id, placed, n])
	if String(sq.id) == "saltmarket":
		_scatter("saltheap", c, r * 0.95, 9, 0.8, 1.2)


static func _stores(p: Vector2, yaw: float, yard: bool) -> bool:
	var ok := _put("barrel", p, yaw)
	if _put("barrel", p + Vector2(0.72, 0.1).rotated(yaw), yaw + 1.1, 0.95):
		ok = true
	var crate_at := p + Vector2(0.1, 0.95).rotated(yaw)
	var low := _rng.randf_range(0.9, 1.15)
	# a stack is two of the plain crate (some variants are a heap or carry a sack), the upper one on the lower's lid
	var stacked := _put("crate", crate_at, yaw + 0.2, low, 0.0, 0.1, 0)
	if stacked:
		ok = true
		if _rng.randf() < 0.45:
			_put("crate", crate_at, yaw + 0.7, 0.8, 0.675 * low, 0.1, 0)
	if _put("sack", p + Vector2(-0.7, 0.5).rotated(yaw), yaw + 2.0):
		ok = true
	if yard and _rng.randf() < 0.6:
		_put("sack", p + Vector2(-0.5, 1.2).rotated(yaw), yaw + 0.5)
	return ok


static func _scatter(kind: String, c: Vector2, r: float, n: int, rmin: float, rmax: float) -> void:
	var done := 0
	for i in n * 4:
		if done >= n:
			break
		var p := _ring(c, r * sqrt(_rng.randf_range(rmin * rmin * 0.3, 1.0)), _rng.randf() * TAU)
		if _put(kind, p, _rng.randf() * TAU, _rng.randf_range(rmin + 0.3, rmax), 0.0, 0.18):
			done += 1


## A fire pad: a broken ring of stones, kindling and ash-dark leaves, a log to sit on.
static func _fire_pad(f: Vector2) -> void:
	var a0 := _rng.randf() * TAU
	for i in 11:
		var a := a0 + float(i) * TAU / 11.0 + _rng.randf_range(-0.18, 0.18)
		if _rng.randf() < 0.14:
			continue                                     # a gap: the ring is a camp's, not a wall's
		_put("stone" if i % 3 else "stone2", _ring(f, _rng.randf_range(2.0, 3.0), a), _rng.randf() * TAU, _rng.randf_range(1.3, 2.0))
	_put("log", _ring(f, 2.6, a0 + 1.0), a0 + 1.0 + PI * 0.5, 1.0)
	_put("log", _ring(f, 2.9, a0 + 2.6), a0 + 2.6 + PI * 0.5, 0.85)
	_put("kindling", _ring(f, 1.8, a0 + 3.0), a0)
	_put("kindling", _ring(f, 2.0, a0 + 4.4), a0 + 1.0)
	_put("kindling", _ring(f, 1.6, a0 + 5.2), a0 + 0.4)
	_put("bucket", _ring(f, 3.1, a0 + 0.4), a0)
	_put("firewood", _ring(f, 3.4, a0 + 1.8), a0 + 1.8)
	_scatter("leaf", f, 5.2, 16, 0.5, 1.1)
	_scatter("straw", f, 4.4, 7, 0.5, 1.0)
	_scatter("kindling", f, 3.6, 4, 0.6, 1.0)


## A boss floor's rim: rubble, cracked flagstones, bones and dead leaves in a band along the wall; the
## fighting space (everything inside the band) and the gate stay clear.
static func _raid(rd: Dictionary) -> void:
	var c: Vector2 = rd.c
	var r: float = rd.r
	var gate: Vector2 = rd.gate
	var wide := float(rd.get("rx", r)) / r            # an oval floor is this much wider east to west (RealmLayout.raid_d)
	var gate_ang := Vector2((gate.x - c.x) / wide, gate.y - c.y).angle()
	var n := int(r * 2.4)
	var placed := 0
	for i in n * 4:
		if placed >= n:
			break
		var ang := _rng.randf() * TAU
		if absf(angle_difference(ang, gate_ang)) < 0.42:
			continue                                     # the way in stays clear
		var p := _ring(c, r - _rng.randf_range(1.2, 5.0), ang)
		p.x = c.x + (p.x - c.x) * wide
		var pick := _rng.randf()
		var ok := false
		if pick < 0.34:
			ok = _put("rubble" if _rng.randf() < 0.6 else "rubble2", p, _rng.randf() * TAU, _rng.randf_range(1.3, 2.4))
			if ok:
				for j in 2:
					_put("rubble", p + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7)), _rng.randf() * TAU, _rng.randf_range(1.0, 1.7))
		elif pick < 0.58:
			ok = _put("flag" if _rng.randf() < 0.6 else "flag2", p, _rng.randf() * TAU, _rng.randf_range(1.2, 1.9))
		elif pick < 0.78:
			var kind: String = ["bone", "rib", "skull", "bone"][_rng.randi() % 4]
			ok = _put(kind, p, _rng.randf() * TAU, _rng.randf_range(0.9, 1.3))
			if ok:
				_put("bone", p + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6)), _rng.randf() * TAU)
		else:
			ok = _put("leaf", p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.4))
		if ok:
			placed += 1


## The wall's breach: fallen stones and leaves heaped to either side of the way through.
static func _breach(b: Vector2) -> void:
	for i in 56:
		var p := b + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-7.0, 7.0))
		var pick := _rng.randf()
		if pick < 0.45:
			_put("rubble" if _rng.randf() < 0.6 else "rubble2", p, _rng.randf() * TAU, _rng.randf_range(1.4, 2.8))
		elif pick < 0.6:
			_put("flag" if _rng.randf() < 0.5 else "flag2", p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.4))
		elif pick < 0.7:
			_put("stone", p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.6))
		else:
			_put("leaf", p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.4))
	_scatter("leaf", b, 8.0, 8, 0.5, 1.2)


# --- things that move ----------------------------------------------------------------------------

const WEST := "res://core/world/realm/realm_pois_west_marches.gd"

## Washing lines and banners stirring in the wind (Sway), embers off the forges' hearths. Every one placed where nobody walks, like
## the clutter. (The chimneys' smoke is the builders' own.)
static func _settle_life(host: Node3D) -> void:
	var life := Node3D.new()
	life.name = "SettleLife"
	host.add_child(life)
	var n_line := 0
	var n_banner := 0
	for sq: Dictionary in Zones.squares():
		_made = (_feet.get(String(sq.id), []) as Array).duplicate()
		_rng.seed = hash(String(sq.id)) + 77
		if _line(life, sq.c, sq.r):
			n_line += 1
		if String(sq.id) != "hearthward" and _banner(life, sq.c, sq.r):
			n_banner += 1
	# embers rising from the forges' hearths: Hearthward's, and Weirford's under the smithy's stack (realm_pois_west_marches.gd puts
	# the hearth there from the same chimney())
	var n_ember := 0
	var west := load(WEST) as GDScript
	var smithy: Dictionary = ScalePilot.bld("smithy", (west.get_script_constant_map().BLD as Dictionary).smithy)
	var cz: Vector3 = west.call("chimney", smithy)
	var under := Basis(Vector3.UP, float(smithy.yaw)) * Vector3(cz.x, 0.0, cz.z) * float(smithy.get("s", 1.0))
	var forge := (smithy.at as Vector2) + Vector2(under.x, under.z)
	for hp: Vector2 in [ScalePilot.xz(Vector2(9.6, 61.3)), forge]:
		var gy := RealmLayout.ground(_space, hp.x, hp.y) + (1.2 if hp == forge and ScalePilot.on() else 0.0)        # the pilot's forge stands on the smithy's floor
		_emitter(life, "Embers", Vector3(hp.x, gy + 1.0, hp.y), Color(1.0, 0.5, 0.16), {"count": 6, "life": 1.8, "speed": Vector2(0.3, 0.8), "size": 0.035, "gravity": -0.5, "radius": 0.18, "additive": true, "spread": 35.0})
		n_ember += 1
	stats["settle_life"] = {"washing_line": n_line, "banner": n_banner, "forge_embers": n_ember}
	_feet.clear()
	_made.clear()


static func _emitter(parent: Node3D, nm: String, at: Vector3, col: Color, opts: Dictionary) -> void:
	var p := Vfx.emitter(col, opts)
	if p == null:
		return
	p.name = nm
	parent.add_child(p)
	p.global_position = at
	p.visibility_range_end = 60.0
	p.emitting = true


## A clear spot (ground y or NAN) for something `rad` wide that needs no foot-print kept.
static func _free(p: Vector2, rad: float) -> float:
	if _lane_d(p) < LANE_MARGIN + rad or RealmLayout.path_dist(p) < 1.2 + rad:
		return NAN
	for a: Vector2 in _avoid:
		if p.distance_squared_to(a) < (KEEP_OFF + rad * 0.5) * (KEEP_OFF + rad * 0.5):
			return NAN
	for m: Array in _made:
		var lim := rad + float(m[1]) * 0.8
		if p.distance_squared_to(m[0] as Vector2) < lim * lim:
			return NAN
	var hit := _ground(p)
	if hit.is_empty() or Land.in_water(p.x, p.y) or (hit.normal as Vector3).y < 0.9:
		return NAN
	if _blocked(Vector3(p.x, float(hit.y), p.y), rad):
		return NAN
	return float(hit.y)


## A washing line between two posts on the square's rim, three cloths on it.
static func _line(life: Node3D, c: Vector2, r: float) -> bool:
	for i in 60:
		var ang := _rng.randf() * TAU
		var p := _ring(c, r * _rng.randf_range(0.8, 1.15), ang)
		var yaw := _rng.randf() * TAU
		var dir := Vector2(cos(yaw), -sin(yaw))
		var ys: Array[float] = []
		var ok := true
		for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var y := _free(p + dir * 3.2 * t, 0.5)
			if is_nan(y):
				ok = false
				break
			ys.append(y)
		if not ok or absf(ys[4] - ys[0]) > 0.4:
			continue
		var k := OssKit.new()
		k.keep_lanes = false
		var rope_y := 2.1
		for e: int in [0, 4]:
			var q := p + dir * 3.2 * float(e) * 0.25
			k.box("wood", Vector3(q.x, ys[e] + rope_y * 0.5, q.y), Vector3(0.1, rope_y + 0.1, 0.1), Basis.IDENTITY, false, 0.9)
		var mid := p + dir * 1.6
		var fall := ys[4] - ys[0]                        # the rope runs from post top to post top
		k.box("iron", Vector3(mid.x, (ys[0] + ys[4]) * 0.5 + rope_y, mid.y), Vector3(0.02, 0.02, Vector2(3.2, fall).length()), Basis(Vector3.UP, yaw + PI * 0.5) * Basis(Vector3.RIGHT, -atan2(fall, 3.2)), false, 0.7)
		k.commit(life, "LineBody")
		var wash: Array = []
		for f: float in [0.12, 0.42, 0.7]:
			var q2 := p + dir * 3.2 * f
			# (30 Nov sweep: each cloth hangs from the rope where it is: it read the first post's ground for all three. 24 Dec: they were
			# flags, held by one side: they swung off their own rope in any wind. Pegged along it now, the hem free: cloth_free.gd)
			wash.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(0.7, 0.95 - 0.12 * float(wash.size() % 2), 1.0)), Vector3(q2.x, lerpf(ys[0], ys[4], f) + rope_y + 0.01, q2.y)))
		var lin := OssKit.multimesh(ClothFree.linen(), wash, ClothFree.mat(), true)
		lin.name = "Washing"
		lin.visibility_range_end = 90.0
		lin.visibility_range_end_margin = 10.0
		life.add_child(lin)
		_made.append([p + dir * 1.6, 2.0])
		return true
	return false


## A banner on a pole.
static func _banner(life: Node3D, c: Vector2, r: float) -> bool:
	for i in 60:
		var p := _ring(c, r * _rng.randf_range(0.6, 1.0), _rng.randf() * TAU)
		var y := _free(p, 0.7)
		if is_nan(y):
			continue
		var k := OssKit.new()
		k.keep_lanes = false
		k.box("wood", Vector3(p.x, y + 1.6, p.y), Vector3(0.1, 3.2, 0.1), Basis.IDENTITY, false, 0.9)
		k.commit(life, "BannerBody")
		Sway.flag(life, Vector3(p.x + 0.05, y + 2.9, p.y), _rng.randf() * TAU, "plaster", Vector2(0.75, 1.1), 5)
		return true
	return false


# --- emit ----------------------------------------------------------------------------------------

## Which of these crates stand on another crate (FinalSeat's `rest`: 2 goes with the land under it, 0 stands on the land). Without it the
## upper crate of a stack was set down on the ground, inside the lower one.
static func _on_another(list: Array, idx: Array) -> PackedByteArray:
	var out := PackedByteArray()
	for i: int in idx:
		var p := (list[i][0] as Transform3D).origin
		var up := 0
		for l: Array in list:
			var d := p - (l[0] as Transform3D).origin
			if d.y > 0.3 and Vector2(d.x, d.z).length_squared() < 0.09:
				up = 2
				break
		out.append(up)
	return out


## One node at the zone's centre (visibility range measures to the node origin) with a MultiMesh per kind.
static func _emit(host: Node3D, id: String, c: Vector2) -> void:
	if _out.is_empty():
		return
	var gy := RealmLayout.ground(_space, c.x, c.y)
	var zone := Node3D.new()
	zone.name = "Dress_" + id
	host.add_child(zone)
	zone.position = Vector3(c.x, gy, c.y)
	for kind: String in _out:
		var list: Array = _out[kind]
		var d := Props.get_prop(kind)
		if d.is_empty():
			continue
		# one MultiMesh per (variant, set): a glb prop has a mesh per material set
		var groups: Array = []
		if d.has("variants"):
			var vs: Array = d.variants
			var win := mini(vs.size(), Props.window(kind)) if Props.window(kind) > 0 else vs.size()
			var off := absi(hash(id)) % vs.size() if win < vs.size() else 0       # this zone's window into the variant pool
			var by_v := {}
			for i in list.size():
				var v := (off + Props.variant(kind, i, win)) % vs.size()
				if int(list[i][2]) >= 0:
					v = int(list[i][2])
				if not by_v.has(v):
					by_v[v] = []
				(by_v[v] as Array).append(i)
			for v: int in by_v:
				for part: Dictionary in vs[v]:
					groups.append({"mesh": part.mesh, "mat": part.mat, "idx": by_v[v]})
				if not (vs[v] as Array).is_empty():
					groups[groups.size() - (vs[v] as Array).size()]["solid"] = PropSolids.box_of(vs[v])   # (one collider a prop, on its first part)
		else:
			groups.append({"mesh": d.mesh, "mat": d.mat, "idx": range(list.size()), "solid": (d.mesh as Mesh).get_aabb()})
		var bodies: StaticBody3D = null          # the solids of the prop whose parts are being drawn (its first part carries them)
		for g: Dictionary in groups:
			var idx: Array = g.idx
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = g.mesh
			mm.instance_count = idx.size()
			for k in idx.size():
				var xf: Transform3D = list[idx[k]][0]
				mm.set_instance_transform(k, Transform3D(xf.basis, xf.origin - zone.position))
				mm.set_instance_color(k, list[idx[k]][1])
			if kind == "crate":
				mm.set_meta(&"rest", _on_another(list, idx))
			var mmi := MultiMeshInstance3D.new()
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
			mmi.name = "Dress_" + kind
			mmi.add_to_group(&"final_seat")
			mmi.multimesh = mm
			if g.mat:
				mmi.material_override = g.mat
			if kind == "saltheap" and String((g.mesh as Mesh).resource_name).contains("daub"):
				# (15 Dec, the visual audit of 14 Dec, item 12: the heap wore the plaster set, a flagstone net wrapped round a mound)
				var salt := ShaderMaterial.new()
				salt.shader = load("res://world/realm/salt_heap.gdshader")       # raked coarse salt: no pattern larger than a clod
				mmi.material_override = salt
			var small := kind in SMALL
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(d.shadow) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.extra_cull_margin = 2.0
			mmi.visibility_range_end = 46.0 if small else 80.0
			mmi.visibility_range_end_margin = 5.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.set_meta("site_owned", true)
			mmi.add_to_group(Groups.CULL_SKIP)
			zone.add_child(mmi)
			if g.has("solid") and kind not in FLAT and kind not in SOFT:
				# (1 Dec, the collide audit: the dress had no collision, so its crates, barrels, stalls and rubble were walked through)
				var xfs: Array = []
				for k in idx.size():
					var sx: Transform3D = list[idx[k]][0]
					xfs.append(Transform3D(sx.basis, sx.origin - zone.position))
				# a stall: its counter, back and awning, not one box round the whole (it sealed the space under the cloth, 1 Dec)
				var sb := (Shelter.stall_bodies(zone, xfs, true, "Solid_" + kind) if not PropSolids.off() else null) if kind.begins_with("stall") \
					else (PropSolids.add_file(zone, "market_cross", (d.variants as Array)[0], xfs, "Solid_" + kind) if kind == "cross" \
					else PropSolids.add(zone, g.solid, xfs, "Solid_" + kind))      # (the cross by its own steps and shaft, not one drum)
				if sb != null:
					mmi.set_meta(&"solids", sb)
				bodies = sb
			elif g.has("solid"):
				bodies = null
			if bodies != null:
				Breakables.draws(bodies, kind, mmi)
		stats[id][kind] = list.size()
