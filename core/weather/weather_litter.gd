extends Node3D
## WHAT THE WEATHER LEAVES LYING (docs/world_aaa/weather_world.md): the few aftermaths that are objects, not a cover on the ground.
##   ROCK      volcanic tremors: the stone that fell (weather_play.gd's telegraphed rock) stays where it landed, in its crater of cracks
##             and dust (the cover map), with grit round it.
##   STONE     starfall: a fallen star leaves its stone in the crater, dark basalt with cracks glowing and cooling over a minute
##             (stone_glow.gdshader), the star rime round it cooling over the night (the cover's glow).
## In-house Blender models only (props/lore_rubble_*), loaded once behind the
## loading cover. Pools that never grow: a new one takes the place of the oldest out of sight. Load by path (no class_name).

const RL := preload("res://core/world/realm/realm_land.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const ROCKS := ["res://art/models/props/lore_rubble_a_m.glb", "res://art/models/props/lore_rubble_c_m.glb", "res://art/models/props/lore_rubble_d_m.glb"]      ## (the old rock_a / rock_b read as white low-poly balls)
const GRIT := ["res://art/models/props/lore_rubble_a_p.glb", "res://art/models/props/lore_rubble_b_p.glb", "res://art/models/props/lore_rubble_c_p.glb"]
const MAX_ROCKS := 12
const MAX_CRATERS := 6

var _scenes := {}
var _rocks: Array[Node3D] = []
var _craters: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var placed := 0                       ## (tests)
var _last_t := -100000
var _last_at := Vector3.INF


func _ready() -> void:
	name = "WeatherLitter"
	top_level = true
	_rng.randomize()
	for p: String in ROCKS + GRIT:
		if ResourceLoader.exists(p):
			_scenes[p] = load(p)


## The rubble GLBs are still untextured (docs/world_aaa/blender_conversion.md: on the rebuild list): until they are, the fallen stone
## wears the world's own rock material (RockKit's basalt, which takes the cover too).
func _stone(n: Node3D) -> void:
	var m := RockKit.material("basalt")
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = m


func _make(path: String, size: float) -> Node3D:
	var ps := _scenes.get(path) as PackedScene
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	if n == null:
		return null
	add_child(n)
	# fit its largest side to `size` metres
	var box := AABB()
	var first := true
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := (n.global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var big := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if big > 0.001:
		n.scale = Vector3.ONE * (size / big)
	return n


## Keep a pool at `cap`: the oldest one that is out of sight (or the oldest) goes.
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
	var g: Variant = pool[drop].get_meta(&"grit") if pool[drop].has_meta(&"grit") else null
	if g is Node and is_instance_valid(g):
		(g as Node).queue_free()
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


## The rock that fell in a tremor, left where it landed with grit round it.
func rock(at: Vector3) -> void:
	if _again(at):
		return
	_cull(_rocks, MAX_ROCKS)
	var n := _make(ROCKS[_rng.randi() % ROCKS.size()], _rng.randf_range(0.7, 1.3))
	if n == null:
		return
	_stone(n)
	var y := RL.height_at(at.x, at.z)
	n.global_transform = Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))).scaled(n.scale), Vector3(at.x, y - 0.12, at.z))
	_rocks.append(n)
	var g := _make(GRIT[_rng.randi() % GRIT.size()], _rng.randf_range(1.2, 1.8))
	if g != null:
		_stone(g)
		g.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(g.scale), Vector3(at.x + 0.6, RL.height_at(at.x + 0.6, at.z) - 0.05, at.z))
		n.set_meta(&"grit", g)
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
	var n := _make(ROCKS[_rng.randi() % ROCKS.size()], _rng.randf_range(1.3, 1.8))
	if n == null:
		return
	_stone(n)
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
	var y := RL.height_at(at.x, at.z)
	n.global_transform = Transform3D(Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))).scaled(n.scale), Vector3(at.x, y - 0.25, at.z))
	_craters.append(n)
	placed += 1
