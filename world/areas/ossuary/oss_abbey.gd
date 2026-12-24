extends RefCounted
## THE CHARNEL ABBEY (the redesign, Luke 21 Nov: "the ossuary makes no sense and has no presence"). The Order of the Count's
## church stands on the quarry's south bank, behind its lip, and is the Ossuary's skyline: a buttressed north wall of
## eight bays with two tiers of lit lancets, a slate roof, a gable end with the great rose and the charnel door, stair
## turrets, and the bell tower (48 m, Data.TOWER.top: belfry, lantern and spire, every pane lit). It reads from the field, the roads and
## the downs at night as the one great lit building in the south; the tiers (ossuary.gd) hang below it in the pit, and its
## buttresses and its tally (over the Counting Door's bay) belong to the same work.
##
## Hero meshes: tools/blender/oss_abbey.py -> art/models/oss_abbey.glb (+ core/world/realm/oss_abbey_data.gd). Built in the
## Ossuary's own (local) coordinates, as a child of the Ossuary (its frame turns it into the world), once the Realm's ground
## is in: each pair of bays stands on the slope at its own height (the church steps down the bank to the east), on a stone
## foundation to the ground. Static: one MultiMesh per module, off physics interpolation, in CULL_SKIP (a landmark never
## ends); collision is boxes (the church is a closed shell: no door opens on the bank).
##
##   x (local)   the front face stands at FRONT_X (the downs_track runs 5.5 m in front of it: 41 local); the back wall at +DEPTH
##   z (local)   the tower at the north end (z -35), eight bays south-east to the gable at z -91 (world: tower west, gable east)

const Data := preload("res://core/world/realm/oss_abbey_data.gd")
const Kit := preload("res://core/world/realm/south_marches_kit.gd")
const MeshMerge := preload("res://core/util/mesh_merge.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://world/areas/ossuary/oss_abbey.gd"
const GLB := "res://art/models/oss_abbey.glb"

const FRONT_X := 46.5                         ## the north wall's front face (local x)
const TOWER_Z := -35.0
const BAY_N := 8
const Z_N := -39.8                            ## where the bays begin (the tower's south face)
const TALLY_BAY := 6                          ## the bay over the Counting Door: its lancet bricked, the Count's tally cut in it
const BASES := [18.5, 18.5, 18.0, 18.0, 16.0, 16.0, 14.0, 14.0]   ## per bay: its base (local y), stepping down the bank
const FOUNDATION := 7.0                       ## how far the stone foundation goes under a module's base
const PROUD := 0.45                           ## how far the modelled plinth stands out of the walls (oss_abbey.py: T + 0.9 wide)

static var built := false
static var base_y := PackedFloat32Array()     ## per bay: its base (local y)
static var tower_base := 0.0
static var tower_top := 0.0                    ## local y of the spire's tip
static var rects: Array[Rect2] = []            ## the church's footprint in local xz (tests, keep-outs)


## Local xz the church fills (north wall front to back face, tower to gable), grown by `pad`.
static func footprint(pad := 0.0) -> Rect2:
	var z_s := Z_N - float(BAY_N) * float(Data.BAY.w) - 0.2
	return Rect2(FRONT_X - 3.0 - pad, z_s - pad, 3.0 + float(Data.BAY.depth) + 2.0 * pad, (TOWER_Z + 5.2) - z_s + 2.0 * pad)


static func part(nm: String) -> ArrayMesh:
	return Kit.parts(GLB).get(nm) as ArrayMesh


## The charnel mound of the pit court (oss_abbey.py OssMound*: a rough heap of ~230 skulls and ~120 long bones in four weathered
## tones on a lump of grave earth, ~20k triangles, the importer's LODs) at `at` under `area`, and the candles standing on it.
static func mound(area: Node3D, k: OssKit, at: Vector3, rng: RandomNumberGenerator) -> void:
	for nm: String in ["OssMoundBase", "OssMoundTea", "OssMoundGrey", "OssMoundSoot", "OssMoundPale"]:
		var m := part(nm)
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = m
		mi.position = at
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 120.0
		mi.visibility_range_end_margin = 12.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.add_to_group(Groups.CULL_SKIP)
		area.add_child(mi)
	for p: Array in Data.MOUND_CANDLES:
		k.candle_cluster(at + Vector3(float(p[0]), float(p[1]), float(p[2])), 4, 0.1, rng)


## The Order's pier (oss_abbey.py OssPier*): a footing at `base`, a shaft of 4 m lengths (the last stretched to fit) and a
## capital whose top is at `top`, `w` wide (modelled 2 m). Appended to the kit's stone, so it takes the tiers' own material.
static func pier(k: OssKit, base: Vector3, top: float, w: float) -> void:
	var foot := part("OssPierFoot")
	var shaft := part("OssPierShaft")
	var cap := part("OssPierCap")
	if foot == null or shaft == null or cap == null:
		return
	var s := w / float(Data.PIER.w)
	var fh: float = Data.PIER.foot
	var ch: float = Data.PIER.cap
	var y0 := base.y
	var len := top - ch - (y0 + fh)
	if len < 0.5:
		return
	var seg: float = Data.PIER.seg
	var n := maxi(1, ceili(len / seg - 0.05))
	var sy := len / (float(n) * seg)
	k.append_mesh("stone", foot, Transform3D(Basis.from_scale(Vector3(s, 1.0, s)), Vector3(base.x, y0, base.z)))
	for i in n:
		k.append_mesh("stone", shaft, Transform3D(Basis.from_scale(Vector3(s, sy, s)), Vector3(base.x, y0 + fh + float(i) * seg * sy, base.z)))
	k.append_mesh("stone", cap, Transform3D(Basis.from_scale(Vector3(s, 1.0, s)), Vector3(base.x, top - ch, base.z)))


## The church's ground, as sites for the Realm's terrain stamp and every placing pass (RealmBosses registers them with the pit's):
## one rect per pair of bays (the tower's with the first, a forecourt before the gable with the last), the ground cut down to the
## pair's base, so no wall is swallowed by the slope and the gable's door stands on level ground; nothing else is placed in them.
## [{name, rect (world xz), floor_y, cut_y (world y)}]
static func site_rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bw: float = Data.BAY.w
	var depth: float = Data.BAY.depth
	for g in range(BAY_N >> 1):
		var z_a := Z_N - bw * float(g * 2) + (10.2 if g == 0 else 0.0)
		var z_b := Z_N - bw * float(g * 2 + 2) - (3.6 if g == (BAY_N >> 1) - 1 else 0.0)
		var wr := OssFrame.wrect(Rect2(FRONT_X - 2.6, z_b - 0.4, 2.6 + depth + 1.2, z_a - z_b + 0.8))
		var by: float = float(BASES[g * 2]) + OssFrame.ORIGIN.y
		out.append({"name": "oss_abbey_%d" % g, "rect": wr, "floor_y": by, "cut_y": by})
	return out


## Build the abbey under `area` (the Ossuary). The Realm's ground must be in (the caller waits for it).
static func build(area: Node3D) -> void:
	if built and is_instance_valid(area.get_node_or_null("Abbey")):
		return
	var t0 := Time.get_ticks_msec()
	var bw: float = Data.BAY.w
	var T: float = Data.BAY.t
	var wall_h: float = Data.BAY.wall_h
	var depth: float = Data.BAY.depth
	var plinth: float = Data.BAY.plinth
	var parts := Kit.parts(GLB)
	if parts.is_empty():
		push_warning("OssAbbey: %s is not imported" % GLB)
		return
	var host := Node3D.new()
	host.name = "Abbey"
	host.set_meta("site", "oss_abbey")
	area.add_child(host)
	# the ground the bays stand on: authored heights (the bank's terrain is fixed; the church steps down it in pairs of bays, a
	# stone foundation under each to the slope; measured with zz/oss_shots --probe: 19 m at the tower, 14 at the gable)
	base_y.resize(BAY_N)
	for i in BAY_N:
		base_y[i] = BASES[i]
	tower_base = BASES[0]
	var bases: PackedFloat32Array = base_y
	var xf_bay := func(i: int, back: bool) -> Transform3D:
		var zc := Z_N - bw * (float(i) + 0.5)
		if back:
			return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(FRONT_X + depth - T * 0.5, bases[i], zc))
		return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(FRONT_X + T * 0.5, bases[i], zc))
	var lists := {"AbbeyBay": [], "AbbeyBayBlind": [], "AbbeyButtress": [], "AbbeyRoof": [], "AbbeyGable": [], "AbbeyTurret": [], "AbbeyTower": []}
	for i in BAY_N:
		(lists["AbbeyBayBlind" if i == TALLY_BAY else "AbbeyBay"] as Array).append(xf_bay.call(i, false))
		(lists["AbbeyBayBlind"] as Array).append(xf_bay.call(i, true))        # the back wall: blind, the bank's side
		var rt: Transform3D = xf_bay.call(i, false)
		rt.origin.y += wall_h
		(lists["AbbeyRoof"] as Array).append(rt)
	for i in range(1, BAY_N):                                            # buttresses at the seams between bays
		var zs := Z_N - bw * float(i)
		var by := maxf(base_y[i], base_y[i - 1])
		(lists["AbbeyButtress"] as Array).append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(FRONT_X + T * 0.5, by, zs)))
	var z_end := Z_N - bw * float(BAY_N)
	var last := base_y[BAY_N - 1]
	(lists["AbbeyGable"] as Array).append(Transform3D(Basis.IDENTITY, Vector3(FRONT_X + depth * 0.5, last, z_end + T * 0.5)))
	for tx: float in [FRONT_X - 0.9, FRONT_X + depth + 0.9]:                 # the stair turrets at the gable's corners
		(lists["AbbeyTurret"] as Array).append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(tx, last, z_end + 1.2)))
	(lists["AbbeyTower"] as Array).append(Transform3D(Basis.IDENTITY, Vector3(FRONT_X + depth * 0.5, tower_base, TOWER_Z)))
	tower_top = tower_base + float(Data.TOWER.top)
	var draws := _merged(host, lists, parts)
	# stone foundations under every module, solid (the slope falls away under most of the church: 1 to 3 m of them stand in sight), and
	# the collision
	var shapes: Array = []
	var fk := OssKit.new()
	fk.keep_lanes = false
	fk.candle_lights = false
	var i0 := 0
	while i0 < BAY_N:
		var i1 := i0
		while i1 + 1 < BAY_N and is_equal_approx(base_y[i1 + 1], base_y[i0]):
			i1 += 1
		var z_a := Z_N - bw * float(i0)
		var z_b := Z_N - bw * float(i1 + 1)
		var by: float = base_y[i0]
		fk.block("stone_big", Vector3(FRONT_X - 1.0, by - FOUNDATION, z_b - 0.3), Vector3(FRONT_X + depth + 0.3, by + 0.05, z_a + 0.3), true, 0.8)
		# front and back walls
		shapes.append([Vector3(FRONT_X - 0.1, by - 2.0, z_b), Vector3(FRONT_X + T + 0.1, by + wall_h, z_a)])
		shapes.append([Vector3(FRONT_X + depth - T - 0.1, by - 2.0, z_b), Vector3(FRONT_X + depth + 0.1, by + wall_h, z_a)])
		shapes.append([Vector3(FRONT_X - PROUD, by, z_b), Vector3(FRONT_X + depth + PROUD, by + plinth, z_a)])        # the battered plinth
		shapes.append([Vector3(FRONT_X, by + wall_h, z_b), Vector3(FRONT_X + depth, by + wall_h + 1.4, z_a)])        # the merlons: a lid keeps the walkers' eyes honest
		# a firewall where the next group steps down: the lower roof abuts it
		if i1 + 1 < BAY_N:
			var dy: float = base_y[i0] - base_y[i1 + 1]
			if dy > 0.01:
				fk.block("stone", Vector3(FRONT_X + 0.2, base_y[i1 + 1] + wall_h - 0.3, z_b - 0.5), Vector3(FRONT_X + depth - 0.2, by + wall_h + float(Data.BAY.ridge) + 0.2, z_b + 0.5), false, 0.9)
		i0 = i1 + 1
	# buttresses (collision), each on its own foundation: they reach 1.5 m past the bays' and hung over the slope
	for xf: Transform3D in lists["AbbeyButtress"]:
		shapes.append([Vector3(FRONT_X - 2.7, xf.origin.y, xf.origin.z - 0.95), Vector3(FRONT_X + 0.2, xf.origin.y + wall_h + 1.0, xf.origin.z + 0.95)])
		fk.block("stone_big", Vector3(FRONT_X - 2.75, xf.origin.y - FOUNDATION, xf.origin.z - 1.15), Vector3(FRONT_X - 0.5, xf.origin.y + 0.05, xf.origin.z + 1.15), true, 0.8)
	# the back wall has none: a stub pier from the ground stands over each seam, where two plinths' battered ends leave a notch
	for i in range(1, BAY_N):
		var zs := Z_N - bw * float(i)
		var bx := FRONT_X + depth
		var top := maxf(base_y[i], base_y[i - 1]) + plinth + 0.5
		fk.block("stone", Vector3(bx, minf(base_y[i], base_y[i - 1]) - FOUNDATION, zs - 0.6), Vector3(bx + PROUD + 0.2, top, zs + 0.6), true, 0.9)
		fk.box("stone", Vector3(bx + 0.28, top + 0.12, zs), Vector3(0.95, 0.24, 1.3), Basis(Vector3.BACK, -0.5), false, 0.95)       # its weathering
	# the gable, the tower, the turrets
	shapes.append([Vector3(FRONT_X, last - 2.0, z_end), Vector3(FRONT_X + depth, last + wall_h + 1.0, z_end + T)])
	shapes.append([Vector3(FRONT_X - PROUD, last, z_end - PROUD), Vector3(FRONT_X + depth + PROUD, last + plinth, z_end + T)])
	var th := depth * 0.5
	var cx := FRONT_X + depth * 0.5
	fk.block("stone_big", Vector3(cx - th - 1.8, tower_base - FOUNDATION, TOWER_Z - th - 1.8), Vector3(cx + th + 1.8, tower_base + 0.065, TOWER_Z + th + 1.8), true, 0.8)      # (24 Dec, flicker: 1.5 cm over the nave's footing it overlaps)
	shapes.append([Vector3(cx - th - 1.3, tower_base, TOWER_Z - th - 1.3), Vector3(cx + th + 1.3, tower_base + 3.2, TOWER_Z + th + 1.3)])
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:            # its corner buttresses stand 0.4 m out of the podium
		var q := Vector3(cx + c.x * (th + 0.4), tower_base, TOWER_Z + c.y * (th + 0.4))
		shapes.append([q - Vector3(1.3, 0.0, 1.3), q + Vector3(1.3, 12.4, 1.3)])
	# the tower's shaft to 30 m: no walk reaches higher, and the belfry, the lantern and the spire over it lay no collision (30 Nov: as it was; said here)
	shapes.append([Vector3(cx - th - 0.4, tower_base, TOWER_Z - th - 0.4), Vector3(cx + th + 0.4, tower_base + 30.0, TOWER_Z + th + 0.4)])
	for xf: Transform3D in lists["AbbeyTurret"]:
		shapes.append([xf.origin + Vector3(-1.9, -1.0, -1.9), xf.origin + Vector3(1.9, 20.0, 1.9)])
		shapes.append([xf.origin + Vector3(-2.3, -1.0, -1.0), xf.origin + Vector3(2.3, 1.2, 1.0)])      # and its splayed foot (ten-sided, 2.3 m out)
		shapes.append([xf.origin + Vector3(-1.0, -1.0, -2.3), xf.origin + Vector3(1.0, 1.2, 2.3)])
	var body := StaticBody3D.new()
	body.name = "AbbeyBody"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	host.add_child(body)
	for sh: Array in shapes:
		var lo: Vector3 = sh[0]
		var hi: Vector3 = sh[1]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = hi - lo
		cs.shape = bs
		cs.position = (lo + hi) * 0.5
		body.add_child(cs)
	# the charnel door's steps: its sill is the plinth's top, 1.7 m over the forecourt. A landing against the gable and a flight down
	var sill := last + plinth
	var land := z_end - 2.0
	fk.block("stone", Vector3(cx - 1.9, last - 0.5, land), Vector3(cx + 1.9, sill, z_end), true, 0.92)
	fk.stairs("stone", Vector3(cx, last, land - 1.8), Vector3(cx, sill, land), 3.4, Metrics.steps_for(plinth))
	draws += fk.commit(host, "AbbeyFoundations")
	for c in host.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).add_to_group(Groups.CULL_SKIP)
	# (30 Nov, the world audit's MAP-8) the charnel door on the gable (Data.GABLE: 2.8 m wide, facing local -z) answers a hand: barred
	# from within, the vigil's lamps the reason the church is lit (oss_abbey_door.gd). Opening a nave behind it is a design call (Needs).
	var door: Node3D = load("res://world/areas/ossuary/oss_abbey_door.gd").new()
	door.name = "CharnelDoor"
	host.add_child(door)
	door.position = Vector3(cx, sill + 1.2, z_end - 0.4)
	built = true
	rects = [footprint()]
	var wr := OssFrame.wrect(footprint(1.0))
	var near: PackedStringArray = []
	for st: Dictionary in WorldLanes.sites:
		if (st.rect as Rect2).intersects(wr) and not String(st.name).begins_with("oss_abbey"):
			near.append(String(st.name))
	if not near.is_empty():
		print("OSSUARY abbey: OVERLAPS %d sites inside its footprint: %s" % [near.size(), near])
	else:
		print("OSSUARY abbey: 0 overlaps (its ground is its own)")
	print("OSSUARY abbey built in %d ms: %d bays on %s, tower %.1f..%.1f (local y), %d draws, %d boxes" % [
		Time.get_ticks_msec() - t0, BAY_N, str(base_y), tower_base, tower_top, draws, shapes.size()])


## The modules (`lists`: module -> its transforms in the host's space) as one mesh a material for the whole church (perf regression,
## 21 Nov): a MultiMesh a module drew each of its five to seven materials as a draw, 35 in all wherever the abbey is in sight (it is the
## south's skyline: Reedholm, the downs, the field); now one draw a material, ~9. The same faces in the same places (the glb's lit panes
## draw with the kit's glow shader, as before), ~45k triangles in all, no shadow. A module a merged copy could not keep (a surface
## of another vertex format) stays its own MultiMesh.
static func _merged(host: Node3D, lists: Dictionary, parts: Dictionary) -> int:
	var groups := {}                              # material id | format -> [material, [[Mesh, Transform3D], ...]]
	var draws := 0
	for nm: String in lists:
		var xfs: Array = lists[nm]
		var am := parts.get(nm) as ArrayMesh
		if am == null or xfs.is_empty():
			continue
		var pieces: Array = []                    # [material, format, the surface alone]
		for s in am.get_surface_count():
			var sm := am.surface_get_material(s)
			var mat: Material = OssKit.mat("glow") if sm != null and String(sm.resource_name).to_lower().contains("glow") else sm
			var piece := MeshMerge.surface_mesh(am, s)
			var fmt := MeshMerge.part_format(piece)
			if mat == null or fmt < 0:
				pieces.clear()
				break
			pieces.append([mat, fmt, piece])
		if pieces.is_empty():
			draws += _multimesh(host, nm, am, xfs)
			continue
		for pc: Array in pieces:
			var key := "%d|%d" % [(pc[0] as Material).get_instance_id(), int(pc[1])]
			if not groups.has(key):
				groups[key] = [pc[0], []]
			var cen := am.get_aabb().get_center()
			for xf: Transform3D in xfs:
				# (22 Nov, flicker) modules laid flush and overlapping drew coplanar faces the depth buffer cannot order (the rubble and
				# ashlar walls shimmered: zz/flicker_scan.tscn); each module is drawn shrunk about its own middle by 0.04-0.12 % (a few
				# mm on a wall module) by a hash of where it stands, so of two flush faces one is always in front
				var r := float(absi(hash(Vector3i((xf.origin * 53.0).round()))) % 997) / 997.0
				var s := 1.0 - (0.0004 + 0.0008 * r)
				(groups[key][1] as Array).append([pc[2], xf * Transform3D(Basis.from_scale(Vector3.ONE * s), cen * (1.0 - s))])
	for key: String in groups:
		var mat: Material = groups[key][0]
		# with a LOD chain (the modules' own were lost in the bake), kept in GenCache under what went into it
		var sig := PackedStringArray([mat.resource_name])
		for e: Array in groups[key][1]:
			var pm := e[0] as ArrayMesh
			sig.append("%s|%d|%d|%s" % [pm.resource_path, pm.surface_get_array_len(0), pm.surface_get_array_index_len(0), e[1]])
		var ck := "oss_abbey_%s" % "".join(sig).md5_text()
		var m := GenCache.load_mesh(ck, SELF)
		if m == null:
			m = MeshMerge.bake_parts(groups[key][1])
			if m != null:
				m = MeshMerge.with_lods(m)
				GenCache.save_mesh(ck, SELF, m)
		if m == null:
			push_warning("OssAbbey: the %s pieces did not bake" % mat.resource_name)      # (one format a group by construction)
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Abbey_" + (mat.resource_name if mat.resource_name != "" else "glow")
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # (the moon's cascades never see the abbey: it is lit by its windows)
		mi.set_meta(&"chunked", true)             # (whole: the post-build pass does not cut it into cells again)
		host.add_child(mi)
		draws += 1
	MeshMerge.forget()                            # (the bake's copies of the modules' arrays: nothing reads them again)
	return draws


## One MultiMesh for every instance of a module (the glb's lit panes get the kit's glow shader), off physics interpolation.
static func _multimesh(host: Node3D, nm: String, mesh: Mesh, xfs: Array) -> int:
	var m := mesh.duplicate() as ArrayMesh
	for s in m.get_surface_count():
		var sm := m.surface_get_material(s)
		if sm != null and String(sm.resource_name).to_lower().contains("glow"):
			m.surface_set_material(s, OssKit.mat("glow"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xfs.size()
	var box := AABB()
	var first := true
	for i in xfs.size():
		var t: Transform3D = xfs[i]
		mm.set_instance_transform(i, t)
		var bb := t * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var mmi := MultiMeshInstance3D.new()
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.name = nm
	mmi.multimesh = mm
	mmi.custom_aabb = box.grow(2.0)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # (the moon's cascades never see the abbey: it is lit by its windows)
	WorldLanes.own(mmi)
	host.add_child(mmi)
	return m.get_surface_count()
