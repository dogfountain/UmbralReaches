extends RefCounted
## Review stills only: the world's weather cover (core/weather/surface_cover.gdshaderinc, its globals cover_*) forced to one kind at
## its peak everywhere, so a review scene can judge a material under each weather without the cover simulation running. The cover map is
## uniform (a 16 x 4 float texture: four tiles of a, b, c, d), nothing counts as underground (cover_land height -10), the whole Realm is
## inside cover_rect. Kinds: dry, wet (standing water), frost (ice glaze), snow, ash (a settled fall), ash_storm (falling ash over fresh
## char and heat: the embers). Load by path.

static var _land: ImageTexture
static var _tex: Dictionary = {}

## [a (snow, water, ash, ice), b (char, heat, dust, litter), falling now (snow, rain, ash, dust)] per kind
const KINDS := {
	"wet": [Color(0, 1, 0, 0), Color(0, 0, 0, 0), Vector4(0, 1, 0, 0)],
	"frost": [Color(0, 0, 0, 1), Color(0, 0, 0, 0), Vector4(0, 0, 0, 0)],
	"snow": [Color(1, 0, 0, 0), Color(0, 0, 0, 0), Vector4(1, 0, 0, 0)],
	"ash": [Color(0, 0, 1, 0), Color(0.3, 0, 0, 0), Vector4(0, 0, 0, 0)],
	"ash_storm": [Color(0, 0, 1, 0), Color(0.6, 0.8, 0, 0), Vector4(0, 0, 1, 0)],
}


static func apply(kind: String, eye: Vector3) -> void:
	if not KINDS.has(kind):
		RenderingServer.global_shader_parameter_set("cover_on", Vector4.ZERO)
		RenderingServer.global_shader_parameter_set("cover_fall", Vector4.ZERO)
		return
	if _land == null:
		var li := Image.create(4, 4, false, Image.FORMAT_RGBAF)
		li.fill(Color(0, 0, 0, 0))
		_land = ImageTexture.create_from_image(li)
	if not _tex.has(kind):
		var k: Array = KINDS[kind]
		var im := Image.create(16, 4, false, Image.FORMAT_RGBAF)
		for x in 16:
			for y in 4:
				im.set_pixel(x, y, [k[0], k[1], Color(0, 0, 0, 0), Color(0, 0, 0, 0)][x / 4])
		_tex[kind] = ImageTexture.create_from_image(im)
	RenderingServer.global_shader_parameter_set("cover_tex", _tex[kind])
	RenderingServer.global_shader_parameter_set("cover_land", _land)
	RenderingServer.global_shader_parameter_set("cover_rect", Vector4(-2000.0, -2000.0, 1.0 / 4000.0, 1.0 / 4000.0))
	RenderingServer.global_shader_parameter_set("cover_on", Vector4(1, 1, 1, 1))
	RenderingServer.global_shader_parameter_set("cover_fall", (KINDS[kind] as Array)[2])
	RenderingServer.global_shader_parameter_set("cover_q", Vector4(0, 1, 1, 1))
	RenderingServer.global_shader_parameter_set("cover_eye", eye)
