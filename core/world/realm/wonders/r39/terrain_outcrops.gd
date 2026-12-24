extends RefCounted
## THE OUTCROPS (the world pass): where the benches (terrain_benches.gd) and the land's own scarps rise steeply, strata
## of stone break the slope: stratified cliff faces (RockKit.cliff: cached, LOD'd, convex collision) 5-9 m wide and
## 3-6 m high, turned to face down the hill, stood along the steep ground of the Far Reaches (outside the old Marches).
## Up to MAX, the steepest cells of a 14 m jittered grid over the whole Realm (RealmLayout.BOUNDS) where the slope is 0.2-1.4
## (11-54 degrees), dry, 12 m off every way, 12 m apart and outside every registered site; style by the region's biome (ash,
## mossy in the woods and fens, granite elsewhere). Each face sits on the lowest ground under its footprint and fades out at
## 150 m. A few sizes and eight variants, picked apart by place, so the meshes are shared (and cached on disk).
## (30 Nov, the assets audit: the grid was the old Realm's x -346..360, z -138..390, so the spread Far Reaches, where the
## Falling Mountain, the Sleeper and the Hollow King stand, never got a scarp face.)

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")
const SELF := "res://core/world/realm/wonders/r39/terrain_outcrops.gd"
const MAX := 150
const SIZES := [Vector3(6.0, 3.6, 2.4), Vector3(7.5, 4.8, 2.8), Vector3(9.0, 6.0, 3.2), Vector3(5.0, 3.0, 2.0)]


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var host := Node3D.new()
	host.name = "Outcrops"
	root.add_child(host)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var biome := {}
	for reg: Dictionary in RealmLayout.REGIONS:
		biome[String(reg.id)] = String(reg.get("biome", ""))
	var groups := {}                                  ## mesh -> {cell -> [Transform3D]}: one MultiMesh per (mesh, 96 m cell), not a draw per rock
	var picks: Array = []                             ## [slope, point, dx, dz] of every face placed, steepest first: the stored search (wonder_plan.gd)
	var ncand := 0
	var pk := Plan.key("terrain_outcrops", SELF, ["res://core/world/realm/rock_kit.gd"])
	var stored: Variant = Plan.load_plan(pk, SELF)
	if stored is Dictionary:
		picks = (stored as Dictionary).picks
		ncand = int((stored as Dictionary).ncand)
	else:
		ncand = _search(rng, picks)
		Plan.save_plan(pk, SELF, {"picks": picks, "ncand": ncand})
	var placed := 0
	for e: Array in picks:
		var p: Vector2 = e[1]
		var down := Vector2(-float(e[2]), -float(e[3])).normalized()
		var reg2 := WK.region_at(p)
		var bio: String = String(biome.get(reg2, ""))
		var style := "ash" if bio == "ash" else ("mossy" if bio in ["oldforest", "fen"] else "granite")
		# size and variant picked apart (by place): 4 x 8 faces, not the 8 a shared index gave
		var hv := absi(hash(Vector2i(roundi(p.x), roundi(p.y))))
		var sz: Vector3 = SIZES[hv % SIZES.size()]
		var mesh := RockKit.cliff((hv >> 4) % 8, sz, style)
		var b := Basis(Vector3.UP, atan2(down.x, down.y))
		# the face's foot on the LOWEST ground under its footprint (on a 1.4 slope a centre sample left the downhill edge 1.7 m up)
		var low := WK.h(p.x, p.y)
		for q: Vector3 in [Vector3(-0.5, 0.0, 0.5), Vector3(0.5, 0.0, 0.5), Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5), Vector3(0.0, 0.0, 0.5)]:
			var g := b * Vector3(q.x * sz.x, 0.0, q.z * sz.z)
			low = minf(low, WK.h(p.x + g.x, p.y + g.z))
		var xf := Transform3D(b, Vector3(p.x, low - 0.3, p.y))
		_add(host, mesh, xf, groups)
		WK.claim(p, maxf(sz.x, sz.z) * 0.5 + 0.5)          # what is built after this keeps off the rock (a stair ran straight through one)
		placed += 1
	for mesh: Mesh in groups:
		for cell: Vector2i in (groups[mesh] as Dictionary):
			var xs: Array = (groups[mesh] as Dictionary)[cell]
			var mmi := OssKit.multimesh(mesh, xs, null, true)
			mmi.name = "Outcrops_%d_%d" % [cell.x, cell.y]
			mmi.material_override = null
			mmi.visibility_range_end = 150.0
			mmi.visibility_range_end_margin = 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			host.add_child(mmi)
	print("WONDER terrain_outcrops: %d scarp faces from %d steep cells" % [placed, ncand])


## The steepest dry cells of the Far Reaches, 12 m apart and off every way and site: fills `picks` with [slope, point, dx, dz]; returns how many steep cells there were.
func _search(rng: RandomNumberGenerator, picks: Array) -> int:
	var mb := RealmReaches.MARCH_BOUNDS
	var bd := RealmLayout.BOUNDS.grow(-12.0)
	# one pass over a 14 m grid of the whole Realm (about 4,600 cells, four height reads each, the old valley and the Marches
	# skipped): the steepest MAX cells, 12 m apart
	var cand: Array = []
	var gz := bd.position.y
	while gz < bd.end.y:
		var gx := bd.position.x - 14.0
		while gx < bd.end.x - 14.0:
			gx += 14.0
			var p := Vector2(gx + rng.randf() * 10.0, gz + rng.randf() * 10.0)
			if mb.has_point(p) or not bd.has_point(p) or WK.wet(p.x, p.y) or WK.in_town(p, 30.0) or RealmLayout.OLD_BOUNDS.grow(10.0).has_point(p):
				continue
			var gxv := (WK.h(p.x + 4.0, p.y) - WK.h(p.x - 4.0, p.y)) / 8.0
			var gzv := (WK.h(p.x, p.y + 4.0) - WK.h(p.x, p.y - 4.0)) / 8.0
			var sl := sqrt(gxv * gxv + gzv * gzv)
			if sl >= 0.2 and sl <= 1.4:
				cand.append([sl, p, gxv, gzv])
		gz += 14.0
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var kept: Array[Vector2] = []
	for e: Array in cand:
		if picks.size() >= MAX:
			break
		var p: Vector2 = e[1]
		var close := false
		for q: Vector2 in kept:
			if q.distance_squared_to(p) < 144.0:
				close = true
				break
		if close or RealmLayout.path_dist(p) < 12.0 or WK.site_hit(Rect2(p - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), 5.0):
			continue
		kept.append(p)
		picks.append(e)
	return cand.size()


## A rock: its collision body now (a convex shape on the WORLD layer, no mesh), its picture into the (mesh, cell) group.
func _add(host: Node3D, mesh: Mesh, xf: Transform3D, groups: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "OutcropBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = RockKit.collision_shape(mesh)
	body.add_child(cs)
	host.add_child(body)
	body.transform = xf
	if not groups.has(mesh):
		groups[mesh] = {}
	var cell := Vector2i(floori(xf.origin.x / 96.0), floori(xf.origin.z / 96.0))
	if not (groups[mesh] as Dictionary).has(cell):
		(groups[mesh] as Dictionary)[cell] = []
	((groups[mesh] as Dictionary)[cell] as Array).append(xf)
