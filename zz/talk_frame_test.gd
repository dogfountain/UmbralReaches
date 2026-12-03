extends Node
## The conversation camera (core/cine/talk_frame.gd, 30 Nov: audit CAM-1/2/6/7/8) on a bare stage: a floor, a stand-in wanderer
## (the player's node paths: CameraRig/Pitch/SpringArm/Camera, Visual) and an NPC with `cine_eye`. Checks, by projecting the two
## faces through the frame's own lens:
##   - nothing is shot before the first wall answers are in (the follow camera holds), then the opening is a cut to the side
##     two-shot (W22): the lens off the line (60-105 deg from it), both faces in frame and in the upper half (clear of the box),
##     the speaker nearer the middle;
##   - the fallback A (forced): the wanderer screen-left, the NPC's eyes on the right third and above the middle;
##   - B: the same sides (the line is not crossed), the wanderer on the left third;
##   - a wall at the wanderer's right shoulder: the lens stands on the open side (or the follow camera stays), never in the wall;
##   - the hand-back from A ends on the follow camera, with no scene blocked while it runs (TalkFrame.framing false).
##   HOME=<scratch> godot --headless --path . res://zz/talk_frame_test.tscn
var bad := 0
var world: Node3D
var player: CharacterBody3D
var pcam: Camera3D
var visual: Node3D


func _ready() -> void:
	_stage()
	await _frames(3)
	await _open_ground()
	await _wall_right()
	print("TALKFRAME done bad=%d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _ok(c: bool, what: String) -> void:
	print(("ok   " if c else "FAIL ") + what)
	if not c:
		bad += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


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
	b.global_position = at
	return b


func _stage() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	player = CharacterBody3D.new()
	player.name = "Wanderer"
	player.collision_layer = Layers.PLAYER
	world.add_child(player)
	visual = Node3D.new()
	visual.name = "Visual"
	player.add_child(visual)
	var rig := Node3D.new()
	rig.name = "CameraRig"
	player.add_child(rig)
	var pitch := Node3D.new()
	pitch.name = "Pitch"
	rig.add_child(pitch)
	var arm := Node3D.new()
	arm.name = "SpringArm"
	pitch.add_child(arm)
	pcam = Camera3D.new()
	pcam.name = "Camera"
	pcam.fov = 54.0
	arm.add_child(pcam)
	rig.position = Vector3(0, 1.55, 0)
	pcam.position = Vector3(0.95, 0.66, 3.64)
	pcam.current = true


func _npc(at: Vector3, eye: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Npc"
	n.set_meta(&"cine_eye", eye)
	world.add_child(n)
	n.global_position = at
	return n


## Screen x, y (0..1) of a world point through the frame's lens.
func _scr(f: TalkFrame, p: Vector3) -> Vector2:
	var cam: Camera3D = f._cam
	var sz := cam.get_viewport().get_visible_rect().size
	var s := cam.unproject_position(p)
	return Vector2(s.x / sz.x, s.y / sz.y)


func _open_ground() -> void:
	player.global_position = Vector3.ZERO
	visual.rotation.y = PI * 0.5                    # he was looking away (west) when he spoke: he must be turned to her
	var npc := _npc(Vector3(0, 0, -1.6), 1.5)
	var f := TalkFrame.begin(self, player, npc, null)
	_ok(f != null, "a frame begins on open ground")
	if f == null:
		return
	_ok(not f._lensed and pcam.current, "nothing is shot before the first wall answers (the follow camera holds)")
	await _ticks(3)
	await _frames(2)
	_ok(f._lensed and f._cam.current and f._mode == TalkFrame.SIDE, "then a cut to the two-shot (mode %d, side %.0f)" % [f._mode, f._side])
	_ok(absf(angle_difference(visual.rotation.y, 0.0)) < 0.05, "the wanderer was turned to face her under the cut (yaw %.2f)" % visual.rotation.y)
	var fwd := -f._cam.global_basis.z
	var ang := rad_to_deg(Vector2(fwd.x, fwd.z).angle_to(Vector2(0, -1)))
	var ws := _scr(f, player.global_position + Vector3.UP * TalkFrame.WANDERER_EYE)
	var ns := _scr(f, npc.global_position + Vector3.UP * 1.5)
	print("  S: wanderer %s  npc %s  lens %.0f deg off the line" % [ws, ns, ang])
	_ok(absf(ang) > 60.0 and absf(ang) < 105.0, "S: the lens side-on to the line (%.0f deg)" % ang)
	_ok(ws.x > 0.05 and ws.x < 0.95 and ns.x > 0.05 and ns.x < 0.95, "S: both faces in frame")
	_ok(ws.y > 0.12 and ws.y < 0.42 and ns.y > 0.12 and ns.y < 0.42, "S: both faces in the upper half (y %.2f, %.2f)" % [ws.y, ns.y])
	_ok(absf(ns.x - 0.5) < absf(ws.x - 0.5), "S: the speaker nearer the middle")
	# walls where both two-shots would stand: the fallback, the over-the-shoulder A (the wanted shot stays the two-shot)
	var wl := _box(Vector3(-2.4, 1.5, -0.8), Vector3(0.1, 3.0, 5.0))
	var wr := _box(Vector3(2.4, 1.5, -0.8), Vector3(0.1, 3.0, 5.0))
	f._shot_t = TalkFrame.HOLD             # (past the hold a working shot keeps before a cut)
	await get_tree().create_timer(0.5).timeout
	_ok(f._mode == TalkFrame.A, "no room for the two-shot either side: the fallback A (mode %d)" % f._mode)
	_ok(is_equal_approx(f._cam.fov, TalkFrame.FOV) or absf(f._cam.fov - TalkFrame.FOV) < 0.5, "a fixed 30 degree lens (%.1f)" % f._cam.fov)
	var w := _scr(f, player.global_position + Vector3.UP * TalkFrame.WANDERER_EYE)
	var n := _scr(f, npc.global_position + Vector3.UP * 1.5)
	print("  A: wanderer %s  npc %s" % [w, n])
	_ok(w.x < 0.5 and n.x > 0.5, "A: the wanderer left, the NPC right")
	_ok(n.x > 0.58 and n.x < 0.76, "A: her eyes on the right third (x %.2f)" % n.x)
	_ok(n.y > 0.2 and n.y < 0.45, "A: her eyes above the middle, clear of the box (y %.2f)" % n.y)
	_ok(Cine.playing() and TalkFrame.framing(), "a framed conversation counts as playing (no scene starts over it)")
	f._shot_t = TalkFrame.HOLD
	f._want = TalkFrame.B
	await _frames(2)
	_ok(f._mode == TalkFrame.B, "the reverse is B")
	var w2 := _scr(f, player.global_position + Vector3.UP * TalkFrame.WANDERER_EYE)
	var n2 := _scr(f, npc.global_position + Vector3.UP * 1.5)
	print("  B: wanderer %s  npc %s" % [w2, n2])
	_ok(w2.x < 0.5 and n2.x > 0.5, "B: the same sides as A (the line is not crossed)")
	_ok(w2.x > 0.24 and w2.x < 0.42, "B: the wanderer on the left third (x %.2f)" % w2.x)
	wl.queue_free()
	wr.queue_free()
	f._shot_t = TalkFrame.HOLD
	f.line(0)
	await get_tree().create_timer(TalkFrame.HOLD + 0.5).timeout   # (a shot cut to as the walls went is held HOLD first)
	await _frames(2)
	_ok(f._mode == TalkFrame.SIDE, "back to the two-shot on her next line (mode %d ok %s crowd %s want %d)" % [f._mode, f._ok, f._crowd, f._want])
	f.end()
	_ok(not TalkFrame.framing() and TalkFrame.busy(), "handing back: busy, but no longer blocking a scene")
	var t := 0.0
	while is_instance_valid(f) and t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_ok(not is_instance_valid(f) and pcam.current, "the hand-back ends on the follow camera (%.2f s)" % t)
	npc.queue_free()
	await _frames(1)


func _wall_right() -> void:
	player.global_position = Vector3(10, 0, 0)
	visual.rotation.y = 0.0
	var npc := _npc(Vector3(10, 0, -1.6), 1.5)
	# a wall along the wanderer's right side and behind him (the +r side of the line): A and B on that side have no room
	var wall := _box(Vector3(10.45, 1.5, 0.5), Vector3(0.1, 3.0, 6.0))
	await _ticks(2)
	var f := TalkFrame.begin(self, player, npc, null)
	if f == null:
		_ok(false, "a frame begins by the wall")
		return
	await _ticks(3)
	await _frames(2)
	if f._lensed:
		var lens := f._cam.global_position
		_ok(lens.x < 10.4, "by the wall: the lens stands on the open side (x %.2f, side %.0f, mode %d)" % [lens.x, f._side, f._mode])
	else:
		_ok(pcam.current, "by the wall: no room, the follow camera stays")
	f.end()
	await _frames(30)
	wall.queue_free()
	npc.queue_free()
	await _frames(1)
