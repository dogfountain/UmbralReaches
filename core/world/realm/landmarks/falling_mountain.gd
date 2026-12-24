extends RefCounted
## THE FALLING MOUNTAIN (Luke, 24 Nov: "a mountain with waterfall"): a peak at the Crowns' west end, the Sorrow born from a cleft
## ~45 m up, falling in two stages into a plunge pool, the pool feeding the river's head. A wonder: `static func build(root)`, listed
## in RealmWonders.LIST (after the older wonders). The model art/models/landmarks/falling_mountain.glb (+ _far) is authored in Blender
## (tools/blender/landmark_falling_mountain.py); the land, the water, the sound, the lights, the camp and the lore do not depend on it.
##
## THE MODEL'S FRAME (the Blender pass): origin at the plunge pool's middle ON THE WATER LINE (world y 0.6), local -Z toward the
## cliff (LandmarkSites.fall_xf(): the cliff lies 10 degrees west of north), +X to the right of someone facing it, +Y up.
##   the pool      a round bowl, 13 m radius, banks at +0.8..1.6 m, bed at -2.0 (the land's own bowl is at -1.4 and stays under it)
##   the cliff     one wall from the pool's back (z -12) to the lip: at the foot of the fall z -11.9; at the ledge (y 23) z -19.8; at the
##                 lip (y 45) z -24.6; the face STANDS 0.3-0.6 m BEHIND the water curtains (FallWater.STAGE1/STAGE2 are the centrelines);
##                 two stages: a ledge shelf at y 22.5..23 (z -19.4 .. -16.5, 12 m wide) where stage 1 lands and stage 2 starts
##   the cleft     a V notch in the top, the lip at (0, 45, -24); the shoulders either side rise to y 62, and behind the notch the PEAK
##                 stands to y 84 (30 Nov, the assets audit ART-1: the brief's 70-90 m; it was a 62 m block), a tapering stack turned off
##                 the axes with a spur either side
##   the rock      `Cliff__rock`: the hero rock (tools/blender/hero_rock_lib.py: bedding ledges, joints and swells, ~22k triangles over
##                 its own baked atlas falling_mountain_rock_n/_m.png), drawn with the rock library's mossy granite (LM.hero_rock); the
##                 shelf's lip is broken by fallen chunks either side of the lower fall
##   the ledge path  AS BUILT (tools/blender/landmark_falling_mountain.py, 29 Nov): from the pool's east bank (11, 0.8, -7) up four
##                 terraces of rock east of the water, a flight along each riser (1.7 m treads, a low kerb), to the shelf at (11, 23, -18);
##                 west BEHIND the upper fall's foot in a grotto (z -20.2 .. -22.4, LEDGE_BACK); a flight west along the upper wall to a
##                 west terrace (-18, 28.8); a stair cut north into the rock to y 33; a passage east into the cave
##   the lookout cave  floor y 33, x -16 .. -7, z -31.5 .. -22 (its mouth on the face beside the upper fall, a low sill), height 4 m
##   the hermit's camp  the pool's EAST bank around (16.6, 1.0, 14.7), 8 m of land between 1.0 and 1.4 (the west bank it was drawn for
##                 falls 7 m in 3: half the camp was in the hill, half hung over the pool), its open side to the fall
##   collision      every walkable surface: `falling_mountain-colonly` (path, ledge, cave floor and walls; the cliff face may be coarse)
##   the far mesh   falling_mountain_far.glb: the cliff, shoulders and peak as ~1,600 triangles, vertex colour only (grey rock, a pale
##                 thread down the fall), flat in the file (meshes at the root), origin the same
##   the glow parts   meshes named `moss__glow` keep their own emissive material (teal/cyan, emission <= 1.1): lichen on the wet rock,
##                 moss at the pool's rim, a few fungi on the camp's logs
## Sound: the roar (landmark_voice.gd, occluded by the mountain from behind it). Light: three small unshadowed fills (cool blue-white,
## teal) and the camp's fire; the cave's candle. The wonder holds no per-frame work.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const FallWater := preload("res://core/world/realm/landmarks/fall_water.gd")
const Inscription := preload("res://core/world/realm/lore/inscription.gd")
const ROCK_ATLAS := "res://art/models/landmarks/falling_mountain_rock"      ## the cliff's baked atlas (_n.png, _m.png)

const CAVE_SHRINE := Vector3(-13.0, 33.6, -30.3)   ## at the cave's back wall (the model: tools/blender/landmark_falling_mountain.py CAVE)
const CAVE_CHEST := Vector3(-9.2, 33.0, -30.2)
const CAVE_CANDLE := Vector3(-11.2, 34.6, -29.6)
const CAMP := Vector3(16.6, 1.0, 14.7)
const CAMP_R := 3.4                               ## the camp model's reach round its fire
const EAT_STONE := Vector3(2.2, 0.47, 1.5)         ## the top of hermit_camp.glb's eating stone (tools/blender/landmark_hermit_camp.py)
const STONE := Vector3(17.2, 1.1, 6.2)            ## on the dry bank (the pool's water stands 14 m out here)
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
	if model != null:                                 # the cliff is the library's mossy granite over its own baked atlas
		LM.hero_rock(model, ROCK_ATLAS, "mossy", {"rim_amount": 0.3})
	FallWater.build(host, xf)
	# a pale cold glow over the place for the road: the white thread is the brightest cold thing in the west
	k.beacon(xf * Vector3(0.0, 30.0, -20.0), Color(0.55, 0.86, 1.0), 0.9, 40.0, 470.0)
	if LM.has_model("falling_mountain.glb"):      # the cave is 33 m up in the model: its shrine, chest and candle stand only with it
		_cave(k, xf)
	_camp(k, xf)
	k.commit(0.0)
	print("WONDER falling_mountain: pool %s, lip %s" % [LandmarkSites.POOL_C, xf * FallWater.STAGE1[0]])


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
	var lo := WK.h(cw.x, cw.z)
	for i in 8:                                       # it is one level model: on the lowest ground under it, so no foot hangs
		lo = minf(lo, WK.h(cw.x + cos(TAU * float(i) / 8.0) * CAMP_R, cw.z + sin(TAU * float(i) / 8.0) * CAMP_R))
	cw.y = lo
	k.fire(cw, 1.0, 2.0, true, false)
	var cb := Basis(Vector3.UP, atan2(LandmarkSites.POOL_C.x - cw.x, LandmarkSites.POOL_C.y - cw.z))      # its open side (+z) to the pool
	LM.place(host, "hermit_camp", Transform3D(cb, cw), 120.0)
	# the hermit's page lies on the camp's eating stone (hermit_camp.glb: its top at local (2.2, 0.46, 1.5)), a pebble on it: a modelled
	# letter, its inscription there (30 Nov, the world audit MAP-11: the page was read 0.55 m over bare ground, on a model never built)
	var page := cw + cb * EAT_STONE
	k.prop_xf("prop_letter", Transform3D(cb * Basis(Vector3.UP, 0.4), page), false)
	_lore(host, "fm_hermit", page + Vector3.UP * 0.05)
	# the birth stone on the east bank: a standing waystone (lore_waystone.glb, 1.84 m), the words on its face (it was a glint 0.9 m over
	# the grass, nothing under it)
	var sw := xf * STONE
	sw.y = WK.h(sw.x, sw.z)
	# its front (local -z = (-sin yaw, -cos yaw)) toward the pool: yaw = atan2(-d.x, -d.z) for d the way to the pool
	var face := atan2(sw.x - LandmarkSites.POOL_C.x, sw.z - LandmarkSites.POOL_C.y)
	k.prop("lore_waystone", sw, face, 1.84, true)
	_lore(host, "fm_birth", sw + Vector3.UP * 0.9)
