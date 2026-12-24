extends RefCounted
## THE WORLD'S MATERIALS, WARMED (behind the loading cover; NightWarm.show calls `show`). The loading screen's tour draws what the Realm placed near its
## stops; materials the world makes later or only in a few places were first built and compiled mid-play. Drawn here once, each on the instanced or plain
## path it is used on:
##   every OssKit material (world/areas/ossuary/oss_kit.gd mat(): the masonry, caves and cave moss, crystal, bone, wax, lit glass "glow", and the candle flame and halo
##   shaders on a MultiMesh as the landmark kits draw them): the deep halls, caves, the Titan Gates, the Wardens' cresset and the Sleeper are built of these;
##   every rock-library family and style (RockKit.warm_set: the Blender rocks' baked atlases, moss, lichen, ember; rock_baked.gdshader) on its own mesh,
##   plain and on a MultiMesh with colours (the scatter's path), the henge's fade twin, and the old triplanar stone (RockKit.material) the rift's rocks wear;
##   the wonder kits' water plane (WonderKit._water_mat) and the shorelines' wet band (the same flags, drawn alike);
##   every tree-bark and foliage material (TreeGen.BARK, the cap, and each art/materials/realm_foliage*.tres) on a MultiMesh quad.
## Nothing here edits a builder: the lists are the builders' own constants where they have them (RockKit.STYLES, TreeGen.BARK) and a list checked against the
## source by zz/night_life_test.tscn where they do not (`OSS_KEYS` against oss_kit.gd's match). Files in the wonders' newest builder folder that make a material
## must be in `COVERED`. Static; load by path.

const OssKit := preload("res://world/areas/ossuary/oss_kit.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const FloraAssets := preload("res://core/world/realm/flora/flora_assets.gd")
const WonderKit := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Sleeper := preload("res://core/world/realm/wonders/r39/the_sleeper.gd")

const OSS_KEYS := ["hub", "stone", "plaster", "brick", "ruin", "floor", "dark", "iron", "wood", "slate", "stone_big", "ruin_big", "brick_big", "wood_big", "bark", "chalk",
	"cave", "cave_moss", "crystal", "bone", "bone_cm", "wax", "halo", "glow", "coals", "lava", "flame"]

## the wonders builders' files that make a material of their own -> how it is warmed
const COVERED := {
	"wonder_kit.gd": "the water plane (WonderKit._water_mat) on a plane (show)",
	"shorelines.gd": "the wet band: the same flags as its StandardMaterial3D, on a quad (show)",
	"the_sleeper.gd": "the sculpt's stone-and-lava body and its all-molten twin (TheSleeper._mat: sleeper_body.gdshader), on a box each (show)",
	"ground_marks.gd": "the puddles beside the ways (ground_puddle.gdshader, W29) and the cart ruts (ground_rut.gdshader), on a quad each (show)",
}


static func show(host: Node3D, out: Array[Node], c: Vector3, right: Vector3, fwd: Vector3) -> void:
	var base := c + fwd * 4.0
	var n := 0
	# the kit materials: a box each, in rows of ten; flame and halo on a MultiMesh of quads (how the kits draw them)
	for key: String in OSS_KEYS:
		var at := base + right * (float(n % 10) - 5.0) * 0.6 + fwd * float(n / 10) * 0.6 + Vector3.UP * 0.4
		n += 1
		var m := OssKit.mat(key)
		if key == "flame" or key == "halo":
			_multi(host, out, m, at)
		else:
			_mesh(host, out, BoxMesh.new(), m, at)
	# the rock library: each family and style on its own mesh (plain, then instanced with colours), the fade twin; the old
	# triplanar stone on a box for the rift's own meshes
	var ri := 0
	for rm: Mesh in RockKit.warm_set():
		var at := base + right * (float(ri % 8) * 1.0 - 4.0) + fwd * (2.4 + float(ri / 8) * 1.2) + Vector3.UP * 0.3
		_mesh(host, out, rm, null, at)
		_multi_mesh(host, out, rm, at + fwd * 0.6)
		ri += 1
	var big: Mesh = RockKit.slab(1, Vector3(1.6, 7.4, 1.3), "granite", 0.08)
	_mesh(host, out, big, RockKit.fade_material("granite", big), base - right * 4.0 + fwd * 2.4)
	_mesh(host, out, BoxMesh.new(), RockKit.fade_material("granite"), base - right * 5.0 + fwd * 2.4)
	for style: String in ["granite", "mossy", "basalt", "ash"]:
		_mesh(host, out, BoxMesh.new(), RockKit.material(style), base - right * (6.0 + float(ri % 4) * 0.6) + fwd * 2.4)
		ri += 1
	# the water plane and the shore's wet band
	var plane := QuadMesh.new()
	plane.size = Vector2(1.5, 1.5)
	plane.orientation = PlaneMesh.FACE_Y
	_mesh(host, out, plane, WonderKit._water_mat(), base + right * 4.5 + Vector3.UP * 0.05)
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.03, 0.04, 0.045, 0.55)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.25
	wet.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(host, out, plane, wet, base + right * 6.5 + Vector3.UP * 0.05)
	var pud := ShaderMaterial.new()                     # the puddles beside the ways (ground_marks.gd, W29: their rings)
	pud.shader = preload("res://core/world/realm/wonders/r39/ground_puddle.gdshader")
	_mesh(host, out, plane, pud, base + right * 7.2 + Vector3.UP * 0.05)
	var rut := ShaderMaterial.new()                     # and the cart ruts (ground_marks.gd, 24 Dec)
	rut.shader = preload("res://core/world/realm/wonders/r39/ground_rut.gdshader")
	_mesh(host, out, plane, rut, base + right * 7.2 + fwd * 1.6 + Vector3.UP * 0.05)
	var lv := preload("res://core/weather/leaf_fall.gd").warm_node(base - right * 1.5)      # the leaves that come down (leaf_fall.gd)
	host.add_child(lv)
	out.append(lv)
	# the Sleeper's body (hewn stone, its seams of lava) and the furnace's all-molten parts
	_mesh(host, out, BoxMesh.new(), Sleeper._mat(false), base + right * 8.0 + Vector3.UP * 0.4)
	_mesh(host, out, BoxMesh.new(), Sleeper._mat(true), base + right * 8.8 + Vector3.UP * 0.4)
	# the bark and foliage materials, each on a one-instance MultiMesh of a quad (the cards' instanced path)
	var paths: Array[String] = []
	for k: String in TreeGen.BARK:
		paths.append(String(TreeGen.BARK[k]))
	paths.append(TreeGen.CAP_MAT)
	for f: String in DirAccess.get_files_at("res://art/materials/"):
		if f.begins_with("realm_foliage") and f.ends_with(".tres"):
			var p := "res://art/materials/" + f
			if not paths.has(p):
				paths.append(p)
	var fi := 0
	for p: String in paths:
		var res := load(p) as Material
		if res != null:
			_multi(host, out, res, base - right * (3.0 + float(fi) * 0.5) + Vector3.UP * 1.0)
		fi += 1
	# the Blender flora's materials (FloraAssets: bark of each kind, leaf cards, ground cover, impostors), each on a real flora mesh: their
	# vertex format (UV2, CUSTOM0, colour) is part of the pipeline, a quad would warm another one
	var gi := 0
	for pair: Array in FloraAssets.warm_pairs():
		_multi(host, out, pair[1], base - right * (3.0 + float(fi + gi) * 0.5) + fwd * 1.5 + Vector3.UP * 0.2, pair[0])
		(out[out.size() - 1] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON    # LOD0 casts: its shadow pipeline too
		gi += 1


static func _mesh(host: Node3D, out: Array[Node], mesh: Mesh, mat: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = at
	out.append(mi)


## A mesh on a one-instance MultiMesh with colours (the flora's scatter stones and the lore kit's rocks draw that way).
static func _multi_mesh(host: Node3D, out: Array[Node], mesh: Mesh, at: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, at))
	mm.set_instance_color(0, Color.WHITE)
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = Vector3.ZERO
	out.append(mi)


static func _multi(host: Node3D, out: Array[Node], mat: Material, at: Vector3, mesh: Mesh = null) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = mesh != null                 # (the flora's MultiMeshes carry the instance colour: the same pipeline)
	mm.mesh = mesh if mesh != null else quad
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, at))
	if mesh != null:
		mm.set_instance_color(0, Color.WHITE)
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # never moves (umbral-donts: Static MultiMeshes)
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
	host.add_child(mi)
	mi.global_position = Vector3.ZERO
	out.append(mi)
