extends Node3D
## THE WEATHER'S LOCAL LIGHTS (WxState.set_local: wisps, a meteor's head and its glowing stone, burning trees and grass). Until the lighting
## system renders them (WxState.lit_by_director) two shadowless omnis show the two that matter most to the eye: the strongest FOR ITS
## DISTANCE (by strength alone a tree burning 300 m off took a light from the grass fire at his feet). A light keeps its owner until
## another beats it by KEEP_K (two burning trees' flicker traded places twice a second and the glow jumped between them), and changes
## hands through dark, over FADE_S. Built and stepped by weather_fx.gd. Load by path.

const WxState := preload("res://core/weather/wx_state.gd")
const KEEP_K := 1.3
const FADE_S := 0.25                   ## s
const NEAR := 12.0                     ## m: at this distance a light counts half

var _lights: Array[OmniLight3D] = []
var _own: Array = [null, null]         ## whose light each shows (the owner's own dictionary), and how far it is faded in
var _k := PackedFloat32Array([0.0, 0.0])


func _ready() -> void:
	name = "WeatherLocals"
	for i in 2:
		var l := OmniLight3D.new()
		l.name = "WxLocal%d" % i
		l.shadow_enabled = false
		l.omni_attenuation = 1.4
		l.light_volumetric_fog_energy = 0.4
		l.visible = false
		add_child(l)
		_lights.append(l)


func step(eye: Vector3, delta: float) -> void:
	var ll: Array = WxState.light.get("local_lights", [])
	if (ll.is_empty() or WxState.lit_by_director) and _own[0] == null and _own[1] == null:
		return
	# the two best, without sorting (no allocation)
	var b0: Variant = null
	var b1: Variant = null
	var s0 := 0.0
	var s1 := 0.0
	if not WxState.lit_by_director:
		for e: Dictionary in ll:
			var sc := float(e.get("energy", 0.0)) / (1.0 + eye.distance_to(e.pos) / NEAR)
			if is_same(e, _own[0]) or is_same(e, _own[1]):
				sc *= KEEP_K
			if sc > s0:
				b1 = b0
				s1 = s0
				b0 = e
				s0 = sc
			elif sc > s1:
				b1 = e
				s1 = sc
	for i in _lights.size():
		var l := _lights[i]
		var held := _own[i] != null and (is_same(_own[i], b0) or is_same(_own[i], b1))
		if not held and _k[i] <= 0.0:
			_own[i] = null
			for b: Variant in [b0, b1]:
				if b != null and _own[i] == null and not is_same(b, _own[1 - i]):
					_own[i] = b
			held = _own[i] != null
		_k[i] = move_toward(_k[i], 1.0 if held else 0.0, delta / FADE_S)
		l.visible = _own[i] != null
		if _own[i] == null:
			continue
		var e: Dictionary = _own[i]          # (kept while it fades, though its fire has gone from the list)
		l.global_position = e.pos
		l.light_color = e.color
		l.light_energy = float(e.energy) * _k[i]
		l.omni_range = float(e.range)


## The loading cover: both on at `at`, all but dark.
func warm(on: bool, at := Vector3.ZERO) -> void:
	for l in _lights:
		l.visible = on
		if on:
			l.global_position = at
			l.light_energy = 0.001
