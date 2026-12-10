extends CompositorEffect
## The night's grade on the HDR scene colour, before the tonemap (30 Nov, the visuals audit VIS-1; the compute pass is
## world/post/grade_hdr.glsl, which says what it does and why). Zone installs it on the WorldEnvironment's Compositor when the
## project setting umbral/rendering/grade_pre_tonemap is true (default false: the shipped path is grade.gdshader alone) or with
## `-- --grade-hdr`, and sets the grade material's `pre_tonemap` so the canvas grade skips the steps done here.
## Its numbers are the grade material's, copied by Zone into `params` a few times a second (region_grade.gd moves the tints by
## region): the render thread never reads the material. Load by path (no class_name).

const SHADER := "res://world/post/grade_hdr.glsl"
## The grade material's float parameters, in the compute shader's push-constant order (after the frame size).
const FLOATS := ["hue_pull", "pull_lit", "band_lo", "band_hi", "saturation", "warm_saturation", "split_amount", "contrast", "pivot",
	"highlight_gain", "warm_min_v", "warm_lean_lo", "warm_lean", "violet_protect", "green_lo", "warm_protect", "jewel", "jewel_min_s"]

var params := PackedFloat32Array()       ## 30 floats after the size: FLOATS, then shadow / mid (rgb, 0), then high rgb, 0 (from_material)
var _rd: RenderingDevice
var _shader := RID()
var _pipeline := RID()


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_rd = RenderingServer.get_rendering_device()
	if _rd != null:
		RenderingServer.call_on_render_thread(_build)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null and _shader.is_valid():
		# (the pipeline goes with its shader; free_rid is render-thread only: from here it was an ERROR at every quit, 10 Dec)
		RenderingServer.call_on_render_thread(_rd.free_rid.bind(_shader))


func _build() -> void:
	var file := load(SHADER) as RDShaderFile
	if file == null:
		push_warning("grade_hdr: %s did not load; the HDR grade is off" % SHADER)
		return
	var spirv := file.get_spirv()
	if spirv.compile_error_compute != "":
		push_warning("grade_hdr: %s" % spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)


## The push constants from the grade material (main thread; Zone calls it a few times a second).
static func from_material(m: ShaderMaterial) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k: String in FLOATS:
		out.append(float(_param(m, k)))
	for k: String in ["shadow_tint", "mid_tint", "high_tint"]:
		var v: Variant = _param(m, k)
		var c := Vector3(v.r, v.g, v.b) if v is Color else (v as Vector3 if v is Vector3 else Vector3.ONE)
		out.append_array(PackedFloat32Array([c.x, c.y, c.z, 0.0]))
	return out


## A material's value, or the shader's default where the material does not set it.
static func _param(m: ShaderMaterial, k: String) -> Variant:
	var v: Variant = m.get_shader_parameter(k)
	if v == null and m.shader != null:
		v = RenderingServer.shader_get_parameter_default(m.shader.get_rid(), k)
	return v if v != null else 0.0


func _render_callback(type: int, render_data: RenderData) -> void:
	if type != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT or not _pipeline.is_valid() or params.size() != 30:
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var push := PackedFloat32Array([float(size.x), float(size.y)])
	push.append_array(params)
	var bytes := push.to_byte_array()          # 32 floats: 128 bytes
	for view in buffers.get_view_count():
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u.binding = 0
		u.add_id(buffers.get_color_layer(view))
		var set_rid := UniformSetCacheRD.get_cache(_shader, 0, [u])
		var cl := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(cl, _pipeline)
		_rd.compute_list_bind_uniform_set(cl, set_rid, 0)
		_rd.compute_list_set_push_constant(cl, bytes, bytes.size())
		_rd.compute_list_dispatch(cl, (size.x - 1) / 8 + 1, (size.y - 1) / 8 + 1, 1)
		_rd.compute_list_end()
