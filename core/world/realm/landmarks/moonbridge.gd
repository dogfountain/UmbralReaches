extends RefCounted
## THE MOONBRIDGE (Luke, 24 Nov): a natural rock arch 25-35 m high on the downs' south crest, carved by wind, moonlight through it at
## night onto a ring of standing stones under it: the south's anchor, seen from the Waiting Field, the Oak and the Well (all to its
## north, so they see the span face-on, a classic arch against the sky). A wonder (`static func build(root)`, RealmWonders.LIST). The
## models are authored in Blender; without them the beam, the spot, the violet fog, the hum and the lore still stand.
##
## THE ARCH MODEL art/models/landmarks/moonbridge.glb (+ _far): origin on the ground at the arch's middle, NO rotation: the opening is a
## through-hole along local Z (world south is +Z), the span runs along X, the visitors come from -Z (north).
##   the span    legs at x = -9.5 and +9.5 (each 5 m thick in Z, 6 m wide at the ground narrowing to 4 at the springing y 14); opening 14 m wide at
##               the ground, its crown at y 26, so the aperture's centre is (0, 21, 0) and the clear height over the middle is 22 m
##               (the BEAM passes through this centre: keep a 12 x 12 m hole round it); the whole arch 10 m deep in Z (-5 .. +5), the
##               crest top at y 30.6 (the highest point at x 0), wind-cut: fluted faces, a pitted soffit, one detached boulder at the east foot
##   the stair   on the north (-Z) face of the WEST leg: a rough stair of 40 worn steps, 1.4 m wide, climbing from (-12, 0, -7) to the
##               crest at (-8, 29, -1); a waist-high lip of rock on the open side; one landing at y 15 with a ledge to rest on
##   the crest   a walk along the top from x -8 to +8, 3.5 m wide, the highest point (0, 30.6, 0) a flat block 2 x 2 m (a lectern of rock:
##               the carved tablet stands there); at the east end a hollow (5.5, 29.8, 0.6), 2 x 2 m, for the chest
##   collision   `moonbridge-colonly`: the stair, the landing, the crest walk (all walkable) and the legs (coarse); NOT the underside
## THE RING MODEL art/models/landmarks/moonbridge_ring.glb: origin at the ring's middle (the beam lands here: it is placed at local
##   (0, 0, t) of the arch, t about 13 m south, computed from the beam's slope), nine standing stones on a circle of radius 6.2 m, 3.2-4.6 m
##   tall, leaning a little, one carved (the 5th, facing the centre); a flat paved disc 7 m radius at y 0.15 (the stones' footing), a low
##   slab at the centre (1.6 x 1 m, 0.5 m high). Collision per stone and the slab.
## Beam: a crossed pair of additive silver-violet shaft cards from the aperture to the ring, a soft SpotLight3D (unshadowed, classed
## fill) down the same line, a violet fog volume on the ring, a faint hum of wind in the arch.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const Sound := preload("res://core/world/realm/landmarks/landmark_sound.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const BEAM := "res://core/world/realm/landmarks/moon_beam.gdshader"
const RockKit := preload("res://core/world/realm/rock_kit.gd")

const APERTURE := Vector3(0.0, 21.0, 0.0)
const CREST_TOP := Vector3(0.0, 31.2, 0.0)           ## the tablet on the highest block
const CHEST := Vector3(5.5, 29.39, 0.6)          ## the hollow's floor (tools/blender/landmark_moonbridge.py prints it: the crest is humped)
const MOON_DIR := Vector3(0.0, -0.85, 0.52)          ## the beam's way: down and south (the moon keeps this key: it does not follow the sky)
const SILVER := Color(0.62, 0.56, 1.0)


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	LandmarkSites.prepare("arch")
	var g := WK.h(LandmarkSites.ARCH_C.x, LandmarkSites.ARCH_C.y)
	var base := Vector3(LandmarkSites.ARCH_C.x, g, LandmarkSites.ARCH_C.y)
	var xf := Transform3D(Basis.IDENTITY, base)
	var dir := MOON_DIR.normalized()
	var drop := APERTURE.y / -dir.y                                  # along the beam from the aperture to the ground
	var ring_local := Vector3(APERTURE.x + dir.x * drop, 0.0, APERTURE.z + dir.z * drop)
	var ring := xf * ring_local
	ring.y = maxf(WK.h(ring.x, ring.z), g - 1.5) + 0.15

	var k := WK.new()
	k.setup(root, "MoonbridgeRing", 4301)
	var host := k.host
	k.poi("moonbridge_ring", "The Moonbridge", "the moon keeps the key", "moonbridge")
	host.set_meta("centre", ring)
	host.set_meta("radius", 34.0)
	host.set_meta("no_surge", true)
	var arch := LM.place(host, "moonbridge", xf, 260.0)
	if arch != null:                                  # the arch is natural rock (RockKit's granite, triplanar: the model has no UVs)
		for n in arch.find_children("*__rock*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = rock_mat()
	LM.place(host, "moonbridge_ring", Transform3D(Basis.IDENTITY, ring), 170.0)
	_beam(host, xf * APERTURE, ring, dir, drop)
	LM.fog(host, "VioletFog", ring + Vector3(0.0, 5.0, 0.0), Vector3(34.0, 14.0, 34.0), Color(0.30, 0.20, 0.52), Color(0.05, 0.025, 0.10), 0.04)
	LM.voice(host, "ArchWind", xf * APERTURE, Sound.hum(), -13.0, 12.0, 120.0)
	# the rite stone at the ring's heart, the crest's tablet and its find
	var rite := Inscription.make("mb_ring")
	rite.position = ring + Vector3(0.0, 1.0, 0.0)
	host.add_child(rite)
	if LM.has_model("moonbridge.glb"):            # the crest's tablet and find stand on the arch: none until it is authored
		var tab := Inscription.make("mb_crest")
		tab.position = xf * CREST_TOP
		host.add_child(tab)
		k.chest("moonbridge_crest_chest", "iron", xf * CHEST, PI, {"grave_ash": 20, "grave_iron": 3, "relic_fragment": 1})
	k.commit(0.0)
	print("WONDER moonbridge: arch %s, ring %s, beam %.1f m" % [base, ring, drop])


## RockKit's granite lifted 2x: at 1.3x the arch read as a black cut-out on the moonlit downs (stills 29 Nov: its faces 3-8 of 255
## against the land's 14-44; the Sky Chain's crag needed the same, sky_chain.gd _lifted).
static func rock_mat() -> Material:
	var m := (RockKit.material("granite") as ShaderMaterial).duplicate() as ShaderMaterial
	for p: String in ["tint", "tint_alt"]:
		var c: Color = m.get_shader_parameter(p)
		m.set_shader_parameter(p, Color(c.r * 2.0, c.g * 1.98, c.b * 1.92))
	return m


## The shaft: two crossed cards along the beam from above the arch to the ring, the lit ground where it lands, a soft spot.
func _beam(host: Node3D, aperture: Vector3, ring: Vector3, dir: Vector3, drop: float) -> void:
	var up := -dir
	var length := drop + 16.0
	var qm := QuadMesh.new()
	qm.size = Vector2(6.5, length)
	qm.center_offset = Vector3(0.0, length * 0.5, 0.0)
	var mat := LM.shader_mat(BEAM, {"mode": 0, "tint": SILVER, "strength": 1.0})
	for i in 2:
		var yaw := float(i) * PI * 0.5
		var side := Vector3(cos(yaw), 0.0, sin(yaw)).cross(up).normalized()
		var fwd := side.cross(up).normalized()
		var mi := MeshInstance3D.new()
		mi.name = "Shaft%d" % i
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_to_group(Groups.CULL_SKIP)
		mi.visibility_range_end = 300.0
		mi.visibility_range_end_margin = 30.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		host.add_child(mi)
		mi.global_transform = Transform3D(Basis(side, up, fwd), ring + Vector3(0.0, 0.1, 0.0))
	# where it lands: a pale disc on the stones
	var pm := PlaneMesh.new()
	pm.size = Vector2(15.0, 15.0)
	LM.card(host, "Landing", pm, LM.shader_mat(BEAM, {"mode": 1, "tint": SILVER, "strength": 1.0}), ring + Vector3(0.0, 0.32, 0.0), 220.0)
	# the soft spot: unshadowed, down the same line, classed fill so LightPolicy fades and dims it
	var sl := SpotLight3D.new()
	sl.name = "BeamSpot"
	sl.light_color = Color(0.66, 0.6, 1.0)
	sl.light_energy = 2.6
	sl.spot_range = drop + 12.0
	sl.spot_angle = 15.0
	sl.spot_attenuation = 1.4
	sl.light_specular = 0.2
	sl.light_volumetric_fog_energy = 0.35
	sl.shadow_enabled = false
	sl.distance_fade_enabled = true
	sl.distance_fade_begin = 140.0
	sl.distance_fade_length = 30.0
	sl.set_meta(&"light_class", &"fill")
	sl.set_meta(&"base", {"e": 2.6, "r": drop + 12.0, "a": 1.4})
	host.add_child(sl)
	sl.global_position = aperture - dir * 2.0
	sl.look_at(sl.global_position + dir, Vector3.RIGHT)
