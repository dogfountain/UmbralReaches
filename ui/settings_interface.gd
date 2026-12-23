extends RefCounted
## The Interface page of the settings menu (ui/settings_menu.gd), its fifth tab (30 Nov, UI audit UI-11: the HUD's look sat on
## Display, Guidance, Comfort and Minimap Tracking on Controls among 32 binding rows, and the docs sent testers to a
## "Settings > Interface" that did not exist). Everything about what the screen shows and how it reads: the HUD, text and scale,
## guidance and the scenes, comfort and accessibility, the minimap's tracking. `host` is the menu (it lends its row builders and
## styling); refresh() puts every control back to the saved values (a reset). Load by path (no class_name).

const HudPrefs := preload("res://ui/hud_prefs.gd")
const Access := preload("res://ui/access.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const Med := preload("res://ui/medieval_style.gd")
const MenuZoom := preload("res://ui/menu_zoom.gd")
const HOLD_TOGGLE := ["Hold", "Toggle"]

var host: Variant                      ## the settings menu
var _checks := {}                      ## CheckButton -> the HudPrefs choice it shows ("unit_frames", ... or "track:quests"), or "s:<Settings field>"
var _options := {}                     ## OptionButton -> "compass" / "markers" / "subtitles" / "palette" / "sprint" / "guard"
var _sliders := {}                     ## field -> [HSlider, Label, "hud"|"settings"]


func build(p: VBoxContainer) -> void:
	HudPrefs.ensure()
	host._head(p, "HEADS-UP DISPLAY")
	_hud_check(p, "Unit Frames", "Your frame, your target's and a boss's. Off: plain Wounds and Gloom bars (a boss's own bar still shows in its fight)", "unit_frames")
	_hud_check(p, "Combat Text", "The wounds a blow opens and a kill closes, at your shoulder", "combat_text")
	_hud_check(p, "Enemy Health Bars & Plates", "Off: only the foe you are locked on to shows its bar and frame. On: a health bar over every foe, and the target frame for any foe you strike.", "enemy_plates")
	_option(p, "Compass Detail", ["Minimal", "Standard", "Full"], "Minimal: your objective and danger only. Standard: also the nearest fire when you need one, near places and landmarks as faint ticks. Full: more of each, further out.", "compass")
	_hud_check(p, "Crosshair", "The aim mark at the middle of the screen. Spells fly to it", "crosshair")
	_slider(p, "HUD Opacity", "How solid the gauges, the compass, the minimap and the frames are drawn. The prompts and the words on screen stay whole", "opacity", 0.4, 1.0, 0.05, "hud")
	_option(p, "HUD Width", HudPrefs.HUD_WIDTH_NAMES, "Full Screen: the frames, the minimap and the XP strip sit in the screen's corners. 16:9: on a wider screen they keep to a 16:9 band in the middle, with the marks of foes out of view", "hud_width")
	_hud_check(p, "HUD Rests While Exploring", "The wanderer's frame, the spell bar, the XP strip and the minimap fade out while the night is quiet and come back the moment something hunts you, you cast, or a bar runs low. The objective, the waypoint and the prompts stay", "immersion")
	host._head(p, "TEXT AND SCALE")
	_slider(p, "Text Scale", "The size of the words: the objective, toasts, lessons and subtitles, the conversation, and every menu (a menu grows as a whole, as far as the window has room)", "text_scale", 0.85, 1.5, 0.05, "settings")
	_slider(p, "Interface Scale", "The whole interface, HUD and menus. 100% fits it to the window, so a small window no longer shrinks it; larger stops where the menus would no longer fit", "ui_scale", 0.85, 1.25, 0.05, "settings")
	_option(p, "Subtitles", Access.STYLES, "How the narration is drawn: standard, a solid plate with brighter ink, or larger type", "subtitles")
	host._head(p, "GUIDANCE")
	_hud_check(p, "Guidance", "A new game's first act: the next step kept on screen and announced, the controls named the first time they matter, and Hearthward's people pointing the way. Off: none of it", "guide")
	_option(p, "Guidance Marks", HudPrefs.MARKS_NAMES, "Full: the mark over the place you follow, with its distance, and the trail on the ground. Compass Only: its mark on the compass alone. Off: no mark anywhere (the objective still names the step)", "markers")
	_hud_check(p, "Opening Shot", "A new game opens with the Last Lantern: about 45 seconds of the sky and the village before you take the staff. Hold the interact key to skip it", "opening")
	_settings_check(p, "Cinematics", "The night's scenes: a keeper's rise, the first fire, the ending. Off: they are skipped and the play camera stays", "cinematics")
	_settings_check(p, "Conversation Camera", "A conversation frames the one you speak to. Off: the camera stays behind you", "talk_camera")
	var row: HBoxContainer = host._row(p, "Control Prompts", "The one-line hints that appear the first time a control matters (a ledge, a foe in range...), shown again")
	var again := Button.new()
	again.text = "Show Again"
	host._style_small(again, 17)
	Med.style_button(again, 17, 16, 5)
	again.pressed.connect(func() -> void:
		UiSound.play(host, "confirm")
		HudPrefs.card_request += 1
		Events.toast.emit("The control prompts will show again when each matters."))
	row.add_child(again)
	host._head(p, "COMFORT AND ACCESSIBILITY")
	_hud_check(p, "Reduce Camera Shake", "Blows, casts and landings no longer shake or kick the camera, and its strafe roll, the sprint's widening, the landing dip and the scenes' handheld drift are held still (Controls > Hit Feel sets how hard a blow lands)", "reduce_shake")
	_hud_check(p, "Reduce Flashes", "The brightest flashes (lightning, the eclipse, spell bursts, the photo shutter) are dimmed to a quarter", "reduce_flash")
	_option(p, "Colour Palette", Access.PALETTES, "Colour-blind safe: the danger scale and enemy telegraphs use blue, yellow, orange and magenta instead of green and red", "palette")
	_settings_check(p, "Pause When Unfocused", "The night pauses (the pause menu opens) when the game's window loses focus or the controller is unplugged", "pause_unfocused")
	_option(p, "Sprint", HOLD_TOGGLE, "Hold: the wanderer runs while the key is down. Toggle: a press sets him running, the next press or standing still stops him. (A controller's stick click always toggles)", "sprint")
	_option(p, "Guard", HOLD_TOGGLE, "Hold: the guard stands while the key is down. Toggle: a press raises it, the next lowers it. Its first instant parries either way", "guard")
	host._head(p, "MINIMAP TRACKING")
	for k: String in HudPrefs.TRACK:
		var key := k
		var cb: CheckButton = host._check(p, String(HudPrefs.TRACK_NAMES.get(k, k.capitalize())), "Shown on the minimap", func(v: bool) -> void:
			HudPrefs.set_track(key, v))
		_checks[cb] = "track:" + k
	refresh()


func _hud_check(p: VBoxContainer, label: String, hint: String, what: String) -> void:
	var cb: CheckButton = host._check(p, label, hint, func(v: bool) -> void:
		_set_pref(what, v)
		HudPrefs.save())
	_checks[cb] = what


## HudPrefs' statics by name (each written out: the script's static vars are not set through Object.set here).
static func _set_pref(what: String, v: Variant) -> void:
	match what:
		"unit_frames": HudPrefs.unit_frames = bool(v)
		"combat_text": HudPrefs.combat_text = bool(v)
		"enemy_plates": HudPrefs.enemy_plates = bool(v)
		"crosshair": HudPrefs.crosshair = bool(v)
		"immersion": HudPrefs.immersion = bool(v)
		"guide": HudPrefs.guide = bool(v)
		"opening": HudPrefs.opening = bool(v)
		"reduce_shake": HudPrefs.reduce_shake = bool(v)
		"reduce_flash": HudPrefs.reduce_flash = bool(v)
		"opacity": HudPrefs.opacity = clampf(float(v), 0.4, 1.0)


static func _get_pref(what: String) -> Variant:
	match what:
		"unit_frames": return HudPrefs.unit_frames
		"combat_text": return HudPrefs.combat_text
		"enemy_plates": return HudPrefs.enemy_plates
		"crosshair": return HudPrefs.crosshair
		"immersion": return HudPrefs.immersion
		"guide": return HudPrefs.guide
		"opening": return HudPrefs.opening
		"reduce_shake": return HudPrefs.reduce_shake
		"reduce_flash": return HudPrefs.reduce_flash
		"opacity": return HudPrefs.opacity
	return true


func _settings_check(p: VBoxContainer, label: String, hint: String, field: String) -> void:
	var cb: CheckButton = host._check(p, label, hint, func(v: bool) -> void:
		Settings.set(field, v)
		Settings.apply())
	_checks[cb] = "s:" + field


func _option(p: VBoxContainer, label: String, items: Array, hint: String, what: String) -> void:
	var ob: OptionButton = host._option(p, label, items, hint, func(i: int) -> void:
		match what:
			"compass": HudPrefs.compass_density = i
			"markers": HudPrefs.markers = i
			"subtitles": HudPrefs.subtitle_style = i
			"palette": HudPrefs.palette = i
			"hud_width": HudPrefs.hud_width = i
			"sprint", "guard":
				Settings.set(what + "_toggle", i == 1)    # settings.cfg, not hud.cfg
				Settings.apply()
				return
		HudPrefs.save())
	_options[ob] = what


func _slider(p: VBoxContainer, label: String, hint: String, field: String, lo: float, hi: float, step: float, owner: String) -> void:
	var row: HBoxContainer = host._row(p, label, hint)
	var sl: HSlider = host._slider(row, lo, hi, step)
	var lab: Label = host._value_label(row)
	if field == "text_scale":
		# the menu is refitted when the drag ends: growing under the pointer, it would carry the slider away from it
		sl.drag_started.connect(func() -> void: _dragging = true)
		sl.drag_ended.connect(func(_moved: bool) -> void:
			_dragging = false
			_refit())
	sl.value_changed.connect(func(v: float) -> void:
		lab.text = "%d%%" % roundi(v * 100.0)
		if host._refreshing:
			return
		if owner == "hud":
			_set_pref(field, v)
			save_soon()
		else:
			var was: float = Settings.ui_factor()
			Settings.set(field, v)
			Settings.apply()
			# (9 Dec) at 1280 x 720 the fit already draws the interface as large as the menus allow, so above 100% the slider
			# moved and nothing did, with no word why: a step that changes nothing says so on the hint line
			if field == "ui_scale" and is_equal_approx(was, Settings.ui_factor()):
				host._hint_line.text = "The interface is already as large as this window fits. A larger window gives the scale more room."
			if field == "text_scale" and not _dragging:
				_refit())
	_sliders[field] = [sl, lab, owner]


var _dragging := false                 ## the Text Scale slider is held by the pointer


## Text Scale moved: this menu takes its new size at once, and says so when the window lets it grow no further.
func _refit() -> void:
	host._fit()
	var rows: float = host.get_viewport().get_visible_rect().size.y
	if Settings.text_scale > MenuZoom.zoom(rows) + 0.001:
		host._hint_line.text = "The menus are already as large as this window fits. The words in the night still grow."


## A slider's drag writes hud.cfg once it rests (14 Dec: every value_changed wrote the file, dozens a second while dragged);
## the menu's close() flushes what is still held.
var _save_pending := false


func save_soon() -> void:
	if _save_pending:
		return
	_save_pending = true
	host.get_tree().create_timer(0.4, true).timeout.connect(flush)


func flush() -> void:
	if _save_pending:
		_save_pending = false
		HudPrefs.save()


## Every control back to what is saved (the menu is filling, or Reset to Defaults ran).
func refresh() -> void:
	HudPrefs.ensure()
	for cb: CheckButton in _checks:
		var what: String = _checks[cb]
		var on := true
		if what.begins_with("track:"):
			on = bool(HudPrefs.track.get(what.trim_prefix("track:"), true))
		elif what.begins_with("s:"):
			on = bool(Settings.get(what.trim_prefix("s:")))
		else:
			on = bool(_get_pref(what))
		cb.set_pressed_no_signal(on)
	for ob: OptionButton in _options:
		match String(_options[ob]):
			"compass": ob.select(HudPrefs.compass_density)
			"markers": ob.select(HudPrefs.markers)
			"subtitles": ob.select(HudPrefs.subtitle_style)
			"palette": ob.select(HudPrefs.palette)
			"hud_width": ob.select(HudPrefs.hud_width)
			"sprint", "guard": ob.select(1 if bool(Settings.get(String(_options[ob]) + "_toggle")) else 0)
	for field: String in _sliders:
		var e: Array = _sliders[field]
		var v := float(_get_pref(field)) if String(e[2]) == "hud" else float(Settings.get(field))
		(e[0] as HSlider).set_value_no_signal(v)
		(e[1] as Label).text = "%d%%" % roundi(v * 100.0)
