class_name CineStage
extends CanvasLayer
## A cutscene's screen furniture, built once when it begins and driven by numbers (no tween, nothing made per frame): the
## letterbox bars easing in and out, the colour veil (fades), the subtitle plate in the lower bar, a title card, and the
## skip prompt. Layer 70: over the HUD and the boss's name card (41), under nothing. The dialogue's framing uses it at layer 58
## so the conversation box (60) stays on top.

const Access := preload("res://ui/access.gd")
const FONT := "res://ui/fonts/Cinzel.ttf"
const Foot := preload("res://ui/foot_hint.gd")

var _top: ColorRect
var _bot: ColorRect
var _veil: ColorRect
var _sub: Label
var _card: Label
var _hint: Label
var _hint_pad := false                ## the device the skip line was written for
var _bar_share := 0.11
var _k := 0.0                         ## bars' openness 0..1
var _sub_a := 0.0
var _sub_want := 0.0
var _card_a := 0.0
var _card_want := 0.0
var _words_rate := 0.0                ## at least this fast (1/s): the words of a scene that is over
var _veil_a := 0.0
var _veil_to := 0.0
var _veil_rate := 0.0


static func make(host: Node, bar_share: float, layer_n := 70, with_subs := true) -> CineStage:
	var s := CineStage.new()
	s.name = "CineStage"
	s.layer = layer_n
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	s._bar_share = bar_share
	host.add_child(s)
	s._build(with_subs)
	return s


func _build(with_subs: bool) -> void:
	_top = _rect(Control.PRESET_TOP_WIDE)
	_bot = _rect(Control.PRESET_BOTTOM_WIDE)
	_veil = ColorRect.new()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color(0, 0, 0, 0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	if with_subs:
		_sub = Label.new()
		_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_sub.offset_left = -520.0
		_sub.offset_right = 520.0
		_sub.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_sub.modulate.a = 0.0
		Access.subtitle(_sub)
		add_child(_sub)
	_card = Label.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_theme_font_override("font", load(FONT) as Font)
	_card.add_theme_font_size_override("font_size", 46)
	_card.add_theme_color_override("font_color", Color(1.0, 0.78, 0.4))
	_card.add_theme_color_override("font_outline_color", Color(0.1, 0.045, 0.01))
	_card.add_theme_constant_override("outline_size", 4)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.offset_left = -700.0
	_card.offset_right = 700.0
	_card.offset_top = -120.0
	_card.offset_bottom = 40.0
	_card.modulate.a = 0.0
	add_child(_card)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_color", Color(0.82, 0.76, 0.62))
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	# (30 Nov, UI-2 / UI-5, as core/story/opening_shot.gd: the line names the device in hand's binding at Foot's size, and grows
	# leftward from the corner; it said "Hold [E]" at 15 px to a pad player, from a fixed left edge that a long name ran past.)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -28.0
	_hint.offset_bottom = -14.0
	_hint.modulate.a = 0.0
	add_child(_hint)
	_skip_words()
	_size_bars()


func _rect(preset: int) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(preset)
	add_child(r)
	return r


## "Hold [E] to skip", "Hold [X] to skip", "Hold [Square] to skip": the interact binding the skip reads, on the device in hand.
func _skip_words() -> void:
	_hint_pad = Settings.using_pad
	_hint.text = "Hold [%s] to skip" % InputSetup.live_label("interact", _hint_pad, "E")
	Foot.style(_hint)


## The bars' openness (0 shut .. 1 full), eased by the caller.
func set_bars(k: float) -> void:
	if absf(k - _k) < 0.0005:
		return
	_k = k
	_size_bars()


func _size_bars() -> void:
	var h := get_viewport().get_visible_rect().size.y * _bar_share * _k
	_top.offset_top = 0.0
	_top.offset_bottom = h
	_bot.offset_top = -h
	_bot.offset_bottom = 0.0
	if _sub != null:
		_sub.offset_bottom = -h - 36.0


## The veil at `a` this frame (no ease): a scene that opens on black, then fades up with fade_to (30 Nov: audit CAM-26).
func veil_now(a: float, color := Color.BLACK) -> void:
	_veil_a = a
	_veil_to = a
	_veil_rate = 0.0
	_veil.color = Color(color.r, color.g, color.b, a)


func fade_to(a: float, secs: float, color := Color.BLACK) -> void:
	_veil.color = Color(color.r, color.g, color.b, _veil_a)
	_veil_to = a
	_veil_rate = absf(a - _veil_a) / maxf(secs, 0.01)


func subtitle(text: String, who := "") -> void:
	if _sub == null:
		return
	_sub_want = 1.0 if text != "" else 0.0
	if text != "":                                    # (none: the last words fade, they are not wiped)
		_sub.text = ("%s: %s" % [who, text]) if who != "" else text


func card(text: String, sub := "") -> void:
	_card_want = 1.0 if text != "" else 0.0
	if text != "":
		_card.text = text if sub == "" else "%s\n%s" % [text, sub]


## The scene is ending: whatever words are up go quickly (a skip's black is drawn under them).
func hush() -> void:
	_sub_want = 0.0
	_card_want = 0.0
	_words_rate = 5.0


## The skip prompt eased in or out (per second: it was 0.03 a frame, so twice as fast at 120 fps as at 60; CAM-25).
func show_hint(on: bool) -> void:
	if on and Settings.using_pad != _hint_pad:
		_skip_words()
	_hint.modulate.a = move_toward(_hint.modulate.a, 0.75 if on else 0.0, 3.6 * get_process_delta_time())


func _process(delta: float) -> void:
	_veil_a = move_toward(_veil_a, _veil_to, _veil_rate * delta)
	_veil.color.a = _veil_a
	if _sub != null:
		_sub_a = move_toward(_sub_a, _sub_want, delta * maxf(4.0, _words_rate))
		_sub.modulate.a = _sub_a
	_card_a = move_toward(_card_a, _card_want, delta * maxf(1.2, _words_rate))
	_card.modulate.a = _card_a
