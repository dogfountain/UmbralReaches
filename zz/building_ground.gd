extends Node
## Every part of every building planted. Boots the night, waits for the Realm, then takes each building (a WorldLanes site with a
## floor of its own: a rect whose ground is cut below its floor) and every still mesh standing in it, split into its parts (a
## mesh's welded islands, a MultiMesh's instances). Each part's footing (its lowest vertices, one per CELL square) is read
## against what is under each point: the terrain, a solid that is not the building (rock, a yard's floor, a platform: the first
## collider a ray down from the point meets outside the building's own parts), or a still mesh round the building that is not
## judged (an earth mound, a rubble skirt, paving: it can be stood on and it closes a side).
##   HANG   a part that stands on the ground (its lowest point within REACH of it) whose base is over the ground by more than
##          TOL at a point seen from outside (an open side within PEEK: no part, no mesh, no solid and no land there), with
##          nothing under that point. A gap under a floor walled in on every side is not seen and not counted.
##   FLOAT  a part that neither meets the ground nor touches, through other parts, a part that does.
## Pillars everywhere (Luke: "so many places where pillars, etc not on the floor"): every upright still piece outside the sites
## (a pillar, post, column, standing stone, lamp post or cross: at least PILLAR_H tall and PILLAR_RATIO times taller than wide),
## in ruins, landmarks and by the ways, is judged the same way on its own, against everything round it:
##   PILLAR HANG   its base over the ground somewhere seen from outside;  PILLAR FLOAT   it meets nothing at all.
## Run:  godot --headless --path . res://zz/building_ground.tscn [-- --only=<site name part> --floors --out=<tsv> --verbose]
##   --only     only the sites whose name holds this (and no pillar sweep)
##   --floors   only the sites with a floor of their own (default: every rect site, the open-air ones too: graves, low walls)
##   --no-pillars  no pillar sweep
##   --out      one TSV row per part (default /tmp/building_ground.tsv)
##   --verbose  every hanging point, not only each part's worst
##   --dump     every mesh that reaches a site, with why it was taken or not
##   --probe=x:z  every part and surrounding piece over that point: its footing gaps, what each foot stands on, what it touches
## A floating cluster (the parts that touch each other and nothing grounded: a roof, an arch) is one FLOAT line, with the drop from
## its base to the nearest grounded part under it.
## Exit 1 when any part hangs or floats.
const SeatP := preload("res://core/world/seat_props.gd")
const Footing := preload("res://core/world/footing.gd")
const Land := preload("res://core/world/realm/realm_land.gd")

const TOL := 0.08            ## a footing point this far over the ground or less is on it
const REACH := 0.6           ## a part whose lowest point is this near the ground stands on it (higher, it stands on another part)
const TOUCH := 0.12          ## a point this near a part's box touches the part
const SLAB := 0.2            ## a part's footing: its vertices this near its lowest
const CELL := 0.5            ## one footing point per this square (the lowest in it)
const PAD := 0.6             ## a part is a building's when its middle stands in the site's rect grown by this
const AROUND := 1.5          ## meshes this near a site's rect (and not its parts) are its surroundings
const PEEK := 0.5            ## how far out from a footing point the seen-from-outside test looks
const HASH := 2.0            ## the lookup grid (m)
const MAX_VERTS := 400000    ## a mesh bigger than this is one part, not split into islands
const SPAN_GAP := 1.8        ## a foot over an opening this deep, with the part standing on both sides of it, is a lintel's or an arch's span
const WET := 0.5             ## a footing point this near over the water (or under it) is carried by it: rafts, floating lamps, piers
const PILLAR_H := 0.8        ## an upright piece this tall or more is a pillar ...
const PILLAR_RATIO := 1.5    ## ... when it is this many times taller than its widest side
const SKIP_ROOTS := ["Wildlife", "NightLife", "Progression", "Wayfarers"]
const SKIP_NAMES := ["terrain", "water", "river", "lava", "sky", "mist", "fog", "cloud", "star", "moon", "plume", "beacon", "shaft", "decal", "glow", "glint", "halo", "ripple", "foam", "smoke", "flame", "spark", "ember", "godray", "carve", "rune_glow", "spray", "grapple", "crownsfall", "load_"]      ## (grapple: the Tether's ring floats by design; load_: a crane's block on its rope)
const FLORA_NAMES := ["grass", "fern", "blade", "pebble", "moss", "leaf", "flower", "reed", "weed", "bloom", "bud", "clover", "litter", "flora_", "canopy"]
const DIRS := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071), Vector3(0.7071, 0, -0.7071), Vector3(-0.7071, 0, -0.7071)]

var main: Node
var t := 0
var only := ""
var floors_only := false
var pillars := true
var verbose := false
var dump := false
var out_path := "/tmp/building_ground.tsv"
var space: PhysicsDirectSpaceState3D
var buildings: Array[Dictionary] = []      ## {name, rect (grown by PAD), near (grown by AROUND), parts, env}
var loose: Array = []                      ## every piece in no building (the pillar sweep's pillars and their surroundings)
var pillar_rows: PackedStringArray = []
var probes: Array[Vector2] = []           ## --probe=x:z[,x:z...] lists every piece over those points (debugging the rules)
var _terrain_cache := {}
var n_rays := 0
var skipped := {}


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a == "--floors":
			floors_only = true
		elif a == "--no-pillars":
			pillars = false
		elif a == "--verbose":
			verbose = true
		elif a == "--dump":
			dump = true
		elif a.begins_with("--probe="):
			for pt: String in a.trim_prefix("--probe=").split(","):
				var xz := pt.split(":")
				probes.append(Vector2(float(xz[0]), float(xz[1])))
		elif a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)        # the check rays the world: with physics on its own thread, in the physics window


func _frame_step(_d: float) -> void:
	t += 1
	if t > 60 * 400:
		print("BUILDING GROUND FAIL the Realm never finished building")
		get_tree().quit(1)
		return
	if not main.has_meta("realm_done") or t < 240:
		return
	set_process(false)
	get_tree().quit(run())


## The whole check on a built night. Returns the exit code.
func run() -> int:
	var t0 := Time.get_ticks_msec()
	space = (main as Node3D).get_world_3d().direct_space_state
	_take_sites()
	_walk(main)
	var rows: PackedStringArray = ["site\tpart\tx\ty\tz\tlowest_gap\tstands\thang_gap\thang_points\tconnected"]
	var hangs: Array = []         ## [gap, line]
	var floats: Array = []
	var n_parts := 0
	var used := 0
	var bad_sites := {}
	for b: Dictionary in buildings:
		var parts: Array = b.parts
		if parts.is_empty():
			continue
		used += 1
		n_parts += parts.size()
		_judge(parts, b.env)
		for p: Dictionary in parts:
			var c: Vector3 = p.wc
			rows.append("%s\t%s\t%.2f\t%.2f\t%.2f\t%.3f\t%s\t%.3f\t%d\t%s" % [b.name, p.name, c.x, c.y, c.z, p.low_gap, "ground" if p.stands else "part",
				p.hang_gap, (p.hang_pts as Array).size(), "yes" if p.connected else "NO"])
			if not (p.hang_pts as Array).is_empty():
				var w: Vector3 = p.hang_at
				hangs.append([p.hang_gap, "HANG  %-24s %-64s %.2f m over the ground at (%.1f, %.1f, %.1f), %d of %d footing points" % [b.name, _label(p),
					p.hang_gap, w.x, w.y, w.z, (p.hang_pts as Array).size(), (p.feet as PackedVector3Array).size()], p])
				bad_sites[b.name] = true
		for cl: Dictionary in _float_clusters(parts):
			var w2: Vector3 = cl.at
			var what := _label(cl.first) if int(cl.n) == 1 else "%s and %d more touching it" % [cl.first.name, int(cl.n) - 1]
			var above := ("%.2f m above %s" % [cl.above, cl.under]) if cl.under != "" else "nothing of the building under it"
			floats.append([cl.gap, "FLOAT %-24s %-64s base at (%.1f, %.1f, %.1f): %.2f m over the ground, %s" % [b.name, what, w2.x, w2.y, w2.z,
				cl.gap, above]])
			bad_sites[b.name] = true
	var n_pillars := _pillar_sweep(hangs, floats, bad_sites)
	for pr in probes:
		_probe_dump(pr)
	hangs.sort_custom(func(a: Array, b2: Array) -> bool: return float(a[0]) > float(b2[0]))
	floats.sort_custom(func(a: Array, b2: Array) -> bool: return float(a[0]) > float(b2[0]))
	for h: Array in floats:
		print(h[1])
	for h: Array in hangs:
		print(h[1])
		if verbose:
			for q: Array in (h[2] as Dictionary).hang_pts:
				var v: Vector3 = q[0]
				print("        point (%.2f, %.2f, %.2f) gap %.2f" % [v.x, v.y, v.z, q[1]])
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		for r in rows:
			f.store_line(r)
		for r in pillar_rows:
			f.store_line(r)
		f.close()
	print("BUILDING GROUND %d buildings, %d parts, %d pillars elsewhere: %d hanging, %d floating, in %d places (%d rays, %d ms) -> %s  skipped %s" % [
		used, n_parts, n_pillars, hangs.size(), floats.size(), bad_sites.size(), n_rays, Time.get_ticks_msec() - t0, out_path, skipped])
	if not hangs.is_empty() or not floats.is_empty():
		print("BUILDING GROUND FAIL")
		return 1
	print("BUILDING GROUND PASS")
	return 0


func _probe_dump(probe: Vector2) -> void:
	print("PROBE ---- (%.1f, %.1f)" % [probe.x, probe.y])
	var sets: Array = []
	for b: Dictionary in buildings:
		sets.append([b.name + " parts", b.parts])
	sets.append(["loose", loose])
	for st: Array in sets:
		for q: Dictionary in st[1]:
			var wb: AABB = (q.wb as AABB).grow(0.3)
			if probe.x >= wb.position.x and probe.x <= wb.end.x and probe.y >= wb.position.z and probe.y <= wb.end.z:
				print("PROBE %s %s y %.2f..%.2f size %s feet %d gaps %s on %s connected %s" % [st[0], q.name, (q.wb as AABB).position.y,
					(q.wb as AABB).end.y, (q.wb as AABB).size, (q.feet as PackedVector3Array).size(), q.get("gaps", []), q.get("on", []),
					q.get("connected", "-")])


## The parts left unconnected, gathered into clusters of touching parts (a floating roof is one finding, not its 500 tiles). Each:
## {n, first (the part with the lowest point), at (that point), gap (its gap to the ground), above / under (the gap down to the top of the
## nearest connected part under the cluster's base, and that part's name; "" when there is none)}.
func _float_clusters(parts: Array) -> Array:
	var left: Array[int] = []
	for i in parts.size():
		if not parts[i].connected:
			left.append(i)
	if left.is_empty():
		return []
	var grid := {}
	for i in left:
		var wb: AABB = (parts[i].wb as AABB).grow(TOUCH)
		for gx in range(floori(wb.position.x / HASH), floori(wb.end.x / HASH) + 1):
			for gz in range(floori(wb.position.z / HASH), floori(wb.end.z / HASH) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(i)
	var root := {}
	for i in left:
		root[i] = i
	var find := func(a: int) -> int:
		while root[a] != a:
			a = root[a]
		return a
	for i in left:
		var wi: AABB = (parts[i].wb as AABB).grow(TOUCH)
		var si := _samples(parts[i])
		var cand := {}
		for gx in range(floori(wi.position.x / HASH), floori(wi.end.x / HASH) + 1):
			for gz in range(floori(wi.position.z / HASH), floori(wi.end.z / HASH) + 1):
				for j: int in grid.get(Vector2i(gx, gz), []):
					if j > i:
						cand[j] = true
		for j: int in cand:
			var ri: int = find.call(i)
			var rj: int = find.call(j)
			if ri != rj and wi.intersects(parts[j].wb as AABB) and _touch(parts[i], parts[j], si, _samples(parts[j])):
				root[rj] = ri
	var groups := {}
	for i in left:
		var r: int = find.call(i)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(i)
	var cgrid := {}
	for j in parts.size():
		if not parts[j].connected:
			continue
		var wb: AABB = (parts[j].wb as AABB).grow(TOUCH)
		for gx in range(floori(wb.position.x / HASH), floori(wb.end.x / HASH) + 1):
			for gz in range(floori(wb.position.z / HASH), floori(wb.end.z / HASH) + 1):
				var key := Vector2i(gx, gz)
				if not cgrid.has(key):
					cgrid[key] = []
				(cgrid[key] as Array).append(j)
	var out: Array = []
	for r: int in groups:
		var members: Array = groups[r]
		var first: Dictionary = parts[members[0]]
		for i: int in members:
			if (parts[i].low_at as Vector3).y < (first.low_at as Vector3).y:
				first = parts[i]
		var at: Vector3 = first.low_at
		# the nearest connected part under the cluster: over every footing point of its lowest band, the smallest drop to the top of
		# a connected part whose box covers that point
		var best := INF
		var under := ""
		for i: int in members:
			for v: Vector3 in parts[i].feet:
				if v.y > at.y + 0.3:
					continue
				for j: int in cgrid.get(Vector2i(floori(v.x / HASH), floori(v.z / HASH)), []):
					var wb: AABB = parts[j].wb
					if v.x >= wb.position.x - TOUCH and v.x <= wb.end.x + TOUCH and v.z >= wb.position.z - TOUCH and v.z <= wb.end.z + TOUCH \
							and wb.end.y <= v.y + 0.01 and v.y - wb.end.y < best:
						best = v.y - wb.end.y
						under = parts[j].name
		out.append({"n": members.size(), "first": first, "at": at, "gap": first.low_gap, "above": best, "under": under})
	return out


## Is a piece upright: a pillar, post, column, standing stone?
func _upright(q: Dictionary) -> bool:
	var wb: AABB = q.wb
	return wb.size.y >= PILLAR_H and wb.size.y >= PILLAR_RATIO * maxf(wb.size.x, wb.size.z)


func _label(q: Dictionary) -> String:
	return ("%s (pillar)" % q.name) if _upright(q) else String(q.name)


## Every upright piece outside the sites, judged on its own against the pieces round it. Adds its lines to hangs and floats.
## Returns how many it judged.
func _pillar_sweep(hangs: Array, floats: Array, bad: Dictionary) -> int:
	if not _sweep():
		return 0
	var all: Array = loose.duplicate()
	for b: Dictionary in buildings:
		all.append_array(b.parts)
	var grid := {}
	for i in all.size():
		var wb: AABB = all[i].wb
		for gx in range(floori(wb.position.x / HASH), floori(wb.end.x / HASH) + 1):
			for gz in range(floori(wb.position.z / HASH), floori(wb.end.z / HASH) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []                   # (an Array: a packed array taken out of a Dictionary is a copy)
				(grid[key] as Array).append(i)
	var n := 0
	for i in loose.size():
		var pl: Dictionary = loose[i]
		if not _upright(pl):
			continue
		n += 1
		var around: AABB = (pl.wb as AABB).grow(AROUND)
		var seen := {}
		var env: Array = []
		for gx in range(floori(around.position.x / HASH), floori(around.end.x / HASH) + 1):
			for gz in range(floori(around.position.z / HASH), floori(around.end.z / HASH) + 1):
				for j: int in grid.get(Vector2i(gx, gz), []):
					if j != i and not seen.has(j) and around.intersects(all[j].wb as AABB):
						seen[j] = true
						env.append(all[j])
		_judge([pl], env)
		var c: Vector3 = pl.wc
		var place := String(WorldLanes.site_at(Vector2(c.x, c.z), 6.0).get("name", ""))
		pillar_rows.append("pillar:%s\t%s\t%.2f\t%.2f\t%.2f\t%.3f\tground\t%.3f\t%d\t%s" % [place, pl.name, c.x, c.y, c.z, pl.low_gap, pl.hang_gap,
			(pl.hang_pts as Array).size(), "yes" if pl.connected else "NO"])
		var where := "%-24s" % ("near " + place if place != "" else "-")
		if not (pl.hang_pts as Array).is_empty():
			var w: Vector3 = pl.hang_at
			hangs.append([pl.hang_gap, "PILLAR HANG  %s %-64s %.2f m over the ground at (%.1f, %.1f, %.1f), %d of %d footing points" % [where, pl.name,
				pl.hang_gap, w.x, w.y, w.z, (pl.hang_pts as Array).size(), (pl.feet as PackedVector3Array).size()], pl])
			bad[pl.name] = true
		if not pl.connected:
			var w2: Vector3 = pl.low_at
			floats.append([pl.low_gap, "PILLAR FLOAT %s %-64s lowest point %.2f m over the ground at (%.1f, %.1f, %.1f)" % [where, pl.name, pl.low_gap,
				w2.x, w2.y, w2.z]])
			bad[pl.name] = true
	return n


## The buildings: the rect sites with a floor of their own (with --open, every rect site), named --only when given.
func _take_sites() -> void:
	for s: Dictionary in WorldLanes.sites:
		if s.has("seg") or s.has("circle"):
			continue
		if floors_only and not WorldLanes.is_floor_site(s):
			continue
		if only != "" and not String(s.name).contains(only):
			continue
		var r: Rect2 = s.rect
		buildings.append({"name": String(s.name), "rect": r.grow(PAD), "near": r.grow(AROUND), "parts": [], "env": []})


func _skip_node(n: Node) -> bool:
	var top := String(main.get_path_to(n)).get_slice("/", 0)
	if top in SKIP_ROOTS:
		return true
	var nm := String(n.name).to_lower()
	for k: String in SKIP_NAMES:
		if nm.contains(k):
			return true
	if n is MultiMeshInstance3D or top == "RealmFlora":
		for k: String in FLORA_NAMES:
			if nm.begins_with(k):
				return true                  # (plants are drawn as batches: a built piece named for its material, reed__stone, is not a reed)
	var p := n.get_parent()
	while p != null and p != main:
		if p is CharacterBody3D or p is RigidBody3D or p is Skeleton3D or p.is_in_group(Groups.ENEMY) or p.is_in_group(&"villager"):
			return true                      # (a body: an enemy, a villager, a tavern patron's rig)
		var pn := String(p.name).to_lower()
		if pn.begins_with("terrain") or pn.contains("ossuary"):
			return true
		p = p.get_parent()
	return false


## The buildings whose surroundings a world box's footprint reaches.
func _sites_hit(wb: AABB) -> Array[int]:
	var r := Rect2(wb.position.x, wb.position.z, wb.size.x, wb.size.z)
	var out: Array[int] = []
	for i in buildings.size():
		if (buildings[i].near as Rect2).intersects(r, true):
			out.append(i)
	return out


## The building a part belongs to: the smallest rect its middle stands in (-1: none).
func _owner(c: Vector3, cand: Array[int]) -> int:
	var best := -1
	var area := INF
	for i in cand:
		var r: Rect2 = buildings[i].rect
		if r.has_point(Vector2(c.x, c.z)) and r.get_area() < area:
			best = i
			area = r.get_area()
	return best


## The pillar sweep runs on the whole world (not with --only, which looks at named sites).
func _sweep() -> bool:
	return pillars and only == ""


func _walk(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not n is GeometryInstance3D:
			continue
		var gi := n as GeometryInstance3D
		var why := ""
		if not gi.is_visible_in_tree() or gi.layers == 0:
			why = "hidden"
		elif gi.visibility_range_begin > 0.0:
			why = "far stand-in"
		elif _skip_node(n):
			why = "skipped by name"
		elif n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
				why = "no 3D multimesh"
		elif n is MeshInstance3D:
			if (n as MeshInstance3D).mesh == null:
				why = "no mesh"
		else:
			why = "not a mesh"
		var cand := _sites_hit(gi.global_transform * gi.get_aabb())
		if cand.is_empty() and not _sweep():
			continue
		if dump and not cand.is_empty():
			print("DUMP %s %s %s" % [gi.get_class(), main.get_path_to(gi), why if why != "" else "taken"])
		if why != "":
			continue
		if n is MultiMeshInstance3D:
			_take_multimesh(n as MultiMeshInstance3D, cand)
		else:
			_take_mesh(n as MeshInstance3D, cand)


func _take_multimesh(mmi: MultiMeshInstance3D, cand: Array[int]) -> void:
	var mm := mmi.multimesh
	var bb := mm.mesh.get_aabb()
	var feet := Footing.base_points(mm.mesh, SLAB, CELL)
	var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	for i in cnt:
		var xf := mmi.global_transform * mm.get_instance_transform(i)
		var wf := PackedVector3Array()
		for v in feet:
			wf.append(xf * v)
		_place("%s[%d]" % [main.get_path_to(mmi), i], xf, bb, wf, cand)


func _take_mesh(mi: MeshInstance3D, cand: Array[int]) -> void:
	var xf := mi.global_transform
	var name := String(main.get_path_to(mi))
	var surfaces: Array = []
	var nv := 0
	for s in mi.mesh.get_surface_count():
		# (no surface_get_primitive_type check: headless, the dummy renderer answers 0 for every surface; a surface whose
		# index count is not a whole number of triangles is not triangles)
		var arr := mi.mesh.surface_get_arrays(s)
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(vs.size())
			for k in vs.size():
				idx[k] = k
		if idx.size() % 3 != 0:
			continue
		nv += vs.size()
		surfaces.append([vs, idx])
	if surfaces.is_empty():
		return
	if nv > MAX_VERTS:
		skipped["whole_mesh"] = int(skipped.get("whole_mesh", 0)) + 1
		var all := PackedVector3Array()
		for pair: Array in surfaces:
			all.append_array(pair[0])
		_island(cand, name, xf, all)
		return
	# one part per welded island (a merged building is many pieces in one mesh); islands of different surfaces that share
	# vertices are one piece too (a wall's stone and its mortar in two materials)
	var verts := PackedVector3Array()
	var idx_all := PackedInt32Array()
	for pair: Array in surfaces:
		var base := verts.size()
		verts.append_array(pair[0])
		for i: int in (pair[1] as PackedInt32Array):
			idx_all.append(base + i)
	var comp := SeatP.island_of(verts, idx_all)
	var groups := {}
	for vi in verts.size():
		var c := comp[vi]
		if c < 0:
			continue
		if not groups.has(c):
			groups[c] = []                       # (an Array: a PackedVector3Array taken out of a Dictionary is a copy)
		(groups[c] as Array).append(verts[vi])
	var k := 0
	for c: int in groups:
		var pts := PackedVector3Array(groups[c] as Array)
		if pts.size() < 4:
			continue
		_island(cand, name if groups.size() == 1 else "%s#%d" % [name, k], xf, pts)
		k += 1


## One piece from a set of its local vertices.
func _island(cand: Array[int], name: String, xf: Transform3D, local: PackedVector3Array) -> void:
	var lo := local[0]
	var hi := local[0]
	var low := INF
	var world := PackedVector3Array()
	world.resize(local.size())
	for i in local.size():
		var v := local[i]
		lo = lo.min(v)
		hi = hi.max(v)
		var w := xf * v
		world[i] = w
		low = minf(low, w.y)
	var cells := {}
	for w in world:
		if w.y < low + SLAB:
			var key := Vector2i(floori(w.x / CELL), floori(w.z / CELL))
			if not cells.has(key) or (cells[key] as Vector3).y > w.y:
				cells[key] = w
	_place(name, xf, AABB(lo, hi - lo), PackedVector3Array(cells.values()), cand)


## A piece is a part of the building whose rect its middle stands in, or else the surroundings of every building it comes near.
func _place(name: String, xf: Transform3D, bb: AABB, feet: PackedVector3Array, cand: Array[int]) -> void:
	if feet.is_empty():
		return
	var sc := xf.basis.get_scale().abs()
	var grow := Vector3(TOUCH / maxf(sc.x, 0.001), TOUCH / maxf(sc.y, 0.001), TOUCH / maxf(sc.z, 0.001))
	var wb := xf * bb
	var item := {"name": name, "xf": xf, "inv": xf.affine_inverse(), "bb": bb, "grow": grow, "wb": wb, "wc": xf * bb.get_center(), "feet": feet}
	var owner := _owner(item.wc, cand)
	if owner >= 0:
		(buildings[owner].parts as Array).append(item)
	var r := Rect2(wb.position.x, wb.position.z, wb.size.x, wb.size.z)
	for i in cand:
		if i != owner and (buildings[i].near as Rect2).intersects(r, true):
			(buildings[i].env as Array).append(item)        # (a neighbour's part is this building's surroundings)
	if owner < 0 and _sweep():
		loose.append(item)


## The terrain's height under (x, z), cached on a 0.1 m grid.
func _terrain(x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 10.0), roundi(z * 10.0))
	if _terrain_cache.has(key):
		return _terrain_cache[key]
	n_rays += 1
	var g := Footing.terrain_y(space, x, z, NAN)
	_terrain_cache[key] = g
	return g


## Is world point p inside item q's box, grown by TOUCH (or by `pad` m when pad >= 0)?
func _inside(q: Dictionary, p: Vector3, pad := -1.0) -> bool:
	var g: Vector3 = q.grow if pad < 0.0 else (q.grow as Vector3) * (pad / TOUCH)
	var l: Vector3 = (q.inv as Transform3D) * p
	var bb: AABB = q.bb
	return l.x >= bb.position.x - g.x and l.x <= bb.end.x + g.x and l.y >= bb.position.y - g.y and l.y <= bb.end.y + g.y \
		and l.z >= bb.position.z - g.z and l.z <= bb.end.z + g.z


## The samples of a part's box that a touching part must reach: its corners, face middles and middle.
func _samples(q: Dictionary) -> PackedVector3Array:
	var bb: AABB = q.bb
	var xf: Transform3D = q.xf
	var out := PackedVector3Array()
	for i in 8:
		out.append(xf * bb.get_endpoint(i))
	var c := bb.get_center()
	var h := bb.size * 0.5
	for d: Vector3 in [Vector3(h.x, 0, 0), Vector3(-h.x, 0, 0), Vector3(0, h.y, 0), Vector3(0, -h.y, 0), Vector3(0, 0, h.z), Vector3(0, 0, -h.z)]:
		out.append(xf * (c + d))
	out.append(xf * c)
	return out


## The top of the first solid between y0 and y1 at (x, z) that is not one of the building's own parts (NAN: none). The ray steps
## past colliders whose hit lies in a part's box (the building's own walls and floors: what holds a part up through the
## building is the FLOAT test's business).
func _solid_below(items: Array, n_own: int, near: Callable, x: float, z: float, y0: float, y1: float) -> float:
	var ex: Array[RID] = []
	for k in 8:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, y0, z), Vector3(x, y1, z), 1)
		q.exclude = ex
		n_rays += 1
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		var hp: Vector3 = hit.position
		var col := hit.collider as Node
		var own := col is CharacterBody3D or col is RigidBody3D or String(col.name).begins_with("Terrain")
		if not own:
			for qi: int in near.call(hp):
				if qi < n_own and _inside(items[qi], hp, 0.05):
					own = true
					break
		if not own:
			return hp.y
		ex.append(hit.rid)
	return NAN


## Judge `parts` (FLOAT and HANG) against each other and their surroundings `env` (stood on, never judged).
func _judge(parts: Array, env: Array) -> void:
	var n_own := parts.size()
	var items: Array = parts.duplicate()
	items.append_array(env)
	# lookup grid of every item's world box
	var grid := {}
	for i in items.size():
		var wb: AABB = (items[i].wb as AABB).grow(TOUCH)
		for gx in range(floori(wb.position.x / HASH), floori(wb.end.x / HASH) + 1):
			for gz in range(floori(wb.position.z / HASH), floori(wb.end.z / HASH) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []                   # (an Array: a packed array taken out of a Dictionary is a copy)
				(grid[key] as Array).append(i)
	var near := func(p: Vector3) -> Array:
		return grid.get(Vector2i(floori(p.x / HASH), floori(p.z / HASH)), [])
	# each part's footing: on the land or a solid (its gap), on the surroundings, on another part, or over a gap
	for pi in n_own:
		var p: Dictionary = parts[pi]
		var feet: PackedVector3Array = p.feet
		var gaps := PackedFloat32Array()
		var on := PackedByteArray()          ## 0 over a gap, 1 on the ground, 2 on the surroundings, 3 on another part
		var low_gap := INF
		var low_at := Vector3.ZERO
		var ground_gap := INF                ## the lowest gap to the land or a solid alone (what decides that a part stands on the ground)
		for v in feet:
			var gap := INF
			var state := 0
			var tg := _terrain(v.x, v.z)
			if not is_nan(tg):
				gap = v.y - tg
			if gap > TOL and Land.in_water(v.x, v.z) and v.y <= Land.water_y_at(v.x, v.z) + WET:
				state = 2                        # afloat or in the water: a gap under the surface is not seen
			if gap > TOL and state == 0:
				var under := v - Vector3(0, 0.05, 0)
				for qi: int in near.call(under):
					if qi != pi and _inside(items[qi], under):
						state = 2 if qi >= n_own else 3
						if state == 2:
							break
				if state == 0:
					var sg := _solid_below(items, n_own, near, v.x, v.z, v.y - 0.01, (tg if not is_nan(tg) else v.y - 30.0) - 0.2)
					if not is_nan(sg):
						gap = minf(gap, v.y - sg)
			if state == 0 and gap <= TOL:
				state = 1
			if state != 2:
				ground_gap = minf(ground_gap, gap)
			if state == 2:
				gap = 0.0
			gaps.append(gap)
			on.append(state)
			if gap < low_gap:
				low_gap = gap
				low_at = v
		p.gaps = gaps
		p.on = on
		p.low_gap = low_gap
		p.low_at = low_at
		p.stands = ground_gap <= REACH          # (a part held up by its neighbours high on a wall does not stand on the ground)
		p.connected = on.has(1) or on.has(2)
		p.hang_gap = 0.0
		p.hang_at = Vector3.ZERO
		p.hang_pts = []
	# HANG: a standing part's footing over a gap that can be seen from outside
	for pi in n_own:
		var p: Dictionary = parts[pi]
		if not p.stands or not (p.on as PackedByteArray).has(1):
			continue                         # (a part carried by others, not standing on the ground: a bed on its wheels, a leaf on its hinges, a deck on its piles)
		var feet: PackedVector3Array = p.feet
		for k in feet.size():
			if p.on[k] != 0 or is_inf(p.gaps[k]):
				continue
			var v := feet[k]
			if p.gaps[k] >= SPAN_GAP and _spans_over(p, k):
				continue                         # a lintel over a door, an arch stone, a deck between banks
			if not _seen(items, n_own, pi, v, near):
				continue
			(p.hang_pts as Array).append([v, p.gaps[k]])
			if p.gaps[k] > float(p.hang_gap):
				p.hang_gap = p.gaps[k]
				p.hang_at = v
	# FLOAT: reach every part from the ones on the ground through touching parts
	var samples := []
	for p: Dictionary in parts:
		samples.append(_samples(p))
	var queue: Array[int] = []
	for i in n_own:
		if not parts[i].connected:
			# touching the surroundings (a neighbour's wall, a rock) holds a part as standing on them does
			var wi: AABB = (parts[i].wb as AABB).grow(TOUCH)
			var cand0 := {}
			for gx in range(floori(wi.position.x / HASH), floori(wi.end.x / HASH) + 1):
				for gz in range(floori(wi.position.z / HASH), floori(wi.end.z / HASH) + 1):
					for j: int in grid.get(Vector2i(gx, gz), []):
						if j >= n_own:
							cand0[j] = true
			for j: int in cand0:
				if wi.intersects(items[j].wb as AABB) and _touch(parts[i], items[j], samples[i], _samples(items[j])):
					parts[i].connected = true
					break
		if parts[i].connected:
			queue.append(i)
	while not queue.is_empty():
		var a: int = queue.pop_back()
		var pa: Dictionary = parts[a]
		var wa: AABB = (pa.wb as AABB).grow(TOUCH)
		var cand := {}
		for gx in range(floori(wa.position.x / HASH), floori(wa.end.x / HASH) + 1):
			for gz in range(floori(wa.position.z / HASH), floori(wa.end.z / HASH) + 1):
				for j: int in grid.get(Vector2i(gx, gz), []):
					if j < n_own:
						cand[j] = true
		for j: int in cand:
			var pb: Dictionary = parts[j]
			if pb.connected or not wa.intersects(pb.wb as AABB):
				continue
			if _touch(pa, pb, samples[a], samples[j]):
				pb.connected = true
				queue.append(j)


## Does part p stand (on the ground, its surroundings or another part) on both sides of its foot k?
func _spans_over(p: Dictionary, k: int) -> bool:
	var feet: PackedVector3Array = p.feet
	var v := feet[k]
	var held: Array[Vector3] = []
	for j in feet.size():
		if j != k and (p.on[j] != 0 or p.gaps[j] <= TOL):
			held.append(feet[j])
	for a in held:
		for b in held:
			var da := Vector2(a.x - v.x, a.z - v.z)
			var db := Vector2(b.x - v.x, b.z - v.z)
			if da.length() > 0.2 and db.length() > 0.2 and da.normalized().dot(db.normalized()) < -0.7:
				return true
	return false


func _touch(a: Dictionary, b: Dictionary, sa: PackedVector3Array, sb: PackedVector3Array) -> bool:
	for v: Vector3 in b.feet:
		if _inside(a, v):
			return true
	for v: Vector3 in sb:
		if _inside(a, v):
			return true
	for v: Vector3 in a.feet:
		if _inside(b, v):
			return true
	for v: Vector3 in sa:
		if _inside(b, v):
			return true
	return false


## Can footing point v of part pi be seen from outside: is some side of it open (no part, no surroundings and no solid there,
## and the land there not over it)?
func _seen(items: Array, n_own: int, pi: int, v: Vector3, near: Callable) -> bool:
	for d: Vector3 in DIRS:
		var q: Vector3 = v + d * PEEK
		var g := _terrain(q.x, q.z)
		if not is_nan(g) and g > v.y - 0.02:
			continue                              # the land rises on that side: earth, not a gap
		var shut := false
		for probe: Vector3 in [q, q + Vector3(0, 0.6, 0)]:
			for qi: int in near.call(probe):
				if qi != pi and _inside(items[qi], probe, 0.02):
					shut = true
					break
			if shut:
				break
		if shut:
			continue
		if not is_nan(_solid_below(items, n_own, near, q.x, q.z, v.y + 0.6, v.y - 0.02)):
			continue                              # a solid beside it at that height (a rock, a platform)
		return true
	return false
