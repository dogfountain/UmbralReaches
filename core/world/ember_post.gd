extends Interactable
## r33 world: the ember-post beside every brazier, where the Ember Road (fire_road.gd) is taken: a
## wrought-iron post on a stone footing with a hanging cage. While its fire is lit the cage holds a
## coal and lets off a thin thread of sparks (the road is awake); cold, it is dark iron. Use it at a
## lit fire to fly to another lit fire (WoW's flight master, as a thing of the fire). Made by
## Brazier._ready as its child "EmberPost"; it seats itself on the ground beside the fire a few times
## while the Realm settles the land (an engine timer every 2 s: it has nothing to do in the frames between), then follows
## its fire's lit_changed alone. Load by path (no class_name).

const FireRoad := preload("res://core/world/fire_road.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const OFFSET := Vector3(-2.3, 0.0, 0.4)  ## brazier-local: to its side, off the respawn spot (+z)
## r34 layout: fires whose side is somebody's road. Hearthward's fire (the spawn Sanctuary) has the
## villagers' walking nodes on all four sides (village_cast.gd brazier_w/e/n/s, 2.3 m out): the post at
## OFFSET stood on brazier_w and cut the green_w edge (zz/village_test). Its post goes to the north-west
## diagonal, 2.4 m clear of the respawn spot and every walking node and edge.
## The glade's fire stands beside west_way at the Thorn Henge stair's foot: its post at OFFSET stood on the road into the stair
## (zone fit), so it goes to the fire's other side.
const SEAT_OFFSETS := {"Sanctuary": Vector3(2.6, 0.0, -2.6), "Shrine": Vector3(2.3, 0.0, -0.4), "HengeFire": Vector3(-0.9, 0.0, -0.9)}   # the henge stair's rest: its post on the platform's corner, off the stair

const Kit37 := preload("res://core/world/realm/west_marches_kit.gd")
static var _kit_cache := {}

var brazier: Brazier
var _coal_mat: StandardMaterial3D
var _sparks: GPUParticles3D
var _flame: MeshInstance3D                ## the flame licking off the coal (Lamp.flame_card), shown while the fire burns
var _was_lit := false
var _seat_t := 0.0
var _seats := 0


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)
	position = SEAT_OFFSETS.get(String(brazier.name), OFFSET) if brazier != null else OFFSET
	_build()
	_apply(brazier != null and brazier.lit)
	if brazier != null:
		brazier.lit_changed.connect(_on_lit)
	Phys.at_tick(_seat_tick)                 # the first seat on its first tick (no _process: physics timers and a signal)


## Its fire lit or put out (Brazier.lit_changed).
func _on_lit(on: bool) -> void:
	if on != _was_lit:
		_apply(on)


func interact_reach() -> float:
	return 1.4


func can_interact() -> bool:
	return brazier != null and is_instance_valid(brazier) and brazier.lit


func interact_text() -> String:
	return "[%s]  The Ember Road  ·  travel to another fire" % Interactable.prompt_key()


func interact_feel() -> StringName:
	return &"cast"


func interact(_by: Node) -> void:
	if can_interact():
		FireRoad.open(brazier)


## Seat on the ground: the Realm moves its fires after the terrain stamp (RealmBosses), so look again every 2 s for the
## first minute. While the Realm is still building it keeps its first seat: a re-seat every 2 s of wall clock made the
## build depend on how fast it ran (the flora's cached ground saw the post 3 cm higher after a slow build than a fast
## one, and was rebuilt). Each look is a one-shot physics timer (it was a _process every frame for that minute, 36 posts;
## physics runs on its own thread, so the ray is asked on the tick).
func _seat_tick() -> void:
	if not is_inside_tree() or _seats >= 30:
		return                               # seated for good; the fire's lit_changed carries the rest
	var on := brazier != null and is_instance_valid(brazier) and brazier.lit
	if on != _was_lit:
		_apply(on)
	if _seats > 0 and _realm_building():
		_arm(2.0)
		return
	_seat_t = 2.0 + (TickPhase.first(self, 2.0) if _seats == 0 else 0.0)   # (the 36 posts' re-seats on frames of their own)
	_seats += 1
	_seat()
	if _seats < 30:
		_arm(_seat_t)


## Seat now (Realm.build, in the physics window just before it marks the night "realm_done"): the fires were moved after this
## post's first seat, so until its next 2 s look it hung at the old ground (2 Dec, zz/ember_post_test: the Mere's 2.3 m over
## its new bank, and the wanderer stood beside it fell 2.6 m away from it).
func seat_now() -> void:
	_seat()


func _arm(t: float) -> void:
	get_tree().create_timer(t, false, true).timeout.connect(_seat_tick, CONNECT_ONE_SHOT)   # a physics timer: the seat's ray is in the physics window


## True while the night this post stands in is building its Realm (Realm.build marks its root "realm_built",
## then "realm_done").
func _realm_building() -> bool:
	var n := get_parent()
	while n != null:
		if n.has_meta(&"realm_built"):
			return not n.has_meta(&"realm_done")
		n = n.get_parent()
	return false


func _seat() -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var p := global_position
	var excl: Array[RID] = []
	if brazier:                              # the fire's own body and this post's (both under the fire)
		for c in brazier.find_children("*", "CollisionObject3D", true, false):
			excl.append((c as CollisionObject3D).get_rid())
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 4.0, Layers.WORLD | Layers.PROPS, excl))
	if not hit.is_empty():
		global_position.y = (hit.position as Vector3).y - 0.05


func _apply(on: bool) -> void:
	_was_lit = on
	if _coal_mat:
		# (1 Dec: it was albedo 1.0 with emission 1.6, a flat orange lump over the 1.15 glow line) a dark coal lit in its seams,
		# as the brazier's bed (Brazier.COAL_GLOW)
		_coal_mat.emission_energy_multiplier = Brazier.COAL_GLOW if on else 0.0
	if _sparks:
		_sparks.emitting = on
	if _flame:
		_flame.visible = on


func _build() -> void:
	# the in-house model (tools/blender/props_lamps.py, ember_post.glb): footing, post, arm and cage (parts dressed with the tiling
	# PBR sets) and the coal as its own mesh "Flame", which keeps this post's own emissive material
	var kit := _kit()
	for part: Dictionary in kit.parts:
		var mi := _mesh(part.mesh, _post_mat(String(part.set)), Vector3.ZERO)
		mi.name = String(part.name)
	_coal_mat = StandardMaterial3D.new()
	_coal_mat.emission_enabled = true
	_coal_mat.emission = Color(1.0, 0.36, 0.08)
	_coal_mat.emission_texture = Brazier.ember_mask()
	_coal_mat.uv1_triplanar = true
	_coal_mat.uv1_scale = Vector3.ONE * 6.0
	_coal_mat.albedo_color = Color(0.085, 0.075, 0.07)
	_coal_mat.roughness = 1.0
	if kit.coal != null:
		var ci := _mesh(kit.coal, _coal_mat, Vector3.ZERO)
		ci.name = "Coal"
		ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the brazier fire's flame and sparks at a coal's size (1 Dec, Luke: "the actual lamp particles remain unchanged": the sparks were
	# Vfx's 3.0-bright squares over the cage)
	_flame = Lamp.flame_card(Vector2(0.17, 0.27), 3.0, Lamp.CARD_OPEN)
	_flame.position = Vector3(0.62, 1.995, 0)
	add_child(_flame)
	_sparks = DressedProps.embers(0.05, 5, 0.4)
	_sparks.position = Vector3(0.62, 2.04, 0)
	add_child(_sparks)
	# a thin collider so the wanderer walks round it, not through
	var body := StaticBody3D.new()
	body.collision_layer = Layers.PROPS | Layers.SOLID
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.22
	shape.height = 2.3
	cs.shape = shape
	cs.position = Vector3(0, 1.15, 0)
	body.add_child(cs)
	add_child(body)


## The post's sets in the kit's night-readable masonry and iron: the West kit's iron is metallic (nothing in the night to reflect: it
## drew black) and its stone a night value, so at Hearthward's first fire the post stood as a black pillar on a black step (the opening
## shot looks straight at it; polish, 20 Nov).
func _post_mat(set_name: String) -> Material:
	if set_name == "iron":
		return OssKit.mat("iron")
	if set_name == "stone" or set_name == "ashlar" or set_name == "hewn":
		return OssKit.mat("stone")
	return Kit37.mat(set_name)


func _mesh(m: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.visibility_range_end = 70.0
	mi.add_to_group(Groups.CULL_SKIP)
	add_child(mi)
	return mi


## The shared meshes of ember_post.glb, read once: {parts: [{mesh, set, name}], coal: Mesh}.
static func _kit() -> Dictionary:
	if _kit_cache.is_empty():
		var out := {"parts": [], "coal": null}
		var ps := load("res://art/models/props/ember_post.glb") as PackedScene
		if ps != null:
			var root := ps.instantiate()
			for n in root.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				var nm := String(mi.name)
				if nm == "Flame":
					out.coal = mi.mesh
				elif nm.contains("__"):
					(out.parts as Array).append({"mesh": mi.mesh, "set": nm.get_slice("__", 1).get_slice(".", 0).get_slice("_", 0), "name": nm})
			root.free()
		_kit_cache = out
	return _kit_cache
