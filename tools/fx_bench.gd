extends Node3D
## Ability effects bench: one CastFx/SpellFx signature fired in a dark studio lit and graded like the game's
## night (the night's environment: tonemap, glow), captured from a fixed camera at set times. Seconds per look,
## where the world capture (zz/skill_shots) takes minutes.
##   godot --path . --resolution 1280x720 res://tools/fx_bench.tscn -- --fx=storm [--tag=a]
## -> shots/fx_<fx>_<tag>_sheet.png (the frames in a row). Quits when done.
const CastFx := preload("res://core/vfx/cast_fx.gd")
const TIMES := [0.03, 0.08, 0.15, 0.25, 0.4, 0.65]
const TIMES_LONG := [0.1, 0.5, 1.0, 1.6, 2.4, 3.3]      ## held effects (the Well)
const FX := ["storm", "knives", "nova", "lance", "slash", "slash_v", "orb", "shards", "ward", "well", "bolt_hit", "muzzle"]

var fx := "storm"
var tag := "a"
var t := 0.0
var shot := 0
var frames: Array[Image] = []
var fired := false
var a := Vector3(-0.6, 1.5, 0.0)     ## the "staff head"
var b := Vector3(0.0, 1.0, -10.0)    ## the "target"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fx="):
			fx = arg.trim_prefix("--fx=")
		elif arg.begins_with("--tag="):
			tag = arg.trim_prefix("--tag=")
	Travel._busy = true
	var we := WorldEnvironment.new()
	we.environment = (load("res://world/zones/ascension/environment.tres") as Environment).duplicate()
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#8FA2FF")
	moon.light_energy = 0.5
	moon.rotation_degrees = Vector3(-40, 140, 0)
	add_child(moon)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.11, 0.1, 0.12)
	fm.roughness = 0.95
	floor_mi.material_override = fm
	add_child(floor_mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 0.2, 60)
	cs.shape = bs
	cs.position.y = -0.1
	sb.add_child(cs)
	add_child(sb)
	for p: Vector3 in [Vector3(0, 0, -10), Vector3(3.5, 0, -12), Vector3(-3, 0, -13)]:
		var post := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.35
		cm.height = 1.8
		post.mesh = cm
		post.position = p + Vector3.UP * 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.25, 0.22, 0.2)
		post.material_override = m
		add_child(post)
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(1.6, 2.4, 4.2)
	cam.look_at(Vector3(0.0, 1.0, -5.0))
	cam.current = true


func _process(delta: float) -> void:
	t += delta
	if not fired and t > 0.6:
		fired = true
		t = 0.0
		_fire()
		return
	if not fired:
		return
	var times: Array = TIMES_LONG if fx == "well" else TIMES
	if shot < times.size() and t >= float(times[shot]):
		frames.append(get_viewport().get_texture().get_image())
		shot += 1
	if shot >= times.size():
		_sheet()
		get_tree().quit()


func _fire() -> void:
	var violet := Color(1.3, 0.55, 3.0)
	match fx:
		"storm":
			var sk: Object = (load("res://core/skills/skill_storm.gd") as GDScript).new()
			sk.call("_bolt", a, b)
			CastFx.hit(b, a - b, sk.get("ARC"), 1.0)
			sk.call("_bolt", b, b + Vector3(3.5, 0.0, -2.0))
		"knives":
			for i in 5:
				var ang := lerpf(-0.35, 0.35, float(i) / 4.0)
				var k: Node3D = (load("res://core/skills/shade_knife.gd") as GDScript).new()
				k.set("dir", (Basis(Vector3.UP, ang) * Vector3.FORWARD).normalized())
				k.position = a
				add_child(k)
			CastFx.slash(Vector3(0.0, 1.1, -0.9), Vector3.FORWARD, -1.35, 1.5, 0.42, 2.2, violet, 0.22, 1.0, 0.6)
		"nova":
			SpellFx.nova(Vector3(0, 0, -5), 6.0)
			CastFx.slam(Vector3(0, 0, -5), 6.0, SpellFx.VIOLET, 1.0)
			CastFx.orb(Vector3(0, 0.9, -5), 0.1, 1.2, SpellFx.VIOLET_HOT, 0.14, 3.6)
			CastFx.orb(Vector3(0, 0.9, -5), 0.4, 5.1, SpellFx.VIOLET, 0.55, 1.7, Vector3(0.0, 1.4, 0.0))
			CastFx.shards(Vector3(0, 0, -5), 4.8, 12, SpellFx.VIOLET, 1.2, 1.5)
		"lance":
			SpellFx.lance_impact(b - Vector3.UP, Vector3.UP, 3.0, false)
		"slash":
			CastFx.slash(Vector3(0, 1.1, -0.9), Vector3.FORWARD, -1.05, 1.6, 0.48, 2.4, Color(1.5, 0.75, 2.8), 0.2, 1.0, 0.6)
		"slash_v":
			CastFx.slash(Vector3(0, 1.1, -0.9), Vector3.FORWARD, 0.0, 1.8, 0.6, 2.6, Color(1.5, 0.75, 2.8), 0.24, -1.0, 0.6)
		"orb":
			CastFx.orb(Vector3(0, 1.2, -5), 0.2, 1.4, violet, 0.6, 3.0)
		"shards":
			CastFx.shards(Vector3(0, 0, -5), 3.0, 10, violet, 1.2, 1.5)
		"ward":
			CastFx.pillar(Vector3(0, 0, -5), Color(2.6, 1.5, 0.55), 5.0)
			CastFx.slam(Vector3(0, 0, -5), 2.4, Color(2.4, 1.3, 0.45), 0.4)
			CastFx.beam(Vector3(0, 0, -5), Vector3(0, 6, -5), 0.16, Color(2.6, 1.6, 0.6), 0.8, 1.9)
		"well":
			var w: Node3D = (load("res://core/skills/umbral_well.gd") as GDScript).new()
			w.position = Vector3(0, 0, -6)
			add_child(w)
		"bolt_hit":
			CastFx.hit(b, a - b, Color(1.9, 1.0, 3.6), 0.45)
		"bolt":
			var bolt := (load("res://core/player/magic_bolt.tscn") as PackedScene).instantiate() as MagicBolt
			add_child(bolt)
			bolt.arm_with({})
			var d := (b - a).normalized()
			bolt.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), a)
			bolt.direction = d
			CastFx.muzzle(a, d, Color(1.3, 0.55, 3.0))
		"muzzle":
			CastFx.muzzle(a, (b - a).normalized(), violet, true)


func _sheet() -> void:
	var tw := 640
	var th := 360
	var sheet := Image.create(tw * 3, th * 2, false, Image.FORMAT_RGB8)
	for i in frames.size():
		var im := frames[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(tw, th, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(im, Rect2i(0, 0, tw, th), Vector2i((i % 3) * tw, (i / 3) * th))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	sheet.save_png(ProjectSettings.globalize_path("res://shots/fx_%s_%s_sheet.png" % [fx, tag]))
	print("FX_BENCH saved ", fx)
