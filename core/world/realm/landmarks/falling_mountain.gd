extends RefCounted
## THE FALLING MOUNTAIN (Luke, 24 Nov: "a mountain with waterfall"): a peak at the Crowns' west end, the Sorrow born from a cleft
## ~45 m up, falling in two stages into a plunge pool, the pool feeding the river's head. A wonder: `static func build(root)`, listed
## in RealmWonders.LIST (after the older wonders). The model art/models/landmarks/falling_mountain.glb (+ _far) is authored in Blender;
## without it the land, the water, the sound, the lights, the camp and the lore still stand and the model is skipped.
##
## THE MODEL'S FRAME (the Blender pass): origin at the plunge pool's middle ON THE WATER LINE (world y 0.6), local -Z toward the
## cliff (LandmarkSites.fall_xf(): the cliff lies 10 degrees west of north), +X to the right of someone facing it, +Y up.
##   the pool      a round bowl, 13 m radius, banks at +0.8..1.6 m, bed at -2.0 (the land's own bowl is at -1.4 and stays under it)
##   the cliff     one wall from the pool's back (z -12) to the lip: at the foot of the fall z -11.9; at the ledge (y 23) z -19.8; at the
##                 lip (y 45) z -24.6; the face STANDS 0.3-0.6 m BEHIND the water curtains (FallWater.STAGE1/STAGE2 are the centrelines);
##                 two stages: a ledge shelf at y 22.5..23 (z -19.4 .. -16.5, 12 m wide) where stage 1 lands and stage 2 starts
##   the cleft     a V notch in the top, the lip at (0, 45, -24); the cliff above it rises to y 62 (the summit's shoulder)
##   the ledge path  AS BUILT (tools/blender/landmark_falling_mountain.py, 29 Nov): from the pool's east bank (11, 0.8, -7) up four
##                 terraces of rock east of the water, a flight along each riser (1.7 m treads, a low kerb), to the shelf at (11, 23, -18);
##                 west BEHIND the upper fall's foot in a grotto (z -20.2 .. -22.4, LEDGE_BACK); a flight west along the upper wall to a
##                 west terrace (-18, 28.8); a stair cut north into the rock to y 33; a passage east into the cave
##   the lookout cave  floor y 33, x -16 .. -7, z -31.5 .. -22 (its mouth on the face beside the upper fall, a low sill), height 4 m
##   the hermit's camp  the pool's WEST bank around (-16.5, 1.0, 4): a flat of 6 x 6 m, a stone ring for the fire (centre (-16.5, 1, 4))
##   collision      every walkable surface: `falling_mountain-colonly` (path, ledge, cave floor and walls; the cliff face may be coarse)
##   the far mesh   falling_mountain_far.glb: the cliff, shoulder and summit as ~900 triangles, vertex colour only (grey-violet rock, a
##                 white thread down the fall), flat in the file (meshes at the root), origin the same
##   the glow parts   meshes named `moss__glow` keep their own emissive material (teal/cyan, emission <= 1.1): lichen on the wet rock,
##                 moss at the pool's rim, a few fungi on the camp's logs
## Sound: the roar (landmark_voice.gd, occluded by the mountain from behind it). Light: three small unshadowed fills (cool blue-white,
## teal) and the camp's fire; the cave's candle. The wonder holds no per-frame work.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const FallWater := preload("res://core/world/realm/landmarks/fall_water.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")

const CAVE_SHRINE := Vector3(-13.0, 33.6, -30.3)   ## at the cave's back wall (the model: tools/blender/landmark_falling_mountain.py CAVE)
const CAVE_CHEST := Vector3(-9.2, 33.0, -30.2)
const CAVE_CANDLE := Vector3(-11.2, 34.6, -29.6)
const CAMP := Vector3(-16.5, 1.0, 4.0)
const STONE := Vector3(11.5, 1.4, 8.0)
const LEDGE_BACK := Vector3(0.0, 23.4, -20.6)     ## on the path behind the curtain (the path's secret, a find of its own)


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	LandmarkSites.prepare("fall")
	var xf := LandmarkSites.fall_xf()
	var k := WK.new()
	k.setup(root, "FallingMountain", 4101)
	var host := k.host
	k.poi("falling_mountain_fall", "The Falling Mountain", "the Sorrow is born here", "fallmtn")
	host.set_meta("centre", xf * Vector3(0.0, 14.0, -14.0) - Vector3(0.0, 2.2, 0.0))      # the far card sits on the fall (LightSignatures adds 2.2 m)
	host.set_meta("radius", 36.0)
	host.set_meta("no_surge", true)
	var model := LM.place(host, "falling_mountain", xf, 230.0)
	if model != null:                                 # the cliff is wet granite under moss (RockKit, triplanar: the model has no UVs)
		var rock := rock_mat()
		for n in model.find_children("*__rock*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = rock
	FallWater.build(host, xf)
	# a pale cold glow over the place for the road: the white thread is the brightest cold thing in the west
	k.beacon(xf * Vector3(0.0, 30.0, -20.0), Color(0.55, 0.86, 1.0), 0.9, 40.0, 470.0)
	if LM.has_model("falling_mountain.glb"):      # the cave is 33 m up in the model: no shrine, chest or candle until it is authored
		_cave(k, xf)
	_camp(k, xf)
	k.commit(0.0)
	print("WONDER falling_mountain: pool %s, lip %s" % [LandmarkSites.POOL_C, xf * FallWater.STAGE1[0]])


## RockKit's mossy granite, a shade lifted (the pool's teal fill and the moon are all that light it).
static func rock_mat() -> Material:
	var m := (RockKit.material("mossy") as ShaderMaterial).duplicate() as ShaderMaterial
	for p: String in ["tint", "tint_alt"]:
		var c: Color = m.get_shader_parameter(p)
		m.set_shader_parameter(p, Color(c.r * 1.25, c.g * 1.25, c.b * 1.22))
	return m


static func _lore(host: Node3D, id: String, at: Vector3) -> void:
	var s := Inscription.make(id)
	s.position = at
	host.add_child(s)


func _cave(k: WK, xf: Transform3D) -> void:
	var host := k.host
	# the lookout cave 33 m up behind the water: a shrine and a chest (a find: the climb is the reason to go)
	_lore(host, "fm_shrine", xf * CAVE_SHRINE)
	k.chest("fall_cave_chest", "iron", xf * CAVE_CHEST, atan2(-xf.basis.z.x, -xf.basis.z.z), {"grave_ash": 18, "grave_iron": 3, "relic_fragment": 1})
	k.lamp(xf * CAVE_CANDLE, Color(1.0, 0.62, 0.28), 1.3, 8.0)
	# behind the curtain, on the ledge path: a small cold glint that marks the way for the climb
	var back := xf * LEDGE_BACK
	LM.light(host, "LedgeGlint", back + Vector3(0.0, 1.0, 0.6), Color(0.45, 0.8, 1.0), 0.8, 5.0, &"fill", 45.0, 12.0)


func _camp(k: WK, xf: Transform3D) -> void:
	var host := k.host
	var cw := xf * CAMP
	cw.y = maxf(WK.h(cw.x, cw.z), LandmarkSites.POOL_Y + 0.4)
	k.fire(cw, 1.0, 2.0, true, false)
	LM.place(host, "hermit_camp", Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y + 0.6), cw), 120.0)
	_lore(host, "fm_hermit", cw + Vector3(1.3, 0.55, 0.8))
	var sw := xf * STONE
	sw.y = maxf(WK.h(sw.x, sw.z) + 0.9, LandmarkSites.POOL_Y + 1.2)
	_lore(host, "fm_birth", sw)
