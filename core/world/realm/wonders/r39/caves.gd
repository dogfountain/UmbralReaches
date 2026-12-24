extends RefCounted
## CAVES AND GROTTOS (the world pass): seven caves off the roads, each its own kind, each with an interior to walk, water
## or crystal or root or ember, and something found at the back. Built with the same generator as the deep halls
## (dungeon_kit.gd): a stair cut down into the hill (WorldLanes flight), then three chambers (mouth, middle, deep) under the
## natural ground, rock walls (the "cave" materials: dark stone, mossy stone, pale crystal), stalactites and stalagmites,
## a pool sunk in the middle chamber's floor, a few unshadowed lamps (the kit's light cap applies), and a find.
##   0 crystal grotto   pale crystals in clusters that glow cold, a still pool, an iron chest on a crystal bed
##   1 root cave        roots through the ceiling, a seeping pool, a lost pilgrim's pack (camp) and a chest
##   2 bat cave         hanging bundles, guano heaps, a drip pool, a chest wedged behind fallen rock
##   3 flooded cave     shin-deep water through all three chambers, stepping stones, a chest on a dry island
##   4 ember cave       glowing seams in the walls, fire pits, basalt columns, a chest on a ledge
##   5 bone den         skulls and bones in heaps, a burrow of furs, a chest with a relic
##   6 fungus grotto    shelves of pale fungus, glowing caps, damp moss, a chest in the cap ring
## Each has a mouth marked by two flanking boulders (RockKit) and rubble, is a discovery (world_poi) and sets group `cave`
## with `find_at`. Positions: found by sampling the Far Reaches and the old valley's wild ground 60+ m off every way and
## 90 m apart (WK.find_any); each cave fades at 110 m, its meshes carry LODs when large. Build-time only.
## Modelled (22 Nov): each cave's interior is one sculpt (art/models/wonder_cave_<i>.glb, tools/blender/wonder_caves.py: the three chambers and
## their doorways as an irregular cavity, stalactites, stalagmites and rubble heaps, with its own collision) and the mouth an outcrop with a rock arch
## over the stair's head (wonder_cave_mouth.glb) in place of the two boulders; the kit keeps the stair and its trench, the floor slabs (the walked
## ground and its colliders), the pool, the dressing, fires, chests and lights. No class_name.

const SELF := "res://core/world/realm/wonders/r39/caves.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const DK := preload("res://core/world/realm/wonders/r39/dungeon_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")
const Halls := preload("res://core/world/realm/wonders/r39/deep_halls.gd")
const ROOMS := [[-4.5, 4.5, 0.0, 9.0, 4.4], [-8.0, 8.0, 9.8, 25.0, 5.6], [-5.5, 5.5, 25.8, 36.0, 5.2]]      ## u0, u1, v0, v1, height: the chambers the sculpt follows

## (30 Nov, MAP-2: water drawn over walkways and held by nothing) The middle chamber's pool lies in a basin cut into its floor
## slab, under a kerb: the water 0.1 under the floor, so it meets stone on every side (it was a 10 x 10 m sheet 0.35 m over a flat
## floor, its open edges hanging in the air). Every step out of it stays under Metrics.STEP_MAX (0.45): floor 0.38 + lip 0.05.
const POOL_FLOOR := -0.38               ## the basin's floor (local y; the chamber's floor is 0)
const POOL_Y := -0.1                    ## the water: 0.28 deep
const POOL_LIP := 0.05                  ## the kerb's top over the floor
const POOL_KERB := 0.3                  ## the kerb's width
## The Drowned Cave's water (cave 3): its stepping stones and the island the chest stands on are 0.4 high (higher is more than a
## step from the floor), so the water lies 0.1 under them (it was 0.5, over all of them: the "dry island" was 0.1 under water)
const DROWNED_Y := 0.3

const FIXED := [Vector2(-454.2, 531.0), Vector2(-40.5, 401.1)]          ## the Crystal Grotto's and the Root Cave's own spots (sites ignored)
const NAMES := ["The Crystal Grotto", "The Root Cave", "The Bat Cave", "The Drowned Cave", "The Ember Cave", "The Bone Den", "The Fungus Grotto"]
const LINES := ["a cold light under the heather", "the roots go all the way down", "something lives in the dark and leaves it", "the water came in and stayed",
	"a seam of the rift reached here", "the bears were not the first to dig it", "the cap-ring of a thousand nights"]

var _placed: Array[Vector2] = []
var _picks: Array = []                 ## [centre, yaw] of every cave built, in order: the stored search (wonder_plan.gd)
var _reg := {}                         ## candidate -> [region id, biome] (_suits)


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	# a warm boot builds the caves the last search picked (wonder_plan.gd), in the same order
	var pk := Plan.key("caves", SELF, ["res://core/world/realm/wonders/r39/dungeon_kit.gd"])
	var stored: Variant = Plan.load_plan(pk, SELF)
	# (map audit, 18 Nov: a stored pick is used only while it is still clear of every site the landmarks built before it
	# reserved -- cave 4's stored spot lay inside the Sleeper, built after the plan was made; a stale plan is searched again)
	if stored is Dictionary and _plan_clear((stored as Dictionary).spots):
		var sd: Dictionary = stored
		var spots: Array = sd.spots
		for si in spots.size():
			var sp: Array = spots[si]
			_make(root, si, sp[0] as Vector2, float(sp[1]))
		print(String(sd.log))
		return
	# the whole Realm is the candidate set (a jittered 26 m grid, shuffled): the first seven that pass; every refusal is counted
	var cands := WK.grid(7710, 26.0, 30.0)
	var t := {}
	var n := 0
	var tried := 0
	for fc: Vector2 in FIXED:                                                # the Crystal Grotto and the Root Cave keep the spots they had
		if _cave(root, n, fc):
			n += 1
	# (30 Nov, the world audit's MAP-5) each kind on ground that explains it (SUITS): the first candidate in a suiting place, and
	# only when none passes the first that passes at all. The seven were the first seven to pass anywhere: the Ember Cave ("a seam
	# of the rift reached here") stood in the Long Arches' dry valley and the Fungus Grotto nowhere near the fungus-lit wood
	var used := {}
	var misfit := 0
	while n < 7:
		var made := false
		for want: String in (SUITS.get(n, []) as Array) + [""]:     # its places in order of fit, then anywhere ("")
			for c: Vector2 in cands:
				if used.has(c) or (want != "" and not _suits(want, c)):
					continue
				tried += 1
				if _ok(c, t) and _cave(root, n, c):
					used[c] = true
					made = true
					misfit += 1 if want == "" and SUITS.has(n) else 0
					break
			if made:
				break
		if not made:
			break
		n += 1
	var line := "WONDER caves: %d of 7 (%d of %d candidates tried, %d off their own ground); rejected: %s" % [n, tried, cands.size(), misfit, WK.rejected(t)]
	print(line)
	Plan.save_plan(pk, SELF, {"spots": _picks, "log": line})


## The ground each kind of cave belongs on (region ids or biomes, RealmLayout.REGIONS; the Far Reaches only: WK.grid): the bat cave in
## crags or the open heath's outcrops, the drowned one where the meres and the fens stand, the ember one in the east's crags toward
## the rift (the Bellfall, then any crag), the bone den on the heath (the barrows' country) or the crags, the fungus grotto in the
## Lanternwood, then any old wood. The first two keep the spots they were given.
const SUITS := {2: ["crag", "heath"], 3: ["fen"], 4: ["bellfall", "crag"], 5: ["kingsbarrows", "heath", "crag"], 6: ["lanternwood", "oldforest"]}


## Is `c` in region `want` or on its biome? (each candidate's region looked up once: the search asks up to 15 times)
func _suits(want: String, c: Vector2) -> bool:
	if not _reg.has(c):
		var r: Dictionary = RealmLayout.region_at(c.x, c.y)
		_reg[c] = [String(r.get("id", "")), String(r.get("biome", ""))]
	return want in (_reg[c] as Array)


## Every stored cave still clear of the sites reserved before the caves are built (the Sleeper, the Salt Ship, the halls).
static func _plan_clear(spots: Array) -> bool:
	for sp: Array in spots.slice(2):              # (the first two keep their fixed spots, sites or no)
		var c: Vector2 = sp[0]
		var md := _mouth_dir(c, float(sp[1]))
		if WK.site_hit(Rect2(c - Vector2(10.0, 20.0), Vector2(20.0, 40.0)), 1.0) or md == Vector2.ZERO or _hall_hit(c, md):
			return false
	return true


## Does a cave at `c` running `f` reach a deep hall's rooms? (its stair's head 24 m back, a run of up to 30 m and 37 m of chambers past
## the foot, 11 m to each side: the halls' rooms lie under the ground where no site covers them, and the Drowned Cave ran into the Nave's
## Crypt, TA7)
static func _hall_hit(c: Vector2, f: Vector2) -> bool:
	var r := Rect2(c - f * 25.0, Vector2.ZERO).expand(c + f * 44.0).grow(11.0)
	for hr: Rect2 in Halls.footprints:
		if hr.intersects(r):
			return true
	return false


## How far the ground over the chambers of a cave at `c` running `f` falls under its stair's head (the stair `run` long).
static func _drop(c: Vector2, f: Vector2, run := 20.0) -> float:
	var head := c - f * 24.0
	var top := WK.h(head.x, head.y)
	var low := top
	for ui in range(-12, 13, 3):
		for vi in range(-2, 40, 3):
			var q := head + f * (run + float(vi)) + Vector2(-f.y, f.x) * float(ui)
			low = minf(low, WK.h(q.x, q.y))
	return top - low


## Does the hillside suit a cave at `c` running `f`? At most 9 m of fall over the chambers (with the 9 m of cover a stair of 30 m, what
## _hall_hit keeps clear: on an 84 m cliff the stair ran 157 m through everything in its way), and the land under the mouth's outcrop
## (9 m to each side of the stair's head) within its rock: the base reaches 4.2 m down, the arch stands 7.5 over the head.
static func _seats(c: Vector2, f: Vector2) -> bool:
	if _drop(c, f) > 9.0:
		return false
	var head := c - f * 24.0
	var y := WK.h(head.x, head.y)
	for ui in range(-9, 10, 3):
		for vi in range(-4, 6, 3):
			var q := head + f * float(vi) + Vector2(-f.y, f.x) * float(ui)
			var dy := WK.h(q.x, q.y) - y
			if dy < -3.6 or dy > 6.0:
				return false
	return true


## Which way a cave at `c` runs (its stair's head is 24 m back from `c` against it): downhill first, the other way when the
## downhill head stands on a reserved site; ZERO when both do. (map audit, 18 Nov: the chambers were tested, the stair's
## head never was, and cave 4's mouth and stair stood in the Sleeper's arm.)
static func _mouth_dir(c: Vector2, yaw: float) -> Vector2:
	var ez := Vector2(-sin(yaw), cos(yaw))
	var down := ez if WK.h(c.x - ez.x * 24.0, c.y - ez.y * 24.0) <= WK.h(c.x + ez.x * 24.0, c.y + ez.y * 24.0) else -ez
	for f: Vector2 in [down, -down]:
		var st := c - f * 24.0
		if _dry_head(c, f) and _seats(c, f) and not _mass_hit(Rect2(st - Vector2(10.0, 10.0), Vector2(20.0, 20.0))) and not _mass_hit(Rect2(c - f * 13.0 - Vector2(4.0, 4.0), Vector2(8.0, 8.0))):
			return f
	return Vector2.ZERO


## The fixed caves' way (sites are theirs to ignore): downhill when its head is dry, else uphill, ZERO when both are wet.
static func _dry_dir(c: Vector2, yaw: float) -> Vector2:
	var ez := Vector2(-sin(yaw), cos(yaw))
	var down := ez if WK.h(c.x - ez.x * 24.0, c.y - ez.y * 24.0) <= WK.h(c.x + ez.x * 24.0, c.y + ez.y * 24.0) else -ez
	for f: Vector2 in [down, -down]:
		if _dry_head(c, f):
			return f
	return Vector2.ZERO


## Is the stair's whole run (from 4 m short of `c` back to its head, 24 m back against `f`), its forecourt (6 m further out) and the
## ground 4 m to each side of them out of the Realm's water? (30 Nov, the tour's probe, zz/audit/tour_probe.gd: the Crystal Grotto
## ran downhill into the Reedmere and its head stood 1.35 m under the water; nothing tested the head for water, only the cave's
## middle, WK.wet in _ok. Then floor_water found its lower run 10.4 m under the Reedmere with the head dry: the run is tested too)
static func _dry_head(c: Vector2, f: Vector2) -> bool:
	var side := Vector2(-f.y, f.x)
	for bi in range(4, 31, 2):
		var back := float(bi)
		for s: float in [-4.0, 0.0, 4.0]:
			var q := c - f * back + side * s
			if WK.wet(q.x, q.y):
				return false
	return true


## The nearest spot to a fixed cave's `c0` (rings 6 m apart out to 240 m, 24 bearings each) on dry ground off the ways and the sites
## where a stair on either axis runs dry (_dry_dir), 55 m from the caves already placed; `c0` when there is none (30 Nov: the Crystal Grotto's
## spot by the Reedmere had its run in the water whichever way it turned).
func _dry_spot(c0: Vector2) -> Vector2:
	var why := {}
	for ri in range(1, 41):                          # (to 240 m: the Grotto's corner by the Reedmere is water and map edge to 120 m)
		for ai in 24:
			var a := TAU * float(ai) / 24.0
			var q := c0 + Vector2(cos(a), sin(a)) * 6.0 * float(ri)
			if not RealmLayout.BOUNDS.grow(-30.0).has_point(q):
				WK.rej(why, "edge")
				continue
			if not _ok(q, why):                          # (a moved cave is a found one: the same way, water, spacing, region, town and site tests)
				continue
			if _dry_dir(q, 0.0) != Vector2.ZERO or _dry_dir(q, PI * 0.5) != Vector2.ZERO:
				return q
			WK.rej(why, "stair")
	print("WONDER cave: no dry spot within 240 m of %s: %s" % [c0, WK.rejected(why)])
	return c0


## A landmark's or a place's own ground (a wonder's reserve, a raid floor, a POI, a deep hall) reaching `r`: the masses a stair
## must not run into. The wayside's small dressing sites are left out (they turned away the Bat Cave and the Ember Cave both).
static func _mass_hit(r: Rect2) -> bool:
	for st: Dictionary in WorldLanes.sites:
		var nm := String(st.name)
		if (nm.begins_with("wonder_") or nm.begins_with("raid_") or nm.begins_with("poi_") or nm.begins_with("hall_")) and WorldLanes.site_hits_rect(st, r, 1.0):
			return true
	return false


func _ok(c: Vector2, t: Dictionary) -> bool:
	if RealmLayout.path_dist(c) < 12.0:
		return WK.rej(t, "way")
	if WK.wet(c.x, c.y):
		return WK.rej(t, "water")
	for q: Vector2 in _placed:
		if q.distance_to(c) < 55.0:
			return WK.rej(t, "spacing")
	if WK.region_at(c) in ["hearth", "summit", "rift", "ossuary", "henge"] or WK.in_town(c, 20.0):
		return WK.rej(t, "region")
	if WK.site_hit(Rect2(c - Vector2(10.0, 20.0), Vector2(20.0, 40.0)), 1.0):
		return WK.rej(t, "site")
	return true


func _cave(root: Node, i: int, c0: Vector2) -> bool:
	var f := WK.place_first([c0], Vector2(12.0, 26.0), [0.0, PI * 0.5, PI, PI * 1.5], 14.0, c0 in FIXED)
	if bool(f.get("site", true)):
		return false
	var c: Vector2 = f.pos
	var yaw := float(f.yaw)
	# (30 Nov, Luke: the Grotto moves if no axis keeps its stair dry) a fixed cave whose stair is wet on both axes moves to the
	# nearest ground where one axis is dry (_dry_spot), then is placed there as before
	if i < 2 and _dry_dir(c, yaw) == Vector2.ZERO and _dry_dir(c, yaw + PI * 0.5) == Vector2.ZERO:
		var moved := _dry_spot(c)
		if moved != c:
			print("WONDER cave %d: no dry stair on either axis at %s: moved %.0f m to %s" % [i, c, c.distance_to(moved), moved])
			var f2 := WK.place_first([moved], Vector2(12.0, 26.0), [0.0, PI * 0.5, PI, PI * 1.5], 14.0, true)
			if f2.has("pos"):                             # (no pick: the cave stays where it was found)
				f = f2
				c = f.pos
				yaw = float(f.yaw)
	# (30 Nov, the tour's probe: the Crystal Grotto's head stood 1.35 m under the Reedmere) a fixed cave keeps its spot but turns to
	# the axis whose stair can start on dry ground
	if i < 2 and _dry_dir(c, yaw) == Vector2.ZERO and _dry_dir(c, yaw + PI * 0.5) != Vector2.ZERO:
		yaw += PI * 0.5
	if i >= 2 and _mouth_dir(c, yaw) == Vector2.ZERO:
		yaw += PI * 0.5                                   # the other axis: its stair may run clear where this one could not
		if _mouth_dir(c, yaw) == Vector2.ZERO:
			return false
	if i >= 2 and _hall_hit(c, _mouth_dir(c, yaw)):
		return false
	_placed.append(c)
	_picks.append([c, yaw])
	return _make(root, i, c, yaw)


## The cave `i` at centre `c`, its stair running along `yaw`: the build from a pick.
func _make(root: Node, i: int, c: Vector2, yaw: float) -> bool:
	var ez := Vector2(-sin(yaw), cos(yaw))
	var fwd2 := ez if WK.h(c.x - ez.x * 24.0, c.y - ez.y * 24.0) <= WK.h(c.x + ez.x * 24.0, c.y + ez.y * 24.0) else -ez
	if i >= 2:
		var md := _mouth_dir(c, yaw)
		if md != Vector2.ZERO:
			fwd2 = md
	else:
		var dd := _dry_dir(c, yaw)
		if dd != Vector2.ZERO:
			fwd2 = dd
		else:
			print("WONDER cave %d: no dry head on either axis at %s: its stair starts in the water (move the fixed spot)" % [i, c])
	var d := DK.new()
	d.k = WK.new()
	d.k.setup(root, "Cave%d" % i, 8300 + i)
	d.fwd = Vector3(fwd2.x, 0.0, fwd2.y)
	d.side = d.fwd.cross(Vector3.UP)
	var start := c - fwd2 * 24.0
	d.run = 20.0
	d.o = Vector3(start.x, WK.h(start.x, start.y), start.y)
	# (map audit: every 3 m over the whole footprint and 1.6 m more cover: caves 1, 2 and 4 showed their roof slabs and
	# black walls through the turf of their hillsides)
	d.yf = d.o.y - _drop(c, fwd2) - 9.0
	# a stair no steeper than ~31 degrees: cave 3's mouth stands 28 m over its floor and 20 m of run made a 54 degree wall nobody can walk down
	if (d.o.y - d.yf) / 0.6 > d.run:
		d.run = ceilf((d.o.y - d.yf) / 0.6)
		d.yf = d.o.y - _drop(c, fwd2, d.run) - 9.0
	d.wall = "cave"
	d.trim = "cave"
	d.ceil_key = "cave"
	d.floor_key = "cave"
	d.light = Color(0.6, 0.78, 1.0) if i in [0, 3, 6] else Color(1.0, 0.7, 0.4)
	d.k.poi("cave_%d" % i, String(NAMES[i]), String(LINES[i]), WK.region_at(c) if WK.region_at(c) != "" else "road")
	d.k.host.add_to_group("cave")
	d.k.host.set_meta("threshold_at", d.o)
	WorldLanes.register_flight("cave_%d" % i, d.o, Vector3(d.o.x + d.fwd.x * d.run, d.yf, d.o.z + d.fwd.z * d.run), DK.CUT, true)
	WK.reserve("cave_mouth_%d" % i, Vector2(d.o.x, d.o.z), Vector2(8.0, 6.0), yaw, d.o.y - 2.0, d.o.y + 6.0)
	d.portal()                                                             # the land opens at the stair's foot (TA7)
	# (the dressing hangs on the sculpt's rock: a rebuilt sculpt is new dressing)
	var rock_salt: int = WK.GenCache.salt("res://art/models/wonder_cave_%d.glb" % i)
	if not d.k.cached(WK.fp(SELF, [i, d.o, d.yf, d.fwd, WK.tsig(c, 30.0), rock_salt])):
		_mouth(d, i)
		d.stair(3.0)
		_portal_rock(d)
		_floors(d, i)
		_dress(d, i)
	_models(d, i)                                                          # (outside the cached part: the models are placed on every build)
	d.k.host.set_meta("find_at", d.p(0.0, 0.3, 33.0))
	var n: int = d.k.commit(110.0)
	d.zone(-8.0, 8.0, 0.0, 36.0, 5.8, "cave", "hollow" if i == 1 else "cave")
	print("WONDER cave %d %s at %s floor %.1f: %d meshes, %d fires, %d lights, %d chests" % [i, String(NAMES[i]), Vector2(d.o.x, d.o.z), d.yf, n, d.k.fires, d.k.lights, d.k.chests])
	return true


## The rock that fills the mouth's row of land (DungeonKit.portal_frame's work, fitted to the sculpt: a hall's jambs and lintel stand where a
## hall's walls and roof end, and came through the caves' vault and side pockets as flat panels). Over the stair a lintel and a jamb each
## side, ending at the first chamber's front wall (the sculpt keeps to v > 0.05 there), with a brow down to the sculpt's own arch; over the
## chamber only the fill above its highest dome (ROOF).
const LINTEL := 4.2
const BROW := 3.3
const ROOF := 7.1
func _portal_rock(d) -> void:
	var row: Vector2 = d._row()
	var v0 := row.x - 0.4
	var v1 := row.y + 0.4
	d.blk("cave", -2.45, 2.45, -0.78, -0.02, BROW, LINTEL + 0.02, 0.88)
	for j in 10:
		var ua := -10.4 + 2.08 * float(j)
		var ub := ua + 2.08
		var top := ROOF + 1.0
		for uq: float in [ua, (ua + ub) * 0.5, ub]:
			for vq: float in [v0, (v0 + v1) * 0.5, v1]:
				var q: Vector3 = d.p(uq, 0.0, vq)
				top = maxf(top, WK.h(q.x, q.z) - d.yf + 0.35)
		d.blk("cave", ua, ub, v0, 0.0, LINTEL, top, 0.9)
		d.blk("cave", ua, ub, 0.0, v1, ROOF, top, 0.9)
	for s: float in [-1.0, 1.0]:                                # (2.4: the outer face of the stair's trench walls, which end at v -0.7; from there the door's cheeks)
		d.blk("cave", minf(s * 2.4, s * 10.4), maxf(s * 2.4, s * 10.4), v0, 0.0, -1.2, LINTEL, 0.9)
		d.blk("cave", minf(s * 1.58, s * 2.42), maxf(s * 1.58, s * 2.42), -0.8, -0.03, -0.6, LINTEL, 0.86)


## The cave's own rock as it is drawn, for the dressing that hangs from it or grows on it (cold build only: the kit caches what it makes).
static func _rock(i: int) -> TriangleMesh:
	var ps := load("res://art/models/wonder_cave_%d.glb" % i) as PackedScene
	var root := ps.instantiate()
	var tm: TriangleMesh = null
	for mi: MeshInstance3D in root.find_children("*__rock", "MeshInstance3D", true, false):
		tm = mi.mesh.generate_triangle_mesh()
	root.free()
	return tm


## The rock met from (u, y, v) along `dir` (both in the cave's frame): [point, normal] in the world, or [] within `reach` metres of nothing.
func _meet(d, rock: TriangleMesh, at: Vector3, dir: Vector3, reach := 9.0) -> Array:
	var n := dir.normalized()
	var hit: Dictionary = rock.intersect_ray(Vector3(-at.x, at.y, at.z), Vector3(-n.x, n.y, n.z)) if rock != null else {}      # (the model's x is -u)
	if hit.is_empty():
		return []
	var q: Vector3 = hit.position
	if q.distance_to(Vector3(-at.x, at.y, at.z)) > reach:
		return []
	var m: Vector3 = hit.normal
	var out := (-m if m.dot(Vector3(-n.x, n.y, n.z)) > 0.0 else m).normalized()
	return [d.p(-q.x, q.y, q.z), (d.side * -out.x + Vector3.UP * out.y + d.fwd * out.z).normalized()]


## The walked ground: each chamber's floor slab as the kit lays it (its top is the floor, the doorways between the chambers lie on the slabs'
## overlap); the walls and ceilings are the sculpt's, with its own collision, and nothing stands behind them: the sculpt runs on under the
## slabs and is whole but for the stair's arrival (the backing slabs that once hid its slits came through its pockets as flat walls). In every cave but the Drowned Cave the middle chamber's slab
## is laid round its pool's basin (pool_rect), the basin's floor under it and a kerb round its rim.
func _floors(d, i: int) -> void:
	for ri in ROOMS.size():
		var r: Array = ROOMS[ri]
		d.count.rooms += 1
		var top := -0.0025 * float(d.count.rooms)            # (as DungeonKit.room: over the most two boxes' face insets differ)
		var u0: float = float(r[0]) - d.T
		var u1: float = float(r[1]) + d.T
		var v0: float = float(r[2]) - d.T
		var v1: float = float(r[3]) + d.T
		if ri != 1 or i == 3:
			d.blk(d.floor_key, u0, u1, v0, v1, -0.6, top, 0.9)
			continue
		var pr := pool_rect(i)
		d.blk(d.floor_key, u0, pr.position.x, v0, v1, -0.6, top, 0.9)
		d.blk(d.floor_key, pr.end.x, u1, v0, v1, -0.6, top, 0.9)
		d.blk(d.floor_key, pr.position.x, pr.end.x, v0, pr.position.y, -0.6, top, 0.9)
		d.blk(d.floor_key, pr.position.x, pr.end.x, pr.end.y, v1, -0.6, top, 0.9)
		d.blk(d.floor_key, pr.position.x, pr.end.x, pr.position.y, pr.end.y, POOL_FLOOR - 0.6, POOL_FLOOR, 0.82)
		# the kerb: 2 cm over the basin's edge (no face shared with the slab's side), its foot under the water (none shared with it)
		var ki := pr.grow(-0.02)
		var ko := pr.grow(POOL_KERB)
		d.blk(d.trim, ko.position.x, ko.end.x, ko.position.y, ki.position.y, -0.15, POOL_LIP, 0.74)
		d.blk(d.trim, ko.position.x, ko.end.x, ki.end.y, ko.end.y, -0.15, POOL_LIP, 0.74)
		d.blk(d.trim, ko.position.x, ki.position.x, ki.position.y, ki.end.y, -0.15, POOL_LIP, 0.74)
		d.blk(d.trim, ki.end.x, ko.end.x, ki.position.y, ki.end.y, -0.15, POOL_LIP, 0.74)


## The middle chamber's pool (u across, v along: x0, v0, width, length), kept off each cave's own dressing: the root cave's camp (u 4.5,
## its pieces 3 m round), the bat cave's rubble (u -6), the ember cave's two fire pits (u +-4), the bone den's fire (u -3). The sculpt's
## pillars (caves 0, 4, 6: u +-5.4, r 0.7) and stalagmites (|u| 5.4..7.1) stand outside every one.
static func pool_rect(i: int) -> Rect2:
	match i:
		1: return Rect2(-4.0, 13.0, 4.5, 9.0)
		2: return Rect2(-2.5, 13.0, 6.5, 9.0)
		4: return Rect2(-2.6, 13.0, 5.2, 9.0)
		5: return Rect2(-1.0, 13.0, 5.0, 9.0)
	return Rect2(-4.0, 13.0, 8.0, 9.0)


## Where the Drowned Cave's first sheet starts (v; the stair's foot is v 0): two treads up the stair, the treads counted as
## DungeonKit.stair counts them (WK.RISER; 30 Nov: a 0.4 m count put the edge 1.8 treads back, hanging over the second tread from the
## foot, 0.08 m under the water). The last tread is at the floor (0), the one before it one riser up (0.22, in the water), the third
## two risers up (0.44, 0.14 over it): the sheet's edge meets that riser's stone.
static func drowned_edge(rise: float, run: float) -> float:
	return -2.0 * run / float(maxi(8, int(ceilf(rise / WK.RISER))))


## A random spot's u moved off the pool and its kerb into the dry strips beside it, |u| <= lim (no new draw from the rng: the dressing
## after it keeps its place).
static func _off_pool(pr: Rect2, u: float, v: float, lim: float) -> float:
	var g := pr.grow(POOL_KERB + 0.35)
	if not g.has_point(Vector2(u, v)):
		return u
	var t := (u - g.position.x) / g.size.x
	return lerpf(-lim, g.position.x, t * 2.0) if t < 0.5 else lerpf(g.end.x, lim, (t - 0.5) * 2.0)


## The cave's sculpt and the mouth's outcrop (frames: DungeonKit's u / y / v; the model's x is turned to -side so the transform stays a rotation).
func _models(d, i: int) -> void:
	var tint := "cave_moss" if i in [1, 6] else "cave"
	var inner: Node3D = d.k.model("wonder_cave_%d.glb" % i, Transform3D(Basis(-d.side, Vector3.UP, d.fwd), d.p(0.0, 0.0, 0.0)))
	var outer: Node3D = d.k.model("wonder_cave_mouth.glb", Transform3D(Basis(-d.side, Vector3.UP, d.fwd), d.o))
	for root: Node3D in [inner, outer]:
		if root == null:
			continue
		for n in root.find_children("*", "MeshInstance3D", true, false):
			if String(n.name).contains("__rock"):
				(n as MeshInstance3D).material_override = OssKit.mat(tint if root == inner else "cave")


## The mouth's rubble and hanging moss (kit geometry: cached with the rest).
func _mouth(d, _i: int) -> void:
	# fallen stone at the foot of the outcrop's two legs, clear of the forecourt (it lay across the way in, and hung over the open stair)
	for s: float in [-1.0, 1.0]:
		Dress.rubble(d.k, d.o + d.side * (s * 4.9) + d.fwd * -5.0, 1.7, 5, "cave", true)
	# (grounding check: the moss strands hung from empty air over the mouth, up to 1.75 m over the ground at cave 3: nothing spans the mouth to hang them from)


func _stalks(d, rooms: Array, n: int) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	d.k.kit.visual = false                  # (the sculpt carries the stalactites; the draws stay so the dressing after them stands where it did)
	for r: Array in rooms:
		var u0: float = r[0]
		var u1: float = r[1]
		var v0: float = r[2]
		var v1: float = r[3]
		var h: float = r[4]
		for j in n:
			var u := rng.randf_range(u0 + 0.8, u1 - 0.8)
			var v := rng.randf_range(v0 + 0.8, v1 - 0.8)
			var l := rng.randf_range(0.8, 2.4)
			d.k.tube("cave", d.p(u, h, v), d.p(u + rng.randf_range(-0.1, 0.1), h - l, v), 0.28 * l * 0.5 + 0.08, 0.02, 5, false, rng.randf_range(0.7, 1.0))
			if rng.randf() < 0.6:
				var l2 := rng.randf_range(0.4, 1.4)
				d.k.tube("cave", d.p(u + 0.8, 0.0, v + 0.5), d.p(u + 0.8, l2, v + 0.5), 0.3, 0.03, 5, false, rng.randf_range(0.7, 1.0))
	d.k.kit.visual = true


## The Crystal Grotto's end chamber: `n` clusters, each a six-sided point with three or four smaller ones leaning out of its foot. A point
## over 1 m is solid; none stands on the way from the door to the chest (|u| < 1.5) or through its bed.
func _crystals(d, n: int, lamps: int) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	for j in n:
		var u := rng.randf_range(-4.5, 4.5)
		var v := rng.randf_range(26.5, 35.0)
		u += signf(u) * maxf(0.0, 1.5 - absf(u)) if v < 34.4 else 0.0
		var c: Vector3 = d.p(u, -0.05, v)
		var l := rng.randf_range(0.8, 2.4)
		var tilt := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
		_crystal(d.k, c, Vector3.UP * l + tilt, 0.16 + 0.07 * l, l > 1.0)
		for t in 3 + j % 2:
			var a := TAU * (float(t) / float(3 + j % 2) + float(j) * 0.37)
			var out := Vector3(cos(a), 0.0, sin(a))
			_crystal(d.k, c + out * (0.12 + 0.05 * l), (Vector3.UP + out * (0.45 + 0.12 * float(t % 3))) * l * (0.34 + 0.09 * float((t + j) % 3)), 0.07 + 0.035 * l, false)
		if j % 3 == 0:
			d.k.kit.box("glow", c + Vector3.UP * (l * 0.5) + tilt * 0.5, Vector3(0.1, l * 0.6, 0.1), d.basis(), false, 0.9)
	for j in lamps:
		d.k.lamp(d.p(-3.0 + 3.0 * float(j), 1.6, 30.5 + float(j % 2) * 2.0), Color(0.6, 0.8, 1.0), 1.2, 8.0)


## A root hung from the roof over (u, v), `l` long and bending, `r` thick at the rock, its tip never lower than 2.1 m over the floor.
func _hung_root(d, rock: TriangleMesh, u: float, v: float, l: float, r: float) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	var bend := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
	var shade := rng.randf_range(0.55, 0.85)
	var roof := _meet(d, rock, Vector3(u, 2.5, v), Vector3.UP)
	if roof.is_empty():
		return
	var at: Vector3 = roof[0]
	l = minf(l, at.y - d.yf - 2.1)
	if l < 0.5:
		return
	var prev := at + Vector3.UP * 0.25
	for i in range(1, 5):
		var t := float(i) / 4.0
		var cur: Vector3 = at + Vector3.DOWN * (l * t) + (d.side * bend.x + d.fwd * bend.z) * (0.45 * l * t * t) + d.side * (sin(t * 7.0 + bend.x * 3.0) * 0.08 * l)
		d.k.tube("bark", prev, cur, r * lerpf(1.0, 0.12, float(i - 1) / 4.0), r * lerpf(1.0, 0.12, t), 6, false, shade)
		prev = cur


## A root down the side wall (`s` = -1 or 1) at `v`: from under the vault to the floor, a hand proud of the rock the whole way.
func _wall_root(d, rock: TriangleMesh, s: float, v: float) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	var shade := rng.randf_range(0.55, 0.85)
	var pts: Array[Vector3] = []
	for y: float in [4.6, 3.7, 2.8, 1.9, 1.0, 0.25]:
		var w := _meet(d, rock, Vector3(s * 4.0, y, v), Vector3(s, 0.0, 0.0))
		v += rng.randf_range(-0.35, 0.35)
		if w.is_empty() or (not pts.is_empty() and (w[0] as Vector3).distance_to(pts.back()) > 1.5):
			break                                                       # a hollow or a heap in the wall: the root goes into the rock there
		pts.append((w[0] as Vector3) + (w[1] as Vector3) * 0.07)
	if not pts.is_empty():                                              # (and its end runs on into the rock or the floor, not off in the air)
		pts.append(pts.back() + (d.side * s + Vector3.DOWN) * 0.35)
	for i in range(1, pts.size()):
		d.k.tube("bark", pts[i - 1], pts[i], lerpf(0.24, 0.1, float(i - 1) / 5.0), lerpf(0.24, 0.1, float(i) / 5.0), 6, false, shade)


## A crack of the rift's fire in the side wall (`s` = -1 or 1), running up from (`y`, `v`) and leaning: a streak laid on the rock's own face.
func _seam(d, rock: TriangleMesh, s: float, y: float, v: float, width: float) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	var lean := rng.randf_range(-0.22, 0.22)
	var pts: Array = []
	var nrms: Array = []
	for i in 8:
		var w := _meet(d, rock, Vector3(s * 4.0, y + 0.24 * float(i), v), Vector3(s, 0.0, 0.0))
		v += lean + rng.randf_range(-0.12, 0.12)
		if w.is_empty() or (not pts.is_empty() and (w[0] as Vector3).distance_to(pts.back()) > 0.9):
			break                                                       # the wall turns away here: the crack ends at the edge
		pts.append((w[0] as Vector3) + (w[1] as Vector3) * 0.03)
		nrms.append(w[1])
	Dress.streak(d.k, pts, nrms, width, "lava", 0.9)


## One crystal point from `at` along `up`: a six-sided shaft that widens a little, then its faces closing to a tip.
static func _crystal(k, at: Vector3, up: Vector3, r: float, solid: bool) -> void:
	var neck := at + up * 0.72
	k.tube("crystal", at, neck, r * 0.85, r, 6, false, 0.95)
	k.tube("crystal", neck, at + up, r, 0.015, 6, false, 1.05)
	if solid:
		k.kit.col_box(at + up * 0.42, Vector3(r * 1.5, r * 1.5, up.length() * 0.84), WK.frame(up))


## A pale cap `h` tall and `r` across its brim's half: a stalk to the cap's gills, a domed top, its glow under the brim when `lit`.
static func _cap(k, at: Vector3, h: float, r: float, twist: float, lit: bool) -> void:
	var top := at + Vector3.UP * h
	k.tube("chalk", at + Vector3.DOWN * 0.03, top, 0.05 + r * 0.14, 0.03 + r * 0.1, 6, false, 0.8, Vector2(1.0, -1.0), false, twist)
	k.tube("chalk", top + Vector3.DOWN * (r * 0.05), top, r * 0.98, r * 0.12, 8, false, 0.55, Vector2(1.0, -1.0), false, twist, true)      # the gills, seen from under
	k.tube("chalk", top + Vector3.DOWN * (r * 0.05), top + Vector3.UP * (r * 0.26), r, r * 0.74, 8, false, 0.9, Vector2(1.0, -1.0), false, twist)
	k.tube("chalk", top + Vector3.UP * (r * 0.26), top + Vector3.UP * (r * 0.44), r * 0.74, 0.02, 8, false, 1.0, Vector2(1.0, -1.0), false, twist)
	if lit:
		k.kit.box("glow", top + Vector3.DOWN * 0.05, Vector3(r * 0.5, 0.05, r * 0.5), Basis(Vector3.UP, twist), false, 0.8)


## A bat asleep, hung by its feet from `at` (on the rock): head down, its wings folded round it.
static func _bat(k, at: Vector3, l: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var hip := at + Vector3.DOWN * (l * 0.16)
	var neck := at + Vector3.DOWN * (l * 0.8)
	k.tube("dark", at + Vector3.UP * 0.05, hip, 0.015, l * 0.1, 5, false, 0.6)
	k.tube("dark", hip, at + Vector3.DOWN * (l * 0.55), l * 0.1, l * 0.17, 6, false, 0.75)
	k.tube("dark", at + Vector3.DOWN * (l * 0.55), neck, l * 0.17, l * 0.07, 6, false, 0.7)
	k.tube("dark", neck, at + Vector3.DOWN * l, l * 0.09, 0.02, 5, false, 1.0)
	for s: float in [-1.0, 1.0]:
		var sh := neck + b.x * (s * l * 0.12)
		var tip := at + Vector3.DOWN * (l * 0.1) + b.x * (s * l * 0.07) + b.z * (l * 0.12)
		var edge := at + Vector3.DOWN * (l * 0.5) + b.x * (s * l * 0.21) + b.z * (l * 0.1)
		k.kit.quad("dark", hip + b.x * (s * l * 0.08), sh, edge, tip, b.x * s + b.z * 0.4, false, 0.5)                      # the wing's leather
		k.tube("dark", neck + b.x * (s * l * 0.05), neck + b.x * (s * l * 0.1) + Vector3.DOWN * (l * 0.17), l * 0.035, 0.005, 4, false, 0.8)      # an ear


func _dress(d, i: int) -> void:
	var rng: RandomNumberGenerator = d.k.rng
	_stalks(d, [[-8.0, 8.0, 9.8, 25.0, 5.6], [-4.5, 4.5, 0.0, 9.0, 4.4], [-5.5, 5.5, 25.8, 36.0, 5.2]], 7)
	d.lamp(0.0, 3.0, 4.0, 0.9, 8.0)
	d.lamp(0.0, 3.4, 17.0, 1.0, 10.0)
	# a pool in the middle chamber (shallow, still, in its basin: _floors), with stepping stones across it, flush with its kerb
	var pr := pool_rect(i)
	if i != 3:
		d.water(pr.position.x, pr.end.x, pr.position.y, pr.end.y, POOL_Y)
		for j in 5:
			var su: float = pr.get_center().x + rng.randf_range(-1.2, 1.2)
			d.k.kit.box("cave", d.p(su, (POOL_FLOOR + POOL_LIP) * 0.5, pr.position.y + 0.9 + (pr.size.y - 1.8) * float(j) / 4.0), Vector3(1.2, POOL_LIP - POOL_FLOOR, 1.0), Basis(Vector3.UP, rng.randf() * TAU), true, 0.85)
	var find_pos: Vector3 = d.p(0.0, 0.0, 33.0)
	var rock: TriangleMesh = _rock(i) if i in [1, 2, 4] else null
	var loot := {"grave_ash": 12 + i, "grave_iron": 1 + i % 2}
	if i in [0, 5]:
		loot["relic_fragment"] = 1
	match i:
		0:
			_crystals(d, 22, 3)
			d.k.kit.box("crystal", find_pos + Vector3.UP * 0.2, Vector3(2.4, 0.4, 2.0), d.basis(), true, 0.95)
		1:
			# the roots come through the roof and hang, bending; every third finds the wall and follows it down to the floor
			for j in 12:
				var u := rng.randf_range(-7.0, 7.0)
				var v := rng.randf_range(10.5, 24.5)
				if j % 3 == 2:
					_wall_root(d, rock, signf(u), v)
				else:
					_hung_root(d, rock, u, v, rng.randf_range(1.6, 2.9), 0.2)
			for j in 14:
				var t := (float(j) + rng.randf()) / 14.0
				_hung_root(d, rock, lerpf(-7.0, 7.0, t), lerpf(12.0, 24.0, t), rng.randf_range(1.0, 2.6), 0.055)
			Dress.camp(d.k, d.p(4.5, 0.0, 15.0), 0.6)
			d.k.chest("cave_1_pack", "wood", d.p(5.5, 0.1, 13.6), 0.0, {"grave_ash": 8, "grave_iron": 1})
		2:
			for j in 20:
				var roof := _meet(d, rock, Vector3(rng.randf_range(-7.0, 7.0), 3.0, rng.randf_range(10.5, 24.5)), Vector3.UP)
				var l := rng.randf_range(0.42, 0.7)
				if not roof.is_empty():
					_bat(d.k, roof[0], l, rng.randf() * TAU)
			Dress.rubble(d.k, d.p(-6.0, 0.0, 23.0), 2.5, 14, "cave")
			Dress.rubble(d.k, d.p(3.0, 0.0, 28.0), 2.0, 10, "cave")
		3:
			# one sheet a chamber, each run to the middle of the doorways (the sculpt's rock closes their sides) so the water is
			# whole from end to end (30 Nov: it stopped at each chamber's edge and hung 0.5 m over the dry doorway floors), and the
			# first from the stair's foot (drowned_edge): its last two treads stand in the water, the sheet's edge meets the third's riser
			d.water(-4.5, 4.5, drowned_edge(d.o.y - d.yf, d.run), 9.4, DROWNED_Y)
			d.water(-8.0, 8.0, 9.4, 25.4, DROWNED_Y)
			d.water(-5.5, 5.5, 25.4, 36.0, DROWNED_Y)
			for j in 14:
				d.k.kit.box("cave", d.p(0.5 * sin(float(j)), 0.0, 2.0 + 2.4 * float(j)), Vector3(1.3, 0.8, 1.2), Basis(Vector3.UP, float(j)), true, 0.85)      # (stepping stones 0.4 m high: 0.7 was more than a step)
			d.k.kit.box("cave", find_pos, Vector3(3.0, 0.8, 2.6), d.basis(), true, 0.9)
		4:
			for j in 16:                                                         # seams of the rift's fire in the walls, laid on the rock
				_seam(d, rock, -1.0 if j % 2 == 0 else 1.0, 0.6 + 2.2 * rng.randf(), 10.5 + 14.0 * rng.randf(), rng.randf_range(0.22, 0.42))
			d.k.fire(d.p(-4.0, 0.4, 15.0), 0.9, 1.8)
			d.k.fire(d.p(4.0, 0.4, 20.0), 0.9, 1.8)
			for u: float in [-4.2, -2.7, 2.3, 3.5, 4.6]:                         # basalt columns, the way to the chest left open between them (one stood in it)
				var cp: Vector3 = d.p(u, 0.0, 27.0 + rng.randf() * 7.0)
				d.k.tube("dark", cp, cp + Vector3.UP * rng.randf_range(2.0, 4.5), 0.5, 0.45, 6, true, 0.6)
			d.k.kit.box("cave", find_pos, Vector3(2.6, 0.8, 2.2), d.basis(), true, 0.9)
		5:
			# the heaps the bears left, in the dry strips beside the pool and out of the way through (the skulls hung in the air one by one)
			for hp: Vector3 in [Vector3(-6.0, 11.9, 1.0), Vector3(-4.6, 18.4, 0.9), Vector3(-6.3, 22.6, 1.1), Vector3(6.4, 12.2, 1.1), Vector3(6.3, 17.6, 0.9), Vector3(5.6, 23.4, 1.0)]:
				Dress.bone_heap(d.k, d.p(hp.x, 0.0, hp.y), hp.z, 24)
			# the burrow: furs and bedding thrown down at one side of the way to the chest
			for fb: Array in [[3.2, 29.0, 0.2], [3.9, 29.4, 0.5], [3.3, 30.4, 1.5], [4.1, 30.6, -0.2]]:
				d.k.prop("camp_bedroll", d.p(fb[0], 0.0, fb[1]), atan2(d.fwd.x, d.fwd.z) + float(fb[2]), 1.9)
			d.k.prop("camp_hides", d.p(4.6, 0.0, 28.0), atan2(d.fwd.x, d.fwd.z) + 1.1, 1.9)
			d.k.fire(d.p(-3.0, 0.2, 14.0), 0.7, 1.4)
		_:
			for j in 18:
				var u := rng.randf_range(-7.4, 7.4)
				var v := rng.randf_range(10.5, 24.5)
				u = _off_pool(pr, u, v, 7.4)
				_cap(d.k, d.p(u, 0.0, v), 0.24 + 0.24 * rng.randf(), rng.randf_range(0.32, 0.5), rng.randf() * TAU, true)
			d.k.lamp(d.p(0.0, 1.4, 17.0), Color(0.5, 0.95, 0.8), 1.2, 10.0)
			for j in 8:
				var a := TAU * float(j) / 8.0
				_cap(d.k, find_pos + Vector3(cos(a) * 2.4, 0.0, sin(a) * 2.4), 0.26 + 0.05 * float(j % 3), 0.4 - 0.05 * float(j % 2), a, false)
	d.k.chest("cave_%d_find" % i, "iron", find_pos + Vector3(0.0, 0.5 if i in [0, 3, 4] else 0.1, 0.0), atan2(-d.fwd.x, -d.fwd.z), loot)
	d.lamp(0.0, 3.8, 32.0, 1.0, 9.0)
