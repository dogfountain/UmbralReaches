extends Node3D
## THE MOTES IN THE AIR (24 Dec). Between the landmarks a clear night's air was empty: leaves under trees, fireflies at a few dozen spots,
## and nothing else until a weather came. Every place now has its own small stuff adrift round the wanderer: pollen over the meadows and
## the heath, spores in the old wood, damp in the fen, ash over the ash country, dust in rooms and crypts. They have no light of their own:
## they are seen where the moon comes down between the trunks, round his lantern, in a window's shaft, and go dark in the shade
## (air_motes.gdshader). Rain washes them out of the air, a gale and the intense weathers sweep them away, and what the weather throws
## about is the weather's own (weather_fx.gd).
## One MultiMesh, one draw, moved wholly in the shader; here a few eased numbers and one uniform a frame (how far the air has carried them).
## None on Performance. Cost: under nine thousand vertices and ~10-20k lit pixels: expected ~0.05 ms at Cinematic, not measured on a Mac.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const SH := preload("res://core/world/night_life/air_motes.gdshader")

const COUNT := [0, 1200, 2200]               ## by tier (Performance, Balanced, Cinematic) in the box round the camera
const BOX := Vector3(18.0, 7.0, 18.0)
const WIND_K := 1.1                          ## m/s of drift at full wind strength (a clear night's 0.2: a slow 0.2 m/s)
## what is in the air by the place: [tint, gain, share 0..1, half-size m, fall m/s, wander m]
const KIND := {
	"pollen": [Color(1.0, 0.94, 0.74), 1.0, 0.75, 0.0052, -0.015, 0.26],
	"spores": [Color(0.78, 1.0, 0.76), 1.1, 1.0, 0.005, -0.03, 0.2],
	"damp": [Color(0.74, 0.92, 1.0), 0.8, 0.9, 0.0042, 0.02, 0.16],
	"ash": [Color(0.86, 0.82, 0.8), 1.0, 0.9, 0.0062, 0.16, 0.3],
	"dust": [Color(0.92, 0.92, 1.0), 0.75, 0.5, 0.0044, 0.012, 0.18],
	"room": [Color(1.0, 0.93, 0.82), 0.95, 0.9, 0.0042, 0.008, 0.12],
}
const BIOME := {"meadow": "pollen", "heath": "pollen", "glade": "spores", "oldforest": "spores", "fen": "damp", "ash": "ash",
	"ruin": "dust", "crag": "dust", "salt": "dust"}

var _mm: MultiMeshInstance3D
var _t := 0.0
var _n := -1                                 ## how many are drawn (the tier's)
var _drift := Vector3.ZERO
var _fall := 0.0
var _still := 0.0                            ## 1 under a roof or the land: the wind does not reach
## eased -> goal: tint (rgb), gain, share, size, stir
var _now := PackedFloat32Array([1.0, 0.95, 0.82, 0.0, 0.0, 0.0035, 0.2])
var _goal := PackedFloat32Array([1.0, 0.95, 0.82, 0.0, 0.0, 0.0035, 0.2])
var _goal_fall := 0.0
var _settled := false
static var _mat: ShaderMaterial


func _ready() -> void:
	_t = TickPhase.first(self, 0.5)
	top_level = true
	global_transform = Transform3D.IDENTITY
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true                      # (the format NightWarm draws the material in behind the cover)
	mm.use_custom_data = true
	mm.mesh = quad
	var n: int = COUNT[COUNT.size() - 1]
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 90417
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	_mm = MultiMeshInstance3D.new()
	_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its instances never move: the shader does it
	_mm.set_meta(&"live_pool", true)            # (WorldLanes.cull_scatter, MeshChunks and StaticDraws leave a runtime pool alone)
	_mm.name = "AirMotes"
	_mm.multimesh = mm
	_mm.material_override = material()
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
	_mm.ignore_occlusion_culling = true
	_mm.add_to_group(Groups.CULL_SKIP)
	_mm.visible = false
	add_child(_mm)


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SH
		_mat.set_shader_parameter(&"box", BOX)
	return _mat


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = TickPhase.next(_t, 0.5)
		_choose()
	if not _settled:
		var k := 1.0 - exp(-1.1 * delta)
		var gap := 0.0
		for i in _now.size():
			var d := _goal[i] - _now[i]
			gap = maxf(gap, absf(d) / maxf(absf(_goal[i]), 0.01))
			_now[i] += d * k
		if gap < 0.01:
			_now = _goal.duplicate()
			_settled = true
		_mat.set_shader_parameter(&"tint", Color(_now[0], _now[1], _now[2]))
		_mat.set_shader_parameter(&"gain", _now[3])
		_mat.set_shader_parameter(&"amount", _now[4])
		_mat.set_shader_parameter(&"size", _now[5])
		_mat.set_shader_parameter(&"stir", _now[6])
	var seen := _n > 0 and _now[3] * _now[4] > 0.004
	if _mm.visible != seen:
		_mm.visible = seen
	if not seen:
		return
	_fall = lerpf(_fall, _goal_fall, 1.0 - exp(-delta))
	var w := WxState.dir * (WxState.strength * WIND_K * (1.0 - 0.96 * _still))
	_drift += Vector3(w.x, -_fall, w.y) * delta
	_drift = Vector3(fposmod(_drift.x, BOX.x), fposmod(_drift.y, BOX.y), fposmod(_drift.z, BOX.z))   # a whole box on is the same air: no precision lost over a long night
	_mat.set_shader_parameter(&"drift", _drift)


## Twice a second: what this place has in its air, and how much of it the weather leaves.
func _choose() -> void:
	var n: int = COUNT[LightingQuality.tier()] if Reg.enabled else 0
	if _n != n:
		_n = n
		_mm.multimesh.visible_instance_count = n
	var cam := get_viewport().get_camera_3d()
	if n == 0 or cam == null:
		return
	var cp := cam.global_position
	var under := cp.y < Land.height_at(cp.x, cp.z) - 3.0
	_still = maxf(Reg.indoor, 1.0 if under else 0.0)
	var id := "room"
	if _still < 0.5:
		id = String(BIOME.get(String(RealmLayout.region_at(cp.x, cp.z).get("biome", "")), "pollen"))
	var row: Array = KIND[id]
	var share := float(row[2])
	if _still < 0.5:
		if id == "pollen":
			share *= 0.7 + 0.5 * WxState.forest       # thicker under trees
		var calm := (1.0 - 0.9 * maxf(Reg.rain, WxState.front_rain)) * (1.0 - smoothstep(0.45, 0.9, WxState.strength)) \
			* (1.0 - WxState.snowfall) * (1.0 - 0.8 * clampf(WxState.active, 0.0, 1.0))
		share *= clampf(calm, 0.0, 1.0)
	var c: Color = row[0]
	var g := PackedFloat32Array([c.r, c.g, c.b, float(row[1]), clampf(share, 0.0, 1.0), float(row[3]), float(row[5])])
	_goal_fall = float(row[4])
	if g != _goal:
		_goal = g
		_settled = false
