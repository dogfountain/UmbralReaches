extends Node
const Footing := preload("res://core/world/footing.gd")
## Every built walk fully joined (Luke: "if a bridge doesnt have two fully connecting ends, and if a stairway doesnt have fully
## conected platform"). Boots the night, waits for the Realm and its navigation mesh (RealmNav: baked from the WORLD collision,
## agent radius 0.5), and finds the walkable floors of built things that cannot be reached: the mesh's islands (polygons joined by
## shared edges) of at least MIN_AREA m2, on a built collider (not the land, a rock or a tree), from which no path leads to the
## wanderer's start. A floor that nearly meets a reachable one is meant to join it (a landing, a deck, a stair's top, a dais):
## round its edge, every SPACING m, rays down at DS m steps give the floor's profile out to REACH m, and its smallest break is
## where the join failed:
##   STEP  the floor goes up or down by more than the wanderer's step (Player.STEP_MAX, 0.45) onto a walkable floor that carries
##         on (not a wall's or a rail's top): a stair's top under its landing, a bridge's end over its bank. Up steps over
##         MANTLE (1.1) cannot be climbed at all.
##   GAP   the floor stops (nothing walkable under, or a fall of more than DROP) and comes back at about its height within
##         GAP_MAX: a deck short of its bank, a missing tread.
##   DOOR  each registered doorway (WorldLanes.portals): the floor's profile straight through it, its worst break over the step.
##   END   a reachable deck or span (a built floor at least SPAN_L long, under SPAN_W wide, its middle SPAN_H or more over the
##         land: a bridge, a causeway, a walk) whose end looks out on a walkable floor (a bank, a landing) that no short path
##         reaches from that end: a bridge joined at one bank only.
## Unreachable floors that meet nothing walkable within REACH (a roof's top, a closed room) go to the tsv only, as ISLAND rows.
## Run: godot --headless --path . res://zz/building_ground.tscn's sibling res://zz/structure_connect.tscn [-- --out=<tsv> --near=x:z:r]
##   --near  only the islands within r m of x, z
## Exit 1 when a join or a doorway fails.

const STEP := 0.45            ## Player.STEP_MAX: a rise the wanderer walks straight up
const MANTLE := 1.1           ## Player.MANTLE_MAX: a ledge he can pull himself onto
const DROP := 1.6             ## a fall deeper than this is an edge, not a step
const GAP_MAX := 1.5          ## a floor that comes back within this is a hole in the walk, not its end
const SPACING := 0.5          ## along an island's edge
const DS := 0.15              ## the profile's step outward
const REACH := 2.2            ## how far out the profile goes
const CARRY := 0.6            ## a floor met over a step must carry on this far at its height (a wall's or a rail's top does not)
const WALKABLE := 0.74        ## a floor's normal.y (about 42 degrees: the player's floor_max_angle is 46)
const BIG_FLOOR := 20.0       ## a step over a mantle counts on a floor this big or more (a platform, a wall-walk), not on a prop's top
const MIN_AREA := 2.0         ## an island smaller than this is a crate's or a stone's top, not a floor
const SPAN_L := 5.0
const SPAN_W := 4.5
const SPAN_H := 0.8
const NOT_BUILT := ["Terrain", "FloraBody", "RockBody", "Rock", "Flora", "Trees", "Canopy", "RealmBounds"]      ## (RealmBounds: the world's invisible edge)

var main: Node
var t := 0
var out_path := "/tmp/structure_connect.tsv"
var near := Vector3(0, 0, -1)
var space: PhysicsDirectSpaceState3D
var n_rays := 0
var findings: Array = []      ## {kind, at, dy, gap, a, b, line}
var islands: Array = []       ## {at, area, col, found (its finding's index or -1)}
var _island := -1             ## the island whose edge is being walked
var n_spans := 0
var _map := RID()
var _goal := Vector3.ZERO
var dropped := {}             ## why unreachable built floors were set aside
var span_why := {}            ## why a reachable built floor was not taken as a span


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a.begins_with("--near="):
			var p := a.trim_prefix("--near=").split(":")
			near = Vector3(float(p[0]), float(p[1]), float(p[2]))
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)


func _frame_step(_d: float) -> void:
	t += 1
	if t > 60 * 500:
		print("STRUCTURE CONNECT FAIL the Realm or its navigation mesh never finished")
		get_tree().quit(1)
		return
	if not main.has_meta("realm_done") or t < 240 or not bool(RealmNav.info.get("ready", false)):
		return
	# the server answers path queries only once it has synced the map with the regions (a query before that gives empty paths)
	var map := (main as Node3D).get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_closest_point(map, RealmLayout.PLAYER_START) == Vector3.ZERO:
		return
	if not _probe_path(map):
		return
	set_process(false)
	get_tree().quit(run())


## One path across the start's own ground answers: the map is in use.
func _probe_path(map: RID) -> bool:
	var a := NavigationServer3D.map_get_closest_point(map, RealmLayout.PLAYER_START)
	var b := NavigationServer3D.map_get_closest_point(map, RealmLayout.PLAYER_START + Vector3(6.0, 0.0, 6.0))
	return NavigationServer3D.map_get_path(map, a, b, true).size() >= 2


func run() -> int:
	var t0 := Time.get_ticks_msec()
	space = (main as Node3D).get_world_3d().direct_space_state
	var n_edges := 0
	for r in main.find_children("NavRegion*", "NavigationRegion3D", true, false):
		n_edges += _region(r as NavigationRegion3D)
	_island = -1
	for pt: Dictionary in WorldLanes.portals:
		_door(pt)
	# set aside: islands joined by a narrow walk, and closed rooms (walled round most of their edge: an interior not built to enter)
	var keep: Array = []
	for fd: Dictionary in findings:
		var ii := int(fd.get("isl", -1))
		if ii >= 0:
			var il: Dictionary = islands[ii]
			if bool(il.joined):
				dropped["joined by a narrow walk"] = int(dropped.get("joined by a narrow walk", 0)) + 1
				continue
			if int(il.samples) > 0 and float(il.walls) / float(il.samples) >= 0.85:
				dropped["a closed room"] = int(dropped.get("a closed room", 0)) + 1
				continue
		keep.append(fd)
	findings = keep
	findings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a.dy)) + float(a.gap) > absf(float(b.dy)) + float(b.gap))
	var counts := {}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_line("kind\tx\ty\tz\tdy\tgap\tthis_side\tother_side")
	for fd: Dictionary in findings:
		print(fd.line)
		counts[fd.kind] = int(counts.get(fd.kind, 0)) + 1
		if f != null:
			var at: Vector3 = fd.at
			f.store_line("%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%s\t%s" % [fd.kind, at.x, at.y, at.z, fd.dy, fd.gap, fd.a, fd.b])
	var lone := 0
	for isl: Dictionary in islands:
		if int(isl.found) < 0:
			lone += 1
			if f != null:
				var ia: Vector3 = isl.at
				f.store_line("ISLAND\t%.2f\t%.2f\t%.2f\t0\t%.1f\t%s\t-" % [ia.x, ia.y, ia.z, float(isl.area), isl.col])
	if f != null:
		f.close()
	print("STRUCTURE CONNECT spans judged %d (not spans: %s); unreachable floors set aside: %s" % [n_spans, span_why, dropped])
	print("STRUCTURE CONNECT %d unreachable built floors (%d meet no walkable floor within %.1f m: tsv only), %d edges walked, %d doorways: %s (%d rays, %d ms) -> %s" % [
		islands.size(), lone, REACH, n_edges, WorldLanes.portals.size(), counts, n_rays, Time.get_ticks_msec() - t0, out_path])
	if findings.is_empty():
		print("STRUCTURE CONNECT PASS")
		return 0
	print("STRUCTURE CONNECT FAIL")
	return 1


## One tile of the mesh: its islands (polygons joined by shared edges), the unreachable built ones, and their edges walked.
func _region(reg: NavigationRegion3D) -> int:
	var nm := reg.navigation_mesh
	if nm == null:
		return 0
	var map := reg.get_navigation_map()
	var goal := NavigationServer3D.map_get_closest_point(map, RealmLayout.PLAYER_START)
	_map = map
	_goal = goal
	var xf := reg.global_transform
	var v := nm.vertices
	var np := nm.get_polygon_count()
	var root := PackedInt32Array()
	root.resize(np)
	for i in np:
		root[i] = i
	var count := {}
	var owner := {}
	for i in np:
		var poly := nm.get_polygon(i)
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if owner.has(key):
				var ra := _find(root, i)
				var rb := _find(root, int(owner[key]))
				if ra != rb:
					root[ra] = rb
			count[key] = int(count.get(key, 0)) + 1
			owner[key] = i
	var area := {}
	var pt := {}
	var cpts := {}                    # component -> the vertices of its polygons (a span's axis and ends)
	for i in np:
		var poly := nm.get_polygon(i)
		var c := _find(root, i)
		var ar := 0.0
		var p0 := xf * v[poly[0]]
		for k in range(1, poly.size() - 1):
			var p1 := xf * v[poly[k]]
			var p2 := xf * v[poly[k + 1]]
			ar += 0.5 * absf((p1.x - p0.x) * (p2.z - p0.z) - (p2.x - p0.x) * (p1.z - p0.z))
		area[c] = float(area.get(c, 0.0)) + ar
		if not cpts.has(c):
			cpts[c] = []                 # (an Array: a packed array taken out of a Dictionary is a copy)
		for idx in poly:
			(cpts[c] as Array).append(xf * v[idx])
		if not pt.has(c) or ar > float((pt[c] as Array)[1]):
			var cen := Vector3.ZERO
			for idx in poly:
				cen += xf * v[idx]
			pt[c] = [cen / float(poly.size()), ar]
	var cut := {}                     # component -> island index (the unreachable built floors)
	for c: int in area:
		if float(area[c]) < MIN_AREA:
			continue
		var at: Vector3 = (pt[c] as Array)[0]
		if near.z > 0.0 and Vector2(at.x, at.z).distance_to(Vector2(near.x, near.y)) > near.z:
			continue
		var fl := _floor(at.x, at.z, at.y + 0.6, at.y - 0.8)
		if fl.is_empty() or not _built(String(fl.col)):
			continue
		var path := NavigationServer3D.map_get_path(map, at, goal, true)
		if not path.is_empty() and path[path.size() - 1].distance_to(goal) < 2.0 and path[0].distance_to(at) < 2.0:
			continue
		# not a floor: no headroom over it (a room's ceiling under a hill), or a strip a wanderer cannot stand across (a wall's top)
		var up := PhysicsRayQueryParameters3D.create(Vector3(at.x, float(fl.y) + 0.1, at.z), Vector3(at.x, float(fl.y) + 1.8, at.z), Layers.WORLD)
		n_rays += 1
		if not space.intersect_ray(up).is_empty():
			dropped["no headroom"] = int(dropped.get("no headroom", 0)) + 1
			continue
		if _width(PackedVector3Array(cpts[c] as Array)) < 1.4:
			dropped["a strip under 1.4 m"] = int(dropped.get("a strip under 1.4 m", 0)) + 1
			continue
		cut[c] = islands.size()
		islands.append({"at": at, "area": area[c], "col": fl.col, "found": -1, "samples": 0, "walls": 0, "joined": false, "tries": 0})
	_spans(nm, xf, map, goal)
	var n_edges := 0
	for key: Vector2i in count:
		if int(count[key]) != 1:
			continue
		var cc := _find(root, int(owner[key]))
		if not cut.has(cc):
			continue
		_island = int(cut[cc])
		var pa := xf * v[key.x]
		var pb := xf * v[key.y]
		var ln := Vector2(pb.x - pa.x, pb.z - pa.z).length()
		if ln < 0.2:
			continue
		var poly2 := nm.get_polygon(int(owner[key]))
		var c := Vector3.ZERO
		for idx in poly2:
			c += xf * v[idx]
		c /= float(poly2.size())
		var along := Vector2(pb.x - pa.x, pb.z - pa.z) / ln
		var outw := Vector2(-along.y, along.x)
		var mid := (pa + pb) * 0.5
		if outw.dot(Vector2(mid.x - c.x, mid.z - c.z)) < 0.0:
			outw = -outw                 # outward: away from the polygon's middle
		n_edges += 1
		var n := maxi(1, int(ln / SPACING))
		for s in n:
			_profile(pa.lerp(pb, (float(s) + 0.5) / float(n)), outw)
	return n_edges


## The spans: the mesh's polygons that stand on a built floor, joined by shared edges into groups; a group long and narrow with its
## middle SPAN_H or more over the land is a deck (a bridge, a causeway, a walk). Each of its ends must share an edge with a
## polygon outside the group (the bank, a landing) when it looks out on a walkable floor; one that does not is a span joined at
## one end only (or at none).
func _spans(nm: NavigationMesh, xf: Transform3D, map: RID, goal: Vector3) -> void:
	var v := nm.vertices
	var np := nm.get_polygon_count()
	var built := PackedByteArray()
	built.resize(np)
	var cols := {}
	for i in np:
		var poly := nm.get_polygon(i)
		var cen := Vector3.ZERO
		for idx in poly:
			cen += xf * v[idx]
		cen /= float(poly.size())
		if near.z > 0.0 and Vector2(cen.x, cen.z).distance_to(Vector2(near.x, near.y)) > near.z + 20.0:
			continue
		var fl := _floor(cen.x, cen.z, cen.y + 0.6, cen.y - 0.8)
		if not fl.is_empty() and _built(String(fl.col)):
			built[i] = 1
			cols[i] = fl
	# edges -> the polygons on them
	var on_edge := {}
	for i in np:
		var poly := nm.get_polygon(i)
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not on_edge.has(key):
				on_edge[key] = []
			(on_edge[key] as Array).append(i)
	var root := PackedInt32Array()
	root.resize(np)
	for i in np:
		root[i] = i
	for key: Vector2i in on_edge:
		var ps: Array = on_edge[key]
		if ps.size() == 2 and built[ps[0]] == 1 and built[ps[1]] == 1:
			var ra := _find(root, int(ps[0]))
			var rb := _find(root, int(ps[1]))
			if ra != rb:
				root[ra] = rb
	var groups := {}
	for i in np:
		if built[i] == 1:
			var r := _find(root, i)
			if not groups.has(r):
				groups[r] = []
			(groups[r] as Array).append(i)
	for r: int in groups:
		var members: Array = groups[r]
		var pts := PackedVector3Array()
		for i: int in members:
			for idx in nm.get_polygon(i):
				pts.append(xf * v[idx])
		var m := Vector2.ZERO
		for q in pts:
			m += Vector2(q.x, q.z)
		m /= float(pts.size())
		var sxx := 0.0
		var szz := 0.0
		var sxz := 0.0
		for q in pts:
			sxx += (q.x - m.x) * (q.x - m.x)
			szz += (q.z - m.y) * (q.z - m.y)
			sxz += (q.x - m.x) * (q.z - m.y)
		var ang := 0.5 * atan2(2.0 * sxz, sxx - szz)
		var ax := Vector2(cos(ang), sin(ang))
		var across := Vector2(-ax.y, ax.x)
		var lo := INF
		var hi := -INF
		var wlo := INF
		var whi := -INF
		for q in pts:
			var u := (Vector2(q.x, q.z) - m).dot(ax)
			var w := (Vector2(q.x, q.z) - m).dot(across)
			lo = minf(lo, u)
			hi = maxf(hi, u)
			wlo = minf(wlo, w)
			whi = maxf(whi, w)
		if hi - lo < SPAN_L or whi - wlo > SPAN_W:
			span_why["shape"] = int(span_why.get("shape", 0)) + 1
			continue
		var deck := 0.0
		for q in pts:
			deck += q.y
		deck /= float(pts.size())
		var land := Footing.terrain_y(space, m.x, m.y, NAN)
		if is_nan(land) or deck - land < SPAN_H:
			span_why["low"] = int(span_why.get("low", 0)) + 1
			continue
		# only a walk the wanderer can get onto (a gate's arch, a statue's back, a cave's roof are tops, not walks)
		var c0 := NavigationServer3D.map_get_closest_point(map, Vector3(m.x, deck, m.y))
		var path := NavigationServer3D.map_get_path(map, c0, goal, true)
		if path.is_empty() or path[path.size() - 1].distance_to(goal) > 2.0:
			span_why["unreachable"] = int(span_why.get("unreachable", 0)) + 1
			continue
		n_spans += 1
		var inside := {}
		for i: int in members:
			inside[i] = true
		for end: Array in [[lo, -1.0], [hi, 1.0]]:
			var eu: float = end[0]
			var sgn: float = end[1]
			# joined: a polygon of the group within 1.2 m of this end shares an edge with one outside the group
			var joined := false
			var ey := deck
			for i: int in members:
				var poly := nm.get_polygon(i)
				var near_end := false
				for idx in poly:
					var q := xf * v[idx]
					if absf((Vector2(q.x, q.z) - m).dot(ax) - eu) < 1.2:
						near_end = true
						ey = q.y
				if not near_end:
					continue
				for k in poly.size():
					var a := poly[k]
					var b := poly[(k + 1) % poly.size()]
					for o: int in on_edge[Vector2i(mini(a, b), maxi(a, b))]:
						if not inside.has(o):
							joined = true
				if joined:
					break
			if joined:
				continue
			var e2 := m + ax * eu
			var b2 := m + ax * (eu + sgn * 1.8)
			var beyond := _floor(b2.x, b2.y, ey + 1.6, ey - DROP - 0.4)
			if beyond.is_empty() or (beyond.n as Vector3).y < WALKABLE or absf(float(beyond.y) - ey) > MANTLE + 0.4:
				continue                 # the end looks out over water or a drop: a jetty's end, a wall-walk's broken end
			var e3 := Vector3(e2.x, ey, e2.y)
			var dy := float(beyond.y) - ey
			var fl: Dictionary = cols[members[0]]
			var line := "END   (%.1f, %.1f, %.1f) a %.0f m span's end does not join the floor beyond it (%+.2f m, 1.8 m out)  %s  ->  %s" % [
				e3.x, e3.y, e3.z, hi - lo, dy, _short(String(fl.col)), _short(String(beyond.col))]
			findings.append({"kind": "END", "at": e3, "dy": dy, "gap": 1.8, "a": fl.col, "b": beyond.col, "line": line})


## The narrower extent of a set of points (across their main axis).
func _width(pts: PackedVector3Array) -> float:
	if pts.size() < 3:
		return 0.0
	var m := Vector2.ZERO
	for q in pts:
		m += Vector2(q.x, q.z)
	m /= float(pts.size())
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	for q in pts:
		sxx += (q.x - m.x) * (q.x - m.x)
		szz += (q.z - m.y) * (q.z - m.y)
		sxz += (q.x - m.x) * (q.z - m.y)
	var ang := 0.5 * atan2(2.0 * sxz, sxx - szz)
	var across := Vector2(-sin(ang), cos(ang))
	var lo := INF
	var hi := -INF
	for q in pts:
		var w := (Vector2(q.x, q.z) - m).dot(across)
		lo = minf(lo, w)
		hi = maxf(hi, w)
	return hi - lo


func _find(root: PackedInt32Array, a: int) -> int:
	while root[a] != a:
		a = root[a]
	return a


func _built(col: String) -> bool:
	var last := col.get_slice("/", col.get_slice_count("/") - 1)
	for k: String in NOT_BUILT:
		if last.begins_with(k) or col.contains("/" + k):
			return false
	return true


## The floor under (x, z) between y0 and y1: {y, n (normal), col (the collider's path), terrain}; empty when there is none.
func _floor(x: float, z: float, y0: float, y1: float) -> Dictionary:
	n_rays += 1
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y0, z), Vector3(x, y1, z), Layers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return {}
	var col := hit.collider as Node
	var path := String(main.get_path_to(col)) if col != null and main.is_ancestor_of(col) else (String(col.name) if col else "?")
	return {"y": (hit.position as Vector3).y, "n": hit.normal, "col": path, "terrain": col != null and String(col.name).begins_with("Terrain")}


## Look out from island-edge point p (on the mesh) along outw: the floor at every DS out to REACH, and its first break.
func _profile(p: Vector3, outw: Vector2) -> void:
	var here := _floor(p.x, p.z, p.y + 0.6, p.y - 0.8)
	if here.is_empty():
		return
	var y0: float = here.y
	var isl: Dictionary = islands[_island]
	isl.samples = int(isl.samples) + 1
	var prof: Array = []           # [dist, floor dict or {}]
	var d := DS
	while d <= REACH + 0.001:
		var fl := _floor(p.x + outw.x * d, p.z + outw.y * d, y0 + 1.7, y0 - DROP - 0.4)
		if not fl.is_empty() and (fl.n as Vector3).y < WALKABLE:
			fl = {"wall": true, "y": fl.y, "col": fl.col, "terrain": fl.terrain}
		prof.append([d, fl])
		d += DS
	var cur := y0
	for i in prof.size():
		var dd: float = prof[i][0]
		var fl: Dictionary = prof[i][1]
		if fl.is_empty() or fl.has("wall") or float(fl.y) < cur - DROP:
			if fl.has("wall") and float(fl.y) > cur + STEP:
				isl.walls = int(isl.walls) + 1
				return                     # a wall or a steep bank: the walk ends against it
			for j in range(i + 1, prof.size()):
				var dj: float = prof[j][0]
				if dj - dd > GAP_MAX:
					break
				var fj: Dictionary = prof[j][1]
				if not fj.is_empty() and not fj.has("wall") and absf(float(fj.y) - cur) <= STEP and _carries(prof, j, float(fj.y)):
					_add("GAP", p, outw, dd, float(fj.y) - cur, dj - dd, here, fj)
					return
			return
		var dy := float(fl.y) - cur
		if absf(dy) <= STEP:
			cur = float(fl.y)
			if i == prof.size() - 1 and not bool(isl.joined) and int(isl.tries) < 4:
				# the floor carries on unbroken past the mesh's edge (a stair or a walk too narrow for the mesh's 0.5 m agent):
				# joined if where it leads is on the walk the start reaches
				isl.tries = int(isl.tries) + 1
				var e := Vector3(p.x + outw.x * dd, cur, p.z + outw.y * dd)
				var on := NavigationServer3D.map_get_closest_point(_map, e)
				if on.distance_to(e) < 0.8:
					var path := NavigationServer3D.map_get_path(_map, on, _goal, true)
					if not path.is_empty() and path[path.size() - 1].distance_to(_goal) < 2.0:
						isl.joined = true
			continue
		if dy < -DROP or dy > DROP:
			return
		if not _carries(prof, i, float(fl.y)):
			return                         # a wall's or a rail's top
		if absf(dy) > MANTLE and float((islands[_island] as Dictionary).area) < BIG_FLOOR:
			return                         # a cart's bed, a stall's board, a mound's top: a small thing's top over a tall step is not a floor to join
		_add("STEP", p, outw, dd, dy, 0.0, here, fl)
		return


## Does the floor at profile index i (height y) carry on for CARRY m at that height?
func _carries(prof: Array, i: int, y: float) -> bool:
	var d0: float = prof[i][0]
	for j in range(i, prof.size()):
		var fj: Dictionary = prof[j][1]
		if fj.is_empty() or fj.has("wall") or absf(float(fj.y) - y) > 0.2:
			return false
		if float(prof[j][0]) - d0 >= CARRY - 0.001:
			return true
	return false


## A break round the current island's edge: the island keeps its smallest one (where it was meant to meet the walk).
func _add(kind: String, p: Vector3, outw: Vector2, d: float, dy: float, gap: float, here: Dictionary, there: Dictionary) -> void:
	var at := Vector3(p.x + outw.x * d, p.y, p.z + outw.y * d)
	var isl: Dictionary = islands[_island]
	var cost := absf(dy) + gap
	var fd := _finding(kind, at, dy, gap, here, there, isl)
	if int(isl.found) >= 0:
		var old: Dictionary = findings[int(isl.found)]
		if cost < absf(float(old.dy)) + float(old.gap):
			findings[int(isl.found)] = fd
		return
	isl.found = findings.size()
	findings.append(fd)


func _finding(kind: String, at: Vector3, dy: float, gap: float, here: Dictionary, there: Dictionary, isl: Dictionary) -> Dictionary:
	var what := ""
	if kind == "STEP":
		what = "%s %.2f m%s" % ["up" if dy > 0.0 else "down", absf(dy), " (over a mantle)" if dy > MANTLE else ""]
	else:
		what = "%.2f m across, floor %+.2f m beyond" % [gap, dy]
	var line := "%-5s (%.1f, %.1f, %.1f) %-36s  %s  ->  %s   [an unreachable floor of %.0f m2]" % [kind, at.x, at.y, at.z, what,
		_short(String(here.col)), _short(String(there.col)), float(isl.area)]
	return {"kind": kind, "at": at, "dy": dy, "gap": gap, "a": here.col, "b": there.col, "line": line, "isl": _island}


func _short(path: String) -> String:
	var parts := path.split("/")
	return "/".join(parts.slice(maxi(0, parts.size() - 3))) if parts.size() > 3 else path


## A doorway: the floor's profile from 1.6 m outside to 1.6 m inside, straight through its middle.
func _door(pt: Dictionary) -> void:
	var at: Vector3 = pt.at
	var outw: Vector3 = pt.out
	var prev := {}
	var d := -1.6
	var worst := 0.0
	var worst_at := at
	var a := {}
	var b := {}
	while d <= 1.6001:
		var q := at + outw * d
		var fl := _floor(q.x, q.z, at.y + 1.2, at.y - 1.5)
		if fl.is_empty() and not prev.is_empty():
			_add_door(pt, q, 0.0, "no floor %.1f m %s" % [absf(d), "outside" if d > 0.0 else "inside"], prev, {"col": "-"})
			return
		if not fl.is_empty() and not prev.is_empty():
			var dy := float(fl.y) - float(prev.y)
			if absf(dy) > absf(worst):
				worst = dy
				worst_at = q
				a = prev
				b = fl
		prev = fl
		d += 0.1
	if absf(worst) > STEP:
		_add_door(pt, worst_at, worst, "a %.2f m step at the threshold" % absf(worst), a, b)


func _add_door(pt: Dictionary, at: Vector3, dy: float, what: String, a: Dictionary, b: Dictionary) -> void:
	var line := "DOOR  %-24s (%.1f, %.1f, %.1f) %-36s  %s  ->  %s" % [String(pt.name), at.x, at.y, at.z, what, _short(String(a.get("col", "-"))),
		_short(String(b.get("col", "-")))]
	findings.append({"kind": "DOOR", "at": at, "dy": dy, "gap": 0.0, "a": a.get("col", "-"), "b": b.get("col", "-"), "line": line})
