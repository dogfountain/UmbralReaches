extends RefCounted
## A small casket, lid thrown back, for a charm lying in the world (charm_pickup.gd): dark oak, brass straps and corners, a
## brass lock plate. Modelled in Blender (tools/blender/props_w2/chests.py, the Charm tier of art/models/props_w2/chests.glb,
## baked at 1K); its lid hinged at the back top edge. Local origin on the ground, front toward +z. About 0.6 m wide, 0.4 m
## tall closed; the open lid leans back behind it. The lid stays the root's last child.

const W2 := preload("res://core/world/props_w2/w2_models.gd")
const FILE := "chests.glb"
const OPEN := -1.83                    ## the lid thrown back about 105 degrees


static func build(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Chest"
	parent.add_child(root)
	var lid: MeshInstance3D = null
	for part: Dictionary in W2.parts(FILE):
		var nm := String(part.name)
		if not nm.begins_with("Charm"):
			continue
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = part.mesh
		mi.transform = part.xf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.ends_with("Lid"):
			lid = mi
		else:
			root.add_child(mi)
	if lid != null:
		root.add_child(lid)
		lid.rotation.x = OPEN
	return root


static func release() -> void:
	pass
