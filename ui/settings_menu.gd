extends CanvasLayer
## The pause menu and Settings, one layer. In the night Esc / F2 / Start opens the pause page (ui/pause_menu.gd: Resume, the
## map, the Count, photo mode, Settings, save, load, the title, quit; 30 Nov, UI audit UI-3: Esc used to open Settings, and
## there was no pause menu at all). Settings has five tabs (Display, Graphics, Audio, Controls, Interface), each scrollable,
## in a padded panel that fits the window; Esc / B there goes back to the pause page. On the title screen (on_title) open()
## shows Settings alone. Every control edits a Settings field live and calls Settings.apply(); the night's Zone pushes them
## into the window, environment and camera (Settings itself where there is no Zone). The quality preset shows "Custom" as
## soon as one graphics option is changed by hand.

const Med := preload("res://ui/medieval_style.gd")
const QUIET := Med.BONE
const DIM := Med.BONE_DIM
const TABS := ["Display", "Graphics", "Audio", "Controls", "Interface"]
const UIType := preload("res://ui/type.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const MenuGate := preload("res://ui/menu_gate.gd")
const HudPrefs := preload("res://ui/hud_prefs.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const MenuZoom := preload("res://ui/menu_zoom.gd")
const Foot := preload("res://ui/foot_hint.gd")
const Calibrate := preload("res://ui/calibrate.gd")
const Interface := preload("res://ui/settings_interface.gd")
const Pause := preload("res://ui/pause_menu.gd")

var _font: Font
var _root: Control
var _panel: PanelContainer
var _pages: Array[Control] = []
var _tab_btns: Array[Button] = []
var _tab := 0
var _was_captured := false
var _was_paused := false
var _tick_ms := 0
var _refreshing := false
var _card: Control                    ## the brightness card while it is up (it stands in a layer of its own under _root)

var _fullscreen_btn: CheckButton
var _res_option: OptionButton
var _vsync_btn: CheckButton
var _fps_option: OptionButton
var _monitor_option: OptionButton
var _native_btn: CheckButton
var _pace_note: Label
var _preset_option: OptionButton
var _scale_auto_btn: CheckButton
var _scale_slider: HSlider
var _scale_label: Label
var _shadow_option: OptionButton
var _fog_btn: CheckButton
var _glow_btn: CheckButton
var _night_btn: CheckButton
var _grade_btn: CheckButton
var _ssr_btn: CheckButton
var _aa_option: OptionButton
var _blur_slider: HSlider
var _blur_label: Label
var _vol := {}                       # field -> [slider, label]
var _fov_slider: HSlider
var _fov_label: Label
var _sens_slider: HSlider
var _sens_label: Label
var _invert_btn: CheckButton
var _stick_slider: HSlider
var _stick_label: Label
var _hint_line: Label
var _reset_btn: Button
var _close_btn: Button
var _b := Bindings.new()          ## the Controls page: rows, listening for a key, refusals (ui/settings_bindings.gd)
var _iface := Interface.new()     ## the Interface page (ui/settings_interface.gd)
var _pause := Pause.new()         ## the pause page (ui/pause_menu.gd); built only in the night
var on_title := false                ## opened from the title screen: Settings alone (no pause page, no run to save)
var _from_pause := false             ## Settings was reached from the pause page: Esc / B / Back go back to it
var _bright_slider: HSlider
var _bright_label: Label
var _rumble_slider: HSlider
var _rumble_label: Label
var _impact_slider: HSlider
var _impact_label: Label
var _fixed_line: Label
var _staff_btn: CheckButton
var _holder: Control
var _page_h := 440.0


func _ready() -> void:
	layer = 70                           # the pause menu: above the HUD, the other menus and their
	                                     # banners (59-62), below the travel fade (80) and loading (120)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = load("res://ui/fonts/Cinzel.ttf")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	_root.theme = Med.theme()
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = Med.BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	if not on_title:
		_pause.host = self
		_pause.build(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Med.panel("leather", 40))
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	var ttl := _title("SETTINGS", 34, Med.GILT)
	Med.gilt(ttl, 34)
	col.add_child(ttl)
	# tab bar
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	col.add_child(bar)
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i].to_upper()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE        # Q / E and the bumpers switch tabs; focus stays on the page
		b.custom_minimum_size = Vector2(150, 40)
		_style_small(b, 18)
		Med.style_tab(b)
		var idx := i
		b.pressed.connect(func() -> void: _show_tab(idx))
		bar.add_child(b)
		_tab_btns.append(b)
	col.add_child(Med.rule())
	var well := PanelContainer.new()                      # the pages sit in a recessed well
	well.add_theme_stylebox_override("panel", Med.inset(14))
	col.add_child(well)
	var holder := Control.new()
	_holder = holder
	holder.custom_minimum_size = Vector2(700, 400)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	well.add_child(holder)
	for i in TABS.size():
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true          # pad / arrow focus scrolls the page to the control
		holder.add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 10)
		scroll.add_child(page)
		_pages.append(scroll)
		match i:
			0: _build_display(page)
			1: _build_graphics(page)
			2: _build_audio(page)
			3: _build_controls(page)
			4:
				_iface.host = self
				_iface.build(page)
	# what the focused (or hovered) option does: the tooltips, readable with a pad and at a glance
	_hint_line = _label("", DIM, 16)
	_hint_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_line.custom_minimum_size = Vector2(0, 54)
	_hint_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	col.add_child(_hint_line)
	get_viewport().gui_focus_changed.connect(_on_focus)
	col.add_child(Med.rule(Med.BRONZE, false))
	col.add_child(_footer())
	get_viewport().size_changed.connect(_fit)
	_fit()
	_show_tab(0)
	_refresh()
	Settings.input_device_changed.connect(_on_device)
	Input.joy_connection_changed.connect(_on_joy)


# --- pages ---------------------------------------------------------------------

func _build_display(p: VBoxContainer) -> void:
	_head(p, "WINDOW")
	_fullscreen_btn = _check(p, "Fullscreen", "%s toggles it in play" % (InputSetup.live_label("fullscreen", false, "F11") \
			+ (" or Ctrl + Cmd + F" if OS.get_name() == "macOS" else "")), func(v: bool) -> void:
		Settings.fullscreen = v
		_res_option.disabled = v
		Settings.apply())
	var sizes: Array = []
	for sz: Vector2i in Settings.WINDOW_SIZES:
		sizes.append("%d x %d" % [sz.x, sz.y])          # (30 Nov: built from Settings.WINDOW_SIZES, not typed again)
	_res_option = _option(p, "Window Size", sizes, "The window's size when not fullscreen", func(i: int) -> void:
		Settings.window_size_index = i
		Settings.apply())
	_monitor_option = _option(p, "Monitor", [], "Which display the game is shown on", func(i: int) -> void:
		Settings.monitor = i - 1          # item 0 is "Automatic"
		Settings.apply()
		_later_refresh())
	_head(p, "FRAME PACING")
	_vsync_btn = _check(p, "V-Sync", "Locks to the display's refresh rate; no tearing", func(v: bool) -> void:
		Settings.vsync = v
		Settings.apply()
		_pace_note.text = _pace_text())
	_fps_option = _option(p, "Frame Rate Limit", [], "Match Display follows the refresh rate of whichever monitor the game is on." + (" macOS never shows more frames than the display's refresh rate, even with V-Sync off." if OS.get_name() == "macOS" else ""), func(i: int) -> void:
		# (30 Nov, UI-34: a hand-edited cap outside the list is shown as an extra last item; choosing it again read
		# FPS_CHOICES one past its end, a script error)
		if i < Settings.FPS_CHOICES.size():
			Settings.fps_limit = Settings.FPS_CHOICES[i]
		Settings.apply()
		_later_refresh())
	_native_btn = _check(p, "Full-Res Output", "On: on 4K and Retina screens the picture and the text are drawn at every pixel of the screen (the 3D is upscaled to it). Off: the frame is drawn at 1080p and stretched once: a little faster, much softer.", func(v: bool) -> void:
		Settings.native_output = v
		Settings.apply()
		_later_refresh())
	_pace_note = _label("", DIM, 16)
	_pace_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(_pace_note)
	_head(p, "PICTURE")
	var brow := _row(p, "Brightness", "The night's darkest shades: raise it if the dark reads as flat black, lower it if it reads grey. Calibrate shows three marks to set it by")
	_bright_slider = _slider(brow, 0.7, 1.5, 0.02)
	_bright_label = _value_label(brow)
	_bright_slider.value_changed.connect(func(v: float) -> void:
		_bright_label.text = "%d%%" % roundi(v * 100.0)
		if _refreshing:
			return
		Settings.brightness = v
		Settings.apply())
	var cal := Button.new()
	cal.text = "Calibrate"
	_style_small(cal, 17)
	Med.style_button(cal, 17, 16, 5)
	cal.pressed.connect(func() -> void:
		UiSound.play(self, "confirm")
		_card = Calibrate.show_on(_root)
		_card.done.connect(func() -> void:
			_refresh()
			_focus_first(_pages[_tab])))
	brow.add_child(cal)


func _build_graphics(p: VBoxContainer) -> void:
	_head(p, "QUALITY")
	_preset_option = _option(p, "Quality Preset", Settings.PRESET_NAMES + ["Custom"], "Sets everything below at once, the world's detail (how far meshes keep their detail, how thick the undergrowth grows) and the lighting tier: the fog's grain, the moon's shadow map, the ground's shading, the water's reflection, the light through windows. Cinematic adds screen reflections and a heavier blur. Custom keeps the tier of the preset it came from, named beside it.", func(i: int) -> void:
		if i < Settings.PRESET_NAMES.size():
			Settings.apply_preset(i)
		_refresh())
	_preset_option.set_item_disabled(Settings.PRESET_NAMES.size(), true)
	var row := _row(p, "Render Scale", "Below 100% renders fewer pixels: faster, softer")
	_scale_auto_btn = CheckButton.new()
	_scale_auto_btn.text = "Auto"
	_style_small(_scale_auto_btn, 17)
	row.add_child(_scale_auto_btn)
	_scale_slider = _slider(row, 0.5, 1.0, 0.05)
	_scale_label = _value_label(row)
	_scale_auto_btn.toggled.connect(func(v: bool) -> void:
		if _refreshing:
			return
		_scale_slider.editable = not v
		Settings.render_scale = 0.0 if v else _scale_slider.value
		_scale_label.text = "Auto" if v else "%d%%" % roundi(_scale_slider.value * 100.0)
		Settings.apply())
	_scale_slider.value_changed.connect(func(v: float) -> void:
		_scale_label.text = "%d%%" % roundi(v * 100.0)
		if _refreshing or _scale_auto_btn.button_pressed:
			return
		Settings.render_scale = v
		Settings.apply())
	_shadow_option = _option(p, "Shadows", Settings.SHADOW_NAMES, "Off: no shadows. Low: the moon's, in one map. High: the moon's in two (sharper near you, further out), your lantern's, and on the highest world detail the great window lights'. A fire's flame lights the ground but casts no shadow", func(i: int) -> void:
		Settings.shadow_quality = i
		_custom())
	_aa_option = _option(p, "Anti-Aliasing", Settings.AA_NAMES, "Smooths jagged edges. FXAA and SMAA are cheap; TAA is smoothest but can ghost in motion; MSAA smooths only geometry edges and costs the most.", func(i: int) -> void:
		Settings.aa_mode = i
		Settings.apply())
	_head(p, "EFFECTS")
	_fog_btn = _check(p, "Volumetric Fog", "Off removes the shafts and depth of the air; the distance fog and height haze stay", func(v: bool) -> void:
		Settings.fog_enabled = v
		_custom())
	_glow_btn = _check(p, "Glow", "Light bleed from fires, glimmers and the sky", func(v: bool) -> void:
		Settings.glow_enabled = v
		_custom())
	# (30 Nov: the hint is the tooltip too; it now lists what the switch really holds: core/world/night_life/night_life.gd and
	# every system that reads night_registry `enabled`, folk_stage.gd's thinner crowd and moon_course.gd's hour included)
	_night_btn = _check(p, "Living Night", "The night's light and life: the moon's course, its veils and the eclipse; the hour on the minimap; windows that light and go dark; far fire and landmark lights; cold lights on secrets not yet found; moths, bats, motes in the air and drifting mist; the glow of blows and of casts winding up. Off costs less: the moon holds still, fewer townsfolk are out, and the night itself still turns", func(v: bool) -> void:
		Settings.night_life = v
		Settings.apply())
	_grade_btn = _check(p, "Colour Grade", "The night's tint, and what closes in from the frame's edge: the Gloom, a blow, Wounds near the end", func(v: bool) -> void:
		Settings.grade_enabled = v
		_custom())
	_ssr_btn = _check(p, "Screen Reflections", "The engine's screen reflections on wet stone, metal and lava; costly. The water's own reflection follows the Quality Preset's lighting tier (Balanced and Cinematic), not this box", func(v: bool) -> void:
		Settings.ssr_enabled = v
		_custom())
	var brow := _row(p, "Motion Blur", "A little smear when the camera turns or runs")
	_blur_slider = _slider(brow, 0.0, 1.0, 0.05)
	_blur_label = _value_label(brow)
	_blur_slider.value_changed.connect(func(v: float) -> void:
		_blur_label.text = "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
		if _refreshing:
			return
		Settings.motion_blur = v
		_custom())


func _build_audio(p: VBoxContainer) -> void:
	_head(p, "VOLUME")
	for spec: Array in [["Master", "master_volume", "Everything at once"], ["Effects", "sfx_volume", "Spells, blows, footsteps, voices"],
			["Ambience", "ambience_volume", "Wind, rain, wildlife, fires"], ["Music", "music_volume", "The night's music: the quiet beds, the composed score and the stingers all follow it"],
			["Score", "score_intensity", "The orchestra under the music: tension, combat, aftermath, each act's bed"],
			["Voices", "voices_volume", "The creatures' and the great ones' voices"], ["Interface", "ui_volume", "Menus, the map, the Count, the shutter"],
			["World", "world_volume", "Doors, chests, pickups, fires, small life"], ["Combat", "combat_volume", "Hurts, parries, spell colours, wind-up tells"],
			["Stingers", "stingers_volume", "Boss intros and deaths, the eclipse, the camp, a bell answered (under Music too)"]]:
		var row := _row(p, spec[0], spec[2])
		var sl := _slider(row, 0.0, 1.0, 0.05)
		var lab := _value_label(row)
		var field: String = spec[1]
		sl.value_changed.connect(func(v: float) -> void:
			lab.text = "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
			if _refreshing:
				return
			Settings.set(field, v)
			Settings.apply())
		_vol[field] = [sl, lab]


func _build_controls(p: VBoxContainer) -> void:
	_head(p, "VIEW")
	var frow := _row(p, "Field of View", "How wide the view is, top to bottom. Wider shows more around you; narrower looks closer")
	_fov_slider = _slider(frow, 50.0, 90.0, 1.0)
	_fov_label = _value_label(frow)
	_fov_slider.value_changed.connect(func(v: float) -> void:
		_fov_label.text = "%d°" % int(v)
		if _refreshing:
			return
		Settings.fov = v
		Settings.apply())
	var srow := _row(p, "Mouse Sensitivity", "How far the view turns for a move of the mouse (5.0 is the default)")
	_sens_slider = _slider(srow, 0.0005, 0.01, 0.0001)     # (30 Nov: the range Settings keeps, 0.0005-0.01; a value outside 0.001-0.006 showed pinned)
	_sens_label = _value_label(srow)
	_sens_slider.value_changed.connect(func(v: float) -> void:
		_sens_label.text = "%.1f" % (v / 0.0025 * 5.0)     # 5.0 = the default
		if _refreshing:
			return
		Settings.mouse_sensitivity = v
		Settings.apply())
	var krow := _row(p, "Stick Sensitivity", "How fast the right stick turns the view at full tilt")
	_stick_slider = _slider(krow, 1.0, 5.0, 0.1)
	_stick_label = _value_label(krow)
	_stick_slider.value_changed.connect(func(v: float) -> void:
		_stick_label.text = "%.1f" % (v / 2.6 * 5.0)       # 5.0 = the default, like the mouse
		if _refreshing:
			return
		Settings.stick_sensitivity = v
		Settings.apply())
	_invert_btn = _check(p, "Invert Look Up/Down", "Mouse and right stick", func(v: bool) -> void:
		Settings.invert_y = v
		Settings.apply())
	# (30 Nov, UI-12: vibration and hit-feel were saved settings with no control; a pad player could not turn rumble off)
	_head(p, "FEEL")
	var rrow := _row(p, "Vibration", "How hard the controller shakes on blows and wounds. 0% turns it off")
	_rumble_slider = _slider(rrow, 0.0, 1.0, 0.05)
	_rumble_label = _value_label(rrow)
	_rumble_slider.value_changed.connect(func(v: float) -> void:
		_rumble_label.text = "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
		if _refreshing:
			return
		Settings.rumble = v
		Settings.apply())
	var irow := _row(p, "Hit Feel", "How hard a blow lands: the camera's kick and the brief slow of a heavy hit. 0% turns both off")
	_impact_slider = _slider(irow, 0.0, 1.5, 0.05)
	_impact_label = _value_label(irow)
	_impact_slider.value_changed.connect(func(v: float) -> void:
		_impact_label.text = "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
		if _refreshing:
			return
		Settings.impact_scale = v
		Settings.apply())
	_staff_btn = _check(p, "Staff Strikes Up Close", "With a foe close in front of you, the first spell's button swings the staff instead of casting (a light strike, then the chain). Off: it always casts; the staff is its own button", func(v: bool) -> void:
		Settings.staff_up_close = v
		Settings.apply())
	p.add_child(_spacer(6))
	_head(p, "KEYS  ·  CONTROLLER")
	_b.host = self
	_b.build(p)
	p.add_child(_spacer(4))
	_fixed_line = _label("", DIM, 16)
	_fixed_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(_fixed_line)
	_fixed_text()


## What cannot be rebound, written for the device in hand (30 Nov, UI-2: it named keys only, and "Character tabs 1 - 4, Q E" to
## pad players, whose tabs are LT / RT and pages LB / RB).
func _fixed_text() -> void:
	if _fixed_line != null:
		_fixed_line.text = Foot.pick("Fixed: look with the mouse   ·   Esc / F2 the pause menu   ·   in the character screen, 1 - 5 the tabs and Q / E the pages",      # (30 Nov: five tabs, the Count the fifth)
			"Fixed: look with the right stick   ·   [Menu] the pause menu   ·   in the character screen, [LT] [RT] the tabs and [LB] [RB] the pages")


const Bindings := preload("res://ui/settings_bindings.gd")
const RESET_TEXT := "Reset to Defaults"
const RESET_ASK := "Reset everything?"


func _reset_lapse() -> void:
	if is_instance_valid(_reset_btn) and _reset_btn.text == RESET_ASK:
		_reset_btn.text = RESET_TEXT


## The hint line follows the focused control (pad / keys); the mouse uses the tooltips.
func _on_focus(c: Control) -> void:
	if _hint_line == null or not _root.visible or c == null or not _root.is_ancestor_of(c):
		return
	var tip := c.tooltip_text
	var n: Node = c
	while tip == "" and n.get_parent() is Control and n.get_parent() != _root:
		n = n.get_parent()
		tip = (n as Control).tooltip_text
	UiSound.play(self, "move")
	_hint_line.text = tip


func _footer() -> HBoxContainer:
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 14)
	var reset := _foot_btn("Reset to Defaults", false)
	_reset_btn = reset
	reset.tooltip_text = "Puts back every setting on every page: display, graphics, audio, view, your keys and buttons, and the HUD choices. Saved progress is kept."
	reset.pressed.connect(func() -> void:       # two-step like Erase: it wipes the keys and buttons you set
		if reset.text == RESET_ASK:
			Settings.reset_defaults()
			HudPrefs.reset()
			reset.text = RESET_TEXT
			_b.listen = ""
			_refresh()                          # (the Interface page too: Subtitles and Colour Palette kept the old choice, UI-15)
			_b.refresh()
			_fit()                              # Text Scale went back to 100% with the rest
			Events.toast.emit("Settings reset to defaults")
		else:
			reset.text = RESET_ASK
			get_tree().create_timer(4.0, true).timeout.connect(_reset_lapse))
	f.add_child(reset)
	# (30 Nov: Erase Saved Progress and Quit Game left this footer. Quitting is on the pause page and the title; a slot is
	# deleted from the title's slot list, by name (UI-16: "Erase everything?" erased one slot and never said which).)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_child(fill)
	_close_btn = _foot_btn("", true)
	_close_btn.pressed.connect(back)
	f.add_child(_close_btn)
	_name_close()
	return f


## "Close (Esc)", or "Back (B)" when Settings was reached from the pause page, in the device's words.
func _name_close() -> void:
	if is_instance_valid(_close_btn):
		_close_btn.text = "%s  (%s)" % ["Back" if _from_pause else "Close", KeyCap.pad_word(JOY_BUTTON_B) if Settings.using_pad else "Esc"]


func _on_device(_pad: bool) -> void:
	_name_close()
	_fixed_text()
	if _pause.panel != null:
		_pause.refresh_foot()
	if not _b.btns.is_empty() and _b.listen == "":
		_b.refresh()
		_b.intro()


## One footer button: every plate the same height; the primary one (Close) is the lit, wider plate.
func _foot_btn(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	_style_small(b, 19 if primary else 17)
	Med.style_button(b, 19 if primary else 17, 18, 8)
	b.custom_minimum_size = Vector2(210 if primary else 0, 48)
	if primary:
		b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	return b


# --- builders -----------------------------------------------------------------

func _label(text: String, color: Color, size: int, caps := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font if caps else UIType.body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _title(text: String, size: int, color: Color) -> Label:
	var l := _label(text, color, size, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A section head: Cinzel in gilt with an engraved rule under it.
func _head(p: VBoxContainer, text: String) -> void:
	if p.get_child_count() > 0:
		p.add_child(_spacer(8))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(_label(text, Med.GILT, 18, true))
	box.add_child(Med.rule(Color(Med.BRONZE, 0.8), false))
	p.add_child(box)


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _style_small(c: Control, size := 16) -> void:
	c.add_theme_font_override("font", _font)
	c.add_theme_font_size_override("font_size", size)


## A labelled row; `hint` shows as a tooltip on the whole row.
func _row(p: VBoxContainer, label: String, hint: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.tooltip_text = hint
	row.mouse_entered.connect(func() -> void: _hint_line.text = hint)   # captures only a String
	p.add_child(row)
	var l := _label(label, QUIET, 19)
	l.custom_minimum_size = Vector2(250, 34)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.tooltip_text = hint
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(l)
	return row


func _check(p: VBoxContainer, label: String, hint: String, on_toggle: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.tooltip_text = hint
	_row(p, label, hint).add_child(cb)
	cb.toggled.connect(func(v: bool) -> void:
		if not _refreshing:
			UiSound.play(self, "confirm")
			on_toggle.call(v))
	return cb


func _option(p: VBoxContainer, label: String, items: Array, hint: String, on_pick: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.tooltip_text = hint
	ob.custom_minimum_size = Vector2(240, 36)
	ob.add_theme_font_override("font", UIType.body())
	ob.add_theme_font_size_override("font_size", 18)
	for it in items:
		ob.add_item(String(it))
	_row(p, label, hint).add_child(ob)
	ob.item_selected.connect(func(i: int) -> void:
		if not _refreshing:
			UiSound.play(self, "confirm")
			on_pick.call(i))
	return ob


func _slider(row: HBoxContainer, lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(260, 26)
	s.value_changed.connect(func(_v: float) -> void:
		var now := Time.get_ticks_msec()
		if not _refreshing and now - _tick_ms > 45:      # a soft tick per step, not a buzz on a drag
			_tick_ms = now
			UiSound.play(self, "tick"))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Med.mark_slider_focus(s)
	row.add_child(s)
	return s


func _value_label(row: HBoxContainer) -> Label:
	var l := _label("", Med.GILT, 18)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_right = 16
	l.add_theme_stylebox_override("normal", pad)
	l.custom_minimum_size = Vector2(88, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(l)
	return l


# --- state -------------------------------------------------------------------

## A hand-changed graphics option: apply it and show the preset as Custom (or a preset it matches).
func _custom() -> void:
	var m := Settings.matching_preset()
	if m >= 0:
		Settings.quality_preset = m
	Settings.apply()
	_preset_option.select(m if m >= 0 else Settings.PRESET_NAMES.size())
	_name_custom()


## "Custom" says which preset's lighting tier it still runs (30 Nov, VIS-8: Settings.quality_preset stays at the last preset and
## LightingQuality.tier() keeps reading it, so "Custom" off Cinematic ran every High row unseen).
func _name_custom() -> void:
	_preset_option.set_item_text(Settings.PRESET_NAMES.size(), "Custom (%s lighting)" % Settings.PRESET_NAMES[clampi(Settings.quality_preset, 0, Settings.PRESET_NAMES.size() - 1)])


func _refresh() -> void:
	_refreshing = true
	_iface.refresh()
	_fullscreen_btn.button_pressed = Settings.fullscreen
	_res_option.select(Settings.window_size_index)
	_res_option.disabled = Settings.fullscreen
	_vsync_btn.button_pressed = Settings.vsync
	_monitor_option.clear()
	_monitor_option.add_item("Automatic")
	for i in DisplayServer.get_screen_count():
		_monitor_option.add_item(Settings.screen_name(i))
	_monitor_option.select(clampi(Settings.monitor + 1, 0, _monitor_option.item_count - 1))
	_fps_option.clear()
	for v: int in Settings.FPS_CHOICES:
		_fps_option.add_item(Settings.fps_choice_name(v))
	var fi := Settings.FPS_CHOICES.find(Settings.fps_limit)
	if fi < 0:
		_fps_option.add_item(str(Settings.fps_limit))      # a hand-edited value: show it as it is
		fi = _fps_option.item_count - 1
	_fps_option.select(fi)
	_native_btn.button_pressed = Settings.native_output
	_pace_note.text = _pace_text()
	var m := Settings.matching_preset()
	_preset_option.select(m if m >= 0 else Settings.PRESET_NAMES.size())
	_name_custom()
	var auto := Settings.render_scale <= 0.0
	_scale_auto_btn.button_pressed = auto
	_scale_slider.editable = not auto
	_scale_slider.value = 1.0 if auto else Settings.render_scale
	_scale_label.text = "Auto" if auto else "%d%%" % roundi(Settings.render_scale * 100.0)
	_shadow_option.select(Settings.shadow_quality)
	_fog_btn.button_pressed = Settings.fog_enabled
	_glow_btn.button_pressed = Settings.glow_enabled
	_night_btn.button_pressed = Settings.night_life
	_grade_btn.button_pressed = Settings.grade_enabled
	_ssr_btn.button_pressed = Settings.ssr_enabled
	_blur_slider.value = Settings.motion_blur
	_aa_option.select(Settings.aa_mode)
	_blur_label.text = "Off" if Settings.motion_blur <= 0.001 else "%d%%" % roundi(Settings.motion_blur * 100.0)
	for field: String in _vol:
		var v := float(Settings.get(field))
		(_vol[field][0] as HSlider).value = v
		(_vol[field][1] as Label).text = "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
	_fov_slider.value = Settings.fov
	_fov_label.text = "%d°" % int(Settings.fov)
	_sens_slider.value = Settings.mouse_sensitivity
	_sens_label.text = "%.1f" % (Settings.mouse_sensitivity / 0.0025 * 5.0)
	_stick_slider.value = Settings.stick_sensitivity
	_stick_label.text = "%.1f" % (Settings.stick_sensitivity / 2.6 * 5.0)
	_invert_btn.button_pressed = Settings.invert_y
	if not _b.btns.is_empty():
		_b.refresh()
	_bright_slider.value = Settings.brightness
	_bright_label.text = "%d%%" % roundi(Settings.brightness * 100.0)
	_rumble_slider.value = Settings.rumble
	_rumble_label.text = "Off" if Settings.rumble <= 0.001 else "%d%%" % roundi(Settings.rumble * 100.0)
	_staff_btn.button_pressed = Settings.staff_up_close
	_impact_slider.value = Settings.impact_scale
	_impact_label.text = "Off" if Settings.impact_scale <= 0.001 else "%d%%" % roundi(Settings.impact_scale * 100.0)
	_refreshing = false


## What the player will actually get, in words: the screen, its rate, and the cap that applies.
func _pace_text() -> String:
	var hz := Settings.refresh_hz()
	var cap := Settings.effective_max_fps()
	var on := "Display %d · %d Hz" % [Settings.current_screen() + 1, hz]
	var win := get_window().size
	if Settings.native_output and win.y > int(Settings.OUTPUT_BASE.y * 1.15):
		on += ". Full-Res Output draws %d x %d" % [win.x, win.y]
	var mac := OS.get_name() == "macOS"          # (30 Nov, UI-25: these lines said "macOS" on Windows and Linux too)
	if cap == 0:
		return "%s. Uncapped%s." % [on, (": macOS still shows at most %d frames a second here" % hz) if mac else ""]
	# a fixed-refresh screen (not the MacBook's ProMotion) can only show refresh/1, /2, /3 with
	# V-Sync: a frame over 1000/hz ms waits for the next refresh (144 Hz -> 72 fps)
	var vrr := "turn on Variable refresh for this monitor in macOS Displays settings" if mac else "turn on the monitor's variable refresh (G-Sync / FreeSync)"
	var fixed := "" if hz <= 120 else " A frame slower than %.1f ms waits a whole extra refresh (%d fps): %s, or turn V-Sync off." % [1000.0 / hz, hz / 2, vrr]
	if Settings.vsync and cap >= hz:
		return "%s. V-Sync: up to %d fps, no tearing.%s" % [on, cap, fixed]
	if Settings.vsync:
		return "%s. V-Sync, capped at %d fps.%s" % [on, cap, fixed]
	return "%s. Capped at %d fps (V-Sync off: may tear)." % [on, cap]


## Re-read the display state a few frames after a change (a monitor move lands asynchronously).
func _later_refresh() -> void:
	for _i in 8:
		await get_tree().process_frame
	if is_inside_tree() and _root.visible:
		_refresh()


func _show_tab(i: int) -> void:
	if _root.visible and i != _tab:
		UiSound.play(self, "tab")
	if _root.visible and not _panel.visible:
		_set_view(false)                         # (a test, or a caller, asking for a tab from the pause page)
	_tab = i
	for k in _pages.size():
		_pages[k].visible = k == i
		_tab_btns[k].set_pressed_no_signal(k == i)
	if _root.visible:
		_focus_first(_pages[i])
	_shrink.call_deferred()


## Keyboard / pad: focus the page's first control so arrows and A work straight away.
func _focus_first(n: Node) -> bool:
	for c in n.get_children():
		if c is Control and (c as Control).focus_mode == Control.FOCUS_ALL and (c is BaseButton or c is Range):
			(c as Control).grab_focus()
			return true
		if _focus_first(c):
			return true
	return false


## The window takes the height of the page showing (at least a short page, at most what the screen leaves).
func _shrink() -> void:
	if _pages.is_empty():
		return
	await get_tree().process_frame              # the pages lay out at their real width first
	await get_tree().process_frame
	var page := _pages[_tab].get_child(0) as Control
	var want := page.get_combined_minimum_size().y + 8.0
	_holder.custom_minimum_size.y = clampf(want, minf(380.0, _page_h), _page_h)


## Panel fits the window: 720 x up to 560 of tab content, smaller on small windows.
func _fit() -> void:
	MenuZoom.fit(_root)                          # Text Scale reaches the menu (ui/menu_zoom.gd); the root's own size is the room
	var vs := get_viewport().get_visible_rect().size / maxf(_root.scale.x, 0.01)     # the room the zoom leaves
	_page_h = clampf(vs.y - 400.0, 240.0, 560.0)          # title, tabs, hint line and footer take ~400
	_holder.custom_minimum_size = Vector2(minf(720.0, vs.x - 120.0), _page_h)
	_shrink.call_deferred()


# --- open / close ------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _b.listen != "" and _root.visible:
		_b.input(event)
		return
	if _root.visible and is_instance_valid(_card):
		return                                   # the brightness card has the keys (it closes on Esc / B itself)
	if event.is_action_pressed("toggle_settings"):
		if not _root.visible and get_tree().paused:
			return            # another menu has the night paused (Kindling, Journal, shop, a conversation): Esc,
			                  # F2 and Start belong to it, Settings does not stack on top
		if _root.visible:
			back()
		elif on_title:
			open()
		else:
			open_pause()
		get_viewport().set_input_as_handled()
	elif _root.visible and event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()
	elif _root.visible and not _panel.visible:
		return                                   # the pause page: its buttons take the focus keys
	elif _root.visible and event is InputEventKey and event.pressed and not event.echo:
		# Q / E (and the bumpers) flip tabs
		if (event as InputEventKey).physical_keycode == KEY_Q:
			_show_tab((_tab + TABS.size() - 1) % TABS.size())
			get_viewport().set_input_as_handled()
		elif (event as InputEventKey).physical_keycode == KEY_E:
			_show_tab((_tab + 1) % TABS.size())
			get_viewport().set_input_as_handled()
	elif _root.visible and event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_LEFT_SHOULDER or jb == JOY_BUTTON_RIGHT_SHOULDER:
			_show_tab((_tab + (1 if jb == JOY_BUTTON_RIGHT_SHOULDER else TABS.size() - 1)) % TABS.size())
			get_viewport().set_input_as_handled()


## Settings alone (the title screen, the tests, a caller that wants a tab).
func open() -> void:
	_from_pause = false
	if _open_layer():
		_set_view(false)


## The pause page (Esc / Start in the night).
func open_pause() -> void:
	if on_title:
		open()
		return
	if _open_layer():
		_set_view(true)


## The pause page's Settings button.
func show_settings() -> void:
	_from_pause = true
	_set_view(false)


## Esc / B / the Back button: from Settings reached through the pause page, back to it; else the whole menu closes.
func back() -> void:
	if _panel.visible and _from_pause and not on_title:
		_b.listen = ""
		Settings.flush()
		UiSound.play(self, "back")
		_set_view(true)
		return
	close()


func _set_view(pause: bool) -> void:
	if _pause.panel != null:
		_pause.panel.visible = pause
	_panel.visible = not pause or _pause.panel == null
	_name_close()
	_hint_line.text = ""
	if _panel.visible:
		_refresh()
		_focus_first(_pages[_tab])
		_shrink.call_deferred()
	else:
		_from_pause = false
		_pause.present()


## The layer up and the night paused; false when it may not open now (it stays as it was).
func _open_layer() -> bool:
	if _root.visible:
		return true
	if not on_title and MenuGate.blocked(self, true):
		# hollowing: the respawn does not wait for a window. A scene may be paused under it (scene_ok true): a world-running
		# scene pauses with the world now (CAM-9), so Esc in one pauses
		return false
	_root.visible = true
	_fit()
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_was_paused = get_tree().paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true   # the shade used to keep hunting while the menu was up
	UiSound.play(self, "confirm")
	return true


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	_from_pause = false
	_b.listen = ""
	UiSound.play(self, "back")
	Settings.flush()          # write out whatever the debounce is still holding
	_iface.flush()            # and hud.cfg's (a HUD slider's drag)
	# opened over the Kindling, a dialogue, the shop or the Journal (each pauses the world): leave
	# the world paused for them. Unpausing here let the night run on behind an open menu.
	get_tree().paused = _was_paused
	if _was_captured and not _was_paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # only when no other menu is open under this one
	get_viewport().gui_release_focus()


# --- the night pauses by itself (UI-20) ----------------------------------------------------------------

## The window lost focus (alt-tab mid-fight: the Gloom kept rising): the pause page opens. Not in --dev runs or the tests
## (_may_auto_pause): their windows are often unfocused. Left while the night loads or he is hollowing, when no page may open,
## it opens as soon as one may: the night began, and the Gloom rose, with nobody at the window.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
		_pause_away()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = false


var _away := false                     ## another window is in front


func _pause_away() -> void:
	if not _away or on_title or not is_inside_tree():
		return
	if _may_auto_pause():
		open_pause()
	if not _root.visible:
		get_tree().create_timer(0.5, true).timeout.connect(_pause_away)


## The pad in use was unplugged: the pause page opens until it is back (or the keyboard is used).
func _on_joy(device: int, connected: bool) -> void:
	if not connected and Settings.using_pad and device == Settings.pad_device and _may_auto_pause():
		open_pause()


## (14 Dec: it was the exported game only, OS.has_feature("template"); Luke's app runs the editor binary, so the setting
## did nothing there. Now off only for a --dev run and the tests: headless, or a zz/ harness scene.)
func _may_auto_pause() -> bool:
	if on_title or _root.visible or not is_inside_tree() or not Settings.pause_unfocused:
		return false
	if "--dev" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return false
	var tree := get_tree()
	if tree.paused or tree.current_scene == null or tree.current_scene.get_node_or_null("LoadingScreen") != null \
			or tree.current_scene.scene_file_path.begins_with("res://zz/"):
		return false
	return tree.get_first_node_in_group(Groups.PLAYER) != null
