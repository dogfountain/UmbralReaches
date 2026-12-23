extends RefCounted
## What a wayside place is given once it is planned (split out of realm_wayside.gd): its writing, its box and the box's id in the save,
## what its own line says of it, the ground's context; and the ground others reserved that the plan keeps off.
## Static; load by path.

const Themes := preload("res://core/world/realm/wayside_themes.gd")
const Kit := preload("res://core/world/realm/wayside_kit.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const Land := preload("res://core/world/realm/realm_land.gd")

const LANE_OFF := 0.5        ## a place's round stops this far short of a reserved walk's edge


## Ground the plan cannot see for itself, as entries of its keep-out rounds ([middle, radius, a slot, a walk]): the walks other builders
## reserved, whose boards are laid after the plan (the plank ways to the Drowned Belfry and over the meres, the Grandmother Oak's door
## way), and the three secrets that stand where their tables say whatever is there (Pell's den, the hollow oak and its mouth, the barrow
## and its passage). `wood`, `fen`: the constants of core/life/secrets/site_wood.gd and site_fen.gd.
static func reserved(wood: Dictionary, fen: Dictionary) -> Array:
	var out: Array = []
	for ln: Array in WorldLanes.extra_lanes:
		var pts: Array = ln[1]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var n := maxi(1, ceili(a.distance_to(b) / 2.5))
			for k in n + 1:
				out.append([a.lerp(b, float(k) / float(n)), float(ln[2]) + LANE_OFF, true, true])
	for sc: Array in [[wood.get("PELL"), 3.5, Vector2.ZERO], [wood.get("OAK"), 6.5, Vector2(6.0, 0.0)], [fen.get("BARROW"), 7.5, Vector2(-6.5, 0.0)]]:
		if sc[0] is Vector2:
			out.append([sc[0], sc[1], true])
			if sc[2] != Vector2.ZERO:
				out.append([(sc[0] as Vector2) + (sc[2] as Vector2), 4.0, true])
	return out


## Give a place its writing: its own carrier piece if it has one of the right kind, else a carrier beside it.
static func give_lore(v: Dictionary, id: String) -> void:
	if id == "":
		return
	v["lore"] = id
	for e: Dictionary in v.geo:
		if e.t == "lore":
			if e.c != "waystone":
				var lp := (v.xf as Transform3D) * Vector3((e.p as Vector2).x, 0.0, (e.p as Vector2).y)
				(v.feet as Array).append(Rect2(Vector2(lp.x, lp.z) - Vector2(0.75, 0.75), Vector2(1.5, 1.5)))
			return
	var c := "page"
	if String(v.kind) in ["stones", "circle", "barrow", "cairns", "bones", "debris", "lookout"]:
		c = "rune"
	elif String(v.kind) in ["fold", "farm"]:
		c = "notice"
	elif String(v.kind) in ["well", "blocks"]:
		c = "tablet"
	var r := float(v.r)
	# before the place, where it is read from; a jetty's front is the water: at its landward end, beside the first boards
	var at := Vector2(r * 0.45, -r * 0.8) if String(v.kind) != "jetty" else Vector2(-1.9, 1.6)
	var q := Kit._free_at(v.geo as Array, at, 0.55)      # (30 Nov sweep: clear of the place's pieces)
	(v.geo as Array).append({"t": "lore", "c": c, "p": q})
	var p := (v.xf as Transform3D) * Vector3(q.x, 0.0, q.y)
	(v.feet as Array).append(Rect2(Vector2(p.x, p.z) - Vector2(0.7, 0.7), Vector2(1.4, 1.4)))


static func give_box(v: Dictionary, id: String, boxes: Dictionary) -> void:
	v["box"] = id
	var tier := "iron" if v.kind == "lookout" else "wood"
	v["box_tier"] = tier
	var loot: Array = Themes.LOOT[tier]
	v["loot"] = loot[absi(hash(id)) % loot.size()]
	boxes[v.region] = int(boxes.get(v.region, 0)) + 1


## A named place made as its own line tells it (Themes.NAMED "so"), before it is built: `face` turns it to the "east" or to the nearest
## "water", `door` gives a barrow its door, `lean` tips its stones one way ("west"). Its ground is worked out again where it turned.
static func make_so(v: Dictionary, so: Dictionary) -> void:
	if so.is_empty():
		return
	var at: Vector3 = v.at
	var q := Vector2(at.x, at.z)
	if so.has("face"):
		v.yaw = -PI * 0.5 if so.face == "east" else _water_yaw(q, float(v.yaw))      # (a place looks along its local -z)
		v.xf = Transform3D(Basis(Vector3.UP, float(v.yaw)), at)
	if bool(so.get("door", false)) and v.kind == "barrow":
		for i in (v.geo as Array).size():
			if v.geo[i].t == "slab":
				v.geo.remove_at(i)
				Kit._give_door(v.geo as Array, v.geo[0] as Dictionary)
				break
	if so.get("lean", "") == "west":
		for e: Dictionary in v.geo:
			if e.t == "slab":
				# the world's -x is a turn about its +z: that axis in the stone's own frame (wayside_build's _slab: RIGHT by x, BACK by y)
				var axis := Basis(Vector3.UP, -(float(v.yaw) + float(e.yaw))) * Vector3.BACK
				e.lean = Vector2(axis.x, axis.z) * (0.19 + absf((e.lean as Vector2).y) * 0.25)
	v.feet = Kit.footprints(v.geo as Array, v.xf as Transform3D)


## The yaw that turns a place's front to the nearest water within 60 m (`yaw` as it was where there is none).
static func _water_yaw(q: Vector2, yaw: float) -> float:
	for d: float in [8.0, 12.0, 17.0, 23.0, 30.0, 40.0, 50.0, 60.0]:
		for i in 24:
			var a := TAU * float(i) / 24.0
			var w := q + Vector2.from_angle(a) * d
			if Land.in_water(w.x, w.y):
				return atan2(-cos(a), -sin(a))
	return yaw


## An unnamed box's id in the save: its region, its place's kind and the 8 m square it stands in. (It was the place's running number in the
## plan: one place more or fewer anywhere shifted every number after it, and boxes he had emptied were full again, others empty unseen.)
static func box_id(v: Dictionary) -> String:
	var a: Vector3 = v.at
	return "way_%s_%s_%d_%d" % [v.region, v.kind, floori(a.x / 8.0), floori(a.z / 8.0)]


## A save from before that holds way_<region>_<three digits>, and nothing says where that box stood: as many of the region's unnamed
## boxes as he had opened count as opened, and the old ids go.
static func carry_old_boxes(plan: Array) -> void:
	var opened: Dictionary = Chest.state().chests
	var had := {}
	for id: String in opened.keys():
		var cut := id.length() - 4
		if cut > 4 and id.begins_with("way_") and id[cut] == "_" and Themes.REGIONS.has(id.substr(4, cut - 4)) and id.substr(cut + 1).is_valid_int():
			had[id.substr(4, cut - 4)] = int(had.get(id.substr(4, cut - 4), 0)) + 1
			opened.erase(id)
	for v: Dictionary in plan:
		if int(had.get(v.region, 0)) > 0 and String(v.get("box", "")) == box_id(v):
			opened[v.box] = true
			had[v.region] = int(had[v.region]) - 1


## Does a shore stone (shorelines.gd: drawn, no collider) stand in `r` of the frame at q turned by `yaw`: where a jetty's boat is drawn up?
static func stone_in(q: Vector2, yaw: float, r: Rect2) -> bool:
	var at: Variant = (load("res://core/world/realm/wonders/r39/shorelines.gd") as GDScript).get("stones_at")
	if not at is PackedVector2Array:
		return false
	var box := r.grow(0.4)
	for p: Vector2 in at:
		if absf(p.x - q.x) < 8.0 and absf(p.y - q.y) < 8.0 and box.has_point((p - q).rotated(yaw)):
			return true
	return false


## The spots realm_wayside.gd's `_force` tries in a region at a stage: by its ways, then the rest nearest them (`way_d`: its distance to a way).
static func force_spots(rd: Dictionary, stage: int, way_d: Callable) -> Array:
	var area: Rect2 = rd.rect if rd.has("rect") else Rect2((rd.c as Vector2) - Vector2(rd.r, rd.r), Vector2(rd.r, rd.r) * 2.0)
	var w_min := 0.8 if stage == 0 else (0.25 if stage < 3 else -1.0)   # (place_weight falls to 0 over 18 m past a rect: 0.25 is ~13 m out)
	if stage > 0:
		area = area.grow(14.0 if stage < 3 else 34.0)
	var qs: Array = []
	for p: Dictionary in RealmLayout.PATHS:
		var pts: Array = p.pts
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg := a.distance_to(b)
			var t := 3.0
			while t < seg:
				var q := a.lerp(b, t / seg)
				t += 9.0
				if not area.has_point(q) or RealmLayout.place_weight(rd, q.x, q.y) < w_min:
					continue
				var dirv := (b - a) / seg
				var nrm := Vector2(-dirv.y, dirv.x)
				for off: float in [3.0, 8.0, 14.0, 20.0]:
					for sg: float in [1.0, -1.0]:
						qs.append(q + nrm * sg * (float(p.w) + off))
	# then the rest of the region, nearest its ways first
	var more: Array = []
	var z := area.position.y + 4.0
	while z < area.end.y - 4.0:
		var x := area.position.x + 4.0
		while x < area.end.x - 4.0:
			var q2 := Vector2(x, z)
			if RealmLayout.place_weight(rd, x, z) > w_min:
				more.append([way_d.call(q2), q2])
			x += 7.0
		z += 7.0
	more.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for m: Array in more:
		qs.append(m[1])
	# (a region with no room for the kind gives up soon; the last stage looks deeper in, past the ways' busy
	# verges: 19 Nov, the downs' 150 nearest spots all had a place on them and the Lost Fold went unbuilt)
	return qs.slice(0, 150 if stage < 3 else 450)


static func ctx(q: Vector2) -> String:
	if RealmLayout.path_dist(q) < 16.0:
		return "way"
	return "wood" if RealmLayout.biome_at(q.x, q.y) == "oldforest" else "open"
