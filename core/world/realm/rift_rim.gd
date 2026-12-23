extends RefCounted
## The Ashen Rift's rim, at the end of the night in the far north-east beyond Lastlight (docs/far_reaches.md "The endgame,
## moved"; the field is rift/scorch.gd, the chasm and its lava are RealmRift's). Built by RealmPois (REACH_POIS):
## reserve(root) before the stamp and the flora, build(holder) after the flora, so nothing here stands in a tree and the
## flora already thinned, browned and charred the ground round the lip.
##   - the rift's breath: the smoke column out of the lava at the rift's head (rift/plume.gd)
##   - basalt: spatter heaped along both lips, bombs thrown out over the burn, slabs heaved up on the flows,
##     rubble at the flows' toes, a few black tors in the burn
##   - charred trunks lying where the fire dropped them (TreeGen logs, burned black)
##   - thin smoke off each flow's crust where it is still warm, by the lip (the glowing cracks are under it)
##   - THE CHOIR HOUSE: the hall where the Stair's choir lodged on a terrace under the west berm, standing in the main
##     flow, which came through the berm's notch the night the rift brimmed, in at its door, filled its nave to the sills
##     and burst its far gable
##     (tools/blender/rift_choir_house.py; the Cinder Cantor haunts its nave, elites.gd; its writings, lore_db.gd)
## Everything keeps off the ways, the Crossing, every registered site and the chasm itself.

const Scorch := preload("res://core/world/realm/rift/scorch.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const LoreMore := preload("res://core/world/realm/lore/lore_more.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const Plume := preload("res://core/world/realm/rift/plume.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const Pit := preload("res://core/world/realm/rift/pit.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const TreeBody := preload("res://core/world/realm/tree_body.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")

const SEED := 7307
const CHAR := Color(0.24, 0.215, 0.2)          ## a burned trunk's tint over its bark


## Before the stamp and the flora: the Choir House's ground is a site (nothing grows or is put in it; the stamp
## never cuts it: its floor is the flow itself) and a tree-free round.
static func reserve(_root: Node) -> void:
	var r := Rect2(_choir_pt(0.0, 0.0), Vector2.ZERO)
	for c: Vector2 in [Vector2(-1.5, -5.2), Vector2(-1.5, 5.2), Vector2(Scorch.CHOIR_LEN + 4.2, -5.2), Vector2(Scorch.CHOIR_LEN + 4.2, 5.2)]:
		r = r.expand(_choir_pt(c.x, c.y))
	WorldLanes.register_site("rift_choir", r, 30.0, 40.0)
	Flora.tree_clear.append([_choir_pt(Scorch.CHOIR_LEN * 0.5, 0.0), 11.0])


## A point of the Choir House's plan: `along` metres in from the west door, `across` to the south (+) side.
static func _choir_pt(along: float, across: float) -> Vector2:
	var d := Scorch.CHOIR_DIR
	return Scorch.CHOIR_DOOR + d * along + Vector2(-d.y, d.x) * across


static func build(holder: Node) -> void:
	var t0 := Time.get_ticks_msec()
	var host := Node3D.new()
	host.name = "RiftScorch"
	host.set_meta("site", "rift_scorch")
	holder.add_child(host)
	var space := host.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var rocks := {}                               # mesh -> Array[Transform3D]
	var n_rock := _spatter(space, rng, rocks) + _bombs(space, rng, rocks) + _flow_rocks(space, rng, rocks)
	var n_tor := _tors(host, space, rng)
	_commit_rocks(host, rocks)
	var logs := _logs(space, rng)
	# laid once the ground is final and the secrets stand (the Hermit's Perch finds its own spot on this rim after the rocks are down)
	TerrainStamp.after_settle.append(_lay_logs.bind(host, logs))
	var n_steam := _steam(host, space, rng)
	var choir := _choir(host, space)
	Plume.build(host)
	WorldLanes.own(host)
	print("RIFT_RIM the Ashen Rift's rim (north-east) dressed: %d rocks, %d tors, %d charred trunks, %d steam/smoke vents, the plume, the Choir House %s (%d ms)" % [
		n_rock, n_tor, logs.size(), n_steam, "at %s" % choir if choir != Vector3.INF else "NOT PLACED", Time.get_ticks_msec() - t0])


# --- placement ------------------------------------------------------------------------------------

## Terrain height at xz if the first thing a ray from above meets is the ground itself (NAN on anything built).
static func _ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x + 0.0037, 90.0, z + 0.0029), Vector3(x, -40.0, z), Layers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not String((hit.collider as Node).name).begins_with("Terrain"):
		return NAN
	return (hit.position as Vector3).y


## The ground's normal there (for seating a rock with the slope).
static func _normal(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 90.0, z), Vector3(x, -40.0, z), Layers.WORLD)
	var hit := space.intersect_ray(q)
	return (hit.normal as Vector3) if not hit.is_empty() else Vector3.UP


## True where nothing may be put: the ways, the Crossing's lanes, a site's floor, inside the chasm, the nav's seam.
static func _blocked(p: Vector2, pad: float) -> bool:
	if RealmLayout.path_dist(p) < 1.6 + pad or p.distance_to(Scorch.HERMIT) < 12.0 + pad:
		return true                                  # (the Ash-Hermit's Perch, a secret built later, needs its rim)
	if p.distance_to(Scorch.SPILL) < 5.0 + pad:
		return true                                  # (a charred log lay across the hidden stair's head once logs got bodies, 1 Dec)
	if absf(p.x - Endgame.O.x) < 25.5 + absf(Pit.shift(p.x, p.y)) and p.y > -123.0 and p.y < -10.0:
		return true                                  # the chasm and its lip (where the pit's walls stand back, as far back as they do)
	for s: Dictionary in WorldLanes.sites:
		if String(s.name) == "rift_scorch":
			continue
		if not is_nan(WorldLanes.site_floor(s, p, pad + 0.6)):
			return true
	for l: Array in WorldLanes.extra_lanes:
		var pts: Array = l[1]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if p.distance_to(a + ab * t) < float(l[2]) + pad + 0.8:
				return true
	return false


static func _rock_mesh(rocks: Dictionary, seed: int, size: Vector3, style: String) -> Mesh:
	var m := RockKit.boulder(posmod(seed, 4), size, style)          # four shapes a size and style: few draws
	if not rocks.has(m):
		rocks[m] = []
	return m


static func _put(rocks: Dictionary, m: Mesh, at: Vector3, n: Vector3, yaw: float, s: Vector3, sink: float) -> void:
	if Vector2(at.x, at.z).distance_to(Scorch.BELLS) < 4.5:
		return                                       # (its draws are spent: the rest lie where they did)
	var up := n.lerp(Vector3.UP, 0.4).normalized()
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := up.cross(fwd).normalized()
	fwd = side.cross(up).normalized()
	var b := Basis(side * s.x, up * s.y, fwd * s.z)
	(rocks[m] as Array).append(Transform3D(b, at - up * sink))


# --- basalt -------------------------------------------------------------------------------------------

## Spatter heaped along both lips: clots of black rock thrown out as the rift fountained, in a ragged rampart.
static func _spatter(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator, rocks: Dictionary) -> int:
	var n := 0
	for side: float in [-1.0, 1.0]:
		var z := -16.0
		while z > -118.0:
			z -= rng.randf_range(1.6, 3.4)
			for k in rng.randi_range(1, 3):
				var back := absf(Pit.shift(Endgame.O.x + side * 28.0, z))      # (where the pit's wall stands back, its lip does too)
				var p := Vector2(Endgame.O.x + side * (rng.randf_range(26.5, 31.5) + back), z + rng.randf_range(-1.2, 1.2))
				if _blocked(p, 0.3):
					continue
				var y := _ground(space, p.x, p.y)
				if is_nan(y) or y < -6.0:
					continue
				var sz := rng.randf_range(0.45, 1.25)
				var m := _rock_mesh(rocks, rng.randi(), Vector3(1.3, 0.8, 1.1), "basalt" if rng.randf() < 0.6 else "ash")
				_put(rocks, m, Vector3(p.x, y, p.y), _normal(space, p.x, p.y), rng.randf() * TAU, Vector3(sz, sz * rng.randf_range(0.55, 0.9), sz * rng.randf_range(0.8, 1.1)), 0.12 * sz)
				n += 1
	return n


## Bombs: lone black boulders thrown out over the burn, thickest near the lip, a crater of ash round some.
static func _bombs(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator, rocks: Dictionary) -> int:
	var n := 0
	var tries := 0
	while n < 120 and tries < 2400:
		tries += 1
		var p := Vector2(rng.randf_range(Scorch.RECT.position.x, Scorch.RECT.end.x - 2.0), rng.randf_range(Scorch.RECT.position.y + 8.0, Scorch.RECT.end.y))
		var b := Scorch.burn(p.x, p.y)
		if b < 0.45 or rng.randf() > b * b or Scorch.flow(p.x, p.y) > 0.05 or _blocked(p, 0.6):
			continue
		var y := _ground(space, p.x, p.y)
		if is_nan(y) or y < -5.0:
			continue
		var big := rng.randf() < 0.18
		var s := rng.randf_range(1.2, 2.2) if big else rng.randf_range(0.35, 0.9)
		var m := _rock_mesh(rocks, rng.randi(), Vector3(1.4, 1.0, 1.2) if big else Vector3(0.9, 0.6, 0.8), "ash" if rng.randf() < 0.55 else "basalt")
		_put(rocks, m, Vector3(p.x, y, p.y), _normal(space, p.x, p.y), rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.6, 0.95), s), 0.18 * s)
		n += 1
	return n


## On the flows: slabs of crust heaved up and tilted (pressure ridges), and rubble piled at their toes.
static func _flow_rocks(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator, rocks: Dictionary) -> int:
	var n := 0
	for f: Dictionary in Scorch.flows():
		var pts: Array = f.pts
		var hws: Array = f.hw
		# heaved slabs along the spine's middle reach
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var steps := int(a.distance_to(b) / 2.2)
			for k in steps:
				if rng.randf() > 0.45:
					continue
				var c := a.lerp(b, (k + rng.randf()) / float(maxi(steps, 1)))
				var dirn := (b - a).normalized()
				var off := Vector2(-dirn.y, dirn.x) * rng.randf_range(-1.0, 1.0) * float(hws[i]) * 0.65
				var p := c + off
				if Scorch.flow(p.x, p.y) < 0.25 or _blocked(p, 0.3):
					continue
				var y := _ground(space, p.x, p.y)
				if is_nan(y):
					continue
				var s := rng.randf_range(0.8, 1.7)
				var m := _rock_mesh(rocks, rng.randi(), Vector3(2.0, 0.55, 1.4), "basalt")
				var yaw := atan2(dirn.x, dirn.y) + PI * 0.5 + rng.randf_range(-0.4, 0.4)      # ridges stand across the flow
				var tilt := Basis(Vector3(cos(yaw), 0.0, -sin(yaw)), rng.randf_range(0.25, 0.6) * (1.0 if rng.randf() < 0.5 else -1.0))
				_put(rocks, m, Vector3(p.x, y, p.y), tilt * Vector3.UP, yaw, Vector3(s, s * rng.randf_range(0.7, 1.0), s), 0.2 * s)
				n += 1
		# the toe: rubble round the lobe's front
		var end: Vector2 = pts[pts.size() - 1]
		var prev: Vector2 = pts[pts.size() - 2]
		var fwd := (end - prev).normalized()
		var hw: float = hws[hws.size() - 1]
		for k in 16:
			var ang := rng.randf_range(-1.6, 1.6)
			var dir := fwd.rotated(ang)
			var p := end + dir * (hw * rng.randf_range(0.85, 1.15))
			if _blocked(p, 0.3):
				continue
			var y := _ground(space, p.x, p.y)
			if is_nan(y):
				continue
			var s := rng.randf_range(0.4, 1.0)
			var m := _rock_mesh(rocks, rng.randi(), Vector3(1.0, 0.7, 0.9), "basalt")
			_put(rocks, m, Vector3(p.x, y, p.y), _normal(space, p.x, p.y), rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.6, 1.0), s), 0.1 * s)
			n += 1
	return n


## A few black tors standing out of the burn: the rift's basalt pushed up through the hill.
static func _tors(host: Node3D, space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator) -> int:
	var n := 0
	for c: Vector2 in [Vector2(-41.0, -100.0) + Endgame.O2, Vector2(36.0, -116.0) + Endgame.O2, Vector2(-38.0, -126.0) + Endgame.O2, Vector2(42.0, -84.0) + Endgame.O2]:
		var p := c
		var ok := false
		for k in 10:
			if not _blocked(p, 2.5) and Scorch.burn(p.x, p.y) > 0.4 and Scorch.flow(p.x, p.y) < 0.05:
				ok = true
				break
			p = c + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		if not ok:
			continue
		var y := _ground(space, p.x, p.y)
		if is_nan(y):
			continue
		var h := rng.randf_range(3.2, 5.0)
		var pick := rng.randi()
		var r := rng.randf_range(1.6, 2.4)
		# its foot on the lowest ground round its rim, and as much taller, so the crest stands as high over the slope
		var lo := y
		for k in 8:
			var g := _ground(space, p.x + cos(k * TAU / 8.0) * r, p.y + sin(k * TAU / 8.0) * r)
			if not is_nan(g):
				lo = minf(lo, g)
		var mesh := RockKit.basalt_columns(pick, r, h + y - lo)
		var mi := RockKit.spawn(host, mesh, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, lo - 0.3, p.y)), true, 240.0)
		mi.name = "BasaltTor%d" % n
		mi.add_to_group(TerrainStamp.FOLLOW)
		n += 1
	return n


static func _commit_rocks(host: Node3D, rocks: Dictionary) -> void:
	var i := 0
	for m: Mesh in rocks:
		var xfs: Array = rocks[m]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
		mmi.name = "ScorchRocks%d" % i
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.visibility_range_end = 150.0
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		host.add_child(mmi)
		# the knee-high ones stop the wanderer (their hull scaled into the shape: bodies take no scale; the small clots are walked over)
		# one body a mesh, shape k rock k (a clot's is off): _drop_rocks
		var hull := RockKit.collision_shape(m) as ConvexPolygonShape3D
		var body := StaticBody3D.new()
		body.name = "ScorchRockBody%d" % i
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		host.add_child(body)
		for xf: Transform3D in xfs:
			var cs := CollisionShape3D.new()
			if hull == null or xf.basis.get_scale().y * m.get_aabb().size.y < 0.5 or (PropSolids.off() and xf.basis.get_scale().x * m.get_aabb().size.x < 1.1):
				cs.disabled = true                        # (by height, 1 Dec: 0.9-1.7 m rocks under 1.1 m wide were walked through)
			else:
				var pts := PackedVector3Array()
				for q: Vector3 in hull.points:
					pts.append(xf.basis * q)
				var shape := ConvexPolygonShape3D.new()
				shape.points = pts
				cs.shape = shape
			body.add_child(cs)
			cs.global_position = xf.origin
		TerrainStamp.after_settle.append(_drop_rocks.bind(mmi, body, xfs))
		i += 1


## The last settle lowers the land beside a floor (a metre by the Fallen Bells' tower): the rocks on it go down with it, and their solids.
static func _drop_rocks(mmi: MultiMeshInstance3D, body: StaticBody3D, xfs: Array) -> void:
	for k in xfs.size():
		var xf: Transform3D = xfs[k]
		var dy := TerrainStamp.settle_delta_at(xf.origin.x, xf.origin.z)
		if absf(dy) > 0.02:
			mmi.multimesh.set_instance_transform(k, xf.translated(Vector3(0.0, dy, 0.0)))
			(body.get_child(k) as Node3D).position.y += dy


# --- charred trunks ------------------------------------------------------------------------------------

const LOG_LEN := 5.2                           ## between the two spots of ground a trunk rests on, about
## Where the trunks the fire felled lie in the burn: [log id, yaw, scale, xz, its tint].
static func _logs(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var tries := 0
	while out.size() < 34 and tries < 900:
		tries += 1
		var p := Vector2(rng.randf_range(Scorch.RECT.position.x, Scorch.RECT.end.x - 2.0), rng.randf_range(Scorch.RECT.position.y + 8.0, Scorch.RECT.end.y))
		var b := Scorch.burn(p.x, p.y)
		if b < 0.4 or b > 0.95 or Scorch.flow(p.x, p.y) > 0.02 or _blocked(p, 3.0):
			continue
		var y := _ground(space, p.x, p.y)
		if is_nan(y) or y < -3.0:
			continue
		var yaw := rng.randf() * TAU
		var half := Vector2(cos(yaw), -sin(yaw)) * LOG_LEN * 0.5        # (a log's length is its x)
		var ok := true
		for q: Vector2 in [p - half, p + half]:
			var gq := _ground(space, q.x, q.y)
			if is_nan(gq) or absf(gq - y) > 0.9 or _blocked(q, 0.5):
				ok = false
		for o: Array in out:                                # nor through one already down
			var oh := Vector2(cos(float(o[1])), -sin(float(o[1]))) * LOG_LEN * 0.5
			var near := Geometry2D.get_closest_points_between_segments(p - half, p + half, (o[3] as Vector2) - oh, (o[3] as Vector2) + oh)
			if near[0].distance_to(near[1]) < 1.6:
				ok = false
		if ok:
			out.append(["log_%d" % rng.randi_range(0, 1), yaw, rng.randf_range(0.9, 1.3), p, rng.randf_range(0.85, 1.1)])
	return out


## The trunks on the ground as it ended up (TreeGen logs; the bark tinted to char), each along its slope. One that a place built since
## stands on is left out.
static func _lay_logs(host: Node3D, logs: Array) -> void:
	var ground := GroundSeat.fast_fn()
	var by_id := {}
	for l: Array in logs:
		var id: String = l[0]
		var at: Vector2 = l[3]
		var mesh: Mesh = TreeGen.kind(id).get("solid")
		if mesh == null:
			continue
		var xf := Transform3D(Basis(Vector3.UP, float(l[1])).scaled(Vector3.ONE * float(l[2])), Vector3(at.x, 0.0, at.y))
		xf = Flora.lay_log(ground, mesh, xf)
		if not xf.is_finite():
			continue
		var ax := Vector2(xf.basis.x.x, xf.basis.x.z) * mesh.get_aabb().size.x * 0.5
		if [-1.0, -0.5, 0.0, 0.5, 1.0].any(func(t: float) -> bool: return not WorldLanes.site_at(at + ax * t, 0.7).is_empty()):
			continue
		if not by_id.has(id):
			by_id[id] = []
		(by_id[id] as Array).append([xf, CHAR * float(l[4])])
	for id: String in by_id:
		var tb := TreeBody.body(host, "CharredLogBody")       # (they had none: the wanderer walked through the logs)
		var list: Array = by_id[id]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = TreeGen.kind(id).solid
		mm.instance_count = list.size()
		for k in list.size():
			TreeBody.add(tb, TreeGen.kind(id), list[k][0])
			mm.set_instance_transform(k, list[k][0])
			mm.set_instance_color(k, list[k][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
		mmi.name = "CharredLogs_" + id
		mmi.multimesh = mm
		mmi.visibility_range_end = 110.0
		mmi.visibility_range_end_margin = 15.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.set_meta(&"site_owned", true)
		host.add_child(mmi)


# --- steam and smoke -------------------------------------------------------------------------------------

## Thin smoke off each flow's crust where it is still warm (its glowing cracks are under it, by the lip), and steam
## only where a flow's front stopped in wet ground. Each fades out with the cracks it rises from, so from afar no column
## stands over ground that shows no fire.
static func _steam(host: Node3D, space: PhysicsDirectSpaceState3D, _rng: RandomNumberGenerator) -> int:
	var n := 0
	for f: Dictionary in Scorch.flows():
		var pts: Array = f.pts
		var end: Vector2 = pts[pts.size() - 1]
		var prev: Vector2 = pts[pts.size() - 2]
		var hw: float = (f.hw as Array)[(f.hw as Array).size() - 1]
		var front := end + (end - prev).normalized() * hw * 0.8
		var y := _ground(space, front.x, front.y)
		if not is_nan(y) and y < -0.5:                  # (down at the water line: the front boils it)
			var steam := Vfx.emitter(Color(0.62, 0.66, 0.72, 0.16), {"count": 14, "life": 7.0, "speed": Vector2(0.5, 1.2),
				"size": 2.6, "gravity": 0.35, "radius": hw * 0.4, "spread": 18.0, "additive": false, "turbulence": true, "damping": 0.25, "grow": 0.4})
			if steam:
				steam.name = "FlowSteam"
				steam.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 16, 16))
				steam.visibility_range_end = 140.0
				steam.preprocess = 7.0
				host.add_child(steam)
				steam.global_position = Vector3(front.x, y + 0.4, front.y)
				steam.emitting = true
				n += 1
		# the crust's warm reach near the lip smokes a little
		var src: Vector2 = pts[1]
		var ys := _ground(space, src.x, src.y)
		if not is_nan(ys):
			var smoke := Vfx.emitter(Color(0.14, 0.12, 0.12, 0.28), {"count": 10, "life": 6.0, "speed": Vector2(0.6, 1.4), "size": 1.8, "gravity": 0.3,
				"radius": 1.2, "spread": 12.0, "additive": false, "turbulence": true, "damping": 0.2, "grow": 0.5})
			if smoke:
				smoke.name = "CrustSmoke"
				smoke.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 14, 12))
				smoke.visibility_range_end = 120.0
				smoke.visibility_range_end_margin = 20.0
				smoke.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				smoke.preprocess = 6.0
				host.add_child(smoke)
				smoke.global_position = Vector3(src.x, ys + 0.2, src.y)
				smoke.emitting = true
				n += 1
	return n


# --- the Choir House -----------------------------------------------------------------------------------

## The hall in the main west flow: the model's old floor (its z 0) is the ground under the flow (the ground there less
## the flow's lift), so the crust stands in its nave as it does outside. Returns where its door stands (INF if not).
static func _choir(host: Node3D, space: PhysicsDirectSpaceState3D) -> Vector3:
	# its terrace (Scorch.CHOIR_FLOOR, under the flow): the lowest of the ground there less the flow, read on the
	# terrain only (a ray that meets anything else first falls back to the macro shape, which knows no terrace)
	var lo := INF
	for t: float in [0.5, 4.0, 7.0, 10.0, 13.5]:
		for side: float in [-2.0, 0.0, 2.0]:
			var q := _choir_pt(t, side)
			var y := _ground(space, q.x, q.y)
			if not is_nan(y):
				lo = minf(lo, y - Scorch.lift(q.x, q.y))
	if is_inf(lo) or absf(lo - Scorch.choir_floor()) > 0.6:
		print("RIFT_RIM the Choir House's terrace reads %.2f (built %.2f): set on the terrace" % [lo, Scorch.choir_floor()])
		lo = Scorch.choir_floor()
	var d := Scorch.CHOIR_DIR
	var yaw := atan2(-d.x, -d.y)                  # the model's +Y (Godot -Z) runs down the flow
	var at := Vector3(Scorch.CHOIR_DOOR.x, lo - 0.05, Scorch.CHOIR_DOOR.y)
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	var root := Node3D.new()
	root.name = "ChoirHouse"
	root.set_meta("site", "rift_choir")
	host.add_child(root)
	var node := WestKit.place(root, "rift_choir_house.glb", xf)
	if node == null:
		return Vector3.INF
	var char_mat := _char_mat()
	var crust_mat := _crust_mat()
	var far: Array[MeshInstance3D] = []
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if nm.contains("__char"):
			mi.material_override = char_mat
		elif nm.contains("__crust"):
			mi.material_override = crust_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.begins_with("ChoirFar"):
			far.append(mi)
	for b in node.find_children("*", "StaticBody3D", true, false):
		(b as StaticBody3D).collision_layer = Layers.WORLD
		(b as StaticBody3D).collision_mask = 0
	# the far copy draws from 150 m to the horizon in one stone colour; the near model fades out where it takes over
	for fm in far:
		FarDetail.register(node, fm.mesh, node.global_transform.affine_inverse() * fm.global_transform, 150.0, FarDetail.far_material(), false)
		fm.queue_free()
	FarDetail.near_ends(node, 150.0, 20.0)
	# its writings: the hymn board on the west door's jamb, the cantor's desk, the buttress by the breach; and the
	# ringers' warning where bell_link comes past the flow's toe
	LoreMore.place(root, "rr_hymn_board", xf * Vector3(1.35, 1.9, 0.6))
	LoreMore.place(root, "rr_cantor_desk", xf * Vector3(0.0, 2.6, -10.8))
	LoreMore.place(root, "rr_breach", xf * Vector3(3.6, 1.6, -14.6))
	# (30 Nov sweep: it stood at (-41, -38), 24 m east of bell_link, which runs north-south at x 399 here: now on the
	# path's east verge, between the way and the main flow's toe)
	var warn := Vector2(-60.5, -44.0) + Endgame.O2
	LoreMore.place(root, "rr_fen_notice", Vector3(warn.x, RealmLayout.ground(space, warn.x, warn.y) + 1.2, warn.y))
	return at


## Burned timber: the roof's rafters and the choir's stalls, black, a little lustre on the char.
static func _char_mat() -> StandardMaterial3D:
	var m := (WestKit.mat("timber") as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.2, 0.175, 0.165)
	m.roughness = 0.82
	m.normal_scale = 1.4
	return m


## The frozen lava in the windows and doorways: the flows' dark glassy crust.
static func _crust_mat() -> StandardMaterial3D:
	var m := (WestKit.mat("stone") as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.11, 0.1, 0.11)
	m.roughness = 0.7
	m.normal_scale = 1.6
	m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	return m
