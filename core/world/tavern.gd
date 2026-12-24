class_name Tavern
extends Node3D
## The Hollow Lantern: a two-storey coaching inn east of the sanctuary. Built from OssKit pieces on
## the world metrics (Metrics), in the plan's placement order:
##   1. measure the ground under the footprint, 2. register the site + its path (WorldLanes),
##   3. (TerrainStamp cuts the site; grass and props avoid it), 4. foundation below grade,
##   5. layered shell: stone ground floor -> jettied timber upper -> slate gable roof -> chimney,
##   6. interior (walk-in): hearth, bar, tables, chandelier, candles.
## Everything is world space; the node sits at the origin.

const X0 := 10.0
const X1 := 26.0                      ## 16 m frontage
const Z0 := 25.6
const Z1 := 34.8
const FY := -0.7                      ## floor top
const T := 0.55                       ## stone wall
const H1 := Metrics.STOREY            ## ground storey
const JET := 0.35                     ## upper storey overhang
const H2 := 2.6
const GLOW_ONE := preload("res://world/areas/ossuary/oss_glow_one.gdshader")      ## the kit's lit glass, drawn from outside only
const DOOR_X := 17.6                  ## south door centre (east of the giant trunk's roots at x <= 14.7)
const CHIM := Rect2(26.0, 29.4, 1.1, 1.6)
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const SHELL := "tavern_shell.glb"
const SHELL_AT := Vector2(18.0, 30.2)    ## the model's origin (the footprint's centre, at the floor's top)

var _rng := RandomNumberGenerator.new()
const Props := preload("res://core/world/realm/site_props.gd")
const GroundedKit := preload("res://core/world/realm/lore/grounded_kit.gd")
const Footing := preload("res://core/world/footing.gd")
const RoomDresser := preload("res://core/world/interiors/room_dresser.gd")
const RoomSets := preload("res://core/world/interiors/room_sets.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
## Modelled furniture (tools/blender/props_square.py, art/models/props/): glb file -> [Transform3D], drawn as one
## MultiMesh per (file, material set) when the build is done (_place_props). Colliders stay in the kit.
var _props := {}


static func build(root: Node) -> Tavern:
	if root.get_node_or_null("HollowLantern") != null:
		return null
	(load("res://core/npc/npc_voice.gd") as GDScript).call("prewarm", ["dwarf", "keep"])   # the Keg's voices, at load
	var t := Tavern.new()
	t.name = "HollowLantern"
	t.set_meta("site", "tavern")
	root.add_child(t)
	t._build()
	return t


## The night is torn down: the Keg's people let go of their static materials and voice banks.
func _exit_tree() -> void:
	(load("res://core/npc/dwarf_look.gd") as GDScript).call("release")
	(load("res://core/npc/npc_voice.gd") as GDScript).call("release")


func _ground_range(space: PhysicsDirectSpaceState3D, r: Rect2) -> Vector2:
	var lo := INF
	var hi := -INF
	var x := r.position.x
	while x <= r.end.x + 0.01:
		var z := r.position.y
		while z <= r.end.y + 0.01:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -30, z), Layers.WORLD))
			if hit:
				lo = minf(lo, (hit.position as Vector3).y)
				hi = maxf(hi, (hit.position as Vector3).y)
			z += 1.0
		x += 1.0
	return Vector2(lo if lo < INF else FY - 1.0, hi if hi > -INF else FY)


func _build() -> void:
	_rng.seed = 7341
	var space := get_world_3d().direct_space_state
	var site := Rect2(X0 - 0.2, Z0 - 0.6, (CHIM.end.x + 0.2) - (X0 - 0.2), (Z1 + 0.6) - (Z0 - 0.6))
	var porch := Rect2(DOOR_X - 1.2, Z0 - 4.4, 2.4, 3.8)
	var g := _ground_range(space, site)
	WorldLanes.register_site("tavern", site, FY, FY - 0.3)

	WorldLanes.register_site("tavern_porch", porch, FY, FY - 0.3)
	WorldLanes.register_portal("tavern_door", Vector3(DOOR_X, FY, Z0 - 1.4), Vector3.FORWARD)
	WorldLanes.register_lane("tavern_path", [Vector2(3.0, 18.0), Vector2(12.0, 18.0), Vector2(DOOR_X, 21.0), Vector2(DOOR_X, 22.6)], 1.0)
	var k: OssKit = GroundedKit.new()        # its standing blocks (quoins, the yard wall) reach the ground on the low side of the slope
	(k as GroundedKit).ground = Footing.terrain_fn(space)
	k.candle_lights = false                  # the room has its own lit pools (_lights)
	k.under_shade = 0.88                     # rafters and the ceiling take the hearth instead of a black grid
	_yard_wall(k, space)
	# --- foundation and floor --------------------------------------------------------------
	k.foundation("stone", Vector2(X0 - 0.05, Z0 - 0.05), Vector2(X1 + 0.05, Z1 + 0.05), FY, g.x)
	k.block("floor", Vector3(X0 + T, FY - 0.2, Z0 + T), Vector3(X1 - T, FY + 0.001, Z1 - T))
	# --- the shell: the modelled building (tools/blender/tavern_shell.py: the stone ground storey with its quoins, lintels, leaded lights and
	# door, the jettied timber upper storey, the slate roof, the chimney stack, the ceiling slab; its own -colonly solids). The kit keeps the
	# ground-dependent parts (foundation, floor, porch, chimney foot, yard wall), the interior, and each window's lit pane.
	var shell := WestKit.place(self, SHELL, Transform3D(Basis.IDENTITY, Vector3(SHELL_AT.x, FY, SHELL_AT.y)), {})
	if shell != null:
		shell.name = "TavernShell"
		for c in shell.find_children("*", "CollisionShape3D", true, false):
			if (c as CollisionShape3D).shape is ConcavePolygonShape3D:
				PropSolids.right_way_round((c as CollisionShape3D).shape as ConcavePolygonShape3D)
		_occluders()
	_panes(k)
	# --- chimney on the east gable ----------------------------------------------------------
	var cb := minf(g.x, FY) - Metrics.FOUNDATION_BURY
	k.block("stone", Vector3(CHIM.position.x, cb, CHIM.position.y), Vector3(CHIM.end.x, FY + 0.4, CHIM.end.y), true, 0.9)        # (the stack above it is the model's)
	# --- porch: landing + steps down to the path ---------------------------------------------
	var gy := _ground_range(space, Rect2(DOOR_X - 1.0, Z0 - 3.6, 2.0, 2.2))
	k.foundation("stone", Vector2(DOOR_X - 1.1, Z0 - 1.4), Vector2(DOOR_X + 1.1, Z0), FY, gy.x)
	# the ground is cut away before the door after this is built (the "tavern_porch" site): measured now it stands level with the
	# landing, so no step was ever built, and the inn's door had a bare 45 cm ledge to hop up (24 Dec)
	var rise := maxf(FY - gy.y, 0.45)
	var n := Metrics.steps_for(rise)
	k.stairs("stone", Vector3(DOOR_X, FY - rise, Z0 - 1.4 - Metrics.TREAD * float(n)), Vector3(DOOR_X, FY, Z0 - 1.4), 2.0, n, minf(gy.x, FY - rise) - Metrics.FOUNDATION_BURY)
	# --- interior ------------------------------------------------------------------------------
	_interior(k)
	# --- exterior dressing ---------------------------------------------------------------------
	_barrel(Vector3(X0 - 0.5, g.x, 27.0), 1.0)
	_barrel(Vector3(X0 - 0.45, g.x, 27.8), 0.9)
	_sign(k)
	var post := Vector3(DOOR_X + 1.6, gy.x, Z0 - 2.4)
	post.y = Footing.terrain_y(space, post.x, post.z, gy.x)          # the ground under the post itself (the porch's lowest ray hit stood 1 m off it: the lamp hung)
	_prop(LAMP_POST, Transform3D(Basis.IDENTITY, post))        # the post, bracket and cage are modelled; its solid, glass and light: _porch_lamp
	k.commit(self, "TavernBody")
	_place_props()
	_panes_one_sided()
	_warm_materials()
	print("SITES Tavern owns %d scatter nodes" % WorldLanes.own(self))   # its candles stand inside its sites
	_lights()
	_porch_lamp()
	_dress_room()
	_patrons()
	print("TAVERN built: floor %.2f, ground %.2f..%.2f, rejected props %d" % [FY, g.x, g.y, k.rejected])


## The taproom's lived-in layer (interiors/room_dresser.gd, the "taproom" set): laid round the hand-placed bar, tables, chairs
## and hearth. The room is turned so its dresser frame has the hearth wall at the back (local x = world z, local z = -world x), the
## door in the side wall; hung things go on the west wall only (the south wall holds the door and the windows, the north the bar).
func _dress_room() -> void:
	var ctr := Vector3((X0 + X1) * 0.5, FY, (Z0 + Z1) * 0.5)
	var wr := func(x0: float, z0: float, x1: float, z1: float) -> Rect2:      # a world rect (x0..x1, z0..z1) in the room's frame
		return Rect2(Vector2(z0 - ctr.z, -(x1 - ctr.x)), Vector2(z1 - z0, x1 - x0))
	var taken: Array[Rect2] = []
	taken.append(wr.call(11.0, Z1 - 3.1, 22.5, Z1) as Rect2)               # the bar, its duckboard and the barrels at its end
	taken.append(wr.call(X1 - 1.6, 28.6, X1, 31.8) as Rect2)               # the hearth and its slab (the ledger, the firewood and the pot stand round it)
	for tc: Vector2 in [Vector2(12.6, 28.9), Vector2(15.2, 29.6), Vector2(20.4, 28.9), Vector2(21.8, 31.8)]:
		taken.append(wr.call(tc.x - 1.75, tc.y - 1.3, tc.x + 1.75, tc.y + 1.3) as Rect2)
	# the set's small things that its own rules find no room for between the bar and the fire: put by hand at free spots
	# (world x, z -> [room x, z], yaw, height over the floor)
	var at := func(x: float, z: float, yaw := 0.0, up := 0.0) -> Array:
		return [Vector2(z - ctr.z, -(x - ctr.x)), yaw, up]
	var spots := {"lectern": at.call(X1 - 0.95, 26.75, PI), "firewood": at.call(X1 - 1.02, 28.0, PI),
		"pot": at.call(X1 - T - 0.65, 30.95, 0.0, 0.3),                                  # (on the hearthstone)
		"crate": at.call(X1 - 1.0, Z1 - 1.0), "sack_open": at.call(X1 - 1.75, Z1 - 0.95, 0.7)}
	RoomDresser.dress(self, {"id": "tavern", "archetype": RoomSets.assigned("tavern"), "origin": ctr + Vector3.UP * (0.001 + OssKit.FLOOR_LIFT), "yaw": -PI * 0.5, "spots": spots,
		"half": Vector2((Z1 - Z0) * 0.5 - T, (X1 - X0) * 0.5 - T), "s": 1.0, "height": H1, "hearth_x": CHIM.get_center().y - ctr.z,
		"lane": wr.call(DOOR_X - 1.0, Z0, DOOR_X + 1.0, 28.6) as Rect2, "taken": taken, "lit": true,
		"skip": ["chandelier", "bed"], "mount_walls": ["front"],
		"mounted": [wr.call(X0, 32.0, X0 + T + 0.6, 33.2) as Rect2, wr.call(X0, 27.4, X0 + T + 0.6, 28.6) as Rect2],      # that wall's two windows (_panes): nothing hangs over them
		"candles": func(_p: Vector3) -> void: pass})


## The inn is cut into the foot of a terrace: where the ground east of it stands more than 0.8 m
## above the floor, a coped stone retaining wall holds the bank back and a level yard runs between
## it and the inn (a hard-edged site, so the cut stops at the wall instead of fading into a ditch).
const YARD_X := 29.0


func _yard_wall(k: OssKit, space: PhysicsDirectSpaceState3D) -> void:
	var segs: Array = []
	var z := Z0 - 1.6
	while z < Z1 + 1.6:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(YARD_X + 0.6, 40, z + 0.4), Vector3(YARD_X + 0.6, -30, z + 0.4), Layers.WORLD))
		var g: float = (hit.position as Vector3).y if hit else FY
		segs.append([z, g])
		z += 0.8
	var high := false
	for sg: Array in segs:
		if float(sg[1]) > FY + 0.8:
			high = true
	if not high:
		return
	WorldLanes.register_site("tavern_yard", Rect2(CHIM.end.x - 0.2, Z0 - 1.6, YARD_X - CHIM.end.x + 0.2, Z1 - Z0 + 3.2), FY, FY - 0.25, true)
	for sg: Array in segs:
		var top := maxf(float(sg[1]) + 0.35, FY + 1.0)
		k.block("stone", Vector3(YARD_X, FY - 0.8, float(sg[0])), Vector3(YARD_X + 0.9, top, float(sg[0]) + 0.81), true, 0.86)
		k.block("stone", Vector3(YARD_X - 0.08, top, float(sg[0]) - 0.01), Vector3(YARD_X + 0.98, top + 0.16, float(sg[0]) + 0.82), true, 0.94)
	# buttresses every few metres, and returns at both ends so the bank never shows a raw edge
	for i in range(0, segs.size(), 4):
		var sg: Array = segs[i]
		k.block("stone", Vector3(YARD_X - 0.6, FY - 0.8, float(sg[0]) + 0.1), Vector3(YARD_X, maxf(float(sg[1]) - 0.2, FY + 0.6), float(sg[0]) + 0.7), true, 0.8)


## Each window's lit pane (its own surface, glow#pane: lit from the street, seen through from inside by _panes_one_sided); the walls,
## frames and leaded lights round it are the shell model's, at the same openings as tavern_shell.py's.
func _panes(k: OssKit) -> void:
	var win := Vector3(1.0, 1.0, 2.2)               # w, sill, top
	var up := Vector3(0.9, 0.7, 1.8)
	var uy := FY + H1 + 0.42
	var ux0 := X0 - JET
	var ux1 := X1 + JET
	var uz0 := Z0 - JET
	var uz1 := Z1 + JET
	var runs := [
		[Vector3(X0, FY, Z0), Vector3(X1, FY, Z0), T, win, [1.8, 4.8, 10.6, 13.6]],
		[Vector3(X1, FY, Z1), Vector3(X0, FY, Z1), T, win, [2.2, 5.6, 10.4, 13.8]],
		[Vector3(X0, FY, Z1), Vector3(X0, FY, Z0), T, win, [2.2, 6.8]],
		[Vector3(ux0, uy, uz0), Vector3(ux1, uy, uz0), 0.22, up, [2.4, 5.6, 8.8, 12.0, 14.8]],
		[Vector3(ux1, uy, uz1), Vector3(ux0, uy, uz1), 0.22, up, [3.0, 6.5, 10.2, 13.7]],
		[Vector3(ux0, uy, uz1), Vector3(ux0, uy, uz0), 0.22, up, [2.8, 7.0]]]
	# the glass is solid (24 Dec: a voice, a bolt and the use key went through the windows: the keep was spoken to from the yard)
	var body := StaticBody3D.new()
	body.name = "TavernGlass"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	for r: Array in runs:
		var a: Vector3 = r[0]
		var along := ((r[1] as Vector3) - a).normalized()
		var inward := along.cross(Vector3.UP).normalized()
		var sp: Vector3 = r[3]
		for at: float in r[4]:
			var pc := a + along * at + inward * (float(r[2]) * 0.6) + Vector3.UP * ((sp.y + sp.z) * 0.5)
			var hw := along * (sp.x * 0.5)
			var hh := Vector3.UP * ((sp.z - sp.y) * 0.5)
			k.quad("glow#pane", pc - hw - hh, pc + hw - hh, pc + hw + hh, pc - hw + hh, -inward, false, 0.42)
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			(cs.shape as BoxShape3D).size = Vector3(sp.x + 0.1, sp.z - sp.y + 0.1, 0.08)
			body.add_child(cs)
			cs.global_transform = Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), pc)


## The shell's walls and ceiling as occluders (the modelled shell brings its colliders, not the kit's solid boxes that made the
## old walls occlude: Atmosphere.kit_occluder). From the taproom the whole village, the flora and the far landmarks were drawn
## through the walls: 1.95 M primitives and 1,760 draws at perf_tour's r_tavern_in, more than Hearthward's square outside.
## Quads in each wall's middle plane, cut round the windows and the door (the openings grown by OCC_SHRINK so nothing seen
## through one is ever hidden), the same numbers as tools/blender/tavern_shell.py; the ceiling slab's quad between the storeys.
const OCC_SHRINK := 0.07


func _occluders() -> void:
	if "--no-occluders" in OS.get_cmdline_user_args():
		return
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var win := Vector3(1.0, 1.0, 2.2)                         # w, sill, top
	var door := Vector3(1.6, 0.0, 2.6)
	var up := Vector3(0.9, 0.7, 1.8)
	var ux0 := X0 - JET
	var ux1 := X1 + JET
	var uz0 := Z0 - JET
	var uz1 := Z1 + JET
	var y2 := FY + H1 + 0.42
	var h2 := H2 - 0.42
	# [a, b, thickness, height, [[at, opening (w, sill, top)], ...]]: tavern_shell.py's ground_storey() and upper_storey()
	var runs := [
		[Vector3(X0, FY, Z0), Vector3(X1, FY, Z0), T, H1, [[1.8, win], [4.8, win], [10.6, win], [13.6, win], [DOOR_X - X0, door]]],
		[Vector3(X1, FY, Z1), Vector3(X0, FY, Z1), T, H1, [[2.2, win], [5.6, win], [10.4, win], [13.8, win]]],
		[Vector3(X0, FY, Z1), Vector3(X0, FY, Z0), T, H1, [[2.2, win], [6.8, win]]],
		[Vector3(X1, FY, Z0), Vector3(X1, FY, Z1), T, H1, []],
		[Vector3(ux0, y2, uz0), Vector3(ux1, y2, uz0), 0.22, h2, [[2.4, up], [5.6, up], [8.8, up], [12.0, up], [14.8, up]]],
		[Vector3(ux1, y2, uz1), Vector3(ux0, y2, uz1), 0.22, h2, [[3.0, up], [6.5, up], [10.2, up], [13.7, up]]],
		[Vector3(ux0, y2, uz1), Vector3(ux0, y2, uz0), 0.22, h2, [[2.8, up], [7.0, up]]],
		[Vector3(ux1, y2, uz0), Vector3(ux1, y2, uz1), 0.22, h2, []]]
	var s := OCC_SHRINK
	for r: Array in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var length := a.distance_to(b)
		var along := (b - a).normalized()
		var mid := a + along.cross(Vector3.UP).normalized() * (float(r[2]) * 0.5)        # the wall's middle plane
		var h: float = r[3]
		var ops: Array = r[4]
		ops.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		var cur := 0.0
		for op: Array in ops:
			var o: Vector3 = op[1]
			var u0 := float(op[0]) - o.x * 0.5
			var u1 := float(op[0]) + o.x * 0.5
			_occ_quad(verts, idx, mid, along, cur + s, u0 - s, s, h - s)                # the pier before the opening
			_occ_quad(verts, idx, mid, along, u0 - s, u1 + s, s, o.y - s)               # under its sill
			_occ_quad(verts, idx, mid, along, u0 - s, u1 + s, o.z + s, h - s)           # over its head
			cur = u1
		_occ_quad(verts, idx, mid, along, cur + s, length - s, s, h - s)
	# the ceiling slab (tavern_shell.py: X0 + 0.1 .. X1 - 0.1, 0.28 thick): one level quad in its middle
	var cy := FY + H1 + 0.14
	var base := verts.size()
	for c: Vector3 in [Vector3(X0 + 0.1 + s, cy, Z0 + 0.1 + s), Vector3(X1 - 0.1 - s, cy, Z0 + 0.1 + s),
			Vector3(X1 - 0.1 - s, cy, Z1 - 0.1 - s), Vector3(X0 + 0.1 + s, cy, Z1 - 0.1 - s)]:
		verts.append(to_local(c))
	idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3, base, base + 2, base + 1, base, base + 3, base + 2]))
	var occ := OccluderInstance3D.new()
	occ.name = "ShellOccluder"
	var ao := ArrayOccluder3D.new()
	ao.set_arrays(verts, idx)
	occ.occluder = ao
	add_child(occ)


## One wall piece (u along the run from `mid`, v up from it), both faces; nothing when it is too small to hide anything.
func _occ_quad(verts: PackedVector3Array, idx: PackedInt32Array, mid: Vector3, along: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	if u1 - u0 < 0.3 or v1 - v0 < 0.3:
		return
	var base := verts.size()
	for c: Vector3 in [mid + along * u0 + Vector3.UP * v0, mid + along * u1 + Vector3.UP * v0, mid + along * u1 + Vector3.UP * v1,
			mid + along * u0 + Vector3.UP * v1]:
		verts.append(to_local(c))
	idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3, base, base + 2, base + 1, base, base + 3, base + 2]))


func _interior(k: OssKit) -> void:
	var y := FY + 0.001 + OssKit.FLOOR_LIFT          # the drawn boards: the kit lifts its floor slabs
	# hearth against the east wall
	var hx := X1 - T
	var hz := CHIM.get_center().y
	# the hearth is modelled (tools/blender/kit_arch_props.py: flags, coursed cheeks on corbels, an oak mantel, the breast, a fireback,
	# a grate and four logs; 1 Dec, the model check's family 1): the kit keeps the old blocks' collision only, and the soot and coals
	k.visual = false
	k.block("stone", Vector3(hx - 0.9, y, hz - 1.4), Vector3(hx, y + 0.3, hz + 1.4), true, 0.8)               # hearthstone
	for zz: float in [hz - 1.3, hz + 1.3]:
		k.block("stone", Vector3(hx - 0.55, y, zz - 0.2), Vector3(hx, y + 1.5, zz + 0.2), true, 0.88)   # cheeks
	k.block("stone", Vector3(hx - 0.7, y + 1.5, hz - 1.6), Vector3(hx, y + 1.75, hz + 1.6), true, 0.78)       # mantel
	k.block("stone", Vector3(hx - 0.45, y + 1.75, hz - 1.2), Vector3(hx, y + H1, hz + 1.2), true, 0.92)       # breast
	k.visual = true
	_prop("tavern_hearth", Transform3D(Basis.IDENTITY, Vector3(hx, y, hz)))
	k.block("dark", Vector3(hx - 0.05, y + 0.3, hz - 1.1), Vector3(hx + 0.01, y + 1.5, hz + 1.1), false, 0.3)  # soot back
	_ember_bed(Vector3(hx - 0.3, y + 0.31, hz))
	k.candle_cluster(Vector3(hx - 0.35, y + 1.75, hz - 1.3), 3, 0.12, _rng)
	k.candle_cluster(Vector3(hx - 0.35, y + 1.75, hz + 1.3), 3, 0.12, _rng)
	# bar counter along the north wall, shelves behind
	var bz := Z1 - T
	k.collider(Vector3(15.0, y + 0.5, bz - 1.275), Vector3(7.2, 1.0, 0.55))
	k.collider(Vector3(15.0, y + 1.04, bz - 1.285), Vector3(7.4, 0.08, 0.73))
	for i in 6:                                     # the counter, and the shelves behind it: six 1.2 m bays
		var bx := 12.0 + 1.2 * float(i)
		_prop("bar_counter", Transform3D(Basis.IDENTITY, Vector3(bx, y, bz - 1.285)))
		if i != 0 and i != 3:                       # (that wall's two windows are behind those bays: _panes)
			_prop("bar_shelf" if i % 2 == 0 else "bar_shelf_b", Transform3D(Basis.IDENTITY, Vector3(bx, y, bz - 0.175)))
	for c: float in [12.2, 15.2, 17.9]:
		k.candle_cluster(Vector3(c, y + 1.08, bz - 1.3), 3, 0.12, _rng)
	_barrel(Vector3(19.6, y, bz - 0.5), 1.0)
	_barrel(Vector3(20.36, y, bz - 0.5), 1.0)
	_barrel(Vector3(20.0, y + 0.808, bz - 0.5), 0.85, true)          # (lying in the gap between the two, touching both)
	_barrel(Vector3(21.2, y, bz - 0.5), 1.0)
	_prop("tavern_tap", Transform3D(Basis.IDENTITY, Vector3(19.6 - 0.28, y + 0.5, bz - 0.5)))                     # the barrel's tap (modelled)
	# the keep's duckboard behind the counter (a dwarf at a 1.08 m bar), and a foot step in front
	k.visual = false                                 # (modelled: a slatted duckboard on bearers, an oak step; the blocks keep their collision)
	k.block("wood", Vector3(11.4, y, bz - 0.92), Vector3(BAR_X1 + 0.6, y + DUCK, bz - 0.36), true, 0.62)
	k.block("wood", Vector3(11.6, y, bz - 2.05), Vector3(18.4, y + 0.22, bz - 1.66), true, 0.7)
	k.visual = true
	_prop("tavern_duckboard", Transform3D(Basis.IDENTITY, Vector3((11.4 + BAR_X1 + 0.6) * 0.5, y, bz - 0.64)))
	_prop("tavern_footstep", Transform3D(Basis.IDENTITY, Vector3(15.0, y, bz - 1.855)))
	# four trestle tables with benches
	for tc: Vector2 in [Vector2(12.6, 28.9), Vector2(15.2, 29.6), Vector2(20.4, 28.9), Vector2(21.8, 31.8)]:
		_prop("tavern_table", Transform3D(Basis.IDENTITY, Vector3(tc.x, y, tc.y)))
		k.collider(Vector3(tc.x, y + 0.76, tc.y), Vector3(1.8, 0.08, 0.9))
		for s: float in [-1.0, 1.0]:
			k.collider(Vector3(tc.x + s * 0.7, y + 0.36, tc.y), Vector3(0.12, 0.72, 0.6))
			# the benches (1.5 m bench.glb drawn out to the table's 1.7 m)
			_prop("bench", Transform3D(Basis.IDENTITY.scaled(Vector3(1.13, 1.0, 0.85)), Vector3(tc.x, y, tc.y + s * 0.85)))
			k.collider(Vector3(tc.x, y + 0.445, tc.y + s * 0.85), Vector3(1.7, 0.05, 0.28))
		k.candle_cluster(Vector3(tc.x, y + 0.8, tc.y), 4, 0.18, _rng)
	for ch: Array in CHAIRS:
		_chair(k, Vector3(ch[0], y, ch[1]), float(ch[2]))
	# iron ring chandelier over the room
	for cx: float in [14.2, 20.6]:
		var cc := Vector3(cx, y + H1 - 0.9, 30.2)          # the model's rose plate (0.9 over its ring) meets the ceiling slab
		_prop("chandelier", Transform3D(Basis.IDENTITY, cc))
		for i in 8:                                  # a candle in each of its eight cups
			var a := TAU * float(i) / 8.0
			var p := cc + Vector3(cos(a) * 0.55, 0.0, sin(a) * 0.55)
			(k.candles[1] as Array).append(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.03))
	# rushes / scattered straw on the floor near the door
	_prop("tavern_rushes", Transform3D(Basis.IDENTITY, Vector3(DOOR_X, y, Z0 + T + 0.75)))          # loose strands (modelled), not a slab


## A stout chair facing `yaw` (0 = the sitter faces -z), seat top at 0.47 like the benches.
func _chair(k: OssKit, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	_prop("tavern_chair", Transform3D(b, at))
	k.collider(at + Vector3.UP * 0.445, Vector3(0.5, 0.05, 0.48), b)


## The room's regulars and the keep (core/npc), and the story director (core/story/story.gd).
## A seated DwarfRig has its origin on the floor and rests on a 0.47 m seat (benches and chairs both
## have their tops at 0.47), so seated patrons stand at floor level (`SEAT_Y` 0). Bench sitters sit
## on the bench's centre line, 0.85 m off the table's, with the board's edge 0.4 m in front of them;
## chair sitters sit 0.06 m forward of the chair's centre (clear of its back) with their feet tucked
## (clear of the trestle). Across-the-table neighbours drink as pairs (DwarfNpc.partner).
const SEAT_Y := 0.0
const DUCK := 0.3                     ## duckboard behind the bar
const BAR_X1 := 18.6
const STEP_Y := 0.22                  ## the foot step in front of the counter
const CHAIR_IN := 0.06
## [x, z, sitter yaw] chairs at table ends
const CHAIRS := [
	[12.6 - 1.32, 28.9, -PI * 0.5],
	[15.2 + 1.32, 29.6, PI * 0.5],
	[20.4 - 1.32, 28.9, -PI * 0.5],
	[21.8 + 1.32, 31.8, PI * 0.5],
]
const PATRONS := [
	# [x, z, yaw, seated, hat, seat ("bench"/"chair"/"bar"), talk id, name, partner index]
	[12.25, 28.9 + 0.85, 0.0, true, "helm", "bench", "hesk", "Hesk the Woodcutter", 1],
	[13.0, 28.9 - 0.85, PI, true, "hood", "bench", "", "", 0],
	[12.6 - 1.32, 28.9, -PI * 0.5, true, "", "chair", "", "", -1],
	[15.2 + 1.32, 29.6, PI * 0.5, true, "cap", "chair", "", "", 4],
	[15.5, 29.6 - 0.85, PI, true, "", "bench", "", "", 3],
	[20.1, 28.9 + 0.85, 0.0, true, "bare", "bench", "", "", 6],
	[20.75, 28.9 - 0.85, PI, true, "helm", "bench", "", "", 5],
	[21.8 + 1.32, 31.8, PI * 0.5, true, "", "chair", "brannoc", "Brannoc Bellwright", -1],
	[16.3, 32.34, PI, false, "hood", "bar", "harrow", "Ostrin Harrow", -1],
]
## Chair sitters who now and then get up for a refill: patron index -> route from beside the chair
## to their spot on the bar's foot step (last point, xz; the step is bz - 2.05 .. bz - 1.66), clear
## of the benches (DwarfNpc walks it, the keep serves them there).
const WANDERERS := {
	0: [Vector2(12.9, 31.0), Vector2(14.1, 33.34 - 1.0)],     # Hesk, north side of the first bench
	2: [Vector2(11.4, 30.1), Vector2(12.3, 31.3), Vector2(12.7, 33.34 - 1.0)],      # round the bench's end, off the wall and what hangs on it
	3: [Vector2(16.75, 31.3), Vector2(17.45, 33.34 - 1.0)],
}
const MAX_UP := 2                     ## never more than this many regulars out of their seats at once
## Gather-hour drinkers (30 Nov, NPC-12: the folk who went in at the Keg's door vanished and the room never filled): [x, hat, seed],
## standing at the bar's foot step in the gaps the regulars leave (Ostrin at 16.3, the outings' spots at 12.7, 14.1 and 17.45).
## Shown by how busy the room is (keg_scenes.gd `busy`: 0..1 of six Hearthward folk in), one per third, only while their
## spot is out of the camera's view, so nobody appears in front of the wanderer.
const STANDERS := [[15.2, "cap", 5333], [18.3, "hood", 5371]]
const START_WAITS := [20.0, 45.0, 70.0]   ## first outings staggered: seconds from the Keg being built
## The keep's lane on the duckboard: his belly and apron (0.32 m in front of him) clears the counter's back
## edge (bz - 0.92) and his back (0.2 m) clears the shelves (bz - 0.35); zz/story_test checks both.
const KEEP_IN := 0.575


func _patrons() -> void:
	var y := FY + 0.001 + OssKit.FLOOR_LIFT
	var bz := Z1 - T
	var npcs: Array[DwarfNpc] = []
	for i in PATRONS.size():
		var pt: Array = PATRONS[i]
		var d := DwarfNpc.new()
		d.wanders = WANDERERS.has(i)
		d.name = "Patron%d" % i
		d.facing = float(pt[2])
		d.seed_n = 911 + i * 37
		d.seated = bool(pt[3])
		d.hat = String(pt[4])
		d.talk_id = String(pt[6])
		d.display_name = String(pt[7]) if String(pt[7]) != "" else "Patron"
		var at := Vector3(float(pt[0]), y + SEAT_Y, float(pt[1]))
		var fwd := Vector3(-sin(d.facing), 0.0, -cos(d.facing))
		match String(pt[5]):
			"chair":
				at += fwd * CHAIR_IN
				d.table_edge = -(1.32 - 0.9 - CHAIR_IN)
				d.table_top = 0.8
				d.tuck = true
			"bench":
				d.table_edge = -0.4
				d.table_top = 0.8
			"bar":
				at.y = y + STEP_Y
				d.lean_bar = true
				d.table_top = 1.08 - STEP_Y
				d.table_edge = -absf((bz - 1.65) - at.z)
		add_child(d)
		d.global_position = at
		npcs.append(d)
	for i in PATRONS.size():
		var pidx := int(PATRONS[i][8])
		if pidx >= 0:
			npcs[i].partner = npcs[pidx]
			npcs[i].leader = i < pidx
	var keep := Bartender.new()
	keep.name = "Keep"
	keep.lane_x = Vector2(12.0, BAR_X1 - 0.25)
	keep.lane_z = bz - KEEP_IN
	keep.bar_y = y + 1.08
	keep.bar_z = bz - 0.92
	keep.keg = Vector3(19.6 - 0.42, y + 0.48, bz - 0.5)
	keep.regular = npcs[8]
	add_child(keep)
	keep.global_position = Vector3(15.0, y + DUCK, bz - KEEP_IN)
	for i: int in WANDERERS:
		var w: Array = WANDERERS[i]
		npcs[i].keep = keep
		npcs[i].bar_top = 1.08 - STEP_Y
		npcs[i].bar_edge = -absf((bz - 1.65) - (bz - 1.91))
		for p: Vector2 in w:
			npcs[i].route.append(Vector3(p.x, y, p.y))
		npcs[i].route[npcs[i].route.size() - 1].y = y + STEP_Y
	_stagger = []
	var n := 0
	for i: int in WANDERERS:
		npcs[i].set_trip_wait(float(START_WAITS[n % START_WAITS.size()]))
		_stagger.append(npcs[i])
		n += 1
	_standers.clear()
	for si in STANDERS.size():
		var st: Array = STANDERS[si]
		var sd := DwarfNpc.new()
		sd.name = "Stander%d" % si
		sd.facing = PI                           # facing the counter (north), as Ostrin
		sd.seed_n = int(st[2])
		sd.seated = false
		sd.hat = String(st[1])
		sd.lean_bar = true
		sd.table_top = 1.08 - STEP_Y
		var sat := Vector3(float(st[0]), y + STEP_Y, 32.34)
		sd.table_edge = -absf((bz - 1.65) - sat.z)
		add_child(sd)
		sd.global_position = sat
		_show_stander(sd, false)
		_standers.append(sd)
	var gate := Timer.new()
	gate.name = "OutingGate"
	gate.wait_time = 0.5
	gate.autostart = true
	gate.timeout.connect(_gate_outings)
	add_child(gate)
	var story: Node = load("res://core/story/story.gd").new()
	story.name = "Story"
	add_child(story)
	# songs, dice and arguments among the regulars (core/npc/keg_scenes.gd)
	var scenes: Node = load("res://core/npc/keg_scenes.gd").new()
	scenes.name = "KegScenes"
	scenes.set("patrons", npcs)
	scenes.set("keep", keep)
	add_child(scenes)
	_scenes = scenes


var _stagger: Array[DwarfNpc] = []
var _standers: Array[DwarfNpc] = []
var _scenes: Node


## Staggers the regulars' outings: while MAX_UP of them are away, anyone about to rise waits a little longer.
## Also lets the gather-hour drinkers in or out (STANDERS), one change a tick, each only out of the camera's view.
func _gate_outings() -> void:
	_gate_standers()
	var up := 0
	for d in _stagger:
		if is_instance_valid(d) and d.away:
			up += 1
	if up < MAX_UP:
		return
	for d in _stagger:
		if is_instance_valid(d) and not d.away and d.trip_wait() < 3.0:
			d.set_trip_wait(3.0 + randf() * 3.0)


func _gate_standers() -> void:
	if _standers.is_empty() or not is_instance_valid(_scenes):
		return
	var busy := float(_scenes.get("busy"))
	var want := clampi(int(floorf(busy * 3.0)), 0, _standers.size())    # (a third of six in: one; two thirds: both)
	var shown := 0
	for d in _standers:
		if d.visible:
			shown += 1
	if shown == want:
		return
	var cam := get_viewport().get_camera_3d()
	# in: the first hidden one; out: the last shown one (so the first in is the last out)
	var order := _standers.duplicate()
	if shown > want:
		order.reverse()
	for d: DwarfNpc in order:
		if d.visible == (shown < want):
			continue
		var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		if shown < want and pl != null and pl.global_position.distance_to(d.global_position) < 1.5:
			return                                   # the wanderer stands there
		var head := d.global_position + Vector3.UP * 1.2
		if cam != null and cam.global_position.distance_to(head) < 30.0 and cam.is_position_in_frustum(head):
			return                                   # seen: wait for the camera to look away
		_show_stander(d, shown < want)
		return


## In or out of the room: out, it is hidden and disabled (no pose, no body to bump, no prompt area).
func _show_stander(d: DwarfNpc, on: bool) -> void:
	d.visible = on
	d.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _barrel(at: Vector3, s := 1.0, lying := false) -> void:
	if lying:                                       # on the rack: barrel_tipped.glb lies along x, turned along z
		_prop("barrel_tipped", Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * s), at))
	else:
		_prop("barrel", Transform3D(Basis(Vector3.UP, at.x * 1.7).scaled(Vector3.ONE * s), at))


func _prop(file: String, xf: Transform3D) -> void:
	if not _props.has(file):
		_props[file] = []
	(_props[file] as Array).append(xf)


## One MultiMesh per (model, material set): the whole Keg's furniture is a dozen draws.
func _place_props() -> void:
	for file: String in _props:
		var xfs: Array = _props[file]
		var parts: Array = Props.parts_indoor(file)
		var solid: StaticBody3D = null             # (the rest of the furniture's colliders are in the kit)
		if file.begins_with("barrel"):
			solid = PropSolids.add_file(self, file, parts, xfs, "Solids_" + file)
		elif file == LAMP_POST:
			solid = PropSolids.add(self, AABB(Vector3(-0.06, -0.3, -0.06), Vector3(0.12, 2.9, 0.12)), xfs, "Solids_" + file)
		var i := 0
		for part: Dictionary in parts:
			var mmi := OssKit.multimesh(part.mesh, xfs, part.mat, not file.begins_with("bar_shelf"))
			mmi.name = "Prop_%s_%d" % [file, i]
			mmi.add_to_group(&"final_seat")
			if i == 0 and solid != null:
				mmi.set_meta(&"solids", solid)          # (FinalSeat moves its shapes with the instances)
			add_child(mmi)
			i += 1


## The porch lamp's glass and light hang on its post's own solid: the post is set on the ground as it is now, TerrainStamp cuts the
## porch a metre down after this, and FinalSeat then lowers the post and its solid together (left behind, the lit glass hung in the
## air over an empty cage).
const LAMP_POST := "tavern_lamp_post"


func _porch_lamp() -> void:
	var solid := get_node_or_null("Solids_" + LAMP_POST)
	var post := solid.get_child(0) as Node3D if solid != null else null
	if post == null:
		return                                   # (--no-prop-solids: the audit's run)
	var foot := post.global_position - Vector3.UP * 1.15        # (the shape's centre is 1.15 m over the post's foot)
	var k := OssKit.new()
	k.box("glow", foot + Vector3(0, 2.25, -0.5) - post.global_position, Vector3(0.2, 0.28, 0.2), Basis.IDENTITY, false)
	k.commit(post, "PorchGlass")
	var gl := post.get_node_or_null("Mesh_glow") as MeshInstance3D
	var kin := get_node_or_null("Mesh_glow") as MeshInstance3D         # (the inn sign's lantern: the same warm glass)
	if gl != null and kin != null:
		gl.material_override = kin.material_override
	Interiors.light(post, "DoorLamp", foot + Vector3(0, 2.2, -0.5), Color(1.0, 0.6, 0.28), 1.25, 7.5, false, 0.1)


## The hearth's bed of coals (1 Dec, section 3: a kit "glow" box drew a yellow checker with X marks): the braziers' own heap
## (brazier.glb EmberCoals) drawn out under the grate, dark coal lit in its seams (Brazier.kit_coals), left out of the hearth's light.
func _ember_bed(at: Vector3) -> void:
	var ps := load("res://art/models/brazier.glb") as PackedScene
	var src := ps.instantiate() if ps != null else null
	var bed := src.find_child("EmberCoals*", true, false) as MeshInstance3D if src != null else null
	if bed != null:
		var mat := StandardMaterial3D.new()
		Brazier.kit_coals(mat)
		var mi := MeshInstance3D.new()
		mi.name = "HearthCoals"
		mi.mesh = bed.mesh
		mi.material_override = mat
		mi.layers = Brazier.COAL_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var bb := bed.mesh.get_aabb()          # (1.2 x 0.17 x 1.18 round heap: to the firebox's 0.5 x 0.1 x 1.25)
		var sc := Vector3(0.5 / bb.size.x, 0.1 / bb.size.y, 1.25 / bb.size.z)
		mi.transform = Transform3D(Basis.from_scale(sc), at - Vector3(bb.get_center().x * sc.x, bb.position.y * sc.y, bb.get_center().z * sc.z))
	if src != null:
		src.free()


func _sign(_k: OssKit) -> void:
	var at := Vector3(DOOR_X - 1.5, FY + H1 + 0.1, Z0 - JET)
	var sw: Sway = load("res://core/world/realm/inn_sign.gd").hang(self, global_transform * Transform3D(Basis.IDENTITY, at))
	var lk := OssKit.new()
	lk.keep_lanes = false
	lk.box("glow", Vector3(0, -0.5, -0.95), Vector3(0.2, 0.26, 0.08), Basis(Vector3.UP, PI * 0.5), false, 0.7)   # painted lantern, on the board
	sw.take(lk, 80.0)


## The window glass glows warm to the street but is only drawn from outside: from inside, a lit
## window at night was a flat orange card (the kit's glow material is double-sided); now you see the
## night through the leading. Costs one draw call (the panes are their own surface now).
func _panes_one_sided() -> void:
	var mi := get_node_or_null("Mesh_glow_pane") as MeshInstance3D
	if mi == null:
		return
	if mi.material_override is ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = GLOW_ONE
		mi.material_override = sm
	elif mi.material_override is BaseMaterial3D:
		var m := (mi.material_override as BaseMaterial3D).duplicate() as BaseMaterial3D
		m.cull_mode = BaseMaterial3D.CULL_BACK
		mi.material_override = m
	else:
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The inn's own masonry and boards take firelight: warm albedo (no blue-grey stone), the tables and bar a honey wood,
## the window glass brighter. Copies of the kit's materials: the crypt keeps its cold stone.
const WARM_TINT := {"stone": Color(1.0, 0.9, 0.78), "plaster": Color(1.0, 0.9, 0.76), "floor": Color(1.0, 0.84, 0.66), "wood": Color(1.25, 0.9, 0.62), "slate": Color(0.95, 0.85, 0.78), "brick": Color(1.0, 0.86, 0.72)}


func _warm_materials() -> void:
	for key: String in WARM_TINT:
		var mi := get_node_or_null("Mesh_" + key) as MeshInstance3D
		if mi == null or not (mi.material_override is StandardMaterial3D):
			continue
		var m := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = m.albedo_color * (WARM_TINT[key] as Color)
		mi.material_override = m
	for gn: String in ["Mesh_glow", "Mesh_glow_pane"]:
		var gl := get_node_or_null(gn) as MeshInstance3D
		if gl != null and gl.material_override is ShaderMaterial:
			var sg := (gl.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			sg.set_shader_parameter("energy", 1.25)
			gl.material_override = sg
		elif gl != null and gl.material_override is StandardMaterial3D:
			var gm := (gl.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			gm.emission_energy_multiplier = 0.16
			gl.material_override = gm


func _lights() -> void:
	var hz := CHIM.get_center().y
	var cy := FY + H1 * 0.5
	Interiors.add("tavern", Vector3((X0 + X1) * 0.5, cy, (Z0 + Z1) * 0.5), 0.0, Vector3((X1 - X0) * 0.5 - T, H1 * 0.5 + 0.1, (Z1 - Z0) * 0.5 - T))
	# the hearth: the room's heart, a soft-shadowed fire (about 1900 K) that throws the tables' shadows across the floor
	var hl := Interiors.light(self, "Hearth", Vector3(X1 - T - 0.8, FY + 0.9, hz), Color(1.0, 0.42, 0.12), 3.5, 11.0, true, 0.12)   # (the rug's pool, 1.4 m off, is in it)
	hl.set_meta(&"fire", true)
	hl.light_cull_mask &= ~Brazier.COAL_LAYER         # (its coals glow in their seams, not lit flat peach by their own fire)
	# two iron-ring chandeliers (a ring of wax: 2300 K) with shadows; they carry the tables' candle pools (each table is within 2 m of one)
	for cx: float in [14.2, 20.6]:
		var ch := Interiors.light(self, "Chandelier", Vector3(cx, FY + H1 - 0.7, 30.2), Color(1.0, 0.7, 0.36), 1.95, 7.5, true, 0.06)
		# the Keg is firelight (9 Dec): the Gloom rose at the bar of the room hearth.gd already counts as a rest, and a Shade
		# could form at a table. Light, not a fire: no checkpoint, no camps refilled (LightGrid's "mirror", as a camp's fire is);
		# two rings of 7.6 m from the chandeliers reach every corner of the floor and about 2.5 m past the long walls
		LightGrid.register(ch, 7.6, LightGrid.MIRROR)
		ch.tree_exiting.connect(func() -> void: LightGrid.unregister(ch))
	# the counter's candles: one pool for both ends
	Interiors.light(self, "BarCandles", Vector3(14.9, FY + 1.5, Z1 - T - 1.3), Color(1.0, 0.7, 0.36), 1.15, 5.2, false, 0.09)
	# out of the door and the front windows the room spills warm onto the porch and the yard: one light a window, one at the door (_porch_lamp)
	Interiors.shaft(self, "DoorTrail", Vector3(DOOR_X, FY + 1.55, Z0 - 0.15), Vector3(0.0, -0.35, -1.0), Color(1.0, 0.55, 0.22), 1.35, 12.0, 28.0)
	var warm := Color(1.0, 0.58, 0.24)
	for at: float in [1.8, 4.8, 10.6, 13.6]:
		var wx := X0 + at
		Interiors.shaft(self, "WindowTrail_%d" % int(wx * 10.0), Vector3(wx, FY + 1.55, Z0 - 0.2), Vector3(0.0, -0.5, -1.0), warm, 0.95, 9.0, 18.0)
	# the upper storey's five windows in two lights
	var uy := FY + H1
	for at2: float in [4.0, 11.9]:
		var ux := X0 - JET + at2
		Interiors.shaft(self, "UpperTrail_%d" % int(ux * 10.0), Vector3(ux, uy + 1.67, Z0 - JET - 0.12), Vector3(0.0, -0.65, -1.0), warm, 0.9, 11.0, 18.0)
	# the fire: the braziers' flame cards (1 Dec, section 3: a small orange particle blur), two side by side along the logs, sized
	# to the firebox's mouth (lintel at 1.31 over the hearth), sparks lifting up the flue
	for side: Array in [[-0.28, 0.72], [0.3, 0.6]]:
		var fire := DressedProps.fire_cards()
		if fire == null:
			break
		fire.name = "HearthFire"
		add_child(fire)
		fire.scale = Vector3.ONE * float(side[1])
		fire.global_position = Vector3(X1 - T - 0.3, FY + 0.53 + 0.31 * float(side[1]), CHIM.get_center().y + float(side[0]))
