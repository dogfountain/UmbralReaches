class_name CineActor
extends RefCounted
## Actor cues: what a scene asks of a figure in it, and the hooks the faces runtime (blinks, eye contact, mouths) answers.
##
## THE HOOKS. A figure (an NPC, a boss, the wanderer's rig) takes a cue by registering a Callable for it:
##   CineActor.hook(actor, &"look_at", func(target: Node3D, at: Vector3, secs: float) -> void: ...)   eyes, then head, then body
##   CineActor.hook(actor, &"speak", func(text: String, secs: float) -> void: ...)                    the mouth moves, brows lift
##   CineActor.hook(actor, &"play", func(clip: StringName) -> void: ...)                               a gesture or an emote
##   CineActor.hook(actor, &"move", func(to: Vector3, speed: float) -> void: ...)                      walk to a mark
##   CineActor.hook(actor, &"life", func(on: bool) -> void: ...)      no stiff idle in shot: breathing, a shift of weight, a small
##                                                                     gesture, the eyes and brows (the faces/hands runtime decides)
## (They live in the actor's meta `cine_hooks`, a Dictionary of Callables: no `has_method`, no string calls.) A figure without a
## hook gets a plain fallback (turned, `attend` / `speaking` set, a clip of the same name played) and the cue is announced anyway:
## Every cue is also announced as Cine.actor_cue(actor, kind, args) (and the group `cine_listeners` gets
## `cine_cue(actor, kind, args)` if it has the method), so a runtime that watches faces needs no change to any actor.
const ACCEL := 1.6                 ## m/s^2 a walking figure picks up and loses speed at

## Pure functions of the call: the only state is the small task a move or a turn leaves in the director.


## A figure that is in shot must not stand like a post: the hook asks for its breathing, weight shifts and small gestures.
## Without the hook the cue is only announced (the figure's own idle runs; nothing is forced onto a rig that animates itself).
static func life(c: Cine, actor: Node3D) -> void:
	if actor == null:
		return
	var fn := _hook(actor, &"life")
	if fn.is_valid():
		fn.call(true)
	c.announce(actor, &"life", {"on": true})


## Register (or clear, with an empty Callable) an actor's answer to a cue kind.
static func hook(actor: Node, kind: StringName, fn: Callable) -> void:
	var h: Dictionary = actor.get_meta(&"cine_hooks", {})
	if fn.is_valid():
		h[kind] = fn
	else:
		h.erase(kind)
	actor.set_meta(&"cine_hooks", h)


## The answer `actor` registered for a cue kind (an empty Callable when none). Public, so the conversation's frame needs no
## private call into this class (30 Nov: audit CAM-26).
static func hook_of(actor: Node, kind: StringName) -> Callable:
	return _hook(actor, kind)


static func _hook(actor: Node, kind: StringName) -> Callable:
	if not actor.has_meta(&"cine_hooks"):
		return Callable()
	var fn: Variant = (actor.get_meta(&"cine_hooks") as Dictionary).get(kind)
	return fn as Callable if fn is Callable else Callable()


static func look_at(c: Cine, actor: Node3D, target: Node3D, at: Vector3, secs: float) -> void:
	if actor == null:
		return
	var fn := _hook(actor, &"look_at")
	if fn.is_valid():
		fn.call(target, at, secs)
	elif target != null and "attend" in actor:
		actor.set("attend", target)
	else:
		c.add_task({"kind": &"turn", "node": actor, "at": at, "secs": maxf(secs, 0.6)})
	c.announce(actor, &"look_at", {"target": target, "at": at, "secs": secs})


static func speak(c: Cine, actor: Node3D, text: String, secs: float) -> void:
	if actor == null:
		return
	var fn := _hook(actor, &"speak")
	if fn.is_valid():
		fn.call(text, secs)
	elif "speaking" in actor:
		actor.set("speaking", true)
		c.add_task({"kind": &"unspeak", "node": actor, "secs": secs})
	c.announce(actor, &"speak", {"text": text, "secs": secs})


static func play(c: Cine, actor: Node3D, clip: StringName) -> void:
	if actor == null:
		return
	var fn := _hook(actor, &"play")
	if fn.is_valid():
		fn.call(clip)
	else:
		var ap := actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null and ap.has_animation(clip):
			ap.play(clip)
	c.announce(actor, &"clip", {"clip": clip})


static func move(c: Cine, actor: Node3D, to: Vector3, speed: float) -> void:
	if actor == null:
		return
	var fn := _hook(actor, &"move")
	if fn.is_valid():
		fn.call(to, speed)
	else:
		c.add_task({"kind": &"walk", "node": actor, "to": to, "speed": maxf(speed, 0.2)})
	c.announce(actor, &"move", {"to": to, "speed": speed})


## One frame of a fallback task. True while it goes on.
static func step(t: Dictionary, delta: float) -> bool:
	var n := t.node as Node3D
	if n == null or not is_instance_valid(n):
		return false
	match t.kind:
		&"turn":
			var d: Vector3 = (t.at as Vector3) - n.global_position
			d.y = 0.0
			if d.length_squared() > 0.0001:
				n.global_rotation.y = lerp_angle(n.global_rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-6.0 * delta))
			t.secs = float(t.secs) - delta
			return float(t.secs) > 0.0
		&"unspeak":
			t.secs = float(t.secs) - delta
			if float(t.secs) <= 0.0:
				n.set("speaking", false)
				return false
			return true
		&"walk":
			# weight: it eases up to its speed and down onto the mark (v = min(cruise, what it can still stop from)), and turns into the step
			var to: Vector3 = t.to
			var dd := to - n.global_position
			dd.y = 0.0
			var rem := dd.length()
			if rem < 0.05 and float(t.get("v", 0.0)) < 0.15:
				return false
			var v := float(t.get("v", 0.0))
			var want := minf(float(t.speed), sqrt(2.0 * ACCEL * rem))
			v = move_toward(v, want, ACCEL * delta)
			t.v = v
			if rem > 0.001:
				n.global_position += dd / rem * minf(v * delta, rem)
				n.global_rotation.y = lerp_angle(n.global_rotation.y, atan2(-dd.x, -dd.z), 1.0 - exp(-5.0 * delta))
			return true
	return false
