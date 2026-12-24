class_name HierarchVoice
extends Husk
## The Speaking Crown: boss of the Fallen Hierarch's skull (core/world/hierarch_raid.gd). The colossus's
## head was hollow so that one voice could be heard across the Marches; the cantor who spoke the Hierarch's
## edicts through it was never let out. A husk of cracked stone cope and a speaking-horn for a head, 3.4x,
## on the floor of the split skull. Sound is its weapon: everything it does is a cone, a ring or a sweep that
## fills red first, and its tell is the horn opening (the mouth is the weak point while it gathers an edict).
##
## Phase I   "The Edict" (100-65 %)
##   Edict of Silence   (interruptible: a blow into the open horn, or a heavy blow) a wide cone fills; if it
##                      lands it wounds. The signature: break it or stand out of it.
##   Echo               (after an edict) the same voice returns: a ring round it, its own feet safe.
##   Falling Crown      the skull sheds its tiara: discs of falling stone round you, each filled first.
##   its own melee (audit EN-8): a slow two-fisted hammer, the stone cope brought down in front of it.
## Phase II  "The Fall" (65-30 %)
##   Choir              two Cantors answer from the dark (chanters), up to four. While one sings, every edict
##                      is voiced from its mouth too, a narrower cone at you: a crossfire. Silence them first.
##                      (30 Nov: audit EN-8, EN-20: it was the shared "the boss takes a third less" ward, and in III
##                      its line said so while the reduction held only in II.)
##   Toll of the Crown  (cannot be broken) the crown's tines fall in a sweep: lanes from the centre, one after
##                      another, round the whole floor like a clock hand. Move with the gap, not against it.
##   Double Edict       two cones at once.
## Phase III "The Turning Sky" (30-0 %)
##   Verdict            three rings burst outward, one after another: stand in the gaps between them.
##   everything comes quicker; the stone falls more often.
## Save state: Travel.bosses_slain "r37_hierarch" (the arena). Loot: the fallback table + the trophy.

const QuestBook := preload("res://core/story/quest_book.gd")
const ClipRig := preload("res://core/enemy/clip_rig.gd")
const SCALE := 3.4
## The AAA model's throat from the Head joint, in rig axes (-Z forward; measured from the export)
const THROAT_AT := Vector3(0.0, 0.19, -0.09)
const HP := 640
const EDICT_TIME := 2.2
const EDICT_R := 27.0              ## (18 Nov: x1.6 with the fight's yard; 17 before)
const EDICT_EVERY := 11.0
const FALL_EVERY := 8.5
const CHOIR_EVERY := 30.0
## Casts it stands still through, and starts nothing else in (each of its own clips plants it for its length too, BossKit.plant).
const SPEECH_HOLD := ["Edict of Silence", "Double Edict", "Toll of the Crown", "Verdict", "Echo", "Falling Crown"]
const TOLL_LANES := 19           ## the clock hand goes all the way round: its last lane falls where you stood when it began
const TOLL_FIRST := 1.6          ## seconds to the first lane, and
const TOLL_STEP := 0.18          ## from each to the next
const TOLL_EVERY := 24.0
const VERDICT_EVERY := 17.0
const CANTOR := preload("res://core/enemy/chanter.gd")
const Raid := preload("res://core/world/hierarch_raid.gd")

var phase := 1
var _sig := 0                    ## edicts shown (landed or broken) this phase
var _edict_t := 6.0
var _fall_t := 3.0
var _choir_t := 12.0
var _toll_t := 14.0
var _verdict_t := 5.0
var _open_t := 0.0               ## seconds the horn stays open (the edict's windup)
var _echo_pending := 0.0
var _arena_c := Vector3.INF
var _arena_r := 20.0
var _room: Raid = null
var _edict_dir := Vector3.FORWARD


func _init() -> void:
	super._init()
	body_kind = &"hierarch"
	max_hp = HP
	hp = float(HP)
	walk_speed = 3.0
	strike_gloom = 40.0
	weak_socket = "head"                      # the horn's mouth
	weak_offset = Vector3(0.0, -0.34, -0.75)
	weak_r = 0.28
	weak_open = false


func phase_marks() -> Array[float]:
	return [0.65, 0.3]


func _build() -> void:
	# (17 Nov, Luke: bosses "simple like the villager", "4/5x size") built in the villagers' style to its own design
	# (core/enemy/crown_body.gd): a squat stone husk under a cracked cope, a bronze speaking-horn for a head; posed by
	# formula (core/enemy/villager_boss_rig.gd, removed 30 Nov)
	# (18 Nov, Luke: "all models in the game should be blender") modelled and animated in Blender
	# (tools/blender/vb_speaking_crown.py): a squat stone cope cracked with embers, great pauldrons and bronze-bound
	# fists, a bronze speaking-horn whose six petals close to a bud and flower open when it speaks (the tell; the
	# throat glowing within is the weak point), a crown of stone tines round its root; a move of its own for each
	# edict. The code-built body (crown_body.gd) is gone (30 Nov: audit EN-17, unreachable while the models are in).
	var model: String = BossKit.AUTHORED.get(&"r37_hierarch", "")
	if model != "" and ResourceLoader.exists(model) and BossKit.is_aaa(&"r37_hierarch"):
		# (25 Nov, AAA: tools/blender/aaa_bosses/speaking_crown.py) UmbralHumanoid; the horn rides the Head bone, its six
		# petals on keyed Prop_ bones (a bud at rest, flowering on the edicts), the stone bell's plates on springs
		ClipRig.fit(self, model, &"hierarch", BossKit.AAA_SOCKETS,
				BossKit.aaa_opts(&"r37_hierarch", {"walk_stride": 1.4, "cap": 0.86}))
		_rig.scale = Vector3.ONE * 0.98             # 2.52 m to the horn's rim in body units: the old 8.4 m at SCALE
		weak_offset = THROAT_AT                      # the glowing throat, up the horn from its root on the shoulders
	elif model != "" and ResourceLoader.exists(model):
		ClipRig.fit(self, model, &"hierarch", {"body": "spine", "front": "chest", "muzzle": "head"},
				{"walk_stride": 1.4, "villager_look": true, "cap": 0.86})
		_rig.scale = Vector3.ONE * 1.1              # 2.1 m to the horn's rim in body units: about 7.9 m at SCALE
		weak_offset = Vector3(0.0, 0.33, -0.29)      # the glowing throat, up the horn from its root on the shoulders
	else:
		push_error("Speaking Crown: no model at %s (the AAA set and the Blender glb are both missing): a bare rig stands in" % model)
		attach_rig()
	name = "HierarchVoice"
	BossKit.embiggen(self, SCALE)
	# (30 Nov: audit EN-8) its own melee, not the one embiggen gives all five: a slow two-fisted hammer, the cope brought down
	# in a narrow cone right in front of it (long rear, a step, a long open recovery), never chained; a stone thing's pace
	windup_time = 1.05; strike_arc = 45.0; lunge = 2.0; recover_time = 1.15; combo_max = 0; attack_gap = 1.6
	posture({"hunch": 0.0, "crouch": 0.0, "arm_reach": 0.12, "head_jut": 0.0, "limp": 0.0, "sway": 0.25, "twitch": 0.0, "splay": 0.2})


func on_engaged(arena: Node) -> void:
	BossKit.intro(self, BossKit.BONE, 2.4)
	_room = (arena as BossArena).room as Raid if arena is BossArena else null
	if arena is Node3D:
		_arena_c = (arena as Node3D).global_position
		_arena_r = (arena as BossArena).radius if arena is BossArena else 20.0
	# Lowe's task (horn_end): what was done about the note changes how it begins
	var line := "The skull rings. Something in the horn draws breath, and it is small."
	match QuestBook.pick("horn_end"):
		"sung":
			max_hp = roundi(float(max_hp) * 0.85)
			line = "The skull rings, and falters. The note has been sung to, and does not know what to do with its own last line."
		"broke":
			line = "The skull rings through a chipped lip. The note is thin and cracked, and furious, and still a boy's."
		"left":
			line = "The skull rings, steady as ever. The boy in the horn is keeping his word."
	hp = float(max_hp)
	BossKit.emote(self, line)


func _absorb(dmg: float, from: Node) -> float:
	return BossKit.absorb(self, dmg, from, BossKit.phase_floor(self, phase, phase_marks(), _sig))


## One of its own moves when the model has it (a clip of that name, `dur` s long or its own length), else false. It stands for
## all of it.
func _rite(clip: StringName, dur := 0.0) -> bool:
	if not (_rig is ClipRig and (_rig as ClipRig).boss_move(clip, dur)):
		return false
	BossKit.plant(self, (_rig as ClipRig)._lock_t)
	return true


## The fight was held mid-edict (BossKit.hold): no echo comes of it, and the horn is shut.
func on_held() -> void:
	_open_t = 0.0
	_echo_pending = 0.0


## Its body acts each move (18 Nov: in the trailer it stood still through every attack; this drove only the old
## HunchRig). The Blender ClipRig and HunchRig answer the same calls.
func _howl(t: float) -> void:
	if _rig is ClipRig:
		(_rig as ClipRig).howl(t)
	elif _rig is HunchRig:
		(_rig as HunchRig).howl(t)


func _tell(t: float) -> void:
	if _rig is ClipRig:
		(_rig as ClipRig).telegraph(t)
	elif _rig is HunchRig:
		(_rig as HunchRig).telegraph(t)


func _strike_after(after: float) -> void:
	get_tree().create_timer(after, false, true).timeout.connect(_rig_strike.bind(move_serial))


func _rig_strike(serial: int) -> void:
	if not is_alive() or serial != move_serial:
		return                                   # (broken out of it, or the fight was held)
	if _rig is ClipRig:
		(_rig as ClipRig).strike()
	elif _rig is HunchRig:
		(_rig as HunchRig).strike()


## Its Cantors still singing (flagged at the call: a meta lookup per foe, once an edict, not a name compare every blow).
func cantors() -> Array[Enemy]:
	var out: Array[Enemy] = []
	if not is_inside_tree():
		return out
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		if e != self and e is Enemy and (e as Enemy).is_alive() and (e as Node).has_meta(&"crown_cantor"):
			out.append(e as Enemy)
	return out


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _state == DEAD:
		return
	if phase == 1 and hp <= float(max_hp) * 0.65:
		phase = 2
		_sig = 0
		_edict_t = 8.0
		_choir_t = 3.0
		_toll_t = 12.0
		BossKit.transition(self, "The horn splits. A second voice, and a third.", BossKit.BONE)
		BossKit.emote(self, "The crown sheds its tines. The Choir answers.", Color(1.0, 0.82, 0.5))
		if _room != null:
			_room.set_mood("fall")
	elif phase == 2 and hp <= float(max_hp) * 0.3:
		phase = 3
		_sig = 0
		_verdict_t = 5.0
		_edict_t = 7.0
		walk_speed = 3.7
		BossKit.transition(self, "", BossKit.RAGE, 1.6)
		BossKit.emote(self, "The sky turns in the horn. The Verdict.", Color(1.0, 0.45, 0.3))
		if _room != null:
			_room.set_mood("sky")
	_open_t = maxf(0.0, _open_t - delta)
	weak_open = _open_t > 0.0
	if _ward_t > 0.0 or _p == null:
		return
	var quick := 0.8 if phase >= 3 else 1.0
	_fall_t -= delta
	_edict_t -= delta
	if phase >= 2:
		_choir_t -= delta
		_toll_t -= delta
	if phase >= 3:
		_verdict_t -= delta
	if _echo_pending > 0.0:
		_echo_pending -= delta
		if _echo_pending <= 0.0:
			_echo()
		return                                   # nothing else is begun over the echo of an edict
	if casting():
		if cast_name in SPEECH_HOLD:
			_state_t = minf(_state_t, 0.0)       # it holds still while it speaks
			velocity.x = 0.0
			velocity.z = 0.0
		return
	if not is_on_floor():
		return
	if phase >= 3 and _verdict_t <= 0.0:
		_verdict_t = VERDICT_EVERY * quick
		_edict_t = maxf(_edict_t, 4.5)
		_toll_t = maxf(_toll_t, 5.0)
		_verdict()
	elif phase >= 2 and _toll_t <= 0.0:
		_toll_t = TOLL_EVERY * quick
		_edict_t = maxf(_edict_t, 5.0)
		_toll()
	elif phase >= 2 and _choir_t <= 0.0:
		_choir_t = CHOIR_EVERY
		BossKit.cast(self, "Call the Choir", 1.6, false, _choir)
		BossKit.emote(self, "Cantors answer out of the cracks, and take up the edict.")
		if not _rite(&"choir"):
			_howl(1.4)
	elif _edict_t <= 0.0 and _dist < 24.0:
		_edict_t = EDICT_EVERY * quick - (1.5 if phase == 2 else 0.0)
		_fall_t = maxf(_fall_t, EDICT_TIME + 1.0)
		_edict(2 if phase >= 2 else 1)
	elif _fall_t <= 0.0:
		_fall_t = FALL_EVERY * quick
		_falling_crown()


## Edict of Silence: the horn opens, a cone fills toward you. `n` cones (two fan apart in phase II).
func _edict(n: int) -> void:
	var to := _p.global_position - global_position
	to.y = 0.0
	if to.length() < 0.5:
		return
	_edict_dir = to.normalized()
	_face_dir = _edict_dir
	_set_state(RECOVER)
	_state_t = -EDICT_TIME
	velocity = Vector3.ZERO
	_glint = 1.0
	_open_t = EDICT_TIME + 0.05
	if not _rite(&"edict"):                  # it plants its feet; the horn tips at you and flowers open
		_howl(EDICT_TIME)
	var label := "Edict of Silence" if n == 1 else "Double Edict"
	BossKit.cast(self, label, EDICT_TIME, true, _edict_lands)
	BossKit.emote(self, "The horn opens toward you, and the throat in it glows.", Color(1.0, 0.82, 0.45))
	var yaw0 := atan2(-_edict_dir.x, -_edict_dir.z)
	for k in n:
		var yaw := yaw0 + (0.0 if n == 1 else deg_to_rad(26.0) * (float(k) - 0.5) * 2.0)
		BossKit.zone(get_parent(), global_position, EDICT_TIME, 30.0, {"by": self, "radius": EDICT_R, "half_angle": 0.62, "yaw": yaw, "h": 3.0,
			"color": BossKit.BONE})
	# the Choir takes it up: each Cantor's own narrower cone at you, filled over the same breath (its red is the truth)
	for cn in cantors():
		var cd := _p.global_position - cn.global_position
		cd.y = 0.0
		if cd.length() > 0.5:
			BossKit.zone(get_parent(), cn.global_position, EDICT_TIME, 18.0, {"by": self, "radius": minf(cd.length() + 6.0, 16.0), "half_angle": 0.36,
				"yaw": atan2(-cd.x, -cd.z), "h": 3.0, "color": Color(1.6, 1.3, 0.8)})
			Vfx.arc(global_position + Vector3.UP * hp_bar_y * 0.8, cn.global_position + Vector3.UP * 1.6, Color(1.6, 1.3, 0.8), EDICT_TIME * 0.5, 0.3)
	Sfx.play_stream(Synth.get_stream("chant"), global_position + Vector3.UP * 3.0, 3.0, 0.55)


func _edict_lands() -> void:
	if not is_alive():
		return
	_sig += 1
	_open_t = 0.0
	Vfx.ring(global_position + Vector3.UP * 0.2, 9.0, BossKit.BONE, 0.7, 0.08, Vector3.UP, 1.3)
	_echo_pending = 1.5


## The voice returns off the walls: a ring round it, its own feet the safe place.
func _echo() -> void:
	if not is_alive() or _ward_t > 0.0:
		return
	BossKit.cast(self, "Echo", 1.3)
	BossKit.plant(self, 1.3)                 # its own feet are the safe ground: it does not walk off them
	if not _rite(&"echo"):                   # it shudders, the petals rattling, as the ring breaks
		_tell(1.0)
		_strike_after(1.0)
	var c := global_position
	BossKit.zone(get_parent(), c, 1.3, 24.0, {"by": self, "radius": 12.8, "holes": [[c, 3.8]], "color": Color(2.0, 1.4, 0.6), "h": 2.5})


func _on_weak_hit(_dmg: float) -> void:
	if _open_t <= 0.0:
		return
	_open_t = 0.0
	weak_open = false
	if not interrupt(null):
		_torn("the horn chokes")


func _on_cast_interrupted(n: String) -> void:
	if n == "Edict of Silence" or n == "Double Edict":
		_sig += 1
		_torn("the edict breaks in its mouth")


func _torn(line: String) -> void:
	_open_t = 0.0
	weak_open = false
	_echo_pending = 0.0
	cancel_moves()
	_stagger_cd = 0.0
	stagger()
	_broken_t = BOSS_BROKEN
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), line, WEAK_COL, true)
	Vfx.burst(global_position + Vector3.UP * hp_bar_y * 0.6, BossKit.BONE, {"count": 40, "life": 0.6, "speed": Vector2(2.0, 6.0), "size": 0.06, "gravity": -6.0})


## Falling Crown: stone drops round you (and one on you), every disc filled first.
func _falling_crown() -> void:
	var n := 4 if phase == 1 else (5 if phase == 2 else 7)
	var space := get_world_3d().direct_space_state
	var c: Vector3 = _arena_c if _arena_c != Vector3.INF else global_position
	BossKit.cast(self, "Falling Crown", 1.5)
	BossKit.plant(self, 1.5)
	if not _rite(&"falling_crown"):          # it hunches; the horn jerks side to side; the stones go
		_tell(1.2)
		_strike_after(1.2)
	BossKit.emote(self, "The skull sheds its crown.", Color(1.0, 0.7, 0.4))
	for i in n:
		var at := BossKit.at_feet(_p)
		if i > 0:
			var a := randf() * TAU
			at += Vector3(cos(a), 0.0, sin(a)) * randf_range(5.0, 17.6)
		var d := at - c
		d.y = 0.0
		if d.length() > _arena_r - 2.0:
			at = c + d.normalized() * (_arena_r - 2.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 8.0, Layers.WORLD))
		if not hit.is_empty():
			at = hit.position
		BossKit.zone(get_parent(), at, 1.5 + 0.12 * float(i), 24.0, {"by": self, "radius": 2.7, "spikes": "", "color": Color(1.8, 1.1, 0.5), "h": 2.5})
		if _room != null:
			_room.rain_stone(at, 1.5 + 0.12 * float(i))


func _choir() -> void:
	var adds := BossKit.add_wave(self, CANTOR, global_position, 2, 4, "Cantor", 7.0)
	for a in adds:
		a.set_meta(&"crown_cantor", true)
		SpellFx.column(a.global_position, 0.8, 4.0, 0.6)
	if not adds.is_empty():
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), "the choir answers", BossKit.BONE)


## Toll of the Crown: lanes from the centre, one after another, a clock hand round the floor.
func _toll() -> void:
	var last := TOLL_FIRST + TOLL_STEP * float(TOLL_LANES - 1)
	BossKit.plant(self, last)
	velocity = Vector3.ZERO
	_glint = 1.0
	var clip := (_rig as ClipRig)._len(&"toll") if _rig is ClipRig else 0.0
	if not _rite(&"toll", clip * last / 4.2):     # the horn bowed, the trunk turning like the clock hand of its lanes (4.2 s of the clip)
		_howl(2.4)
	BossKit.cast(self, "Toll of the Crown", last)    # the bar runs to the last lane (it ended at 2.4 s, 1.8 s before it)
	BossKit.emote(self, "The crown sheds its tines one after another, round the floor.", Color(1.0, 0.6, 0.35))
	var c: Vector3 = _arena_c if _arena_c != Vector3.INF else global_position
	var from := atan2(_p.global_position.z - c.z, _p.global_position.x - c.x)
	var dirn := -1.0 if randf() < 0.5 else 1.0
	for i in TOLL_LANES:
		var a := from + dirn * (0.4 + (TAU - 0.4) * float(i) / float(TOLL_LANES - 1))
		var yaw := atan2(-cos(a), -sin(a))                        # the lane runs from the centre out along `a`
		var delay := TOLL_FIRST + TOLL_STEP * float(i)
		BossKit.zone(get_parent(), c, delay, 26.0, {"by": self, "rect": Vector2(1.2, _arena_r * 0.5), "yaw": yaw, "spikes": "", "color": Color(1.9, 1.0, 0.45), "h": 3.0})


## Verdict: three rings out from it, one after another; the gaps between are safe.
func _verdict() -> void:
	BossKit.plant(self, 3.2)
	velocity = Vector3.ZERO
	_glint = 1.0
	if not _rite(&"verdict"):                # three blasts from the open horn, a jolt at each ring
		_howl(1.4)
	BossKit.cast(self, "Verdict", 3.2)       # the bar runs to the last ring (it ended at 1.5 s, 1.7 s before it)
	BossKit.emote(self, "Three voices go out from the horn, one after another.", Color(1.0, 0.45, 0.3))
	var c := global_position
	for rg: Array in [[1.4, 4.2, 8.6], [2.3, 14.4, 19.2], [3.2, 24.8, 29.6]]:
		BossKit.zone(get_parent(), c, float(rg[0]), 26.0, {"by": self, "radius": float(rg[2]), "holes": [[c, float(rg[1])]], "color": Color(2.4, 0.9, 0.35), "h": 3.0})
	_sig += 1


func voice_family() -> String:
	return "hierarch"


func _hit_sound() -> String:
	return "stone"


## His last note. The boy who held it nine winters (docs/STORY.md) is let go with it.
func _die() -> void:
	BossKit.emote(self, "The note stops. In the throat of the skull a child's stool, and nothing on it. The quiet is enormous.", Color(0.9, 0.85, 0.7))
	super._die()
