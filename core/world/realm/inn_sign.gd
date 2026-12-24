extends RefCounted
## An inn's sign (art/models/props/inn_sign.glb) hung so that it swings: the wall plate, the bracket, its scroll and the two eyelets stay on the
## wall, the board with its straps and links turns about the eyelets with the wind (sway.gd). (24 Dec: the whole model was one still batch, a
## heavy board on open rings that never stirred.) The model is one iron part, so what hangs is picked out of it by its connected pieces, once,
## as the place is built. Load by path (no class_name).

const Props := preload("res://core/world/realm/site_props.gd")
static var _cut: Array = []                 ## [mesh, material, hangs]


## Under `parent`, the bracket's root on the wall at `xf` (it may carry a scale). Returns the part that swings (its space: the model's).
static func hang(parent: Node3D, xf: Transform3D, far := 80.0) -> Sway:
	if _cut.is_empty():
		_split()
	var s := xf.basis.get_scale().x
	var sw := Sway.hang(parent, xf.origin, xf.basis.get_euler().y, 0.028, 2.3 * sqrt(s), 0.85)
	sw.hinge = true
	sw.name = "InnSign"
	for c: Array in _cut:
		var mi := MeshInstance3D.new()
		mi.mesh = c[0]
		mi.material_override = c[1]
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = far * 0.1
		if c[2]:
			sw.add_child(mi)
			mi.scale = Vector3.ONE * s
		else:
			mi.name = "InnSignBracket"
			parent.add_child(mi)
			mi.global_transform = xf
	return sw


static func _split() -> void:
	for p: Dictionary in Props.parts("inn_sign"):
		var src := p.mesh as ArrayMesh
		if src == null:
			continue
		var arr := src.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var at := {}
		var of := PackedInt32Array()
		of.resize(vs.size())
		var up: Array[int] = []
		for i in vs.size():
			var k := Vector3i((vs[i] * 2000.0).round())
			if not at.has(k):
				at[k] = up.size()
				up.append(up.size())
			of[i] = at[k]
		for t in range(0, ix.size(), 3):
			var a := _root(up, of[ix[t]])
			up[_root(up, of[ix[t + 1]])] = a
			up[_root(up, of[ix[t + 2]])] = a
		var top := {}                          # piece -> its highest point, and how near the wall it comes
		var wall := {}
		for i in vs.size():
			var r := _root(up, of[i])
			top[r] = maxf(top.get(r, -INF), vs[i].y)
			wall[r] = maxf(wall.get(r, -INF), vs[i].z)
		for hangs: bool in [false, true]:
			var keep := PackedInt32Array()
			for t in range(0, ix.size(), 3):
				var r := _root(up, of[ix[t]])
				if (float(top[r]) < -0.012 and float(wall[r]) < -0.48) == hangs:
					keep.append_array([ix[t], ix[t + 1], ix[t + 2]])
			if keep.is_empty():
				continue
			var st := SurfaceTool.new()
			var part := arr.duplicate()
			part[Mesh.ARRAY_INDEX] = keep
			st.create_from_arrays(part, Mesh.PRIMITIVE_TRIANGLES)
			st.optimize_indices_for_cache()
			_cut.append([st.commit(), p.mat, hangs])


static func _root(up: Array[int], i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]
		i = up[i]
	return i
