extends RefCounted
## East Marches (docs/r37_expansion.md): the places of Stillwater, the Anchorholds, Saltmarket and the
## White Pans, built from the in-house GLBs of tools/blender/r37_east.py (art/models/r37e_*.glb: textured
## stone, timber, salt, plaster, slate and iron, with LODs where the thing is big) and their collision
## boxes (east_marches_boxes.gd, generated from the same numbers).
##
##   spire        The Lamplighters' Spire (Stillwater): a ~33 m beacon tower on the bluff at
##                RealmLayout.SPIRE_C. A stair inside climbs to the lamp room; the great lamp is DARK
##                until the wanderer lights it (pillar: warmth is earned), then a beacon is seen across
##                the Marches (a soft column + one fill light; the glow budget is untouched).
##   cells        The hermits' cells (Anchorholds): portals cut into the Crowns' face north of the raid
##                terrace, a timber walk before their doors with a stair at each end, the cliff chapel at the north-east.
##   anchorhold   The Anchoress's room: four hermits' cairns on the terrace (the lee of the Undertow),
##                the arena (BossArena, core/enemy/anchoress.gd), a boss beacon.
##   saltmarket   The salt-workers' hamlet: three houses, a drying shed, the trader's stall, barrels.
##                Its people walk nodes this file lays (hamlet(), called from village.gd).
##   saltworks    The salt-works (White Pans): the boiling hall, evaporation pans, three timber
##                derricks, heaps of salt. `crust`: the crystal crust, the Pans' secret's ground.
## Built by RealmPois (reserve: before the stamp and the flora; build: after the flora). No class_name.

const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const P := preload("res://core/world/realm/realm_pois.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Boxes := preload("res://core/world/realm/east_marches_boxes.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const State := preload("res://core/life/secrets/state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
const Works := preload("res://core/world/realm/realm_pois_east_works.gd")
const Saltmarket := preload("res://core/world/realm/realm_pois_east_saltmarket.gd")
const EastKit := preload("res://core/world/realm/east_works_kit.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const FoundBlocks := preload("res://core/world/realm/found_blocks.gd")
const M := "res://art/models/"
const SPIRE := M + "r37e_spire.glb"
const CELLS := M + "r37e_cells.glb"
const WORKS := M + "r37e_saltworks.glb"
const HAMLET := M + "r37e_hamlet.glb"
const ANCHORESS := "res://core/enemy/anchoress.gd"
const GROUND := 1

## id -> {at, search, half, rise, title, line, region}
const POIS := {
	"lamp_spire": {"at": Vector2(363.0, -7.5), "search": 8.0, "half": Vector2(5.0, 5.0), "rise": 6.0,      # the pad fits the bluff's flat top (r 8): a wider one levelled the bluff down to its foot
		"title": "The Lamplighters' Spire", "line": "the flame the Marches steered by", "region": "stillwater"},
	"saltmarket": {"at": Vector2(323.0, 127.5), "search": 0.0, "half": Vector2(21, 17), "rise": 6.0,
		"title": "Saltmarket", "line": "salt keeps meat, and keeps the hollowed off a threshold", "region": "saltmarket"},
	"saltworks": {"at": Vector2(348.0, 235.5), "search": 0.0, "half": Vector2(20, 22), "rise": 3.0,
		"title": "The Salt-Works", "line": "forty pans and nobody to rake them", "region": "saltpans"},
	"crust": {"at": Vector2(357.0, 301.5), "search": 8.0, "half": Vector2(8, 8), "rise": 2.0,
		"title": "The Crystal Crust", "line": "the white that grows back", "region": "saltpans"},
}

const LAMP_Y := 27.0 + 0.3 + 1.6        ## the great lamp's flame above the tower's base (r37_east.py: DECK, ly)
const HAMLET_FIRE := Vector2(327.0, 130.5)
const TERRACE_UP := 2.4                 ## the timber walk's height over the raid floor (one flight of Walk_Stair)

static var spots := {}
static var built: Array[String] = []
static var _meshes := {}
static var cairns: Array[Vector3] = []
static var lamp_node: Node3D = null


static func release() -> void:
	EastKit.release()
	Works.release()
	Saltmarket.release()
	_boxes_map.clear()
	_meshes.clear()
	lamp_node = null
	_crystal_mat = null
	_brine_mat = null


# --- reserve (RealmPois.reserve: before the stamp and the flora) ----------------------------------

static func reserve(root: Node, _skip: PackedStringArray) -> void:
	spots.clear()
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):
		if a == "--no-r37-east":
			return
	var space := (root as Node3D).get_world_3d().direct_space_state
	for id: String in POIS:
		var d: Dictionary = POIS[id]
		var half: Vector2 = d.half
		var pref: Vector2 = d.at
		var q := pref
		if float(d.search) > 0.0:
			q = LK.search_spot(space, pref, float(d.search), half, 1.2, float(d.rise), [], 2.0)
		if q == Vector2.INF:
			print("REALM_POI r37e skip %s: no clear ground near %s (%s)" % [id, pref, LK.blocker(Rect2(pref - half, half * 2.0), 1.2)])
			PlacementLog.skip("pois", id, Vector3(pref.x, 0, pref.y), "no clear ground")
			continue
		var rect := Rect2(q - half, half * 2.0)
		var lo := INF
		var hi := -INF
		for ix in 5:
			for iz in 5:
				var gy := RealmLayout.ground(space, rect.position.x + rect.size.x * ix * 0.25, rect.position.y + rect.size.y * iz * 0.25)
				lo = minf(lo, gy)
				hi = maxf(hi, gy)
		var cy := RealmLayout.ground(space, q.x, q.y)
		var face := _nearest_way(q)
		var to := face - q
		var yaw := atan2(to.x, to.y)
		var base := lo
		if id == "lamp_spire":
			yaw = 0.0            # the door faces the south spur, where the tower's stair comes up (it faced the nearest way, over the bluff's cliff)
			base = cy            # on the bluff's top: the lowest corner of the pad sat on its shoulder and sank the tower
		if id == "saltmarket" or id == "saltworks" or id == "crust":
			base = cy
			yaw = 0.0
			# a level pad (the hamlet's yard, the works' floor): cut and filled to the centre's height
			WorldLanes.register_terrace("poi_" + id, q, maxf(half.x, half.y), cy)
		elif id == "lamp_spire":
			# the tower stands on the bluff's crown (base = cy): the site cuts only what is above that, never down to
			# the pad's lowest corner (that dug a pit in the crown and left the door on a plinth over a ring of ridge)
			WorldLanes.register_site("poi_" + id, rect, cy + 0.05, cy)
		else:
			WorldLanes.register_site("poi_" + id, rect, lo + 0.05, lo)
		spots[id] = {"at": Vector3(q.x, base, q.y), "yaw": yaw, "rect": rect, "lo": lo, "hi": hi}
		if id == "lamp_spire":
			var fl := _spire_flight(space, spots[id])
			WorldLanes.register_flight("poi_spire_stair", fl[0], fl[1], 2.6)
	if spots.has("saltworks"):
		Works.reserve(space)
		for f: Dictionary in PAN_FIELDS:
			var fr: Rect2 = f.rect
			var fy := RealmLayout.ground(space, fr.get_center().x, fr.get_center().y)
			WorldLanes.register_site("poi_" + String(f.id), fr, fy + 0.05, fy + 60.0)       # flora and camps keep out; the land is not cut
		var pi := 0
		for sp: Dictionary in _pan_spots():
			var pq: Vector2 = sp.at
			if RealmLayout.path_dist(pq) < 5.0:
				continue
			pi += 1
			WorldLanes.register_terrace("poi_pan_%d" % pi, pq, 4.2, RealmLayout.ground(space, pq.x, pq.y))       # a level bed under each pan
	if spots.has("saltmarket"):
		Saltmarket.reserve()
	if spots.has("lamp_spire"):
		Flora.tree_clear.append([Vector2((spots.lamp_spire.at as Vector3).x, (spots.lamp_spire.at as Vector3).z), 20.0])
	# the Anchoress's cairns and the walk are built on the raid floor (reserved by RealmBosses)
	# her hermits' cells stand in the rock past it: the edge's cliffs and the trees keep off them (24 Dec: a cliff face stood over two)
	var raid := RealmLayout.raid("anchorhold")
	if not raid.is_empty():
		var rc: Vector2 = raid.c
		var rf := Vector3(rc.x, float(raid.y), rc.y)
		for i in CELLS_AT.size():
			var c := _ledge(space, rf, raid, deg_to_rad(CELLS_AT[i]), rf.y + TERRACE_UP - 0.1)
			WorldLanes.register_zone("poi_anchor_cell_%d" % i, Vector2(c.x, c.z), 4.2, c.y + 0.05, c.y + 60.0, ["raid_anchorhold", "nchorhold"])
	print("REALM_POI r37e reserved %s" % [spots.keys()])


static func _nearest_way(q: Vector2) -> Vector2:
	var best := q + Vector2(0, 1)
	var bd := INF
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var ab: Vector2 = (pts[i + 1] as Vector2) - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var c := a + ab * t
			if c.distance_to(q) < bd:
				bd = c.distance_to(q)
				best = c
	return best


# --- build (after the flora) ------------------------------------------------------------------------

static func build(holder: Node3D) -> void:
	built.clear()
	if OS.is_debug_build() and "--no-r37-east" in OS.get_cmdline_user_args():
		return
	LK.ensure_mats()
	var space := holder.get_world_3d().direct_space_state
	for id: String in spots:
		var s: Dictionary = spots[id]
		var d: Dictionary = POIS[id]
		var host := Node3D.new()
		host.name = "Poi_" + id
		host.set_meta("site", "poi_" + id)
		holder.add_child(host)
		host.add_to_group(P.GROUP_POI)
		host.set_meta("poi", id)
		host.set_meta("title", d.title)
		host.set_meta("line", d.line)
		host.set_meta("region", d.region)
		host.set_meta("centre", s.at)
		host.set_meta("radius", (d.half as Vector2).length() + 4.0)
		host.set_meta("r37", true)
		match id:
			"lamp_spire": _spire(host, space, s)
			"saltmarket": _saltmarket(host, space, s)
			"saltworks": _saltworks(host, space, s)
			"crust": _crust(host, space, s)
		built.append(id)
		print("REALM_POI r37e %s at %s yaw %.0f" % [id, (s.at as Vector3).snapped(Vector3.ONE * 0.1), rad_to_deg(float(s.yaw))])
	_anchorholds(holder, space)


# --- shared pieces ------------------------------------------------------------------------------------

static func mesh(path: String, nm: String) -> Mesh:
	var key := path + "#" + nm
	if _meshes.has(key):
		return _meshes[key]
	var out: Mesh = null
	var ps := load(path) as PackedScene
	if ps:
		var inst := ps.instantiate()
		var mi := inst.find_child(nm, true, false) as MeshInstance3D
		if mi:
			out = mi.mesh
			if nm == "Salt_Heap":                       # (15 Dec, the visual audit 12: it wore the pans' cracked crust, flagstones round a mound)
				var heap := ShaderMaterial.new()
				heap.shader = load("res://world/realm/salt_heap.gdshader")
				out.surface_set_material(0, heap)
			# the art wave's textures are night values (the lore kit lifts them 1.1-1.5x): lift them here too
			for i in out.get_surface_count():
				var sm := out.surface_get_material(i) as StandardMaterial3D
				if sm != null and sm.albedo_texture != null:
					var m2 := sm.duplicate() as StandardMaterial3D
					m2.albedo_color = Color(1.2, 1.3, 1.45) if sm.resource_name == "plaster" else Color(1.55, 1.5, 1.45)
					# The hamlet's slate (tavern_slate, mean value 24 of 255) and beams (25) stayed black under the moon even
					# lifted 1.55x (a flat black roof slab): they take the west kit's slate and timber albedo (value 71 and 86)
					if sm.resource_name == "slate":
						m2.albedo_texture = load("res://art/textures/r37_slate_albedo.png")
						m2.albedo_color = Color(0.95, 0.95, 1.0)
					elif sm.resource_name == "timber":
						m2.albedo_texture = load("res://art/textures/r37_timber_albedo.png")
						m2.albedo_color = Color(1.1, 1.08, 1.05)
					out.surface_set_material(i, m2)
		inst.free()
	_meshes[key] = out
	return out


## One piece of a kit GLB at `xf`; `lod` = [begin, end] visibility range (0 = open) with a fade.
static func piece(host: Node3D, path: String, nm: String, xf: Transform3D, lod := Vector2(0, 0), shadows := true, lit_windows := false) -> MeshInstance3D:
	var m := mesh(path, nm)
	if m == null:
		push_warning("r37e: no mesh %s in %s" % [nm, path])
		return null
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if lod != Vector2.ZERO:
		mi.visibility_range_begin = lod.x
		mi.visibility_range_begin_margin = lod.x * 0.12 if lod.x > 0.0 else 0.0
		mi.visibility_range_end = lod.y
		mi.visibility_range_end_margin = lod.y * 0.12 if lod.y > 0.0 else 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	host.add_child(mi)
	mi.global_transform = xf
	if lit_windows:
		for i in m.get_surface_count():
			var sm2 := m.surface_get_material(i)
			if sm2 != null and sm2.resource_name == "window_glass":
				mi.set_surface_override_material(i, _window_mat())
				Interiors.pane_lights(mi, i, Color(1.0, 0.58, 0.24))        # the warm cone out of each pane
	return mi


## A lit window: the Realm's one lit glass (lit_glass.gd; it was a flat emissive of its own).
static func _window_mat() -> ShaderMaterial:
	return LitGlass.mat("window")


## Collision from a generated box table (rows [c, size, quaternion]) placed by `xf`.
static func cols(host: Node3D, name: String, rows: Array, xf: Transform3D) -> void:
	var k := OssKit.new()
	k.keep_lanes = false
	for r: Array in rows:
		var b := Basis(Quaternion(float(r[6]), float(r[7]), float(r[8]), float(r[9])))
		LK.col_box(k, xf * Vector3(float(r[0]), float(r[1]), float(r[2])), Vector3(float(r[3]), float(r[4]), float(r[5])) * xf.basis.get_scale(), xf.basis.orthonormalized() * b)
	k.commit(host, name)


## A flight's collision: a thin box laid along lo -> hi.
static func ramps(host: Node3D, name: String, rows: Array, xf: Transform3D) -> void:
	var k := OssKit.new()
	k.keep_lanes = false
	for r: Array in rows:
		var lo := xf * Vector3(float(r[0]), float(r[1]), float(r[2]))
		var hi := xf * Vector3(float(r[3]), float(r[4]), float(r[5]))
		var d := hi - lo
		var b := Basis.looking_at(d.normalized(), Vector3.UP)
		LK.col_box(k, (lo + hi) * 0.5 - b.y * 0.12, Vector3(float(r[6]), 0.24, d.length()), b)
	k.commit(host, name)


static var _boxes_map: Dictionary = {}


static func _tbl(name: String) -> Array:
	if _boxes_map.is_empty():
		_boxes_map = (Boxes as Script).get_script_constant_map()
	return _boxes_map.get(name, []) as Array


static func _smoke(host: Node3D, at: Vector3, col: Color, count := 8) -> void:
	var smoke := Vfx.emitter(col, {"count": count, "life": 4.5, "speed": Vector2(0.2, 0.5), "size": 0.9, "gravity": 0.15, "radius": 0.6, "additive": false, "damping": 0.2})
	host.add_child(smoke)
	smoke.global_position = at
	smoke.emitting = true


static func _xf(s: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(s.yaw)), s.at)


static func _gy(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


static func _glow_mat(e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.6, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.58, 0.22)
	m.emission_energy_multiplier = e
	m.roughness = 0.3
	return m


## The great lamp's glass while it is dark: sooted and cold, a gloss that catches the moon (the model's own pane read as
## a flat grey sheet across the lamp room)
static func _dark_glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.07, 0.065, 0.06)
	m.metallic = 0.35
	m.roughness = 0.12
	m.metallic_specular = 0.8
	m.rim_enabled = true
	m.rim = 0.25
	return m


# --- The Lamplighters' Spire -------------------------------------------------------------------------

const SPIRE_STAIR_RUN := 14.0           ## the stair's run down the south spur from the door's steps
const SPIRE_STAIR_W := 2.6


## The stair from the door's steps (the plinth's footing, local z 7.2) down the bluff's south spur to the foot of the bluff:
## [foot, head] in world space, the head at the footing's top, the foot set into the ground. The bluff stands 8 m over the
## land on every side but this spur, and the door once faced the cliff (the way in hung over a drop).
static func _spire_flight(space: PhysicsDirectSpaceState3D, s: Dictionary) -> Array[Vector3]:
	var xf := _xf(s)
	var hi := xf * Vector3(0.0, 0.0, 7.2)
	hi.y = xf.origin.y + 0.06
	var fwd := xf.basis * Vector3(0.0, 0.0, 1.0)
	var lo := hi + fwd * SPIRE_STAIR_RUN + Vector3(0.9, 0.0, 0.0)
	var gl := INF
	for o: Vector2 in [Vector2.ZERO, Vector2(1.2, 0.0), Vector2(-1.2, 0.0), Vector2(0.0, 1.5), Vector2(0.0, 3.0)]:
		gl = minf(gl, _gy(space, lo.x + o.x, lo.z + o.y))
	lo.y = gl - 0.1
	return [lo, hi]


static func _spire_stair(host: Node3D, space: PhysicsDirectSpaceState3D, s: Dictionary) -> void:
	var fl := _spire_flight(space, s)
	var lo := fl[0]
	var hi := fl[1]
	var k := OssKit.new()
	k.keep_lanes = false
	var base := lo.y - 0.6
	for i in 9:
		var q := lo.lerp(hi, float(i) / 8.0)
		base = minf(base, _gy(space, q.x, q.z) - 0.6)
	var steps := maxi(8, int(ceilf((hi.y - lo.y) / 0.33)))
	k.stairs("stone", lo, hi, SPIRE_STAIR_W, steps, base)
	# low cheek walls the length of the flight, so the stair reads cut into the spur
	var d := Vector3(hi.x - lo.x, 0.0, hi.z - lo.z)
	var dir := d.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var b := Basis(side, Vector3.UP, dir)
	for sd: float in [-1.0, 1.0]:
		for j in 6:
			var t0 := float(j) / 6.0
			var t1 := float(j + 1) / 6.0
			var a := lo.lerp(hi, (t0 + t1) * 0.5)
			var ytop := a.y + 0.75
			var ybot := minf(lo.lerp(hi, t0).y, lo.lerp(hi, t1).y) - 1.2
			var c := a + side * (sd * (SPIRE_STAIR_W * 0.5 + 0.3))
			k.box("stone", Vector3(c.x, (ytop + ybot) * 0.5, c.z), Vector3(0.5, ytop - ybot, d.length() / 6.0 + 0.05), b, true, 0.88)
	k.commit(host, "SpireStairBody")



static func _spire(host: Node3D, space: PhysicsDirectSpaceState3D, s: Dictionary) -> void:
	var xf := _xf(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37101
	# a plinth of the bluff's own rock round the foot: the tower never floats on a slope
	var lod0 := piece(host, SPIRE, "Spire_LOD0", xf, Vector2(0, 115))
	piece(host, SPIRE, "Spire_LOD1", xf, Vector2(95, 320), false)
	var far_m := mesh(SPIRE, "Spire_Far")
	if far_m != null:
		FarDetail.register(host, far_m, xf, 290.0, null, false)
	cols(host, "SpireBody", _tbl("SPIRE_BOXES"), xf)
	ramps(host, "SpireStair", _tbl("SPIRE_RAMPS"), xf)
	Interiors.add("lamp_spire", xf * Vector3(0, 7.0, 0), xf.basis.get_euler().y, Vector3(2.5, 7.0, 2.5), false)       # a cold stair, its candles warm
	for ly: float in [1.6, 5.4, 9.2]:
		Interiors.light(host, "SpireCandles", xf * Vector3(0, ly, 1.6), Interiors.CANDLE, 1.3, 5.5, false, 0.1)
	_plinth(host, space, xf)
	_spire_stair(host, space, s)
	# rock heaped at the foot, round the three sides the door is not on
	for i in 7:
		var a := float(i) / 7.0 * TAU + rng.randf() * 0.4
		var q := Vector3(cos(a) * 8.6, 0.0, sin(a) * 8.6)          # clear of the slab and its plinth (their edge is 5.2 m out, a rock 1.5 m wide)
		if q.z > 0.0 and absf(q.x) < 7.0:
			continue
		var w := xf * q
		w.y = _gy(space, w.x, w.z) - 0.45
		P._rock(host, w, Vector3(2.2, 1.6, 2.0) * rng.randf_range(0.8, 1.3), "granite", 20 + i, rng.randf() * TAU)
	# the great lamp: dark until the wanderer lights it
	var lamp_at := xf * Vector3(0, LAMP_Y - 0.7, 0)
	var state := {"lit": State.has("open", "spire_lamp")}
	var glass_mat := _glow_mat(3.2)
	var dark_mat := _dark_glass()
	var flame := MeshInstance3D.new()
	flame.name = "LampFlame"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.5, 2.2)
	flame.mesh = qm
	flame.material_override = Kit.shader_mat("glint")
	flame.set_instance_shader_parameter(&"tint", Color(1.0, 0.72, 0.4))
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(flame)
	flame.global_position = lamp_at + Vector3(0, 0.6, 0)
	var light := P._light(host, lamp_at + Vector3(0, 0.8, 0), Color(1.0, 0.68, 0.36), 2.6, 42.0)
	var bh: Array = [null]
	var apply := func(animate: bool) -> void:
		var on: bool = state.lit
		flame.visible = on
		light.visible = on
		if lod0 != null:
			for i in lod0.mesh.get_surface_count():
				var sm := lod0.mesh.surface_get_material(i)
				if sm != null and sm.resource_name == "lamp_glass":
					lod0.set_surface_override_material(i, glass_mat if on else dark_mat)
		if on and bh[0] == null:
			var b: Variant = Wayfinding.beacon(host, xf * Vector3(0, 0, 0), "", Color(1.0, 0.74, 0.4), 70.0, 0.5, LAMP_Y + 6.0, true, 110.0)
			if b is Node:
				bh[0] = b
				(b as Node).name = "Beacon_spire_lamp"
		if on and animate:
			Kit.play("chime", lamp_at, -2.0, 0.7)
			Kit.fx_sparks(lamp_at + Vector3.UP * 0.8, Color(1.6, 0.9, 0.4))
	apply.call(false)
	var t := Kit.touch(host, lamp_at + Vector3(0, 0.2, 1.1), "", func(_by: Node) -> void:
		if bool(state.lit):
			return
		state.lit = true
		State.mark("open", "spire_lamp")
		State.toast("The wick takes. The Lamplighters' lamp is lit again, for the first time in nine winters.")
		State.banner("the Spire is lit", "The Lamplighters' Spire")
		apply.call(true), 2.6)
	t.name = "LampSwitch"
	t.set("prompt_fn", func() -> String: return "" if bool(state.lit) else "Light the great lamp")
	lamp_node = t
	# the writing in it: the door, the keeper's log on the stair, the lamp's plate
	P._lore(host, "r37e_spire_door", xf * Vector3(2.4, 1.4, 4.6), xf * Vector3(1.3, 1.7, 4.2))
	P._lore(host, "r37e_spire_log", xf * Vector3(1.4, 2.0, 2.2))
	P._lore(host, "r37e_spire_plate", xf * Vector3(-1.3, LAMP_Y - 0.5, 1.9))
	P._grapple(host, xf * Vector3(0.0, 28.4, 4.25), xf * Vector3(0.0, 28.4, 3.0))
	P._perch(host, xf * Vector3(0.0, 28.3, 4.0), xf.basis.z, 26.0)
	host.set_meta("route", [xf * Vector3(0, 0.7, 6.0), xf * Vector3(0, 1.2, 3.2), xf * Vector3(-1.95, 1.2, 1.95), xf * Vector3(1.95, 27.0, -1.95), xf * Vector3(1.0, 27.0, 2.0)] as Array[Vector3])
	host.set_meta("walk", [true, true, true, true, true])
	host.set_meta("approach", xf * Vector3(0, 0.0, 7.5))


const PLINTH_CELL := 1.04
const PLINTH_BURY := 1.6

## The tower's slab (10.4 m square) and its steps were modelled on a level top and the bluff falls away
## under their edges: a column of dressed stone is built under each cell of the footprint down to its lowest
## ground (and well below, into it), so the base meets the land on every side, however it falls.
static func _plinth(host: Node3D, space: PhysicsDirectSpaceState3D, xf: Transform3D) -> void:
	var k := P._gk(space)
	k.keep_lanes = false
	var cells: Array = []             # [centre x, centre z, size x, size z] in the tower's frame
	var half := 5.2
	var n := roundi(half * 2.0 / PLINTH_CELL)
	for ix in n:
		for iz in n:
			cells.append([-half + (float(ix) + 0.5) * PLINTH_CELL, -half + (float(iz) + 0.5) * PLINTH_CELL, PLINTH_CELL, PLINTH_CELL,
				ix == 0 or iz == 0 or ix == n - 1 or iz == n - 1])
	for sx: float in [-1.2, 0.0, 1.2]:          # the steps in front of the door
		cells.append([sx, half + 1.0, 1.2, 2.0, true])
	var stack: Array = []                       # the footing's look: [cell centre (world), bottom y, top y, on the rim] (stacked blocks below)
	k.visual = false                            # the cells' boxes are the colliders only (polish, 20 Nov): the look is found_block.glb
	for c: Array in cells:
		var lo := INF
		var cx: float = c[0]
		var cz: float = c[1]
		var hx: float = float(c[2]) * 0.5
		var hz: float = float(c[3]) * 0.5
		for dx: float in [-1.0, 0.0, 1.0]:
			for dz: float in [-1.0, 0.0, 1.0]:
				var w := xf * Vector3(cx + dx * hx, 0.0, cz + dz * hz)
				lo = minf(lo, _gy(space, w.x, w.z))
		var top := xf.origin.y + 0.06
		if lo > xf.origin.y - 0.05:
			continue
		var bottom := lo - PLINTH_BURY
		var mid := xf * Vector3(cx, 0.0, cz)
		mid.y = (top + bottom) * 0.5
		k.box("stone", mid, Vector3(float(c[2]) + 0.02, top - bottom, float(c[3]) + 0.02), xf.basis, true, 1.0)
		stack.append([mid, bottom, top, bool(c[4]), Vector2(float(c[2]), float(c[3]))])
	k.visual = true
	# where the footing stands tall over the falling ground: a string course under the slab's edge and stepped buttresses
	# every third cell, so the base reads as built up to the tower and not as a bare block
	var top_y := xf.origin.y + 0.06
	for ix in n:
		for iz in n:
			var cx := -half + (float(ix) + 0.5) * PLINTH_CELL
			var cz := -half + (float(iz) + 0.5) * PLINTH_CELL
			var nrm := Vector2.ZERO
			if cx > half - 0.6:
				nrm = Vector2(1, 0)
			elif cx < -half + 0.6:
				nrm = Vector2(-1, 0)
			elif cz > half - 0.6:
				nrm = Vector2(0, 1)
			elif cz < -half + 0.6:
				nrm = Vector2(0, -1)
			if nrm == Vector2.ZERO or (nrm.y > 0.0 and absf(cx) < 2.6):
				continue                      # the door's side keeps its steps clear
			var out_c := xf * Vector3(cx + nrm.x * 0.5, 0.0, cz + nrm.y * 0.5)
			var lo2 := _gy(space, out_c.x, out_c.z)
			var depth := top_y - lo2
			if depth < 1.2:
				continue
			var along := Vector3(PLINTH_CELL + 0.02, 0.0, 0.0) if nrm.x == 0.0 else Vector3(0.0, 0.0, PLINTH_CELL + 0.02)
			var thick := Vector3(0.0, 0.0, 0.3) if nrm.x == 0.0 else Vector3(0.3, 0.0, 0.0)
			var course := xf * Vector3(cx + nrm.x * 0.62, 0.0, cz + nrm.y * 0.62)
			course.y = top_y - 0.25
			k.box("stone", course, Vector3(along.x + thick.x, 0.4, along.z + thick.z), xf.basis, true, 1.0)
			if (ix + iz) % 3 != 0:
				continue
			for step in 2:
				var proj := 0.95 - 0.45 * float(step)
				var hgt := (top_y - 0.55 - float(step) * 1.1) - (lo2 - PLINTH_BURY)
				var bc := xf * Vector3(cx + nrm.x * (0.5 * PLINTH_CELL + proj * 0.5 - 0.3), 0.0, cz + nrm.y * (0.5 * PLINTH_CELL + proj * 0.5 - 0.3))
				bc.y = (lo2 - PLINTH_BURY) + hgt * 0.5
				var bw := 1.1 - 0.2 * float(step)
				var bs := Vector3(proj, hgt, bw) if nrm.x != 0.0 else Vector3(bw, hgt, proj)
				k.box("stone", bc, bs, xf.basis, true, 1.0)
	var holder := Node3D.new()
	holder.name = "SpirePlinth"
	host.add_child(holder)
	holder.global_transform = Transform3D.IDENTITY
	k.commit(holder, "Body")
	FoundBlocks.build(holder, xf, stack)
	# the same stone as the tower above it, a shade paler: it stands in the tower's shadow
	var lit := (OssKit.mat("stone") as StandardMaterial3D).duplicate() as StandardMaterial3D
	lit.albedo_color = lit.albedo_color * 1.8
	for c in holder.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = lit


# --- The hamlet ---------------------------------------------------------------------------------------

## The hamlet: realm_pois_east_saltmarket.gd (the plan is scale_pilot.gd's, at World-of-Warcraft proportions).
static func _saltmarket(host: Node3D, space: PhysicsDirectSpaceState3D, s: Dictionary) -> void:
	Saltmarket.build(host, space, s.at)


## Called by village.gd (after the outposts): the hamlet's walking nodes, anchors and edges. Returns true if laid.
static func hamlet(v: Node3D, space: PhysicsDirectSpaceState3D, node_xz: Dictionary, edges: Array) -> bool:
	if not spots.has("saltmarket") or (OS.is_debug_build() and "--no-r37-east" in OS.get_cmdline_user_args()):
		return false
	return Saltmarket.hamlet(v, space, node_xz, edges)


# --- The pan fields (the White Pans, east of the works) -------------------------------------------------

const DoubledPois := preload("res://core/world/realm/realm_pois_doubled_realm.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
## Two fields of evaporation pans, north and south of the works (east of x 219: the star-fall wonder owns the west flat).
const PAN_FIELDS := [
	{"id": "pans_a", "rect": Rect2(325.5, 187.4, 31.0, 14.2), "rows": [190.7, 198.3]},      # a stone channel runs down the gap between the rows (realm_pois_east_works.gd)
	{"id": "pans_b", "rect": Rect2(325.5, 258.6, 31.0, 13.2), "rows": [261.4, 269.0]},
]
const PAN_XS := [328.5, 336.8, 345.1, 353.4]

const BRINE_SHADER := """
shader_type spatial;
uniform float dry = 0.0;
uniform float seed = 0.0;
vec2 h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p + seed) * 43758.5453);
}
float h(vec2 p) { return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
vec2 vor(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float d1 = 8.0; float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + h2(i + g) - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return vec2(sqrt(d1), sqrt(d2));
}
void fragment() {
	vec2 p = UV * vec2(6.3, 4.4);
	vec2 q = p - vec2(3.15, 2.2);
	float edge = min(3.15 - abs(q.x), 2.2 - abs(q.y));
	float rag = (n(p * 2.2) - 0.5) * 1.1 + (n(p * 7.0) - 0.5) * 0.3;
	float reach = 0.22 + dry * dry * 3.9;
	float crust = 1.0 - smoothstep(reach - 0.07, reach + 0.07, edge - rag * (0.35 + dry * 0.5));
	float raft = step(0.82, n(p * 1.6 + seed)) * (1.0 - dry) * smoothstep(0.5, 0.9, edge);
	crust = max(crust, raft);
	vec2 v = vor(p * 1.15);
	float crack = 1.0 - smoothstep(0.0, 0.06, v.y - v.x);
	float grain = n(p * 13.0);
	vec3 salt = mix(vec3(0.66, 0.68, 0.7), vec3(0.95, 0.96, 0.97), grain) * (1.0 - 0.45 * crack * smoothstep(0.0, 0.5, dry + 0.35));
	// murky brine with a skin of salt film drifting on it (near-black, three wet pans read as holes from above; map audit)
	vec3 brine = vec3(0.075, 0.1, 0.1) + vec3(0.12, 0.12, 0.12) * smoothstep(0.62, 0.9, n(p * 3.1 + seed * 0.3)) * (1.0 - dry);
	ALBEDO = mix(brine, salt, crust);
	ROUGHNESS = mix(0.02, 0.85, crust);
	SPECULAR = mix(1.0, 0.2, crust);
}
"""
static var _brine_mat: ShaderMaterial = null


## A pan's surface: pale crust broken by open brine, over the model's flat white slab.
const PAN_DRY := [0.0, 0.55, 0.0, 1.0, 0.3, 0.0, 0.85, 0.5]       ## pan to pan: wet and dark, half-crusted, dry and white


static func _brine(host: Node3D, at: Vector3, yaw: float, idx: int) -> void:
	if _brine_mat == null:
		var sh := Shader.new()
		sh.code = BRINE_SHADER
		_brine_mat = ShaderMaterial.new()
		_brine_mat.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.3, 4.4)
	var mi := MeshInstance3D.new()
	mi.name = "Brine"
	mi.mesh = pm
	var m := _brine_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("seed", float(idx) * 3.7)
	m.set_shader_parameter("dry", float(PAN_DRY[idx % PAN_DRY.size()]))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 200.0
	host.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.165, 0))


## The new pans' places (deterministic, with a little disorder: nothing laid on a grid).
static func _pan_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 37311
	for f: Dictionary in PAN_FIELDS:
		var ri := 0
		for rz: float in f.rows:
			for i in PAN_XS.size():
				var jx := rng.randf_range(-0.2, 0.2)
				var jz := rng.randf_range(-0.1, 0.1)
				var yaw := rng.randf_range(-0.025, 0.025)
				if rng.randf() < 0.1:
					continue                  # a pan not laid, a gap in the row
				out.append({"at": Vector2(float(PAN_XS[i]) + jx + float(ri) * 0.7, rz + jz), "yaw": yaw, "field": String(f.id)})
			ri += 1
	return out


static func _pan_fields(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37321
	var n_pans := 0
	for sp: Dictionary in _pan_spots():
		var q: Vector2 = sp.at
		if RealmLayout.path_dist(q) < 5.0:
			continue
		var p := Vector3(q.x, _gy(space, q.x, q.y) - 0.04, q.y)
		var px := Transform3D(Basis(Vector3.UP, float(sp.yaw)), p)
		piece(host, WORKS, "Pan_Unit", px, Vector2(0, 150), false)
		cols(host, "PanBody", _tbl("PAN_BOXES"), px)
		_brine(host, p, float(sp.yaw), 4 + n_pans)
		n_pans += 1
		# a rake left in some of them, leant on the rim
		if rng.randf() < 0.45:
			_rake(host, space, p, float(sp.yaw), rng)
	print("REALM_POI r37e pans: %d new pans" % n_pans)


## A rake leant on the pan's near rim: a pole and a toothed head.
static func _rake(host: Node3D, space: PhysicsDirectSpaceState3D, pan: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var k := P._gk(space)
	k.keep_lanes = false
	var b := Basis(Vector3.UP, yaw + rng.randf_range(-0.5, 0.5))
	var base := pan + Basis(Vector3.UP, yaw) * Vector3(rng.randf_range(-2.0, 2.0), 0.0, 2.75)
	base.y = _gy(space, base.x, base.z)
	var lean := 0.42
	var top := base + b * Vector3(0.0, cos(lean) * 1.9, -sin(lean) * 1.9)
	DoubledPois._cyl(k, "wood", base + Vector3(0, 0.02, 0), top, 0.035, 0.03)
	var head := base + b * Vector3(0.0, 0.14, 0.0)
	k.box("wood", head, Vector3(0.62, 0.05, 0.07), b, false, 0.8)
	for i in 5:
		k.box("iron", head + b * Vector3(-0.24 + 0.12 * float(i), -0.1, 0.0), Vector3(0.025, 0.2, 0.025), b, false, 0.8)
	k.commit(host, "Rake")


## Salt drifted against the March Wall's east foot: low wide heaps along its length (the Pans' wind piles it there).
static func _drifts(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37331
	var z := 194.0
	var n := 0
	while z < 237.0:
		var wx := RealmMarch.wall_x(1, z)
		var q := Vector2(wx + rng.randf_range(4.0, 6.0), z + rng.randf_range(-2.0, 2.0))
		z += rng.randf_range(4.2, 6.5)
		if RealmLayout.path_dist(q) < 3.0 or not WorldLanes.site_at(q, 2.0).is_empty():
			continue
		var gq := _gy(space, q.x, q.y)
		var sx := rng.randf_range(1.6, 2.6)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, rng.randf_range(0.45, 0.7), sx * rng.randf_range(0.7, 1.1))), Vector3(q.x, gq - 0.05, q.y))
		piece(host, WORKS, "Salt_Heap", xf, Vector2(0, 180))
		n += 1
	print("REALM_POI r37e pans: %d wall drifts" % n)


# --- The salt-works ---------------------------------------------------------------------------------

## The works (realm_pois_east_works.gd) and the two fields of pans.
static func _saltworks(host: Node3D, space: PhysicsDirectSpaceState3D, s: Dictionary) -> void:
	var meta := Works.build(host, space)
	s["derricks"] = meta.derricks
	spots["saltworks"] = s
	host.set_meta("derricks", meta.derricks)
	host.set_meta("approach", meta.approach)
	_pan_fields(host, space)
	_drifts(host, space)


static func _crust(host: Node3D, space: PhysicsDirectSpaceState3D, s: Dictionary) -> void:
	var c: Vector3 = s.at
	var rng := RandomNumberGenerator.new()
	rng.seed = 37401
	var hatch := Vector2(c.x + 3.4, c.z - 3.8)           # the Brine-Clerk's vault (site_east_marches.gd _vault): its lid slides 2 m east
	for i in 15:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 7.0
		var q := Vector3(c.x + cos(a) * r, 0, c.z + sin(a) * r)
		q.y = _gy(space, q.x, q.z) - 0.05
		var big := i == 0
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * (2.6 if big else rng.randf_range(0.7, 1.5))), q if not big else Vector3(c.x, _gy(space, c.x, c.z) - 0.05, c.z))
		if not big and minf(hatch.distance_to(Vector2(q.x, q.z)), (hatch + Vector2(2.0, 0.2)).distance_to(Vector2(q.x, q.z))) < 2.4:
			continue
		var cmi := piece(host, WORKS, "Crystal_A" if i % 2 == 0 else "Crystal_B", xf, Vector2(0, 190))
		if cmi != null:
			cmi.material_override = _crystal(cmi.mesh)
			# every crystal stops the wanderer, at its own drawn box (its footprint pulled in to the spires' core): only the big one and
			# those within 3 m had a fixed 0.9 m box, and he walked into the rest (1 Dec, the outdoor scan's NOCOL: 1,168 of 1,297 faces)
			var cb := cmi.mesh.get_aabb()
			var k := P._gk(space)
			k.keep_lanes = false
			LK.col_box(k, xf * cb.get_center(), cb.size * xf.basis.get_scale() * Vector3(0.7, 1.0, 0.7), xf.basis.orthonormalized())
			k.commit(host, "CrystalBody")
			PropSolids.trimesh(cmi, "CrystalSpires", null, Layers.PROPS)      # (and the spires' own triangles: he tucked in between them, 1 Dec)
	P._lore(host, "r37e_crust_slate", Vector3(c.x - 5.0, _gy(space, c.x - 5.0, c.z + 3.0) + 0.9, c.z + 3.0))


## The crust's crystals (VIS-9, 30 Nov): they took the works' "salt" material, whose albedo texture averages 0.79 (sRGB; 0.59 linear,
## near snow) on faces standing up into the moon, so the Crystal Crust read 3-5x the Realm's level, pale lilac and day-lit
## (ground/crystals_hi_g.png: median 61-66 against 2-27 elsewhere). Here the same textures at 0.5 x the albedo (0.4 sRGB, ~0.15
## linear, the pale end of the land's range), a glossier face (roughness 0.45 x the ORM's 0.71) and more specular, so their light
## is the moon's glint along the edges rather than the whole face; anisotropic filtering and a gentler normal for the fine grain
## that shimmered (moire) on the thin columns. One material for every crystal.
static var _crystal_mat: Material = null


static func _crystal(m: Mesh) -> Material:
	if _crystal_mat != null:
		return _crystal_mat
	var src: Material = m.surface_get_material(0) if m != null and m.get_surface_count() > 0 else null
	var sm := src as StandardMaterial3D
	if sm == null:
		return src                                  # not the imported StandardMaterial3D: keep the model's own
	var c := sm.duplicate() as StandardMaterial3D
	c.albedo_color = sm.albedo_color * Color(0.5, 0.5, 0.52)
	c.roughness = 0.45
	c.metallic_specular = 0.7
	c.normal_scale = minf(sm.normal_scale, 0.6)
	c.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_crystal_mat = c
	return c


# --- The Anchorholds ----------------------------------------------------------------------------------

static func _anchorholds(holder: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var raid := RealmLayout.raid("anchorhold")
	if raid.is_empty():
		return
	var rc: Vector2 = raid.c
	var ry := float(raid.y)
	var C := Vector3(rc.x, ry, rc.y)
	var host := Node3D.new()
	host.name = "Poi_anchorholds"
	host.set_meta("site", "poi_anchorholds")
	holder.add_child(host)
	host.add_to_group(P.GROUP_POI)
	host.set_meta("poi", "anchorholds")
	host.set_meta("title", "The Anchorholds")
	host.set_meta("line", "walled in to pray the sky still")
	host.set_meta("region", "anchorholds")
	host.set_meta("centre", C)
	host.set_meta("radius", float(raid.r) + 14.0)
	host.set_meta("r37", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37501
	# the floor's true height (the raid terrace is levelled to ry; read it back)
	var fy := _gy(space, C.x, C.z)
	C.y = fy
	# the cairns: four hermits' stones in the floor (the lee of the Undertow); the room carries them
	var room := Node3D.new()
	room.name = "AnchorholdRoom"
	host.add_child(room)
	cairns.clear()
	var k := P._gk(space)
	k.keep_lanes = false
	k.visual = false                      # the cairns' look is a modelled glb (anchor_cairn.glb, tools/blender/wonder_hermit.py); the kit's blocks keep the lee
	for i in 4:
		var a := deg_to_rad(45.0 + 90.0 * float(i)) + 0.18
		var q := Vector3(C.x + cos(a) * 9.6 * 1.6, 0, C.z + sin(a) * 9.6)      # (18 Nov: stretched east-west with the terrace)
		q.y = _gy(space, q.x, q.z)
		cairns.append(q)
		var yaw := a
		for j in 5:
			var w := 2.3 - 0.36 * float(j)
			k.box("stone", q + Vector3(rng.randf_range(-0.08, 0.08), 0.35 + 0.62 * float(j), rng.randf_range(-0.08, 0.08)), Vector3(w, 0.62, w * 0.9),
				Basis(Vector3.UP, yaw + rng.randf_range(-0.3, 0.3)), true, 0.8)
		WestKit.place(room, "anchor_cairn.glb", Transform3D(Basis(Vector3.UP, yaw), q + Vector3.DOWN * 0.04))
	k.commit(room, "CairnBody")
	room.set_meta("cairns", cairns.duplicate())
	# the cliff: portals cut into its face, the timber walk before them, the chapel at the north-east
	var cells := _cells(host, space, C, raid)
	_chapel(host, space, C, float(raid.r))
	# the boss: the arena on the floor, its beacon, the room, what it leaves
	var script := load(ANCHORESS) as GDScript
	var arena := BossArena.make(host, "r37_anchoress", "The Anchoress", C, float(raid.get("rx", raid.r)) - 1.0, script, C + _toward(C, raid.gate) * 7.0 + Vector3(0, 0.1, 0))   # rises on the entry axis
	arena.depth_scale = float(raid.r) / float(raid.get("rx", raid.r))      # (18 Nov) the terrace an ellipse along the cliff
	# (30 Nov: audit EN-4) the terrace is open at both ends and its skirt walkable in places, so no single mouth can be
	# gated: a ring of veils in her lantern's amber shuts the whole floor while she fights (BossArena.RingWard)
	arena.enclose(Color(0.85, 0.5, 0.2))
	arena.room = room
	arena.ceiling = 10.0
	arena.max_rise = 2.6
	arena.subtitle = "walled in to pray the sky still"
	arena.on_slain = func(fresh: bool) -> void:
		if fresh:
			Events.toast.emit("The chain goes slack. Somewhere in the rock a cell door swings open, and stays open.")
	var bc: Variant = Wayfinding.beacon(host, C, "r37_anchoress", Color(1.0, 0.66, 0.36), 46.0, 0.4, 14.0, false, 260.0)
	if bc is Node:
		(bc as Node).name = "Beacon_r37_anchoress"
	# a chest on a cell's sill, a page at the gate
	var gate: Vector2 = raid.gate
	var gy := _gy(space, gate.x, gate.y)
	P._lore(host, "r37e_anchor_gate", Vector3(gate.x + 1.6, gy + 1.0, gate.y + 0.6))
	var cx := cells[CELL_CHEST]
	DoubledPois._chest(host, "anchorhold_cell", cx * Vector3(0, 0.2, 0.62), cx.basis.get_euler().y, ["iron", {"grave_ash": 16, "relic_fragment": 1, "ember_shard": 1}])
	built.append("anchorholds")
	print("REALM_POI r37e anchorholds arena at %s r %.1f cairns %s" % [C.snapped(Vector3.ONE * 0.1), float(raid.r) - 1.0, cairns.size()])


## Unit vector on the ground from the arena's centre toward its gate (the way the wanderer walks in).
static func _toward(c: Vector3, gate: Vector2) -> Vector3:
	var d := Vector3(gate.x - c.x, 0.0, gate.y - c.z)
	return d.normalized() if d.length() > 0.5 else Vector3(0, 0, 1)


## Raycast the face at `y` from inside the floor outward along `ang` (radians, xz): [point, outward normal] or [].
static func _face(space: PhysicsDirectSpaceState3D, C: Vector3, ang: float, y: float, r0: float) -> Array:
	var dir := Vector3(cos(ang), 0, sin(ang))
	var from := Vector3(C.x, y, C.z) + dir * r0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 26.0, GROUND))
	if not hit.is_empty():
		var n: Vector3 = hit.normal
		n.y = 0.0
		if n.length() < 0.2:
			n = -dir
		return [hit.position as Vector3, n.normalized()]
	# the terrace's collider may not be in the physics space yet (built this frame): march the designed
	# landform (RealmLayout.macro_height, which carries the raid floor) to where it climbs past `y`
	var r := r0
	while r < r0 + 26.0:
		var p := C + dir * r
		if RealmLayout.macro_height(p.x, p.z) > y:
			var gx := RealmLayout.macro_height(p.x + 1.0, p.z) - RealmLayout.macro_height(p.x - 1.0, p.z)
			var gz := RealmLayout.macro_height(p.x, p.z + 1.0) - RealmLayout.macro_height(p.x, p.z - 1.0)
			var n2 := Vector3(-gx, 0.0, -gz)
			if n2.length() < 0.05:
				n2 = -dir
			return [Vector3(p.x, y, p.z), n2.normalized()]
		r += 0.5
	return []


## Where the rock climbs to height `y` on bearing `a`, going out from the terrace's rim.
static func _ledge(space: PhysicsDirectSpaceState3D, C: Vector3, raid: Dictionary, a: float, y: float) -> Vector3:
	var r := 1.0 / sqrt(pow(cos(a) / float(raid.get("rx", raid.r)), 2.0) + pow(sin(a) / float(raid.r), 2.0))
	var end := r + 26.0
	for step: float in [1.0, 0.25]:
		while r < end and _gy(space, C.x + cos(a) * r, C.z + sin(a) * r) < y:
			r += step
		r -= 1.0 if step == 1.0 else 0.0
	return Vector3(C.x + cos(a) * r, y, C.z + sin(a) * r)


## The way out of the rock there (unit, level).
static func _ledge_out(space: PhysicsDirectSpaceState3D, C: Vector3, raid: Dictionary, a: float, y: float) -> Vector3:
	return (_ledge(space, C, raid, a + 0.07, y) - _ledge(space, C, raid, a - 0.07, y)).normalized().cross(Vector3.UP)


## A walk piece's frame at `at`: x out over the floor, z along the rock.
static func _along(at: Vector3, out: Vector3) -> Transform3D:
	return Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), at)


const CELLS_AT := [-128.0, -113.0, -98.0, -83.0, -68.0]      ## the cells' bearings on the north face (degrees), west to east, clear of the chapel at -40
const CELL_CHEST := 3                                        ## the cell with the chest on its sill

## The cells and the timber walk before their doors. The rock begins 8-10 m past the terrace's rim and rises as a slope: one row of
## cells stands where it reaches the walk's height, and the walk follows that line on its posts, a bay before each door and a
## stair down to the floor from a landing at each end. (Until 23 Dec there were two rows, which met on the slope and stood in one
## another, and the walk ran a circle over the boss's floor that touched neither.) Returns the cells' frames.
static func _cells(host: Node3D, space: PhysicsDirectSpaceState3D, C: Vector3, raid: Dictionary) -> Array[Transform3D]:
	var deck := C.y + TERRACE_UP
	var k := P._gk(space)
	k.keep_lanes = false
	var cells: Array[Transform3D] = []
	var ends: Array = []                       # each bay's two ends, west first
	for i in CELLS_AT.size():
		var a := deg_to_rad(CELLS_AT[i])
		var out := _ledge_out(space, C, raid, a, deck - 0.1)
		var at := _ledge(space, C, raid, a, deck - 0.1) - out * 0.18      # the door's plane where the land meets the sill
		at.y = deck
		var xf := Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), at)
		cells.append(xf)
		var slit := i == 2
		PropSolids.trimesh(piece(host, CELLS, "Cell_Slit" if slit else "Cell_Portal", xf, Vector2(0, 160)), "CellSolid", null, Layers.PROPS)   # (the slit had no body, the portal's boxes missed its jambs: 1 Dec)
		if not slit:
			cols(host, "CellBody", _tbl("CELL_PORTAL_BOXES"), xf)
		k.box("stone", xf * Vector3(0, -0.55, 0.25 if slit else 0.45), Vector3(1.1 if slit else 2.9, 1.1, 0.66 if slit else 1.0), xf.basis, true, 0.8)
		var bay := _along(at + out * 1.8, out)
		_walk_piece(host, space, k, "Walk_Span" if slit else "Walk_Bay", bay)
		ends.append([bay * Vector3(0, 0, 1.5), bay * Vector3(0, 0, -1.5)])
	P._lore(host, "r37e_cell_scratch", cells[1] * Vector3(-0.9, 1.2, 1.5), cells[1] * Vector3(-1.15, 2.0, 0.85))
	P._lore(host, "r37e_cell_ledger", cells[4] * Vector3(0.9, 1.2, 1.5), cells[4] * Vector3(0.4, 1.3, 0.3))
	print("REALM_POI r37e cells: %d portals/slits" % cells.size())
	var spans := 0
	for i in ends.size() - 1:
		var from: Vector3 = ends[i][1]
		var to: Vector3 = ends[i + 1][0]
		var n := maxi(1, ceili(from.distance_to(to) / 3.6))
		var prev := from
		for j in range(1, n + 1):
			var a := deg_to_rad(lerpf(CELLS_AT[i], CELLS_AT[i + 1], float(j) / float(n)))
			var next := to
			if j < n:
				next = _ledge(space, C, raid, a, deck - 0.1) + _ledge_out(space, C, raid, a, deck - 0.1) * 1.62
				next.y = deck
			var t := _along((prev + next) * 0.5, (next - prev).normalized().cross(Vector3.UP))
			t.basis.z *= prev.distance_to(next) / 3.0
			_walk_piece(host, space, k, "Walk_Span", t)
			if i == 1 and j == 1:
				P._lore(host, "r37e_walk_plate", t * Vector3(0.3, 1.0, 0.0), t * Vector3(0.8, 1.05, 0.0))
			prev = next
			spans += 1
	# a landing past the last bay at each end, open to the front, and the stair down from it
	for e: Array in [[ends[0][0], ends[0][1]], [ends[-1][1], ends[-1][0]]]:
		var dir := ((e[0] as Vector3) - (e[1] as Vector3)).normalized()
		var mid := (e[0] as Vector3) + dir * 1.5
		var out := dir.cross(Vector3.UP)
		if out.dot(C - mid) < 0.0:
			out = -out
		_walk_piece(host, space, k, "Walk_Bay", _along(mid, -out))            # (its rail to the rock)
		var sxf := Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), mid + out * 2.8 + Vector3.DOWN * TERRACE_UP)
		piece(host, CELLS, "Walk_Stair", sxf, Vector2(0, 150))
		ramps(host, "WalkStair", _tbl("WALK_STAIR_RAMPS"), sxf)
		cols(host, "WalkStairRails", _tbl("WALK_STAIR_BOXES"), sxf)
	k.commit(host, "WalkPosts")
	print("REALM_POI r37e walk: %d spans between %d cells" % [spans, cells.size()])
	return cells


## One piece of the walk, its collision and the two posts it stands on.
static func _walk_piece(host: Node3D, space: PhysicsDirectSpaceState3D, k: OssKit, nm: String, xf: Transform3D) -> void:
	piece(host, CELLS, nm, xf, Vector2(0, 150))
	cols(host, "WalkBody", _tbl(nm.to_upper() + "_BOXES"), xf)
	for sx: float in [-0.7, 0.7]:
		var top := xf * Vector3(sx, -0.14, 0.0)
		var foot := _gy(space, top.x, top.z) - 0.25
		k.box("wood", Vector3(top.x, (top.y + foot) * 0.5, top.z), Vector3(0.22, top.y - foot, 0.22), xf.basis.orthonormalized(), true, 0.7)


## The chapel at the north-east, its face to the arena: it is let into the rock's foot, so its plinth stands a metre and a half over
## the turf before it and a flight of steps climbs to the door.
static func _chapel(host: Node3D, space: PhysicsDirectSpaceState3D, C: Vector3, r: float) -> void:
	var cf := _face(space, C, deg_to_rad(-40.0), C.y + 2.0, r - 8.0)
	if cf.is_empty():
		return
	var cn: Vector3 = cf[1]
	var cp: Vector3 = cf[0] + cn * 0.7
	cp.y = _gy(space, cp.x, cp.z)
	var cxf := Transform3D(Basis(Vector3.UP, atan2(cn.x, cn.z)), cp)
	print("REALM_POI r37e chapel at %s" % [cxf.origin.snapped(Vector3.ONE * 0.1)])
	piece(host, CELLS, "Chapel_Front", cxf, Vector2(0, 260))
	FarDetail.register(host, FarDetail.hull(AABB(Vector3(-4.0, 0.0, -1.0), Vector3(8.0, 9.5, 2.0)), 0.3), cxf, 250.0, null, false)
	cols(host, "ChapelBody", _tbl("CHAPEL_BOXES"), cxf)
	var head := cxf * Vector3(0, 0.4, 1.9)                      # the plinth's top, at its front edge
	var foot := head
	for _i in 3:                                                # (the ground falls away as the flight runs out)
		foot = head + cn * (head.y - foot.y) * 1.3
		foot.y = _gy(space, foot.x, foot.z)
	if head.y - foot.y > 0.45:
		var k := P._gk(space)
		k.keep_lanes = false
		k.stairs("stone", foot, head, 3.4, ceili((head.y - foot.y) / 0.3))
		k.commit(host, "ChapelSteps")
	P._lore(host, "r37e_chapel_lintel", cxf * Vector3(0.8, 1.5, 1.5), cxf * Vector3(0, 4.7, 0.85))
	P._light(host, cxf * Vector3(0, 2.4, 1.6), Color(1.0, 0.7, 0.4), 0.7, 7.0)
