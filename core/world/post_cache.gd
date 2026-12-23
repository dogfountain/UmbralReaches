extends RefCounted
## The post-build passes' result cache (26 Nov, the load pass). Atmosphere.post_build merges the static meshes (MeshMerge.merge_world),
## the batches (MultiMeshMerge.merge) and draws what is left without nodes (StaticDraws.convert_world). Each pass is a deterministic
## function of the built tree, and each spent 2-3 s of main-thread GDScript scanning ~100k nodes (what a script holds, what may
## merge, the arrays to bake read back from the renderer) to reach the same answer every warm boot. Here a pass stores what it
## DID (the groups it formed with their baked arrays and the nodes it took, each named by its place in the tree: the child
## indexes from the Realm root, taken before the pass changed anything) and a warm boot does exactly that again without the scans.
##
## The key (`fp`) is a SHA-256 over everything the tree is a function of: the source of every script and shader under CODE_ROOTS
## (the build code, the life systems, the autoloads), the modification time and size of every model under art/models (a glTF's
## meshes are what the passes bake), the placement cache's world (ground digest, layout tables, reserved places) and code hash,
## the flora placement's own fingerprint, the lanes' sites, the command-line `--no-*` switches and the census of the merge roots
## (how many nodes each holds). Anything else is a miss, and a pass that misses runs as it always did and stores its result.
## A hit is checked op by op as it is applied: a node that is not where the plan put it, or is not the same mesh (surface counts,
## vertices, box) or is hidden, scripted or in a group the game looks up now, is left as it is. A plan that fails more than a
## few per cent of its checks is dropped before it changes anything and the pass runs in full.
## `--no-post-cache` turns it off. Headless runs never reach the passes (Atmosphere.post_build does nothing there).
## Load by path (no class_name): const PostCache := preload("res://core/world/post_cache.gd")

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://core/world/post_cache.gd"
const SCHEMA := 1
const CODE_ROOTS := ["res://core/", "res://world/", "res://autoload/"]
const MODEL_ROOT := "res://art/models/"
const MAX_BAD := 0.03                 ## a plan with more than this share of its nodes not matching is not applied

static var active := false            ## Atmosphere.post_build turned it on for this night (never in the tests: they keep the built tree)
static var fp := ""
static var outcome := {}              ## pass -> "hit" | "miss" | "refused" | "off" (for the log)
static var ms := {}                   ## pass -> ms the replay (or the store) took


static func off() -> bool:
	return "--no-post-cache" in OS.get_cmdline_user_args() or OS.get_environment("UMBRAL_NO_POST_CACHE") != ""


## Called once by Atmosphere.post_build (before the first pass): compute the key and arm the passes.
static func begin(root: Node, roots: Array) -> void:
	outcome.clear()
	ms.clear()
	fp = ""
	active = false
	if off() or not GenCache.enabled or root == null:
		return
	var t := Time.get_ticks_usec()
	fp = _fingerprint(root, roots)
	active = true
	print("POSTCACHE key %s (%.1f ms)" % [fp.left(12), (Time.get_ticks_usec() - t) / 1000.0])


static func finish() -> void:
	active = false
	print("POSTCACHE ", outcome, " ", ms)


static func _fingerprint(root: Node, roots: Array) -> String:
	var pc = load("res://core/world/realm/placement_cache.gd")       # (by path, here: its kits preload the merges, which preload this)
	var scripts: Array = []
	for r: String in CODE_ROOTS:
		pc._scan(r, scripts)
		_scan_shaders(r, scripts)
	scripts.sort()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([SCHEMA, GenCache.salt(SELF)]))
	for p: String in scripts:
		ctx.update(var_to_bytes([p, GenCache.salt(p)]))
	var models: Array = []
	_scan_models(MODEL_ROOT, models)
	models.sort()
	# a pack lists no glTF (only their imports), so a remade model changed nothing above: the app's pack itself names the build
	var pck := OS.get_executable_path().get_base_dir().path_join("../Resources/Umbral Reaches.pck")
	if FileAccess.file_exists(pck):
		models.append([pck.get_file(), FileAccess.get_modified_time(pck)])
	ctx.update(var_to_bytes(models))
	var flags: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--no-") or a.begins_with("--merge") or a == "--stream":
			flags.append(a)
	var flora = load("res://core/world/realm/realm_flora.gd")
	var tail: Array = [flags, pc.code_fp(), pc._world(), flora.last_fp, WorldLanes.sites, OS.has_feature("editor"), _census(root, roots)]
	if "--post-cache-why" in OS.get_cmdline_user_args():
		print("POSTCACHE parts: scripts %d models %d flags %s code %s world %s flora %s sites %d census %s" % [scripts.size(), models.size(), flags,
			str(tail[1]).left(8), str(tail[2]).left(8), str(tail[3]).left(8), hash(tail[4]), tail[6]])
	ctx.update(var_to_bytes(tail))
	return ctx.finish().hex_encode()


static func _scan_shaders(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f: String in d.get_files():
		if f.ends_with(".gdshader") or f.ends_with(".gdshaderinc"):
			out.append(dir + f)
	for sub: String in d.get_directories():
		_scan_shaders(dir + sub + "/", out)


## [path, modified time] of every glTF under art/models (empty in a pack: _fingerprint adds the pack's own time).
static func _scan_models(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f: String in d.get_files():
		if f.ends_with(".glb") or f.ends_with(".gltf"):
			var p := dir + f
			out.append([p, FileAccess.get_modified_time(p)])
	for sub: String in d.get_directories():
		_scan_models(dir + sub + "/", out)


## How many nodes each merge root holds (a build that differs in what it made, by a save or a switch, shows here).
static func _census(root: Node, roots: Array) -> Array:
	var out: Array = []
	var anon := 0
	for rn: String in roots:
		var r := root.get_node_or_null(rn)
		if r == null:
			continue
		var n := r.find_children("*", "", true, false).size()
		if rn.begins_with("@"):
			anon += n                          # (a part nothing named: its name is a counter that moves with every node made before it)
		else:
			out.append([rn, n])
	out.append(["(unnamed)", anon])
	return out


# --- places in the tree ----------------------------------------------------------------------------------------

## The child indexes from `top` down to `n` (empty when `n` is not under it).
static func ipath(n: Node, top: Node) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c := n
	while c != null and c != top:
		out.append(c.get_index())
		c = c.get_parent()
	if c == null:
		return PackedInt32Array()
	out.reverse()
	return out


## Where every node of `cands` (instance id -> node) stands under `top`, and every container above one, into `out` (instance id ->
## child indexes), all as the tree is now: a plan names its nodes by these, so they are taken before a pass awaits or changes anything.
static func snapshot(cands: Dictionary, top: Node, out: Dictionary) -> void:
	for id: int in cands:
		var c := cands[id] as Node
		var ip := ipath(c, top)
		out[id] = ip
		var up := c.get_parent()
		var d := ip.size() - 1
		while up != null and up != top and d > 0 and not out.has(up.get_instance_id()):
			out[up.get_instance_id()] = ip.slice(0, d)
			up = up.get_parent()
			d -= 1


## The node at `ip` under `top`, or null.
static func resolve(top: Node, ip: PackedInt32Array) -> Node:
	var n := top
	for i: int in ip:
		if i < 0 or i >= n.get_child_count():
			return null
		n = n.get_child(i)
	return n


## A mesh's cheap identity for a plan's check: its class, surfaces, vertex and index counts and box.
static func mesh_sig(m: Mesh) -> int:
	if m == null:
		return 0
	var parts: Array = [m.get_class(), m.get_surface_count(), m.get_aabb().size.snapped(Vector3.ONE * 0.001)]
	if m is ArrayMesh:
		for si in m.get_surface_count():
			parts.append(m.surface_get_array_len(si))
			parts.append(m.surface_get_array_index_len(si))
	return hash(parts)


## A geometry node's cheap identity: its mesh's (a batch's: instances, mesh, format).
static func geom_sig(g: GeometryInstance3D) -> int:
	if g is MultiMeshInstance3D:
		var mm := (g as MultiMeshInstance3D).multimesh
		return hash(["mm", mm.instance_count, mesh_sig(mm.mesh), mm.use_colors, mm.use_custom_data]) if mm != null else 0
	return mesh_sig((g as MeshInstance3D).mesh) if g is MeshInstance3D else 0


## MeshMerge.merge_world's groups as a plan names them (recording): group key -> [anchor's place, members' places, members' checks].
## A member that is a piece of a split source is named by Vector2i(source, surface); a group with a node not in `ip0` is left out.
static func describe_groups(groups: Dictionary, ip0: Dictionary, piece_of: Dictionary) -> Dictionary:
	var out := {}
	for gk: String in groups:
		var arr: Array = groups[gk]
		var aip: Variant = ip0.get((arr[0] as Node).get_instance_id())
		var mp: Array = []
		var sg: Array = []
		var good := aip != null
		for q in range(1, arr.size()):
			var mid: int = (arr[q] as Node).get_instance_id()
			if piece_of.has(mid):
				mp.append(piece_of[mid])
				sg.append(0)
				continue
			var mip: Variant = ip0.get(mid)
			if mip == null:
				good = false
				break
			mp.append(mip)
			sg.append(mesh_sig((arr[q] as MeshInstance3D).mesh))
		if good:
			out[gk] = [aip, mp, sg]
	return out


## The pieces of split sources still standing when the pass ends (recording): [[source, surface], ...] and their meshes' arrays, once a mesh.
static func leftover_pieces(piece_of: Dictionary, src_rec: Array, sm_arrays: Dictionary) -> Array:
	var lo: Array = []
	var lo_arr := {}
	for pid: int in piece_of:
		var pn: Variant = instance_from_id(pid)
		if pn == null or not is_instance_valid(pn) or not (pn as Node).is_inside_tree() or (pn as Node).is_queued_for_deletion():
			continue
		var pv: Vector2i = piece_of[pid]
		lo.append([pv.x, pv.y])
		var lk := "%d|%d" % [int(src_rec[pv.x]["mk"]), pv.y]
		if not lo_arr.has(lk):
			var la: Variant = sm_arrays.get((pn as MeshInstance3D).mesh)
			lo_arr[lk] = la if la != null else (pn as MeshInstance3D).mesh.surface_get_arrays(0)
	lo.sort()
	return [lo, lo_arr]


## Note a split source in the plan (recording): its place, surfaces, mesh check and mesh number; returns its number.
static func note_source(src_rec: Array, mesh_ix: Dictionary, ip: PackedInt32Array, mi: MeshInstance3D) -> int:
	var mid := mi.mesh.get_instance_id()
	if not mesh_ix.has(mid):
		mesh_ix[mid] = mesh_ix.size()
	src_rec.append({"p": ip, "ns": mi.mesh.get_surface_count(), "sig": mesh_sig(mi.mesh), "mk": mesh_ix[mid]})
	return src_rec.size() - 1


# --- the store -------------------------------------------------------------------------------------------------

static func _key(pass_name: String) -> String:
	return "post|" + pass_name


## The stored plan of `pass_name` when its key is this boot's, else {}.
static func load_plan(pass_name: String) -> Dictionary:
	if not active:
		return {}
	var t := Time.get_ticks_usec()
	for packed: Variant in GenCache.load_vars(_key(pass_name), SELF):
		if not (packed is Dictionary) or String((packed as Dictionary).get("fp", "")) != fp:
			continue
		var pd := packed as Dictionary
		if not (pd.get("z") is PackedByteArray and pd.has("n")):
			continue
		var bytes := (pd["z"] as PackedByteArray).decompress(int(pd["n"]), FileAccess.COMPRESSION_ZSTD)
		if bytes.is_empty():
			continue
		var v: Variant = bytes_to_var(bytes)
		if v is Dictionary:
			ms[pass_name + " read"] = (Time.get_ticks_usec() - t) / 1000
			return v
	return {}


static func save_plan(pass_name: String, plan: Dictionary) -> void:
	if not active or GenCache.baking():
		return                          # (a bake writes the shipped cache: this one is a player's)
	var t := Time.get_ticks_usec()
	var bytes := var_to_bytes(plan)
	GenCache.save_var(_key(pass_name), SELF, {"fp": fp, "n": bytes.size(), "z": bytes.compress(FileAccess.COMPRESSION_ZSTD)})
	ms[pass_name + " store"] = (Time.get_ticks_usec() - t) / 1000


static func note(pass_name: String, what: String) -> void:
	outcome[pass_name] = what
