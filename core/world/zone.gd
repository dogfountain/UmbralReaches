class_name Zone
extends Node3D
## Shared shell for a playable night. A zone owns grade, settings, window scale, and lights.
## Unique atmosphere, props, and tools stay in the child script; call finish_zone_setup() last.

@onready var _grade: CanvasLayer = $Grade
@onready var _grade_mat: ShaderMaterial = ($Grade/Rect as ColorRect).material
@onready var _player: Player = $Player
@onready var _env: Environment = ($WorldEnvironment as WorldEnvironment).environment
@onready var _moon: DirectionalLight3D = $Moon
@onready var _cam: Camera3D = $Player/CameraRig/Pitch/SpringArm/Camera

var _gloom_target := 0.0
var _gloom_vis := 0.0
var _eye := 1.0                      ## the eye's exposure: dips in a firelit room, recovers in the night (never above 1.15: the weather's bias)
var _eye_t := 0.0
var _eye_in := 0.0
const LoadingScreen := preload("res://ui/loading_screen.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const GradeHdr := preload("res://world/post/grade_hdr.gd")
const QUICK_SCALES := [0.0, 1.0, 0.85, 0.7, 0.5]
var _quick_scale_step := 0
var _lights: Array[Light3D] = []
var _applied_size_index := -1
var _boot_t0 := 0


func _ready() -> void:
	_boot_t0 = Time.get_ticks_usec()
	_eye_t = TickPhase.first(self, 0.25)
	# cover the build and the shader warm-up (ui/loading_screen.gd; skipped under zz/ harnesses)
	LoadingScreen.open(self)
	var gw := GlyphWarm.new()        # every glyph in its font cache before text draws it (ui/glyph_warm.gd: the render thread)
	gw.name = "GlyphWarm"
	add_child(gw)
	Events.gloom_changed.connect(func(v: float, m: float) -> void: _gloom_target = v / m)
	Events.player_hurt.connect(_on_player_hurt)
	get_window().size_changed.connect(_on_window_resized)
	Settings.changed.connect(_apply_settings)
	if OS.has_feature("template"):
		_held_watch = Timer.new()
		_held_watch.name = "HeldWatch"
		_held_watch.wait_time = 0.25
		_held_watch.process_mode = Node.PROCESS_MODE_ALWAYS
		_held_watch.timeout.connect(_watch_held)
		add_child(_held_watch)
		_held_watch.start()


func finish_zone_setup() -> void:
	if get_node_or_null("BoltPool") == null:
		var pool := BoltPool.new()
		pool.name = "BoltPool"
		add_child(pool)
	if get_node_or_null("GloomWorld") == null:
		var gw := GloomWorld.new()
		gw.name = "GloomWorld"
		add_child(gw)
		gw.setup(self, _grade_mat, _env)
	refresh_lights()
	_apply_settings()
	call_deferred("_restore_kindles")
	_diag_later()
	print("BOOT setup_ms=%.1f" % ((Time.get_ticks_usec() - _boot_t0) * 0.001))
	_log_first_frame()


func _log_first_frame() -> void:
	await get_tree().process_frame
	print("BOOT first_frame_ms=%.1f driver=%s method=%s" % [
		(Time.get_ticks_usec() - _boot_t0) * 0.001,
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_current_rendering_method()])


func _diag_later() -> void:
	if not OS.is_debug_build() and "--diag" not in OS.get_cmdline_user_args():
		return
	var tree := get_tree()
	if tree == null:
		push_error("Zone._diag_later tree null")
		return
	await tree.create_timer(0.45).timeout
	if not is_instance_valid(self):
		return
	BootDiag.run(self)


func _restore_kindles() -> void:
	Travel.restore_kindles(self)


var _hurt := 0.0


func _on_player_hurt(amount: float, from_pos: Vector3) -> void:
	_hurt = clampf(0.4 + amount / 50.0, 0.4, 0.85)
	var dir := Vector2.ZERO
	if from_pos != Vector3.INF and _cam:
		var to := from_pos - _cam.global_position
		var local := _cam.global_basis.inverse() * to
		dir = Vector2(local.x, -local.z).normalized() * Vector2(1.0, -1.0)   # screen x right, y down
	_grade_mat.set_shader_parameter("hurt_dir", dir)
	_grade_mat.set_shader_parameter("hurt", _hurt)


var _spawn_checked := false


## The save's checkpoint is where the wanderer wakes. A save from an older layout (a brazier that
## moved, the pre-Realm world) or a damaged one could put that point inside rock or over nothing:
## once the night is built, check it, and wake at the spawn brazier instead if it is not standable.
func _check_saved_spawn() -> void:
	_spawn_checked = true
	var saved := Travel.checkpoint_for(scene_file_path)
	if saved == Vector3.INF or _player == null:
		return
	# the player was moved since (a test, a portal): leave them. Falling straight down from the point
	# (it was over nothing) still counts as being there.
	var p := _player.global_position
	if Vector2(p.x - saved.x, p.z - saved.z).length() > 1.0:
		return
	var why := _unstandable(saved)
	if why == "":
		return
	# first try the ground right there (an old save from before a brazier's point was dropped onto
	# the ground), then the spawn brazier
	var to := Vector3.INF
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(saved + Vector3.UP * 3.0, saved + Vector3.DOWN * 6.0, Layers.WORLD | Layers.PROPS, [_player.get_rid()]))
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.7:
		var near := (hit.position as Vector3) + Vector3.UP * 0.15
		if _unstandable(near) == "":
			to = near
	if to == Vector3.INF:
		var sanct := get_node_or_null("Zone/Braziers/Sanctuary") as Brazier
		if sanct == null:
			push_warning("Zone: no Sanctuary brazier at Zone/Braziers/Sanctuary; waking at the default point")
		to = sanct.spawn_point() if sanct != null else Vector3(0.0, 0.4, 26.5)
	push_warning("Zone: saved checkpoint %s is %s; waking at %s instead" % [saved, why, to])
	_player.teleport(to)
	_player.set_checkpoint(to)                   # the save gets the corrected point too


## "" if a body can stand at `at` (ground within 30 m below, no solid at chest height), else why not.
func _unstandable(at: Vector3) -> String:
	var space := get_world_3d().direct_space_state
	var mask := Layers.WORLD | Layers.PROPS
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 30.0, mask, [_player.get_rid()])
	if space.intersect_ray(ray).is_empty():
		return "over nothing (or under the ground)"
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.0
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0)
	q.collision_mask = mask
	q.exclude = [_player.get_rid()]
	if not space.intersect_shape(q, 1).is_empty():
		return "inside a solid"
	return ""


func _process(delta: float) -> void:
	if not _spawn_checked and has_meta("realm_done"):
		Phys.at_tick(_check_saved_spawn)         # its rays run in the physics window (physics on its own thread)
	RenderingServer.global_shader_parameter_set("sky_time", Time.get_ticks_msec() * 0.001)
	if _hurt > 0.0:
		_hurt = maxf(0.0, _hurt - delta * 2.2)
		_grade_mat.set_shader_parameter("hurt", _hurt)
	_adapt_eye(delta)
	if _grade_fx != null and _grade_fx.enabled:
		_grade_fx_t -= delta
		if _grade_fx_t <= 0.0:
			_grade_fx_t = TickPhase.next(_grade_fx_t, 0.25)
			_grade_fx.params = GradeHdr.from_material(_grade_mat)      # region_grade.gd moves the tints by region
	var next := move_toward(_gloom_vis, _gloom_target, delta * 0.8)
	if not is_equal_approx(next, _gloom_vis):
		_gloom_vis = next
		_grade_mat.set_shader_parameter("gloom", _gloom_vis)


## Eye adaptation (24 Nov lighting pass; LightingQuality.EYE_ADAPT, Medium and High, free): in a warm room the exposure eases down a
## tenth (the eye takes the fire, the frame does not blow out), and stepping back out it recovers slowly (about 4 s) so the night
## first reads a little darker and then opens. The room never brightens the night (the room's want is at most 1.0); only the
## weather's bias may lift it, and never above 1.15 (a whiteout). A plain script ease instead of the camera's auto exposure, whose
## mapping can lift a dark night. Interiors.at is a few box tests, read four times a second (a TickPhase tick: umbral-donts).
const EYE_ROOM := 0.9
const EYE_IN_RATE := 0.35            ## per second down into a room (about 0.3 s)
const EYE_OUT_RATE := 0.025          ## per second back out (about 4 s)
var _night_air: Node = null           ## core/world/night_air.gd (the weather's exposure bias): LightDirector's child, looked up by path


func _adapt_eye(delta: float) -> void:
	# Low has no room adaptation, but it keeps the weather's eye: this returned before the bias was read, so on Low an
	# eclipse storm, a void storm and a whiteout came without their exposure (-0.3, -0.2, +0.15 stops; 27 Nov).
	if not LightingQuality.eye_adapt():
		_eye_in = 0.0
	else:
		_eye_t -= delta
		if _eye_t <= 0.0:
			_eye_t = TickPhase.next(_eye_t, 0.25)
			_eye_in = Interiors.at(_player.global_position) if _player != null and _player.is_inside_tree() else 0.0
	# the weather's eye (WxState.light.exposure_bias through NightAir, in stops): an eclipse darker, a whiteout brighter; never above 1.15
	var bias := float(_night_air.get("exposure_bias")) if _night_air != null and is_instance_valid(_night_air) else 0.0
	if _night_air == null and Engine.get_process_frames() % 120 == 0:
		# (30 Nov: by path, LightDirector's own child (light_director.gd adds it), not a find_child over the whole tree, which ran up to
		# ten times over ~110k nodes; --no-light-director has none, and the path costs nothing)
		_night_air = get_node_or_null(^"LightDirector/NightAir")
	var want := minf(lerpf(1.0, EYE_ROOM, _eye_in) * pow(2.0, bias), 1.15)
	var next := move_toward(_eye, want, (EYE_IN_RATE if want < _eye else EYE_OUT_RATE) * delta)
	if not is_equal_approx(next, _eye):
		_eye = minf(next, 1.15)
		_env.tonemap_exposure = _eye


## F1 hides the grade for this run only (a dev key, as F4 and F8: not saved, not on the Controls page). (14 Dec: it was a
## player key that flipped the saved Colour Grade, so one stray F1 took the night's tint and the Gloom's vignette for good.)
var _dev_grade_off := false


## The developer keys (F1, F4, F8) answer a `-- --dev` run only. (14 Dec: also OS.has_feature("editor"), which Luke's app
## has too, since it runs the editor binary.)
static func dev_keys() -> bool:
	return OS.is_debug_build() and "--dev" in OS.get_cmdline_user_args()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_grade") and dev_keys():
		_dev_grade_off = not _dev_grade_off
		_grade.visible = Settings.grade_enabled and not _dev_grade_off
		_apply_grade_path()
	elif event.is_action_pressed("render_scale") and dev_keys():      # F4: a dev key, as F8 (UI-19; world/main.gd _dev_keys)
		_quick_scale_step = (_quick_scale_step + 1) % QUICK_SCALES.size()
		Settings.render_scale = QUICK_SCALES[_quick_scale_step]
		Settings.apply()
	elif event.is_action_pressed("fullscreen") or is_mac_fullscreen(event):
		Settings.fullscreen = not Settings.fullscreen
		Settings.apply()


## Ctrl + Cmd + F, a Mac's own fullscreen chord (an Apple keyboard's F11 shows the desktop). Not an InputMap binding: the
## Controls page names one key per action, and F alone is the Ward, so the press lets go of what the chord's F fired.
static func is_mac_fullscreen(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != KEY_F or not k.ctrl_pressed or not k.meta_pressed:
		return false
	for a: StringName in InputMap.get_actions():
		if a != &"fullscreen" and not String(a).begins_with("ui_") and k.is_action(a):
			Input.action_release(a)
	return true


func _apply_settings() -> void:
	var w := get_window()
	if _moving_screen:
		return                      # _move_to_screen re-applies everything once the window lands
	if _wants_other_screen():
		_move_to_screen(Settings.monitor)
		return
	var want_mode := Window.MODE_FULLSCREEN if Settings.fullscreen else Window.MODE_WINDOWED
	if w.mode != want_mode:
		w.mode = want_mode
	if not Settings.fullscreen and Settings.window_size_index != _applied_size_index:
		w.size = Settings.WINDOW_SIZES[clampi(Settings.window_size_index, 0, Settings.WINDOW_SIZES.size() - 1)]
	_applied_size_index = Settings.window_size_index
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Settings.vsync else DisplayServer.VSYNC_DISABLED)
	_apply_output()
	_apply_render_scale()
	_apply_aa()
	Atmosphere.apply_zone_settings(self, _env, _cam, _moon)
	_grade.visible = Settings.grade_enabled and not _dev_grade_off
	_apply_grade_path()
	_cam.fov = Settings.fov
	_player.mouse_sensitivity = Settings.mouse_sensitivity
	if "stick_sensitivity" in _player:
		_player.set("stick_sensitivity", Settings.stick_sensitivity)
	_player.invert_y = Settings.invert_y
	Engine.max_fps = _fps_cap()
	var blur := MotionBlur.attach(_cam)
	if blur:
		blur.strength = Settings.motion_blur


## VIS-1 (30 Nov, the visuals audit): the grade's hue pull, saturation, split tone and contrast on the HDR colour before the tonemap
## (world/post/grade_hdr.gd + .glsl, a CompositorEffect on the WorldEnvironment) instead of on the 8-bit screen after it. OFF by
## default, the shipped path unchanged: project setting umbral/rendering/grade_pre_tonemap = true, or `-- --grade-hdr`, turns it on
## once it has been looked at in a run (its masks read a 2.2-gamma stand-in for the display: the look will move a little).
var _grade_fx: GradeHdr
var _grade_fx_t := 0.0


func _apply_grade_path() -> void:
	var want := Settings.grade_enabled and not _dev_grade_off and (bool(ProjectSettings.get_setting("umbral/rendering/grade_pre_tonemap", false)) \
		or "--grade-hdr" in OS.get_cmdline_user_args())
	if want and _grade_fx == null:
		var we := get_node_or_null(^"WorldEnvironment") as WorldEnvironment
		if we == null:
			return
		_grade_fx = GradeHdr.new()
		_grade_fx.params = GradeHdr.from_material(_grade_mat)
		_grade_fx_t = TickPhase.first(self, 0.25)
		var c := Compositor.new()
		var effs: Array[CompositorEffect] = [_grade_fx]
		c.compositor_effects = effs
		we.compositor = c
	if _grade_fx != null:
		_grade_fx.enabled = want
	_grade_mat.set_shader_parameter("pre_tonemap", 1.0 if want and _grade_fx != null else 0.0)


## The frame cap: the player's own, or a low one while the game is not in front (behind other windows: BACK_FPS;
## minimized: HIDDEN_FPS). Unfocused it rendered at the full refresh rate and burned the CPU, the GPU and the battery
## for nobody. The shipped game only (a template build): dev runs and the tests' windows are often unfocused.
const BACK_FPS := 30
const HIDDEN_FPS := 10
const HELD_FPS := 60                     ## paused (menus, the map, the character screen) or under the loading cover: the
                                         ## world behind them was drawn at the full rate (120+) for a still picture
var _focused := true
var _held := false
var _held_watch: Timer


## Paused or loading, looked at four times a second on an always-running timer (the Zone itself stops when paused).
func _watch_held() -> void:
	var held := get_tree().paused or get_node_or_null("LoadingScreen") != null
	if held != _held:
		_held = held
		Engine.max_fps = _fps_cap()


func _fps_cap() -> int:
	var own := Settings.effective_max_fps()
	if not OS.has_feature("template") or (_focused and not _held):
		return own
	var low := HELD_FPS
	if not _focused:
		low = HIDDEN_FPS if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED else BACK_FPS
	return low if own == 0 else mini(own, low)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		Engine.max_fps = _fps_cap()


func cached_lights() -> Array:
	return _lights


func refresh_lights() -> void:
	_lights.clear()
	for node in find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light:
			_lights.append(light)


## The whole night's lights after the Realm's build (LightPolicy.realm_pass hands over the list it already walked). The cache was
## taken once at finish_zone_setup, before the Realm modules added their ~477 lights, so a Shadows or preset change in play never
## reached them (30 Nov, the visuals audit LL-17).
func set_cached_lights(list: Array) -> void:
	_lights.clear()
	for node: Variant in list:
		if node is Light3D and is_instance_valid(node):
			_lights.append(node as Light3D)


func _on_window_resized() -> void:
	_apply_output()
	_apply_render_scale()
	Engine.max_fps = _fps_cap()   # a new screen may have another refresh rate


# --- monitors ------------------------------------------------------------------------------------

var _moving_screen := false
var _screen_tried := -1        # one move per choice: if the OS refuses, don't retry every apply


func _wants_other_screen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var m := Settings.monitor
	if m != _screen_tried:
		_screen_tried = -1
	return m >= 0 and m != _screen_tried and m < DisplayServer.get_screen_count() and DisplayServer.window_get_current_screen() != m


## macOS will not move a fullscreen window between displays: leave fullscreen, move (centred),
## then go back, a couple of frames apart so each change lands before the next.
func _move_to_screen(m: int) -> void:
	_moving_screen = true
	_screen_tried = m
	var w := get_window()
	if w.mode != Window.MODE_WINDOWED:
		w.mode = Window.MODE_WINDOWED
		for _i in 3:
			await get_tree().process_frame
	w.current_screen = m
	var area := DisplayServer.screen_get_usable_rect(m)
	w.position = area.position + (area.size - w.size) / 2
	for _i in 2:
		await get_tree().process_frame
	_moving_screen = false
	_apply_settings()


# --- output resolution ----------------------------------------------------------------------------

## On a 4K / Retina screen render the whole frame (3D, post, grade, UI) at OUTPUT_BASE (expanded to
## the screen's aspect) and let one stretch blit fill the window, unless the player wants native.
func _apply_output() -> void:
	var w := get_window()
	if Settings.output_force != Vector2i.ZERO:
		# the perf tools' 4K output on a smaller screen (zz/perf_out.gd): the whole frame rendered at that size, shown fitted
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		if w.content_scale_size != Settings.output_force:
			w.content_scale_size = Settings.output_force
		return
	var big := w.size.y > int(Settings.OUTPUT_BASE.y * 1.15)
	var mode := Window.CONTENT_SCALE_MODE_VIEWPORT if big and not Settings.native_output else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if w.content_scale_mode != mode:
		w.content_scale_mode = mode
	# the UI is laid out on a 1920x1080 canvas scaled to the window: at 1280x720 that shrank every
	# font to 2/3 (15 px text drew 10 px tall). Windows under 864 rows get a 1600x900 canvas instead
	# (text 20 % larger; every panel is under 810 canvas rows, so all still fit)
	var base := Settings.OUTPUT_BASE
	if mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and w.size.y < 864:
		base = Vector2i(1600, 900)
	if w.content_scale_size != base:
		w.content_scale_size = base


## Rows the final image is rendered at: the window's, or the reduced output's.
func output_height() -> int:
	var w := get_window()
	if w.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		return roundi(get_viewport().get_visible_rect().size.y)
	return w.size.y


## The grade's unsharp mask as its material authors it (world/post/grade_material.tres), read once. (30 Nov: this was a const 1.85
## that overwrote the material's 1.15 on every settings apply, so the material's value never reached the screen and the speckle of
## the dithered shadows and fades was sharpened half again: the visuals audit, VIS-5.)
var _sharpen_base := -1.0


## Anti-aliasing on the root viewport (Settings.aa_mode): one method at a time. TAA below 1:1 is FSR 2 (_apply_render_scale):
## the temporal resolve and the upscale in one pass.
func _apply_aa() -> void:
	var vp := get_viewport()
	var m := Settings.aa_mode
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if m == 1 else (Viewport.SCREEN_SPACE_AA_SMAA if m == 2 else Viewport.SCREEN_SPACE_AA_DISABLED)
	vp.use_taa = m == 3 and vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_FSR2     # (FSR 2 is its own temporal AA)
	vp.msaa_3d = Viewport.MSAA_2X if m == 4 else (Viewport.MSAA_4X if m == 5 else Viewport.MSAA_DISABLED)
	# a temporal resolve is on (TAA, or FSR 2 below 1:1: both only for aa_mode 3): the flora dithers may vary per frame (LL-52)
	RenderingServer.global_shader_parameter_set(&"taa_on", 1.0 if m == 3 else 0.0)
	# the grade's unsharp mask eases off when an AA method already crisps the edges (no soft-and-sharp stack)
	if _grade_mat != null:
		if _sharpen_base < 0.0:
			_sharpen_base = float(_grade_mat.get_shader_parameter("sharpen"))
		_grade_mat.set_shader_parameter("sharpen", _sharpen_base * (0.5 if m != 0 else 1.0))


func _apply_render_scale() -> void:
	var vp := get_viewport()
	var cap_scale := minf(1.0, float(Settings.render_height_cap()) / float(maxi(output_height(), 1)))
	var want := Settings.render_scale
	if want <= 0.0:
		want = 1.0
	else:
		cap_scale = 1.0          # a chosen scale is the scale: "100%" is native rows (Luke, 25 Nov: 1440p true); the row cap is Auto's
	# (r29, agent E) below 1:1 (the 960-row cap at 1080) the upscale is FSR 1 with its least RCAS
	# sharpening: bilinear at 8/9 left a 9-px grid of soft and sharp rows and columns over the whole
	# frame (gradient energy 1.5-1.9x apart, zz/perf_lines --scaling=), which crawled as lines under
	# the grade's sharpen whenever the camera moved. Above 1:1 (supersampling) bilinear is right.
	var s := want * cap_scale
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scale-k="):
			s *= float(a.trim_prefix("--scale-k="))         # A/B in perf runs (measurement only)
	# 30 Nov (the visuals audit, VIS-5): with TAA chosen, below 1:1 the upscale is FSR 2: the temporal resolve and the upscale in one
	# pass, at the same internal rows (the 960-row cap is unchanged: it only changes how those rows reach the screen). The night's
	# dither (the soft moon penumbra, FADE_SELF hand-overs, the leaf fades, cloud edges) is resolved over frames instead of sharpened
	# into speckle. At 1:1 TAA stays TAA (FSR 2 there would be TAA at a higher cost).
	var fsr2 := Settings.aa_mode == 3 and s < 0.999
	# 10 Dec (4K at 144, stream D): on a 4K output (more than 1.15x the 1080 reference's rows) the same 960 rows go up through MetalFX
	# spatial on Metal: FSR 1 stretched 2.25x left 40 % of native 4K's fine-detail energy (blurrier than the 1080 reference), MetalFX
	# spatial ~90 %, for the same internal pixels and an upscale pass of the same cost. At 1080 the reference path is unchanged.
	var up := Viewport.SCALING_3D_MODE_FSR
	if output_height() > int(Settings.OUTPUT_BASE.y * 1.15) and RenderingServer.get_current_rendering_driver_name() == "metal":
		up = Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr2 else (up if s < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR)
	vp.fsr_sharpness = 2.0
	vp.scaling_3d_scale = s
	vp.use_taa = Settings.aa_mode == 3 and not fsr2
