@tool
extends EditorScenePostImport
## A prop GLB's hand-made far LOD folded into its drawn mesh (14 Dec, the scan barrel: tools/blender/polyhaven/ph_props.py).
## The file holds the far mesh as a node `<name>-lod1-e<mm>` beside the drawn `<name>__<set>`. Here its vertices are appended
## to the drawn mesh's and its triangles become that surface's LOD at an error of <mm> millimetres (the way rock_kit.gd joins
## the rock library's LODs), and the node is removed: every reader of the scene finds one mesh as before, and a MultiMesh of
## them a few metres off draws the far one. The importer's own LODs of the drawn mesh are dropped (a collapse breaks the
## scan's hoops long before it is cheap).
## Set as `import_script/path` in the GLB's .import: art/models/props/barrel.glb, barrel_tipped.glb.


func _post_import(scene: Node) -> Object:
	for n in scene.find_children("*-lod1-e*", "MeshInstance3D", true, false):
		var far := n as MeshInstance3D
		var stem := String(far.name).get_slice("-lod1-e", 0)
		var err := String(far.name).get_slice("-lod1-e", 1).to_float() * 0.001
		for m in scene.find_children(stem + "__*", "MeshInstance3D", true, false):
			var near := m as MeshInstance3D
			near.mesh = _fold(near.mesh as ArrayMesh, far.mesh as ArrayMesh, err)
		far.get_parent().remove_child(far)
		far.free()
	return scene


static func _fold(a: ArrayMesh, b: ArrayMesh, err: float) -> ArrayMesh:
	var aa := a.surface_get_arrays(0)
	var ba := b.surface_get_arrays(0)
	var n := (aa[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if (aa[k] == null) != (ba[k] == null):
			push_error("prop_lod_fold: %s and its far LOD carry different vertex channels (%d): left unfolded" % [a.resource_name, k])
			return a
	var pos := aa[Mesh.ARRAY_VERTEX] as PackedVector3Array
	pos.append_array(ba[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	aa[Mesh.ARRAY_VERTEX] = pos
	var nrm := aa[Mesh.ARRAY_NORMAL] as PackedVector3Array
	nrm.append_array(ba[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	aa[Mesh.ARRAY_NORMAL] = nrm
	var uv := aa[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	uv.append_array(ba[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
	aa[Mesh.ARRAY_TEX_UV] = uv
	if aa[Mesh.ARRAY_TANGENT] != null:
		var tan := aa[Mesh.ARRAY_TANGENT] as PackedFloat32Array
		tan.append_array(ba[Mesh.ARRAY_TANGENT] as PackedFloat32Array)
		aa[Mesh.ARRAY_TANGENT] = tan
	if aa[Mesh.ARRAY_COLOR] != null:
		var col := aa[Mesh.ARRAY_COLOR] as PackedColorArray
		col.append_array(ba[Mesh.ARRAY_COLOR] as PackedColorArray)
		aa[Mesh.ARRAY_COLOR] = col
	var far_idx := ba[Mesh.ARRAY_INDEX] as PackedInt32Array
	for i in far_idx.size():
		far_idx[i] += n
	var lods := {err: far_idx}
	var out := ArrayMesh.new()
	out.resource_name = a.resource_name
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, aa, [], lods, a.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.surface_set_name(0, a.surface_get_name(0))
	out.surface_set_material(0, a.surface_get_material(0))
	# the shadow pass: positions only, the same LOD
	var sa: Array = []
	sa.resize(Mesh.ARRAY_MAX)
	sa[Mesh.ARRAY_VERTEX] = pos
	sa[Mesh.ARRAY_INDEX] = aa[Mesh.ARRAY_INDEX]
	var shadow := ArrayMesh.new()
	shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa, [], lods)
	out.shadow_mesh = shadow
	return out
