extends Node3D
## MOTHS AND MOTES: the night's small creatures answer light. Pale moths circle every fire, window and mystery
## the wanderer comes near (the five nearest, seven each), flicker as their wings catch the glow, and lift away in a
## scatter when the wanderer runs through; a few come to his own lantern as soon as he stands still, and drift off as
## he walks on. Cold mysteries draw slow cold motes instead of moths. One MultiMesh, about forty billboard quads moved
## by a formula (no node, no physics); the nearest rows are picked twice a second from the night registry.

const Land := preload("res://core/world/realm/realm_land.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const SRC_N := 5
const PER_SRC := 7
const PER_PLAYER := 6
const RANGE := 30.0
const MAX := SRC_N * PER_SRC + PER_PLAYER

var _mm: MultiMeshInstance3D
var _t := 0.0
var _pick := 0.0
var _rows: PackedInt32Array = PackedInt32Array()
var _scatter := PackedFloat32Array()       ## per picked source: 0 calm .. 1 flown
var _calm := 0.0                           ## seconds the wanderer has stood still
var _lantern: Node3D                       ## his lantern's light
var _shelter := 0.0                        ## 1 indoors or under the land: his lantern draws no moths there
static var _tex: ImageTexture


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	for i in SRC_N:
		_rows.append(-1)
		_scatter.append(0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := material()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	_mm = MultiMeshInstance3D.new()
	_mm.set_meta(&"live_pool", true)            # (WorldLanes.cull_scatter leaves a runtime pool alone)
	_mm.name = "Moths"
	_mm.multimesh = mm
	_mm.material_override = mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
	_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # moved every rendered frame (a warning a frame otherwise)
	_mm.add_to_group(Groups.CULL_SKIP)
	add_child(_mm)


## The moths' material: additive billboard quads with a soft dot, vertex colour as albedo (NightWarm draws one behind the loading cover).
static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _moth()
	m.albedo_color = Color(1.4, 1.4, 1.4, 1.0)
	# one passing the lens was a pale orb the size of a fist (the pit hall, the meadow fire: 19 Nov): within ~2.5 m of the
	# camera a moth fades out, and it is drawn as a moth (two wings), not a soft ball
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.9
	m.distance_fade_max_distance = 2.6
	return m


func _process(delta: float) -> void:
	_t += delta
	visible = Reg.enabled
	if not Reg.enabled:
		return
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as CharacterBody3D
	# the drawn position (physics interpolation): a tick position would step the moths against the interpolated body
	var pxf := player.get_global_transform_interpolated() if player != null else Transform3D(Basis.IDENTITY, Vector3(1e6, 0.0, 1e6))
	var pp := pxf.origin
	var speed := player.velocity.length() if player != null else 0.0
	_calm = _calm + delta if speed < 0.6 else maxf(0.0, _calm - delta * 3.0)
	_pick -= delta
	if _pick <= 0.0:
		_pick = TickPhase.next(_pick, 0.5)
		_choose(pp)
	var mm := _mm.multimesh
	var n := 0
	for s in SRC_N:
		var r := _rows[s]
		if r < 0:
			_scatter[s] = move_toward(_scatter[s], 0.0, delta)
			continue
		var p: Vector3 = Reg.pos[r]
		# a run past the source frightens its moths up and out; they settle again in a few seconds
		var d := pp.distance_to(p)
		var fright := clampf((speed - 4.5) / 3.0, 0.0, 1.0) * (1.0 - smoothstep(3.0, 9.0, d))
		_scatter[s] = move_toward(_scatter[s], fright, delta * (3.0 if fright > _scatter[s] else 0.35))
		var cold := int(Reg.kind[r]) == Reg.Kind.MYSTERY
		var col := Reg.row_colour(r).lerp(Color(1, 1, 1), 0.45)
		var vis := smoothstep(RANGE, RANGE * 0.6, d)
		for m in PER_SRC:
			var ph := float(m) * 0.9 + float(s) * 1.7
			var w := (0.9 + 0.5 * float(m % 3)) * (0.35 if cold else 1.0)
			var a := _t * w + ph * 2.1
			var rad := (0.55 + 0.25 * float(m % 4)) * (1.0 + _scatter[s] * 5.0) + 0.2 * sin(_t * 2.3 + ph)
			var h := 0.15 * float(m % 5) - 0.2 + 0.22 * sin(_t * 1.6 + ph * 3.0) + _scatter[s] * 2.0
			var q := p + Vector3(cos(a) * rad, h, sin(a) * rad)
			var size := (0.09 if cold else 0.07) * (0.7 + 0.5 * absf(sin(_t * 17.0 + ph * 5.0)))   # the wings flapping, edge-on and flat
			var glow := (0.45 + 0.55 * absf(sin(_t * 11.0 + ph * 4.0))) * vis * (1.0 - 0.5 * _scatter[s]) * (1.0 - Reg.indoor)
			_put(n, size, q, Color(col.r, col.g, col.b, glow))
			n += 1
	# the wanderer's own lantern calls a few -- out of doors: not in a room, nor under the land (map audit, 18 Nov: they
	# hung round him in the inn, the crypts and the Abbot's pit hall as pale orbs)
	var under := 1.0 if player != null and pp.y < Land.height_at(pp.x, pp.z) - 4.0 else 0.0
	_shelter = move_toward(_shelter, maxf(under, 1.0 if Reg.indoor > 0.5 else 0.0), delta * 2.0)
	if player != null and _calm > 1.5 and _shelter < 1.0:
		var k := clampf((_calm - 1.5) / 4.0, 0.0, 1.0) * (1.0 - _shelter)
		# (the lantern as it is drawn: the player's root never turns, only his body does)
		if _lantern == null or not is_instance_valid(_lantern):
			_lantern = player.find_child("LanternLight", true, false) as Node3D
		var lantern := _lantern.get_global_transform_interpolated().origin if _lantern != null and _lantern.is_inside_tree() else pp + Vector3(0.0, 1.15, 0.0)
		for m in PER_PLAYER:
			var ph2 := float(m) * 1.3
			var a2 := _t * (1.1 + 0.3 * float(m % 3)) + ph2 * 2.0
			var rad2 := 0.5 + 0.18 * float(m % 3) + 0.15 * sin(_t * 2.0 + ph2)
			var q2 := lantern + Vector3(cos(a2) * rad2, 0.25 * sin(_t * 1.4 + ph2 * 2.0), sin(a2) * rad2)
			var s2 := 0.065 * (0.7 + 0.5 * absf(sin(_t * 16.0 + ph2 * 5.0)))
			_put(n, s2, q2, Color(1.0, 0.85, 0.6, k * (0.4 + 0.6 * absf(sin(_t * 12.0 + ph2 * 3.0)))))
			n += 1
	if n > 0:
		mm.buffer = _buf                 # one write a frame (82 instance calls before: Living Night costs, 21 Nov)
	mm.visible_instance_count = n


var _buf := PackedFloat32Array()


## Instance `i` into the frame's buffer: a uniform scale `sz` at `q`, colour `c` (TRANSFORM_3D rows, then the colour).
func _put(i: int, sz: float, q: Vector3, c: Color) -> void:
	if _buf.size() != MAX * 16:
		_buf.resize(MAX * 16)
	var o := i * 16
	_buf[o] = sz
	_buf[o + 1] = 0.0
	_buf[o + 2] = 0.0
	_buf[o + 3] = q.x
	_buf[o + 4] = 0.0
	_buf[o + 5] = sz
	_buf[o + 6] = 0.0
	_buf[o + 7] = q.y
	_buf[o + 8] = 0.0
	_buf[o + 9] = 0.0
	_buf[o + 10] = sz
	_buf[o + 11] = q.z
	_buf[o + 12] = c.r
	_buf[o + 13] = c.g
	_buf[o + 14] = c.b
	_buf[o + 15] = c.a


## The nearest fires, windows and mysteries within range get the moths.
func _choose(pp: Vector3) -> void:
	var best: Array = []
	for i in Reg.rows_near(pp, RANGE):
		if Reg.on[i] == 0 or int(Reg.kind[i]) == Reg.Kind.COLD or int(Reg.kind[i]) == Reg.Kind.TOWER:
			continue
		var d2 := pp.distance_squared_to(Reg.pos[i])
		if d2 < RANGE * RANGE and Interiors.at(Reg.pos[i]) == 0.0:      # a hearth in a room: no moths in the house (map audit: orbs indoors)
			best.append([d2, i])
	best.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var want := PackedInt32Array()
	for j in mini(best.size(), SRC_N):
		want.append(int((best[j] as Array)[1]))
	# keep a source in its slot while it stays wanted (no jump), fill free slots with the new ones
	for s in SRC_N:
		if _rows[s] >= 0 and not want.has(_rows[s]):
			_rows[s] = -1
	for r in want:
		if not _rows.has(r):
			var at := _rows.find(-1)
			if at >= 0:
				_rows[at] = r
				_scatter[at] = 0.0


## A moth seen against the light: two pairs of wings (the fore wings broad and swept, the hind ones small) about a thin
## body, soft at the edges, with a faint halo so a far one still reads as a fleck of light.
static func _moth() -> ImageTexture:
	if _tex:
		return _tex
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var q := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5) / (n * 0.5)
			var ax := absf(q.x)
			var fore := Vector2((ax - 0.42) / 0.46, (q.y + 0.16 - ax * 0.32) / 0.3)     # fore wing: broad, swept up and out
			var hind := Vector2((ax - 0.22) / 0.26, (q.y - 0.3) / 0.22)                  # hind wing: small, below
			var wing := maxf(1.0 - fore.length(), 1.0 - hind.length())
			var body := (1.0 - smoothstep(0.05, 0.11, ax)) * (1.0 - smoothstep(0.5, 0.62, absf(q.y)))
			var halo := 0.18 * clampf(1.0 - q.length(), 0.0, 1.0)
			var a := clampf(maxf(smoothstep(0.0, 0.35, wing), body) + halo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	return _tex
