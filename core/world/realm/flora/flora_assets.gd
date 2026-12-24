extends RefCounted
## THE BLENDER FLORA (Luke, 24 Nov: "start converting all models created with code to blender models, so they work better, are easier to
## upgrade, and work better with weather effects ... i.e trees and grass"; docs/world_aaa/flora_blender.md). Every tree species and the
## ground cover (grass by biome, tall grass, heather, ferns, reeds, cattails, shrubs, brambles, gorse, dead scrub) are modelled by
## tools/blender/flora/*.py and exported to art/models/flora/. TreeGen.kind(id) hands a kind here when its GLB exists and returns
## the same dictionary the code trees made, so every builder that places flora keeps working:
##   solid   bark (LOD0)            cards  leaves / blades (LOD0)        h, r, spread, tall, col (TreeBody capsules), fade_end
##   lods    [[bark, leaf], [bark, leaf]]: LOD1 and LOD2      imp  the crossed-card impostor      blender  true
## "<id>@far" is LOD2 (the far mesh the old swap code and the clash tests ask for).
## The GLB's node names are the contract (flora_tree.py / flora_ground.py): LOD<n>_bark, LOD<n>_leaf, IMP, CAP_<n> (local Y = the
## capsule's axis, scale (r, half length, r)), META (scale (crown radius, height, trunk radius)); ground kinds <id>_leaf, <id>_bark,
## <id>_META. Materials are the game's own, by the surface material's name (bark_<kind>, flora_leaf, flora_ground, flora_impostor).
## Load by path (no class_name):  const FloraAssets := preload("res://core/world/realm/flora/flora_assets.gd")

const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const DIR := "res://art/models/flora/"
const MAT_DIR := "res://art/materials/flora/"
## authored variants per species (tools/blender/flora/flora_tree.py SPECIES, flora_ground.py KINDS)
const TREES := {"oak": 4, "birch": 3, "pine": 4, "willow": 3, "snag": 4, "sapling": 3, "fruit": 3, "cypress": 2, "yew": 2, "windtree": 2}
const GROUND := {"grass": 18, "tallgrass": 3, "heather": 3, "fern": 3, "reeds": 2, "cattail": 1, "shrub": 3, "bramble": 2, "gorse": 2,
	"deadbush": 2, "stump": 3, "log": 3, "roots": 1,      # (stump, log, roots: easy models, 25 Nov: flora_ground.py; META's z is the collision radius)
	"mushroom": 3, "glowcap": 1, "lily": 1, "cinders": 1, "scaffold": 2,      # (1 Dec, the model check's family 7: tools/blender/flora/flora_solid.py)
	"flowers": 4, "litter": 1, "moss": 1, "ashdrift": 1}      # (1 Dec: cards on the floor atlas, flora_cards.py FLOOR / flora_ground.py floor_cards)
const TALL := ["oak", "birch", "pine", "willow", "snag", "fruit", "cypress", "yew", "windtree", "sapling"]      # (a sapling stands 10 m since the
	# scale pilot: drawn as undergrowth it threw no shadow and was gone at 110 m with the wood behind it still there)
## grass_<b * 3 + k>: the biome sets (flora_ground.py BIOMES); a biome not here grows the nearest set
const GRASS_BIOMES := ["meadow", "heath", "fen", "ash", "oldforest", "crag"]
const GRASS_OF := {"meadow": 0, "glade": 0, "ruin": 0, "heath": 1, "fen": 2, "ash": 3, "oldforest": 4, "crag": 5, "salt": 5}
## LOD ranges (authored metres; FadeGuard pushes them out by StreamingQuality.RANGE_K): LOD0 to the kind's fade_end (30-48),
## LOD1 to LOD1_END, LOD2 to LOD2_END, the impostor to the far tree end (the canopy shell carries on past it)
const LOD1_END := 72.0
const LOD2_END := 125.0
## the grass's near clump gives way to its far clump plant by plant from this distance (staggered over 4 m by each plant's hash)
const GRASS_SWAP := 18.0

## 26 Nov (the flora GPU order): the meshes' bounds as they were before the leaf cards were trimmed to their alpha hulls and the grass
## became blades (tools/flora_footprints.gd, from the pre-trim GLBs). Tree placement reads bounds (realm_flora.gd mesh_aabb, _clash), so
## it reads these (FloraAssets.aabb), and the layout is the one the quads made.
const FOOTPRINTS := "res://art/models/flora/footprints.json"
static var _foot := {}
static var _foot_read := false

## the undergrowth with canes: its bark and cards bow in the wind and part for a walker as a bush does (wind.gdshaderinc wx_bush,
## flora_push.gdshaderinc), by the uniform `bush` on their own copies of the trees' materials
const BUSHES := ["shrub", "bramble", "gorse", "deadbush"]

static var _kinds := {}
static var _has := {}
static var _mats := {}


## True when `sp` (a species or ground kind) is authored in Blender and its GLB is in the project.
static func has(sp: String) -> bool:
	if _has.has(sp):
		return bool(_has[sp])
	var ok := false
	if TREES.has(sp):
		ok = ResourceLoader.exists(DIR + sp + "_0.glb")
	elif GROUND.has(sp):
		ok = ResourceLoader.exists(DIR + "ground_" + sp + ".glb")
	_has[sp] = ok
	return ok


static func variants(sp: String) -> int:
	return int(TREES.get(sp, GROUND.get(sp, 0)))


static func owns(id: String) -> bool:
	var base := id.trim_suffix("@far")
	return has(base.substr(0, base.rfind("_")))


## Every flora GLB in the project (the placement cache salts on them: flora_cache.gd).
static func files() -> Array[String]:
	var out: Array[String] = []
	for sp: String in TREES:
		for v in int(TREES[sp]):
			if ResourceLoader.exists(DIR + "%s_%d.glb" % [sp, v]):
				out.append(DIR + "%s_%d.glb" % [sp, v])
	for sp: String in GROUND:
		if ResourceLoader.exists(DIR + "ground_" + sp + ".glb"):
			out.append(DIR + "ground_" + sp + ".glb")
	return out


static func kind(id: String) -> Dictionary:
	if _kinds.has(id):
		return _kinds[id]
	var far := id.ends_with("@far")
	var base := id.trim_suffix("@far")
	var sp := base.substr(0, base.rfind("_"))
	var d: Dictionary
	if TREES.has(sp):
		d = _tree(base)
	else:
		d = _ground(base, sp)
	if far and d.has("lods"):
		var f := d.duplicate()
		var l2: Array = (d.lods as Array)[1]
		f.solid = l2[0]
		f.cards = l2[1]
		f.erase("lods")
		_kinds[id] = f
		return f
	_kinds[id] = d
	return d


## The recorded footprint of the mesh node `name` of the model file `file` (no extension), stamped on the mesh.
static func _stamp(m: Mesh, file: String, name: String) -> void:
	if m == null:
		return
	if not _foot_read:
		_foot_read = true
		var txt := FileAccess.get_file_as_string(FOOTPRINTS)
		var parsed: Variant = JSON.parse_string(txt) if txt != "" else null
		if parsed is Dictionary:
			_foot = parsed
	var v: Variant = _foot.get("%s/%s" % [file, name])
	if v is Array and (v as Array).size() == 6:
		var a: Array = v
		m.set_meta(&"footprint", AABB(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5])))


## A mesh's bounds for PLACEMENT: the recorded pre-trim footprint when it has one, else its own.
static func aabb(m: Mesh) -> AABB:
	if m != null and m.has_meta(&"footprint"):
		return m.get_meta(&"footprint") as AABB
	return m.get_aabb()


static func _tree(id: String) -> Dictionary:
	var sp := id.substr(0, id.rfind("_"))
	var ps := load(DIR + id + ".glb") as PackedScene
	var d := {"solid": null, "cards": null, "h": 6.0, "r": 0.0, "spread": 2.0, "tall": sp in TALL, "col": [], "blender": true,
		"lods": [[null, null], [null, null]], "imp": null, "tris": 0, "card_tris": 0}
	if ps == null:
		push_error("FloraAssets: no " + id)
		return d
	var root := ps.instantiate() as Node3D
	var meshes := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		meshes[String(mi.name)] = _dress(mi.mesh)
		_stamp(mi.mesh, id, String(mi.name))
	d.solid = meshes.get("LOD0_bark")
	d.cards = meshes.get("LOD0_leaf")
	d.lods = [[meshes.get("LOD1_bark"), meshes.get("LOD1_leaf")], [meshes.get("LOD2_bark"), meshes.get("LOD2_leaf")]]
	d.imp = meshes.get("IMP")
	var caps: Array = []
	for n in root.find_children("CAP_*", "Node3D", true, false):
		var xf := _xf(n as Node3D, root)
		var axis := xf.basis.y
		var half := axis.length()
		var r := xf.basis.x.length()
		axis = axis / maxf(half, 0.0001)
		caps.append([xf.origin - axis * half, xf.origin + axis * half, r])
	d.col = caps
	var meta := root.find_child("META", true, false) as Node3D
	if meta != null:
		var s := _xf(meta, root).basis.get_scale()
		d.spread = s.x
		d.h = s.y
		d.r = s.z
	# (or 14 m outside the crown as it stands, scaled: the greatest oaks re-formed their leaves a few metres overhead)
	d.fade_end = maxf(clampf(26.0 + float(d.spread) * 1.2, 30.0, 38.0), minf(14.0 + float(d.spread) * Pilot.tree(0.0, 0.0, sp).x, 48.0))
	for m: Variant in [d.solid, d.cards]:
		if m != null:
			d.tris = int(d.tris) + _tris(m as Mesh)
	if d.cards != null:
		d.card_tris = _tris(d.cards as Mesh)
	root.free()
	return d


static func _ground(id: String, sp: String) -> Dictionary:
	if _ground_read.has(sp):
		return (_ground_read[sp] as Dictionary).get(id, _blank_ground())
	# every variant of the kind is read in one pass and the instanced scene freed at once (no node outlives the read)
	var file := DIR + "ground_" + sp + ".glb"
	var out := {}
	_ground_read[sp] = out
	var ps := load(file) as PackedScene
	if ps == null:
		push_error("FloraAssets: no " + file)
		return _blank_ground()
	var root := ps.instantiate() as Node3D
	for v in variants(sp):
		var vid := "%s_%d" % [sp, v]
		var d := _blank_ground()
		var leaf := root.find_child(vid + "_leaf", true, false) as MeshInstance3D
		var bark := root.find_child(vid + "_bark", true, false) as MeshInstance3D
		if leaf != null:
			d.cards = _dress(leaf.mesh, sp in BUSHES)
			_stamp(leaf.mesh, "ground_" + sp, String(leaf.name))
		var far := root.find_child(vid + "_far", true, false) as MeshInstance3D
		if far != null:
			_stamp(far.mesh, "ground_" + sp, String(far.name))
			d.far = _dress(far.mesh)                  # the grass's far clump: flora_emit swaps to it per plant past GRASS_SWAP
		if bark != null:
			_stamp(bark.mesh, "ground_" + sp, String(bark.name))
			d.solid = _dress(bark.mesh, sp in BUSHES)
		var meta := root.find_child(vid + "_META", true, false) as Node3D
		if meta != null:
			var sc := _xf(meta, root).basis.get_scale()
			d.spread = sc.x
			d.h = sc.y
			if sp == "stump" or sp == "log":
				d.r = sc.z                            # the trunk's radius: flora_emit's collision for a stump (a cylinder)
			if sp == "log":
				d.col = _stem(d.solid as Mesh, sc.z)
		for m: Variant in [d.solid, d.cards]:
			if m != null:
				d.tris = int(d.tris) + _tris(m as Mesh)
		if d.cards != null:
			d.card_tris = _tris(d.cards as Mesh)
		out[vid] = d
	root.free()
	return out.get(id, _blank_ground())


## A log's own wood as TreeBody capsules, `r` thick: four along the middle of its bark (the median of each fifth of its length, so the
## snags along it count for nothing). Its box, branches and all, stopped the wanderer half a metre off a bent trunk and held him up over it.
static func _stem(bark: Mesh, r: float) -> Array:
	if bark == null:
		return []
	var box := bark.get_aabb()
	var ys: Array[PackedFloat32Array] = []
	var zs: Array[PackedFloat32Array] = []
	for i in 5:
		ys.append(PackedFloat32Array())
		zs.append(PackedFloat32Array())
	for v in bark.get_faces():
		var i := clampi(int((v.x - box.position.x) / box.size.x * 5.0), 0, 4)
		ys[i].append(v.y)
		zs[i].append(v.z)
	var mid: Array[Vector3] = []
	for i in 5:
		ys[i].sort()
		zs[i].sort()
		mid.append(Vector3(box.position.x + box.size.x * [0.06, 0.28, 0.5, 0.72, 0.94][i], ys[i][ys[i].size() / 2], zs[i][zs[i].size() / 2]))
	var out: Array = []
	for i in 4:
		out.append([mid[i], mid[i + 1], r * 0.85])
	return out


static var _ground_read := {}          ## kind -> {variant id -> kind dictionary}


static func _blank_ground() -> Dictionary:
	return {"solid": null, "cards": null, "far": null, "h": 0.6, "r": 0.0, "spread": 0.8, "tall": false, "col": [], "blender": true, "ground": true,
		"tris": 0, "card_tris": 0}


static func _xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent() as Node3D
	while p != null and p != root:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return xf


## The game's material on each surface, by the Blender material's name.
static func _dress(m: Mesh, bush := false) -> Mesh:
	if m == null:
		return null
	for i in m.get_surface_count():
		var src := m.surface_get_material(i)
		var nm := String(src.resource_name) if src != null else ""
		var mat := material(nm)
		if bush and mat is ShaderMaterial:
			var bk := nm + "|bush"
			if not _mats.has(bk):
				var bm := (mat as ShaderMaterial).duplicate() as ShaderMaterial
				bm.set_shader_parameter(&"bush", true)
				_mats[bk] = bm
			mat = _mats[bk]
		if mat != null:
			m.surface_set_material(i, mat)
	return m


static func material(nm: String) -> Material:
	if nm == "":
		return null
	if _mats.has(nm):
		return _mats[nm]
	var path := MAT_DIR + nm + ".tres"
	var mat: Material = load(path) as Material if ResourceLoader.exists(path) else null
	_mats[nm] = mat
	return mat


static var _ranged := {}             ## [material, fade_end, lod_swap] -> its ranged copy (a few dozen: kinds x ranges)


## The material `mat` with its per-plant distance fade (`fade_end`, and the grass's near / far swap `lod_swap`) set: one copy per
## kind and range, shared by every chunk's MultiMesh (no instance uniforms: on thousands of MultiMeshes they overflowed Godot's
## instance-uniform buffer, the leak audit 25 Nov). The detail level and the boss fights scale every one together through the
## global flora_range_k (flora_emit.gd, flora_fight.gd).
static func ranged(mat: Material, fade_end: float, lod_swap := 0.0) -> Material:
	var sm := mat as ShaderMaterial
	if sm == null:
		return mat
	var key := [mat.get_instance_id(), snappedf(fade_end, 0.01), snappedf(lod_swap, 0.01)]
	var out: Variant = _ranged.get(key)
	if out == null:
		var m := sm.duplicate() as ShaderMaterial
		m.set_shader_parameter(&"fade_end", fade_end)
		m.set_shader_parameter(&"lod_swap", lod_swap)
		_ranged[key] = m
		out = m
	return out as Material


## The material `mat` for one LOD of a Blender tree: `band` = (fade in from, fully in at, fade out from, gone at), metres from the
## camera to the tree's root (flora_leaf / flora_bark .gdshader lod_band). `crown`: a casting crown's middle height and radius
## (flora_leaf.gdshader crown), or zero. One copy per kind and band, shared by every chunk.
static func ranged_lod(mat: Material, band: Vector4, crown := Vector2.ZERO) -> Material:
	var sm := mat as ShaderMaterial
	if sm == null:
		return mat
	var key := [mat.get_instance_id(), snappedf(band.x, 0.01), snappedf(band.y, 0.01), snappedf(band.z, 0.01), snappedf(band.w, 0.01), crown.snappedf(0.01)]
	var out: Variant = _ranged.get(key)
	if out == null:
		var m := sm.duplicate() as ShaderMaterial
		m.set_shader_parameter(&"lod_band", band)
		if crown != Vector2.ZERO:
			m.set_shader_parameter(&"crown", crown)
		_ranged[key] = m
		out = m
	return out as Material


## Every flora material with one mesh that draws it (the loading screen warms each on its real vertex format: world_warm.gd).
static func warm_pairs() -> Array:
	var out: Array = []
	var seen := {}
	var ids: Array[String] = []
	for sp: String in TREES:
		if has(sp):
			for v in variants(sp):
				ids.append("%s_%d" % [sp, v])
	for sp: String in GROUND:
		if has(sp):
			ids.append(sp + "_0")
	for id: String in ids:
		var d := kind(id)
		var ms: Array = [d.solid, d.cards, d.get("imp")]
		for l: Array in d.get("lods", []):
			ms.append_array(l)
		for m: Variant in ms:
			if m == null:
				continue
			for i in (m as Mesh).get_surface_count():
				var mat := (m as Mesh).surface_get_material(i)
				if mat != null and not seen.has(mat):
					seen[mat] = true
					out.append([m, mat])
	return out


static func _tris(m: Mesh) -> int:
	var am := m as ArrayMesh
	if am == null:
		return 0
	var n := 0
	for i in am.get_surface_count():
		n += am.surface_get_array_index_len(i) / 3
	return n


## Drop the caches (Realm.release_caches: no engine resource outlives the night).
static func release() -> void:
	_kinds.clear()
	_ground_read.clear()
	_mats.clear()
	_ranged.clear()
