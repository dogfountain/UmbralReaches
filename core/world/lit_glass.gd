extends RefCounted
## (No class_name: const LitGlass := preload("res://core/world/lit_glass.gd").)
## Lit glass, ONE look for every lit pane in the Realm (Luke, 22 Nov: "if there is a certain type of thing, it needs to be
## universal"): the models' lit `window_glass` and `lamp_glass` surfaces (Saltmarket's and the East Marches' hamlets, the Reach
## towns) take the kit's own lit glass, OssKit "glow" (world/areas/ossuary/oss_glow_one.gdshader: leaded quarries in world space,
## each pane its own warmth, dimmer edge-on, blending to the glass's average far off), which the abbey, the kit windows, lanterns
## and sconces already wear. It replaced three StandardMaterials of their own (a flat emissive colour at three strengths: the map
## audit's "orange cards", 22 Nov).

const SHADER := preload("res://world/areas/ossuary/oss_glow_one.gdshader")
const WINDOW := 0.95         ## the kit's own glass energy
const LAMP := 1.5            ## lamp glass: clear (one pane), paler and brighter

static var _mats := {}


const SLIT := 0.82           ## a slit's leaded lights: dimmer, uneven (the brightest pane under the grade's 1.15 glow line)

## "window" (leaded), "lamp" (clear) or "slit" (1 Dec: small upright leaded lights, each pane its own warmth, grime, a faint uneven
## room behind; the Wardens' keeps' slits and every kit window read as flat orange panels in the clear "lamp" glass).
static func mat(kind := "window") -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if kind == "slit":
		m.set_shader_parameter("glass", Color(1.0, 0.66, 0.36))
		m.set_shader_parameter("energy", SLIT)
		m.set_shader_parameter("style", 1.0)
	elif kind == "lamp":
		m.set_shader_parameter("glass", Color(1.0, 0.74, 0.42))
		m.set_shader_parameter("energy", LAMP)
		m.set_shader_parameter("quarry", 0.001)
	else:
		m.set_shader_parameter("energy", WINDOW)
	_mats[kind] = m
	return m
