extends RefCounted
## The ring pool the water shaders read: a 16 x 1 RGBAF image (x, z, born, amplitude), re-uploaded when a ring is added (a few
## times a second at most). The shader (ripples.gdshaderinc) does the waves; this only says where and when. Globals set here:
## `ripple_ev` (the texture, once), `ripple_n` (live slot count, the tier's), `ripple_now` (the reactive clock, while a ring runs).
## Load by path (no class_name).

const SIZE := 16
const LIFE := 3.0                   ## s a ring runs (ripples.gdshaderinc)

var now := 0.0
var added := 0                      ## rings added (tests)
var _img: Image
var _tex: ImageTexture
var _n := 0
var _dirty := false
var _until := 0.0                   ## the clock when the last ring is over
var _runs := false                  ## was a ring running at the last step?


func _init() -> void:
	_img = Image.create(SIZE, 1, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	RenderingServer.global_shader_parameter_set("ripple_ev", _tex)


func release() -> void:
	RenderingServer.global_shader_parameter_set("ripple_n", 0.0)
	# the global held this pool's texture past the night (the leak audit): back to the project's blank default
	RenderingServer.global_shader_parameter_set("ripple_ev", load("res://core/world/reactive/blank.png"))


## A ring from (x, z) with crest height amp metres (0.03 a step, 0.08 a heavy plunge).
func add(x: float, z: float, amp: float) -> void:
	# the slot of the oldest ring (a free one first): a ring lives 3 s, so one still running is cut off only when every live slot
	# is younger (30 Nov: the comment said never)
	var slot := 0
	var oldest := INF
	for i in maxi(_n, 1):
		var c := _img.get_pixel(i, 0)
		var born := c.b if c.a > 0.0 else -INF
		if born < oldest:
			oldest = born
			slot = i
	_img.set_pixel(slot, 0, Color(x, z, now, amp))
	added += 1
	_until = now + LIFE + 0.1
	_dirty = true


func step(dt: float) -> void:
	now += dt
	var n := ReactiveQuality.ripples()
	if n != _n:
		_n = n
		RenderingServer.global_shader_parameter_set("ripple_n", float(n))
	if now <= _until or _runs:                       # (one send past the last ring's end, then none until the next: nothing reads it)
		RenderingServer.global_shader_parameter_set(&"ripple_now", now)
	_runs = now <= _until
	if _dirty:
		_dirty = false
		_tex.update(_img.duplicate() as Image)       # a copy: the render thread uploads it later, and add() writing _img meanwhile emptied it there (W41)
