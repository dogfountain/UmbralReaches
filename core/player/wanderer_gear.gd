extends RefCounted
## The wanderer's gear on authored clips (WandererClips): the staff orb's life, the lantern's flame and the cast burst's
## clock, the procedural pose's gear lines without the pose. Static; `r` is the CharacterRig.
## No class_name (project rule): const WandererGear := preload("res://core/player/wanderer_gear.gd")


const RIDE_CLIPS: Array[StringName] = [&"ride_idle", &"ride_walk", &"ride_trot", &"ride_canter", &"ride_gallop"]


## The seat: the ride loops by the horse's gait (rig.ride_gait 0 idle .. 4 gallop) at the horse's own phase, the climb into
## it by `mount` (the same clip run backwards to get down). `mx` is the wanderer's ClipMixer, `t` its clock.
static func seat(mx: Variant, clips: Dictionary, r: Variant, t: float, w: float) -> void:
	# w: the seat's weight (the runtime eases it from r.ride)
	if w < 0.005:
		return
	var m: float = r.mount
	var mc: Animation = clips.get(&"mount_l") as Animation
	if m >= 0.0 and m < 1.0 and mc != null:
		mx.over(mc, m * mc.length, 1.0)
		return
	var g: float = clampf(r.ride_gait, 0.0, 4.0)
	var lo := int(minf(floorf(g), 3.0))
	var f := g - float(lo)
	var ca: Animation = clips.get(RIDE_CLIPS[lo]) as Animation
	var cb: Animation = clips.get(RIDE_CLIPS[lo + 1]) as Animation
	var ph: float = r.ride_phase
	if ca != null:
		mx.over(ca, t if lo == 0 else ph * ca.length, w)
	if cb != null:
		mx.over(cb, ph * cb.length, w * f)


static func tick(r: Variant, speed: float, delta: float) -> void:
	if r._staff and r._orb and r._orb_light:
		r._orb.position.y = 0.17 + sin(r._t * 2.2) * 0.015
		r._orb.rotation.y += delta * 1.5
		if r._tip_hist.size() >= r.TIP_HIST:
			r._tip_hist.remove_at(0)
		r._tip_hist.append(r._orb.global_position)
		r._orb_light.light_energy = 1.3 + sin(r._t * 3.1) * 0.15 + (r._gesture + r._cast_glow) * 3.5 + r.charge * (4.0 + sin(r._t * 31.0) * 0.6) \
				+ r.heat * r.heat * 1.4 * (1.0 + sin(r._t * 19.0) * 0.3)      # the staff running hot (WAN-7, 30 Nov)
		r._orb.scale = Vector3.ONE * (1.0 + r.charge * 0.7)
		if r._trail:
			var run := clampf((speed - r.walk_speed * 0.85) / maxf(r.sprint_speed - r.walk_speed, 0.2), 0.0, 1.0)
			r._trail.amount_ratio = lerpf(1.0, 0.16, run)
			r._trail.lifetime = lerpf(1.15, 0.38, run)
	if r._lantern_light:
		# x the worn glass's brightness (meta "gear_energy", 1 with none: WAN-15, 30 Nov; GearRuntime set the energy itself and
		# this line wrote over it every tick, so only the glass's tint survived)
		r._lantern_light.light_energy = (1.15 + sin(r._t * 13.0) * 0.05 + sin(r._t * 7.3) * 0.035) * (1.0 + 0.4 * float(r.idle_ctx.get("dark", 0.0))) \
				* float(r._lantern_light.get_meta(&"gear_energy", 1.0))
	if r._burst_t >= 0.0:
		r._burst_t += delta
		if r._burst_t > 1.1 and r._burst and r._burst_on:
			r._burst_on = false
			RenderRead.particles_shown(r._burst, false)
			r._burst_t = -1.0
