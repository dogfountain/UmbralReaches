class_name ImpactFeel
extends RefCounted
## The weight of a blow, in one place (r38 combat feel, docs/world_aaa/combat_feel.md). Every landed blow and
## every wound the wanderer takes comes here with a strength 0..1 and the direction it travelled:
##   hit-stop    an EASED slow-down of the world (TimeSlow.request_eased: a sine bell, 2-3 frames for a light
##               blow, 6-8 for a heavy one, longer for a finisher). Never a freeze, never a step in or out.
##               One request per blow however many foes it struck: a sweep through five is one deeper-less dip.
##   camera      PlayerCamera.kick_dir: a pitch and roll spring along the blow's direction, plus the old shake.
##   rumble      Input.start_joy_vibration on every pad when the last input came from one.
## Settings.impact_scale (0 off .. 1.5) scales the depth and the kick; Settings.rumble scales the motors.
## Gameplay numbers (damage, poise, timings) are untouched: this is feel only.

const LIGHT := 0.25         ## strengths the callers use
const FINISHER := 0.6
const HEAVY := 0.85


## A blow the wanderer landed. `dir`: the way it travelled (world, flat is fine). `foes`: how many it struck.
static func blow(p: Player, strength: float, dir: Vector3, foes := 1, finisher := false) -> void:
	if p == null or not p.is_inside_tree():
		return
	var k: float = Settings.impact_scale
	if k <= 0.0:
		return
	var s := clampf(strength, 0.0, 1.0)
	var sec := lerpf(0.05, 0.15, s) * (1.3 if finisher else 1.0)
	var depth := lerpf(0.45, 0.08, s)
	depth = lerpf(depth, 1.0, clampf(float(foes - 1) * 0.18, 0.0, 0.5))     # a sweep through many drags, it does not freeze N times
	depth = lerpf(1.0, depth, minf(k, 1.0))
	TimeSlow.request_eased(p.get_tree(), depth, sec)
	p.camera_ctl.kick_dir(s * k, dir)
	rumble(0.15 + 0.4 * s, 0.1 + 0.8 * s, 0.05 + 0.12 * s)


## A wound the wanderer took from `from_pos` (Vector3.INF: from nowhere in particular). `amount` is hp lost.
static func wound(p: Player, amount: float, from_pos := Vector3.INF) -> void:
	if p == null or not p.is_inside_tree():
		return
	var s := clampf(amount / 30.0, 0.25, 1.0)
	var dir := Vector3.ZERO
	if from_pos != Vector3.INF:
		dir = p.global_position - from_pos
		dir.y = 0.0
	p.camera_ctl.kick_dir(s * Settings.impact_scale, dir)
	rumble(0.3 + 0.4 * s, 0.4 + 0.6 * s, 0.1 + 0.2 * s)


## A parried or guarded blow: a sharp, short, bright clash. `strength` 0..1.
static func clash(p: Player, strength: float, dir: Vector3) -> void:
	if p == null or not p.is_inside_tree():
		return
	p.camera_ctl.kick_dir(clampf(strength, 0.0, 1.0) * Settings.impact_scale, dir)
	rumble(0.5, 0.2 + 0.4 * strength, 0.07)


## Controller vibration on every connected pad; nothing when the last input was keys or the setting is off.
static func rumble(weak: float, strong: float, sec: float) -> void:
	var r: float = Settings.rumble
	if r <= 0.0 or not Settings.using_pad:
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak * r, 0.0, 1.0), clampf(strong * r, 0.0, 1.0), sec)
