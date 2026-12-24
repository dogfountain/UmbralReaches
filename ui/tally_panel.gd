extends CanvasLayer
## The Count (its key, P by default): what the night has cost, on four leather pages: the Count (left: the foes put down by kind,
## the great ones; right: the night, the vows, who knows you, and the names the fire remembers, core/story/tally.gd giving every
## hollowed thing put down a pilgrim's name, the latest four listed), the Chronicle, the Bells and the Long Night. After a camp
## the interact key opens it for six seconds (arm_after_camp()). Added by the story director. Load by path (no class_name).
## (30 Nov, UI audit UI-11: it is a tab of the one character screen now, "5 COUNT", hosted like the Journal and the Pack: its
## key, the camp's interact and the pause menu open the screen at it, and the screen owns the pause, the tabs and the pages.
## Where no character screen stands (a bare test scene) it still opens alone, pausing the night like the map.)

const Tally := preload("res://core/story/tally.gd")
const Days := preload("res://core/story/days.gd")
const PAGES := 4
const Foot := preload("res://ui/foot_hint.gd")
const QuestBook := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const Med := preload("res://ui/medieval_style.gd")
const UIType := preload("res://ui/type.gd")
const ReachState := preload("res://core/world/night/reach_state.gd")
const HorseBond := preload("res://core/world/mount/horse_bond.gd")
const Chronicle := preload("res://core/story/chronicle.gd")
const MenuGate := preload("res://ui/menu_gate.gd")
const UiSound := preload("res://ui/ui_sound.gd")

const INK := Med.BONE                  ## (30 Nov, UI-26: the shared palette, not a retyped near-copy of it)
const DIM := Med.BONE_DIM
const GILT := Med.GILT
const PAGE_TITLES := ["THE COUNT", "THE CHRONICLE", "THE BELLS", "THE LONG NIGHT"]
const MenuZoom := preload("res://ui/menu_zoom.gd")
const PageGrid := preload("res://ui/page_grid.gd")
const StickStep := preload("res://ui/stick_step.gd")
const Acts := preload("res://core/story/acts.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const SCROLL := 60                    ## px a press of up or down moves a page longer than the panel

var _open := false
var _was_captured := false
var _armed_until := 0
var _root: Control
var _left: VBoxContainer
var _right: VBoxContainer
var _scroll: ScrollContainer          ## holds the two columns: a long night (vows, a horse, races) is longer than the panel
var _opened_ms := 0
var _led_sel := 0                    ## the posting under the cursor on the Long Night page
var _page := 0                        ## 0 the Count, 1 the Chronicle, 2 the Bells, 3 the Long Night
var hosted := false                   ## shown as a page of the character screen (ui/character_screen.gd), which owns the pause and keys
var _dim: ColorRect
var _panel: PanelContainer
var _credits: Button
var _title_l: Label
var _foot_l: Label


static func arm_after_camp(tree: SceneTree) -> void:
	var p := tree.get_first_node_in_group(&"tally_panel") as CanvasLayer
	if p != null:
		p.set("_armed_until", Time.get_ticks_msec() + 6000)


func _ready() -> void:
	name = "TallyPanel"
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"tally_panel")
	StickStep.attach(self)
	_build()
	_root.visible = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.012, 0.01, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_dim = dim
	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", Med.panel("leather", 40))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(920, 700)
	panel.offset_left = -460.0
	panel.offset_right = 460.0
	panel.offset_top = -350.0
	panel.offset_bottom = 350.0
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	var title := Label.new()
	title.text = "THE COUNT"
	_title_l = title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Med.gilt(title, 34)
	col.add_child(title)
	var sub := _label("What the night has cost, and who the fire remembers", 17, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(Med.rule())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	col.add_child(_scroll)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(cols)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 3)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_left)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 3)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_right)
	col.add_child(Med.rule())
	var foot := _label("", 16, DIM)
	_foot_l = foot
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UIType.body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A sentence in a column: wrapped to it (set on one line, it pushed the panel off both sides of the screen).
func _para(text: String, size: int, color: Color) -> Label:
	var l := _label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380.0
	return l


func _head(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	Med.gilt(l, 20, GILT)
	box.add_child(l)


func _row(box: VBoxContainer, what: String, n: String, marked := false) -> void:
	var h := HBoxContainer.new()
	if marked or box == _right and _page == 3 and n != "":
		h.add_child(_row_pip(marked))
	var a := _label(what, 18, INK)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(_label(n, 18, GILT))
	box.add_child(h)


func _clear(box: VBoxContainer) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _fill() -> void:
	_clear(_left)
	_clear(_right)
	_title_l.text = PAGE_TITLES[_page]
	_credits = null
	Foot.style(_foot_l)
	_foot_l.text = "%s (%d of %d)     %s" % [Foot.page(), _page + 1, PAGES, Foot.leave("tally", "P")]
	if _page != 3:                                # (the Long Night's own keys keep the page where it stands)
		_scroll.scroll_vertical = 0
		_more_hint()
	if _page == 1:
		_fill_chronicle()
		return
	if _page == 2:
		_fill_bells()
		return
	if _page == 3:
		_fill_ledger()
		return
	var d := Tally.data()
	_head(_left, "PUT DOWN  %d" % Tally.total())
	var rows := Tally.by_kind()
	for i in mini(rows.size(), 7):
		_row(_left, Tally.kind_name(String(rows[i][0])), str(int(rows[i][1])))
	if rows.is_empty():
		_row(_left, "Nothing yet", "")
	elif rows.size() > 7:
		var rest := 0
		for i in range(7, rows.size()):
			rest += int(rows[i][1])
		_row(_left, "Others", str(rest))
	_left.add_child(Control.new())
	_head(_left, "THE GREAT ONES")
	var great: Array = Travel.bosses_slain.keys()
	if great.is_empty():
		_row(_left, "None has fallen", "")
	for g in great:
		_row(_left, String((Acts.BOSSES.get(String(g), {}) as Dictionary).get("name", Tally.kind_name(String(g)))), "fallen")
	_left.add_child(Control.new())
	_head(_right, "THE NIGHT")
	_row(_right, "Watch", str(Days.current() + 1))
	_row(_right, "Camps made", str(int(d.get("camps", 0))))
	_row(_right, "Times hollowed", str(int(d.get("falls", 0))))
	var found := RealmLayout.REGIONS.filter(func(r: Dictionary) -> bool: return CodexStore.discovered(String(r.id))).size()
	_row(_right, "Places found", "%d of %d" % [found, RealmLayout.REGIONS.size()])       # (as the map counts them)
	var spots: Variant = Travel.system_state("world_discovery").get("sub")
	_row(_right, "Spots within them", str((spots as Dictionary).size() if spots is Dictionary else 0))
	_row(_right, "Bells answered", "%d of %d" % [QuestBook.bells(), Chains.BELLS.size()])
	_row(_right, "Fires burning", str(_lit(Groups.BRAZIER)))
	_row(_right, "Lamps you lit", str(_lit(&"lamp")))
	var ride: String = String(Travel.system_state("stable").get("ride", ""))
	if ride != "":
		_row(_right, "%s, your horse" % HorseBond.name_of(ride), "%s, %d km" % [HorseBond.title(ride), roundi(HorseBond.metres(ride) / 1000.0)])
	if int(d.get("races", 0)) > 0:
		_row(_right, "Races run, won", "%d, %d" % [int(d.get("races", 0)), int(d.get("race_wins", 0))])
	_right.add_child(Control.new())
	_head(_right, "YOUR VOWS")
	var sworn := Vows.chosen()
	for v in sworn:
		_row(_right, String((Vows.DEFS[v] as Array)[2]), String((Vows.DEFS[v] as Array)[1]))
	if Vows.pending() >= 0:
		_row(_right, "A vow waits (level %d)" % int(Vows.TIERS[Vows.pending()]), "")
	elif sworn.is_empty():
		_row(_right, "None sworn. The first is at level 5.", "")
	_right.add_child(Control.new())
	_head(_right, "WHO KNOWS YOU")
	for f: String in ReachState.FACTIONS:
		var t := ReachState.tier(f)
		_row(_right, String(ReachState.FACTIONS[f].name).capitalize(), ["known", "friend", "kin"][t] if Slice.full() else "")
	_right.add_child(Control.new())
	_head(_right, "THE FIRE REMEMBERS")
	var names := Tally.latest(4)
	for n in names:
		_row(_right, String(n), "")
	if names.is_empty():
		_row(_right, "No one yet. The Bearers wait.", "")
	elif Tally.total() > names.size():
		_row(_right, "and %d more" % (Tally.total() - names.size()), "")


## A page longer than the panel says how to read on (asked once its rows are laid out).
func _more_hint() -> void:
	for i in 2:                                   # (a wrapped line knows its height a frame after its width)
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var bar := _scroll.get_v_scroll_bar()
	var more := Foot.pick("[Up] [Down] more     ", "[D-pad] more     ")
	if _open and _page != 3 and bar.max_value > bar.page + 1.0 and not _foot_l.text.begins_with(more):
		_foot_l.text = more + _foot_l.text


## The eight bells of the Founder: where each hangs, and what has been done (rung where it hangs, carried home, or not yet).
func _fill_bells() -> void:
	var got := QuestBook.bells()
	_head(_left, "THE PEAL")
	_row(_left, "Bells answered", "%d of %d" % [got, Chains.BELLS.size()])
	_row(_left, "The door needs", "one")
	_left.add_child(_para("Every bell after the first takes a hand off the Warden: three in a hundred if rung where it hangs, five if its tongue is carried to the Keg.", 16, DIM))
	_head(_right, "THE EIGHT")
	for i in Chains.BELLS.size():
		var id: String = Chains.BELLS[i]
		var pick := QuestBook.pick(id)
		var state := "rung where it hangs" if pick == "rung" else ("carried home" if pick == "carried" else ("taken up" if QuestBook.started(id) else "not yet"))
		var nm := String((Chains.QUESTS.get(id, {}) as Dictionary).get("name", id))
		_row(_right, nm, state)


## The endgame's page (core/story/long_ledger.gd): rank and marks on the left, tonight's bounties and how far each has come on the right.
func _fill_ledger() -> void:
	_head(_left, "THE LONG LEDGER")
	if not LongLedger.unlocked():
		_left.add_child(_para("The ledger is kept at the Keg and opens when the door is shut: when the Ascended Warden has fallen. After that the night does not end. It asks more, and pays.", 17, DIM))
		_head(_right, "TONIGHT'S POSTING")
		_right.add_child(_para("Nothing is posted. The door is still open.", 17, DIM))
		return
	var r := LongLedger.rank()
	var marks := LongLedger.marks()
	_row(_left, "Rank", LongLedger.rank_name())
	_row(_left, "Marks", str(marks))
	if r < LongLedger.Data.RANKS.size() - 1:
		_row(_left, "Next: %s" % String((LongLedger.Data.RANKS[r + 1] as Array)[1]), "%d marks" % int((LongLedger.Data.RANKS[r + 1] as Array)[0]))
	else:
		_row(_left, "No rank is left above you", "")
	_row(_left, "Bounties done", str(int(LongLedger.st().get("done", 0))))
	_row(_left, "Deeper Nights rung", str(LongLedger.ng()))
	_left.add_child(_para("Each Deeper Night makes the ledger ask a third more and pay a third more. Each rank pays in ember shards and adds a twentieth to every purse. A camp at a lit fire renews the posting.", 16, DIM))
	_head(_right, "TONIGHT'S POSTING")
	var list: Array = LongLedger.st().list
	if list.is_empty():
		_right.add_child(_para("Nothing is posted yet. It is written within a breath or two.", 17, DIM))
	_led_sel = clampi(_led_sel, 0, maxi(list.size() - 1, 0))
	for i in list.size():
		var b: Dictionary = list[i]
		var state := "done" if int(b.s) == 1 else ("struck" if int(b.s) == 2 else "%d of %d" % [mini(LongLedger.progress(b), int(b.n)), int(b.n)])
		_row(_right, ("Hard" if bool(b.hard) else "Plain") + " posting %d" % (i + 1), state, i == _led_sel)
	if not list.is_empty():                              # the detail of the one under the cursor (up and down, or the d-pad)
		var b: Dictionary = list[_led_sel]
		var rw := LongLedger.reward(b)
		_right.add_child(Control.new())
		_head(_right, "THE POSTING")
		_right.add_child(_para(LongLedger.text_of(b), 18, INK))
		var need := int(b.n)
		var got := mini(LongLedger.progress(b), need)
		var prog := HBoxContainer.new()                 # (30 Nov, UI-25: a drawn bar, not ASCII "[######----]")
		prog.add_theme_constant_override("separation", 12)
		var bar := _Bar.new()
		bar.t = float(got) / float(maxi(need, 1))
		bar.custom_minimum_size = Vector2(220, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prog.add_child(bar)
		prog.add_child(_label("%d of %d" % [got, need], 17, DIM))
		_right.add_child(prog)
		var st := "Done and paid." if int(b.s) == 1 else ("Struck from the ledger: you fell. Tomorrow's posting is fresh." if int(b.s) == 2 else "Pays %d grave ash and %d ember shards, %d mark%s." % [rw.x, rw.y, 2 if bool(b.hard) else 1, "s" if bool(b.hard) else ""])
		_right.add_child(_para(st + ("  Counts only if you do not fall." if String(LongLedger.Data.POOL[String(b.t)][0]) == "clean" and int(b.s) == 0 else ""), 16, DIM))
		var how := _label(Foot.pick("[Up] [Down] choose a posting", "[D-pad] choose a posting"), 16, DIM)
		Foot.style(how)
		_right.add_child(how)


## The run as it was written (core/story/chronicle.gd), newest first, in two columns.
func _fill_chronicle() -> void:
	_head(_left, "NIGHT %d" % (Days.current() + 1))
	if bool((Travel.story.get("flags", {}) as Dictionary).get("ending_card", false)):
		var cr := Button.new()
		cr.text = "Read the credits"
		Med.style_button(cr, 17, 12, 5)
		cr.pressed.connect(_read_credits)
		_left.add_child(cr)
		_credits = cr
		cr.grab_focus.call_deferred()             # (30 Nov, UI-25: nothing focused it, so a pad could not press it; A presses it now)
	var list := Chronicle.entries()
	if list.is_empty():
		_row(_left, "Nothing is written yet.", "")
		return
	_head(_right, "WHAT THE FIRE KEPT")
	var shown := 0
	for i in range(list.size() - 1, -1, -1):
		if shown >= 16:
			break
		var e: Dictionary = list[i]
		var box := _left if shown < 8 else _right
		box.add_child(_para("Watch %d.  %s" % [int(e.get("n", 1)), String(e.get("t", ""))], 17, INK))    # (30 Nov, ST-16: the one night is kept in watches, as the credits and the night panel say)
		shown += 1
	if list.size() > shown:
		_row(_right, "and %d earlier lines" % (list.size() - shown), "")


func _lit(group: StringName) -> int:
	var n := 0
	for b in get_tree().get_nodes_in_group(group):
		if b is Brazier and (b as Brazier).lit:
			n += 1
		elif b is Lamp and (b as Lamp).lit:
			n += 1
	return n


func _read_credits() -> void:
	var cs := get_tree().get_first_node_in_group(&"character_screen")
	if hosted and cs != null:
		cs.close()
	else:
		close()
	NightPanel.panel(get_tree()).show_credits.call_deferred()


## A row with a gilt pip before it when `marked` (the Long Night's cursor; B5: a painted mark, not a typed "> ").
func _row_pip(marked: bool) -> Control:
	var pip := _Pip.new()
	pip.on = marked
	pip.custom_minimum_size = Vector2(14, 14)
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pip


class _Pip extends Control:
	var on := false

	func _draw() -> void:
		if not on:
			return
		var c := size * 0.5
		draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5)]), Med.GILT)


class _Bar extends Control:
	var t := 0.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.03, 0.02, 0.012, 0.9))
		draw_rect(Rect2(Vector2(2, 2), Vector2((size.x - 4.0) * clampf(t, 0.0, 1.0), size.y - 4.0)), Med.GILT)
		draw_rect(r, Color(Med.BRONZE, 0.9), false, 1.5)


func can_open() -> bool:
	var zone := get_tree().current_scene
	if zone == null or not zone.has_meta("realm_done") or get_tree().paused or MenuGate.blocked(self):
		return false
	return zone.get_node_or_null("LoadingScreen") == null and get_tree().get_first_node_in_group(Groups.PLAYER) != null


func open() -> void:
	var cs := get_tree().get_first_node_in_group(&"character_screen")
	if not hosted and cs != null:
		if not get_tree().paused and not MenuGate.blocked(self):
			_armed_until = 0
			cs.open_at("count", "count")             # the one character screen hosts the Count (UI-11)
		return
	if _open or not can_open():
		return
	_open = true
	_opened_ms = Time.get_ticks_msec()
	_page = 0
	_armed_until = 0
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_fill()
	_root.visible = true
	UiSound.play(self, "count_open")


func close() -> void:
	if not _open:
		return
	_open = false
	_root.visible = false
	if hosted:
		return                                   # the character screen keeps the pause and the mouse
	get_tree().paused = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSound.play(self, "back")


func is_open() -> bool:
	return _open


## The character screen shows the Count as its page `page` (0-3): no pause or mouse of its own, the screen's band above it.
func open_hosted(page: int) -> void:
	hosted = true
	_open = true
	_opened_ms = Time.get_ticks_msec()
	_armed_until = 0
	layer = 60                                   # among the hosted pages (59-62), over the screen's dim (58), under its band (63)
	_dim.visible = false
	_panel.custom_minimum_size.y = 0.0           # from under the screen's tab band to its foot, as every page of it
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_top = PageGrid.TOP
	_panel.offset_bottom = -PageGrid.BOTTOM
	show_page(page)
	_root.visible = true
	MenuZoom.fit(_root)
	UiSound.play(self, "count_open")


func show_page(page: int) -> void:
	_page = clampi(page, 0, PAGES - 1)
	_fill()


## Back to standing alone (the character screen let it go).
func set_hosted(on: bool) -> void:
	hosted = on
	if not on:
		layer = 48
		_dim.visible = true
		_panel.custom_minimum_size.y = 700.0
		_panel.anchor_top = 0.5
		_panel.anchor_bottom = 0.5
		_panel.offset_top = -350.0
		_panel.offset_bottom = 350.0


func _input(event: InputEvent) -> void:
	if hosted:
		if _open:
			_page_keys(event)                    # the screen owns the tabs, the pages and the close; the ledger's cursor and the scroll are ours
		return
	if event.is_action_pressed("tally") and not event.is_echo():
		if _open:
			close()
		elif get_tree().paused:
			return                               # another menu has the night: a key being rebound to it in Settings is heard there
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	if not _open:
		if Time.get_ticks_msec() < _armed_until and event.is_action_pressed("interact") and not event.is_echo():
			open()
			get_viewport().set_input_as_handled()
		return
	if Time.get_ticks_msec() - _opened_ms < 200:
		return
	if event is InputEventKey and event.pressed and not event.is_echo() and (event.physical_keycode in [KEY_Q, KEY_E, KEY_LEFT, KEY_RIGHT]):
		_page = (_page + (PAGES - 1 if (event.physical_keycode == KEY_Q or event.physical_keycode == KEY_LEFT) else 1)) % PAGES
		_fill()
		get_viewport().set_input_as_handled()
		return
	if _page_keys(event):
		return
	if event is InputEventJoypadButton and event.pressed and ((event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]):
		var back := (event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_LEFT]
		_page = (_page + (PAGES - 1 if back else 1)) % PAGES
		_fill()
		get_viewport().set_input_as_handled()
		return
	# (30 Nov: interact no longer closes it: E is also the next page here, so with interact rebound one key did two things)
	if event.is_action_pressed("toggle_settings") \
			or (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		close()
		get_viewport().set_input_as_handled()


## Up / down (W / S, the d-pad, the stick) scroll the page; on the Long Night they move its cursor. True when the event was one of them.
func _page_keys(event: InputEvent) -> bool:
	if event is InputEventAction and event.is_pressed() and event.action in [&"ui_up", &"ui_down"]:      # (the left stick's step, ui/stick_step.gd)
		_turn(event.action == &"ui_up")
		return true
	if not ((event is InputEventKey and event.pressed and (_page != 3 or not event.is_echo()) and (event as InputEventKey).physical_keycode in [KEY_UP, KEY_DOWN, KEY_W, KEY_S]) \
			or (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN])):
		return false
	var up := (event is InputEventKey and (event as InputEventKey).physical_keycode in [KEY_UP, KEY_W]) or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_UP)
	_turn(up)
	get_viewport().set_input_as_handled()
	return true


func _turn(up: bool) -> void:
	if _page != 3:
		_scroll.scroll_vertical += -SCROLL if up else SCROLL
		return
	_led_sel = maxi(0, _led_sel + (-1 if up else 1))
	UiSound.play(self, "move")
	_fill()
