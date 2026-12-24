extends RefCounted
## Way-posts at the ways' junctions (map audit, 18 Nov: some thirty junctions and not one sign on any). Where a way ends on
## another, or two ways' ends meet, a post (art/models/props/fingerpost.glb) stands beside the meeting, on its outside,
## clear of the ways, the places and the trees, with one arm (fingerpost_arm.glb) pointing down each way that leaves it.
## Built after the flora by RealmWayfinding.build; one merged mesh per material set per 96 m cell (a couple of draws in
## view), faded out past 150 m. The post itself is solid (a slim round one: a walk slides past it), its arms are not;
## each registers a small site so later builders keep off.
## (30 Nov, the world audit's MAP-3: the arms showed which ways leave, which the ways show anyway, and never where they go.)
## Each arm carries the name of where its way leads, cut into both faces of the board (Cinzel capitals, lit only by the night's
## own light, drawn within NAME_VIS m), and the post reads in full with E (signpost_read.gd): each way's next place, the wind
## it lies in and the paces to it, and the place at the way's end when that is another. "Where it leads" is a place the way runs
## well inside, or the one it ends at (_places); no two arms of a post say the same (_name_arms).
## No class_name: preload by path.

const PropModels := preload("res://core/world/realm/prop_models.gd")
const Reader := preload("res://core/world/realm/signpost_read.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")

const CELL := 96.0
const MERGE_R := 9.0                    ## junctions closer than this share one post
const MEET := 2.2                       ## a way's end within this of another way's line meets it
const AHEAD := 12.0                     ## an arm points at the way this far on from the junction
const ARM_Y := [2.25, 1.95, 1.67, 1.39]
const SAME_DIR := 0.9                   ## two leaving directions closer than this (cos) are one arm
const NAME_STEP := 8.0                  ## a way is read for its places every this many metres
const INSIDE_W := 0.6                   ## a way is in a place where the place's weight is this at least ...
const INSIDE_M := 16.0                  ## ... for this many metres on end (one that clips a corner does not lead there)
const TOWNS := ["weirford", "hearth", "saltmarket", "lastlight"]      ## what the Pilgrims' Road is signed by
## What stands at a way's [first, last] point where that is not the country round it ("" = the region there)
const WAY_ENDS := {
	"road": ["The Last Milestone", ""], "west_way": ["", "Thorn Henge"], "fen_descent": ["", "The Sinking Ground"],
	"rift_rim": ["", "The Ashen Rift"], "bell_track": ["", "The Ashen Rift"], "north_lane": ["", "The Meadow Fire"],
	"meadow_way": ["The Meadow Fire", "The Watchers' Spire"], "charcoal_way": ["The Watchers' Spire", "The Charcoal Hollow"],
}
const NAME_VIS := 22.0                  ## the carved names are drawn within this (m)
const NAME_FONT := "res://ui/fonts/Cinzel.ttf"
const BOARD := Vector3(0.5, 0.0, 0.0235)  ## the arm's board (fingerpost_arm.glb: x 0.07..0.93, y +-0.085, z +-0.022): its middle, a face
const BOARD_LEN := 0.76                 ## room for a name along it (m)
const BOARD_H := 0.09                   ## a name's cap height at most (m)
const WINDS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

static var posts: Array[Vector3] = []   ## last build (tests, stills)


## Every junction of the ways: [xz, Array[Vector2] directions it can be left by, the way each one is: [its points, the point it is
## left from, that point's segment, forward, its id]].
static func junctions() -> Array:
	var juncs: Array = []
	var paths: Array = RealmLayout.PATHS
	for i in paths.size():
		var pa: Array = (paths[i] as Dictionary).pts
		if pa.size() < 2:
			continue
		for end: int in [0, pa.size() - 1]:
			var q: Vector2 = pa[end]
			var dirs: Array[Vector2] = []
			var ways: Array = []
			var into := _toward(pa, end == 0, q)
			if into != Vector2.ZERO:
				dirs.append(into)
				ways.append([pa, q, 0 if end == 0 else pa.size() - 2, end == 0, String(paths[i].id)])
			for j in paths.size():
				if j == i:
					continue
				var pb: Array = (paths[j] as Dictionary).pts
				if _dist(pb, q) > MEET:
					continue
				var cl := _closest(pb, q)
				for fwd: bool in [true, false]:
					var d := _along(pb, q, fwd)
					if d != Vector2.ZERO and _add_dir(dirs, d):
						ways.append([pb, cl[1], cl[0], fwd, String(paths[j].id)])
			if dirs.size() < 2:
				continue
			var merged := false
			for jn: Array in juncs:
				if (jn[0] as Vector2).distance_to(q) < MERGE_R:
					for di in dirs.size():
						if _add_dir(jn[1], dirs[di]):
							(jn[2] as Array).append(ways[di])
					merged = true
					break
			if not merged:
				juncs.append([q, dirs, ways])
	return juncs


static func build(holder: Node3D, space: PhysicsDirectSpaceState3D) -> int:
	posts.clear()
	var meshes: Array = []               # [post foot, glb, transform]: joined once the ground is settled (_commit)
	var n := 0
	var font := load(NAME_FONT) as Font
	var named := 0
	for jn: Array in junctions():
		var q: Vector2 = jn[0]
		var dirs: Array = jn[1]
		var ways: Array = jn[2]
		var at := _spot(space, q, dirs)
		if at == Vector3.INF:
			PlacementLog.skip("signposts", "junction_%d_%d" % [roundi(q.x), roundi(q.y)], Vector3(q.x, 0.0, q.y), "no clear spot")
			continue
		var names := _name_arms(q, ways)
		var post := Node3D.new()               # what stands by itself on this post: it goes down with the ground (TerrainStamp.FOLLOW)
		post.name = "Post_%d" % n
		post.position = at
		holder.add_child(post)
		post.add_to_group(TerrainStamp.FOLLOW)
		var body := StaticBody3D.new()
		body.name = "PostBody"
		body.collision_layer = Layers.PROPS
		body.collision_mask = 0
		var stem := CylinderShape3D.new()
		stem.radius = 0.12
		stem.height = 2.4
		var cs := CollisionShape3D.new()
		cs.shape = stem
		cs.position.y = 1.2
		body.add_child(cs)
		post.add_child(body)
		var yaw := float(absi(hash(Vector2i(roundi(at.x), roundi(at.z)))) % 628) / 100.0
		meshes.append([at, "fingerpost.glb", Transform3D(Basis(Vector3.UP, yaw), at)])
		var k := 0
		var lines := PackedStringArray()
		for di in dirs.size():
			if k >= ARM_Y.size():
				break
			var d: Vector2 = dirs[di]
			var aim := (q + d * AHEAD) - Vector2(at.x, at.z)
			if aim.length() < 0.5:
				continue
			aim = aim.normalized()
			var arm := Transform3D(Basis(Vector3.UP, atan2(-aim.y, aim.x)), at + Vector3.UP * float(ARM_Y[k]))
			meshes.append([at, "fingerpost_arm.glb", arm])
			k += 1
			var dest: Array = names[di]
			if dest.is_empty():
				continue
			_carve(post, font, _short(String(dest[0])), arm)
			named += 1
			# (a pace about three quarters of a metre, as the waystones count)
			var line := "%s, %s, about %d paces" % [_short(String(dest[0])), _wind((dest[2] as Vector2) - q), int(snappedf(maxf(float(dest[1]) * 1.3, 10.0), 10.0))]
			var way: Array = ways[di]
			var on := way_end(String(way[4]), way[0], bool(way[3]))
			if on != "" and on != String(dest[0]):
				line += "; the way runs on to %s" % (("the " + _short(on)) if on.begins_with("The ") else on)
			lines.append(line)
		if not lines.is_empty():
			var rd: Node3D = Reader.new()
			rd.name = "SignpostRead_%d" % n
			rd.set("lines", lines)
			post.add_child(rd)
			rd.global_position = at + Vector3.UP * 1.0
		WorldLanes.register_site("signpost_%d" % n, Rect2(at.x - 0.6, at.z - 0.6, 1.2, 1.2), at.y, at.y)
		posts.append(at)
		n += 1
	TerrainStamp.after_settle.append(_commit.bind(holder, meshes))
	print("SIGNPOSTS %d posts, %d arms named" % [n, named])
	return n


## The posts' meshes, one per cell and set, each post lowered by what the ground under it was settled by.
static func _commit(holder: Node3D, meshes: Array) -> void:
	var kits := {}                       # cell -> PropModels
	for m: Array in meshes:
		var at: Vector3 = m[0]
		var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		if not kits.has(key):
			kits[key] = PropModels.new()
		var xf: Transform3D = m[2]
		xf.origin.y += TerrainStamp.settle_delta_at(at.x, at.z)
		(kits[key] as PropModels).add(String(m[1]), xf)
	for key: Vector2i in kits:
		for mi: MeshInstance3D in (kits[key] as PropModels).commit(holder, "Signposts_%d_%d" % [key.x, key.y], false):
			mi.visibility_range_end = 150.0
			mi.visibility_range_end_margin = 15.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## What the way `id` (its points `pts`) comes to at its last point (`last`) or its first: WAY_ENDS' name, else the region there ("" in
## open country). The waystones and the broken signposts read it too (realm_waymarks.gd).
static func way_end(id: String, pts: Array, last: bool) -> String:
	var own := String((WAY_ENDS.get(id, ["", ""]) as Array)[1 if last else 0])
	if own != "":
		return own
	var p: Vector2 = pts[pts.size() - 1] if last else pts[0]
	return String(RealmLayout.region_at(p.x, p.y).get("name", ""))


## The places the way `way` leads to from the junction `q`, nearest first: [name, metres along the way to where it begins, that
## point]. A region counts when the way is well inside it for a stretch and it is not the junction's own; the Pilgrims' Road is
## signed by its towns, and "the road" is a place only for a way that ends on it. Last comes what the way ends at, the junction's
## own country too: the last turning before a place names it.
static func _places(q: Vector2, way: Array) -> Array:
	var pts: Array = way[0]
	var line: Array[Vector2] = [way[1] as Vector2]
	if bool(way[3]):
		for i in range(int(way[2]) + 1, pts.size()):
			line.append(pts[i] as Vector2)
	else:
		for i in range(int(way[2]), -1, -1):
			line.append(pts[i] as Vector2)
	var here := String(RealmLayout.region_at(q.x, q.y).get("id", ""))
	var on_road := String(way[4]) == "road"
	var out: Array = []
	var run := []                       # the region the way is in now: [name, s where it began, that point, s last seen]
	var s := 0.0
	for i in line.size() - 1:
		var seg := line[i].distance_to(line[i + 1])
		var t := 0.0
		while t < seg:
			var c := line[i].lerp(line[i + 1], t / maxf(seg, 0.001))
			var r: Dictionary = RealmLayout.region_at(c.x, c.y)
			var id := String(r.get("id", ""))
			var nm := String(r.get("name", ""))
			if id == "" or id == here or id == "road" or (on_road and not id in TOWNS) or RealmLayout.place_weight(r, c.x, c.y) < INSIDE_W:
				nm = ""
			if not run.is_empty() and nm != String(run[0]):
				_end_run(out, run)
				run = []
			if nm != "":
				if run.is_empty():
					run = [nm, s + t, c, s + t]
				run[3] = s + t
			t += NAME_STEP
		s += seg
	if not run.is_empty():
		_end_run(out, run)
	var last := way_end(String(way[4]), pts, bool(way[3]))
	if last != "" and out.all(func(e: Array) -> bool: return e[0] != last):
		out.append([last, s, line[line.size() - 1]])
	return out


static func _end_run(out: Array, run: Array) -> void:
	if float(run[3]) - float(run[1]) >= INSIDE_M and out.all(func(e: Array) -> bool: return e[0] != run[0]):
		out.append([run[0], run[1], run[2]])


## Each way's place for its arm (one of _places, or [] for none): the nearest first, and a name once a post. A second way to the same
## country is signed by what lies past it.
static func _name_arms(q: Vector2, ways: Array) -> Array:
	var lists: Array = ways.map(func(w: Array) -> Array: return _places(q, w))
	var out: Array = ways.map(func(_w: Array) -> Array: return [])
	var used := {}
	for _n in ways.size():
		var bi := -1
		var best: Array = []
		for i in ways.size():
			if not (out[i] as Array).is_empty():
				continue
			for e: Array in lists[i]:
				if not used.has(e[0]):
					if best.is_empty() or float(e[1]) < float(best[1]):
						best = e
						bi = i
					break
		if bi < 0:
			break
		out[bi] = best
		used[best[0]] = true
	return out


static func _short(nm: String) -> String:
	return nm.substr(4) if nm.begins_with("The ") else nm


static func _wind(d: Vector2) -> String:
	return WINDS[int(roundf(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0) / 45.0)) % 8]      # 0 north (-z), 90 east (+x)


## The name cut into both faces of an arm (world transform `arm`: its +x along the board, out from the post). Lit by the night's
## light (shaded): pale letters with a dark cut round them, nothing that glows on its own.
static func _carve(holder: Node3D, font: Font, nm: String, arm: Transform3D) -> void:
	var txt := nm.to_upper()
	var px := BOARD_H / (44.0 * 0.7)                  # (a capital stands about 0.7 of the em)
	if font != null:
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		px = minf(px, BOARD_LEN / maxf(w, 1.0))
	for side: float in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.name = "SignName"
		lb.text = txt
		if font != null:
			lb.font = font
		lb.font_size = 44
		lb.pixel_size = px
		lb.outline_size = 6
		lb.modulate = Color(0.86, 0.8, 0.66)
		lb.outline_modulate = Color(0.06, 0.04, 0.03, 0.9)
		lb.shaded = true
		lb.double_sided = false
		lb.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lb.visibility_range_end = NAME_VIS
		lb.visibility_range_end_margin = 4.0
		lb.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		holder.add_child(lb)
		# the front face reads out along the arm; the back one is turned about the board's own up so it reads from behind
		var b := arm.basis if side > 0.0 else arm.basis * Basis(Vector3.UP, PI)
		lb.global_transform = Transform3D(b, arm * Vector3(BOARD.x, BOARD.y, BOARD.z * side))


## Where the post stands: on a ring round the junction just past the ways' edges, on dry open ground off every way, place
## and tree, preferring the outside of the meeting (away from the ways that leave it). INF if nowhere fits. The wider rings are for the
## Pilgrims' Road: its half width alone is 2.2 m, and nothing within 3.9 m of its middle stands clear of it.
static func _spot(space: PhysicsDirectSpaceState3D, q: Vector2, dirs: Array) -> Vector3:
	var mean := Vector2.ZERO
	for d: Vector2 in dirs:
		mean += d
	for rings: Array in [[2.6, 3.2, 3.9], [4.2, 4.9, 5.6], [6.4, 7.3, 8.2]]:      # (the last for a crossroads in a town's own yard: Saltmarket's had no post)
		var best := Vector3.INF
		var best_s := -INF
		for r: float in rings:
			for k in 16:
				var a := TAU * float(k) / 16.0
				var c := q + Vector2(cos(a), sin(a)) * r
				var pd := RealmLayout.path_dist(c)
				if pd < 1.9 or Land.in_water(c.x, c.y) or not WorldLanes.site_at(c, 0.7).is_empty() or RealmMarch.barrier_dist(c) < 3.0:
					continue
				if _near_tree(c):
					continue
				var y := RealmLayout.ground(space, c.x, c.y)
				if absf(y - Land.height_at(c.x, c.y)) > 0.35:
					continue                                      # something built stands there
				var s := minf(pd, 3.5) - 0.4 * r - 0.8 * (Vector2(cos(a), sin(a)).dot(mean.normalized()) if mean.length() > 0.01 else 0.0)
				if s > best_s:
					best_s = s
					best = Vector3(c.x, y - 0.04, c.y)
		if best != Vector3.INF:
			return best
	return Vector3.INF


static func _near_tree(c: Vector2) -> bool:
	for t: Array in Flora.trees:
		var p: Vector3 = t[0]
		if Vector2(p.x, p.z).distance_to(c) < float(t[2]) + 0.9:
			return true
	return false


## The direction a way leaves its end `q` by: toward its own polyline AHEAD m on (ZERO for a way too short).
static func _toward(pts: Array, from_start: bool, q: Vector2) -> Vector2:
	var p := _walk(pts, 0 if from_start else pts.size() - 1, 1 if from_start else -1, AHEAD)
	return (p - q).normalized() if p.distance_to(q) > 3.0 else Vector2.ZERO


## [segment index, point] of way `pts` nearest `q`.
static func _closest(pts: Array, q: Vector2) -> Array:
	var best := INF
	var bi := 0
	var bp := q
	for i in pts.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])
		if c.distance_to(q) < best:
			best = c.distance_to(q)
			bi = i
			bp = c
	return [bi, bp]


## The direction way `pts` leaves the point nearest `q` by, forward or back along it (ZERO when it ends within 4 m).
static func _along(pts: Array, q: Vector2, fwd: bool) -> Vector2:
	var cl := _closest(pts, q)
	var bi: int = cl[0]
	var bp: Vector2 = cl[1]
	var room := 0.0
	var k := bi + 1 if fwd else bi
	var prev := bp
	var step := 1 if fwd else -1
	while k >= 0 and k < pts.size() and room < AHEAD:
		var nx: Vector2 = pts[k]
		var seg := prev.distance_to(nx)
		if room + seg >= AHEAD:
			prev = prev.lerp(nx, (AHEAD - room) / maxf(seg, 0.001))
			room = AHEAD
			break
		room += seg
		prev = nx
		k += step
	if room < 4.0:
		return Vector2.ZERO
	return (prev - q).normalized()


static func _walk(pts: Array, i0: int, step: int, dist: float) -> Vector2:
	var room := 0.0
	var prev: Vector2 = pts[i0]
	var k := i0 + step
	while k >= 0 and k < pts.size():
		var nx: Vector2 = pts[k]
		var seg := prev.distance_to(nx)
		if room + seg >= dist:
			return prev.lerp(nx, (dist - room) / maxf(seg, 0.001))
		room += seg
		prev = nx
		k += step
	return prev


static func _dist(pts: Array, q: Vector2) -> float:
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1]).distance_to(q))
	return best


## Adds `d` unless an arm already points that way; true when added.
static func _add_dir(dirs: Array, d: Vector2) -> bool:
	for e: Vector2 in dirs:
		if e.dot(d) > SAME_DIR:
			return false
	dirs.append(d)
	return true
