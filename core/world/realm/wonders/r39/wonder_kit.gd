extends RefCounted
## The shared hand of the world-pass landmarks (the world-pass landmarks doc). Every big set piece of the world pass (the
## Sleeper, the Hollow King, the Salt Ship, the Wardens' Line, the Chain Span, the Titan Gates, the Hermit Caches)
## builds through one of these: an OssKit (one mesh per material, collision from the same faces, occluders) plus the
## things a landmark needs that the kit does not give: a free-ground finder, tubes and beams at any angle, fire (a
## flame card, a halo and one small unshadowed light with a distance fade), lit window glass, a chest and the
## discovery banner. Everything is built once, at Realm build time (the wonders stage runs before the terrain stamp,
## the flora, the dress and the nav bake, so the flora keeps off every site reserved here, the ground settles to the
## floors and the nav meshes include them). Nothing runs per frame. No class_name: load by path.
##   const WK := preload(wonder_kit.gd, in core/world/realm/wonders/ and its world-pass folder)

const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
const Props := preload("res://core/world/realm/site_props.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const MeshMerge := preload("res://core/util/mesh_merge.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")

const FIRE_COL := Color(1.0, 0.6, 0.28)
## A kit key whose blocks are drawn in the modelled masonry's own hewn stone (hewn_tri()): kit blocks that stand beside a model (a
## tower's plinth and outer flight) read as the model's courses, not as the abbey ashlar of the kit's other keys.
const HEWN := "hewn_big"
const HEWN_TILE := 1.9                 ## metres a tile of the hewn grain (tools/blender/masonry_lib.py UV_TILE, rift_lib's "hewn")
const TILE_COLOSSAL := 3.8             ## the colossal tier's tile: twice a house's courses (the Sleeper, a titan's work)
## The one riser of the kit's VISIBLE stairs (30 Nov, the assets audit: the landmarks' risers ran 0.097-0.40 m, knee height at 0.36
## on a 1.8 m wanderer; a stair reads as a stair and the camera rides it steady at about 0.22). Collision is a smooth ramp either way,
## so the flights the models draw (their colliders only, visual off) keep the models' own step counts.
const RISER := 0.22

var kit := OssKit.new()
var host: Node3D
var rng := RandomNumberGenerator.new()
var lights := 0
var fires := 0
var chests := 0
var _fire_mesh: QuadMesh
var _fl: Array[Transform3D] = []        ## flame cards of this kit (one MultiMesh at commit: a fire costs no node and no draw of its own)
var _hl := {}                           ## halo size (x10) -> Array[Transform3D]
var _lrec: Array = []                   ## recorded lights [pos, colour, energy, range, attenuation, fade begin, fade length]: made at commit
var _crec: Array = []                   ## recorded chests [id, tier, at, yaw, loot]
var _wrec: Array = []                   ## recorded water planes [centre, yaw, size, visibility]
var _prec: Array = []                   ## modelled props [glb file under art/models/props, Transform3D, seated on the ground?]: one MultiMesh per part at commit
var _far_parts: Array = []              ## the models' own far silhouettes [Mesh, host-local Transform3D] (model()), for far() / commit()
static var _prop_box := {}              ## glb file -> its parts' merged AABB
var _key := ""                          ## the GenCache key of this kit's geometry (cached())
var _loaded := false
static var light_used := 0              ## every surface light the wonders add counts here (0 again with each Realm build)
## The surface lights' budget is by place: a light is left out (its glow card and glass stay) only where LIGHT_NEAR of them already
## stand within LIGHT_R. Each fades out by 52-94 m, so what a view pays for is how many stand together, never how many there are. (It
## was 72 for the whole Realm in build order: the seven landmarks spent them, and every hermit's fire, wayside lamp and dock lantern
## built after them burned over black ground.)
const LIGHT_NEAR := 15
const LIGHT_R := 40.0
static var _light_at: Array[Vector2] = []
## (map audit, 18 Nov: the surface landmarks spent all 72 before the deep halls and caves were built, so all nine
## underground complexes had NO light -- lit only by the night's blue ambient through the volumetric fog, flat blue murk with
## flame cards. A light 3 m+ under the ground lights no one on the surface (it never reaches up through the hill and fades by
## 26-52 m), so the underground keeps a budget of its own; zz/lamps_test's 14-in-40-m still holds room by room)
static var under_used := 0
const UNDER_CAP := 110


func setup(root: Node, nm: String, seed_n: int) -> void:
	rng.seed = seed_n
	kit.keep_lanes = false
	kit.candle_lights = false
	kit.debris_max = 0
	kit.relief = false                    # ashlar relief and wall-foot debris cost build time (GDScript boxes): off unless a builder asks
	host = Node3D.new()
	host.name = nm
	host.set_meta("wonder", nm)
	root.add_child(host)


# --- ground and free ground -----------------------------------------------------------------------------

## An interior's volume for the reverb room and its own sound bed (core/audio/acoustic_zones.gd): the box round the given
## world points, turned with the room when its four corners are given as (x0, z0), (x1, z0), (x0, z1), (x1, z1) (a level box round a
## turned tower reached 2.8 m out over the grass). `room` is hall / cave / crypt; `label` is one of the beds (hall, cave, crypt, tower, hollow, heart-hall, ship's hold, nave).
## Runtime registration, outside the kit cache (the cache holds geometry only). `door`: the room is entered through a door, so
## crossing in creaks and crossing out thuds (cue_router.gd; 30 Nov, WX-15: only the Wardens' towers have one, the plank door
## standing open in each west wall; caves, halls under hills, the ship's hold and the deep halls are open mouths).
static func acoustic(pts: Array[Vector3], room: String, label: String, door := false) -> void:
	AcousticZones.around(pts, room, label, door)


## Realm-wide candidate points: a jittered grid over the playable ground (`margin` in from the edge), shuffled by `seed_n`, so a family
## that needs N places takes the first N that pass and the whole map is in reach (no anchors on the ways, no fixed offsets).
static func grid(seed_n: int, step: float, margin: float) -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var bd := RealmLayout.BOUNDS.grow(-margin)
	var out: Array[Vector2] = []
	var z := bd.position.y
	while z < bd.end.y:
		var x := bd.position.x
		while x < bd.end.x:
			var q := Vector2(x + rng.randf_range(-0.4, 0.4) * step, z + rng.randf_range(-0.4, 0.4) * step)
			if not RealmLayout.OLD_BOUNDS.grow(12.0).has_point(q):        # the old valley is designed ground: this round's scatter stays in the Far Reaches
				out.append(q)
			x += step
		z += step
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp := out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## The unit vector from `c` to the nearest point of any way (RealmLayout.PATHS) within `reach` metres, or Vector2.ZERO when none
## is that near: the side a tower's door or stair turns to.
static func way_dir(c: Vector2, reach := 160.0) -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	for sg: Array in RealmLayout.path_segs_near(Rect2(c - Vector2(reach, reach), Vector2(reach, reach) * 2.0), 0.0):
		var a: Vector2 = sg[0]
		var ab: Vector2 = (sg[1] as Vector2) - a
		var t := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var q := a + ab * t
		var d := q.distance_squared_to(c)
		if d < best_d and d > 0.0001:
			best_d = d
			best = (q - c).normalized()
	return best


## Count one rejection reason in `t`; `rejected` turns the tally into the summary every family prints ("site 12, slope 4, ...").
static func rej(t: Dictionary, why: String) -> bool:
	t[why] = int(t.get(why, 0)) + 1
	return false


static func rejected(t: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in t:
		parts.append("%s %d" % [k, int(t[k])])
	return ", ".join(parts) if not parts.is_empty() else "none"


static func h(x: float, z: float) -> float:
	return Land.height_at(x, z)


static func wet(x: float, z: float) -> bool:
	return Land.height_at(x, z) < Land.water_y_at(x, z) + 0.45


## Lowest and highest ground under a centred, yawed rectangle (`half` = half extents), sampled every ~5 m; INF when a
## sample is wet or outside the Realm.
static func span(c: Vector2, half: Vector2, yaw: float) -> Vector2:
	var lo := INF
	var hi := -INF
	var ex := Vector2(cos(yaw), sin(yaw))
	var ez := Vector2(-sin(yaw), cos(yaw))
	var nx := maxi(1, int(ceilf(half.x / 2.5)))
	var nz := maxi(1, int(ceilf(half.y / 2.5)))
	for i in range(-nx, nx + 1):
		for j in range(-nz, nz + 1):
			var p := c + ex * (half.x * float(i) / float(nx)) + ez * (half.y * float(j) / float(nz))
			if not RealmLayout.BOUNDS.grow(-14.0).has_point(p) or wet(p.x, p.y):
				return Vector2(INF, INF)
			var y := h(p.x, p.y)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return Vector2(lo, hi)


## The four towns' keep-outs as (x, z, radius): Reedholm, Fallowmere and Lastlight (ReachTownsPlan.TOWNS' middles, their ground's
## reach plus 12-14 m of yards and approaches) and Hearthward. One table (30 Nov, the assets audit: the same four circles were typed
## out three times in this file); ground_marks.gd keeps tighter circles of its own on purpose (its ruts run up to the gates).
const TOWNS := [Vector3(-469.0, 415.5, 42.0), Vector3(-233.0, 429.5, 46.0), Vector3(483.75, 64.75, 54.0), Vector3(6.0, 38.0, 50.0)]
## Saltmarket's and Weirford's yards with their walk lanes (x, z, radius): wider than the regions' own discs (RealmLayout.REGIONS:
## Saltmarket (321, 124.5) r 27, Weirford (-303, 86.5) r 39), centred on the yards. Read by wardens_line.gd too.
const SALTMARKET_YARD := Vector3(324.0, 129.5, 55.0)
const WEIRFORD_YARD := Vector3(-294.0, 90.5, 45.0)


## Inside (or within `pad` of) one of the four towns' circles (Reedholm, Fallowmere, Lastlight, Hearthward)?
static func in_town(c: Vector2, pad := 6.0) -> bool:
	for t: Vector3 in TOWNS:
		if Vector2(t.x, t.y).distance_to(c) < t.z + pad:
			return true
	return false


static var _sidx := {}                  ## 32 m cell -> the registered sites touching it (built once per change of the site list)
static var _sidx_n := -1
static var _sidx_rev := -1


static func _reindex() -> void:
	_sidx.clear()
	for st: Dictionary in WorldLanes.sites:
		var r: Rect2 = st.rect
		for cx in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
			for cz in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
				var key := Vector2i(cx, cz)
				if not _sidx.has(key):
					_sidx[key] = []
				(_sidx[key] as Array).append(st)
	_sidx_n = WorldLanes.sites.size()
	_sidx_rev = WorldLanes.rev


static var _pidx := {}                  ## 32 m cell -> [centre, radius] of the places other builders will make later (slots, rares, elite haunts)


## The existing world's reserved places that no site is registered for yet: the layout's slots (camps, fires, places of interest),
## the rares' spots and the elites' haunts. `site_hit` treats them as taken, so no family of this round lands on one.
static var _walk: Array[Vector2] = []     ## the villagers' stops and the points along their ways


## Is `p` within `r` of a villager's stop or way (the yards keep clear of them)?
static func near_walk(p: Vector2, r: float) -> bool:
	for q: Vector2 in _walk:
		if q.distance_squared_to(p) < r * r:
			return true
	return false


static var _prot_fp := ""
## The hostile camps' table, by path (no preload cycle through the spawner): EnemySpawner.REALM_CAMPS holds the valley's own packs and
## ends with the Far Reaches' (realm_camps_reaches.gd). The explore camps are planted later, round what the wonders built. A camp table
## of its own must be added to it: zz/camp_tables_test asks that every realm_camps*.gd constant camp is in here. (Never found with
## DirAccess: a packed build lists its scripts as .gdc / .gd.remap.)
const CAMP_TABLE := "res://core/enemy/enemy_spawner.gd"


## Where the hostile packs stand (xz).
static func camps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c: Dictionary in ((load(CAMP_TABLE) as GDScript).get_script_constant_map().REALM_CAMPS as Array):
		var at: Vector3 = c.at
		out.append(Vector2(at.x, at.z))
	return out


## The reserved places as one digest, for the placement caches (wonder_plan.gd): the keep-outs and the villagers' ways decide where a family may stand.
static func protect_fp() -> String:
	if _prot_fp == "":
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(var_to_bytes([_pidx, _walk]))
		_prot_fp = ctx.finish().hex_encode()
	return _prot_fp


static func protect() -> void:
	_prot_fp = ""
	_pidx.clear()
	_walk.clear()
	for rid: String in RealmLayout.SLOTS:
		for sl: Dictionary in (RealmLayout.SLOTS[rid] as Array):
			_prot(sl.at as Vector2, 18.0)
	var rares: Variant = (load("res://core/enemy/rares.gd") as GDScript).get_script_constant_map().get("RARES", {})
	if rares is Dictionary:
		for id: String in (rares as Dictionary):
			for sp: Vector2 in (((rares as Dictionary)[id] as Dictionary).get("spots", []) as Array):
				_prot(sp, 22.0)
	for reg: Dictionary in RealmLayout.REGIONS:             # grounds whose rows and avenues are planted to the land as it is (terraces would hang them in the air)
		if String(reg.id) in ["orchard", "necropolis", "ossuary", "bellfall"] and reg.has("rect"):
			var rr: Rect2 = reg.rect
			_prot(rr.get_center(), rr.size.length() * 0.5)
	for tw: Vector3 in TOWNS:
		_prot(Vector2(tw.x, tw.y), tw.z)          # the four towns whole (their walk graphs, graves and yards are not all in the site list)
	for cat: Vector2 in camps():
		_prot(cat, 24.0)
	var vt: Dictionary = (load("res://core/life/village/village_reach_towns.gd") as GDScript).get_script_constant_map()
	if vt.get("NODES") is Dictionary and vt.get("EDGES") is Array:               # the villagers' stops and the ways between them
		var nodes: Dictionary = vt.get("NODES")
		for nk: String in nodes:
			if nodes[nk] is Vector2:
				_prot(nodes[nk] as Vector2, 7.0)
				_walk.append(nodes[nk] as Vector2)
		for eg: Variant in (vt.get("EDGES") as Array):
			var ea: Variant = nodes.get((eg as Array)[0])
			var eb: Variant = nodes.get((eg as Array)[1])
			if ea is Vector2 and eb is Vector2:
				for st in range(1, 6):
					_prot((ea as Vector2).lerp(eb as Vector2, float(st) / 6.0), 5.0)
					_walk.append((ea as Vector2).lerp(eb as Vector2, float(st) / 6.0))
	# Hearthward's and Weirford's own walks (their casts' nodes() / edges()) for near_walk only (30 Nov): the yards stood across
	# forge_front and the Reeds' lane. Not _prot: the families' keep-outs round the two are as they were.
	for cf: String in ["res://core/life/village/village_cast.gd", "res://core/life/village/village_cast_west_marches.gd"]:
		var cast: Variant = load(cf)
		var hn: Dictionary = cast.nodes()
		for hk: String in hn:
			_walk.append(hn[hk] as Vector2)
		for he: Array in cast.edges():
			if hn.has(he[0]) and hn.has(he[1]):
				for st in range(1, 6):
					_walk.append((hn[he[0]] as Vector2).lerp(hn[he[1]] as Vector2, float(st) / 6.0))
	_prot(Vector2(SALTMARKET_YARD.x, SALTMARKET_YARD.y), SALTMARKET_YARD.z)         # Saltmarket's yard and its walk lanes
	_prot(Vector2(WEIRFORD_YARD.x, WEIRFORD_YARD.y), WEIRFORD_YARD.z)              # Weirford
	for xs: Vector2 in [Vector2(108.0, 289.5), Vector2(-108.0, 61.5), Vector2(117.0, -79.5)]:     # world-event grounds (a surge needs open ground round them)
		_prot(xs, 20.0)
	var evx: Variant = (load("res://core/world/realm/realm_pois_doubled_realm.gd") as GDScript).get_script_constant_map().get("EXTRA", {})
	if evx is Dictionary:
		for eid: String in (evx as Dictionary):
			var ev: Array = (evx as Dictionary)[eid]
			if ev[0] is Vector2:
				_prot(ev[0] as Vector2, 20.0)
	var elites: Variant = (load("res://core/life/encounters/elites.gd") as GDScript).get_script_constant_map().get("ELITES", {})
	if elites is Dictionary:
		for id: String in (elites as Dictionary):
			for hp: Vector2 in (((elites as Dictionary)[id] as Dictionary).get("haunt", []) as Array):
				_prot(hp, 28.0)


## Keep the families built after this one off `r` metres round `p` (site_hit counts it) without a WorldLanes site: a site would also
## clear the grass round it.
static func claim(p: Vector2, r: float) -> void:
	_prot(p, r)
	_prot_fp = ""


static func _prot(p: Vector2, r: float) -> void:
	for cx in range(floori((p.x - r) / 32.0), floori((p.x + r) / 32.0) + 1):
		for cz in range(floori((p.y - r) / 32.0), floori((p.y + r) / 32.0) + 1):
			var key := Vector2i(cx, cz)
			if not _pidx.has(key):
				_pidx[key] = []
			(_pidx[key] as Array).append([p, r])


## Does any registered site touch `box` (grown by `margin`)? Looks only at the sites near it (the index), not at every site.
static func site_hit(box: Rect2, margin: float, prot := true) -> bool:
	var mid := box.get_center()
	if absf(absf(mid.x) - 240.0) < 60.0 and mid.y < 360.0 and RealmMarch.barrier_dist(mid) < maxf(box.size.x, box.size.y) * 0.5 + margin + 2.5:
		return true                                   # (the March Wall and its spurs are lanes, not sites)
	if _sidx_n != WorldLanes.sites.size() or _sidx_rev != WorldLanes.rev:
		_reindex()
	var g := box.grow(margin)
	for cx in range(floori(g.position.x / 32.0), floori(g.end.x / 32.0) + 1):
		for cz in range(floori(g.position.y / 32.0), floori(g.end.y / 32.0) + 1):
			var list: Variant = _sidx.get(Vector2i(cx, cz))
			if list == null:
				continue
			for st: Dictionary in (list as Array):
				if WorldLanes.site_hits_rect(st, box, margin):
					return true
	if not prot:
		return false
	for cx in range(floori(g.position.x / 32.0), floori(g.end.x / 32.0) + 1):
		for cz in range(floori(g.position.y / 32.0), floori(g.end.y / 32.0) + 1):
			var plist: Variant = _pidx.get(Vector2i(cx, cz))
			if plist == null:
				continue
			for e: Array in (plist as Array):
				var pc: Vector2 = e[0]
				var pr: float = e[1]
				if g.intersects(Rect2(pc - Vector2(pr, pr), Vector2(pr, pr) * 2.0)):
					return true
	return false


## The hero landmarks' placement (the first-merge behaviour): the first of the candidates (and yaws) that is dry, flat enough and off the ways and
## the registered sites, else the least bad; `ignore_sites` evaluates a fixed spot's yaws on relief, water and ways alone. Never searches; the reserved
## places of `protect()` do not count (the small things move for the heroes, not the other way round).
## Returns {pos, yaw, lo, hi, bad, site}: a site hit is scored in `bad`; `site` stays false for the callers that still read it
## (caves.gd rejects on it, and turning it true would move every cave already placed; the search returned it false since the merge).
static func place_first(cands: Array, half: Vector2, yaws: Array, rel := 6.0, ignore_sites := false) -> Dictionary:
	var best := {}
	var best_s := INF
	for cv: Variant in cands:
		var c: Vector2 = cv
		for yv: Variant in yaws:
			var yaw := float(yv)
			var ex := Vector2(cos(yaw), sin(yaw))
			var ez := Vector2(-sin(yaw), cos(yaw))
			var lo := INF
			var hi := -INF
			var wetn := 0
			var pathn := 0
			for i in range(-2, 3):
				for j in range(-2, 3):
					var p := c + ex * (half.x * float(i) / 2.0) + ez * (half.y * float(j) / 2.0)
					var y := h(p.x, p.y)
					lo = minf(lo, y)
					hi = maxf(hi, y)
					if wet(p.x, p.y) or not RealmLayout.BOUNDS.grow(-8.0).has_point(p):
						wetn += 1
					if RealmLayout.path_dist(p) < 4.0:
						pathn += 1
			var r := maxf(half.x, half.y)
			var sitebad := 1 if (not ignore_sites and site_hit(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), 2.0, false)) else 0
			var bad := wetn * 4 + pathn * 3 + sitebad * 6 + (1 if hi - lo > rel else 0)
			var sc := float(bad) * 100.0 + (hi - lo)
			if sc < best_s:
				best_s = sc
				best = {"pos": c, "yaw": yaw, "lo": lo, "hi": hi, "bad": bad, "site": false}
			if bad == 0 and not ignore_sites:
				return best
	return best


## Reserve a yawed rectangle: the flora, the wayside and everything planned later keep off it; the ground is not cut.
static func reserve(nm: String, c: Vector2, half: Vector2, yaw: float, lo: float, hi: float, pad := 3.0) -> void:
	var ex := Vector2(absf(cos(yaw)), absf(sin(yaw)))
	var ext := Vector2(half.x * ex.x + half.y * ex.y, half.x * ex.y + half.y * ex.x) + Vector2(pad, pad)
	WorldLanes.register_site(nm, Rect2(c - ext, ext * 2.0), lo, hi + 40.0)


## The id of the region whose ground holds `p` ("" if none): the discovery banner names it.
static func region_at(p: Vector2) -> String:
	var best := ""
	for reg: Dictionary in RealmLayout.REGIONS:
		if reg.has("rect") and (reg.rect as Rect2).has_point(p):
			best = String(reg.id)
		elif reg.has("c") and not reg.has("rect") and (reg.c as Vector2).distance_to(p) < float(reg.r):
			best = String(reg.id)
	return best


## The discovery banner and the world-event hook: the host becomes a `world_poi`.
func poi(id: String, title: String, line: String, region: String) -> void:
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", id)
	host.set_meta("title", title)
	host.set_meta("line", line)
	host.set_meta("region", region)


# --- geometry -------------------------------------------------------------------------------------------

static func frame(dir: Vector3) -> Basis:
	var z := dir.normalized()
	var up := Vector3.UP if absf(z.y) < 0.97 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x).normalized(), z)


## A beam from a to b, `w` wide (across), `t` thick (up), as a box.
func beam(key: String, a: Vector3, b: Vector3, w: float, t: float, solid := true, shade := 1.0) -> void:
	kit.box(key, (a + b) * 0.5, Vector3(w, t, a.distance_to(b)), frame(b - a), solid, shade)


## A prism from a to b (`sides` flat faces, radius r0 at a to r1 at b), flat-shaded: chunky bark, shafts, masts, hull
## spars. `gap` = [from, to] angles (radians, round the axis) left open (a doorway); `cap` closes the ends.
func tube(key: String, a: Vector3, b: Vector3, r0: float, r1: float, sides := 10, solid := true, shade := 1.0, gap := Vector2(1.0, -1.0), cap := false, twist := 0.0, inward := false) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.97 else Vector3.RIGHT).normalized()
	var v := ax.cross(u).normalized()
	for k in sides:
		var a0 := TAU * float(k) / float(sides) + twist
		var a1 := TAU * float(k + 1) / float(sides) + twist
		var am := (a0 + a1) * 0.5
		if gap.x < gap.y and fposmod(am - gap.x, TAU) < gap.y - gap.x:
			continue
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var out := u * cos(am) + v * sin(am)
		kit.quad(key, a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, -out if inward else out, solid, shade)
	if cap:
		for end: int in 2:
			var c := a if end == 0 else b
			var r := r0 if end == 0 else r1
			var ring: Array = []
			for k in sides:
				var ang := TAU * float(k) / float(sides) + twist
				ring.append(c + (u * cos(ang) + v * sin(ang)) * r)
			fan(key, c, ring, -ax if end == 0 else ax, solid, shade)


## A convex polygon from its centre: `ring` (an even number of points round it) in quads of centre + 3 neighbours.
func fan(key: String, c: Vector3, ring: Array, n: Vector3, solid := true, shade := 1.0) -> void:
	var cnt := ring.size()
	for i in range(0, cnt, 2):
		kit.quad(key, c, ring[i] as Vector3, ring[(i + 1) % cnt] as Vector3, ring[(i + 2) % cnt] as Vector3, n, solid, shade)


## A flat disc (a floor, a cap) facing up or down.
func disc(key: String, c: Vector3, r: float, sides := 12, up := true, solid := true, shade := 1.0) -> void:
	var ring: Array = []
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		ring.append(c + Vector3(cos(a0), 0.0, sin(a0)) * r)
	fan(key, c, ring, Vector3.UP if up else Vector3.DOWN, solid, shade)


## A footing: a block from the ground under (x, z) (sunk 0.8 m) up to `top`.
func footing(key: String, x: float, z: float, top: float, w: Vector2, yaw := 0.0, shade := 0.86) -> void:
	var g := h(x, z) - 0.8
	kit.box(key, Vector3(x, (g + top) * 0.5, z), Vector3(w.x, top - g, w.y), Basis(Vector3.UP, yaw), true, shade)


## Lit window glass facing `out` (a quad of the kit's warm "glow" material: emissive, under the bloom threshold).
func window(base: Vector3, along: Vector3, out: Vector3, w: float, ht: float) -> void:
	var a := along.normalized() * (w * 0.5)
	var up := Vector3.UP * ht
	var lift := out.normalized() * 0.012      # (flicker scan: the pane stands off the wall face it is laid on)
	kit.quad("glow", base - a + lift, base + a + lift, base + a + up + lift, base - a + up + lift, out, false, 1.0)
	kit.box("iron", base + up * 0.5 + out.normalized() * 0.03, Vector3(0.07, ht, 0.07), Basis.IDENTITY, false)
	# (1 Dec: a pane with a mullion alone read as a flat panel) an iron frame round the glass and a transom at two thirds: the
	# glass sits back in it, its leaded lights (LitGlass "slit") behind the bars
	var fb := Basis(along.normalized(), Vector3.UP, out.normalized()).orthonormalized()
	var fo := out.normalized() * 0.025
	for sx: float in [-1.0, 1.0]:
		kit.box("iron", base + a * sx + up * 0.5 + fo, Vector3(0.06, ht, 0.05), fb, false)
	for t: float in [0.0, 0.66, 1.0]:
		kit.box("iron", base + up * t + fo, Vector3(w + 0.06, 0.05 if t > 0.01 and t < 0.99 else 0.07, 0.05), fb, false)


## A fire: two flame cards, a halo and one small unshadowed light (it fades out past ~90 m so far fires cost nothing
## but the two cards and a halo). `s` scales it (1 = a brazier, 3 = a tower's cresset).
func fire(at: Vector3, s := 1.0, energy := 2.2, light := true, own := false) -> Array[Node3D]:
	var made: Array[Node3D] = []
	if _fire_mesh == null:
		_fire_mesh = QuadMesh.new()
		_fire_mesh.size = Vector2(0.075, 0.17)
	for i in 2:
		var pos := at + Vector3(0.18 * s * (float(i) - 0.5), 0.5 * s, 0.12 * s * (0.5 - float(i)))
		var sc := Vector3(7.0, 6.0 + float(i), 7.0) * s
		if own:
			var mi := MeshInstance3D.new()
			mi.name = "Flame"
			mi.mesh = _fire_mesh
			mi.material_override = OssKit.mat("flame")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			host.add_child(mi)
			made.append(mi)
			mi.position = pos
			mi.scale = sc
		else:
			_fl.append(Transform3D(Basis.from_scale(sc), pos))
	var hp := at + Vector3.UP * (0.55 * s)
	if own:
		var hm := MeshInstance3D.new()
		hm.name = "FireHalo"
		var hq := QuadMesh.new()
		hq.size = Vector2(5.0, 5.0) * s
		hm.mesh = hq
		hm.material_override = OssKit.mat("halo")
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(hm)
		made.append(hm)
		hm.position = hp
	else:
		var key := roundi(s * 10.0)
		if not _hl.has(key):
			_hl[key] = []
		(_hl[key] as Array).append(Transform3D(Basis.IDENTITY, hp))
	fires += 1
	if not light:
		return made
	var lp := at + Vector3.UP * (1.2 * s)
	if own:
		var l := _light(lp, FIRE_COL, energy, 9.0 + 5.0 * s, 1.3, 70.0, 24.0)
		if l != null:
			made.append(l)
	else:
		_lrec.append([lp, FIRE_COL, energy, 9.0 + 5.0 * s, 1.3, 70.0, 24.0])
	return made


## A soft warm halo with no flame (a lantern's glow seen from afar): one more instance of the kit's halo batch, unranged like a fire's.
func glow(at: Vector3, s := 1.0) -> void:
	var key := roundi(s * 10.0)
	if not _hl.has(key):
		_hl[key] = []
	(_hl[key] as Array).append(Transform3D(Basis.IDENTITY, at))


## One unshadowed light under the host, within the wonders' light budget (null past it). Tagged for the light policy.
func _light(pos: Vector3, col: Color, energy: float, rng_m: float, att: float, fade_b: float, fade_l: float) -> OmniLight3D:
	var wp := host.global_transform * pos if host.is_inside_tree() else pos
	if wp.y < h(wp.x, wp.z) - 3.0:
		if under_used >= UNDER_CAP:
			return null
		under_used += 1
	else:
		if light_used == 0:
			_light_at.clear()
		var here := Vector2(wp.x, wp.z)
		var near := 0
		for q: Vector2 in _light_at:
			if q.distance_squared_to(here) < LIGHT_R * LIGHT_R:
				near += 1
		if near >= LIGHT_NEAR:
			return null
		_light_at.append(here)
		light_used += 1
	var l := OmniLight3D.new()
	l.name = "WonderLight"
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = att
	l.light_specular = 0.25
	l.light_volumetric_fog_energy = 0.0
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = fade_b
	l.distance_fade_length = fade_l
	l.set_meta(&"light_class", &"lamp")
	l.set_meta(&"base", {"e": energy, "r": rng_m, "a": att})
	host.add_child(l)
	l.position = pos
	lights += 1
	Interiors.Flicker.auto(l)                    # a fire flickers, a cold glow breathes (they stood dead still)
	return l


## A small lantern light with no flame card (a lit window's spill, a hung lamp). Fades from 38 m over 14 m: gone at 52 m.
func lamp(at: Vector3, col := Color(1.0, 0.7, 0.4), energy := 1.0, rng_m := 6.0, own := false) -> OmniLight3D:
	if own:
		return _light(at, col, energy, rng_m, 1.4, 38.0, 14.0)
	_lrec.append([at, col, energy, rng_m, 1.4, 38.0, 14.0])
	return null


## A chest that opens once per save (loot_chest.gd): `id` is its save key, `tier` wood / iron / reliquary.
func chest(id: String, tier: String, at: Vector3, yaw: float, loot: Dictionary) -> void:
	_crec.append([id, tier, at, yaw, loot])


## A flat translucent water plane (a cistern, a pool): recorded, made at commit.
func water_plane(c: Vector3, yaw: float, size: Vector2, vis := 120.0) -> void:
	_wrec.append([c, yaw, size, vis])


## A far beacon over the landmark (the generic system: a pale shaft and a glow; `reach` 0 = the system's own).
func beacon(at: Vector3, col: Color, radius := 1.0, ceiling := 9.0, reach := 0.0) -> Node3D:
	return Wayfinding.beacon(host, at, "", col, 0.0, radius, ceiling, true, reach)


## The structure's look as a modelled glb (art/models/<file>, Blender: Luke's asset bar, 18 Nov), standing at `xf` (world)
## under the kit's host, its sets dressed as the West Marches' models are (their tiling PBR sets). The kit's own boxes for it are
## laid with `kit.visual` off, so the collision, stair ramps and solids are the kit's as before.
## The file's own far silhouette (its `<part>__far` nodes, authored with the model: tools/blender/wonder_towers.py) is kept, not
## drawn here: far() and commit(range_end) hand the near model over to it (30 Nov, the assets audit: it was deleted at load and a
## 10-triangle box hull stood for it, so the Wardens' towers drew as navy cubes on the horizon and the climb towers had nothing).
## With `far_end` > 0 the hand-over is made at that distance here (the file's far mesh, else a matte hull of the model's box).
func model(file: String, xf: Transform3D, far_end := 0.0, taper := 0.0, col := Color(0.2, 0.2, 0.22), pick := "") -> Node3D:
	var root := WestKit.place(host, file, xf, {"pick": pick} if pick != "" else {})
	if root == null:
		return null
	root.name = "Model_" + file.get_file().get_basename()
	var box := AABB()
	var first := true
	var own_far: Array = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).ends_with("__far") or String(mi.name).contains("__far."):
			if mi.mesh != null:
				own_far.append([mi.mesh, host.global_transform.affine_inverse() * mi.global_transform])
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		var b := (host.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if far_end > 0.0 and not own_far.is_empty():
		_register_far(own_far, far_end)
	elif far_end > 0.0 and not first:
		FarDetail.register(host, FarDetail.hull(box, taper, col), Transform3D.IDENTITY, far_end)
	else:
		_far_parts.append_array(own_far)
	return root


## The models' own far silhouettes under the host, drawn from `near_end` out (the first fades the host's near meshes there; the far
## material is the near model's hewn set, so the hand-over keeps the stone's colour and grain instead of a flat slate box).
func _register_far(parts: Array, near_end: float) -> void:
	for i in parts.size():
		var fm := FarDetail.register(host, parts[i][0] as Mesh, parts[i][1] as Transform3D, near_end, WestKit.mat("hewn"), i == 0)
		fm.name = "FarModel"


## Beyond `near_end` metres the kit's meshes stop and a far silhouette carries the landmark to the horizon: the models' own far
## meshes when they have them (model()), else a ~12-triangle hull of the kit's bounds (FarDetail.hull, tapered towards the top by
## `taper`): a landmark's whole mass costs a few triangles far away, so the near detail (relief, ornament) is free at distance.
## The flame cards, halos and lit glass stay (a fire is still a fire from afar); the lights and beacons are separate nodes.
## Call after commit().
func far(near_end := 150.0, taper := 0.0, col := Color(0.16, 0.17, 0.2)) -> void:
	if not _far_parts.is_empty():
		_register_far(_far_parts, near_end)
		_far_parts.clear()
	else:
		var box := AABB()
		var first := true
		for ch in host.get_children():
			var mi := ch as MeshInstance3D
			if mi != null and (String(mi.name).begins_with("Mesh_") or mi.has_meta(&"model_part")) and String(mi.name) != "Mesh_glow":
				var a := mi.transform * mi.get_aabb()
				box = a if first else box.merge(a)
				first = false
		if first:
			return
		FarDetail.register(host, FarDetail.hull(box, taper, col), Transform3D.IDENTITY, near_end)
	_fires_unranged()


## A fire is a fire from afar: the flame cards, the halos, the lit glass and the lights keep no range of their own (the camera's
## far plane ends them), whatever the walls do.
func _fires_unranged() -> void:
	for ch in host.get_children():
		if _is_fire(ch):
			var gi := ch as GeometryInstance3D
			if gi != null:
				gi.visibility_range_end = 0.0
				gi.visibility_range_end_margin = 0.0


static func _is_fire(ch: Node) -> bool:
	var nm := String(ch.name)
	return nm.begins_with("Flames") or nm.begins_with("FireHalos") or nm == "Mesh_glow" or ch is OmniLight3D


## The modelled glbs under the host (model()) become plain meshes of the host, merged by material (MeshMerge: one draw a
## material for the whole kit, as the kit's own boxes were; an avenue of ten obelisks would otherwise be thirty draws). Their own
## collision (`-colonly` bodies) goes to the host with them: it was freed with the models' roots, and the Falling Mountain, the Drowned
## Tower, the Moonbridge, the Sleeper and the Hollow King's trunk could be walked and fallen through. A body the model should not keep is
## taken off its root before commit().
func _merge_models() -> void:
	var roots: Array[Node] = []
	for ch in host.get_children():
		if String(ch.name).begins_with("Model_"):
			roots.append(ch)
	if roots.is_empty() or ("--no-model-merge=" + String(host.name)) in OS.get_cmdline_user_args():      # (each model of that host keeps its own node, for spot_shot's list:)
		return
	for r in roots:
		for n in r.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var xf := host.global_transform.affine_inverse() * mi.global_transform
			mi.get_parent().remove_child(mi)
			host.add_child(mi)
			mi.transform = xf
			mi.set_meta(&"model_part", true)
		for b in r.find_children("*", "StaticBody3D", true, false):
			if not b.is_queued_for_deletion():        # (WestKit.place's `pick` drops the other variants' bodies at the frame's end)
				b.reparent(host, true)
		r.get_parent().remove_child(r)
		r.free()
	MeshMerge.merge_children(host)
	for ch in host.get_children():
		if ch is MeshInstance3D and not String(ch.name).begins_with("Mesh_") and String(ch.name).contains("__"):
			ch.set_meta(&"model_part", true)            # (the merged ones carry no meta of their pieces)


## Commit the kit's meshes under the host. `range_end` > 0 gives every mesh of the host a dither-faded visibility range of that
## many metres: the small places (caches, towers) fade like the wayside's props do, and where a model brought its own far
## silhouette (model()) that carries on from there to the horizon. The fires, halos and lit glass keep no range (a fire is still a
## fire from afar: the climb towers' and the caches' fires went out at 150 m with their walls). The colossal landmarks pass 0 and
## are never culled by range.
func commit(range_end := 0.0) -> int:
	if not is_instance_valid(host):
		return 0                                # its night was freed before this kit's frame came (camp dress spreads its kits)
	if _key != "" and not _loaded:
		_save()
	_merge_models()
	var n := kit.commit(host, host.name + "Body")
	for ch in host.get_children():
		if String(ch.name).begins_with("Mesh_" + HEWN):
			(ch as MeshInstance3D).material_override = hewn_tri()
	n += _commit_props()
	# flames and halos: one MultiMesh each (per halo size) for the whole kit
	if not _fl.is_empty():
		if _fire_mesh == null:
			_fire_mesh = QuadMesh.new()
			_fire_mesh.size = Vector2(0.075, 0.17)
		var fm := OssKit.multimesh(_fire_mesh, _fl, OssKit.mat("flame"), false)
		fm.multimesh.set_meta("cpu_buffer", xf_buffer(_fl))
		fm.name = "Flames"
		host.add_child(fm)
		n += 1
	for key: int in _hl:
		var hq := QuadMesh.new()
		hq.size = Vector2(5.0, 5.0) * (float(key) / 10.0)
		var hm := OssKit.multimesh(hq, _hl[key], OssKit.mat("halo"), false)
		hm.multimesh.set_meta("cpu_buffer", xf_buffer(_hl[key] as Array))
		hm.name = "FireHalos"
		host.add_child(hm)
		n += 1
	for lr: Array in _lrec:
		_light(lr[0] as Vector3, lr[1] as Color, float(lr[2]), float(lr[3]), float(lr[4]), float(lr[5]), float(lr[6]))
	for cr: Array in _crec:
		var c: Node3D = Chest.new()
		c.name = "Chest_" + String(cr[0])
		c.set("chest_id", String(cr[0]))
		c.set("tier", String(cr[1]))
		c.set("loot", (cr[4] as Dictionary).duplicate())
		host.add_child(c)
		c.global_transform = Transform3D(Basis(Vector3.UP, float(cr[3])), cr[2] as Vector3)
		chests += 1
	for wr: Array in _wrec:
		var pm := PlaneMesh.new()
		pm.size = wr[2] as Vector2
		var wi := MeshInstance3D.new()
		wi.name = "Water"
		wi.mesh = pm
		wi.material_override = _water_mat()
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(wi)
		wi.global_transform = Transform3D(Basis(Vector3.UP, float(wr[1])), wr[0] as Vector3)
		wi.visibility_range_end = float(wr[3])
		pools.append([wr[0], float(wr[1]), wr[2]])
	if host.is_in_group("world_poi") and not host.has_meta("centre"):
		# a discovery: the systems that read `world_poi` (world events, the far light signatures) want a centre and a radius
		var bb := AABB()
		var got := false
		for ch2 in host.get_children():
			var m2 := ch2 as MeshInstance3D
			if m2 != null and String(m2.name).begins_with("Mesh_"):
				bb = m2.get_aabb() if not got else bb.merge(m2.get_aabb())
				got = true
		if got:
			host.set_meta("centre", bb.get_center())
			host.set_meta("no_surge", true)
			host.set_meta("radius", clampf(bb.size.length() * 0.35, 8.0, 40.0))
	if range_end > 0.0:
		for ch in host.get_children():
			if not (ch is MeshInstance3D or ch is MultiMeshInstance3D) or ch.has_meta(&"far_detail") or _is_fire(ch):
				continue
			var gi := ch as GeometryInstance3D
			if gi.visibility_range_end > 0.0 and gi.visibility_range_end < range_end:
				continue                            # a near step of its own (a model's or a bone batch's LOD): stretched, every step drew at once
			gi.visibility_range_end = range_end
			gi.visibility_range_end_margin = range_end * 0.1
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if not _far_parts.is_empty():
			for i in _far_parts.size():
				var fm := FarDetail.register(host, _far_parts[i][0] as Mesh, _far_parts[i][1] as Transform3D, range_end, WestKit.mat("hewn"), false)
				fm.name = "FarModel"
				fm.visibility_range_begin_margin = range_end * 0.1          # (the near walls' own fade: the two cross over one band)
			_far_parts.clear()
	WorldLanes.own(host)                  # every batch of a wonder (its flames, halos, candles, props) is placed on purpose: the scatter cull inside its site must leave them
	return n


## A modelled prop (art/models/props/<file>.glb, the yards' and squares' own crates and barrels) standing at `at`, turned
## `yaw`, scaled so its width (or its height, `by_height`) is `size`. Drawn with the kit's other props of that file as
## one MultiMesh per part; a collider each (PropSolids.add_file: its own -colonly, else a box; not the cloth, rope and crops). Returns the seated transform (a fire set in a cresset's bowl
## follows it), or an identity transform when the file has no parts.
func prop(file: String, at: Vector3, yaw: float, size: float, by_height := false) -> Transform3D:
	if not _prop_box.has(file):
		var box := AABB()
		var ps: Array = Props.parts(file)
		for i in ps.size():
			var b: AABB = ((ps[i] as Dictionary).mesh as Mesh).get_aabb()
			box = b if i == 0 else box.merge(b)
		_prop_box[file] = box
	var bx: AABB = _prop_box[file]
	var ext := bx.size.y if by_height else maxf(bx.size.x, bx.size.z)
	if ext <= 0.001:
		return Transform3D.IDENTITY
	var sc := size / ext
	var foot := Vector3(bx.get_center().x, bx.position.y, bx.get_center().z)
	var pxf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), at) * Transform3D(Basis.IDENTITY, -foot)
	var seated := _seat(file, pxf)
	_prec.append([file, seated, true])      # the footing on the ground, not one sample of it
	return seated


## A modelled prop (art/models/props/<file>.glb) at `xf` as it was authored (no fit to a size): the regions' signature props,
## modelled to the kit's own measures (tools/blender/signature_props.py), so they stand where the kit's colliders do. `seat` false
## leaves it exactly at `xf` (a boat afloat: seated, it would sink to the bed).
func prop_xf(file: String, xf: Transform3D, seat := true) -> void:
	_prec.append([file, _seat(file, xf) if seat else xf, seat])


## A modelled prop's transform with its footing on the ground (grounding): never lowered more than a slope's worth. One set down in a hall
## or a cave stands on that floor: the land is the hill overhead, and as a buried piece it was raised 0.4 m (the barrels there hung).
func _seat(file: String, xf: Transform3D) -> Transform3D:
	if xf.origin.y < h(xf.origin.x, xf.origin.z) - 2.0:
		return xf
	var meshes: Array = []
	for pd: Dictionary in Props.parts(file):
		meshes.append(pd.mesh)
	return GroundSeat.seat_pts(GroundSeat.fast_fn(), GroundSeat.parts_points("wk:" + file, meshes), xf, 0.45)


## Pieces that always hang from the kit's own work: low on a slope their origin comes near the land, and they were taken for standing on it.
const HUNG := ["banner_cloth", "code_linen", "rope_seg", "chain_link", "root_knot"]


## How each recorded prop takes the terrain settle (FinalSeat reads it off the MultiMesh, meta `rest`): 0 it stands on the land and is set
## on it again; 1 it hangs, floats or stands on the kit's own work and stays where it was put (a rope, a banner, a moored boat); 2 it
## goes with the land under it, never down to it (a crock on a table, the upper crate of two, a headstone set by its own rule).
func _rest() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(_prec.size())
	var ground := GroundSeat.fast_fn()
	for i in _prec.size():
		if (_prec[i] as Array).size() < 3:
			continue
		if String(_prec[i][0]) in HUNG:
			out[i] = 1
			continue
		var seat: bool = _prec[i][2]
		var at: Vector3 = (_prec[i][1] as Transform3D).origin
		if at.y <= float(ground.call(at.x, at.z)) + GroundSeat.STAND:
			out[i] = 0 if seat else 2
		elif not seat:
			out[i] = 1
		else:
			for j in _prec.size():
				if j != i and (_prec[j] as Array).size() > 2 and bool(_prec[j][2]) and _on_top(at, _prec[j]):
					out[i] = 2
					break
	return out


## Does `at` lie on the top of the recorded prop `pr` (within a hand of its drawn box's top, over its box)?
func _on_top(at: Vector3, pr: Array) -> bool:
	var xf: Transform3D = pr[1]
	if absf(at.x - xf.origin.x) > 3.0 or absf(at.z - xf.origin.z) > 3.0:
		return false
	var box := PropSolids.box_of(Props.parts(String(pr[0])))
	var q := xf.affine_inverse() * at
	return q.x > box.position.x and q.x < box.end.x and q.z > box.position.z and q.z < box.end.z \
		and absf(at.y - (xf * Vector3(q.x, box.end.y, q.z)).y) < 0.15


func _commit_props() -> int:
	var by := {}
	var rests := {}
	var rest := _rest()
	for i in _prec.size():
		var pf: String = _prec[i][0]
		if not by.has(pf):
			by[pf] = []
			rests[pf] = []
		(by[pf] as Array).append(_prec[i][1])
		(rests[pf] as Array).append(rest[i])
	var n := 0
	for file: String in by:
		var xfs: Array = by[file]
		var sb := PropSolids.add_file(host, file, Props.parts(file), xfs, "Solid_" + file)   # (1 Dec, the collide audit: they had none)
		for pd: Dictionary in Props.parts(file):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pd.mesh
			mm.instance_count = xfs.size()
			var buf := xf_buffer(xfs)
			mm.buffer = buf
			mm.set_meta("cpu_buffer", buf)     # (kit_batches and the cull passes read this, not the renderer: ARCHITECTURE.md's rule)
			mm.set_meta(&"rest", PackedByteArray(rests[file]))      # (on the MultiMesh: a meta left on the node keeps it out of the merges)
			var mmi := MultiMeshInstance3D.new()
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
			mmi.name = "Prop_" + file
			mmi.add_to_group(&"final_seat")
			mmi.multimesh = mm
			if pd.mat != null:
				mmi.material_override = pd.mat
			mmi.set_meta(&"site_owned", true)          # (placed by its builder: the scatter cull leaves it)
			if file == "banner_cloth":
				mmi.set_meta(&"live_pool", true)       # (its shader reads which way its wall lies off its own transform: no merge bakes that away)
			if sb != null and pd == Props.parts(file)[0]:
				mmi.set_meta(&"solids", sb)               # (FinalSeat moves its shapes with the instances: the prop's first batch carries it)
			host.add_child(mmi, true)                  # (a readable name: a model's second part was renamed @MultiMeshInstance3D@N, and KitBatches merges by the Prop_ prefix)
			n += 1
	return n


## A MultiMesh's TRANSFORM_3D buffer for `xfs` (12 floats an instance, rows of the 3x4 matrix), built on the CPU: the builder keeps
## it as meta `cpu_buffer`, so nothing reads the transforms back from the renderer later (30 Nov, the assets audit: kit_batches.gd
## read `mm.buffer` for every seated prop batch, a render-thread sync each).
static func xf_buffer(xfs: Array) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(xfs.size() * 12)
	for i in xfs.size():
		var t: Transform3D = xfs[i]
		var o := i * 12
		buf[o] = t.basis.x.x
		buf[o + 1] = t.basis.y.x
		buf[o + 2] = t.basis.z.x
		buf[o + 3] = t.origin.x
		buf[o + 4] = t.basis.x.y
		buf[o + 5] = t.basis.y.y
		buf[o + 6] = t.basis.z.y
		buf[o + 7] = t.origin.y
		buf[o + 8] = t.basis.x.z
		buf[o + 9] = t.basis.y.z
		buf[o + 10] = t.basis.z.z
		buf[o + 11] = t.origin.z
	return buf


static var _hewn: StandardMaterial3D


## The hewn set (WestKit.mat("hewn"): the models' dressed masonry) laid world-triplanar at the models' own tile, for kit boxes
## (they carry no UVs). The kit's shade rides the vertex colour as on the models.
static func hewn_tri() -> StandardMaterial3D:
	if _hewn == null:
		_hewn = WestKit.mat("hewn").duplicate() as StandardMaterial3D
		_hewn.uv1_triplanar = true
		_hewn.uv1_world_triplanar = true
		_hewn.uv1_triplanar_sharpness = 4.0
		_hewn.uv1_scale = Vector3.ONE / HEWN_TILE
	return _hewn


## Drop this file's engine resources with the night (realm.gd release_caches lists these statics: see the assets fixer's log).
static func release() -> void:
	_hewn = null
	_wmat = null
	pools.clear()
	_prop_box.clear()


static var _wmat: ShaderMaterial
static var pools: Array = []                 ## the water planes laid this night: [centre (world), yaw, size]


## The surface of the cistern or cave pool the point stands in (its feet under the water, at most 2.5 m), NAN in none. ReactiveWorld asks it for the
## wanderer under the land: the Realm's own water grid knows nothing of these, and he waded them without a ring or a splash.
static func pool_at(p: Vector3) -> float:
	for w: Array in pools:
		var d := p - (w[0] as Vector3)
		if d.y > 0.45 or d.y < -2.5:
			continue
		var q := Vector2(d.x, d.z).rotated(float(w[1]))
		if absf(q.x) < (w[2] as Vector2).x * 0.5 and absf(q.y) < (w[2] as Vector2).y * 0.5:
			return (w[0] as Vector3).y
	return NAN


## (24 Dec: it was an even see-through pane, no ripple, no reflection; the Realm's water under a roof now)
static func _water_mat() -> ShaderMaterial:
	if _wmat == null:
		_wmat = preload("res://core/world/realm/water_flow.gd").still(Color(0.04, 0.42, 0.55))
	return _wmat


# --- the geometry cache ---------------------------------------------------------------------------------
# A landmark's boxes are pure GDScript (about 70 microseconds each) and deterministic for a place and a seed, so the finished
# kit is saved once (GenCache, under the generator's own salt) and restored on every later build: the builder skips its
# geometry (`if not k.cached(key): ...`) and the kit, its recorded flames, lights, chests and water planes come back in
# milliseconds. The key names the builder's own source (so an edit rebuilds), the shared builders' sources and the placement.

const KIT_PATH := "res://core/world/realm/wonders/r39/wonder_kit.gd"
const GenCache := preload("res://core/world/realm/gen_cache.gd")


## A signature of the ground round `c` (49 heights, 5 cm): part of a kit's cache key, so a changed terrain rebuilds it.
static func tsig(c: Vector2, r: float) -> String:
	var a := PackedFloat32Array()
	for i in range(-3, 4):
		for j in range(-3, 4):
			a.append(snappedf(h(c.x + r * float(i) / 3.0, c.y + r * float(j) / 3.0), 0.05))
	return str(a).md5_text()


## The cache key for a builder: its script path, the placement it was given (anything that changes the picture) and the sources.
static func fp(builder: String, params: Variant) -> String:
	# (30 Nov, the assets audit: the seated props' transforms are stored in the kit (_prec), so the seating rule and the prop boxes'
	# sources are in the key too, or a changed rule kept the old transforms on a warm build and props floated or sank)
	var sal := "%d_%d_%d_%d_%d_%d" % [GenCache.salt(builder), GenCache.salt(KIT_PATH), GenCache.salt("res://world/areas/ossuary/oss_kit.gd"),
		GenCache.salt("res://core/world/realm/wonders/r39/wonder_dress.gd"), GenCache.salt("res://core/world/realm/site_props.gd"),
		GenCache.salt("res://core/world/realm/ground_seat.gd")]
	return "wk|%s|%s|%s" % [builder.get_file().get_basename(), sal, str(params).md5_text()]


## True when the kit's geometry (and its recorded flames, lights, chests, water) came back from the cache: the builder then
## skips building it. When false the kit is saved at commit under `key`.
func cached(key: String) -> bool:
	_key = key
	var v: Variant = GenCache.load_var(key, KIT_PATH)
	if not (v is Dictionary):
		return false
	var d: Dictionary = v
	for k2: String in (d.st as Dictionary):
		var st := SurfaceTool.new()
		st.create_from_arrays((d.st as Dictionary)[k2] as Array, Mesh.PRIMITIVE_TRIANGLES)
		kit._st[k2] = st
	kit.col_faces = d.col
	kit.solids = d.solids
	kit.candles = d.candles
	kit.skulls = d.skulls
	kit.bones = d.bones
	kit.puddles.assign(d.puddles)
	_fl.assign(d.fl)
	_hl = d.hl
	_lrec = d.lrec
	_crec = d.crec
	_wrec = d.wrec
	_prec = d.get("pr", [])
	fires = int(d.fires)
	_loaded = true
	return true


func _save() -> void:
	var st := {}
	for k2: String in kit._st:
		st[k2] = (kit._st[k2] as SurfaceTool).commit_to_arrays()
	GenCache.save_var(_key, KIT_PATH, {"st": st, "col": kit.col_faces, "solids": kit.solids, "candles": kit.candles, "skulls": kit.skulls,
		"bones": kit.bones, "puddles": kit.puddles, "fl": _fl, "hl": _hl, "lrec": _lrec, "crec": _crec, "wrec": _wrec, "pr": _prec, "fires": fires})
