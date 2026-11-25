extends Node
## The trample field: where something has walked through the grass, remembered for a while (Ghost of Tsushima / Horizon style
## interactive foliage: the ground round the camera in a small float texture the grass and bush shaders read). See
## docs/world_aaa/reactive_world.md.
##   Two SubViewports ping-pong (each step one draws trample_sim.gdshader reading the other), 96 or 128 px over a 64 m torus
##   (0.5 to 0.67 m a texel), RGBA16F. The newest one is the global `trample_tex`; `trample_on` goes 1 while it runs.
##   The coordinator (reactive_world.gd) fills `seg` / `prm` (16 slots, a slot with prm.y = 0 is unused) every frame; a step runs
##   every frame, decaying by the real time since the last step, so the spring-back is rate-independent and never stepped.
## Nothing here allocates after the build: the two arrays are written in place and handed to the material each step.
## Load by path (no class_name).

const SimShader := preload("res://core/world/reactive/trample_sim.gdshader")

const LEAN_TAU := 4.5          ## s: the push eases off (the grass springs back)
const FLAT_TAU := 16.0         ## s: the treading lingers a little longer
const TRAIL_TAU := 240.0       ## s: a trail trodden in snow, ash or mud fills back in (A); a quarter of it while snow is falling
const WxState := preload("res://core/weather/wx_state.gd")
const RdMirror := preload("res://core/util/rd_mirror.gd")

var seg := PackedVector4Array()
var prm := PackedVector4Array()
var steps := 0                  ## steps run (tests)

var _vp: Array[SubViewport] = []
var _mat: Array[ShaderMaterial] = []
var _px := 0
var _flip := 0
var _acc := 0.0
var _on := false
var _mirror: RefCounted = null


func _init() -> void:
	name = "TrampleSim"
	seg.resize(16)
	prm.resize(16)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("trample_on", 0.0)
	if _mirror != null:
		_mirror.release()


func _build(px: int) -> void:
	if _mirror != null:
		_mirror.release()                         # (its texture is the old size)
		_mirror = null
	for v in _vp:
		v.queue_free()
	_vp.clear()
	_mat.clear()
	_px = px
	if px <= 0:
		_set_on(false)
		return
	for i in 2:
		var v := SubViewport.new()
		v.name = "Trample%d" % i
		v.size = Vector2i(px, px)
		v.disable_3d = true
		v.transparent_bg = true
		v.use_hdr_2d = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		var m := ShaderMaterial.new()
		m.shader = SimShader
		m.set_shader_parameter("win", ReactiveQuality.WINDOW)
		var r := ColorRect.new()
		r.size = Vector2(px, px)
		r.material = m
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(r)
		add_child(v)
		_vp.append(v)
		_mat.append(m)
	# each reads the other's last picture
	_mat[0].set_shader_parameter("prev", _vp[1].get_texture())
	_mat[1].set_shader_parameter("prev", _vp[0].get_texture())
	_flip = 0


func _set_on(on: bool) -> void:
	if on != _on:
		_on = on
		RenderingServer.global_shader_parameter_set("trample_on", 1.0 if on else 0.0)


## Called every frame by the coordinator after it has written seg / prm. cam_xz: the camera's x, z.
func tick(dt: float, cam_xz: Vector2) -> void:
	var px := ReactiveQuality.trample_px()
	if px != _px:
		_build(px)
	if px <= 0:
		return
	_acc += dt                  # a step every frame (the field never steps: the lean and its spring-back stay smooth at any frame rate)
	var m := _mat[_flip]
	m.set_shader_parameter("cam_xz", cam_xz)
	m.set_shader_parameter("keep_lean", exp(-_acc / LEAN_TAU))
	m.set_shader_parameter("keep_flat", exp(-_acc / FLAT_TAU))
	m.set_shader_parameter("keep_trail", exp(-_acc / (TRAIL_TAU * lerpf(1.0, 0.25, clampf(WxState.snowfall, 0.0, 1.0)))))
	m.set_shader_parameter("seg", seg)
	m.set_shader_parameter("prm", prm)
	_vp[_flip].render_target_update_mode = SubViewport.UPDATE_ONCE
	# (the global is set once and the last step's picture copied into it: a texture global set every frame re-queued every grass
	# material each frame; docs/world_aaa/leaks_and_hygiene.md)
	if _mirror == null:
		_mirror = RdMirror.new("trample_tex")
	if steps > 0:
		_mirror.sync(_vp[1 - _flip].get_texture())
	_set_on(true)
	_flip = 1 - _flip
	_acc = 0.0
	steps += 1
