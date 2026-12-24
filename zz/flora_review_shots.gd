extends Node
## Review captures of the Blender flora (docs/world_aaa/flora_blender.md), one window, run at a fixed 60 Hz so a strip is every frame:
##   tools/run_capture.sh godot --path . --fixed-fps 60 res://zz/flora_review_shots.tscn -- --out=<dir> [--part=stills,bisect,strips]
## stills   night stills of the meadow (60, 120), the Thornwood (-170, -50), the fen (150, 30) and Hearthward's green (0, 33), from eye
##          height and from 40 m up, in the clear night and in a forced gale: <out>/stills/<place>_<eye|high>_<calm|gale>.png
## bisect   the Thornwood from eye height in the gale, taking one thing away a frame: all, the weather's FX nodes hidden, the environment's
##          fog and volumetric fog off, the flora's range fades off, the wind globals at zero: <out>/bisect/<step>.png
## cover    the weather's cover at its peak, set here straight into its globals (core/weather/surface_cover.gdshaderinc; only where
##          the project declares them): snow everywhere, then ash with fresh char, at the meadow and the Thornwood from eye height and
##          from 40 m: <out>/cover/<place>_<eye|high>_<snow|ash>.png
## (order: stills, cover, strips, then the bisection, which leaves things off)
## strips   2 s at 60 Hz (every frame), the camera dollying forward at 2.5 m/s, at the meadow and the Thornwood, in a moderate wind and
##          in a gale driven here (the weather's wind node paused, no weather events): <out>/strips/<name>/fNNN.png (800 x 500), a
##          contact sheet of every 10th frame, and per frame the mean and the peak-cluster change against the frame before (a pop is
##          a spike over its neighbours: FLORA_STRIP lines)
## Quits itself when done, or after 1500 s of game time whatever happened.
const WxState := preload("res://core/weather/wx_state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")

const PLACES := {"meadow": Vector2(60, 120), "thornwood": Vector2(-170, -50), "fen": Vector2(150, 30), "green": Vector2(0, 33)}

var out := "/tmp"
var parts: PackedStringArray = ["stills", "cover", "bisect", "strips"]
var t := 0.0
var cam: Camera3D
var main: Node3D
var director: Node
var wind_node: Node
var plan: Array = []                 ## Callables, one step each; a step returns the seconds to wait before the next
var wait := 0.0
var started := false
# strip state
var strip := {}
var cover_live := false


func _ready() -> void:
	get_window().size = Vector2i(1600, 1000)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--part="):
			parts = a.trim_prefix("--part=").split(",")
	for d in ["stills", "cover", "bisect", "strips"]:
		DirAccess.make_dir_recursive_absolute(out.path_join(d))
	var m: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(m)


func _process(delta: float) -> void:
	t += delta
	if t > 1500.0:
		print("FLORA_REVIEW timeout")
		_quit()
		return
	Phys.drive(_step, delta)


func _step(d: float) -> void:
	if cover_live and cam != null:
		RenderingServer.global_shader_parameter_set(&"cover_eye", cam.global_position)
	if not started:
		main = get_tree().root.get_node_or_null("Main") as Node3D
		if main == null or main.get_node_or_null("RealmFlora") == null or t < 12.0:
			return
		started = true
		_setup()
		return
	if not strip.is_empty():
		_strip_frame(d)
		return
	wait -= d
	if wait > 0.0:
		return
	if plan.is_empty():
		print("FLORA_REVIEW done")
		_quit()
		return
	var f: Callable = plan.pop_front()
	wait = float(f.call())


func _setup() -> void:
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		(n as Node).queue_free()
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not String(c.name).begins_with("Weather"):
			(c as CanvasLayer).visible = false
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p:
		p.visible = false
	for n in get_tree().root.find_children("*", "Node", true, false):
		var s := n.get_script() as Script
		if s != null and s.resource_path.ends_with("weather_director.gd"):
			director = n
		if s != null and s.resource_path.ends_with("weather_wind.gd"):
			wind_node = n
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().root.add_child(cam)
	cam.current = true
	if "stills" in parts:
		for place: String in PLACES:
			for h in ["eye", "high"]:
				plan.append(_pose.bind(place, h))
				plan.append(_calm)
				plan.append(_shot.bind("stills", "%s_%s_calm" % [place, h]))
				plan.append(_gale)
				plan.append(_shot.bind("stills", "%s_%s_gale" % [place, h]))
	if "cover" in parts and RenderingServer.global_shader_parameter_get_list().has(&"cover_tex"):
		for kind in ["snow", "ash"]:
			plan.append(_cover.bind(kind))
			for place in ["meadow", "thornwood"]:
				for h in ["eye", "high"]:
					plan.append(_pose.bind(place, h))
					plan.append(_shot.bind("cover", "%s_%s_%s" % [place, h, kind]))
		plan.append(_cover.bind(""))
	if "strips" in parts:
		for place in ["meadow", "thornwood"]:
			for wk in [["moderate", 0.5, 0.3, 0.0], ["gale", 0.95, 0.75, 0.6]]:
				plan.append(_start_strip.bind(place, wk))
	if "bisect" in parts:
		plan.append(_pose.bind("thornwood", "eye"))
		plan.append(_gale)
		plan.append(_shot.bind("bisect", "1_all"))
		plan.append(_hide_fx)
		plan.append(_shot.bind("bisect", "2_no_weather_fx"))
		plan.append(_no_fog)
		plan.append(_shot.bind("bisect", "3_no_fog"))
		plan.append(_no_fade)
		plan.append(_shot.bind("bisect", "4_no_range_fades"))
		plan.append(_no_wind)
		plan.append(_shot.bind("bisect", "5_no_wind"))
	print("FLORA_REVIEW plan ", plan.size(), " steps")


# --- poses and weather -----------------------------------------------------------------------------------------------

func _ground(x: float, z: float) -> float:
	return RealmLayout.ground(main.get_world_3d().direct_space_state, x, z)


## The camera at a place: from eye height looking at the nearest tree 8-30 m off (or along the wind), or from 40 m up and 30 m back.
func _pose(place: String, h: String) -> float:
	var c: Vector2 = PLACES[place]
	var look := Vector3(c.x + 20.0, 0.0, c.y)
	var best := INF
	for tr: Array in Flora.trees:
		var b: Vector3 = tr[0]
		var dd := Vector2(b.x, b.z).distance_to(c)
		if dd > 8.0 and dd < 30.0 and dd < best:
			best = dd
			look = b + Vector3(0, float(tr[3]) * 0.4, 0)
	var gy := _ground(c.x, c.y)
	if h == "eye":
		if best == INF:
			look.y = gy + 2.0
		cam.look_at_from_position(Vector3(c.x, gy + 1.7, c.y), look)
	else:
		var dir := (Vector2(look.x, look.z) - c).normalized() if best < INF else Vector2(1, 0)
		var at := Vector3(c.x, gy, c.y)
		cam.look_at_from_position(at - Vector3(dir.x, 0, dir.y) * 30.0 + Vector3(0, 40.0, 0), at)
	cam.reset_physics_interpolation()
	print("FLORA_REVIEW pose %s %s at %s" % [place, h, cam.global_position])
	return 1.0


func _calm() -> float:
	if director != null:
		(director.get("events") as Array).clear()
	return 5.0                                  # (a gale before eases out over a few seconds: every second is 60 rendered frames here)


func _gale() -> float:
	if director != null:
		(director.get("events") as Array).clear()
		director.call("force", "gale")
	return 5.0


func _shot(sub: String, nm: String) -> float:
	var path := out.path_join(sub).path_join(nm + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("FLORA_REVIEW shot %s wind %.2f shear %.2f" % [path.get_file(), WxState.strength, WxState.shear])
	return 0.3


# --- the weather's cover at its peak -------------------------------------------------------------------------------------

## The cover map as the weather's sim would leave it at a kind's peak, the same everywhere: four tiles side by side, each 4 texels
## (a: snow, water, ash, ice; b: char, heat, dust, litter; c: blood, void, glow, strip; d: hue, cracks, drain, flat). "" clears it.
func _cover(kind: String) -> float:
	var tiles := [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]
	var on := Vector4.ZERO
	if kind == "snow":
		tiles[0] = Color(1.0, 0.0, 0.0, 0.25)
		on = Vector4(1, 0, 0, 0)
	elif kind == "ash":
		tiles[0] = Color(0.0, 0.0, 1.0, 0.0)
		tiles[1] = Color(0.75, 0.45, 0.0, 0.0)
		tiles[3] = Color(0.0, 0.4, 0.0, 0.0)
		on = Vector4(1, 1, 0, 1)
	var img := Image.create(16, 4, false, Image.FORMAT_RGBAF)
	for x in 16:
		for y in 4:
			img.set_pixel(x, y, tiles[x / 4])
	var land := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	land.fill(Color(0, 0, 0, 0))                                # (ground height -10: nothing counts as underground)
	RenderingServer.global_shader_parameter_set(&"cover_tex", ImageTexture.create_from_image(img))
	RenderingServer.global_shader_parameter_set(&"cover_land", ImageTexture.create_from_image(land))
	RenderingServer.global_shader_parameter_set(&"cover_on", on)
	cover_live = kind != ""
	print("FLORA_REVIEW cover ", kind if kind != "" else "cleared")
	return 2.0


# --- the bisection ---------------------------------------------------------------------------------------------------

func _hide_fx() -> float:
	var n := 0
	for nd in get_tree().root.find_children("*", "", true, false):
		var nm := String(nd.name)
		if nm == "WeatherFx" or nm.begins_with("MistBank") or nm in ["WindDebris", "DrizzleStreaks", "RainSplash", "WeatherSky", "WeatherKey", "WeatherLens"]:
			if nd is Node3D:
				(nd as Node3D).visible = false
				n += 1
			elif nd is CanvasItem:
				(nd as CanvasItem).visible = false
				n += 1
			elif nd is CanvasLayer:
				(nd as CanvasLayer).visible = false
				n += 1
	print("FLORA_REVIEW hid %d weather nodes" % n)
	return 0.5


func _no_fog() -> float:
	var env := get_viewport().world_3d.environment
	if env == null:
		var we := get_tree().root.find_children("*", "WorldEnvironment", true, false)
		env = (we[0] as WorldEnvironment).environment if not we.is_empty() else null
	if env != null:
		print("FLORA_REVIEW env fog %s vol %s" % [env.fog_enabled, env.volumetric_fog_enabled])
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
	return 0.5


func _no_fade() -> float:
	var host := main.get_node_or_null("RealmFlora")
	var n := 0
	var near := ""
	if host != null:
		var all: Array = []
		all.append_array(host.find_children("Flora_*", "MultiMeshInstance3D", true, false))
		all.append_array(StaticDraws.draws_in(host, "Flora_*"))
		for g: Object in all:
			var f: Array = g.get_meta(&"flora", [])
			if f.size() > 1 and (f[1] == "c" or f[1] == "s") and near == "" and String(g.name).begins_with("Flora_oak"):
				near = "%s begin %.1f end %.1f margin %.1f fade %d" % [g.name, g.visibility_range_begin, g.visibility_range_end,
					g.visibility_range_end_margin, g.visibility_range_fade_mode]
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			n += 1
	print("FLORA_REVIEW fades off on %d flora draws; an oak LOD0: %s" % [n, near])
	return 0.5


func _no_wind() -> float:
	if wind_node != null:
		wind_node.set_process(false)
	for g: StringName in [&"wind_strength", &"wind_turbulence", &"wx_shear"]:
		RenderingServer.global_shader_parameter_set(g, 0.0)
	return 0.3


# --- the motion strips -------------------------------------------------------------------------------------------------

func _start_strip(place: String, wk: Array) -> float:
	_pose(place, "eye")
	if director != null:
		(director.get("events") as Array).clear()
	if wind_node != null:
		wind_node.set_process(false)
	var nm := "%s_%s" % [place, wk[0]]
	DirAccess.make_dir_recursive_absolute(out.path_join("strips").path_join(nm))
	strip = {"name": nm, "i": -30, "str": float(wk[1]), "turb": float(wk[2]), "shear": float(wk[3]), "gx": 0.0,
		"fwd": -cam.global_transform.basis.z * Vector3(1, 0, 1), "prev": null, "sheet": Image.create(800 * 4, 500 * 3, false, Image.FORMAT_RGB8)}
	(strip.fwd as Vector3).y = 0.0
	strip.fwd = (strip.fwd as Vector3).normalized()
	return 0.0


## One frame of a strip: the wind globals driven (strength, turbulence and shear held; the gust field integrated from the speed the
## weather would give them), the camera dollied, the frame saved (the first 30 settle the wind and are not kept).
func _strip_frame(d: float) -> void:
	if director != null:
		(director.get("events") as Array).clear()
	var s := float(strip.str)
	var speed := 2.4 * (0.6 + 2.0 * s) * (1.0 + 0.5 * float(strip.shear))
	strip.gx = float(strip.gx) + speed * d
	RenderingServer.global_shader_parameter_set(&"wind_dir", Vector2(0.8, 0.6))
	RenderingServer.global_shader_parameter_set(&"wind_strength", s)
	RenderingServer.global_shader_parameter_set(&"wind_turbulence", float(strip.turb))
	RenderingServer.global_shader_parameter_set(&"wx_shear", float(strip.shear))
	RenderingServer.global_shader_parameter_set(&"wind_gust", Vector2(float(strip.gx), float(strip.gx)))
	var i: int = strip.i
	strip.i = i + 1
	if i >= 0:
		cam.global_position += (strip.fwd as Vector3) * 2.5 * d
		var img := get_viewport().get_texture().get_image()
		img.resize(800, 500, Image.INTERPOLATE_BILINEAR)
		img.convert(Image.FORMAT_RGB8)
		img.save_png(out.path_join("strips").path_join(strip.name).path_join("f%03d.png" % i))
		if i % 10 == 0 and i < 120:
			(strip.sheet as Image).blit_rect(img, Rect2i(0, 0, 800, 500), Vector2i((i / 10) % 4 * 800, (i / 10) / 4 * 500))
		var small := img.duplicate() as Image
		small.resize(200, 125, Image.INTERPOLATE_BILINEAR)
		if strip.prev != null:
			var pv: Image = strip.prev
			var sum := 0.0
			var peak := 0.0
			for y in range(0, 125, 5):              # 5 x 5 blocks: a pop is a block that jumps when its neighbours do not
				for x in range(0, 200, 5):
					var b := 0.0
					for yy in 5:
						for xx in 5:
							var a := small.get_pixel(x + xx, y + yy)
							var c := pv.get_pixel(x + xx, y + yy)
							b += absf(a.get_luminance() - c.get_luminance())
					b /= 25.0
					sum += b
					peak = maxf(peak, b)
			print("FLORA_STRIP %s f%03d mean %.4f peak %.4f" % [strip.name, i, sum / 1000.0, peak])
		strip.prev = small
	if i >= 119:
		(strip.sheet as Image).save_png(out.path_join("strips").path_join("%s_sheet.png" % strip.name))
		print("FLORA_REVIEW strip done ", strip.name)
		strip = {}
		if wind_node != null:
			wind_node.set_process(true)


func _quit() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	OS.kill(OS.get_process_id())
