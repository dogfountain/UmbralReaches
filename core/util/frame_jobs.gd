extends Node
## The main thread's per-frame maths on every core (Luke, 22 Nov: "All gpu and cpu cores should be used").
## A system with a pure-data step this frame (blending bones, interpolating rows of an instance buffer) adds it as two
## callables: `calc` (maths on its own arrays: no node, no server, no shared state) and `put` (writes the results into
## the scene: bones, buffers, transforms). Late in the frame (priority PRIORITY, after the people, the beasts and the
## player have run) every calc of the frame runs as one WorkerThreadPool group task, joined here, then every put runs in
## the order the jobs came, on the main thread, before the frame is drawn. A frame with few jobs runs them here (a group
## task's wake-up costs more than a couple of small ones). Each calc touches only its owner's arrays, so the results are
## the same on any number of threads.
##
## One per night, under the current scene, made on first use (`of`): until it has run once, `of` answers null and the
## caller does its step inline as before (so a bare test scene, or the frame it is made in, is unchanged).
## Load by path (no class_name): const FrameJobs := preload("res://core/util/frame_jobs.gd")

const PRIORITY := 900                   ## after everything at the default priority; before the motion blur (1000)
const MIN_PAR := 8                      ## a frame's jobs weigh less than this (~30 us of maths): they run on the main thread
const META := &"frame_jobs"

var live := false                       ## has run a frame (the callers queue from then on)
var jobs_run := 0                       ## jobs run, all frames (tests, the report)
var par_frames := 0                     ## frames whose jobs went to the pool
var _calc: Array[Callable] = []
var _put: Array[Callable] = []
var _weight := 0


## The night's FrameJobs, or null while there is none running yet (the caller does its step inline then).
static func of(n: Node) -> Node:
	if not n.is_inside_tree():
		return null
	var sc := n.get_tree().current_scene
	if sc == null:
		return null
	var fj: Variant = sc.get_meta(META, null)
	if fj == null or not is_instance_valid(fj):
		var made: Node = (load("res://core/util/frame_jobs.gd") as GDScript).new()
		sc.set_meta(META, made)
		sc.add_child.call_deferred(made)
		return null
	return fj if bool((fj as Node).get("live")) else null


func _ready() -> void:
	name = "FrameJobs"
	process_mode = Node.PROCESS_MODE_ALWAYS          # a job queued under a pause is still written the same frame
	process_priority = PRIORITY


func _exit_tree() -> void:
	var sc := get_parent()
	if sc != null and sc.get_meta(META, null) == self:
		sc.remove_meta(META)


## Queue a step for this frame: `calc` on the pool, then `put` here. Both are called with no arguments. `weight`: its
## maths in ~4 us units (a rig's easing 1, a person's whole pose 10): a group task's wake-up and join cost more than a
## light frame's jobs, so those run here.
func add(calc: Callable, put: Callable, weight := 1) -> void:
	_calc.append(calc)
	_put.append(put)
	_weight += weight


func _process(_d: float) -> void:
	live = true
	var n := _calc.size()
	if n == 0:
		return
	var w := _weight
	_weight = 0
	if w >= MIN_PAR:
		var task := WorkerThreadPool.add_group_task(_run, n, -1, true, "frame jobs")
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


func _run(i: int) -> void:
	var c := _calc[i]
	if c.is_valid():
		c.call()
