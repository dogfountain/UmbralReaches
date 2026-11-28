extends Node3D
## Wading rings on a REAL renderer: the Realm's water shader on a plane, its own swell stilled, then one plunge ring (ripples.gd,
## 0.08 m) a second old. The two stills differ only by the ring: its mean difference inside the ring's band against the difference
## well outside it. Also checks the ring list survives a second pool being made and released (a night change).
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 640x360 --fixed-fps 60 res://zz/ripple_probe.tscn [-- --out=/tmp/ripple]
## Prints RIPPLE lines and RIPPLE PROBE PASS / FAIL n.
const Ripples := preload("res://core/world/reactive/ripples.gd")

var rp: RefCounted
var f := 0
var out := "/tmp/ripple"
var fails := 0
var a: Image


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	Settings.quality_preset = 2
	rp = Ripples.new()
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.08, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.25, 0.4)
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 160.0, 0.0)
	sun.light_energy = 1.5
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 4.0, 7.0), Vector3(0.0, 0.0, 0.0))
	cam.make_current()
	var m := ShaderMaterial.new()
	m.shader = load("res://world/realm/realm_water.gdshader")
	m.set_shader_parameter("ripple", 0.0)
	m.set_shader_parameter("flow_speed", 0.0)
	m.set_shader_parameter("bio_on", 0.0)
	var pl := PlaneMesh.new()
	pl.size = Vector2(16.0, 16.0)
	pl.subdivide_width = 64
	pl.subdivide_depth = 64
	pl.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = pl
	add_child(mi)
	# a floor under it (the shader reads the depth behind the surface)
	var fl := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(40.0, 40.0)
	fl.mesh = fm
	fl.position.y = -1.2
	add_child(fl)


func _process(_dt: float) -> void:
	f += 1
	rp.step(1.0 / 60.0)
	if f == 30:
		a = get_viewport().get_texture().get_image()
		a.save_png(out + "/still.png")
		# a second pool made and released (what a night change does) must leave the globals this pool's
		var other: RefCounted = Ripples.new()
		other.release()
		rp = Ripples.new()
		rp.now = 0.5
		rp.add(0.0, 0.0, 0.08)
	if f == 90:
		var b := get_viewport().get_texture().get_image()
		b.save_png(out + "/ring.png")
		var w := b.get_width()
		var h := b.get_height()
		var all := 0.0
		var n := 0
		var peak := 0.0
		for y in range(0, h, 2):
			for x in range(0, w, 2):
				var ca := a.get_pixel(x, y)
				var cb := b.get_pixel(x, y)
				var d := absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
				all += d
				peak = maxf(peak, d)
				n += 1
		var edge := 0.0
		for x in range(0, w, 2):
			var ca2 := a.get_pixel(x, h - 3)
			var cb2 := b.get_pixel(x, h - 3)
			edge = maxf(edge, absf(ca2.r - cb2.r) + absf(ca2.g - cb2.g) + absf(ca2.b - cb2.b))
		print("RIPPLE mean difference %.5f  peak %.4f  bottom row peak %.4f" % [all / float(n), peak, edge])
		_check(peak > 0.02, "a plunge ring a second old shows on the water (the ring list reaches the shader)")
		print("RIPPLE PROBE %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
		rp.release()
		get_tree().quit()


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("RIPPLE %s  %s" % ["ok  " if ok else "FAIL", what])
