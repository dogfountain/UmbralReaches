extends RefCounted
## THE NAMELESS TOWNSFOLK (docs/world_aaa/settlements.md): the people who make a settlement busy without being its cast.
## For each settlement (settle_sites.gd) it lists who is added to the folk stage's own people (folk_stage.gd), each one a
## FolkActor (the villagers' rig and skeleton, the folk's poses) doing a trade at one of the settlement's activity spots:
##   traders at the stalls (calling in babble), a washer at the well, porters shuttling sacks between stall and door, a kneeler
##   at the shrine, two children who chase each other round a spot, strollers who walk the settlement's places in turn, and
##   a guard on the watch where there is one. A cap per settlement (CAP) bounds the lot.
## Variety without cost: the looks are a fixed set of new bodies (the rig's mesh is a GenCache hit after the first run) plus
## the folk's own protos (the porter, the children, the mourner).
## (30 Nov, NPC-3) No twins and no borrowed costumes: every look is dressed for its settlement (`dress`: each town's own cloth,
## hats and hair, from what it lives by) and every seed is moved into its settlement's own band (SEED_BAND), so the crowd's porter
## and children are not the folk's own twins in the same street, a town's sweeper is not Hearthward's, and the folk, the crowd,
## the riders and the road's people never share a face. The guard of the watch is a guard (its own look: the Watch's coat, a cap,
## a sword; settle_clock.gd WATCH keeps him up), not Hearthward's shepherd with his crook.
## Crowd LOD: a crowd person wakes at WAKE_R and sleeps at SLEEP_R (inside the rig's 60 m fade: none past it); awake, the
## folk actor already steps every fourth frame beyond 55 m and poses at the villagers' distance rates, eased between.
## Everything is placed from the site's own anchors: nothing here is a world point. Static; returns plain definitions.

const Sites := preload("res://core/life/settle/settle_sites.gd")

const CAP := 10                          ## nameless people per settlement
## Seed bands (villager_rig options' `seed` makes the face and body): the folk 9101-9166 (Hearthward) and +1000 per town; the
## crowd 9201-9208 and +1000 per settlement; a reused folk look in the crowd +80 more; the race's riders 9351-9353; the road's
## people (wayfarer_db.gd) 14101 and up (their +5000).
const SEED_BAND := 1000
const REUSE := 80
## The settlements' order (Hearthward is 0): a town's band and its dress.
const ORDER := ["h", "reedholm", "fallowmere", "lastlight", "weirford"]
## What each settlement wears: the cloth it can get and dye, a second cloth, the hats it favours (men, women) and its hair.
##   Reedholm    the fishers of the meres: wet greens and grey-blues, brimmed hats against the drip
##   Fallowmere  the Order's farm: undyed wool, wheat and ochre, kerchiefs in the fields
##   Lastlight   the last town under the mountain: dark madder reds and greys, hoods against the cold
##   Weirford    the mill and the weir on the Sorrow: woad blues and slate, millers' caps
const DRESS := {
	"weirford": {"cloth": [Color(0.24, 0.28, 0.36), Color(0.3, 0.32, 0.36), Color(0.36, 0.32, 0.28), Color(0.26, 0.3, 0.32)],
		"cloth2": [Color(0.34, 0.32, 0.28), Color(0.28, 0.27, 0.26)], "hat_m": "cap", "hat_f": "kerchief", "hood": false,
		"hair": [Color(0.3, 0.2, 0.12), Color(0.42, 0.3, 0.18), Color(0.2, 0.15, 0.1)]},
	"reedholm": {"cloth": [Color(0.26, 0.32, 0.3), Color(0.3, 0.34, 0.37), Color(0.34, 0.36, 0.3), Color(0.22, 0.27, 0.28)],
		"cloth2": [Color(0.3, 0.3, 0.26), Color(0.26, 0.28, 0.26)], "hat_m": "brim", "hat_f": "kerchief", "hood": false,
		"hair": [Color(0.22, 0.16, 0.1), Color(0.36, 0.26, 0.16), Color(0.5, 0.46, 0.4)]},
	"fallowmere": {"cloth": [Color(0.48, 0.4, 0.26), Color(0.42, 0.32, 0.2), Color(0.5, 0.46, 0.36), Color(0.38, 0.34, 0.24)],
		"cloth2": [Color(0.46, 0.42, 0.34), Color(0.36, 0.3, 0.22)], "hat_m": "brim", "hat_f": "kerchief", "hood": false,
		"hair": [Color(0.5, 0.34, 0.16), Color(0.3, 0.2, 0.1), Color(0.62, 0.5, 0.3)]},
	"lastlight": {"cloth": [Color(0.36, 0.2, 0.18), Color(0.28, 0.27, 0.3), Color(0.32, 0.24, 0.22), Color(0.24, 0.24, 0.26)],
		"cloth2": [Color(0.3, 0.26, 0.24), Color(0.24, 0.22, 0.22)], "hat_m": "", "hat_f": "", "hood": true,
		"hair": [Color(0.16, 0.12, 0.1), Color(0.4, 0.3, 0.22), Color(0.7, 0.68, 0.64)]},
}


## The settlement's number (0 Hearthward, then the towns in ORDER; any other id after them).
static func index(sid: String) -> int:
	var i := ORDER.find(sid)
	return i if i >= 0 else ORDER.size() + absi(hash(sid)) % 7


## `look` dressed for settlement `sid`, its seed moved into the settlement's band (+ `salt`: a reused look's own step). Hearthward
## keeps its colours; a town picks its cloth, second cloth, hair and hats by a hash of the look's seed, so no two roles match.
static func dress(look: Dictionary, sid: String, salt := 0) -> Dictionary:
	var out := look.duplicate()
	var k := index(sid)
	out["seed"] = int(look.get("seed", 1)) + SEED_BAND * k + salt
	var d: Dictionary = DRESS.get(sid, {})
	if d.is_empty():
		return out
	var h := absi(int(look.get("seed", 1)) * 2654435 + k * 97)
	var cl: Array = d.cloth
	var c2: Array = d.cloth2
	var hr: Array = d.hair
	out["cloth"] = cl[h % cl.size()]
	out["cloth2"] = c2[(h >> 3) % c2.size()]
	if String(out.get("age", "")) != "old":
		out["hair_c"] = hr[(h >> 5) % hr.size()]
	if String(out.get("garment", "")) != "robe":                     # (a mourner's or a priest's robe keeps its hood)
		var f := String(out.get("sex", "m")) == "f"
		var hat := String(d.hat_f if f else d.hat_m)
		if bool(d.hood):
			out["hood"] = true
			out.erase("hat")
		elif hat != "" and out.has("hat"):
			out["hat"] = hat
		elif hat != "" and (h >> 7) % 2 == 0:
			out["hat"] = hat
	return out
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
		# the guard of a town's watch: the Watch's own coat (wayfarer_db.gd COAT), a cap and a sword
		"guard": [
			{"seed": 9208, "sex": "m", "age": "adult", "garment": "coat", "hat": "cap", "hair": "short", "beard": "short", "r": "sword", "l": "lantern", "girth": 1.04,
				"cloth": Color(0.25, 0.21, 0.2), "cloth2": Color(0.2, 0.17, 0.16), "hair_c": Color(0.26, 0.2, 0.14), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)}],
	}


static func _rot(a: Array, k: int) -> Array:
	var out: Array = []
	for i in a.size():
		out.append(a[(i + k) % a.size()])
	return out


## The crowd of one settlement. `stage` is the folk stage (its `site_pos` finds a clear spot, `route` the clear walk between
## points), `base` the stage's own definitions by role (their looks are reused), `k` the settlement's number (varies the picks).
static func defs(site_pos: Callable, clear_line: Callable, route_fn: Callable, s: Dictionary, base: Dictionary, k: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lk := looks()
	var sid := String(s.id)
	var n := 0
	# traders at the stalls
	var stalls: Array = s.stalls
	var faces: Array = s.stall_face
	for i in mini(stalls.size(), 2):
		var at: Vector2 = site_pos.call(stalls[i])
		if at == Vector2.INF:
			continue
		out.append(_def(sid, "trader", n, at, float(faces[i]), dress((lk.trader as Array)[(i + k) % 2], sid), {"stall": i}))
		n += 1
	# the washer at the well
	if (s.well as Vector2) != Vector2.INF and (s.well_c as Vector2) != Vector2.INF:
		var at2: Vector2 = site_pos.call(s.well)
		if at2 != Vector2.INF:
			out.append(_def(sid, "washer", n, at2, atan2(-((s.well_c as Vector2) - at2).x, -((s.well_c as Vector2) - at2).y), dress((lk.washer as Array)[0], sid), {}))
			n += 1
	# porters between stall and door
	var hauls: Array = s.hauls
	for i in mini(hauls.size(), 2):
		var h: Array = hauls[i]
		var a_: Vector2 = site_pos.call(h[0])
		var b_: Vector2 = site_pos.call(h[1])
		if a_ == Vector2.INF or b_ == Vector2.INF or not bool(clear_line.call(a_, b_)):
			continue
		# (the second porter is the crowd's own; the first wears the folk porter's clothes, re-dyed and with another face: he was the
		# folk porter's exact twin, seed 9104, in Hearthward's own street)
		var look: Dictionary = dress((lk.porter as Array)[0], sid) if i == 1 else dress(base["porter"].look as Dictionary, sid, REUSE)
		out.append(_def(sid, "porter", n, a_, 0.0, look, {"other": b_}))
		n += 1
	# the kneeler at the shrine
	if (s.shrine as Vector2) != Vector2.INF and base.has("mourner"):
		var at3: Vector2 = site_pos.call(s.shrine)
		if at3 != Vector2.INF:
			var sc: Vector2 = s.shrine_c
			var kl := dress(base["mourner"].look as Dictionary, sid, REUSE + k)       # (not the graves' mourner kneeling at every shrine)
			kl["sex"] = "f" if (k % 2) == 0 else "m"
			kl["hair"] = "bun" if kl.sex == "f" else "short"
			kl.erase("beard")
			if kl.sex == "m":
				kl["beard"] = "short"
			out.append(_def(sid, "kneeler", n, at3, atan2(-(sc - at3).x, -(sc - at3).y), kl, {}))
			n += 1
	# two children at their game
	var kids: Array = []
	for i in 2:
		var kk: Dictionary = base["kid%d" % i]
		var home: Vector2 = s.romp_c
		var at4: Vector2 = site_pos.call(home + Vector2(3.0 * (1.0 if i == 0 else -1.0), 0.8))
		if at4 == Vector2.INF:
			continue
		var d := _def(sid, "romp", n, at4, 0.0, dress(kk.look as Dictionary, sid, REUSE), {"home_c": home})      # (the folk children's twins, no more)
		out.append(d)
		kids.append(d)
		n += 1
	if kids.size() == 2:
		(kids[0] as Dictionary)["data"]["mate_id"] = (kids[1] as Dictionary).id
		(kids[1] as Dictionary)["data"]["mate_id"] = (kids[0] as Dictionary).id
	# the guard of the watch: a guard's look and a guard's round (it was the shepherd, crook and all: folk_more.gd `guard`)
	var guards: Array = s.guards
	if guards.size() > 0:
		var g0: Vector2 = site_pos.call(guards[0])
		if g0 != Vector2.INF:
			var g1: Vector2 = site_pos.call(g0 + Vector2(7.0, 0.0))
			var pts: Array = [g0] if g1 == Vector2.INF or not bool(clear_line.call(g0, g1)) else [g0, g1]
			out.append(_def(sid, "guard", n, g0, 0.0, dress((lk.guard as Array)[0], sid), {"pts": pts}))
			n += 1
	# strollers on a route of the settlement's own places (only the legs that are clear of walls)
	var want := 3 if sid == "h" else 2
	for i in want:
		if out.size() >= CAP:
			break
		var route: Array = route_fn.call(_rot(s.strolls, i * 2 + k))
		if route.size() < 2:
			continue
		var looks_s: Array = lk.stroller
		out.append(_def(sid, "stroller", n, route[0], 0.0, dress(looks_s[(i + k) % looks_s.size()], sid, i), {"pts": route, "i": 1}))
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
