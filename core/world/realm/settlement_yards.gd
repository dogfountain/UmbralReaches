extends RefCounted
## Realm module "yards" (the world pass, after "dress"): the towns' backyards and edges, lived in. Hearthward, Reedholm,
## Fallowmere and Lastlight each get 10-16 yard scenes on open ground inside their circle: washing on a line between
## poles, a kitchen garden of beds and stakes, an animal pen (a fence ring, hay, a trough, sheep or pigs), a smith's lean-to
## (anvil, a forge with a fire, a tool rack, barrels), a small graveyard (rows of markers, a lantern), a market corner
## (crate stacks, a table under a hung awning, goods). Placed after every collider, lane and site exists: the ground must be
## open terrain (a ray lands on the terrain, not on a roof), the scene's own footprint (HALF) free of any collider, prop or trunk, off
## the walk lanes and the ways, outside every registered site; what grew in it is cleared once the yards are chosen. Scenes are built per 56 m cell (one kit, a handful of meshes and one flame MultiMesh for all its scenes), faded
## at 120 m; nothing is solid except fences and stands' bodies are not needed (nothing blocks a lane). Build-time only.

const SELF := "res://core/world/realm/settlement_yards.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const ClothFree := preload("res://core/world/reactive/cloth_free.gd")
const Zones := preload("res://core/world/realm/dress_zones.gd")
const More := preload("res://core/world/realm/settlement_yards_more.gd")

const TOWNS := [[Vector2(6.0, 38.0), 34.0, 10, 0.62], [Vector2(-469.0, 415.5), 30.0, 11], [Vector2(-233.0, 429.5), 34.0, 12], [Vector2(483.75, 64.75), 40.0, 14],
	[Vector2(321.0, 132.5), 30.0, 7], [Vector2(-294.0, 90.5), 34.0, 8], [Vector2(-250.0, 7.0), 24.0, 5]]
const NOT_HOUSES := ["walk", "bank", "wall", "garden", "deck", "landing", "stair", "bridge", "fire", "notice", "shrine", "well", "hearthstone", "punt", "rick", "rack", "pole", "stook",
	"scarecrow", "hurdle", "gate", "trap", "stack", "lamp", "forge", "brazier", "pier", "dock", "pit", "grave", "stall", "cross", "weir", "wheel", "treb", "tower_top"]
const Shelter := preload("res://core/weather/shelter.gd")
## the yards' plank and cloth roofs as [centre, size, tilt] in the scene's frame (_scene draws them), all over 2.1 m
const ROOFS := {"smith": [Vector3(0.0, 2.36, -0.1), Vector3(4.4, 0.06, 2.0), 0.25], "market": [Vector3(0.3, 2.3, -0.5), Vector3(2.8, 0.06, 1.6), 0.2]}
## Half of what a kind covers, along and across it (its fence, posts and barrel included): that much ground is tested, turned as it will stand.
const HALF := {"washing": Vector2(2.4, 1.4), "garden": Vector2(3.1, 1.6), "pen": Vector2(2.1, 1.8), "smith": Vector2(2.9, 1.4), "grave": Vector2(2.6, 2.1),
	"market": Vector2(1.9, 1.4), "well": Vector2(2.7, 1.5), "fence": Vector2(3.15, 0.4), "workshop": Vector2(2.3, 2.0), "linen": Vector2(2.6, 0.5), "geese": Vector2(1.9, 1.7)}
## The most the ground may fall across a kind (m): a hurdle ring is one rigid piece, a row of posts takes a slope.
const FALL := 0.7
const FALL_OF := {"pen": 0.3, "geese": 0.3, "well": 0.45}
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const SecretsKit := preload("res://core/life/secrets/kit.gd")
const KINDS := ["washing", "garden", "pen", "smith", "grave", "market", "well", "pen", "fence", "workshop", "linen", "garden", "geese", "well", "workshop", "fence"]


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var space := (root as Node3D).get_world_3d().direct_space_state
	why.clear()                             # (30 Nov sweep: the refusal tally ran on across Realm builds in one session)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9393
	More.LK.ensure_mats()                   # (the gardens' soil and leaf: a kit read from the cache asks for them too)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	q.collision_mask = Layers.WORLD | Layers.PROPS          # (the squares' stalls, crates and barrels are PROPS)
	var total := 0
	var made: Array[Vector2] = []
	var cells := {}                         ## 56 m cell -> scenes: one kit per cell (a handful of meshes for all its scenes), not one per scene
	for t: Array in TOWNS:
		var c: Vector2 = t[0]
		var r: float = t[1]
		var want: int = t[2]
		var inner: float = float(t[3]) if t.size() > 3 else 0.0      # Hearthward's yards stay on its outer ring: the plaza, the graves and the fire are the villagers' own
		var n := 0
		# Anchored: a yard belongs to a house. It stands against the house's back (the side furthest from the lanes and the walks), 4.9 m out from the wall,
		# its x along the wall and its +z turned away from it (a lean-to rests its back on the wall; a line of washing, a garden and a pen are the house's own).
		# (It used to be a random point in the town's disc with a random heading: pens in the green, a smithy facing nothing.)
		var anchors := _anchors(c, r, inner)
		for i in range(anchors.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Array = anchors[i]
			anchors[i] = anchors[j]
			anchors[j] = tmp
		for an: Array in anchors:
			if n >= want:
				break
			var rc: Rect2 = an[1]
			var cands: Array = []
			for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var half := rc.size.x * 0.5 if d.x != 0.0 else rc.size.y * 0.5
				var along := rc.size.y if d.x != 0.0 else rc.size.x
				var perp := Vector2(d.y, d.x)
				for out_m: float in [4.9, 6.3]:
					for tt: float in [0.0, -0.28, 0.28]:
						var p0 := rc.get_center() + d * (half + out_m) + perp * (tt * along)
						cands.append([minf(Zones.lane_dist(p0), 24.0) + minf(_town_walk_dist(p0), 24.0) + minf(RealmLayout.path_dist(p0), 12.0) - out_m, p0, d])
			cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
			for cd: Array in cands:
				var p: Vector2 = cd[1]
				var kind := _kind(n * 3 + anchors.find(an), p, c, r)
				var yaw := atan2((cd[2] as Vector2).x, (cd[2] as Vector2).y)
				if not _open(space, q, p, yaw, kind, made, String(an[0])):
					continue
				_add(cells, p, kind, yaw)
				made.append(p)
				n += 1
				break
		# Then the town's open ground, as before the anchoring (21 Nov: behind the houses alone, 7 towns got 4 yards of their 77): a point in
		# the disc, turned to face away from the nearest house so it still reads as that house's yard
		var tries := 0
		while n < want and tries < want * 120:
			tries += 1
			var p := c + Vector2.from_angle(rng.randf() * TAU) * lerpf(inner, 0.95, sqrt(rng.randf())) * r
			var face := Vector2.from_angle(rng.randf() * TAU)
			var best := INF
			for an: Array in anchors:
				var hc := (an[1] as Rect2).get_center()
				if hc.distance_to(p) < best:
					best = hc.distance_to(p)
					face = (p - hc).normalized() if p.distance_to(hc) > 0.1 else face
			var kind := _kind(n * 3 + tries, p, c, r)
			var yaw := atan2(face.x, face.y)
			if not _open(space, q, p, yaw, kind, made):
				continue
			_add(cells, p, kind, yaw)
			made.append(p)
			n += 1
		total += n
		print("REALM yards %s: %d buildings, %d yards" % [c, anchors.size(), n])
	var plots: Array = []
	for key: Vector2i in cells:
		for sc: Array in (cells[key] as Array):
			_plots(plots, sc[0], String(sc[1]), float(sc[2]))
	SecretsKit.clear_flora(root, plots)     # the grass stood waist-high through the beds and the pigs
	SecretsKit.flush_flora(root)
	for key: Vector2i in cells:
		var k := WK.new()
		k.setup(root, "Yards_%d_%d" % [key.x, key.y], 9400 + key.x * 17 + key.y)
		if not k.cached(WK.fp(SELF, [key, cells[key]])):
			for sc: Array in (cells[key] as Array):
				_scene(k, String(sc[1]), sc[0] as Vector3, float(sc[2]))
		k.commit(120.0)
		for sc: Array in (cells[key] as Array):              # (outside the cache: the smith's and the market's roofs as bodies the rain's shelter finds)
			if ROOFS.has(String(sc[1])):
				Shelter.bodies(root as Node3D, [Transform3D(Basis(Vector3.UP, float(sc[2])), sc[0] as Vector3)], [ROOFS[String(sc[1])]], "YardRoof")
	print("REALM yards: %d scenes in %d towns, %d kits; refused: %s" % [total, TOWNS.size(), cells.size(), why])


## The buildings of a town: the registered sites whose middle lies in its disc (past `inner` of it), of a house's size and not a well, a walk, a deck or a wall.
func _anchors(c: Vector2, r: float, inner: float) -> Array:
	var out: Array = []
	for st: Dictionary in WorldLanes.sites:
		var rc: Rect2 = st.rect
		var d := rc.get_center().distance_to(c)
		var area := rc.size.x * rc.size.y
		if d > r or d < inner * r * 0.6 or area < 22.0 or area > 700.0:
			continue
		var nm := String(st.name).to_lower()
		var skip := false
		for w: String in NOT_HOUSES:
			if nm.contains(w):
				skip = true
				break
		if not skip:
			out.append([String(st.name), rc])
	return out


func _kind(i: int, p: Vector2, c: Vector2, r: float) -> String:
	var kind := String(KINDS[i % KINDS.size()])
	return "garden" if kind == "grave" and p.distance_to(c) < r * 0.6 else kind


## A chosen scene into its cell: [its middle on the ground, kind, yaw, the ground under it (the pieces stand on it: it keys the kit's cache)].
func _add(cells: Dictionary, p: Vector2, kind: String, yaw: float) -> void:
	var ground := GroundSeat.fast_fn()
	var lie := PackedFloat32Array()
	for i in range(-4, 5):
		for j in range(-4, 5):
			lie.append(snappedf(float(ground.call(p.x + 0.8 * float(i), p.y + 0.8 * float(j))), 0.01))
	var key := Vector2i(floori(p.x / 56.0), floori(p.y / 56.0))
	if not cells.has(key):
		cells[key] = []
	(cells[key] as Array).append([Vector3(p.x, float(ground.call(p.x, p.y)), p.y), kind, yaw, lie])


## The discs [x, z, radius] that cover a scene's footprint, for the flora to be cleared from.
static func _plots(out: Array, o: Vector3, kind: String, yaw: float) -> void:
	var half: Vector2 = HALF[kind]
	var n := maxi(1, ceili(half.x / half.y))
	var b := Basis(Vector3.UP, yaw)
	for i in n:
		var q := o + b * Vector3(half.x * ((2.0 * float(i) + 1.0) / float(n) - 1.0), 0.0, 0.0)
		out.append(Vector3(q.x, q.z, Vector2(half.x / float(n), half.y).length()))


## The lowest and highest ground under a scene, turned as it stands (INF where some of it is wet or outside the Realm).
static func _lie(p: Vector2, half: Vector2, yaw: float) -> Vector2:
	if WK.span(p, half, -yaw).x == INF:           # (its yaw turns the other way)
		return Vector2(INF, INF)
	var ground := GroundSeat.fast_fn()
	var b := Basis(Vector3.UP, yaw)
	var out := Vector2(INF, -INF)
	for i in range(-2, 3):
		for j in range(-1, 2):
			var q := b * Vector3(half.x * 0.5 * float(i), 0.0, half.y * float(j))
			var y := float(ground.call(p.x + q.x, p.y + q.z))
			out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


func _open(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, p: Vector2, yaw: float, kind: String, made: Array[Vector2], anchor := "") -> bool:
	for m: Vector2 in made:
		if m.distance_to(p) < 7.5:
			return _no("near another yard")
	if RealmLayout.path_dist(p) < 3.5:
		return _no("a way")
	if WK.wet(p.x, p.y):
		return _no("wet")
	if Zones.lane_dist(p) < 3.2 or WK.near_walk(p, 5.0):
		return _no("a lane or walk")
	if _town_walk_dist(p) < 4.0:               # off the towns' own walks too: a fence on one left a reeve stuck mid-lane (21 Nov)
		return _no("a town walk")
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 60.0, p.y), Vector3(p.x, -20.0, p.y), Layers.WORLD | Layers.PROPS))
	if hit.is_empty() or not String((hit.collider as Node).name).begins_with("Terrain"):
		return _no("not open ground")
	var half: Vector2 = HALF[kind]
	var lie := _lie(p, half, yaw)
	if lie.x == INF or lie.y - lie.x > float(FALL_OF.get(kind, FALL)):
		return _no("slope")
	for st: Dictionary in WorldLanes.sites:
		# a yard keeps 3.6 m off every other building's site (a door's approach lies in that strip: a fence stood 3.4 m out of the tithe barn's door, zone fit);
		# its own house allows 2 m: it stands on that house's back
		if WorldLanes.site_hits_rect(st, Rect2(p - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), 2.0 if String(st.name) == anchor else 3.6):
			return _no("a site")
	(q.shape as BoxShape3D).size = Vector3(half.x * 2.0 + 0.8, 2.6, half.y * 2.0 + 0.8)
	q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, (lie.x + lie.y) * 0.5 + 1.45, p.y))
	q.exclude = [hit.rid]                                 # (the land itself, where it rises into the box)
	if not space.intersect_shape(q, 1).is_empty():
		return _no("something solid")
	return true


static var why := {}


func _no(r: String) -> bool:
	why[r] = int(why.get(r, 0)) + 1
	return false


## One scene at `o` (its middle, on the ground there), turned `yaw`. What stands loose stands on its own ground (More.foot): laid level on one
## height the high side of a yard sank its geese to the neck and its troughs under the turf. What ties two posts (a line, a roof) hangs from `o`.
func _scene(k, kind: String, o: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var rng: RandomNumberGenerator = k.rng
	if kind in More.KINDS:
		More.scene(k as WK, kind, o, yaw)
		return
	match kind:
		"washing":
			for s: float in [-1.0, 1.0]:
				More.post(k, o, b, s * 2.2, 0.0, 2.4, 0.07)
			Dress.rope(k, o + b * Vector3(-2.2, 2.3, 0.0), o + b * Vector3(2.2, 2.3, 0.0), 0.3, 0.02, "wood_big", 6)
			# (30 Nov sweep: the cloths hung at 2.15 m whatever the rope did, which sags 0.3 m (Dress.rope): the middle ones
			# floated 0.15 m over it; and the row stood off-centre (0.5 m from one pole, 0.1 m from the other). Now each hangs
			# from the rope's own height at its middle, the row centred.)
			for i in 5:
				var x := -1.9 + 0.8 * float(i)
				var h := 0.8 + 0.5 * rng.randf()
				var u := (x + 0.3) / 2.2
				var tp := o + b * Vector3(x, 2.3 - 0.3 * (1.0 - u * u) - 0.03, 0.0)
				var back := rng.randf() < 0.5                       # (24 Dec: two stone-textured quads each, stiff in any wind; cloth_free.gd's linen now)
				k.prop_xf(ClothFree.LINEN, Transform3D((b * Basis(Vector3.UP, PI if back else 0.0)).scaled_local(Vector3(0.6, h, 1.0)), tp + b * Vector3(0.6 if back else 0.0, 0.02, 0.0)), false)
			Dress.barrel(k, More.foot(o, b, 0.0, 1.0), yaw, 0.9)
		"pen":
			k.prop_xf("yard_pen", Transform3D(b, o))                    # easy models: the oval pen of posts and rails (tools/blender/easy/fences.py)
			# the trough and the hay (30 Nov, the model check's code-built list, item 6: a wood box and a chalk box beside the modelled pen)
			k.prop_xf("trough", Transform3D(b, More.foot(o, b, -1.0, 0.0)))
			k.prop_xf("site_hay_a", Transform3D(b.scaled(Vector3.ONE * 0.9), More.foot(o, b, 0.8, 0.6)))
			# the beasts (30 Nov, Luke: "Model them in Blender"): three sheep or three pigs a pen (tools/blender/yard_animals.py,
			# ~1.2 m long, facing -Z), standing and grazing by turns; one to a stall clear of the trough and the hay, along the pen's
			# long axis give or take 0.4 rad. (The same three draws per beast as the box figures, so the yard after them is unchanged.)
			var beast := "pig" if absi(hash(Vector2i(roundi(o.x), roundi(o.z)))) % 2 == 0 else "sheep"
			for i in 3:
				var slot: Vector2 = [Vector2(-0.5, -0.85), Vector2(0.8, -0.35), Vector2(-0.35, 0.9)][i]
				slot += Vector2(rng.randf_range(-0.8, 1.0), rng.randf_range(-0.8, 0.8)) * 0.12
				var sb := b * Basis(Vector3.UP, (PI if i == 1 else 0.0) + PI * 0.5 + (rng.randf() - 0.5) * 0.8)
				k.prop_xf("yard_%s_%s" % [beast, "b" if i == 1 else "a"], Transform3D(sb, More.foot(o, b, slot.x, slot.y)))
		"smith":
			# the forge: a brick hearth from the ground up, its stack out through the boards
			var tall := 1.25 + o.y - More.foot(o, b, -1.0, 0.0, 0.7).y
			k.kit.box("brick_big", o + b * Vector3(-1.0, 1.2 - tall * 0.5, 0.0), Vector3(1.4, tall, 1.2), b, true, 0.8)
			k.kit.box("brick_big", o + b * Vector3(-1.0, 2.05, 0.2), Vector3(0.6, 1.7, 0.6), b, false, 0.8)
			k.kit.box("brick_big", o + b * Vector3(-1.0, 2.95, 0.2), Vector3(0.74, 0.12, 0.74), b, false, 0.7)
			k.fire(o + b * Vector3(-1.0, 1.25, -0.2), 0.45, 1.3)
			var block := More.foot(o, b, 0.8, 0.0)
			k.kit.box("wood_big", block + Vector3.UP * 0.2, Vector3(0.5, 0.4, 0.5), b, false, 0.7)
			k.kit.box("iron", block + Vector3.UP * 0.5, Vector3(0.6, 0.35, 0.3), b, true, 0.55)
			# the lean-to: four posts, a beam along each pair, the boards laid on the two beams (high at the house's side); the tools on the back beam
			for s: float in [-1.0, 1.0]:
				More.post(k, o, b, s * 2.0, -0.95, 2.36, 0.07)
				More.post(k, o, b, s * 2.0, 0.75, 1.93, 0.07)
			for bz: Vector2 in [Vector2(-0.95, 2.41), Vector2(0.75, 1.98)]:
				k.beam("wood_big", o + b * Vector3(-2.15, bz.y, bz.x), o + b * Vector3(2.15, bz.y, bz.x), 0.1, 0.1, false, 0.7)
			k.kit.box("wood_big", o + b * Vector3(0.0, 2.3, -0.1), Vector3(4.4, 0.1, 2.0), b * Basis(Vector3.RIGHT, 0.25), false, 0.65)
			for i in 4:
				var tx := 0.55 + 0.3 * float(i)
				k.tube("iron", o + b * Vector3(tx, 2.38, -0.95), o + b * Vector3(tx, 1.7 - 0.12 * float(i % 2), -0.95), 0.03, 0.02, 4, false, 0.55)
			Dress.barrel(k, More.foot(o, b, 2.5, 1.0), yaw, 0.9)
		"grave":
			for i in 3:
				for j in 3:
					var gp := More.foot(o, b, -1.4 + 1.4 * float(j), -1.2 + 1.2 * float(i), 0.4)
					k.kit.box("cave_moss", gp + Vector3.UP * 0.1, Vector3(0.7, 0.2, 1.4), b, false, 0.8)
					# the headstones are the lore models (their foot 0.3 m below the origin, set in the ground: unseated), the same two draws
					var hs := 0.75 + 0.15 * rng.randf()
					var hb := b * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)) * Basis.from_scale(Vector3.ONE * hs)
					k.prop_xf(HEADSTONES[(i * 3 + j) % HEADSTONES.size()], Transform3D(hb, More.foot(o, b, -1.4 + 1.4 * float(j), -1.9 + 1.2 * float(i))), false)
			var lp := More.foot(o, b, 2.4, 0.0)
			k.tube("iron", lp, lp + Vector3.UP * 2.0, 0.04, 0.04, 4, false, 0.6)
			k.kit.lantern(lp + Vector3.UP * 2.18, Vector3(0.22, 0.3, 0.22), b)
		_:
			for i in 3:
				var low: Transform3D = k.prop("crate", More.foot(o, b, -1.4 + 1.0 * float(i), 0.8), yaw + float(i) * 0.3, 0.8)
				if i != 1:
					Dress.crate(k, low.origin + Vector3.UP * CRATE_TOP * 0.8, yaw + float(i), 0.6)
			var table: Transform3D = k._seat("tavern_table", Transform3D(b * Basis.from_scale(Vector3(1.3, 1.0, 1.1)), More.foot(o, b, 0.3, -0.8, 0.7)))      # (seated here: the goods stand on it)
			k.prop_xf("tavern_table", table)   # (was a 2.4 m board)
			for s: float in [-1.0, 1.0]:
				More.post(k, o, b, s * 1.1 + 0.3, -0.8, 2.3, 0.05)
			k.kit.box("chalk", o + b * Vector3(0.3, 2.3, -0.5), Vector3(2.8, 0.06, 1.6), b * Basis(Vector3.RIGHT, 0.2), false, 0.8)
			# the goods on the table: crocks and urns (they were six wax blocks), the same two draws each
			for i in 6:
				var gh := rng.randf()
				var gy := rng.randf() * TAU
				if i % 2 == 0:
					var gp := table * Vector3((-0.8 + 0.35 * float(i)) / 1.3, 0.8, 0.0)
					k.prop_xf("prop_crock_set" if i != 2 else "prop_urn", Transform3D(Basis(Vector3.UP, gy).scaled(Vector3.ONE * (0.8 + 0.3 * gh) * (0.6 if i == 2 else 1.0)), gp), true)


const CRATE_TOP := 1.03          ## a crate's height for its width (props/crate.glb: 0.68 on 0.66)
const HEADSTONES := ["lore_headstone_slab", "lore_headstone_round", "lore_headstone_cross", "lore_headstone_rough"]

static var _walks: Array = []


## The villagers' walks: the reach towns' (village_reach_towns.gd NODES / EDGES), Hearthward's own (village_cast.gd nodes() /
## edges(), as the scale pilot lays them) and Weirford's (village_cast_west_marches.gd): the distance from `p` to the nearest. (30 Nov: Hearthward's were left
## out, so its yards stood 21-32 m out across forge_front and the Reeds' lane, and since round 2 made each fence one solid
## run the nav dropped those walks: Hild never reached her forge front, Fennick and Bet their garden.)
static func _town_walk_dist(p: Vector2) -> float:
	if _walks.is_empty():
		var src := (load("res://core/life/village/village_reach_towns.gd") as GDScript).get_script_constant_map()
		var nodes: Dictionary = src.get("NODES", {})
		for e: Array in src.get("EDGES", []):
			if nodes.has(e[0]) and nodes.has(e[1]):
				_walks.append([nodes[e[0]] as Vector2, nodes[e[1]] as Vector2])
		for path: String in ["res://core/life/village/village_cast.gd", "res://core/life/village/village_cast_west_marches.gd"]:
			var cast: Variant = load(path)        # no preload: village_cast reaches the realm
			var hn: Dictionary = cast.nodes()
			for e: Array in cast.edges():
				if hn.has(e[0]) and hn.has(e[1]):
					_walks.append([hn[e[0]] as Vector2, hn[e[1]] as Vector2])
	var best := INF
	for w: Array in _walks:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best
