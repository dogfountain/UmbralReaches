extends RefCounted
## The towns' life left lying about (reach_towns.gd calls dress() after the buildings): the yards' clutter from the
## props kit (art/models/props through site_props.gd: barrels, crates, sacks, firewood, benches, troughs, handcarts,
## a market stall), the few warm lights a town is allowed (each one a reason: a hearth, the lantern on the lamp
## tower), and the writings (lore_db.gd, the `# --- the towns ---` block; reach_towns_texts.gd). Positions are world
## xz (reach_towns_plan.gd's ground). No class_name: preload by path.

const Breakables := preload("res://core/world/reactive/breakables.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Shelter := preload("res://core/weather/shelter.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const P := preload("res://core/world/realm/realm_pois.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const PropModels := preload("res://core/world/realm/prop_models.gd")
const SecretsKit := preload("res://core/life/secrets/kit.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")

## Trodden ground (no grass, no flowers): [x, z, radius] — the yards, the green, the landing's bank, the doors.
const TRODDEN := [
	Vector3(-474.0, 434.5, 5.5), Vector3(-471.0, 422.5, 3.5), Vector3(-471.5, 408.5, 3.5), Vector3(-471.0, 391.9, 3.5),
	Vector3(-480.0, 413.5, 4.0), Vector3(-470.0, 439.5, 3.0), Vector3(-480.0, 439.5, 3.0), Vector3(-483.8, 444.5, 3.5),
	Vector3(-219.0, 423.5, 6.0), Vector3(-249.0, 424.0, 6.0), Vector3(-243.0, 432.5, 4.5), Vector3(-211.0, 426.5, 4.0),
	Vector3(-203.0, 442.5, 3.5), Vector3(-261.0, 425.5, 4.0), Vector3(-263.0, 450.5, 5.0),
	Vector3(477.25, 66.25, 7.0), Vector3(485.25, 63.25, 6.0), Vector3(494.25, 63.25, 5.0), Vector3(469.25, 75.25, 6.0),
	Vector3(485.25, 75.25, 6.0), Vector3(501.25, 74.25, 6.0), Vector3(507.25, 63.25, 4.0), Vector3(470.25, 80.25, 5.0),
	Vector3(497.25, 80.25, 4.5), Vector3(463.25, 55.25, 3.5), Vector3(484.25, 83.25, 4.0), Vector3(459.25, 80.75, 5.0),
	Vector3(481.25, 69.25, 10.0), Vector3(471.25, 71.25, 8.0), Vector3(493.25, 69.25, 8.0), Vector3(505.25, 73.25, 7.0),
	Vector3(463.25, 79.25, 6.0), Vector3(475.25, 81.25, 6.0), Vector3(509.25, 67.25, 4.0),
	Vector3(-251.0, 427.5, 7.0), Vector3(-233.0, 425.5, 6.0), Vector3(-217.0, 421.5, 7.0),
]

## [town, prop file, x, z, yaw]
const CLUTTER := [
	# (30 Nov sweep: four pieces stood in a building's collision: a barrel in the barn porch's wall and one on a barn
	# buttress, firewood on the east cottage's woodshed roof, a barrel in the stable's trough; each moved clear)
	# Reedholm: on the bank by the landing and the smokehouse (the decks carry their own baskets and nets)
	["reedholm", "barrel", -485.0, 452.7, 0.3], ["reedholm", "barrel", -484.1, 452.2, 1.2], ["reedholm", "crate", -483.9, 453.3, 0.4],
	["reedholm", "firewood", -485.8, 406.2, 0.0], ["reedholm", "firewood", -480.8, 409.9, 1.57], ["reedholm", "sack", -481.4, 416.9, 0.2],
	["reedholm", "bench", -474.6, 441.2, 3.0], ["reedholm", "crate", -484.0, 399.1, 0.9], ["reedholm", "barrel", -482.4, 398.3, 0.1],
	# Fallowmere: by the barn's porch and the farmhouse door, on the green
	["fallowmere", "barrel", -256.0, 421.9, 0.0], ["fallowmere", "barrel", -255.7, 423.2, 0.8], ["fallowmere", "sack", -245.0, 422.9, 0.4],
	["fallowmere", "sack", -244.0, 423.7, 1.9], ["fallowmere", "crate", -246.2, 423.8, 0.2], ["fallowmere", "handcart", -238.6, 421.6, -0.3],
	["fallowmere", "bench", -216.2, 419.3, 0.4], ["fallowmere", "firewood", -251.0, 449.9, 0.0], ["fallowmere", "trough", -256.0, 450.1, 1.57],
	["fallowmere", "barrel", -239.0, 433.9, 0.2], ["fallowmere", "bench", -206.0, 422.9, 0.0], ["fallowmere", "firewood", -200.9, 416.4, 1.57],
	# the barn's foot: a woodstack against its west end, sacks and crates at the east, a cart left by the winnowing door
	["fallowmere", "firewood", -266.4, 415.1, 1.57], ["fallowmere", "firewood", -266.4, 410.5, 1.57], ["fallowmere", "sack", -235.8, 416.9, 0.7],
	["fallowmere", "sack", -235.4, 418.1, 2.1], ["fallowmere", "crate", -235.6, 414.3, 0.3], ["fallowmere", "crate", -235.0, 413.1, 1.1],
	["fallowmere", "handcart", -245.0, 404.3, 1.4], ["fallowmere", "barrel", -258.0, 405.9, 0.5], ["fallowmere", "trough", -263.6, 422.1, 0.0],
	# Reedholm's bank: creels and sacks by the walks' steps, a woodpile by the hall's walk
	["reedholm", "sack", -474.0, 406.1, 0.4], ["reedholm", "barrel", -473.4, 411.1, 0.2], ["reedholm", "crate", -477.6, 422.9, 1.0], ["reedholm", "crate", -461.0, 413.2, 0.1],
	["reedholm", "firewood", -480.8, 397.7, 0.0],
	# Lastlight: the yard, the inn's front, the stable's mouth, the store's door
	["lastlight", "barrel", 481.85, 59.85, 0.2], ["lastlight", "barrel", 480.85, 60.85, 1.1], ["lastlight", "crate", 496.25, 60.65, 0.4],
	["lastlight", "crate", 497.45, 61.45, 1.2], ["lastlight", "bench", 477.0, 62.0, 0.16], ["lastlight", "bench", 478.8, 72.0, 3.05],
	["lastlight", "trough", 486.45, 71.65, 0.0], ["lastlight", "sack", 462.6, 53.0, 0.3], ["lastlight", "sack", 462.5, 53.9, 1.4],
	["lastlight", "crate", 458.65, 59.85, 0.0], ["lastlight", "handcart", 489.25, 81.85, 2.6], ["lastlight", "firewood", 503.65, 81.85, 0.0],
	["lastlight", "barrel", 457.9, 84.7, 0.1], ["lastlight", "barrel", 480.2, 83.0, 0.9],
]

## A market stall where a town sells: [town, glb, x, z, yaw]
const STALLS := [["reedholm", "market_stall_a", -469.4, 440.7, -2.4]]

## [town, x, y over the ground, z, colour, energy, range]: a hearth through a door, the lamp tower's lantern
const LIGHTS := [
	["reedholm", -464.2, 2.6, 406.3, Color(1.0, 0.6, 0.28), 0.6, 7.0],
	["fallowmere", -247.2, 1.8, 435.1, Color(1.0, 0.6, 0.28), 0.6, 7.0],
	["lastlight", 487.25, 2.2, 60.85, Color(1.0, 0.62, 0.3), 0.75, 8.0],
	["lastlight", 506.25, 23.4, 55.25, Color(1.0, 0.72, 0.42), 1.5, 26.0],
	["lastlight", 509.85, 3.2, 74.05, Color(1.0, 0.62, 0.3), 0.7, 10.0],       # the watch's lanterns in the shut gate's court
	["reedholm", -461.6, 2.6, 423.5, Color(1.0, 0.6, 0.28), 0.5, 6.0],      # hearths through the doors of the houses
	["reedholm", -459.0, 2.6, 394.9, Color(1.0, 0.6, 0.28), 0.5, 6.0],
	["reedholm", -482.6, 2.6, 426.9, Color(1.0, 0.6, 0.28), 0.5, 6.0],
	["fallowmere", -251.0, 2.6, 419.9, Color(1.0, 0.64, 0.32), 0.55, 7.0],   # the Reeve's lantern in the barn's porch
	# (map audit: the farmhouse's hearth and the inn's taproom, glowing through their doors and windows: towns people live in)
	["fallowmere", -241.2, 1.8, 433.9, Color(1.0, 0.6, 0.28), 0.6, 7.0],
	["lastlight", 481.25, 2.4, 51.25, Color(1.0, 0.6, 0.28), 0.7, 8.0],
]

## [town, lore id, x, y over the ground, z] or [town, lore id, "@piece", local Vector3 in that piece's frame]
const WRITINGS := [
	["reedholm", "town_rh_board", "@RH_Landing", Vector3(-3.4, 1.4, 3.3)],
	["reedholm", "town_rh_lampbook", -461.0, 2.0, 413.2],      # on the crate by the hall's wall
	["reedholm", "town_rh_grave", -491.4, 0.6, 419.5],
	["fallowmere", "town_fm_tithe", -248.6, 1.6, 422.9],
	["fallowmere", "town_fm_strips", -219.0, 0.6, 465.5],
	["fallowmere", "town_fm_almanac", -241.2, 1.0, 433.9],
	["lastlight", "town_ll_plaque", 511.45, 1.4, 72.45],
	["lastlight", "town_ll_book", 485.65, 1.2, 61.05],
	["lastlight", "town_ll_orders", 494.25, 1.4, 82.05],
	["reedholm", "town_rh_heron", -483.7, 1.2, 440.4],
	["fallowmere", "town_fm_dovecote", -228.4, 1.2, 449.1],
	["lastlight", "town_ll_shrine", "@LL_Shrine", Vector3(0.0, 1.3, 0.9)],
	["lastlight", "town_ll_bridles", "@LL_Stable", Vector3(-2.0, 1.6, -2.6)],
]


static func dress(hosts: Dictionary, _shapes: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	var pk := Pilot.prop()
	var by := {}                       # town -> {file -> [Transform3D]}
	for r: Array in CLUTTER:
		var q := Vector2(float(r[2]), float(r[3]))
		if RealmLayout.path_dist(q) < 1.4:
			PlacementLog.skip("town clutter", "%s_%s_%d_%d" % [r[0], r[1], roundi(q.x), roundi(q.y)], Vector3(q.x, 0.0, q.y), "on a way")
			continue
		var y := _top(space, q)
		var t := Transform3D(Basis(Vector3.UP, float(r[4])).scaled(Vector3.ONE * pk), Vector3(q.x, y, q.y))
		((by.get_or_add(String(r[0]), {}) as Dictionary).get_or_add(String(r[1]), []) as Array).append(t)
	for town: String in by:
		var host: Node3D = hosts[town]
		for file: String in by[town]:
			var xfs: Array = by[town][file]
			var parts := SiteProps.parts(file)
			var solids := PropSolids.add_file(host, file, parts, xfs, "Solid_" + file)
			for part: Dictionary in parts:
				var mmi := OssKit.multimesh(part.mesh, xfs, part.mat, true)
				mmi.name = "Yard_" + file
				mmi.visibility_range_end = 120.0
				mmi.visibility_range_end_margin = 14.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				# the ground settles after the yards are laid: FinalSeat puts each piece, and its solid with it, back on the turf
				mmi.add_to_group(&"final_seat")
				Breakables.draws(solids, file, mmi)
				if solids != null and part == parts[0]:
					mmi.set_meta(&"solids", solids)
				host.add_child(mmi)
	for town2: String in hosts:
		var pm := PropModels.new()
		pm.big = true
		var any := false
		for s: Array in STALLS:
			if String(s[0]) != town2:
				continue
			var q2 := Vector2(float(s[2]), float(s[3]))
			var sxf := Transform3D(Basis(Vector3.UP, float(s[4])).scaled(Vector3.ONE * pk), Vector3(q2.x, _top(space, q2), q2.y))
			pm.add(String(s[1]) + ".glb", sxf)
			Shelter.stall_bodies(hosts[town2], [sxf])                         # (it had no body at all: its counter, back and awning, 1 Dec)
			any = true
		if any:
			pm.commit(hosts[town2], "Stall", true, true)
	SecretsKit.clear_flora(null, TRODDEN)
	for l: Array in LIGHTS:
		var q3 := Vector2(float(l[1]), float(l[3]))
		P._light(hosts[String(l[0])], Vector3(q3.x, RealmLayout.ground(space, q3.x, q3.y) + float(l[2]), q3.y), l[4], float(l[5]), float(l[6]))
	var Towns: Variant = load("res://core/world/realm/reach_towns.gd")
	for w: Array in WRITINGS:
		if w[2] is String:
			var at: Vector3 = Towns.local(String(w[0]), String(w[2]).trim_prefix("@"), w[3])
			if at != Vector3.INF:
				P._lore(hosts[String(w[0])], String(w[1]), at)
			continue
		var q4 := Vector2(float(w[2]), float(w[4]))
		P._lore(hosts[String(w[0])], String(w[1]), Vector3(q4.x, _top(space, q4) + float(w[3]) - 1.0, q4.y))


## The top surface under a point (a deck, a step, the ground).
static func _top(space: PhysicsDirectSpaceState3D, q: Vector2) -> float:
	var gy := RealmLayout.ground(space, q.x, q.y)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, gy + 4.0, q.y), Vector3(q.x, gy - 0.5, q.y), Layers.WORLD))
	return (hit.position as Vector3).y if hit else gy
