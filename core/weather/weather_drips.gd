extends Node3D
## WHAT DRIPS AND WHAT STRIKES HIM (24 Dec). Under a crown the falling rain was taken out by the shelter map and nothing came in its place:
## a wood in a downpour was dry air, and the moment a storm passed the world stopped dripping but for a drop or two under a lit window.
##   DRIPS     big slow drops let go from the crowns and run off the eaves round the wanderer (weather_drip_fall.gdshader), fall what
##             height there is, and burst on the land, the paving or the water under them. They thicken over the first half minute of
##             rain (the leaves must fill first), hold through it, and go on for minutes after it, fewer and fewer; a fog bank wets the
##             crowns enough to let go now and then.
##   ON HIM    small bursts on his hood and shoulders while rain falls on him: none under a roof (WxState.cover), most in a downpour.
## Where they let go is read from the shelter map (shelter.gd: its crowns, its roofs and the open cell beside each), a few cells a frame
## when he has walked STRIDE m, into a small float texture the particles pick their points from. No rays, no per-drop script.
## Cost: two particle draws (at most 240 + 40 quads), and ~0.1 ms of script on the few frames in which the points are laid again;
## nothing when it is dry. A child of the weather's renderer (weather_fx.gd), warmed with it. Load by path.

const WxState := preload("res://core/weather/wx_state.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const FALL_SH := preload("res://core/weather/weather_drip_fall.gdshader")
const DRIP_SH := preload("res://core/weather/weather_drip.gdshader")

const AMOUNT := [70, 140, 240]        ## drops alive at most, by tier
const WORN := [14, 26, 40]            ## bursts on the wanderer at most, by tier
const POINTS := 384                   ## places kept (the nearest first)
const REACH := 440                    ## cells looked at: a disc of ~15 m
const PER_FRAME := 24                 ## cells a frame
const STRIDE := 3.0                   ## m he walks before they are laid again
const FULL := 220.0                   ## places enough for every drop: with fewer (one stall in a square) fewer drops fall
const FILL_S := 25.0                  ## s of rain until the crowns run
const DRY_S := 110.0                  ## s: how the drips thin out after it (to a third)
const FOG_K := 0.22                   ## a fog bank's drip against a downpour's
## his hood and shoulders, from his head bone's place, in the frame he faces (m)
const ON_HIM := [Vector3(0, 0.27, 0.0), Vector3(0.08, 0.24, 0.0), Vector3(-0.08, 0.24, 0.0), Vector3(0, 0.23, -0.1), Vector3(0.2, -0.07, 0.0),
	Vector3(-0.2, -0.07, 0.0), Vector3(0.31, -0.13, 0.0), Vector3(-0.31, -0.13, 0.0), Vector3(0.16, -0.07, -0.12), Vector3(-0.16, -0.07, -0.12),
	Vector3(0.36, -0.2, 0.03), Vector3(-0.36, -0.2, 0.03)]

var weather: Variant
var k := 0.0                          ## 0..1 how much drips now
var count := 0                        ## places laid (tests)
var _drip: GPUParticles3D
var _pm: ShaderMaterial
var _worn: GPUParticles3D
var _mats: Array[ShaderMaterial] = []
var _img: Image
var _tex: ImageTexture
var _at := Vector3.INF                ## where the places were last laid from
var _sweep_n := -1                    ## the shelter map's sweep they were laid from
var _i := -1                          ## the next cell to look at, -1 at rest
var _n := 0
var _c0 := Vector2i.ZERO
var _lo := INF
var _hi := -INF
var _push := Vector2.INF
var _light := Color(-1, -1, -1)
var _skel: Skeleton3D
var _head := -1


func setup(w: Variant, tier: int) -> void:
	name = "WeatherDrips"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # (placed every rendered frame)
	weather = w
	_img = Image.create(POINTS, 2, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	_drip = _emitter("WxDrip", AMOUNT[clampi(tier, 0, 2)], 2.1, _tex)
	_pm = _drip.process_material
	_worn = _emitter("WxOnHim", WORN[clampi(tier, 0, 2)], 0.3, null)
	_worn.local_coords = true                    # (the bursts ride on him: left in the world they trailed a metre behind a run)
	_worn.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	var wi := Image.create(ON_HIM.size(), 2, false, Image.FORMAT_RGBAF)
	for i in ON_HIM.size():
		var p: Vector3 = ON_HIM[i]
		wi.set_pixel(i, 0, Color(p.x, p.y, p.z, 0.0))
		wi.set_pixel(i, 1, Color(0.04, 0.0, 0.04, 0.0))
	var wm: ShaderMaterial = _worn.process_material
	wm.set_shader_parameter("points", ImageTexture.create_from_image(wi))
	wm.set_shader_parameter("count", ON_HIM.size())
	wm.set_shader_parameter("worn", 1.0)
	_mats[1].set_shader_parameter("crown", Vector2(0.026, 0.026))
	_mats[1].set_shader_parameter("strength", 0.9)


func _emitter(nm: String, amount: int, life: float, pts: Texture2D) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.name = nm
	g.amount = amount
	g.lifetime = life
	g.fixed_fps = 60
	g.local_coords = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.amount_ratio = 0.0
	g.emitting = false
	var pm := ShaderMaterial.new()
	pm.shader = FALL_SH
	if pts != null:
		pm.set_shader_parameter("points", pts)
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = DRIP_SH
	q.material = m
	_mats.append(m)
	g.draw_pass_1 = q
	add_child(g)
	return g


## Every frame (weather_fx.gd): `al` the air's light, the flash in it.
func step(cam: Camera3D, delta: float, al: Color) -> void:
	var rain := maxf(WxState.front_rain, WxState.wet if WxState.wet > 0.5 else 0.0) * (1.0 - smoothstep(0.4, 0.9, WxState.ice))      # (it hangs frozen in a hard frost)
	var want := maxf(rain, FOG_K * WxState.get_w("fog_bank"))
	if want > k:
		k = minf(want, k + delta / FILL_S)
	elif k > 0.0:
		k = maxf(want, k * exp(-delta / DRY_S) - delta * 0.0004)
	var here := 1.0 - maxf(Reg.indoor, WxState.shelter)
	_on_him(rain * here, delta)
	var sh: Node = weather.shelter if weather != null else null
	var on := k > 0.02 and here > 0.3 and sh != null
	if on:
		_places(sh, cam)
	on = on and count > 0
	if _drip.emitting != on:
		_drip.emitting = on
	if on:
		var r := clampf(k * clampf(float(count) / FULL, 0.04, 1.0), 0.0, 1.0)
		if absf(_drip.amount_ratio - r) > 0.004:
			_drip.amount_ratio = r
		var pw := WxState.dir * WxState.strength * 2.2
		if pw.distance_squared_to(_push) > 0.01:
			_push = pw
			_pm.set_shader_parameter("push", pw)
	if (on or _worn.emitting) and absf(al.r - _light.r) + absf(al.g - _light.g) + absf(al.b - _light.b) > 0.004:
		_light = al
		for m in _mats:
			m.set_shader_parameter("air_light", al)


## The rain on his hood and shoulders: the emitter stands at his head bone and turns with him.
func _on_him(rain: float, _delta: float) -> void:
	var r := clampf(rain * (0.45 + 0.55 * smoothstep(0.5, 1.0, WxState.wet)), 0.0, 1.0) * (1.0 - WxState.cover)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if r > 0.03 else null
	if pl != null and not is_instance_valid(_skel):
		_skel = _find_skel(pl)
		_head = _skel.find_bone("Head") if _skel != null else -1
	var on := pl != null and _head >= 0 and _skel.is_visible_in_tree()
	if _worn.emitting != on:
		_worn.emitting = on
	if not on:
		return
	if absf(_worn.amount_ratio - r) > 0.02:
		_worn.amount_ratio = r
	var xf := _skel.get_global_transform_interpolated()
	var fz := xf.basis.z
	_worn.global_transform = Transform3D(Basis(Vector3.UP, atan2(fz.x, fz.z)), xf * _skel.get_bone_global_pose(_head).origin)


## The skeleton his clips drive (the one with a Head and a staff orb), once.
static func _find_skel(pl: Node3D) -> Skeleton3D:
	for s: Node in pl.find_children("*", "Skeleton3D", true, false):
		var sk := s as Skeleton3D
		if sk.find_bone("Head") >= 0 and sk.find_bone("Prop_Orb") >= 0:
			return sk
	return null


## Lay the places again when he has walked on or the shelter map has gone round once more: PER_FRAME cells a frame, the nearest first.
func _places(sh: Node, cam: Camera3D) -> void:
	var cp := cam.global_position
	if _i < 0:
		if _at != Vector3.INF and Vector2(cp.x - _at.x, cp.z - _at.z).length() < STRIDE and _sweep_n == sh.sweeps * 2 + (1 if sh.swept() else 0):
			return
		_at = cp
		_sweep_n = sh.sweeps * 2 + (1 if sh.swept() else 0)
		_c0 = Vector2i(floori(cp.x / sh.CELL), floori(cp.z / sh.CELL)) - Vector2i(sh.N / 2, sh.N / 2)
		_i = 0
		_n = 0
		_lo = INF
		_hi = -INF
	var end := mini(_i + PER_FRAME, REACH)
	while _i < end and _n < POINTS:
		_cell(sh, _c0 + (sh._order[_i] as Vector2i))
		_i += 1
	if _i < REACH and _n < POINTS:
		return
	_i = -1
	count = _n
	_tex.update(_img.duplicate() as Image)           # a copy: the render thread uploads it later (W41)
	_pm.set_shader_parameter("count", count)
	_drip.global_position = Vector3(_at.x, 0.0, _at.z)
	if count > 0:
		_drip.visibility_aabb = AABB(Vector3(-18, _lo - 1.0, -18), Vector3(36, _hi - _lo + 2.0, 36))


## One cell of the map: a crown lets go anywhere under it; a roof lets go along each side that has open sky beside it.
func _cell(sh: Node, c: Vector2i) -> void:
	var v: Color = sh.cell(c)
	if v.a < 0.2:
		return
	var s: float = sh.CELL
	var x := (c.x + 0.5) * s
	var z := (c.y + 0.5) * s
	if v.a < 0.95:
		_place(sh, Vector3(x, v.b, z), Vector2(s * 0.5, s * 0.5), 0.5, Vector2(x, z))
		return
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if (sh.cell(c + d) as Color).a < 0.5:
			# (the eave lies between the two cells' middles; no bead is seen to hang there: only the drop that falls is)
			_place(sh, Vector3(x + d.x * s * 0.55, v.b + 0.2, z + d.y * s * 0.55), Vector2(absf(d.y) * s * 0.5 + 0.03, absf(d.x) * s * 0.5 + 0.03), 0.0, Vector2(x + d.x * s, z + d.y * s))


## `under`: where what it falls on is looked up (past an eave, the middle of the open cell beside it).
func _place(sh: Node, at: Vector3, spread: Vector2, hang: float, under: Vector2) -> void:
	if _n >= POINTS:
		return
	var y := RL.height_at(at.x, at.z)
	if RL.in_water(at.x, at.z):
		y = maxf(y, RL.water_y_at(at.x, at.z))
	var top: float = sh.top_at(under.x, under.y)
	if top < at.y - 0.3:                              # (paving or a step under it; its own roof is over it)
		y = maxf(y, top)
	if at.y < y + 1.2:
		return
	_img.set_pixel(_n, 0, Color(at.x, at.y, at.z, y + 0.01))
	_img.set_pixel(_n, 1, Color(spread.x, hang, spread.y, 0.0))
	_lo = minf(_lo, y)
	_hi = maxf(_hi, at.y)
	_n += 1


## Loading cover: a drop and a burst drawn at `at`, so the particle process and the draw's pipeline exist before the first rain.
func warm(on: bool, at := Vector3.ZERO) -> void:
	if on:
		_img.set_pixel(0, 0, Color(at.x, at.y, at.z, at.y - 0.1))
		_img.set_pixel(0, 1, Color(0.1, 0.0, 0.1, 0.0))
		_tex.update(_img.duplicate() as Image)
		_pm.set_shader_parameter("count", 1)
		_drip.global_position = at
		_drip.visibility_aabb = AABB(Vector3(-5, -5, -5) - Vector3(0, at.y, 0), Vector3(10, 10 + absf(at.y) * 2.0, 10))
		_worn.global_position = at
	else:
		_pm.set_shader_parameter("count", 0)
		count = 0
		_at = Vector3.INF
		_i = -1
	for g: GPUParticles3D in [_drip, _worn]:
		g.amount_ratio = 1.0 if on else 0.0
		g.emitting = on
