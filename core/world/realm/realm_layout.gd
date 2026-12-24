class_name RealmLayout
extends RefCounted
## THE CONTRACT for the redesigned zone ("the Realm"). Every module places against these
## numbers and this macro height. Change a value here only by agreement (it moves everyone). Metres, +Y up.
##
## `macro_height(x, z)` is the designed landform (no small detail). RealmLand turns it into the
## terrain mesh (adding detail noise, path carving and site stamps); everyone else asks
## `RealmLayout.ground(space, x, z)` once the terrain exists, or `macro_height()` before it does.

const PathIndex := preload("res://core/world/realm/path_index.gd")

## doubled again (docs/r37_expansion.md), then again (docs/far_reaches.md: the Far Reaches round the Marches,
## RealmReaches). The old Realm (x -155..155, z -150..175) is OLD_BOUNDS; the Marches' RealmReaches.MARCH_BOUNDS.
const BOUNDS := Rect2(-555.0, -241.5, 1110.0, 822.0)        ## playable xz: x -555..555, z -241.5..580.5, 1110 x 822 m (the 24 Nov spread); r37: 520 x 390, r34: 310 x 325
const OLD_BOUNDS := Rect2(-232.5, -241.5, 465.0, 487.5)    ## the r34 Realm, inside the March Wall
const OUTER := Rect2(-693.0, -376.5, 1386.0, 1098.0)         ## terrain extent incl. the horizon ring (4 m lattice)
const LAVA_Y := -15.5                                       ## the Ashen Rift's lava sheet (LavaWorks; the burn round it: rift/scorch.gd)

## THE SPREAD (Luke, 24 Nov: "the world should be 1.5x in size but with the same amount of everything ... a location should feel
## like a distance from another"; docs/world_aaa/basis.md). Every place's world anchor moved out from Hearthward by SPREAD (the
## authored numbers in this file and the place builders were rewritten: tools/spread_coords.py); what a place holds keeps its
## size. The LAND is the old landform (land_q/layout_q.gd, frozen) asked at unsp(p): the hills, valleys and waters stretch 1.5x
## at the same heights. Inside a LAND_FRAME (a place whose buildings are fitted to its ground: Hearthward, the Well, the siege
## lines, the quarry, the raid floors, the Spire's bluff, the Ossuary's pit, the endgame) the land is that place's old ground,
## moved with it unstretched, eased into the stretched land over the frame's blend. What was BUILT into a place's ground (its pit, raid
## floor, crater, rings) is laid in its own frame alone, and the Sorrow is carved last, on its live line (river_shape).
const SPREAD := 1.5
const PIVOT := Vector2(0.0, 33.0)                         ## the spawn brazier: Hearthward stays where it was
const LQ := preload("res://core/world/realm/land_q/layout_q.gd")
const ENDGAME_OLD_O2 := Vector2(310.0, 0.0)               ## Endgame.O2 before the spread (the frozen land's endgame)

static func sp2(v: Vector2) -> Vector2:
	return PIVOT + (v - PIVOT) * SPREAD


static func unsp2(v: Vector2) -> Vector2:
	return PIVOT + (v - PIVOT) / SPREAD


static func sp3(v: Vector3) -> Vector3:
	var q := sp2(Vector2(v.x, v.z))
	return Vector3(q.x, v.y, q.y)


## Where a point of the old (pre-spread) Realm stands now: inside a place's frame it moved rigidly with the place, anywhere else
## it spread (the rule tools/spread_coords.py applied to the authored numbers; Travel maps an old save's points with it).
static func moved3(p: Vector3) -> Vector3:
	var q := moved2(Vector2(p.x, p.z))
	return Vector3(q.x, p.y, q.y)


static func moved2(p: Vector2) -> Vector2:
	for f: Array in _PLACE_FRAMES:
		if p.distance_to(f[0]) <= float(f[1]):
			var nc: Vector2 = f[2] if f[2] != Vector2.INF else sp2(f[0])
			return p + (nc - (f[0] as Vector2))
	return sp2(p)
## [old centre, radius, new centre (INF: sp2 of the old)], checked in order (the Glade before Hearthward): spread_coords.py FRAMES
const _PLACE_FRAMES := [
	[Vector2(-28.0, 32.0), 16.0, Vector2.INF], [Vector2(0.0, 33.0), 30.0, Vector2(0.0, 33.0)],
	[Vector2(72.0, 204.0), 34.0, Vector2.INF], [Vector2(-206.0, 148.0), 54.0, Vector2.INF], [Vector2(-127.0, -104.0), 54.0, Vector2.INF],
	[Vector2(-86.0, -24.0), 62.0, Vector2.INF], [Vector2(214.0, -132.0), 50.0, Vector2.INF], [Vector2(242.0, 6.0), 22.0, Vector2.INF],
	[Vector2(-9.0, 169.0), 72.0, Vector2(-46.0, 228.0)],
	[Vector2(-196.0, 74.0), 55.0, Vector2(-294.0, 94.5)], [Vector2(218.0, 98.0), 28.0, Vector2(327.0, 130.5)],
	[Vector2(225.0, 160.0), 48.0, Vector2(331.0, 227.5)], [Vector2(-72.0, 52.0), 28.0, Vector2.INF],
	[Vector2(-316.0, 302.0), 50.0, Vector2(-474.0, 436.5)], [Vector2(-146.0, 292.0), 55.0, Vector2(-219.0, 421.5)],
	[Vector2(318.5, 55.5), 60.0, Vector2(477.75, 66.75)], [Vector2(-207.0, -18.0), 45.0, Vector2(-310.5, -43.5)],
	[Vector2(178.0, 146.0), 40.0, Vector2.INF],
]


## How far the Ossuary's frame moved (its live ORIGIN against where it stood): the frozen land's pit asks the live frame.
static func oss_delta() -> Vector2:
	return Vector2(OssFrame.ORIGIN.x, OssFrame.ORIGIN.z) - Vector2(-74.0, 151.0)


## [old centre, new centre (Vector2.INF: sp2 of the old), radius, blend, id]: inside radius the land is the old ground round the
## old centre, moved to the new one; over the blend it eases into the stretched land. The id is whose built ground is laid there
## (land_q/layout_q.gd `own`).
static func _frames() -> Array:
	if not _fr.is_empty():
		return _fr
	var eg_old := Vector2(310.0, -60.0)                   # the endgame's middle (the rift, the threshold, the crossing, the summit)
	_fr = [
		# the endgame first: a later frame wins where frames overlap, and the endgame's wide frame covered the old Spire's bluff
		[eg_old, eg_old + (Endgame.O2 - ENDGAME_OLD_O2), 112.0, 24.0, "endgame"],             # the endgame, moved whole with Endgame.O
		[PIVOT, PIVOT, 40.0, 26.0, "hearth"],                         # Hearthward's ground as it was (its basin; placement's own frame is 30 m)
		[Vector2(72.0, 204.0), Vector2.INF, 34.0, 18.0, "well"],    # the Well of Echoes: its rim, descent and slabs fit its sinkhole
		[Vector2(-206.0, 148.0), Vector2.INF, 54.0, 16.0, "siege"],  # the siege lines round the fallen Hierarch (banks, ditches, palisade)
		[Vector2(-127.0, -104.0), Vector2.INF, 54.0, 16.0, "quarry"], # the Saints' Quarry: its benches carry the crane and the winch
		[Vector2(-86.0, -24.0), Vector2.INF, 62.0, 16.0, "henge"],   # Thorn Henge's raid floor and its hill's crown
		[Vector2(214.0, -132.0), Vector2.INF, 50.0, 16.0, "anchorhold"],  # the Anchorhold's terrace cut into the Crowns
		[Vector2(242.0, 6.0), Vector2.INF, 22.0, 14.0, "spire"],     # the Lamplighters' Spire's bluff
		[Vector2(-9.0, 169.0) , Vector2(-9.0, 169.0) + oss_delta(), 72.0, 16.0, "ossuary"],   # the Ossuary's pit and lips (moves with its frame)
		# the towns the sweep moved rigidly (docs/world_aaa/spread_log.md): their buildings stand on their own old ground
		[Vector2(-196.0, 74.0), Vector2(-294.0, 94.5), 55.0, 16.0, "weirford"],       # Weirford (its weir, bridge and mill on the Sorrow)
		[Vector2(218.0, 98.0), Vector2(327.0, 130.5), 28.0, 12.0, "saltmarket"],        # the Saltmarket hamlet
		[Vector2(225.0, 160.0), Vector2(331.0, 227.5), 48.0, 14.0, "saltworks"],       # the Salt-Works
		[Vector2(-72.0, 52.0), Vector2.INF, 28.0, 12.0, "chapel"],                  # the Chapel of the First Kindling
		[Vector2(-316.0, 302.0), Vector2(-474.0, 436.5), 50.0, 16.0, "reedholm"],     # Reedholm
		[Vector2(-146.0, 292.0), Vector2(-219.0, 421.5), 55.0, 16.0, "fallowmere"],     # Fallowmere
		[Vector2(318.5, 55.5), Vector2(477.75, 66.75), 60.0, 16.0, "lastlight"],       # Lastlight
		[Vector2(-207.0, -18.0), Vector2(-310.5, -43.5), 45.0, 14.0, "upfalls"],     # the Upward Falls
		[Vector2(178.0, 146.0), Vector2.INF, 40.0, 14.0, "starcrater"],                 # the Star Crater
		[Vector2(350.0, 102.0), Vector2.INF, 37.0, 10.0, "bellfall"],                 # the Bellfall's crater, at its own size (RealmReaches.CRATER_R)
	]
	for f: Array in _fr:
		if f[1] == Vector2.INF:
			f[1] = sp2(f[0])
	return _fr
static var _fr: Array = []


## The land at a real point, before the river and the landmarks: the stretched old land, with each frame's own ground eased in.
enum { DRY, DETAIL, FINAL, WATER }               ## macro_dry, post_detail(h), final_shape(h), water_level_at (NAN: no standing water)
static func _land(kind: int, x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var v := _land_q(kind, unsp2(p), h, "")
	# the frames over p, eased in shallowest first so the one p stands deepest in (its distance over its reach) is laid last and
	# wins: the Spire inside the endgame's wide frame, the Salt-Works beside the Star Crater (most points: none; a few: two)
	var fs := _frames()
	var i1 := -1
	var k1 := 0.0
	var rest = null                                   # [key, index] past the first hit, made only where frames overlap
	for i in fs.size():
		var f: Array = fs[i]
		var d := p.distance_to(f[1])
		if d >= float(f[2]) + float(f[3]):
			continue
		var k := d / (float(f[2]) + float(f[3]))
		if i1 < 0:
			i1 = i
			k1 = k
		else:
			if rest == null:
				rest = [[k1, i1]]
			rest.append([k, i])
	if rest != null:
		rest.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
		for e: Array in rest:
			v = _land_frame(kind, fs[int(e[1])], p, v, h)
	elif i1 >= 0:
		v = _land_frame(kind, fs[i1], p, v, h)
	return v


## How much of a frame's own ground p has: 1 inside its radius, easing to 0 over the blend.
static func _frame_w(f: Array, p: Vector2) -> float:
	return 1.0 - smoothstep(float(f[2]), float(f[2]) + float(f[3]), p.distance_to(f[1]))


## One frame's own ground eased into v at p: inside its radius it is the old ground round the old centre, over the blend a lerp. A
## water level is never between two (a lerp of two levels stood as a flight of ledges in the water): the nearer ground's holds.
static func _land_frame(kind: int, f: Array, p: Vector2, v: float, h: float) -> float:
	var w := _frame_w(f, p)
	var vl := _land_q(kind, (f[0] as Vector2) + (p - (f[1] as Vector2)), h, f[4])
	if kind == WATER:
		return vl if w >= 0.5 else v
	return lerpf(v, vl, w)


static func _land_q(kind: int, q: Vector2, h: float, own: String) -> float:
	match kind:
		DRY:
			return LQ.macro_dry(q.x, q.y, own)
		DETAIL:
			return LQ.post_detail(q.x, q.y, h, own)
		FINAL:
			return LQ.final_shape(q.x, q.y, h, own)
	return LQ.water_level_at(q.x, q.y, own)


## Fixed points (do not move: the kept brazier, tavern, Ossuary and summit depend on them).
const SPAWN := Vector3(0.0, 0.0, 33.0)                     ## the spawn brazier (Zone/Braziers/Sanctuary)
## New game: on the Pilgrims' Road at waystone III, facing Hearthward (docs/STORY.md known gap).
## The Sanctuary fire stays SPAWN; Continue / kindle still wake at the last checkpoint.
## South of the road's junction, looking up at Hearthward's gate (centre (2.3, 44)); START_FACE is what the wanderer sees.
const PLAYER_START := Vector3(-4.4, 0.15, 57.4)
const START_FACE := Vector2(1.0, 40.0)


## The yaw a new game (and the Deeper Night's reload) wakes with.
static func start_yaw() -> float:
	var face := START_FACE - Vector2(PLAYER_START.x, PLAYER_START.z)
	return atan2(-face.x, -face.y)
const TAVERN := Rect2(10.0, 25.6, 16.0, 9.2)               ## Tavern.X0..X1, Z0..Z1 (+ yard east to x 29)
const TAVERN_FY := -0.7                                    ## Tavern.FY, its floor: RealmLand levels the ground under it (TAVERN_FLAT)
## relocation (Luke, 14 Nov: "the ossuary is in a terrible place ... all bosses are on the top of the map"):
## the Ossuary no longer hangs on the rift's east wall. It stands under the Waiting Field: a quarried bone
## pit cut into the field's south slope (the Pilgrims' Landing at its north lip, the bank to the south),
## the Counting Stair and the Bone Abbot's pit hall under the bank. Its builders keep their own (local)
## coordinates and the Ossuary node carries the frame (world/areas/ossuary/oss_frame.gd); these are the
## world volumes. The old site on the rift's east wall is left bare (OSSUARY_OLD: RealmLand's kept core).
## "Inside the Ossuary" checks use in_ossuary() (the pit or the hall), never one AABB round both.
const OSSUARY_OLD := AABB(Vector3(2.0, -6.0, -110.0) + Endgame.O, Vector3(30.0, 32.0, 88.0))   ## the old site (the rift's kept east wall; the endgame stands Endgame.O east of where it was built)
const OSSUARY := AABB(Vector3(-100.0, -33.4, 205.0), Vector3(108.0, 56.0, 46.0))   ## the pit and its tiers: x -100..8, y -33.4..22.6, z 205..251
const OSSUARY_HALL := AABB(Vector3(-75.8, -45.4, 240.2), Vector3(89.6, 32.0, 89.6))   ## x -75.8..13.8, y -45.4..-13.4, z 240.2..329.8: the pit hall, under the downs (1.6x, 18 Nov)
const SUMMIT := Vector3(0.0, 24.5, -83.5) + Endgame.O      ## summit platform holder (keep; the far north-east: Endgame)
const SUMMIT_DAIS := Vector3(0.0, 27.35, -103.9) + Endgame.O ## Ascended Warden's fighting dais (r 14)
const SUMMIT_WARD := Vector3(0.0, 25.2, -70.9) + Endgame.O ## where the crossing arrives; the summit seal

## r34 layout: raid-sized boss floors (WoW raid rooms: 55-65 m across). RealmLand levels (or, at the
## summit, clears) the ground; RealmBosses registers each as a level terrace site "raid_<id>" so the
## flora, lore and rocks keep out. The boss agents build the rooms on them; nothing else may.
##   c      centre xz          r      floor radius (m)       y   floor height
##   fall   skirt width (m) from the floor's edge back to the natural ground
##   mode   "level": the land is cut and filled to y (the henge hill's crown)
##          "clear": the land is only cut down to y - 0.8 (the summit: a built deck over the chasm,
##                   the Crowns cut back into a cirque behind it)
##   gate   xz of the way in (the floor's rim where the approach arrives)
const RAIDS := [
	# (18 Nov, Luke: the arenas 1.6x, the world reshaped round them) the henge 31 -> 49.6 m; the hill broadened to carry it
	{"id": "henge", "c": Vector2(-129.0, -52.5), "r": 49.6, "y": 9.0, "fall": 12.0, "mode": "level",
		"gate": Vector2(-81.1, -39.7), "boss": "thornwarden",
		# the Titan Gates' wardens stand inside the raid wall either side of the raid door at the stair's head (outside it,
		# the ~60 m left between the rim and Hearthward has the stair, its fire, the Harrow cottage and the road)
		"titans": Vector2(-93.5, -28.2), "titans_dir": Vector2(0.825, 0.565), "titans_fixed": true, "titans_avenue": false},
	# (18 Nov) the deck an ellipse 1.6x as wide (rx 44.8) and 5 m west: the Crowns' face behind it is the world's edge
	{"id": "summit", "c": Vector2(-5.0, -118.0) + Endgame.O2, "r": 28.0, "rx": 44.8, "y": 27.35, "fall": 10.0, "mode": "clear",
		"gate": Vector2(0.0, -90.0) + Endgame.O2, "boss": "ascended_warden"},
	# the two Marches bosses (docs/r37_expansion.md). The Hierarch's fight is in the toppled statue's broken
	# crown, in the middle of the Siege Lines (the Marches hauled him there); the Anchoress's on the cliff terrace.
	{"id": "hierarch", "c": Vector2(-309.0, 205.5), "r": 24.0, "y": 0.8, "fall": 12.0, "mode": "level",
		"gate": Vector2(-285.5, 216.56), "boss": "r37_hierarch",
		"arena_r": 32.0},     # (18 Nov: the fight is the skull (r 24, levelled) and the siege yard round it out to 32 m: 1.6x)
	# (18 Nov) the terrace 1.6x along the cliff: an ellipse 28.8 m east-west, its depth (18, from the world's edge) and its
	# approach up the scree as they were (pushed south, every way up the 1:1 scree was too steep to walk)
	{"id": "anchorhold", "c": Vector2(321.0, -214.5), "r": 18.0, "rx": 28.8, "y": 16.0, "fall": 24.0, "mode": "level",
		"gate": Vector2(313.0, -196.5), "boss": "r37_anchoress"},
]

## Regions: [id, name, centre xz, radius or rect, biome, lore one-liner]. Biomes drive flora,
## ground material and props. Radii are soft (RealmLand blends 15-25 m between biomes).
## r34 layout: "tier" is the suggested encounter tier (core/life/encounters/tiers.gd REGION_BASE) and
## "purpose" what the place is for; the seven r34 regions fill the new ground.
const REGIONS := [
	{"id": "hearth", "name": "Hearthward", "c": Vector2(6.0, 38.0), "r": 34.0, "biome": "meadow", "tier": 0,      # (30 Nov, MAP-13: its blob at (-233.5, -148.5), 280 m off, named nothing: a circle's weights read no blobs)
		"lore": "The last kindled village: the Kindled Keg, the spawn brazier, cottages gone quiet."},
	{"id": "road", "name": "The Pilgrims' Road", "rect": Rect2(-390.0, 58.5, 780.0, 45.0), "biome": "heath", "tier": 0,
		"lore": "The old road the ascension pilgrims walked in, lined with waystones and their dead."},
	{"id": "chapel", "name": "Chapel of the First Kindling", "c": Vector2(-108.0, 61.5), "r": 33.0, "biome": "ruin", "tier": 1,
		"lore": "Where the first fire was lit against the gloom; roofless now, its saints defaced."},
	{"id": "thornwood", "name": "The Thornwood", "rect": Rect2(-225.0, -115.5, 180.0, 166.5)  , "biome": "oldforest", "tier": 1,
		"lore": "Ancient oaks the Thornwarden keeps; the pagan henge on its hill predates the ascension."},
	# (30 Nov, MAP-14) "name_r": how far the henge's NAME reaches (place_weight): 0.8 x 64 = 51.2 m, over the whole raid floor (r 49.6) and
	# its gate. At r 32 the name held to ~26 m and the floor's outer ring was "The Thornwood". "r" (the biome's reach) is unchanged.
	{"id": "henge", "name": "Thorn Henge", "c": Vector2(-129.0, -52.5), "r": 32.0, "name_r": 64.0, "biome": "oldforest", "tier": 1,
		"lore": "Boss: the Thornwarden. Seal 'henge'."},
	{"id": "fen", "name": "The Hollow Fen", "rect": Rect2(60.0, -136.5, 105.0, 172.5), "biome": "fen", "tier": 1,
		"lore": "Black pools and drowned graves where the hollowed were laid when the crypt was full."},
	{"id": "barrows", "name": "The Barrow Field", "c": Vector2(117.0, -79.5), "r": 30.0, "biome": "fen", "tier": 2,
		"lore": "Grave mounds of the abbey's lay brothers; the lantern road starts here, down to the fen's fire and the Sinking Ground."},
	{"id": "rift", "name": "The Ashen Rift", "rect": Rect2(Vector2(-30, -118) + Endgame.O2, Vector2(60, 106)), "biome": "ash", "tier": 4,
		"lore": "The wound the ascension tore in the land beyond Lastlight; lava where the pilgrims' stair once stood, crusted black at its threshold."},
	{"id": "ossuary", "name": "The Ossuary", "rect": Rect2(-107.0, 206.0, 114, 43), "blobs": [{"c": Vector2(-93.0, 111.0), "r": 13.5}, {"c": Vector2(-82.5, 135.0), "r": 16.5}, {"c": Vector2(-88.0, 176.0), "r": 15.0}, {"c": Vector2(-87.0, 195.0), "r": 18.0}], "biome": "ruin", "tier": 2,
		"purpose": "its own area (docs/far_reaches.md): the necropolis's charnel house, a quarried bone pit under the Waiting Field's slope (the tiers over a still pool, the Counting Stair and the Abbot's hall beneath), with both its lips; and, the blobs, the Lych Way down from the road between walls of niches, the Bearers' Yard and the Lantern of the Dead (ossuary_ground.gd)", "lore": "Boss: the Bone Abbot. Seal 'oss_gallery'. Streamed area (world/areas/ossuary): the Pilgrims' Landing at the Waiting Field's west end, the stone bridge, the tiers."},
	{"id": "summit", "name": "The Summit of Ascension", "c": Vector2(0, -104) + Endgame.O2, "r": 42.0, "biome": "crag", "tier": 4,
		"lore": "Boss: the Ascended Warden, last priest of the ascension. Seal 'summit'."},
	{"id": "crags", "name": "The Crowns", "rect": Rect2(-390.0, -241.5, 780.0, 60.0), "biome": "crag", "tier": 2,
		"lore": "The mountain wall the sky turns inward over; the world's northern edge."},
	{"id": "glade", "name": "The Glimmer Glade", "c": Vector2(-42.0, 31.5), "r": 16.0, "biome": "glade", "tier": 0,
		"lore": "Bioluminescent clearing between the village and the Thornwood; a shrine to the lost."},
	# --- r34: the new ground --------------------------------------------------------------------
	{"id": "quarry", "name": "The Saints' Quarry", "rect": Rect2(-218.5, -198.5, 50, 62), "biome": "crag", "tier": 2,
		"purpose": "terraced pit cut into the Crowns' foot: vertical exploration, a camp on the benches, stone and ore",
		"lore": "Where the Order cut four thousand steps for the Stair, bench by bench into the mountain."},
	{"id": "holds", "name": "The Rooted Holds", "c": Vector2(-247.5, 1.5), "r": 27.0, "biome": "heath", "tier": 1,
		"purpose": "a heather clearing deep in the west wood: the Rooted's turf-roofed earth-houses, a hall-mound, a fire",
		"lore": "The earth-houses of the Rooted, the Keg-folk's kin, half sunk in the heather; empty since before the road."},
	{"id": "foundry", "name": "The Founder's Pits", "rect": Rect2(162.0, -184.5, 70.5, 69.0), "biome": "ash", "tier": 2,
		"purpose": "slag heaps and casting pits under the rim: the bell furnace, a hard camp, a relic",
		"lore": "Under the rim the Founder cast the three great bells; the pits are still warm."},
	{"id": "moor", "name": "The Lanternless Moor", "rect": Rect2(186.0, -115.5, 46.5, 159.0), "biome": "heath", "tier": 1,
		"purpose": "a strip of high heath, 46.5 m across, between the Hollow Fen and the East March Wall: the long sight lines are the tor's, back over the open fen; wind, cairns, roaming rares (30 Nov, MAP-10: it promised open moor)",
		"lore": "The faithful crossed it in the dark by the Hierarch's word; the moor kept those who stumbled."},
	{"id": "orchard", "name": "The Cinder Orchard", "rect": Rect2(-225.0, 118.5, 123.0, 93.0), "biome": "ash", "tier": 1,
		"purpose": "rows of burned fruit trees on ash: foraging, a press-house ruin, a night event ground",
		"lore": "The abbey's orchard, fired on the Order's word the winter the Kindlers were named heretics."},
	{"id": "necropolis", "name": "The Waiting Field", "rect": Rect2(-66.0, 130.5, 129.0, 87.0)  , "biome": "ruin", "tier": 1,
		"purpose": "the pilgrims' necropolis: ranks of graves and tombs on a slope facing the mountain; the tomb at its head, and below the slope's brow the quarry of the Ossuary",
		"lore": "Those who died on the road before the Stair lie here in ranks, all facing the mountain, waiting."},
	{"id": "mere", "name": "Corvin's Mere", "rect": Rect2(96.0, 118.5, 129.0, 93.0), "biome": "fen", "tier": 1,
		"purpose": "a drowned water-meadow: causeways, islets, floating lamps, a half-sunk chapel",
		"lore": "Brother Corvin rowed fire out here to the sunk dead. Some of his lamps still float."},
	# --- the Outer Marches and the southern downs (docs/r37_expansion.md) --------------------
	# West Marches (the West agent)
	{"id": "weirford", "name": "Weirford", "c": Vector2(-303.0, 86.5), "r": 39.0, "biome": "meadow", "tier": 1,
		"purpose": "a living outpost at the river crossing: inn, mill on the weir, smithy, stables, a watch post",
		"lore": "The last town the Order did not burn: it ground the abbey's flour, and kept its head down."},
	{"id": "sorrow", "name": "The Sorrow's Banks", "rect": Rect2(-387.0, -109.5, 150.0, 156.0), "blobs": [{"c": Vector2(-330.0, 72.5), "r": 27.0}], "biome": "oldforest", "tier": 2,
		"purpose": "wooded river valley north of Weirford: alder banks, fords, a drowned shrine, rares",
		"lore": "The river comes down off the Crowns grey with ash and does not clear until the weir."},
	{"id": "plinth", "name": "The Empty Plinth", "rect": Rect2(-387.0, -226.5, 138.0, 117.0), "biome": "heath", "tier": 2,
		"purpose": "a moss valley at the Crowns' foot where the Hierarch's colossus stood: his plinth, his two stone feet still on it",
		"lore": "The Order raised him taller than the Stair. The Marches pulled him down, and left the feet."},
	{"id": "siege", "name": "The Siege Lines", "rect": Rect2(-361.0, 167.5, 100, 130), "blobs": [{"c": Vector2(-258.0, 331.5), "r": 33.0}], "biome": "ruin", "tier": 3,
		"purpose": "earthwork rings, palisades, rotted trebuchets and a siege tower drawn round the fallen colossus of the Hierarch; the boss in its broken crown",
		"lore": "The Marches could not take the Order's gates, so they pulled down its Hierarch and dug in round him. He is still speaking."},
	# East Marches (the East agent)
	{"id": "stillwater", "name": "Stillwater", "rect": Rect2(240.0, -91.5, 147.0, 174.0), "biome": "fen", "tier": 2,
		"purpose": "a cold lake under a bluff; the Lamplighters' Spire, a climbable beacon tower whose lamp you relight",
		"lore": "The lamplighters kept a flame on the Spire so the Marches could find the road at night."},
	{"id": "anchorholds", "name": "The Anchorholds", "rect": Rect2(273.0, -232.5, 92, 96), "blobs": [{"c": Vector2(279.0, -124.5), "r": 27.0}], "biome": "crag", "tier": 3,
		"purpose": "hermits' cells cut into the Crowns' face, ladders and walkways; the boss on the cliff terrace",
		"lore": "Anchorites walled themselves into the rock to pray the sky still. One of them is still praying."},
	{"id": "saltmarket", "name": "Saltmarket", "c": Vector2(321.0, 124.5), "r": 27.0, "biome": "heath", "tier": 1,
		"purpose": "a salt-workers' hamlet at the east road's fork: a handful of people, a trader, a fire",
		"lore": "Salt keeps meat and keeps the hollowed off a threshold. Saltmarket sells both kinds."},
	{"id": "saltpans", "name": "The White Pans", "rect": Rect2(240.0, 151.5, 147.0, 192.0), "blobs": [{"c": Vector2(258.0, 139.5), "r": 24.0}], "biome": "salt", "tier": 2,
		"purpose": "pale salt flats: evaporation pans, timber derricks, a salt-works, crystal crusts; open and strange",
		"lore": "Flat as a table and white as bone. The wind writes on it and the sun is never there to read it."},
	# the southern downs (the South agent)
	{"id": "downs", "name": "The Southern Downs", "rect": Rect2(-232.5, 246.0, 465.0, 97.5)  , "biome": "heath", "tier": 1,
		"purpose": "open chalk downs south of the Waiting Field, between the oak and the well",
		"lore": "Sheep country once. The shepherds' huts still stand; the shepherds walked north and did not come back."},
	{"id": "oak", "name": "The Grandmother Oak", "c": Vector2(-107.0, 265.0), "r": 45.0, "biome": "oldforest", "tier": 2,
		"purpose": "a colossal hollow dead oak: a stair inside the trunk, walks along the great limbs, a secret at the top",
		"lore": "Older than the Order, older than the henge. The Rooted say their first fire was carried out of it."},
	{"id": "well", "name": "The Well of Echoes", "c": Vector2(108.0, 289.5), "r": 30.0, "biome": "crag", "tier": 2,
		"purpose": "an open sinkhole about 40 m across and 24 m deep, a waterfall into it, a ledge path down to a pool and a cave",
		"lore": "Drop a stone and count. Nobody has ever counted to the end of the echoes."},
] + RealmReaches.REGIONS + LandmarkSites.REGIONS     # (the signature landmarks: docs/world_aaa/landmarks.md)

## the Sorrow (West Marches): the river's centreline from the plunge pool to the south edge, with the bed's half width. The one
## river: the channel, its water, current, foam and sound are all laid on this line (river_shape, river_mask, water_level_at,
## water_flow.gd). Where it crosses a place that moved rigidly with its banks, weir and bridge (RIVER_PLACES) it runs where that
## place's old river ran, at its old width; between them it is the wider river of the spread land. z ascending (river_near walks it).
const RIVER := {"w": 9.0, "pts": LandmarkSites.RIVER_HEAD + [Vector2(-316.5, -79.0), Vector2(-311.5, -65.5), Vector2(-307.5, -55.5),
	Vector2(-317.5, -15.5), Vector2(-318.5, 12.0), Vector2(-312.0, 36.0), Vector2(-306.0, 66.5), Vector2(-303.0, 80.5), Vector2(-320.0, 104.5),
	Vector2(-337.0, 132.0), Vector2(-343.0, 167.5), Vector2(-353.0, 197.5), Vector2(-358.0, 232.0), Vector2(-374.0, 266.0), Vector2(-381.0, 304.0),
	Vector2(-381.0, 343.5), Vector2(-393.0, 385.5), Vector2(-412.0, 405.0), Vector2(-438.0, 430.5), Vector2(-456.0, 460.5), Vector2(-469.0, 488.0),
	Vector2(-475.0, 520.5), Vector2(-492.0, 580.5)]}
const RIVER_PLACES := {"upfalls": true, "weirford": true, "siege": true, "reedholm": true}
const RIVER_W_PLACE := 6.0                    ## the half width there (their banks, bridges and docks were built to it)
const RIVER_W_HEAD := 4.5                     ## ... and above the join: the stream from the plunge pool
const RIVER_BAND := 4.0                       ## m past the bed that stand at the river's level: out to the crest of its bank, so the water ends under the turf
## Water stands in reaches: RIVER_L0 at the head, falling by RIVER_STEPS = [z, drop] (the weir at z 80.5 drops 0.5 m; the lowest
## reach, -0.5, keeps its banks above the flora's water line). The bed is RIVER_DEPTH under the surface.
const RIVER_L0 := 0.6
const RIVER_STEPS := [[-37.5, 0.2], [28.5, 0.2], [80.5, 0.5], [163.5, 0.1], [238.5, 0.1]]   # (z spread 1.5x about z 33)
const RIVER_DEPTH := 1.35
const FALL_POOL_R := 15.0                     ## the plunge pool at its head (LandmarkSites.POOL_C): m round it that stand at RIVER_L0 and that its own sheet covers
## Stillwater's lake (East Marches): an elliptical basin, its surface, and the Spire's bluff.
const LAKE_C := Vector2(309.0, -10.5)
const LAKE_R := Vector2(45.0, 60.0)          ## semi-axes x, z
const LAKE_Y := -0.9                          ## the water line (as the fen's pools)
const SPIRE_C := Vector2(363.0, -7.5)          ## the Lamplighters' Spire on its bluff (~12 m above the water)
const HERONS_C := Vector2(-510.0, 523.5)     ## the Heron Stones stand in a mere 0.55 m deep (the Reedmere's south end; a slot's pad lay dry there)
## the Well of Echoes' sinkhole (the southern downs).
const WELL_C := Vector2(108.0, 289.5)
const WELL_R := 20.0                          ## the rim radius; the floor pool ~24 m below the downs
## the March Wall: the old Realm's west and east boundary, from the Crowns' foot (z -112) to the south
## edge. It follows the land: one polyline (x, z; z ascending) per side that swings out onto knolls and
## ridges and back, straight only where the road crosses (the gates, MARCH_GATES: x -232.5 and 232.5). The line itself is
## RealmMarch (wall_x); MARCH_WALL_X is the old Realm's nominal edge (OLD_BOUNDS), where the r34 downs' rise fades out.
const MARCH_WALL_X := 232.5
const MARCH_GATES := [Vector2(-232.5, 87.5), Vector2(232.5, 85.5)]      # (9 Dec: the west one read x -253, the Weirford frame's shift; RealmMarch.WALL_WEST is straight at -232.5 there, and the gatehouse was built on the wall)


## r34 layout: suggested slots for phase 2 in the new ground: a fire (an Ember Road
## stop), places of interest, camps. Checked by zz/layout_r34_test (inside the region, on dry walkable
## ground off the ways and sites; "poi_wet" may stand in water). Builders may move a slot a few metres.
const SLOTS := {
	# --- (docs/r37_expansion.md): builders may move a slot a few metres; a region agent may edit
	# only its own regions' entries here.
	"weirford": [
		{"kind": "fire", "at": Vector2(-294.0, 94.5), "note": "the town's square, east of the bridge"},
		{"kind": "poi_wet", "at": Vector2(-305.0, 76.5), "note": "the mill on the weir"},
		{"kind": "poi", "at": Vector2(-288.0, 80.5), "note": "the inn, the smithy, the stables"}],
	"sorrow": [
		{"kind": "fire", "at": Vector2(-285.0, -46.5), "note": "a ford on weir_track"},
		{"kind": "poi_wet", "at": Vector2(-311.5, -65.5), "note": "the drowned shrine in the river"},     # (30 Nov: on the shrine, realm_pois_west_marches.gd _shrine; it moved with the spread and its slot stayed 11 m upstream)
		{"kind": "camp", "at": Vector2(-360.0, -31.5), "note": "the west bank"},
		{"kind": "camp", "at": Vector2(-267.0, -91.5), "note": "the east bank"}],
	"plinth": [
		{"kind": "fire", "at": Vector2(-289.5, -136.5), "note": "where weir_track reaches the valley, 4 m off its line"},
		{"kind": "poi", "at": Vector2(-306.0, -172.5), "note": "the empty plinth, his feet still on it"},
		{"kind": "camp", "at": Vector2(-280.5, -169.5), "note": "the valley floor, east of the plinth"}],
	"siege": [
		{"kind": "fire", "at": Vector2(-324.0, 124.5), "note": "beside siege_track outside the palisade gate"},
		{"kind": "poi", "at": Vector2(-309.0, 205.5), "note": "the fallen Hierarch: the skull, the Speaking Crown's room"},
		{"kind": "poi", "at": Vector2(-335.0, 251.5), "note": "the statue's hand, palm up"},
		{"kind": "poi", "at": Vector2(-275.0, 185.5), "note": "the siege tower"},
		{"kind": "poi", "at": Vector2(-294.0, 151.0), "note": "the trebuchet line behind the palisade"},
		{"kind": "camp", "at": Vector2(-343.0, 225.5), "note": "the west strip between the river and the skull"},
		{"kind": "camp", "at": Vector2(-360.0, 310.5), "note": "the south rings"}],
	"stillwater": [
		{"kind": "fire", "at": Vector2(330.0, 61.5), "note": "the lake's south shore, off spire_track"},
		{"kind": "poi", "at": Vector2(363.0, -7.5), "note": "the Lamplighters' Spire"},
		{"kind": "poi_wet", "at": Vector2(294.0, -37.5), "note": "a sunken boat-house"},
		{"kind": "camp", "at": Vector2(258.0, -70.5), "note": "the north shore"}],
	"anchorholds": [
		{"kind": "fire", "at": Vector2(316.0, -165.5), "note": "the foot of the cliff, a few metres off anchor_track's bend"},
		{"kind": "poi", "at": Vector2(321.0, -214.5), "note": "the cliff terrace: the lower cells, the timber walk, the chapel and the Anchoress's room"},
		{"kind": "camp", "at": Vector2(343.5, -124.5), "note": "the scree at the cliff's foot"}],
	"saltmarket": [
		{"kind": "fire", "at": Vector2(327.0, 130.5), "note": "the hamlet's yard"},
		{"kind": "poi", "at": Vector2(323.0, 127.5), "note": "the hamlet: houses, drying shed, the trader's stall"}],
	"saltpans": [
		{"kind": "poi", "at": Vector2(338.0, 235.5), "note": "the salt-works, its pans and derricks"},
		{"kind": "poi", "at": Vector2(357.0, 301.5), "note": "the crystal crust"},
		{"kind": "camp", "at": Vector2(267.0, 277.5), "note": "the west pans"},
		{"kind": "camp", "at": Vector2(352.0, 185.5), "note": "the east pans"}],
	"downs": [
		{"kind": "poi", "at": Vector2(-29.0, 283.0), "note": "a shepherds' hut and fold (21 Nov: south of the Charnel Abbey, which took its old ground)"},
		{"kind": "camp", "at": Vector2(-180.0, 304.5), "note": "the west downs"},
		{"kind": "camp", "at": Vector2(189.0, 304.5), "note": "the east downs"}],
	"oak": [
		{"kind": "fire", "at": Vector2(-89.0, 255.4), "note": "beside downs_track, in the oak's shade (21 Nov: west of the abbey)"},
		{"kind": "poi", "at": Vector2(-107.0, 265.0), "note": "the Grandmother Oak"}],
	"well": [
		{"kind": "fire", "at": Vector2(80.0, 281.9), "note": "beside downs_track, east of the hut"},
		{"kind": "poi_wet", "at": Vector2(108.0, 289.5), "note": "the Well of Echoes (its pool is in the pit)"}],
	"quarry": [
		{"kind": "fire", "at": Vector2(-183.5, -151.5), "note": "the pit's mouth, beside west_track's end"},
		{"kind": "poi", "at": Vector2(-191.5, -172.5), "note": "the pit floor: unfinished steps, a crane, squared blocks"},
		{"kind": "poi", "at": Vector2(-207.5, -186.5), "note": "a high bench under the west wall: the cutters' shelter"},
		{"kind": "camp", "at": Vector2(-175.0, -169.0), "note": "the east benches"},
		{"kind": "camp", "at": Vector2(-203.5, -158.6), "note": "the west benches"}],
	"holds": [
		# (18 Nov: the Holds moved 31 m west, off the henge hill's 1.6x skirt)
		{"kind": "fire", "at": Vector2(-253.5, 6.75), "note": "west of west_track, the houses round it"},
		{"kind": "poi", "at": Vector2(-255.0, 0.0), "note": "the hall-mound"},
		{"kind": "poi", "at": Vector2(-246.0, -15.0), "note": "a row of earth-houses"},
		{"kind": "camp", "at": Vector2(-258.0, -10.5), "note": "the north holds"}],
	"foundry": [
		{"kind": "fire", "at": Vector2(184.5, -130.5), "note": "at moor_track's end, under the first slag heap"},
		{"kind": "poi", "at": Vector2(202.5, -174.0), "note": "the bell furnace, cut into the rim"},
		{"kind": "poi", "at": Vector2(198.0, -151.5), "note": "the casting pits"},
		{"kind": "camp", "at": Vector2(220.5, -144.0), "note": "between the heaps"},
		{"kind": "camp", "at": Vector2(172.5, -169.5), "note": "the west bench"}],
	"moor": [
		{"kind": "fire", "at": Vector2(189.0, -28.5), "note": "beside moor_track, under the tor"},
		{"kind": "poi", "at": Vector2(213.0, -52.5), "note": "the tor: a cairn and a lookout over the fen"},
		{"kind": "poi", "at": Vector2(217.5, 4.5), "note": "a lanternless shrine"},
		{"kind": "camp", "at": Vector2(217.5, -91.5), "note": "the north moor"},
		{"kind": "camp", "at": Vector2(222.0, 33.0), "note": "the south moor"}],
	"orchard": [
		{"kind": "fire", "at": Vector2(-148.5, 139.5), "note": "beside orchard_lane"},
		{"kind": "poi", "at": Vector2(-192.0, 181.5), "note": "the press-house ruin"},
		{"kind": "poi", "at": Vector2(-129.0, 166.5), "note": "the burned rows' heart (a night event ground)"},
		{"kind": "camp", "at": Vector2(-198.0, 133.5), "note": "the west rows"},
		{"kind": "camp", "at": Vector2(-120.0, 196.5), "note": "the south rows"}],
	"necropolis": [
		{"kind": "fire", "at": Vector2(-29.0, 167.0), "note": "at the field's gate, off necropolis_way"},
		{"kind": "poi", "at": Vector2(-37.0, 203.5), "note": "the mausoleum at the head of the way, on the brow above the Ossuary's quarry"},
		{"kind": "poi", "at": Vector2(-63.0, 177.0), "note": "the pilgrims' ranks"},
		{"kind": "camp", "at": Vector2(-67.0, 200.0), "note": "the west tombs"},
		{"kind": "camp", "at": Vector2(-9.0, 173.0), "note": "the east tombs"}],
	"mere": [
		{"kind": "fire", "at": Vector2(156.77, 138.83), "note": "the mere's north bank, near mere_causeway"},
		{"kind": "poi_wet", "at": Vector2(126.0, 151.5), "note": "the half-sunk chapel in the west mere"},
		{"kind": "poi", "at": Vector2(198.0, 169.5), "note": "Corvin's landing: a boat-house on the east bank"},
		{"kind": "camp", "at": Vector2(205.5, 136.5), "note": "the east bank"},
		{"kind": "camp", "at": Vector2(177.0, 199.5), "note": "the south bank"}],
	"ossuary": [{"kind": "poi", "at": Vector2(-90.0, 201.5), "note": "the Lantern of the Dead"}, {"kind": "poi", "at": Vector2(-109.0, 220.0), "note": "the sorting ground"}, {"kind": "camp", "at": Vector2(-93.5, 179.0), "note": "the bearers (they walk the hollow way)"}, {"kind": "camp", "at": Vector2(-97.0, 197.0), "note": "the choir under the lantern"}, {"kind": "camp", "at": Vector2(-107.0, 231.0), "note": "the sorters on the west rim"}],   # its own ground (ossuary_ground.gd)
	"road": [
		{"kind": "camp", "at": Vector2(-192.0, 94.5), "note": "the West Gate's approach"},
		{"kind": "camp", "at": Vector2(196.5, 70.5), "note": "the East Gate's approach"}],
	# the Far Reaches (RealmReaches.SLOTS)
	"greyfell": RealmReaches.SLOTS.greyfell, "lanternwood": RealmReaches.SLOTS.lanternwood, "kingsbarrows": RealmReaches.SLOTS.kingsbarrows,
	"reedmere": RealmReaches.SLOTS.reedmere, "fallow": RealmReaches.SLOTS.fallow, "arches": RealmReaches.SLOTS.arches, "southwood": RealmReaches.SLOTS.southwood,
	"bellfall": RealmReaches.SLOTS.bellfall, "lastlight": RealmReaches.SLOTS.lastlight, "nave": RealmReaches.SLOTS.nave, "cairns": RealmReaches.SLOTS.cairns,
	# --- the signature landmarks (docs/world_aaa/landmarks.md; LandmarkSites, which builds them) ---
	"fallmtn": [
		{"kind": "poi", "at": Vector2(-350.0, -152.0), "note": "the plunge pool: the fall, the hermit's camp on its west bank, the ledge path's foot"},
		{"kind": "poi", "at": Vector2(-366.1, -176.1), "note": "the lookout cave behind the fall (shrine, chest), 33 m up"}],
	"drowned_tower": [
		{"kind": "poi_wet", "at": Vector2(322.0, -2.0), "note": "the Drowned Tower on its island: the door, the spiral stair, the lit room"}],
	"moonbridge": [
		{"kind": "poi", "at": Vector2(0.0, 326.0), "note": "the Moonbridge's foot: the ring of standing stones under the arch, the stair up its back"}],
}

## The walked network: polylines (xz) with a half width. RealmLand carves/levels them and keeps
## flora off; RealmLore lines them with waystones; enemies patrol near, never on, them.
## r34 layout: the road runs on to the new edges (x -549 and 549); five new ways reach the new
## regions, and the south track joins the three southern places into a loop with the road. (No way
## crosses the Hollow Fen to the moor: every line tried there moved the fen's dressed places -- the
## belfry, the drowned graves, the barrow stones. The moor and the Pits are reached from the road.)
const BASE_PATHS := [
	# west_way's last turn meets the henge stair on its own axis, 2.5 m out (thorn_henge.gd's lane): a straight run to the
	# foot passed 0.3 m from the north pinnacle and walked into it
	{"id": "west_way", "w": 1.8, "pts": [Vector2(-4.0, 30.0), Vector2(-34.0, 23.5), Vector2(-45.0, 7.5), Vector2(-74.0, -24.5), Vector2(-75.3, -28.8), Vector2(-77.7, -28.0)]},     # (clear of the Harrow cottage at (-19, 13))
	{"id": "east_way", "w": 1.8, "pts": [Vector2(26.0, 22.0), Vector2(63.0, -1.5), Vector2(87.0, -34.5), Vector2(108.0, -67.5), Vector2(117.0, -79.5)]},
	{"id": "fen_descent", "w": 1.6, "pts": [Vector2(117.0, -79.5), Vector2(93.0, -100.5), Vector2(81.0, -105.75)]},   # ends at the fen's fire (the Threshold), by the Sinking Ground and the Lay Brothers' Stair's foot (the Ossuary's fen door was here until it moved)
	{"id": "road", "w": 2.2, "pts": [Vector2(-549.0, 55.5), Vector2(-495.0, 61.5), Vector2(-450.0, 68.1), Vector2(-382.5, 76.5), Vector2(-330.0, 84.5), Vector2(-303.0, 86.5), Vector2(-278.0, 86.5), Vector2(-248.0, 87.5), Vector2(-156.0, 79.5), Vector2(-108.0, 73.5), Vector2(-60.0, 70.5), Vector2(-6.0, 54.0), Vector2(2.0, 44.0), Vector2(2.6, 47.0), Vector2(60.0, 73.5), Vector2(156.0, 82.5), Vector2(225.0, 85.5), Vector2(270.0, 88.5), Vector2(321.0, 106.5), Vector2(360.0, 91.5), Vector2(382.5, 88.5), Vector2(435.0, 88.5), Vector2(440.0, 85.4), Vector2(444.5, 82.4), Vector2(449.25, 81.0), Vector2(457.0, 80.5), Vector2(466.0, 78.2), Vector2(477.25, 77.25), Vector2(515.25, 74.0), Vector2(549.0, 76.5)]},     # (through the middle of Lastlight's two gates: the town moved rigidly, the road was stretched into its wall)
	{"id": "chapel_lane", "w": 1.4, "pts": [Vector2(-90.0, 70.5), Vector2(-102.0, 61.5)]},
	{"id": "rift_rim", "w": 2.0, "pts": [Vector2(0, 22) + Endgame.O2, Vector2(0, 4) + Endgame.O2, Vector2(0, -3) + Endgame.O2]},   # Lastlight's north postern to where the approach flight begins
	{"id": "north_lane", "w": 1.6, "pts": [Vector2(0.0, 22.0), Vector2(0.0, 4.0), Vector2(-1.5, -16.5)]},   # Hearthward's north edge to the meadow fire (rift_rim's old first leg)
	# the old rift's meadow north of Hearthward (map audit, 18 Nov: 120 x 110 m with no way through it; the Watchers' Spire,
	# the Charcoal Hollow and the Ninth Company's ring, camp and grave were reached across open grass): from the meadow
	# fire past the Ninth's grave and camp to the Spire's foot, and on round the Hollow to the ring
	{"id": "meadow_way", "w": 1.4, "pts": [Vector2(-1.5, -16.5), Vector2(0.0, -28.5), Vector2(-12.0, -52.5), Vector2(-25.5, -76.5), Vector2(-28.5, -100.5), Vector2(-31.5, -124.5), Vector2(-40.5, -148.5), Vector2(-54.0, -157.5), Vector2(-63.0, -161.25)]},
	{"id": "charcoal_way", "w": 1.3, "pts": [Vector2(-63.0, -161.25), Vector2(-75.0, -153.0), Vector2(-87.0, -148.5), Vector2(-108.0, -145.5), Vector2(-144.5, -155.5)]},
	{"id": "west_track", "w": 1.4, "pts": [Vector2(-177.0, 81.0), Vector2(-186.0, 49.5), Vector2(-200.0, 51.0), Vector2(-212.0, 49.5), Vector2(-221.0, 51.0), Vector2(-229.5, 53.5), Vector2(-234.5, 51.0), Vector2(-237.0, 45.0), Vector2(-234.5, 37.5), Vector2(-238.0, 32.0), Vector2(-243.5, 25.0), Vector2(-244.5, 16.5), Vector2(-253.5, -25.5), Vector2(-249.0, -76.5), Vector2(-213.5, -128.5), Vector2(-195.5, -134.5), Vector2(-189.5, -152.5)]},     # (inside the March Wall all the way: it crossed it twice in 20 m, the first time through a solid tower at (-232.5, 61.5))
	{"id": "moor_track", "w": 1.4, "pts": [Vector2(186.0, 84.0), Vector2(195.0, 49.5), Vector2(201.0, 10.5), Vector2(198.0, -43.5), Vector2(195.0, -85.5), Vector2(192.0, -124.5), Vector2(195.0, -145.5)]},
	{"id": "necropolis_way", "w": 1.8, "pts": [Vector2(-6.0, 54.0), Vector2(-7.5, 94.5), Vector2(-4.5, 127.5), Vector2(-37.0, 171.0), Vector2(-37.0, 187.0)]},
	{"id": "orchard_lane", "w": 1.4, "pts": [Vector2(-147.0, 78.0), Vector2(-153.0, 109.5), Vector2(-162.0, 139.5), Vector2(-168.0, 166.5)]},
	{"id": "mere_causeway", "w": 1.6, "pts": [Vector2(138.0, 81.0), Vector2(144.0, 109.5), Vector2(150.0, 139.5), Vector2(156.0, 163.5)]},
	{"id": "south_track", "w": 1.4, "pts": [Vector2(-168.0, 166.5), Vector2(-120.0, 181.5), Vector2(-77.0, 193.0), Vector2(-37.0, 187.0), Vector2(3.0, 193.0), Vector2(114.0, 175.5), Vector2(156.0, 163.5)]},
	# the Marches (docs/r37_expansion.md)
	{"id": "weir_track", "w": 1.4, "pts": [Vector2(-290.6, 86.5), Vector2(-292.0, 75.5), Vector2(-292.6, 65.0), Vector2(-290.0, 56.5), Vector2(-282.0, -16.5), Vector2(-282.0, -76.5), Vector2(-294.0, -130.5), Vector2(-300.0, -139.5)]},
	# (map audit, 18 Nov: it left the road on the Sorrow's west bank and waded 1.1-1.3 m down the river's bend for 15 m;
	# it leaves Weirford's bridge on the east bank now)
	{"id": "siege_track", "w": 1.4, "pts": [Vector2(-290.0, 86.5), Vector2(-289.6, 92.5), Vector2(-292.0, 95.6), Vector2(-304.0, 95.9), Vector2(-307.0, 104.5), Vector2(-306.67, 135.17), Vector2(-307.5, 146.0), Vector2(-303.5, 152.5), Vector2(-294.0, 154.5), Vector2(-284.0, 157.5), Vector2(-276.0, 162.5), Vector2(-273.5, 169.5), Vector2(-277.3, 176.0), Vector2(-280.3, 180.5), Vector2(-281.7, 185.0), Vector2(-281.4, 190.0), Vector2(-278.6, 197.0), Vector2(-275.2, 204.0), Vector2(-277.0, 210.0), Vector2(-285.5, 216.56), Vector2(-280.0, 232.5), Vector2(-282.0, 247.5)]},     # (round the palisade's east end and under the siege tower's drawbridge to the skull's mouth: it ran through the palisade, a trebuchet and the skull)
	{"id": "spire_track", "w": 1.4, "pts": [Vector2(321.0, 106.5), Vector2(321.0, 61.5), Vector2(339.0, 28.5), Vector2(357.0, 27.0), Vector2(364.0, 13.5)]},   # (r39 zone fit: the track ends at the foot of the Spire's stair on the south spur, it ended under the cliff)
	{"id": "anchor_track", "w": 1.4, "pts": [Vector2(270.0, 88.5), Vector2(261.0, 43.5), Vector2(258.0, -16.5), Vector2(267.0, -76.5), Vector2(294.0, -121.5), Vector2(311.0, -166.5), Vector2(312.0, -184.5), Vector2(313.0, -190.5)]},
	{"id": "salt_track", "w": 1.4, "pts": [Vector2(321.0, 106.5), Vector2(321.0, 140.5), Vector2(318.0, 253.5), Vector2(294.0, 301.5)]},        # the Brine Road: straight from Saltmarket to the pump tower (realm_pois_east_works.gd), so it is not in MEANDER_IDS
	{"id": "downs_track", "w": 1.4, "pts": [Vector2(-282.0, 247.5), Vector2(-225.0, 277.5), Vector2(-165.0, 268.5), Vector2(-118.0, 254.5), Vector2(-97.0, 249.8), Vector2(-81.0, 251.0), Vector2(-37.0, 249.0), Vector2(80.0, 277.5), Vector2(165.0, 262.5), Vector2(240.0, 283.5), Vector2(294.0, 301.5)]},
	# the Crowns' foot, east-west: the two boss corners are joined to the old north (through the wall's breaches)
	{"id": "crowns_west", "w": 1.4, "pts": [Vector2(-294.0, -130.5), Vector2(-267.0, -124.5), Vector2(-227.5, -144.5), Vector2(-213.5, -142.5), Vector2(-203.5, -138.5), Vector2(-195.5, -134.5)]},
	{"id": "crowns_east", "w": 1.4, "pts": [Vector2(294.0, -121.5), Vector2(273.0, -127.5), Vector2(252.0, -124.5), Vector2(234.0, -118.5), Vector2(219.0, -117.0), Vector2(207.0, -115.5), Vector2(196.5, -120.0), Vector2(192.0, -124.5)]},
	{"id": "oss_lane", "w": 1.4, "pts": [Vector2(-77.0, 193.0), Vector2(-78.5, 200.0), Vector2(-77.0, 206.5)]}, {"id": "lych_way", "w": 1.5, "pts": [Vector2(-102.75, 73.2), Vector2(-102.75, 88.5), Vector2(-96.75, 105.0), Vector2(-85.5, 120.0), Vector2(-78.75, 136.5), Vector2(-88.0, 172.0), Vector2(-86.0, 183.0), Vector2(-77.0, 193.0)]},   # south_track to the Pilgrims' Landing; the Lych Way, the road to south_track past the orchard watch (a walled hollow way z 101..123; ossuary_ground.gd)
	{"id": "downs_link", "w": 1.4, "pts": [Vector2(3.0, 193.0), Vector2(19.0, 217.0), Vector2(90.0, 261.5), Vector2(80.0, 277.5)]},     # the Waiting Field to the downs, east of the mausoleum
	{"id": "siege_gate", "w": 1.4, "pts": [Vector2(-307.5, 146.0), Vector2(-309.3, 154.5), Vector2(-309.4, 162.5), Vector2(-308.5, 171.0)]},     # siege_track's spur in by the palisade's north gate
] + RealmReaches.PATHS

## The tracks and lanes wander between their vertices (which stay where BASE_PATHS puts them): the line swings up
## to MEANDER m aside and back, a point every MEANDER_STEP; a leg under two steps stays straight. Everything that walks PATHS gets that
## line; the main road keeps its own (lore/road.gd). What is drawn along a way (the carved ground, its wear, the ruts) follows way_curve().
const MEANDER_IDS := {"west_track": 2.4, "moor_track": 2.4, "necropolis_way": 2.2, "orchard_lane": 2.2,
	"mere_causeway": 2.0, "south_track": 2.6, "weir_track": 2.4, "siege_track": 2.4, "spire_track": 2.0,
	"anchor_track": 2.4, "crowns_west": 2.2, "crowns_east": 2.2, "downs_track": 2.8, "downs_link": 1.6, "meadow_way": 2.0, "charcoal_way": 1.4}
const MEANDER_STEP := 6.0
static var PATHS: Array = _meander(BASE_PATHS)


static func _meander(base: Array) -> Array:
	var out: Array = []
	for path: Dictionary in base:
		var amp := float(MEANDER_IDS.get(String(path.id), RealmReaches.MEANDER.get(String(path.id), 0.0)))
		if amp <= 0.0:
			out.append(path)
			continue
		var src: Array = path.pts
		var pts: Array = [src[0]]
		var walked := 0.0
		var seed_f := float(String(path.id).hash() % 1000) * 0.01
		for i in src.size() - 1:
			var a: Vector2 = src[i]
			var b: Vector2 = src[i + 1]
			var ab := b - a
			var ln := ab.length()
			var side := Vector2(-ab.y, ab.x) / maxf(ln, 0.001)
			var n := maxi(1, int(ln / MEANDER_STEP))
			for k in range(1, n):
				var t := float(k) / float(n)
				var s := walked + ln * t
				var wave := sin(s * TAU / 34.0 + seed_f) * 0.7      # (one long wave: a 13 m one on top, sampled every 6 m, was a zigzag of 40-degree corners)
				pts.append(a + ab * t + side * amp * wave * sin(PI * t))
			pts.append(b)
			walked += ln
		var np := path.duplicate()
		np["pts"] = pts
		out.append(np)
	return out

## A way's points as the curve it is worn along: every corner rounded over the 3 m on either side of it (less where the next corner is
## nearer), no more than a metre inside a right angle. The ends stay.
static func way_curve(pts: Array) -> Array[Vector2]:
	var out: Array[Vector2] = [pts[0]]
	for i in range(1, pts.size() - 1):
		var v: Vector2 = pts[i]
		var to_a: Vector2 = (pts[i - 1] as Vector2) - v
		var to_b: Vector2 = (pts[i + 1] as Vector2) - v
		var a := v + to_a * minf(0.5, 3.0 / maxf(to_a.length(), 0.001))
		var b := v + to_b * minf(0.5, 3.0 / maxf(to_b.length(), 0.001))
		for k in 5:
			var t := float(k) * 0.25
			out.append(a.lerp(v, t).lerp(v.lerp(b, t), t))
	out.append(pts[-1])
	return out


## The crossing (RealmRift, rift/crossing.gd): the Cinder Way from the rift's south rim to the summit ward (the only way up): a stair
## down the south-west ledge, a causeway on basalt over the crust, a stair cut up the Ward Crag.
const CROSSING_FOOT := Vector3(0.0, 0.6, -8.0) + Endgame.O
const CROSSING_HEAD := SUMMIT_WARD

## Boss / landmark anchors (centre on the ground; y from the terrain).
## r34: the henge moved 14 m west and 6 m north onto a broader hill so its raid floor (RAIDS "henge",
## r 49.6 since the 1.6x) clears the Glimmer Glade and west_way; the stair foot moved with it.
const HENGE_C := Vector2(-129.0, -52.5)                     ## ThornHenge.C xz (r33: (-72, -18))
const HENGE_STAIR_FOOT := Vector2(-77.7, -28.0)              ## end of west_way (18 Nov: out with the 1.6x raid floor, on the flight's old line)
const CHAPEL_C := Vector2(-108.0, 61.5)
const GLADE_C := Vector2(-42.0, 31.5)                     ## (18 Nov: from (-38, 8), which the henge's 1.6x floor and skirt took)
const BARROWS_C := Vector2(117.0, -79.5)
const OSSUARY_GATE := Vector3(-77.0, 5.2, 206.5)          ## the Pilgrims' Landing: where the lane ends and the stone bridge begins (OssFrame.LANDING)


## r34: inside the streamed crypt or its reserved pit hall.
static func in_ossuary(p: Vector3) -> bool:
	return OSSUARY.has_point(p) or OSSUARY_HALL.has_point(p)


## r34: the raid footprint record for a boss arena id ("henge", "summit"), or {}.
static func raid(id: String) -> Dictionary:
	for r: Dictionary in RAIDS:
		if r.id == id:
			return r
	return {}


## Designed landform. Smooth, deterministic, cheap: the land's big shapes only.
## - meadow basin round Hearthward at ~0, the Pilgrims' Road plain south at ~0.5
## - Thornwood: rolling hills to ~9, Thorn Henge on a broad hilltop (its raid floor levelled at 9)
## - Hollow Fen: low, -1.5 .. 0, with pools below the water line (-0.9)
## - the Ashen Rift: the kept chasm (old baked terrain) down to below the lava
## - the summit crag under the summit platform, and the Crowns rising to ~45 at the north edge
## - r34: the Lanternless Moor's high heath and tor, the Founder's Pits' bench and slag heaps, the
##   Saints' Quarry's benches cut into the Crowns' foot (post_detail), Corvin's Mere's basin, the
##   Waiting Field's slope, the Cinder Orchard's shelf, the southern downs and low rims at the edges
## - outside BOUNDS the ground climbs into a horizon ring of hills so the edge is never seen
static func macro_height(x: float, z: float) -> float:
	return final_shape(x, z, macro_dry(x, z))


## macro_height without the water shapes (the river's bed, the lake, the Well): RealmLand adds its detail
## noise and hollow floors to this, then final_shape, so the floors cannot lift a riverbed.
static func macro_dry(x: float, z: float) -> float:
	return _land(DRY, x, z, 0.0)


## r34: shapes that must survive the detail noise (RealmLand calls this after its noise, and again after
## the kept core's old heights): the Saints' Quarry's benches and the raid floors.
static func post_detail(x: float, z: float, h: float) -> float:
	return _land(DETAIL, x, z, h)


## the Saints' Quarry: benches 6 m wide and 3.2 m high round a floor at y 1 (land_q/layout_q.gd quarry_cut).
const QUARRY_C := Vector2(-190.5, -172.5)


## landform anchors the region agents build on (Foundation agent). The raid floors, RIVER, LAKE_*, SPIRE_C and WELL_* above are the rest.
const PANS := Rect2(240.0, 151.5, 147.0, 192.0)             ## the White Pans' flat
const OAK_C := Vector2(-107.0, 265.0)                       ## the Grandmother Oak's knoll
const SPIRE_Y := LAKE_Y + 12.0                             ## the Spire's bluff top (a plateau r 8, walls to r 20)
const WELL_FLOOR_Y := -17.0                                ## the sinkhole's floor; its pool stands 0.8 m above it
const WELL_POOL_Y := -16.2
const WELL_POOL_R := 9.0                                   ## the floor's flat, with the pool, radius
## A low bank, its ditch outside, ringing the fallen Hierarch (centre: his skull), open at the "breaches" (bearings in degrees, 0 = east,
## 90 = south: the palisade gate, the gap beside the siege tower); it runs out at the river and at the March Wall's foot.
const SIEGE_RINGS := [{"c": Vector2(-309.0, 205.5), "r": 43.0, "breaches": [-90.0, -35.0, 48.0, 135.0]}]
const SIEGE_RECT := Rect2(-361.0, 167.5, 100.0, 130.0)


## Water and basins, applied last (after RealmLand's hollow floors, which would lift them): Stillwater's basin and the Spire's
## bluff, the Well of Echoes' sinkhole, the Ossuary's pit; the Sorrow's channel (`river`); the signature landmarks
## (docs/world_aaa/landmarks.md: the Falling Mountain and its pool, the Drowned Tower's isle, the Moonbridge's crest).
static func final_shape(x: float, z: float, h: float, river := true) -> float:
	var v := _land(FINAL, x, z, h)
	var dh := Vector2(x, z).distance_to(HERONS_C)
	if dh < 15.0:
		v = lerpf(v, LAKE_Y - 0.55, 1.0 - smoothstep(9.0, 15.0, dh))
	return LandmarkSites.landmark_shape(x, z, river_shape(x, z, v) if river else v)


# --- the Sorrow ----------------------------------------------------------------------------------
static var _rv := PackedVector2Array()           ## the centreline, a Catmull-Rom of RIVER.pts every ~3 m
static var _rv_s := PackedFloat32Array()         ## arc length at each sample
static var _rv_w := PackedFloat32Array()         ## the bed's half width at each sample


## Build the river's samples (call once, on the main thread, before any threaded height pass).
static func prepare() -> void:
	LQ.prepare()                                   # the frozen land's own river (the land reads it: _land)
	# both road indexes now, on the main thread: built lazily inside the threaded height pass, two threads could build the same
	# static index at once (an "Out of bounds get index" in path_index_q during a land-cache rebuild, 25 Nov)
	if not PathIndex.built:
		PathIndex.build(PATHS, BOUNDS)
	if not LQ.PathIndex.built:
		LQ.PathIndex.build(LQ.PATHS, LQ.BOUNDS)
	if not _rv.is_empty():
		return
	var pts: Array = RIVER.pts
	var n := pts.size()
	var out := PackedVector2Array()
	var join := 0
	for i in n - 1:
		if i == LandmarkSites.RIVER_HEAD.size():      # (the head's stream ends, the valley's river begins)
			join = out.size()
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var steps := maxi(2, int(p1.distance_to(p2) / 3.0))
		for k in steps:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(k) / float(steps)))
	out.append(pts[n - 1])
	var ss := PackedFloat32Array()
	var acc := 0.0
	for i in out.size():
		if i > 0:
			acc += out[i].distance_to(out[i - 1])
		ss.append(acc)
	var ws := PackedFloat32Array()
	for i in out.size():
		var place := 0.0
		for f: Array in _frames():
			if RIVER_PLACES.has(f[4]):
				place = maxf(place, _frame_w(f, out[i]))
		ws.append(lerpf(RIVER_W_HEAD, lerpf(float(RIVER.w), RIVER_W_PLACE, place), smoothstep(0.0, 16.0, ss[i] - ss[join])))
	_rv_s = ss
	_rv_w = ws
	_rv = out
	_frames()                                      # (both lazy tables now, on the main thread: two threaded height workers could
	load("res://core/world/realm/rift/scorch.gd").prepare()     # fill one at once when the heights hit the cache and the meshes miss)


## Nearest point on the river's centreline: Vector3(distance, z of that point, arc length). INF away.
static func river_near(x: float, z: float) -> Vector3:
	if x > -235.0 or x < -585.0:                   # (the spread river: its head at the Falling Mountain to the south edge)
		return Vector3(INF, 0.0, 0.0)
	if _rv.is_empty():
		prepare()
	var p := Vector2(x, z)
	var best := INF
	var bz := 0.0
	var bs := 0.0
	var lo := 0                              # the course runs north to south: start at z, walk out both ways
	var hi := _rv.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		lo = mid + 1 if _rv[mid].y < z else lo
		hi = hi if _rv[mid].y < z else mid
	var s0 := clampi(lo - 1, 0, _rv.size() - 2)
	for dir: int in [-1, 1]:
		var i := s0 if dir < 0 else s0 + 1
		while i >= 0 and i < _rv.size() - 1:
			var gap := (z - maxf(_rv[i].y, _rv[i + 1].y)) if dir < 0 else (minf(_rv[i].y, _rv[i + 1].y) - z)
			if gap > sqrt(best) + 3.0:
				break
			var a := _rv[i]
			var ab := _rv[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d := p.distance_squared_to(a + ab * t)
			if d < best:
				best = d
				bz = (a + ab * t).y
				bs = lerpf(_rv_s[i], _rv_s[i + 1], t)
			i += dir
	return Vector3(sqrt(best), bz, bs)


## Half width of the bed at arc length s.
static func river_w(s: float) -> float:
	var i := clampi(_rv_s.bsearch(s), 1, _rv_s.size() - 1)
	return lerpf(_rv_w[i - 1], _rv_w[i], clampf((s - _rv_s[i - 1]) / maxf(_rv_s[i] - _rv_s[i - 1], 0.0001), 0.0, 1.0))


## The water surface of the reach at z (hw 0: the stepped surface the water stands at; hw > 0 smooths the
## steps over 2 hw metres, for the bed and the banks).
static func river_level(z: float, hw := 0.0) -> float:
	var l := RIVER_L0
	for st: Array in RIVER_STEPS:
		var zb: float = st[0]
		var t := (1.0 if z >= zb else 0.0) if hw <= 0.0 else smoothstep(zb - hw, zb + hw, z)
		l -= float(st[1]) * t
	return l


## The channel cut into `h`: the bed RIVER_DEPTH under the reach's surface, a bank 0.55 m over it on both sides (it holds the water in
## whatever the land beside it does), and the bank eased back into the land. Every distance goes with the width (`k`).
static func river_shape(x: float, z: float, h: float) -> float:
	var nr := river_near(x, z)
	if nr.x > 32.0:
		return h
	var w := river_w(nr.z)
	var k := w / RIVER_W_PLACE
	if nr.x > w + 15.0 * k:
		return h
	var bed := river_level(nr.y, 2.0 * k) - RIVER_DEPTH
	var bank := river_level(nr.y, 9.0 * k) + 0.55
	var target := lerpf(bed, bank, smoothstep(w * 0.5, w + 1.4 * k, nr.x))
	return lerpf(h, target, 1.0 - smoothstep(w + 1.5 * k, w + 15.0 * k, nr.x))


## 0..1: how much of the point is the river's channel (paths are not levelled across it, no flora in it).
static func river_mask(x: float, z: float) -> float:
	var nr := river_near(x, z)
	if nr.x > 16.0:
		return 0.0
	var w := river_w(nr.z)
	var k := w / RIVER_W_PLACE
	return 1.0 - smoothstep(w + 0.6 * k, w + 3.5 * k, nr.x)


# --- Stillwater, the Spire's bluff -----------------------------------------------------------------

static func lake_e(p: Vector2) -> float:
	return sqrt(pow((p.x - LAKE_C.x) / LAKE_R.x, 2.0) + pow((p.y - LAKE_C.y) / LAKE_R.y, 2.0))


## The standing water level at xz, or NAN where the fen's own pools (LAKE_Y) rule: the river's reach (its bed and out to the crest of
## its banks: 16 m of floodplain on the river's level stood as walls of water across the fen's lower pools), the plunge pool, the
## lake, the Well's pit, the Ossuary's. RealmLand floods the cells of the ground that dips below it.
static func water_level_at(x: float, z: float) -> float:
	var nr := river_near(x, z)
	if nr.x < 14.0 and nr.x < river_w(nr.z) + RIVER_BAND:
		return river_level(nr.y)
	if Vector2(x, z).distance_to(LandmarkSites.POOL_C) < FALL_POOL_R:
		return RIVER_L0
	return _land(WATER, x, z, 0.0)


## Distance from a raid's centre on the scale of its depth `r`: an elliptical floor ("rx", its east-west half) is
## squeezed to a circle of radius r.
static func raid_d(r: Dictionary, p: Vector2) -> float:
	var d: Vector2 = p - (r.c as Vector2)
	if r.has("rx"):
		d.x *= float(r.r) / float(r.rx)
	return d.length()


## The raid floors (RAIDS): "level" pulls the ground to y inside r and blends back over `fall`; "clear" only cuts it down to y - 0.8
## inside r + 2 (the summit's deck stands over the chasm).
static func raid_shape(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	for r: Dictionary in RAIDS:
		var d := raid_d(r, p)
		var rr: float = r.r
		var fall: float = r.fall
		if d > rr + 2.0 + fall:
			continue
		var w := 1.0 - smoothstep(rr + 2.0, rr + 2.0 + fall, d)
		if String(r.mode) == "clear":
			h = lerpf(h, minf(h, float(r.y) - 0.8), w)
		else:
			h = lerpf(h, float(r.y), w)
	return h


## The named place at xz: the most specific region wins. A landmark circle owns its ground out to 0.8 r (falling off to 1.4 r) inside the
## larger rect round it, and of two places at full weight the smaller wins. The codex and the encounter tiers use this; biome_at does not.
static func region_at(x: float, z: float) -> Dictionary:
	var best := {}
	var best_s := 0.0
	for r: Dictionary in REGIONS:
		var sc := place_score(r, x, z)
		if sc > best_s:
			best_s = sc
			best = r
	return best


## Selection score for region_at: a plateau weight plus a tiny bonus for being small.
static func place_score(r: Dictionary, x: float, z: float) -> float:
	var w := place_weight(r, x, z)
	if w <= 0.0:
		return 0.0
	return w + 0.01 * (1.0 - clampf(_area(r) / 60000.0, 0.0, 1.0))


## 1.0 inside a rect or within 0.8 r of a circle's centre, then a smooth falloff (rect: 18 m, circle:
## to 1.4 r, where region_weight also ends).
static func place_weight(r: Dictionary, x: float, z: float) -> float:
	var p := Vector2(x, z)
	if r.has("rect"):
		var q := p
		if String(r.id) in MARCHES_IDS:
			q += _mwarp(p)                     # the Marches' names meet along wandering lines
		var w := _rect_w(q, r.rect, 18.0)
		if r.has("blobs"):
			for b: Dictionary in r.blobs:
				w = maxf(w, _circle_w(p, b.c, float(b.r)))
		return w
	return _circle_w(p, r.c, float(r.get("name_r", r.r)))


## A circle's plateau weight: 1.0 within 0.8 r of the centre, falling to 0 at 1.4 r.
static func _circle_w(p: Vector2, c: Vector2, rr: float) -> float:
	var t := clampf(1.0 - (p.distance_to(c) - rr * 0.8) / (rr * 0.6), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _area(r: Dictionary) -> float:
	if r.has("rect"):
		return (r.rect as Rect2).get_area()
	return PI * float(r.r) * float(r.r)


static func region_weight(r: Dictionary, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var w: float
	if r.has("rect"):
		w = _rect_w(p + _warp(p) + (_mwarp(p) if String(r.id) in MARCHES_IDS else Vector2.ZERO), r.rect, 18.0)      # ragged land edges
		if r.has("blobs"):
			for b: Dictionary in r.blobs:
				w = maxf(w, _bump(p, b.c, float(b.r) * 1.4))
	else:
		w = _bump(p, r.c, float(r.r) * 1.4)
	if w > 0.0 and String(r.id) in MARCHES_IDS:
		w *= marches_mask(p)                         # the Marches' land never bleeds into the old Realm's biomes
	return w


## The regions added beyond OLD_BOUNDS (the Outer Marches and the Southern Downs).
const MARCHES_IDS := ["weirford", "sorrow", "plinth", "siege", "stillwater", "anchorholds", "saltmarket", "saltpans", "downs", "oak", "well"] + RealmReaches.IDS


## 0 inside OLD_BOUNDS, easing to 1 over 12 m outside it.
static func marches_mask(p: Vector2) -> float:
	return smoothstep(0.0, 12.0, _out_dist(p, OLD_BOUNDS))


## The landform biome (footsteps, weather, wildlife, ambience): the heaviest region by its blend
## weight, as RealmLand painted the ground. Not region_at: a place's name may sit on another's land
## (the summit circle reaches over the Ashen Rift's chasm, whose own ground must stay).
static func biome_at(x: float, z: float) -> String:
	var best := {}
	var best_w := 0.0
	for r: Dictionary in REGIONS:
		var w := region_weight(r, x, z)
		if w > best_w:
			best_w = w
			best = r
	return "ash" if preload("res://core/world/realm/rift/scorch.gd").burn(x, z) > 0.55 else String(best.get("biome", "meadow"))      # the Ashen Rift's burn (far north-east)


## Ground height from the real terrain (after RealmLand), or the macro shape before it exists.
static func ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	if space:
		# nudged a few mm: a ray exactly on a terrain grid edge can slip through the trimesh (Jolt)
		x += 0.0037
		z += 0.0029
		# through whatever stands there already (a wall, a prop, a rock) to the land itself: on the first hit alone, anything
		# built before the caller answered with macro_height, up to 0.25 m off the land (zz/building_ground: the pieces seated on
		# it hung that much over the ground beside a wall or a rock)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 120, z), Vector3(x, -60, z), 1)
		var ex: Array[RID] = []
		for i in 8:
			q.exclude = ex
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				break
			if String((hit.collider as Node).name).begins_with("Terrain"):
				return (hit.position as Vector3).y
			ex.append(hit.rid)
	return land_y(x, z)


## The land's height at (x, z) with no ray: the terrain's own triangles while the Realm builds, the ground as built after it, and
## macro_height (the planned shape: metres off in places) only before there is a land.
static func land_y(x: float, z: float) -> float:
	var g := TerrainStamp.ground_at(x, z)
	return g if not is_nan(g) else float(load("res://core/world/realm/realm_land.gd").height_at(x, z))      # (by path: it reads this file)


## Distance from p to the nearest path's edge (centreline minus half width). Called tens of thousands of times by
## the build: path_index.gd packs PATHS' segments into three grids of the segments near each cell (exactly the full scan's result).
static func path_dist(p: Vector2) -> float:
	if not PathIndex.built:
		PathIndex.build(PATHS, BOUNDS)
	return PathIndex.dist(p)


## The path segments that can come within `margin` of rect r (by their bounds): [a, b, w] each: all that a caller testing many points
## of r against path_dist(q) < margin needs.
static func path_segs_near(r: Rect2, margin: float) -> Array:
	var out: Array = []
	for path: Dictionary in PATHS:
		var pts: Array = path.pts
		var w := float(path.w)
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			if Rect2(a, Vector2.ZERO).expand(b).grow(w + margin + 0.01).intersects(r, true):
				out.append([a, b, w])
	return out


## A smooth offset (up to ~7 m): regions' land meets along wandering lines (painting and landform only, never names).
static func _warp(p: Vector2) -> Vector2:
	return Vector2(sin(p.y * 0.09 + 1.3) + 0.6 * sin(p.y * 0.21 + p.x * 0.05),
		sin(p.x * 0.08 + 0.4) + 0.6 * sin(p.x * 0.19 - p.y * 0.06)) * 4.4


## The Marches' own wander (long waves, up to ~12 m): their regions' edges are not ruled lines.
static func _mwarp(p: Vector2) -> Vector2:
	return Vector2(sin(p.y * 0.047 + 2.1) + 0.7 * sin(p.y * 0.113 + p.x * 0.031),
		sin(p.x * 0.052 - 0.9) + 0.7 * sin(p.x * 0.131 + p.y * 0.041)) * 6.5


static func _bump(p: Vector2, c: Vector2, r: float) -> float:
	var t := clampf(1.0 - p.distance_to(c) / r, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _rect_w(p: Vector2, r: Rect2, fall: float) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	var d := Vector2(dx, dz).length()
	var t := clampf(1.0 - d / fall, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _out_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dz).length()
