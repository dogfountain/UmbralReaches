extends RefCounted
## Six more things a villager does when standing about, added to the four of villager_idle.gd so that a market
## square is never a row of the same four gestures: scratching the back of the neck, shading the eyes to peer out into
## the dark, hands on the hips with a look round, a yawn behind the hand, blowing into cupped hands against the cold,
## and tapping a foot while glancing at the sky. Each is a pose blended in and out by `env` (0 .. 1, the gesture's
## envelope), only ever using a hand that is free. Static; `v` is the Villager; returns the head pitch to add.
## Also `greet`: a villager who has been spoken to or passed by the wanderer lifts a hand (called by villager_idle).
const B_SPINE := 1
const B_CHEST := 2
const B_ARM_R := 5
const B_THIGH_R := 11
const B_SHIN_R := 12
const B_THIGH_L := 13
const B_SHIN_L := 14

const KINDS := 11
const POLE_R_F := Vector3(0.9, -0.6, 0.2)
const POLE_L_F := Vector3(-0.9, -0.6, 0.2)                         ## kinds 4 .. 9 of villager_idle.stand


static func gesture(v: Variant, kind: int, env: float, k: float, free_r: bool, free_l: bool) -> float:
	var r: Variant = v.rig
	var t: float = v._t
	var side := "r" if free_r else "l"
	var sx := 1.0 if free_r else -1.0
	var pole := Vector3(0.9 * sx, -0.5, 0.3)
	var rest := Vector3(0.22 * sx, 0.86, -0.02)
	var head := 0.0
	match kind:
		4:   # scratching the back of the neck: the hand goes up behind the head and rubs
			if env > 0.003 and (free_r or free_l):
				var tgt := Vector3(0.06 * sx, 1.36, 0.1 + 0.03 * sin(t * 9.0))
				r.arm_to(side, at(r, rest.lerp(tgt, env), k), Vector3(0.9 * sx, -0.2, 0.7), null)
			head = 0.22 * env
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.FORWARD, 0.06 * env * sx))
		5:   # shading the eyes: a flat hand at the brow, the head up and slowly turning, peering into the dark
			if env > 0.003 and (free_r or free_l):
				var tgt5 := Vector3(0.08 * sx, 1.4, -0.2)
				r.arm_to(side, at(r, rest.lerp(tgt5, env), k), Vector3(0.7 * sx, -0.4, 0.2), null)
			head = -0.1 * env
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.UP, 0.5 * env * sin(t * 0.7)))
		6:   # hands on the hips, the chest turning to look round at the dark
			if env > 0.003 and free_r:
				r.arm_to("r", at(r, rest.lerp(Vector3(0.27, 1.0, -0.04), env), k), Vector3(1.0, -0.2, 0.0), null)
			if env > 0.003 and free_l:
				r.arm_to("l", at(r, Vector3(-rest.x, rest.y, rest.z).lerp(Vector3(-0.27, 1.0, -0.04), env), k), Vector3(-1.0, -0.2, 0.0), null)
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.UP, 0.55 * env * sin(t * 0.9)))
			r.q(B_SPINE, (r.get_q(B_SPINE) as Quaternion) * Quaternion(Vector3.RIGHT, 0.08 * env))
			head = -0.08 * env
		7:   # a yawn: the head thrown back, the back arched, a hand to the mouth at the top of it
			var yaw := smoothstep(0.0, 1.0, clampf(env, 0.0, 1.0))      # (was sin(env * PI): 0 on the plateau, so the yawn came and went in the gesture's two edges)
			if env > 0.003 and (free_r or free_l):
				r.arm_to(side, at(r, rest.lerp(Vector3(0.03 * sx, 1.3, -0.2), yaw), k), Vector3(0.8 * sx, -0.5, 0.3), null)
			r.q(B_SPINE, (r.get_q(B_SPINE) as Quaternion) * Quaternion(Vector3.RIGHT, 0.2 * yaw))
			head = -0.5 * yaw
		8:   # blowing into cupped hands: both up at the mouth, the shoulders hunched, a little shudder
			if env > 0.003 and free_r and free_l:
				var puff := 0.02 * sin(t * 4.0)
				r.arm_to("r", at(r, rest.lerp(Vector3(0.04, 1.3 + puff, -0.2), env), k), Vector3(0.9, -0.6, 0.2), null)
				r.arm_to("l", at(r, Vector3(-rest.x, rest.y, rest.z).lerp(Vector3(-0.04, 1.3 + puff, -0.2), env), k), Vector3(-0.9, -0.6, 0.2), null)
			r.q(B_SPINE, (r.get_q(B_SPINE) as Quaternion) * Quaternion(Vector3.RIGHT, -0.14 * env) * Quaternion(Vector3.FORWARD, 0.03 * sin(t * 13.0) * env))
			head = 0.3 * env
		10:  # wiping the hands on the apron or the coat front, a look down at them
			if env > 0.003 and (free_r and free_l):
				var wipe := sin(t * 9.0) * 0.04
				r.arm_to("r", at(r, rest.lerp(Vector3(0.1 + wipe, 0.95, -0.17), env), k), POLE_R_F, null)
				r.arm_to("l", at(r, Vector3(-rest.x, rest.y, rest.z).lerp(Vector3(-0.1 - wipe, 0.95, -0.17), env), k), POLE_L_F, null)
			r.q(B_SPINE, (r.get_q(B_SPINE) as Quaternion) * Quaternion(Vector3.RIGHT, -0.08 * env))
			head = 0.3 * env
		11:  # rolling the neck: the head round in a slow arc, a hand to the nape
			if env > 0.003 and (free_r or free_l):
				r.arm_to(side, at(r, rest.lerp(Vector3(0.07 * sx, 1.34, 0.09), env), k), Vector3(0.9 * sx, -0.2, 0.6), null)
			head = 0.15 * env * sin(t * 2.4)
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.FORWARD, 0.07 * env * sin(t * 2.4)))
		12:  # holding the hands up to look at them (a callus, a splinter), turning them over
			if env > 0.003 and (free_r and free_l):
				var turn := sin(t * 1.3) * 0.05
				r.arm_to("r", at(r, rest.lerp(Vector3(0.08 + turn, 1.15, -0.3), env), k), POLE_R_F, null)
				r.arm_to("l", at(r, Vector3(-rest.x, rest.y, rest.z).lerp(Vector3(-0.08 - turn, 1.15, -0.3), env), k), POLE_L_F, null)
			head = 0.35 * env
		13:  # a hand to the hat or hood: settling it, a tug at the brim
			if env > 0.003 and (free_r or free_l):
				var tug := sin(t * 7.0) * 0.015 * smoothstep(0.4, 0.6, env)
				r.arm_to(side, at(r, rest.lerp(Vector3(0.1 * sx, 1.46 + tug, -0.07), env), k), Vector3(0.9 * sx, 0.1, 0.4), null)
			head = -0.05 * env
		14:  # leaning to listen: the head tilted, a hand cupped behind the ear
			if env > 0.003 and (free_r or free_l):
				r.arm_to(side, at(r, rest.lerp(Vector3(0.16 * sx, 1.33, -0.05), env), k), Vector3(1.0 * sx, 0.0, 0.5), null)
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.FORWARD, 0.1 * env * sx) * Quaternion(Vector3.UP, 0.25 * env * sx))
			head = 0.05 * env
		_:   # tapping a foot, glancing up at the sky and down again
			var tap := pow(maxf(0.0, sin(t * 5.5)), 3.0) * env
			r.q(B_THIGH_R, (r.get_q(B_THIGH_R) as Quaternion) * Quaternion(Vector3.RIGHT, 0.32 * tap))
			r.q(B_SHIN_R, (r.get_q(B_SHIN_R) as Quaternion) * Quaternion(Vector3.RIGHT, -0.5 * tap))
			head = -0.3 * env * sin(t * 0.8)
			r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.FORWARD, 0.04 * env * sin(t * 2.75)))
	return head



## A target of the old rig's proportions (metres at k = 1: hips 0.8, shoulders 1.205 and 0.17 apart, head centre 1.4) put on
## this rig's own body. The authored bodies are not the old rig's height (a woman's shoulders stand 0.1 m lower, a child's 0.4):
## the hips', the shoulders' and the head centre's heights are three anchors the height is laid between, the shoulders' width
## scales the sideways. (10 Dec: grisel's hand on her hip, and a hand to a hat, were 0.1-0.3 m out in the air.)
static func at(r: Variant, p: Vector3, k: float) -> Vector3:
	if r.body == &"":
		return p * k
	var hs := float(r.hs)
	var neck := 1.3 * k - (0.04 if String(r.cfg.get("age", "")) == "child" else 0.0)
	var old := [0.0, 0.8 * k, 1.205 * k, neck + 0.098 * hs]
	var hips := float((r.rests[B_SPINE] as Vector3).y)
	var sh: Vector3 = r.rests[B_ARM_R]
	var nw := [0.0, hips, sh.y, float((r.hc as Vector3).y)]
	var y := p.y * k
	var i := 0 if y < float(old[1]) else (1 if y < float(old[2]) else 2)
	var ny := float(nw[i]) + (y - float(old[i])) * (float(nw[i + 1]) - float(nw[i])) / (float(old[i + 1]) - float(old[i]))
	return Vector3(p.x * k * sh.x / ((0.17 if String(r.cfg.get("sex", "m")) == "f" else 0.185) * k), ny, p.z * k)


# --- the wave -------------------------------------------------------------------------------------
# A villager standing about lifts a hand to the wanderer when he comes near in front of them: readier the better the
# village regards him (the restorations it has recorded: 0 of 6 waves a third of the time, all six nearly always).
# One wave a minute at most per person. Eased in and out; any hand that is free.
const VillageState := preload("res://core/life/village/village_state.gd")
const WAVE_LEN := 2.4
static var _wave_at := {}                 ## villager id -> [clock the wave began (-100: none), clock it may begin again]
static var _regard := 0.0
static var _regard_ms := -100000


## The night is torn down: the times are its villagers' own clocks, which begin again with the next one's (nobody waved until
## the new clock had passed the old).
static func release() -> void:
	_wave_at.clear()


static func wave(v: Variant, k: float, free_r: bool, free_l: bool, w := 1.0) -> void:
	if not (free_r or free_l) or v.speaking or v.attend != null or "wave_cd" in v:     # (the folk wave by their own overlay)
		return
	var now: float = v._t
	var st: Array = _wave_at.get(v.id, [-100.0, 0.0])
	var u := (now - float(st[0])) / WAVE_LEN
	if u >= 1.0:
		# not waving: maybe begin (tested a few times a second, not every frame)
		if now < float(st[1]) or fposmod(now * 4.0, 1.0) > 0.3:
			return
		var pp: Vector3 = v._player_pos()
		if pp == Vector3.INF:
			return
		var me: Vector3 = (v as Node3D).global_position
		var d := me.distance_to(pp)
		if d < 2.2 or d > 9.0 or (pp - me).normalized().dot(-(v as Node3D).global_basis.z) < 0.25:
			return
		if Time.get_ticks_msec() - _regard_ms > 5000:
			_regard_ms = Time.get_ticks_msec()
			_regard = clampf(float((VillageState.data().restored as Dictionary).size()) / 6.0, 0.0, 1.0)
		if randf() > 0.3 + 0.65 * _regard:
			_wave_at[v.id] = [-100.0, now + 25.0]
			return
		st = [now, now + 60.0 + randf() * 40.0]
		_wave_at[v.id] = st
		u = 0.0
	var e := smoothstep(0.0, 0.2, u) * smoothstep(1.0, 0.8, u) * w
	if e <= 0.001:
		return
	var r: Variant = v.rig
	var side := "r" if free_r else "l"
	var sx := 1.0 if free_r else -1.0
	var hang := Vector3(0.22 * sx, 0.86, -0.02)
	var up := Vector3((0.3 + 0.07 * sin(now * 9.0)) * sx, 1.66, -0.1)
	r.arm_to(side, at(r, hang.lerp(up, e), k), Vector3(0.9 * sx, 0.2, 0.2), null)
	r.q(B_CHEST, (r.get_q(B_CHEST) as Quaternion) * Quaternion(Vector3.UP, -0.2 * sx * e))
