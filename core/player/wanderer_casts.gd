extends RefCounted
## The wanderer's casts and staff strikes (CharacterRig calls `tick` every frame while one plays, and
## for a held Ember Lance). Every cast is timed in seconds and built the same way: a short
## anticipation where the skill allows one (the spell itself leaves on the press), a fast stroke led
## from the hips, a held beat, then a settle back while the rig's follow-through springs carry the
## overshoot. Every pose is home by the rig's CAST_LEN (the next spell leaves from the staff head
## wherever it is); the springs carry the settle past it. Hips, spine, head and the free arm all take
## part; the legs answer through the pelvis (the feet stay planted by IK). Impact times match the
## gameplay: a strike connects at 0.13 s (0.21 s the finisher, 0.28 s the heavy, StaffArts.CHAIN),
## the Nova slam lands as its pull detonates (0.35 s). Static; `r` is the CharacterRig, all additive
## on its joints.
## Load by path (no class_name): const Casts := preload("res://core/player/wanderer_casts.gd")


static func tick(r: Variant, dt: float) -> void:
	r._cast_glow = 0.0
	r._strike_k = 0.0
	# Ember Lance held: drawn back to throw, the free hand pointing the line, weight on the back leg
	if r.charge > 0.0:
		var c: float = smoothstep(0.0, 0.3, r.charge)
		r._sh[1].rotation.x -= 0.4 * c
		r._sh[1].rotation.z += 0.3 * c
		r._el[1].rotation.x += 0.3 * c
		r._staff_off.x += 0.6 * c + sin(r._t * 31.0) * 0.012 * r.charge
		r._torso.rotation.y += 0.34 * c
		r._head.rotation.y -= 0.28 * c
		r._sh[0].rotation.x += 1.05 * c
		r._el[0].rotation.x -= 0.25 * c
		r._pelvis.position.y -= 0.035 * c
		r._knee[0].rotation.x -= 0.2 * c
		r._knee[1].rotation.x -= 0.2 * c
	if r._cast_t < 0.0:
		return
	r._cast_t += dt
	if r._cast_t >= r._cast_len:
		r._cast_t = -1.0
		r._cast_k = 0.0
		return
	var t: float = r._cast_t
	match r._cast_kind:
		&"bolt":
			# a flick: a hair of cock-back, the staff snapped out at the target off a hip turn, a recoil
			# as the bolt leaves, held a beat, then drawn back home (alternating a little through a chain)
			var cock := _env(t, 0.0, 0.03, 0.03, 0.07)
			var k := smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.16, 0.42, t))
			var kick := _env(t, 0.06, 0.1, 0.1, 0.26)
			r._cast_k = k
			r._cast_glow = k
			r._sh[1].rotation.x += 0.85 * k - 0.15 * cock
			r._el[1].rotation.x -= 0.55 * k - 0.1 * kick
			r._staff_off.x -= 1.0 * k - 0.22 * kick - 0.15 * cock
			r._pelvis.rotation.y -= (0.09 + 0.03 * r._bolt_side) * k
			r._torso.rotation.y -= (0.2 + 0.06 * r._bolt_side) * k - 0.06 * cock
			r._chest.rotation.y -= 0.1 * k
			r._torso.rotation.x -= 0.08 * k - 0.07 * kick
			r._head.rotation.y += (0.22 + 0.04 * r._bolt_side) * k       # the eyes stay on the target
			r._head.rotation.x += 0.05 * kick
			r._pelvis.position.y -= 0.025 * k
			r._sh[0].rotation.x += 0.3 * k
			r._sh[0].rotation.z -= 0.18 * k
			r._el[0].rotation.x -= 0.2 * k
		&"lance":
			# the throw out of the held draw: the hips fire first, the chest whips round after them, the
			# staff driven forward nearly level with the weight onto the front foot, the free arm flung back
			var hips := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.28, 0.62, t))
			var k := smoothstep(0.02, 0.1, t) * (1.0 - smoothstep(0.3, 0.62, t))
			var kick := _env(t, 0.08, 0.12, 0.12, 0.3)
			r._cast_glow = k
			r._pelvis.rotation.y -= 0.2 * hips
			r._pelvis.position.z -= 0.06 * hips
			r._pelvis.position.y -= 0.07 * hips
			r._torso.rotation.y -= 0.45 * k
			r._chest.rotation.y -= 0.16 * k
			r._torso.rotation.x -= 0.22 * k - 0.08 * kick
			r._head.rotation.y += 0.32 * k
			r._head.rotation.x += 0.06 * k
			r._sh[1].rotation.x += 1.15 * k
			r._el[1].rotation.x -= 0.6 * k
			r._staff_off.x -= 1.2 * k - 0.2 * kick
			r._sh[0].rotation.x -= 0.65 * k
			r._sh[0].rotation.z -= 0.4 * k
			r._el[0].rotation.x += 0.25 * k
		&"nova":
			# a dip, the staff swept up overhead with the body rising onto it, then the butt slammed down
			# as the pull detonates: the knees take the blow, the free arm thrown out, a shudder through
			# the body, a long rise back
			var dip := _env(t, 0.0, 0.08, 0.08, 0.2)
			var raise := smoothstep(0.02, 0.27, t) * (1.0 - smoothstep(0.29, 0.37, t))
			var slam := smoothstep(0.29, 0.37, t) * (1.0 - smoothstep(0.56, 0.9, t))
			var jolt := _env(t, 0.35, 0.37, 0.37, 0.55)
			r._cast_glow = raise * 0.6 + slam
			r._sh[1].rotation.x += 2.3 * raise + 0.7 * slam
			r._el[1].rotation.x -= 0.6 * raise - 0.15 * slam
			r._staff_off.x += 0.3 * raise + 0.12 * slam
			r._sh[0].rotation.x += 1.4 * raise - 0.25 * slam
			r._sh[0].rotation.z -= 0.35 * raise + 0.65 * slam
			r._el[0].rotation.x -= 0.4 * raise
			r._torso.rotation.x += 0.18 * raise - 0.45 * slam + sin(t * 70.0) * 0.03 * jolt
			r._chest.rotation.x += 0.08 * raise - 0.12 * slam
			r._head.rotation.x += 0.25 * raise - 0.1 * slam
			r._pelvis.position.y += 0.04 * raise - 0.19 * slam - 0.035 * dip
			r._pelvis.rotation.x += 0.06 * slam
		&"greet":
			# a slow nod from the shoulders and the lantern hand lifted: hello, not a spell
			var k := smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.5, 0.9, t))
			var nod := _env(t, 0.1, 0.3, 0.36, 0.7)
			r._head.rotation.x -= 0.3 * nod
			r._torso.rotation.x -= 0.08 * nod
			r._chest.rotation.x -= 0.04 * nod
			r._sh[0].rotation.x += 0.55 * k
			r._el[0].rotation.x -= 0.35 * k
			r._head.rotation.y += 0.08 * k
		&"reach":
			# the free hand reaches out to the thing, the body leaning after it, and back
			var k := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.42, 0.7, t))
			r._sh[0].rotation.x += 0.95 * k
			r._el[0].rotation.x -= 0.15 * k
			r._torso.rotation.x -= 0.14 * k
			r._chest.rotation.y += 0.08 * k
			r._head.rotation.x -= 0.16 * k
			r._pelvis.position.y -= 0.03 * k
		&"ward":
			# the lantern drawn in, then lifted high and held, the body arching under it and leaning
			# away for balance, the staff planted out to the side; lowered slowly
			var gather := _env(t, 0.0, 0.07, 0.07, 0.16)
			var k := smoothstep(0.04, 0.28, t) * (1.0 - smoothstep(0.64, 1.0, t))
			r._cast_glow = k * 0.4
			r._sh[0].rotation.x += 2.5 * k - 0.2 * gather
			r._sh[0].rotation.z -= 0.25 * k
			r._el[0].rotation.x -= 0.3 * k - 0.35 * gather
			r._head.rotation.x += 0.35 * k
			r._head.rotation.y += 0.15 * k
			r._torso.rotation.x += 0.12 * k
			r._chest.rotation.x += 0.06 * k
			r._torso.rotation.z += 0.06 * k
			r._sh[1].rotation.z += 0.22 * k
			r._staff_off.z += 0.2 * k
			r._staff_off.x += 0.1 * k
			r._pelvis.position.y -= 0.035 * k
		&"tether":
			# Rift Tether: the staff drawn back over the shoulder, cast out like a line off a hip turn,
			# then hauled back hand over hand, the body sitting back against the pull
			var wind_k := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.14, 0.23, t))
			var throw := smoothstep(0.14, 0.23, t) * (1.0 - smoothstep(0.32, 0.42, t))
			var haul := smoothstep(0.34, 0.47, t) * (1.0 - smoothstep(0.6, 0.75, t))
			var tug := sin(t * 19.0) * 0.5 + 0.5
			r._cast_glow = throw + haul * 0.5
			r._sh[1].rotation.x += 2.0 * wind_k + 1.25 * throw + (0.45 + 0.15 * tug) * haul
			r._el[1].rotation.x += 0.6 * wind_k - 0.55 * throw + 0.9 * haul
			r._staff_off.x += 0.9 * wind_k - 1.05 * throw + 0.35 * haul
			r._pelvis.rotation.y += 0.12 * wind_k - 0.16 * throw
			r._torso.rotation.y += 0.3 * wind_k - 0.38 * throw + 0.15 * haul
			r._chest.rotation.y += 0.08 * wind_k - 0.12 * throw
			r._torso.rotation.x += 0.1 * wind_k - 0.2 * throw + 0.24 * haul
			r._head.rotation.y -= 0.1 * wind_k - 0.15 * throw
			r._sh[0].rotation.x += (0.8 + 0.2 * (1.0 - tug)) * haul + 0.3 * throw
			r._el[0].rotation.x += 0.9 * haul
			r._head.rotation.x += 0.1 * haul
			r._pelvis.position.y -= 0.05 * haul
			r._pelvis.position.z += 0.04 * haul
		&"well":
			# Umbral Well: the staff lifted and driven down upright before the body, the knees taking it;
			# the free hand reaches out over the ground and drags down, then the body rises
			var lift := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.23, 0.32, t))
			var plant := smoothstep(0.23, 0.32, t) * (1.0 - smoothstep(0.66, 0.95, t))
			var pull := smoothstep(0.28, 0.5, t) * (1.0 - smoothstep(0.72, 0.95, t))
			var drag := smoothstep(0.42, 0.75, t)
			r._cast_glow = lift * 0.4 + plant * 0.8
			r._sh[1].rotation.x += 0.9 * lift + 0.55 * plant
			r._el[1].rotation.x -= 0.3 * lift + 0.2 * plant
			r._staff_off.x += -0.15 * lift + 0.12 * plant
			r._sh[0].rotation.x += (1.3 - 0.8 * drag) * pull
			r._sh[0].rotation.z -= 0.25 * pull
			r._el[0].rotation.x -= 0.25 * pull
			r._torso.rotation.x += 0.08 * lift - 0.34 * plant
			r._chest.rotation.x -= 0.08 * plant
			r._head.rotation.x -= 0.32 * plant
			r._pelvis.position.y += 0.03 * lift - 0.14 * plant
			r._pelvis.rotation.x += 0.05 * plant
		&"familiar":
			# Bound Shade: the lantern drawn into the chest, the body curling round it, then held out and
			# up as the wisp leaves it, the head and chest following it away
			var gather := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.24, 0.36, t))
			var release := smoothstep(0.24, 0.4, t) * (1.0 - smoothstep(0.6, 0.85, t))
			r._cast_glow = release * 0.5
			r._sh[0].rotation.x += 0.7 * gather + 1.75 * release
			r._sh[0].rotation.z += 0.35 * gather - 0.15 * release
			r._el[0].rotation.x += 1.2 * gather - 0.1 * release
			r._head.rotation.x -= 0.18 * gather - 0.38 * release
			r._head.rotation.y += 0.22 * release
			r._torso.rotation.x -= 0.12 * gather - 0.08 * release
			r._chest.rotation.x -= 0.06 * gather
			r._torso.rotation.y += 0.18 * release
			r._chest.rotation.y += 0.08 * release
			r._pelvis.position.y -= 0.03 * gather
			r._staff_off.z += 0.1 * release
		&"strike_a", &"strike_b":
			# the staff sweep (connects at 0.13 s): wound across the body, the hips turn first and the
			# chest whips after them, the staff carried past the target, then a settle back to guard;
			# strike_b is the backhand the other way
			var side: float = 1.0 if r._cast_kind == &"strike_a" else -1.0
			var wind_k := _env(t, 0.0, 0.05, 0.05, 0.11)
			var cut := smoothstep(0.05, 0.16, t)
			var hips := smoothstep(0.03, 0.12, t)
			var k := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.2, 0.38, t))
			r._cast_glow = k * 0.6
			var sweep := lerpf(0.8, -0.95, cut) * side
			r._pelvis.rotation.y += lerpf(0.3, -0.38, hips) * side * k
			r._torso.rotation.y += sweep * k
			r._chest.rotation.y += sweep * 0.45 * k
			r._head.rotation.y -= sweep * 0.4 * k
			r._torso.rotation.x -= 0.1 * k
			r._sh[1].rotation.x += (0.95 + 0.3 * wind_k) * k
			r._sh[1].rotation.z += 0.4 * side * (1.0 - cut) * k
			r._el[1].rotation.x -= 0.5 * k
			r._sh[0].rotation.x += 0.45 * k
			r._sh[0].rotation.z -= 0.35 * k
			r._el[0].rotation.x -= 0.3 * k
			r._pelvis.position.y -= 0.05 * k
			r._strike_frame = Basis(Vector3.UP, sweep * 0.6) * Basis(Vector3.BACK, -PI * 0.42 * side)
			r._strike_k = k
		&"strike_c", &"heavy":
			# the finisher (0.21 s) / heavy (0.28 s): the staff swept up overhead, the body rising onto
			# the toes, then brought down two-handed in front, the knees taking the blow; a shudder on
			# contact, a held beat, a long recovery
			var heavy: bool = r._cast_kind == &"heavy"
			var hit_t := 0.277 if heavy else 0.21
			var raise := smoothstep(0.0, hit_t * 0.8, t) * (1.0 - smoothstep(hit_t * 0.8, hit_t, t))
			var slam: float = smoothstep(hit_t * 0.8, hit_t, t) * (1.0 - smoothstep(hit_t + 0.1, r._cast_len, t))
			var jolt := _env(t, hit_t - 0.01, hit_t, hit_t, hit_t + 0.2)
			var big := 1.25 if heavy else 1.0
			r._cast_glow = raise * 0.5 + slam
			r._sh[1].rotation.x += (2.3 * raise + 1.2 * slam) * big
			r._sh[0].rotation.x += (2.0 * raise + 1.1 * slam) * big
			r._el[1].rotation.x -= 0.4 * raise
			r._el[0].rotation.x -= 0.6 * raise + 0.3 * slam
			r._torso.rotation.x += (0.16 * raise - 0.45 * slam) * big + sin(t * 70.0) * 0.035 * jolt
			r._chest.rotation.x += 0.08 * raise - 0.12 * slam * big
			r._head.rotation.x += 0.2 * raise - 0.2 * slam
			r._pelvis.position.y += 0.04 * raise - 0.17 * slam * big
			r._pelvis.rotation.x += 0.06 * slam * big
			r._strike_frame = Basis(Vector3.RIGHT, -1.35 * slam + 0.5 * raise)
			r._strike_k = maxf(raise, slam)
		&"parry":
			# the parry: the staff snapped up across the blow and turned aside, the body braced and
			# rocked back by the impact, then down again
			var k := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.18, 0.42, t))
			var jolt := _env(t, 0.05, 0.08, 0.08, 0.24)
			r._cast_glow = k
			r._sh[1].rotation.x += 1.3 * k
			r._sh[0].rotation.x += 1.2 * k
			r._el[1].rotation.x -= 0.6 * k
			r._el[0].rotation.x -= 0.7 * k
			r._pelvis.rotation.y -= 0.12 * k
			r._torso.rotation.y -= 0.3 * k
			r._torso.rotation.x -= 0.1 * k - 0.12 * jolt
			r._head.rotation.x -= 0.08 * k - 0.1 * jolt
			r._pelvis.position.y -= 0.05 * k
			r._pelvis.position.z += 0.03 * jolt
			r._strike_frame = Basis(Vector3.BACK, -PI * 0.5) * Basis(Vector3.UP, 0.4)
			r._strike_k = k
		&"step":
			# the rift step: thrown forward low, arms and staff trailing, then up again with a rebound
			var k := smoothstep(0.0, 0.066, t) * (1.0 - smoothstep(0.165, 0.55, t))
			r._cast_glow = k * 0.5
			r._torso.rotation.x -= 0.5 * k
			r._chest.rotation.x -= 0.1 * k
			r._head.rotation.x += 0.35 * k
			r._sh[0].rotation.x -= 0.8 * k
			r._sh[0].rotation.z -= 0.2 * k
			r._sh[1].rotation.x -= 0.65 * k
			r._staff_off.x += 0.9 * k
			r._pelvis.position.y -= 0.1 * k


## smoothstep in, smoothstep out, in seconds: 0 before a0, 1 from a1 to r0, 0 after r1.
static func _env(t: float, a0: float, a1: float, r0: float, r1: float) -> float:
	return smoothstep(a0, a1, t) * (1.0 - smoothstep(r0, r1, t))
