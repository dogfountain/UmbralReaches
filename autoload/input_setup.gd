extends Node
## Input actions defined in code so the bindings live in one readable place.
## Keyboard uses physical keys (layout-independent); gamepad follows the Xbox layout.
##
## The pad (30 Nov, the wanderer and HUD audits WAN-8 / UI-1: a pad had no heavy strike, no free guard, no dodge of its
## own, and no button at all for the map, the horse, the Count, photo mode or the Gear page). Sixteen standard buttons
## cannot hold every action, so the fight keeps the plain buttons and the menus sit on a hold: hold View (the objective
## shows while it is held) and press one of the buttons below. The layer is LAYER_ACTIONS; its bindings live in the
## InputMap on a device of their own (LAYER_DEVICE) so they never fire without the hold, and they rebind like any other.
##   RT  Skill 1 (Rift Bolt; the staff up close)   LT  Skill 2 (Ember Lance)     RB  Staff Strike (tap light, hold heavy)
##   LB  Guard (hold; its first instant parries)   Y   Skill 5 (Rift Step)       A   Jump        X  Kindle / Talk / Use
##   B   Dodge Roll (at a run the same press is the Slide)                       L3  Sprint      R3 Lock On (flick: next)
##   D-pad up  Skill 3 (Umbral Nova)   D-pad down  Skill 4 (Lantern Ward)   D-pad left  Minimap   D-pad right  Next Target
##   View (hold)  Show Objective, and the menu layer     Menu  the pause menu     Share  World Map (where the pad has one)
##   View + D-pad up Character, + D-pad down Journal, + D-pad left Tasks, + D-pad right Kindling,
##   View + Y World Map, + X Call Your Horse, + B The Count, + A Photo Mode, + RB Gear

## The menu layer's bindings are pad buttons on this device id: no pad reports it, so the InputMap only matches them when
## InputSetup re-sends a press made while the hold is down (_layer_input).
const LAYER_DEVICE := 60
## A plain pad binding matches every pad (InputMap's all-devices id). (14 Dec: they were device 0, the default, so a pad
## the OS numbered 1, or a second one after an unplug, moved the wanderer by stick and pressed nothing at all.)
const ANY_DEVICE := -1
## The actions whose pad binding is a chord with the hold (the menus a pad used to reach on the d-pad, and the ones it
## could not reach at all).
const LAYER_ACTIONS := ["inventory", "codex", "quest_log", "kindling", "world_map", "mount", "tally", "photo", "gear"]
## The action whose pad button is the hold (View by default; rebinding Show Objective moves the hold with it).
const LAYER_HOLD := "show_objective"

var _layer_on := false
## The presses a menu closes on (A / Space ends a talk, B backs out of a page, a click on Close) are the menu's: a menu closes
## and unpauses inside the press, and the wanderer's next tick read it again as a hop, a roll or a bolt (the probe of 14 Dec
## showed the hop and the roll). On the first physics tick after any pause these let go if they were pressed just then, and
## just() answers no for that whole tick; this autoload ticks before the night's nodes, so nothing reads them.
const UNPAUSE_SWALLOW := ["jump", "dodge", "slide", "staff_strike", "interact", "lock_on", "target_next", "mount", "guard",
	"skill_bolt", "skill_lance", "skill_nova", "skill_ward", "skill_step"]
var _was_paused := false
var _swallow_tick := -1                             ## the physics tick a menu's closing press is swallowed on
var _layer_stripped: Array = []                     ## [action, event] taken out of the InputMap while the hold is down


func _ready() -> void:
	print("LOADING_PHASE autoload_ready %d" % Time.get_ticks_msec())     # engine start to here; boot_before_cover minus this is the scene instancing
	process_mode = Node.PROCESS_MODE_ALWAYS          # a hold let go while a menu has paused the tree must still end the layer
	_keys("move_forward", [KEY_W, KEY_UP])
	_keys("move_back", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_keys("sprint", [KEY_SHIFT])
	_keys("jump", [KEY_SPACE])
	_keys("interact", [KEY_E])
	# Hotbar. Mouse/pad first so the hotbar label picks the primary binding.
	_mouse("skill_bolt", MOUSE_BUTTON_LEFT)
	_axis("skill_bolt", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_mouse("skill_lance", MOUSE_BUTTON_RIGHT)
	_keys("skill_lance", [KEY_R])
	_axis("skill_lance", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("skill_nova", [KEY_Q])
	_button("skill_nova", JOY_BUTTON_DPAD_UP)        # (30 Nov: was RB, which is the staff now; the ring at your feet needs no stick)
	_keys("skill_ward", [KEY_F])
	_button("skill_ward", JOY_BUTTON_DPAD_DOWN)      # (30 Nov: was LB, which is the guard now; a planted light needs no stick)
	_keys("skill_step", [KEY_C])
	_button("skill_step", JOY_BUTTON_Y)
	_keys("slide", [KEY_CTRL])
	_button("slide", JOY_BUTTON_B)                   # B is the dodge too: at a run the press slides, else it rolls (Player)
	_keys("toggle_grade", [KEY_F1])                  # a dev key: hides the grade for the run (Zone.dev_keys; not saved)
	_keys("toggle_debug", [KEY_F3])
	_keys("fullscreen", [KEY_F11])
	_keys("render_scale", [KEY_F4])
	_keys("toggle_settings", [KEY_F2, KEY_ESCAPE])
	# the menus' cursor on W / S as their feet say (14 Dec: only the arrows moved it; the world is paused under a menu, so W /
	# S never reach both). Fullscreen's Mac chord, Ctrl + Cmd + F, is read by the Zone (an F binding would cast the Ward).
	_keys("ui_up", [KEY_W])
	_keys("ui_down", [KEY_S])
	_keys("benchmark", [KEY_F8])
	# (30 Nov, UI-26: the empty "release_mouse" action is gone; nothing tests it. Esc frees the mouse through the pause menu.)
	_mouse("lock_on", MOUSE_BUTTON_MIDDLE)          # agent C: target lock (pad: right stick click)
	_button("lock_on", JOY_BUTTON_RIGHT_STICK)
	_keys("dodge", [KEY_V])                         # agent C: dodge roll
	_button("dodge", JOY_BUTTON_B)                   # (30 Nov: its own pad button; it shares B with the slide, Player decides by pace)
	# r31 staff arts: the primary trigger strikes by itself up close; these are the explicit keys.
	_keys("staff_strike", [KEY_G])                  # tap = a light strike, hold = a heavy
	_mouse("staff_strike", MOUSE_BUTTON_XBUTTON1)
	_button("staff_strike", JOY_BUTTON_RIGHT_SHOULDER)   # (30 Nov: a pad had no heavy at all)
	_keys("guard", [KEY_X])                         # hold = guard; its first instant parries
	_mouse("guard", MOUSE_BUTTON_XBUTTON2)
	_button("guard", JOY_BUTTON_LEFT_SHOULDER)       # (30 Nov: was B held while locked on with the stick idle, and nowhere else)
	_keys("inventory", [KEY_TAB, KEY_I])
	# r35: the Gear menu. It was G (gear_panel.gd bound it itself), which is also the staff strike: one
	# press opened Gear, the next closed it and swung. O sits with the other menu keys (I J K L M), away
	# from the fight's V C X G, so a missed key cannot pause a fight. zz/robust_test fails on any key
	# bound to two actions.
	_keys("gear", [KEY_O])
	_layer("inventory", JOY_BUTTON_DPAD_UP)          # the menus: View held + a button (LAYER_ACTIONS, the header)
	_layer("gear", JOY_BUTTON_RIGHT_SHOULDER)
	_button("toggle_settings", JOY_BUTTON_START)

	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_button("jump", JOY_BUTTON_A)
	_button("interact", JOY_BUTTON_X)
	_button("sprint", JOY_BUTTON_LEFT_STICK)         # on a pad L3 latches the sprint (Player._sprint_latch)
	# r29: the View/Back button opened the developer stats overlay for pad players; it is F3 only now.
	# The Kindling menu had no pad button at all (only K, or a fire): d-pad right, beside the other
	# menus on the d-pad (up satchel, down journal, left tasks). K is added here too, since the
	# growth UI only adds its own binding when the action does not exist yet.
	_keys("kindling", [KEY_K])
	_keys("mount", [KEY_H])                          # r36: call your horse (core/world/mount/stables.gd)
	_layer("mount", JOY_BUTTON_X)
	_layer("kindling", JOY_BUTTON_DPAD_RIGHT)
	# every other action lives here too (zz/robust_test fails on InputMap.add_action elsewhere)
	_keys("quest_log", [KEY_L])
	_layer("quest_log", JOY_BUTTON_DPAD_LEFT)
	_keys("minimap", [KEY_N])                        # the corner dial: near, wide, off
	_button("minimap", JOY_BUTTON_DPAD_LEFT)
	_keys("world_map", [KEY_M])                      # the whole Realm on a sheet of parchment (ui/world_map.gd)
	_layer("world_map", JOY_BUTTON_Y)                # (30 Nov: first, so prompts name the hold every pad has)
	_button("world_map", JOY_BUTTON_MISC1)           # and the Share / Capture button, where the pad has one
	_keys("codex", [KEY_J])
	_keys("tally", [KEY_P])                         # the Count: what the night has cost (ui/tally_panel.gd); P (B is the rebind test's free key)
	_layer("tally", JOY_BUTTON_B)
	# photo mode (core/story/photo_mode.gd); F12, the screenshot key (P is the Count). An Apple keyboard's F12 is the volume
	# (fn + F12 reaches it), so the full stop takes it too, first on a Mac so the prompts name it (14 Dec: every letter is
	# taken but B and Z, which the rebind test keeps free).
	_keys("photo", [KEY_PERIOD, KEY_F12] if OS.get_name() == "macOS" else [KEY_F12, KEY_PERIOD])
	_layer("photo", JOY_BUTTON_A)
	_layer("codex", JOY_BUTTON_DPAD_DOWN)
	_keys("show_objective", [KEY_Y])                 # hold to see the objective (it shows for 6 s when it changes, then hides)
	_button("show_objective", JOY_BUTTON_BACK)       # (and the pad's menu hold: LAYER_HOLD)
	_keys("target_next", [KEY_T])                    # r33 combat: cycle targets nearest-first (Tab itself is the satchel)
	_button("target_next", JOY_BUTTON_DPAD_RIGHT)    # (a flick of the right stick while locked on moves the lock too)
	# what the player's own bindings replace is remembered first (Reset to defaults), then theirs are laid over
	for act in InputMap.get_actions():
		if not String(act).begins_with("ui_"):
			_defaults[String(act)] = InputMap.action_get_events(act).duplicate()


## The actions the Controls page lets the player rebind: [label, action]. The pause menu (Esc / F2 / Menu) and the
## developer keys (F1, F4, F8: a -- --dev run's, Zone.dev_keys) are fixed.
const REBINDABLE := [
	["Move Forward", "move_forward"], ["Move Back", "move_back"], ["Move Left", "move_left"], ["Move Right", "move_right"],
	["Sprint", "sprint"], ["Jump", "jump"], ["Slide", "slide"], ["Dodge Roll", "dodge"],
	["Lock On", "lock_on"], ["Next Target", "target_next"], ["Staff Strike", "staff_strike"], ["Guard / Parry", "guard"],
	["Kindle / Talk / Use", "interact"], ["Call Your Horse", "mount"],
	["Skill 1 (Bolt)", "skill_bolt"], ["Skill 2 (Lance)", "skill_lance"], ["Skill 3 (Nova)", "skill_nova"],
	["Skill 4 (Ward)", "skill_ward"], ["Skill 5 (Step)", "skill_step"],
	["Show Objective (Hold)", "show_objective"], ["Character", "inventory"], ["Gear", "gear"], ["Kindling", "kindling"], ["Journal", "codex"], ["The Count", "tally"], ["Photo Mode", "photo"], ["Tasks", "quest_log"], ["World Map", "world_map"], ["Minimap", "minimap"],
	["Fullscreen", "fullscreen"], ["Stats Overlay", "toggle_debug"],
]
## Keys the menus read themselves (pages Q / E, the character screen's tabs 1-5, the cursor on W / S and the arrows, the
## Gear page's U Y R X F V): refused for an action that does not already have them by default, so a rebind cannot make a
## key do two things inside a menu. (A key an action ships with stays rebindable to that action.) (30 Nov: 5 added, the
## fifth tab, the Count.)
const MENU_KEYS := [KEY_Q, KEY_E, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_W, KEY_S, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
	KEY_U, KEY_Y, KEY_R, KEY_X, KEY_F, KEY_V]
## The pad's menu buttons (LB and RB page, the d-pad moves the cursor): refused for an action that does not ship with them, as the
## keyboard's menu keys are (Menu is fixed already: it opens Settings).
const MENU_PAD := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
## Keys that cannot be bound: Esc and F2 open the pause menu (Esc cancels the rebind itself); F1, F4 and F8 are the
## developer keys (grade, render scale, benchmark). (30 Nov: F9 was reserved for nothing; F4 added for UI-19. 14 Dec: F1.)
const RESERVED_KEYS := [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F4, KEY_F8]

var _defaults: Dictionary = {}                      ## action -> its events as InputSetup defined them


func label_of(action: String) -> String:
	for r: Array in REBINDABLE:
		if r[1] == action:
			return String(r[0])
	return action


## A saved binding {"t": "key"|"mouse"|"btn", "c": int} as an event (null if it is not a valid one).
static func event_from(d: Variant) -> InputEvent:
	if not (d is Dictionary):
		return null
	var dd := d as Dictionary
	var c: Variant = dd.get("c", -1)
	if not (c is int or c is float) or not (dd.get("t") is String):
		return null
	var code := int(c)
	match String(dd.t):
		"key":
			if code <= 0 or code in RESERVED_KEYS:
				return null
			var k := InputEventKey.new()
			k.physical_keycode = code as Key
			return k
		"mouse":
			if code < 1 or code > 9:
				return null
			var m := InputEventMouseButton.new()
			m.button_index = code as MouseButton
			return m
		"btn":
			if code < 0 or code >= JOY_BUTTON_SDL_MAX:
				return null
			var b := InputEventJoypadButton.new()
			b.button_index = code as JoyButton
			b.device = LAYER_DEVICE if int(dd.get("l", 0)) == 1 else ANY_DEVICE     # a menu-layer chord (the hold + this button)
			return b
		"axis":                                        # a trigger (the sticks stay the move and the look)
			if code != JOY_AXIS_TRIGGER_LEFT and code != JOY_AXIS_TRIGGER_RIGHT:
				return null
			var a := InputEventJoypadMotion.new()
			a.axis = code as JoyAxis
			a.axis_value = 1.0
			a.device = ANY_DEVICE
			return a
	return null


## The saved form of a key, mouse or pad-button event ({} for anything else).
static func event_to(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return {"t": "key", "c": int(k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode)}
	if ev is InputEventMouseButton:
		return {"t": "mouse", "c": int((ev as InputEventMouseButton).button_index)}
	if ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		if jb.device == LAYER_DEVICE:
			return {"t": "btn", "c": int(jb.button_index), "l": 1}     # the same button under the hold is another binding
		return {"t": "btn", "c": int(jb.button_index)}
	if ev is InputEventJoypadMotion and is_trigger(ev as InputEventJoypadMotion):
		return {"t": "axis", "c": int((ev as InputEventJoypadMotion).axis)}
	return {}


## A trigger (LT or RT) as a pad event: the only axes a binding may take (a stick is the move and the look).
static func is_trigger(m: InputEventJoypadMotion) -> bool:
	return m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT


static func _same(a: InputEvent, b: InputEvent) -> bool:
	return event_to(a) == event_to(b) and not event_to(a).is_empty()


## Which slot an event belongs to: "key" (keyboard and mouse) or "pad" (buttons); "" for axes and the rest.
static func slot_of(ev: InputEvent) -> String:
	if ev is InputEventKey or ev is InputEventMouseButton:
		return "key"
	if ev is InputEventJoypadButton or (ev is InputEventJoypadMotion and is_trigger(ev as InputEventJoypadMotion)):
		return "pad"
	return ""


## The gameplay's Input.is_action_just_pressed(): no on the tick a menu's closing press is swallowed. action_release() lets the held
## state go, but the engine's own answer goes by the tick of the press and stays yes until that tick is over.
func just(action: StringName) -> bool:
	if Input.is_key_pressed(KEY_META) and Input.is_key_pressed(KEY_CTRL):
		return false                       # Ctrl + Cmd + F is the window's (Settings): its F is not the Ward
	return Engine.get_physics_frames() != _swallow_tick and Input.is_action_just_pressed(action)


## `action`'s events as bound: with those the pad's hold (_layer_set) or a Mac's Ctrl + click (_mac_click) has set aside for the moment.
## What a prompt or a label names is read from here, so it does not lose its button while the hold is down.
func events_of(action: String) -> Array[InputEvent]:
	if _mac_was.has(action):
		return _mac_was[action]
	var out: Array[InputEvent] = []
	if InputMap.has_action(action):
		out.assign(InputMap.action_get_events(action))
	for s: Array in _layer_stripped:
		if s[0] == action:
			out.append(s[1])
	return out


## The first event of `action` in `slot`, or null.
func first_event(action: String, slot: String) -> InputEvent:
	for ev in events_of(action):
		if slot_of(ev) == slot:
			return ev
	return null


## What `action` is called now for the device in hand: the first pad button when `pad`, else the first key or
## mouse button. Nothing of that kind bound: on a keyboard `fallback` (or the action's name); on a pad "" (30 Nov, UI-2:
## it gave a pad player the keyboard's letter; a caller writes the line without the button then). Lessons, prompts and
## the menu feet read this so a rebind is never taught as the old letter.
func live_label(action: String, pad := false, fallback := "") -> String:
	var ev := first_event(action, "pad" if pad else "key")
	if ev != null:
		return event_name(ev)
	if pad:
		return ""
	return fallback if fallback != "" else action


## "" if `ev` may be bound to `action`; else why not (the message the Controls page shows).
## `giving_up`: "action|slot" keys whose present first event is about to be replaced (apply_overrides): not a clash.
func refusal(action: String, ev: InputEvent, giving_up := {}) -> String:
	var d := event_to(ev)
	if d.is_empty():
		return "That cannot be bound."
	if ev is InputEventKey and int(d.c) in RESERVED_KEYS:
		return "%s is reserved." % event_name(ev)
	for r: Array in REBINDABLE:
		var other: String = r[1]
		if other == action or not InputMap.has_action(other):
			continue
		for e in InputMap.action_get_events(other):
			if _same(e, ev):
				if _default_has(action, ev) and _default_has(other, ev):
					continue                               # B ships as both the dodge and the slide: either may have it back
				var es := slot_of(e)
				if giving_up.has(other + "|" + es) and (not _keeps_rest(other, es) or _same(e, first_event(other, es))):
					continue
				return "%s is already %s." % [event_name(ev), String(r[0])]
	# (a chord under the hold is never read inside a menu: the layer only sends while the world runs)
	if ev is InputEventJoypadButton and int(d.c) in MENU_PAD and not d.has("l") and not _default_has(action, ev):
		return "%s pages and moves inside the menus." % event_name(ev)
	if action == LAYER_HOLD and ev is InputEventJoypadMotion:
		return "%s cannot hold the menus open." % event_name(ev)      # (the hold is read as a button: _hold_button)
	if action == LAYER_HOLD and ev is InputEventJoypadButton and _layer_buttons().has(int(d.c)):
		return "%s opens a menu under the hold." % event_name(ev)
	# (after the clash check: a key another action holds says which one)
	if ev is InputEventKey and int(d.c) in MENU_KEYS and not _default_has(action, ev):
		return "%s is used inside the menus." % event_name(ev)
	for fixed: String in ["toggle_settings", "benchmark"]:
		for e in InputMap.action_get_events(fixed):
			if _same(e, ev):
				return "%s is reserved." % event_name(ev)
	return ""


func _default_has(action: String, ev: InputEvent) -> bool:
	for e: InputEvent in _defaults.get(action, []):
		if _same(e, ev):
			return true
	return false


## Rebind `action`'s first `slot` event to `ev` (it replaces that event, keeping the order: the hotbar and the
## prompts name the first one). Returns "" or the refusal. Saved in settings.cfg through Settings.bindings.
func rebind(action: String, slot: String, ev: InputEvent) -> String:
	_layer_set(false)
	_mac_click(false)
	if action in LAYER_ACTIONS and ev is InputEventJoypadButton:
		# a menu's pad binding is always the hold plus a button: the button pressed on the Controls page becomes that chord
		var jb := (ev as InputEventJoypadButton).duplicate() as InputEventJoypadButton
		if jb.button_index == _hold_button():
			return "%s is the hold for the menus." % event_name(jb)
		jb.device = LAYER_DEVICE
		ev = jb
	elif ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
		ev = ev.duplicate() as InputEvent
		ev.device = ANY_DEVICE                         # the pad pressed on the Controls page is not the only pad it binds
	var why := refusal(action, ev)
	if why != "":
		return why
	_replace(action, slot, ev)
	var b: Dictionary = Settings.bindings
	var mine: Dictionary = (b.get(action, {}) as Dictionary).duplicate()
	mine[slot] = event_to(ev)
	b[action] = mine
	Settings.apply()
	_forget_tips(action)
	return ""


## The just-in-time lessons (ui/hud.gd) that name each action: a rebind forgets them, so the next one prints the new key.
const TIP_ACTIONS := {"move": ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"], "jump2": ["jump"],
	"hang": ["jump", "slide"], "slide": ["slide", "jump"], "lock": ["lock_on", "dodge"], "roll": ["dodge"]}


func _forget_tips(action: String) -> void:
	var l: Variant = Travel.story.get("lessons", {})
	if not (l is Dictionary):
		return
	for id: String in TIP_ACTIONS:
		if action in (TIP_ACTIONS[id] as Array):
			(l as Dictionary).erase("tip_" + id)


func _replace(action: String, slot: String, ev: InputEvent) -> void:
	if not InputMap.has_action(action):
		return
	var evs := InputMap.action_get_events(action)
	var at := -1
	for i in evs.size():
		if slot_of(evs[i]) == slot:
			at = i
			break
	if at >= 0:
		evs[at] = ev
	else:
		evs.append(ev)
	if not _keeps_rest(action, slot):
		# the Controls page shows a slot's first binding, so that is all a rebound slot keeps: the Character's I still opened it after
		# Tab was moved, and a skill's LT still fired it. A stick is in no slot: it is the move and the look, not a binding (30 Nov,
		# UI-21: Move Forward rebound to a paddle lost the left stick, saved and re-applied at boot).
		evs = evs.filter(func(e: InputEvent) -> bool: return e == ev or slot_of(e) != slot)
	InputMap.action_erase_events(action)
	for e in evs:
		InputMap.action_add_event(action, e)


## The move keys keep their arrows when they are rebound: no other action may take an arrow anyway (MENU_KEYS).
static func _keeps_rest(action: String, slot: String) -> bool:
	return slot == "key" and action.begins_with("move_")


## Lay the player's saved bindings over the defaults (boot, after Settings has read settings.cfg).
## The saved set is judged as a whole, not one at a time against the defaults: a swapped pair (sprint on Ctrl, slide on Shift)
## was refused both ways, each still holding the other's key as its default, and a key freed by a binding later in the file was
## "already" its old action's. Both went back to the defaults at every boot while settings.cfg still held them.
func apply_overrides(b: Dictionary) -> void:
	_layer_set(false)
	_mac_click(false)
	var want: Array = []                               # [action, slot, event]
	for action: Variant in b:
		if not (action is String) or not InputMap.has_action(action) or not (b[action] is Dictionary):
			continue
		for slot: String in ["key", "pad"]:
			var ev := event_from((b[action] as Dictionary).get(slot))
			if ev != null and slot_of(ev) == slot:
				want.append([String(action), slot, ev])
	# drop what cannot stand, until nothing more drops: one that is refused keeps its default, which may refuse another
	var dropped := true
	while dropped:
		dropped = false
		var leaving := {}
		for w: Array in want:
			leaving[String(w[0]) + "|" + String(w[1])] = true
		for i in want.size():
			var w: Array = want[i]
			var ok := refusal(w[0], w[2], leaving) == ""
			for j in i:                                # the first to ask for a key has it
				ok = ok and not _same((want[j] as Array)[2], w[2])
			if not ok:
				want.remove_at(i)
				dropped = true
				break
	for w: Array in want:
		_replace(w[0], w[1], w[2])


## Every rebindable action back to what InputSetup defined; the saved bindings are cleared.
func reset_bindings() -> void:
	_layer_set(false)
	_mac_click(false)
	for r: Array in REBINDABLE:
		var action: String = r[1]
		if _defaults.has(action) and InputMap.has_action(action):
			InputMap.action_erase_events(action)
			for e in _defaults[action]:
				InputMap.action_add_event(action, e)
	Settings.bindings.clear()
	Settings.apply()


## "W", "LMB", "A", "D-pad up", "View + Y": an event as the Controls page, prompts and toasts write it. The one namer
## (30 Nov, UI-13 / UI-2): a key is named as the player's layout prints it (key_name), a pad button and a trigger in the words
## of the pad in hand (ui/key_cap.gd pad_word / trigger_word: "Square", "R1", "ZR"; Xbox's PAD_NAMES when it says nothing).
static func event_name(ev: InputEvent) -> String:
	if ev is InputEventKey:
		return key_name(ev as InputEventKey)
	if ev is InputEventMouseButton:
		return String({MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}.get((ev as InputEventMouseButton).button_index, "Mouse"))
	if ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		var nm := pad_name(jb.button_index)
		if jb.device == LAYER_DEVICE:
			var hold := _hold_button()
			return "%s + %s" % [pad_name(hold) if hold >= 0 else pad_name(JOY_BUTTON_BACK), nm]    # "View + Y"
		return nm
	if ev is InputEventJoypadMotion:
		var ax := (ev as InputEventJoypadMotion).axis
		if ax == JOY_AXIS_TRIGGER_LEFT or ax == JOY_AXIS_TRIGGER_RIGHT:
			return String(_key_cap().trigger_word(ax))
		return "Left Stick" if ax == JOY_AXIS_LEFT_X or ax == JOY_AXIS_LEFT_Y else "Right Stick"
	return "-"


## A pad button in the words of the pad in hand ("D-pad up", "L3" stay as they are on every pad).
static func pad_name(button: int) -> String:
	if button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]:
		return String(PAD_NAMES.get(button, "Button %d" % button))
	return String(_key_cap().pad_word(button))


## ui/key_cap.gd, loaded when first named (not a preload: it reads this autoload, and an autoload preloading a script
## that names it would load in a circle at boot). ResourceLoader keeps it after the first load.
static func _key_cap() -> GDScript:
	return load("res://ui/key_cap.gd") as GDScript


## The key the player's keyboard layout prints on a physical key (AZERTY's "A" for the physical Q): the binding is the
## physical key (layout-proof), its name is the layout's. A headless run (the tests) names the physical key.
static func key_name(k: InputEventKey) -> String:
	var phys := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	var shown := phys
	if k.physical_keycode != KEY_NONE and DisplayServer.get_name() != "headless":
		var lk := DisplayServer.keyboard_get_keycode_from_physical(phys)
		if lk != KEY_NONE:
			shown = lk
	var nm := OS.get_keycode_string(shown)
	return String(SHORT_KEYS.get(nm, nm))


## Godot's key names that are too long for a cap or a footer.
const SHORT_KEYS := {"Escape": "Esc", "Control": "Ctrl", "BackSpace": "Bksp"}


const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	JOY_BUTTON_MISC1: "Share"}


# --- the pad's menu layer (hold View) ------------------------------------------------------------------

## The pad button that holds the menu layer: Show Objective's (View by default), -1 when it has none.
static func _hold_button() -> int:
	if not InputMap.has_action(LAYER_HOLD):
		return -1
	for ev in InputMap.action_get_events(LAYER_HOLD):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != LAYER_DEVICE:
			return int((ev as InputEventJoypadButton).button_index)
	return -1


## The buttons the layer's chords use (each action's chord, as now bound).
static func _layer_buttons() -> Dictionary:
	var out := {}
	for a: String in LAYER_ACTIONS:
		if not InputMap.has_action(a):
			continue
		for ev in InputMap.action_get_events(a):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device == LAYER_DEVICE:
				out[int((ev as InputEventJoypadButton).button_index)] = true
	return out


## The hold goes down while the world runs: the plain actions on the layer's buttons step aside (out of the InputMap, so
## the polling code cannot see a jump or a Nova under the hold) and each press is sent again as a chord. Up: all back.
## Inside a paused menu the hold does nothing (the menus read their own buttons), but a release there still ends it.
func _input(event: InputEvent) -> void:
	if _mac and (event is InputEventKey or event is InputEventMouseButton) \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_mac_click(Input.is_physical_key_pressed(KEY_CTRL))
	if not (event is InputEventJoypadButton):
		return
	var jb := event as InputEventJoypadButton
	if jb.device == LAYER_DEVICE:
		return                                         # our own chord, on its way to the menus
	var hold := _hold_button()
	if hold < 0:
		return
	if jb.button_index == hold:
		if not jb.pressed:
			_layer_set(false)
		elif not get_tree().paused:
			_layer_set(true)
		return
	if not _layer_on:
		return
	if not Input.is_joy_button_pressed(jb.device, hold as JoyButton):
		_layer_set(false)                              # the release was lost (focus went away): nothing stays stripped
		return
	if get_tree().paused or not _layer_buttons().has(int(jb.button_index)):
		return
	var chord := jb.duplicate() as InputEventJoypadButton
	chord.device = LAYER_DEVICE
	get_viewport().set_input_as_handled()
	Input.parse_input_event.call_deferred(chord)     # (deferred: not sent from inside this event's own dispatch)


func _physics_process(_dt: float) -> void:
	var paused := get_tree().paused
	if _was_paused and not paused:
		_swallow_tick = Engine.get_physics_frames()
		for a: String in UNPAUSE_SWALLOW:
			if InputMap.has_action(a) and Input.is_action_just_pressed(a):
				Input.action_release(a)
	_was_paused = paused


func _layer_set(on: bool) -> void:
	if on == _layer_on:
		return
	_layer_on = on
	if on:
		var btns := _layer_buttons()
		for act: StringName in InputMap.get_actions():
			var a := String(act)
			if a.begins_with("ui_") or a in LAYER_ACTIONS or a == LAYER_HOLD:
				continue
			for ev in InputMap.action_get_events(act):
				if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != LAYER_DEVICE \
						and btns.has(int((ev as InputEventJoypadButton).button_index)):
					_layer_stripped.append([a, ev])
		for s: Array in _layer_stripped:
			InputMap.action_erase_event(s[0], s[1])
			Input.action_release(s[0])                 # a button held as the hold went down must not stay pressed
		return
	for s: Array in _layer_stripped:
		if InputMap.has_action(s[0]) and not InputMap.action_has_event(s[0], s[1]):
			InputMap.action_add_event(s[0], s[1])
	_layer_stripped.clear()
	for a: String in LAYER_ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)


## A Mac turns Ctrl + left click into a RIGHT press before the game sees it, and Ctrl is the slide: firing out of a slide charged the
## Lance. While Ctrl is down a right press is the left button's there (the two cannot be told apart from here). Only changed with
## both buttons up (_input): a button already down is let go as what it was pressed as.
var _mac := OS.get_name() == "macOS"
var _mac_was := {}                                  ## action -> its own events, while the right button stands in for the left


func _mac_click(on: bool) -> void:
	if on != _mac_was.is_empty():
		return
	if not on:
		for a: String in _mac_was:
			_set_events(a, _mac_was[a])
		_mac_was.clear()
		return
	for act: StringName in InputMap.get_actions():
		var was := InputMap.action_get_events(act)
		var now: Array[InputEvent] = []
		var stand_in: InputEventMouseButton = null
		for ev in was:
			var b := (ev as InputEventMouseButton).button_index if ev is InputEventMouseButton else MOUSE_BUTTON_NONE
			if b == MOUSE_BUTTON_LEFT:
				stand_in = InputEventMouseButton.new()
				stand_in.button_index = MOUSE_BUTTON_RIGHT
			now.append(InputEventMouseButton.new() if b == MOUSE_BUTTON_RIGHT else ev)      # (no button in its place: the engine counts a held key by its event's place in the list)
		if stand_in != null:
			now.append(stand_in)
		if now != was:
			_mac_was[String(act)] = was
			_set_events(String(act), now)


func _set_events(action: String, evs: Array[InputEvent]) -> void:
	InputMap.action_erase_events(action)
	for e in evs:
		InputMap.action_add_event(action, e)


func _layer(action: String, button: JoyButton) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = LAYER_DEVICE
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _keys(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)


func _button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = ANY_DEVICE
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)


func _axis(action: String, axis: JoyAxis, direction: float) -> void:
	_ensure(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = direction
	e.device = ANY_DEVICE
	if not InputMap.action_has_event(action, e):
		InputMap.action_add_event(action, e)
