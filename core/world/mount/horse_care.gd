extends RefCounted
## What a ridden horse does for its rider and how it takes the dark (30 Nov; one per horse, `Horse.care`; split from horse.gd,
## which is kept under the lint's 1000 lines). Load by path (no class_name).
##   tack  (NPC-4: both were sold for materials and did nothing) the saddle lantern takes back a third of what the dark gathers
##         on the wanderer each tick (only the dark's slow gather: a spell's cost or a sudden surge is left alone), so the Gloom
##         gathers a third slower; the barding's warmth closes her Wounds a little (0.6 a second, against a kindled fire's 14),
##         paid out a few times a second so the Wounds bar is not signalled every tick. Read once a second: tack is bought at a
##         rail, not in the saddle.
##   shy   (NPC-10: the horse never answered the dark) a hollowed thing within SPOOK_R while it walks or stands under a rider, or
##         the Gloom tide rising, and it shies: the head thrown up (`toss`), a snort, and for a second and a half it goes no faster
##         than a walk (`cap`); then not again for six. Foes are read four times a second (FoeIndex: the awake ones and the
##         resting ones near).

const HorseBond := preload("res://core/world/mount/horse_bond.gd")
const Foley := preload("res://core/vfx/foley.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const SPOOK_R := 6.0

var _tack_t := 0.0
var _lamp_on := false
var _barding_on := false
var _gloom_was := -1.0
var _mend_acc := 0.0
var spook := 0.0                        ## seconds of the shy left
var _scan := 0.0
var _cd := 0.0


## A rider has just sat down: read the tack at once, start the Gloom's count afresh.
func seated() -> void:
	_tack_t = 0.0
	_gloom_was = -1.0


## Each ridden tick (horse.gd drive). Returns the speed the shy allows (INF: none).
func tick(h: Node3D, p: Player, breed: String, walk: float, trot: float, heft: float, dt: float) -> float:
	_tack_t -= dt
	if _tack_t <= 0.0:
		_tack_t = TickPhase.next(_tack_t, 1.0)
		_lamp_on = HorseBond.has_tack(breed, "lamp")
		_barding_on = HorseBond.has_tack(breed, "barding")
	if _lamp_on:
		if _gloom_was >= 0.0:
			var rise := p.gloom - _gloom_was
			if rise > 0.0 and rise <= maxf(p.gloom_rate_dark, p.gloom_rate_rift) * 3.0 * dt:
				p.gloom = maxf(0.0, p.gloom - rise / 3.0)
		_gloom_was = p.gloom
	if _barding_on and p.wounds > 0.0:
		_mend_acc += 0.6 * dt
		if _mend_acc >= 0.3:
			p.vitals.mend(_mend_acc)
			_mend_acc = 0.0
	spook = maxf(0.0, spook - dt)
	_cd = maxf(0.0, _cd - dt)
	_scan -= dt
	if _scan <= 0.0 and _cd <= 0.0 and float(h.get("speed")) <= trot:
		_scan = TickPhase.next(_scan, 0.25)
		for n in FoeIndex.around(h.get_tree(), h.global_position, SPOOK_R):
			var e := n as Enemy
			if e != null and e.is_alive() and e.visible and e.global_position.distance_squared_to(h.global_position) < SPOOK_R * SPOOK_R:
				shy(h, heft)
				break
	return walk if spook > 0.0 else INF


## It shies now (a foe close, the tide rising): a snort from its head (`heft` lowers it), unless it shied a moment ago.
func shy(h: Node3D, heft: float) -> void:
	if _cd > 0.0:
		return
	spook = 1.5
	_cd = 6.0
	Foley.horse_sfx("snort", h.global_position + (-h.global_basis.z) * 1.2 + Vector3.UP * 1.4, -7.0, pow(heft, -0.3))


## The head's pitch target while it shies (the rig reads a negative graze as the neck raised); 0 when it does not.
func toss() -> float:
	return -0.55 * smoothstep(0.0, 0.25, spook) * (1.0 - smoothstep(1.2, 1.5, spook)) * (0.85 + 0.15 * sin(spook * 19.0))
