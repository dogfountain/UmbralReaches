extends "res://zz/free_shots.gd"
## Debug probe: once the Realm is built, lists every drawn mesh within --r metres (xz) of --at=x:z with its material, then quits.
##   godot --headless --path . res://zz/probe_near.tscn -- --at=-112.5:13.5 --r=22
## Finds which node draws an object seen in a still (25 Nov: untextured lavender blocks in the Thorn wood view).

var at := Vector2(-112.5, 13.5)
var r := 22.0
var probed := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			var v := a.trim_prefix("--at=").split(":")
			at = Vector2(float(v[0]), float(v[1]))
		elif a.begins_with("--r="):
			r = float(a.trim_prefix("--r="))
	get_tree().create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		push_error("probe_near: timed out")
		get_tree().quit(1))
	super._ready()


func _frame_step(_d: float) -> void:
	t += 1
	if probed or main == null or not main.has_meta("realm_done") or t < 120:
		return
	probed = true
	var n := 0
	for g: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var box := gi.get_aabb()
		var c := gi.global_transform * box.get_center()
		var half := (gi.global_transform.basis * box.size).abs() * 0.5
		if absf(c.x - at.x) > r + half.x or absf(c.z - at.y) > r + half.z:
			continue
		if half.length() > 60.0:
			continue                               # terrain tiles, sky, big volumes
		print("PROBE ", gi.get_class(), " ", gi.get_path(), " at ", c.snapped(Vector3.ONE * 0.1), " size ", (half * 2.0).snapped(Vector3.ONE * 0.1), " ", _mat(gi))
		n += 1
	print("PROBE_DONE ", n)
	get_tree().quit(0)


func _mat(gi: GeometryInstance3D) -> String:
	var m: Material = gi.material_override
	if m == null:
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			if mesh != null and mesh.get_surface_count() > 0:
				m = (gi as MeshInstance3D).get_active_material(0)
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			if mesh != null and mesh.get_surface_count() > 0:
				m = mesh.surface_get_material(0)
	if m == null:
		return "mat=null"
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		return "shader=" + (sm.shader.resource_path if sm.shader != null else "null")
	if m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		return "standard albedo=%s tex=%s vcol=%s" % [s.albedo_color, s.albedo_texture != null, s.vertex_color_use_as_albedo]
	return m.get_class()
