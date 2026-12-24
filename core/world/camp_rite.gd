class_name CampRite
extends Node
## Making camp: the rite at a lit fire. The wanderer turns to it, hands out to the warmth (the rig's own fire act,
## wanderer_idles.gd: he has no sitting clip, so no line says he sits), and the world goes quiet for about eleven seconds: the
## lens circles the two of them from low down under black bars, the HUD steps back, and three lines are said (what the fire
## does, what the Count stands at, and what the night's road asks next). At the end the wanderer is whole (Gloom gone, Wounds mended),
## the fire remembers her (checkpoint), the Count is read, the game is saved, and if enough of the night has gone (days.gd) the
## night turns: the dailies are open again.
##   A foe waking near breaks the camp off (no rest granted); he stands deaf to input meanwhile, and as in any scene nothing
##   wounds him and no Gloom gathers (Player.input_locked). The interact key after the first second finishes it at once with
##   the rest granted. Never in a boss's fight, on a horse, with a foe awake close, or on the Ember Road.
## Like the opening shot it uses its own Camera3D (no mesh, material or light is made: nothing to compile). Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const FireRoad := preload("res://core/world/fire_road.gd")
const Days := preload("res://core/story/days.gd")
const Tally := preload("res://core/story/tally.gd")
const TallyPanel := preload("res://ui/tally_panel.gd")
const StoryScript := preload("res://core/story/story.gd")

const LEN := 11.0
const SKIP_AFTER := 1.0
const BARS := 0.1
const OPENERS := [
	"You give the fire your hands. The dark keeps to its own side.",
	"The fire takes the cold out of your fingers, then the rest.",
	"Someone laid these stones so a stranger could do this.",
	"The coals tick. For a while the sky is not your business.",
]
const LINE := 3.2                              ## s each line stays: the three fit the rite (short ones: a longer line runs on over the road)

signal ended(rested: bool)

var _fire: Brazier
var _player: Player
var _cam: Camera3D
var _pcam: Camera3D
var _hud: CanvasLayer
var _layer: CanvasLayer
var _top: ColorRect
var _bot: ColorRect
var _glow: ColorRect
var _t := 0.0
var _poll := 0.13
var _beat := 0
var _on := false
var _was_night := 0
var _new_night := false


static func running(tree: SceneTree) -> bool:
	var scene := tree.current_scene
	var r := scene.get_node_or_null("CampRite") as CampRite if scene else null
	return r != null and r._on


static func begin(b: Brazier, p: Player) -> void:
	if b == null or p == null:
		return
	var tree := b.get_tree()
	var host := tree.current_scene
	var r := host.get_node_or_null("CampRite") as CampRite
	if r == null:
		r = CampRite.new()
		r.name = "CampRite"
		host.add_child(r)
	r.start(b, p)


## The road's reasons, in the camp's words, by FireRoad.blocked_code (30 Nov: matched by sentence prefix, so a parcel
## or a race read "The fires will not carry it").
const CAMP_BLOCKED := {"flight": "You cannot make camp now.", "nobody": "You cannot make camp now.",
	"hunted": "Something hunts you. You cannot make camp with it near.", "boss": "You cannot make camp in a warden's fight.",
	"parcel": "The parcel will not wait while you sleep. Deliver it first.", "race": "You are in a race. Finish it first."}


func start(b: Brazier, p: Player) -> void:
	if _on:
		return
	var why := ""
	if p.riding != null:
		why = "Get down from the horse to sit by the fire."
	else:
		why = String(CAMP_BLOCKED.get(FireRoad.blocked_code(get_tree()), ""))
	if why != "":
		Events.toast.emit(why)
		return
	_pcam = p.get_node_or_null("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	if _pcam == null:
		Events.toast.emit("You cannot make camp here.")        # (30 Nov: the press did nothing at all)
		return
	_fire = b
	_player = p
	_on = true
	_t = 0.0
	_clip = INF
	_beat = 0
	_was_night = Days.current()
	_new_night = false
	# he stands to the fire, alive (his process switched off, he stood like a statue with the press's own cast on its first frame)
	p.input_locked = true
	var seen := _pcam.global_position - b.global_position
	var to := b.global_position - p.global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		p.set_view(atan2(-to.x, -to.z), -0.18)
		p._visual.rotation.y = p._yaw                # (under the black of the cut)
	p._visual.idle_ctx["camp"] = 1.0
	# the lens starts to one side of him, on the side the eye was: straight behind, he stood between it and the flame
	_a0 = atan2(-to.x, -to.z)
	_way = 1.0 if angle_difference(_a0, atan2(seen.x, seen.z)) >= 0.0 else -1.0
	_cam = Camera3D.new()
	_cam.name = "CampCam"
	_cam.fov = CAMP_FOV                          # (30 Nov, CAM-17: was Settings.fov * 0.92, so the slider reframed the rite)
	_cam.far = _pcam.far
	_cam.attributes = _pcam.attributes
	_cam.environment = _pcam.environment
	get_tree().current_scene.add_child(_cam)
	_cam.global_transform = _pcam.global_transform
	_cam.current = true
	_dip(self, 0.45)                             # (30 Nov, CAM-21: the lens jumped to the fire's circle on the first frame)
	_hud = get_tree().get_first_node_in_group(&"hud") as CanvasLayer
	if _hud != null:
		_hud.visible = false
	_bars()
	set_process(true)
	set_process_unhandled_input(true)


## A cut through black: black at once (the cut sits under it), then the picture fades back up over `secs`. The layer
## frees itself when the fade is done, so the camp's end can dip after the camp's own layers are gone.
const CAMP_FOV := 50.0                         ## the rite's lens, vertical degrees, whatever the gameplay slider says
const DIP_LAYER := 67


static func _dip(host: Node, secs: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	var l := CanvasLayer.new()
	l.layer = DIP_LAYER
	l.process_mode = Node.PROCESS_MODE_ALWAYS
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_child(r)
	host.get_tree().current_scene.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(r, "color:a", 0.0, secs)
	tw.tween_callback(l.queue_free)


func _bars() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 66
	add_child(_layer)
	_glow = ColorRect.new()
	_glow.color = Color(0.1, 0.035, 0.0, 0.0)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_glow)
	_top = ColorRect.new()
	_bot = ColorRect.new()
	for r: ColorRect in [_top, _bot]:
		r.color = Color(0, 0, 0, 1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_preset(Control.PRESET_TOP_WIDE if r == _top else Control.PRESET_BOTTOM_WIDE)
		_layer.add_child(r)
	_size(0.0)


func _size(k: float) -> void:
	var h := get_viewport().get_visible_rect().size.y * BARS * k
	_top.offset_bottom = h
	_bot.offset_top = -h


func _process(delta: float) -> void:
	if not _on:
		return
	if not is_instance_valid(_fire) or not is_instance_valid(_player) or not _fire.lit:
		_end(false, "The fire has gone out.")
		return
	_t += delta
	var k := smoothstep(0.0, 1.2, _t) * (1.0 - smoothstep(LEN - 1.2, LEN, _t))
	_size(k)
	_glow.color.a = 0.28 * k
	_player._visual._ia_next = 0.0               # (his hands go back to the fire as soon as one warming is done)
	_poll -= delta
	if _poll <= 0.0:
		_poll = TickPhase.next(_poll, 0.4)
		if FireRoad.blocked_code(get_tree()) == "hunted":
			_end(false, "Something stirs. The camp breaks.")
			return
	_lines()
	_pose()
	if _t >= LEN:
		_end(true, "")


func _unhandled_input(event: InputEvent) -> void:
	if _on and _t > SKIP_AFTER and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_end(true, "")


## The three lines, at their moments.
func _lines() -> void:
	var story := get_tree().get_first_node_in_group(Groups.STORY) as StoryScript
	var ui := _voice()
	if ui == null:
		return
	if _beat == 0 and _t >= 1.2:
		_beat = 1
		_say(ui, OPENERS[absi(hash(str(Tally.total()) + str(_fire.name))) % OPENERS.size()])
	elif _beat == 1 and _t >= 4.5:
		_beat = 2
		var d := Tally.data()
		var nk := int(d.get("night_kills", 0))
		var total := Tally.total()
		var line := "The Count stands at %d. The Bearers will want the names." % total if total > 0 else "Nothing is counted yet. The Bearers can wait."
		if nk > 1:
			line = "%d put down since the last fire, %s the last. The Count: %d." % [nk, Tally.latest(1)[0], total]
		elif nk == 1:
			line = "One put down since the last fire: %s. The Count: %d." % [Tally.latest(1)[0], total]
		_say(ui, line)
	elif _beat == 2 and _t >= 7.8:
		_beat = 3
		_new_night = Days.due()
		var next := "Tomorrow the road is where it was."
		var objs: Array = story.objectives()
		if not objs.is_empty():
			next = "Then the road: %s." % String((objs[0] as Dictionary).get("text", "")).rstrip(".")
		_say(ui, ("The night turns. " if _new_night else "") + next)


func _say(ui: CanvasLayer, line: String) -> void:
	ui.narrate([line], LINE)


## The box that says the lines (ui/dialogue.gd), or null.
func _voice() -> CanvasLayer:
	var story := get_tree().get_first_node_in_group(Groups.STORY) as StoryScript
	return story.ui if story != null and is_instance_valid(story.ui) else null


var _a0 := 0.0                           ## his bearing from the fire
var _way := 1.0                          ## which way round the lens goes


## The lens circles the fire low, drifting a little inward and up, and looks at the flame's heart.
func _pose() -> void:
	var c := _fire.global_position
	var k := _t / LEN
	var from := _lens(c, k)
	var start := c + Vector3.UP * 1.2
	var space := Phys.try_space(self)
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, from, Layers.WORLD))
		if not hit.is_empty():
			var hp: Vector3 = hit.position
			from = hp + (start - hp).normalized() * 0.4
	elif _clip < start.distance_to(from):
		# physics on its own thread: the wall the ray met on the last physics tick, on today's line (it turns 1.25 rad in LEN s)
		from = start + (from - start).normalized() * maxf(_clip - 0.4, 0.0)
	_cam.global_position = from
	_cam.look_at(c + Vector3.UP * lerpf(1.1, 1.6, k), Vector3.UP)


## Where the lens wants to be at `k` of the rite, before anything solid is in the way.
func _lens(c: Vector3, k: float) -> Vector3:
	var ang := _a0 + _way * lerpf(0.8, 2.05, smoothstep(0.0, 1.0, k))
	var r := lerpf(4.4, 3.3, k)
	var h := lerpf(1.7, 1.15, k)
	return c + Vector3(sin(ang) * r, h, cos(ang) * r)


var _clip := INF                         ## physics on its own thread: how far the lens's line ran clear on the last tick


func _physics_process(_delta: float) -> void:
	if not _on or not Phys.threaded() or not is_instance_valid(_fire) or not is_instance_valid(_pcam):
		return
	var c := _fire.global_position
	var start := c + Vector3.UP * 1.2
	var from := _lens(c, _t / LEN)
	var hit := Phys.space(self).intersect_ray(PhysicsRayQueryParameters3D.create(start, from, Layers.WORLD))
	_clip = start.distance_to(hit.position as Vector3) if not hit.is_empty() else INF


func _end(rested: bool, why: String) -> void:
	if not _on:
		return
	_on = false
	var ui := _voice()
	if ui != null:
		ui.hush()                                 # what is still to be said is not said over the road
	if is_instance_valid(_pcam):
		_pcam.current = true
		_dip(self, 0.35 if rested else 0.2)       # back to the follow lens through black (shorter when it was broken off)
	if is_instance_valid(_cam):
		_cam.queue_free()
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	if _layer != null:
		_layer.queue_free()
		_layer = null
	if is_instance_valid(_player):
		_player.input_locked = false
		_player._visual.idle_ctx.erase("camp")
		if rested:
			_rest()
	if why != "":
		Events.toast.emit(why)
	set_process(false)
	set_process_unhandled_input(false)
	ended.emit(rested)


## The camp's gifts: whole again, remembered by the fire, the night turned if it is time, the Count read, a save.
func _rest() -> void:
	_player.add_gloom(-_player.gloom_max)
	_player.mend(_player.wounds_max)
	# (30 Nov: a camp posted up to four toasts at once, and the last said "Rested." though a camp gives no Rested (only
	# home does; the Fireside Lore vow adds it), with the keyboard's key shown on a pad. One line now.)
	var said := PackedStringArray(["Whole again."])
	if _fire.remember(_player, true):
		said.append("The fire will remember you.")
	var d := Tally.data()
	d["camps"] = int(d.get("camps", 0)) + 1
	d["night_kills"] = 0
	var vows := get_tree().get_first_node_in_group(&"vows") as Vows
	if vows != null:
		vows.on_camp()
	var turned := Days.advance()
	if turned:
		said.append("Night %d: the ledger's daily work is open again." % (Days.current() + 1))
		var np := NightPanel.panel(get_tree())
		if np != null:
			np.show_summary.call_deferred()
	said.append("Press [%s] to read the Count." % InputSetup.live_label("interact", Settings.using_pad, "E"))
	Events.toast.emit("  ".join(said))
	TallyPanel.arm_after_camp(get_tree())
	if Vows.pending() >= 0:                        # a vow that waits is sworn by the fire (30 Nov: no more two-minute nags)
		(func() -> void: Vows.offer(get_tree())).call_deferred()
	Travel.save_soon()
