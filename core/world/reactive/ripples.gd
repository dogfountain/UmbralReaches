extends RefCounted
## The ring pool the water shaders read: a 16 x 1 RGBAF image (x, z, born, amplitude), re-uploaded when a ring is added (a few
## times a second at most). The shader (ripples.gdshaderinc) does the waves; this only says where and when. Globals set here:
## `ripple_ev` (the texture, once), `ripple_n` (live slot count, the tier's), `ripple_now` (the reactive clock, every frame).
## Load by path (no class_name).

const SIZE := 16

var now := 0.0
var added := 0                      ## rings added (tests)
var _img: Image
var _tex: ImageTexture
var _next := 0
var _n := 0
var _dirty := false


func _init() -> void:
	_img = Image.create(SIZE, 1, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	RenderingServer.global_shader_parameter_set("ripple_ev", _tex)


func release() -> void:
	RenderingServer.global_shader_parameter_set("ripple_n", 0.0)


## A ring from (x, z) with crest height amp metres (0.03 a step, 0.08 a heavy plunge).
func add(x: float, z: float, amp: float) -> void:
	_img.set_pixel(_next, 0, Color(x, z, now, amp))
	_next = (_next + 1) % maxi(_n, 1)
	added += 1
	_dirty = true


func step(dt: float) -> void:
	now += dt
	var n := ReactiveQuality.ripples()
	if n != _n:
		_n = n
		_next = 0
		RenderingServer.global_shader_parameter_set("ripple_n", float(n))
	RenderingServer.global_shader_parameter_set("ripple_now", now)
	if _dirty:
		_dirty = false
		_tex.update(_img)
