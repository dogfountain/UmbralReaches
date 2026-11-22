extends RefCounted
## Nothing processes for nothing (the CPU pass of 21 Nov: cpu_nodes.md in the docs): the night's looping particle systems
## that stand still in the scenery (a brazier's flame and sparks, a gathering spot's glints, a camp's smoke, a shrine's
## motes) each run an engine notification every frame and every physics tick, near or far, only to follow their own
## movement (the emitter's velocity handed to the renderer). One that cannot move has none to follow: once the night is
## built (Atmosphere.post_build) those notifications are switched off. Nothing else changes: the renderer simulates and
## draws a system as before (it only ever simulates one in view), its speed, emission and draw range are untouched, a
## script can still start, stop or restart it (the engine's own set_emitting(false) on a looping system switches the same
## notifications off), and the engine switches them back on if the system leaves the tree and comes back. Left alone: a
## one-shot (its clock ends it), one with a script, one under anything that moves (a character, a body, a bone, a path),
## one in a part whose things walk (LIVING) or a part that is not a host (a Node3D or Node), and an effect straight under
## the night.
## `--no-particle-still`: off (A/B).
## Load by path (no class_name): const ParticleStill := preload("res://core/world/particle_still.gd")

const MOVERS := {&"CharacterBody3D": true, &"RigidBody3D": true, &"AnimatableBody3D": true, &"VehicleBody3D": true,
	&"PathFollow3D": true, &"BoneAttachment3D": true, &"Skeleton3D": true, &"RemoteTransform3D": true}
## Top-level parts whose people, beasts and lights walk about (their systems are carried along).
const LIVING := {&"Player": true, &"Wildlife": true, &"Village": true, &"Wayfarers": true, &"NightLife": true, &"Watches": true,
	&"Encounters": true, &"BoltPool": true, &"HollowLantern": true, &"Stables": true, &"Folk": true}


## Switch off the per-frame notifications of every still looping system under `root`. Returns how many.
static func apply(root: Node) -> int:
	if root == null or "--no-particle-still" in OS.get_cmdline_user_args():
		return 0
	var n := 0
	for c in root.find_children("*", "GPUParticles3D", true, false):
		var gp := c as GPUParticles3D
		if not fit(gp, root):
			continue
		gp.set_process_internal(false)
		gp.set_physics_process_internal(false)
		n += 1
	return n


## A looping system standing still in the scenery under `root` (the night).
static func fit(gp: GPUParticles3D, root: Node) -> bool:
	if gp == null or gp.get_script() != null or gp.one_shot or not gp.is_inside_tree():
		return false
	var p := gp.get_parent()
	var part: Node = gp
	while p != null and p != root:
		if MOVERS.has(StringName(p.get_class())) or p is Enemy or p is Player:
			return false
		part = p
		p = p.get_parent()
	# a system straight under the night is an effect something spawned (it may be moved and reused), not scenery; a part
	# that is not a host (a body: a creature, a mount) carries its own
	var host := part.get_class() == "Node3D" or part.get_class() == "Node"
	return p == root and part != gp and host and not LIVING.has(part.name)
