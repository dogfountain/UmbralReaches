extends Node3D
## THE LEAVES THAT COME DOWN (24 Dec visuals pass). A leaf lets go in the crown of a real tree near the eye, swings down on the same wind the
## crowns bend in, comes to rest on the land or the water and lies there a while; more fall where a gust passes (wx_gust_at), a gale strips
## the wood and picks the litter up again, a hard blow on a trunk or lightning in a crown shakes a handful loose (shake()), and the
## wanderer running through the litter kicks it up. All of it lives in the particle process (leaf_fall.gdshader): the script only says where
## the crowns are, a slice at a time when the eye has moved, and how many should fall. It took the place of the renderer's "leaf" pool,
## whose cards faced the eye, came out of the air over his head and fell on through the ground.
## Cost: 320 / 200 / 90 leaves of 12 triangles, one draw, one small compute pass, no shadow. Child of weather_trees.gd, whose lookup grid it
## reads; its shaders are warmed by world_warm.gd (warm_node). Load by path.

const WxState := preload("res://core/weather/wx_state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Blows := preload("res://core/world/reactive/blows.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

const COUNT := [90, 200, 320]            ## leaves by tier (low, medium, high)
const LIFE := 24.0                       ## s: about ten in the air, the rest lying
const SPOTS := 64
const REACH := 26.0                      ## m: the trees whose leaves are seen to fall
const MOVED := 7.0                       ## m the eye goes before the crowns are looked up again
const CALM := 0.34                       ## the share let go on a clear night under a wood
const SHAKE_N := 14                      ## leaves a struck tree drops at once
## species -> the leaf's shape and colour (leaf_fall.gdshader's kind); one not here (a snag) drops none
const LEAF := {"oak": 0.0, "sapling": 0.0, "fruit": 1.0, "birch": 1.0, "willow": 2.0, "windtree": 2.0, "yew": 3.0, "pine": 3.0, "cypress": 3.0}

var trees: Node = null                   ## weather_trees.gd: the lookup grid
var fall := 0.0                          ## (tests) the share asked for now

var _p: GPUParticles3D
var _pm: ShaderMaterial
var _img: Image
var _tex: ImageTexture
var _land: ImageTexture
var _job := -1
var _found := PackedInt32Array()
var _at := Vector3.INF
var _any := false
var _listed := -1
var _kr := {}
var _rng := RandomNumberGenerator.new()
var _t := 0.0


func setup(grid: Node, tier: int) -> void:
	name = "LeafFall"
	trees = grid
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.seed = 90210
	_t = TickPhase.first(self, 0.2)
	_img = Image.create(SPOTS, 2, false, Image.FORMAT_RGBAF)
	_img.fill(Color(0.0, -1000.0, 0.0, -1.0))
	_tex = ImageTexture.create_from_image(_img)
	_pm = ShaderMaterial.new()
	_pm.shader = preload("res://core/weather/leaf_fall.gdshader")
	_pm.set_shader_parameter("spots", _tex)
	_p = _node(_pm, COUNT[clampi(tier, 0, 2)])
	_p.amount_ratio = 0.0
	_p.emitting = false
	add_child(_p)
	Blows.shaker = shake


static func _node(pm: ShaderMaterial, n: int) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.name = "Leaves"
	g.top_level = true
	g.amount = n
	g.lifetime = LIFE
	g.local_coords = false
	g.fixed_fps = 0                        # (each leaf moves every frame: a stepped fall stutters)
	g.randomness = 0.3
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(Vector3(-46, -40, -46), Vector3(92, 80, 92))
	g.process_material = pm
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.subdivide_width = 1
	q.subdivide_depth = 2
	var m := ShaderMaterial.new()
	m.shader = preload("res://core/weather/leaf_card.gdshader")
	q.material = m
	g.draw_pass_1 = q
	return g


## For the loading cover (world_warm.gd): a few leaves of every kind at `at`, so the process and the card are compiled before play.
static func warm_node(at: Vector3) -> GPUParticles3D:
	var img := Image.create(4, 2, false, Image.FORMAT_RGBAF)
	for i in 4:
		img.set_pixel(i, 0, Color(at.x, at.y + 0.6, at.z, float(i)))
		img.set_pixel(i, 1, Color(-1000.0, 0.0, 0.0, 0.0))
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://core/weather/leaf_fall.gdshader")
	pm.set_shader_parameter("spots", ImageTexture.create_from_image(img))
	pm.set_shader_parameter("floor_y", at.y)
	var g := _node(pm, 16)
	g.preprocess = 3.0
	return g


func _exit_tree() -> void:
	Blows.shaker = Callable()


## The whole land's heights, once (1 MB: 2 m a texel, the drawn triangles exactly).
func _land_once() -> void:
	if _land != null or RL._h.size() != RL.GNX * RL.GNZ:
		return
	_land = ImageTexture.create_from_image(Image.create_from_data(RL.GNX, RL.GNZ, false, Image.FORMAT_RF, RL._h.to_byte_array()))
	_pm.set_shader_parameter("land", _land)
	_pm.set_shader_parameter("land_rect", Vector4(RL.GX0, RL.GZ0, 1.0 / RL.STEP, 1.0))


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	if _job >= 0:
		_look()
	elif trees != null and (eye.distance_squared_to(_at) > MOVED * MOVED or trees.count() != _listed):
		_listed = trees.count()                 # (the wood is listed a slice a frame as the night opens)
		_land_once()
		_at = eye
		_found = trees.within(Vector2(eye.x, eye.z), REACH)
		_job = 0
	_t -= dt
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, 0.2)
	# a clear night lets a few go, a gale strips the wood; snow and the wet hold them down
	var want := 0.0
	var open := 1.0 - Reg.indoor
	if _any and open > 0.05:
		want = clampf(CALM * (0.5 + 0.5 * minf(float(_found.size()) / 8.0, 1.0)) + maxf(WxState.strength - 0.2, 0.0) * 1.3 + WxState.shear * 0.3, 0.0, 1.0)
		want *= (1.0 - 0.8 * WxState.snowfall) * open
	fall = want
	if absf(_p.amount_ratio - want) > 0.004:
		_p.amount_ratio = want
	if _p.emitting != (want > 0.01):
		_p.emitting = want > 0.01
	_p.global_position = eye


## Sixteen of the crowns' points a frame.
func _look() -> void:
	if _job == 0:
		_any = false
	var end := mini(_job + 16, SPOTS)
	for i in range(_job, end):
		var c := Color(0.0, -1000.0, 0.0, -1.0)
		var w := -1000.0
		if not _found.is_empty():
			var t: Array = Flora.trees[_found[_rng.randi() % _found.size()]]
			var id := String(t[1])
			var kind := float(LEAF.get(id.substr(0, id.rfind("_")), -1.0))
			if kind >= 0.0:
				var b: Vector3 = t[0]
				var a := _rng.randf() * TAU
				var r := _crown(id, float(t[2])) * sqrt(_rng.randf()) * 0.85
				var x := b.x + cos(a) * r
				var z := b.z + sin(a) * r
				c = Color(x, b.y + float(t[3]) * _rng.randf_range(0.42, 0.82), z, kind)
				w = RL.water_y_at(x, z) if RL.in_water(x, z) else -1000.0
				_any = true
		_img.set_pixel(i, 0, c)
		_img.set_pixel(i, 1, Color(w, 0.0, 0.0, 0.0))
	_job = end
	if _job >= SPOTS:
		_job = -1
		_tex.update(_img.duplicate() as Image)         # (a copy: the next look's writes would race the render thread's upload)


## A tree's crown radius as it stands (its kind's, by the trunk it was grown to: shelter.gd's own reading).
func _crown(id: String, trunk: float) -> float:
	var kr: Array = _kr.get(id, [])
	if kr.is_empty():
		var d := TreeGen.kind(id)
		kr = [float(d.get("spread", 2.0)), maxf(float(d.get("r", 0.0)), 0.01)]
		_kr[id] = kr
	return clampf(float(kr[0]) * trunk / float(kr[1]), 1.0, 14.0) if trunk > 0.0 else float(kr[0])


## A handful shaken out of the crown over `foot` (a blow on the trunk, lightning). False when there are no leaves to be had here (the
## caller throws its own).
func shake(foot: Vector3, n := SHAKE_N) -> bool:
	if _at == Vector3.INF or foot.distance_to(_at) > REACH + MOVED:
		return false
	var best: Array = []
	var bd := 9.0
	for i in _found:
		var t: Array = Flora.trees[i]
		var b: Vector3 = t[0]
		var d := (b.x - foot.x) * (b.x - foot.x) + (b.z - foot.z) * (b.z - foot.z)
		if d < bd:
			bd = d
			best = t
	if best.is_empty():
		return false
	var id := String(best[1])
	var kind := float(LEAF.get(id.substr(0, id.rfind("_")), -1.0))
	if kind < 0.0:
		return true                                    # (a dead tree: nothing to shake)
	var c: Vector3 = best[0]
	var r := minf(_crown(id, float(best[2])), 5.0)
	for i in n:
		var a := _rng.randf() * TAU
		var q := sqrt(_rng.randf()) * r
		var at := Vector3(c.x + cos(a) * q, c.y + minf(float(best[3]) * _rng.randf_range(0.35, 0.6), _rng.randf_range(5.0, 8.0)), c.z + sin(a) * q)
		_p.emit_particle(Transform3D(Basis.IDENTITY, at), Vector3.ZERO, Color.WHITE, Color(kind, 0.0, 0.0, 0.0), GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_CUSTOM)
	return true
