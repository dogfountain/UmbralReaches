extends Node3D
## The trample field on a REAL renderer (the headless tests never draw it): a pusher walks 4 m along x at z = 2, then the probe reads
## back the sim's own picture and the mirror the grass shaders read (RdMirror, the `trample_tex` global), and draws the global on a
## ground plane through trample.gdshaderinc (what a grass blade's vertex would get).
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 640x360 res://zz/trample_probe.tscn [-- --out=/tmp/trample]
## Prints TRAMPLE lines and TRAMPLE PROBE PASS / FAIL n.
const Sim := preload("res://core/world/reactive/trample_sim.gd")

var sim: Node
var f := 0
var out := "/tmp/trample"
var fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	Settings.quality_preset = 2
	sim = Sim.new()
	add_child(sim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 12.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 10.0, 2.0), Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -1.0))
	cam.make_current()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, world_vertex_coords;
#include "res://core/world/reactive/trample.gdshaderinc"
varying vec3 wp;
varying vec3 tr;
void vertex() { wp = VERTEX; tr = trample_at(VERTEX.xz, CAMERA_POSITION_WORLD); }
void fragment() { vec3 t = trample_at(wp.xz, CAMERA_POSITION_WORLD); ALBEDO = vec3(abs(t.x) + abs(t.y), t.z, length(tr.xy)); }
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var pl := PlaneMesh.new()
	pl.size = Vector2(24.0, 24.0)
	pl.subdivide_width = 96
	pl.subdivide_depth = 96
	pl.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = pl
	mi.position = Vector3(0.0, 0.0, 2.0)
	add_child(mi)


func _process(_dt: float) -> void:
	f += 1
	var x := -2.0 + f * 0.1
	if f <= 40:
		sim.seg[0] = Vector4(x - 0.1, 2.0, x, 2.0)
		sim.prm[0] = Vector4(1.25, 0.9, 0.45, 1.0)      # the wanderer's own row (reactive_world.gd RADIUS, LEAN, FLATTEN, TRAIL)
	else:
		sim.prm[0] = Vector4.ZERO
	sim.tick(1.0 / 60.0, Vector2(0.0, 2.0))
	if f == 46:
		_read()
	if f == 50:
		get_viewport().get_texture().get_image().save_png(out + "/plane.png")
		var im := get_viewport().get_texture().get_image()
		var c := im.get_pixel(im.get_width() / 2, im.get_height() / 2)
		var e := im.get_pixel(8, 8)
		print("TRAMPLE plane centre %s corner %s" % [c, e])
		_check(c.g > 0.25, "the plane's centre (on the path) reads the flattening through the global")
		_check(e.r + e.g + e.b < 0.05, "the plane's corner (far from the path) reads nothing")
		print("TRAMPLE PROBE %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
		get_tree().quit()


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("TRAMPLE %s  %s" % ["ok  " if ok else "FAIL", what])


func _texel(im: Image, wx: float, wz: float) -> Color:
	var px := im.get_width()
	return im.get_pixel(posmod(int(floor(fposmod(wx, 64.0) / 64.0 * px)), px), posmod(int(floor(fposmod(wz, 64.0) / 64.0 * px)), px))


func _read() -> void:
	var mir = sim._mirror
	print("TRAMPLE steps %d  mirror copies %d fallback %s set_once %s" % [sim.steps, mir.copies, mir._fallback, mir._set_once])
	_check(mir.copies > 0 and not mir._fallback, "the mirror copies on the render thread (no per-frame texture global)")
	var a: Image = sim._vp[1 - sim._flip].get_texture().get_image()
	print("TRAMPLE sim picture %dx%d format %d" % [a.get_width(), a.get_height(), a.get_format()])
	for p in [Vector2(0.0, 2.0), Vector2(0.0, 2.5), Vector2(0.0, 1.5), Vector2(1.5, 2.3), Vector2(0.0, 6.0), Vector2(-1.9, 2.0)]:
		print("TRAMPLE sim at (%.1f, %.1f)  %s" % [p.x, p.y, _texel(a, p.x, p.y)])
	var up := _texel(a, 0.0, 2.6)      # (128 px over 64 m: these are the texels centred 0.75 m either side of the path)
	var dn := _texel(a, 0.0, 1.4)
	_check(up.g > 0.1 and dn.g < -0.1, "the lean points away from the path on both sides (signed, kept by the float target)")
	_check(_texel(a, 0.0, 2.0).b > 0.3, "the path is trodden flat")
	_check(_texel(a, 0.0, 2.0).a > 0.5, "the path leaves a trail")
	_check(absf(_texel(a, 0.0, 6.0).b) < 0.01, "4 m off the path nothing is written")
	# the first metres were laid 0.6 s ago: the lean has eased (4.5 s), not gone
	var old := _texel(a, -1.9, 2.5)
	_check(absf(old.g) > 0.05, "the start of the path still leans 0.6 s on")
	if mir.tex != null and mir.tex.texture_rd_rid.is_valid():
		var b: Image = mir.tex.get_image()
		if b != null:
			var d := 0.0
			for p in [Vector2(0.0, 2.0), Vector2(0.0, 2.6), Vector2(0.0, 1.4)]:
				var ca := _texel(a, p.x, p.y)
				var cb := _texel(b, p.x, p.y)
				d = maxf(d, absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b))
				print("TRAMPLE mirror at (%.1f, %.1f)  %s" % [p.x, p.y, cb])
			_check(d < 0.25, "the mirror holds the sim's picture (a frame behind): worst difference %.3f" % d)
		else:
			_check(false, "the mirror's picture could not be read back")
	else:
		_check(false, "the mirror has no texture")
