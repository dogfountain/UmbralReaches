extends RefCounted
## The East Reach's landmarks (docs/far_reaches.md; RealmPois REACH_POIS: reserve() before the stamp and the flora,
## build() after), placed by ground ray. Lastlight and its East Gate are the towns' (reach_towns*.gd).
##
##   bellfall   the Order's own bell (tools/blender/vista_bell.py): fallen on its side in the
##              crater at RealmReaches.CRATER_C (under Lastlight's south wall), a third sunk, its mouth toward the south lip;
##              the lip's shards thrown across the floor, fallen rock heaped round it, thin smoke still rising from the
##              impact's cracks (each crack drawn on the floor, glowing with the Ashen Rift's fire under it: the rift
##              tore open behind the crater, rift/scorch.gd), a chest in its mouth, a glide perch on its back. Far mesh from 140 m.
##   nave       the Drowned Nave (tools/blender/vista_nave.py, dressed masonry): the unfinished cathedral in
##              its flooded basin at NAVE_C, west front to nave_track; far mesh from 160 m.
##   cairns     the Cairn Tower (tools/blender/vista_cairn_tower.py) on the heath's crown at the slot (327, 324): a stepped
##              cone of dry-laid stone you climb by its ramps to the first cairn and the rag pole; far mesh from 150 m;
##              and the Thousand Cairns themselves, heaped across the heath (ten modelled heaps, tools/blender/cairn_field.py, a MultiMesh per 40 m cell and heap with a far LOD).
##   `-- --no-east-reach` turns it off.

const Kit37 := preload("res://core/world/realm/west_marches_kit.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const P := preload("res://core/world/realm/realm_pois.gd")
const SMOKE := preload("res://core/world/realm/vistas/beacon_smoke.gdshader")
const SecretKit := preload("res://core/life/secrets/kit.gd")
const RiftFeatures := preload("res://core/world/realm/rift/features.gd")     ## (its molten seam shader, for the impact's cracks)

const BELL := "vista_bell.glb"
const SCALE := 1.25                          ## the model is 12.6 m across the mouth: the Order's bell is ~16
const BELL_FAR := "res://art/models/vista_bell_far.glb"
const NAVE := "res://art/models/reach_e_nave.glb"
const Shelter := preload("res://core/weather/shelter.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const TOWER := "vista_cairn_tower.glb"
const TOWER_FAR := "res://art/models/vista_cairn_tower_far.glb"
const TOWER_AT := Vector2(490.5, 469.5)
const TOP_Y := 18.8                          ## the tower's top floor over its origin (vista_cairn_tower.py)
const FIELD := Rect2(396.0, 340.5, 153.0, 234.0)    ## the heath the cairns are heaped on (inside the region, off its edges)
const FIELD_N := 170
const NEAR_END := 140.0
const LOOT := {"bellfall_mouth": ["iron", {"grave_ash": 18, "grave_iron": 2, "relic_fragment": 1}]}

const CRACKS := [3.4, 4.15, 4.95, 5.8]      ## bearings of the impact's smoking cracks: behind the bell and at its flanks (it lies toward +z, 8 m wide to 8.5 m out), clear of the heaped rocks

static var built: Array[String] = []
static var _mats := {}
static var _bell_y := 0.0


static func off() -> bool:
	return "--no-east-reach" in OS.get_cmdline_user_args()


static func reserve(root: Node) -> void:
	if off():
		return
	var space := (root as Node3D).get_world_3d().direct_space_state
	var c := RealmReaches.CRATER_C
	_bell_y = INF
	for k in 9:
		var q := c + Vector2(cos(TAU * k / 9.0), sin(TAU * k / 9.0)) * (0.0 if k == 0 else 5.0)
		_bell_y = minf(_bell_y, RealmLayout.ground(space, q.x, q.y))
	Flora.tree_clear.append([c, RealmReaches.CRATER_R + 4.0])      # the crater burned: nothing grows in it yet
	var tg := _tower_ground(space)
	Flora.tree_clear.append([TOWER_AT, 28.0])               # the heath's crown is open: the tower stands clear
	WorldLanes.register_site("poi_cairn_tower", Rect2(TOWER_AT - Vector2(11.5, 11.5), Vector2(23.0, 23.0)), tg, tg)
	var nc := RealmReaches.NAVE_C
	Flora.tree_clear.append([nc, 44.0])
	for k in 5:                                          # nave_track's last bend: the west front seen down the water
		Flora.tree_clear.append([Vector2(447.0, 169.5).lerp(nc, float(k) / 5.0), 9.0 + k])
	WorldLanes.register_site("poi_nave", Rect2(nc - Vector2(10.0, 30.0), Vector2(20.0, 60.0)), RealmLayout.ground(space, nc.x, nc.y), RealmLayout.ground(space, nc.x, nc.y))
	# (the site above levels the nave's own floor; the aisles and the west front stand 13 m further out on the land as it is)
	WorldLanes.register_site("poi_drowned_aisles", Rect2(nc - Vector2(23.0, 38.0), Vector2(46.0, 73.0)), RealmLayout.ground(space, nc.x, nc.y), 60.0)
	WorldLanes.register_site("poi_bellfall", Rect2(c - Vector2(8.0, 8.0), Vector2(16.0, 16.0)), _bell_y, _bell_y)


static func build(holder: Node3D) -> void:
	built.clear()
	if off():
		return
	var space := holder.get_world_3d().direct_space_state
	var host := Node3D.new()
	host.name = "Poi_bellfall"
	host.set_meta("site", "poi_bellfall")
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", "bellfall")
	host.set_meta("title", "The Eighth Bell")
	host.set_meta("line", "cast in the sky, and the sky let it fall")
	host.set_meta("region", "bellfall")
	host.set_meta("reaches", true)                 # a Far Reaches place (world_poi_test judges the old four)
	host.set_meta("centre", Vector3(RealmReaches.CRATER_C.x, RealmLayout.ground(space, RealmReaches.CRATER_C.x, RealmReaches.CRATER_C.y), RealmReaches.CRATER_C.y))
	host.set_meta("radius", 18.0)
	# (2 Dec, zz/spawns_test: one spot of 18 to rise on) a surge's waves look 9-15 m out, which is the crater's wall (bowl to 13 m, the
	# lip's crest past it: steep, a lip, the 1 Dec rubble and turf stones solid on the floor); they rise on the apron past the crest
	host.set_meta("surge_r", RealmReaches.CRATER_R + 6.0)
	holder.add_child(host)
	_bell(host, space)
	built.append("bellfall")
	if _nave(holder, space):
		built.append("nave")
	if _cairn_tower(holder, space):
		built.append("cairn_tower")
	built.append("cairns %d" % _cairn_field(holder, space))
	print("REALM_POI east reach built %s" % [built])


static func _mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m: StandardMaterial3D
	match kind:
		"bronze":
			m = Kit37.mat("iron").duplicate() as StandardMaterial3D
			m.albedo_texture = null                     # the bronze and its patina are the vertex colour
			m.metallic_texture = null
			m.metallic = 0.72
			m.roughness = 0.9                           # (x the orm's roughness)
			m.normal_scale = 0.45
			m.uv1_scale = Vector3(3.0, 3.0, 3.0)
		"glow":
			m = StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.albedo_color = Color(0.5, 0.62, 0.8)    # cold, faint: well under the glow threshold
		"hewn":
			m = Kit37.mat("hewn").duplicate() as StandardMaterial3D
			m.normal_scale = 0.4                        # the stones are geometry: the set is only their grain
			m.uv1_scale = Vector3(1.6, 1.6, 1.6)
		_:
			m = Kit37.mat(kind)
	_mats[kind] = m
	return m


static func _bell(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var c := RealmReaches.CRATER_C
	var at := Vector3(c.x, _bell_y, c.y)
	var root := Kit37.place(host, BELL, Transform3D(Basis(Vector3.UP, deg_to_rad(-8.0)), at), {"scale": Vector3.ONE * SCALE})
	if root == null:
		return
	root.name = "EighthBell"
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		var kind := nm.get_slice("__", 1).get_slice(".", 0) if nm.contains("__") else "bronze"
		mi.material_override = _mat(kind)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "glow" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var far_scene := load(BELL_FAR) as PackedScene
	if far_scene == null:
		push_warning("RealmPoisEastReach: %s did not load; the bell has no far mesh" % BELL_FAR)
	else:
		var fs := far_scene.instantiate()
		var fm := fs.find_children("*", "MeshInstance3D", true, false)
		if not fm.is_empty():
			FarDetail.register(root, (fm[0] as MeshInstance3D).mesh, Transform3D.IDENTITY, NEAR_END, _mat("bronze"))
		fs.free()
	for n in root.find_children("Shard*", "MeshInstance3D", true, false):      # (the file's own collision is the bell's alone)
		PropSolids.trimesh(n as MeshInstance3D, String(n.name).get_slice("__", 0) + "Solid", host)
	# fallen rock heaped round it: the floor thrown up where it struck (more on the low, north side)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var heap: Array[Vector3] = []                       # [x, z, size] of the rocks laid
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(9.0, 18.0)
		var q := c + Vector2(cos(a), sin(a) * 0.85) * r
		if RealmLayout.path_dist(q) < 3.0:
			continue
		var s := rng.randf_range(0.8, 2.6) * (1.25 if sin(a) < 0.0 else 1.0)
		var bm := RockKit.boulder(rng.randi(), Vector3(s * 1.4, s * 0.75, s), "granite")
		var turn := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
		if heap.any(func(h: Vector3) -> bool: return Vector2(h.x, h.y).distance_to(q) < 0.55 * (h.z + s)):
			continue                                    # (its draws are spent: the rocks after it stay where they were)
		heap.append(Vector3(q.x, q.y, s))
		RockKit.spawn(host, bm, _on_slope(space, q, s * 0.65, turn, 0.2 * s), s > 1.2)
	# smoke still rising from the impact's cracks: each crack drawn, the fire showing in it, and the smoke seen only as far
	# as the crack is (from further off a column over bare floor read as smoke in a random place)
	var seams := SurfaceTool.new()
	seams.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var a: float = CRACKS[k]
		var q := c + Vector2(cos(a), sin(a)) * maxf(rng.randf_range(7.0, 11.0), 9.5)
		_crack(seams, space, q, a + PI * 0.5, rng)
		var spit := Vfx.emitter(Color(1.8, 0.6, 0.12), {"count": 8, "life": 2.2, "speed": Vector2(0.6, 1.8), "size": 0.045, "gravity": -0.8, "radius": 0.4, "spread": 25.0, "turbulence": true})
		if spit:
			spit.name = "CrackEmbers%d" % k
			spit.visibility_range_end = 110.0
			host.add_child(spit)
			spit.global_position = Vector3(q.x, RealmLayout.ground(space, q.x, q.y) + 0.1, q.y)
			spit.emitting = true
		var mi := MeshInstance3D.new()
		mi.name = "BellSmoke%d" % k
		var quad := QuadMesh.new()
		quad.size = Vector2(1.6, 16.0)
		quad.center_offset = Vector3(0.0, 8.0, 0.0)
		var sm := ShaderMaterial.new()
		sm.shader = SMOKE
		sm.set_shader_parameter("energy", 0.42)
		# (30 Nov, LL-58: the smoke leans with the weather's wind now, beacon_smoke.gdshader; the fixed `wind` here is gone)
		quad.material = sm
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter("seed", float(k) * 2.3)
		mi.visibility_range_end = 140.0
		mi.visibility_range_end_margin = 20.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.add_to_group(Groups.CULL_SKIP)
		host.add_child(mi)
		mi.global_position = Vector3(q.x, RealmLayout.ground(space, q.x, q.y) - 0.3, q.y)
	var cracks := MeshInstance3D.new()
	cracks.name = "ImpactCracks"
	cracks.mesh = seams.commit()
	var csh := Shader.new()
	csh.code = RiftFeatures.FISSURE_SHADER.replace("TAIL", "1.0")
	var cmat := ShaderMaterial.new()
	cmat.shader = csh
	cracks.material_override = cmat
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cracks.visibility_range_end = 160.0
	host.add_child(cracks)
	# a chest in its mouth, a perch on its back
	var ch: Node3D = Chest.new()
	ch.name = "Chest_bellfall_mouth"
	ch.set("chest_id", "bellfall_mouth")
	ch.set("tier", LOOT.bellfall_mouth[0])
	ch.set("loot", (LOOT.bellfall_mouth[1] as Dictionary).duplicate())
	host.add_child(ch)
	var mouth := root.global_transform * Vector3(0.0, 0.0, 2.6)
	ch.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(mouth.x, RealmLayout.ground(space, mouth.x, mouth.z) + 0.02, mouth.z))
	P._perch(host, root.global_transform * Vector3(0.0, 8.2, -2.0), Vector3(0.0, 0.0, 1.0), 8.0)


## A rock's place at q on the crater's wall: leant to the land (sampled `r` out), as deep as the lowest ground under it asks and
## `sink` more, so no side of it hangs clear.
static func _on_slope(space: PhysicsDirectSpaceState3D, q: Vector2, r: float, turn: Basis, sink: float) -> Transform3D:
	var h := func(o: Vector2) -> float: return RealmLayout.ground(space, q.x + o.x, q.y + o.y)
	var gx: float = (h.call(Vector2(r, 0.0)) - h.call(Vector2(-r, 0.0))) / (2.0 * r)
	var gz: float = (h.call(Vector2(0.0, r)) - h.call(Vector2(0.0, -r))) / (2.0 * r)
	var y: float = h.call(Vector2.ZERO)
	for i in 8:
		var o := Vector2.from_angle(TAU * float(i) / 8.0) * r
		y = minf(y, h.call(o) - gx * o.x - gz * o.y)
	var up := Vector3(-gx, 1.0, -gz).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, up)) * turn, Vector3(q.x, y, q.y) - up * sink)


static func _nave(holder: Node3D, space: PhysicsDirectSpaceState3D) -> bool:
	var ps := load(NAVE) as PackedScene
	if ps == null:
		return false
	var nc := RealmReaches.NAVE_C
	var host := Node3D.new()
	host.name = "Poi_nave"
	host.set_meta("site", "poi_nave")
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", "nave")
	host.set_meta("title", "The Drowned Nave")
	host.set_meta("line", "the water came in before the floor did")
	host.set_meta("region", "nave")
	holder.add_child(host)
	var root := ps.instantiate() as Node3D
	root.name = "DrownedNave"
	host.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, Vector3(nc.x, RealmLayout.ground(space, nc.x, nc.y), nc.y))
	var far: Mesh = null
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if nm.begins_with("NaveCol"):
			mi.create_trimesh_collision()
			mi.visible = false
		elif nm.begins_with("NaveFar"):
			far = mi.mesh
			mi.queue_free()
		elif nm.contains("__"):                      # the masonry's sets (vista_nave.py): hewn stones, the core, timber, iron
			mi.material_override = Kit37.mat(nm.get_slice("__", 1).get_slice(".", 0).get_slice("_", 0))
	if far != null:
		FarDetail.register(root, far, Transform3D.IDENTITY, 160.0, Kit37.mat("stone"))
	# the west door's jambs: their clustered shafts stand up to 1.4 m out of NaveCol's piers (24 Dec: he walked into the stone)
	var at := host.global_transform.affine_inverse() * root.global_transform
	for s: float in [-1.0, 1.0]:
		for b: Array in [[4.45, -28.4, 4.7, 2.2], [3.25, -29.8, 1.6, 0.9], [5.85, -29.8, 1.5, 0.9]]:          # [x, z, width, depth]
			PropSolids.add(host, AABB(Vector3(s * float(b[0]) - float(b[2]) * 0.5, -0.4, float(b[1]) - float(b[3]) * 0.5), Vector3(b[2], 3.6, b[3])), [at], "NaveJamb")
	Shelter.roof_of(host, root)                       # the vault where it stands, which NaveCol leaves out: the rain's shelter finds it
	_nave_shafts(host, root)
	return true


## Moonlight down through the vault where it stands open (the bays past the third): soft shafts along the moon's own
## direction (the glades' shaft material), falling on the water between the piers.
static func _nave_shafts(host: Node3D, root: Node3D) -> void:
	var moon := Vector3(0.35, -0.85, 0.4).normalized()
	for l in host.get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if not l.has_meta(&"no_shadow"):
			moon = -(l as DirectionalLight3D).global_basis.z
			break
	var up := -moon
	var mesh := QuadMesh.new()
	mesh.size = Vector2(5.0, 30.0)
	mesh.center_offset = Vector3(0, 15.0, 0)
	var mat := SecretKit.shader_mat("shaft")
	var node := Node3D.new()
	node.name = "VaultShafts"
	host.add_child(node)
	for zl: float in [-6.0, 4.0, 13.0, 21.0]:
		var at := root.global_transform * Vector3(0.0, -0.4, zl)
		# one card: the shaft shader turns it to the camera (secrets/kit.gd)
		var side := Vector3(cos(0.3), 0, sin(0.3)).cross(up).normalized()
		var fwd := side.cross(up).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.extra_cull_margin = 3.0        # (turned to the camera in its shader: off the flat quad's box)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 110.0
		mi.visibility_range_end_margin = 14.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(mi)
		mi.global_transform = Transform3D(Basis(side, up, fwd), at)
		mi.set_instance_shader_parameter(&"strength", 1.0)


static func _tower_ground(space: PhysicsDirectSpaceState3D) -> float:
	var lo := INF
	var hi := -INF
	for k in 12:
		var q := TOWER_AT + Vector2(cos(TAU * k / 12.0), sin(TAU * k / 12.0)) * 9.5
		var h := RealmLayout.ground(space, q.x, q.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return lerpf(lo, hi, 0.25)


static func _cairn_tower(holder: Node3D, space: PhysicsDirectSpaceState3D) -> bool:
	var g := _tower_ground(space)
	var host := Node3D.new()
	host.name = "Poi_cairn_tower"
	host.set_meta("site", "poi_cairn_tower")
	host.add_to_group("world_poi")
	host.set_meta("reach", true)
	host.set_meta("poi", "cairn_tower")
	host.set_meta("title", "The Cairn Tower")
	host.set_meta("line", "every stone a pilgrim who turned for home")
	host.set_meta("region", "cairns")
	holder.add_child(host)
	# the first ramp faces the way it is reached from (southwood_way's end, from the south-west)
	var to := Vector2(450.0, 412.5) - TOWER_AT
	var root := Kit37.place(host, TOWER, Transform3D(Basis(Vector3.UP, atan2(to.x, to.y)), Vector3(TOWER_AT.x, g, TOWER_AT.y)), {})
	if root == null:
		return false
	root.name = "CairnTower"
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).contains("__hewn"):
			mi.material_override = _mat("hewn")
	var far_scene := load(TOWER_FAR) as PackedScene
	if far_scene == null:
		push_warning("RealmPoisEastReach: %s did not load; the tower has no far mesh" % TOWER_FAR)
	else:
		var fs := far_scene.instantiate()
		var fm := fs.find_children("*", "MeshInstance3D", true, false)
		if not fm.is_empty():
			FarDetail.register(root, (fm[0] as MeshInstance3D).mesh, Transform3D.IDENTITY, 150.0, _mat("hewn"))
		fs.free()
	var top := root.global_transform * Vector3(2.6, TOP_Y + 0.15, 0.0)
	P._perch(host, top, (top - root.global_position) * Vector3(1, 0, 1), 18.0)
	var ch: Node3D = Chest.new()
	ch.name = "Chest_cairn_top"
	ch.set("chest_id", "cairn_top")
	ch.set("tier", "iron")
	ch.set("loot", {"grave_ash": 14, "grave_iron": 1})
	host.add_child(ch)
	ch.global_transform = Transform3D(Basis(Vector3.UP, 0.4), root.global_transform * Vector3(-2.4, TOP_Y + 0.05, 1.2))
	return true


## The Thousand Cairns: ten modelled heaps of fieldstone (tools/blender/cairn_field.py: stones dropped onto one another, a
## far LOD each, a collision proxy for the bigger ones), 170 of them across the heath, off the ways, the sites and the water.
## One MultiMesh per 40 m cell and variant: the near mesh to 64 m, the far one from 56 m to 175 m.
const CAIRN_FILE := "cairn_field.glb"
const CAIRN_RADIUS := [0.6, 0.75, 0.6, 0.65, 0.6, 1.35, 1.3, 1.05, 0.65, 1.05]     ## each model's footprint (m): the ground it sits on is sampled out to it
const CAIRN_WEIGHT := [3.0, 3.0, 3.0, 2.0, 1.2, 1.5, 1.5, 1.0, 1.0, 1.5]
const CAIRN_TALL := [3, 4, 6, 7, 8, 9]                                               ## the great ones (index into the ten) are drawn from these
const CAIRN_BODY := [3, 4, 6, 7, 8, 9]                                               ## the variants with a -colonly proxy
const CAIRN_CELL := 40.0
const CAIRN_NEAR := 64.0
const CAIRN_FAR := 175.0


static func _cairn_field(holder: Node3D, space: PhysicsDirectSpaceState3D) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000
	var vr := RandomNumberGenerator.new()                   # (the choice of heap draws apart: the layout below is the one it always was)
	vr.seed = 1001
	var near: Array[Mesh] = []
	var far: Array[Mesh] = []
	var proxy := {}                                         # variant -> the proxy's triangles (model space)
	near.resize(CAIRN_RADIUS.size())
	far.resize(CAIRN_RADIUS.size())
	var ps := Kit37.scene(CAIRN_FILE)
	if ps == null:
		return 0
	var inst := ps.instantiate()
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if not nm.begins_with("Cairn"):
			continue
		var vi := nm.substr(5, 2).to_int() - 1
		if vi < 0 or vi >= near.size():
			continue
		if nm.contains("Far"):
			far[vi] = mi.mesh
		else:
			near[vi] = mi.mesh
	for n in inst.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		var body := cs.get_parent()
		var bi := String(body.name).substr(5, 2).to_int() - 1
		if bi >= 0 and bi < near.size() and cs.shape is ConcavePolygonShape3D:
			var gx: Transform3D = (body as Node3D).transform * cs.transform
			var faces := PackedVector3Array()
			for f in (cs.shape as ConcavePolygonShape3D).get_faces():
				faces.append(gx * f)
			proxy[bi] = faces
	inst.free()
	var cells := {}
	var heaps: Array[Vector3] = []                          # [x, z, radius] of the heaps placed
	var hit := PhysicsShapeQueryParameters3D.new()
	hit.shape = SphereShape3D.new()
	hit.collision_mask = Layers.WORLD
	var placed := 0
	var tries := 0
	while placed < FIELD_N and tries < FIELD_N * 6:
		tries += 1
		var q := Vector2(rng.randf_range(FIELD.position.x, FIELD.end.x), rng.randf_range(FIELD.position.y, FIELD.end.y))
		if RealmLayout.path_dist(q) < 3.0 or not WorldLanes.site_at(q, 2.5).is_empty() or Land.in_water(q.x, q.y):
			continue
		if q.distance_to(TOWER_AT) < 14.0:
			continue
		var s := rng.randf_range(0.7, 1.35)
		var great := rng.randf() < 0.08
		if great:
			s *= 1.3
		rng.randi_range(0, 3)                               # (the old draw per heap: kept so every heap stays where it was)
		var vi := _cairn_pick(vr, great)
		if near[vi] == null:
			continue
		var rad: float = CAIRN_RADIUS[vi] * s
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		var tall := s * rng.randf_range(0.85, 1.15)
		var y := RealmLayout.ground(space, q.x, q.y)
		# (its draws are spent by here: a heap turned down moves no other) none grown into another or into a rock that stands there
		if heaps.any(func(h: Vector3) -> bool: return Vector2(h.x, h.y).distance_to(q) < h.z + rad + 0.6):
			continue
		(hit.shape as SphereShape3D).radius = rad + 0.3
		hit.transform.origin = Vector3(q.x, y + rad, q.y)
		if space.intersect_shape(hit, 8).any(func(d: Dictionary) -> bool: return not String((d.collider as Node).name).begins_with("Terrain")):
			continue
		heaps.append(Vector3(q.x, q.y, rad))
		for a in 8:                                         # a heap rests on the lowest ground under it (a slope showed a gap under it)
			y = minf(y, RealmLayout.ground(space, q.x + cos(TAU * float(a) / 8.0) * 0.9 * rad, q.y + sin(TAU * float(a) / 8.0) * 0.9 * rad))
		var key := Vector3i(floori(q.x / CAIRN_CELL), floori(q.y / CAIRN_CELL), vi)
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(Transform3D(turn.scaled(Vector3(s, tall, s)), Vector3(q.x, y - 0.06 * s, q.y)))
		placed += 1
	var node := Node3D.new()
	node.name = "TheThousandCairns"
	holder.add_child(node)
	var stone := Kit37.mat("stone")
	var bodies := {}                                        # cell -> its proxy faces (world)
	for key: Vector3i in cells:
		var list: Array = cells[key]
		var c := Vector3.ZERO
		for xf: Transform3D in list:
			c += xf.origin
		c /= float(list.size())
		for far_lod in [false, true]:
			var mesh: Mesh = far[key.z] if far_lod and far[key.z] != null else near[key.z]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = list.size()
			for i in list.size():
				var xf: Transform3D = list[i]
				mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - c))
			var mmi := MultiMeshInstance3D.new()
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
			mmi.multimesh = mm
			mmi.material_override = stone
			mmi.name = ("CairnsFar_%d_%d_%d" if far_lod else "Cairns_%d_%d_%d") % [key.x, key.y, key.z]
			mmi.set_meta(&"chunked", true)
			if far_lod:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.visibility_range_begin = CAIRN_NEAR - 8.0
				mmi.visibility_range_begin_margin = 8.0
				mmi.visibility_range_end = CAIRN_FAR
				mmi.visibility_range_end_margin = 20.0
			else:
				mmi.visibility_range_end = CAIRN_NEAR
				mmi.visibility_range_end_margin = 8.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.add_to_group(Groups.CULL_SKIP)
			node.add_child(mmi)
			mmi.global_position = c
		if not (key.z in CAIRN_BODY and proxy.has(key.z)):
			# the heaps with no proxy (1 Dec, the collide audit: 0.7-1.8 m heaps walked through): a box or cylinder each over knee height
			var sb := PropSolids.add(node, near[key.z].get_aabb(), list, "CairnSolids")
			if sb != null:
				sb.global_transform = Transform3D.IDENTITY
		if key.z in CAIRN_BODY and proxy.has(key.z):          # the great heaps are solid (their own proxy)
			var cell := Vector2i(key.x, key.y)
			if not bodies.has(cell):
				bodies[cell] = PackedVector3Array()
			var faces: PackedVector3Array = bodies[cell]
			for xf: Transform3D in list:
				var flip := xf.basis.determinant() < 0.0
				var pf: PackedVector3Array = proxy[key.z]
				for i in range(0, pf.size() - 2, 3):
					var a := xf * pf[i]
					var b := xf * pf[i + 1]
					var d := xf * pf[i + 2]
					faces.append(a)
					faces.append(d if flip else b)
					faces.append(b if flip else d)
			bodies[cell] = faces
	for cell: Vector2i in bodies:
		var body := StaticBody3D.new()
		body.name = "CairnBody_%d_%d" % [cell.x, cell.y]
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(bodies[cell])
		cs.shape = sh
		body.add_child(cs)
		node.add_child(body)
		body.global_transform = Transform3D.IDENTITY
	return placed


static func _cairn_pick(vr: RandomNumberGenerator, great: bool) -> int:
	if great:
		return CAIRN_TALL[vr.randi_range(0, CAIRN_TALL.size() - 1)]
	var tot := 0.0
	for w: float in CAIRN_WEIGHT:
		tot += w
	var r := vr.randf() * tot
	for i in CAIRN_WEIGHT.size():
		r -= CAIRN_WEIGHT[i]
		if r <= 0.0:
			return i
	return 0


## One crack of the impact draped on the crater floor through q (a molten seam, RiftFeatures' look): ~7-11 m of
## wandering split, widest at q where the smoke comes out, into `st` (UV.x across, UV.y metres along).
static func _crack(st: SurfaceTool, space: PhysicsDirectSpaceState3D, q: Vector2, head: float, rng: RandomNumberGenerator) -> void:
	var pts: Array[Vector3] = []
	for dir: float in [-1.0, 1.0]:
		var p := q
		var h := head + (PI if dir < 0.0 else 0.0)
		var run: Array[Vector3] = []
		for i in int(rng.randf_range(8.0, 11.0)):
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 60.0, p.y), Vector3(p.x, -20.0, p.y), Layers.WORLD))
			if hit.is_empty() or not String((hit.collider as Node).name).begins_with("Terrain"):
				break                                   # (a crack runs in the floor: it stops at a heaped rock, never drapes over it)
			run.append((hit.position as Vector3) + Vector3.UP * 0.04)
			h += rng.randf_range(-0.4, 0.4)
			p += Vector2(cos(h), sin(h)) * 0.5
		if dir < 0.0:
			run.reverse()
			pts.append_array(run)
		else:
			pts.append_array(run.slice(1))
	if pts.size() < 4:
		return
	var m := 0.0
	var mid := pts.size() / 2
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var side := (b - a).normalized().cross(Vector3.UP).normalized()
		var wa := 0.55 * (1.0 - absf(float(i - mid)) / float(mid + 1))
		var wb := 0.55 * (1.0 - absf(float(i + 1 - mid)) / float(mid + 1))
		var m1 := m + a.distance_to(b)
		var quad := [a - side * wa, a + side * wa, b + side * wb, b - side * wb]
		var uv := [Vector2(0, m), Vector2(1, m), Vector2(1, m1), Vector2(0, m1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[k])
			st.add_vertex(quad[k])
		m = m1
