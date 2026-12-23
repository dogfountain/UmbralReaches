extends RefCounted
## The open ground's small detail (Luke: "the open land reads flat and empty"; the approach to Thorn Henge was a plain of one
## texture with nothing on it). The scatter before this is even: stones by biome rate, undergrowth by cell. Ground does not lie
## like that, so this places by what the land is doing, into the flora's own buffers (the stones' MultiMeshes, the undergrowth's
## litter: no node, no draw call of its own, same cache as the rest):
##   outcrops    on rough, sloping ground (the turf's edge turning to earth and rock): a big stone sunk to its shoulder into the
##               slope with two or three more round it, the turf cleared from under them
##   talus       at a cliff's foot: broken stone fallen from the face, small ones thrown out furthest
##   stony beds  on gentler ground, in patches a noise picks (so there are stony stretches and clean ones): pebbles and a stone
##               or two on a patch of bare earth
##   hollows     where the ground cups (the water gathers, the leaves blow): litter, pebbles, a stone
##   trunks      round a third of the trees: leaf litter and pebbles gathered at the foot
##   walls       along the outside of every site (a wall, a ruin, a house): what the wind packs against a face
##   stories     by what the site is (named by WorldLanes.sites): fallen stone round ruins, keeps and towers; trampled bare earth and
##               a few cinders at camps and braziers; char, ash and dark stone where something burned; a ring of small stones at
##               shrines, milestones and graves. No coordinates: only the sites, the ways, the slope and the biome.
## wild_field / wild: the flora density rule (Luke): full undergrowth near a site or a way, thinning with the distance from the
## nearest one into the wild between, so the gaps read as wilderness (and rockier: the stone groups come likelier there).
## Every stone is ankle-high above the turf (half a metre at most, sunk by the stone's own height), so none needs a body: the
## knee-high rocks and cairns are the RockKit props (flora_emit.gd PROPS, with collision). The same keep-offs as the stones in the
## turf (realm_flora.gd _place_stones): the terrain only, off the sites, ways and water, the scale pilot's ground. Debris goes
## through flora_layers.gd _put, so the plants' own rules hold. Load by path; `F` is realm_flora.gd, `L` flora_layers.gd.

const Tables := preload("res://core/world/realm/flora_tables.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")

const CELL := 5.0                       ## the scan's cell
const WATER := -0.9
static var counts := {}                 ## group -> stones and plants (last build)
static var ms := 0

static var F: Variant
static var L: Variant
static var _stones: Dictionary
static var _rng: RandomNumberGenerator
static var _n := FastNoiseLite.new()
static var _n2 := FastNoiseLite.new()

const WILD_NEAR := 24.0                 ## full density this near a site or way (m from its keep-off edge)
const WILD_FAR := 80.0                  ## thinned to WILD_FLOOR from here
const WILD_FLOOR := 0.4
const WILD_STEP := 4
static var _wf := PackedFloat32Array()
static var _wnx := 0
static var _wnz := 0
static var _wx0 := 0.0
static var _wz0 := 0.0


## RealmFlora's layers, before the wayside's ground is cleared (flora_layers.gd decorate): `items` is kind -> chunk -> Buf, `stones`
## the same for the stones in the turf.
static func place(items: Dictionary, stones: Dictionary, flora: Variant, layers: Variant) -> void:
	counts = {}
	if "--no-density" in OS.get_cmdline_user_args() or bool(flora.r30):
		return
	var t0 := Time.get_ticks_msec()
	F = flora
	L = layers
	_stones = stones
	_n.seed = 4421
	_n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n.frequency = 0.045
	_n2.seed = 4422
	_n2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n2.frequency = 0.16
	_rng = RandomNumberGenerator.new()
	_rng.seed = 20261161
	var groups := _scan()
	groups.append_array(_story())
	# the turf comes off first (an outcrop and a stony bed stand on bare earth), then the stone and the debris go in
	var bare: Array[Rect2] = []
	for g: Array in groups:
		var r: float = g[2]
		var c: Vector2 = g[1]
		if r > 0.0:
			bare.append(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	counts["bare"] = int(L.clear_rects(items, bare))
	for g: Array in groups:
		_group(String(g[0]), g[1] as Vector2, float(g[2]))
	_trunks()
	ms = Time.get_ticks_msec() - t0
	print("FLORA ground detail %d ms: %s" % [ms, counts])
	F = null
	L = null
	_stones = {}


# --- the scan ----------------------------------------------------------------------------------------

## Groups to place, [kind, centre, bare radius], one scan of the ground in jittered cells.
static func _scan() -> Array:
	var out: Array = []
	var b := RealmLayout.BOUNDS
	var z := b.position.y + 4.0
	while z < b.end.y - 4.0:
		var x := b.position.x + 4.0
		while x < b.end.x - 4.0:
			var q := Vector2(x + _rng.randf_range(-2.0, 2.0), z + _rng.randf_range(-2.0, 2.0))
			x += CELL
			var k: int = F._idx(q.x, q.y)
			if F._ok[k] == 0 or F._pd[k] < 2.5 or F._sd[k] < 1.5:
				continue
			var g: float = F._gn[k]
			var nv := _n.get_noise_2d(q.x, q.y)
			var roll := _rng.randf()
			if g < 0.55:
				continue                                  # a cliff face: the shader's rock
			if g < 0.93:
				if g >= 0.72 and nv > -0.05 and roll < 0.4 * (2.0 - wild(q.x, q.y)):
					out.append(["outcrop", q, 1.9])
				continue
			if _cliff_near(q):
				if nv > -0.3 and roll < 0.55:
					out.append(["talus", q, 1.6])
			elif nv > 0.3 and roll < 0.2 * (2.0 - wild(q.x, q.y)):
				out.append(["bed", q, 1.5])
			elif nv > -0.1 and roll < 0.1 and _cups(q) > 0.16:
				out.append(["hollow", q, 0.0])
			elif F._sd[k] < 3.2 and nv > -0.2 and roll < 0.35:
				out.append(["wall", q, 0.0])
		z += CELL
	return out


## A steep face within 4 m (the cell is flat itself).
static func _cliff_near(q: Vector2) -> bool:
	for o: Vector2 in [Vector2(4.0, 0.0), Vector2(-4.0, 0.0), Vector2(0.0, 4.0), Vector2(0.0, -4.0)]:
		if float(F._gn[F._idx(q.x + o.x, q.y + o.y)]) < 0.62:
			return true
	return false


## How far the ground at q sits below its own surround 5 m out.
static func _cups(q: Vector2) -> float:
	var s := 0.0
	for o: Vector2 in [Vector2(5.0, 0.0), Vector2(-5.0, 0.0), Vector2(0.0, 5.0), Vector2(0.0, -5.0)]:
		s += float(F.ground_y(q.x + o.x, q.y + o.y))
	return s * 0.25 - float(F.ground_y(q.x, q.y))


# --- the groups ----------------------------------------------------------------------------------------

static func _group(kind: String, c: Vector2, _r: float) -> void:
	var n := 0
	match kind:
		"outcrop":
			# the great stone sunk to its shoulder, others round it along the slope
			if _stone(1, c, _rng.randf_range(1.15, 1.5), _rng.randf_range(0.58, 0.72), 0.7):
				n += 1
			for i in _rng.randi_range(2, 4):
				if _stone(1 if _rng.randf() < 0.3 else 0, c + _ring(0.8, 2.0), _rng.randf_range(0.7, 1.2), _rng.randf_range(0.45, 0.65), 0.7):
					n += 1
		"talus":
			for i in _rng.randi_range(1, 2):
				if _stone(1, c + _ring(0.4, 1.6), _rng.randf_range(0.9, 1.35), _rng.randf_range(0.5, 0.65), 0.5):
					n += 1
			for i in _rng.randi_range(5, 9):
				if _stone(0, c + _ring(0.6, 3.2), _rng.randf_range(0.3, 0.7), _rng.randf_range(0.2, 0.4), 0.3):
					n += 1
		"bed":
			if _rng.randf() < 0.6 and _stone(0, c + _ring(0.0, 0.8), _rng.randf_range(0.9, 1.3), _rng.randf_range(0.4, 0.55), 0.4):
				n += 1
			for i in _rng.randi_range(4, 8):
				if _stone(0, c + _ring(0.3, 1.8), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.2, 0.4), 0.3):
					n += 1
			for i in _rng.randi_range(1, 3):
				_litter(c + _ring(0.8, 2.4), 0.0)
		"hollow":
			for i in _rng.randi_range(4, 8):
				_litter(c + _ring(0.0, 2.6), 0.0)
			for i in _rng.randi_range(2, 4):
				if _stone(0, c + _ring(0.4, 2.2), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.2, 0.4), 0.3):
					n += 1
			if _rng.randf() < 0.4 and _stone(0, c + _ring(0.0, 1.0), _rng.randf_range(0.8, 1.1), _rng.randf_range(0.45, 0.6), 0.3):
				n += 1
		"fallen":
			# a wall's coping and quoins, down in the grass beside it
			for i in _rng.randi_range(1, 2):
				if _stone(1, c + _ring(0.0, 1.2), _rng.randf_range(0.9, 1.3), _rng.randf_range(0.4, 0.55), 0.5):
					n += 1
			for i in _rng.randi_range(2, 5):
				if _stone(0, c + _ring(0.4, 2.4), _rng.randf_range(0.5, 0.9), _rng.randf_range(0.3, 0.45), 0.4):
					n += 1
		"camp":
			# trampled bare earth (the turf is cleared), a few pebbles and scraps, a little char
			for i in _rng.randi_range(2, 4):
				if _stone(0, c + _ring(0.2, 1.8), _rng.randf_range(0.25, 0.5), _rng.randf_range(0.2, 0.4), 0.3):
					n += 1
			for i in _rng.randi_range(1, 3):
				_litter(c + _ring(0.6, 2.2), 0.0)
			for i in _rng.randi_range(1, 2):
				var q := c + _ring(0.0, 1.0)
				L._put("detail", "cinders", q.x, q.y, 0.5)
		"burn":
			# char and ash drifted over the ground, dark stones cracked by the heat
			for i in _rng.randi_range(3, 6):
				var q := c + _ring(0.0, 2.2)
				L._put("detail", "cinders" if _rng.randf() < 0.6 else "ashdrift", q.x, q.y, 0.5)
			for i in _rng.randi_range(1, 3):
				if _stone(0, c + _ring(0.3, 2.0), _rng.randf_range(0.4, 0.8), _rng.randf_range(0.3, 0.45), 0.4, "ash"):
					n += 1
		"offering":
			# what the faithful leave: a little ring of small stones, one set on another
			# (30 Nov: spaced by the count, was TAU / 6 for 4-7 stones: four or five made an open horseshoe, a seventh sat on the first)
			var ns := _rng.randi_range(4, 7)
			for i in ns:
				var a := TAU * float(i) / float(ns) + _rng.randf_range(-0.2, 0.2)
				if _stone(0, c + Vector2(cos(a), sin(a)) * _rng.randf_range(0.5, 0.9), _rng.randf_range(0.22, 0.38), _rng.randf_range(0.1, 0.25), 0.2):
					n += 1
			if _stone(0, c, _rng.randf_range(0.5, 0.7), 0.25, 0.2):
				n += 1
		"wall":
			for i in _rng.randi_range(2, 4):
				_litter(c + _ring(0.0, 1.6), 0.5)
			for i in _rng.randi_range(2, 4):
				if _stone(0, c + _ring(0.0, 1.6), _rng.randf_range(0.25, 0.55), _rng.randf_range(0.2, 0.4), 0.3):
					n += 1
	counts[kind] = int(counts.get(kind, 0)) + n


## Round the foot of a third of the trees: leaf litter, pebbles gathered where the leaves fall and the rain runs off.
static func _trunks() -> void:
	var n := 0
	var trees: Array = F.trees
	for tr: Array in trees:
		if _rng.randf() > 0.34:
			continue
		var p: Vector3 = tr[0]
		var r := maxf(float(tr[2]), float(tr[4]) - 0.2)      # (outside the root flare, as flora_layers _feet)
		var c := Vector2(p.x, p.z)
		for i in _rng.randi_range(2, 4):
			_litter(c + _ring(r + 0.3, r + 2.0), 0.6)
		for i in _rng.randi_range(1, 3):
			if _stone(0, c + _ring(r + 0.3, r + 1.6), _rng.randf_range(0.25, 0.55), _rng.randf_range(0.2, 0.4), 0.3):
				n += 1
	counts["trunk"] = n


static func _ring(r0: float, r1: float) -> Vector2:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf_range(r0 * r0, r1 * r1)) if r1 > r0 else r0
	return Vector2(cos(a), sin(a)) * r


static func _litter(at: Vector2, near: float) -> void:
	L._put("detail", "litter", at.x, at.y, near)


## One stone of kind `si` (0 the small one, 1 the big: realm_flora.gd STONE_SIZES) at `at`, scaled `sc`, sunk `sink` of its own height
## into the ground, its base tipped `tilt` of the way to the slope. The stones in the turf's own checks (realm_flora.gd _place_stones).
static func _stone(si: int, at: Vector2, sc: float, sink: float, tilt: float, force_style := "") -> bool:
	var px := at.x
	var pz := at.y
	var k: int = F._idx(px, pz)
	if F._ok[k] == 0 or F._pd[k] < 1.2 or F._sd[k] < 1.0 or float(F._gn[k]) < 0.55:
		return false
	if (F._pd[k] < 2.0 and RealmLayout.path_dist(at) < 1.2) or (F._sd[k] < 2.0 and not WorldLanes.site_at(at, 1.0).is_empty()):
		return false
	var gy: float = F.ground_y(px, pz)
	if gy < WATER + 0.6 and Tables.wet(px, pz):
		return false
	if not Pilot.keeps(px, pz):
		return false
	var w: Dictionary = F.biome_w(px, pz)
	var best := "meadow"
	var bw := 0.0
	for bio: String in w:
		if float(w[bio]) > bw:
			bw = float(w[bio])
			best = bio
	var style := force_style if force_style != "" else String(F.STONE_STYLE.get(best, "granite"))
	var sz: Vector3 = F.STONE_SIZES[si]
	sc *= Pilot.stone(px, pz)
	var nrm := Vector3(F._gnx[k], F._gn[k], F._gnz[k]).normalized()
	var bas := Basis(Vector3.UP, _rng.randf() * TAU)
	bas = Basis(Quaternion(Vector3.UP, nrm.lerp(Vector3.UP, 1.0 - tilt).normalized())) * bas
	# a slope shows its uphill side: the stone goes in deeper there, so what stands out stays under the knee
	var steep := 1.0 - float(F._gn[k])
	var pos := Vector3(px, gy - sz.y * sc * sink - steep * sz.x * sc * 0.6, pz)
	var xf := Transform3D(bas.scaled(Vector3(sc, sc * _rng.randf_range(0.8, 1.1), sc)), pos)
	var key := "stone%d|%s|%d" % [si, style, absi(hash(Vector2i(floori(px / F.CHUNK), floori(pz / F.CHUNK)))) % 4]
	F._push(_stones, key, F.CHUNK, 0, xf, F._tint(_rng, 0.12))
	F.placed["stone"] = int(F.placed.get("stone", 0)) + 1
	return true


# --- the density rule --------------------------------------------------------------------------------

## The undergrowth's density factor on a coarse grid: 1 within WILD_NEAR of a site or a way, falling to WILD_FLOOR by WILD_FAR.
## The distance is a chamfer transform seeded from the flora's own keep-out fields (realm_flora.gd _pd, _sd: exact inside 14 m), so
## it follows whatever sites and ways the world has, wherever they are. Before the undergrowth (realm_flora.gd _place_under).
static func wild_field(flora: Variant) -> void:
	var nx: int = flora._nx
	var nz: int = flora._nz
	_wx0 = flora._x0
	_wz0 = flora._z0
	_wnx = nx / WILD_STEP + 1
	_wnz = nz / WILD_STEP + 1
	var d := PackedFloat32Array()
	d.resize(_wnx * _wnz)
	for j in _wnz:
		for i in _wnx:
			var k := mini(j * WILD_STEP, nz - 1) * nx + mini(i * WILD_STEP, nx - 1)
			var v := minf(float(flora._pd[k]), float(flora._sd[k]))
			d[j * _wnx + i] = v if v < 14.0 else 1.0e4
	var st := float(WILD_STEP)
	var dg := st * 1.4142
	for j in _wnz:
		for i in _wnx:
			var k := j * _wnx + i
			var v := d[k]
			if i > 0:
				v = minf(v, d[k - 1] + st)
			if j > 0:
				v = minf(v, d[k - _wnx] + st)
				if i > 0:
					v = minf(v, d[k - _wnx - 1] + dg)
				if i < _wnx - 1:
					v = minf(v, d[k - _wnx + 1] + dg)
			d[k] = v
	for j in range(_wnz - 1, -1, -1):
		for i in range(_wnx - 1, -1, -1):
			var k := j * _wnx + i
			var v := d[k]
			if i < _wnx - 1:
				v = minf(v, d[k + 1] + st)
			if j < _wnz - 1:
				v = minf(v, d[k + _wnx] + st)
				if i < _wnx - 1:
					v = minf(v, d[k + _wnx + 1] + dg)
				if i > 0:
					v = minf(v, d[k + _wnx - 1] + dg)
			d[k] = v
	_wf = d
	for k in d.size():
		_wf[k] = lerpf(1.0, WILD_FLOOR, smoothstep(WILD_NEAR, WILD_FAR, d[k]))


## The density factor at x, z (1 before wild_field has run).
static func wild(x: float, z: float) -> float:
	if _wf.is_empty():
		return 1.0
	var i := clampi(roundi((x - _wx0) / (WILD_STEP)), 0, _wnx - 1)
	var j := clampi(roundi((z - _wz0) / (WILD_STEP)), 0, _wnz - 1)
	return _wf[j * _wnx + i]


# --- the stories -------------------------------------------------------------------------------------

## (30 Nov: "arm" is "_arm" (the Wardens' fallen arm, r37w_arm): bare "arm" matched Fallowmere's farmhouses (poi_town_fm_farmhouse_*),
## which got a ring of fallen ruin stones round a lived-in farm. The towns and the working salt sheds are skipped below.)
const RUIN_WORDS := ["ruin", "keep", "castellum", "tower", "nave", "plinth", "treb", "hut", "shed", "watchtower", "_arm", "body", "hand"]
const CAMP_WORDS := ["outpost", "brazier", "yard"]
const BURN_WORDS := ["bellfall", "burners", "choir", "star_crater", "foundry_pit", "summit"]      # ("pit" alone took the Ossuary's too)
const SHRINE_WORDS := ["shrine", "milestone", "signpost", "watcher", "beacon", "cairn", "lych", "coffin", "caps"]


static func _has(name: String, words: Array) -> bool:
	for w: String in words:
		if name.contains(w):
			return true
	return false


## A point `d` metres outside the rect's edge, anywhere along it.
static func _around(r: Rect2, d: float) -> Vector2:
	var g := r.grow(d)
	var t := _rng.randf() * 2.0 * (g.size.x + g.size.y)
	if t < g.size.x:
		return Vector2(g.position.x + t, g.position.y)
	t -= g.size.x
	if t < g.size.y:
		return Vector2(g.end.x, g.position.y + t)
	t -= g.size.y
	if t < g.size.x:
		return Vector2(g.end.x - t, g.end.y)
	return Vector2(g.position.x, g.end.y - (t - g.size.x))


## Story groups for the registered sites (the wayside's own places dress themselves: wayside_themes.gd).
static func _story() -> Array:
	var out: Array = []
	for st: Dictionary in WorldLanes.sites:
		var name := String(st.name)
		if name.begins_with("wayside_"):
			continue
		var r: Rect2 = st.rect
		var per := r.size.x + r.size.y
		if _has(name, BURN_WORDS):
			for i in clampi(int(per / 6.0), 3, 10):
				out.append(["burn", r.get_center() + _ring(1.0, maxf(r.size.x, r.size.y) * 0.5 + 6.0), 2.2])
		elif _has(name, SHRINE_WORDS):
			for i in 2 + int(per > 8.0):
				out.append(["offering", _around(r, _rng.randf_range(1.8, 3.0)), 1.1])
		elif _has(name, CAMP_WORDS):
			for i in 3:
				out.append(["camp", _around(r, _rng.randf_range(2.0, 5.0)), 2.0])
		elif _has(name, RUIN_WORDS) and not name.begins_with("poi_town_") and not name.begins_with("poi_shed_"):
			# (lived-in towns' towers and houses and the works' standing sheds shed no coping: no fallen stone round them)
			for i in clampi(int(per / 5.0), 3, 14):
				out.append(["fallen", _around(r, _rng.randf_range(1.8, 5.0)), 0.0])
	return out
