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
const BOUQUETS := 6                     ## different bunches of flowers

var kind := "ash_bloom"
var rng_seed := 0
var ground_up := Vector3.UP             ## the ground's normal under it (gather.gd): the ash lies along it
var shared := {}                        ## the meshes the night's nodes share (gather.gd hands every node the same one)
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
		# (lying with the slope: level, its downhill foot hung up to 0.3 m over the grass)
		rock.basis = Basis(Quaternion(Vector3.UP, ground_up)) * Basis(Vector3.UP, rng.randf() * TAU)
		rock.visibility_range_end = 130.0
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
		var seams := MeshInstance3D.new()
		seams.name = "Seams"
		seams.mesh = _seams(rock.mesh)
		seams.material_override = _mat("vein", func() -> Material:
			var m := ProcMesh.glow_mat(Color(0.75, 0.24, 0.1))
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m)
		seams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seams.visibility_range_end = 70.0
		rock.add_child(seams)
	else:
		# a pale ring of ash on the ground, where something burned, lying along the slope
		var ring := ProcMesh.mesh(_vis, "AshRing", _shared("ring", func() -> Mesh: return ProcMesh.cyl(0.7, 0.7, 0.01, 16)), _mat("ash", func() -> Material:
			var m := ProcMesh.glow_mat(Color(0.5, 0.46, 0.62, 0.35))
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			return m), ground_up * 0.03, Vector3.ZERO, false)
		ring.quaternion = Quaternion(Vector3.UP, ground_up)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var v := posmod(rng_seed, BOUQUETS)
		var turn := rng.randf() * TAU
		for part: MeshInstance3D in _shared("bouquet%d" % v, _bouquet.bind(v)):
			var mine := part.duplicate() as MeshInstance3D
			mine.rotation.y = turn
			_vis.add_child(mine)
		for c: Node in _vis.get_children():
			(c as GeometryInstance3D).visibility_range_end = 70.0
	var col: Color = (KINDS.get(kind, KINDS.ash_bloom) as Dictionary).color
	var motes := Vfx.emitter(Color(col.r * 1.6, col.g * 1.6, col.b * 1.6), {"count": 10, "life": 2.2, "speed": Vector2(0.1, 0.3), "size": 0.035, "gravity": -0.25, "radius": 0.45})
	motes.position = Vector3(0, 0.6, 0)
	motes.name = "Motes"
	motes.visibility_range_end = 22.0
	_vis.add_child(motes)
	motes.emitting = true


## What the night's nodes share (`shared`, gather.gd's): made by the first that asks.
func _shared(key: String, make: Callable) -> Variant:
	if not shared.has(key):
		shared[key] = make.call()
	return shared[key]


## Nine flowers on their stems, merged to two meshes (19 pieces a node cost ~750 draws in range): one of BOUQUETS, each worn
## by many nodes. The stems go on 15 cm under the middle's height, so on the steepest ground a bloom takes they all stand in it.
func _bouquet(v: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = v
	var stem := _mat("stem", func() -> Material: return ProcMesh.std_mat(Color(0.18, 0.22, 0.2), 0.9))
	var petal := _mat("petal", func() -> Material: return ProcMesh.glow_mat(Color(1.5, 1.42, 1.8)))
	var at := Node3D.new()
	add_child(at)
	for i in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.05, 0.4)
		var h := rng.randf_range(0.5, 0.95)          # above the meadow grass
		var foot := Vector3(cos(a) * r, -0.15, sin(a) * r)
		ProcMesh.mesh(at, "Stem%d" % i, ProcMesh.cyl(0.008, 0.012, h + 0.15, 4), stem, foot + Vector3(0, (h + 0.15) * 0.5, 0), Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), false)
		var f := ProcMesh.mesh(at, "Bloom%d" % i, ProcMesh.sphere(0.07, 0.08, 6, 3), petal, foot + Vector3(0, h + 0.15, 0), Vector3.ZERO, false)
		f.scale = Vector3(1.4, 0.6, 1.4)
	MeshMerge.merge_children(at)
	var out: Array = at.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and not c.is_queued_for_deletion())
	for c: Node in out:
		at.remove_child(c)
	at.queue_free()
	return out


## The ore in a boulder's faces: SEAMS cracks of dull red, each a ribbon laid on the stone point by point (a ray from outside
## to the boulder's heart), so it follows every facet. Made once for each of the kit's few boulder shapes and kept on the mesh.
## (They were three sticks set on an ellipse, and nearly all of them ended up inside the rock.)
const SEAMS := 7

static func _seams(rock: Mesh) -> Mesh:
	if rock.has_meta(&"seams"):
		return rock.get_meta(&"seams")
	var body := rock.generate_triangle_mesh()
	var box := rock.get_aabb()
	var mid := box.get_center()
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEAMS if body != null else 0:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(SEAMS)
		var h := rng.randf_range(0.2, 0.4) * box.end.y
		var lean := rng.randf_range(-0.09, 0.09)
		var pts: Array = []                                # [point, normal] up the face
		for k in 9:
			a += lean + rng.randf_range(-0.07, 0.07)
			h += rng.randf_range(0.03, 0.08) * box.end.y
			var out := Vector3(cos(a), 0.0, sin(a))
			var hit := body.intersect_ray(Vector3(mid.x, h, mid.z) + out * 4.0, -out)
			if not hit.is_empty():
				pts.append([hit.position, (hit.normal as Vector3) * signf((hit.normal as Vector3).dot(out))])
		var q: Array[Vector3] = []                         # two edge points a step
		for k in pts.size():
			var on: Vector3 = pts[k][0] + pts[k][1] * 0.012
			var run: Vector3 = pts[mini(k + 1, pts.size() - 1)][0] - pts[maxi(k - 1, 0)][0]
			var side := run.cross(pts[k][1]).normalized() * 0.024 * sin(PI * (float(k) + 0.5) / float(pts.size()))       # thin at both ends
			q.append_array([on - side, on + side])
		for k in range(1, pts.size()):
			if (pts[k - 1][0] as Vector3).distance_to(pts[k][0]) > 0.3:
				continue                                   # over an overhang: the crack breaks there
			for v: int in [-2, -1, 0, 0, -1, 1]:
				st.set_normal(pts[k][1])
				st.add_vertex(q[k * 2 + v])
	var made := st.commit()
	rock.set_meta(&"seams", made)
	return made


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
	var n := 1 + (1 if randf() < 0.5 else 0) + (1 if Vows.has("hand") else 0)       # Scavenger's Hand: one more of what you gather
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
