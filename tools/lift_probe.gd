extends Node
## After-lift frame log (V3, 9 Dec). Boots the night as the game does (world/main.tscn under its loading cover) and, from the frame
## the cover is gone, prints every frame over --budget ms (default 15) with its time since the lift, then a summary of the first
## --seconds (default 30) of play (frames, p50/p99/p99.9, worst, counts over 15/18/33/50 ms in 0-2 s, 2-5 s and after) and quits.
## No calibration, no teleport, nobody moves: the wanderer stands where he wakes. (perf_tour's own 90-frame 4x-pixel calibration
## fills its first 1.6 s after the lift with 15-190 ms frames: it cannot read the lift.)
##   tools/run_capture.sh godot --path . res://tools/lift_probe.tscn -- --loading --luke --no-opening [--fps-log --hitch-log] [--seconds=70]
## --loading: the real cover (a harness boot has none otherwise). --luke: vsync on, 144 fps cap, 1920x1080. --fps-log --hitch-log: the
## game's own PerfWatch lines (HITCH, FPS; its HITCH split reads long "other" on the frames after a lift: trust this log's frame times)
## and RealmStream's STREAM_STEP lines. A PerfWatch-owned flag must not be passed here: `--census` with `--fps-log` is its own pass.
##   --mem=N      every N s of play: heap, objects, nodes, orphans, resources, video memory (MEMWATCH)
##   --tally      after the window: the cost of a whole-tree walk and of find_child("Village") (H1), what the night is made of (nodes
##                that process, scripts that tick, MultiMeshes, lights, colliders, particles) and the memory by kind (F2, F5)
##   --out=3840x2160 --upscale=.. --rows=N --uncapped ...   the 4K output switch (zz/perf_out.gd); LIFTSUM then also prints
##                "PERF4K" lines (p50, 1% low, frames over 6.94/8.33/10 ms) for the whole window and from 5 s on, and
##                "PERFWIN lift_5s+ <frames> <unix times>" for zz/perf_hud.py (GPU ms with MTL_HUD_ENABLED=1 MTL_HUD_LOG_ENABLED=1)
##   --time=a.gd,b.gd   the _process of the nodes running these scripts timed alone (their priority moves to a number nothing else
##                uses, a stamp runs either side): a frame over 2 ms prints SCRIPTTIME (who a periodic burst is)
## PSO+ lines name the frames a pipeline compiled in play; LIFTSUM prints the total.
var main: Node
var budget := 15.0
var seconds := 30.0
var _t := -1.0                        ## s since the lift (-1: not lifted)
var _prev_us := 0
var _lift_ms := 0
var ft := PackedFloat32Array()
var at := PackedFloat32Array()
const _PSO := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
var _pso_prev: Array = []             ## the five compile counters (canvas, mesh, surface, draw, specialization) at the last frame
var _pso_lift: Array = []
var _mem_every := 0.0                 ## --mem=N: every N s of play the heap, objects, nodes, orphans, resources and video memory
var _mem_next := 0.0
var _out: Node                        ## zz/perf_out.gd when a 4K output switch is given
var _w5 := [0, 0.0]                   ## [frames drawn, unix time] at 5 s after the lift (PERFWIN for perf_hud.py)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true                                 # no save writes from this tool
	var luke := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--budget="):
			budget = float(a.trim_prefix("--budget="))
		elif a.begins_with("--seconds="):
			seconds = float(a.trim_prefix("--seconds="))
		elif a == "--luke":
			luke = true
		elif a.begins_with("--time="):
			_time_files = a.trim_prefix("--time=").split(",")
		elif a.begins_with("--mem="):
			_mem_every = float(a.trim_prefix("--mem="))
	Settings.set_preset_fields(1)
	Settings.fullscreen = false
	Settings.render_scale = 0.0
	Settings.fov = 90.0
	Settings.vsync = luke
	Settings.fps_limit = 144 if luke else 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if luke else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = Settings.effective_max_fps()
	get_window().size = Vector2i(1920, 1080) if luke else Vector2i(1600, 1000)
	var po: GDScript = load("res://zz/perf_out.gd")
	po.call("skip_opening")                             # (no New Game opening under the measurement; --no-opening still works)
	if po.call("wanted"):
		_out = po.new()
		add_child(_out)
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


## --time=a.gd,b.gd: the _process of every node running these scripts is timed alone: its priority is moved to a number nothing else
## uses and a stamp node runs just before and just after it. A frame over 2 ms prints "SCRIPTTIME". (F0 a: who the ~32 s burst is.)
class Stamp extends Node:
	var cb: Callable
	func _process(_d: float) -> void:
		cb.call()


var _times: Array = []                ## [file, node, begin usec, end usec]
var _time_files := PackedStringArray()
var _time_set := false


func _time_setup() -> void:
	_time_set = true
	var i := 0
	for n: Node in main.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		if sc == null or not (sc.resource_path.get_file() in _time_files) or not n.is_processing():
			continue
		var e := [sc.resource_path.get_file() + " @" + String(n.get_path()), n, 0, 0]
		_times.append(e)
		n.process_priority = 700000 + 10 * i
		for k in 2:
			var st := Stamp.new()
			st.process_mode = Node.PROCESS_MODE_ALWAYS
			st.process_priority = 700000 + 10 * i + (-1 if k == 0 else 1)
			st.cb = func() -> void: e[2 + k] = Time.get_ticks_usec()
			add_child(st)
		i += 1
	print("TIME %d nodes timed: %s" % [_times.size(), ", ".join(_times.map(func(e: Array) -> String: return String(e[0]).get_slice(" @", 0) + " " + String(e[0]).get_slice(" @", 1).get_file()))])


func _time_report() -> void:
	for e: Array in _times:
		var ms := (int(e[3]) - int(e[2])) / 1000.0
		if ms > 2.0:
			print("SCRIPTTIME t %.2f s %s %.1f ms" % [_t, e[0], ms])


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var d := float(now - _prev_us) / 1e6 if _prev_us > 0 else 0.0     # the real time between frames (vsync smooths the engine's delta)
	_prev_us = now
	if main == null or not main.is_inside_tree() or not main.has_meta("realm_done"):
		return
	if _t < 0.0:
		if main.get_node_or_null("LoadingScreen") != null:
			return
		_t = 0.0
		_lift_ms = Time.get_ticks_msec()
		_pso_prev = _pso_now()
		_pso_lift = _pso_prev
		print("LIFT at wall %d ms: frame %d, PROBE budget %.0f ms, %.0f s" % [_lift_ms, Engine.get_process_frames(), budget, seconds])
		# (falls through: this frame's own time is the one the lift cost)
	_t += d
	if not _time_files.is_empty():
		if not _time_set:
			_time_setup()
		_time_report()
	var pso := _pso_now()
	if pso != _pso_prev:
		var txt := ""
		for k in pso.size():
			if int(pso[k]) != int(_pso_prev[k]):
				txt += " %s+%d" % [["canvas", "mesh", "surface", "draw", "spec"][k], int(pso[k]) - int(_pso_prev[k])]
		print("PSO+ t %.2f s frame %.1f ms%s" % [_t, d * 1000.0, txt])
		_pso_prev = pso
	ft.append(d * 1000.0)
	at.append(_t)
	if _t >= 5.0 and int(_w5[0]) == 0:
		_w5 = [Engine.get_frames_drawn(), Time.get_unix_time_from_system()]
	if d * 1000.0 > budget:
		print("LIFTHITCH t %.2f s (wall %d) %.1f ms" % [_t, Time.get_ticks_msec(), d * 1000.0])
	if _mem_every > 0.0 and _t >= _mem_next:
		_mem_next = _t + _mem_every
		print("MEMWATCH t %.0f s: heap %.0f MB, objects %d, nodes %d, orphans %d, resources %d, video %.0f MB" % [_t,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	if _t >= seconds:
		_report()
		if "--tally" in OS.get_cmdline_user_args():
			_census()
		get_tree().quit()


func _pso_now() -> Array:
	var a := []
	for k: int in _PSO:
		a.append(RenderingServer.get_rendering_info(k as RenderingServer.RenderingInfo))
	return a


func _window(lo: float, hi: float) -> String:
	var n := 0
	var o15 := 0
	var o18 := 0
	var o33 := 0
	var o50 := 0
	var worst := 0.0
	var sum := 0.0
	for i in ft.size():
		if at[i] < lo or at[i] >= hi:
			continue
		var v := ft[i]
		n += 1
		sum += v
		worst = maxf(worst, v)
		if v > budget:
			o15 += 1
		if v > 18.0:
			o18 += 1
		if v > 33.0:
			o33 += 1
		if v > 50.0:
			o50 += 1
	return "[%4.1f-%4.1f s] frames %5d mean %.2f ms | over %.0f ms: %3d  over 18: %3d  over 33: %2d  over 50: %2d | worst %.1f ms" % [lo, hi, n, sum / maxf(1.0, n), budget, o15, o18, o33, o50, worst]


func _report() -> void:
	var s := ft.duplicate()
	s.sort()
	var n := s.size()
	print("LIFTSUM frames %d in %.1f s: p50 %.2f p99 %.2f p99.9 %.2f worst %.1f ms" % [n, _t, s[n >> 1], s[int(n * 0.99)], s[int(n * 0.999)], s[n - 1]])
	var dp := []
	for k in _pso_prev.size():
		dp.append(int(_pso_prev[k]) - int(_pso_lift[k]))
	print("LIFTSUM pipelines compiled after the lift (canvas/mesh/surface/draw/spec): %s" % str(dp))
	print("LIFTSUM ", _window(0.0, 1e9))
	print("LIFTSUM ", _window(0.0, 2.0))
	print("LIFTSUM ", _window(2.0, 5.0))
	print("LIFTSUM ", _window(5.0, 1e9))
	if _out != null:
		var all := PackedFloat32Array()
		var late := PackedFloat32Array()
		for i in ft.size():
			all.append(ft[i] / 1000.0)
			if at[i] >= 5.0:
				late.append(ft[i] / 1000.0)
		print(_out.call("budget_line", "lift_all", all))
		print(_out.call("budget_line", "lift_5s+", late))
		print("PERFWIN lift_5s+ %d %d %.3f %.3f" % [int(_w5[0]), Engine.get_frames_drawn(), float(_w5[1]), Time.get_unix_time_from_system()])
	var worst: Array = []
	for i in ft.size():
		worst.append([ft[i], at[i]])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var line := "LIFTSUM worst 10:"
	for e: Array in worst.slice(0, 10):
		line += "  %.1f ms @ %.2f s" % [e[0], e[1]]
	print(line)


## --tally (after the window): what a whole-tree walk costs (H1, F5), and what the night is made of.
func _census() -> void:
	var t0 := Time.get_ticks_usec()
	var all := get_tree().root.find_children("*", "", true, false)
	var t_walk := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	var v := main.find_child("Village", true, false)
	var t_find := Time.get_ticks_usec() - t0
	var proc := 0
	var phys := 0
	var mm := 0
	var mm_inst := 0
	var lights := {}
	var shapes := 0
	var parts := 0
	var scripts := {}                      ## script path -> [processing nodes, physics-processing nodes]
	for n: Node in all:
		var sc: Script = n.get_script()
		var ip := n.is_processing()
		var ipp := n.is_physics_processing()
		if ip:
			proc += 1
		if ipp:
			phys += 1
		if sc != null and (ip or ipp):
			var k := sc.resource_path
			var e: Array = scripts.get(k, [0, 0])
			e[0] = int(e[0]) + (1 if ip else 0)
			e[1] = int(e[1]) + (1 if ipp else 0)
			scripts[k] = e
		if n is MultiMeshInstance3D:
			mm += 1
			if (n as MultiMeshInstance3D).multimesh != null:
				mm_inst += (n as MultiMeshInstance3D).multimesh.instance_count
		elif n is Light3D:
			lights[n.get_class()] = int(lights.get(n.get_class(), 0)) + 1
		elif n is CollisionShape3D:
			shapes += 1
		elif n is GPUParticles3D or n is CPUParticles3D:
			parts += 1
	print("CENSUS nodes %d: a whole-tree find_children walk %.1f ms, find_child(\"Village\") %.1f ms (%s)" % [all.size(), t_walk / 1000.0, t_find / 1000.0, "found" if v != null else "NOT found"])
	print("CENSUS processing %d, physics-processing %d, scripts that tick %d | MultiMeshes %d (%d instances) | lights %s | collision shapes %d | particles %d" % [proc, phys, scripts.size(), mm, mm_inst, str(lights), shapes, parts])
	var keys := scripts.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int((scripts[a] as Array)[0]) + int((scripts[a] as Array)[1]) > int((scripts[b] as Array)[0]) + int((scripts[b] as Array)[1]))
	for k: Variant in keys.slice(0, 25):
		print("CENSUS script %-60s process %d physics %d" % [k, (scripts[k] as Array)[0], (scripts[k] as Array)[1]])
	var c5 := main.get_node_or_null("Cave5")
	if c5 != null:                           # (F0 a: the ~32 s burst the perf_tour probe put in this unit)
		var kinds := {}
		for n: Node in [c5] + c5.find_children("*", "", true, false):
			var key := "%s %s" % [n.get_class(), (n.get_script() as Script).resource_path if n.get_script() != null else "-"]
			var e: Array = kinds.get(key, [0, 0, 0])
			e[0] = int(e[0]) + 1
			e[1] = int(e[1]) + (1 if n.is_processing() else 0)
			e[2] = int(e[2]) + (1 if n.is_physics_processing() else 0)
			kinds[key] = e
		for k: Variant in kinds:
			print("CENSUS Cave5: %-70s nodes %d processing %d physics %d" % [k, (kinds[k] as Array)[0], (kinds[k] as Array)[1], (kinds[k] as Array)[2]])
	print("CENSUS memory: heap %.0f MB, video %.0f MB (textures %.0f MB, buffers %.0f MB)" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0])
