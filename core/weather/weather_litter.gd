extends Node3D
## WHAT THE WEATHER LEAVES LYING (docs/world_aaa/weather_world.md): the few aftermaths that are objects, not a cover on the ground.
##   ROCK      volcanic tremors: the stone that fell (weather_play.gd's telegraphed rock) stays where it landed, in its crater of cracks
##             and dust (the cover map), with what broke off it round it.
##   STONE     starfall: a fallen star leaves its stone in the crater, dark basalt with cracks glowing and cooling over a minute
##             (stone_glow.gdshader), the star rime round it cooling over the night (the cover's glow).
## In-house Blender models only (props/lore_rubble_*), loaded once behind the
## loading cover. Each is bedded in the ground under it and is solid. Pools that never grow: a new one takes the place of the oldest out of sight. Load by path (no class_name).

const RL := preload("res://core/world/realm/realm_land.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const ROCKS := ["res://art/models/props/lore_rubble_a_m.glb", "res://art/models/props/lore_rubble_c_m.glb", "res://art/models/props/lore_rubble_d_m.glb"]      ## (the old rock_a / rock_b read as white low-poly balls)
const GRIT := ["res://art/models/props/lore_rubble_a_p.glb", "res://art/models/props/lore_rubble_b_p.glb", "res://art/models/props/lore_rubble_c_p.glb"]
const MAX_ROCKS := 12
const MAX_CRATERS := 6

var _scenes := {}                     ## path -> [PackedScene, its hull's points (the model's frame, its longest side 1 m, centred), its box's centre, its longest side]
var _rocks: Array[Node3D] = []
var _craters: Array[Node3D] = []
var _solid: Array[StaticBody3D] = []  ## fallen stones still to become solid: once the wanderer and every foe stand clear of them
var _rng := RandomNumberGenerator.new()
var placed := 0                       ## (tests)
var _last_t := -100000
var _last_at := Vector3.INF


func _ready() -> void:
	name = "WeatherLitter"
	top_level = true
	_rng.randomize()
	set_physics_process(false)
	for p: String in ROCKS + GRIT:
		if ResourceLoader.exists(p):
			_scenes[p] = _model(load(p) as PackedScene)


## What a stone is laid by: its shape's hull, once, behind the loading cover.
static func _model(ps: PackedScene) -> Array:
	var n := ps.instantiate() as Node3D
	var pts := PackedVector3Array()
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh != null:
			var xf := Transform3D.IDENTITY
			var q: Node = m
			while q != n and q is Node3D:
				xf = (q as Node3D).transform * xf
				q = q.get_parent()
			var hull := m.mesh.create_convex_shape(true, true)
			if hull != null:
				pts.append_array(xf * hull.points)
	n.free()
	var box := AABB(pts[0], Vector3.ZERO) if not pts.is_empty() else AABB()
	for v in pts:
		box = box.expand(v)
	var big := maxf(box.get_longest_axis_size(), 0.001)
	var unit := PackedVector3Array()
	for v in pts:
		unit.append((v - box.get_center()) / big)
	return [ps, unit, box.get_center(), big]


## The rubble GLBs are still untextured (docs/world_aaa/blender_conversion.md: on the rebuild list): until they are, the fallen stone
## wears the world's own rock material (RockKit's basalt, which takes the cover too).
func _stone(n: Node3D) -> void:
	var m := RockKit.material("basalt")
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = m


## A stone of `size` m (its longest side) at (x, z), turned by `rot`, bedded in the ground: every point of its underside (its lowest
## tenth) in the land under it, whatever the slope. The stone's own frame is centred, so it turns about its middle.
func _lay(path: String, size: float, x: float, z: float, rot: Vector3, sink := 0.02) -> Node3D:
	var md: Array = _scenes.get(path, [])
	if md.is_empty() or (md[1] as PackedVector3Array).is_empty():
		return null
	var n := (md[0] as PackedScene).instantiate() as Node3D
	add_child(n)
	var b := Basis.from_euler(rot) * size
	var pts: PackedVector3Array = md[1]
	var lo := INF
	for v in pts:
		lo = minf(lo, (b * v).y)
	var y := INF
	for v in pts:
		var w := b * v
		if w.y < lo + 0.1 * size:
			y = minf(y, RL.height_at(x + w.x, z + w.z) - w.y)
	n.global_transform = Transform3D(b, Vector3(x, y - sink, z)) * Transform3D(Basis.from_scale(Vector3.ONE / float(md[3])), -(md[2] as Vector3) / float(md[3]))
	_stone(n)
	return n


## A laid stone's body: its hull, solid once the wanderer and the foes are clear of it (it may have come down beside them).
func _body(path: String, size: float, n: Node3D, rot: Vector3) -> StaticBody3D:
	var md: Array = _scenes[path]
	var sh := ConvexPolygonShape3D.new()
	sh.points = Transform3D(Basis.from_euler(rot) * size, Vector3.ZERO) * (md[1] as PackedVector3Array)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var body := StaticBody3D.new()
	body.name = "FallenStone"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_meta(&"r", size * 0.6)
	body.add_child(cs)
	add_child(body)
	body.global_position = n.global_transform * (md[2] as Vector3)
	_solid.append(body)
	set_physics_process(true)
	return body


func _physics_process(_dt: float) -> void:
	if Engine.get_physics_frames() % 12 != 0:
		return
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	for i in range(_solid.size() - 1, -1, -1):
		if not is_instance_valid(_solid[i]):
			_solid.remove_at(i)
		elif _clear(_solid[i], pl):
			_solid[i].collision_layer = Layers.PROPS | Layers.SOLID
			_solid.remove_at(i)
	set_physics_process(not _solid.is_empty())


static func _clear(b: StaticBody3D, pl: Node3D) -> bool:
	var r := float(b.get_meta(&"r")) + 0.6
	var who := FoeIndex.around(b.get_tree(), b.global_position, r)
	if pl != null:
		who.append(pl)
	for n in who:
		var at := n.global_position
		if Vector2(at.x - b.global_position.x, at.z - b.global_position.z).length() < r:
			return false
	return true


## Keep a pool at `cap`: the oldest one that is out of sight (or the oldest) goes, with what lies round it.
func _cull(pool: Array[Node3D], cap: int) -> void:
	if pool.size() < cap:
		return
	var cam := get_viewport().get_camera_3d()
	var drop := 0
	if cam != null:
		for i in pool.size():
			if pool[i].global_position.distance_to(cam.global_position) > 70.0:
				drop = i
				break
	for g: Node in pool[drop].get_meta(&"with", []):
		g.queue_free()
	pool[drop].queue_free()
	pool.remove_at(drop)


## The same thing asked for twice (a mark and an impact for one strike): the second is ignored.
func _again(at: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_t < 3000 and at.distance_to(_last_at) < 3.0:
		return true
	_last_t = now
	_last_at = at
	return false


## The rock that fell in a tremor, left where it landed with what broke off it round it.
func rock(at: Vector3) -> void:
	if _again(at):
		return
	_cull(_rocks, MAX_ROCKS)
	var path: String = ROCKS[_rng.randi() % ROCKS.size()]
	var size := _rng.randf_range(0.7, 1.3)
	var rot := Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))
	var n := _lay(path, size, at.x, at.z, rot)
	if n == null:
		return
	_rocks.append(n)
	var along: Array[Node] = [_body(path, size, n, rot)]
	var a := _rng.randf() * TAU
	for i in GRIT.size():
		a += TAU / float(GRIT.size()) + _rng.randf_range(-0.5, 0.5)
		var gs := _rng.randf_range(0.18, 0.42)
		var d := (size + gs) * 0.5 + _rng.randf_range(0.05, 0.5)
		var g := _lay(GRIT[i], gs, at.x + cos(a) * d, at.z + sin(a) * d, Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
		if g != null:
			along.append(g)
	n.set_meta(&"with", along)
	placed += 1


## A fallen star's stone in its crater: dark basalt with glowing cracks that cool over its minute (STONE_COOL s, as the bolts'
## cooling light). (1 Dec: it was the Star Crater's shard cluster, which read as a white crystal spike standing in the crater.)
const STONE_COOL := 75.0
const GLOW := preload("res://core/weather/stone_glow.gdshader")
static var _glow_mat: ShaderMaterial
func crater(at: Vector3) -> void:
	if _again(at):
		return
	_cull(_craters, MAX_CRATERS)
	var path: String = ROCKS[_rng.randi() % ROCKS.size()]
	var size := _rng.randf_range(1.3, 1.8)
	var rot := Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))
	var n := _lay(path, size, at.x, at.z, rot, 0.15)
	if n == null:
		return
	if _glow_mat == null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = GLOW
	var mis: Array[MeshInstance3D] = []
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _glow_mat
		mis.append(mi as MeshInstance3D)
	n.create_tween().tween_method(func(v: float) -> void:
		for mi in mis:
			mi.set_instance_shader_parameter(&"heat", v), 1.0, 0.0, STONE_COOL)
	n.set_meta(&"with", [_body(path, size, n, rot)])
	_craters.append(n)
	placed += 1
