class_name StaticDraws
extends Node3D
## Static geometry with no node of its own (the CPU pass of 21 Nov: cpu_nodes.md in the docs).
##
## Once the night is built, seated and merged (Atmosphere.post_build, after MeshMerge.merge_world), every mesh and
## MultiMesh that nothing can move, hide or find again is drawn by a bare RenderingServer instance (instance_create2,
## its transform, layers, shadow, ranges and fade, materials, flags and instance uniforms copied as they stand) and its
## node is freed. The instances belong to one holder (this node) under the parent they had: the holder follows that
## parent's visibility (the census, a hidden group, an area streamed out) and transform (a tween on a container, a lid
## swung open), leaves and rejoins the world with it, and frees its instances with itself. The flora's batches go to
## one holder on RealmFlora and its emptied chunk containers go too. Culling, ranges and fades, LODs, shadows and the
## occlusion are the renderer's, as before; only the node (its transform propagation, notifications and bookkeeping)
## is gone.
##
## A mesh whose only children are its collision bodies (a rock, a glTF piece with its -col body) has them hung beside it
## first, where they stand: the collision is as it was. Left as nodes: anything with a script, other children, a skin or
## blend shapes, a group the game looks up (only the render passes' cull_* groups and the build's are allowed), a live
## pool, a visibility parent, anything a script holds (an Object variable, two levels deep, MeshMerge._drop_held; any
## loaded script's static variable, the same way), anything under an AnimationMixer's root, under a scripted or held
## node, under a moving body, a hidden one, the names RUNTIME_NAMES lists (looked up by name in play) and the parts
## SKIP_PARTS lists. Headless runs (the tests) keep the built tree: post_build does nothing there.
##
## The flora (RealmFlora) is changed in play by its detail level, the boss fights and the Warden's fall: those read
## its batches as Draw proxies (`draws_in`), which take the same properties (cast_shadow, visibility_range_*,
## set_instance_shader_parameter, multimesh, metas) and pass them to the instance.
## The pipeline sweep (pipeline_warm.gd) reads each holder's `sweep_records()`. `--no-static-draws`: off (A/B).

const MeshMerge := preload("res://core/util/mesh_merge.gd")
const FadeGuard := preload("res://core/world/fade_guard.gd")
const PostCache := preload("res://core/world/post_cache.gd")

## Names some system looks up in play (find_child / get_node by path): never converted or freed.
const RUNTIME_NAMES := {&"FenWater": true, &"Brambles": true, &"Terrain": true, &"TerrainBody": true, &"Surface": true,
	&"Lava": true, &"HeartPlatform": true, &"DeckTop": true, &"ChainTop": true, &"ChapelMarker": true, &"Threshold": true,
	&"Watchtower": true, &"Braziers": true, &"Sanctuary": true, &"Fog": true, &"Weather": true, &"Grade": true,
	&"Hearth": true, &"MoonShafts": true, &"FenCandles": true, &"Village": true, &"Wildlife": true,
	&"TextPoint": true, &"DoorPoint": true, &"CountFlame": true, &"CountHalo": true, &"Plinth": true,
	&"Poi_anchorholds": true, &"Poi_r37s_oak": true, &"Embers": true, &"Orb": true}
## Groups only the build reads (FinalSeat.settle and KitBatches.merge_seated, in Realm.build): a mesh in one may go.
const BUILD_GROUPS := {&"final_seat": true}
## Parts whose batches all go to one holder on the part itself (their chunk containers are freed when emptied).
const FLAT_PARTS := {&"RealmFlora": true}
## Parts left whole: the secrets' sites move and swap their own pieces in play from lambdas and timers (lids, gates,
## grates, doors, plugs, a walk), which no variable shows.
const SKIP_PARTS := {&"Secrets": true}
## Container classes a converted mesh may stand under (anything else may move: a character, a rigid or animated body).
const STILL := {&"Node3D": true, &"StaticBody3D": true}
## The statics that hold world nodes (SessionState.NODE_REFS): what they hold stays a node.
const STATIC_REFS := [["res://core/life/secrets/state.gd", "host"], ["res://core/life/secrets/reactivity.gd", "_host"],
	["res://core/world/realm/realm_pois_west_marches.gd", "arena"], ["res://core/world/realm/realm_pois_east_marches.gd", "lamp_node"]]
const SLICE_US := 2000
const SLICE_COVER_US := 20000           ## under the loading screen
const SLICE_REPLAY_US := 60000          ## a stored plan's replay under it (each pause is a whole loading frame, ~75 ms: 20 ms slices spent most of the pass waiting)
const NO_HELD := {}


## One instance the holder draws: a proxy with the node's properties the game changes in play.
class Draw extends RefCounted:
	var name := &""
	var rid := RID()
	var base: Resource                  ## the Mesh or the MultiMesh (kept alive here)
	var local := Transform3D.IDENTITY   ## in the holder's space
	var holder_ref: WeakRef
	var over: Material
	var overlay: Material
	var mats: Array[Material] = []      ## surface overrides (a mesh)
	var params := {}                    ## instance uniforms as set
	var layers := 1
	var transparency := 0.0
	var lod_bias := 1.0
	var _shown := true
	var _cast := 1
	var _vb := 0.0
	var _ve := 0.0
	var _vbm := 0.0
	var _vem := 0.0
	var _fade := 0

	var multimesh: MultiMesh:
		get:
			return base as MultiMesh
	var mesh: Mesh:
		get:
			return (base as MultiMesh).mesh if base is MultiMesh else base as Mesh
	var cast_shadow: int:
		get:
			return _cast
		set(v):
			_cast = v
			RenderingServer.instance_geometry_set_cast_shadows_setting(rid, v as RenderingServer.ShadowCastingSetting)
	var visibility_range_begin: float:
		get:
			return _vb
		set(v):
			_vb = v
			_range()
	var visibility_range_end: float:
		get:
			return _ve
		set(v):
			_ve = v
			_range()
	var visibility_range_begin_margin: float:
		get:
			return _vbm
		set(v):
			_vbm = v
			_range()
	var visibility_range_end_margin: float:
		get:
			return _vem
		set(v):
			_vem = v
			_range()
	var visibility_range_fade_mode: int:
		get:
			return _fade
		set(v):
			_fade = v
			_range()
	var visible: bool:
		get:
			return _shown
		set(v):
			_shown = v
			var h := holder()
			RenderingServer.instance_set_visible(rid, v and h != null and h.is_visible_in_tree())
	var global_transform: Transform3D:
		get:
			var h := holder()
			return h.global_transform * local if h != null else local

	func holder() -> StaticDraws:
		return holder_ref.get_ref() as StaticDraws if holder_ref != null else null

	func is_visible_in_tree() -> bool:
		var h := holder()
		return _shown and h != null and h.is_visible_in_tree()

	func set_instance_shader_parameter(p: StringName, v: Variant) -> void:
		params[p] = v
		RenderingServer.instance_geometry_set_shader_parameter(rid, p, v)

	func get_instance_shader_parameter(p: StringName) -> Variant:
		return params.get(p)

	func _range() -> void:
		RenderingServer.instance_geometry_set_visibility_range(rid, _vb, _ve, _vbm, _vem, _fade as RenderingServer.VisibilityRangeFadeMode)


var draws: Array[Draw] = []


func _init() -> void:
	name = "Draws"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_notify_transform(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_WORLD:
			var sc := get_world_3d().scenario
			for d in draws:
				RenderingServer.instance_set_scenario(d.rid, sc)
			_sync_xforms()
			_sync_visible()
		NOTIFICATION_EXIT_WORLD:
			for d in draws:
				RenderingServer.instance_set_scenario(d.rid, RID())
		NOTIFICATION_TRANSFORM_CHANGED:
			_sync_xforms()
		NOTIFICATION_VISIBILITY_CHANGED:
			_sync_visible()
		NOTIFICATION_PREDELETE:
			for d in draws:
				if d.rid.is_valid():
					RenderingServer.free_rid(d.rid)
				d.rid = RID()
			draws.clear()


func _sync_xforms() -> void:
	var g := global_transform
	for d in draws:
		RenderingServer.instance_set_transform(d.rid, g * d.local)


func _sync_visible() -> void:
	var on := is_visible_in_tree()
	for d in draws:
		RenderingServer.instance_set_visible(d.rid, on and d._shown)


## Draw `g` here (it must be in the tree, and so must this holder) and free its node. Returns the proxy.
func take(g: GeometryInstance3D, params: Dictionary) -> Draw:
	var d := Draw.new()
	d.name = g.name
	d.holder_ref = weakref(self)
	d.local = global_transform.affine_inverse() * g.global_transform
	var base_rid := RID()
	if g is MultiMeshInstance3D:
		d.base = (g as MultiMeshInstance3D).multimesh
	else:
		d.base = (g as MeshInstance3D).mesh
		for s in (g as MeshInstance3D).get_surface_override_material_count():
			d.mats.append((g as MeshInstance3D).get_surface_override_material(s))
	base_rid = d.base.get_rid()
	var r := RenderingServer.instance_create2(base_rid, get_world_3d().scenario)
	d.rid = r
	RenderingServer.instance_set_transform(r, global_transform * d.local)
	d.layers = g.layers
	RenderingServer.instance_set_layer_mask(r, g.layers)
	d._cast = g.cast_shadow
	RenderingServer.instance_geometry_set_cast_shadows_setting(r, int(g.cast_shadow) as RenderingServer.ShadowCastingSetting)
	d._vb = g.visibility_range_begin
	d._ve = g.visibility_range_end
	d._vbm = g.visibility_range_begin_margin
	d._vem = g.visibility_range_end_margin
	d._fade = g.visibility_range_fade_mode
	d._range()
	d.lod_bias = g.lod_bias
	RenderingServer.instance_geometry_set_lod_bias(r, g.lod_bias)
	if g.extra_cull_margin != 0.0:
		RenderingServer.instance_set_extra_visibility_margin(r, g.extra_cull_margin)
	if g.custom_aabb.size != Vector3.ZERO:
		RenderingServer.instance_set_custom_aabb(r, g.custom_aabb)
	d.transparency = g.transparency
	if g.transparency > 0.0:
		RenderingServer.instance_geometry_set_transparency(r, g.transparency)
	RenderingServer.instance_set_pivot_data(r, g.sorting_offset, g.sorting_use_aabb_center)
	RenderingServer.instance_geometry_set_flag(r, RenderingServer.INSTANCE_FLAG_IGNORE_OCCLUSION_CULLING, g.ignore_occlusion_culling)
	RenderingServer.instance_geometry_set_flag(r, RenderingServer.INSTANCE_FLAG_USE_BAKED_LIGHT, g.gi_mode == GeometryInstance3D.GI_MODE_STATIC)
	RenderingServer.instance_geometry_set_flag(r, RenderingServer.INSTANCE_FLAG_USE_DYNAMIC_GI, g.gi_mode == GeometryInstance3D.GI_MODE_DYNAMIC)
	d.over = g.material_override
	if d.over != null:
		RenderingServer.instance_geometry_set_material_override(r, d.over.get_rid())
	d.overlay = g.material_overlay
	if d.overlay != null:
		RenderingServer.instance_geometry_set_material_overlay(r, d.overlay.get_rid())
	for s in d.mats.size():
		if d.mats[s] != null:
			RenderingServer.instance_set_surface_override_material(r, s, d.mats[s].get_rid())
	for p: StringName in params:
		d.params[p] = params[p]
		RenderingServer.instance_geometry_set_shader_parameter(r, p, params[p])
	for m in g.get_meta_list():
		d.set_meta(m, g.get_meta(m))
	RenderingServer.instance_set_visible(r, is_visible_in_tree())
	draws.append(d)
	return d


## A flora batch built after the night's conversion (the stream, realm_stream.gd): drawn here at once and its node freed, as
## convert_world would have done. `part` is the flat part (RealmFlora) whose holder takes it. False (the node stays) when it
## is not fit, the part has no holder yet, or its materials carry instance uniforms (reading them waits on the renderer).
static func take_late(part: Node, g: GeometryInstance3D) -> bool:
	if part == null or g == null or not g.is_inside_tree() or _unfit(g) != "":
		return false
	var holder := instance_from_id(int(part.get_meta(&"late_draws", 0))) as StaticDraws      # (found once: the part has hundreds of chunks)
	if holder == null:
		for c in part.get_children():
			if c is StaticDraws:
				holder = c as StaticDraws
				part.set_meta(&"late_draws", holder.get_instance_id())
				break
	if holder == null:
		return false
	for m in _materials(g):
		if _has_inst(m):
			return false
	FadeGuard._fix(g)
	var par := g.get_parent()
	holder.take(g, {})
	par.remove_child(g)
	g.free()
	return true


## Every fit mesh and batch under `top` (a chunk the stream built after the night's conversion) drawn by one holder on `top`,
## its nodes freed, as convert_world would have done. `top` stands still, at the world's origin or where its instances were
## made (the holder takes the transforms as they are). Returns how many were taken.
static func take_under(top: Node3D) -> int:
	var holder: StaticDraws = null
	var n := 0
	for c in top.find_children("*", "GeometryInstance3D", true, false):
		var g := c as GeometryInstance3D
		if g == null or (g.get_class() != "MeshInstance3D" and g.get_class() != "MultiMeshInstance3D") or not g.is_visible_in_tree() or _unfit(g) != "":
			continue
		var inst := false
		for m in _materials(g):
			if _has_inst(m):
				inst = true
				break
		if inst:
			continue
		if holder == null:
			holder = StaticDraws.new()
			top.add_child(holder)
		FadeGuard._fix(g)
		holder.take(g, {})
		g.get_parent().remove_child(g)
		g.free()
		n += 1
	return n


## What the pipeline sweep needs of each instance (pipeline_warm.gd `_consider_draw`).
func sweep_records() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g := global_transform
	for d in draws:
		var mirror := (g.basis * d.local.basis).determinant() < 0.0
		var fades := d.transparency > 0.0 or (d._fade == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF and (d._ve > 0.0 or d._vb > 0.0))
		var rec := {"layers": d.layers, "cast": d._cast, "fades": fades, "alpha": d.transparency, "over": d.over,
			"overlay": d.overlay, "mirror": mirror, "bones": 0}
		if d.base is MultiMesh:
			var mm := d.base as MultiMesh
			if mm.mesh == null:
				continue
			rec.merge({"kind": 1, "mesh": mm.mesh, "tf": mm.transform_format, "col": mm.use_colors, "cust": mm.use_custom_data})
		else:
			if d.base == null:
				continue
			rec.merge({"kind": 0, "mesh": d.base, "mats": d.mats})
		out.append(rec)
	return out


## Every Draw under `host` (in its holders) whose name matches `pattern` (String.match: * and ?).
static func draws_in(host: Node, pattern := "*") -> Array[Draw]:
	var out: Array[Draw] = []
	if host == null:
		return out
	var hs: Array[Node] = host.find_children("Draws*", "Node3D", true, false)
	if host is StaticDraws:
		hs.append(host)
	for h in hs:
		if not (h is StaticDraws):
			continue
		for d in (h as StaticDraws).draws:
			if pattern == "*" or String(d.name).match(pattern):
				out.append(d)
	return out


# --- the conversion ----------------------------------------------------------------------------------------------

static func _replay_slice(tree: SceneTree) -> int:
	return SLICE_REPLAY_US if tree.get_first_node_in_group(&"loading_screen") != null else SLICE_US


static func _slice(tree: SceneTree) -> int:
	return SLICE_COVER_US if tree.get_first_node_in_group(&"loading_screen") != null else SLICE_US


## Convert the night's still geometry under `root`'s parts. Returns [meshes converted, holders, containers freed].
static func convert_world(root: Node) -> Vector3i:
	var tree := root.get_tree()
	# the camps' dress is built once the spawner has seated its camps (enemy_spawner.gd, after realm_done): wait for it
	var sp := root.get_node_or_null("EnemySpawner") as EnemySpawner
	var t0 := Time.get_ticks_msec()
	while sp != null and is_instance_valid(sp) and not sp.settled and Time.get_ticks_msec() - t0 < 30000:
		await tree.process_frame
	await tree.process_frame                       # (the dress is made in the frame the camps settle)
	if not is_instance_valid(root):
		return Vector3i.ZERO
	if PostCache.active:
		var plan := PostCache.load_plan("static")
		if plan.is_empty():
			PostCache.note("static", "miss")
		else:
			var tr := Time.get_ticks_usec()
			var got: Variant = await _replay(root, plan)
			if got is Vector3i:
				PostCache.note("static", "hit")
				PostCache.ms["static replay"] = (Time.get_ticks_usec() - tr) / 1000
				return got
			PostCache.note("static", "refused")
	var recording := PostCache.active              # a miss stores what it does (post_cache.gd)
	var det: Array = []                            # recording: the meshes whose bodies were hung beside them, where they stood
	var slice := Time.get_ticks_usec()
	var tp := [Time.get_ticks_usec(), 0, 0, 0, 0]  # the pass's own timers: [start, walk, held, params, take] (the STATIC_DRAWS line)
	var cands := {}                                # instance id -> GeometryInstance3D
	var spent := {}                                # instance id -> true: a hidden original cut into cells (freed, not drawn)
	var detached := 0
	var parts: Array[Node] = []
	var why := {}
	for part in root.get_children():
		if not (part is Node3D) or part is Player or part is StaticDraws:
			continue
		parts.append(part)
	# candidates: a walk with the ancestors' fitness carried down (only still containers above a candidate)
	var stack: Array = []
	for part in parts:
		if part.get_script() != null or not STILL.has(StringName(part.get_class())) or RUNTIME_NAMES.has(part.name) \
				or SKIP_PARTS.has(part.name):
			why["part held back"] = int(why.get("part held back", 0)) + 1
			continue
		stack.append(part)
	while not stack.is_empty():
		if Time.get_ticks_usec() - slice > _slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
		var n: Variant = stack.pop_back()
		if not is_instance_valid(n):
			continue
		for c: Node in (n as Node).get_children():
			var k := _kind(c)
			if k == 2:
				if c.get_script() == null and STILL.has(StringName(c.get_class())) and not RUNTIME_NAMES.has(c.name) \
						and (c as Node3D).visible:
					stack.append(c)
				continue
			if k == 0 or (c.get_class() != "MeshInstance3D" and c.get_class() != "MultiMeshInstance3D"):
				continue                               # (lights' cards, particles, labels: not this pass's)
			if not (c as Node3D).visible and c.has_meta(&"chunked") and c.get_script() == null and c.get_child_count() == 0 \
					and _cut(c):
				cands[c.get_instance_id()] = c             # an original the render pass cut into cells and hid: spent, it goes
				spent[c.get_instance_id()] = true
				continue
			var w := _unfit(c as GeometryInstance3D)
			if w == "children" and _bodies_only(c):
				if recording:
					det.append(PostCache.ipath(c, root))
				detached += _detach(c)
				w = _unfit(c as GeometryInstance3D)
			if w != "":
				why[w] = int(why.get(w, 0)) + 1
				if w == "children" and c.get_script() == null and (c as Node3D).visible:
					stack.append(c)                        # (a glTF piece with pieces under it: those may go, under a holder here)
				continue
			cands[c.get_instance_id()] = c
	var n0 := cands.size()
	var ip0 := {}                                  # recording: where every candidate and every container above one stands now
	if recording:
		PostCache.snapshot(cands, root, ip0)
	tp[1] = Time.get_ticks_usec() - int(tp[0])
	tp[0] = Time.get_ticks_usec()
	why["(collision bodies moved out from under their meshes)"] = detached
	# what a script holds (its variables, two levels deep) or a static keeps stays a node, and so does what lies under it
	var held := {}
	await tree.process_frame
	await MeshMerge._drop_held(tree.root, cands, held)
	for e: Array in STATIC_REFS:
		var s: Variant = load(e[0])
		if s == null:
			continue
		var o: Variant = (s as GDScript).get(e[1])
		if typeof(o) == TYPE_OBJECT and is_instance_valid(o):
			held[(o as Object).get_instance_id()] = true
			cands.erase((o as Object).get_instance_id())
	await _drop_statics(tree, cands, held)
	var names: Array = []
	for part: Variant in parts:
		if is_instance_valid(part):                    # (a part freed while the pass waited: the cover's combat set, 22 Nov)
			names.append(String((part as Node).name))
	MeshMerge._drop_animated(root, names, cands, held)
	why["held by a script"] = n0 - cands.size()
	tp[2] = Time.get_ticks_usec() - int(tp[0])
	tp[0] = Time.get_ticks_usec()
	await tree.process_frame
	var pre: Dictionary = await _prefetch_params(tree, cands)
	tp[3] = Time.get_ticks_usec() - int(tp[0])
	if not is_instance_valid(root):
		return Vector3i.ZERO
	slice = Time.get_ticks_usec()
	var holders := {}                              # anchor id -> StaticDraws
	var emptied := {}                              # container id -> container (lost a child here)
	var done := 0
	var n_spent := 0
	var root_id := root.get_instance_id()
	var takes: Array = []                          # recording: what was drawn without its node, in order
	var spent_rec: Array = []
	var freed_rec: Array = []
	for id: int in cands.keys():
		if Time.get_ticks_usec() - slice > _slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
			if not is_instance_valid(root):
				return Vector3i.ZERO
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree() or (c as Node).is_queued_for_deletion():
			continue
		var g := c as GeometryInstance3D
		if spent.has(id):
			if _anchor(g, root_id, held) != null:      # (held by nothing above it either)
				if recording and ip0.has(id):
					spent_rec.append(ip0[id])
				var sp_par := g.get_parent()
				sp_par.remove_child(g)
				g.free()
				emptied[sp_par.get_instance_id()] = sp_par
				n_spent += 1
			continue
		if not g.is_visible_in_tree():
			continue                                   # (hidden since it was listed)
		var anchor := _anchor(g, root_id, held)
		if anchor == null:
			why["under a held node"] = int(why.get("under a held node", 0)) + 1
			continue
		FadeGuard._fix(g)                               # its range as the guard would leave it (a pass may have set it since)
		var params: Variant = pre[id] if pre.has(id) else _params(g)
		if params == null:
			why["instance uniforms unread"] = int(why.get("instance uniforms unread", 0)) + 1
			continue
		var h: StaticDraws = holders.get(anchor.get_instance_id())
		if h == null:
			h = StaticDraws.new()
			anchor.add_child(h)
			holders[anchor.get_instance_id()] = h
		var t_take := Time.get_ticks_usec()
		if recording and ip0.has(id):
			takes.append([ip0[id], PostCache.geom_sig(g), g.global_transform.origin])
		h.take(g, params as Dictionary)
		var par := g.get_parent()
		par.remove_child(g)
		g.free()
		tp[4] = int(tp[4]) + Time.get_ticks_usec() - t_take
		if par != anchor:
			emptied[par.get_instance_id()] = par
		done += 1
	# the plain containers the conversion left empty go too (bottom up: a parent emptied by its child's going follows)
	var freed := 0
	var queue: Array = emptied.values()
	while not queue.is_empty():
		var n: Variant = queue.pop_back()
		if not is_instance_valid(n):
			continue
		var nd := n as Node
		if nd.get_child_count() > 0 or not _plain(nd, held) or holders.has(nd.get_instance_id()) or nd.get_parent() == null \
				or nd.get_parent().get_instance_id() == root_id:
			continue
		var up := nd.get_parent()
		if recording and ip0.has(nd.get_instance_id()):
			freed_rec.append(ip0[nd.get_instance_id()])
		up.remove_child(nd)
		nd.free()
		freed += 1
		if up.get_instance_id() != root_id and not holders.has(up.get_instance_id()):
			queue.append(up)
	why["(hidden originals cut into cells, freed)"] = n_spent
	var fg := root.get_node_or_null("FadeGuard") as FadeGuard
	if fg != null:
		why["(freed meshes the fade guard no longer tracks)"] = fg.purge()
	var parts_txt := PackedStringArray()
	for k: String in why:
		parts_txt.append("%s %d" % [k, why[k]])
	print("STATIC_DRAWS left as nodes: ", ", ".join(parts_txt))
	print("STATIC_DRAWS own time: candidate walk %.0f ms, held scans %.0f ms, instance uniforms %.0f ms, taking %.0f ms" % [int(tp[1]) / 1000.0, int(tp[2]) / 1000.0, int(tp[3]) / 1000.0, int(tp[4]) / 1000.0])
	if recording:
		PostCache.save_plan("static", {"det": det, "tk": takes, "sp": spent_rec, "fr": freed_rec, "ret": Vector3i(done, holders.size(), freed)})
	return Vector3i(done, holders.size(), freed)


## The conversion again from a stored plan (post_cache.gd; mesh_merge.gd _replay): the nodes it took are found by their place and
## checked (the same fitness test, the same mesh, the same spot) before anything changes, the bodies are hung beside their
## meshes, and each node goes to a holder under its parent as it did. What a script holds is not scanned for: the plan's key names
## the code. Null: it does not fit this tree and the pass runs in full.
static func _replay(root: Node, plan: Dictionary) -> Variant:
	var tree := root.get_tree()
	var root_id := root.get_instance_id()
	var tk: Array = plan["tk"]
	var nodes: Array = []                          # per take: its node, null when it does not fit
	var bad := 0
	var rt := [Time.get_ticks_usec(), 0, 0, 0, 0, 0, 0]       # replay's own timers: start, resolve, prefetch, take, free, why-not counters
	var why_bad := {}
	for e: Array in tk:
		var g := PostCache.resolve(root, e[0]) as GeometryInstance3D
		var unfit := _unfit(g) if g != null else ""
		if unfit == "children" and g.get_script() == null and _bodies_only(g):
			unfit = ""                                 # (its bodies are hung beside it below, as the pass did before it took it)
		if g == null or (g.get_class() != "MeshInstance3D" and g.get_class() != "MultiMeshInstance3D") or not g.is_inside_tree() \
				or unfit != "" or PostCache.geom_sig(g) != int(e[1]) or (g.global_transform.origin - (e[2] as Vector3)).length_squared() > 0.0001:
			if g != null and g.get_script() != null:
				print("STATIC_DRAWS replay refused: a take is scripted now")
				return null
			var wk := ("unresolved in " + String(root.get_child(int((e[0] as PackedInt32Array)[0])).name) if (e[0] as PackedInt32Array).size() > 0 and int((e[0] as PackedInt32Array)[0]) < root.get_child_count() else "unresolved") if g == null else ("class" if (g.get_class() != "MeshInstance3D" and g.get_class() != "MultiMeshInstance3D") else \
				("not in tree" if not g.is_inside_tree() else (("unfit " + _unfit(g)) if _unfit(g) != "" else ("sig" if PostCache.geom_sig(g) != int(e[1]) else "moved"))))
			why_bad[wk] = int(why_bad.get(wk, 0)) + 1
			nodes.append(null)
			bad += 1
			continue
		nodes.append(g)
	if bad > int(tk.size() * PostCache.MAX_BAD):
		print("STATIC_DRAWS replay refused: %d of %d takes do not fit" % [bad, tk.size()])
		return null
	var dets: Array = []
	for ip: PackedInt32Array in plan["det"]:
		var m := PostCache.resolve(root, ip)
		if m == null or not _bodies_only(m):
			print("STATIC_DRAWS replay refused: a mesh with bodies does not fit")
			return null
		dets.append(m)
	var spents: Array = []
	for ip: PackedInt32Array in plan["sp"]:
		var g := PostCache.resolve(root, ip) as GeometryInstance3D
		if g != null and g.get_script() == null and g.get_child_count() == 0 and g.has_meta(&"chunked") and (g.get_class() == "MeshInstance3D" or g.get_class() == "MultiMeshInstance3D"):
			spents.append(g)
	var conts: Array = []
	for ip: PackedInt32Array in plan["fr"]:
		var n := PostCache.resolve(root, ip)
		if n != null and _plain(n, {}):
			conts.append(n)
	rt[1] = Time.get_ticks_usec() - int(rt[0])
	rt[0] = Time.get_ticks_usec()
	for m: Node in dets:
		_detach(m)
	var cands := {}
	for g: Variant in nodes:
		if g != null:
			cands[(g as Node).get_instance_id()] = g
	await tree.process_frame
	var pre: Dictionary = await _prefetch_params(tree, cands)
	if not is_instance_valid(root):
		return Vector3i.ZERO
	rt[2] = Time.get_ticks_usec() - int(rt[0])
	rt[0] = Time.get_ticks_usec()
	var slice := Time.get_ticks_usec()
	var holders := {}
	var done := 0
	var why_skip := {}
	for g: Variant in spents:
		if is_instance_valid(g) and (g as Node).is_inside_tree() and _anchor(g as Node, root_id, NO_HELD) != null:
			var sp_par := (g as Node).get_parent()
			sp_par.remove_child(g as Node)
			(g as Node).free()
	for k in nodes.size():
		if nodes[k] == null:
			continue
		if Time.get_ticks_usec() - slice > _replay_slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
			if not is_instance_valid(root):
				return Vector3i.ZERO
		var g := nodes[k] as GeometryInstance3D
		if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion() or not g.is_visible_in_tree():
			why_skip["gone or hidden"] = int(why_skip.get("gone or hidden", 0)) + 1
			continue
		var anchor := _anchor(g, root_id, NO_HELD)
		if anchor == null:
			why_skip["no anchor"] = int(why_skip.get("no anchor", 0)) + 1
			continue
		FadeGuard._fix(g)
		var id := g.get_instance_id()
		var params: Variant = pre[id] if pre.has(id) else _params(g)
		if params == null:
			why_skip["params"] = int(why_skip.get("params", 0)) + 1
			continue
		var h: StaticDraws = holders.get(anchor.get_instance_id())
		if h == null:
			h = StaticDraws.new()
			anchor.add_child(h)
			holders[anchor.get_instance_id()] = h
		var t_tk := Time.get_ticks_usec()
		h.take(g, params as Dictionary)
		rt[4] = int(rt[4]) + Time.get_ticks_usec() - t_tk
		t_tk = Time.get_ticks_usec()
		g.get_parent().remove_child(g)
		g.free()
		rt[5] = int(rt[5]) + Time.get_ticks_usec() - t_tk
		done += 1
	rt[3] = Time.get_ticks_usec() - int(rt[0])
	print("STATIC_DRAWS replay: resolve+check %.0f ms, detach+prefetch %.0f ms, takes loop %.0f ms of which take() %.0f ms, free %.0f ms; unfit by: %s; skipped: %s" % [
		int(rt[1]) / 1000.0, int(rt[2]) / 1000.0, int(rt[3]) / 1000.0, int(rt[4]) / 1000.0, int(rt[5]) / 1000.0, why_bad, why_skip])
	var freed := 0
	for n: Variant in conts:
		if is_instance_valid(n) and (n as Node).get_child_count() == 0 and (n as Node).get_parent() != null and not holders.has((n as Node).get_instance_id()):
			var up := (n as Node).get_parent()
			up.remove_child(n as Node)
			(n as Node).free()
			freed += 1
	var fg := root.get_node_or_null("FadeGuard") as FadeGuard
	if fg != null:
		fg.purge()
	return Vector3i(done, holders.size(), freed)


## What every loaded script keeps in a static variable (a builder's list of the pieces it swaps in play, the secrets'
## sites and their nodes): held, two levels deep like the instance variables. The scripts are the cached ones under the
## shipping folders (ResourceLoader.list_directory follows an export's remaps).
static func _drop_statics(tree: SceneTree, cands: Dictionary, held: Dictionary) -> void:
	var dirs: Array[String] = ["res://core/", "res://world/", "res://ui/", "res://autoload/"]
	var slice := Time.get_ticks_usec()
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for e in ResourceLoader.list_directory(d):
			if e.ends_with("/"):
				dirs.append(d + e)
				continue
			if not e.ends_with(".gd"):
				continue
			var path := d + e
			if not ResourceLoader.has_cached(path):
				continue                                   # (never loaded this night: it holds nothing)
			var sc := load(path) as GDScript
			if sc == null:
				continue
			for p in sc.get_property_list():
				var t := int(p.type)
				if t != TYPE_NIL and t != TYPE_OBJECT and t != TYPE_ARRAY and t != TYPE_DICTIONARY:
					continue
				var nm := String(p.name)
				if nm.begins_with("script/") or nm.contains("/"):
					continue
				MeshMerge._drop_in(sc.get(nm), cands, 0, held)
			if Time.get_ticks_usec() - slice > _slice(tree):
				await tree.process_frame
				slice = Time.get_ticks_usec()


## A hidden original MeshChunks cut into cells beside it (its "<name>_chunk_x_y" meshes, its "<name>_cell_x_y_z" batches).
static func _cut(g: Node) -> bool:
	var a := String(g.name) + "_chunk_"
	var b := String(g.name) + "_cell_"
	for s in g.get_parent().get_children():
		var nm := String(s.name)
		if nm.begins_with(a) or nm.begins_with(b):
			return true
	return false


## A mesh whose children are only its collision (a rock's RockBody, a glTF piece's -col body): bodies with no script,
## holding shapes and nothing else.
static func _bodies_only(mi: Node) -> bool:
	for b in mi.get_children():
		if b.get_class() != "StaticBody3D" or b.get_script() != null:
			return false
		for cs in b.get_children():
			if (cs.get_class() != "CollisionShape3D" and cs.get_class() != "CollisionPolygon3D") or cs.get_script() != null \
					or cs.get_child_count() > 0:
				return false
	return true


## Its bodies hung beside it, where they stand (the collision is the same, in the same place; only the mesh above them
## goes). Returns how many moved.
static func _detach(mi: Node) -> int:
	var par := mi.get_parent()
	var n := 0
	for b in mi.get_children():
		var body := b as Node3D
		var xf := body.global_transform
		mi.remove_child(body)
		par.add_child(body)
		body.global_transform = xf
		n += 1
	return n


## 0: not geometry and nothing to walk into; 1: a geometry node; 2: a node to walk into.
static func _kind(c: Node) -> int:
	if c is GeometryInstance3D:
		return 1
	if c is Node3D and c.get_child_count() > 0:
		return 2
	return 0


## Why `g` must stay a node ("" when it may go).
static func _unfit(g: GeometryInstance3D) -> String:
	if g.get_script() != null:
		return "script"
	if g.get_child_count() > 0:
		return "children"
	if not g.visible:
		return "hidden"
	if RUNTIME_NAMES.has(g.name):
		return "looked up by name"
	if not g.visibility_parent.is_empty():
		return "visibility parent"
	for gr in g.get_groups():
		if not String(gr).begins_with("cull_") and not BUILD_GROUPS.has(gr):
			return "group " + String(gr)
	if g.has_meta(&"live_pool"):
		return "live pool"
	if g is MultiMeshInstance3D:
		var mm := (g as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			return "empty"
		return ""
	var mi := g as MeshInstance3D
	if mi.mesh == null:
		return "empty"
	if mi.skin != null or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0):
		return "skinned"
	if mi.mesh is ArrayMesh:
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_BONES:
				return "skinned"
	return ""


## Exactly a Node3D with nothing that marks it: no script, group or meta, held by none, not a name the game finds.
static func _plain(n: Node, held: Dictionary) -> bool:
	if n.get_class() != "Node3D" or n.get_script() != null or not n.get_groups().is_empty() or held.has(n.get_instance_id()) \
			or RUNTIME_NAMES.has(n.name) or not (n as Node3D).visible:
		return false
	for m in n.get_meta_list():
		if m != &"fade_standin":                       # (the fade guard's note on a stand-in's parent: its own, done with)
			return false
	return true


## The node `g`'s holder goes under: its own parent, so whatever moves, hides, shows or frees any node above it (a
## tween on a lid's holder, a lambda that hides a group, an area streamed out) does the same to its instance; for
## FLAT_PARTS the part itself (the flora: its chunks never move, its runtime users read the Draws). Null when a held
## node stands above `g` below its part (a part a system keeps as its host is no reason: it parents, it does not move
## its pieces; the secrets' part, which does, is in SKIP_PARTS).
static func _anchor(g: Node, root_id: int, held: Dictionary) -> Node:
	var n := g.get_parent()
	var part: Node = null
	var held_below := false                            # a held node under the part (a held part itself is a host: no stop)
	while n != null and n.get_instance_id() != root_id:
		if part != null and held.has(part.get_instance_id()):
			held_below = true
		part = n
		n = n.get_parent()
	if part == null or held_below:
		return null                                    # (straight under the root: no part to hold it; or held above)
	return part if FLAT_PARTS.has(part.name) else g.get_parent()


## The instance uniforms `g` draws with (copied to its instance); {} when its materials have none, null when they have
## some the renderer does not list yet (left as a node).
static func _params(g: GeometryInstance3D) -> Variant:
	var any := false
	for m in _materials(g):
		if _has_inst(m):
			any = true
			break
	if not any:
		return {}
	var out := {}
	var rid := g.get_instance()
	var lst: Array = RenderingServer.instance_geometry_get_shader_parameter_list(rid)
	if lst.is_empty():
		return null
	for p: Dictionary in lst:
		var nm := StringName(p.get("name", ""))
		if nm != &"":
			out[nm] = RenderingServer.instance_geometry_get_shader_parameter(rid, nm)
	return out


## _params for every candidate whose materials have instance uniforms, read on the render thread in one call (asked from
## here, each list and value waited for the renderer when it runs on its own thread: core/util/render_read.gd).
## id -> {} / null as _params gives it.
static func _prefetch_params(tree: SceneTree, cands: Dictionary) -> Dictionary:
	var ids: Array = []
	var rids: Array = []
	for id: int in cands.keys():
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c is GeometryInstance3D):
			continue
		for m in _materials(c as GeometryInstance3D):
			if _has_inst(m):
				ids.append(id)
				rids.append((c as GeometryInstance3D).get_instance())
				break
	if ids.is_empty():
		return {}
	var got: Variant = await RenderRead.run(tree, func() -> Array:
		var out: Array = []
		for r: RID in rids:
			var lst: Array = RenderingServer.instance_geometry_get_shader_parameter_list(r)
			if lst.is_empty():
				out.append(null)
				continue
			var d := {}
			for p: Dictionary in lst:
				var nm := StringName(p.get("name", ""))
				if nm != &"":
					d[nm] = RenderingServer.instance_geometry_get_shader_parameter(r, nm)
			out.append(d)
		return out)
	var res := {}
	if got is Array and (got as Array).size() == ids.size():
		for k in ids.size():
			res[ids[k]] = (got as Array)[k]
	return res


static func _materials(g: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	if g.material_override != null:
		out.append(g.material_override)
	if g.material_overlay != null:
		out.append(g.material_overlay)
	var mesh: Mesh = null
	if g is MultiMeshInstance3D:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	else:
		mesh = (g as MeshInstance3D).mesh
		for s in (g as MeshInstance3D).get_surface_override_material_count():
			var m := (g as MeshInstance3D).get_surface_override_material(s)
			if m != null:
				out.append(m)
	if mesh != null and g.material_override == null:
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			if m != null:
				out.append(m)
	return out


static var _inst_cache := {}           ## Shader instance id -> has instance uniforms


static func _has_inst(m: Material) -> bool:
	var cur := m
	var depth := 0
	while cur != null and depth < 4:
		if cur is ShaderMaterial and (cur as ShaderMaterial).shader != null:
			var sh := (cur as ShaderMaterial).shader
			var id := sh.get_instance_id()
			if not _inst_cache.has(id):
				_inst_cache[id] = sh.code.contains("instance uniform")
			if bool(_inst_cache[id]):
				return true
		cur = cur.next_pass
		depth += 1
	return false


static func forget() -> void:
	_inst_cache.clear()
