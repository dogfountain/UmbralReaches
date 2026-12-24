extends "res://core/enemy/wretch.gd"
## boss of the Anchorholds (RealmLayout.RAIDS "anchorhold"): the Anchoress. A hermit who had
## herself walled into the Crowns' face to pray the sky still, and would not come out when the wall was
## opened: a gaunt woman at 2.3x, in grey wool and the chain she bound herself with, a cairn-stone
## anchor swinging from her right hand, a caged lantern in her left. 560 HP, three phases on a cliff
## terrace with four hermits' cairns standing in it (the room: core/world/realm/realm_pois_east_marches.gd).
##
## Phase I    "The Vow" (100-70 %)
##   Anchor Swing     the anchor flung down a lane (a long red strip, 1.3 s). Step out of the lane.
##   Chain Ring       (1.7 s) the chain whips a ring round her: stay out of it, or in the lee past it.
##   Toll of the Cell (interruptible: the lantern at her hip, or a heavy blow) she calls two Walled
##                    Hermits out of the cells; unbroken, they join the fight. The signature of the phase.
## Phase II   "The Cell Closes" (70-35 %)
##   Rockfall         stones come down off the cliff round you, one disc after another (keep moving).
##   The Undertow     (3.4 s, cannot be broken) she drags the anchor and the whole terrace slides toward
##                    her: get behind a cairn (its lee is lit) or take the full weight. The signature.
##   and the Swing, the Ring and the Toll go on.
## Phase III  "The Last Prayer" (35-0 %)
##   the lantern flares; everything quickens, the Swing comes twice (the second turned across the
##   first), the Rockfall comes in sixes and the Undertow every 17 s.

const ClipRig := preload("res://core/enemy/clip_rig.gd")
const QuestBook := preload("res://core/story/quest_book.gd")
const HermitScript := preload("res://core/enemy/wretch.gd")
const AaaGrip := preload("res://core/enemy/aaa_grip.gd")

const GRIP := {"upright": 0.0, "absolute": true, "seat": "fist", "curl": 1.2, "thumb": true}    ## a hand closed on its bail or chain, whatever the clip keys
const ID := "r37_anchoress"
const HP := 560
const SCALE := 3.0               ## 2.3 -> 3.0 (a boss in her own room)
const LANE_LEN := 10.2                ## half length of the Swing's strip (x2 on the ground; 18 Nov: x1.6 with the terrace)
const LANE_W := 1.7
const RING_R := 8.6
const SWING_EVERY := 6.5
const RING_EVERY := 10.5
const TOLL_EVERY := 24.0
const TOLL_TIME := 2.4
const ROCK_EVERY := 8.0
const UNDER_EVERY := 21.0
const UNDER_TIME := 3.4
const UNDER_WOUNDS := 44.0
const UNDER_R := 30.0                  ## the Undertow's reach: the whole terrace (drawn, and nothing past it is hit)
const LEE_R := 2.3                     ## a cairn's lee, as sheltered() tests it
const PULL := 3.4                      ## m/s the undertow drags
const GLOW := Color(2.4, 1.5, 0.5)
const SALT := Color(1.8, 1.9, 2.0)

var phase := 1
var _sig := 0
var _swing_t := 3.5
var _ring_t := 8.0
var _toll_t := 13.0
var _rock_t := 6.0
var _under_t := 15.0
var _knot_t := 0.0
var _under_left := 0.0
var _busy := 0.0
var _attuned := false
var _room: Node = null
var _arena_c := Vector3.INF
var _arena_r := 27.8                   ## the terrace's half-width east-west (BossArena.radius) and its depth_scale: read at the pull
var _arena_ds := 0.625
var _under_lees: Array[Vector3] = []   ## the Undertow's lees as drawn at its cast (sheltered() tests these, not where she drifted to)


func _init() -> void:
	super._init()
	body_kind = &"anchoress"
	max_hp = HP
	hp = float(HP)
	walk_speed = 3.2
	strike_gloom = 38.0
	chase_range = 40.0
	feint_chance = 0.0
	combo_max = 0
	can_call = false
	weak_socket = "pelvis"                       # the lantern at her hip
	weak_offset = Vector3(0.14, 0.0, -0.16)
	weak_r = 0.12
	weak_open = false


func phase_marks() -> Array[float]:
	return [0.7, 0.35]


func _build() -> void:
	# (18 Nov, Luke: "all models in the game should be blender") modelled and animated in Blender
	# (tools/blender/vb_anchoress.py) in the villagers' style: she brought her cell's wall with her, a slab of mortared
	# stones strapped to her bowed back with its squint and candle; wound in chain, blindfolded, the anchor on its chain
	# from her right fist, the caged lantern (her weak point) from her left; a move of her own for each rite. The
	# code-built body (anchoress_body.gd) is gone (30 Nov: audit EN-17, unreachable while both models are in the repo).
	var model: String = BossKit.AUTHORED.get(&"r37_anchoress", "")
	if model != "" and ResourceLoader.exists(model):
		if BossKit.is_aaa(&"r37_anchoress"):
			# (25 Nov, AAA: tools/blender/aaa_bosses/anchoress.py) UmbralHumanoid; the anchor on keyed Prop_ bones (it hangs
			# plumb and swings where her rites swing it), the lantern on a spring; the clips keep the old names and times
			var sk := BossKit.AAA_SOCKETS.duplicate()
			sk["muzzle"] = "Prop_anchor"
			sk["lantern"] = "Cloth_lantern_0"
			ClipRig.fit(self, model, &"anchoress", sk, BossKit.aaa_opts(&"r37_anchoress", {"walk_stride": 1.34}))
			# (10 Dec critic: her clips key an open hand, and the lantern's bail and the chain ran through the flat of the palm)
			# the fingers close on the bail and on the chain, and the bones carrying them move to the fist's hollow
			AaaGrip.fit(_rig, "Left", "Prop_lantern", GRIP)
			# her idle, walk and run key the chain 28 degrees off plumb, into her skirt: there it hangs straight down
			AaaGrip.fit(_rig, "Right", "Prop_chain_0", GRIP.merged({"upright": 1.0, "upright_in": [&"idle", &"walk", &"run"]}, true))
			weak_socket = "lantern"                    # the caged lantern under her left fist
			weak_offset = Vector3(-0.05, -0.07, 0.01)   # measured from the export
		else:
			ClipRig.fit(self, model, &"anchoress", {"body": "spine", "front": "chest", "muzzle": "anchor"},
					{"walk_stride": 1.4, "villager_look": true})
			weak_socket = "hand_l"                     # the lantern hangs a forearm below her left fist
			weak_offset = Vector3(0.0, -0.26, -0.03)
		_rig.scale = Vector3.ONE * 1.35
		var at := _rig.socket(weak_socket)
		if at:
			var l := OmniLight3D.new()
			l.name = "Lantern"
			l.light_color = Color(1.0, 0.66, 0.3)
			l.light_energy = 0.7
			l.omni_range = 4.5
			l.shadow_enabled = false
			at.add_child(l)
			l.position = weak_offset
			LightPolicy.apply_fade(l)              # (30 Nov) faded with distance like every other arena light
	else:
		push_error("Anchoress: no model at %s (the AAA set and the Blender glb are both missing): a bare rig stands in" % model)
		attach_rig()
	name = "Anchoress"
	BossKit.embiggen(self, SCALE)
	# (30 Nov: audit EN-8) her own melee, not the one embiggen gives all five: the anchor lifted and brought straight down
	# before her, a narrow deep blow with a long rear and a long haul back up (never chained)
	windup_time = 1.0; strike_arc = 40.0; lunge = 2.5; recover_time = 1.2; combo_max = 0; attack_gap = 1.3


## One of her own moves when the model has it (a clip of that name, timed to the cast), else false. She stands for all of it.
func _rite(clip: StringName) -> bool:
	if not (_rig is ClipRig and (_rig as ClipRig).boss_move(clip, 0.0)):
		return false
	BossKit.plant(self, (_rig as ClipRig)._lock_t)
	return true


## The fight was held mid-rite (BossKit.hold).
func on_held() -> void:
	_knot_t = 0.0
	_busy = 0.0
	_under_left = 0.0
	_under_lees.clear()


func on_engaged(arena: Node) -> void:
	BossKit.intro(self, GLOW, 2.2)
	_room = arena.get("room") as Node if arena != null else null
	if arena is Node3D:
		_arena_c = (arena as Node3D).global_position
	if arena is BossArena:
		_arena_r = (arena as BossArena).radius
		_arena_ds = maxf((arena as BossArena).depth_scale, 0.1)
	_attuned = QuestBook.attuned(ID)
	var line := "\"Not yet. Not yet.\" The Anchoress turns in her chain and does not stop praying."
	# Tamsin's task (vow_cell): what the wanderer brought to the wall is known to her, and she holds the vow with less
	match QuestBook.pick("vow_cell"):
		"bread":
			max_hp = roundi(float(max_hp) * 0.9)
			line = "\"Not yet.\" She turns in her chain. There is bread on her breath, and she does not raise the anchor quite so high."
		"name":
			max_hp = roundi(float(max_hp) * 0.85)
			line = "\"...here.\" Someone has said her name through the wall, and the Anchoress answers it, and cannot quite go back to praying."
		"break":
			line = "\"The wall.\" She turns, and there is no wall to turn to. The sky is over her head for the first time in nine winters, and she is afraid of it."
	hp = float(max_hp)
	get_tree().create_timer(0.3, false, true).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_alive():
			BossKit.emote(self, line))


func _absorb(dmg: float, from: Node) -> float:
	return BossKit.absorb(self, dmg, from, BossKit.phase_floor(self, phase, phase_marks(), _sig))


# --- the look: boss_anchoress.glb (tools/blender/boss_anchoress.py), dressed by GruntModel as body_kind "anchoress":
# one skinned body (wool, chain, hood), the anchor on hand_r and the lantern on hand_l as rigid parts ---------


# --- the fight ------------------------------------------------------------------------------------

func _cairns() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _room != null and is_instance_valid(_room) and _room.has_meta("cairns"):
		for c: Variant in _room.get_meta("cairns"):
			out.append(c as Vector3)
	return out


## Is `at` in the lee of a cairn against the Anchoress (the lit spot 1.6 m behind it)? During the Undertow, the lees drawn at
## its cast (30 Nov: audit EN-21; knockback in its RECOVER drifted her, and the tested lee drifted off the drawn one).
func sheltered(at: Vector3) -> bool:
	for spot: Vector3 in (_under_lees if not _under_lees.is_empty() else _lees()):
		if Vector2(at.x - spot.x, at.z - spot.z).length() < LEE_R:
			return true
	return false


## Is the wanderer in one of the lees the Undertow drew (false with none, or no wanderer)?
func sheltered_at_cast() -> bool:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null
	return p != null and not _under_lees.is_empty() and sheltered(p.global_position)


## The lit spot behind each cairn, away from her: where the Undertow cannot reach.
func _lees() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Vector3 in _cairns():
		var d := c - global_position
		d.y = 0.0
		if d.length() >= 0.5:
			out.append(c + d.normalized() * 1.6)
	return out


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _state == DEAD:
		return
	if phase == 1 and hp <= float(max_hp) * 0.7:
		phase = 2
		_sig = 0
		_busy = 0.0
		BossKit.transition(self, "The wall closes. The cliff remembers every stone.", GLOW)
		_rock_t = 3.0
		_under_t = 9.0
	elif phase == 2 and hp <= float(max_hp) * 0.35:
		phase = 3
		# (30 Nov: audit EN-1) the last prayer has no ward, as the Abbot's burn: nothing in III counted toward the floor
		# (the Swing and the Toll count only in I, the Undertow only in II), so she was held at 1 HP for ever
		_sig = BossKit.SIG_NEEDED
		_busy = 0.0
		BossKit.transition(self, "The lantern flares. The last prayer is the loudest.", Color(2.6, 1.0, 0.3))
		match QuestBook.pick("vow_cell"):                    # what was brought to the wall is remembered in her last prayer
			"bread":
				BossKit.emote(self, "She lowers the lantern a hand's breadth. She has not eaten so well in nine winters.", Color(0.95, 0.85, 0.6))
			"name":
				BossKit.emote(self, "\"Here,\" she says, to the dark, and for a moment the prayer is only a woman talking to herself.", Color(0.95, 0.85, 0.6))
		walk_speed *= 1.15
	_knot_t = maxf(0.0, _knot_t - delta)
	weak_open = _knot_t > 0.0
	_busy = maxf(0.0, _busy - delta)
	if _under_left > 0.0:
		if cast_name == "The Undertow":
			_tick_under(delta)
		else:
			_under_left = 0.0                    # the phase turned under it: its red is gone, and the drag goes with it
			_under_lees.clear()
	if _ward_t > 0.0 or _p == null:
		return
	var q := 0.78 if phase >= 3 else 1.0
	_swing_t -= delta
	_ring_t -= delta
	_toll_t -= delta
	if phase >= 2:
		_rock_t -= delta
		_under_t -= delta
	if casting() or _busy > 0.0:
		if casting() and cast_name in ["Chain Ring", "The Undertow", "Toll of the Cell", "Anchor Swing"]:
			_state_t = minf(_state_t, 0.0)
			velocity.x = 0.0
			velocity.z = 0.0
		return
	if phase >= 2 and _under_t <= 0.0 and _dist < 30.0:
		_under_t = (UNDER_EVERY - (4.0 if phase >= 3 else 0.0))
		_swing_t = maxf(_swing_t, UNDER_TIME + 1.5)
		_ring_t = maxf(_ring_t, UNDER_TIME + 2.5)
		_undertow()
	elif _toll_t <= 0.0 and _hermits() < 3:
		_toll_t = TOLL_EVERY * q
		_swing_t = maxf(_swing_t, TOLL_TIME + 1.0)
		_toll()
	elif phase >= 2 and _rock_t <= 0.0:
		_rock_t = ROCK_EVERY * q
		_rockfall()
	elif _swing_t <= 0.0:
		_swing_t = SWING_EVERY * q
		_swing(0.0)
		if phase >= 3:
			_double_swing()
	elif _ring_t <= 0.0 and _dist < RING_R + 4.0:
		_ring_t = RING_EVERY * q
		_chain_ring()


func _hermits() -> int:
	if not is_inside_tree():
		return 0
	var n := 0
	var bid := String(get_meta(&"boss_id", ""))
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		if e != self and e is Enemy and (e as Enemy).is_alive() and String((e as Node).get_meta(&"summoned_by", "")) == bid:
			n += 1
	return n


## Anchor Swing: the strip down which the anchor flies, from her feet through where you stand.
func _swing(turn: float) -> void:
	var to := _p.global_position - global_position
	to.y = 0.0
	if to.length() < 0.5:
		return
	var yaw := atan2(-to.x, -to.z) + turn
	_face_dir = to.normalized().rotated(Vector3.UP, turn)      # down the lane, as the yaw is
	_set_state(RECOVER)
	_state_t = -1.3
	_tell(1.3)
	_glint = 1.0
	BossKit.cast(self, "Anchor Swing", 1.3)
	if turn == 0.0:
		_sig += 1 if phase == 1 else 0
	BossKit.zone(get_parent(), global_position, 1.3, 30.0, {"by": self, "rect": Vector2(LANE_W, LANE_LEN), "yaw": yaw, "color": GLOW})
	say("windup", global_position + Vector3.UP * 2.0, 1.0, 0.6)
	_strike_after(1.3 - 0.26)              # the strike clip's anchor meets the floor 0.26 s in: on the lane's landing


func _double_swing() -> void:
	get_tree().create_timer(1.35, false, true).timeout.connect(_second_swing.bind(move_serial))


func _second_swing(serial: int) -> void:
	if serial == move_serial and is_alive() and _p != null and _ward_t <= 0.0 and not casting():
		_swing(0.7 if randf() < 0.5 else -0.7)


## Her body acts each move (18 Nov: in the trailer she stood still through every attack; these drove only the old
## HunchRig). The Blender ClipRig and HunchRig answer the same three calls.
func _tell(dur: float) -> void:
	if _rig is ClipRig:
		(_rig as ClipRig).telegraph(dur)
	elif _rig is HunchRig:
		(_rig as HunchRig).telegraph(dur)


func _howl(dur: float) -> void:
	if _rig is ClipRig:
		(_rig as ClipRig).howl(dur)
	elif _rig is HunchRig:
		(_rig as HunchRig).howl(dur)


## The blow lands `after` seconds from now (the anchor at the end of its swing, the stamp of the rockfall).
func _strike_after(after: float) -> void:
	get_tree().create_timer(after, false, true).timeout.connect(_rig_strike.bind(move_serial))


func _rig_strike(serial: int) -> void:
	if not is_alive() or serial != move_serial:
		return                                   # (broken out of it, or the fight was held)
	if _rig is ClipRig:
		(_rig as ClipRig).strike()
	elif _rig is HunchRig:
		(_rig as HunchRig).strike()


## Chain Ring: the chain whips out round her.
func _chain_ring() -> void:
	_set_state(RECOVER)
	_state_t = -1.7
	_glint = 1.0
	if not _rite(&"chain_ring"):            # drawn out and whirled round her once and a half, landing with the ring
		_tell(1.7)
		_strike_after(1.55)
	var r := RING_R + (1.8 if phase >= 3 else 0.0)
	BossKit.cast(self, "Chain Ring", 1.7)
	BossKit.zone(get_parent(), global_position, 1.7, 28.0, {"by": self, "radius": r, "color": SALT})
	Vfx.ring(global_position + Vector3.UP * 0.2, r, SALT, 1.7, 0.1, Vector3.UP, 1.1)


## Toll of the Cell: she calls the cells. The lantern at her hip burns open; break it and the call dies.
func _toll() -> void:
	_set_state(RECOVER)
	_state_t = -TOLL_TIME
	_knot_t = TOLL_TIME
	_glint = 1.0
	if not _rite(&"toll"):                   # the lantern lifted high to the cells, shaken, held till the call
		_howl(TOLL_TIME)
	BossKit.cast(self, "Toll of the Cell", TOLL_TIME, true, _tolled)
	BossKit.emote(self, "The Anchoress lifts her lantern to the cells.", Color(1.0, 0.82, 0.5))
	if phase == 1:
		_sig += 1
	SpellFx.shell(global_position + Vector3.UP * hp_bar_y * 0.5, hp_bar_y * 0.3, hp_bar_y * 0.55, Color(0.9, 0.6, 0.3), TOLL_TIME)


func _tolled() -> void:
	_knot_t = 0.0
	var adds := BossKit.add_wave(self, HermitScript, global_position, 2 if not _attuned else 1, 4, "Walled Hermit", 4.5)
	if not adds.is_empty():
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), "the cells open", GLOW)


func _on_weak_hit(_dmg: float) -> void:
	if _knot_t <= 0.0:
		return
	_knot_t = 0.0
	weak_open = false
	if not interrupt(null):
		_torn("the lantern gutters")


func _on_cast_interrupted(n: String) -> void:
	if n == "Toll of the Cell":
		_torn("the lantern gutters")


func _torn(line: String) -> void:
	_knot_t = 0.0
	weak_open = false
	cancel_moves()
	_stagger_cd = 0.0
	stagger()
	_broken_t = BOSS_BROKEN
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), line, WEAK_COL, true)
	Vfx.burst(global_position + Vector3.UP * hp_bar_y * 0.5, GLOW, {"count": 40, "life": 0.6, "speed": Vector2(2.0, 6.0), "size": 0.06, "gravity": -6.0})


## Rockfall: discs of falling stone round you, one after another; the first on your own feet.
func _rockfall() -> void:
	BossKit.cast(self, "Rockfall", 1.4)
	if not _rite(&"rockfall"):               # she stamps (at 1.1 s); the cliff answers
		_tell(1.1)
		_strike_after(1.1)
	BossKit.emote(self, "Stones come down off the cliff.", Color(1.0, 0.7, 0.4))
	var n := 6 if phase >= 3 else 4
	var c := BossKit.at_feet(_p)
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.6
		var at := c + Vector3(cos(a), 0.0, sin(a)) * (0.0 if i == 0 else randf_range(4.8, 10.4))
		if _arena_c != Vector3.INF:
			var off := at - _arena_c
			off.y = 0.0
			var oe := Vector2(off.x, off.z / _arena_ds)             # on the terrace's own scale (the arena's ellipse, not numbers kept by hand)
			if oe.length() > _arena_r - 3.0:
				oe = oe.normalized() * (_arena_r - 3.0)
				at = _arena_c + Vector3(oe.x, 0.0, oe.y * _arena_ds)
		if i > 0:
			at = BossKit.on_floor(self, at)
		var delay := 1.4 + 0.45 * float(i)
		BossKit.zone(get_parent(), at, delay, 24.0, {"by": self, "radius": 2.6, "spikes": "bone", "color": Color(1.5, 0.8, 0.4)})
		if i == 0:
			_busy = 1.2
	Sfx.play_stream(Synth.get_stream("stagger"), global_position + Vector3.UP * 2.0, 0.0, 0.5)


## The Undertow: the whole terrace slides toward her; only a cairn's lee holds.
func _undertow() -> void:
	_set_state(RECOVER)
	_state_t = -UNDER_TIME
	velocity = Vector3.ZERO
	_glint = 1.0
	if not _rite(&"undertow"):               # the anchor bitten into the floor, hauled in hand over hand
		_howl(UNDER_TIME)
	BossKit.cast(self, "The Undertow", UNDER_TIME, false, _under_lands)
	BossKit.emote(self, "She drags the anchor. The terrace slides toward her.", Color(1.0, 0.6, 0.35))
	_under_left = UNDER_TIME
	_sig += 1 if phase == 2 else 0
	var shields: Array = []
	for c: Vector3 in _cairns():
		shields.append(c)
	BossKit.lee_marks(global_position, shields, UNDER_TIME, Color(1.4, 1.5, 1.9))
	# the whole terrace fills toward her: the red is where it hits, the cairns' lees cut out of it (it had no red at all)
	var holes: Array = []
	_under_lees = _lees()
	for spot: Vector3 in _under_lees:
		holes.append([spot, LEE_R])
	var drag := SpellFx.danger(global_position, UNDER_TIME, {"radius": UNDER_R, "color": GLOW, "holes": holes})
	if drag:
		track_move(drag)
	Vfx.ring(global_position + Vector3.UP * 0.2, 14.0, GLOW, UNDER_TIME, 0.1, Vector3.UP, 1.0)
	Sfx.play_stream(Synth.get_stream("chant"), global_position + Vector3.UP * 2.0, 2.0, 0.4)


func _tick_under(delta: float) -> void:
	_under_left -= delta
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		return
	var d := global_position - p.global_position
	d.y = 0.0
	if d.length() < 2.6 or sheltered(p.global_position):
		return
	BossKit.push(p, d, PULL, delta)


func _under_lands() -> void:
	_under_left = 0.0
	var drawn := sheltered_at_cast()       # tested against the lees drawn at the cast, then they are let go
	_under_lees.clear()
	if not is_alive():
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	if p == null:
		return
	var d := p.global_position - global_position
	Vfx.burst(global_position + Vector3.UP * 0.3, SALT, {"count": 40, "life": 0.8, "speed": Vector2(4.0, 10.0), "size": 0.07, "gravity": -1.0, "ring": 8.0})
	if drawn:
		HitText.pop(p.global_position + Vector3.UP * 2.2, "sheltered", Color(0.75, 0.9, 1.0))
	elif p.is_evading():
		p.on_evaded(self)
	elif Vector2(d.x, d.z).length() > UNDER_R:
		pass                                   # off the terrace: past the red
	elif Vector2(d.x, d.z).length() < 2.8:
		HitText.pop(p.global_position + Vector3.UP * 2.2, "under the anchor", Color(1.0, 0.7, 0.4))
		p.take_wound(UNDER_WOUNDS * 0.6 * dmg_mult, global_position)
	else:
		p.take_wound(UNDER_WOUNDS * dmg_mult, global_position)


func voice_family() -> String:
	return "anchoress"


## Her vow ends the way she asked: not broken, only finished.
func _die() -> void:
	BossKit.emote(self, "She sets the anchor down. The chain goes slack. \"I can stop,\" she says, to nobody, and does.", Color(0.95, 0.85, 0.65))
	super._die()
