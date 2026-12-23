extends RefCounted
## The valley's camps (EnemySpawner.REALM_CAMPS begins with these; the Far Reaches' are in realm_camps_reaches.gd).
## at: the camp's centre; kinds: who stands in it ("kind@look" names a variant); probe: how far above `at` its ground is felt for;
## r: the ring they stand in; seal: whose guards they are; strict: a built deck, never moved; patrol: the xz stops of a round.
## Load by path (no class_name).

## Camps of the redesigned zone (docs/REALM_PLAN.md, RealmLayout). r28: five camps that the sites
## had swallowed (skipped at plant: "inside site barrow_92_-65", "fen_graves_55_22", "barrow_89_-50",
## "rd_wall_-62_70", "rd_wall_54_74") moved 5-11 m onto clear ground off the paths.
## Ground camps are given at y 60 with "probe" 0: the ground under them is found once the Realm is built (see `_plant`). Every one stands
## off the paths (RealmLayout.path_dist > 4), outside the sites, and 13 m+ from every checkpoint
## brazier (RealmBosses.BRAZIERS). The crypt's own seal camps ("oss_gallery") stay in the Ossuary.
const CAMPS: Array[Dictionary] = [
	# guardians of the thorn seal: the Thornwood edge along west_way, below the henge hill
	# (18 Nov: out with the henge's 1.6x raid floor; the stair now runs from (-45, 4) on the rim to its foot at (-34.7, 0.5))
	{"at": Vector3(-89.0, 60.0, -8.5), "kinds": ["wretch", "crawler"], "probe": 0.0, "seal": "henge"},       # on the hill's skirt north of the stair's head
	{"at": Vector3(-69.0, 60.0, -37.5), "kinds": ["spitter", "wretch"], "probe": 0.0, "seal": "henge"},       # the stair's foot, east of the flight, off the walk
	{"at": Vector3(-78.0, 60.0, -43.5), "kinds": ["leaper", "crawler"], "probe": 0.0, "seal": "henge"},      # at the raid floor's rim south of the stair's head, 13 m+ from HengeFire on its landing
	# guardians of the summit ward (it also needs the Thornwarden and the Bone Abbot): they hold the
	# Crossing itself, the Cinder Isle in the middle of the causeway (parapeted) and its head in front of the ward
	# (r32: the first pack stood 12-16 m east of the Crossing's foot, off the way, beside a roaming pack; r39: the Cinder Way)
	{"at": Vector3(10.1, -9.0, -37.4) + Endgame.O, "kinds": ["husk", "wretch"], "probe": 6.0, "r": 0.6, "strict": true, "seal": "summit"},
	{"at": Vector3(0.0, 28.0, -66.5) + Endgame.O, "kinds": ["spitter", "wretch"], "probe": 18.0, "r": 1.4, "strict": true, "seal": "summit"},
	# roaming packs (they come back)
	# r28 war bands: a guard (Bulwark) before a caster (Chanter), flankers on the sides
	# r31: a Tollman rides with it (kill it before it rings, or the Thornwood comes) and a Gaunt darts
	{"at": Vector3(-228.0, 60.0, -73.5), "kinds": ["bulwark", "chanter", "gaunt", "wretch", "tollman"], "probe": 0.0, "r": 3.0},   # Thornwood deep, between west_track and the henge (18 Nov: -126,-32 was on the 1.6x raid floor; -176,-36 stood on the West March Wall once it bent out past the Holds)
	{"at": Vector3(-147.0, 60.0, -0.5), "kinds": ["leaper", "husk"], "probe": 0.0},                 # Thornwood west (18 Nov: -84,22 was on the 1.6x raid floor; -90,46 by the woodcutter's walk, -80,56 on the road, -74,32 and -70,40 crowd the -66,24 camp and the west yard)
	{"at": Vector3(-143.5, 60.0, -167.5), "kinds": ["mite", "mite", "mite", "mite", "mite"], "probe": 0.0, "r": 1.6},   # Thornwood under the Crowns: a swarm nest (18 Nov: off the 1.6x raid floor)
	{"at": Vector3(-109.0, 60.0, -4.5), "kinds": ["wretch", "spitter"], "probe": 0.0},              # Thornwood's village edge, back in the trees (47 m from the green and 5 m off west_way, it held the walk out of the village)
	{"at": Vector3(141.0, 60.0, -31.5), "kinds": ["ossuant", "wretch"], "probe": 0.0},              # Hollow Fen east
	{"at": Vector3(129.0, 60.0, -129.0), "kinds": ["burrower", "spitter", "burrower"], "probe": 0.0},    # Hollow Fen north: the soft ground (r30: 10 m+ inside the bounds, off the barrows)
	{"at": Vector3(94.5, 60.0, 10.5), "kinds": ["wretch", "leaper"], "probe": 0.0},                # Hollow Fen south
	{"at": Vector3(105.0, 60.0, -13.5), "kinds": ["husk"], "probe": 0.0},                             # a drowned husk off east_way
	# r29: east_way had no camp within 18 m of it in 83 m (zz critA density: 3.6 foes / 100 m against
	# 19 on west_way); a small pack on its first stretch, 9 m off the path
	{"at": Vector3(64.5, 60.0, -25.5), "kinds": ["wretch", "crawler", "spitter", "tollman"], "probe": 0.0},     # east_way, past the rift's shoulder
	{"at": Vector3(142.0, 60.0, -71.5), "kinds": ["ossuant", "ossuant", "quiller"], "probe": 0.0},              # Barrow Field (r29: was at -50, inside secrets_barrow: skipped; r30: 10 m+ inside the bounds)
	{"at": Vector3(103.0, 60.0, -112.0), "kinds": ["bulwark", "quiller", "wretch"], "probe": 0.0},   # above fen_descent
	{"at": Vector3(-90.0, 60.0, 100.5), "kinds": ["husk", "gaunt"], "probe": 0.0},                 # Pilgrims' Road west, 10 m+ off the road
	{"at": Vector3(-126.0, 60.0, 115.5), "kinds": ["burrower", "wretch"], "probe": 0.0},             # south of the road beyond the chapel, at the orchard's edge (it lay 47 m from the green, on the road out of the village)
	{"at": Vector3(120.0, 60.0, 57.0), "kinds": ["chanter", "husk", "crawler"], "probe": 0.0},      # Pilgrims' Road east, back from the road (it stood 4.7 m off it)
	{"at": Vector3(-35.0, 60.0, -18.0) + Endgame.O, "kinds": ["quiller", "leaper"], "probe": 0.0},             # rift rim west (r31 merge: off the secret bridge's landing at -23.5,-5.3, where a pounce threw you into the rift; r34 enemies: was -38,6, 7 m from the Shrine fire: in its light)
	{"at": Vector3(46.0, 60.0, -10.0) + Endgame.O, "kinds": ["wretch", "crawler"], "probe": 0.0},              # rift rim east, on the flat past its east berm (the rim went east with the rift: Endgame; its old ledge is a slope there)
	# --- r34 enemies: the new ground at the old density (docs/r34/layout.md: ~4 camps per 10,000 m²,
	# ~1 foe per 1,000 m²), each region its own roster and a reason. Every camp: 10 m+ inside BOUNDS,
	# 13 m+ from every fire (the braziers and the new regions' fire slots), 4 m+ off the ways, off the
	# sites and the raid floors (checked by zz/enemies_r34_test on the built Realm). Husks, Bulwarks and
	# Leapers in the quarry and Husks, Wretches and Ossuants in the mere wear the region's own look
	# (Tiers.REGION_VARIANT: stone-bound, drowned); "kind@variant" names one outright.
	# The Saints' Quarry (tier 2): the Order's cutters, still at it. Leapers on the benches, stone-bound
	# husks hauling, a chanter keeping their pace.
	{"at": Vector3(-174.5, 60.0, -167.5), "kinds": ["husk", "leaper", "leaper"], "probe": 0.0},     # the east benches
	{"at": Vector3(-202.5, 60.0, -157.5), "kinds": ["leaper", "husk", "wretch"], "probe": 0.0},     # the west benches
	{"at": Vector3(-182.5, 60.0, -184.5), "kinds": ["husk", "husk", "chanter"], "probe": 0.0},     # the south benches, by the unfinished steps
	# The Founder's Pits (tier 2): the bell-founders' hollowed. Bulwarks hold the furnace mouth with
	# Cinder Casters behind them (go round the shields or kill the caster first).
	{"at": Vector3(204.5, 60.0, -167.0), "kinds": ["bulwark", "cinder", "bulwark", "cinder"], "probe": 0.0, "r": 2.8},   # before the bell furnace
	{"at": Vector3(182.5, 60.0, -171.0), "kinds": ["cinder", "wretch", "gaunt"], "probe": 0.0},    # the west bench
	# The Lanternless Moor (tier 1): no camps to sit in -- packs that walk the heather (long sight
	# lines: you see them coming, they see you). Gaunts, who hunt in the open.
	{"at": Vector3(211.5, 60.0, -93.0), "kinds": ["gaunt", "gaunt", "wretch"], "probe": 0.0,
		"patrol": [Vector2(211.5, -93.0), Vector2(214.5, -80.0), Vector2(206.5, -82.0)]},                       # the north moor
	{"at": Vector3(214.5, 60.0, 22.5), "kinds": ["gaunt", "crawler", "crawler"], "probe": 0.0,
		"patrol": [Vector2(214.5, 22.5), Vector2(214.5, 9.5), Vector2(211.5, 16.5)]},                         # the south moor
	{"at": Vector3(216.5, 60.0, -7.5), "kinds": ["husk", "wretch"], "probe": 0.0,
		"patrol": [Vector2(216.5, -7.5), Vector2(212.5, -13.5)]},                                            # under the tor
	# The Cinder Orchard (tier 1): what roots in the ash -- burrowers under the burned rows, mite nests.
	{"at": Vector3(-198.0, 60.0, 133.5), "kinds": ["burrower", "burrower", "crawler"], "probe": 0.0},   # the west rows
	{"at": Vector3(-117.0, 60.0, 201.0), "kinds": ["mite", "mite", "mite", "mite", "mite"], "probe": 0.0, "r": 1.6},   # the south rows: a nest in the ash
	{"at": Vector3(-184.0, 60.0, 161.5), "kinds": ["burrower", "mite", "mite", "mite"], "probe": 0.0, "r": 1.8},     # the press-house rows
	# The Waiting Field (tier 1): the pilgrims, buried facing the mountain, waiting. Risen Pilgrims lie
	# under their graves until you walk among them; ossuants and chanters keep the vigil.
	{"at": Vector3(-64.5, 60.0, 199.5), "kinds": ["pilgrim", "pilgrim", "chanter"], "probe": 0.0},  # the west tombs (inside the Waiting Field's west edge: at -67, 205 the spread put it in the Ossuary's ground and the field fielded no chanter)
	{"at": Vector3(-9.0, 60.0, 173.0), "kinds": ["ossuant", "pilgrim", "ossuant"], "probe": 0.0},   # the east tombs
	{"at": Vector3(-49.0, 60.0, 199.0), "kinds": ["pilgrim", "pilgrim", "pilgrim", "pilgrim"], "probe": 0.0, "r": 3.0},   # a row of graves below the mausoleum
	{"at": Vector3(-77.0, 60.0, 169.0), "kinds": ["chanter", "ossuant", "quiller"], "probe": 0.0},  # the field's west edge (was -36,124: 12 m from Sister Agathe's fire)
	# Corvin's Mere (tier 1): the drowned and what nests over the water. Spitters on the banks, drowned
	# husks out of the meres; the causeway itself is an ambush (director.FIXED_AMBUSHES).
	{"at": Vector3(203.0, 60.0, 147.5), "kinds": ["spitter", "husk", "wretch"], "probe": 0.0},     # the east bank
	{"at": Vector3(177.0, 60.0, 199.5), "kinds": ["husk", "spitter", "husk"], "probe": 0.0},       # the south bank
	{"at": Vector3(184.0, 60.0, 153.5), "kinds": ["spitter", "spitter", "ossuant"], "probe": 0.0}, # the hummocks east of the causeway
	# The Rooted Holds: no camp. The clearing is safe-ish (the director spawns nothing in it); only Old
	# Rook (rares.gd) walks round its edge at night.
	# The road's new ends and the west wood along west_track
	{"at": Vector3(-192.0, 60.0, 94.5), "kinds": ["husk", "gaunt", "wretch"], "probe": 0.0},       # the West Gate's approach
	{"at": Vector3(198.0, 60.0, 70.5), "kinds": ["chanter", "husk", "crawler"], "probe": 0.0},     # the East Gate's approach
	{"at": Vector3(-246.0, 60.0, -109.5), "kinds": ["leaper", "wretch", "crawler"], "probe": 0.0},  # west of west_track under the quarry (18 Nov: the track moved west with the Holds; 15 m+ off the east-bank camp, 12 m+ off the ways)
	{"at": Vector3(-210.0, 60.0, 67.5), "kinds": ["wretch", "crawler"], "probe": 0.0},             # west_track north of the Holds (18 Nov: off the track, which runs west along z 44 now)
	# --- south marches ---
	# The Southern Downs (tier 1): open chalk, long sight lines; gaunts who hunt the flock's old ground and a
	# leaper in the heather. 13 m+ from every fire, off the tracks (the layout's two "downs" camp slots).
	{"at": Vector3(-180.0, 60.0, 304.5), "kinds": ["gaunt", "gaunt", "wretch"], "probe": 0.0,
		"patrol": [Vector2(-180.0, 304.5), Vector2(-172.0, 294.5), Vector2(-186.0, 295.5)]},                  # the west downs
	{"at": Vector3(189.0, 60.0, 304.5), "kinds": ["gaunt", "leaper", "crawler"], "probe": 0.0,
		"patrol": [Vector2(189.0, 304.5), Vector2(197.0, 296.5), Vector2(181.0, 297.5)]},                     # the east downs
	{"at": Vector3(-14.0, 60.0, 293.0), "kinds": ["gaunt", "wretch", "crawler"], "probe": 0.0,
		"patrol": [Vector2(-14.0, 293.0), Vector2(-4.0, 297.0), Vector2(-17.0, 301.0)]},                          # the middle downs, south of downs_track, clear of the shepherd's fold
	{"at": Vector3(-138.0, 60.0, 316.5), "kinds": ["burrower", "mite", "crawler"], "probe": 0.0, "r": 1.8},  # west of the Grandmother Oak, clear of downs_track
	{"at": Vector3(132.0, 60.0, 307.5), "kinds": ["spitter", "husk", "ossuant"], "probe": 0.0},   # the Well's south-east rim, clear of the fire
	# --- west marches (docs/r37_expansion.md): the Sorrow's Banks (tier 2: the drowned and what hunts the fords),
	# the empty plinth's valley (tier 2: the stone-bound), the Siege Lines round the fallen Hierarch (tier 3: the Marches'
	# war-bands that never went home, stone-bound round the skull). Weirford itself has no camp: its watch holds it.
	{"at": Vector3(-360.0, 60.0, -31.5), "kinds": ["husk@drowned", "spitter", "wretch@drowned"], "probe": 0.0},          # the Sorrow's west bank
	{"at": Vector3(-267.0, 60.0, -91.5), "kinds": ["crawler", "gaunt", "crawler"], "probe": 0.0},                      # the east bank, off weir_track
	{"at": Vector3(-280.5, 60.0, -169.5), "kinds": ["husk@stonebound", "bulwark@stonebound", "chanter"], "probe": 0.0, "r": 2.6},   # the valley floor, east of the plinth
	{"at": Vector3(-343.0, 60.0, 225.5), "kinds": ["husk@stonebound", "bulwark@stonebound", "chanter"], "probe": 0.0},   # the west strip between the river and the skull
	{"at": Vector3(-360.0, 60.0, 310.5), "kinds": ["leaper", "husk", "wretch"], "probe": 0.0},                         # the south rings
	{"at": Vector3(-324.0, 60.0, 322.5), "kinds": ["gaunt", "gaunt", "wretch"], "probe": 0.0},                         # south of the giant's hand
	{"at": Vector3(-294.0, 60.0, 325.5), "kinds": ["cinder", "bulwark", "cinder"], "probe": 0.0, "r": 2.8},            # beyond the broken waist
	# --- the east marches: Stillwater (tier 2: the lake's drowned and what nests on its shore), the Anchorholds
	# (tier 3: the hermits' own, walled in and let out), Saltmarket's approach (tier 1), the White Pans (tier 2)
	{"at": Vector3(258.0, 60.0, -70.5), "kinds": ["husk", "spitter", "husk"], "probe": 0.0},      # the north shore
	{"at": Vector3(369.0, 60.0, -58.5), "kinds": ["gaunt", "wretch", "gaunt"], "probe": 0.0},     # the lake's east bank, under the bluff
	{"at": Vector3(282.0, 60.0, 49.5), "kinds": ["spitter", "husk"], "probe": 0.0},               # the south shore, off the fire
	{"at": Vector3(342.0, 60.0, -43.5), "kinds": ["gaunt", "spitter", "wretch"], "probe": 0.0},   # Stillwater's east bank under the Spire, clear of spire_track
	{"at": Vector3(343.5, 60.0, -124.5), "kinds": ["bulwark", "chanter", "leaper"], "probe": 0.0},  # the scree
	{"at": Vector3(369.0, 60.0, -114.0), "kinds": ["bulwark", "quiller", "wretch"], "probe": 0.0},  # the east cells, at the scree's foot (18 Nov: (232, -94) is on the 1.6x terrace's skirt; 15 m+ off the scree camp, 12 m+ off anchor_track)
	{"at": Vector3(276.0, 60.0, -106.5), "kinds": ["leaper", "gaunt", "gaunt"], "probe": 0.0},      # anchor_track's lower bend
	{"at": Vector3(255.0, 60.0, 166.5), "kinds": ["wretch", "crawler"], "probe": 0.0},            # Saltmarket's west approach (the salt shed stands at (195, 119.5); was 182,110: 10 m past the hamlet's edge)
	{"at": Vector3(267.0, 60.0, 277.5), "kinds": ["burrower", "burrower", "crawler", "mite"], "probe": 0.0, "r": 1.8},   # the west pans
	{"at": Vector3(352.0, 60.0, 185.5), "kinds": ["cinder", "wretch", "gaunt"], "probe": 0.0},    # the east pans
	{"at": Vector3(315.0, 60.0, 304.5), "kinds": ["husk", "husk", "chanter"], "probe": 0.0},      # the south pans
	# --- the ossuary --- its own ground (ossuary_ground.gd; tier 2): the Abbot's servants above the pit. The bearers
	# walk the Lych Way's hollow with their bell-ringer (kill the Tollman before he tolls the choir down on you); the
	# choir keeps the lantern; the sorters work the west rim over the gate hall. 13 m+ from the gate hall's fire, 14 m+ from
	# the Kindled Watch's post at the hollow way's north mouth (its watchmen leave the post for foes that close).
	{"at": Vector3(-93.5, 60.0, 179.0), "kinds": ["ossuant", "ossuant", "tollman"], "probe": 0.0,
		"patrol": [Vector2(-93.5, 179.0), Vector2(-92.0, 187.0), Vector2(-95.0, 183.0), Vector2(-87.6, 176.0), Vector2(-88.4, 169.5), Vector2(-87.6, 176.0), Vector2(-95.0, 183.0), Vector2(-92.0, 187.0)]},   # the bearers (they keep 14 m+ off the orchard watch's post)
	{"at": Vector3(-97.0, 60.0, 198.0), "kinds": ["chanter", "ossuant", "chanter", "pilgrim"], "probe": 0.0, "r": 2.6},   # the choir under the lantern
	{"at": Vector3(-108.0, 60.0, 230.0), "kinds": ["husk", "bulwark", "quiller"], "probe": 0.0},                         # the sorters on the west rim
]
