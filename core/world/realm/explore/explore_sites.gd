extends RefCounted
## THE OFF-ROAD DESTINATIONS (Luke, 24 Nov: the Realm spread 1.5x; docs/world_aaa/exploration.md): ruins, camps, lairs and
## small mysteries in the stretches of wild that lie far from every place, each with a far signal, a challenge, a reward and
## its story in the dressing.
##
## The build measures the gaps itself: a 20 m grid over the playable ground, each cell's distance to the nearest destination
## (a region's centre, a world_poi host, any registered site 20 m or wider (:194); not the waymarks). While a cell lies more than GAP
## from every destination, the emptiest one gets a site: a kind weighted by its biome and by how few of that kind stand yet,
## on flat dry clear ground (the nearest fit within 30 m of the cell), facing the nearest way. Nothing is a coordinate: spots
## come from the layout, the regions and the ground.
##
## Kinds: tower (a climb to a lit roof and a chest), chantry (a collapsed chapel, its sexton wakes, a vault chest), camp
## (hollowed or bandit camp with a pack), lair (a den; its alpha wakes), barrow (a worn stone opens the cairn; the dead guard),
## stones (five menhirs touched fewest notches first), wreck (a beached hull, the drowned), farm (a burned steading, its
## ghost light and letters), witch (a hut, green smoke, the hedge-witch wakes), bones (a giant's ribs with a chest in them),
## battlefield (graves, banners, the dead still on the line).
##
## Each site is a world_poi host (discovery banner, map pin), a WorldLanes site (flora keeps off), lore carriers (LoreIndex),
## lit signals (NightRegistry rows via group night_signal, capped), a chest by its own id (once per save) and guards: a camp
## through EnemySpawner (core/enemy/realm_camps_explore.gd) or an elite that wakes when the wanderer comes within range
## (an Area3D, no per-frame work; SecretsKit.spawn_elite, marked in the secrets state). Built after the stamp, before the
## waymarks (a site is a pull for them, and they lay breadcrumbs to it). `-- --no-explore` turns it off. No class_name.
## The chests hold ash, materials and relic fragments, never a bell keeper's relic (30 Nov, SYS-5: four of the seven keepers'
## relics lay in these chests, placed from the first minute with no act gate, so a keeper's trophy came from a farm cellar
## and its own fall gave nothing; each such slot is a relic fragment now).

const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Texts := preload("res://core/world/realm/explore/explore_texts.gd")
const SecretsKit := preload("res://core/life/secrets/kit.gd")
const SState := preload("res://core/life/secrets/state.gd")
const ChestScript := preload("res://core/world/realm/loot_chest.gd")
const ExploreCamps := preload("res://core/enemy/realm_camps_explore.gd")

const GAP := 90.0                 ## a cell this far from every destination wants one (the spread Realm: a walk of a minute with nothing)
const CELL := 20.0
const MAX_SITES := 40
const LIGHT_CAP := 56
const SKIP_REGIONS := ["hearth", "summit", "rift", "ossuary", "henge"]

## kind -> [half footprint (m), base weight]
const KINDS := {
	"tower": [6.0, 1.6], "chantry": [8.0, 1.5], "camp": [8.0, 1.7], "lair": [7.0, 1.3], "barrow": [8.0, 1.4], "stones": [7.0, 1.5],
	"wreck": [8.0, 1.2], "farm": [9.0, 1.4], "witch": [7.0, 1.2], "bones": [9.0, 1.1], "battlefield": [12.0, 1.3],
}
## biome -> kind -> weight factor (1 when absent)
const BIOME := {
	"heath": {"tower": 1.5, "camp": 1.3, "barrow": 1.3, "stones": 1.8, "battlefield": 2.0, "farm": 0.8, "witch": 0.3, "bones": 1.0},
	"meadow": {"farm": 2.5, "chantry": 1.3, "tower": 1.2, "battlefield": 1.3, "lair": 0.5, "bones": 0.6},
	"oldforest": {"witch": 2.5, "lair": 1.8, "stones": 1.4, "camp": 1.2, "battlefield": 0.3, "tower": 0.5, "farm": 0.6},
	"fen": {"wreck": 2.0, "barrow": 1.8, "witch": 1.8, "farm": 0.6, "tower": 0.4, "battlefield": 0.4, "stones": 0.8},
	"crag": {"lair": 2.5, "tower": 1.6, "bones": 2.0, "camp": 1.5, "farm": 0.1, "witch": 0.4, "battlefield": 0.8},
	"ash": {"camp": 2.0, "bones": 2.0, "tower": 1.3, "lair": 1.2, "farm": 0.2, "witch": 0.2, "stones": 0.5},
	"ruin": {"chantry": 2.5, "barrow": 2.0, "battlefield": 1.3, "tower": 1.2, "farm": 0.6, "lair": 0.6},
	"salt": {"wreck": 2.0, "bones": 1.6, "tower": 1.2, "camp": 1.2, "farm": 0.3, "witch": 0.3},
	"glade": {"stones": 2.5, "witch": 1.5, "chantry": 1.2, "camp": 0.4, "battlefield": 0.2, "lair": 0.8},
}
## biome -> the pack that guards there (kind@look as the spawner reads it)
const ROSTER := {
	"heath": ["wretch", "leaper", "husk"], "meadow": ["wretch", "husk", "crawler"], "oldforest": ["leaper", "husk", "spitter"],
	"fen": ["husk@drowned", "spitter", "wretch@drowned"], "crag": ["leaper", "bulwark", "husk"], "ash": ["cinder", "wretch", "husk"],
	"ruin": ["ossuant", "ossuant", "quiller"], "salt": ["husk", "spitter", "wretch"], "glade": ["wretch", "spitter", "crawler"],
}
## biome -> the glow of its small fires and lamps
const GLOW := {
	"fen": Color(0.12, 0.85, 0.55), "oldforest": Color(0.55, 0.25, 0.95), "crag": Color(1.0, 0.35, 0.1), "ash": Color(1.0, 0.3, 0.05),
	"ruin": Color(1.0, 0.72, 0.25), "heath": Color(1.0, 0.62, 0.2), "meadow": Color(1.0, 0.6, 0.18), "glade": Color(0.1, 0.8, 0.85),
}
const AMBER := Color(1.0, 0.58, 0.15)
const CRIMSON := Color(1.0, 0.1, 0.2)
const VIOLET := Color(0.55, 0.3, 1.0)
const CYAN := Color(0.15, 0.8, 1.0)
const GREEN := Color(0.2, 0.95, 0.4)
const COLD := Color(0.45, 0.7, 1.0)

static var stats := {}                        ## kind -> count (last build)
static var placed: Array[Dictionary] = []     ## {kind, id, name, at: Vector3, region} (tests, stills, the audit)
static var gap_before := 0.0                  ## m2 of the playable ground more than GAP from every destination, before
static var gap_after := 0.0
static var lights := 0
static var ms := 0

static var _n := 0
static var _roads: Array = []                 ## every way's vertices, for facing the nearest road


## Off until the sites are Blender-built (24 Nov: their box-kit towers, vaults and walls read as white blocks at night; Luke:
## every model AAA). `--explore` builds them for the conversion's review; docs/world_aaa/blender_conversion.md lists the models.
static func off() -> bool:
	return not ("--explore" in OS.get_cmdline_user_args()) or "--no-explore" in OS.get_cmdline_user_args()


static func build(root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	stats = {}
	placed.clear()
	lights = 0
	_n = 0
	gap_before = 0.0
	gap_after = 0.0
	ExploreCamps.reset()
	if off() or root.get_node_or_null("Explore") != null:
		return
	var L: RefCounted = LK.begin(root, "Explore", 24121)
	var rng := RandomNumberGenerator.new()
	rng.seed = 24122
	_roads.clear()
	for p: Dictionary in RealmLayout.PATHS:
		for v: Vector2 in (p.pts as Array):
			_roads.append(v)
	var dests := _dests(root)
	var cells: Array[Vector2] = []
	var bd := RealmLayout.BOUNDS.grow(-28.0)
	var z := bd.position.y
	while z < bd.end.y:
		var x := bd.position.x
		while x < bd.end.x:
			var c := Vector2(x, z)
			if RealmLayout.path_dist(c) > 12.0 and String(RealmLayout.region_at(x, z).get("id", "")) not in SKIP_REGIONS:
				cells.append(c)
			x += CELL
		z += CELL
	var dist := PackedFloat32Array()
	dist.resize(cells.size())
	for i in cells.size():
		var best := INF
		for d: Vector2 in dests:
			best = minf(best, cells[i].distance_to(d))
		dist[i] = best
		if best > GAP:
			gap_before += CELL * CELL
	var dead := PackedByteArray()
	dead.resize(cells.size())
	var made := 0
	var tries := 0
	while made < MAX_SITES and tries < 260:
		tries += 1
		var bi := -1
		var bv := GAP
		for i in cells.size():
			if dead[i] == 0 and dist[i] > bv:
				bv = dist[i]
				bi = i
		if bi < 0:
			break
		var res := _try_site(L, rng, root, cells[bi])
		if res.is_empty():
			dead[bi] = 1
			continue
		made += 1
		var at: Vector3 = res.at
		var a2 := Vector2(at.x, at.z)
		for i in cells.size():
			dist[i] = minf(dist[i], cells[i].distance_to(a2))
	for i in cells.size():
		if dist[i] > GAP:
			gap_after += CELL * CELL
	L.finish()
	ms = Time.get_ticks_msec() - t0
	print("EXPLORE %d sites %s; gap (cells > %d m from any destination) %.0f -> %.0f m2; %d lights, %d guard camps, in %d ms" % [
		placed.size(), stats, int(GAP), gap_before, gap_after, lights, ExploreCamps.camps.size(), ms])


# --- the gaps -------------------------------------------------------------------------------------

## Every destination point: the places' centres, the discoveries (world_poi), the registered sites 20 m or wider.
static func _dests(root: Node) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for r: Dictionary in RealmLayout.REGIONS:
		if r.has("c"):
			out.append(r.c as Vector2)
		elif r.has("rect"):
			var rc: Rect2 = r.rect
			if maxf(rc.size.x, rc.size.y) <= 200.0:
				out.append(rc.get_center())
	var tree := root.get_tree()
	if tree != null:
		for h: Node in tree.get_nodes_in_group(&"world_poi"):
			var n3 := h as Node3D
			if n3 == null:
				continue
			var p3 := n3.global_position
			if h.has_meta("centre") and h.get_meta("centre") is Vector3:
				p3 = h.get_meta("centre")
			if p3.length_squared() > 1.0:
				out.append(Vector2(p3.x, p3.z))
	for s: Dictionary in WorldLanes.sites:
		var nm := String(s.name)
		if nm.begins_with("waymark_"):
			continue
		var rc2: Rect2 = s.rect
		if maxf(rc2.size.x, rc2.size.y) >= 20.0:       # a place, not a wayside rest, a yard or a cottage (those fill every gap)
			out.append(rc2.get_center())
	return out


## Choose and build one site near `c`; {} when nothing fits (the cell is given up).
static func _try_site(L: RefCounted, rng: RandomNumberGenerator, root: Node, c: Vector2) -> Dictionary:
	var biome := RealmLayout.biome_at(c.x, c.y)
	var water := _water_near(L, c)
	var order := _ranked(rng, biome, water)
	var offs: Array[Vector2] = [Vector2.ZERO]
	for rr: float in [12.0, 24.0]:
		for k in 6:
			offs.append(Vector2.from_angle(TAU * float(k) / 6.0 + rr * 0.1) * rr)
	for kind: String in order.slice(0, 4):
		var half: float = float((KINDS[kind] as Array)[0])
		for o: Vector2 in offs:
			var q := c + o
			var at := _fit(L, q, half)
			if at == Vector3.INF:
				continue
			if kind == "wreck" and not _water_near(L, q):
				continue
			_n += 1
			return _make(L, rng, root, kind, at, q, half, biome)
	return {}


static func _ranked(rng: RandomNumberGenerator, biome: String, water: bool) -> Array:
	var fac: Dictionary = BIOME.get(biome, {})
	var w := {}
	for k: String in KINDS:
		var x := float((KINDS[k] as Array)[1]) * float(fac.get(k, 1.0)) / (1.0 + 0.8 * float(stats.get(k, 0))) * rng.randf_range(0.6, 1.4)
		if k == "wreck" and not water:
			x = 0.0
		if x > 0.0:
			w[k] = x
	var keys: Array = w.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(w[a]) > float(w[b]))
	return keys


## Water within 40 m (a lake, a mere, the river): the beached hull wants a shore.
static func _water_near(L: RefCounted, c: Vector2) -> bool:
	for k in 8:
		var q := c + Vector2.from_angle(TAU * float(k) / 8.0) * 32.0
		var wl := RealmLayout.water_level_at(q.x, q.y)
		if not is_nan(wl) and float(L.g(q.x, q.y)) < wl + 1.2:
			return true
	return false


## The ground point at q when a footprint of `half` fits (inside the bounds, dry, gently sloped, clear of ways and sites).
static func _fit(L: RefCounted, q: Vector2, half: float) -> Vector3:
	if not RealmLayout.BOUNDS.grow(-22.0).has_point(q):
		return Vector3.INF
	var r := Rect2(q.x - half, q.y - half, half * 2.0, half * 2.0)
	if not LK.clear_of(r, 2.0):
		return Vector3.INF
	var y: float = L.g(q.x, q.y)
	var wl := RealmLayout.water_level_at(q.x, q.y)
	if y < -0.4 or (not is_nan(wl) and y < wl + 0.5):
		return Vector3.INF
	var rg: Vector2 = L.g_range(r.grow(-half * 0.2))
	if rg.y - rg.x > 1.0 + half * 0.2:
		return Vector3.INF
	if not is_nan(wl) and rg.x < wl + 0.3:
		return Vector3.INF
	return Vector3(q.x, y, q.y)


static func _yaw_to_road(q: Vector2) -> float:
	var best := INF
	var bp := q + Vector2(0.0, 1.0)
	for v: Vector2 in _roads:
		var d := q.distance_squared_to(v)
		if d < best:
			best = d
			bp = v
	var dir := (bp - q)
	return atan2(dir.x, dir.y)               # local +z points at the nearest way: the entrance


# --- one site ---------------------------------------------------------------------------------------

static func _make(L: RefCounted, rng: RandomNumberGenerator, root: Node, kind: String, at: Vector3, q: Vector2, half: float, biome: String) -> Dictionary:
	var id := "explore_%s_%d" % [kind, _n]
	L.site(id, Rect2(q.x - half, q.y - half, half * 2.0, half * 2.0), at.y)
	var nm: Array = Texts.name_of(kind, int(stats.get(kind, 0)) + _n)
	var rid := String(RealmLayout.region_at(q.x, q.y).get("id", "road"))
	var host := Node3D.new()
	host.name = "Explore_%s_%d" % [kind, _n]
	root.add_child(host)
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", id)
	host.set_meta("title", String(nm[0]))
	host.set_meta("line", String(nm[1]))
	host.set_meta("region", rid)
	host.set_meta("centre", at + Vector3.UP * 1.5)
	host.set_meta("radius", clampf(half * 1.2, 8.0, 40.0))
	host.set_meta("no_surge", true)
	var d := {"L": L, "rng": rng, "at": at, "yaw": _yaw_to_road(q), "id": id, "host": host, "biome": biome, "n": _n, "kind": kind, "half": half, "root": root,
		"glow": GLOW.get(biome, AMBER), "page": 0}
	match kind:
		"tower": _tower(d)
		"chantry": _chantry(d)
		"camp": _camp_site(d)
		"lair": _lair(d)
		"barrow": _barrow(d)
		"stones": _stones(d)
		"wreck": _wreck(d)
		"farm": _farm(d)
		"witch": _witch(d)
		"bones": _bones(d)
		"battlefield": _battlefield(d)
	stats[kind] = int(stats.get(kind, 0)) + 1
	placed.append({"kind": kind, "id": id, "name": String(nm[0]), "at": at, "region": rid})
	return {"at": at, "kind": kind}


# --- helpers ----------------------------------------------------------------------------------------

## The ground point at the site's local (x, z): x across (right), z toward the entrance.
static func _p(d: Dictionary, x: float, z: float) -> Vector3:
	var at: Vector3 = d.at
	var w := at + Basis(Vector3.UP, float(d.yaw)) * Vector3(x, 0.0, z)
	var L: RefCounted = d.L
	return Vector3(w.x, L.g(w.x, w.z), w.z)


static func _wall(d: Dictionary, ax: float, az: float, bx: float, bz: float, h: float, ruin: float, key := "lore_moss") -> void:
	var L: RefCounted = d.L
	L.drystone(_p(d, ax, az), _p(d, bx, bz), h, ruin, key)


static func _glb(d: Dictionary, file: String, x: float, z: float, yaw_add := 0.0, s := 1.0, solid := true, tilt := 0.0) -> Vector3:
	var L: RefCounted = d.L
	var p := _p(d, x, z)
	var yaw := float(d.yaw) + yaw_add
	var pxf := Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled(Vector3.ONE * s), p + Vector3.DOWN * 0.04)
	L.prop(file, pxf, false)
	if solid:
		prop_solid(L.k, file, pxf)
	return p


## The collision of a modelled prop (art/models/props) placed at `xf`, into kit `k`: its own -colonly pieces (a tent's slope, a tripod's
## legs), else its drawn box, 0.85 of its footprint, about the box's own middle (a brace or a bracket puts that off the pivot).
static func prop_solid(k: OssKit, file: String, xf: Transform3D) -> void:
	var own := false
	for c: Array in PropSolids._colonly(file):
		if c[0] is ConcavePolygonShape3D:
			own = true
			var cx: Transform3D = xf * (c[1] as Transform3D)
			for v: Vector3 in (c[0] as ConcavePolygonShape3D).get_faces():
				k.col_faces.append(cx * v)
	if not own:
		var box := PropSolids.box_of(SiteProps.parts(file))
		LK.col_box(k, xf * box.get_center(), box.size * xf.basis.get_scale() * Vector3(0.85, 1.0, 0.85), xf.basis.orthonormalized())


## A kit box standing on the site's local plane: centre local (x, z), `y0` metres over the site's base height (`into`: a kit of its own).
static func _box(d: Dictionary, key: String, x: float, y0: float, z: float, size: Vector3, yaw_add := 0.0, solid := true, into: OssKit = null) -> void:
	var L: RefCounted = d.L
	var at: Vector3 = d.at
	var w := at + Basis(Vector3.UP, float(d.yaw)) * Vector3(x, 0.0, z)
	var k: OssKit = L.k if into == null else into
	k.box(key, Vector3(w.x, at.y + y0 + size.y * 0.5, w.z), size, Basis(Vector3.UP, float(d.yaw) + yaw_add), solid, 1.0)


## Next page of the kind's pool, as a carrier at `mark`.
static func _page(d: Dictionary, mark: Vector3, kind := "tablet") -> void:
	var pool: Array = Texts.pages(String(d.kind))
	if pool.is_empty():
		return
	var i := int(d.page)
	d.page = i + 1
	var e: Array = pool[i % pool.size()]
	_text(d, "%s_p%d" % [String(d.id), i], kind, String(e[0]), String(e[1]), mark)


static func _text(d: Dictionary, tid: String, kind: String, title: String, body: String, mark: Vector3) -> void:
	var L: RefCounted = d.L
	var reg := String((d.host as Node).get_meta("region", "road"))
	LoreIndex.texts()[tid] = {"region": reg, "kind": kind, "title": title, "text": body}
	L.scrap(tid, mark, mark + Vector3.UP * 0.2)


## A small coloured light and, for the far ones, its night row (group night_signal: LightSignatures draws it from afar).
static func _light(d: Dictionary, p: Vector3, col: Color, e: float, r: float, rk: int, gain: float, signal_row := true) -> void:
	if lights >= LIGHT_CAP:
		return
	lights += 1
	var L: RefCounted = d.L
	var holder: Node3D = L.holder
	var l := OmniLight3D.new()
	l.name = "Light_%s_%d" % [String(d.id), lights]
	l.light_color = col
	l.omni_range = r
	l.light_energy = e
	l.shadow_enabled = false
	l.set_meta(&"light_class", "fill")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.0})
	holder.add_child(l)
	l.global_position = p
	LightPolicy.apply_fade(l)
	LightPolicy.apply_illumination(l)
	l.shadow_enabled = false
	Interiors.Flicker.auto(l)
	if signal_row:
		var n := Node3D.new()
		n.name = "Signal_%s_%d" % [String(d.id), lights]
		n.set_meta("sig_kind", rk)
		n.set_meta("sig_gain", gain)
		holder.add_child(n)
		n.global_position = p
		n.add_to_group(&"night_signal")


## A chest by its own save id at `p` (the ground there), made now.
static func _chest(d: Dictionary, tag: String, tier: String, p: Vector3, yaw_add: float, loot: Dictionary) -> Node3D:
	var host: Node3D = d.host
	var c: Node3D = ChestScript.new()
	c.name = "Chest_%s_%s" % [String(d.id), tag]
	c.set("chest_id", "%s_%s" % [String(d.id), tag])
	c.set("tier", tier)
	c.set("loot", loot.duplicate())
	host.add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.UP, float(d.yaw) + yaw_add), p + Vector3.UP * 0.12)
	return c


## A guard camp (the spawner plants it with the Realm's camps) `z` m toward the entrance.
static func _pack(d: Dictionary, z: float, kinds: Array, r := 2.6) -> void:
	var p := _p(d, 0.0, z)
	ExploreCamps.camps.append({"at": Vector3(p.x, 60.0, p.z), "kinds": kinds, "probe": 0.0, "r": r})


static func _roster(d: Dictionary, n := 3) -> Array:
	var base: Array = ROSTER.get(String(d.biome), ROSTER.heath)
	var out: Array = []
	for i in n:
		out.append(base[i % base.size()])
	return out


## An elite that wakes when the wanderer comes within `r` (an Area3D: the engine tells us; nothing ticks).
static func _elite(d: Dictionary, kind: String, title: String, x: float, z: float, r := 26.0, hp_min := 0) -> void:
	var host: Node3D = d.host
	var spawn := _p(d, x, z)
	var a := Area3D.new()
	a.name = "Guard_" + String(d.id)
	a.collision_layer = 0
	a.collision_mask = Layers.PLAYER
	a.monitorable = false
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	cs.shape = sp
	a.add_child(cs)
	host.add_child(a)
	a.global_position = (d.at as Vector3) + Vector3.UP * 1.0
	a.body_entered.connect(_on_guard.bind(a, String(d.id), kind, title, spawn, hp_min))


static func _on_guard(body: Node, a: Area3D, id: String, kind: String, title: String, spawn: Vector3, hp_min: int) -> void:
	if not body.is_in_group(Groups.PLAYER) or a.has_meta("woke"):
		return
	a.set_meta("woke", true)
	if SState.has("elites", id):
		return
	_wake.bind(a, id, kind, title, spawn, hp_min).call_deferred()


static func _wake(a: Area3D, id: String, kind: String, title: String, spawn: Vector3, hp_min: int) -> void:
	if not is_instance_valid(a) or not a.is_inside_tree():
		return
	var host := a.get_parent().get_parent()
	var en := SecretsKit.spawn_elite(host, kind, spawn, title, hp_min)
	en.set_meta("secret_elite", id)            # the secrets director pays its bounty and marks it slain
	SecretsKit.fx_dust(spawn, Color(0.3, 0.3, 0.32, 0.8), 40)
	SState.toast("%s rises." % title)


# --- the kinds --------------------------------------------------------------------------------------

## A ruined watchtower: three broken walls, a timber floor on posts and a stair of blocks up its open side; a chest and a lit
## cresset on the roof (the far signal: a warm star on the heath).
static func _tower(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	var H := 4.4
	_wall(d, -3.0, -3.0, 3.0, -3.0, 3.6, 0.5)
	_wall(d, -3.0, -3.0, -3.0, 3.0, 3.2, 0.45)
	_wall(d, -3.0, 3.0, -1.0, 3.0, 2.8, 0.55)
	_wall(d, 1.2, 3.0, 3.0, 3.0, 2.2, 0.7)
	for sx: float in [-2.2, 2.2]:
		for sz: float in [-2.2, 2.2]:
			_box(d, "wood_big", sx, -0.6, sz, Vector3(0.4, H + 0.6, 0.4))
	_box(d, "wood_big", 0.0, H - 0.25, 0.0, Vector3(5.6, 0.25, 5.6))
	_box(d, "lore_tstone", 0.0, H, -2.7, Vector3(5.6, 0.7, 0.3))
	_box(d, "lore_tstone", -2.7, H, 0.0, Vector3(0.3, 0.7, 5.4))
	for i in 10:                                                     # the stair: 10 blocks of 0.44, down the east side, grounded on the low side
		var top := 0.44 * float(i + 1)
		_box(d, "lore_tstone", 4.2, -1.0, 2.4 - 0.62 * float(i), Vector3(1.4, top + 1.0, 0.62))
	_box(d, "lore_tstone", 3.1, -1.0, -3.4, Vector3(3.2, H + 1.0, 1.4))      # the landing, one step to the roof's edge
	var top_y := (d.at as Vector3).y + H
	_chest(d, "roof", "iron", _flat(d, -1.6, -1.6) + Vector3.UP * top_y, 0.4, {"grave_ash": 12, "grave_iron": 2})
	var cres := _flat(d, 1.7, -1.9) + Vector3.UP * (top_y + 0.2)
	_box(d, "iron", 1.7, H, -1.9, Vector3(0.7, 0.5, 0.7), 0.0, false)               # the fire basket (a modelled cresset on a roof is on the Blender list)
	_light(d, cres + Vector3.UP * 0.8, AMBER, 1.7, 11.0, Reg.Kind.TOWER, 0.95)
	_light(d, cres + Vector3.UP * 1.6, AMBER.lerp(Color.WHITE, 0.2), 0.8, 20.0, Reg.Kind.TOWER, 0.5, false)
	_page(d, _flat(d, 0.4, -2.0) + Vector3.UP * (top_y + 0.9))
	var lec: Vector3 = L.lectern(_p(d, -3.6, 1.5), float(d.yaw) + 1.0, "lore_tstone", true)
	_page(d, lec)
	L.rubble(L.p, _p(d, 0.0, 4.5), 2.4, 8, "lore_tstone", false)
	if rng.randf() < 0.6:
		_pack(d, 9.0, _roster(d, 2), 2.0)


## The XZ part of a site-local offset as a world vector with y 0 (a roof's own height is added by the caller).
static func _flat(d: Dictionary, x: float, z: float) -> Vector3:
	var w := (d.at as Vector3) + Basis(Vector3.UP, float(d.yaw)) * Vector3(x, 0.0, z)
	return Vector3(w.x, 0.0, w.z)


## A collapsed chapel: broken nave, an altar, fallen saint, a grave row outside and a vault behind the apse with a chest.
## The sexton who locked it wakes when the wanderer comes in.
static func _chantry(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	_wall(d, -3.0, -6.0, -3.0, 5.0, 4.6, 0.55)
	_wall(d, 3.0, -6.0, 3.0, 5.0, 4.0, 0.65)
	_wall(d, -3.0, -6.0, 3.0, -6.0, 5.2, 0.4)
	_wall(d, -3.0, 5.0, -1.4, 5.0, 3.0, 0.5)
	_wall(d, 1.4, 5.0, 3.0, 5.0, 2.4, 0.6)
	_box(d, "lore_tstone", 0.0, 0.0, -4.6, Vector3(2.2, 1.0, 0.9))
	L.fallen_saint(_p(d, 0.8, 0.5), float(d.yaw) + 0.4, rng.randi_range(0, 3), true)
	L.rubble(L.p, _p(d, 0.0, 1.5), 3.4, 14, "lore_tstone", false)
	var lec: Vector3 = L.lectern(_p(d, -1.4, -3.4), float(d.yaw) + 0.2, "lore_tstone", true)
	_page(d, lec)
	# the vault behind the apse: a low stone room (door gap toward the nave side is the apse itself: it was walled from inside)
	_box(d, "lore_tstone", 0.0, 0.0, -9.6, Vector3(4.6, 2.2, 0.5))
	_box(d, "lore_tstone", 2.2, 0.0, -8.0, Vector3(0.5, 2.2, 3.2))
	_box(d, "lore_tstone", -2.2, 0.0, -8.9, Vector3(0.5, 2.2, 1.2))              # the west wall has the door: a 1.4 m gap at z -7.6
	_box(d, "lore_tstone", -2.2, 0.0, -6.7, Vector3(0.5, 2.2, 0.4))
	_box(d, "lore_tstone", 0.0, 2.2, -8.0, Vector3(5.0, 0.4, 3.6))
	_chest(d, "vault", "iron", _p(d, 0.0, -9.0), 0.0, {"grave_ash": 14, "relic_fragment": 2})
	_light(d, _p(d, 0.0, -8.0) + Vector3.UP * 1.3, Color(1.0, 0.8, 0.45), 1.0, 5.0, Reg.Kind.MYSTERY, 0.55)
	var dead: Array = Texts.DEAD
	for i in 3:                                                      # the graves of the choir, outside the west wall
		var e: Array = dead[(int(d.n) + i) % dead.size()]
		var hp: Vector3 = L.headstone(_p(d, -5.5, -2.0 + 2.6 * float(i)), float(d.yaw) + PI * 0.5, rng.randi() % 5, rng.randf_range(0.8, 1.1), Vector2.ZERO, "lore_tstone", true)
		if i == 0:
			_text(d, "%s_g%d" % [String(d.id), i], "grave", String(e[0]), String(e[1]), hp)
	_elite(d, "ossuant", "The Last Sexton", 0.0, -1.5, 24.0, 40)


## A hollowed or bandit camp: tents, a fire, a rack, a heap of loot with a chest, spikes and a stolen banner; a pack lives in it.
static func _camp_site(d: Dictionary) -> void:
	var rng: RandomNumberGenerator = d.rng
	_glb(d, "camp_tent.glb", -3.0, -2.0, 0.6, 1.0, true)
	_glb(d, "camp_tent.glb", 3.2, -2.6, -0.5, 1.0, true)
	_glb(d, "camp_stakes.glb", 0.0, 4.5, 0.0, 1.0, true)
	_glb(d, "camp_rack.glb", -4.2, 1.6, 1.4, 1.0, true)
	_glb(d, "camp_spit.glb", 0.0, 0.0, 0.0, 1.0, true)
	_glb(d, "camp_log.glb", 1.8, 1.3, 0.3, 1.0, true)
	_glb(d, "camp_log.glb", -1.7, 1.5, -0.2, 1.0, true)
	_glb(d, "camp_bedroll.glb", -2.4, -0.6, 0.9, 1.0, false)
	_glb(d, "firewood.glb", 2.4, -0.2, 0.3, 1.0, true)
	_glb(d, "sig_pikes.glb", 5.0, 3.0, 0.4, 1.0, true)
	_glb(d, "sig_helmet_cairn.glb", -5.0, 3.4, 0.0, 1.0, true)
	_glb(d, "crate_broken.glb", 4.4, -0.8, 0.8, 1.0, true)
	_glb(d, "sack_open.glb", -3.4, 2.4, 0.5, 1.0, false)
	var L: RefCounted = d.L
	L.scatter("lore_flag_b.glb", Transform3D(Basis(Vector3.UP, float(d.yaw)), _p(d, 0.0, -4.5)))
	_light(d, _p(d, 0.0, 0.0) + Vector3.UP * 0.6, AMBER.lerp(d.glow, 0.4), 1.3, 9.0, Reg.Kind.FIRE, 0.75)
	_chest(d, "hoard", "iron", _p(d, 3.2, -4.2), 0.2, {"grave_ash": 12, "grave_iron": 3, "relic_fragment": 1})
	_page(d, _p(d, -0.6, -3.4) + Vector3.UP * 0.7)
	_pack(d, 1.5, _roster(d, 4), 3.2)
	if rng.randf() < 0.5:
		_elite(d, "husk", "The Reaver Chief", 1.0, -3.0, 22.0, 50)


## A creature's den in the rock: boulders in a horseshoe, hides and bones, a tally cut in the stone, red eyes in the dark.
static func _lair(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	for i in 9:
		var a := PI * 0.1 + PI * 0.8 * float(i) / 8.0
		var p := _p(d, -cos(a) * 5.0, -sin(a) * 5.0)
		L.stone(L.k, p, Vector3(rng.randf_range(2.4, 3.8), rng.randf_range(2.2, 3.4), rng.randf_range(2.0, 3.2)), "lore_rock", true, 0.5)
	_glb(d, "camp_den.glb", 0.0, -3.0, 0.0, 1.0, true)
	_glb(d, "camp_hides.glb", -1.8, -1.4, 0.6, 1.0, false)
	_glb(d, "camp_hides.glb", 1.6, -0.8, -0.4, 1.0, false)
	_glb(d, "sig_helmet_cairn.glb", 0.6, -4.2, 0.2, 0.8, false)
	_glb(d, "sack_open.glb", -2.6, -2.2, 0.5, 0.9, false)
	L.rubble(L.p, _p(d, 0.0, 0.5), 3.0, 12, "lore_tstone", false)
	_light(d, _p(d, 0.0, -3.4) + Vector3.UP * 1.0, CRIMSON.lerp(Color(1.0, 0.3, 0.05), 0.5), 0.9, 6.0, Reg.Kind.MYSTERY, 0.55)
	_chest(d, "nest", "iron", _p(d, 1.4, -4.0), 0.5, {"grave_ash": 10, "ember_shard": 1, "relic_fragment": 1})
	_page(d, _p(d, -4.6, -1.0) + Vector3.UP * 0.9)
	_elite(d, "leaper" if str(d.biome) != "crag" else "husk", "The Den Alpha", 0.0, -2.0, 22.0, 45)


## A barrow in the heath: a mound of rubble and turf, a lintelled door sealed from within, cold braziers; a worn stone beside
## the door gives under the hand and opens the cairn's niche, where the chest is. The barrow's dead stand in the way.
static func _barrow(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var host: Node3D = d.host
	L.rubble(L.p, _p(d, 0.0, -3.5), 5.4, 36, "lore_moss", false)
	# the mound: two flanks, a back and a lid round a niche 2 x 2.6 m behind the door
	_box(d, "lore_moss", -2.25, 0.0, -4.0, Vector3(2.5, 2.2, 6.0))
	_box(d, "lore_moss", 2.25, 0.0, -4.0, Vector3(2.5, 2.2, 6.0))
	_box(d, "lore_moss", 0.0, 0.0, -5.3, Vector3(2.0, 2.2, 3.4))
	_box(d, "lore_moss", 0.0, 1.95, -2.3, Vector3(2.0, 0.25, 2.6))
	_box(d, "lore_tstone", -1.5, 0.0, -0.4, Vector3(0.7, 2.4, 0.9))
	_box(d, "lore_tstone", 1.5, 0.0, -0.4, Vector3(0.7, 2.4, 0.9))
	_box(d, "lore_tstone", 0.0, 2.4, -0.4, Vector3(3.8, 0.6, 1.0))
	var slab := Node3D.new()                 # the sealed door slab, a thing of its own: the worn stone takes it away
	slab.name = "DoorSlab"
	host.add_child(slab)
	var sk := OssKit.new()
	sk.keep_lanes = false
	_box(d, "lore_tstone", 0.0, 0.0, -0.9, Vector3(2.3, 2.3, 0.5), 0.0, true, sk)
	sk.commit(slab, "SlabBody")
	for sx: float in [-4.0, 4.0]:
		_glb(d, "lamp_cresset.glb", sx, 1.8, 0.0, 1.0, false)
		_light(d, _p(d, sx, 1.8) + Vector3.UP * 1.3, COLD, 1.1, 8.0, Reg.Kind.COLD, 0.7)
	var ws: Vector3 = _p(d, 2.6, 0.6) + Vector3.UP * 0.7
	_page(d, _p(d, -2.6, 0.5) + Vector3.UP * 0.8)
	var p1: Array = Texts.pages("barrow")
	var tid := "%s_worn" % String(d.id)
	var chest_at := _p(d, 0.0, -2.6)
	var done := [false]
	var self_d := d
	var open_cairn := func(_by: Node) -> void:
		if bool(done[0]) or not is_instance_valid(host):
			return
		done[0] = true
		SecretsKit.play("grind", ws, -3.0)
		SState.toast("Something gives, deep in the mound.")
		if is_instance_valid(slab):
			slab.queue_free()
		_chest(self_d, "niche", "iron", chest_at, 0.0, {"grave_ash": 14, "relic_fragment": 2})
		_light(self_d, chest_at + Vector3.UP * 1.0, COLD, 1.0, 6.0, Reg.Kind.COLD, 0.6, false)
	SecretsKit.touch(host, ws, "Press the worn stone", open_cairn, 2.0)
	if p1.size() > 1:
		var e: Array = p1[1]
		_text(d, tid, "tablet", String(e[0]), String(e[1]), ws)
	_pack(d, 7.0, ["ossuant", "ossuant", "quiller"], 2.8)


## Five menhirs in a ring, each cut with 1 to 5 notches; touched fewest first they wake and the ground gives up a chest.
## Wrong, and the circle goes quiet again. The capstone page says how.
static func _stones(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	var host: Node3D = d.host
	var notch: Array[int] = [1, 2, 3, 4, 5]
	for i in range(4, 0, -1):
		var j := rng.randi() % (i + 1)
		var t := notch[i]
		notch[i] = notch[j]
		notch[j] = t
	var state := {"next": 1, "done": false}
	var centre := _p(d, 0.0, 0.0)
	var chest_yaw := rng.randf() * TAU
	var self_d := d
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var sp := _p(d, cos(a) * 5.0, sin(a) * 5.0)
		L.rune_stone(sp, a + PI * 0.5, rng.randf_range(2.6, 3.4))
		_glb(d, "sig_fungus_ring.glb", cos(a) * 5.0, sin(a) * 5.0, 0.0, 1.0, false)
		var n: int = notch[i]
		var tp := sp + Vector3.UP * 1.2
		var touch_stone := func(_by: Node) -> void:
			if bool(state.done):
				return
			if n == int(state.next):
				state.next = n + 1
				SecretsKit.play("chime", tp, -5.0, 0.7 + 0.1 * float(n))
				_light(self_d, tp, VIOLET, 0.9, 5.0, Reg.Kind.MYSTERY, 0.7, false)
				if n == 5:
					state.done = true
					SState.toast("The circle wakes. The ground opens its hand.")
					SecretsKit.play("hum", centre, -3.0)
					_chest(self_d, "ring", "reliquary", centre, chest_yaw, {"grave_ash": 18, "relic_fragment": 3})
			else:
				state.next = 1
				SecretsKit.play("thud", tp, -6.0, 0.8)
				SState.toast("The stones go quiet.")
		SecretsKit.touch(host, tp, "Touch the stone  (%d notch%s)" % [n, "" if n == 1 else "es"], touch_stone, 2.0)
	var capstone := _p(d, 0.0, 0.0)
	L.rubble(L.p, capstone, 1.2, 5, "lore_moss", false)
	_page(d, _p(d, 0.0, 6.4) + Vector3.UP * 0.8)
	_page(d, _p(d, 0.8, 0.8) + Vector3.UP * 0.5)
	_light(d, centre + Vector3.UP * 2.6, VIOLET, 0.6, 9.0, Reg.Kind.MYSTERY, 0.8)


## A hull on the shore, a long way from the keel's own water: a lantern on a pole at the stern, nets and baskets, a chest in
## the lee. The lake's drowned came up with it.
static func _wreck(d: Dictionary) -> void:
	_glb(d, "sig_boat_hull.glb", 0.0, 0.0, 0.0, 1.0, true, 0.06)
	_glb(d, "sig_eel_basket.glb", 4.8, 2.0, 0.4, 1.0, true)
	_glb(d, "sig_fish_rack.glb", -5.0, 3.0, 1.2, 1.0, true)
	_glb(d, "barrel_tipped.glb", 3.4, -3.6, 0.8, 1.0, true)
	_glb(d, "sack_open.glb", -3.6, -2.6, 0.2, 1.0, false)
	_glb(d, "sig_lantern_pole.glb", -4.6, -3.6, 0.0, 1.2, true)
	_light(d, _p(d, -4.6, -3.6) + Vector3.UP * 3.0, CYAN.lerp(Color.WHITE, 0.15), 1.2, 9.0, Reg.Kind.MYSTERY, 0.85)
	_chest(d, "lee", "iron", _p(d, 3.8, 4.4), 0.7, {"grave_ash": 10, "relic_fragment": 1, "grave_iron": 1})
	_page(d, _p(d, 0.0, 4.2) + Vector3.UP * 0.7)
	_pack(d, 7.0, ["husk@drowned", "wretch@drowned", "spitter"], 2.8)


## A burned steading: charred walls, a chimney stump, a plough in the weeds, a scarecrow, a child's grave with a wreath; a pale
## light in the doorway that moves; the table-plank and the letters; a hatch held shut with a chain (the chest below).
static func _farm(d: Dictionary) -> void:
	var L: RefCounted = d.L
	_wall(d, -4.0, -3.0, 4.0, -3.0, 2.8, 0.55, "lore_char")
	_wall(d, -4.0, -3.0, -4.0, 3.0, 2.4, 0.6, "lore_char")
	_wall(d, 4.0, -3.0, 4.0, 3.0, 2.0, 0.7, "lore_char")
	_wall(d, -4.0, 3.0, -1.0, 3.0, 1.6, 0.8, "lore_char")
	_box(d, "lore_char", 3.2, 0.0, -2.4, Vector3(1.2, 4.4, 1.2))                # the chimney, last thing standing
	L.rubble(L.p, _p(d, 0.0, 0.0), 3.0, 14, "lore_char", false)
	_glb(d, "sig_plough.glb", -6.5, 5.0, 0.7, 1.0, true)
	_glb(d, "sig_haystack.glb", 7.0, -2.0, 0.0, 1.0, true)
	L.scarecrow(_p(d, 6.0, 5.0), float(d.yaw) + 3.1)
	_glb(d, "sig_wreath_stake.glb", -2.0, 6.5, 0.0, 1.0, false)
	L.headstone(_p(d, -2.0, 7.2), float(d.yaw) + PI, 1, 0.6, Vector2.ZERO, "lore_tstone", true)
	_box(d, "wood_big", 1.2, 0.0, 0.8, Vector3(1.8, 0.1, 1.2), 0.2, false)       # the cellar hatch's boards
	_chest(d, "cellar", "wood", _p(d, 1.2, 0.8), 0.2, {"grave_ash": 8, "relic_fragment": 2})
	_light(d, _p(d, 0.0, 3.0) + Vector3.UP * 1.5, Color(0.7, 0.95, 1.0), 0.7, 6.0, Reg.Kind.MYSTERY, 0.65)       # the ghost's doorway light
	for i in 3:
		_page(d, _p(d, -1.6 + 1.6 * float(i), -2.6 + 0.8 * float(i % 2)) + Vector3.UP * 0.6, "letter" if i == 0 else "plaque")
	_pack(d, 6.0, ["wretch", "wretch", "husk"], 2.2)


## A witch's hut: dry-stone walls under a bent roof beam, a cauldron on green fire, drying racks, a ring of cold fungus and
## a jar-lined shelf. She is not alone in there.
static func _witch(d: Dictionary) -> void:
	var L: RefCounted = d.L
	_wall(d, -3.0, -2.6, 3.0, -2.6, 2.2, 0.35)
	_wall(d, -3.0, -2.6, -3.0, 2.6, 2.0, 0.4)
	_wall(d, 3.0, -2.6, 3.0, 2.6, 2.0, 0.4)
	_wall(d, -3.0, 2.6, -0.9, 2.6, 2.0, 0.5)
	_wall(d, 0.9, 2.6, 3.0, 2.6, 1.8, 0.55)
	_box(d, "lore_thatch", 0.0, 2.1, -0.4, Vector3(6.6, 0.25, 3.4), 0.0, false)
	_glb(d, "sig_fungus_ring.glb", 0.0, 0.0, 0.0, 1.6, false)
	_glb(d, "camp_rack.glb", 5.2, 1.2, 1.6, 1.0, true)
	_glb(d, "barrel.glb", -2.2, -1.6, 0.0, 1.0, true)
	_glb(d, "camp_bedroll.glb", 2.0, -1.4, 0.4, 1.0, false)
	_glb(d, "sig_snare.glb", -5.6, 3.6, 0.8, 1.0, false)
	_glb(d, "sig_helmet_cairn.glb", 5.8, 4.4, 0.2, 0.8, false)
	_light(d, _p(d, 0.0, 0.0) + Vector3.UP * 0.9, GREEN, 1.4, 9.0, Reg.Kind.FIRE, 0.8)
	_chest(d, "shelf", "iron", _p(d, -2.2, -2.0), 0.0, {"grave_ash": 10, "ash_bloom": 2, "relic_fragment": 1})
	_page(d, _p(d, 0.0, 2.9) + Vector3.UP * 1.0)
	_page(d, _p(d, 2.4, -2.2) + Vector3.UP * 1.0)
	L.rubble(L.p, _p(d, 0.0, 5.0), 2.2, 6, "lore_moss", false)
	_elite(d, "wretch", "The Hedge-Witch", 0.0, -0.5, 20.0, 45)


## The ribs, spine and skull of something that fell here long ago: arches you can walk beneath, a chest within, and cold light
## in the sockets that shows from far off.
static func _bones(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	for i in 7:                                                      # the spine, a row of vertebrae along local z
		var z := -8.0 + 2.6 * float(i)
		_box(d, "bone", 0.0, 3.2, z, Vector3(0.9, 0.8, 1.3), rng.randf_range(-0.1, 0.1), false)
	for i in 6:                                                      # ribs: an arc of boxes each side, from the spine down to the ground
		var z := -6.5 + 2.6 * float(i)
		var big := 3.6 - 0.35 * absf(float(i) - 2.5)
		for sd: float in [-1.0, 1.0]:
			for s in 11:
				var a := PI * 0.5 * float(s) / 10.0
				_box(d, "bone", sd * sin(a) * big, 3.4 + cos(a) * big * 0.9 - big * 0.9, z, Vector3(0.5, 0.5, 0.5), 0.0, s >= 6)
	_box(d, "bone", 0.0, 0.0, 9.6, Vector3(3.6, 2.6, 4.6))            # the skull, big as a hut
	_box(d, "bone", 0.0, 0.0, 12.2, Vector3(2.6, 1.6, 2.0))
	for sx: float in [-0.9, 0.9]:
		_light(d, _p(d, sx, 11.8) + Vector3.UP * 2.0, CYAN.lerp(Color.WHITE, 0.2), 1.0, 7.0, Reg.Kind.MYSTERY, 0.9)
	L.rubble(L.p, _p(d, 0.0, -9.5), 2.4, 8, "lore_tstone", false)
	_chest(d, "ribcage", "iron", _p(d, 0.0, 0.8), 0.0, {"grave_ash": 12, "ember_shard": 1, "relic_fragment": 2})
	_page(d, _p(d, 2.0, -9.0) + Vector3.UP * 0.8)
	_pack(d, -12.0, ["burrower", "burrower", "crawler"], 2.2)


## A field of the old war: rows of graves, banners and spears, a ballista smashed where it stood, the commander's cairn with
## its plaque and chest; the dead stand the line.
static func _battlefield(d: Dictionary) -> void:
	var L: RefCounted = d.L
	var rng: RandomNumberGenerator = d.rng
	var dead: Array = Texts.DEAD
	for row in 2:
		for i in 6:
			var gp := _p(d, -9.0 + 3.2 * float(i), -4.0 + 4.0 * float(row))
			var hp: Vector3 = L.headstone(gp, float(d.yaw) + rng.randf_range(-0.2, 0.2), rng.randi() % 5, rng.randf_range(0.7, 1.1), Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.1, 0.1)), "lore_tstone", true)
			if row == 0 and i == 2:
				var e: Array = dead[(int(d.n) + i) % dead.size()]
				_text(d, "%s_g" % String(d.id), "grave", String(e[0]), String(e[1]), hp)
	for i in 5:
		var x := -10.0 + 5.0 * float(i)
		_glb(d, ["sig_pikes.glb", "sig_shield_pole.glb", "sig_helmet_cairn.glb"][i % 3], x, 6.5 + rng.randf_range(-0.6, 0.6), rng.randf_range(-0.3, 0.3), 1.0, true)
		L.scatter("lore_flag_a.glb" if i % 2 == 0 else "lore_flag2_a.glb", Transform3D(Basis(Vector3.UP, float(d.yaw) + 0.3 * float(i)), _p(d, x + 1.2, 8.0)))
	_glb(d, "sig_ballista.glb", 6.0, -8.5, 2.6, 1.0, true)
	L.cart(_p(d, -8.0, -9.0), float(d.yaw) + 0.4, true, "sacks")
	L.cairn(L.p, _p(d, 0.0, -9.5), 1.0)
	_box(d, "lore_tstone", 0.0, 0.0, -10.5, Vector3(1.6, 1.4, 1.0))
	_chest(d, "commander", "iron", _p(d, 1.6, -9.6), 0.0, {"grave_ash": 12, "grave_iron": 3, "relic_fragment": 1})
	_page(d, _p(d, 0.0, -9.8) + Vector3.UP * 1.0, "plaque")
	_page(d, _p(d, -4.0, 7.4) + Vector3.UP * 0.8, "plaque")
	for sx: float in [-10.0, 10.0]:
		_glb(d, "sig_signal_pole.glb", sx, 8.5, 0.0, 1.2, true)
		_light(d, _p(d, sx, 8.5) + Vector3.UP * 3.6, CRIMSON, 1.0, 8.0, Reg.Kind.FIRE, 0.7)
	_pack(d, 3.0, ["ossuant", "husk", "bulwark", "ossuant"], 4.0)
