extends Node
## How every place in the night is BUILT (Luke, 22 Nov: "things dont seem to be built at the same quality ... do a full zone wide
## audit"; the bar since 18 Nov: every model authored in Blender with render review, code-built kits and box art rejected).
## Boots the night headless, walks every still mesh and MultiMesh of the scenery and files its triangles by place (the second level
## under the night: RealmLore/ChapelOfTheFirstKindling, RealmPois/Poi_spire, TheSleeper ...) and by source:
##   model   a mesh imported from a Blender export (its resource path is a .glb / .gltf / .blend, or a mesh of one)
##   kit     built in code at run time (OssKit / LoreKit / WonderKit boxes, CreatureMesh tubes, SurfaceTool, primitives), cached or not
##   flora   the vegetation (TreeGen, the flora's batches) and rocks (RockKit): judged apart, they are generators by design
## and flags materials with no texture at all (flat colour). A model cut into chunks at load (MeshChunks: the rift's way) or merged
## (MeshMerge, windowed only) loses its file path and is filed as code: read those places' rows with that in mind. Writes a TSV per place and prints the places most built in code.
##   godot --headless --path . res://zz/build_quality_scan.tscn -- [--out=<tsv>] [--top=80]
const SKIP_ROOTS := ["Player", "Wildlife", "NightLife", "Wayfarers", "Progression", "Folk", "Encounters", "Rares", "EnemySpawner", "BoltPool", "Village"]
const FLORA_WORDS := ["flora", "tree", "grass", "fern", "leaf", "bush", "shrub", "reed", "moss", "flower", "cap", "rock", "boulder", "stone_", "pebble", "outcrop", "cliff", "ivy", "vine", "heather", "bramble", "briar"]

var main: Node
var t := 0
var out_path := "/tmp/build_quality.tsv"
var top := 80
var places := {}                 ## place -> {model, kit, flora, flat, meshes, kit_names{}}
var _flat := {}


func _ready() -> void:
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.trim_prefix("--out=")
		elif a.begins_with("--top="):
			top = int(a.trim_prefix("--top="))
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(_d: float) -> void:
	t += 1
	if not main.has_meta("realm_done") or t < 240:
		if t > 60 * 400:
			get_tree().quit(1)
		return
	set_process(false)
	_walk()
	_report()
	get_tree().quit(0)


func _place_of(n: Node) -> String:
	var parts := String(main.get_path_to(n)).split("/")
	if parts.size() <= 2:
		return parts[0]
	var p := parts[0] + "/" + parts[1]
	# containers of places: one more level (RealmPois/R37South/MarchWall, RealmPois/ReachTowns/Town_reedholm)
	if parts.size() > 3 and parts[1] in ["R37South", "ReachTowns", "OssuaryGround", "Wayside", "Hearthward"]:
		p += "/" + parts[2]
	return p


func _is_model(mesh: Mesh) -> bool:
	var rp := mesh.resource_path
	return rp.contains(".glb") or rp.contains(".gltf") or rp.contains(".blend") or rp.contains(".obj") or rp.contains(".fbx")


func _is_flora(n: Node, mesh: Mesh) -> bool:
	var s := (String(main.get_path_to(n)) + " " + mesh.resource_path).to_lower()
	for w: String in FLORA_WORDS:
		if s.contains(w):
			return true
	return false


func _flat_mat(m: Material) -> bool:
	if m == null:
		return true
	if _flat.has(m):
		return _flat[m]
	var f := false
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		f = bm.albedo_texture == null and bm.normal_texture == null and bm.orm_texture == null and not bm.vertex_color_use_as_albedo
	elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		f = not code.contains("sampler2D") and not code.contains("noise") and not code.contains("COLOR")
	_flat[m] = f
	return f


func _tris(mesh: Mesh) -> int:
	if not (mesh is ArrayMesh):
		return mesh.get_faces().size() / 3              # a primitive (QuadMesh, SphereMesh ...) has no surface lengths to ask
	var am := mesh as ArrayMesh
	var n := 0
	for s in am.get_surface_count():
		var idx: int = am.surface_get_array_index_len(s)
		n += (idx if idx > 0 else am.surface_get_array_len(s)) / 3
	return n


func _add(n: Node, mesh: Mesh, count: int, mat_of: Callable) -> void:
	var place := _place_of(n)
	if not places.has(place):
		places[place] = {"model": 0, "kit": 0, "flora": 0, "flat": 0, "meshes": 0, "kit_names": {}}
	var e: Dictionary = places[place]
	var tr := _tris(mesh) * count
	e.meshes = int(e.meshes) + 1
	if _is_model(mesh):
		e.model = int(e.model) + tr
	elif _is_flora(n, mesh):
		e.flora = int(e.flora) + tr
	else:
		e.kit = int(e.kit) + tr
		var nm := String(n.name)
		(e.kit_names as Dictionary)[nm] = int((e.kit_names as Dictionary).get(nm, 0)) + tr
	var flat := false
	for s in mesh.get_surface_count():
		if _flat_mat(mat_of.call(s)):
			flat = true
	if flat:
		e.flat = int(e.flat) + tr


func _walk() -> void:
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var top_name := String(main.get_path_to(n)).get_slice("/", 0)
		if n != main and top_name in SKIP_ROOTS:
			continue
		for c in n.get_children():
			stack.append(c)
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree():
				continue
			var mm := mmi.multimesh
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			_add(n, mm.mesh, cnt, func(s: int) -> Material: return mmi.material_override if mmi.material_override else mm.mesh.surface_get_material(s))
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree() or mi.visibility_range_begin > 0.0 or mi.skeleton != NodePath(""):
				continue
			_add(n, mi.mesh, 1, func(s: int) -> Material: return mi.get_active_material(s))


func _report() -> void:
	var rows: Array = []
	for p: String in places:
		var e: Dictionary = places[p]
		var built := int(e.model) + int(e.kit)
		if built < 200:
			continue
		rows.append([p, float(e.kit) / float(maxi(1, built)), e])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return int((a[2] as Dictionary).kit) > int((b[2] as Dictionary).kit))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_line("place\tkit_share\tkit_tris\tmodel_tris\tflora_tris\tflat_tris\tmeshes\ttop_kit_meshes")
	for r: Array in rows:
		var e: Dictionary = r[2]
		var names: Dictionary = e.kit_names
		var ks := names.keys()
		ks.sort_custom(func(a: String, b: String) -> bool: return int(names[a]) > int(names[b]))
		f.store_line("%s\t%.2f\t%d\t%d\t%d\t%d\t%d\t%s" % [r[0], r[1], e.kit, e.model, e.flora, e.flat, e.meshes, ", ".join(ks.slice(0, 6))])
	f.close()
	var n_kit := 0
	var n_model := 0
	for r: Array in rows:
		var e2: Dictionary = r[2]
		n_kit += int(e2.kit)
		n_model += int(e2.model)
		if (r[1] as float) >= 0.5:
			pass
	var i := 0
	for r: Array in rows:
		if i >= top:
			break
		var e3: Dictionary = r[2]
		print("BUILDQ %-55s code %3.0f%%  code %7d  model %7d  flat %6d tris" % [r[0], 100.0 * float(r[1]), e3.kit, e3.model, e3.flat])
		i += 1
	var mostly_kit := rows.filter(func(r: Array) -> bool: return (r[1] as float) >= 0.5).size()
	print("BUILDQ %d places: %d mostly built in code (>= 50 %%), %d mostly models; scenery triangles: code %d, models %d -> %s" % [rows.size(), mostly_kit, rows.size() - mostly_kit, n_kit, n_model, out_path])
