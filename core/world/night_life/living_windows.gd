extends Node
## LIVING WINDOWS: the village keeps hours. Every cottage with a window trail (Interiors.shaft "WindowTrail_n" at Hearthward,
## "WinTrail_<house>_n" at Weirford, its door's "DoorTrail_<house>" with it) has a bedtime of its own (the inns have none): lamps are lit at dusk one house after another, a few put out late in the night (the
## flame gutters three times, then goes), the warm panes dim with their light, and the far card (night registry,
## kind WINDOW) goes out with them, so a village thins to its last lit windows as the night wears on. At the late
## hours a dark house stirs when the wanderer walks by: a window lights as you pass and stays lit while you are near.
## It reads the night clock (Reg.clock) so it follows the Moon Course and the eclipse; no node per window, one pass
## four times a second over the houses (about forty).

const Reg := preload("res://core/world/night_life/night_registry.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const TICK := 0.25
const STIR_RANGE := 9.0
const STIR_HOLD := 34.0

class House:
	var key := ""
	var host: Node3D
	var lights: Array[Light3D] = []
	var panes: Array[MeshInstance3D] = []   ## Weirford's: the model's lit glass, dimmed by its own `lit` (w2_glow.gdshader)
	var mats: Array[ShaderMaterial] = []    ## Hearthward's: the lit glass (OssKit "glow", oss_glow.gdshader), a copy a house, dimmed by its `energy`
	var base: PackedFloat32Array = PackedFloat32Array()
	var open := 0.1                         ## clock time its lamp is lit
	var close := 2.0                        ## clock time it is put out (> 1: lit all night)
	var centre := Vector3.ZERO
	var lit := true
	var level := 1.0                        ## the pane's glow, eased
	var stirred := 0.0

var _houses: Array[House] = []
var _tick := 0.0
var _t := 0.0
var _waited := 0.0
var _built := false
static var _centres := PackedVector3Array()   ## each house's window centre (the folk's cats look for roofs above them)


func _process(delta: float) -> void:
	_t += delta
	if not _built:
		_waited += delta
		if _waited > 5.0:
			_waited = 0.0
			_build()
		return
	if not Reg.enabled:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	var dt := TICK - _tick
	_tick = TickPhase.next(_tick, TICK)
	_step(dt)


func _build() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var lights := root.find_children("Win*Trail_*", "Light3D", true, false)
	lights.append_array(root.find_children("DoorTrail_*", "Light3D", true, false))
	if lights.is_empty():
		_built = _waited_out()
		return
	_centres.clear()
	_add(lights)
	_built = true
	_tick = TickPhase.first(self, TICK)          # its pass on frames of its own (tick_phase.gd)
	var v := get_tree().get_first_node_in_group(&"village_root")
	if v != null:
		v.child_entered_tree.connect(_on_restored)


## A house of Hearthward's restored since (village_props.gd windows: a "Lit_<house>" holder): it keeps hours too, once its
## lights are up.
func _on_restored(n: Node) -> void:
	if String(n.name).begins_with("Lit_"):
		await get_tree().create_timer(1.0).timeout
		if is_instance_valid(n) and n.is_inside_tree():
			_add(n.find_children("Win*Trail_*", "Light3D", true, false))


## The houses these lights belong to. Hearthward's are a host each; Weirford's stand on one host, their house in the name.
func _add(lights: Array[Node]) -> void:
	var by_host := {}
	for n: Node in lights:
		var h := n.get_parent() as Node3D
		if h == null or h is Tavern:              # (the Kindled Keg does not close)
			continue
		var house := ""
		var nm := String(n.name)
		if nm.begins_with("WinTrail_"):
			house = nm.trim_prefix("WinTrail_").rsplit("_", true, 1)[0]
		elif nm.begins_with("DoorTrail_"):
			house = nm.trim_prefix("DoorTrail_")
		if house == "inn":
			continue
		var id := "%d %s" % [h.get_instance_id(), house]
		if not by_host.has(id):
			var hs := House.new()
			hs.host = h
			hs.key = "win_%d" % hash(String(h.get_path()) + house)
			var model := h.get_node_or_null("Bld_%s_model" % house) if house != "" else null
			if model != null:
				for p: Node in model.find_children("*WinLit*", "MeshInstance3D", true, false):
					hs.panes.append(p as MeshInstance3D)
			by_host[id] = hs
		(by_host[id] as House).lights.append(n as Light3D)
	for hs: House in by_host.values():
		var sum := Vector3.ZERO
		for l: Light3D in hs.lights:
			sum += l.global_position
		hs.centre = sum / float(maxi(hs.lights.size(), 1))
		var hv := absi(hash(hs.key))
		hs.open = 0.02 + 0.2 * float(hv % 100) / 100.0
		var kv := float((hv >> 7) % 100) / 100.0
		# a third keep their lamp lit till the grey, the rest go out between 55 % and 95 % of the night
		hs.close = 2.0 if kv < 0.33 else 0.55 + 0.4 * (kv - 0.33) / 0.67
		# (24 Dec: this looked for a "LitBody" no builder makes any more, so a house that went to bed kept its panes alight)
		if hs.panes.is_empty():
			for p: Node in hs.host.find_children("WindowGlow", "MeshInstance3D", true, false):
				var gm := (p as MeshInstance3D).material_override as ShaderMaterial
				if gm != null:
					var dup := gm.duplicate() as ShaderMaterial
					(p as MeshInstance3D).material_override = dup
					var e: Variant = dup.get_shader_parameter(&"energy")
					hs.mats.append(dup)
					hs.base.append(0.95 if e == null else float(e))          # (the shader's own default)
		hs.lit = lamp_on(hs.open, hs.close, Reg.clock, 0.0)
		hs.level = 1.0 if hs.lit else 0.0
		_glow(hs)
		for l: Light3D in hs.lights:
			l.visible = hs.lit
			Interiors.Flicker.dim(l, hs.level)
		_houses.append(hs)
		_centres.append(hs.centre)
		var gy := hs.centre.y - 1.4
		Reg.put(hs.key, hs.centre, Reg.Kind.WINDOW, minf(0.45 + 0.12 * float(hs.lights.size()), 0.95), gy, false, hs.lit)


## The house's panes at its level.
static func _glow(hs: House) -> void:
	for i in hs.mats.size():
		hs.mats[i].set_shader_parameter(&"energy", hs.base[i] * lerpf(0.04, 1.0, hs.level))
	for p: MeshInstance3D in hs.panes:
		if is_instance_valid(p):
			p.set_instance_shader_parameter(&"lit", hs.level)


func _waited_out() -> bool:
	return _t > 60.0


## The houses' window centres, once the village is found (empty before).
static func centres() -> PackedVector3Array:
	return _centres


## Is the house's lamp lit at clock time `c`? (before it opens: dark; between open and close: lit, with the last
## stretch before the close a gutter of three flickers)
static func lamp_on(open: float, close: float, c: float, t: float) -> bool:
	if c < open or c >= close:
		return false
	var left := close - c
	if left < 0.012:
		return sin(t * 17.0) + sin(t * 29.0) > -0.2 and left > 0.003 * (1.0 + sin(t * 5.0))
	return true


func _step(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3(1e6, 0, 1e6)
	var c := Reg.clock
	for hs: House in _houses:
		if not is_instance_valid(hs.host):
			continue
		var near := hs.centre.distance_to(cp)
		var want := lamp_on(hs.open, hs.close, c, _t)
		# late and dark: a house stirs when the wanderer passes, and keeps its lamp while he is near
		if not want and c > 0.7 and near < STIR_RANGE and (absi(hash(hs.key)) % 3) == 0:
			hs.stirred = STIR_HOLD
		if hs.stirred > 0.0:
			hs.stirred -= dt if near < 40.0 else dt * 3.0
			want = want or hs.stirred > 0.0
		if want != hs.lit or absf(hs.level - (1.0 if want else 0.0)) > 0.01:
			hs.lit = want
			hs.level = move_toward(hs.level, 1.0 if want else 0.0, dt * 0.8)
			_glow(hs)
			for lv: Variant in hs.lights:                    # its light goes down and comes up with its panes (24 Dec: it was cut off and on)
				if is_instance_valid(lv):
					Interiors.Flicker.dim(lv as Light3D, hs.level)
		for l: Light3D in hs.lights:
			if is_instance_valid(l):
				l.visible = hs.level > 0.02
		Reg.set_on(hs.key, hs.lit and hs.level > 0.15)
