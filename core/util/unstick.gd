extends RefCounted
## The engine can freeze for good with the physics on its own thread (project setting physics/3d/run_on_separate_thread), and this lets it go.
##
## What happens (Godot 4.7.2, PhysicsServer3DWrapMT and CommandQueueMT; a real freeze in combat_r31_test, 24 Dec, and one every half minute
## under zz/unstick_test's load): inside the physics window the main thread runs the physics server's commands itself and the server's
## thread leaves them alone. A worker job on that thread that makes or sizes a shape runs them too. When both do so at one moment the
## main thread asks the other to finish and waits, and if the other had just finished nobody is left to answer: the main thread waits
## for ever, the picture stands, the only way out is to kill the game.
##
## The way out: a job on the server's own thread that calls the physics server runs what is queued, the main thread's question among it.
## A thread of our own counts the main loop's beats; when none has come for STILL_MS it gives every pool thread such a job (one of them
## is the server's). A long load step looks the same to it and the jobs do nothing then: a shape made and freed.
## Settings starts it with the game and stops it at the quit. Load by path (no class_name).

const POLL_MS := 100
const STILL_MS := 400                  ## ms without a beat that call for the jobs; ten times as long after TRIES of them
const TRIES := 4
const HOLD_MS := 15                    ## ms each job sleeps first, so no thread takes them all

static var freed := 0                  ## times the main thread moved again right after the jobs (zz/unstick_test, a report)
static var _thread: Thread
static var _beat := 0
static var _stop := false


static func start(tree: SceneTree) -> void:
	if _thread != null or not Phys.threaded():
		return
	_stop = false
	tree.process_frame.connect(_on_beat)
	tree.physics_frame.connect(_on_beat)
	_thread = Thread.new()
	_thread.start(_watch, Thread.PRIORITY_LOW)


static func stop() -> void:
	if _thread == null:
		return
	_stop = true
	_thread.wait_to_finish()
	_thread = null


static func _on_beat() -> void:
	_beat += 1


static func _watch() -> void:
	var last := -1
	var still := 0
	var tries := 0
	while not _stop:
		OS.delay_msec(POLL_MS)
		if _beat != last:
			last = _beat
			still = 0
			tries = 0
			continue
		still += POLL_MS
		if still < (STILL_MS if tries < TRIES else STILL_MS * 10):
			continue
		still = 0
		tries += 1
		var id := WorkerThreadPool.add_group_task(_job, OS.get_processor_count() * 2, -1, true, "unstick")
		WorkerThreadPool.wait_for_group_task_completion(id)
		OS.delay_msec(POLL_MS)
		if _beat != last and tries == 1:
			freed += 1
			print("UNSTICK the main thread stood still for %d ms and moves again" % (STILL_MS + POLL_MS))


static func _job(_i: int) -> void:
	OS.delay_msec(HOLD_MS)
	PhysicsServer3D.free_rid(PhysicsServer3D.sphere_shape_create())
