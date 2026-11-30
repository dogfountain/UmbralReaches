extends RefCounted
## A watchman's swordplay and his fall, split out of villager.gd (30 Nov, NPC-14: the Kindled Watch fought with the
## woodcutter's chop, the axe raised over the head and brought down at the foe's feet, and "fell" by kneeling at prayer with
## the hands clasped). Procedural poses on the villager rig, as villager_forge.gd: no clip exists for either (a real cut and
## parry set, a hit-react and a fall to the ground, would be Blender work: see fix2_l2_life.md). Static; `v` is the Villager
## (its rig, `act_t`, `_t`, `_m()` world to model space, the village's anchors).
##   fence   the guard (blade at the foe's chest, the left fist out for balance), then each SWING cycle a cut: a forehand
##           cut down across the body, every other cycle a thrust with a step in. The blow lands at HIT of the cycle (watch.gd
##           strikes the foe on that beat), the body turning and stepping into it.
##   downed  beaten to one knee: the sword planted point-down at his side and leaned on, the left hand on the ground, the
##           head hung, the back heaving.
const Rig := preload("res://core/life/village/villager_rig.gd")
const B_SPINE := 1
const B_CHEST := 2
const SWING := 1.7               ## seconds a cycle (watch.gd's SWING)
const HIT := 0.62                ## where in the cycle the blow lands (watch.gd)


static func fence(v: Variant, k: float) -> void:
	var r: Variant = v.rig
	var at: float = v.act_t
	var cyc := fposmod(at, SWING) / SWING
	var thrust := int(at / SWING) % 2 == 1
	var foe: Vector3 = v._m(v.village.anchor("@block_" + String(v.id)))
	if not foe.is_finite():
		foe = Vector3(0.0, 1.1, -1.4) * k
	var reach: float = ((r.tips[0] as Vector3) - (r.grip[0] as Vector3)).length()
	var guard_g := Vector3(0.16, 1.02, -0.34) * k
	var guard_d := ((foe - guard_g).normalized() + Vector3(0.0, 0.45, 0.0)).normalized()
	var g := guard_g
	var d := guard_d
	var wind := 0.0                  # 0..1 into the wind-up
	var strike := 0.0                # 0..1 the blow and its follow-through
	if thrust:
		# drawn back to the hip, then driven straight at the foe with a step in
		var back_g := Vector3(0.2, 1.0, -0.08) * k
		var out_g := foe - (foe - guard_g).normalized() * reach * 0.9
		out_g.y = clampf(out_g.y, 0.9 * k, 1.3 * k)
		var out_d := (foe - out_g).normalized()
		if cyc < 0.45:
			wind = 0.0
		elif cyc < 0.56:
			wind = smoothstep(0.45, 0.56, cyc)
			g = guard_g.lerp(back_g, wind)
			d = guard_d.slerp(out_d, wind * 0.5)
		elif cyc < HIT:
			var e := pow((cyc - 0.56) / (HIT - 0.56), 1.6)
			g = back_g.lerp(out_g, e)
			d = guard_d.slerp(out_d, 0.5 + 0.5 * e)
			strike = e
		elif cyc < 0.85:
			g = out_g
			d = out_d
			strike = 1.0 - smoothstep(0.7, 0.85, cyc)
		else:
			var e2 := smoothstep(0.85, 1.0, cyc)
			g = out_g.lerp(guard_g, e2)
			d = out_d.slerp(guard_d, e2)
		v._shift_z = -0.2 * k * strike
	else:
		# raised high over the right shoulder, cut down across the body to the left hip
		var high_g := Vector3(0.24, 1.5, -0.06) * k
		var high_d := Vector3(-0.25, 0.75, 0.6).normalized()
		var low_g := Vector3(-0.14, 0.86, -0.42) * k
		var low_d := Vector3(-0.6, -0.55, -0.58).normalized()
		if cyc < 0.3:
			pass                         # the guard: the blade's point on him
		elif cyc < 0.55:
			wind = smoothstep(0.3, 0.55, cyc)
			g = guard_g.lerp(high_g, wind)
			d = guard_d.slerp(high_d, wind)
		elif cyc < HIT:
			var e3 := pow((cyc - 0.55) / (HIT - 0.55), 2.0)
			g = high_g.lerp(low_g, e3)
			d = high_d.slerp(low_d, e3)
			wind = 1.0 - e3
			strike = e3
		elif cyc < 0.8:
			g = low_g
			d = low_d
			strike = 1.0 - smoothstep(0.7, 0.8, cyc)
		else:
			var e4 := smoothstep(0.8, 1.0, cyc)
			g = low_g.lerp(guard_g, e4)
			d = low_d.slerp(guard_d, e4)
		v._shift_z = -0.08 * k * strike
	# the guard is never still: the point weaves a little and the weight rocks on the balls of the feet
	var t: float = v._t
	if wind == 0.0 and strike == 0.0:
		g += Vector3(0.03 * sin(t * 2.3), 0.025 * sin(t * 3.1), 0.03 * sin(t * 1.7)) * k
	var u := Vector3.UP.slide(d).normalized() if absf(d.y) < 0.95 else Vector3(0.0, 0.0, -1.0)
	# the body: turned away on the wind-up (the right shoulder back), into the blow on the cut, a crouch throughout
	var twist := 0.35 * wind - 0.4 * strike
	r.q(B_SPINE, Quaternion(Vector3.UP, twist * 0.5) * Quaternion(Vector3.RIGHT, -0.1 - 0.12 * strike))
	r.q(B_CHEST, Quaternion(Vector3.UP, twist * 0.6) * Quaternion(Vector3.RIGHT, 0.05 * wind - 0.08 * strike))
	v._dip = -(0.03 + 0.025 * strike) * k
	r.hold(0, g, d, u, Vector3(0.9, -0.3, 0.3))
	r.arm_to("l", Vector3(-0.26 - 0.06 * strike, 1.0 + 0.08 * wind, -0.16 + 0.1 * strike) * k, Vector3(-0.9, -0.4, 0.2), null)


## Beaten down (returns the rig's drop, as _pose_kneel): one knee, the sword planted and leaned on, the head hung.
static func downed(v: Variant, k: float) -> float:
	var r: Variant = v.rig
	var off: float = v._pose_kneel(k)
	var ground: float = -off / Rig.SCALE
	var t: float = v._t
	var heave := sin(t * 2.4)                                  # winded: quick, deep breaths
	r.q(B_SPINE, Quaternion(Vector3.RIGHT, -0.32 - 0.05 * heave) * Quaternion(Vector3.FORWARD, -0.08))
	r.q(B_CHEST, Quaternion(Vector3.RIGHT, -0.12 - 0.04 * heave))
	var reach: float = ((r.tips[0] as Vector3) - (r.grip[0] as Vector3)).length()
	var tip := Vector3(0.34, ground + 0.02, -0.32) * Vector3(k, 1.0, k)
	var down := Vector3(0.05, -1.0, -0.1).normalized()
	r.hold(0, tip - down * reach, down, Vector3(0.0, 0.0, -1.0), Vector3(0.9, -0.2, 0.3))
	r.arm_to("l", Vector3(-0.24, ground + 0.06, -0.3) * Vector3(k, 1.0, k), Vector3(-0.8, -0.2, 0.4), null)
	return off
