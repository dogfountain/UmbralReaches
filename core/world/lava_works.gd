class_name LavaWorks
extends Node3D
## Makes the chasm lava a river held between rock: a subdivided surface (swells), a bank mask
## (distance from every shoreline and pier foot, sampled from the real collision once streamed
## areas have built) driving the shader's crust shelf and contact rim, rising embers, and two
## lava falls poured down the steepest chasm walls. Reuses the existing glow lights (no new ones).

const TaskLedger := preload("res://core/util/task_ledger.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://core/world/lava_works.gd"
const REACH := 7.0          ## metres over which the bank fades into open river
const CELL := 0.5            ## bank map resolution (1 m showed as a stair-stepped rim)
const BOX_MAX := 512         ## hits one query of the lava's box lists at most; what it found is left out of the next one
const BOX_ASKS := 60         ## queries before the box is called too full to know (then it is mapped again)

var _surface: MeshInstance3D
var _mat: ShaderMaterial
var _origin := Vector2.ZERO
var _size := Vector2.ONE
var _y := -15.5
var _last_solid := PackedByteArray()
var _slice := 0
## Bank mapping work per frame: in play, and under the loading screen where nothing is played (the second map was a 24 ms
## frame; then 2.5 ms a frame in play was 30 % of a 120 fps frame, for seconds after the cover lifted: perf audit PERF-5, 30 Nov).
const SLICE_US := 1000
const SLICE_COVER_US := 15000
var _realm := false             ## under the Realm: the first map waits for every collider of the build (_map_banks_run)
var _seen: Variant = null       ## the static colliders in the lava's box as the last map saw them (_colliders_in_box)
var _boxes := {}                ## collider id -> its world box, for those that came after the first map (a later map's cells)
var _task := -1                 ## the distance field's worker task (TaskLedger)
var _again := false             ## a check was asked for while a map ran (run once it lands)
var _unsteady := 0              ## maps in a row whose box changed while their rays ran (each asks for one more, twice at most)
var _checks_set := false
var _cx := 0.0                  ## the chasm's centreline x (the sheet's middle: the endgame stands Endgame.O east of where it was baked)


## Waits a frame once this frame's slice of mapping work is spent; true if it waited.
func _yield_if_spent() -> bool:
	# under the loading screen nothing is played: the map may take 15 ms a frame
	var covered := get_tree().get_first_node_in_group(&"loading_screen") != null
	if Time.get_ticks_usec() - _slice < (SLICE_COVER_US if covered else SLICE_US):
		return false
	await Phys.frame(get_tree())             # (the rays carry on in the physics window: physics runs on its own thread)
	_slice = Time.get_ticks_usec()
	return true


static func attach(root: Node) -> LavaWorks:
	var s := root.get_node_or_null("Zone/Lava/Surface") as MeshInstance3D
	if s == null or not (s.material_override is ShaderMaterial):
		return null
	var w := LavaWorks.new()
	w.name = "LavaWorks"
	w._surface = s
	root.add_child(w)
	return w


func _ready() -> void:
	add_to_group(&"lava_works")
	_mat = (_surface.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	_surface.material_override = _mat
	var pm := _surface.mesh as PlaneMesh
	_y = _surface.global_position.y
	_cx = _surface.global_position.x
	if pm:
		var m := pm.duplicate() as PlaneMesh
		m.subdivide_width = int(m.size.x / 1.5)
		m.subdivide_depth = int(m.size.y / 1.5)
		_surface.mesh = m
		_size = m.size
		_origin = Vector2(_surface.global_position.x - m.size.x * 0.5, _surface.global_position.z - m.size.y * 0.5)
	_mat.set_shader_parameter("bank_origin", _origin)
	_mat.set_shader_parameter("bank_size", _size)
	_embers()
	if Realm.module_on("rift") and ResourceLoader.exists(RIFT):
		_realm = true
		_realm_setup()
		return
	# streamed areas (the Ossuary's piers) build over the first seconds: map the banks twice
	get_tree().create_timer(2.5, false, true).timeout.connect(_map_banks)
	get_tree().create_timer(9.0, false, true).timeout.connect(_map_banks)
	get_tree().create_timer(3.0, false, true).timeout.connect(_falls)


const RIFT := "res://core/world/realm/realm_rift.gd"


## Under the Realm the rift module (RealmRift) builds the Cinder Way, the islands and the basalt in the lava after this node is ready, and
## says where the falls go and how the lava cools: wait for its meta "rift_lava" ({falls: [[z, side], ...], cool: Vector2(cool_z, hot_z),
## boils: [Vector3]}) on the zone root, then map the banks (twice, for the streamed Ossuary), set the cooling, pour the falls it asked
## for and churn the boils. Falls back to the old search after 60 s.
func _realm_setup() -> void:
	var root := get_parent()
	var t := 0.0
	# every resume below checks the node and the zone are still in the tree (a night freed mid-wait ends this coroutine)
	while is_instance_valid(root) and not root.has_meta("rift_lava") and t < 60.0:
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_inside_tree():
			return
		t += get_process_delta_time()
	if not is_instance_valid(root):
		return
	var spec: Dictionary = root.get_meta("rift_lava", {})
	await get_tree().create_timer(1.0, false, true).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_map_banks()                            # (it waits for the build's colliders; the checks after it are set when it lands)
	await get_tree().create_timer(0.5, false, true).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if spec.has("cool"):
		_cooling(spec.cool, spec.get("glows", []))
	if spec.has("falls"):
		_falls_at(spec.falls)
	else:
		_falls()
	for b: Vector3 in spec.get("boils", []):
		_boil(b)
	_bank_embers()


var _lava_z := Vector2(-INF, INF)          ## the z span that is hot (embers keep to it)


## One element, cooling (the Ashen Rift from scratch, 21 Nov): molten north of cool.y, crusted black south of cool.x (the village end). The
## shader crusts over; the embers keep to the hot reaches; the four glow lights go north with the heat (none over the south rim, where
## the crust only glows in its seams); the current runs south, from the falls under the summit towards the village.
func _cooling(cool: Vector2, spec_glows: Array) -> void:
	_mat.set_shader_parameter("heat_z0", cool.x)
	_mat.set_shader_parameter("heat_z1", cool.y)
	_mat.set_shader_parameter("flow_dir", Vector2(0.06, 1.0))
	_mat.set_shader_parameter("flow_rate", 0.55)
	_lava_z = Vector2(_origin.y, cool.x)
	var root := get_parent()
	var lz := (_lava_z.x + _lava_z.y) * 0.5
	var half := (_lava_z.y - _lava_z.x) * 0.5
	for e: Node in [get_node_or_null("Embers"), root.get_node_or_null("Zone/Lava/Embers")]:
		var gp := e as GPUParticles3D
		if gp == null or not (gp.process_material is ParticleProcessMaterial):
			continue
		var pm := (gp.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
		pm.emission_box_extents.z = half * 0.92
		gp.process_material = pm
		gp.global_position.z = lz
	# the glow lights (Zone/Lava/Glow0..3, made by the zone; lava.gd sets their strength) where the realm says (the lavafall, the lake)
	var at: Array = spec_glows
	for i in mini(at.size(), 4):
		var g := root.get_node_or_null("Zone/Lava/Glow%d" % i) as OmniLight3D
		if g:
			g.global_position = at[i][0]
			g.light_energy *= float(at[i][1])
	# the chasm's haze (Zone/Fog/ChasmHaze, made by the zone) was a violet mist for the starwater: now the lava's own smoke, ash-grey and
	# lit dull red from below, a little thinner so the low way reads through it
	var haze := root.get_node_or_null("Zone/Fog/ChasmHaze") as FogVolume
	if haze != null and haze.material is FogMaterial:
		var fm := (haze.material as FogMaterial).duplicate() as FogMaterial
		fm.albedo = Color(0.14, 0.11, 0.1)
		fm.emission = Color(0.09, 0.03, 0.012)
		fm.density = 0.045
		haze.material = fm


## Falls at the given [z, side] stations: at each, walk out from the river centre towards that
## wall to the last open lava before the rock, and pour from the lip above it (if the wall there
## rises far enough above the river to make a fall).
func _falls_at(list: Array) -> void:
	var space := get_world_3d().direct_space_state
	var n := 0
	for st: Array in list:
		var z: float = st[0]
		var side: float = st[1]
		var x := 0.0
		var open_x := INF
		var best := []
		while absf(x) < 44.0:
			x += side * 0.5
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(_cx + x, 60, z), Vector3(_cx + x, _y - 1, z), Layers.WORLD))
			if hit.is_empty() or (hit.position as Vector3).y < _y + 0.6:
				open_x = x
				continue
			if not String((hit.collider as Node).name).begins_with("Terrain"):
				continue                               # basalt, the way's rock: look past them
			var hy: float = (hit.position as Vector3).y
			if absf(x - open_x) <= 6.0 and hy > _y + 7.0:
				best = [Vector3(_cx + open_x + side * 0.8, hy, z), Vector3(-side, 0, 0), hy - _y]
				break
		if best.is_empty():
			print("LAVA no fall at z %.0f side %d (no wall high enough)" % [z, int(side)])
			continue
		_fall(best[0], best[1], float(best[2]))
		n += 1
	print("LAVA %d falls poured for the rift" % n)


## Lava welling up boiling out of the channel's floor at `p` (world, on the lava): a churning froth (the falls' pool shader), spits of
## embers and a thin smoke. No light.
func _boil(p: Vector3) -> void:
	var pool := MeshInstance3D.new()
	pool.name = "LavaBoil%d" % get_child_count()
	var pm := PlaneMesh.new()
	pm.size = Vector2(7.0, 7.0)
	pool.mesh = pm
	var psh := Shader.new()
	psh.code = POOL_SHADER
	var pmat := ShaderMaterial.new()
	pmat.shader = psh
	pool.material_override = pmat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)
	pool.global_position = Vector3(p.x, _y + 0.13, p.z)      # (over the sheet's highest swell, lava.gdshader `swell` 0.11: it sank under it a fifth of the time)
	var spit := Vfx.emitter(Color(1.8, 0.6, 0.1), {"count": 40, "life": 1.2, "speed": Vector2(1.5, 4.0), "size": 0.09, "gravity": -6.0, "radius": 1.6, "spread": 30.0})
	if spit:
		add_child(spit)
		spit.global_position = Vector3(p.x, _y + 0.1, p.z)
		spit.emitting = true
	print("LAVA boil at %s" % p.snapped(Vector3.ONE * 0.1))


## A second, denser ember field low over the river near both banks (the rift reads hotter).
func _bank_embers() -> void:
	for side: float in [-1.0, 1.0]:
		var e := Vfx.emitter(Color(1.7, 0.5, 0.1), {"count": 140, "life": 4.0, "speed": Vector2(0.5, 1.8), "size": 0.045, "gravity": 0.3, "radius": 1.0, "turbulence": true, "explosive": 0.0})
		if e == null:
			continue
		e.name = "BankEmbers"
		var pm := (e.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(3.0, 0.2, 50.0)
		e.process_material = pm
		e.visibility_aabb = AABB(Vector3(-6, -1, -54), Vector3(12, 16, 108))
		e.preprocess = 4.0
		add_child(e)
		if _lava_z.y < 0.0:                       # under the Realm: the hot reaches only
			pm.emission_box_extents.z = (_lava_z.y - _lava_z.x) * 0.5 * 0.85
			e.global_position = Vector3(_cx + side * 14.0, _y + 0.3, (_lava_z.x + _lava_z.y) * 0.5)
		else:
			e.global_position = Vector3(_cx + side * 14.0, _y + 0.3, -64.0)
		e.emitting = true


## Bank maps in flight: the loading screen holds its cover until the first one has landed (ui/loading_screen.gd
## finds this node in the "lava_works" group).
var mapping := 0


func _map_banks() -> void:
	if mapping > 0:
		_again = true                        # one map at a time (two cast the same rays twice): check again once it lands
		return
	mapping += 1
	await _map_banks_run()
	mapping -= 1
	if not is_inside_tree():
		return
	if _realm and not _checks_set:
		_checks_set = true
		_set_checks()
	if _again:
		_again = false
		_map_banks()


## After the first map (perf audit PERF-5, 30 Nov): the colliders in the lava's box are looked at again 8 s later and when the
## Realm's stream has built its last piece. Each look is one shape query; rays are cast only if a collider came, went or moved,
## and only over that collider's cells where it can be bounded. (Every second pass re-cast all 47,840 cells to find the same
## banks: "LAVA banks unchanged 184x260 (4612 ms of rays)", in play at 2.5 ms a frame.)
func _set_checks() -> void:
	get_tree().create_timer(8.0, false, true).timeout.connect(_map_banks)
	var root := get_parent()
	var rs := RealmStream.of(root)
	if rs != null and not root.has_meta(&"realm_streamed"):
		rs.drained.connect(_map_banks, CONNECT_ONE_SHOT)


func _map_banks_run() -> void:
	var t0 := Time.get_ticks_usec()
	var root := get_parent()
	var w := int(_size.x / CELL)
	var h := int(_size.y / CELL)
	var first := _last_solid.size() != w * h
	var key := ""
	if _realm and first:
		# Under the Realm the first map waits until every collider of the build is in: the nav's stage has started (its key
		# describes every WORLD collider, and keys this map in GenCache, so a warm boot casts no ray) or the build is done (a
		# night without the nav). It ran mid-build before, on a box still filling, which is why a second pass was needed.
		while is_inside_tree() and not root.has_meta("realm_done") and not _nav_keyed(root):
			await get_tree().process_frame
		if not is_inside_tree():
			return
		if _nav_keyed(root):
			key = "lava|%s|%s" % [RealmNav.info.key, [w, h, CELL, REACH, _origin, _y]]
	await Phys.window(get_tree())            # (the box query and the rays: physics runs on its own thread)
	if not is_inside_tree():
		return
	_slice = Time.get_ticks_usec()
	var space := get_world_3d().direct_space_state
	var seen: Variant = _colliders_in_box(space)
	var cells := Rect2i(0, 0, w, h)
	if not first:
		if seen != null and seen == _seen:
			print("LAVA banks unchanged: the same %d colliders in the box, no rays" % (seen as Dictionary).size())
			return
		cells = _changed_cells(seen, w, h)
	elif key != "":
		var hit: Variant = GenCache.load_var(key, SELF)
		if hit is Dictionary and (hit as Dictionary).get("solid") is PackedByteArray and (hit as Dictionary).get("field") is PackedByteArray \
				and ((hit as Dictionary).solid as PackedByteArray).size() == w * h and ((hit as Dictionary).field as PackedByteArray).size() == w * h:
			_last_solid = (hit as Dictionary).solid
			_seen = seen
			_install_field((hit as Dictionary).field, w, h)
			print("LAVA banks %dx%d from the cache in %d ms" % [w, h, (Time.get_ticks_usec() - t0) / 1000])
			return
	var solid := _last_solid.duplicate() if not first else PackedByteArray()
	if first:
		solid.resize(w * h)
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = Layers.WORLD
	for j in range(cells.position.y, cells.end.y):
		if await _yield_if_spent():          # a few ms a frame: the map is not urgent, play is
			if not is_inside_tree():
				return                        # the night was freed while the map waited a frame
			space = get_world_3d().direct_space_state
		for i in range(cells.position.x, cells.end.x):
			var x := _origin.x + (float(i) + 0.5) * CELL
			var z := _origin.y + (float(j) + 0.5) * CELL
			q.from = Vector3(x, _y + 6.0, z)
			q.to = Vector3(x, _y - 0.02, z)      # rock at or above the surface: the real shoreline (from 6 m up: a ray that
			                                     # starts inside a thick rock's trimesh crosses no face and found no bank)
			var hit := space.intersect_ray(q)
			var bank := not hit.is_empty()
			if bank and (hit.position as Vector3).y > _y + 0.8:
				# something above the surface: a bank when it comes down to the lava, but a bridge, a stair or a landing standing over
				# it has open lava under it (Luke: the lava under the stairs and platforms was black: they were mapped as bank). A ray
				# up from just over the surface meets the underside of such a deck; inside a rock mass it meets nothing.
				var up := PhysicsRayQueryParameters3D.create(Vector3(x, _y + 0.05, z), (hit.position as Vector3) + Vector3.UP * 0.02, Layers.WORLD)
				var under := space.intersect_ray(up)
				if not under.is_empty() and (under.position as Vector3).y > _y + 0.8:
					bank = false
			solid[j * w + i] = 1 if bank else 0
	# the box as the rays end: a collider that came while they ran (the stream builds in play) is looked at by another check
	var after: Variant = _colliders_in_box(get_world_3d().direct_space_state)
	var steady: bool = seen != null and after == seen
	_unsteady = 0 if steady else _unsteady + 1
	if not steady and _unsteady <= 2:
		_again = true                         # (twice at most: a box that never settles must not be mapped for ever)
	_seen = seen
	if solid == _last_solid:
		print("LAVA banks unchanged %dx%d (%d of %d cells cast in %d ms)" % [w, h, cells.get_area(), w * h, (Time.get_ticks_usec() - t0) / 1000])
		return
	_last_solid = solid
	# the distance field is plain data: it is worked out on a worker thread while the frames go on (it was sliced over
	# ~20 frames of the main thread). Through the ledger, as a static method, and waited for in _exit_tree as well: the
	# coroutine below was its only waiter, and a night freed during its await never waited (perf audit PERF-1, 30 Nov).
	var out: Array = [null]
	_task = TaskLedger.add(_bank_field_into.bind(solid, w, h, out), "lava banks")
	while not TaskLedger.done(_task):
		await get_tree().process_frame
		if not is_inside_tree():
			return                            # (_exit_tree has waited for it)
	TaskLedger.wait(_task)
	_task = -1
	if not is_inside_tree():
		return
	_install_field(out[0] as PackedByteArray, w, h)
	if first and key != "" and steady:
		GenCache.save_var(key, SELF, {"solid": solid, "field": out[0]})
	print("LAVA banks mapped %dx%d in %d ms (%d of %d cells cast)" % [w, h, (Time.get_ticks_usec() - t0) / 1000, cells.get_area(), w * h])


func _exit_tree() -> void:
	TaskLedger.wait(_task)
	_task = -1


func _install_field(px: PackedByteArray, w: int, h: int) -> void:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_L8, px)
	_mat.set_shader_parameter("bank_tex", ImageTexture.create_from_image(img))


## The nav's stage has started for this night (RealmNav.info is a static: a night built before this one left its own key).
static func _nav_keyed(root: Node) -> bool:
	return int(RealmNav.info.get("root", 0)) == root.get_instance_id() and RealmNav.info.has("key")


## Every static collider (not a moving deck) on the world layer that the map's rays can reach, as collider id -> what it is
## (layer, where it stands, each shape and where): the same answer means the same banks. Null when BOX_ASKS queries did not empty the box.
## (24 Dec: a mesh gives a hit for each of its faces, so the rift's own rock filled the 4096 there were and the answer was always null:
## no boot ever kept its map, and three more were cast in the first half minute of every night, to find the same banks.)
func _colliders_in_box(space: PhysicsDirectSpaceState3D) -> Variant:
	var box := BoxShape3D.new()
	box.size = Vector3(_size.x, 6.3, _size.y)          # the rays' reach: from 6 m over the surface to 0.02 m under it
	var qp := PhysicsShapeQueryParameters3D.new()
	qp.shape = box
	qp.transform = Transform3D(Basis(), Vector3(_origin.x + _size.x * 0.5, _y + 3.0, _origin.y + _size.y * 0.5))
	qp.collision_mask = Layers.WORLD
	var out := {}
	var found: Array[RID] = []
	for k in BOX_ASKS:
		qp.exclude = found
		var hits := space.intersect_shape(qp, BOX_MAX)
		for hit: Dictionary in hits:
			var co := hit.get("collider") as CollisionObject3D
			if co == null:
				found.append(hit.get("rid"))
				continue
			var id := co.get_instance_id()
			if out.has(id):
				continue
			found.append(co.get_rid())
			if not (co is StaticBody3D) or co is AnimatableBody3D:
				continue
			var shapes := []
			for c: Node in co.get_children():
				if c is CollisionShape3D:
					var cs := c as CollisionShape3D
					shapes.append([cs.shape.get_instance_id() if cs.shape != null else 0, cs.transform, cs.disabled])
				elif c is CollisionPolygon3D:
					var cp := c as CollisionPolygon3D
					shapes.append([cp.polygon, cp.depth, cp.transform, cp.disabled])
			out[id] = [co.collision_layer, co.global_transform, shapes]
		if hits.size() < BOX_MAX:
			return out
	return null


## The cells to cast again after the box changed: over every collider that came, went or moved, where each can be bounded
## (one present at the first map, or of a shape not bounded here, means all of them).
func _changed_cells(seen: Variant, w: int, h: int) -> Rect2i:
	var all := Rect2i(0, 0, w, h)
	if seen == null or _seen == null:
		return all
	var was: Dictionary = _seen
	var now: Dictionary = seen
	var box := AABB()
	var any := false
	for id: int in now:
		if was.has(id) and was[id] == now[id]:
			continue
		if was.has(id):
			if not _boxes.has(id):
				return all                    # moved, and where it stood is not known
			box = box.merge(_boxes[id]) if any else _boxes[id]
			any = true
		var b := _collider_box(instance_from_id(id) as CollisionObject3D)
		if b.size == Vector3.ZERO:
			return all
		_boxes[id] = b
		box = box.merge(b) if any else b
		any = true
	for id: int in was:
		if now.has(id):
			continue
		if not _boxes.has(id):
			return all
		box = box.merge(_boxes[id]) if any else _boxes[id]
		any = true
		_boxes.erase(id)
	if not any:
		return all
	var i0 := clampi(floori((box.position.x - _origin.x) / CELL) - 1, 0, w)
	var i1 := clampi(ceili((box.end.x - _origin.x) / CELL) + 1, 0, w)
	var j0 := clampi(floori((box.position.z - _origin.y) / CELL) - 1, 0, h)
	var j1 := clampi(ceili((box.end.z - _origin.y) / CELL) + 1, 0, h)
	return Rect2i(i0, j0, i1 - i0, j1 - j0)


## A collider's shapes in the world, or an empty box when one cannot be bounded here.
static func _collider_box(co: CollisionObject3D) -> AABB:
	if co == null:
		return AABB()
	var out := AABB()
	var any := false
	for c: Node in co.get_children():
		if c is CollisionPolygon3D:
			return AABB()
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		var b := _shape_box(cs.shape)
		if b.size == Vector3.ZERO:
			return AABB()
		b = cs.global_transform * b
		out = out.merge(b) if any else b
		any = true
	return out


## A shape's own box; empty for a shape not bounded here (a big trimesh: the terrain is never one that came later).
static func _shape_box(sh: Shape3D) -> AABB:
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		return AABB(Vector3.ONE * -r, Vector3.ONE * 2.0 * r)
	if sh is CapsuleShape3D or sh is CylinderShape3D:
		var r: float = sh.get("radius")
		var ht: float = sh.get("height")
		return AABB(Vector3(-r, -ht * 0.5, -r), Vector3(r * 2.0, ht, r * 2.0))
	var pts := PackedVector3Array()
	if sh is ConvexPolygonShape3D:
		pts = (sh as ConvexPolygonShape3D).points
	elif sh is ConcavePolygonShape3D:
		pts = (sh as ConcavePolygonShape3D).get_faces()
	if pts.is_empty() or pts.size() > 60000:
		return AABB()
	var b := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		b = b.expand(p)
	return b.grow(0.01)


static func _bank_field_into(solid: PackedByteArray, w: int, h: int, out: Array) -> void:
	out[0] = _bank_field(solid, w, h)


## The banks' distance field: a two-pass chamfer distance transform over the solid cells, normalised to REACH, as bytes
## (truncated, as set_pixel did). Pure data: runs on a worker thread.
static func _bank_field(solid: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var big := 1.0e6
	var d := PackedFloat32Array()
	d.resize(w * h)
	for k in w * h:
		d[k] = 0.0 if solid[k] == 1 else big
	for j in h:
		for i in w:
			var k := j * w + i
			if i > 0: d[k] = minf(d[k], d[k - 1] + 1.0)
			if j > 0: d[k] = minf(d[k], d[k - w] + 1.0)
			if i > 0 and j > 0: d[k] = minf(d[k], d[k - w - 1] + 1.414)
			if i < w - 1 and j > 0: d[k] = minf(d[k], d[k - w + 1] + 1.414)
	for j in range(h - 1, -1, -1):
		for i in range(w - 1, -1, -1):
			var k := j * w + i
			if i < w - 1: d[k] = minf(d[k], d[k + 1] + 1.0)
			if j < h - 1: d[k] = minf(d[k], d[k + w] + 1.0)
			if i < w - 1 and j < h - 1: d[k] = minf(d[k], d[k + w + 1] + 1.414)
			if i > 0 and j < h - 1: d[k] = minf(d[k], d[k + w - 1] + 1.414)
	var px := PackedByteArray()
	px.resize(w * h)
	var to_byte := 255.0 * CELL / REACH
	for k in w * h:
		px[k] = int(clampf(d[k] * to_byte, 0.0, 255.0))
	return px


func _embers() -> void:
	var e := Vfx.emitter(Color(1.6, 0.55, 0.12), {"count": 220, "life": 5.0, "speed": Vector2(0.4, 1.4), "size": 0.05, "gravity": 0.2, "radius": 1.0, "turbulence": true, "explosive": 0.0})
	if e == null:
		return
	e.name = "Embers"
	var pm := e.process_material as ParticleProcessMaterial
	if pm:
		pm = pm.duplicate() as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(_size.x * 0.4, 0.2, _size.y * 0.42)
		e.process_material = pm
	e.visibility_aabb = AABB(Vector3(-_size.x * 0.5, -1, -_size.y * 0.5), Vector3(_size.x, 14, _size.y))
	add_child(e)
	e.global_position = Vector3(_origin.x + _size.x * 0.5, _y + 0.3, _origin.y + _size.y * 0.5)
	e.emitting = true


## Pour falls where a chasm wall rises steepest above the lava (searched, not hand-placed).
func _falls() -> void:
	var space := get_world_3d().direct_space_state
	var picks: Array = []
	for side: float in [-1.0, 1.0]:
		var best := [0.0, Vector3.ZERO, Vector3.ZERO]
		var z := -100.0
		while z <= -20.0:
			var x := 0.0
			var open_x := INF                       # last x over open lava (no collision below)
			while absf(x) < 44.0:
				x += side * 1.0
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(_cx + x, 40, z), Vector3(_cx + x, _y - 1, z), Layers.WORLD))
				if hit.is_empty() or (hit.position as Vector3).y < _y + 0.6:
					open_x = x
					continue
				var hy: float = (hit.position as Vector3).y
				var is_ground := String((hit.collider as Node).name).contains("Terrain")
				if is_ground and absf(x) > 6.0 and absf(x - open_x) <= 4.0 and hy > _y + 8.0 and hy - _y > float(best[0]):
					best = [hy - _y, Vector3(_cx + open_x + side * 0.8, hy, z), Vector3(-side, 0, 0)]
			z += 4.0
		if float(best[0]) > 0.0:
			picks.append(best)
	for b: Array in picks:
		_fall(b[1], b[2], float(b[0]))


const FALL_W := 3.2
const FALL_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// UV.x across the stream, UV.y metres along it from the source; FALL_AT = metres to the lip.
// 22 Nov: the lake's own lava (lava_look.gdshaderinc), not a browner orange at a third of its glow
#include "res://world/zones/lava_look.gdshaderinc"
uniform float lip = 5.0;
uniform float total = 20.0;
float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }      // (sin-free: TIME grows the argument all night)
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment(){
	float m = UV.y;
	bool falling = m > lip;
	// slow crawl in the channel, a rush once it pours over the lip
	float run = falling ? (lip * 1.0 + (m - lip) * 0.45) : m;
	float sp = falling ? 3.0 : 0.7;
	float s = n(vec2(UV.x * 5.0, run * 0.9 - TIME * sp)) * 0.6 + n(vec2(UV.x * 11.0, run * 2.1 - TIME * sp * 1.6)) * 0.4;
	// a rounded tongue at the vent: the stream narrows to a point where it wells up
	float taper = mix(0.25, 1.0, smoothstep(0.0, 2.2, m));
	float u = clamp((UV.x - 0.5) / taper + 0.5, 0.0, 1.0);
	float side = falling ? 0.3 : 0.38;
	float edge = smoothstep(0.0, side, u) * smoothstep(1.0, 1.0 - side, u) * step(abs(UV.x - 0.5), 0.5 * taper);
	float src = smoothstep(0.0, 0.8, m);                         // wells up out of the vent
	float heat = falling ? smoothstep(0.25, 0.7, s * (0.55 + 0.45 * edge)) : smoothstep(0.3, 0.75, s);
	float v = heat * edge * src;
	// the channel carries a skin of crust, broken where it speeds up at the lip
	float vein = 1.0 - smoothstep(0.0, 0.08, abs(n(vec2(UV.x * 7.0, run * 1.6 - TIME * sp)) - 0.5));
	// pouring, it still carries rafts of dark crust between the hot threads (a sheet of even orange on the slope read as a
	// flat card; map audit, 18 Nov)
	float raft = smoothstep(0.42, 0.62, n(vec2(UV.x * 4.0, run * 0.7 - TIME * sp * 0.8)));
	vec3 pour = mix(LAVA_CRUST * 1.6, lava_glow(mix(0.5, 1.0, smoothstep(0.55, 0.95, s) * edge)), raft);
	vec3 col = falling ? pour : mix(LAVA_CRUST, lava_glow(mix(0.45, 0.95, smoothstep(0.6, 0.95, s))), clamp(heat * 0.6 + vein * 0.8 + smoothstep(lip - 1.5, lip, m), 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(falling ? v * 1.2 : edge * src, 0.0, 1.0);
}"""
const POOL_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://world/zones/lava_look.gdshaderinc"
float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }      // (sin-free: TIME grows the argument all night)
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment(){
	vec2 c = UV - 0.5;
	float r = length(c) * 2.0;
	float a = atan(c.y, c.x);
	// churned froth where the fall plunges in: rings running outward, broken by noise
	float rings = 0.5 + 0.5 * sin(r * 14.0 - TIME * 4.0 + n(vec2(a * 3.0, r * 4.0)) * 4.0);
	float froth = n(vec2(a * 4.0 + TIME * 0.5, r * 6.0 - TIME * 2.0));
	float v = (1.0 - smoothstep(0.15, 1.0, r)) * mix(0.35, 1.0, rings * froth);
	ALBEDO = lava_glow(mix(0.55, 1.0, (1.0 - r) * (0.6 + 0.4 * rings)));     // the lake's lava, hottest where the fall plunges in
	ALPHA = clamp(v, 0.0, 1.0);
}"""


## A fall is one stream: it wells up from a vent on the shelf above, crawls to the lip, pours over
## and follows the actual cliff face down (sampled with rays at every metre, so it never hangs off
## the rock), plunges half a metre under the river and churns a froth pool where it lands.
## `top` is just past the river's edge at the wall's height, `out` points from the wall to the river.
func _fall(top: Vector3, out: Vector3, _height: float) -> void:
	var space := get_world_3d().direct_space_state
	var into := -out                                    # from the river towards the wall
	var z := top.z
	var ground := func(x: float, zz: float) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 80, zz), Vector3(x, _y - 2.0, zz), Layers.WORLD))
		return (hit.position as Vector3).y if hit else _y
	# the lip: walking from the river into the wall, where the climb flattens out onto the shelf
	var x0 := top.x - into.x * 0.8
	var lip_x := x0
	var x := x0
	while absf(x - x0) < 16.0:
		x += into.x * 0.25
		var g0: float = ground.call(x, z)
		var g1: float = ground.call(x + into.x * 1.0, z)
		lip_x = x
		if g0 > _y + 6.0 and g1 - g0 < 0.3:
			break
	var lip_y: float = ground.call(lip_x, z)
	# the channel runs back only over ground at or above the lip (never uphill to it), 1.5-5 m. On a thin berm (its outer
	# face falls away within 6 m) the stream wells up at the lip itself: a rill laid along a ridge's crest read from the far
	# side as a flat orange card on the slope (map audit, 18 Nov)
	var thin := float(ground.call(lip_x + into.x * 6.0, z)) < lip_y - 1.5
	var back := 0.5 if thin else 1.5
	while not thin and back < 5.0 and float(ground.call(lip_x + into.x * (back + 0.5), z)) >= lip_y - 0.05:
		back += 0.5
	# each edge of the stream is sampled on its own, so it lies on the rock across a cross-slope
	var rows: Array = []                                 # per station: [channel x, NAN] or [NAN, face height]
	var lip_row := 0
	var widths: Array[float] = []
	var n_ch := int(back / 0.5)
	for i in n_ch + 1:
		var px := lip_x + into.x * (back - 0.5 * float(i))
		widths.append(lerpf(1.8, 2.6, float(i) / float(maxi(n_ch, 1))))   # widens towards the lip
		rows.append([px, -1.0])
	lip_row = rows.size() - 1
	rows.append([lip_x - into.x * 0.35, -2.0])          # rolling over the lip, not a crease
	widths.append(2.8)
	var hh := lip_y - 0.5
	while hh > _y - 0.6:
		rows.append([NAN, hh])
		widths.append(FALL_W)
		hh -= 0.5                                     # every half metre: no rock bump pokes through
	rows.append([NAN, _y - 0.6])
	widths.append(FALL_W + 0.4)
	var edge_pts: Array = [[], []]
	for e in 2:
		var last := lip_x
		for i in rows.size():
			var w: float = widths[i] * (-0.5 if e == 0 else 0.5)
			var ze := z + w
			var r: Array = rows[i]
			if not is_nan(float(r[0])):
				var px: float = r[0]
				if float(r[1]) == -2.0:
					(edge_pts[e] as Array).append(Vector3(px, maxf(lip_y - 0.12, float(ground.call(px, ze)) + 0.12), ze))
					continue
				var lift := 0.06 if i < lip_row else 0.1
				(edge_pts[e] as Array).append(Vector3(px, float(ground.call(px, ze)) + lift, ze))
				continue
			var h: float = r[1]
			# (the ray starts well out over the river: anything stood against the wall is hit from outside)
			var from := Vector3(x0 - into.x * 10.0, h, ze)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + into * 37.0, Layers.WORLD))
			if hit and absf((hit.position as Vector3).x - lip_x) < 30.0:        # (a building stood out from the wall is further off than rock)
				last = (hit.position as Vector3).x
			# never deeper into the rock than the lip: the sheet would fold back on itself
			if (last - lip_x) * into.x > 0.0:
				last = lip_x
			(edge_pts[e] as Array).append(Vector3(last + out.x * 0.4, h, ze))
	var lip := Vector3(lip_x, lip_y, z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := 0.0
	var lip_m := 0.0
	var ms: Array[float] = [0.0]
	for i in range(1, rows.size()):
		var c0: Vector3 = ((edge_pts[0][i - 1] as Vector3) + (edge_pts[1][i - 1] as Vector3)) * 0.5
		var c1: Vector3 = ((edge_pts[0][i] as Vector3) + (edge_pts[1][i] as Vector3)) * 0.5
		m += c0.distance_to(c1)
		ms.append(m)
		if i == lip_row:
			lip_m = m
	for i in rows.size() - 1:
		var v := [edge_pts[0][i], edge_pts[1][i], edge_pts[1][i + 1], edge_pts[0][i + 1]]
		var uv := [Vector2(0, ms[i]), Vector2(1, ms[i]), Vector2(1, ms[i + 1]), Vector2(0, ms[i + 1])]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(v[k])
	var foot_x: float = ((edge_pts[0][rows.size() - 1] as Vector3).x + (edge_pts[1][rows.size() - 1] as Vector3).x) * 0.5 - out.x * 0.4
	var path: Array[Vector3] = [((edge_pts[0][0] as Vector3) + (edge_pts[1][0] as Vector3)) * 0.5]
	var mi := MeshInstance3D.new()
	mi.name = "LavaFall%d" % get_child_count()
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = FALL_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("lip", lip_m)
	mat.set_shader_parameter("total", m)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	add_child(mi)
	# froth pool where it lands, and the splash
	var foot := Vector3(foot_x + out.x * 1.4, _y + 0.04, z)
	var pool := MeshInstance3D.new()
	pool.name = "LavaFallPool%d" % get_child_count()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.5, 5.5)
	pool.mesh = pm
	var psh := Shader.new()
	psh.code = POOL_SHADER
	var pmat := ShaderMaterial.new()
	pmat.shader = psh
	pool.material_override = pmat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)
	pool.global_position = foot
	var splash := Vfx.emitter(Color(1.8, 0.6, 0.1), {"count": 60, "life": 0.9, "speed": Vector2(1.0, 3.5), "size": 0.08, "gravity": -6.0, "radius": 1.2, "spread": 50.0})
	if splash:
		add_child(splash)
		splash.global_position = foot
		splash.emitting = true
	# the vent it wells out of
	var vent := Vfx.emitter(Color(1.6, 0.5, 0.1), {"count": 24, "life": 2.2, "speed": Vector2(0.3, 1.0), "size": 0.05, "gravity": 0.4, "radius": 0.8, "turbulence": true})
	if vent:
		add_child(vent)
		vent.global_position = path[0] + Vector3.UP * 0.1
		vent.emitting = true
	print("LAVA fall from %s over the lip at %s to the river (%.1f m of stream)" % [path[0].snapped(Vector3.ONE * 0.1), lip.snapped(Vector3.ONE * 0.1), m])
