extends Node
## Close stills of placed things in the built night: a kit prop batch by name (the first instance of the MultiMesh
## `Prop_<file>`, read from its `cpu_buffer` meta) or a ground point. Boots world/main.tscn, sets the wanderer down nearby,
## shoots from its own camera with a lamp at the camera (a look at the models, not the night's grade). 30 Nov: for the
## model check's code-built swaps (yards, Hearthward's waystone).
##   tools/run_capture.sh godot --path . res://tools/spot_shot.tscn -- --spots=mm:trough,mm:tavern_table,at:4.6:6.0 [--tag=a]
##   (mm:<file>[:n] the n-th batch of that name; at:<x>:<z> a ground point; look:<x>:<z>:<yaw>:<pitch> the eye on the ground there; tree:<id>:<x>:<z>:<dist>:<pitch>
##   under the <id> tree nearest (x, z), looking up its trunk; keep:<n>:<ex>:<ey>:<ez>:<tx>:<ty>:<tz> an eye and a target in
##   the n-th Wardens' keep's own frame (wardens_line.gd: origin the hall's floor datum, -x the door); probe:<n> walks a capsule up that
##   keep's stairs and out on its deck, printing every overlap; eye:<ex>:<ey>:<ez>:<tx>:<ty>:<tz> a world eye and target, each y over the ground
##   there; wye:<ex>:<ey>:<ez>:<tx>:<ty>:<tz> the same with y absolute (inside a roofed room); mv:<file>:<n>:<dist>:<up> the n-th
##   merged kit batch Props_<file>'s first vertex from <dist> off at <up>; raw:<glob>:<n>:<dist>:<up> the same for the n-th MultiMesh
##   named <glob> (its first instance); fire:<name>[:<dist>] a three-quarter look at that brazier where it was set down. --lit=<fire>,.. kindles those fires,
##   lamp:<look>[:n] lights the n-th Lamp of that look and looks closely at its flame; post:<fire> a close look at that fire's ember post's cage; use:<fire> stands the wanderer at that fire's ember post, presses use and shoots the menu it opens (the overlay kept);
##   flights: every stair flight built this boot (OssKit.record's registry, kit-local -> world, plus WorldLanes' flight sites; a
##   cached kit lays none) from the side at eye height and from low on the other side, each printed as SPOT_FLIGHT <shot> <name>;
##   stand:<x>:<z>[:<ex>:<ey>:<ez>] sets the wanderer on the land there (under any stone: a stone with no collider shows him standing in it), the camera at that eye when given;
##   cave:<i>[:<v>[:<yaw>[:<pitch>]]] the wanderer in cave i v m past its stair's foot (caves.gd), the camera 2.4 m behind him at 1.6 m;
##   site:<name>[:<dist>] a registered site's middle (a hermit's place: wonder_hermit_<n>) from dist m off at 3 m;
##   walk:<cave i | hall id> a capsule down that stair into the first chamber, every overlap printed (SPOT_WALK);
##   --nolamp drops the camera's lamp (the night's own light). Every CanvasLayer (lore cards, the opening's bars) is hidden.) Output: shots/spot_<tag>_<n>.png. Quits when done.

var main: Node
var p: Player
var t := 0.0
var phase := "load"
var tag := "a"
var specs := PackedStringArray()
var jobs: Array = []
var _targeted := false                  ## the specs' spots are worked out (_physics_process)
var cam: Camera3D
var shot := 0
var probes: Array = []                  ## keep numbers (probe:) and cave ids (walk:)
var lit := PackedStringArray()
var lamp_on := true
var using: Node3D                        ## the ember post a use: job stands at
const RealmLandH := preload("res://core/world/realm/realm_land.gd")
const GradeVariants := preload("res://tools/grade_variants.gd")
var variants := PackedStringArray()      ## --vars=cur,nofog,..: each spot shot once per look (grade_variants.gd), spot_<tag>_<n>_<look>.png
var _vi := 0
var _wait := 1.2                         ## s a look settles before its still (a weather: WX_SETTLE)
var _wx_now := "clear"                   ## the weather a look is shot in (w:<name> looks switch it; the still's name carries it)
const WX_SETTLE := 25.0
const WX_KIND := {"rain": "torrential_rain", "fogbank": "fog_bank"}   ## w:<name> -> a director kind (else a weather.gd front)
var keep_grade := false                 ## --grade: the Grade layer stays shown (else hidden with every CanvasLayer: an ungraded look)
var wx := ""                             ## --wx=<front>: the weather forced at load (weather.gd FRONTS, e.g. clear); each shot prints SPOT_WX


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000                  # last in the frame: grade_variants.tick tints over what the weather wrote this frame
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--spots="):
			specs = a.trim_prefix("--spots=").split(",")
		elif a.begins_with("--lit="):
			lit = a.trim_prefix("--lit=").split(",")
		elif a.begins_with("--vars="):
			variants = a.trim_prefix("--vars=").split(",")
		elif a == "--grade":
			keep_grade = true
		elif a.begins_with("--wx="):
			wx = a.trim_prefix("--wx=")
		elif a == "--nolamp":
			lamp_on = false
	if "flights" in specs:
		OssKit.record = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _ground(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -200.0, z))
	var space := p.get_world_3d().direct_space_state if p != null else null
	var hit := space.intersect_ray(q) if space != null else {}
	# (outside the physics step the space is locked and the ray comes back empty: the land's own height, not 0)
	return float((hit.position as Vector3).y) if not hit.is_empty() else RealmLandH.height_at(x, z)


func _target(spec: String) -> Variant:
	var bits := spec.split(":")
	if bits[0] == "keep":
		var kx := _keep(int(bits[1]))
		if kx == Transform3D():
			return null
		return [kx * Vector3(float(bits[2]), float(bits[3]), float(bits[4])), kx * Vector3(float(bits[5]), float(bits[6]), float(bits[7]))]
	if bits[0] == "probe":
		probes.append(int(bits[1]))          # (run in the physics step: _physics_process)
		return null
	if bits[0] == "look":                    # look:<x>:<z>:<yaw deg>:<pitch deg>: the wanderer's eye (1.7 m) on the ground, turned and tilted
		var e := Vector3(float(bits[1]), 0.0, float(bits[2]))
		e.y = _ground(e.x, e.z) + 1.7
		var yw := deg_to_rad(float(bits[3]))
		var pt := deg_to_rad(float(bits[4]))
		return [e, e + Vector3(sin(yw) * cos(pt), sin(pt), cos(yw) * cos(pt))]
	if bits[0] == "wye":                     # wye:<ex>:<ey>:<ez>:<tx>:<ty>:<tz>: a world eye and target, y absolute (inside a roofed room)
		return [Vector3(float(bits[1]), float(bits[2]), float(bits[3])), Vector3(float(bits[4]), float(bits[5]), float(bits[6]))]
	if bits[0] == "mv":                      # mv:<file>:<n>:<dist>:<up>: the n-th merged batch Props_<file> (kit_batches), aimed at
		var hits := get_tree().root.find_children("Props_" + bits[1] + "*", "MeshInstance3D", true, false)   # its first vertex
		var mi := hits[int(bits[2])] as MeshInstance3D if hits.size() > int(bits[2]) else null
		if mi == null or mi.mesh == null:
			push_warning("SPOT_SHOT no merged batch Props_" + bits[1])
			return null
		var c: Vector3 = mi.global_transform * (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0]
		var d := float(bits[3])
		return [c + Vector3(d * 0.7, float(bits[4]), d * 0.7), c + Vector3.UP * 0.3]
	if bits[0] == "raw":                     # raw:<glob>:<n>:<dist>:<up>: the n-th MultiMesh named <glob> (a lore kit's S<n>_bench), its first instance
		var mms := get_tree().root.find_children(bits[1], "MultiMeshInstance3D", true, false)
		var mmi := mms[int(bits[2])] as MultiMeshInstance3D if mms.size() > int(bits[2]) else null
		if mmi == null or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
			push_warning("SPOT_SHOT no multimesh " + bits[1])
			return null
		var c := mmi.global_transform * mmi.multimesh.get_instance_transform(0).origin
		var d := float(bits[3])
		return [c + Vector3(d * 0.7, float(bits[4]), d * 0.7), c + Vector3.UP * 0.35]
	if bits[0] == "eye":
		var e := Vector3(float(bits[1]), float(bits[2]), float(bits[3]))
		var g := Vector3(float(bits[4]), float(bits[5]), float(bits[6]))
		e.y += _ground(e.x, e.z)
		g.y += _ground(g.x, g.z)
		return [e, g]
	if bits[0] == "fire":
		var b := get_tree().root.find_child(bits[1], true, false) as Node3D
		if b == null:
			push_warning("SPOT_SHOT no fire " + bits[1])
			return null
		var dist := float(bits[2]) if bits.size() > 2 else 4.5
		var c := b.global_position
		return [c + b.global_basis * (Vector3(0.55, 0.0, 0.85).normalized() * dist) + Vector3.UP * 2.2, c + Vector3.UP * 0.6]
	if bits[0] == "lamp":
		var nth := int(bits[2]) if bits.size() > 2 else 0
		for n in get_tree().get_nodes_in_group(Lamp.GROUP):
			var lm := n as Lamp
			if lm == null or lm.look != bits[1] or lm.free_niche:
				continue
			if nth > 0:
				nth -= 1
				continue
			lm.light_from_leader(false)
			var f: Vector3 = lm.global_transform * (lm.get("_flame_at") as Vector3)
			var side := lm.global_basis.z * Vector3(1.0, 0.0, 1.0)
			return [f + side.normalized() * 0.75 + Vector3.UP * 0.08, f + Vector3.UP * 0.06]
		return null
	if bits[0] == "post":
		var fb := get_tree().root.find_child(bits[1], true, false)
		var pp := fb.get_node_or_null("EmberPost") as Node3D if fb != null else null
		return {"post": pp} if pp != null else null      # (framed when its turn comes: the post seats itself after the build)
	if bits[0] == "use":
		var fu := get_tree().root.find_child(bits[1], true, false)
		var post := fu.get_node_or_null("EmberPost") as Node3D if fu != null else null
		if post == null:
			push_warning("SPOT_SHOT no post at " + bits[1])
			return null
		return {"use": post}
	if bits[0] == "list":                    # list:<x0>:<z0>:<x1>:<z1>: every mesh and MultiMesh instance drawn there (best with --no-static-draws)
		_list(Rect2(float(bits[1]), float(bits[2]), float(bits[3]) - float(bits[1]), float(bits[4]) - float(bits[2])))
		return null
	if bits[0] == "lod0":                    # lod0:<x>:<z>: print how far each tree kind's LOD0 bark reaches and how many trees stand inside it there
		var at := Vector2(float(bits[1]), float(bits[2]))
		var trees := 0
		var tris := 0
		var reach := {}
		for n in get_tree().root.find_children("Flora_*_s", "MultiMeshInstance3D", true, false):
			var mmi := n as MultiMeshInstance3D
			var sm := mmi.material_override as ShaderMaterial
			if sm == null or not mmi.has_meta(&"authored"):
				continue
			var band: Vector4 = sm.get_shader_parameter(&"lod_band")
			var buf: PackedFloat32Array = mmi.multimesh.get_meta("cpu_buffer", PackedFloat32Array())
			var t := 0
			for k in mmi.multimesh.mesh.get_surface_count():
				t += mmi.multimesh.mesh.surface_get_array_index_len(k) / 3
			reach[String(mmi.name).trim_prefix("Flora_").trim_suffix("_s")] = band.w
			for k in buf.size() / 16:
				var o := mmi.global_transform * Vector3(buf[k * 16 + 3], buf[k * 16 + 7], buf[k * 16 + 11])
				if Vector2(o.x, o.z).distance_to(at) < band.w:
					trees += 1
					tris += t
		print("SPOT_LOD0 at %s: %d trees inside their LOD0 reach, %d bark triangles; reach by kind %s" % [at, trees, tris, reach])
		return null
	if bits[0] == "tree":                    # tree:<id>:<x>:<z>:<dist>:<pitch deg>: under the <id> tree nearest (x, z), dist m off its trunk, looking up at it
		var near := Vector2(float(bits[2]), float(bits[3]))
		var best := INF
		var at: Variant = null
		for n in get_tree().root.find_children("Flora_%s_s" % bits[1], "MultiMeshInstance3D", true, false):
			var mmi := n as MultiMeshInstance3D
			var buf: PackedFloat32Array = mmi.multimesh.get_meta("cpu_buffer", PackedFloat32Array())
			for k in buf.size() / 16:
				var o := mmi.global_transform * Vector3(buf[k * 16 + 3], buf[k * 16 + 7], buf[k * 16 + 11])
				var dd := Vector2(o.x, o.z).distance_to(near)
				if dd < best:
					best = dd
					at = [o, Vector3(buf[k * 16], 0.0, buf[k * 16 + 8]).normalized()]
		if at == null:
			push_warning("SPOT_SHOT no tree " + bits[1])
			return null
		var root: Vector3 = at[0]
		var e: Vector3 = root + (at[1] as Vector3) * float(bits[4]) + Vector3.UP * 1.7
		return [e, root + Vector3.UP * (1.7 + float(bits[4]) * tan(deg_to_rad(float(bits[5]))))]
	if bits[0] == "stand":                   # stand:<x>:<z>: the wanderer set on the LAND there (under any stone), seen from 3.5 m: a walk-in shows him in it
		var sx := float(bits[1])
		var sz := float(bits[2])
		var job := {"stand": Vector3(sx, RealmLayout.ground(p.get_world_3d().direct_space_state, sx, sz) + 0.05, sz)}
		if bits.size() >= 6:                 # stand:<x>:<z>:<ex>:<ey>:<ez>: the camera at that world eye (ey over the ground there) looking at him
			job["eye"] = Vector3(float(bits[3]), _ground(float(bits[3]), float(bits[5])) + float(bits[4]), float(bits[5]))
		return job
	if bits[0] == "cave":                    # cave:<i>[:<v>[:<yaw deg>[:<pitch deg>]]]: the wanderer in cave i (caves.gd frame: v metres past the stair's foot; v < 0 on the stair, v <= -99 at its head), the camera 2.4 m behind him at 1.6 m, turned yaw off the cave's way and tilted pitch
		var cf := _cave_frame(bits[1])
		if cf.is_empty():
			return null
		var o: Vector3 = cf.o
		var fw: Vector3 = cf.fw
		var run: float = cf.run
		var v := maxf(float(bits[2]) if bits.size() > 2 else 0.5, -run + 1.0)
		var st := o + fw * (run + v)
		st.y = (float(cf.fy) if v >= 0.0 else lerpf(o.y, float(cf.fy), (run + v) / run) + 0.22) + 0.05
		var yw := deg_to_rad(float(bits[3])) if bits.size() > 3 else 0.0
		var pt := deg_to_rad(float(bits[4])) if bits.size() > 4 else 0.0
		var look := fw.rotated(Vector3.UP, yw)
		var eye := st - fw * 2.4 + Vector3.UP * (1.6 + (maxf(0.0, 2.4 - v) * 0.6 if v >= 0.0 else 2.4 * (o.y - float(cf.fy)) / run))
		return {"stand": st, "eye": eye, "look": eye + (look * cos(pt) + Vector3.UP * sin(pt)) * 10.0}
	if bits[0] == "site":                    # site:<name>[:<dist>]: a registered site's middle (WorldLanes.sites) from dist m off at 3 m (a hermit's place: wonder_hermit_<n>)
		for st: Dictionary in WorldLanes.sites:
			if String(st.name) == bits[1]:
				var sc: Vector2 = (st.rect as Rect2).get_center()
				var sd := float(bits[2]) if bits.size() > 2 else 9.0
				var g := Vector3(sc.x, _ground(sc.x, sc.y) + 1.0, sc.y)
				var e := Vector3(sc.x + sd * 0.7, 0.0, sc.y + sd * 0.7)
				e.y = _ground(e.x, e.z) + 3.0
				return [e, g]
		push_warning("SPOT_SHOT no site " + bits[1])
		return null
	if bits[0] == "walk":                    # walk:<cave i | hall id>: a capsule the wanderer's size down the stair and 8 m into the first chamber, every overlap printed
		probes.append(bits[1])
		return null
	if bits[0] == "at":
		var x := float(bits[1])
		var z := float(bits[2])
		return Vector3(x, _ground(x, z), z)
	var want := "Prop_" + bits[1]
	var nth := int(bits[2]) if bits.size() > 2 else 0
	for n in get_tree().root.find_children(want + "*", "MultiMeshInstance3D", true, false):
		if nth > 0:
			nth -= 1
			continue
		var mmi := n as MultiMeshInstance3D
		var buf: PackedFloat32Array = mmi.multimesh.get_meta("cpu_buffer", PackedFloat32Array())
		if buf.size() < 12:
			continue
		return mmi.global_transform * Vector3(buf[3], buf[7], buf[11])
	push_warning("SPOT_SHOT no batch " + want)
	return null


func _list(r: Rect2) -> void:
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var mesh: Mesh = null
		var pts: Array[Vector3] = []
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			var mm := (g as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
				pts.append(g.global_transform * mm.get_instance_transform(i).origin)
		elif g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			pts.append(g.global_transform * g.get_aabb().get_center())
		var hit := pts.filter(func(q: Vector3) -> bool: return r.has_point(Vector2(q.x, q.z)))
		if hit.is_empty() or mesh == null:
			continue
		var mats := []
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			mats.append(m.resource_name if m != null and m.resource_name != "" else (m.resource_path.get_file() if m != null else "-"))
		print("SPOT_LIST %s | %s | %s | %d at %s | aabb %s | %s" % [str(g.get_path()).right(90), mesh.resource_name, mesh.resource_path, hit.size(),
			(hit[0] as Vector3).snapped(Vector3.ONE * 0.1), mesh.get_aabb().size.snapped(Vector3.ONE * 0.01), mats])


func _process(delta: float) -> void:
	t += delta
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	match phase:
		"load":
			if not _targeted:
				return                                  # (the spots are worked out in _physics_process: its rays find roofs and rocks)
			for n in lit:
				var fb := get_tree().root.find_child(n, true, false)
				if fb != null and fb.has_method("kindle_quiet"):
					fb.call("kindle_quiet")
			var w := _weather()
			if wx != "" and w != null:
				w.call("force", wx, true)
			cam = Camera3D.new()
			cam.fov = 60.0
			get_tree().root.add_child(cam)
			var lamp := OmniLight3D.new()
			lamp.light_energy = 1.8
			lamp.omni_range = 12.0
			lamp.visible = lamp_on
			cam.add_child(lamp)
			_next()
		"stream":
			if t > 6.0:
				phase = "shoot"
				t = 0.0
				if using != null:
					var sn := p.get_node_or_null("InteractSensor") as Area3D
					var pa := using.get_node_or_null("InteractSense") as Area3D
					print("SPOT_USE sensor %s monitoring %s overlaps %s; post area %s layer %d at %s" % [sn, sn.monitoring if sn else false,
						sn.get_overlapping_areas().size() if sn else -1, pa, pa.collision_layer if pa else -1, pa.global_position if pa else Vector3.ZERO])
					print("SPOT_USE near %s, post %.2f m off, post can_interact %s" % [p.interaction._interact_near, p.global_position.distance_to(using.global_position), using.call("can_interact")])
					var it: Variant = p.get("_interact_target")
					print("SPOT_USE target: %s (can_interact %s)" % [it, (it as Interactable).can_interact() if it is Interactable else false])
					p.interaction._try_interact()
					return
				for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
					(cl as CanvasLayer).visible = keep_grade and cl.name == &"Grade"
				if not variants.is_empty():
					_vi = 0
					_start_look()
		"shoot":
			if not variants.is_empty():
				GradeVariants.tick(self)
				if not cam.current:
					cam.make_current()           # (the follow camera takes the view back some seconds after a teleport)
				if t <= _wait:
					return
				var look := variants[_vi]
				if not look.begins_with("w:"):
					var vp := "res://shots/spot_%s_%d_%s_%s.png" % [tag, shot, _wx_now, look]
					get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(vp))
					print("SPOT_SHOT saved ", vp)
					GradeVariants.apply(self, look, false)
				_vi += 1
				if _vi < variants.size():
					_start_look()
					return
				shot += 1
				_next()
				return
			if t > 1.0:
				var path := "res://shots/spot_%s_%d.png" % [tag, shot]
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
				print("SPOT_SHOT saved ", path)
				var w := _weather()
				print("SPOT_WX %s %s" % [w.get("front") if w != null else "-", w.get("state") if w != null else "-"])   # (no global_shader_parameter_get: it syncs the render thread; a Metal crash mid-tour, 1 Dec)
				_shelter_line(w)
				if using != null:
					var road := get_tree().current_scene.get_node_or_null("FireRoad") if get_tree().current_scene else null
					print("SPOT_USE Ember Road open: %s" % (road != null and bool(road.call("is_open"))))
					using = null
				shot += 1
				_next()


func _physics_process(_dt: float) -> void:
	if phase == "load" and not _targeted and p != null and main.has_meta("realm_done"):
		# the look:/at: spots here, not in _process: there the space is locked, _ground fell back to the land, and an eye under a
		# roof or on a keep floor stood inside the stone (1 Dec audit 14)
		_targeted = true
		for s in specs:
			if s == "flights":
				_flights()
				continue
			var at: Variant = _target(s)
			print("SPOT_SHOT %s -> %s" % [s, at])
			if at != null:
				jobs.append(at)
	if phase != "load" and not probes.is_empty():
		var pn: Variant = probes.pop_front()
		if pn is String:
			_walk(pn)
		else:
			_probe(_keep(int(pn)), int(pn))
		if probes.is_empty() and jobs.is_empty():
			print("SPOT_SHOT done")
			get_tree().quit()


func _next() -> void:
	if jobs.is_empty():
		if not probes.is_empty():
			phase = "stream"             # (the probes run in the physics steps; come back when they are done)
			t = -1000.0
			return
		print("SPOT_SHOT done")
		get_tree().quit()
		return
	var job: Variant = jobs.pop_front()
	# (15 Dec: a forced front lasts 150 s and a 40-spot tour lasts 280: the second half of every long tour was shot in whatever came
	# next, a mist as often as not.) Each spot forces --wx again, unless a w: look has moved the weather on
	var wn := _weather()
	if wx != "" and wn != null and _wx_now == "clear":
		wn.call("force", wx, true)
	if job is Dictionary and (job as Dictionary).has("post"):
		var pt: Node3D = job.post
		job = [pt.global_transform * Vector3(1.7, 2.3, 1.3), pt.global_transform * Vector3(0.62, 1.95, 0.0)]
	if job is Dictionary and (job as Dictionary).has("stand"):
		var st: Vector3 = job.stand
		p.teleport(st)
		cam.global_position = job.get("eye", st + Vector3(2.6, 1.9, 2.6))
		cam.look_at(job.get("look", st + Vector3.UP * 0.9), Vector3.UP)
	elif job is Dictionary:
		using = job.use
		var post: Node3D = using
		var out := (post.global_position - (post.get_parent() as Node3D).global_position) * Vector3(1.0, 0.0, 1.0)
		p.teleport(post.global_position + out.normalized() * 0.9 + Vector3.UP * 0.3)
		cam.global_position = post.global_position + out.normalized() * 3.5 + Vector3.UP * 2.0
		cam.look_at(post.global_position + Vector3.UP * 1.2, Vector3.UP)
	elif job is Array:
		var back := ((job[0] as Vector3) - (job[1] as Vector3)) * Vector3(1.0, 0.0, 1.0)
		p.teleport((job[0] as Vector3) + back.normalized() * 14.0 + Vector3.UP * 30.0)     # (behind the camera: it streams the place in)
		cam.global_position = job[0]
		cam.look_at(job[1], Vector3.UP)
	else:
		var at: Vector3 = job
		p.teleport(at + Vector3(6.0, 0.5, 6.0))
		cam.global_position = at + Vector3(3.0, 2.2, 3.0)
		cam.look_at(at + Vector3.UP * 0.5, Vector3.UP)
	cam.make_current()
	phase = "stream"
	t = 0.0


## Two views of every flight: [eye, target] jobs, eyes over the ground beside the flight's middle (the shot number is printed).
func _flights() -> void:
	var segs: Array = []
	for r: Dictionary in OssKit.stair_registry:
		var par := r.parent as Node3D
		if is_instance_valid(par):
			segs.append([str(par.name) + ":" + String(r.key), par.global_transform * (r.lo as Vector3), par.global_transform * (r.hi as Vector3), float(r.w) * 0.5])
	for st: Dictionary in WorldLanes.sites:
		if st.has("seg"):
			segs.append([String(st.name), st.seg[0], st.seg[1], float(st.seg[2])])
	for sg: Array in segs:
		var a: Vector3 = sg[1]
		var b: Vector3 = sg[2]
		var m := (a + b) * 0.5
		var d := ((b - a) * Vector3(1.0, 0.0, 1.0)).normalized()
		var sd := d.cross(Vector3.UP) * (float(sg[3]) + 4.0)
		var e1 := m + sd
		var e2 := m - sd * 0.7
		print("SPOT_FLIGHT %d %s %s -> %s" % [shot + jobs.size(), sg[0], a.snapped(Vector3.ONE * 0.1), b.snapped(Vector3.ONE * 0.1)])
		var g1 := _ground(e1.x, e1.z)
		var g2 := _ground(e2.x, e2.z)
		# (eye over the ground there, unless that "ground" is a roof or a hill over the flight: then by the flight's middle)
		jobs.append([Vector3(e1.x, g1 + 1.7 if g1 < m.y + 0.5 else m.y + 1.4, e1.z), m])
		jobs.append([Vector3(e2.x, maxf(g2 + 0.35, m.y - 0.4) if g2 < m.y + 0.5 else m.y - 0.4, e2.z), m + Vector3.UP * 0.6])


## A cave's or a deep hall's frame (cave:<i> / cave:<hall id>): its stair's head o, its way fw, the stair's run and the floor's y.
func _cave_frame(id: String) -> Dictionary:
	for cv in get_tree().get_nodes_in_group("cave") + get_tree().get_nodes_in_group("deep_hall"):
		var hn := cv as Node3D
		if hn == null or not String(hn.name) in ["Cave%s" % id, "Hall_%s" % id]:
			continue
		var o: Vector3 = hn.get_meta("threshold_at")
		var fa: Vector3 = hn.get_meta("find_at", hn.get_meta("reward_at", o))
		var fw := Vector3(fa.x - o.x, 0.0, fa.z - o.z)
		var run := fw.length() - (33.0 if hn.has_meta("find_at") else 39.0)     # find_at is p(0, 0.3, 33), a hall's reward_at p(0, 0.3, 39)
		return {"o": o, "fw": fw.normalized(), "run": run, "fy": fa.y - 0.3}
	push_warning("SPOT_SHOT no cave " + id)
	return {}


## The walk: probe of a cave's way in: a capsule (0.3 x 1.4, its foot 0.45 over the stair's line: the treads under it) every 0.5 m
## from 1 m below the head to 8 m past the foot. Any WORLD overlap is a wall, a roof or a fold of ground in the way.
func _walk(id: String) -> void:
	var cf := _cave_frame(id)
	if cf.is_empty():
		return
	var space := p.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = p.collision_mask
	q.exclude = [p.get_rid()]
	var o: Vector3 = cf.o
	var fw: Vector3 = cf.fw
	var run: float = cf.run
	var bad := 0
	var n := 0
	var v := -run + 1.0
	while v <= 8.0:
		var at := o + fw * (run + v)
		at.y = (lerpf(o.y, float(cf.fy), (run + v) / run) if v < 0.0 else float(cf.fy)) + 0.45 + 0.7
		q.transform = Transform3D(Basis.IDENTITY, at)
		var hits := space.intersect_shape(q, 4)
		n += 1
		if not hits.is_empty():
			bad += 1
			print("SPOT_WALK %s v %.1f at %s: %s" % [id, v, at.snapped(Vector3.ONE * 0.1), hits.map(func(h: Dictionary) -> String: return str((h.collider as Node).get_path()).right(70))])
		v += 0.5
	print("SPOT_WALK %s: %d of %d stations blocked" % [id, bad, n])


## The n-th Wardens' keep's frame: its cresset sits 1.0 over the deck (11.3 over the hall's floor datum).
func _keep(n: int) -> Transform3D:
	var cr := get_tree().root.find_child("Cresset_%d" % n, true, false) as Node3D
	if cr == null:
		push_warning("SPOT_SHOT no keep %d" % n)
		return Transform3D()
	return Transform3D(cr.get_meta(&"keep_rot", Basis.IDENTITY) as Basis, cr.global_position - Vector3(0.0, 12.3, 0.0))


## A capsule the wanderer's height stood on each tread up the four flights and the last steps out on the deck: any WORLD overlap
## over the tread is a hidden ceiling or wall where the stair looks open.
func _probe(kx: Transform3D, n: int) -> void:
	if kx == Transform3D():
		return
	var space := p.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.4                   # (0.6 to 2.0 m over the tread: the steps ahead are under it, a ceiling or wall is not)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = p.collision_mask
	q.exclude = [p.get_rid()]
	var fl := 0.3
	var rise := 2.75
	var path: Array = []
	for f: Array in [[Vector2(-2.5, -3.4), Vector2(2.5, -3.4)], [Vector2(3.4, -2.5), Vector2(3.4, 2.5)], [Vector2(2.5, 3.4), Vector2(-2.5, 3.4)], [Vector2(-3.4, 2.5), Vector2(-3.4, -2.5)]]:
		var y0 := fl + rise * float(path.size() / 9)
		for i in 9:
			var u := (float(i) + 0.5) / 9.0
			var xz: Vector2 = (f[0] as Vector2).lerp(f[1], u)
			path.append(Vector3(xz.x, y0 + rise * u, xz.y))
	for xz: Vector2 in [Vector2(-3.4, -3.4), Vector2(-1.5, -3.4), Vector2(0.0, -1.8), Vector2(2.0, 2.0)]:
		path.append(Vector3(xz.x, fl + 4.0 * rise, xz.y))
	var bad := 0
	for lp: Vector3 in path:
		q.transform = Transform3D(kx.basis, kx * (lp + Vector3.UP * 1.3))
		var hits := space.intersect_shape(q, 4)
		if not hits.is_empty():
			bad += 1
			print("SPOT_PROBE keep %d at %s: %s" % [n, lp, hits.map(func(h: Dictionary) -> String: return str((h.collider as Node).name))])
	print("SPOT_PROBE keep %d: %d of %d stations blocked" % [n, bad, path.size()])


## The night's weather node (core/life/wildlife/weather.gd), as zz/weather_shots.gd finds it.
## SPOT_SHELTER: what the weather knows of the shot's place (the camera's room, the eased indoor and shut terms, his cover, the
## shelter map's catch at him and 3 m and 6 m ahead at head height): a cave or a hall must read roofed and dry.
func _shelter_line(w: Node) -> void:
	if w == null or cam == null or p == null:
		return
	var sh: Node = w.get("shelter")
	var at := p.global_position
	var fw := -cam.global_basis.z
	fw.y = 0.0
	fw = fw.normalized()
	var c := []
	for d: float in [0.0, 3.0, 6.0]:
		var q := at + fw * d
		c.append("%.2f" % (float(sh.call("catch_at", q.x, at.y + 1.5, q.z)) if sh != null else -1.0))
	print("SPOT_SHELTER cam_room %.1f indoor %.2f shut %.2f cover %.2f roof %.2f sky %.2f catch %s" % [Interiors.at(cam.global_position),
		preload("res://core/world/night_life/night_registry.gd").indoor, preload("res://core/weather/wx_state.gd").shelter,
		float(sh.get("cover")) if sh != null else -1.0, float(sh.get("roof")) if sh != null else -1.0, float(w.get("sky")), " ".join(c)])


func _weather() -> Node:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path == "res://core/life/wildlife/weather.gd":
			return n
	return null


## The look at _vi: a weather (w:<name>, held WX_SETTLE s) or a grade_variants look (applied, 1.2 s).
func _start_look() -> void:
	var look := variants[_vi]
	t = 0.0
	if look.begins_with("w:"):
		_wx_now = look.substr(2)
		_wait = WX_SETTLE
		var w := _weather()
		var d: Node = w.get("director") as Node if w != null else null
		if w == null:
			return
		w.call("force", _wx_now if not WX_KIND.has(_wx_now) else "clear", true)
		if d != null:
			d.call("clear_events")
			if WX_KIND.has(_wx_now):
				d.call("force", WX_KIND[_wx_now])
		print("SPOT_WX %s %s" % [_wx_now, w.get("state")])
		return
	_wait = 1.2
	GradeVariants.apply(self, look, true)
