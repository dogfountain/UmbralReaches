extends RefCounted
## Where the Far Reaches' towns stand (data only; reach_towns.gd builds them). World xz, metres; a yaw turns a piece's
## front (+z in the model) to face (sin yaw, cos yaw): 0 = south (+z), PI = north, PI/2 = east, -PI/2 = west.
## The models are tools/blender/reach_town_*.py (art/models/reach_towns.glb); their collision and numbers are
## reach_towns_boxes.gd. Laid on the ground as surveyed with zz/town_map.gd (heights, pools, the ways).
##   Reedholm    the fishers' stilt town on the pools between the end of barrow_track and the Sorrow; its fire where
##               the track meets reed_ford, the landing on the pool south-west of it; the ford's footbridge over the river
##   Fallowmere  the hamlet round the meeting of reed_ford, fallow_way and arches_way under the downs' scarp: the
##               tithe barn, the farmhouse, two cottages, the dovecote, the green and its fire; the fold, ricks, and
##               the drowned strips with the scarecrows to the south
##   Lastlight   the walled waystation across the road's end: curtain walls and four towers, the road gate (west),
##               the shut East Gate, a postern for the Bellfall track; the inn, the lamp tower, the stable, the
##               watch, a store, the pilgrims' shrine, the yard and its fire
## No class_name: preload by path.

const GLB := "res://art/models/reach_towns.glb"
const PROPS_GLB := "res://art/models/r37_south_hut.glb"

## town id -> region, the middle and the reach of its ground (flora and wildlife keep off; the discovery names it),
## the datum its decks hang from (Reedholm: the fen's water line).
const TOWNS := {
	"reedholm": {"name": "Reedholm", "region": "reedmere", "c": Vector2(-469.0, 415.5), "r": 30.0, "line": "the fishers keep their lamps lit"},
	"fallowmere": {"name": "Fallowmere", "region": "fallow", "c": Vector2(-233.0, 429.5), "r": 34.0, "line": "the Order's bread, and its graves"},
	"lastlight": {"name": "Lastlight", "region": "lastlight", "c": Vector2(483.75, 64.75), "r": 40.0, "line": "the last lamp before the mountain"},
}

## Open ground kept clear of trees round each town (besides its disc): the approaches along the ways and the glacis
## before Lastlight's walls, so a town is seen before it is reached. [centre, radius]
const CLEAR := [
	[Vector2(437.25, 82.25), 14.0], [Vector2(421.25, 84.25), 11.0], [Vector2(445.25, 61.25), 10.0], [Vector2(445.25, 41.25), 10.0],
	[Vector2(483.25, 27.25), 11.0], [Vector2(459.25, 25.25), 9.0], [Vector2(483.25, 103.25), 10.0], [Vector2(459.25, 103.25), 9.0],
	[Vector2(-476.0, 382.5), 10.0], [Vector2(-448.0, 434.5), 9.0], [Vector2(-434.0, 440.5), 8.0],
	[Vector2(-223.0, 395.5), 9.0], [Vector2(-269.0, 428.5), 9.0], [Vector2(-191.0, 437.5), 9.0],
	[Vector2(-464.0, 366.5), 12.0], [Vector2(-458.0, 380.5), 10.0], [Vector2(-476.0, 370.5), 8.0],   # Reedholm seen down barrow_track
	[Vector2(409.25, 87.25), 10.0], [Vector2(399.25, 85.25), 8.0],                                        # Lastlight's walls down the road
	[Vector2(-487.5, 448.0), 10.5],                                                                      # Reedholm's landing on its pool
]

## Piece kinds: the local footprint (for the ground under it and the site it reserves), its far silhouette and where
## that takes over (FarDetail), its own fade (0 = never: a building with a far mesh, or a landmark), whether it casts
## shadows. `stilt`: stands on piles from the water (its origin is the water line, not the ground).
const KIND := {
	"FM_TitheBarn": {"rect": Rect2(-14.6, -6.0, 29.2, 17.0), "far": "FM_BarnFar", "near": 230.0},
	"FM_Farmhouse": {"rect": Rect2(-8.4, -6.9, 17.6, 13.4), "far": "FM_HouseFar", "near": 170.0},
	"FM_Cottage": {"rect": Rect2(-5.1, -3.4, 12.6, 6.8), "vis": 230.0},
	"FM_Dovecote": {"rect": Rect2(-3.4, -3.4, 6.8, 6.8), "far": "FM_DoveFar", "near": 160.0},
	"FM_Rick": {"rect": Rect2(-2.9, -2.9, 5.8, 5.8), "vis": 200.0},
	"FM_Stook": {"rect": Rect2(-0.6, -0.6, 1.2, 1.2), "vis": 90.0, "shadow": false},
	"FM_Scarecrow": {"rect": Rect2(-0.5, -0.5, 1.0, 1.0), "vis": 120.0},
	"FM_Well": {"rect": Rect2(-1.3, -1.3, 2.6, 2.6), "vis": 120.0},
	"FM_Wain": {"rect": Rect2(-2.4, -1.3, 7.0, 2.6), "vis": 120.0},
	"FM_Hurdle": {"rect": Rect2(-1.3, -0.15, 2.6, 0.3), "vis": 90.0, "shadow": false},
	"FM_Gate": {"rect": Rect2(-1.9, -0.15, 3.8, 0.3), "vis": 100.0},
	"RH_Hall": {"rect": Rect2(-7.5, -5.5, 15.0, 12.2), "far": "RH_HallFar", "near": 190.0, "stilt": true},
	"RH_House": {"rect": Rect2(-4.2, -3.8, 8.4, 8.8), "far": "RH_HouseFar", "near": 150.0, "stilt": true},
	"RH_HouseB": {"rect": Rect2(-3.8, -3.5, 7.6, 8.2), "far": "RH_HouseFar", "near": 150.0, "stilt": true},
	"RH_HouseLong": {"rect": Rect2(-6.5, -3.4, 13.0, 8.0), "vis": 260.0, "stilt": true},
	"RH_Smokehouse": {"rect": Rect2(-2.5, -2.5, 6.0, 5.0), "vis": 220.0},
	"RH_Landing": {"rect": Rect2(-5.0, -3.4, 10.0, 6.8), "vis": 200.0, "stilt": true},
	"RH_HeronPole": {"rect": Rect2(-0.4, -0.4, 0.8, 0.8), "vis": 0.0},
	"RH_Rack": {"rect": Rect2(-2.3, -1.0, 4.6, 2.0), "vis": 120.0},
	"RH_NetFrame": {"rect": Rect2(-2.1, -0.3, 4.2, 0.6), "vis": 110.0},
	"RH_Punt": {"rect": Rect2(-2.7, -0.7, 6.4, 1.4), "vis": 110.0, "stilt": true},
	"RH_Trap": {"rect": Rect2(-0.4, -0.4, 1.4, 0.8), "vis": 60.0, "shadow": false},
	"RH_ReedStack": {"rect": Rect2(-0.8, -0.8, 1.6, 1.6), "vis": 100.0},
	"RH_Bridge": {"rect": Rect2(-9.6, -1.2, 19.2, 2.4), "vis": 240.0, "stilt": true},
	"LL_EastGate": {"rect": Rect2(-10.6, -4.8, 21.2, 9.6), "far": "LL_GateFar", "near": 240.0},
	"LL_RoadGate": {"rect": Rect2(-6.2, -4.4, 12.4, 8.8), "far": "LL_RoadGateFar", "near": 200.0},
	"LL_Wall": {"rect": Rect2(-5.0, -2.0, 10.0, 3.4), "far": "LL_WallFar", "near": 210.0},
	"LL_Postern": {"rect": Rect2(-5.0, -2.0, 10.0, 3.4), "far": "LL_WallFar", "near": 210.0},
	"LL_WallTower": {"rect": Rect2(-4.2, -4.2, 8.4, 8.4), "vis": 0.0},
	"LL_LampTower": {"rect": Rect2(-5.2, -5.2, 10.6, 10.4), "far": "LL_TowerFar", "near": 260.0},
	"LL_Inn": {"rect": Rect2(-10.4, -9.8, 20.8, 18.0), "far": "LL_InnFar", "near": 200.0},
	"LL_Stable": {"rect": Rect2(-9.3, -4.3, 18.6, 10.2), "vis": 240.0},
	"LL_Watch": {"rect": Rect2(-5.3, -3.8, 15.8, 7.6), "vis": 240.0},
	"LL_Store": {"rect": Rect2(-3.9, -3.0, 7.8, 6.0), "vis": 200.0},
	"LL_Shrine": {"rect": Rect2(-1.0, -0.6, 2.0, 2.2), "vis": 110.0},
}

## [town, kind, x, z, yaw]
const PIECES := [
	# --- Reedholm ----------------------------------------------------------------------------------------------------
	["reedholm", "RH_Hall", -458.0, 408.5, -PI * 0.5],
	["reedholm", "RH_House", -460.0, 424.1, -PI * 0.5],
	["reedholm", "RH_HouseLong", -457.0, 391.5, -PI * 0.5],
	["reedholm", "RH_HouseB", -485.0, 426.0, PI * 0.5],
	["reedholm", "RH_Landing", -489.8, 447.5, PI * 0.5],      # its steps on the bank, its far half and the boats over the pool
	["reedholm", "RH_Smokehouse", -483.5, 413.5, PI * 0.5],
	["reedholm", "RH_HeronPole", -484.9, 441.2, 2.6],
	["reedholm", "RH_Rack", -483.0, 402.5, PI * 0.5 + 0.2],
	["reedholm", "RH_Rack", -488.5, 407.5, PI * 0.5 - 0.1],
	["reedholm", "RH_NetFrame", -485.0, 396.0, 0.3],
	["reedholm", "RH_NetFrame", -480.6, 452.6, 0.9],
	["reedholm", "RH_ReedStack", -479.4, 419.1, 0.0],
	["reedholm", "RH_ReedStack", -481.0, 393.5, 1.0],
	["reedholm", "RH_ReedStack", -479.6, 421.4, 2.0],
	["reedholm", "RH_Punt", -494.1, 450.2, 1.55],             # alongside the landing
	["reedholm", "RH_Punt", -490.3, 425.3, 1.5],              # and under the boat-side house
	["reedholm", "RH_Punt", -450.6, 412.5, 1.62],
	["reedholm", "RH_Punt", -471.6, 400.5, 1.2],
	["reedholm", "RH_Trap", -487.2, 453.4, 0.4],
	["reedholm", "RH_Trap", -471.4, 415.1, 2.1],
	["reedholm", "RH_Trap", -478.4, 405.5, -0.6],
	["reedholm", "RH_Bridge", -442.8, 439.0, -0.077],
	# --- Fallowmere --------------------------------------------------------------------------------------------------
	["fallowmere", "FM_TitheBarn", -251.0, 412.5, 0.0],
	["fallowmere", "FM_Farmhouse", -245.0, 440.5, PI],
	["fallowmere", "FM_Cottage", -209.0, 417.5, 0.0],
	["fallowmere", "FM_Cottage", -201.0, 448.5, PI],
	["fallowmere", "FM_Dovecote", -230.5, 445.9, 0.6],
	["fallowmere", "FM_Well", -213.0, 424.1, 0.3],
	["fallowmere", "FM_Wain", -260.0, 422.1, 0.2],
	["fallowmere", "FM_Rick", -263.0, 436.0, 0.0],
	["fallowmere", "FM_Rick", -270.5, 440.5, 1.0],
	["fallowmere", "FM_Rick", -277.0, 437.5, 2.0],
	["fallowmere", "FM_Scarecrow", -195.0, 479.5, 0.6],
	["fallowmere", "FM_Scarecrow", -186.0, 491.5, -0.3],
	["fallowmere", "FM_Scarecrow", -204.0, 496.5, 0.2],
	["fallowmere", "FM_Scarecrow", -231.0, 463.5, 2.8],
	["fallowmere", "FM_Gate", -221.0, 453.4, PI * 0.5],      # swung open beside the gaps in the hurdles
	["fallowmere", "FM_Gate", -201.2, 473.4, PI * 0.5],
	# --- Lastlight (its walls are laid by WALLS) ---------------------------------------------------------------------
	["lastlight", "LL_Inn", 489.25, 52.75, 0.0],
	["lastlight", "LL_LampTower", 506.25, 55.25, 0.0],
	["lastlight", "LL_Stable", 470.25, 86.45, PI],
	["lastlight", "LL_Watch", 499.25, 86.25, PI],
	["lastlight", "LL_Store", 459.05, 55.25, PI * 0.5],
	["lastlight", "LL_Shrine", 509.85, 66.85, -PI * 0.5],
	["lastlight", "FM_Well", 484.25, 69.45, 0.0],
	["lastlight", "FM_Wain", 482.6, 85.85, 0.2],              # its shafts away from the stable's end wall
]

## Reedholm's boardwalks: polylines of xz at "walk" height (a house's front steps come down to it) or "deck" height
## (a link between two decks). `end` / `start`: steps down to the bank at that end.
const WALKS := [
	{"pts": [Vector2(-464.5, 408.5), Vector2(-470.6, 408.5)], "h": "walk", "end": true},
	{"pts": [Vector2(-464.8, 423.1), Vector2(-469.8, 423.1)], "h": "walk", "end": true},
	{"pts": [Vector2(-461.4, 391.9), Vector2(-471.8, 391.9)], "h": "walk", "end": true},
	{"pts": [Vector2(-480.5, 427.0), Vector2(-477.2, 427.0)], "h": "walk", "end": true},
	{"pts": [Vector2(-458.0, 415.8), Vector2(-458.0, 420.1)], "h": "deck"},
	{"pts": [Vector2(-459.8, 397.8), Vector2(-459.8, 401.2)], "h": "deck"},
]

## Low banks raised clear of the water where people stand (WorldLanes terraces: cut and filled): Reedholm's bank by
## the fire, where the track ends at the landing. [centre, radius, height]
const BANKS := [[Vector2(-474.4, 434.1), 5.6, -0.52]]

## Fallowmere's field edges and fold: runs of hurdles [from, to]; and the stooks' fields [centre, half size, yaw, count].
const HURDLES := [
	[Vector2(-269.0, 445.5), Vector2(-257.0, 445.5)], [Vector2(-257.0, 445.5), Vector2(-257.0, 455.5)],
	[Vector2(-257.0, 455.5), Vector2(-269.0, 455.5)], [Vector2(-269.0, 455.5), Vector2(-269.0, 445.5)],
	[Vector2(-249.0, 451.5), Vector2(-225.0, 451.5)], [Vector2(-221.0, 451.5), Vector2(-209.0, 451.5)],
	[Vector2(-213.0, 471.5), Vector2(-201.0, 471.5)], [Vector2(-197.0, 471.5), Vector2(-177.0, 471.5)],
	[Vector2(-213.0, 485.5), Vector2(-177.0, 485.5)], [Vector2(-213.0, 499.5), Vector2(-181.0, 499.5)],
]
const STOOK_FIELDS := [[Vector2(-236.0, 459.5), Vector2(9.0, 4.5), 0.0, 14], [Vector2(-191.0, 478.5), Vector2(12.0, 3.5), 0.0, 10],
	[Vector2(-197.0, 492.5), Vector2(13.0, 3.5), 0.0, 9]]

## Lastlight's curtain: corners (the towers stand on them) and, per side, what breaks it: a gate or postern by its
## middle along the side. `in` is the town side's yaw (the wall pieces' +z faces into the town).
const WALL_CORNERS := [Vector2(452.25, 37.25), Vector2(515.25, 37.25), Vector2(515.25, 92.25), Vector2(452.25, 92.25)]
const WALLS := [
	{"a": 0, "b": 1, "in": 0.0, "breaks": [["LL_Postern", 462.0]]},          # north: the postern on the Bellfall track
	{"a": 1, "b": 2, "in": -PI * 0.5, "breaks": [["LL_EastGate", 74.0]]},    # east: the shut gate at the road's end
	{"a": 2, "b": 3, "in": PI, "breaks": []},                                 # south
	{"a": 3, "b": 0, "in": PI * 0.5, "breaks": [["LL_RoadGate", 80.7]]},      # west: the road gate
]
const BREAK_W := {"LL_Postern": 10.0, "LL_EastGate": 21.2, "LL_RoadGate": 12.0}
const TOWER_KEEP := 3.4           ## the curtain stops this far from a corner (the tower covers the join)
