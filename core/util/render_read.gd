class_name RenderRead
extends RefCounted
## Reads the renderer's state without making the main thread wait for it.
##
## With the renderer on its own thread (project setting rendering/driver/threads/thread_model = separate, 22 Nov) every
## RenderingServer getter asked from the main thread (a mesh's arrays, a MultiMesh's box, buffer or transforms, a
## viewport's draw counts or measured times, a particle system's state) waits until the render thread has done everything
## it was sent, the frame it is drawing included. Godot names it once it happens five frames running ("causing
## RenderingServer synchronizations on every frame"); once is a lost frame of overlap.
##
## Here the reads go to the render thread as one call, queued behind what the main thread already sent (so they see it),
## and the answer is taken after the frame's own sync has run it: one frame later, no wait. With the renderer on the main
## thread the call runs at once, as before.
##
##   var boxes: Array = await RenderRead.run(get_tree(), func() -> Array: return rids.map(RenderingServer.multimesh_get_aabb))
##
## The callable runs on the render thread: RenderingServer calls and plain data only (no nodes, no resources' own methods:
## pass RIDs and values in, return values out).


## `fn` run where the renderer's state is current, and what it returned (null if it failed). Await it.
static func run(tree: SceneTree, fn: Callable) -> Variant:
	if RenderingServer.is_on_render_thread():
		return fn.call()
	var box: Array = []
	var f0 := Engine.get_process_frames()
	RenderingServer.call_on_render_thread(func() -> void: box.append(fn.call()))
	# the main loop syncs with the render thread at the end of every iteration, before the frame count goes up: once it
	# has, the call has run (an await from a physics tick passes one process frame of the same iteration first)
	while Engine.get_process_frames() == f0:
		await tree.process_frame
	return box[0] if not box.is_empty() else null


## Awaits the end of a frame drawn after this call: a screenshot read then (viewport get_image) shows the scene as it is now.
## With the renderer on its own thread the first frame_post_draw after a change belongs to the frame before it (that frame
## finishes drawing while this one runs), so the wait runs until the frames drawn have gone past the one in flight now.
static func drawn() -> void:
	if RenderingServer.is_on_render_thread():
		await RenderingServer.frame_post_draw
		return
	var f := Engine.get_frames_drawn()
	while Engine.get_frames_drawn() <= f:
		await RenderingServer.frame_post_draw


## A GPUParticles3D shown or put away through its render instance, not its `visible`: a GPUParticles3D made visible asks the
## renderer whether its particles are inactive, and with the renderer on its own thread that ask waits for the frame in flight
## (core/vfx/vfx.gd keeps its pooled bursts this way). The node is made visible once and stays so. A parent shown again sets
## the instance back to the node's state (shown), as it always did.
static func particles_shown(p: GPUParticles3D, on: bool) -> void:
	if not p.visible:
		p.visible = true
	RenderingServer.instance_set_visible(p.get_instance(), on)


## True when the renderer runs on its own thread (every getter from here would wait for it).
static func threaded() -> bool:
	return not RenderingServer.is_on_render_thread()


## One viewport's counters, read on the render thread once a frame (`pull()`) and kept in `got` a frame later: the measured
## render times and the draws, objects and primitives of each pass. Without the thread the read is at once. One pull a frame
## (a second in the same frame does nothing), and `got` is the main thread's own copy: read it any time.
##   got: cpu (ms, the viewport's render plus the frame setup), gpu (ms), draws, objs, prims, sh_draws, sh_prims, cv_draws
class Stats extends RefCounted:
	var vp: RID
	var got := {}
	var _box: Array = [null]
	var _frame := -1

	func _init(viewport: RID) -> void:
		vp = viewport

	func pull() -> void:
		var f := Engine.get_process_frames()
		if f == _frame or not vp.is_valid():
			return
		_frame = f
		if RenderingServer.is_on_render_thread():
			got = read(vp)
			return
		# the call sent last frame has run (the frame's sync); the one sent now writes the box while this thread is elsewhere
		if _box[0] != null:
			got = _box[0]
		var box := _box
		var v := vp
		RenderingServer.call_on_render_thread(func() -> void: box[0] = read(v))

	func value(key: String, miss: Variant = 0) -> Variant:
		return got.get(key, miss)

	static func read(v: RID) -> Dictionary:
		var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
		var sh := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
		var cv := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS
		return {
			"cpu": RenderingServer.viewport_get_measured_render_time_cpu(v) + RenderingServer.get_frame_setup_time_cpu(),
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(v),
			"draws": RenderingServer.viewport_get_render_info(v, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"objs": RenderingServer.viewport_get_render_info(v, vis, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			"prims": RenderingServer.viewport_get_render_info(v, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"sh_draws": RenderingServer.viewport_get_render_info(v, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"sh_prims": RenderingServer.viewport_get_render_info(v, sh, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"cv_draws": RenderingServer.viewport_get_render_info(v, cv, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		}
