extends Interactable
## Encounters: a bounty notice nailed to a stake by an elite's haunt, or the bounty board at the
## Crossing's foot that carries all of them. [E] reads it in the encounters reader; on the board
## each press turns to the next notice (the first page is the tally: who is at large, who ended).
## The post and the board are Blender models (tools/blender/easy/bounty_post.py, art/models/props_w2/bounty_post.glb); an ember glint until read.

const W2 := preload("res://core/world/props_w2/w2_models.gd")

var director: Node                ## the encounters director (reads the notes and their status)
var elite_id := ""                ## "" = the board (every notice)
var page := 0
var _glint: MeshInstance3D

static var _glint_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)
	set_meta("site", "enc_bounty")
	var board := elite_id == ""
	var model := W2.place(self, "bounty_post.glb", Transform3D.IDENTITY, {"name": "Post", "keep": "BountyBoard" if board else "BountyPost", "lod": [40.0, 100.0], "far": 100.0})
	if model != null:
		model.transform = Transform3D.IDENTITY          # (place() takes a world transform: the model stands in this node's own frame)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.5 if board else 0.3, 2.0, 0.25)
	cs.shape = bs
	cs.position = Vector3(0, 1.0, 0)
	body.add_child(cs)
	add_child(body)
	_glint = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	_glint.mesh = q
	if _glint_mat == null:
		_glint_mat = StandardMaterial3D.new()
		_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glint_mat.albedo_texture = Vfx.dot()
		_glint_mat.albedo_color = Color(1.4, 0.7, 0.3)
	_glint.material_override = _glint_mat
	_glint.position = Vector3(0, 2.15 if board else 1.75, 0.0)
	_glint.visibility_range_end = 26.0
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glint)


func can_interact() -> bool:
	return director != null


func interact_text() -> String:
	var key := Interactable.prompt_key()
	if elite_id == "":
		return "[%s]  Read the bounty board" % key if page == 0 else "[%s]  Next notice" % key
	return "[%s]  Read the bounty notice" % key


func interact(_by: Node) -> void:
	if director == null:
		return
	if _glint:
		_glint.queue_free()
		_glint = null
	page = director.call("read_post", self, page)
