class_name RealmMarch
extends RefCounted
## The March Wall's line and the Marches' cross-ridges (the numbers; RealmLayout shapes the land from them,
## realm_pois_south_marches.gd builds the wall on them). The wall follows the land: one polyline (x, z; z
## ascending) per side that swings out onto knolls and ridges and back, straight only where the road crosses
## (the gates, x -232.5 and 232.5; RealmLayout.MARCH_GATES). Spurs run out to a tower on a knoll (the land lifts under
## the tip). RUINS is the long fall: [side, z0, z1], stubs and rubble, nothing to bar the way. OPENINGS are
## extra breaches besides the gates and the track crossings: [side, z]. RIDGES break up the long north-south
## valleys (a polyline, half width, height); a way that crosses one gets a saddle.

## (map audit, 18 Nov: the west line bent out past the Rooted Holds and west_track between z -40 and 52 -- the arenas'
## 1.6x growth had moved both onto the wall's old line (-163..-155), so the track ran inside the curtain for ~80 m and the
## Holds' hall, houses, camp and fire stood in or against it; it now runs 9-10 m east of weir_track)
## (the east line's bend stood at (237, 49.5), half way down a hill's side: 7 m of fall under the tower a bend gets, and the bank up
## to its door's arch; it bends at the hill's foot, z 58.5, now)
## (both lines run north until they die into the Crowns' rock: they stopped as a cut face in open grass)
const WALL_WEST := [Vector2(-214.0, -206.0), Vector2(-220.5, -180.5), Vector2(-228.5, -158.5), Vector2(-258.0, -115.5), Vector2(-262.5, -76.5), Vector2(-268.5, -37.5),
	Vector2(-267.0, -1.5), Vector2(-259.5, 31.5), Vector2(-232.5, 61.5), Vector2(-232.5, 106.5), Vector2(-228.0, 139.5), Vector2(-261.0, 185.5),
	Vector2(-265.0, 207.5), Vector2(-235.5, 241.5), Vector2(-247.5, 277.5), Vector2(-244.5, 304.5), Vector2(-237.0, 328.5), Vector2(-234.0, 346.5)]
const WALL_EAST := [Vector2(248.0, -212.0), Vector2(235.5, -184.5), Vector2(244.5, -154.5), Vector2(256.5, -121.5), Vector2(240.0, -85.5), Vector2(238.5, -49.5),
	Vector2(244.5, -4.5), Vector2(249.0, 28.5), Vector2(232.5, 58.5), Vector2(232.5, 109.5), Vector2(228.0, 142.5),
	Vector2(237.0, 175.5), Vector2(229.5, 208.5), Vector2(243.0, 241.5), Vector2(249.0, 277.5), Vector2(249.0, 304.5), Vector2(240.0, 328.5), Vector2(235.5, 346.5)]
## Short spurs: the wall runs out from its line to a tower on a knoll (the land lifts under the tip).
## (map audit: the west spur stood across the Holds' fire and kin-caller ground (its wall ran through (-167, 15)); the east
## one's tower stood on anchor_track at (176, 49): both moved north, where nothing walks)
const SPURS := [{"side": -1, "base": Vector2(-228.5, -158.5), "tip": Vector2(-239.5, -167.5)}, {"side": 1, "base": Vector2(244.5, -154.5), "tip": Vector2(265.5, -162.0)}]
## The long fall: [side, z0, z1] where the wall has come down (stubs and rubble, nothing to bar the way).
## (map audit: past downs_track's crossing, which the breach rule could not open so near the fall's end)
## (30 Nov sweep: RUINS and OPENINGS are bare z numbers, so the 24 Nov spread, which moved the wall's points, left them in
## the old frame: the fall stood at z 112..198, 40-80 m north of the siege lines it came down across, and the openings
## missed their places. Now spread like the points: old 112..198 -> 151.5..280.5, -24 -> -52.5, -26 -> -55.5, 132 -> 181.5)
const RUINS := [[-1, 151.5, 280.5]]
## Extra openings besides the gates and the track crossings: [side, z].
const OPENINGS := [[-1, -52.5], [1, -55.5], [1, 181.5]]
## Cross-ridges in the Marches (they break up the long north-south valleys): a polyline, half width, height.
## A way that crosses one gets a saddle.
const RIDGES := [
	{"pts": [Vector2(-393.0, 28.5), Vector2(-357.0, 15.0), Vector2(-321.0, 25.5), Vector2(-294.0, 18.0), Vector2(-264.0, 28.5), Vector2(-240.0, 19.5)], "w": 15.0, "h": 6.5},
	{"pts": [Vector2(240.0, -102.0), Vector2(276.0, -112.5), Vector2(312.0, -105.0), Vector2(351.0, -114.0), Vector2(393.0, -102.0)], "w": 11.0, "h": 6.0},
]


## x of the March Wall at z on one side (-1 west, +1 east): its polyline, held at the ends.
static func wall_x(side: int, z: float) -> float:
	var pts: Array = WALL_WEST if side < 0 else WALL_EAST
	var first: Vector2 = pts[0]
	if z <= first.y:
		return first.x
	for i in pts.size() - 1:
		var b: Vector2 = pts[i + 1]
		if z <= b.y:
			var a: Vector2 = pts[i]
			return lerpf(a.x, b.x, (z - a.y) / maxf(b.y - a.y, 0.001))
	var last: Vector2 = pts[pts.size() - 1]
	return last.x


## Distance from p to the March Wall's line on p's side of the Realm (a spur's wall is not counted).
static func wall_dist(p: Vector2) -> float:
	var pts: Array = WALL_WEST if p.x < 0.0 else WALL_EAST
	var best := INF
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var ab := (pts[i + 1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## ... with its spurs: what is placed near the wall asks this (a Cut Stair ran into the east spur's tower and its viewpoint stood through
## the wall behind it: they asked wall_dist, 24 Dec). The land's own shape keeps to wall_dist.
static func barrier_dist(p: Vector2) -> float:
	var best := wall_dist(p)
	for sp: Dictionary in SPURS:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, sp.base as Vector2, sp.tip as Vector2)))
	return best


## 0..1 across a ridge's polyline: 1 on the crest line, easing to 0 at its half width.
static func ridge_w(p: Vector2, rg: Dictionary) -> float:
	var pts: Array = rg.pts
	var w := float(rg.w)
	var best := INF
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var ab := (pts[i + 1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	if best >= w * 1.6:
		return 0.0
	var u := 1.0 - best / (w * 1.6)
	return u * u * (3.0 - 2.0 * u)
