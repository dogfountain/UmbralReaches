extends RefCounted
## Placing the East Marches' modelled pieces (art/models/r37e_*.glb) at building scale: a mesh by name, an instance
## or a MultiMesh of it, and its collision from the generated box tables, all at a uniform scale `k` about the
## piece's origin (the Saltmarket houses are the old hamlet models at 1.5x, the works' sheds are modelled at size).
## Used by realm_pois_east_works.gd and realm_pois_east_saltmarket.gd. Load by path (no class_name).

const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")
const Shelter := preload("res://core/weather/shelter.gd")
## What the generated tables leave out, by piece, in their own form (24 Dec): a salt bin's boxes stopped 1.2 m short of its front, and he
## stood in the heap's foot and the board across it.
const MORE_BOXES := {"Salt_Bin": [[0, 0.95, 2.05, 5, 1.9, 0.9, 0, 0, 0, 1], [0, 0.5, 2.85, 6.4, 1, 0.2, 0, 0, 0, 1]],
	"Salt_Shed": [[-1.15, 2.1, 8.05, 2.1, 3.5, 0.14, 0, 0.409, 0, 0.912], [2.0, 2.1, 7.95, 2.06, 3.5, 0.2, 0, 0, 0, 1]]}      # its two door leaves, standing half open
## The salt heaped in a Salt_Shed (its outline in the shed's frame): 2.6 m high, and it had no body.
const SHED_HEAP: PackedVector3Array = [Vector3(4.0, 0.6, -1.0), Vector3(3.2, 0.6, 2.2), Vector3(-0.1, 0.6, 3.4), Vector3(-2.9, 0.6, 1.8), Vector3(-4.1, 0.6, -1.0),
	Vector3(-3.0, 0.6, -4.0), Vector3(-0.1, 0.6, -5.5), Vector3(2.8, 0.6, -3.9), Vector3(3.7, 1.6, -1.0), Vector3(2.7, 1.6, 1.7), Vector3(-0.1, 1.6, 3.1),
	Vector3(-2.7, 1.6, 1.6), Vector3(-3.4, 1.6, -1.0), Vector3(-2.9, 1.6, -3.8), Vector3(-0.1, 1.6, -5.2), Vector3(2.7, 1.6, -3.8), Vector3(3.3, 2.5, -1.0),
	Vector3(1.5, 2.5, 1.6), Vector3(-1.7, 2.5, 1.7), Vector3(-2.8, 2.5, -1.0), Vector3(-1.6, 2.5, -3.7), Vector3(1.4, 2.5, -3.7), Vector3(0.4, 3.2, -1.0),
	Vector3(-0.1, 3.2, -0.6), Vector3(-1.6, 3.2, -1.0), Vector3(-0.1, 3.2, -2.3)]
static var _meshes := {}


static func release() -> void:
	_meshes.clear()
	_stack_parts.clear()
	_stack_tried = false


## A lit window: the Realm's one lit glass (lit_glass.gd).
static func _window_mat() -> ShaderMaterial:
	return LitGlass.mat("window")


## One mesh of a kit GLB. The art wave's textures are night values (the lore kit lifts them): lifted here too.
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
			if nm == "Salt_Mound" or nm == "Salt_Heap":      # (15 Dec, the visual audit 12: the heaps wore the pans' cracked crust, flagstones round a mound; surface 0 is the salt)
				var heap := ShaderMaterial.new()
				heap.shader = load("res://world/realm/salt_heap.gdshader")       # raked coarse salt, as the yards' heaps (site_dress.gd)
				out.surface_set_material(0, heap)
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


## A transform at `p`, turned `yaw` about up, uniformly `k` times its size.
static func xf(p: Vector3, yaw: float, k := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), p)


## One instance of a piece; `lod` = [begin, end] visibility range (0 = open), faded.
static func piece(host: Node3D, path: String, nm: String, t: Transform3D, lod := Vector2(0, 0), shadows := true, lit_windows := false) -> MeshInstance3D:
	var m := mesh(path, nm)
	if m == null:
		push_warning("east kit: no mesh %s in %s" % [nm, path])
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
	mi.global_transform = t
	if Shelter.roofed(path, nm):                    # its drawn roof, which the placer's boxes leave out (the rain's shelter finds it)
		var roof := PackedVector3Array()
		Shelter.roof_faces(m, host.global_transform.affine_inverse() * t, roof)
		Shelter.roof_body(host, roof, "RoofFaces_" + nm)
	if lit_windows:
		for i in m.get_surface_count():
			var sm2 := m.surface_get_material(i)
			if sm2 != null and sm2.resource_name == "window_glass":
				mi.set_surface_override_material(i, _window_mat())
				Interiors.pane_lights(mi, i, Color(1.0, 0.58, 0.24))        # the warm cone out of each pane
	return mi


## The heap in a shed standing at `t` (unscaled), as a hull.
static func shed_heap(host: Node3D, t: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "ShedHeapBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = ConvexPolygonShape3D.new()
	(cs.shape as ConvexPolygonShape3D).points = SHED_HEAP
	body.add_child(cs)
	host.add_child(body)
	body.global_transform = t


## A drying rack's lowest rail along each long side and the salted cloths hung on it: what stops the wanderer between the posts
## (DRYING_RACK_BOXES). The ends and the aisle between the rows stay open.
const RACK_SIDES: Array[AABB] = [AABB(Vector3(-5.9, 0.35, -1.3), Vector3(11.8, 1.25, 0.2)), AABB(Vector3(-5.9, 0.35, 1.1), Vector3(11.8, 1.25, 0.2))]


## Many instances of one piece as one MultiMesh (kerbs, racks): one draw. Each is solid as its whole drawn box, or as `boxes`
## (in the piece's frame) where that box holds more air than wood.
static func multi(host: Node3D, node_name: String, path: String, nm: String, xfs: Array, view_end := 240.0, boxes: Array[AABB] = []) -> void:
	var m := mesh(path, nm)
	if m == null or xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.visibility_range_end = view_end
	mmi.visibility_range_end_margin = view_end * 0.12
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	host.add_child(mmi)
	if boxes.is_empty():
		boxes = [m.get_aabb()]
	for box in boxes:
		PropSolids.add(host, box, xfs, node_name + "Solids")     # (1 Dec, the collide audit: the pans' kerbs and racks had none)


## The ground a piece covers when it stands at `t` (xz).
static func foot(path: String, nm: String, t: Transform3D) -> Rect2:
	var m := mesh(path, nm)
	var b := t * (m.get_aabb() if m else AABB())
	return Rect2(b.position.x, b.position.z, b.size.x, b.size.z)


## The board, lectern or stone that carries a reading (a model of art/models/props) at `t`; `box` is its solid where the model
## brings none of its own (none at all: a book).
static func carrier(host: Node3D, file: String, t: Transform3D, box := AABB()) -> void:
	var ps := SiteProps.parts(file)
	for pr: Dictionary in ps:
		var mi := MeshInstance3D.new()
		mi.name = file.to_pascal_case()
		mi.mesh = pr.mesh
		mi.material_override = pr.mat
		mi.visibility_range_end = 120.0
		mi.visibility_range_end_margin = 12.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		host.add_child(mi)
		mi.global_transform = t
	if box.size != Vector3.ZERO:
		PropSolids.add(host, box, [t], file.to_pascal_case() + "Solid")
	elif file != "lore_lectern_book":
		PropSolids.add_file(host, file, ps, [t], file.to_pascal_case() + "Solid")


const BOARD := AABB(Vector3(-1.0, 0.0, -0.12), Vector3(2.0, 2.0, 0.22))      ## sig_notice_board's posts and panel (its little roof overhangs them)


## A notice board standing on `at`, its papers toward `yaw`'s +z. Returns [where it is read from, the papers' middle].
static func notice(host: Node3D, at: Vector3, yaw: float) -> Array[Vector3]:
	var b := Basis(Vector3.UP, yaw)
	carrier(host, "sig_notice_board", Transform3D(b * Basis(Vector3.UP, PI), at), BOARD)
	return [at + b * Vector3(0.0, 1.1, 0.7), at + b * Vector3(0.0, 1.45, 0.06)]


## A stone lectern with an open book at `t`, read from its -z side. Returns the same pair.
static func lectern(host: Node3D, t: Transform3D) -> Array[Vector3]:
	carrier(host, "lore_lectern", t)
	carrier(host, "lore_lectern_book", t)
	return [t * Vector3(0.0, 1.0, -0.8), t * Vector3(0.0, 1.2, 0.0)]


## Many instances of one piece as separate nodes under one parent (a few dozen, each with its own range): for pieces the
## MultiMesh chunking (atmosphere.gd) would cut into cells and lose track of. `solid`: each collides with its own triangles.
static func many(host: Node3D, node_name: String, path: String, nm: String, xfs: Array, view_end := 240.0, solid := false) -> void:
	var parent := Node3D.new()
	parent.name = node_name
	host.add_child(parent)
	for t: Transform3D in xfs:
		if nm == "Block_Stack" and _salt_stack(parent, t, view_end):
			continue
		var mi := piece(parent, path, nm, t, Vector2(0, view_end))
		if solid:
			PropSolids.trimesh(mi, nm + "Solid")        # its own drawn triangles (1 Dec: the hand box tables missed parts)


const SALT_STACK := "res://art/models/salt_stack.glb"
static var _stack_parts: Array = []
static var _stack_tried := false       ## (30 Nov: a missing or empty salt_stack.glb was looked up, loaded and instanced again for every stack)


## The salt block stack as the modelled piece (tools/blender/polish_salt.py: bevelled loaves, a plank, sacks, a rope) in place of r37e_works'
## five courses of plain boxes; false when it is not imported (the old piece then stands). One mesh a set (chalk, timber, cloth).
static func _salt_stack(parent: Node3D, t: Transform3D, view_end: float) -> bool:
	if not _stack_tried:
		_stack_tried = true
		var ps := load(SALT_STACK) as PackedScene if ResourceLoader.exists(SALT_STACK) else null
		if ps == null:
			return false
		var inst := ps.instantiate()
		for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var set_name := String(mi.name).get_slice("__", 1).get_slice(".", 0)
			var mat: Material = OssKit.mat("chalk") if set_name == "chalk" else (SiteProps.wood() if set_name == "timber" else null)
			if set_name == "cloth":
				mat = SiteProps.cloth()
			if mi.mesh != null and mat != null:
				_stack_parts.append([mi.mesh, mat])
		inst.free()
	if _stack_parts.is_empty():
		return false
	var host := Node3D.new()
	host.name = "Block_Stack"
	parent.add_child(host)
	host.global_transform = t
	for pr: Array in _stack_parts:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = pr[0]
		mi2.material_override = pr[1]
		mi2.visibility_range_end = view_end
		mi2.visibility_range_end_margin = view_end * 0.1
		mi2.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		host.add_child(mi2)
	return true


## Collision of a box table (rows [cx, cy, cz, sx, sy, sz, qx, qy, qz, qw], local to the piece) for each transform in
## `ts` (uniform scale in the basis), as one body.
static func cols(host: Node3D, node_name: String, rows: Array, ts: Array) -> void:
	var k := OssKit.new()
	k.keep_lanes = false
	for t: Transform3D in ts:
		var sc := t.basis.get_scale().x
		var rot := t.basis.orthonormalized()
		for r: Array in rows:
			var b := rot * Basis(Quaternion(float(r[6]), float(r[7]), float(r[8]), float(r[9])))
			var c := t * Vector3(float(r[0]), float(r[1]), float(r[2]))
			var size := Vector3(float(r[3]), float(r[4]), float(r[5])) * sc
			k._box_col(c, b.x * size.x * 0.5, b.y * size.y * 0.5, b.z * size.z * 0.5)
	k.commit(host, node_name)
