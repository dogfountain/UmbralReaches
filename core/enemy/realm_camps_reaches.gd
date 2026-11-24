extends RefCounted
## The Far Reaches' camps (docs/far_reaches.md; EnemySpawner.REALM_CAMPS ends with these). Each stands where the
## land and the place give it a reason, at its region's tier (Tiers.REGION_BASE: the country round the two towns
## 2, the wild between them 3, the far corners 4) with its region's roster (Tiers.REGION_POOL / REGION_VARIANT):
##   guard   holding a landmark's approach or a gate          lair    a nest, a den, a ruin they live in
##   choke   a ford, a bridge's foot, a pass on a way          patrol  a round along a road or over open ground,
##                                                                     kept PATROL_MARGIN off the towns
## Positions come from the contract's anchors and slots (RealmReaches.SLOTS, KEEP_C, CRATER_C, NAVE_C, TOWN_E/F,
## ARCH_Z); every camp is 10 m+ inside the bounds, 13 m+ from every fire, 4 m+ off the ways and CAMP_MARGIN past
## the safe places (SpawnRules), and the spawner sets it on fair ground near its point when a place built over it
## (EnemySpawner._camp_move). "name" is for the audit and the map (zz/spawn_audit); the spawner ignores it.
## Same schema as EnemySpawner.REALM_CAMPS: at (y 60, probe 0: the ground is found under it), kinds ("kind@look"),
## r (ring radius), patrol (xz stops).

const CAMPS: Array[Dictionary] = [
	# --- the Greyfell (tier 4): the Order's western keep, its garrison never stood down. Stone-bound bulwarks hold
	# the gate where fell_track climbs to the crag, the bailey and the scree are lairs, a watch walks the fell.
	{"name": "the keep's gate", "at": Vector3(-489.0, 60.0, -121.5), "kinds": ["bulwark@stonebound", "bulwark@stonebound", "chanter", "husk@stonebound"], "probe": 0.0, "r": 2.8},      # on the keep's terrace (a site of the keep itself)
	{"name": "the keep's west bailey", "at": Vector3(-513.0, 60.0, -151.5), "kinds": ["husk@stonebound", "leaper@stonebound", "quiller", "husk"], "probe": 0.0},
	{"name": "the scree east of the crag", "at": Vector3(-414.0, 60.0, -160.5), "kinds": ["leaper@stonebound", "leaper@stonebound", "gaunt"], "probe": 0.0, "r": 3.0},
	{"name": "the fell watch", "at": Vector3(-447.0, 60.0, -145.5), "kinds": ["husk@stonebound", "bulwark@stonebound", "husk@stonebound"], "probe": 0.0,
		"patrol": [Vector2(-447.0, -145.5), Vector2(-431.0, -143.5), Vector2(-425.0, -129.5), Vector2(-443.0, -131.5)]},
	# --- the Lanternwood (tier 3): what grows in the dead. A mite nest in the deep wood, leapers at its north edge,
	# the pilgrims who turned back at the Last Milestone, and a pack that walks the road's last stretch.
	{"name": "the deep wood's nest", "at": Vector3(-519.0, 60.0, -67.5), "kinds": ["mite", "mite", "mite", "mite", "crawler"], "probe": 0.0, "r": 1.8},
	{"name": "the wood's north edge", "at": Vector3(-423.0, 60.0, -61.5), "kinds": ["leaper", "crawler", "spitter"], "probe": 0.0},
	{"name": "the Last Milestone", "at": Vector3(-531.0, 60.0, 63.5), "kinds": ["wretch", "husk", "gaunt"], "probe": 0.0},
	{"name": "the road's last stretch", "at": Vector3(-468.0, 60.0, 46.5), "kinds": ["gaunt", "gaunt", "crawler"], "probe": 0.0,
		"patrol": [Vector2(-468.0, 46.5), Vector2(-484.0, 44.5), Vector2(-500.0, 42.5), Vector2(-484.0, 46.5)]},
	# --- the Kings' Barrows (tier 3): barrow-wights between the mounds, the kings' war-band on the ridge's shoulder,
	# the dead who lie along the stone row (they rise as you walk it), a round along the ridge's back.
	{"name": "between the barrows", "at": Vector3(-466.5, 60.0, 238.5), "kinds": ["ossuant", "ossuant", "quiller"], "probe": 0.0},
	{"name": "the stone row", "at": Vector3(-444.0, 60.0, 181.5), "kinds": ["pilgrim", "pilgrim", "pilgrim", "pilgrim"], "probe": 0.0, "r": 3.4},
	{"name": "the ridge's south shoulder", "at": Vector3(-444.0, 60.0, 277.5), "kinds": ["husk", "bulwark", "chanter"], "probe": 0.0},
	{"name": "the ridge round", "at": Vector3(-507.0, 60.0, 250.5), "kinds": ["ossuant", "husk", "quiller"], "probe": 0.0,
		"patrol": [Vector2(-507.0, 250.5), Vector2(-509.0, 274.5), Vector2(-501.0, 288.5), Vector2(-503.0, 262.5)]},
	# --- the Reedmere (tier 3): the drowned in the meres, spitters in the reeds, a guard on the ford's far bank
	# (reed_ford crosses the Sorrow there); Reedholm itself is a safe place.
	{"name": "the north meres", "at": Vector3(-528.0, 60.0, 358.5), "kinds": ["husk@drowned", "spitter", "wretch@drowned"], "probe": 0.0},
	{"name": "the east reeds", "at": Vector3(-378.0, 60.0, 511.5), "kinds": ["spitter", "spitter", "husk@drowned"], "probe": 0.0},
	{"name": "the ford's far bank", "at": Vector3(-393.0, 60.0, 460.5), "kinds": ["husk@drowned", "wretch@drowned", "burrower"], "probe": 0.0},
	# --- Fallowmere (tier 2): what roots in the fallow fields, a round on the waste under the scarp, and one along
	# reed_ford half-way to Reedholm (the hamlet is a safe place; the Scarecrow holds the strips: guardians.gd).
	{"name": "the far fields", "at": Vector3(-294.0, 60.0, 532.5), "kinds": ["burrower", "burrower", "crawler"], "probe": 0.0},
	{"name": "the waste under the scarp", "at": Vector3(-279.0, 60.0, 358.5), "kinds": ["gaunt", "gaunt", "wretch"], "probe": 0.0,
		"patrol": [Vector2(-279.0, 358.5), Vector2(-291.0, 352.5), Vector2(-283.0, 338.5), Vector2(-267.0, 344.5)]},
	{"name": "the ford road", "at": Vector3(-318.0, 60.0, 454.5), "kinds": ["husk", "wretch", "crawler"], "probe": 0.0,
		"patrol": [Vector2(-318.0, 454.5), Vector2(-332.0, 452.5), Vector2(-330.0, 428.5), Vector2(-314.0, 430.5)]},
	# --- the Long Arches (tier 3): the Order's water-keepers under the aqueduct, leapers in the broken span's rubble,
	# husks among the piers, a pack along arches_way in the valley (the Water-Bailiff holds the castellum).
	{"name": "the valley under the arches", "at": Vector3(45.0, 60.0, 535.5), "kinds": ["husk", "quiller", "leaper"], "probe": 0.0},
	{"name": "the broken span's rubble", "at": Vector3(87.0, 60.0, 409.5), "kinds": ["leaper", "leaper", "gaunt"], "probe": 0.0, "r": 3.0},
	{"name": "the west piers", "at": Vector3(-45.0, 60.0, 514.5), "kinds": ["husk", "chanter", "quiller"], "probe": 0.0, "r": 2.6},
	{"name": "the valley road", "at": Vector3(14.0, 60.0, 486.5), "kinds": ["gaunt", "leaper", "crawler"], "probe": 0.0,
		"patrol": [Vector2(14.0, 486.5), Vector2(34.0, 484.5), Vector2(36.0, 464.5), Vector2(12.0, 466.5)]},
	# --- the Southwood (tier 3): the charcoal burners stayed (cinder casters in their clearing), gaunts hunt the
	# holly, leapers at the wood's north-east edge, a mite nest in the deep wood (the Hollow-Witch holds her hollow).
	{"name": "the burners' clearing", "at": Vector3(180.0, 60.0, 385.5), "kinds": ["cinder", "cinder", "husk", "wretch"], "probe": 0.0, "r": 2.8},
	{"name": "the holly brakes", "at": Vector3(378.0, 60.0, 423.0), "kinds": ["gaunt", "gaunt", "leaper"], "probe": 0.0,
		"patrol": [Vector2(378.0, 423.0), Vector2(384.0, 426.0), Vector2(366.0, 436.0), Vector2(358.0, 420.0)]},
	{"name": "the wood's north-east edge", "at": Vector3(364.5, 60.0, 373.5), "kinds": ["leaper", "crawler", "crawler"], "probe": 0.0},
	{"name": "the deep wood's nest", "at": Vector3(261.0, 60.0, 559.5), "kinds": ["mite", "mite", "mite", "mite", "mite"], "probe": 0.0, "r": 1.6},
	# --- the Bellfall (under Lastlight's south wall since the Stair took the Crowns' east corner): the bell's heat on the
	# crater's west lip (cinder casters, a bulwark), tollmen on the east floor who ring when you come (the Eighth Ringer
	# holds the bell); and a round on bell_link under the rift's west berm.
	{"name": "the crater's west lip", "at": Vector3(491.25, 60.0, 121.25), "kinds": ["cinder", "cinder", "bulwark"], "probe": 0.0, "r": 2.8},
	{"name": "the crater's east floor", "at": Vector3(501.0, 60.0, 171.0), "kinds": ["tollman", "husk", "gaunt"], "probe": 0.0},
	{"name": "the round below bell_link", "at": Vector3(375.0, 60.0, -88.5), "kinds": ["husk", "gaunt", "wretch"], "probe": 0.0,
		"patrol": [Vector2(375.0, -88.5), Vector2(381.0, -80.5), Vector2(373.0, -70.5), Vector2(367.0, -80.5)]},
	# --- Lastlight (tier 2): the walled waystation is a safe place, and the road from Saltmarket to its gate is the
	# salt carter's (village_cast_travellers.gd): a camp under the rift's west berm, off bell_link, only.
	{"name": "under the rift's west berm", "at": Vector3(402.0, 60.0, 7.5), "kinds": ["wretch", "husk", "crawler"], "probe": 0.0},
	# --- the road west of Weirford (tier 3, the Lanternwood and the Barrows' edge): a pack walks both verges between
	# the town and fell_track, clear of the town and west of the nav tiles' seam at x -262 (a path across it goes the
	# long way round)
	{"name": "the road west of Weirford", "at": Vector3(-402.0, 60.0, 94.5), "kinds": ["gaunt", "husk", "wretch"], "probe": 0.0,
		"patrol": [Vector2(-402.0, 94.5), Vector2(-420.0, 92.5), Vector2(-422.0, 68.5), Vector2(-402.0, 66.5)]},
	# --- the Drowned Nave (tier 3): the drowned come out of the nave's water onto its shores (the Precentor holds
	# the nave's door).
	{"name": "the nave's east shore", "at": Vector3(523.5, 60.0, 174.0), "kinds": ["husk@drowned", "spitter", "wretch@drowned"], "probe": 0.0},
	{"name": "the nave's south shore", "at": Vector3(447.0, 60.0, 301.5), "kinds": ["ossuant@drowned", "chanter", "ossuant"], "probe": 0.0},
	# --- the Thousand Cairns (tier 4): pilgrims who turned back lie under the north cairns (they rise as you pass),
	# gaunts walk the heath, and the windward cairns past the tower (the Cairn-Warden holds its foot).
	{"name": "the north cairns", "at": Vector3(519.0, 60.0, 388.5), "kinds": ["pilgrim", "pilgrim", "pilgrim", "chanter"], "probe": 0.0, "r": 3.2},
	{"name": "the south cairns", "at": Vector3(453.0, 60.0, 535.5), "kinds": ["gaunt", "gaunt", "husk"], "probe": 0.0,
		"patrol": [Vector2(453.0, 535.5), Vector2(473.0, 545.5), Vector2(491.0, 529.5), Vector2(469.0, 517.5)]},
	{"name": "the windward cairns", "at": Vector3(525.0, 60.0, 490.5), "kinds": ["quiller", "husk", "leaper"], "probe": 0.0},
]
