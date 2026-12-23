extends Node
## Gathering (r33): lays the Realm's ash-blooms and grave-iron stones (gather_node.gd) once every building, yard and fence
## stands. Added by progression.gd beside the gear runtime; it does not touch any world scene. Sites are seeded (the same
## every night), two in three within sight of a way and the rest out in the country, off the walked paths, out of
## Hearthward, the rift and the crypt, on open level ground with room round them, at least SPACING apart:
##   ash-bloom   meadow, heath, glade, the Thornwood, the chapel's ruin  (BLOOMS sites)
##   grave-iron  the Hollow Fen and the Barrow Field, the heath, the Crowns' foot, ruins (IRON sites)
## What they feed: Hild smelts grave-iron into ember shards and forges it into fire-dogs; Bet and
## the Keg cook with ash-blooms (hearth_db.gd TRADES, MEALS and WORKS that name "mats").
## No class_name; group "gathering".

const GatherNode := preload("res://core/items/gather_node.gd")
const FadeGuard := preload("res://core/world/fade_guard.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const SEED := 3301
## The "ash" biome is in both lists (the Cinder Orchard's ash grows blooms, the Founder's Pits' slag and the Saints' Quarry's
## benches hold grave-iron). The counts were doubled twice as the Realm grew, and then it was spread to 18 times the ground of
## the first 28 sites: as thick as those they would be 505. A wanderer keeps to the ways, so most lie by one now.
const BLOOMS := 96
const IRON := 72
const BY_WAY := 0.67                    ## this share of each kind lies ...
const WAY_BAND := Vector2(3.5, 13.0)    ## ... this far from a way's edge
const SPACING := 9.0
const ROOM_R := 0.9                     ## nothing solid stands this near a site's middle, or just under its turf (a trunk, a fence, a dock's deck)
const BLOOM_BIOMES := ["meadow", "heath", "glade", "oldforest", "ruin", "ash"]
const IRON_BIOMES := ["fen", "heath", "crag", "ruin", "ash"]
const HOME := Vector2(0.0, 33.0)
const HOME_KEEP := 34.0
## The Ashen Rift's ground, kept bare (30 Nov: still the old rectangle by Hearthward; the Rift moved to the far north-east
## with the Endgame, DECISIONS 16 Nov, and RealmLayout's rift region is this one grown by 4 m a side).
const RIFT := Rect2(Vector2(-34.0, -122.0) + Endgame.O2, Vector2(68.0, 114.0))

var sites: Array = []          ## [[kind, Vector3]] laid
var laid := false
var shared := {}               ## the meshes its nodes share (gather_node.gd)


func _ready() -> void:
	name = "Gathering"
	add_to_group("gathering")
	_wait.call_deferred()


## Laid by Realm.build before the ways are marked for the foes (so they walk round the boulders), or here when it is done.
func _wait() -> void:
	while is_inside_tree() and not laid:
		await get_tree().physics_frame               # (in the physics window: lay() casts rays)
		if is_inside_tree() and get_parent().has_meta(&"realm_done"):
			lay()


## Needs the physics window.
func lay() -> void:
	if laid or not is_inside_tree():
		return
	laid = true
	var space := Phys.space(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var taken: Array[Vector2] = []
	var ways := _ways()
	for spec: Array in [["ash_bloom", BLOOMS, BLOOM_BIOMES], ["grave_iron", IRON, IRON_BIOMES]]:
		var kind := String(spec[0])
		var placed := 0
		var tries := 0
		var near := roundi(float(spec[1]) * BY_WAY)
		while placed < int(spec[1]) and tries < 7200:
			tries += 1
			var xz := _by_way(ways, rng) if placed < near and tries < 3600 else _anywhere(rng)
			var up := _site_ok(space, xz, kind, spec[2], taken)
			if up.is_empty():
				continue
			taken.append(xz)
			var n: Node3D = GatherNode.new()
			n.set("kind", kind)
			n.set("rng_seed", SEED + taken.size())
			n.set("ground_up", up.normal)
			n.set("shared", shared)
			n.name = "Gather_%s_%d" % [kind, placed]
			add_child(n)
			n.global_position = Vector3(xz.x, float(up.y), xz.y)
			sites.append([kind, n.global_position])
			placed += 1
	for part: Variant in shared.values():
		if part is Array:
			(part as Array).map(func(m: Node) -> void: m.free())      # the patterns the bunches were copied from
	shared.clear()
	FadeGuard.sweep_under(self)


static func _anywhere(rng: RandomNumberGenerator) -> Vector2:
	var b := RealmLayout.BOUNDS.grow(-10.0)
	return Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))


## The ways as stretches with a running length: [a, b, width, metres of way up to b].
static func _ways() -> Array:
	var out: Array = []
	var run := 0.0
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		for i in pts.size() - 1:
			run += (pts[i] as Vector2).distance_to(pts[i + 1])
			out.append([pts[i], pts[i + 1], float(path.w), run])
	return out


## A spot beside a way, every metre of way as likely as the next.
static func _by_way(ways: Array, rng: RandomNumberGenerator) -> Vector2:
	var at := rng.randf() * float((ways.back() as Array)[3])
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var off := rng.randf_range(WAY_BAND.x, WAY_BAND.y)
	var i := ways.bsearch_custom(at, func(w: Array, v: float) -> bool: return float(w[3]) < v)
	var w: Array = ways[mini(i, ways.size() - 1)]
	var a: Vector2 = w[0]
	var along := ((w[1] as Vector2) - a).normalized()
	return a + along * maxf(0.0, a.distance_to(w[1]) - (float(w[3]) - at)) + along.orthogonal() * side * (off + float(w[2]))


## {y, normal} of the ground at `xz` when it is a good site, else {}.
func _site_ok(space: PhysicsDirectSpaceState3D, xz: Vector2, kind: String, biomes: Array, taken: Array[Vector2]) -> Dictionary:
	if xz.distance_to(HOME) < HOME_KEEP or RIFT.has_point(xz) or not RealmLayout.BOUNDS.grow(-10.0).has_point(xz):
		return {}
	if RealmLayout.path_dist(xz) < WAY_BAND.x:
		return {}
	if not biomes.has(RealmLayout.biome_at(xz.x, xz.y)):
		return {}
	if not WorldLanes.site_at(xz, 1.0).is_empty():
		return {}                                    # r34 layout: never on a site (the raid floors above all)
	for t in taken:
		if t.distance_to(xz) < SPACING:
			return {}
	var mh := RealmLayout.macro_height(xz.x, xz.y)
	if mh > 18.0 or mh < -0.7:
		return {}                                    # the Crowns' heights, the fen's pools
	if space == null:
		return {"y": mh, "normal": Vector3.UP}
	var y := _open_ground(space, xz)
	if is_nan(y) or SpawnRules.water_depth(Vector3(xz.x, y, xz.y)) > 0.05:
		return {}
	# the lie of the ground under all of it, not of the one triangle at its middle
	var h: Array[float] = []
	for d: Vector2 in [Vector2(0.6, 0.0), Vector2(-0.6, 0.0), Vector2(0.0, 0.6), Vector2(0.0, -0.6)]:
		h.append(_open_ground(space, xz + d, y + 2.0, y - 2.0))
		if is_nan(h.back()):
			return {}
	var up := Vector3((h[1] - h[0]) / 1.2, 1.0, (h[3] - h[2]) / 1.2).normalized()
	var bloom := kind == "ash_bloom"
	if up.y < (0.95 if bloom else 0.8):
		return {}                                    # too steep
	if maxf(absf(h[0] + h[1] - 2.0 * y), absf(h[2] + h[3] - 2.0 * y)) * 0.5 > (0.06 if bloom else 0.25):
		return {}                                    # a lip or a hollow: a flat ring of ash would hang over it
	if not _room(space, Vector3(xz.x, y, xz.y)):
		return {}
	return {"y": y, "normal": up}


## The terrain's height at xz seen from above (the sky, unless told), NAN when something else is met first (a rock, a wall, a roof).
static func _open_ground(space: PhysicsDirectSpaceState3D, xz: Vector2, from := 120.0, to := -60.0) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x + 0.0037, from, xz.y + 0.0029), Vector3(xz.x, to, xz.y), Layers.WORLD | Layers.PROPS))
	if hit.is_empty() or not _is_terrain(hit.collider):
		return NAN
	return (hit.position as Vector3).y


static func _is_terrain(n: Object) -> bool:
	return n is Node and String((n as Node).name).begins_with("Terrain")


## Nothing but the ground within ROOM_R, from half a metre under the turf (a deck the bank has covered) to head height.
static func _room(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var cyl := CylinderShape3D.new()
	cyl.radius = ROOM_R
	cyl.height = 2.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cyl
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.55)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	for hit: Dictionary in space.intersect_shape(q, 12):
		if not _is_terrain(hit.collider):
			return false
	return true
