class_name CineListen
extends RefCounted
## The group `cine_listeners`: what a figure does when a scene or a conversation asks something of it.
## Cine.announce and TalkFrame call `cine_cue(actor, kind, args)` on every member; a member forwards it here with itself, and only
## the addressed figure reacts. The figures that take part (villagers, dwarves, the bartender) all carry an `attend` (the node they
## face), and their own pose code already turns head, then body, toward it on a damped rate (npc_life.gd turn_*, villager _pose),
## so a cue only has to set and release `attend`: never a snap.
##   look_at {target, secs?}   attend the target; with `secs`, let go of it again after that long (a conversation has no `secs`:
##                             the story clears `attend` itself when the box closes)
## The other kinds (speak, clip, move, life) are answered by CineActor's hooks and fallbacks and need nothing more here.

static func join(npc: Node) -> void:
	npc.add_to_group(Groups.CINE_LISTENERS)


static func answer(npc: Node3D, actor: Node, kind: StringName, args: Dictionary) -> void:
	if actor != npc or kind != &"look_at":
		return
	var target := args.get("target") as Node3D
	if target == null or not is_instance_valid(target):
		return
	npc.set("attend", target)
	var secs := float(args.get("secs", 0.0))
	if secs > 0.0:
		npc.get_tree().create_timer(secs, true, false, true).timeout.connect(func() -> void:
			if is_instance_valid(npc) and npc.get("attend") == target:
				npc.set("attend", null))
