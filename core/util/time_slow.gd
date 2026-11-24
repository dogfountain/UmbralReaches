class_name TimeSlow
extends RefCounted
## The one owner of Engine.time_scale. Hitstop, a perfect dodge's slow-mo and a pack's last-foe
## slow all ask here; the slowest live request wins, each ends on its own real-time timer, and an
## ending request never restores normal speed while another is still running.

static var _reqs: Array[Dictionary] = []     ## {token, scale, until (real ms)}
static var _token := 0


## Hold the world at `scale` for `sec` real seconds (stacks with other requests).
static func request(tree: SceneTree, scale: float, sec: float) -> void:
	if tree == null:
		return
	_token += 1
	var tok := _token
	_reqs.append({"token": tok, "scale": scale, "until": Time.get_ticks_msec() + int(sec * 1000.0)})
	_apply()
	tree.create_timer(sec, true, false, true).timeout.connect(func() -> void: _end(tok))


## An eased dip, not a step (r38 combat feel): the world sinks toward `depth` and comes back along a sine
## bell over `sec` real seconds, so a hit's weight is a felt slow-down of a few frames, never a freeze that
## reads as a stutter. Stacks like any request (the slowest wins). Re-evaluated every rendered frame by a
## ticker node that sleeps when no eased request is live.
static func request_eased(tree: SceneTree, depth: float, sec: float) -> void:
	if tree == null or sec <= 0.0:
		return
	_token += 1
	var tok := _token
	var now := Time.get_ticks_msec()
	_reqs.append({"token": tok, "scale": depth, "until": now + int(sec * 1000.0), "from": now, "len": sec, "eased": true})
	_wake(tree)
	_apply()
	tree.create_timer(sec, true, false, true).timeout.connect(func() -> void: _end(tok))


static var _ticker: Node


static func _wake(tree: SceneTree) -> void:
	if is_instance_valid(_ticker):
		_ticker.set_process(true)
		return
	_ticker = Ticker.new()
	_ticker.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(_ticker)


class Ticker extends Node:
	func _process(_d: float) -> void:
		TimeSlow._apply()
		if not TimeSlow._any_eased():
			set_process(false)


static func _any_eased() -> bool:
	for r in _reqs:
		if r.has("eased"):
			return true
	return false


## True while any request is slowing the world.
static func active() -> bool:
	_prune()
	return not _reqs.is_empty()


static func _end(tok: int) -> void:
	for i in range(_reqs.size() - 1, -1, -1):
		if int(_reqs[i]["token"]) == tok:
			_reqs.remove_at(i)
	_apply()


static func _prune() -> void:
	var now := Time.get_ticks_msec()
	for i in range(_reqs.size() - 1, -1, -1):
		if int(_reqs[i]["until"]) < now - 250:     # its timer was lost (scene change): drop it
			_reqs.remove_at(i)


static func _apply() -> void:
	_prune()
	var s := 1.0
	var now := Time.get_ticks_msec()
	for r in _reqs:
		var q := float(r["scale"])
		if r.has("eased"):
			var u := clampf(float(now - int(r["from"])) / (1000.0 * float(r["len"])), 0.0, 1.0)
			q = lerpf(1.0, q, sin(u * PI))       # in and out along one bell: no step at either end
		s = minf(s, q)
	Engine.time_scale = s
