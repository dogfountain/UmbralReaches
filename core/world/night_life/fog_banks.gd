extends Node3D
## DRIFTING MIST BANKS, LIT BY WHAT BURNS IN THEM. Eight broad, soft banks of low mist drift across the ground
## round the wanderer on a slow wind (the wind turns now and then), wrapping at 70 m so the mist is always about him
## and never pops. They are pale and blue in the open; where a bank passes a fire or a lit window the light stains it
## warm, a glow in the fog; a mystery stains it cold. So the dark between landmarks is not empty: it moves, and every
## light has a halo of weather. Each bank is a SLAB of air THICK metres deep (a box, its far faces drawn; the shader below walks
## the view ray through it: a generated cloud texture across, thin at its top and bottom, cut where the land or a wall stands
## in it), unshaded, alpha-blended. One MultiMesh, eight instances (N), updated by formula.
## (Until 14 Dec each was a flat quad at 0.5-1.7 m over the ground. At the eye's own height such a sheet is seen edge-on: every
## pixel it covers lands in one or two rows at the horizon, a hard level line of light across the land that walked with the
## wanderer (Luke: "a horizontal line of light difference in front of me when I walk"; PROBLEMS V7, the visual audit 3). A slab has
## no edge-on: from inside it is a soft band of mist, from above a thin veil.)

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const WxState := preload("res://core/weather/wx_state.gd")

const N := 8                              ## banks (each a large alpha box: overdraw is the cost, so few); none on the low detail setting
const THICK := 1.8                        ## m: a bank's depth of air, half above and half below its drifting height
## The slab: the ray from the eye to the box's far face, in the box's own space (-0.5 .. 0.5), clipped to the box and to what
## stands in the view (the depth texture); four taps of the cloud along what is left, each thinned toward the slab's top and
## bottom and inside 2-14 m of the eye (a bank is never a wall at arm's length). The alpha tends to the bank's own (the
## instance colour's) over a long path and to nothing over a short one: never more veil than the old card's, and no edge.
const SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled;
uniform sampler2D cloud : filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float ref_path = 3.5;
varying vec3 l_pos;
varying vec3 l_cam;
varying vec3 w_pos;
void vertex() {
	l_pos = VERTEX;
	l_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 d = l_pos - l_cam;
	vec3 dd = d + step(abs(d), vec3(1e-6)) * 2e-6;
	vec3 t0 = (vec3(-0.5) - l_cam) / dd;
	vec3 t1 = (vec3(0.5) - l_cam) / dd;
	vec3 tn = min(t0, t1);
	vec3 tf = max(t0, t1);
	float t_in = max(max(tn.x, tn.y), max(tn.z, 0.0));
	float t_out = min(min(tf.x, tf.y), min(tf.z, 1.0));
	float len = max(length(w_pos - CAMERA_POSITION_WORLD), 0.001);
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	t_out = min(t_out, length(vp.xyz / vp.w) / len);
	float acc = 0.0;
	if (t_out > t_in) {
		for (int i = 0; i < 4; i++) {
			float t = mix(t_in, t_out, (float(i) + 0.5) * 0.25);
			vec3 q = l_cam + d * t;
			acc += textureLod(cloud, q.xz + 0.5, 0.0).a * max(1.0 - 4.0 * q.y * q.y, 0.0) * smoothstep(2.0, 14.0, t * len);
		}
	}
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (1.0 - exp(-acc * 0.25 * max(t_out - t_in, 0.0) * len / ref_path));
}"""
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
var _y: PackedFloat32Array = PackedFloat32Array()      ## the ground height each bank follows, eased, and where it was then
var _at: PackedVector2Array = PackedVector2Array()
var _wind := Vector2(0.45, 0.15)
var _wind_goal := Vector2(0.45, 0.15)
var _wind_t := 0.0
var _t := 0.0
var _gy := 0.0
var _beat := 0
var _under: PackedFloat32Array = PackedFloat32Array()  ## the ground under each bank at its last look
var _tick := 0.0
static var _tex: ImageTexture
static var _shader: Shader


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
		_y.append(0.0)
		_under.append(0.0)
		_at.append(Vector2.INF)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := material()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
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


## The mist banks' material: the slab shader over the cloud texture (NightWarm draws one behind the loading cover).
static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter(&"cloud", _cloud())
	return m


func _process(delta: float) -> void:
	_t += delta
	visible = Reg.enabled and Settings.detail >= 1
	if not visible:
		return
	# the wind turns slowly
	_wind_t -= delta
	if _wind_t <= 0.0:
		_wind_t = randf_range(20.0, 45.0)
		# (24 Dec) down the weather's own wind, a little off it: the banks slid along a wind of their own, against the grass and the smoke
		_wind_goal = WxState.dir.rotated(randf_range(-0.45, 0.45)) * (randf_range(0.2, 0.45) + 2.0 * WxState.strength)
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
	_beat += 1
	var n := 0
	# (24 Dec) what a bank shows is the moon's light in it, but it is drawn unlit: it stood as pale in the eclipse and under a storm's deck as
	# under the full moon. Keyed as the valley mist and the water's foam are (valley_mist.gdshader); a fire's stain on it is not touched
	var moonlit := lerpf(0.35, 1.0, (1.0 - 0.92 * clampf((Reg.gain_mul - 1.0) / 0.55, 0.0, 1.0)) * (1.0 - 0.7 * Reg.cloud_sky))
	var torn := 1.0 - 0.7 * smoothstep(0.55, 1.0, WxState.strength)       # a gale tears the mist off the ground
	for i in N:
		# wrap round the wanderer
		var o := _off[i]
		var rel := Vector2(fposmod(o.x - pp.x + HALF, HALF * 2.0) - HALF, fposmod(o.y - pp.z + HALF, HALF * 2.0) - HALF)
		# on the ground under the bank itself (the wanderer's own height laid every bank flat at a rise's height: from a tor the
		# whole valley went under one pale sheet), the water's face where it drifts over a mere; never far from the wanderer's
		# own level (a bank far below is hidden by the land anyway)
		var bx := pp.x + rel.x
		var bz := pp.z + rel.y
		# (the mean of four points a quarter of its width out, followed at half a metre a second: on its middle alone a bank dropped a
		# cliff's whole height in one step as it drifted over the edge; one that came round to the other side starts there, unseen)
		var arm := _size[i] * 0.25
		var here := Vector2(bx, bz)
		# the ground under it (four looks at the land) five times a second, two banks a step; at once when it has come round the field
		if (_beat + i) % 4 == 0 or _at[i].distance_to(here) > 8.0:
			_under[i] = (_bed(bx - arm, bz) + _bed(bx + arm, bz) + _bed(bx, bz - arm) + _bed(bx, bz + arm)) * 0.25
		var under := maxf(_under[i], _gy - 30.0)
		_y[i] = under if _at[i].distance_to(here) > 8.0 else move_toward(_y[i], under, 0.5 * 0.05)
		_at[i] = here
		var w := Vector3(bx, _y[i] + _lift[i] + 0.25 * sin(_t * 0.07 + float(i)), bz)
		var edge := 1.0 - smoothstep(HALF * 0.55, HALF * 0.98, maxf(absf(rel.x), absf(rel.y)))
		var tint := _air(bx, bz) * moonlit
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
		var a := (0.085 + 0.1 * maxf(warm, cold)) * edge * (0.85 + 0.15 * sin(_t * 0.11 + float(i) * 2.0)) * (1.0 - Reg.indoor) * (1.0 + 1.5 * float(Reg.fx.fogbound)) * torn
		var s := _size[i]
		var yaw := float(i) * 0.9 + _t * 0.004
		_mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, THICK, s)), w))
		_mm.set_instance_color(n, Color(tint.r, tint.g, tint.b, a))
		n += 1
	_mm.visible_instance_count = n


## What mist lies on at (x, z): the ground, or the water over it.
static func _bed(x: float, z: float) -> float:
	return Land.water_y_at(x, z) if Land.in_water(x, z) else Land.height_at(x, z)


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
