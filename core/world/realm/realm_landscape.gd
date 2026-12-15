extends RefCounted
## RealmLandscape: the Far Reaches' lie of the land between their set pieces. RealmReaches gives each new region its
## own landform (a fell, a ridge, a basin, a valley) and pulls the towns flat; left at that, the open country between
## them read as level boards from above and from the road. This adds what open country has: long swells and vales a
## couple of hundred metres across, smaller hills on their backs, and dales wandering down between them, all warped so
## nothing lines up. Only beyond the Marches (outside RealmReaches.MARCH_BOUNDS, world frame): the old Realm's and the Marches'
## ground carries rounds of placements tuned to it (lore carriers, secrets, POIs, the villagers' stops), and relief
## there tipped them off their spots; the Far Reaches' slots get a level pad each.
##
## Where the ground is designed it stays as designed: the towns and the chapel, the raid floors, the kept core (rift,
## summit, Ossuary), the quarry, the Well, the crater, the keep's crag, the Grandmother Oak's knoll, the siege lines,
## the lakes, meres and fens (no new pool is made or drowned), the pans, the March Wall's line, the Crowns' wall and the
## Realm's edge cliffs. Near water and on the road's plain the ground only ever rises (no new hollow to flood, no ditch
## under a road), and low country is only ever raised (a dip under -0.6 m would be floored flat by RealmLand). Paths are levelled over it afterwards along their own smoothed profiles (RealmLand).
##
## RealmLand._base calls relief() on the macro height with the spot's biome weights (one line there); nothing else
## reads it, so RealmLayout.macro_height (the planning shape) is unchanged. Pure and thread-safe: the noises are made
## when the script loads (on the main thread), and only read after.

## Biome order of RealmLand._bw: meadow, loam, mud, ash, heath, crag, ruin, salt. How open each is to relief.
const OPEN := [1.0, 0.85, 0.0, 0.0, 1.0, 0.5, 0.45, 0.0]

## Every slot's pad (RealmLayout.SLOTS: the fires, places and camps the region builders put down): level within PAD.x,
## the relief back by PAD.y.
const PAD := Vector2(9.0, 22.0)
static var _slots := _slot_list()

## Designed ground: [centre, radius where relief is none, radius where it is whole]. World xz.
## (30 Nov sweep: these, OLD_KEEP, the Marches' bounds, the road's plain, the Crowns' foot and the kept core were all still
## in the frame from before the 24 Nov 1.5x spread (and the kept core from before the endgame moved east), while relief()
## is asked at world points: Lastlight, Fallowmere, the crater, the keep's crag, the Nave, the Well, the Oak, the siege
## ring, Stillwater, the Spire, Weirford and Saltmarket all took the open country's full swells (up to 6 m), and patches
## of open country 30-160 m off them were held flat instead. Now each is the place's live centre: RealmReaches, RealmLayout,
## reach_towns_plan.gd TOWNS, realm_pois.gd POIS.)
const KEEP := [
	[Vector2(6.0, 38.0), 34.0, 62.0],          # Hearthward (the spread's pivot: it did not move)
	[Vector2(-108.0, 61.5), 18.0, 34.0],       # the Chapel of the First Kindling (RealmLayout.CHAPEL_C)
	[Vector2(-303.0, 86.5), 32.0, 56.0],       # Weirford (its region's centre)
	[Vector2(321.0, 124.5), 24.0, 46.0],       # Saltmarket (its region's centre)
	[Vector2(483.75, 64.75), 46.0, 70.0],      # Lastlight (reach_towns_plan TOWNS: its walls' middle; the corners stand 42 m out)
	[Vector2(-233.0, 429.5), 52.0, 80.0],      # Fallowmere (reach_towns_plan TOWNS)
	[Vector2(-469.0, 415.5), 34.0, 56.0],      # Reedholm (reach_towns_plan TOWNS): its decks hang from the water line
	[Vector2(-190.5, -172.5), 42.0, 62.0],     # the Saints' Quarry (RealmLayout.QUARRY_C)
	[Vector2(108.0, 289.5), 26.0, 46.0],       # the Well of Echoes (RealmLayout.WELL_C)
	[Vector2(-107.0, 265.0), 26.0, 42.0],      # the Grandmother Oak (RealmLayout.OAK_C)
	[Vector2(-309.0, 205.5), 44.0, 66.0],      # the Siege Lines' ring (RealmLayout.SIEGE_RINGS)
	[Vector2(309.0, -10.5), 46.0, 70.0],       # Stillwater (RealmLayout.LAKE_C)
	[Vector2(363.0, -7.5), 16.0, 28.0],        # the Spire's bluff (RealmLayout.SPIRE_C)
	[Vector2(525.0, 136.5), 20.0, 34.0],       # the Bellfall crater (RealmReaches.CRATER_C)
	[Vector2(-477.0, -178.5), 26.0, 42.0],     # the Broken Keep's crag (RealmReaches.KEEP_C)
	[Vector2(477.0, 229.5), 50.0, 74.0],       # the Drowned Nave's mere (RealmReaches.NAVE_C)
]

## Raised ground: [centre, radius where the rise is whole, radius where it is none]. Inside, the macro ground is lifted to at
## least RISE_CLEAR over the standing water there (never lowered). (30 Nov: the Siege Lines' palisade gate. Round 2 put the
## siege ring's KEEP on its live centre, so the gate, 35 m north of it, lost the swell it had stood on, and its west post
## (lamp sg_gate_w, lamp_places.gd) sank under the Sorrow's reach: LampPlaces refuses a ground lamp in the water. The east
## post, 9 m inland, stayed dry. Luke chose to mend the ground, not move the post.)
const RISE := [
	[Vector2(-313.6, 170.5), 4.0, 13.0],       # the palisade gate's west post (lamp_places.gd sg_gate_w)
]
const RISE_CLEAR := 0.9
const POOL_Y := -0.9                          ## RealmLand.WATER_Y, the fen pools' surface where no reach stands (no preload: RealmLand preloads this)

static var _n_swell := _noise(5101, 0.0058, 2)
static var _n_hill := _noise(5102, 0.017, 2)
static var _n_dale := _noise(5103, 0.0075, 1)
static var _n_warp := _noise(5104, 0.0035, 1)
static var _n_old := _noise(5105, 0.0042, 1)
static var _n_downs := _noise(5106, 0.02, 2)
static var _n_mound := _noise(5107, 0.085, 2)
static var _n_mound2 := _noise(5108, 0.15, 1)
static var _n_mound_k := _noise(5109, 0.012, 1)


static func _slot_list() -> PackedVector2Array:
	var out := PackedVector2Array()
	for id: String in RealmLayout.SLOTS:
		for s: Dictionary in RealmLayout.SLOTS[id]:
			out.append(s.at)
	return out


## 1 away from every slot, 0 on its pad.
static func slot_free(p: Vector2) -> float:
	var f := 1.0
	for s in _slots:
		var d := p.distance_squared_to(s)
		if d < PAD.y * PAD.y:
			f = minf(f, smoothstep(PAD.x, PAD.y, sqrt(d)))
	return f


static func _noise(seed_n: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_n
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_octaves = octaves
	return n


## The macro height `h` at (x, z) with the open country's relief added. `bw`: RealmLand's biome weights there.
static func relief(x: float, z: float, h: float, bw: PackedFloat32Array) -> float:
	h = _rise(Vector2(x, z), h)
	# the March Wall stands on a crest (30 Nov, layout_r34: with the masks in the world frame its rim was 0.2 m over the ground 20 m
	# in): a low swell under the line, 0.8 m at the wall, gone 16 m off it
	if absf(x) > 150.0:
		h += 0.8 * (1.0 - smoothstep(4.0, 16.0, RealmMarch.wall_dist(Vector2(x, z))))
	var open := 0.0
	for i in OPEN.size():
		open += float(OPEN[i]) * bw[i]
	if open <= 0.01:
		return h
	var p := Vector2(x, z)
	var far := smoothstep(0.0, 24.0, RealmLayout._out_dist(p, RealmReaches.MARCH_BOUNDS))
	if far <= 0.0:
		return _swells(p, h, open)
	var k := open * far * _free(p)
	if k <= 0.001:
		return h
	k *= slot_free(p)
	if k <= 0.001:
		return h
	var q := p + Vector2(_n_warp.get_noise_2d(x, z), _n_warp.get_noise_2d(x + 311.0, z - 173.0)) * 38.0
	var swell := _n_swell.get_noise_2d(q.x, q.y)
	var hills := _n_hill.get_noise_2d(q.x, q.y)
	var dale := 1.0 - absf(_n_dale.get_noise_2d(q.x, q.y))
	var r := swell * 6.0 + hills * 1.4 - smoothstep(0.8, 0.97, dale) * 2.2
	# only ground that stands high enough is cut down: RealmLand floors every dry hollow under -0.6 m flat (no stray
	# ponds), so low country that dipped would turn into flat-bottomed pans. It rises instead.
	if r < 0.0:
		r *= smoothstep(-0.3, 4.5, h)
	# near water and on the road's plain the ground only rises
	var only_up := maxf(_wet(p), _road(z))
	if only_up > 0.0:
		r = lerpf(r, maxf(r, 0.0) * 0.6, only_up)
	return h + r * k


## The old Realm's and the Marches' ground: only long, gentle swells (a quarter-kilometre across, a couple of metres
## high, never steeper than ~6 %), so the land rolls from the road without tipping any of the places, carriers and
## camps tuned to it; low ground is only raised. Off the old Realm's own set pieces too (OLD_KEEP).
const OLD_KEEP := [
	[Vector2(-42.0, 31.5), 16.0, 30.0],        # the Glimmer Glade (RealmLayout.GLADE_C)
	[Vector2(-247.5, 1.5), 22.0, 38.0],        # the Rooted Holds' hollow (its region's centre)
	[Vector2(-163.5, 165.0), 44.0, 62.0],      # the Cinder Orchard's rows (its region's middle)
	[Vector2(196.5, -150.0), 30.0, 46.0],      # the Founder's Pits' bench (its region's middle)
	[Vector2(-1.5, 174.0), 46.0, 66.0],        # the Waiting Field (its region's middle)
	[Vector2(123.0, -43.5), 16.0, 30.0],       # the Drowned Belfry (realm_pois.gd POIS)
	[Vector2(-93.0, -154.5), 22.0, 40.0],      # the Charcoal Hollow (realm_pois.gd POIS)
	[Vector2(69.0, 43.5), 16.0, 30.0],         # the Almonry (realm_pois.gd POIS)
	[Vector2(-78.0, -166.5), 16.0, 30.0],      # the Watchers' Spire (realm_pois.gd POIS)
	[Vector2(211.5, -52.5), 18.0, 30.0],       # the Lanternless Moor's tor
]

static func _swells(p: Vector2, h: float, open: float) -> float:
	var k := open * _free(p)
	if k <= 0.001:
		return h
	for e: Array in OLD_KEEP:
		k *= smoothstep(float(e[1]), float(e[2]), p.distance_to(e[0]))
		if k <= 0.001:
			return h
	k *= slot_free(p)
	var q := p + Vector2(_n_warp.get_noise_2d(p.x, p.y), _n_warp.get_noise_2d(p.x + 311.0, p.y - 173.0)) * 38.0
	var r := _n_old.get_noise_2d(q.x, q.y) * 3.4
	if r < 0.0:
		r *= smoothstep(-0.3, 4.5, h)
	var only_up := maxf(_wet(p), _road(p.y))
	if only_up > 0.0:
		r = lerpf(r, maxf(r, 0.0) * 0.6, only_up)
	return h + r * k


## Luke: the open land read flat. the small relief of a plain, mounds and dips a dozen metres across and up to a third
## of a metre high (never steeper than ~8 deg), in patches (a noise gates them, so a field has level stretches and lumpy
## ones). Added to the macro height by RealmLand._base after relief(), on the same ground relief() is allowed on: off every
## designed place (_free, OLD_KEEP, the slots' pads), only rising near water, on the road's plain and where the ground is
## low (a dip under -0.6 m would be floored flat). The paths are levelled over it afterwards (RealmLand._pre_row).
static func micro(x: float, z: float, h: float, bw: PackedFloat32Array) -> float:
	if h < 0.3:
		return h
	var open := 0.0
	for i in OPEN.size():
		open += float(OPEN[i]) * bw[i]
	if open <= 0.01:
		return h
	var p := Vector2(x, z)
	var k := open * _free(p)
	if k <= 0.001:
		return h
	if RealmReaches.MARCH_BOUNDS.has_point(p):
		for e: Array in OLD_KEEP:
			k *= smoothstep(float(e[1]), float(e[2]), p.distance_to(e[0]))
			if k <= 0.001:
				return h
	k *= slot_free(p)
	if k <= 0.001:
		return h
	var m := _n_mound.get_noise_2d(x, z) * 0.26 + _n_mound2.get_noise_2d(x + 57.0, z - 91.0) * 0.09
	m *= 0.3 + 0.7 * smoothstep(-0.25, 0.45, _n_mound_k.get_noise_2d(x - 400.0, z + 250.0))
	if m < 0.0:
		m *= smoothstep(0.3, 1.5, h)
	var only_up := maxf(_wet(p), _road(z))
	if only_up > 0.0:
		m = lerpf(m, maxf(m, 0.0) * 0.6, only_up)
	return h + m * k


## (15 Dec, the visual audit of 14 Dec, item 6.) 1 on the Southern Downs (RealmLayout.REGIONS "downs", the world frame), easing to 0
## over 40 m outside them. RealmLand._base takes the hills' ridged crests, gullies and rock ledges down by it: at the land's 2 m
## grid they cut the chalk into knife ridges and 40-degree facets, the turf stretched down them and nothing growing there.
const DOWNS := Rect2(-232.5, 246.0, 465.0, 97.5)
static func chalk(x: float, z: float) -> float:
	var d := Vector2(maxf(maxf(DOWNS.position.x - x, 0.0), x - DOWNS.end.x), maxf(maxf(DOWNS.position.y - z, 0.0), z - DOWNS.end.y)).length()
	return 1.0 - smoothstep(0.0, 40.0, d)


## (15 Dec, the visual audit of 14 Dec, item 18.) What the range beyond the Realm's edge rises by (`out`: metres outside
## RealmLayout.BOUNDS, the horizon ring's ground): massifs and saddles some hundreds of metres long. Without them it stood at one
## height all round and its skyline was a row of like teeth. Nothing inside the edge moves (0 within 12 m of it).
static var _n_range := _noise(5110, 0.0032, 3)
static var _n_peak := _noise(5111, 0.0015, 2)
static func range_rise(x: float, z: float, out: float) -> float:
	if out <= 12.0:
		return 0.0
	return smoothstep(12.0, 110.0, out) * (_n_range.get_noise_2d(x, z) * 26.0 + maxf(_n_peak.get_noise_2d(x, z), -0.15) * 52.0)


## The Southern Downs' rolling chalk (RealmLayout._marches): the same amplitude the old sine grid had, as warped noise.
static func downs(x: float, z: float) -> float:
	var q := Vector2(x, z) + Vector2(_n_warp.get_noise_2d(x, z), _n_warp.get_noise_2d(x + 311.0, z - 173.0)) * 30.0
	return _n_downs.get_noise_2d(q.x, q.y) * 3.4 + _n_hill.get_noise_2d(x * 0.6, z * 0.6) * 0.8


## h lifted inside RISE to RISE_CLEAR over the water level there (eased out to the rim); elsewhere h.
static func _rise(p: Vector2, h: float) -> float:
	for e: Array in RISE:
		var w := 1.0 - smoothstep(float(e[1]), float(e[2]), p.distance_to(e[0]))
		if w <= 0.0:
			continue
		var wl := RealmLayout.water_level_at(p.x, p.y)
		var top := (POOL_Y if is_nan(wl) else wl) + RISE_CLEAR
		h = lerpf(h, maxf(h, top), w)
	return h


## 1 in open country, 0 on designed ground, eased between.
static func _free(p: Vector2) -> float:
	var f := 1.0
	for e: Array in KEEP:
		f = minf(f, smoothstep(float(e[1]), float(e[2]), p.distance_to(e[0])))
		if f <= 0.0:
			return 0.0
	for rd: Dictionary in RealmLayout.RAIDS:
		var rr := float(rd.r) + float(rd.fall)
		f = minf(f, smoothstep(rr + 4.0, rr + 26.0, p.distance_to(rd.c)))
	# the kept core (the rift and the summit, the Ossuary's pit) and the Ossuary's quarry face
	f = minf(f, smoothstep(10.0, 30.0, RealmLayout._out_dist(p, Rect2(Vector2(-30.0, -122.0) + Endgame.O2, Vector2(60.0, 110.0)))))
	# ... and the same rectangle where it stood before round 2 moved it by Endgame.O2 (30 Nov): the secrets' shortcut (the rift
	# rim's start ~(24, 4), the fen crest x 47-52 site_fen.gd, the stair and causeway placed for flat ground) stands on it,
	# and took up to +-6 m of swell once it was open country
	f = minf(f, smoothstep(10.0, 30.0, RealmLayout._out_dist(p, Rect2(-30.0, -122.0, 60.0, 110.0))))
	var ob := RealmLayout.OSSUARY
	f = minf(f, smoothstep(8.0, 28.0, RealmLayout._out_dist(p, Rect2(ob.position.x, ob.position.z, ob.size.x, ob.size.z))))
	# the White Pans (flat by design)
	f = minf(f, smoothstep(6.0, 24.0, RealmLayout._out_dist(p, RealmLayout.PANS)))
	# the Crowns' wall (shaped on its own) and the Realm's edge cliffs
	f *= smoothstep(-190.5, -154.5, p.y)
	var bd := RealmLayout.BOUNDS
	f *= smoothstep(12.0, 38.0, minf(minf(p.x - bd.position.x, bd.end.x - p.x), bd.end.y - p.y))
	# the March Wall stands on its crest. (30 Nov: held 24-44 m off, was 10-30: with the masks in the world frame the road
	# plain's raise lifted the flanks to within 0.5 m of the rim at x -232, so the crest no longer read)
	var side := -1 if p.x < 0.0 else 1
	f *= smoothstep(24.0, 44.0, absf(absf(p.x) - RealmMarch.wall_x(side, p.y)))
	return f


## Near the Sorrow (its valley and banks): 1 at the channel, 0 from 70 m off.
static func _wet(p: Vector2) -> float:
	if p.x > -150.0:
		return 0.0
	return 1.0 - smoothstep(20.0, 70.0, RealmLayout.river_near(p.x, p.y).x)


## The Pilgrims' Road's plain (z 58.5..103.5, the "road" region's rect, the road running along it): 1 on it, 0 from 36 m off.
static func _road(z: float) -> float:
	return 1.0 - smoothstep(0.0, 36.0, maxf(58.5 - z, z - 103.5))
