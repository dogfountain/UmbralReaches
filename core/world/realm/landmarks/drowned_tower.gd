extends RefCounted
## THE DROWNED TOWER (Luke, 24 Nov): a leaning stone tower on a rocky island in Stillwater's lake, its top room lit by one window at
## night (a lamp no one should be tending: a rich amber over sapphire-black water), seen from the Spire, Saltmarket and the east
## road. A wonder (`static func build(root)`, RealmWonders.LIST). The models are authored in Blender; without them the land, the
## light, the window's reflection, the wisps, the lap of the water and the lore still stand.
##
## THE TOWER MODEL art/models/landmarks/drowned_tower.glb (+ _far): origin at the island's middle on its flat top (world y 2.4,
## the lake at -0.9), no rotation: local +Z is world south, the shore the causeway comes from, and the door's side.
##   the island  a rock crown 9 m radius, flat on top within 7 m, sides plunging under the water (the land's own shape is under it)
##   the tower   round, 4.2 m outer radius at the base narrowing to 3.4 at the parapet, 26 m high, LEANING 4 degrees toward +X
##               (top 1.8 m east of the base); drowned masonry: weed-stained, collapsed courses on the lake side, one broken
##               balcony at y 14; a cracked conical roof left on the top room, a hole in the roof's west side
##   the door    at (0, 0.2, 4.0) facing +Z, 1.6 x 2.4 m, no door leaf (it floats in the lake, 2 m out)
##   the stair   spiral round a 1.2 m newel inside, inner radius 2.6 m, rising anticlockwise from the door to the lit room (its
##               tread count and riser: tools/blender/landmark_drowned_tower.py); landings at y 5.2, 10.4 (the page's recess: STAIR_PAGE,
##               model space after the lean) and 15.6; the stair is 1.3 m wide with no rail
##   the lit room  floor y 20.8, radius 3 m, ceiling 5 m; a table at (1.2, 20.8, -1.0) with a chair turned to the window, a chest
##               alcove at (-1.9, 20.8, -1.4), a lamp bracket at (0, 22.4, 0); a hearth cold
##   the window  ONE: centre WINDOW (3.66, 21.4, 2.16 after the lean; the SE face, so the Spire to the east and Saltmarket to the south
##               both see it), 1.1 m wide
##               x 1.8 m high, outward normal (0.707, 0, 0.707); the glass part is named `window__glow` (amber emissive, <= 1.1)
##   collision   `drowned_tower-colonly`: the island top, the floor, every stair tread and landing, the room floor, the walls (coarse)
##   the far mesh  drowned_tower_far.glb: tower and island as ~400 triangles, vertex colour, flat in the file, same origin
## THE CAUSEWAY MODEL drowned_causeway.glb: origin where the island's rock meets the water on the south (ISLE.y + SHORE_R: z 11.5),
##   on the lake's line (y -0.9), local +Z toward CAUSEWAY_FROM on the lake's south shore, about 33 m away: thirty-odd stepping
##   stones 1.6-2.4 m across with 0.9-1.3 m gaps (a jump, never a swim), tops at +0.35 m over the lake (y -0.55), set on pillars
##   reaching 7.2 m down; four stones fallen away leave 2 m gaps (the long jumps); a mooring post and a half-sunk punt at the island
##   end. Collision per stone (`-colonly`), tops walkable.
## Sound: the lap of water on stone. Light: the window's spill (a light classed hero_fill: LightPolicy fades and dims it), the lamp
## inside, and the far card (LightSignatures reads the poi host's `centre`).

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const Sound := preload("res://core/world/realm/landmarks/landmark_sound.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const STREAK := "res://core/world/realm/landmarks/window_streak.gdshader"

# (29 Nov: the model is built, tools/blender/landmark_drowned_tower.py; these are its TOWER_POINTS after the 4-degree lean east:
# the window's centre, the lamp under the ceiling, the chest by the wall, the table's top, the second landing, in model space)
const WINDOW := Vector3(3.66, 21.4, 2.16)
const WINDOW_N := Vector3(0.7071, 0.0, 0.7071)
const LAMP := Vector3(1.56, 22.35, 0.0)
const CHEST := Vector3(-0.03, 20.85, 1.34)
const TABLE_PAGE := Vector3(2.71, 21.48, -1.0)
const STAIR_PAGE := Vector3(2.94, 10.72, 0.72)
const AMBER := Color(1.0, 0.6, 0.2)
const SHORE_R := 13.5                  ## where the island's rock meets the water on the south: the steps down it end here, the causeway begins


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	LandmarkSites.prepare("tower")
	var base := Vector3(LandmarkSites.ISLE.x, LandmarkSites.ISLE_TOP, LandmarkSites.ISLE.y)
	var xf := Transform3D(Basis.IDENTITY, base)
	var k := WK.new()
	k.setup(root, "DrownedLamp", 4201)
	var host := k.host
	# the id's words decide the far card's kind (LightSignatures): "lodge" is a window, steady amber, not a fire
	k.poi("drowned_lamp_lodge", "The Drowned Tower", "someone still trims the lamp", "drowned_tower")
	host.set_meta("centre", xf * WINDOW - Vector3(0.0, 2.2, 0.0))
	host.set_meta("radius", 30.0)
	host.set_meta("no_surge", true)
	var model := LM.place(host, "drowned_tower", xf, 240.0)
	# (15 Dec, the visual audit of 14 Dec, item 21: the island's rock wore the masonry "stone" set on box UVs with a painted colour a
	# face, a square of moss at every seam.) It is living rock: the rock kit's triplanar stone, mossed, as every outcrop round the
	# lake wears. Its painted colours go (the kit reads a mesh's colours as cavity, moss and strata: it came out black).
	var isle := model.find_child("DrownedIsle__stone*", true, false) as MeshInstance3D if model != null else null
	if isle != null and isle.mesh != null:
		var arr := isle.mesh.surface_get_arrays(0)
		arr[Mesh.ARRAY_COLOR] = null
		var bare := ArrayMesh.new()
		bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		isle.mesh = bare
		isle.material_override = LM.RockKit.material("mossy")
	_causeway(host)
	_light(host, xf)
	if LM.has_model("drowned_tower.glb"):         # the stair page, the table and the chest stand in the tower: none until it is authored
		_inside(k, xf)
	_water(host, xf)
	k.commit(0.0)
	print("WONDER drowned_tower: island %s, window %s" % [LandmarkSites.ISLE, xf * WINDOW])


## The stepping stones from the island's south shore to the lake's.
func _causeway(host: Node3D) -> void:
	var a := Vector3(LandmarkSites.ISLE.x, RealmLayout.LAKE_Y, LandmarkSites.ISLE.y + SHORE_R)
	var b := Vector2(LandmarkSites.CAUSEWAY_FROM.x, LandmarkSites.CAUSEWAY_FROM.y)
	var d := b - Vector2(a.x, a.z)
	var cw := LM.place(host, "drowned_causeway", Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), a), 170.0)
	var stones := cw.find_child("Causeway__stone", true, false) as MeshInstance3D if cw != null else null
	if stones == null or stones.mesh == null:
		return
	# (24 Dec, the clipping pass: the model's own solid is a box a quarter metre under each stone's crown and half its width, so he sank
	# to the ankles in the stones, fell through their rims into the lake, and what lay on the first one lay inside it)
	var body := StaticBody3D.new()
	body.name = "CausewayStones"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = stones.mesh.create_trimesh_shape()
	body.add_child(cs)
	host.add_child(body)
	body.global_transform = stones.global_transform


## The window's spill on the stones and the water, and the lamp inside.
func _light(host: Node3D, xf: Transform3D) -> void:
	var win := xf * WINDOW
	var n := xf.basis * WINDOW_N
	LM.light(host, "WindowSpill", win + n * 1.6, AMBER, 3.0, 18.0, &"hero_fill", 150.0, 30.0, 0.2)
	LM.light(host, "RoomLamp", xf * LAMP, Color(1.0, 0.66, 0.3), 1.6, 8.0, &"lamp", 70.0, 20.0)
	# the window on the water: a long amber streak laid on the lake, running away from the tower along the window's normal
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.5, 30.0)
	var mat := LM.shader_mat(STREAK, {"amber": AMBER, "strength": 0.6})
	var mid := Vector3(win.x, RealmLayout.LAKE_Y + 0.08, win.z) + n * 17.0
	var mi := LM.card(host, "WindowOnWater", pm, mat, mid, 260.0)
	mi.rotation.y = atan2(n.x, n.z)
	# a painted stand-in for the window's reflection: it lies along the window's facing wherever the eye is. Where the water
	# mirrors the scene itself (Medium and High: realm_water_ssr.gdshader, 29 Nov) the window is in the water for real, and
	# the card is a second reflection pointing the wrong way: drawn on Low only.
	mi.visible = LightingQuality.water_q() == 0
	# (30 Nov, the assets audit: a lambda on Settings.changed kept this builder alive and one more connection on the autoload per
	# Realm build; a node on the card owns the connection now, so it goes with the card)
	var f := StreakFollow.new()
	f.name = "LowOnly"
	mi.add_child(f)
	# the plane's V runs along local +Z (away from the tower) and its centre is 17 m out, so V=0 is 2 m in front of the tower's foot


## Shows its parent (the painted streak) only on Low water, following the setting; connected on the node, so it dies with the card.
class StreakFollow extends Node:
	func _ready() -> void:
		Settings.changed.connect(_follow)

	func _follow() -> void:
		(get_parent() as Node3D).visible = LightingQuality.water_q() == 0


func _inside(k: WK, xf: Transform3D) -> void:
	var host := k.host
	var s := Inscription.make("dt_stair")
	s.position = xf * STAIR_PAGE
	host.add_child(s)
	var l := Inscription.make("dt_lamp")
	l.position = xf * TABLE_PAGE
	host.add_child(l)
	# the find in the lit room (the stair is the climb): an iron chest
	k.chest("drowned_tower_chest", "iron", xf * CHEST, 0.0, {"grave_ash": 22, "grave_iron": 3, "relic_fragment": 1})
	# the causeway's first stone says how to cross it
	var first := Vector3(LandmarkSites.ISLE.x - 0.4, RealmLayout.LAKE_Y + 0.9, LandmarkSites.ISLE.y + SHORE_R + 1.0)
	var c := Inscription.make("dt_causeway")
	c.position = first
	host.add_child(c)


## What lies on the water: the lap of it, and cold wisps wandering the rock.
func _water(host: Node3D, xf: Transform3D) -> void:
	LM.voice(host, "Lap", xf * Vector3(0.0, 1.0, 5.0), Sound.lap(), -12.0, 7.0, 75.0)
	var e := Vfx.emitter(Color(0.45, 1.0, 0.8, 0.7), {"count": 9, "life": 6.0, "speed": Vector2(0.04, 0.22), "size": 0.16, "gravity": 0.0, "radius": 7.0, "turbulence": true, "explosive": 0.0})
	if e != null:
		e.name = "Wisps"
		host.add_child(e)
		e.global_position = xf * Vector3(0.0, 2.2, 0.0)
		e.visibility_range_end = 90.0
		e.emitting = true
