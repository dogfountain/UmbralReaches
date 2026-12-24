extends RefCounted
## West Marches (docs/r37_expansion.md): the places of Weirford, the Sorrow's Banks, the Fallen Hierarch
## and the Siege Lines, in the manner of realm_pois_doubled_realm.gd: ground reserved before the stamp and the flora
## (reserve), the places built after them (build), everything placed by ground ray, never fixed heights.
##
##   weirford_bridge   the stone bridge on the Pilgrims' Road over the Sorrow (r37_bridge.glb)
##   weirford_mill     the mill on the weir, its wheel turning (r37_mill.glb)
##   weirford_town     the inn (The Grey Heron), the smithy, two cottages, the stables, the square's well and
##                     stall, the watch hut (Blender: art/models/props_w2/weirford_<id>.glb): lit windows, chimney smoke,
##                     people (village_cast_west_marches.gd)
##   sorrow_shrine     the drowned shrine in the river (a secret: site_west_marches.gd), a chest, fords and posts
##   hierarch_*        the Fallen Hierarch in the Siege Lines, his hand, and his empty plinth in the old valley
##                     (realm_pois_hierarch.gd builds them; the POIS entries stay here)
##   siege_line        the inner earthwork's palisade arcs and the north gate, ringing the fallen Hierarch
##   siege_trebs       three rotted trebuchets behind the palisade, every arm cocked on the skull
##   siege_tower       a four-storey siege tower you can climb (its stairs are built in), a chest at the top; its
##                     ramp runs down toward the skull
## Same API as the Realm's other places (groups "world_poi", "loot_chest"; every host carries meta "region").
## Built by realm_pois.gd. No class_name: preload by path.

const Shelter := preload("res://core/weather/shelter.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Kit := preload("res://core/world/realm/west_marches_kit.gd")
const PropModels := preload("res://core/world/realm/prop_models.gd")
const DROWNED := "ruin_drowned.glb"
const Hearth := preload("res://core/world/realm/cottage_hearth.gd")
const Hier := preload("res://core/world/realm/realm_pois_hierarch.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const RoomDresser := preload("res://core/world/interiors/room_dresser.gd")
const RoomSets := preload("res://core/world/interiors/room_sets.gd")
const W2 := preload("res://core/world/props_w2/w2_models.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const UFWater := preload("res://core/world/realm/wonders/upward_falls/water.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const Camps := preload("res://core/world/realm/west_marches_camps.gd")
const EastKit := preload("res://core/world/realm/east_works_kit.gd")        ## (its notice(): a board that carries a reading)

const WATER := -0.9

## id -> {at, size (footprint, local x by z), yaw, h (wall height), region, title, line, kind}
const BLD := {
	"inn": {"at": Vector2(-284.0, 76.5), "size": Vector2(13.0, 9.0), "yaw": 0.0, "h": 3.4, "roof": "slate", "wall": "brick", "glow": 4, "region": "weirford"},
	"smithy": {"at": Vector2(-272.0, 95.5), "size": Vector2(8.0, 6.0), "yaw": PI, "h": 3.0, "roof": "slate", "wall": "brick", "glow": 1, "open": true, "region": "weirford"},
	"cot_a": {"at": Vector2(-263.0, 79.5), "size": Vector2(6.5, 5.0), "yaw": 0.0, "h": 2.7, "roof": "wood", "wall": "brick", "glow": 1, "region": "weirford"},
	"cot_b": {"at": Vector2(-256.0, 94.5), "size": Vector2(6.0, 5.0), "yaw": PI, "h": 2.7, "roof": "wood", "wall": "brick", "glow": 1, "region": "weirford"},
	"stables": {"at": Vector2(-294.0, 112.5), "size": Vector2(12.0, 7.0), "yaw": PI * 0.5, "h": 3.0, "roof": "wood", "wall": "wood", "glow": 0, "open": true, "region": "weirford"},
	"watch_hut": {"at": Vector2(-328.0, 81.5), "size": Vector2(5.0, 4.0), "yaw": 0.0, "h": 2.6, "roof": "wood", "wall": "wood", "glow": 1, "region": "weirford"},
	"mill_house": {"at": Vector2(-319.5, 78.5), "size": Vector2(11.0, 9.5), "yaw": 0.0, "h": 0.0, "region": "weirford"},
}

const POIS := {
	"weirford_bridge": {"at": Vector2(-306.0, 86.1), "title": "Weirford Bridge", "line": "the last bridge the Order did not burn", "region": "weirford", "r": 16.0},
	"weirford_mill": {"at": Vector2(-312.0, 78.5), "title": "The Weir Mill", "line": "it ground the abbey's flour, and kept its head down", "region": "weirford", "r": 14.0},
	"weirford_town": {"at": Vector2(-288.0, 86.5), "title": "Weirford", "line": "warm, and wary", "region": "weirford", "r": 26.0},
	"sorrow_shrine": {"at": Hier.SHRINE_C, "title": "The Drowned Shrine", "line": "the river came to see it, and stayed", "region": "sorrow", "r": 9.0, "wet": true},
	"hierarch_statue": {"at": Hier.HEAD_C, "title": "The Fallen Hierarch", "line": "he was raised taller than the Stair", "region": "siege", "r": 34.0},
	"hierarch_hand": {"at": Hier.HEAD_C + Vector2(-26.0, 46.0), "title": "The Hierarch's Hand", "line": "palm up, as if for a coin", "region": "siege", "r": 7.0},
	"hierarch_plinth": {"at": Hier.PLINTH_C, "title": "The Empty Plinth", "line": "his feet are still on it", "region": "plinth", "r": 26.0},
	"siege_line": {"at": Vector2(-309.0, 167.5), "title": "The Outer Earthwork", "line": "the Marches dug in here, and then dug in deeper", "region": "siege", "r": 22.0},
	"siege_trebs": {"at": Vector2(-303.0, 171.5), "title": "The Trebuchet Line", "line": "every arm cocked on the giant", "region": "siege", "r": 18.0},
	"siege_tower": {"at": TOWER_AT, "title": "The Siege Tower", "line": "four floors, and a giant to climb", "region": "siege", "r": 10.0},
}

const LOOT := {
	"sorrow_shrine": ["reliquary", {"grave_ash": 18, "relic_fragment": 1}],
	"siege_tower_top": ["iron", {"grave_ash": 15, "grave_iron": 2, "relic_fragment": 1}],
	"weirford_loft": ["wood", {"grave_ash": 9, "grave_iron": 1}],
	"siege_camp": ["wood", {"grave_ash": 8, "grave_iron": 1}],
}

## The Siege Lines' engines, drawn up round the fallen Hierarch (HEAD_C): the trebuchets stand behind the palisade
## (xz, each aimed at the skull), the siege tower on the east flank with its ramp running down toward the skull. The middle one's arm
## has fallen across the fence, which is down there; the east one's reaches over its tips.
## (30 Nov, floor_water: the west one stood at (-333, 175.5), its 16 m pad's south-west corner 2 m off the Sorrow's centreline, and
## the pad, cut to its lowest corner, lay 1.3 m under the river: it moved 8 m in toward the skull, every corner 11 m or more off the
## river and inside the palisade's ring. siege_flags.gd SIEGE_PADS keeps its flags in step)
const TREBS := [Vector2(-325.0, 178.5), Vector2(-299.0, 170.5), Vector2(-291.0, 176.0)]
const FALLEN := 1                        ## which of them has its arm down
const TOWER_AT := Vector2(-275.0, 185.5)
const RING_R := 43.0                     ## the inner earthwork's radius round the skull (RealmLayout.SIEGE_RINGS)
const GATE_HALF := 3.65                  ## the palisade gate's half width: the fence starts at its posts
const PANEL := 4.2                       ## a run of the fence
const FENCE_ENDS := [-127.0, -48.0]      ## bearings (degrees, 0 east, 90 south): on the fallen block by the Sorrow's bank, and at the breach by the siege tower
const GATE_WAY := [Vector2(-309.3, 154.5), Vector2(-309.4, 162.5), Vector2(-308.5, 171.0)]       ## in by the gate: kept clear
const CAPTAIN_SPOTS := [Vector2(-313.0, 157.0), Vector2(-316.0, 157.0), Vector2(-310.0, 154.0), Vector2(-322.0, 154.0)]     ## Varr's haunts
## Barrels and crates against a wall: the floor they may take, in the building's own frame (design metres).
const CLUTTER := {"inn": Rect2(4.75, 1.5, 1.38, 2.6), "smithy": Rect2(-3.6, -2.6, 1.6, 2.5)}

static var spots := {}                   ## id -> {at: Vector3, yaw, rect}
static var built: Array[String] = []
static var deck_rect := Rect2()          ## the bridge's walkable deck (xz) ...
static var deck_y := 0.0                 ## ... and its top: the walking network floors it (people cross the Sorrow)
static var arena: Node = null            ## the Speaking Crown's BossArena (tests)
static var _pads := {}                   ## engine index (the tower: "tower") -> its ground as levelled (reserve)


static func release() -> void:
	spots.clear()
	deck_rect = Rect2()
	arena = null
	Kit.release()


## The walkable decks for the villagers' nav (village_nav.gd decks): [] until the bridge is built.
static func decks() -> Array:
	if deck_rect.size == Vector2.ZERO:
		return []
	return [{"rect": deck_rect, "y": deck_y}]


static func _bx(ctr: Vector2, half: Vector2) -> Rect2:
	return Rect2(ctr - half, half * 2.0)


## A building as built: BLD's design, with the scale pilot's plot and proportions over it ("s": its scale about its foot).
static func bld(id: String) -> Dictionary:
	return Pilot.bld(id, BLD[id])


static func _footprint(d: Dictionary) -> Rect2:
	var s: Vector2 = (d.size as Vector2) * float(d.get("s", 1.0))
	var half := s * 0.5 + Vector2(1.6, 1.6)
	if absf(sin(float(d.yaw))) > 0.7:
		half = Vector2(half.y, half.x)
	return _bx(d.at, half)


# --- reserve (before the stamp and the flora) ---------------------------------------------------

static func reserve(root: Node) -> void:
	spots.clear()
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):
		if a == "--no-r37-west":
			return
	var space := (root as Node3D).get_world_3d().direct_space_state
	for id: String in BLD:
		var d: Dictionary = bld(id)
		var rc := _footprint(d)
		var lo := INF
		var hi := -INF
		for ix in 5:
			for iz in 5:
				var gy := RealmLayout.ground(space, rc.position.x + rc.size.x * ix * 0.25, rc.position.y + rc.size.y * iz * 0.25)
				lo = minf(lo, gy)
				hi = maxf(hi, gy)
		spots["bld_" + id] = {"at": Vector3(d.at.x, lo, d.at.y), "yaw": float(d.yaw), "rect": rc}
		WorldLanes.register_site("r37w_" + id, rc, lo + 0.05, lo)
	var bk := Pilot.BRIDGE if Pilot.on() else Vector3.ONE
	WorldLanes.register_lane("r37w_bridge", [Vector2(Pilot.BRIDGE_C.x - 16.0 * bk.x, Pilot.BRIDGE_C.y), Vector2(Pilot.BRIDGE_C.x + 18.0 * bk.x, Pilot.BRIDGE_C.y)], 3.4 * bk.z)
	WorldLanes.register_lane("r37w_weir", [Vector2(-313.0, 78.5), Vector2(-297.0, 78.5)], 3.0)
	Flora.tree_clear.append([Vector2(-298.0, 86.5), 30.0])
	Hier.reserve(space)
	# the west trebuchet on its own pad; the other two and the siege tower stand close together on one level (each cut to its own lowest
	# corner, their pads lay at three heights through one another: square pits, an engine sunk against the next one's step)
	var tc := _bx(TREBS[0], Vector2(8.0, 8.0))
	_pads[0] = _lo(space, tc)
	WorldLanes.register_site("r37w_treb_0", tc, float(_pads[0]) + 0.05, float(_pads[0]))
	var yard := (_g(space, TREBS[1].x, TREBS[1].y) + _g(space, TREBS[2].x, TREBS[2].y)) * 0.5
	for pad: Array in [[1, TREBS[1], 8.5, "r37w_treb_1"], [2, TREBS[2], 8.5, "r37w_treb_2"], ["tower", TOWER_AT, 8.0, "r37w_tower"]]:
		_pads[pad[0]] = yard - 0.05
		WorldLanes.register_terrace(pad[3], pad[1], pad[2], yard)
	Flora.tree_clear.append([TOWER_AT, 14.0])
	Flora.tree_clear.append([TREBS[0], 14.0])
	Flora.tree_clear.append([TREBS[1], 28.0])
	for c: Vector2 in Camps.CAMPS:                 # the camps: a hide shelter ran into a willow's trunk
		Flora.tree_clear.append([c, 5.0])
	# the palisade: no trunk in its line, no undergrowth through its logs; its west end and the block it runs onto claim their bank (a
	# river crossing keeps off a site: waterworks.gd _site_near)
	var runs := {-1: [], 1: []}
	for pn: Array in _panels():
		var at: Vector2 = pn[0]
		Flora.tree_clear.append([at, 4.0])
		(runs[-1 if at.x < Hier.HEAD_C.x else 1] as Array).append(at)
	for side: int in runs:
		WorldLanes.register_lane("r37w_palisade_%d" % side, runs[side], 0.6)
	var west: Vector2 = (runs[-1] as Array).back()
	WorldLanes.register_site("r37w_palisade_end", _bx(west + Vector2(-2.6, 0.8), Vector2(4.6, 3.4)), _g(space, west.x, west.y), 60.0)
	WorldLanes.register_lane("r37w_siege_gate", GATE_WAY, 1.6)
	print("REALM_POI r37 west reserved %s" % [spots.keys()])


## The way trebuchet `i` lies: its arm throws toward the model's +X, aimed at the skull.
static func _treb_yaw(i: int) -> float:
	var to: Vector2 = Hier.HEAD_C - TREBS[i]
	return atan2(-to.y, to.x) + 0.08 * float(i - 1)


## Does trebuchet `i` stand on p (its sills and wheels, and the fallen one's arm)? The standing ones' arms pass over a fence.
static func _engine_on(i: int, p: Vector2) -> bool:
	var q: Vector2 = (p - TREBS[i]).rotated(_treb_yaw(i))
	if q.x > -7.7 and q.x < 5.8 and absf(q.y) < 3.4:
		return true
	return i == FALLEN and q.x > -12.4 and q.x <= -7.7 and q.y > 1.0 and q.y < 4.2


## The palisade's runs, outward from the gate on either side: [middle (xz), bearing (rad), number]. A run an engine stands on or a way
## goes through is left out.
static func _panels() -> Array:
	var out: Array = []
	var da := PANEL / RING_R
	var n := 0
	for side in 2:
		var dir := -1.0 if side == 0 else 1.0
		var a := -PI * 0.5 + dir * (asin(GATE_HALF / RING_R) + da * 0.5)
		while (a - deg_to_rad(float(FENCE_ENDS[side]))) * dir <= 0.0:
			var at: Vector2 = Hier.HEAD_C + Vector2(cos(a), sin(a)) * RING_R
			var clear := true
			for o: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var p := at + Vector2(-sin(a), cos(a)) * PANEL * o
				if RealmLayout.path_dist(p) < 0.5 or range(TREBS.size()).any(func(i: int) -> bool: return _engine_on(i, p)):
					clear = false
			if clear:
				out.append([at, a, n])
			n += 1
			a += dir * da
	return out


static func _lo(space: PhysicsDirectSpaceState3D, rc: Rect2) -> float:
	var lo := INF
	for ix in 4:
		for iz in 4:
			lo = minf(lo, RealmLayout.ground(space, rc.position.x + rc.size.x * ix / 3.0, rc.position.y + rc.size.y * iz / 3.0))
	return lo


static func _g(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


# --- build (after the flora) ------------------------------------------------------------------------

static func build(holder: Node3D) -> void:
	built.clear()
	var space := holder.get_world_3d().direct_space_state
	for id: String in POIS:
		var d: Dictionary = POIS[id]
		var at: Vector2 = d.at
		var host := Node3D.new()
		host.name = "Poi_" + id
		host.set_meta("site", "poi_" + id)
		holder.add_child(host)
		host.add_to_group("world_poi")
		host.set_meta("poi", id)
		host.set_meta("title", d.title)
		host.set_meta("line", d.line)
		host.set_meta("region", d.region)
		host.set_meta("centre", Vector3(at.x, _g(space, at.x, at.y), at.y))
		host.set_meta("radius", float(d.r))
		host.set_meta("r37", true)
		match id:
			"weirford_bridge": _bridge(host, space)
			"weirford_mill": _mill(host, space)
			"weirford_town": _town(host, space)
			"sorrow_shrine": _shrine(host, space)
			"hierarch_statue": arena = Hier.statue(host, space)
			"hierarch_hand": Hier.hand(host, space)
			"hierarch_plinth": Hier.plinth(host, space)
			"siege_line": _siege_line(host, space)
			"siege_trebs": _trebs(host, space)
			"siege_tower": _tower(host, space)
		built.append(id)
	var camp_host := Camps.build(holder, space)
	_chest(camp_host, "siege_camp", camp_host.get_meta("box"), 0.3)
	print("REALM_POI r37 west built %s" % [built])


# --- shared pieces ------------------------------------------------------------------------------

static func _chest(host: Node3D, id: String, at: Vector3, yaw: float) -> Node3D:
	var c: Node3D = Chest.new()
	c.name = "Chest_" + id
	c.set("chest_id", id)
	var l: Array = LOOT.get(id, ["wood", {"grave_ash": 6}])
	c.set("tier", l[0])
	c.set("loot", (l[1] as Dictionary).duplicate())
	c.set("big", lerpf(1.0, Pilot.PROP, Pilot.weight(at.x, at.z)))
	host.add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return c


## An inscription (lore_db entry `id`) standing at `at`.
static func _lore(host: Node3D, id: String, at: Vector3, mark := Vector3.INF) -> void:
	var s := Inscription.make(id)
	host.add_child(s)
	s.global_position = at
	s.set("mark", mark if mark != Vector3.INF else at)


static func _kit() -> Pilot.SKit:
	LK.ensure_mats()
	Pilot.ensure_mats()
	var k := Pilot.SKit.new()
	k.keep_lanes = false
	return k


## The street lanterns: (x, z, facing). lanterns() is the list as built (the scale pilot stands them at the wider bridge's ends).
const LANTERNS := [Vector3(-293.0, 84.2, PI), Vector3(-293.0, 88.0, 0.0), Vector3(-297.5, 91.5, 0.0), Vector3(-319.0, 84.2, PI), Vector3(-319.0, 88.0, 0.0)]


static func lanterns() -> Array:
	return Pilot.LANTERNS if Pilot.on() else LANTERNS


## An iron lantern on a post with a scrolled bracket, its cage hung from it (lamp_street.glb), at the town's prop scale;
## the glass and the flame are the Lamp's that lights it (lamps/lamp_places.gd: at (0, 2.8, 0.6) x the same scale).
static func _lantern(pm: PropModels, at: Vector3, face: float) -> void:
	pm.add("lamp_street.glb", Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * Pilot.prop()), at), "Street")


## The rooms' furniture (art/models/props: modelled, one mesh per material set per room), in the house's own frame (design
## metres; x across, +z to the door; the floor's top at 0.66): [file, x, z, yaw, x scale, collider height (0: none)].
## Kept off each room's door line and its hearth (back wall, x = 0.3 w), and off the inn's walk from the door to the hearth.
## (map audit, 18 Nov: the inn, the cottages and the watch hut were the same empty plaster box inside)
const FURNISH := {
	"inn": [["bar_counter", -5.4, -2.875, PI, 1.0, 1.08], ["bar_counter", -4.2, -2.875, PI, 1.0, 1.08], ["bar_counter", -3.0, -2.875, PI, 1.0, 1.08],
		["bar_shelf", -5.4, -3.985, PI, 1.0, 0.0], ["bar_shelf_b", -4.2, -3.985, PI, 1.0, 0.0], ["bar_shelf", -3.0, -3.985, PI, 1.0, 0.0],
		["barrel", -1.7, -3.6, 0.0, 1.0, 0.85], ["barrel", -1.0, -3.65, 0.6, 1.0, 0.85],
		["tavern_table", -3.6, 0.6, 0.0, 1.0, 0.8], ["bench", -3.6, -0.25, 0.0, 1.13, 0.0], ["bench", -3.6, 1.45, 0.0, 1.13, 0.0],
		["tavern_table", -3.6, 3.0, 0.0, 1.0, 0.8], ["bench", -3.6, 2.15, 0.0, 1.13, 0.0],
		["tavern_table", 3.6, 3.1, 0.0, 1.0, 0.8], ["bench", 3.6, 2.25, 0.0, 1.13, 0.0],
		["firewood", 5.4, -3.2, 0.3, 1.0, 0.0], ["crate", -5.6, 3.55, 0.2, 1.0, 0.68], ["sack", -5.6, 2.8, 0.9, 1.0, 0.0]],
	"cot_a": [["barrel", -2.4, -1.75, 0.0, 1.0, 0.85], ["sack", -1.75, -1.8, 0.5, 1.0, 0.0], ["crate", 2.4, 1.6, 0.3, 1.0, 0.68],
		["firewood", 2.4, 0.4, PI * 0.5, 1.0, 0.0]],
	"cot_b": [["barrel", -2.2, -1.75, 0.0, 1.0, 0.85], ["sack_open", -1.6, -1.8, 0.5, 1.0, 0.0], ["crate", 2.2, 1.6, 0.3, 1.0, 0.68],
		["firewood", 2.2, 0.4, PI * 0.5, 1.0, 0.0]],
	"watch_hut": [["barrel", -1.8, -1.3, 0.0, 1.0, 0.85], ["crate", -1.75, 1.2, 0.2, 1.0, 0.68], ["firewood", 1.5, 0.9, 0.2, 1.0, 0.0]],
}


static func _furnish(host: Node3D, k: OssKit, id: String, at: Vector3, yaw: float, s: float) -> void:
	if not FURNISH.has(id):
		return
	var b := Basis(Vector3.UP, yaw)
	var pm := PropModels.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for f: Array in FURNISH[id]:
		var file := String(f[0])
		var lb := b * Basis(Vector3.UP, float(f[3]))
		var pos := at + b * (Vector3(float(f[1]), 0.66, float(f[2])) * s)
		pm.add(file + ".glb", Transform3D(lb.scaled(Vector3(float(f[4]), 1.0, 1.0) * s), pos))
		var ch := float(f[5])
		if ch > 0.0:
			var sz := PropModels.size_of(file + ".glb")
			k.collider(pos + Vector3.UP * (ch * 0.5 * s), Vector3(sz.x * float(f[4]), ch, sz.z) * s, lb)
		if file == "tavern_table":
			k.candle_cluster(pos + Vector3.UP * (0.8 * s), 3, 0.16, rng)
	pm.commit(host, "Furn_" + id, false)


## The room's lived-in layer (interiors/room_dresser.gd): the archetype its owner's story gives it (room_sets.gd ASSIGN), laid
## round the hand-placed FURNISH pieces, which it treats as taken. Closed houses only (the open smithy and stables are dressed by the people).
static func _dress_room(host: Node3D, k: OssKit, id: String, at: Vector3, d: Dictionary, s: float) -> void:
	var arch := RoomSets.assigned(id)
	if arch == "" or bool(d.get("open", false)) or float(d.h) <= 0.0:
		return
	var t := 0.34
	var taken: Array[Rect2] = []
	for f: Array in FURNISH.get(id, []):
		taken.append(RoomDresser.footprint(String(f[0]) + ".glb", float(f[1]), float(f[2]), float(f[3]), float(f[4])))
	if CLUTTER.has(id):
		taken.append(CLUTTER[id])
	# the windows weirford_houses.py cuts in these walls: one in the middle of each end wall (4.5 m deep and over), one in
	# the back wall (5 m wide and over), left of the hearth. Nothing is hung across them.
	var mounted: Array[Rect2] = []
	var hx := float(d.size.x) * 0.5 - t
	var hz := float(d.size.y) * 0.5 - t
	if float(d.size.y) >= 4.5:
		mounted.append(Rect2(-hx - 0.1, -0.55, 0.4, 1.1))
		mounted.append(Rect2(hx - 0.3, -0.55, 0.4, 1.1))
	if float(d.size.x) >= 5.0:
		mounted.append(Rect2(float(d.size.x) * 0.3 - 2.95, -hz - 0.1, 1.1, 0.4))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "_candles")
	var b := Basis(Vector3.UP, float(d.yaw))
	var lit := int(d.get("glow", 0)) > 0
	RoomDresser.dress(host, {"id": id, "archetype": arch, "origin": at + b * Vector3(0.0, 0.66 * s, 0.0), "yaw": float(d.yaw),
		"half": Vector2(hx, hz), "mounted": mounted, "s": s, "height": float(d.h) - 0.66, "door_x": 0.0,
		"door_w": float(d.get("door_w", 1.4)), "hearth_x": float(d.size.x) * 0.3 if lit else INF,
		"taken": taken, "lit": lit,
		"candles": func(p: Vector3) -> void: k.candle_cluster(p, 3, 0.16, rng)})


static func _building(host: Node3D, space: PhysicsDirectSpaceState3D, id: String) -> Vector3:
	var d: Dictionary = bld(id)
	var s := float(d.get("s", 1.0))
	var rc := _footprint(d)
	var lo := INF
	for ix in 5:
		for iz in 5:
			lo = minf(lo, _g(space, rc.position.x + rc.size.x * ix * 0.25, rc.position.y + rc.size.y * iz * 0.25))
	var at := Vector3(d.at.x, lo, d.at.y)
	var b := Basis(Vector3.UP, float(d.yaw))
	# the building (tools/blender/props_w2/weirford_houses.py, at design size: the scale pilot's `s` about its foot); its
	# collision is the old house's solids (plinth, floor, walls, steps, stack, hearth breast), its windows glow (dark: lit 0)
	var m := W2.place(host, "weirford_%s.glb" % id, Transform3D(b, at), {"name": "Bld_%s_model" % id, "scale": Vector3.ONE * s, "lod": [70.0, 190.0]})
	if m != null:
		for n in m.find_children("*WinDark*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).set_instance_shader_parameter(&"lit", 0.0)
	var k := _kit()
	_occluders(k, at, b, d, s)
	_furnish(host, k, id, at, float(d.yaw), s)
	_dress_room(host, k, id, at, d, s)
	k.commit(host, "Bld_" + id)
	_smoke(host, id, at, b, d, s)
	if not bool(d.get("open", false)) and float(d.h) > 0.0:
		var t := 0.34
		var hh := (float(d.h) - 0.66) * 0.5
		Interiors.room_lights(host, "bld_" + id, at + Basis(Vector3.UP, float(d.yaw)) * Vector3(0, (0.66 + hh) * s, 0), float(d.yaw), Vector3(d.size.x * 0.5 - t, hh, d.size.y * 0.5 - t) * s, int(d.get("glow", 0)) > 0, 1.8 * s)
		if int(d.get("glow", 0)) > 0:
			Hearth.fire(host, at, Basis(Vector3.UP, float(d.yaw)), float(d.size.y), t, float(d.size.x) * 0.3, "bld_" + id, s)
			_window_trails(host, id, at, float(d.yaw), d)
	elif int(d.get("glow", 0)) > 0:
		var mouth := at + b * (Vector3(0.0, 1.2, float(d.size.y) * 0.5 + 0.5) * s)
		Interiors.shaft(host, "OpenTrail_%s" % id, mouth, b * Vector3(0.0, -0.2, 1.0), Color(1.0, 0.42, 0.14), 1.5 * s, 11.0, 38.0)
	return at


## The walls hide what is behind them (occlusion culling, as the kit's solid walls did): their boxes, in the world.
static func _occluders(k: OssKit, at: Vector3, b: Basis, d: Dictionary, s: float) -> void:
	var w := float(d.size.x)
	var dp := float(d.size.y)
	var y0 := 0.66
	var y1 := float(d.h) + 0.2
	var t := 0.34
	var ym := (y0 + y1) * 0.5
	var hy := (y1 - y0) * 0.5
	for box: Array in [[Vector3(0.0, ym, -dp * 0.5 + t * 0.5), Vector3(w * 0.5, hy, t * 0.5)],
			[Vector3(-w * 0.5 + t * 0.5, ym, 0.0), Vector3(t * 0.5, hy, dp * 0.5)], [Vector3(w * 0.5 - t * 0.5, ym, 0.0), Vector3(t * 0.5, hy, dp * 0.5)]]:
		k.solids.append([at + b * ((box[0] as Vector3) * s), b, (box[1] as Vector3) * s])


## The chimney's pot top in the house's design frame (weirford_houses.py chimney(): x 0.3 w, over the hearth on the back wall,
## or mid-roof over an open forge), where the smoke rises. The stables have no fire.
static func chimney(d: Dictionary) -> Vector3:
	var w := float(d.size.x)
	var dp := float(d.size.y)
	var rise := (dp * 0.5 + 0.7) * tan(deg_to_rad(38.0))
	var z := (-(dp * 0.5 - 0.34 - 0.35)) if not bool(d.get("open", false)) else -dp * 0.18
	return Vector3(w * 0.3, float(d.h) + rise * 1.35 + 1.2, z)


static func _smoke(host: Node3D, id: String, at: Vector3, b: Basis, d: Dictionary, s: float) -> void:
	if int(d.get("glow", 0)) <= 0:
		return
	var em := Vfx.emitter(Color(0.52, 0.52, 0.57, 0.5), {"count": 12, "life": 5.0, "speed": Vector2(0.55, 0.9), "size": 0.9 * s, "gravity": 0.12, "damping": 0.05, "radius": 0.12 * s, "additive": false, "spread": 12.0})
	if em == null:
		return
	em.name = "ChimneySmoke"
	host.add_child(em)
	em.global_position = at + b * (chimney(d) * s)
	em.emitting = true


## Cones out of the lit panes and the door, aimed down the front face (local +z). Same openings as the model's
## (weirford_houses.py windows()).
static func _window_trails(host: Node3D, id: String, at: Vector3, yaw: float, d: Dictionary) -> void:
	var b := Basis(Vector3.UP, yaw)
	var w := float(d.size.x)
	var depth := float(d.size.y)
	var dw := float(d.get("door_w", 1.4))
	var dh := float(d.get("door_h", 2.4))
	var s := float(d.get("s", 1.0))
	var nglow := int(d.get("glow", 0))
	var span := w * 0.5 - dw * 0.5 - 1.0
	if span > 0.9:
		var xs: Array[float] = [-(dw * 0.5 + span * 0.55), dw * 0.5 + span * 0.55]
		for i in xs.size():
			if i < nglow or nglow >= 2:
				var pos := at + b * (Vector3(xs[i], 1.9 + (dh - 2.4) * 0.4, depth * 0.5 + 0.35) * s)
				Interiors.shaft(host, "WinTrail_%s_%d" % [id, i], pos, b * Vector3(0.0, -0.45, 1.0), Color(1.0, 0.58, 0.26), 1.15 * s, 10.0, 24.0)
	var door := at + b * (Vector3(0.0, 1.35 + (dh - 2.4) * 0.4, depth * 0.5 + 0.45) * s)
	Interiors.shaft(host, "DoorTrail_%s" % id, door, b * Vector3(0.0, -0.32, 1.0), Color(1.0, 0.52, 0.2), 1.3 * s, 11.0, 32.0)


## `n` barrels and crates on a building's CLUTTER floor (the square's own models at the town's prop scale; the colliders are the boxes they
## were), none in another or in the wall; one that finds no room is left out. `foot` is the building's, at its floor's height.
static func _clutter(k: OssKit, pm: PropModels, id: String, foot: Vector3, rng: RandomNumberGenerator, n: int) -> void:
	var pk := Pilot.prop()
	var d := bld(id)
	var b := Basis(Vector3.UP, float(d.yaw))
	var ds := float(d.get("s", 1.0))
	var room := Rect2((CLUTTER[id] as Rect2).position * ds, (CLUTTER[id] as Rect2).size * ds)
	var put: Array = []                                      # [xz, reach]
	for i in n:
		var s := rng.randf_range(0.5, 0.85) * pk
		var barrel := rng.randf() < 0.5
		var turn := rng.randf() * TAU
		var r := s * (0.4 if barrel else 0.63)              # a crate reaches to its corners
		for _try in 24:
			var q := Vector2(rng.randf_range(room.position.x + r, room.end.x - r), rng.randf_range(room.position.y + r, room.end.y - r))
			if put.any(func(o: Array) -> bool: return (o[0] as Vector2).distance_to(q) < float(o[1]) + r):
				continue
			put.append([q, r])
			var at := foot + b * Vector3(q.x, 0.0, q.y)
			var rb := Basis(Vector3.UP, turn)
			var file := "barrel.glb" if barrel else "crate.glb"
			var tall := s if barrel else s * 0.9
			pm.add(file, Transform3D(rb.scaled(Vector3.ONE * (tall / PropModels.size_of(file).y)), at))
			k.collider(at + Vector3(0, tall * 0.5, 0), Vector3(s * 0.8, s, s * 0.8) if barrel else Vector3(s, tall, s), rb)
			break


# --- Weirford -------------------------------------------------------------------------------------

static func _bridge(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var bk := Pilot.BRIDGE if Pilot.on() else Vector3.ONE        # the scale pilot: a longer, much wider deck
	var xe := Pilot.BRIDGE_C.x + 14.0 * bk.x
	var xw := Pilot.BRIDGE_C.x - 14.0 * bk.x
	var ge := _g(space, xe, Pilot.BRIDGE_C.y)
	var gw := _g(space, xw, Pilot.BRIDGE_C.y)
	var y := maxf(ge, gw) - 0.05
	var br := Kit.place(host, "r37_bridge.glb", Transform3D(Basis(Vector3.UP, 0.0), Vector3(Pilot.BRIDGE_C.x, y, Pilot.BRIDGE_C.y)), {"scale": bk})
	if br:
		FarDetail.register(br, FarDetail.hull(AABB(Vector3(-14.0, -2.0, -2.2), Vector3(28.0, 3.0, 4.4)), 0.0, Color(0.16, 0.15, 0.14)), Transform3D.IDENTITY, 110.0 * bk.z)
	deck_rect = Rect2(Vector2(xw, Pilot.BRIDGE_C.y - 1.3 * bk.z), Vector2(28.0 * bk.x, 2.6 * bk.z))
	deck_y = y
	_abutment(host, space, y, bk)
	host.set_meta("approach", Vector3(xe, ge, Pilot.BRIDGE_C.y))
	var lp := Vector3(xe - 1.5, y + 1.0, Pilot.BRIDGE_C.y - 2.0 * bk.z)
	_lore(host, "r37w_bridge", lp, lp)


## Where the deck stands over the west bank: a stone approach ramp from its end down to the ground
## (a tilted slab, its far end buried), so the Watch's road does not drop off the bridge.
static func _abutment(host: Node3D, space: PhysicsDirectSpaceState3D, y: float, bk := Vector3.ONE) -> void:
	var xa := Pilot.BRIDGE_C.x - 13.8 * bk.x
	var xb := xa - 4.6 * bk.x
	var yb := _g(space, xb, Pilot.BRIDGE_C.y)
	if y - minf(yb, _g(space, (xa + xb) * 0.5, Pilot.BRIDGE_C.y)) < 0.15:
		return                              # the bank meets the deck: a slab laid level in the road only showed through it in patches
	var dir := Vector2(xb - xa, yb - y)
	var len := dir.length()
	var ang := atan2(dir.y, dir.x)
	var u := dir / len
	var up := Vector2(u.y, -u.x)            # u runs west and down: this is the slab's upper normal
	var thick := 1.4
	var run := len + 1.0
	var c2 := Vector2(xa, y) + u * (run * 0.5 - 0.3) - up * (thick * 0.5)
	var k := _kit()
	k.box("stone", Vector3(c2.x, c2.y, Pilot.BRIDGE_C.y), Vector3(run, thick, 2.2 * bk.z), Basis(Vector3.BACK, ang), true, 0.85)
	k.commit(host, "BridgeApproach")


## The wheel's water (1 Dec, Luke: "it's not even in the water"). r37_mill.glb (tools/blender/r37_west.py asset_mill) has the race:
## the wheel turns along the mill's east wall (its plane x -8.75, axle z 3.75, rim 3.37: the foot at 0.38), the race's floor top 0.2,
## the tail turning east at y -2.6 .. -4 to its lip at x -4.6 (short of the bridge, whose parapet starts at y -4.6), the flume's floor at z 7.32 from the pond to y 0.5. Here, in that
## model frame (Blender x, y, z; `mp` the mill's old frame -> world): the race's water at z 0.65 (the buckets 0.27 in it), the river's
## own surface (flow map and region tint, a boil where the buckets come up), the flume's water and the sheet it pours onto the wheel,
## the tail's spill to the river (the fall's sheet and foam), spray where the buckets leave the water, and the wheel's collider.
static func _mill_race(host: Node3D, space: PhysicsDirectSpaceState3D, root: Node3D, mp: Callable, y: float, ms: float) -> void:
	var at := func(bx: float, by: float, bz: float) -> Vector3: return mp.call(Vector3(-207.0 + bx, y + bz, 58.0 - by))
	var foot: Vector3 = at.call(-8.75, -0.9, 0.65)                   # where the buckets come up out of the water
	var wm := LM.shader_mat("res://world/realm/realm_water.gdshader", {"churn": Vector4(foot.x, foot.z, 1.4 * ms, 0.85), "shore_foam": 1.0, "flow_speed": 1.6})
	preload("res://core/world/realm/water_tint.gd").apply(wm)
	preload("res://core/world/realm/water_flow.gd").apply(wm)
	var sheets: Array = [                                            # [points, width] (UFWater.strip: flat, across its run)
		[[at.call(-8.725, 3.9, 0.65), at.call(-8.725, -4.0, 0.65)], 2.55 * ms],           # the race, the wall to the outer wall
		[[at.call(-7.45, -3.3, 0.65), at.call(-4.6, -3.3, 0.65)], 1.4 * ms],              # the tail, east to its lip
		[[at.call(-8.55, 10.3, 7.44), at.call(-8.55, 0.55, 7.44)], 0.72 * ms]]            # the flume
	for sh: Array in sheets:
		var mi := MeshInstance3D.new()
		mi.name = "MillWater"
		mi.mesh = UFWater.strip(sh[0], [sh[1], sh[1]])
		mi.material_override = wm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(mi)
	# the falls: the flume onto the wheel's near side (a short tongue), the tail's lip down to the river where it is water
	var lip: Vector3 = at.call(-4.6, -3.3, 0.65)
	var land := lip + Vector3(1.2, 0.0, 0.7)
	for k in 24:                                                     # east, and a little down the stream (below the weir), until the river's surface (at most 6 m)
		var q := lip + Vector3(0.6 + 0.25 * float(k), 0.0, 0.7)
		if RealmLand.in_water(q.x, q.z):
			land = Vector3(q.x, RealmLand.water_y_at(q.x, q.z), q.z)
			break
		land = Vector3(q.x, RealmLayout.ground(space, q.x, q.z), q.z)
	var spill: Array = []
	for t: float in [0.0, 0.2, 0.45, 0.72, 1.0]:
		spill.append(Vector3(lerpf(lip.x, land.x, t), lerpf(lip.y, land.y, t * t), lerpf(lip.z, land.z, t)))
	var tongue: Array = [at.call(-8.55, 0.5, 7.44), at.call(-8.55, 0.62, 7.3), at.call(-8.55, 0.85, 7.02)]
	for f: Array in [[spill, 1.4 * ms, "MillSpill"], [tongue, 0.6 * ms, "MillPour"]]:
		var fi := MeshInstance3D.new()
		fi.name = f[2]
		fi.mesh = UFWater.strip(f[0], [f[1], f[1], f[1], f[1], f[1]].slice(0, (f[0] as Array).size()))
		fi.material_override = LM.shader_mat("res://core/world/realm/landmarks/fall_sheet.gdshader", {"len": LM.ribbon_len(f[0]), "top_foam": 0.0, "foot_foam": 1.0, "speed": 3.5, "gain": 0.6})
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fi.extra_cull_margin = 2.0
		host.add_child(fi)
	var fm := PlaneMesh.new()
	fm.size = Vector2(2.4, 2.4) * ms
	LM.card(host, "MillSpillFoam", fm, LM.shader_mat("res://core/world/realm/landmarks/fall_foam.gdshader", {"impact": Vector2(-0.3, 0.0), "gain": 0.55}), land + Vector3(0.9 * ms, 0.03, 0.0), 90.0)
	var bm := PlaneMesh.new()
	bm.size = Vector2(1.7, 2.6) * ms
	LM.card(host, "MillBucketFoam", bm, LM.shader_mat("res://core/world/realm/landmarks/fall_foam.gdshader", {"impact": Vector2(0.0, -0.2), "gain": 0.45}), foot + Vector3(0.0, 0.03, 0.0), 80.0)
	# spray: drops thrown off the buckets as they lift out (toward -y, Godot +z) and the spill's splash on the river
	var up := ParticleProcessMaterial.new()
	up.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	up.emission_box_extents = Vector3(0.95, 0.15, 0.5) * ms
	up.direction = Vector3(0.0, 1.0, 0.7)
	up.spread = 24.0
	up.initial_velocity_min = 1.2
	up.initial_velocity_max = 3.4
	up.gravity = Vector3(0.0, -6.5, 0.0)
	up.scale_min = 0.4
	up.scale_max = 1.5
	up.color_ramp = LM.ramp(0.5, 0.4)
	var drop := LM.quad(Vector2(0.14, 0.14), Color(0.6, 0.78, 0.84, 1.0))
	LM.emit(host, "MillBucketSpray", foot + Vector3(0.0, 0.05, 0.0), 90, 1.1, up, drop, AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8)), 70.0)
	var mist := up.duplicate() as ParticleProcessMaterial
	mist.initial_velocity_min = 0.2
	mist.initial_velocity_max = 0.8
	mist.gravity = Vector3(0.0, 0.1, 0.3)
	mist.scale_min = 0.8
	mist.scale_max = 1.8
	mist.color_ramp = LM.ramp(0.8, 0.12)
	LM.emit(host, "MillMist", foot + Vector3(0.0, 0.3, 0.0), 24, 2.6, mist, LM.quad(Vector2(0.9, 0.9), Color(0.55, 0.72, 0.8, 1.0)), AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8)), 60.0)
	var sp := up.duplicate() as ParticleProcessMaterial
	sp.emission_box_extents = Vector3(0.4, 0.1, 0.9) * ms
	sp.direction = Vector3(1.0, 1.2, 0.0)
	LM.emit(host, "MillSpillSpray", land + Vector3(0.2, 0.05, 0.0), 50, 0.9, sp, drop, AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8)), 70.0)
	# the wheel's collider: a cylinder about its axle (Godot x), the rim and the buckets' width (the wheel has no body in the model)
	var body := StaticBody3D.new()
	body.name = "WheelBody"
	var src := root.find_children("*", "StaticBody3D", true, false)
	if not src.is_empty():
		body.collision_layer = (src[0] as StaticBody3D).collision_layer
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.37 * ms
	cyl.height = 1.68 * ms
	cs.shape = cyl
	body.add_child(cs)
	host.add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), at.call(-8.75, 0.0, 3.75))


static func _mill(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	# the scale pilot: the mill is `ms` times its size about a new origin `mo` (its wheel's water side where it was,
	# the house clear of the wider bridge); everything below is written in the old frame and carried over by `mp`
	var ms := Pilot.MILL if Pilot.on() else 1.0
	var mo := Pilot.MILL_AT if Pilot.on() else Pilot.MILL_OLD
	var y := _g(space, mo.x - 14.5 * ms, mo.y)
	var o_old := Vector3(-207.0, y, 58.0)
	var o_new := Vector3(mo.x, y, mo.y)
	var mp := func(v: Vector3) -> Vector3: return o_new + (v - o_old) * ms
	var root := Kit.place(host, "r37_mill.glb", Transform3D(Basis(Vector3.UP, 0.0), o_new), {"spin": "Wheel", "spin_rate": 0.7 / ms, "scale": Vector3.ONE * ms})
	if root:
		_mill_race(host, space, root, mp, y, ms)
		host.set_meta("walk", [false])
		FarDetail.register(root, FarDetail.hull(AABB(Vector3(-20.0, 0.0, -4.0), Vector3(12.0, 10.0, 8.0)), 0.5, Color(0.14, 0.12, 0.1)), Transform3D.IDENTITY, 110.0 * ms)
	# the weir itself stands at the water: its crest (model z 0.25) just over the reach's surface
	var wl := RealmLayout.river_level(78.5)          # (24 Nov, the spread: Weirford moved rigidly, -98 / +20.5: the weir with it)
	var wk := Vector3(1.0, 1.3, 1.2) if Pilot.on() else Vector3.ONE          # the weir keeps the river's width: taller posts, a deeper apron
	Kit.place(host, "r37_weir.glb", Transform3D(Basis(Vector3.UP, 0.0), Vector3(-305.0, wl - 0.15 - 0.25 * (wk.y - 1.0), 78.5)), {"scale": wk})
	# the mill's road side: two iron lanterns on wall brackets either side of the loft's hoist door, lit (way_lanterns.glb
	# WallLantern, Blender; they replace two flat glow panes that hung on the wall like stickers), each with its light
	var pf := Pilot.prop()
	for mx: float in [-221.5, -218.0]:
		var at: Vector3 = mp.call(Vector3(mx, y + 4.7, 61.95))
		var lan := W2.place(host, "way_lanterns.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pf), at), {"keep": "WallLantern", "name": "MillLantern_%d" % int(-mx), "lod": [60.0, 160.0]})
		if lan == null:
			continue
		var l := OmniLight3D.new()
		l.name = "MillLamp_%d" % int(-mx)
		l.light_color = Color(1.0, 0.6, 0.3)
		l.light_energy = 1.1
		l.omni_range = 7.0
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 0.0
		l.set_meta(&"light_class", "fill")
		l.set_meta(&"base", {"e": 1.1, "r": 7.0, "a": 1.0})
		host.add_child(l)
		l.global_position = at + Vector3(0.0, -0.58, 0.45) * pf
		LightPolicy.apply_fade(l)
		LightPolicy.apply_illumination(l)
		Interiors.Flicker.auto(l)                     # a flame behind glass
	# the loft's box, let down on the hoist and left by the door (the mill is solid: up in the loft nobody could reach it)
	var bx: Vector3 = mp.call(Vector3(-224.0, y, 61.95))
	_chest(host, "weirford_loft", Vector3(bx.x, _g(space, bx.x, bx.z), bx.z), 0.0)
	var lq: Vector3 = mp.call(Vector3(-220.3, y, 62.15)) + Vector3(0.0, 1.0, 0.0)          # on the wall by the door
	_lore(host, "r37w_mill", lq, lq)


static func _town(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37001
	var ats := {}
	var sc := {}                        # id -> the building's scale about its foot (1, or the scale pilot's)
	var fl := {}                        # id -> its floor over its foot where the slab is the floor (the pilot), else 0
	for id: String in BLD:
		if id == "mill_house":
			continue
		ats[id] = _building(host, space, id)
		sc[id] = float(bld(id).get("s", 1.0))
		fl[id] = 0.66 * float(sc[id]) if float(sc[id]) > 1.01 else 0.0
	var pk := Pilot.on()
	# the inn's sign and the smithy's anvil are in the people's routines; here the dressing
	var k := _kit()
	var inn: Vector3 = ats.inn
	var pm := PropModels.new()
	var si: float = sc.inn
	var pf := Pilot.prop()
	load("res://core/world/realm/inn_sign.gd").hang(host, Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * pf), inn + Vector3(-2.7, 3.3, 4.52) * si))       # the Grey Heron's sign, on a bracket off the wall
	_clutter(k, pm, "inn", inn + Vector3(0.0, fl.inn, 0.0), rng, 6)
	var sm: Vector3 = ats.smithy
	var ss: float = sc.smithy
	var an := sm + Vector3(0.6 * ss, fl.smithy, -1.2 * ss)                # the anvil's foot, on the floor
	# the forge's: under the hood the stack comes down into (weirford_houses.py open_fittings(); 1 Dec: it stood 3 m from it)
	var sd := bld("smithy")
	var cz := chimney(sd)
	var fg := sm + Basis(Vector3.UP, float(sd.yaw)) * Vector3(cz.x * ss, 0.0, cz.z * ss) + Vector3(0.0, fl.smithy, 0.0)
	# the smithy: an anvil on its stump and the forge's hearth (works_smithy.glb); they block to their tops
	pm.add("works_smithy.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pf), an), "Anvil")
	k.collider(an + Vector3(0, 0.22, 0) * pf, Vector3(0.9, 1.16, 0.45) * pf)
	pm.add("works_smithy.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pf), fg), "Hearth")
	k.collider(fg + Vector3(0, 0.17, 0) * pf, Vector3(1.4, 1.66, 1.1) * pf)
	k.at(fg, pf, false)
	k.box("coals", fg + Vector3(0, 0.955, 0), Vector3(0.8, 0.04, 0.6), Basis.IDENTITY, false, 1.0)   # coals
	_clutter(k, pm, "smithy", sm + Vector3(0.0, fl.smithy, 0.0), rng, 4)
	var st: Vector3 = ats.stables
	var sst: float = sc.stables
	k.at(st, sst)
	var stb := Basis(Vector3.UP, float(bld("stables").yaw))
	var sfl: float = float(fl.stables) / sst                 # the floor, in the building's own measure
	# the stall partitions, on the floor: three boards between a post at the wall and one at the stall's mouth
	for i in 3:
		var px := -3.6 + 3.6 * float(i)
		k.collider(st + stb * (Vector3(px, sfl + 0.8, -1.25) * sst), Vector3(0.18, 1.6, 3.8) * sst, stb)
		for bh: float in [0.35, 0.82, 1.29]:
			k.box("wood", st + stb * Vector3(px, sfl + bh, -1.25), Vector3(0.09, 0.4, 3.74), stb, false, 0.75)
		for pz: float in [-3.05, 0.62]:
			k.box("wood", st + stb * Vector3(px, sfl + 0.9, pz), Vector3(0.2, 1.8, 0.2), stb, false, 0.65)
	# hay in the end stall's mouth, out of the way in: two bales and one across them
	for hb: Array in [[Vector3(4.95, sfl, 2.55), 0.05], [Vector3(4.95, sfl, 1.9), -0.04], [Vector3(4.9, sfl + 0.68 * pf / sst, 2.25), 0.25]]:
		var hp := st + stb * ((hb[0] as Vector3) * sst)
		var hr := stb * Basis(Vector3.UP, float(hb[1]))
		pm.add("site_hay_a.glb", Transform3D(hr.scaled(Vector3.ONE * pf), hp))
		k.collider(hp + Vector3.UP * (0.34 * pf), Vector3(1.0, 0.68, 0.62) * pf, hr)
	# the square: a covered well, a stall, benches, a notice post (the scale pilot's square is wider: Pilot.xz)
	var sq := Vector3(-294.0, _g(space, -290.0, 94.5), 94.5)        # (24 Nov, the spread: Weirford's square, rigid with the town)
	var wq := Pilot.xz(Vector2(-289.0, 98.5))
	var well := Vector3(wq.x, _g(space, wq.x, wq.y), wq.y)
	pm.add("works_well.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pf), well))      # a curb of dressed stones, a windlass and bucket under a boarded roof
	for i in 8:
		var a := TAU * float(i) / 8.0
		k.collider(well + Vector3(cos(a) * 0.9, 0.5, sin(a) * 0.9) * pf, Vector3(0.7, 1.0, 0.45) * pf, Basis(Vector3.UP, -a))
	var tq := Pilot.STALL if pf > 1.01 else Vector2(-282.0, 93.0)
	var stall := Vector3(tq.x, _g(space, tq.x, tq.y), tq.y)
	k.at(stall, pf, false)
	k.box("wood", stall + Vector3(0, 0.55, 0), Vector3(2.6, 1.1, 0.9), Basis.IDENTITY, true, 0.8)
	for sx: float in [-1.0, 1.0]:
		k.box("wood", stall + Vector3(sx * 1.4, 1.2, -0.5), Vector3(0.12, 2.4, 0.12), Basis.IDENTITY, false, 0.7)
	k.box("plaster", stall + Vector3(0, 2.5, -0.1), Vector3(3.1, 0.07, 1.6), Basis(Vector3.RIGHT, -0.18), false, 0.75)
	Shelter.bodies(host, [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pf), stall)], [[Vector3(0, 2.5, -0.1), Vector3(3.1, 0.07, 1.6), -0.18]], "StallAwning")   # (the rain's shelter finds it)
	var bq := Pilot.xz(Vector2(sq.x - 3.0, sq.z + 2.4))
	var bench := Vector3(bq.x, sq.y if not Pilot.on() else _g(space, bq.x, bq.y), bq.y)
	for sx: float in [-1.0, 1.0]:                   # two of the square's benches end to end (the collider is the long plank it was)
		pm.add("bench.glb", Transform3D(Basis(Vector3.UP, 0.04 * sx).scaled(Vector3(1.08, 1.3, 1.25) * pf), bench + Vector3(sx * 0.86 * pf, 0.0, 0.0)))
	k.collider(bench + Vector3(0, 0.62, 0) * pf, Vector3(3.4, 0.1, 0.5) * pf)
	# iron lanterns on the bridge's ends and in the square (cold glass in a cage: the wanderer lights them, lamps/lamp_places.gd)
	for lp: Vector3 in lanterns():
		_lantern(pm, Vector3(lp.x, _g(space, lp.x, lp.y), lp.y), lp.z)
	k.at(Vector3.ZERO, 1.0)
	k.commit(host, "TownDressing")
	for mi in pm.commit(host, "TownProps"):
		mi.visibility_range_end = 130.0
		mi.visibility_range_end_margin = 12.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var l_inn := inn + Vector3(-5.5 * si, 1.1, 5.3 * si)
	_lore(host, "r37w_inn", l_inn, l_inn)
	var nq := Pilot.xz(Vector2(sq.x - 5.5, sq.z - 5.0))
	var tof := (Pilot.xz(Vector2(-291.0, 91.5)) - nq).normalized()                 # its papers to the square's fire
	var nb0 := EastKit.notice(host, Vector3(nq.x, sq.y if not Pilot.on() else _g(space, nq.x, nq.y), nq.y), atan2(tof.x, tof.y))
	_lore(host, "r37w_notice", nb0[0], nb0[1])
	var l_sm := sm + Basis(Vector3.UP, float(sd.yaw)) * Vector3(-3.4 * ss, 1.1, 3.4 * ss)       # by the forge's open front
	_lore(host, "r37w_smith", l_sm, l_sm)
	host.set_meta("route", [inn + Vector3(0.0, 0.42, 5.0 * si + (1.2 if Pilot.on() else 0.0))])
	host.set_meta("walk", [true])
	host.set_meta("approach", Vector3(inn.x, _g(space, inn.x, inn.z + 8.0 * si), inn.z + 8.0 * si))     # the street in front of the inn


# --- the Sorrow's Banks ---------------------------------------------------------------------------------

static func _shrine(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var at := Vector3(Hier.SHRINE_C.x, _g(space, Hier.SHRINE_C.x, Hier.SHRINE_C.y), Hier.SHRINE_C.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37002
	var k := _kit()
	# a roofless little shrine on a plinth in the shallows: four piers, a broken arch, a stone altar, a leaning saint
	var wl := RealmLayout.river_level(at.z)           # (the spread: the reach's level where the shrine now stands)
	var top := wl + 0.35                                  # the plinth stands just over the reach's surface
	var base := Vector3(at.x, top, at.z)
	# modelled (ruin_drowned.glb): a battered plinth paved with great flags, piers of drums, the back arch whole and
	# the front one a stub, the altar with the Open Door cut in it, the saint headless. The colliders are the old boxes
	# (the altar's and the lintel's as they were; nothing new blocks or carries).
	var pm := PropModels.new()
	pm.add(DROWNED, Transform3D(Basis.IDENTITY, base), "Plinth")
	k.collider(Vector3(at.x, (at.y + top) * 0.5 - 0.1, at.z), Vector3(6.6, top - at.y + 0.2, 6.6))
	var pi := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var pyaw := rng.randf_range(-0.05, 0.05)
			pm.add(DROWNED, Transform3D(Basis(Vector3.UP, pyaw + PI * 0.5 * float(pi)), base + Vector3(sx * 2.6, 0.0, sz * 2.6)), "PierB" if pi == 3 else "PierA")
			k.collider(base + Vector3(sx * 2.6, 1.9, sz * 2.6), Vector3(0.8, 3.4, 0.8), Basis(Vector3.UP, pyaw))
			pi += 1
	pm.add(DROWNED, Transform3D(Basis.IDENTITY, base + Vector3(0, 0, -2.6)), "Arch")          # the arch over the back; the front's gone but its springing
	k.collider(base + Vector3(0, 3.6, -2.6), Vector3(5.4, 0.7, 0.8))
	pm.add(DROWNED, Transform3D(Basis.IDENTITY, base + Vector3(0, 0, 2.6)), "ArchStub")
	k.collider(base + Vector3(-1.6, 3.6, 2.6), Vector3(1.9, 0.7, 0.8))
	pm.add(DROWNED, Transform3D(Basis.IDENTITY, base + Vector3(0, 0, -1.4)), "Altar")
	k.collider(base + Vector3(0, 0.9, -1.4), Vector3(2.0, 0.9, 1.0))
	pm.add(DROWNED, Transform3D(Basis(Vector3.RIGHT, 0.2), base + Vector3(0.0, 1.33, -1.5)), "Saint")      # toppled forward, the head on the paving
	k.collider(base + Vector3(0.0, 1.9, -1.4), Vector3(0.7, 1.2, 0.5), Basis(Vector3.RIGHT, 0.2))
	pm.add(DROWNED, Transform3D(Basis(Vector3.UP, 0.9), base + Vector3(0.7, 0.0, 0.5)), "SaintHead")
	var fallen := ["BlockB", "BlockD", "BlockC", "Cap", "BlockB"]
	for i in 5:
		var s := rng.randf_range(0.5, 1.0)
		var q := base + Vector3(rng.randf_range(-4.5, 4.5), 0.0, rng.randf_range(-4.5, 4.5))
		if absf(q.x - at.x) > 3.25 or absf(q.z - at.z) > 3.25:
			q.y = _g(space, q.x, q.z)                   # off the plinth: on the river's bed, not in the air over it
		var fxf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * (s / 0.7)), q)
		pm.add("ruin_shrine.glb", fxf, fallen[i])
		PropModels.collide(k, "ruin_shrine.glb", fxf, fallen[i])       # (they had none: the wanderer walked through them)
	var sb := Node3D.new()
	sb.name = "Shrine"
	host.add_child(sb)
	k.commit(sb, "ShrineBody")
	pm.commit(sb, "Drowned", true, true)
	FarDetail.register(sb, FarDetail.hull(AABB(Vector3(at.x - 3.6, top - 0.5, at.z - 3.6), Vector3(7.2, 5.0, 7.2)), 0.0, Color(0.16, 0.15, 0.14)), Transform3D.IDENTITY, 110.0)
	var kf := _kit()                     # their own kit: the shrine's, committed a second time here, drew and collided twice
	# fords: pairs of marker posts with a rope hook, one at the water's edge on either bank (by weir_track's fire, and at two more reaches).
	# The edges are found from the river as it runs: set by hand, the pairs stood on dry hillsides once it was re-routed
	for fz: float in [-115.5, -49.5, 13.5]:
		var mid := -320.0
		for ix in 81:                                       # the river's middle at this z
			var x := -345.0 + float(ix)
			mid = x if RealmLayout.river_near(x, fz).x < RealmLayout.river_near(mid, fz).x else mid
		for sx: float in [-1.0, 1.0]:
			var gx := mid + sx * 3.0
			while absf(gx - mid) < 18.0 and _g(space, gx, fz) < RealmLayout.river_level(fz) - 0.15:
				gx += sx * 0.5
			var gy := _g(space, gx, fz)
			kf.box("wood", Vector3(gx, gy + 1.1, fz), Vector3(0.16, 2.4, 0.16), Basis.IDENTITY, false, 0.7)
			kf.box("iron", Vector3(gx, gy + 2.2, fz), Vector3(0.3, 0.05, 0.05), Basis.IDENTITY, false, 0.7)
	kf.commit(host, "FordPosts")
	_chest(host, "sorrow_shrine", base + Vector3(1.6, 0.0, 0.4), 0.0)                 # on the plinth's paving, beside the altar
	_lore(host, "r37w_shrine", base + Vector3(-2.2, 1.2, 3.4), base + Vector3(-2.2, 1.2, 3.4))
	host.set_meta("wet", true)
	host.set_meta("plinth_y", top)
	host.set_meta("approach", Vector3(-306.0, _g(space, -306.0, -73.5), -73.5))


# --- the Siege Lines --------------------------------------------------------------------------------------

static func _siege_line(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37003
	var hc := Hier.HEAD_C
	var line := Node3D.new()
	line.name = "Palisade"
	host.add_child(line)
	# the north gate stands in the inner ring's breach; the palisade runs along the bank's crest on either side
	var gate_at := Vector2(hc.x, hc.y - RING_R)
	var gy := _g(space, gate_at.x, gate_at.y)
	Kit.place(line, "r37_palisade.glb", Transform3D(Basis(Vector3.UP, 0.0), Vector3(gate_at.x, gy, gate_at.y)), {"pick": "PalGate", "shift": Vector3(26.0, 0.0, 0.0)})
	var variants := ["PalA", "PalA", "PalB", "PalA", "PalC", "PalB", "PalA", "PalA"]
	var shifts := {"PalA": 0.0, "PalB": 8.0, "PalC": 16.0}
	for pn: Array in _panels():
		var at: Vector2 = pn[0]
		var ar: float = pn[1]
		var along := Vector2(-sin(ar), cos(ar)) * PANEL * 0.5
		# on the ground at its middle, never so high over its lower end that the logs (set 1.5 m deep) hang clear there
		var y := minf(_g(space, at.x, at.y), minf(_g(space, at.x + along.x, at.y + along.y), _g(space, at.x - along.x, at.y - along.y)) + 1.2)
		var v: String = variants[int(pn[2]) % variants.size()]
		var yaw := atan2(-cos(ar), -sin(ar)) + rng.randf_range(-0.04, 0.04)
		Kit.place(line, "r37_palisade.glb", Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, y - 0.05, at.y)), {"pick": v, "shift": Vector3(float(shifts[v]), 0.0, 0.0), "range_end": 260.0})
	# the order of the day on a board beside the gate, and the stakes before it, off the ways, the board and where Captain Varr stands
	var board := gate_at + Vector2(-5.2, -1.7)
	var nb1 := EastKit.notice(host, Vector3(board.x, _g(space, board.x, board.y), board.y), 2.7)
	_lore(host, "r37w_siege_line", nb1[0], nb1[1])
	var k := _kit()
	for j in 14:
		var p := Vector2.INF
		for _try in 8:
			p = Vector2(gate_at.x + rng.randf_range(-14.0, 14.0), gate_at.y - rng.randf_range(3.0, 11.0))
			if RealmLayout.path_dist(p) >= 1.0 and p.distance_to(board) > 2.2 and CAPTAIN_SPOTS.all(func(c: Vector2) -> bool: return p.distance_to(c) > 1.6) and Geometry2D.get_closest_point_to_segment(p, GATE_WAY[0], GATE_WAY[1]).distance_to(p) > 2.4:
				break
			p = Vector2.INF
		if p == Vector2.INF:
			continue
		var pg := _g(space, p.x, p.y)
		k.box("wood", Vector3(p.x, pg + 0.42, p.y), Vector3(0.14, 1.4, 0.14), Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.3, 0.6)), false, 0.7)
	k.commit(host, "Stakes")


static func _trebs(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	for i in TREBS.size():
		var at: Vector2 = TREBS[i]
		var tr := Kit.place(host, "r37_trebuchet.glb", Transform3D(Basis(Vector3.UP, _treb_yaw(i)), Vector3(at.x, float(_pads.get(i, _g(space, at.x, at.y))) + 0.05, at.y)),
			{"pick": "TrebB" if i == FALLEN else "TrebA", "shift": Vector3(30.0 if i == FALLEN else 0.0, 0.0, 0.0)})
		if tr:
			FarDetail.register(tr, FarDetail.hull(AABB(Vector3(-12.0, 0.0, -4.0), Vector3(19.0, 12.0, 8.0)), 0.3, Color(0.14, 0.12, 0.1)), Transform3D.IDENTITY, 110.0)
	# the engine-master's tally on a board between the first two, by the way in from the gate
	# (3 m clear of the gate's west lantern, lamp_places.gd sg_gate_w: at 2 m the lantern was left out, and Wren's Gran's task asks for it lit)
	var lp: Vector2 = TREBS[0] + Vector2(6.0, -6.5)
	var nb2 := EastKit.notice(host, Vector3(lp.x, _g(space, lp.x, lp.y), lp.y), PI * 0.5)
	_lore(host, "r37w_trebs", nb2[0], nb2[1])


static func _tower(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var at := Vector3(TOWER_AT.x, float(_pads.get("tower", _g(space, TOWER_AT.x, TOWER_AT.y))) - 0.1, TOWER_AT.y)
	# the open face (model -Z) looks along the ramp, toward the skull's brow
	var to := (Hier.HEAD_C + Vector2(-6.0, -4.0)) - TOWER_AT
	var face := to.normalized()
	var yaw := atan2(-face.x, -face.y)
	var fb := Basis(Vector3.UP, yaw)
	var tw := Kit.place(host, "r37_siege_tower.glb", Transform3D(fb, at))
	if tw:
		FarDetail.register(tw, FarDetail.hull(AABB(Vector3(-3.4, 0.0, -3.4), Vector3(6.8, 16.0, 6.8)), 0.1, Color(0.14, 0.12, 0.1)), Transform3D.IDENTITY, 120.0)
	# the drawbridge's foot (15 m out along the face, 0.2 up) is the lowest ground's height plus 0.2 and the ground may fall
	# away beyond the pad: a few low timber steps carry it down to the ground it meets, so the ramp can be walked onto
	var out := Vector3(face.x, 0.0, face.y)
	var foot := at + out * 15.0 + Vector3(0.0, 0.2, 0.0)
	var sk := _kit()
	var prev := foot.y
	var sb := Basis(Vector3.UP, atan2(-face.y, face.x))        # local x along the ramp
	for j in 7:
		var sp := foot + out * (0.5 + 0.55 * float(j))
		var gi := _g(space, sp.x, sp.z)
		var top := prev - 0.2
		if top <= gi + 0.12:
			break
		sk.box("wood", Vector3(sp.x, (top + gi - 0.4) * 0.5, sp.z), Vector3(0.55, top - gi + 0.4, 4.4), sb, true, 0.8)
		prev = top
	sk.commit(host, "TowerFootSteps")
	# its top: the platform (z 14.4 in the model) is 14.4 m over the wheels' foot
	_chest(host, "siege_tower_top", at + Vector3(0.0, 14.6, 0.0), yaw)
	host.set_meta("route", [at + out * 13.0 + Vector3(0.0, 1.25, 0.0), at + out * 1.2 + Vector3(0.0, 14.35, 0.0)])
	host.set_meta("walk", [true, true])
	host.set_meta("approach", at + out * 13.0)
	_lore(host, "r37w_tower", at + fb * Vector3(-3.4, 1.0, -6.0), at + fb * Vector3(-3.4, 1.0, -6.0))
