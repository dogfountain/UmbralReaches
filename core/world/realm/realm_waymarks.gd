extends RefCounted
## THE WAYMARKS (Luke, 24 Nov: "a location should feel like a distance from another"; docs/world_aaa/basis.md): the small
## scale-3 landmarks that set the walking tempo in the gaps the 1.5x spread opened, and the breadcrumbs toward hidden places.
##
## Every way (RealmLayout.PATHS, the Far Reaches' too) is walked in 5 m steps. A "pull" is anything worth a look: a registered
## site or a named place within reach of the road, or a waymark of this module. When 70..135 m of road have gone by without
## one, a waymark goes up beside the way (a side, an offset, a few metres further on when the first spot is taken). So the
## wanderer, at 4.5 m/s, is drawn every 15 to 30 s. Nothing is a coordinate: spots come from the ways' arc length, their
## sides, the places' distances and the ground.
##
## Kinds (all from the Blender-made props and the lore kit): waystone (names the next place and the one behind), roadside
## shrine (candles, offerings, cloth), lamp post (lit or dark, in its biome's colour), ruined cart with its load spilled,
## menhir ringed with glow-fungus, grave cairn with a name, dead camp with a pack, broken signpost (its arm points on),
## roofless hut, and a warning post with a crimson lantern. Night signals: the lit ones are NightRegistry rows (group
## night_signal, read by LightSignatures) with their own small coloured light, lights capped (LIGHT_CAP) and faded by
## LightPolicy. Jewel tones at dark values: amber candles, teal and violet at the fen and the wood, crimson at the warnings.
##
## Breadcrumbs: for each hidden place (hermit's places, caves, cut stairs: group world_poi) a line of small cairns leaves the
## nearest way and runs to it, closer together as it goes, the last one glowing: a soft countdown.
##
## Built after the terrain stamp and before the flora (every site it registers keeps the trees off, and the wayside plans
## round it). `-- --no-waymarks` turns it off. Load by path (no class_name).

const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Road := preload("res://core/world/realm/lore/road.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const PropModels := preload("res://core/world/realm/prop_models.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Texts := preload("res://core/world/realm/lore/waymark_texts.gd")
const Explore := preload("res://core/world/realm/explore/explore_sites.gd")
const Signposts := preload("res://core/world/realm/signposts.gd")
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")

const STEP := 5.0
const GAP_MIN := 70.0
const GAP_MAX := 135.0
const NEAR_PLACE := 30.0          ## a named place this close to the road is a pull
const NEAR_SITE := 7.0            ## a registered site this close (WorldLanes.site_at reach)
const LIGHT_CAP := 44
const MIN_PATH := 55.0
const END_SKIP := 18.0            ## no waymark this close to a way's ends (the junctions have their posts and lamps)

## kind -> [half footprint (m), base weight]
const KINDS := {
	"waystone": [1.0, 2.5], "shrine": [1.8, 2.0], "lamp": [0.9, 2.0], "cart": [2.8, 1.8], "menhir": [2.5, 1.8],
	"grave": [1.8, 2.0], "camp": [2.8, 1.4], "sign": [1.5, 1.0], "hut": [4.0, 1.0], "warning": [1.5, 1.0],
}
## biome -> kind -> weight factor
const BIOME := {
	"fen": {"grave": 2.0, "lamp": 1.6, "menhir": 0.5, "cart": 0.6},
	"oldforest": {"menhir": 2.0, "shrine": 1.5, "cart": 0.5, "hut": 1.5},
	"crag": {"menhir": 1.8, "warning": 2.0, "hut": 0.4, "cart": 0.5},
	"ash": {"warning": 2.5, "camp": 1.8, "lamp": 0.6, "shrine": 0.5},
	"ruin": {"grave": 1.8, "shrine": 1.8},
	"heath": {"cart": 1.4, "hut": 1.4},
	"meadow": {"cart": 1.3, "hut": 1.3, "lamp": 1.2},
	"glade": {"shrine": 1.6, "menhir": 1.5},
}
## biome -> the glow of its lamps and candles: jewel tones at dark values
const GLOW := {
	"fen": Color(0.12, 0.85, 0.55), "oldforest": Color(0.55, 0.25, 0.95), "crag": Color(1.0, 0.35, 0.1), "ash": Color(1.0, 0.3, 0.05),
	"ruin": Color(1.0, 0.72, 0.25), "heath": Color(1.0, 0.62, 0.2), "meadow": Color(1.0, 0.6, 0.18), "glade": Color(0.1, 0.8, 0.85),
}
const AMBER := Color(1.0, 0.58, 0.15)
const CRIMSON := Color(1.0, 0.1, 0.2)
const VIOLET := Color(0.55, 0.3, 1.0)
const CYAN := Color(0.15, 0.8, 1.0)

static var stats := {}                       ## kind -> count (last build)
static var placed: Array[Dictionary] = []    ## {kind, at: Vector3, path} (tests, stills)
static var crumbs := 0
static var lights := 0
static var ms := 0

static var _places: Array = []               ## [name, Vector2, region id] the named places
static var _fires: Array[Vector2] = []        ## the fires' and the camps' slots (RealmLayout.SLOTS): what a lamp, a warning or a dead
static var _camps: Array[Vector2] = []        ## camp stands for (_pick)
static var _samples: Array = []              ## [Vector2, path index] every way sampled, for the breadcrumbs
static var _n := 0
static var _last_kind := {}


static func off() -> bool:
	return "--no-waymarks" in OS.get_cmdline_user_args()


static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	stats = {}
	placed.clear()
	crumbs = 0
	lights = 0
	_places.clear()
	_samples.clear()
	_last_kind.clear()
	_n = 0
	if off():
		return
	if root.get_node_or_null("Waymarks") != null:
		return
	var L: RefCounted = LK.begin(root, "Waymarks", 24117)
	_collect_places()
	_collect_slots()
	var rng := RandomNumberGenerator.new()
	rng.seed = 24118
	var paths: Array = RealmLayout.PATHS
	for pi in paths.size():
		_walk(L, rng, paths[pi] as Dictionary, pi)
	_breadcrumbs(L, rng, root)
	L.finish()
	ms = Time.get_ticks_msec() - t0
	print("WAYMARKS %d waymarks %s, %d breadcrumbs, %d lights, in %d ms" % [placed.size(), stats, crumbs, lights, ms])


# --- the places and the ways ---------------------------------------------------------------------

static func _collect_places() -> void:
	for r: Dictionary in RealmLayout.REGIONS:
		var c: Vector2 = Vector2.INF
		if r.has("c"):
			c = r.c
		elif r.has("rect"):
			var rc: Rect2 = r.rect
			if maxf(rc.size.x, rc.size.y) > 140.0:
				continue
			c = rc.get_center()
		if c == Vector2.INF:
			continue
		_places.append([String(r.name), c, String(r.id)])


static func _collect_slots() -> void:
	_fires.clear()
	_camps.clear()
	for region: String in RealmLayout.SLOTS:
		for sl: Dictionary in RealmLayout.SLOTS[region]:
			match String(sl.get("kind", "")):
				"fire":
					_fires.append(sl.at as Vector2)
				"camp":
					_camps.append(sl.at as Vector2)


static func _near(list: Array[Vector2], c: Vector2, r: float) -> bool:
	for q in list:
		if q.distance_squared_to(c) < r * r:
			return true
	return false


## The way crosses into another region within 45 m of arc length `s` (either way along it): a waystone's place.
static func _border(pts: Array, s: float, total: float) -> bool:
	var a: Vector2 = LK.along(pts, s)[0]
	var here := String(RealmLayout.region_at(a.x, a.y).get("id", ""))
	for ds: float in [-45.0, 45.0]:
		var b: Vector2 = LK.along(pts, clampf(s + ds, 0.0, total))[0]
		if String(RealmLayout.region_at(b.x, b.y).get("id", "")) != here:
			return true
	return false


## "PLACE, south-east, about N paces": the wind a place lies in from `at` and the paces to it (a pace about three quarters of a metre).
static func _bearing(nm: String, place: Vector2, at: Vector3) -> String:
	var d := place - Vector2(at.x, at.z)
	return "%s, %s, about %d paces" % [nm, _wind(d), int(snappedf(maxf(d.length(), 10.0) * 1.3, 10.0))]


static func _wind(d: Vector2) -> String:
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][int(roundf(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0) / 45.0)) % 8]


static func _pulled(c: Vector2) -> bool:
	if not WorldLanes.site_at(c, NEAR_SITE).is_empty():
		return true
	for pl: Array in _places:
		if c.distance_squared_to(pl[1] as Vector2) < NEAR_PLACE * NEAR_PLACE:
			return true
	return false


static func _len(pts: Array) -> float:
	var s := 0.0
	for i in pts.size() - 1:
		s += (pts[i] as Vector2).distance_to(pts[i + 1])
	return s


static func _walk(L: RefCounted, rng: RandomNumberGenerator, path: Dictionary, pi: int) -> void:
	var pts: Array = path.pts
	if pts.size() < 2:
		return
	var total := _len(pts)
	if total < MIN_PATH:
		return
	var hw := float(path.w)
	var since := rng.randf_range(10.0, 60.0)
	var target := rng.randf_range(GAP_MIN, GAP_MAX)
	var count := 0
	var s := 0.0
	while s < total - END_SKIP:
		s += STEP
		var a: Array = LK.along(pts, s)
		var c: Vector2 = a[0]
		if int(s) % 30 == 0:
			_samples.append([c, pi])
		since += STEP
		if s < END_SKIP:
			continue
		if _pulled(c):
			since = 0.0
			continue
		if since < target:
			continue
		if _try(L, rng, pts, hw, s, total, String(path.id), pi, count):
			since = 0.0
			count += 1
			target = rng.randf_range(GAP_MIN, GAP_MAX)


## Find a spot near arc length `s` and put a waymark there. False when nothing fits (the walk tries again 5 m on).
static func _try(L: RefCounted, rng: RandomNumberGenerator, pts: Array, hw: float, s: float, total: float, pid: String, pi: int, count: int) -> bool:
	var side0 := 1.0 if rng.randf() < 0.5 else -1.0
	for da: float in [0.0, 7.0, -7.0, 14.0]:
		var s2 := clampf(s + da, END_SKIP, total - END_SKIP)
		var a: Array = LK.along(pts, s2)
		var c: Vector2 = a[0]
		var t: Vector2 = a[1]
		var nrm := Vector2(-t.y, t.x)
		var biome := RealmLayout.biome_at(c.x, c.y)
		var kind := _pick(rng, biome, count == 0 or _border(pts, s2, total), c, String(_last_kind.get(pid, "")))
		var half: float = float((KINDS[kind] as Array)[0])
		for side: float in [side0, -side0]:
			for ofs: float in [hw + half + 1.6, hw + half + 3.6, hw + half + 6.5]:
				var q := c + nrm * side * ofs
				var at := _fit(L, q, half)
				if at == Vector3.INF:
					continue
				_n += 1
				var id := "waymark_%s_%d" % [kind, _n]
				L.site(id, Rect2(q.x - half, q.y - half, half * 2.0, half * 2.0), at.y)
				_build(L, rng, kind, at, c, t, pts, s2, total, pid, biome)
				stats[kind] = int(stats.get(kind, 0)) + 1
				placed.append({"kind": kind, "at": at, "path": pid})
				_last_kind[pid] = kind
				return true
	return false


## (30 Nov, the world audit's MAP-5: the marks went up by quota, a waystone every third, a warning post anywhere) A kind for a
## reason: a waystone at a way's start and where the way crosses into another place (it names what is ahead, _border); a
## warning post where a camp is near, hardly elsewhere; lamps toward a fire; a dead camp not beside a live fire; graves by the
## fights. The biome's own leaning (BIOME) stays. Only a waystone follows its own kind along a way.
static func _pick(rng: RandomNumberGenerator, biome: String, want_stone: bool, c := Vector2.INF, last := "") -> String:
	if want_stone:
		return "waystone"
	var fac: Dictionary = BIOME.get(biome, {})
	var camp := c != Vector2.INF and _near(_camps, c, 70.0)
	var fire := c != Vector2.INF and _near(_fires, c, 80.0)
	var ctx := {"warning": 3.0 if camp else 0.25, "grave": 1.5 if camp else 1.0, "lamp": 2.0 if fire else 0.6, "camp": 0.4 if fire else 1.0,
		"waystone": 0.3}
	var tot := 0.0
	var w := {}
	for k: String in KINDS:
		var x := float((KINDS[k] as Array)[1]) * float(fac.get(k, 1.0)) * float(ctx.get(k, 1.0))
		if k == last:
			x = 0.0
		w[k] = x
		tot += x
	var r := rng.randf() * tot
	for k: String in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "lamp"


## The ground point at q when a footprint of `half` fits there (inside the bounds, dry, not steep, clear of ways and sites).
static func _fit(L: RefCounted, q: Vector2, half: float) -> Vector3:
	if not RealmLayout.BOUNDS.grow(-14.0).has_point(q):
		return Vector3.INF
	var r := Rect2(q.x - half, q.y - half, half * 2.0, half * 2.0)
	if not LK.clear_of(r, 1.4):
		return Vector3.INF
	var y: float = L.g(q.x, q.y)
	var wl := RealmLayout.water_level_at(q.x, q.y)
	if y < -0.4 or (not is_nan(wl) and y < wl + 0.45):
		return Vector3.INF
	var rg: Vector2 = L.g_range(r.grow(0.6))
	if rg.y - rg.x > 0.9 + half * 0.15:
		return Vector3.INF
	return Vector3(q.x, y, q.y)


# --- the kinds -----------------------------------------------------------------------------------

static func _glb(L: RefCounted, file: String, at: Vector3, yaw: float, s := 1.0, tilt := 0.0, col := true) -> void:
	var pxf := Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled(Vector3.ONE * s), at + Vector3.DOWN * 0.04)
	L.prop(file, pxf, false)
	if col:
		Explore.prop_solid(L.k, file, pxf)


## A roadside stele: ruin_marker.glb holds two on one origin (the whole file shimmered), so one of them is placed.
static func _stele(L: RefCounted, at: Vector3, yaw: float, s: float) -> void:
	var part: String = ["SteleA", "SteleB"][_n % 2]
	var xf := GroundSeat.seat_file(GroundSeat.fast_fn(), "ruin_marker.glb", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at), 1.0)
	xf.origin.y -= 0.09
	var pm := PropModels.new()
	pm.add("ruin_marker.glb", xf, part)
	for mi: MeshInstance3D in pm.commit(L.holder, "Stele_%d" % _n):
		mi.visibility_range_end = 150.0
		mi.visibility_range_end_margin = 15.0
	PropModels.collide(L.k, "ruin_marker.glb", xf, part)


static func _off(at: Vector3, yaw: float, x: float, z: float) -> Vector3:
	return at + Basis(Vector3.UP, yaw) * Vector3(x, 0.0, z)


static func _pt(L: RefCounted, p: Vector3) -> Vector3:
	return Vector3(p.x, L.g(p.x, p.z), p.z)


static func _text(L: RefCounted, at: Vector3, id: String, kind: String, title: String, body: String, mark: Vector3) -> void:
	var reg := String(RealmLayout.region_at(at.x, at.z).get("id", "road"))
	LoreIndex.texts()[id] = {"region": reg, "kind": kind, "title": title, "text": body}
	L.scrap(id, mark, mark + Vector3.UP * 0.2)


static func _build(L: RefCounted, rng: RandomNumberGenerator, kind: String, at: Vector3, road: Vector2, tng: Vector2, pts: Array, _s: float, _total: float, pid: String, biome: String) -> void:
	var yaw := Road.face(Vector2(at.x, at.z), road)
	var id := "wm_%s_%d" % [kind, _n]
	var glow: Color = GLOW.get(biome, AMBER)
	match kind:
		"waystone":
			var fp: Vector3 = L.waystone(at, yaw, 1.55)
			# (30 Nov, MAP-26) each place with the wind it lies in from the stone and the paces to it, not "on" and "behind": the stone
			# is turned to the road, not along it, so "on" was wrong for anyone walking the way against its authored order, and the
			# paces were the way's length left, not the distance to the place named
			var ahead := Signposts.way_end(pid, pts, true)
			var behind := Signposts.way_end(pid, pts, false)
			var body := ""
			if ahead != "":
				body = "%s. " % _bearing(ahead.to_upper(), pts[pts.size() - 1] as Vector2, at)
			if behind != "" and behind != ahead:
				body += "%s. " % _bearing(behind, pts[0] as Vector2, at)
			body += Texts.scratch(rng)
			_text(L, at, id, "waystone", "A waystone", body, fp)
		"shrine":
			var main := rng.randi() % 3
			if main == 0:
				_stele(L, at, yaw + PI, rng.randf_range(1.0, 1.2))
			elif main == 1:
				_glb(L, "market_cross.glb", at, yaw, 0.55)
			else:
				L.saint(at, yaw, rng.randi_range(0, 3), 0.45, 0.8)
			# what lies about it, clear of the market cross's steps (1.1 m to a side)
			var lie: Array = [Vector2(1.55, -1.0), Vector2(-1.6, -0.7), Vector2(1.6, 0.5), Vector2(-1.4, -1.5)] if main == 1 \
				else [Vector2(0.9, -0.7), Vector2(-1.0, -0.5), Vector2(0.8, 0.3), Vector2(-0.9, -1.0)]
			L.scatter("lore_flag_a.glb" if rng.randf() < 0.5 else "lore_flag2_a.glb", Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.3, 0.3)), _pt(L, _off(at, yaw, lie[0].x, lie[0].y))))
			L.scatter("lore_flag_b.glb", Transform3D(Basis(Vector3.UP, yaw + 0.7), _pt(L, _off(at, yaw, lie[1].x, lie[1].y))))
			L.cairn(L.p, _pt(L, _off(at, yaw, lie[2].x, lie[2].y)), 0.45)
			_glb(L, "sack_open.glb", _pt(L, _off(at, yaw, lie[3].x, lie[3].y)), rng.randf() * TAU, 0.8, 0.0, false)
			_light(L, id, at + Vector3(0, 0.9, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, -0.7), AMBER, 0.9, 5.5, Reg.Kind.FIRE, 0.6, true)
			_text(L, at, id, "rune", "A roadside shrine", Texts.shrine(rng), _off(at, yaw, 0, -0.9) + Vector3.UP * 0.7)
		"lamp":
			var lit := rng.randf() < 0.6
			var gp: Vector3 = L.lamp_post(at, yaw, lit)
			if lit:
				_light(L, id, gp, glow, 0.8, 6.0, Reg.Kind.FIRE, 0.55, true)
		"cart":
			var along := atan2(tng.x, tng.y) + rng.randf_range(-0.5, 0.5)
			L.cart(at, along, true, ["", "hay", "sacks"][rng.randi() % 3])
			var spill := ["sack.glb", "sack_open.glb", "crate.glb", "crate_broken.glb", "barrel.glb", "barrel_tipped.glb"]
			for i in rng.randi_range(3, 5):
				var q := _pt(L, at + Vector3(rng.randf_range(-2.4, 2.4), 0, rng.randf_range(-2.4, 2.4)))
				if Vector2(q.x - at.x, q.z - at.z).length() < 1.5:
					continue
				_glb(L, spill[rng.randi() % spill.size()], q, rng.randf() * TAU, 1.0, 0.0, true)
		"menhir":
			var h := rng.randf_range(2.2, 2.9)
			var fp2: Vector3 = L.rune_stone(at, yaw, h)
			_glb(L, "sig_fungus_ring.glb", at, rng.randf() * TAU, 1.0, 0.0, false)
			for i in rng.randi_range(1, 2):
				L.rune_stone(_pt(L, _off(at, yaw, rng.randf_range(-2.0, 2.0), rng.randf_range(1.0, 2.0))), rng.randf() * TAU, rng.randf_range(0.8, 1.2))
			var tone := CYAN if biome in ["fen", "glade"] else VIOLET
			_light(L, id, at + Vector3(0, 1.2, 0), tone, 0.7, 5.0, Reg.Kind.MYSTERY, 0.7, true)
			_text(L, at, id, "rune", "A standing stone", Texts.menhir(rng), fp2)
		"grave":
			var nm: Array = Texts.grave(rng)
			var hp: Vector3 = L.headstone(at, yaw, rng.randi() % 5, rng.randf_range(0.8, 1.1), Vector2(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.08, 0.08)), "lore_tstone", true)
			L.cairn(L.p, _pt(L, _off(at, yaw, 0.0, 1.0)), 0.5)
			L.scatter("lore_flag_a.glb", Transform3D(Basis(Vector3.UP, yaw + 0.4), _pt(L, _off(at, yaw, 0.7, -0.5))))
			_text(L, at, id, "grave", String(nm[0]), String(nm[1]), hp)
			if rng.randf() < 0.4:
				_light(L, id, at + Vector3(0, 0.35, 0) + Basis(Vector3.UP, yaw) * Vector3(0.0, 0, -0.5), AMBER, 0.45, 3.2, Reg.Kind.FIRE, 0.35, true)
		"camp":
			L.rubble(L.p, at, 0.75, 7, "lore_tstone", false)
			_glb(L, "camp_log.glb", _pt(L, _off(at, yaw, rng.randf_range(-0.3, 0.3), -1.4)), yaw + rng.randf_range(-0.3, 0.3), 1.0, 0.0, true)
			_glb(L, "camp_log.glb", _pt(L, _off(at, yaw, 1.5, 0.2)), yaw + PI * 0.5, 1.0, 0.0, true)
			_glb(L, "camp_bedroll.glb", _pt(L, _off(at, yaw, -0.6, 1.9)), yaw + 1.2, 1.0, 0.0, false)
			_glb(L, "sack_open.glb", _pt(L, _off(at, yaw, 0.6, 1.8)), rng.randf() * TAU, 1.0, 0.0, false)
			_glb(L, "firewood.glb", _pt(L, _off(at, yaw, -1.8, 0.6)), rng.randf() * TAU, 1.0, 0.0, true)
			if rng.randf() < 0.35:
				_light(L, id, at + Vector3(0, 0.15, 0), CRIMSON.lerp(Color(1.0, 0.4, 0.05), 0.5), 0.35, 2.6, Reg.Kind.FIRE, 0.25, false)
		"sign":
			_glb(L, "fingerpost.glb", at, yaw, 1.0, rng.randf_range(0.28, 0.4), true)
			# the arm lies flat on the turf (stood on its edge it was buried)
			var flat := Basis(Vector3.UP, yaw + rng.randf_range(-0.8, 0.8)) * Basis(Vector3.RIGHT, PI * 0.5)
			L.prop("fingerpost_arm.glb", Transform3D(flat, _pt(L, _off(at, yaw, 0.9, -0.8))), false, -0.07)
			var end := Signposts.way_end(pid, pts, true)
			var where := ("%s, to the %s" % [end, _wind((pts[pts.size() - 1] as Vector2) - Vector2(at.x, at.z))]) if end != "" else "the next place"
			_text(L, at, id, "notice", "A broken signpost", Texts.sign(rng, where), at + Vector3.UP * 0.9)
		"hut":
			var w := rng.randf_range(4.0, 5.0)
			var d := rng.randf_range(3.2, 4.0)
			var b := Basis(Vector3.UP, yaw)
			var c0 := _pt(L, at + b * Vector3(-w * 0.5, 0, -d * 0.5))
			var c1 := _pt(L, at + b * Vector3(w * 0.5, 0, -d * 0.5))
			var c2 := _pt(L, at + b * Vector3(w * 0.5, 0, d * 0.5))
			var c3 := _pt(L, at + b * Vector3(-w * 0.5, 0, d * 0.5))
			var hh := rng.randf_range(1.4, 1.9)
			L.drystone(c3, c2, hh, 0.45)
			L.drystone(c3, c0, hh, 0.55)
			L.drystone(c2, c1, hh, 0.5)
			L.drystone(c0, _pt(L, at + b * Vector3(-w * 0.15, 0, -d * 0.5)), hh * 0.7, 0.8)     # the front wall, half gone: the door
			L.rubble(L.p, at, 1.4, 6, "lore_tstone", false)
			_glb(L, "barrel_tipped.glb", _pt(L, at + b * Vector3(1.0, 0, 0.8)), rng.randf() * TAU, 1.0, 0.0, true)
			if rng.randf() < 0.5:
				L.bench(_pt(L, at + b * Vector3(-1.0, 0, 1.2)), yaw)
		"warning":
			_glb(L, "sig_lantern_pole.glb", at, yaw, 1.0, 0.0, true)
			_glb(L, "fingerpost.glb", _pt(L, _off(at, yaw, 1.3, 0.2)), yaw + 2.6, 0.9, rng.randf_range(0.25, 0.4), true)
			_light(L, id, at + Vector3(0, 2.2, 0), CRIMSON, 0.9, 5.5, Reg.Kind.FIRE, 0.6, true)
			_text(L, at, id, "notice", "A warning post", Texts.warning(rng), at + Vector3.UP * 1.0)


## A small coloured light and its night row. `signal_row`: a NightRegistry row read from afar (group night_signal).
static func _light(L: RefCounted, id: String, p: Vector3, col: Color, e: float, r: float, rk: int, gain: float, signal_row: bool) -> void:
	if lights >= LIGHT_CAP:
		return
	lights += 1
	var l := OmniLight3D.new()
	l.name = "Light_" + id
	l.light_color = col
	l.omni_range = r
	l.light_energy = e
	l.shadow_enabled = false
	l.set_meta(&"light_class", "fill")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.0})
	(L.holder as Node3D).add_child(l)
	l.global_position = p
	LightPolicy.apply_fade(l)
	LightPolicy.apply_illumination(l)
	l.shadow_enabled = false
	Interiors.Flicker.auto(l)
	if signal_row:
		var n := Node3D.new()
		n.name = "Signal_" + id
		n.set_meta("sig_kind", rk)
		n.set_meta("sig_gain", gain)
		(L.holder as Node3D).add_child(n)
		n.global_position = p
		n.add_to_group(&"night_signal")


# --- breadcrumbs ---------------------------------------------------------------------------------

## A line of small cairns from the nearest way to each hidden place (hermit's places, caves, cut stairs), closer together as
## it goes, the first a tablet that says where it leads and the last one glowing.
static func _breadcrumbs(L: RefCounted, rng: RandomNumberGenerator, root: Node) -> void:
	if root.get_tree() == null:
		return
	for h: Node in root.get_tree().get_nodes_in_group(&"world_poi"):
		var poi := String(h.get_meta("poi", ""))
		if not (poi.begins_with("hermit_cache_") or poi.begins_with("cave_") or poi.begins_with("climb_stair_") or poi.begins_with("explore_")):
			continue
		var f3: Vector3 = (h as Node3D).global_position
		var cm: Variant = h.get_meta("centre") if h.has_meta("centre") else null
		if cm is Vector3 and (cm as Vector3).length_squared() > 0.01:
			f3 = cm
		var f := Vector2(f3.x, f3.z)
		var best := Vector2.INF
		var bd := INF
		for sm: Array in _samples:
			var d := f.distance_to(sm[0] as Vector2)
			if d < bd:
				bd = d
				best = sm[0]
		if bd < 48.0 or bd > 330.0 or best == Vector2.INF:
			continue
		_crumb_line(L, rng, best, f, poi, String(h.get_meta("title", "a hidden place")))


static func _crumb_line(L: RefCounted, rng: RandomNumberGenerator, from: Vector2, to: Vector2, poi: String, title: String) -> void:
	var dist := from.distance_to(to)
	var n := clampi(int(dist / 24.0), 3, 9)
	var dir := (to - from) / dist
	var nrm := Vector2(-dir.y, dir.x)
	var wob := rng.randf_range(0.0, TAU)
	var last := Vector3.INF
	var first := true
	for i in range(0, n + 1):
		var t := pow(float(i) / float(n + 1), 0.85)
		var along := t * (dist - 12.0)
		var base := from + dir * (6.0 + along) + nrm * sin(wob + float(i) * 1.3) * 3.0
		var at := Vector3.INF
		for j: Array in [[0.0, 0.0], [2.5, 0.0], [-2.5, 0.0], [0.0, 4.0], [0.0, -4.0], [5.0, 3.0], [-5.0, -3.0]]:
			var q: Vector2 = base + nrm * float(j[0]) + dir * float(j[1])
			at = _fit(L, q, 0.8)
			if at != Vector3.INF:
				break
		if at == Vector3.INF:
			continue
		_n += 1
		var id := "waymark_crumb_%d" % _n
		L.site(id, Rect2(at.x - 0.8, at.z - 0.8, 1.6, 1.6), at.y)
		var yaw := atan2(-dir.x, -dir.y)
		if first:
			first = false
			var tp: Vector3 = L.gv(at.x, at.z)
			L.scatter("lore_tablet_leaning.glb", Transform3D(Basis(Vector3.UP, yaw), tp))
			LK.col_box(L.k, tp + Vector3.UP * 0.4, Vector3(0.8, 0.8, 0.3), Basis(Vector3.UP, yaw))
			_text(L, at, "wm_crumb_%d" % _n, "tablet", "Three stones, laid as an arrow", Texts.crumb(rng, title), tp + Vector3.UP * 0.5)
		else:
			var hc := rng.randf_range(0.45, 0.8)
			L.cairn(L.p, at, hc)
			LK.col_box(L.k, at + Vector3.UP * hc * 0.5, Vector3(0.7, hc, 0.7), Basis.IDENTITY)
			if i % 2 == 0:
				L.scatter("lore_flag_b.glb" if i % 4 == 0 else "lore_flag_a.glb", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _pt(L, at + Vector3(0.7, 0, 0.3))))
		crumbs += 1
		last = at
	if last != Vector3.INF:
		_light(L, "crumb_" + poi, last + Vector3(0, 0.7, 0), CYAN.lerp(VIOLET, 0.4), 0.6, 4.0, Reg.Kind.MYSTERY, 0.5, true)
