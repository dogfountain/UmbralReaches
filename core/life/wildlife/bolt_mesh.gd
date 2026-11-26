extends RefCounted
## The cloud-to-ground bolt's mesh (split out of weather.gd): a jagged main path with a few side branches, built as camera-facing
## ribbons in world space and pulled toward the camera by k (the same directions, so it looks the same). Static; load by path.


## The bolt from `top` to `ground` seen from cp, vertices relative to cp scaled by k (SKY_R / distance).
static func bolt(r: RandomNumberGenerator, cp: Vector3, ground: Vector3, top: Vector3, k: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := path(r, top, ground, 26, 0.09)
	ribbon(st, cp, main, k, 9.0, 1.0)
	for b in r.randi_range(2, 4):
		var i := r.randi_range(4, main.size() - 8)
		var from: Vector3 = main[i]
		var side := Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized()
		var ln := (top.y - ground.y) * r.randf_range(0.15, 0.35)
		var to := from + side * ln * 0.8 + Vector3(0, -ln, 0)
		ribbon(st, cp, path(r, from, to, 10, 0.12), k, 5.0, 0.55)
	return st.commit()


static func path(r: RandomNumberGenerator, a: Vector3, b: Vector3, n: int, jag: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ln := a.distance_to(b)
	var o := Vector3.ZERO
	for i in n + 1:
		var t := float(i) / float(n)
		if i > 0 and i < n:
			o += Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 0.3), r.randf_range(-1, 1)) * ln * jag / sqrt(float(n))
			o *= 0.85
		out.append(a.lerp(b, t) + (o if i < n else Vector3.ZERO))
	return out


## Camera-facing ribbon through world points; vertices relative to cp, scaled by k (UV.x 0..1 across,
## UV.y 0 top .. 1 bottom, COLOR.a = strength).
static func ribbon(st: SurfaceTool, cp: Vector3, pts: PackedVector3Array, k: float, width: float, strength: float) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var along := (b - a).normalized()
		var view := ((a + b) * 0.5 - cp).normalized()
		var side := along.cross(view).normalized() * width * 0.5
		var va := [(a - side - cp) * k, (a + side - cp) * k, (b + side - cp) * k, (b - side - cp) * k]
		var ty := float(i) / float(pts.size() - 1)
		var ty2 := float(i + 1) / float(pts.size() - 1)
		var uvs := [Vector2(0, ty), Vector2(1, ty), Vector2(1, ty2), Vector2(0, ty2)]
		var col := Color(1, 1, 1, strength)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(uvs[idx])
			st.add_vertex(va[idx])
