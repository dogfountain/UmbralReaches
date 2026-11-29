extends SceneTree
## Compiles both realm water shaders by drawing a plane of each for a few frames (shader errors print to the log).
##   xvfb-run godot --path . -s res://zz/water_shader_check.gd
var n := 0


func _initialize() -> void:
	var root3 := Node3D.new()
	get_root().add_child(root3)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.look_at_from_position(Vector3(0, 3, 6), Vector3.ZERO)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.position = Vector3(0, 1, -2)
	root3.add_child(box)
	var i := 0
	for p: String in ["res://world/realm/realm_water.gdshader", "res://world/realm/realm_water_ssr.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(p)
		m.set_shader_parameter("water_q", 2)
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(8, 8)
		mi.mesh = pm
		mi.material_override = m
		mi.position = Vector3(-4.0 + 8.0 * i, 0, 0)
		root3.add_child(mi)
		i += 1


func _process(_d: float) -> bool:
	n += 1
	if n == 8:
		get_root().get_texture().get_image().save_png("/tmp/shchk/water_check.png")
		print("WATER_SHADER_CHECK done")
		return true
	return false
