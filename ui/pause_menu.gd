extends RefCounted
## The pause menu (30 Nov, UI audit UI-3 / UI-1 / UI-20). Esc / Start in the night opened Settings, and the only way back to
## the title was to erase the save; a player with three slots had to quit the game to change one, and a pad had no way to the
## map, the Count or photo mode. Now Esc / Start opens this page of the settings menu (ui/settings_menu.gd owns the layer, the
## pause and the input; this builds the page): Resume, the World Map, the Count, Photo Mode, Settings, Save, Load (the title's
## slot list), Return to Title and Quit. The night also pauses here by itself when the window loses focus or the pad in use is
## unplugged (Settings > Interface > Pause When Unfocused; the shipped game only, as the Zone's frame cap: dev runs and the
## tests' windows are often unfocused). `host` is the menu. Load by path (no class_name).

const Med := preload("res://ui/medieval_style.gd")
const UIType := preload("res://ui/type.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const Foot := preload("res://ui/foot_hint.gd")
const QUIT_TEXT := "Quit Game"
const QUIT_ASK := "Quit the game? (it saves first)"
const QUIT_LOST := "Not saved. Quit all the same?"

var host: Variant                      ## the settings menu
var panel: PanelContainer
var _first: Button
var _map_btn: Button
var _count_btn: Button
var _photo_btn: Button
var _quit_btn: Button
var _line: Label                       ## the slot, what it holds, and when it was last saved
var _foot: Label


func build(center: Control) -> PanelContainer:
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Med.panel("leather", 40))
	panel.visible = false
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(460, 0)
	panel.add_child(col)
	var ttl: Label = host._title("THE NIGHT WAITS", 34, Med.GILT)
	Med.gilt(ttl, 34)
	col.add_child(ttl)
	_line = host._label("", Med.BONE_DIM, 17)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_line)
	col.add_child(Med.rule())
	_first = _btn(col, "Resume", func() -> void: host.close(), true)
	_map_btn = _btn(col, "World Map", func() -> void: _after_close(_open_map))
	_count_btn = _btn(col, "The Count", func() -> void: _after_close(_open_count))
	_photo_btn = _btn(col, "Photo Mode", func() -> void: _after_close(_open_photo))
	_btn(col, "Settings", func() -> void: host.show_settings())
	col.add_child(Med.rule(Med.BRONZE, false))
	_btn(col, "Save Game", _save)
	_btn(col, "Load Game", func() -> void: _to_title("continue"))
	_btn(col, "Return to Title", func() -> void: _to_title(""))
	_quit_btn = _btn(col, QUIT_TEXT, _quit)
	_foot = host._label("", Med.BONE_DIM, 16)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_foot)
	return panel


func _btn(col: VBoxContainer, text: String, on_press: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_override("font", UIType.title())
	b.add_theme_font_size_override("font_size", 21 if primary else 19)
	Med.style_button(b, 21 if primary else 19, 18, 8)
	if primary:
		b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	b.pressed.connect(func() -> void:
		UiSound.play(host, "confirm")
		on_press.call())
	col.add_child(b)
	return b


## The page is shown: what may be reached now, the slot's line, the foot, and the focus on Resume.
func present() -> void:
	var tree: SceneTree = host.get_tree()
	_map_btn.visible = tree.get_first_node_in_group(&"world_map") != null
	_count_btn.visible = tree.get_first_node_in_group(&"tally_panel") != null
	# (30 Nov: photo mode has its own pad controls now (UI-22), so it is offered to a pad player too)
	_photo_btn.visible = tree.get_first_node_in_group(&"photo_mode") != null
	_quit_btn.text = QUIT_TEXT
	refresh_foot()
	_refresh_line()
	_first.grab_focus.call_deferred()


func refresh_foot() -> void:
	if _foot == null:
		return
	_foot.text = Foot.pick("[Esc] resume      [W / S] choose      [Enter] select", "[B] resume      [D-pad] choose      [A] select")
	Foot.style(_foot)


func _refresh_line() -> void:
	var held := "not yet saved"
	var when := ""
	if FileAccess.file_exists(Travel.SAVE_PATH):      # the file's own time: fires, tasks and kills write it too, not this page alone
		held = String(Travel.night_summary().text)
		var mins := (int(Time.get_unix_time_from_system()) - int(FileAccess.get_modified_time(Travel.SAVE_PATH))) / 60
		when = "  ·  saved just now" if mins < 1 else ("  ·  saved %d min ago" % mins if mins < 60 else "  ·  saved %d h ago" % (mins / 60))
	_line.text = "Slot %d  ·  %s%s" % [Travel.slot, held, when]


func _save() -> void:
	if Travel.erased or Travel.busy():               # save_game() returns without writing in both: it said "Saved" all the same
		Events.toast.emit("Not saved: the night is busy. Try again in a moment.")
		return
	if not Travel.save_now():
		return                                        # (Travel says why)
	_refresh_line()
	Events.toast.emit("Saved to slot %d." % Travel.slot)


## The title shown; `page` "continue" opens its slot list at once (Load Game), always as a list. Return to Title saves
## first; Load Game does not (14 Dec: it saved over the very slot a player went back to load). A busy night says so.
func _to_title(page: String) -> void:
	if Travel.busy():
		Events.toast.emit("Not now: the night is busy. Try again in a moment.")
		return
	Settings.flush()
	if page != "continue" and not Travel.save_now():
		return                                        # the disk refused it, and Travel said so: Load Game and Quit still lead out
	Travel.title_page = page
	Travel.to_title()


func _quit() -> void:
	if _quit_btn.text != QUIT_TEXT:
		Settings.flush()
		Travel.leaving = true                         # before the save: in the dark between two nights only a game that is closing may write
		if not Travel.save_now() and _quit_btn.text != QUIT_LOST:
			Travel.leaving = false
			_quit_btn.text = QUIT_LOST                # a full disk: the night is lost by quitting, so it is asked once more
			return
		host.get_tree().quit()
		return
	_quit_btn.text = QUIT_ASK
	host.get_tree().create_timer(3.0, true).timeout.connect(_quit_lapse)


func _quit_lapse() -> void:
	if is_instance_valid(_quit_btn) and _quit_btn.text == QUIT_ASK:
		_quit_btn.text = QUIT_TEXT


## The pause lifts first (each of these screens pauses the night itself and asks that it is not paused already).
func _after_close(then: Callable) -> void:
	host.close()
	then.call()


func _open_map() -> void:
	var m: Variant = host.get_tree().get_first_node_in_group(&"world_map")      # ui/world_map.gd (no class_name)
	if m != null:
		m.open()


func _open_count() -> void:
	var c: Variant = host.get_tree().get_first_node_in_group(&"tally_panel")    # ui/tally_panel.gd (no class_name)
	if c != null:
		c.open()


## Photo mode answers its own key (core/story/photo_mode.gd); the press is sent as that action, so its rules (no boss fight,
## no scene) still decide.
func _open_photo() -> void:
	var e := InputEventAction.new()
	e.action = &"photo"
	e.pressed = true
	Input.parse_input_event(e)
	var u := InputEventAction.new()
	u.action = &"photo"
	u.pressed = false
	Input.parse_input_event(u)
