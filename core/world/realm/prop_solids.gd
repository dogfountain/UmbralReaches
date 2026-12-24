extends RefCounted
## Colliders for drawn props that had none (Luke, 1 Dec: "far too many models I'm just able to walk through";
## docs/model_audit_collision_2026-12-01.md, measured by zz/collide_audit.gd). One shape a placement, sized from the drawn
## parts' own box: an upright cylinder for a round thing (a barrel, a bucket, a stone about as wide as deep), else a box, its
## footprint pulled in a little (rounded edges stay drawn, not felt). On Layers.PROPS, as the folk's solids, and SOLID: the wanderer,
## the horse and the foes stop at it, the camera arm passes. A placement under MIN_H (rubble, a goose, a kindling heap) keeps a disabled shape, so
## shape i is placement i (FinalSeat moves shape i with instance i). A modelled prop file with its own `-colonly` collision uses
## that instead (add_file: its arches and doors stay open), and one a box fits badly has its outline as a hull (_outline); one with none wider than MAX_W gets nothing (a box would seal it:
## the audit lists it). `--no-prop-solids` leaves every one out (the audit's before run).
## Load by path (no class_name): const PropSolids := preload("res://core/world/realm/prop_solids.gd")

const PropHulls := preload("res://core/world/realm/prop_hulls.gd")
const MIN_H := 0.35                      ## m: lower than this is stepped over (zz/collide_audit.gd counts from the same height)
const PULL := 0.88                       ## the footprint's share the shape takes
const MAX_W := 4.5                       ## m: a prop wider than this with no collision of its own is left alone
## Modelled props walked through by design (cloth, rope, rushes, crops, kindling, bones, fungus on a trunk, an arch's opening, the yards'
## open pens: a round shape would fill them), by whole name (1 Dec audit 5: words matched "prop_bed_straw", which has its own -colonly,
## and missed "yard_pen" and "yard_hurdles"). soft() asks.
const SOFT_PROPS := ["lore_flag_a", "lore_flag_b", "lore_flag2_a", "lore_flag2_b", "sig_wind_flag", "banner_cloth", "code_linen", "rope_seg", "tavern_rushes",
	"lore_tuft_a", "lore_tuft_b", "lore_tuft_c", "site_kindling_a", "site_kindling_b", "chain_link", "hk_wire", "prop_altar_cloth", "tavern_footstep",
	"tavern_duckboard", "lore_field_a_m", "lore_field_a_p", "lore_field_b_m", "lore_field_b_p", "lore_field_c_m", "lore_field_c_p", "lore_field_d_m",
	"lore_field_d_p", "yard_goose_a", "yard_goose_b", "ox_skull", "bracket_fungus", "sig_fungus_ring", "wayside_fire_ring_a", "wayside_fire_ring_b",
	"wayside_fire_ring_c", "sig_fallen_arch", "yard_pen", "yard_hurdles"]
static var _shapes := {}                 ## "b|c" + size to the centimetre -> Shape3D (shared, as TreeBody's)
static var _col := {}                    ## prop file -> [[Shape3D, Transform3D in the model's frame], ..] of its -colonly nodes


static func off() -> bool:
	return "--no-prop-solids" in OS.get_cmdline_user_args()


## A body under `parent` with a shape for each of `xfs` (Transform3D in `parent`'s frame): `box` is the prop's drawn box in its
## own frame. Null when off or nothing to add.
static func add(parent: Node3D, box: AABB, xfs: Array, nm := "PropSolids") -> StaticBody3D:
	if off() or xfs.is_empty():
		return null
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Layers.PROPS | Layers.SOLID
	body.collision_mask = 0
	var any := false
	for xf: Transform3D in xfs:
		var s := xf.basis.get_scale().abs()            # (a mirrored placement's scale reads negative: its boat had no body)
		var size := box.size * s
		var turn := xf.basis.orthonormalized()
		if turn.determinant() < 0.0:
			turn.x = -turn.x                            # a body holds no mirror; a box and a cylinder are the same either way
		var cs := CollisionShape3D.new()
		cs.transform = Transform3D(turn, xf * box.get_center())
		if size.y < MIN_H:
			cs.disabled = true
		else:
			cs.shape = shape(size)
			any = true
		body.add_child(cs)
	if not any:
		body.free()
		return null
	parent.add_child(body)
	return body


## Is `file` (a prop's name, with or without .glb) one of SOFT_PROPS?
static func soft(file: String) -> bool:
	return SOFT_PROPS.has(file.get_file().trim_suffix(".glb"))


## A modelled prop (art/models/props/<file>.glb, `parts` as SiteProps.parts gives them) at each of `xfs`: its own -colonly
## shapes when it has them (meta `per`: shapes a placement), else add() with the parts' box, unless it is wider than MAX_W.
static func add_file(parent: Node3D, file: String, parts: Array, xfs: Array, nm := "PropSolids") -> StaticBody3D:
	if off() or xfs.is_empty() or parts.is_empty() or soft(file):
		return null
	var col := _colonly(file)
	var box := AABB()
	if col.is_empty():
		box = box_of(parts)
		if maxf(box.size.x, box.size.z) > MAX_W:
			return null
		col = _outline(file)
		if col.is_empty():
			return add(parent, box, xfs, nm)
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Layers.PROPS | Layers.SOLID
	body.collision_mask = 0
	body.set_meta(&"per", col.size())
	for xf: Transform3D in xfs:
		for c: Array in col:
			var cs := CollisionShape3D.new()
			cs.shape = c[0]
			cs.transform = xf * (c[1] as Transform3D)
			cs.disabled = box.has_volume() and box.size.y * absf(xf.basis.get_scale().y) < MIN_H      # (a small copy of an outlined prop is stepped over, as a box's is)
			body.add_child(cs)
	parent.add_child(body)
	return body


## The prop's outline as one hull ([[Shape3D, Transform3D]], as _colonly gives), for those a box or a drum would stop you well off:
## a grave mound, a cairn, a plough, a scarecrow (prop_hulls.gd, written by tools/prop_hulls.py).
static func _outline(file: String) -> Array:
	var f := file.trim_suffix(".glb")
	if not PropHulls.HULLS.has(f):
		return []
	var key := "h|" + f
	if not _shapes.has(key):
		var n: Array = PropHulls.HULLS[f]
		var pts := PackedVector3Array()
		@warning_ignore("integer_division")
		for i in n.size() / 3:
			pts.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
		var h := ConvexPolygonShape3D.new()
		h.points = pts
		_shapes[key] = h
	return [[_shapes[key], Transform3D.IDENTITY]]


static func _colonly(file: String) -> Array:
	var f := file.trim_suffix(".glb")
	if not _col.has(f):
		var out: Array = []
		var ps := load("res://art/models/props/%s.glb" % f) as PackedScene if ResourceLoader.exists("res://art/models/props/%s.glb" % f) else null
		if ps != null:
			var root := ps.instantiate()
			for n in root.find_children("*", "CollisionShape3D", true, false):
				var xf := Transform3D.IDENTITY
				var q: Node = n
				while q != null and q != root:
					if q is Node3D:
						xf = (q as Node3D).transform * xf
					q = q.get_parent()
				if (n as CollisionShape3D).shape != null:
					out.append([(n as CollisionShape3D).shape, xf])
			root.free()
		_col[f] = out
	return _col[f]


## The parts' merged box ([{mesh}, ..] as SiteProps.parts gives them).
static func box_of(parts: Array) -> AABB:
	var box := AABB()
	for i in parts.size():
		var b: AABB = ((parts[i] as Dictionary).mesh as Mesh).get_aabb()
		box = b if i == 0 else box.merge(b)
	return box


static func shape(size: Vector3) -> Shape3D:
	var wide := maxf(size.x, size.z)
	var is_round := minf(size.x, size.z) > wide * 0.82
	var key := "%s|%d|%d|%d" % ["c" if is_round else "b", roundi(size.x * 100.0), roundi(size.y * 100.0), roundi(size.z * 100.0)]
	if not _shapes.has(key):
		if is_round:
			var c := CylinderShape3D.new()
			c.radius = wide * 0.5 * PULL
			c.height = size.y
			_shapes[key] = c
		else:
			var b := BoxShape3D.new()
			b.size = Vector3(size.x * PULL, size.y, size.z * PULL)
			_shapes[key] = b
	return _shapes[key]


## FinalSeat moved instance `i` of `mmi` by `dy`: its shape goes with it (meta `solids`, set by the placer).
static func follow(mmi: Node, i: int, dy: float) -> void:
	if not mmi.has_meta(&"solids"):                     # (get_meta with a null default still errors when the key is missing)
		return
	var body := mmi.get_meta(&"solids") as StaticBody3D
	if body == null or not is_instance_valid(body):
		return
	var per := int(body.get_meta(&"per", 1))
	for k in range(i * per, mini((i + 1) * per, body.get_child_count())):
		(body.get_child(k) as Node3D).position.y += dy


## Turn the closed pieces of a triangle solid that are wound inside out the right way round (24 Dec: the Kindled Keg's walls, in
## tavern_shell.glb). A triangle stops a body, a ray and the camera from its front only, so an inside-out wall lets the wanderer
## through its outer face and holds him at its inner one: he stood in the wall's thickness and could walk neither way.
static func right_way_round(sh: ConcavePolygonShape3D) -> int:
	var f := sh.get_faces()
	var ids := {}
	var up := PackedInt32Array()          # corners that meet are one piece (union by the lowest corner)
	var at := PackedInt32Array()
	at.resize(f.size())
	for i in f.size():
		var k := Vector3i((f[i] * 1000.0).round())
		if not ids.has(k):
			ids[k] = up.size()
			up.append(up.size())
		at[i] = ids[k]
	for t in range(0, f.size(), 3):
		var a := _root(up, at[t])
		for c in 2:
			var b := _root(up, at[t + 1 + c])
			up[maxi(a, b)] = mini(a, b)
			a = mini(a, b)
	var vol := {}                         # a piece's signed volume: above nothing, its faces look inwards
	var open := {}                        # and what its faces' areas leave over: nothing, if it is closed
	var area := {}
	for t in range(0, f.size(), 3):
		var r := _root(up, at[t])
		var n := (f[t + 1] - f[t]).cross(f[t + 2] - f[t]) * 0.5
		vol[r] = float(vol.get(r, 0.0)) + (f[t] - f[0]).dot(n) / 3.0
		open[r] = (open.get(r, Vector3.ZERO) as Vector3) + n
		area[r] = float(area.get(r, 0.0)) + n.length()
	var turned := {}
	for t in range(0, f.size(), 3):
		var r := _root(up, at[t])
		if float(vol[r]) > 0.001 and (open[r] as Vector3).length() < float(area[r]) * 0.02:
			var b := f[t + 1]
			f[t + 1] = f[t + 2]
			f[t + 2] = b
			turned[r] = true
	if not turned.is_empty():
		sh.set_faces(f)
	return turned.size()


static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


## A drawn piece as its own triangles (a heap of rubble, a fallen length of wall): a body under `mi`'s parent with `mi`'s faces
## baked in world space, so the wanderer climbs onto it or walks round it, never into it (Luke, 1 Dec, the White Pans' March Wall
## fall: "I shouldn't be able to stand in here", sunk to the waist in the tumbled slabs).
## `into`: the node the body goes under (default `mi`'s parent; given, `mi` must be in the tree: a scaled model's own parts).
## `layer`: WORLD, or PROPS for thin lattices, spires and corbels (the camera arm meets WORLD only: it would snap in at each strut).
static func trimesh(mi: MeshInstance3D, nm := "TrimeshSolid", into: Node3D = null, layer := Layers.WORLD) -> StaticBody3D:
	if off() or mi == null or mi.mesh == null:
		return null
	var faces := mi.mesh.get_faces()
	var xf := mi.transform if into == null else into.global_transform.affine_inverse() * mi.global_transform
	for i in faces.size():
		faces[i] = xf * faces[i]
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = layer
	body.collision_mask = 0
	body.add_child(cs)
	(mi.get_parent() if into == null else into).add_child(body)
	return body


## The glass of a drawn building (`mi`'s surfaces whose material is named one of `names`) as a body of its own triangles: the box
## tables of the walls leave a window's opening free (24 Dec: he climbed into the boiling house through its panes).
static func glass(mi: MeshInstance3D, names: Array, nm := "WindowSolids") -> StaticBody3D:
	if off() or mi == null or mi.mesh == null:
		return null
	var faces := PackedVector3Array()
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m == null or not names.has(m.resource_name):
			continue
		var arr := mi.mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
			for j in (idx as PackedInt32Array):
				faces.append(mi.transform * v[j])
		else:
			faces.append_array(mi.transform * v)
	if faces.is_empty():
		return null
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_child(cs)
	mi.get_parent().add_child(body)
	return body
