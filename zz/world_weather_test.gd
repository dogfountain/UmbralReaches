extends Node
## Weather drama (r28) headless test:
##   godot --headless --path . res://zz/world_weather_test.tscn
## Checks: a strike's thunder arrives distance / 343 s after its flash (343 m -> ~1 s, 1029 m -> ~3 s),
## a near strike cracks and a far one rolls; the bolt and the cloud flash show for the flash only and
## the ground light lifts and comes back; the rain bed follows what it falls on (leaves in the wood,
## water in the fen, a roof in the tavern, open ground on the heath); splashes are laid on the ground
## round the camera; gusts sway the foliage materials and calm air gives them back; mist banks sit
## low over the ground and drift; at the end the Environment and the foliage are exactly their base.
## Ends WORLD WEATHER PASS / WORLD WEATHER FAIL n.
const RL := preload("res://core/world/realm/realm_land.gd")
const Sounds := preload("res://core/weather/weather_sounds.gd")

var t := 0.0
var fails := 0
var main: Node
var started := false
var w: Node3D
var wx: Node3D
var player: CharacterBody3D


func _ready() -> void:
	Travel._busy = true                       # never write the player's real save from a test
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func fail(msg: String) -> void:
	fails += 1
	print("WORLD FAIL ", msg)


func check(ok: bool, msg: String) -> void:
	if not ok:
		fail(msg)
	else:
		print("WORLD ok  ", msg)


## (14 Dec) 10 s inside the runner's TEST_TIMEOUT (tools/run_tests.sh exports it; 300 s alone): at 560 s the runner killed the
## test first and the log never said which step was stuck
var _watchdog_ms := (maxi(int(OS.get_environment("TEST_TIMEOUT")), 60) if OS.get_environment("TEST_TIMEOUT") != "" else 300) * 1000 - 10000


func _physics_process(d: float) -> void:
	t += d
	if Time.get_ticks_msec() > _watchdog_ms:          # WATCHDOG (real time): never outlive a stuck step
		print("WORLD TIMEOUT after %.0f s" % (Time.get_ticks_msec() / 1000.0))
		Engine.time_scale = 1.0
		get_tree().quit(1)
		return
	if started:
		for e in get_tree().get_nodes_in_group(Groups.ENEMY):
			if not (e as Node).is_queued_for_deletion():
				(e as Node).queue_free()
		return
	if main == null or not main.has_meta("realm_done") or main.get_node_or_null("Wildlife") == null:
		if t > 150.0:
			fail("Realm/Wildlife never finished")
			_end()
		return
	started = true
	_run()


func _frames(n: int) -> void:
	for i in n:
		await Phys.frame(get_tree())


func _secs(s: float) -> void:
	await Phys.secs(get_tree(), s)


func _put(p: Vector3) -> void:
	var y := RealmLayout.ground(player.get_world_3d().direct_space_state, p.x, p.z)
	player.global_position = Vector3(p.x, maxf(y, p.y) + 0.2, p.z)
	player.velocity = Vector3.ZERO
	await _frames(3)


func _run() -> void:
	await _frames(5)
	w = main.get_node("Wildlife")
	wx = w.weather
	player = get_tree().get_first_node_in_group(Groups.PLAYER) as CharacterBody3D
	w.phenomena.quiet = true
	var env: Environment = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var base: Dictionary = wx.base
	var glow0 := [env.glow_intensity, env.glow_bloom, env.glow_hdr_threshold]
	var leaf := load(wx.LEAF_MAT) as ShaderMaterial
	var sway0 := float(wx._foliage[0].sway) if not (wx._foliage as Array).is_empty() else -1.0
	check(sway0 > 0.0, "foliage materials found (sway %.3f)" % sway0)
	await _put(Vector3(-20, 0, 62))
	wx.force("storm", true)
	wx._thunder_t = 999.0                       # strikes only when the test asks
	await _secs(1.0)

	# ---- thunder after the flash, by distance
	for dist: float in [343.0, 1029.0]:
		wx.strike_near(dist, 0.0)
		var tick0 := Engine.get_physics_frames()    # (the world's own time: on a loaded machine the clock runs on through a long frame)
		var ls: Dictionary = wx.last_strike
		# the crest of the flash, not one frame of it: a far strike (gain 0.3 at 1029 m) flickers (0.06-0.12 s dips) and a loaded run's
		# second frame lands anywhere in the first 0.2 s
		var bolt_seen := false
		var amb_up := 0.0
		for fr in 24:
			await Phys.frame(get_tree())
			bolt_seen = bolt_seen or (wx._bolt.visible and wx._sky_flash.visible)
			amb_up = maxf(amb_up, env.ambient_light_energy - float(base.ambient_light_energy))
		var heard := -1
		for i in 600:
			await Phys.frame(get_tree())
			if int(wx.last_strike.get("t_sound", -1)) > 0:
				heard = roundi(float(Engine.get_physics_frames() - tick0) * 1000.0 / Engine.physics_ticks_per_second)
				break
		var want := dist / 343.0 * 1000.0
		# (never early, and set for the right moment: how late a loaded machine's long frames bring it says nothing of the weather)
		check(absf(float(ls.get("delay", -1.0)) * 1000.0 - want) < 60.0 and float(heard) > want - 160.0, "thunder %.0f m away is set for %.0f ms and heard after %d (want %.0f)" % [dist, float(ls.get("delay", -1.0)) * 1000.0, heard, want])
		check(bolt_seen, "a bolt and a lit cloud at %.0f m" % dist)
		check(amb_up > 0.05, "the ground light jumps (%.3f)" % amb_up)
		var kind := Sounds.kind_for(dist)
		var path: String = wx._rumble.stream.resource_path if wx._rumble.stream != null else ""
		check(path.contains("thunder_%s_" % kind), "the %s thunder set at %.0f m (%s)" % [kind, dist, path])
		await _secs(1.2)
		check(not wx._bolt.visible and wx.flash == 0.0, "the flash is over after a second")

	# ---- the rain bed by surface
	var spots := {"leaves": Vector3(-80, 0, -30), "water": Vector3(75, 0, -20), "open": Vector3(-30, 0, 66), "roof": Vector3(18.0, 0, 30.2)}
	for s: String in spots:
		var p: Vector3 = spots[s]
		if s == "water":
			# dry ground in the fen
			for k in 30:
				var q := p + Vector3(float(k % 6) * 3.0 - 7.5, 0, float(k / 6) * 3.0 - 7.5)
				if not RL.in_water(q.x, q.z):
					p = q
					break
		await _put(p)
		var key := "rain_open" if s == "open" else "rain_" + s
		for k in 24:                             # (the surface is judged once a second and its bed eases over two; a slow machine's seconds are short of frames)
			await _secs(0.5)
			if k >= 6 and wx.surface == s and float(wx.rain_mix.get(key, 0.0)) > 0.6:
				break
		print("WORLD rain at %s: surface %s outdoor %.0f mix %s" % [s, wx.surface, wx.outdoor, str(wx.rain_mix)])
		check(wx.surface == s and float(wx.rain_mix.get(key, 0.0)) > 0.6, "rain sounds on %s there (%s %.2f)" % [s, key, float(wx.rain_mix.get(key, 0.0))])
		if s == "roof":
			# (1 Dec, shelter.gd: the emitters stay on over the open ground round him; each drop and ring under a roof is taken out by the
			# cover map, so the check is that map and the splash points laid under it, not the emitters)
			var fy := player.global_position.y + 0.5
			check(wx.shelter.catch_at(p.x, fy, p.z) > 0.5, "the cover map has the roof over him (%.2f)" % wx.shelter.catch_at(p.x, fy, p.z))
			var near := 0
			var wet := 0
			for tries in 12:                     # (the splash points are laid again a few a frame: slow frames take their time)
				near = 0
				wet = 0
				for i in 400:
					var px: Color = wx._splash_img.get_pixel(i, 0)
					if Vector2(wx._splash_at.x + px.r - p.x, wx._splash_at.z + px.b - p.z).length() < 1.2:
						near += 1
						wet += 1 if px.g > -900.0 and px.g < fy + 1.0 else 0       # (24 Dec: the ones over him burst on the roof itself)
				if near > 0 and wet == 0 and not wx._rain.emitting:
					break
				await _secs(0.5)
			check(not wx._rain.emitting and near > 0 and wet == 0, "no rain or splashes under the roof (%d of %d splash points round him laid)" % [wet, near])

	# ---- splashes on the ground
	await _put(Vector3(-30, 0, 66))
	await _secs(1.5)
	check(wx.splash_on and wx._splash.emitting, "splashes where the rain lands")
	var bad := 0
	var sheltered := 0
	var c: Vector3 = wx._splash_at
	for i in 400:
		var px: Color = wx._splash_img.get_pixel(i, 0)
		var x := c.x + px.r
		var z := c.z + px.b
		var want := RL.WATER_Y if RL.in_water(x, z) else RL.height_at(x, z)
		if px.g < -900.0:
			# (1 Dec, _splash_step: a point under a roof, a stall or a crown is laid at -1000, no splash; it must be under one)
			sheltered += 1
			if wx.shelter.catch_at(x, want, z) <= 0.5:
				bad += 1
		elif absf(px.g - 0.02 - want) > 0.05 and not (px.g > want and absf(px.g - 0.02 - float(wx.shelter.top_at(x, z))) < 0.05):      # (24 Dec: or on the roof, deck or paving that stands there)
			bad += 1
	check(bad == 0, "every splash point on the ground or under cover (%d off, %d under cover)" % [bad, sheltered])
	var cam := get_viewport().get_camera_3d()
	check(Vector2(c.x - cam.global_position.x, c.z - cam.global_position.z).length() < 12.0, "round the camera")

	# ---- wind in the foliage
	wx.force("gusts", true)
	wx._t = 1.0            # the gust's phase is the weather's clock (sin(0.41 t) x sin(0.137 t + 1)): start it before its crest, not wherever the load left it (a slow run saw 1.50)
	var kmax := 0.0
	for i in 40:
		await _secs(0.25)
		kmax = maxf(kmax, wx.sway_k)
	var now_sway := float(leaf.get_shader_parameter("sway"))
	check(kmax > 1.5, "gusts sway the grass and crowns (x%.2f)" % kmax)
	# the wind reaches the foliage through the wind_* shader globals (weather.gd _sway): the material keeps its own sway
	check(absf(now_sway - sway0) < 1e-6, "the material keeps its own sway; the globals carry the wind (%.3f)" % now_sway)
	wx.force("clear", true)
	await _secs(6.0)          # (the wind eases back over a few seconds)
	check(absf(wx.sway_k - 1.0) < 0.15, "calm air gives the base sway back (x%.2f)" % wx.sway_k)

	# ---- mist banks in the low ground
	wx.force("mist", true)
	await _secs(1.0)
	var low := 0
	var vis := 0
	var near := 0
	var wx_cam := get_viewport().get_camera_3d().global_position
	var p0 := {}
	for b: Dictionary in wx._banks:
		var fv: FogVolume = b.node
		p0[fv] = fv.position
		if Vector2(fv.position.x - wx_cam.x, fv.position.z - wx_cam.z).length() < 145.0:
			near += 1
		if not fv.visible:                       # (only the banks round the camera are drawn, eased and moved)
			continue
		vis += 1
		if absf(fv.position.y - (wx._bank_bed(fv.position.x, fv.position.z) + 1.3)) < 1.0:
			low += 1
	check(vis >= near and vis >= 2 and vis < wx.bank_count(), "the mist banks round the camera are out (%d of %d)" % [vis, wx.bank_count()])
	check(low >= vis - 2, "lying low over the ground (%d of %d)" % [low, vis])
	await _secs(4.0)
	var moved := 0
	for b: Dictionary in wx._banks:
		var fv: FogVolume = b.node
		if fv.position.distance_to(p0[fv]) > 0.12:          # (they keep to their hollows: a bank near its rest only sways)
			moved += 1
	check(moved >= ceili(vis * 0.6), "and drifting (%d of %d; one at rest over its hollow only sways)" % [moved, vis])

	# ---- back to base exactly
	wx.force("clear", true)
	wx.state.wind = 0.0
	wx.pulse(0.0)
	await _secs(1.5)
	for k: String in base:
		var v := float(env.get(k))
		check(absf(v - float(base[k])) < 1e-5, "env %s back to base (%.6f vs %.6f)" % [k, v, float(base[k])])
	check([env.glow_intensity, env.glow_bloom, env.glow_hdr_threshold] == glow0, "glow untouched")
	# take the weather out: the foliage and the Environment come back exactly
	wx.force("gusts", true)
	await _secs(2.0)
	wx.get_parent().remove_child(wx)
	check(absf(float(leaf.get_shader_parameter("sway")) - sway0) < 1e-6, "foliage sway exactly its own again (%.4f)" % float(leaf.get_shader_parameter("sway")))
	for k: String in base:
		check(absf(float(env.get(k)) - float(base[k])) < 1e-5, "env %s exact after the weather leaves" % k)
	wx.queue_free()
	_end()


func _end() -> void:
	Engine.time_scale = 1.0
	print("WORLD WEATHER PASS" if fails == 0 else "WORLD WEATHER FAIL %d" % fails)
	get_tree().quit()
