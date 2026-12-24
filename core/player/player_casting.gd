class_name PlayerCasting
extends Node
## Bolts and aim assist, charge effects, the aim ring, nova effects and the animation hand-off.
## Part of Player (core/player/player.gd): Player owns this node and keeps its public surface;
## the state lives on Player unless declared here.

var player: Player

const CastFx := preload("res://core/vfx/cast_fx.gd")
const BOLT := preload("res://core/player/magic_bolt.tscn")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

var _charge_was_full := false
var _over_pulsed := false               ## the overcharge peak has rung once
const OVER_PEAK := 0.15                 ## seconds past full when the auto-fire peak shows
var _charge_c := 0.0                    ## the SkillBook's charge (physics tick); drawn per frame


func _init(p: Player) -> void:
	player = p
	_late = PhysLate.new(p)


var _late: PhysLate                      ## the Lance's landing ring is placed every rendered frame: its ray from the latest tick


# --- Animation ---------------------------------------------------------------

func _animate(delta: float, horiz: Vector3) -> void:
	# casting / locked on: square up or twist the chest toward the aim; otherwise face the run
	# (quick to turn from a walk, a wider sweep at a sprint; the body leans into it, see the rig)
	if player.targeting.swinging(delta):
		pass
	elif player._roll_t < 0.0 and player._vault_t < 0.0 and not player._hang and player._climb_t < 0.0:
		player.targeting._facing(delta, horiz if player._steep_k < 0.5 else Vector3(player._steep_n.x, 0.0, player._steep_n.z), player._sprint_held)
	if player._crawl:
		player._slide_blend = move_toward(player._slide_blend, 1.0, delta * 6.0)    # crawling out from under: the low pose
	elif not player._sliding:
		player._slide_blend = move_toward(player._slide_blend, 0.0, delta * 6.0)
	player._visual.slide = player._slide_blend
	if player._sliding:
		player._visual.rotation.y = lerp_angle(player._visual.rotation.y, atan2(-player._slide_dir.x, -player._slide_dir.z), 1.0 - exp(-12.0 * delta))
	_look_tick(delta)
	player._visual.animate(player.velocity, player._grounded, delta)
	player._last_pos = player.global_position


## What his head turns to: the locked foe, the nearest one in front, else where the view looks. (The saddle's tick asks too.)
func _look_tick(delta: float) -> void:
	player._look_t -= delta
	if player._look_t <= 0.0:
		player._look_t = 0.2
		player._look_foe = player.targeting._nearest_foe()
	if is_instance_valid(player._lock):
		player._visual.look_at_point = player._lock.global_position + Vector3.UP * (player._lock.hp_bar_y * 0.6)
	elif player._look_foe and is_instance_valid(player._look_foe) and player._look_foe.is_alive():
		player._visual.look_at_point = player._look_foe.global_position + Vector3.UP * (player._look_foe.hp_bar_y * 0.6)
	elif player._cam:
		player._visual.look_at_point = player._cam.global_position - player._cam.global_basis.z * 30.0
	player._visual.look_idle = not is_instance_valid(player._lock) and not (is_instance_valid(player._look_foe) and player._look_foe.is_alive())


func _on_skill_cast(id: StringName) -> void:
	player._visual.cast_pose(id)


## Spawn one staff bolt toward the crosshair. cfg keys (all optional): heavy, dmg, blast, speed,
## marks (Umbral Marks per hit), pierce. Skills call this; it owns aim, pooling and the gesture.

func fire_bolt(cfg: Dictionary) -> MagicBolt:
	if player._hollowing or player._visual == null:
		return null
	var host := player.get_tree().current_scene
	if host == null:
		return null
	var heavy := bool(cfg.get("heavy", false))
	var pool := player.get_tree().get_first_node_in_group("bolt_pool") as BoltPool
	var bolt: MagicBolt
	if pool:
		bolt = pool.take(0 if heavy else BoltPool.HEAVY_KEEP)
		if bolt == null:
			return null                               # the pool is at its live cap: nothing sounds, shows or is spent
	else:
		bolt = BOLT.instantiate() as MagicBolt
		host.add_child(bolt)
	# the staff's own voice: a lash for the empowered 3rd bolt; the Lance plays its throw below;
	# cfg.sound overrides (a staff core's own cast sound)
	var lash_voice := bool(cfg.get("empower", false)) and not heavy and not cfg.has("sound")
	var voice := "" if heavy or lash_voice else "bolt"
	player._visual.cast(String(cfg.get("sound", voice)))
	if lash_voice:
		StaffSfx.play("lash", player._visual.muzzle(), -1.0)      # the third bolt is its own attack before it lands
	var muzzle := _this_side(player._visual.muzzle())
	var aim := _combat_aim(muzzle)
	if cfg.has("dir"):
		aim = (cfg.dir as Vector3).normalized()      # r36: a fanned throw (the Slag Heart's Scatter)
	var up := Vector3.UP
	if absf(aim.dot(up)) > 0.95:
		up = Vector3.RIGHT
	bolt.transform = Transform3D(Basis.looking_at(aim, up), _this_side(muzzle + aim * 0.28))
	bolt.direction = aim
	bolt.arm_with(cfg)
	bolt.add_collision_exception_with(player)
	# r33 combat: a Lance spends Resonance (SkillBook.cast_power) and scars; a Rift Bolt builds it
	if heavy:
		bolt.hit_dmg *= player._book.cast_power
		bolt.scar = 2 if player._book.cast_spent >= 3 else 1
	else:
		bolt.resonant = 2 if bool(cfg.get("empower", false)) else 1
	# the staff head as the shot leaves it (real-FX kit): the Lance a white flash, a cone of streaks, a puff of lit smoke; a bolt a
	# small flash and a few streaks (the Lash a bigger one)
	if heavy:
		LanceFx.muzzle(muzzle, aim)
	else:
		BoltFx.muzzle(muzzle, aim, bool(cfg.get("empower", false)), bolt.fx_element())
	if heavy:
		StaffSfx.play("lance_fire", muzzle, -1.0)
		StaffSfx.play("swish", muzzle, -6.0)
	return bolt


## `p`, or just short of the wall between his chest and it: thrown out at arm's length the staff head is a metre ahead of him, past any
## wall or door he stands against, and the bolt was born on its far side (and the assist looked for foes from there).
func _this_side(p: Vector3) -> Vector3:
	var chest := player.global_position + Vector3.UP * (1.2 * Player.BODY_SCALE)
	var hit := player.locomotion._ray(chest, p)
	return p if hit.is_empty() else (hit.position as Vector3).move_toward(chest, 0.2)


## Soft aim assist: if an enemy's chest is within ~6 degrees of the aim and in clear sight, aim
## at it. Narrow on purpose -- it fixes near misses, it does not pick targets for you.

func _assist(muzzle: Vector3, aim: Vector3) -> Vector3:
	var best := aim
	var best_dot := -1.0
	var space := Phys.space(player)
	# which foe the cone takes is judged from the shoulder, not the staff head: mid-swing the head is up to a metre off
	# (up from a heavy, out from a guard), and from there a foe 1.5 m away read 55 deg off and was passed over (the
	# point-blank bolt flew wide under load, 24 Nov). The shot itself still leaves the head, straight for the foe.
	var eye := player.global_position + Vector3.UP * (1.4 * Player.BODY_SCALE)
	for node in FoeIndex.around(player.get_tree(), eye, Player.ASSIST_RANGE + 1.0):     # (L-12, 30 Nov: not every foe in the night per bolt)
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var chest := e.global_position + Vector3.UP * (e.hp_bar_y * 0.55)
		var to := chest - eye
		var d := to.length()
		if d < 0.3 or d > Player.ASSIST_RANGE or chest.distance_to(muzzle) < 0.3:
			continue
		var dir := to / d
		# r31: up close the over-the-shoulder crosshair and the staff disagree by tens of degrees, so
		# the cone widens with nearness (~35 deg at 1 m) and narrows back to ~6 deg by 9 m. The pick is
		# by margin inside each foe's own cone, so a near foe off-centre does not steal from a far one
		# dead on the crosshair.
		var cone := lerpf(Player.CLOSE_ASSIST_COS, Player.ASSIST_COS, clampf((d - 1.0) / 8.0, 0.0, 1.0))
		var dt := dir.dot(aim)
		var flat_aim := Vector2(aim.x, aim.z).normalized()
		if d < 4.0:
			dt = maxf(dt, Vector2(dir.x, dir.z).normalized().dot(flat_aim))   # a squat foe under the crosshair
		if dt - cone <= best_dot or dt < cone:
			continue
		var aim_at := chest
		var q := PhysicsRayQueryParameters3D.create(muzzle, chest, Layers.WORLD, [player.get_rid()])
		if space and not space.intersect_ray(q).is_empty():
			# a low foe behind a lip of ground: its back is often clear when its chest is not
			var top := _clear_point(e, muzzle)
			if top == Vector3.INF:
				continue
			aim_at = top
			dir = (top - muzzle).normalized()
			dt = dir.dot(aim)
			if dt < cone or dt - cone <= best_dot:
				continue
		best_dot = dt - cone
		best = (aim_at - muzzle).normalized()
	return best


## A point on a low foe that the muzzle can see when its chest is hidden by a lip of ground: the
## top of its body (the bolt's own hurt sphere is 0.32 m wide, so a hair high still lands). INF if none.
func _clear_point(e: Enemy, muzzle: Vector3) -> Vector3:
	for f: float in [0.8, 1.0]:
		var pt := e.global_position + Vector3.UP * (e.hp_bar_y * f)
		if pt.distance_to(muzzle) > 0.2 and player.locomotion._ray(muzzle, pt).is_empty():
			return pt
	return Vector3.INF


## r31: where a bolt goes. Locked on, straight at the target's chest (in sight); otherwise the
## crosshair, nudged by the assist.

func _combat_aim(muzzle: Vector3) -> Vector3:
	var lk := player.targeting.lock_target()
	if lk and lk.is_alive():
		var chest := lk.global_position + Vector3.UP * (lk.hp_bar_y * 0.55)
		var to := chest - muzzle
		if to.length() > 0.2 and to.length() < Player.LOCK_AIM_RANGE and player.locomotion._ray(muzzle, chest).is_empty():
			return to.normalized()
		if to.length() > 0.2 and to.length() < Player.LOCK_AIM_RANGE:
			var top := _clear_point(lk, muzzle)
			if top != Vector3.INF:
				return (top - muzzle).normalized()
	return _assist(muzzle, _aim_from(muzzle))


func _aim_from(muzzle: Vector3) -> Vector3:
	var look := player.targeting._look_target()
	var cam_fwd := -player._cam.global_transform.basis.z.normalized()
	var aim := look - muzzle
	if aim.length_squared() < 0.04 or aim.normalized().dot(cam_fwd) < 0.12:
		return cam_fwd
	return aim.normalized()


## Called by the SkillBook on its physics tick. The ember orb, its light, the particles and the
## Lance's landing ring are PLACED every rendered frame (_frame_fx) at the staff head as it is drawn:
## placed here they stepped at 60 Hz against the interpolated staff (r29).

func set_charge_glow(c: float) -> void:
	if player._visual:
		player._visual.charge = c
	_charge_c = c
	_ring_lock = _lock_point() if c > 0.0 else Vector3.INF
	if c <= 0.0 and player._aim_ring:
		player._aim_ring.visible = false
	if player._charge_fx == null:
		return
	var on := c > 0.0
	if on != player._charge_fx.emitting:
		if on:
			player._charge_fx.global_position = _muzzle_drawn()
		player._charge_fx.emitting = on
		if on:
			Sfx.loop_on(player._charge_sfx, -7.0, 0.12)
		else:
			Sfx.loop_off(player._charge_sfx, 0.14)
			_charge_was_full = false
			_over_pulsed = false
	if not on:
		_charge_vis(0.0)
	if on:
		player._charge_fx.amount_ratio = 0.35 + 0.65 * c
		player._charge_sfx.pitch_scale = 0.8 + 0.5 * c
		if c >= 1.0 and not _charge_was_full:
			_charge_was_full = true      # full charge: a flash and a ring snap tell you it will pierce
			LanceFx.snap(player._visual.muzzle(), false)
		elif c >= 1.0 and not _over_pulsed and player._book != null and player._book.overcharge() >= OVER_PEAK:
			_over_pulsed = true          # a held lance is about to throw itself: one more snap, the peak
			LanceFx.snap(player._visual.muzzle(), true)


## Where a locked throw goes now (the target's chest, or the top of it when the chest is hidden), INF when not locked
## or out of reach or sight: _combat_aim's lock branch, for the Lance's ring. Physics tick only (it casts rays).
var _ring_lock := Vector3.INF


func _lock_point() -> Vector3:
	var lk := player.targeting.lock_target()
	if lk == null or not lk.is_alive() or player._visual == null:
		return Vector3.INF
	var muzzle := _this_side(player._visual.muzzle())
	var chest := lk.global_position + Vector3.UP * (lk.hp_bar_y * 0.55)
	var d := chest.distance_to(muzzle)
	if d <= 0.2 or d >= Player.LOCK_AIM_RANGE:
		return Vector3.INF
	if player.locomotion._ray(muzzle, chest).is_empty():
		return chest
	return _clear_point(lk, muzzle)


## Rendered frame: everything that rides the staff head while charging.

func _frame_fx() -> void:
	if _charge_c <= 0.0 or player._visual == null:
		return
	var at := _muzzle_drawn()
	if player._charge_fx:
		player._charge_fx.global_position = at
	_charge_vis(_charge_c, at)
	_update_aim_ring(_charge_c, at)


## Where the staff orb is DRAWN this frame (the rig's bones are blended between ticks).

func _muzzle_drawn() -> Vector3:
	if player._visual.has_method("muzzle_drawn"):
		return player._visual.muzzle_drawn()
	return player._visual.muzzle()


## The ember orb at the staff head: swells with the charge, flickers, and burns white at full.

func _charge_vis(c: float, at := Vector3.INF) -> void:
	if player._charge_light == null:
		return
	var on := c > 0.0
	player._charge_light.visible = on
	if not on:
		LanceFx.charge_end()
		return
	if at == Vector3.INF:
		at = _muzzle_drawn()
	var t := Time.get_ticks_msec() * 0.001
	var flick := 1.0 + 0.08 * sin(t * 37.0) + 0.05 * sin(t * 23.0 + 1.3)
	var full := c >= 1.0
	var over := 0.0
	if full and player._book != null:
		over = clampf(player._book.overcharge() / (OVER_PEAK * 2.0), 0.0, 1.0)
	LanceFx.charge(at, c, over, player.get_process_delta_time())
	player._charge_light.global_position = at
	var peak := full and _over_pulsed
	player._charge_light.light_energy = (3.4 if peak else 0.6 + 2.2 * c) * flick
	player._charge_light.omni_range = 2.5 + 2.5 * c


## Lance aim: a round marker where the throw will land, sized to the blast it will have now.

func _update_aim_ring(c: float, muzzle: Vector3) -> void:
	if player._aim_ring == null:
		return
	if c <= 0.0:
		player._aim_ring.visible = false
		return
	if not player.is_inside_tree():
		return
	# the throw's own aim (L-9, 30 Nov): locked on, the Lance flies at the target's chest (fire_bolt's _combat_aim), and
	# the ring was laid at the crosshair instead; its reach also used the stock speeds, not the Perfect throw's x1.15. The
	# lock's line is judged on the physics tick (set_charge_glow: it casts a ray) and read here. The throw bursts on the first
	# body it meets at any charge, so the ring lies there (a full one flies on through it).
	var aim := (_ring_lock - muzzle).normalized() if _ring_lock != Vector3.INF and _ring_lock.distance_to(muzzle) > 0.3 else _aim_from(muzzle)
	var reach := lerpf(18.0, 30.0, c) * MagicBolt.LIFE * (1.15 if c >= 1.0 else 1.0)
	var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + aim * reach, Layers.WORLD | Layers.PROPS | Layers.HURTBOX, [player.get_rid()])
	q.collide_with_areas = true
	var hit := _late.ray(1, q)
	if hit.is_empty():
		player._aim_ring.visible = false
		return
	player._aim_ring.visible = true
	# the circle is the blast the charging skill will really have (Wide Ember, the Cinder Censer...)
	var blast := lerpf(SkillLance.BLAST_MIN, SkillLance.BLAST_MAX, c)
	var si := player._book.charging_slot() if player._book else -1
	if si >= 0 and si < player._book.slots.size() and player._book.slots[si] != null and player._book.slots[si].has_method("blast_at"):
		blast = float(player._book.slots[si].call("blast_at", c))
	# the circle lies on the ground: aimed at a body or a wall (a normal that does not face up) it is
	# laid on the floor under the hit instead of standing up against it like a hoop
	var at: Vector3 = hit.position
	var up: Vector3 = hit.normal
	if up.y < 0.6:
		var dq := PhysicsRayQueryParameters3D.create(at + up * 0.3, at + up * 0.3 + Vector3.DOWN * 6.0, Layers.WORLD | Layers.PROPS, [player.get_rid()])
		var g := _late.ray(2, dq)
		if g.is_empty() or (g.normal as Vector3).y < 0.6:
			player._aim_ring.visible = false
			return
		at = g.position
		up = g.normal
	SpellFx.place_ring(player._aim_ring, at, up, blast, c)


func nova_fx(radius: float, detonated: Array) -> void:
	player._visual.cast("")
	StaffSfx.play("nova", player.global_position, 0.0)
	var at := player.global_position + Vector3.UP * 0.9
	SpellFx.nova(player.global_position, radius)     # the real-FX burst (NovaFx), laid out to exactly the damage radius
	for e in detonated:
		var en := e as Node3D
		if en == null or not is_instance_valid(en):
			continue
		var hit := en.global_position + Vector3.UP * 1.0
		Vfx.arc(at, hit, Color(1.8, 1.0, 3.2), 0.28, 0.35)
		NovaFx.mark_pop(hit)
