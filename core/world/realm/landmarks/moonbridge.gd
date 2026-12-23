extends RefCounted
## THE MOONBRIDGE (Luke, 24 Nov): a natural rock arch 25-35 m high on the downs' south crest, carved by wind, moonlight through it at
## night onto a ring of standing stones under it: the south's anchor, seen from the Waiting Field, the Oak and the Well (all to its
## north, so they see the span face-on, a classic arch against the sky). A wonder (`static func build(root)`, RealmWonders.LIST). The
## models are authored in Blender (tools/blender/landmark_moonbridge.py); without them the beam, the spot, the violet fog, the hum and
## the ring's lore still stand.
##
## THE ARCH MODEL art/models/landmarks/moonbridge.glb (+ _far; tools/blender/landmark_moonbridge.py, as built 29-30 Nov): origin on the
## ground at the arch's middle, NO rotation: the opening is a through-hole along local Z (world south is +Z), the span runs along X, the
## visitors come from -Z (north).
##   the span    a flattened band over the opening on a broad WEST PIER (x -21 .. -7.2, z -6 .. 6, a flat top at 29 m under a crag) and a
##               slender east leg at x 12; the opening's crown at y 24.6, the beam's way cut through the band along MOON_DIR round the
##               aperture APERTURE (0, 21, 0); one detached boulder at the east foot
##   the rock    `Arch__rock`: the hero rock (tools/blender/hero_rock_lib.py: bedding ledges, joints and swells, ~18k triangles over its
##               own baked atlas moonbridge_rock_n/_m.png), drawn with the rock library's granite (LM.hero_rock)
##   the stair   five flights of 20 risers of 0.29 m round the west pier on ledges of rock (its south face east, the opening's side north,
##               the north face west, the west face south, the south face east again to the pier's top at 29 m), a corner landing
##               between each, then onto the crest
##   the crest   a walk along the top from x -8.6 to +8.6, 3.5 m wide and humped (30 m at the middle, 29 at its ends); the highest point
##               a flat block 2 x 2 m (the tablet stands there: CREST_TOP); at the east end a hollow for the chest (CHEST: its floor 29.39)
##   the foot    the first landing (STAIR_FOOT) is level with the arch's middle; the downs fall 2 m to it, so a kit flight (_foot) comes
##               down from its north edge to the turf, on a pier of the same stone
##   collision   `moonbridge-colonly`: the stair, the landings, the crest walk (all walkable); `Arch-colonly`: the rock (coarse)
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

const APERTURE := Vector3(0.0, 21.0, 0.0)
const CREST_TOP := Vector3(0.0, 31.2, 0.0)           ## the tablet on the highest block
const CHEST := Vector3(5.5, 29.39, 0.6)          ## the hollow's floor (tools/blender/landmark_moonbridge.py prints it: the crest is humped)
const STAIR_FOOT := Rect2(-22.4, -7.7, 2.5, 2.0)      ## the stair's first landing (x, z), its top at y 0.12
const MOON_DIR := Vector3(0.0, -0.85, 0.52)          ## the beam's way: down and south (the moon keeps this key: it does not follow the sky)
const SILVER := Color(0.62, 0.56, 1.0)
const ROCK_ATLAS := "res://art/models/landmarks/moonbridge_rock"      ## the arch's baked atlas (_n.png, _m.png)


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
	# (1 Dec, the tour: the ring's flat paved disc, 7 m round, stood on the crest's slope, its downhill slabs hung over the grass with
	# the sky under them) the ground under the disc is levelled to its foot (the stamp cuts and fills a terrace, easing out round it)
	# (its flags lie tilted, their tops 0 to 0.15 over the model's zero: a pad at 0.03 stood through half of them. The stamp cuts 5 cm
	# under the terrace, so the grass ends 12 cm under the zero, in the flags' own thickness)
	WorldLanes.register_terrace("moonbridge_ring_pad", Vector2(ring.x, ring.z), 7.6, ring.y - 0.07)

	var k := WK.new()
	k.setup(root, "MoonbridgeRing", 4301)
	var host := k.host
	k.poi("moonbridge_ring", "The Moonbridge", "the moon keeps the key", "moonbridge")
	host.set_meta("centre", ring)
	host.set_meta("radius", 34.0)
	host.set_meta("no_surge", true)
	var arch := LM.place(host, "moonbridge", xf, 260.0)
	if arch != null:                                  # the arch is the library's granite over its own baked atlas (LM.hero_rock)
		LM.hero_rock(arch, ROCK_ATLAS, "granite", {"rim_amount": 0.3})
		# lit, not lifted (30 Nov, the assets audit ART-1: its granite was drawn at 2x albedo, a pastel stone of its own): a cool, wide,
		# unshadowed fill on the visitors' (north) face, classed hero_fill so LightPolicy fades and dims it
		LM.light(host, "ArchFill", xf * Vector3(-4.0, 16.0, -24.0), Color(0.6, 0.66, 0.9), 1.3, 44.0, &"hero_fill", 200.0, 50.0)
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
		_foot(k, xf)
	k.commit(0.0)
	print("WONDER moonbridge: arch %s, ring %s, beam %.1f m" % [base, ring, drop])


## The stair's way up from the turf: a pier under the first landing (the rock under it stops short of its outer half) and a straight
## flight down from its north edge, the visitors' side.
func _foot(k: WK, xf: Transform3D) -> void:
	var top := xf.origin.y + 0.12
	var c := STAIR_FOOT.get_center()
	var x := xf.origin.x + c.x
	var edge := xf.origin.z + STAIR_FOOT.position.y
	var lo := WK.h(x, edge - 4.4)
	for q: Vector2 in [Vector2(-1.3, 0.0), Vector2(1.3, 0.0), Vector2(-1.3, -2.0), Vector2(-1.3, -4.4)]:
		lo = minf(lo, WK.h(x + q.x, edge + q.y))
	k.kit.box(WK.HEWN, Vector3(x, (lo - 0.6 + top - 0.3) * 0.5, xf.origin.z + c.y), Vector3(STAIR_FOOT.size.x - 0.1, top - 0.3 - lo + 0.6, STAIR_FOOT.size.y - 0.1))
	var foot := Vector3(x, WK.h(x, edge - 4.4), edge - 4.4)
	k.kit.stairs(WK.HEWN, foot, Vector3(x, top, edge), STAIR_FOOT.size.x - 0.2, ceili((top - foot.y) / WK.RISER), lo - 0.6)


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
		# the beam is the arch's far signal (the header): it reaches as far as the arch is drawn (30 Nov, the assets audit: it range-culled
		# at 300 m, so past it only the beacon was left)
		mi.visibility_range_end = 900.0
		mi.visibility_range_end_margin = 60.0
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
