extends RefCounted
## The small widgets the gear page is made of: labels, rich text, slot chips, action buttons (a name, its
## key chip and a line of cost) and the tooltip cards. Static, no state. Load by path:
##   const W := preload("res://ui/gear_widgets.gd")

const UIType := preload("res://ui/type.gd")
const TextDirector := preload("res://ui/text_director.gd")
const Med := preload("res://ui/medieval_style.gd")
const Card := preload("res://ui/item_card.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const INK := Med.BONE
const QUIET := Med.BONE_DIM


static func label(t: String, size: int, c: Color, f: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f if f else UIType.body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


static func rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_override("normal_font", UIType.body())
	r.add_theme_font_override("bold_font", UIType.body())
	r.add_theme_font_override("italics_font", UIType.body())
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size + 2)
	r.add_theme_font_size_override("italics_font_size", size - 1)
	r.add_theme_color_override("default_color", INK)
	return r


static func chip(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_override("font", UIType.title())
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", QUIET)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", Med.GILT)
	b.add_theme_color_override("font_hover_pressed_color", Med.GILT)
	Med.style_tab(b)
	b.pressed.connect(cb)
	return b


## A key badge: the key in gilt Cinzel on a small steel-rimmed plate. Never under 16 px, and it follows the Text Scale
## (14 Dec: the badges were 14 and 15 px).
static func badge(key: String, size := 16) -> PanelContainer:
	var kc := PanelContainer.new()
	var ksb := Med.slot(Med.BRONZE.lightened(0.2))
	ksb.set_content_margin_all(2)
	ksb.content_margin_left = 8
	ksb.content_margin_right = 8
	kc.add_theme_stylebox_override("panel", ksb)
	kc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var kl := label(key, TextDirector.px(maxi(size, 16)), Med.GILT, UIType.title())
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kc.add_child(kl)
	return kc


## A key's badge; a PlayStation face button is its painted shape ("Triangle" in words is wider than a button's name).
static func key_mark(word: String) -> Control:
	return KeyCap.make("button", word, 30.0) if KeyCap.SHAPES.has(word) else badge(word)


## An action button: its name and its key chip on one line, the cost (or what it does) beneath. `longest`: the longest name it
## ever shows, when that is not the first; the button is never narrower than that and its chip, whichever it says now.
static func action(name: String, key: String, cb: Callable, longest := "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 86)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Med.style_button(b, 17, 12, 8)
	b.pressed.connect(cb)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 14.0
	col.offset_right = -12.0
	col.offset_top = 8.0
	col.offset_bottom = -6.0
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	col.add_child(top)
	var nm := label(name, 18, INK, UIType.title())
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(nm)
	top.add_child(key_mark(key))
	var sub := label("", 16, QUIET)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sub)
	b.set_meta(&"name", nm)
	b.set_meta(&"sub", sub)
	b.set_meta(&"key", key)
	b.set_meta(&"keys", [key, String(PAD_KEYS.get(key, key))])
	b.set_meta(&"longest", longest if longest != "" else name)
	b.ready.connect(func() -> void: _fit_action(b), CONNECT_ONE_SHOT)      # (in the tree: the chip measures short before it has its theme)
	return b


## Wide enough for its longest name and the chip beside it (a button takes no width from what is laid inside it, so the chip hung
## off "Take off" onto the next button).
static func _fit_action(b: Button) -> void:
	var nm := b.get_meta(&"name") as Label
	var w := UIType.title().get_string_size(String(b.get_meta(&"longest")), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	b.custom_minimum_size.x = ceilf(26.0 + w + 4.0 + (nm.get_parent().get_child(1) as Control).get_combined_minimum_size().x)


## The pad's face for each key chip on the Gear page (gear_panel.gd `_input`): keys U Y R X are Raise, Reforge, Line and Salvage.
const PAD_KEYS := {"U": "X", "Y": "Y", "R": "View", "X": "R3", "Enter": "A"}      # (Enter: the Wear chip, UI-32)


static func set_action(b: Button, name: String, sub: String) -> void:
	if b.has_meta(&"key"):
		# the chip names the key on the device in hand, a pad's in its own family's words (30 Nov: Xbox letters on every pad)
		var k := String((b.get_meta(&"keys") as Array)[1 if Settings.using_pad else 0])
		if Settings.using_pad:
			k = KeyCap.pad_text("[%s]" % k).trim_prefix("[").trim_suffix("]")
		if k != String(b.get_meta(&"key")):
			var row := (b.get_meta(&"name") as Label).get_parent()
			var old := row.get_child(1)
			row.remove_child(old)
			old.queue_free()
			row.add_child(key_mark(k))
			b.set_meta(&"key", k)
			_fit_action(b)
	(b.get_meta(&"name") as Label).text = name
	(b.get_meta(&"sub") as Label).text = sub
	var disabled := b.disabled
	(b.get_meta(&"name") as Label).add_theme_color_override("font_color", Med.BONE_FAINT if disabled else INK)


static func card(caption: String) -> Array:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 6)
	var cap := label(caption, 16, QUIET, UIType.title())
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrap.add_child(cap)
	var pc := Card.make(0.0, true)
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Card.set_quality(pc, 0)
	wrap.add_child(pc)
	return [wrap, pc, null, cap]
