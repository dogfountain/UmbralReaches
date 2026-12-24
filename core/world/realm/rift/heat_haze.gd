extends RefCounted
## The heat shimmer: one flat sheet over the molten lake, the channel and the pool under the Ward Crag (world/zones/heat_haze.gdshader bends the
## screen behind it; from scratch, 21 Nov: the hot heart, not the crusted south). Built with the rift (its host moves to the endgame with it),
## no per-frame work.

const CENTRE := Vector3(7.0, -9.0, -56.0)
const HALF := Vector2(27.0, 38.0)              ## x -20..34, z -18..-94: the lake as wide as the pit's east wall now stands back
const FAR := 150.0 + 47.0                      ## m: the shader's reach (150) plus the sheet's half diagonal


static func build(host: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "HeatHaze"
	var pm := PlaneMesh.new()
	pm.size = HALF * 2.0
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load("res://world/zones/heat_haze.gdshader") as Shader
	m.set_shader_parameter("half_size", HALF)
	m.render_priority = -10            # drawn before every other blended thing: it paints the screen copy (made before any of them) back over the lake, and rubbed out
	                                   # the lavafalls, froth, smoke and sparks behind it whenever it was sorted after them
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 20.0
	# no pixel of the sheet is within the shader's 150 m reach once its centre is past FAR (150 m + its half diagonal): there it adds
	# nothing but still cost a copy of the screen every frame it was in view (from the summit, Lastlight's road, the east Marches).
	# Ended there with a short fade (there is nothing left to fade), and not pushed out by FadeGuard (its range_k is this one).
	mi.visibility_range_end = FAR
	mi.visibility_range_end_margin = 8.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.set_meta(&"range_k", Vector2(0.0, FAR))
	host.add_child(mi)
	mi.position = CENTRE
