extends RefCounted
## Makes pausing the night cheap. `get_tree().paused = true` sends a PAUSED notification to every
## node that stops, over the whole tree: about 12 ms over 28 000 nodes, the hitch on the first frame
## of the settings, map and loot windows. A branch that is only scenery (meshes, colliders, lights,
## fog: no script, no sound, no particles, no timers) has nothing to stop, so `mark(root)` sets it to
## PROCESS_MODE_ALWAYS and the pause skips the notification for all of it. Run once, under the
## loading screen. A marked branch must never be given a moving, scripted or sounding child later,
## which would inherit ALWAYS and keep running behind a menu; spawners parent to the zone instead.
##
## (24 Dec, measured on the built Realm, 145,000 nodes: 210 ms to pause with 128,000 of them marked or not, 33 ms to go on.) The
## notification was never the cost. A node that pauses while physics interpolation is on resets it (Node::_notification, NOTIFICATION_PAUSED),
## and a reset goes down the whole branch under it: the window reset every node of the night, then main did, then each holder its own.
## So `still(main)` takes the big holders, which never move, out of the interpolation: the window, main and any holder with HOLDER nodes under
## it. What hangs from them is put ON by name, now and as it comes (their `child_entered_tree`), so everything that moves is smoothed as
## before and still resets itself when it pauses.

const SCENERY := {&"Node3D": true, &"MeshInstance3D": true, &"MultiMeshInstance3D": true, &"StaticBody3D": true,
	&"CollisionShape3D": true, &"CollisionPolygon3D": true, &"OccluderInstance3D": true, &"OmniLight3D": true,
	&"SpotLight3D": true, &"FogVolume": true, &"Marker3D": true, &"Area3D": true, &"Label3D": true, &"Sprite3D": true}
const BULK := 12                        ## a bare Node3D branch this big is built scenery, not an empty container
const HOLDER := 400                     ## a holder with this many nodes under it is worth taking out of the interpolation
const DEEP := 3                         ## how far under main holders are looked for


## Mark every scenery-only branch under `root`; returns how many nodes now sit under a marked branch.
static func mark(root: Node) -> int:
	if root == null:
		return 0
	var t0 := Time.get_ticks_usec()
	var covered := 0
	for c in root.get_children():
		covered += _mark(c)
	var held := still(root)
	print("PAUSE_SCOPE %d nodes under scenery branches, %d holders stilled, %.1f ms" % [covered, held, float(Time.get_ticks_usec() - t0) / 1000.0])
	return covered


## Take the window, `root` and the big holders under it out of the physics interpolation (see the header); returns how many.
static func still(root: Node) -> int:
	var held: Array[Node] = [root]
	if root.is_inside_tree():
		held.append(root.get_tree().root)
	_holders(root, DEEP, held)
	var n := 0
	var names := PackedStringArray()
	for h in held:
		if _still(h):
			n += 1
			names.append(String(h.name))
	if n > 0:
		print("PAUSE_SCOPE stilled: ", ", ".join(names))
	return n


static func _holders(n: Node, deep: int, out: Array[Node]) -> int:
	var size := 1
	for c in n.get_children():
		var s := _holders(c, deep - 1, out)
		size += s
		# (a body, a camera or a horse moves; a branch that skips the pause already never resets)
		if deep > 0 and s > HOLDER and c.process_mode != Node.PROCESS_MODE_ALWAYS and not c is PhysicsBody3D and not c is Camera3D and not c.is_in_group(&"horse"):
			out.append(c)
	return size


static func _still(n: Node) -> bool:
	for c in n.get_children():
		_keep(c)
	if n.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF:
		return false
	if not n.child_entered_tree.is_connected(_keep):
		n.child_entered_tree.connect(_keep)
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return true


## A child of a stilled holder is smoothed as it was: by its own word, not its holder's.
static func _keep(c: Node) -> void:
	if c.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_INHERIT:
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


static func _mark(n: Node) -> int:
	if n.process_mode != Node.PROCESS_MODE_INHERIT:
		return 0                          # someone chose this node's mode already
	var size := _scenery_size(n)
	# a small bare Node3D is as likely a container that fills later as scenery: only its children are marked
	if size > 0 and (size >= BULK or n.get_class() != &"Node3D"):
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		return size
	var covered := 0
	for c in n.get_children():
		covered += _mark(c)
	return covered


## The node count of the branch if all of it is scenery, else 0.
static func _scenery_size(n: Node) -> int:
	# (a StaticDraws holder is scenery: its script only draws the meshes it took, nothing processes or sounds)
	if (n.get_script() != null and not n is StaticDraws) or not SCENERY.has(StringName(n.get_class())) or n.process_mode != Node.PROCESS_MODE_INHERIT:
		return 0
	var size := 1
	for c in n.get_children():
		var s := _scenery_size(c)
		if s == 0:
			return 0
		size += s
	return size
