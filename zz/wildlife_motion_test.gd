extends Node3D
## How the wildlife moves as drawn, headless, no world (bare designed ground, no colliders): each group is ticked and glided at
## the director's own rates for a minute or two of its life and its MultiMesh rows are read every frame.
##   godot --headless --path . res://zz/wildlife_motion_test.tscn
## Ends: WILDMOVE PASS / WILDMOVE FAIL n

const Birds := preload("res://core/life/wildlife/life_birds.gd")
const Beasts := preload("res://core/life/wildlife/life_beasts.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const FPS := 120.0
const AT := Vector2(54.0, 37.5)          ## open meadow east of Hearthward (a hare form's ground)

var bad := 0
var cam := Camera3D.new()
var ctx := {"cam": Vector3.ZERO, "player": Vector3.ZERO, "player_speed": 0.0, "enemies": [] as Array[Vector3], "time": 0.0,
	"dt": 0.0, "weather": {}, "quiet": true, "tide": false}


func ok(c: bool, what: String) -> void:
	print(("WILDMOVE ok   " if c else "WILDMOVE FAIL ") + what)
	if not c:
		bad += 1


func _ready() -> void:
	add_child(cam)
	cam.make_current()
	await get_tree().physics_frame           # (queries are answered at once in here)
	_beast("fox")
	_beast("hare")
	_beast("elk")
	_crows()
	print("WILDMOVE PASS" if bad == 0 else "WILDMOVE FAIL %d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _g(x: float, z: float) -> Vector3:
	return Vector3(x, RL.height_at(x, z), z)


func _stand(p: Vector3) -> void:
	ctx.player = p
	ctx.cam = p + Vector3(0, 1.7, 0)


## `secs` of a group's life at a logic interval, `each` called after every drawn frame with that frame's rows.
func _live(g: Node3D, mm: MultiMesh, secs: float, interval: float, each: Callable) -> void:
	var dt := 1.0 / FPS
	var acc := 0.0
	for f in int(secs * FPS):
		ctx.time = float(ctx.time) + dt
		acc += dt
		if acc >= interval - 0.0001:
			acc = 0.0
			g.tick(interval, ctx)
		else:
			g.glide(acc, interval)
		each.call(mm.buffer, g.position)


func _beast(kind: String) -> void:
	var g := Beasts.new()
	add_child(g)
	g.space = get_world_3d().direct_space_state
	var spots: Array[Vector3] = [_g(AT.x, AT.y)]
	g.setup(kind, spots, 11)
	var mm: MultiMesh = (g.mmis[kind] as MultiMeshInstance3D).multimesh
	var a: Dictionary = g.animals[0]
	# left alone: once it stands still nothing of it moves (the last tick's movement was drawn over and over)
	_stand(_g(AT.x + 70.0, AT.y))
	var seen := {"last": PackedFloat32Array(), "shake": 0, "still": 0, "air": 0.0}
	_live(g, mm, 60.0, 0.05, func(b: PackedFloat32Array, _o: Vector3) -> void:
		if g._still and g._bm.is_empty():
			seen.still += 1
			if seen.last == b:
				pass
			elif not (seen.last as PackedFloat32Array).is_empty():
				seen.shake += 1
			seen.last = b
		else:
			seen.last = PackedFloat32Array()
		if kind == "hare":
			seen.air = maxf(seen.air, b[7] + _o.y - RL.height_at(b[3] + _o.x, b[11] + _o.z)))
	ok(int(seen.still) > 240 and int(seen.shake) == 0, "%s: still for %.0f s of 60, moved in %d frames of it" % [kind, float(seen.still) / FPS, seen.shake])
	if kind == "hare":
		ok(float(seen.air) > 0.03, "a strolling hare hops (%.2f m clear)" % seen.air)
	# frightened: off, and down to a walk before it stops; its drawn path has no jump
	g.rest()
	_stand((a.pos as Vector3) + Vector3(0, 0, 6.0))
	cam.look_at_from_position(ctx.cam, a.pos + Vector3(0, 0.3, 0))
	var run := {"pos": Vector3.INF, "v": 0.0, "top": 0.0, "jump": 0.0, "end": -1.0, "from": a.pos, "gone": false}
	_live(g, mm, 40.0, 1.0 / 30.0, func(b: PackedFloat32Array, o: Vector3) -> void:
		var p := Vector3(b[3], 0.0, b[11]) + Vector3(o.x, 0.0, o.z)
		if run.pos != Vector3.INF:
			var v: float = (run.pos as Vector3).distance_to(p) * FPS
			run.top = maxf(run.top, v)
			run.jump = maxf(run.jump, absf(v - float(run.v)))
			if float(run.v) > 0.3 and v <= 0.01 and float(run.end) < 0.0 and int(a.state) != 3:
				run.end = run.v
			run.v = v
		run.pos = p
		run.gone = bool(run.gone) or absf(b[5]) < 0.5)
	ok(float(run.top) > (1.0 if kind == "elk" else 5.0), "%s: runs (%.1f m/s)" % [kind, run.top])
	ok(float(run.jump) < 1.6, "%s: no jerk in its run (%.2f m/s from one frame to the next)" % [kind, run.jump])
	ok(kind == "elk" or (a.pos as Vector3).distance_to(run.from) > 8.0, "%s: got away (%.0f m)" % [kind, (a.pos as Vector3).distance_to(run.from)])
	ok(not bool(run.gone), "%s: does not vanish in front of you" % kind)
	g.queue_free()


## A roost put up, wheeling and coming home again.
func _crows() -> void:
	var g := Birds.new()
	add_child(g)
	var perches: Array = []
	for k in 6:
		var q := _g(AT.x + 3.0 * cos(float(k)), AT.y + 3.0 * sin(float(k)))
		perches.append([q + Vector3(0, 4.0 if k % 2 == 0 else 0.0, 0), float(k)])
	g.setup("crow", perches, 4, 5)
	var mm: MultiMesh = g.mmi.multimesh
	_stand(_g(AT.x + 5.0, AT.y))
	cam.look_at_from_position(ctx.cam, g.center + Vector3(0, 4, 0))
	var s := {"pos": {}, "jump": 0.0, "under": 0.0, "wheel": 0, "v": {}}
	var each := func(b: PackedFloat32Array, o: Vector3) -> void:
		var all := true
		for i in 4:
			var p := Vector3(b[i * 16 + 3], b[i * 16 + 7], b[i * 16 + 11]) + o
			var v: Vector3 = (p - (s.pos.get(i, p) as Vector3)) * FPS
			var bird: Dictionary = g.birds[i]
			var aloft: bool = int(bird.state) in [Birds.CIRCLE, Birds.RETURN]
			if s.v.has(i) and aloft:             # (taking off and touching down are kicks of their own)
				s.jump = maxf(s.jump, (v - (s.v[i] as Vector3)).length())
			if aloft:
				s.v[i] = v
			else:
				s.v.erase(i)
			s.pos[i] = p
			all = all and int(bird.state) == Birds.CIRCLE
			var perch: Vector3 = perches[i][0]
			if int(bird.state) == Birds.RETURN and Vector2(p.x - perch.x, p.z - perch.z).length() < 1.5:
				s.under = maxf(s.under, perch.y - p.y)
		s.wheel += int(all)
	_live(g, mm, 6.0, 1.0 / 7.5, each)
	_stand(_g(AT.x + 45.0, AT.y))
	_live(g, mm, 90.0, 1.0 / 7.5, each)
	ok(int(s.wheel) > 600, "the roost wheels together (%.0f s)" % (float(s.wheel) / FPS))
	ok(float(s.jump) < 6.0, "no bird aloft jumps at a tick (%.1f m/s from one frame to the next)" % s.jump)
	ok(float(s.under) < 0.05, "they land from above their perch (%.2f m under it at worst)" % s.under)
	ok(g.perched_count() == 4, "and all sit again (%d)" % g.perched_count())
	g.queue_free()
