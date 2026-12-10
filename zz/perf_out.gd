extends Node
## The 4K output switch of the perf tools (zz/perf_tour.gd, tools/lift_probe.gd): what the frame is rendered at, how the 3D reaches
## it, and the pacing. Memory only (Settings are never saved by those tools). Re-applied after every Settings change and window
## resize (deferred: the Zone's own _apply_settings runs first and would undo it).
##   --out=3840x2160      the root viewport renders at this size (content scale VIEWPORT, aspect kept) inside the panel-sized
##                        window: the whole 3D, post, grade and UI cost of a 4K frame; only the last blit to the 1080p drawable is
##                        not 4K (measured on a near-empty scene: 3840x2160 here 2.15 ms GPU, a real 3840x2160 window the same)
##   --out-window         instead a real WxH window (borderless, so macOS does not clamp it to the 1080p screen: a titled window
##                        came back 3840x937). Its drawable is 4K, but macOS presents it paced at the panel's 144 Hz even with
##                        vsync off (every frame 6.90 ms), so frame time cannot read under 6.94 ms there: use for looks/GPU (HUD)
##   --upscale=bilinear|fsr|fsr2|metalfx_spatial|metalfx_temporal|nearest   Viewport.scaling_3d_mode (default: the game's own,
##                        as Zone._apply_render_scale sets it; every PERF4K line names the mode, scale and output measured)
##   --rows=N             internal 3D rows (scale = N / output rows); default the game's own (its 960-row cap)
##   --scale=F            internal scale directly (wins over --rows)
##   --mip-bias=F         Viewport.texture_mipmap_bias (A/B; Godot sets its own for FSR 2 / MetalFX temporal)
##   --uncapped           vsync off, no fps cap, window always on top (the real frame time shows; Luke's pacing hides anything
##                        under 6.94 ms, and macOS holds a covered window to the display's rate)
## Prints "PERFOUT ..." with what was really applied.
const MODES := {"bilinear": Viewport.SCALING_3D_MODE_BILINEAR, "fsr": Viewport.SCALING_3D_MODE_FSR,
	"fsr2": Viewport.SCALING_3D_MODE_FSR2, "metalfx_spatial": Viewport.SCALING_3D_MODE_METALFX_SPATIAL,
	"metalfx_temporal": Viewport.SCALING_3D_MODE_METALFX_TEMPORAL, "nearest": Viewport.SCALING_3D_MODE_NEAREST}
var out := Vector2i.ZERO
var in_window := false
var mode := -1
var rows := 0
var scale := 0.0
var mip_bias := NAN
var uncapped := false
var _queued := false
var _said := ""


## The perf tools never measure the New Game opening (its letterbox and sky-bound lens: 10 Dec, a tour's views read 1,295 draws at
## r_meadow instead of ~3,000). Story._play_opening skips it in debug builds when this meta is set; --no-opening still works too.
static func skip_opening() -> void:
	Engine.set_meta(&"no_opening", true)


## True when any switch was given (the caller adds this node only then).
static func wanted() -> bool:
	for a in OS.get_cmdline_user_args():
		for k in ["--out=", "--out-window", "--upscale=", "--rows=", "--scale=", "--mip-bias=", "--uncapped"]:
			if a.begins_with(k):
				return true
	return false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			var wh := a.trim_prefix("--out=").split("x")
			out = Vector2i(int(wh[0]), int(wh[1]))
		elif a == "--out-window":
			in_window = true
		elif a.begins_with("--upscale="):
			var k := a.trim_prefix("--upscale=")
			assert(MODES.has(k), "--upscale=%s: one of %s" % [k, MODES.keys()])
			mode = int(MODES.get(k, -1))
		elif a.begins_with("--rows="):
			rows = int(a.trim_prefix("--rows="))
		elif a.begins_with("--scale="):
			scale = float(a.trim_prefix("--scale="))
		elif a.begins_with("--mip-bias="):
			mip_bias = float(a.trim_prefix("--mip-bias="))
		elif a == "--uncapped":
			uncapped = true
	if in_window and out != Vector2i.ZERO:
		Settings.native_output = true            # the whole frame at the window's pixels (else Zone reduces a 4K window to 1080)
	if uncapped:
		Settings.vsync = false
		Settings.fps_limit = 0
	if out != Vector2i.ZERO and not in_window:
		Settings.output_force = out              # Zone._apply_output renders the frame at it (setting it here fought the Zone: a resize loop)
		# (the UI draws at 1:1 on that canvas, half its 4K size: Settings.ui_scale 2 would scale the whole viewport down instead,
		# content_scale_factor divides a VIEWPORT-mode render: it rendered 1920x1080. The UI's draw cost is small either way.)
	if uncapped:
		# (9 Dec: a covered window is held to the display's 144 Hz by macOS even with vsync off and no cap: a whole uncapped tour read
		# p50 6.93 ms in every view while the same views ran 4-6 ms in front. On top, it is never covered.)
		get_window().always_on_top = true
	Settings.changed.connect(apply_later)
	get_window().size_changed.connect(apply_later)
	apply_later()


## "mode:rows" (e.g. "metalfx_temporal:1280", "bilinear:2160"; mode "game" = the game's own choice), applied now. True if it changed.
func set_config(cfg: String) -> bool:
	var k := cfg.get_slice(":", 0)
	var m := -1 if k == "game" else int(MODES.get(k, -2))
	assert(m != -2, "--sweep: unknown upscaler %s" % k)
	var r := int(cfg.get_slice(":", 1)) if cfg.contains(":") else 0
	var changed := m != mode or r != rows
	mode = m
	rows = r
	scale = 0.0
	if m < 0:
		Settings.changed.emit()                  # the Zone sets its own mode and scale again (a forced one from the last view stays otherwise)
	_apply()
	return changed


## --uncapped holds every frame: something in the night set Engine.max_fps back to 144 after the lift (9 Dec: a whole uncapped tour
## read p50 6.93 ms in every view; the sweep, which re-applied at each view, did not). Names it once.
func _process(_d: float) -> void:
	if not uncapped:
		return
	if Engine.max_fps != 0 or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		if _said_cap < 3:
			_said_cap += 1
			print("PERFOUT pacing was reset (max_fps %d vsync %d, Settings fps_limit %d vsync %s): held uncapped" % [Engine.max_fps,
				DisplayServer.window_get_vsync_mode(), Settings.fps_limit, Settings.vsync])
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


var _said_cap := 0


func apply_later() -> void:
	if not _queued:
		_queued = true
		_apply.call_deferred()


func _apply() -> void:
	_queued = false
	var w := get_window()
	var vp := get_viewport()
	if out != Vector2i.ZERO:
		if in_window:
			if not w.borderless:
				w.borderless = true
			if w.size != out:
				w.position = Vector2i.ZERO
				w.size = out
	var out_rows := float(out.y) if out != Vector2i.ZERO else (vp.get_visible_rect().size.y if w.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT else float(w.size.y))
	# No --scale / --rows / --upscale: the game's own choice stands (Zone._apply_render_scale, which under output_force sees the 4K
	# output rows). 10 Dec: this used to force FSR 1 here, so every "game" run measured FSR, not the shipped path.
	var s := scale
	if s <= 0.0 and rows > 0:
		s = minf(1.0, float(rows) / maxf(out_rows, 1.0))
	if s > 0.0:
		vp.scaling_3d_scale = s
	s = vp.scaling_3d_scale
	var m := mode
	if m >= 0:
		vp.scaling_3d_mode = m as Viewport.Scaling3DMode
	m = vp.scaling_3d_mode
	if m == Viewport.SCALING_3D_MODE_FSR2 or m == Viewport.SCALING_3D_MODE_METALFX_TEMPORAL:
		vp.use_taa = false                         # (a temporal upscaler is its own TAA)
	if not is_nan(mip_bias):
		vp.texture_mipmap_bias = mip_bias
	if uncapped:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var say := "PERFOUT output %dx%d (%s) internal %dx%d scale %.3f mode %d (%s) mip bias %.2f window %s vsync %d max_fps %d screen %d at %.1f Hz" % [
		roundi(vp.get_visible_rect().size.x), roundi(vp.get_visible_rect().size.y), "window" if in_window else "viewport",
		roundi(vp.get_visible_rect().size.x * s), roundi(vp.get_visible_rect().size.y * s), s, m,
		MODES.find_key(m) if MODES.find_key(m) != null else "?", vp.texture_mipmap_bias, w.size, DisplayServer.window_get_vsync_mode(), Engine.max_fps,
		DisplayServer.window_get_current_screen(), DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())]
	if say != _said:
		_said = say
		print(say)


## "PERF4K <label> avg .. p50 .. p99 .. 1%low .. worst .. | over 6.94/8.33/10 ms: a/b/c of n": a window against the 144 Hz budget.
## `times` in seconds. 1% low = frames / time of the slowest 1 % (as perf_tour's frame_stats).
static func budget_line(label: String, times: PackedFloat32Array) -> String:
	var n := times.size()
	if n == 0:
		return "PERF4K %s no frames" % label.strip_edges()
	var s := times.duplicate()
	s.sort()
	var o := [0, 0, 0]
	var total := 0.0
	for x in s:
		total += x
		for k in 3:
			if x > [0.00694, 0.00833, 0.010][k]:
				o[k] += 1
	var k1 := maxi(1, ceili(n * 0.01))
	var slow := 0.0
	for j in k1:
		slow += s[n - 1 - j]
	var vp := (Engine.get_main_loop() as SceneTree).root
	var up := "[%s %.3f %dx%d]" % [MODES.find_key(vp.scaling_3d_mode) if MODES.find_key(vp.scaling_3d_mode) != null else "?", vp.scaling_3d_scale,
		roundi(vp.get_visible_rect().size.x), roundi(vp.get_visible_rect().size.y)]
	return "PERF4K %s %s avg %.2f ms (%.1f fps) p50 %.2f p99 %.2f 1%%low %.1f fps worst %.2f ms | over 6.94/8.33/10 ms: %d/%d/%d of %d" % [
		label.strip_edges(), up, total / n * 1000.0, n / total, s[n >> 1] * 1000.0, s[mini(n - 1, int(n * 0.99))] * 1000.0, k1 / slow,
		s[n - 1] * 1000.0, o[0], o[1], o[2], n]
