extends RefCounted
## THE FALLING MOUNTAIN'S WATER (no class_name): the two-stage fall, the plunge pool, the spray and mist, the cold lights and the
## roar. Everything is built in the fall model's LOCAL frame (LandmarkSites.fall_xf(): origin at the pool's middle on the water
## line, local -Z toward the cliff, +X to the right of someone facing it) and carried by one holder node, so the same numbers
## are the Blender pass's spec (the cliff face must stand just behind the curtains: see FACE below).
##   stage 1  the lip (0, 45, -24) down 22 m to the ledge (0, 23, -19.8), 5.5 m wide widening to 8.4: thin and clear at the lip
##   stage 2  from the ledge (0, 22.8, -19) down to the pool (0, 0.6, -11.9), 9 m widening to 13: broken in the middle, a boil at its foot
## Colour (Luke, 24 Nov: "extremely vibrant but still dark fantasy"): sapphire and teal depth, moonlit white on top, a teal fog
## and a faintly luminous mist, bioluminescent glints on the pool; the water is capped under the glow threshold so a fire stays brighter.
## All shader and GPU particles: nothing runs per frame (the sound looks four times a second).

const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const Sound := preload("res://core/world/realm/landmarks/landmark_sound.gd")
const SHEET := "res://core/world/realm/landmarks/fall_sheet.gdshader"
const FOAM := "res://core/world/realm/landmarks/fall_foam.gdshader"
const REALM_WATER := "res://world/realm/realm_water.gdshader"

const POOL_R := LandmarkSites.POOL_R
const CHURN_R := 10.0                          ## m: the boil under the fall's foot (realm_water's plunge churn)
## The curtains' centrelines (local), top to bottom, with their widths. The model's cliff face stands 0.3 to 0.6 m behind them.
const STAGE1 := [Vector3(0.0, 45.0, -24.0), Vector3(0.0, 40.0, -23.2), Vector3(0.0, 34.0, -22.0), Vector3(0.0, 28.0, -20.8), Vector3(0.0, 23.2, -19.8)]
const STAGE1_W := [5.5, 6.5, 7.2, 7.8, 8.4]
const STAGE2 := [Vector3(0.0, 22.8, -19.0), Vector3(0.0, 18.0, -17.8), Vector3(0.0, 12.0, -15.8), Vector3(0.0, 6.0, -13.6), Vector3(0.0, 0.02, -11.72)]      # (to the pool's face: it ended 0.6 m over it, a straight hem with the rock showing under)
const STAGE2_W := [9.0, 10.0, 11.0, 12.0, 13.0]
const BOW := 0.18                              ## how far each curtain bellies out from the cliff at its middle, of its half width (1 Dec, the tour: flat from the side)
const FOOT := Vector3(0.0, 0.6, -11.9)         ## where stage 2 lands
const LEDGE := Vector3(0.0, 23.0, -19.4)       ## where stage 1 lands
const DEEP := Color(0.004, 0.03, 0.075)
const SHALLOW := Color(0.02, 0.11, 0.14)


## `xf` is the fall model's world frame. Returns the holder (children are in the local frame).
static func build(host: Node3D, xf: Transform3D) -> Node3D:
	var h := Node3D.new()
	h.name = "FallWater"
	host.add_child(h)
	h.global_transform = xf
	_curtains(h, xf)
	_pool(h, xf)
	_spray(h, xf)
	_lights(h, xf)
	_fog(h, xf)
	# heard to 230 m (the brief asks 150: the roar carries past the ridge that hides the foot, so the ear finds the fall before the eye)
	LM.voice(host, "FallRoar", xf * Vector3(0.0, 12.0, -14.0), Sound.roar(), -3.0, 20.0, 230.0)
	return h


static func _stage(h: Node3D, nm: String, pts: Array, widths: Array, top_foam: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = LM.ribbon(pts, widths, BOW)
	# foot_foam 1 on both stages: stage 1's foot is the ledge, stage 2's the pool (said here, not left to the shader's default)
	mi.material_override = LM.shader_mat(SHEET, {"len": LM.ribbon_len(pts), "top_foam": top_foam, "foot_foam": 1.0, "speed": 9.5 if top_foam < 0.5 else 11.0})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 8.0
	mi.add_to_group(Groups.CULL_SKIP)
	h.add_child(mi)


static func _veil(h: Node3D, nm: String, pts: Array, widths: Array, top_foam: float) -> void:
	var p2: Array = []
	var w2: Array = []
	for i in pts.size():
		var t := float(i) / float(pts.size() - 1)
		p2.append((pts[i] as Vector3) + Vector3(0.0, 0.0, 0.3 + 0.35 * t))      # off the curtain, more so as it falls
		w2.append(float(widths[i]) * 0.78)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = LM.ribbon(p2, w2, BOW)
	var vm := LM.shader_mat(SHEET, {"len": LM.ribbon_len(p2), "top_foam": top_foam, "foot_foam": 1.0, "speed": 12.5 if top_foam < 0.5 else 14.0, "gain": 0.5})
	vm.render_priority = 1                 # (always over its sheet: two blended ribbons sorted by centre swapped order as the eye moved)
	mi.material_override = vm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 8.0
	mi.add_to_group(Groups.CULL_SKIP)
	h.add_child(mi)


static func _curtains(h: Node3D, xf: Transform3D) -> void:
	_stage(h, "Stage1", STAGE1, STAGE1_W, 0.0)
	_stage(h, "Stage2", STAGE2, STAGE2_W, 1.0)
	# a thinner veil a little in front of each, falling faster: the fall reads as a body of water with depth, not one painted
	# sheet (29 Nov, the water review: "the falls is one flat streaked sheet")
	_veil(h, "Stage1Veil", STAGE1, STAGE1_W, 0.0)
	_veil(h, "Stage2Veil", STAGE2, STAGE2_W, 1.0)
	# the ledge's own splash: a flat skin of foam where stage 1 lands and stage 2 spreads
	var pm := PlaneMesh.new()
	pm.size = Vector2(11.0, 3.4)
	LM.card(h, "LedgeSplash", pm, LM.shader_mat(FOAM, {"impact": Vector2(0.0, 0.0), "gain": 0.6}), xf * Vector3(0.0, 23.0, -19.2), 200.0)


static func _pool(h: Node3D, xf: Transform3D) -> void:
	var xf_foot := xf * FOOT
	# the surface: the realm's own water (dark, sky-mirroring), sapphire and teal, a livelier ripple than a fen's
	var wm := LM.shader_mat(REALM_WATER, {"deep_color": DEEP, "shallow_color": SHALLOW,
		"ripple": 0.42, "sky_strength": 0.75, "vortex_tint": Vector3(0.12, 0.45, 0.72), "fade_depth": 0.6,
		# 24 Nov water AAA: luminous turquoise, a boil at the foot (white water, bubbles, rings going out), plankton, the wind's chop
		"tint_force": Vector4(0.0, 0.62, 0.66, 1.0), "churn": Vector4(xf_foot.x, xf_foot.z, CHURN_R, 1.0), "bio_floor": 1.0,
		"shore_foam": 1.0, "caustic_gain": 1.3})
	preload("res://core/world/realm/water_flow.gd").apply_tier(wm)
	# (30 Nov, the assets audit: card() takes a WORLD point, and Vector3.ZERO put this 36 m plane, its churn, caustics and glints at
	# the world's origin instead of on the pool)
	# (square to the world, not to the fall: its cells are the Realm's own water cells, which are left out under it)
	LM.card(h, "PlungePool", _sheet(), wm, xf.origin).global_basis = Basis.IDENTITY
	# the white on it
	var fm := PlaneMesh.new()
	fm.size = Vector2((POOL_R + 1.0) * 2.0, (POOL_R + 1.0) * 2.0)
	var imp := Vector2(FOOT.x, FOOT.z) / (POOL_R + 1.0)
	LM.card(h, "PoolFoam", fm, LM.shader_mat(FOAM, {"impact": imp, "lace_tex": preload("res://core/world/realm/water_flow.gd").patterns()[1]}), xf * Vector3(0.0, 0.05, 0.0), 230.0)


## The pool's surface, round POOL_C: the cells of the land's grid that RealmLand leaves out of its water sheet for it (the same test),
## so the two meet edge to edge and neither lies over the other.
static func _sheet() -> ArrayMesh:
	var land: GDScript = load("res://core/world/realm/realm_land.gd")
	var st: float = land.STEP
	var c := LandmarkSites.POOL_C
	var i0 := floori((c.x - RealmLayout.FALL_POOL_R - float(land.GX0)) / st)
	var j0 := floori((c.y - RealmLayout.FALL_POOL_R - float(land.GZ0)) / st)
	var n := ceili(RealmLayout.FALL_POOL_R * 2.0 / st) + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(j0, j0 + n):
		for i in range(i0, i0 + n):
			var at := Vector2(float(land.GX0) + float(i) * st, float(land.GZ0) + float(j) * st) - c
			if (at + Vector2(st, st) * 0.5).length() >= RealmLayout.FALL_POOL_R:
				continue
			var b := verts.size()
			verts.append_array(PackedVector3Array([Vector3(at.x, 0.0, at.y), Vector3(at.x + st, 0.0, at.y), Vector3(at.x, 0.0, at.y + st), Vector3(at.x + st, 0.0, at.y + st)]))
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var up := PackedVector3Array()
	up.resize(verts.size())
	up.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = up
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _spray(h: Node3D, xf: Transform3D) -> void:
	# spray flung up where the fall lands, and the fall's own edge-mist blown off it
	var foot := xf * FOOT
	var up := ParticleProcessMaterial.new()
	up.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	up.emission_box_extents = Vector3(5.0, 0.4, 1.4)
	up.direction = Vector3(0.0, 1.0, 0.45)
	up.spread = 32.0
	up.initial_velocity_min = 3.0
	up.initial_velocity_max = 11.0
	up.gravity = Vector3(0.0, -3.2, 1.6)
	up.scale_min = 0.5
	up.scale_max = 1.6
	up.color_ramp = LM.ramp(0.6, 0.8)
	LM.emit(h, "FootSpray", foot + Vector3.UP * 0.5, 260, 2.6, up, LM.quad(Vector2(0.2, 0.2), Color(0.75, 0.97, 1.0, 1.0)), AABB(Vector3(-16, -3, -16), Vector3(32, 22, 32)), 240.0)
	# and the cloud it throws up: the vistas' spray card (turned to the eye, boiling, soft against what it stands in), three across the foot
	for k in 3:
		var qm := QuadMesh.new()
		qm.size = Vector2(8.5, 6.0)
		qm.center_offset = Vector3(0.0, 2.2, 0.0)
		var sc := LM.card(h, "FootCloud%d" % k, qm, LM.shader_mat("res://core/world/realm/vistas/fall_spray.gdshader", {"density": 0.42}), xf * Vector3(-4.2 + 4.2 * float(k), 0.2, -10.6 + 0.5 * float(k % 2)), 230.0)
		sc.extra_cull_margin = 6.0
		sc.set_instance_shader_parameter("seed", 1.7 * float(k))
	# glints of moonlight in the spray (small bright motes, blown with it)
	var gl := ParticleProcessMaterial.new()
	gl.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	gl.emission_box_extents = Vector3(6.0, 6.0, 2.0)
	gl.direction = Vector3(0.0, 0.3, 1.0)
	gl.spread = 40.0
	gl.initial_velocity_min = 0.4
	gl.initial_velocity_max = 2.4
	gl.gravity = Vector3(0.0, 0.2, 0.9)
	gl.color_ramp = LM.ramp(0.8, 1.0)
	LM.emit(h, "SprayGlints", foot + Vector3(0.0, 5.0, 0.0), 70, 3.4, gl, LM.quad(Vector2(0.07, 0.07), Color(0.8, 0.9, 1.0, 1.0)), AABB(Vector3(-16, -3, -16), Vector3(32, 26, 32)), 160.0)
	# the ledge: spray blowing off the halfway stone
	var lg := ParticleProcessMaterial.new()
	lg.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	lg.emission_box_extents = Vector3(3.6, 0.3, 0.8)
	lg.direction = Vector3(0.0, 0.7, 1.0)
	lg.spread = 38.0
	lg.initial_velocity_min = 2.0
	lg.initial_velocity_max = 7.0
	lg.gravity = Vector3(0.0, -4.2, 1.4)
	lg.color_ramp = LM.ramp(0.6, 0.7)
	LM.emit(h, "LedgeSpray", xf * (LEDGE + Vector3(0.0, 0.4, 0.8)), 120, 2.2, lg, LM.quad(Vector2(0.17, 0.17), Color(0.75, 0.97, 1.0, 1.0)), AABB(Vector3(-12, -4, -10), Vector3(24, 16, 24)), 200.0)
	# the mist on the pool: low, slow, faintly luminous teal
	var mist := ParticleProcessMaterial.new()
	mist.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(POOL_R * 0.8, 0.4, POOL_R * 0.8)
	mist.direction = Vector3.UP
	mist.spread = 40.0
	mist.initial_velocity_min = 0.15
	mist.initial_velocity_max = 0.7
	mist.gravity = Vector3(0.0, 0.08, 0.3)
	mist.scale_min = 0.9
	mist.scale_max = 2.0
	mist.color_ramp = LM.ramp(0.8, 0.05)      # (0.085: each puff stood out as a round teal blob)
	LM.emit(h, "PoolMist", xf * Vector3(0.0, 1.5, -2.0), 60, 8.0, mist, LM.quad(Vector2(5.0, 5.0), Color(0.40, 0.85, 0.88, 1.0)), AABB(Vector3(-24, -3, -24), Vector3(48, 14, 48)), 220.0)
	# luminous spores lifting from the moss on the banks: teal and a little green, slow
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	sp.emission_ring_axis = Vector3.UP
	sp.emission_ring_radius = POOL_R + 1.5
	sp.emission_ring_inner_radius = POOL_R - 1.0
	sp.emission_ring_height = 1.0
	sp.direction = Vector3.UP
	sp.spread = 25.0
	sp.initial_velocity_min = 0.1
	sp.initial_velocity_max = 0.5
	sp.gravity = Vector3(0.0, 0.03, 0.0)
	sp.color_ramp = LM.ramp(0.9, 0.9)
	LM.emit(h, "Spores", xf * Vector3(0.0, 1.0, 0.0), 46, 7.0, sp, LM.quad(Vector2(0.09, 0.09), Color(0.2, 1.0, 0.8, 1.0)), AABB(Vector3(-22, -2, -22), Vector3(44, 10, 44)), 90.0)


static func _lights(h: Node3D, xf: Transform3D) -> void:
	# the pool's cool blue-white glow, the ledge's, and a teal fill on the bank's moss: three small unshadowed lights
	LM.light(h, "PoolLight", xf * Vector3(0.0, 3.0, -7.0), Color(0.30, 0.72, 0.95), 2.6, 24.0, &"fill", 110.0, 28.0, 0.5)
	LM.light(h, "LedgeLight", xf * Vector3(0.0, 24.5, -16.0), Color(0.50, 0.78, 1.0), 1.7, 15.0, &"fill", 100.0, 24.0, 0.3)
	LM.light(h, "MossLight", xf * Vector3(-12.0, 1.8, 3.0), Color(0.18, 0.95, 0.75), 1.1, 9.0, &"fill", 60.0, 16.0)


static func _fog(h: Node3D, xf: Transform3D) -> void:
	# teal fog lying in the gorge and over the pool (the night's own fog goes teal here)
	LM.fog(h, "GorgeFog", xf * Vector3(0.0, 9.0, -6.0), Vector3(52.0, 26.0, 46.0), Color(0.10, 0.34, 0.40), Color(0.0, 0.05, 0.07), 0.05)
