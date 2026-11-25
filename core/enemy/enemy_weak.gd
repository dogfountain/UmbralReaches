extends RefCounted
## The weak point's knot (moved out of enemy.gd): one shared sphere mesh and one glow material for every enemy, a small
## MeshInstance3D hung on the rig's `weak_socket`. Load by path (no class_name).

const WEAK_GLOW := preload("res://core/enemy/weak_glow.gdshader")

static var _mat: ShaderMaterial
static var _mesh: SphereMesh


## The glowing knot on `at`, offset and scaled by the kind's own weak_offset / weak_r, shown while `open`.
static func knot(e: Enemy, at: Node3D, offset: Vector3, r: float, open: bool) -> MeshInstance3D:
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 1.0
		_mesh.height = 2.0
		_mesh.radial_segments = 14
		_mesh.rings = 7
		_mat = ShaderMaterial.new()    # a glow from inside (falloff, flicker), not a flat disc
		_mat.shader = WEAK_GLOW
		_mat.set_shader_parameter("glow_col", Enemy.WEAK_COL)
	var mi := MeshInstance3D.new()
	mi.name = "WeakPoint"
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter(&"phase", float(e.get_instance_id() % 97))
	mi.position = offset
	mi.scale = Vector3.ONE * r
	mi.visible = open
	at.add_child(mi)
	return mi
