extends RefCounted
## THE HERMIT CACHES (the world pass: reasons to leave the road): sixteen small places, 12 m or more off every way and 45 m
## apart, each marked by a pole 7 m tall with a lit lantern at its head (a warm star over the heath that nobody put on a map:
## its glass and a halo stay lit to the horizon while the place itself fades at 150 m) and holding a chest. Three kinds,
## rotated round the Realm:
##   - the lean-to camp: a plank shelter against a stone, a bedroll, a hearth ring with a small fire, a chest
##   - the cell: a four-walled stone cell with a door and a slit window lit from within, an altar slab, a chest
##   - the stone ring: five menhirs round a capstone table with a fire on it, a chest outside the ring
## Chests are iron tier (they roll gear) and hold ash, iron and now and then a relic fragment: worth the walk.
## Each place is its own kit (it culls on its own; its meshes fade out at 150 m, its lantern does not), reserves its ground and
## is a discovery (world_poi). Found by sampling open, flat, dry ground clear of the ways, the towns, the settled regions and
## every site (_ok).

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")
const COUNT := 16
const SELF := "res://core/world/realm/wonders/r39/hermit_caches.gd"

static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	# the search is stored (wonder_plan.gd): a warm boot builds the places the last one picked
	var pk := Plan.key("hermit_caches", SELF)
	var stored: Variant = Plan.load_plan(pk, SELF)
	if stored is Dictionary:
		var sd: Dictionary = stored
		var spots: Array = sd.spots
		for si in spots.size():
			var sp: Array = spots[si]
			var sc: Vector2 = sp[0]
			var lvl := float(sp[1])
			WorldLanes.register_terrace("wonder_hermit_%d" % si, sc, 8.0, lvl)
			_cache(root, si, sc, lvl)
		print(String(sd.log))
		return
	var picks: Array = []
	var cands := WK.grid(9100, 24.0, 20.0)
	var t := {}
	var placed := 0
	var tried := 0
	for c: Vector2 in cands:
		if placed >= COUNT:
			break
		tried += 1
		if not _ok(c, t):
			continue
		var sp := WK.span(c, Vector2(7.0, 7.0), 0.0)
		if sp.x == INF:
			WK.rej(t, "span")
			continue
		# (30 Nov, MAP-27: the floor sits at the middle of the span, so a hillside over 0.8 m left cache 3's floor 45 cm and
		# more under the ground at 14 samples; such a spot is refused)
		if sp.y - sp.x > 0.8:
			WK.rej(t, "slope")
			continue
		picks.append([c, (sp.x + sp.y) * 0.5])
		WorldLanes.register_terrace("wonder_hermit_%d" % placed, c, 8.0, (sp.x + sp.y) * 0.5)
		_cache(root, placed, c, (sp.x + sp.y) * 0.5)
		_placed_pts.append(c)
		placed += 1
	var line := "WONDER hermit_caches: %d of %d placed (%d of %d candidates tried); rejected: %s" % [placed, COUNT, tried, cands.size(), WK.rejected(t)]
	print(line)
	Plan.save_plan(pk, SELF, {"spots": picks, "log": line})


## Cheap clearance: in the Realm, 12 m or more from the nearest way, 45 m from another cache, out of the towns and the settled
## regions, clear of every site.
func _ok(c: Vector2, t: Dictionary) -> bool:
	if WK.in_town(c, 20.0):
		return WK.rej(t, "town")
	if RealmLayout.path_dist(c) < 12.0:
		return WK.rej(t, "way")
	for q: Vector2 in _placed_pts:
		if q.distance_to(c) < 45.0:
			return WK.rej(t, "spacing")
	if WK.region_at(c) in ["hearth", "summit", "rift", "ossuary", "henge"]:
		return WK.rej(t, "region")
	if WK.site_hit(Rect2(c - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 1.0):
		return WK.rej(t, "site")
	return true


var _placed_pts: Array[Vector2] = []


func _cache(root: Node, i: int, p: Vector2, level: float) -> void:
	var k := WK.new()
	k.setup(root, "HermitCache%d" % i, 9100 + i)
	var reg := WK.region_at(p)
	k.poi("hermit_cache_%d" % i, "A Hermit's Place", "a lantern on a pole, a long way from any road", reg if reg != "" else "road")
	var g := level
	var lo := level - 1.0
	var yaw := float((i * 2654435761) % 628) / 100.0
	var b := Basis(Vector3.UP, yaw)
	var c := Vector3(p.x, g, p.y)
	var kind := i % 3
	if not k.cached(WK.fp(SELF, [c, i, level, WK.tsig(p, 7.0)])):
		# the pad, the pole and its crook, and each kind's shelter are modelled glbs (hermit_<kind>.glb, tools/blender/wonder_hermit.py,
		# placed below); the kit lays the same blocks with its visual off (their collision as before)
		k.kit.visual = false
		# the footing: a stone pad under everything
		k.kit.box("stone", Vector3(c.x, (lo - 0.8 + g + 0.12) * 0.5, c.z), Vector3(9.0, g + 0.12 - (lo - 0.8), 9.0), b, true, 0.86)
		var rx := b * Vector3(1.0, 0.0, 0.0)
		var rz := b * Vector3(0.0, 0.0, 1.0)
		# the pole and its lantern: the hook
		var pole := c + rx * 3.4 - rz * 3.2
		k.tube("wood_big", pole, pole + Vector3.UP * 7.2, 0.2, 0.14, 6, true, 0.7)
		k.beam("wood_big", pole + Vector3.UP * 6.9, pole + Vector3.UP * 6.9 + rx * -1.1, 0.12, 0.12, false, 0.7)
		k.kit.box("iron", pole + rx * -1.1 + Vector3.UP * 6.7, Vector3(0.04, 0.3, 0.04), Basis.IDENTITY, false, 0.6)
		k.kit.visual = true
		k.kit.lantern(pole + rx * -1.1 + Vector3.UP * 6.35, Vector3(0.36, 0.5, 0.36), b)
		k.lamp(pole + rx * -1.1 + Vector3.UP * 6.3, Color(1.0, 0.68, 0.38), 1.6, 12.0)
		k.glow(pole + rx * -1.1 + Vector3.UP * 6.35, 0.9)      # the star seen from the road (a halo, unranged with the glass)
		var loot := {"grave_ash": 10 + i, "grave_iron": 1 + (i % 2)}
		if i % 4 == 3:
			loot["relic_fragment"] = 1
		k.kit.visual = false
		match kind:
			0:
				# lean-to: a pitched shed of planks against the back, a bedroll, a hearth ring with a fire
				k.kit.box("wood_big", c + rz * -2.4 + Vector3.UP * 1.0, Vector3(5.0, 2.2, 0.25), b, true, 0.92)
				for s: float in [-1.0, 1.0]:
					k.kit.box("wood_big", c + rz * -1.2 + rx * (s * 2.4) + Vector3.UP * 0.9, Vector3(0.25, 1.8, 2.4), b, true, 0.92)
				k.kit.box("wood_big", c + rz * -1.2 + Vector3.UP * 2.1, Vector3(5.4, 0.2, 3.2), Basis(rx, 0.28) * b, true, 0.86)
				k.kit.box("wood_big", c + rz * -1.0 + rx * -0.9 + Vector3.UP * 0.2, Vector3(1.4, 0.2, 2.4), b, false, 0.78)
				for q in 8:
					var a := TAU * float(q) / 8.0
					k.kit.box("stone", c + rz * 1.6 + Vector3(cos(a) * 0.9, 0.12, sin(a) * 0.9), Vector3(0.4, 0.3, 0.34), Basis(Vector3.UP, a), false, 0.82)
				k.kit.visual = true
				k.fire(c + rz * 1.6 + Vector3.UP * 0.2, 0.7, 1.6)
				k.chest("hermit_%d" % i, "iron", c + rz * -1.6 + rx * 1.4 + Vector3.UP * 0.12, yaw, loot)
			1:
				# the cell: four walls (the south one with a door gap), a roof slab, a lit slit, an altar, a chest
				k.kit.box("brick_big", c + rz * -2.2 + Vector3.UP * 1.5, Vector3(4.6, 3.0, 0.5), b, true, 0.96)
				for s: float in [-1.0, 1.0]:
					k.kit.box("brick_big", c + rx * (s * 2.05) + Vector3.UP * 1.5, Vector3(0.5, 3.0, 4.4), b, true, 0.96)
					k.kit.box("brick_big", c + rz * 2.2 + rx * (s * 1.5) + Vector3.UP * 1.5, Vector3(1.6, 3.0, 0.5), b, true, 0.96)
				k.kit.box("brick_big", c + rz * 2.2 + Vector3.UP * 2.7, Vector3(1.6, 0.7, 0.5), b, true, 0.94)
				k.kit.box("stone_big", c + Vector3.UP * 3.2, Vector3(5.2, 0.5, 5.0), b, true, 0.9)
				k.kit.box("stone_big", c + rz * -1.2 + Vector3.UP * 0.45, Vector3(1.8, 0.9, 0.9), b, true, 0.94)
				k.kit.visual = true
				k.window(c + rz * -1.94 + Vector3.UP * 1.3, rx, rz, 0.5, 1.2)
				k.lamp(c + Vector3.UP * 1.8, Color(1.0, 0.66, 0.36), 1.2, 7.0)
				k.kit.candle_cluster(c + rz * -1.2 + Vector3.UP * 0.9, 4, 0.2, k.rng)
				k.chest("hermit_%d" % i, "iron", c + rx * 1.2 + rz * -0.6 + Vector3.UP * 0.12, yaw + PI * 0.5, loot)
			_:
				# the ring: five menhirs, a capstone table with the fire on it, a chest between two of them, on the pad
				for q in 5:
					var a := TAU * float(q) / 5.0 + 0.3
					var mp := c + b * Vector3(cos(a) * 3.0, 0.0, sin(a) * 3.0)      # (in the ring's own frame, as the model has them)
					k.kit.box("stone_big", mp + Vector3.UP * 2.0, Vector3(1.0, 4.0 + 0.5 * float(q % 3), 0.8), b * Basis(Vector3.UP, -a - PI * 0.5) * Basis(Vector3.RIGHT, 0.05 * float(q - 2)), true, 0.92)
				k.kit.box("stone_big", c + rx * 0.0 + Vector3.UP * 0.45, Vector3(2.6, 0.9, 2.6), b, true, 0.9)
				k.kit.visual = true
				k.fire(c + Vector3.UP * 1.0, 0.9, 1.8)
				k.chest("hermit_%d" % i, "iron", c + rx * 3.9 + Vector3.UP * 0.12, yaw, loot)
		# secondary forms: stores, rope, rubble, a bedroll or cairn, strands on the pole
		# (the pad is 9.5 m across and stands 0.12 m over the ground: what lies on the ground lies clear of it)
		Dress.rubble(k, c + rx * -6.6 + rz * 1.5, 1.6, 9, "stone")
		Dress.barrel(k, c + rx * -3.4 + rz * -2.6, yaw, 0.95)
		Dress.crate(k, c + rx * -2.4 + rz * 5.5, yaw + 0.5, 0.75)
		if kind != 2:                                       # to the lean-to's roof or the cell's wall (the ring has neither there)
			Dress.rope(k, pole + Vector3.UP * 5.0, c + rx * 0.5 + rz * -2.4 + Vector3.UP * 2.2, 0.7, 0.05)
		Dress.strands(k, pole + Vector3.UP * 6.8, pole + Vector3.UP * 6.8 + rx * -1.1, 3, 1.2)
		if kind != 0:
			Dress.camp(k, c + rx * 1.2 + rz * 6.6, yaw, false, kind == 1)       # (the stone ring has its own hearth: no second ring beside it)
	k.model(["hermit_leanto.glb", "hermit_cell.glb", "hermit_ring.glb"][kind], Transform3D(b, c))
	k.commit(150.0)
