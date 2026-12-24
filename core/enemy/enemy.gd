class_name Enemy
extends CharacterBody3D
## Melee crawler base. Steering is flat and cheap (straight at the target, local wall-following); only
## when the straight line is walled or it stops making progress does it ask the baked navigation mesh
## for a path (NavAssist, at think rate, at most twice a second) and follow its corners; the same
## fallback walks it home on a leash. A landed blow goes to the wanderer's Wounds
## (Player.take_wound; a guard or a roll can turn it); Gloom is the dark's clock only, never a foe's damage.

const WxState := preload("res://core/weather/wx_state.gd")
enum { IDLE, CHASE, WINDUP, STRIKE, RECOVER, DEAD, LEAP_PREP, AIRBORNE, FEINT, SPECIAL, CALL }
## FEINT    a false start: the rig rears but no red fills -- it settles, then the real tell comes.
##          The rule the player learns: no red on the ground, no hit.
## SPECIAL  a kind's own move (a charge, a slam, a burrow, a cast); the subclass drives it through
##          _special_think() and moves the body with _drive.
## CALL     the first of a pack to see you throws its head back and howls: the rest wake and come.
##
## Readability (the HUD reads this header as its contract):
##   display_name() -> String         "Chanter", "Hobb, Who Knocks Thrice", "Mother Sallow", a boss's title
##   rank() -> String                 "normal" | "elite" | "rare" | "boss"
##   level() -> int                   1.. from the night's danger tier and rank (-1 for a boss: show "??")
##   hp (float) / max_hp (int)        health
##   cast_info() -> Dictionary        {} when not casting, else {"name", "progress" 0..1, "time", "left",
##                                    "interruptible"}; also the plain fields cast_name / cast_time /
##                                    cast_elapsed / cast_interruptible and casting() / cast_progress()
##   debuffs() -> Array[Dictionary]   [{"id", "name", "left" (s, -1 = open-ended), "stacks", "harmful"}]:
##                                    Umbral Marks, broken, burning / chilled / frozen / slowed (core/skills/
##                                    afflict.gd), shrouded and warded (buffs), plus anything another system
##                                    puts in meta "statuses" (an Array of the same dicts)
##   ui_info() -> Dictionary          all of the above in one call
##   is_evading() -> bool             leashed: walking home (it can be struck, which turns it back; no heal)
## Events.enemy_cast_started(enemy, name, time, interruptible) and Events.enemy_cast_ended(enemy, name,
## interrupted) fire as casts begin and end, so a cast bar needs no polling to appear.
## interrupt(by) -> bool: a skill that interrupts calls this (true = a cast was broken). Any blow breaks a
## lesser foe's interruptible cast; a boss's only a heavy blow (a Lance, a charged bolt, >= INTERRUPT_DMG)
## or a burst on its open weak point. A broken caster is locked out of casting for SILENCE seconds.
##
## Threat and aggro: the wanderer is the only foe they have. They wake inside chase_range (not while
## you shelter in fire-light), a blow from anywhere provokes them, and a pull is the whole PACK: everything
## camped within PACK_LINK of the same home comes together (the first to see you may also howl the
## ALARM_R neighbourhood awake). They leash like WoW mobs: drag one past its leash (hunt_leash, or
## HARD_LEASH x it for kinds with their own rules) or outrun its chase and it EVADES -- it walks home
## and drops its Marks and tells; its packmates reset with it. It keeps its damage (no heal at
## home) and a blow on the way turns it back into the fight. A Tollman's bell (EnemyPack.toll) and a tide's hunters are exempt while they hunt.

const StepUp := preload("res://core/enemy/step_up.gd")
const EnemySlam := preload("res://core/enemy/enemy_slam.gd")
const EnemyWay := preload("res://core/enemy/enemy_way.gd")
const EnemyFall := preload("res://core/enemy/enemy_fall.gd")
const Hints := preload("res://ui/hints.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const EnemyRest := preload("res://core/enemy/enemy_rest.gd")
const EnemyWeak := preload("res://core/enemy/enemy_weak.gd")
const EnemyPack := preload("res://core/enemy/enemy_pack.gd")
const AirPush := preload("res://core/weather/air_push.gd")
const Marks := preload("res://core/world/reactive/footprints.gd")
const HP_BAR_SHADER := "res://core/enemy/health_bar.gdshader"
const HP_BAR_SIZE := Vector2(0.86, 0.1)   ## metres; same value as `size` in the shader
const HP_BAR_TRAIL_HOLD := 0.28           ## seconds the pale "just lost" strip waits before draining
const HP_BAR_TRAIL_RATE := 1.4            ## ratio per second it drains at
const TURN_RATE := 10.0                   ## same turn smoothing the Player uses on its rig
const CAPSULE_R := 0.35
const CAPSULE_H := 1.7
const MARK_MAX := 3
const MARK_LIFE := 5.0            ## (the Nova's lesson in ui/hints.gd says "5 seconds": change both)
const BAR_RANGE := 28.0          ## the plate and its beads end here (sleep is 46), fading over BAR_FADE
const BAR_FADE := 4.0
const LEAP_R := 1.7              ## m: a pounce's disc, and its blow
const LEAP_LOCK := 0.15          ## s before the leap the disc stops following you
const STRIKE_AT := 0.2           ## the rake's damage lands as the arm comes through (the pose peaks around it)
const HIT_COL := Color(0.86, 0.8, 1.0)
const HIT_BIG := Color(1.0, 0.55, 0.3)

@export var max_hp := 3
@export var walk_speed := 3.4
var slow_mult := 1.0                    ## (14 Dec: audit 7) slows (Afflict) multiply walk_speed at move time; they rewrote it (a rage's undone)
@export var chase_range := 11.0
@export var strike_range := 1.35
@export var strike_gloom := 25.0         ## WOUNDS a landed blow deals (an old name, kept for its many readers: Gloom is never a foe's damage)
@export var think_hz := 10.0
@export var sleep_range := 46.0
@export var hunt_leash := 14.0
@export var light_averse := true
@export var gravity := 16.0
@export var hp_bar_y := 2.02
var glow_col := Color(1.2, 0.45, 2.4)    ## the colour this kind burns in: its death burst, flash light, hit sparks and stain
@export var crawler := false
@export var leaper := false
@export_group("Melee")
@export var windup_time := 0.42         ## rear-up telegraph, seconds: the dodge window
@export var strike_arc := 75.0          ## half-angle (deg) of the strike cone in front of it
@export var lunge := 4.5                ## m/s thrown forward on the strike (step back to dodge it)
@export var poise := 2.6                ## damage taken within POISE_WINDOW that staggers it
@export var recover_time := 0.55        ## open after a strike: the punish window
@export var attack_gap := 1.1           ## then this long (x0.8-1.3) back at the ring before it may wind up again
@export_group("")
@export_group("Leap")
@export var leap_min := 4.0             ## metres; closer than this it just walks in
@export var leap_max := 13.0            ## metres of horizontal pounce
@export var leap_apex := 1.9            ## metres above the higher end of the jump
@export var leap_prep := 0.45           ## crouch telegraph, seconds — the player's dodge window
@export var leap_cooldown := 2.6
@export var leap_lead := 0.6            ## 0 = jump at where you are, 1 = where you will be
@export var hop_len := 3.2              ## crawler hop length
@export_group("")
@export_group("Pack")
@export var combo_max := 0              ## extra blows a strike can chain into, each with its own tell
@export var combo_chance := 0.0         ## chance a windup opens a chain
@export var combo_windup := 0.3         ## the shorter tell of a chained blow (still a full cone)
@export var feint_chance := 0.0         ## chance a windup is a feint first
@export var can_call := true            ## first of a pack to see you howls the rest awake
@export var can_flee := true            ## badly hurt with packmates near: falls back once
@export var mass := 1.0                 ## knockback divides by this
@export var role: StringName = &""      ## "flanker" (your sides), "guard" (stands before casters), "support" (keeps behind a guard), "swarm"
@export var turn_rate := TURN_RATE      ## how fast it can turn to face you (a shield-bearer is slow: circle it)
@export_group("")
var home := Vector3.ZERO
var _leap_cd := 0.0
var _hop_cd := 0.0

var hp := 3.0
var _state := IDLE
var _think_cd := 0.0
var _state_t := 0.0
var _knock := Vector3.ZERO
var _pushed := Vector3.ZERO  ## the part of its velocity a blow gave it: its legs walk the rest
var _thrown_at := -100000    ## ms: a blow was carrying it, as a throw does (enemy_slam.gd)
var _lip_at := Vector3.ZERO  ## the last floor it stood on while it was
var _fell_from := -INF       ## the height a thrown body fell from (-INF: not falling)
var _slam_until := 0         ## ms: thrown into a wall or another foe just now (enemy_slam.gd)
var _flash := 0.0
var _wish := Vector3.ZERO
var _face_dir := Vector3.ZERO
var _visual: Node3D
var _face: Node3D               ## what turns to face travel; subclasses may point it at the rig itself
var _rig: CharacterRig          ## shared stride / cast; same class the Player drives
var _hp_bar: MeshInstance3D
var _hp_trail := 1.0
var _hp_trail_hold := 0.0
var _stuck_t := 0.0          ## s pressed against something without covering ground (EnemyWay.unstick), from _stuck_at
var _stuck_at := Vector3.ZERO
var _at_lip := false         ## stopped this tick by a drop, lava or deep water ahead (EnemyWay.lip)
var _p: Player
var _to := Vector3.ZERO
var _dist := INF
var _hitstop := 0
var _hs_peak := 0           ## the frames this hit's dip started with; _hs_p how far through it (0..1); _hs_settle: recoil easing home
var _hs_settle := false
var _hs_p := 0.0
const HS_DEPTH := 0.12      ## the rig's slowest pace inside a hard hit's dip (a sine bell, 1.0 at both ends)
var marks := 0
var _mark_t := 0.0
var _pips: Array[MeshInstance3D] = []
var _ballistic := false
var _air_t := 0.0
var _air_for := INF          ## a jump is over after this long whatever it stands on
var _leap_at := Vector3.ZERO ## where its pounce comes down: the red disc
var _pounced := false
var _squash := 0.0

var _flesh: Array[MeshInstance3D] = []
var _hit_fx := 0.0
var _glint := 0.0
var _tell_pip := false      ## the second eye-flare of a windup has fired
var _since_knock := 1.0      ## seconds since a light blow last pushed it, at most 1 (audit 4)
var _perch_t := 0.0          ## seconds the wanderer has stood above its reach, right over it (audit 6)
var _dissolve := 0.0
var _fell_at := Vector3.ZERO                ## where it died: the killing blow slides the body on from there
var _flank := 0.0            ## per-enemy approach angle so packs surround instead of queue
var _sep := Vector3.ZERO     ## separation from packmates, refreshed at think rate
var _lit_t := 0.0            ## seconds the player has been sheltering in light
var _calm_t := 0.0           ## after giving up a chase: no re-aggro until this runs out
var _poise_dmg := 0.0        ## recent damage toward a stagger, drains at 1/POISE_WINDOW
var _stagger_cd := 0.0       ## no stun-lock: one stagger per STAGGER_CD
var _atk_cd := 0.0           ## struck a moment ago: no new tell until this runs out (attack_gap)
var _struck := false         ## this STRIKE has resolved
var _danger: MeshInstance3D  ## the telegraph cone while it fills
var _orbit := 1.0            ## which way it circles while waiting for an opening
var _dying := 0.0            ## seconds into the death collapse (rig keeps animating)
var _fall_for := 1.4           ## how long the rig animates the fall (a ClipRig's death clip; set in _die)
var _lie_up := Vector3.ZERO   ## up from the ground it fell on (EnemyFall)
var _waiting := false        ## circling for an opening (no token)
var _claim := 0.0            ## how long it has stood ready for a blow, and how many near it have longer (EnemyPack.claim)
var _queued := 0
var _manner := 0             ## how its camp fights (EnemyPack.MANNERS)
var move_serial := 0         ## bumped when its telegraphed moves are cancelled (AttackKit)
var _moves: Array[MeshInstance3D] = []
var _combo_left := 0
var _cur_windup := 0.42      ## this windup's length (a chained blow is shorter)
var _feinted := false
var _vb := EnemyAudio.Voicebox.new()   ## idle-breath timer and stride (EnemyAudio)
var _flee_t := 0.0           ## falling back, hurt
var _fled := false
var _shaken_t := 0.0         ## a Nova just went off near it: backing off
var _wary_t := 0.0           ## ...and for a while it keeps a wider ring
var _rally_t := 0.0          ## answering a call: a little faster
var _detour := Vector3.ZERO  ## a way round what blocks the straight line to the player (zero: none)
var _walled := false         ## you are close, on the other side of a wall: it goes round, it does not swing at the stone
var _detour_side := 0.0      ## the side it last went round, + its left (kept, so it does not dither at a post)
var _nav: NavAssist = null          ## the chase fallback (made on first need): path corners round walls
var _nav_home: NavAssist = null     ## the same for the walk home (leash, evade)
var _detour_mem := 0.0       ## seconds the side is still remembered after the way looked clear
var _provoked_ms := -100000  ## when a hit last stirred its pack (once a second at most)
var _siege_t := 0.0          ## struck from inside a light: it besieges the light this long (refreshed by each blow)
const SIEGE_HOLD := 8.0
var _ward_t := 0.0           ## a boss between phases: blows mostly turned
var _shroud_t := 0.0         ## a chanter's working on it: half damage
var _allies := 0             ## living packmates within 10 m (think rate)
var _ward_ally: Enemy        ## nearest support (a guard stands between it and you)
var _shield_ally: Enemy      ## nearest melee packmate (a support keeps it between you)
var _guarding := false
var _last_from := Vector3.ZERO
var _last_dmg := 0.0
var _drive := Vector3.ZERO   ## SPECIAL: velocity the subclass wants this frame
var token_pool: StringName = &"melee"
var pool_max := MAX_ATTACKERS

## r31 (docs/enshrouded/enemies.md): the poise meter shows on the bar (a gold strip filling under
## the health), a stagger leaves it BROKEN for a beat (every blow lands harder), and a kind may
## carry a WEAK POINT on its body -- a glowing knot a projectile can find (a bolt that bursts on it
## deals WEAK_MULT and twice the poise). Bosses open theirs only during certain moves.
const BROKEN_MULT := 1.3
const BROKEN_MULT_BOSS := 1.2
const BOSS_BROKEN := 2.6              ## a boss whose weak point broke a move stays open this long
const WEAK_MULT := 1.6
const WEAK_COL := Color(1.7, 1.0, 0.32)      ## the knot: ember-gold, under the bloom threshold's worst
var weak_socket := ""                 ## rig socket the weak point rides on ("" = none)
var weak_offset := Vector3.ZERO       ## from that socket, in rig space
var weak_r := 0.16                    ## the knot's radius (rig space)
var weak_open := true                 ## shown and hittable (bosses toggle it during moves)
var _weak: Node3D
var _broken_t := 0.0
var _bar_poise := -1.0
var _bar_broken := -1.0
## r31 pack morale: two packmates fall near it in a few seconds and the survivors pull back together,
## one howls, and they come again as one (once a life). _hunt_t: answering a Tollman's bell (it
## tracks you far past its usual leash for a while).
var _fallen := 0.0
var _regroup_t := 0.0
var _regroup_at := Vector3.ZERO
var _regrouped := false
var _hunt_t := 0.0
var _hunt_far := 0.0          ## how far off the shooter it hunts was, and a little: it does not let go short of that
static var _alarms: Array = []   ## [Vector3, msec] of recent pack calls
const ALARM_R := 18.0
const AttackKit := preload("res://core/enemy/attack_kit.gd")

## Attack tokens: at most MAX_ATTACKERS ordinary enemies wind up on the player at once; the rest
## circle at WAIT_RING and step in when one finishes. A pack reads as a pack, not a pile.
const MAX_ATTACKERS := 2
const WAIT_RING := 2.15
const POISE_WINDOW := 2.5
const STAGGER_CD := 3.0
const STAGGER_TIME := 1.1
const STRIKE_DY := 1.8         ## (14 Dec: audit 6) a blow's height reach; a wanderer above it this long ...
const PERCH_GIVE_UP := 3.0     ## ... on a rock over it: it leashes and resets (it whiffed at his feet for ever)
const KNOCK_SHARE := 0.15     ## (14 Dec: audit 4) of its walk, the most light blows push it a second (a held bolt pinned it)
const WINDUP_TRACK := 0.65     ## (14 Dec: audit 8) a windup turns with the wanderer this share, then commits (before _tell_pip)
const HunchRig := preload("res://core/enemy/hunch_rig.gd")
const ClipRigScript := preload("res://core/enemy/clip_rig.gd")      ## (the bosses' own scripts hold the name ClipRig)
const Synth := preload("res://core/vfx/synth.gd")
static var _tokens := {}     # instance id -> true while it holds a token
## Bosses skip tokens and are not counted (their minions still queue among themselves).
var boss := false

## r33: casts (see the header). A cast "bound" to a state ends when the state does (a Chanter's sigil in
## WINDUP, a Tollman's toll in SPECIAL); a timed one (bound = false: the bosses') ends by its clock and
## then runs its `done` callable. Interrupted casts never run it.
const INTERRUPT_DMG := 2.0
const SILENCE := 4.0
const INTERRUPT_COL := Color(0.75, 0.9, 1.6)
const PACK_LINK := 9.0
const HARD_LEASH := 2.2
const EVADE_PACE := 1.0               ## r35: it walks home (it ran at 1.8, immune)
const EVADE_MAX := 12.0               ## s walking home (or along a patrol) without getting a metre nearer: boxed in
const EVADE_COL := Color(0.85, 0.85, 0.95)
var cast_name := ""
var cast_time := 0.0
var cast_elapsed := 0.0
var cast_interruptible := false
var _cast_bound := -1
var _cast_done := Callable()
var _cast_cut := false
var _silence_t := 0.0
var _evading := false
var _evade_t := 0.0                   ## s since it last got nearer home (or its patrol's next stop)
var _off_floor := 0.0                    ## s off the floor
var _evade_near := INF                ## the nearest it has been to it
## A rare (or any foe) may walk a beat round its home instead of standing at it: points on the ground.
var patrol: Array[Vector3] = []
## r34: a roaming pack or a rare on a long route: its home walks with it (the leash and the evade are
## from where you pulled it, not from the route's start), and `patrol_speed` (m/s, 0 = the old slow
## beat) keeps a pack's members in step.
var roam := false
var patrol_speed := 0.0
var _patrol_i := 0
var _patrol_wait := 0.0
## Ramps: the Wounds its blows and zones deal are multiplied by this (BossKit reads it; r35: no soft enrage).
var dmg_mult := 1.0
## EnemyBody kind to dress with; empty = the type's own (bosses set theirs before _build).
var body_kind: StringName = &""


func _kind(own: StringName) -> StringName:
	return body_kind if body_kind != &"" else own

const LIGHT_MARGIN := 0.6    ## enemies stop this far outside any lit brazier / ward radius
const SFX_MARK := "res://art/audio/mark_tick.wav"

static var _pip_mesh: SphereMesh

static var _hp_bar_mesh: QuadMesh


func _ready() -> void:
	add_to_group(Groups.ENEMY)
	collision_layer = Layers.HURTBOX | Layers.PROPS
	collision_mask = Layers.WORLD | Layers.SOLID      # (crates, headstones, carts: a pack ran through what you had to go round)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(46.0)
	hp = float(max_hp)
	_think_cd = randf() / think_hz
	_flank = randf_range(-0.55, 0.55)
	_cur_windup = windup_time
	if not Events.skill_cast.is_connected(_on_skill_cast):
		Events.skill_cast.connect(_on_skill_cast)
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_face = _visual
	_ensure_capsule()
	_build()
	_make_weak()
	_pin_visuals()
	if _hp_bar == null:
		_make_hp_bar()
	if boss:
		collision_mask = Layers.WORLD               # a great one is too big to be stopped by a barrel
	call_deferred("_remember_home")


func _ensure_capsule() -> void:
	if get_node_or_null("Collision") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var cap := CapsuleShape3D.new()
	cap.radius = CAPSULE_R
	cap.height = CAPSULE_H
	col.shape = cap
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)


## Humanoids get HunchRig (the wanderer's skeleton with an enemy's posture, telegraph, strike and
## flinch); the jumpers pass a QuadRig. dress_default off so types paint their own look.
func attach_rig(custom: CharacterRig = null) -> CharacterRig:
	var rig: CharacterRig = custom if custom != null else HunchRig.new() as CharacterRig
	rig.dress_default = false
	rig.rim_light = false
	rig.driven = true
	rig.melee = true
	rig.walk_speed = walk_speed
	_visual.add_child(rig)
	if rig.socket("chest") == null:
		rig._build()
	_face = rig
	_rig = rig
	return rig


## Per-kind stance on a HunchRig: {"hunch", "crouch", "arm_reach", "head_jut", "limp", "sway",
## "twitch", "splay"}. Ignored on other rigs.
func posture(p: Dictionary) -> void:
	if _rig == null or not (_rig.get_script() == HunchRig):
		return
	for k: String in p:
		_rig.set(k, p[k])


func _limb(socket_name: String, n_name: String, mesh: Mesh, at: Vector3, skin: Material) -> void:
	var joint := _rig.socket(socket_name)
	if joint == null:
		return
	ProcMesh.mesh(joint, n_name, mesh, skin, at, Vector3.ZERO, false)


## Damage comes from anything with this method (the bolt finds it by walking up from the collider).
## Hit feel: a freeze of 2-6 physics frames scaled by the hit (the body shudders in place), a flinch
## on the rig away from the source, a wet/bone thud, knockback, and poise: enough damage inside
## POISE_WINDOW staggers it (long reel, windup cancelled) -- heavy hits on a windup always do.
func take_hit(dmg: float, from: Node = null) -> void:
	if _state == DEAD:
		return
	if process_mode == Node.PROCESS_MODE_DISABLED and not BossKit.wake_for_hit(self): return
	if from != null and (from is Player or from is MagicBolt or from.is_in_group(Groups.PLAYER)):
		_peel_t = WARD_PEEL                      # the wanderer hit it: she is the one to fight now
	if _evading:
		# r35: walking home is not a shield (it was WoW's immune "evade"): the blow lands, and it
		# turns back on you with what it has left
		_end_evade()
		_hunt_t = maxf(_hunt_t, 5.0)
	var weak := _weak_hit(from)
	if weak:
		dmg *= WEAK_MULT
	if _broken_t > 0.0:
		dmg *= BROKEN_MULT_BOSS if boss else BROKEN_MULT
	var full := dmg
	dmg = _absorb(dmg, from)                     # after: a boss's phase floor still holds
	if dmg <= 0.0:
		_turned(full, from, weak)
		return
	if weak:
		_poise_dmg += dmg                        # twice the poise: a weak point is how you break one
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.85), "weak point", WEAK_COL)
		Vfx.burst(_weak.global_position, WEAK_COL, {"count": 18, "life": 0.35, "speed": Vector2(2.0, 5.5), "size": 0.04, "gravity": -6.0, "trail": 0.06})
		Sfx.play_stream(Synth.get_stream("bone"), _weak.global_position, -2.0, 1.4)
		Hints.once(&"weak_point", "Glowing knots are weak points: a bolt that bursts on one hits far harder and breaks its guard.")
		_on_weak_hit(dmg)
	if _ward_t > 0.0:
		dmg *= 0.15
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.6), "warded", Color(0.8, 0.7, 1.0))
	elif _shroud_t > 0.0:
		dmg *= 0.5
		Vfx.ring(global_position + Vector3.UP * (hp_bar_y * 0.55), 0.7, AttackKit.GLOAM, 0.25, 0.06, Vector3.UP, 0.8)
	_last_dmg = dmg
	if from is Node3D:
		var away3 := global_position - (from as Node3D).global_position
		away3.y = 0.0
		_last_from = away3.normalized() if away3.length() > 0.05 else Vector3.ZERO
	hp = maxf(hp - dmg, 0.0)
	_flash = 0.08
	_hit_fx = maxf(_hit_fx, clampf(dmg / 6.0, 0.15, 1.0) if boss else 1.0)    # a great one flashes by the blow's weight
	var at := global_position + Vector3.UP * (hp_bar_y * 0.6)
	Vfx.impact(at, Vfx.hot(glow_col), _last_from if from is Node3D else Vector3.ZERO, dmg >= 3.0)
	# three presets (the hitstop's tiers), not one per damage value: Vfx pools and caches by preset,
	# and damage carries every multiplier. The count still follows the hit through amount_ratio (r30).
	var tier := 0 if dmg < 1.5 else (1 if dmg < 3.0 else 2)
	var cap: int = [16, 22, 40][tier]
	Vfx.burst(at, _ichor(), {"count": cap, "life": 0.55, "speed": Vector2(1.5, [4.8, 6.05, 7.8][tier]), "size": 0.07, "gravity": -9.5, "additive": false, "wet": _ichor().v < 0.6, "ratio": clampf((10.0 + dmg * 4.0) / cap, 0.25, 1.0)})
	var big := dmg >= 3.0
	if big and hp > 0.001:
		_bleed(0.6)
	BossKit.hit_feel(self, dmg, weak)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.35), _dmg_text(dmg), HIT_BIG if big else HIT_COL, big)
	_hitstop = maxi(_hitstop, 2 if dmg < 1.5 else (4 if dmg < 3.0 else 6))   # (BossKit.hit_feel may have set a longer one)
	if hp <= 0.001:
		_hitstop = maxi(_hitstop, 6)
	_refresh_hp(true)
	EnemyAudio.hit(_hit_sound(), at, dmg, -2.0)
	if hp > 0.001:
		say("hurt", at, -4.0, _voice_pitch())      # EnemyAudio spaces its cries (OWNER_GAP)
	var p := _player()
	if p:
		p.cast_impulse()
	var side := 0.0
	var front := 1.0
	if from is Node3D:
		var away := global_position - (from as Node3D).global_position
		away.y = 0.0
		if away.length() <= 0.05 and _face:
			away = _face.global_basis.z                 # on top of the source: thrown backwards
			away.y = 0.0
		if away.length() > 0.05:
			var kv := knockback(dmg) / maxf(mass, 0.2)
			if not boss and dmg < 2.0:              # (audit 4: a push at v slides v^2/28 m against the 14 m/s^2 decay)
				kv = minf(kv, sqrt(28.0 * KNOCK_SHARE * walk_speed * _since_knock)); _since_knock = 0.0
			_knock = away.normalized() * kv
			if _face:
				var loc := (_face.global_basis.inverse() * away.normalized()).normalized()
				side = clampf(loc.x, -1.0, 1.0)
				front = clampf(loc.z * 1.6, -1.0, 1.0)  # +z is the back of the body: a blow pushing that way struck its front
	if _rig:                                     # by direction (front, behind, side) and weight; the other rigs flinch by side only
		var amt := clampf(0.35 + dmg * 0.22, 0.0, 1.0)
		_rig.callv("react", [amt, side, front]) if _rig.has_method("react") else _rig.callv("flinch", [amt, side])
	ImpactFeel.grit(_hit_sound(), at, dmg, _last_from)
	if hp <= 0.001:
		_die()
		return
	if not boss:
		_provoke(from)
	if casting() and cast_interruptible and _interrupts(dmg, from, weak):
		interrupt(from)
	_poise_dmg += dmg
	# (14 Dec: audit 1) a heavy blow on a tell breaks a lesser foe only (a boss reeled 1.1 s of every 3 s): weak point, riposte, poise
	var winding := not boss and (_state == WINDUP or _state == LEAP_PREP or _state == FEINT or (_state == SPECIAL and _special_breakable()))
	if _stagger_cd <= 0.0 and (_poise_dmg >= poise or (dmg >= 2.0 and winding)):
		stagger()
	elif can_flee and not boss and not _fled and _allies >= 1 and _hp_ratio() < 0.34 and not has_meta(&"enc_hunter"):
		_start_flee()


## A blow of `full` turned whole. On a shield it still wakes the bearer and its camp (a resting Bulwark's could be splintered bolt
## by bolt). A great one held at its phase's floor takes no harm, but the cast its bar shows as breakable breaks all the same;
## between phases and in an intermission nothing reaches it.
func _turned(full: float, from: Node, weak: bool) -> void:
	if not boss:
		_provoke(from)
		return
	if BossKit.is_warded(self):
		return
	if weak:
		_on_weak_hit(full)
	if from is MagicBolt and not (from as MagicBolt).heavy and not (from as MagicBolt).empowered:
		full *= BossKit.BOLT_CHIP
	if casting() and cast_interruptible and _interrupts(full, from, weak):
		interrupt(from)


## Hurt by something it had not noticed (a bolt from beyond its wake range): it turns on the shooter
## and hunts past its usual range a while, and the pack within earshot wakes with it. Before r30 an
## idle enemy took the hit and went on holding its post, and so did everything stood beside it.
func _provoke(from: Node) -> void:
	_rally_t = maxf(_rally_t, 6.0)
	_hunt_t = maxf(_hunt_t, 5.0)                 # r33: it comes for the shooter, it does not just leash home
	var shooter := _player()
	if shooter != null:                          # (a bolt flies 88 m, a hunt reached 44: struck from past that it let go at the next think)
		_hunt_far = shooter.global_position.distance_to(global_position) + 8.0
	_calm_t = 0.0
	# (30 Nov: audit EN-5) a blow from inside a light is a challenge, not shelter: the pack besieges it as a Lantern Ward
	# (melee hold at its edge, casters keep casting into it) while the blows come; only a wanderer who shelters without
	# striking sees the dark give up (a lit fire was a free turret against every camp)
	var siege := _p != null and LightGrid.is_lit(_p.global_position, _wardproof())
	if siege:
		_siege_t = SIEGE_HOLD
	if _state == IDLE:
		_set_state(CHASE)
	var now := Time.get_ticks_msec()
	if now - _provoked_ms < 1000:
		return
	_provoked_ms = now
	if role == &"flanker" and _dist > 5.0:
		_flank = -signf(_flank) * maxf(absf(_flank), 0.5)      # shot at on its way in: it cuts across to your other side
	for node in FoeIndex.around(get_tree(), global_position, ALARM_R):
		if node != self and node is Enemy and node.global_position.distance_to(global_position) < ALARM_R:
			if siege:
				(node as Enemy)._siege_t = SIEGE_HOLD
			if (node as Enemy)._state == IDLE:
				(node as Enemy).wake()               # a camp at the edge of earshot stands up on the hit
				if (node as Enemy).home.distance_to(home) < PACK_LINK:      # its own camp hunts the shooter with it
					(node as Enemy)._hunt_t = maxf((node as Enemy)._hunt_t, _hunt_t)
					(node as Enemy)._hunt_far = _hunt_far
				(node as Enemy).alerted(from)


## Hook: a shield turns the blow (returns what gets through). Default: all of it.
func _absorb(dmg: float, _from: Node) -> float:
	return dmg


## Hook: can a heavy hit break this SPECIAL's tell like a windup? (a charge mid-run cannot)
func _special_breakable() -> bool:
	return true


## Badly hurt with its pack about: it backs off for a moment (cowering, a whimper), then returns.
## Once a life. Lone ones fight to the end.
func _start_flee() -> void:
	_fled = true
	_flee_t = 2.4
	_combo_left = 0
	if _state == WINDUP or _state == FEINT or _state == CHASE or _state == CALL:
		_set_state(CHASE)
	say("flee", global_position + Vector3.UP, -4.0, _voice_pitch())
	_release_token()                             # a hurt foe frees its token and calls its kin as it backs off
	for node in FoeIndex.around(get_tree(), global_position, ALARM_R * 0.7):
		var en := node as Enemy
		if en != null and en != self and not en.boss and en._state == IDLE and en.global_position.distance_to(global_position) < ALARM_R * 0.7:
			en.wake(); en.alerted(_p)


## Knockback speed for a hit; bosses shrug most of it off.
func knockback(dmg: float) -> float:
	dmg = minf(dmg, 6.0)                         # a huge blow (a Shatter, a test's 999) throws, not launches
	return (1.6 if boss else 3.4) + dmg * (0.4 if boss else 1.1)


## A long reel: windup cancelled, token given up, open to a free combo. The reward for reading a
## tell (heavy hit on a windup) or for pressure (poise). Not again for STAGGER_CD.
func stagger(extra_time := 0.0) -> void:
	if _state == DEAD:
		return
	if boss:
		_cancel_state_moves(_state)
	_poise_dmg = 0.0
	_stagger_cd = STAGGER_CD
	# a boss is broken only by its weak point (its own handlers open the window), not by poise
	_broken_t = STAGGER_TIME + 0.5 if not boss else 0.0
	_ballistic = false
	_combo_left = 0
	_cast_cut = true                             # r33: a state-bound cast (a lesser caster's) breaks with it
	if not boss:
		cancel_moves()                           # a boss's set pieces outlast a stagger (a phase change takes them)
	_hitstop = maxi(_hitstop, 5)              # the reel lands with a longer crunch than a plain hit
	_set_state(RECOVER)
	_state_t = -(STAGGER_TIME - recover_time + extra_time)    # extra_time: the Toll's second stagger, as a longer reel
	_reel(STAGGER_TIME + extra_time)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.6), "broken", Color(1.0, 0.8, 0.5))
	Sfx.play_stream(Synth.get_stream("stagger"), global_position + Vector3.UP, -3.0, 1.0 if not boss else 0.85)
	say("stagger", global_position + Vector3.UP * hp_bar_y * 0.6, -2.0, _voice_pitch())
	Vfx.ring(global_position + Vector3.UP * 0.1, 1.2 * maxf(hp_bar_y / 2.0, 0.6), Color(1.6, 1.2, 0.5), 0.4, 0.1, Vector3.UP, 1.0)


func _hit_sound() -> String:
	return "flesh"




## Voice set (EnemyAudio / Bank.SETS): the creature's breath, calls, tells, blows, cries and fall.
func voice_family() -> String:
	return "hollow"


## One of its voices (idle alert windup attack hurt stagger die flee; a great one's phase). `pitch`: size factor.
func say(act: String, at: Vector3, db := 0.0, pitch := 1.0) -> void: EnemyAudio.say(voice_family(), act, at, get_instance_id(), db, pitch, boss)


## Its telegraphed area moves (AttackKit) are cancelled: staggered, riposted or dead.
func cancel_moves() -> void:
	move_serial += 1
	for mi in _moves:
		if is_instance_valid(mi):
			mi.queue_free()
	_moves.clear()


## (14 Dec: audit 2) a boss's stagger takes back the zone its broken tell laid (the Thornwarden's pounce disc landed).
func _cancel_state_moves(st: int) -> void:
	for m in _moves:
		if st in [WINDUP, LEAP_PREP, FEINT] and is_instance_valid(m) and int(m.get_meta(&"made_in", -1)) == st:
			m.queue_free()


func track_move(mi: MeshInstance3D) -> void:
	mi.set_meta(&"made_in", _state)
	var keep: Array[MeshInstance3D] = []
	for m in _moves:
		if is_instance_valid(m):
			keep.append(m)
	keep.append(mi)
	_moves = keep


## A chanter's working: half damage for `t` seconds, a violet shimmer on the flesh.
func shroud(t: float) -> void:
	if _state == DEAD:
		return
	_shroud_t = maxf(_shroud_t, t)
	SpellFx.shell(global_position + Vector3.UP * (hp_bar_y * 0.5), 0.3, 1.1, AttackKit.GLOAM, 0.5)


## Woken by a packmate's call: come now, a little faster for a while.
func alerted(_by: Node) -> void:
	if _state == DEAD or boss or _evading or chase_range <= 0.0:       # (one kept out of the fight beside it, its post held, is not called to it)
		return
	_calm_t = 0.0
	_rally_t = 4.0
	if _state == IDLE:
		_set_state(CHASE)


## Umbral Nova near it: survivors back off a beat and keep a wider ring for a while (they learn).
func _on_skill_cast(id: StringName) -> void:
	if id != &"nova" or _state == DEAD or boss or not is_inside_tree() or process_mode == Node.PROCESS_MODE_DISABLED:
		return
	_cache_player()
	if _dist > 12.0:
		return
	_wary_t = 6.0
	if _dist < 8.5 and (_state == CHASE or _state == IDLE or _state == CALL):
		_shaken_t = 0.9
		if _state == IDLE:
			_set_state(CHASE)
	_on_nova_near()


## Hook for kinds that answer a Nova differently (a support fires back at once).
func _on_nova_near() -> void:
	pass


## Blood colour for hit/death sprays (non-additive particles).
func _ichor() -> Color:
	return Color(0.35, 0.05, 0.12)


static func _dmg_text(dmg: float) -> String:
	return str(roundi(dmg)) if is_equal_approx(dmg, roundf(dmg)) else "%.1f" % dmg


func station(at: Vector3) -> void:
	home = at
	global_position = at + Vector3(0.0, 0.05, 0.0)


func wake() -> void:
	EnemyRest.wake(self, _hp_bar, _pips)        # processing on, drawn as far as the camera sees


func sleep() -> void:
	if _state == DEAD:
		return                                   # a falling body burns away on its own clock: asleep, its tween stopped and the corpse stayed for good
	if process_mode != Node.PROCESS_MODE_DISABLED:
		if _state != IDLE and _state != CHASE:
			_ballistic = false
			_set_state(CHASE)                    # (its red with it: asleep mid-tell, a full cone glowed before a still foe)
		if is_instance_valid(_danger):
			_danger.queue_free()
		cancel_moves()                           # a tell in the air dies with the body
		_finish_cast(false, false)
		_release_token()                         # and its turn to attack goes back: a foe left mid-tell (a fire's road, a waking at
		                                         # the checkpoint) slept holding one of the two, and no other foe could wind up
	EnemyRest.sleep(self, _hp_bar, _pips)       # processing off, drawn to REST_DRAW (enemy_rest.gd)


## Awake for a reason the wanderer's distance does not end: hunting, or on its way home. The managers that put foes to
## sleep by range (EnemySpawner, the rares, the director) let it finish while it can be seen: it froze in mid-stride.
func unsettled() -> bool:
	return _state != DEAD and (_state != IDLE or _evading)


## Out of sight with its hunt or its walk home unfinished: asleep, back at its post, as hurt as it was.
func rest_at_home() -> void:
	if _state == DEAD:
		return
	if home != Vector3.ZERO and not boss:
		_evading = true                          # (already going home: IDLE starts no walk of its own)
		_set_state(IDLE)
		_end_evade()
		_hunt_t = 0.0
		_ballistic = false
		station(home)
		velocity = Vector3.ZERO
		reset_physics_interpolation()
	sleep()


func _remember_home() -> void:
	if home == Vector3.ZERO:
		home = global_position


func _pin_visuals() -> void:
	if _hp_bar == null:
		return
	_range_cap(_hp_bar)
	_hp_bar.extra_cull_margin = maxf(_hp_bar.extra_cull_margin, 2.4)
	_hp_bar.ignore_occlusion_culling = true
	for pip in _pips:
		_range_cap(pip)


func _range_cap(g: GeometryInstance3D) -> void:
	g.visibility_range_end = BAR_RANGE
	g.visibility_range_end_margin = BAR_FADE
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _build() -> void:
	pass


## Body parts from EnemyBody.dress(); their flesh shader reads hit_flash / glint / dissolve.
func set_flesh(parts: Array[MeshInstance3D]) -> void:
	_flesh = parts


func _flesh_param(param: StringName, v: float) -> void:
	for mi in _flesh:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter(param, v)


# --- health bar ---------------------------------------------------------------------------------
# One quad, one shared mesh + material. Per-enemy state is three instance uniforms (health_bar.gdshader).

func _make_hp_bar() -> void:
	if _hp_bar_mesh == null:
		var mat := ShaderMaterial.new()
		mat.shader = load(HP_BAR_SHADER)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE            # the shader scales it to HP_BAR_SIZE
		quad.material = mat
		_hp_bar_mesh = quad
	_hp_bar = MeshInstance3D.new()
	_hp_bar.name = "HealthBar"
	_hp_bar.mesh = _hp_bar_mesh
	_hp_bar.position = Vector3(0.0, hp_bar_y, 0.0)
	_hp_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar.extra_cull_margin = 1.2
	_range_cap(_hp_bar)
	_hp_bar.ignore_occlusion_culling = true
	add_child(_hp_bar)
	_hp_bar.set_instance_shader_parameter(&"segments", hp_segments(max_hp))
	_hp_trail = _hp_ratio()
	_refresh_hp(false)
	_make_pips()


## Notches on the bar: one per hit point for small things; a big pool (an elite, a boss) gets one
## notch per ~10 % instead -- at 90 notches the 0.86 m bar was all frame and no fill.
static func hp_segments(pool: int) -> float:
	if pool <= 12:
		return float(maxi(pool, 1))
	return roundf(float(pool) / ceilf(float(pool) / 10.0))     # whole notches (13 gave 6.5: a half-width last one)


## Umbral Marks: three violet beads over the bar. Shared mesh + material, toggled per stack.
func _make_pips() -> void:
	if _pip_mesh == null:
		_pip_mesh = SphereMesh.new()
		_pip_mesh.radius = 0.045
		_pip_mesh.height = 0.09
		_pip_mesh.radial_segments = 8
		_pip_mesh.rings = 4
		_pip_mesh.material = ProcMesh.glow_mat(Color(1.5, 0.6, 3.2))
	for i in MARK_MAX:
		var pip := MeshInstance3D.new()
		pip.mesh = _pip_mesh
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pip.position = Vector3((float(i) - 1.0) * 0.14, hp_bar_y + 0.16, 0.0)
		pip.visible = false
		_range_cap(pip)
		add_child(pip)
		_pips.append(pip)


func add_mark(n := 1) -> void:
	if _state == DEAD:
		return
	marks = mini(MARK_MAX, marks + n)
	_mark_t = MARK_LIFE
	_refresh_pips()
	if marks >= 3:
		Hints.once(&"nova_marks", "%s  Umbral Nova bursts every Mark it finds: each one is another blow." % Hints.key("skill_nova", "Q"))
	Sfx.play(SFX_MARK, global_position, -12.0, 0.9 + 0.12 * float(marks))
	Vfx.ring(global_position + Vector3.UP * (hp_bar_y + 0.16), 0.22 + 0.06 * float(marks), Color(1.4, 0.6, 3.0), 0.3, 0.2, Vector3.BACK)


func take_marks() -> int:
	var m := marks
	marks = 0
	_refresh_pips()
	return m


func _refresh_pips() -> void:
	for i in _pips.size():
		_pips[i].visible = i < marks
		_pips[i].transparency = 0.0


## The beads thin with the clock (the set shares one MARK_LIFE) and fade across the last second.
func _fade_pips() -> void:
	var t := 0.45 * (1.0 - _mark_t / MARK_LIFE) + 0.55 * (1.0 - clampf(_mark_t, 0.0, 1.0))
	for i in marks:
		_pips[i].transparency = clampf(t, 0.0, 0.95)


## The AI state now (IDLE, CHASE, ... DEAD): the HUD's threat cues and the score read it (no reach into `_state`).
func ai_state() -> int:
	return _state


## Awake and aware of the wanderer: neither idle nor dead (score_director, threat cues; WX-19).
func is_alert() -> bool:
	return _state != IDLE and _state != DEAD


func is_alive() -> bool:
	return _state != DEAD


func shove(v: Vector3) -> void:
	_knock = Vector3(v.x, 0.0, v.z) * (0.35 if boss else 1.0) / maxf(mass, 0.2)   # as knockback()
	if is_on_floor() and not _ballistic and not boss and mass < 2.0:      # (a great one hopped at every ring of a Nova)
		velocity.y = 2.4


## Ballistic jump that lands on `target`. The apex sits `apex` m above the higher end, so up-stair
## and down-stair pounces both arc. Returns the flight time.
func launch_at(target: Vector3, apex: float) -> float:
	var from := global_position
	var dy := target.y - from.y
	var h := maxf(apex, dy + apex * 0.5)
	var vy := sqrt(2.0 * gravity * h)
	var t := vy / gravity + sqrt(2.0 * maxf(h - dy, 0.05) / gravity)
	var flat := Vector3(target.x - from.x, 0.0, target.z - from.z)
	velocity = Vector3(flat.x / t, vy, flat.z / t)
	_ballistic = true
	_air_t = 0.0
	_air_for = t + 1.0
	_pounced = false
	_stuck_t = 0.0
	return t


func flight_time(apex: float, dy: float) -> float:
	var h := maxf(apex, dy + apex * 0.5)
	var vy := sqrt(2.0 * gravity * h)
	return vy / gravity + sqrt(2.0 * maxf(h - dy, 0.05) / gravity)


func _hp_ratio() -> float:
	return clampf(hp / maxf(float(max_hp), 0.001), 0.0, 1.0)


## The fill is exact and instant (one third of the bar per hit with 3 HP). The pale trail behind it
## lags, so the size of the chunk you just took stays readable for a moment.
func _refresh_hp(hit: bool) -> void:
	if _hp_bar == null:
		return
	var ratio := _hp_ratio()
	_hp_bar.set_instance_shader_parameter(&"fill", ratio)
	if hit:
		_hp_trail_hold = HP_BAR_TRAIL_HOLD
	else:
		_hp_trail = ratio
	_hp_bar.set_instance_shader_parameter(&"trail", maxf(_hp_trail, ratio))


func _tick_hp_trail(delta: float) -> void:
	var ratio := _hp_ratio()
	if _hp_bar == null or _hp_trail <= ratio:
		return
	if _hp_trail_hold > 0.0:
		_hp_trail_hold -= delta
		return
	_hp_trail = maxf(move_toward(_hp_trail, ratio, delta * HP_BAR_TRAIL_RATE), ratio)
	_hp_bar.set_instance_shader_parameter(&"trail", _hp_trail)


# --- behaviour ----------------------------------------------------------------------------------

## An idle foe standing still far from the wanderer thinks on one tick in FAR_EVERY, with the time it skipped
## (197 of them round a fight cost up to ~1.8 ms a frame thinking every tick). One that walks (a wander, a
## patrol) ticks every frame: move_and_slide steps by the engine's tick, so a skipped tick is lost ground.
const FAR_IDLE_R := 70.0
const FAR_EVERY := 4
var _far_acc := 0.0


func _far_skip(delta: float) -> bool:
	if boss or _state != IDLE or _hitstop > 0 or _dist < FAR_IDLE_R or _on_threat or not _at_rest():
		_far_acc = 0.0
		return false
	_far_acc += delta
	return (Engine.get_physics_frames() + get_instance_id()) % FAR_EVERY != 0


func _physics_process(delta: float) -> void:
	if _state == DEAD:
		_tick_dying(delta)
		return
	if _far_skip(delta):
		return
	if _far_acc > 0.0:
		delta = minf(_far_acc, 0.1)              # the ticks it skipped, at most the rig's own clamp
		_far_acc = 0.0
	_tick_cast(delta)                            # r33: in hitstop too (a boss's cast keeps time with its zones)
	_silence_t = maxf(0.0, _silence_t - delta)
	if _hitstop > 0:
		# a hit landing is an eased dip, not a frozen frame: the body recoils along a bell, its rig plays on in slow motion
		var k := _hit_ease()
		if _state == WINDUP or _state == LEAP_PREP:
			_state_t += delta                    # the tell's clock keeps time with its red fill
		_shudder()
		if _rig != null and _dist <= POSE_FAR:
			_rig.animate(velocity - _pushed, is_on_floor(), delta * k)      # (its own pace: at none, each hit began the walk again from its first frame)
		return
	if _hs_settle and _visual != null:
		_visual.position = _visual.position.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
		_hs_settle = _visual.position.length_squared() > 0.000001
	_cache_player()
	if boss: BossKit.keep_out(self, delta)       # the wanderer is eased out of a great one's body (boss_kit.gd)
	if not _vb.quiet(self, delta, _dist):       # (no breath due, no footfall possible: the arguments are not built)
		_vb.tick(self, voice_family(), delta, _dist, boss, _state == IDLE or _state == CHASE or _state == RECOVER, _voice_pitch())
	_poise_dmg = maxf(0.0, _poise_dmg - delta * poise / POISE_WINDOW)
	_stagger_cd = maxf(0.0, _stagger_cd - delta)
	_since_knock = minf(_since_knock + delta, 1.0)
	_atk_cd = maxf(0.0, _atk_cd - delta)
	_flee_t = maxf(0.0, _flee_t - delta)
	_shaken_t = maxf(0.0, _shaken_t - delta)
	_wary_t = maxf(0.0, _wary_t - delta)
	_rally_t = maxf(0.0, _rally_t - delta)
	_ward_t = maxf(0.0, _ward_t - delta)
	_broken_t = maxf(0.0, _broken_t - delta)
	_fallen = maxf(0.0, _fallen - delta * 0.12)
	_regroup_t = maxf(0.0, _regroup_t - delta)
	_hunt_t = maxf(0.0, _hunt_t - delta)
	_siege_t = maxf(0.0, _siege_t - delta)
	_peel_t = maxf(0.0, _peel_t - delta)
	if _shroud_t > 0.0:
		_shroud_t = maxf(0.0, _shroud_t - delta)
		_flesh_param(&"glint", 0.35 + 0.25 * sin(_shroud_t * 9.0) if _shroud_t > 0.0 else 0.0)
	if _state == WINDUP and not _tell_pip and not boss and _state_t >= _cur_windup * 0.78:
		_tell_pip = true; _glint = 1.0            # the eyes flare once more 22% before the blow: the beat a player learns to roll on
	if _state == STRIKE and not _struck and _state_t >= STRIKE_AT:
		_resolve_strike()
	if is_instance_valid(_danger) and _face:
		_danger.rotation.y = _face.rotation.y
	if _off_floor > 0.0:
		EnemySlam.fall(self)
		if _state == DEAD:
			return
	_off_floor = 0.0 if is_on_floor() else _off_floor + delta
	# out of the world, or down in the lava: back to its post. (One that ran or leapt downhill after you walks home by its leash.)
	if home != Vector3.ZERO and global_position.y < home.y - 8.0 and ((_off_floor > (1.0 if _fell_from == -INF else 4.0) and not _ballistic) or EnemyWay.in_lava(global_position)):
		global_position = home + Vector3(0.0, 0.1, 0.0)
		velocity = Vector3.ZERO
		_ballistic = false
		reset_physics_interpolation()
		_set_state(IDLE)
	if _evading:
		_evade_t += delta                        # (30 Nov) frame clock: thinks land every 7th tick, so 12 s of them took 14 s
	_think_cd -= delta
	if _think_cd <= 0.0:
		_think_cd = maxf(_think_cd + 1.0 / think_hz, 0.0)  # keep the remainder: 10 Hz, not 8.6 (30 Nov, Luke); no backlog after a hitch
		if _evading:
			EnemyWay.evade(self)                 # r33: leashed: home, nothing else (no kind's own think)
		else:
			_leash_check()
			if not _evading:
				_tick_lit()
				if not _scene_holds():
					_think()
				elif _state == IDLE:
					_hold_post(_home_planar())
				else:
					_waiting = true              # (it faces you; the chase steers nothing while it waits)
					_wish = Vector3.ZERO
					_face_dir = _to
	if _state == WINDUP and _state_t >= _cur_windup and _exact_windup() and _dist <= strike_range + 2.0:
		_set_state(STRIKE)                       # on the frame the red fills, not up to a think later
	if _state == CHASE and not _evading and _chases_directly() and not _waiting and _flee_t <= 0.0 and _shaken_t <= 0.0 and not _guarding and _regroup_t <= 0.0:
		_aim_at_player()
	elif _state == LEAP_PREP and _p != null:
		if _state_t < leap_prep - LEAP_LOCK:
			_leap_at = _leap_target(_p)                           # the disc leads you, then locks: the jump comes down on it
			if is_instance_valid(_danger):
				_danger.global_position = _leap_at + Vector3.UP * 0.08
		elif _state_t >= leap_prep:
			_pounce(_p)                                           # on the frame, as a windup's blow
		if _state == LEAP_PREP:
			_face_dir = Vector3(_leap_at.x - global_position.x, 0.0, _leap_at.z - global_position.z)
	elif _state == SPECIAL:
		_special_frame(delta)
	_leap_cd = maxf(0.0, _leap_cd - delta)
	_hop_cd = maxf(0.0, _hop_cd - delta)
	if marks > 0:
		_mark_t -= delta
		if _mark_t <= 0.0:
			marks = 0
			_refresh_pips()
		else:
			_fade_pips()
	_move(delta)
	_flash_visual(delta)
	_tick_hp_trail(delta)
	if _hp_bar:
		_hp_bar.visible = _state != IDLE or hp < float(max_hp) - 0.01
		if _hp_bar.visible:
			_tick_bar_poise()
	if _weak:
		_tick_weak()


## A scene or a talk holds the wanderer, who can do nothing: it does not start on you, nor come nearer (what it had begun it ends).
func _scene_holds() -> bool:
	return _p != null and _p.input_locked and not boss and not _on_threat and (_state == CHASE or _state == IDLE)


func _cache_player() -> void:
	if not is_instance_valid(_p):
		_p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	_on_threat = false
	if _p == null:
		_to = Vector3.ZERO
		_dist = INF
	else:
		_to = _p.global_position - global_position
		_to.y = 0.0
		_dist = _to.length()
	# The Kindled Watch: an assault on a watch-post goes for its watchmen while the wanderer keeps
	# her distance; she is the first choice once she comes close. An escort or defend step's foes
	# (`ward`) go for what they were sent at the same way, but nearer: a hit from the wanderer, or
	# her coming within WARD_AGGRO, pulls them onto her until they lose her.
	var tgt := _threat_node()
	if tgt == null:
		return
	if prefers_threat(_dist):
		_to = tgt.global_position - global_position
		_to.y = 0.0
		_dist = _to.length()
		_on_threat = true


## Does it go for its threat rather than the wanderer, she being `d` metres off (INF: not here)?
func prefers_threat(d: float) -> bool:
	return d == INF or (d > (FOCUS_DROP if focus != null else WARD_AGGRO) and (_peel_t <= 0.0 or d > WARD_LOSE))


## What this one was sent at: a watchman (`focus`) or an escort/defend step's WardTarget; null = the wanderer.
func _threat_node() -> Node3D:
	if focus != null:
		if is_instance_valid(focus) and not bool(focus.get_meta(&"down", false)):
			return focus
		focus = null
	if ward != null:
		if is_instance_valid(ward) and ward.threat_alive():
			return ward
		ward = null
	return null


## (14 Dec: code audit) what _to / _dist point at this frame: the ward or watchman while on it, else the wanderer.
func _goal_node() -> Node3D:
	return _threat_node() if _on_threat else _p


## Its "front" for the circling slots: the wanderer's view, or the ward's own facing.
func _goal_fwd(n: Node3D) -> Vector3:
	if n == _p:
		return Basis(Vector3.UP, _p.view_yaw()) * Vector3.FORWARD
	var f := -n.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


## Is it going for its ward or watchman this frame rather than the wanderer (ui/threat_cues.gd reads it)?
func on_threat() -> bool:
	return _on_threat


## r36: the watchman this one fights (core/world/watch/watch.gd), while the wanderer is further than
## FOCUS_DROP. Its blows are counted by the watch, not by the strike (which only hurts the wanderer).
var focus: Node3D = null
const FOCUS_DROP := 7.0
## The escort/defend step's foe (core/story/encounter_kit.gd): the WardTarget it goes for.
var ward: WardTarget = null
var _peel_t := 0.0             ## seconds left of "the wanderer hit me": I fight her, not the ward
var _on_threat := false        ## this frame _to / _dist point at the focus or ward, not the wanderer
const WARD_AGGRO := 3.5        ## the wanderer this close pulls a ward-foe onto her
const WARD_PEEL := 5.0
const WARD_LOSE := 14.0        ## ... and she is lost, and it goes back to the ward, past this


## Packmates push apart within 1.4 m, and -- once they are near the player -- also spread round
## it: anyone whose bearing from the player is within ~55 degrees of ours nudges us sideways, so a
## pack fans out into a ring instead of arriving in a line (`_surround`).
func _update_separation() -> void:
	_sep = Vector3.ZERO
	var goal := _goal_node()                     # what _to and _dist point at: a pack at a ward fanned out round the wanderer's bearing
	var near_p := goal != null and _dist < 7.0 and _dist > 0.05
	var me := _to / _dist if near_p else Vector3.ZERO
	_allies = 0
	_queued = 0
	_ward_ally = null
	_shield_ally = null
	var best_ward := 144.0
	var best_shield := 144.0
	# only foes that can be within 14 m (10 m of us; 7 m of her, we within 7 m), in group order (foe_index.gd)
	var gp := global_position
	var pp := goal.global_position if near_p else Vector3.ZERO
	var fi := FoeIndex.of(get_tree()) as FoeIndex
	for i in fi.near(get_tree(), gp, 14.0):
		var node: Node = fi.node(i)
		if node == self or not node.is_in_group(Groups.ENEMY):
			continue
		var op := (node as Node3D).global_position
		var d := gp - op
		d.y = 0.0
		var l2 := d.length_squared()
		if l2 < 1.96 and l2 > 0.0001:
			_sep += d / l2 * 0.5
		if l2 < 100.0 and node is Enemy and (node as Enemy).is_alive() and not (node as Enemy).boss:
			var en := node as Enemy
			_allies += 1
			if en._claim > _claim and en._state == CHASE and en.token_pool == token_pool:
				_queued += 1
			if en.role == &"support" and l2 < best_ward and not boss:     # (a great one is no caster's guard: audit EN-13)
				best_ward = l2
				_ward_ally = en
			elif en.role != &"support" and en.role != &"swarm" and l2 < best_shield:
				best_shield = l2
				_shield_ally = en
		if near_p:
			var od := pp - op
			od.y = 0.0
			var ol := od.length()
			if ol < 7.0 and ol > 0.05 and node is Enemy and (node as Enemy).is_alive():
				var cross := me.cross(od / ol).y           # >0: they are clockwise of us
				var dot := me.dot(od / ol)
				if dot > 0.57:
					var tangent := Vector3(-me.z, 0.0, me.x)
					_sep -= tangent * signf(cross if absf(cross) > 0.01 else float(get_instance_id() % 2) - 0.5) * (dot - 0.57) * 2.4


## The way round what stands between it and its goal: `_detour` (core/enemy/enemy_way.gd). Think rate.
func _update_detour() -> void:
	EnemyWay.detour(self)


## Spitters kite instead of closing in; they override this to keep their own _wish.
func _chases_directly() -> bool:
	return true


## Light makes them slink, it does not freeze them. Sanctuary / river zones used to pin Wretches.
func _aim_at_player() -> void:
	if (_p == null and not _on_threat) or _dist < 0.05:
		_wish = Vector3.ZERO
		return
	_wish = _to / _dist
	if _detour != Vector3.ZERO:
		_wish = _detour                          # the straight line is walled: round the obstacle
	elif _dist > 2.5:
		_wish = _wish.rotated(Vector3.UP, _flank * clampf((_dist - 2.5) / 6.0, 0.0, 1.0))
	elif _dist < strike_range * 0.6:
		_wish = -_wish * 0.6                     # too close (they don't collide with the player): give room
	if light_averse and LightGrid.is_lit(global_position):
		_wish *= 0.45


## How long the wanderer has sheltered in light, counted before every kind's think. It was counted inside this file's _think,
## which the Spitter, the Chanter and the Tollman replace without calling: for them it stayed 0, and the Spitter's own rules
## that read it ("no new spit at someone sheltering in light", giving up on a ward) never came true.
func _tick_lit() -> void:
	if _p != null and not _on_threat and LightGrid.is_lit(_p.global_position, _wardproof()):
		_lit_t += 1.0 / think_hz
	else:
		_lit_t = 0.0


## Does it notice him from its post? As far as fog and ash let it see (a blood moon further), his steps carry (they splash in
## puddles, hush in snow) and the Gloom he bears gives him away; never one who shelters in light. Past EAR of that it must have a
## line to him: a camp behind a wall or a rise woke at one it could not see, and he could not see it.
const EAR := 0.5
func _notices() -> bool:
	var r := chase_range * WxState.sight * WxState.heard * PlayerVitals.scent(_p)
	return _dist <= r and _calm_t <= 0.0 and _lit_t <= 0.0 and (_dist <= r * EAR or _strike_clear(_goal_node()))


func _think() -> void:
	_update_separation()
	_update_detour()
	if _p == null and not _on_threat:
		_hold_post(_home_planar())
		return
	var player := _p
	var to := _to
	var dist := _dist
	var from_home := _home_planar()
	match _state:
		IDLE:
			_calm_t = maxf(0.0, _calm_t - 1.0 / think_hz)
			if _notices():
				_aim_at_player()
				_set_state(CALL if _should_call() else CHASE)
			elif role == &"guard" and is_instance_valid(_ward_ally) and _ward_ally._state != IDLE and dist <= chase_range * 2.0 and _calm_t <= 0.0:
				_set_state(CHASE)                 # its caster is fighting: the guard goes to it
			else:
				_hold_post(from_home)
		CALL:
			_wish = Vector3.ZERO
			_face_dir = to / maxf(dist, 0.001)
			if _state_t >= 0.85:
				_set_state(CHASE)
		FEINT:
			_wish = Vector3.ZERO
			_face_dir = to / maxf(dist, 0.001)
			if dist > strike_range + 2.0:
				_set_state(CHASE)
			elif _state_t >= 0.3:
				_begin_windup(false)
		SPECIAL:
			_special_think()
		CHASE:
			_guarding = false
			var turn := EnemyPack.claim(self)
			if _flee_t > 0.0 and dist < chase_range * 1.5:
				_flee_from(to, dist)
			elif _regroup_t > 0.0:
				_regroup_move(to, dist)
			elif _shaken_t > 0.0:
				_wish = -to / maxf(dist, 0.001)
			elif _lit_t > 2.5 and (_ward_lit() or _siege_t > 0.0) and dist <= chase_range * 1.2 and from_home <= hunt_leash * 1.5:
				# a planted ward is a siege, not a sanctuary: they wait at its edge for it to fade (and at a fire's, struck from it)
				_waiting = true
				_circle(dist)
			elif dist > _chase_reach() \
					or from_home > _leash_now() or _lit_t > 2.5 or (_nav != null and _nav.balked()):
				# out of range, leashed, or the player is sheltering in light: walk home and stay calm
				# a while, instead of re-aggroing next tick and milling at the light's edge
				_calm_t = 3.5 if _lit_t > 2.5 else (5.0 if _nav != null and _nav.spend_balk() else 0.8)
				_set_state(IDLE)
				_hold_post(from_home)
			elif not boss and not _on_threat and slow_mult >= 0.1 and _try_special(dist):
				pass                                 # its own move: a start leaves CHASE, a stalk faces you (_waiting is the kind's)
			elif role == &"guard" and _guard():
				_guarding = true
			elif _atk_cd > 0.0 and dist <= (strike_range + 1.5 if boss else _wait_ring() + 1.2):
				_waiting = true                      # it struck: it gives ground and circles before the next tell
				_circle(dist)
				if boss:
					_wish = Vector3.ZERO             # a great one stands its breath where it struck (it looped blow on blow: audit EN-13)
			elif _perched(dist):                    # (14 Dec: audit 6) out of its reach: it circles, then leashes and resets
				_waiting = true
				_circle(dist)
				if _perch_t >= PERCH_GIVE_UP:
					_perch_t = 0.0
					_calm_t = 3.5
					_set_state(IDLE)                 # (leaves the chase, whose steering ran on over the walk home: it pressed at the rock's foot)
			elif dist <= strike_range and not _walled and turn and _take_token(windup_time * EnemyPack.slack(self) + STRIKE_AT):
				_waiting = false
				_face_dir = to / maxf(dist, 0.001)
				if EnemyPack.feints(self):
					_feinted = true
					_set_state(FEINT)
				else:
					_begin_windup(true)
			elif not boss and not _walled and dist <= _wait_ring() + 1.2 and not _has_token() and (not turn or dist <= strike_range):
				_waiting = true
				_circle(dist)
				if turn:
					_wish = Vector3.ZERO             # its turn, but the blow would come on the heels of another's: it stands poised
			elif leaper and (boss or slow_mult >= EnemyWay.HOP_SLOW) and not _on_threat and _leap_cd <= 0.0 and is_on_floor() and dist >= leap_min and dist <= leap_max and _lit_t <= 0.0 and _strike_clear(player) \
					and _take_token(leap_prep + flight_time(leap_apex, player.global_position.y - global_position.y)):
				_face_dir = to / maxf(dist, 0.001)
				_set_state(LEAP_PREP)
			else:
				_waiting = false
				_aim_at_player()
		LEAP_PREP:
			_wish = Vector3.ZERO
			if dist > leap_max + 3.0 or (slow_mult < 0.1 and not boss):
				_set_state(CHASE)                    # out of its reach, or frozen or pinned in the crouch
		AIRBORNE:
			pass
		WINDUP:
			_wish = Vector3.ZERO
			if _state_t < _cur_windup * WINDUP_TRACK:
				_face_dir = to / maxf(dist, 0.001)   # (14 Dec: audit 8) it tracks, then commits its last 35%
			if dist > strike_range + 2.0:
				_set_state(CHASE)
			elif _state_t >= _cur_windup:
				_set_state(STRIKE)
		STRIKE:
			_wish = Vector3.ZERO
			if _struck and _state_t >= STRIKE_AT + 0.16:
				if _combo_left > 0 and dist <= strike_range + 1.2 and _lit_t <= 0.0:
					# the chain: the next blow gets its own (shorter) rear and its own cone
					_combo_left -= 1
					_cur_windup = combo_windup
					_face_dir = to / maxf(dist, 0.001)
					_set_state(WINDUP)
				else:
					_set_state(RECOVER)
		RECOVER:
			_wish = Vector3.ZERO
			_feinted = false
			if _state_t >= recover_time:
				_atk_cd = attack_gap * randf_range(0.8, 1.3) * float(EnemyPack.MANNERS[_manner][1])
				_set_state(CHASE if dist <= _chase_reach() and from_home <= _leash_now() else IDLE)


func _move(delta: float) -> void:
	_state_t += delta
	if not is_on_floor():
		velocity.y -= gravity * delta
	if _ballistic:
		_move_ballistic(delta)
		return
	var pace := walk_speed * slow_mult * (1.15 if _rally_t > 0.0 else 1.0) * (1.1 if _flee_t > 0.0 else 1.0) * (EVADE_PACE if _evading else 1.0)
	var steer := _wish * pace
	if _state == SPECIAL and not boss and _drive.length_squared() > 4.0 and EnemyWay.lip(self, _drive):
		_pull_up()
	if _state == SPECIAL:
		velocity.x = _drive.x + _knock.x
		velocity.z = _drive.z + _knock.z
		_pushed = _knock
		_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)
		_light_barrier(delta)
		move_and_slide()
		if _pushed.length_squared() > EnemySlam.MIN_SQ:
			EnemySlam.tick(self)
		_turn_toward(_drive if _drive.length_squared() > 1.0 else _face_dir, delta)
		if _rig:
			_animate_rig(is_on_floor(), delta)
		return
	if _state == WINDUP or _state == STRIKE or _state == RECOVER or _state == FEINT or _state == CALL:
		steer = Vector3.ZERO
		_stuck_t = 0.0
	elif (_state == CHASE or _state == IDLE) and _wish.length_squared() > 0.1:
		if crawler and _state == CHASE and EnemyWay.hop(self):
			_move_ballistic(delta)
			return
		steer = EnemyWay.unstick(self, steer, delta)
	else:
		_stuck_t = 0.0
	if steer.length_squared() > 0.01:
		steer += _sep * walk_speed * slow_mult
	_at_lip = not boss and not _evading and EnemyWay.lip(self, steer)
	if _at_lip:
		steer = Vector3.ZERO                         # a lip it won't walk off after you (EN-14); going home it does (30 Nov)
	velocity.x = steer.x + _knock.x
	velocity.z = steer.z + _knock.z
	_pushed = _knock
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)
	_light_barrier(delta)
	if _at_rest():
		_rest_frames += 1
	else:
		_rest_frames = 0
	# standing still on the floor: move_and_slide would test the same contact and change nothing
	# (it was ~40% of an awake enemy's cost; most awake ones idle at their posts). Still run every
	# REST_CHECK frames so ground that goes away is noticed.
	if _rest_frames < 2 or _rest_frames % REST_CHECK == 0:
		var want := velocity
		move_and_slide()
		if _pushed.length_squared() > EnemySlam.MIN_SQ:
			EnemySlam.tick(self)
		StepUp.try(self, want)                  # a stair's riser (move_and_slide climbs none): step_up.gd
		_rest_pos = global_position
	var face := _face_dir if _waiting or _wish.length_squared() <= 0.0025 else _wish
	if _waiting and _rig is QuadRig and _wish.length_squared() > 0.1 and _wish.dot(_face_dir) > -0.4:
		face = _face_dir.normalized() + _wish.normalized() * 1.7      # on four legs it circles side-on, as a hound does (its paws run one way)
	_turn_toward(face, delta)
	if _rig:
		_animate_rig(is_on_floor(), delta)


const REST_CHECK := 8
var _rest_frames := 0
var _rest_pos := Vector3.INF          # where the last move_and_slide left it (a teleport breaks the rest)


func _at_rest() -> bool:
	return velocity == Vector3.ZERO and global_position == _rest_pos and is_on_floor() and get_platform_velocity() == Vector3.ZERO \
		and get_real_velocity().length_squared() < 1e-8


## The rig's pose, every physics tick near the wanderer. Joints are Node3Ds under physics interpolation, so the display draws
## the in-betweens. One tick in three past IDLE_POSE_R when it idles at rest, and past WALK_POSE_R whatever it does (a rare on its
## round, a pack walking the moor, one going home: they slid over the ground in one pose past 46 m); at rest out there it is still.
const IDLE_POSE_R := 20.0               ## (a grunt skin glides over the span: GruntSkin.idle_lod)
const WALK_POSE_R := 46.0
const POSE_FAR := 120.0                 ## no body is drawn so far off
var _anim_dt := 0.0
var _skin: Variant = false              ## its grunt skin, looked for once (false: not yet; null: none)


func _animate_rig(on_floor: bool, delta: float) -> void:
	_anim_dt = minf(_anim_dt + delta, 0.1)
	var far := _dist > WALK_POSE_R
	if _dist > POSE_FAR or (far and _state == IDLE and _rest_frames > 30):
		return
	if _skin is bool:
		_skin = _rig.find_child("GruntSkin", true, false)
	var thin := (far and not boss) or (_state == IDLE and _dist > IDLE_POSE_R and _rest_frames > 2)
	if is_instance_valid(_skin):
		if _skin.idle_lod(thin, get_instance_id()):
			return
	elif thin and (Engine.get_physics_frames() + get_instance_id()) % 3 != 0:
		return
	_rig.animate(velocity - _pushed, on_floor, _anim_dt)
	_anim_dt = 0.0


## Airborne: keep the launch momentum (the old code rewrote x/z to walk speed every frame,
## which is why leaps went up instead of across). A pounce lands one strike in flight.
func _move_ballistic(delta: float) -> void:
	_air_t += delta
	_pushed = Vector3.ZERO
	velocity.x += _knock.x * delta * 4.0
	velocity.z += _knock.z * delta * 4.0
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)
	_light_barrier(delta)
	move_and_slide()
	if is_on_wall():
		velocity.x *= 0.25
		velocity.z *= 0.25
	if _state == AIRBORNE and not _pounced and _p != null:
		var reach := _p.global_position - global_position
		var off := Vector2(_p.global_position.x - _leap_at.x, _p.global_position.z - _leap_at.z).length()       # (out of the red, no blow)
		if off <= LEAP_R + 0.3 and reach.length_squared() < LEAP_R * LEAP_R and _strike_clear(_p):
			_pounced = true
			if _p.is_evading(global_position):     # (14 Dec: audit 5) a melee blow: a parry from the front turns it
				_p.on_evaded(self)
			else:
				_p.take_wound(strike_gloom * dmg_mult, global_position)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_turn_toward(flat if flat.length_squared() > 0.25 else _face_dir, delta)
	if _rig:
		_animate_rig(false, delta)
	if (_air_t > 0.12 and is_on_floor()) or _air_t > _air_for:      # (wedged between two steep rocks there is no floor: it hung there for good)
		_ballistic = false
		velocity.x *= 0.2
		velocity.z *= 0.2
		_squash = 0.28
		if _state == AIRBORNE:
			_set_state(RECOVER)
			_state_t = -0.3        # longer stagger after a pounce: the punish window


## Where a pounce would come down on you now: your feet plus your run over the flight (leap_lead of it).
func _leap_target(player: Player) -> Vector3:
	var dy := player.global_position.y - global_position.y
	var t := flight_time(leap_apex, dy)
	var pv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var target := player.global_position + pv * t * leap_lead
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length() > leap_max + 1.5:
		flat = flat.normalized() * (leap_max + 1.5)
	return LightGrid.outside(Vector3(global_position.x + flat.x, player.global_position.y, global_position.z + flat.z), LIGHT_MARGIN, _wardproof())


func _pounce(_player: Player) -> void:
	launch_at(_leap_at, leap_apex)
	_leap_cd = leap_cooldown
	_set_state(AIRBORNE)


## Lit braziers and wards are hard sanctuaries: strip any velocity that points into a zone and
## push out if already inside (knockback, a ward planted on top of them, a brazier just lit).
## r30: bosses and elites respect fires, not the wanderer's own Lantern Ward (it was 7 s of boss
## immunity in every 24). Lesser foes still siege its edge.
func _wardproof() -> bool:
	return boss or has_meta(&"elite_id") or has_meta(&"guardian_id")


func _light_barrier(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var wp := _wardproof()
	var ahead := LightGrid.repel(global_position + flat * delta, LIGHT_MARGIN, wp)
	if ahead == Vector3.ZERO:
		return
	var n := ahead.normalized()
	var inward := flat.dot(-n)
	if inward > 0.0:
		flat += n * inward
	var inside := LightGrid.repel(global_position, LIGHT_MARGIN, wp)
	if inside != Vector3.ZERO:
		flat += inside.normalized() * minf(inside.length() * 10.0, 7.0)
		if _ballistic:
			_ballistic = false            # slammed into the light mid-air: drop out of the pounce
			if _state == AIRBORNE:
				_set_state(RECOVER)
	velocity.x = flat.x
	velocity.z = flat.z


## Smoothed like Player.visual so the rig's turn lean and cloth swing see a real turn rate.
func _turn_toward(dir: Vector3, delta: float) -> void:
	if _face == null or dir.length_squared() < 0.0025:
		return
	# the face turns in world space: a foe inside a turned area (the Ossuary stands at OssFrame.YAW) is not off by its turn
	# (the Bone Abbot fought 90 degrees off the wanderer, his crozier's cone with him, 21 Nov)
	var base := (_face.get_parent() as Node3D).global_rotation.y if _face.get_parent() is Node3D else 0.0
	var ry := lerp_angle(_face.rotation.y, atan2(-dir.x, -dir.z) - base, 1.0 - exp(-turn_rate * delta))
	if ry != _face.rotation.y:                   # (already facing it: not re-sent down the body's tree)
		_face.rotation.y = ry


func _set_state(next: int) -> void:
	var was := _state
	_state = next
	_state_t = 0.0
	if casting() and _cast_bound >= 0 and next != _cast_bound:
		_finish_cast(_cast_cut or cast_elapsed < cast_time - 0.12)
	_cast_cut = false
	if not boss and not _evading:
		if next == IDLE and was != IDLE and was != DEAD and _lit_t <= 2.5 and _leashed():
			_begin_evade()                      # r33: out of the fight away from a fire: leash and reset
		elif was == IDLE and (next == CHASE or next == CALL):
			_pull_pack()                        # r33: a pull is the whole camp
	if (next == WINDUP or next == LEAP_PREP) and _dist < 6.0 and _p != null and not Hints.seen(&"break_windup"):
		Hints.once(&"break_windup", "A heavy blow (the Lash, the Lance, the staff's last swing) breaks a foe's red tell. Lighter blows only wear it down.")
	if next != CHASE:
		_waiting = false
	if not (next == WINDUP or next == STRIKE or next == LEAP_PREP or next == AIRBORNE or next == FEINT or next == SPECIAL):
		_release_token()
	if ((was == WINDUP and next != STRIKE) or (was == LEAP_PREP and next != AIRBORNE)) and is_instance_valid(_danger):
		_danger.queue_free()                    # cancelled (staggered, out of reach): no false tell
	if next == WINDUP and was != STRIKE:
		_cur_windup = windup_time * EnemyPack.slack(self)      # only a chained blow (STRIKE -> WINDUP) is shorter
	if next == STRIKE or next == AIRBORNE or (next == SPECIAL and was != SPECIAL) or (was == IDLE and next == CHASE and not boss):
		say("alert" if next == CHASE else "attack", global_position + Vector3.UP * hp_bar_y * 0.6, -3.0 if next == CHASE else 0.0, _voice_pitch())   # woken: one bark
	_on_state(next)


## Hook for subclasses. Default: the windup telegraph -- the rig rears up (or coils), the eyes
## flare, a growl, and the strike cone fills on the ground for exactly the windup -- then the rake.
func _on_state(next: int) -> void:
	if next == CALL:
		_call_pack()
		return
	if next == FEINT:
		# the same rear-up, cut short, and no red: the bait
		if _rig and _rig.has_method("telegraph"):
			_rig.call("telegraph", 0.3)
		_glint = 0.6
		say("windup", global_position + Vector3.UP, -5.0, _voice_pitch() * 1.1)
		return
	if next == WINDUP or next == LEAP_PREP:
		var life := _cur_windup if next == WINDUP else leap_prep
		if _rig:
			if _rig.has_method("telegraph"):
				_rig.call("telegraph", life)
			else:
				_rig.cast()
		_glint = 1.0
		_tell_pip = false
		if not boss and _dist < 22.0: Vfx.light(global_position + Vector3.UP * hp_bar_y * 0.8, Vfx.hot(glow_col), 0.8, 3.2, 0.22)     # the eyes catch the light as it rears
		say("windup", global_position + Vector3.UP, 0.0, _voice_pitch() * clampf(0.5 / maxf(life, 0.2), 0.8, 1.5))
		if next == WINDUP:
			_struck = false
			var reach := strike_range + 0.45
			_danger = SpellFx.danger(Vector3.ZERO, life + STRIKE_AT, {"radius": reach, "half_angle": deg_to_rad(strike_arc), "parent": self, "yaw": _face.rotation.y if _face else 0.0})
		elif _p != null:
			# a pounce: the red fills under YOU (where it will come down if you stay)
			_leap_at = _leap_target(_p)
			_danger = SpellFx.danger(_leap_at, life + flight_time(leap_apex, _p.global_position.y - global_position.y), {"radius": LEAP_R, "hold": 0.25})
	elif next == STRIKE:
		if _rig and _rig.has_method("strike"):
			_rig.call("strike")
		if _face_dir.length_squared() > 0.01:
			# lunge, but stop short of the player (bodies don't collide with them: a full lunge
			# from close in would carry it straight through and out the other side)
			var room := maxf(0.0, _dist - maxf(strike_range * 0.75, 1.1))
			var go := Vector3(_face_dir.x, 0.0, _face_dir.z).normalized() * minf(lunge, sqrt(2.0 * 14.0 * room))
			if _knock.length() < 1.0:
				_knock = go                         # a blow that just landed keeps its knockback


## Pitch of this kind's voice (small things higher, bosses lower).
func _voice_pitch() -> float:
	return clampf(1.9 / maxf(hp_bar_y, 0.6), 0.6, 1.8)


## Into a real windup (from the chase or after a feint): full tell, maybe the start of a chain.
func _begin_windup(fresh: bool) -> void:
	if fresh:
		_combo_left = combo_max if EnemyPack.chains(self) else 0
	_set_state(WINDUP)
	EnemyPack.book_rake(self)


## A special's tell, `dur` s: on a shared body its own clip, pace and lean (ClipRig.tell_as, audit EN-9: every special was
## the one windup), on a procedural rig its coil. Typed, so a kind needs no has_method to ask for it.
func special_tell(kind: StringName, dur: float) -> void:
	if _rig is ClipRigScript:
		(_rig as ClipRigScript).tell_as(kind, dur)
	elif _rig is HunchRig:
		(_rig as HunchRig).telegraph(dur)
	elif _rig is QuadRig:
		(_rig as QuadRig).telegraph(dur)


## Hook: a kind's own move. Return true if it started one (it sets SPECIAL itself).
func _try_special(_d: float) -> bool:
	return false


## Hook: drives a SPECIAL each think (subclasses).
func _special_think() -> void:
	_set_state(RECOVER)


## The rig reels for as long as it is open.
func _reel(dur: float) -> void:
	if _rig and _rig.has_method("stagger"):
		_rig.call("stagger", dur)


## Its run came to a lip, lava or deep water (a charge, a dart, a tunnel): it digs in and reels, as at a wall.
func _pull_up() -> void:
	_drive = Vector3.ZERO
	cancel_moves()
	_set_state(RECOVER)
	_state_t = -1.1
	_reel(1.1 + recover_time)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.4), "dazed", Color(1.0, 0.8, 0.5))
	Sfx.play_stream(Synth.get_stream("stagger"), global_position + Vector3.UP, 0.0, 0.8)


## Hook: per physics frame while in SPECIAL (contact checks for a charge, a spin).
func _special_frame(_delta: float) -> void:
	pass


func untrack_move(mi: MeshInstance3D) -> void:
	_moves.erase(mi)


func _wait_ring() -> float:
	return WAIT_RING + (1.6 if _wary_t > 0.0 else float(EnemyPack.MANNERS[_manner][0]))


## A guard whose caster is fighting stays with it even when you are past its own chase range.
func _ward_engaged() -> bool:
	return role == &"guard" and is_instance_valid(_ward_ally) and _ward_ally.is_alive() and _ward_ally._state != IDLE


## Is the player standing in a planted Lantern Ward (temporary light) rather than a fire?
func _ward_lit() -> bool:
	if _p == null:
		return false
	for w in get_tree().get_nodes_in_group(&"lantern_ward"):
		if w is Node3D and (w as Node3D).global_position.distance_to(_p.global_position) < 7.5:
			return true
	return false


## Falling back: away from you, toward the nearest packmate (behind it if it can).
func _flee_from(to: Vector3, dist: float) -> void:
	var away := -to / maxf(dist, 0.001)
	if is_instance_valid(_shield_ally) and _shield_ally != self:
		var behind := _shield_ally.global_position - to.normalized() * 2.5 - global_position
		behind.y = 0.0
		if behind.length() > 0.5:
			away = (away + behind.normalized()).normalized()
	_wish = away
	_face_dir = to / maxf(dist, 0.001)


## A guard with a caster behind it: stand on the line between you and the caster, facing you,
## until you come close (then it fights) or reach the caster.
func _guard() -> bool:
	if not is_instance_valid(_ward_ally) or not _ward_ally.is_alive() or _p == null:
		return false
	var ally := _ward_ally.global_position
	var pp := _p.global_position
	var ally_to_p := pp - ally
	ally_to_p.y = 0.0
	if _dist < 4.5 or ally_to_p.length() < 4.0 or ally_to_p.length() > 16.0:
		return false
	var spot := ally + ally_to_p.normalized() * minf(3.2, ally_to_p.length() * 0.5)
	var go := spot - global_position
	go.y = 0.0
	_wish = go.normalized() * clampf(go.length() / 1.5, 0.0, 1.0) if go.length() > 0.4 else Vector3.ZERO
	_face_dir = _to / maxf(_dist, 0.001)
	_waiting = true
	return true


## The first of a pack to see you calls the rest (if anyone near is still unaware, and no call
## went up near here lately).
func _should_call() -> bool:
	if not can_call or boss or _p == null or has_meta(&"enc_hunter"):
		return false
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for a: Array in _alarms:
		if now - int(a[1]) < 9000:
			keep.append(a)
	_alarms = keep
	for a: Array in _alarms:
		if (a[0] as Vector3).distance_to(global_position) < ALARM_R:
			return false
	for node in FoeIndex.around(get_tree(), global_position, ALARM_R):
		if node != self and node is Enemy and (node as Enemy)._state == IDLE and (node as Enemy).global_position.distance_to(global_position) < ALARM_R:
			return true
	return false


## Records a pack call, dropping calls older than the longest reader window
## (9 s) and capping the list so it can never grow without bound.
static func _push_alarm(at: Vector3, now: int) -> void:
	var keep: Array = []
	for a: Array in _alarms:
		if now - int(a[1]) < 9000:
			keep.append(a)
	if keep.size() >= 32:
		keep = keep.slice(keep.size() - 31)
	keep.append([at, now])
	_alarms = keep


func _call_pack() -> void:
	_push_alarm(global_position, Time.get_ticks_msec())
	_rally_t = 4.0
	_glint = 1.0
	if _rig and _rig.has_method("howl"):
		_rig.call("howl", 0.8)
	say("alert", global_position + Vector3.UP * 1.4, 1.0, _voice_pitch())
	Vfx.ring(global_position + Vector3.UP * (hp_bar_y * 0.8), 1.2, Color(1.4, 0.5, 0.3), 0.6, 0.05, Vector3.UP, 0.8)
	for node in FoeIndex.around(get_tree(), global_position, ALARM_R):
		if node != self and node is Enemy and node.global_position.distance_to(global_position) < ALARM_R:
			(node as Enemy).alerted(self)


## The strike lands at the end of the rake's first beat: in reach, inside the cone, in sight.
## A Rift Step through it is a riposte; stepping back out of the cone is a clean dodge.
func _resolve_strike() -> void:
	_struck = true
	_swipe_fx()                                  # the rake's arc with the blow, not a beat before it
	if _on_threat:                               # a blow at the ward (a watchman's are counted by the watch)
		if ward != null and _threat_node() == ward:
			ward.swing_at(self)
		return
	if _p == null or not is_instance_valid(_p):
		return
	var to := _p.global_position - global_position
	var dy := to.y
	to.y = 0.0
	var d := to.length()
	var fwd := Vector3(-_face.global_basis.z.x, 0.0, -_face.global_basis.z.z) if _face else (to / maxf(d, 0.001))
	var in_cone := d < 0.6 or fwd.normalized().dot(to / maxf(d, 0.001)) >= cos(deg_to_rad(strike_arc))
	var reached := d <= strike_range + 0.45 and in_cone and absf(dy) < STRIKE_DY and _strike_clear(_p)
	var dodged := reached and _p.is_evading(global_position)       # (14 Dec: audit 5) a melee blow: a parry from the front turns it
	if not boss and role != &"swarm":
		EnemyPack.saw(dodged, not reached)
	if reached:
		if dodged:
			_p.on_evaded(self)
		else:
			_p.take_wound(strike_gloom * dmg_mult, global_position)
			Vfx.burst(_p.global_position + Vector3.UP * 1.1, Color(0.9, 0.12, 0.1), {"count": 12, "life": 0.3, "speed": Vector2(2.0, 4.0), "size": 0.04, "gravity": -4.0, "trail": 0.06})


## A claw-rake arc in front at the moment of the strike, so a whiff reads as a whiff.
func _swipe_fx() -> void:
	var fwd := _face_dir if _face_dir.length_squared() > 0.01 else -global_basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var side := fwd.cross(Vector3.UP)
	var c := global_position + Vector3.UP * (hp_bar_y * 0.5)
	var r := strike_range * 0.85
	var pts := PackedVector3Array()
	for i in 9:
		var a := lerpf(-deg_to_rad(strike_arc) * 0.8, deg_to_rad(strike_arc) * 0.8, float(i) / 8.0)
		pts.append(c + (fwd * cos(a) + side * sin(a)) * r + Vector3.UP * (0.45 - 0.9 * float(i) / 8.0) * (hp_bar_y * 0.25))
	Vfx.ribbon(pts, 0.03, 0.16, Color(1.8, 0.62, 0.18, 0.8), 0.18)
	Vfx.light(c + fwd * r * 0.6, Color(1.8, 0.62, 0.18), 1.1, 3.0, 0.14, 0)     # the rake's own flash


# --- attack tokens ------------------------------------------------------------------------------

func _has_token() -> bool:
	return _tokens.has(get_instance_id())


## Its turn to attack, if one is free. `lands_in`: seconds until the blow it is about to tell lands (left out: nothing to dodge at
## a moment): refused while that falls between another foe's blow and his next chance to roll (EnemyPack.room).
func _take_token(lands_in := -1.0) -> bool:
	if boss or _has_token():
		return true
	if _held(token_pool) >= pool_max or (lands_in >= 0.0 and not EnemyPack.room(self, lands_in)):
		return false
	_tokens[get_instance_id()] = token_pool
	if lands_in >= 0.0:
		EnemyPack.book(self, PackedFloat32Array([lands_in]))
	return true


## Live holders of a token pool (melee: MAX_ATTACKERS at once; a swarm has its own pool).
func _held(pool: StringName) -> int:
	var held := 0
	for id: int in _tokens.keys():
		var o := instance_from_id(id) as Enemy
		if o == null or not is_instance_valid(o) or not o.is_inside_tree() or o._state == DEAD or not o.can_process():   # (a boss's add frozen mid-windup by a walk-out kept its token: no camp struck)
			_tokens.erase(id)
		elif StringName(_tokens[id]) == pool:
			held += 1
	return held


func _release_token() -> void:
	_tokens.erase(get_instance_id())
	_claim = 0.0


## Waiting for an opening: it holds its own bearing on the ring round you, prowling a little to and fro, and moves on only when a
## packmate crowds it (_sep) or it would stand behind you: within RING_FAN of your front, or at your side for a flanker (the camera
## could not show it further round), where the screen edge and the growl still tell you it is there.
const RING_FAN := 2.18              ## rad: 125 degrees either side
func _circle(dist: float) -> void:
	var goal := _goal_node()                     # (14 Dec: code audit) the ward when on it: it circled the wanderer's spot
	if goal == null or dist < 0.05:
		_wish = Vector3.ZERO
		return
	var dir := _to / dist
	var ring := _wait_ring()
	if role != &"swarm":
		var at := EnemyPack.front(self, goal).signed_angle_to(-dir, Vector3.UP)
		var place := clampf(at, -RING_FAN, RING_FAN) if role != &"flanker" else signf(at + 0.0001) * deg_to_rad(80.0)
		# as fast as it is far from it, and still once there (at one pace it paced to and fro across its place, 0.7 s a leg)
		var prowl := 0.12 * sin(Time.get_ticks_msec() * 0.0007 + float(get_instance_id() % 7))
		_orbit = move_toward(_orbit, clampf((place - at) * ring / 1.2 + prowl, -1.0, 1.0), 0.3)
	elif randf() < 0.02 or absf(_orbit) < 1.0:
		_orbit = -1.0 if _orbit > 0.0 else 1.0
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _orbit
	var radial := clampf((dist - ring) * 0.9, -1.0, 1.0)
	_wish = (tangent * 0.85 + dir * radial).limit_length() * 0.9
	_face_dir = dir


func _notification(what: int) -> void:          ## the foe index rebuilds when a foe comes, goes, wakes, sleeps or pauses
	if what in FoeIndex.TOUCH:
		FoeIndex.epoch += 1


func _exit_tree() -> void:
	_finish_cast(false, false)                   # r33: a cast bar never outlives its caster (ended, not broken: no INTERRUPTED flash)
	_release_token()
	cancel_moves()                               # reset, unmade or unloaded: nothing of its lands later


## Base windups end on the physics frame the tell's time is up (the red fill and the blow agree to
## the frame). Kinds whose WINDUP means something else (a spit, a sigil) keep it in their _think.
func _exact_windup() -> bool:
	return true


## Hauled through the air (Rift Tether): whatever it was winding up or running is broken, so it
## cannot land at your feet mid-tell with a red that filled somewhere else. It arrives off balance.
func hauled() -> void:
	if _state == DEAD:
		return
	cancel_moves()
	_combo_left = 0
	_cast_cut = true
	_ballistic = false
	_drive = Vector3.ZERO
	if is_instance_valid(_danger):
		_danger.queue_free()
	if _state != IDLE:
		_set_state(RECOVER)
		_state_t = recover_time - 0.45           # 0.45 s off balance once it lands


## The death's three bursts (smoke, embers in its glow, ichor). The loading screen's warm-up fires each kind's
## under its cover, so the effect pool holds them: a nova killing three foes at once built ~30 particle systems
## in one frame (a 25 ms hitch) when the pool had none of that kind's colours.
func death_bursts(at: Vector3) -> void:
	Vfx.burst(at, Color(0.03, 0.02, 0.05, 0.8), {"count": 26, "life": 1.4, "speed": Vector2(0.3, 1.4), "size": 0.32, "gravity": 0.9, "radius": 0.45, "additive": false, "turbulence": true})
	Vfx.burst(at, glow_col, {"count": 30, "life": 1.1, "speed": Vector2(0.5, 2.2), "size": 0.05, "gravity": 1.4, "radius": 0.5, "turbulence": true})
	Vfx.burst(at, _ichor(), {"count": 24, "life": 0.8, "speed": Vector2(2.0, 5.0), "size": 0.09, "gravity": -9.5, "additive": false, "wet": _ichor().v < 0.6})


func _die() -> void:
	_finish_cast(true, false)
	_evading = false
	_state = DEAD
	_dying = 0.0
	_release_token()
	cancel_moves()
	_shroud_t = 0.0
	if is_instance_valid(_danger):
		_danger.queue_free()
	# the killing blow throws the body: harder for a heavy one (a Lance), up off its feet
	var big := _last_dmg >= 3.0
	if _last_from != Vector3.ZERO:
		_knock = _last_from * (6.5 if big else 3.2) / maxf(mass, 0.4) * (0.35 if boss else 1.0)
		if mass < 0.6:
			_knock = _knock.limit_length(4.5)        # a light body folds where it died, in frame
		if big and not boss:
			velocity.y = 3.2
	say("die", global_position + Vector3.UP * hp_bar_y * 0.7, 1.0 if boss else -2.0, _voice_pitch())
	if not boss and _allies >= 1:
		_final_blow_check()
		_tell_fallen()
	if _weak:
		_weak.visible = false
	if _rig and _rig.has_method("collapse"):
		_rig.call("collapse", big)
	_wish = Vector3.ZERO
	collision_layer = 0
	if _hp_bar:
		_hp_bar.visible = false
	for pip in _pips:
		pip.visible = false
	BossKit.fall(self)
	Events.enemy_killed.emit(self)
	var at := global_position + Vector3.UP * (hp_bar_y * 0.5)
	EnemyAudio.hit(_hit_sound(), at, 4.0, -3.0)           # the last blow's weight; the fall is in the die take
	death_bursts(at)
	Vfx.light(at, glow_col, 2.2, 4.0, 0.6, 2 if boss else 1)
	AirPush.blast(global_position, maxf(0.84 + hp_bar_y * 0.5, 1.5), 0.9)
	_bleed(1.0)                                  # the stain it leaves (24 Dec: it was a new Decal a death, gone in 2.6 s, before the body over it was)
	_fell_at = global_position
	# the body folds first (HunchRig/QuadRig collapse; a ClipRig plays its whole death clip), then burns away. (30 Nov:
	# audit EN-3) a great one's 2.6-3 s fall was cut at 1.4 s and burned by 1.8: it now falls whole, lies a second, and
	# burns slowly; a grunt's clip (1.9 s) lands before its quick burn begins
	var clip := (_rig as ClipRigScript).death_len() if _rig is ClipRigScript else 0.0
	_fall_for = maxf(clip, 1.4)
	var tw := create_tween()
	tw.tween_interval((_fall_for + 1.0) if boss else maxf(0.85, clip - 0.45))     # it falls and lies a beat before the burn
	tw.tween_callback(_char_ground)
	tw.tween_method(_set_dissolve, 0.0, 1.0, 2.5 if boss else 0.95)
	tw.tween_callback(queue_free)


## Its blood on the ground under it, thrown on the way the blow went; `k` 0..1 how much. What is no blood (dust, light) leaves none.
func _bleed(k: float) -> void:
	var c := _ichor()
	if c.v >= 0.6:
		return
	var s := (0.5 + hp_bar_y * 0.22) * k
	Marks.mark(Marks.Stain.SPLASH, global_position + _last_from * s * 0.35, _last_from, Vector2(s * 0.85, s * 1.25), Color(c.r * 0.26, c.g * 0.26, c.b * 0.26),
		0.95, 1.0, not is_on_floor())


## Where it burns away it leaves soot, ash and a few embers; a body thrown along the ground, the furrow it slid.
func _char_ground() -> void:
	var s := 0.55 + hp_bar_y * 0.26
	Marks.mark(Marks.Stain.BURN, global_position, Vector3.ZERO, Vector2(s, s), glow_col * 0.5, 1.0, 1.0, not is_on_floor())
	var slid := (global_position - _fell_at) * Vector3(1.0, 0.0, 1.0)
	var l := slid.length()
	if l > 0.7 and l < 7.0 and is_on_floor():
		Marks.mark(Marks.Stain.SCUFF, (global_position + _fell_at) * 0.5, slid, Vector2(0.34, l * 0.6), Marks.SOIL[0], 0.75, 0.8)


## The last of a pack falls: a short slow beat and a camera punch (not on top of a riposte's).
func _final_blow_check() -> void:
	var p := _player()
	if p == null or global_position.distance_to(p.global_position) > 16.0 or TimeSlow.active():
		return
	var near: Array = []
	near.append_array(FoeIndex.around(get_tree(), p.global_position, 18.0))
	near.append_array(get_tree().get_nodes_in_group(&"burrowed"))
	for node: Node in near:
		if node != self and node is Enemy and (node as Enemy).is_alive() and (node as Enemy)._state != IDLE \
				and (node as Enemy).global_position.distance_to(p.global_position) < 18.0:
			return
	p.kick(0.7)
	Vfx.ring(global_position + Vector3.UP * 0.2, 2.2, Color(1.3, 0.6, 2.6), 0.5, 0.08, Vector3.UP, 1.2)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.6), "the pack is broken", Color(1.1, 0.7, 2.2), true)
	TimeSlow.request(get_tree(), 0.3, 0.16)


## The crunch of a landed hit: a frozen shudder, scaled to the body (capped near 8 cm times its scale).
func _shudder() -> void:
	if _visual == null:
		return
	var k := maxf(_rig.scale.x, 1.0) if _rig != null else 1.0
	if _hitstop <= 0:
		_hs_settle = true                        # the recoil's last offset eases home on the next ticks (no pop)
		return
	var v := _last_from * (0.07 * sin(_hs_p * PI) * clampf(_last_dmg / 3.0, 0.4, 1.4)) + Vector3.UP * 0.012 * sin(_hs_p * PI)
	_visual.position = v.limit_length(0.1) * k


## One tick of the hit's ease: counts frames down (at least four, never a two-frame step), sets _hs_p, returns the rig's pace.
func _hit_ease() -> float:
	if _hs_peak == 0:
		_hitstop = maxi(_hitstop, 4)
	_hs_peak = maxi(_hs_peak, _hitstop)
	_hs_p = clampf(1.0 - (float(_hitstop) - 0.5) / float(_hs_peak), 0.0, 1.0)
	_hitstop -= 1
	if _hitstop <= 0:
		_hs_peak = 0
	return lerpf(1.0, lerpf(0.45, HS_DEPTH, clampf(_last_dmg / 4.0, 0.0, 1.0)), sin(_hs_p * PI))


func _tick_dying(delta: float) -> void:
	if _hitstop > 0:                             # the killing blow dips and recoils like any other
		var k := _hit_ease()
		_shudder()
		if _rig != null:
			_rig.animate(Vector3.ZERO, true, delta * k)
		return
	_dying += delta
	if _visual:
		_visual.position = _visual.position.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
	if not is_on_floor():
		velocity.y -= gravity * delta
	velocity.x = _knock.x
	velocity.z = _knock.z
	_pushed = _knock
	_knock = _knock.move_toward(Vector3.ZERO, delta * 10.0)
	move_and_slide()
	if _pushed.length_squared() > EnemySlam.MIN_SQ:
		EnemySlam.tick(self)                     # the body too breaks on what it is thrown against, or takes the next one down
	EnemyFall.lie(self, delta)
	if _rig and _dying < _fall_for:
		_rig.animate(Vector3.ZERO, true, delta)


func _set_dissolve(v: float) -> void:
	_dissolve = v
	_flesh_param(&"dissolve", v)


func _strike_clear(player: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var from := global_position + Vector3.UP * 1.1
	var to := player.global_position + Vector3.UP * 1.1
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = Layers.WORLD
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty()


func _flash_visual(delta: float) -> void:
	if _visual == null:
		return
	_flash = maxf(0.0, _flash - delta)
	if _hit_fx > 0.0:
		_hit_fx = maxf(0.0, _hit_fx - delta * 7.0)
		_flesh_param(&"hit_flash", _hit_fx * preload("res://ui/access.gd").flash())
	if _state == WINDUP or _state == LEAP_PREP or (_state == SPECIAL and not _moves.is_empty()):
		_glint = 1.0
	if _glint > 0.0:
		_glint = maxf(0.0, _glint - delta * 1.6)
		_flesh_param(&"glint", _glint)
	var s := 1.0 + (_flash * 0.4 * preload("res://ui/access.gd").flash() if _flash > 0.0 else 0.0)
	if _state == LEAP_PREP:
		_squash = move_toward(_squash, 0.24, delta * 0.9)    # coil: the tell before a pounce
	else:
		_squash = move_toward(_squash, 0.0, delta * 1.6)
	var sc := Vector3(s * (1.0 + _squash * 0.45), s * (1.0 - _squash), s * (1.0 + _squash * 0.45))
	if sc != _visual.scale:                      # (a still body is not re-sent down its tree every tick)
		_visual.scale = sc


func _hold_post(from_home: float) -> void:
	if _evading:
		EnemyWay.evade(self)
		return
	if not patrol.is_empty() and not _evading and _state == IDLE:
		EnemyWay.patrol(self)
		return
	if home == Vector3.ZERO or from_home < 0.45:
		_wish = Vector3.ZERO
		return
	_wish = EnemyWay.toward(self, home)


## (14 Dec: audit 3) the one leash and chase reach of CHASE and RECOVER's end (RECOVER's bare hunt_leash dropped a hunt).
func _leash_now() -> float:
	return hunt_leash * (3.0 if _hunt_t > 0.0 else (1.5 if _rally_t > 0.0 else 1.0))


func _chase_reach() -> float:
	if _hunt_t > 0.0:
		return maxf(chase_range * 4.0, _hunt_far)
	return chase_range * (2.0 if _ward_engaged() or _rally_t > 0.0 else 1.2)


## The wanderer right over (or under) it past STRIKE_DY: counts _perch_t up. Bosses keep their own answers.
func _perched(dist: float) -> bool:
	var up := not boss and not _on_threat and _p != null and dist <= strike_range + 1.5 and absf(_p.global_position.y - global_position.y) >= STRIKE_DY
	_perch_t = _perch_t + 1.0 / think_hz if up else 0.0
	return up


func _home_planar() -> float:
	if home == Vector3.ZERO:
		return 0.0
	var d := home - global_position
	d.y = 0.0
	return d.length()


func _player() -> Player:
	if not is_instance_valid(_p):
		_p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	return _p


## Riposte: the player Rift-Stepped through this enemy's strike. Long stagger, no follow-up.
func riposted() -> void:
	if _state == DEAD:
		return
	if boss and (BossKit.is_warded(self) or not BossKit.riposte_ok(self)): return     # (rooted, risen or in the mound it does not reel)
	if not boss:
		cancel_moves()
	_combo_left = 0
	_cast_cut = true
	_set_state(RECOVER)
	_state_t = -0.9
	if not boss:
		_broken_t = STAGGER_TIME + 0.5           # r31: a riposte opens the broken window too
	_knock = Vector3.ZERO
	_reel(0.9 + recover_time)


# --- r31: weak points, the poise meter, pack morale, the bell ---------------------------------------

## The weak point: a small glowing knot on `weak_socket` (a kind sets the socket and offset before
## _build ends). A kind may instead point `_weak` at a part it already has (the Spitter's sac).
func _make_weak() -> void:
	if weak_socket == "" or _rig == null or _weak != null:
		return
	var at := _rig.socket(weak_socket)
	if at == null:
		return
	_weak = EnemyWeak.knot(self, at, weak_offset, weak_r, weak_open)


## Our own knot breathes (and hides while closed); a borrowed part (a sac) is left to its owner.
func _tick_weak() -> void:
	if not is_instance_valid(_weak) or _weak.name != "WeakPoint":
		return
	_weak.visible = weak_open and _state != DEAD
	if _weak.visible:
		_weak.scale = Vector3.ONE * weak_r * (1.0 + 0.14 * sin(float(Engine.get_physics_frames()) * 0.21 + float(get_instance_id() % 7)))


## Did this blow find the weak point? Projectiles only (a bolt bursting on or beside the knot):
## the Lash and the Step are the wanderer's own body, and the wanderer is not that precise.
func _weak_hit(from: Node) -> bool:
	if not is_instance_valid(_weak) or not weak_open or not _weak.is_visible_in_tree() or not (from is Node3D) or from is Player:
		return false
	var s := _weak.global_basis.get_scale().x if _weak.name == "WeakPoint" else weak_r * (_rig.scale.x if _rig else 1.0)
	return (from as Node3D).global_position.distance_to(_weak.global_position) <= s + 0.45


## Hook: a blow found the weak point (after damage rules). Default: a tell in progress breaks.
func _on_weak_hit(_dmg: float) -> void:
	if boss or _stagger_cd > 0.0:
		return
	if _state == WINDUP or _state == LEAP_PREP or _state == FEINT or (_state == SPECIAL and _special_breakable()):
		stagger()


func is_broken() -> bool:
	return _broken_t > 0.0


func _tick_bar_poise() -> void:
	var pr := clampf(_poise_dmg / maxf(poise, 0.01), 0.0, 1.0) if _stagger_cd <= 0.0 else 0.0
	var br := 1.0 if _broken_t > 0.0 else 0.0
	if absf(pr - _bar_poise) > 0.02 or br != _bar_broken:
		_bar_poise = pr
		_bar_broken = br
		_hp_bar.set_instance_shader_parameter(&"poise", pr)
		_hp_bar.set_instance_shader_parameter(&"broken", br)


## A packmate fell within 14 m: the survivors take note.
func _tell_fallen() -> void:
	EnemyPack.tell_fallen(self)


## Two falls in a few seconds and it pulls back to the pack's middle for REGROUP seconds (EnemyPack.ally_fell).
const REGROUP := 2.4


func _ally_fell() -> void:
	if not EnemyPack.ally_fell(self):
		return
	if _rig and _rig.has_method("howl"):
		_rig.call("howl", 0.7)
	say("alert", global_position + Vector3.UP * 1.4, -1.0, _voice_pitch() * 0.9)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.6), "they regroup", Color(1.0, 0.7, 0.45))


func _regroup_move(to: Vector3, dist: float) -> void:
	_waiting = true
	_face_dir = to / maxf(dist, 0.001)
	var go := _regroup_at - global_position
	go.y = 0.0
	_wish = go.normalized() * clampf(go.length() / 1.2, 0.0, 1.1) if go.length() > 0.6 else Vector3.ZERO
	if _regroup_t <= 1.0 / think_hz + 0.01:
		_rally_t = 6.0                            # and again, together, a little faster


func is_regrouping() -> bool:
	return _regroup_t > 0.0


# --- r33: casts, interrupts, leash/evade, pulls, patrols and what the HUD reads --------------------

## Start a cast the HUD can show. `bound` (default): it lives in the current state and ends with it
## (interrupted if it was cut short); else it is timed and runs `done` when its clock is up.
func begin_cast(n: String, time: float, interruptible := true, bound := true, done := Callable()) -> void:
	if _state == DEAD:
		return
	if casting():
		if _cast_bound < 0 and bound:
			return                               # a boss's timed cast keeps the bar over a passing tell
		_finish_cast(false, false)
	cast_name = n
	cast_time = maxf(time, 0.05)
	cast_elapsed = 0.0
	cast_interruptible = interruptible
	_cast_bound = _state if bound else -1
	_cast_done = done
	_cast_cut = false
	Events.enemy_cast_started.emit(self, n, cast_time, interruptible)      # (14 Dec: typed emit)


func casting() -> bool:
	return cast_name != ""


func cast_progress() -> float:
	return clampf(cast_elapsed / maxf(cast_time, 0.001), 0.0, 1.0) if casting() else 0.0


func cast_info() -> Dictionary:
	if not casting():
		return {}
	return {"name": cast_name, "progress": cast_progress(), "time": cast_time,
		"left": maxf(0.0, cast_time - cast_elapsed), "interruptible": cast_interruptible}


## Can it start a cast now? (No for SILENCE seconds after one was interrupted.)
func can_cast() -> bool:
	return _silence_t <= 0.0 and not _evading


func _finish_cast(interrupted: bool, hooks := true) -> void:
	if not casting():
		return
	var n := cast_name
	var done := _cast_done
	cast_name = ""
	_cast_done = Callable()
	_cast_bound = -1
	Events.enemy_cast_ended.emit(self, n, interrupted)
	if not hooks:
		return
	if interrupted:
		_on_cast_interrupted(n)
	elif done.is_valid():
		done.call()


func _tick_cast(delta: float) -> void:
	if not casting():
		return
	cast_elapsed += delta
	if _cast_bound < 0 and cast_elapsed >= cast_time:
		_finish_cast(false)


## Does this blow break the cast? A lesser foe's: any blow. A boss's: a heavy one or its weak point.
func _interrupts(dmg: float, from: Node, weak: bool) -> bool:
	if not boss:
		return true
	return weak or dmg >= INTERRUPT_DMG or (from is MagicBolt and (from as MagicBolt).heavy)


## Break the current cast if it can be broken. Returns true if one was.
func interrupt(_by: Node = null) -> bool:
	if not casting() or not cast_interruptible or _state == DEAD:
		return false
	var bound := _cast_bound >= 0
	var n := cast_name
	_silence_t = SILENCE
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.95), "interrupted", INTERRUPT_COL, true)
	Vfx.ring(global_position + Vector3.UP * (hp_bar_y * 0.6), 0.9 * maxf(hp_bar_y / 2.0, 0.6), INTERRUPT_COL, 0.3, 0.06, Vector3.UP, 1.0)
	Sfx.play_stream(Synth.get_stream("block"), global_position + Vector3.UP * hp_bar_y * 0.6, -2.0, 1.3 if not boss else 0.8)
	if bound:
		cancel_moves()                           # its working's tells fade with it
	var st := _state
	_finish_cast(true)
	if bound and _state == st and _state != DEAD:
		_set_state(RECOVER)
		_state_t = -0.4
	Hints.once(&"interrupt", "A foe's cast can be broken: any blow on a lesser caster; on a great one, the Lance, its glowing knot, or a heavy blow.")
	return n != ""


## Hook: a cast of this kind was interrupted (after the bar is gone).
func _on_cast_interrupted(_n: String) -> void:
	pass


func is_evading() -> bool:
	return _evading


## Dragged off its post (or outrun): walk home (r35: hittable, no heal there). Its pack resets with it.
func _begin_evade() -> void:
	if _evading or boss or home == Vector3.ZERO or _state == DEAD:
		return
	_evading = true
	_evade_t = 0.0
	_evade_near = INF
	_calm_t = maxf(_calm_t, 99.0)
	_finish_cast(true, false)
	cancel_moves()
	_release_token()
	_combo_left = 0
	_knock = Vector3.ZERO
	_sep = Vector3.ZERO                      # (the evade tick never refreshes it: a stale push crabbed a leashed pack sideways)
	_rally_t = 0.0
	_hunt_t = 0.0
	_flee_t = 0.0
	_shaken_t = 0.0
	_regroup_t = 0.0
	_waiting = false
	marks = 0
	_refresh_pips()
	if is_instance_valid(_danger):
		_danger.queue_free()
	if _hp_ratio() < 0.999 or _home_planar() > 3.0:
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.4), "evade", EVADE_COL)
	EnemyPack.reset_with(self)                   # its pack resets with it (enemy_pack.gd)


func _end_evade() -> void:
	_evading = false
	_evade_near = INF
	_wish = Vector3.ZERO
	_calm_t = 1.0
	_fled = false
	_feinted = false
	_regrouped = false
	_fallen = 0.0
	_poise_dmg = 0.0
	_broken_t = 0.0
	_shroud_t = 0.0
	# r35: no heal at home. A foe you hurt and left stays hurt (the critique's "solo bosses and foes":
	# a solo wanderer who kites is playing the game, not exploiting it)


## The leash for kinds whose own think has none (or a long one): HARD_LEASH x hunt_leash from home.
func _leash_check() -> void:
	if _state == IDLE or _state == DEAD or _state == AIRBORNE or _hunt_t > 0.0 or not _leashed():
		return
	if _home_planar() > maxf(hunt_leash * HARD_LEASH, 24.0):
		_cast_cut = true
		_set_state(IDLE)


## A pull is the whole camp: packmates whose home is within PACK_LINK of ours come too.
func _pull_pack() -> void:
	if _leashed():
		EnemyPack.pull(self)


## Bound to a home at all? Not bosses, a tide's hunters, or a boss's adds (meta "no_leash").
func _leashed() -> bool:
	return not boss and home != Vector3.ZERO and not has_meta(&"enc_hunter") and not has_meta(&"no_leash")


# --- what the HUD reads ---------------------------------------------------------------------------

func display_name() -> String:
	if has_meta(&"display_name"):
		return String(get_meta(&"display_name"))
	var s := String(name)
	if s.begins_with("@") or s == "":
		var sc := get_script() as Script
		s = sc.resource_path.get_file().get_basename().capitalize() if sc else "Hollowed"
		return s
	s = s.rstrip("0123456789")
	return s.capitalize()


func rank() -> String:
	if boss:
		return "boss"
	if has_meta(&"rare_id"):
		return "rare"
	if has_meta(&"elite_id") or has_meta(&"guardian_id"):
		return "elite"
	return "normal"


## A number to read, not a stat: the night's danger tier where it stands, its weight, its rank.
func level() -> int:
	return EnemyStatus.level(self)


func debuffs() -> Array[Dictionary]:
	return EnemyStatus.list(self)


func ui_info() -> Dictionary:
	var d := {"name": display_name(), "rank": rank(), "level": level(), "hp": hp, "max_hp": float(max_hp),
		"cast": cast_info(), "debuffs": debuffs(), "evading": _evading, "alive": is_alive()}
	return d
