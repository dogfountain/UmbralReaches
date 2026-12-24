class_name SkillBook
extends Node
## The player's hotbar: five Skill slots, their cooldowns, input, charge, and the read-only
## surface the Hotbar UI draws from. Lives as a child of Player; Player never handles cast input.
## Each slot listens to its own action (SLOT_ACTIONS): the Kindling's loadout puts any known spell
## in slots 1..4 (set_slot), so a skill's `action` is the slot's, not the spell's.

const LOCK := 0.15               ## cast lock after a spell: no second spell for this long; a roll cancels it
const MOVE_GRACE := 0.2          ## r33: a rooted cast forgives this much movement at its start
const CAST_MOVE := 0.7           ## walk speed while casting a cast_moving spell
const CAST_ROOT := 0.3           ## ... and during a rooted cast's grace
const HARD_HIT := 20.0           ## r33: a blow of this many Wounds (after the guard) interrupts a cast
const PUSHBACK := 0.3            ## a lighter blow sets the cast back this much
const LOCKOUT := 1.5             ## an interrupted spell's slot is locked this long
const MISS_CD := 1.0             ## the recovery of a spell thrown at nothing (the Tether, the Storm)
const SPENDERS: Array[StringName] = [&"lance", &"nova"]
const CombatState := preload("res://core/skills/combat_state.gd")
const Access := preload("res://ui/access.gd")
const Hints := preload("res://ui/hints.gd")
const Combo := preload("res://core/skills/combo.gd")
const OVERCHARGE := 0.9          ## seconds past full charge before a held Lance fires itself
const CHARGE_MOVE := 0.55        ## walk speed multiplier while charging
## (14 Dec: audit 4) walk speed while the held repeat (the Rift Bolt) is down and firing, not on the staff's chain: a
## backpedal at the full 4.05 with the trigger held outran every melee kind. Sprint is off while firing (player.gd).
const FIRE_MOVE := 0.55          ## (as CHARGE_MOVE: 2.2 m/s, under a crawler, a pilgrim or a husk less its knock)
const HEAT_VENT := 0.25          ## (14 Dec: audit 12) a release this long starts the heat cooling
const SLOT_ACTIONS: Array[StringName] = [&"skill_bolt", &"skill_lance", &"skill_nova", &"skill_ward", &"skill_step"]
const BOOST := 1.3               ## Lantern Ward II: other spells recover this much faster in its light
## (30 Nov, WAN-17) a press refused this close to its slot being free is held and goes off when it is: a Nova then a
## Step pressed 100 ms apart lost the Step to the cast lock. The jump, the roll and the staff had buffers; spells had none.
const PRESS_BUFFER := 0.15
## (30 Nov, WAN-12) spells' Gloom in a live boss arena: the arena keeps FIGHT_GATHER of the place's gather so the fight
## is not a race against the dark, but every cast added its whole cost, and a Nova, Tether, Well and Shade kit made a
## Shade in 42 to 94 s, inside the fights' own length. Half: the cost is still felt, the clock is still the dark's.
const ARENA_GLOOM := 0.5

## The d-pad's words on a slot's small plate (InputSetup.event_name says "D-pad up").
const PAD_SHORT := {JOY_BUTTON_DPAD_UP: "D-up", JOY_BUTTON_DPAD_DOWN: "D-dn", JOY_BUTTON_DPAD_LEFT: "D-lt", JOY_BUTTON_DPAD_RIGHT: "D-rt"}

var player: Player
var slots: Array[Skill] = []
var using_pad := false

var _cd := PackedFloat32Array()
var _flash := PackedFloat32Array()
var _deny := PackedFloat32Array()
var _deny_why: Array[String] = []
var _charging := -1
var _charge_t := 0.0
var _swallow := false            ## the click that captured the mouse must not also cast
var boost_until := 0.0           ## Lantern Ward II: until this game time (s, Player.now()) the other slots recover faster
var last_overcharge := 0.0       ## a CHARGE release: seconds it was held past full (the Lance's Perfect)
var combat: Node                 ## r33: CombatState (statuses, crits, Resonance, Rift Surge, target)
var cast_power := 1.0            ## r33: set while a spell's cast() runs: spender + Surge damage multiplier
var cast_spent := 0              ## r33: Resonance the running cast() spends (Lance: Ember Scar x2 at RES_BIG)
var cast_surged := false         ## r33: the running cast() spends a Rift Surge
var cast_missed := false         ## the running cast() found nothing to strike and says so: MISS_CD, and no Gloom
var _cd_total := PackedFloat32Array()
var _lock := 0.0
var _casting := -1
var _cast_t := 0.0
var _cast_total := 0.0
var _least := PackedFloat64Array() ## per slot: the game time before which nothing readies it (Skill.min_recovery)
var _buf := PackedFloat32Array()  ## per slot: seconds a refused press is still held (PRESS_BUFFER)


func _ready() -> void:
	player = get_parent() as Player
	if slots.is_empty():
		slots = [SkillBolt.new(), SkillLance.new(), SkillNova.new(), SkillWard.new(), SkillStep.new()]
	for i in mini(slots.size(), SLOT_ACTIONS.size()):
		slots[i].action = SLOT_ACTIONS[i]
	var n := slots.size()
	_cd.resize(n)
	_flash.resize(n)
	_deny.resize(n)
	_deny_why.resize(n)
	_deny_why.fill("")
	_cd_total.resize(n)
	_least.resize(n)
	_buf.resize(n)
	combat = CombatState.new()
	combat.name = "Combat"
	add_child(combat)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_swallow = true


func _physics_process(delta: float) -> void:
	_firing = false
	_lock = maxf(0.0, _lock - delta)
	var boosted := boost_until > (player.now() if player != null else Time.get_ticks_msec() * 0.001)      # the game clock (Player.now(): slowed and paused with the world; WAN-19), as ward_aura.gd writes it
	for i in slots.size():
		_cd[i] = _held(i, _cd[i] - delta * (BOOST if boosted and slots[i].id != &"ward" else 1.0))
		_flash[i] = maxf(0.0, _flash[i] - delta * 3.0)
		_deny[i] = maxf(0.0, _deny[i] - delta * 2.5)
	if _swallow and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		_swallow = false
	if player != null and _charging >= 0 and player._step_t > 0.0 and not player._hollowing and not player.input_locked:
		_hold_presses(delta)                    # a Rift Step answers a tell mid-charge: the Lance waits in the staff for the tenth of a second it takes
		return
	if player == null or player.skills_locked():
		_cancel_charge()
		_stop_cast(&"cancel", "broken off")
		_hold_presses(delta)
		return
	_tick_cast(delta)
	if not _input_ok():
		_cancel_charge()
		_buf.fill(0.0)
		return
	_heat_tick(delta)
	_tick_buffer(delta)
	var h := heat()
	if h != _heat_sent:                         # the orb's light runs hot with it (CharacterRig.heat), written when it moves
		_heat_sent = h
		if player._visual != null:
			player._visual.heat = h
	for i in slots.size():
		var s := slots[i]
		if s.id == &"bolt" and Input.is_action_pressed(s.action) and player.melee_claims_primary():
			continue                     # r31: a foe in your face takes the staff, not a bolt (StaffArts)
		match s.trigger:
			Skill.Trigger.PRESS:
				if InputSetup.just(s.action):
					press(i)
			Skill.Trigger.HOLD_REPEAT:
				if Input.is_action_pressed(s.action) and _charging < 0 and _casting < 0:
					try_cast(i, 0.0, true)
			Skill.Trigger.CHARGE:
				_tick_charge(i, s, delta)
	player.set_charge_glow(charge_ratio())


## r30 staff heat: a held repeat (the Rift Bolt) fires 1.5x slower (0.28 -> 0.42 s) after HEAT_AFTER
## seconds of trigger held, until it has been let go for HEAT_COOL seconds. Rhythm (taps, the Lash,
## a Lance or a Nova between) beats holding the trigger down.
## (30 Nov, WAN-4/7: 2.0 -> 1.5 s, and the Hotbar draws it on the bolt's slot from heat(): a held trigger was the
## whole kit; now the orb runs hot sooner, and the player can see it coming)
const HEAT_AFTER := 1.5
const HEAT_COOL := 1.0
const HEAT_SLOW := 1.5
var _heat_hold := 0.0
var _heat_cool := 0.0
var _heat_sent := -1.0
var _firing := false              ## the held repeat is down and firing this tick (FIRE_MOVE, firing())


func is_hot() -> bool:
	return _heat_hold >= HEAT_AFTER


## 0..1: how close the held trigger is to heat (1 = hot): the Hotbar's ember ring on the bolt's slot.
func heat() -> float:
	return clampf(_heat_hold / HEAT_AFTER, 0.0, 1.0)


func _heat_tick(delta: float) -> void:
	var held := false
	for s in slots:
		if s.trigger == Skill.Trigger.HOLD_REPEAT and InputMap.has_action(s.action) and Input.is_action_pressed(s.action):
			held = true
			break
	# (14 Dec: audit 12) the staff's chain claims the trigger in a foe's face: that is rhythm, not a held bolt, so it
	# does not heat (it heated the orb and slowed the next bolts for swinging the staff)
	if held and player.melee_claims_primary():
		held = false
	_firing = held and _charging < 0 and _casting < 0
	if held and _charging < 0:
		_heat_hold = minf(_heat_hold + delta, HEAT_AFTER)     # (14 Dec: audit 12) capped: a let-go cools what is there
		_heat_cool = 0.0
	else:
		_heat_cool += delta
		if _heat_cool >= HEAT_COOL:
			_heat_hold = 0.0
		elif _heat_cool >= HEAT_VENT:
			# (14 Dec: audit 12) a real let-go (HEAT_VENT) cools as it lasts, gone at HEAT_COOL: a 0.9 s breath
			# between bursts was worth nothing before, the next tap found the orb as hot as it was left
			_heat_hold = maxf(0.0, _heat_hold - delta * HEAT_AFTER / (HEAT_COOL - HEAT_VENT))


func _tick_charge(i: int, s: Skill, delta: float) -> void:
	if _charging == i:
		_charge_t += delta
		var full := maxf(s.max_charge, 0.01)
		if not Input.is_action_pressed(s.action) or _charge_t >= full + OVERCHARGE:
			var c := clampf(_charge_t / full, 0.0, 1.0)
			last_overcharge = _charge_t - full
			_charging = -1
			_charge_t = 0.0
			Events.cast_stopped.emit(s.id, &"done")
			try_cast(i, c, false, true)      # the charge was the commitment: the release goes off at once
		return
	if _charging < 0 and InputSetup.just(s.action):
		press(i)


func _start_charge(i: int) -> void:
	_charging = i
	_charge_t = 0.0
	Events.cast_started.emit(slots[i].id, maxf(slots[i].max_charge, 0.01))


func _cancel_charge() -> void:
	if _charging >= 0 and _charging < slots.size():
		Events.cast_stopped.emit(slots[_charging].id, &"cancel")
	_charging = -1
	_charge_t = 0.0
	if player:
		player.set_charge_glow(0.0)


func _input_ok() -> bool:
	if _swallow:
		return false
	# a free cursor's clicks are the cursor's, but the keys cast as they still move him (every menu that frees the mouse pauses this node)
	return using_pad or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			or not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))


## Cooldown, gloom cost and flash. Returns true if the skill went off.
## The spell goes off now (no cast time: press() is the input path).
## `_released`: a finished cast or a Lance release (kept for callers; the spell's own recovery rules).
func try_cast(i: int, charge: float, quiet: bool, _released := false) -> bool:
	if i < 0 or i >= slots.size():
		return false
	var s := slots[i]
	if _cd[i] > 0.0:
		if not quiet:
			_refuse(i, "")
		return false
	var why := s.can_cast(self)
	if why != "":
		if not quiet:
			_refuse(i, why)
		return false
	# r33: a spender spends Resonance (spends()); a Rift Surge empowers the spell that uses it
	var surged: bool = combat != null and surge_fits(s) and combat.has(player, &"surge")
	if surged and s.trigger == Skill.Trigger.CHARGE:
		charge = 1.0
	var spent := spends(s, combat.stacks(player, &"resonance"), charge) if combat else 0
	cast_missed = false
	cast_spent = spent
	cast_surged = surged
	cast_power = 1.0 + CombatState.RES_PER * float(spent)
	if surged and s.id == &"lance":
		cast_power *= CombatState.SURGE_LANCE
	var ok := s.cast(self, charge)
	cast_power = 1.0
	cast_spent = 0
	cast_surged = false
	if not ok:
		return false
	_cd[i] = maxf(s.cooldown * (HEAT_SLOW if s.trigger == Skill.Trigger.HOLD_REPEAT and is_hot() else 1.0), s.min_recovery(self))
	var door := not cast_missed and _door_kept(s)
	if door:
		_cd[i] = maxf(_cd[i] * 0.5, s.min_recovery(self))
	if cast_missed:
		_cd[i] = minf(_cd[i], MISS_CD)
	_cd_total[i] = _cd[i]
	_least[i] = player.now() + minf(s.min_recovery(self), _cd[i])
	_flash[i] = 1.0
	_buf[i] = 0.0
	if s.gloom_cost > 0.0 and not door and not cast_missed:
		player.add_gloom(s.gloom_cost * (ARENA_GLOOM if player.in_boss_fight() else 1.0))
	if combat:
		_spend(s, spent, surged)
	player.note_combat()
	Events.skill_cast.emit(s.id)          # the one pose: Player poses the spell's own id (its clip, or the clip spec's stand-in)
	return true


## What the Door Kept (a Path capstone, PlayerEvasion._capstones): the first spell after a Rift Step (not the bolt, not a
## second step) spends the step's door: no Gloom, half the recovery.
func _door_kept(s: Skill) -> bool:
	if s.id == &"bolt" or s.id == &"step" or not player.has_meta(&"door_kept_until"):
		return false
	var open := float(player.get_meta(&"door_kept_until")) > player.now()
	player.remove_meta(&"door_kept_until")
	if open:
		Combo.note("DOOR KEPT", player.global_position + Vector3.UP * 2.2, Color(0.6, 0.75, 1.4))
	return open


## The staff pose for `kind` (CharacterRig.cast_pose), if the wanderer has a rig.
func _show_pose(kind: StringName) -> void:
	var rig: Variant = player.get("_visual")
	if rig is Object and (rig as Object).has_method("cast_pose"):
		(rig as Object).call("cast_pose", kind)


# --- cast lock, cast times, interrupts, the spend -----------------------------------------------

## The input path for a press of slot `i`: casts now if it is ready, otherwise refuses (each
## spell has its own recovery; there is no shared cooldown and no queue). Tests call this to
## simulate a key press.
func press(i: int) -> bool:
	if i < 0 or i >= slots.size() or slots[i] == null:
		return false
	var wait := maxf(wait_for(i), _lock)
	if wait <= 0.0:
		_buf[i] = 0.0
		return _begin(i)
	if slots[i].again(self):
		_flash[i] = 1.0
		_show_pose(slots[i].id)
		return true
	if wait <= PRESS_BUFFER and slots[i].trigger != Skill.Trigger.HOLD_REPEAT:
		_buf[i] = PRESS_BUFFER                        # nearly free: held, and it goes off the tick it is (WAN-17)
		return false
	_refuse(i, "")
	return false


## A spell pressed while the staff is mid-swing or the guard is up was thrown away (the escape Step most of all, for up to
## 0.66 s a swing): it is held for ARTS_BUFFER and goes off the tick the staff is free. The other locks (a mantle, hollowing,
## a cutscene, a pull) still drop it, and the held presses run down while locked so an old one never fires late.
const ARTS_BUFFER := 0.5
func _hold_presses(delta: float) -> void:
	for i in _buf.size():
		_buf[i] = maxf(0.0, _buf[i] - delta)
	if player == null or player.skills_locked_for_arts() or not _input_ok():
		return
	for i in slots.size():
		var s := slots[i]
		if s != null and s.trigger == Skill.Trigger.PRESS and InputMap.has_action(s.action) and InputSetup.just(s.action):
			_buf[i] = ARTS_BUFFER


## A held press goes off as soon as its slot is free; a charge only if its key is still down (a released tap would
## throw at once, not charge).
func _tick_buffer(delta: float) -> void:
	for i in _buf.size():
		if _buf[i] <= 0.0:
			continue
		_buf[i] = maxf(0.0, _buf[i] - delta)
		if maxf(wait_for(i), _lock) > 0.0 or slots[i] == null:
			continue
		_buf[i] = 0.0
		if slots[i].trigger == Skill.Trigger.CHARGE and not (InputMap.has_action(slots[i].action) and Input.is_action_pressed(slots[i].action)):
			continue
		_begin(i)


## A dodge roll cancels the cast lock so the next spell can follow the roll at once.
## Every spell ready again (the loading screen's warm-up casts each one once, then clears them).
func reset_cooldowns() -> void:
	_cd.fill(0.0)
	_least.fill(0.0)


func cancel_lock() -> void:
	_lock = 0.0


## Seconds until slot `i` could start: its own recovery, a cast in progress.
func wait_for(i: int) -> float:
	var s := slots[i]
	var w := _cd[i]
	if _casting >= 0:
		w = maxf(w, _cast_total - _cast_t)
	if _charging >= 0 and _charging != i and s.trigger == Skill.Trigger.CHARGE:
		w = maxf(w, 99.0)
	return w


## Start slot `i` (it is free): a charge, a cast with a cast time, or straight off.
func _begin(i: int) -> bool:
	var s := slots[i]
	var why := s.can_cast(self)
	if why != "":
		_refuse(i, why)
		return false
	if s.trigger == Skill.Trigger.CHARGE and player.riding != null:
		_refuse(i, "")                                    # a charge does not fill from a saddle: the slot flashes and says no
		return false
	_lock = LOCK
	var surged: bool = combat != null and surge_fits(s) and combat.has(player, &"surge")
	if s.trigger == Skill.Trigger.CHARGE:
		if surged:
			last_overcharge = -1.0                        # not a Perfect as well: the Surge is its own reward
			return try_cast(i, 1.0, false, true)          # Rift Surge: the Lance flies at full charge now
		if _charging >= 0:
			return false
		_start_charge(i)
		return true
	if s.cast_time > 0.0 and not surged:
		if _casting >= 0 or _charging >= 0:
			_refuse(i, "")                                # one cast at a time
			return false
		_casting = i
		_cast_t = 0.0
		_cast_total = s.cast_time
		Events.cast_started.emit(s.id, s.cast_time)
		_show_pose(s.pose if s.pose != &"" else s.id)     # the channel has its pose from the first instant
		return true
	return try_cast(i, 0.0, false)


func _tick_cast(delta: float) -> void:
	if _casting < 0:
		return
	var s := slots[_casting]
	_cast_t += delta
	if not s.cast_moving and _cast_t > MOVE_GRACE and player.has_method("move_intent") and float(player.call("move_intent")) > 0.3:
		_stop_cast(&"moved")
		return
	if _cast_t >= _cast_total:
		var i := _casting
		_casting = -1
		_cast_t = 0.0
		Events.cast_stopped.emit(s.id, &"done")
		try_cast(i, 0.0, false, true)


func _stop_cast(reason: StringName, word := "") -> void:
	if _casting < 0:
		return
	var id := slots[_casting].id if _casting < slots.size() else &""
	_casting = -1
	_cast_t = 0.0
	Events.cast_stopped.emit(id, reason)
	if reason == &"moved":
		word = "moved"
	if word != "" and player:
		HitText.pop(player.global_position + Vector3.UP * 2.3, word, Color(0.75, 0.8, 0.95))


## The player was struck for `amount` Wounds (after the guard): a hard blow interrupts a cast or a
## Lance charge and locks that slot; a lighter one pushes the cast back.
func on_hurt(amount: float) -> void:
	if _casting < 0 and _charging < 0:
		return
	if amount >= HARD_HIT:
		var i := _casting if _casting >= 0 else _charging
		var id := slots[i].id
		if _casting >= 0:
			_stop_cast(&"interrupted")
		else:
			_charging = -1
			_charge_t = 0.0
			player.set_charge_glow(0.0)
			Events.cast_stopped.emit(id, &"interrupted")
		_cd[i] = maxf(_cd[i], LOCKOUT)
		if _cd[i] <= LOCKOUT:
			_cd_total[i] = LOCKOUT
		if combat:
			combat.apply(player, &"shaken", 1, LOCKOUT)
		HitText.pop(player.global_position + Vector3.UP * 2.3, "INTERRUPTED", Color(1.4, 0.4, 0.35), true)
		Hints.once(&"interrupted", "A hard blow breaks a cast. Guard, dodge, or cast from cover.")
	elif _casting >= 0:
		_cast_t = maxf(0.0, _cast_t - PUSHBACK)
		HitText.pop(player.global_position + Vector3.UP * 2.3, "set back", Color(0.75, 0.8, 0.95))


## Does a Rift Surge empower `s`? (the Lance, the Nova, any spell with a cast time)
func surge_fits(s: Skill) -> bool:
	return s != null and (s.id == &"lance" or s.id == &"nova" or s.cast_time > 0.0)


## Of `held` Resonance stacks, those `s` spends: the Nova all of them, the Lance as many as its charge `c` is worth.
static func spends(s: Skill, held: int, c: float) -> int:
	if not SPENDERS.has(s.id):
		return 0
	return mini(held, maxi(1, ceili(c * CombatState.RES_MAX))) if s.trigger == Skill.Trigger.CHARGE else held


## After a spell went off: the spender's Resonance, the Surge, the Nova's resonant burst.
func _spend(s: Skill, spent: int, surged: bool) -> void:
	if surged:
		combat.consume(player, &"surge")
	if not SPENDERS.has(s.id):
		return
	if spent > 0:
		combat.consume(player, &"resonance", spent)
	if spent >= CombatState.RES_BIG:
		_heat_hold = 0.0                                  # a big spend vents the staff's heat
	combat.owe(spent)                                     # it mends when it strikes (CombatState._pay)
	if s.id == &"nova" and s.get("bursts_later") != true:     # (an Implosion's goes with its ring, when they are in)
		var r: float = float(s.call("radius")) if s.has_method("radius") else SkillNova.RADIUS
		combat.nova_burst(r, spent, surged)


## Put `s` in slot `i` (the Kindling's loadout): it listens to the slot's key. A new spell in the
## slot starts ready; the same spell keeps its recovery.
func set_slot(i: int, s: Skill) -> void:
	if i < 0 or i >= slots.size() or s == null:
		return
	var same := slots[i] != null and slots[i].id == s.id
	slots[i] = s
	s.action = SLOT_ACTIONS[i] if i < SLOT_ACTIONS.size() else s.action
	if not same:
		_cd[i] = 0.0
		_least[i] = 0.0
		if _charging == i:
			_cancel_charge()
		if _casting == i:
			_stop_cast(&"cancel")


## Take `secs` off slot `i`'s recovery (The Count, combos).
func refund(i: int, secs: float) -> void:
	if i >= 0 and i < _cd.size():
		_cd[i] = _held(i, _cd[i] - secs)


## Slot `i`'s recovery at `left` seconds, no sooner than its spell allows, whatever hurries it (a refund, a ward's light).
func _held(i: int, left: float) -> float:
	return maxf(0.0, maxf(left, _least[i] - player.now()) if player != null else left)


func slot_of(id: StringName) -> int:
	for i in slots.size():
		if slots[i] != null and slots[i].id == id:
			return i
	return -1


func _refuse(i: int, why: String) -> void:
	_deny[i] = 1.0
	_deny_why[i] = why
	if why != "":
		Events.skill_failed.emit(slots[i].id, why)


# --- read-only surface for the Hotbar ---------------------------------------------------------

func cooldown_left(i: int) -> float:
	return _cd[i]


func cooldown_ratio(i: int) -> float:
	var full := maxf(slots[i].cooldown, _cd_total[i])
	return clampf(_cd[i] / full, 0.0, 1.0) if full > 0.0 else 0.0


## r33: the recovery that is running on slot `i` (its cooldown, or an interrupt lockout).
func cooldown_total(i: int) -> float:
	return maxf(_cd_total[i], 0.0) if _cd[i] > 0.0 else slots[i].cooldown


## No shared cooldown and no spell queue (a press within PRESS_BUFFER of its slot is held, not queued on the bar).
## Kept for zz/combat_r33_test, which asks; nothing in the game reads them (the Hotbar stopped polling them, 30 Nov).
func on_gcd(_i: int) -> bool:
	return false


func gcd_left() -> float:
	return 0.0


func queued_slot() -> int:
	return -1


## Light slot `i`: its own primed() or a Rift Surge it would spend.
func slot_lit(i: int) -> bool:
	var s := slots[i]
	if s == null:
		return false
	if s.primed(self):
		return true
	return combat != null and surge_fits(s) and combat.has(player, &"surge")


func casting_slot() -> int:
	return _casting


## The cast bar: {} when idle.
func cast_info() -> Dictionary:
	if _casting >= 0:
		var s := slots[_casting]
		return {"id": s.id, "name": s.title, "t": _cast_t, "total": _cast_total, "kind": &"cast", "moving_ok": s.cast_moving, "slot": _casting, "color": s.color}
	if _charging >= 0:
		var c := slots[_charging]
		return {"id": c.id, "name": c.title, "t": _charge_t, "total": maxf(c.max_charge, 0.01), "kind": &"charge", "moving_ok": true, "slot": _charging, "color": c.color}
	return {}


func charging_slot() -> int:
	return _charging


func charge_ratio() -> float:
	if _charging < 0:
		return 0.0
	return clampf(_charge_t / maxf(slots[_charging].max_charge, 0.01), 0.0, 1.0)


## Seconds the held charge has gone past full (negative while still filling, 0 when not charging).
func overcharge() -> float:
	if _charging < 0:
		return 0.0
	return _charge_t - maxf(slots[_charging].max_charge, 0.01)


func flash(i: int) -> float:
	return _flash[i] * Access.flash()


func denied(i: int) -> float:
	return _deny[i]


func move_scale() -> float:
	if _casting >= 0:
		return CAST_MOVE if slots[_casting].cast_moving else CAST_ROOT
	if _charging >= 0:
		return CHARGE_MOVE
	return FIRE_MOVE if _firing else 1.0


## (14 Dec: audit 4) the held repeat is down and firing (not on the staff's chain): the walk slows, no sprint.
func firing() -> bool:
	return _firing


## The hotbar asks for these every frame; resolving through InputMap + DisplayServer each time is
## wasted work, so labels are cached and refreshed twice a second (rebinding still shows quickly).
var _label_cache := {}
var _label_t := 0


func key_label(i: int) -> String:
	var now := Time.get_ticks_msec()
	if now - _label_t > 500:
		_label_cache.clear()
		_label_t = now
	var pad := Settings.using_pad      # the last device in hand (Settings hears every change, menus and mouse motion included)
	var key := i * 2 + (1 if pad else 0)       # (an int key: the hotbar asks for every slot every frame, and a formatted string was built each time)
	if not _label_cache.has(key):
		_label_cache[key] = action_label(slots[i].action, pad)
	return _label_cache[key]


## The slot's key or button as the hotbar's plate shows it (30 Nov, UI-13: through InputSetup.event_name, the one namer, so a
## PlayStation or Nintendo pad gets its own words and triggers, and a key is the one the player's layout prints on it; this kept
## its own Xbox names and "RT"/"LT"). The d-pad keeps its short corner words; nothing bound on the device in hand is a dash.
static func action_label(action: StringName, pad: bool) -> String:
	var ev := InputSetup.first_event(String(action), "pad" if pad else "key")
	if ev == null:
		return "—"
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).device != InputSetup.LAYER_DEVICE:
		var b := (ev as InputEventJoypadButton).button_index
		if PAD_SHORT.has(b):
			return String(PAD_SHORT[b])
	return InputSetup.event_name(ev)
