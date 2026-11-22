extends RefCounted
## (No class_name: const BellMesh := preload("res://core/world/realm/bell_mesh.gd").)


## A bell (lathe), for the belfry.
static func mesh() -> ArrayMesh:
	var prof := [Vector2(0.0, 1.25), Vector2(0.16, 1.24), Vector2(0.3, 1.16), Vector2(0.36, 1.0), Vector2(0.4, 0.7),
		Vector2(0.48, 0.35), Vector2(0.62, 0.1), Vector2(0.66, 0.0), Vector2(0.58, 0.02), Vector2(0.44, 0.3),
		Vector2(0.34, 0.68), Vector2(0.28, 1.0), Vector2(0.0, 1.06)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 18
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		for j in prof.size() - 1:
			var p0: Vector2 = prof[j]
			var p1: Vector2 = prof[j + 1]
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			for v: Vector3 in [v00, v10, v11, v00, v11, v01]:
				st.set_uv(Vector2(float(i) / sides, v.y))
				st.set_color(Color(1, 1, 1, 1))
				st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
