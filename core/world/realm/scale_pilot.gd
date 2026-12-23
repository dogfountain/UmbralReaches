extends RefCounted
## The scale pilot (Luke, 13 Nov 2026: "the world should be more to the scale of wow, objects must be massive").
## One region, Weirford and its approach from the March Wall's west gate, built at World-of-Warcraft-like
## proportions so the idea can be judged in the game. The map is no larger and the wanderer is her own size:
## things are bigger beside her, in three tiers.
##   architecture   the inn, smithy, cottages, stables and watch hut (ARCH per building: a scale about the building's
##                  foot, plus taller walls and doors), the mill (MILL), the bridge (BRIDGE: half as wide again, its
##                  length and its low parapet kept), the west gatehouse and the wall beside it (wall_k)
##   flora          trees and rocks on that ground (FLORA wide, FLORA_Y tall: thicker for their height), fewer (FLORA_KEEP)
##   props          what she uses or stands beside: lanterns, the well, stalls, benches, barrels, chests, lamps (PROP)
## Every reader asks this file for its number, and for where a thing of the old plan stands in the new one (xz):
## the bigger buildings do not fit the old plots, so the town is re-planned inside the same ground.
## `-- --no-scale-pilot` builds the Realm as it was (before / after stills, perf A/B).
## Pure data and maths; no class_name: preload by path.

const RECT := Rect2(-344.0, 46.5, 102.0, 80.0)      ## the pilot's ground: x -344..-242, z 46.5..126.5 (1.5x spread: rigid, by the Weirford fire's shift)
const EDGE := 14.0                                  ## flora eases back to its own size over this margin
const FLORA := 2.6                                  ## huge (Luke, 14 Nov: "make the trees huge ... more dense"; were 2.0 / 1.8 / 0.5)
const FLORA_Y := 2.4
const FLORA_KEEP := 0.72
const STONE := 1.45
const PROP := 1.25
const CHUNK := 1.4                                  ## masonry, boards and slates are this much coarser on scaled buildings
const WALL := 1.4                                   ## the gatehouse, and the wall at the gate
const WALL_REACH := 44.0                            ## the wall is back to its own size this far along it from the gate
const GATE_Z := 87.5                                  ## the west March gate's z (RealmLayout.MARCH_GATES[0].y: the gatehouse is built there; 84, the plain spread of 67, eased the wall 3.5 m north of it)

## id -> the pilot's plot and proportions (realm_pois_west_marches.gd BLD holds the design): at, s (scale about the
## foot), h (wall height, design metres), door_h, door_w.
const ARCH := {
	"inn": {"at": Vector2(-279.0, 73.5), "s": 1.6, "h": 3.9, "door_h": 3.2, "door_w": 1.9},
	"smithy": {"at": Vector2(-273.0, 96.9), "s": 1.5, "h": 3.4},
	# the cottages leave the street (the inn and the smithy fill it): one faces the fire across the square's south side
	# (turned about), one stands behind the smithy. North-east of the inn the ridge is too steep for a house this size.
	"cot_a": {"at": Vector2(-297.0, 113.5), "s": 1.5, "h": 3.1, "door_h": 2.75, "door_w": 1.5, "yaw": PI, "flip": true},
	"cot_b": {"at": Vector2(-267.5, 111.0), "s": 1.5, "h": 3.1, "door_h": 2.75, "door_w": 1.5},
	# the stables turn about (they open west now, onto the ground south of the square): the old plot's south end, half as
	# long again, ran into the siege earthwork's ditch and the whole building sat a metre down in it
	"stables": {"at": Vector2(-279.5, 113.0), "s": 1.45, "h": 3.4, "yaw": -PI * 0.5, "flip": true},
	"watch_hut": {"at": Vector2(-338.0, 74.0), "s": 1.5, "h": 3.0, "door_h": 2.7, "door_w": 1.5},
	"mill_house": {"at": Vector2(-323.86, 75.7), "s": 1.45},         # the mill's levelled pad (MILL_AT + the house's -14.5 * MILL)
}
## The old plots (BLD at / size / yaw as built before the pilot): what xz() maps from.
const OLD := {
	"inn": [Vector2(-284.0, 76.5), Vector2(13.0, 9.0)], "smithy": [Vector2(-272.0, 95.5), Vector2(8.0, 6.0)],
	"cot_a": [Vector2(-263.0, 79.5), Vector2(6.5, 5.0)], "cot_b": [Vector2(-256.0, 94.5), Vector2(6.0, 5.0)],
	"stables": [Vector2(-294.0, 112.5), Vector2(7.0, 12.0)], "watch_hut": [Vector2(-328.0, 81.5), Vector2(5.0, 4.0)],
}
## The mill (r37_mill.glb, origin on the weir's line): its old origin, the new one and its scale. The wheel's
## water side stays where it was; the house grows west and north, clear of the wider bridge.
const MILL_OLD := Vector2(-305.0, 78.5)
const MILL_AT := Vector2(-302.83, 75.7)
const MILL := 1.45
## The bridge (r37_bridge.glb, centred): half as wide again. Its length is the river's and stays (a longer deck
## shut the weir track's mouth at its east end), and the parapet stays at the wanderer's waist.
const BRIDGE_C := Vector2(-306.0, 86.1)
const BRIDGE := Vector3(1.0, 1.05, 1.5)
## The square: its old disc and the new one (the fire, the well, the bench and the market move with it).
const SQUARE_OLD := [Vector2(-291.0, 91.5), 11.5]
const SQUARE := [Vector2(-290.5, 96.5), 13.0]
const STALL := Vector2(-282.5, 92.1)                ## the engineer's stall keeps its corner by the street
## The street lanterns (x, z, facing): two at each end of the wider bridge, one in the square.
const LANTERNS := [Vector3(-291.2, 81.4, PI), Vector3(-292.6, 90.9, 0.0), Vector3(-297.9, 96.5, 0.0), Vector3(-321.0, 82.5, PI), Vector3(-320.6, 90.9, 0.0)]

static var _on := -1


## False under `-- --no-scale-pilot`: every factor is 1 and xz() returns its argument.
static func on() -> bool:
	if _on < 0:
		_on = 0 if "--no-scale-pilot" in OS.get_cmdline_user_args() else 1
	return _on == 1


## A building's effective definition: the design `d` (BLD) with the pilot's plot and proportions, and "s".
static func bld(id: String, d: Dictionary) -> Dictionary:
	if not on() or not ARCH.has(id):
		return d
	var out := d.duplicate()
	out.merge(ARCH[id], true)
	return out


static func prop() -> float:
	return PROP if on() else 1.0


## 0..1: how far inside the pilot's ground (eased over EDGE).
static func weight(x: float, z: float) -> float:
	if not on():
		return 0.0
	var dx := minf(x - RECT.position.x, RECT.end.x - x)
	var dz := minf(z - RECT.position.y, RECT.end.y - z)
	return smoothstep(0.0, EDGE, minf(dx, dz))


## The flora's weight at (x, z): 1 over the whole Realm (Luke, 13 Nov 2026: "the world should feel like wow, you should
## feel very small in it ... making massive trees is needed"): every wood grows fewer, bigger trees and boulders, and
## the crowns stand well over the wanderer's head. 0 under `-- --no-scale-pilot`.
static func flora_w(_x: float, _z: float) -> float:
	return 1.0 if on() else 0.0


## Species whose height grows less than the rest (wide, tall): a willow 1.8x as tall was a curtain wall with no crown,
## a green hedge; wide and only somewhat taller it keeps its dome and the fall of its strands.
const SPECIES := {"willow": Vector2(2.4, 1.6)}


## A tree's extra scale at (x, z): (wide, tall).
static func tree(x: float, z: float, sp := "") -> Vector2:
	var w := flora_w(x, z)
	var k: Vector2 = SPECIES.get(sp, Vector2(FLORA, FLORA_Y))
	return Vector2(lerpf(1.0, k.x, w), lerpf(1.0, k.y, w))


## The low growth's size against its meshes' own (per kind).
## (Luke, 14 Nov: "the grass and flora is way too big": grass stood to the knee and tall grass to the waist, ferns and
## shrubs were scaled up with the trees. The floor of a wood is small under huge trees: that is what makes them huge.)
const UNDER := {"grass": 0.55, "tallgrass": 0.6, "flowers": 0.65, "heather": 0.7, "fern": 0.7, "shrub": 0.75, "gorse": 0.8,
	"deadbush": 0.8, "bramble": 0.75, "reeds": 0.75, "cattail": 0.75, "glowcap": 0.8, "mushroom": 0.8}


## More of the low growth that fills a wood's floor (per m2, over the biome tables): the landscape denser.
const UNDER_MORE := {"shrub": 1.6, "fern": 1.5, "gorse": 1.4, "deadbush": 1.3, "tallgrass": 1.25, "heather": 1.2, "bramble": 1.2, "reeds": 1.2}


static func under_more(sp: String) -> float:
	return float(UNDER_MORE.get(sp, 1.0)) if on() else 1.0


static func under(sp: String) -> float:
	return float(UNDER.get(sp, 1.0)) if on() else 1.0


static func stone(x: float, z: float) -> float:
	return lerpf(1.0, STONE, flora_w(x, z))


## Fewer but bigger: is the plant at (x, z) kept? A hash of the spot, so no random stream is drawn from.
static func keeps(x: float, z: float) -> bool:
	var w := flora_w(x, z)
	if w <= 0.0:
		return true
	var h := float(absi(hash(Vector2i(roundi(x * 16.0), roundi(z * 16.0)))) % 10000) / 10000.0
	return h < lerpf(1.0, FLORA_KEEP, w)


## The March Wall's scale (height and thickness) at z on the west side: WALL at the gate, 1 from WALL_REACH on.
static func wall_k(side: int, z: float) -> float:
	if not on() or side > 0:
		return 1.0
	return lerpf(WALL, 1.0, smoothstep(14.0, WALL_REACH, absf(z - GATE_Z)))


## A point of the mill's old ground (xz) in the new plan.
static func mill_xz(v: Vector2) -> Vector2:
	return MILL_AT + (v - MILL_OLD) * MILL if on() else v


## Where a point of the old town plan (xz) stands in the pilot's plan: inside a building's old plot (and a doorstep
## round it) it moves and spreads with the building, on the bridge with the deck, at the mill with the mill, in the
## square with the square. Anywhere else it stays.
static func xz(v: Vector2) -> Vector2:
	if not on():
		return v
	for id: String in OLD:
		var o: Array = OLD[id]
		var c: Vector2 = o[0]
		var half: Vector2 = (o[1] as Vector2) * 0.5 + Vector2(2.6, 2.6)
		if absf(v.x - c.x) <= half.x and absf(v.y - c.y) <= half.y:
			var a: Dictionary = ARCH[id]
			return (a.at as Vector2) + (v - c) * float(a.s) * (-1.0 if bool(a.get("flip", false)) else 1.0)
	if absf(v.x - BRIDGE_C.x) <= 14.6 and absf(v.y - BRIDGE_C.y) <= 4.4:
		return BRIDGE_C + Vector2((v.x - BRIDGE_C.x) * BRIDGE.x, (v.y - BRIDGE_C.y) * BRIDGE.z)
	if v.x > -327.5 and v.x < -309.0 and v.y > 70.5 and v.y < 85.1:
		return mill_xz(v)
	var sc: Vector2 = SQUARE_OLD[0]
	if v.distance_to(sc) <= float(SQUARE_OLD[1]) + 0.5:
		return (SQUARE[0] as Vector2) + (v - sc) * (float(SQUARE[1]) / float(SQUARE_OLD[1]))
	return v


## A facing (xz) authored at old point `at`: turned about with a building that was (the horse still looks at its stable).
static func dir(at: Vector2, d: Vector2) -> Vector2:
	if on():
		for id: String in OLD:
			var o: Array = OLD[id]
			var half: Vector2 = (o[1] as Vector2) * 0.5 + Vector2(2.6, 2.6)
			if bool((ARCH[id] as Dictionary).get("flip", false)) and absf(at.x - (o[0] as Vector2).x) <= half.x and absf(at.y - (o[0] as Vector2).y) <= half.y:
				return -d
	return d


# --- Hearthward (14 Nov: the village at the spawn, same proportions as Weirford) -------------------------
## Its five modelled cottages grow about their own centres (lore/cottage.gd takes the factor from hw_scale; Maud's
## also moves, off the new market's back), and every old point of the village plan near one goes with it
## (hw_xz): the walk nodes, the lamplighter's posts, the faces in the routines. HW_POINTS are the points set by
## hand: a doorstep clear of a longer eave, a lamp moved off a stall, the notice board's new place.
const HW := {
	"hw_maud": {"old": Vector2(-17.0, 42.0), "at": Vector2(-20.5, 44.0), "s": 1.45, "half": Vector2(3.3, 2.5)},
	"hw_reed": {"old": Vector2(22.0, 42.0), "at": Vector2(22.0, 45.0), "s": 1.45, "half": Vector2(3.2, 2.5)},       # (3 m south of its old plot: its front steps ran into the Keg's back wall)
	"hw_south": {"old": Vector2(-15.0, 64.0), "at": Vector2(-17.5, 69.0), "s": 1.45, "half": Vector2(3.0, 2.4)},       # (2.5 m west: necropolis_way's meander brushed its east eave at -15)
	"hw_harrow": {"old": Vector2(-19.0, 13.0), "at": Vector2(-17.0, 11.5), "s": 1.4, "half": Vector2(3.1, 2.4)},
	"hw_cobb": {"old": Vector2(-33.0, 37.5), "at": Vector2(-33.0, 37.5), "s": 1.4, "half": Vector2(3.5, 2.7)},
	# Edda's forge is no cottage (nothing asks hw_scale for it): its stations and walk nodes go out about its old centre
	"hw_forge": {"old": Vector2(11.0, 60.0), "at": Vector2(11.0, 60.0), "s": 1.25, "half": Vector2(3.4, 2.6)},
}
const HW_POINTS := {
	Vector2(-11.8, 37.4): Vector2(-9.9, 36.6),        # lamp_maud: off the stalls' front
	Vector2(-1.0, 43.5): Vector2(-2.0, 41.6),         # green_n: off the gate's west pier
	Vector2(-4.0, 43.9): Vector2(-5.8, 41.9),         # the notice node, in front of the board
	Vector2(-5.5, 45.5): Vector2(-6.6, 43.3),         # the notice board itself (the villagers face it), against the gate's wall, 10 m off the brazier
	Vector2(19.6, 37.3): Vector2(17.0, 37.0),         # lamp_reed: between the tavern's south wall and the Reeds' eave
	Vector2(24.5, 37.3): Vector2(27.8, 36.6), Vector2(28.2, 39.0): Vector2(28.0, 46.5),
	Vector2(28.0, 44.2): Vector2(31.2, 46.5), Vector2(30.4, 46.4): Vector2(33.4, 47.4),      # the Reeds' garden and grave, east of the wider house: the lane runs down its west side to the garden gate
	Vector2(-13.6, 16.6): Vector2(-11.0, 18.2),      # the Harrows' doorstep, in front of the wider house
	Vector2(-8.8, 61.0): Vector2(-8.4, 60.8),         # Col's block: clear of the Wrights' bigger front corner
}


static func hw_scale(site: String) -> float:
	return float((HW[site] as Dictionary).s) if on() and HW.has(site) else 1.0


## Where a Hearthward cottage stands (its old centre when the pilot is off).
static func hw_at(site: String, old: Vector2) -> Vector2:
	return (HW[site] as Dictionary).at if on() and HW.has(site) else old


## A point of Hearthward's old plan in the new one.
static func hw_xz(v: Vector2) -> Vector2:
	if not on():
		return v
	if HW_POINTS.has(v):
		return HW_POINTS[v]
	for id: String in HW:
		var d: Dictionary = HW[id]
		var half: Vector2 = d.half
		var o: Vector2 = d.old
		if v.distance_to(o) <= half.length() + 2.8:
			return (d.at as Vector2) + (v - o) * float(d.s)
	return v


# --- the scaled kit ------------------------------------------------------------------------------------

## Coarser copies of the building materials (world-triplanar: a scaled wall keeps sharp texture but its courses
## would stay the size they were; these tile CHUNK times wider, so the stone and boards grow with the building).
const COARSE := {"r37_wall": "r37p_wall", "r37_board": "r37p_board", "stone": "r37p_stone", "slate": "r37p_slate",
	"wood": "r37p_wood", "ruin": "r37p_ruin", "r37_plaster": "r37p_plaster"}


static func ensure_mats() -> void:
	if OssKit._mats.has("r37p_wall"):
		return
	for key: String in COARSE:
		var base := OssKit.mat(key) as StandardMaterial3D
		if base == null:
			continue
		var m := base.duplicate() as StandardMaterial3D
		m.uv1_scale = base.uv1_scale / CHUNK
		OssKit._mats[String(COARSE[key])] = m


## An OssKit that builds everything `s` times bigger about `origin` (positions and sizes, so the colliders,
## floors and steps it makes are the scaled ones), in the coarser materials. s = 1: an OssKit.
class SKit extends OssKit:
	var origin := Vector3.ZERO
	var to := Vector3.ZERO           ## where `origin` stands once built (the mill moves as it grows)
	var s := 1.0
	var coarse := false

	func at(o: Vector3, k: float, chunky := true) -> void:
		origin = o
		to = o
		s = k
		coarse = chunky and k > 1.01

	func box(key: String, c: Vector3, size: Vector3, b := Basis.IDENTITY, solid := true, shade := 1.0) -> void:
		if coarse and COARSE.has(key):
			key = COARSE[key]
		super.box(key, to + (c - origin) * s, size * s, b, solid, shade)


# --- East: Saltmarket and the White Pans (Luke, 14 Nov: "you should feel very small in it") ------------------------
## The same proportions on the east side: Saltmarket's houses at 1.5x about their foot (taller doors with them: the
## hamlet models are 3.2 m to the eaves, 4.8 here), the works' hall at 1.5x, props at PROP, and the White Pans' new
## pieces (r37e_works.glb, modelled at size). Readers: realm_pois_east_saltmarket.gd (houses, yard, people's nodes),
## realm_pois_east_works.gd (the works), dress_zones.gd (the square and its lanes).
const SM_C := Vector2(323.0, 127.5)                   ## the hamlet's pad (realm_pois_east_marches.gd POIS "saltmarket")
const SM_SQUARE := [Vector2(325.0, 130.5), 18.0]      ## the yard's paving: it was [Vector2(324.0, 129.5), 14.5]
const SM_SQUARE_OLD := [Vector2(324.0, 129.5), 14.5]
const SM_K := 1.5
## id -> its size (w x d, the model's), door x, and where it stood before (offset from SM_C, yaw degrees) and stands now
## (foot, yaw degrees): each faces the yard. The stall's "w x d" is its footprint.
const SM_HOUSES := {
	"House_A": {"w": 7.0, "d": 5.0, "dx": 0.6, "old": [Vector2(-12, -6), 90.0], "at": Vector2(306.0, 122.0), "yaw": 66.0},
	"House_B": {"w": 6.0, "d": 4.6, "dx": -0.8, "old": [Vector2(-12, 10), 90.0], "at": Vector2(307.0, 139.0), "yaw": 112.0},
	"House_C": {"w": 8.0, "d": 5.6, "dx": 0.0, "old": [Vector2(13, -10), -90.0], "at": Vector2(344.0, 121.0), "yaw": -62.0},
	"Drying_Shed": {"w": 8.2, "d": 4.6, "dx": 0.0, "old": [Vector2(14, 10), 90.0], "at": Vector2(345.0, 136.5), "yaw": -100.0},
	"Stall": {"w": 3.4, "d": 3.8, "dx": 0.0, "old": [Vector2(8, 10), 180.0], "at": Vector2(331.5, 144.5), "yaw": 195.0},
}
## The Brine Road and the works (the salt track straight at x ROAD_X 318, the spine along x SPINE_X 323.2, the pump tower at its end).
const ROAD_X := 318.0
const ROAD_Z1 := 253.5
const SPINE_X := 323.2
## z from .. to where the east kerb stays open: the boiling house's forecourt. (30 Nov: it was (253, 233.5), a from past
## the to, so the kerb never opened; the from is now the hall's north end, WORKS_HALL.y - 8 m x WORKS_HALL_K.)
const FORECOURT := Vector2(211.5, 233.5)
const TOWER := Vector2(332.0, 245.5)
const FIELD_A_Z := 194.5                             ## the channel down the gap between each pan field's two rows
const FIELD_B_Z := 265.2
const WORKS_HALL := Vector2(342.0, 223.5)
const WORKS_HALL_K := 1.5
const WORKS_HALL_OLD := Vector2(340.0, 221.5)
const DERRICKS := [Vector3(332.0, 207.5, PI), Vector3(352.0, 207.5, PI), Vector3(332.0, 254.5, 0.0)]       ## x, z, yaw
const DERRICK_OLD := [Vector3(337.0, 231.5, PI * 0.5), Vector3(337.0, 241.5, PI * 0.5), Vector3(355.0, 241.5, PI * 1.5)]
const DERRICK_K := 1.3
## The salt sheds (x, z, yaw): doors toward the Road (the west one) and the forecourt's south (the east one).
## (The east one stands 4.5 m off the pump tower's base with its porch out; its door is the full 4.6 m clear.)
const WORKS_SHEDS := [Vector3(301.0, 187.0, PI * 0.5), Vector3(355.5, 250.0, -PI * 0.5)]
## Placed things (kind = a mesh of r37e_works.glb): [x, z, yaw].
const WORKS_PROPS := {
	"Salt_Cart": [Vector3(328.0, 216.5, -0.4), Vector3(330.0, 233.5, 0.5), Vector3(311.0, 256.0, 1.9)],
	"Sledge": [Vector3(332.0, 225.5, 1.8), Vector3(309.5, 180.0, 0.3)],
	"Block_Stack": [Vector3(334.2, 214.0, PI * 0.5), Vector3(334.2, 228.5, PI * 0.5), Vector3(337.4, 257.0, 0.0)],
	"Salt_Mound": [Vector3(354.0, 219.3, 0.4), Vector3(353.5, 233.5, 2.0), Vector3(287.3, 187.5, 0.5)],
	"Salt_Bin": [Vector3(342.0, 240.5, PI)],
	"Drying_Rack": [Vector3(311.3, 204.5, PI * 0.5), Vector3(311.3, 218.5, PI * 0.5), Vector3(311.3, 232.5, PI * 0.5),
		Vector3(284.0, 250.5, 0.0), Vector3(297.5, 250.5, 0.0), Vector3(284.0, 256.5, 0.0), Vector3(297.5, 256.5, 0.0)],
}


## A hamlet building's plan: {at (foot), yaw (radians), s (scale), w, d, dx}. Before the pilot: the old plot, scale 1.
static func sm_house(id: String) -> Dictionary:
	var h: Dictionary = SM_HOUSES[id]
	if on():
		return {"at": h.at, "yaw": deg_to_rad(float(h.yaw)), "s": SM_K, "w": h.w, "d": h.d, "dx": h.dx}
	var o: Array = h.old
	return {"at": SM_C + (o[0] as Vector2), "yaw": deg_to_rad(float(o[1])), "s": 1.0, "w": h.w, "d": h.d, "dx": h.dx}


## A point in a hamlet building's frame (x across, z out of the door side), in the world's xz.
static func sm_local(id: String, x: float, z: float) -> Vector2:
	var h := sm_house(id)
	var a: float = h.yaw
	var s: float = h.s
	return (h.at as Vector2) + Vector2(x * cos(a) + z * sin(a), -x * sin(a) + z * cos(a)) * s


## Where a building's door lets onto the yard.
static func sm_door(id: String) -> Vector2:
	var h := sm_house(id)
	return sm_local(id, float(h.dx), float(h.d) * 0.5 + 1.7)


static func sm_square() -> Array:
	return SM_SQUARE if on() else SM_SQUARE_OLD


## The yard's worn lanes (polylines in the world's xz): the fire to each door, and the road to the fire.
static func sm_lanes() -> Array:
	var f := Vector2(325.2, 131.1)
	var out: Array = [[f, Vector2(322.0, 124.5), Vector2(321.0, 116.5)], [f, Vector2(322.0, 137.5), Vector2(321.0, 146.5)]]
	for id: String in ["House_A", "House_B", "House_C", "Drying_Shed", "Stall"]:
		out.append([f, sm_door(id)])
	return out
