extends Node
## Audit 12 (the tour, 29 Nov): one run of the real night (windowed) that
##   1. PROBES every walkway tread against the water drawn over it: each flight OssKit built (OssKit.record, kit-local
##      lo/hi -> world through its holder), each WorldLanes flight and levelled floor, against (a) the Realm's water sheet
##      (RealmLand._water cells at RealmLand.water_y_at) and (b) the Ossuary's PoolFace (a fixed plane at POOL_Y + 0.04 over the
##      pit's rectangle grown 7 m: ossuary.gd _pool()). Prints "PROBE ..." lines and writes <out>/probe.txt.
##   2. takes STILLS from a JSON list, as zz/oss_shots.gd: [{name, from:[x,y,z], to:[x,y,z], local (Ossuary frame), fov,
##      frames, hide:[node names hidden for this view only (A/B)]}]. A "from" y under -90 stands from_up (1.7) m over the
##      terrain, a "to" y under -90 looks to_up (1) m over it.
##   godot --path . res://zz/audit/tour_probe.tscn -- --out=<dir> --views=<json> --realm-modules=land,lore,wonders,flora
## New file for the audit only: changes nothing in the game. Holds Travel._busy (no save written).
const RealmLand := preload("res://core/world/realm/realm_land.gd")

var out := "/tmp/audit/probe"
var views_file := ""
var main: Node
var p: Player
var cam: Camera3D
var started := false
var t0 := 0
var lines: PackedStringArray = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	t0 = Time.get_ticks_msec()
	Travel._busy = true
	Travel.bosses_slain.clear()
	OssKit.record = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--views="):
			views_file = a.trim_prefix("--views=")
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(_d: float) -> void:
	Travel._busy = true
	if not started and float(Time.get_ticks_msec() - t0) > 3000000.0:
		print("TOURPROBE never got a world")
		get_tree().quit(3)
	if not started and is_instance_valid(main) and main.has_meta("realm_done"):
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		if p == null:
			return
		started = true
		_run.call_deferred()


func _secs(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		await Phys.frame(get_tree())


func _say(s: String) -> void:
	print(s)
	lines.append(s)


func _gy(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x + 0.0037, 400.0, z + 0.0029), Vector3(x + 0.0037, -200.0, z + 0.0029), Layers.WORLD)
	var ex: Array[RID] = []
	for i in 10:
		q.exclude = ex
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		if String((hit.collider as Node).name).begins_with("Terrain"):
			return (hit.position as Vector3).y
		ex.append(hit.rid)
	return RealmLand.height_at(x, z)


func _run() -> void:
	await _secs(5.0)
	for n: String in ["Encounters", "RoamEvents", "WorldEvents", "Rares"]:
		var x := main.find_child(n, true, false)
		if x:
			x.process_mode = Node.PROCESS_MODE_DISABLED
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		(n as Node).queue_free()
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not String((c as CanvasLayer).name).begins_with("Grade"):
			(c as CanvasLayer).visible = false
	cam = Camera3D.new()
	var gc := p.get("_cam") as Camera3D
	cam.far = gc.far if gc != null else 900.0
	cam.near = 0.05
	if gc != null:
		cam.cull_mask = gc.cull_mask
		cam.attributes = gc.attributes
		cam.environment = gc.environment
	get_tree().root.add_child(cam)
	cam.make_current()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.visible = false
	await Phys.window(get_tree())
	_probe()
	var f := FileAccess.open(out.path_join("probe.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	if views_file != "":
		var views: Array = JSON.parse_string(FileAccess.get_file_as_string(views_file))
		for v: Dictionary in views:
			await _shot(v)
	print("TOURPROBE done")
	get_tree().quit()
	get_tree().create_timer(5.0, true, false, true).timeout.connect(func() -> void: OS.kill(OS.get_process_id()))


func _pt(a: Array, local: bool) -> Vector3:
	var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
	return OssFrame.w(v) if local else v


func _shot(v: Dictionary) -> void:
	var nm := String(v.name)
	var loc := bool(v.get("local", false))
	var f := _pt(v.from, loc)
	var t := _pt(v.to, loc)
	await Phys.window(get_tree())
	if f.y < -90.0:
		f.y = _gy(f.x, f.z) + float(v.get("from_up", 1.7))
	if t.y < -90.0:
		t.y = _gy(t.x, t.z) + float(v.get("to_up", 1.0))
	var hidden: Array[Node3D] = []
	for hn: String in v.get("hide", []):
		for n in main.find_children(hn, "Node3D", true, false):
			if (n as Node3D).visible:
				(n as Node3D).visible = false
				hidden.append(n as Node3D)
	cam.fov = float(v.get("fov", 70.0))
	p.global_position = Vector3(f.x, f.y - 1.6, f.z)
	p.reset_physics_interpolation()
	cam.global_position = f
	cam.look_at(t, Vector3.UP)
	var n_fr := int(v.get("frames", 10))
	for i in n_fr:
		p.global_position = Vector3(f.x, f.y - 1.6, f.z)
		p.velocity = Vector3.ZERO
		await get_tree().process_frame
	await RenderRead.drawn()
	var path := out.path_join("%s.png" % nm)
	get_viewport().get_texture().get_image().save_png(path)
	print("TOURSHOT ", path, " eye ", f, " at ", t, " hid ", hidden.size())
	for n in hidden:
		n.visible = true


# --- the probe --------------------------------------------------------------------------------

## The Realm's water over a world point: its level where the sheet is drawn there, else NAN.
func _realm_water(x: float, z: float) -> float:
	var w: PackedByteArray = RealmLand._water
	if w.is_empty():
		return NAN
	var i := floori((x - RealmLand.GX0) / RealmLand.STEP)
	var j := floori((z - RealmLand.GZ0) / RealmLand.STEP)
	if i < 0 or j < 0 or i >= RealmLand.GNX - 1 or j >= RealmLand.GNZ - 1:
		return NAN
	if w[j * RealmLand.GNX + i] != 1:
		return NAN
	return RealmLand.water_y_at(x, z)


## The Ossuary's PoolFace (ossuary.gd _pool()): [the Ossuary's world transform, face y (local), local xz rects]. The rects are
## Ossuary.pool_rects() where the script has it (30 Nov: quads round the Counting Stair's shaft), else the one plane of before.
func _pool_face() -> Array:
	var oss := main.find_children("*", "Ossuary", true, false)
	if oss.is_empty():
		return []
	var o := oss[0] as Node3D
	var rects: Array = []
	var scr: Script = load("res://world/areas/ossuary/ossuary.gd")
	var has := false
	for m: Dictionary in scr.get_script_method_list():
		if String(m.name) == "pool_rects":
			has = true
	if has:
		rects = scr.call("pool_rects")
	else:
		rects = [Rect2(OssFrame.PIT_X0 - 7.0, OssFrame.PIT_Z0 - 7.0, OssFrame.PIT_X1_HALL - OssFrame.PIT_X0 + 14.0, OssFrame.PIT_Z1 - OssFrame.PIT_Z0 + 14.0)]
	_say("PROBE pool face rects (local): %s (%s)" % [str(rects), "pool_rects()" if has else "the single plane"])
	return [o.global_transform, OssFrame.POOL_Y + 0.04, rects, o]


func _under_face(face: Array, wp: Vector3) -> float:
	if face.is_empty():
		return NAN
	var xf: Transform3D = face[0]
	var lp: Vector3 = xf.affine_inverse() * wp
	var fy: float = face[1]
	if lp.y >= fy:
		return NAN
	for r: Rect2 in face[2]:
		if r.has_point(Vector2(lp.x, lp.z)):
			return fy - lp.y
	return NAN


func _probe() -> void:
	var face := _pool_face()
	if face.is_empty():
		_say("PROBE pool face: none (no Ossuary)")
	_say("PROBE realm water cells: %d" % Array(RealmLand._water).count(1))
	# (1) every flight OssKit built: each tread's top centre and the foot
	var n_fl := 0
	var n_bad := 0
	for s: Dictionary in OssKit.stair_registry:
		var par: Variant = s.parent
		if not is_instance_valid(par):
			continue
		var holder := par as Node3D
		n_fl += 1
		var lo: Vector3 = s.lo
		var hi: Vector3 = s.hi
		var n: int = s.n
		var run := Vector3(hi.x - lo.x, 0.0, hi.z - lo.z)
		var dir := run.normalized()
		var tread := run.length() / float(n)
		var rise := (hi.y - lo.y) / float(n)
		var under_face: Array = []
		var under_realm: Array = []
		var first_w := Vector3.ZERO
		for i in range(-1, n):
			var top := lo.y + rise * float(i + 1)
			var c := lo + dir * (tread * (float(i) + 0.5))
			var wp := holder.global_transform * Vector3(c.x, top, c.z)
			if i == -1:
				wp = holder.global_transform * lo
				first_w = wp
			var d := _under_face(face, wp)
			if not is_nan(d):
				under_face.append([i, d])
			var wl := _realm_water(wp.x, wp.z)
			if not is_nan(wl) and wp.y < wl - 0.005:
				under_realm.append([i, wl - wp.y])
		if not under_face.is_empty() or not under_realm.is_empty():
			n_bad += 1
			_say("PROBE STAIR %s/%s key %s, %d steps, local %s -> %s, world foot %s: %d treads under the PoolFace %s; %d under the Realm's water %s" % [
				String(holder.get_parent().name) if holder.get_parent() else "", String(holder.name), s.key, n, lo, hi, first_w,
				under_face.size(), _fmt(under_face), under_realm.size(), _fmt(under_realm)])
	_say("PROBE OssKit flights checked: %d, with water over a tread: %d" % [n_fl, n_bad])
	# (2) every WorldLanes site: flights along their segment, levelled floors on a 1 m grid
	var n_sites := 0
	var n_wet := 0
	for st: Dictionary in WorldLanes.sites:
		n_sites += 1
		var wet: Array = []
		if st.has("seg"):
			var a: Vector3 = st.seg[0]
			var b: Vector3 = st.seg[1]
			var steps := maxi(2, ceili(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) / 0.5))
			for k in steps + 1:
				var q := a.lerp(b, float(k) / float(steps))
				var wl := _realm_water(q.x, q.z)
				if not is_nan(wl) and q.y < wl - 0.005:
					wet.append([Vector2(q.x, q.z), wl - q.y])
				var d := _under_face(face, q)
				if not is_nan(d) and d < 40.0:
					wet.append([Vector2(q.x, q.z), -d])
		else:
			var r: Rect2 = st.rect
			var fy: float = st.floor_y
			var x := r.position.x + 0.5
			while x < r.end.x:
				var z := r.position.y + 0.5
				while z < r.end.y:
					if not is_nan(WorldLanes.site_floor(st, Vector2(x, z))):
						var wl := _realm_water(x, z)
						if not is_nan(wl) and fy < wl - 0.005:
							wet.append([Vector2(x, z), wl - fy])
					z += 1.0
				x += 1.0
		if not wet.is_empty():
			n_wet += 1
			var worst := 0.0
			for w: Array in wet:
				worst = maxf(worst, absf(float(w[1])))
			_say("PROBE SITE %s (%s) floor %.2f: %d samples under water, worst %.2f m, first at %s" % [st.name,
				"flight" if st.has("seg") else ("circle" if st.has("circle") else "rect"), float(st.floor_y), wet.size(), worst, wet[0][0]])
	_say("PROBE WorldLanes sites checked: %d, with water over the floor: %d" % [n_sites, n_wet])


func _fmt(a: Array) -> String:
	var parts := PackedStringArray()
	for e: Array in a:
		parts.append("%d:%.2f" % [int(e[0]), float(e[1])])
	return "[" + ", ".join(parts) + "]"
