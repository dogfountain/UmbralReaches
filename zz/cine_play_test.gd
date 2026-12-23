extends Node
## The cutscene player (core/cine/cine.gd) on a bare stage: a floor, a wall or two and a stand-in wanderer (the player's node paths, his
## `input_locked`). Checks what a player feels at the ends of a scene:
##   - under the opening his body is turned to what the scene shows him looking at;
##   - the keys come back as the lens gets home, about when the bars have shut, and sooner when he is already moving; the picture never jumps
##     as the view passes to the follow camera;
##   - neither the glide in nor the glide home passes through a wall, and a cut into a shot whose place is walled off is drawn in from its first frame;
##   - a skip gives the music back its level with the keys.
##   HOME=<scratch> godot --headless --path . res://zz/cine_play_test.tscn
const MixDirector := preload("res://core/audio/mix_director.gd")
const Y := 200.0                       ## the stage stands over the Realm's own ground (the lens keeps off it)

class Wanderer extends CharacterBody3D:
	var input_locked := false

var bad := 0
var world: Node3D
var player: Wanderer
var visual: Node3D
var pcam: Camera3D
var mix: Node


func _ready() -> void:
	_stage()
	await _ticks(3)
	await _home(false)
	await _home(true)
	await _walled()
	await _walled_cut()
	await _skip()
	print("CINEPLAY done bad=%d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _ok(c: bool, what: String) -> void:
	print(("ok   " if c else "FAIL ") + what)
	if not c:
		bad += 1


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	world.add_child(b)
	b.global_position = at + Vector3.UP * Y
	return b


func _stage() -> void:
	world = Node3D.new()
	add_child(world)
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	player = Wanderer.new()
	player.collision_layer = Layers.PLAYER
	player.add_to_group(Groups.PLAYER)
	world.add_child(player)
	player.global_position = Vector3(0, Y, 0)
	var at: Node3D = player
	for n: String in ["CameraRig", "Pitch", "SpringArm"]:
		var c := Node3D.new()
		c.name = n
		at.add_child(c)
		at = c
	visual = Node3D.new()
	visual.name = "Visual"
	player.add_child(visual)
	pcam = Camera3D.new()
	pcam.name = "Camera"
	pcam.fov = 54.0
	at.add_child(pcam)
	(player.get_node("CameraRig") as Node3D).position = Vector3(0, 1.55, 0)
	pcam.position = Vector3(0.95, 0.66, 3.64)
	pcam.current = true
	mix = MixDirector.new()
	add_child(mix)


## Two short shots of the wanderer from the far side, so the way home goes round him; `mark` is what he looks at.
func _scene(extra := {}) -> CineScene:
	var P := CineLib.P
	var t := {"id": "test", "give_back": 1.0, "anchors": {"mark": {"point": Vector3(12.0, Y, -3.0)}},
		"shots": [CineLib.shot(1.6, P.call("player", Vector3(-1.2, 1.6, 2.4), "mark"), P.call("player", Vector3(0.0, 1.4, 0.0)), 45.0)]}
	t.merge(extra, true)
	return CineScene.from_table(t)


func _home(moving: bool) -> void:
	visual.rotation.y = 0.0
	var c := Cine.play_scene(self, _scene())
	_ok(c != null and player.input_locked, "a scene plays and holds the keys")
	if c == null:
		return
	await get_tree().create_timer(1.3).timeout
	var to := Vector3(12.0, 0.0, -3.0)
	_ok(absf(angle_difference(visual.rotation.y, atan2(-to.x, -to.z))) < 0.08, "his body is turned to what the scene shows him looking at (yaw %.2f)" % visual.rotation.y)
	if moving:
		Input.action_press("move_forward")
	var free_t := -1.0
	var bars := 1.0
	var was := Vector3.INF
	var jump := 0.0
	var t := 0.0
	var last := 0.0
	while is_instance_valid(c) and not c.is_queued_for_deletion() and t < 8.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		if moving and not player.input_locked:
			player.position.z -= 5.0 * dt                   # he runs off the moment he can: the lens must come with him
		var eye := get_viewport().get_camera_3d().global_position
		if was != Vector3.INF:
			jump = maxf(jump, was.distance_to(eye) - (Cine.MAX_SPEED + 6.0) * maxf(dt, last))      # (the picture read here was moved by the frame before)
		was = eye
		last = dt
		if is_instance_valid(c) and free_t < 0.0 and not player.input_locked:
			free_t = c._t - c._end_t
			bars = c._stage_k
	if moving:
		Input.action_release("move_forward")
		player.position = Vector3(0, Y, 0)
	_ok(free_t > 0.3 and free_t < (1.7 if moving else 2.1), "%s: the keys are back %.2f s after the last shot" % ["on the move" if moving else "standing", free_t])
	_ok(moving or bars < 0.12, "and not before nor long after the bars have shut (%.2f of them left)" % bars)
	_ok(pcam.current and jump < 0.05, "the view passes to the follow camera without a jump (%.3f m)" % jump)
	await _ticks(2)


## A pillar's width of wall beside him, where the arc home would swing: the lens never stands in it.
func _walled() -> void:
	var w := _box(Vector3(2.0, 1.5, 0.0), Vector3(0.4, 3.0, 3.0))
	var in_wall := AABB(Vector3(1.8, Y, -1.5), Vector3(0.4, 3.0, 3.0))
	await _ticks(2)
	var c := Cine.play_scene(self, _scene())
	var hits: Array[float] = []
	var t := 0.0
	while is_instance_valid(c) and not c.is_queued_for_deletion() and t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if in_wall.has_point(get_viewport().get_camera_3d().global_position):
			hits.append(t)
	_ok(hits.is_empty(), "the lens swings past the wall beside him, there and home, never through it (%d frames in it%s)" % [hits.size(), "" if hits.is_empty() else ", %.2f to %.2f s" % [hits[0], hits.back()]])
	w.queue_free()
	await _ticks(2)


## A cut to a place behind a wall: the first picture after it is already on the near side.
func _walled_cut() -> void:
	var w := _box(Vector3(0.0, 1.5, 4.0), Vector3(8.0, 3.0, 0.4))
	await _ticks(2)
	var P := CineLib.P
	var c := Cine.play_scene(self, _scene({"shots": [
		CineLib.shot(1.0, P.call("player", Vector3(-1.2, 1.6, 2.4), "mark"), P.call("player", Vector3(0.0, 1.4, 0.0)), 45.0),
		CineLib.shot(1.0, P.call("player", Vector3(0.0, 1.6, 7.0)), P.call("player", Vector3(0.0, 1.4, 0.0)), 45.0, {"cut": true})]}))
	var z := INF
	var t := 0.0
	while is_instance_valid(c) and t < 8.0 and z == INF:
		await get_tree().process_frame
		t += get_process_delta_time()
		if is_instance_valid(c) and c._si == 1 and not c._cut_pending:
			z = get_viewport().get_camera_3d().global_position.z
	_ok(z > 1.0 and z < 3.8, "the first frame of a walled-off cut is on this side of the wall (%.2f m of 7)" % z)
	if is_instance_valid(c):
		c.skip()
		await get_tree().create_timer(1.0).timeout
	w.queue_free()
	await _ticks(2)


func _skip() -> void:
	(mix._reqs["Music"] as Array).clear()
	var c := Cine.play_scene(self, _scene({"cues": [{"t": 0.0, "do": "stinger", "music": -9.0, "hold": 30.0}]}))
	await get_tree().create_timer(0.4).timeout
	_ok(float(mix._cur["Music"]) < -6.0, "the music steps back for a scene (%.1f dB)" % float(mix._cur["Music"]))
	c.skip()
	await get_tree().create_timer(0.6).timeout
	_ok(not player.input_locked, "a skip gives the keys back")
	await get_tree().create_timer(2.6).timeout
	_ok(float(mix._cur["Music"]) > -1.5, "and the music its level (%.1f dB)" % float(mix._cur["Music"]))
