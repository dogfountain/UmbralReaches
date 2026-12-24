extends Control
## A painted control-prompt cap (art: ui/icons/key, tools/icon_kit/keys.py): the bound key's name set in Cinzel on a
## slate cap in a bronze skirt, the mouse with the meant button lit, a pad's face button or thumbstick. A cap grows
## sideways for a long name (Shift, Space): its two ends are drawn whole and its plain middle stretched.
## Build one with `make(art, label, height)`, or a whole line with `line(text, ...)`, where {action} tokens become caps
## of whatever that action is bound to now (rebinding-proof, keyboard or pad by the device in hand):
##   "{move} Move   {look} Look   {sprint} Sprint"  ->  [W][A][S][D] Move  (mouse) Look  [SHIFT] Sprint
## Load by path (no class_name): const KeyCap := preload("res://ui/key_cap.gd")
##
## Pads (30 Nov, UI audit UI-2 / UI-32 / UI-13): the names follow the pad in hand (pad_family(): Xbox, PlayStation or
## Nintendo, read from the last pad's name), a PlayStation face button is drawn as its shape, a chord of the pad's menu layer
## (InputSetup.LAYER_DEVICE: hold View + a button) is drawn as two caps, and an action with nothing bound on the device in hand
## draws no cap at all (it drew a "?" cap, or the keyboard's letter to a pad player). Keyboard caps name the key the player's
## layout prints on it (AZERTY's A for the physical Q), as the hotbar already did. pad_text() turns a footer's Xbox words
## ("[B] leave") into the pad in hand's ("[Circle] leave"); ui/foot_hint.gd runs every pad footer through it.

const UIType := preload("res://ui/type.gd")
const INK := Color(0.96, 0.9, 0.78)
const DIM := Color(0.04, 0.03, 0.02, 0.9)
const TOKEN := "\\{([a-z_0-9]+)\\}"

var art := "cap"
var label := ""
var cap_h := 38.0


static func make(art_id: String, text: String, height := 38.0) -> Control:
	var c: Control = (load("res://ui/key_cap.gd") as GDScript).new()
	c.set("art", art_id)
	c.set("label", text)
	c.set("cap_h", height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


func _ready() -> void:
	update_minimum_size()


func _font_px() -> int:
	return maxi(10, roundi(cap_h * (0.44 if label.length() <= 2 else 0.34)))


func _get_minimum_size() -> Vector2:
	if art != "cap":
		var tex := IconArt.art("key", art)
		var asp := 1.0 if tex == null else float(tex.get_width()) / float(tex.get_height())
		return Vector2(cap_h * asp * (0.66 if art.begins_with("mouse") else 1.0), cap_h)
	var f := UIType.title()
	var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_px()).x if f else 10.0
	return Vector2(maxf(cap_h, tw + cap_h * 0.62), cap_h)


func _draw() -> void:
	var tex := IconArt.art("key", art)
	var r := Rect2(Vector2.ZERO, size)
	if tex == null:
		draw_rect(r, Color(0.1, 0.08, 0.06, 0.9))
		draw_rect(r, Color(0.7, 0.5, 0.26), false, 1.5)
	elif art == "cap" and r.size.x > r.size.y * 1.02:
		# the ends whole, the plain middle stretched
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var e := r.size.y * 0.42
		var se := tw * 0.42
		draw_texture_rect_region(tex, Rect2(r.position, Vector2(e, r.size.y)), Rect2(0, 0, se, th))
		draw_texture_rect_region(tex, Rect2(r.position + Vector2(e, 0), Vector2(r.size.x - 2.0 * e, r.size.y)), Rect2(se, 0, tw - 2.0 * se, th))
		draw_texture_rect_region(tex, Rect2(Vector2(r.end.x - e, r.position.y), Vector2(e, r.size.y)), Rect2(tw - se, 0, se, th))
	elif art.begins_with("mouse"):
		# the painting's mouse fills 0.56 x 0.84 of it: drawn square and a little over the cap's height, centred on a narrow cell
		var h := r.size.y * 1.12
		draw_texture_rect(tex, Rect2(Vector2((r.size.x - h) * 0.5, (r.size.y - h) * 0.5), Vector2(h, h)), false)
	else:
		draw_texture_rect(tex, r, false)
	if label == "":
		return
	if art == "button" and SHAPES.has(label):
		_shape(r, String(SHAPES[label]))
		return
	var f := UIType.title()
	if f == null:
		return
	var px := _font_px()
	var sz := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var at := Vector2((r.size.x - sz.x) * 0.5, r.size.y * 0.47 + (f.get_ascent(px) - f.get_descent(px)) * 0.5)
	draw_string(f, at + Vector2(1.5, 1.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, DIM)
	draw_string(f, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)


## A PlayStation face button's mark, drawn on the plain button art (Cinzel has no such glyphs).
func _shape(r: Rect2, kind: String) -> void:
	var c := r.get_center()
	var k := r.size.y * 0.2
	var col := {"cross": Color(0.55, 0.7, 1.0), "circle": Color(1.0, 0.45, 0.45), "square": Color(0.95, 0.6, 0.85), "triangle": Color(0.45, 0.9, 0.75)}.get(kind, INK) as Color
	var w := maxf(1.5, r.size.y * 0.07)
	match kind:
		"cross":
			draw_line(c + Vector2(-k, -k), c + Vector2(k, k), DIM, w + 1.5)
			draw_line(c + Vector2(k, -k), c + Vector2(-k, k), DIM, w + 1.5)
			draw_line(c + Vector2(-k, -k), c + Vector2(k, k), col, w)
			draw_line(c + Vector2(k, -k), c + Vector2(-k, k), col, w)
		"circle":
			draw_arc(c, k * 1.05, 0.0, TAU, 28, DIM, w + 1.5, true)
			draw_arc(c, k * 1.05, 0.0, TAU, 28, col, w, true)
		"square":
			draw_rect(Rect2(c - Vector2(k, k) * 0.9, Vector2(k, k) * 1.8), DIM, false, w + 1.5)
			draw_rect(Rect2(c - Vector2(k, k) * 0.9, Vector2(k, k) * 1.8), col, false, w)
		_:
			var pts := PackedVector2Array([c + Vector2(0, -k * 1.1), c + Vector2(k * 1.1, k * 0.8), c + Vector2(-k * 1.1, k * 0.8), c + Vector2(0, -k * 1.1)])
			draw_polyline(pts, DIM, w + 1.5, true)
			draw_polyline(pts, col, w, true)


# --- the pad in hand -------------------------------------------------------------------------------------------

## A PlayStation face button's word -> the shape drawn for it.
const SHAPES := {"Cross": "cross", "Circle": "circle", "Square": "square", "Triangle": "triangle"}
## Words per pad family, by Godot's positional button (JOY_BUTTON_A is the bottom face button on every pad). Xbox is
## InputSetup.PAD_NAMES itself. The triggers are axes: AXES.
const FAMILY_WORDS := {
	"ps": {JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
		JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options",
		JOY_BUTTON_MISC1: "Mic"},
	"nintendo": {JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X",
		JOY_BUTTON_LEFT_SHOULDER: "L", JOY_BUTTON_RIGHT_SHOULDER: "R", JOY_BUTTON_BACK: "-", JOY_BUTTON_START: "+",
		JOY_BUTTON_MISC1: "Capture"},
}
const AXES := {"xbox": ["LT", "RT"], "ps": ["L2", "R2"], "nintendo": ["ZL", "ZR"]}
## The Xbox words a footer is written in -> the button they mean (pad_text()).
const XBOX_WORD := {"A": JOY_BUTTON_A, "B": JOY_BUTTON_B, "X": JOY_BUTTON_X, "Y": JOY_BUTTON_Y, "LB": JOY_BUTTON_LEFT_SHOULDER,
	"RB": JOY_BUTTON_RIGHT_SHOULDER, "View": JOY_BUTTON_BACK, "Menu": JOY_BUTTON_START, "Share": JOY_BUTTON_MISC1}
static var _fam_dev := -2
static var _fam_name := ""
static var _fam := "xbox"


## "xbox", "ps" or "nintendo": the family of the pad last used (Settings.pad_device; else the first connected pad). Worked out
## once for each device and name (another make of pad plugged in takes the old one's number); Xbox's words when the name says nothing.
static func pad_family() -> String:
	var d: int = Settings.pad_device
	if d < 0:
		var pads := Input.get_connected_joypads()
		d = pads[0] if not pads.is_empty() else -1
	var joy := Input.get_joy_name(d).to_lower() if d >= 0 else ""
	if d == _fam_dev and joy == _fam_name:
		return _fam
	_fam_dev = d
	_fam_name = joy
	_fam = family_of(_fam_name)
	return _fam


static func family_of(joy_name: String) -> String:
	var n := joy_name.to_lower().strip_edges()
	if n.contains("xbox") or n.contains("x-box"):
		return "xbox"
	if n == "wireless controller":            # a DualShock 4's whole name; "Xbox Wireless Controller" is not one
		return "ps"
	for w: String in ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony"]:
		if n.contains(w):
			return "ps"
	for w2: String in ["nintendo", "switch", "pro controller", "joy-con", "joycon"]:
		if n.contains(w2):
			return "nintendo"
	return "xbox"


## The pad in hand's word for a button (Xbox's when the family has no word of its own for it).
static func pad_word(button: int) -> String:
	var fam := pad_family()
	if fam == "ps" and button == JOY_BUTTON_BACK and (_fam_name.contains("dualsense") or _fam_name.contains("ps5")):
		return "Create"
	var words: Dictionary = FAMILY_WORDS.get(fam, {})
	return String(words.get(button, InputSetup.PAD_NAMES.get(button, "Button %d" % button)))


## A trigger's word for the pad in hand.
static func trigger_word(axis: int) -> String:
	var t: Array = AXES.get(pad_family(), AXES.xbox)
	return String(t[1] if axis == JOY_AXIS_TRIGGER_RIGHT else t[0])


## A footer's pad words for the pad in hand: "[B] leave   [LB] [RB] page" -> "[Circle] leave   [L1] [R1] page". Only words in
## brackets are read (a plain "A" in a sentence is left alone). Xbox pads: the text as it is.
## One pass over the bracketed words (30 Nov: word-by-word replacing swapped a Nintendo pad's A and B, and X and Y, twice,
## so "[A] select" came out as "[A]" again, the wrong button).
static func pad_text(s: String) -> String:
	if pad_family() == "xbox" or not s.contains("["):
		return s
	if _bracket_re == null:
		_bracket_re = RegEx.create_from_string("\\[([A-Za-z]+)\\]")
	var out := ""
	var at := 0
	for m in _bracket_re.search_all(s):
		var w := m.get_string(1)
		var said := w
		if XBOX_WORD.has(w):
			said = pad_word(int(XBOX_WORD[w]))
		elif w == "LT":
			said = trigger_word(JOY_AXIS_TRIGGER_LEFT)
		elif w == "RT":
			said = trigger_word(JOY_AXIS_TRIGGER_RIGHT)
		out += s.substr(at, m.get_start() - at) + "[%s]" % said
		at = m.get_end()
	return out + s.substr(at)


static var _bracket_re: RegEx


## The key a keyboard key is printed as on the player's layout (the physical key is what is bound). One namer for the game:
## InputSetup.key_name (30 Nov, UI-13: this was a second copy of it).
static func key_name(k: InputEventKey) -> String:
	return InputSetup.key_name(k)


# --- what a binding looks like -------------------------------------------------------------------------------

## [art, label] for one input event.
static func for_event(ev: InputEvent) -> Array:
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return ["mouse_l", ""]
			MOUSE_BUTTON_RIGHT:
				return ["mouse_r", ""]
			MOUSE_BUTTON_MIDDLE:
				return ["mouse_m", ""]
		return ["cap", InputSetup.event_name(ev).replace("Mouse ", "M")]
	if ev is InputEventJoypadButton:
		return _button_cap((ev as InputEventJoypadButton).button_index)
	if ev is InputEventJoypadMotion:
		var ax := (ev as InputEventJoypadMotion).axis
		if ax == JOY_AXIS_TRIGGER_LEFT or ax == JOY_AXIS_TRIGGER_RIGHT:
			return ["cap", trigger_word(ax)]
		return ["stick", "L" if ax == JOY_AXIS_LEFT_X or ax == JOY_AXIS_LEFT_Y else "R"]
	if ev is InputEventKey:
		return ["cap", key_name(ev as InputEventKey)]
	return ["cap", InputSetup.event_name(ev)]


## One pad button's cap, in the words of the pad in hand.
static func _button_cap(b: int) -> Array:
	if b == JOY_BUTTON_LEFT_STICK:
		return ["stick", "L"]
	if b == JOY_BUTTON_RIGHT_STICK:
		return ["stick", "R"]
	if b in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]:
		return ["button", pad_word(b)]
	if b in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return ["cap", String(InputSetup.PAD_NAMES.get(b, "")).replace("D-pad ", "")]
	return ["cap", pad_word(b)]


## The caps for one event of an action: a chord of the pad's menu layer is two (the hold, then the button).
static func caps_of(ev: InputEvent) -> Array:
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device == InputSetup.LAYER_DEVICE:
		var hold := hold_button()
		var out: Array = []
		if hold >= 0:
			out.append(_button_cap(hold))
		out.append(_button_cap((ev as InputEventJoypadButton).button_index))
		return out
	return [for_event(ev)]


## The pad button that holds the menu layer (Show Objective's own, View by default), -1 when it has none.
static func hold_button() -> int:
	if not InputMap.has_action(InputSetup.LAYER_HOLD):
		return -1
	for ev in InputMap.action_get_events(InputSetup.LAYER_HOLD):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != InputSetup.LAYER_DEVICE:
			return int((ev as InputEventJoypadButton).button_index)
	return -1


## The words for an event as text ("View + Y", "Square", "Shift", "D-pad up"): footers, the Controls page. The same words
## as InputSetup.event_name (30 Nov: this built them from the caps, so the Controls page named the d-pad "up" and the
## side mouse buttons "M4" while the prompts said "D-pad up" and "Mouse 4").
static func event_words(ev: InputEvent) -> String:
	return InputSetup.event_name(ev)


## The caps for an action as bound now ([[art, label], ...]); "move" and "look" are the sticks / the four keys / the mouse.
## Nothing bound on that device: no caps (the line's words stand alone) rather than a "?" or the other device's button.
static func for_action(action: String, pad := false) -> Array:
	if action == "move":
		if pad:
			return [["stick", "L"]]
		var out: Array = []
		for a: String in ["move_forward", "move_left", "move_back", "move_right"]:
			var ev := InputSetup.first_event(a, "key")
			if ev != null:
				out.append(for_event(ev))
		return out
	if action == "look":
		return [["stick", "R"]] if pad else [["mouse", ""]]
	var e := InputSetup.first_event(action, "pad" if pad else "key")
	return caps_of(e) if e != null else []


## A prompt line: the text with each {action} drawn as its caps, the words between in the body serif.
static func line(text: String, pad := false, height := 36.0, px := 23, col := INK) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var re := _re()
	var at := 0
	for m in re.search_all(text):
		_words(row, text.substr(at, m.get_start() - at), px, col)
		for c: Array in for_action(m.get_string(1), pad):
			row.add_child(make(String(c[0]), String(c[1]), height))
		at = m.get_end()
	_words(row, text.substr(at), px, col)
	return row


static func _words(row: HBoxContainer, s: String, px: int, col: Color) -> void:
	if s.strip_edges() == "":
		if s != "" and row.get_child_count() > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(px * 0.6, 0)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(gap)
		return
	var l := Label.new()
	l.text = s.strip_edges()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UIType.body())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if s.begins_with(" ") and row.get_child_count() > 0:
		var g := Control.new()
		g.custom_minimum_size = Vector2(px * (1.4 if s.begins_with("   ") else 0.25), 0)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(g)
	row.add_child(l)
	if s.ends_with(" "):
		var g2 := Control.new()
		g2.custom_minimum_size = Vector2(px * (1.4 if s.ends_with("   ") else 0.25), 0)
		g2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(g2)


static func has_tokens(text: String) -> bool:
	return _re().search(text) != null


static var _token_re: RegEx


## The {action} pattern, compiled once (30 Nov: it was compiled on every call).
static func _re() -> RegEx:
	if _token_re == null:
		_token_re = RegEx.create_from_string(TOKEN)
	return _token_re


## The same line as plain words ("{jump} Jump" -> "Space Jump"): tests, logs and the narration fallback.
static func plain(text: String, pad := false) -> String:
	var re := _re()
	var out := text
	for m in re.search_all(text):
		var names: Array[String] = []
		for c: Array in for_action(m.get_string(1), pad):
			var lbl := String(c[1])
			names.append(lbl if lbl != "" else {"mouse_l": "LMB", "mouse_r": "RMB", "mouse_m": "MMB", "mouse": "Mouse"}.get(String(c[0]), ""))
		out = out.replace(m.get_string(0), " ".join(names))
	return out.strip_edges()
