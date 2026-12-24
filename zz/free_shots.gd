extends Node
## Stills from a free camera in the real night (windowed; in memory only, saves held).
##   godot --path . res://zz/free_shots.tscn -- --out=<dir> [--tag=after] --view=name:cx:cy:cz:tx:ty:tz ...
##   --hit=m   a big hit spark m metres in front of the camera before each shot
##   --kindle   light every brazier first
##   --near=m   free what is drawn farther than m from every view before the first still (the whole world needs 18 GB in a software renderer)
##   --soft   for a software renderer: nothing 3D is drawn until the Realm is built; --size=WxH the window (1280x800)
##   --preset=0|1|2   the quality preset, in memory only (the lighting tiers: LightingQuality)
##   --stand=name:tx:tz:ty:dist:up:yawdeg   a stand-off view: look at the world point (tx, ground + ty) from dist m back
##       along bearing yawdeg (0 = camera south of the point, 90 = east of it) and up m higher; the eye is pushed
##       outward and up until it overlaps no collider, so a landmark shot never lands inside geometry
##   --backface-audit   single-sided meshes' back faces drawn magenta (an invisible triangle in the game); --landmarks adds four
##       views round each named landmark (zz/backface_audit.gd). Count the magenta in the stills. --no-flora hides the woods.
##   --hide=part   hide every mesh whose name holds `part` (repeatable): e.g. --hide=_far with --backface-audit
##   --ground-audit   every static mesh's foot against the land: the air under things (zz/ground_audit.gd -> <out>/ground_audit.txt)
##   --ground-grid=name:x0:z0:x1:z1:step   the land's height on a grid (RealmLand.height_at) -> <out>/grid_<name>.txt, for a model
##                    built in world coordinates against the ground (tools/blender/wonder_sky_chain.py's GROW)
## cx,cz / tx,tz are world xz; cy / ty are metres over the ground there (eye and look-at). Prints each
## view's ground heights and the terrain under the look-at point.
const Footing := preload("res://core/world/footing.gd")
const QuestProps := preload("res://core/story/quest_props.gd")
const SETTLE := 60
var audit := false                  ## --backface-audit: back faces of single-sided meshes drawn magenta (zz/backface_audit.gd)
var audit_landmarks := false
var audited := false
var _said := false
var ground_audit := false           ## --ground-audit: every static mesh's foot against the land (zz/ground_audit.gd), once, before the views
var ground_grids: Array[String] = []  ## --ground-grid=name:x0:z0:x1:z1:step
var near := 0.0                  ## --near=m
var soft := false                ## --soft: the 3D view stays off until the first still (a software renderer draws the loading frames for minutes)
var win := Vector2i(1280, 800)   ## --size=WxH
var no_flora := false               ## --no-flora: hide the Realm's flora (a landmark seen without the wood in front of it)        ## --landmarks: add four views round every wonder (with --backface-audit, the invisible-triangle tour)
var settle := SETTLE              ## --settle=frames held on a view before its still (a software renderer draws a frame in seconds)
var boot_wait := 600              ## --wait=frames after the Realm is built before the first view
var hide_names: Array[String] = []  ## --hide=part: meshes whose name holds `part` are hidden on every view (an audit's suspect)
var env_dump := false             ## --env: with each still, the Environment's fog, ambient and exposure, the moon's light and the sky's globals
var p: Player
var main: Node
var views: Array = []
var i := -1
var wait := 0
var out := "/tmp"
var tag := "shot"
var t := 0
var cam: Camera3D
var bell := Vector3.ZERO         ## --bell=x:z puts a bell prop on the ground there
var bell_kind := "bell"
var kindle := false               ## --kindle: every brazier in the world is lit first (Brazier.kindle_quiet)
var kindled := false
var vars: Array = []              ## --var=dress:0|1:skip:n per view (in order): Dress_* nodes shown, realm_ground dbg_skip
var hit := 0.0                    ## --hit=metres: a hit spark (Vfx.impact, big) goes off that far in front of the camera 3 frames before each shot
var lamp := false                ## --lamp: a lantern-warm light beside the bell
var sets: Array = []              ## --set=view:target.prop=value (look-dev A/B in one run): applied once when that view comes up, kept after
var _set_done := {}
var globals := {}                 ## --global=name:value (repeatable): a float shader global held each frame (e.g. wetness:0.9, frost:1)
var global_from := 0              ## --global-from=n: the globals hold from the n-th view on (0 = all)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	Travel.bosses_slain.clear()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--settle="):
			settle = int(a.trim_prefix("--settle="))
		elif a.begins_with("--wait="):
			boot_wait = int(a.trim_prefix("--wait="))
		elif a == "--backface-audit":
			audit = true
		elif a.begins_with("--near="):
			near = float(a.get_slice("=", 1))
		elif a == "--soft":
			soft = true
		elif a.begins_with("--size="):
			win = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
		elif a == "--landmarks":
			audit_landmarks = true
		elif a == "--no-flora":
			no_flora = true
		elif a == "--ground-audit":
			ground_audit = true
		elif a.begins_with("--ground-grid="):
			ground_grids.append(a.get_slice("=", 1))
		elif a == "--env":
			env_dump = true
		elif a.begins_with("--hide="):
			hide_names.append(a.get_slice("=", 1))
		elif a.begins_with("--var="):
			vars.append(a.trim_prefix("--var=").split(":"))
		elif a.begins_with("--hit="):
			hit = float(a.trim_prefix("--hit="))
		elif a == "--kindle":
			kindle = true
		elif a.begins_with("--global="):
			var gv := a.trim_prefix("--global=").split(":")
			globals[gv[0]] = float(gv[1])
		elif a.begins_with("--global-from="):
			global_from = int(a.trim_prefix("--global-from="))
		elif a == "--lamp":
			lamp = true
		elif a.begins_with("--preset="):
			Settings.set_preset_fields(int(a.trim_prefix("--preset=")))   # in memory only (look-dev at a tier)
		elif a.begins_with("--bell="):
			var g := a.trim_prefix("--bell=").split(":")
			bell = Vector3(float(g[0]), 0.0, float(g[1]))
			if g.size() > 2:
				bell_kind = g[2]
			if g.size() > 3:
				bell.y = float(g[3])
		elif a.begins_with("--stand="):
			var g2 := a.trim_prefix("--stand=").split(":")
			views.append([g2[0], Vector3(float(g2[1]), float(g2[4]), float(g2[2])), Vector3(float(g2[1]), float(g2[3]), float(g2[2])), float(g2[5]), float(g2[6])])
		elif a.begins_with("--set="):
			sets.append(a.trim_prefix("--set="))
		elif a.begins_with("--view="):
			var f := a.trim_prefix("--view=").split(":")
			views.append([f[0], Vector3(float(f[1]), float(f[2]), float(f[3])), Vector3(float(f[4]), float(f[5]), float(f[6]))])
	get_window().size = win
	get_viewport().disable_3d = soft
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _ground(x: float, z: float) -> float:
	return Footing.terrain_y((main as Node3D).get_world_3d().direct_space_state, x, z, 0.0)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)        # (the step rays the world: with physics on its own thread, in the physics window)


func _frame_step(_d: float) -> void:
	t += 1
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not main.has_meta("realm_done") or t < boot_wait:
		return
	if not _said:
		_said = true
		print("FREESHOT mem: heap %d MB, video %d MB (textures %d, buffers %d), %d nodes" % [OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576,
			int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576, int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / 1048576, get_tree().get_node_count()])
	(p.get_node("Visual") as Node3D).visible = false
	if near > 0.0:
		_keep_near(near)
		near = 0.0
		return
	get_viewport().disable_3d = false
	if no_flora:
		var fl := get_tree().root.find_child("RealmFlora", true, false) as Node3D
		if fl != null and fl.visible:
			fl.visible = false
	if ground_audit:
		ground_audit = false
		load("res://zz/ground_audit.gd").run(get_tree(), out.path_join("ground_audit.txt"))
	for g in ground_grids:
		load("res://zz/ground_audit.gd").grid(g, out)
	ground_grids.clear()
	if (audit or audit_landmarks) and not audited:
		audited = true
		var BA := load("res://zz/backface_audit.gd")
		if audit:
			BA.apply(get_tree())
			BA.plain(get_tree())
		if audit_landmarks:
			views.append_array(BA.landmark_views())
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		(n as Node).queue_free()
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if String(c.name) != "Grade":
			(c as CanvasLayer).visible = false
	if kindle and not kindled:
		kindled = true
		for n in get_tree().root.find_children("*", "Brazier", true, false):
			(n as Brazier).kindle_quiet()
	if cam == null and bell != Vector3.ZERO:
		if bell.y == 0.0:
			bell.y = _ground(bell.x, bell.z)
		QuestProps.make(main as Node3D, "TestBell", bell_kind, Transform3D(Basis.IDENTITY, bell))
		if lamp:
			var ol := OmniLight3D.new()
			ol.light_color = Color(1.0, 0.68, 0.36)
			ol.light_energy = 1.6
			ol.omni_range = 7.0
			main.add_child(ol)
			ol.global_position = bell + Vector3(1.4, 1.3, 1.2)
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 70.0
		cam.near = 0.08
		add_child(cam)
		cam.make_current()
	if i >= global_from:
		for gname: String in globals:
			RenderingServer.global_shader_parameter_set(gname, globals[gname])
	if i >= 0 and i < views.size():
		_hold()
		_apply_var()
		_apply_sets()
		for part: String in hide_names:                 # every frame: streamed tiles come and go
			for n in get_tree().root.find_children("*" + part + "*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).visible = false
	if wait > 0:
		wait -= 1
		if hit > 0.0 and wait == 3 and i >= 0:
			var at := cam.global_position - cam.global_basis.z * hit
			Vfx.impact(at, Color(1.0, 0.62, 0.3), cam.global_basis.z, true)
		return
	if i >= 0:
		var path := out.path_join("%s_%s.png" % [views[i][0], tag])
		get_viewport().get_texture().get_image().save_png(path)
		print("FREESHOT ", path)
		if env_dump:
			_env_dump(String(views[i][0]))
	i += 1
	if audit:
		load("res://zz/backface_audit.gd").plain(get_tree())     # (the night's systems put the grade and fog back)
	if i >= views.size():
		if audit:
			load("res://zz/backface_audit.gd").dump(out.path_join("backface_ids.txt"))
		print("FREESHOTS done")
		get_tree().quit()
		return
	_hold()
	wait = settle


func _keep_near(r: float) -> void:
	var gone := 0
	var kept := 0
	for n in main.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g is Label3D or not is_instance_valid(g):
			continue
		var b := g.global_transform * g.get_aabb()
		var c := b.get_center()
		var ext := Vector2(b.size.x, b.size.z).length() * 0.5
		var close := ext > 400.0
		for v: Array in views:
			var e := v[1] as Vector3
			if Vector2(c.x - e.x, c.z - e.z).length() < r + ext:
				close = true
		if close:
			kept += 1
		else:
			gone += 1
			g.queue_free()
	print("FREESHOT near %.0f m: %d kept, %d freed" % [r, kept, gone])


## --set=view:target.prop=value, target env (the WorldEnvironment's), moon, fill (NightFill), grade (the grade material), sky (its
## material) or global (a shader global); value a float, or r,g,b for a colour / vec3. Memory only.
func _apply_sets() -> void:
	if _set_done.has(i):
		return
	_set_done[i] = true
	for st: String in sets:
		var view := st.get_slice(":", 0)
		if view != String(views[i][0]):
			continue
		var rest := st.trim_prefix(view + ":")
		var lhs := rest.get_slice("=", 0)
		var raw := rest.get_slice("=", 1)
		var tgt := lhs.get_slice(".", 0)
		var prop := lhs.trim_prefix(tgt + ".")
		var val: Variant = float(raw)
		if raw.contains(","):
			var c := raw.split(",")
			val = Color(float(c[0]), float(c[1]), float(c[2])) if tgt != "grade" else Vector3(float(c[0]), float(c[1]), float(c[2]))
		var obj: Object = null
		match tgt:
			"env":
				obj = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
			"moon":
				obj = main.get_node_or_null("Moon")
			"fill":
				obj = main.find_child("NightFill", true, false)
			"air":
				obj = main.find_child("NightAir", true, false)
			"airmat":
				var na := main.find_child("NightAir", true, false)
				var hz := na.get_node_or_null("CanopyHaze") as FogVolume if na != null else null
				if hz != null:
					(hz.material as ShaderMaterial).set_shader_parameter(prop, val if not (val is Color) else Vector3(val.r, val.g, val.b))
				continue
			"grade":
				var rect := main.get_node_or_null("Grade/Rect") as ColorRect
				if rect != null and rect.material is ShaderMaterial:
					(rect.material as ShaderMaterial).set_shader_parameter(prop, val)
				continue
			"rs":
				if prop == "fog_filter":
					RenderingServer.environment_set_volumetric_fog_filter_active(float(raw) > 0.5)
				elif prop == "fog_grid":                 # --set=v:rs.fog_grid=96x64 (raw, not split above: no comma)
					RenderingServer.environment_set_volumetric_fog_volume_size(int(raw.get_slice("x", 0)), int(raw.get_slice("x", 1)))
				continue
			"global":
				RenderingServer.global_shader_parameter_set(StringName(prop), val)
				continue
		if obj != null:
			obj.set(prop, val)
			print("SET ", view, " ", tgt, ".", prop, " = ", val)


func _apply_var() -> void:
	if i < 0 or i >= vars.size():
		return
	var v: PackedStringArray = vars[i]
	for n in get_tree().root.find_children("Dress_*", "Node3D", true, false):
		(n as Node3D).visible = v[1] != "0"
	for m in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var sm := (m as MeshInstance3D).material_override as ShaderMaterial
		if sm == null and (m as MeshInstance3D).mesh != null and (m as MeshInstance3D).mesh.get_surface_count() > 0:
			sm = (m as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if sm != null and sm.shader != null and sm.shader.resource_path.get_file().begins_with("realm_ground") and not sm.shader.resource_path.contains("water"):
			# (30 Nov, LL-39: dbg_skip / dbg_view live only in the debug copy of the ground shader now; fix_08_visuals.md)
			if not sm.shader.resource_path.ends_with("realm_ground_debug.gdshader"):
				sm.shader = load("res://world/realm/realm_ground_debug.gdshader") as Shader
			sm.set_shader_parameter("dbg_skip", int(v[3]))
			sm.set_shader_parameter("dbg_view", int(v[4]) if v.size() > 4 else 0)     # (a 5th field: the ground's false-colour layer view)


func _hold() -> void:
	var v: Array = views[i]
	var a := v[1] as Vector3
	var b := v[2] as Vector3
	var eye := Vector3(a.x, _ground(a.x, a.z) + a.y, a.z)
	var tgt := Vector3(b.x, _ground(b.x, b.z) + b.y, b.z)
	if v.size() > 3:
		# stand-off: a = (tx, dist, tz), b = (tx, ty, tz), v[3] = up, v[4] = bearing in degrees
		var yaw := deg_to_rad(float(v[4]))
		var dist := a.y
		eye = tgt + Vector3(sin(yaw) * dist, float(v[3]), cos(yaw) * dist)
		# push the eye out of any collider (a wall, trunk, roof or the ground it landed in): outward and up until a
		# 0.7 m sphere at the eye overlaps nothing
		var sq := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.7
		sq.shape = sph
		sq.collision_mask = 1
		var out_dir := Vector3(sin(yaw), 0.0, cos(yaw))
		var space := (main as Node3D).get_world_3d().direct_space_state
		for _k in 40:
			sq.transform = Transform3D(Basis.IDENTITY, eye)
			if space.intersect_shape(sq, 1).is_empty():
				break
			eye += out_dir * 3.0 + Vector3.UP * 1.5
		var gy := _ground(eye.x, eye.z)
		if eye.y < gy + 1.2:
			eye.y = gy + 1.2
	p.global_position = Vector3(a.x, eye.y - 3.0, a.z) if i < 0 else p.global_position
	cam.global_position = eye
	cam.look_at(tgt, Vector3.UP)
	# keep the player (and the streaming around it) at the view
	p.global_position = Vector3(a.x, eye.y + 0.5, a.z)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()


## --env: what the frame's air was when the still was taken (the night's systems move these all night).
func _env_dump(view: String) -> void:
	var e := (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var moon := main.get_node_or_null("Moon") as DirectionalLight3D
	print("ENVDUMP %s fog: colour %s x %.2f, density %.3f, begin %.1f end %.0f curve %.2f, aerial %.2f, sky_affect %.2f, sun_scatter %.2f, height %.1f x %.4f" % [view,
		e.fog_light_color, e.fog_light_energy, e.fog_density, e.fog_depth_begin, e.fog_depth_end, e.fog_depth_curve, e.fog_aerial_perspective, e.fog_sky_affect, e.fog_sun_scatter,
		e.fog_height, e.fog_height_density])
	print("ENVDUMP %s volumetric: on %s density %.4f albedo %s emission %s x %.2f, length %.0f, aniso %.2f, sky_affect %.2f, inject %.2f" % [view, e.volumetric_fog_enabled,
		e.volumetric_fog_density, e.volumetric_fog_albedo, e.volumetric_fog_emission, e.volumetric_fog_emission_energy, e.volumetric_fog_length, e.volumetric_fog_anisotropy,
		e.volumetric_fog_sky_affect, e.volumetric_fog_ambient_inject])
	print("ENVDUMP %s light: ambient %s x %.3f (sky share %.2f), exposure %.2f, glow %s x %.2f; moon %s x %.2f (fog x %.2f)" % [view, e.ambient_light_color, e.ambient_light_energy,
		e.ambient_light_sky_contribution, e.tonemap_exposure, e.glow_enabled, e.glow_intensity, moon.light_color if moon != null else Color.BLACK,
		moon.light_energy if moon != null else 0.0, moon.light_volumetric_fog_energy if moon != null else 0.0])
	var gl := ""
	for g: String in ["sky_dim", "sky_dawn", "sky_cloud_cover", "sky_moon_glow", "sky_aurora", "wetness", "frost", "wind_strength"]:
		gl += "%s %s  " % [g, str(RenderingServer.global_shader_parameter_get(g))]
	print("ENVDUMP %s globals: %s" % [view, gl])
