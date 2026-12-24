extends CanvasLayer
## The Journal (codex). Two things in one layer (no class_name; RealmLore adds it to the zone):
##  1. The book: the Journal key (J; a pad: View + d-pad down), or the Satchel's "Journal" button, opens it (the world
##     pauses). In a night with the character screen it is that screen's Journal tab, its pages by PAGE_IDS. Tabs: Wenna's
##     Journal (pages in order, gaps kept), Stories (the multi-part series), Writings (everything else read, grouped by
##     region), Places (regions found), Relics (what the satchel holds, with its flavour). Left: the list; right: the page.
##     Q/E or A/D (LB/RB) change tab, up/down pick, Esc / J / Tab (B) close.
##  2. The reading panel: reading an inscription (Inscription.interact -> show_reading) opens a
##     readable panel over the lower screen instead of a toast. It does not pause; it closes when
##     you walk away, read it again, get hurt, or open the book.
## Places are named and journalled by the zone discovery (core/world/realm/realm_discovery.gd, its plate discovery_banner.gd).
## (30 Nov: this layer kept its own region tracker and banner from before r33; it stood aside whenever the zone discovery
## existed, which is every night in the Realm, so it never ran: removed. The book's Map tab is gone too (MAP-23, UI-11): the
## world map (M) is the one map; ui/codex_map.gd went with it. Tab indices moved: Relics is 4.)
## Data: core/world/realm/lore/codex_store.gd (user://codex.cfg); texts: lore_db.gd.

const PageGrid := preload("res://ui/page_grid.gd")
const CharScreen := preload("res://ui/character_screen.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const LoreDB := preload("res://core/world/realm/lore_db.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const ACTION := "codex"
const TABS := [["journal", "Wenna's Journal"], ["stories", "Stories"], ["writings", "Writings"], ["places", "Places"], ["relics", "Relics"]]
const SecretState := preload("res://core/life/secrets/state.gd")
const SecretPages := preload("res://core/life/secrets/pages.gd")
const UiSound := preload("res://ui/ui_sound.gd")   ## quiet menu sounds (F)
const Foot := preload("res://ui/foot_hint.gd")
## A finished story is worth something to a fire (once each, kept in the secrets' save as
## looted "series_<id>"): grave ash, and the Ninth Company's offering shows itself (site_company).
const SERIES_REWARD := {"grave_ash": 20}
const Med := preload("res://ui/medieval_style.gd")
const TextDirector := preload("res://ui/text_director.gd")
const INK := Med.BONE
const PAPER := Med.BONE
const QUIET := Med.BONE_DIM
const EMBER := Color(1.0, 0.62, 0.3)
const READ_CLOSE_DIST := 4.5
const ROMAN := ["", "i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x", "xi", "xii"]

var _title_font: Font
var _body_font: Font
# book
var _book: Control
var hosted := false                 ## r35: a page of the character screen (it owns keys and pause)
var _head_ctl: Array[Control] = []  ## its Close link and tab strip (hidden when hosted)
const PAGE_IDS := ["journal", "stories", "writings", "places", "lore"]   ## the screen's page ids by tab (ui/character_screen.gd TABS)
var _tab := 0
var _tab_buttons: Array[Button] = []
var _list: VBoxContainer
var _list_scroll: ScrollContainer
var _counts: Label
var _p_title: Label
var _p_meta: Label
var _p_body: RichTextLabel
var _p_foot: Label
var _was_captured := false
var _first_button: Button
var _tab_hint: Label                ## "[Q] [E] page" for the device in hand (standalone only)
# reader
var _reader: PanelContainer
var _r_meta: Label
var _r_title: Label
var _r_body: RichTextLabel
var _r_foot: Label
var _r_new: Label
var _r_tw: Tween
var _r_src: Node3D
var _r_id := ""


## The night is torn down: the lore landmarks' static meshes and materials go with it.
func _exit_tree() -> void:
	for path: String in ["res://core/world/realm/lore/lore_assets.gd", "res://core/world/realm/lore/lore_kit.gd", "res://core/world/realm/lore/inscription.gd"]:
		var scr := load(path) as GDScript
		if scr:
			scr.call("release")


func _ready() -> void:
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("codex")
	CodexStore.ensure()
	_title_font = load("res://ui/fonts/Cinzel.ttf")
	var sf: Font = preload("res://ui/type.gd").body()
	_body_font = sf
	_build_reader()
	_build_book()
	Events.player_hurt.connect(func(_a: float, _f: Vector3) -> void: close_reading())
	Events.zone_entered.connect(_on_zone_entered)


# --- public -----------------------------------------------------------------------------------

func is_open() -> bool:
	return _book.visible


func open_book(tab := -1) -> void:
	if not hosted and _cs() != null:
		_cs().open_at("journal", PAGE_IDS[clampi(tab, 0, PAGE_IDS.size() - 1)] if tab >= 0 else "")
		return
	close_reading()
	var sat := get_tree().current_scene.get_node_or_null("Satchel") if get_tree().current_scene else null
	if sat and sat.has_method("is_open") and sat.call("is_open"):
		sat.call("close_menu")
	if tab >= 0:
		_tab = clampi(tab, 0, TABS.size() - 1)
	_book.visible = true
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_show_tab(_tab)


func close_book() -> void:
	if not _book.visible:
		return
	_book.visible = false
	if hosted:
		var cs := get_tree().get_first_node_in_group(&"character_screen")
		if cs:
			cs.release(self)                  # closed directly: the screen closes too and gives the night back
		return                              # a page of the character screen: it keeps the pause and the mouse
	UiSound.play(self, "back")
	get_tree().paused = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Open the reading panel for LoreDB entry `id`, read from `src` (closes when the player leaves it).
func show_reading(id: String, src: Node3D = null, fresh := false) -> void:
	if _r_id == id and _reader.visible and _reader.modulate.a > 0.5 and not fresh:
		close_reading()                    # [E] again on the same stone puts it down
		return
	var e := LoreIndex.entry(id)
	if e.is_empty():
		return
	_r_id = id
	_r_src = src
	_r_meta.text = ("%s  ·  %s" % [LoreDB.kind_name(String(e.kind)), LoreDB.place_name(String(e.region))]).to_upper()
	_r_title.text = String(e.title)
	_r_body.text = _drop(String(e.text), 54)
	var foot := ""
	var ser := String(e.get("series", ""))
	if ser != "":
		var sd: Dictionary = LoreIndex.series().get(ser, {})
		foot = "%s  ·  part %s of %d  ·  %d found" % [sd.get("title", ser), ROMAN[int(e.part)] if int(e.part) < ROMAN.size() else str(e.part), int(sd.get("count", 0)), _found_in_series(ser)]
	_r_new.visible = fresh
	if fresh:
		note_read(id)
	_r_new.text = "New in your journal" if fresh else ""
	# (30 Nov, UI audit UI-2: the foot named keyboard keys to a pad player; now the device in hand's, the pad's menu chord too)
	var jev := InputSetup.first_event(ACTION, "pad" if Settings.using_pad else "key")
	var key := KeyCap.event_words(jev) if jev != null else _key_name(ACTION, "J")
	_r_foot.text = (foot + "\n" if foot != "" else "") + "[%s] read again to close   ·   [%s] journal" % [Interactable.prompt_key(), key]
	_reader.visible = true
	if _r_tw:
		_r_tw.kill()
	_reader.modulate.a = 0.0
	_r_tw = create_tween()
	_r_tw.tween_property(_reader, "modulate:a", 1.0, 0.35)


func close_reading() -> void:
	if not _reader.visible:
		return
	_r_id = ""
	_r_src = null
	if _r_tw:
		_r_tw.kill()
	_r_tw = create_tween()
	_r_tw.tween_property(_reader, "modulate:a", 0.0, 0.3)
	_r_tw.tween_callback(func() -> void: _reader.visible = false)


## A writing was read for the first time: a finished story pays out once (and says so).
func note_read(id: String) -> void:
	var s := LoreIndex.completed_series(id, func(x: String) -> bool: return CodexStore.has_read(x))
	if s == "" or SecretState.has("looted", "series_" + s):
		return
	SecretState.mark("looted", "series_" + s)
	var parts := PackedStringArray()
	for item: String in SERIES_REWARD:
		Travel.give(item, int(SERIES_REWARD[item]), false)
		parts.append("%s x%d" % [SecretPages.item_name(item), int(SERIES_REWARD[item])])
	var sd: Dictionary = LoreIndex.series().get(s, {})
	SecretState.toast("Story complete: %s.  %s" % [String(sd.get("title", s)), ", ".join(parts)])
	SecretState.banner("a story complete", String(sd.get("title", s)))


func reading_id() -> String:
	return _r_id if _reader.visible else ""


# --- input ----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _cs() != null:
		if not _book.visible:
			return                              # the character screen opens it (the reader is the inscriptions')
		if event.is_action_pressed(ACTION) or event.is_action_pressed("toggle_settings") or event.is_action_pressed("inventory") \
				or (event is InputEventKey and ((event as InputEventKey).physical_keycode == KEY_Q or (event as InputEventKey).physical_keycode == KEY_E)) \
				or event is InputEventJoypadButton:
			return                              # its keys, its pages and the pad's B are the screen's
	elif event.is_action_pressed(ACTION):
		if _book.visible:
			close_book()
		elif not get_tree().paused or _satchel_open():
			open_book()
		get_viewport().set_input_as_handled()
		return
	if not _book.visible:
		return
	if event.is_action_pressed("toggle_settings") or event.is_action_pressed("inventory"):
		close_book()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).physical_keycode
		if kc == KEY_Q or kc == KEY_A or kc == KEY_LEFT:
			step = -1
		elif kc == KEY_E or kc == KEY_D or kc == KEY_RIGHT:
			step = 1
	elif event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_LEFT_SHOULDER:
			step = -1
		elif jb == JOY_BUTTON_RIGHT_SHOULDER:
			step = 1
		elif jb == JOY_BUTTON_B:
			close_book()
			get_viewport().set_input_as_handled()
			return
	if step != 0 and hosted and _cs() != null:
		_cs().step_page(step)                   # A / D and the arrows turn the screen's page: turned here, its strip kept the old one lit
		get_viewport().set_input_as_handled()
	elif step != 0:
		UiSound.play(self, "tab")
		_show_tab((_tab + step + TABS.size()) % TABS.size())
		get_viewport().set_input_as_handled()


func _satchel_open() -> bool:
	var sat := get_tree().current_scene.get_node_or_null("Satchel") if get_tree().current_scene else null
	return sat != null and sat.has_method("is_open") and bool(sat.call("is_open"))


var _filled := false                 ## the page was just filled: its rows are laid out by the next _process
const ROWS_NOW := 40                 ## rows of the Writings made as the page opens (more than it shows); the rest follow, ROWS_FRAME a frame:
const ROWS_FRAME := 12               ## late in the night there are some 380, and all of them at once held the page back
var _page_n := 0                     ## counts the pages shown: one still filling stops when another is


## The reading panel closes when you walk away from the stone.
func _process(_delta: float) -> void:
	if _filled:
		_filled = false
		if is_instance_valid(_first_button) and _first_button.has_focus():
			_list_scroll.ensure_control_visible(_first_button)      # (a first found row can be far down the Stories)
	if get_tree().paused or not _reader.visible or _r_id == "":
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return
	if _r_src == null or not is_instance_valid(_r_src) or _r_src.global_position.distance_to(p.global_position) > READ_CLOSE_DIST:
		close_reading()


func _on_zone_entered(title: String, _sub: String) -> void:
	if title.to_lower().contains("ossuary"):
		CodexStore.discover("ossuary")


# --- reading panel ----------------------------------------------------------------------------

func _build_reader() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_reader = PanelContainer.new()
	_reader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader.add_theme_stylebox_override("panel", Med.panel("parchment", 40))
	_reader.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_reader.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_reader.offset_left = -440
	_reader.offset_right = 440
	_reader.offset_bottom = -232
	_reader.offset_top = -232
	root.add_child(_reader)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reader.add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_r_meta = _label(head, "", TextDirector.px(16), Med.INK_DIM, _title_font)
	_r_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_r_new = _label(head, "", TextDirector.px(16), Med.INK_RED, _title_font, HORIZONTAL_ALIGNMENT_RIGHT)
	_r_title = _label(col, "", 30, Med.INK, _title_font)
	for ink_l: Label in [_r_meta, _r_new, _r_title]:
		_ink(ink_l, ink_l.get_theme_color("font_color"))
	col.add_child(Med.rule(Color(Med.INK_RED, 0.7)))
	_r_body = _body_rich(col, 25, 820.0, 6)
	_r_foot = _label(col, "", TextDirector.px(16), Med.INK_DIM, _body_font)
	_ink(_r_foot, Med.INK_DIM)
	_reader.visible = false


# --- the book -------------------------------------------------------------------------------

func _build_book() -> void:
	_book = Control.new()
	_book.set_anchors_preset(Control.PRESET_FULL_RECT)
	_book.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_book)
	var dim := ColorRect.new()
	dim.color = Med.BACKDROP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_book.add_child(dim)
	var panel := PanelContainer.new()
	panel.theme = Med.theme()
	panel.add_theme_stylebox_override("panel", _paper_box(0.97, 30))
	_book.add_child(panel)
	PageGrid.place(panel)                              # the character screen's one grid cell: the book fills it
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	col.add_child(head)
	Med.gilt(_label(head, "JOURNAL", 34, INK, _title_font), 34)
	_counts = _label(head, "", 16, QUIET, _body_font)
	_counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close := Button.new()
	close.text = "Close  [%s]" % _key_name(ACTION, "J")
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_color_override("font_color", QUIET)
	close.add_theme_font_override("font", _title_font)
	close.pressed.connect(close_book)
	head.add_child(close)
	_head_ctl.append(close)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	col.add_child(tabs)
	_head_ctl.append(tabs)
	for i in TABS.size():
		var b := Button.new()
		b.text = String(TABS[i][1]).to_upper()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", _title_font)
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_color_override("font_color", QUIET)
		b.add_theme_color_override("font_pressed_color", EMBER)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_stylebox_override("normal", _tab_box(false))
		b.add_theme_stylebox_override("hover", _tab_box(false))
		b.add_theme_stylebox_override("pressed", _tab_box(true))
		b.add_theme_stylebox_override("hover_pressed", _tab_box(true))
		var idx := i
		b.pressed.connect(func() -> void: _show_tab(idx))
		tabs.add_child(b)
		_tab_buttons.append(b)
	_tab_hint = _label(tabs, "", 16, QUIET, _body_font)        # (30 Nov: "Q / E change page" at 14 px on every device)
	_tab_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(_rule())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var well := PanelContainer.new()                   # the list sits in a recess of the leather
	well.add_theme_stylebox_override("panel", Med.inset(10))
	body.add_child(well)
	_list_scroll = ScrollContainer.new()
	_list_scroll.custom_minimum_size = Vector2(420, 300)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.follow_focus = true                   # W / S and the d-pad walk the rows: the lit one stays in view
	well.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.add_child(_list)
	var sheet := PanelContainer.new()                  # the open page: a sheet of vellum set into the leather
	sheet.add_theme_stylebox_override("panel", Med.panel("parchment", 40))
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(sheet)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_child(page)
	_p_meta = _label(page, "", TextDirector.px(16), Med.INK_DIM, _title_font)
	_p_title = _label(page, "", 32, Med.INK, _title_font)
	_p_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ink(_p_meta, Med.INK_DIM)
	_ink(_p_title, Med.INK)
	page.add_child(Med.rule(Color(Med.INK_RED, 0.7)))
	_p_body = _body_rich(page, 24, 640.0, 7)
	_p_foot = _label(page, "", 16, Med.INK_DIM, _body_font)
	_ink(_p_foot, Med.INK_DIM)
	_p_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_p_foot.custom_minimum_size = Vector2(640, 0)
	_book.visible = false


func _show_tab(i: int) -> void:
	_tab = i
	_page_n += 1
	_tab_hint.text = "   " + Foot.page()
	for j in _tab_buttons.size():
		_tab_buttons[j].button_pressed = j == i
	for c in _list.get_children():
		c.queue_free()
	_first_button = null
	_counts.text = _count_line()
	match String(TABS[i][0]):
		"journal":
			_fill_series("wenna", false)
		"stories":
			for s: String in LoreIndex.series():
				if s != "wenna":
					_fill_series(s, true)
		"writings":
			_fill_writings()
		"places":
			_fill_places()
		"relics":
			_fill_relics()
	if _first_button == null:                  # nothing found yet: the cursor starts on what is still to find, or a pad has none at all
		for c in _list.get_children():
			if c is Button and not c.is_queued_for_deletion():
				_first_button = c
				break
	if _first_button:
		_first_button.grab_focus()
		_first_button.pressed.emit()
	else:
		_page("", "", "Nothing here yet.", "")
	_list_scroll.scroll_vertical = 0
	_filled = true


func _fill_series(s: String, header: bool) -> void:
	var sd: Dictionary = LoreIndex.series().get(s, {})
	var ids := LoreIndex.series_ids(s)
	var have := _found_in_series(s)
	_head("%s   %d / %d" % [String(sd.title) if header else "Wenna's pages", have, ids.size()])
	var gone: Array[String] = []
	for id in ids:
		var e := LoreIndex.entry(id)
		var part := int(e.part)
		var num: String = ROMAN[part] if part < ROMAN.size() else str(part)
		if CodexStore.has_read(id):
			_entry("%s.  %s" % [num, String(e.title)], func() -> void: _show_lore(id))
		else:
			gone.append(id)
	if not gone.is_empty():              # parts not yet found: one calm line, not a row each
		_entry("%d %s%s still to find" % [gone.size(), "page" if s == "wenna" else "part", "" if gone.size() == 1 else "s"], func() -> void:
			_page(String(sd.title).to_upper(), "Not yet found", "", "Somewhere in %s, perhaps. %s" % [LoreDB.place_name(String(LoreIndex.entry(gone[0]).region)), String(sd.blurb)]), true)


func _fill_writings() -> void:
	var page_n := _page_n
	var made := 0
	for region: String in LoreDB.REGION_ORDER:
		var all := LoreIndex.ids_in(region)
		var got: Array[String] = []
		var total := 0
		for id in all:
			if String(LoreIndex.entry(id).get("series", "")) != "":
				continue
			total += 1
			if CodexStore.has_read(id):
				got.append(id)
		if got.is_empty():
			continue
		_head("%s   %d / %d" % [LoreDB.place_name(region), got.size(), total])
		got.sort_custom(func(a: String, b: String) -> bool: return int(CodexStore.read[a]) < int(CodexStore.read[b]))
		for id in got:
			_entry(_label_for(id), func() -> void: _show_lore(id), false, IconArt.art("lore", String(LoreIndex.entry(id).get("kind", ""))))
			made += 1
			if made >= ROWS_NOW and (made - ROWS_NOW) % ROWS_FRAME == 0:
				await get_tree().process_frame
				if page_n != _page_n or not _book.visible or not is_inside_tree():
					return


func _fill_places() -> void:
	var unknown := 0
	for region: String in LoreDB.REGION_ORDER:
		var info: Dictionary = LoreDB.PLACE_INFO[region]
		if CodexStore.discovered(region):
			_entry(String(info.name), func() -> void: _show_place(region))
		else:
			unknown += 1
	if unknown > 0:
		_entry("%d places still unwalked" % unknown, func() -> void: _page("", "Unknown", "", "Places you have not yet walked."), true)


func _fill_relics() -> void:
	var ids: Array[String] = []
	for id: String in ItemDB.ORDER:
		if Travel.count(id) > 0:
			ids.append(id)
	for id in Travel.items:
		if not ItemDB.ORDER.has(id) and Travel.count(String(id)) > 0:
			ids.append(String(id))
	for id in ids:
		var d := ItemDB.def(id)
		_entry(String(d.name), func() -> void: _show_item(id), false, IconArt.art("reward", "item"))
	if ids.is_empty():
		_head("Your satchel is empty")


func _show_lore(id: String) -> void:
	var e := LoreIndex.entry(id)
	var meta := "%s  ·  %s" % [LoreDB.kind_name(String(e.kind)), LoreDB.place_name(String(e.region))]
	var foot := ""
	var ser := String(e.get("series", ""))
	if ser != "":
		var sd: Dictionary = LoreIndex.series()[ser]
		foot = "%s, part %s of %d." % [String(sd.title), ROMAN[int(e.part)], int(sd.count)]
	_page(meta.to_upper(), String(e.title), String(e.text), foot)


func _show_place(region: String) -> void:
	var info: Dictionary = LoreDB.PLACE_INFO[region]
	var all := LoreIndex.ids_in(region)
	var got := 0
	for id in all:
		if CodexStore.has_read(id):
			got += 1
	var foot := ("Writings read here: %d of %d." % [got, all.size()]) if not all.is_empty() else ""
	_page(String(info.line).to_upper(), String(info.name), String(info.text), foot)


func _show_item(id: String) -> void:
	var d := ItemDB.def(id)
	var desc := String(d.get("desc", ""))
	var txt := String(d.get("text", ""))
	var kind := String(d.kind).capitalize()
	if String(d.kind) == "material":
		kind += "  ·  %d carried" % Travel.count(id)
	_page(kind.to_upper(), String(d.name), desc if desc != "" else txt, txt if desc != "" else "")


func _page(meta: String, title: String, body: String, foot: String) -> void:
	_p_meta.text = meta
	_p_title.text = title
	_p_body.text = _drop(body, 50)
	_p_foot.text = foot


func _head(t: String) -> void:
	var l := _label(_list, t.to_upper(), 17, Med.GILT_DEEP, _title_font)
	l.custom_minimum_size = Vector2(0, 40)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM


func _entry(t: String, on_pick: Callable, missing := false, icon: Texture2D = null) -> void:
	var b := Button.new()
	b.text = t
	IconArt.on_button(b, icon, 24.0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.flat = false
	b.clip_text = true
	b.custom_minimum_size = Vector2(400, 40)
	b.add_theme_font_override("font", _body_font)
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", QUIET.darkened(0.1) if missing else PAPER)
	b.add_theme_color_override("font_focus_color", EMBER)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_stylebox_override("normal", _row_box(false))
	b.add_theme_stylebox_override("hover", _row_box(true))
	b.add_theme_stylebox_override("focus", _row_box(true))
	b.add_theme_stylebox_override("pressed", _row_box(true))
	b.pressed.connect(on_pick)
	b.focus_entered.connect(on_pick)
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	_list.add_child(b)
	if _first_button == null and not missing:
		_first_button = b


## A list label: the entry's title, and for the many "Waystone"s and "Drowned grave"s the
## opening words too, so the list can be told apart.
func _label_for(id: String) -> String:
	var e := LoreIndex.entry(id)
	var title := String(e.title)
	if LoreIndex.titled(title) < 2:
		return title
	var words := String(e.text).split(" ", false)
	var lead := " ".join(words.slice(0, mini(5, words.size()))).trim_suffix(".").trim_suffix(",")
	return "%s:  %s..." % [title, lead]


func _count_line() -> String:
	var lore_total := LoreIndex.texts().size()
	var lore_read := 0
	for id: String in LoreIndex.texts():
		if CodexStore.has_read(id):
			lore_read += 1
	var places := 0
	for r: String in LoreDB.REGION_ORDER:
		if CodexStore.discovered(r):
			places += 1
	return "writings %d / %d    ·    places %d / %d    ·    pages %d / %d" % [lore_read, lore_total, places, LoreDB.REGION_ORDER.size(), _found_in_series("wenna"), int(LoreIndex.series().wenna.count)]


func _found_in_series(s: String) -> int:
	var n := 0
	for id in LoreIndex.series_ids(s):
		if CodexStore.has_read(id):
			n += 1
	return n


# --- little helpers ---------------------------------------------------------------------------

func _label(parent: Node, t: String, size: int, c: Color, font: Font, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func _rule() -> Control:
	return Med.rule(Color(Med.BRONZE, 0.9))


## Ink on vellum: the label loses its shadow.
func _ink(l: Control, c: Color) -> void:
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))


## A body of text as a book page: first letter a dropped capital in oxblood Cinzel.
func _body_rich(parent: Node, size: int, w: float, sep: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(w, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", _body_font)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_color_override("default_color", Med.INK)
	r.add_theme_constant_override("line_separation", sep)
	parent.add_child(r)
	return r


func _drop(t: String, cap: int) -> String:
	return Med.drop_cap(t.replace("[", "[lb]"), cap) if not t.begins_with("[lb]") else t.replace("[", "[lb]")


func _paper_box(alpha: float, margin := 24) -> StyleBoxTexture:
	return Med.panel("leather", margin + 6)


func _tab_box(on: bool) -> StyleBoxTexture:
	return Med.tab(on)


## The list row's two looks, made once (30 Nov: four new StyleBoxes for every row of every page).
func _row_box(on: bool) -> StyleBoxFlat:
	var k := 1 if on else 0
	if _row_sb[k] == null:
		_row_sb[k] = _make_row_box(on)
	return _row_sb[k]


var _row_sb: Array[StyleBoxFlat] = [null, null]


func _make_row_box(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.22, 0.09, 0.55) if on else Color(0, 0, 0, 0)
	sb.border_color = Med.GILT_DEEP
	sb.border_width_left = 3 if on else 0
	sb.content_margin_left = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func _key_name(action: String, fallback: String) -> String:
	if not InputMap.has_action(action):
		return fallback
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return KeyCap.key_name(ev as InputEventKey)      # the key the player's layout prints on it (UI-13)
	return fallback


## r35: the character screen turns its pages.
func show_tab(i: int) -> void:
	_show_tab(clampi(i, 0, TABS.size() - 1))


## r35: hosted on the character screen, its Close link and tab strip go (the screen's replace them).
func set_hosted(on: bool) -> void:
	for c in _head_ctl:
		if is_instance_valid(c):
			c.visible = not on


## r35: the one character screen (ui/character_screen.gd), when the night has one.
func _cs() -> CharScreen:
	return get_tree().get_first_node_in_group(&"character_screen") as CharScreen if is_inside_tree() else null
