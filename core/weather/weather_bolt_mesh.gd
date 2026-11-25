extends RefCounted
## THE LIGHTNING'S MESHES (weather_bolts.gd): a forked bolt built as camera-facing ribbons (a main stroke, three to five branches, each
## with its twigs) into a slot's own ArrayMesh, a ribbon through any points (a meteor's trail), and the scorch ring's texture. Static.

const SKY_R := 60.0


# --- the bolt's mesh (static) ------------------------------------------------------------------------------------------------

## Builds a bolt INTO `into` (a slot's own mesh, its surfaces replaced: no new mesh per strike), seeded.
static func bolt(seed_v: int, cp: Vector3, ground: Vector3, top: Vector3, dist: float, real: bool, into: ArrayMesh) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var k := 1.0 if real else SKY_R / dist
	var wd := clampf(dist * 0.02, 1.6, 13.0)
	var st := Packed.new()
	var main := _path(r, top, ground, 30, 0.085)
	st.ribbon(cp, main, k, wd, 1.0, 0.0)
	var nb := r.randi_range(3, 5)
	for b in nb:
		var i := r.randi_range(5, main.size() - 9)
		var from: Vector3 = main[i]
		var side := Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized()
		var ln := (top.y - ground.y) * r.randf_range(0.15, 0.38)
		var to := from + side * ln * 0.8 + Vector3(0, -ln, 0)
		var bp := _path(r, from, to, 12, 0.12)
		st.ribbon(cp, bp, k, wd * 0.55, 0.6, 0.5)
		# twigs off the branch
		for t in r.randi_range(1, 2):
			var j := r.randi_range(3, bp.size() - 4)
			var f2: Vector3 = bp[j]
			var to2 := f2 + Vector3(r.randf_range(-1, 1), -r.randf_range(0.4, 1.0), r.randf_range(-1, 1)).normalized() * ln * 0.3
			st.ribbon(cp, _path(r, f2, to2, 6, 0.15), k, wd * 0.3, 0.4, 1.0)
	into.clear_surfaces()
	st.commit(into)


## The bolt's ribbons as packed arrays (a SurfaceTool call per vertex, ~800 of them a strike, was a visible frame on the strikes of a
## tornado's storm): the same vertices, colours and UVs, written straight into the arrays of one surface.
class Packed extends RefCounted:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()

	func ribbon(cp: Vector3, pts: PackedVector3Array, k: float, width: float, strength: float, depth: float) -> void:
		var n := pts.size() - 1
		var col := Color(depth, 0.0, 0.0, strength)
		for i in n:
			var a := pts[i]
			var b := pts[i + 1]
			var along := (b - a).normalized()
			var view := ((a + b) * 0.5 - cp).normalized()
			var side := along.cross(view).normalized() * width * 0.5
			var v0 := (a - side - cp) * k
			var v1 := (a + side - cp) * k
			var v2 := (b + side - cp) * k
			var v3 := (b - side - cp) * k
			var ty := float(i) / float(n)
			var ty2 := float(i + 1) / float(n)
			v.append(v0); v.append(v1); v.append(v2); v.append(v0); v.append(v2); v.append(v3)
			u.append(Vector2(0, ty)); u.append(Vector2(1, ty)); u.append(Vector2(1, ty2)); u.append(Vector2(0, ty)); u.append(Vector2(1, ty2)); u.append(Vector2(0, ty2))
			c.append(col); c.append(col); c.append(col); c.append(col); c.append(col); c.append(col)

	func commit(into: ArrayMesh) -> void:
		if v.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = u
		into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func _path(r: RandomNumberGenerator, a: Vector3, b: Vector3, n: int, jag: float) -> PackedVector3Array:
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


## Camera-facing ribbon through world points, relative to cp and scaled about it by k. COLOR: r = depth (0 main .. 1 twig), a = strength.
static func ribbon(st: SurfaceTool, cp: Vector3, pts: PackedVector3Array, k: float, width: float, strength: float, depth: float) -> void:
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
		var col := Color(depth, 0.0, 0.0, strength)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(uvs[idx])
			st.add_vertex(va[idx])


## A scorch: a dark ring with a soft heart (one 64 px texture shared by every mark).
static func ring_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var core := clampf(1.0 - r, 0.0, 1.0)
			var ring := exp(-pow((r - 0.62) * 5.0, 2.0))
			var a := clampf(core * 0.6 + ring * 0.6, 0.0, 1.0) * smoothstep(1.0, 0.82, r)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


