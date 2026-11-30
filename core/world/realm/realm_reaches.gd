class_name RealmReaches
extends RefCounted
## The Far Reaches (docs/far_reaches.md): the Realm doubled again, from 520 x 390 m (the Outer Marches and the
## Southern Downs, MARCH_BOUNDS) to 740 x 548 m (RealmLayout.BOUNDS: x -370..370, z -150..398). A ring of new
## country round the Marches: the West Reach beyond the Sorrow, the East Reach beyond the Pans and the
## Anchorholds, the Deep South below the downs' scarp. The Crowns stay the north wall the whole width.
##
## This file is the contract for that ground, the way RealmLayout is for the rest: RealmLayout appends REGIONS,
## PATHS, SLOTS, MEANDER and IDS to its own tables and calls shape() for the landform. Nothing inside
## MARCH_BOUNDS moves except where the new ground meets it (the downs fall away south in a scarp; the Sorrow runs
## on to the new south edge). No class here references RealmLayout's constants (they reference these).

const MARCH_BOUNDS := Rect2(-260.0, -150.0, 520.0, 390.0)    ## the Marches' Realm (the Outer Marches and the downs)

## Regions (RealmLayout.REGIONS' schema). Tiers rise with the distance from Hearthward, one step past the Marches:
## the country round the towns 2 (the towns themselves are safe places: SpawnRules.SAFE), the wild between them 3,
## the far corners 4 (the Greyfell, the Bellfall, the Thousand Cairns). Tiers.REGION_BASE keeps the same numbers.
const REGIONS := [
	# --- the West Reach (beyond the Sorrow) ---------------------------------------------------------------
	{"id": "greyfell", "name": "The Greyfell", "rect": Rect2(-555.0, -241.5, 165.0, 150.0), "blobs": [{"c": Vector2(-408.0, -115.5), "r": 24.0}], "biome": "crag", "tier": 4,
		"purpose": "a high grey fell at the Crowns' west corner; the Order's Broken Keep on its crag, a garrison that never stood down",
		"lore": "The Order's last keep in the west watched the pass for a sky that never came. Its garrison still keeps the watch."},
	{"id": "lanternwood", "name": "The Lanternwood", "rect": Rect2(-555.0, -91.5, 165.0, 177.0), "biome": "oldforest", "tier": 3,
		"purpose": "a deep old wood where cold fungus lights the ground blue; wisps, a ring of giant caps, the road's last milestone",
		"lore": "Nothing burns in the Lanternwood and nothing needs to. The light grows out of the dead."},
	{"id": "kingsbarrows", "name": "The Kings' Barrows", "rect": Rect2(-555.0, 85.5, 165.0, 252.0), "biome": "heath", "tier": 3,
		"purpose": "a long heather ridge of great barrows and a stone row; the King's Barrow is open",
		"lore": "Before the Order, before the Rooted, kings were laid on this ridge with their faces to the west. One door stands open."},
	{"id": "reedmere", "name": "The Reedmere", "rect": Rect2(-555.0, 337.5, 225.0, 243.0), "biome": "fen", "tier": 3,
		"purpose": "where the Sorrow spreads into reed meres; Reedholm's stilt-houses and the heron fishers",
		"lore": "The Sorrow loses its banks here and forgets it was a river. The Reedholm folk fish it by lamp."},
	# --- the Deep South (below the downs' scarp) -----------------------------------------------------------
	{"id": "fallow", "name": "Fallowmere", "rect": Rect2(-330.0, 343.5, 192.0, 237.0), "biome": "meadow", "tier": 2,
		"purpose": "a farming hamlet in the low fields: the tithe barn, the fold, hedged strips gone to seed",
		"lore": "Fallowmere grew the Order's bread. Half its fields are fallow now, and the other half are graves."},
	{"id": "arches", "name": "The Long Arches", "rect": Rect2(-138.0, 343.5, 276.0, 237.0), "biome": "heath", "tier": 3,
		"purpose": "the Order's great aqueduct striding across a dry valley; its castellum and the broken span",
		"lore": "The Order carried the Crowns' snow south to the fields on a road of arches. The water stopped when the sky did."},
	{"id": "southwood", "name": "The Southwood", "rect": Rect2(138.0, 343.5, 255.0, 237.0), "biome": "oldforest", "tier": 3,
		"purpose": "a dark wood of hollies and oaks; the charcoal burners' ruin, the witch's hollow, the things that hunt it",
		"lore": "The charcoal burners stayed when the town went north. Their stacks still smoke on nights without wind."},
	# --- the East Reach (beyond the Pans and the Anchorholds) ----------------------------------------------
	{"id": "bellfall", "name": "The Bellfall", "rect": Rect2(459.0, 109.5, 96.0, 57.0), "biome": "crag", "tier": 3,
		"purpose": "a crater in the fields under Lastlight's south wall where the Order's own bell came down: the bell, cracked, half sunk in scorched rock (the Crowns' east corner is the Stair's: Endgame)",
		"lore": "Not the Founder's. The Order hung its own bell over the summit on the Night, and the sky let it fall."},
	{"id": "lastlight", "name": "Lastlight", "rect": Rect2(390.0, -76.5, 165.0, 204.0), "biome": "meadow", "tier": 2,
		"purpose": "the walled waystation at the road's east end: a gate that stays shut, an inn, a watch, travellers",
		"lore": "The last lamp the pilgrims saw before the road turned to the mountain. Lastlight still lights it."},
	{"id": "nave", "name": "The Drowned Nave", "rect": Rect2(390.0, 127.5, 165.0, 207.0), "biome": "fen", "tier": 3,
		"purpose": "a cathedral the Order never finished, its nave flooded to the knee; moon shafts through the broken vault",
		"lore": "They built the nave first and the floor last. The water came in before the floor did."},
	{"id": "cairns", "name": "The Thousand Cairns", "rect": Rect2(390.0, 334.5, 165.0, 246.0), "biome": "heath", "tier": 4,
		"purpose": "a high windy heath of cairns, one for every pilgrim who turned back; the Cairn Tower at its crown",
		"lore": "Every stone is a pilgrim who turned for home. Nobody has counted them, and nobody should."},
]

## The new regions' ids (RealmLayout appends them to MARCHES_IDS: their names meet along long waves).
const IDS := ["greyfell", "lanternwood", "kingsbarrows", "reedmere", "fallow", "arches", "southwood", "bellfall", "lastlight", "nave", "cairns"]

## Suggested slots (RealmLayout.SLOTS' schema; checked by zz/layout_r34_test). Builders may move a slot a few
## metres; a region agent edits only its own regions' entries.
const SLOTS := {
	"greyfell": [
		{"kind": "fire", "at": Vector2(-465.0, -115.5), "note": "fell_track's head, under the keep's crag"},
		{"kind": "poi", "at": Vector2(-477.0, -178.5), "note": "the Broken Keep on its crag"},
		{"kind": "poi", "at": Vector2(-421.5, -199.5), "note": "the fell shrine under the Crowns"},
		{"kind": "camp", "at": Vector2(-506.0, -167.0), "note": "the keep's west bailey (on its terrace)"},
		{"kind": "camp", "at": Vector2(-432.0, -163.5), "note": "the scree east of the crag"}],
	"lanternwood": [
		{"kind": "fire", "at": Vector2(-438.0, 4.5), "note": "beside fell_track in a lit clearing"},
		{"kind": "poi", "at": Vector2(-495.0, -28.5), "note": "the ring of giant caps"},
		{"kind": "poi", "at": Vector2(-525.0, 49.5), "note": "the Last Milestone at the road's west end"},
		{"kind": "camp", "at": Vector2(-442.5, 49.5), "note": "the deep wood"},
		{"kind": "camp", "at": Vector2(-423.0, -61.5), "note": "the wood's north edge"}],
	"kingsbarrows": [
		{"kind": "fire", "at": Vector2(-477.0, 127.5), "note": "barrow_track at the ridge's north end"},
		{"kind": "poi", "at": Vector2(-517.5, 211.5), "note": "the King's Barrow, its door open"},
		{"kind": "poi", "at": Vector2(-450.0, 175.5), "note": "the stone row along the ridge"},
		{"kind": "camp", "at": Vector2(-466.5, 238.5), "note": "between the barrows"},
		{"kind": "camp", "at": Vector2(-444.0, 277.5), "note": "the ridge's south shoulder"}],
	"reedmere": [
		{"kind": "fire", "at": Vector2(-474.0, 436.5), "note": "Reedholm's landing"},
		{"kind": "poi_wet", "at": Vector2(-465.0, 402.0), "note": "Reedholm's stilt-houses (the net-hall's pool)"},
		{"kind": "poi_wet", "at": Vector2(-510.0, 523.5), "note": "the heron stones in the mere"},
		{"kind": "camp", "at": Vector2(-378.0, 511.5), "note": "the east reeds"},
		{"kind": "camp", "at": Vector2(-526.5, 369.0), "note": "the north meres"}],
	"fallow": [
		{"kind": "fire", "at": Vector2(-219.0, 421.5), "note": "the hamlet's green"},
		{"kind": "poi", "at": Vector2(-246.0, 442.5), "note": "the hamlet: the tithe barn, the farmhouse, the fold"},
		{"kind": "poi", "at": Vector2(-180.0, 517.5), "note": "the drowned strips and the scarecrow field"},
		{"kind": "camp", "at": Vector2(-294.0, 532.5), "note": "the far fields"}],
	"arches": [
		{"kind": "fire", "at": Vector2(-36.0, 460.5), "note": "beside arches_way under the arches"},
		{"kind": "poi", "at": Vector2(0.0, 496.5), "note": "the Long Arches over the valley"},
		{"kind": "poi", "at": Vector2(-90.0, 511.5), "note": "the castellum, the aqueduct's water tower"},
		{"kind": "camp", "at": Vector2(45.0, 535.5), "note": "the valley floor south of the arches"},
		{"kind": "camp", "at": Vector2(90.0, 412.5), "note": "the broken span's rubble"}],
	"southwood": [
		{"kind": "fire", "at": Vector2(225.0, 427.5), "note": "beside arches_way at the wood's edge"},
		{"kind": "poi", "at": Vector2(253.5, 478.5), "note": "the charcoal burners' ruin"},
		{"kind": "poi", "at": Vector2(339.0, 526.5), "note": "the witch's hollow"},
		{"kind": "camp", "at": Vector2(180.0, 385.5), "note": "the burners' clearing"},
		{"kind": "camp", "at": Vector2(378.0, 423.0), "note": "the holly brakes"},
		{"kind": "camp", "at": Vector2(364.5, 373.5), "note": "the wood's north-east edge"}],
	"bellfall": [
		{"kind": "fire", "at": Vector2(483.0, 127.5), "note": "bellfall_way at the crater's west lip"},
		{"kind": "poi", "at": Vector2(525.0, 136.5), "note": "the fallen bell in its crater"},
		{"kind": "camp", "at": Vector2(498.0, 148.5), "note": "the crater's west lip"},
		{"kind": "camp", "at": Vector2(502.0, 168.0), "note": "the crater's south apron (outside the bell's site, 10 m+ inside BOUNDS)"}],
	"lastlight": [
		{"kind": "fire", "at": Vector2(477.75, 66.75), "note": "the town's yard, inside the gate (off bell_track)"},
		{"kind": "poi", "at": Vector2(483.0, 43.5), "note": "Lastlight: the inn, the lamp tower, the watch"},
		{"kind": "poi", "at": Vector2(535.0, 82.0), "note": "the shut East Gate at the road's end (on the curtain's line)"},
		{"kind": "camp", "at": Vector2(402.0, 7.5), "note": "under the rift's west berm, off bell_link"}],
	"nave": [
		{"kind": "fire", "at": Vector2(444.0, 151.5), "note": "nave_track on the mere's north shore"},
		{"kind": "poi_wet", "at": Vector2(477.0, 226.5), "note": "the Drowned Nave"},
		{"kind": "camp", "at": Vector2(523.5, 174.0), "note": "the east shore"},
		{"kind": "camp", "at": Vector2(433.5, 294.0), "note": "the south shore"}],
	"cairns": [
		{"kind": "fire", "at": Vector2(450.0, 412.5), "note": "southwood_way's end on the heath"},
		{"kind": "poi", "at": Vector2(490.5, 469.5), "note": "the Cairn Tower"},
		{"kind": "camp", "at": Vector2(519.0, 388.5), "note": "the north cairns"},
		{"kind": "camp", "at": Vector2(453.0, 535.5), "note": "the south cairns"}],
}

## Ways (RealmLayout.BASE_PATHS' schema). The road itself runs on to the new edges (RealmLayout's road entry).
## Junctions sit exactly on another way's vertex.
const PATHS := [
	{"id": "fell_track", "w": 1.4, "pts": [Vector2(-450.0, 68.1), Vector2(-447.0, 28.5), Vector2(-450.0, -16.5), Vector2(-459.0, -61.5), Vector2(-468.0, -90.0), Vector2(-475.5, -99.0)]},     # (map audit: ends at the keep stair's foot; it ended 6 m east of the stair's middle, among the crag's boulders)
	{"id": "barrow_track", "w": 1.4, "pts": [Vector2(-495.0, 61.5), Vector2(-489.0, 103.5), Vector2(-477.0, 148.5), Vector2(-480.0, 208.5), Vector2(-477.0, 268.5), Vector2(-480.0, 331.5), Vector2(-477.0, 391.5), Vector2(-474.0, 427.5)]},
	{"id": "reed_ford", "w": 1.4, "pts": [Vector2(-474.0, 427.5), Vector2(-438.0, 439.5), Vector2(-399.0, 442.5), Vector2(-354.0, 436.5), Vector2(-294.0, 430.5), Vector2(-228.0, 427.5)]},
	{"id": "fallow_way", "w": 1.6, "pts": [Vector2(-225.0, 277.5), Vector2(-225.0, 328.5), Vector2(-222.0, 376.5), Vector2(-228.0, 427.5)]},
	{"id": "arches_way", "w": 1.6, "pts": [Vector2(-228.0, 427.5), Vector2(-165.0, 448.5), Vector2(-90.0, 460.5), Vector2(0.0, 466.5), Vector2(90.0, 460.5), Vector2(165.0, 442.5), Vector2(225.0, 436.5), Vector2(300.0, 427.5)]},
	{"id": "arches_link", "w": 1.4, "pts": [Vector2(165.0, 262.5), Vector2(156.0, 322.5), Vector2(126.0, 376.5), Vector2(99.0, 424.5), Vector2(90.0, 460.5)]},
	{"id": "salt_south", "w": 1.4, "pts": [Vector2(294.0, 301.5), Vector2(306.0, 343.5), Vector2(309.0, 385.5), Vector2(300.0, 427.5)]},
	{"id": "southwood_way", "w": 1.4, "pts": [Vector2(300.0, 427.5), Vector2(354.0, 415.5), Vector2(405.0, 406.5), Vector2(450.0, 403.5), Vector2(480.0, 433.5), Vector2(486.75, 449.25)]},     # (map audit: ends at the Cairn Tower's foot, not 3 m into its stepped base)
	# Lastlight's yard out through the north postern to the rift's forecourt (rift_rim, RealmLayout): the end of the road
	{"id": "bell_track", "w": 1.4, "pts": [Vector2(477.0, 82.5), Vector2(456.0, 37.5), Vector2(465.0, 16.5)]},
	{"id": "nave_track", "w": 1.4, "pts": [Vector2(435.0, 88.5), Vector2(447.0, 124.5), Vector2(481.0, 159.0), Vector2(475.0, 181.5), NAVE_DOOR]},     # (the turn 14 m east round a 7 m pit; ends at the nave's dry door)
	{"id": "cairn_track", "w": 1.4, "pts": [NAVE_DOOR, Vector2(429.0, 235.5), Vector2(423.0, 283.5), Vector2(435.0, 337.5), Vector2(450.0, 403.5)]},
	# the Anchorholds' foot round the rift's west berm to its forecourt
	{"id": "bell_link", "w": 1.4, "pts": [Vector2(294.0, -121.5), Vector2(339.0, -133.5), Vector2(387.0, -139.5), Vector2(394.5, -94.5), Vector2(399.0, -49.5), Vector2(399.0, -13.5), Vector2(420.0, 2.0), Vector2(438.0, 6.0), Vector2(464.0, 4.0)]},     # (its last turns are the endgame's, moved rigidly with Endgame.O (+154): (266, 2) (284, 6) (310, 4) of the old Realm; the spread points ran it over the rift's west berm)
	# nave_track to the Bellfall's crater (the Order's bell) under Lastlight's south wall
	{"id": "bellfall_way", "w": 1.2, "pts": [Vector2(447.0, 124.5), Vector2(462.0, 127.5), Vector2(483.0, 132.0)]},     # (30 Nov, MAP-12: it began at (438, 127.5), 9.5 m off nave_track's turn, which moved 14 m east round the pit: it starts on that vertex now)
]

## These ways wander between their vertices (RealmLayout.MEANDER_IDS' schema: metres of swing).
const MEANDER := {"fell_track": 2.4, "barrow_track": 2.6, "reed_ford": 2.0, "fallow_way": 2.2, "arches_way": 2.4, "arches_link": 2.0,
	"salt_south": 2.0, "southwood_way": 2.4, "bell_track": 2.2, "nave_track": 2.0, "cairn_track": 2.4, "bell_link": 2.0, "bellfall_way": 1.4}

## The Sorrow runs on from the old south edge (-254, 240) across the Reedmere to the new south edge
## (RealmLayout.RIVER takes these after its own points).
const RIVER_ON := [Vector2(-393.0, 385.5), Vector2(-420.0, 427.5), Vector2(-447.0, 472.5), Vector2(-474.0, 520.5), Vector2(-492.0, 580.5)]

## Landform anchors the region agents build on.
const KEEP_C := Vector2(-477.0, -178.5)      ## the Broken Keep's crag (a knoll ~13 m over the fell)
const CRATER_C := Vector2(525.0, 136.5)      ## the Bellfall crater (under Lastlight's south wall): floor ~5 m down, a rim 3 m up
const CRATER_R := 13.0
const NAVE_C := Vector2(477.0, 229.5)        ## the Drowned Nave's mere (fen pools at the fen's water line)
const NAVE_DOOR := Vector2(450.0, 193.5)     ## the Nave's west door as the pilgrims come to it: where nave_track ends on the last dry ground before the flooded basin (the front itself stands in the water, NAVE_C + (0, -28.5))
const NAVE_R := Vector2(30.0, 44.0)
const TOWN_E := Vector2(483.0, 49.5)         ## Lastlight's flat
const TOWN_F := Vector2(-240.0, 433.5)       ## Fallowmere's flat
const ARCH_Z := 496.5                        ## the aqueduct's line (it runs east-west); the valley under it is x ~0
const SCARP_Z := Vector2(358.5, 418.5)       ## the downs' rise falls away south between these z


## The landforms' own noises (made when the script loads, on the main thread; only read after: thread-safe).
static var _n_fell := _noise(6201, 0.021, 3, false)
static var _n_hill := _noise(6202, 0.027, 3, false)
static var _n_mere := _noise(6203, 0.045, 2, false)
static var _n_edge := _noise(6204, 0.9, 2, false)
static var _n_ridge := _noise(6205, 0.028, 3, true)
## Tors on the Thousand Cairns' heath: [centre, height]. Clear of its slots and ways by 25 m and more.
const TORS := [[Vector2(435.0, 358.5), 3.4], [Vector2(528.0, 433.5), 3.8], [Vector2(427.5, 481.5), 3.0], [Vector2(517.5, 517.5), 3.6], [Vector2(480.0, 562.5), 2.8]]
## The Crowns' peaks at the new corners: [centre, height, radius].
const PEAKS := [[Vector2(-450.0, -271.5), 30.0, 38.0], [Vector2(-528.0, -259.5), 34.0, 42.0], [Vector2(450.0, -271.5), 32.0, 38.0], [Vector2(531.0, -262.5), 30.0, 40.0]]


static func _noise(seed_n: int, freq: float, octaves: int, ridged: bool) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_n
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	return n


## The Far Reaches' macro shape over whatever RealmLayout made of the ground so far. m is 1 outside the old
## Realm (RealmLayout.marches_mask); the shapes below are local to their own regions. Each region's rect is read
## through the same wander its biome edge has (RealmLayout._warp + _mwarp), so a fell or a wood ends where its
## ground cover does and never along a ruled line; the shapes on them are noise, not sine grids.
static func shape(p: Vector2, h: float, m: float) -> float:
	if m <= 0.0:
		return h
	# 1.5x spread: this file's data (slots, ways, regions, landform anchors) is in spread coordinates; the macro shapes below
	# (the region rects, their sine and noise, the scarp's x edge) stay as authored in the old frame and read it through uq, so
	# hills grow 1.5x wider at the same height. The landforms anchored on a centre (crag, crater, mere, flats, tors, peaks) read p.
	var uq := Vector2(p.x / 1.5, 33.0 + (p.y - 33.0) / 1.5)
	var x := uq.x
	var z := uq.y
	# the Marches' ground (inside MARCH_BOUNDS, where the West, East and South Marches' places stand) keeps the shapes it
	# was tuned to: the wander and the noise come in over the first 24 m beyond it
	var reach := smoothstep(0.0, 24.0, _out_dist(p, MARCH_BOUNDS))
	var q := uq + (RealmLayout._warp(p) + RealmLayout._mwarp(p)) * reach
	var pad := _slot_free(p) * reach      # the noise lies down round every slot (its pad stays level and dry)
	var r := 0.0
	# the Greyfell: a high fell climbing to the Crowns, the keep's crag on it
	r = _rect_w(q, Rect2(-370, -150, 110, 100), 26.0)
	if r > 0.0:
		var was := 2.2 * sin(x * 0.061 + 0.3) * cos(z * 0.052)           # (the shape the Marches' edge was tuned to)
		h += r * (5.0 + lerpf(was, 3.2 * _n_fell.get_noise_2d(x, z) * pad, reach)) * smoothstep(-30.0, -110.0, z)
	h += _crag(p)
	# the Lanternwood: rolling forest hills
	r = _rect_w(q, Rect2(-370, -50, 110, 118), 22.0)
	if r > 0.0:
		var was := 2.4 * sin(x * 0.083 + 1.0) * sin(z * 0.071 - 0.6)
		h += r * (2.6 + lerpf(was, 3.0 * _n_hill.get_noise_2d(x, z) * pad, reach))
	# the Kings' Barrows: a long heather ridge north-south, the barrows along its back; its crest wanders and its
	# east face (to the Sorrow) is the steeper
	r = _rect_w(q, Rect2(-370, 68, 110, 168), 20.0)
	if r > 0.0:
		var dx := x + 328.0 + 6.0 * sin(z * 0.037) + 5.0 * _n_fell.get_noise_2d(x * 0.6, z * 0.6 + 200.0) * reach
		var ridge := exp(-pow(dx / lerpf(24.0, 17.0 if dx > 0.0 else 27.0, reach), 2.0))
		h += r * ridge * (6.5 + 1.6 * _n_hill.get_noise_2d(x, z + 90.0) * pad) * smoothstep(70.0, 110.0, z) * (1.0 - smoothstep(210.0, 240.0, z))
	# the Reedmere: a broad wet basin of meres between hummocks (the fen's pools fill it below its water line)
	r = _rect_w(q, Rect2(-370, 244, 150, 154), 24.0)
	if r > 0.0:
		var mf := lerpf(-0.75, _n_mere.get_noise_2d(x, z) * 1.45 + 0.25 * sin((x - z) * 0.17), pad)
		h = lerpf(h, -0.9 - 0.7 * mf, r * 0.85)
	# the downs' scarp: the Marches' downs rise falls away south of the Waiting Field's country (RealmLayout keeps the
	# rise; this takes it back down over SCARP_Z, so the deep south is low country again; RealmRelief.scarp makes the
	# drop an escarpment on a wandering line)
	var scarp := smoothstep(SCARP_Z.x, SCARP_Z.y, p.y) * (1.0 - smoothstep(0.0, 25.0, maxf(absf(x) - 155.0, 0.0)))
	h -= 7.0 * scarp
	# Fallowmere: low flat fields
	h = lerpf(h, 0.7 + 0.4 * sin(x * 0.05) * cos(z * 0.06), 0.8 * _bump(p, TOWN_F, 60.0))
	# the Long Arches: a broad dry valley running south under the aqueduct (its line deepest at x 0), its floor open
	# and level, the bed of the stream that dried when the sky did winding down it. Cut by raising its sides (RealmLand
	# floors any dry hollow under -0.6 m flat, which had made the old sunk valley one broad pan).
	r = _rect_w(q, Rect2(-92, 256, 184, 142), 24.0)
	if r > 0.0:
		var vx := x - 8.0 * sin(z * 0.03) - 6.0 * _n_fell.get_noise_2d(x * 0.4, z * 0.4 + 600.0)
		var sides := 7.5 * (1.0 - exp(-pow(vx / 44.0, 4.0) * 0.6)) + 1.4 * _n_hill.get_noise_2d(x, z + 700.0) * smoothstep(30.0, 60.0, absf(vx)) * pad
		var bed := -0.45 * exp(-pow((vx - 5.0 * sin(z * 0.085 + 0.7)) / 3.2, 2.0))
		h += r * (sides + bed) * smoothstep(262.0, 300.0, z)
	# the Southwood: wooded hills and hollows
	r = _rect_w(q, Rect2(92, 248, 170, 150), 24.0)
	if r > 0.0:
		h += r * (3.0 + (2.8 * _n_hill.get_noise_2d(x + 500.0, z) + 1.1 * _n_fell.get_noise_2d(x, z + 300.0)) * pad)
	# the Bellfall: a crater with a raised, broken lip and a hummocky apron of what it threw out
	var dc := p.distance_to(CRATER_C)
	if dc < CRATER_R + 24.0:
		var u := (p - CRATER_C) / maxf(dc, 0.01) * 1.8
		var rr := CRATER_R * (1.0 + 0.11 * _n_edge.get_noise_2d(u.x, u.y))
		var lip_h := 3.0 * (1.0 + 0.4 * _n_edge.get_noise_2d(u.x + 7.0, u.y - 3.0) * pad)
		var bowl := -5.0 * (1.0 - smoothstep(rr * 0.2, rr, dc))
		var lip := lip_h * exp(-pow((dc - rr) / 7.0, 2.0))
		var ejecta := 1.2 * _n_hill.get_noise_2d(x * 2.2, z * 2.2) * pad * smoothstep(rr + 4.0, rr + 10.0, dc) * (1.0 - smoothstep(rr + 10.0, rr + 22.0, dc))
		h += (bowl + lip + ejecta) * smoothstep(CRATER_R + 24.0, CRATER_R + 9.0, dc)
	# Lastlight: the waystation's flat
	h = lerpf(h, 0.6, 0.85 * _bump(p, TOWN_E, 46.0))
	# the Drowned Nave: a basin the fen floods (pools at the fen's water line), its shore uneven
	var ex := (p.x - NAVE_C.x) / NAVE_R.x
	var ez := (p.y - NAVE_C.y) / NAVE_R.y
	var en := sqrt(ex * ex + ez * ez)
	if en < 1.7:
		var un := Vector2(ex, ez) / maxf(en, 0.01) * 1.6
		en *= 1.0 + 0.11 * _n_edge.get_noise_2d(un.x + 20.0, un.y)
		h = lerpf(h, -1.5, 1.0 - smoothstep(0.85, 1.5, en))
	# the Thousand Cairns: a high windy heath, tors standing out of it
	r = _rect_w(q, Rect2(262, 236, 108, 162), 28.0)
	if r > 0.0:
		h += r * (4.5 + 2.2 * _n_fell.get_noise_2d(x + 900.0, z) * pad)
		for t: Array in TORS:
			h += r * float(t[1]) * _bump(p, t[0], 10.0)
	# the Crowns' peaks at the new corners: ridged, spurs and gullies down them
	for pk: Array in PEAKS:
		var b := _bump(p, pk[0], float(pk[2]))
		if b > 0.0:
			h += float(pk[1]) * b * (0.72 + 0.45 * _n_ridge.get_noise_2d(x, z))
	return h


## RealmLand's detail noise and strata lie down here (RealmLand._designed_w): 1 within 7 m of a Far Reaches slot (eased
## out by 13 m) and on the keep's crag top, so a slot's pad and the keep's floor are level ground.
static func calm(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if MARCH_BOUNDS.grow(-2.0).has_point(p):
		return 0.0
	var w := 1.0 - smoothstep(7.0, 10.5, p.distance_to(KEEP_C))
	for id: String in SLOTS:
		for s: Dictionary in SLOTS[id]:
			w = maxf(w, 1.0 - smoothstep(7.0, 13.0, p.distance_to(s.at)))
	return w


static func _out_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dz).length()


## 1 away from the Far Reaches' slots, 0 within 9 m of one (eased out by 22 m).
static func _slot_free(p: Vector2) -> float:
	var f := 1.0
	for id: String in SLOTS:
		for s: Dictionary in SLOTS[id]:
			var d := p.distance_to(s.at)
			if d < 22.0:
				f = minf(f, smoothstep(9.0, 22.0, d))
	return f


## The Broken Keep's crag: a flat top (the keep's, ~10 m across its middle) 13 m over the fell, a broken cliff round
## it falling to a scree apron, and on the bearing of fell_track's end a ramp up instead of the face.
static func _crag(p: Vector2) -> float:
	var d := p.distance_to(KEEP_C)
	if d > 48.0:
		return 0.0
	var u := (p - KEEP_C) / maxf(d, 0.01)
	var edge := 10.5 + 2.4 * _n_edge.get_noise_2d(u.x * 1.6 + 40.0, u.y * 1.6)
	var top := 13.0
	var cliff := 1.0 - smoothstep(edge, edge + 5.5, d)
	var talus := 1.0 - smoothstep(edge + 2.0, edge + 26.0, d)
	var hh := top * maxf(cliff, talus * 0.36)
	var to_track := (Vector2(-475.5, -99.0) - KEEP_C).normalized()     # fell_track's end, the stair's foot (straight down the stair)
	var ramp_w := smoothstep(0.84, 0.97, u.dot(to_track)) if d > 0.5 else 0.0
	var ramp := top * clampf(1.0 - (d - edge + 1.0) / 22.0, 0.0, 1.0)
	return lerpf(hh, maxf(hh, ramp), ramp_w)


## RealmLand's path profiles: a Far Reaches way that starts or ends on an earlier way takes that way's height at the
## junction and blends to its own over 14 m (two profiles that disagree left a step across the older way).
## `done` are the profiles made so far; `near(profile, x, z)` is RealmLand._path_near ([distance, height]).
static func pin_junctions(id: String, res: Array[Vector2], prof: PackedFloat32Array, done: Array, near: Callable) -> PackedFloat32Array:
	if not MEANDER.has(id):
		return prof
	for end: int in [0, res.size() - 1]:
		var q := res[end]
		for pr: Dictionary in done:
			var nr: Vector2 = near.call(pr, q.x, q.y)
			if nr.x > 1.0:
				continue
			var dir := 1 if end == 0 else -1
			var k := end
			var walked := 0.0
			while k >= 0 and k < res.size() and walked < 14.0:
				prof[k] = lerpf(prof[k], nr.y, 1.0 - smoothstep(0.0, 14.0, walked))
				if k + dir >= 0 and k + dir < res.size():
					walked += res[k].distance_to(res[k + dir])
				k += dir
			break
	return prof


static func _bump(p: Vector2, c: Vector2, r: float) -> float:
	var t := clampf(1.0 - p.distance_to(c) / r, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _rect_w(p: Vector2, r: Rect2, fall: float) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	var t := clampf(1.0 - Vector2(dx, dz).length() / fall, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
