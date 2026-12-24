extends RefCounted
## r36 the Kindled Watch: where its posts stand (on the roads between the far countries, in the
## dark) and the one call that builds them once the Realm's camps are planted (EnemySpawner).
## Load by path (no class_name).

const Watch := preload("res://core/world/watch/watch.gd")
const Footing := preload("res://core/world/footing.gd")

## A post's ring of stakes and its lantern need this much ground of their own; its middle stands at least that far off its way's edge
## (the stakes and the kerbs clear the cart) and near enough to be the way's own haven (Wayfarers.SNAP): zz/path_index_test.
const ROOM := 5.5

## id -> {name, at (xz), face (xz: the way the dark comes from)}
const POSTS := {
	# (18 Nov) beside west_track below the henge hill: at (-98, -38) it stood 18 m from the henge's middle, inside its raid floor
	"west_road": {"name": "The Watch on the West Road", "at": Vector2(-190.0, -126.0), "face": Vector2(-1.0, 0.2)},
	"pits_road": {"name": "The Watch at the Pits' Gate", "at": Vector2(186.0, -103.0), "face": Vector2(0.6, -0.8)},
	"orchard_way": {"name": "The Watch on the Orchard Way", "at": Vector2(-93.0, 130.5), "face": Vector2(-0.7, 0.7)},
	"mere_way": {"name": "The Watch on the Mere Way", "at": Vector2(137.0, 119.0), "face": Vector2(0.7, 0.7)},
	# --- west marches ---
	"weirford": {"name": "The Weirford Watch", "at": Vector2(-335.0, 92.5), "face": Vector2(-1.0, 0.1)},
	# --- the east marches ---
	"salt_gate": {"name": "The Watch at Saltmarket", "at": Vector2(312.0, 162.5), "face": Vector2(0.1, 1.0)},
}


## The posts' ground kept from the start of the build (RealmBosses, with the raid floors): they are built with the camps, long after
## the wood, the wayside's ruins and the outposts, and knew nothing of them (a willow stood in the Mere Way's ring). No cut.
static func claim(space: PhysicsDirectSpaceState3D) -> void:
	if not Slice.full():
		return
	for i in POSTS.size():
		var at: Vector2 = (POSTS.values()[i] as Dictionary).at
		var y := RealmLayout.ground(space, at.x, at.y)
		WorldLanes.register_zone("watchpost_%d" % i, at, ROOM, y, y + 60.0)


static func build(host: Node3D) -> void:
	if host == null or host.get_node_or_null("Watches") != null:
		return
	var village: Node = null
	for v in host.get_tree().get_nodes_in_group("villager"):
		village = v.get("village")
		if village != null:
			break
	# prewarm the Watch's two uniforms now, under the load, so no post builds a mesh in play
	var Rig: GDScript = load("res://core/life/village/villager_rig.gd")
	for look: Dictionary in Watch.LOOKS:
		var o := look.duplicate()
		o["name"] = "watch_prewarm"
		var r: Node = Rig.call("create", o)
		r.free()
	var root := Node3D.new()
	root.name = "Watches"
	host.add_child(root)
	var space := host.get_world_3d().direct_space_state
	for id: String in POSTS:
		var d: Dictionary = POSTS[id]
		var at: Vector2 = d.at
		var w: Node3D = Watch.new()
		w.name = "Watch_" + id
		w.call("setup", id, d, village)
		w.position = Vector3(at.x, Footing.terrain_y(space, at.x, at.y, 0.0), at.y)
		root.add_child(w)
