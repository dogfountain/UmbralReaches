extends RefCounted
## The rim of the Ashen Rift, where the rift_rim path comes up from Lastlight to the Crossing (the far north-east: Endgame): the
## Last Bell (a great bronze bell off the Stair, cracked, lying on its lip in the ash, its yoke
## broken and its tongue torn out) and the Hierarch's third edict on a stele, cut the morning of
## the Night. Kept off the rift itself (z > -11), the path and every site.

const LK := preload("res://core/world/realm/lore/lore_kit.gd")


static func build(parent: Node) -> void:
	var L: RefCounted = LK.begin(parent, "RiftRim", 2020)
	var k: OssKit = L.k
	var ba: Vector3 = L.spot_any("rim_bell", [Vector2(-7.0, -3.0) + Endgame.O2, Vector2(7.5, -3.5) + Endgame.O2, Vector2(-7.5, 3.0) + Endgame.O2, Vector2(8.0, 2.0) + Endgame.O2, Vector2(-9.0, -7.0) + Endgame.O2], 2.0, 0.4)
	if ba != Vector3.INF:
		var yaw := atan2(-ba.x, 0.0) + 0.6
		var b := Basis(Vector3.UP, yaw)
		# the bell, tipped on its side: a flared bronze profile, mouth toward the path
		var bell := _great_bell()
		var lie := b * Basis(Vector3.BACK, PI * 0.5 - 0.12)
		var bxf := Transform3D(lie, ba + Vector3.UP * 0.58 + b * Vector3(0.0, 0, 0))
		LK.organic(k, "lore_bronze", bell, bxf, false)
		LK.col_box(k, ba + Vector3.UP * 0.55, Vector3(1.4, 1.1, 1.4), b)
		# the crack, a dark seam down the waist; ash drifted against it
		k.box("dark", bxf * Vector3(0.0, 0.55, -0.56), Vector3(0.05, 0.75, 0.04), lie * Basis(Vector3.BACK, 0.25), false, 0.1)
		L.rubble(L.p, ba + b * Vector3(-0.8, 0, 0.9), 1.0, 7, "lore_rock")
		# the broken yoke (headstock) beside it
		k.box("lore_char", ba + b * Vector3(1.6, 0.18, -0.6), Vector3(1.9, 0.3, 0.32), b * Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.1), true, 0.6)
		k.box("iron", ba + b * Vector3(1.3, 0.36, -0.4), Vector3(0.5, 0.06, 0.08), b * Basis(Vector3.UP, 0.5), false, 0.6)
		k.candle_cluster(ba + b * Vector3(-0.2, 0.0, -1.1), 3, 0.15, L.rng)
		L.scrap("rim_bell", ba + b * Vector3(-0.4, 0.3, -1.8), ba + Vector3.UP * 1.1)
	var ea: Vector3 = L.spot_any("rim_edict", [Vector2(-6.0, 9.0) + Endgame.O2, Vector2(6.5, -1.0) + Endgame.O2, Vector2(-6.5, 13.0) + Endgame.O2, Vector2(6.5, 12.0) + Endgame.O2], 0.9, 0.4)
	if ea != Vector3.INF:
		var d := Vector2(Endgame.O.x, ea.z) - Vector2(ea.x, ea.z)
		var fp: Vector3 = L.stele(ea, atan2(-d.x, -d.y), 2.3)
		L.scrap("rim_edict_3", ea + Vector3(signf(Endgame.O.x - ea.x) * 1.3, 0.3, 0.0), fp + Vector3.UP * 0.5)
	L.finish()
	L.note("The Rift's Rim", Endgame.O)
	_three(parent)


## A great bell, its mouth at y 0 and its crown loop at 1.5.
static func _great_bell() -> ArrayMesh:
	return LK.pooled("great_bell", func() -> ArrayMesh:
		var cm := CreatureMesh.new(88)
		cm.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0.5, 0), Vector3(0, 0.95, 0), Vector3(0, 1.2, 0), Vector3(0, 1.3, 0)]),
			PackedFloat32Array([0.78, 0.72, 0.6, 0.52, 0.42, 0.18]), 20, Color(1, 1, 1), 0.0, 0.02)
		cm.tube(PackedVector3Array([Vector3(0, 0.02, 0), Vector3(0, 0.1, 0)]), PackedFloat32Array([0.8, 0.79]), 20, Color(0.8, 0.8, 0.8), 0.0, 0.0)   # sound bow
		cm.tube(PackedVector3Array([Vector3(0, 0.62, 0), Vector3(0, 0.68, 0)]), PackedFloat32Array([0.58, 0.575]), 20, Color(0.85, 0.85, 0.85), 0.0, 0.0)   # band
		cm.tube(PackedVector3Array([Vector3(-0.16, 1.28, 0), Vector3(0, 1.5, 0), Vector3(0.16, 1.28, 0)]), PackedFloat32Array([0.06, 0.06, 0.06]), 6, Color(0.8, 0.8, 0.8), 0.0, 0.0)   # crown loop
		return cm.commit())


## The Order's three watch-bells on the Crowns' rim, Laud, Vigil and Ascent (the largest), and the one that fell between them:
## the task The Rim's Three (core/story/quest_chains_regions2.gd) walks from frame to frame. [site, where, scale]; its places are
## read back from these sites by name.
const THREE := [
	["rim_laud", [Vector2(-90.0, -206.5), Vector2(-92.0, -205.5), Vector2(-88.0, -203.5)], 1.0],
	["rim_vigil", [Vector2(-29.0, -202.5), Vector2(-26.0, -201.5), Vector2(-33.0, -201.5), Vector2(-29.0, -194.5), Vector2(-25.0, -195.0), Vector2(-22.0, -195.0), Vector2(-19.0, -198.0)], 1.0],      # (24 Dec: the land under the first three had grown too steep and Vigil was not built)
	["rim_fallen", [Vector2(82.5, -201.5), Vector2(80.5, -203.5), Vector2(85.5, -200.5)], 1.0],
	["rim_ascent", [Vector2(138.0, -196.5), Vector2(136.0, -195.5), Vector2(141.0, -195.5)], 1.2],
]


static func _three(parent: Node) -> void:
	var L: RefCounted = LK.begin(parent, "RimThree", 2021)
	var k: OssKit = L.k
	for d: Array in THREE:
		var at: Vector3 = L.spot_any(String(d[0]), d[1], 2.4, 0.6, 3.0)     # (room round the frame: no trunk in it)
		if at == Vector3.INF:
			continue
		var s: float = d[2]
		var b := Basis.IDENTITY                       # its face to the valley, south
		if String(d[0]) == "rim_fallen":
			# on its side in the heather, a stone under the lip; one leg of its frame still up, the beam down behind it
			LK.organic(k, "lore_bronze", _great_bell(), Transform3D(Basis(Vector3.BACK, PI * 0.5 - 0.16), at + Vector3(0.5, 0.6, 0.0)), false)
			LK.col_box(k, at + Vector3(-0.2, 0.6, 0.0), Vector3(1.4, 1.2, 1.4), b)
			L.stone(L.p, L.gv(at.x + 0.6, at.z + 0.5), Vector3(0.5, 0.35, 0.4), "lore_rock")
			k.box("iron", L.gv(at.x + 1.5, at.z - 0.9) + Vector3.UP * 0.7, Vector3(0.16, 2.6, 0.16), Basis(Vector3.BACK, 0.12), true, 0.6)
			k.box("iron", L.gv(at.x - 0.3, at.z - 1.2) + Vector3.UP * 0.1, Vector3(2.6, 0.18, 0.18), Basis(Vector3.UP, 0.2), true, 0.6)
			continue
		# an iron frame: two raked pairs of legs, each run down into the slope under it, a beam across, the bell on its yoke
		var top := 2.75 * s
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var foot := at + Vector3(sx * 1.2 * s, 0.0, sz * 0.8 * s)
				var up := (at + Vector3(sx * 1.2 * s, top, 0.0) - foot).normalized()
				var low := maxf(at.y - float(L.g(foot.x, foot.z)), 0.0) + 0.5
				var run := top / up.y + low / up.y
				k.box("iron", foot - up * (low / up.y) + up * (run * 0.5), Vector3(0.14, run, 0.14), Basis(Vector3.RIGHT, -sz * acos(up.y)), true, 0.6)
			k.box("iron", at + Vector3(sx * 1.2 * s, top * 0.42, 0.0), Vector3(0.08, 0.08, 1.0 * s), b, false, 0.6)
		k.box("iron", at + Vector3.UP * top, Vector3(2.8 * s, 0.18, 0.18), b, true, 0.6)
		k.box("iron", at + Vector3.UP * (top - 0.14), Vector3(0.7 * s, 0.14, 0.24), b, false, 0.5)
		var mouth := at + Vector3.UP * (top - 0.16 - 1.5 * s)
		LK.organic(k, "lore_bronze", _great_bell(), Transform3D(Basis.from_scale(Vector3.ONE * s), mouth), false)
		LK.col_box(k, mouth + Vector3.UP * 0.7 * s, Vector3(1.2, 1.4, 1.2) * s, b)
		k.box("iron", mouth + Vector3.UP * 0.1, Vector3(0.14, 0.42, 0.14) * s, b, false, 0.45)      # the clapper, showing at the mouth
	# the ringers' cairns, between Vigil and the fallen bell, a bell's width apart
	for i in 4:
		var c := Vector2(28.0 + 2.2 * float(i), -205.5 + 0.7 * float(i % 2))
		if L.spot("rim_cairn_%d" % i, L.gv(c.x, c.y), 0.6, 0.4):
			L.cairn(k, L.gv(c.x, c.y), 0.8)
	L.finish()
