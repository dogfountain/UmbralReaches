extends RefCounted
## RealmLand: the Realm's ground (docs/REALM_PLAN.md, module "land"). Replaces the baked hub terrain
## (Zone/Terrain + Zone/TerrainBody) at runtime with a larger, detailed land over RealmLayout.BOUNDS
## plus a horizon ring out to RealmLayout.OUTER.
##
## Heights, in order (per 2 m grid vertex):
##   1 RealmLayout.macro_height + detail (ridged/eroded hills, meadow undulation, fen hummocks,
##     horizon ridges); hollows are floored (no stray ponds) and fen pools kept <= 0.55 m deep
##   2 the PATHS are levelled across (flat at their smoothed centreline profile) with soft shoulders
##   3 flat at the spawn brazier (r 9), and level under the Keg at the height its site is cut to
##   4 the kept core (rift rect, Ossuary AABB, summit circle) takes the OLD baked heights exactly,
##     blended over KEEP_FALL metres outside them
##   5 (fen_descent no longer ends at the Ossuary's door; its pin went with the old site)
## Ground material: art/materials/realm_ground.tres (world/realm/realm_ground.gdshader), biome
## weights in vertex COLOR / UV / UV2 (see the shader header). Pools: one "FenWater" mesh at WATER_Y.
##
## Node contract: Zone/Terrain (MeshInstance3D, ONE regular 2 m grid) and Zone/TerrainBody
## (StaticBody3D, layer WORLD, one ConcavePolygonShape3D of the same triangles), so TerrainStamp,
## SeatProps and WorldLanes find and edit them by name. Horizon ring: Zone/TerrainRing{N,S,E,W}
## (no collision); Zone/RealmBounds holds invisible walls just outside BOUNDS.
##
## API for other modules (load this script by path; no class_name by rule):
##   height_at(x, z)        the ground on its drawn triangles (as designed; as built once the Realm is: land_as_built.gd), BOUNDS + 10 m
##   old_height_at(x, z)    the old baked terrain's height (kept core reference, Endgame.back_x), NAN outside it
##   biome_weights(x, z)    {"meadow", "loam", "mud", "ash", "heath", "crag", "ruin", "salt"} -> 0..1
##   in_water(x, z)         true where a fen pool covers the ground; WATER_Y is its surface
##   keep_weight(x, z)      1 inside the kept core, fading to 0 over KEEP_FALL

const STEP := 2.0
## the grid covers BOUNDS + 12 m (24 Nov, the 1.5x spread: BOUNDS x -555..555, z -241.5..580.5; was x -370..370, z -150..398);
## the ring covers OUTER (x -693..693, z -376.5..721.5) on a 4 m lattice that the grid's outer rows land on (GX0 - RX0 and
## GZ0 - RZ0 are multiples of 4).
const GX0 := -568.0
const GZ0 := -256.0
const GNX := 569                      ## x -568 .. 568
const GNZ := 427                      ## z -256 .. 596
const RSTEP := 4.0
const RX0 := -696.0
const RZ0 := -380.0
const RNX := 349                      ## x -696 .. 696
const RNZ := 277                      ## z -380 .. 724
const KEEP_FALL := 15.0
const WATER_Y := -0.9
const POOL_DEPTH := 0.55
const SPAWN_R := 9.0
const SPAWN_FALL := 12.0
const SPAWN_Y := -0.02
## The Keg's ground, level at the figure its own site cuts to (tavern.gd: FY - 0.3), so what is set round it stands on the ground it keeps:
## levelled at its own average it was cut 1.4 m down once the porch lamp, the rail and the benches stood there. Its yard to the east stays
## the Keg's cut (the retaining wall reads the bank behind it). FALL: m the level eases back over to the west, north, east and south.
const TAVERN_FLAT := Rect2(9.0, 24.0, 18.0, 12.4)
const TAVERN_FALL := [4.0, 7.0, 1.0, 4.0]
const SUMMIT_C := Vector2(0.0, -95.0) + Endgame.O2
const SUMMIT_R := 30.0
const MAT := "res://art/materials/realm_ground.tres"
const WATER_MAT := "res://art/materials/realm_ground_water.tres"
## Paths whose profile is pinned at their last point (and may cut into the keep blend band).
const PATH_PIN := {"rift_rim": [0.4, false]}
const BIOMES := ["meadow", "loam", "mud", "ash", "heath", "crag", "ruin", "salt"]
const NB := 8                          ## biome weights ("salt", the White Pans, is analytic in the ground shader: salt_rect)
const BIOME_OF := {"meadow": 0, "oldforest": 1, "fen": 2, "ash": 3, "heath": 4, "crag": 5, "ruin": 6, "salt": 7, "glade": 0}

static var _h := PackedFloat32Array()           ## final designed heights (GNX * GNZ)
static var _water := PackedByteArray()          ## per grid cell: 1 = pool
static var _old := PackedFloat32Array()
static var _old_nx := 0
static var _old_nz := 0
static var _old_x0 := 0.0
static var _old_z0 := 0.0
static var _old_step := 2.0
static var _n_roll: FastNoiseLite
static var _n_ridge: FastNoiseLite
static var _n_fine: FastNoiseLite
static var _n_patch: FastNoiseLite
const Zones := preload("res://core/world/realm/dress_zones.gd")
const GridMesh := preload("res://core/world/realm/grid_mesh.gd")
const SiegeFlags := preload("res://core/world/realm/siege_flags.gd")
static var _n_gully: FastNoiseLite
static var _n_step: FastNoiseLite
static var _wear_g := PackedFloat32Array()     ## path wear per grid vertex
static var _rift_r := Rect2(-30, -118, 60, 106)
static var _oss_r := Rect2(2, -110, 30, 88)
static var _profiles: Array = []                ## per path: {id, w, pts (resampled), s, prof, pin, over}


# ------------------------------------------------------------------------------------------ build

static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	var zone := root.get_node_or_null("Zone") as Node3D
	if zone == null:
		push_warning("RealmLand: no Zone node")
		return
	var old_mi := zone.get_node_or_null("Terrain") as MeshInstance3D
	var old_body := zone.get_node_or_null("TerrainBody") as StaticBody3D
	if old_mi != null and old_mi.mesh != null:
		_sample_old(old_mi)
	if old_mi != null:
		old_mi.name = "TerrainOld"
		old_mi.visible = false
	if old_body != null:
		old_body.name = "TerrainBodyOld"
		old_body.collision_layer = 0
		for cs in old_body.find_children("*", "CollisionShape3D", true, false):
			(cs as CollisionShape3D).disabled = true
	_init_noise()
	_region_boxes()                           # before the threaded rows read them
	for r: Dictionary in RealmLayout.REGIONS:
		if r.id == "rift":
			_rift_r = r.rect
	var ob := RealmLayout.OSSUARY_OLD         # the old site on the rift's east wall (its baked heights stay); the Ossuary now stands under the Waiting Field
	_oss_r = Rect2(ob.position.x, ob.position.z, ob.size.x, ob.size.z)
	RealmLayout.prepare()
	# the heights and the meshes' splat are cached (land_cache.gd): on a hit neither the roads' profiles nor the biome blend run
	var lc := preload("res://core/world/realm/land_cache.gd")
	var fp: String = lc.fingerprint(_old, [_old_nx, _old_nz, _old_x0, _old_z0, _old_step])
	var hw: Array = lc.heights(fp, GNX * GNZ, func() -> Array: _make_profiles(); _heights(); return [_h, _wear_g]); _h = hw[0]; _wear_g = hw[1]
	var t1 := Time.get_ticks_msec()
	var md: Dictionary = lc.meshes(fp, func() -> Dictionary: return {"t": _terrain_data(), "r": _ring_data(), "p": _pool_data()})
	_h = Endgame.borrow(_h, GX0, GZ0, STEP, GNX)     # home holds the north-east's ground while the rift builds there (Endgame)
	var terrain := _terrain_mesh(md.t)
	terrain.name = "Terrain"
	terrain.layers = LightPolicy.NO_FIRE_LAYER       # seen, lit and moon-shadowed as before; not in the fire shadow
	terrain.set_meta(&"grid", [GX0, GZ0, STEP, GNX, GNZ])   # TerrainStamp reads its triangles off the grid (the shape below is the same triangles)
	zone.add_child(terrain)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := ConcavePolygonShape3D.new()
	var ta: Array = TerrainStamp.terrain_arrays(terrain)              # (the build's CPU copy: no read back from the renderer)
	shape.set_faces(GridMesh.faces(ta[Mesh.ARRAY_VERTEX], ta[Mesh.ARRAY_INDEX]))
	cs.shape = shape
	body.add_child(cs)
	zone.add_child(body)
	var t2 := Time.get_ticks_msec()
	var rings := _ring(zone, md.r)
	var t3 := Time.get_ticks_msec()
	var pools := _pools(zone, md.p)
	_bounds(zone)
	load("res://core/world/realm/pit_face.gd").build(zone, height_at)      # the Ossuary quarry's worked face over the raw cells of its cut
	if old_mi != null:
		old_mi.queue_free()
	if old_body != null:
		old_body.queue_free()
	WorldLanes.clear_cache()
	var tris := 0
	for n in zone.get_children():
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and (String(mi.name).begins_with("Terrain") or mi.name == "FenWater") and mi.visible:
			tris += mi.mesh.surface_get_array_index_len(0) / 3          # (not surface_get_arrays: a copy back from the renderer)
	print("REALM_LAND heights %d ms, meshes %d ms (splat data, terrain and collision %d, ring %d); grid %dx%d, ring %d meshes, pool cells %d, %d triangles in %d draws" % [
		t1 - t0, Time.get_ticks_msec() - t1, t2 - t1, t3 - t2, GNX, GNZ, rings, pools, tris, 2 + rings])


static func _init_noise() -> void:
	_n_roll = FastNoiseLite.new()
	_n_roll.seed = 4401
	_n_roll.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_roll.frequency = 0.035
	_n_roll.fractal_octaves = 4
	_n_ridge = FastNoiseLite.new()
	_n_ridge.seed = 4402
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ridge.frequency = 0.016
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_ridge.fractal_octaves = 5
	_n_ridge.fractal_gain = 0.5
	_n_ridge.domain_warp_enabled = true
	_n_ridge.domain_warp_amplitude = 18.0
	_n_ridge.domain_warp_frequency = 0.01
	_n_fine = FastNoiseLite.new()
	_n_fine.seed = 4403
	_n_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_fine.frequency = 0.11
	_n_fine.fractal_octaves = 2
	_n_gully = FastNoiseLite.new()
	_n_gully.seed = 4405
	_n_gully.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_gully.frequency = 0.045
	_n_gully.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_gully.fractal_octaves = 3
	_n_gully.domain_warp_enabled = true
	_n_gully.domain_warp_amplitude = 8.0
	_n_gully.domain_warp_frequency = 0.03
	_n_step = FastNoiseLite.new()
	_n_step.seed = 4406
	_n_step.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_step.frequency = 0.02
	_n_step.fractal_octaves = 2
	_n_patch = FastNoiseLite.new()
	_n_patch.seed = 4404
	_n_patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_patch.frequency = 0.06
	_n_patch.fractal_octaves = 3


# ------------------------------------------------------------------------------------- old terrain

static func _sample_old(mi: MeshInstance3D) -> void:
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var xf := mi.global_transform
	var x0 := INF
	var z0 := INF
	var x1 := -INF
	var z1 := -INF
	for v in verts:
		var w := xf * v
		x0 = minf(x0, w.x)
		z0 = minf(z0, w.z)
		x1 = maxf(x1, w.x)
		z1 = maxf(z1, w.z)
	_old_step = 2.0
	_old_x0 = x0
	_old_z0 = z0
	_old_nx = roundi((x1 - x0) / _old_step) + 1
	_old_nz = roundi((z1 - z0) / _old_step) + 1
	_old.resize(_old_nx * _old_nz)
	_old.fill(NAN)
	for v in verts:
		var w := xf * v
		var i := roundi((w.x - x0) / _old_step)
		var j := roundi((w.z - z0) / _old_step)
		if i >= 0 and j >= 0 and i < _old_nx and j < _old_nz:
			_old[j * _old_nx + i] = w.y


static func old_height_at(x: float, z: float) -> float:
	if _old.is_empty():
		return NAN
	var fx := (x - Endgame.back_x(x) - _old_x0) / _old_step        # the endgame's chasm reads where it was baked (Endgame)
	var fz := (z - _old_z0) / _old_step
	var i := clampi(floori(fx), 0, _old_nx - 2)
	var j := clampi(floori(fz), 0, _old_nz - 2)
	if fx < -0.001 or fz < -0.001 or fx > _old_nx - 0.999 or fz > _old_nz - 0.999:
		return NAN
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var a := _old[j * _old_nx + i]
	var b := _old[j * _old_nx + i + 1]
	var c := _old[(j + 1) * _old_nx + i]
	var d := _old[(j + 1) * _old_nx + i + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


# -------------------------------------------------------------------------------------- weights

static func _rect_d(r: Rect2, x: float, z: float) -> float:
	var dx := maxf(maxf(r.position.x - x, 0.0), x - r.end.x)
	var dz := maxf(maxf(r.position.y - z, 0.0), z - r.end.y)
	return sqrt(dx * dx + dz * dz)


## Distance outside the kept core (0 inside it).
static func _keep_d(x: float, z: float) -> float:
	var d := minf(_rect_d(_rift_r, x, z), _rect_d(_oss_r, x, z))
	return minf(d, maxf(Vector2(x, z).distance_to(SUMMIT_C) - SUMMIT_R, 0.0))


static func keep_weight(x: float, z: float) -> float:
	if _old.is_empty():
		return 0.0
	return 1.0 - smoothstep(0.0, KEEP_FALL, _keep_d(x, z))


## Each region's reach (its rect or circles, grown past every falloff and warp): outside it its weight is 0.
static var _rbox: Array[Rect2] = []


static func _region_boxes() -> void:
	_rbox.clear()
	for r: Dictionary in RealmLayout.REGIONS:
		var bx: Rect2 = (r.rect as Rect2).grow(42.0) if r.has("rect") else Rect2(r.c, Vector2.ZERO).grow(float(r.r) * 1.4 + 1.0)
		for b: Dictionary in r.get("blobs", []):
			bx = bx.merge(Rect2(b.c, Vector2.ZERO).grow(float(b.r) * 1.4 + 1.0))
		_rbox.append(bx)


## Biome weights, normalised: [meadow, loam, mud, ash, heath, crag, ruin, salt].
static func _bw(x: float, z: float) -> PackedFloat32Array:
	var w := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	if _rbox.size() != RealmLayout.REGIONS.size():
		_region_boxes()
	for ri in _rbox.size():
		if not _rbox[ri].has_point(Vector2(x, z)):
			continue
		var r: Dictionary = RealmLayout.REGIONS[ri]
		var k := RealmLayout.region_weight(r, x, z)
		if k <= 0.0:
			continue
		var b: String = r.biome
		if b == "glade":
			w[0] = maxf(w[0], k * 0.6)
			w[1] = maxf(w[1], k * 0.6)
		else:
			var i: int = BIOME_OF.get(b, 0)
			w[i] = maxf(w[i], k)
	var tot := 0.0
	for v in w:
		tot += v
	if tot < 1.0:
		w[0] += 1.0 - tot
		tot = 1.0
	for i in NB:
		w[i] /= tot
	return w


static func biome_weights(x: float, z: float) -> Dictionary:
	var w := _bw(x, z)
	var out := {}
	for i in NB:
		out[BIOMES[i]] = w[i]
	return out


# -------------------------------------------------------------------------------------- heights

## Macro + detail + hollow floors (no paths, flats or kept core). Shared by grid and ring.
static func _base(x: float, z: float, bw: PackedFloat32Array, river := true) -> float:
	var m := RealmLayout.macro_dry(x, z)
	var out := RealmLayout._out_dist(Vector2(x, z), RealmLayout.BOUNDS)
	var roll := _n_roll.get_noise_2d(x, z)
	var ridge := _n_ridge.get_noise_2d(x, z)            # ridged: sharp crests, broad valleys
	var fine := _n_fine.get_noise_2d(x, z)
	# r34: the raid floors and the quarry's benches are flat by design: no hill noise on them
	var calm := 1.0 - _designed_w(x, z)
	var hill := smoothstep(1.5, 9.0, m) * calm
	var mountain := clampf(smoothstep(12.0, 40.0, m) + smoothstep(0.0, 50.0, out), 0.0, 1.0) * calm
	var amp_roll := 0.35 * bw[0] + 0.3 * bw[4] + 0.9 * bw[1] + 0.35 * bw[2] + 0.5 * bw[3] + 1.0 * bw[5] + 0.3 * bw[6] + 0.08 * bw[7]
	var gully := _n_gully.get_noise_2d(x, z)            # ridged: sharp spurs between gullies
	var h := preload("res://core/world/realm/realm_landscape.gd").relief(x, z, m, bw)      # the open country's swells and dales
	h = preload("res://core/world/realm/realm_landscape.gd").micro(x, z, h, bw) if calm > 0.99 else h      # the plain's mounds and dips
	var chalk := preload("res://core/world/realm/realm_landscape.gd").chalk(x, z)      # 1 on the Southern Downs: rolling chalk (15 Dec: a quarter of the crests, half the gullies, no ledges)
	h += roll * amp_roll * calm + preload("res://core/world/realm/realm_landscape.gd").range_rise(x, z, out)      # (and the range beyond the edge stands in massifs)
	h += (ridge + 0.25) * (hill * 3.6 * (1.0 - 0.75 * chalk) + mountain * lerpf(9.0, 4.5, smoothstep(14.0, 60.0, out)))      # the range beyond the edge: massive, not spiked
	h += (gully + 0.3) * (hill * 1.3 * (1.0 - 0.5 * chalk) + mountain * 2.5 + 0.35 * bw[1] + 0.15 * bw[4])
	h += fine * (0.09 + 0.12 * bw[2] + 0.1 * bw[1]) * calm
	# strata: hills break into soft ledges (bench + riser) so rock shows on the risers
	var strat := clampf(hill + mountain, 0.0, 1.0) * (1.0 - bw[2]) * (1.0 - chalk)
	if strat > 0.0:
		var stp := lerpf(2.2, 4.0, _n_step.get_noise_2d(x, z) * 0.5 + 0.5)
		var t := h / stp + _n_step.get_noise_2d(z * 1.7, x * 1.7) * 0.35
		var lv := floorf(t)
		var fr := t - lv
		var ledge := (lv + smoothstep(0.45, 0.95, fr)) * stp - _n_step.get_noise_2d(z * 1.7, x * 1.7) * 0.35 * stp
		h = lerpf(h, ledge, strat * 0.55)
	h = RealmLayout.post_detail(x, z, h)
	# hollows: floored (dry) outside the fen, shallow pools inside it
	var fen := smoothstep(0.3, 0.7, bw[2])
	var dry := h
	if h < -0.6:
		dry = -0.6 - 0.25 * (1.0 - exp(-(-0.6 - h) / 0.25))
	var wet := h
	if h < WATER_Y:
		wet = WATER_Y - POOL_DEPTH * (1.0 - exp(-(WATER_Y - h) / 0.5))
	return RealmLayout.final_shape(x, z, lerpf(dry, wet, fen), river)


## r34: 1 on the raid floors and the quarry (where the designed shape must stay flat/stepped), 0 away.
static func _designed_w(x: float, z: float) -> float:
	var w := 0.0
	var p := Vector2(x, z)
	for r: Dictionary in RealmLayout.RAIDS:
		w = maxf(w, 1.0 - smoothstep(float(r.r) + 1.0, float(r.r) + 6.0, p.distance_to(r.c)))
	var q := Vector2((x - RealmLayout.QUARRY_C.x) * 0.8, z - RealmLayout.QUARRY_C.y)
	w = maxf(w, 0.85 * (1.0 - smoothstep(34.0, 46.0, q.length())))
	return maxf(w, RealmReaches.calm(x, z))          # the Far Reaches' slot pads and the keep's crag top


static func _make_profiles() -> void:
	_profiles = []
	for path: Dictionary in RealmLayout.PATHS:
		var pts := RealmLayout.way_curve(path.pts)
		var w: float = path.w
		var res: Array[Vector2] = []           # a sample every metre along it (the smoothing below counts samples), and its end
		var ss := PackedFloat32Array()
		var acc := 0.0
		for i in pts.size() - 1:
			var ln := pts[i].distance_to(pts[i + 1])
			while float(res.size()) < acc + ln:
				ss.append(float(res.size()))
				res.append(pts[i].lerp(pts[i + 1], (ss[-1] - acc) / ln))
			acc += ln
		if res.size() > 1 and acc - ss[-1] < 0.5:
			res.resize(res.size() - 1)
			ss.resize(ss.size() - 1)
		res.append(pts[-1])
		ss.append(acc)
		var pin: Array = PATH_PIN.get(path.id, [])
		var raw := PackedFloat32Array()
		raw.resize(res.size())
		for k in res.size():
			var p := res[k]
			var tdir := (res[mini(k + 1, res.size() - 1)] - res[maxi(k - 1, 0)]).normalized()
			var nrm := Vector2(-tdir.y, tdir.x)
			var sum := 0.0
			for o in [-w - 1.0, -w * 0.5, 0.0, w * 0.5, w + 1.0]:
				var q := p + nrm * float(o)
				sum += _base(q.x, q.y, _bw(q.x, q.y), false)       # (the river is crossed on a bridge, not filled)
			raw[k] = maxf(sum / 5.0, water_y_at(p.x, p.y) + 0.28)      # causeways over the fen pools and the river's banks
		# in the kept core's blend band the base shape means nothing: hold the last free value (or the pin)
		var last := NAN
		for k in raw.size():
			if keep_weight(res[k].x, res[k].y) > 0.01:
				raw[k] = float(pin[0]) if not pin.is_empty() else (last if not is_nan(last) else raw[k])
			else:
				last = raw[k]
		var prof := raw
		for pass_i in 3:
			prof = _smooth(prof, 6)
		if not pin.is_empty():
			for k in prof.size():
				var t := 1.0 - smoothstep(0.0, 10.0, acc - ss[k])
				prof[k] = lerpf(prof[k], float(pin[0]), t)
		prof = RealmReaches.pin_junctions(String(path.id), res, prof, _profiles, _path_near)
		# r34: runs of 16 samples with their bounds (grown by the 14 m reach), so a lookup skips far runs
		# whole: twice the land and twice the roads made the per-sample scan the heights' main cost
		var runs: Array = []
		for k0 in range(0, res.size() - 1, 16):
			var k1 := mini(k0 + 16, res.size() - 1)
			var bb := Rect2(res[k0], Vector2.ZERO)
			for k in range(k0, k1 + 1):
				bb = bb.expand(res[k])
			runs.append([bb.grow(14.0), k0, k1])
		_profiles.append({"id": path.id, "w": w, "pts": res, "s": ss, "prof": prof, "over": (not pin.is_empty()) and bool(pin[1]), "runs": runs})


static func _smooth(a: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		var sum := 0.0
		var n := 0
		for k in range(maxi(0, i - r), mini(a.size(), i + r + 1)):
			sum += a[k]
			n += 1
		out[i] = sum / n
	return out


## Nearest point on a profile's resampled polyline: [distance, profile height].
static func _path_near(pr: Dictionary, x: float, z: float) -> Vector2:
	var pts: Array[Vector2] = pr.pts
	var prof: PackedFloat32Array = pr.prof
	var p := Vector2(x, z)
	var best := INF
	var hy := 0.0
	for run: Array in pr.runs:
		if not (run[0] as Rect2).has_point(p):
			continue
		for k in range(int(run[1]), int(run[2])):
			var a := pts[k]
			if absf(a.x - x) > 14.0 or absf(a.y - z) > 14.0:
				continue
			var b := pts[k + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			if d < best:
				best = d
				hy = lerpf(prof[k], prof[k + 1], t)
	return Vector2(best, hy)


## Carve weight of a path at distance d from its centreline.
static func _carve_w(d: float, w: float) -> float:
	return 1.0 - smoothstep(w + 0.8, w + 5.0, d)


## One grid row of designed heights and path wear (thread-safe: reads only).
static func _pre_row(j: int) -> Array:
	var hr := PackedFloat32Array()
	hr.resize(GNX)
	var wr := PackedFloat32Array()
	wr.resize(GNX)
	var z := GZ0 + j * STEP
	for i in GNX:
		var x := GX0 + i * STEP
		var h := _base(x, z, _bw(x, z))
		var kd := _keep_d(x, z)
		var free := 1.0 - (1.0 - smoothstep(0.0, KEEP_FALL, kd) if not _old.is_empty() else 0.0)
		var wear := 0.0
		var rmask := RealmLayout.river_mask(x, z)
		for pr: Dictionary in _profiles:
			var near := _path_near(pr, x, z)
			if near.x == INF:
				continue
			if kd > 0.0:
				var e: float = float(pr.w) + _n_patch.get_noise_2d(x * 1.7, z * 1.7) * 0.6
				wear = maxf(wear, (1.0 - smoothstep(e - 1.6, e + 1.8, near.x)) * (1.0 - rmask))     # wide ramp: the shader cuts the edge
			if not pr.over:
				h = lerpf(h, near.y, _carve_w(near.x, pr.w) * free * (1.0 - rmask))
		wear = maxf(wear, maxf(Zones.lane_wear(Vector2(x, z)) * 0.85, Zones.fire_wear(x, z) * 0.7))     # the walk lanes of the squares, the fire pads
		# a road that reaches a square becomes its paving (its earth had worn the flagstones down to two strips in
		# Hearthward): inside a square the wear is a faint trace across the stones
		wear *= 1.0 - 0.8 * Zones.pave_w(x, z, 0.0)
		wr[i] = wear
		hr[i] = h
	return [hr, wr]


static func _heights() -> void:
	_h.resize(GNX * GNZ)
	var pre := PackedFloat32Array()
	pre.resize(GNX * GNZ)
	_wear_g.resize(GNX * GNZ)
	Zones.lane_dist(Vector2.ZERO)          # builds its tables here, on this thread, before the rows read them
	# rows in parallel (pure math: noise reads, path distances); each task fills its own row,
	# the rows are stitched together after (no shared writes)
	var rows: Array = []
	rows.resize(GNZ)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void: rows[j] = _pre_row(j), GNZ)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for j in GNZ:
		var r: Array = rows[j]
		var hr: PackedFloat32Array = r[0]
		var wr: PackedFloat32Array = r[1]
		for i in GNX:
			pre[j * GNX + i] = hr[i]
			_wear_g[j * GNX + i] = wr[i]
	for j in GNZ:
		for i in GNX:
			var x := GX0 + i * STEP
			var z := GZ0 + j * STEP
			var h := pre[j * GNX + i]
			var sp := 1.0 - smoothstep(SPAWN_R, SPAWN_R + SPAWN_FALL, Vector2(x, z).distance_to(Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z)))
			h = lerpf(h, SPAWN_Y, sp)
			var td := Vector2(maxf(maxf((TAVERN_FLAT.position.x - x) / TAVERN_FALL[0], (x - TAVERN_FLAT.end.x) / TAVERN_FALL[2]), 0.0),
				maxf(maxf((TAVERN_FLAT.position.y - z) / TAVERN_FALL[1], (z - TAVERN_FLAT.end.y) / TAVERN_FALL[3]), 0.0))
			h = lerpf(h, RealmLayout.TAVERN_FY - 0.3, 1.0 - smoothstep(0.0, 1.0, td.length()))
			var k := keep_weight(x, z)
			if k > 0.0:
				var o := old_height_at(x - preload("res://core/world/realm/rift/pit.gd").shift(x, z), z)      # (the lava pit's wider bowl: rift/pit.gd)
				if not is_nan(o):
					o = preload("res://core/world/realm/rift/pit.gd").carve(x, z, o)         # (the Cinder Way's first landing: rift/pit.gd)
					h = lerpf(h, o, k)
				h = RealmLayout.raid_shape(x, z, h)          # r34: the summit's raid volume is cut out of the kept core too
			h = preload("res://core/world/realm/rift/scorch.gd").ground(x, z, h)          # the Ashen Rift's gash and its cooled flows (the far north-east)
			h = preload("res://core/world/realm/terrain_benches.gd").shape(x, z, h)          # the Far Reaches' benches and scarps (terrain_benches.gd)
			if _keep_d(x, z) > 0.0:
				for pr: Dictionary in _profiles:
					if not pr.over:
						continue
					var near := _path_near(pr, x, z)
					if near.x < INF:
						h = lerpf(h, near.y, _carve_w(near.x, pr.w))
			_h[j * GNX + i] = h
	_h = GridMesh.no_lone_steps(_h, GNX, GNZ, 0.6)      # (the ledges' and benches' edges wander between two vertices of nearly level ground)
	# outer rows: odd vertices follow their even neighbours so the 4 m ring meets them without cracks
	for i in range(1, GNX - 1, 2):
		for j in [0, GNZ - 1]:
			_h[j * GNX + i] = (_h[j * GNX + i - 1] + _h[j * GNX + i + 1]) * 0.5
	for j in range(1, GNZ - 1, 2):
		for i in [0, GNX - 1]:
			_h[j * GNX + i] = (_h[(j - 1) * GNX + i] + _h[(j + 1) * GNX + i]) * 0.5


static func height_at(x: float, z: float) -> float:
	if _h.is_empty():
		return RealmLayout.macro_height(x, z)
	return GridMesh.tri_height(_h, GNX, GNZ, (x - GX0) / STEP, (z - GZ0) / STEP)


## The surface of the water at xz (the fen's WATER_Y unless a reach / the lake / the Well gives one).
static func water_y_at(x: float, z: float) -> float:
	var wl := RealmLayout.water_level_at(x, z)
	return WATER_Y if is_nan(wl) else wl


static func in_water(x: float, z: float) -> bool:
	return water_cell(x, z) and height_at(x, z) < water_y_at(x, z)


## Is (x, z) in a cell the water sheet is drawn over, whatever the ground? (30 Nov: the flora asks with its own cut ground, Tables.wet)
static func water_cell(x: float, z: float) -> bool:
	var i := floori((x - GX0) / STEP)
	var j := floori((z - GZ0) / STEP)
	if _water.is_empty() or i < 0 or j < 0 or i >= GNX - 1 or j >= GNZ - 1:
		return false
	if z > OssFrame.PIT_WZ.x and z < OssFrame.PIT_WZ.y and OssFrame.pit_d(Vector2(x, z)) < 8.0:
		return false                               # the Ossuary's pool is no pond: no frogs, reeds or mist over a 29 m drop
	return _water[j * GNX + i] == 1


## A SHA-256 of the final ground and its pools: a placement cache keyed on it notices a moved hill or a changed lake.
static func ground_digest() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not _h.is_empty():
		ctx.update(_h.to_byte_array())
	if not _water.is_empty():
		ctx.update(_water)
	return ctx.finish().hex_encode()


# -------------------------------------------------------------------------------------- meshes

## Vertex splat for one point: COLOR, UV, UV2.
static func _splat(x: float, z: float, h: float, nrm_y: float, ring: bool, damp := 0.0) -> Array:
	# the ground beyond BOUNDS wears what lies at its edge, on the grid's own last 12 m as on the ring (a region's weight has faded there)
	var b := RealmLayout.BOUNDS.grow(-4.0) if ring or not RealmLayout.BOUNDS.has_point(Vector2(x, z)) else RealmLayout.BOUNDS
	var bw := _bw(clampf(x, b.position.x, b.end.x), clampf(z, b.position.y, b.end.y))
	if not ring:
		bw = preload("res://core/world/realm/rift/scorch.gd").splat(bw, x, z)      # the rift's burn is ash country
	# ruins: flagstone only in patches, meadow/heath between
	var ruin := bw[6]
	if ruin > 0.0:
		var patch := smoothstep(0.0, 0.25, _n_patch.get_noise_2d(x, z))
		bw[6] = ruin * patch
		bw[0] += ruin * (1.0 - patch) * 0.6
		bw[4] += ruin * (1.0 - patch) * 0.4
		# the Siege Lines are trampled earth and heath, not a paved court: flags only round the tower and the trebuchets
		var keep := SiegeFlags.keep(x, z)
		if keep < 1.0:
			var drop := bw[6] * (1.0 - keep)
			bw[6] -= drop
			bw[1] += drop * 0.45
			bw[4] += drop * 0.55
	# high ground and rough slopes turn to scree
	var crag := smoothstep(14.0, 26.0, h) * (1.0 - bw[3]) + (1.0 - smoothstep(0.78, 0.9, nrm_y)) * 0.5
	if crag > 0.0:
		for i in NB:
			bw[i] *= 1.0 - clampf(crag, 0.0, 1.0)
		bw[5] += clampf(crag, 0.0, 1.0)
	# loam creeps into meadow edges, mud gathers in fen hollows
	if bw[2] > 0.0 and h > -0.3:
		var dry := smoothstep(-0.3, 0.6, h) * 0.45 * bw[2]
		bw[2] -= dry
		bw[4] += dry * 0.5
		bw[0] += dry * 0.5
	# settlement squares are cobbled, the ground round a well is mud (dress_zones.gd)
	var pave := Zones.pave_w(x, z, _n_patch.get_noise_2d(x * 2.1, z * 2.1))
	if pave > 0.0:
		for i in NB:
			bw[i] *= 1.0 - pave * 0.92
		bw[6] += pave * 0.92
	var mud := Zones.wet_w(x, z)
	if mud > 0.0:
		for i in NB:
			bw[i] *= 1.0 - mud * 0.8
		bw[2] += mud * 0.8
	var tot := 0.0
	for v in bw:
		tot += v
	for i in NB:
		bw[i] /= maxf(tot, 0.0001)
	var wear := 0.0 if ring else _wear_g[roundi((z - GZ0) / STEP) * GNX + roundi((x - GX0) / STEP)]
	# how damp the ground lies, carried in the weights' sum (realm_ground.gdshader normalises it away and reads it back)
	var dk := 1.0 - DAMP_K * clampf(damp, 0.0, 1.0)
	return [Color(bw[0] * dk, bw[1] * dk, bw[2] * dk, bw[3] * dk), Vector2(bw[4] * dk, bw[5] * dk), Vector2(bw[6] * dk, wear)]


## 0 on dry, open or convex ground, up to 1 in a hollow (the ground 6 m round it stands higher) and on the low ground
## by the fen's water line. Read back by realm_ground.gdshader as `damp`: darker, slicker soil, and mud where the turf thins.
const DAMP_K := 0.4
static func _damp(i: int, j: int, h: float) -> float:
	var sum := 0.0
	for o: Vector2i in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]:
		sum += _h[clampi(j + o.y, 0, GNZ - 1) * GNX + clampi(i + o.x, 0, GNX - 1)]
	var cup := smoothstep(0.06, 0.4, sum * 0.125 - h)
	return maxf(cup, (1.0 - smoothstep(WATER_Y + 0.1, WATER_Y + 0.9, h)) * 0.8)


## The terrain's per-vertex normals and splat, [nrms, cols, uv, uv2] (cached by land_cache.gd: the biome blend is the cost).
static func _terrain_data() -> Array:
	var nrms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var n := GNX * GNZ
	nrms.resize(n)
	cols.resize(n)
	uv.resize(n)
	uv2.resize(n)
	# r34: rows in parallel (the splat's biome blend is the cost and pure math); stitched after
	var rows: Array = []
	rows.resize(GNZ)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void: rows[j] = _mesh_row(j), GNZ)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for j in GNZ:
		var r: Array = rows[j]
		var rn: PackedVector3Array = r[0]
		var rc: PackedColorArray = r[1]
		var ru: PackedVector2Array = r[2]
		var ru2: PackedVector2Array = r[3]
		for i in GNX:
			var k := j * GNX + i
			nrms[k] = rn[i]
			cols[k] = rc[i]
			uv[k] = ru[i]
			uv2[k] = ru2[i]
	return [nrms, cols, uv, uv2]


## The terrain from its heights and _terrain_data; TerrainStamp keeps the arrays it is made from.
static func _terrain_mesh(d: Array) -> MeshInstance3D:
	var verts := PackedVector3Array()
	verts.resize(GNX * GNZ)
	for j in GNZ:
		for i in GNX:
			verts[j * GNX + i] = Vector3(GX0 + i * STEP, _h[j * GNX + i], GZ0 + j * STEP)
	var idx := GridMesh.indices(GNX, GNZ, func(_i: int, _j: int) -> bool: return true)
	var mi := MeshInstance3D.new()
	var arrays := GridMesh.arrays(verts, d[0], d[1], d[2], d[3], idx)
	mi.mesh = GridMesh.mesh(arrays)
	TerrainStamp.keep_arrays(mi.mesh, arrays)
	mi.material_override = load(MAT)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


## One grid row's normals and splat (thread-safe: reads only).
static func _mesh_row(j: int) -> Array:
	var rn := PackedVector3Array()
	var rc := PackedColorArray()
	var ru := PackedVector2Array()
	var ru2 := PackedVector2Array()
	rn.resize(GNX)
	rc.resize(GNX)
	ru.resize(GNX)
	ru2.resize(GNX)
	var z := GZ0 + j * STEP
	for i in GNX:
		var k := j * GNX + i
		var nv := GridMesh.normal(_h, GNX, GNZ, STEP, i, j)
		var sp := _splat(GX0 + i * STEP, z, _h[k], nv.y, false, _damp(i, j, _h[k]))
		rn[i] = nv
		rc[i] = sp[0]
		ru[i] = sp[1]
		ru2[i] = sp[2]
	return [rn, rc, ru, ru2]


## Horizon ring: a 4 m grid over OUTER minus the inner grid, in four meshes (N, S, W, E). Its
## inner edge takes the inner grid's heights so the two meet without cracks.
static func _ring(zone: Node3D, parts: Array) -> int:
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		mi.name = "TerrainRing" + String(part[0])
		mi.mesh = GridMesh.mesh(part[1])
		mi.material_override = load(MAT)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		zone.add_child(mi)
	return parts.size()


## The ring's parts, [key, arrays] each (cached by land_cache.gd).
static func _ring_data() -> Array:
	var hs := PackedFloat32Array()
	hs.resize(RNX * RNZ)
	var i0 := roundi((GX0 - RX0) / RSTEP)
	var i1 := roundi((GX0 + (GNX - 1) * STEP - RX0) / RSTEP)
	var j0 := roundi((GZ0 - RZ0) / RSTEP)
	var j1 := roundi((GZ0 + (GNZ - 1) * STEP - RZ0) / RSTEP)
	# r34: rows in parallel (pure math), stitched after
	var bb := RealmLayout.BOUNDS.grow(-4.0)
	var rows: Array = []
	rows.resize(RNZ)
	var task := WorkerThreadPool.add_group_task(func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(RNX)
		for i in RNX:
			var x := RX0 + i * RSTEP
			var z := RZ0 + j * RSTEP
			if i >= i0 and i <= i1 and j >= j0 and j <= j1:
				row[i] = height_at(x, z)
			else:
				row[i] = _base(x, z, _bw(clampf(x, bb.position.x, bb.end.x), clampf(z, bb.position.y, bb.end.y)))
		rows[j] = row, RNZ)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for j in RNZ:
		var row: PackedFloat32Array = rows[j]
		for i in RNX:
			hs[j * RNX + i] = row[i]
	var made: Array = []
	for key: String in ["N", "S", "W", "E"]:
		var accept := func(i: int, j: int) -> bool:
			var inner := i >= i0 and i < i1 and j >= j0 and j < j1
			if inner:
				return false
			match key:
				"N": return j < j0
				"S": return j >= j1
				"W": return j >= j0 and j < j1 and i < i0
				_: return j >= j0 and j < j1 and i >= i1
		var idx := GridMesh.indices(RNX, RNZ, accept)
		if idx.is_empty():
			continue
		# compact to the vertices this part uses
		var remap := {}
		var verts := PackedVector3Array()
		var nrms := PackedVector3Array()
		var cols := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		for k in idx.size():
			var g := idx[k]
			if not remap.has(g):
				remap[g] = verts.size()
				var gi := g % RNX
				var gj := g / RNX
				var x := RX0 + gi * RSTEP
				var z := RZ0 + gj * RSTEP
				var nv := GridMesh.normal(hs, RNX, RNZ, RSTEP, gi, gj)
				verts.append(Vector3(x, hs[g], z))
				nrms.append(nv)
				var sp := _splat(x, z, hs[g], nv.y, true)
				cols.append(sp[0])
				uv.append(sp[1])
				uv2.append(sp[2])
			idx[k] = remap[g]
		made.append([key, GridMesh.arrays(verts, nrms, cols, uv, uv2, idx)])
	return made


## Water: one mesh over every grid cell whose ground dips below its water level (outside the kept core),
## grown by one cell so the shoreline is the terrain's own intersection. a cell's level is the fen's
## WATER_Y unless RealmLayout.water_level_at gives one (the Sorrow's stepped reaches, the lake, the Well's
## pool); where two neighbours differ a vertical skirt closes the step (the weir's lip).
static func _pools(zone: Node3D, d: Array) -> int:
	_water = d[0]
	if int(d[3]) == 0:
		return 0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d[1]
	var nrms := PackedVector3Array()
	nrms.resize((d[1] as PackedVector3Array).size())
	nrms.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_INDEX] = d[2]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "FenWater"
	mi.mesh = m
	mi.material_override = load(WATER_MAT)
	preload("res://core/world/realm/water_tint.gd").apply(mi.material_override)      # each region's water colour
	preload("res://core/world/realm/water_flow.gd").apply(mi.material_override)      # the Sorrow's flow map (needs _water set: the width probes)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := m.get_aabb()                    # a sheet has no thickness: grow it so a glance along it stays in frame
	box.position.y -= 3.0
	box.size.y += 6.0
	mi.custom_aabb = box
	# drawn before every other see-through thing (24 Dec). What is blended is sorted by its box, and the night's own pools (the mist banks,
	# the moths at the fires, the far light cards, the motes in the air) carry boxes of +-2000 m so they are never culled: they counted as the
	# farthest things there are, were drawn first, and this sheet, blended up to 0.97, painted them out wherever water lay behind them.
	mi.sorting_offset = -4000.0
	zone.add_child(mi)
	return int(d[3])


## The pools: [water cells (the in_water() grid), sheet vertices, indices, cells] (cached by land_cache.gd).
static func _pool_data() -> Array:
	var water := PackedByteArray()
	water.resize(GNX * GNZ)
	water.fill(0)
	var lvl := PackedFloat32Array()
	lvl.resize(GNX * GNZ)
	for j in GNZ - 1:
		for i in GNX - 1:
			var wl := RealmLayout.water_level_at(GX0 + (i + 0.5) * STEP, GZ0 + (j + 0.5) * STEP)
			lvl[j * GNX + i] = WATER_Y if is_nan(wl) else wl
	var wet := PackedByteArray()
	wet.resize(GNX * GNZ)
	wet.fill(0)
	for j in GNZ - 1:
		for i in GNX - 1:
			var k := j * GNX + i
			var lo := minf(minf(_h[k], _h[k + 1]), minf(_h[k + GNX], _h[k + GNX + 1]))
			var x := GX0 + (i + 0.5) * STEP
			var z := GZ0 + (j + 0.5) * STEP
			if RealmReaches.CRATER_C.distance_to(Vector2(x, z)) < RealmReaches.CRATER_R + 3.0:
				wet[k] = 2              # (30 Nov, Luke: the bell-fall crater stays dry) its floor dips under the fen's line: no pool, no flood
			elif lo < lvl[k] - 0.01 and keep_weight(x, z) < 0.05:
				wet[k] = 1
	wet = GridMesh.drop_skins(wet, _h, lvl, GNX, GNZ, 0.1)      # (a square's turf dipping 2 cm under the river's level lay as a loose blue triangle on it)
	# pools reaching into the kept core's blend band follow their own shore (flood fill), never down into the chasm (only shallow ground
	# joins); 3: ground a flood reaches (0.2 m, realm_water FLOOD_RISE_MAX), drawn only (30 Nov tour, 162: a sheet cut short stood as blocks)
	var front: Array[int] = []
	for k in wet.size():
		if wet[k] == 1:
			front.append(k)
	while not front.is_empty():
		var k: int = front.pop_back()
		var ci := k % GNX
		var cj := k / GNX
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ii := ci + d.x
			var jj := cj + d.y
			if ii < 0 or jj < 0 or ii >= GNX - 1 or jj >= GNZ - 1:
				continue
			var n := jj * GNX + ii
			if wet[n] == 1 or wet[n] == 2:
				continue
			var lo2 := minf(minf(_h[n], _h[n + 1]), minf(_h[n + GNX], _h[n + GNX + 1]))
			var to := 1 if wet[k] == 1 and lo2 < lvl[n] - 0.01 and lo2 > lvl[n] - 2.0 else (3 if wet[n] == 0 and lo2 < lvl[n] + 0.2 and absf(lvl[n] - lvl[k]) < 0.01 else 0)
			if to != 0:
				wet[n] = to
				front.append(n)
	var cells := 0
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var on_cell := PackedByteArray()
	on_cell.resize(GNX * GNZ)
	on_cell.fill(0)
	for j in GNZ - 1:
		for i in GNX - 1:
			var m := 0                         # bit 1 << wet of the cells round it: 2 by the still water (the water grid), 8 by a flood's reach
			for dj in range(-1, 2):
				for di in range(-1, 2):
					if i + di >= 0 and j + dj >= 0 and i + di < GNX - 1 and j + dj < GNZ - 1: m |= 1 << wet[(j + dj) * GNX + i + di]
			if m & 10 == 0 or wet[j * GNX + i] == 2:   # (the crater stays dry: a flood's reach round its rim drew a sheet over its floor)
				continue
			# skip cells wholly above the highest flood (the grown ring); the water grid only by the still water
			var k := j * GNX + i
			var lo := minf(minf(_h[k], _h[k + 1]), minf(_h[k + GNX], _h[k + GNX + 1]))
			var wy := lvl[k]
			if lo > wy + 0.22:
				continue
			water[k] = 1 if m & 2 and lo <= wy + 0.02 else 0
			if Vector2(GX0 + (i + 0.5) * STEP, GZ0 + (j + 0.5) * STEP).distance_to(LandmarkSites.POOL_C) < RealmLayout.FALL_POOL_R:
				continue                           # (the plunge pool draws its own water over these cells: fall_water.gd)
			on_cell[k] = 1
			cells += 1
			var x := GX0 + i * STEP
			var z := GZ0 + j * STEP
			var b := verts.size()
			verts.append_array(PackedVector3Array([Vector3(x, wy, z), Vector3(x + STEP, wy, z), Vector3(x, wy, z + STEP), Vector3(x + STEP, wy, z + STEP)]))
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	if cells == 0:
		return [water, verts, idx, 0]
	# skirts where neighbouring reaches stand at different levels: a vertical face down the shared edge
	for j in GNZ - 1:
		for i in GNX - 1:
			var k := j * GNX + i
			if on_cell[k] == 0:
				continue
			var x := GX0 + i * STEP
			var z := GZ0 + j * STEP
			if i + 1 < GNX - 1 and on_cell[k + 1] == 1 and absf(lvl[k] - lvl[k + 1]) > 0.01:
				var hi := maxf(lvl[k], lvl[k + 1])
				var lo := minf(lvl[k], lvl[k + 1])
				var b := verts.size()
				verts.append_array(PackedVector3Array([Vector3(x + STEP, hi, z), Vector3(x + STEP, hi, z + STEP), Vector3(x + STEP, lo, z), Vector3(x + STEP, lo, z + STEP)]))
				idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2, b, b + 2, b + 1, b + 1, b + 2, b + 3]))
			if j + 1 < GNZ - 1 and on_cell[k + GNX] == 1 and absf(lvl[k] - lvl[k + GNX]) > 0.01:
				var hi2 := maxf(lvl[k], lvl[k + GNX])
				var lo2 := minf(lvl[k], lvl[k + GNX])
				var b2 := verts.size()
				verts.append_array(PackedVector3Array([Vector3(x, hi2, z + STEP), Vector3(x + STEP, hi2, z + STEP), Vector3(x, lo2, z + STEP), Vector3(x + STEP, lo2, z + STEP)]))
				idx.append_array(PackedInt32Array([b2, b2 + 1, b2 + 2, b2 + 1, b2 + 3, b2 + 2, b2, b2 + 2, b2 + 1, b2 + 1, b2 + 2, b2 + 3]))
	return [water, verts, idx, cells]


## Invisible walls just outside BOUNDS (10 m segments from below the ground to well above it).
static func _bounds(zone: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "RealmBounds"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	zone.add_child(body)
	var b := RealmLayout.BOUNDS
	var seg := 10.0
	var edges := [
		[Vector2(b.position.x, b.position.y), Vector2(b.end.x, b.position.y), Vector2(0, -1)],
		[Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.end.y), Vector2(0, 1)],
		[Vector2(b.position.x, b.position.y), Vector2(b.position.x, b.end.y), Vector2(-1, 0)],
		[Vector2(b.end.x, b.position.y), Vector2(b.end.x, b.end.y), Vector2(1, 0)],
	]
	for e: Array in edges:
		var a: Vector2 = e[0]
		var c: Vector2 = e[1]
		var out: Vector2 = e[2]
		var n := ceili(a.distance_to(c) / seg)
		for k in n:
			var p0 := a.lerp(c, float(k) / n)
			var p1 := a.lerp(c, float(k + 1) / n)
			var lo := INF
			var hi := -INF
			for t in 6:
				var q := p0.lerp(p1, t / 5.0) + out * 0.8
				var y := height_at(q.x, q.y)
				lo = minf(lo, y)
				hi = maxf(hi, y)
			var box := BoxShape3D.new()
			var len := p0.distance_to(p1) + 1.0
			var hgt := hi - lo + 16.0
			box.size = Vector3(len if out.x == 0.0 else 1.0, hgt, 1.0 if out.x == 0.0 else len)
			var cs := CollisionShape3D.new()
			cs.shape = box
			var mid := (p0 + p1) * 0.5 + out * 1.0
			cs.position = Vector3(mid.x, lo - 4.0 + hgt * 0.5, mid.y)
			body.add_child(cs)
