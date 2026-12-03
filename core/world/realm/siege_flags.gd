extends RefCounted
## The Siege Lines' flagstone ground (moved out of realm_land.gd): where the paved flags stay.

## How much of the flagstone ground stays at (x, z): 1 outside the Siege Lines and on the pads round the siege tower
## and the three trebuchets, falling to 0 over 8 m off them (their pads are levelled by realm_pois_west_marches.gd).
## (30 Nov sweep: these were still the pre-spread numbers while RealmLand's splat asks at world points: the Siege Lines,
## moved rigidly by (-103, 57.5) on 24 Nov, were paved wall to wall, and a stretch of the Orchard and the downs 100 m east
## lost its flags instead. Now the lines' own: the tower at realm_pois_west_marches TOWER_AT, the trebuchets at its TREBS; the west
## one moved off the Sorrow's bank on 30 Nov, floor_water.)
const SIEGE_RECT := Rect2(-365.0, 157.5, 108.0, 150.0)
const SIEGE_PADS := [[Vector2(-275.0, 185.5), 11.0], [Vector2(-325.0, 178.5), 10.0], [Vector2(-299.0, 170.5), 10.0], [Vector2(-288.0, 173.5), 10.0]]


static func keep(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if not SIEGE_RECT.has_point(p):
		return 1.0
	var best := 0.0
	for pad: Array in SIEGE_PADS:
		best = maxf(best, 1.0 - smoothstep(float(pad[1]), float(pad[1]) + 8.0, p.distance_to(pad[0])))
	return best
