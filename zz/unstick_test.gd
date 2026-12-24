extends Node3D
## The engine's threaded physics can freeze the main thread for good (core/util/unstick.gd says how): threads size shapes while the
## main thread does, first thing in the physics window. Without the watch it stands still for good within seconds. World-free.
##   godot --headless --path . res://zz/unstick_test.tscn
const Unstick := preload("res://core/util/unstick.gd")
const FOR_MS := 30000
const MOST_MS := 3500

var shapes: Array[BoxShape3D] = []
var burners: Array[Thread] = []
var stop := false
var t0 := 0
var last := 0
var worst := 0
var beats := 0


func _ready() -> void:
	for i in 40:
		shapes.append(BoxShape3D.new())
	for i in 3:
		var t := Thread.new()
		t.start(_burn)
		burners.append(t)
	t0 = Time.get_ticks_msec()
	last = t0
	Engine.physics_ticks_per_second = 480


func _physics_process(_d: float) -> void:
	for k in 4:
		for s in shapes:
			s.size = Vector3.ONE * (0.2 + 0.001 * (k + beats % 7))


func _process(_d: float) -> void:
	beats += 1
	var now := Time.get_ticks_msec()
	worst = maxi(worst, now - last)
	last = now
	if now - t0 < FOR_MS:
		return
	set_process(false)
	set_physics_process(false)
	stop = true
	for t in burners:
		t.wait_to_finish()
	print("UNSTICK %d frames, the longest stand %d ms, let go %d times" % [beats, worst, Unstick.freed])
	var ok := worst < MOST_MS and beats > 200
	print("unstick_test: ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## Threads of our own (never the pool's: one of those is the physics server's) that size shapes, so its queue is never quite empty.
func _burn() -> void:
	var s := BoxShape3D.new()
	var x := 0.0
	while not stop:
		for k in 20:
			s.size = Vector3.ONE * (0.1 + 0.01 * k)
		for k in 400:
			x += sqrt(float(k))
