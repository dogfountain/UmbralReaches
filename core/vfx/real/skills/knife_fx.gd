class_name KnifeFx
extends RefCounted
## Shade Knives (core/skills/skill_knives.gd, shade_knife.gd) on the real-FX kit. UMBRAL: thrown DAGGERS of shadow-steel, real
## ones (art/models/vfx/blade.obj: a leaf blade with a ridge, a guard, a grip and a pommel), each drawing a thin wake of void.
##   SWEEP   (anticipation) the staff's sweep is a crescent of void cut through the air in front of the wanderer
##   FLIGHT  the dagger (dark metal, a violet edge, a hot point at the tip) and its wake: a thin cone of streaks behind it
##   IMPACT  a cut: a crescent slashed across the hit and a blot of void behind it, a 2-frame flash, a few short streaks; a soot
##           mark (lead blade on stone only)
##   BLAST   (rank III) a starburst, a crown of void, a ring on the ground to the blast radius, slivers, a light
## Pools are the kit's; the blade's two materials are built once (the loading screen casts the spell and draws them).

const EL := &"umbral"
const BLADE := preload("res://art/models/vfx/blade.obj")

static var _tip_mesh: SphereMesh
static var _mat: StandardMaterial3D
static var _tip_mat: StandardMaterial3D


## The dagger, added under `parent`: returns the node to hide when the knife bursts. Faces -Z (the flight direction).
static func blade(parent: Node3D) -> Node3D:
	_shared()
	var root := Node3D.new()
	root.name = "Blade"
	var mi := MeshInstance3D.new()
	mi.mesh = BLADE
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var tip := MeshInstance3D.new()
	tip.mesh = _tip_mesh
	tip.material_override = _tip_mat
	tip.position = Vector3(0.0, 0.0, -0.6)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tip)
	parent.add_child(root)
	return root


static func _shared() -> void:
	if _mat != null:
		return
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.05, 0.04, 0.075)
	_mat.metallic = 0.85
	_mat.roughness = 0.24
	_mat.emission_enabled = true
	_mat.emission = Color(0.5, 0.18, 1.1)
	_mat.emission_energy_multiplier = 1.3            # (a dark blade is not seen at all at night ten metres off)
	_mat.rim_enabled = true
	_mat.rim = 0.9
	_mat.rim_tint = 0.4
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tip_mesh = SphereMesh.new()
	_tip_mesh.radius = 0.018
	_tip_mesh.height = 0.036
	_tip_mesh.radial_segments = 8
	_tip_mesh.rings = 4
	_tip_mat = StandardMaterial3D.new()
	_tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tip_mat.albedo_color = Color(2.6, 1.6, 4.4)


## The staff's sweep: `from` the staff head, `fwd` the aim, `flat` the aim along the ground, `chest` the sweep's mid point.
static func sweep(from: Vector3, fwd: Vector3, flat: Vector3, chest: Vector3) -> void:
	var side := flat.cross(Vector3.UP).normalized()
	RealFx.flash(from + fwd * 0.1, EL, 0.3, 3, 0.7)
	# the crescent, lying flat in front of the chest with its edge leading down the throw
	RealFx.card(chest + flat * 0.7, EL, &"crescent", 1.4, 0.26, {"stand": 2.0, "basis": Basis(side, flat, Vector3.UP).rotated(side, 0.6), "to": 3.0, "tin": 0.0, "tout": 0.6,     # (tipped back to face the camera behind you)
		"distort": 0.03, "edge": 0.16, "flash": 1.0})
	RealFx.light(from, EL, 3.0, 5.0, 0.18, RealCurves.PULSE, {"pri": 3})


## A mote left on the flight line (the centre blade, every 0.16 s).
static func wisp(at: Vector3, _dir: Vector3) -> void:
	RealFx.embers(at, EL, {"count": 0.04, "life": 0.7, "speed": Vector2(0.05, 0.3), "cone": PI, "lift": 0.2})


## The wake riding a blade: a thin cone of streaks behind it. Null when the pool's streams are busy (the blade keeps its edge).
static func wake(k: Node3D) -> RealHost.Slot:
	var s := RealFx.stream(k, EL, {"life": 0.4, "speed": Vector2(0.1, 0.9), "cone": 1.5, "size": Vector2(0.018, 0.035), "energy": 1.3, "flicker": 0.4})
	if s != null:
		s.node.amount_ratio = 0.2
		RealFx.stream_layer(s, RealFx.surf(k.global_position, EL, &"streak", {"follow": k, "rot": true, "basis": BoltFx.BACK, "hold": true, "life": 0.4,
			"tin": 0.3, "tout": 0.5, "r0": 0.075, "r1": 0.0, "h": 2.0, "tile": Vector2(1.0, 0.5), "scroll": Vector2(0.0, -4.0), "body": 0.2,
			"erode": Vector2(0.1, 0.1), "fade": Vector3(0.02, 0.7, 0.0), "taper": 0.3, "fresnel": 0.0, "solid": 0.3, "soft": 0.03}))        # (soft: it rides the blade)
	return s


## A blade landing. `n` the surface normal (-flight on a body), `foe` it struck a body, `lead` this is one of the blades that
## carries the light and the soot mark (the rest keep to the cut and the flash so seven blades stay light).
static func impact(at: Vector3, n: Vector3, foe: bool, lead: bool) -> void:
	var floor_hit := n.y > 0.6
	var fy := at.y - 0.03 if floor_hit else -10000.0
	RealFx.flash(at + n * 0.05, EL, 0.3 if foe else 0.22, 2, 0.6)
	RealFx.card(at + n * 0.1, EL, &"crescent", 0.6, 0.3, {"to": 1.4 if foe else 1.1, "tin": 0.0, "tout": 0.7, "distort": 0.03, "edge": 0.16, "grow": 4.0, "soft": 0.06})
	RealFx.card(at + n * 0.08, EL, &"splat", 0.3, 0.4, {"to": 0.8 if foe else 0.6, "tin": 0.0, "tout": 0.7, "grow": 4.0, "distort": 0.07, "edge": 0.2, "soft": 0.06})
	RealFx.sparks(at, n, EL, {"count": 0.12 if foe else 0.08, "cone": 1.0, "speed": Vector2(2.0, 5.0), "life": 0.3, "ground": fy, "streak": 0.04})
	if lead:
		RealFx.light(at + n * 0.4, EL, 2.0, 3.5, 0.14, RealCurves.PULSE, {"pri": 1})
		if not foe and floor_hit:
			RealFx.decal(at, n, &"scorch", 0.3, 3.5, EL, 0.5)


## Rank III: the blade bursts, half its blow to everything within `r`.
static func blast(at: Vector3, r: float) -> void:
	var fy := RealFx.ground(at)
	var near_floor := absf(at.y - fy) < 0.9
	RealFx.flash(at, EL, r * 0.25, 3, 0.8)
	# (9 Dec: star flashed whole over a whole splat burned a white disc a metre wide at 0.15 s; the star half-flashed, the splat
	# at 0.6 keep the violet)
	RealFx.card(at, EL, &"star", r * 0.6, 0.24, {"to": r * 1.5, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "flash": 0.5})
	RealFx.card(at, EL, &"splat", r * 0.5, 0.4, {"to": r * 1.2, "tin": 0.0, "tout": 0.7, "grow": 4.0, "distort": 0.07, "edge": 0.2, "energy": 0.6})
	RealFx.light(at, EL, 5.0, r * 2.4, 0.3, RealCurves.PULSE, {"pri": 2})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.2, "cone": PI, "speed": Vector2(2.0, 6.0), "life": 0.4, "ground": fy, "streak": 0.045})
	if near_floor:
		var feet := Vector3(at.x, fy, at.z)
		RealFx.ring(feet, Vector3.UP, EL, &"wisp", r * 0.2, r * 1.03, 0.42, {"body": 0.16, "width": 0.55, "tile": Vector2(4.0, 0.6), "tin": 0.0, "tout": 0.6,
			"distort": 0.1, "edge": 0.2})
		RealFx.debris(feet + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.3, "ground": fy, "life": 1.0, "mesh": &"shard", "size": Vector2(0.08, 0.18)})
