extends CanvasLayer
## r35 (docs/critique/r35_full.md "Decisions, round two"): the one character screen. One key
## (inventory: Tab / I; on a pad hold View + d-pad up) opens five tabs, each with its own pages:
##   WANDERER  Gear · Charms · Relics · Staff        what you wear and carry into a fight
##   KINDLING  Embers · Spells · Loadout · Oaths · Paths · Hearth
##   PACK      trophies and materials
##   JOURNAL   Wenna's Journal · Stories · Writings · Places · Relic lore · Tasks
##   COUNT     The Count · Chronicle · Bells · Long Night (ui/tally_panel.gd; P, the camp's interact, the pause menu)
## (30 Nov, UI audit UI-11: the Count was a separate screen the "one character screen" did not host, and the Journal drew a
## second map (ui/codex_map.gd, deleted 30 Nov) beside the world map; the Count is the fifth tab now and the Journal's Map page is gone: the
## world map is the one map, M, the pad's View + Y, or the pause menu. Wanderer > Relics wears the relics; Journal > Relic lore
## reads their stories: two jobs, two names.)
## It replaces four separate screens (Satchel, Gear, the nine-tab Kindling and the Journal, plus the
## Tasks ledger) without rewriting them: each page is one of those panels, opened "hosted" (its own
## title links and tab strip hidden, the global keys left to this screen). This screen owns the pause,
## the mouse and the keys:
##   Tab / I / Esc / pad B   close            1 - 5 / pad LT RT     the five tabs
##   Q E / pad LB RB         the pages         O K J L P             jump to Gear, Kindling, Journal, Tasks, the Count
## Anything that opens one of the old panels directly (a fire's Kindling, a test) is routed here by
## the panel itself (its open_menu asks for this screen when it is not hosted). Group
## "character_screen"; built by world/main.gd. Load by path (no class_name).

const UIType := preload("res://ui/type.gd")
const MenuGate := preload("res://ui/menu_gate.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const W := preload("res://ui/gear_widgets.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const MenuZoom := preload("res://ui/menu_zoom.gd")

const Med := preload("res://ui/medieval_style.gd")
const INK := Med.BONE
const DIM := Med.BONE_DIM
const EMBER := Color(1.0, 0.62, 0.3)

## [id, title, [[page id, page title, panel, panel page], ...]]. panel: gear | growth | satchel | codex | tasks.
const TABS := [
	["wanderer", "Wanderer", [["gear", "Gear", "gear", ""], ["charms", "Charms", "growth", "charms"],
		["relics", "Relics", "growth", "relics"], ["staff", "Staff", "growth", "staff"]]],
	["kindling", "Kindling", [["embers", "Embers", "growth", "embers"], ["spells", "Spells", "growth", "spells"],
		["loadout", "Loadout", "growth", "loadout"], ["oaths", "Oaths", "growth", "oaths"],
		["paths", "Paths", "growth", "paths"], ["hearth", "Hearth", "growth", "hearth"]]],
	["pack", "Pack", [["pack", "Trophies and materials", "satchel", ""]]],
	["journal", "Journal", [["journal", "Wenna's Journal", "codex", "0"], ["stories", "Stories", "codex", "1"],
		["writings", "Writings", "codex", "2"], ["places", "Places", "codex", "3"],
		["lore", "Relic lore", "codex", "4"], ["tasks", "Tasks", "tasks", ""]]],      # (30 Nov: "4", the Journal's Map tab is gone, MAP-23)
	["count", "Count", [["count", "The Count", "tally", "0"], ["chronicle", "Chronicle", "tally", "1"],
		["bells", "Bells", "tally", "2"], ["ledger", "Long Night", "tally", "3"]]],
]
## the old keys still work: each opens (or, on its own page, closes) the screen at its page
const JUMPS := [["gear", "wanderer", "gear"], ["kindling", "kindling", ""], ["codex", "journal", ""], ["quest_log", "journal", "tasks"], ["tally", "count", ""]]
const PACK_GROUPS := ["trophy", "material"]
const BAR_Y := 14.0
const BAND_H := 134.0
const TAB_W := 214.0
const TAB_GAP := 10.0
const HINT_SIDE := 30.0                    ## the close hint's distance from the right edge

var _top := 0
var _sub: Array[int] = [0, 0, 0, 0, 0]
var _open := false
var _was_captured := false
var _was_paused := false
var _panel: Node = null                    ## the hosted panel showing now
var _root: Control
var _top_btns: Array[Button] = []
var _sub_row: HBoxContainer
var _sub_keys: Array[Control] = []         ## the Q / E badges at the strip's ends
var _top_keys: Array[Control] = []         ## the pad's trigger badges at the tabs' ends (keys: the tabs' own numbers)
var _trig := [false, false]                ## pad LT / RT held (edge detect on the axes)
var _hint: HBoxContainer                  ## how to close: a badge and a word
var _backdrop: CanvasLayer                 ## a dim under every page (layer 58): pages without their own dim


func _ready() -> void:
	layer = 63                                 # over the hosted panels (59-62), under Settings (70)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"character_screen")
	_build()
	Settings.input_device_changed.connect(func(_pad: bool) -> void: _hint_refresh())
	_root.visible = false
	set_process(false)                         # only an open screen watches for someone else closing its page
	_backdrop = CanvasLayer.new()
	_backdrop.name = "Backdrop"
	_backdrop.layer = 58                       # under the hosted panels (59-62), over the HUD
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.012, 0.006, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(dim)
	_backdrop.visible = false
	add_child(_backdrop)


func is_open() -> bool:
	return _open


## The one hint is how to close: the tabs carry their numbers and the strip its page keys (_device_labels). It names every key
## bound to inventory (Tab and I by default).
func _hint_refresh() -> void:
	if _hint == null:
		return
	for c in _hint.get_children():
		_hint.remove_child(c)
		c.queue_free()
	var names := PackedStringArray()
	for ev in InputMap.action_get_events("inventory"):
		if InputSetup.slot_of(ev) == "key":
			names.append(InputSetup.event_name(ev))
	var close_keys := " / ".join(names if not names.is_empty() else PackedStringArray(["Tab"]))
	_device_labels()
	_hint.add_child(W.badge(KeyCap.pad_word(JOY_BUTTON_B) if Settings.using_pad else close_keys, 17))
	var l := W.label("Close", 17, DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.add_child(l)
	_fit_tabs()


## The tabs share the room between the close hint and as much again on the left (they are centred): on the 1600 px canvas of the
## default window the hints were printed over the last tab and took its clicks.
func _fit_tabs() -> void:
	if _root.size.x <= 0.0 or _top_btns.is_empty():
		return
	var room := _root.size.x - 2.0 * (_hint.get_combined_minimum_size().x + HINT_SIDE + 12.0)
	for k in _top_keys:
		if k.visible:
			room -= k.get_combined_minimum_size().x + TAB_GAP
	var w := floorf(room / float(_top_btns.size()) - TAB_GAP)
	for b in _top_btns:
		b.custom_minimum_size.x = clampf(w, 150.0, TAB_W)


## Open at `top` (a tab id) and `page` (a page id). A page you were not sent to is the tab's first, not a stale
## page left from an hour ago (switching tabs while it is open keeps each tab's page).
func open_at(top: String, page := "", from_fire := false) -> void:
	if MenuGate.blocked(self):
		return                                   # hollowing: the respawn does not wait for a window
	_hint_refresh()
	var ti := _tab_index(top)
	if ti < 0:
		return
	if page == "" and not _open:
		_sub[ti] = 0
	if page != "":
		var pi := _page_index(ti, page)
		if pi >= 0:
			_sub[ti] = pi
	if not _open:
		_open = true
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		_was_paused = get_tree().paused          # opened over a shop or a conversation: leave it as it was found
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true
		_root.visible = true
		set_process(true)
		_backdrop.visible = true
		UiSound.play(self, "tab")
	_show(ti, _sub[ti], from_fire)


func close() -> void:
	if not _open:
		return
	_open = false
	_unhost()
	_root.visible = false
	set_process(false)
	_backdrop.visible = false
	get_tree().paused = _was_paused
	if _was_captured and not _was_paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSound.play(self, "back")


## A hosted page was closed directly (its own key, a test, a script) rather than through this screen:
## close the screen with it, so the night is not left paused behind an empty frame. _unhost clears
## _panel before it closes the page, so the screen's own teardown never comes back through here.
func release(panel: Node) -> void:
	if _open and panel != null and panel == _panel:
		close()


## The page showing now: [tab id, page id] (tests, hints).
func showing() -> Array:
	return [String(TABS[_top][0]), String(TABS[_top][2][_sub[_top]][0])] if _open else []


# --- pages ----------------------------------------------------------------------------------------

func _show(ti: int, pi: int, from_fire := false) -> void:
	_top = ti
	_sub[ti] = pi
	var page: Array = TABS[ti][2][pi]
	var want := _panel_node(String(page[2]))
	if want != _panel:
		_unhost()
	_panel = want
	if _panel != null:
		_panel.set("hosted", true)
		if _panel.has_method("set_hosted"):
			_panel.call("set_hosted", true)
		_open_page(String(page[2]), String(page[3]), from_fire)
		get_tree().paused = true                # a hosted panel's close (on a switch) may have unpaused
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_bar()
	MenuZoom.fit(_root)                          # Settings > Interface > Text Scale (UI-5): the band, and the page it hosts
	if _panel != null and _panel is CanvasLayer:
		MenuZoom.fit_layer(_panel)


func _open_page(kind: String, arg: String, from_fire: bool) -> void:
	match kind:
		"gear":
			if not bool(_panel.call("is_open")):
				_panel.call("open_menu")
		"growth":
			if bool(_panel.call("is_open")):
				_panel.call("show_tab_id", arg)
			else:
				_panel.call("open_menu", from_fire, arg)
		"satchel":
			_panel.set("only_groups", PACK_GROUPS)
			if bool(_panel.call("is_open")):
				_panel.call("_rebuild")
			else:
				_panel.call("open_menu")
		"codex":
			if bool(_panel.call("is_open")):
				_panel.call("show_tab", int(arg))
			else:
				_panel.call("open_book", int(arg))
		"tasks":
			if not bool(_panel.call("is_open")):
				_panel.call("open")
		"tally":
			var tp: Variant = _panel                 # ui/tally_panel.gd (no class_name)
			if tp.is_open():
				tp.show_page(int(arg))
			else:
				tp.open_hosted(int(arg))


## Close the hosted panel without letting it hand the world back (this screen keeps it paused).
func _unhost() -> void:
	if _panel == null or not is_instance_valid(_panel):
		_panel = null
		return
	var p := _panel
	_panel = null
	if bool(p.call("is_open")):
		for m: String in ["close_menu", "close_book", "close"]:
			if p.has_method(m):
				p.call(m)
				break
	p.set("hosted", false)
	if p.has_method("set_hosted"):
		p.call("set_hosted", false)
	if p.get("only_groups") != null:
		p.set("only_groups", [])
	if _open:
		get_tree().paused = true


func _panel_node(kind: String) -> Node:
	var t := get_tree()
	match kind:
		"gear":
			return t.get_first_node_in_group(&"gear_panel")
		"growth":
			return t.get_first_node_in_group(&"growth")
		"satchel":
			var cs := t.current_scene
			var s: Node = cs.get_node_or_null("Satchel") if cs else null
			if s == null:
				for n in t.root.find_children("Satchel", "CanvasLayer", true, false):
					return n
			return s
		"codex":
			return t.get_first_node_in_group(&"codex")
		"tasks":
			return t.get_first_node_in_group(&"quest_log")
		"tally":
			return t.get_first_node_in_group(&"tally_panel")
	return null


func _process(_delta: float) -> void:
	if not _open:
		return
	# someone else closed the page (its own close button, pad B in the ledger, a test): close it all
	var p: Variant = _panel                      # (a typed call, not a string call by name every frame: line note :258)
	if p == null or not is_instance_valid(p) or not bool(p.is_open()):
		_panel = null
		close()


# --- input ----------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open:
		if get_tree().paused:
			return                               # a conversation, Settings or a shop has the screen
		if event.is_action_pressed("inventory") and not event.is_echo():
			open_at(String(TABS[_top][0]))
			get_viewport().set_input_as_handled()
			return
		for j: Array in JUMPS:
			if InputMap.has_action(j[0]) and event.is_action_pressed(j[0]) and not event.is_echo():
				open_at(j[1], j[2])
				get_viewport().set_input_as_handled()
				return
		return
	if event.is_echo():
		return
	# Open, the pad's d-pad navigates (ui_*): its menu bindings (up = inventory, the others the jumps) are for
	# the closed night only, so a joypad button never closes the screen or jumps a page from in here.
	var on_pad := event is InputEventJoypadButton
	if (event.is_action_pressed("inventory") and not on_pad) or event.is_action_pressed("toggle_settings") \
			or (on_pad and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		close()
		get_viewport().set_input_as_handled()
		return
	for j: Array in JUMPS:
		if not on_pad and InputMap.has_action(j[0]) and event.is_action_pressed(j[0]):
			var here := showing()
			if here[0] == j[1] and (j[2] == "" or here[1] == j[2]):
				close()
			else:
				open_at(j[1], j[2])
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed:
		var kc := (event as InputEventKey).physical_keycode
		if kc >= KEY_1 and kc < KEY_1 + TABS.size():
			_go_top(int(kc - KEY_1))
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_Q:
			step_page(-1)
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_E:
			step_page(1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and event.pressed:
		var b := (event as InputEventJoypadButton).button_index
		if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
			step_page(-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		var k := 0 if m.axis == JOY_AXIS_TRIGGER_LEFT else (1 if m.axis == JOY_AXIS_TRIGGER_RIGHT else -1)
		if k >= 0:
			var down := m.axis_value > 0.6
			if down and not _trig[k]:
				_go_top((_top + (-1 if k == 0 else 1) + TABS.size()) % TABS.size())
			_trig[k] = down
			get_viewport().set_input_as_handled()


func _go_top(i: int) -> void:
	if i < 0 or i >= TABS.size() or (i == _top and _open):
		return
	UiSound.play(self, "tab")
	_show(i, _sub[i])


func step_page(d: int) -> void:
	var n: int = (TABS[_top][2] as Array).size()
	if n <= 1:
		return
	UiSound.play(self, "tab")
	_show(_top, (_sub[_top] + d + n) % n)


func _tab_index(id: String) -> int:
	for i in TABS.size():
		if TABS[i][0] == id:
			return i
	return -1


func _page_index(ti: int, id: String) -> int:
	var pages: Array = TABS[ti][2]
	for i in pages.size():
		if pages[i][0] == id:
			return i
	return -1


# --- the bar --------------------------------------------------------------------------------------

## A gilt lower edge for the header: a bright line with a dark one under it, a lozenge at the centre.
class Edge extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx := size.x * 0.5
		for i in 40:
			var f := absf(float(i) / 40.0 - 0.5) * 2.0
			var x0 := size.x * float(i) / 40.0
			var x1 := size.x * float(i + 1) / 40.0
			draw_line(Vector2(x0, 2), Vector2(x1, 2), Color(Med.GILT, 0.9 - 0.55 * f), 2.0)
			draw_line(Vector2(x0, 4.5), Vector2(x1, 4.5), Color(0, 0, 0, 0.6), 1.0)
		var d := 6.0
		var y := 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(cx - d - 3, y), Vector2(cx, y - d - 3), Vector2(cx + d + 3, y), Vector2(cx, y + d + 3)]), Color(0.05, 0.03, 0.02))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - d, y), Vector2(cx, y - d), Vector2(cx + d, y), Vector2(cx, y + d)]), Med.GILT)
		draw_colored_polygon(PackedVector2Array([Vector2(cx - d, y), Vector2(cx, y - d), Vector2(cx, y)]), Med.GILT.lightened(0.4))


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var band := Panel.new()
	var sb := Med.frame(4)                     # a forged iron bar along the top, rivets and all
	sb.texture_margin_left = 14
	sb.texture_margin_right = 14
	band.add_theme_stylebox_override("panel", sb)
	band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	band.offset_top = 0.0
	band.offset_bottom = BAND_H
	band.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(band)
	var edge := Edge.new()
	edge.set_anchors_preset(Control.PRESET_TOP_WIDE)
	edge.offset_top = BAND_H - 9.0
	edge.offset_bottom = BAND_H + 1.0
	_root.add_child(edge)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_WIDE)
	col.offset_top = BAR_Y
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", int(TAB_GAP))
	col.add_child(top)
	_top_row = top
	top.add_child(W.badge("LT"))
	for i in TABS.size():
		var b := _button("%d  %s" % [i + 1, String(TABS[i][1]).to_upper()], 22, Vector2(TAB_W, 48))
		var idx := i
		b.pressed.connect(func() -> void: _go_top(idx))
		top.add_child(b)
		_top_btns.append(b)
	top.add_child(W.badge("RT"))
	_top_keys = [top.get_child(0), top.get_child(-1)]
	# the second tier: a recessed strip under the tabs, centred, the page keys at its ends
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 10)
	col.add_child(strip)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", Med.inset(5))
	strip.add_child(well)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	well.add_child(inner)
	_sub_inner = inner
	inner.add_child(W.badge("Q"))
	_sub_row = HBoxContainer.new()
	_sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sub_row.add_theme_constant_override("separation", 6)
	_sub_row.custom_minimum_size = Vector2(300, 0)
	inner.add_child(_sub_row)
	inner.add_child(W.badge("E"))
	_sub_keys = [inner.get_child(0), inner.get_child(2)]
	_hint = HBoxContainer.new()
	_hint.add_theme_constant_override("separation", 6)
	_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -HINT_SIDE
	_hint.offset_top = BAR_Y + 12.0
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint)
	_root.resized.connect(_fit_tabs)
	_hint_refresh()


var _sub_inner: HBoxContainer
var _top_row: HBoxContainer


## The tab plates and the page badges in the device's words (30 Nov, UI-32 / UI-2: with a pad they still said "1  WANDERER" and
## Q and E; the pad's tabs are the triggers and its pages the bumpers).
func _device_labels() -> void:
	var pad := Settings.using_pad
	for i in _top_btns.size():
		var nm := String(TABS[i][1]).to_upper()
		_top_btns[i].text = nm if pad else "%d  %s" % [i + 1, nm]
	if _top_keys.size() == 2:
		for k in 2:
			_top_keys[k] = _swap_badge(_top_row, _top_keys[k], KeyCap.trigger_word(JOY_AXIS_TRIGGER_LEFT if k == 0 else JOY_AXIS_TRIGGER_RIGHT))
			_top_keys[k].visible = pad
	if _sub_inner == null or _sub_keys.size() != 2:
		return
	var words := [KeyCap.pad_word(JOY_BUTTON_LEFT_SHOULDER), KeyCap.pad_word(JOY_BUTTON_RIGHT_SHOULDER)] if pad else ["Q", "E"]
	for k in 2:
		_sub_keys[k] = _swap_badge(_sub_inner, _sub_keys[k], String(words[k]))


## A badge saying `word` in `old`'s place in `row`, shown as it was.
func _swap_badge(row: Control, old: Control, word: String) -> Control:
	var nb: Control = W.badge(word)
	nb.visible = old.visible
	row.add_child(nb)
	row.move_child(nb, old.get_index())
	row.remove_child(old)
	old.queue_free()
	return nb


func _refresh_bar() -> void:
	for i in _top_btns.size():
		_top_btns[i].button_pressed = i == _top
	for c in _sub_row.get_children():
		_sub_row.remove_child(c)
		c.queue_free()
	var pages: Array = TABS[_top][2]
	for k: Control in _sub_keys:
		k.visible = pages.size() > 1
	if pages.size() <= 1:                       # one page: its name stands in the strip, so the tier is never empty
		var only := W.label(String(pages[0][1]).to_upper(), 16, Med.GILT, UIType.title())
		only.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		only.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		only.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_sub_row.add_child(only)
		return
	for i in pages.size():
		var b := _button(String(pages[i][1]).to_upper(), 16, Vector2(0, 34))
		b.button_pressed = i == _sub[_top]
		var idx := i
		b.pressed.connect(func() -> void:
			if idx != _sub[_top]:
				UiSound.play(self, "tab")
				_show(_top, idx))
		_sub_row.add_child(b)


func _button(text: String, pt: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", UIType.title())
	b.add_theme_font_size_override("font_size", pt)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", Med.GILT)
	b.add_theme_color_override("font_hover_pressed_color", Med.GILT)
	Med.style_tab(b)
	return b
