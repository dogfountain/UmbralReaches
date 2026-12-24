extends RefCounted
## CLIMBS (the world pass: verticality with a reason): twelve places to go up, each ending in a view and a find.
##   broken towers  six open, ruined watchtowers (a 6 m square shaft, 13 m, its walls breached, an outside stair of two
##                  flights with a landing climbing two faces, a top deck with a parapet gap, a fire in a ring, a chest) in the
##                  wild ground off the ways
##   cliff stairs   six stairs cut up steep ground (8-16 m of rise over 18-32 m, a wall each side, a lantern half
##                  way), ending on a hill's brow: a viewpoint platform with a stone seat, a post lantern and a chest
## Stairs are the kit's (ramp collision under each tread), the ground over a cliff stair is cut by a WorldLanes flight, every
## step WK.RISER (0.22 m) where the kit draws it; each place is a kit (its walls faded at 150 m, where a tower hands over to its own far silhouette and its
## fire stays lit to the horizon), a discovery (world_poi), and sets group `climb` with `find_at`.
## Found by sampling: towers on flat dry ground 12+ m off every way and 70 m apart (WK.place_first on a shuffled grid), each turned
## so its stair's foot faces the nearest way; stairs where the ground rises 8+ m to a brow it falls away from. Nothing on a site, a way, the
## March Wall or ground nobody can walk to (_reached): a climb is a promise that the top can be stood on.
## Build-time only. No class_name.

const SELF := "res://core/world/realm/wonders/r39/climbs.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")

const GRADE := 0.75                     ## the steepest a flight may be (rise a metre; the wanderer walks up to 46 degrees, this is 37)
const BANK := 3.0                       ## a cut stair's side wall is never higher over its treads (a deeper cut is refused)
const BARRED := ["hearth", "summit", "rift", "ossuary", "henge"]      ## as the caves and the hermits: designed ground, or cut off from it

var _placed: Array[Vector2] = []


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7272
	# the search is stored (wonder_plan.gd): a warm boot builds the towers and stairs the last one picked, in the same order
	var pk := Plan.key("climbs", SELF)
	var stored: Variant = Plan.load_plan(pk, SELF)
	if stored is Dictionary:
		var sd: Dictionary = stored
		for e: Array in (sd.towers as Array):
			_tower(root, int(e[0]), e[1] as Vector2, float(e[2]), float(e[3]), float(e[4]) if e.size() > 4 else 0.0, rng)
		print(String((sd.log as Array)[0]))
		for e: Array in (sd.stairs as Array):
			_stair(root, int(e[0]), e[1] as Vector2, e[2] as Vector2, rng)
		print(String((sd.log as Array)[1]))
		return
	var picks_t: Array = []
	var picks_s: Array = []
	var logs: Array = []
	var tt := {}
	var towers := 0
	var tried := 0
	for c: Vector2 in WK.grid(7272, 30.0, 24.0):
		if towers >= 6:
			break
		tried += 1
		if not _free(c, 12.0, 70.0, tt):
			continue
		if WK.wet(c.x, c.y):
			WK.rej(tt, "water")
			continue
		if WK.in_town(c, 10.0):
			WK.rej(tt, "town")
			continue
		if WK.site_hit(Rect2(c - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 1.0):
			WK.rej(tt, "site")
			continue
		var f := WK.place_first([c], Vector2(6.0, 6.0), [0.0], 3.0)
		if float(f.bad) > 0.0:
			WK.rej(tt, "slope")
			continue
		var yaw := _facing(f.pos as Vector2)
		var foot := _foot(Vector3(c.x, float(f.hi) + 0.2, c.y), Basis(Vector3.UP, yaw))
		if foot == Vector3.INF or WK.wet(foot.x, foot.z) or RealmLayout.path_dist(Vector2(foot.x, foot.z)) < 3.0 \
				or WK.site_hit(Rect2(foot.x - 2.0, foot.z - 2.0, 4.0, 4.0), 1.0) or not _reached(Vector2(foot.x, foot.z)):
			WK.rej(tt, "stair")
			continue
		picks_t.append([towers, f.pos, float(f.lo), float(f.hi), yaw])
		_tower(root, towers, f.pos, float(f.lo), float(f.hi), yaw, rng)
		_placed.append(f.pos)
		towers += 1
	logs.append("WONDER climbs towers: %d of 6 (%d candidates tried); rejected: %s" % [towers, tried, WK.rejected(tt)])
	print(logs[0])
	# cliff stairs: every 12 m grid point is a foot; the first of eight directions that climbs 8-16 m to a brow (then 5-16 m if too few) is the stair
	var st := {}
	var stairs := 0
	tried = 0
	var feet := WK.grid(7273, 12.0, 30.0)
	for min_rise: float in [8.0, 5.0]:
		for p: Vector2 in feet:
			if stairs >= 6:
				break
			tried += 1
			if not _free(p, 10.0, 70.0, st):
				continue
			if WK.wet(p.x, p.y):
				WK.rej(st, "water")
				continue
			var made := false
			for q in 8:
				var a := TAU * float(q) / 8.0 + p.x
				var top := _brow(p, Vector2(cos(a), sin(a)), min_rise)
				if top == Vector2.INF or not _clear(p, top, st):
					continue
				picks_s.append([stairs, p, top])
				_stair(root, stairs, p, top, rng)
				_placed.append(p)
				stairs += 1
				made = true
				break
			if not made:
				WK.rej(st, "rise")
		if stairs >= 6:
			break
	logs.append("WONDER climbs stairs: %d of 6 (%d feet tried); rejected: %s" % [stairs, tried, WK.rejected(st)])
	print(logs[1])
	Plan.save_plan(pk, SELF, {"towers": picks_t, "stairs": picks_s, "log": logs})


## The tower's yaw: its stair's foot (local -Z, then west along the south face) turned toward the nearest way (WK.way_dir; 30 Nov,
## the assets audit: all six stood unturned, one model facing one way, met a, b, c along the road).
static func _facing(c: Vector2) -> float:
	var d := WK.way_dir(c)
	if d == Vector2.ZERO:
		return fposmod(c.x * 0.37 + c.y * 0.11, TAU)          # no way near: a turn of its own, from where it stands
	# local -Z = (-sin yaw, -cos yaw) on the ground: the stair side looks along `d`
	return atan2(-d.x, -d.y)


## Where a tower's first flight starts on the ground (o its floor's middle): along the south face from its landing's west end, 8.5 m out
## and further where the land falls away, so the flight never passes GRADE; INF past 12.5 m.
static func _foot(o: Vector3, b: Basis) -> Vector3:
	var run := 8.5
	while run < 12.6:
		var f := o + b * Vector3(-4.5 - run, 0.0, -4.9)
		f.y = WK.h(f.x, f.z) + 0.1
		if o.y + 6.0 - f.y <= run * GRADE:
			return f
		run += 0.5
	return Vector3.INF


## The first brow up `d` from the foot `p`: 18-32 m out, `min_rise` to 16 m up at no more than GRADE * 0.85, its viewpoint's 7 m square no
## more than a hand under the hill and the land beyond it lower. INF when the hill goes on rising.
static func _brow(p: Vector2, d: Vector2, min_rise: float) -> Vector2:
	var y0 := WK.h(p.x, p.y)
	var n := Vector2(-d.y, d.x)
	for i in 8:
		var run := 18.0 + 2.0 * float(i)
		var top := p + d * run
		if not RealmLayout.BOUNDS.grow(-14.0).has_point(top + d * 8.0):
			return Vector2.INF
		var yt := WK.h(top.x, top.y)
		if yt - y0 < min_rise or yt - y0 > minf(16.0, run * GRADE * 0.85):
			continue
		var over := -INF
		for u: float in [-3.5, 0.0, 3.5]:
			for v: float in [0.5, 3.0, 6.5]:
				var q := top + d * v + n * u
				over = maxf(over, WK.h(q.x, q.y))
		var far := top + d * 13.0
		if over <= yt + 0.7 and WK.h(far.x, far.y) < yt - 0.3:
			return top
	return Vector2.INF


## Is the whole of a stair from `p` to `top` and its viewpoint (every 2 m, the foot's approach to the platform's far edge) free of the
## ways, the March Wall, the sites, the water and the barred regions, its cut no deeper than BANK, and its foot in reach?
static func _clear(p: Vector2, top: Vector2, t: Dictionary) -> bool:
	if WK.region_at(p) in BARRED or WK.region_at(top) in BARRED:
		return WK.rej(t, "region")
	var d := (top - p).normalized()
	var run := p.distance_to(top)
	var v := -2.0
	while v < run + 9.0:
		var q := p + d * v
		if RealmLayout.path_dist(q) < 8.0:
			return WK.rej(t, "way")
		if RealmMarch.barrier_dist(q) < 7.0:
			return WK.rej(t, "march wall")
		if WK.wet(q.x, q.y):
			return WK.rej(t, "water")
		if WK.site_hit(Rect2(q - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), 1.0):
			return WK.rej(t, "site")
		v += 2.0
	var a3 := Vector3(p.x, WK.h(p.x, p.y), p.y)
	var t3 := Vector3(top.x, WK.h(top.x, top.y) + 0.4, top.y)
	var s3 := Vector3(d.x, 0.0, d.y).cross(Vector3.UP)
	for j in 8:
		if maxf(_bank(a3, t3, s3, j), _bank(a3, t3, -s3, j)) > BANK:
			return WK.rej(t, "bank")
	return true if _reached(p) else WK.rej(t, "cut off")


## How high over the treads the wall of eighth `j` of the flight a3 -> t3 stands on side `out`: 0.3 over the bank the stamp leaves behind
## it (the hill 3.5 and 5 m out, less the share of the cut that its 4 m falloff carries there), 1.3 m at least.
static func _bank(a3: Vector3, t3: Vector3, out: Vector3, j: int) -> float:
	var wh := 1.3
	for e: float in [0.0, 0.5, 1.0]:
		var q := a3.lerp(t3, (float(j) + e) / 8.0)
		var edge := q + out * 3.0
		var cut := maxf(0.0, WK.h(edge.x, edge.z) - q.y + 0.35)
		for u: Vector2 in [Vector2(3.5, 0.95), Vector2(5.0, 0.5)]:
			var g := q + out * u.x
			wh = maxf(wh, WK.h(g.x, g.z) - cut * u.y + 0.3 - q.y)
	return wh


## Can `p` be walked to from a way? A flood over the land's own 2 m grid (dry, no step steeper than 44 degrees), out to 140 m.
static func _reached(p: Vector2) -> bool:
	var seen := {Vector2i.ZERO: true}
	var open: Array[Vector2i] = [Vector2i.ZERO]
	var at := 0
	while at < open.size():
		var c := open[at]
		at += 1
		var q := p + Vector2(c) * 2.0
		if RealmLayout.path_dist(q) < 3.0:
			return true
		var y := WK.h(q.x, q.y)
		for n: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var m := c + n
			if seen.has(m) or m.length_squared() > 4900:
				continue
			var g := p + Vector2(m) * 2.0
			if absf(WK.h(g.x, g.y) - y) < 1.93 and not WK.wet(g.x, g.y):
				seen[m] = true
				open.append(m)
	return false


func _free(c: Vector2, path_min: float, spacing: float, t: Dictionary) -> bool:
	if RealmLayout.path_dist(c) < path_min:
		return WK.rej(t, "way")
	for q: Vector2 in _placed:
		if q.distance_to(c) < spacing:
			return WK.rej(t, "spacing")
	return true


func _tower(root: Node, i: int, c: Vector2, lo: float, hi: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var k := WK.new()
	k.setup(root, "ClimbTower%d" % i, 7400 + i)
	var reg := WK.region_at(c)
	k.poi("climb_tower_%d" % i, "A Broken Watchtower", "a stair on its outside, and the whole valley from the top", reg if reg != "" else "road")
	k.host.add_to_group("climb")
	var b := Basis(Vector3.UP, yaw)
	var y0 := hi + 0.2
	var low := lo - 0.9
	var o := Vector3(c.x, y0, c.y)
	var foot := _foot(o, b)
	var west := (b.inverse() * (foot - o)).x - 1.0             # the stair's foot, 13-17 m west of the shaft along the south face
	WK.reserve("climb_tower_%d" % i, c + _xz(b * Vector3((west + 8.0) * 0.5, 0.0, 0.0)), Vector2((8.0 - west) * 0.5, 7.0), yaw, lo, hi + 16.0)
	if not k.cached(WK.fp(SELF, ["tower", i, o, yaw, WK.tsig(c, 10.0)])):
		# the shaft, its merlons, the landing and its posts, the second flight, the deck and its hearth stones are a modelled glb
		# (wonder_climb_tower.glb, tools/blender/wonder_towers.py, placed below); the kit lays the same blocks with its visual off
		# the footing: a plain stone plinth from the lowest ground under the tower up to its floor (grounding check: the model's base stands
		# at the highest ground and its core hung 2-6 m over the hillside's low side, its collision block had no look)
		var flo := low
		for q: Vector2 in [Vector2(3.7, 3.7), Vector2(-3.7, 3.7), Vector2(3.7, -3.7), Vector2(-3.7, -3.7), Vector2(3.7, 0.0), Vector2(-3.7, 0.0), Vector2(0.0, 3.7), Vector2(0.0, -3.7)]:
			var gq := o + b * Vector3(q.x, 0.0, q.y)
			flo = minf(flo, WK.h(gq.x, gq.z) - 0.9)
		# (the plinth and the first flight are the kit's own, drawn in the model's hewn stone: 30 Nov, the assets audit: they were the
		# kit's abbey ashlar beside the model's hewn courses, two stones on one small tower)
		k.kit.box(WK.HEWN, Vector3(o.x, (flo + y0 - 0.02) * 0.5, o.z), Vector3(7.2, y0 - flo - 0.02, 7.2), b, true, 0.86)      # (7.2 wide and 2 cm under the model's base: its sides were flush with the core's and z-fought)
		for q: Vector2 in [Vector2(-3.0, -4.4), Vector2(4.8, -5.4)]:
			# the landing's two posts end at the model's base, the highest ground under the shaft: a footing takes each down to the turf
			var pq := o + b * Vector3(q.x, 0.0, q.y)
			var pg := INF
			for e: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
				pg = minf(pg, WK.h(pq.x + e.x, pq.z + e.y) - 0.9)
			pg = minf(pg, y0 - 0.5)
			k.kit.box(WK.HEWN, Vector3(pq.x, (pg + y0 + 0.1) * 0.5, pq.z), Vector3(1.0, y0 + 0.1 - pg, 1.0), b, true, 0.88)
		k.kit.visual = false
		# the shaft: four walls 0.9 thick, breached (one low section, a window slit each side), 13 m
		var h := 13.0
		k.kit.box("stone_big", o + b * Vector3(0.0, h * 0.5, -3.0), Vector3(6.0, h, 0.9), b, true, 0.98)
		k.kit.box("stone_big", o + b * Vector3(0.0, h * 0.5 - 2.0, 3.0), Vector3(6.0, h - 4.0, 0.9), b, true, 0.98)
		k.kit.box("stone_big", o + b * Vector3(-3.0, h * 0.5, 0.0), Vector3(0.9, h, 5.2), b, true, 0.98)
		k.kit.box("stone_big", o + b * Vector3(3.0, h * 0.5 - 3.0, 0.0), Vector3(0.9, h - 6.0, 5.2), b, true, 0.98)
		# broken merlons on the south wall's head (map audit, 18 Nov: they stood on the north wall's line at 11-13.7 m, but that
		# wall is breached to 9 m, so four black blocks hung 2-4 m in the air round every tower's top)
		for j in 4:
			var mh := 0.9 - 0.25 * float(j % 2) - 0.1 * float(j)
			k.kit.box("ruin_big", o + b * Vector3(-2.2 + 1.45 * float(j), h + mh * 0.5 - 0.05, -3.0), Vector3(1.0, mh, 0.9), b, true, 0.8)
		k.kit.visual = true
		k.window(o + b * Vector3(0.0, 6.0, -3.46), b * Vector3.RIGHT, b * Vector3.FORWARD, 0.7, 1.6)
		k.window(o + b * Vector3(-3.46, 8.0, 0.0), b * Vector3.BACK, b * Vector3.LEFT, 0.7, 1.6)
		k.lamp(o + b * Vector3(0.0, 6.4, -3.7), Color(1.0, 0.66, 0.36), 1.0, 8.0)
		# the outside stair: flight A along the south face (z -4.9) from the ground (_foot) up to the landing's west end at 6 m, flight
		# B up the east face to the deck at 12 m
		var head := o + b * Vector3(-4.5, 6.0, -4.9)
		var gmin := foot.y - 0.1
		for q in 5:
			var gp := foot.lerp(head, float(q + 1) / 5.0)
			gmin = minf(gmin, WK.h(gp.x, gp.z))
		k.kit.stairs(WK.HEWN, foot, head, 1.8, maxi(1, int(ceilf((head.y - foot.y) / WK.RISER))), gmin - 0.8)
		k.kit.visual = false
		k.kit.box("stone_big", o + b * Vector3(0.5, 5.8, -4.9), Vector3(10.0, 0.4, 2.0), b, true, 0.9)
		k.kit.box("stone_big", o + b * Vector3(-3.0, 3.0, -4.4), Vector3(0.8, 6.0, 0.8), b, true, 0.85)
		k.kit.box("stone_big", o + b * Vector3(4.8, 3.0, -5.4), Vector3(0.8, 6.0, 0.8), b, true, 0.85)
		k.kit.stairs("stone_big", o + b * Vector3(4.6, 6.0, -4.9), o + b * Vector3(4.6, 12.0, 5.0), 1.8, int(ceilf(6.0 / 0.36)), y0 + 5.6)
		# the deck: slabs across the top, a landing past the stair's head and a gangway beside the flight back to the deck (one platform lay
		# over the flight's upper half, 0.9 m over its treads: nobody could reach the fire), a fire in a ring, the chest
		k.kit.box("wood_big", o + b * Vector3(0.0, 11.85, 0.0), Vector3(5.2, 0.3, 4.4), b, true, 0.8)
		for zz: float in [-2.4, 2.4]:
			k.kit.box("ruin_big", o + b * Vector3(0.0, 11.45, zz), Vector3(5.2, 0.5, 0.6), b, true, 0.8)
		k.kit.box("wood_big", o + b * Vector3(3.1, 11.85, 1.0), Vector3(1.0, 0.3, 2.4), b, true, 0.8)
		k.kit.box("wood_big", o + b * Vector3(2.75, 11.85, 3.6), Vector3(1.7, 0.3, 2.8), b, true, 0.8)
		k.kit.box("wood_big", o + b * Vector3(3.7, 11.85, 5.8), Vector3(3.6, 0.3, 1.6), b, true, 0.8)
		for j in 6:
			var a := TAU * float(j) / 6.0
			k.kit.box("stone_big", o + b * Vector3(cos(a) * 1.2, 12.15, sin(a) * 1.2 + 0.2), Vector3(0.5, 0.35, 0.4), b * Basis(Vector3.UP, a), false, 0.8)
		k.kit.visual = true
		k.prop("site_kindling_a", o + b * Vector3(0.0, 12.0, 0.2), yaw, 1.1)
		k.fire(o + b * Vector3(0.0, 12.1, 0.2), 0.8, 1.6)
		k.chest("climb_tower_%d" % i, "iron", o + b * Vector3(-1.8, 12.0, 1.4), 0.5 + yaw, {"grave_ash": 14 + i, "grave_iron": 2, "relic_fragment": 1 if i % 2 == 0 else 0})
		Dress.rubble(k, o + b * Vector3(5.0, 0.0, 3.0), 3.0, 12, "ruin_big")
		Dress.rubble(k, o + b * Vector3(-4.8, 0.0, 4.2), 2.5, 10, "ruin_big")
		Dress.strands(k, o + b * Vector3(-3.2, 11.0, -3.5), o + b * Vector3(3.2, 11.0, -3.5), 7, 3.0)
		Dress.banner(k, o + b * Vector3(-3.53, 12.3, -0.9), b * Vector3.BACK, 1.8, 2.5, b * Vector3.LEFT)      # (on the one wall that still stands this high)
	k.host.set_meta("find_at", o + b * Vector3(-1.8, 12.0, 1.4))
	k.model("wonder_climb_tower.glb", Transform3D(b, o))
	k.commit(150.0)


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _stair(root: Node, i: int, p: Vector2, top: Vector2, rng: RandomNumberGenerator) -> void:
	var k := WK.new()
	k.setup(root, "ClimbStair%d" % i, 7500 + i)
	var reg := WK.region_at(p)
	k.poi("climb_stair_%d" % i, "A Cut Stair", "someone wanted to see from up there", reg if reg != "" else "road")
	k.host.add_to_group("climb")
	var d := (top - p).normalized()
	var d3 := Vector3(d.x, 0.0, d.y)
	var s3 := d3.cross(Vector3.UP)
	var b := Basis(s3, Vector3.UP, d3)
	var yb := WK.h(p.x, p.y)
	WorldLanes.register_terrace("climb_stair_foot_%d" % i, p, 3.2, yb)       # a level pad under the foot: the hillside fell 0.8 m in the first 1.2 m
	var yt := WK.h(top.x, top.y) + 0.4
	var a3 := Vector3(p.x, yb, p.y)
	var t3 := Vector3(top.x, yt, top.y)
	WorldLanes.register_flight("climb_stair_%d" % i, a3, t3, 2.4)
	WorldLanes.register_zone("climb_top_%d" % i, top + d * 3.0, 5.2, yt, yt - 0.35)          # the brow is cut to the viewpoint's floor where it stands over it
	if not k.cached(WK.fp(SELF, ["stair", i, a3, t3, WK.tsig(p.lerp(top, 0.5), 16.0)])):
		var steps := int(ceilf((yt - yb) / WK.RISER))
		k.kit.stairs("stone_big", a3, t3, 2.6, steps, yb - 1.0)
		# each side is a wall along the flight's slope, flush from end to end and capped, an eighth of the flight at a height: over the bank
		# there (_bank). (TA10 gave each side one height, its worst bank's anywhere: the walls stood 3-5 m over the viewpoint)
		var seg := a3.distance_to(t3) / 8.0
		var tilt := b * Basis(Vector3.RIGHT, -atan2(yt - yb, Vector2(t3.x - a3.x, t3.z - a3.z).length()))
		for sgn: float in [-1.0, 1.0]:
			for j in 8:
				var wh := _bank(a3, t3, s3 * sgn, j)
				var m := a3.lerp(t3, (float(j) + 0.5) / 8.0) + s3 * (sgn * 1.6)
				k.kit.box("stone_big", m + tilt.y * ((wh - 1.6) * 0.5), Vector3(0.4, wh + 1.6, seg + 0.02), tilt, true, 0.9)      # (its foot 1.6 m under the treads: at the stair's foot the hillside falls away)
				k.kit.box("stone_big", m + tilt.y * (wh + 0.08), Vector3(0.62, 0.16, seg + 0.02), tilt, false, 0.95)       # the cap
		# a lantern post half way (no landing under it: a level slab laid across the slope stood 0.65 m over the treads at its lower edge)
		var mid := a3.lerp(t3, 0.5)
		# (the post at the stair's edge, 1.25: the side wall stands at 1.4 .. 1.8)
		k.tube("iron", Vector3(mid.x, mid.y - 0.4, mid.z) + s3 * 1.25, Vector3(mid.x, mid.y + 2.4, mid.z) + s3 * 1.25, 0.05, 0.05, 4, false, 0.6)
		k.kit.lantern(Vector3(mid.x, mid.y + 2.5, mid.z) + s3 * 1.25, Vector3(0.26, 0.36, 0.26), b)
		k.lamp(Vector3(mid.x, mid.y + 2.5, mid.z) + s3 * 1.25, Color(1.0, 0.7, 0.4), 0.8, 8.0)
		# the viewpoint: a platform, a rail on the drop side, a stone seat, a lantern post, a chest
		var pc := t3 + d3 * 3.0
		var plo := yt - 1.0
		for q: Vector2 in [Vector2(3.5, 3.5), Vector2(-3.5, 3.5), Vector2(3.5, -3.5), Vector2(-3.5, -3.5), Vector2(3.5, 0.0), Vector2(-3.5, 0.0), Vector2(0.0, 3.5), Vector2(0.0, -3.5)]:
			var qq := Vector3(pc.x, 0.0, pc.z) + s3 * q.x + d3 * q.y
			plo = minf(plo, WK.h(qq.x, qq.z) - 0.4)      # the platform's footing reaches the lowest ground under it (grounding check: it hung 5 m over a drop)
		k.kit.box("stone_big", Vector3(pc.x, (plo + yt) * 0.5 + 0.01, pc.z), Vector3(7.0, yt - plo, 7.0), b, true, 0.9)      # (24 Dec, flicker: a cm over the stair's top tread, which runs in under it)
		for sgn: float in [-1.0, 1.0]:
			k.kit.box("stone_big", t3 + d3 * 6.0 + s3 * (sgn * 2.2) + Vector3.UP * 0.3, Vector3(2.4, 0.8, 0.3), b, true, 0.85)
		k.kit.box("stone_big", t3 + d3 * 5.2 + Vector3.UP * 0.1, Vector3(2.2, 0.5, 0.8), b, true, 0.9)
		k.tube("iron", t3 + d3 * 3.0 + s3 * 3.0, t3 + d3 * 3.0 + s3 * 3.0 + Vector3.UP * 3.0, 0.06, 0.05, 4, false, 0.6)
		k.kit.lantern(t3 + d3 * 3.0 + s3 * 3.0 + Vector3.UP * 3.15, Vector3(0.3, 0.4, 0.3), b)
		k.lamp(t3 + d3 * 3.0 + s3 * 3.0 + Vector3.UP * 3.1, Color(1.0, 0.7, 0.4), 1.0, 10.0)
		k.chest("climb_stair_%d" % i, "iron", t3 + d3 * 2.6 - s3 * 2.2 + Vector3.UP * 0.1, atan2(-d3.x, -d3.z), {"grave_ash": 12 + i, "grave_iron": 2})
		Dress.rubble(k, t3 + d3 * 7.0, 2.0, 8, "ruin_big")
	k.host.set_meta("find_at", t3 + d3 * 2.6 - s3 * 2.2)
	k.commit(150.0)
