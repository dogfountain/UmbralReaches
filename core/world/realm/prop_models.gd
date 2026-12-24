extends RefCounted
## Modelled set pieces for the places the kits build (tools/blender/props_ruins.py, props_works.py ->
## art/models/props/): a builder adds parts of a glb at world transforms and commits them as ONE mesh per
## material set, so a place that was a handful of kit surfaces is still a handful of draws. Parts are
## `<Part>__<set>` meshes (metric box UVs, vertex tone) dressed with the tiling PBR sets. The collision is
## not here: the builder keeps the boxes it always had (OssKit.collider), so nothing walkable or blocking
## moves. Load by path (no class_name):
##   const PropModels := preload("res://core/world/realm/prop_models.gd")

const GroundSeat := preload("res://core/world/realm/ground_seat.gd")
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const Shelter := preload("res://core/weather/shelter.gd")

var big := false                 ## building-size texel density (WestKit.mat) instead of the props' finer one
var _calls := {}                 ## set -> [[file, part, part number, placed xf, part mesh], ...] (appended at commit: see there)
const SELF := "res://core/world/realm/prop_models.gd"
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const CpuMesh := preload("res://core/util/cpu_mesh.gd")
const SCRIPTS := ["res://core/world/realm/lore/stone_props.gd", "res://core/world/realm/prop_weather.gd", "res://core/world/reactive/cloth_free.gd", "res://world/areas/ossuary/oss_kit.gd"]


## The box of a whole model (every part): a builder scales a crate or a barrel to the size it wants.
static func size_of(file: String) -> Vector3:
	var box := AABB()
	var first := true
	for p: Dictionary in (StoneProps.info(file).parts as Array):
		var a := (p.mesh as Mesh).get_aabb()
		box = a if first else box.merge(a)
		first = false
	return box.size


## A box collider on `k` round `part` of `file` placed at `xf`: the part's own box. For a stone a builder scatters with no collider
## of its own, or one sized by hand for another part (1 Dec, the outdoor scan's NOCOL: the Lanternless Shrine's fallen capstone
## in a kneeling stone's 0.7 m box, the West Marches' fallen shrine stones with none: the wanderer walked into them).
static func collide(k: OssKit, file: String, xf: Transform3D, part: String) -> void:
	var box := AABB()
	var first := true
	for p: Dictionary in (StoneProps.info(file).parts as Array):
		if String(p.name) == part:
			var a := (p.mesh as Mesh).get_aabb()
			box = a if first else box.merge(a)
			first = false
	if not first:
		k.collider(xf * box.get_center(), box.size * xf.basis.get_scale(), xf.basis)


## A part into a kit's own surface `key` instead (turf walls in the kit's world-triplanar earth: no seams with the ground).
static func kit_add(k: OssKit, key: String, file: String, xf: Transform3D, part: String) -> void:
	for p: Dictionary in (StoneProps.info(file).parts as Array):
		if String(p.name) == part:
			k.append_mesh(key, p.mesh as ArrayMesh, xf)


## Add `part` of `file` (every part when "") at `xf` (world; the host stands at the origin like a kit's).
func add(file: String, xf: Transform3D, part := "") -> void:
	if part == "":
		xf = GroundSeat.seat_file(GroundSeat.fast_fn(), file, xf, 0.5)      # a whole model's footing on the ground (a part is placed by its builder, in a set)
	var found := false
	var pi := -1
	for p: Dictionary in (StoneProps.info(file).parts as Array):
		pi += 1
		if part != "" and String(p.name) != part:
			continue
		found = true
		var key := String(p.set)
		if not _calls.has(key):
			_calls[key] = []
		(_calls[key] as Array).append([file, String(p.name), pi, xf, p.mesh])
	if not found:
		push_warning("PropModels: no part %s in %s" % [part, file])


## One MeshInstance3D per set under `parent` (named `<node_name>_<set>`). `lods` gives each mesh a LOD chain (a
## building seen from across a valley draws a fraction of its triangles). Returns them.
## The parts are joined here (SurfaceTool.append_from, ~0.4 ms a part: 1.0 s for the wayside's 2,300), or read from the GenCache:
## a set's mesh is a function of its parts' files (their bytes), where each was placed and the scripts that weather and simplify
## it, all in the key (`--no-prop-cache`: off).
func commit(parent: Node3D, node_name: String, shadows := true, lods := false) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var roofs := PackedVector3Array()
	for key: String in _calls:
		for c: Array in _calls[key]:
			if Shelter.roofed(String(c[0])):
				Shelter.roof_faces(c[4] as Mesh, c[3] as Transform3D, roofs)
	Shelter.roof_body(parent, roofs, node_name + "_Roofs")      # (a drawn roof its own boxes leave out: the rain's shelter finds it)
	for key: String in _calls:
		var calls: Array = _calls[key]
		var mi := MeshInstance3D.new()
		mi.name = "%s_%s" % [node_name, key]
		var ck := _cache_key(key, calls, lods)
		var m: ArrayMesh = GenCache.load_mesh(ck, SELF) if ck != "" else null
		if m == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for c: Array in calls:
				st.append_from(CpuMesh.of(c[4] as Mesh), 0, c[3] as Transform3D)      # (W42: a part read once, not once a use: 2,289 reads a cold load)
			var arr := st.commit_to_arrays()
			var im := ImporterMesh.new()
			# 16-bit positions and packed normals, as the glbs' own meshes have (it needs normals and tangents both: mesh_merge.gd)
			var pack := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if arr[Mesh.ARRAY_NORMAL] != null and arr[Mesh.ARRAY_TANGENT] != null else 0
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "", pack)
			if lods:
				im.generate_lods(25.0, 60.0, [])
			m = im.get_mesh()
			if ck != "" and m != null:
				var bare := m.duplicate() as ArrayMesh
				for si in bare.get_surface_count():
					bare.surface_set_material(si, null)           # (the material is the node's override below)
				GenCache.save_mesh(ck, SELF, bare)
		mi.mesh = m
		mi.material_override = WestKit.lit_mat(key) if big else StoneProps.mat(key)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	_calls.clear()
	return out


func _cache_key(set_key: String, calls: Array, lods: bool) -> String:
	if "--no-prop-cache" in OS.get_cmdline_user_args() or not GenCache.enabled:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var files := {}
	var recs: Array = []
	for c: Array in calls:
		files[c[0]] = true
		recs.append([c[0], c[1], c[2], c[3]])
	var salts: Array = [GenCache.salt(SELF)]
	for sp: String in SCRIPTS:
		salts.append(GenCache.salt(sp))
	var names: Array = files.keys()
	names.sort()
	for f: String in names:
		salts.append([f, GenCache.salt(StoneProps.DIR + f)])      # (the glb's bytes)
	ctx.update(var_to_bytes([set_key, lods, salts, recs]))
	return "prop_models|" + ctx.finish().hex_encode()
