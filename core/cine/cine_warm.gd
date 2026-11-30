class_name CineWarm
extends RefCounted
## Nothing is first-time when a scene starts. Under the loading screen (ui/loading_screen.gd, once, in "settle") this:
##   - loads and compiles every script a scene touches (Cine, CineLib and its story table, the rig, the actors, the talk frame) by
##     using them once, so no script parse lands in the frame a boss rises;
##   - draws one frame of a 96 px viewport with a depth-of-field camera (near blur only: far DoF stays off, umbral-donts and Luke's
##     30 Nov ruling on audit CAM-11, so no scene uses the far pass and it is not warmed) over a lit box, so the renderer has
##     compiled the bokeh pass the lens uses, and builds the stage's furniture (the Cinzel card, the subtitle plate with its
##     backing, the bars) once, in the loading screen's own tree, then frees both a few frames later.
## Cheap: about a frame's work. No world node is touched.


static func run(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var sc := CineScene.from_table({"shots": [CineLib.shot(1.0, CineLib.P("", Vector3(0, 1, 3)), CineLib.P("", Vector3.ZERO), 50.0)], "cues": [], "subs": []})
	var rig := CineRig.new()
	var _n := sc.length() + rig.eval(CineLib.P("", Vector3.ONE)).x + (1.0 if CineLib.has("boss_thornwarden") and Cine.enabled() and not Cine.playing() else 0.0)
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO)
	var vp := SubViewport.new()
	vp.size = Vector2i(96, 96)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	var cam := Camera3D.new()
	cam.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = false
	attrs.dof_blur_near_enabled = true
	attrs.dof_blur_near_distance = 2.0
	attrs.dof_blur_near_transition = 1.5
	attrs.dof_blur_amount = 0.08
	cam.attributes = attrs
	cam.position = Vector3(0.0, 0.5, 3.0)
	vp.add_child(cam)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.position = Vector3(0.0, 0.0, -2.0)
	vp.add_child(box)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(1.0, 2.0, 1.0)
	vp.add_child(lamp)
	host.add_child(vp)
	var st := CineStage.make(host, 0.11, 70)
	st.set_bars(1.0)
	st.subtitle("Warm", "Aurel")
	st.card("Warm")
	host.get_tree().create_timer(0.4, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(vp):
			vp.queue_free()
		if is_instance_valid(st):
			st.queue_free())
