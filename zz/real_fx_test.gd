extends Node3D
## The spells' effects against what the spells do (core/vfx/real), read from the kit's own live lists: no picture, no world, a level floor and a
## hill of 10 degrees. A ring that lies about its reach, a mark that is stolen or a fire left behind its foe is only a fault to the eye, so nothing
## else fails for it. Checks:
##   - each ground shape is as wide as the blow it tells of, and lies on the slope (and stays level beside a dais);
##   - a ward's circle outlives a full pool of other marks; a well's dark goes where the well goes, and goes out with it;
##   - the last dive of a Bound Shade, called from a rendered frame as its tween does, draws its ground;
##   - a burning foe's fire rides it and is as tall as it is; a shape goes unseen with the body it rides.
##   HOME=<scratch> godot --headless --path . res://zz/real_fx_test.tscn
const FLAT := Vector3(0.0, 0.0, 0.0)
const HILL := Vector3(200.0, 0.0, 0.0)
const HALL := Vector3(400.0, 0.0, 0.0)          ## a level floor with a dais a metre high to one side
const TILT := deg_to_rad(10.0)

class Foe extends Node3D:
	var hp_bar_y := 1.9

var bad := 0
var h: RealHost


func _ready() -> void:
	get_tree().current_scene = self
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(100, 60, 0)
	_floor(FLAT, 0.0)
	_floor(HILL, TILT)
	_floor(HALL, 0.0)
	_floor(HALL + Vector3(33.0, 1.0, 0.0), 0.0)
	h = RealFx.host()
	await _ticks(3)
	for at: Vector3 in [FLAT, HILL]:
		await _reach(at)
	NovaFx.burst(HALL, 6.0)
	_ok(_near(_rings(Vector3.UP), 6.0), "a dais beside him does not tip Nova's ring: %s" % [_rings(Vector3.UP)])
	await _clear()
	await _marks()
	await _well()
	await _fire()
	print("REALFX done bad=%d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _ok(c: bool, what: String) -> void:
	print(("ok   " if c else "FAIL ") + what)
	if not c:
		bad += 1


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## A moved node is where it was put (its drawn place is interpolated over a tick) and the host has drawn a frame since.
func _settled() -> void:
	await _ticks(3)
	await get_tree().process_frame
	await get_tree().process_frame


func _floor(at: Vector3, tilt: float) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(60, 2, 60)
	cs.shape = sh
	b.add_child(cs)
	add_child(b)
	b.basis = Basis(Vector3.BACK, tilt)
	b.position = at - b.basis.y


func _clear() -> void:
	h._later.clear()
	for a: RealHost.LayerAnim in h._layer_live.duplicate():
		a.t = INF
	for d: RealHost.DecalAnim in h._decal_live.duplicate():
		d.t = INF
	for l: RealHost.LightAnim in h._light_live.duplicate():
		l.t = INF
	await get_tree().process_frame
	await get_tree().process_frame
	await _ticks(1)                                             # (a spell is cast on the physics tick, where its ground is read)


## The live flat shapes (rings: no height) and marks, as [end radius, how far off the ground's normal in degrees].
func _rings(n: Vector3) -> Array:
	var out: Array = []
	for a: RealHost.LayerAnim in h._layer_live:
		if String(a.node.name).begins_with("RealSurf") and is_zero_approx((a.node.get_instance_shader_parameter(&"shape") as Vector4).z):
			out.append([maxf(a.s0.x, a.s1.x), rad_to_deg(a.basis.y.angle_to(n))])
	return out


func _decals(n: Vector3) -> Array:
	var out: Array = []
	for d: RealHost.DecalAnim in h._decal_live:
		out.append([d.node.size.x * 0.5, rad_to_deg(d.node.global_basis.y.angle_to(n))])
	return out


func _near(list: Array, r: float, slack := 0.06) -> bool:
	return list.any(func(e: Array) -> bool: return absf(float(e[0]) - r) <= r * slack and float(e[1]) < 2.0)


func _reach(at: Vector3) -> void:
	var where := "level" if at == FLAT else "on a 10 degree hill"
	var n := Vector3.UP if at == FLAT else Basis(Vector3.BACK, TILT).y
	NovaFx.burst(at, 6.0)
	_ok(_near(_rings(n), 6.0) and _near(_decals(n), 6.0), "Nova, 6 m %s: ring %s mark %s" % [where, _rings(n), _decals(n)])
	await _clear()
	PealFx.carillon(at, 5.0, 0)
	_ok(_near(_rings(n), 5.0), "Carillon, 5 m %s: %s" % [where, _rings(n)])
	await _clear()
	WakeFx.open(at, 4.5, 3.0)
	_ok(_near(_rings(n), 4.5), "the Wake, 4.5 m %s: %s" % [where, _rings(n)])
	await _clear()
	WellFx.open(at, 4.5, 3.0, 0.25)
	await get_tree().create_timer(0.5).timeout
	_ok(_near(_rings(n), 4.5) and _near(_decals(n), 4.5), "the Well, 4.5 m %s: ring %s seal %s" % [where, _rings(n), _decals(n)])
	await _clear()
	WardFx.plant(at, 7.0, 7.0)
	await get_tree().create_timer(0.5).timeout
	_ok(_near(_rings(n), 7.0) and _near(_decals(n), 7.0), "the Ward, 7 m %s: ring %s circle %s" % [where, _rings(n), _decals(n)])
	await _clear()
	BoltFx.ground_marks(at, 2.6)
	_ok(_near(_rings(n), 2.6 * 1.3), "the Lash %s: %s" % [where, _rings(n)])
	await _clear()
	await get_tree().process_frame                              # (a rendered frame, where the shade's tween calls it)
	ShadeFx.dive(at + Vector3.UP * 0.9, 3.0)
	await _ticks(2)
	_ok(_near(_rings(n), 3.0) and not h._decal_live.is_empty(), "Last Breath, 3 m %s: ring %s, %d marks" % [where, _rings(n), h._decal_live.size()])
	await _clear()


func _marks() -> void:
	var ward := Node3D.new()
	add_child(ward)
	WardFx.plant(FLAT, 7.0, 7.0, ward)
	await get_tree().create_timer(1.0).timeout
	for i in 12:
		RealFx.decal(Vector3(float(i), 0.0, 8.0), Vector3.UP, &"scorch", 0.8, 12.0, &"ember")
	_ok(_near(_decals(Vector3.UP), 7.0), "the ward's circle stays through a dozen scorches (%d marks)" % h._decal_live.size())
	ward.free()
	await _clear()


func _well() -> void:
	var well := Node3D.new()
	add_child(well)
	WellFx.open(FLAT, 4.5, 4.0, 0.25, well)
	await get_tree().create_timer(0.6).timeout
	well.position = Vector3(5.0, 0.0, 0.0)
	await _settled()
	var dark := h._light_live.filter(func(l: RealHost.LightAnim) -> bool: return l.dur > 2.0)
	_ok(dark.size() == 1 and absf((dark[0] as RealHost.LightAnim).node.global_position.x - 5.0) < 0.1, "a wandering well takes its dark with it (%d)" % dark.size())
	well.free()
	await get_tree().create_timer(RealHost.GONE_FADE + 0.2).timeout
	_ok(h._light_live.filter(func(l: RealHost.LightAnim) -> bool: return l.dur > 2.0).is_empty(), "and it goes out with it")
	await _clear()


func _fire() -> void:
	var foe := Foe.new()
	add_child(foe)
	var tall := {}
	for hb: float in [0.55, 1.9, 4.2]:
		foe.position = Vector3.ZERO
		foe.hp_bar_y = hb
		AfflictFx.lick(Vector3.UP * hb * 0.5, 1.0, foe)
		var a: RealHost.LayerAnim = h._layer_live.back()
		tall[hb] = (a.node.get_instance_shader_parameter(&"shape") as Vector4).z
		_ok(a.pos.y > -0.12 and absf(float(tall[hb]) / hb - 0.9) < 0.15, "a foe %.2f m high burns %.2f m high, from its feet up (%.2f)" % [hb, tall[hb], a.pos.y])
		foe.position = Vector3(3.0, 0.0, 0.0)
		await _settled()
		_ok(absf(a.node.global_position.x - 3.0) < 0.05, "and the fire is where it has run to")
		foe.visible = false
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(not a.node.visible, "unseen with its body")
		foe.visible = true
		await _clear()
	foe.free()
