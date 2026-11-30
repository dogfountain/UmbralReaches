extends Node3D
## DRIFTING MIST BANKS, LIT BY WHAT BURNS IN THEM. Eight broad, soft banks of low mist drift across the ground
## round the wanderer on a slow wind (the wind turns now and then), wrapping at 70 m so the mist is always about him
## and never pops. They are pale and blue in the open; where a bank passes a fire or a lit window the light stains it
## warm, a glow in the fog; a mystery stains it cold. So the dark between landmarks is not empty: it moves, and every
## light has a halo of weather. Flat soft quads (a generated cloud texture), unshaded, alpha-blended, a proximity fade
## where they meet the ground so there is no hard line. One MultiMesh, eight instances (N), updated by formula.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Land := preload("res://core/world/realm/realm_land.gd")

const N := 8                              ## banks (each a large alpha quad: overdraw is the cost, so few); none on the low detail setting
const HALF := 70.0
const OPEN := Color(0.36, 0.46, 0.66)
## the air's own colour by place (Luke, 24 Nov: coloured air, deep not bright): the bank's alpha is unchanged, only its hue
const FOG_REGION := {
	"fen": Color(0.14, 0.62, 0.58), "mere": Color(0.12, 0.58, 0.64), "reedmere": Color(0.16, 0.62, 0.5), "stillwater": Color(0.14, 0.5, 0.66),
	"thornwood": Color(0.42, 0.26, 0.78), "henge": Color(0.55, 0.24, 0.5), "rift": Color(0.78, 0.34, 0.2), "foundry": Color(0.78, 0.4, 0.18),
	"downs": Color(0.62, 0.72, 0.9), "cairns": Color(0.62, 0.72, 0.9), "plinth": Color(0.6, 0.7, 0.9), "glade": Color(0.18, 0.7, 0.62),
	"barrows": Color(0.22, 0.34, 0.86), "ossuary": Color(0.24, 0.34, 0.84), "necropolis": Color(0.24, 0.36, 0.84), "nave": Color(0.14, 0.6, 0.72),
	"orchard": Color(0.7, 0.36, 0.62), "moor": Color(0.56, 0.4, 0.74),
}
const FOG_BIOME := {"fen": Color(0.14, 0.6, 0.58), "oldforest": Color(0.4, 0.28, 0.76), "ash": Color(0.76, 0.36, 0.2), "ruin": Color(0.26, 0.38, 0.82),
	"glade": Color(0.18, 0.7, 0.62), "crag": Color(0.45, 0.55, 0.85)}
static var _fog_cells := {}                ## 16 m cell -> that place's fog colour (region_at once per cell, not per bank per tick)

var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _off: Array[Vector2] = []
var _size: PackedFloat32Array = PackedFloat32Array()
var _near: PackedInt32Array = PackedInt32Array()   ## the rows on within a bank's reach of the wanderer (twice a second)
var _near_t := 0.0
var _lift: PackedFloat32Array = PackedFloat32Array()
var _wind := Vector2(0.45, 0.15)
var _wind_goal := Vector2(0.45, 0.15)
var _wind_t := 0.0
var _t := 0.0
var _gy := 0.0
var _tick := 0.0
static var _tex: ImageTexture


func _ready() -> void:
	_near_t = TickPhase.first(self, 0.5)
	_tick = TickPhase.first(self, 0.05)
	top_level = true
	global_transform = Transform3D.IDENTITY
	var rng := RandomNumberGenerator.new()
	rng.seed = 77031
	for i in N:
		_off.append(Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF)))
		_size.append(rng.randf_range(30.0, 50.0))
		_lift.append(rng.randf_range(0.5, 1.7))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	var mat := material()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = quad
	_mm.instance_count = N
	_mm.visible_instance_count = 0
	_mi = MultiMeshInstance3D.new()
	_mi.set_meta(&"live_pool", true)            # (WorldLanes.cull_scatter leaves a runtime pool alone)
	_mi.name = "MistBanks"
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # moved every rendered frame (a warning a frame otherwise)
	_mi.multimesh = _mm
	_mi.material_override = mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
	_mi.add_to_group(Groups.CULL_SKIP)
	add_child(_mi)


## The mist banks' material: unshaded alpha, depth fade where it meets the ground (NightWarm draws one behind the loading cover).
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _cloud()
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 6.0            # (map audit, 18 Nov: 2.5 m drew the bank's contour on every slope as a hard line)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA      # gone within 2 m of the eye, whole by 14: a bank at
	m.distance_fade_min_distance = 2.0                                    # eye height seen edge-on was a white wall
	m.distance_fade_max_distance = 14.0
	return m


func _process(delta: float) -> void:
	_t += delta
	visible = Reg.enabled and Settings.detail >= 1
	if not visible:
		return
	# the wind turns slowly
	_wind_t -= delta
	if _wind_t <= 0.0:
		_wind_t = randf_range(40.0, 90.0)
		var a := randf() * TAU
		_wind_goal = Vector2(cos(a), sin(a)) * randf_range(0.25, 0.7)
	_wind = _wind.lerp(_wind_goal, minf(1.0, delta * 0.05))
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if player == null:
		return
	var pp := player.global_position
	_gy = lerpf(_gy, pp.y, minf(1.0, delta * 0.6)) if _t > 1.0 else pp.y
	for i in N:
		_off[i] += _wind * delta * (0.8 + 0.4 * _size[i] / 62.0)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.05)
	# every bank lies within HALF of the wanderer and reaches half its size (at most 27.5 m): only rows that near can stain
	# one. Gathered twice a second; the stain loop then reads a few rows, not the whole registry 160 times a second
	# (Living Night costs, 21 Nov)
	_near_t -= 0.05
	if _near_t <= 0.0:
		_near_t = TickPhase.next(_near_t, 0.5)
		_near.clear()
		var lim := (HALF * 1.42 + 30.0) * (HALF * 1.42 + 30.0)
		for r in Reg.rows_near(pp, HALF * 1.42 + 30.0):
			if Reg.on[r] == 0:
				continue
			var q0: Vector3 = Reg.pos[r]
			var ddx := q0.x - pp.x
			var ddz := q0.z - pp.z
			if ddx * ddx + ddz * ddz < lim:
				_near.append(r)
	var n := 0
	for i in N:
		# wrap round the wanderer
		var o := _off[i]
		var rel := Vector2(fposmod(o.x - pp.x + HALF, HALF * 2.0) - HALF, fposmod(o.y - pp.z + HALF, HALF * 2.0) - HALF)
		# on the ground under the bank itself (the wanderer's own height laid every bank flat at a rise's height: from a tor the
		# whole valley went under one pale sheet), the water's face where it drifts over a mere; never far from the wanderer's
		# own level (a bank far below is hidden by the land anyway)
		var bx := pp.x + rel.x
		var bz := pp.z + rel.y
		var under := Land.water_y_at(bx, bz) if Land.in_water(bx, bz) else Land.height_at(bx, bz)
		var w := Vector3(bx, maxf(under, _gy - 30.0) + _lift[i] + 0.25 * sin(_t * 0.07 + float(i)), bz)
		var edge := 1.0 - smoothstep(HALF * 0.55, HALF * 0.98, maxf(absf(rel.x), absf(rel.y)))
		var tint := _air(bx, bz)
		var warm := 0.0
		var cold := 0.0
		# a fire or window within the bank's reach stains it; the nearest decides
		var reach := _size[i] * 0.55
		var best := reach * reach
		for r: int in _near:
			if r >= Reg.size() or Reg.on[r] == 0:
				continue
			var q: Vector3 = Reg.pos[r]
			var dx := q.x - w.x
			var dz := q.z - w.z
			var d2 := dx * dx + dz * dz
			if d2 < best:
				best = d2
				var f := 1.0 - sqrt(d2) / reach
				var k := int(Reg.kind[r])
				warm = f * Reg.gain[r] if k != Reg.Kind.MYSTERY and k != Reg.Kind.COLD else 0.0
				cold = f * Reg.gain[r] if k == Reg.Kind.MYSTERY else 0.0
		tint = tint.lerp(Color(1.0, 0.62, 0.3), clampf(warm, 0.0, 1.0) * 0.8)
		tint = tint.lerp(Color(0.4, 0.85, 1.0), clampf(cold, 0.0, 1.0) * 0.8)
		var a := (0.085 + 0.1 * maxf(warm, cold)) * edge * (0.85 + 0.15 * sin(_t * 0.11 + float(i) * 2.0)) * (1.0 - Reg.indoor) * (1.0 + 1.5 * float(Reg.fx.fogbound))
		var s := _size[i]
		var yaw := float(i) * 0.9 + _t * 0.004
		_mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, 1.0, s)), w))
		_mm.set_instance_color(n, Color(tint.r, tint.g, tint.b, a))
		n += 1
	_mm.visible_instance_count = n


## A cloud: low-frequency noise under a round fall-off, so no bank has an edge.
static func _cloud() -> ImageTexture:
	if _tex:
		return _tex
	var n := 96
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 3
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var fall := 1.0 - smoothstep(0.2, 1.0, r)
			var v := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(fall * (0.25 + 0.9 * v) , 0.0, 1.0)))
	_tex = ImageTexture.create_from_image(img)
	return _tex


## The air's colour at (x, z): its region's, else its biome's, else the open night's.
static func _air(x: float, z: float) -> Color:
	var key := Vector2i(floori(x / 16.0), floori(z / 16.0))
	if _fog_cells.has(key):
		return _fog_cells[key]
	var c := OPEN
	var r := RealmLayout.region_at(x, z)
	if not r.is_empty():
		c = FOG_REGION.get(String(r.get("id", "")), FOG_BIOME.get(String(r.get("biome", "")), OPEN))
	_fog_cells[key] = c
	return c
