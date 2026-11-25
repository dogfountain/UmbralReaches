extends RefCounted
## THE STREAMED WORLD'S SHADERS, WARMED (behind the loading cover; NightWarm.show calls `show` beside WorldWarm). The pipeline sweep
## (pipeline_warm.gd) draws every mesh the Realm PLACED; what systems create later in play (a storm's bolt and sky flash, a meteor,
## the surge, a wisp, tracks in the mud, marsh lights, eye-shine, a ward's veil, the Well's heart, a wayfarer's lamp, the wildlife's
## ghosts, ripples and fireflies, the landmarks' moon beam, window streak and falls, the beacons' smoke and flame, the rift's plume)
## compiled their spatial shader the first time they were drawn: a hitch in the middle of a storm or at the first meteor
## (Godot's pipeline docs: a pipeline is built when a surface first draws unless it was drawn behind a cover). Each shader is drawn
## here once, on a plain quad and on a MultiMesh quad with colours (the two paths the night uses), with default uniforms: a
## pipeline depends on the shader's render mode and the vertex format, never on a uniform's value. One small emitter also draws
## the particle path the weather's rain, splash and debris use (a GPUParticles3D with a ParticleProcessMaterial).
## The nodes are returned for the loading screen to free with its other warm-up nodes. Static; load by path.
## The list is a list of paths: zz/night_life_test.tscn (or any later check) compares it with the project's .gdshader files.

const CoverMats := preload("res://core/weather/cover_materials.gd")
const SHADERS := [
	"res://core/life/wildlife/bolt.gdshader", "res://core/life/wildlife/sky_flash.gdshader", "res://core/life/wildlife/storm_veil.gdshader",
	"res://core/life/wildlife/meteor.gdshader", "res://core/life/wildlife/surge_sky.gdshader", "res://world/wisp.gdshader",
	"res://core/life/wildlife/track.gdshader", "res://core/life/wildlife/marsh_light.gdshader", "res://core/life/wildlife/eyeshine.gdshader",
	"res://core/world/ward_veil.gdshader", "res://core/skills/well_heart.gdshader", "res://core/life/wayfarers/wayfarer_lamp.gdshader",
	"res://core/life/wildlife/ghost.gdshader", "res://core/life/wildlife/ripple.gdshader", "res://core/life/wildlife/firefly.gdshader",
	"res://core/world/realm/landmarks/moon_beam.gdshader", "res://core/world/realm/landmarks/window_streak.gdshader",
	"res://core/world/realm/landmarks/fall_sheet.gdshader", "res://core/world/realm/landmarks/fall_foam.gdshader",
	"res://core/world/realm/vistas/beacon_smoke.gdshader", "res://core/world/realm/vistas/beacon_flame.gdshader",
	"res://core/world/realm/rift/plume.gdshader", "res://core/world/realm/vistas/valley_mist.gdshader",
	"res://core/world/realm/vistas/veil_fall.gdshader", "res://core/world/realm/vistas/fall_spray.gdshader",
	"res://core/world/realm/unkindled_glow.gdshader", "res://core/world/realm/landmark_glow.gdshader",
	# the wave-2 Blender models' surfaces (core/world/props_w2): a chest's lid, the charm caskets and the statue's orb are drawn
	# after the sweep's frame (a charm dropped, a chest seen first in a cave); the glass is see-through (its own pipeline)
	"res://core/world/props_w2/w2_surface.gdshader", "res://core/world/props_w2/w2_cloth.gdshader",
	"res://core/world/props_w2/w2_glow.gdshader", "res://core/world/props_w2/w2_glass.gdshader",
]


static func show(host: Node3D, out: Array[Node], c: Vector3, right: Vector3, fwd: Vector3) -> void:
	var base := c + fwd * 6.0 + Vector3.UP * 0.3
	var n := 0
	for path: String in SHADERS:
		var sh := load(path) as Shader
		if sh == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = sh
		var at := base + right * (float(n % 9) - 4.0) * 0.5 + fwd * float(n / 9) * 0.5
		n += 1
		var quad := QuadMesh.new()
		quad.size = Vector2(0.3, 0.3)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(mi)
		mi.global_position = at
		out.append(mi)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3.ZERO))
		mm.set_instance_color(0, Color(1.0, 1.0, 1.0, 0.5))
		var mmi := MultiMeshInstance3D.new()
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-2000, -400, -2000), Vector3(4000, 1200, 4000))
		host.add_child(mmi)
		mmi.global_position = at + Vector3.UP * 0.4
		out.append(mmi)
	# the weather's particle path: a process material with a box emission, gravity and a unit-quad draw pass, one burst
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.1, 0.5)
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.5
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.vertex_color_use_as_albedo = true
	var dq := QuadMesh.new()
	dq.size = Vector2(0.05, 0.2)
	dq.material = dm
	var gp := GPUParticles3D.new()
	gp.amount = 16
	gp.lifetime = 0.5
	gp.one_shot = true
	gp.explosiveness = 1.0
	gp.process_material = pm
	gp.draw_pass_1 = dq
	gp.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(gp)
	gp.global_position = c + fwd * 5.0 + Vector3.UP * 1.5
	gp.emitting = true
	out.append(gp)
	# the weather cover's master world material (core/weather/cover_materials.gd): every render-state variant made so far and the common
	# ones, on a mesh (shadow-casting) so a prop streamed in later never compiles one mid-play
	var cm: Array[Material] = CoverMats.warm_materials()
	for j in cm.size():
		var box := BoxMesh.new()
		box.size = Vector3(0.2, 0.2, 0.2)
		var bi := MeshInstance3D.new()
		bi.mesh = box
		bi.material_override = cm[j] as Material
		host.add_child(bi)
		bi.global_position = base + right * (float(j % 9) - 4.0) * 0.5 - fwd * 1.0 + Vector3.UP * 0.8
		out.append(bi)
	_ground(host, out, base + fwd * 2.0)


## The ground's pipelines (docs/world_aaa/terrain_surfaces.md): the tier's ground shader (GroundMap.apply set it on the shared
## material) on the terrain's own vertex format (normal, colour, uv, uv2), drawn plain and casting the moon's shadow (the near
## tiles) and inside a dither fade (the near tile handing over to its coarse twin, FADE_SELF), so the first walk to the edge of a
## tile's range, or the first tile over a crest, never builds one in play.
static func _ground(host: Node3D, out: Array[Node], at: Vector3) -> void:
	var m := load("res://art/materials/realm_ground.tres") as Material
	if m == null:
		return
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.3, 0, -0.3), Vector3(0.3, 0, -0.3), Vector3(-0.3, 0, 0.3), Vector3(0.3, 0, 0.3)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1, 0, 0, 0), Color(0, 1, 0, 0), Color(0, 0, 1, 0), Color(0, 0, 0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.5, 0.5), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arr[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(0.5, 0.5), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for fade in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if fade == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if fade == 1:
			mi.visibility_range_end = 4000.0
			mi.visibility_range_end_margin = 30.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		host.add_child(mi)
		mi.global_position = at + Vector3(float(fade) * 0.7, 0.2, 0.0)
		out.append(mi)
