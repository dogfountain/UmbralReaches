extends RefCounted
## The flora's data tables (rates per biome, the regions' looks), split from realm_flora.gd, which
## places. Read through `RealmFlora.UNDER` / `RealmFlora.LOOKS`.

const Land := preload("res://core/world/realm/realm_land.gd")

## undergrowth: instances per m2 by biome
## (docs/enshrouded/world.md) layered like an Enshrouded wood -- a grass floor even under the
## oaks, bracken and shrubs thickest at the forest's edges (_under_mod), tall-grass and flower drifts
## on the open ground, and stones in the turf (STONES). Measured with zz/perf_tour --stress=2.
const UNDER := {
	"grass": {"meadow": 6.5, "heath": 3.2, "glade": 3.8, "oldforest": 1.3, "ruin": 3.2, "fen": 1.6, "crag": 1.1, "ash": 0.03, "salt": 0.02},
	"tallgrass": {"meadow": 0.2, "heath": 0.32, "fen": 0.28, "ruin": 0.2, "glade": 0.09, "oldforest": 0.05},
	"flowers": {"meadow": 0.45, "heath": 0.2, "glade": 0.48, "ruin": 0.14, "oldforest": 0.015},
	"heather": {"heath": 0.42, "crag": 0.2, "meadow": 0.012, "ruin": 0.03},
	"fern": {"oldforest": 0.42, "glade": 0.16, "fen": 0.04, "ruin": 0.07, "meadow": 0.006},
	"shrub": {"oldforest": 0.075, "meadow": 0.01, "heath": 0.018, "ruin": 0.035, "glade": 0.022, "fen": 0.016, "crag": 0.016},
	"bramble": {"oldforest": 0.022, "ruin": 0.03, "fen": 0.005},
	"litter": {"oldforest": 0.22, "glade": 0.025, "ruin": 0.045, "meadow": 0.005},
	"moss": {"oldforest": 0.14, "fen": 0.1, "glade": 0.05, "crag": 0.04, "ruin": 0.04},
	"mushroom": {"oldforest": 0.035, "fen": 0.015, "glade": 0.012},
	"reeds": {"fen": 0.01},
	"cattail": {"fen": 0.004},
	"log": {"oldforest": 0.006, "fen": 0.003, "glade": 0.002},
	"stump": {"oldforest": 0.005, "fen": 0.004, "meadow": 0.001, "heath": 0.001, "ash": 0.001},
	"roots": {"oldforest": 0.008},
	# the new regions' own ground cover (no biome rate: LOOKS add them)
	"gorse": {}, "deadbush": {"salt": 0.006}, "ashdrift": {}, "cinders": {}, "lily": {}, "scaffold": {},
}

## Each new region's own look over its biome. Weighted by how far
## inside the region a spot is (_look_weight: full inside, gone 8 m out). Undergrowth rate =
## biome rate x mul + add; trees per 3.5 m candidate the same; `tint` colours the grassy kinds;
## `props` are RockKit pieces per m2 (_place_stones); `rows` plants orchard rows / a cypress avenue.
## Ideas: Enshrouded gives every region one strong ground read (ash shelves, heather uplands, reed
## water) by swapping the cover and its colour rather than adding more of it.
const LOOKS := {
	"quarry": {"tree_mul": {"oak": 0.0, "birch": 0.3, "pine": 0.35, "sapling": 0.35},
		"under_mul": {"grass": 0.62, "tallgrass": 0.7, "heather": 0.7, "flowers": 0.4, "fern": 0.45},
		"under_add": {"scaffold": 0.02, "moss": 0.02},      # (map audit: 0.006 left the quarry 0-3 scaffolds on a reshuffle of the stream; 15 Dec: 0.012 left it 1 after the Downs' land changed)
		"tint": Color(0.92, 0.9, 0.82), "props": {"rubble": 0.07, "block": 0.012}, "stone_mul": 1.6, "style": "granite"},
	"holds": {"tree_mul": {"oak": 0.12, "birch": 0.5, "pine": 0.2, "sapling": 0.15, "snag": 0.3},
		"under_mul": {"heather": 2.4, "grass": 2.3, "fern": 0.5, "litter": 0.4},
		"under_add": {"heather": 1.6, "flowers": 0.14, "gorse": 0.03, "mushroom": 0.01, "tallgrass": 0.08},
		"tint": Color(0.95, 0.92, 0.84)},
	"foundry": {"tree_mul": {"pine": 0.15, "sapling": 0.0, "birch": 0.0, "oak": 0.0}, "tree_add": {"snag": 0.04},
		"under_mul": {"grass": 0.6, "heather": 0.3},
		"under_add": {"grass": 0.45, "deadbush": 0.03, "cinders": 0.012, "ashdrift": 0.06, "tallgrass": 0.03},
		"tint": Color(0.5, 0.46, 0.42), "props": {"slag": 0.05}, "style": "ash"},
	"moor": {"tree_mul": {"oak": 0.0, "birch": 0.25, "pine": 0.25, "sapling": 0.3}, "tree_add": {"windtree": 0.2},
		"under_mul": {"grass": 0.92, "tallgrass": 0.9, "flowers": 0.45, "heather": 1.8, "shrub": 0.3},
		"under_add": {"gorse": 0.03, "moss": 0.02},
		"tint": Color(0.92, 0.88, 0.7), "props": {"cairn": 0.006}, "stone_mul": 1.6, "style": "granite"},
	"orchard": {"tree_mul": {"oak": 0.0, "birch": 0.1, "pine": 0.0, "sapling": 0.0, "snag": 0.6}, "rows": "fruit",
		"under_mul": {"heather": 0.3},
		"under_add": {"grass": 0.85, "tallgrass": 0.08, "ashdrift": 0.14, "cinders": 0.006, "stump": 0.004, "log": 0.0015, "litter": 0.03},
		"tint": Color(0.62, 0.6, 0.56)},
	"necropolis": {"tree_mul": {"oak": 0.15, "birch": 0.4, "pine": 0.2, "sapling": 0.2, "snag": 0.6}, "tree_add": {"yew": 0.3}, "rows": "cypress",
		"under_mul": {"grass": 1.65, "tallgrass": 2.0, "flowers": 0.5, "heather": 0.4, "moss": 1.8, "shrub": 0.4, "bramble": 1.4},   # mid-band against heath (2.15 / 2.6 sat on the ceiling: 2.9-3.8 /m2 as the yews' cover fell)
		"under_add": {},
		"tint": Color(0.8, 0.86, 0.8), "props": {"headstone": 0.006}, "stone_mul": 1.3, "style": "granite"},
	# the Ossuary's own ground (ossuary_ground.gd): thin pale turf gone to moss and bramble, black yews, bone dust
	"ossuary": {"tree_mul": {"oak": 0.05, "birch": 0.15, "pine": 0.1, "sapling": 0.1, "snag": 0.8}, "tree_add": {"yew": 0.32},
		"under_mul": {"grass": 0.8, "tallgrass": 0.55, "flowers": 0.12, "heather": 0.3, "moss": 1.6, "shrub": 0.5, "bramble": 1.8},
		"under_add": {"deadbush": 0.012, "ashdrift": 0.05},
		"tint": Color(0.82, 0.84, 0.76), "props": {"cairn": 0.004, "rubble": 0.02}, "stone_mul": 1.2, "style": "granite"},
	"mere": {"tree_mul": {"oak": 0.2, "birch": 0.6, "pine": 0.0, "sapling": 0.5}, "dead_willow": 0.85,
		"under_mul": {"grass": 0.34, "tallgrass": 0.7, "flowers": 0.5, "reeds": 2.2, "cattail": 2.2, "moss": 1.6},
		"under_add": {"lily": 0.35},
		"tint": Color(0.86, 0.94, 0.88)},
}


## Water at or beside (x, z) (RealmLand's water grid): the flora keeps its fen rules there. A hollow under the fen's
## level with no water in it (the Long Arches' dry valley, a crater's floor) grows as the ground round it.
## `gy`: the plant's own ground (30 Nov, flora_r34: the flora is placed on the cut collider before the ground is released as built,
## while RealmLand.in_water reads the design height, so a plant in a cut below the water inside a drawn cell passed): given, it is
## wet where a drawn cell's water stands over `gy` (each cell at its own level: a mere's or the Sorrow's, not the fen's). A caller
## with a margin passes its ground less the margin.
static func wet(x: float, z: float, gy := NAN) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(2.5, 0.0), Vector2(-2.5, 0.0), Vector2(0.0, 2.5), Vector2(0.0, -2.5)]:
		if is_nan(gy):
			if Land.in_water(x + o.x, z + o.y):
				return true
		elif Land.water_cell(x + o.x, z + o.y) and gy < Land.water_y_at(x + o.x, z + o.y):
			return true
	return false


## Where a reed or a cattail roots: beside drawn water, or in it no deeper than 0.6 m, its ground (`gy`) within a hand of that water's own
## level (a mere's or the Sorrow's, not the fen's). By the biome alone they stood on dry hills and drowned in the upper river.
static func shore(x: float, z: float, gy: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(2.5, 0.0), Vector2(-2.5, 0.0), Vector2(0.0, 2.5), Vector2(0.0, -2.5)]:
		if Land.water_cell(x + o.x, z + o.y):
			var over := gy - Land.water_y_at(x + o.x, z + o.y)
			if over > -0.6 and over < 0.35:
				return true
	return false


## A reed or a cattail (id "reeds_0", "cattail_0" ...) rooted under drawn water carries the water's depth over its root in its
## instance colour's alpha, as 1 + metres (every other plant's alpha is 1). flora_grass.gdshader draws none of it under the
## water's face: its blades come up out of the water one by one, and the water finds no card's straight foot to draw its contact
## line round. (14 Dec, the visual audit 10.)
## An ash drift ("ashdrift_0") is dimmed here too (15 Dec, the same audit's 19): its flakes are the floor atlas's palest texels
## under the floor material's 1.8x tint, so under the moon every drift was a white disc of pebbles on the dark ground. At 0.42
## it is grey ash that the eye finds second, after the embers in it. On the White Pans a drift is loose salt on the crust and
## keeps the crust's own value (0.72: at 0.42 the pans were spotted with dark blots, at 1 with white ones).
static func wet_col(col: Color, id: String, at: Vector3) -> Color:
	if id.begins_with("ashdrift"):
		var k := 0.72 if RealmLayout.PANS.grow(14.0).has_point(Vector2(at.x, at.z)) else 0.42
		return Color(col.r * k, col.g * k * 1.02, col.b * k * 1.09, col.a)
	if (id.begins_with("reeds") or id.begins_with("cattail")) and Land.water_cell(at.x, at.z):
		col.a = 1.0 + clampf(Land.water_y_at(at.x, at.z) - at.y, 0.0, 2.0)
	return col


## The world's edge on the west, east and south is a wall of cliff faces (RealmWayfinding.edges): a tree
## whose trunk or crown stands in that band grows through the rock.
static func on_edge_wall(at: Vector2, spread: float) -> bool:
	var bd := RealmLayout.BOUNDS
	var reach := 5.5 + spread * 0.3
	if at.y > bd.position.y + 32.0 and at.y < bd.end.y + 3.0:
		if absf(at.x - bd.position.x) < reach or absf(at.x - bd.end.x) < reach:
			return true
	return at.y > bd.end.y - reach and at.y < bd.end.y + 3.0


static var _walk_pts: PackedVector2Array = PackedVector2Array()


## Is this point on a walked route that is not a painted path? (The Fen postern's crest walk, site_fen.gd CREST,
## sampled every 2 m: a fallen log across it stopped the shortcut dead.) Logs, stumps and trees keep 5 m off it.
## (15 Dec: the approach from Hearthward's rift rim, WALK_FROM, is part of it: a thicket grew on that leg.)
const WALK_FROM := Vector2(24.0, 4.0)
static func on_walk_route(at: Vector2) -> bool:
	if at.x < WALK_FROM.x - 6.0 or at.x > 58.0 or at.y < -58.0 or at.y > WALK_FROM.y + 6.0:
		return false                                   # (the route's box: most of the Realm never walks the list)
	if _walk_pts.is_empty():
		var crest: Array = [WALK_FROM]
		crest.append_array((load("res://core/life/secrets/site_fen.gd") as GDScript).get_script_constant_map().get("CREST", []))
		for i in crest.size():
			var a: Vector2 = crest[i]
			_walk_pts.append(a)
			if i + 1 < crest.size():
				var b: Vector2 = crest[i + 1]
				var n := ceili(a.distance_to(b) / 2.0)
				for k in range(1, n):
					_walk_pts.append(a.lerp(b, float(k) / float(n)))
	for w in _walk_pts:
		if at.distance_to(w) < 5.0:
			return true
	return false


const CAMP_CLEAR := 7.0                 ## m: no trunk, root or log this near a foes' camp's middle (its ring and its tents)
const ROUND_CLEAR := 2.0                ## m: ... nor either side of a patrol's round
const FOE_CELL := 16.0
static var _foes := {}                  ## cell -> [[a, b, half width]] of the camps (a = b) and the patrols' legs


## Is `at` within `pad` of a foes' camp or of a patrol's round (EnemySpawner.REALM_CAMPS)? A camp set down
## in a wood was shoved up to 12 m off or dropped, and a round that met a trunk was cut short. For trees, logs and stumps.
static func foe_ground(at: Vector2, pad := 0.0) -> bool:
	if _foes.is_empty():
		for c: Dictionary in EnemySpawner.REALM_CAMPS:
			var m := Vector2((c.at as Vector3).x, (c.at as Vector3).z)
			_foe_seg(m, m, CAMP_CLEAR)
			var pts: Array = c.get("patrol", [])
			for i in pts.size():
				_foe_seg(pts[i], pts[(i + 1) % pts.size()], ROUND_CLEAR)
	for s: Array in _foes.get(Vector2i((at / FOE_CELL).floor()), []):
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, s[0], s[1])) < float(s[2]) + pad:
			return true
	return false


static func _foe_seg(a: Vector2, b: Vector2, w: float) -> void:
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(w + 3.0)                # (3: the widest pad asked)
	for cj in range(floori(r.position.y / FOE_CELL), floori(r.end.y / FOE_CELL) + 1):
		for ci in range(floori(r.position.x / FOE_CELL), floori(r.end.x / FOE_CELL) + 1):
			var key := Vector2i(ci, cj)
			if not _foes.has(key):
				_foes[key] = []
			(_foes[key] as Array).append([a, b, w])


## `mark` called with every camp's middle (realm_flora.gd: the bare ground its tents are set down on).
static func foe_camps(mark: Callable) -> void:
	for c: Dictionary in EnemySpawner.REALM_CAMPS:
		mark.call(Vector2((c.at as Vector3).x, (c.at as Vector3).z))
