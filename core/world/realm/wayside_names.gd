extends RefCounted
## What a wayside place is given once it is planned (split out of realm_wayside.gd): its writing, its box, the ground's context.
## Static; load by path.

const Themes := preload("res://core/world/realm/wayside_themes.gd")
const Kit := preload("res://core/world/realm/wayside_kit.gd")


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
	var q := Kit._free_at(v.geo as Array, Vector2(r * 0.45, -r * 0.8), 0.55)      # (30 Nov sweep: clear of the place's pieces)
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


static func ctx(q: Vector2) -> String:
	if RealmLayout.path_dist(q) < 16.0:
		return "way"
	return "wood" if RealmLayout.biome_at(q.x, q.y) == "oldforest" else "open"
