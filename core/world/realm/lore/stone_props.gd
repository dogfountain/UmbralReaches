extends RefCounted
## The lore stones as in-house models (tools/blender/props_stones.py -> art/models/props/lore_*.glb): waystone, stele,
## headstones, cairn, lectern, tablet, and the lore kit's other built pieces (tools/blender/lore_props.py -> lore_*.glb: the rough
## headstone, grave kerbs, tufts, rune stone, lectern book, saints and plinths, carts and wheel, scarecrow, lamp posts, bench, fence,
## dry-stone wall pieces, field stones, rubble). Each glb is a set of mesh nodes named `<Part>__<set>` (stone / ashlar / timber /
## iron), a convex hull (`-convcolonly`, imported as a StaticBody3D) and empties `TextPoint` (where the inscription
## sits; local -Z is outward) and `DoorPoint`. Models are small and numerous, so LoreKit batches them: one
## MultiMesh per (model, set) per area cell, never a node per stone. No class_name: preload by path.

const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")
const DIR := "res://art/models/props/"

static var _info := {}


static func release() -> void:
	_info.clear()


## The finer PBR material of a set for small props (west_marches_kit.prop_mat). The lantern's glass sets (lore_lamp_post_*.glb, whose
## Blender material is `lamp_glass`): `lampglass` is the kit's own lit glass (LitGlass), `darkglass` the unlit kit glass.
static func mat(set_name: String) -> Material:
	if set_name == "lampglass":
		return LitGlass.mat("lamp")
	if set_name == "darkglass":
		return OssKit.mat("dark")
	return WestKit.prop_mat(set_name)


## {parts: [{set, mesh, name}], points: PackedVector3Array (convex hull), text: Vector3, door: Vector3 (INF if none)}
static func info(file: String) -> Dictionary:
	if _info.has(file):
		return _info[file]
	var d := {"parts": [], "points": PackedVector3Array(), "text": Vector3.ZERO, "door": Vector3.INF}
	var ps := load(DIR + file) as PackedScene
	if ps == null:
		push_error("StoneProps: no " + file)
		_info[file] = d
		return d
	var root := ps.instantiate() as Node3D
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var bits := String(mi.name).split("__")
		if bits.size() >= 2 and mi.mesh != null:
			(d.parts as Array).append({"set": bits[bits.size() - 1], "mesh": mi.mesh, "name": bits[0]})
	var weather := preload("res://core/world/realm/prop_weather.gd")      # contact dirt, dark undersides, moss on the tops (vertex colour, built once)
	var foot: float = weather.foot_y((d.parts as Array).map(func(q: Dictionary) -> Mesh: return q.mesh))
	for q: Dictionary in (d.parts as Array):
		q.mesh = weather.bake(q.mesh as Mesh, foot)
		if String(q.set) == "cloth" and file != "banner_cloth.glb":      # (the rooms' wall hangings come this way: no wind indoors)
			q.mesh = preload("res://core/world/reactive/cloth_free.gd").bake(file, q.mesh as Mesh)
	for n in root.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape is ConvexPolygonShape3D:
			d.points = (cs.shape as ConvexPolygonShape3D).points
	var tp := root.find_child("TextPoint", true, false) as Node3D
	if tp != null:
		d.text = tp.position
	var dp := root.find_child("DoorPoint", true, false) as Node3D
	if dp != null:
		d.door = dp.position
	root.free()
	_info[file] = d
	return d


## Dress an instanced glb in place (a standalone model): each `<Part>__<set>` mesh gets its set's material.
static func dress(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var bits := String(mi.name).split("__")
		if bits.size() >= 2:
			mi.material_override = mat(bits[bits.size() - 1])
