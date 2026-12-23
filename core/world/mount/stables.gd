extends Node
## r36 horses: the hitching posts (one per breed, each where that breed is kept: horse_db.gd), the
## horses themselves, and the call: [H] brings the horse you last rode to your side (not in a boss's
## fight, not underground: more than UNDER metres below the land's surface, the Ossuary's halls and the
## crypts). Built with the watch once the Realm's camps are planted. Also Lastlight's stable (30 Nov,
## NPC-10): a rail where any horse you own is tended (the stable panel), and Burl's mare in her stall.

const DB := preload("res://core/world/mount/horse_db.gd")
const ScalePilot := preload("res://core/world/realm/scale_pilot.gd")
const Horse := preload("res://core/world/mount/horse.gd")
const HorseBond := preload("res://core/world/mount/horse_bond.gd")
const PostSpot := preload("res://core/world/mount/post_spot.gd")
const RaceField := preload("res://core/world/mount/horse_race_field.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const HorseBody := preload("res://core/world/mount/horse_body.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Footing := preload("res://core/world/footing.gd")
const UNDER := 6.0               ## metres below the land's surface: underground, where no horse comes

var horses := {}                 ## breed -> horse node
var rivals: Array[Node3D] = []   ## the Hearthward race's parked rivals (horse_race.gd wakes them)


static func build(host: Node3D) -> void:
	if not Slice.full():                     # the 30-minute slice hides horses (--full restores them)
		return
	if host == null or host.get_node_or_null("Stables") != null:
		return
	var s: Node = (load("res://core/world/mount/stables.gd") as GDScript).new()
	s.name = "Stables"
	host.add_child(s)


## Where a breed's post was planned, and the way its rail faces (yaw).
static func _planned(b: String) -> Array:
	var d: Dictionary = DB.BREEDS[b]
	var f: Vector2 = ScalePilot.dir(d.at, d.face)
	return [ScalePilot.hw_xz(ScalePilot.xz(d.at)), atan2(-f.x, -f.y)]      # Weirford's stables stand on a new plot under the scale pilot; Hearthward's post stays south of the Reeds' wider house


## The posts' ground kept from the start of the build (RealmBosses, with the raid floors): the posts themselves are built with the
## camps, long after the wayside's ruins and the wood. No cut: a rail stands on the land as it is.
static func claim(space: PhysicsDirectSpaceState3D) -> void:
	if not Slice.full():
		return
	for b: String in DB.ORDER:
		var pl := _planned(b)
		var c := (pl[0] as Vector2) + _off(float(pl[1]), Vector2(0.0, 0.65))       # between the rail and the horse
		var y := RealmLayout.ground(space, c.x, c.y)
		WorldLanes.register_zone("horse_post_" + b, c, 2.6, y, y + 60.0)


## A rail's local (x, z) turned by its yaw, as an offset in the world's xz.
static func _off(yaw: float, v: Vector2) -> Vector2:
	var w := Basis(Vector3.UP, yaw) * Vector3(v.x, 0.0, v.y)
	return Vector2(w.x, w.z)


func _ready() -> void:
	add_to_group(&"stables")
	var host := get_parent() as Node3D
	var space := host.get_world_3d().direct_space_state
	for b: String in DB.ORDER:
		var d: Dictionary = DB.BREEDS[b]
		var pl := _planned(b)
		var yaw: float = pl[1]
		var at := _seat(space, pl[0], yaw)
		var g := _ground(space, at)
		_post(host, g, yaw, String(d.name), b)
		var h: Node3D = Horse.new()
		h.name = "Horse_" + b
		h.set("breed", b)
		h.position = _ground(space, at + _off(yaw, Vector2(0.0, TIE)))   # alongside the rail, tied to it
		h.rotation.y = yaw + PI * 0.5
		host.add_child(h)
		HorseBody.add(h as Horse)
		h.add_to_group(TerrainStamp.FOLLOW)
		horses[b] = h
		_restore_left(h, b, space)
		if b == "palfrey":
			rivals = RaceField.build(host, g)
	_lastlight(host, space)


const TIE := 1.3                 ## a tied horse stands this far behind its rail, along it


## Where a post stands: its planned spot, or the nearest round it (rings out to 6 m) where the rail and the horse tied to it both
## stand clear of everything built, on ground that does not fall away under them.
func _seat(space: PhysicsDirectSpaceState3D, plan: Vector2, yaw: float) -> Vector2:
	var q := _body_query()
	for ring: float in [0.0, 1.0, 2.0, 3.0, 4.5, 6.0]:
		for k in (12 if ring > 0.0 else 1):
			var at := plan + Vector2.from_angle(TAU * float(k) / 12.0) * ring
			var lo := INF
			var hi := -INF
			for v: Vector2 in [Vector2(-0.7, 0.0), Vector2(0.7, 0.0), Vector2(-0.9, TIE), Vector2(0.0, TIE), Vector2(0.9, TIE)]:
				var g := _clear_at(space, q, at + _off(yaw, v))
				if g == Vector3.INF or absf(g.y - _ground(space, at + _off(yaw, v)).y) > 0.4:        # (or on a roof)
					hi = INF
					break
				lo = minf(lo, g.y)
				hi = maxf(hi, g.y)
			if hi - lo < 0.8 and (ring == 0.0 or RealmLayout.path_dist(at) > 1.0):
				return at
	return plan


func _ground(space: PhysicsDirectSpaceState3D, p: Vector2) -> Vector3:
	return Vector3(p.x, Footing.terrain_y(space, p.x, p.y, 0.0), p.y)


## A person's or a horse's end's room, against everything solid.
func _body_query() -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.55
	shape.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD | Layers.PROPS
	return q


## Lastlight's stable (30 Nov, NPC-10): Burl talked of a mare in the stall and the Far Reaches had no rail at all. A rail in
## front of the stable where the horse you ride is tended (the stable panel: feed, groom, tack, bags), and Burl's mare tied at it
## (a kept horse: not for sale, not to ride; she strolls the rail's few metres as the stock does). The rail is set on the first
## clear spot round the stable's door that a horse beside it fits and that keeps 1.5 m off the town's walks.
const Towns := preload("res://core/life/village/village_reach_towns.gd")
const LL_DOOR := "ll_stable"


func _lastlight(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var nodes: Dictionary = Towns.NODES
	if not nodes.has(LL_DOOR):
		return
	var door: Vector2 = nodes[LL_DOOR]
	var walks: Array = []
	for e: Array in Towns.EDGES:
		if String(e[0]).begins_with("ll_") and nodes.has(e[0]) and nodes.has(e[1]):
			walks.append([nodes[e[0]] as Vector2, nodes[e[1]] as Vector2])
	var q := _body_query()
	for ring: float in [3.0, 4.5, 6.0, 7.5]:
		for k in 10:
			var a := TAU * float(k) / 10.0 + ring
			var at := door + Vector2(cos(a), sin(a)) * ring
			var yaw := atan2(-(door - at).x, -(door - at).y)            # the rail's front toward the stable's door
			var tie := at + _off(yaw, Vector2(0.0, TIE))                # where the mare stands, on the rail's far side
			var near_walk := false
			for w: Array in walks:
				for p: Vector2 in [at, tie]:
					if Geometry2D.get_closest_point_to_segment(p, w[0], w[1]).distance_to(p) < 1.5:
						near_walk = true
			if near_walk:
				continue
			var g := _clear_at(space, q, at)
			var gt := _clear_at(space, q, tie)
			if g == Vector3.INF or gt == Vector3.INF or absf(g.y - gt.y) > 0.5:
				continue
			_rail(host, g, yaw)
			var h: Node3D = Horse.new()
			h.name = "Horse_LastlightMare"
			h.set("breed", "garron")
			h.set("kept", "Burl's mare")
			host.add_child(h)
			h.global_position = gt
			(h as Horse).face(yaw + PI * 0.5)
			HorseBody.add(h as Horse)
			h.remove_from_group(Groups.INTERACTABLE)                   # (not to buy or ride: Burl's)
			h.remove_from_group(&"horse")                              # (not one of yours on the map)
			return
	push_warning("stables: no clear spot for Lastlight's rail near %s" % str(door))


## The ground at `p` if a body the size of a person or a horse's end stands there touching nothing solid, else INF.
func _clear_at(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, p: Vector2) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 90.0, p.y), Vector3(p.x, -40.0, p.y), Layers.WORLD))
	if hit.is_empty():
		return Vector3.INF
	var g: Vector3 = hit.position
	q.transform = Transform3D(Basis.IDENTITY, g + Vector3.UP * 1.25)
	return g if space.intersect_shape(q, 1).is_empty() else Vector3.INF


## The rail's two posts, each driven into the ground at its own foot, the bar from one to the other, and what stops a walker: one
## upright panel over the three, on the props' layer. `n` stands on the ground at the rail's middle, turned.
func _timbers(n: Node3D) -> void:
	var space := n.get_world_3d().direct_space_state
	var k := OssKit.new()
	k.keep_lanes = false
	var tops: Array[Vector3] = []
	for sx: float in [-0.9, 0.9]:
		var w := n.to_global(Vector3(sx, 0.0, 0.0))
		var y := Footing.terrain_y(space, w.x, w.z, w.y) - w.y
		k.box("wood", Vector3(sx, y + 0.4, 0.0), Vector3(0.14, 1.6, 0.14), Basis.IDENTITY, false, 0.7)
		tops.append(Vector3(sx, y + 1.05, 0.0))
	var along := (tops[1] - tops[0]).normalized()
	var b := Basis(along, Vector3.BACK.cross(along), Vector3.BACK)
	var mid := (tops[0] + tops[1]) * 0.5
	k.box("wood", mid, Vector3(tops[0].distance_to(tops[1]) + 0.2, 0.1, 0.1), b, false, 0.7)
	k.commit(n, "Rail")
	PropSolids.add(n, AABB(Vector3(-1.1, -1.3, -0.08), Vector3(2.2, 1.45, 0.16)), [Transform3D(b, mid)], "RailBody")


## A rail where any horse you own is tended (not a post that sells: no hitching_post group, so the map does not call it one).
func _rail(host: Node3D, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.name = "StableRail_Lastlight"
	host.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	_timbers(n)
	n.set_meta(&"map_kind", "vendor")
	n.set_meta(&"map_label", "Lastlight's stable: your horse tended")
	n.add_to_group("map_marker")
	var spot := PostSpot.new()
	spot.breed = PostSpot.ANY
	n.add_child(spot)
	spot.position = Vector3(0.0, 0.0, 1.1)


## A hitching rail: two posts and a bar, and a pin on the map.
func _post(host: Node3D, at: Vector3, yaw: float, label: String, breed := "") -> void:
	var n := Node3D.new()
	n.name = "HitchingPost"
	host.add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	_timbers(n)
	n.add_to_group(TerrainStamp.FOLLOW)           # (built before the land is settled under the floors: it goes down with it)
	n.set_meta(&"map_kind", "vendor")
	n.set_meta(&"map_label", label)
	n.add_to_group("map_marker")
	n.add_to_group(&"hitching_post")
	n.set_meta(&"breed", breed)
	var spot := PostSpot.new()                  # the stable panel: care, tack, saddlebags, the courier board
	spot.breed = breed
	n.add_child(spot)
	spot.position = Vector3(0.0, 0.0, 1.1)


func _unhandled_input(ev: InputEvent) -> void:
	if not ev.is_action_pressed("mount"):
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p == null or p.riding != null or p.input_locked or p.is_hollowing():
		return                                     # (a scene or the collapse: the key sent the horse running through both)
	var st: Dictionary = Horse.state()
	var b := String(st.get("ride", ""))
	if b == "" or not (st.owned as Array).has(b):
		Events.toast.emit("You have no horse to call. The stables sell them: %s." % _sellers())
		return
	if Player.boss_fight_active(get_tree()):
		Events.toast.emit("No horse will come here.")
		return
	if p.global_position.y < RealmLand.height_at(p.global_position.x, p.global_position.z) - UNDER:
		Events.toast.emit("You whistle. The stone gives it back. No horse comes down here.")
		return
	var h: Horse = horses.get(b) as Horse
	if h == null:
		return
	var away := h.global_position.distance_to(p.global_position)
	if away < 6.0:
		Events.toast.emit("%s is beside you." % HorseBond.name_of(b))
		return
	if away <= Horse.CALL_FAR and not h.calling() and h.call_to(p):
		Events.toast.emit("The whistle carries. %s comes at a run." % HorseBond.name_of(b))
		get_viewport().set_input_as_handled()
		return
	if h.calling():
		return
	get_viewport().set_input_as_handled()
	_far_call = b
	Phys.at_tick(_bring_behind)                  # its ray for the ground behind the wanderer runs on the physics tick


var _far_call := ""                      ## the breed whistled for from too far to run: brought behind the wanderer on the tick


## (30 Nov, NPC-8) beside her and facing her, on ground a horse fits, where the camera cannot see it arrive if there is such
## a place (Horse.land_beside). It was 3 m to the world's +Z of her, facing yaw 0, wherever she faced, tested only by a ray down.
func _bring_behind() -> void:
	var b := _far_call
	_far_call = ""
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player if is_inside_tree() else null
	var h: Horse = horses.get(b) as Horse
	if p == null or h == null or Phys.space(self) == null:
		return
	if not h.land_beside(p):
		Events.toast.emit("You whistle. Nothing can reach you here.")
		return
	Events.toast.emit("Hooves in the dark. %s comes." % HorseBond.name_of(b))


## Where horses are sold, from the posts themselves (30 Nov: the toast named four and left out Weirford's).
func _sellers() -> String:
	var out: PackedStringArray = []
	for b: String in DB.ORDER:
		out.append(String((DB.BREEDS[b] as Dictionary).get("where", b)))
	return ", ".join(out)


## A horse ridden before is where its rider got down (the save keeps it): back at that spot on the ground, not at its post.
func _restore_left(h: Node3D, b: String, space: PhysicsDirectSpaceState3D) -> void:
	var left: Variant = Horse.state().get("left", null)
	if not (left is Dictionary) or not (left as Dictionary).has(b) or not (Horse.state().owned as Array).has(b):
		return
	var v: Array = (left as Dictionary)[b]
	if v.size() < 3:
		return
	var at := Vector2(float(v[0]), float(v[1]))
	# from just over the height it was left at, when the save has one (v[3], since 9 Dec): looked for from 90 m up, a horse left
	# under a roof, an arch or a bridge came back standing on top of it
	var top := float(v[3]) + 2.0 if v.size() > 3 else 90.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, top, at.y), Vector3(at.x, -40.0, at.y), Layers.WORLD))
	if hit.is_empty():
		return
	h.global_position = hit.position
	(h as Horse).face(float(v[2]))                      # (the heading drive() keeps, with the node's: B1.1)
	h.set("at_post", false)
	h.reset_physics_interpolation()
