extends Interactable
const CueBank := preload("res://core/audio/cue_bank.gd")
## A chest left in one of the valley's places (r31 world pass, core/world/realm/realm_pois.gd).
## Open it with E: the lid swings up, a warm breath of motes, and what it holds goes in the satchel.
## Each chest opens once per save (Travel.system_state("world_pois").chests[chest_id]); an opened
## chest stays open, empty, on the next night. No class_name: preload by path.
##
## Loot (coordinated with the equipment pass, core/items):
##   - `loot`: ItemDB ids -> amount. Ids ItemDB does not know are skipped (so a table can name items
##     another system adds later without breaking).
##   - grave ash pays ItemDB.scaled_ash(n, "chest") of the table's n (30 Nov, the systems pass: chests paid their tables' ash in full).
##   - gear: the Gear runtime (group "gear", core/items/gear_runtime.gd) decides the piece with
##     `roll_chest(tier, chest_id) -> Dictionary` (its sources are LootDB.CHEST_SRC; this file's own GEAR_SRC fallback, which
##     disagreed with it on the reliquary and was never reached, went on 30 Nov). The piece is laid as a shaft of light in front
##     of the chest.
## Tiers: "wood" (a burner's box), "iron" (iron-banded), "reliquary" (a stone ossuary chest): Blender models
## (tools/blender/props_w2/chests.py), dressed with the weather (w2_models.gd).

const W2 := preload("res://core/world/props_w2/w2_models.gd")
const FILE := "chests.glb"
## tier -> [width, body height, depth, lid rise] (metres, before `big`): the models' own sizes (chests.py DIMS)
const DIMS := {"wood": [0.95, 0.5, 0.6, 0.16], "iron": [1.05, 0.56, 0.64, 0.2], "reliquary": [1.2, 0.6, 0.7, 0.24]}
const SID := "world_pois"
const GROUP := "loot_chest"
const TIER_NAME := {"wood": "the box", "iron": "the chest", "reliquary": "the reliquary chest"}

var chest_id := ""
var tier := "wood"
var loot := {}                          ## ItemDB id -> amount
var big := 1.0                          ## its size over the tier's own (scale_pilot.gd: a chest on the pilot's ground is a bigger prop)

var _lid: Node3D
var _motes: GPUParticles3D
var _opened := false
var _t := 0.0


static func state() -> Dictionary:
	var st := Travel.system_state(SID)
	if not (st.get("chests") is Dictionary):
		st["chests"] = {}
	return st


static func is_opened(id: String) -> bool:
	return (state().chests as Dictionary).has(id)


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)
	add_to_group(GROUP)
	set_meta("chest_id", chest_id)
	set_meta("tier", tier)
	_build()
	_opened = is_opened(chest_id)
	if _opened:
		_lid.rotation.x = -1.95
		_motes.emitting = false


func _build() -> void:
	var d: Array = DIMS.get(tier, DIMS.wood)
	var size := Vector3(float(d[0]), float(d[1]), float(d[2])) * big
	var lh := float(d[3]) * big
	var vis := Node3D.new()
	vis.name = "Vis"
	add_child(vis)
	vis.scale = Vector3.ONE * big
	# the tier's model (tools/blender/props_w2/chests.py: chests.glb, <Tier>Body and <Tier>Lid, baked at 1K): the lid's origin is
	# its hinge on the back top edge, so it swings up and back about X (closed 0, open -1.95)
	var cap := String(tier).capitalize()
	for part: Dictionary in W2.parts(FILE):
		var nm := String(part.name)
		if not nm.begins_with(cap):
			continue
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = part.mesh
		mi.transform = part.xf
		vis.add_child(mi)
		if nm.ends_with("Lid"):
			_lid = mi
	if _lid == null:                                    # (no model: an empty hinge, so the open flow still runs)
		_lid = Node3D.new()
		_lid.name = "Lid"
		vis.add_child(_lid)
	_lid.rotation.x = 0.0
	_motes = Vfx.emitter(Color(1.5, 0.95, 0.45), {"count": 8, "life": 1.8, "speed": Vector2(0.05, 0.2), "size": 0.025, "gravity": -0.25, "radius": 0.4, "swirl": 0.8})
	_motes.position = Vector3(0, size.y + 0.1, 0)
	add_child(_motes)
	_motes.emitting = true
	# collision: a box you can stand on (it is furniture, not a ghost)
	var sb := StaticBody3D.new()
	sb.name = "ChestBody"
	sb.collision_layer = Layers.PROPS | Layers.SOLID
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(size.x, size.y + lh, size.z)
	cs.shape = bx
	cs.position = Vector3(0, (size.y + lh) * 0.5, 0)
	sb.add_child(cs)
	add_child(sb)


func can_interact() -> bool:
	return not _opened


func interact_text() -> String:
	return "[%s]  Open %s" % [Interactable.prompt_key(), TIER_NAME.get(tier, "the chest")]


func interact_feel() -> StringName:
	return &"use"


func interact(_by: Node) -> void:
	open()


## Open it (also called by tests): give the loot once, save soon, swing the lid.
func open() -> Array[String]:
	var got: Array[String] = []
	if _opened:
		return got
	_opened = true
	(state().chests as Dictionary)[chest_id] = true
	for id: String in loot:
		if not ItemDB.DEFS.has(id):
			continue
		var n := int(loot[id])
		if id == "grave_ash":
			n = ItemDB.scaled_ash(n, "chest")
		Travel.give(id, n, false, false)
		got.append("%s%s" % [String(ItemDB.def(id).name), (" x%d" % n) if n > 1 else ""])
	var piece := _gear_piece()
	Travel.save_soon()
	# the toast names what entered the bag; the piece is the bag on the ground, which carries its own name
	var told := ", ".join(got) if not got.is_empty() else ("what it held is in the bag" if not piece.is_empty() else "empty, long since")
	Events.toast.emit("Opened %s: %s." % [TIER_NAME.get(tier, "the chest"), told])
	if is_inside_tree():
		Sfx.chime("loot", global_position, -8.0)      # its own chime (WX-16)
		CueBank.play_at("chest_open", global_position + Vector3.UP * 0.4, 0.0)       # the lid's creak, the knock, a glint of bell
		var tw := create_tween()
		tw.tween_property(_lid, "rotation:x", -1.95, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_motes.amount_ratio = 1.0
		Vfx.burst(global_position + _motes.position, Color(1.8, 1.1, 0.5), {"count": 28, "life": 1.2, "speed": Vector2(0.4, 1.4), "size": 0.03, "gravity": -0.6, "radius": 0.3})
		get_tree().create_timer(2.5, true, true).timeout.connect(func() -> void:
			if is_instance_valid(_motes):
				_motes.emitting = false)
	return got


func _gear_piece() -> Dictionary:
	if not is_inside_tree():
		return {}
	var gear := get_tree().get_first_node_in_group("gear")
	if gear == null:
		return {}
	var piece: Dictionary = {}
	if gear.has_method("roll_chest"):
		piece = gear.call("roll_chest", tier, chest_id)
	if piece.is_empty():
		return {}
	if gear.has_method("drop_at"):
		Phys.at_tick(_lay.bind(gear, piece))               # (E is pressed outside the physics window: the spot's rays wait a tick for it)
	return piece


func _lay(gear: Node, piece: Dictionary) -> void:
	gear.call("drop_at", piece, _bag_spot())


## Where the bag lands: BAG_THROW in front of the chest, or short of whatever stands closer (a tomb's coffin, a tower's parapet), on the
## floor there; in the open chest itself when there is no room for it, or no floor within BAG_FALL (the head of a stair, a cairn's top).
const BAG_THROW := 1.3
const BAG_FALL := 1.0
const BAG_R := 0.3
func _bag_spot() -> Vector3:
	var d: Array = DIMS.get(tier, DIMS.wood)
	var inside := global_position + Vector3.UP * float(d[1]) * big
	var space := Phys.space(self)
	if space == null:
		return inside
	var skip: Array[RID] = [($ChestBody as StaticBody3D).get_rid()]
	var from := global_position + Vector3.UP * 0.35
	var ahead := global_basis.z.normalized()
	var reach := BAG_THROW
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * (BAG_THROW + BAG_R), Layers.WORLD | Layers.PROPS, skip))
	if not wall.is_empty():
		reach = from.distance_to(wall.position) - BAG_R
	if reach < float(d[2]) * big * 0.5 + BAG_R:
		return inside
	var over := from + ahead * reach
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * (0.35 + BAG_FALL), Layers.WORLD | Layers.PROPS, skip))
	return inside if floor_hit.is_empty() else floor_hit.position as Vector3
