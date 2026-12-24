extends RefCounted
## WATER (the world pass): what the Realm's water was missing at its edges.
##   docks     up to ten jetties at Stillwater's lake (the Drowned Tower's: its brief's moored punt), the White Pans' water, the
##             Reedmere's meres and the Drowned Nave's mere: a plank deck on piles running out over the water, rail posts, a
##             bollard and a rope, a moored rowboat (props/sig_boat_hull.glb) with an oar, a lantern post (glass + a light under
##             the cap), crates, a net draped on a frame, shore stones (and a chest in the boat on every third)
##   bridges   three plank foot-bridges over the Sorrow where no way crosses it: deck on stone piers, rails, a lamp, abutments
##             that meet the banks
##   fords     two ford marks where the river is shallowest: lines of stepping stones, a staff-post with a lantern
## Found by the shore (a dry cell with water 6 and 10 m ahead in some direction, RealmLand.in_water) and along the river's
## centreline (RealmLayout.RIVER); each is a kit (faded at 150 m), placed off every way and registered site. Build-time only.
## No class_name.

const SELF := "res://core/world/realm/wonders/r39/waterworks.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")

const PANS_WATER := Rect2(276.0, 167.5, 92, 150)       ## the White Pans' water (inside the saltpans region)
## The shores searched for docks: [rect, docks wanted, tries]. (30 Nov, the assets audit: three fixed rects missed Stillwater's lake
## altogether, so the one lake with a signature landmark had no dock, and random points rarely hit the narrow shore band: 4 of 9.)
static func shores() -> Array:
	var lake := Rect2(RealmLayout.LAKE_C - RealmLayout.LAKE_R - Vector2(10.0, 10.0), (RealmLayout.LAKE_R + Vector2(10.0, 10.0)) * 2.0)
	return [[lake, 3, 700], [PANS_WATER, 2, 500], [_region_rect("reedmere", Rect2(-528.0, 370.5, 150, 160)), 3, 700],
		[_region_rect("nave", Rect2(429.0, 184.5, 90, 90)), 2, 600]]


static func _region_rect(id: String, fallback: Rect2) -> Rect2:
	for reg: Dictionary in RealmLayout.REGIONS:
		if String(reg.id) == id and reg.has("rect"):
			return reg.rect as Rect2
	return fallback


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	var docks := 0
	var placed: Array[Vector2] = []
	for sh: Array in shores():
		var r: Rect2 = sh[0]
		var got := 0
		var tries := 0
		while got < int(sh[1]) and tries < int(sh[2]):
			tries += 1
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			var dirv := _shore(p)
			if dirv == Vector2.ZERO:
				continue
			var near := false
			for q: Vector2 in placed:
				if q.distance_to(p) < 40.0:
					near = true
			# never on the Drowned Tower's island or at its causeway's foot (the wonders may build it after this)
			if p.distance_to(LandmarkSites.ISLE) < LandmarkSites.ISLE_R + 16.0 or p.distance_to(LandmarkSites.CAUSEWAY_FROM) < 18.0:
				continue
			if near or RealmLayout.path_dist(p) < 6.0 or WK.site_hit(Rect2(p - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 2.0):
				continue
			var boat := _berth(p, dirv)
			if boat == Vector2.INF:
				continue
			placed.append(p)
			_dock(root, docks, p, dirv, boat)
			docks += 1
			got += 1
	var br := _bridges(root)
	print("WONDER waterworks: %d docks, %d bridges and fords" % [docks, br])


## Where the boat lies at a dock from `p` out along `d`: [metres to the side of the deck, metres out], with half a metre of water under
## the whole of it; INF when neither side has that.
func _berth(p: Vector2, d: Vector2) -> Vector2:
	for at: Vector2 in [Vector2(-2.4, 6.0), Vector2(2.4, 8.0), Vector2(-2.4, 8.0)]:            # (the net's frame stands on the other side, out to 4.2 m)
		var deep := true
		for e: Vector2 in [Vector2(0.0, 0.0), Vector2(0.0, 2.0), Vector2(0.0, -2.0), Vector2(0.7, 0.0), Vector2(-0.7, 0.0)]:
			var q := p + d * (at.y + e.y) + Vector2(-d.y, d.x) * (at.x + e.x)
			if not Land.in_water(q.x, q.y) or WK.h(q.x, q.y) > Land.water_y_at(p.x, p.y) - 0.5:
				deep = false
				break
		if deep:
			return at
	return Vector2.INF


## A unit direction from dry land `p` out over the water (water 6 m and 10 m ahead, the land at p dry and up to a metre above the surface), or ZERO.
func _shore(p: Vector2) -> Vector2:
	var over := WK.h(p.x, p.y) - Land.water_y_at(p.x, p.y)
	if Land.in_water(p.x, p.y) or over < 0.15 or over > 1.0:            # (off a higher bank the first boards were dug into the hillside)
		return Vector2.ZERO
	for i in 8:
		var a := TAU * float(i) / 8.0
		var d := Vector2(cos(a), sin(a))
		var a6 := p + d * 6.0
		var a10 := p + d * 10.0
		if Land.in_water(a6.x, a6.y) and Land.in_water(a10.x, a10.y):
			var a2 := p + d * 2.0
			if not Land.in_water(a2.x, a2.y):
				return d
	return Vector2.ZERO


func _dock(root: Node, i: int, p: Vector2, d: Vector2, boat: Vector2) -> void:
	var k := WK.new()
	k.setup(root, "Dock%d" % i, 6200 + i)
	var wl := Land.water_y_at(p.x, p.y)
	var deck := wl + 0.6
	var d3 := Vector3(d.x, 0.0, d.y)
	var s3 := d3.cross(Vector3.UP)
	var b := Basis(-s3, Vector3.UP, d3)              # (right-handed: with s3 itself the boat was mirrored, and lost its solid)
	var o := Vector3(p.x, 0.0, p.y)
	var ln := 11.0
	# the deck, its boat and its shore end are this dock's ground: no reeds, shore stones or later places in it, no tree at its root
	WK.reserve("wonder_dock_%d" % i, p + d * 5.0 + Vector2(-d.y, d.x) * (boat.x * 0.4), Vector2(3.0, 6.6), atan2(d.x, d.y), wl - 3.0, wl + 4.0, 0.6)
	Flora.tree_clear.append([p, 6.0])
	if not k.cached(WK.fp(SELF, [i, p, d, deck, boat, WK.tsig(p, 12.0)])):
		# the deck: planks on stringers, piles every 2.4 m down to the bed, rails on one side
		for j in int(ln / 1.1):
			var v := 1.0 + 1.1 * float(j)
			var c := o + d3 * v
			k.kit.box("wood_big", Vector3(c.x, deck, c.z), Vector3(2.4, 0.14, 1.0), b, true, 0.7 + 0.2 * k.rng.randf())
		var gy := WK.h(p.x, p.y)
		k.kit.box("wood_big", Vector3(o.x, (gy + deck) * 0.5, o.z), Vector3(2.4, maxf(deck - gy, 0.3), 1.4), b, true, 0.7)
		for j in 5:
			var v := 1.2 + 2.4 * float(j)
			for sgn: float in [-1.0, 1.0]:
				var c := o + d3 * v + s3 * (sgn * 1.05)
				var bed := WK.h(c.x, c.z) - 0.6
				k.tube("wood_big", Vector3(c.x, bed, c.z), Vector3(c.x, deck + (0.9 if sgn > 0.0 else 0.35), c.z), 0.12, 0.11, 6, true, 0.65)
			if _railed(j):
				var c1 := o + d3 * v + s3 * 1.05
				var c2 := o + d3 * (v + 2.4) + s3 * 1.05
				k.beam("wood_big", Vector3(c1.x, deck + 0.8, c1.z), Vector3(c2.x, deck + 0.8, c2.z), 0.08, 0.08, false, 0.7)
		# bollard and rope, the lantern post at the head, crates, a net on a frame
		var end := o + d3 * (ln - 0.6)
		k.tube("wood_big", Vector3(end.x, deck, end.z) + s3 * -0.9, Vector3(end.x, deck + 0.7, end.z) + s3 * -0.9, 0.12, 0.1, 6, false, 0.6)
		var lp := o + d3 * (ln - 0.3) + s3 * 1.05
		k.tube("wood_big", Vector3(lp.x, deck, lp.z), Vector3(lp.x, deck + 2.6, lp.z), 0.07, 0.06, 5, false, 0.65)
		k.kit.lantern(Vector3(lp.x, deck + 2.75, lp.z), Vector3(0.3, 0.4, 0.3), b)
		k.lamp(Vector3(lp.x, deck + 2.7, lp.z), Color(1.0, 0.7, 0.4), 0.9, 8.0)
		Dress.crate(k, Vector3(o.x, deck + 0.07, o.z) + d3 * 2.4 - s3 * 0.7, k.rng.randf() * TAU, 0.8)
		Dress.barrel(k, Vector3(o.x, deck + 0.07, o.z) + d3 * 3.4 - s3 * 0.8, 0.0, 0.9)
		var nf := o + d3 * 1.2 + s3 * 2.4
		k.tube("wood_big", Vector3(nf.x, WK.h(nf.x, nf.z) - 0.4, nf.z), Vector3(nf.x, WK.h(nf.x, nf.z) + 2.2, nf.z), 0.07, 0.07, 4, false, 0.65)
		var nf2 := nf + d3 * 3.0
		k.tube("wood_big", Vector3(nf2.x, WK.h(nf2.x, nf2.z) - 0.4, nf2.z), Vector3(nf2.x, WK.h(nf2.x, nf2.z) + 2.2, nf2.z), 0.07, 0.07, 4, false, 0.65)
		Dress.rope(k, Vector3(nf.x, WK.h(nf.x, nf.z) + 2.1, nf.z), Vector3(nf2.x, WK.h(nf2.x, nf2.z) + 2.1, nf2.z), 0.4, 0.03)
		Dress.strands(k, Vector3(nf.x, WK.h(nf.x, nf.z) + 2.05, nf.z), Vector3(nf2.x, WK.h(nf2.x, nf2.z) + 2.05, nf2.z), 9, 1.5, "wood_big")
		# the boat alongside is _moor's; an oar across it (30 Nov, the assets audit: five plank boxes)
		var bc := o + d3 * boat.y + s3 * boat.x
		k.beam("wood_big", Vector3(bc.x, wl + 0.75, bc.z) - s3 * 0.5, Vector3(bc.x, wl + 0.45, bc.z) + d3 * 1.8 + s3 * 0.5, 0.06, 0.04, false, 0.6)
		if i % 3 == 0:
			k.chest("dock_boat_%d" % i, "wood", Vector3(bc.x, wl + 0.05, bc.z), atan2(d3.x, d3.z), {"grave_ash": 8, "grave_iron": 1})
		# shore stones, half in the water, round the root of the dock
		for j in 7:
			var along: float = k.rng.randf_range(-1.0, 2.0)
			var across: float = k.rng.randf_range(-4.5, 4.5)
			if absf(across) < 2.2:
				across = signf(across) * (2.2 + absf(across))               # beside the deck, not up through it
			var q := o - d3 * along + s3 * across
			Dress.rubble(k, Vector3(q.x, WK.h(q.x, q.z), q.z), 0.8, 2, "cave_moss")
	k.commit(150.0)
	_moor(k.host, Vector3(o.x, wl - 0.3, o.z) + d3 * boat.y + s3 * boat.x, b * Basis(Vector3.UP, 0.06))


## The boat alongside, moored: the modelled rowboat (props/sig_boat_hull.glb, 4.1 m, keel 0.09 m under its origin's plane) afloat, drawing
## 0.3 m, a little turned off the deck's line. It rides the water (24 Dec: it was baked into the dock and lay there as if set in glass).
func _moor(host: Node3D, at: Vector3, b: Basis) -> void:
	var parts: Array = SiteProps.parts("sig_boat_hull")
	PropSolids.add_file(host, "sig_boat_hull", parts, [host.global_transform.affine_inverse() * Transform3D(b, at)], "Solid_boat")
	var sw := Sway.afloat(host, at, b.get_euler().y, 3.1 + 0.2 * fposmod(at.x, 5.0))
	for pd: Dictionary in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = pd.mesh
		if pd.mat != null:
			mi.material_override = pd.mat
		mi.visibility_range_end = 150.0
		mi.visibility_range_end_margin = 15.0
		sw.add_child(mi)


## The deck's rail runs between the first four pile pairs (not past the last).
func _railed(j: int) -> bool:
	return j < 4


## Three plank bridges and two fords on the Sorrow where no way crosses it.
## A registered site that is not a way's own (a flight, a lane) touching the box: the bridge stands on its way, so the way's site is no obstacle.
func _site_near(box: Rect2) -> bool:
	for st: Dictionary in WorldLanes.sites:
		if st.has("seg") or String(st.name).contains("lane") or String(st.name).contains("way"):
			continue
		if WorldLanes.site_hits_rect(st, box, 1.0):
			return true
	return false


func _bridges(root: Node) -> int:
	var pts: Array = RealmLayout.RIVER.pts
	var made := 0
	var want := ["bridge", "ford", "bridge", "ford", "bridge"]
	var t := {}
	var taken: Array[Vector2] = []
	var tried := 0
	var cands: Array = []                  # every river segment at five fractions, the middle ones first: the whole Sorrow is in reach
	for f: float in [0.5, 0.25, 0.75, 0.1, 0.9]:
		for i in range(pts.size() - 1):
			cands.append([i, f])
	for ce: Array in cands:
		if made >= want.size():
			break
		tried += 1
		var a: Vector2 = pts[int(ce[0])]
		var bq: Vector2 = pts[int(ce[0]) + 1]
		var m := a.lerp(bq, float(ce[1]))
		var t2 := (bq - a).normalized()
		var n := Vector2(-t2.y, t2.x)
		var close := false
		for q: Vector2 in taken:
			if q.distance_to(m) < 45.0:
				close = true
		if close:
			WK.rej(t, "spacing")
			continue
		var ea := m - n * 7.0
		var eb := m + n * 7.0
		if Land.in_water(ea.x, ea.y) or Land.in_water(eb.x, eb.y):
			WK.rej(t, "bank")
			continue
		if not (Land.in_water(m.x, m.y) and Land.in_water(m.x - n.x * 2.0, m.y - n.y * 2.0) and Land.in_water(m.x + n.x * 2.0, m.y + n.y * 2.0)):
			WK.rej(t, "dry")                    # (the river may run beside its plotted line: a bridge stood on grass)
			continue
		if _site_near(Rect2(m - Vector2(9.0, 9.0), Vector2(18.0, 18.0))):
			WK.rej(t, "site")
			continue
		taken.append(m)
		var k := WK.new()
		k.setup(root, "River%d" % made, 6300 + made)
		var ya := WK.h(ea.x, ea.y)
		var yb := WK.h(eb.x, eb.y)
		var wl := Land.water_y_at(m.x, m.y)
		var deck := maxf(maxf(ya, yb), wl) + 0.45
		var d3 := Vector3(n.x, 0.0, n.y)
		var s3 := d3.cross(Vector3.UP)
		var b := Basis(-s3, Vector3.UP, d3)              # (right-handed: with s3 itself the boat was mirrored, and lost its solid)
		var mid3 := Vector3(m.x, 0.0, m.y)
		if not k.cached(WK.fp(SELF, [String(want[made]), m, deck, WK.tsig(m, 10.0)])):
			if String(want[made]) == "bridge":
				for j in 14:
					var c := mid3 - d3 * 7.0 + d3 * (0.5 + 1.0 * float(j))
					k.kit.box("wood_big", Vector3(c.x, deck, c.z), Vector3(2.2, 0.16, 1.05), b, true, 0.7 + 0.2 * k.rng.randf())
				for j in 4:
					var c2 := mid3 - d3 * 5.2 + d3 * (3.4 * float(j))
					for sgn: float in [-1.0, 1.0]:
						var pp := c2 + s3 * (sgn * 0.95)
						var bed := WK.h(pp.x, pp.z) - 0.8
						k.kit.box("stone_big", Vector3(pp.x, (bed + deck) * 0.5, pp.z), Vector3(0.7, deck - bed, 0.7), b, true, 0.85)
				for sgn: float in [-1.0, 1.0]:
					var r1 := mid3 - d3 * 6.5 + s3 * (sgn * 1.1)
					var r2 := mid3 + d3 * 6.5 + s3 * (sgn * 1.1)
					k.beam("wood_big", Vector3(r1.x, deck + 0.95, r1.z), Vector3(r2.x, deck + 0.95, r2.z), 0.08, 0.08, true, 0.7)
					for j in 5:
						var rp := r1.lerp(r2, float(j) / 4.0)
						k.tube("wood_big", Vector3(rp.x, deck, rp.z), Vector3(rp.x, deck + 1.0, rp.z), 0.06, 0.06, 4, false, 0.65)
				for sgn: float in [-1.0, 1.0]:
					var ab := mid3 + d3 * (sgn * 7.4)
					var gy := WK.h(ab.x, ab.z)
					for o: Vector3 in [d3 * 1.4, -d3 * 1.4, s3 * 0.7, -s3 * 0.7]:      # (tour D 327: on a gorge's lip the block hung over the drop) its lowest ground
						gy = minf(gy, WK.h(ab.x + o.x, ab.z + o.z))
					k.kit.box("stone_big", Vector3(ab.x, (gy - 0.6 + deck) * 0.5, ab.z), Vector3(2.8, deck - gy + 0.6, 1.4), b, true, 0.85)
				var lp := mid3 + s3 * 1.1
				k.tube("wood_big", Vector3(lp.x, deck, lp.z), Vector3(lp.x, deck + 2.4, lp.z), 0.06, 0.05, 4, false, 0.65)
				k.kit.lantern(Vector3(lp.x, deck + 2.5, lp.z), Vector3(0.28, 0.36, 0.28), b)
				k.lamp(Vector3(lp.x, deck + 2.5, lp.z), Color(1.0, 0.7, 0.4), 0.8, 8.0)
			else:
				for j in 9:
					var c := mid3 - d3 * 6.0 + d3 * (1.4 * float(j)) + s3 * (0.4 * sin(float(j) * 1.7))
					var bed := WK.h(c.x, c.z)
					var top := maxf(wl + 0.35, bed + 0.1)
					k.kit.box("stone_big", Vector3(c.x, (bed - 0.4 + top) * 0.5, c.z), Vector3(0.9, top - bed + 0.4, 0.8), Basis(Vector3.UP, float(j)), true, 0.8)      # from the bed up
				var sp := mid3 + d3 * 7.0 + s3 * 1.6
				k.tube("wood_big", Vector3(sp.x, WK.h(sp.x, sp.z), sp.z), Vector3(sp.x, WK.h(sp.x, sp.z) + 2.4, sp.z), 0.07, 0.06, 4, false, 0.65)
				k.kit.lantern(Vector3(sp.x, WK.h(sp.x, sp.z) + 2.5, sp.z), Vector3(0.26, 0.34, 0.26), b)
		WK.reserve("river_cross_%d" % made, m, Vector2(8.0, 8.0), 0.0, minf(ya, yb) - 2.0, deck + 4.0)
		k.commit(150.0)
		made += 1
	print("WONDER waterworks bridges/fords: %d of %d (%d candidates tried); rejected: %s" % [made, want.size(), tried, WK.rejected(t)])
	return made
