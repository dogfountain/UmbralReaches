extends RefCounted
## (No class_name: const LitGlass := preload("res://core/world/lit_glass.gd").)
## Lit glass, one material for every model's lit `window_glass` and `lit lamp_glass` surface (Saltmarket's and the East Marches'
## hamlets, the Reach towns): lit_glass.gdshader's leaded panes. It replaced three StandardMaterials of their own (a flat
## emissive colour at three different strengths: the map audit's "orange cards", 22 Nov).

const SHADER := preload("res://core/world/lit_glass.gdshader")
const WINDOW := 0.9          ## windows: read across a town, under the bloom
const LAMP := 1.6            ## lamp glass: the lantern blooms

static var _mats := {}


## "window" (leaded, the hearth's warm) or "lamp" (clear, brighter and paler).
static func mat(kind := "window") -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if kind == "lamp":
		m.set_shader_parameter("glow", Color(1.0, 0.74, 0.42))
		m.set_shader_parameter("energy", LAMP)
		m.set_shader_parameter("leaded", 0.0)
	else:
		m.set_shader_parameter("energy", WINDOW)
	_mats[kind] = m
	return m
