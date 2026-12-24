extends RefCounted
## The Deep South (docs/far_reaches.md): the places of Fallowmere, the Long Arches and the Southwood, in the manner of
## realm_pois_west_marches.gd: ground reserved before the stamp and the flora (reserve), the places built after them
## (build), everything placed by ground ray. Models: tools/blender/reach_south*.py (art/models/reach_s_*.glb) through
## deep_south_kit.gd; writings: lore/deep_south_places.gd + lore/deep_south_texts.gd; people: village_cast_deep_south.gd.
##
##   arches_line   the Order's aqueduct: eleven lower bays on stacked piers, twenty-two upper bays, the channel on top
##                 (walkable), one fallen span (its rubble on the floor), the castellum at the west end with a stair
##                 up its inside to the channel; a far mesh takes over from FAR_END m.
## Built by realm_pois.gd REACH_POIS. No class_name: preload by path.

const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Kit := preload("res://core/world/realm/deep_south_kit.gd")
const P := preload("res://core/world/realm/realm_pois.gd")

const ARCHES := "reach_s_arches.glb"
const SOUTHWOOD := "vista_southwood.glb"
const BURNERS_C := Vector2(253.5, 478.5)                 ## the charcoal burners' ruin (its slot)
const HOLLOW_C := Vector2(339.0, 526.5)                  ## the witch's hollow (its slot)
const TRUNK_RUN := Vector2(9.0, 21.2)                    ## from the hut to the fallen trunk's far end
const Kit37 := preload("res://core/world/realm/west_marches_kit.gd")
const SMOKE := preload("res://core/world/realm/vistas/beacon_smoke.gdshader")
const CASTELLUM := "reach_s_castellum.glb"

const LINE_Z := RealmReaches.ARCH_Z
const CAST_C := Vector2(-60.0, RealmReaches.ARCH_Z)      ## the castellum's middle
const BAY0 := -48.0                                      ## the first lower arch's middle; bays every PITCH
const PITCH := 12.0
const N_BAYS := 11
const BROKEN := 7                                        ## the fallen span (bay index): its middle is BAY0 + 7 * PITCH = 36
const DECK_ABOVE_GROUND := 15.0                          ## the castellum's top floor over its door sill
const SPRING_TO_WALK := 13.95                            ## a lower arch's springing to the walkway
const NEAR_END := 150.0
const FAR_END := 150.0

const LOOT := {
	"arches_cistern": ["iron", {"grave_ash": 16, "grave_iron": 2, "relic_fragment": 1}],
}

static var spots := {}
static var built: Array[String] = []
static var cast_ground := 0.0
static var deck_y := 0.0
static var pier_ground := {}                             ## k -> lowest ground under the pier


static func release() -> void:
	spots.clear()
	pier_ground.clear()
	Kit.release()


static func _skip() -> bool:
	for a in (OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray()):
		if a == "--no-deep-south":
			return true
	return false


static func _lo(space: PhysicsDirectSpaceState3D, rc: Rect2, n := 5) -> float:
	var lo := INF
	for ix in n:
		for iz in n:
			lo = minf(lo, RealmLayout.ground(space, rc.position.x + rc.size.x * ix / float(n - 1), rc.position.y + rc.size.y * iz / float(n - 1)))
	return lo


static func _bx(c: Vector2, half: Vector2) -> Rect2:
	return Rect2(c - half, half * 2.0)


# --- reserve (before the stamp and the flora) ---------------------------------------------------------------

static func reserve(root: Node) -> void:
	for c: Vector2 in [BURNERS_C, HOLLOW_C]:
		Flora.tree_clear.append([c, 15.0])
	var sp0 := (root as Node3D).get_world_3d().direct_space_state
	var bg := RealmLayout.ground(sp0, BURNERS_C.x, BURNERS_C.y)
	WorldLanes.register_site("poi_burners_ruin", Rect2(BURNERS_C - Vector2(11.0, 11.0), Vector2(22.0, 22.0)), bg, bg)
	var hg := RealmLayout.ground(sp0, HOLLOW_C.x, HOLLOW_C.y)
	WorldLanes.register_terrace("poi_witchs_hollow", HOLLOW_C, 9.0, hg)
	# the fallen giant runs 23 m out from the hut: earth heaped under it where the land falls away (it hung 3 m up), no tree through it
	for i in 3:
		var tq := HOLLOW_C + TRUNK_RUN * (0.5 + 0.25 * float(i))
		WorldLanes.register_terrace("poi_witchs_trunk_%d" % i, tq, 3.2, hg + 0.3)
		Flora.tree_clear.append([tq, 6.0])
	spots.clear()
	pier_ground.clear()
	if _skip():
		return
	var space := (root as Node3D).get_world_3d().direct_space_state
	# the castellum: a levelled floor under the tower (its footprint 9 m, the footing and the apron round it)
	var rc := _bx(CAST_C, Vector2(7.5, 7.5))
	var lo := _lo(space, rc)
	cast_ground = lo + 0.05
	WorldLanes.register_site("ds_castellum", rc, lo + 0.05, lo)
	spots["castellum"] = {"at": Vector3(CAST_C.x, cast_ground, CAST_C.y), "rect": rc}
	deck_y = cast_ground + DECK_ABOVE_GROUND
	Flora.tree_clear.append([CAST_C, 16.0])
	# the piers: the ground under each, and the trees kept off the whole line
	for k in N_BAYS + 1:
		var x := BAY0 - PITCH * 0.5 + PITCH * k
		var g := INF
		for dx: float in [-1.8, 0.0, 1.8]:
			for dz: float in [-3.0, 0.0, 3.0]:
				g = minf(g, RealmLayout.ground(space, x + dx, LINE_Z + dz))
		pier_ground[k] = g
		Flora.tree_clear.append([Vector2(x, LINE_Z), 9.0])
		# (claimed, nothing cut: rocks, undergrowth and wayside pieces grew through the footings)
		WorldLanes.register_site("ds_pier_%d" % k, _bx(Vector2(x, LINE_Z), Vector2(2.2, 3.3)), g, 60.0)
	for k in N_BAYS:
		Flora.tree_clear.append([Vector2(BAY0 + PITCH * k, LINE_Z), 8.0])
	print("REALM_POI deep south reserved castellum ground %.2f deck %.2f" % [cast_ground, deck_y])


# --- build (after the flora) ------------------------------------------------------------------------------------

static func build(holder: Node3D) -> void:
	built.clear()
	if _skip():
		return
	var space := holder.get_world_3d().direct_space_state
	var host := _host(holder, "arches_line", Vector2(0.0, LINE_Z), "arches", "The Long Arches", "the water stopped when the sky did", 95.0, space)
	_aqueduct(host, space)
	_castellum(host, space)
	built.append("arches_line")
	_southwood(holder, space)
	built.append("burners_ruin")
	built.append("witchs_hollow")
	print("REALM_POI deep south built %s" % [built])


static func _host(holder: Node3D, id: String, at: Vector2, region: String, title: String, line: String, r: float, space: PhysicsDirectSpaceState3D) -> Node3D:
	var host := Node3D.new()
	host.name = "Poi_" + id
	host.set_meta("site", "poi_" + id)
	holder.add_child(host)
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", id)
	host.set_meta("title", title)
	host.set_meta("line", line)
	host.set_meta("region", region)
	host.set_meta("reaches", true)                 # a Far Reaches place (world_poi_test judges the old four)
	host.set_meta("centre", Vector3(at.x, RealmLayout.ground(space, at.x, at.y), at.y))
	host.set_meta("radius", r)
	return host


static func _chest(host: Node3D, id: String, at: Vector3, yaw: float) -> Node3D:
	var c: Node3D = Chest.new()
	c.name = "Chest_" + id
	c.set("chest_id", id)
	var l: Array = LOOT.get(id, ["wood", {"grave_ash": 6}])
	c.set("tier", l[0])
	c.set("loot", (l[1] as Dictionary).duplicate())
	host.add_child(c)
	c.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return c


static func _lore(host: Node3D, id: String, at: Vector3, mark := Vector3.INF) -> void:
	var s := Inscription.make(id)
	host.add_child(s)
	s.global_position = at
	s.set("mark", mark if mark != Vector3.INF else at)


# --- the aqueduct ---------------------------------------------------------------------------------------------

static func _xf(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


## A heap `r` metres round lying with the slope of the ground at (x, z), `sink` metres into it.
static func _lie(space: PhysicsDirectSpaceState3D, x: float, z: float, r: float, sink: float) -> Transform3D:
	var w := RealmLayout.ground(space, x - r, z)
	var e := RealmLayout.ground(space, x + r, z)
	var n := RealmLayout.ground(space, x, z - r)
	var s := RealmLayout.ground(space, x, z + r)
	var up := Vector3((w - e) / (r * 2.0), 1.0, (n - s) / (r * 2.0)).normalized()
	var y := (w + e + n + s + RealmLayout.ground(space, x, z)) / 5.0 - sink
	return Transform3D(Basis(Quaternion(Vector3.UP, up)), Vector3(x, y, z))


static func _aqueduct(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var walk := deck_y
	var spring := walk - SPRING_TO_WALK
	var far_items: Array = []
	var bays := Node3D.new()
	bays.name = "Bays"
	host.add_child(bays)
	var batch: Array = []
	# the piers: a stack of courses on a footing, from the springing line down to the ground
	for k in N_BAYS + 1:
		var x := BAY0 - PITCH * 0.5 + PITCH * k
		var g: float = pier_ground.get(k, spring - 8.0)
		var n := maxi(0, ceili((spring - g - 0.1) / 1.5))
		var y_bot := spring - 1.5 * n
		for i in n:
			var yc := spring - 1.5 * (i + 1)
			Kit.add(bays, ARCHES, "PierL%d" % ((i + k) % 2), _xf(x, yc, LINE_Z), NEAR_END, true, true, batch)
		Kit.add(bays, ARCHES, "PierFoot", _xf(x, y_bot, LINE_Z), NEAR_END, true, true, batch)
		var ph := spring - (y_bot - 3.0)
		var hull := FarDetail.hull(AABB(Vector3(-1.5, 0.0, -2.5), Vector3(3.0, ph, 5.0)), 0.0, Color(0.5, 0.49, 0.45))
		far_items.append([null, hull, _xf(x, y_bot - 3.0, LINE_Z)])
	for k in N_BAYS:
		var x := BAY0 + PITCH * k
		if k == BROKEN:
			for side: float in [-1.0, 1.0]:
				_far_stump(far_items, x, side, spring)
			# (two stumps back to back, each jointed to its own pier: ArchLBroken's east half had its walling hang clear of the pier)
			for yaw: float in [0.0, PI]:
				Kit.add(bays, ARCHES, "ArchLStump", _xf(x, spring, LINE_Z, yaw), NEAR_END, true, true, batch)
			Kit.add(bays, ARCHES, "ArchUBrokenE", _xf(x - 3.0, spring + 9.1, LINE_Z), NEAR_END, true, true, batch)
			Kit.add(bays, ARCHES, "ArchUBrokenW", _xf(x + 3.0, spring + 9.1, LINE_Z), NEAR_END, true, true, batch)
			Kit.add(bays, ARCHES, "ChanBroken", _xf(x, walk, LINE_Z), NEAR_END, true, true, batch)
			# the span on the floor under it
			Kit.add(bays, ARCHES, "Rubble", _lie(space, x, LINE_Z, 3.5, 0.1), NEAR_END, true, true, batch)
			continue
		Kit.add(bays, ARCHES, "ArchL", _xf(x, spring, LINE_Z), NEAR_END, true, true, batch)
		far_items.append([ARCHES, "ArchL", _xf(x, spring, LINE_Z)])
		for dx: float in [-3.0, 3.0]:
			Kit.add(bays, ARCHES, "ArchU", _xf(x + dx, spring + 9.1, LINE_Z), NEAR_END, true, true, batch)
			far_items.append([ARCHES, "ArchU", _xf(x + dx, spring + 9.1, LINE_Z)])
		Kit.add(bays, ARCHES, "Chan", _xf(x, walk, LINE_Z), NEAR_END, true, true, batch)
		far_items.append([ARCHES, "Chan", _xf(x, walk, LINE_Z)])
	# the east end is a broken one: half a span past the last pier, its fallen stone below (it stopped in a sawn face)
	var east := BAY0 + PITCH * N_BAYS
	Kit.add(bays, ARCHES, "ArchLStump", _xf(east, spring, LINE_Z), NEAR_END, true, true, batch)
	Kit.add(bays, ARCHES, "ArchUBrokenE", _xf(east - 3.0, spring + 9.1, LINE_Z), NEAR_END, true, true, batch)
	Kit.add(bays, ARCHES, "ChanStump", _xf(east, walk, LINE_Z), NEAR_END, true, true, batch)
	# (laid back from the brow of the hill and with its slope: level at the brow, a third of the stones hung up to 1.9 m over the grass)
	Kit.add(bays, ARCHES, "Rubble", _lie(space, east + 5.0, LINE_Z, 3.5, 0.25), NEAR_END, true, true, batch)
	_far_stump(far_items, east, -1.0, spring)
	var draws := Kit.merge(bays, batch, 36.0, NEAR_END)
	print("REALM_POI deep south: the arches in %d draws (%d pieces merged)" % [draws, batch.size()])
	var far := Kit.far_merged(far_items)
	FarDetail.register(host, far, Transform3D.IDENTITY, NEAR_END, null, false)
	# up on the walkway: grapple anchors on the parapet over the piers and glide perches at the ends of the span
	for k: int in [3, 5, 9]:
		var x := BAY0 + PITCH * (k - 0.5)
		P._grapple(host, Vector3(x, walk + 0.7, LINE_Z + 2.15), Vector3(x, walk + 0.05, LINE_Z + 1.5), 26.0)
		P._grapple(host, Vector3(x, walk + 0.7, LINE_Z - 2.15), Vector3(x, walk + 0.05, LINE_Z - 1.5), 26.0)
	P._perch(host, Vector3(BAY0 + PITCH * 9.5, walk + 0.6, LINE_Z), Vector3(1.0, 0.0, 0.0), 24.0)
	P._perch(host, Vector3(BAY0 + PITCH * 4.5, walk + 0.6, LINE_Z + 1.4), Vector3(0.0, 0.0, 1.0), 24.0)
	host.set_meta("deck_y", walk)


## What stands of a broken bay at one pier, for the far silhouette (`x` the bay's middle, `side` -1 the pier to its west, 1 east):
## the haunch, the upper stub and the channel's ragged end, as plain boxes.
static func _far_stump(items: Array, x: float, side: float, spring: float) -> void:
	for b: Array in [[4.8, 3.75, Vector3(2.4, 7.5, 5.0)], [5.4, 10.25, Vector3(1.2, 5.5, 4.6)], [5.0, SPRING_TO_WALK, Vector3(2.0, 2.0, 4.6)]]:
		var size: Vector3 = b[2]
		var hull := FarDetail.hull(AABB(size * -0.5, size), 0.0, Color(0.5, 0.49, 0.45))
		items.append([null, hull, _xf(x + side * float(b[0]), spring + float(b[1]), LINE_Z)])


static func _castellum(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var base_y := deck_y - DECK_ABOVE_GROUND            # = the floor of the ground hall
	# the tower: z = 0 of the model is the top floor; the ground floor sits 15 m under it
	var xf := Transform3D(Basis(Vector3.UP, 0.0), Vector3(CAST_C.x, deck_y, CAST_C.y))
	var tw := Node3D.new()
	tw.name = "Castellum"
	host.add_child(tw)
	Kit.add(tw, CASTELLUM, "Tower", xf, 0.0)
	Kit.add(tw, CASTELLUM, "Roof", xf, 0.0, false)
	Kit.add(tw, CASTELLUM, "Foot", xf, 0.0)
	var far := Kit.far_merged([[CASTELLUM, "Tower", xf]])
	FarDetail.register(tw, far, Transform3D.IDENTITY, 190.0, null, false)
	P._grapple(host, Vector3(CAST_C.x + 5.0, deck_y + 4.2, CAST_C.y), Vector3(CAST_C.x + 4.3, deck_y + 0.1, CAST_C.y), 28.0)
	# (on the channel's parapet by the tower's east door: the tower's own masonry is solid up to its roof)
	P._perch(host, Vector3(CAST_C.x + 7.0, deck_y + 0.6, CAST_C.y), Vector3(1.0, 0.0, 0.0), 26.0)
	_chest(host, "arches_cistern", Vector3(CAST_C.x - 1.8, deck_y + 0.02, CAST_C.y + 1.6), 0.6)
	spots["castellum_floor"] = base_y


static var _sw_mats := {}


static func _sw_mat(set_name: String) -> Material:
	if _sw_mats.has(set_name):
		return _sw_mats[set_name]
	var m: StandardMaterial3D
	if set_name == "wax":
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.8, 0.75, 0.7)            # a lit window: kept under the glow threshold
	else:
		m = Kit37.mat(set_name).duplicate() as StandardMaterial3D
		if set_name == "daub":
			m.albedo_texture = null                        # earth and turf: the vertex tone
		m.normal_scale = 0.5
	_sw_mats[set_name] = m
	return m


## The burned hut's four charred corner posts (vista_southwood.py hut(): 4.6 x 3.6 m between them), solid.
static func _hut_posts(host: Node3D, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "HutPosts"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	host.add_child(body)
	body.global_transform = xf
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.24, 1.6, 0.24)
	for sx: float in [-2.3, 2.3]:
		for sz: float in [-1.8, 1.8]:
			var cs := CollisionShape3D.new()
			cs.shape = sh
			cs.position = Vector3(sx, 0.75, sz)
			body.add_child(cs)


static func _sw_place(host: Node3D, piece: String, xf: Transform3D) -> Node3D:
	var root := Kit37.place(host, SOUTHWOOD, xf, {"pick": piece})
	if root == null:
		return null
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if nm.contains("__"):
			var set_name := nm.get_slice("__", 1).get_slice(".", 0)
			mi.material_override = _sw_mat(set_name)
			if set_name == "wax":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## The Southwood's places (tools/blender/vista_southwood.py): the charcoal burners' ruin, three clamps still smoking, the
## burned hut, the cart; the witch's hollow, a hut built into the root plate of a fallen giant, its window lit.
static func _southwood(holder: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var b := _host(holder, "burners_ruin", BURNERS_C, "southwood", "The Burners' Ruin", "their stacks still smoke on nights without wind", 16.0, space)
	b.set_meta("reach", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	var spots := [[Vector2(-5.0, -3.0), "Clamp"], [Vector2(2.0, -6.0), "Clamp"], [Vector2(5.5, 1.5), "Clamp"], [Vector2(-4.0, 6.0), "Hut"], [Vector2(4.5, 7.0), "Cart"]]
	for sp: Array in spots:
		var q: Vector2 = BURNERS_C + (sp[0] as Vector2)
		var y := RealmLayout.ground(space, q.x, q.y)
		var piece: String = sp[1]
		var pxf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(q.x, y - (0.15 if piece == "Clamp" else 0.05), q.y))
		_sw_place(b, piece, pxf)
		if piece == "Hut":
			_hut_posts(b, pxf)          # (the model's own collision is the chimney alone)
		if piece == "Clamp":
			var mi := MeshInstance3D.new()
			mi.name = "ClampSmoke"
			var quad := QuadMesh.new()
			quad.size = Vector2(1.4, 12.0)
			quad.center_offset = Vector3(0.0, 6.0, 0.0)
			var sm := ShaderMaterial.new()
			sm.shader = SMOKE
			sm.set_shader_parameter("energy", 0.35)
			# (30 Nov, LL-58: the smoke leans with the weather's wind now, beacon_smoke.gdshader; the fixed `wind` here is gone)
			quad.material = sm
			mi.mesh = quad
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_instance_shader_parameter("seed", rng.randf() * 10.0)
			mi.visibility_range_end = 180.0
			mi.add_to_group(Groups.CULL_SKIP)
			b.add_child(mi)
			mi.global_position = Vector3(q.x, y + 1.6, q.y)
	var h := _host(holder, "witchs_hollow", HOLLOW_C, "southwood", "The Witch's Hollow", "someone lives in the roots of the fallen", 14.0, space)
	h.set_meta("reach", true)
	# the hut faces the way in (from arches_way, to the north-west), the trunk runs away south-east into the wood
	var to := Vector2(300.0, 433.5) - HOLLOW_C
	var yaw := atan2(to.x, to.y) + PI * 0.5
	_sw_place(h, "Hollow", Transform3D(Basis(Vector3.UP, yaw), Vector3(HOLLOW_C.x, RealmLayout.ground(space, HOLLOW_C.x, HOLLOW_C.y) - 0.1, HOLLOW_C.y)))
