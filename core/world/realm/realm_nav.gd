class_name RealmNav
extends RefCounted
## Realm module (last before the cull): one navigation mesh for the whole night, baked from the static
## collision on layer WORLD, so enemies (core/enemy/nav_assist.gd) can path round mazes, benches, pits
## and raid-room walls when their cheap straight-line steering is blocked.
##
## - Source geometry is parsed on the main thread (cheap next to the bake), then
##   NavigationServer3D bakes it on a worker thread. The loading screen waits at most WAIT_MS for it;
##   a bake that is late installs itself when it lands, and until then enemies simply keep flat steering.
## - The result is cached through GenCache, keyed on a hash of the parsed collision plus the bake
##   settings: identical geometry (every run of the same layout) skips the bake, any change rebuilds.
## - Cell size 0.5 (agent radius is one cell), cell height 0.2. The default map is set to match, or the
##   server refuses to merge the region's edges.

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")
const SELF := "res://core/world/realm/realm_nav.gd"
const CELL := 0.5
const CELL_H := 0.125                     ## binary-exact, so MAX_CLIMB is a whole number of these (the bake floors the climb to voxels and warned at 0.65 / 0.2)
const AGENT_RADIUS := 0.5
const AGENT_HEIGHT := 1.875                ## 15 cells of CELL_H: the bake ceils the height to whole cells (1.8 baked as 1.875 and warned once a tile, 30 Nov)
const MAX_CLIMB := 0.625                  ## with a 0.5 m cell the ledge filter drops ramps steeper than atan(climb / cell): 0.4 lost every 27 degree stair (the fen and Counting stairs)
const MAX_SLOPE := 40.0
const WAIT_MS := 20000                    ## the loading screen never waits longer than this (twice the ground, was 12 s)
const AREA := AABB(Vector3(-567.0, -60.0, -253.5), Vector3(1134.0, 105.0, 846.0))     ## BOUNDS + 12 m (was x -272..272, z -160..252); nothing walks above y 45 (the probe point used to land on a Crowns peak island, which the map took ~27 s to answer for)

## Last build's numbers (read by zz/nav_test). "key" is the cache key (every WORLD collider described), set as soon as it
## is known, before the bake: LavaWorks keys its bank map on it.
static var info := {}


## The Realm is baked in tiles. One bake's polygon mesh holds 65,535 vertices at most: the whole Marches' Realm stood at
## 65,726 on 13 Nov, so it was split in halves north and south of SPLIT_Z (on open ground south of the Pilgrims'
## Road: no building, stair or tier stands across the line; a split at x 0 cut the Ossuary's tiers). The Far Reaches
## doubled the ground again: the middle (the Marches' width) keeps its two halves and gains a third south of
## SOUTH_Z (open fields below the downs' scarp), and the West and East Reaches are tiles of their own beyond
## x +-REACH_X (the Marches' old edges, where nothing is built across the line). Tiles overlap by SEAM metres and the
## server joins them where their polygons overlap.
const SPLIT_Z := 112.5
const SOUTH_Z := 352.5
const NORTH_Z := -70.5               ## the middle's north half stood past one bake's 65,535 vertices at the 1.5x spread and baked empty (24 Nov): split again
const REACH_X := 393.0
## The middle's south tile (past SOUTH_Z) stood past rcBuildPolyMesh's vertex limit on 2 Dec and baked empty (no nav south of
## z 355: every camp, guardian and chase there off the mesh). Cut in three at these x: west of the castellum's stair
## (x -60) and the aqueduct's walkable deck (x -54..78), east of it and short of the Southwood (x 208); Fallowmere
## (x -267..-199) and the scarecrow field stay whole in the west third.
const DEEP_XS := [-130.0, 140.0]
const SEAM := 3.0


## The baking boxes (AREA cut into tiles).
static func tiles() -> Array[AABB]:
	var a := AREA
	var y0 := a.position.y
	var hy := a.size.y
	var out: Array[AABB] = []
	var xs := [[a.position.x, -REACH_X + SEAM], [-REACH_X - SEAM, REACH_X + SEAM], [REACH_X - SEAM, a.end.x]]
	for xi in xs.size():
		var x0: float = xs[xi][0]
		var x1: float = xs[xi][1]
		var zs := [[a.position.z, a.end.z]] if xi != 1 else [[a.position.z, NORTH_Z + SEAM], [NORTH_Z - SEAM, SPLIT_Z + SEAM], [SPLIT_Z - SEAM, SOUTH_Z + SEAM]]
		for zz: Array in zs:
			out.append(AABB(Vector3(x0, y0, float(zz[0])), Vector3(x1 - x0, hy, float(zz[1]) - float(zz[0]))))
		if xi == 1:
			var cuts: Array = [x0] + DEEP_XS + [x1]
			for ci in cuts.size() - 1:
				var cx0: float = cuts[ci] - (SEAM if ci > 0 else 0.0)
				var cx1: float = cuts[ci + 1] + (SEAM if ci < cuts.size() - 2 else 0.0)
				out.append(AABB(Vector3(cx0, y0, SOUTH_Z - SEAM), Vector3(cx1 - cx0, hy, a.end.z - SOUTH_Z + SEAM)))
	return out


static func _settings(tile := AABB()) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.cell_size = CELL
	nm.cell_height = CELL_H
	nm.agent_radius = AGENT_RADIUS
	nm.agent_height = AGENT_HEIGHT
	nm.agent_max_climb = MAX_CLIMB
	nm.agent_max_slope = MAX_SLOPE
	nm.region_min_size = 4.0
	nm.region_merge_size = 20.0
	nm.edge_max_length = 24.0                 # longer polygons than the 12 m of the Marches' Realm (fewer at twice the ground), but the same
	nm.edge_max_error = 0.4                   # 0.4 m fit to walls: at 0.55-0.8 a chaser no longer rounded a wall (enemy_ai_test); 172k polygons,
	                                          # the server joins the seven tiles in ~25 s on its own thread (enemies steer flat till then)
	var a := AREA if tile.size == Vector3.ZERO else tile
	nm.filter_baking_aabb = a
	return nm


static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	info = {"polys": 0, "verts": 0, "ms": 0, "cached": false, "parse_ms": 0, "ready": false, "root": root.get_instance_id()}
	var map: RID = root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_H)
	# No margin edge connections: the server tests every open polygon edge against every other (O(n^2) over this
	# mesh's tens of thousands), ~30 s on a worker after every load (the map unjoined all that time, and a quit
	# waited it out with the window gone). The tiles join by their shared edges and the seam links (_stitch).
	NavigationServer3D.map_set_use_edge_connections(map, false)
	NavAssist.map = map
	var nm := _settings()
	var nms: Array[NavigationMesh] = []
	for tile: AABB in tiles():
		nms.append(_settings(tile))
	var source := NavigationMeshSourceGeometryData3D.new()
	# closed seals are doors, not walls: lifted for the parse so the arenas behind them are on the mesh
	var seals := root.get_tree().get_nodes_in_group(&"ward_seal")
	for sn in seals:
		(sn as WardSeal).nav_pass(true)
	var streamed := _lift_streamed(root)
	var walls := _plan_walls() if RealmStream.active else []      # what _lift_streamed left out, from the plan
	# The warm path never parses: parsing 34,000 colliders into source geometry and hashing it is what keyed the cache, and it
	# held ~2 GB of the load's peak (heap 2.9 -> 4.8 GB, measured headless 26 Nov). The key is the colliders' own description
	# (_collider_key); a miss, or a shape it cannot describe, parses as before and the bake stores under the same key.
	var tail := "|%s|tiles|%s" % [[CELL, CELL_H, AGENT_RADIUS, AGENT_HEIGHT, MAX_CLIMB, MAX_SLOPE, 24.0, 0.4], tiles()]
	tail += "|walls%d" % hash(walls)
	var qk := _collider_key(root)
	var key := "navq|" + qk + tail
	var hit: Variant = GenCache.load_var(key, SELF) if qk != "" else null
	if hit == null:
		NavigationServer3D.parse_source_geometry_data(nm, source, root)
		_block(source, walls)
	for sn in seals:
		(sn as WardSeal).nav_pass(false)
	for e: Array in streamed:
		(e[0] as CollisionObject3D).collision_layer = int(e[1])
	info.parse_ms = Time.get_ticks_msec() - t0
	if hit == null and not source.has_data():
		push_warning("RealmNav: no collision geometry parsed")
		return
	if qk == "":
		key = "nav|%d|%d|%s" % [hash(source.get_vertices()), hash(source.get_indices()), [CELL, CELL_H, AGENT_RADIUS, AGENT_HEIGHT, MAX_CLIMB, MAX_SLOPE, 24.0, 0.4]] + "|tiles|%s|walls%d" % [tiles(), hash(walls)]
		hit = GenCache.load_var(key, SELF)
	if hit is Array and (hit as Array).size() == nms.size():
		var all := true
		for i in nms.size():
			all = all and (hit as Array)[i] is Dictionary and _fill(nms[i], (hit as Array)[i] as Dictionary)
		if all:
			info.key = key
			info.cached = true
			_install(root, nms, t0, key, false)
			return
	# Baked on WorkerThreadPool tasks this module owns (not the server's own async bake), so a quit or scene change
	# mid-bake can wait for them: the engine crashed tearing down under a live bake. The tiles are independent (each
	# its own NavigationMesh over the one read-only source), so BAKE_WORKERS tasks take every BAKE_WORKERS-th tile
	# instead of one task baking them in turn (Luke, 25 Nov: the load took too long; five tiles in turn were ~12 s).
	info.key = key
	var tile_done: Array = []
	tile_done.resize(nms.size())
	tile_done.fill(false)
	_finish_task()                                   # a bake still running from an earlier build ends first (its ids were dropped here)
	# (30 Nov, perf audit) The drain is connected before the tasks start: signals run in connection order, so it sets the stop
	# flag before anything else waits for them. High priority (PERF-4): every task was low priority and the pool ran 2 of
	# them at a time, so the bake queued behind the boot's six audio syntheses and the cover waited its whole WAIT_MS. A
	# static method, not a lambda (PERF-1): a lambda holds this script in the pool until the task is waited for.
	if not root.tree_exiting.is_connected(_finish_task):
		root.tree_exiting.connect(_finish_task, CONNECT_ONE_SHOT)
	# as many as leave the render and physics servers' threads and one for FrameJobs' per-frame group (a late bake runs
	# on into play; the pool is the machine's size, project.godot): 3 from 6 cores up, 1 on 4
	var workers := mini(clampi(OS.get_processor_count() - 3, 1, BAKE_WORKERS), nms.size())
	for w in workers:
		_tasks.append(TaskLedger.add(_bake_tiles.bind(w, workers, nms, source, tile_done), "RealmNav bake %d" % w, true))
	var tree := root.get_tree()
	while not tile_done.all(func(b: Variant) -> bool: return b) and Time.get_ticks_msec() - t0 < WAIT_MS:
		await Phys.frame(tree)                       # (the install's stitch rays run in the physics window)
		if not is_instance_valid(root) or not root.is_inside_tree():
			return                                   # the night was freed meanwhile (_finish_task has ended the bake)
	if tile_done.all(func(b: Variant) -> bool: return b):
		_finish_task()
		_install(root, nms, t0, key, true)
	else:
		print("REALM_NAV bake still running after %d ms: enemies keep flat steering until it lands" % WAIT_MS)
		_land_late(root, nms, tile_done, t0, key)


## The wayside cells the night streams (realm_wayside.gd `Way_<x>_<z>`, realm_stream.gd) are left out of the nav while it
## streams: which of them are built by now depends on where the wanderer woke (the ring round the wake is built at the commit,
## the rest after the cover), so their colliders made the cache key differ with every save's position and the nav baked again,
## ~8 s, on most launches (2 Dec). Left out, the mesh is the same wherever he wakes; the far cells were never on it anyway.
## Their WORLD bit is lifted for the parse (as the seals are) and put back. A run that does not stream builds them in place: kept.
static func _lift_streamed(root: Node) -> Array:
	var out: Array = []
	if not RealmStream.active:
		return out
	var way := root.find_child("Wayside", true, false)
	if way == null:
		return out
	var cell := RegEx.create_from_string("^Way_-?\\d+_-?\\d+$")
	for c: Node in way.get_children():
		if cell.search(String(c.name)) == null:
			continue
		for n: Node in c.find_children("*", "CollisionObject3D", true, false):
			var co := n as CollisionObject3D
			if co.collision_layer & Layers.WORLD != 0:
				out.append([co, co.collision_layer])
				co.collision_layer &= ~Layers.WORLD
	info.streamed_bodies = out.size()
	return out


## The footprints of the wayside's walls, standing stones and towers, from the plan (the same wherever he wakes, so the key
## stays put): [[corners], base height] each.
static func _plan_walls() -> Array:
	var out: Array = []
	for v: Dictionary in (load("res://core/world/realm/realm_wayside.gd") as GDScript).get("plan") as Array:
		var xf: Transform3D = v.xf
		var base := (v.at as Vector3).y
		for e: Dictionary in v.geo:
			var mid := Vector3.ZERO
			var along := Vector3.ZERO
			var half := 0.25
			match String(e.t):
				"wall":
					var a := xf * Vector3((e.a as Vector2).x, 0.0, (e.a as Vector2).y)
					var b := xf * Vector3((e.b as Vector2).x, 0.0, (e.b as Vector2).y)
					mid = (a + b) * 0.5
					along = (b - a) * 0.5
				"slab", "tower":
					mid = xf * Vector3((e.p as Vector2).x, 0.0, (e.p as Vector2).y)
					half = float(e.w) * 0.56 if e.t == "tower" else 0.25
					along = Basis(Vector3.UP, float(v.yaw) + float(e.get("yaw", 0.0))).x * (float(e.w) * (0.56 if e.t == "tower" else 0.5))
				_:
					continue
			var side := along.cross(Vector3.UP).normalized() * half
			out.append([PackedVector3Array([mid - along - side, mid + along - side, mid + along + side, mid - along + side]), base - 3.0])
	return out


static func _block(source: NavigationMeshSourceGeometryData3D, walls: Array) -> void:
	for w: Array in walls:
		source.add_projected_obstruction(w[0], float(w[1]), 10.0, false)


const BAKE_WORKERS := 3                     ## tiles baked at once at most (each bake holds a few hundred MB of voxels: not all five together)
static var _tasks: Array[int] = []
static var _stop := false                    ## set by _finish_task before it waits: the bake ends after its current tile


## One worker's share of the bake: every `stride`-th tile from `w` (the tiles are independent, the source is read only).
static func _bake_tiles(w: int, stride: int, nms: Array[NavigationMesh], source: NavigationMeshSourceGeometryData3D, tile_done: Array) -> void:
	var i := w
	while i < nms.size():
		if _stop:
			return                                  # asked to end: after the tile it was on, never marked done
		NavigationServer3D.bake_from_source_geometry_data(nms[i], source)
		tile_done[i] = true
		i += stride


## Block until a running bake is done (the night is being freed, or the game is quitting).
static func _finish_task() -> void:
	if not _tasks.is_empty():
		_stop = true
		for t: int in _tasks:
			TaskLedger.wait(t)
		_stop = false
		_tasks.clear()


## A late bake: poll on the tree's timer until it lands, then install it (build() does not wait).
static func _land_late(root: Node, nms: Array[NavigationMesh], tile_done: Array, t0: int, key: String) -> void:
	var tree := root.get_tree()
	while not tile_done.all(func(b: Variant) -> bool: return b):
		await tree.create_timer(0.5, true, false, true).timeout       # (runs while paused too, so the loop can end)
		if not is_instance_valid(root) or not root.is_inside_tree():
			return
	# the install's seam stitch rays the ground: inside the physics window (an idle timer resumes outside it, where a
	# threaded physics server refuses the space state and the seams went unlinked: PERF-7, 30 Nov)
	await Phys.window(tree)
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	_finish_task()
	_install(root, nms, t0, key, true)


static func _fill(nm: NavigationMesh, d: Dictionary) -> bool:
	if d.get("empty", false):
		return true                                  # a tile with no walkable ground (stored as such, not re-baked every load)
	var v: Variant = d.get("v")
	var p: Variant = d.get("p")
	if not (v is PackedVector3Array and p is Array) or (v as PackedVector3Array).is_empty():
		return false
	nm.vertices = v
	nm.clear_polygons()
	for poly: Variant in p:
		nm.add_polygon(poly as PackedInt32Array)
	return nm.get_polygon_count() > 0


static func _install(root: Node, nms: Array[NavigationMesh], t0: int, key: String, save: bool) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var empties: Array[int] = []
	for i in nms.size():
		if nms[i].get_polygon_count() == 0:
			empties.append(i)
	print("LOADING_PHASE nav_tiles_empty %s of %d (vertices %s)" % [empties, nms.size(), nms.map(func(n: NavigationMesh) -> int: return n.vertices.size())])
	if empties.size() == nms.size():
		push_warning("RealmNav: nothing baked")
		return
	if save:
		# every tile is stored, an empty one as such: a night whose tile has nothing to walk on used to refuse the whole
		# mesh and bake again (~12 s) on every load
		var packed: Array = []
		for one: NavigationMesh in nms:
			if one.get_polygon_count() == 0:
				packed.append({"empty": true})
				continue
			var polys: Array = []
			for i in one.get_polygon_count():
				polys.append(one.get_polygon(i))
			packed.append({"v": one.vertices, "p": polys})
		GenCache.save_var(key, SELF, packed)
	info.polys = 0
	info.verts = 0
	var tl := tiles()
	var probes := PackedVector3Array()
	var region: NavigationRegion3D
	for i in nms.size():
		if i in empties:
			continue
		region = NavigationRegion3D.new()
		region.name = "NavRegion" if i == 0 else "NavRegion%d" % i
		region.navigation_mesh = nms[i]
		root.add_child(region)
		probes.append(_inner_point(nms[i], tl[i]))
		info.polys += nms[i].get_polygon_count()
		info.verts += nms[i].vertices.size()
	NavAssist.set_regions(region.get_instance_id(), probes)          # enemies use the mesh once every tile has joined
	_stitch(root)
	info.ms = Time.get_ticks_msec() - t0
	info.ready = true
	print("REALM_NAV %d polygons, %d vertices in %d ms (parse %d ms, %s; %d streamed wayside bodies left out; key %s)" % [info.polys, info.verts, info.ms, info.parse_ms,
		"cached" if info.cached else "baked", int(info.get("streamed_bodies", 0)), key.md5_text().left(8)])


## A point on `nm` well inside `tile`, clear of the seams, where a neighbour's polygons overlap and would answer
## for it before this tile has joined the map.
static func _inner_point(nm: NavigationMesh, tile: AABB) -> Vector3:
	var inner := Rect2(tile.position.x, tile.position.z, tile.size.x, tile.size.z).grow(-(SEAM + 8.0))
	var v := nm.vertices
	for i in nm.get_polygon_count():
		var at := v[nm.get_polygon(i)[0]]
		if inner.has_point(Vector2(at.x, at.z)):
			return at
	return v[nm.get_polygon(0)[0]]


## The tiles join where an edge of one happens to lie on an edge of the other, and the coarse polygons seldom do: a
## path across a seam went 70-180 m round for 25-30 m straight. Short two-way links every STITCH metres along every
## seam (on the ground either side) let the server step straight across.
const STITCH := 3.0
static var _links: Array[RID] = []


static func _unstitch() -> void:
	for l in _links:
		NavigationServer3D.free_rid(l)
	_links.clear()


static func _stitch(root: Node) -> void:
	_unstitch()
	if not root.tree_exiting.is_connected(_unstitch):
		root.tree_exiting.connect(_unstitch, CONNECT_ONE_SHOT)
	var space := (root as Node3D).get_world_3d().direct_space_state
	var a := AREA
	var lines: Array = []                            # [from, to, across]
	for sx: float in [-REACH_X, REACH_X]:
		lines.append([Vector2(sx, a.position.z), Vector2(sx, a.end.z), Vector2(1.0, 0.0)])
	for sz: float in [NORTH_Z, SPLIT_Z, SOUTH_Z]:
		lines.append([Vector2(-REACH_X, sz), Vector2(REACH_X, sz), Vector2(0.0, 1.0)])
	for dx: float in DEEP_XS:
		lines.append([Vector2(dx, SOUTH_Z), Vector2(dx, a.end.z), Vector2(1.0, 0.0)])
	for ln: Array in lines:
		var p0: Vector2 = ln[0]
		var p1: Vector2 = ln[1]
		var across: Vector2 = ln[2]
		var n := int(p0.distance_to(p1) / STITCH)
		for k in n + 1:
			var q := p0.lerp(p1, float(k) / float(maxi(n, 1)))
			var qa := q - across * (SEAM + 1.5)
			var qb := q + across * (SEAM + 1.5)
			var ya := RealmLayout.ground(space, qa.x, qa.y)
			var yb := RealmLayout.ground(space, qb.x, qb.y)
			if absf(ya - yb) > 1.2 or ya > AREA.end.y or yb > AREA.end.y:
				continue
			var l := NavigationServer3D.link_create()
			NavigationServer3D.link_set_map(l, NavAssist.map)
			NavigationServer3D.link_set_start_position(l, Vector3(qa.x, ya, qa.y))
			NavigationServer3D.link_set_end_position(l, Vector3(qb.x, yb, qb.y))
			NavigationServer3D.link_set_bidirectional(l, true)
			_links.append(l)
	info.links = _links.size()



## A description of every static collider the nav parse would read, as a SHA-256: for each CollisionObject3D on the world layer
## and each of its enabled shapes, the class, the shape's own numbers (a mesh shape's faces or points by their bytes) and where it
## stands. "" when something is not described here (the caller then parses and keys on the parsed geometry).
static func _collider_key(root: Node) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var nums := PackedFloat32Array()
	for n: Node in root.find_children("*", "CollisionObject3D", true, false):
		var co := n as CollisionObject3D
		if co.collision_layer & Layers.WORLD == 0:
			continue
		for c: Node in co.get_children():
			var cp := c as CollisionPolygon3D
			if cp != null:
				return ""                                  # (extruded polygons: left to the parse)
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null:
				continue
			var sh := cs.shape
			var t := cs.global_transform
			nums.append_array([float(co.collision_layer), t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
				t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z])
			if sh is BoxShape3D:
				var b := sh as BoxShape3D
				nums.append_array([1.0, b.size.x, b.size.y, b.size.z])
			elif sh is CylinderShape3D:
				var cy := sh as CylinderShape3D
				nums.append_array([2.0, cy.radius, cy.height])
			elif sh is CapsuleShape3D:
				var ca := sh as CapsuleShape3D
				nums.append_array([3.0, ca.radius, ca.height])
			elif sh is SphereShape3D:
				nums.append_array([4.0, (sh as SphereShape3D).radius])
			elif sh is ConvexPolygonShape3D:
				nums.append(5.0)
				ctx.update((sh as ConvexPolygonShape3D).points.to_byte_array())
			elif sh is ConcavePolygonShape3D:
				nums.append(6.0)
				ctx.update((sh as ConcavePolygonShape3D).get_faces().to_byte_array())
			else:
				return ""
			if nums.size() > 65536:
				ctx.update(nums.to_byte_array())
				nums.clear()
	ctx.update(nums.to_byte_array())
	return ctx.finish().hex_encode()
