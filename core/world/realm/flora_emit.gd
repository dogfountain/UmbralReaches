extends RefCounted
## Nodes of the Realm flora: the placement's final buffers (kind -> chunk -> 16 floats per plant,
## origin relative to the chunk node) become one MultiMeshInstance3D per (kind, mesh part, chunk),
## the trunks' colliders and the far canopy shells. Split from realm_flora.gd, which places.
##
## One chunk node per 24 m (undergrowth and the stones in the turf) or 32 m (tall trees); the stones
## share the undergrowth's chunk node and its StaticBody (they used to open a Node3D of their own
## for every stone variant in every chunk).

const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const TreeBody := preload("res://core/world/realm/tree_body.gd")
const FloraAssets := preload("res://core/world/realm/flora/flora_assets.gd")

const CHUNK := 24.0                    ## undergrowth chunks
const TREE_CHUNK := 32.0               ## tree chunks
const FAR_UNDER := 8.0                 ## the far mesh begins this much nearer than the near tree's end (solid under its fade)
const NEAR_END := 38.0                 ## chunk-origin distance where big trees swap to their @far meshes
const STONE_RANGE := 80.0
const STONE_SIZES := [Vector3(0.55, 0.34, 0.48), Vector3(0.9, 0.5, 0.75)]

## species groups: visibility range end (0 = none: the camera far plane, 82 m, ends them),
## shadows, keep-off path distance (m from the path edge), clearance from sites
const STYLE := {
	# (25 Nov, the 10x triangle order was sized at High, detail 2, range x1.12 (x1.0 since 26 Nov, the 144 fps order): grass 46 -> 41 and tall grass 62 -> 55
	# reach at High what they did at Medium)
	"grass": [41.0, false, 1.0, 0.6], "tallgrass": [55.0, false, 3.0, 0.8], "flowers": [44.0, false, 3.0, 0.6],
	"heather": [60.0, false, 3.0, 0.6], "fern": [78.0, false, 3.0, 1.0], "shrub": [120.0, false, 3.5, 1.5],
	"bramble": [100.0, false, 3.5, 2.0], "litter": [32.0, false, 3.0, 0.8], "moss": [34.0, false, 3.0, 0.8],
	"mushroom": [26.0, false, 3.0, 0.8], "glowcap": [60.0, false, 3.0, 0.8], "reeds": [90.0, false, 3.0, 0.8],
	"cattail": [90.0, false, 3.0, 0.8], "log": [110.0, true, 3.5, 3.0], "stump": [96.0, false, 3.0, 1.5],
	"roots": [80.0, false, 3.0, 1.5],
	"stone": [80.0, false, 1.2, 1.0],                                  # stones in the turf (_place_stones)
	"oak": [0.0, true, 3.5, 0.0], "birch": [0.0, true, 3.0, 0.0], "pine": [0.0, true, 3.0, 0.0],
	"willow": [0.0, true, 3.0, 0.0], "snag": [0.0, true, 3.0, 0.0], "sapling": [140.0, false, 3.0, 1.5],
	"fruit": [0.0, true, 3.0, 0.0], "cypress": [0.0, true, 3.0, 0.0], "yew": [0.0, true, 3.5, 0.0], "windtree": [0.0, true, 3.0, 0.0],
	"gorse": [110.0, false, 3.0, 1.2], "deadbush": [100.0, false, 3.0, 1.2], "ashdrift": [34.0, false, 2.0, 0.8],
	"cinders": [30.0, false, 2.5, 0.8], "lily": [70.0, false, 1.0, 0.5], "scaffold": [90.0, false, 3.0, 2.0],
}

## The regions' own stone (LOOKS props), per m2 at full look weight. [mesh, size, style
## override ("" = the look's), sink fraction, visibility range, collides]
const PROPS := {
	"rubble": ["boulder", Vector3(0.42, 0.26, 0.36), "", 0.3, 40.0, false],
	"block": ["slab", Vector3(1.15, 0.6, 0.72), "granite", 0.12, 64.0, true],
	"slag": ["boulder", Vector3(0.95, 0.5, 0.8), "ash", 0.35, 56.0, false],
	"headstone": ["slab", Vector3(0.55, 0.78, 0.16), "granite", 0.1, 48.0, false],
	"cairn": ["cairn", Vector3(0.95, 1.25, 0.9), "granite", 0.05, 72.0, true],
}

const FADE_BAND := 6.0                 ## realm_foliage.gdshader thins over fade_end .. fade_end + 6
const PLANT_REACH := 17.0              ## a 24 m chunk's half diagonal: a per-plant fade's chunk is culled this much after its band
const TREE_REACH := 23.0               ## a 32 m tree chunk's half diagonal: a Blender tree LOD's chunk is drawn this far past its band
const IMP_CELL := 2                    ## the far impostor cards of 2 x 2 tree chunks share one batch (one draw, not four; 144 fps order, 26 Nov)
const IMP_REACH := TREE_REACH * 2.0    ## a 64 m cell's half diagonal
const LOD_BAND := 8.0                  ## metres a Blender tree's LOD hands over to the next across (its shader's dither)

## Undergrowth share kept and range scale per detail level (0 low, 1 medium, 2 high). Medium is the
## look as built. Low keeps 60 % of the undergrowth (evenly: instance order is shuffled per chunk)
## and pulls its ranges in by a fifth; trees keep every instance, their leaf cards stop casting.
# (26 Nov, the 144 fps order: High drew 100 % at x1.12 and was the pixel-bound level; 90 % at x1.0 trims the far fringe, the near ring is untouched
# because the per-plant distance thinning (grass material thin_from / thin_keep) does the real work)
const DETAIL_DENSITY := [0.6, 1.0, 0.9]
const DETAIL_RANGE := [0.8, 1.0, 1.0]
const FIGHT_DENSITY := 0.6             ## boss fights: share of the undergrowth drawn
const FIGHT_RANGE := 0.5               ## boss fights: undergrowth draw range scale


## Which chunk size and tag a plant kind sits in: [chunk size, tag (1 = tall tree chunk)].
static func chunk_of(id: String) -> Vector2:
	var tall := bool(TreeGen.kind(id).tall)
	return Vector2(TREE_CHUNK if tall else CHUNK, 1.0 if tall else 0.0)


static func _chunk(host: Node3D, chunks: Dictionary, key: Vector3i, csize: float, ground: Callable) -> Node3D:
	var ch: Node3D = chunks.get(key)
	if ch == null:
		ch = Node3D.new()
		ch.name = "%s_%d_%d" % ["Trees" if key.z == 1 else ("Cells" if key.z == 2 else "Chunk"), key.x, key.y]
		ch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # (static: see _batch)
		host.add_child(ch)
		var cx := (key.x + 0.5) * csize
		var cz := (key.y + 0.5) * csize
		ch.position = Vector3(cx, ground.call(cx, cz), cz)
		chunks[key] = ch
	return ch


static func _basis_at(buf: PackedFloat32Array, o: int) -> Basis:
	return Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))


static var _lod_ready := {}            ## kind key -> mesh with LODs made for this emit


## LODs for every [kind key, solid mesh] pair, generated at once on the worker pool
## (ImporterMesh.generate_lods is native and independent per mesh -- about 40 ms for all of them on
## eight cores, against ~3 ms a mesh to read them back from disk); the arrays are read and the
## mesh built on the main thread.
static func _prefetch_lods(pairs: Array) -> void:
	var todo: Array = []
	for p: Array in pairs:
		if not _lod_ready.has(p[0]):
			todo.append([p[0], p[1], _importer(p[1])])
	if todo.is_empty():
		return
	var tl := Time.get_ticks_usec()
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: (todo[i][2] as ImporterMesh).generate_lods(25.0, 60.0, []), todo.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for t: Array in todo:
		_lod_ready[t[0]] = _with_materials((t[2] as ImporterMesh).get_mesh(), t[1])
	Realm.prof_add("gen: with_lods", tl)


static func _importer(m: Mesh) -> ImporterMesh:
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		var arrays := m.surface_get_arrays(s)
		if arrays[Mesh.ARRAY_INDEX] == null:
			# LOD generation needs an index buffer
			var idx := PackedInt32Array()
			idx.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			for i in idx.size():
				idx[i] = i
			arrays[Mesh.ARRAY_INDEX] = idx
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, m.surface_get_material(s))
	return im


static func _with_materials(m: Mesh, solid: Mesh) -> Mesh:
	for i in m.get_surface_count():
		if m.surface_get_material(i) == null:
			m.surface_set_material(i, solid.surface_get_material(i))
	return m


static func emit(host: Node3D, items: Dictionary, stones: Dictionary, canopy: Dictionary, ground: Callable, prop_mesh: Callable) -> Vector2i:
	var chunks := {}                    # Vector3i(x, z, tall) -> Node3D
	var bodies := {}                    # Vector3i -> StaticBody3D
	var counts := Vector2i.ZERO
	var imps := {}                      # "mesh id|cell x|cell z" -> the cell's impostor batch (_imp_add)
	var rs := RealmStream.of(host.get_parent())       # (realm_stream.gd: the plain undergrowth far from the wake is built after the cover lifts)
	var hide_args: Array = []
	for a in OS.get_cmdline_user_args():           # perf probes: --flora-hide=oak,grass,s,c
		if a.begins_with("--flora-hide="):
			hide_args.append(a.trim_prefix("--flora-hide=").split(","))
	var lods: Array = []
	for id: String in items:
		var kd: Dictionary = TreeGen.kind(id)
		if kd.get("blender", false):
			continue                                   # modelled in Blender: its own LOD meshes (FloraAssets)
		if kd.solid != null:
			lods.append([id, kd.solid])
		if bool(kd.tall) and id.substr(0, id.rfind("_")) in TreeGen.FAR:
			var fk: Dictionary = TreeGen.kind(id + "@far")
			if fk.solid != null:
				lods.append([id + "@far", fk.solid])
	_prefetch_lods(lods)
	for id: String in items:
		var d: Dictionary = TreeGen.kind(id)
		var sp := id.substr(0, id.rfind("_"))
		var st: Array = STYLE[sp]
		var tall := bool(d.tall)
		var csize := TREE_CHUNK if tall else CHUNK
		var meshes: Array = []          # [mesh, tag, range begin, range end]
		var swap := tall and sp in TreeGen.FAR
		var fade_end := float(d.get("fade_end", NEAR_END))   # per crown (TreeGen): a wide crown holds its near mesh longer, so it does not pop whole
		var near_end := fade_end if swap else float(st[0])
		var authored := bool(d.get("blender", false))
		if authored and swap:
			# a Blender tree's chain (FloraAssets): LOD0 to its fade_end, LOD1, LOD2, then the crossed-card impostor to the far tree end;
			# each starts solid FAR_UNDER m inside the one before it fades (one dither band at a time, no hole, no pop)
			var l1: Array = (d.lods as Array)[0]
			var l2: Array = (d.lods as Array)[1]
			for e: Array in [[d.solid, "s", 0.0, fade_end], [d.cards, "c", 0.0, fade_end],
					[l1[0], "s1", fade_end, FloraAssets.LOD1_END], [l1[1], "c1", fade_end, FloraAssets.LOD1_END],
					[l2[0], "fs", FloraAssets.LOD1_END, FloraAssets.LOD2_END], [l2[1], "fc", FloraAssets.LOD1_END, FloraAssets.LOD2_END],
					[d.get("imp"), "im", FloraAssets.LOD2_END, 0.0]]:
				if e[0] != null:
					meshes.append(e)
		elif authored:
			if d.solid != null:
				meshes.append([d.solid, "s", 0.0, near_end])
			if d.cards != null:
				# grass: the near clump ("cn") and the far clump ("cf") of the same plants, swapped plant by plant (_set_range)
				meshes.append([d.cards, "cn" if d.get("far") != null else "c", 0.0, near_end])
			if d.get("far") != null:
				meshes.append([d.far, "cf", 0.0, near_end])
		else:
			if d.solid != null:
				meshes.append([_lod_ready[id], "s", 0.0, near_end])
			if d.cards != null:
				meshes.append([d.cards, "c", 0.0, near_end])
		if swap and not authored:
			var fd: Dictionary = TreeGen.kind(id + "@far")
			if fd.solid != null:
				meshes.append([_lod_ready[id + "@far"], "fs", fade_end, 0.0])
			if fd.cards != null:
				meshes.append([fd.cards, "fc", fade_end, 0.0])
		var per: Dictionary = items[id]
		# plain undergrowth (no collider, nothing a secret or a boss edits: no tree, log, stump, bramble) is handed to the stream
		var late_ok := rs != null and not tall and sp != "bramble" and not TreeBody.is_tree(id) and not (float(d.r) > 0.0 and (sp == "log" or sp == "stump")) and float(st[0]) > 0.0
		for key: Vector3i in per:
			if late_ok:
				var at := Vector2((key.x + 0.5) * csize, (key.y + 0.5) * csize)
				var job := func() -> bool:
					return _late_piece(host, chunks, ground, id, sp, st, meshes, authored, key, csize, per, hide_args)
				RealmStream.submit(host.get_parent(), at, csize * 0.71, float(st[0]) * 1.5 + 30.0, job, "flora:" + id)
				continue
			# (packed arrays are shared on assignment: the editors rewrite this copy in place -- the
			# clearings, the withering -- and the placement's own buffers stay as placed)
			var buf: PackedFloat32Array = (per[key] as PackedFloat32Array).duplicate()
			var ch := _chunk(host, chunks, key, csize, ground)
			var n := buf.size() / 16
			for m: Array in meshes:
				if m[1] == "im" and authored and swap:
					_imp_add(imps, ch, buf, n, id, m, csize, ground)
					continue
				counts.x += 1
				_batch(ch, buf, n, "Flora_%s_%s" % [id, m[1]], m[0], m[1], m[2], m[3], [sp, m[1], tall, m[3], n], st, swap, hide_args, authored)
			# a tree's wood where the wanderer walks (roots, the trunk's flare, low limbs: TreeBody), every tree species,
			# saplings too (only the trunk's core cylinder below was solid: the roots and limbs round it walked through)
			if TreeBody.is_tree(id) and not (d.get("col", []) as Array).is_empty():
				var tb := _body(ch, bodies, key)
				for i in n:
					var o := i * 16
					var txf := Transform3D(_basis_at(buf, o), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
					counts.y += TreeBody.add(tb, d, txf)
			# collision: tall trunks, logs, stumps
			var solid_r: float = d.r
			if solid_r > 0.0 and ((tall and float(d.h) > 4.0) or sp == "log" or sp == "stump"):
				var body := _body(ch, bodies, key)
				for i in n:
					var o := i * 16
					var sc := Vector3(buf[o], buf[o + 4], buf[o + 8]).length()
					var org := Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
					var cs := CollisionShape3D.new()
					if sp == "log":
						var bx := BoxShape3D.new()
						bx.size = Vector3(float(d.spread) * 2.0 * sc, solid_r * 1.6 * sc, solid_r * 1.6 * sc)
						cs.shape = bx
						var bas := _basis_at(buf, o)
						cs.transform = Transform3D(bas.orthonormalized(), org + bas.y.normalized() * solid_r * 0.55 * sc)
					else:
						var cy := CylinderShape3D.new()
						# (its flat top is in the hands' reach from a jump: the body is in Groups.NO_LEDGE, so it is never
						# caught as a ledge. Kept short: the wildlife's ground rays would land birds on a taller one.)
						var hh := 3.5 if sp != "stump" else float(d.h) * sc
						cy.radius = solid_r * sc * (0.95 if sp != "stump" else 1.0)
						cy.height = hh
						cs.shape = cy
						cs.position = org + Vector3(0, hh * 0.5, 0)
					body.add_child(cs)
					counts.y += 1
	for ik: String in imps:
		var e: Dictionary = imps[ik]
		var ich := _chunk(host, chunks, e.cell, TREE_CHUNK * IMP_CELL, ground)
		counts.x += 1
		var sp0: String = String(e.id).substr(0, String(e.id).rfind("_"))
		_batch(ich, e.buf, int(e.n), "Flora_%s_im" % e.id, e.mesh, "im", e.m[2], e.m[3], [sp0, "im", true, e.m[3], int(e.n)], STYLE[sp0], true, hide_args, true, IMP_REACH)
	for key: String in stones:
		var mesh: Mesh = prop_mesh.call(key)
		var kind := key.split("|")[0]
		var pr: Array = PROPS.get(kind, ["", STONE_SIZES[0], "", 0.0, STONE_RANGE, false])
		var per: Dictionary = stones[key]
		for ck: Vector3i in per:
			if rs != null and not bool(pr[5]):
				var at := Vector2((ck.x + 0.5) * CHUNK, (ck.y + 0.5) * CHUNK)
				var sjob := func() -> bool:
					return _late_stone(host, chunks, ground, key, mesh, kind, pr, ck, per, hide_args)
				RealmStream.submit(host.get_parent(), at, CHUNK * 0.71, float(pr[4]) * 1.5 + 30.0, sjob, "stone:" + key)
				continue
			var buf: PackedFloat32Array = per[ck]
			var ch := _chunk(host, chunks, ck, CHUNK, ground)
			var n := buf.size() / 16
			counts.x += 1
			var mmi := _batch(ch, buf, n, "Flora_%s_s" % key.replace("|", "_"), mesh, "stone", 0.0, float(pr[4]), ["stone", "s", false, float(pr[4]), n], STYLE["stone"], false, hide_args)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind != "cairn" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if bool(pr[5]):
				# cairns and cut blocks are knee-high or more: the walker goes round them
				var body := _body(ch, bodies, ck)
				var sz: Vector3 = pr[1]
				for i in n:
					var o := i * 16
					var bas := _basis_at(buf, o)
					var sc := bas.get_scale().x
					var cs := CollisionShape3D.new()
					var bx := BoxShape3D.new()
					bx.size = Vector3(sz.x * (0.75 if kind == "cairn" else 0.95), sz.y, sz.z * (0.75 if kind == "cairn" else 0.95)) * sc
					cs.shape = bx
					cs.transform = Transform3D(bas.orthonormalized(), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]) + bas.y.normalized() * sz.y * sc * 0.5)
					body.add_child(cs)
	counts.x += FarDetail.shells(host, canopy, TREE_CHUNK, ground)
	if host.get_node_or_null(^"FloraCam") == null:
		host.add_child(preload("res://core/world/realm/flora/flora_cam.gd").new())   # (flora_cam for the Blender trees' LOD hand-over)
	_lod_ready.clear()
	if rs != null:
		rs.commit()                         # (the jobs near the wake and the warm tour's stops run now, the rest wait for the cover to lift)
	if not preload("res://core/world/realm/gen_cache.gd").dev():
		# the placement buffers (RealmFlora's: about 570,000 instances, ~37 MB) live in the MultiMeshes now; past this
		# only the tests read them (instance_list, built_digest), and a packed game has none. A stream still holds jobs that
		# read them: they go when the last job has run.
		if rs != null and rs.pending() > 0:
			rs.drained.connect(func() -> void:
				items.clear()
				stones.clear()
				canopy.clear(), CONNECT_ONE_SHOT)
		else:
			items.clear()
			stones.clear()
			canopy.clear()
	return counts


## One kind's plain undergrowth in one chunk, built by the stream: its batches, then what the passes after the build would
## have done to them (`late`). True: the job is done in one step.
static func _late_piece(host: Node3D, chunks: Dictionary, ground: Callable, id: String, sp: String, st: Array, meshes: Array, authored: bool, key: Vector3i, csize: float, per: Dictionary, hide_args: Array) -> bool:
	if not is_instance_valid(host) or not host.is_inside_tree() or not per.has(key):
		return true
	var buf: PackedFloat32Array = (per[key] as PackedFloat32Array).duplicate()
	var ch := _chunk(host, chunks, key, csize, ground)
	var n := buf.size() / 16
	var made: Array = []
	for m: Array in meshes:
		made.append(_batch(ch, buf, n, "Flora_%s_%s" % [id, m[1]], m[0], m[1], m[2], m[3], [sp, m[1], false, m[3], n], st, false, hide_args, authored))
	late(host, made)
	return true


## A batch of stones in the turf (no collider) in one chunk, built by the stream.
static func _late_stone(host: Node3D, chunks: Dictionary, ground: Callable, key: String, mesh: Mesh, kind: String, pr: Array, ck: Vector3i, per: Dictionary, hide_args: Array) -> bool:
	if not is_instance_valid(host) or not host.is_inside_tree() or not per.has(ck):
		return true
	var buf: PackedFloat32Array = per[ck]
	var ch := _chunk(host, chunks, ck, CHUNK, ground)
	var n := buf.size() / 16
	var mmi := _batch(ch, buf, n, "Flora_%s_s" % key.replace("|", "_"), mesh, "stone", 0.0, float(pr[4]), ["stone", "s", false, float(pr[4]), n], STYLE["stone"], false, hide_args)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind != "cairn" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	late(host, [mmi])
	return true


## What a batch built after the post-build passes must still be given: the detail level the host is at, the plants the
## secrets cleared (`clear_discs`, kept on the host by Kit.flush_flora), and, once the night's nodes are drawn without nodes
## (StaticDraws), the same for it. The host's `flora_serial` tells the boss fights' lists (flora_fight.gd) to collect again.
static func late(host: Node3D, made: Array) -> void:
	host.set_meta(&"flora_serial", int(host.get_meta(&"flora_serial", 0)) + 1)
	var dk := int(host.get_meta(&"detail", -1))
	if dk >= 0:
		var d := dk % 10
		var dr := detail_args(d, dk >= 10)
		for n: Variant in made:
			if n is MultiMeshInstance3D:
				detail_one(n as MultiMeshInstance3D, d, dr.x, dr.y)
	var discs: Array = host.get_meta(&"clear_discs", [])
	if not discs.is_empty() and not made.is_empty():
		clear_in_chunk((made[0] as Node).get_parent() as Node3D, discs, made)
	if host.has_meta(&"late_draws") or host.get_node_or_null(^"Draws") != null:
		for n: Variant in made:
			if n is GeometryInstance3D:
				StaticDraws.take_late(host, n as GeometryInstance3D)


## The plants of one flora chunk node inside the discs (x, z, radius; world) cleared: `only` names the batches to look at.
static func clear_in_chunk(ch: Node3D, discs: Array, only: Array) -> int:
	var n := 0
	var c3 := ch.position
	var near: Array = []
	for d: Vector3 in discs:
		if Vector2(c3.x, c3.z).distance_to(Vector2(d.x, d.y)) < d.z + 34.0:
			near.append(Vector3(d.x - c3.x, d.y - c3.z, d.z * d.z))     # chunk-local, radius squared
	if near.is_empty():
		return 0
	for mmi_n in only:
		if not (mmi_n is MultiMeshInstance3D):
			continue
		var mm := (mmi_n as MultiMeshInstance3D).multimesh
		if mm == null or not mm.has_meta("cpu_buffer"):
			continue
		var buf: PackedFloat32Array = mm.get_meta("cpu_buffer")
		var hit := false
		var stride := 16 if mm.use_colors else 12
		for i in mm.instance_count:
			var o := i * stride
			var lx := buf[o + 3]
			var lz := buf[o + 11]
			for d: Vector3 in near:
				var dx := lx - d.x
				var dz := lz - d.y
				if dx * dx + dz * dz < d.z:
					for k: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
						buf[o + k] = 0.0
					buf[o + 7] -= 50.0
					hit = true
					n += 1
					break
		if hit:
			mm.buffer = buf
			mm.set_meta("cpu_buffer", buf)
	return n


## A tree chunk's far impostor cards, moved into the 2 x 2 chunk cell they share (their transforms are chunk-relative: rebased
## to the cell's centre). The batches of one mesh in one cell are one draw.
static func _imp_add(imps: Dictionary, ch: Node3D, buf: PackedFloat32Array, n: int, id: String, m: Array, csize: float, ground: Callable) -> void:
	var kx := floori(ch.position.x / csize / IMP_CELL)
	var kz := floori(ch.position.z / csize / IMP_CELL)
	var cx := (kx + 0.5) * csize * IMP_CELL
	var cz := (kz + 0.5) * csize * IMP_CELL
	var origin := Vector3(cx, float(ground.call(cx, cz)), cz)
	var d := ch.position - origin
	var ik := "%d|%d|%d" % [(m[0] as Object).get_instance_id(), kx, kz]
	var e: Dictionary = imps.get(ik, {})
	if e.is_empty():
		e = {"mesh": m[0], "m": m, "id": id, "buf": PackedFloat32Array(), "n": 0, "cell": Vector3i(kx, kz, 2)}
		imps[ik] = e
	var out := buf.duplicate()
	for i in n:
		var o := i * 16
		out[o + 3] += d.x
		out[o + 7] += d.y
		out[o + 11] += d.z
	var eb: PackedFloat32Array = e.buf    # (a packed array is a value: append to the copy, then store it back)
	eb.append_array(out)
	e.buf = eb
	e.n = int(e.n) + n


static func _body(ch: Node3D, bodies: Dictionary, key: Vector3i) -> StaticBody3D:
	var body: StaticBody3D = bodies.get(key)
	if body == null:
		body = StaticBody3D.new()
		body.name = "FloraBody"
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		body.add_to_group(Groups.NO_LEDGE)
		ch.add_child(body)
		bodies[key] = body
	return body


## One MultiMeshInstance3D for a kind's part in a chunk: `buf` is written whole (Metal reads
## incremental writes back stale), kept as meta cpu_buffer for the editors (clearings, withering).
static func _batch(ch: Node3D, buf: PackedFloat32Array, n: int, nm: String, mesh: Mesh, tag: String, rb: float, re: float, info: Array, st: Array, swap: bool, hide_args: Array, authored := false, reach := TREE_REACH) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buf
	if tag != "stone":
		mm.set_meta("cpu_buffer", buf)      # (the stones in the turf are not cleared by the editors)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	# Static: nothing here ever moves. A MultiMesh entering the tree with the project's physics interpolation on makes the
	# renderer set up interpolation for its buffer and wait on the GPU for it (12-20 ms for the first add of a frame, ~0.2 ms
	# for the rest, against 6-35 us with it off; umbral-donts, Static MultiMeshes).
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.multimesh = mm
	mmi.set_meta("site_owned", true)        # placed clear of sites already: cull_scatter skips it
	if authored:
		mmi.set_meta(&"authored", true)      # a Blender kind: its LOD chain is its own (flora_fight.gd leaves its middle LODs' ranges)
	var sp: String = info[0]
	var tall: bool = info[2]
	if tag == "stone":
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 1.0
		mmi.lod_bias = 0.5
		mmi.visibility_range_end = re
		mmi.visibility_range_end_margin = 6.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.add_to_group(Groups.CULL_SKIP)
		mmi.set_meta(&"flora", info + [0])
		ch.add_child(mmi)
		return mmi
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(st[1]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tag == "fs" or tag == "fc" or tag == "s1" or tag == "c1" or tag == "im":
		# far trees start 38 m from their chunk centre; moon shadows fade out from ~23 m
		# and end at 30 m (LightPolicy), so a far tree's shadow is never seen, but it was
		# drawn into both shadow splits every frame (a Blender tree's LOD1, LOD2 and impostor alike)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for h: PackedStringArray in hide_args:
		if sp in h or tag in h:
			mmi.visible = false
	mmi.extra_cull_margin = 1.5
	if tag == "s" or tag == "fs":
		mmi.lod_bias = 0.45                # trunks and branches simplify early; cards never do
	if swap and authored:
		# A Blender tree's LOD chain dissolves IN ITS SHADER, tree by tree: each LOD keeps a pixel where an interleaved-gradient value is
		# over its fade-out share and the next LOD keeps exactly the pixels it gives up (the same value, the same band), so the two never
		# draw the same pixel twice nor leave one empty, and nothing is drawn blended (the engine's FADE_SELF drew a fading MultiMesh in the
		# transparent pass: every card of a near crown went see-through when its chunk's box sat in the band). The engine range only culls
		# the chunk, a tree chunk's half diagonal past the band, with no fade of its own (FadeGuard leaves it: meta fade_end).
		var rk := StreamingQuality.range_k()
		var far_end := StreamingQuality.far_tree_end() * rk
		var b := rb * rk
		var e := re * rk if re > 0.0 else far_end
		var band := Vector4(maxf(b - LOD_BAND, 0.0), b, e - (LOD_BAND if re > 0.0 else 20.0), e)
		mmi.material_override = FloraAssets.ranged_lod(mesh.surface_get_material(0), band)
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.visibility_range_begin = maxf(0.0, band.x - reach)
		mmi.visibility_range_begin_margin = 0.0
		mmi.visibility_range_end = band.w + reach
		mmi.visibility_range_end_margin = 0.0
		mmi.set_meta(&"fade_end", true)
	elif swap:
		# Luke, 8 Nov: the near tree dissolves in over its far mesh (it switched in whole at NEAR_END while the far
		# one dithered out). The far mesh stays solid under it from FAR_UNDER metres inside the near tree's fade and
		# goes in one step where the near tree is already whole, so the dissolve never shows a hole (two dithers over
		# one band punch the same holes); the far meshes still fade out at the horizon's end (canopy shell beyond)
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if rb <= 0.0:
			mmi.visibility_range_end = re
			mmi.visibility_range_end_margin = 6.0
		else:
			mmi.visibility_range_begin = maxf(1.0, rb - FAR_UNDER)
			mmi.visibility_range_begin_margin = 0.0
			mmi.set_meta(&"cut_begin", true)             # fade_guard.gd leaves this edge a cut
			mmi.visibility_range_end = re if re > 0.0 else (StreamingQuality.far_card_end() if tag == "fc" else StreamingQuality.far_tree_end())
			mmi.visibility_range_end_margin = 6.0 if re > 0.0 else 20.0
	elif re > 0.0:
		if authored:
			# a Blender plant fades by its own distance (stems and cards together): its material carries the range (one copy per kind
			# and range: FloraAssets.ranged), the detail level and the fights scale it by the global flora_range_k; _set_range keeps
			# the chunk's engine range in step
			mmi.set_meta(&"plant_fade", re)
			var sw := minf(FloraAssets.GRASS_SWAP, re * 0.6)
			mmi.material_override = FloraAssets.ranged(mesh.surface_get_material(0), re, sw if tag == "cn" else (-sw if tag == "cf" else 0.0))
		_set_range(mmi, tag, re)
	elif tall:
		mmi.visibility_range_end = StreamingQuality.far_tree_end()       # dead trees, cypresses... fade out at the horizon's edge
		mmi.visibility_range_end_margin = 30.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if not tall:
		mmi.layers = LightPolicy.NO_FIRE_LAYER     # undergrowth: seen and lit as before, left out of the fire shadow
	mmi.add_to_group(Groups.CULL_SKIP)
	mmi.set_meta(&"flora", info + [int(mmi.cast_shadow)])
	ch.add_child(mmi)
	return mmi


## Undergrowth range `re` (chunk-origin distance where it starts to fade). Cards (`c`) fade by
## thinning out plant by plant over the next 6 m (realm_foliage.gdshader, instance uniform
## fade_end) and the chunk is culled at re + 6 m with no engine fade. The engine's FADE_SELF drew a
## fading chunk alpha-blended (transparent pass, no depth prepass, every overlapping card shaded):
## standing where dense grass chunks sat in their fade band cost up to ~6 ms at 4x pixels at the hub.
## Solid pieces (stumps, logs, caps) are sparse and keep the engine fade.
## Ground cards (realm_foliage_ground.tres) also thin per plant from thin_from (16 m) to fade_end
## down to thin_keep (60 %) with the survivors widened to keep the cover: a density LOD in the
## same hash order, so the fade band continues it without anything popping back.
static func _set_range(mmi: Object, tag: String, re: float) -> void:
	if mmi.has_meta(&"plant_fade"):
		# Blender ground cover and bushes (flora_grass / flora_leaf / flora_bark .gdshader): every plant shrinks away by its OWN distance
		# over fade_end .. fade_end + 6 m, so the drawn edge is a soft ragged circle, not the chunk's square (lead, 24 Nov: grass "in
		# dense rectangular patches with hard borders"). The chunk is culled once its farthest corner's plants are gone: PLANT_REACH
		# (the chunk's half diagonal) past the band. Stems and cards of a bush go together.
		mmi.set_meta(&"fade_end", true)              # (the fade guard leaves it: the range is the shader's)
		mmi.visibility_range_end = re + FADE_BAND + PLANT_REACH
		mmi.visibility_range_end_margin = 0.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if tag == "cn":
			var base := float(mmi.get_meta(&"plant_fade"))
			var sw := minf(FloraAssets.GRASS_SWAP, base * 0.6) * re / maxf(base, 0.01)       # (scaled with the range, as the shader's)
			mmi.visibility_range_end = minf(mmi.visibility_range_end, sw + 4.0 + PLANT_REACH)
		return                    # (the far clumps "cf" draw from the feet out, collapsed near: a begin would mark the chunk a stand-in)
	if tag == "c":
		mmi.set_instance_shader_parameter(&"fade_end", re)
		mmi.set_meta(&"fade_end", true)          # (read by the fade guard: asking the renderer for the parameter syncs it)
		mmi.visibility_range_end = re + FADE_BAND
		mmi.visibility_range_end_margin = 0.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	else:
		mmi.visibility_range_end = re
		mmi.visibility_range_end_margin = 6.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## In a boss fight (flora_fight.gd) the undergrowth draws nearer and thinner, for 120 fps (Luke).
static func apply_detail(host: Node, d: int) -> void:
	if host == null:
		return
	d = clampi(d, 0, 2)
	var fight := bool(host.get_meta(&"fight", false))
	var key := d + (10 if fight else 0)
	if int(host.get_meta(&"detail", -1)) == key:
		return
	host.set_meta(&"detail", key)
	var dr := detail_args(d, fight)
	set_range_k(dr.y)
	for n in host.find_children("Flora_*", "MultiMeshInstance3D", true, false):
		detail_one(n, d, dr.x, dr.y)
	for dw in StaticDraws.draws_in(host, "Flora_*"):           # (drawn without their nodes once the night is built)
		detail_one(dw, d, dr.x, dr.y)


## The Blender flora's range scale: the global flora_range_k their shaders multiply each material's fade_end and grass swap by
## (flora_fight.gd eases it over a second instead).
static func set_range_k(k: float) -> void:
	RenderingServer.global_shader_parameter_set(&"flora_range_k", k)


## [density, range scale] for detail `d`, in a boss fight or not.
static func detail_args(d: int, fight: bool) -> Vector2:
	return Vector2(DETAIL_DENSITY[d] * (FIGHT_DENSITY if fight else 1.0), DETAIL_RANGE[d] * (FIGHT_RANGE if fight else 1.0))


## One flora MultiMesh set to a detail level (apply_detail's body; flora_fight.gd runs it over a cached list, a slice
## a frame). `mmi`: its MultiMeshInstance3D, or the StaticDraws.Draw that draws it once its node is gone (the same
## properties).
static func detail_one(mmi: Object, d: int, dens: float, rng: float) -> void:
	if mmi == null or not is_instance_valid(mmi):
		return
	var f: Array = mmi.get_meta(&"flora", [])
	if f.is_empty() or mmi.multimesh == null:
		return
	var tall: bool = f[2]
	var re: float = f[3]
	if not tall:
		mmi.multimesh.visible_instance_count = -1 if dens >= 1.0 else mini(mmi.multimesh.instance_count, maxi(1, int(round(float(f[4]) * dens))))
		if re > 0.0:
			_set_range(mmi, String(f[1]), re * rng)
	elif f[1] == "c" or f[1] == "fc":
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if d == 0 else (f[5] as int)


## The shared mesh of a stone or prop in the turf, from its key "kind|style|variant" (realm_flora.gd _place_prop).
static func rock_mesh(key: String) -> Mesh:
	var parts := key.split("|")
	var kind := parts[0]
	var v := int(parts[2])
	if kind.begins_with("stone"):
		return RockKit.boulder(v, STONE_SIZES[int(kind.substr(5))], parts[1])
	var pr: Array = PROPS[kind]
	match String(pr[0]):
		"slab":
			return RockKit.slab(v, pr[1], parts[1], 0.3 if kind == "headstone" else 0.0, kind == "headstone")
		"cairn":
			return RockKit.cairn(v, pr[1], parts[1])
	return RockKit.boulder(v + 5, pr[1], parts[1])
