extends Control
## The ink layer of the world map: relief, woods, ways, the wall, houses, landmarks and lettering,
## drawn once from the data the map's worker thread gathered (ui/world_map.gd).

var data: Dictionary
var cinzel: Font
var serif: Font
const Labels := preload("res://ui/world_map_labels.gd")
const Towns := preload("res://core/world/realm/reach_towns_plan.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
## the Far Reaches' buildings that are houses on the sheet, and how large beside a cottage
const TOWN_HOUSES := {"FM_TitheBarn": 1.8, "FM_Farmhouse": 1.3, "FM_Cottage": 1.0, "RH_Hall": 1.5, "RH_House": 1.0, "RH_HouseB": 1.0,
	"RH_HouseLong": 1.2, "RH_Smokehouse": 0.7, "LL_Inn": 1.7, "LL_Stable": 1.4, "LL_Watch": 1.2, "LL_Store": 0.9}
const WATER := Color(0.33, 0.5, 0.56)
const WALL_GAP := 8.0                       ## half an opening in the March Wall on the sheet (the built ones are 13 m each way)
const K := 2.6
const O := Vector2(-630.0, -300.0)
const INK := Color(0.19, 0.12, 0.075)
const PAPER := Color(0.88, 0.8, 0.62)
const LEAF := Color(0.40, 0.50, 0.26, 0.85)
const HALO := Color(0.93, 0.86, 0.68, 0.95)

func _w(p: Vector2) -> Vector2:
	return (p - O) * K

func _hash(x: float, z: float) -> float:
	return fposmod(sin(x * 127.1 + z * 311.7) * 43758.5453, 1.0)

func _draw() -> void:
	for h: Vector3 in data.hills:
		_hill(_w(Vector2(h.x, h.y)), h.z)
	for m: Vector3 in data.peaks:
		_mountain(_w(Vector2(m.x, m.y)), m.z, _hash(m.x, m.y))
	for t: Vector3 in data.trees:
		_tree(_w(Vector2(t.x, t.y)), t.z * K)
	for q: Vector2 in data.dead:
		_stump(_w(q))
	for t: Vector3 in data.tufts:
		_tuft(_w(Vector2(t.x, t.y)), int(t.z), _hash(t.x, t.y))
	_ways()
	_wall()
	_places()
	_letters()

# -- relief

func _mountain(base: Vector2, h: float, r: float, big := 1.0) -> void:
	var s := clampf((h - 8.0) * 0.5 + 6.0, 6.0, 15.0) * K * big
	var hw := s * 0.92
	var jx := (r - 0.5) * hw * 0.6
	var a := base + Vector2(jx, -s)
	var l := base + Vector2(-hw, 0.0)
	var rt := base + Vector2(hw, 0.0)
	var ls := base + Vector2(-hw * 0.5 + jx * 0.4, -s * (0.52 + r * 0.1))
	var rs := base + Vector2(hw * 0.38 + jx * 0.3, -s * 0.48)
	draw_colored_polygon(PackedVector2Array([l, ls, a, rs, rt]), Color(0.84, 0.76, 0.58))
	draw_colored_polygon(PackedVector2Array([a, rs, rt, base + Vector2(jx * 0.3, 0.0)]), Color(0.45, 0.37, 0.27, 0.34))
	draw_polyline(PackedVector2Array([l, ls, a, rs, rt]), INK, 1.6, true)
	for i in 6:
		var t := 0.12 + 0.15 * i
		var p0 := a.lerp(rs, minf(t * 2.0, 1.0)) if t < 0.5 else rs.lerp(rt, (t - 0.5) * 2.0)
		var len := s * (0.55 - t * 0.45)
		draw_line(p0 + Vector2(-1.5, 3.0), p0 + Vector2(-hw * 0.14, len), Color(INK, 0.8), 1.2, true)
	draw_line(a + Vector2(-hw * 0.12, s * 0.2), a + Vector2(-hw * 0.2, s * 0.5), Color(INK, 0.55), 1.1, true)

func _hill(base: Vector2, h: float) -> void:
	var w := clampf(h * 0.9, 8.0, 14.0) * K
	var pts := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		pts.append(base + Vector2(lerpf(-w, w, t), -sin(t * PI) * w * 0.34))
	var poly := pts.duplicate()
	poly.append(base + Vector2(w, 0))
	poly.append(base + Vector2(-w, 0))
	draw_colored_polygon(poly, Color(0.84, 0.76, 0.58, 0.8))
	draw_polyline(pts, INK, 1.4, true)
	for i in 3:
		var x := lerpf(0.15, 0.55, i / 2.0) * w
		draw_line(base + Vector2(x, -w * 0.18), base + Vector2(x + 2.0, -w * 0.02), Color(INK, 0.7), 1.0, true)

func _tree(p: Vector2, r: float) -> void:
	draw_line(p + Vector2(0, r * 0.2), p + Vector2(0, r * 1.2), INK, 1.3, true)
	var c := p - Vector2(0, r * 0.35)
	draw_circle(c, r, LEAF)
	draw_arc(c, r, PI * 0.78, PI * 2.22, 16, INK, 1.3, true)
	draw_arc(c + Vector2(r * 0.15, r * 0.1), r * 0.55, PI * 0.1, PI * 0.9, 8, Color(INK, 0.5), 1.0, true)

func _stump(p: Vector2) -> void:
	draw_line(p, p + Vector2(0, -7), INK, 1.6, true)
	draw_line(p + Vector2(0, -4), p + Vector2(-3, -8), INK, 1.2, true)
	draw_line(p + Vector2(0, -5), p + Vector2(3, -9), INK, 1.2, true)

func _tuft(p: Vector2, kind: int, r: float) -> void:
	var col := Color(INK, 0.55)
	match kind:
		0, 3:
			draw_line(p, p + Vector2(-2.6, -4.6), col, 1.1, true)
			draw_line(p, p + Vector2(0.2, -5.4), col, 1.1, true)
			draw_line(p, p + Vector2(2.8, -4.4), col, 1.1, true)
		1:
			for dx in [-3.0, 0.0, 3.0]:
				draw_line(p + Vector2(dx, 0), p + Vector2(dx + r - 0.5, -7.0), Color(0.22, 0.3, 0.2, 0.75), 1.1, true)
			draw_line(p + Vector2(-5, 1), p + Vector2(5, 1), col, 1.0, true)
		2:
			draw_line(p + Vector2(-2, -2), p + Vector2(2, 2), col, 1.1, true)
			draw_line(p + Vector2(2, -2), p + Vector2(-2, 2), col, 1.1, true)

# -- ways and the wall

func _dashed(pts: PackedVector2Array, dash: float, gap: float, width: float, col: Color) -> void:
	var on := true
	var remain := dash
	for i in pts.size() - 1:
		var a := pts[i]
		var seg := a.distance_to(pts[i + 1])
		if seg < 0.01:
			continue
		var dir := (pts[i + 1] - a) / seg
		var t := 0.0
		while t < seg:
			var st := minf(remain, seg - t)
			if on:
				draw_line(a + dir * t, a + dir * (t + st), col, width, true)
			t += st
			remain -= st
			if remain <= 0.001:
				on = not on
				remain = dash if on else gap

func _ways() -> void:
	for path: Dictionary in RealmLayout.PATHS:
		var pts := PackedVector2Array()
		for q: Vector2 in path.pts:
			pts.append(_w(q))
		if String(path.id) == "road":
			_dashed(pts, 11.0, 5.5, 3.2, Color(INK, 0.92))
		else:
			_dashed(pts, 2.2, 6.0, 3.0, Color(INK, 0.85))

func _wall() -> void:
	var gates: Array = RealmLayout.MARCH_GATES
	for sx in [-1, 1]:
		var src: Array = RealmMarch.WALL_WEST if sx < 0 else RealmMarch.WALL_EAST
		var gz: float = (gates[0 if sx < 0 else 1] as Vector2).y
		var ruin_z0 := 1.0e9
		var ruin_z1 := -1.0e9
		for rn: Array in RealmMarch.RUINS:
			if int(rn[0]) == sx:
				ruin_z0 = float(rn[1])
				ruin_z1 = float(rn[2])
		var ways: Array = data.breaches.get(sx, [])       # where the wall was built open: the tracks' crossings, the camps, the fallen places
		var run := PackedVector2Array()
		var runs: Array[PackedVector2Array] = []
		var z := float((src[0] as Vector2).y)              # (the wall's own ends: it drew the old Realm's -112..242)
		var z_end := float((src[src.size() - 1] as Vector2).y)
		while z <= z_end:
			var open := absf(z - gz) < 6.0 or (z > ruin_z0 and z < ruin_z1)
			for bz: float in ways:
				open = open or absf(z - bz) < WALL_GAP
			if open:
				if run.size() > 1:
					runs.append(run)
				run = PackedVector2Array()
			else:
				run.append(_w(Vector2(RealmMarch.wall_x(sx, z), z)))
			z += 4.0
		if run.size() > 1:
			runs.append(run)
		for r: PackedVector2Array in runs:
			draw_polyline(r, Color(0.84, 0.76, 0.58, 0.9), 7.0, true)
			var off := PackedVector2Array()
			var off2 := PackedVector2Array()
			for q: Vector2 in r:
				off.append(q + Vector2(-3.5, 0))
				off2.append(q + Vector2(3.5, 0))
			draw_polyline(off, INK, 1.8, true)
			draw_polyline(off2, INK, 1.8, true)
		for sp: Dictionary in RealmMarch.SPURS:
			if int(sp.side) == sx:
				draw_line(_w(sp.base), _w(sp.tip), INK, 3.0, true)
				draw_rect(Rect2(_w(sp.tip) - Vector2(3, 3), Vector2(6, 6)), INK)
		for e: float in [gz - 6.0, gz + 6.0]:
			var g := _w(Vector2(RealmMarch.wall_x(sx, e), e))
			draw_rect(Rect2(g.x - 6.0, g.y - 6.0, 12.0, 12.0), PAPER)
			draw_rect(Rect2(g.x - 6.0, g.y - 6.0, 12.0, 12.0), INK, false, 2.0)

# -- settlements and landmarks

func _house(p: Vector2, ang: float, s := 1.0) -> void:
	var hw := 3.2 * K * s
	var hh := 2.3 * K * s
	var pts := PackedVector2Array()
	for q: Vector2 in [Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)]:
		pts.append(p + q.rotated(ang))
	draw_colored_polygon(pts, Color(0.92, 0.84, 0.68))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), INK, 1.7, true)
	draw_line(p + Vector2(-hw, 0).rotated(ang), p + Vector2(hw, 0).rotated(ang), INK, 1.4, true)
	draw_rect(Rect2(p + Vector2(hw * 0.45, -hh - 3.0 * s).rotated(ang), Vector2(3.0, 4.0) * s), INK)

func _tower(p: Vector2, s := 1.0) -> void:
	var w := 4.0 * s
	var h := 15.0 * s
	draw_rect(Rect2(p.x - w, p.y - h, w * 2.0, h), Color(0.92, 0.84, 0.68))
	draw_rect(Rect2(p.x - w, p.y - h, w * 2.0, h), INK, false, 1.8)
	for i in 3:
		draw_rect(Rect2(p.x - w + i * w * 0.8, p.y - h - 3.0 * s, w * 0.5, 3.5 * s), INK)
	draw_rect(Rect2(p.x - 1.0, p.y - h * 0.6, 2.0, 4.0 * s), INK)

func _cross(p: Vector2, s := 1.0) -> void:
	draw_line(p + Vector2(0, -4) * s, p + Vector2(0, 4) * s, INK, 1.4, true)
	draw_line(p + Vector2(-2.5, -1.5) * s, p + Vector2(2.5, -1.5) * s, INK, 1.4, true)

func _ruin(p: Vector2, s := 1.0) -> void:
	var w := 6.0 * K * s
	var h := 3.4 * K * s
	draw_polyline(PackedVector2Array([p + Vector2(-w, h), p + Vector2(-w, -h), p + Vector2(-w * 0.2, -h)]), INK, 1.8, true)
	draw_polyline(PackedVector2Array([p + Vector2(w * 0.4, -h), p + Vector2(w, -h), p + Vector2(w, h), p + Vector2(w * 0.2, h)]), INK, 1.8, true)
	draw_line(p + Vector2(-w, h), p + Vector2(-w * 0.5, h), INK, 1.8, true)
	_cross(p + Vector2(0, -h - 5.0), s)

func _places() -> void:
	var hs: PackedVector3Array = data.houses
	for h in hs:
		_house(_w(Vector2(h.x, h.y)), h.z)
	# the Kindled Keg is the largest house in Hearthward
	var tv := RealmLayout.TAVERN
	_house(_w(tv.get_center()), 0.0, 1.9)
	_house(_w(_built("r37s_hut", Vector2(-20.9, 282.3))), 0.0)       # the shepherd's hut on the downs
	for k in 5:
		_mound(RealmLayout.BARROWS_C + Vector2.from_angle(TAU * k / 5.0 + 0.4) * (7.0 + 5.0 * _hash(float(k), 3.0)))
	_mound(_built("holds_hall", Vector2(-232.5, -1.5)), 1.5)         # the Rooted Holds: the hall-mound, the three earth-houses round their fire
	for k in 3:
		_mound(_built("holds_houses", Vector2(-225.75, 20.25)) + Vector2.from_angle(TAU * k / 3.0 + 0.5) * 5.0)
	_ruin(_w(RealmLayout.CHAPEL_C))
	# the henge: a ring of standing stones round the altar
	var hc := _w(RealmLayout.HENGE_C)
	for k in 9:
		var q := hc + Vector2.from_angle(TAU * k / 9.0) * 9.0 * K
		draw_rect(Rect2(q.x - 2.0, q.y - 5.0, 4.0, 8.0), INK)
	draw_circle(hc, 3.0, Color(INK, 0.8))
	# the spire, the keep on the summit, the oak, the well, the furnace
	_tower(_w(RealmLayout.SPIRE_C), 1.3)
	_tower(_w(Vector2(0.0, -104.0) + Endgame.O2), 1.9)            # (the far north-east: Endgame)
	var oak := _w(RealmLayout.OAK_C)
	for k in 5:
		var lobe := oak + Vector2.from_angle(TAU * k / 5.0) * 7.0 * K
		draw_circle(lobe, 5.5 * K, LEAF)
		draw_arc(lobe, 5.5 * K, 0.0, TAU, 18, Color(INK, 0.9), 1.6, true)
	draw_circle(oak, 6.0 * K, LEAF)
	draw_arc(oak, 6.0 * K, 0.0, TAU, 18, INK, 1.8, true)
	draw_line(oak + Vector2(0, 6.0 * K), oak + Vector2(0, 11.0 * K), INK, 3.0, true)
	var wc := _w(RealmLayout.WELL_C)
	draw_arc(wc, RealmLayout.WELL_R * K, 0.0, TAU, 48, Color(INK, 0.85), 1.6, true)
	draw_arc(wc, (RealmLayout.WELL_R + 3.0) * K, 0.0, TAU, 48, Color(INK, 0.4), 1.0, true)
	var fc := _w(_built("foundry_furnace", Vector2(196.5, -183.0)))
	draw_rect(Rect2(fc.x - 12, fc.y - 7, 24, 14), Color(0.92, 0.84, 0.68))
	draw_rect(Rect2(fc.x - 12, fc.y - 7, 24, 14), INK, false, 1.8)
	draw_rect(Rect2(fc.x + 4, fc.y - 20, 5, 14), INK)
	draw_arc(fc + Vector2(8, -24), 4.0, PI * 0.8, PI * 2.2, 8, Color(INK, 0.5), 1.2, true)
	# the Waiting Field: ranks of crosses, and the mausoleum at its head
	for ix in 5:
		for iz in 3:
			_cross(_w(Vector2(-63.0 + ix * 7.0, 173.0 + iz * 7.0)), 0.9)
	_ruin(_w(_built("necro_mausoleum", Vector2(-37.0, 203.5))), 0.7)
	# the quarry's terraces: benches round the pit, open to the south where the way comes in
	var qc := _w(RealmLayout.QUARRY_C)
	for k in 4:
		draw_arc(qc, (11.0 + k * 5.0) * K, PI * 0.66, PI * 2.34, 32, Color(INK, 0.85), 1.5, true)
	# the empty plinth in the old valley: a stepped block, his two feet still on it
	var pl := Vector2(-306.0, -172.5)
	for sz: float in [15.0, 10.0]:
		var pr := Rect2(_w(pl - Vector2(sz, sz)), Vector2(sz, sz) * 2.0 * K)
		draw_rect(pr, Color(0.78, 0.7, 0.54, 0.9))
		draw_rect(pr, INK, false, 1.8)
	for fx: float in [-3.5, 3.5]:
		var foot := Rect2(_w(pl + Vector2(fx - 2.0, -4.0)), Vector2(4.0, 8.0) * K)
		draw_rect(foot, Color(0.62, 0.55, 0.42))
		draw_rect(foot, INK, false, 1.4)
	# the siege lines: two rings of earthwork round the fallen Hierarch, face up, the engines and the tower on the north
	var hdc := Vector2(-309.0, 205.5)
	var sc := _w(hdc)
	_dashed_arc(sc, 36.0 * K, 4.0, 4.0)
	var bd := Vector2(0.2, 0.98).normalized()
	var br := Vector2(-bd.y, bd.x)
	var hp := PackedVector2Array()
	for q: Vector2 in [Vector2(24, -10), Vector2(34, -15), Vector2(50, -13), Vector2(58, -9), Vector2(58, 8), Vector2(50, 13), Vector2(36, 15), Vector2(24, 10)]:
		hp.append(_w(hdc + bd * q.x + br * q.y))
	draw_colored_polygon(hp, Color(0.78, 0.7, 0.54, 0.9))
	hp.append(hp[0])
	draw_polyline(hp, INK, 1.8, true)
	var arm := PackedVector2Array()
	for q: Vector2 in [Vector2(36, 11), Vector2(47, 22), Vector2(40, 33)]:
		arm.append(_w(hdc + bd * q.x + br * q.y))
	draw_polyline(arm, INK, 3.2, true)
	draw_circle(sc, 20.0 * K * 0.6, Color(0.78, 0.7, 0.54))
	draw_arc(sc, 20.0 * K * 0.6, 0.0, TAU, 14, INK, 1.6, true)
	_tower(_w(Vector2(-275.0, 185.5)), 1.0)
	# the salt pans (evaporation beds: a pale wash, ruled), the boiling house between the two fields, and the derricks
	for pan: Vector2 in data.pans:
		var pr := Rect2(_w(pan - Vector2(3.7, 2.9)), Vector2(7.4, 5.8) * K)
		draw_rect(pr, Color(0.86, 0.82, 0.68, 0.4))
		for ry in 2:
			var yy := pr.position.y + pr.size.y * (ry + 1) / 3.0
			draw_line(Vector2(pr.position.x + 2.0, yy), Vector2(pr.end.x - 2.0, yy), Color(INK, 0.4), 1.0)
		draw_rect(pr, Color(INK, 0.9), false, 1.4)
	_house(_w(_built("saltworks", Vector2(348.0, 235.5))), 0.0, 1.5)
	for d: Vector3 in Pilot.DERRICKS:
		_derrick(_w(Vector2(d.x, d.y)))
	# the Anchorites' cells in the cliff face, along the north of the terrace
	var ah: Vector2 = RealmLayout.raid("anchorhold").c
	for k in 6:
		var cp := _w(ah + Vector2((k - 2.5) * 9.0, -13.0 - 2.0 * float(k % 2)))
		draw_rect(Rect2(cp.x - 3, cp.y - 2, 6, 8), INK)
		draw_arc(cp + Vector2(0, -2), 3.0, PI, TAU, 6, INK, 1.4, true)
	_towns()
	_reaches()

## Where a place stands as built (ui/world_map_util.gd built), or where it was designed.
func _built(poi: String, designed: Vector2) -> Vector2:
	return data.built.get(poi, designed)

func _mound(at: Vector2, s := 1.0) -> void:
	var p := _w(at)
	draw_arc(p, 6.5 * s, PI, TAU, 10, INK, 1.6, true)
	draw_line(p + Vector2(-6.5, 0) * s, p + Vector2(6.5, 0) * s, INK, 1.2, true)

## A tall lattice tower with braces, a crown block and a base.
func _derrick(dp: Vector2) -> void:
	draw_polyline(PackedVector2Array([dp + Vector2(-8, 10), dp + Vector2(-2.5, -18), dp + Vector2(2.5, -18), dp + Vector2(8, 10)]), INK, 1.7, true)
	for by: float in [-10.0, -2.0, 5.0]:
		var hw := 2.5 + (by + 18.0) * 0.2
		draw_line(dp + Vector2(-hw, by), dp + Vector2(hw, by), INK, 1.2, true)
		draw_line(dp + Vector2(-hw, by), dp + Vector2(hw * 0.4, by + 7.0), Color(INK, 0.8), 1.0, true)
	draw_rect(Rect2(dp + Vector2(-3.5, -21.0), Vector2(7.0, 3.5)), INK)
	draw_line(dp + Vector2(-11, 10), dp + Vector2(11, 10), INK, 1.8, true)

# -- the Far Reaches

## Reedholm, Fallowmere and Lastlight, house by house from the plan they are built from.
func _towns() -> void:
	for wk: Dictionary in Towns.WALKS:                       # Reedholm's boardwalks
		for i in (wk.pts as Array).size() - 1:
			draw_line(_w(wk.pts[i]), _w(wk.pts[i + 1]), Color(INK, 0.7), 2.0, true)
	for wl: Dictionary in Towns.WALLS:
		_curtain(Towns.WALL_CORNERS[wl.a], Towns.WALL_CORNERS[wl.b], wl.breaks)
	for c: Vector2 in Towns.WALL_CORNERS:
		_tower(_w(c) + Vector2(0.0, 6.0), 0.9)
	for pc: Array in Towns.PIECES:
		var at := _w(Vector2(float(pc[2]), float(pc[3])))
		if TOWN_HOUSES.has(pc[1]):
			var foot: Rect2 = Towns.KIND[pc[1]].rect
			_house(at, -float(pc[4]) + (PI * 0.5 if foot.size.y > foot.size.x else 0.0), TOWN_HOUSES[pc[1]])
		elif pc[1] == "LL_LampTower" or pc[1] == "FM_Dovecote":
			_tower(at + Vector2(0.0, 8.0), 1.3 if pc[1] == "LL_LampTower" else 0.8)

## A town wall from `a` to `b` (world xz), open where a gate breaks it.
func _curtain(a: Vector2, b: Vector2, breaks: Array) -> void:
	var dir := (b - a).normalized()
	var from := a
	var stops: Array[Vector2] = []
	for br: Array in breaks:
		var half: float = Towns.BREAK_W[br[0]] * 0.5
		var mid := Vector2(float(br[1]), a.y) if absf(dir.x) > 0.5 else Vector2(a.x, float(br[1]))
		stops.append(mid - dir * half)
		stops.append(mid + dir * half)
	stops.append(b)
	for i in range(0, stops.size(), 2):
		var n := Vector2(-dir.y, dir.x) * 2.6
		draw_line(_w(from), _w(stops[i]), Color(0.84, 0.76, 0.58, 0.9), 5.2, true)
		draw_line(_w(from) + n, _w(stops[i]) + n, INK, 1.6, true)
		draw_line(_w(from) - n, _w(stops[i]) - n, INK, 1.6, true)
		if i + 1 < stops.size():
			from = stops[i + 1]
			for g: Vector2 in [_w(stops[i]), _w(from)]:
				draw_rect(Rect2(g - Vector2(4, 4), Vector2(8, 8)), PAPER)
				draw_rect(Rect2(g - Vector2(4, 4), Vector2(8, 8)), INK, false, 1.8)

## Three short strokes of water under a drowned thing.
func _ripples(p: Vector2, w: float) -> void:
	for k in 3:
		var y := p.y + 5.0 * float(k)
		var hw := w * (1.0 - 0.22 * float(k))
		draw_line(Vector2(p.x - hw, y), Vector2(p.x - hw * 0.2, y), WATER, 1.8, true)
		draw_line(Vector2(p.x + hw * 0.1, y), Vector2(p.x + hw, y), WATER, 1.8, true)

## The signature places of the Far Reaches, one glyph each.
func _reaches() -> void:
	# the Falling Mountain: the peak, and the Sorrow falling from its cleft into the pool
	var peak := _w(LandmarkSites.SUMMIT) + Vector2(0.0, 44.0)
	_mountain(peak, 38.0, 0.62, 1.9)
	var foot := _w(LandmarkSites.POOL_C + LandmarkSites.fall_dir() * LandmarkSites.POOL_R)
	for dx: float in [-3.0, 0.0, 3.0]:
		draw_line(foot + Vector2(dx - 4.0, -34.0 + absf(dx)), foot + Vector2(dx, 2.0), Color(0.9, 0.93, 0.92) if dx == 0.0 else WATER, 2.4, true)
	draw_arc(_w(LandmarkSites.POOL_C), LandmarkSites.POOL_R * K, 0.0, TAU, 32, INK, 1.6, true)
	# the Broken Keep on its crag: the standing tower, the stump, and the wall come down between them
	var kp := _w(RealmReaches.KEEP_C)
	_tower(kp + Vector2(-13.0, 12.0), 1.7)
	draw_polyline(PackedVector2Array([kp + Vector2(-6, 0), kp + Vector2(0, -5), kp + Vector2(3, 2), kp + Vector2(8, 1), kp + Vector2(10, -9), kp + Vector2(14, -5), kp + Vector2(19, -12), kp + Vector2(19, 12), kp + Vector2(-6, 12)]), INK, 1.8, true)
	# the King's Barrow, its door to the south, and the stone row on the ridge
	_mound(Vector2(-517.5, 211.5), 2.0)
	var bd := _w(Vector2(-517.5, 211.5))
	draw_rect(Rect2(bd + Vector2(-2.5, -6.0), Vector2(5.0, 6.0)), INK)
	for k in 6:
		var st := _w(Vector2(-450.0, 175.5 + (k - 2.5) * 7.0))
		draw_rect(Rect2(st + Vector2(-1.8, -6.0), Vector2(3.6, 7.0)), INK)
	# the Long Arches: the aqueduct bay by bay, the fallen span left open
	var base := _w(Vector2(0.0, RealmReaches.ARCH_Z)).y + 8.0
	var piers: PackedFloat32Array = data.arches[0]
	for k in piers.size():
		var px := _w(Vector2(piers[k], 0.0)).x
		draw_rect(Rect2(px - 2.6, base - 24.0, 5.2, 24.0), PAPER)
		draw_rect(Rect2(px - 2.6, base - 24.0, 5.2, 24.0), INK, false, 1.4)
		if k == piers.size() - 1 or k == int(data.arches[1]):
			continue
		var nx := _w(Vector2(piers[k + 1], 0.0)).x
		draw_arc(Vector2((px + nx) * 0.5, base - 11.0), (nx - px) * 0.5 - 3.6, PI, TAU, 14, INK, 1.6, true)
		for dy: float in [24.0, 30.0]:
			draw_line(Vector2(px, base - dy), Vector2(nx, base - dy), INK, 1.7, true)
	# the Moonbridge: the rock arch on the crest, the ring of stones under it
	var mb := _w(LandmarkSites.ARCH_C)
	var rock := PackedVector2Array()
	for k in 17:                                             # filled, so it stands out from the crest's own strokes
		rock.append(mb + Vector2(0.0, 12.0) + Vector2.from_angle(PI + PI * k / 16.0) * 30.0)
	for k in 17:
		rock.append(mb + Vector2(0.0, 12.0) + Vector2.from_angle(TAU - PI * k / 16.0) * 19.0)
	draw_colored_polygon(rock, PAPER)
	for q: Array in [[30.0, 2.4], [19.0, 1.8]]:
		draw_arc(mb + Vector2(0.0, 12.0), q[0], PI, TAU, 24, INK, q[1], true)
	for sx: float in [-1.0, 1.0]:
		draw_line(mb + Vector2(sx * 30.0, 12.0), mb + Vector2(sx * 19.0, 12.0), INK, 1.8, true)
	for k in 5:
		draw_rect(Rect2(mb + Vector2(-13.0 + k * 6.0, 9.0 + (2.0 if k % 2 == 0 else 5.0)), Vector2(2.6, 6.0)), INK)
	# the Drowned Tower, leaning on its isle in Stillwater
	draw_set_transform(_w(LandmarkSites.ISLE), 0.16, Vector2.ONE)
	_tower(Vector2(0.0, 10.0), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_ripples(_w(LandmarkSites.ISLE) + Vector2(0.0, 14.0), 18.0)
	# the Drowned Nave: roofless walls standing in the mere
	var nv := _w(RealmReaches.NAVE_C)
	_ruin(nv, 2.2)
	_ripples(nv + Vector2(0.0, 25.0), 34.0)
	# the Cairn Tower: courses of piled stone, each narrower
	var ct := _w(_built("cairn_tower", Vector2(490.5, 469.5))) + Vector2(0.0, 12.0)
	for k in 5:
		var cw := 24.0 - 4.4 * float(k)
		draw_rect(Rect2(ct + Vector2(-cw * 0.5, -6.5 * float(k + 1)), Vector2(cw, 6.5)), PAPER)
		draw_rect(Rect2(ct + Vector2(-cw * 0.5, -6.5 * float(k + 1)), Vector2(cw, 6.5)), INK, false, 1.5)
	# the Bellfall: the bell in the crater it made
	var bf := _w(RealmReaches.CRATER_C)
	_dashed_arc(bf, 13.0 * K, 6.0, 5.0)
	draw_polyline(PackedVector2Array([bf + Vector2(-8, 7), bf + Vector2(-5, 3), bf + Vector2(-4, -6), bf + Vector2(0, -9), bf + Vector2(4, -6), bf + Vector2(5, 3), bf + Vector2(8, 7), bf + Vector2(-8, 7)]), INK, 1.8, true)

func _dashed_arc(c: Vector2, r: float, dash_deg: float, gap_deg: float) -> void:
	var a := 0.0
	while a < 360.0:
		draw_arc(c, r, deg_to_rad(a), deg_to_rad(a + dash_deg * 2.0), 4, Color(INK, 0.85), 1.6, true)
		a += (dash_deg + gap_deg) * 2.0

# -- lettering

func _width(font: Font, s: String, size: int, spacing: float) -> float:
	var w := 0.0
	for ch in s:
		w += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return w - spacing

func _letter(font: Font, s: String, c: Vector2, size: int, col: Color, spacing: float) -> void:
	var x := c.x - _width(font, s, size, spacing) * 0.5
	for ch in s:
		var p := Vector2(x, c.y + size * 0.35)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 9, HALO)
		draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		draw_string(font, p + Vector2(0.9, 0.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing

## Region names are lettered live by ui/world_map_labels.gd; only the marginal ones are inked here.
func _letters() -> void:
	# a few marginal names in the book hand
	_along(Vector2(-346.5, 129.0), Vector2(-336.0, 114.0), "the Sorrow")
	# (beside standing stretches, on their outer side, so the wall's openings stay in sight; in the west it is down from z 151 to 280)
	for ln: Array in Labels.INKED.slice(1):
		_along(ln[0], ln[1], "the March Wall", 27)

func _along(a: Vector2, b: Vector2, text: String, size := 34) -> void:
	var d := b - a
	var ang := d.angle()
	if absf(ang) > PI * 0.5:
		ang += PI
	var ctr := _w((a + b) * 0.5)
	draw_set_transform(ctr, ang, Vector2.ONE)
	_letter(serif, text, Vector2.ZERO, size, Color(0.1, 0.055, 0.03), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
