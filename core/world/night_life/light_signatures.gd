extends Node3D
## LANDMARK LIGHT SIGNATURES (Luke: "brighter landmarks with fire lights, mysteries etc, with a darker moon").
## The land is dark; every place that matters carries a light of its own, readable from far away, and the wanderer
## navigates the night by them. Two draws for the whole Realm, both one MultiMesh:
##   FAR CARDS  a soft billboard of light per source, 26 m .. 400 m out, that grows with distance (a point of fixed
##              angular size, like a star), unshaded, additive, fog-free, depth-tested (hills hide them). A fire gutters,
##              a window glows steady, a mystery breathes cold and slow, a tower holds a pale gold point, an unkindled
##              brazier shows a faint cold glint that asks to be lit.
##   POOLS      a flat additive disc of coloured light on the ground under a fire or a window, 0 .. 70 m out: the warm
##              pool you see approaching, before the lent real light (FixturePool) reaches it.
## Sources come from the groups the world already keeps (braziers, world_poi hosts, stables, watch posts) and from the
## village's window trails (LivingWindows registers those). Rows live in night_registry.gd. Cost: two draw calls; the
## fade, size, shimmer and drift are worked out in the shaders (signature_card / signature_pool.gdshader), so the script
## only rebuilds the two instance buffers when a row changes (a native hash of the rows four times a second), writes the
## surging rows' boost, and a few uniforms a frame. It wrote every card from GDScript 16 times a second (Living Night
## costs, 21 Nov). A handful of ground raycasts at start.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

const CARD_SHADER := preload("res://core/world/night_life/signature_card.gdshader")
const POOL_SHADER := preload("res://core/world/night_life/signature_pool.gdshader")
const FLOATS := 20                        ## a MultiMesh instance: 12 transform, 4 colour, 4 custom
const NEAR_OFF := 24.0                    ## closer than this the card is gone (the real light and the asset take over)
const NEAR_ON := 90.0
const FAR_FADE_A := 330.0
const FAR_FADE_B := 410.0
const ANGLE := 0.019                      ## on-screen size of a card, radians: a point, not a beacon
const POOL_FADE_A := 34.0
const POOL_FADE_B := 72.0
const TICK := 0.25                        ## the rows' hash read this often; a change rebuilds the buffers

## Landmarks the words below misread or do not know: the great ones that burn nothing glow cold, as old places do.
const KIND_OF := {
	"foundry_pits": Reg.Kind.FIRE, "charcoal": Reg.Kind.FIRE, "mere_chapel": Reg.Kind.WINDOW,
	"hierarch_statue": Reg.Kind.MYSTERY, "hierarch_plinth": Reg.Kind.MYSTERY, "necro_mausoleum": Reg.Kind.MYSTERY, "moor_tor": Reg.Kind.MYSTERY,
	"giant_caps": Reg.Kind.MYSTERY, "orchard_heart": Reg.Kind.MYSTERY, "anchorholds": Reg.Kind.MYSTERY,
}
## Places that are meant to be found: no light of theirs shows from afar, whatever burns inside.
const UNSEEN := ["hidden_find", "cave_", "climb_stair"]
const MYSTERY_WORDS := ["barrow", "crypt", "henge", "stones", "circle", "grave", "cairn", "well", "spring", "altar", "falls", "fall", "crater",
	"chain", "oak", "hollow", "rune", "sigil", "cist", "tomb", "sunk", "mere", "ring", "wisp", "star", "ossuary", "vault", "pit_gate"]
const FIRE_WORDS := ["furnace", "forge", "kiln", "camp", "fire", "hearth", "bonfire", "smithy", "smelter", "lava", "cinder", "pyre"]
const TOWER_WORDS := ["tower", "spire", "watch", "belfry", "bell", "lighthouse", "crane", "keep", "gate"]
const WINDOW_WORDS := ["chapel", "nave", "shrine", "almonry", "hall", "inn", "tavern", "mill", "cottage", "house", "lodge", "hermit", "manor",
	"abbey", "cloister", "town", "kiln", "forge", "smithy", "foundry", "press", "stable", "weir", "ford", "market"]

var _cards: MultiMeshInstance3D
var _pools: MultiMeshInstance3D
var _card_mat: ShaderMaterial
var _pool_mat: ShaderMaterial
var _sig := 0                             ## the rows' hash at the last rebuild
var _card_of := PackedInt32Array()        ## row -> its card instance (-1 none)
var _pool_of := PackedInt32Array()        ## row -> its pool instance (-1 none)
var _surging: Array[int] = []             ## rows whose boost was above 0 at the last write
var _u := {}                              ## uniform name -> the value last written
var _t := 0.0
var _tick := 0.0
var _scan := 0.0
var _ground_q: Array[String] = []
var _hold := 0.0
var _paths := {}                          ## instance id -> hash of its path (get_path builds a string: once a node)
static var _spark_tex: ImageTexture
static var _pool_tex: ImageTexture


func _ready() -> void:
	_tick = TickPhase.first(self, TICK)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	global_transform = Transform3D.IDENTITY
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_card_mat = card_material()
	_cards = _multimesh("FarCards", quad, _card_mat)
	var flat := QuadMesh.new()
	flat.size = Vector2.ONE
	flat.orientation = PlaneMesh.FACE_Y
	_pool_mat = pool_material()
	_pools = _multimesh("Pools", flat, _pool_mat)
	Events.brazier_kindled.connect(_on_kindled)
	_scan = 0.0


## The far card's material: unshaded, additive, billboard, fog-free, vertex colour as albedo (NightWarm draws one behind the loading cover).
static func card_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CARD_SHADER
	m.set_shader_parameter("spark", _spark())
	return m


static func pool_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = POOL_SHADER
	m.set_shader_parameter("pool_tex", _pool())
	return m


func _multimesh(n: String, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # its buffer is rewritten when the rows change (its parent is off too)
	mi.set_meta(&"live_pool", true)             # (WorldLanes.cull_scatter leaves a runtime pool alone)
	mi.name = n
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))      # the instances span the Realm
	mi.extra_cull_margin = 200.0
	mi.ignore_occlusion_culling = true
	mi.add_to_group(Groups.CULL_SKIP)
	add_child(mi)
	return mi


func _on_kindled(_b: Node3D) -> void:
	_scan = 0.0
	_hold = 0.0


func _process(delta: float) -> void:
	_t += delta
	Reg.pulse = maxf(0.0, Reg.pulse - delta * 1.8)
	visible = Reg.enabled
	if not Reg.enabled:
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 6.0 if Reg.size() > 0 else 1.0
		_discover()
	_ground_step()
	_uniforms()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, TICK)
	var sig := hash([Reg.on, Reg.kind, Reg.gain, Reg.pos, Reg.ground, Reg.real])
	if sig != _sig:
		_sig = sig
		_rebuild()
	_boosts()


func _path_hash(n: Node) -> int:
	var id := n.get_instance_id()
	if not _paths.has(id):
		_paths[id] = hash(n.get_path())
	return _paths[id]


## Rows from the groups the world already keeps. A cheap pass (a few hundred nodes), every six seconds.
func _discover() -> void:
	var tree := get_tree()
	for n: Node in tree.get_nodes_in_group(Groups.BRAZIER):
		var b := n as Brazier
		if b == null or not b.is_inside_tree():
			continue
		var key := "br_%s_%d" % [b.name, _path_hash(b)]
		var p := b.global_position + Vector3(0.0, 1.5, 0.0)
		var fresh := not Reg.has(key)
		if b.lit:
			Reg.put(key, p, Reg.Kind.FIRE, 1.15, b.global_position.y, true)
		else:
			Reg.put(key, p + Vector3(0.0, 0.3, 0.0), Reg.Kind.COLD, 0.7, b.global_position.y, true)
		if fresh:
			_ground_q.append(key)
	var looks := 6                               # hosts looked through for a flame this pass (the rest a moment later)
	for n: Node in tree.get_nodes_in_group(&"world_poi"):
		var h := n as Node3D
		if h == null or not h.is_inside_tree():
			continue
		var key := "poi_%d" % _path_hash(h)
		if Reg.has(key) or _dark.has(key):
			continue
		var c := h.global_position
		var cm: Variant = h.get_meta("centre") if h.has_meta("centre") else null      # (a null default still errors when absent)
		if cm is Vector3 and (cm as Vector3).length_squared() > 0.01:
			c = cm
		var id := String(h.get_meta("poi", String(h.name))).to_lower().trim_prefix("poi_")
		var k: int = int(h.get_meta("sig_kind")) if h.has_meta("sig_kind") else _classify(id)
		if k < 0:
			if looks <= 0:
				_scan = 0.1
				continue
			looks -= 1
			var flame := _flame(h) if not UNSEEN.any(func(w: String) -> bool: return id.begins_with(w)) else Vector3.INF
			if flame == Vector3.INF:
				_dark[key] = true
			else:
				Reg.put(key, flame, Reg.Kind.FIRE, 0.62, flame.y - 1.0, true)       # (a light of its own: no pool, none lent)
				_ground_q.append(key)
			continue
		var height := 4.5 if k == Reg.Kind.TOWER else 2.2
		Reg.put(key, c + Vector3(0.0, height, 0.0), k, 0.62 if k != Reg.Kind.MYSTERY else 0.8, c.y)
		_ground_q.append(key)
	for n: Node in tree.get_nodes_in_group(&"night_signal"):      # the waymarks' small lights (realm_waymarks.gd): a card from afar, a real light of their own
		var sn := n as Node3D
		if sn == null or not sn.is_inside_tree():
			continue
		var skey := "sig_%d" % _path_hash(sn)
		if Reg.has(skey):
			continue
		var sp := sn.global_position
		Reg.put(skey, sp, int(sn.get_meta("sig_kind", Reg.Kind.FIRE)), float(sn.get_meta("sig_gain", 0.5)), sp.y - 1.0, true)
		_ground_q.append(skey)
	for g: StringName in [&"stables", &"watch_post"]:
		for n: Node in tree.get_nodes_in_group(g):
			var h := n as Node3D
			if h == null or not h.is_inside_tree():
				continue
			var key := "%s_%d" % [g, _path_hash(h)]
			if Reg.has(key):
				continue
			var c := h.global_position
			Reg.put(key, c + Vector3(0.0, 3.0 if g == &"watch_post" else 2.0, 0.0), Reg.Kind.TOWER if g == &"watch_post" else Reg.Kind.WINDOW, 0.6, c.y)
			_ground_q.append(key)


var _dark := {}                           ## keys of the landmarks with no light of their own: no card, no pool


## What a landmark's light is, by its id; -1 when nothing says it has one (_flame looks for one then). A cave, a hidden
## cache, a siege line had a hearth's orange light and its moths with nothing burning there.
static func _classify(s: String) -> int:
	if KIND_OF.has(s):
		return KIND_OF[s]
	if s.begins_with("town_"):
		return Reg.Kind.WINDOW
	for w: String in FIRE_WORDS:
		if s.contains(w):
			return Reg.Kind.FIRE
	for w: String in TOWER_WORDS:
		if s.contains(w):
			return Reg.Kind.TOWER
	for w: String in MYSTERY_WORDS:
		if s.contains(w):
			return Reg.Kind.MYSTERY
	for w: String in WINDOW_WORDS:
		if s.contains(w):
			return Reg.Kind.WINDOW
	return -1


## Where a warm lamp or flame burns among the landmark's own nodes, or INF.
static func _flame(h: Node3D) -> Vector3:
	for l: OmniLight3D in h.find_children("*", "OmniLight3D", true, false):
		if l.light_color.r > 0.85 and l.light_color.b < 0.5 and l.light_energy > 0.1:
			return l.global_position
	return Vector3.INF


## Six ground raycasts a frame at most: a source's pool lies on the real ground under it.
func _ground_step() -> void:
	if _ground_q.is_empty():
		return
	if not Phys.open():
		Phys.at_tick(_ground_step)               # its rays on the physics tick (physics on its own thread)
		return
	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	var n := 0
	while n < 6 and not _ground_q.is_empty():
		var key: String = _ground_q.pop_back()
		var i: int = Reg.keys.get(key, -1)
		if i < 0:
			continue
		var p: Vector3 = Reg.pos[i]
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 40.0, p.z), Vector3(p.x, p.y - 80.0, p.z), Layers.WORLD)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			Reg.ground[i] = (hit.position as Vector3).y
		n += 1


## The two instance buffers from the rows, in one write each: a card for every row that is on, a pool for every row on
## without a real light of its own (and not an unkindled glint). Only when a row has changed.
func _rebuild() -> void:
	var n := Reg.size()
	_card_of.resize(n)
	_pool_of.resize(n)
	var cb := PackedFloat32Array()
	var pb := PackedFloat32Array()
	var nc := 0
	var np := 0
	for i in n:
		_card_of[i] = -1
		_pool_of[i] = -1
		if Reg.on[i] == 0:
			continue
		var p: Vector3 = Reg.pos[i]
		var k := int(Reg.kind[i])
		var col := Reg.row_colour(i)
		var ks := 1.25 if k == Reg.Kind.FIRE or k == Reg.Kind.TOWER else (0.8 if k == Reg.Kind.WINDOW else 1.0)
		cb.append_array([1.0, 0.0, 0.0, p.x, 0.0, 1.0, 0.0, p.y, 0.0, 0.0, 1.0, p.z,
			col.r, col.g, col.b, Reg.gain[i], Reg.phase[i], float(k), Reg.boost[i], ks])
		_card_of[i] = nc
		nc += 1
		if Reg.real[i] == 0 and k != Reg.Kind.COLD:
			var r := (4.6 if k == Reg.Kind.FIRE else (2.4 if k == Reg.Kind.WINDOW else 3.4)) * 2.0
			var gy: float = float(Reg.ground[i]) + 0.07
			pb.append_array([r, 0.0, 0.0, p.x, 0.0, 1.0, 0.0, gy, 0.0, 0.0, r, p.z,
				col.r, col.g, col.b, Reg.gain[i], Reg.phase[i], float(k), Reg.boost[i], p.y - gy])
			_pool_of[i] = np
			np += 1
	_cards.multimesh.instance_count = nc
	_cards.multimesh.buffer = cb
	_pools.multimesh.instance_count = np
	_pools.multimesh.buffer = pb
	_surging.clear()


## A kindling's surge (KindlingSurge eases the rows' boost back down): only those rows' custom data is written.
func _boosts() -> void:
	var now: Array[int] = []
	for i in Reg.size():
		if Reg.boost[i] > 0.0:
			now.append(i)
	for i: int in _surging:
		if not now.has(i):
			now.append(i)                     # once more at its rest (0)
	for i: int in now:
		if i >= _card_of.size():
			continue
		var b: float = Reg.boost[i]
		if _card_of[i] >= 0:
			_cards.multimesh.set_instance_custom_data(_card_of[i], Color(Reg.phase[i], float(Reg.kind[i]), b, _card_ks(i)))
		if _pool_of[i] >= 0:
			var gy: float = float(Reg.ground[i]) + 0.07
			_pools.multimesh.set_instance_custom_data(_pool_of[i], Color(Reg.phase[i], float(Reg.kind[i]), b, float(Reg.pos[i].y) - gy))
	_surging.clear()
	for i: int in now:
		if Reg.boost[i] > 0.0:
			_surging.append(i)


func _card_ks(i: int) -> float:
	var k := int(Reg.kind[i])
	return 1.25 if k == Reg.Kind.FIRE or k == Reg.Kind.TOWER else (0.8 if k == Reg.Kind.WINDOW else 1.0)


## What the whole set shares, written to the two materials only when it changes (the shaders read TIME themselves).
## to: 0 both materials, 1 the cards only, 2 the pools only.
func _uniforms() -> void:
	_set_u("gm", Reg.gain_mul, 0)
	_set_u("flash", Reg.flash, 0)
	_set_u("pulse", Reg.pulse, 0)
	_set_u("rain", Reg.rain, 0)
	_set_u("gust", Reg.gust, 0)
	_set_u("haze", Reg.haze, 1)
	_set_u("vis", Reg.vis, 1)
	_set_u("indoor", Reg.indoor, 2)


func _set_u(nm: String, v: float, to: int) -> void:
	var was := float(_u.get(nm, INF))
	if absf(was - v) < 0.002 and not (v == 0.0 and was != 0.0):
		return                                  # (a material written re-uploads its uniforms: only a change the eye could see)
	_u[nm] = v
	if to != 2:
		_card_mat.set_shader_parameter(nm, v)
	if to != 1:
		_pool_mat.set_shader_parameter(nm, v)


## A soft point: a hot centre, a long gentle skirt.
static func _spark() -> ImageTexture:
	if _spark_tex:
		return _spark_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = a * a * 0.5 + pow(a, 6.0) * 0.55
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	_spark_tex = ImageTexture.create_from_image(img)
	return _spark_tex


## A flat pool of light: bright near the middle, a long fall-off to a soft rim.
static func _pool() -> ImageTexture:
	if _pool_tex:
		return _pool_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * 0.9 + a * 0.1))
	_pool_tex = ImageTexture.create_from_image(img)
	return _pool_tex
