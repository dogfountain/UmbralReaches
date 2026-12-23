extends Control
## The brightness card (30 Nov, UI audit UI-4 / UI-24): a night-only game had no brightness setting, so on a bright office
## monitor the dark read grey and on a dim TV it read black. Three marks on true black, each a crescent like the title's
## crest, at the darkest shades the night is lit to (sRGB 0.03, 0.07, 0.14); the slider moves Settings.brightness and the
## marks are drawn through the same curve the night is (Settings.curve, on the tonemap's colour correction), so what the
## card shows is what the night will do. Shown once at the first launch from the title screen (Settings.calibrated), with a
## word about the game's flashes for those sensitive to them, and again from Settings > Display > Calibrate.
## Build with `Calibrate.show_on(parent, first)`; it frees itself on Done (or Esc / B) and emits `done`.
## Load by path (no class_name): const Calibrate := preload("res://ui/calibrate.gd")

signal done

const Med := preload("res://ui/medieval_style.gd")
const UIType := preload("res://ui/type.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const Foot := preload("res://ui/foot_hint.gd")
const MARKS := [0.03, 0.07, 0.14]           ## the marks' shades (sRGB, before the curve): barely, plainly, clearly
const MARK_WORDS := ["barely seen", "plainly seen", "clearly seen"]

var first := false
var _slider: HSlider
var _value: Label
var _marks: Control
var _foot: Label


static func show_on(parent: Node, first_launch := false) -> Control:
	var c: Control = (load("res://ui/calibrate.gd") as GDScript).new()
	c.set("first", first_launch)
	# its own layer over everything (the title is 125 and the Settings opened from it 130, which hid the card): the card is the
	# only thing on screen while it is up (Luke, 30 Nov)
	var top := CanvasLayer.new()
	top.layer = 131
	top.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(top)
	top.add_child(c)
	c.tree_exited.connect(top.queue_free, CONNECT_ONE_SHOT)
	return c


func _ready() -> void:
	# anchors AND offsets: in the tree, set_anchors_preset alone keeps the card's old (zero) rect, so it drew at the top left over
	# the title with no black behind it (Luke, 30 Nov screenshot)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Med.theme()
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.custom_minimum_size = Vector2(860, 0)
	center.add_child(col)
	col.add_child(_text("BRIGHTNESS", 34, Med.GILT, UIType.title()))
	var how := _text("Raise or lower it until the left mark can only just be seen against the black, and the middle one plainly. The night is made of these shades.", 21, Med.BONE, UIType.body())
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(how)
	_marks = _Marks.new()
	_marks.custom_minimum_size = Vector2(860, 220)
	col.add_child(_marks)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	_slider = HSlider.new()
	_slider.min_value = 0.7
	_slider.max_value = 1.5
	_slider.step = 0.02
	_slider.value = Settings.brightness
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.custom_minimum_size = Vector2(560, 30)
	_slider.value_changed.connect(_on_value)
	Med.mark_slider_focus(_slider)
	row.add_child(_slider)
	_value = _text("", 20, Med.GILT, UIType.body())
	_value.custom_minimum_size = Vector2(90, 0)
	row.add_child(_value)
	var reset := Button.new()
	reset.text = "As Made"
	reset.tooltip_text = "Back to 100%: the night as it was lit"
	Med.style_button(reset, 18, 16, 6)
	reset.pressed.connect(func() -> void: _slider.value = 1.0)
	row.add_child(reset)
	if first:
		var note := _text("A word on light: the night has lightning, an eclipse and bright flashes from spells and fire. If flashing light troubles you, Settings > Interface > Reduce Flashes dims the brightest of them.", 18, Med.BONE_DIM, UIType.body())
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(note)
	var ok := Button.new()
	ok.text = "Done"
	ok.custom_minimum_size = Vector2(220, 50)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Med.style_button(ok, 20, 22, 8)
	ok.add_theme_font_override("font", UIType.title())
	ok.pressed.connect(_close)
	col.add_child(ok)
	_foot = _text("", 16, Med.BONE_DIM, UIType.body())
	col.add_child(_foot)
	_on_value(_slider.value)
	_refresh_foot()
	Settings.input_device_changed.connect(func(_pad: bool) -> void: _refresh_foot())
	_slider.grab_focus.call_deferred()


func _text(s: String, size: int, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = s
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _refresh_foot() -> void:
	if is_instance_valid(_foot):
		_foot.text = Foot.pick("[Left] [Right] adjust      [Enter] done", "[D-pad] adjust      [A] done      [B] done")
		Foot.style(_foot)


func _on_value(v: float) -> void:
	if not is_equal_approx(v, Settings.brightness):
		Settings.brightness = v
		Settings.apply()
	_value.text = "%d%%" % roundi(v * 100.0)
	_marks.set("b", v)
	_marks.queue_redraw()


func _close() -> void:
	if is_queued_for_deletion():
		return
	Settings.calibrated = true
	Settings.apply()
	Settings.flush()
	UiSound.play(self, "confirm")
	done.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	# (9 Dec) the foot says Enter / A is done, and the slider that holds the focus has no use for them: only Esc and B closed the
	# card. On a button (As Made, Done) the press is still the button's.
	var accept := event.is_action_pressed("ui_accept") and not (get_viewport().gui_get_focus_owner() is Button)
	if accept or event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_settings"):
		_close()
		get_viewport().set_input_as_handled()


## The three crescents on black, through the brightness curve.
class _Marks extends Control:
	var b := 1.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1))
		var f := UIType.body()
		for i in MARKS.size():
			var v: float = Settings.curve(float(MARKS[i]), b)
			var col := Color(v, v, v)
			var c := Vector2(size.x * (0.2 + 0.3 * float(i)), size.y * 0.42)
			draw_circle(c, 52.0, col)
			draw_circle(c + Vector2(20, -10), 46.0, Color(0, 0, 0, 1))      # the crescent: a dark disc bites the lit one
			if f:
				var w: String = MARK_WORDS[i]
				var sz := f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
				draw_string(f, c + Vector2(-sz.x * 0.5, 96.0), w, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.55, 0.5, 0.42))
