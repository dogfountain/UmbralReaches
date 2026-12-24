extends CanvasLayer
## The Kindling (progression system, docs/LIFE_PLAN.md): grave ash fed to a kindled fire buys
## lasting growth. [K] opens it anywhere to plan; spending, oaths and attuning need a lit brazier
## within a few metres ([E] "Tend the fire" there opens it too, and so does the brazier's own
## "Attune"). The world pauses while it is open.
##   EMBERS  Gloom capacity, Gloom drift, spell power, recovery, a third charm cord
##   SPELLS  three ranks per spell; rank III changes how the spell behaves
##   OATHS   one of two vows per tier: builds differ
##   RELICS  attune the relics' variants, and buy the rite each relic or trophy unlocks
##   CHARMS  keepsakes found in the world, worn on cords
##   STAFF   the core in the orb (forged from relic fragments, or found): changes every Rift Bolt
##   LOADOUT which four spells sit on the hotbar beside Rift Bolt (swapped at a fire), and the
##           combos the kit can make
##   PATHS   the skill tree: three Paths (Hearth, Rift, Road) bought with Remembrances (memory
##           gathered from deeds; paths_db.gd), taken anywhere, given back at Hearthward's fire
##   HEARTH  the Hearthfire (hearth_db.gd): raise it at Hearthward's fire, see the village's
##           trades it opens (Brannoc's bells waive the Ember Road's toll), comfort, Rested and meals
## Runtime and rules: core/life/progression/kindling.gd; data: upgrade_db.gd; icons: icons.gd.

const Foot := preload("res://ui/foot_hint.gd")
const DB := preload("res://core/life/progression/upgrade_db.gd")
const PageGrid := preload("res://ui/page_grid.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const HearthDB := preload("res://core/life/progression/hearth_db.gd")
const HearthRT := preload("res://core/life/progression/hearth.gd")
const Kindling := preload("res://core/life/progression/kindling.gd")
const CharScreen := preload("res://ui/character_screen.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const Icons := preload("res://core/life/progression/icons.gd")

const Med := preload("res://ui/medieval_style.gd")
const StickStep := preload("res://ui/stick_step.gd")
const HandScroll := preload("res://ui/hand_scroll.gd")
const INK := Med.BONE
const QUIET := Med.BONE_DIM
const DIM := Med.BONE_FAINT
const LILAC := Med.GILT
const EDGE := Med.BRONZE
const EMBER := Color(1.0, 0.66, 0.36)
const EMBER_HOT := Color(1.0, 0.84, 0.6)
const WARN := Color(0.95, 0.55, 0.42)
const PANEL_BG := Color(0.035, 0.02, 0.055, 0.97)
const TABS := [["embers", "Embers"], ["spells", "Spells"], ["oaths", "Oaths"], ["relics", "Relics"], ["charms", "Charms"], ["staff", "Staff"], ["loadout", "Loadout"], ["paths", "Paths"], ["hearth", "Hearth"]]
const Combo := preload("res://core/skills/combo.gd")
const SkillLance := preload("res://core/skills/skill_lance.gd")
const Tether := preload("res://core/skills/skill_tether.gd")
const Well := preload("res://core/skills/umbral_well.gd")
const Familiar := preload("res://core/skills/skill_familiar.gd")
const Storm := preload("res://core/skills/skill_storm.gd")
const Knives := preload("res://core/skills/skill_knives.gd")
const Peal := preload("res://core/skills/skill_peal.gd")
const WardSkill := preload("res://core/life/progression/skills/ward.gd")
## The combos the kit can make (Loadout page): [name, what makes it, spells it needs].
const COMBOS := [
	["KINDLED RIFT", "Ember Lance, half charged or more, bursts on a Marked foe: each Mark flares for 0.5 and the foe burns.", ["lance"]],
	["DETONATION", "Three or more Marks detonated at once: Umbral Nova, an Event Horizon, a Last Breath.", ["nova"]],
	["MAELSTROM", "Ember Lance bursts over an open Umbral Well: the well burns all it holds.", ["lance", "well"]],
	["SHATTER", "Ember Lance or Umbral Nova on a foe frozen by the Rime Core: twice the damage.", ["core_rime"]],
	["REEL", "Rift Tether III drags in a foe that already carried Marks: they burst at your feet.", ["tether"]],
	["HURL", "Rift Tether, used again as the foe lands: thrown into a wall, a fire, another foe or off an edge.", ["tether"]],
	["WRECK FIRE", "A full Ember Lance breaks crates and barrels: the wood burns, and so does a foe that stands in it.", ["lance"]],
	["SLIP LASH", "Rift Step II: the first bolt after a step is a Rift Lash.", ["step"]],
	["RIPOSTE LASH", "A strike passes through you mid-step: your next bolt is a Lash.", ["step"]],
]
const ROMAN := ["", "I", "II", "III"]
const RELIC_ROWS := ["thorn_heart", "bone_reliquary", "abbot_crown", "anchor_stone", "crown_shard", "ascension_seal",
	"kin_lamp", "slag_heart", "fog_crook", "ferry_coin", "ash_seed", "hair_rope", "mason_mark"]     # (30 Nov, EN-6: the Anchoress's and the Crown's trophies were missing)
const RELIC_FROM := {"thorn_heart": "the Thornwarden, in the Ring of Thorns", "bone_reliquary": "the Bone Abbot's charnel mound",
	"kin_lamp": "the Kin-Caller, under the Holds' oak", "slag_heart": "the Slag-Born, in the Founder's pits",
	"fog_crook": "the Fog-Shepherd, on the moor", "ferry_coin": "the Fare-Caller, at the ferry post",
	"ash_seed": "the Ash-Sower, in the Cinder Orchard", "hair_rope": "the Passing-Ringer, in the Waiting Field",
	"mason_mark": "the Bell-Hewer, at the quarry crane",
	# --- west marches ---
	"crown_shard": "the Speaking Crown, in the Fallen Hierarch's skull", "anchor_stone": "the Anchoress, on the Anchorholds' cliff",
	"abbot_crown": "the Bone Abbot, below the Ossuary", "ascension_seal": "the Ascended Warden, at the summit"}

var _title_font: Font
var _body_font: Font
var _root: Control
var hosted := false                 ## r35: a page of the character screen (it owns keys and pause)
var _tab_bar: Control
var _title_lbl: Label
var _sub_lbl: Label
var _tab := 0
var _tab_btns: Array[Button] = []
var _page_box: VBoxContainer
var _cards: Array[Card] = []
var _sel := 0
var _was_captured := false
var _ash_shown := 0.0
var _ash_label: Label
var _fire_label: Label
var _d_icon: Glyph
var _d_name: Label
var _d_kind: Label
var _d_text: Label
var _d_now: Label
var _d_extra: Label                  ## a spell's rank ladder and the combos it feeds (the detail column was empty below the stats)
var _d_extra_well: Control
var _d_lore: Label
var _d_btn: Button
var _d_why: Label
var _d_now_well: Control
var _confirm := ""                  ## a forswear waiting for a second press
var _fx_layer: Control
var _fire: Node3D
var _slot_pick := 1                 ## Loadout: the hotbar slot a picked spell goes into
var _scroll: ScrollContainer
var _d_scroll: ScrollContainer       ## the detail column's words (the reason and the button stay under it)
var _d_long := false                 ## those words are longer than the window leaves them: the foot names the scroll
var _placing := false                ## the cards were just made: they stand at (0, 0) until the containers lay them out
var _bought: Card                    ## the card whose embers fly once it is placed


const Card := preload("res://ui/growth_card.gd")
const Glyph := Card.Glyph


# --- building -----------------------------------------------------------------------------------

func _ready() -> void:
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	StickStep.attach(self)
	add_to_group("growth")
	_title_font = load("res://ui/fonts/Cinzel.ttf")
	var sf: Font = preload("res://ui/type.gd").body()
	_body_font = sf
	_build()
	_root.visible = false
	set_process(false)                         # the ash count and card flashes run only while open


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Med.BACKDROP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	# the fire's light from below
	var glow := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.42, 0.14, 0.3))
	g.set_color(1, Color(1.0, 0.3, 0.1, 0.0))
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 1.0)
	gt.fill_to = Vector2(0.5, 0.25)
	gt.width = 256
	gt.height = 128
	glow.texture = gt
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(glow)
	var center := PageGrid.cell(_root)             # the character screen's one grid cell: the window fills it
	var panel := PanelContainer.new()
	panel.theme = Med.theme()
	panel.add_theme_stylebox_override("panel", Med.panel("leather", 40))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	# header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	col.add_child(head)
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 0)
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tbox)
	_title_lbl = _label("KINDLING", 34, INK)
	Med.gilt(_title_lbl, 34)
	tbox.add_child(_title_lbl)
	var sub := _label("Ash to ember, ember to flame.", 17, QUIET, _body_font)
	tbox.add_child(sub)
	_sub_lbl = sub
	var abox := VBoxContainer.new()
	abox.alignment = BoxContainer.ALIGNMENT_END
	abox.add_theme_constant_override("separation", 0)
	head.add_child(abox)
	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_END
	arow.add_theme_constant_override("separation", 10)
	abox.add_child(arow)
	var mound := Glyph.new()
	mound.glyph = Icons.item_glyph("grave_ash")
	mound.tint = Color(0.78, 0.74, 0.7)
	mound.custom_minimum_size = Vector2(46, 46)
	arow.add_child(mound)
	_ash_label = _label("0", 34, EMBER_HOT)
	arow.add_child(_ash_label)
	var al := _label("GRAVE ASH", 16, QUIET)
	al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(al)
	_fire_label = _label("", 16, QUIET)
	_fire_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	abox.add_child(_fire_label)
	# tabs
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	col.add_child(bar)
	_tab_bar = bar
	for i in TABS.size():
		var b := Button.new()
		b.text = String(TABS[i][1]).to_upper()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(122, 36)
		b.add_theme_font_override("font", _title_font)
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", DIM)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", LILAC)
		b.add_theme_color_override("font_hover_pressed_color", LILAC)
		Med.style_tab(b)
		var idx := i
		b.pressed.connect(func() -> void:
			show_tab(idx)
			UiSound.play(self, "tab"))
		bar.add_child(b)
		_tab_btns.append(b)
	col.add_child(Med.rule())
	# body: page on the left, detail on the right
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 26)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.custom_minimum_size = Vector2(800, 320)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.7
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_page_box = VBoxContainer.new()
	_page_box.add_theme_constant_override("separation", 10)
	_page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_page_box)
	body.add_child(VSeparator.new())
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(420, 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 10)
	body.add_child(info)
	# the words scroll in what the window leaves them (the wheel, the right stick, Page Up / Down): a long spell pushed the
	# button and the foot off the bottom of a 900-row window, and the page changed height with every card
	_d_scroll = ScrollContainer.new()
	_d_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_d_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(_d_scroll)
	HandScroll.attach(_d_scroll)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 10)
	_d_scroll.add_child(words)
	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 16)
	words.add_child(irow)
	_d_icon = Glyph.new()
	_d_icon.custom_minimum_size = Vector2(104, 104)
	_d_icon.socket = true
	irow.add_child(_d_icon)
	var nbox := VBoxContainer.new()
	nbox.alignment = BoxContainer.ALIGNMENT_CENTER
	nbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	irow.add_child(nbox)
	_d_name = _label("", 26, Med.GILT)
	Med.gilt(_d_name, 26)
	_d_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_name.custom_minimum_size = Vector2(270, 0)
	nbox.add_child(_d_name)
	_d_kind = _label("", 16, QUIET)
	nbox.add_child(_d_kind)
	words.add_child(Med.rule())
	_d_text = _wrap(18, Med.BONE, _body_font)
	words.add_child(_d_text)
	_d_now = _wrap(16, Color(0.85, 0.77, 0.6), _body_font)
	var now_well := PanelContainer.new()
	now_well.add_theme_stylebox_override("panel", Med.inset(10))
	now_well.add_child(_d_now)
	_d_now_well = now_well
	words.add_child(now_well)
	_d_lore = _wrap(16, Med.BONE_DIM, _body_font)
	_d_lore.add_theme_color_override("font_color", Color(0.78, 0.7, 0.56))
	words.add_child(_d_lore)
	_d_extra = _wrap(16, Med.BONE, _body_font)
	var extra_well := PanelContainer.new()
	extra_well.add_theme_stylebox_override("panel", Med.inset(10))
	extra_well.add_child(_d_extra)
	_d_extra_well = extra_well
	words.add_child(extra_well)
	_d_why = _wrap(15, WARN, _body_font)
	info.add_child(_d_why)
	_d_btn = Button.new()
	_d_btn.custom_minimum_size = Vector2(0, 58)
	_d_btn.focus_mode = Control.FOCUS_NONE
	_d_btn.add_theme_font_override("font", _title_font)
	_d_btn.add_theme_font_size_override("font_size", 20)
	_d_btn.add_theme_color_override("font_color", EMBER_HOT)
	_d_btn.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.85))
	_d_btn.add_theme_color_override("font_disabled_color", QUIET)
	Med.style_button(_d_btn, 20, 16, 10)
	_d_btn.pressed.connect(act)
	info.add_child(_d_btn)
	# footer
	col.add_child(Med.rule(Color(Med.BRONZE, 0.6), false))
	_foot = _label("", 17, QUIET)
	_foot_refresh()
	var foot := _foot
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)
	# particles live above everything, in screen space
	_fx_layer = Control.new()
	_fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fx_layer)


func _label(t: String, size: int, c: Color, f: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	var font := f if f else _title_font
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


func _wrap(size: int, c: Color, f: Font = null) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)          # (the detail column is 420: its scrollbar and the wells' rims need the rest)
	if f:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l


# --- open / close -------------------------------------------------------------------------------

func is_open() -> bool:
	return _root.visible


func _k() -> Kindling:
	return get_tree().get_first_node_in_group("progression") as Kindling


## Open the Kindling (`tab` = "embers" | "spells" | "oaths" | "relics" | "charms" | "staff" |
## "loadout", "" keeps the last).
var _foot: Label


## The foot of the Kindling from the live labels: the four move keys, jump and kindling. The paging and leaving phrases are
## Foot's (30 Nov, UI-2: the pad's line was Xbox words on every pad, and the page keys were typed here).
func _foot_refresh() -> void:
	if _foot == null:
		return
	var move := " ".join(["move_forward", "move_left", "move_back", "move_right"].map(func(a: String) -> String: return InputSetup.live_label(a, false, "?")))
	Foot.style(_foot, 17)
	var choose := Foot.pick("[%s] choose      [%s] or click: kindle" % [move, InputSetup.live_label("jump", false, "Space")], "[D-pad] choose      [A] kindle")
	_foot.text = "%s      %s      %s%s" % [choose, Foot.page(), Foot.leave("kindling", "K"),
		Foot.pick("      [Page Down] scroll", "      [Right stick] scroll") if _d_long else ""]


func open_menu(_from_fire := false, tab := "") -> void:
	_foot_refresh()
	if _root.visible:
		return
	if not hosted and _cs() != null:
		var wanderer := tab in ["charms", "relics", "staff"]
		_cs().open_at("wanderer" if wanderer else "kindling", tab if tab != "" else ("" if not _from_fire else "embers"), _from_fire)
		return
	var k := _k()
	_fire = k.at_fire() if k else null
	for i in TABS.size():
		if TABS[i][0] == tab:
			_tab = i
	_ash_shown = float(Travel.count("grave_ash"))
	_root.visible = true
	set_process(true)
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	show_tab(_tab)
	UiSound.play(self, "tab")


func close_menu() -> void:
	if not _root.visible:
		return
	_root.visible = false
	set_process(false)
	_confirm = ""
	if hosted:
		var cs := get_tree().get_first_node_in_group(&"character_screen")
		if cs:
			cs.release(self)                  # closed directly: the screen closes too and gives the night back
		return                              # a page of the character screen: it keeps the pause, the mouse and the sting
	UiSound.play(self, "back")
	if get_tree().paused:
		get_tree().paused = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var k := _k()
	if k:
		k.celebrate()


func at_fire() -> bool:
	return _fire != null and is_instance_valid(_fire)


func _process(delta: float) -> void:
	if not _root.visible:
		return
	if not get_tree().paused:
		close_menu()                       # someone else unpaused the world (a test, a cutscene)
		return
	var ash := float(Travel.count("grave_ash"))
	if absf(_ash_shown - ash) > 0.01:
		_ash_shown = move_toward(_ash_shown, ash, maxf(1.0, absf(_ash_shown - ash)) * delta * 6.0)
	_ash_label.text = str(roundi(_ash_shown))
	if _d_scroll.get_v_scroll_bar().visible != _d_long:
		_d_long = not _d_long
		_foot_refresh()
	if _placing:
		_placing = false
		if _sel < _cards.size():
			_scroll.ensure_control_visible(_cards[_sel])
		if is_instance_valid(_bought):
			_burst(_bought)
		_bought = null
	for c in _cards:
		if c.flash > 0.0:
			c.flash = maxf(0.0, c.flash - delta * 1.6)
			c.queue_redraw()


func _input(event: InputEvent) -> void:
	if _cs() != null:
		if not _root.visible:
			return                              # the character screen opens it
		var pad := event is InputEventJoypadButton     # the d-pad moves the cursor in here: kindling / inventory are keys
		if (event.is_action_pressed("kindling") and not pad) or event.is_action_pressed("toggle_settings") or (event.is_action_pressed("inventory") and not pad) \
				or event.is_action_pressed("skill_nova") or event.is_action_pressed("interact") \
				or (event is InputEventJoypadButton and ((event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER or (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER)):
			return                              # its keys and its pages (Q / E, LB / RB) are the screen's
	elif event.is_action_pressed("kindling") and not event.is_echo():
		if _root.visible:
			close_menu()
		elif not get_tree().paused:
			open_menu()
		get_viewport().set_input_as_handled()
		return
	if not _root.visible:
		return
	if StickStep.swallows(event):
		get_viewport().set_input_as_handled()       # the left stick steps through StickStep (ui/stick_step.gd), once a push
		return
	if event.is_action_pressed("toggle_settings") or (event.is_action_pressed("inventory") and not event is InputEventJoypadButton):
		close_menu()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		step = 1
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		step = -1
	elif event.is_action_pressed("move_back") or event.is_action_pressed("ui_down"):
		step = _row_step(1)
	elif event.is_action_pressed("move_forward") or event.is_action_pressed("ui_up"):
		step = _row_step(-1)
	elif event.is_action_pressed("skill_nova") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER):
		show_tab((_tab + TABS.size() - 1) % TABS.size())
		UiSound.play(self, "tab")
	elif event.is_action_pressed("interact") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER):
		show_tab((_tab + 1) % TABS.size())
		UiSound.play(self, "tab")
	elif event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		act()
	else:
		return
	if step != 0 and not _cards.is_empty():
		var was := _sel
		_sel = clampi(_sel + step, 0, _cards.size() - 1)
		if _sel != was:
			UiSound.play(self, "move")
		_confirm = ""
		_show()
	get_viewport().set_input_as_handled()


## How far along the cards the next row up (-1) or down (1) is: to the card there most nearly above or below this one. (Counted
## in columns, Down jumped every other relic, since the bell keepers' have no rite beside them.)
func _row_step(dir: int) -> int:
	if _sel >= _cards.size():
		return 0
	var at := _cards[_sel].get_global_rect()
	var best := _sel
	var best_d := INF
	for i in _cards.size():
		var c := _cards[i].get_global_rect()
		var dy := (c.position.y - at.position.y) * float(dir)
		var d := roundf(dy) * 10000.0 + absf(c.get_center().x - at.get_center().x)      # the row first, then the column
		if dy > at.size.y * 0.5 and d < best_d:
			best_d = d
			best = i
	return best - _sel


# --- pages --------------------------------------------------------------------------------------

## r35: the character screen asks for a page by id.
func show_tab_id(id: String) -> void:
	for i in TABS.size():
		if TABS[i][0] == id:
			show_tab(i)
			return


## r35: hosted on the character screen, its own tab strip goes (the screen's pages replace it).
func set_hosted(on: bool) -> void:
	if _tab_bar:
		_tab_bar.visible = not on


func show_tab(i: int) -> void:
	_tab = i
	# r35: hosted, its Charms / Relics / Staff pages are the character screen's Wanderer tab
	var wanderer := hosted and String(TABS[i][0]) in ["charms", "relics", "staff"]
	if _title_lbl:
		_title_lbl.text = "WANDERER" if wanderer else "KINDLING"
		_sub_lbl.text = "What you carry into the dark." if wanderer else "Ash to ember, ember to flame."
	_confirm = ""
	for j in _tab_btns.size():
		_tab_btns[j].button_pressed = j == i
	_rebuild()
	_scroll.scroll_vertical = 0
	_sel = 0
	for j in _cards.size():
		if _cards[j].look == "open":
			_sel = j
			break
	_show()


func _rebuild() -> void:
	var keep_sel := _sel
	for c in _page_box.get_children():
		_page_box.remove_child(c)
		c.queue_free()
	_cards.clear()
	_placing = true
	_fire_label.text = ("At the fire. Ash may be spent here." if at_fire() else "Away from a fire: plan here, spend at a kindled brazier.")
	_fire_label.add_theme_color_override("font_color", EMBER if at_fire() else QUIET)
	match String(TABS[_tab][0]):
		"embers":
			_page_embers()
		"spells":
			_page_spells()
		"oaths":
			_page_oaths()
		"relics":
			_page_relics()
		"charms":
			_page_charms()
		"staff":
			_page_staff()
		"loadout":
			_page_loadout()
		"paths":
			_page_paths()
		"hearth":
			_page_hearth()
	_sel = clampi(keep_sel, 0, maxi(_cards.size() - 1, 0))


func _heading(t: String, note := "") -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.add_child(_label(t.to_upper(), 19, Med.GILT_DEEP))
	if note != "":
		var n := _label(note, 17, QUIET, _body_font)
		n.size_flags_vertical = Control.SIZE_SHRINK_END
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART       # it takes the room there is: one long line made the page wider than the window
		h.add_child(n)
		var gap := Control.new()                       # clear of the page's scrollbar: the note ran under it
		gap.custom_minimum_size = Vector2(26, 0)
		h.add_child(gap)
	_page_box.add_child(h)
	_page_box.add_child(Med.rule(Color(Med.BRONZE, 0.55), false))


func _card(kind: String, id: String, w: float, h: float) -> Card:
	var c := Card.new()
	c.menu = self
	c.kind = kind
	c.id = id
	c.font = _title_font
	c.custom_minimum_size = Vector2(w, h)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL      # the page's cards share the cell's width
	if kind != "head":
		_cards.append(c)
	return c


func _look_for(why: String, owned: bool) -> String:
	if owned:
		return "owned"
	if why == "" or why == "Only at a kindled fire.":
		return "open"
	if why.begins_with("Needs ") and why.contains("grave ash"):
		return "poor"
	return "locked"


func _st() -> Dictionary:
	return Travel.system_state("progression")


func _page_embers() -> void:
	_heading("The fire's warmth", "lasting, for every spell and step")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_page_box.add_child(grid)
	var k := _k()
	for e: Dictionary in DB.EMBERS:
		var id := String(e.id)
		var c := _card("ember", id, 384, 128)
		var r := DB.rank(_st(), id)
		var nx := DB.next_of(_st(), id)
		c.glyph = String(e.glyph)
		c.tint = EMBER
		c.title = String(e.name)
		c.line = String(e.per)
		c.pips = Vector2i(r, int(e.max))
		c.cost = int(nx.get("cost", 0))
		c.look = _look_for(String(k.why_not(id, true)) if k else "", nx.is_empty())
		if nx.is_empty():
			c.look = "owned"
		grid.add_child(c)


func _page_spells() -> void:
	_heading("Ranks of the spells", "each rank changes how it plays; III changes it most")
	var k := _k()
	for sp: Dictionary in DB.SPELLS:
		var id := String(sp.id)
		var r := DB.rank(_st(), id)
		var learnable := sp.has("learn")
		var known := DB.knows(_st(), id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_page_box.add_child(row)
		var head := _card("learn" if learnable and not known else "spell", id, 216, 104)
		head.small = true
		head.glyph = String(sp.glyph)
		head.tint = sp.color
		head.title = String(sp.name)
		if learnable and not known:
			var lw := String(k.why_not_learn(id, true)) if k else ""
			head.line = "Not yet learned"
			head.cost = int((sp.learn as Dictionary).get("cost", 0))          # (a rite teaches Storm and Knives: no price here)
			head.look = _look_for(lw, false)
		elif not known:
			head.line = "Not yet taught"              # r35: the story teaches it (kindling.gd teach)
		else:
			head.line = "Rank %s" % ROMAN[r] if r > 0 else "Not kindled"
		row.add_child(head)
		for i in 3:
			var c := _card("rank", id, 184, 104)
			c.compact = true
			c.sub = i + 1
			c.glyph = String(sp.glyph)
			c.tint = (sp.color as Color).lerp(EMBER, 0.25 * float(i))
			c.title = String(sp.ranks[i][0])
			c.line = ""
			c.cost = int(DB.SPELL_COST[i])
			if r > i:
				c.look = "owned"
			elif r == i and known:
				c.look = _look_for(String(k.why_not(id, true)) if k else "", false)
			else:
				c.look = "locked"
			row.add_child(c)


## STAFF: the core in the orb. The Hollow Core is always yours; two are forged, two are found.
func _page_staff() -> void:
	var cur := DB.core_of(_st())
	_heading("The staff's core", "one sits in the orb and changes every Rift Bolt; set at a fire")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_page_box.add_child(grid)
	var k := _k()
	for c: Dictionary in DB.CORES:
		var id := String(c.id)
		var have := id == "" or Travel.count(id) > 0
		var card := _card("core", id, 384, 140)
		card.glyph = String(c.glyph)
		card.tint = c.tint
		card.title = String(c.name) if have or c.has("forge") else "A lost core"
		card.line = String(c.text) if have or c.has("forge") else "Somewhere in %s." % String(DB.CORE_SPOTS.get(id, {}).get("where", "the valley"))
		if id == cur:
			card.look = "owned"
		elif have:
			card.look = "open"
		elif c.has("forge"):
			card.cost = int((c.forge as Dictionary).ash)
			card.look = _look_for(String(k.why_not_forge(id, true)) if k else "", false)
			if card.look == "locked" and Travel.count("relic_fragment") < int((c.forge as Dictionary).frag):
				card.look = "poor"
		else:
			card.look = "lost"
		grid.add_child(card)
	_heading("Relic fragments", "%d carried: the valley's hidden places hold them" % Travel.count("relic_fragment"))


## LOADOUT: the four hotbar slots beside Rift Bolt, the known spells, and the combos.
func _page_loadout() -> void:
	var st := _st()
	var lo := DB.loadout(st)
	_heading("The hotbar", "pick a slot, then a spell below (or press a slot to cycle)")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_page_box.add_child(row)
	for i in 4:
		var sp := DB.spell(String(lo[i]))
		var c := _card("slot", String(lo[i]), 188, 104)
		c.small = true
		c.sub = i + 1
		if sp.is_empty():
			# r35: a slot the story has not filled yet
			c.glyph = ""
			c.tint = Color(0.32, 0.3, 0.38)
			c.title = "Empty"
			c.line = "[%s]  not yet taught" % DB.slot_key(i + 1)
			c.look = "lost"
			row.add_child(c)
			continue
		c.glyph = String(sp.glyph)
		c.tint = sp.color
		c.title = String(sp.name)
		c.line = "[%s]" % DB.slot_key(i + 1)
		c.look = "owned" if i + 1 == _slot_pick else "open"
		row.add_child(c)
	_heading("Known spells", "Rift Bolt always holds [%s]" % InputSetup.live_label("skill_bolt", Settings.using_pad, "LMB"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_page_box.add_child(grid)
	for sp: Dictionary in DB.SPELLS:
		var id := String(sp.id)
		if id == "bolt":
			continue
		var known := DB.knows(st, id)
		var c := _card("pick", id, 188, 104)
		c.small = true
		c.glyph = String(sp.glyph)
		c.tint = sp.color
		c.title = String(sp.name)
		var at := lo.find(id)
		c.line = ("On [%s]" % DB.slot_key(at + 1)) if at >= 0 else ("Rank %s" % ROMAN[DB.rank(st, id)] if DB.rank(st, id) > 0 else ("Known" if known else ("Not yet taught" if DB.TAUGHT_LATER.has(id) else "Learn in Spells")))
		c.look = "owned" if at >= 0 else ("open" if known else "lost")
		grid.add_child(c)
	_heading("Combos", "spells that feed each other")
	for cb: Array in COMBOS:
		var h := _card("head", String(cb[0]), 784, 84)
		h.glyph = "will"
		h.tint = Color(0.9, 0.6, 1.0)
		h.title = "%s%s" % [cb[0], ("   x%d" % int(Combo.count[cb[0]])) if Combo.count.has(cb[0]) else ""]
		h.line = String(cb[1])
		var have := true
		for need: String in cb[2]:
			if need.begins_with("core_"):
				have = have and Travel.count(need) > 0
			else:
				have = have and lo.has(need)
		h.look = "open" if have else "locked"
		_page_box.add_child(h)


func _page_oaths() -> void:
	_heading("Oaths", "one of two in each tier")
	var k := _k()
	for o: Dictionary in DB.OATHS:
		var tier := int(o.tier)
		var sworn := DB.oath(_st(), tier)
		var why := String(k.why_not_oath(tier, true)) if k else ""
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_page_box.add_child(row)
		var tl := _label(ROMAN[tier], 30, EMBER if sworn != "" else QUIET)
		tl.custom_minimum_size = Vector2(54, 0)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(tl)
		for side: String in ["a", "b"]:
			if side == "b":
				var orl := _label("or", 16, DIM, _body_font)
				orl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				row.add_child(orl)
			var od: Dictionary = o[side]
			var c := _card("oath", String(od.id), 336, 166)
			c.sub = tier
			c.pick = side
			c.glyph = String(od.glyph)
			c.tint = Color(0.78, 0.64, 1.0) if side == "a" else Color(1.0, 0.62, 0.42)
			c.title = String(od.name)
			c.line = String(od.text)
			c.cost = int(o.cost)
			if sworn == side:
				c.look = "owned"
			elif sworn != "":
				c.look = "forsworn"
			else:
				c.look = _look_for(why, false)
			row.add_child(c)


func _page_relics() -> void:
	_heading("Relics and their rites", "attune at a fire; each unlocks a rite")
	var k := _k()
	for item: String in RELIC_ROWS:
		var d := ItemDB.def(item)
		var have := Travel.count(item) > 0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_page_box.add_child(row)
		var c := _card("relic", item, 384, 140)
		c.glyph = Icons.item_glyph(item)
		c.tint = d.tint
		c.title = String(d.name) if have else "Unclaimed"
		var rid := String(d.get("relic", ""))
		if have and rid != "" and Travel.relics.has(rid):
			var v := StringName(Travel.relics[rid])
			c.line = "Attuned: %s" % Reliquary.label(v) if v != &"" else "Quiet: the spell as you learned it."
			c.look = "open"
		elif have:
			c.line = "A seal shard. Its rite is beside it." if item == "abbot_crown" else "A great one's trophy. Its rite is beside it."
			c.look = "owned"
		else:
			c.line = "From %s." % RELIC_FROM.get(item, "?")
			c.look = "lost"
		row.add_child(c)
		var rite: Dictionary = {}
		for r: Dictionary in DB.RITES:
			if String(r.needs) == item:
				rite = r
		if rite.is_empty():
			continue
		var rc := _card("rite", String(rite.id), 384, 140)
		rc.glyph = String(rite.glyph)
		rc.tint = (d.tint as Color).lerp(EMBER, 0.3)
		rc.title = String(rite.name)
		rc.line = String(rite.text)
		rc.cost = int(rite.cost)
		var owned := DB.rank(_st(), String(rite.id)) > 0
		rc.look = _look_for(String(k.why_not(String(rite.id), true)) if k else "", owned)
		row.add_child(rc)


func _page_charms() -> void:
	var w := DB.worn(_st())
	_heading("Charms", "cords worn: %d of %d" % [w.size(), DB.slots(_st())])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_page_box.add_child(grid)
	for id: String in DB.CHARM_SPOTS.keys() + DB.ELITE_CHARMS.keys() + DB.QUEST_CHARMS.keys():
		var d := ItemDB.def(id)
		var have := Travel.count(id) > 0
		var c := _card("charm", id, 384, 120)
		c.glyph = Icons.item_glyph(id)
		c.tint = d.tint
		if have:
			c.title = String(d.name)
			c.line = String(d.text).split("Worn: ")[-1]          # the effect, not the bounty's line
			c.look = "owned" if w.has(id) else "open"
		else:
			c.title = "Lost" if DB.CHARM_SPOTS.has(id) else ("Given up" if DB.quest_charm_lost(id) else ("Not yet earned" if DB.QUEST_CHARMS.has(id) else "Unclaimed bounty"))
			c.line = ("Somewhere in %s." % DB.CHARM_SPOTS[id].where) if DB.CHARM_SPOTS.has(id) else ("%s." % DB.quest_charm_line(id) if DB.QUEST_CHARMS.has(id) else "%s." % DB.ELITE_CHARMS[id].trim_prefix("Bounty: "))
			c.look = "lost"
		grid.add_child(c)


# --- the Paths and the Hearthfire (paths_db.gd, hearth_db.gd, hearth.gd) --------------------------

func _h() -> HearthRT:
	return get_tree().get_first_node_in_group("hearth") as HearthRT


func at_home_fire() -> bool:
	return at_fire() and HearthRT.is_home_fire(_fire)


## The rested XP the fire holds for the wanderer.
func st_rested() -> int:
	return int(_st().get("rested_xp", 0))


## PATHS: three columns, one per Path, read top to bottom; a step needs the one above it.
func _page_paths() -> void:
	var st := _st()
	var h := _h()
	var lv := PathsDB.level_of(int(st.get("memory", 0)))
	var free := PathsDB.free_pts(st, Travel.bosses_slain.size())
	# r33 progression: the level reads as a level, with rested XP (level.gd)
	var rested := int(st.get("rested_xp", 0))
	_heading("Level %d  ·  %d Path point%s to spend" % [int(lv.level), maxi(free, 0), "" if free == 1 else "s"],
		"As high as it goes." if int(lv.level) >= PathsDB.MAX_LEVEL else "XP %d / %d to the next%s  ·  kills, tasks, fires, seals and new places bring it back" % [int(lv.into), int(lv.need),
			("  ·  rested: +%d (kills give double)" % rested) if rested > 0 else ""])
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_page_box.add_child(grid)
	for pa: Dictionary in PathsDB.PATHS:
		var hd := _card("head", String(pa.id), 258, 70)
		hd.glyph = String(pa.glyph)
		hd.tint = pa.tint
		hd.title = String(pa.name).to_upper()
		hd.line = "%d of %d remembered" % [_taken_on(String(pa.id)), PathsDB.on_path(String(pa.id)).size()]
		hd.look = "open"
		grid.add_child(hd)
	var cols: Array = []
	for pa: Dictionary in PathsDB.PATHS:
		cols.append(PathsDB.on_path(String(pa.id)))
	for d in 8:
		for ci in cols.size():
			var list: Array = cols[ci]
			if d >= list.size():
				grid.add_child(Control.new())
				continue
			var n: Dictionary = list[d]
			var c := _card("path", String(n.id), 258, 132)
			c.small = true
			c.glyph = String(n.glyph)
			c.tint = (PathsDB.PATHS[ci].tint as Color)
			c.title = String(n.name)
			c.line = String(n.text)
			c.cost = int(n.cost)
			c.unit = "PT" if int(n.cost) == 1 else "PTS"
			var why := String(h.why_not_path(String(n.id))) if h else "?"
			if PathsDB.has(st, String(n.id)):
				c.look = "owned"
			elif why == "":
				c.look = "open"
			elif why.begins_with("Needs "):
				c.look = "poor"
			else:
				c.look = "locked"
			grid.add_child(c)
	_heading("Unremember", "give every step back at Hearthward's fire, for ash")
	var u := _card("unremember", "", 784, 70)
	u.glyph = "hollow"
	u.tint = QUIET
	u.title = "Unremember"
	u.line = "Every Path step comes back to be spent again. The ash does not (%d a step)." % HearthDB.UNREMEMBER_PER
	u.cost = int(h.unremember_cost()) if h else 0
	u.look = _look_for(String(h.why_not_unremember(at_home_fire())) if h else "?", false)
	_page_box.add_child(u)


func _taken_on(path_id: String) -> int:
	var n := 0
	for nd: Dictionary in PathsDB.on_path(path_id):
		if PathsDB.has(_st(), String(nd.id)):
			n += 1
	return n


## HEARTH: the Hearthfire's tier, the trades it opens, comfort, Rested and meals, the bells.
func _page_hearth() -> void:
	var h := _h()
	if h == null:
		_heading("The Hearthfire", "no fire here")
		return
	var hs: Dictionary = h.hs()
	var t := HearthDB.tier(hs)
	_heading("The Hearthfire  ·  %s" % String(HearthDB.TIERS[t].name), "Hearthward's own fire, on the green")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_page_box.add_child(row)
	var now := _card("head", "now", 384, 124)
	now.glyph = "hearth"
	now.tint = EMBER
	now.title = "%s  ·  %s" % [["BANKED", "I", "II", "III", "IV"][t], String(HearthDB.TIERS[t].name)] if t > 0 else "BANKED"
	now.line = "Fires reach +%.1f m  ·  +%d Gloom held (at most +%d)  ·  comfort %d" % [HearthDB.reach(hs, float(DB.live.get("reach_add", 0.0))), roundi(float(DB.live.get("gloom_add", 0.0))), roundi(Kindling.GLOOM_ADD_CAP), int(h.comfort())]
	now.look = "owned"
	row.add_child(now)
	var up := _card("hearth", "raise", 384, 124)
	up.glyph = "hearth"
	up.tint = EMBER_HOT
	if t >= HearthDB.TIERS.size() - 1:
		up.title = "Burning as high as it will"
		up.line = String(HearthDB.TIERS[t].text)
		up.look = "owned"
	else:
		var nx: Dictionary = HearthDB.TIERS[t + 1]
		up.title = "Raise it: %s" % String(nx.name)
		up.line = "Needs %s%s." % [String(nx.need_text), (", %d relic fragment%s" % [int(nx.frag), "" if int(nx.frag) == 1 else "s"]) if int(nx.frag) > 0 else ""]
		up.cost = int(nx.ash)
		up.look = _look_for(String(h.why_not_raise(at_home_fire())).replace("Only at Hearthward's fire, on the green.", "Only at a kindled fire."), false)
	row.add_child(up)
	_heading("Hearthward's trades", "they open as the fire grows")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_page_box.add_child(grid)
	for id: String in ["smith", "herbs", "bells", "beacon"]:
		var sv: Dictionary = HearthDB.SERVICES[id]
		var c := _card("service", id, 384, 112)
		c.glyph = Icons.art_glyph("hearth", "svc_" + id, String(sv.glyph))
		c.tint = Color(1.0, 0.78, 0.5)
		c.title = String(sv.name)
		var why := String(h.service_why(id))
		c.line = String(sv.text) if why == "" else why
		if id == "bells" and why == "" and not HearthDB.bells_hung(hs):
			c.cost = HearthRT.BELLS_PRICE
			c.look = _look_for(String(h.why_not_bells()), false)
		else:
			c.look = "owned" if why == "" else "locked"
		grid.add_child(c)
	_heading("Rest and food", "Rested: come home from the dark to the green's fire or the Keg")
	var r := float(hs.get("rested", 0.0))
	var rc := _card("head", "rested", 784, 66)
	rc.glyph = Icons.art_glyph("hearth", "rest", "candle")
	rc.tint = Color(1.0, 0.85, 0.6)
	rc.title = ("RESTED  ·  %s left" % HearthDB.fmt_secs(r)) if r > 0.0 else "NOT RESTED"
	rc.line = "Comfort %d: a full rest lasts %s. Gloom gathers 12%% slower and spells recover 4%% sooner while it lasts." % [int(h.comfort()), HearthDB.fmt_secs(float(h.rest_full()))]
	rc.look = "owned" if r > 0.0 else "locked"
	_page_box.add_child(rc)
	var meals := HearthDB.meals(hs)
	var mc := _card("head", "meals", 784, 66)
	mc.glyph = Icons.art_glyph("hearth", "bread", "heart")
	mc.tint = Color(1.0, 0.7, 0.5)
	var eaten: Array[String] = []
	for kind: String in meals:
		var e: Dictionary = meals[kind]
		eaten.append("%s (%s)" % [String(HearthDB.meal(String(e.id)).get("name", "?")), HearthDB.fmt_secs(float(e.left))])
	mc.title = "MEALS  ·  %d OF %d" % [meals.size(), int(h.belly())]
	mc.line = ", ".join(eaten) if not eaten.is_empty() else "Nothing eaten. The Keg's slate has bread, stew and mulled ale; Bet Reed's garden, better."
	mc.look = "owned" if not eaten.is_empty() else "locked"
	_page_box.add_child(mc)
	_heading("The tithe", "the pale stretch at any kindled fire; the night-ward at the green")
	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 12)
	tg.add_theme_constant_override("v_separation", 12)
	_page_box.add_child(tg)
	var hrt := h as HearthRT
	for td: Dictionary in HearthDB.TITHES:
		var tc := _card("tithe", String(td.id), 384, 96)
		tc.glyph = Icons.art_glyph("hearth", String(td.id), String(td.glyph))
		tc.tint = Color(1.0, 0.78, 0.5)
		tc.title = String(td.name)
		var twhy := hrt.why_not_tithe(String(td.id), at_home_fire())
		var held := String(td.id) == "ward" and hrt.ward_active()
		tc.line = "Held until the night turns." if held else ("Rested XP: %d held." % int(st_rested()) if String(td.id) == "rest" else "Until the night turns (your next camp).")
		tc.cost = int(td.price)
		tc.look = "owned" if held else _look_for(twhy.replace("Only at Hearthward's fire, on the green.", "Only at a kindled fire."), false)
		tg.add_child(tc)


# --- selection and detail -----------------------------------------------------------------------

func hover_card(c: Card) -> void:
	var i := _cards.find(c)
	if i >= 0 and i != _sel:
		_sel = i
		_confirm = ""
		_show()


func click_card(c: Card) -> void:
	var i := _cards.find(c)
	if i < 0:
		return
	if i == _sel:
		act()
	else:
		_sel = i
		_confirm = ""
		_show()


## The rank ladder of a spell (what each kindling changes, the ones already kindled marked) and the combos it takes part in.
func _spell_extra(id: String) -> String:
	var sp := DB.spell(id)
	var ranks: Array = sp.get("ranks", [])
	if ranks.is_empty():
		return ""
	var r := DB.rank(_st(), id)
	var lines: PackedStringArray = ["RANKS"]
	for i in ranks.size():
		lines.append("%s  %s%s: %s" % [ROMAN[i + 1], String((ranks[i] as Array)[0]), " (kindled)" if i < r else "", String((ranks[i] as Array)[1])])
	var mates := PackedStringArray()
	for cb: Array in COMBOS:
		if (cb[2] as Array).has(id):
			mates.append(String(cb[0]).capitalize())
	if not mates.is_empty():
		lines.append("")
		lines.append("FEEDS  " + ", ".join(mates))
	return "\n".join(lines)


func _show() -> void:
	for i in _cards.size():
		_cards[i].selected = i == _sel
		_cards[i].queue_redraw()
	if _cards.is_empty():
		return
	var c := _cards[_sel]
	var k := _k()
	var st := _st()
	_d_icon.glyph = c.glyph
	_d_icon.tint = c.tint
	_d_icon.lit = c.look == "owned"
	_d_icon.queue_redraw()
	_d_lore.text = ""
	_d_now.text = ""
	_d_extra.text = ""
	var why := ""
	var verb := ""
	match c.kind:
		"ember":
			var e := DB.ember(c.id)
			var r := DB.rank(st, c.id)
			_d_name.text = String(e.name)
			_d_kind.text = "EMBER  ·  RANK %d OF %d" % [r, int(e.max)]
			var gives := {"warmth": {"gloom_add": 15.0}, "banked": {"dark_mult": 0.88}}.get(c.id, {}) as Dictionary
			_d_text.text = "Each rank: %s" % e.per + (HearthDB.past_height(gives, DB.live) if r < int(e.max) else "")
			_d_now.text = "Now: %s%s" % [_ember_value(c.id, r), ("" if r >= int(e.max) else "      Next: %s" % _ember_value(c.id, r + 1))]
			_d_lore.text = String(e.lore)
			why = String(k.why_not(c.id, at_fire()))
			verb = "KINDLE  ·  %d ASH%s" % [c.cost, _frag_tail(c.id)]
		"rank":
			var s := DB.spell(c.id)
			var r := DB.rank(st, c.id)
			var rk: Array = s.ranks[c.sub - 1]
			_d_name.text = "%s · %s" % [s.name, rk[0]]
			_d_kind.text = "SPELL  ·  RANK %s%s" % [ROMAN[c.sub], "  ·  CHANGES THE SPELL" if c.sub == 3 else ""]
			_d_text.text = String(rk[1])
			var parts: Array[String] = []
			for i in r:
				parts.append("%s %s" % [ROMAN[i + 1], s.ranks[i][0]])
			_d_now.text = ("Kindled: " + ", ".join(parts)) if r > 0 else "Nothing kindled in %s yet." % s.name
			_d_now.text += "\nNow: %s\nWith %s: %s" % [_stats(c.id, r), ROMAN[c.sub], _stats(c.id, maxi(r, c.sub))]
			if DB.learnable(c.id) and not DB.knows(st, c.id):
				why = "Learn %s first." % s.name
			elif r >= c.sub:
				why = "Kindled."
			elif r < c.sub - 1:
				why = "Kindle rank %s first." % ROMAN[c.sub - 1]
			else:
				why = String(k.why_not(c.id, at_fire()))
			verb = "KINDLE  ·  %d ASH%s" % [c.cost, _frag_tail(c.id)]
		"spell", "learn":
			var sp := DB.spell(c.id)
			var r := DB.rank(st, c.id)
			var known := DB.knows(st, c.id)
			_d_name.text = String(sp.name)
			_d_kind.text = ("SPELL  ·  RANK %s" % (ROMAN[r] if r > 0 else "-")) if known else "SPELL  ·  NOT YET LEARNED"
			_d_text.text = String(sp.get("text", _stock_text(c.id)))
			_d_now.text = "Now: %s" % _stats(c.id, r) if known else "Learned: %s" % _stats(c.id, 0)
			_d_lore.text = String(sp.get("lore", ""))
			if not known:
				why = String(k.why_not_learn(c.id, at_fire()))
				verb = ("LEARN  ·  %d ASH" % int((sp.learn as Dictionary).cost)) if (sp.learn as Dictionary).has("cost") else ""
			elif r < 3:
				why = String(k.why_not(c.id, at_fire()))
				verb = "KINDLE %s  ·  %d ASH%s" % [ROMAN[r + 1], int(DB.SPELL_COST[r]), _frag_tail(c.id)]
			else:
				why = "Every rank kindled."
		"core":
			var co := DB.core(c.id)
			var have := c.id == "" or Travel.count(c.id) > 0
			_d_name.text = String(co.name) if have or co.has("forge") else "A lost core"
			_d_kind.text = "STAFF CORE  ·  %s" % ("IN THE ORB" if DB.core_of(st) == c.id else ("YOURS" if have else ("FORGED AT A FIRE" if co.has("forge") else "FOUND IN THE VALLEY")))
			_d_text.text = String(co.text)
			_d_lore.text = String(co.lore)
			if co.has("forge") and not have:
				_d_now.text = "Forging takes %d relic fragments (you carry %d) and %d grave ash." % [int(co.forge.frag), Travel.count("relic_fragment"), int(co.forge.ash)]
				why = String(k.why_not_forge(c.id, at_fire()))
				verb = "FORGE  ·  %d FRAGMENTS, %d ASH" % [int(co.forge.frag), int(co.forge.ash)]
			elif not have:
				_d_now.text = "It lies in %s." % String(DB.CORE_SPOTS.get(c.id, {}).get("where", "the valley"))
				why = "Not found yet."
			elif DB.core_of(st) == c.id:
				why = "In the orb."
			else:
				why = "" if at_fire() else "Only at a kindled fire."
				verb = "SET IN THE ORB"
		"slot":
			var sp := DB.spell(c.id)
			if sp.is_empty():
				# r35: a slot the story has not filled yet
				_d_name.text = "[%s]  Empty" % DB.slot_key(c.sub)
				_d_kind.text = "HOTBAR SLOT %d" % (c.sub + 1)
				_d_text.text = "Nothing is taught for this slot yet. The Keep, your first kill, your first seal and your first great one each teach a spell."
			else:
				_d_name.text = "[%s]  %s" % [DB.slot_key(c.sub), sp.name]
				_d_kind.text = "HOTBAR SLOT %d" % (c.sub + 1)
				_d_text.text = String(sp.get("text", _stock_text(c.id)))
				_d_now.text = "Now: %s" % _stats(c.id, DB.rank(st, c.id))
				_d_extra.text = _spell_extra(String(sp.id))
			if c.sub == _slot_pick:
				_d_lore.text = "Choose a spell below to put it here, or press again to cycle what is known."
				why = "" if at_fire() else "Only at a kindled fire."
				verb = "NEXT SPELL"
			else:
				_d_lore.text = "Pick this slot, then a spell below to put in it."
				verb = "PICK THIS SLOT"
		"pick":
			var sp := DB.spell(c.id)
			var lo := DB.loadout(st)
			_d_name.text = String(sp.name)
			_d_kind.text = "SPELL  ·  %s" % (("ON [%s]" % DB.slot_key(lo.find(c.id) + 1)) if lo.has(c.id) else ("KNOWN" if DB.knows(st, c.id) else ("NOT YET TAUGHT" if DB.TAUGHT_LATER.has(c.id) else "NOT YET LEARNED")))
			_d_text.text = String(sp.get("text", _stock_text(c.id)))
			_d_now.text = "Now: %s" % _stats(c.id, DB.rank(st, c.id))
			_d_extra.text = _spell_extra(c.id)
			if not DB.knows(st, c.id):
				why = "Not yet taught." if DB.TAUGHT_LATER.has(c.id) else "Learn it first (Spells)."
			elif lo.find(c.id) == _slot_pick - 1:
				why = "Already on [%s]." % DB.slot_key(_slot_pick)
			else:
				why = "" if at_fire() else "Only at a kindled fire."
				verb = "PUT ON [%s]%s" % [DB.slot_key(_slot_pick), ("  (TRADES WITH %s)" % String(DB.spell(String(lo[_slot_pick - 1])).name).to_upper()) if lo.has(c.id) else ""]
		"oath":
			var o := DB.oath_tier(c.sub)
			var od: Dictionary = o[c.pick]
			var sworn := DB.oath(st, c.sub)
			_d_name.text = String(od.name)
			_d_kind.text = "OATH  ·  TIER %s  ·  ONE OF TWO" % ROMAN[c.sub]
			_d_text.text = String(od.text)
			_d_lore.text = String(od.lore)
			var other: Dictionary = o["b" if c.pick == "a" else "a"]
			_d_now.text = "Swearing it forswears %s." % other.name if sworn == "" else ""
			if sworn == c.pick:
				if not at_fire():
					why = "Sworn. A vow is broken only at a fire."
				verb = "FORSWEAR?  THE ASH IS NOT RETURNED" if _confirm == c.id else "FORSWEAR"
			elif sworn != "":
				why = "Forsworn: you swore %s. Break that vow at a fire to choose again." % (o[sworn] as Dictionary).name
			else:
				why = String(k.why_not_oath(c.sub, at_fire()))
				verb = "SWEAR  ·  %d ASH" % c.cost
		"rite":
			var ri := DB.rite(c.id)
			_d_name.text = String(ri.name)
			_d_kind.text = "RITE OF THE %s" % String(ItemDB.def(String(ri.needs)).name).to_upper()
			_d_text.text = String(ri.text)
			_d_lore.text = String(ri.lore)
			why = "Kindled." if DB.rank(st, c.id) > 0 else String(k.why_not(c.id, at_fire()))
			verb = "KINDLE  ·  %d ASH%s" % [c.cost, _frag_tail(c.id)]
		"relic":
			var d := ItemDB.def(c.id)
			var rid := String(d.get("relic", ""))
			if Travel.count(c.id) <= 0:
				_d_name.text = "Unclaimed"
				_d_kind.text = "RELIC" if rid != "" else "TROPHY"
				_d_text.text = "Taken from %s." % RELIC_FROM.get(c.id, "?")
				why = "Not yet yours."
			else:
				_d_name.text = String(d.name)
				_d_lore.text = String(d.desc)
				if rid != "" and Travel.relics.has(rid):
					var cur := StringName(Travel.relics[rid])
					var nxt := Reliquary.next_variant(rid)
					_d_kind.text = "RELIC  ·  %s" % (("ATTUNED: " + Reliquary.label(cur).to_upper()) if cur != &"" else "QUIET")
					_d_text.text = Reliquary.words(rid, cur)
					_d_now.text = "Next: %s" % Reliquary.words(rid, nxt)
					why = "" if at_fire() else "Only at a kindled fire."
					verb = ("ATTUNE TO %s" % Reliquary.label(nxt).to_upper()) if nxt != &"" else "LET IT LIE QUIET"
				else:
					_d_kind.text = "TROPHY  ·  SEAL SHARD"
					_d_text.text = String(d.text)
					why = "Its rite is beside it."
		"charm":
			var d := ItemDB.def(c.id)
			var w := DB.worn(st)
			if Travel.count(c.id) <= 0:
				_d_name.text = "A lost charm" if DB.CHARM_SPOTS.has(c.id) else ("A charm given up" if DB.quest_charm_lost(c.id) else "An unclaimed bounty")
				_d_kind.text = "CHARM"
				_d_text.text = ("Somewhere in %s." % DB.CHARM_SPOTS[c.id].where) if DB.CHARM_SPOTS.has(c.id) else ("%s.%s" % [DB.quest_charm_line(c.id), "" if DB.quest_charm_lost(c.id) else " Someone in Hearthward needs a hand first."] if DB.QUEST_CHARMS.has(c.id) else "%s. The Kindled Keg's bounty board names it." % DB.ELITE_CHARMS[c.id])
				why = "Not found yet." if not DB.quest_charm_lost(c.id) else "Not to be had now."
			else:
				_d_name.text = String(d.name)
				_d_kind.text = "CHARM  ·  %s  ·  CORDS %d OF %d" % ["WORN" if w.has(c.id) else "IN THE SATCHEL", w.size(), DB.slots(st)]
				_d_text.text = String(d.text)
				_d_lore.text = String(d.desc)
				verb = "TAKE IT OFF" if w.has(c.id) else "WEAR IT"
				if not w.has(c.id) and w.size() >= DB.slots(st):
					why = "Every cord is full. Take one off first."
		"path":
			var n := PathsDB.node(c.id)
			var pa := PathsDB.path(String(n.path))
			_d_name.text = String(n.name)
			_d_kind.text = "%s  ·  STEP %d  ·  %d REMEMBRANCE%s" % [String(pa.name).to_upper(), int(n.depth) + 1, int(n.cost), "" if int(n.cost) == 1 else "S"]
			_d_text.text = String(n.text) + ("" if PathsDB.has(st, c.id) else HearthDB.past_height(n.get("fx", {}), DB.live))
			_d_lore.text = String(n.lore)
			_d_now.text = "%d Path point%s to spend." % [maxi(0, PathsDB.free_pts(st, Travel.bosses_slain.size())), "" if PathsDB.free_pts(st, Travel.bosses_slain.size()) == 1 else "s"]
			var hh := _h()
			why = String(hh.why_not_path(c.id)) if hh else "?"
			verb = "REMEMBER" if not PathsDB.has(st, c.id) else ""
		"unremember":
			var hh := _h()
			_d_name.text = "Unremember"
			_d_kind.text = "THE PATHS  ·  AT HEARTHWARD'S FIRE"
			_d_text.text = "Give every Path step back. The Path points return to be spent again; the ash is gone."
			_d_lore.text = "Some things you would rather carry differently. The fire on the green does not judge."
			why = String(hh.why_not_unremember(at_home_fire())) if hh else "?"
			verb = ("GIVE BACK EVERY STEP?  %d ASH" if _confirm == c.kind else "UNREMEMBER  ·  %d ASH") % c.cost
		"hearth":
			var hh := _h()
			var t := int(hh.tier()) if hh else 0
			_d_name.text = "The Hearthfire"
			if t >= HearthDB.TIERS.size() - 1:
				_d_kind.text = "TIER IV  ·  BEACON"
				_d_text.text = String(HearthDB.TIERS[t].text)
				why = "It burns as high as it will."
			else:
				var nx: Dictionary = HearthDB.TIERS[t + 1]
				_d_kind.text = "RAISE TO %s  ·  %s" % [["", "I", "II", "III", "IV"][t + 1], String(nx.name).to_upper()]
				_d_text.text = String(nx.text)
				# the live sanctuary and the live bar, plus only this tier's own step up
				var live_reach := float(HearthDB.TIERS[t].reach) + float(DB.live.get("reach_add", 0.0))
				var live_gloom := float(DB.live.get("gloom_add", 0.0))
				var next_gloom := minf(float(DB.live.get("gloom_add_raw", live_gloom)) + float(nx.gloom) - float(HearthDB.TIERS[t].gloom), Kindling.GLOOM_ADD_CAP)
				_d_now.text = "Kindled fires reach +%.1f m (now +%.1f); Gloom held +%d (now +%d). Needs %s." % [live_reach + float(nx.reach) - float(HearthDB.TIERS[t].reach), live_reach, roundi(next_gloom), roundi(live_gloom), String(nx.need_text)]
				_d_lore.text = String(nx.lore)
				why = String(hh.why_not_raise(at_home_fire())) if hh else "?"
				verb = "FEED THE HEARTHFIRE  ·  %d ASH%s" % [int(nx.ash), (", %d FRAGMENT%s" % [int(nx.frag), "" if int(nx.frag) == 1 else "S"]) if int(nx.frag) > 0 else ""]
		"service":
			var hh := _h()
			var sv: Dictionary = HearthDB.SERVICES[c.id]
			_d_name.text = String(sv.name)
			_d_kind.text = "HEARTHWARD  ·  OPENS AT THE HEARTHFIRE %s" % ["", "I", "II", "III", "IV"][int(sv.tier)]
			_d_text.text = String(sv.text)
			var sw := String(hh.service_why(c.id)) if hh else "?"
			if c.id == "bells" and sw == "":
				if HearthDB.bells_hung(hh.hs()):
					why = "Hung. The Ember Road asks no toll of you."
				else:
					_d_lore.text = "\"I cast forty for the Stair. I can cast four for the fires.\""
					why = String(hh.why_not_bells())
					verb = "HANG THE BELLS  ·  %d ASH" % HearthRT.BELLS_PRICE
			elif sw == "" and String(sv.who) != "":
				why = "Open. Talk to %s in Hearthward." % ("Hild at the forge" if c.id == "smith" else "Bet Reed by her garden")
			else:
				why = sw
		"tithe":
			var td := HearthDB.tithe(c.id)
			_d_name.text = String(td.name)
			_d_kind.text = "THE TITHE  ·  %d ASH" % int(td.price)
			_d_text.text = String(td.text) + (HearthDB.past_height(HearthDB.WARD_FX, DB.live) if c.id == "ward" else "")
			_d_lore.text = String(td.say)
			why = (_h() as HearthRT).why_not_tithe(c.id, at_home_fire())
			verb = "GIVE TO THE FIRE  ·  %d ASH" % int(td.price)
	_d_why.text = why if why != "Only at a kindled fire." or verb == "" else "Only at a kindled fire. You can plan here; spend where it burns."
	if not _placing:
		_scroll.ensure_control_visible(c)
	_d_scroll.scroll_vertical = 0
	_d_now_well.visible = _d_now.text != ""
	_d_lore.visible = _d_lore.text != ""
	_d_extra_well.visible = _d_extra.text != ""
	_d_btn.visible = verb != ""
	_d_btn.text = verb
	_d_btn.disabled = why != "" and not (c.kind == "oath" and DB.oath(st, c.sub) == c.pick and at_fire())


func _ember_value(id: String, r: int) -> String:
	# the live numbers the Kindling already wrote onto the wanderer; the next rank adds only this ember's step
	var m := DB.live
	var rk := DB.rank(_st(), id)
	var dr := r - rk
	match id:
		"warmth":       # (the bar stops at Kindling.GLOOM_ADD_CAP over 100, whatever is bought)
			return "%d Gloom" % roundi(100.0 + minf(float(m.get("gloom_add_raw", m.get("gloom_add", 0.0))) + 15.0 * dr, Kindling.GLOOM_ADD_CAP))
		"banked":
			var was := maxf(1.0 - 0.12 * rk, 0.05)
			return "%d%% drift" % roundi(100.0 * maxf(float(m.get("dark_mult_raw", m.get("dark_mult", 1.0))) * (1.0 - 0.12 * r) / was, Kindling.DARK_FLOOR))
		"will":
			return "+%d%% damage" % roundi(100.0 * (float(m.get("power", 1.0)) - 1.0) + 10.0 * dr)
		"quick":       # (30 Nov, SYS-3: the floor kindling.gd keeps, 60 % sooner at most, was not shown)
			return "-%d%% recovery%s" % [mini(60, roundi(100.0 * (1.0 - float(m.get("cd", 1.0))) + 7.0 * dr)), " (the most there is)" if 100.0 * (1.0 - float(m.get("cd", 1.0))) + 7.0 * dr >= 60.0 else ""]
		"cord":
			return "%d cords" % (DB.slots(_st()) + dr)
	return str(r)


## ", N FRAGMENTS" when the next rank of `id` takes relic fragments too, else "".
func _frag_tail(id: String) -> String:
	var f := int(DB.next_of(_st(), id).get("frag", 0))
	return ", %d FRAGMENTS" % f if f > 0 else ""


## The stock spells' one-line description (learned spells carry their own "text").
func _stock_text(id: String) -> String:
	match id:
		"bolt":
			return "A fast bolt that Marks what it hits. A bolt in the chain is a Rift Lash: a bigger burst and more Marks."
		"lance":
			return "Hold to charge, let go to throw. A full charge pierces every body on its line and bursts on the world."
		"nova":
			return "A ring blast round you that detonates every Mark in it. Pops spit, and breaks a Shade apart for a moment; only light ends it."
		"ward":
			return "Plant a warm light: Gloom drains in it, shades come apart on its edge, foes slink from it."
		"step":
			return "Teleport a few strides; strikes pass through you for a moment, and the tear Marks what it crosses."
	return ""


## What a spell does in numbers at rank `r` (the Kindling's Now / With lines). The spells' own constants and modifiers, and the
## recovery the hotbar runs on (Kindling.recovery): a number typed here again said 18 m of a Tether the worn gear threw 22.
func _stats(id: String, r: int) -> String:
	var m := DB.live
	var pw := float(m.get("power", 1.0))
	var k := _k()
	var stock: Dictionary = k._vanilla.get(StringName(id), {}) if k != null else {}
	var cd := Kindling.recovery(StringName(id), float(stock.get("cooldown", 0.0)), r, m)
	var per_mark := SkillNova.MARK_DMG + (0.5 if bool(m.get("tally", false)) else 0.0) + float(m.get("mark_dmg", 0.0))
	match id:
		"bolt":
			var every := int(m.get("lash_every", 3))
			return "%.1f damage every %.2f s, %.1f m burst, %d m/s%s; every %s bolt a Lash (%.1f, %d Marks, %.1f m burst)%s" % [pw, cd, 1.8 + (0.5 if r >= 1 else 0.0), int(34.0 * (1.2 if r >= 1 else 1.0)), ", seeking" if r >= 1 else "", "2nd" if every == 2 else "3rd", 2.0 * pw * float(m.get("lash_power", 1.0)), 3 if r >= 2 else 2, 3.2 + (0.5 if r >= 1 else 0.0) + (0.8 if r >= 2 else 0.0), "; passes through bodies" if r >= 3 else ""]
		"lance":
			var ch := Kindling.lance_charge(float(stock.get("max_charge", 0.9)), r, m)
			var bl := (1.0 if r >= 2 else 0.0) + float(m.get("lance_blast", 0.0))
			return "charges in %.2f s, %.1f to %.1f damage, %.1f to %.1f m burst%s%s%s" % [ch, SkillLance.DMG_TAP * (1.25 if r >= 2 else 1.0) * pw, SkillLance.DMG_FULL * pw * (SkillLance.PYRE_MULT if bool(m.get("pyre", false)) else 1.0), SkillLance.BLAST_MIN + bl, SkillLance.BLAST_MAX + bl, "; Perfect +30%" if r >= 1 else "", "; 3 cinders" if r >= 2 else "", "; Cinder Scar" if r >= 3 else ""]
		"nova":
			return "%.1f m ring, %.1f damage + %.1f per Mark, %.1f s recovery%s%s%s" % [7.2 if r >= 1 else SkillNova.RADIUS, SkillNova.RING_DMG * pw, per_mark * pw, cd, "; echo" if r >= 1 else "", "; motes mend 2 Wounds" if r >= 2 else "", "; Undertow" if r >= 3 else ""]
		"ward":
			return "burns %.0f s, %.0f s recovery%s%s%s" % [LanternWard.LIFE + WardSkill.burn_more(r, m), cd, "; pulses" if r >= 1 else "", "; spells +30% in its light" if r >= 2 else "", "; Mirror Flame" if r >= 3 else ""]
		"step":
			var over := Kindling.step_over(float(stock.get("cooldown", 0.0)), r, m)      # (haste past the Step's floor is reach)
			return "%.1f m%s, untouchable %.2f s, %.2f s recovery%s%s%s" % [7.5 + (2.0 if r >= 1 else 0.0) + float(m.get("step_range", 0.0)) + over, " (%.1f of them from haste past its floor)" % over if over > 0.05 else "", (0.6 if r >= 2 else 0.35) + float(m.get("step_evade_add", 0.0)), cd, "; arrival shock" if r >= 1 else "", "; next bolt a Lash" if r >= 2 else "", "; Rend" if r >= 3 else ""]
		"tether":
			return "reaches %d m, %.1f s recovery, drags %d%s%s" % [roundi((Tether.RANGE_LONG if r >= 1 else Tether.RANGE) + float(m.get("tether_reach", 0.0))), cd, 2 if r >= 2 else 1, "; staggers" if r >= 1 else "", "; Reel" if r >= 3 else ""]
		"well":
			return "%.1f m for %.1f s, Sunders what it holds, collapses for %.1f + %.1f a Mark, %.0f s recovery%s%s" % [5.5 if r >= 1 else 4.5, (4.0 if r >= 1 else 3.0) + float(m.get("well_life", 0.0)), Well.COLLAPSE_DMG * pw, (Well.COLLAPSE_PER_MARK + (per_mark if r >= 3 else 0.0)) * pw, cd, "; eats spit" if r >= 2 else "", "; Event Horizon" if r >= 3 else ""]
		"familiar":
			var rope := Reliquary.variant("rope")                 # the Passing Rope: more shades and weaker, or one left on watch
			var n := (2 if r >= 2 else 1) + (2 if rope == &"swarm" else 0)
			var life := (Familiar.SWARM_LIFE if rope == &"swarm" else Familiar.LIFE + (Familiar.VIGIL_LIFE if rope == &"vigil" else 0.0)) + (6.0 if bool(m.get("jar", false)) else 0.0) + float(m.get("shade_life", 0.0))
			var dart := pw * (Familiar.SWARM_POWER if rope == &"swarm" else (Familiar.VIGIL_POWER if rope == &"vigil" else 1.0))
			return "%d shade%s for %.0f s, a dart every %.2f s (%.1f + a Mark), %.0f s recovery%s" % [n, "s" if n > 1 else "", life, (0.75 if r >= 1 else 1.1) * (Familiar.VIGIL_RATE if rope == &"vigil" else 1.0), dart, cd, "; Last Breath" if r >= 3 else ""]
		"storm":
			return "%d links, %.1f damage falling 15%% a leap, %d m between links, %.0f s recovery%s%s" % [4 if r >= 1 else 3, Storm.DMG * pw, roundi(Storm.LINK_WIDE if r >= 1 else Storm.LINK), cd, "; two Marks a strike" if r >= 2 else "", "; Thunderhead" if r >= 3 else ""]
		"knives":
			return "%d knives, %.1f damage and a Mark each, %.0f s recovery%s%s" % [7 if r >= 1 else 5, Knives.DMG * pw, cd, "; hunting" if r >= 2 else "", "; Barrage" if r >= 3 else ""]
		"peal":
			if Reliquary.variant("mason") == &"carillon":
				return "rings of %.1f m all round, %.1f damage and a Mark each; %.0f s recovery%s%s" % [Peal.CAR_R_WIDE if r >= 1 else Peal.CAR_R, Peal.CAR_DMG * pw, cd, "; Resonance" if r >= 2 else "", "; Great Bell" if r >= 3 else ""]
			var toll := Reliquary.variant("mason") == &"toll"                  # (half the cone, twice the stroke)
			var half := (Peal.HALF_TOLL_WIDE if r >= 1 else Peal.HALF_TOLL) if toll else (Peal.HALF_WIDE if r >= 1 else Peal.HALF)
			return "%d m, a %d-degree cone, %.1f damage and a Mark, staggers ordinary foes; %.0f s recovery%s%s" % [roundi((Peal.REACH_WIDE if r >= 1 else Peal.REACH) + float(m.get("peal_reach", 0.0))), roundi(2.0 * half), Peal.DMG * (2.0 if toll else 1.0) * pw, cd, "; Resonance" if r >= 2 else "", "; Great Bell" if r >= 3 else ""]
	return ""


# --- acting -------------------------------------------------------------------------------------

## The selected card's action: kindle, swear / forswear, attune, wear / take off.
func act() -> void:
	if _cards.is_empty() or not _root.visible:
		return
	var c := _cards[_sel]
	var k := _k()
	if k == null:
		return
	var res := "?"
	var bought := false
	match c.kind:
		"ember", "rite":
			res = String(k.buy(c.id, at_fire()))
			bought = res == ""
		"rank":
			if DB.rank(_st(), c.id) == c.sub - 1:
				res = String(k.buy(c.id, at_fire()))
				bought = res == ""
		"oath":
			var sworn := DB.oath(_st(), c.sub)
			if sworn == c.pick:
				if _confirm != c.id:
					_confirm = c.id
					_show()
					return
				res = String(k.forswear(c.sub, at_fire()))
			elif sworn == "":
				res = String(k.swear(c.sub, c.pick, at_fire()))
				bought = res == ""
		"relic":
			var rid := String(ItemDB.def(c.id).get("relic", ""))
			if rid != "" and Travel.relics.has(rid) and at_fire():
				Reliquary.attune(rid)
				res = ""
				bought = true
		"charm":
			res = String(k.toggle_charm(c.id))
		"learn":
			res = String(k.learn(c.id, at_fire()))
			bought = res == ""
		"spell":
			res = String(k.buy(c.id, at_fire()))
			bought = res == ""
		"core":
			var have := c.id == "" or Travel.count(c.id) > 0
			if not have:
				res = String(k.forge(c.id, at_fire()))
			else:
				res = String(k.set_core(c.id, at_fire()))
			bought = res == ""
		"slot":
			if _slot_pick != c.sub:
				_slot_pick = c.sub
				res = ""
			else:
				res = String(k.cycle_slot(c.sub, at_fire()))
		"pick":
			res = String(k.set_loadout(_slot_pick, c.id, at_fire()))
		"path":
			var hh := _h()
			res = String(hh.take_path(c.id)) if hh else "?"
			bought = res == ""
		"unremember":
			var hh := _h()
			if hh != null and _confirm != c.kind and String(hh.why_not_unremember(at_home_fire())) == "":
				_confirm = c.kind
				UiSound.play(self, "tick")
				_show()
				return
			res = String(hh.unremember(at_home_fire())) if hh else "?"
		"hearth":
			var hh := _h()
			res = String(hh.raise(at_home_fire())) if hh else "?"
			bought = res == ""
		"service":
			var hh := _h()
			if c.id == "bells" and hh:
				res = String(hh.hang_bells())
				bought = res == ""
		"tithe":
			res = (_h() as HearthRT).tithe(c.id, at_home_fire())
			bought = res == ""
	_confirm = ""
	if res != "":
		UiSound.play(self, "tick")
		_deny(c)
		return
	UiSound.play(self, "confirm")
	var id := c.id
	var sub := c.sub
	var pick := c.pick
	var kind := c.kind
	_rebuild()
	for i in _cards.size():
		var n := _cards[i]
		if n.id == id and n.kind == kind and n.sub == sub and n.pick == pick:
			_sel = i
			n.flash = 1.0
			if bought:
				_bought = n
	_show()


func _deny(c: Card) -> void:
	var tw := c.create_tween()
	var x := c.position.x
	tw.tween_property(c, "position:x", x + 6.0, 0.04)
	tw.tween_property(c, "position:x", x - 6.0, 0.06)
	tw.tween_property(c, "position:x", x, 0.04)


## Embers up out of the card, the card flares, the fire chimes.
func _burst(c: Card) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 70
	p.lifetime = 1.1
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = c.size * 0.42
	p.direction = Vector2.UP
	p.spread = 55.0
	p.gravity = Vector2(0, -140)
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 260.0
	p.damping_min = 40.0
	p.damping_max = 90.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.32
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	p.texture = tex
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	ramp.add_point(0.35, Color(1.0, 0.6, 0.25, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.6, 0.15, 0.3, 0.0))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	_fx_layer.add_child(p)
	p.global_position = c.get_global_transform() * (c.size * 0.5)
	p.emitting = true
	get_tree().create_timer(1.6, true, false, true).timeout.connect(p.queue_free)
	UiSound.play(self, "level_up")                 # (WX-16, 30 Nov: was the ward's chime)


## r35: the one character screen (ui/character_screen.gd), when the night has one.
func _cs() -> CharScreen:
	return get_tree().get_first_node_in_group(&"character_screen") as CharScreen if is_inside_tree() else null
