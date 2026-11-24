extends RefCounted
## THE NAMELESS TOWNSFOLK (docs/world_aaa/settlements.md): the people who make a settlement busy without being its cast.
## For each settlement (settle_sites.gd) it lists who is added to the folk stage's own people (folk_stage.gd), each one a
## FolkActor (the villagers' rig and skeleton, the folk's poses) doing a trade at one of the settlement's activity spots:
##   traders at the stalls (calling in babble), a washer at the well, porters shuttling sacks between stall and door, a kneeler
##   at the shrine, two children who chase each other round a spot, strollers who walk the settlement's places in turn, and
##   a guard on the watch where there is one. A cap per settlement (CAP) bounds the lot.
## Variety without cost: the looks are a fixed palette of seven new bodies (the rig's mesh is a GenCache hit after the first
## run, and one body serves many people), plus the folk's own protos reused as they are (the porter, the children, the
## mourner, the shepherd); the same palette serves every settlement, told apart by place and route.
## Crowd LOD: a crowd person wakes at WAKE_R and sleeps at SLEEP_R (inside the rig's 60 m fade: none past it); awake, the
## folk actor already steps every fourth frame beyond 55 m and poses at the villagers' distance rates, eased between.
## Everything is placed from the site's own anchors: nothing here is a world point. Static; returns plain definitions.

const Sites := preload("res://core/life/settle/settle_sites.gd")

const CAP := 10                          ## nameless people per settlement
const WAKE_R := 66.0
const SLEEP_R := 78.0

const SKIN_A := Color(0.86, 0.65, 0.49)
const SKIN_B := Color(0.78, 0.58, 0.42)
const SKIN_C := Color(0.6, 0.43, 0.32)


static func looks() -> Dictionary:
	return {
		"trader": [
			{"seed": 9201, "sex": "f", "age": "adult", "garment": "dress", "apron": "linen", "hair": "braids", "hat": "kerchief",
				"cloth": Color(0.5, 0.3, 0.22), "cloth2": Color(0.5, 0.44, 0.34), "hair_c": Color(0.36, 0.22, 0.12), "skin": SKIN_B, "leather": Color(0.34, 0.22, 0.14)},
			{"seed": 9202, "sex": "m", "age": "adult", "garment": "shirt", "apron": "leather", "hair": "short", "beard": "short", "hat": "cap",
				"cloth": Color(0.36, 0.4, 0.32), "cloth2": Color(0.4, 0.34, 0.26), "hair_c": Color(0.26, 0.18, 0.1), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)}],
		"washer": [
			{"seed": 9203, "sex": "f", "age": "adult", "garment": "dress", "apron": "linen", "hair": "bun", "hat": "kerchief",
				"cloth": Color(0.32, 0.38, 0.42), "cloth2": Color(0.5, 0.46, 0.4), "hair_c": Color(0.5, 0.36, 0.2), "skin": SKIN_C, "leather": Color(0.34, 0.22, 0.14)}],
		"stroller": [
			{"seed": 9204, "sex": "m", "age": "adult", "garment": "coat", "hat": "brim", "hair": "short", "beard": "short",
				"cloth": Color(0.28, 0.3, 0.34), "cloth2": Color(0.36, 0.3, 0.24), "hair_c": Color(0.34, 0.3, 0.26), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)},
			{"seed": 9205, "sex": "f", "age": "adult", "garment": "dress", "hair": "braids",
				"cloth": Color(0.42, 0.26, 0.34), "cloth2": Color(0.46, 0.4, 0.32), "hair_c": Color(0.18, 0.12, 0.08), "skin": SKIN_B, "leather": Color(0.34, 0.22, 0.14)},
			{"seed": 9206, "sex": "m", "age": "adult", "garment": "shirt", "hair": "wild",
				"cloth": Color(0.44, 0.38, 0.28), "cloth2": Color(0.36, 0.32, 0.26), "hair_c": Color(0.3, 0.2, 0.12), "skin": SKIN_C, "leather": Color(0.3, 0.2, 0.12)}],
		"porter": [
			{"seed": 9207, "sex": "m", "age": "adult", "garment": "shirt", "apron": "leather", "hair": "short", "r": "sack",
				"cloth": Color(0.34, 0.4, 0.34), "cloth2": Color(0.38, 0.32, 0.26), "hair_c": Color(0.22, 0.16, 0.1), "skin": SKIN_B, "leather": Color(0.3, 0.2, 0.12)}],
	}


static func _rot(a: Array, k: int) -> Array:
	var out: Array = []
	for i in a.size():
		out.append(a[(i + k) % a.size()])
	return out


## The crowd of one settlement. `stage` is the folk stage (its `site_pos` finds a clear spot, `route` the clear walk between
## points), `base` the stage's own definitions by role (their looks are reused), `k` the settlement's number (varies the picks).
static func defs(stage: Node3D, s: Dictionary, base: Dictionary, k: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lk := looks()
	var sid := String(s.id)
	var n := 0
	# traders at the stalls
	var stalls: Array = s.stalls
	var faces: Array = s.stall_face
	for i in mini(stalls.size(), 2):
		var at: Vector2 = stage.call("site_pos", stalls[i])
		if at == Vector2.INF:
			continue
		out.append(_def(sid, "trader", n, at, float(faces[i]), (lk.trader as Array)[(i + k) % 2], {}))
		n += 1
	# the washer at the well
	if (s.well as Vector2) != Vector2.INF and (s.well_c as Vector2) != Vector2.INF:
		var at2: Vector2 = stage.call("site_pos", s.well)
		if at2 != Vector2.INF:
			out.append(_def(sid, "washer", n, at2, atan2(-((s.well_c as Vector2) - at2).x, -((s.well_c as Vector2) - at2).y), (lk.washer as Array)[0], {}))
			n += 1
	# porters between stall and door
	var hauls: Array = s.hauls
	for i in mini(hauls.size(), 2):
		var h: Array = hauls[i]
		var a_: Vector2 = stage.call("site_pos", h[0])
		var b_: Vector2 = stage.call("site_pos", h[1])
		if a_ == Vector2.INF or b_ == Vector2.INF or not bool(stage.call("clear_line", a_, b_)):
			continue
		var look: Dictionary = (lk.porter as Array)[0] if i == 1 else (base["porter"].look as Dictionary)
		out.append(_def(sid, "porter", n, a_, 0.0, look, {"other": b_}))
		n += 1
	# the kneeler at the shrine
	if (s.shrine as Vector2) != Vector2.INF and base.has("mourner"):
		var at3: Vector2 = stage.call("site_pos", s.shrine)
		if at3 != Vector2.INF:
			var sc: Vector2 = s.shrine_c
			out.append(_def(sid, "kneeler", n, at3, atan2(-(sc - at3).x, -(sc - at3).y), base["mourner"].look, {}))
			n += 1
	# two children at their game
	var kids: Array = []
	for i in 2:
		var kk: Dictionary = base["kid%d" % i]
		var home: Vector2 = s.romp_c
		var at4: Vector2 = stage.call("site_pos", home + Vector2(3.0 * (1.0 if i == 0 else -1.0), 0.8))
		if at4 == Vector2.INF:
			continue
		var d := _def(sid, "romp", n, at4, 0.0, kk.look, {"home_c": home})
		out.append(d)
		kids.append(d)
		n += 1
	if kids.size() == 2:
		(kids[0] as Dictionary)["data"]["mate_id"] = (kids[1] as Dictionary).id
		(kids[1] as Dictionary)["data"]["mate_id"] = (kids[0] as Dictionary).id
	# the guard of the watch
	var guards: Array = s.guards
	if guards.size() > 0 and base.has("shepherd"):
		var g0: Vector2 = stage.call("site_pos", guards[0])
		if g0 != Vector2.INF:
			var g1: Vector2 = stage.call("site_pos", g0 + Vector2(7.0, 0.0))
			var pts: Array = [g0] if g1 == Vector2.INF or not bool(stage.call("clear_line", g0, g1)) else [g0, g1]
			out.append(_def(sid, "shepherd", n, g0, 0.0, base["shepherd"].look, {"pts": pts}))
			n += 1
	# strollers on a route of the settlement's own places (only the legs that are clear of walls)
	var want := 3 if sid == "h" else 2
	for i in want:
		if out.size() >= CAP:
			break
		var route: Array = stage.call("route", _rot(s.strolls, i * 2 + k))
		if route.size() < 2:
			continue
		var looks_s: Array = lk.stroller
		out.append(_def(sid, "stroller", n, route[0], 0.0, looks_s[(i + k) % looks_s.size()], {"pts": route, "i": 1}))
		n += 1
	if out.size() > CAP:
		out.resize(CAP)
	return out


static func _def(sid: String, role: String, n: int, at: Vector2, face: float, look: Dictionary, data: Dictionary) -> Dictionary:
	var dd := data.duplicate()
	dd["wake"] = WAKE_R
	dd["sleep"] = SLEEP_R
	dd["face"] = face
	return {"id": "%s_c%d_%s" % [sid, n, role], "role": role, "at": at, "face": face, "look": look, "group": sid, "data": dd}
