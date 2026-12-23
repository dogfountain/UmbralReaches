extends RefCounted
## WHERE EACH SETTLEMENT KEEPS ITS PLACES (docs/world_aaa/settlements.md): the activity spots of a settlement, found from
## the settlement's OWN anchors at run time, never as world points (the towns moved in the 1.5x spread):
##   Hearthward   its walking nodes as walked (village_cast.gd nodes(): they moved with the houses when those grew)
##   a reach town the town's centre (reach_towns_plan.gd TOWNS / the world_poi host's `centre`) and the pieces within
##                its reach (reach_towns_plan.gd PIECES), each read in its own frame (position + yaw + footprint)
## A site dictionary:
##   id        "h" (Hearthward) or the town id          c        centre (Vector2)        r   reach (m)
##   doors     Array[Array]     [the step before a house's door, the house's middle] (the stage finds the sill between them, and keeps
##                              that: a person goes in there to sleep)
##   houses    Array[Dictionary]  {key, kind, at (Vector2), yaw, chimneys (local Vector3s), glow (local Vector3), size}
##   mid       Vector2          open, dry ground its people's places are looked for from (absent: c)
##   inn       Vector2          the inn's door (Vector2.INF: none)       fire  Vector2 (INF: found later, from the registry)
##   well, shrine  Vector2      where a person stands at them (INF: none); well_c, shrine_c the thing itself
##   seat_r    float            the ring of logs round the fire;   romp_c  where the children play (the stage looks for open ground from it)
##   stalls    Array[Vector2]   {where a trader stands, behind its counter} with `stall_face` yaws
##   hauls     Array[Array]     [from, to] pairs a porter shuttles between
##   pens      Array[Dictionary]  {c, r, kinds} a pen animals live in (`fenced`: the town's own hurdles stand round it; else the stage
##                              finds it open ground near c, off the walks, and fences it)
##   strolls   Array[Vector2]   places a stroller visits in turn
##   guards    Array[Vector2]   a post of the watch;   lane  Array[Vector2]  a lane the cart rolls along (and back)
## Static; built once when the folk stage is ready. No class_name: preload by path.

const Plan := preload("res://core/world/realm/reach_towns_plan.gd")
const Cast := preload("res://core/life/village/village_cast.gd")
const WestCast := preload("res://core/life/village/village_cast_west_marches.gd")
const Walks := preload("res://core/life/village/village_reach_towns.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")

const REACH := 80.0                  ## a piece belongs to a town if within this of its centre

## The houses, and where each one's smoke rises: the tops of its stacks in the model's own frame, read off reach_towns.glb
## (Reedholm's thatch has no stack: it seeps from the ridge; the store has no hearth).
const HOUSES := {
	"RH_Hall": [Vector3(1.3, 11.0, -1.2)], "RH_House": [Vector3(1.8, 9.8, -1.0)], "RH_HouseB": [Vector3(1.6, 9.4, -0.9)], "RH_HouseLong": [Vector3(1.8, 9.8, -0.4)],
	"RH_Smokehouse": [Vector3(0.0, 9.4, 0.0)],
	"FM_Farmhouse": [Vector3(8.35, 11.9, -0.3)], "FM_Cottage": [Vector3(-4.45, 10.3, -0.15)],
	"LL_Inn": [Vector3(-8.5, 17.9, -0.8), Vector3(8.5, 17.9, -0.8)], "LL_Watch": [Vector3(-2.6, 9.4, -1.0)], "LL_Store": [],
}
## Each town's doorsteps, by the villagers' own walking nodes (village_reach_towns.gd): the footprints' fronts are porches and stilts.
## Each with its house's middle (PIECES).
const DOORS := {
	"reedholm": [["rh_hall_door", Vector2(-458.0, 408.5)], ["rh_h_front", Vector2(-460.0, 424.1)], ["rh_long_door", Vector2(-457.0, 391.5)], ["rh_b_door", Vector2(-485.0, 426.0)]],
	"fallowmere": [["fm_house_door", Vector2(-245.0, 440.5)], ["fm_cot_a", Vector2(-209.0, 417.5)], ["fm_cot_b", Vector2(-201.0, 448.5)]],
	"lastlight": [["ll_inn_door", Vector2(489.25, 52.75)], ["ll_watch_door", Vector2(499.25, 86.25)], ["ll_store", Vector2(459.05, 55.25)]],
}
const STALL_KINDS := ["FM_Wain", "RH_Rack", "LL_Store"]          ## (not Reedholm's landing: its fire and Gorse's own stall stand there)


## Hearthward's places, from its walking nodes.
static func hearthward() -> Dictionary:
	var n: Dictionary = Cast.nodes()
	var keg: Vector2 = n["keg_in"]
	# (not the Harrows' door: the house is a roofless ruin)
	var doors: Array = [[n["maud"], Pilot.HW.hw_maud.at], [n["wright_door"], Pilot.HW.hw_south.at], [n["reed_door"], Pilot.HW.hw_reed.at], [n["forge_in"], Pilot.HW.hw_forge.at], [keg, keg]]
	return {
		"id": "h", "c": Vector2(0.0, 33.0), "r": 34.0, "doors": doors, "houses": [],
		"inn": keg, "fire": Vector2(0.0, 33.0), "seat_r": 3.7, "well": Pilot.hw_xz(Vector2(-10.0, 48.5)) + Vector2(1.6, 1.0), "well_c": Pilot.hw_xz(Vector2(-10.0, 48.5)),
		"shrine": n["shrine"], "shrine_c": Vector2(-8.5, 19.5), "romp_c": Vector2(0.0, 22.0),
		"stalls": [n["green_e"] + Vector2(2.2, 1.5), n["keg_e"] + Vector2(4.4, 0.9)], "stall_face": [PI * 0.5, 0.0],      # (the second by the Keg, its back to the wall, facing the street)
		"hauls": [[n["cart"], n["keg_w"]], [n["road_e1"], n["notice"]]],
		"pens": [{"c": Pilot.HW.hw_maud.at + Vector2(3.5, 7.0), "r": 2.0, "kinds": ["hen"]}],      # (Maud's: behind the house)
		"strolls": [n["green_se"], n["green_nw"], n["notice"], n["well"], n["keg_w"], n["green_ne"], n["road_bend"], n["pilgrim_rest"]],
		"guards": [], "lane": [n["road_e1"], n["road_bend"], n["road_w1"], n["road_w2"]],
	}


## Weirford's places, from its walking nodes (village_cast_west_marches.gd: they follow the scale pilot), 30 Nov (B3: Weirford
## had no site, so no nameless people, no washer at its well, no children in its square; its only people were the eight named).
## No stalls (Tolliver keeps the one there is), no pens, no guard (Weirford has its watch and its captain). Saltmarket's places
## are its hamlet's own (realm_pois_east_marches.gd) and are not read here yet.
static func weirford() -> Dictionary:
	var n: Dictionary = WestCast.nodes()
	for need: String in ["wf_inn_door", "wf_well", "wf_sq_n", "wf_mill_door", "wf_cot_a", "wf_cot_b", "wf_stable", "wf_road_a"]:
		if not n.has(need):
			return {}
	var c := Vector2.ZERO
	for k: String in ["wf_inn_door", "wf_well", "wf_sq_n", "wf_mill_door", "wf_cot_a", "wf_cot_b"]:
		c += n[k] as Vector2
	c /= 6.0
	var strolls: Array = []
	for k2: String in ["wf_sq_n", "wf_well", "wf_inn_door", "wf_mill_road", "wf_road_a", "wf_fire_e", "wf_cot_b_lane", "wf_stable_road"]:
		if n.has(k2):
			strolls.append(n[k2])
	return {
		"id": "weirford", "c": c, "r": 34.0, "houses": [],
		"doors": [[n["wf_inn_door"], Pilot.ARCH.inn.at], [n["wf_mill_door"], Pilot.ARCH.mill_house.at], [n["wf_cot_a"], Pilot.ARCH.cot_a.at], [n["wf_cot_b"], Pilot.ARCH.cot_b.at],
			[n["wf_stable"], Pilot.ARCH.stables.at]],
		"inn": n["wf_inn_door"], "fire": Vector2.INF, "seat_r": 2.6,
		"well": Pilot.xz(Vector2(-289.0, 98.5)) + Vector2(1.9, 0.0), "well_c": Pilot.xz(Vector2(-289.0, 98.5)), "shrine": Vector2.INF, "shrine_c": Vector2.INF,
		"romp_c": n["wf_sq_n"], "stalls": [], "stall_face": [],
		"hauls": [[n["wf_mill_door"], n["wf_inn_door"]], [n["wf_stable"], n["wf_sq_n"]]],
		"pens": [], "strolls": strolls, "guards": [], "lane": [],
	}


## A reach town's places (`tid`: "reedholm", "fallowmere", "lastlight"; `c`: the world_poi host's centre).
static func town(tid: String, c: Vector2) -> Dictionary:
	var s := {"id": tid, "c": c, "r": float((Plan.TOWNS.get(tid, {"r": 34.0}) as Dictionary).get("r", 34.0)), "doors": [], "houses": [], "inn": Vector2.INF,
		"fire": Vector2.INF, "seat_r": 2.6, "well": Vector2.INF, "well_c": Vector2.INF, "shrine": Vector2.INF, "shrine_c": Vector2.INF, "romp_c": c, "stalls": [], "stall_face": [], "hauls": [], "pens": [], "strolls": [], "guards": [], "lane": []}
	for b: Array in Plan.BANKS:                              # (Reedholm's middle is its pools: its people are placed from the raised bank)
		if (b[0] as Vector2).distance_to(c) < float(s.r):
			s["mid"] = b[0]
			s["romp_c"] = b[0]
	var doors: Array = s.doors
	var houses: Array = s.houses
	var stalls: Array = s.stalls
	var faces: Array = s.stall_face
	var strolls: Array = s.strolls
	var n := 0
	for pc: Array in Plan.PIECES:
		var kind := String(pc[1])
		var at := Vector2(float(pc[2]), float(pc[3]))
		if String(pc[0]) != tid or at.distance_to(c) > maxf(REACH, float(s.r) * 2.2):
			continue
		var yaw := float(pc[4])
		var fwd := Vector2(sin(yaw), cos(yaw))                   # the piece's +z (its front) in the world
		var side := Vector2(cos(yaw), -sin(yaw))                 # its +x
		var rect: Rect2 = (Plan.KIND.get(kind, {"rect": Rect2(-1, -1, 2, 2)}) as Dictionary).rect
		var mid := rect.position + rect.size * 0.5               # local (x, z) centre
		var front_z := rect.position.y + rect.size.y
		if HOUSES.has(kind):
			var key := "%s_%d" % [tid, n]
			n += 1
			houses.append({"key": key, "kind": kind, "at": at, "yaw": yaw, "size": rect.size,
				"chimneys": HOUSES[kind], "glow": Vector3(mid.x, 2.4, front_z - 0.25)})
		if STALL_KINDS.has(kind) and stalls.size() < 2:
			stalls.append(at + side * mid.x + fwd * (front_z + 2.6))
			faces.append(atan2(-fwd.x, -fwd.y))              # his back to the piece, his counter to the street
		match kind:
			"FM_Well":
				if not (s.well as Vector2).is_finite():
					s["well"] = at + fwd * 1.9
					s["well_c"] = at
			"LL_Shrine":
				s["shrine"] = at + fwd * 1.8
				s["shrine_c"] = at
			"RH_HeronPole":
				s["shrine"] = at + fwd * 1.5
				s["shrine_c"] = at
			"LL_Watch":
				(s.guards as Array).append(at + side * mid.x + fwd * (front_z + 2.2))
			"LL_Stable":
				(s.pens as Array).append({"c": at + side * mid.x + fwd * (front_z + 4.0), "r": 2.6, "kinds": ["hen", "goat"]})
			"RH_Smokehouse":
				(s.pens as Array).append({"c": at + side * 2.0 + fwd * (front_z + 3.2), "r": 2.0, "kinds": ["hen"]})
		if kind in ["FM_Well", "FM_Wain", "LL_Shrine", "RH_Landing", "LL_Inn", "RH_Rack", "FM_Cottage"]:
			strolls.append(at + side * mid.x + fwd * (front_z + 1.1) if HOUSES.has(kind) else at + fwd * 2.4)
	for dn: Array in DOORS.get(tid, []):
		doors.append([Walks.NODES[dn[0]], dn[1]])
	if tid == "lastlight":
		s["inn"] = Walks.NODES["ll_inn_door"]
	# Fallowmere's fold: the first four hurdles are its ring (reach_towns_plan.gd HURDLES)
	if tid == "fallowmere" and Plan.HURDLES.size() >= 4:
		var sum := Vector2.ZERO
		for i in 4:
			sum += (Plan.HURDLES[i] as Array)[0] as Vector2
		(s.pens as Array).append({"c": sum / 4.0, "r": 3.4, "kinds": ["goat", "pig", "hen"], "fenced": true})
	# porters: from a stall to the nearest door
	if stalls.size() > 0 and doors.size() > 0:
		var best: Vector2 = doors[0][0]
		for d: Array in doors:
			if (d[0] as Vector2).distance_to(stalls[0]) < best.distance_to(stalls[0]) or best == stalls[0]:
				best = d[0]
		(s.hauls as Array).append([stalls[0], best])
	if doors.size() >= 2:
		(s.hauls as Array).append([doors[0][0], doors[doors.size() - 1][0]])
	return s
