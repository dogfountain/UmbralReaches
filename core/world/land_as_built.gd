extends RefCounted
## THE GROUND AS BUILT (28 Nov). TerrainStamp moves the terrain under sites, mounds and settled floors after RealmLand's height grid is
## made (measured on the full build: 9,168 of its 242,963 vertices by more than 0.4 m, 2,270 by more than 2.5 m, up to 18 m, in 322
## places: every site worth walking to), and RealmLand.height_at went on answering the ground as designed. Everything that asks it
## while the game runs was wrong by that much there: footprints laid under raised ground and in the air over lowered ground, no
## trample or prints where the ground rose 0.9 m, beasts, litter, strikes and signs seated on a ground that is not there.
## TerrainStamp.release() hands the build's total change here once the Realm is built: from then on height_at IS the terrain (within
## 0.15 m on 3,985 of 4,000 moved spots against the collider: zz/stamp_probe). While the Realm builds nothing changes.
## The grid is REPLACED by a new array, never written in place: the land cache may hold the designed one (Endgame.borrow says so),
## and the cover's worker threads may still be reading it, so it stays alive here (design_height_at answers from it).
## Load by path (no class_name; RealmLand has no room for this: its file is held under 1,000 lines by tools/lint.sh).

const Land := preload("res://core/world/realm/realm_land.gd")

static var _design := PackedFloat32Array()
static var _owner := 0                    ## the terrain body the stamps were taken for (a new build has another)


## `dh`: grid index -> metres the terrain moved (TerrainStamp._dh), on the grid x0, z0, step, nx, nz. Returns the vertices taken
## (0 when the grid is not RealmLand's own).
static func take(dh: Dictionary, x0: float, z0: float, step: float, nx: int, nz: int, owner_id: int) -> int:
	var h0 := Land._h
	if h0.is_empty() or dh.is_empty() or nx != Land.GNX or nz != Land.GNZ or h0.size() != nx * nz:
		return 0
	if absf(x0 - Land.GX0) > 0.001 or absf(z0 - Land.GZ0) > 0.001 or absf(step - Land.STEP) > 0.001:
		return 0
	var h := h0.duplicate()
	var n := 0
	for k: int in dh:
		if k >= 0 and k < h.size():
			h[k] += float(dh[k])
			n += 1
	_design = h0
	_owner = owner_id
	Land._h = h
	return n


## The ground as the land designed it, before any site moved it (RealmLand.height_at until the Realm is built).
static func design_height_at(x: float, z: float) -> float:
	if _design.is_empty() or _design.size() != Land._h.size() or not is_instance_valid(instance_from_id(_owner)):
		return Land.height_at(x, z)
	var nx := Land.GNX
	var fx := clampf((x - Land.GX0) / Land.STEP, 0.0, nx - 1.001)
	var fz := clampf((z - Land.GZ0) / Land.STEP, 0.0, Land.GNZ - 1.001)
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	return lerpf(lerpf(_design[j * nx + i], _design[j * nx + i + 1], tx), lerpf(_design[(j + 1) * nx + i], _design[(j + 1) * nx + i + 1], tx), tz)
