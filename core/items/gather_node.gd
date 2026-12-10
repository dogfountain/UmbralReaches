extends Interactable
## A gathering node (r33, WoW's herb and ore nodes, set in the night): an ASH-BLOOM (pale flowers
## that open after dark where something burned) or a GRAVE-IRON stone (rust-red ore bleeding up
## through old graves). [E] gathers 1-2 of it (sometimes a little more), then it is spent for
## RESPAWN seconds. It is a map marker (group "map_marker", map_kind "gather") while it can be
## gathered. Placed by gather.gd; no class_name. Nothing here runs per frame.
##   state: Travel.system_state("gather") = {node name: Days.played() when it has grown back}  (9 Dec: nothing was kept,
##   so Quit and Continue grew every bloom and stone back at once)

const RockKit := preload("res://core/world/realm/rock_kit.gd")
const KINDS := {
	"ash_bloom": {"label": "Ash-bloom", "verb": "Gather", "color": Color(0.86, 0.84, 0.96), "bonus": ["ember_shard", 0.08]},
	"grave_iron": {"label": "Grave-iron", "verb": "Mine", "color": Color(0.85, 0.42, 0.3), "bonus": ["relic_fragment", 0.06]},
}
const MeshMerge := preload("res://core/util/mesh_merge.gd")
const LevelDB := preload("res://core/life/progression/level.gd")
const Days := preload("res://core/story/days.gd")
const RESPAWN := 300.0

var kind := "ash_bloom"
var rng_seed := 0
var _ready_to_take := true
var _vis: Node3D
var _body: StaticBody3D                 ## a grave-iron boulder's body (none for a bloom)
static var _mats: Dictionary = {}       ## shared by every node of the kind (one material, not one per bloom)


static func _mat(key: String, make: Callable) -> Material:
	if not _mats.has(key):
		_mats[key] = make.call()
	return _mats[key]


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)
	add_to_group("gather_node")
	var k: Dictionary = KINDS.get(kind, KINDS.ash_bloom)
	set_meta("map_kind", "gather")
	set_meta("map_label", String(k.label))
	set_meta("map_color", k.color)
	set_meta("gather_kind", kind)
	_build()
	_spent_for(float(Travel.system_state("gather").get(String(name), 0.0)) - Days.played())


func _build() -> void:
	_vis = Node3D.new()
	_vis.name = "Look"
	add_child(_vis)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	if kind == "grave_iron":
		# a basalt boulder from the rock kit (its strata, its buried skirt) and a few thin dull-red seams in its faces (map audit,
		# 18 Nov: an untextured black lozenge with four full-bright orange bars on it)
		var rock := MeshInstance3D.new()
		rock.name = "Rock"
		rock.mesh = RockKit.boulder(rng_seed, Vector3(1.5, 0.85, 1.3), "basalt")
		rock.rotation.y = rng.randf() * TAU
		_vis.add_child(rock)
		# (24 Nov, the placement audit: 47 grave-iron boulders, 1.5 x 0.85 m, the wanderer walked through) a body round the
		# boulder while it stands; mined, the stone is gone and so is its body (_set_ready)
		_body = StaticBody3D.new()
		_body.name = "RockBody"
		_body.collision_layer = Layers.WORLD
		_body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.62
		cy.height = 0.8
		cs.shape = cy
		cs.position = Vector3(0, 0.4, 0)
		_body.add_child(cs)
		add_child(_body)
		var vein := _mat("vein", func() -> Material: return ProcMesh.glow_mat(Color(0.75, 0.24, 0.1)))
		for i in 3:
			var a := rng.randf() * TAU
			var v := ProcMesh.mesh(_vis, "Vein%d" % i, ProcMesh.box(Vector3(0.025, 0.025, 0.42)), vein,
				Vector3(cos(a) * 0.62, 0.22 + rng.randf() * 0.25, sin(a) * 0.52), Vector3(rng.randf_range(-0.6, 0.6), a, 0), false)
			v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var stem := _mat("stem", func() -> Material: return ProcMesh.std_mat(Color(0.18, 0.22, 0.2), 0.9))
		var petal := _mat("petal", func() -> Material: return ProcMesh.glow_mat(Color(1.5, 1.42, 1.8)))
		# a pale ring of ash on the ground, where something burned
		var ash := _mat("ash", func() -> Material:
			var m := ProcMesh.glow_mat(Color(0.5, 0.46, 0.62, 0.35))
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			return m)
		var ring := ProcMesh.mesh(_vis, "AshRing", ProcMesh.cyl(0.7, 0.7, 0.01, 16), ash, Vector3(0, 0.03, 0), Vector3.ZERO, false)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in 9:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.05, 0.4)
			var h := rng.randf_range(0.5, 0.95)          # above the meadow grass
			var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
			ProcMesh.mesh(_vis, "Stem%d" % i, ProcMesh.cyl(0.008, 0.012, h, 4), stem, at + Vector3(0, h * 0.5, 0), Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), false)
			var f := ProcMesh.mesh(_vis, "Bloom%d" % i, ProcMesh.sphere(0.07, 0.08, 6, 3), petal, at + Vector3(0, h, 0), Vector3.ZERO, false)
			f.scale = Vector3(1.4, 0.6, 1.4)
	MeshMerge.merge_children(_vis)          # 19 meshes -> 3 draws (same pixels): ~40 nodes in range cost ~750 draws
	var col: Color = (KINDS.get(kind, KINDS.ash_bloom) as Dictionary).color
	var motes := Vfx.emitter(Color(col.r * 1.6, col.g * 1.6, col.b * 1.6), {"count": 10, "life": 2.2, "speed": Vector2(0.1, 0.3), "size": 0.035, "gravity": -0.25, "radius": 0.45})
	motes.position = Vector3(0, 0.6, 0)
	motes.name = "Motes"
	motes.visibility_range_end = 22.0
	_vis.add_child(motes)
	motes.emitting = true


func _set_ready(on: bool) -> void:
	_ready_to_take = on
	if _vis:
		_vis.visible = on
	if _body:
		_body.set_deferred("collision_layer", Layers.WORLD if on else 0)
	var sense := get_node_or_null("InteractSense") as Area3D
	if sense:
		sense.set_deferred("monitorable", on)       # a spent node takes no E
	if on:
		add_to_group("map_marker")
	elif is_in_group("map_marker"):
		remove_from_group("map_marker")


## Spent for `left` seconds of play from now (none left: it stands ready).
func _spent_for(left: float) -> void:
	_set_ready(left <= 0.0)
	if left > 0.0 and is_inside_tree():
		get_tree().create_timer(left, false, true).timeout.connect(func() -> void:
			if is_instance_valid(self):
				_set_ready(true))


func can_interact() -> bool:
	return _ready_to_take


func interact_text() -> String:
	var k: Dictionary = KINDS.get(kind, KINDS.ash_bloom)
	return "[%s]  %s %s" % [Interactable.prompt_key(), String(k.verb), String(k.label).to_lower()]


func interact_feel() -> StringName:
	return &"use"


func interact(_by: Node) -> void:
	gather()


## Take what the node holds (1-2, and now and then a little extra). Returns {id -> amount}.
func gather() -> Dictionary:
	if not _ready_to_take:
		return {}
	var got := {}
	var n := 1 + (1 if randf() < 0.5 else 0)
	Travel.give(kind, n, false)
	got[kind] = n
	var bonus: Array = (KINDS.get(kind, KINDS.ash_bloom) as Dictionary).bonus
	if randf() < float(bonus[1]):
		Travel.give(String(bonus[0]), 1, false)
		got[String(bonus[0])] = 1
	Travel.system_state("gather")[String(name)] = Days.played() + RESPAWN
	Travel.save_soon()
	if is_inside_tree():
		var h := get_tree().get_first_node_in_group("hearth")
		if h and h.has_method("give_memory"):
			h.call("give_memory", LevelDB.xp_for("gather"), "gather")     # (30 Nov: a const 5 against level.gd's table, 3)
		var col: Color = (KINDS.get(kind, KINDS.ash_bloom) as Dictionary).color
		Vfx.burst(global_position + Vector3(0, 0.3, 0), Color(col.r * 2.0, col.g * 2.0, col.b * 2.0), {"count": 18, "life": 0.7, "speed": Vector2(0.5, 1.5), "size": 0.03, "gravity": -0.8})
	_spent_for(RESPAWN)
	return got
