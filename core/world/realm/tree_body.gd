extends RefCounted
## A tree's body where its wood is (Luke, 24 Nov: "the stem has collision, but roots dont, or branches"): the capsules TreeGen
## recorded for the kind (kind(id).col: trunk, root flare and roots, low limbs) put under a StaticBody3D for one placed tree.
## A piece whose top stays under Y_LOW over the tree's foot is left open (a root the wanderer steps over, not a kerb to
## stumble on), and one wholly over Y_HIGH (a limb over the head) too. Shapes are shared by size. Load by path (no class_name).

const TREES := ["oak", "birch", "pine", "willow", "snag", "fruit", "cypress", "yew", "windtree", "sapling"]
const Y_LOW := 0.4
const Y_HIGH := 2.9

static var _shapes := {}                    ## Vector2i(radius cm, height 5 cm) -> CapsuleShape3D
static var _cyls := {}                      ## Vector2i(radius cm, height 5 cm) -> CylinderShape3D
static var _boxes := {}                     ## Vector3i(size, 5 cm) -> BoxShape3D


## A static body for trees under `host` (world layer, never a ledge), or the one already there by that name.
static func body(host: Node3D, nm := "TreeBody") -> StaticBody3D:
	var b := host.get_node_or_null(nm) as StaticBody3D
	if b == null:
		b = StaticBody3D.new()
		b.name = nm
		b.collision_layer = Layers.WORLD
		b.collision_mask = 0
		b.add_to_group(Groups.NO_LEDGE)
		host.add_child(b)
	return b


## True for a TreeGen id ("oak_3") whose wood is worth a body when a kit places it: a tree, a log or a stump.
static func is_wood(id: String) -> bool:
	var sp := id.substr(0, id.rfind("_"))
	return sp in TREES or sp == "log" or sp == "stump"


## True for a TreeGen id ("oak_3") of a tree species.
static func is_tree(id: String) -> bool:
	return id.substr(0, id.rfind("_")) in TREES


## Add the kind's capsules for the tree placed at `xf` (in `into`'s space) to `into`. Returns how many.
static func add(into: Node3D, kd: Dictionary, xf: Transform3D) -> int:
	var caps: Array = kd.get("col", [])
	if caps.is_empty():
		return 0
	var sc := xf.basis.get_scale().y
	var n := 0
	for c: Array in caps:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var r := float(c[2]) * sc
		var lo := minf(a.y, b.y) * sc
		var hi := maxf(a.y, b.y) * sc
		if hi + r < Y_LOW or lo - r > Y_HIGH:
			continue
		var wa := xf * a
		var wb := xf * b
		var axis := wb - wa
		var ln := axis.length()
		var dir := axis / ln if ln > 0.001 else Vector3.UP
		if dir.y < 0.0:
			dir = -dir                                    # a capsule is the same either way up
		var cs := CollisionShape3D.new()
		cs.shape = _capsule(r, ln + 2.0 * r)
		var basis := Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) < 0.9999 else Basis.IDENTITY
		cs.transform = Transform3D(basis, (wa + wb) * 0.5)
		into.add_child(cs)
		n += 1
	return n


static func _capsule(r: float, h: float) -> CapsuleShape3D:
	var key := Vector2i(roundi(r * 100.0), roundi(h * 20.0))
	var s: CapsuleShape3D = _shapes.get(key)
	if s == null:
		s = CapsuleShape3D.new()
		s.radius = maxf(float(key.x) / 100.0, 0.02)
		s.height = maxf(float(key.y) / 20.0, s.radius * 2.0)
		_shapes[key] = s
	return s


## A trunk's or a stump's cylinder, shared by size (to the centimetre of radius, 5 cm of height). The flora made a new shape for
## every trunk in the Realm: one resource and one physics-server shape each, tens of thousands that differ by a tree's scale.
static func cylinder(r: float, h: float) -> CylinderShape3D:
	var key := Vector2i(roundi(r * 100.0), roundi(h * 20.0))
	var s: CylinderShape3D = _cyls.get(key)
	if s == null:
		s = CylinderShape3D.new()
		s.radius = maxf(float(key.x) / 100.0, 0.02)
		s.height = maxf(float(key.y) / 20.0, 0.05)
		_cyls[key] = s
	return s


## A log's or a cut stone's box, shared by size (to 5 cm a side).
static func box(size: Vector3) -> BoxShape3D:
	var key := Vector3i(roundi(size.x * 20.0), roundi(size.y * 20.0), roundi(size.z * 20.0))
	var s: BoxShape3D = _boxes.get(key)
	if s == null:
		s = BoxShape3D.new()
		s.size = Vector3(maxf(float(key.x) / 20.0, 0.05), maxf(float(key.y) / 20.0, 0.05), maxf(float(key.z) / 20.0, 0.05))
		_boxes[key] = s
	return s
