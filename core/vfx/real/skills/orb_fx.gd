class_name OrbFx
extends RefCounted
## The orb at the staff head (core/skills/orb_core.gd), on the real-FX kit: a dense core with heat and light, not a glowing ball
## sprite. The orb's own shell, swirl and light stay the wanderer's; this adds what a real light does when it takes a new colour:
##   DRESS   the orb's standing look: a tongue of flame riding it, a few embers, sparks at a cast (not the staff's cloud of dots)
##   ATTUNE  the staff core changed: a 3-frame white-hot flash and a starburst in the new tint, an HDR pulse that settles, a breath
##           of heat haze round the orb, a cast light that swells and falls, a few motes shed
## Element is the core's HDR tint (RealPalette.custom, made once per change, never per frame). The idle flare is a soft disc
## (a billboard): `FLARE_IDLE` takes it down so the core reads through it rather than being a halo.

const FLARE_IDLE := 0.62                         ## the idle starburst's strength against the 22 Nov look

static var _seen := {}                           ## orb instance id -> the last core it showed (no effect on the first apply)


## The orb changed to the core whose swirl tint is `tint`. Quiet the first time (the night loading in), a breath after.
static func attune(orb: Node3D, core: String, tint: Color) -> void:
	var id := orb.get_instance_id()
	var first := not _seen.has(id)
	var changed: bool = first or String(_seen[id]) != core
	_seen[id] = core
	if first or not changed or not orb.is_inside_tree():
		return
	var at := orb.global_position
	var hot := Color(maxf(tint.r, 0.05) * 1.4, maxf(tint.g, 0.05) * 1.4, maxf(tint.b, 0.05) * 1.4)
	RealFx.flash(at, hot, 0.3, 3, 0.6)
	RealFx.card(at, hot, &"star", 0.4, 0.3, {"to": 1.1, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7})
	RealFx.core(at, hot, 0.2, 0.5, RealCurves.PULSE, 1.6, 0.25)
	RealFx.haze(at, hot, 0.22, 0.7, 0.012)
	RealFx.light(at, hot, 2.2, 3.5, 0.5, RealCurves.SWELL, {"pri": 1})
	RealFx.embers(at, hot, {"count": 0.15, "life": 1.2, "speed": Vector2(0.1, 0.5), "cone": PI, "lift": 0.35})


## The staff's own emitters (core/items/staff_piece.gd: 48 soft round dots always drifting off the orb, 32 more thrown at every
## cast) stood as a cloud of dots over every spell. The orb burns instead: a small tongue of flame in the core's colour rides it
## for the night (one held kit surface, let go when the core changes), the drift is a few fine embers and a cast throws a few
## sparks, each drawn as a streak along its flight. The emitters, and what drives them, stay the rig's.
static func dress(orb: Node3D, element: Variant, skel: Skeleton3D = null) -> void:
	RealFx.layer_stop(int(orb.get_meta(&"fx_flame", 0)))
	# (9 Dec, Luke: "why are the flames not on the orb, and floating above") Two causes. The orb that is DRAWN is the authored
	# model's, on its Prop_Orb bone; the gear's own orb node (hidden, still moved by the rig) stands 0.25 m
	# above it (measured: tools/skill_fx_bench.gd, case orb), and the flame rode that. And the flame kept the kit's 0.3 m soft
	# fade against what lies behind it with its first 6 cm eaten, so what was in front of the orb was gone. It rides the bone now,
	# starts at once, and fades only where it touches (`soft` 0.03 m): it wraps the orb and rises off it.
	var seat := orb
	var bone := skel.find_bone("Prop_Orb") if skel != null else -1
	if bone >= 0:
		seat = skel.get_node_or_null("OrbSeat") as Node3D
		if seat == null:
			var at := BoneAttachment3D.new()
			at.name = "OrbSeat"
			at.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # it is posed every drawn frame, with the bone
			skel.add_child(at)
			at.bone_idx = bone
			seat = at
	orb.set_meta(&"fx_flame", RealFx.pillar(seat.global_position, element, &"fire", 0.08, 0.012, 0.36, 1.0, {"follow": seat, "hold": true, "body": 0.3,
		"tile": Vector2(1.0, 0.6), "scroll": Vector2(0.08, -0.9), "erode": Vector2(0.1, 0.5), "taper": 0.35, "fade": Vector3(0.03, 0.6, 0.0), "tin": 0.3,
		"tout": 0.4, "distort": 0.16, "edge": 0.14, "fresnel": 0.9, "depth": 0.6, "soft": 0.03, "twist": 1.2, "energy": 0.7}))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true              # the emitter's own ramp fades it out
	m.albedo_color = element if element is Color else Color(2.0, 1.1, 4.2)
	m.albedo_texture = Vfx.dot()
	for spec: Array in [["Trail", 6, Vector2(0.012, 0.04)], ["Burst", 9, Vector2(0.014, 0.11)]]:
		var e := orb.get_node_or_null(String(spec[0])) as GPUParticles3D
		if e == null:
			e = seat.get_node_or_null(String(spec[0])) as GPUParticles3D       # moved under the seat by an earlier dress
		if e == null:
			continue
		if e.get_parent() != seat:
			e.reparent(seat, false)                       # (the rig keeps its references: it still thins the drift at a run and fires the cast)
		if e.amount != int(spec[1]):
			e.amount = int(spec[1])
		e.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		var q := QuadMesh.new()
		q.size = spec[2]
		q.material = m
		e.draw_pass_1 = q


## Forget the orbs of a torn-down night.
static func release() -> void:
	_seen.clear()
