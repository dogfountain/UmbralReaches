class_name RealHost
extends Node
## The pools and the one frame loop behind RealFx (core/vfx/real/real_fx.gd). One of these lives under the scene (RealFx makes
## it); nothing here is a skill's business: skills call RealFx and never touch the host.
##
## POOLS (all built once, by RealFx.warm() behind the loading cover; every node is kept for the night):
##   particle slots  6 kinds x a fixed count of GPUParticles3D, each with its OWN process and draw ShaderMaterial over the kit's
##                   shared shaders (a slot's uniforms are rewritten per play: nothing is compiled or allocated per cast)
##   cores           HDR billboards (MeshInstance3D)         hazes   heat-haze billboards        shocks   refraction rings
##   layers          the TEXTURED shapes (real_layer.gdshaderinc): SURFS surfaces (a ring, an arc, a tube, a cone, a dome: one grid
##                   bent by real_mesh.gdshader) and CARDS quads (facing the lens, a strip between two points, or laid in a
##                   plane), every one sharing a single material and driven by instance uniforms
##   lights          OmniLight3D (this host's own: never governed or budgeted, no shadow), at most LIGHT_CAP alive
##   decals          Decal nodes, at most DECAL_CAP alive
## A play takes a free slot, or steals the one that has run longest, so the cost per frame is flat however many casts there are.
## ONE _process walks the live items (a few dozen at the very most), driving instance uniforms, light energies, decal fades and
## the delayed calls (RealFx.later), and puts finished particle slots away.

const Access := preload("res://ui/access.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const MOTION := preload("res://core/vfx/real/real_motion.gdshader")
const SMOKE := preload("res://core/vfx/real/real_smoke.gdshader")
const SPARK := preload("res://core/vfx/real/real_spark.gdshader")
const CHUNK := preload("res://core/vfx/real/real_chunk.gdshader")
const SURF := preload("res://core/vfx/real/real_mesh.gdshader")
const CARD := preload("res://core/vfx/real/real_card.gdshader")
const MESHES := {&"chunk": preload("res://art/models/vfx/chunk.obj"), &"shard": preload("res://art/models/vfx/shard.obj")}
const CORE := preload("res://core/vfx/real/real_core.gdshader")
const HAZE := preload("res://core/vfx/real/real_haze.gdshader")
const GONE_FADE := 0.4                    ## seconds a light takes to go out once the node it lights is freed
const SHOCK := preload("res://core/vfx/real/real_shock.gdshader")

enum Kind { SMOKE, DUST, SPARK, EMBER, DEBRIS, STREAM }

## Emitters per kind and the particles each holds (a play's `ratio` emits a share of them).
const COUNT := {Kind.SMOKE: 8, Kind.DUST: 4, Kind.SPARK: 8, Kind.EMBER: 5, Kind.DEBRIS: 4, Kind.STREAM: 10}
const AMOUNT := {Kind.SMOKE: 22, Kind.DUST: 18, Kind.SPARK: 44, Kind.EMBER: 30, Kind.DEBRIS: 12, Kind.STREAM: 22}
const CORES := 8
const HAZES := 4
const SHOCKS := 5
const SURFS := 30
const CARDS := 26
const LIGHT_CAP := 4                      ## cast lights alive at once (beside Vfx's own LIGHT_CAP of 12)
const DECAL_CAP := 6

## What a play rewrites on a slot's process material first (a play then overrides what it names).
const PROC_BASE := {
	"aim": Vector3.UP, "cone": 0.6, "speed": Vector2(2.0, 6.0), "gravity": Vector3(0.0, -9.8, 0.0), "drag": 0.0, "lift": 0.0,
	"swirl": 0.0, "swirl_freq": 0.8, "radius": 0.0, "ring": 0.0, "ring_out": 0.0, "flat_k": 0.0, "pull": 0.0,
	"size": Vector2(0.2, 0.4), "grow": 1.0, "ground_y": -10000.0, "bounce": 0.0, "friction": 0.6, "life_var": 0.5, "spin": 1.0,
}
## How much of the night's wind takes each kind (real_motion.gdshader): all of it smoke and embers, a stone's chips none.
const WIND_K := {Kind.SMOKE: 1.0, Kind.DUST: 0.7, Kind.SPARK: 0.5, Kind.EMBER: 1.0, Kind.DEBRIS: 0.0, Kind.STREAM: 0.6}
const PROC_KIND := {
	Kind.SMOKE: {"gravity": Vector3.ZERO, "drag": 1.4, "lift": 0.8, "swirl": 1.2, "size": Vector2(0.9, 1.8), "grow": 2.4,
		"speed": Vector2(0.6, 2.2), "cone": 0.9, "radius": 0.3, "life_var": 0.35},
	Kind.DUST: {"gravity": Vector3(0.0, -0.5, 0.0), "drag": 1.8, "lift": 0.1, "size": Vector2(0.7, 1.3), "grow": 2.0,
		"speed": Vector2(0.4, 1.4), "cone": 1.4, "flat_k": 0.8, "life_var": 0.3},
	Kind.SPARK: {"gravity": Vector3(0.0, -14.0, 0.0), "drag": 0.6, "size": Vector2(0.03, 0.06), "bounce": 0.35, "friction": 0.55,
		"speed": Vector2(6.0, 14.0), "cone": 0.7},
	Kind.EMBER: {"gravity": Vector3.ZERO, "lift": 1.8, "drag": 0.8, "swirl": 0.9, "size": Vector2(0.025, 0.05),
		"speed": Vector2(0.3, 2.2), "cone": 1.2, "life_var": 0.6},
	Kind.DEBRIS: {"gravity": Vector3(0.0, -16.0, 0.0), "drag": 0.1, "size": Vector2(0.04, 0.11), "bounce": 0.4, "friction": 0.5,
		"speed": Vector2(3.0, 8.0), "cone": 0.8, "spin": 12.0, "life_var": 0.25},
	Kind.STREAM: {"gravity": Vector3(0.0, -1.0, 0.0), "lift": 0.5, "drag": 2.5, "size": Vector2(0.03, 0.05),
		"speed": Vector2(0.2, 1.4), "cone": 1.6},
}

## A pooled particle emitter with its own materials.
class Slot extends RefCounted:
	var kind := 0
	var node: GPUParticles3D
	var proc: ShaderMaterial
	var draw: ShaderMaterial
	var until := 0.0                      ## the host clock at which it is done (INF while a stream runs)
	var follow := 0                       ## a stream: the instance id of the node it follows
	var layers := PackedInt64Array()      ## a stream: the textured shapes that ride with it (a bolt's comet), let go when it stops

class CoreAnim extends RefCounted:
	var node: MeshInstance3D
	var follow := 0                       ## a node it rides (0: it burns where it was played) ...
	var off := Vector3.ZERO               ## ... and where it sits from it
	var t := 0.0
	var dur := 0.1
	var shape := 0
	var size := 1.0
	var peak := 1.0

class HazeAnim extends RefCounted:
	var node: MeshInstance3D
	var follow := 0
	var off := Vector3.ZERO
	var t := 0.0
	var dur := 1.0
	var radius := 1.0
	var peak := 1.0

class ShockAnim extends RefCounted:
	var node: MeshInstance3D
	var t := 0.0
	var dur := 0.4

class LightAnim extends RefCounted:
	var node: OmniLight3D
	var t := 0.0
	var dur := 0.3
	var shape := 0
	var peak := 1.0
	var range_ := 4.0
	var flick := 0.0
	var pri := 1
	var born := 0.0
	var seed := 0.0
	var follow := 0                   # instance id of what it lights: it moves with it, and when that leaves the tree it fades out over GONE_FADE
	var off := Vector3.ZERO
	var gone := -1.0
	var renew := false                # a play that asks for it again on the same node keeps this one burning

class DecalAnim extends RefCounted:
	var node: Decal
	var t := 0.0
	var dur := 3.0
	var glow := 0.0
	var alpha := 1.0
	var cool := 9.0                       ## how fast the glow dies (0: it holds, breathing, until the mark fades: a sigil)
	var spin := 0.0
	var hue := Color.WHITE
	var follow := 0                       ## a node it rides; when that leaves the tree the mark fades
	var off := Vector3.ZERO               ## where it sits from what it rides
	var hold := false                     ## it waits at full strength while what it rides stands

## A textured shape at play (one per pooled node, made once: a play only rewrites it).
class LayerAnim extends RefCounted:
	var node: MeshInstance3D
	var gen := 0                          ## the play it is on (RealHost._gen): a handle from an earlier play no longer reaches it
	var live := false
	var t := 0.0
	var dur := 0.5
	var pos := Vector3.ZERO
	var basis := Basis.IDENTITY
	var s0 := Vector3.ONE
	var s1 := Vector3.ONE
	var grow := 3.0
	var tin := 0.1
	var tout := 0.3
	var flash := 0.0
	var hold := false                     ## it stays (its age waits before the dissolve) until stop_layer
	var follow := 0
	var off := Vector3.ZERO               ## where it sits from what it follows, in the world
	var rot := false                      ## it turns with what it follows
	var spin := 0.0
	var strobe := 0.0                     ## a lightning stroke: seconds between re-strikes (each picks another stroke)
	var next := 0.0
	var chan := Vector4.ZERO
	var mixp := Vector4.ZERO

static var _gen := 0                      ## every layer play of every host counts on from here: a handle never repeats, not on a new night's host
var _t := 0.0                             ## the host clock (follows Engine.time_scale like the particles do)
var _slots: Array = []                    ## per kind: Array[Slot]
var _busy: Array[Slot] = []
var _streams: Array[Slot] = []
var _cores: Array[MeshInstance3D] = []
var _hazes: Array[MeshInstance3D] = []
var _shocks: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _decals: Array[Decal] = []
var _core_live: Array[CoreAnim] = []
var _haze_live: Array[HazeAnim] = []
var _shock_live: Array[ShockAnim] = []
var _light_live: Array[LightAnim] = []
var _decal_live: Array[DecalAnim] = []
var _layers: Array[LayerAnim] = []        ## SURFS surfaces, then CARDS cards
var _layer_live: Array[LayerAnim] = []
var _later: Array = []                    ## [time, Callable]
var _quad: QuadMesh
var _plane: PlaneMesh
var _core_mat: ShaderMaterial
var _haze_mat: ShaderMaterial
var _shock_mat: ShaderMaterial
var _layer_mats: Array[ShaderMaterial] = []   ## the surfaces' and the cards'
var _fog_sent := [Vector4.ZERO, Vector2.ZERO]
var _built := false
# the held charge rig (RealFx.charge): one core and one haze that ride the staff head while a spell is gathered
var _charge_core: MeshInstance3D
var _charge_haze: MeshInstance3D
var _charge_seen := -10.0
var _charge_gather := 0.0


func _ready() -> void:
	name = "RealFx"
	set_process(true)


## Make every pooled node (once). Called by RealFx.warm() behind the loading cover, or lazily by the first play.
func build() -> void:
	if _built:
		return
	_built = true
	var noise: Texture2D = RealDecals.NOISE
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_plane = PlaneMesh.new()
	_plane.size = Vector2.ONE
	for k in Kind.values():
		var arr: Array = []
		for i in int(COUNT[k]):
			arr.append(_make_slot(k, i, noise))
		_slots.append(arr)
	_core_mat = ShaderMaterial.new()
	_core_mat.shader = CORE
	for i in CORES:
		_cores.append(_make_quad("RealCore%d" % i, _core_mat))
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = HAZE
	_haze_mat.render_priority = -1            # it draws the SOLID scene again, bent: drawn after a flame, it wiped the flame out (a dark hole in the fire)
	_haze_mat.set_shader_parameter("noise_tex", noise)
	for i in HAZES:
		_hazes.append(_make_quad("RealHaze%d" % i, _haze_mat))
	_shock_mat = ShaderMaterial.new()
	_shock_mat.shader = SHOCK
	_shock_mat.render_priority = -1
	for i in SHOCKS:
		var mi := MeshInstance3D.new()
		mi.name = "RealShock%d" % i
		mi.mesh = _plane
		mi.material_override = _shock_mat
		_prep(mi)
		_shocks.append(mi)
	for i in LIGHT_CAP:
		var l := OmniLight3D.new()
		l.name = "RealLight%d" % i
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 0.5
		l.omni_attenuation = 1.3
		# (30 Nov, the visuals audit LL-71: "player_orb" let LightPolicy.apply_all zero this fog energy on a settings change; the pool's
		# lights are this host's own, as Vfx's flashes are: LightPolicy and the LightDirector leave them)
		l.set_meta(&"light_class", &"vfx")
		l.set_meta(&"policy_own", true)
		l.set_meta(&"ld_gov", true)
		l.visible = false
		add_child(l)
		_lights.append(l)
	for i in DECAL_CAP:
		var d := Decal.new()
		d.name = "RealDecal%d" % i
		d.upper_fade = 0.3
		d.lower_fade = 0.3
		d.normal_fade = 0.6                # Godot remaps the facing to 0..1: a wall, a post or a leg (0.5) takes none of it; a 45 degree slope keeps 0.7
		d.visible = false
		add_child(d)
		_decals.append(d)
	var grid := PlaneMesh.new()               # the one mesh of every surface: real_mesh.gdshader bends it
	grid.size = Vector2.ONE
	grid.subdivide_width = 55
	grid.subdivide_depth = 11
	grid.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.5), Vector3(3.0, 5.0, 3.0))
	for card in [false, true]:
		var mat := ShaderMaterial.new()
		mat.shader = CARD if card else SURF
		mat.set_shader_parameter("flow_pack", RealDecals.FLOW)
		mat.set_shader_parameter("shape_pack", RealDecals.SHAPE)
		mat.set_shader_parameter("bolt_strip", RealDecals.BOLT)
		mat.set_shader_parameter("noise_pack", noise)
		_layer_mats.append(mat)
		for i in (CARDS if card else SURFS):
			var a := LayerAnim.new()
			a.node = _make_quad("RealCard%d" % i, mat) if card else MeshInstance3D.new()
			if not card:
				a.node.name = "RealSurf%d" % i
				a.node.mesh = grid
				a.node.material_override = mat
				_prep(a.node)
			_layers.append(a)
	_charge_core = _make_quad("RealChargeCore", _core_mat)
	_charge_haze = _make_quad("RealChargeHaze", _haze_mat)


func _prep(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	add_child(mi)


func _make_quad(nm: String, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = _quad
	mi.material_override = mat
	_prep(mi)
	return mi


func _make_slot(kind: int, i: int, noise: Texture2D) -> Slot:
	var s := Slot.new()
	s.kind = kind
	s.proc = ShaderMaterial.new()
	s.proc.shader = MOTION
	s.proc.set_shader_parameter("stretch_mode", kind == Kind.SPARK or kind == Kind.EMBER or kind == Kind.STREAM)
	s.draw = ShaderMaterial.new()
	match kind:
		Kind.SPARK, Kind.EMBER, Kind.STREAM:
			s.draw.shader = SPARK
		Kind.DEBRIS:
			s.draw.shader = CHUNK
			s.proc.set_shader_parameter("mesh_mode", true)
		_:
			s.draw.shader = SMOKE
			s.draw.set_shader_parameter("noise_tex", noise)
			s.draw.set_shader_parameter("flip_tex", RealDecals.FLIP)
	var p := GPUParticles3D.new()
	p.name = "Real%d_%d" % [kind, i]
	p.amount = int(AMOUNT[kind])
	p.lifetime = 1.0
	p.one_shot = kind != Kind.STREAM
	p.explosiveness = 1.0 if kind != Kind.STREAM else 0.0
	p.local_coords = false
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # moved and restarted in one frame: interpolated, a burst was born between its last place and this one
	p.fixed_fps = 0
	p.visibility_aabb = AABB(Vector3(-12, -8, -12), Vector3(24, 16, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.process_material = s.proc
	p.draw_pass_1 = MESHES[&"chunk"] if kind == Kind.DEBRIS else _quad
	p.material_override = s.draw
	p.emitting = false
	p.visible = true
	add_child(p)
	RenderingServer.instance_set_visible(p.get_instance(), false)
	s.node = p
	return s


# --- particle plays -----------------------------------------------------------------------------------------------------------

## Play `kind` at `at` for `life` seconds: `ratio` of its particles, `proc` over the kind's motion, `draw` over its look. Returns
## the slot (a stream is held by it until stop_stream).
func play(kind: int, at: Vector3, life: float, ratio: float, proc: Dictionary, draw: Dictionary) -> Slot:
	build()
	var s := _acquire(kind)
	var pm := s.proc
	for key: String in PROC_BASE:
		pm.set_shader_parameter(key, PROC_BASE[key])
	var over: Dictionary = PROC_KIND.get(kind, {})
	for key: String in over:
		pm.set_shader_parameter(key, over[key])
	for key: String in proc:
		pm.set_shader_parameter(key, proc[key])
	pm.set_shader_parameter("centre", at)
	pm.set_shader_parameter("wind_k", 0.0 if proc.has("pull") else float(WIND_K[kind]) * (1.0 - WxState.shelter))
	for key: String in draw:
		s.draw.set_shader_parameter(key, draw[key])
	var p := s.node
	p.lifetime = maxf(life, 0.05)
	p.amount_ratio = clampf(ratio, 0.02, 1.0)
	p.global_position = at
	p.global_rotation = Vector3.ZERO
	RenderingServer.instance_set_visible(p.get_instance(), true)
	p.restart()
	p.emitting = true
	s.until = _t + life + 0.25 if kind != Kind.STREAM else INF
	s.follow = 0
	_drop_layers(s)
	if not _busy.has(s):
		_busy.append(s)
	return s


func _acquire(kind: int) -> Slot:
	var arr: Array = _slots[kind]
	var oldest: Slot = arr[0]
	for v: Variant in arr:
		var s: Slot = v
		if s.until <= _t and not _busy.has(s):
			return s
		if s.until < oldest.until:
			oldest = s
	if oldest.kind == Kind.STREAM and _streams.has(oldest):
		_streams.erase(oldest)
	return oldest


## A continuous emitter that rides `follower` (its drawn, interpolated place every frame) until stop_stream: a bolt shedding
## embers, a lance's wake. Null when every stream is held by a live follower.
func start_stream(follower: Node3D, proc: Dictionary, draw: Dictionary, life: float) -> Slot:
	build()
	for v: Variant in _slots[Kind.STREAM]:
		var s: Slot = v
		if s.follow != 0 and is_instance_valid(instance_from_id(s.follow)) and _streams.has(s):
			continue
		var at := follower.global_position
		var got := play(Kind.STREAM, at, life, 1.0, proc, draw)
		got.follow = follower.get_instance_id()
		if not _streams.has(got):
			_streams.append(got)
		return got
	return null


func stop_stream(s: Slot) -> void:
	if s == null or s.kind != Kind.STREAM:
		return
	s.node.emitting = false
	s.follow = 0
	s.until = _t + s.node.lifetime + 0.2
	_streams.erase(s)
	_drop_layers(s)


func _drop_layers(s: Slot) -> void:
	for h in s.layers:
		stop_layer(h)
	s.layers.clear()


# --- cores, hazes, shocks, lights, decals ----------------------------------------------------------------------------------

func play_core(at: Vector3, col: Color, white: Color, size: float, life: float, shape: int, peak: float, star: float, follow: Node3D = null) -> void:
	build()
	var mi := _free_quad(_cores, _core_live)
	mi.global_position = at
	mi.set_instance_shader_parameter(&"col", Vector3(col.r, col.g, col.b))
	mi.set_instance_shader_parameter(&"white", Vector3(white.r, white.g, white.b))
	mi.set_instance_shader_parameter(&"star", star)
	mi.set_instance_shader_parameter(&"k", 0.0)
	mi.visible = true
	var a: CoreAnim = null
	for c in _core_live:
		if c.node == mi:
			a = c
	if a == null:
		a = CoreAnim.new()
		a.node = mi
		_core_live.append(a)
	a.t = 0.0
	a.dur = maxf(life, 0.016)
	a.shape = shape
	a.size = size
	a.peak = peak * Access.flash()
	a.follow = follow.get_instance_id() if follow != null else 0
	a.off = at - follow.global_position if follow != null else Vector3.ZERO
	mi.scale = Vector3.ONE * size


func play_haze(at: Vector3, tint: Color, radius: float, life: float, strength: float, follow: Node3D = null) -> void:
	build()
	var mi := _free_quad(_hazes, _haze_live)
	mi.global_position = at
	mi.set_instance_shader_parameter(&"strength", strength)
	mi.set_instance_shader_parameter(&"seed", randf() * 10.0)
	mi.set_instance_shader_parameter(&"k", 0.0)
	mi.visible = true
	var a: HazeAnim = null
	for h in _haze_live:
		if h.node == mi:
			a = h
	if a == null:
		a = HazeAnim.new()
		a.node = mi
		_haze_live.append(a)
	a.t = 0.0
	a.dur = maxf(life, 0.05)
	a.radius = radius
	a.follow = follow.get_instance_id() if follow != null else 0
	a.off = at - follow.global_position if follow != null else Vector3.ZERO
	mi.scale = Vector3.ONE * radius * 1.4


func play_shock(at: Vector3, normal: Vector3, radius: float, life: float, strength: float, lining: Color) -> void:
	build()
	var mi: MeshInstance3D = null
	for n in _shocks:
		if not n.visible:
			mi = n
			break
	if mi == null:
		var best := -1.0
		var oldest: ShockAnim = null
		for a0 in _shock_live:
			if a0.t / a0.dur > best:
				best = a0.t / a0.dur
				oldest = a0
		mi = oldest.node
		_shock_live.erase(oldest)
	var nn := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var cam := get_viewport().get_camera_3d()
	if normal == Vector3.ZERO and cam != null:
		nn = (cam.global_position - at).normalized()
	var x := nn.cross(Vector3.UP if absf(nn.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(nn).normalized()
	mi.global_transform = Transform3D(Basis(x * radius * 2.0, nn, z * radius * 2.0), at + nn * 0.05)
	mi.set_instance_shader_parameter(&"progress", 0.0)
	mi.set_instance_shader_parameter(&"strength", strength)
	mi.visible = true
	_shock_mat.set_shader_parameter("lining", Vector3(lining.r, lining.g, lining.b))
	var a := ShockAnim.new()
	a.node = mi
	a.dur = maxf(life, 0.05)
	_shock_live.append(a)


## A pooled OmniLight3D with an envelope. `hue` is an LDR colour; `shape` a RealCurves shape; `flicker` 0..1 of a fire's shake.
## `pri` as Vfx.light (0 spark, 1 default, 2 heavy, 3 the player's own). `negative` eats light (a void).
func play_light(at: Vector3, hue: Color, energy: float, rng: float, life: float, shape: int, flicker: float, pri: int, negative: bool,
		follow: Node3D = null, renew := false) -> void:
	build()
	if renew and follow != null:
		for a1 in _light_live:
			if a1.renew and a1.follow == follow.get_instance_id():
				a1.t = 0.0
				return
	var l: OmniLight3D = null
	for n in _lights:
		if not n.visible:
			l = n
			break
	var stolen: LightAnim = null
	if l == null:
		var vkey := 1 << 60
		for a0 in _light_live:
			var key := a0.pri * (1 << 30) + int(a0.born * 100.0)
			if key < vkey:
				vkey = key
				stolen = a0
		if stolen == null or stolen.pri > pri:
			return
		l = stolen.node
		_light_live.erase(stolen)
	l.global_position = at
	l.light_color = Color.WHITE if negative else hue      # (a tinted negative light leaves the hue's opposite on the ground: a green pool)
	l.light_negative = negative
	l.omni_range = rng
	l.light_energy = 0.0
	l.visible = true
	var a := LightAnim.new()
	a.node = l
	a.dur = maxf(life, 0.03)
	a.shape = shape
	a.peak = energy * Access.flash()
	a.range_ = rng
	a.flick = flicker
	a.pri = pri
	a.born = _t
	a.seed = randf() * 10.0
	a.renew = renew
	if follow != null:
		a.follow = follow.get_instance_id()
		a.off = at - follow.global_position
	_light_live.append(a)


## A mark on the world from the painted sets (RealDecals.SETS): `hue` tints it, `glow` is the HDR power of its emission, which
## cools at `cool` a life (0: it holds and breathes, a sigil); `spin` turns it (rad/s). `follow` a node it rides and fades
## with when that leaves the tree; `hold` it waits at full strength while that node stands.
func play_decal(at: Vector3, normal: Vector3, kind: StringName, radius: float, life: float, hue: Color, glow: float, cool: float, spin: float,
		follow: Node3D = null, hold := false) -> DecalAnim:
	build()
	var d: Decal = null
	for n in _decals:
		if not n.visible:
			d = n
			break
	if d == null:
		var best := -1.0
		var oldest: DecalAnim = null
		for a0 in _decal_live:
			var u0 := -1.0 if a0.follow != 0 else a0.t / a0.dur      # a mark that rides something standing (a ward's circle, a well's seal: where its reach ends) is never taken for a scorch
			if u0 > best:
				best = u0
				oldest = a0
		if oldest == null:
			return null
		d = oldest.node
		_decal_live.erase(oldest)
	var nn := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var x := nn.cross(Vector3.RIGHT if absf(nn.x) < 0.95 else Vector3.UP).normalized()
	var z := x.cross(nn).normalized()
	var rot := Basis(Vector3.UP, randf() * TAU)
	# (1.4 tall reached a stall's planks and step treads 0.6 m up, so 0.8. A wide mark's box goes deeper, not higher: over 7 m the land falls away
	# from the plane it is laid on, and a ward's circle was cut off there)
	var wide := maxf(radius - 2.5, 0.0)
	var above := 0.5 + 0.03 * wide
	var below := 0.3 + 0.28 * wide
	d.global_transform = Transform3D(Basis(x, nn, z) * rot, at + nn * (above - below) * 0.5)
	d.size = Vector3(radius * 2.0, above + below, radius * 2.0)
	d.upper_fade = 0.3 if wide <= 0.0 else 0.12             # (the fade runs from the box's middle: the ground itself stays at full strength)
	var tex := RealDecals.textures(kind)
	d.texture_albedo = tex[0]
	d.texture_emission = tex[1]
	d.texture_normal = tex[2]
	d.albedo_mix = 0.9
	d.modulate = Color(hue.r, hue.g, hue.b, 0.0)
	d.emission_energy = 0.0
	d.visible = true
	var a := DecalAnim.new()
	a.node = d
	a.dur = maxf(life, 0.2)
	a.glow = glow
	a.cool = cool
	a.spin = spin
	a.hue = hue
	a.alpha = 0.92 if kind != &"frost" else 0.7
	if follow != null:
		a.follow = follow.get_instance_id()
		a.off = d.global_position - follow.global_position
		a.hold = hold
	_decal_live.append(a)
	return a


# --- textured layers ---------------------------------------------------------------------------------------------------------

## Play a textured shape: `card` false a surface, true a card. `p` the element's palette, `o` the look and the play's own
## options over it (RealFx.surf has the list). Returns a handle for stop_layer (0: none, every slot is held).
func play_layer(card: bool, at: Vector3, p: Dictionary, o: Dictionary) -> int:
	build()
	var from := SURFS if card else 0
	var to := SURFS + CARDS if card else SURFS
	var a: LayerAnim = null
	var best := -1.0
	for i in range(from, to):
		var c := _layers[i]
		if not c.live:
			a = c
			break
		var u := -1.0 if c.hold else c.t / c.dur          # a held shape is only taken when nothing else can be
		if u > best:
			best = u
			a = c
	if a == null:
		return 0
	_gen += 1
	a.gen = _gen
	a.live = true
	a.t = 0.0
	a.dur = maxf(float(o.get("life", 0.5)), 0.03)
	a.tin = float(o.get("tin", 0.12))
	a.tout = float(o.get("tout", 0.4))
	a.flash = float(o.get("flash", 0.0)) * Access.flash()
	a.hold = bool(o.get("hold", false))
	a.grow = float(o.get("grow", 3.0))
	a.spin = float(o.get("spin", 0.0))
	a.strobe = float(o.get("strobe", 0.0))
	a.next = a.strobe
	var sz: Variant = o.get("size", 1.0)
	a.s0 = sz if sz is Vector3 else Vector3.ONE * float(sz)
	var sz1: Variant = o.get("to", a.s0)
	a.s1 = sz1 if sz1 is Vector3 else Vector3.ONE * float(sz1)
	var f: Node3D = o.get("follow")
	a.follow = f.get_instance_id() if f != null else 0
	a.off = at - f.global_position if f != null else Vector3.ZERO
	a.rot = bool(o.get("rot", false))
	a.pos = at
	if o.has("basis"):
		a.basis = o["basis"]
	else:
		# the node's Y is `normal` (a ring lies in the plane it is normal to), its -Z looks along `dir` (an arc opens that way)
		var up: Vector3 = o.get("normal", Vector3.UP)
		var dir: Vector3 = o.get("dir", Vector3.FORWARD)
		var x := dir.cross(up)
		if x.length_squared() < 0.0001:
			x = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD)
		x = x.normalized()
		a.basis = Basis(x, up.normalized(), x.cross(up).normalized())
		if card and o.has("normal"):          # a card laid on a surface faces along its normal
			a.basis = Basis(a.basis.x, -a.basis.z, a.basis.y)
	var mi := a.node
	var src := float(o.get("src", 0.0))
	var ch := int(o.get("chan", 0))
	a.chan = Vector4(float(randi() % 4), float(o.get("glow", 0.3)), 0.0, 0.0) if src > 1.5 else Vector4(float(ch == 0), float(ch == 1), float(ch == 2), float(ch == 3))
	var tile: Vector2 = o.get("tile", Vector2.ONE)
	var scroll: Vector2 = o.get("scroll", Vector2.ZERO)
	a.mixp = Vector4(src, float(o.get("distort", 0.05)), float(o.get("ntile", 1.0)), randf())
	var er: Vector2 = o.get("erode", Vector2(0.1, 0.6))
	var fd: Vector3 = o.get("fade", Vector3(0.12, 0.12, 0.0))
	var ce: Color = o.get("c_edge", p["r_edge"])
	var cm: Color = o.get("c_mid", p["r_mid"])
	var ci: Color = o.get("c_in", p["r_in"])
	mi.set_instance_shader_parameter(&"chan", a.chan)
	mi.set_instance_shader_parameter(&"uvx", Vector4(tile.x, tile.y, scroll.x, scroll.y))
	mi.set_instance_shader_parameter(&"mix_p", a.mixp)
	mi.set_instance_shader_parameter(&"erode", Vector4(er.x, er.y, float(o.get("edge", 0.08)), float(o.get("depth", 0.3))))
	mi.set_instance_shader_parameter(&"fade", Vector4(fd.x, fd.y, fd.z, float(o.get("taper", 0.0))))
	mi.set_instance_shader_parameter(&"col_edge", Vector4(ce.r, ce.g, ce.b, float(o.get("solid", p["solid"]))))
	mi.set_instance_shader_parameter(&"col_mid", Vector4(cm.r, cm.g, cm.b, float(o.get("mid", 0.45))))
	mi.set_instance_shader_parameter(&"col_in", Vector4(ci.r, ci.g, ci.b, float(o.get("energy", 1.0))))
	mi.set_instance_shader_parameter(&"life", Vector4(0.0, a.tin, a.tout, a.flash))
	mi.set_instance_shader_parameter(&"soft_d", float(o.get("soft", 0.3)))
	mi.set_instance_shader_parameter(&"near", float(o.get("near", 1.2)))
	mi.set_instance_shader_parameter(&"body", float(o.get("body", 0.0)))
	if card:
		var ax: Vector3 = o.get("axis", Vector3.ZERO)
		mi.set_instance_shader_parameter(&"axis", Vector4(ax.x, ax.y, ax.z, float(o.get("stand", 0.0))))
		mi.set_instance_shader_parameter(&"roll", float(o.get("roll", 0.0)))
		mi.extra_cull_margin = 4.0 + ax.length()
	else:
		mi.set_instance_shader_parameter(&"shape", Vector4(float(o.get("r0", 0.6)), float(o.get("r1", 1.0)), float(o.get("h", 0.0)), float(o.get("arc", TAU))))
		mi.set_instance_shader_parameter(&"form", Vector4(float(o.get("bulge", 0.0)), float(o.get("twist", 0.0)), float(o.get("fresnel", 0.0)), 0.0))
	mi.transform = Transform3D(a.basis.scaled_local(a.s0), a.pos)
	mi.visible = true
	if not _layer_live.has(a):
		_layer_live.append(a)
	return a.gen * 64 + _layers.find(a)


func _layer(h: int) -> LayerAnim:
	if h <= 0 or _layers.is_empty():
		return null
	var a := _layers[h % 64]
	return a if a.live and a.gen == h / 64 else null


## Let a held shape go: it dissolves over its `tout`.
func stop_layer(h: int) -> void:
	var a := _layer(h)
	if a != null:
		a.hold = false
		a.follow = 0
		a.t = maxf(a.t, a.dur * (1.0 - a.tout))


func _free_quad(pool: Array[MeshInstance3D], live: Array) -> MeshInstance3D:
	for n in pool:
		if not n.visible:
			return n
	# all live: the one furthest through its life is reused
	var best := -1.0
	var pick: Variant = null
	for a: Variant in live:
		var u := float(a.t) / maxf(float(a.dur), 0.001)
		if u > best:
			best = u
			pick = a
	if pick != null:
		live.erase(pick)
		return pick.node
	return pool[0]


# --- the held charge ----------------------------------------------------------------------------------------------------------

## Drive the held-charge rig this frame: a core riding `at`, a haze growing round it. Call every rendered frame while charging.
func charge(at: Vector3, col: Color, white: Color, size: float, k: float, haze_r: float, haze_k: float) -> void:
	build()
	_charge_seen = _t
	_charge_core.global_position = at
	_charge_core.scale = Vector3.ONE * size
	_charge_core.set_instance_shader_parameter(&"col", Vector3(col.r, col.g, col.b))
	_charge_core.set_instance_shader_parameter(&"white", Vector3(white.r, white.g, white.b))
	_charge_core.set_instance_shader_parameter(&"star", 0.35 + 0.65 * clampf(k / 3.0, 0.0, 1.0))
	_charge_core.set_instance_shader_parameter(&"k", k * Access.flash())
	_charge_core.visible = true
	if haze_k > 0.01:
		_charge_haze.global_position = at
		_charge_haze.scale = Vector3.ONE * haze_r * 2.0
		_charge_haze.set_instance_shader_parameter(&"k", haze_k)
		_charge_haze.set_instance_shader_parameter(&"strength", 0.02)
		_charge_haze.visible = true
	else:
		_charge_haze.visible = false


func charge_end() -> void:
	if _charge_core != null:
		_charge_core.visible = false
		_charge_haze.visible = false
	_charge_seen = -10.0


## True once every `interval` seconds of held charge (the caller then throws a burst of gathering sparks).
func charge_tick(delta: float, interval: float) -> bool:
	_charge_gather += delta
	if _charge_gather >= interval:
		_charge_gather = 0.0
		return true
	return false


# --- the frame loop ----------------------------------------------------------------------------------------------------------

func later(delay: float, call: Callable) -> void:
	_later.append([_t + delay, call])


func clock() -> float:
	return _t


## The delayed layers, on the physics tick: what they lay on the ground is read by a ray (RealFx.ground, RealFx.slope), and with physics on its
## own thread a rendered frame has none to give.
func _physics_process(_delta: float) -> void:
	if _later.is_empty():
		return
	var keep: Array = []
	for item: Array in _later:
		if _t >= float(item[0]):
			(item[1] as Callable).call()
		else:
			keep.append(item)
	_later = keep


## Keep `node` where what it rides is now (nothing when it rides nothing, or that has gone: it stays where it last was).
func _ride(node: Node3D, follow: int, off: Vector3) -> void:
	if follow == 0:
		return
	var f := instance_from_id(follow) as Node3D
	if f != null and f.is_inside_tree():
		node.global_position = f.get_global_transform_interpolated().origin + off


## The night's fog as the shapes' own shader fades by it (real_layer.gdshaderinc fog_through): the Environment's depth ramp and its froxels.
func _fog() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var env := cam.environment if cam.environment != null else cam.get_world_3d().environment
	var ramp := Vector4.ZERO
	var vol := Vector2.ZERO
	if env != null and env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH:
		ramp = Vector4(env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density)
	if env != null and env.volumetric_fog_enabled:
		vol = Vector2(env.volumetric_fog_density, env.volumetric_fog_length)
	if ramp.is_equal_approx(_fog_sent[0]) and vol.is_equal_approx(_fog_sent[1]):
		return
	_fog_sent = [ramp, vol]
	for m in _layer_mats:
		m.set_shader_parameter("fog_ramp", ramp)
		m.set_shader_parameter("fog_vol", vol)


func _process(delta: float) -> void:
	_t += delta
	# held charge rig: gone when nothing drove it for a moment
	if _charge_core != null and _charge_core.visible and _t - _charge_seen > 0.12:
		charge_end()
	# streams ride their followers
	for i in range(_streams.size() - 1, -1, -1):
		var s := _streams[i]
		var f := instance_from_id(s.follow) as Node3D
		if f == null or not is_instance_valid(f) or not f.is_inside_tree():
			stop_stream(s)
			continue
		s.node.global_position = f.get_global_transform_interpolated().origin
	# finished particle slots are put away
	for i in range(_busy.size() - 1, -1, -1):
		var s := _busy[i]
		if _t >= s.until:
			s.node.emitting = false
			RenderingServer.instance_set_visible(s.node.get_instance(), false)
			_busy.remove_at(i)
	for i in range(_core_live.size() - 1, -1, -1):
		var a := _core_live[i]
		a.t += delta
		var u := a.t / a.dur
		if u >= 1.0 or not is_instance_valid(a.node):
			if is_instance_valid(a.node):
				a.node.visible = false
			_core_live.remove_at(i)
			continue
		var e := RealCurves.env(a.shape, u)
		_ride(a.node, a.follow, a.off)
		a.node.set_instance_shader_parameter(&"k", e.x * a.peak)
		a.node.scale = Vector3.ONE * a.size * e.y
	for i in range(_haze_live.size() - 1, -1, -1):
		var a := _haze_live[i]
		a.t += delta
		var u := a.t / a.dur
		if u >= 1.0 or not is_instance_valid(a.node):
			if is_instance_valid(a.node):
				a.node.visible = false
			_haze_live.remove_at(i)
			continue
		_ride(a.node, a.follow, a.off)
		var k := smoothstep(0.0, 0.18, u) * (1.0 - RealCurves.ease_in(u, 1.8))
		a.node.set_instance_shader_parameter(&"k", k)
		a.node.scale = Vector3.ONE * a.radius * 1.4 * (0.8 + 0.3 * u)
	for i in range(_shock_live.size() - 1, -1, -1):
		var a := _shock_live[i]
		a.t += delta
		var u := a.t / a.dur
		if u >= 1.0 or not is_instance_valid(a.node):
			if is_instance_valid(a.node):
				a.node.visible = false
			_shock_live.remove_at(i)
			continue
		a.node.set_instance_shader_parameter(&"progress", u)
	for i in range(_light_live.size() - 1, -1, -1):
		var a := _light_live[i]
		a.t += delta
		var u := a.t / a.dur
		if a.follow != 0 and a.gone < 0.0:
			var f := instance_from_id(a.follow) as Node3D
			if f == null or not f.is_inside_tree():
				a.gone = 0.0                   # what it lit is gone: it goes out with it
			else:
				a.node.global_position = f.get_global_transform_interpolated().origin + a.off
		if a.gone >= 0.0:
			a.gone += delta
		if u >= 1.0 or a.gone >= GONE_FADE or not is_instance_valid(a.node):
			if is_instance_valid(a.node):
				a.node.visible = false
				a.node.light_energy = 0.0
			_light_live.remove_at(i)
			continue
		var e := RealCurves.env(a.shape, u)
		var fl := RealCurves.flicker(_t, a.seed, a.flick) if a.flick > 0.0 else 1.0
		a.node.light_energy = a.peak * e.x * fl * (1.0 - a.gone / GONE_FADE if a.gone >= 0.0 else 1.0)
		a.node.omni_range = a.range_ * (0.75 + 0.25 * minf(e.y, 1.0))
	for i in range(_decal_live.size() - 1, -1, -1):
		var a := _decal_live[i]
		a.t += delta
		if a.follow != 0:
			var f := instance_from_id(a.follow) as Node3D
			var fade_at := a.dur * (0.55 if a.cool > 0.0 else 0.8)      # where its fade begins
			if f == null or not f.is_inside_tree():
				a.follow = 0                  # what it marked is gone: it fades now
				a.t = maxf(a.t, fade_at)
			else:
				if a.hold:
					a.t = minf(a.t, fade_at)
				a.node.global_position = f.get_global_transform_interpolated().origin + a.off
		var u := a.t / a.dur
		if u >= 1.0 or not is_instance_valid(a.node):
			if is_instance_valid(a.node):
				a.node.visible = false
			_decal_live.remove_at(i)
			continue
		var fade_in := smoothstep(0.0, minf(0.03, 0.12 / a.dur), u)
		var out := 1.0 - smoothstep(0.55 if a.cool > 0.0 else 0.8, 1.0, u)
		a.node.modulate = Color(a.hue.r, a.hue.g, a.hue.b, a.alpha * fade_in * out)
		a.node.emission_energy = a.glow * fade_in * (exp(-u * a.cool) if a.cool > 0.0 else out * (0.8 + 0.2 * sin(_t * 2.3)))
		if a.spin != 0.0:
			a.node.rotate_object_local(Vector3.UP, a.spin * delta)
	if not _layer_live.is_empty():
		_fog()
	for i in range(_layer_live.size() - 1, -1, -1):
		var a := _layer_live[i]
		a.t += delta
		if a.hold:
			a.t = minf(a.t, a.dur * (1.0 - a.tout))
		var u := a.t / a.dur
		if u >= 1.0:
			a.node.visible = false
			a.live = false
			_layer_live.remove_at(i)
			continue
		var b := a.basis
		if a.follow != 0:
			var f := instance_from_id(a.follow) as Node3D
			if f == null or not f.is_inside_tree():
				a.follow = 0                  # what it rode is gone: it dissolves where it is
				a.hold = false
				a.t = maxf(a.t, a.dur * (1.0 - a.tout))
				a.node.visible = true
			else:
				a.node.visible = f.is_visible_in_tree()      # (the orb's flame hung in the air while the wanderer was unseen in a Rift Step)
				var fx := f.get_global_transform_interpolated()
				a.pos = fx.origin + a.off
				if a.rot:
					b = fx.basis.orthonormalized() * b
		if a.spin != 0.0:
			a.basis = a.basis.rotated(a.basis.y, a.spin * delta)
		a.node.transform = Transform3D(b.scaled_local(a.s0.lerp(a.s1, RealCurves.ease_out(u, a.grow))), a.pos)
		a.node.set_instance_shader_parameter(&"life", Vector4(u, a.tin, a.tout, a.flash))
		if a.strobe > 0.0 and a.t >= a.next:
			a.next += a.strobe
			a.chan.x = float(randi() % 4)
			a.mixp.w = randf()
			a.node.set_instance_shader_parameter(&"chan", a.chan)
			a.node.set_instance_shader_parameter(&"mix_p", a.mixp)
