extends Node3D
## Every .gdshader in the project compiled by the real renderer (a quad each, drawn for two frames): prints the ones that fail.
var paths: PackedStringArray = []
var i := 0
var mi: MeshInstance3D
var cr: ColorRect
var fog: FogVolume

func _walk(d: String) -> void:
	var da := DirAccess.open(d)
	if da == null:
		return
	for f in da.get_files():
		if f.ends_with(".gdshader"):
			paths.append(d.path_join(f))
	for s in da.get_directories():
		if not s.begins_with(".") and s != "addons":
			_walk(d.path_join(s))

func _ready() -> void:
	_walk("res://")
	paths.sort()
	print("SHADERCHECK %d shaders" % paths.size())
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 0, 3)
	mi = MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	add_child(mi)
	var cl := CanvasLayer.new()
	add_child(cl)
	cr = ColorRect.new()
	cr.size = Vector2(64, 64)
	cl.add_child(cr)
	fog = FogVolume.new()
	add_child(fog)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.volumetric_fog_enabled = true
	add_child(env)

func _process(_d: float) -> void:
	if i >= paths.size():
		print("SHADERCHECK done")
		get_tree().quit(0)
		return
	var p := paths[i]
	i += 1
	var sh := load(p) as Shader
	if sh == null:
		print("SHADERCHECK LOADFAIL ", p)
		return
	print("SHADERCHECK at ", p)
	var m := ShaderMaterial.new()
	m.shader = sh
	match sh.get_mode():
		Shader.MODE_SPATIAL:
			mi.material_override = m
		Shader.MODE_CANVAS_ITEM:
			cr.material = m
		Shader.MODE_FOG:
			fog.material = m
		Shader.MODE_PARTICLES, Shader.MODE_SKY:
			pass
