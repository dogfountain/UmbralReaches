extends RefCounted
## (No class_name: const GroundFollow := preload("res://core/world/realm/ground_follow.gd").)
## Chests stand on what is under them. A chest is set down at a height worked out before the place it stands in has
## its colliders and before the ground settles under the floors (TerrainStamp.settle): for some the figure was a
## guess (the Drowned Shrine's chest hung 1.4 m over its paving, the Well's 0.3 m over its landing), for others it
## went stale (the ground dropped a hand under a chest beside a house). Run after the settle pass, when every floor
## is in the physics world: each chest goes onto what is under it, a floor or a solid prop (a stump, a cart), never
## further than REACH (a surface further down is not its floor). One the land covers comes up onto the turf.

const VillageNav := preload("res://core/life/village/village_nav.gd")
const Land := preload("res://core/world/realm/realm_land.gd")

const REACH := 2.5
const GAP := 0.03
const COVERED := 0.15                    ## the land this far over a chest's foot is lying on it
const HOLDS := Layers.WORLD | Layers.PROPS     ## what can hold a chest up: floors and ground, and the props with solids


## The height `c`'s foot belongs at, NAN to leave it where it is. Needs the physics window.
static func _foot(space: PhysicsDirectSpaceState3D, c: Node3D) -> float:
	var own: Array[RID] = []
	for b in c.find_children("*", "CollisionObject3D", true, false):
		own.append((b as CollisionObject3D).get_rid())
	var p := c.global_position
	# under the land, with nothing but the land over it (a cellar's or a cave's chest has a roof): up onto the turf. From inside the
	# hill the ray below would only find something deeper still
	var g := TerrainStamp.ground_at(p.x, p.z)
	if is_nan(g):
		g = Land.height_at(p.x, p.z)
	if g > p.y + COVERED and g <= p.y + REACH:
		var up := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.35, Vector3(p.x, g + 0.05, p.z), Layers.WORLD, own)
		up.hit_back_faces = true
		var over := space.intersect_ray(up) if up.to.y > up.from.y else {}
		if over.is_empty() or String((over.collider as Node).name).begins_with("Terrain"):
			return g
	# two rays a hand apart, off the middle: down the exact centre a ray can pass between a box's two top triangles
	var y := -INF
	for o: Vector3 in [Vector3(0.013, 0.35, 0.029), Vector3(-0.11, 0.35, 0.07)]:
		var q := PhysicsRayQueryParameters3D.create(p + o, p + Vector3(o.x, -REACH, o.z), HOLDS, own)
		q.hit_from_inside = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		if (hit.normal as Vector3).is_zero_approx():
			return NAN                                  # it stands in something solid (a boat's hull): held
		y = maxf(y, (hit.position as Vector3).y)
	return y if y > -INF and p.y - y > GAP else NAN


## One chest set on the floor under it (a place the stream built after the settle: realm_stream.gd). Needs the physics window.
static func settle_chest(c: Node3D) -> bool:
	var space := Phys.space(c)
	var y := _foot(space, c) if space != null else NAN
	if is_nan(y):
		return false
	c.global_position.y = y
	return true


static func settle(root: Node) -> int:
	var space := (root as Node3D).get_world_3d().direct_space_state
	var moved := 0
	var said := PackedStringArray()
	for n in root.get_tree().get_nodes_in_group(&"loot_chest"):
		var c := n as Node3D
		if c == null or not root.is_ancestor_of(c):
			continue
		var p := c.global_position
		var y := _foot(space, c)
		if is_nan(y):
			continue
		c.global_position.y = y
		moved += 1
		said.append("%s %+.2f at (%.1f, %.1f, %.1f)" % [String(c.name).trim_prefix("Chest_"), y - p.y, p.x, y, p.z])
	if moved > 0:
		print("GROUND_FOLLOW %d chests set on their floors (m): %s" % [moved, ", ".join(said)])
	# the village's people were set on their spots before the settle too: one who stands all night (Isolde at the
	# Lanthorn tower) kept the old ground's height, 0.8 m over the settled turf. A walker reads the floor each step.
	var village := root.get_node_or_null("Village")
	var nav: Variant = village.get("nav") if village != null else null
	if nav is VillageNav:
		var nodes_moved := (nav as VillageNav).resettle()
		if not nodes_moved.is_empty():
			print("GROUND_FOLLOW %d village spots re-floored (m): %s" % [nodes_moved.size(), ", ".join(nodes_moved)])
	var folk := PackedStringArray()
	for n in root.get_tree().get_nodes_in_group(&"villager"):
		var v := n as Node3D
		if v == null or not root.is_ancestor_of(v):
			continue
		var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 0.35, v.global_position + Vector3.DOWN * REACH, Layers.WORLD)
		var b: Variant = v.get("body")
		if b is CollisionObject3D:
			q.exclude = [(b as CollisionObject3D).get_rid()]
		var vh := space.intersect_ray(q)
		if not vh.is_empty() and v.global_position.y - (vh.position as Vector3).y > 0.1:
			folk.append("%s %.2f" % [String(v.name), v.global_position.y - (vh.position as Vector3).y])
			v.global_position.y = (vh.position as Vector3).y
	if not folk.is_empty():
		print("GROUND_FOLLOW %d villagers set down on the settled ground (m): %s" % [folk.size(), ", ".join(folk)])
	return moved
