extends Node
## The ember-post's E, end to end (1 Dec, Luke: "the lamp post doesn't work anymore"): the real wanderer stands ~1 m from a lit
## fire's EmberPost on each side of it (and with the camera turned away), the sensor and the sight ray pick the post as the
## thing to use, a real [interact] press goes through Player._unhandled_input, and the Ember Road menu opens with its rows.
## Run: tools/run_tests.sh ember_post
const FireRoad := preload("res://core/world/fire_road.gd")

var p: Player
var main: Node
var t := 0
var step := 0
var wait := 0
var fails := 0
var fire: Brazier
var post: Node3D
var spots: Array = []                    ## [where, yaw offset] still to try


func _ready() -> void:
	Travel._busy = true
	process_mode = Node.PROCESS_MODE_ALWAYS     # the open road pauses the night
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func check(name: String, ok: bool) -> void:
	print("EMBERPOST ", "PASS " if ok else "FAIL ", name)
	if not ok:
		fails += 1


func _press(down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = &"interact"
	ev.pressed = down
	Input.parse_input_event(ev)


func _physics_process(_d: float) -> void:
	t += 1
	if t > 60 * 240:                             # (under the runner's 300 s, so this names the step)
		print("EMBERPOST FAIL timeout at step ", step)
		get_tree().quit(1)
		return
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if wait > 0:
		wait -= 1
		return
	match step:
		0:
			if not main.has_meta("realm_done"):
				return
			p.set_physics_process(true)
			for b in FireRoad.fires(get_tree(), p.global_position):
				if b.get_node_or_null("EmberPost") != null and (String(b.name) == "MereFire" or fire == null):   # (a MereFire with no post never wins)
					fire = b
			check("a fire with an ember-post (%s)" % (fire.name if fire else "none"), fire != null and fire.has_node("EmberPost"))
			if fire == null or not fire.has_node("EmberPost"):
				_end()
				return
			for b in FireRoad.fires(get_tree(), fire.global_position):
				b.kindle_quiet()                 # a lit road both ends
			post = fire.get_node("EmberPost")
			var away := post.global_position - fire.global_position
			away.y = 0.0
			away = away.normalized()
			var side := away.cross(Vector3.UP)
			for d: Vector3 in [away, side, -side, -away]:
				spots.append([d, 0.0])
			spots.append([away, PI])                 # the camera turned the other way
			step = 1
		1:
			if spots.is_empty():
				_end()
				return
			var s: Array = spots[0]
			var d: Vector3 = s[0]
			var at := post.global_position + d * 1.0 + Vector3.UP * 0.4
			p.teleport(at)
			p.velocity = Vector3.ZERO
			p._yaw = atan2(d.x, d.z) + float(s[1])   # facing the post, or the camera spun round
			step = 2
			wait = 30
		2:
			var s: Array = spots[0]
			var label := "from %s yaw+%.1f, %.2f m" % [s[0], s[1], p.global_position.distance_to(post.global_position)]
			var tgt: Node = p._interact_target
			check("the post is the target %s (got %s, near %s)" % [label, tgt.name if tgt else "nothing", p.interaction._interact_near.map(func(i: Node) -> String: return String(i.name))], tgt == post)
			_press(true)
			step = 3
			wait = 3
		3:
			_press(false)                          # (the post has a held action too, the camp: a tap is taken as the key comes up)
			step = 4
			wait = 4
		4:
			var m := get_tree().current_scene.get_node_or_null("FireRoad") if get_tree().current_scene else null
			if m == null:
				m = get_tree().root.find_child("FireRoad", true, false)
			var s: Array = spots[0]
			var open := m != null and bool(m.call("is_open"))
			check("E opens the Ember Road from %s yaw+%.1f" % [s[0], s[1]], open)
			if open:
				var rows: Array = (m.get("_list") as Node).get_children()
				check("the road lists other fires (%d rows, warn '%s')" % [rows.size(), (m.get("_warn") as Label).text], rows.size() >= 1)
				m.call("close")
			spots.pop_front()
			step = 1
			wait = 15


func _end() -> void:
	print("EMBERPOST DONE fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)
