extends RefCounted
## Shared builder for RealmLore's landmarks (no class_name: preload by path). One LoreKit per
## landmark: a holder node (meta "site", so StoneBodies leaves it alone and audits count it as a
## site's own), two OssKits (`k` architecture, always drawn; `p` small props, visibility-ranged),
## the ground sampler, site registration, inscriptions and the shared light budget.
## Everything is world space; holders sit at the origin.

const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const LoreDB := preload("res://core/world/realm/lore_db.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const LA := preload("res://core/world/realm/lore/lore_assets.gd")
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd")
const Barrels := preload("res://core/world/realm/lore/lore_barrels.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const T := "res://art/textures/"
const UNIT_BOULDER := Vector3(1.0, 0.8, 0.9)     ## shared RockKit boulders, scaled per stone
const UNIT_SLAB := Vector3(0.6, 1.2, 0.25)
const MAX_LIGHTS := 12
const PROP_RANGE := 70.0           ## small props fade out past this
const PROP_CELL := 64.0            ## stone models are batched into one MultiMesh per (model, set) per cell this wide
const TALL_RANGE := 120.0          ## waystones, steles, saints and walls read from far
const FAR_MODELS := ["waystone", "stele", "saint", "plinth", "wall"]

static var lights_used := 0
static var draws_total := 0                     ## mesh + multimesh instances added (all landmarks)
static var scraps: Array[String] = []           ## lore ids placed
static var cold_lamps: Array[Vector3] = []      ## the glass points of the road's standing lanterns, for the lamps module to kindle (facing in cold_yaws)
static var cold_yaws: Array[float] = []
static var site_names: Array[String] = []       ## sites this module registered
static var landmarks: Array[Dictionary] = []    ## {name, at, sites} for the report/test
static var _rockkit: GDScript = null
static var _rk_checked := false
static var _pool: Dictionary = {}                ## small organic meshes shared by every landmark


## Drop the engine resources held in static vars (called when the night is torn down): statics
## outlive the renderer at quit ("RID allocations leaked at exit"). Rebuilt on next use.
static func release() -> void:
	_pool.clear()
	StoneProps.release()

var holder: Node3D
var k: OssKit = GroundedKit.new()          ## standing boxes reach the ground on the low side of a slope (grounded_kit.gd)
var p: OssKit = GroundedKit.new()
var space: PhysicsDirectSpaceState3D
var rng := RandomNumberGenerator.new()
var my_sites: Array[String] = []
var _rocks: Dictionary = {}        ## RockKit mesh -> [[Transform3D, collide], ...] (MultiMeshes at finish)
var _mb: Dictionary = {}           ## material key -> LA.MB (UV-mapped quads: carved panels)
var _uvm: Dictionary = {}          ## material key -> SurfaceTool (appended UV meshes: thatch, slates)
var _uv_props: Dictionary = {}     ## material keys drawn as props (visibility-ranged)
var _props: Array = []             ## [glb file, Transform3D] stone models, drawn as MultiMeshes at finish
var _barrels: Array[Transform3D] = []   ## upright barrels: the modelled one, in group final_seat (set on the ground as the terrain settle leaves it)
var _plain: Array = []             ## [centre, normal, w, h, cell]: unlit carvings, unless letters() claims the face


static func begin(parent: Node, node_name: String, seed_n: int) -> RefCounted:
	ensure_mats()
	var lk: RefCounted = (load("res://core/world/realm/lore/lore_kit.gd") as GDScript).new()
	var h := Node3D.new()
	h.name = node_name
	h.set_meta("site", node_name.to_snake_case())
	parent.add_child(h)
	lk.set("holder", h)
	lk.set("space", h.get_world_3d().direct_space_state)
	(lk.get("rng") as RandomNumberGenerator).seed = seed_n
	for kk: String in ["k", "p"]:
		(lk.get(kk) as OssKit).keep_lanes = false
		(lk.get(kk) as GroundedKit).ground = GroundSeat.fast_fn()
	return lk


static func reset() -> void:
	lights_used = 0
	draws_total = 0
	scraps.clear()
	cold_lamps.clear()
	cold_yaws.clear()
	site_names.clear()
	landmarks.clear()


# --- materials ------------------------------------------------------------------------------

## Extra materials, registered into OssKit's cache under "lore_*" keys so OssKit.commit() finds them.
static func ensure_mats() -> void:
	if OssKit._mats.has("lore_statue"):
		return
	# weathered stone (lore_assets STONE_SHADER): moss on the tops, damp at the foot, streaks
	OssKit._mats["lore_statue"] = LA.stone("oss_statue", 0.55, Color(0.9, 0.88, 0.86), 0.32, 0.25, 0.7)
	OssKit._mats["lore_moss"] = LA.stone("rockkit", 0.42, Color(1.0, 1.05, 0.92), 0.95, 0.7, 0.4)
	OssKit._mats["lore_rock"] = LA.stone("rockkit", 0.36, Color(1.05, 1.02, 0.98), 0.3, 0.3, 0.4)
	# hewn ruin stone (oss_hewn: strata, pits, cracks; oss_ruin for coursed rubble) - the old oss_statue read as smooth pale blocks
	OssKit._mats["lore_tstone"] = LA.stone("oss_hewn", 0.5, Color(0.98, 0.95, 0.92), 0.45, 0.45, 0.6)
	OssKit._mats["lore_rubble"] = LA.stone("oss_ruin", 0.4, Color(1.12, 1.06, 1.0), 0.45, 0.5, 0.6)
	OssKit._mats["lore_tslate"] = LA.stone("oss_slate", 0.5, Color(1.7, 1.72, 1.8), 0.55, 0.0, 0.25)
	OssKit._mats["lore_plaster"] = LA.stone("oss_plaster", 0.5, Color(0.8, 0.77, 0.7), 0.0, 0.55, 0.8)
	OssKit._mats["lore_ashlar"] = LA.stone("oss_ashlar", 0.32, Color(0.96, 0.93, 0.9), 0.5, 0.5, 0.65)
	OssKit._mats["lore_slates"] = LA.stone("oss_slate", 1.3, Color(1.0, 1.02, 1.08), 0.5, 0.0, 0.0)
	OssKit._mats["lore_carve"] = LA.carve(false)
	OssKit._mats["lore_carve_cold"] = LA.carve(true)
	OssKit._mats["lore_carve_plain"] = LA.carve_plain()
	OssKit._mats["lore_thatch_uv"] = LA.thatch()
	OssKit._mats["lore_earth"] = _tri_mat("ground", 0.3, Color(0.6, 0.62, 0.54))
	OssKit._mats["lore_soil"] = _tri_mat("ground", 0.6, Color(0.36, 0.3, 0.26))
	OssKit._mats["lore_thatch"] = _tri_mat("bark", 0.9, Color(0.62, 0.52, 0.36))
	OssKit._mats["lore_char"] = _tri_mat("bark", 0.8, Color(0.17, 0.15, 0.14))
	OssKit._mats["lore_beam"] = _tri_mat("tavern_beam", 0.6, Color(1.5, 1.38, 1.25))
	# lamp ironwork: the realm's blackened metal (metallic, no sky to reflect) went black against the night; this keeps
	# its pitted grain and a cool rim so a cage, a band and a hat read as iron
	var li := (OssKit.mat("iron") as StandardMaterial3D).duplicate() as StandardMaterial3D
	li.albedo_color = Color(1.0, 0.97, 1.0)
	li.metallic = 0.2
	li.roughness = 0.55
	li.rim = 0.35
	OssKit._mats["lamp_iron"] = li
	var lw := (OssKit.mat("lore_beam") as StandardMaterial3D).duplicate() as StandardMaterial3D
	lw.albedo_color = Color(1.9, 1.75, 1.6)
	lw.uv1_scale = Vector3.ONE * 2.2          # the beam grain at a post's width: finer, not stretched
	lw.rim_enabled = true
	lw.rim = 0.4
	lw.rim_tint = 0.5
	OssKit._mats["lamp_wood"] = lw
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.5, 0.4, 0.26)
	bronze.metallic = 0.35
	bronze.roughness = 0.5
	bronze.vertex_color_use_as_albedo = true
	bronze.rim_enabled = true
	bronze.rim = 0.2
	OssKit._mats["lore_bronze"] = bronze
	var cloth := StandardMaterial3D.new()
	cloth.albedo_texture = load(T + "dwarf_cloth_albedo.png")
	cloth.vertex_color_use_as_albedo = true
	cloth.roughness = 0.95
	cloth.uv1_triplanar = true
	cloth.uv1_world_triplanar = true
	cloth.uv1_scale = Vector3.ONE * 2.0
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	OssKit._mats["lore_cloth"] = cloth
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.78, 0.72, 0.6)
	paper.vertex_color_use_as_albedo = true
	paper.roughness = 0.9
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.rim_enabled = true
	paper.rim = 0.2
	OssKit._mats["lore_paper"] = paper
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.3, 0.34, 0.22)
	leaf.vertex_color_use_as_albedo = true
	leaf.roughness = 0.9
	OssKit._mats["lore_leaf"] = leaf
	# carved letters: a faint ember in the cut, well under the glow threshold (a cue, not a lamp)
	var rune := StandardMaterial3D.new()
	rune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune.albedo_color = Color(0.95, 0.45, 0.22)
	rune.vertex_color_use_as_albedo = true
	OssKit._mats["lore_rune"] = rune
	var cold := StandardMaterial3D.new()
	cold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cold.albedo_color = Color(0.45, 0.85, 0.95)
	cold.vertex_color_use_as_albedo = true
	OssKit._mats["lore_cold"] = cold
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.albedo_color = Color(1.0, 0.42, 0.12)
	ember.vertex_color_use_as_albedo = true
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.35, 0.08)
	ember.emission_energy_multiplier = 0.42
	OssKit._mats["lore_ember"] = ember


static func _tri_mat(tex: String, scale: float, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(T + tex + "_albedo.png")
	m.albedo_color = tint
	if ResourceLoader.exists(T + tex + "_normal.png"):
		m.normal_enabled = true
		m.normal_texture = load(T + tex + "_normal.png")
	if ResourceLoader.exists(T + tex + "_rough.png"):
		m.roughness_texture = load(T + tex + "_rough.png")
	if ResourceLoader.exists(T + tex + "_ao.png"):
		m.ao_enabled = true
		m.ao_texture = load(T + tex + "_ao.png")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.vertex_color_use_as_albedo = true
	return m


# --- ground, sites, placement ---------------------------------------------------------------

func g(x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


func gv(x: float, z: float) -> Vector3:
	return Vector3(x, g(x, z), z)


## (min, max) ground under a rect, sampled every metre.
func g_range(r: Rect2) -> Vector2:
	var lo := INF
	var hi := -INF
	var nx := maxi(1, ceili(r.size.x))
	var nz := maxi(1, ceili(r.size.y))
	for i in nx + 1:
		for j in nz + 1:
			var y := g(r.position.x + r.size.x * float(i) / float(nx), r.position.y + r.size.y * float(j) / float(nz))
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return Vector2(lo, hi)


## Register a WorldLanes site. Without `cut_y` the site never cuts the ground (an open-air landmark
## standing on the land as it is: graves, walls, waystones); buildings pass their own cut height.
func site(n: String, r: Rect2, floor_y: float, cut_y := NAN, hard := false) -> void:
	if is_nan(cut_y):
		cut_y = g_range(r).y + 0.5
	WorldLanes.register_site(n, r, floor_y, cut_y, hard)
	if not n in site_names:
		site_names.append(n)
		my_sites.append(n)


## True when a footprint keeps `margin` off every path and every registered site (other modules'
## and this module's own, except `ignore`).
static func clear_of(r: Rect2, margin := 1.0, ignore: Array = []) -> bool:
	var pts: Array[Vector2] = [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]
	var step := 1.5
	var x := r.position.x
	while x <= r.end.x:
		pts.append(Vector2(x, r.position.y))
		pts.append(Vector2(x, r.end.y))
		x += step
	var z := r.position.y
	while z <= r.end.y:
		pts.append(Vector2(r.position.x, z))
		pts.append(Vector2(r.end.x, z))
		z += step
	# path_dist(q) < margin for any q, against only the segments that can be that near r
	var segs := RealmLayout.path_segs_near(r, margin)
	for q in pts:
		for sg: Array in segs:
			var a: Vector2 = sg[0]
			var ab: Vector2 = (sg[1] as Vector2) - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if q.distance_to(a + ab * t) - float(sg[2]) < margin:
				return false
	for s in WorldLanes.sites:
		if String(s.name) in ignore:
			continue
		# r34: the raid floors by their circle (their 60 m boxes took the hill round them); every other
		# site by its box, as before, so the lore elsewhere stands exactly where it stood
		if WorldLanes.site_hits_rect(s, r, margin) if String(s.name).begins_with("raid_") else (s.rect as Rect2).grow(margin).intersects(r):
			return false
	return true


## What keeps a footprint from being clear (debug): "path" or the first site's name, or "".
static func blocker(r: Rect2, margin := 1.0) -> String:
	for q in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
		if RealmLayout.path_dist(q) < margin:
			return "path"
	for s in WorldLanes.sites:
		if (s.rect as Rect2).grow(margin).intersects(r):
			return String(s.name)
	return ""


## Register a small site round a point prop (square, `half` metres), floor at the local ground.
## Returns false (and registers nothing) when the spot is not clear.
func spot(n: String, at: Vector3, half := 0.8, margin := 0.6) -> bool:
	var r := Rect2(at.x - half, at.z - half, half * 2.0, half * 2.0)
	if not clear_of(r, margin):
		print("REALM_LORE skip %s at %s (not clear)" % [n, at.snapped(Vector3.ONE * 0.1)])
		PlacementLog.skip("lore", n, at, "not clear")
		return false
	site(n, r, at.y)
	return true


## Point on polyline `pts` (Vector2) at arc length `s`: [position, unit tangent].
static func along(pts: Array, s: float) -> Array:
	var acc := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ln := a.distance_to(b)
		if acc + ln >= s or i == pts.size() - 2:
			var t := clampf((s - acc) / maxf(ln, 0.001), 0.0, 1.0)
			return [a.lerp(b, t), (b - a).normalized()]
		acc += ln
	return [pts[0], Vector2.RIGHT]


static func path_pts(id: String) -> Array:
	for p in RealmLayout.PATHS:
		if String(p.id) == id:
			return p.pts
	return []


## Point `off` metres to one side (+1 / -1) of path `id` at arc length `s`.
static func beside_path(id: String, s: float, side: float, off: float) -> Vector2:
	var a := along(path_pts(id), s)
	var t: Vector2 = a[1]
	return (a[0] as Vector2) + Vector2(-t.y, t.x) * side * off


## Search outward from `prefer` (rings every `step` m up to `radius`) for the nearest footprint
## (half extents `half`, centred on the point) that is clear of paths and sites (`margin`, sites
## named in `ignore` excepted) and whose ground varies by at most `max_rise`. `ok` (optional,
## Vector2 -> bool) can veto a point. Returns the xz, or Vector2.INF.
static func search_spot(space: PhysicsDirectSpaceState3D, prefer: Vector2, radius: float, half: Vector2, margin: float, max_rise: float, ignore: Array = [], step := 3.0, ok := Callable()) -> Vector2:
	var r := 0.0
	while r <= radius:
		var n := 1 if r == 0.0 else maxi(6, int(TAU * r / step))
		for i in n:
			var a := TAU * float(i) / float(n) + r * 0.37
			var q := prefer + Vector2(cos(a), sin(a)) * r
			var rc := Rect2(q - half, half * 2.0)
			if not RealmLayout.BOUNDS.grow(-8.0).encloses(rc):
				continue
			if ok.is_valid() and not bool(ok.call(q)):
				continue
			if not clear_of(rc, margin, ignore):
				continue
			var lo := INF
			var hi := -INF
			for ix in 3:
				for iz in 3:
					var y := RealmLayout.ground(space, rc.position.x + rc.size.x * float(ix) * 0.5, rc.position.y + rc.size.y * float(iz) * 0.5)
					lo = minf(lo, y)
					hi = maxf(hi, y)
			if hi - lo <= max_rise:
				return q
		r += step
	return Vector2.INF


## The first clear candidate (xz) as a registered spot site: its ground point, or Vector3.INF.
func spot_any(n: String, candidates: Array, half := 0.9, margin := 0.6, max_rise := 0.8) -> Vector3:
	for q: Vector2 in candidates:
		var at := gv(q.x, q.y)
		var r := Rect2(q.x - half, q.y - half, half * 2.0, half * 2.0)
		if clear_of(r, margin) and (g_range(r.grow(0.6)) as Vector2).y - (g_range(r.grow(0.6)) as Vector2).x <= max_rise:
			site(n, r, at.y)
			return at
	print("REALM_LORE skip %s (no clear spot of %d)" % [n, candidates.size()])
	var first: Vector2 = candidates[0] if not candidates.is_empty() else Vector2.ZERO
	PlacementLog.skip("lore", n, Vector3(first.x, 0, first.y), "no clear spot of %d" % candidates.size())
	return Vector3.INF


## A stele of the Order: a tall slab on a step, gabled, the Open Door carved over a lettered
## panel. Faces `yaw` (its text looks along local -z). Returns the panel centre.
func stele(at: Vector3, yaw: float, h := 2.1, key := "lore_tstone") -> Vector3:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, rng.randf_range(-0.03, 0.03))
	var fp := prop("lore_stele.glb", Transform3D(b.scaled(Vector3.ONE * (h / 2.1)), at))
	panel(fp, -b.z, 0.68 * h / 2.1, 0.66 * h / 2.1, LA.C_TEXT2)       # the lettering on the recess floor; the Open Door is cut into the model
	cairn(p, at + b * Vector3(0.62, 0, -0.42), 0.35)
	return fp


func note(n: String, at: Vector3) -> void:
	landmarks.append({"name": n, "at": at, "sites": my_sites.duplicate()})


# --- inscriptions and lights ----------------------------------------------------------------

## A readable carrier for LoreDB entry `id` at `at` (its sense sphere centre). The visual is built
## by the caller into the kit; this only adds the interactable.
func scrap(id: String, at: Vector3, mark := Vector3.INF) -> Node3D:
	if LoreIndex.entry(id).is_empty():
		push_error("RealmLore: no lore entry " + id)
		return null
	var s := Inscription.make(id)
	var gy := g(at.x, at.z)
	if at.y < gy + 0.15:
		at.y = gy + 0.3              # never under the ground (slopes, mounds)
	s.position = at                  # holders sit at the origin: local == world
	s.set("mark", mark)
	holder.add_child(s)
	if not id in scraps:
		scraps.append(id)
	return s


func light(n: String, at: Vector3, col: Color, e: float, r: float) -> OmniLight3D:
	if lights_used >= MAX_LIGHTS:
		return null
	lights_used += 1
	var l := OmniLight3D.new()
	l.name = n
	l.light_color = col
	l.omni_range = r
	l.light_energy = e
	l.shadow_enabled = false
	l.set_meta(&"light_class", "fill")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.0})
	holder.add_child(l)
	l.global_position = at
	LightPolicy.apply_fade(l)
	LightPolicy.apply_illumination(l)
	l.shadow_enabled = false
	return l


## Commit both kits under the holder. Prop meshes fade out past PROP_RANGE; every MultiMesh is
## marked site-owned so WorldLanes.cull_scatter never thins this landmark's own candles.
func finish() -> int:
	for pl: Array in _plain:
		panel(pl[0], pl[1], pl[2], pl[3], pl[4], false, Vector3.ZERO, true)
	_plain.clear()
	var draws := k.commit(holder, "Body") + _commit_rocks() + _commit_props() + Barrels.commit(holder, _barrels)
	var props := Node3D.new()
	props.name = "Props"
	holder.add_child(props)
	draws += p.commit(props, "PropBody")
	for key: String in _uvm:
		var mi := MeshInstance3D.new()
		mi.name = "UV_" + key
		mi.mesh = (_uvm[key] as SurfaceTool).commit()
		mi.material_override = OssKit.mat(key)
		(props if _uv_props.has(key) else holder).add_child(mi)
		draws += 1
	for key: String in _mb:
		var mi2 := MeshInstance3D.new()
		mi2.name = "Carved_" + key
		mi2.mesh = (_mb[key]).commit()
		mi2.material_override = OssKit.mat(key)
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		props.add_child(mi2)
		draws += 1
	for c in props.get_children():
		var gi := c as GeometryInstance3D
		if gi and gi.visibility_range_end <= 0.0:
			gi.visibility_range_end = PROP_RANGE
			gi.visibility_range_end_margin = 8.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for mmi in holder.find_children("*", "MultiMeshInstance3D", true, false):
		mmi.set_meta("site_owned", true)
	draws_total += draws
	return draws


# --- stone models (art/models/props/lore_*.glb) ----------------------------------------------

## A model placed where it stands, with no footing search and no collider (a tuft, a rubble chunk, a wall segment on its own
## ground, a plinth): drawn with the stone models. `xf` is world, scale included.
func scatter(file: String, xf: Transform3D) -> void:
	_props.append([file, xf])


## Place a stone model at `xf` (world; scale included). Drawn as MultiMeshes at finish() (one per model and
## set per PROP_CELL cell); solid models get a convex collider from the glb's hull. Returns the model's
## TextPoint in world space (the inscription's floor), or `xf.origin` for a model without one.
func prop(file: String, xf: Transform3D, collide := true, sink := 0.0) -> Vector3:
	var d := StoneProps.info(file)
	xf = GroundSeat.seat_file(GroundSeat.fast_fn(), file, xf, 1.0)      # the model's footing on the ground, not one sample of it
	xf.origin.y -= 0.05 + sink
	_props.append([file, xf])
	if collide and not (d.points as PackedVector3Array).is_empty():
		var pts := PackedVector3Array()
		for q: Vector3 in d.points:
			pts.append(xf * q)
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts
		cs.shape = sh
		cs.name = "StoneCol"
		_prop_body().add_child(cs)
	return xf * (d.text as Vector3)


var _pbody: StaticBody3D


func _prop_body() -> StaticBody3D:
	if _pbody == null:
		_pbody = StaticBody3D.new()
		_pbody.name = "StoneBody"
		_pbody.collision_layer = Layers.WORLD
		_pbody.collision_mask = 0
		holder.add_child(_pbody)
	return _pbody


func _commit_props() -> int:
	if _props.is_empty():
		return 0
	var node := Node3D.new()
	node.name = "StoneProps"
	holder.add_child(node)
	var groups := {}                  # "file|set|cx|cz" -> [mesh, set, tall, [xf...]]
	for it: Array in _props:
		var file: String = it[0]
		var xf: Transform3D = it[1]
		var cell := Vector2i(floori(xf.origin.x / PROP_CELL), floori(xf.origin.z / PROP_CELL))
		for part: Dictionary in (StoneProps.info(file).parts as Array):
			var key := "%s|%s|%d|%d" % [file, part.set, cell.x, cell.y]
			if not groups.has(key):
				groups[key] = [part.mesh, part.set, FAR_MODELS.any(func(f: String) -> bool: return file.contains(f)), []]
			(groups[key][3] as Array).append(xf)
	var n := 0
	for key: String in groups:
		var gp: Array = groups[key]
		var mmi := OssKit.multimesh(gp[0] as Mesh, gp[3] as Array, StoneProps.mat(gp[1] as String), false)
		mmi.name = "S%d_%s" % [n, key.get_slice("|", 0).get_basename().trim_prefix("lore_")]
		var far := TALL_RANGE if gp[2] else PROP_RANGE
		mmi.visibility_range_end = far
		mmi.visibility_range_end_margin = far * 0.1
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.set_meta("site_owned", true)
		node.add_child(mmi)
		n += 1
	return n


# --- RockKit (assets module) ----------------------------------------------------------------

## The assets module's RockKit script, if present (loaded by path; no class_name).
static func rk() -> GDScript:
	if not _rk_checked:
		_rk_checked = true
		if ResourceLoader.exists("res://core/world/realm/rock_kit.gd"):
			var s := load("res://core/world/realm/rock_kit.gd") as GDScript
			if s and s.can_instantiate():
				_rockkit = s
	return _rockkit


static func style_of(key: String) -> String:
	return "mossy" if key == "lore_moss" else "granite"


## Queue a RockKit mesh instance (drawn as one MultiMesh per mesh at finish; convex collision).
func rock(mesh: Mesh, xf: Transform3D, collide := false) -> void:
	xf = GroundSeat.seat_mesh(GroundSeat.fast_fn(), mesh, xf, 0.7)      # the stone's lowest points on the ground (a rise buries its high side)
	xf.origin.y -= 0.07                                                 # and a hand into it: a rough stone's lowest vertex over a dip left it 0.1-0.3 m up
	if not _rocks.has(mesh):
		_rocks[mesh] = []
	(_rocks[mesh] as Array).append([xf, collide])


func _commit_rocks() -> int:
	if _rocks.is_empty():
		return 0
	var node := Node3D.new()
	node.name = "Rocks"
	holder.add_child(node)
	var body := StaticBody3D.new()
	body.name = "RockBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	node.add_child(body)
	var n := 0
	for mesh: Mesh in _rocks:
		var xfs: Array = []
		var big := mesh.get_aabb().size.length() > 2.0
		for it: Array in _rocks[mesh]:
			xfs.append(it[0])
			if it[1]:
				var cs := CollisionShape3D.new()
				cs.shape = rk().call("collision_shape", mesh)
				cs.transform = it[0]
				body.add_child(cs)
		var mmi := OssKit.multimesh(mesh, xfs, null, big)
		mmi.name = "Rock%d" % n
		mmi.visibility_range_end = 140.0 if big else 60.0
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.set_meta("site_owned", true)
		node.add_child(mmi)
		n += 1
	return n


# --- UV meshes: roofs, carved panels ---------------------------------------------------------

## Append a UV-mapped mesh (lore_assets builders) into this landmark's surface for `key`.
func uv_add(key: String, mesh: ArrayMesh, xf: Transform3D, as_prop := false) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		return
	if not _uvm.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_uvm[key] = st
	(_uvm[key] as SurfaceTool).append_from(mesh, 0, xf)
	if as_prop:
		_uv_props[key] = true


## A carved panel: atlas cell `cell` (LA.C_*) on a face centred at `c` with outward normal `n`,
## `w` x `h` metres, standing a few mm proud. `cold` = the Rooted's work (cold glint in the cuts).
## For a face lying flat (n up), `top` says which way the panel's top edge points.
func panel(c: Vector3, n: Vector3, w: float, h: float, cell: int, cold := false, top := Vector3.ZERO, plain := false) -> void:
	var key := "lore_carve_plain" if plain else ("lore_carve_cold" if cold else "lore_carve")
	if not _mb.has(key):
		_mb[key] = LA.MB.new()
	var nn := n.normalized()
	var up := Vector3.UP
	if top != Vector3.ZERO:
		up = top.normalized()
	elif absf(nn.y) > 0.85:
		up = Vector3.FORWARD
	var right := (-nn).cross(up).normalized()
	var vup := nn.cross(right).normalized()
	var r := LA.cell_uv(cell)
	var o := c + nn * 0.006
	var a := o - right * (w * 0.5) + vup * (h * 0.5)
	var b := o + right * (w * 0.5) + vup * (h * 0.5)
	var cc := o + right * (w * 0.5) - vup * (h * 0.5)
	var d := o - right * (w * 0.5) - vup * (h * 0.5)
	(_mb[key]).quad(a, b, cc, d, nn, r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y))


## A small organic mesh shared by every landmark (built once per run): tufts, pebbles, plants, logs.
static func pooled(key: String, fn: Callable) -> ArrayMesh:
	if not _pool.has(key):
		_pool[key] = fn.call()
	return _pool[key]


# --- solid organic meshes -------------------------------------------------------------------

## Add an organic mesh (CreatureMesh output) to kit `kit` and, if `solid`, its triangles to the
## kit's collision soup.
static func organic(kit: OssKit, key: String, mesh: ArrayMesh, xf: Transform3D, solid := false) -> void:
	kit.append_mesh(key, mesh, xf)
	if solid:
		var arr := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			for q in v:
				kit.col_faces.append(xf * q)
		else:
			for i in idx:
				kit.col_faces.append(xf * v[i])


# --- small shapes ---------------------------------------------------------------------------

## A prism whose front/back faces are a half disc of radius r (n segments) sitting on local y0,
## thickness t along local z, in frame xf. n = 2 makes a gable (pointed top).
static func half_disc(kit: OssKit, key: String, xf: Transform3D, r: float, y0: float, t: float, n := 8, solid := true, shade := 1.0) -> void:
	var b := xf.basis
	var fz := b.z.normalized()
	var pts: Array[Vector3] = []
	for i in n + 1:
		var a := PI * float(i) / float(n)
		pts.append(Vector3(cos(a) * r, y0 + sin(a) * r, 0.0))
	for s: float in [-1.0, 1.0]:
		var off := Vector3(0, 0, s * t * 0.5)
		for i in n:
			kit.quad(key, xf * (Vector3(0, y0, 0) + off), xf * (pts[i] + off), xf * (pts[i + 1] + off), xf * (Vector3(0, y0, 0) + off), fz * s, solid, shade)
	for i in n:
		var a0 := pts[i]
		var a1 := pts[i + 1]
		var mid := (a0 + a1) * 0.5 - Vector3(0, y0, 0)
		var out := (b * Vector3(mid.x, mid.y, 0)).normalized()
		var h := Vector3(0, 0, t * 0.5)
		kit.quad(key, xf * (a0 - h), xf * (a1 - h), xf * (a1 + h), xf * (a0 + h), out, solid, shade * 0.95)


## Collision only (no visual): an oriented box into the kit's collision soup.
static func col_box(kit: OssKit, c: Vector3, size: Vector3, b: Basis) -> void:
	kit._box_col(c, b.x.normalized() * size.x * 0.5, b.y.normalized() * size.y * 0.5, b.z.normalized() * size.z * 0.5)


## A tumble of rough stones (rubble) around `at` over radius r (lore_rubble_*.glb: angular chunks, mossy for key lore_moss).
func rubble(kit: OssKit, at: Vector3, r: float, n: int, key := "lore_tstone", solid := false) -> void:
	var tone := "m" if key == "lore_moss" else "p"
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var s := rng.randf_range(0.18, 0.5) * (1.0 - d / r * 0.5)
		var q := Vector3(at.x + cos(a) * d, 0.0, at.z + sin(a) * d)
		q.y = g(q.x, q.z) + s * 0.25 + (r - d) * 0.12 * rng.randf()
		var bas := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		rng.randf_range(0.75, 1.0)
		if solid and s > 0.3:
			col_box(kit, q, Vector3(s * 1.4, s * 0.8, s), bas)
		scatter("lore_rubble_%s_%s.glb" % ["abcd"[i % 4], tone], Transform3D(bas * Basis.from_scale(Vector3(s * 1.4, s * 0.8, s)), q - bas * Vector3(0, s * 0.4, 0)))


## A lumpy field stone on the ground (lore_field_*.glb: a rounded stone, four shapes, mossy for key lore_moss).
func stone(kit: OssKit, at: Vector3, size: Vector3, key := "lore_moss", solid := false, sink := 0.35) -> void:
	var tone := "m" if key == "lore_moss" else "p"
	if maxf(size.x, maxf(size.y, size.z)) >= 0.3:
		var pick := rng.randi() % 6
		var yb := Basis(Vector3.UP, rng.randf() * TAU)
		var o := at + Vector3.DOWN * (size.y * sink * 0.6)
		prop("lore_field_%s_%s.glb" % ["abcd"[pick % 4], tone], Transform3D(yb * Basis.from_scale(size / UNIT_BOULDER), o), false)
		if solid:
			col_box(k, o + Vector3.UP * (size.y * 0.3), size * 0.8, yb)
		return
	rng.randi()                           # (a small stone's old blob seed)
	var eb := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
	var base := at + Vector3.DOWN * (size.y * sink)
	scatter("lore_field_%s_%s.glb" % ["abcd"[int(absf(at.x * 7.1 + at.z * 3.7)) % 4], tone], Transform3D(eb * Basis.from_scale(size / UNIT_BOULDER), base))
	if solid:
		col_box(kit, at + Vector3.UP * (size.y * (0.5 - sink)), size * 0.8, eb)


## Pebble cairn (pilgrims' stones) at the foot of something.
func cairn(_kit: OssKit, at: Vector3, h := 0.6, _key := "lore_rock") -> void:
	# draw the random numbers the old pebble-by-pebble cairn drew, so every placement after it in this landmark's
	# stream (and the sites they claim) stays where it was
	var r := h * 0.55
	var layer := 0
	while r > 0.06 and layer < 6:
		for i in maxi(1, int(r * 9.0)):
			rng.randf()
			rng.randf_range(0.8, 1.2)
			rng.randi()
			rng.randf()
		r *= 0.62
		layer += 1
	var yaw := fposmod(at.x * 12.9898 + at.z * 78.233, 1.0) * TAU
	prop("lore_cairn_stack.glb", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (h / 0.6)), at), false)


# --- grave markers, waystones, tablets ------------------------------------------------------

## Headstone at ground point `at`, facing `yaw` (its inscribed face looks along local -z rotated).
## style: 0 round-top, 1 cross, 2 gabled, 3 broken slab, 4 rough fen marker. Returns the face
## centre (for an inscription). `tilt` leans it (x forward/back, z sideways, radians).
func headstone(at: Vector3, yaw: float, style: int, h := 1.0, tilt := Vector2.ZERO, _key := "lore_tstone", mound := false) -> Vector3:
	var lean := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt.x) * Basis(Vector3.BACK, tilt.y)
	var bury := 0.3
	var base := at + Vector3.DOWN * bury
	var xf := Transform3D(lean, base)
	var w := h * 0.55
	var t := 0.12 + h * 0.04
	var face_pt := Vector3.INF
	var out_n := lean * Vector3(0, 0, -1)
	match style:
		0, 1, 2, 3:
			var files := ["lore_headstone_round.glb", "lore_headstone_cross.glb", "lore_headstone_slab.glb", "lore_headstone_broken.glb"]
			face_pt = prop(files[style], Transform3D(lean.scaled(Vector3.ONE * h), at))
			if style == 3:
				rng.randf_range(-0.4, 0.4)         # the old fallen head's yaw: keeps this landmark's random stream unchanged
		_:
			rng.randi()                                  # (the old rock's pick: the landmark's random stream stays as it was)
			var ssz := Vector3(w * 0.85, h + bury, t * 1.4)
			prop("lore_headstone_rough.glb", Transform3D(lean.scaled(Vector3.ONE * h), at), false)
			col_box(k, base + lean * Vector3(0, ssz.y * 0.5, 0), ssz * Vector3(0.85, 1.0, 0.85), lean)
	if style <= 3:
		# the lettered panel lies on the recess floor at the model's TextPoint
		var pw: float = [0.36, 0.28, 0.36, 0.34][style] * h
		var ph: float = [0.32, 0.1, 0.32, 0.2][style] * h
		_plain.append([face_pt, out_n, pw, ph, LA.C_TEXT if (style == 1 or rng.randf() < 0.5) else LA.C_TEXT2])
	if mound:
		# a grave kerb: a low stone curb round the plot (one side sometimes sunk or missing), the
		# plot itself a slight earth swell inside it
		var yb := Basis(Vector3.UP, yaw)
		var pc := at + yb * Vector3(0, 0, -1.1)
		pc.y = g(pc.x, pc.z)
		for gp: Vector3 in [Vector3(-0.45, 0, 0.9), Vector3(0.45, 0, 0.9), Vector3(-0.45, 0, -0.9), Vector3(0.45, 0, -0.9), Vector3(0, 0, -1.0)]:
			pc.y = minf(pc.y, g((pc + yb * gp).x, (pc + yb * gp).z))                       # the plot on the lowest ground under it (a grave on a slope hung 0.2 m up on its downhill side)
		var kerbs := 0                                                                      # bit 0 the left kerb stone-run, bit 1 the right (lore_grave_<bits>.glb: the kerb, the foot, the earth swell)
		for si in 2:
			if rng.randf() < 0.12:
				continue
			rng.randf_range(-0.06, 0.06)
			rng.randf_range(0.8, 0.95)
			kerbs |= 1 << si
		rng.randi()
		prop("lore_grave_%d.glb" % kerbs, Transform3D(yb, pc), false)
	# moss and grass tufts at the foot
	for i in 3:
		var a := rng.randf() * TAU
		var tv := rng.randi() % 6
		scatter("lore_tuft_%s.glb" % "abc"[tv % 3], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.4)), at + Vector3(cos(a) * w * 0.5, 0.0, sin(a) * 0.14)))
	if style <= 3:
		return face_pt + out_n * 0.05
	return xf * Vector3(0, bury + h * 0.55, -t * 0.5 - 0.05)


## Carved letters on a face: a sunk, lettered panel (the carve atlas) centred on `c`, on a face
## whose outward normal is `n`, `w` wide, about `rows` lines tall. Ember in the cuts: the night cue
## that it can be read. key "lore_cold" carves the Rooted's runes instead; "lore_paper" keeps
## chalk strokes (a cart's tailboard).
func letters(c: Vector3, n: Vector3, w: float, rows := 3, key := "lore_rune", cell := -1) -> void:
	if key == "lore_paper":
		var side := n.cross(Vector3.UP).normalized()
		var bas := Basis(side, Vector3.UP, n.normalized())
		for i in rows:
			var y := (float(i) - float(rows - 1) * 0.5) * -0.075
			var lw := w * (0.9 if i < rows - 1 else rng.randf_range(0.45, 0.75))
			var x := 0.0 if i < rows - 1 else -(w - lw) * 0.5
			p.box(key, c + side * x + Vector3.UP * y + n * 0.004, Vector3(lw, 0.016, 0.01), bas, false)
		return
	var cold := key == "lore_cold"
	for i in range(_plain.size() - 1, -1, -1):          # this face is read: no unlit twin under it
		if (_plain[i][0] as Vector3).distance_to(c) < 0.3:
			_plain.remove_at(i)
	if cell < 0:
		cell = (LA.C_RUNES if rng.randf() < 0.5 else LA.C_SPIRAL) if cold else (LA.C_TEXT if rng.randf() < 0.55 else LA.C_TEXT2)
	var h := clampf(float(rows) * 0.085 + 0.08, 0.16, w * 1.3)
	panel(c, n, w + 0.06, h, cell, cold)


## Waystone: a tapering milestone with a capstone, a sunk inscription panel facing `face_yaw`
## (the road), a pilgrims' cairn at its foot. Returns the panel centre.
func waystone(at: Vector3, face_yaw: float, h := 1.55, _key := "lore_tstone") -> Vector3:
	var b := Basis(Vector3.UP, face_yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.04, 0.04)) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05))
	var fp := prop("lore_waystone.glb", Transform3D(b.scaled(Vector3.ONE * (h / 1.55)), at))     # the arrow and tally are cut into the model
	cairn(p, at + b * Vector3(0.55, 0.0, -0.35), 0.45)
	return fp - b.z * 0.25


## A lectern with a book/page (the journal pages, the Litany). Returns the reading point.
func lectern(at: Vector3, yaw: float, _key := "lore_tstone", page := true) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	prop("lore_lectern.glb", Transform3D(b, at))
	if page:
		prop("lore_lectern_book.glb", Transform3D(b, at), false)        # the open book on the board: two curled leaves, ink lines
	return at + Vector3.UP * 1.0


## A loose page pinned to something or lying on a surface (normal `n`).
func page(at: Vector3, n: Vector3, yaw_jit := 0.2) -> void:
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.BACK
	var side := n.cross(up).normalized()
	var bas := Basis(side, n.cross(side).normalized() * -1.0, n.normalized()) * Basis(Vector3.BACK, rng.randf_range(-yaw_jit, yaw_jit))
	p.box("lore_paper", at, Vector3(0.22, 0.3, 0.008), bas, false)
	for i in 4:
		p.box("lore_rune", at + n * 0.006 + bas.y * (0.08 - 0.045 * float(i)), Vector3(0.15, 0.008, 0.004), bas, false, 0.7)


## A pagan rune slab (old tongue), mossy, leaning; returns the face point.
func rune_stone(at: Vector3, yaw: float, h := 1.4) -> Vector3:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.05)) * Basis(Vector3.BACK, rng.randf_range(-0.08, 0.08))
	rng.randi()                       # (the old slab's pick: the landmark's random stream stays as it was)
	prop("lore_rune_stone.glb", Transform3D(b * Basis.from_scale(Vector3(1.0, h / 1.4, 1.0)), at), false)
	col_box(k, at + b * Vector3(0, h * 0.5 - 0.08, 0), Vector3(0.85, h, 0.32) * Vector3(0.9, 1.0, 0.9), b)
	# runes cut into the face, cold-glinting (a panel standing just proud of the slab's face)
	var face := at + b * Vector3(0, h * 0.5, -0.165)
	panel(face, -b.z, 0.5, minf(h * 0.55, 0.85), LA.C_RUNES if rng.randf() < 0.6 else LA.C_SPIRAL, true)
	return face - b.z * 0.6 + Vector3.DOWN * 0.3


# --- village props --------------------------------------------------------------------------

func barrel(kit: OssKit, at: Vector3, s := 1.0, lying := false, yaw := 0.0) -> void:
	if not lying:
		# the modelled barrel, in group final_seat (lore_barrels.gd): the kit's own was merged into its mesh where it was set and hung 0.9 m over the yard the settle lowered
		_barrels.append(Barrels.seat(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at)))
		return
	var h := 0.85 * s
	var yb := Basis(Vector3.UP, yaw)
	# on its side: the modelled tipped barrel (art/models/props/barrel_tipped.glb, 1 m long, axle along x), turned to lie along z
	prop("barrel_tipped.glb", Transform3D(yb * Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * (0.85 * s)), at + yb * Vector3(0, 0, h * 0.5)), false)
	var xf := Transform3D(yb * Basis(Vector3.RIGHT, PI * 0.5), at + yb * Vector3(0, 0.3 * s, h * 0.5))
	col_box(kit, xf * Vector3(0, 0.425, 0), Vector3(0.5, h, 0.5), xf.basis.orthonormalized())


func crate(kit: OssKit, at: Vector3, s := 0.6, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	prop("crate.glb", Transform3D(b.scaled(Vector3.ONE * (s / 0.66)), at), false)        # the modelled crate (props_square.py), 0.66 m
	col_box(kit, at + Vector3.UP * (s * 0.5), Vector3(s, s, s), b)


## Post-and-rail fence a -> b (ground points); `gaps` leaves missing/fallen rails (lore_fence_post*.glb, lore_fence_rail.glb).
func fence(a: Vector3, b: Vector3, gaps := 0.15) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(1, int(d.length() / 1.9))
	var along := d.normalized()
	var bas := Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized())
	var posts: Array[Vector3] = []
	for i in n + 1:
		var q := a.lerp(b, float(i) / float(n))
		q.y = g(q.x, q.z)
		posts.append(q)
		var lean := Basis(Vector3.RIGHT, rng.randf_range(-0.08, 0.08)) * Basis(Vector3.BACK, rng.randf_range(-0.08, 0.08))
		rng.randf_range(0.7, 0.9)
		scatter("lore_fence_post_b.glb" if i % 3 == 1 else "lore_fence_post.glb", Transform3D(bas * lean, q))
		col_box(p, q + Vector3.UP * 0.45, Vector3(0.11, 1.2, 0.11), bas * lean)
	for i in n:
		for ry: float in [0.42, 0.82]:
			var q0 := posts[i] + Vector3.UP * ry
			var q1 := posts[i + 1] + Vector3.UP * ry
			if rng.randf() < gaps:
				if rng.randf() < 0.5:     # fallen rail on the ground
					var mid := (q0 + q1) * 0.5
					mid.y = g(mid.x, mid.z) + 0.04
					scatter("lore_fence_rail.glb", Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)) * bas * Basis.from_scale(Vector3(q0.distance_to(q1) * 0.9, 0.9, 1.5)), mid))
				continue
			var dd := q1 - q0
			var ang := atan2(dd.y, Vector2(dd.x, dd.z).length())
			rng.randf_range(0.72, 0.9)
			scatter("lore_fence_rail.glb", Transform3D(bas * Basis(Vector3.BACK, ang) * Basis.from_scale(Vector3(dd.length() + 0.2, 1.0, 1.0)), (q0 + q1) * 0.5))


## Dry-stone wall a -> b (ground points), `h` tall, broken in places (`ruin` 0..1): a segment per half-metre-ish stretch, a
## modelled body (lore_wall_*: courses of worn stones, mossy for key lore_moss, dressed for lore_ashlar, a stump where it is
## down to the footing) with a cope stone along the top, tumbled stones at the foot.
func drystone(a: Vector3, b: Vector3, h := 1.0, ruin := 0.3, key := "lore_moss", kit: OssKit = null) -> void:
	var kk := kit if kit else k
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := d.length()
	var along := d.normalized()
	var side := along.cross(Vector3.UP).normalized()
	var tone := "m" if key == "lore_moss" else "p"
	var x := 0.0
	while x < length:
		var sw := rng.randf_range(0.5, 0.9)
		var q := a + along * (x + sw * 0.5)
		var gy := g(q.x, q.z)
		var top := h * (1.0 - ruin * clampf(0.5 + 0.8 * sin(x * 0.7 + float(rng.randi() % 7)), 0.0, 1.0))
		if rng.randf() < ruin * 0.25:
			top = 0.25
		var y := gy - 0.2                 # (the courses' random draws, as the stone-by-stone wall drew them: the landmark's stream stays as it was)
		while y < gy + top:
			y += rng.randf_range(0.22, 0.34)
			for _i in 5:
				rng.randf()
		var wb := Basis(along * sw, Vector3.UP, side)
		var vi := int(absf(q.x * 3.1 + q.z * 5.3)) % 3
		var file := "lore_wall_%s_%s.glb" % ["abc"[vi], tone]
		var sy := top
		if key == "lore_ashlar":
			file = "lore_wall_ashlar.glb"
		if top < 0.6:
			file = "lore_wall_stump_%s.glb" % tone
			sy = top / 0.5
		scatter(file, Transform3D(wb * Basis.from_scale(Vector3(1.0, sy, 1.0)), Vector3(q.x, gy, q.z)))
		col_box(kk, Vector3(q.x, gy + top * 0.5 - 0.1, q.z), Vector3(sw, top + 0.2, 0.55), Basis(along, Vector3.UP, side))
		if top > 0.6:                     # cope stones on edge
			scatter("lore_wall_cope.glb", Transform3D(Basis(along * sw * 0.92, Vector3.UP, side), Vector3(q.x, gy + top + 0.02, q.z)))
		if rng.randf() < ruin * 0.5:      # tumbled stones at the foot
			var fq := q + side * (rng.randf_range(0.6, 1.3) * (1.0 if rng.randf() < 0.5 else -1.0))
			fq.y = g(fq.x, fq.z) + 0.1
			var fb := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
			rng.randf()
			scatter("lore_rubble_%s_%s.glb" % ["abcd"[vi], tone], Transform3D(fb * Basis.from_scale(Vector3(0.45, 0.24, 0.32)), fq - fb * Vector3(0, 0.12, 0)))
		x += sw


## A stone-legged plank bench (lore_bench.glb).
func bench(at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	prop("lore_bench.glb", Transform3D(b, at), false)
	col_box(p, at + b * Vector3(0, 0.44, 0), Vector3(1.6, 0.08, 0.38), b)
	for sx: float in [-0.6, 0.6]:
		col_box(p, at + b * Vector3(sx, 0.2, 0), Vector3(0.22, 0.42, 0.34), b)


## A lantern on a post (iron cage, glass: lore_lamp_post_dark.glb, or lore_lamp_post_lit.glb whose lamp glass takes the kit's lit glass).
## Returns the glass point. The plinth and the post stay solid.
func lamp_post(at: Vector3, yaw: float, lit := false) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	prop("lore_lamp_post_lit.glb" if lit else "lore_lamp_post_dark.glb", Transform3D(b, at), false)
	col_box(p, at + Vector3.UP * 0.06, Vector3(0.46, 0.12, 0.46), b)
	col_box(p, at + Vector3.UP * 0.2, Vector3(0.32, 0.18, 0.32), b)
	col_box(p, at + Vector3.UP * 1.3, Vector3(0.13, 2.3, 0.13), b)
	return at + b * Vector3(0, 1.95, -0.48)


# --- statues --------------------------------------------------------------------------------

## A saint on a plinth at ground point `at` facing `yaw`. Returns the plinth's front face point. The carved saint (lore_saint_0..3.glb:
## 0 whole with the bowl of coals, 1 face cut away, 2 face and hands taken, 3 headless) stands on a worn block and cap
## (lore_plinth_*.glb); the block reaches well below the ground, so a slope never leaves it hanging.
func saint(at: Vector3, yaw: float, variant: int, plinth := 0.7, s := 1.0, _key := "lore_tstone") -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	var bot := at.y - 0.4
	var deep := bot - 0.35
	scatter("lore_plinth_block.glb", Transform3D(b * Basis.from_scale(Vector3(0.95 * s, at.y + plinth - deep, 0.85 * s)), Vector3(at.x, deep, at.z)))
	scatter("lore_plinth_cap.glb", Transform3D(b.scaled(Vector3(s, 1.0, s)), at + Vector3.UP * (plinth - 0.04)))
	scatter("lore_saint_%d.glb" % variant, Transform3D(b.scaled(Vector3.ONE * s), at + Vector3.UP * plinth))
	col_box(k, Vector3(at.x, (bot + at.y + plinth) * 0.5, at.z), Vector3(0.95, at.y + plinth - bot, 0.85) * Vector3(s, 1, s), b)
	col_box(k, at + Vector3.UP * (plinth - 0.04), Vector3(1.08 * s, 0.1, 0.98 * s), b)
	col_box(k, at + Vector3.UP * (plinth + 1.0 * s), Vector3(0.6, 2.0, 0.55) * s, b)
	return at + b * Vector3(0, plinth * 0.5, -0.44 * s)


## A statue lying where it fell (yaw = direction its head points).
func fallen_saint(at: Vector3, yaw: float, variant: int, face_down := true) -> void:
	var lie := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, (PI * 0.5 if face_down else -PI * 0.5)) * Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
	var xf := Transform3D(lie, at + Vector3.UP * 0.22)
	scatter("lore_saint_%d.glb" % variant, xf)
	col_box(k, xf * Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.4), lie)


## A cart (two spoked wheels, plank bed, shafts; art/models/props/lore_cart_*.glb). broken: a wheel off and lying, the bed
## down on that corner. Returns the tailboard point.
func cart(at: Vector3, yaw: float, broken := false, load_kind := "") -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	var tilt := Basis.IDENTITY
	if broken:
		tilt = Basis(Vector3.BACK, -0.22) * Basis(Vector3.RIGHT, 0.06)
	var bb := b * tilt
	var bed := at + Vector3.UP * (0.55 + 0.12 - (0.3 if broken else 0.0))
	var load := load_kind if load_kind == "hay" or load_kind == "sacks" else "none"
	prop("lore_cart_%s_%s.glb" % ["broken" if broken else "whole", load], Transform3D(b, at), false)
	col_box(p, bed, Vector3(1.3, 0.08, 2.2), bb)
	if load == "hay":
		rng.randi()
	elif load == "sacks":
		for i in 4:                   # (the old sacks' seeds, turns and spreads)
			rng.randi()
			rng.randf_range(-0.6, 0.6)
			rng.randf_range(-0.3, 0.3)
	return bed + bb * Vector3(0, 0.25, 1.2)


## A spoked wheel at `hub` (wheel plane local y/z of `b`, axle along local x), radius `r` (lore_wheel.glb: 0.55).
func _wheel(hub: Vector3, b: Basis, r: float) -> void:
	scatter("lore_wheel.glb", Transform3D(b.scaled(Vector3.ONE * (r / 0.55)), hub))


## Scarecrow: a cross of poles, a sack head, a rag coat (art/models/props/lore_scarecrow.glb).
func scarecrow(at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12))
	rng.randi()                       # (the old coat's and hat's seeds: the landmark's random stream stays as it was)
	rng.randi()
	prop("lore_scarecrow.glb", Transform3D(b, at), false)
	col_box(p, at + b * Vector3(0, 1.0, 0), Vector3(0.08, 2.4, 0.08), b)


## Fenced garden plot: soil rows, dead greens, stakes, a gate gap on side `gate` (0 n,1 e,2 s,3 w).
func garden(r: Rect2, gate := 2, scare := false) -> void:
	var y0 := g(r.get_center().x, r.get_center().y)
	var c := [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a2: Vector2 = c[i]
		var b2: Vector2 = c[(i + 1) % 4]
		if i == gate:
			var m := (a2 + b2) * 0.5
			var dirv := (b2 - a2).normalized()
			fence(Vector3(a2.x, 0, a2.y), Vector3(m.x - dirv.x * 0.7, 0, m.y - dirv.y * 0.7), 0.1)
			fence(Vector3(m.x + dirv.x * 0.7, 0, m.y + dirv.y * 0.7), Vector3(b2.x, 0, b2.y), 0.1)
		else:
			fence(Vector3(a2.x, 0, a2.y), Vector3(b2.x, 0, b2.y), 0.18)
	var rows := maxi(2, int((r.size.y - 1.0) / 0.9))
	for j in rows:
		var z := r.position.y + 0.8 + float(j) * 0.9
		var x0 := r.position.x + 0.6
		var x1 := r.end.x - 0.6
		var nseg := maxi(1, ceili(x1 - x0))       # the bed in metre lengths, each on the lowest ground under it (one tube hung over a dip)
		for si in nseg:
			var sa := lerpf(x0, x1, float(si) / float(nseg))
			var sb := lerpf(x0, x1, float(si + 1) / float(nseg))
			var smid := Vector3((sa + sb) * 0.5, minf(g(sa, z), minf(g(sb, z), g((sa + sb) * 0.5, z))), z)
			var cm := CreatureMesh.new(rng.randi())
			cm.tube(PackedVector3Array([Vector3(sa - smid.x - 0.05, 0, 0), Vector3(sb - smid.x + 0.05, 0, 0)]), PackedFloat32Array([0.24, 0.24]), 6, Color(1, 1, 1), 0.0, 0.25, 0.0, Vector2(1.0, 0.45))
			organic(p, "lore_soil", cm.commit(), Transform3D(Basis.IDENTITY, smid))
		var x := x0 + 0.3
		while x < x1 - 0.2:
			if rng.randf() < 0.7:
				var q := Vector3(x, 0, z + rng.randf_range(-0.05, 0.05))
				q.y = g(q.x, q.z) + 0.1
				var pv := rng.randi() % 6
				var plant := pooled("plant%d" % pv, func() -> ArrayMesh:
					var pm := CreatureMesh.new(800 + pv)
					var dead := pv < 4
					var col := Color(0.62, 0.55, 0.38) if dead else Color(0.8, 0.95, 0.7)
					for lf in 5:
						var a := TAU * float(lf) / 5.0 + float(pv)
						pm.blob(Vector3(cos(a) * 0.08, 0.04, sin(a) * 0.08), Vector3(0.1, 0.03, 0.06), Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.5 if not dead else -0.3), col, 0.0, 0.2, 0.0, 3, 6)
					return pm.commit())
				organic(p, "lore_leaf", plant, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), q))
			x += 0.45
		if rng.randf() < 0.5:
			var st := Vector3(x0 + rng.randf() * (x1 - x0), 0, z)
			st.y = g(st.x, st.z)
			p.box("lore_beam", st + Vector3.UP * 0.4, Vector3(0.04, 0.9, 0.04), Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2)), false, 0.7)
	if scare:
		var sq := Vector3(r.get_center().x + 0.3, 0, r.get_center().y + 0.2)
		sq.y = g(sq.x, sq.z)
		scarecrow(sq, rng.randf() * TAU)
	var _y := y0
