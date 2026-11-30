extends Node
## The wanderer audit's fixes that can be read without a world (fix 04, 30 Nov): the pad layout (every combat verb on a
## button, the menus on the View hold as chords that never clash with the plain buttons), power reaching the staff and
## the stock spells, the plain bolt's burst a share, the learned spells' own poses, the Step's recovery floor.
##   HOME=<scratch> godot --headless --path . res://zz/wanderer_power_test.tscn
const DB := preload("res://core/life/progression/upgrade_db.gd")
const StaffArts := preload("res://core/player/staff_arts.gd")
const Spec := preload("res://core/player/wanderer_clip_spec.gd")
var bad := 0


func _ready() -> void:
	_pad()
	_power()
	_poses()
	print("WANDERER done bad=%d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _pad_btn(action: String) -> int:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != InputSetup.LAYER_DEVICE:
			return int((ev as InputEventJoypadButton).button_index)
	return -1


func _chord(action: String) -> int:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device == InputSetup.LAYER_DEVICE:
			return int((ev as InputEventJoypadButton).button_index)
	return -1


func _pad() -> void:
	_ok(_pad_btn("dodge") == JOY_BUTTON_B and _pad_btn("guard") == JOY_BUTTON_LEFT_SHOULDER and _pad_btn("staff_strike") == JOY_BUTTON_RIGHT_SHOULDER,
		"a pad dodges on B, guards on LB, strikes (and draws a heavy) on RB")
	_ok(_pad_btn("skill_nova") == JOY_BUTTON_DPAD_UP and _pad_btn("skill_ward") == JOY_BUTTON_DPAD_DOWN and _pad_btn("target_next") == JOY_BUTTON_DPAD_RIGHT,
		"Nova and Ward on the d-pad, the next target on its right")
	for a: String in InputSetup.LAYER_ACTIONS:
		_ok(_chord(a) >= 0, "%s has a chord under the hold (%s)" % [a, InputSetup.live_label(a, true, "?")])
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_Y
	ev.device = InputSetup.LAYER_DEVICE
	_ok(InputSetup.event_name(ev) == "View + Y", "a chord is named with its hold (%s)" % InputSetup.event_name(ev))
	var back := InputSetup.event_from(InputSetup.event_to(ev))
	_ok(back is InputEventJoypadButton and (back as InputEventJoypadButton).device == InputSetup.LAYER_DEVICE, "a chord survives the save's form")
	var plain := InputEventJoypadButton.new()
	plain.button_index = JOY_BUTTON_Y
	_ok(not InputSetup.event_to(plain).has("l") and InputSetup.event_to(plain) != InputSetup.event_to(ev), "the plain button and its chord are two bindings")
	_ok(InputSetup.refusal("world_map", ev) == "", "the map's own chord is no clash")
	var hold := InputEventJoypadButton.new()
	hold.button_index = JOY_BUTTON_BACK
	_ok(InputSetup.refusal("jump", hold) != "", "the hold cannot be taken by a plain action (%s)" % InputSetup.refusal("jump", hold))
	# every plain pad button does one thing, but B: the dodge and the slide share it on purpose (Player decides by pace)
	var by := {}
	for r: Array in InputSetup.REBINDABLE:
		var b := _pad_btn(String(r[1]))
		if b >= 0:
			by[b] = (by.get(b, []) as Array) + [String(r[1])]
	var clash := PackedStringArray()
	for b: int in by:
		var acts: Array = by[b]
		if acts.size() > 1 and not (b == JOY_BUTTON_B and acts.size() == 2 and acts.has("dodge") and acts.has("slide")):
			clash.append("%d: %s" % [b, ", ".join(acts)])
	_ok(clash.is_empty(), "no other plain pad button does two things %s" % [clash])


func _power() -> void:
	var was: Dictionary = DB.live
	DB.live = {"power": 2.0}
	_ok(is_equal_approx(StaffArts.power(), 2.0) and is_equal_approx(Skill.spell_power(), 2.0), "the staff and the stock spells read the wanderer's power")
	DB.live = was
	var chain := 0.0
	var secs := 0.0
	for c: Array in StaffArts.CHAIN:
		chain += float(c[1])
		secs += float(c[2])
	_ok(chain / secs >= 4.6, "the staff's chain is level with a cold held bolt at power 1 (%.2f a second)" % (chain / secs))
	_ok(MagicBolt.SPLASH > 0.0 and MagicBolt.SPLASH < 1.0, "a plain bolt's burst strikes its bystanders for a share (%.2f)" % MagicBolt.SPLASH)
	_ok(SkillStep.OPEN_GAP > 0.0, "the Step keeps its window shut between tears")


func _poses() -> void:
	for id: StringName in [&"peal", &"storm", &"knives", &"tether", &"well", &"familiar"]:
		_ok(Spec.CASTS.has(id), "%s has a cast pose of its own" % id)
	var only := {&"cast_nova": Animation.new(), &"cast_lance": Animation.new(), &"strike_a": Animation.new()}
	_ok(Spec.pick(only, &"cast_peal") == only[&"cast_nova"] and Spec.pick(only, &"cast_storm") == only[&"cast_lance"], "a spell with no clip yet borrows the nearest by its own name")


func _ok(cond: bool, what: String) -> void:
	print(("WANDERER ok   " if cond else "WANDERER FAIL ") + what)
	if not cond:
		bad += 1
