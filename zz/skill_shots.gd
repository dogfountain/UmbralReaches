extends Node
## Combat VFX contact sheet: the wanderer casts every skill at a target in an open spot and six
## frames of each are captured from the player camera (a row per skill).
##   godot --path . res://zz/skill_shots.tscn -- [--tag=before] [--more] [--only=bolt,lance] [--big] [--no-opening]
##   -> shots/skills_<tag>_sheet.png     (--only: just those rows; --big: every frame also saved at full size)
## Pass --no-opening: the new game's opening shot (core/story/opening_shot.gd) otherwise holds the lens for 46 s.
## --more (r28) adds rows for the learned spells (Tether, Well, Shade at rank III), a ranked Nova
## (echo + undertow) and a Rift Bolt with each staff core; those rows set the progression state
## in memory first. Never writes the save or settings (Travel._busy).
const ROWS := [
	# [label, slot, hold seconds (0 = tap), capture times after the press]
	["bolt", 0, 0.95, [0.05, 0.12, 0.22, 0.4, 0.7, 1.05]],
	["lance", 1, 1.25, [0.3, 0.9, 1.3, 1.36, 1.45, 1.7]],
	["nova", 2, 0.0, [0.03, 0.1, 0.2, 0.32, 0.5, 0.8]],
	["ward", 3, 0.0, [0.05, 0.15, 0.3, 0.6, 1.0, 1.6]],
	["step", 4, 0.0, [0.02, 0.08, 0.15, 0.25, 0.4, 0.6]],
]
## --more: [label, slot, hold, times, progression state to set first]
const MORE := [
	["nova_r3", 2, 0.0, [0.03, 0.12, 0.3, 0.55, 0.7, 0.95], {"ranks": {"nova": 3}}],
	["tether", 1, 0.0, [0.04, 0.1, 0.2, 0.35, 0.55, 0.9], {"ranks": {"tether": 3}, "loadout": ["tether", "well", "familiar", "step"]}],
	["well", 2, 0.0, [0.15, 0.5, 1.2, 2.2, 3.3, 3.6], {"ranks": {"well": 3}, "loadout": ["tether", "well", "familiar", "step"]}],
	["familiar", 3, 0.0, [0.25, 0.7, 1.3, 1.9, 2.5, 3.1], {"ranks": {"familiar": 2}, "loadout": ["tether", "well", "familiar", "step"]}],
	["storm", 1, 0.0, [0.03, 0.08, 0.14, 0.22, 0.35, 0.6], {"ranks": {"storm": 3}, "loadout": ["storm", "knives", "familiar", "step"]}],
	["knives", 2, 0.0, [0.04, 0.1, 0.18, 0.28, 0.42, 0.7], {"ranks": {"knives": 3}, "loadout": ["storm", "knives", "familiar", "step"]}],
	["peal", 1, 0.0, [0.03, 0.08, 0.14, 0.22, 0.35, 0.6], {"ranks": {"peal": 1}, "loadout": ["peal", "knives", "familiar", "step"]}],
	["prism", 0, 0.95, [0.05, 0.12, 0.22, 0.4, 0.7, 1.05], {"core": "core_prism", "loadout": ["lance", "nova", "ward", "step"]}],
	["lodestar", 0, 0.95, [0.05, 0.12, 0.22, 0.4, 0.7, 1.05], {"core": "core_lodestar"}],
	["cinder", 0, 0.95, [0.05, 0.12, 0.22, 0.4, 0.7, 1.05], {"core": "core_cinder"}],
	["rime", 0, 0.95, [0.05, 0.12, 0.22, 0.4, 0.7, 1.05], {"core": "core_rime"}],
]
var rows: Array = ROWS.duplicate()
const SPOT := Vector3(8.0, NAN, 48.0)
const YAW := 1.55            ## toward the open green west of the spot (0.94 put a gazebo in the line of fire)
var p: Player
var book: Node
var t := 0.0
var phase := "load"
var row := 0
var shot := 0
var row_t := 0.0
var tag := "now"
var frames: Array = []          # [row][col] Image
var target: Node3D
var _home := Vector3.ZERO           ## every row casts from here (a Rift Step row used to leave the rest past the target)
var _yaw := YAW                     ## the line of fire: the clearest lane found round SPOT (_open_lane)
var _big := false
var main: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	Settings.fullscreen = false
	Settings.monitor = -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		if a == "--more":
			rows.append_array(MORE)
		if a == "--big":
			_big = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			var want := a.trim_prefix("--only=").split(",")
			rows = (ROWS + MORE).filter(func(r: Array) -> bool: return want.has(String(r[0])))
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	Phys.drive(_frame_step, delta)        # (the step rays the world: with physics on its own thread, in the physics window)


func _frame_step(d: float) -> void:
	t += d
	if phase == "load" and t > 180.0:
		# no player or no Realm after three minutes (a script that failed to load): stop, never hang a movie run
		print("SKILL_SHOTS FAIL: the night did not load in 180 s (player %s)" % ("found" if p else "missing"))
		get_tree().quit(1)
		return
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	match phase:
		"load":
			if not main.has_meta("realm_done"):
				return
			phase = "settle"
			t = 0.0
		"settle":
			if t < 5.0:
				return
			for n in get_tree().get_nodes_in_group(Groups.ENEMY):
				(n as Node).queue_free()
			var at := _open_lane()
			p.teleport(at)
			_home = at
			p.set_view(_yaw, -0.12)
			for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
				if String(c.name) != "Grade":
					(c as CanvasLayer).visible = false
			book = p.get_node_or_null("SkillBook")
			if book == null:
				for c in p.get_children():
					if c is SkillBook:
						book = c
			book.set("using_pad", true)            # the book takes input only with the mouse captured or a pad
			target = Husk.new()
			main.add_child(target)
			var tp := at + Vector3(-sin(_yaw), 0.0, -cos(_yaw)) * 10.0
			tp.y = RealmLayout.ground(p.get_world_3d().direct_space_state, tp.x, tp.z) + 0.1
			target.global_position = tp
			target.set("max_hp", 99999)
			target.set("hp", 99999.0)
			target.set_physics_process(false)
			target.set_process(false)
			phase = "wait"
			t = 0.0
		"wait":
			if t > 1.5:
				_start_row()
		"row":
			row_t += d
			var r: Array = rows[row]
			var hold: float = r[2]
			if hold > 0.0 and row_t >= hold and Input.is_action_pressed(_action(r[1])):
				Input.action_release(_action(r[1]))
			var times: Array = r[3]
			if shot < times.size() and row_t >= float(times[shot]):
				frames[row].append(get_viewport().get_texture().get_image())
				shot += 1
			if shot >= times.size():
				phase = "gap"
				t = 0.0
		"gap":
			if t > 1.6:
				row += 1
				if row >= rows.size():
					_sheet()
					get_tree().quit()
					return
				_start_row()


## The spot and yaw round SPOT with the longest clear lane ahead (three parallel rays at chest height) and room behind for the
## lens: since the Realm was spread the fixed spot looks into a gazebo and a fence. Sets _yaw, returns the standing point.
func _open_lane() -> Vector3:
	var space := p.get_world_3d().direct_space_state
	var best := SPOT
	var best_d := -1.0
	for gx in range(-2, 3):
		for gz in range(-2, 3):
			var at := SPOT + Vector3(float(gx) * 12.0, 0.0, float(gz) * 12.0)
			at.y = RealmLayout.ground(space, at.x, at.z) + 0.3
			for i in 16:
				var yaw := YAW + TAU * float(i) / 16.0
				var f := Vector3(-sin(yaw), 0.0, -cos(yaw))
				var d := 22.0
				for off: float in [-2.5, 0.0, 2.5]:
					var from := at + Vector3.UP * 1.1 + f.cross(Vector3.UP) * off
					for to: Vector3 in [from + f * 22.0, from - f * 6.0]:
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS))
						if not hit.is_empty():
							d = minf(d, from.distance_to(hit.position) * (1.0 if to.distance_to(from) > 10.0 else 3.6))
				if d > best_d + 0.5:
					best_d = d
					best = at
					_yaw = yaw
	print("SKILL_SHOTS lane: ", best, " yaw ", _yaw, " clear ", best_d)
	return best


func _action(slot: int) -> StringName:
	return (book.get("slots") as Array)[slot].action


func _start_row() -> void:
	var r: Array = rows[row]
	if r.size() > 4:
		_prep(r[4])
	frames.append([])
	shot = 0
	row_t = 0.0
	phase = "row"
	if _home != Vector3.ZERO:
		p.teleport(_home)
	p.set_view(_yaw, -0.12)
	if float(r[2]) > 0.0:
		Input.action_press(_action(r[1]))
	else:
		book.call("try_cast", int(r[1]), 0.0, false)
	print("SKILL_SHOT ", r[0])


## --more rows: put the spells, ranks and core in place (memory only; Travel._busy holds the save).
func _prep(want: Dictionary) -> void:
	var k := get_tree().get_first_node_in_group("progression")
	if k == null:
		return
	var st := Travel.system_state("progression")
	st["known"] = ["tether", "well", "familiar", "storm", "knives", "peal"]
	for id: String in (want.get("ranks", {}) as Dictionary):
		(st.ranks as Dictionary)[id] = int(want.ranks[id])
	if want.has("loadout"):
		st["loadout"] = want.loadout
	if want.has("core"):
		Travel.items[String(want.core)] = 1
		st["core"] = want.core
	k.call("refresh")
	for n in get_tree().get_nodes_in_group(&"bound_shade"):
		(n as Node).queue_free()
	for i in (book.get("slots") as Array).size():
		book.call("refund", i, 99.0)
	if target and target.get("marks") != null:
		target.set("marks", 2)


func _sheet() -> void:
	var tw := 320
	var th := 200
	var sheet := Image.create(tw * 6, th * rows.size(), false, Image.FORMAT_RGB8)
	for ri in frames.size():
		for ci in (frames[ri] as Array).size():
			var full: Image = (frames[ri][ci] as Image)
			full.convert(Image.FORMAT_RGB8)
			if ci == 2 or ci == 3 or _big:
				full.save_png(ProjectSettings.globalize_path("res://shots/skills_%s_%s_%d.png" % [tag, rows[ri][0], ci]))
			var img := full.duplicate() as Image
			img.resize(tw, th, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, tw, th), Vector2i(ci * tw, ri * th))
	var path := ProjectSettings.globalize_path("res://shots/skills_%s_sheet.png" % tag)
	sheet.save_png(path)
	print("SKILL_SHOTS saved ", path)
