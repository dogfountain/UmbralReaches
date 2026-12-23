extends CanvasLayer
## HUD: Gloom meter, interaction prompt, toasts, zone title card, controls hint, debug stats, Hollowed fade.
## Built in code so layout stays in one file; the base canvas is 1920x1080 and scales with the window.
## The Gloom meter lives in the wanderer's frame (ui/unit_frames.gd, with the target and boss frames and the cast bar), beside
## combat text (ui/combat_text.gd) and an XP strip (ui/xp_bar.gd, only once XP exists). The plain bar is the fallback when the
## frames are switched off in settings. (30 Nov, UI audit UI-10: the r33 layout was borrowed from an MMO's interface, which
## docs/PILLARS.md names as "not this game". It now rests by default while the night is quiet (Settings > Interface > HUD Rests
## While Exploring, ui/hud_rest.gd), its opacity is the player's (HUD Opacity), and the guidance marks can be cut to the compass
## or turned off (Guidance Marks). What the dark is doing stays on screen: the Gloom, the prompts, the objective.)
## the controls card is gone. A one-line prompt shows the first time each action matters (a ledge,
## a foe in range...), once per save (Hints.once). Every transient line of text goes through the
## TextDirector (ui/text_director.gd): lanes, priorities, one banner at a time.

const Med := preload("res://ui/medieval_style.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const LANTERN := Color("#FFB347")
const EMBER := Color("#FF5A1F")
const QUIET := Color(Med.BONE, 0.9)
## "[E]  Talk to the keep": the key and the words of a world prompt (compiled once, not on every prompt change; 30 Nov)
static var _prompt_re := RegEx.create_from_string("^\\[([^\\]]+)\\]\\s*(.*)$")

const BOOT_DIAG := preload("res://core/debug/boot_diag.gd")

var _font: Font
var _build_line := ""
var _bench_line := ""
var _bar: GloomBar
var _plain: Control                    ## the plain bars together (Unit Frames off)
var _wounds_bar: GloomBar
var _prompt: Label
var _prompt_row: HBoxContainer           ## the cap and the words, faded together
var _prompt_cap: Control
var _prompt_gap: Control                 ## a prompt's second action (held): the gap, its key cap with a fill ring, its words
var _prompt_alt_cap: Control
var _prompt_alt: Label
var _hold_k := 0.0                       ## the ring's fill as last drawn (PlayerInteraction.hold_k)
var _title: Label
var _cards: Control                  ## the title card's layer (over the fade)
var _subtitle: Label
var _debug: Label
var _fade: ColorRect
var _prompt_tw: Tween
var _debug_t := 0.0
var _measure_rid: RID
# r29 (critique B): the first minutes. The title card and the controls used to play out under the
# loading screen (title gone, hint half faded by the time the night shows); the hint was one 200-
# character keyboard-only line that ran under the objectives and stayed up over every menu.
var _pad := false                 ## the last input came from a gamepad: the card and tips use pad names
var _seen_capture := false        ## the mouse has been captured once (menus free it: a "menu open" cue)
var _life := 0.0
var _ui: Control                  ## everything but the fade
var _dim: Control                 ## the gauges, marks and strips: HudPrefs.opacity
var _compass: Control
var _minimap: Control
var _td: Node                     ## the text arbiter (ui/text_director.gd)
var _tip_check := 0.0
var _sprint_t := 0.0
var _aim: Control
var _gloom_label: Label
var _gauges: Control                    ## the corner gauges (frames, minimap, XP strip): inset by HudPrefs.safe_inset (HUD Width)
var _inset := 0.0
var _card_req := 0
var _air_t := 0.0
const HudRest := preload("res://ui/hud_rest.gd")
const HudPrefs := preload("res://ui/hud_prefs.gd")
const Hints := preload("res://ui/hints.gd")
const TextDirector := preload("res://ui/text_director.gd")
const LootWindow := preload("res://ui/loot_window.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const Guide := preload("res://core/story/guide.gd")
const QuestTrack := preload("res://core/story/quest_track.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")


class Crosshair extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var col := Color(0.92, 0.88, 1.0, 0.78)
		var dim := Color(0.04, 0.03, 0.08, 0.45)
		var gap := 5.0
		var arm := 8.0
		var ends: Array[Vector2] = [
			Vector2(-gap - arm, 0.0), Vector2(-gap, 0.0),
			Vector2(gap, 0.0), Vector2(gap + arm, 0.0),
			Vector2(0.0, -gap - arm), Vector2(0.0, -gap),
			Vector2(0.0, gap), Vector2(0.0, gap + arm),
		]
		for i in range(0, ends.size(), 2):
			draw_line(c + ends[i], c + ends[i + 1], dim, 3.2)
			draw_line(c + ends[i], c + ends[i + 1], col, 1.5)
		draw_circle(c, 2.1, dim)
		draw_circle(c, 1.15, col)


class GloomBar extends Control:
	var value := 0.0
	var pulse := 0.0
	var tint := Color.TRANSPARENT      ## one colour whatever it holds (the Wounds' bar); the Gloom's turns to fire as it fills

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.03, 0.02, 0.012, 0.85))
		var t := value
		var fill := Color("#A98BFF").lerp(Color("#FF5A1F"), smoothstep(0.5, 1.0, t)) if tint.a <= 0.0 else tint
		if t > 0.75 and tint.a <= 0.0:
			fill = fill.lightened(0.25 * (0.5 + 0.5 * sin(pulse * 9.0)))
		draw_rect(Rect2(Vector2(2, 2), Vector2((size.x - 4.0) * t, size.y - 4.0)), fill)
		for i in range(1, 4):   # quarter ticks
			var x := size.x * i / 4.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0, 0, 0, 0.6), 2.0)
		draw_rect(r, Color(0.05, 0.03, 0.015), false, 3.0)               # forged rim: dark outline, bronze edge, rivets at the ends
		draw_rect(r.grow(-1.0), Color(Med.BRONZE, 0.95), false, 1.5)
		for rx in [2.0, size.x - 2.0]:
			draw_circle(Vector2(rx, size.y * 0.5), 2.2, Med.BRONZE.lightened(0.3))


func _ready() -> void:
	layer = 10
	add_to_group(&"hud")                         # ui/hints.gd finds the tip line here
	process_mode = Node.PROCESS_MODE_ALWAYS     # the card and the crosshair step aside while the tree is paused
	_font = load("res://ui/fonts/Cinzel.ttf")
	var outer := Control.new()                  # the fade sits here, over the whole HUD (root) so an opening can hide the HUD alone
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(outer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(root)
	_ui = root

	_td = TextDirector.new()
	_td.name = "TextDirector"
	add_child(_td)
	_td.build(outer, _font)
	_td.bumped.connect(_on_text_bumped)
	HudPrefs.ensure()
	_card_req = HudPrefs.card_request
	# (30 Nov, UI-10: Settings > Interface > HUD Opacity) every gauge, mark and strip sits under one node whose alpha is the
	# player's; the world prompt (added to root after it, so drawn over it) and the text lanes (outer) stay whole: what to press
	# and what is said never fade.
	var dim := Control.new()
	dim.name = "Dimmed"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	_dim = dim
	_dim.modulate.a = HudPrefs.opacity
	# the plain bars, for Unit Frames off: the two that kill you, the Wounds left (the frame's own red) over the Gloom held
	_plain = Control.new()
	_plain.position = Vector2(48, 36)
	_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(_plain)
	_label(_plain, "WOUNDS", 22, QUIET)
	_wounds_bar = GloomBar.new()
	_wounds_bar.tint = Color(0.6, 0.09, 0.09)
	_wounds_bar.position = Vector2(0, 36)
	_wounds_bar.size = Vector2(380, 16)
	_plain.add_child(_wounds_bar)
	_gloom_label = _label(_plain, "GLOOM", 22, QUIET)
	_gloom_label.position = Vector2(0, 58)
	_bar = GloomBar.new()
	_bar.position = Vector2(0, 94)
	_bar.size = Vector2(380, 16)
	_plain.add_child(_bar)

	# the world prompt: the key on a painted cap (ui/key_cap.gd), then what it does ("[E]  Talk to the keep")
	_prompt_row = HBoxContainer.new()
	_prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_row.add_theme_constant_override("separation", 12)
	_prompt_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_row.offset_top = -244          # over the player's cast bar (which sits over the hotbar)
	_prompt_row.offset_bottom = -202
	_prompt_row.offset_left = -500
	_prompt_row.offset_right = 500
	_prompt_row.modulate.a = 0.0
	root.add_child(_prompt_row)
	_prompt = _label(_prompt_row, "", 30, LANTERN, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# (30 Nov: a second action held on the same key, "[E]  Tend the fire   [E]  Hold: Make camp", gets its own cap, ringed as
	# the hold fills; it was a "hold:" tail on the words, with nothing to say how long to hold.)
	_prompt_gap = Control.new()
	_prompt_gap.custom_minimum_size = Vector2(22, 0)
	_prompt_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_gap.visible = false
	_prompt_row.add_child(_prompt_gap)
	_prompt_alt = _label(_prompt_row, "", 26, QUIET, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt_alt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_prompt_alt.visible = false

	# the title card lives over the fade, not under the HUD: the opening plays it while the HUD is still away
	_cards = Control.new()
	_cards.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_cards)
	_title = _label(_cards, "", 64, Med.GILT, HORIZONTAL_ALIGNMENT_CENTER)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_top = 250
	_title.offset_bottom = 340
	_title.offset_left = -900
	_title.offset_right = 900
	_subtitle = _label(_cards, "", 26, Med.BONE, HORIZONTAL_ALIGNMENT_CENTER)
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_subtitle.offset_top = 340
	_subtitle.offset_bottom = 380
	_subtitle.offset_left = -900
	_subtitle.offset_right = 900
	_title.modulate.a = 0.0
	_subtitle.modulate.a = 0.0
	Events.zone_entered.connect(_on_zone)

	_pad = Settings.using_pad
	Settings.input_device_changed.connect(_on_device)

	var rest := Control.new()                    # the gauges that rest in immersion mode (ui/hud_rest.gd)
	rest.name = "Gauges"
	rest.set_anchors_preset(Control.PRESET_FULL_RECT)
	rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(rest)
	_gauges = rest
	var bar := Hotbar.new()
	bar.name = "Hotbar"
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_top = -136
	bar.offset_bottom = -30
	rest.add_child(bar)
	root.add_child(load("res://core/story/objective_line.gd").new())  # objective lines (core/story, story agent): words, kept whole (not dimmed)
	_compass = load("res://ui/compass.gd").new()
	dim.add_child(_compass)                                           # heading strip + beacon/brazier markers (ENS art pass)
	dim.add_child(load("res://ui/waypoint.gd").new())                 # the guide's mark over the next step's place (core/story/guide.gd)
	_minimap = load("res://ui/minimap.gd").new()
	rest.add_child(_minimap)                                           # round minimap, bottom right; N: near / wide / off (r32)
	rest.add_child(load("res://ui/xp_bar.gd").new())                   # r33: XP strip along the bottom, once XP exists
	rest.add_child(load("res://ui/unit_frames.gd").new())              # r33: player / target / boss frames, cast bar
	dim.add_child(load("res://ui/combat_text.gd").new())              # r33: the wanderer's side of a fight, as text
	dim.add_child(load("res://ui/threat_cues.gd").new())              # a foe winding up out of view: a painted mark at the edge
	var hr := HudRest.new()
	hr.name = "HudRest"
	add_child(hr)
	hr.setup(rest, _compass)

	_debug = _label(root, "", 18, QUIET, HORIZONTAL_ALIGNMENT_RIGHT)
	_debug.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_debug.offset_left = -520
	_debug.offset_right = -40
	_debug.offset_top = 32
	_debug.offset_bottom = 380
	_debug.visible = false
	_debug.add_theme_font_override("font", ThemeDB.fallback_font)
	# Which build is this? The version from project settings. (30 Nov: the "baked" stamp read the retired stair's bake_info.gd,
	# a zone the game no longer builds, so it described nothing that runs.)
	_build_line = "v%s" % ProjectSettings.get_setting("application/config/version", "?")

	var aim := Crosshair.new()
	_aim = aim
	aim.name = "Crosshair"
	aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim.offset_left = -24
	aim.offset_top = -24
	aim.offset_right = 24
	aim.offset_bottom = 24
	dim.add_child(aim)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.visible = false                      # shown only while black or fading: clear, it was a full-screen blend every frame
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_fade)
	outer.move_child(_cards, -1)                 # over the black, so the card can play on it

	# a new game opens on black with no HUD: the story (core/story/story.gd _opening) lifts it in beats
	HudPrefs.reset_stage()
	if HudPrefs.new_game_open_cached():
		hold_opening(true)
	Events.gloom_changed.connect(_on_gloom)
	Events.interact_hint.connect(_on_hint)
	Settings.changed.connect(func() -> void: TextDirector.rescale(self))
	Events.toast.connect(_on_toast)
	Events.hollowed.connect(_on_hollowed)
	Events.respawned.connect(_on_respawned)
	Events.benchmark_done.connect(func(summary: String) -> void: _bench_line = "BENCH  " + summary)
	_measure_rid = get_viewport().get_viewport_rid()          # (timed only while the readout is up: see the toggle)
	Settings.apply_picture()                     # the player's brightness on this night's environment (Settings > Display; UI-4)


func _label(parent: Control, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", _font)
	TextDirector.scaled(l, size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


## What the first-steps line teaches, once each is done it is struck from the line (and from the save).
var _did := {}
var _taught := false                   ## tip_move was learned at the last look


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_did["look"] = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5 \
			and ((event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_X or (event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y):
		_did["look"] = true
	elif event.is_pressed() and not event.is_echo():
		for a: String in ["move_forward", "move_left", "move_back", "move_right"]:
			if event.is_action(a):
				_did["move"] = true
		if event.is_action("sprint"):
			_did["sprint"] = true
		if event.is_action("jump"):
			_did["jump"] = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		_debug.visible = not _debug.visible
		RenderingServer.viewport_set_measure_render_time(_measure_rid, _debug.visible)   # render timing costs a little every frame: only while it is read
		_debug_t = 1.0
		get_viewport().set_input_as_handled()


## The device in hand (Settings tracks it: F, r29): the card and the tips name its buttons.
func _on_device(pad: bool) -> void:
	if pad != _pad:
		_pad = pad


func _process(delta: float) -> void:
	var legacy := not HudPrefs.unit_frames     # r33: the frames carry the Gloom; the old bar is the fallback
	HudPrefs.note_gloom(_bar.value)
	_plain.visible = legacy
	_bar.visible = legacy and HudPrefs.gloom_known()
	_gloom_label.visible = _bar.visible
	if legacy:
		var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		var left := 1.0 - clampf(p.wounds / maxf(p.wounds_max, 0.001), 0.0, 1.0) if p != null else 1.0
		if not is_equal_approx(left, _wounds_bar.value):
			_wounds_bar.value = left
			_wounds_bar.queue_redraw()
	_stage_tick(delta)
	if HudPrefs.card_request != _card_req:
		_card_req = HudPrefs.card_request
		show_card()
	if not is_equal_approx(_dim.modulate.a, HudPrefs.opacity):
		_dim.modulate.a = HudPrefs.opacity
	var inset := HudPrefs.safe_inset(get_viewport().get_visible_rect().size)
	if not is_equal_approx(inset, _inset):
		_inset = inset                              # HUD Width: the gauges and the plain Gloom bar stand in from the edges
		_gauges.offset_left = inset
		_gauges.offset_right = -inset
		_plain.position.x = 48.0 + inset
	_prompt_row.visible = not _loot_open()      # the world prompt belongs to the world: under the loot window it was a ghost behind the hotbar
	_hold_ring_tick()
	_bar.pulse += delta
	if _bar.value > 0.75 or not is_equal_approx(_bar.value, _bar.get_meta("drawn", -1.0)):
		_bar.set_meta("drawn", _bar.value)
		_bar.queue_redraw()                  # only the pulse (or a change) needs a redraw
	_life += delta
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_seen_capture = true
	if _aim:
		# no crosshair over a menu or a conversation. (30 Nov, UI-9: it was hidden under any lesson too, 5.6-8 s, so the first
		# fight's "Rift Bolt" lesson took away the aim it was teaching; spells aim at the crosshair, core/skills/aim.gd.)
		# Every menu and the dialogue pause the tree; a free mouse alone (focus lost) still casts by key, so it keeps the aim.
		_aim.visible = not get_tree().paused and HudPrefs.crosshair
	if _debug == null or not is_instance_valid(_debug) or not _debug.visible:   # (a window resize rebuilds the HUD and frees it for a frame)
		return
	_debug_t += delta
	if _debug_t < 0.25:
		return
	_debug_t = 0.0
	_refresh_debug()


func _refresh_debug() -> void:
	var vp := get_viewport()
	var win := get_window().size
	var scale_3d := vp.scaling_3d_scale
	var out := Vector2(win)
	if get_window().content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		out = vp.get_visible_rect().size     # the reduced output on 4K / Retina (Zone._apply_output)
	var buf := Vector2i(roundi(out.x * scale_3d), roundi(out.y * scale_3d))
	var fps := maxi(Engine.get_frames_per_second(), 1)
	var diag: String = BOOT_DIAG.summary if BOOT_DIAG != null else "diag script missing"
	_debug.text = "%d fps  ·  frame %.1f ms\nGPU %.2f ms  ·  render CPU %.2f ms\nprocess %.2f ms  ·  physics %.2f ms\n%d draw calls  ·  %s primitives\n3D %dx%d @ %d%%  ·  window %dx%d\n%d light zones\n%s  ·  %s\n%s\n%s\n%s" % [
		fps,
		1000.0 / float(fps),
		RenderingServer.viewport_get_measured_render_time_gpu(_measure_rid),
		RenderingServer.viewport_get_measured_render_time_cpu(_measure_rid),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		String.num_int64(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))),
		buf.x, buf.y, roundi(scale_3d * 100.0), win.x, win.y,
		LightGrid.count(),
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_current_rendering_method(),
		_build_line, _bench_line, diag]


func _on_gloom(value: float, max_value: float) -> void:
	_bar.value = value / max_value


func _on_hint(text: String) -> void:
	if _prompt_tw:
		_prompt_tw.kill()
	_prompt_tw = create_tween()
	if text == "":
		_prompt_tw.tween_property(_prompt_row, "modulate:a", 0.0, 0.25)
		return
	# "[E]  Talk to the keep": the key goes on a painted cap
	var m := _prompt_re.search(text)
	if is_instance_valid(_prompt_cap):
		_prompt_cap.queue_free()
		_prompt_cap = null
	if is_instance_valid(_prompt_alt_cap):
		_prompt_alt_cap.queue_free()
		_prompt_alt_cap = null
	_prompt_gap.visible = false
	_prompt_alt.visible = false
	if m != null:
		var key := m.get_string(1)
		var caps: Array = KeyCap.for_action("interact", _pad) if key == Interactable.prompt_key() else [["cap", key]]
		var words := m.get_string(2)
		var cut := words.find(PlayerInteraction.HOLD_SEP)
		var alt := ""
		if cut >= 0:
			alt = words.substr(cut + PlayerInteraction.HOLD_SEP.length())
			words = words.substr(0, cut)
		if not caps.is_empty():
			var c: Array = caps[0]
			_prompt_cap = KeyCap.make(String(c[0]), String(c[1]), 40.0)
			_prompt_row.add_child(_prompt_cap)
			_prompt_row.move_child(_prompt_cap, 0)
			if alt != "":
				# the same key again (the hold is on it), ringed: the ring fills over Interactable.HOLD_ALT
				_prompt_alt_cap = KeyCap.make(String(c[0]), String(c[1]), 40.0)
				_prompt_row.add_child(_prompt_alt_cap)
				_prompt_row.move_child(_prompt_alt_cap, _prompt_alt.get_index())
				var ring := Control.new()
				ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ring.set_anchors_preset(Control.PRESET_FULL_RECT)
				_prompt_alt_cap.add_child(ring)
				ring.draw.connect(_draw_hold_ring.bind(ring))
				_hold_k = 0.0
		if alt != "":
			_prompt_gap.visible = true
			_prompt_alt.visible = true
			_prompt_alt.text = "Hold: " + alt
		_prompt.text = words
	else:
		_prompt.text = text
	_prompt_tw.tween_property(_prompt_row, "modulate:a", 1.0, 0.25)


## The hold ring round the second action's cap: a dim track, lit clockwise from the top as the key is held.
func _draw_hold_ring(ring: Control) -> void:
	var c := ring.size * 0.5
	var r := maxf(ring.size.x, ring.size.y) * 0.5 + 6.0
	ring.draw_arc(c, r, 0.0, TAU, 40, KeyCap.DIM, 5.0, true)
	ring.draw_arc(c, r, 0.0, TAU, 40, Color(LANTERN, 0.22), 2.0, true)
	if _hold_k > 0.0:
		ring.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * _hold_k, maxi(4, roundi(40.0 * _hold_k)), LANTERN, 3.0, true)


## The hold's fill, read off the wanderer while a second action's cap is up (a redraw only when it moves).
func _hold_ring_tick() -> void:
	if not is_instance_valid(_prompt_alt_cap) or _prompt_alt_cap.get_child_count() == 0:
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	var k := p.interaction.hold_k() if p != null else 0.0
	if not is_equal_approx(k, _hold_k):
		_hold_k = k
		(_prompt_alt_cap.get_child(0) as Control).queue_redraw()


## Toasts go through the text director: it queues them (two at most on screen, bottom left corner),
## holds them while narration, a dialogue box or a lock-on fight has the screen, and writes them in
## sentence case.
func _on_toast(text: String) -> void:
	if text != "":
		_td.post_toast(text)


func _on_hollowed() -> void:
	var n := 1
	var p := get_tree().get_first_node_in_group(Groups.PLAYER)
	if p:
		n = int(p.get("hollow_count"))
	if n <= 1:
		_on_toast("Hollowed.")
	else:
		_on_toast("Hollowed. The dark has taken you %d times." % n)
	_fade.visible = true
	create_tween().tween_property(_fade, "color:a", 1.0, 0.6)


func _on_respawned(_at: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 1.0).set_delay(0.2)
	tw.tween_callback(_fade_settle)


## The black is drawn only while it shows.
func _fade_settle() -> void:
	_fade.visible = _fade.color.a > 0.0


func _on_zone(title: String, subtitle: String, opening := false) -> void:
	if Travel.returning:
		Travel.returning = false
		return
	if _opening_hold and not opening:
		_card_after = [title, subtitle]          # the card waits for the opening: it plays when the HUD arrives
		return
	# the night's title card waits for the loading screen to lift, and for the text director's banner lane
	# (narration, a dialogue box or a fight hold it)
	_title_pending += 1
	var cover := _loading_cover()
	if cover:
		await cover.tree_exited
		if not is_inside_tree():
			return
		await get_tree().create_timer(0.35).timeout
	var tries := 0
	while is_inside_tree() and not _td.can_begin(&"title") and tries < 60:
		tries += 1
		await get_tree().create_timer(0.25).timeout
	_title_pending -= 1
	if not is_inside_tree():
		return
	_td.begin(&"title", 6.8, Rect2(_td.lane_rect(&"banner").position, Vector2(1100.0, 280.0)), true)
	_title.text = title
	_subtitle.text = subtitle
	_title.modulate.a = 0.0
	_subtitle.modulate.a = 0.0
	var tt := create_tween()
	_title_tw = tt
	tt.tween_interval(0.4)
	tt.tween_property(_title, "modulate:a", 1.0, 0.8)
	tt.parallel().tween_property(_subtitle, "modulate:a", 1.0, 1.0)
	tt.tween_interval(3.2)
	tt.tween_property(_title, "modulate:a", 0.0, 1.0)
	tt.parallel().tween_property(_subtitle, "modulate:a", 0.0, 1.0)


## A higher post took the banner lane (a boss's title): the zone card on screen fades out at once.
func _on_text_bumped(kind: StringName) -> void:
	if kind != &"title" or _title_tw == null or not _title_tw.is_valid():
		return
	_title_tw.kill()
	var tw := create_tween()
	_title_tw = tw
	tw.tween_property(_title, "modulate:a", 0.0, 0.3)
	tw.parallel().tween_property(_subtitle, "modulate:a", 0.0, 0.3)


var _title_pending := 0            ## title cards waiting for the loading screen to lift
var _title_tw: Tween


## r35: a zone title card is waiting for the loading screen or still on screen (its whole tween, fade
## out included). The place banners (discovery_banner.gd, codex.gd) hold while this is true. They are
## built after the arrival card is called, so they never heard it, and "HEARTHWARD" was carved over
## "THE UMBRAL REACHES" the moment the loading screen lifted.
func title_busy() -> bool:
	return _title_pending > 0 or (_title_tw != null and _title_tw.is_valid() and _title_tw.is_running())


# --- the first minutes: controls card and first-time tips (r29) --------------------------------------

func _loading_cover() -> Node:
	var zone := get_parent()
	return zone.get_node_or_null("LoadingScreen") if zone else null


func _loot_open() -> bool:
	var w := get_tree().get_first_node_in_group(&"loot_window") as LootWindow
	return w != null and w.is_open()


## A menu, the dialogue or the Satchel is open: the card and the tips step aside.
func _menu_open() -> bool:
	return get_tree().paused or (_seen_capture and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)


## The old controls card is retired. This replays the one-line prompts (settings menu: "Show Again"):
## each is forgotten, so it shows the next time its moment comes.
func show_card() -> void:
	for id: String in PROMPTS:
		Hints.unmark(StringName("tip_" + id))       # (and the other owners' lessons for the same system: ui/hints.gd SYSTEM)
	_air_t = 0.0


## The ids of the just-in-time prompts (each is a Hints lesson "tip_<id>", once per save).
const PROMPTS := ["move", "jump2", "hang", "slide", "lock", "gloom", "roll", "ride"]


## Just-in-time prompts: one line, the first time an action matters, once per save. They go to the
## text director's lesson lane (queued behind narration, shown during a fight).
## The lessons' look, on the physics tick: whether a foe is in sight is a ray (physics runs on its own thread).
func _physics_process(delta: float) -> void:
	_tips_tick(delta)


func _tips_tick(delta: float) -> void:
	_tip_check -= delta
	if _tip_check > 0.0:
		return
	_tip_check = TickPhase.next(_tip_check, 0.25)
	if _menu_open() or (not staged_in() and not _lifting) or title_busy():
		return                         # the title card goes first: no tip draws under it
	if get_tree().get_first_node_in_group(&"opening_shot") != null or get_tree().get_first_node_in_group(&"fire_flight") != null:
		return                         # the opening's lens (or the Ember Road's flight) is on the sky: the wanderer cannot move yet, so no move card
	var zn := get_tree().current_scene
	if zn != null and zn.get_node_or_null("LoadingScreen") != null:
		return                         # the cover is still up: no lesson over a tour
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null or not p.is_inside_tree():
		return
	var taught := Hints.seen(&"tip_move")
	if _taught and not taught:
		_did.clear()                    # forgotten again (Show Again, a rebound key): the whole line is owed, not what is left of it
	_taught = taught
	var v: Vector3 = p.get("velocity") if p.get("velocity") != null else Vector3.ZERO
	var flat := Vector2(v.x, v.z).length()
	if flat > 1.0:
		_did["move"] = true
	var fight := _foe_near(p, 24.0)               # a foe in view (or at your back, close): a gaunt over the wall is not a fight
	if fight:
		_td.retire_basic()              # control lessons never draw over a fight
	var grounded: bool = bool(p.call("is_grounded")) if p.has_method("is_grounded") else true
	_sprint_t = _sprint_t + 0.25 if flat > 6.5 and grounded else 0.0
	_air_t = 0.0 if grounded else _air_t + 0.25
	if p.has_method("is_hanging") and p.call("is_hanging"):
		_jit("hang", "{jump} Climb up   {move} + {jump} Kick off   {slide} Let go")
	elif p.get("riding") != null:
		_jit("ride", "{jump} Leap   {interact} Get down")
	elif fight:
		# not over a boss's name card: the lesson waits until the title has gone (it drew across the boss's body)
		if get_tree().get_first_node_in_group(&"boss_title") == null and p.has_method("lock_target") and p.call("lock_target") == null:
			_jit("lock", "{skill_bolt} Rift Bolt   {lock_on} Lock on to it   {dodge} Roll through a blow", false)
	elif not Hints.seen(&"tip_move"):
		_first_steps()
	elif _air_t > 0.4:
		_jit("jump2", "{jump} Again in the air: a second jump")   # the first ledge or leap
	elif _sprint_t > 1.5:
		_jit("slide", "{slide} While running: slide   {jump} In a slide: a long leap")
	elif p.get("gloom") != null and float(p.get("gloom")) >= 0.3 * float(p.get("gloom_max")):
		# (30 Nov: a share of gloom_max like core/story/first_hour.gd, not an absolute 55; one lesson for the Gloom, ui/hints.gd)
		_jit("gloom", "The Gloom fills away from light. Full, it takes shape and hunts you. Firelight drains it.")


## A just-in-time prompt, once per save. `basic`: it teaches a control, so a fight cuts it short.
func _jit(id: String, text: String, basic := true) -> void:
	Hints.once(StringName("tip_" + id), text, basic)


## The first-steps line names only what has not been done yet: move, look, sprint, jump. All four done, it is
## never shown at all.
func _first_steps() -> void:
	var parts: Array[String] = []
	if not _did.has("move"):
		parts.append("{move} Move")
	if not _did.has("look"):
		parts.append("{look} Look")
	if not _did.has("sprint"):
		parts.append("{sprint} Sprint")
	if not _did.has("jump"):
		parts.append("{jump} Jump")
	if parts.is_empty():
		Hints.mark(&"tip_move")
		return
	_jit("move", "   ".join(parts))


## A combat lesson (ui/hints.gd), or a prompt: the text director's lesson lane. False when the lane's queue is full (the
## lesson is then not counted as taught: ui/hints.gd).
func lesson(text: String, basic := false, id := &"") -> bool:
	return _td.post_lesson(text, basic, id)


## A lesson is showing or waiting (core/story/story.gd: the guided opening speaks on after the move prompt).
func lesson_busy() -> bool:
	return _td.lesson_busy()


## The HUD is on screen (the opening is staged: see core/story/story.gd). True outside a new game's first beats.
func staged_in() -> bool:
	return not _opening_hold


var _opening_hold := false
var _card_after: Array = []
var _lifting := false                  ## the black has lifted but the HUD has not arrived: only the move prompt shows
var _stage_t := 0.0


## the staged opening of a new game (core/story/story.gd calls these three in order):
##   hold_opening(true)   black, no HUD (the HUD does this itself at boot when the game is new)
##   fade_in_opening()    the black lifts over the world; the HUD stays away
##   hold_opening(false)  the HUD arrives (what has not been earned yet stays hidden: see _stage_tick)
func hold_opening(on: bool) -> void:
	_opening_hold = on
	_td.opening = on
	_ui.visible = not on
	if on:
		_fade.color.a = 1.0
		_fade.visible = true
	elif not _card_after.is_empty():
		var c := _card_after
		_card_after = []
		_on_zone(String(c[0]), String(c[1]))


func fade_in_opening(seconds := 3.0) -> void:
	_lifting = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, seconds)
	tw.tween_callback(_fade_settle)
	# the opening's first message: the zone's title card, over the lifting black, ahead of the narration (core/story/story.gd
	# waits for title_busy() to clear). Played here, in the same call, so no tip finds the gap before it.
	if not _card_after.is_empty():
		var c := _card_after
		_card_after = []
		_on_zone(String(c[0]), String(c[1]), true)


## The pieces of the HUD that come later: the compass and the minimap with the Keep (met_keep).
func _stage_tick(delta: float) -> void:
	_stage_t -= delta
	if _stage_t > 0.0:
		return
	_stage_t = TickPhase.next(_stage_t, 0.3)
	var flags: Variant = Travel.story.get("flags", {})
	var met: bool = flags is Dictionary and bool((flags as Dictionary).get("met_keep", false))
	met = met or not HudPrefs.new_game_open_cached()      # only a new game keeps them back
	if _compass:
		var tr := get_tree().get_first_node_in_group("quest_track") as QuestTrack
		# a new game has the compass at once when the followed step has a place: it carries the way to the keep
		_compass.visible = met or Guide.on() or (tr != null and tr.target_pos() != Vector3.INF)
	if _minimap:
		_minimap.visible = met


func _foe_near(p: Node3D, r: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	for n in FoeIndex.around(get_tree(), p.global_position, r):     # the awake foes and the resting ones near (not all ~400)
		if n and n.global_position.distance_squared_to(p.global_position) < r * r and (not n.has_method("is_alive") or n.call("is_alive")):
			# in view, or close enough to be at your back: a foe beyond a wall or behind the town is no lesson
			if cam == null or n.global_position.distance_squared_to(p.global_position) < 100.0:
				return true
			if cam.is_position_in_frustum(n.global_position + Vector3.UP) and _in_sight(cam.global_position, n.global_position + Vector3.UP):
				return true
	return false


## Nothing of the world's between the eye and that point (the Keg's wall hid three foes the lesson still named).
func _in_sight(from: Vector3, to: Vector3) -> bool:
	var sp := Phys.space(self)
	if sp == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return sp.intersect_ray(q).is_empty()
