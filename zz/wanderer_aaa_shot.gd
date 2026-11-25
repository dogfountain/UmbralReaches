extends Node3D
## Review of the AAA wanderer model (art/models/aaa/wanderer.glb) in motion, on the shared clip library (archetype "soldier"
## until the wanderer's own clips land) with the real cloth springs (core/anim/cloth_springs.gd). The simulation is stepped
## by hand at a fixed rate, so every run is the same and 60 / 120 / 144 Hz can be compared.
##   godot --path . res://zz/wanderer_aaa_shot.tscn [-- --tag=x] [--view=side|q34|front|back|close] [--hz=60] [--night] [--arch=soldier]
## -> shots/wa_<tag>_<view>_sheet.png (one row per clip) and a "WASTATS" report on the smoothness of the cloth and the body:
##    per bone family the peak and 95th percentile of acceleration (m/s^2) and the worst frame; a spring that pops shows as a
##    peak far above the percentile.
const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const WLook := preload("res://core/player/wanderer_look.gd")
const MODEL := "res://art/models/aaa/wanderer.glb"
const HIPS_RATIO := 0.80 / 0.95                 ## this model's pelvis over the library's reference pelvis: pace scales by it
## [clip, seconds, speed fraction of the clip's own ground speed (-1: stand still), blend in seconds, frames captured]
const SEQ := [
	["idle", 1.6, -1.0, 0.0, 4], ["walk", 3.0, 1.0, 0.3, 7], ["run", 2.6, 1.0, 0.3, 7], ["sprint", 2.4, 1.0, 0.3, 7],
	["turn_l", 1.6, -1.0, 0.2, 6], ["idle", 0.8, -1.0, 0.3, 2], ["cast_bolt", 0.6, -1.0, 0.1, 4], ["strike_a", 0.6, -1.0, 0.05, 5],
	["strike_c", 0.8, -1.0, 0.05, 5], ["run", 1.4, 1.0, 0.3, 3], ["jump_run", 0.6, 1.0, 0.1, 4], ["air_fall", 0.8, 1.0, 0.1, 4],
	["land_soft_run", 0.8, -1.0, 0.05, 5], ["hit_f", 0.8, -1.0, 0.05, 4], ["move_roll", 0.9, -1.0, 0.05, 6], ["idle_lantern", 4.0, -1.0, 0.3, 5], ["idle", 1.6, -1.0, 0.3, 2],
]
var tag := "now"
var view := "side"
var hz := 60
var arch := &"wanderer"
var hips_ratio := 0.8 / 0.95
var cloth := true
var cam_dist := 0.0                    ## --dist=N: the camera N metres from him (the weave at 1 m and 5 m, the levels of detail at 14 and 30 m)
var auto_lod := false                 ## --autolod: WandererLook switches the cloth by the camera distance
var look: RefCounted
var glow := Vector3(1.0, 0.0, 0.0)     ## --glow=lantern,rune,orb: the drivers WandererLook sets (verified in a capture)
var lod := 0                         ## --lod=N: the cloth chains of that level of detail (ClothSprings.LOD_STEP)
var rest := false                    ## --rest: no clip, the model's own rest pose (the turntable and the night close-up)
var fam := "lantern"                  ## the cloth family the --lv experiment applies to (robe, cloak, hood, sleeveL, belt, lantern, all)
var nocap := false                   ## --nocap: stats only (works headless), no screenshots
var lv := ""                         ## lantern chain experiment: nocol, stiff=x, drag=x, grav=x, rad=x (comma separated)
var seq: Array = SEQ.duplicate()
var rig: Node3D
var model: Node3D
var skel: Skeleton3D
var ap: AnimationPlayer
var cam: Camera3D
var step := 0
var item := 0
var item_t := 0.0
var started := false
var dist := 0.0
var shots: Array = []            ## per row: Array of image paths
var row_files: Array = []
var next_cap := 0
var clips: Dictionary = {}
var watch: Dictionary = {}       ## family -> Array of bone indices
var hist: Dictionary = {}        ## bone index -> Array of Vector3 positions (skeleton space)
var hist_item: Array = []        ## the SEQ item at each recorded frame
var hist_it: Array = []          ## seconds into the item at each recorded frame


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--view="):
			view = a.trim_prefix("--view=")
		elif a.begins_with("--hz="):
			hz = int(a.trim_prefix("--hz="))
		elif a.begins_with("--fam="):
			fam = a.trim_prefix("--fam=")
		elif a.begins_with("--lv="):
			lv = a.trim_prefix("--lv=")
		elif a.begins_with("--dist="):
			cam_dist = float(a.trim_prefix("--dist="))
		elif a == "--autolod":
			auto_lod = true
		elif a.begins_with("--glow="):
			var gp := a.trim_prefix("--glow=").split(",")
			glow = Vector3(float(gp[0]), float(gp[1]), float(gp[2]))
		elif a.begins_with("--lod="):
			lod = int(a.trim_prefix("--lod="))
		elif a == "--rest":
			rest = true
		elif a == "--nocap":
			nocap = true
		elif a == "--nocloth":
			cloth = false
		elif a.begins_with("--only="):
			var want := a.trim_prefix("--only=")
			seq = [["idle", 0.6, -1.0, 0.0, 1]]
			for it: Array in SEQ:
				if String(it[0]) == want:
					seq.append(it)
					break
		elif a.begins_with("--arch="):
			arch = StringName(a.trim_prefix("--arch="))
	Travel._busy = true
	get_window().size = Vector2i(420, 560)
	Engine.max_fps = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.background_color = Color(0.03, 0.045, 0.08)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.35, 0.6)
	e.ambient_light_energy = 0.45
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 0.7, 0)
	key.light_energy = 0.9
	key.light_color = Color(0.55, 0.75, 1.0)
	key.shadow_enabled = true
	if view == "lantern":
		key.light_energy = 0.06
		e.ambient_light_energy = 0.05
		e.background_color = Color(0.01, 0.015, 0.03)
	add_child(key)
	var warm := OmniLight3D.new()                  # the lantern's side
	warm.light_color = Color(1.0, 0.62, 0.3)
	warm.light_energy = 1.2
	warm.omni_range = 5.0
	warm.name = "Warm"
	if view == "lantern":
		warm.light_energy = 0.0
	add_child(warm)
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.light_color = Color(1.0, 0.62, 0.3)
	lamp.light_energy = 1.3 if view == "lantern" else 0.0
	lamp.omni_range = 4.5
	lamp.shadow_enabled = true
	add_child(lamp)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.17, 0.17, 0.19)
	fm.roughness = 0.95
	fl.material_override = fm
	add_child(fl)
	for i in 30:                                     # posts every 2 m: the ground's motion reads in a still
		var p := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.12, 0.5, 0.12)
		p.mesh = bx
		p.position = Vector3(1.6, 0.25, -float(i) * 2.0 + 6.0)
		add_child(p)
	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)
	var ps := load(MODEL) as PackedScene
	if ps == null:
		push_error("WASTATS no model")
		get_tree().quit(1)
		return
	model = ps.instantiate() as Node3D
	model.rotation.y = PI
	rig.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	hips_ratio = skel.get_bone_global_rest(skel.find_bone("Hips")).origin.y / 0.95
	print("WASTATS pelvis ", skel.get_bone_global_rest(skel.find_bone("Hips")).origin.y, " ratio ", hips_ratio)
	look = WLook.new()
	print("WASTATS look ", look.call("setup", model), " weave detail ", (look.get("cloth") as StandardMaterial3D).detail_enabled if look.get("cloth") != null else false)
	ap = AaaClips.install(model, arch)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	clips = AaaClips.clips(arch)
	var sb: SpringBoneSimulator3D = ClothSprings.attach(skel, lod) if cloth else null
	if sb != null:
		for k in sb.setting_count:
			if String(sb.get_root_bone_name(k)).begins_with("Cloth_lantern"):
				print("WASTATS lantern chain ", k, " root ", sb.get_root_bone_name(k), " end ", sb.get_end_bone_name(k), " stiff ", sb.get_stiffness(k), " drag ", sb.get_drag(k), " grav ", sb.get_gravity(k), " cols ", sb.get_collision_count(k))
	if sb != null and lv.contains("colr="):
		var f := 1.0
		for opt in lv.split(","):
			if opt.begins_with("colr="):
				f = float(opt.trim_prefix("colr="))
		for c in sb.get_children():
			if c is SpringBoneCollisionCapsule3D:
				var cc := c as SpringBoneCollisionCapsule3D
				var len_ := cc.height - 2.0 * cc.radius
				cc.radius *= f
				cc.height = len_ + 2.0 * cc.radius
			elif c is SpringBoneCollisionSphere3D:
				(c as SpringBoneCollisionSphere3D).radius *= f
		print("WASTATS colliders scaled ", f)
	if sb != null and lv.contains("dropcol="):
		var drop: PackedStringArray = []
		for opt in lv.split(","):
			if opt.begins_with("dropcol="):
				drop = opt.trim_prefix("dropcol=").split("+")
		for k in sb.setting_count:
			var keep: Array[NodePath] = []
			for i in sb.get_collision_count(k):
				var np: NodePath = sb.get_collision_path(k, i)
				if not String(np.get_name(np.get_name_count() - 1)) in drop:
					keep.append(np)
			sb.set_collision_count(k, keep.size())
			for i in keep.size():
				sb.set_collision_path(k, i, keep[i])
		print("WASTATS dropped colliders ", drop)
	if lv.contains("nocc") and skel.get_node_or_null("ClothCollide") != null:
		(skel.get_node("ClothCollide") as SkeletonModifier3D).active = false
	if sb != null and lv.contains("world"):
		for k in sb.setting_count:
			sb.set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)
		print("WASTATS springs centred on the world origin")
	if sb != null and lv != "":
		for k in sb.setting_count:
			if fam != "all" and not String(sb.get_root_bone_name(k)).begins_with("Cloth_" + fam + "_"):
				continue
			for opt in lv.split(","):
				var kv := opt.split("=")
				match kv[0]:
					"world", "colr", "dropcol", "nocc":
						pass
					"nocol":
						sb.set_collision_count(k, 0)
					"stiff":
						sb.set_stiffness(k, float(kv[1]))
					"drag":
						sb.set_drag(k, float(kv[1]))
					"grav":
						sb.set_gravity(k, float(kv[1]))
					"rad":
						sb.set_radius(k, float(kv[1]))
	skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	skel.skeleton_updated.connect(_record)           # after the modifiers (the springs): advance() defers them to the end of the frame
	print("WASTATS bones ", skel.get_bone_count(), " springs ", sb != null, " clips ", clips.size())
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 34.0 if view != "close" and view != "lantern" and not view.begins_with("hand") else 26.0
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		var fam := ""
		if n.begins_with("Cloth_"):
			fam = n.get_slice("_", 1)
		elif n in ["Head", "LeftHand", "RightHand", "Hips", "Chest", "LeftFoot", "RightFoot", "Prop_Staff", "Prop_Lantern"]:
			fam = "body:" + n
		if fam != "":
			if not watch.has(fam):
				watch[fam] = []
			watch[fam].append(i)
			hist[i] = []
	started = true
	_begin(0)


func _begin(i: int) -> void:
	item = i
	item_t = 0.0
	next_cap = 0
	var s: Array = seq[i]
	row_files.append([])
	var nm := StringName(s[0])
	if rest:
		pass
	elif clips.has(nm):
		ap.play(nm, float(s[3]))
	else:
		print("WASTATS missing clip ", nm)


func _physics_process(_d: float) -> void:
	pass


func _process(_d: float) -> void:
	if Time.get_ticks_msec() > 240000:                  # never leave a window open
		push_error("WASTATS timed out")
		get_tree().quit(1)
		return
	if not started or item >= seq.size():
		return
	var dt := 1.0 / float(hz)
	var s: Array = seq[item]
	var nm := StringName(s[0])
	var info: Dictionary = AaaClips.clip_info(arch, nm)
	var spd := 0.0
	if float(s[2]) >= 0.0:
		spd = float(info.get(&"speed", 0.0)) * hips_ratio * float(s[2])
		if nm == &"air" or nm == &"air_fall" or nm == &"jump_run":
			spd = 4.0
	rig.position.z -= spd * dt
	if nm == &"turn_l" or nm == &"turn_r":
		rig.rotation.y += deg_to_rad(float(info.get(&"degrees", 80.0))) / float(info.get(&"length", 0.8)) * dt * (1.0 if nm == &"turn_l" else -1.0)
	look.call("tick", glow.x, glow.y, glow.z)
	ap.advance(dt)
	skel.advance(dt)
	item_t += dt
	# camera
	var c := rig.global_position + Vector3(0, 0.95, 0)
	var off: Vector3 = {"side": Vector3(3.9, 0.3, 0.0), "q34": Vector3(2.8, 0.4, -2.7), "front": Vector3(0.0, 0.3, -3.9), "back": Vector3(1.0, 0.4, 3.8),
		"close": Vector3(-1.3, 0.55, -1.6), "lantern": Vector3(-0.3, 0.0, -1.5), "legs": Vector3(1.0, 0.2, -1.5), "handr": Vector3(0.45, 0.28, -0.5), "handl": Vector3(-0.45, 0.28, -0.5)}[view]
	if view == "lantern":
		var lb := skel.find_bone("Prop_Lantern")
		($Lamp as Node3D).global_position = skel.to_global(skel.get_bone_global_pose(lb).origin) + rig.global_transform.basis * Vector3(0.05, 0.0, -0.35)
	if view == "close" or view == "lantern":
		c = rig.global_position + Vector3(0, 1.62, 0)
	elif view == "legs":
		c = rig.global_position + Vector3(0, 0.6, 0)
		off = rig.global_transform.basis * off
	elif view == "handr" or view == "handl":
		var hb := skel.find_bone("RightHand" if view == "handr" else "LeftHand")
		c = skel.to_global(skel.get_bone_global_pose(hb).origin)
		off = rig.global_transform.basis * off
	if cam_dist > 0.0:
		off = off.normalized() * cam_dist
	cam.global_position = c + off
	cam.look_at(c)
	if auto_lod:
		look.call("update_lod", skel, cam.global_position.distance_to(rig.global_position))
	($Warm as Node3D).global_position = rig.global_position + Vector3(-0.9, 1.0, -1.2)
	# captures: evenly through the item
	var n := int(s[4])
	var len_s: float = float(s[1])
	if not nocap and next_cap < n and item_t >= len_s * (float(next_cap) + 0.5) / float(n) - 0.0001:
		var p := ProjectSettings.globalize_path("res://shots/wa_%s_%s_%02d_%02d.png" % [tag, view, item, next_cap])
		var img := get_viewport().get_texture().get_image()
		if img == null or img.save_png(p) != OK:
			push_error("WASTATS capture failed, quitting")
			get_tree().quit(1)
			return
		row_files[item].append(p)
		next_cap += 1
	if item_t >= len_s:
		if item + 1 < seq.size():
			_begin(item + 1)
		else:
			item = seq.size()
			_finish()


func _record() -> void:
	if item >= seq.size():
		return
	for i: int in hist:
		(hist[i] as Array).append(skel.get_bone_global_pose(i).origin)
	hist_item.append(item)
	hist_it.append(item_t)


func _finish() -> void:
	_stats()
	_sheet()
	var cc := skel.get_node_or_null("ClothCollide")
	if cc != null:
		print("WASTATS soft collision: deepest penetration %.3f m, largest push applied %.3f m, deepest left inside %.3f m" % [cc.get("max_pen"), cc.get("max_shift"), cc.get("max_resid")])
		print("WASTATS ClothCollide cost %.1f us per update (%d updates)" % [float(cc.get("cost_usec")) / maxf(float(cc.get("updates")), 1.0), cc.get("updates")])
	print("WASTATS done ", tag, " ", view, " ", hz, "Hz")
	get_tree().quit()


func _stats() -> void:
	var dt := 1.0 / float(hz)
	var N := hist_item.size()
	for fam: String in watch:
		var acc: Array = []
		var worst := 0.0
		var worst_f := 0
		for bi: int in watch[fam]:
			var h: Array = hist[bi]
			for f in range(2, N):
				if hist_item[f] != hist_item[f - 2] or float(hist_it[f - 2]) < 0.3:      # the first 0.3 s of an item is the clip blend
					continue
				var a: float = (((h[f] as Vector3) - 2.0 * (h[f - 1] as Vector3) + (h[f - 2] as Vector3)) / (dt * dt)).length()
				acc.append(a)
				if a > worst:
					worst = a
					worst_f = f
		acc.sort()
		var p95: float = acc[int(acc.size() * 0.95)] if acc.size() > 0 else 0.0
		var p50: float = acc[int(acc.size() * 0.5)] if acc.size() > 0 else 0.0
		print("WASTATS %-16s p50 %7.2f p95 %7.2f peak %8.2f at frame %d (%s)" % [fam, p50, p95, worst, worst_f, seq[hist_item[worst_f]][0] if worst_f < N else "-"])


func _sheet() -> void:
	if nocap:
		return
	var all: Array = []
	for r in row_files.size():
		all.append_array(row_files[r])
	if all.is_empty():
		return
	var cols := 8 if all.size() > 8 else all.size()
	var tw := 210
	var th := 280
	var rows := (all.size() + cols - 1) / cols
	var sheet := Image.create(tw * cols, th * rows, false, Image.FORMAT_RGB8)
	for i in all.size():
		var im := Image.load_from_file(all[i])
		im.convert(Image.FORMAT_RGB8)
		im.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((i % cols) * tw, (i / cols) * th))
		DirAccess.remove_absolute(all[i])
	sheet.save_png(ProjectSettings.globalize_path("res://shots/wa_%s_%s_sheet.png" % [tag, view]))
