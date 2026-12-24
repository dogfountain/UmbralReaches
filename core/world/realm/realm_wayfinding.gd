extends RefCounted
## r30 world-builder pass (its critique doc is gone), run from RealmAssets.build after the
## stamp, the flora and the summit dress:
##   lanterns()   waystone lanterns (Blender: props_w2/way_lanterns.glb) along the lantern roads (LANTERN_PATHS: the old valley's
##                spokes, the tracks to the Far Reaches' places and the story's road to the Ossuary): warm, small, unshadowed
##   cold_glows() a pale coal glint over every unlit brazier (core/world/realm/unkindled_glow.gd)
##   edges()      the world's edges: a band of RockKit cliffs just inside BOUNDS on the open south,
##                west and east sides, so the invisible wall (RealmLand._bounds) stands behind real
##                rock instead of on flat ground; and a rockfall across the Pilgrims' Road at each of its
##                ends (x -549 and 549: it ran on into the wall)
##   climb_tower() a ruined watchtower by the green: a jump-and-grab climb to a vista (zz/world_r30_test)
##   beacon()     landmark markers for the compass and map, each with a faint far glow on the place
##                itself (the henge here, the summit from SummitDress): core/world/realm/landmark_beacon.gd

const RockKit := preload("res://core/world/realm/rock_kit.gd")
const Glow := preload("res://core/world/realm/unkindled_glow.gd")
const Beacon := preload("res://core/world/realm/landmark_beacon.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Starlit := preload("res://core/world/realm/rift/starlit_stone.gd")
const Footing := preload("res://core/world/footing.gd")
const PropModels := preload("res://core/world/realm/prop_models.gd")
const Signposts := preload("res://core/world/realm/signposts.gd")
const W2Models := preload("res://core/world/props_w2/w2_models.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const NodeHooks := preload("res://core/util/node_hooks.gd")
const LANTERN_GLB := "way_lanterns.glb"
const LANTERN_CELL := 96.0              ## metres: one MultiMesh per variant per cell (culled and faded by cell)
const LANTERN_NEAR := 70.0              ## the full model to here, its 40% copy (glass and flame still lit) to LANTERN_FAR
const LANTERN_FAR := 420.0
const KERB_FROM_Z := 147.5               ## where the Brine Road's kerbs begin (realm_pois_east_works.gd build)
const SIGN_KEEP := 3.0                   ## a lantern keeps this far off a fingerpost: its arms are a metre long
const LANTERN_FLAME := {"LanternB": Vector3(0.09, 2.05, 0.23)}   ## B's shaft leans, its flame 0.25 m off the plinth's axis (way_lanterns.py)

## (30 Nov, MAP-25) necropolis_way, the story's road from Hearthward to the Waiting Field and the Ossuary, had none: the best-lit
## road was fen_descent, which led to the Ossuary's old fen door. The descent keeps its lanterns: it ends at the fen's fire, by the
## Sinking Ground and the foot of the Lay Brothers' Stair (realm_discovery.gd, core/life/secrets/site_fen.gd).
const LANTERN_PATHS := [
	"west_way", "east_way", "fen_descent", "oss_lane", "necropolis_way",      # (oss_lane is the Ossuary's: a lantern at the Pilgrims' Landing)
	"west_track", "weir_track", "spire_track", "anchor_track", "salt_track", "downs_track",
]
const LANTERN_STEP := 26.0              ## metres between lanterns along a path (Luke, 9 Nov: 18 m on nine roads put
                                        ## a light and a solid plinth every few strides; 26 m on every lantern road)
const EDGE_STEP := 10.0                 ## cliff spacing along an edge
const EDGE_INSET := 1.4                 ## cliff centre this far inside BOUNDS (their backs touch the wall)
const CLIFF_SIZES := [Vector3(12.0, 8.5, 4.5), Vector3(11.0, 6.5, 4.5)]
const BOULDER := Vector3(2.4, 1.6, 2.0)
const CLIFF_THIN := Vector3(12.0, 7.5, 2.4)  ## the face that closes a stretch a site or a way kept the full slab from (_close_edge)


static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	if root.get_node_or_null("RealmWayfinding") != null:
		return
	var holder := Node3D.new()
	holder.name = "RealmWayfinding"
	root.add_child(holder)
	var space := holder.get_world_3d().direct_space_state
	var h0 := OS.get_static_memory_usage() >> 20
	var ns := Signposts.build(holder, space)          # (before the lanterns: they keep off a post, and a post cannot see them)
	var nl := lanterns(holder, space)
	var t1 := Time.get_ticks_msec()
	var h1 := OS.get_static_memory_usage() >> 20
	var ne := edges(holder, space)
	var t2 := Time.get_ticks_msec()
	var h2 := OS.get_static_memory_usage() >> 20
	var ng := cold_glows(root)
	var tower := climb_tower(holder, space)
	# the henge reads as "the boss is here" from west_way and the glade: an ember shaft over its hill
	beacon(holder, ThornHenge.C, "thornwarden", Color(1.0, 0.52, 0.46), 46.0, 0.42, 9.0, false, 260.0)
	# r31: the places worth leaving the road for (ground reserved by RealmBosses before the flora)
	var pois := load("res://core/world/realm/realm_pois.gd") as GDScript
	if pois and pois.can_instantiate():
		pois.call("build", root)
	# (the heap by part: this module was +337 MB in the build's step lines and nothing said which part)
	print("REALM wayfinding heap: %d MB at its start, %d after the lanterns, %d after the edge rocks, %d at its end (the glows, way-posts, tower and the places)" % [
		h0, h1, h2, OS.get_static_memory_usage() >> 20])
	print("REALM wayfinding: %d lanterns (%d ms), %d edge rocks (%d ms), %d cold glows, %d way-posts, watchtower at %s (%d ms total)" % [nl, t1 - t0, ne, t2 - t1, ng, ns, tower, Time.get_ticks_msec() - t0])


# --- lanterns ----------------------------------------------------------------------------------

## The lanterns are the Blender family art/models/props_w2/way_lanterns.glb (tools/blender/props_w2/way_lanterns.py: weathered,
## leaning, broken-glassed, hooded), picked per spot by a hash; drawn as one MultiMesh per variant, level of detail and 96 m
## cell (a lantern costs no node of its own), their glass and flames lit (w2_glass / w2_glow), one collision body for them all.
static func lanterns(holder: Node3D, space: PhysicsDirectSpaceState3D) -> int:
	var spots: Array[Vector3] = []
	var side := 1.0
	for path: Dictionary in RealmLayout.PATHS:
		if not String(path.id) in LANTERN_PATHS:
			continue
		var pts: Array = path.pts
		var w := float(path.w)
		var walked := 0.0
		var next := LANTERN_STEP * 0.5
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg := a.distance_to(b)
			var t := (b - a) / maxf(seg, 0.001)
			var n := Vector2(-t.y, t.x)
			while next <= walked + seg:
				var c := a + t * (next - walked)
				next += LANTERN_STEP
				var placed := false
				# (the Brine Road's kerbs run 2.45 m from its middle: a lantern stands beyond them, not in them)
				var kerbed := String(path.id) == "salt_track" and c.y > KERB_FROM_Z and c.y < Pilot.ROAD_Z1 + 1.5 \
						or String(path.id) == "necropolis_way" and c.y > 112.0 and c.y < 148.0      # (and the Waiting Field's, 2.75 m from its way's: doubled_realm_places.gd)
				for flip: float in [side, -side]:
					for extra: float in ([2.2, 3.4] if kerbed else [1.1, 2.2, 3.4]):
						var q := c + n * flip * (w + extra)
						if _lantern_ok(holder, q):
							var g := RealmLayout.ground(space, q.x, q.y)
							spots.append(Vector3(q.x, g, q.y))
							placed = true
							break
					if placed:
						break
				side = -side
			walked += seg
	var host := Node3D.new()
	host.name = "WayLanterns"
	holder.add_child(host)
	var body := StaticBody3D.new()
	body.name = "WayLanternBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	host.add_child(body)
	var cells := {}                         # [variant, cell] -> Array[Transform3D]
	for p in spots:
		var v := _lantern_variant(p)
		var xf := _lantern(holder, body, p, v)
		var key := [v, Vector2i(floori(p.x / LANTERN_CELL), floori(p.z / LANTERN_CELL))]
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(xf)
	var parts := W2Models.parts(LANTERN_GLB, true)
	for key: Array in cells:
		var xfs: Array = cells[key]
		var cen := Vector3.ZERO
		for t: Transform3D in xfs:
			cen += t.origin
		cen /= float(xfs.size())
		for part: Dictionary in parts:
			var nm := String(part.name)
			if not nm.begins_with(String(key[0])):
				continue
			var lod := 1 if nm.contains("_LOD") else 0
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part.mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				var t: Transform3D = xfs[i]
				mm.set_instance_transform(i, Transform3D(t.basis, t.origin - cen) * (part.xf as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mmi.name = "%s_%d_%d%s" % [key[0], (key[1] as Vector2i).x, (key[1] as Vector2i).y, "_far" if lod == 1 else ""]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_begin = 0.0 if lod == 0 else LANTERN_NEAR * 0.92
			mmi.visibility_range_begin_margin = 0.0 if lod == 0 else LANTERN_NEAR * 0.08
			mmi.visibility_range_end = LANTERN_NEAR if lod == 0 else LANTERN_FAR
			mmi.visibility_range_end_margin = LANTERN_NEAR * 0.08 if lod == 0 else 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			host.add_child(mmi)
			mmi.global_position = cen
	return spots.size()


## Which of the family stands at `p`: A weathered (most), B leaning, C broken glass, D hooded (a hash of the spot).
static func _lantern_variant(p: Vector3) -> String:
	var h := fposmod(sin(p.x * 12.9898 + p.z * 78.233) * 43758.5453, 1.0)
	if h < 0.46:
		return "LanternA"
	if h < 0.64:
		return "LanternB"
	if h < 0.8:
		return "LanternC"
	return "LanternD"


static func _lantern_ok(holder: Node3D, q: Vector2) -> bool:
	if RealmLayout.path_dist(q) < 0.6:
		return false
	if not WorldLanes.site_at(q, 0.8).is_empty():
		return false
	for sp in Signposts.posts:
		if Vector2(sp.x, sp.z).distance_to(q) < SIGN_KEEP:
			return false
	# not beside a fire or another lamp that already lights this stretch
	for l in holder.get_tree().get_nodes_in_group(Groups.BRAZIER):
		if Vector2((l as Node3D).global_position.x, (l as Node3D).global_position.z).distance_to(q) < 9.0:
			return false
	return true


## One lantern's place: its turn, its collision (the plinth and the shaft, solid) and its light. Returns its transform.
static func _lantern(holder: Node3D, body: StaticBody3D, p: Vector3, variant: String) -> Transform3D:
	var yaw := fposmod(p.x * 1.7 + p.z * 0.9, 0.6) - 0.3     # deterministic, per spot
	var b := Basis(Vector3.UP, yaw)
	for box: Array in [[Vector3(0.0, 0.05, 0.0), Vector3(0.66, 0.8, 0.66)], [Vector3(0.0, 1.2, 0.0), Vector3(0.36, 1.4, 0.36)]]:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = box[1]
		cs.shape = bx
		cs.transform = Transform3D(b, p + (box[0] as Vector3))
		body.add_child(cs)
	var l := OmniLight3D.new()
	l.name = "WayLamp"
	l.light_color = Color(1.0, 0.6, 0.3)
	l.light_energy = 0.5                        # a coal in a stone: a mark on the road, never read as a fire
	l.omni_range = 5.0
	l.shadow_enabled = false
	l.set_meta(&"light_class", "fill")
	l.set_meta(&"base", {"e": 0.5, "r": 5.0, "a": 1.0})
	holder.add_child(l)
	l.global_position = p + b * (LANTERN_FLAME.get(variant, Vector3.UP * 2.05) as Vector3)
	LightPolicy.apply_fade(l)
	l.light_volumetric_fog_energy = 0.0           # a mark on the road: it throws no shaft into the fog
	LightPolicy.apply_illumination(l)
	l.shadow_enabled = false
	return Transform3D(b, p)


# --- unlit braziers ----------------------------------------------------------------------------

static func cold_glows(root: Node) -> int:
	var n := 0
	for b in root.get_tree().get_nodes_in_group(Groups.BRAZIER):
		if _glow_on(b as Node):
			n += 1
	# the Ossuary's fire and the summit fire come later: one watch per night, ended with it (NodeHooks: it outlived the night as
	# a static node_added hook; perf audit PERF-8)
	if root.is_inside_tree() and not root.has_meta(&"wayfinding_watch"):
		root.set_meta(&"wayfinding_watch", true)
		NodeHooks.watch(root, Brazier, _on_node_added)
	return n


static func _on_node_added(node: Node) -> void:
	if node is Brazier:
		_glow_later.call_deferred(weakref(node))


static func _glow_later(ref: WeakRef) -> void:
	var node := ref.get_ref() as Node
	if node != null and node.is_inside_tree():
		_glow_on(node)


static func _glow_on(b: Node) -> bool:
	if b == null or not (b is Brazier) or b.get_node_or_null("UnkindledGlow") != null:
		return false
	var g: Node3D = Glow.new()
	g.name = "UnkindledGlow"
	b.add_child(g)
	return true


# --- the world's edges -------------------------------------------------------------------------

## The rise of the ground under a face's foot (half-width `hw` along the edge, 3 m deep).
static func _foot_span(space: PhysicsDirectSpaceState3D, c: Vector2, along: Vector2, inward: Vector2, hw: float) -> float:
	var lo := INF
	var hi := -INF
	for u: float in [-hw, 0.0, hw]:
		for v: float in [0.0, 3.0]:
			var gs := RealmLayout.ground(space, c.x + along.x * u + inward.x * v, c.y + along.y * u + inward.y * v)
			lo = minf(lo, gs)
			hi = maxf(hi, gs)
	return hi - lo


static func edges(holder: Node3D, space: PhysicsDirectSpaceState3D) -> int:
	var host := Node3D.new()
	host.name = "EdgeRocks"
	holder.add_child(host)
	var bd := RealmLayout.BOUNDS
	var count := 0
	# [start, end, inward normal, style]
	var runs := [
		[Vector2(bd.position.x, bd.end.y), Vector2(bd.end.x, bd.end.y), Vector2(0, -1), "granite"],          # south: the Reedmere, Fallowmere, the Long Arches, the Southwood, the Cairns
		[Vector2(bd.position.x, bd.position.y + 40.0), Vector2(bd.position.x, bd.end.y), Vector2(1, 0), "mossy"],   # west: the Greyfell, the Lanternwood, the Kings' Barrows, the Reedmere
		[Vector2(bd.end.x, bd.position.y + 40.0), Vector2(bd.end.x, bd.end.y), Vector2(-1, 0), "mossy"],       # east: Lastlight, the Bellfall, the Drowned Nave, the Cairns
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 30330
	for run: Array in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var inward: Vector2 = run[2]
		var style: String = run[3]
		var cover: Array[Vector2] = []                    # the stretches of the edge the faces stand on, in metres from its first corner
		var n := ceili(a.distance_to(b) / EDGE_STEP)
		for i in n + 1:
			var c := a.lerp(b, float(i) / float(n)) + inward * EDGE_INSET
			c += (b - a).normalized() * rng.randf_range(-1.5, 1.5)
			var g := RealmLayout.ground(space, c.x, c.y)
			var gin := RealmLayout.ground(space, c.x + inward.x * 12.0, c.y + inward.y * 12.0)
			if g - gin > 6.0:
				continue                                  # the land already rises here (the Crowns' foot)
			var along := (b - a).normalized()
			var clash := false
			for u: float in [-7.5, -5.0, -2.5, 0.0, 2.5, 5.0, 7.5]:
				for v: float in [-1.0, 1.5, 3.0]:
					var sp := c + along * u + inward * v
					if not WorldLanes.site_at(sp, 0.8).is_empty() or RealmLayout.path_dist(sp) < 1.5:
						clash = true                   # the whole face, not just its centre: no rock in a site, none across a way
						# (map audit: a cliff face stood across the road's west end at (-364.5, 48))
			if clash:
				continue
			# a face is a fixed slab 15 m wide: on a bank that climbs more than 4 m across its foot it hangs over the low side
			# (grounded_test: five faces on the east edge's scarp at z -146..-158 hung 0.5-6.8 m)
			var half := _foot_span(space, c, along, inward, 7.5) > 4.0
			if half and _foot_span(space, c, along, inward, 3.75) > 4.0:
				continue
			# on a scarp a half-width face seated into the slope (its foot spans half as far) stands where the full slab
			# was refused: layout_r34_test found four gaps in the wall of rock
			# two cliff sizes x four variants per style (RockKit caches one mesh per key: a handful of
			# shared meshes, varied by yaw and scale, not 60 one-offs)
			var size: Vector3 = CLIFF_SIZES[rng.randi() % CLIFF_SIZES.size()]
			if half:
				size *= 0.5
			var mesh := RockKit.cliff(rng.randi_range(0, 3), size, style)
			var yaw := atan2(inward.x, inward.y) + rng.randf_range(-0.18, 0.18)
			var s := rng.randf_range(0.9, 1.15)
			var cb := Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
			var gf := Footing.terrain_fn(space)
			# the face stands on the lowest ground under its whole foot, then sinks a little into it
			var cy: float = Footing.seat_y(gf, Footing.base_points(mesh), cb, c, minf(g, gin) + 4.0, 8.0) - 0.5
			var xf := Transform3D(cb, Vector3(c.x, cy, c.y))
			_spawn(host, mesh, xf, true, 140.0)
			count += 1
			cover.append(_stretch(c, along, mesh, s))
			# a few boulders spilled in front of the face
			for j in 2:
				var q := c + inward * rng.randf_range(3.2, 5.5) + (b - a).normalized() * rng.randf_range(-4.0, 4.0)
				if RealmLayout.path_dist(q) < 1.5 or not WorldLanes.site_at(q, 2.0).is_empty():
					continue
				var bm := RockKit.boulder(rng.randi_range(0, 3), BOULDER, style)
				var gq := RealmLayout.ground(space, q.x, q.y)
				var bs := rng.randf_range(0.7, 1.25)
				var bb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(bs, bs, bs))
				var by: float = Footing.seat_y(gf, Footing.base_points(bm), bb, q, gq + 1.0, 3.0) - 0.25
				_spawn(host, bm, Transform3D(bb, Vector3(q.x, by, q.y)), true, 90.0)
				count += 1
		count += _close_edge(host, space, Vector2(a.x, bd.position.y) if inward.x != 0.0 else a, b, inward, style, cover)
	# the north edge and its corners have no wall of faces (the Crowns rise there), only their walkable shoulders closed
	count += _close_edge(host, space, bd.position, Vector2(bd.end.x, bd.position.y), Vector2(0, 1), "granite", [])
	count += _road_falls(host, space, rng)
	return count


## How far along its edge a face at `c` stands, as [from, to] on the edge's own axis; its broken ends (a tenth each side) left out.
static func _stretch(c: Vector2, along: Vector2, mesh: ArrayMesh, s: float) -> Vector2:
	var half := mesh.get_aabb().size.x * 0.4 * s
	var u := c.dot(along)
	return Vector2(u - half, u + half)


## Can he walk to the invisible wall at `p` on the edge: from 8 m in, no step of the land too steep to climb, no water too deep to wade?
static func _walkable_out(gf: Callable, p: Vector2, inward: Vector2) -> bool:
	var last: float = gf.call(p.x + inward.x * 8.0, p.y + inward.y * 8.0)
	for d: float in [6.0, 4.0, 2.0, 0.0]:
		var q := p + inward * d
		var g: float = gf.call(q.x, q.y)
		var wl := RealmLayout.water_level_at(q.x, q.y)
		if g - last > 2.6 or (not is_nan(wl) and wl - g > 1.2):
			return false
		last = g
	return true


## The stretches of an edge no face stands on (a site reaches out to it, a way comes near) and he can walk to: he came to open
## hillside behind the invisible wall (48 m of it beside the Broken Watchtower, 8 m by the road's east end). A thin face closes each,
## as far in as it fits and on the wall itself where nothing else does; a boulder a slot. Draws from its own stream: the faces keep theirs.
static func _close_edge(host: Node3D, space: PhysicsDirectSpaceState3D, a: Vector2, b: Vector2, inward: Vector2, style: String, cover: Array[Vector2]) -> int:
	var along := (b - a).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(style) + int(a.x) * 31 + int(a.y)
	var gf := Footing.terrain_fn(space)
	var open: Array[Vector2] = []
	cover.sort()                                          # (by where each starts: one sweep along the edge)
	var next := 0
	var closed := -INF                                    # the faces met so far reach this far
	var u := a.dot(along)
	while u <= b.dot(along):
		while next < cover.size() and cover[next].x < u:
			closed = maxf(closed, cover[next].y)
			next += 1
		if u > closed and _walkable_out(gf, a + along * (u - a.dot(along)), inward):
			if not open.is_empty() and u - open[-1].y < 1.6:
				open[-1].y = u
			else:
				open.append(Vector2(u, u))
		u += 0.5
	var n := 0
	for o in open:
		var gap := o.y - o.x
		if gap < 0.9:
			continue
		var pieces := ceili(gap / 8.5) if gap > 4.0 else 1
		for i in pieces:
			var at := a + along * (lerpf(o.x, o.y, (float(i) + 0.5) / float(pieces)) - a.dot(along))
			var each := gap / float(pieces)
			var rock := gap <= 4.0 or _foot_span(space, at, along, inward, 6.0) > 4.0      # (a bank: stones, each on its own ground)
			var stones := 1 if gap <= 4.0 else (ceili(each / 2.7) if rock else 1)
			for j in stones:
				var c := at + along * each * ((float(j) + 0.5) / float(stones) - 0.5)
				var mesh := RockKit.boulder(rng.randi_range(0, 3), BOULDER, style) if rock else RockKit.cliff(rng.randi_range(0, 1), CLIFF_THIN, style)
				var s := clampf((each / float(stones) + 1.6) / BOULDER.x, 1.3, 2.4) if rock else clampf((each + 2.4) / CLIFF_THIN.x, 0.65, 1.05)
				var half := Vector2(BOULDER.x if rock else CLIFF_THIN.x, BOULDER.z if rock else CLIFF_THIN.z) * s * 0.5
				c += inward * _edge_inset(c, along, inward, half)
				var turn := Basis(Vector3.UP, atan2(inward.x, inward.y) + rng.randf_range(-0.1, 0.1)).scaled(Vector3.ONE * s)
				var g := RealmLayout.ground(space, c.x, c.y)
				var y := Footing.seat_y(gf, Footing.base_points(mesh), turn, c, g + 1.0, 8.0) - (0.25 if rock else 0.5)
				_spawn(host, mesh, Transform3D(turn, Vector3(c.x, y, c.y)), true, 140.0)
				n += 1
	return n


## How far inside the edge a rock of half size `half` (along it, across it) may stand clear of every site and way: on the line of the
## other faces, closer to the wall, or on the wall itself (nothing is built out there).
static func _edge_inset(c: Vector2, along: Vector2, inward: Vector2, half: Vector2) -> float:
	for inset: float in [EDGE_INSET, 0.4, -0.6]:
		var clear := true
		for i in 7:
			for v: float in [-half.y, 0.0, half.y]:
				var q := c + along * half.x * (float(i) / 3.0 - 1.0) + inward * (inset + v)
				if not WorldLanes.site_at(q, 0.4).is_empty() or RealmLayout.path_dist(q) < 1.0:
					clear = false
		if clear:
			return inset
	return -1.0 - half.y * 0.5


## The Pilgrims' Road ran on at both its ends (x -549 and 549, RealmLayout's "road") into the invisible wall.
## A rockfall now buries it at each end: the road vanishes under the slide.
static func _road_falls(host: Node3D, space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator) -> int:
	var n := 0
	var gf := Footing.terrain_fn(space)
	for path: Dictionary in RealmLayout.PATHS:
		if path.id != "road":
			continue
		var pts: Array = path.pts
		for end: Array in [[pts[0], pts[1]], [pts[pts.size() - 1], pts[pts.size() - 2]]]:
			var tip: Vector2 = end[0]
			var back: Vector2 = end[1]
			var along := (tip - back).normalized()         # outward, along the road
			var across := Vector2(-along.y, along.x)
			for k in 6:
				var q := tip - along * rng.randf_range(-1.0, 2.6) + across * rng.randf_range(-3.2, 3.2)
				var g := RealmLayout.ground(space, q.x, q.y)
				var m := RockKit.boulder(rng.randi_range(0, 3), BOULDER, "granite")
				var bs := rng.randf_range(1.0, 1.5)
				var mb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(bs, bs, bs))
				var my: float = Footing.seat_y(gf, Footing.base_points(m), mb, q, g + 1.0, 3.0) - 0.3
				_spawn(host, m, Transform3D(mb, Vector3(q.x, my, q.y)), true, 120.0)
				n += 1
			# the slide's tongue: a slab of cliff tipped across the road behind the boulders
			var c := tip + along * 2.6
			var g2 := RealmLayout.ground(space, c.x, c.y)
			var cm := RockKit.cliff(1, CLIFF_SIZES[1], "granite")
			var yaw := atan2(-along.x, -along.y)
			var cb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.12)
			var cy: float = Footing.seat_y(gf, Footing.base_points(cm), cb, c, g2 + 2.0, 6.0) - 0.6
			_spawn(host, cm, Transform3D(cb, Vector3(c.x, cy, c.y)), true, 140.0)
			n += 1
	return n


static var _hulls := {}


## RockKit.spawn, but the collision hull is made from the LOD0 vertices directly (Jolt builds the
## hull natively: ~0.1 ms) instead of Mesh.create_convex_shape's simplified hull (~37 ms a mesh,
## uncached: 0.6 s for this pass's 16 meshes).
static func _spawn(parent: Node3D, mesh: ArrayMesh, xf: Transform3D, collide: bool, vis_end: float) -> MeshInstance3D:
	var mi := RockKit.spawn(parent, mesh, xf, false, vis_end)
	if not collide:
		return mi
	var sh: ConvexPolygonShape3D = _hulls.get(mesh)
	if sh == null:
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var pts := PackedVector3Array()
		for i in range(0, v.size(), 3):
			pts.append(v[i])
		sh = ConvexPolygonShape3D.new()
		sh.points = pts
		_hulls[mesh] = sh
	var body := StaticBody3D.new()
	body.name = "RockBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	mi.add_child(body)
	return mi


## A landmark's marker and far read (landmark_beacon.gd): the compass and the map list it by `anchor`
## (`ceiling` metres above `at`, clear of the fight), and a faint glow sprite sits on the place itself,
## low over `at` for a boss arena (rising embers), at `ceiling` for the summit's crown, half way up
## for a minor place's lamp or window. Not built if `boss_id` is already slain; it dims and goes out
## when that boss falls. `soft` marks the summit. `reach` > 0 (a minor place): the glow thins out
## beyond about twice that many metres. `height` and `radius` are the retired column's size, kept
## for callers; `radius` scales the glow's strength.
static func beacon(parent: Node3D, at: Vector3, boss_id: String, col: Color, _height: float, radius: float, ceiling := 9.0, soft := false, reach := 0.0) -> Node3D:
	if boss_id != "" and Travel.bosses_slain.has(boss_id):
		return null
	var root: Node3D = Beacon.new()
	root.name = "Beacon_" + boss_id
	root.set("reach", reach)
	root.set("anchor", at + Vector3.UP * ceiling)
	var peak := maxf(1.0, maxf(col.r, maxf(col.g, col.b)))
	root.set("tint", Color(col.r / peak, col.g / peak, col.b / peak))        # the glow stays under the bloom threshold
	var boss := boss_id != "" and not soft
	var h := ceiling if soft else (ceiling * 0.3 if boss else ceiling * 0.55)
	root.set("glow_h", h - ceiling)
	root.set("ember", boss)
	root.set("strength", 1.0 if soft else (0.85 if boss else 0.6 + radius * 0.3))
	parent.add_child(root)
	if boss_id != "":
		var on_slain := func(id: String) -> void:
			if id != boss_id or not is_instance_valid(root):
				return
			var tw := root.create_tween()
			tw.tween_property(root, "scale", Vector3.ONE * 0.02, 2.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(root.queue_free)
		Events.boss_slain.connect(on_slain)
		root.tree_exiting.connect(func() -> void:       # the night's end drops the hook: it must not reach the next night
			if Events.boss_slain.is_connected(on_slain):
				Events.boss_slain.disconnect(on_slain), CONNECT_ONE_SHOT)
	return root


# --- a climb for a vista -----------------------------------------------------------------------

const TOWER_AT := Vector2(19.0, 10.4)        ## by the Keg: open sky, off the paths (30 Nov: the rift whose shoulder this was is 464 m east now)
const TOWER_SITE := 4.7                      ## half size of its reserved site (tower + plinth + rubble)
const TOWER_HALF := 2.5                      ## a 5 x 5 m masonry stump
const TOWER_TOP := 8.1                       ## the last block (6.8) + 1.3: a grab onto the top
const STEP_RISE := 1.7                       ## each buttress block: above the vault (1.25), in the grab (1.1-2.25)
const TOWER_GLB := "green_watchtower.glb"    ## its look, laid by these same numbers (tools/blender/green_watchtower.py: change both)
const TOWER_MERLONS := [[0, 0.55], [1, 0.4], [3, 0.6]]                      ## which of the four on a wall still stand, how high
const TOWER_FALLEN := [[Vector2(-3.4, -1.9), Vector3(0.95, 0.5, 0.8), 0.4], [Vector2(-3.9, -0.5), Vector3(0.7, 0.4, 0.9), 1.3],
	[Vector2(-3.2, 0.5), Vector3(1.05, 0.55, 0.75), 2.2], [Vector2(-4.2, 1.2), Vector3(0.6, 0.35, 0.6), 0.2], [Vector2(-3.3, 2.1), Vector3(0.8, 0.45, 0.65), 2.8]]

## The ruined watchtower (r30: "nothing to climb for a vista"): a solid masonry stump by the green
## with four broken buttress blocks stepping up one face, each 1.7 m above the last (too high to
## vault, a jump-and-grab), then a turn to the wall and a last grab onto a parapeted top 8.1 m up that
## looks over the green and east_way.
## Its ground is reserved by reserve_tower() (RealmBosses, before the stamp and the flora), so the
## stamp levels it and nothing grows or is placed there. Returns its centre.
static func climb_tower(holder: Node3D, space: PhysicsDirectSpaceState3D) -> Vector3:
	var c := TOWER_AT
	var g := INF
	for o: Vector2 in [Vector2.ZERO, Vector2(TOWER_HALF, TOWER_HALF), Vector2(-TOWER_HALF, TOWER_HALF), Vector2(TOWER_HALF, -TOWER_HALF), Vector2(-TOWER_HALF, -TOWER_HALF)]:
		g = minf(g, RealmLayout.ground(space, c.x + o.x, c.y + o.y))
	# the climb face looks at the spawn fire (local +z), so the route is seen from the green
	var to := Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z) - c
	var yaw := atan2(to.x, to.y)
	var b := Basis(Vector3.UP, yaw)
	var o3 := Vector3(c.x, g, c.y)
	var at := func(v: Vector3) -> Vector3: return o3 + b * v
	Starlit.ensure()
	# the kit's boxes are what he climbs and stands on; what he sees is the model, coursed and broken to the same lines
	var k := OssKit.new()
	k.keep_lanes = false
	k.visual = false
	var foot := -0.6
	k.box(Starlit.STONE, at.call(Vector3(0, (TOWER_TOP + foot) * 0.5, 0)), Vector3(TOWER_HALF * 2.0, TOWER_TOP - foot, TOWER_HALF * 2.0), b)
	k.box(Starlit.STONE, at.call(Vector3(0, 0.3, 0)), Vector3(TOWER_HALF * 2.0 + 0.6, 1.2, TOWER_HALF * 2.0 + 0.6), b)    # battered plinth
	# the climb: four buttress blocks along the +z face (the last one's back is the tower wall: turn and grab)
	var blocks: Array[AABB] = []
	for n in 4:
		var x0 := -TOWER_HALF + 0.1 + 1.2 * float(n)
		blocks.append(AABB(Vector3(x0, foot, TOWER_HALF - 0.05), Vector3(1.2, STEP_RISE * float(n + 1) - foot, 1.05)))
	for bb in blocks:
		k.box(Starlit.STONE, at.call(bb.get_center()), bb.size, b)
	# parapet round the top (local frame boxes: centre, size), open over the last block (+z face,
	# x 0.9 .. 2.5: 1.25 m clear inside the +x run)
	var t := TOWER_TOP
	var w := TOWER_HALF
	var ph := 0.85
	var walls := [
		[Vector3(0, t + ph * 0.5, -w + 0.175), Vector3(w * 2.0, ph, 0.35)],
		[Vector3(-0.8, t + ph * 0.5, w - 0.175), Vector3(3.4, ph, 0.35)],
		[Vector3(-w + 0.175, t + ph * 0.5, 0), Vector3(0.35, ph, w * 2.0)],
		[Vector3(w - 0.175, t + ph * 0.5, 0), Vector3(0.35, ph, w * 2.0)],
	]
	for wl: Array in walls:
		k.box(Starlit.STONE, at.call(wl[0]), wl[1], b)
	for m: Array in TOWER_MERLONS:                 # broken merlons on the two far walls
		var u := -w + 0.6 + 1.25 * float(m[0])
		var mh: float = m[1]
		k.box(Starlit.STONE, at.call(Vector3(u, t + ph + mh * 0.5, -w + 0.175)), Vector3(0.6, mh, 0.4), b)
		k.box(Starlit.STONE, at.call(Vector3(-w + 0.175, t + ph + mh * 0.5, u)), Vector3(0.4, mh, 0.6), b)
	for f: Array in TOWER_FALLEN:                  # its missing crown at the foot, on the far (-x) side, off the climb
		k.box(Starlit.STONE, at.call(Vector3((f[0] as Vector2).x, 0.18, (f[0] as Vector2).y)), f[1], b * Basis(Vector3.UP, float(f[2])))
	var host := Node3D.new()
	host.name = "Watchtower"
	host.set_meta("site", "wb_watchtower")
	holder.add_child(host)
	k.commit(host, "WatchtowerBody")
	var pm := PropModels.new()
	pm.big = true
	for part: String in ["Watch", "WatchCore"]:
		pm.add(TOWER_GLB, Transform3D(b, o3), part)
	for mi in pm.commit(host, "WatchtowerModel", true, true):
		if not String(mi.name).ends_with("iron"):          # (the dark at the back of the slits)
			_starlit(mi)
	var route: Array[Vector3] = []                 # the stand points, bottom to top (zz/world_r30_test checks them)
	for bb in blocks:
		route.append(at.call(bb.get_center() + Vector3(0, bb.size.y * 0.5, 0)))
	route.append(at.call(Vector3(1.8, TOWER_TOP, w - 0.8)))
	host.set_meta("route", route)
	host.set_meta("approach", at.call(Vector3(blocks[0].get_center().x, 0.0, TOWER_HALF + 2.6)))
	return o3


## A little starlight in a mesh's stone, as the rift's paler stone has: bare, the tower stood as a black block against the sky from the green.
static func _starlit(mi: MeshInstance3D) -> void:
	var like := OssKit.mat(Starlit.STONE) as StandardMaterial3D
	var m := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.emission_enabled = true
	m.emission = like.emission
	m.emission_energy_multiplier = like.emission_energy_multiplier
	m.emission_texture = m.albedo_texture
	mi.material_override = m


## Reserve the watchtower's ground (called by RealmBosses.build, before the stamp and the flora).
static func reserve_tower(root: Node) -> void:
	var space := (root as Node3D).get_world_3d().direct_space_state
	var g := RealmLayout.ground(space, TOWER_AT.x, TOWER_AT.y)
	WorldLanes.register_site("wb_watchtower", Rect2(TOWER_AT - Vector2(TOWER_SITE, TOWER_SITE), Vector2(TOWER_SITE, TOWER_SITE) * 2.0), g)
