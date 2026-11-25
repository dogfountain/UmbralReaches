extends RefCounted
## The Siege Lines' flagstone ground (moved out of realm_land.gd): where the paved flags stay.

## How much of the flagstone ground stays at (x, z): 1 outside the Siege Lines and on the pads round the siege tower
## and the three trebuchets, falling to 0 over 8 m off them (their pads are levelled by realm_pois_west_marches.gd).
const SIEGE_RECT := Rect2(-262.0, 100.0, 108.0, 150.0)
const SIEGE_PADS := [[Vector2(-172.0, 128.0), 11.0], [Vector2(-230.0, 118.0), 10.0], [Vector2(-196.0, 113.0), 10.0], [Vector2(-185.0, 116.0), 10.0]]


static func keep(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if not SIEGE_RECT.has_point(p):
		return 1.0
	var best := 0.0
	for pad: Array in SIEGE_PADS:
		best = maxf(best, 1.0 - smoothstep(float(pad[1]), float(pad[1]) + 8.0, p.distance_to(pad[0])))
	return best
