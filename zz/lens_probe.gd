extends Control
## The weather's screen layer on its own (core/weather/weather_post.gdshader: frost at the screen's edges, tint, vignette) over a
## night-blue backdrop with a few bright points, at the frost values given: one still each.
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 res://zz/lens_probe.tscn -- [--out=/tmp/lens] [--frost=0.4,0.8,1.0] [--tag=a] [--blizzard]
var out := "/tmp/lens"
var tag := "a"
var vals: Array = [0.4, 0.8, 1.0]
var f := 0
var i := 0
var mat: ShaderMaterial


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--frost="):
			vals = []
			for s in a.trim_prefix("--frost=").split(","):
				vals.append(float(s))
	DirAccess.make_dir_recursive_absolute(out)
	var vs := get_viewport_rect().size
	var bg := ColorRect.new()
	bg.size = vs
	var bsh := Shader.new()
	bsh.code = """shader_type canvas_item;
void fragment() {
	vec3 sky = mix(vec3(0.05, 0.08, 0.16), vec3(0.015, 0.02, 0.05), UV.y);
	float hill = smoothstep(0.0, 0.01, UV.y - 0.62 - 0.08 * sin(UV.x * 9.0) - 0.03 * sin(UV.x * 31.0));
	vec3 c = mix(sky, vec3(0.01, 0.02, 0.03), hill);
	c += vec3(1.0, 0.6, 0.25) * smoothstep(0.012, 0.0, distance(UV * vec2(1.78, 1.0), vec2(0.5, 0.7)));
	COLOR = vec4(c, 1.0);
}"""
	var bm := ShaderMaterial.new()
	bm.shader = bsh
	bg.material = bm
	add_child(bg)
	var r := ColorRect.new()
	r.size = vs
	mat = ShaderMaterial.new()
	mat.shader = load("res://core/weather/weather_post.gdshader")
	mat.set_shader_parameter("aspect", vs.x / vs.y)
	r.material = mat
	add_child(r)
	mat.set_shader_parameter("frost", float(vals[0]))
	if "--blizzard" in OS.get_cmdline_user_args():       # the blizzard's own tint and vignette under the ice (weather_kinds.gd "post")
		mat.set_shader_parameter("tint", Color(0.7, 0.8, 1.0, 0.18))
		mat.set_shader_parameter("vig", 0.3)


func _process(_dt: float) -> void:
	f += 1
	if f % 6 == 0:
		get_viewport().get_texture().get_image().save_png("%s/%s_frost_%02d.png" % [out, tag, int(round(float(vals[i]) * 10.0))])
		i += 1
		if i >= vals.size():
			get_tree().quit()
			return
		mat.set_shader_parameter("frost", float(vals[i]))
