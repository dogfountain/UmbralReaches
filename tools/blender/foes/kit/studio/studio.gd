extends Node3D
## One sheet of a foe in the game's own shader and light: godot --path . -- --kind=wretch [--glb=res://foe.glb] [--params=file.json] [--maps=res://maps/name] [--arch=shambler] [--shots=idle:.3:f,...]
const SH := preload("res://core/enemy/grunt_pbr.gdshader")
const SH2 := preload("res://core/enemy/grunt_pbr_2s.gdshader")
var o := {"glb": "res://foe.glb", "params": "", "maps": "", "arch": "shambler", "out": "sheet.png", "zoom": "1", "scale": "1",
	"shots": "idle:.3:f,idle:.3:s,idle:.3:b,idle:.3:p,windup_hold:.5:f,strike:.45:f,walk:.3:s,death:1:t"}
var cam: Camera3D
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2: o[kv[0]] = kv[1]
	_light()
	var inst: Node3D = (load(o.glb) as PackedScene).instantiate()
	add_child(inst)
	var beast: Skeleton3D = null
	for q in inst.find_children("*", "Skeleton3D", true, false):
		if (q as Skeleton3D).find_bone("leg_fl_hip") >= 0: beast = q
	inst.rotation.y = 0.0 if beast != null else PI
	if beast != null and String(o.shots).begins_with("idle:.3:f,idle:.3:s"): o.shots = "idle:0:f,idle:0:s,idle:0:b,idle:0:p,coil:0:f,air:0:s,walk:0:s,dead:0:t"
	inst.scale = Vector3.ONE * float(o.scale)
	var prm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(o.params)) if o.params != "" else {}
	var tris := 0
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			tris += (mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var sm := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var m := ShaderMaterial.new()
			m.shader = SH2 if sm != null and sm.cull_mode == BaseMaterial3D.CULL_DISABLED else SH
			if o.maps != "":
				var set_ := String(o.maps)
				if sm != null and set_.ends_with("*"): set_ = set_.trim_suffix("*") + String(sm.resource_name)
				for k: String in ["albedo", "normal", "orm", "emit"]:
					for e: String in [".jpg", ".png", ".webp"]:
						if ResourceLoader.exists("%s_%s%s" % [set_, k, e]): m.set_shader_parameter(k + "_tex", load("%s_%s%s" % [set_, k, e]))
			elif sm != null:
				if sm.albedo_texture == null: continue
				m.set_shader_parameter("albedo_tex", sm.albedo_texture); m.set_shader_parameter("normal_tex", sm.normal_texture)
				m.set_shader_parameter("orm_tex", sm.get_texture(BaseMaterial3D.TEXTURE_ROUGHNESS)); m.set_shader_parameter("emit_tex", sm.emission_texture)
			for k: String in prm:
				var v: Variant = prm[k]
				m.set_shader_parameter(k, Color(v[0], v[1], v[2]) if v is Array else v)
			mi.set_surface_override_material(i, m)
	var own := inst.find_children("*", "AnimationPlayer", true, false)
	var clips := {}
	var pl := AnimationPlayer.new()
	inst.add_child(pl)
	pl.root_node = pl.get_path_to(inst)
	var lib := AnimationLibrary.new()
	if not own.is_empty() and (own[0] as AnimationPlayer).get_animation_list().size() > 1:
		pl.root_node = pl.get_path_to((own[0] as AnimationPlayer).get_node((own[0] as AnimationPlayer).root_node))
		for n in (own[0] as AnimationPlayer).get_animation_list(): lib.add_animation(n.replace("/", "_"), (own[0] as AnimationPlayer).get_animation(n)); clips[String(n)] = true
	else:
		for f: String in ["res://art/models/aaa/anim_humanoid.glb", "res://art/models/aaa/anim_foe_mocap.glb"]:
			var s: Node = (load(f) as PackedScene).instantiate()
			for ap: AnimationPlayer in s.find_children("*", "AnimationPlayer", true, false):
				for n in ap.get_animation_list():
					if String(n).begins_with(o.arch + "_"):
						var short := String(n).trim_prefix(o.arch + "_")
						if lib.has_animation(short): lib.remove_animation(short)
						lib.add_animation(short, ap.get_animation(n)); clips[short] = true
			s.free()
	pl.add_animation_library(&"", lib)
	print("STUDIO tris ", tris, " clips ", clips.keys())
	var box := AABB()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false): box = box.merge(mi.global_transform * mi.mesh.get_aabb()) if box.size != Vector3.ZERO else mi.global_transform * mi.mesh.get_aabb()
	var ims: Array[Image] = []
	for sh in String(o.shots).split(","):
		var q := sh.split(":")
		if beast != null: _beast(beast, q[0])
		elif clips.has(q[0]):
			pl.play(q[0]); pl.seek(pl.get_animation(q[0]).length * float(q[1]), true); pl.pause()
		var h := box.size.y
		var look := Vector3(0, h * .5, 0); var dist := maxf(h, maxf(box.size.x, box.size.z) * .72) * 1.75 + .5; var dir := Vector3(-.62, .32, -1.)
		match q[2]:
			"s": dir = Vector3(-1., .18, .08)
			"b": dir = Vector3(.55, .25, 1.)
			"t": dir = Vector3(-.5, 1., -.7)
			"p":
				var sk := inst.find_children("*", "Skeleton3D", true, false)
				look = Vector3(0, h * .86, 0)
				if beast != null: look = beast.global_transform * beast.get_bone_global_rest(beast.find_bone("head")).origin
				if not sk.is_empty() and (sk[0] as Skeleton3D).find_bone("Head") >= 0: look = (sk[0] as Skeleton3D).global_transform * (sk[0] as Skeleton3D).get_bone_global_pose((sk[0] as Skeleton3D).find_bone("Head")).origin + Vector3(0, .04, 0) * h / 1.8
				dist = h * .62 if beast == null else box.size.z * .75; dir = Vector3(-.55, .10, -1.)
		cam.global_position = look + dir.normalized() * dist * float(o.zoom); cam.look_at(look)
		for i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		ims.append(get_viewport().get_texture().get_image())
	var w := ims[0].get_width(); var hh := ims[0].get_height(); var cols := 4; var sheet := Image.create(w * cols, hh * ceili(ims.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in ims.size(): ims[i].convert(Image.FORMAT_RGB8); sheet.blit_rect(ims[i], Rect2i(0, 0, w, hh), Vector2i((i % cols) * w, (i / cols) * hh))
	sheet.save_png(o.out); print("STUDIO wrote ", o.out); get_tree().quit()
func _light() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(.035, .05, .1); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.3, .42, .7); e.ambient_light_energy = .35
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.tonemap_exposure = 1.2; e.glow_enabled = true; e.glow_intensity = .62; e.glow_bloom = .06; e.glow_hdr_threshold = 1.15
	for i in 7: e.set_glow_level(i, 1. if i <= 1 else 0.)
	env.environment = e; add_child(env)
	var moon := DirectionalLight3D.new(); moon.light_color = Color(.45, .73, 1.); moon.light_energy = 1.05; moon.shadow_enabled = true; moon.rotation = Vector3(-.75, .9, 0); add_child(moon)
	var lamp := OmniLight3D.new(); lamp.light_color = Color(1., .62, .3); lamp.light_energy = 2.2; lamp.omni_range = 9.; lamp.position = Vector3(-2.2, 1.6, -2.4) * float(o.scale); add_child(lamp)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); var fm := StandardMaterial3D.new(); fm.albedo_color = Color(.16, .16, .18); fm.roughness = .95; pm.material = fm; fl.mesh = pm; add_child(fl)
	cam = Camera3D.new(); cam.fov = 38.; add_child(cam); cam.current = true
## A beast has no clips: the game poses it (core/enemy/quad_rig.gd). The same joints turned the same way, in the few poses that matter.
func _beast(sk: Skeleton3D, pose: String) -> void:
	var up := absf(sk.get_bone_global_rest(sk.find_bone("leg_fl_foot")).origin.x - sk.get_bone_global_rest(sk.find_bone("leg_fl_hip")).origin.x) < .05
	var rot := {}; var drop := 0.0
	match pose:
		"coil": drop = -.10; rot = {"body": Vector3(.10, 0, 0), "head": Vector3(-.25, 0, 0)}
		"air": drop = .35; rot = {"body": Vector3(.25, 0, 0), "front": Vector3(.15, 0, 0), "head": Vector3(.2, 0, 0), "tail": Vector3(-.3, 0, 0)}
		"walk": rot = {"front": Vector3(0, .12, 0), "head": Vector3(0, .15, 0), "tail": Vector3(0, -.2, 0)}
		"dead": drop = -.16; rot = {"body": Vector3(0, .2, .5), "head": Vector3(.3, .4, 0)}
	for t: String in ["fl", "fr", "bl", "br"]:
		var sx := -1.0 if t.ends_with("l") else 1.0; var fr := t.begins_with("f"); var hp := Vector3.ZERO; var kn := Vector3.ZERO
		var sw := {"fl": -1.0, "fr": 1.0, "bl": 1.0, "br": -1.0}[t] as float
		match pose:
			"coil": hp = Vector3((.5 if fr else .8), 0, 0) if up else Vector3(0, 0, -sx * .25); kn = Vector3((-1.0 if fr else -1.4), 0, 0) if up else Vector3(0, 0, -sx * .35)
			"air": hp = Vector3((.9 if fr else -.85), 0, 0) if up else Vector3(0, -sx * (-.65 if fr else .75), -sx * .15); kn = Vector3((-.35 if fr else .2), 0, 0) if up else Vector3(.25 if fr else -.25, 0, sx * .4)
			"walk": hp = Vector3(-sw * .4, 0, 0) if up else Vector3(0, -sx * sw * .5, sx * (.3 if sw < 0 else 0.0)); kn = Vector3((-.5 if fr else .5) if sw < 0 else 0.0, 0, 0) if up else Vector3(0, 0, -sx * (.2 if sw < 0 else 0.0))
			"dead": hp = Vector3(0, 0, sx * .15); kn = Vector3(0, 0, -sx * 1.2) if not up else Vector3((-1.2 if fr else 1.2), 0, 0)
		rot["leg_%s_hip" % t] = hp; rot["leg_%s_knee" % t] = kn
		rot["leg_%s_foot" % t] = -(hp + kn) if not up else Vector3(-(hp.x + kn.x), 0, 0)
	var par := {"front": "body", "head": "front", "tail": "body"}
	for t: String in ["fl", "fr", "bl", "br"]: par["leg_%s_hip" % t] = "body"; par["leg_%s_knee" % t] = "leg_%s_hip" % t; par["leg_%s_foot" % t] = "leg_%s_knee" % t
	var g := {"body": Transform3D(Basis.from_euler(rot.get("body", Vector3.ZERO)), sk.get_bone_global_rest(_bone(sk, "body")).origin + Vector3(0, drop, 0))}
	for b: String in ["front", "head", "tail"] + par.keys().filter(func(k: String) -> bool: return k.ends_with("_hip")) + par.keys().filter(func(k: String) -> bool: return k.ends_with("_knee")) + par.keys().filter(func(k: String) -> bool: return k.ends_with("_foot")):
		var off := sk.get_bone_global_rest(_bone(sk, b)).origin - sk.get_bone_global_rest(_bone(sk, par[b])).origin
		var pg: Transform3D = g[par[b]]
		g[b] = Transform3D(pg.basis * Basis.from_euler(rot.get(b, Vector3.ZERO)), pg * off)
	for b: String in g: sk.set_bone_global_pose(_bone(sk, b), g[b] as Transform3D)

## The importer calls the body bone body_2 (a mesh node has its name).
func _bone(sk: Skeleton3D, n: String) -> int:
	var i := sk.find_bone(n)
	return i if i >= 0 else sk.find_bone(n + "_2")
