extends RefCounted
## WHAT HANGS FREE IN THE WORLD'S CLOTH. The Blender props' banners, awnings, washing, tents, hides and scarecrows' coats are all drawn with one
## cloth material, and all of it stood like board in a gale (24 Dec). When a model is first read (site_props.gd, stone_props.gd, at build
## time) `bake` writes how free each vertex is into its colour's alpha (the material never reads it): the shader moves it by that
## (cloth_free.gdshaderinc, which says what the four manners are). A rule depends on the place in the model alone, so the two faces of a
## cloth, its hem and a band sewn on it keep together. A merge keeps vertex colours, so a camp's tents or a yard's washing still are one draw.
## A panel of eight corners cannot belly: its long edges are halved first (`_fine`), each at its middle, so no seam opens.
## Also the code-built cloths: `linen` (washing and blankets on a line) and `flag` (sway.gd). Load by path (no class_name).

enum { AIR, WALL, ROOF, FLAG }
const VERSION := "free2"                  ## in the merged meshes' cache names: a changed rule is a changed mesh
const LINEN := "code_linen"               ## the washing's cloth as a prop's name: 1 m wide, 1 m long, its top edge on the origin, x 0..1
const FINE := {"camp_tent": 0.5, "camp_hides": 0.32, "camp_watch": 0.5}      ## m: the longest edge a bellying panel keeps
const RULED := ["banner_cloth", "market_stall_a", "market_stall_b", "market_stall_c", "camp_tent", "camp_hides", "camp_watch", "washing_line",
	"lore_scarecrow", "sig_scarecrow"]

static var _done := {}                    ## "file|mesh id" -> Mesh
static var _linen: ArrayMesh
static var _flags := {}                   ## size -> Mesh


static func code(how: int, q: float) -> float:
	var k := roundi(clampf(q, 0.0, 1.0) * 62.0)
	return 1.0 if k == 0 else 1.0 - float(how * 64 + k) / 255.0


## `mesh`, the cloth part of the model `file`, with its freedom laid in; itself where the model has no rule.
static func bake(file: String, mesh: Mesh) -> Mesh:
	file = file.get_file().get_basename()
	if not (file in RULED) or not (mesh is ArrayMesh):
		return mesh
	var key := "%s|%d" % [file, mesh.get_instance_id()]
	if _done.has(key):
		return _done[key]
	var src := mesh as ArrayMesh
	var out := ImporterMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		if src.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			return mesh
		if FINE.has(file):
			arr = _fine(arr, float(FINE[file]))
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		if arr[Mesh.ARRAY_COLOR] is PackedColorArray:
			cols = arr[Mesh.ARRAY_COLOR]
		if cols.size() != vs.size():
			cols.resize(vs.size())
			cols.fill(Color.WHITE)
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			var a := _rule(file, vs[i])
			var c := roundi((1.0 - a) * 255.0)
			@warning_ignore("integer_division")
			if c / 64 == ROOF and ns[i].y < 0.0:
				a = code(ROOF, float(c % 64) / 62.0 * 0.8)       # (a skin's underside lifts less: the two never meet but at their edges, where neither moves)
			cols[i].a = a
		arr[Mesh.ARRAY_COLOR] = cols
		var pack := src.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, src.surface_get_material(s), "", pack)
	if not file.begins_with("market_stall"):                    # (an awning's two sheets lie a finger apart: thinned each its own way, the under one came up through the other as it lifted)
		out.generate_lods(25.0, 60.0, [])
	var m := out.get_mesh()
	m.resource_name = "%s_%s" % [file, VERSION]
	_done[key] = m
	return m


static func _bell(t: float) -> float:
	return maxf(4.0 * t * (1.0 - t), 0.0) if t > 0.0 and t < 1.0 else 0.0


## How free the vertex at `v` of the model is (metres, the model's own frame: the models' boxes are in their Blender scripts).
static func _rule(file: String, v: Vector3) -> float:
	match file:
		"banner_cloth":                                                   # 1 x 1.04, hung from y 0, +z off the wall
			return code(WALL, clampf(-v.y / 1.04, 0.0, 1.0) * 0.86)
		"market_stall_a", "market_stall_b", "market_stall_c":             # the awning, y 3.05 at the back to 2.24 at the rail, its scallops below
			if v.z > 1.32 and v.y > 1.9:
				return code(AIR, clampf((2.24 - v.y) / 0.29, 0.0, 1.0) * 0.45)
			if v.y > 2.2:
				return code(ROOF, sqrt(_bell((v.z + 1.05) / 2.35) * maxf(1.0 - pow(v.x / 1.7, 2.0), 0.0)) * 0.95)
		"camp_tent":                                                      # two sloping panels, y 0.1 to 1.0 to 1.7, and a wing each side
			if absf(v.x) < 1.63 and v.y > 0.12:
				var t := (v.z + 1.1) / 1.0 if v.z < -0.1 else (v.z + 0.1) / 1.05
				return code(ROOF, sqrt(_bell(t) * maxf(1.0 - pow(v.x / 1.62, 2.0), 0.0)) * 0.95)
			if absf(v.x) >= 1.56:
				return code(AIR, sqrt(_bell((v.z - 0.94) / 0.97) * _bell(v.y / 1.68)) * 0.26)
		"camp_hides":                                                     # two hides laced in a frame
			var u := (absf(v.x + 0.41) if v.x < 0.02 else absf(v.x - 0.44)) / 0.39
			if v.z > 0.03:
				return code(AIR, sqrt(maxf(1.0 - u * u, 0.0) * _bell((v.y - 0.29) / 1.16)) * 0.27)
		"camp_watch":                                                     # the lookout's two roof cloths, y 5.4 at the eaves
			if v.y > 5.0:
				return code(ROOF, sqrt(_bell(absf(v.x) / 1.21) * maxf(1.0 - pow(v.z / 1.15, 2.0), 0.0)) * 0.9)
		"washing_line":                                                   # (its basket and what lies in it stand on the ground)
			if v.y > 1.05:
				return code(AIR, clampf((2.12 - v.y) / 1.02, 0.0, 1.0) * 0.72)
		"lore_scarecrow":                                                 # the coat's skirt and the sleeves' undersides
			if v.y < 1.72:
				return code(AIR, clampf((1.62 - v.y) / 0.45, 0.0, 1.0) * 0.32 if absf(v.x) > 0.36 else clampf((1.3 - v.y) / 0.82, 0.0, 1.0) * 0.58)
		"sig_scarecrow":
			if v.y < 1.95:
				return code(AIR, clampf((1.88 - v.y) / 0.2, 0.0, 1.0) * 0.18 if absf(v.x) > 0.37 else clampf((1.6 - v.y) / 0.75, 0.0, 1.0) * 0.56)
	return 1.0


## The arrays with every edge longer than `most` halved at its middle, again and again (a triangle by its longest edge first: a shared
## edge is halved from both sides at the same point).
static func _fine(arr: Array, most: float) -> Array:
	var st := SurfaceTool.new()
	st.create_from_arrays(arr, Mesh.PRIMITIVE_TRIANGLES)
	st.deindex()
	var flat := st.commit_to_arrays()
	var vs: PackedVector3Array = flat[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = flat[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = flat[Mesh.ARRAY_TEX_UV] if flat[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var co: PackedColorArray = flat[Mesh.ARRAY_COLOR] if flat[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var stack: Array = []
	for t in range(0, vs.size(), 3):
		var tri: Array = []
		for i in 3:
			tri.append([vs[t + i], ns[t + i], uv[t + i] if not uv.is_empty() else Vector2.ZERO, co[t + i] if not co.is_empty() else Color.WHITE])
		stack.append(tri)
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	while not stack.is_empty():
		var tri: Array = stack.pop_back()
		var k := -1
		var longest := most
		for i in 3:
			var l := (tri[i][0] as Vector3).distance_to(tri[(i + 1) % 3][0])
			if l > longest + 0.0005:
				longest = l
				k = i
		if k < 0:
			for p: Array in tri:
				out.set_normal(p[1])
				out.set_uv(p[2])
				out.set_color(p[3])
				out.add_vertex(p[0])
			continue
		var a: Array = tri[k]
		var b: Array = tri[(k + 1) % 3]
		var c: Array = tri[(k + 2) % 3]
		var m := [((a[0] as Vector3) + b[0]) * 0.5, ((a[1] as Vector3) + b[1]).normalized(), ((a[2] as Vector2) + b[2]) * 0.5, (a[3] as Color).lerp(b[3], 0.5)]
		stack.append([a, m, c])
		stack.append([m, b, c])
	out.index()
	out.generate_tangents()
	return out.commit_to_arrays()


## A sheet of `nx` x `ny` cells: `at` (u, v 0..1, v down) -> [place, colour with its freedom in the alpha]. One face a cell: the material shows both.
static func _sheet(nx: int, ny: int, at: Callable, size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ny + 1:
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			var p: Array = at.call(u, v)
			st.set_uv(Vector2(u * size.x, v * size.y) * 0.5)
			st.set_color(p[1])
			st.set_normal(Vector3.BACK)
			st.add_vertex(p[0])
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			for q: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(q)
	st.generate_normals()
	st.generate_tangents()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## A cloth pegged on a line: gathered a little at the pegs, its hem free and not quite straight.
static func linen() -> ArrayMesh:
	if _linen == null:
		_linen = _sheet(8, 8, func(u: float, v: float) -> Array:
			var fold := sin(u * TAU * 1.5 + 0.6) * 0.035 * (0.25 + 0.75 * v) + sin(u * TAU * 3.2) * 0.012
			var sag := 0.022 * sin(u * PI * 3.0) * sin(u * PI * 3.0) * (1.0 - v)
			var tone := (0.92 - 0.12 * v) * (1.0 if absf(v - 0.86) > 0.05 else 0.7) * (1.0 + 4.0 * fold)
			return [Vector3(0.5 + (u - 0.5) * (1.0 - 0.05 * v), -v * (0.985 + 0.015 * sin(u * 9.0)) - sag, fold), Color(tone * 0.9, tone * 0.84, tone * 0.73, code(AIR, v * 0.72))]
			, Vector2.ONE)
		_linen.resource_name = LINEN
	return _linen


## A flag `size` (m) held by its edge x 0, centred on the origin's height: a swallow-tail with a pale band and a frayed, sun-bleached fly.
static func flag(size: Vector2) -> ArrayMesh:
	if not _flags.has(size):
		_flags[size] = _sheet(14, 6, func(u: float, v: float) -> Array:
			var tail := 1.0 - 0.24 * (1.0 - absf(v * 2.0 - 1.0)) * smoothstep(0.35, 1.0, u)
			var tone := lerpf(0.62, 0.95, u) * (0.95 + 0.05 * sin(v * 21.0 + u * 5.0))
			var c := Color(0.62, 0.34, 0.27) if absf(v - 0.5) > 0.2 else Color(0.86, 0.78, 0.62)
			if u < 0.075:
				c = Color(0.42, 0.36, 0.3)                              # the sleeve it is laced to the pole by
			return [Vector3(u * size.x * tail, (0.5 - v) * size.y * (1.0 - 0.08 * u), 0.0), Color(c.r * tone, c.g * tone, c.b * tone, code(FLAG, maxf(u, 0.02)))]
			, size)
	return _flags[size]


## The world's cloth material with its wind (cover_materials.gd's: the same one the props' becomes).
static func mat() -> Material:
	var m := (load("res://core/world/realm/west_marches_kit.gd") as GDScript).call(&"prop_mat", "cloth") as StandardMaterial3D
	var c: Material = (load("res://core/weather/cover_materials.gd") as GDScript).call(&"to_cover", m)
	return c if c != null else m


static func release() -> void:
	_done.clear()
