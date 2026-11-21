extends Node3D
## A landmark's far read and its wayfinding marker. The camera sees FarDetail.VIEW_FAR (420 m), so the
## old sky column (and its far-plane homothety) is gone. Two jobs remain:
##   - the HUD compass and the map list nodes in group "landmark_beacon" and read `anchor` and `tint`;
##   - a faint glow sprite sits on the place itself (`glow_h` metres over its ground point): a soft,
##     additive, fog-free point of light that grows with distance so it stays a small steady spark on
##     the horizon, and is gone near the asset, whose own lit parts take over. No light node; the dark
##     stays the clock. `ember` stretches the sprite tall (a boss arena's rising embers).

const NEAR_OFF := 22.0                  ## closer than this the glow is out (the asset's own light is in)
const NEAR_ON := 70.0                   ## fully in from here
const ANGLE := 0.011                  ## on-screen size, radians (about 0.6 degrees): a point of light, not a ball
## (19 Nov, the visual pass) at 1.1 degrees with a wide white skirt the seventeen far glows read as pale orbs sprinkled over
## every vista and the sky (vista_realm_from_se, region_downs_0): lens dust, not places. Now a far glow is a small
## saturated point in its own colour with a short halo; a warm one (a fire, a lit window) flickers like a flame, a cold one
## breathes; and a place's glow thins past FAR_OFF so the whole Realm is not lit at once (a great one's arena keeps its)
const FAR_OFF := Vector2(300.0, 460.0)

var anchor := Vector3.ZERO              ## the marker's world position (compass, map)
var tint := Color(1.0, 0.8, 0.5)        ## the compass diamond and the glow
var reach := 0.0                        ## minor places: the glow thins past reach x 2.2 and is gone by x 3.4; 0 = never
var strength := 0.6                     ## glow brightness (alpha), a place 0.4, a boss arena 0.6, the summit 0.8
var glow_h := 0.0                       ## the glow's height relative to `anchor` (negative: it sits on the place, under the marker)
var ember := false                      ## taller than wide, with a slow breath

var _mi: MeshInstance3D
var _col := Color.WHITE
var _warm := false
static var _tex: ImageTexture
static var _mesh: QuadMesh
static var _mat: ShaderMaterial          ## one for every beacon (landmark_glow.gdshader): the fade, size and flicker run on the GPU
const GLOW := preload("res://core/world/realm/landmark_glow.gdshader")


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"landmark_beacon")
	top_level = true
	global_position = anchor
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2.ONE
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = GLOW
		_mat.set_shader_parameter("spark", _spark())
	var hsv := Vector3(tint.h, minf(1.0, tint.s * 1.35 + 0.12), tint.v)
	_col = Color.from_hsv(hsv.x, hsv.y, hsv.z)
	_warm = tint.r > tint.b * 1.15
	_mi = MeshInstance3D.new()
	_mi.name = "FarGlow"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.set_instance_shader_parameter("tint", Color(_col.r, _col.g, _col.b, 1.0))
	_mi.set_instance_shader_parameter("strength", strength)
	_mi.set_instance_shader_parameter("reach", reach)
	_mi.set_instance_shader_parameter("ember", 1.0 if ember else 0.0)
	_mi.set_instance_shader_parameter("warm", 1.0 if _warm else 0.0)
	_mi.set_instance_shader_parameter("phase", randf() * 6.0)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.position = Vector3(0.0, glow_h, 0.0)
	_mi.extra_cull_margin = 40.0
	_mi.ignore_occlusion_culling = true
	_mi.add_to_group(Groups.CULL_SKIP)       # the Realm's size ranges (FarDetail.generic_range) would end a 1 m quad at 130 m
	# the shader fades it in past NEAR_OFF and out by its far end; the renderer skips it outside them (it was hidden from
	# script, a check a frame). Its own range, not FadeGuard's scaled one (the meta).
	_mi.set_meta(&"fade_end", true)
	_mi.visibility_range_begin = NEAR_OFF
	var end := 0.0 if ember else FAR_OFF.y
	if reach > 0.0:
		end = reach * 3.4 if end <= 0.0 else minf(end, reach * 3.4)
	_mi.visibility_range_end = end
	add_child(_mi)


## A soft point: a hot centre, a long gentle skirt (made once).
static func _spark() -> ImageTexture:
	if _tex:
		return _tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = a * a * 0.14 + pow(a, 9.0) * 0.95                # a hot point with a short halo (was a wide soft ball)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	_tex = ImageTexture.create_from_image(img)
	return _tex
