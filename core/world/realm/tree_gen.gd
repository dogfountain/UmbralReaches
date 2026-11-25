extends RefCounted
## The Realm's plants by kind id (flora module, docs/REALM_PLAN.md). Every tree species and the grass, tall grass, heather, ferns,
## reeds, cattails, shrubs, brambles, gorse and dead scrub are modelled in Blender (tools/blender/flora/, art/models/flora/;
## docs/world_aaa/flora_blender.md): kind() hands those to FloraAssets, which returns the same dictionary with the GLB's meshes,
## LODs, impostor and collision. What is still built here: flowers, litter, moss, mushrooms, glowcaps, logs, stumps, roots, ash
## drifts, cinders, lilies and fallen scaffolding. No class_name:
##   const TreeGen := preload("res://core/world/realm/tree_gen.gd")
##   var k: Dictionary = TreeGen.kind("oak_2")
## A kind id is "<species>_<variant>" (variants are seeded, so the same id always gives the same
## plant). Returns {
##   solid: ArrayMesh or null   bark / wood / caps (opaque; give it LODs: MeshChunks.with_lods)
##   cards: ArrayMesh or null   alpha cards on the foliage atlas (NEVER LOD these: they collapse)
##   h: height, r: trunk radius at 1 m (collision; 0 = none), spread: crown radius,
##   tall: bool (a tree: cast shadows, collide) }
## The plant stands at the origin on y = 0; trunks and roots reach 0.6 m below so slopes never
## show a gap under them.
##
## Trunks and branches are swept tubes with parallel-transport frames, bark UVs (u around in
## whole texture tiles, v metres along), buttress fluting and root flare at the base, roots that
## dive into the soil, vertex colour for occlusion and moss. Leaves are clusters of crossed alpha
## cards (art/textures/realm_foliage_atlas.png, 4 x 4 cells) with baked crown normals and crown
## occlusion so a crown reads as a volume instead of a pile of planes.

const LEAF_MAT := "res://art/materials/realm_foliage.tres"
const GROUND_MAT := "res://art/materials/realm_foliage_ground.tres"
const BARK := {
	"oak": "res://art/materials/realm_foliage_bark_oak.tres",
	"pine": "res://art/materials/realm_foliage_bark_pine.tres",
	"birch": "res://art/materials/realm_foliage_bark_birch.tres",
	"dead": "res://art/materials/realm_foliage_bark_dead.tres",
}
const CAP_MAT := "res://art/materials/realm_foliage_cap.tres"
const GLOW_MAT := "res://art/materials/realm_foliage_glow.tres"
const EMBER_MAT := "res://art/materials/realm_foliage_ember.tres"     ## r34 flora: cinders in the ash

## atlas cells (tools/gen_realm_foliage.gd)
const C_OAK := 0
const C_BIRCH := 1
const C_PINE := 2
const C_WILLOW := 3
const C_SHRUB := 4
const C_BRAMBLE := 5
const C_FERN := 6
const C_GRASS := 7
const C_FLOWERS := 8
const C_HEATHER := 9
const C_REEDS := 10
const C_CATTAIL := 11
const C_TWIGS := 12
const C_LITTER := 13
const C_MOSS := 14
const C_HANG := 15

## species -> variant count
## (the trees, grass, tall grass, heather, ferns, reeds, cattails, shrubs, brambles, gorse and dead scrub are modelled in Blender:
## FloraAssets.TREES / GROUND count their variants)
const VARIANTS := {
	"flowers": 4, "litter": 1, "moss": 1, "mushroom": 3, "glowcap": 1,
	"log": 3, "stump": 3, "roots": 1,
	"ashdrift": 1, "cinders": 1, "lily": 1, "scaffold": 2,
}

static var _cache := {}


const GenCache := preload("res://core/world/realm/gen_cache.gd")
const FloraAssets := preload("res://core/world/realm/flora/flora_assets.gd")
const SELF := "res://core/world/realm/tree_gen.gd"

static func kind(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	if FloraAssets.owns(id):
		# modelled in Blender (docs/world_aaa/flora_blender.md): the GLB's meshes, LODs, impostor and collision capsules
		var tb := Time.get_ticks_usec()
		var bd := FloraAssets.kind(id)
		_cache[id] = bd
		Realm.prof_add("gen: flora glb", tb)
		return bd
	var tp := Time.get_ticks_usec()
	var disk: Variant = GenCache.load_var("tree|" + id, SELF)
	if disk is Dictionary:
		var dd: Dictionary = (disk as Dictionary).duplicate()
		dd.solid = GenCache.load_mesh("tree|solid|" + id, SELF) if dd.get("has_solid", false) else null
		dd.cards = GenCache.load_mesh("tree|cards|" + id, SELF) if dd.get("has_cards", false) else null
		if (dd.solid != null or not dd.get("has_solid", false)) and (dd.cards != null or not dd.get("has_cards", false)):
			_cache[id] = dd
			Realm.prof_add("gen: trees (disk)", tp)
			return dd
	var base := id
	var cut := base.rfind("_")
	var sp := base.substr(0, cut)
	var v := int(base.substr(cut + 1))
	var g := Gen.new(sp.hash() % 100000 + v * 7919)
	g.species = sp
	g.variant = v
	var d: Dictionary = g.call("make_" + sp, v)
	_cache[id] = d
	var meta := {}
	for k in d:
		if k != "solid" and k != "cards":
			meta[k] = d[k]
	meta.has_solid = d.solid != null
	meta.has_cards = d.cards != null
	if d.solid != null:
		GenCache.save_mesh("tree|solid|" + id, SELF, d.solid)
	if d.cards != null:
		GenCache.save_mesh("tree|cards|" + id, SELF, d.cards)
	GenCache.save_var("tree|" + id, SELF, meta)
	Realm.prof_add("gen: trees", tp)
	return d


## "<id>@far": the tree's far mesh (a Blender tree's LOD2: trunk and limbs, a sixth of its cards, larger). RealmFlora swaps to it
## by visibility range per chunk (a LOD for the cards that cannot collapse them); a Blender tree also has LOD1 and an impostor
## (FloraAssets, flora_emit.gd). Every species with a GLB.
static var FAR: Array = FloraAssets.TREES.keys().filter(func(sp: String) -> bool: return FloraAssets.has(sp))


static func ids(species: String) -> Array[String]:
	var out: Array[String] = []
	var n := FloraAssets.variants(species) if FloraAssets.has(species) else int(VARIANTS.get(species, 0))
	for v in n:
		out.append("%s_%d" % [species, v])
	return out


const Surf := preload("res://core/world/realm/tree_surf.gd")
const TreeBark := preload("res://core/world/realm/tree_bark.gd")     # baked bark detail (bark rev 1: bump this number when tree_bark.gd changes, it re-keys the cache)


class Gen:
	var rng := RandomNumberGenerator.new()
	var wood := Surf.new()
	var glow := Surf.new()
	var leaf := Surf.new()
	var tile := 1.4                  # bark tile size, metres
	var moss := 0.0                  # moss on up-facing bark and the base
	var bark_col := Color.WHITE
	var char_amt := 0.0              # blackened bark
	var h := 0.0
	var trunk_r := 0.0
	var species := ""
	var variant := 0
	var glow_mat := GLOW_MAT
	var _seed := 0.0
	var _wood_tubes: Array = []      # [pts, radii, flute, flute_h]: every wood tube swept, for the body (done(): "col")

	func _init(s: int) -> void:
		rng.seed = s
		_seed = float(s % 1000) * 0.137

	# --- noise -------------------------------------------------------------------------------
	func _hash(p: Vector3) -> float:
		var x := sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7 + _seed) * 43758.5453
		return x - floorf(x)

	func noise(p: Vector3) -> float:
		var i := p.floor()
		var f := p - i
		f = f * f * (Vector3(3, 3, 3) - f * 2.0)
		var a := lerpf(lerpf(_hash(i), _hash(i + Vector3(1, 0, 0)), f.x), lerpf(_hash(i + Vector3(0, 1, 0)), _hash(i + Vector3(1, 1, 0)), f.x), f.y)
		var b := lerpf(lerpf(_hash(i + Vector3(0, 0, 1)), _hash(i + Vector3(1, 0, 1)), f.x), lerpf(_hash(i + Vector3(0, 1, 1)), _hash(i + Vector3(1, 1, 1)), f.x), f.y)
		return lerpf(a, b, f.z)

	func rvec() -> Vector3:
		return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))

	# --- tubes -------------------------------------------------------------------------------
	## Sweep a ring along pts. opts: flute (amp), flute_n, flute_h, lumps, cap (close the far end
	## with a wood disc), cap0 (close the start), surf (Surf), col (Color)
	func tube(pts: PackedVector3Array, radii: PackedFloat32Array, sides: int, opts := {}) -> void:
		var s: Surf = opts.get("surf", wood)
		if s == wood:
			_wood_tubes.append([pts, radii, float(opts.get("flute", 0.0)), float(opts.get("flute_h", 1.5))])
		var base_col: Color = opts.get("col", bark_col)
		var flute: float = opts.get("flute", 0.0)
		var flute_n: int = opts.get("flute_n", 7)
		var flute_h: float = opts.get("flute_h", 1.5)
		var lumps: float = opts.get("lumps", 0.08)
		var np := pts.size()
		var tans: Array[Vector3] = []
		for k in np:
			tans.append((pts[mini(k + 1, np - 1)] - pts[maxi(k - 1, 0)]).normalized())
		var refv := Vector3.FORWARD if absf(tans[0].dot(Vector3.UP)) > 0.9 else Vector3.UP
		var nrm := tans[0].cross(refv).normalized()
		var circ := maxi(1, roundi(TAU * radii[0] / tile))
		var start := s.v.size()
		var along := 0.0
		var y0 := pts[0].y
		var fphase := rng.randf() * TAU
		var bk := bool(opts.get("bark", false)) and radii[0] >= 0.15
		var bst := TreeBark.style_of(species, variant)
		for k in np:
			if k > 0:
				var axis := tans[k - 1].cross(tans[k])
				if axis.length_squared() > 1e-10:
					nrm = nrm.rotated(axis.normalized(), tans[k - 1].angle_to(tans[k]))
				along += pts[k].distance_to(pts[k - 1])
			var bin := tans[k].cross(nrm).normalized()
			var hb := pts[k].y - y0
			for j in sides + 1:
				var a := TAU * float(j) / float(sides)
				var d := (nrm * cos(a) + bin * sin(a)).normalized()
				var r := radii[k]
				if flute > 0.0:
					var fl := exp(-maxf(hb, 0.0) / flute_h)
					r *= 1.0 + flute * fl * (pow(maxf(sin(a * flute_n + fphase), 0.0), 2.0) - 0.25)
				r *= 1.0 + lumps * (noise(pts[k] * 2.3 + d * 1.3) - 0.5) * 2.0
				var q := Vector4(1.0, 0.0, 1.0, 0.0)
				if bk:
					q = TreeBark.detail(bst, a, along, fphase, noise(pts[k] * 0.9 + d * 0.5 + Vector3(7, 3, 1)), noise(Vector3(cos(a) * 1.3 + fphase, sin(a) * 1.3, along * 0.35)))
					r *= q.x
				var p := pts[k] + d * r
				var col := Color(base_col.r * q.z, base_col.g * q.z, base_col.b * q.z)
				# occlusion near the ground and in crotches, moss on the up side and the base
				var ao := clampf(0.55 + p.y * 0.25, 0.55, 1.0)
				var m := clampf(moss * (smoothstep(0.1, 0.7, d.y) * 0.8 + exp(-maxf(p.y, 0.0) / 1.4)), 0.0, 1.0)
				m *= 0.6 + 0.4 * noise(p * 1.7)
				col = Color(col.r * ao, col.g * ao, col.b * ao).lerp(Color(col.r * 0.42, col.g * 0.78, col.b * 0.5), m)
				if char_amt > 0.0:
					col = col.lerp(Color(0.12, 0.11, 0.11), char_amt * (0.6 + 0.4 * noise(p * 3.0)))
				if q.w > 0.0:
					col = col.lerp(TreeBark.tint(bst), q.w)
				var tg := (-nrm * sin(a) + bin * cos(a)).normalized()
				s.add(p, (d - tg * q.y).normalized() if bk else d, Vector2(float(j) / float(sides) * circ, along / tile), col, Vector2.ZERO, tg)
		for k in np - 1:
			for j in sides:
				var a0 := start + k * (sides + 1) + j
				var b0 := a0 + sides + 1
				# Godot front faces are clockwise seen from outside
				s.tri(a0, b0, a0 + 1)
				s.tri(a0 + 1, b0, b0 + 1)
		if opts.get("cap", false):
			_cap(s, start + (np - 1) * (sides + 1), sides, pts[np - 1], tans[np - 1])
		if opts.get("cap0", false):
			_cap(s, start, sides, pts[0], -tans[0])

	## Close a ring with a disc of end grain (lighter wood, rings in vertex colour).
	func _cap(s: Surf, ring: int, sides: int, centre: Vector3, out: Vector3) -> void:
		var wc := Color(0.55, 0.5, 0.45) if char_amt <= 0.0 else Color(0.1, 0.09, 0.09)
		var c := s.add(centre + out * 0.04, out, Vector2(0.5, 0.5), wc * 0.8)
		var first := s.v.size()
		for j in sides + 1:
			var p := s.v[ring + j]
			var rr := p.distance_to(centre)
			s.add(p, out, Vector2(0.5, 0.5) + Vector2(cos(TAU * j / sides), sin(TAU * j / sides)) * 0.5, wc * (0.7 + 0.3 * sin(rr * 40.0)))
		for j in sides:
			# winding: the disc faces `out`
			var a := first + j
			var b := first + j + 1
			var face := (s.v[a] - s.v[c]).cross(s.v[b] - s.v[c])
			if face.dot(out) > 0.0:
				s.tri(c, b, a)
			else:
				s.tri(c, a, b)

	## A branch path: start, initial dir, length, gravitropism (+up/-down per metre), wiggle.
	func path(start: Vector3, dir: Vector3, length: float, seg: float, up: float, wig: float) -> PackedVector3Array:
		var n := clampi(int(length / seg) + 1, 2, 24)
		var pts := PackedVector3Array([start])
		var d := dir.normalized()
		var p := start
		var step := length / float(n)
		for k in n:
			d = (d + Vector3.UP * up * step + rvec() * wig * step).normalized()
			if p.y < 1.2 and d.y < 0.1:
				d = (d + Vector3.UP * 0.4).normalized()
			p += d * step
			pts.append(p)
		return pts

	func radii_for(pts: PackedVector3Array, r0: float, r1: float) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var total := 0.0
		for k in range(1, pts.size()):
			total += pts[k].distance_to(pts[k - 1])
		var acc := 0.0
		for k in pts.size():
			if k > 0:
				acc += pts[k].distance_to(pts[k - 1])
			var t := acc / maxf(total, 0.001)
			out.append(lerpf(r0, r1, pow(t, 0.85)))
		return out

	func at(pts: PackedVector3Array, t: float) -> Array:
		var f := clampf(t, 0.0, 1.0) * float(pts.size() - 1)
		var k := mini(int(f), pts.size() - 2)
		var p := pts[k].lerp(pts[k + 1], f - float(k))
		return [p, (pts[k + 1] - pts[k]).normalized()]

	## Roots flaring from the trunk base and diving into the soil.
	func roots(n: int, r: float, reach: float) -> void:
		var az := rng.randf() * TAU
		for k in n:
			az += TAU / float(n) * rng.randf_range(0.8, 1.2)
			var d := Vector3(cos(az), 0, sin(az))
			var pts := PackedVector3Array()
			var radii := PackedFloat32Array()
			var len_k := reach * rng.randf_range(0.7, 1.2)
			for j in 7:
				var t := float(j) / 6.0
				var y := lerpf(r * 1.6, -0.55, pow(t, 0.7)) + sin(t * PI) * 0.15
				pts.append(d * (r * 0.3 + len_k * t) + Vector3(0, y, 0) + d.cross(Vector3.UP) * sin(t * 4.0 + az) * 0.25 * t)
				radii.append(lerpf(r * 0.55, r * 0.1, t))
			tube(pts, radii, 7, {"lumps": 0.15})
			# a rootlet forks off every other root (a thin one that dives; the rng draws are the same far and near)
			var fk := (d + d.cross(Vector3.UP) * (1.0 if k % 4 == 0 else -1.0) * 0.9 + Vector3.DOWN * 0.1).normalized()
			if k % 2 == 0:
				var f0: Vector3 = pts[3]
				tube(PackedVector3Array([f0, f0 + fk * len_k * 0.3 + Vector3(0, -0.1, 0), f0 + fk * len_k * 0.55 + Vector3(0, -0.45, 0)]), PackedFloat32Array([radii[3] * 0.8, radii[3] * 0.5, radii[3] * 0.2]), 5, {"lumps": 0.2})

	# --- cards -------------------------------------------------------------------------------
	func cell_uv(cell: int) -> Rect2:
		var e := 1.0 / 512.0
		return Rect2(float(cell % 4) * 0.25 + e, float(cell / 4) * 0.25 + e, 0.25 - 2.0 * e, 0.25 - 2.0 * e)

	## One quad: bottom centre b, half-width vector rt, up vector (full height) up. Normals are the
	## caller's volume normal per corner (nfn(pos) -> Vector3); colour per corner (cfn).
	func card(s: Surf, b: Vector3, rt: Vector3, up: Vector3, cell: int, nfn: Callable, cfn: Callable, sw0: float, sw1: float, flip := false) -> void:
		var r := cell_uv(cell)
		var u0 := r.position.x
		var u1 := r.end.x
		if flip:
			var tmp := u0
			u0 = u1
			u1 = tmp
		var ph := rng.randf()
		var ps := [b - rt, b + rt, b + rt + up, b - rt + up]
		var uvs := [Vector2(u0, r.end.y), Vector2(u1, r.end.y), Vector2(u1, r.position.y), Vector2(u0, r.position.y)]
		var sw := [sw0, sw0, sw1, sw1]
		var i0 := s.v.size()
		for k in 4:
			var p: Vector3 = ps[k]
			s.add(p, nfn.call(p), uvs[k], cfn.call(p), Vector2(sw[k], ph))
		s.tri(i0, i0 + 2, i0 + 1)
		s.tri(i0, i0 + 3, i0 + 2)

	# --- assembly ----------------------------------------------------------------------------
	func done(tall: bool, spread: float, bark: String, cards_ground := false) -> Dictionary:
		wood.mat = load(BARK.get(bark, BARK.oak)) if bark != "cap" else load(CAP_MAT)
		glow.mat = load(glow_mat)
		leaf.mat = load(GROUND_MAT if cards_ground else LEAF_MAT)
		var solid: ArrayMesh = null
		if not wood.i.is_empty() or not glow.i.is_empty():
			solid = ArrayMesh.new()
			wood.commit_to(solid, true)
			glow.commit_to(solid, true)
		var cards: ArrayMesh = null
		if not leaf.i.is_empty():
			cards = ArrayMesh.new()
			leaf.commit_to(cards, false)
		return {"solid": solid, "cards": cards, "h": h, "r": trunk_r, "spread": spread, "tall": tall, "col": _col_caps(),
			"fade_end": clampf(26.0 + spread * 1.2, 30.0, 38.0), "tris": (wood.i.size() + glow.i.size() + leaf.i.size()) / 3, "card_tris": leaf.i.size() / 3}

	## The wood the wanderer can walk into, as capsules [a, b, r] in plant space (Luke, 24 Nov: "the stem has collision, but
	## roots dont, or branches"): every wood tube (trunk, roots, limbs) between COL_Y0 and COL_Y1 m, its points merged into
	## pieces up to COL_SEG m, at the tube's widest radius there (a trunk's buttress flutes added). Rootlets and twigs thinner
	## than COL_MIN_R are left out (a body would only snag the feet); FloraEmit / TreeBody trim the low ends once scaled.
	const COL_Y0 := 0.15
	const COL_Y1 := 3.4
	const COL_SEG := 1.2
	const COL_MIN_R := 0.07
	const COL_MIN_TRUNK_R := 0.045

	func _col_caps() -> Array:
		var out: Array = []
		for i in _wood_tubes.size():
			var tb: Array = _wood_tubes[i]
			var pts: PackedVector3Array = tb[0]
			var radii: PackedFloat32Array = tb[1]
			var flute: float = tb[2]
			var flute_h: float = tb[3]
			var min_r := COL_MIN_TRUNK_R if i == 0 else COL_MIN_R
			var a := -1                                      # the open piece's first point
			var r := 0.0
			for k in pts.size():
				var p := pts[k]
				var rk := radii[mini(k, radii.size() - 1)] * (1.0 + flute * 0.5 * clampf(1.0 - p.y / maxf(flute_h, 0.01), 0.0, 1.0))
				var inside := p.y + rk > COL_Y0 and p.y - rk < COL_Y1 and rk >= min_r
				if a >= 0:
					var closes := not inside or pts[a].distance_to(p) >= COL_SEG or k == pts.size() - 1
					if inside:
						r = maxf(r, rk)
					if closes:
						var b := k if inside else k - 1
						if b > a:
							out.append([pts[a], pts[b], r])
						a = k if inside and k < pts.size() - 1 else -1
						r = rk if a >= 0 else 0.0
				elif inside:
					a = k
					r = rk
		return out

	# --- species -----------------------------------------------------------------------------

	## Crossed vertical cards round a point (the flowers): n cards, height range, width factor.
	func tuft(at_p: Vector3, cell: int, n: int, hh: Vector2, wk: float, tint: Color) -> void:
		var nfn := func(p: Vector3) -> Vector3: return (Vector3(p.x - at_p.x, 0, p.z - at_p.z) * 0.6 + Vector3.UP).normalized()
		var cfn := func(p: Vector3) -> Color:
			var q := clampf((p.y - at_p.y) / hh.y, 0.0, 1.0)
			var occ := 0.5 + 0.5 * q
			return Color(tint.r * occ, tint.g * occ, tint.b * occ)
		var rot := rng.randf() * PI
		for k in n:
			var a := rot + PI * float(k) / float(n) + rng.randf_range(-0.2, 0.2)
			var hgt := rng.randf_range(hh.x, hh.y)
			var rt := Vector3(cos(a), 0, sin(a)) * hgt * wk * 0.5
			var lean := Vector3(rng.randf_range(-0.15, 0.15), 1, rng.randf_range(-0.15, 0.15)).normalized()
			var sink := hgt * 0.12
			card(leaf, at_p - Vector3.UP * sink, rt, lean * (hgt + sink), cell, nfn, cfn, 0.0, 1.0, rng.randf() < 0.5)

	func make_flowers(v: int) -> Dictionary:
		for k in 4:
			var p := Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
			tuft(p, C_GRASS, 2, Vector2(0.3, 0.5), 1.1, Color(0.95, 1.0, 0.95))
		for k in 2 + v:
			var p := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
			tuft(p, C_FLOWERS, 2, Vector2(0.4, 0.6), 1.0, Color(1, 1, 1))
		h = 0.6
		return done(false, 0.8, "oak", true)

	## Flat cards lying on the ground (litter, moss): a few overlapping, slightly domed.
	func flats(cell: int, n: int, sz: Vector2, tint: Color) -> void:
		var nfn := func(p: Vector3) -> Vector3: return Vector3.UP
		var cfn := func(p: Vector3) -> Color: return tint
		for k in n:
			var p := Vector3(rng.randf_range(-0.6, 0.6), 0.03 + k * 0.012, rng.randf_range(-0.6, 0.6))
			var s := rng.randf_range(sz.x, sz.y)
			var a := rng.randf() * TAU
			var rt := Vector3(cos(a), 0, sin(a)) * s * 0.5
			var fw := Vector3(-sin(a), 0, cos(a)) * s
			card(leaf, p - fw * 0.5, rt, fw, cell, nfn, cfn, 0.0, 0.0)

	func make_litter(_v: int) -> Dictionary:
		flats(C_LITTER, 3, Vector2(1.2, 1.7), Color(0.8, 0.8, 0.8))
		return done(false, 1.0, "oak", true)

	func make_moss(_v: int) -> Dictionary:
		flats(C_MOSS, 2, Vector2(1.4, 2.0), Color(0.85, 1.0, 0.85))
		return done(false, 1.0, "oak", true)

	## Lathed mushroom: stem and cap; glowing caps go to the glow surface.
	func mushroom(at_p: Vector3, s: float, cap_col: Color, glowing: bool) -> void:
		var stem := PackedVector3Array()
		var rr := PackedFloat32Array()
		var tilt := rvec() * 0.15
		for j in 4:
			var t := j / 3.0
			stem.append(at_p + (Vector3.UP + tilt) * s * t * 1.1 - Vector3.UP * 0.05)
			rr.append(s * lerpf(0.16, 0.11, t))
		tube(stem, rr, 6, {"col": Color(0.82, 0.78, 0.68), "lumps": 0.05})
		var top := stem[3]
		var cs: Surf = glow if glowing else wood
		var segs := 10
		var prof := [Vector2(0.12, -0.08), Vector2(0.55, -0.1), Vector2(0.6, 0.0), Vector2(0.48, 0.18), Vector2(0.25, 0.3), Vector2(0.0, 0.34)]
		var start := cs.v.size()
		for k in prof.size():
			var q: Vector2 = prof[k]
			for j in segs + 1:
				var a := TAU * j / segs
				var d := Vector3(cos(a), 0, sin(a))
				var p := top + d * q.x * s + Vector3.UP * q.y * s
				var nn := (d * (1.0 - float(k) / prof.size()) + Vector3.UP).normalized() if k > 0 else Vector3.DOWN
				var col := cap_col * (0.6 if k == 0 else 1.0)
				cs.add(p, nn, Vector2(float(j) / segs, float(k) / prof.size()), col, Vector2.ZERO, d.cross(Vector3.UP))
		for k in prof.size() - 1:
			for j in segs:
				var a0 := start + k * (segs + 1) + j
				var b0 := a0 + segs + 1
				cs.tri(a0, a0 + 1, b0)
				cs.tri(a0 + 1, b0 + 1, b0)

	func make_mushroom(v: int) -> Dictionary:
		var cols := [Color(0.55, 0.38, 0.22), Color(0.7, 0.55, 0.32), Color(0.5, 0.18, 0.12)]
		for k in rng.randi_range(3, 6):
			var p := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
			mushroom(p, rng.randf_range(0.08, 0.2), cols[(v + k) % cols.size()] * rng.randf_range(0.8, 1.1), false)
		h = 0.3
		return done(false, 0.4, "cap")

	func make_glowcap(_v: int) -> Dictionary:
		for k in rng.randi_range(3, 5):
			var p := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
			mushroom(p, rng.randf_range(0.07, 0.16), Color(0.9, 1.0, 0.95), true)
		h = 0.25
		return done(false, 0.4, "cap")

	func make_log(v: int) -> Dictionary:
		tile = 1.4
		moss = 1.0
		var length := rng.randf_range(4.0, 7.0)
		var r := rng.randf_range(0.3, 0.5)
		var pts := PackedVector3Array()
		var rr := PackedFloat32Array()
		for j in 9:
			var t := j / 8.0
			pts.append(Vector3(lerpf(-length * 0.5, length * 0.5, t), r * 0.55 + sin(t * PI) * 0.06, sin(t * 3.0 + v) * 0.15))
			rr.append(r * lerpf(1.0, 0.75, t))
		tube(pts, rr, 14, {"cap": true, "cap0": true, "lumps": 0.12, "bark": true})
		for k in 3:
			var t := rng.randf_range(0.2, 0.85)
			var q: Array = at(pts, t)
			var d := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.3, 1.0), (1.0 if k % 2 == 0 else -1.0)).normalized()
			var bp := path(q[0], d, rng.randf_range(0.4, 1.0), 0.3, 0.0, 0.3)
			tube(bp, radii_for(bp, r * 0.25, r * 0.12), 5, {"cap": true})
		trunk_r = r
		h = r * 1.1
		flats(C_MOSS, 0, Vector2.ONE, Color.WHITE)
		return done(false, length * 0.5, "oak" if v == 0 else "dead")

	func make_stump(v: int) -> Dictionary:
		tile = 1.2
		moss = 0.8
		var r := rng.randf_range(0.35, 0.6)
		var hh := rng.randf_range(0.5, 1.1)
		var pts := PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.1, 0), Vector3(0, hh * 0.5, 0), Vector3(0.02, hh, 0)])
		tube(pts, PackedFloat32Array([r * 1.35, r * 1.15, r, r * 0.95]), 16, {"cap": true, "flute": 0.35, "flute_n": 6, "flute_h": 0.5, "bark": true})
		roots(4 + v, r, r * 2.4)
		trunk_r = r
		h = hh
		return done(false, r * 2.0, "oak" if v == 0 else "dead")

	func make_roots(_v: int) -> Dictionary:
		tile = 1.0
		moss = 0.9
		for k in 3:
			var a := rng.randf() * TAU
			var d := Vector3(cos(a), 0, sin(a))
			var pts := PackedVector3Array()
			var rr := PackedFloat32Array()
			var length := rng.randf_range(2.0, 3.5)
			for j in 8:
				var t := j / 7.0
				pts.append(d * length * (t - 0.5) + Vector3(0, sin(t * PI) * 0.35 - 0.2, 0) + d.cross(Vector3.UP) * sin(t * 5.0 + a) * 0.3)
				rr.append(lerpf(0.16, 0.06, t))
			tube(pts, rr, 7, {"lumps": 0.2})
		return done(false, 1.5, "oak")


	# --- r34 flora: the new regions ------------------------------------------------------------

	## Grey ash drifted over the ground (litter cards, bleached).
	func make_ashdrift(_v: int) -> Dictionary:
		flats(C_LITTER, 3, Vector2(1.3, 1.9), Color(0.5, 0.48, 0.47))
		return done(false, 1.0, "oak", true)

	## Cinders still alive in the ash: a few small coals on the ember glow.
	func make_cinders(_v: int) -> Dictionary:
		glow_mat = EMBER_MAT
		for k in rng.randi_range(4, 7):
			var c := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
			var r := rng.randf_range(0.04, 0.09)
			var pts := PackedVector3Array([c + Vector3(0, -0.03, 0), c + Vector3(rng.randf_range(-0.05, 0.05), r * 0.8, 0)])
			tube(pts, PackedFloat32Array([r, r * 0.6]), 5, {"surf": glow, "col": Color(1.0, 0.55, 0.3), "cap": true, "lumps": 0.3})
		h = 0.1
		return done(false, 0.5, "cap")

	## Water-plants for the mere: a raft of notched pads lying on the surface (y = 0 is the water).
	func make_lily(_v: int) -> Dictionary:
		var segs := 9
		for k in rng.randi_range(4, 7):
			var c := Vector3(rng.randf_range(-0.7, 0.7), 0.005 + k * 0.004, rng.randf_range(-0.7, 0.7))
			var r := rng.randf_range(0.14, 0.3)
			var notch := rng.randf() * TAU
			var col := Color(0.2, 0.32, 0.16).lerp(Color(0.32, 0.36, 0.14), rng.randf())
			var ci := wood.add(c, Vector3.UP, Vector2(0.5, 0.5), col * 1.1)
			for j in segs + 1:
				var a := notch + 0.35 + (TAU - 0.7) * float(j) / float(segs)
				wood.add(c + Vector3(cos(a), 0, sin(a)) * r, Vector3.UP, Vector2(0.5, 0.5), col * 0.8)
			for j in segs:
				wood.tri(ci, ci + 1 + j, ci + 1 + j + 1)
			if rng.randf() < 0.3:
				mushroom(c + Vector3(0, -0.06, 0), 0.12, Color(0.85, 0.82, 0.75), false)
		h = 0.05
		return done(false, 0.9, "cap")

	## Quarry scaffolding fallen in the rubble: split planks and poles, a broken trestle.
	func make_scaffold(v: int) -> Dictionary:
		tile = 1.2
		moss = 0.15
		bark_col = Color(0.75, 0.68, 0.6)
		for k in 3 + v:
			var a := rng.randf() * TAU
			var d := Vector3(cos(a), 0, sin(a))
			var l := rng.randf_range(2.0, 3.6)
			var c := Vector3(rng.randf_range(-0.6, 0.6), 0.06 + k * 0.08, rng.randf_range(-0.6, 0.6))
			if k % 2 == 0:
				_plank(c, d, l, Vector2(0.28, 0.06))
			else:
				var pts := PackedVector3Array([c - d * l * 0.5 + Vector3(0, 0.05, 0), c + d * l * 0.5 + Vector3(0, 0.05, 0)])
				tube(pts, PackedFloat32Array([0.07, 0.06]), 6, {"cap": true, "cap0": true})
		if v == 1:
			# a trestle leg still standing, propped on its fellows
			var foot := Vector3(0.3, -0.1, 0.2)
			var pts := PackedVector3Array([foot, foot + Vector3(0.5, 1.4, 0.1)])
			tube(pts, PackedFloat32Array([0.08, 0.07]), 6, {"cap": true})
		h = 0.5
		return done(false, 1.8, "dead")

	func _plank(c: Vector3, d: Vector3, l: float, sz: Vector2) -> void:
		var sd := d.cross(Vector3.UP).normalized()
		var hx := d * l * 0.5
		var hz := sd * sz.x * 0.5
		var hy := Vector3.UP * sz.y * 0.5
		var col := bark_col * 0.85
		for f: Array in [[Vector3.UP, hy, hx, hz], [Vector3.DOWN, -hy, -hx, hz], [sd, hz, hx, -hy], [-sd, -hz, hx, hy], [d, hx, hz, hy], [-d, -hx, -hz, hy]]:
			var n: Vector3 = f[0]
			var o: Vector3 = f[1]
			var u: Vector3 = f[2]
			var w: Vector3 = f[3]
			var i0 := wood.v.size()
			var lu := u.length() / tile
			wood.add(c + o - u - w, n, Vector2(0, 0), col, Vector2.ZERO, u.normalized())
			wood.add(c + o + u - w, n, Vector2(lu, 0), col, Vector2.ZERO, u.normalized())
			wood.add(c + o + u + w, n, Vector2(lu, 0.2), col, Vector2.ZERO, u.normalized())
			wood.add(c + o - u + w, n, Vector2(0, 0.2), col, Vector2.ZERO, u.normalized())
			var face := (wood.v[i0 + 1] - wood.v[i0]).cross(wood.v[i0 + 2] - wood.v[i0])
			if face.dot(n) > 0.0:
				wood.tri(i0, i0 + 2, i0 + 1)
				wood.tri(i0, i0 + 3, i0 + 2)
			else:
				wood.tri(i0, i0 + 1, i0 + 2)
				wood.tri(i0, i0 + 2, i0 + 3)
