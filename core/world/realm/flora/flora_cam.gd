extends Node
## The main camera's position as the shader global flora_cam, for the Blender trees' LOD hand-over (flora_lod.gdshaderinc): their
## shaders measure the distance to it rather than to CAMERA_POSITION_WORLD, which in a shadow pass is the light's. Written when the
## camera has moved more than a few centimetres (a Vector3 each such frame: no allocation). Lives under RealmFlora (flora_emit.gd).
## Load by path (no class_name).

var _sent := Vector3(INF, INF, INF)


func _ready() -> void:
	name = "FloraCam"
	process_priority = -100                  # (before the frame's other scripts move nothing it reads; the renderer reads it after all)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	if p.distance_squared_to(_sent) > 0.0025:
		_sent = p
		RenderingServer.global_shader_parameter_set(&"flora_cam", p)
