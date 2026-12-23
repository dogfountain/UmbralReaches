class_name PhotoMode
extends Node
## Photo mode (F12; a pad: View + A, or the pause menu): the night holds still and the lens is yours. A free camera starts
## where the wanderer's was and flies within 45 m of her. Keys: the move keys, the mouse to look (Settings' Mouse Sensitivity and
## Invert Look), Jump and Slide (Space, Ctrl) to rise and sink, Sprint (Shift) for fast, the wheel for the field of view, T for
## the black bars, Enter or a click keeps the view. A pad: the left stick moves, the right stick looks (Stick Sensitivity,
## Invert Look), RB / LB rise and sink, RT / LT zoom in and out, L3 toggles fast, Y the bars, A keeps the view, B leaves.
## The view is written as a PNG in <saves>/photos/ (the HUD and the controls are hidden for the frame; a flash and a sound
## answer). Photo's own key, Esc / Menu, or B gives the night back exactly as it was. The lens never goes through the ground
## or a wall. Refused during the opening shot, a camp, a boss's fight, hollowing and the loading screen. Every picture kept is
## counted in the Count's save (Travel.story["tally"].photos) and the first is written in the Chronicle.
## Added by the story director; process_mode ALWAYS (it runs while the tree is paused). Class PhotoMode.
## (30 Nov, UI-22 / CAM-29: the look was a fixed 0.0022 that ignored Mouse Sensitivity and Invert Look, a pad could neither
## look, shoot, sink nor see its buttons, the controls line named P (the Count) as the way out, and the mouse was left
## captured on the way out when it had been free.)

const Access := preload("res://ui/access.gd")
const SaveDir := preload("res://core/util/save_dir.gd")
const UiSound := preload("res://ui/ui_sound.gd")
const Tally := preload("res://core/story/tally.gd")
const Kit := preload("res://core/story/encounter_kit.gd")
const Chronicle := preload("res://core/story/chronicle.gd")
const Days := preload("res://core/story/days.gd")
const MenuGate := preload("res://ui/menu_gate.gd")
const Foot := preload("res://ui/foot_hint.gd")
const UIType := preload("res://ui/type.gd")
const Med := preload("res://ui/medieval_style.gd")

const RADIUS := 45.0
const SPEED := 7.0
const PAD_LOOK := 0.7          ## the pad's look runs at this share of Stick Sensitivity: a lens wants a steadier hand than a fight
const PAD_ZOOM := 30.0         ## degrees of field of view per second at a full trigger

var _on := false
var _cam: Camera3D
var _pcam: Camera3D
var _player: Node3D
var _hud: CanvasLayer
var _layer: CanvasLayer
var _hint: Label
var _flash: ColorRect
var _top: ColorRect
var _bot: ColorRect
var _bars := false
var _yaw := 0.0
var _pitch := 0.0
var _fov := 75.0
var _busy := false
var _fast := false             ## a pad's L3 latch (a stick click is not held)
var _was_mode := Input.MOUSE_MODE_VISIBLE
@onready var _late := PhysLate.new(self)   ## the lens's wall ray, each rendered frame: from the latest physics tick (its own thread)


func _ready() -> void:
	name = "PhotoMode"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"photo_mode")
	set_process(false)
	Settings.input_device_changed.connect(_on_device)


func _on_device(_pad: bool) -> void:
	_fill_hint()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("photo") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _on:
			_leave()
		else:
			_enter()
		return
	if not _on or _busy:
		return
	if event.is_action_pressed("toggle_settings"):
		_leave()                                           # Esc, F2 or the pad's Menu: the night back, not the pause menu over it
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).device != InputSetup.LAYER_DEVICE:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_A:
				_shoot()
			JOY_BUTTON_B:
				_leave()
			JOY_BUTTON_Y:
				_bars = not _bars
				_bar_rects()
			JOY_BUTTON_LEFT_STICK:
				_fast = not _fast
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := Settings.mouse_sensitivity
		_yaw -= mm.screen_relative.x * Player.LOOK_RAW * sens
		_pitch = clampf(_pitch - mm.screen_relative.y * Player.LOOK_RAW * sens * (-1.0 if Settings.invert_y else 1.0), -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_fov = clampf(_fov - 3.0, 25.0, 100.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_fov = clampf(_fov + 3.0, 25.0, 100.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_shoot()
	elif event is InputEventKey and event.pressed and not event.is_echo():
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_ENTER or k == KEY_KP_ENTER:
			_shoot()
		elif k == KEY_T:
			_bars = not _bars
			_bar_rects()


func _enter() -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	_player = tree.get_first_node_in_group(Groups.PLAYER) as Node3D
	if scene == null or _player == null or not scene.has_meta("realm_done") or tree.paused or MenuGate.blocked(self):
		return
	if scene.get_node_or_null("LoadingScreen") != null or scene.get_node_or_null("OpeningCam") != null or scene.get_node_or_null("CampCam") != null:
		return
	if Player.boss_fight_active(tree):
		Events.toast.emit("There is no stillness in a warden's fight.")
		return
	_pcam = _player.get_node_or_null("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	if _pcam == null:
		return
	_cam = Camera3D.new()
	_cam.name = "PhotoCam"
	_cam.attributes = _pcam.attributes
	_cam.environment = _pcam.environment
	_cam.far = _pcam.far
	_fov = Settings.fov
	_cam.fov = _fov
	scene.add_child(_cam)
	_cam.global_transform = _pcam.global_transform
	_yaw = _cam.global_rotation.y
	_pitch = _cam.global_rotation.x
	_cam.current = true
	_hud = tree.get_first_node_in_group(&"hud") as CanvasLayer
	if _hud != null:
		_hud.visible = false
	for f: Node in tree.get_nodes_in_group(Kit.FRAMES):       # a vigil's or an escort's bar: it shows itself again when the night runs on
		(f as CanvasLayer).visible = false
	_was_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_fast = false
	tree.paused = true
	_build_layer()
	_on = true
	set_process(true)
	UiSound.play(self, "tab")


func _build_layer() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_top = ColorRect.new()
	_bot = ColorRect.new()
	for r: ColorRect in [_top, _bot]:
		r.color = Color(0, 0, 0, 1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_preset(Control.PRESET_TOP_WIDE if r == _top else Control.PRESET_BOTTOM_WIDE)
		_layer.add_child(r)
	_bars = false
	_bar_rects()
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", UIType.body())
	_hint.add_theme_color_override("font_color", Color(Med.BONE, 0.85))
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_bottom = -18.0
	_layer.add_child(_hint)
	_fill_hint()
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_flash)


## The controls line, for the device in hand and the keys as bound (refilled when the player picks up the other device).
func _fill_hint() -> void:
	if _hint == null or not is_instance_valid(_hint):
		return
	var mv := " ".join(["move_forward", "move_left", "move_back", "move_right"].map(func(a: String) -> String:
		return InputSetup.live_label(a, false, "?")))
	var keys := "[%s] move   [Mouse] look   [%s] [%s] rise and sink   [%s] fast   [Wheel] zoom   [T] bars   [Enter] or click: keep the view   [%s] or [Esc] leave" % [
		mv, InputSetup.live_label("jump", false, "Space"), InputSetup.live_label("slide", false, "Ctrl"),
		InputSetup.live_label("sprint", false, "Shift"), InputSetup.live_label("photo", false, "F12")]
	_hint.text = Foot.pick(keys, "Left stick move   Right stick look   [RB] [LB] rise and sink   [RT] [LT] zoom   [L3] fast   [Y] bars   [A] keep the view   [B] leave")
	Foot.style(_hint)


func _bar_rects() -> void:
	var h := get_viewport().get_visible_rect().size.y * 0.12 if _bars else 0.0
	_top.offset_bottom = h
	_bot.offset_top = -h


func _process(delta: float) -> void:
	if not _on or not is_instance_valid(_cam) or not is_instance_valid(_player):
		_leave()
		return
	var rise := 0.0
	if Settings.using_pad:
		var dev := maxi(Settings.pad_device, 0)
		# the right stick looks, with the fight's response curve (fine near the centre, full at the rim)
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		var mag := look.length()
		if mag > 0.15:
			look = look / mag * pow(clampf((mag - 0.15) / 0.85, 0.0, 1.0), 1.25)
			var rate := Settings.stick_sensitivity * PAD_LOOK * delta
			_yaw -= look.x * rate
			_pitch = clampf(_pitch - look.y * rate * 0.8 * (-1.0 if Settings.invert_y else 1.0), -1.45, 1.45)
		_fov = clampf(_fov + (Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)) * PAD_ZOOM * delta, 25.0, 100.0)
		rise = float(Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER)) - float(Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER))
	else:
		rise = float(Input.is_action_pressed("jump")) - float(Input.is_action_pressed("slide"))
	_cam.fov = lerpf(_cam.fov, _fov, 1.0 - exp(-10.0 * delta))
	_cam.global_rotation = Vector3(_pitch, _yaw, 0.0)
	var b := _cam.global_basis
	var v := Vector3.ZERO
	v += -b.z * (Input.get_action_strength("move_forward") - Input.get_action_strength("move_back"))
	v += b.x * (Input.get_action_strength("move_right") - Input.get_action_strength("move_left"))
	v += Vector3.UP * rise
	if v.length() < 0.01:
		return
	var fast := Input.is_action_pressed("sprint") or (_fast and Settings.using_pad)
	var step := v.normalized() * SPEED * delta * (3.0 if fast else 1.0)
	var from := _cam.global_position
	var to := from + step
	var home := _player.global_position + Vector3.UP * 1.5
	if to.distance_to(home) > RADIUS:
		to = home + (to - home).normalized() * RADIUS
	var q := PhysicsRayQueryParameters3D.create(from, to + step.normalized() * 0.5, Layers.WORLD)
	var hit := _late.ray(1, q)
	if not hit.is_empty():
		return                                              # a wall or the ground: the lens stops
	_cam.global_position = to


## Keep the view: hide what is not the picture for one drawn frame, read it back, write it.
func _shoot() -> void:
	if _busy:
		return
	_busy = true
	_layer.visible = false
	await RenderRead.drawn()
	if not _on or not is_instance_valid(_cam) or _layer == null:
		_busy = false                                      # left while the frame was drawn (the wanderer went): nothing to keep
		return
	var img := get_viewport().get_texture().get_image()
	_layer.visible = true
	var region := String(RealmLayout.region_at(_cam.global_position.x, _cam.global_position.z).get("id", "realm"))
	var d := Tally.data()
	var n := int(d.get("photos", 0)) + 1
	var dir := ProjectSettings.globalize_path(SaveDir.dir() + "photos/")
	DirAccess.make_dir_recursive_absolute(dir)
	var file := "umbral_%s_night%d_%03d.png" % [region, Days.current() + 1, n]
	var err: Error = FAILED
	if img != null:
		err = img.save_png(dir + file)
	if err == OK:
		d["photos"] = n                                    # (30 Nov: a picture that was not written was counted)
	_flash.color.a = 0.55 * Access.flash()
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_flash, "color:a", 0.0, 0.45)
	UiSound.play(self, "shutter")
	# the HUD (and its toasts) is hidden while the lens is out: the answer is shown on the controls line for 2.5 s, and toasted
	# for the night after (30 Nov: the toast alone was never seen until photo mode closed)
	var said := ("Kept: photos/%s" % file) if err == OK else "The picture could not be written."
	_hint.text = said
	get_tree().create_timer(2.5, true).timeout.connect(_fill_hint)
	Events.toast.emit(said)
	if err == OK:
		Chronicle.write("photo:first", "photo", "You set the lantern down and kept a view of the night.")
	Travel.save_soon()
	_busy = false


func _leave() -> void:
	if not _on:
		return
	_on = false
	set_process(false)
	if is_instance_valid(_pcam):
		_pcam.current = true
	if is_instance_valid(_cam):
		_cam.queue_free()
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	if _layer != null:
		_layer.queue_free()
		_layer = null
	get_tree().paused = false
	Input.mouse_mode = _was_mode                         # (30 Nov: a mouse that was free stayed captured)
	UiSound.play(self, "back")
