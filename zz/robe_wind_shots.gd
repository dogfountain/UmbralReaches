extends "res://zz/weather_shots.gd"
## The robe in the weather's wind (W30, Luke 1 Dec: "the robe is supposed to blow back and forth as if wind is constantly shaking
## it"). For each kind (a director kind, or a weather.gd front: clear, mist, drizzle, storm, windstorm, ...) forced over the
## wanderer standing on the ground at the --stand target, prints what his skirt's cloth is given twice a second
## ("ROBEWIND <kind> t str turb gale shelter | robe_wind m/s robe_turb"), then saves --frames stills --every frames apart from
## the side, across the wind (<out>/<kind>_<tag>_<n>.png). Run under --fixed-fps 60 so the frames are 1/60 s of game time apart.
##   tools/run_capture.sh godot --path . --fixed-fps 60 --render-thread safe res://zz/robe_wind_shots.tscn -- --out=<dir> --tag=before \
##       --stand=hw:0:33:1:4:1:90 --only=drizzle,thunderstorm,gale --hold=8 --no-event [--frames=8 --every=6]

const WxState := preload("res://core/weather/wx_state.gd")
const FRONT_SCRIPT_KINDS := ["clear", "mist", "gusts", "drizzle", "storm", "fogbound", "windstorm", "sleet", "frost"]

var _n_frames := 8
var _every := 6
var _mine := -1
var _side := Vector3.RIGHT
var _foot := Vector3.INF
var _face_new: Array = []                ## the void face as the tree has it: [transform, shader] (the _oldface stills put HEAD's back)
var _old_face_code := ""                 ## --old-face=<abs path>: HEAD's void_face.gdshader
const CLOSE := [["head_front", 0.0, 0.9, 0.08], ["head_34", 45.0, 0.9, 0.08], ["head_34r", -45.0, 0.9, 0.08], ["head_side", 90.0, 0.9, 0.08], ["head_back", 180.0, 0.9, 0.08],
	["head_low", 20.0, 0.75, -0.45], ["head_high", 20.0, 0.75, 0.6], ["body_front", 0.0, 3.0, 0.08], ["body_34", 45.0, 3.0, 0.08]]


## The nearest open ground to `at` (the stand's target may be a brazier, a stall): rings out until a 4.5 m wide column
## (him and the lens beside him) overlaps no collider.
func _free_spot(at: Vector3) -> Vector3:
	var space := (main as Node3D).get_world_3d().direct_space_state
	var sq := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.2
	sq.shape = sph
	sq.collision_mask = 1
	sq.exclude = [p.get_rid()]
	for r in range(0, 40, 2):
		for a in 12:
			var c := at + Vector3(cos(a * TAU / 12.0), 0.0, sin(a * TAU / 12.0)) * r
			c.y = RL.height_at(c.x, c.z) + 2.4
			sq.transform = Transform3D(Basis.IDENTITY, c)
			if space.intersect_shape(sq, 1).is_empty():
				print("ROBESPOT ", c)
				return Vector3(c.x, c.y - 2.35, c.z)
	return Vector3(at.x, RL.height_at(at.x, at.z) + 0.05, at.z)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			_n_frames = int(a.trim_prefix("--frames="))
		elif a.begins_with("--old-face="):
			_old_face_code = FileAccess.get_file_as_string(a.trim_prefix("--old-face="))
		elif a.begins_with("--every="):
			_every = int(a.trim_prefix("--every="))
	super._ready()


func _hold() -> void:
	if i < 0 or i >= views.size():
		super._hold()
		return
	var kind := String(views[i][5]) if (views[i] as Array).size() > 5 else String(views[i][0])
	if i != _mine:
		var w: Variant = _weather()
		if w != null:
			w.force(kind if FRONT_SCRIPT_KINDS.has(kind) else "clear", true)
	super._hold()
	_mine = i
	(p.get_node("Visual") as Node3D).visible = true
	if _foot == Vector3.INF:
		_foot = _free_spot(views[i][2])
	var foot := _foot
	p.global_position = foot
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()          # (free_shots set him up by the lens and reset there: drawn between the two, he was off view)
	var wc: Variant = p.get_node("Visual").get("wclips")
	if _since % 30 == 0 and wc != null:
		var m: Variant = wc.motion
		print("ROBEWIND %s t %.1f str %.2f turb %.2f gale %.2f shelter %.2f | robe_wind %.1f m/s robe_turb %.2f robe_live %s" % [kind,
			_since / 60.0, WxState.strength, WxState.turbulence, WxState.gale, WxState.shelter, (m.robe_wind as Vector3).length(),
			float(m.robe_turb), wc.robe != null and bool(wc.robe.live)])
	var k0 := _hold_frames - _n_frames * _every
	var c0 := k0 - CLOSE.size() * 10 - 10
	if _since >= c0 and _since < k0 - 10 and wc != null:
		_light()
		# close-ups (the hood and the void face): front, three-quarter and side of his facing, the head and the whole body
		var s := (_since - c0) / 10
		var sk: Skeleton3D = wc.skel
		var hb := sk.find_bone("Head")
		var head := sk.global_transform * sk.get_bone_global_pose(hb).origin
		var fwd := -(p.get_node("Visual") as Node3D).global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var c: Array = CLOSE[s]
		var face := p.get_node("Visual").find_child("Face", true, false) as MeshInstance3D
		if face != null and (_since - c0) % 10 == 0:
			var fm := face.material_override as ShaderMaterial
			if _face_new.is_empty():
				_face_new = [face.transform, fm.shader]
			var old := c.size() > 4 and _old_face_code != ""
			face.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, -0.10)) if old else _face_new[0]
			if old:
				var sh := Shader.new()
				sh.code = _old_face_code
				fm.shader = sh
			else:
				fm.shader = _face_new[1]
		var dir := fwd.rotated(Vector3.UP, deg_to_rad(float(c[1])))
		var look := head if float(c[2]) < 2.0 else foot + Vector3.UP * 0.8
		cam.fov = 35.0
		cam.global_position = look + dir * float(c[2]) + Vector3.UP * float(c[3])
		cam.look_at(look, Vector3.UP)
		if (_since - c0) % 10 == 4:
			var path := out.path_join("%s_%s_%s.png" % [kind, tag, c[0]])
			get_viewport().get_texture().get_image().save_png(path)
			if c[0] == "head_front":
				for mi in (wc.model as Node).find_children("G_*", "MeshInstance3D", true, false):
					var g := mi as MeshInstance3D
					if g.is_visible_in_tree() and not String(g.name).contains("LOD"):
						print("ROBEMESH %s vis %s layers %d aabb %s tr %.2f" % [g.name, g.is_visible_in_tree(), g.layers, g.global_transform * g.get_aabb(), g.transparency])
				print("ROBEMESH model vis %s cam mask %d cam current %s" % [(wc.model as Node3D).is_visible_in_tree(), cam.cull_mask, cam.current])
			print("ROBECLOSE %s | head bone %s face %s (off %.3f m, ahead %.3f up %.3f, visible %s) | visual scale %.3f skel scale %.3f robe k %.3f" % [path,
				head, face.global_position if face != null else Vector3.INF, face.global_position.distance_to(head) if face != null else -1.0, (face.global_position - head).dot(fwd) if face != null else 0.0,
				face.global_position.y - head.y if face != null else 0.0,
				face.is_visible_in_tree() if face != null else false, (p.get_node("Visual") as Node3D).global_basis.get_scale().y,
				sk.global_basis.get_scale().y, float(wc.robe._k) if wc.robe != null else -1.0])
	if _since == k0 - 8:
		_side = Vector3(-WxState.dir.y, 0.0, WxState.dir.x)
	if _since >= k0 - 8:
		_light()
		cam.fov = 40.0
		cam.global_position = foot + _side * 3.6 + Vector3.UP * 1.0
		cam.look_at(foot + Vector3.UP * 0.75, Vector3.UP)
		if _since >= k0 and _since < _hold_frames and (_since - k0) % _every == 0:
			var path := out.path_join("%s_%s_%d.png" % [kind, tag, (_since - k0) / _every])
			get_viewport().get_texture().get_image().save_png(path)
			print("ROBESHOT ", path)


func _light() -> void:
	if cam.get_child_count() == 0:
		var ol := OmniLight3D.new()                  # (the night is dark: a lamp at the lens to see the cloth's shape)
		ol.light_energy = 1.5
		ol.omni_range = 9.0
		cam.add_child(ol)
