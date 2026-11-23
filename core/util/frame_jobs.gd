extends Node
## The main thread's per-frame maths on every core (Luke, 22 Nov: "All gpu and cpu cores should be used").
## A system with a pure-data step this frame (blending bones, interpolating rows of an instance buffer) adds it as two
## callables: `calc` (maths on its own arrays: no node, no server, no shared state) and `put` (writes the results into
## the scene: bones, buffers, transforms). Late in the frame (priority PRIORITY, after the people, the beasts and the
## player have run) the frame's calcs run as one WorkerThreadPool group task while this thread runs the heaviest of them,
## joined here, then every put runs in the order the jobs came, on the main thread, before the frame is drawn. A frame
## whose jobs weigh little runs them here (a group task's wake-up and join cost more than a few small ones). Each calc
## touches only its owner's arrays, so the results are the same on any number of threads.
##
## One per night, under the current scene, made on first use (`of`): until it has run once, `of` answers null and the
## caller does its step inline as before (so a bare test scene, or the frame it is made in, is unchanged). `add` answers
## false when it did not run the frame before (switched off: the perf tour's --blame does that), and the caller does its
## step inline then too. `-- --jobs-stats` prints what it ran every 10 s (JOBS lines); `-- --no-frame-jobs`: none (A/B).
## Load by path (no class_name): const FrameJobs := preload("res://core/util/frame_jobs.gd")

const PRIORITY := 900                   ## after everything at the default priority; before the motion blur (1000)
const MIN_PAR := 4                      ## the pool only when the work besides the heaviest job weighs this much (~20 us)
const META := &"frame_jobs"

var live := false                       ## has run a frame (the callers queue from then on)
var jobs_run := 0                       ## jobs run, all frames (tests, the report)
var par_frames := 0                     ## frames whose jobs went to the pool
var _calc: Array[Callable] = []
var _put: Array[Callable] = []
var _weight := 0
var _wmax := 0                          ## the heaviest single job this frame
var _imax := 0                          ## ...and its index: the main thread runs it while the pool runs the others
var _ran := -1                          ## the last frame it ran
var _stats := false
var _st := {"t": 0.0, "frames": 0, "busy": 0, "par": 0, "jobs": 0, "w": 0, "us": 0}
static var _off := -1                   ## --no-frame-jobs, read once (an immutable cache)
var _threads := maxi(1, int(OS.get_processor_count() * 2.0 / 3.0) - 1)     ## 7 of 12 here


## The night's FrameJobs, or null while there is none running yet (the caller does its step inline then).
static func of(n: Node) -> Node:
	if not n.is_inside_tree():
		return null
	var sc := n.get_tree().current_scene
	if sc == null:
		return null
	var fj: Variant = sc.get_meta(META) if sc.has_meta(META) else null      # (get_meta with a null default errors when absent)
	if fj == null or not is_instance_valid(fj):
		if _off < 0:
			_off = 1 if "--no-frame-jobs" in OS.get_cmdline_user_args() else 0
		if _off == 1:
			return null                              # A/B: every step inline, as before
		var made: Node = (load("res://core/util/frame_jobs.gd") as GDScript).new()
		sc.set_meta(META, made)
		sc.add_child.call_deferred(made)
		return null
	return fj if bool((fj as Node).get("live")) else null


func _ready() -> void:
	name = "FrameJobs"
	process_mode = Node.PROCESS_MODE_ALWAYS          # a job queued under a pause is still written the same frame
	process_priority = PRIORITY
	_stats = "--jobs-stats" in OS.get_cmdline_user_args()


func _exit_tree() -> void:
	var sc := get_parent()
	if sc != null and sc.has_meta(META) and sc.get_meta(META) == self:
		sc.remove_meta(META)


## Queue a step for this frame: `calc` on the pool, then `put` here. Both are called with no arguments. `weight`: its
## maths in ~5 us units (a rig's easing 1, a person's whole pose 10). On the pool the main thread waits for the slowest
## job and pays the wake-up and the join (~30 us), so a frame goes there only when the work besides its heaviest job
## weighs MIN_PAR (the perf tour's JOBS lines, 22 Nov: one pose and a few easings took longer on the pool than here).
## False (nothing queued: do it now) when this did not run the frame before.
func add(calc: Callable, put: Callable, weight := 1) -> bool:
	if _ran < Engine.get_process_frames() - 1:
		return false
	_calc.append(calc)
	_put.append(put)
	_weight += weight
	if weight > _wmax:
		_wmax = weight
		_imax = _calc.size() - 1
	return true


func _process(d: float) -> void:
	var f := Engine.get_process_frames()
	if _ran < f - 1:
		_calc.clear()                    # it was stopped: what was queued before the stop is stale (its callers went on inline)
		_put.clear()
		_weight = 0
		_wmax = 0
		_imax = 0
	_ran = f
	live = true
	var n := _calc.size()
	var t0 := Time.get_ticks_usec() if _stats else 0
	if n > 0:
		var w := _weight
		var par := n >= 2 and w - _wmax >= MIN_PAR
		_weight = 0
		_wmax = 0
		if par:
			# the pool takes every job but the heaviest, which this thread runs meanwhile (instead of idling in the join);
			# as many threads as those jobs, up to the performance cores beside this one (12 here: 8 performance, 4
			# efficiency; GDScript on an efficiency core runs slower than here, and every idle thread woken costs its wake-up)
			# (risk: a high-priority group still queues behind pool tasks already running on every thread, and the join
			# below waits for it on the main thread. The long synthesis / bake workers are single tasks, each holding one
			# thread and ending early on their stop flags, so a few threads stay free for this group.)
			var task := WorkerThreadPool.add_group_task(_run_rest, n - 1, mini(n - 1, _threads), true, "frame jobs")
			_run(_imax)
			WorkerThreadPool.wait_for_group_task_completion(task)
			par_frames += 1
		else:
			for i in n:
				_run(i)
		for i in n:
			var p := _put[i]
			if p.is_valid():
				p.call()
		jobs_run += n
		_calc.clear()
		_put.clear()
		_imax = 0                         # (after the join: the pool's threads read it)
		if _stats:
			_st.busy += 1
			_st.par += 1 if par else 0
			_st.jobs += n
			_st.w += w
	if _stats:
		_st.us += Time.get_ticks_usec() - t0
		_st.frames += 1
		_st.t += d
		if _st.t >= 10.0:
			print("JOBS %d frames: %d with jobs (%d on the pool), %.1f jobs and weight %.1f a frame with jobs, %.1f us a frame here" % [
				_st.frames, _st.busy, _st.par, float(_st.jobs) / maxf(_st.busy, 1.0), float(_st.w) / maxf(_st.busy, 1.0), float(_st.us) / float(_st.frames)])
			_st = {"t": 0.0, "frames": 0, "busy": 0, "par": 0, "jobs": 0, "w": 0, "us": 0}


func _run(i: int) -> void:
	var c := _calc[i]
	if c.is_valid():
		c.call()


func _run_rest(i: int) -> void:
	_run(i if i < _imax else i + 1)
