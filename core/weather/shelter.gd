extends Node
## SHELTER (1 Dec, Luke: "is under any shelter does the weather react appropriately?"). What is over the wanderer and over the ground round
## him, measured once and read by everything the sky drops. Only registered rooms and the land over a crypt were shelter (Weather's `shut`);
## the rest was one ray straight up from the CAMERA on the world layer, so under a porch or a bridge the rain fell on screen until the
## camera tucked in, then snapped off; stalls, awnings and crowns counted for nothing; the robe soaked and snow lay under every porch.
##   WxState.cover   0..1 at the wanderer: five rays straight up from his head (the centre and a 0.6 m ring, to 25 m) on the world and the
##                   props (roofs, porches, bridges, stalls, awnings), and where a ray is open, the tree crown over that point (a crown
##                   catches ~0.65 at its middle, thinning to its rim; dead snags none). The share caught, eased over EASE_S so a roof's
##                   edge fades. `roof` is the solid share alone (Weather hears rain on a roof rather than on leaves).
##   cover_shelter   a shader global: an N x N map at CELL m round him (surface_cover.gdshaderinc cover_roofed). Per cell the underside of
##                   what stands over the ground (a ray down finds a top over 1.2 m up, a ray up from 1 m finds air under it: a roof, a
##                   stall's cloth, a bridge's deck; a boulder or a wall is solid to the ground and is not), else a crown. The snow, the
##                   wet, the puddles and their rain rings thin by its catch under it; the falling drops (weather_mote.gdshaderinc, weather_air
##                   .gdshader) and the splashes (catch_at) are taken out under it, so rain falls past the eave and not under it.
##                   The cells it has not seen yet first (nearest him first), then the rest over again, PER_TICK cells a tick; a new
##                   sweep only when he walks RESWEEP off its centre or the weather turns. What lies on the ground reads it blended
##                   between cells and thinning out from 12 to 19 m of the eye (cover_roofed), inside the map's edge (never nearer
##                   than 24 m of him), so no patch under a crown or a porch flips from white to bare as the map moves on.
## Cost: 10 Hz x 5 up-rays, and while a sweep runs (~6 s) ~40-80 cell rays and one 36 KB texture upload a tick. Built by Weather
## (always, --scape-off too); `trees` is the struck-trees grid (weather_trees.gd) when the lightning runs, else no crowns. Load by path.

const WxState := preload("res://core/weather/wx_state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const TICK := 0.1                      ## s between measures (10 Hz)
const HEAD := 1.7                      ## m over his feet
const RING := 0.6                      ## m: the four rays round the centre one
const UP := 25.0                       ## m: how far up a roof counts
const EASE_S := 0.4                    ## s from open to roofed
const N := 48                          ## map cells a side: 60 m (the shaders ask the texture its size)
const CELL := 1.25                     ## m a cell (cover_roofed, weather_air.gdshader and mote_roofed have it too)
const PER_TICK := 40                   ## cells laid a tick: the 5-cell strip a step of the map uncovers in under a second
const CROWN_K := 0.65                  ## a crown's catch at its middle
const CROWN_MAX := 0.8                 ## overlapping crowns catch at most this
const ROOF_LOW := 1.9                  ## m over the ground: what hangs lower is furniture while something higher stands over it
const RESWEEP := 6.0                   ## m he walks off the sweep's centre before it starts again from him

## A roof the rays can find over cloth or boards that had no collider (1 Dec): market_stall_a/b/c.glb (props_market.py; its own -colonly
## is the counter alone) as [centre, size, tilt about x] in the model's frame: the counter, the plank back, and the awning, a thin slab
## under the cloth that slopes 3.05 m at the back to 1.95 m at the front lip, cut short so all of it stands over 2.1 m (no one walks
## into it: the head clears it, the counter stops him first).
const STALL_COUNTER := [Vector3(0, 0.5, 0.5), Vector3(3.0, 1.0, 0.85), 0.0]
const STALL_BACK := [Vector3(0, 1.15, -0.86), Vector3(3.0, 2.3, 0.14), 0.0]
const STALL_AWNING := [Vector3(0, 2.62, 0.0), Vector3(3.4, 0.06, 2.2), 0.43]

## Models drawn with a roof their own collision leaves out (1 Dec, Luke under Hearthward's gate in a storm: "underneath shelter, but
## rain"; found by zz/roof_scan.gd). Wherever one is placed (PropModels.commit, WestKit.place, W2.place, EastKit.piece: the key is the
## file, or "file:piece" for a kit's piece) its roof faces (_roofs_in), all of a face over ROOF_MIN above the placement's origin, become
## a trimesh on Layers.PROPS (roof_faces / roof_body): the undersides, a single-sided roof's top. Nothing under ROOF_MIN is added, nor
## a face with a floor of the model under ROOF_HEAD beneath it, so no one walks into it. A model placed by hand calls roof_of itself (the Drowned Nave).
const ROOFED := ["village_gate.glb", "hw_well.glb", "hw_forge.glb", "hw_shrine.glb", "market_stall_a.glb", "market_stall_b.glb", "market_stall_c.glb",
	"cottage_cobb.glb", "cottage_harrow.glb",
	"weirford_inn.glb", "weirford_smithy.glb", "weirford_stables.glb", "weirford_cot_a.glb", "weirford_cot_b.glb", "weirford_watch_hut.glb",
	"salt_ship.glb", "reach_w_keep.glb", "vista_cairn_tower.glb", "vista_southwood.glb",
	"r37e_hamlet.glb:House_A", "r37e_hamlet.glb:House_B", "r37e_hamlet.glb:House_C", "r37e_hamlet.glb:Drying_Shed", "r37e_hamlet.glb:Stall",
	"r37e_works.glb:Salt_Shed", "r37e_works.glb:Pump_Tower", "r37e_saltworks.glb:Works_Hall"]
const ROOF_MIN := 2.1
const ROOF_HEAD := 2.0                 ## m: a face with a floor of its model this near under it is in the walk (a lid), not a roof
const ROOF_WALK := 0.9                 ## a face this flat (normal y, ~25 deg) is a floor one stands on (a roof's slope is not)
const ROOF_GRID := 0.25                ## m: the model's faces are compared over the centres of cells this size
static var _roof_local := {}           ## mesh path, or a model's file and meshes -> its roof faces (model frame); bounded, no RIDs

var trees: Node                        ## weather_trees.gd (its `within`), or null
var cover := 0.0                       ## eased (WxState.cover)
var roof := 0.0                        ## eased: the solid share
var rays := 0                          ## cast so far (tests)
var sweeps := 0                        ## sweeps started (tests)
var _t := 0.0
var _q := PhysicsRayQueryParameters3D.new()
var _img: Image
var _tex: ImageTexture
var _order: Array[Vector2i] = []       ## window offsets, nearest the centre first
var _todo: Array[Vector2i] = []        ## the cells this sweep still has to lay, the ones the map has not seen first
var _i := 0
var _laid := PackedInt32Array()        ## by slot: the cell (its key) the map holds there, -1 none
var _c0 := Vector2i.ZERO               ## the sweep's window origin (cells)
var _at := Vector3.INF                 ## where the sweep started
var _wx := ""                          ## the weather (WxState.dominant) it was laid under
var _top := PackedVector3Array()       ## by slot: what the rain lands on over the cell when that is not the land itself (a roof, a bridge's deck, a stall's cloth,
                                       ## paving, steps): (its slope along x, its height at the cell's middle or NAN, its slope along z). From the same ray down
var _hit_top := Vector3(0.0, NAN, 0.0) ## the last ray down's
var _crown := PackedFloat32Array()     ## the crowns' catch over each cell (by slot, as the map: a cell keeps its own while it is in the window)
var _crown_y := PackedFloat32Array()   ## the crowns' top there
var _trees_n := 0                      ## the trees the crowns were stamped from (the grid fills in slices as the Realm comes up)
var _kr := {}                          ## tree kind id -> [crown radius, trunk radius] at its own scale
var _rooms: Array = []                 ## the rooms (Interiors) that reach into the window and stand on the land: under their ceilings nothing falls, whatever their colliders are
var _sunk := false                     ## the sweep began with him under the land or a roof (a cave's or a hall's mouth and rooms): see _sweep


## One body on Layers.PROPS under `parent` with `boxes` ([centre, size, tilt about x], the model's frame) at each of `xfs` (Transform3D
## in `parent`'s frame, scale included). Meta `per` (boxes a placement) lets FinalSeat move a placement's shapes with it.
static func bodies(parent: Node3D, xfs: Array, boxes: Array, nm := "Roofs") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Layers.PROPS
	body.collision_mask = 0
	body.set_meta(&"per", boxes.size())
	for xf: Transform3D in xfs:
		var s := xf.basis.get_scale()
		for b: Array in boxes:
			var sh := BoxShape3D.new()
			sh.size = (b[1] as Vector3) * s
			var cs := CollisionShape3D.new()
			cs.shape = sh
			cs.transform = Transform3D(xf.basis.orthonormalized() * Basis(Vector3.RIGHT, float(b[2])), xf * (b[0] as Vector3))
			body.add_child(cs)
	parent.add_child(body)
	return body


## A market stall's bodies: the awning, and the counter and back too when the placer gives it none of its own.
static func stall_bodies(parent: Node3D, xfs: Array, whole := true, nm := "StallSolids") -> StaticBody3D:
	return bodies(parent, xfs, [STALL_COUNTER, STALL_BACK, STALL_AWNING] if whole else [STALL_AWNING], nm)


## Is `file` (a path or a name; with `piece` for a kit's piece) one of ROOFED?
static func roofed(file: String, piece := "") -> bool:
	return ROOFED.has(file.get_file() + (":" + piece if piece != "" else ""))


## `mesh` placed at `xf` (the model's frame in the body's parent's): its roof faces (_roofs_in) that stand wholly over ROOF_MIN above
## `base_y` (the model's origin on its ground: `xf.origin.y` when NAN), appended to `out`.
static func roof_faces(mesh: Mesh, xf: Transform3D, out: PackedVector3Array, base_y := NAN) -> void:
	if mesh == null:
		return
	var key := mesh.resource_path                  # (no Mesh held in a static; one with no path is judged afresh, not kept)
	var f: PackedVector3Array = _roof_local[key] if _roof_local.has(key) else _roofs_in(mesh.get_faces())
	if key != "":
		_roof_local[key] = f
	_over(f, xf, out, base_y)


## The faces `f` (model frame) at `xf` that stand wholly over ROOF_MIN above `base_y`, appended to `out`.
static func _over(f: PackedVector3Array, xf: Transform3D, out: PackedVector3Array, base_y: float) -> void:
	var top := (xf.origin.y if is_nan(base_y) else base_y) + ROOF_MIN
	for i in range(0, f.size(), 3):
		var a := xf * f[i]
		var b := xf * f[i + 1]
		var c := xf * f[i + 2]
		if minf(a.y, minf(b.y, c.y)) > top:
			out.append(a)
			out.append(b)
			out.append(c)


## Of one model's faces (`all`, its frame, y up) those a roof is made of (1 Dec audit 2: every face facing up or down was kept, so a
## floor over 2.1 m grew lids on its parapets, treads and clutter, and the ship's rigging hung one in the deck's walk): a face facing
## down (an underside, a ceiling), or up with nothing of the model over it (a single-sided roof's top), and in either case no floor
## (a face facing up, flatter than ROOF_WALK) within ROOF_HEAD under it. Judged over the ROOF_GRID cell centres the face covers, by
## the most of them for what is over it, by any of them for a floor under it (a face too small to cover one: its plane over its centre's cell).
static func _roofs_in(all: PackedVector3Array) -> PackedVector3Array:
	var g := ROOF_GRID
	var top := {}                                  # cell -> the highest face over its centre
	var walk := {}                                 # cell -> the floors' heights over its centre
	var at := PackedInt32Array()                   # per candidate: its first vertex, then its first sample, its sample count, up
	var sk := PackedInt64Array()                   # samples: cell key, height
	var sy := PackedFloat32Array()
	for i in range(0, all.size(), 3):
		var a := all[i]
		var b := all[i + 1]
		var c := all[i + 2]
		var n := (c - a).cross(b - a)              # (outward: Godot's front faces wind clockwise)
		if n.length_squared() <= 1e-12 or absf(n.normalized().y) <= 0.35:
			continue
		var s0 := sk.size()
		for ix in range(ceili(minf(a.x, minf(b.x, c.x)) / g - 0.5), floori(maxf(a.x, maxf(b.x, c.x)) / g - 0.5) + 1):
			for iz in range(ceili(minf(a.z, minf(b.z, c.z)) / g - 0.5), floori(maxf(a.z, maxf(b.z, c.z)) / g - 0.5) + 1):
				var p := Vector2((ix + 0.5) * g, (iz + 0.5) * g)
				if Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
					sk.append((ix << 32) | (iz & 0xFFFFFFFF))
					sy.append(a.y - (n.x * (p.x - a.x) + n.z * (p.y - a.z)) / n.y)
		var tiny := sk.size() == s0
		if tiny:
			var m := (a + b + c) / 3.0
			var ix := floori(m.x / g)
			var iz := floori(m.z / g)
			sk.append((ix << 32) | (iz & 0xFFFFFFFF))
			sy.append(a.y - (n.x * ((ix + 0.5) * g - a.x) + n.z * ((iz + 0.5) * g - a.z)) / n.y)
		var up := n.y > 0.0
		var flat := up and n.normalized().y > ROOF_WALK
		for j in range(s0, sk.size()):
			if not tiny:                           # (a tiny face's plane, carried off it, is no height to be under)
				top[sk[j]] = maxf(float(top.get(sk[j], -INF)), sy[j])
			if flat:
				if not walk.has(sk[j]):
					walk[sk[j]] = []                   # (an Array: a packed one read from a Dictionary is a copy)
				(walk[sk[j]] as Array).append(sy[j])
		at.append(i)
		at.append(s0)
		at.append(sk.size() - s0)
		at.append(1 if up else 0)
	for k: int in walk:
		(walk[k] as Array).sort()
	var keep := PackedVector3Array()
	for q in range(0, at.size(), 4):
		var over := 0
		var lid := false
		for j in range(at[q + 1], at[q + 1] + at[q + 2]):
			var y := sy[j]
			var w: Array = walk.get(sk[j], [])
			var wi := w.bsearch(y - 0.1)
			lid = lid or (wi > 0 and float(w[wi - 1]) > y - ROOF_HEAD)
			if at[q + 3] == 1 and float(top.get(sk[j], -INF)) > y + 0.1:
				over += 1
		if not lid and over * 2 <= at[q + 2]:
			keep.append(all[at[q]])
			keep.append(all[at[q] + 1])
			keep.append(all[at[q] + 2])
	return keep


## The faces (parent's frame) as one trimesh body on Layers.PROPS, solid from either side; null when there are none.
static func roof_body(parent: Node3D, faces: PackedVector3Array, nm := "RoofFaces") -> StaticBody3D:
	if faces.is_empty():
		return null
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Layers.PROPS
	body.collision_mask = 0
	body.add_child(cs)
	parent.add_child(body)
	return body


## A placed model's roof (`root`, a glb instance under `parent`, both in the tree): its drawn meshes' roof faces, judged as one model,
## in one body under `parent` (not the root: a kit may merge and free it). Collision meshes, the LODs, a far shell (`Far__`, which
## its placer takes out after: the Broken Keep's KeepFar made 42 floating lids) and what moves or glows (w2c/w2e, as W2.place) are left out.
static func roof_of(parent: Node3D, root: Node3D) -> void:
	var to_root := root.global_transform.affine_inverse()
	var mis: Array[MeshInstance3D] = []
	var key := root.scene_file_path
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if mi.mesh == null or mi.get_parent() is StaticBody3D or mi.is_queued_for_deletion() or not mi.visible or nm.contains("-colonly") or nm.contains("_LOD") or nm.contains("Far__"):
			continue
		var soft := false
		for si in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(si)
			soft = soft or (sm != null and (sm.resource_name.begins_with("w2c") or sm.resource_name.begins_with("w2e")))
		if not soft:
			mis.append(mi)
			key += "|" + nm
	var f: PackedVector3Array = _roof_local.get(key, PackedVector3Array())
	if not _roof_local.has(key):
		var all := PackedVector3Array()
		for mi in mis:
			all.append_array((to_root * mi.global_transform) * mi.mesh.get_faces())
		f = _roofs_in(all)
		if root.scene_file_path != "":
			_roof_local[key] = f                    # (kept across nights: one entry a model, ~0.45 s for all of them to judge)
	var inv := parent.global_transform.affine_inverse()
	var faces := PackedVector3Array()
	_over(f, inv * root.global_transform, faces, (inv * root.global_position).y)
	roof_body(parent, faces, "RoofFaces_" + String(root.name))


func _ready() -> void:
	name = "Shelter"
	_t = TickPhase.first(self, TICK)
	_q.collision_mask = Layers.WORLD | Layers.PROPS
	_img = Image.create(N, N, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	RenderingServer.global_shader_parameter_set("cover_shelter", _tex)
	for x in N:
		for z in N:
			_order.append(Vector2i(x, z))
	var h := N / 2
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - Vector2i(h, h)).length_squared() < (b - Vector2i(h, h)).length_squared())
	_crown.resize(N * N)
	_crown_y.resize(N * N)
	_laid.resize(N * N)
	_laid.fill(-1)
	_top.resize(N * N)
	_top.fill(Vector3(0.0, NAN, 0.0))
	WxState.cover = 0.0


func _exit_tree() -> void:
	WxState.cover = 0.0
	RenderingServer.global_shader_parameter_set("cover_shelter", load("res://core/world/reactive/blank.png"))


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, TICK)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var sp := Phys.space(self)
	if p == null or sp == null:
		return
	_q.exclude = [(p as CollisionObject3D).get_rid()] if p is CollisionObject3D else []
	var at := p.global_position
	if Vector2(at.x - _at.x, at.z - _at.z).length() > RESWEEP or absf(at.y - _at.y) > 2.0 or _sunk_at(at) != _sunk or WxState.dominant != _wx:
		_begin(at)                                 # (a finished sweep rests: no rays, no upload, until he moves on or the weather turns)
	_measure(sp, at)
	_sweep(sp)


## His share of the sky caught: the five rays up, a crown where a ray is open.
func _measure(sp: PhysicsDirectSpaceState3D, at: Vector3) -> void:
	var head := at + Vector3(0, HEAD, 0)
	var solid := 0.0
	var crown := 0.0
	for k in 5:
		var o := head if k == 0 else head + Vector3(cos(k * TAU / 4.0), 0.0, sin(k * TAU / 4.0)) * RING
		_q.from = o
		_q.to = o + Vector3(0, UP, 0)
		rays += 1
		if not sp.intersect_ray(_q).is_empty():
			solid += 0.2
			continue
		var i := _cell_i(o.x, o.z)
		if i >= 0 and o.y < _crown_y[i]:
			crown += 0.2 * _crown[i]
	var step := TICK / EASE_S
	roof = move_toward(roof, solid, step)
	cover = move_toward(cover, solid + crown, step)
	WxState.cover = cover


## A new sweep round `at`: the window moves to him. The cells it has not seen are laid first and the crowns over them stamped (a tree
## that reaches none of them is passed over); then the rest once more.
func _begin(at: Vector3) -> void:
	var y0 := _at.y
	_at = at
	_wx = WxState.dominant
	sweeps += 1
	var here := Rect2i(Vector2i(floori(at.x / CELL), floori(at.z / CELL)) - Vector2i(N / 2, N / 2), Vector2i(N, N))
	var tn: int = trees.count() if trees != null else 0
	var both := here.intersection(Rect2i(_c0, Vector2i(N, N))) if tn == _trees_n and _i > 0 else Rect2i()      # (the cells whose crowns are known)
	_trees_n = tn
	_i = 0
	_c0 = here.position
	var sunk := _sunk_at(at)
	if sunk != _sunk or absf(at.y - y0) > 2.0:
		_laid.fill(-1)                              # (another floor: every cell is judged again from it, nearest him first)
	_sunk = sunk
	var old: Array[Vector2i] = []
	_todo.clear()
	for o in _order:
		var c := _c0 + o
		var j := _slot(c)
		if _laid[j] == _key(c):
			old.append(c)
		else:
			_todo.append(c)
		if not both.has_point(c):
			_crown[j] = 0.0
			_crown_y[j] = -10000.0
	_todo.append_array(old)
	_rooms.clear()
	for id: String in Interiors.rooms():
		var r: Dictionary = Interiors.rooms()[id]
		var rc: Vector3 = r.c
		if Vector2(rc.x - at.x, rc.z - at.z).length() < N * CELL * 0.75 + sqrt(float(r.r2)) and rc.y > RL.height_at(rc.x, rc.z) - 1.0:
			_rooms.append(r)
	if trees == null:
		return
	var half := N * CELL * 0.5
	for ti: int in trees.within(Vector2(at.x, at.z), half + 6.0):
		var t: Array = Flora.trees[ti]
		var id := String(t[1])
		if id.begins_with("snag"):
			continue                                # a dead tree catches nothing
		var kr: Array = _kr.get(id, [])
		if kr.is_empty():
			var d := TreeGen.kind(id)
			kr = [float(d.get("spread", 2.0)), maxf(float(d.get("r", 0.0)), 0.01)]
			_kr[id] = kr
		var b: Vector3 = t[0]
		var rc := clampf(float(kr[0]) * float(t[2]) / float(kr[1]), 1.0, 7.0) if float(t[2]) > 0.0 else float(kr[0])
		var top := b.y + float(t[3])
		var n := ceili(rc / CELL)
		var box := here.intersection(Rect2i(floori(b.x / CELL) - n, floori(b.z / CELL) - n, n * 2 + 1, n * 2 + 1))
		if both.encloses(box):
			continue                                # (every cell under it was stamped when the map first saw it)
		for cx in range(box.position.x, box.end.x):
			for cz in range(box.position.y, box.end.y):
				if both.has_point(Vector2i(cx, cz)):
					continue
				var r := Vector2((cx + 0.5) * CELL - b.x, (cz + 0.5) * CELL - b.z).length() / rc
				if r >= 1.0:
					continue
				var j := _slot(Vector2i(cx, cz))
				_crown[j] = minf(1.0 - (1.0 - _crown[j]) * (1.0 - CROWN_K * sqrt(1.0 - r * r)), CROWN_MAX)
				_crown_y[j] = maxf(_crown_y[j], top)


## A cell's place in the map and the crown arrays (toroidal).
static func _slot(c: Vector2i) -> int:
	return posmod(c.y, N) * N + posmod(c.x, N)


static func _key(c: Vector2i) -> int:
	return (c.x + 4096) * 8192 + c.y + 4096


## Is he under the land (in a cave's or hall's rooms) or under a roof (a mouth's lintel, whose row of land is cut away)?
func _sunk_at(at: Vector3) -> bool:
	return at.y < RL.height_at(at.x, at.z) - 1.0 or roof > 0.5


## The map's catch at a world point (0 open, or off the map; 1 under a roof): what the splashes ask.
func catch_at(x: float, y: float, z: float) -> float:
	var cx := floori(x / CELL)
	var cz := floori(z / CELL)
	var c := _img.get_pixel(posmod(cx, N), posmod(cz, N))
	return c.a if absf(c.r - cx) < 0.5 and absf(c.g - cz) < 0.5 and y < c.b else 0.0


## The map's texel for cell `c`: (cell x, cell z, the height under which it is sheltered, its catch), all nought where it holds another.
func cell(c: Vector2i) -> Color:
	var v := _img.get_pixel(posmod(c.x, N), posmod(c.y, N))
	return v if absf(v.r - c.x) < 0.5 and absf(v.g - c.y) < 0.5 else Color(0, 0, 0, 0)


## The sweep has gone round (every cell laid).
func swept() -> bool:
	return _i >= _todo.size()


## The height rain lands at over (x, z) when something of the world's stands over the land there (a roof, a deck, paving, a step); NAN on the
## bare land, under the land, and past the middle of its cell's edge (a cell knows only its middle: no splash hangs off an eave).
func top_at(x: float, z: float) -> float:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	var k := _slot(c)
	if _laid[k] != _key(c):
		return NAN
	var t := _top[k]
	var dx := x - (c.x + 0.5) * CELL
	var dz := z - (c.y + 0.5) * CELL
	if is_nan(t.y) or maxf(absf(dx), absf(dz)) > CELL * 0.44:
		return NAN
	return t.y + t.x * dx + t.z * dz


func _cell_i(x: float, z: float) -> int:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	return _slot(c) if Rect2i(_c0, Vector2i(N, N)).has_point(c) else -1


## The next PER_TICK cells of the sweep: (cell x, cell z, the height under which it is sheltered, its catch).
func _sweep(sp: PhysicsDirectSpaceState3D) -> void:
	if _i >= _todo.size():
		return
	var end := mini(_i + PER_TICK, _todo.size())
	for j in range(_i, end):
		var c := _todo[j]
		var x := (c.x + 0.5) * CELL
		var z := (c.y + 0.5) * CELL
		var gy := RL.height_at(x, z)
		# (TA7, 1 Dec: rain fell under a cave mouth's lintel and in its rooms) under the land the rays start from his own floor, not the
		# hill's top: the hill over a cave's room is its roof, the lintel over its mouth is one; a cell of open trench lies under him
		if _sunk:
			gy = minf(gy, _at.y)
		var under := _ceiling(x, z)
		_hit_top = Vector3(0.0, NAN, 0.0)
		if is_nan(under):
			under = _underside(sp, x, z, gy)
		_top[_slot(c)] = _hit_top
		var px := Color(c.x, c.y, under - 0.25, 1.0)
		if is_nan(under):
			var k := _slot(c)
			px = Color(c.x, c.y, _crown_y[k] * 0.6 + gy * 0.4, _crown[k])     # (under the crown's lower part: not on its own top)
		_img.set_pixel(posmod(c.x, N), posmod(c.y, N), px)
		_laid[_slot(c)] = _key(c)
	_i = end
	_tex.update(_img.duplicate() as Image)         # a copy: the render thread uploads it later (W41)


## The ceiling of the room (x, z) stands in, NAN in none.
func _ceiling(x: float, z: float) -> float:
	for r: Dictionary in _rooms:
		var c: Vector3 = r.c
		var h: Vector3 = r.half
		var l := (r.inv as Transform3D) * Vector3(x, c.y, z)
		if absf(l.x) <= h.x and absf(l.z) <= h.z:
			return c.y + h.y
	return NAN


## The underside of a roof over (x, z), NAN when open sky or something solid to the ground stands there.
func _underside(sp: PhysicsDirectSpaceState3D, x: float, z: float, gy: float) -> float:
	# (TA7, 2 Dec: under the land the ray down began inside the hill and passed the cave sculpt's ceiling from its back, found only the
	# floor slab, and every cell of the room read open: drizzle fell in the first room) sunk, a ray UP from his floor finds the room's
	# ceiling (or the hill's underside over solid rock) first; nothing over it (the open trench) is judged as in the open below
	if _sunk:
		var c := _over_head(sp, x, z, gy, gy + UP)
		if not is_nan(c):
			return c
	_q.from = Vector3(x, gy + UP, z)
	_q.to = Vector3(x, gy - 0.5, z)
	rays += 1
	var h := sp.intersect_ray(_q)
	if not h.is_empty() and not _sunk and (h.position as Vector3).y > gy + 0.06:
		var hn: Vector3 = h.normal
		if hn.y > 0.45:                            # (a wall's face or a steep spire: nothing splashes there)
			_hit_top = Vector3(-hn.x / hn.y, (h.position as Vector3).y, -hn.z / hn.y)
	if h.is_empty() or (h.position as Vector3).y < gy + 1.2:
		return NAN
	return _over_head(sp, x, z, gy, (h.position as Vector3).y + 0.05)      # from inside a boulder or a wall (convex) it sees nothing: solid, not a roof


## The first underside over (x, z) from 1 m up to `top`; NAN when none. In a room a table's or a counter's top is not its roof: past
## anything under ROOF_LOW the ray goes on (the Keg's bar read as a roof 1 m up, and the drops over it would have fallen in the room).
func _over_head(sp: PhysicsDirectSpaceState3D, x: float, z: float, gy: float, top: float) -> float:
	var y := gy + 1.0
	var low := NAN
	while y < top:
		_q.from = Vector3(x, y, z)
		_q.to = Vector3(x, top, z)
		rays += 1
		var u := sp.intersect_ray(_q)
		if u.is_empty():
			return low
		y = (u.position as Vector3).y
		if y > gy + ROOF_LOW:
			return y
		low = y
		y += 0.05
	return low
