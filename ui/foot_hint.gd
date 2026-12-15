extends RefCounted
## The footer of a menu, written for the device in hand. Every panel's foot line used to name keyboard keys only; a pad player
## read "[Esc] leave" on a screen that closes with B. `pick(keys, pad)` returns the pad's wording while a pad is the last device
## used (Settings.using_pad) and the keyboard's otherwise; `leave()` and `page()` are the two phrases nearly every panel ends with,
## built from the live bindings. Static; load by path (no class_name). Nothing here runs per frame: a panel calls it when it fills.

const TextDirector := preload("res://ui/text_director.gd")
const KeyCap := preload("res://ui/key_cap.gd")
## (30 Nov, UI audit UI-2: a pad footer is written in Xbox words and turned into the pad in hand's by KeyCap.pad_text: a
## PlayStation player reads "[Circle] leave", a Nintendo player "[A] leave" for the same right-hand face button.)


static func pick(keys: String, pad: String) -> String:
	return KeyCap.pad_text(pad) if Settings.using_pad else keys


## "[Esc] leave" or "[B] leave" (the keyboard names the panel's own key too when given).
static func leave(own_action := "", own_key := "") -> String:
	if Settings.using_pad:
		return KeyCap.pad_text("[B] leave")
	if own_action != "":
		return "[%s] or [Esc] leave" % InputSetup.live_label(own_action, false, own_key)
	return "[Esc] leave"


## An action's pad button as the Xbox word pick() then turns into the pad in hand's ("X" for Kindle / Talk / Use, or what it
## is rebound to). Not live_label(action, true): that is already in the pad's words, and pick() would turn a Nintendo "Y"
## into an "X" a second time. `xbox` when nothing plain is bound. (14 Dec: the feet wrote [X] whatever the binding.)
static func pad_key(action: String, xbox: String) -> String:
	var ev := InputSetup.first_event(action, "pad")
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != InputSetup.LAYER_DEVICE:
		return String(InputSetup.PAD_NAMES.get((ev as InputEventJoypadButton).button_index, xbox))
	if ev is InputEventJoypadMotion:
		return "LT" if (ev as InputEventJoypadMotion).axis == JOY_AXIS_TRIGGER_LEFT else "RT"
	return xbox


## "[Q] [E] page" or "[LB] [RB] page".
static func page() -> String:
	return KeyCap.pad_text("[LB] [RB] page") if Settings.using_pad else "[Q] [E] page"


## A footer's size: never under 16 px, and it follows Settings > Text Scale (the objective, toasts and lessons already do). Call it when
## the panel fills, so a change in Settings reaches an open panel the next time it is shown.
static func style(l: Label, base := 16) -> void:
	l.add_theme_font_size_override("font_size", maxi(16, TextDirector.px(base)))
