class_name Thornwarden
extends Leaper
## Boss of the Thorn Henge: a leaper of bark and thorn, antlered with briar, at raid scale (r34: 2.6x,
## in a 62 m room -- core/world/henge_raid.gd). docs/r34/raids_overworld.md has the whole fight.
##
## (30 Nov: audit EN-8) a first great one teaches one verb before it adds the rest: phase I is the pounce, its claws and
## the Lash that keeps you off its flank; the volley, the snare, the storm and the mending come after the henge's heart.
## Phase I    "The Keeper" (100-70 %)
##   Bramble Pounce    long pounces; the landing disc fills for exactly the flight. The signature.
##   its claws         its own melee: a quick raking double swipe (not the shared boss blow).
##   Bramble Lash      in its blind half for a second: a ring of thorns round its body (positional).
## Intermission "Heart of the Henge" (at 70 %)
##   It roots into the altar (immune). Three heart-knots grow out of the outer ring and the bramble
##   maze erupts in three stages while you burn them; Root Eruption opens under you every few seconds;
##   Briarlings crawl out of the knots. All knots burned: it tears itself up, reeling. Not in time
##   (KNOT_TIME): "The Henge Closes" -- each knot left heals it and hurts you.
## Phase II   "The Overgrowth" (70-35 %), in the maze; its moves come in one at a time, a few seconds apart
##   Thornlash Volley  (interruptible: the heart-knot at its breast, or a heavy blow) five lanes. The signature.
##   Briar Snare       a ring round you, open toward it, then it pounces into the ring's middle.
##   Sap Mending       (interruptible) it drinks from the henge; unbroken, it heals MEND.
##   Thornstorm        (3.2 s, cannot be broken) it flings the henge's thorns out over the whole floor:
##                     only what stands behind a great stone (or a grown wall) is spared. Line of sight.
##   Call of the Stones  two Briarlings (audit EN-8: its Thornspeaker, the shared "kill the chanter, it
##                     halves your blows" ward, is gone). The lash and the pounce go on.
## Phase III  "The Last Bloom" (35-0 %), the burn
##   the maze withers; the closing briars shrink the floor every 14 s; Bloom of Thorns: three rings of
##   thorn burst outward from it one after another (stand between them); everything comes faster.

const SLAM_R := 4.6            ## the pounce's landing (30 Nov: 3.2 under an 11 m body read as a coin; the Lash went to 8 for this)
const SLAM_R2 := 6.0
const LANES_EVERY := 7.0
const SCALE := 3.8              ## 2.6 -> 3.8 (about 6.4 m, 9 m across): the smallest thing in his own arena no more
## Its body as it stands, metres from the middle: the shoulders' and the haunches' own capsules (it was solid in one post a man
## wide at its middle, and walked its chest and rump through the henge's stones), and how far its back runs ahead and behind.
const SHOULDERS := 1.7
const HAUNCHES := 2.1
const FLANK_R := 1.1
const SPINE := Vector2(2.6, 2.6)
const CLAWS := 2.0              ## the claws rake from here, ahead of the middle (its chest), not from under its belly
const CLAW_REACH := 5.0         ## and to here (0.45 more as the blow lands): its muzzle is at 5.6
const ROOT_AT := 5.6            ## rooted: metres from the altar's middle, its rump against it, facing out along a mouth of the hedge
const ROOT_TURN := 85.0         ## and the bearing it stands on: half a metre to the door's side of that mouth, clear of the horseshoe's end stone

var phase := 1
var rooted := false             ## the intermission: rooted in the altar, immune
var _sig := 0                   ## signature moves shown this phase (pounces in I, volleys in II, blooms in III)
var _land_at := Vector3.INF
var _slam_locked := false
var _lanes_t := 4.0
var _behind_t := 0.0
var _lash_cd := 3.0
var _snare_t := 9.0
var _knot_t := 0.0              ## seconds the heart-knot stays open (the lanes' windup)
const LASH_R := 8.0               ## round its whole body (about 11 m nose to tail at SCALE): at 4.6 it only fired on a wanderer under its belly
const SNARE_R := 4.4
const SNARE_EVERY := 13.0
const MEND_EVERY := 26.0
const MEND_TIME := 3.0
const MEND := 0.06              ## of max health, if the mending is not broken
const WAVE_EVERY := 32.0
const STORM_EVERY := 34.0
const STORM_TIME := 3.2
const STORM_WOUNDS := 48.0
const STORM_R := 34.0           ## the storm reaches this far from the Warden (drawn round it: the red is the reach)
const KNOT_TIME := 55.0         ## seconds to burn the knots before the henge closes
const ERUPT_EVERY := 5.5
const BLOOM_EVERY := 15.0
const HP := 600
const ClipRig := preload("res://core/enemy/clip_rig.gd")
const QuestBook := preload("res://core/story/quest_book.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
var _attuned := false
var _mend_t := 8.0
var _wave_t := 12.0
var _storm_t := 22.0
var _root_t := 0.0              ## seconds into the intermission
var _erupt_t := 3.0
var _brood_t := 10.0
var _bloom_t := 6.0
var _stage := 0
var _snare_at := Vector3.INF   ## the snare's ring: its pounce comes down in the middle of it
var _storm_at := Vector3.ZERO  ## where the storm was gathered: its red is drawn from here, and it lands from here
var _front: CollisionShape3D
var _rear: CollisionShape3D
var _laid := INF               ## the yaw the two were last set to
var _room: Node = null
var _arena_c := Vector3.INF


func _init() -> void:
	super._init()
	body_kind = &"thornwarden"
	max_hp = HP                 # r34 raids: 600 (r30: 110) for a 4-6 minute fight with an intermission
	hp = float(HP)
	walk_speed = 5.0
	strike_gloom = 38.0
	leap_max = 30.0                  # (18 Nov: the room grew 1.6x; 20 before)
	leap_apex = 3.0
	leap_cooldown = 1.8
	leap_prep = 0.7
	weak_socket = "front"
	weak_offset = Vector3(0.0, 0.05, -0.2)
	weak_r = 0.12
	weak_open = false


func phase_marks() -> Array[float]:
	return [0.7, 0.35]


func on_engaged(arena: Node) -> void:
	BossKit.intro(self, BossKit.THORN, 2.4)
	_room = arena.get("room") as Node if arena != null else null
	if arena is Node3D:
		_arena_c = (arena as Node3D).global_position
	# r34 merge: attunement (Ruan's ward-stones). (30 Nov: its Thornspeakers are gone with the shared ward) the stones hold
	# the henge open: the heart's knots beat 15 s longer before it closes
	_attuned = QuestBook.attuned("thornwarden")
	# r35: world cues, not text: one short line a mechanic, no instructions (the arena shows what to do)
	if _attuned:
		BossKit.emote(self, "The ward-stones hold. The henge is slow to close.")


func _absorb(dmg: float, from: Node) -> float:
	if rooted:
		BossKit.warded_hit(self, "burn the heart-knots", Color(0.9, 1.0, 0.5), from)
		return 0.0
	return BossKit.absorb(self, dmg, from, BossKit.phase_floor(self, phase, phase_marks(), _sig))


func _build() -> void:
	name = "Thornwarden"
	# (18 Nov, Luke: "all models in the game should be blender") modelled and animated in Blender
	# (tools/blender/vb_thornwarden.py): a stag-wolf of bark scales over muscled shoulders and haunches, thorn hackles
	# and a spine of thorns, moss, legs of corded root with root claws, a crown of briar antlers with berries, a bramble
	# tail, and the heart-knot of woven roots glowing at its breast (the weak point); its own moves keyed in Blender. The
	# code-built body (thorn_body.gd on beast_rig.gd) is gone (30 Nov: audit EN-17, unreachable while the models are in).
	var model: String = BossKit.AUTHORED.get(&"thornwarden", "")
	if model != "" and ResourceLoader.exists(model) and not BossKit.is_aaa(&"thornwarden"):
		ClipRig.fit(self, model, &"thornwarden", {"body": "spine", "front": "chest", "muzzle": "jaw", "tail": "tail_3"},
				{"walk_stride": 1.2, "run_stride": 2.2, "run_at": 0.95, "villager_look": true})
		_rig.scale = Vector3.ONE * 1.1              # 2.6 m nose to tail in body units: about 11 m at SCALE
		weak_offset = Vector3(0.0, -0.22, -0.36)     # the heart-knot under the neck, before the chest joint
	elif model != "" and ResourceLoader.exists(model):
		# (25 Nov, AAA: tools/blender/aaa_bosses/thornwarden.py) a quadruped plan (tools/blender/aaa/quad_rig.py), a bark
		# hide baked from the sculpt, the tail of braided roots on springs; the clips keep the old names and contact times
		ClipRig.fit(self, model, &"thornwarden", {"pelvis": "Hips", "body": "Spine", "front": "Chest", "chest": "Chest",
				"head": "Head", "muzzle": "Jaw", "tail": "Cloth_tail_0_3"},
				BossKit.aaa_opts(&"thornwarden", {"walk_stride": 0.85, "run_stride": 1.5, "run_at": 0.95}))
		_rig.scale = Vector3.ONE * 1.1              # 2.75 m nose to tail in body units: about 11 m at SCALE
		weak_offset = Vector3(0.0, -0.22, -0.44)     # the heart-knot at the brisket, as measured from the export (0.001, -0.219, -0.438)
	else:
		push_error("Thornwarden: no model at %s (the AAA set and the Blender glb are both missing): a bare rig stands in" % model)
		attach_rig()
	var col := get_node_or_null("Collision") as CollisionShape3D
	if col and col.shape is CapsuleShape3D:
		var cap := col.shape as CapsuleShape3D
		cap.height = 1.1
		cap.radius = 0.42
		col.position.y = 0.6
	BossKit.embiggen(self, SCALE)
	_front = _post("Front")
	_rear = _post("Rear")
	set_meta(&"spine", SPINE)                 # (BossKit.keep_out)
	set_meta(&"foot_r", FLANK_R + 0.4)       # its legs and belly: the box round it is as wide as its antlers, which are over your head
	strike_range = CLAW_REACH
	# (30 Nov: audit EN-8) its own melee, not the one embiggen gives all five: a beast's quick raking double swipe, wide and
	# lunging, a short breath after
	windup_time = 0.55; strike_arc = 85.0; lunge = 7.5; recover_time = 0.7; combo_max = 1; combo_chance = 0.5; combo_windup = 0.35; attack_gap = 1.0


## The knot timer: Ruan's ward-stones (the attunement) hold the henge open 15 s longer.
func _knot_time() -> float:
	return KNOT_TIME + (15.0 if _attuned else 0.0)


func _post(n: String) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.name = n
	var cap := CapsuleShape3D.new()
	cap.radius = FLANK_R
	cap.height = 3.6
	cs.shape = cap
	cs.position.y = 0.9 + cap.height * 0.5        # over the altar's boulder and the stones in the grass
	add_child(cs)
	return cs


## The shoulders and haunches turn with it. In the air they are off: a pounce comes down where its red is.
func _lay_body() -> void:
	if _face == null or _front == null:
		return
	var up := _state == AIRBORNE
	if _front.disabled != up:
		_front.disabled = up
		_rear.disabled = up
	var yaw := _face.global_rotation.y
	if up or absf(angle_difference(yaw, _laid)) < 0.02:
		return
	_laid = yaw
	var fwd := _ahead()
	var y := _front.position.y
	_front.position = Vector3(fwd.x * SHOULDERS, y, fwd.z * SHOULDERS)
	_rear.position = Vector3(-fwd.x * HAUNCHES, y, -fwd.z * HAUNCHES)


## The way it faces, flat.
func _ahead() -> Vector3:
	return Vector3(-_face.global_basis.z.x, 0.0, -_face.global_basis.z.z).normalized()


## One of its own moves when the model has it (a clip of that name, timed to the cast), else false; `then` a clip held
## after it (rooted in the altar). It stands for all of it.
func _rite(clip: StringName, then := &"") -> bool:
	if not (_rig is ClipRig and (_rig as ClipRig).boss_move(clip, 0.0, then)):
		return false
	BossKit.plant(self, (_rig as ClipRig)._lock_t)
	return true


## The fight was held mid-move (BossKit.hold): no pounce, no open knot.
func on_held() -> void:
	_knot_t = 0.0
	_snare_at = Vector3.INF
	_slam_locked = false


func _pounce(player: Player) -> void:
	super._pounce(player)
	_slam_locked = false
	if phase == 1:
		_sig += 1


## The slam's circle is read at the crouch and the jump comes down on it (the red is the truth).
func _leap_target(player: Player) -> Vector3:
	return _land_at if _slam_locked else BossKit.on_floor(self, super._leap_target(player))


func _physics_process(delta: float) -> void:
	_lay_body()
	super._physics_process(delta)
	if _state == DEAD:
		return
	if _state == WINDUP and is_instance_valid(_danger):
		_danger.position = _ahead() * CLAWS + Vector3.UP * 0.08
	if rooted:
		_tick_rooted(delta)
		return
	if phase == 1 and hp <= float(max_hp) * 0.7:
		phase = 2
		_sig = 0
		if _room != null and _room.has_method("spawn_knots"):
			_begin_rooting()
			return
		BossKit.transition(self, "Keeper, keep. The thorns wake, and the stones bleed.", BossKit.THORN)
		_phase_two_in(2.0)
	elif phase == 2 and hp <= float(max_hp) * 0.35:
		phase = 3
		_sig = 0
		_begin_bloom()
	_knot_t = maxf(0.0, _knot_t - delta)
	weak_open = _knot_t > 0.0
	if _ward_t > 0.0 or _p == null:
		return                                  # shelled (intro, between phases): nothing new starts
	_lash_cd = maxf(0.0, _lash_cd - delta)
	_tick_lash(delta)
	if _state == AIRBORNE or _state == LEAP_PREP:
		return
	_lanes_t -= delta
	_snare_t -= delta
	_storm_t -= delta
	if phase >= 2:
		_mend_t -= delta
		_wave_t -= delta
	if phase >= 3:
		_bloom_t -= delta
	if casting() and cast_name in ["Sap Mending", "Thornstorm"]:
		_state_t = minf(_state_t, 0.0)           # rooted while it drinks or gathers the storm
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if casting():
		return
	if phase == 2 and _mend_t <= 0.0 and hp < float(max_hp) * 0.6 and is_on_floor():
		_mend_t = MEND_EVERY
		_lanes_t = maxf(_lanes_t, MEND_TIME + 1.0)
		_snare_t = maxf(_snare_t, MEND_TIME + 2.0)
		_sap_mending()
	elif phase == 2 and _wave_t <= 0.0:
		_wave_t = WAVE_EVERY
		BossKit.cast(self, "Call of the Stones", 1.6, false, _call_stones)
		BossKit.emote(self, "The stones bleed briars.", Color(1.0, 0.6, 0.35))
		if _rig and _rig.has_method("howl"):
			BossKit.plant(self, 1.6)
			_rig.call("howl", 1.4)
	elif phase == 2 and _storm_t <= 0.0 and is_on_floor():
		_storm_t = STORM_EVERY - (4.0 if phase == 2 else 0.0)
		_lanes_t = maxf(_lanes_t, STORM_TIME + 1.5)
		_snare_t = maxf(_snare_t, STORM_TIME + 2.5)
		_thornstorm()
	elif phase >= 3 and _bloom_t <= 0.0 and is_on_floor():
		_bloom_t = BLOOM_EVERY
		_lanes_t = maxf(_lanes_t, 3.0)
		_bloom()
	elif phase >= 2 and _lanes_t <= 0.0:
		_lanes_t = LANES_EVERY - (1.5 if phase >= 3 else 0.0)
		_thorn_lanes()
		if phase == 2:
			_sig += 1
	elif phase >= 2 and _snare_t <= 0.0 and _dist < 15.0 and is_on_floor() and _lanes_t > 2.5:
		_snare_t = SNARE_EVERY - (3.0 if phase >= 3 else 0.0)
		_snare()


## Bramble lash: in its blind half (behind it, or under it) for a second, close: the whole ring.
func _tick_lash(delta: float) -> void:
	if _face == null or _state == AIRBORNE or _state == LEAP_PREP or _dist > LASH_R - 0.4:
		_behind_t = maxf(0.0, _behind_t - delta * 2.0)
		return
	var fwd := -_face.global_basis.z
	fwd.y = 0.0
	if _dist < float(get_meta(&"foot_r", 2.0)) + 0.3 or fwd.normalized().dot(_to / maxf(_dist, 0.001)) < -0.1:     # (under it: its body's own reach, BossKit.keep_out; 1.6 never came true)
		_behind_t += delta
	else:
		_behind_t = maxf(0.0, _behind_t - delta)
	if _behind_t >= 1.0 and _lash_cd <= 0.0:
		_behind_t = 0.0
		_lash_cd = 5.0
		BossKit.tell(self, 1.0)
		_glint = 1.0
		say("windup", global_position + Vector3.UP, 1.0, _voice_pitch())
		BossKit.cast(self, "Bramble Lash", 1.0)
		BossKit.zone(get_parent(), global_position, 1.0, 24.0, {"by": self, "radius": LASH_R, "spikes": "thorn"})


## The snare: a ring of thorn round you, its gap toward the Warden; then it pounces into the ring's middle (30 Nov: the
## pounce re-aimed at where you walked to, so stepping out through the gap did not escape it).
func _snare() -> void:
	var c := BossKit.at_feet(_p)
	_snare_at = c
	var toward := global_position - c
	toward.y = 0.0
	var gap_a := atan2(toward.z, toward.x)
	if not _rite(&"snare") and _rig and _rig.has_method("howl"):     # the crown raking the ground side to side
		_rig.call("howl", 1.0)
	BossKit.cast(self, "Briar Snare", 1.3)
	say("alert", global_position + Vector3.UP * 2.0, 2.0, 0.6)
	var n := 16
	for i in n:
		var a := gap_a + TAU * float(i) / float(n)
		if absf(wrapf(a - gap_a, -PI, PI)) < 0.5:
			continue                            # the way out: toward it
		var at := c + Vector3(cos(a), 0.0, sin(a)) * SNARE_R
		BossKit.zone(get_parent(), at, 1.3, 22.0, {"by": self, "radius": 1.05, "spikes": "thorn"})
	Vfx.arc(global_position + Vector3.UP * hp_bar_y * 0.5, c + Vector3.UP * 0.4, BossKit.THORN, 0.35, 0.4)
	var eid := get_instance_id()
	var serial := move_serial
	get_tree().create_timer(0.8, false, true).timeout.connect(func() -> void:
		var me := instance_from_id(eid) as Thornwarden
		if me != null and me.is_alive() and me.move_serial == serial and me._ward_t <= 0.0 and not me.rooted and me.is_on_floor() and (me._state == CHASE or me._state == RECOVER or me._state == IDLE):
			me._leap_cd = 0.0
			me._set_state(LEAP_PREP)
		elif me != null:
			me._snare_at = Vector3.INF)              # no pounce came of it: the next one is aimed at you again


## Thornstorm: the whole floor is in the storm; only what a stone or a wall shields is spared.
func _thornstorm() -> void:
	_set_state(RECOVER)
	_state_t = -STORM_TIME
	velocity = Vector3.ZERO
	_glint = 1.0
	if not _rite(&"thornstorm") and _rig and _rig.has_method("howl"):     # reared on its hind legs, crashing down as it lands
		_rig.call("howl", STORM_TIME)
	BossKit.cast(self, "Thornstorm", STORM_TIME, false, _storm_lands)
	BossKit.emote(self, "Every thorn in the henge rises.", Color(1.0, 0.55, 0.3))
	# the lee of every standing stone lights up for the storm's whole gathering
	if _room != null and "stones" in _room:
		var shields: Array = []
		for st: Variant in _room.get("stones"):
			if st is Node3D and is_instance_valid(st):
				shields.append((st as Node3D).global_position)
		BossKit.lee_marks(global_position, shields, STORM_TIME, Color(1.0, 1.7, 0.8))
	# the red is round the Warden, as far as the storm reaches, and ends at whatever stands in its way: the lee of every stone,
	# hedge and grown wall is left out of it, as the landing's own ray leaves it out (four small pools were: behind the hedge
	# the wanderer stood in red and took nothing)
	_storm_at = global_position
	var cone := SpellFx.danger(global_position, STORM_TIME, {"radius": STORM_R, "color": BossKit.THORN})
	if cone:
		track_move(cone)
		var mat := cone.material_override.duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"shadowed", true)
		mat.set_shader_parameter(&"reach", _storm_reach())
		cone.material_override = mat
	Vfx.ring(global_position + Vector3.UP * 0.2, 6.0, BossKit.THORN, STORM_TIME, 0.12, Vector3.UP, 1.3)
	Sfx.play_stream(Synth.get_stream("chant"), global_position + Vector3.UP * 2.0, 2.0, 0.4)


## How far the storm carries at each bearing (a share of STORM_R), for its red (danger_zone.gdshader's `reach`): to the first
## thing that stands. Rays on the bearings' edges, and a sector is in the clear only when both of its edges are blocked, so no ground
## drawn as safe is hit.
func _storm_reach() -> ImageTexture:
	const N := 240
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 2.6
	var edge := PackedFloat32Array()
	for i in N:
		var a := (float(i) / float(N) - 0.5) * TAU
		var to := global_position + Vector3(sin(a), 0.0, -cos(a)) * STORM_R + Vector3.UP
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))
		edge.append(1.0 if hit.is_empty() else Vector2((hit.position as Vector3).x - from.x, (hit.position as Vector3).z - from.z).length() / STORM_R)
	var img := Image.create(N, 1, false, Image.FORMAT_RF)
	for i in N:
		img.set_pixel(i, 0, Color(maxf(edge[i], edge[(i + 1) % N]), 0.0, 0.0))
	return ImageTexture.create_from_image(img)


func _storm_lands() -> void:
	if not is_alive() or rooted:
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	var from := global_position + Vector3.UP * hp_bar_y * 0.5
	for k in 12:
		var a := TAU * float(k) / 12.0
		Vfx.burst(from, Color(0.22, 0.12, 0.08), {"count": 26, "life": 1.0, "speed": Vector2(14.0, 26.0), "size": 0.09, "gravity": -2.0, "dir": Vector3(cos(a), 0.15, sin(a)), "spread": 12.0, "additive": false, "trail": 0.12})
	Sfx.play_stream(Synth.get_stream("spike"), from, 3.0, 0.5)
	if p == null:
		return
	var safe := false
	if _room != null and _room.has_method("shelter"):
		safe = bool(_room.call("shelter", _storm_at + Vector3.UP * 1.0, p.global_position))
	var d := p.global_position - _storm_at
	if Vector2(d.x, d.z).length() > STORM_R:
		safe = true
	if safe:
		HitText.pop(p.global_position + Vector3.UP * 2.2, "sheltered", Color(0.75, 0.9, 1.0))
	elif p.is_evading():
		p.on_evaded(self)
	else:
		p.take_wound(STORM_WOUNDS * dmg_mult, global_position)


## The heart-knot found while it rears to drive the lanes (or drinks for the mending): the cast breaks.
func _on_weak_hit(_dmg: float) -> void:
	if _knot_t <= 0.0:
		return
	_knot_t = 0.0
	weak_open = false
	if not interrupt(null):
		_torn("the knot tears")


## Thornlash Volley or Sap Mending broken (the knot, or a heavy blow).
func _on_cast_interrupted(n: String) -> void:
	if n == "Thornlash Volley":
		_torn("the knot tears")
	elif n == "Sap Mending":
		_torn("the mending tears")


func _torn(line: String) -> void:
	_knot_t = 0.0
	weak_open = false
	cancel_moves()
	_stagger_cd = 0.0
	stagger()
	_broken_t = BOSS_BROKEN
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), line, WEAK_COL, true)
	Vfx.burst(global_position + Vector3.UP * hp_bar_y * 0.5, BossKit.THORN, {"count": 40, "life": 0.6, "speed": Vector2(2.0, 6.0), "size": 0.06, "gravity": -6.0})


## Sap Mending: rooted, it drinks from the henge; the knot burns open. Unbroken, it heals MEND.
func _sap_mending() -> void:
	_set_state(RECOVER)
	_state_t = -MEND_TIME
	_knot_t = MEND_TIME
	_glint = 1.0
	if not _rite(&"mend") and _rig and _rig.has_method("howl"):     # lying down, curled round, drinking from the henge
		_rig.call("howl", MEND_TIME)
	BossKit.cast(self, "Sap Mending", MEND_TIME, true, _mended)
	BossKit.emote(self, "The Thornwarden drinks from the henge.", Color(0.85, 1.0, 0.45))
	SpellFx.shell(global_position + Vector3.UP * hp_bar_y * 0.5, hp_bar_y * 0.35, hp_bar_y * 0.6, Color(0.9, 1.4, 0.3), MEND_TIME)
	Vfx.ring(global_position + Vector3.UP * 0.1, 3.0, Color(1.2, 1.8, 0.4), MEND_TIME, 0.08, Vector3.UP, 1.0)
	Sfx.play_stream(Synth.get_stream("chant"), global_position + Vector3.UP * 2.0, 0.0, 0.5)


func _mended() -> void:
	_knot_t = 0.0
	var gain := float(max_hp) * MEND
	hp = minf(float(max_hp), hp + gain)
	_refresh_hp(false)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), "+%d mended" % roundi(gain), Color(1.0, 1.6, 0.5), true)
	Vfx.burst(global_position + Vector3.UP * hp_bar_y * 0.5, Color(1.2, 1.8, 0.4), {"count": 40, "life": 0.8, "speed": Vector2(1.0, 4.0), "size": 0.06, "gravity": -2.0})


## Call of the Stones: two Briarlings out of the stones (five of its adds at most). (30 Nov: audit EN-8) its Thornspeaker,
## the chanter that halved your blows while it sang, is gone: the shared ward four of the five great ones carried.
func _call_stones() -> void:
	var adds := BossKit.add_wave(self, Crawler, global_position, 2, 5, "Briarling", 4.5)
	if not adds.is_empty():
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), "the stones bleed", BossKit.THORN)


## The claws land where they are drawn: a cone from its chest out past its paws. (From the middle of an 11 m body the cone lay
## under its own throat, and it pushed its head through you before it swiped.)
func _resolve_strike() -> void:
	if _on_threat or _p == null or not is_instance_valid(_p):
		super._resolve_strike()
		return
	_struck = true
	_swipe_fx()
	var to := _p.global_position - (global_position + _ahead() * CLAWS)
	var dy := to.y
	to.y = 0.0
	if to.length() > strike_range + 0.45 - CLAWS or absf(dy) >= STRIKE_DY or not _strike_clear(_p) \
			or _ahead().dot(to.normalized()) < cos(deg_to_rad(strike_arc)):
		return
	if _p.is_evading(global_position):
		_p.on_evaded(self)
	else:
		_p.take_wound(strike_gloom * dmg_mult, global_position)
		Vfx.burst(_p.global_position + Vector3.UP * 1.1, Color(0.9, 0.12, 0.1), {"count": 12, "life": 0.3, "speed": Vector2(2.0, 4.0), "size": 0.04, "gravity": -4.0, "trail": 0.06})


func _on_state(next: int) -> void:
	super._on_state(next)
	if next == WINDUP and _face != null:
		if is_instance_valid(_danger):
			_danger.queue_free()                           # the claws' own cone replaces the one round its middle
		_danger = SpellFx.danger(_ahead() * CLAWS, _cur_windup + STRIKE_AT, {"radius": strike_range + 0.45 - CLAWS,
			"half_angle": deg_to_rad(strike_arc), "parent": self, "yaw": _face.rotation.y})
	if next == LEAP_PREP:
		begin_cast("Bramble Pounce", leap_prep, false)     # bound to the crouch
		if is_instance_valid(_danger):
			_danger.queue_free()                           # the slam's own circle replaces the small disc
		if _p != null:
			_slam_locked = false
			_land_at = _snare_at if _snare_at != Vector3.INF else _leap_target(_p)
			_snare_at = Vector3.INF
			_slam_locked = true
			var t := flight_time(leap_apex, _land_at.y - global_position.y)
			BossKit.zone(get_parent(), _land_at, leap_prep + maxf(t, 0.3), 30.0 if phase >= 2 else 22.0,
				{"by": self, "radius": SLAM_R2 if phase >= 2 else SLAM_R, "spikes": "thorn" if phase >= 2 else ""})


## Thornlash Volley (phase II on): five lanes of thorns from its feet, fanned 22 degrees apart, aimed through you.
func _thorn_lanes() -> void:
	var to := _p.global_position - global_position
	to.y = 0.0
	if to.length() < 0.5:
		return
	var yaw := atan2(-to.x, -to.z)
	_face_dir = to.normalized()
	BossKit.tell(self, 1.1)
	_knot_t = 1.05                              # the knot opens for the lanes' windup
	BossKit.cast(self, "Thornlash Volley", 1.1, true)
	var n := 5
	for k in n:
		var a := yaw + deg_to_rad(22.0) * (float(k) - float(n - 1) * 0.5)
		BossKit.zone(get_parent(), global_position, 1.1, 26.0, {"by": self, "rect": Vector2(1.0, 8.5), "yaw": a, "spikes": "thorn"})


# --- the intermission: Heart of the Henge ---------------------------------------------------------

func _begin_rooting() -> void:
	rooted = true
	_root_t = 0.0
	_stage = 0
	_erupt_t = 4.0
	_brood_t = 12.0
	_finish_cast(true, false)
	cancel_moves()
	_combo_left = 0
	_knot_t = 0.0
	weak_open = false
	set_meta(&"phase_label", "HEART OF THE HENGE")
	set_meta(&"ward_hint", "burn the heart-knots")
	SpellFx.rift_in(global_position)
	# along the nearer of the hedge's two side mouths, facing out: eleven metres of it fit there, its rump against the altar (3 m
	# from the middle, any way round, it stood through the altar or the inner stones)
	var a: Vector3 = _room.call("at_polar", ROOT_TURN, ROOT_AT)
	var b: Vector3 = _room.call("at_polar", -ROOT_TURN, ROOT_AT)
	var to := a if global_position.distance_squared_to(a) < global_position.distance_squared_to(b) else b
	_face_dir = (a - b).normalized() if to == a else (b - a).normalized()
	if _face != null:
		_face.rotation.y = atan2(-_face_dir.x, -_face_dir.z)
	to.y = global_position.y
	global_position = to
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	SpellFx.rift_in(to)
	_set_state(RECOVER)
	_state_t = -1.0
	if not _rite(&"rooting", &"rooted_hold") and _rig and _rig.has_method("howl"):     # its legs sink into the altar, and stay
		_rig.call("howl", 2.0)
	BossKit.roar(self, "", BossKit.THORN)
	BossKit.emote(self, "It roots into the henge's heart.", Color(0.9, 1.0, 0.45))
	_room.call("set_mood", "rooted")
	_room.call("spawn_knots", self)
	_room.call("grow_stage", 1, self)
	_stage = 1


func _tick_rooted(delta: float) -> void:
	_state_t = -1.0
	velocity.x = 0.0
	velocity.z = 0.0
	_root_t += delta
	if _room == null or not is_instance_valid(_room):
		_end_rooting(0)
		return
	if _stage == 1 and _root_t >= 12.0:
		_stage = 2
		_room.call("grow_stage", 2, self)
		BossKit.emote(self, "The brambles grow.", Color(1.0, 0.6, 0.35))
	elif _stage == 2 and _root_t >= 24.0:
		_stage = 3
		_room.call("grow_stage", 3, self)
		BossKit.emote(self, "The brambles close about the knots.", Color(1.0, 0.6, 0.35))
	var left := int(_room.call("knots_left"))
	if left == 0:
		_end_rooting(0)
		return
	if _root_t >= _knot_time():
		_end_rooting(left)
		return
	if _root_t >= _knot_time() - 10.0 and _root_t - delta < _knot_time() - 10.0:
		BossKit.emote(self, "The henge is closing. %d heart-knot%s still beat%s." % [left, "" if left == 1 else "s", "s" if left == 1 else ""], Color(1.0, 0.45, 0.3))
		_finish_cast(true, false)              # its last ten seconds are the bar: the close is a timer, not a blow from nowhere
		BossKit.cast(self, "The Henge Closes", _knot_time() - _root_t)
	_erupt_t -= delta
	if _erupt_t <= 0.0 and _p != null:
		_erupt_t = TickPhase.next(_erupt_t, ERUPT_EVERY)
		BossKit.cast(self, "Root Eruption", 1.4)
		BossKit.zone(get_parent(), BossKit.at_feet(_p), 1.4, 20.0, {"by": self, "radius": 3.0, "spikes": "thorn"})
	_brood_t -= delta
	if _brood_t <= 0.0:
		_brood_t = TickPhase.next(_brood_t, 14.0)
		for kn: Node in _room.get("knots"):
			if is_instance_valid(kn) and bool(kn.call("is_alive")):
				BossKit.add_wave(self, Crawler, (kn as Node3D).global_position, 1, 4, "Briarling", 2.0)


## Out of the altar: all knots burned (`left` 0), or the henge closed on the ones still beating.
func _end_rooting(left: int) -> void:
	rooted = false
	if _rig is ClipRig:
		(_rig as ClipRig).stagger()             # it tears itself up out of the altar, reeling
	set_meta(&"phase_label", "")
	remove_meta(&"ward_hint")
	_finish_cast(true, false)
	if left > 0:
		var gain := float(max_hp) * 0.05 * float(left)
		hp = minf(float(max_hp), hp + gain)
		_refresh_hp(false)
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.0), "+%d the henge closes" % roundi(gain), Color(1.0, 1.6, 0.5), true)
		var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		if p and p.is_evading():
			p.on_evaded(self)
		elif p:
			p.take_wound(16.0 * float(left) * dmg_mult, global_position)     # (30 Nov: its Act I scale, as every other blow of his)
			HitText.pop(p.global_position + Vector3.UP * 2.4, "the henge closes on you", Color(1.0, 0.45, 0.3), true)
		for kn: Node in _room.get("knots") if _room != null else []:
			if is_instance_valid(kn):
				kn.queue_free()
		BossKit.emote(self, "The henge closes on the knots you left.", Color(1.0, 0.45, 0.3))
	else:
		BossKit.emote(self, "The last knot bursts. It tears free, reeling.", Color(1.0, 0.75, 0.4))
	if _room != null and is_instance_valid(_room):
		_room.call("wither_stage", 3)
		_room.call("set_mood", "fight")
	BossKit.transition(self, "Keeper, keep. The maze is yours now.", BossKit.THORN, 1.6)
	if left == 0:
		_broken_t = BOSS_BROKEN * 2.0           # a reward: it reels open for a while
	_phase_two_in(3.0)


## Phase II's moves arrive one at a time (audit EN-8): the volley first, then the snare, the mending, the storm, the stones.
## Their clocks ran all through phase I (which now uses none of them), so each is set fresh here.
func _phase_two_in(first: float) -> void:
	_lanes_t = first
	_snare_t = first + 6.0
	_mend_t = first + 11.0
	_storm_t = first + 19.0
	_wave_t = first + 27.0


# --- phase III: the Last Bloom ---------------------------------------------------------------------

func _begin_bloom() -> void:
	BossKit.transition(self, "", BossKit.RAGE, 1.6)
	BossKit.emote(self, "It bleeds into bloom. The briars close.", Color(1.0, 0.4, 0.3))
	leap_cooldown = 1.3
	walk_speed = 5.8
	if _room != null and is_instance_valid(_room):
		_room.call("wither_stage", 1)
		_room.call("wither_stage", 2)
		_room.call("wither_stage", 3)
		_room.call("set_mood", "bloom")
		_room.call("start_briars")
	_bloom_t = 5.0
	_lanes_t = 3.5
	_snare_t = 8.0


## Bloom of Thorns: three rings burst out from it one after another; stand between them.
func _bloom() -> void:
	var c := global_position
	_set_state(RECOVER)
	_state_t = -1.2
	velocity = Vector3.ZERO
	_glint = 1.0
	if not _rite(&"bloom") and _rig and _rig.has_method("howl"):     # the spine arching, a shudder, the thorns standing
		_rig.call("howl", 1.2)
	BossKit.cast(self, "Bloom of Thorns", 1.4)
	BossKit.emote(self, "The bark splits. Something in it blooms, red, all at once.", Color(1.0, 0.5, 0.35))
	var rings := [[1.4, 4.0, 8.0], [2.2, 13.6, 17.6], [3.0, 23.2, 27.2]]     # (18 Nov: x1.6 with the room)
	for rg: Array in rings:
		BossKit.zone(get_parent(), c, float(rg[0]), 24.0, {"by": self, "radius": float(rg[2]), "holes": [[c, float(rg[1])]], "color": BossKit.THORN, "h": 2.5})
	_sig += 1


func voice_family() -> String:
	return "thorn"


func _hit_sound() -> String:
	return "wood"


## It does not curse the one who cut the heart out. The wood does not forget: it only stops.
func _die() -> void:
	BossKit.emote(self, "It does not curse you. It asks nothing. The thorns lie down, and the wood, for a long moment, is only wood.", Color(0.95, 0.8, 0.5))
	super._die()
