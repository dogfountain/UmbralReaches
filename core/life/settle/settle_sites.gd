extends RefCounted
## WHERE EACH SETTLEMENT KEEPS ITS PLACES (docs/world_aaa/settlements.md): the activity spots of a settlement, found from
## the settlement's OWN anchors at run time, never as world points (the towns moved in the 1.5x spread):
##   Hearthward   its walking nodes (village_cast.gd NODES) round the green: all in the village's own frame
##   a reach town the town's centre (reach_towns_plan.gd TOWNS / the world_poi host's `centre`) and the pieces within
##                its reach (reach_towns_plan.gd PIECES), each read in its own frame (position + yaw + footprint)
## A site dictionary:
##   id        "h" (Hearthward) or the town id          c        centre (Vector2)        r   reach (m)
##   doors     Array[Vector2]   a front door of each house (a person goes in here to sleep; the lamp is above it)
##   houses    Array[Dictionary]  {key, kind, at (Vector2), yaw, chimney (local Vector3), glow (local Vector3), size}
##   inn       Vector2          the inn's door (Vector2.INF: none)       fire  Vector2 (INF: found later, from the registry)
##   well, shrine  Vector2      where a person stands at them (INF: none); well_c, shrine_c the thing itself
##   seat_r    float            the ring of logs round the fire;   romp_c  where the children play
##   stalls    Array[Vector2]   {where a trader stands, behind its counter} with `stall_face` yaws
##   hauls     Array[Array]     [from, to] pairs a porter shuttles between
##   pens      Array[Dictionary]  {c, r, kinds} a pen or a yard animals live in
##   strolls   Array[Vector2]   places a stroller visits in turn
##   guards    Array[Vector2]   a post of the watch;   lane  Array[Vector2]  a lane the cart rolls along (and back)
## Static; built once when the folk stage is ready. No class_name: preload by path.

const Plan := preload("res://core/world/realm/reach_towns_plan.gd")
const Cast := preload("res://core/life/village/village_cast.gd")
const WestCast := preload("res://core/life/village/village_cast_west_marches.gd")

const REACH := 80.0                  ## a piece belongs to a town if within this of its centre

## What the town's pieces are for. door: the front's depth is the footprint's far +z edge. chimney: where the smoke rises, in the
## piece's frame (x along, y up, z the depth), as fractions of the footprint: [fx, height m, fz].
const HOUSES := {
	"RH_Hall": [0.22, 7.2, 0.30], "RH_House": [0.25, 6.4, 0.25], "RH_HouseB": [0.25, 6.2, 0.25], "RH_HouseLong": [0.3, 5.6, 0.0],
	"RH_Smokehouse": [0.0, 5.0, 0.0],
	"FM_Farmhouse": [0.28, 8.6, 0.0], "FM_Cottage": [0.3, 6.0, 0.0],
	"LL_Inn": [0.3, 10.5, -0.2], "LL_Watch": [0.3, 7.2, 0.0], "LL_Store": [0.25, 6.0, 0.0],
}
const STALL_KINDS := ["FM_Wain", "RH_Rack", "RH_Landing", "LL_Store"]


## Hearthward's places, from its walking nodes.
static func hearthward() -> Dictionary:
	var n: Dictionary = Cast.NODES
	var keg: Vector2 = n["keg_in"]
	var doors: Array = [n["maud"], n["wright_door"], n["reed_door"], n["harrow"], n["forge_in"], n["keg_in"]]
	return {
		"id": "h", "c": Vector2(0.0, 33.0), "r": 34.0, "doors": doors, "houses": [],
		"inn": keg, "fire": Vector2(0.0, 33.0), "seat_r": 3.7, "well": n["well_e"], "well_c": n["well"], "shrine": n["shrine"], "shrine_c": n["shrine"] + Vector2(0.0, -1.4),
		"romp_c": n["keg"] + Vector2(-2.0, 8.0),
		"stalls": [n["green_e"] + Vector2(2.2, 1.5), n["keg_e"] + Vector2(2.0, 5.0)], "stall_face": [PI * 0.5, PI],
		"hauls": [[n["cart"], n["keg_w"]], [n["road_e1"], n["notice"]]],
		"pens": [{"c": n["maud"] + Vector2(-3.4, 2.6), "r": 2.4, "kinds": ["hen"]}],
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
		"doors": [n["wf_inn_door"], n["wf_mill_door"], n["wf_cot_a"], n["wf_cot_b"], n["wf_stable"]],
		"inn": n["wf_inn_door"], "fire": Vector2.INF, "seat_r": 2.6,
		"well": (n["wf_well"] as Vector2) + Vector2(1.6, 0.0), "well_c": n["wf_well"], "shrine": Vector2.INF, "shrine_c": Vector2.INF,
		"romp_c": n["wf_sq_n"], "stalls": [], "stall_face": [],
		"hauls": [[n["wf_mill_door"], n["wf_inn_door"]], [n["wf_stable"], n["wf_sq_n"]]],
		"pens": [], "strolls": strolls, "guards": [], "lane": [],
	}


## A reach town's places (`tid`: "reedholm", "fallowmere", "lastlight"; `c`: the world_poi host's centre).
static func town(tid: String, c: Vector2) -> Dictionary:
	var s := {"id": tid, "c": c, "r": float((Plan.TOWNS.get(tid, {"r": 34.0}) as Dictionary).get("r", 34.0)), "doors": [], "houses": [], "inn": Vector2.INF,
		"fire": Vector2.INF, "seat_r": 2.6, "well": Vector2.INF, "well_c": Vector2.INF, "shrine": Vector2.INF, "shrine_c": Vector2.INF, "romp_c": c, "stalls": [], "stall_face": [], "hauls": [], "pens": [], "strolls": [], "guards": [], "lane": []}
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
		var door := at + side * mid.x + fwd * (front_z + 1.1)
		if HOUSES.has(kind):
			var ch: Array = HOUSES[kind]
			var key := "%s_%d" % [tid, n]
			n += 1
			houses.append({"key": key, "kind": kind, "at": at, "yaw": yaw, "size": rect.size,
				"chimney": Vector3(mid.x + rect.size.x * float(ch[0]), float(ch[1]), mid.y + rect.size.y * float(ch[2])),
				"glow": Vector3(mid.x, 2.4, front_z - 0.25), "door": door})
			doors.append(door)
			if kind == "LL_Inn":
				s["inn"] = door
		if STALL_KINDS.has(kind) and stalls.size() < 2:
			stalls.append(at + side * mid.x + fwd * (front_z + 2.6))
			faces.append(atan2(-fwd.x, -fwd.y) + PI)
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
			strolls.append(door if HOUSES.has(kind) else at + fwd * 2.4)
	# Fallowmere's fold: the first four hurdles are its ring (reach_towns_plan.gd HURDLES)
	if tid == "fallowmere" and Plan.HURDLES.size() >= 4:
		var sum := Vector2.ZERO
		for i in 4:
			sum += (Plan.HURDLES[i] as Array)[0] as Vector2
		(s.pens as Array).append({"c": sum / 4.0, "r": 3.4, "kinds": ["goat", "pig", "hen"]})
	# porters: from a stall to the nearest door
	if stalls.size() > 0 and doors.size() > 0:
		var best: Vector2 = doors[0]
		for d: Vector2 in doors:
			if d.distance_to(stalls[0]) < best.distance_to(stalls[0]) or best == stalls[0]:
				best = d
		(s.hauls as Array).append([stalls[0], best])
	if doors.size() >= 2:
		(s.hauls as Array).append([doors[0], doors[doors.size() - 1]])
	return s
