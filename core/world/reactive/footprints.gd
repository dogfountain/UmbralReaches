extends Node3D
## Footprints and footfall puffs: two pooled MultiMeshes of flat quads (footprint.gdshader) and camera-facing puffs (puff.gdshader),
## ring buffers that never grow. The coordinator (reactive_world.gd) calls `lay()` when a walker's stride is done and `puff()` for
## dust, mud spray, ash, salt or a splash. Prints are chosen by the ground under them (RealmLand's biome weights: mud, ash, salt,
## else earth; frost turns any ground to crisp dark marks), live longer on wet ground and in the cold, and fade at distance.
## Writes are per instance (set_instance_transform / custom data), a handful a second; the clock uniform moves at 10 Hz.
## Tiers: ReactiveQuality.PRINTS / PUFFS / PRINT_LIFE. Load by path (no class_name).

const RL := preload("res://core/world/realm/realm_land.gd")
const PrintShader := preload("res://core/world/reactive/footprint.gdshader")
const PuffShader := preload("res://core/world/reactive/puff.gdshader")

enum Shape { BOOT_L, BOOT_R, HOOF }
enum Ground { EARTH, MUD, ASH, SALT, RIME, STONE }

const MAX_PRINTS := 128
const MAX_PUFFS := 36
const HIDDEN := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -500, 0))

var now := 0.0
var laid := 0                       ## prints laid (tests)
var puffed := 0
var _pm: MultiMeshInstance3D
var _fm: MultiMeshInstance3D
var _pmat: ShaderMaterial
var _fmat: ShaderMaterial
var _next_p := 0
var _next_f := 0
var _t := 0.0


func _init() -> void:
	name = "Footprints"
	top_level = true
	_pm = _pool(PrintShader, MAX_PRINTS, true)
	_pmat = _pm.material_override as ShaderMaterial
	_fm = _pool(PuffShader, MAX_PUFFS, false)
	_fmat = _fm.material_override as ShaderMaterial


func _pool(sh: Shader, n: int, flat: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	if flat:
		q.orientation = PlaneMesh.FACE_Y
	mm.mesh = q
	mm.instance_count = n
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = sh
	inst.material_override = m
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	inst.custom_aabb = AABB(Vector3(-700, -80, -700), Vector3(1400, 260, 1400))
	inst.set_meta("chunked", true)
	inst.set_meta("site_owned", true)
	inst.add_to_group(Groups.CULL_SKIP)
	for i in n:
		mm.set_instance_transform(i, HIDDEN)
		mm.set_instance_custom_data(i, Color(0, -1e6, 0.0, 0))
	add_child(inst)
	return inst


func step(dt: float) -> void:
	now += dt
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.1
	_pmat.set_shader_parameter("now", now)
	_fmat.set_shader_parameter("now", now)


## The ground a print would be pressed in at (x, z): a Ground value.
static func ground_at(x: float, z: float, frost: float) -> int:
	var w: Dictionary = RL.biome_weights(x, z)
	var best := "meadow"
	var bw := -1.0
	for k: String in w:
		if float(w[k]) > bw:
			bw = float(w[k])
			best = k
	if frost > 0.35 and best != "crag" and best != "ruin":
		return Ground.RIME
	match best:
		"mud":
			return Ground.MUD
		"ash":
			return Ground.ASH
		"salt":
			return Ground.SALT
		"crag", "ruin":
			return Ground.STONE
	return Ground.EARTH


## Lay a print at p (on the terrain), the walker heading `yaw` (Tracks' convention: forward = (-sin, 0, -cos)).
## Returns the ground it was pressed in (STONE: nothing was laid), so the caller can raise the right puff.
func lay(p: Vector3, yaw: float, shape: int, wet: float, frost: float, scale := 1.0) -> int:
	var g := ground_at(p.x, p.z, frost)
	if g == Ground.STONE:
		return g
	var life := ReactiveQuality.print_life()
	life *= (1.0 + 0.6 * wet) * (1.0 + 0.4 * frost)
	life *= 1.5 if g == Ground.MUD else (0.7 if g == Ground.EARTH and wet < 0.3 else 1.0)
	var y := RL.height_at(p.x, p.z)
	var gx := RL.height_at(p.x + 0.4, p.z) - RL.height_at(p.x - 0.4, p.z)
	var gz := RL.height_at(p.x, p.z + 0.4) - RL.height_at(p.x, p.z - 0.4)
	var up := Vector3(-gx, 0.8, -gz).normalized()
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := up.cross(-fwd).normalized()
	fwd = right.cross(up).normalized() * -1.0
	var s := (0.1 if shape == Shape.HOOF else 0.14) * scale
	var b := Basis(right * s, up, -fwd * s * (1.35 if shape == Shape.HOOF else 1.6))
	var i := _next_p
	_next_p = (_next_p + 1) % mini(ReactiveQuality.prints(), MAX_PRINTS)
	var mm := _pm.multimesh
	mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, y + 0.025, p.z)))
	mm.set_instance_custom_data(i, Color(float(shape + 10 * g), now, life, fposmod(p.x * 0.37 + p.z * 0.11, 1.0)))
	laid += 1
	return g


## A puff at p: kind 0 dust, 1 mud spray, 2 ash, 3 salt, 4 splash. size in metres, life in seconds.
func puff(p: Vector3, kind: int, size := 0.5, life := 0.9) -> void:
	var i := _next_f
	_next_f = (_next_f + 1) % mini(ReactiveQuality.puffs(), MAX_PUFFS)
	var mm := _fm.multimesh
	mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	mm.set_instance_custom_data(i, Color(float(kind), now, life, size))
	puffed += 1


## The puff kind for a ground (-1: none): dust off dry earth, spray off mud, ash, salt; a splash is kind 4 (the caller's).
static func puff_for(g: int, wet: float) -> int:
	match g:
		Ground.MUD:
			return 1
		Ground.ASH:
			return 2
		Ground.SALT:
			return 3
		Ground.STONE:
			return 0
		Ground.EARTH:
			return 0 if wet < 0.45 else -1
	return -1
