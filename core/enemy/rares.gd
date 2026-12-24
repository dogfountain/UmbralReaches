extends Node3D
## r33 RARES (WoW's named rare spawns, adapted): a few named hollowed walk a slow beat round a fixed
## haunt in the Realm. Each is a camp kind grown large and strange -- more health, a silver shimmer, a
## name over it (Enemy.rank() == "rare", Enemy.display_name()) -- and pays better than a camp: grave ash,
## relic fragments, and the loot system's rare bag (core/items/gear_runtime.gd reads metas "rare_id" and
## "rare_name": ember shards and a gear piece, a named one on its first fall).
## Their haunts are map markers (group "map_marker", meta map_kind "rare"); the marker leaves the map
## while its rare is dead and comes back when it does (RESPAWN seconds of play later, not while you watch).
## Built by EnemySpawner once the Realm's camps are planted (realm only). Load by path (no class_name).
##   state: Travel.system_state("rares") = {fell: {id: times it has fallen}, back: {id: Days.played() when it walks again}}
##   (9 Dec: neither was saved and the clock was the machine's, so a quit brought every rare back and each fall paid in full.
##   A rare that has fallen before pays half its ash and no relic fragments; its bag is gear_runtime.gd drop_rare's.)
##   rares.spawn_rare(id) -> Enemy     tests call it directly
##   rares.marker(id) -> Node3D        its map marker

const TickPhase := preload("res://core/util/tick_phase.gd")
const Days := preload("res://core/story/days.gd")
const EliteKit := preload("res://core/life/encounters/elite_kit.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const Staging := preload("res://core/life/encounters/staging.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const Guardians := preload("res://core/life/encounters/guardians.gd")
const VillageCast := preload("res://core/life/village/village_cast.gd")
## A rare's ground: the camps' rules (no pool, lip, slope or rock), but it may walk a way, and the Holds' edge
## is Old Rook's by design.
const GROUND := {"ways": false, "safe": false}
const TICK := 0.5
const NEAR := 95.0              ## the rare walks its beat while you are within this (and it is not dead)
const FAR := 130.0              ## further than this it goes back into the dark, healed
const RESPAWN := 480.0
const SILVER := Color(0.78, 0.86, 1.0)
const BEAT_R := 6.0
const HP_K := 2.5               ## their health over the table's: a named foe stands about 15 s of a held bolt (it fell before its second move)
const APART := [20.0, 14.0, 0.0]        ## m between a haunt and a standing camp or another's haunt (a blow wakes the foes within 18): the widest it can have
const OUTPOST_CLEAR := 12.0     ## ...and from a giver's camp: its fire lights 5.5 m, and the giver sits by it
const FIRE_CLEAR := 22.0        ## ...and from a fire, lit or not: the widest light a tended hearth throws is 19.5 m, and a rare in a light never rises
const ROUTE_PACE := 1.35        ## m/s along a long route (WoW's patrolling rares: you meet it on its round)

## id -> {title, kind (EnemySpawner key), spots (candidate haunts, first clear one wins), hp, scale,
## ash, loot [[item id, count], ...], line (the toast when it falls)}
## r34: optional "variant" (a Variants look: stonebound, drowned) and "route" (xz points it walks in a
## loop from its haunt, its home walking with it, instead of the short beat round the haunt).
## The keepers of the bells choose their ground first: the others keep off it.
const KEEPERS := ["kin_caller", "bell_hewer", "fog_shepherd", "slag_born", "ash_sower", "passing_ringer", "fare_caller", "lamp_shutter"]
const RARES := {
	"gutterwick": {"title": "Gutterwick the Lamp-Eater", "kind": "wretch", "hp": 22, "scale": 1.3,
		"spots": [Vector2(-109.0, 5.5), Vector2(-105.0, -0.5), Vector2(-117.0, 3.5), Vector2(-139.0, -22.5), Vector2(-113.0, -68.5), Vector2(-143.0, -38.5),
			Vector2(-110.0, 1.5), Vector2(-135.0, -15.5), Vector2(-152.0, -23.5)],    # r34: the old six are on the chapel yard and the henge's raid floor
		"ash": 30, "loot": [["relic_fragment", 1]],
		"line": "Gutterwick falls. The lamp-oil in its belly burns blue, then out."},
	"mother_sallow": {"title": "Mother Sallow", "kind": "spitter", "hp": 18, "scale": 1.3,
		"spots": [Vector2(123.0, -59.5), Vector2(135.0, -7.5), Vector2(150.0, 1.5), Vector2(120.0, -34.5), Vector2(156.0, -13.5), Vector2(131.0, -61.5)], "ash": 32, "loot": [["relic_fragment", 2]],
		"line": "Mother Sallow sinks into the fen she nursed."},
	"wicker_jack": {"title": "Wicker Jack, the Grinning", "kind": "gaunt", "hp": 20, "scale": 1.25,
		"spots": [Vector2(18.0, 91.5), Vector2(-18.0, 94.5), Vector2(36.0, 94.5)], "ash": 30, "loot": [["relic_fragment", 1]],
		"line": "Wicker Jack comes apart in straw and teeth."},
	"cairnback": {"title": "Cairnback", "kind": "husk", "hp": 34, "scale": 1.35,
		"spots": [Vector2(123.0, -87.5), Vector2(109.0, -67.5), Vector2(129.0, -81.5)], "ash": 40, "loot": [["relic_fragment", 3]],
		"line": "Cairnback settles, a barrow at last."},
	# r34: one (at least) for each new region
	"brother_chisel": {"title": "Brother Chisel, the Four-Thousandth", "kind": "husk", "variant": "stonebound", "hp": 40, "scale": 1.4,
		"spots": [Vector2(-199.5, -180.5), Vector2(-193.5, -188.5), Vector2(-187.5, -178.5)], "ash": 42, "loot": [["relic_fragment", 2]],
		"line": "Brother Chisel sets down his last stone. The step is finished."},
	"clapper": {"title": "Clapper, the Bell-Tongue", "kind": "cinder", "hp": 22, "scale": 1.35,
		"spots": [Vector2(190.0, -157.5), Vector2(215.5, -165.0), Vector2(184.0, -151.5), Vector2(172.0, -150.0), Vector2(205.0, -148.0), Vector2(176.0, -168.0), Vector2(200.0, -176.0), Vector2(160.0, -160.0), Vector2(224.0, -150.0)], "ash": 40, "loot": [["relic_fragment", 2]],
		"line": "Clapper cracks like a bell poured too cold."},
	"hennet": {"title": "Gorse-Wife Hennet", "kind": "gaunt", "hp": 24, "scale": 1.3,
		"spots": [Vector2(212.5, -13.5), Vector2(216.5, -7.5)], "ash": 36, "loot": [["relic_fragment", 1]],
		"route": [Vector2(216.5, -7.5), Vector2(214.5, 9.5), Vector2(211.5, 16.5), Vector2(214.5, 2.5), Vector2(212.5, -13.5), Vector2(207.0, -68.5), Vector2(215.0, -66.5), Vector2(211.5, -93.0), Vector2(207.0, -68.5)],
		"line": "Hennet falls in the heather. The wind does not stop for her."},
	"old_pippin": {"title": "Old Pippin, the Ash-Grub", "kind": "burrower", "hp": 32, "scale": 1.4,
		"spots": [Vector2(-139.0, 184.5), Vector2(-129.0, 142.5), Vector2(-184.0, 173.5)], "ash": 36, "loot": [["relic_fragment", 1]],
		"line": "Old Pippin curls up in the ash, and is still."},
	"last_pilgrim": {"title": "The Last Pilgrim", "kind": "pilgrim", "hp": 28, "scale": 1.3,
		"spots": [Vector2(-49.0, 199.0), Vector2(-73.0, 183.0), Vector2(-18.0, 184.0)], "ash": 38, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-49.0, 199.0), Vector2(-73.0, 183.0), Vector2(-57.0, 167.0), Vector2(-18.0, 184.0), Vector2(-23.0, 199.0)],
		"line": "The Last Pilgrim kneels, facing the mountain, and does not get up."},
	"ferryman": {"title": "The Ferryman Without a Boat", "kind": "husk", "variant": "drowned", "hp": 36, "scale": 1.35,
		"spots": [Vector2(206.0, 173.5), Vector2(203.0, 147.5)], "ash": 40, "loot": [["relic_fragment", 2]],
		"route": [Vector2(196.0, 182.0), Vector2(184.0, 176.0), Vector2(190.0, 188.0), Vector2(202.0, 194.0), Vector2(214.0, 188.0)],
		"line": "The Ferryman goes under. Nobody pays the fare tonight."},
	"old_rook": {"title": "Old Rook, the Kin-Taker", "kind": "gaunt", "hp": 20, "scale": 1.3,
		# (24 Dec: the green north of the roofs, out of the Holds' fire and off Ruan's camp, on the near side of the dyke: the old
		# ground was lit, where he never rises, and the old round crossed the dyke, 88 m about for 24)
		"spots": [Vector2(-255.0, -23.0), Vector2(-253.0, -30.0), Vector2(-250.0, -36.0), Vector2(-243.0, -32.0)], "ash": 32, "loot": [["relic_fragment", 1]],
		"route": [Vector2(-253.0, -33.0), Vector2(-246.0, -36.0), Vector2(-240.0, -30.0), Vector2(-249.0, -25.0)],
		"line": "Old Rook will not come to the Holds' door again. The Rooted can sleep."},
	# r36 Act II: the keepers of the Founder's bells (each bell quest's slay step wants its own; they
	# haunt the bell, so the bell is guarded whenever you come to it)
	"kin_caller": {"title": "The Kin-Caller", "kind": "gaunt", "hp": 30, "scale": 1.4,
		"spots": [Vector2(-251.0, 12.0), Vector2(-257.0, 6.0), Vector2(-265.0, 48.5)], "ash": 40, "loot": [["relic_fragment", 2], ["kin_lamp", 1]],
		"line": "The Kin-Caller lets go of the rope."},
	"bell_hewer": {"title": "The Bell-Hewer", "kind": "husk", "variant": "stonebound", "hp": 44, "scale": 1.45,
		"spots": [Vector2(-180.5, -183.5), Vector2(-186.5, -189.5)], "ash": 44, "loot": [["relic_fragment", 2], ["mason_mark", 1]],
		"line": "The Bell-Hewer stops, mid-stroke, for the first time."},
	"fog_shepherd": {"title": "The Fog-Shepherd", "kind": "gaunt", "hp": 32, "scale": 1.4,
		"spots": [Vector2(214.0, -53.5), Vector2(220.0, -59.5)], "ash": 40, "loot": [["relic_fragment", 2], ["fog_crook", 1]],
		"line": "The Fog-Shepherd lies down in the heather. Nobody follows it now."},
	"slag_born": {"title": "The Slag-Born", "kind": "cinder", "hp": 30, "scale": 1.5,
		"spots": [Vector2(203.0, -148.5), Vector2(209.0, -154.5)], "ash": 44, "loot": [["relic_fragment", 2], ["slag_heart", 1]],
		"line": "The Slag-Born cools, and cracks, and is only slag."},
	"ash_sower": {"title": "The Ash-Sower", "kind": "burrower", "hp": 38, "scale": 1.5,
		"spots": [Vector2(-138.0, 169.5), Vector2(-144.0, 175.5)], "ash": 40, "loot": [["relic_fragment", 2], ["ash_seed", 1]],
		"line": "The Ash-Sower goes back into the ash it came out of."},
	"passing_ringer": {"title": "The Passing-Ringer", "kind": "pilgrim", "hp": 34, "scale": 1.4,
		"spots": [Vector2(-38.0, 184.0), Vector2(-44.0, 190.0)], "ash": 42, "loot": [["relic_fragment", 2], ["hair_rope", 1]],
		"line": "The Passing-Ringer kneels. One stroke, for itself."},
	"fare_caller": {"title": "The Fare-Caller", "kind": "husk", "variant": "drowned", "hp": 40, "scale": 1.4,
		"spots": [Vector2(201.0, 156.5), Vector2(195.0, 150.5)], "ash": 42, "loot": [["relic_fragment", 2], ["ferry_coin", 1]],
		"line": "The Fare-Caller goes under without its fare."},
	# the eighth keeper: the Order left him at the Spire's foot to see the shut-out bell stayed quiet (at the stair's foot since the
	# stair down the south spur took his old ground, 21 Nov)
	"lamp_shutter": {"title": "The Shutter", "kind": "bulwark", "hp": 50, "scale": 1.5,
		"spots": [Vector2(358.0, 14.5), Vector2(369.5, 14.5), Vector2(363.75, 30.0)], "ash": 48, "loot": [["relic_fragment", 3]],
		"line": "The Shutter lowers his shutter for the last time. Behind it the lamp is lit."},
	# --- south marches ---
	"bell_wether": {"title": "The Bell-Wether", "kind": "gaunt", "hp": 28, "scale": 1.4,
		"spots": [Vector2(-67.0, 281.0), Vector2(-97.0, 285.0), Vector2(-17.0, 283.0)], "ash": 38, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-67.0, 281.0), Vector2(-99.0, 285.0), Vector2(-147.0, 322.5), Vector2(-93.0, 331.5), Vector2(-63.0, 287.0), Vector2(-27.0, 283.0)],
		"line": "The Bell-Wether stops. The bell on its neck rings once more, alone, and is quiet."},
	"flint_hound": {"title": "The Flint-Hound", "kind": "crawler", "hp": 24, "scale": 1.6,
		"spots": [Vector2(165.0, 316.5), Vector2(210.0, 322.5), Vector2(132.0, 309.5)], "ash": 34, "loot": [["relic_fragment", 1]],
		"route": [Vector2(132.0, 309.5), Vector2(183.0, 325.5), Vector2(219.0, 316.5), Vector2(195.0, 304.5), Vector2(156.0, 310.5)],
		"line": "The Flint-Hound lies down on the chalk it was bred to guard. It does not get up."},
	# --- west marches ---
	"drowned_reeve": {"title": "The Drowned Reeve", "kind": "husk", "variant": "drowned", "hp": 38, "scale": 1.4,
		"spots": [Vector2(-328.0, -64.5), Vector2(-330.0, -72.5), Vector2(-330.0, -43.5)], "ash": 40, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-328.0, -64.5), Vector2(-342.0, -37.5), Vector2(-339.0, -7.5), Vector2(-333.0, -31.5), Vector2(-328.0, -64.5)],
		"line": "The Drowned Reeve sinks to his knees in the shallows. The tolls are paid."},
	"moss_mason": {"title": "The Moss-Mason", "kind": "husk", "variant": "stonebound", "hp": 44, "scale": 1.45,
		"spots": [Vector2(-283.0, -176.0), Vector2(-281.0, -160.0), Vector2(-318.0, -149.0), Vector2(-298.0, -150.0), Vector2(-283.0, -188.0), Vector2(-272.0, -170.0), Vector2(-296.0, -197.0), Vector2(-295.0, -203.0), Vector2(-268.0, -152.0)], "ash": 44, "loot": [["relic_fragment", 2]],
		"line": "The Moss-Mason sets down his chisel. The Hierarch's thumb will stay unfinished."},
	"gate_breaker": {"title": "The Gate-Breaker", "kind": "bulwark", "hp": 36, "scale": 1.4,
		"spots": [Vector2(-344.0, 199.5), Vector2(-344.0, 214.5), Vector2(-341.0, 185.5)], "ash": 42, "loot": [["relic_fragment", 2]],
		"line": "The Gate-Breaker drops its ram. The gate it wanted is a long way east."},
	# --- the east marches ---
	"salt_widow": {"title": "The Salt-Widow", "kind": "gaunt", "hp": 30, "scale": 1.4,
		"spots": [Vector2(344.0, 199.5), Vector2(354.0, 205.5), Vector2(330.0, 201.5), Vector2(322.0, 209.5), Vector2(324.0, 203.5)], "ash": 40, "loot": [["relic_fragment", 2]],
		"route": [Vector2(344.0, 199.5), Vector2(356.0, 209.5), Vector2(342.0, 205.5), Vector2(328.0, 201.5), Vector2(318.0, 197.5)],
		"line": "The Salt-Widow sits down on the white, and the white takes her."},
	"drowned_lamplighter": {"title": "The Drowned Lamplighter", "kind": "husk", "variant": "drowned", "hp": 36, "scale": 1.35,
		"spots": [Vector2(270.0, 10.5), Vector2(276.0, -25.5), Vector2(276.0, 28.5)], "ash": 38, "loot": [["relic_fragment", 2]],
		"route": [Vector2(268.0, 4.0), Vector2(252.0, -12.0), Vector2(252.0, -28.0), Vector2(252.0, -44.0), Vector2(268.0, -36.0), Vector2(252.0, 4.0), Vector2(268.0, 20.0)],      # the lake's west shore
		"line": "The Drowned Lamplighter lets the lamp go. It does not float."},
	# --- the Far Reaches (enemies pass): one for each wild region, on its landmark; most walk a round (you meet
	# them on it), a step tougher than the Marches' as the outer ring is
	"keep_sentry": {"title": "The Sentry Who Was Never Relieved", "kind": "bulwark", "variant": "stonebound", "hp": 56, "scale": 1.5,
		"spots": [Vector2(-424.5, -193.5), Vector2(-418.5, -189.5), Vector2(-430.5, -195.5), Vector2(-426.5, -187.5)], "ash": 50, "loot": [["relic_fragment", 3]],
		"line": "The Sentry sets down his pike at the fell shrine. Nobody came to relieve him, so he relieves himself."},
	"lamp_wick": {"title": "Wick, the Lamp-Grown", "kind": "spitter", "hp": 30, "scale": 1.4,
		"spots": [Vector2(-432.0, -40.5), Vector2(-474.0, -58.5), Vector2(-435.0, -67.5)], "ash": 44, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-432.0, -40.5), Vector2(-441.0, -73.5), Vector2(-471.0, -70.5), Vector2(-485.0, -32.5), Vector2(-456.0, -19.5)],
		"line": "Wick goes out. The caps round it glow a little brighter, for a while."},
	"crownless": {"title": "The Crownless King", "kind": "ossuant", "hp": 44, "scale": 1.5,
		"spots": [Vector2(-471.0, 115.5), Vector2(-475.0, 123.5), Vector2(-462.0, 100.5)], "ash": 46, "loot": [["relic_fragment", 3]],
		"route": [Vector2(-471.0, 115.5), Vector2(-486.0, 160.5), Vector2(-465.0, 217.5), Vector2(-483.0, 256.5), Vector2(-458.0, 173.5)],
		"line": "The Crownless King lies down at last. His barrow is still open, and still empty."},
	"heron_wife": {"title": "The Heron-Wife", "kind": "spitter", "hp": 32, "scale": 1.45,
		"spots": [Vector2(-496.0, 535.5), Vector2(-488.0, 523.5), Vector2(-506.0, 543.5)], "ash": 44, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-496.0, 535.5), Vector2(-516.0, 559.5), Vector2(-514.0, 543.5), Vector2(-526.0, 507.5), Vector2(-468.0, 511.5)],
		"line": "The Heron-Wife folds down into the reeds. The meres go quiet."},
	"tithe_taker": {"title": "The Tithe-Taker", "kind": "husk", "hp": 38, "scale": 1.4,
		"spots": [Vector2(-264.0, 553.5), Vector2(-225.0, 547.5), Vector2(-294.0, 508.5)], "ash": 40, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-264.0, 553.5), Vector2(-225.0, 547.5), Vector2(-198.0, 562.5), Vector2(-240.0, 526.5), Vector2(-294.0, 508.5)],
		"line": "The Tithe-Taker drops his sack. There is nothing in it but soil."},
	"aqueduct_hound": {"title": "Spill, the Aqueduct's Hound", "kind": "crawler", "hp": 30, "scale": 1.6,
		"spots": [Vector2(-12.0, 514.5), Vector2(8.0, 516.5), Vector2(-36.0, 532.5)], "ash": 44, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-12.0, 514.5), Vector2(12.0, 516.5), Vector2(66.0, 517.5), Vector2(96.0, 502.5), Vector2(36.0, 508.5)],
		"line": "Spill lies down in the dry channel it guarded. Nothing runs in it now."},
	"charcoal_burner": {"title": "The Last Charcoal-Burner", "kind": "cinder", "hp": 36, "scale": 1.5,
		"spots": [Vector2(369.0, 559.5), Vector2(357.0, 559.5), Vector2(381.0, 550.5), Vector2(345.0, 536.5), Vector2(339.0, 565.5), Vector2(387.0, 532.5)], "ash": 46, "loot": [["relic_fragment", 3]],
		"line": "The Last Charcoal-Burner banks his fire for good. The stack smokes on without him."},
	"cracked_tollman": {"title": "The Cracked Tollman", "kind": "tollman", "hp": 40, "scale": 1.5,
		"spots": [Vector2(537.0, 152.5), Vector2(513.0, 153.5), Vector2(519.0, 150.5)], "ash": 50, "loot": [["relic_fragment", 3]],
		# round the crater's south rim (its bowl is the bell's), its west stop short of the rim's oak (513.8, 155.1: trunk, roots and a stone at (514.6, 152.2) wall x 512-516 off; the
		# old stop at (513, 153.5), set past it, was a 48 m walk round for 7 m, 2 Dec)
		"route": [Vector2(537.0, 152.5), Vector2(527.0, 154.5), Vector2(519.0, 150.5), Vector2(516.5, 157.0), Vector2(519.0, 150.5), Vector2(527.0, 154.5)],
		"line": "The Cracked Tollman rings once more, flat. The eighth bell does not answer."},
	"rope_nun": {"title": "The Bell-Rope Nun", "kind": "chanter", "hp": 34, "scale": 1.45,
		"spots": [Vector2(525.0, 202.5), Vector2(531.0, 223.5), Vector2(519.0, 187.5)], "ash": 44, "loot": [["relic_fragment", 2]],
		"route": [Vector2(525.0, 202.5), Vector2(531.0, 247.5), Vector2(513.0, 289.5), Vector2(531.0, 223.5), Vector2(516.0, 175.5)],
		"line": "The Bell-Rope Nun lets go of the rope. Under the water, something in the nave rings."},
	"cairn_counter": {"title": "The One Who Counted", "kind": "pilgrim", "hp": 38, "scale": 1.45,
		"spots": [Vector2(477.0, 361.5), Vector2(465.0, 370.5), Vector2(486.0, 355.5)], "ash": 50, "loot": [["relic_fragment", 3]],
		"route": [Vector2(477.0, 361.5), Vector2(495.0, 418.5), Vector2(537.0, 442.5), Vector2(501.0, 526.5), Vector2(444.0, 502.5), Vector2(450.0, 442.5)],
		"line": "The One Who Counted adds a stone, and stops. The count is a thousand."},
	# --- the ossuary --- the last of the bearers, still walking the Lych Way's head with its burden
	"last_bearer": {"title": "The Last Bearer", "kind": "ossuant", "hp": 36, "scale": 1.5,
		"spots": [Vector2(-97.0, 86.5), Vector2(-101.5, 86.0), Vector2(-102.5, 80.0)], "ash": 40, "loot": [["relic_fragment", 2]],
		"route": [Vector2(-97.0, 86.5), Vector2(-94.5, 108.75), Vector2(-101.8, 85.5), Vector2(-102.2, 80.0)],      # north of the orchard watch (14 m+)
		"line": "The Last Bearer sets its burden down at last. Nobody counts it."},
}

var haunts: Dictionary = {}      ## id -> Vector3 on the ground
var nodes: Dictionary = {}       ## id -> Enemy
var _markers: Dictionary = {}    ## id -> Node3D
var _acc := 0.0
var _scripts: Dictionary = {}


func _ready() -> void:
	_acc = TickPhase.first(self, TICK)
	name = "Rares"
	Events.enemy_killed.connect(_on_killed)


## `scripts`: EnemySpawner's kind -> GDScript map.
func setup(scripts: Dictionary) -> void:
	_scripts = scripts
	var space := get_world_3d().direct_space_state
	var order: Array = KEEPERS + RARES.keys().filter(func(id: String) -> bool: return id not in KEEPERS)
	for id: String in order:
		var at := _haunt(space, id)
		if at == Vector3.INF:
			push_warning("Rares: no clear haunt for %s" % id)
			PlacementLog.skip("rares", id, Vector3.ZERO, "no clear haunt")
			continue
		haunts[id] = at
		_markers[id] = _make_marker(id, at)


## Its ground: the first of its spots, then of the rings round the first (6 to 30 m out: the world has since built over some), that is
## in its own country, off every fire and camp and the haunts already given, and has room for a beat; closer to a camp when there is
## none, then anywhere it can stand.
func _haunt(space: PhysicsDirectSpaceState3D, id: String) -> Vector3:
	var cands: Array[Vector2] = []
	cands.assign(RARES[id].spots)
	var first: Vector2 = RARES[id].spots[0]
	for ring: float in [6.0, 10.0, 14.0, 18.0, 24.0, 30.0]:
		for k in 8:
			cands.append(first + Vector2.from_angle(TAU * float(k) / 8.0) * ring)
	var country := Tiers.region_id(Vector3(first.x, 0.0, first.y))
	var others := _camps()
	for h: Vector3 in haunts.values():
		others.append(Vector2(h.x, h.z))
	var fires := _fires()
	var outposts := _outposts()
	var ground := {}                               # candidate -> its floor (INF: no floor for it), looked at once
	for apart: float in APART:
		for c: Vector2 in cands:
			if not _off(c, others, apart) or not _off(c, fires, FIRE_CLEAR if apart > 0.0 else 12.0):
				continue
			if not _off(c, outposts, OUTPOST_CLEAR if apart > 0.0 else 7.0):
				continue
			if apart > 0.0 and Tiers.region_id(Vector3(c.x, 0.0, c.y)) != country:
				continue
			if not ground.has(c):
				var g := _ground(space, _over(c))
				if g != Vector3.INF and (not WorldLanes.site_at(c, 1.0).is_empty() or not SpawnRules.ok(space, g, GROUND)):
					g = Vector3.INF
				ground[c] = g
			var at: Vector3 = ground[c]
			if at != Vector3.INF and (apart == 0.0 or RARES[id].has("route") or _beat(at).size() >= 3):
				return at
	return Vector3.INF


static func _off(p: Vector2, of: Array[Vector2], r: float) -> bool:
	for q: Vector2 in of:
		if q.distance_squared_to(p) < r * r:
			return false
	return true


func _camps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c: Dictionary in EnemySpawner.standing():
		out.append(Vector2((c.at as Vector3).x, (c.at as Vector3).z))
	return out


func _fires() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for b in get_tree().get_nodes_in_group(Groups.BRAZIER):
		out.append(Vector2((b as Node3D).global_position.x, (b as Node3D).global_position.z))
	return out


## The givers' camps in the regions (each may stand at any of its spots): their small fires keep the gloom off, and a rare whose
## haunt lay in one never rose (24 Dec: Old Rook's was Ruan's own fire, and his quest could not be done).
func _outposts() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for id: String in VillageCast.OUTPOSTS:
		out.append_array((VillageCast.OUTPOSTS[id] as Dictionary).near)
	return out


## Twice a second: walk the beat near you, rest in the dark far off, come back after RESPAWN.
## The haunts' clock, on the physics tick: a rare's route and beat are laid on ground found by ray (physics on its own thread).
func _physics_process(delta: float) -> void:
	_acc += delta
	if _acc < TICK:
		return
	_acc = TickPhase.carry(_acc, TICK)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return
	var built := false
	for id: String in haunts:
		var at: Vector3 = haunts[id]
		var e := nodes.get(id) as Enemy if is_instance_valid(nodes.get(id)) else null
		var d := p.global_position.distance_to(at)
		if e == null:
			nodes.erase(id)
			var back := due(id)
			var lit := LightGrid.is_lit(at)
			_show_marker(id, back and not lit)     # a lit haunt has no body, so no pin either
			# one a tick (a teleport built every rare in reach in one frame); the builder builds them ahead, unseen (staging.gd).
			# One whose time comes while you linger where it fell waits until you look away or walk off
			if back and not lit and not built and d < NEAR and d > 25.0 and not _in_sight(at):
				spawn_rare(id)
				built = true
			continue
		if Staging.waits(e, d < NEAR):
			continue
		var de := p.global_position.distance_to(e.global_position)
		if d > FAR and de > FAR:
			if not Staging.stand_down([e]):       # untouched: waiting again where it stands
				e.queue_free()                     # back into the dark, whole
				nodes.erase(id)
		else:
			Staging.tend(e, de)


func _in_sight(at: Vector3) -> bool:
	var sp := get_parent().get_node_or_null("EnemySpawner") as EnemySpawner
	return sp != null and sp._in_sight(at)


## Its respawn time has come (it is not lying dead).
func due(id: String) -> bool:
	return Days.played() >= float(_saved("back").get(id, 0.0))


## One of the two saved tables ("fell", "back"), made on first use (a save from before them has neither).
func _saved(key: String) -> Dictionary:
	var st := Travel.system_state("rares")
	if not (st.get(key) is Dictionary):
		st[key] = {}
	return st[key]


func spawn_rare(id: String) -> Enemy:
	if not RARES.has(id) or not haunts.has(id):
		return null
	if is_instance_valid(nodes.get(id)):
		Staging.rise(nodes[id] as Enemy)          # (a direct call wants it up: the builder's waits unseen)
		return nodes[id] as Enemy
	var d: Dictionary = RARES[id]
	var script: GDScript = _scripts.get(String(d.kind))
	if script == null:
		script = load("res://core/enemy/%s.gd" % String(d.kind)) as GDScript
	if script == null:
		return null
	var at: Vector3 = haunts[id]
	var e := script.new() as Enemy
	if "dormant" in e:
		e.set("dormant", false)                   # r34: a named Pilgrim walks its round awake
	e.max_hp = roundi(float(d.hp) * HP_K)
	e.hp = float(e.max_hp)
	e.chase_range = maxf(e.chase_range, 14.0)
	e.hunt_leash = maxf(e.hunt_leash, 22.0)
	e.sleep_range = 70.0
	e.poise += 1.5
	e.strike_gloom *= 1.2
	if e is Spitter:
		(e as Spitter).spit_gloom *= 1.4           # (a caster's blow: its strike_gloom is 0)
	e.can_flee = false
	e.set_meta(&"rare_id", id)
	e.set_meta(&"display_name", String(d.title))
	e.set_meta(&"rare_name", String(d.title))      # the loot bag's title (gear_runtime.drop_rare)
	EliteKit.scale(e, Tiers.tier_at(at), false)
	var look := String(d.get("variant", ""))
	if look != "":
		Variants.pre(e, look)
	get_parent().add_child(e)
	if look != "":
		Variants.dress(e, look)
	e.global_position = at + Vector3.UP * 0.05
	e.home = at
	if d.has("route"):
		e.patrol = route(id)
		e.roam = true
		e.patrol_speed = ROUTE_PACE
	else:
		e.patrol = _beat(at)
	Guardians._grow(e, float(d.scale))         # its body, and with it what can be struck and how far it reaches
	_shimmer(e)
	nodes[id] = e
	_show_marker(id, true)
	return e


func marker(id: String) -> Node3D:
	return _markers.get(id) as Node3D


func _on_killed(e: Node) -> void:
	if e == null or not e.has_meta(&"rare_id"):
		return
	var id := String(e.get_meta(&"rare_id"))
	if not RARES.has(id):
		return
	var d: Dictionary = RARES[id]
	var fell := _saved("fell")
	var again := int(fell.get(id, 0)) > 0
	fell[id] = int(fell.get(id, 0)) + 1
	_saved("back")[id] = Days.played() + RESPAWN
	nodes.erase(id)
	_show_marker(id, false)
	var got: Array[String] = []
	# (30 Nov: systems fixer, ItemDB.scaled_ash) the economy's one scale for a rare; the x2 at tier 3+ is gone (tiers run to 9
	# in the Deeper Night now, and the doubling grew with them)
	var ash := ItemDB.scaled_ash(int(d.ash), "rare")
	if again:
		ash = maxi(1, ash / 2)                 # a repeat pays half: the first fall is the deed, as a daily's is
	Travel.give("grave_ash", ash, false)
	got.append("%d grave ash" % ash)
	for pair: Array in d.loot:
		if again and String(pair[0]) == "relic_fragment":
			continue
		Travel.give(String(pair[0]), int(pair[1]), false)
		got.append("%d %s" % [int(pair[1]), String(ItemDB.def(String(pair[0])).get("name", pair[0]))])
	Events.toast.emit("%s  (%s)" % [String(d.line), ", ".join(got)])
	if e is Node3D:
		var at := (e as Node3D).global_position + Vector3.UP
		Vfx.burst(at, SILVER, {"count": 40, "life": 1.0, "speed": Vector2(1.0, 4.0), "size": 0.06, "gravity": -1.5, "trail": 0.06})
	Travel.save_soon()


## r34: a long route's points on the ground, from the haunt. A stop with no ground, or inside what a round keeps off (a fire's light,
## a camp, another's haunt), is passed over, a leg that would cross one goes round it, and a leg through deep water is not walked:
## then it goes back the way it came.
var _routes: Dictionary = {}


func route(id: String) -> Array[Vector3]:
	if _routes.has(id):
		return (_routes[id] as Array[Vector3]).duplicate()
	var space := get_world_3d().direct_space_state
	var keep_off: Array[Vector3] = []              # xz and the radius
	for f: Vector2 in _fires():
		keep_off.append(Vector3(f.x, f.y, FIRE_CLEAR - 2.0))
	for o: Vector2 in _outposts():
		keep_off.append(Vector3(o.x, o.y, OUTPOST_CLEAR - 3.0))
	for c: Vector2 in _camps():
		keep_off.append(Vector3(c.x, c.y, 14.0))
	for other: String in haunts:
		if other != id:
			keep_off.append(Vector3((haunts[other] as Vector3).x, (haunts[other] as Vector3).z, 14.0))
	var out: Array[Vector3] = [haunts[id]]
	for c: Vector2 in RARES[id].get("route", []):
		var g := _ground(space, _over(c))
		if g != Vector3.INF and not SpawnRules.ok(space, g, GROUND):
			g = SpawnRules.find(space, c, 5.0, g.y + 8.0, GROUND, g.y, 3.0)    # a stop in a pool or on a lip: beside it
		if g == Vector3.INF or g.distance_to(out[-1]) < 1.0 or keep_off.any(func(o: Vector3) -> bool: return Vector2(o.x, o.y).distance_to(Vector2(g.x, g.z)) < o.z) \
				or _wet(out[-1], g):
			continue
		out.append_array(_round(space, out[-1], g, keep_off))
		out.append(g)
	if out.size() > 2 and _wet(out[-1], out[0]):
		for i in range(out.size() - 2, 0, -1):
			out.append(out[i])
	elif out.size() > 2:
		out.append_array(_round(space, out[-1], out[0], keep_off))
	_routes[id] = out
	return out.duplicate()


## Deep water on the straight way from `a` to `b`.
static func _wet(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 4.0)
	for k in range(1, n):
		var q := a.lerp(b, float(k) / float(n))
		q.y = RealmLand.height_at(q.x, q.z)
		if SpawnRules.water_depth(q) > 0.6:
			return true
	return false


## The points that take the leg from `a` to `b` round whatever of `keep_off` it would cross, in the order it meets them.
func _round(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, keep_off: Array[Vector3]) -> Array[Vector3]:
	var from := Vector2(a.x, a.z)
	var to := Vector2(b.x, b.z)
	var met: Array = []                            # [how far along, the point]
	for o: Vector3 in keep_off:
		var c := Vector2(o.x, o.y)
		var foot := Geometry2D.get_closest_point_to_segment(c, from, to)
		if foot.distance_to(c) >= o.z or foot.distance_to(from) < 1.0 or foot.distance_to(to) < 1.0:
			continue
		var side := (foot - c).normalized() if foot.distance_to(c) > 0.5 else (to - from).orthogonal().normalized()
		var g := _ground(space, _over(c + side * (o.z + 3.0)))
		if g != Vector3.INF and SpawnRules.ok(space, g, GROUND):
			met.append([foot.distance_to(from), g])
	met.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var out: Array[Vector3] = []
	out.assign(met.map(func(m: Array) -> Vector3: return m[1]))
	return out


## Three points round the haunt on the ground (the beat it walks).
func _beat(at: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [at]
	var space := get_world_3d().direct_space_state
	var a0 := float(hash(at.snapped(Vector3.ONE)) % 628) * 0.01
	for k in 3:
		var a := a0 + TAU * float(k) / 3.0
		var g := _ground(space, at + Vector3(cos(a) * BEAT_R, 6.0, sin(a) * BEAT_R))
		if g != Vector3.INF and absf(g.y - at.y) < 2.5 and not LightGrid.is_lit(g) and SpawnRules.ok(space, g, GROUND):
			out.append(g)
	return out


## Silver about it: a faint light and a few rising motes (it reads as "not a camp pawn" at range).
func _shimmer(e: Enemy) -> void:
	var l := OmniLight3D.new()
	l.name = "RareShimmer"
	l.light_color = SILVER
	l.light_energy = 0.7
	l.omni_range = 3.2
	l.shadow_enabled = false
	l.position = Vector3.UP * e.hp_bar_y * 0.6
	l.set_meta(Staging.HIDDEN, true)               # (a rare built ahead, asleep, shows neither until it rises)
	e.add_child(l)
	var fx := Vfx.emitter(Color(SILVER.r * 1.6, SILVER.g * 1.6, SILVER.b * 1.8), {"count": 14, "life": 1.4, "speed": Vector2(0.1, 0.5), "size": 0.035, "gravity": -0.5, "radius": 0.5, "turbulence": true})
	fx.position = Vector3.UP * e.hp_bar_y * 0.5
	fx.set_meta(Staging.HIDDEN, true)
	e.add_child(fx)
	fx.emitting = true


func _make_marker(id: String, at: Vector3) -> Node3D:
	var m := Node3D.new()
	m.name = "RareMarker_" + id
	m.set_meta("map_kind", "rare")
	m.set_meta("map_label", String(RARES[id].title))
	m.set_meta("map_color", SILVER)
	add_child(m)
	m.global_position = at
	m.add_to_group(&"map_marker")
	return m


func _show_marker(id: String, on: bool) -> void:
	var m := _markers.get(id) as Node3D
	if m == null:
		return
	if on and not m.is_in_group(&"map_marker"):
		m.add_to_group(&"map_marker")
	elif not on and m.is_in_group(&"map_marker"):
		m.remove_from_group(&"map_marker")


## Just over the ground at xz (a roof, a deck or a tree's crown above the haunt is not where a rare walks).
func _over(c: Vector2) -> Vector3:
	return Vector3(c.x, RealmLand.height_at(c.x, c.y) + 3.0, c.y)


func _ground(space: PhysicsDirectSpaceState3D, from: Vector3) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 140.0, Layers.WORLD))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
		return Vector3.INF
	return hit.position
