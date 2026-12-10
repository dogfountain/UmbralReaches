extends Node3D
## Skill look-dev bench: the real-FX kit (core/vfx/real) and each skill's recipe (core/vfx/real/skills/*_fx.gd) fired in a dark
## studio graded like the game's night, captured from a third-person camera at set times. Seconds per look, where the world
## capture (zz/skill_shots) takes minutes; the world capture stays the proof.
##   tools/run_capture.sh godot --path . --resolution 1280x720 res://tools/skill_fx_bench.tscn -- --fx=bolt,lance [--tag=a] [--big]
## -> shots/sfx_<fx>_<tag>_sheet.png (six frames, 3 x 2); --big keeps every frame at full size. Quits when done.
const CastFx := preload("res://core/vfx/cast_fx.gd")
const TIMES := [0.03, 0.1, 0.2, 0.35, 0.6, 1.1]
const LONG := [0.15, 0.5, 1.0, 1.8, 3.0, 4.4]

var todo: PackedStringArray = ["kit"]
var tag := "a"
var big := false
var fx := ""
var t := 0.0
var shot := 0
var times: Array = TIMES
var frames: Array[Image] = []
var a := Vector3(-0.35, 1.75, -0.2)   ## the staff head
var b := Vector3(0.0, 1.0, -9.0)      ## the target (a post stands there)
var me: Node3D                        ## the "wanderer" (a post at the origin)
var held: Array = []                  ## what a case keeps alive (nodes freed between cases)
var worst := 0                        ## the hunt (--fx=h_<what>): the most blown-out frame of a case, to find a NaN or inf pixel
var worst_im: Image
var worst_t := 0.0
var _rig: CharacterRig                ## the orb cases: a wanderer standing, animated every tick


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fx="):
			todo = arg.trim_prefix("--fx=").split(",")
		elif arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
		elif arg == "--big":
			big = true
	Travel._busy = true
	var we := WorldEnvironment.new()
	we.environment = (load("res://world/zones/ascension/environment.tres") as Environment).duplicate()
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#8FA2FF")
	moon.light_energy = 0.5
	moon.rotation_degrees = Vector3(-40, 140, 0)
	add_child(moon)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://art/textures/stone_albedo.png")
	fm.albedo_color = Color(0.3, 0.29, 0.33)
	fm.uv1_scale = Vector3(20, 20, 20)
	fm.roughness = 0.95
	floor_mi.material_override = fm
	add_child(floor_mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 0.2, 80)
	cs.shape = bs
	cs.position.y = -0.1
	sb.add_child(cs)
	add_child(sb)
	for p: Vector3 in [Vector3.ZERO, Vector3(0, 0, -9), Vector3(3.5, 0, -11), Vector3(-3, 0, -12)]:
		var post := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.3
		cm.height = 1.8
		post.mesh = cm
		post.position = p + Vector3.UP * 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.08, 0.08) if p == Vector3.ZERO else Color(0.25, 0.22, 0.2)
		post.material_override = m
		add_child(post)
		if p == Vector3.ZERO:
			me = post
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(1.3, 3.0, 4.6)
	cam.look_at(Vector3(0.0, 0.9, -4.0))
	cam.current = true
	RealFx.warm(Vector3(0, 0, 30), Vector3.RIGHT)
	t = -1.2


func _physics_process(delta: float) -> void:
	if is_instance_valid(_rig):
		_rig.animate(Vector3.ZERO, true, delta)


func _process(delta: float) -> void:
	t += delta
	if not DisplayServer.window_can_draw():       # a covered window draws nothing on macOS: the frames would all be the first
		RenderingServer.force_draw(false, delta)
	if fx == "":
		if t < 0.0:
			return
		if todo.is_empty():
			get_tree().quit()
			return
		fx = todo[0]
		todo.remove_at(0)
		t = 0.0
		shot = 0
		frames.clear()
		times = TIMES
		_fire()
		return
	if fx.begins_with("h_"):                    # the hunt: every frame, how much of the picture is blown out white
		var im := get_viewport().get_texture().get_image()
		var n := 0
		for y in range(260, 720, 4):
			for x in range(0, 1280, 4):
				var c := im.get_pixel(x, y)
				if c.r > 0.97 and c.g > 0.97 and c.b > 0.97:
					n += 1
		if n > worst:
			worst = n
			worst_im = im
			worst_t = t
	if shot < times.size() and t >= float(times[shot]):
		frames.append(get_viewport().get_texture().get_image())
		shot += 1
	if shot >= times.size():
		if fx.begins_with("h_"):
			print("HUNT ", fx, " white=", worst, " at t=", snappedf(worst_t, 0.01))
			if worst_im != null and worst > 12:
				worst_im.save_png(ProjectSettings.globalize_path("res://shots/sfx_%s_%s_hunt.png" % [fx, tag]))
			worst = 0
			worst_im = null
		_sheet()
		for n: Variant in held:
			if is_instance_valid(n):
				(n as Node).queue_free()
		held.clear()
		fx = ""
		t = -2.6                           # the last look fades before the next


func _fire() -> void:
	var p := Vector3(0, 0, -4.5)
	var d := (b - a).normalized()
	match fx:
		"kit":
			RealFx.ring(p, Vector3.UP, &"ember", &"fire", 0.4, 3.0, 0.9)
			RealFx.dome(p + Vector3(-4, 0, 0), &"umbral", &"wisp", 0.5, 2.0, 1.2)
			RealFx.pillar(p + Vector3(4, 0, 0), &"lantern", &"streak", 0.8, 0.8, 3.0, 1.2)
			RealFx.card(p + Vector3(-2, 1.2, 2), &"umbral", &"splat", 1.6, 0.9)
			RealFx.card(p + Vector3(2, 1.2, 2), &"ember", &"star", 1.6, 0.9)
			RealFx.card(p + Vector3(0, 2.6, 0), &"lantern", &"crescent", 1.6, 0.9, {"roll": 0.0})
			RealFx.card(p + Vector3(-2, 2.6, 0), &"storm", &"tear", 1.6, 0.9)
			RealFx.bolt(p + Vector3(2.5, 7, -3), p + Vector3(2.5, 0, -3), &"storm", {"life": 1.2, "width": 1.0})
			RealFx.strip(a, b, &"ember", &"fire", 0.5, 1.2)
			RealFx.smoke(p + Vector3(-2, 0.5, -3), &"ember", {"hot": 1.0, "life": 1.4})
			RealFx.debris(p + Vector3(0, 0.2, 2.5), Vector3.UP, &"ember", {"ground": 0.02, "life": 1.4})
			RealFx.debris(p + Vector3(1.5, 0.2, 2.5), Vector3.UP, &"storm", {"ground": 0.02, "life": 1.4, "mesh": &"shard", "size": Vector2(0.2, 0.4)})
			RealFx.decal(Vector3(-1.5, 0, -1.5), Vector3.UP, &"crack", 1.2, 4.0, &"ember")
			RealFx.decal(Vector3(1.6, 0, -1.5), Vector3.UP, &"sigil_lantern", 1.3, 4.0, &"lantern", 1.0, {"cool": 0.0})
			RealFx.light(p + Vector3.UP, &"ember", 3.0, 8.0, 1.2)
		"bolt", "lash":
			var bolt := (load("res://core/player/magic_bolt.tscn") as PackedScene).instantiate() as MagicBolt
			add_child(bolt)
			bolt.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), a)
			bolt.arm_with({"empower": fx == "lash"})
			bolt.direction = d
			BoltFx.muzzle(a, d, fx == "lash")
			BoltFx.impact(Vector3(-2.5, 0.0, -3.5), Vector3.UP, 1.2, 1.0, fx == "lash")
			BoltFx.impact(Vector3(2.4, 1.2, -5.0), Vector3(-0.6, 0.2, 0.77).normalized(), 1.2, 1.0, fx == "lash")
		"lance":
			var bolt := (load("res://core/player/magic_bolt.tscn") as PackedScene).instantiate() as MagicBolt
			add_child(bolt)
			bolt.global_transform = Transform3D(Basis.looking_at(Vector3(-0.6, 0.0, -0.8).normalized(), Vector3.UP), a)
			bolt.arm_with({"heavy": true})
			bolt.direction = Vector3(-0.6, 0.0, -0.8).normalized()
			LanceFx.muzzle(a, bolt.direction)
			LanceFx.impact(p + Vector3(1.0, 0, 0), Vector3.UP, 2.6, false)
		"nova":
			NovaFx.burst(Vector3.ZERO, 6.0)
		"implode":
			NovaFx.implode(Vector3.ZERO, 6.0)
			NovaFx.mark_pop(p + Vector3.UP)
		"ward":
			times = LONG
			WardFx.plant(p, 4.0, 5.0)
			for i in 9:
				RealFx.later(0.3 + 0.42 * float(i), func() -> void: WardFx.pulse(p, 4.0, 5.0, 1.0, i))
			RealFx.later(4.9, func() -> void: WardFx.end(p + Vector3.UP * 1.35))
		"step":
			StepFx.depart(Vector3.ZERO, Vector3.FORWARD)
			StepFx.line(Vector3.ZERO, Vector3(0, 0, -6), 0.6)
			RealFx.later(0.12, func() -> void: StepFx.arrive(Vector3(0, 0, -6), Vector3.FORWARD))
			RealFx.later(0.32, func() -> void: StepFx.reveal(Vector3(0, 0, -6)))
		"peal":
			PealFx.stroke(Vector3(0, 1.1, 0), Vector3.FORWARD, 9.0, 35.0)
		"carillon":
			for i in 3:
				RealFx.later(0.25 * float(i), func() -> void: PealFx.carillon(Vector3.ZERO, 4.0 + 1.5 * float(i), i))
		"storm":
			StormFx.gather(a, Vector3.ZERO)
			CastFx.lightning(a, b, Color(1.6, 2.6, 4.8), 0.26, 4, 3)
			StormFx.strike(a, b, 1.0)
			RealFx.later(0.1, func() -> void:
				CastFx.lightning(b, Vector3(3.5, 1.0, -11), Color(1.6, 2.6, 4.8), 0.26, 4, 3)
				StormFx.strike(b, Vector3(3.5, 1.0, -11), 0.8))
		"thunderhead":
			StormFx.thunderhead(p + Vector3.UP * 0.9, 4.0)
			for k in 5:
				var out := Vector3(cos(TAU * float(k) / 5.0), randf_range(-0.2, 0.6), sin(TAU * float(k) / 5.0)).normalized()
				CastFx.lightning(p + Vector3.UP * 0.9, p + Vector3.UP * 0.9 + out * 4.0, Color(1.6, 2.6, 4.8), 0.18, 2, 1)
		"tether":
			TetherFx.muzzle(a, d)
			TetherFx.hook(b, -d)
			TetherFx.snap(Vector3(-2.5, 0.0, -3.0), Vector3.UP, true)
			RealFx.later(0.15, func() -> void: TetherFx.arrive(p))
			RealFx.later(0.15, func() -> void: TetherFx.anchor(Vector3(2.6, 0, -4.0), 3.0))
			RealFx.later(0.3, func() -> void: TetherFx.haul_shock(Vector3(-3.0, 0, -7.0), 3.0))
		"reel":
			TetherFx.reel(p, 4.0)
			TetherFx.haul(Vector3(3, 0, -2), Vector3(3.5, 0, -8))
			TetherFx.dissolve([a, a.lerp(b, 0.5), b])
		"well", "maelstrom":
			times = LONG
			WellFx.thread(a, p)
			WellFx.open(p, 4.0, 3.6, 0.25)
			for i in 5:
				RealFx.later(0.4 + 0.6 * float(i), func() -> void: WellFx.hold(p, 4.0, fx == "maelstrom" and i > 0))
			if fx == "maelstrom":
				RealFx.later(0.8, func() -> void: WellFx.ignite(p, 4.0, 3.0))
			RealFx.later(4.12, func() -> void: WellFx.collapse(p, 4.0, fx == "maelstrom"))
		"familiar":
			FamiliarFx.summon(p, p + Vector3.UP * 1.5)
			ShadeFx.summon(Vector3(-2.5, 1.6, -2.0))
			RealFx.later(0.7, func() -> void: FamiliarFx.despawn(Vector3(2.6, 1.5, -3.0)))
			RealFx.later(0.7, func() -> void: ShadeFx.fade(Vector3(-2.5, 1.6, -2.0)))
		"shade":
			ShadeFx.dart(a + Vector3(0.8, 0.3, 0), b)
			ShadeFx.strike(b)
			ShadeFx.jar(b, 2.5)
			ShadeFx.dive(p, 3.0)
		"knives":
			var flat := Vector3.FORWARD
			KnifeFx.sweep(a, flat, flat, Vector3(0, 1.2, 0))
			for i in 5:
				var k := Node3D.new()
				add_child(k)
				var dir := Vector3(0.22 * float(i - 2), 0.0, -1.0).normalized()
				k.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(0, 1.3, -0.6) + dir * (1.6 + 0.5 * float(i % 2)))
				KnifeFx.blade(k)
				KnifeFx.wake(k)
				held.append(k)
				var tw := k.create_tween()
				tw.tween_property(k, "global_position", k.global_position + dir * 7.0, 1.2)
			KnifeFx.impact(Vector3(-2.5, 0.0, -3.5), Vector3.UP, false, true)
			KnifeFx.impact(Vector3(2.4, 1.2, -5.0), Vector3(-0.6, 0.2, 0.77).normalized(), true, true)
			RealFx.later(0.3, func() -> void: KnifeFx.blast(Vector3(0, 0.6, -7.0), 2.4))
		"sealed":
			SealedFx.refuse(a, Vector3(0.0, 0.0, -0.9))
			StaffFx.hit(Vector3(-2.2, 1.1, -3.0), Vector3.FORWARD, false, 0.0)
			StaffFx.hit(Vector3(-0.6, 1.1, -4.0), Vector3.FORWARD, true, 0.0)
			StaffFx.slam(Vector3(2.4, 0, -4.5), 2.4, true)
			StaffFx.parry(Vector3(1.2, 1.1, -1.6), Vector3.FORWARD)
		"afflict":
			AfflictFx.burn_start(b)
			RealFx.later(0.5, func() -> void: AfflictFx.burn_tick(b))
			RealFx.later(1.0, func() -> void: AfflictFx.burn_end(b))
			AfflictFx.chill(Vector3(-2.5, 0, -3.5), 3, 3.0)
			AfflictFx.freeze(Vector3(-2.5, 1.0, -3.5), Vector3(-2.5, 0, -3.5))
			AfflictFx.chill(Vector3(2.4, 0, -4.5), 2, 3.0)
			RealFx.later(0.1, func() -> void: AfflictFx.shatter(Vector3(2.4, 1.0, -4.5), Vector3(2.4, 0, -4.5)))
		"wake":
			times = LONG
			WakeFx.open(p, 4.5, 4.0)
			for i in 4:
				RealFx.later(1.0 + float(i), func() -> void: WakeFx.tick(p, 4.5))
			var orb := Node3D.new()
			add_child(orb)
			orb.global_position = a
			held.append(orb)
			OrbFx.attune(orb, "none", Color.WHITE)
			RealFx.later(0.4, func() -> void: OrbFx.attune(orb, "cinder", Color(1.0, 0.4, 0.1)))
		"orb", "orb_day":                        # the staff's orb at rest, close: does the flame sit on the orb that is DRAWN
			times = [0.8, 1.2, 1.6, 2.0, 2.4, 2.8]
			var rig := (load("res://core/player/character_rig.gd") as GDScript).new() as CharacterRig
			rig.driven = true
			add_child(rig)
			rig.position = Vector3(8.0, 0.0, 3.0)
			held.append(rig)
			_rig = rig
			var day := fx == "orb_day"
			RealFx.later(0.4, func() -> void:
				var orb := rig.find_child("Orb", true, false) as Node3D
				OrbFx.dress(orb, &"umbral", rig.wclips.skel if rig.wclips != null else null)
				var seen := orb.global_position
				if rig.wclips != null and rig.wclips.skel != null and rig.wclips.skel.find_bone("Prop_Orb") >= 0:
					var sk: Skeleton3D = rig.wclips.skel
					seen = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Prop_Orb"))).origin
				print("ORB_PROBE the gear's orb node ", orb.global_position, "  the model's Prop_Orb bone ", seen, "  apart ", snappedf(orb.global_position.distance_to(seen), 0.001))
				var c := Camera3D.new()
				c.fov = 34.0
				add_child(c)
				held.append(c)
				c.position = seen + Vector3(0.5, 0.25, 1.1)
				c.look_at(seen + Vector3.UP * 0.1)
				c.current = true
				if not day:                          # do the muzzle effects begin on the orb that is drawn (rig.muzzle() is its bone since 9 Dec)
					print("MUZZLE_PROBE rig.muzzle() to the drawn orb: ", snappedf(rig.muzzle().distance_to(seen), 0.001), " m")
					RealFx.later(0.75, func() -> void: BoltFx.muzzle(rig.muzzle(), Vector3.LEFT, false))
					RealFx.later(1.55, func() -> void:
						LanceFx.snap(rig.muzzle(), true)
						LanceFx.muzzle(rig.muzzle(), Vector3.LEFT))
				if day:                              # a bright key and a pale wall behind it: the flame against daylight
					var sun := DirectionalLight3D.new()
					sun.light_energy = 2.2
					sun.rotation_degrees = Vector3(-50, 30, 0)
					add_child(sun)
					held.append(sun)
					var wall := MeshInstance3D.new()
					var q := QuadMesh.new()
					q.size = Vector2(4, 4)
					wall.mesh = q
					var wm := StandardMaterial3D.new()
					wm.albedo_color = Color(0.62, 0.6, 0.56)
					wm.cull_mode = BaseMaterial3D.CULL_DISABLED
					wall.material_override = wm
					add_child(wall)
					held.append(wall)
					wall.position = seen + Vector3(-0.5, 0.0, -1.6)
					wall.look_at(c.position))
		"status":                                # the night's library (core/world/night_life/vfx_library.gd): the statuses, then a pickup and a level
			times = [0.1, 0.3, 0.6, 1.3, 1.6, 2.2]
			var lib = (load("res://core/world/night_life/vfx_library.gd") as GDScript).new()
			add_child(lib)
			held.append(lib)
			var who := Node3D.new()
			add_child(who)
			who.position = Vector3(-3.0, 0.0, -7.0)
			who.add_to_group(Groups.PLAYER)
			held.append(who)
			var spots := [Vector3(-2.5, 0, -3.5), Vector3(0, 0, -4.5), Vector3(2.4, 0, -4.5), Vector3(-1.2, 0, -1.5), Vector3(1.4, 0, -2.0), Vector3(3.6, 0, -2.5),
				Vector3(-4.0, 0, -2.0)]
			var ids := [&"ember_scar", &"sundered", &"shaken", &"wounded", &"resonance", &"surge", &"umbral_mark"]
			for i in ids.size():
				var n := Node3D.new()
				add_child(n)
				n.position = spots[i]
				held.append(n)
				for k in 3:
					RealFx.later(0.25 * float(k), func() -> void: lib._status_burst(n, ids[i], 3))
			RealFx.later(1.2, func() -> void:
				lib._on_item("x", 1, 1)
				lib._on_level(2, 1))
		"parse":                                 # the skill scripts this bench does not run: a parse error shows in the log
			for path in ["life/progression/skills/lance", "life/progression/skills/bolt", "life/progression/skills/nova", "life/progression/skills/step",
					"skills/combat_state", "skills/skill_well", "skills/umbral_well", "skills/skill_storm", "skills/skill_knives", "skills/shade_knife",
					"skills/bound_shade", "skills/tether_chain", "skills/lantern_ward", "skills/afflict", "skills/orb_core", "skills/nova_wake"]:
				if load("res://core/%s.gd" % path) == null:
					push_error("did not load: " + path)
		"old":                                   # the skill scripts' old calls, redrawn (RealFx.burst / wave / strand / pop)
			RealFx.burst(Vector3(-2.5, 1.0, -3.5), Color(2.4, 1.5, 0.7), {"life": 0.45, "speed": Vector2(1.0, 3.0), "radius": 0.4})
			RealFx.burst(Vector3(2.4, 1.0, -4.5), Color(3.0, 1.0, 2.2), {"life": 0.35, "speed": Vector2(2.0, 7.0), "gravity": -3.0})
			RealFx.wave(p, 3.0, Color(1.4, 1.6, 3.4), 0.35)
			RealFx.wave(Vector3(-3.0, 0, -7.0), 2.5, Color(3.0, 1.2, 0.4), 0.45, Vector3.UP, true)
			RealFx.strand(a, b, Color(1.4, 0.6, 3.0), 0.3)
			RealFx.strand(b, Vector3(3.5, 1.0, -11), Color(2.4, 1.8, 0.6), 0.3)
			RealFx.pop(b, 0.9, Color(3.2, 2.4, 0.8), 0.22)
		"h_embers", "h_sparks", "h_smoke", "h_shard", "h_chunk", "h_dust":
			for i in 10:
				RealFx.later(0.1 * float(i), _hunt.bind(fx, p + Vector3(randf_range(-3, 3), 1.0, randf_range(-2, 2))))
		_:
			push_error("no such fx: " + fx)


func _hunt(what: String, at: Vector3) -> void:
	match what:
		"h_embers":
			RealFx.embers(at, &"umbral", {"count": 0.2, "life": 0.6, "radius": 1.0, "cone": PI, "lift": 0.3, "speed": Vector2(0.05, 0.3)})
		"h_sparks":
			RealFx.sparks(at, Vector3.UP, &"umbral", {"count": 1.0, "cone": 0.8, "speed": Vector2(3.0, 8.0), "life": 0.5, "ground": 0.0, "streak": 0.045})
		"h_smoke":
			RealFx.smoke(at, &"ember", {"count": 0.2, "size": Vector2(0.18, 0.34), "life": 0.8, "hot": 0.3})
		"h_shard":
			RealFx.debris(at, Vector3.UP, &"umbral", {"count": 0.4, "ground": 0.0, "life": 0.6, "mesh": &"shard", "size": Vector2(0.08, 0.2)})
			RealFx.light(at, &"umbral", 5.0, 6.0, 0.4)
		"h_chunk":
			RealFx.debris(at, Vector3.UP, &"ember", {"count": 0.4, "ground": 0.0, "life": 0.6})
			RealFx.light(at, &"ember", 5.0, 6.0, 0.4)
		"h_dust":
			RealFx.dust(at - Vector3.UP, Vector3.UP, &"grave", 0.8, 0.3, {"life": 0.6})


func _sheet() -> void:
	var tw := 640
	var th := 360
	var sheet := Image.create(tw * 3, th * 2, false, Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	for i in frames.size():
		var im := frames[i]
		im.convert(Image.FORMAT_RGB8)
		if big:
			im.save_png(ProjectSettings.globalize_path("res://shots/sfx_%s_%s_%d.png" % [fx, tag, i]))
		im.resize(tw, th, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((i % 3) * tw, (i / 3) * th))
	sheet.save_png(ProjectSettings.globalize_path("res://shots/sfx_%s_%s_sheet.png" % [fx, tag]))
	print("SFX_BENCH saved ", fx)
