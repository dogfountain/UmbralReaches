extends Node3D
## A cold coal glint over an UNLIT checkpoint brazier (r30 wayfinding): the unlit fire's own 3.4 m
## ember light is invisible past ~10 m at night, so a new player could not find the Shrine, the
## Landing, Threshold or the meadow fire (StairFoot) by eye. A small pale, unshaded flame tongue over the bowl,
## readable at 40 m+ by contrast (dim: under the glow threshold, no bloom), and no light of its own.
## Hidden once the fire is kindled (the parent Brazier's `lit`, followed by its lit_changed). Its flicker runs in its shader
## (unkindled_glow.gdshader): no script runs a frame.

const HEIGHT := 1.05            ## above the brazier's origin (the bowl's rim)
const SHADER := preload("res://core/world/realm/unkindled_glow.gdshader")

var _mi: MeshInstance3D
static var _mesh: QuadMesh
static var _mat: ShaderMaterial         ## one for every glint (a pale ash-silver ghost, not an electric blue: map audit, 18 Nov; the
                                        ## colour is the shader's `albedo` default, 0.74, 0.76, 0.84)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	name = "UnkindledGlow"
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(0.34, 0.62)
		_mesh.center_offset = Vector3(0, 0.31, 0)
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		_mat.set_shader_parameter("tongue", tongue())
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.position = Vector3(0, HEIGHT, 0)
	_mi.set_instance_shader_parameter("phase", randf() * 6.0)
	add_child(_mi)
	if get_parent() is Brazier:
		(get_parent() as Brazier).lit_changed.connect(_on_lit)
	_sync()


func _on_lit(_on: bool) -> void:
	_sync()


func _sync() -> void:
	var b := get_parent() as Brazier          # (30 Nov: was bool(get("lit")) on any parent, an error on one without `lit`)
	visible = b != null and not b.lit


## A soft flame-tongue alpha mask (made once): bright at the root, tapering to a point.
static var _tex: ImageTexture
static func tongue() -> ImageTexture:
	if _tex:
		return _tex
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := 1.0 - float(y) / float(h - 1)          # 1 at the tip (top row), 0 at the root (bottom row)
		var half := lerpf(0.42, 0.02, pow(v, 0.8))
		for x in w:
			var u := absf(float(x) / float(w - 1) - 0.5)
			var a := clampf(1.0 - u / maxf(half, 0.001), 0.0, 1.0)
			a = a * a * (1.0 - v * 0.65) * smoothstep(0.0, 0.12, v + 0.02)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_tex = ImageTexture.create_from_image(img)
	return _tex
