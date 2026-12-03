extends RefCounted
## The horse under the rider, as his own rig knows it (W96, 2 Dec: the robe in the saddle). Horse hands the rig one thing, the
## barrel under him (CharacterRig.saddle: half width, its centre below his pelvis, half length; the rig's metres). Every breed is
## the one model scaled (tools/blender/horse_build.py; horse_db.gd's seat, bc, bw, bl, stirrup_x and stirrup_y keep their
## ratios), so from the barrel follow, in his skeleton's space (he is bound to the saddle: +x his left, +z his front, the
## origin under him):
##   * the stirrups' treads (the seat's legs: core/player/wanderer_gear.gd stirrups());
##   * the horse as the cloth's colliders: the barrel, the ridge of its back and croup, the base of its neck, the saddle's
##     cantle and pommel (one capsule was the whole horse, 7 cm fat and too low: the cantle, the croup and the pommel stood
##     through the skirt);
##   * the robe's riding cut: where the skirt lies in the saddle (core/anim/robe_sim.gd drives the cloth to it while he rides).
## The numbers are the palfrey's, measured off art/models/horse_palfrey.glb in metres (its seat's top 1.502, barrel centre 1.134,
## croup 1.52, cantle 1.575, pommel 1.655, a stirrup's tread 0.914 at x 0.288 z -0.06, its side with the blanket 0.30).
## No class_name (project rule): const RobeRide := preload("res://core/anim/robe_ride.gd")

const Horse := preload("res://core/world/mount/horse.gd")   ## the seat's numbers are read from Horse, not copied (2 Dec)
const PAL: Dictionary = Horse.DB.BREEDS["palfrey"]          ## every breed is this one scaled
const PELVIS := 0.955                    ## his pelvis' height on his own rig as Horse seats it (CharacterRig.H_PELVIS)
const SINK: float = Horse.SINK - Horse.SEAT_LIFT             ## m: his pelvis below the seat's top
const SEAT_TOP: float = PAL["seat"]                          ## m: the palfrey's seat (its saddle's top less SEAT_LIFT)
const SEAT_BC: float = PAL["seat"] - PAL["bc"]               ## m: the palfrey's barrel centre below its seat (the breed's height: over this)
const BW: float = PAL["bw"] * Horse.BARREL_PAD               ## m: the palfrey's barrel half width as Horse hands it
const BL: float = PAL["bl"] * Horse.BARREL_PAD               ## m: its half length as handed
const STIR_X: float = PAL["stirrup_x"] / BW                  ## the stirrups' half spread over the handed half width
const TREAD := 1.598                     ## a tread's top below the seat's top, over SEAT_BC (0.588 / 0.368: measured off the glb)
const ORIGIN_Z: float = Horse.SEAT_BACK * SEAT_TOP / Horse.OLD_UNIT   ## m: the rig's origin ahead of the horse's own, a palfrey's
const PAD := 0.03                        ## m: the tack's thickness over the horse's own surface
const LEG_OUT := 0.185                   ## the cloth hangs this far outside the stirrup's iron (the rig's metres): outside knee and boot
const HEM_UP := 0.26                     ## the riding hem over the tread: under the knee, the boot and the shin's wraps below it
const HEM_BACK := -0.42                  ## where the hem crosses the croup behind him (a palfrey's; the rig's metres)
const HEM_LEVEL := Vector2(-0.13, 0.24)  ## the level hem along his leg: from behind the boot to beside the knee
const CUT_EASE := 1.4                    ## rows bunch toward the belt (a column 0.9 m long lies on 0.3-0.5 m of him)
const CUT_CLEAR := 0.014                 ## m: the riding cut lies this far over the horse's capsules (the cloth's own 1.6 cm thick, less)
const HEM_SLACK := 0.97                  ## the hem's way round is never longer than this share of the hem as cut


## The breed's size over the palfrey's: x its width, y its height, z its length.
static func size(sad: Vector3, k: float) -> Vector3:
	return Vector3(sad.x * k / BW, (SINK - sad.y * k) / SEAT_BC, sad.z * k / BL)


## The top of the left stirrup's tread, its middle (his right's: x mirrored).
static func tread(sad: Vector3, k: float) -> Vector3:
	var s := size(sad, k)
	return Vector3(STIR_X * sad.x, PELVIS + (SINK - TREAD * (SINK - sad.y * k)) / k, (0.06 * s.z - ORIGIN_Z * s.y) / k)


## A point of the horse (the palfrey's own metres: x its left, y up from the ground, z toward its tail) in his skeleton's space.
static func _at(p: Vector3, s: Vector3, k: float) -> Vector3:
	return Vector3(p.x * s.x / k, PELVIS + (p.y * s.y - (SEAT_TOP * s.y - SINK)) / k, -(p.z * s.z + ORIGIN_Z * s.y) / k)


## The horse as capsules: [end a, end b (his skeleton's space), radius (the rig's metres), side (2: the cloth leaves it upward
## and down its own flank; 3: straight out)].
static func capsules(sad: Vector3, k: float) -> Array:
	var s := size(sad, k)
	var rw := (0.29 * s.x + PAD) / k               # the flank with its blanket
	var top := 1.52 * s.y + PAD                    # the croup's top
	var r2 := 0.74 * rw
	return [
		[_at(Vector3(0.0, 1.134, -0.55), s, k), _at(Vector3(0.0, 1.134, 0.78), s, k), rw, 2.0],
		# (the ridge sinks 6 cm from the withers to the tail: behind the saddle there is no tack, and with the cloth's own 1.6 cm
		# the hem stood 3 cm over the bare back where it crosses the croup: a low lens behind him saw the cantle under it)
		[_at(Vector3(0.0, top / s.y - r2 * k / s.y, -0.25), s, k), _at(Vector3(0.0, top / s.y - r2 * k / s.y - 0.06, 0.86), s, k), r2, 2.0],
		[_at(Vector3(0.0, 1.40, -0.30), s, k), _at(Vector3(0.0, 1.62, -0.78), s, k), 0.17 * s.x / k, 3.0],
		[_at(Vector3(-0.10, 1.50, 0.15), s, k), _at(Vector3(0.10, 1.50, 0.15), s, k), (0.075 * s.y + 0.025) / k, 3.0],     # (the cantle: its corners stood through the cloth drawn tight over it at +0.01)
		[_at(Vector3(-0.06, 1.585, -0.25), s, k), _at(Vector3(0.06, 1.585, -0.25), s, k), (0.07 * s.y + 0.01) / k, 3.0],
	]


## The riding cut: where each particle of the skirt's grid (`rest`: cols x rows, the garment as cut; rows 0 and 1 the belt's)
## lies in the saddle. A closed skirt cannot hang down both flanks to its length: its hem has to cross the horse's back behind
## him, and it is 2.6 m round. So the hem goes level along each leg under the knee (the boots and the shins show in the
## stirrups), up the flank behind the leg and across the croup; every column runs straight from its place on the belt to its
## place on that hem, its rows bunched toward the belt (the cloth's own compression is let go while he rides: the folds a real
## robe makes there). Each half's hem is laid along its way by its own length as cut, so no edge is asked to be longer than it is
## (measured: the most 3 %); where a column's line passes through a thigh or the cantle the colliders lift the cloth over it.
static func cut(rest: PackedVector3Array, cols: int, rows: int, sad: Vector3, k: float) -> PackedVector3Array:
	var out := rest.duplicate()
	var s := size(sad, k)
	var caps := capsules(sad, k)
	var xo := STIR_X * sad.x + LEG_OUT
	var xb := (0.30 * s.x + PAD) / k + 0.012
	var yh := tread(sad, k).y + HEM_UP
	var yc := PELVIS + (SINK + 0.018 * s.y - 0.012) / k      # (a finger under the croup's own top: the hem lies on the collider there, it
	                                                         # does not hang over the bare back at the cut's own height: a lens behind saw under it)
	var zc := HEM_BACK * s.z
	var zl := HEM_LEVEL.x
	var zf := HEM_LEVEL.y
	var hem := (rows - 1) * cols
	var arc := PackedFloat32Array()
	arc.resize(cols)
	for c in range(1, cols):
		arc[c] = arc[c - 1] + rest[hem + c].distance_to(rest[hem + c - 1])
	var mid := 0.5 * (arc[cols / 2 - 1] + arc[cols / 2])
	var room := 0.985 * minf(mid, arc[cols - 1] - mid)         # the shorter half's hem (a palfrey's way round takes 0.98 of it)
	var path: Array[Vector3] = []
	var plen := 0.0
	for fit in 32:
		# (a broad horse: the way over its back and down its flank takes more of the hem than a palfrey's: the hem crosses nearer
		# behind him, then is hung higher, until it reaches round to the front of his knee again: on the pit draught the robe
		# ends over the thigh all the way round, it does not stop short behind the leg)
		path = [Vector3(0.0, yc, zc), Vector3(0.15, yc - 0.005, zc + 0.01), Vector3(xb - 0.06, yc - 0.07, zc + 0.04),
			Vector3(xb, yc - 0.20, zc + 0.09), Vector3(xo - 0.05, yh + 0.03, zl - 0.03), Vector3(xo, yh, zl + 0.06), Vector3(xo, yh, zf),
			Vector3(xo - 0.05, yh - 0.01, zf + 0.09)]
		plen = 0.0
		for i in path.size() - 1:
			plen += path[i].distance_to(path[i + 1])
		if plen <= room:
			break
		if zc < -0.30:
			zc = minf(zc + 0.03, -0.30)
		else:
			yh = minf(yh + 0.02, yc - 0.25)
	for c in cols:
		var left := c < cols / 2
		var half := mid if left else arc[cols - 1] - mid
		var at := absf(arc[c] - mid) * minf(plen / half, HEM_SLACK)
		var h := path[path.size() - 1]
		for i in path.size() - 1:
			var l := path[i].distance_to(path[i + 1])
			if at <= l:
				h = path[i].lerp(path[i + 1], at / maxf(l, 1e-6))
				break
			at -= l
		if not left:
			h.x = -h.x
		var w := rest[cols + c]
		for r in range(2, rows):
			out[r * cols + c] = _clear(w.lerp(h, pow(float(r - 1) / (rows - 2), CUT_EASE)), caps)
	return out


## A point of the cut set outside the horse's capsules (CUT_CLEAR over each): a column's straight line from the belt to the croup
## passed through the cantle and the back's ridge, and the cloth, driven to it, was held under them (a lens behind him saw the
## cantle's top as a grey arc between his belt and the hem, and at a gallop's beat the saddle's back under the hem).
static func _clear(p: Vector3, caps: Array) -> Vector3:
	for cp: Array in caps:
		var a: Vector3 = cp[0]
		var ab: Vector3 = (cp[1] as Vector3) - a
		var q := a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
		var d := p - q
		var r := float(cp[2]) + CUT_CLEAR
		if d.length_squared() < r * r:
			p = q + (d.normalized() if d.length_squared() > 1e-10 else Vector3.UP) * r
	return p
