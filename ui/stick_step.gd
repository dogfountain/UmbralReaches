extends Node
## A menu's cursor on the left stick, as the d-pad moves it: one step when the stick is pushed past the edge, then again
## after a pause and at a steady rate while it is held. (14 Dec, the UI audit: the shop, the Kindling, the satchel and the
## loot window read every stick motion event as a press (`is_action_pressed("move_back")` on a motion event), so one push
## stepped two or three rows and raced the keyboard; the Tasks page ignored the stick.)
##
## The menu adds one as a child, connects `step`, and drops the left stick's motion events in its own _input (they are
## this node's to read: `swallows(event)`). The node polls the stick itself, so a stick held still keeps stepping.
## Load by path (no class_name).

signal step(d: Vector2i)                 ## (0, 1) down, (0, -1) up, (1, 0) right, (-1, 0) left

const ON := 0.6                          ## pushed past this: a step
const OFF := 0.35                        ## back under this: let go (the gap keeps a stick at the edge from chattering)
const DELAY_MS := 380                    ## held: the first repeat after this
const REPEAT_MS := 110                   ## ... then one each this often

var _held := Vector2i.ZERO
var _next_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # the menus pause the world


## One under `host` (a menu), each step sent to the host's own _input as the press it already answers (as_event). The
## host drops the left stick's motion events itself (`swallows`).
static func attach(host: Node) -> Node:
	var s := (load("res://ui/stick_step.gd") as GDScript).new() as Node
	s.name = "StickStep"
	host.add_child(s)
	s.connect(&"step", func(d: Vector2i) -> void: host.call(&"_input", as_event(d)))
	return s


## A step as the press a menu already answers (ui_down and the rest), for a menu that reads its cursor in _input:
## `step.connect(func(d: Vector2i) -> void: _input(StickStep.as_event(d)))`.
static func as_event(d: Vector2i) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = &"ui_down" if d.y > 0 else (&"ui_up" if d.y < 0 else (&"ui_right" if d.x > 0 else &"ui_left"))
	e.pressed = true
	return e


## A left-stick motion event: the menu ignores it (the step comes from here).
static func swallows(event: InputEvent) -> bool:
	if not (event is InputEventJoypadMotion):
		return false
	var a := (event as InputEventJoypadMotion).axis
	return a == JOY_AXIS_LEFT_X or a == JOY_AXIS_LEFT_Y


## An axis as the connected pad pushing it hardest reads it (pads are numbered as they connect: the one in hand need not be 0).
static func axis(a: JoyAxis) -> float:
	var v := 0.0
	for dev: int in Input.get_connected_joypads():
		var x := Input.get_joy_axis(dev, a)
		if absf(x) > absf(v):
			v = x
	return v


func _process(_dt: float) -> void:
	var v := Vector2.ZERO
	for dev: int in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if s.length_squared() > v.length_squared():
			v = s
	var d := _dir(v)
	var now := Time.get_ticks_msec()
	if d == Vector2i.ZERO:
		_held = Vector2i.ZERO
		return
	if d != _held:
		_held = d
		_next_ms = now + DELAY_MS
		step.emit(d)
	elif now >= _next_ms:
		_next_ms = now + REPEAT_MS
		step.emit(d)


## The way the stick points (its larger axis), with the hysteresis: still held past OFF, a new push past ON.
func _dir(v: Vector2) -> Vector2i:
	var big := maxf(absf(v.x), absf(v.y))
	if big < (OFF if _held != Vector2i.ZERO else ON):
		return Vector2i.ZERO
	if absf(v.y) >= absf(v.x):
		return Vector2i(0, 1 if v.y > 0.0 else -1)
	return Vector2i(1 if v.x > 0.0 else -1, 0)
