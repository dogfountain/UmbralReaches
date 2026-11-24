class_name KnifeFx
extends RefCounted
## Shade Knives (core/skills/skill_knives.gd, shade_knife.gd), rebuilt on the real-FX kit. UMBRAL: blades of shadow, not glowing
## spikes. docs/skills_aaa/kit.md has the sheet; Rift Bolt (bolt_fx.gd) is the reference for restraint (seven knives per cast).
##   SWEEP   (anticipation) the staff's sweep sheds a fan of streaks and a few embers along the arc, a short pulse of light
##   FLIGHT  a dark faceted blade (hard edge, a thin violet rim, a hot point at the tip); the lead blades shed an ember stream and
##           the centre blade leaves a wisp of lit smoke every 0.16 s
##   IMPACT  a 2-frame flash with a star and a cut in the air (a small refraction ring), streaks that bounce off stone, a wisp,
##           a pinch of dust on a floor, a soot mark (lead blade on stone only); on a foe a mark-sized spray
##   BLAST   (rank III) a flash, a ring on the ground to the blast radius, streaks, a dark lit puff, chips, a light
## Pools are the kit's; the blade mesh and its two materials are built once (the loading screen casts the spell and draws them).

const EL := &"umbral"

static var _mesh: ArrayMesh
static var _tip_mesh: SphereMesh
static var _mat: StandardMaterial3D
static var _tip_mat: StandardMaterial3D


## The blade of shadow, added under `parent`: returns the node to hide when the knife bursts. Faces -Z (the flight direction).
static func blade(parent: Node3D) -> Node3D:
	_shared()
	var root := Node3D.new()
	root.name = "Blade"
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var tip := MeshInstance3D.new()
	tip.mesh = _tip_mesh
	tip.material_override = _tip_mat
	tip.position = Vector3(0.0, 0.0, -0.46)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tip)
	parent.add_child(root)
	return root


static func _shared() -> void:
	if _mesh != null:
		return
	# a flat diamond blade with a ridge: tip, shoulders, tail, and a thin top and bottom on the spine (hard flat facets)
	var t := Vector3(0.0, 0.0, -0.5)
	var l := Vector3(-0.055, 0.0, -0.08)
	var r := Vector3(0.055, 0.0, -0.08)
	var a := Vector3(0.0, 0.0, 0.24)
	var u := Vector3(0.0, 0.02, -0.1)
	var d := Vector3(0.0, -0.02, -0.1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri: Array in [[t, l, u], [t, u, r], [t, d, l], [t, r, d], [a, u, l], [a, r, u], [a, l, d], [a, d, r]]:
		for v: Vector3 in tri:
			st.add_vertex(v)
	st.generate_normals()
	_mesh = st.commit()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.03, 0.022, 0.05)
	_mat.metallic = 0.75
	_mat.roughness = 0.28
	_mat.emission_enabled = true
	_mat.emission = Color(0.5, 0.18, 1.1)
	_mat.emission_energy_multiplier = 0.55
	_mat.rim_enabled = true
	_mat.rim = 0.9
	_mat.rim_tint = 0.4
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tip_mesh = SphereMesh.new()
	_tip_mesh.radius = 0.02
	_tip_mesh.height = 0.04
	_tip_mesh.radial_segments = 8
	_tip_mesh.rings = 4
	_tip_mat = StandardMaterial3D.new()
	_tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tip_mat.albedo_color = Color(2.6, 1.6, 4.4)


## The staff's sweep: `from` the staff head, `fwd` the aim, `flat` the aim along the ground, `chest` the sweep's mid point.
static func sweep(from: Vector3, fwd: Vector3, flat: Vector3, chest: Vector3) -> void:
	var side := flat.cross(Vector3.UP).normalized()
	RealFx.flash(from + fwd * 0.1, EL, 0.4, 3, 0.7)
	RealFx.sparks(from, fwd, EL, {"count": 0.7, "cone": 0.85, "speed": Vector2(6.0, 14.0), "life": 0.32, "gravity": Vector3.ZERO, "streak": 0.05})
	RealFx.smoke(from + fwd * 0.2, EL, {"count": 0.22, "size": Vector2(0.2, 0.4), "life": 1.0, "up": fwd, "speed": Vector2(0.6, 2.2), "cone": 0.8,
		"radius": 0.06, "grow": 2.0, "hot": 0.2})
	RealFx.light(from, EL, 3.0, 5.0, 0.18, RealCurves.PULSE, {"pri": 3})
	for i in 3:
		var k := float(i - 1)
		var at := chest + side * k * 0.6 - flat * absf(k) * 0.25
		RealFx.later(0.03 * float(i), func() -> void:
			RealFx.embers(at, EL, {"count": 0.25, "life": 0.9, "speed": Vector2(0.1, 0.5), "cone": 1.4, "lift": 0.4}))


## A wisp of lit smoke left on the flight line (the centre blade, every 0.16 s).
static func wisp(at: Vector3, dir: Vector3) -> void:
	RealFx.smoke(at, EL, {"count": 0.07, "size": Vector2(0.14, 0.26), "life": 0.8, "up": -dir, "speed": Vector2(0.1, 0.5), "cone": 1.2,
		"radius": 0.03, "grow": 2.0, "hot": 0.15, "lift": 0.2})


## The ember stream riding a blade. Null when the pool's four are busy (the blade keeps its edge, nothing else changes).
static func wake(k: Node3D) -> RealHost.Slot:
	return RealFx.stream(k, EL, {"life": 0.4, "speed": Vector2(0.1, 0.9), "cone": 1.5, "size": Vector2(0.022, 0.045), "energy": 1.3, "flicker": 0.4})


## A blade landing. `n` the surface normal (-flight on a body), `foe` it struck a body, `lead` this is one of the blades that
## carries the light, the shock and the soot mark (the rest keep to the flash, streaks and wisp so seven blades stay light).
static func impact(at: Vector3, n: Vector3, foe: bool, lead: bool) -> void:
	var floor_hit := n.y > 0.6
	var fy := at.y - 0.03 if floor_hit else -10000.0
	RealFx.flash(at + n * 0.05, EL, 0.42 if foe else 0.3, 2, 0.6)
	RealFx.sparks(at, n, EL, {"count": 0.55 if foe else 0.4, "cone": 1.0, "speed": Vector2(3.0, 9.0), "life": 0.55, "ground": fy, "streak": 0.04})
	if foe:
		RealFx.sparks(at, n, EL, {"count": 0.3, "cone": PI, "speed": Vector2(2.0, 5.5), "life": 0.5, "gravity": Vector3(0.0, -6.0, 0.0)})
	RealFx.smoke(at + n * 0.1, EL, {"count": 0.12, "size": Vector2(0.18, 0.36), "life": 1.0, "up": n, "speed": Vector2(0.3, 0.9), "cone": 1.0,
		"radius": 0.06, "grow": 2.0, "hot": 0.25, "ground": fy})
	if lead:
		RealFx.light(at + n * 0.4, EL, 2.0, 3.5, 0.14, RealCurves.PULSE, {"pri": 1})
		RealFx.shock(at + n * 0.03, n if floor_hit else Vector3.ZERO, EL, 0.5, 0.16, 0.025)
		if not foe and floor_hit:
			RealFx.decal(at, n, &"scorch", 0.3, 3.5, EL, 0.5)
	if floor_hit:
		RealFx.dust(at, n, EL, 0.5, 0.25, {"life": 0.8})


## Rank III: the blade bursts, half its blow to everything within `r`.
static func blast(at: Vector3, r: float) -> void:
	var fy := RealFx.ground(at)
	var near_floor := absf(at.y - fy) < 0.9
	RealFx.flash(at, EL, r * 0.3, 3, 0.8)
	RealFx.light(at, EL, 5.0, r * 2.4, 0.3, RealCurves.PULSE, {"pri": 2})
	RealFx.shock(at, Vector3.UP if near_floor else Vector3.ZERO, EL, r * 1.1, 0.3, 0.045)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.8, "cone": PI, "speed": Vector2(3.0, 9.0), "life": 0.7, "ground": fy, "streak": 0.045})
	RealFx.smoke(at, EL, {"count": 0.35, "size": Vector2(0.5, 1.0), "life": 1.8, "speed": Vector2(0.5, 1.8), "cone": 1.2, "radius": 0.2,
		"grow": 2.2, "hot": 0.35, "decay": 1.5, "ground": fy})
	if near_floor:
		RealFx.dust(Vector3(at.x, fy, at.z), Vector3.UP, EL, r * 0.8, 0.5, {"life": 1.2})
		RealFx.debris(Vector3(at.x, fy + 0.1, at.z), Vector3.UP, EL, {"count": 0.3, "ground": fy, "life": 1.0})
