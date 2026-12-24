class_name TerrainStamp
extends RefCounted
## Terrain yields to architecture. Before any prop is seated, the hub terrain (a 2 m grid mesh +
## a matching trimesh) is adjusted under every registered site:
##   - where a structure's underside floats above the ground, the ground rises to meet it;
##   - where the ground covers a structure's walk surface, it drops just below it;
## then the change fades out over FALLOFF metres so no ridge or pit is left at the edge.
##
## While the Realm builds, the grid's heights are kept in step with the terrain (and a CPU copy of its arrays, so
## no pass reads the mesh back from the renderer). RealmLand's terrain declares its layout (meta "grid"), so the
## grid knows its triangles: ground_at() answers the terrain's height without a ray (Footing.terrain_y, the
## settle's passes), a write rewrites only the collision cells round the moved vertices, and settle() casts its
## rays once and writes once (it was three ray sweeps and three rebuilds of the mesh and its 218,000-triangle shape).
## release() ends that at the end of the build.

const CONTACT := Metrics.CONTACT
const PlacementCacheRef := preload("res://core/world/realm/placement_cache.gd")
const FloraRef := preload("res://core/world/realm/realm_flora.gd")
const FALLOFF := 4.0         ## metres over which a stamp blends back into the original ground
const NUDGE := Vector2(0.0037, 0.0029)   ## off the grid lines: a ray on a triangle edge can slip through


## How far the ground moved (site stamps), per grid vertex of the current terrain. Baked scatter
## was planted on the old ground; SeatProps adds delta_at() before it snaps to the new one.
static var _dh := {}
static var _settled := {}          ## the same, for settle()'s lowering alone
static var _dh_grid: _Grid
static var _dh_owner := 0
static var _arrays: Array = []     ## the terrain mesh's surface arrays as last written (the build's CPU copy)
static var _arrays_id := 0         ## ... and the mesh they are
## Cave and hall mouths (DungeonKit.portal, TA7): a heightfield cannot make a doorway. `keep`: the land's vertices past a stair's foot,
## left where they are by the cut and its falloff (the falloff sank the hill into the first room's roof); `hole`: the one row of cells
## between the cut and that hill (it stood across every door), taken out of the mesh and its body by punch_portals at the build's end.
static var portals: Array[Dictionary] = []
static var punched: Array[Rect2] = []      ## the holes punch_portals took out on the last build (tests skip them)


## The terrain's own height at (x, z), from its triangles as the build last wrote them; NAN where that is not
## known (no RealmLand grid yet, off it, or the build is done: see release()). The same figure a ray to the
## TerrainBody finds, without the ray.
static func ground_at(x: float, z: float) -> float:
	if _dh_grid == null or not _dh_grid.exact or not is_instance_valid(instance_from_id(_dh_owner)):
		return NAN
	return _dh_grid.tri_height(x, z)


## The Realm is built: drop the build's copies. ground_at() stops answering (the Ossuary cuts its crypt's door
## out of the terrain after this, which the grid would not see); delta_at() and settle_delta_at() go on.
static func release() -> void:
	# the land's own height answers follow the ground as built from here on (land_as_built.gd: the reactive world, the weather and
	# the wildlife ask RealmLand.height_at while the game runs, and it knew nothing of what was moved here)
	if _dh_grid != null and _dh_grid.exact and not _dh.is_empty() and is_instance_valid(instance_from_id(_dh_owner)):
		var built: GDScript = load("res://core/world/land_as_built.gd")
		print("TERRAIN_STAMP the land's heights took %d moved vertices" % int(built.take(_dh, _dh_grid.x0, _dh_grid.z0, _dh_grid.step, _dh_grid.nx, _dh_grid.nz, _dh_owner)))
	_arrays = []
	_arrays_id = 0
	if _dh_grid != null:
		_dh_grid.exact = false
		_dh_grid.mesh_id = 0
		_dh_grid.ys = PackedFloat32Array()
		_dh_grid.vert_of = PackedInt32Array()


## Total ground height change at (x, z) since the baked terrain, bilinear between grid vertices.
static func delta_at(x: float, z: float) -> float:
	if _dh_grid == null or _dh.is_empty() or not is_instance_valid(instance_from_id(_dh_owner)):
		return 0.0
	return _dh_grid.field(_dh, x, z)


## The part of delta_at() that settle() added: what the ground dropped after the buildings stood, when things
## were already seated on it (GroundFollow lowers those by this).
static func settle_delta_at(x: float, z: float) -> float:
	if _dh_grid == null or _settled.is_empty() or not is_instance_valid(instance_from_id(_dh_owner)):
		return 0.0
	return _dh_grid.field(_settled, x, z)


## The `cell` m squares where settle() moved the ground (by 2 cm or more): a pass that follows it skips the rest of the land.
static func settled_cells(cell: float) -> Dictionary:
	var out := {}
	if _dh_grid == null or _settled.is_empty() or _dh_grid.nx < 1:
		return out
	for idx: int in _settled:
		if absf(float(_settled[idx])) < 0.02:
			continue
		var x := _dh_grid.x0 + float(idx % _dh_grid.nx) * _dh_grid.step
		var z := _dh_grid.z0 + float(idx / _dh_grid.nx) * _dh_grid.step
		out[Vector2i(floori(x / cell), floori(z / cell))] = true
	return out


static func _own(body: StaticBody3D, grid: _Grid) -> void:
	if _dh_owner != body.get_instance_id():
		_dh = {}
		_settled = {}
		_dh_owner = body.get_instance_id()
	_dh_grid = grid


## The terrain mesh's arrays: the copy kept (by its maker, or the last write) when it is still this mesh, else read
## from it (a copy back from the renderer).
static func terrain_arrays(terrain: MeshInstance3D) -> Array:
	if _arrays.is_empty() or _arrays_id != terrain.mesh.get_instance_id():
		_arrays = terrain.mesh.surface_get_arrays(0)
		_arrays_id = terrain.mesh.get_instance_id()
	return _arrays


## The terrain's maker hands over the arrays it made `mesh` from (RealmLand: the stamp and settle start from them).
static func keep_arrays(mesh: Mesh, arrays: Array) -> void:
	_arrays = arrays
	_arrays_id = mesh.get_instance_id()


## The grid of `terrain` as it stands: the one kept since the last write when it is still this mesh's, else made
## from the mesh. RealmLand's terrain carries its layout (meta "grid": [x0, z0, step, nx, nz]: vertex k is grid
## index k, two triangles a cell in index order, and its shape holds the same triangles in the same order), which
## makes the grid exact.
static func _grid_for(terrain: MeshInstance3D, body: StaticBody3D, arrays: Array) -> _Grid:
	if _dh_grid != null and _dh_owner == body.get_instance_id() and _dh_grid.mesh_id == terrain.mesh.get_instance_id():
		return _dh_grid
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var grid := _Grid.new()
	var dims: Variant = terrain.get_meta(&"grid") if terrain.has_meta(&"grid") else null
	if not (dims is Array and grid.build_regular(verts, arrays[Mesh.ARRAY_INDEX], terrain.global_transform, dims)):
		grid = _Grid.new()
		if not grid.build(verts, terrain.global_transform):
			return null
	grid.mesh_id = terrain.mesh.get_instance_id()
	return grid


static func apply(root: Node) -> void:
	var terrain := root.find_child("Terrain", true, false) as MeshInstance3D
	var body := root.find_child("TerrainBody", true, false) as StaticBody3D
	if terrain == null or terrain.mesh == null or body == null or root.has_meta("terrain_stamped"):
		return
	root.set_meta("terrain_stamped", true)
	var arrays := terrain_arrays(terrain)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var grid := _grid_for(terrain, body, arrays)
	if grid == null:
		push_warning("TerrainStamp: terrain is not a regular grid; skipped")
		return
	_own(body, grid)
	if WorldLanes.sites.is_empty():
		return
	await root.get_tree().physics_frame
	var t_a := Time.get_ticks_usec()
	var delta := {}          # grid index -> dy
	var hard := {}           # grid indices whose cut ends at a wall: no falloff from them
	# registered building sites: cut the ground down to the site's cut height inside the footprint
	# (never fill: a building's foundation goes below grade, so a downhill gap is just more plinth)
	for st in WorldLanes.sites:
		var r: Rect2 = (st.rect as Rect2).grow(0.6)
		for idx in grid.indices_in(r.position.x, r.position.y, r.end.x, r.end.y):
			var w := grid.world(idx)
			var fy := WorldLanes.site_floor(st, Vector2(w.x, w.z), 0.6)
			if is_nan(fy):
				continue
			var cap := WorldLanes.end_cap(st, Vector2(w.x, w.z))
			if cap < 0:
				continue                    # past a flight's low end: the ground there is not the flight's to cut
			var target: float = (fy - 0.05) if st.get("level", false) else (float(st.cut_y) if not st.has("seg") else (fy - 0.06 if cap > 0 else fy - 0.35))
			var dy: float = target - w.y
			if not st.get("level", false) and dy > -0.02:
				continue                    # rect sites and flights only cut
			if absf(dy) < 0.02:
				continue
			if not delta.has(idx) or absf(dy) > absf(float(delta[idx])):
				delta[idx] = dy
				if st.get("hard", false):
					hard[idx] = true
	for pt: Dictionary in portals:
		var kr: Rect2 = pt.keep
		for idx in grid.indices_in(kr.position.x, kr.position.y, kr.end.x, kr.end.y):
			var kw := grid.world(idx)
			if kr.has_point(Vector2(kw.x, kw.z)):
				delta[idx] = 0.0                # (a core vertex: no falloff reaches it)
				hard.erase(idx)
	var heaped := {}
	for m: Dictionary in mounds:
		heaped.merge(_mound_delta(grid, m))
	mounds.clear()
	if delta.is_empty() and heaped.is_empty():
		print("TERRAIN_STAMP nothing to fix")
		return
	Realm.prof_add("stamp: deltas", t_a)
	t_a = Time.get_ticks_usec()
	var out := _spread(delta, hard, grid)
	Realm.prof_add("stamp: spread", t_a)
	for idx: int in heaped:
		if not out.has(idx) or float(out[idx]) < float(heaped[idx]):
			out[idx] = heaped[idx]
	if not heaped.is_empty():
		var lo := 0.0
		var hi := 0.0
		for v: float in heaped.values():
			lo = minf(lo, v)
			hi = maxf(hi, v)
		print("TERRAIN_MOUND %d vertices heaped under roots and the like (%.2f .. %.2f)" % [heaped.size(), lo, hi])
	t_a = Time.get_ticks_usec()
	_write(terrain, body, grid, arrays, verts, out)
	grid.shift(out)
	WorldLanes.clear_cache()
	Realm.prof_add("stamp: write", t_a)
	print("TERRAIN_STAMP %d vertices stamped, %d blended" % [delta.size(), out.size() - delta.size()])


## The mouths' rows of cells (portals' `hole`, by cell centre) taken out of the terrain: its index triples made degenerate (the
## mesh keeps its layout: terrain_tiles.gd drops them), their faces out of its body. Last of the build's writes, before release().
static func punch_portals(root: Node) -> int:
	var terrain := root.find_child("Terrain", true, false) as MeshInstance3D
	var body := root.find_child("TerrainBody", true, false) as StaticBody3D
	var g := _dh_grid
	if portals.is_empty() or terrain == null or body == null or g == null or not g.exact:
		portals.clear()
		return 0
	var arrays := terrain_arrays(terrain)
	var tri: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cw := g.nx - 1
	var cells := {}
	punched.clear()
	for pt: Dictionary in portals:
		var r: Rect2 = pt.hole
		punched.append(r)
		for cj in range(maxi(floori((r.position.y - g.z0) / g.step), 0), mini(floori((r.end.y - g.z0) / g.step), g.nz - 2) + 1):
			for ci in range(maxi(floori((r.position.x - g.x0) / g.step), 0), mini(floori((r.end.x - g.x0) / g.step), cw - 1) + 1):
				if r.has_point(Vector2(g.x0 + (ci + 0.5) * g.step, g.z0 + (cj + 0.5) * g.step)):
					cells[cj * cw + ci] = true
	portals.clear()
	for cell: int in cells:
		for k: int in [cell * 6, cell * 6 + 3]:
			tri[k + 1] = tri[k]
			tri[k + 2] = tri[k]
	arrays[Mesh.ARRAY_INDEX] = tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, terrain.mesh.surface_get_material(0))
	terrain.mesh = mesh
	_arrays = arrays
	_arrays_id = mesh.get_instance_id()
	g.mesh_id = _arrays_id
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null or not (cs.shape is ConcavePolygonShape3D):
			continue
		var faces := (cs.shape as ConcavePolygonShape3D).get_faces()
		if faces.size() != tri.size():
			push_warning("TerrainStamp: the terrain's body is not its grid's cells; the mouths keep their collision")
			continue
		for cell: int in cells:              # (degenerate, as the mesh's: Jolt's mesh shape drops them, and the body keeps its layout)
			for q in 6:
				faces[cell * 6 + q] = faces[cell * 6 + q - q % 3]
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = (cs.shape as ConcavePolygonShape3D).backface_collision
		shape.set_faces(faces)
		cs.shape = shape
	return cells.size()


## Falloff: every stamped vertex pushes its neighbours within FALLOFF, smoothstep-weighted; a
## neighbour keeps the strongest push (core vertices keep their exact value).
static func _spread(delta: Dictionary, hard: Dictionary, grid: _Grid) -> Dictionary:
	var out := delta.duplicate()
	var r := ceili(FALLOFF / grid.step)
	for idx: int in delta:
		if hard.has(idx):
			continue
		var dv: float = delta[idx]
		var ci := idx % grid.nx
		var cj := idx / grid.nx
		for j in range(cj - r, cj + r + 1):
			for i in range(ci - r, ci + r + 1):
				if i < 0 or j < 0 or i >= grid.nx or j >= grid.nz:
					continue
				var n := j * grid.nx + i
				if delta.has(n):
					continue
				var d := Vector2(i - ci, j - cj).length() * grid.step
				if d > FALLOFF:
					continue
				var t := 1.0 - d / FALLOFF
				var v := dv * t * t * (3.0 - 2.0 * t)
				if not out.has(n) or absf(v) > absf(float(out[n])):
					out[n] = v
	return out


const SETTLE_GAP := 0.04         ## the ground ends this far under a floor that stands on it
const SETTLE_BELOW := 0.25       ## a walk surface this far under a site's floor height ...
const SETTLE_ABOVE := 0.35       ## ... or this far over it is that site's floor
const SETTLE_STEP := 0.5
const SETTLE_BURIED := 0.45      ## a floor buried deeper than this is in the hillside (a cellar, a sunk boathouse): the ground is left alone
const SETTLE_DEEPEST := 1.5      ## and no vertex drops further than this


## The ground height and the walk surface that meets it near `fy` under p, as Vector2(ground,
## floor) (NAN where there is none): the walk surface nearest the ground, so a floor the ground has
## swallowed or fights is found, and a stepped yard's upper treads are not. Repeated rays: one body
## holds many shapes.
static func walk_surface(space: PhysicsDirectSpaceState3D, p: Vector2, fy: float) -> Vector2:
	p += NUDGE
	var rid: Array[RID] = []
	var ground := _ray_ground(space, p, fy, rid)
	if is_nan(ground):
		return Vector2(NAN, NAN)
	var top := _ray_top(space, p, fy, rid[0])
	return Vector2(NAN, NAN) if is_nan(top) else Vector2(ground, top)


## The terrain's height under p (already nudged) by ray, from fy + 4 down to fy - 6 (whole bodies set aside until
## the terrain answers), NAN for none; the terrain body's RID goes into `rid`.
static func _ray_ground(space: PhysicsDirectSpaceState3D, p: Vector2, fy: float, rid: Array[RID]) -> float:
	var from := Vector3(p.x, fy + 4.0, p.y)  # from well above: a hillside can stand higher than the floor
	var to := Vector3(p.x, fy - 6.0, p.y)
	var skip: Array[RID] = []
	for k in 40:
		var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		skip.append(hit.rid)
		if String((hit.collider as Node).name) == "TerrainBody":
			rid.append(hit.rid)
			return (hit.position as Vector3).y
	return NAN


## The walk surface under p (already nudged) nearest the site's floor height `fy` (a stepped yard has several), the
## terrain (`terrain`) set aside so a floor laid exactly on it is still seen; NAN for none.
static func _ray_top(space: PhysicsDirectSpaceState3D, p: Vector2, fy: float, terrain: RID) -> float:
	var tops: Array[float] = []
	var to := Vector3(p.x, fy - 6.0, p.y)
	var skip: Array[RID] = [terrain]
	var y0 := fy + 4.0
	for k in 40:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y0, p.y), to, Layers.WORLD)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var y: float = (hit.position as Vector3).y
		y0 = y - 0.0002
		if (hit.normal as Vector3).y > 0.9 and y >= fy - SETTLE_BELOW and y <= fy + SETTLE_ABOVE:
			tops.append(y)
	if tops.is_empty():
		return NAN
	var best := tops[0]
	for y in tops:
		if absf(y - fy) < absf(best - fy) - 0.0005:
			best = y
	return best


## After every building is standing: wherever a walk surface (the real colliders) lies inside a
## registered site and the ground there is within SETTLE_GAP of it or above it, the grid vertices of
## that terrain cell drop to SETTLE_GAP under the lowest floor they touch. The stamp cut to a figure
## decided before the building existed; this measures the floor that was built. Only ever lowers.
## The floors do not move while it works, only the ground: their walk surfaces are found by ray once, and on an
## exact grid each pass reads the ground from the grid and the terrain is written once at the end.
static func settle(root: Node) -> void:
	await _settle(root)
	_follow(root)
	var lay := after_settle
	after_settle = []
	for fn in lay:                  # (one left by a build that was quit half way holds a freed node: dropped)
		if fn.is_valid() and not fn.get_bound_arguments().any(func(a: Variant) -> bool: return typeof(a) == TYPE_OBJECT and not is_instance_valid(a)):
			fn.call()


static func _settle(root: Node) -> void:
	var terrain := root.find_child("Terrain", true, false) as MeshInstance3D
	var body := root.find_child("TerrainBody", true, false) as StaticBody3D
	if terrain == null or terrain.mesh == null or body == null or WorldLanes.sites.is_empty():
		return
	await root.get_tree().physics_frame
	var arrays := terrain_arrays(terrain)
	var grid := _grid_for(terrain, body, arrays)
	if grid == null:
		return
	_own(body, grid)
	var space := (root as Node3D).get_world_3d().direct_space_state
	var t_s := Time.get_ticks_usec()
	var sm := _floor_picks(space, body.get_rid(), grid)
	Realm.prof_add("settle: floor samples", t_s)
	t_s = Time.get_ticks_usec()
	var pending := {}
	for pass_n in 3:           # each sees what the one before's blending brought up to a floor
		if not grid.exact and not pending.is_empty():
			_write(terrain, body, grid, arrays, arrays[Mesh.ARRAY_VERTEX], pending)    # (a grid without its triangles reads the ground by ray)
			arrays = terrain_arrays(terrain)
			pending = {}
			await root.get_tree().physics_frame
		var out := _settle_pass(space, grid, sm, pass_n == 0)
		if out.is_empty():
			break
		grid.shift(out)
		for idx: int in out:
			_settled[idx] = float(_settled.get(idx, 0.0)) + float(out[idx])
			pending[idx] = float(pending.get(idx, 0.0)) + float(out[idx])
	Realm.prof_add("settle: passes", t_s)
	t_s = Time.get_ticks_usec()
	if not pending.is_empty():
		_write(terrain, body, grid, arrays, arrays[Mesh.ARRAY_VERTEX], pending)
	WorldLanes.clear_cache()
	Realm.prof_add("settle: write", t_s)


## What a place lays loose on the land beside a floor that settle() will cut the ground for (rubble, a fallen beam) is laid once the
## ground is final: a builder adds a Callable here (its nodes and plain values bound, nothing that holds a resource) and settle()
## calls each once, at its end. GroundSeat.fast_fn() reads the ground then (no ray: the terrain's new body answers a frame later).
static var after_settle: Array[Callable] = []

## What was set down on the land before settle() moved it goes with it: every Node3D in group FOLLOW (its origin is its foot; its
## own colliders hang under it) drops by the settle's change at its foot. MultiMesh props have final_seat.gd. The group is the
## build's alone: a node leaves it here.
const FOLLOW := &"settle_follow"
static func _follow(root: Node) -> void:
	for n in root.get_tree().get_nodes_in_group(FOLLOW):
		var foot := n as Node3D
		if foot == null or not root.is_ancestor_of(foot):
			continue
		foot.remove_from_group(FOLLOW)
		var dy := settle_delta_at(foot.global_position.x, foot.global_position.z)
		if absf(dy) > 0.01:
			foot.global_position.y += dy


## `_floor_samples`, stored (placement_cache.gd): a ray per sample against every floor built, deterministic for the code, the ground as
## stamped (the grid's heights) and the sites registered, and the 0.4 s of a warm boot that reads them back instead.
static func _floor_picks(space: PhysicsDirectSpaceState3D, terrain: RID, grid: _Grid) -> Dictionary:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(grid.ys.to_byte_array())
	var k := PlacementCacheRef.key("terrain_settle", [ctx.finish().hex_encode(), FloraRef.last_fp])
	var hit: Variant = PlacementCacheRef.load_picks("terrain_settle", k)
	if hit != null and not PlacementCacheRef.verify:
		PlacementCacheRef.note("terrain_settle", "hit")
		return (hit as Dictionary).sm as Dictionary
	var sm := _floor_samples(space, terrain, grid)
	var picks := {"sm": sm}
	if hit == null:
		PlacementCacheRef.save_picks(k, picks)
		PlacementCacheRef.note("terrain_settle", "miss")
		if PlacementCacheRef.verify:
			PlacementCacheRef.compare("terrain_settle", k, picks, PlacementCacheRef.load_picks("terrain_settle", k))
	else:
		PlacementCacheRef.compare("terrain_settle", k, picks, hit)
	return sm


## Every floor sample (SETTLE_STEP apart inside each floor site) with a walk surface near its site's floor height:
## {p: the sample, top: that surface, fy: the site's floor height, name: the site's}. On an exact grid a sample whose
## ground is already under any walk surface its site can have is left out without its rays: the settle only lowers
## the ground, so it can never meet that floor (most of them: a site's cut leaves its ground 0.3 m under the floor).
static func _floor_samples(space: PhysicsDirectSpaceState3D, terrain: RID, grid: _Grid) -> Dictionary:
	var pts := PackedVector2Array()
	var tops := PackedFloat64Array()
	var fys := PackedFloat64Array()
	var names := PackedStringArray()
	for st: Dictionary in WorldLanes.sites:
		if not WorldLanes.is_floor_site(st):
			continue
		var r: Rect2 = st.rect
		var fy: float = st.floor_y
		var x := r.position.x + SETTLE_STEP * 0.5
		while x < r.end.x:
			var z := r.position.y + SETTLE_STEP * 0.5
			while z < r.end.y:
				var p := Vector2(x, z)
				z += SETTLE_STEP
				if is_nan(WorldLanes.site_floor(st, p)):
					continue
				if grid.exact and grid.tri_height(p.x + NUDGE.x, p.y + NUDGE.y) < fy - SETTLE_BELOW - SETTLE_GAP:
					continue
				var top := _ray_top(space, p + NUDGE, fy, terrain)
				if is_nan(top):
					continue
				pts.append(p)
				tops.append(top)
				fys.append(fy)
				names.append(String(st.name))
			x += SETTLE_STEP
	return {"p": pts, "top": tops, "fy": fys, "name": names}


## One pass: the ground under every sample (the grid's triangles, or a ray on a grid without them) against its walk
## surface; returns the lowering (spread), {} when nothing more meets a floor.
static func _settle_pass(space: PhysicsDirectSpaceState3D, grid: _Grid, sm: Dictionary, report: bool) -> Dictionary:
	var pts: PackedVector2Array = sm.p
	var tops: PackedFloat64Array = sm.top
	var fys: PackedFloat64Array = sm.fy
	var names: PackedStringArray = sm.name
	var cap := {}            # grid index -> the highest this vertex may stand
	var fixed := 0
	var deep := {}
	var no_rid: Array[RID] = []
	for s in pts.size():
		var p := pts[s]
		var fy := fys[s]
		var g := NAN
		if grid.exact:
			g = grid.tri_height(p.x + NUDGE.x, p.y + NUDGE.y)
			if g > fy + 4.0 or g < fy - 6.0:
				g = NAN                        # out of the ray's reach (a floor deep in the hillside)
		else:
			g = _ray_ground(space, p + NUDGE, fy, no_rid)
		if is_nan(g):
			continue
		var top := tops[s]
		if g - top > SETTLE_BURIED:
			deep[names[s]] = int(deep.get(names[s], 0)) + 1
			continue                           # a cellar
		if g < top - SETTLE_GAP:
			continue                           # already clear
		var fi := floori((p.x - grid.x0) / grid.step)
		var fj := floori((p.y - grid.z0) / grid.step)
		fixed += 1
		for dj in 2:
			for di in 2:
				var i := fi + di
				var j := fj + dj
				if i < 0 or j < 0 or i >= grid.nx or j >= grid.nz:
					continue
				var idx := j * grid.nx + i
				cap[idx] = minf(float(cap.get(idx, INF)), top - SETTLE_GAP)
	if report and not deep.is_empty():
		print("TERRAIN_SETTLE floors left in the hillside (ground over 45 cm above): ", deep)
	var delta := {}
	for idx: int in cap:
		if grid.vert_of[idx] < 0:
			continue
		var dy: float = float(cap[idx]) - grid.ys[idx]
		if dy < -0.005:
			delta[idx] = maxf(dy, -SETTLE_DEEPEST)
	if delta.is_empty():
		return {}
	var out := _spread(delta, {}, grid)
	print("TERRAIN_SETTLE %d floor samples met the ground; %d vertices lowered, %d blended" % [fixed, delta.size(), out.size() - delta.size()])
	return out


## Earth heaped under something modelled for flat ground (a colossal tree's roots), queued before the stamp
## (so the flora grows on it): {c: Vector2 centre, core: float, out: float, bins: int, ring: PackedFloat32Array}.
## `ring` holds a world y per metre of distance d and angle bin (index d * bins + a, NAN for none); within `core`
## of the centre the ground rises to it (bilinear between bins), and from core to out it blends back to the land
## as it was. Only ever raises. apply() raises it and clears the queue.
static var mounds: Array[Dictionary] = []


static func _mound_y(m: Dictionary, d: float, ang: float) -> float:
	var ring: PackedFloat32Array = m.ring
	var n: int = m.bins
	var rows := ring.size() / n
	var fa := ang / TAU * float(n)
	var a0 := (floori(fa) % n + n) % n
	var a1 := (a0 + 1) % n
	var ta := fa - floorf(fa)
	var d0 := mini(int(d), rows - 1)
	var d1 := mini(d0 + 1, rows - 1)
	var td := clampf(d - float(d0), 0.0, 1.0)
	var y0 := lerpf(ring[d0 * n + a0], ring[d0 * n + a1], ta)
	var y1 := lerpf(ring[d1 * n + a0], ring[d1 * n + a1], ta)
	return lerpf(y0, y1, td)


static func _mound_delta(grid: _Grid, m: Dictionary) -> Dictionary:
	var raw := {}
	var c: Vector2 = m.c
	var core: float = m.core
	var reach: float = m.out
	for idx in grid.indices_in(c.x - reach, c.y - reach, c.x + reach, c.y + reach):
		var w := grid.world(idx)
		var off := Vector2(w.x, w.z) - c
		var d := off.length()
		if d > reach:
			continue
		var tgt := _mound_y(m, minf(d, core), atan2(off.x, off.y))
		var dy := 0.0
		if not is_nan(tgt):
			dy = maxf(tgt - w.y, 0.0) * (1.0 - smoothstep(core, reach, d)) * smoothstep(2.0, 5.0, d)
		raw[idx] = dy
	# one vertex standing up alone is a spike on a 2 m grid: two passes of a 3 x 3 mean make the heap one swell
	for pass_n in 4:
		var soft := {}
		for idx: int in raw:
			var sum := 0.0
			for dj in range(-1, 2):
				for di in range(-1, 2):
					sum += float(raw.get(idx + dj * grid.nx + di, 0.0))
			soft[idx] = sum / 9.0
		raw = soft
	var out := {}
	for idx: int in raw:
		var dy := float(raw[idx])
		if m.has("floor"):                       # inside the hollow the floor is level, whatever the land did there
			var w := grid.world(idx)
			var d := Vector2(w.x, w.z).distance_to(c)
			var wf := 1.0 - smoothstep(5.3, 6.3, d)
			var off := absf(wrapf(atan2(w.x - c.x, w.z - c.y) - float(m.door), -PI, PI))
			var wd := (1.0 - smoothstep(0.35, 1.0, off)) * (1.0 - smoothstep(10.0, 14.0, d)) * (1.0 - wf)
			var ramp := float(m.sill) - float(m.ramp) * maxf(d - 6.2, 0.0)       # the doorway's approach, up or down to it
			dy = lerpf(lerpf(dy, float(m.floor) - w.y, wf), ramp - w.y, wd)
		if absf(dy) > 0.02:
			out[idx] = dy
	return out


## Apply a per-grid-vertex height delta to the terrain mesh (verts + normals) and its collision.
static func _write(terrain: MeshInstance3D, body: StaticBody3D, grid: _Grid, arrays: Array, verts: PackedVector3Array, out: Dictionary) -> void:
	_own(body, grid)
	for idx: int in out:
		_dh[idx] = float(_dh.get(idx, 0.0)) + float(out[idx])
	var inv := terrain.global_transform.affine_inverse()
	for idx: int in out:
		var vi: int = grid.vert_of[idx]
		if vi < 0:
			continue
		var wv := terrain.global_transform * verts[vi]
		verts[vi] = inv * (wv + Vector3.UP * float(out[idx]))
	# normals of the touched vertices, from their grid neighbours
	if arrays[Mesh.ARRAY_NORMAL] != null:
		var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for idx: int in out:
			var vi: int = grid.vert_of[idx]
			if vi >= 0:
				nrm[vi] = grid.normal_at(idx, verts, terrain.global_transform)
		arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, terrain.mesh.surface_get_material(0))
	terrain.mesh = mesh
	_arrays = arrays
	_arrays_id = mesh.get_instance_id()
	grid.mesh_id = _arrays_id
	# collision follows: shift each face vertex by the same field (bilinear between grid points)
	var tri: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if grid.exact else PackedInt32Array()
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null or not (cs.shape is ConcavePolygonShape3D):
			continue
		var faces := (cs.shape as ConcavePolygonShape3D).get_faces()
		var xf := body.global_transform * cs.transform
		var xi := xf.affine_inverse()
		if grid.exact and faces.size() == tri.size():
			faces = _write_cells(faces, tri, verts, xi * terrain.global_transform, grid, out)
		else:
			for k in faces.size():
				var wp := xf * faces[k]
				var dy := grid.field(out, wp.x, wp.z)
				if dy != 0.0:
					faces[k] = xi * (wp + Vector3.UP * dy)
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = (cs.shape as ConcavePolygonShape3D).backface_collision
		shape.set_faces(faces)
		cs.shape = shape


## An exact grid's shape holds the mesh's triangles in index order, two a cell: only the cells round the moved
## vertices are rewritten (from the mesh's vertices, `m` = mesh space to shape space), not all 653,000 corners.
static func _write_cells(faces: PackedVector3Array, tri: PackedInt32Array, verts: PackedVector3Array, m: Transform3D, grid: _Grid, out: Dictionary) -> PackedVector3Array:
	var cw := grid.nx - 1
	var done := {}
	for idx: int in out:
		var i := idx % grid.nx
		var j := idx / grid.nx
		for cj in range(maxi(j - 1, 0), mini(j, grid.nz - 2) + 1):
			for ci in range(maxi(i - 1, 0), mini(i, cw - 1) + 1):
				var cell := cj * cw + ci
				if done.has(cell):
					continue
				done[cell] = true
				for k in range(cell * 6, cell * 6 + 6):
					faces[k] = m * verts[tri[k]]
	return faces


class _Grid:
	var nx := 0
	var nz := 0
	var x0 := 0.0
	var z0 := 0.0
	var step := 1.0
	var vert_of := PackedInt32Array()     # grid index -> vertex index (-1 none)
	var ys := PackedFloat32Array()        # world y per grid index
	var xf := Transform3D.IDENTITY
	var exact := false                    # RealmLand's layout: tri_height() knows the triangles
	var mesh_id := 0                      # the terrain mesh ys describes

	## RealmLand's terrain (dims [x0, z0, step, nx, nz]: vertex k is grid index k, cells of [a, b, c, b, d, c]),
	## checked at a few cells and corners. False (and the generic build() is used) when it does not hold.
	func build_regular(verts: PackedVector3Array, idx: Variant, t: Transform3D, dims: Array) -> bool:
		if dims.size() != 5 or not t.basis.is_equal_approx(Basis.IDENTITY) or not (idx is PackedInt32Array):
			return false
		nx = int(dims[3])
		nz = int(dims[4])
		x0 = float(dims[0]) + t.origin.x
		z0 = float(dims[1]) + t.origin.z
		step = float(dims[2])
		var ia: PackedInt32Array = idx
		if nx < 2 or nz < 2 or verts.size() != nx * nz or ia.size() != (nx - 1) * (nz - 1) * 6:
			return false
		var cw := nx - 1
		for cell: int in [0, cw - 1, (nz - 2) * cw, (nz - 1) * cw - 1, ((nz - 1) / 2) * cw + cw / 2]:
			var a := (cell / cw) * nx + cell % cw
			var want := [a, a + 1, a + nx, a + 1, a + nx + 1, a + nx]
			for q in 6:
				if ia[cell * 6 + q] != want[q]:
					return false
		for k: int in [0, nx - 1, nx * nz - 1, (nz / 2) * nx + nx / 2]:
			var w := t * verts[k]
			if absf(w.x - (x0 + (k % nx) * step)) > 0.001 or absf(w.z - (z0 + (k / nx) * step)) > 0.001:
				return false
		xf = t
		vert_of.resize(nx * nz)
		ys.resize(nx * nz)
		var oy := t.origin.y
		for k in nx * nz:
			vert_of[k] = k
			ys[k] = verts[k].y + oy
		exact = true
		return true

	## The terrain's height at world (x, z) on its triangles (exact grids only), NAN off the grid.
	func tri_height(x: float, z: float) -> float:
		var fx := (x - x0) / step
		var fz := (z - z0) / step
		var i := floori(fx)
		var j := floori(fz)
		if i < 0 or j < 0 or i >= nx - 1 or j >= nz - 1 or ys.is_empty():
			return NAN
		var u := fx - float(i)
		var v := fz - float(j)
		var a := j * nx + i
		var hb := ys[a + 1]
		var hc := ys[a + nx]
		if u + v <= 1.0:                      # triangle (i, j) (i + 1, j) (i, j + 1)
			var ha := ys[a]
			return ha + u * (hb - ha) + v * (hc - ha)
		var hd := ys[a + nx + 1]              # triangle (i + 1, j) (i + 1, j + 1) (i, j + 1)
		return hd + (1.0 - u) * (hc - hd) + (1.0 - v) * (hb - hd)

	## The heights follow a write (the caller's: a settle pass shifts them before its one write).
	func shift(out: Dictionary) -> void:
		for idx: int in out:
			if vert_of[idx] >= 0:
				ys[idx] += float(out[idx])

	func build(verts: PackedVector3Array, t: Transform3D) -> bool:
		xf = t
		var xs := {}
		var zs := {}
		for v in verts:
			var w := t * v
			xs[roundi(w.x * 100.0)] = true
			zs[roundi(w.z * 100.0)] = true
		var xk: Array = xs.keys()
		var zk: Array = zs.keys()
		xk.sort()
		zk.sort()
		if xk.size() < 2 or zk.size() < 2:
			return false
		nx = xk.size()
		nz = zk.size()
		x0 = float(xk[0]) / 100.0
		z0 = float(zk[0]) / 100.0
		step = (float(xk[1]) - float(xk[0])) / 100.0
		if step < 0.05 or nx * nz > verts.size() * 2:
			return false
		vert_of.resize(nx * nz)
		vert_of.fill(-1)
		ys.resize(nx * nz)
		for vi in verts.size():
			var w := t * verts[vi]
			var i := roundi((w.x - x0) / step)
			var j := roundi((w.z - z0) / step)
			if i >= 0 and j >= 0 and i < nx and j < nz:
				vert_of[j * nx + i] = vi
				ys[j * nx + i] = w.y
		return true

	func world(idx: int) -> Vector3:
		return Vector3(x0 + float(idx % nx) * step, ys[idx], z0 + float(idx / nx) * step)

	func indices_in(ax: float, az: float, bx: float, bz: float) -> PackedInt32Array:
		var out := PackedInt32Array()
		var i0 := clampi(floori((ax - x0) / step), 0, nx - 1)
		var i1 := clampi(ceili((bx - x0) / step), 0, nx - 1)
		var j0 := clampi(floori((az - z0) / step), 0, nz - 1)
		var j1 := clampi(ceili((bz - z0) / step), 0, nz - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				if vert_of[j * nx + i] >= 0:
					out.append(j * nx + i)
		return out

	func field(d: Dictionary, x: float, z: float) -> float:
		var fx := (x - x0) / step
		var fz := (z - z0) / step
		var i := floori(fx)
		var j := floori(fz)
		if i < 0 or j < 0 or i >= nx - 1 or j >= nz - 1:
			return 0.0
		var tx := fx - float(i)
		var tz := fz - float(j)
		var a: float = d.get(j * nx + i, 0.0)
		var b: float = d.get(j * nx + i + 1, 0.0)
		var c: float = d.get((j + 1) * nx + i, 0.0)
		var e: float = d.get((j + 1) * nx + i + 1, 0.0)
		if a == 0.0 and b == 0.0 and c == 0.0 and e == 0.0:
			return 0.0
		return lerpf(lerpf(a, b, tx), lerpf(c, e, tx), tz)

	func normal_at(idx: int, verts: PackedVector3Array, t: Transform3D) -> Vector3:
		var i := idx % nx
		var j := idx / nx
		var h := func(ii: int, jj: int) -> float:
			ii = clampi(ii, 0, nx - 1)
			jj = clampi(jj, 0, nz - 1)
			var vi: int = vert_of[jj * nx + ii]
			return (t * verts[vi]).y if vi >= 0 else 0.0
		var dx: float = float(h.call(i + 1, j)) - float(h.call(i - 1, j))
		var dz: float = float(h.call(i, j + 1)) - float(h.call(i, j - 1))
		var n := Vector3(-dx, 2.0 * step, -dz).normalized()
		return (t.basis.inverse() * n).normalized()
