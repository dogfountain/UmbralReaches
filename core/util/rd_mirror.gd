extends RefCounted
## A FIXED texture that mirrors a ping-pong pair of SubViewports (the trample field, the weather cover), so a shader global can be set to
## it ONCE: setting a texture global re-queues every material that reads it (docs/world_aaa/leaks_and_hygiene.md), and the trample field
## stepped every frame, the cover twice a second, each swapping the global between its two pictures. After each step `sync(src)` copies
## the newest picture into one RenderingDevice texture of the same format on the render thread (a GPU copy, no readback; the shaders see
## it a frame later). Where there is no RenderingDevice (headless, the Compatibility renderer) it falls back to setting the global per
## step. `release()` frees the RD texture (every RID freed on teardown). Load by path (no class_name).

var global := ""
var tex: Texture2DRD = null
var _rd_tex := RID()
var _fallback := false
var _set_once := false
var copies := 0                       ## (tests)
var _syncs := 0


func _init(global_name: String) -> void:
	global = global_name
	if RenderingServer.get_rendering_device() == null:
		_fallback = true
		return
	tex = Texture2DRD.new()


## The newest picture is `src` (a ViewportTexture just drawn): copy it into the mirror (or publish it, without a RenderingDevice).
func sync(src: Texture2D) -> void:
	if src == null:
		return
	_syncs += 1
	if not _fallback and _syncs > 12 and copies == 0:
		_fallback = true                  # (the copy never ran: publish the pictures themselves)
	if _fallback:
		RenderingServer.global_shader_parameter_set(global, src)
		return
	RenderingServer.call_on_render_thread(_copy_rt.bind(src.get_rid()))
	if not _set_once and _rd_tex.is_valid():
		_set_once = true
		RenderingServer.global_shader_parameter_set(global, tex)


func _copy_rt(src_rid: RID) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var from := RenderingServer.texture_get_rd_texture(src_rid)
	if not from.is_valid():
		return
	var fmt := rd.texture_get_format(from)
	if not _rd_tex.is_valid():
		var tf := RDTextureFormat.new()
		tf.format = fmt.format
		tf.width = fmt.width
		tf.height = fmt.height
		tf.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		_rd_tex = rd.texture_create(tf, RDTextureView.new())
		tex.set_deferred("texture_rd_rid", _rd_tex)
	rd.texture_copy(from, _rd_tex, Vector3.ZERO, Vector3.ZERO, Vector3(fmt.width, fmt.height, 1), 0, 0, 0, 0)
	copies += 1


## Free the RD texture on the render thread and wait for it there (30 Nov, perf audit PERF-2). Called from _exit_tree, so at
## a quit too: a render-thread call left queued (a GDScript lambda, as this was) could run or be destroyed after the
## engine had shut GDScript down, the crash class of the quit. The first sync lands any copy still queued (the first
## one creates _rd_tex on the render thread), so its texture is freed here too, not leaked; the second waits for the
## free. A static method holds no script, unlike a lambda (robe_sim frees its GPU work the same way).
func release() -> void:
	if tex == null:
		return                                # (no RenderingDevice: nothing was made)
	RenderingServer.force_sync()
	if not _rd_tex.is_valid():
		return
	var r := _rd_tex
	_rd_tex = RID()
	tex.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_rt.bind(r))
	RenderingServer.force_sync()


static func _free_rt(r: RID) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd != null and rd.texture_is_valid(r):
		rd.free_rid(r)
