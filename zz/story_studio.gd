extends Node3D
## Tavern NPC studio: a lit set with a table, benches, a chair, the counter and the duckboard at
## the Tavern's real heights, two paired patrons, a chair sitter, the bar regular and the keep,
## animated as in game; the game's colour grade on top (world/post/grade_material.tres).
##   godot --path . res://zz/story_studio.tscn -- [--name=x] [--times=1,2,3] [--views=table,face,keep,bar] [--nograde]
## -> shots/story_<name>_<view>_<i>.png
## ONE run covers the dwarves' and villagers' models (9 Dec; the guard queue is shared, so one window, not one per check):
##   --views=table,face,face2,keep,bar,chair,seat,seat_side,line_helm,line_cap,line_apron,line_hands,sitline,sitline_side,sitfloor,
##           walk0,walk1,walk2,walk_side,faces_m,faces_w,far,portrait_keep,portrait_helm,portrait_cap,
##           mughand_front,mughand_side,mughand_top (+ _b: the other body), raghand_front, raghand_side, sip, sip_side
## mughand_*: 0.3 m from a standing dwarf's tankard hand (dwarf, dwarf_b: the line-up's cap and hood); raghand_*: the apron's cloth
## hand; sip / sip_side: a seated dwarf held at the top of his drink (the rim at his lips), as dwarf_npc.gd "drink" poses it.
## sitline: five seated dwarves on one bench (the feet, the hems, helm, cap, apron); walk*: a dwarf walking on the captured stride
## (the views are 2 s apart: three phases); faces_m / faces_w: villagers of seeds 3..5 (the three faces of a body) adult then old;
## portrait_*: the real dialogue box (ui/dialogue.gd) over the set, its square.
const DwarfLook := preload("res://core/npc/dwarf_look.gd")
const VRig := preload("res://core/life/village/villager_rig.gd")
const Life := preload("res://core/npc/npc_life.gd")
const DialogueBox := preload("res://ui/dialogue.gd")
const DialogueDb := preload("res://core/story/dialogue_db.gd")
var t := 0.0
var cam: Camera3D
var nm := "studio"
var times: Array[float] = [2.0]
var views: Array[String] = ["table", "face", "keep", "bar", "chair"]
var ti := 0
var vi := 0
var grade := true
var patrons: Array[DwarfNpc] = []
var keep: Bartender
const VIEWS := {
	"table": [Vector3(1.9, 1.35, 1.2), Vector3(0.0, 0.85, 0.0)],
	"face": [Vector3(-0.35, 1.38, 1.45), Vector3(-0.35, 1.32, 0.85)],
	"face2": [Vector3(0.4, 1.4, -1.35), Vector3(0.4, 1.32, -0.85)],
	"keep": [Vector3(0.6, 1.5, 2.6), Vector3(0.6, 1.3, 4.25)],
	"bar": [Vector3(-1.4, 1.35, 2.2), Vector3(-0.2, 1.0, 3.2)],
	"chair": [Vector3(-1.6, 1.25, 1.2), Vector3(-1.32, 0.8, 0.0)],
	"wide": [Vector3(3.2, 2.0, -1.8), Vector3(0.0, 0.8, 1.5)],
	"line": [Vector3(0.0, 1.0, -3.6), Vector3(0.0, 0.85, -6.0)],
	"line_close": [Vector3(-0.75, 1.35, -5.15), Vector3(-0.75, 1.33, -6.0)],
	"line_close2": [Vector3(0.75, 1.35, -5.15), Vector3(0.75, 1.33, -6.0)],
	"line_back": [Vector3(0.0, 1.3, -8.2), Vector3(0.0, 0.85, -6.0)],
	"line_side": [Vector3(-2.6, 1.1, -6.0), Vector3(0.0, 0.85, -6.0)],
	"seat": [Vector3(0.25, 0.6, 2.1), Vector3(-0.35, 0.5, 0.85)],            # the bench sitter from behind and low: seat contact, hems, feet
	"seat_side": [Vector3(1.3, 0.5, 1.75), Vector3(-0.35, 0.45, 0.85)],
	"line_helm": [Vector3(-1.5, 1.3, -5.0), Vector3(-1.5, 1.2, -6.0)],
	"line_cap": [Vector3(0.0, 1.3, -5.0), Vector3(0.0, 1.2, -6.0)],
	"line_apron": [Vector3(1.5, 1.2, -4.6), Vector3(1.5, 0.95, -6.0)],
	"line_hands": [Vector3(1.5, 1.0, -5.35), Vector3(1.5, 0.76, -6.0)],
	"sitline": [Vector3(0.0, 0.95, -9.4), Vector3(0.0, 0.65, -11.0)],
	"sitline_side": [Vector3(3.2, 0.5, -11.0), Vector3(0.2, 0.4, -11.0)],
	"sitfloor": [Vector3(3.2, 0.03, -11.0), Vector3(0.2, 0.03, -11.0)],       # level with the floor: the gap under a boot is the gap above the horizon line
	"walk": [Vector3(0.0, 1.0, -11.9), Vector3(0.0, 0.8, -15.0)],
	"walk_side": [Vector3(4.2, 0.95, -15.0), Vector3(0.0, 0.8, -15.0)],
	"faces_m": [Vector3(0.0, 1.55, -15.3), Vector3(0.0, 1.5, -18.0)],
	"faces_w": [Vector3(0.0, 1.5, -19.3), Vector3(0.0, 1.45, -22.0)],
	"portrait": [Vector3(0.0, 1.4, -7.0), Vector3(0.0, 1.0, -9.0)],      # (behind the line-up at -6, not inside its middle dwarf)
	"far": [Vector3(15.5, 1.7, 0.2), Vector3(0.0, 0.9, 0.2)],             # 15 m: the table's two sitters and the chair, as the game's far read
	"board": [Vector3(1.1, 0.83, 0.5), Vector3(-0.35, 0.8, 0.5)],         # level with the board: the bench sitter's hands and tankard on it, not in it
	"board_top": [Vector3(-0.35, 1.3, -0.15), Vector3(-0.35, 0.8, 0.45)],
}
const PORTRAITS := {"keep": DialogueDb.KEEP_PORTRAIT, "helm": {"seated": true, "seed": 911, "hat": "helm"},
	"cap": {"seated": false, "seed": 6309, "hat": "cap"}}
var _sitters: Array[DwarfRig] = []
var _walker: Node3D
var _walker_rig: DwarfRig
var _gait := 0.0
var _dir := 1.0
var _dlg: CanvasLayer
var _drawn0 := 0                 ## Engine.get_frames_drawn() when the view was set
var _line: Array[DwarfRig] = []
var _sipper: DwarfRig


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # the dialogue box pauses the tree (ui/dialogue.gd open): a pausable studio never counted its timer again, the portrait views hung forever
	for a in OS.get_cmdline_user_args():
		var v := a.split("=")
		if a == "--nograde":
			grade = false
		if a == "--nolod":
			get_viewport().mesh_lod_threshold = 0.0
		if v.size() < 2:
			continue
		match v[0]:
			"--name": nm = v[1]
			"--times":
				times.clear()
				for x in v[1].split(","): times.append(float(x))
			"--views":
				views.clear()
				for x in v[1].split(","): views.append(x)
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.04, 0.08)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Interiors.FILL            # the game's own room fill (a blue studio fill turned skin lavender and lit the hoops blue)
	e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.2
	env.environment = e
	add_child(env)
	for l: Array in [[Vector3(-1.0, 2.2, -4.2), 2.2, 5.0], [Vector3(1.6, 1.4, -4.6), 1.0, 4.0], [Vector3(-1.5, 2.2, 2.0), 1.2, 6.0], [Vector3(1.5, 1.9, 3.6), 1.4, 5.0]]:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.62, 0.32)
		o.light_energy = l[1]
		o.omni_range = l[2]
		add_child(o)
		o.position = l[0]
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.45, 0.73, 1.0)
	moon.light_energy = 0.25
	moon.rotation = Vector3(-0.9, 0.7, 0.0)
	add_child(moon)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.19, 0.11)
	wood.roughness = 0.8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.4, 0.38, 0.36)
	_box(Vector3(0, -0.05, 1.5), Vector3(8, 0.1, 8), stone)
	# table centred at the origin (x along), benches 0.85 off, a chair at the -x end
	_box(Vector3(0, 0.76, 0), Vector3(1.8, 0.08, 0.9), wood)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * 0.7, 0.36, 0), Vector3(0.12, 0.72, 0.6), wood)
		_box(Vector3(0, 0.445, s * 0.85), Vector3(1.7, 0.05, 0.28), wood)
		for ex: float in [-0.7, 0.7]:
			_box(Vector3(ex, 0.21, s * 0.85), Vector3(0.1, 0.42, 0.2), wood)
	_box(Vector3(-1.32, 0.445, 0), Vector3(0.48, 0.05, 0.5), wood)
	_box(Vector3(-1.54, 0.78, 0), Vector3(0.04, 0.66, 0.46), wood)
	# counter: front face z 3.2, top 1.0..1.08 overhanging to 3.1..3.83; duckboard behind; foot step
	_box(Vector3(0, 0.5, 3.475), Vector3(4.0, 1.0, 0.55), wood)
	_box(Vector3(0, 1.04, 3.465), Vector3(4.1, 0.08, 0.73), wood)
	_box(Vector3(0, 0.15, 4.11), Vector3(4.0, 0.3, 0.56), wood)
	_box(Vector3(0, 0.11, 2.955), Vector3(4.0, 0.22, 0.39), wood)
	_box(Vector3(0, 1.32, 4.85), Vector3(4.0, 0.05, 0.35), wood)      # the shelf, behind the keep's lane (z 4.48)
	var spots := [
		[Vector3(-0.35, 0, 0.85), 0.0, "helm", 911, -0.4, false],
		[Vector3(0.4, 0, -0.85), PI, "hood", 948, -0.4, false],
		[Vector3(-1.32 + 0.06, 0, 0), -PI * 0.5, "", 985, -0.36, true],
	]
	for i in spots.size():
		var sp: Array = spots[i]
		var d := DwarfNpc.new()
		d.seed_n = sp[3]
		d.facing = sp[1]
		d.hat = sp[2]
		d.table_edge = sp[4]
		d.tuck = sp[5]
		add_child(d)
		d.global_position = sp[0]
		patrons.append(d)
	patrons[0].partner = patrons[1]
	patrons[0].leader = true
	patrons[1].partner = patrons[0]
	var b := DwarfNpc.new()
	b.seed_n = 911 + 8 * 37
	b.facing = PI
	b.seated = false
	b.hat = "hood"
	b.lean_bar = true
	b.table_top = 1.08 - 0.22
	b.table_edge = -(3.1 - 2.88)
	add_child(b)
	b.global_position = Vector3(-0.2, 0.22, 2.88)
	patrons.append(b)
	keep = Bartender.new()
	keep.lane_x = Vector2(-1.5, 1.5)
	keep.lane_z = 4.48
	keep.bar_y = 1.08
	keep.bar_z = 3.83 - 0.73 + 0.73
	keep.bar_z = 3.83
	keep.keg = Vector3(2.4, 0.48, 4.2)
	keep.regular = b
	add_child(keep)
	keep.global_position = Vector3(0.6, 0.3, 4.48)
	# a line-up of standing dwarves at z -6 facing the camera (+z), for model checks
	var hats := ["helm", "hood", "cap", "bare", "bare"]
	for i in 5:
		var r := DwarfRig.make({"seated": false, "seed": 2000 + i * 13, "hat": hats[i], "apron": i == 4, "rag": i == 4})
		add_child(r)
		r.position = Vector3(-1.5 + 0.75 * float(i), 0, -6.0)
		r.rotation.y = PI
		_line.append(r)
	_extras()
	if grade:
		var cl := CanvasLayer.new()
		var cr := ColorRect.new()
		cr.set_anchors_preset(Control.PRESET_FULL_RECT)
		cr.material = load("res://world/post/grade_material.tres")
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(cr)
		add_child(cl)
	cam = Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	cam.current = true
	_view()


## The rest of the one run's set: a seated line, a walker and two rows of villagers, far down -z from the tavern's.
func _extras() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.4, 0.38, 0.36)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.19, 0.11)
	wood.roughness = 0.8
	_box(Vector3(0, -0.05, -15.0), Vector3(10, 0.1, 22), stone)
	for at: Vector3 in [Vector3(-1.0, 2.2, -9.8), Vector3(-1.0, 2.2, -14.0), Vector3(-1.0, 2.3, -17.0), Vector3(-1.0, 2.3, -21.0)]:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.62, 0.32)
		o.light_energy = 1.8
		o.omni_range = 6.5
		add_child(o)
		o.position = at
	# a bench (top 0.47 = DwarfRig.SEAT, 0.28 deep like the tavern's) with five seated dwarves
	_box(Vector3(0, 0.445, -11.0), Vector3(4.0, 0.05, 0.28), wood)
	var hats := ["helm", "hood", "cap", "bare", "cap"]
	for i in 5:
		var r := DwarfRig.make({"seated": true, "seed": 3100 + i * 7, "hat": hats[i], "apron": i == 3})
		add_child(r)
		r.position = Vector3(-1.5 + 0.75 * float(i), 0.0, -11.0)
		r.rotation.y = PI
		_sitters.append(r)
		print("STUDIO sit %d hat %s garment %s apron %s body %s" % [i, r.cfg.hat, r.cfg.garment, r.cfg.get("apron", "-"), r.body])
	# a seated drinker held at the top of the sip, on his own bench
	_box(Vector3(3.0, 0.445, -13.2), Vector3(0.8, 0.05, 0.28), wood)
	_sipper = DwarfRig.make({"seated": true, "seed": 3114, "hat": "hood"})
	add_child(_sipper)
	_sipper.position = Vector3(3.0, 0.0, -13.2)            # (off the walk views' line)
	_sipper.rotation.y = PI
	# a walker: a standing dwarf pacing along x on the body's captured stride
	_walker = Node3D.new()
	add_child(_walker)
	_walker.position = Vector3(-1.4, 0.0, -15.0)
	_walker_rig = DwarfRig.make({"seated": false, "seed": 4242, "hat": "cap", "apron": true})
	_walker.add_child(_walker_rig)
	# villagers: seeds 3, 4, 5 are the three faces of a body (seed mod 3); adult then old, men at z -18, women at z -22
	for row in 2:
		for i in 6:
			var r := VRig.create({"seed": 3 + i % 3, "sex": "m" if row == 0 else "f", "age": "adult" if i < 3 else "old"})
			add_child(r)
			r.scale = Vector3.ONE * VRig.SCALE
			r.position = Vector3(-1.55 + 0.62 * float(i), 0.0, -18.0 - 4.0 * float(row))
			r.rotation.y = PI
			print("STUDIO face %s %d body %s" % ["m" if row == 0 else "f", i, r.body])


## The walker's pose this frame (what dwarf_npc.gd _animate_walk poses, on a straight line).
func _walk(d: float) -> void:
	var rig := _walker_rig
	var step := 1.0 * d
	_walker.position.x += _dir * step
	if absf(_walker.position.x) > 1.4:
		_dir = -signf(_walker.position.x)
	_walker.rotation.y = -PI * 0.5 * _dir
	_gait = fposmod(_gait + step / Life.calib_stride(rig, 0.38, 0.95, 0.022), 1.0)
	rig.reset()
	rig.walk = 1.0
	var drop := Life.walk_legs(rig, _gait, 1.0, 0.38, 0.95, 0.022)
	var sg := cos(TAU * _gait)
	rig.position = Vector3(0, drop + 0.006, 0)
	rig.q(DwarfRig.B_SPINE, Quaternion(Vector3.UP, -0.07 * sg) * Quaternion(Vector3.FORWARD, 0.04 * sg) * Quaternion(Vector3.RIGHT, -0.06))
	rig.q(DwarfRig.B_CHEST, Quaternion(Vector3.UP, 0.11 * sg) * Quaternion(Vector3.RIGHT, 0.02))
	rig.fk_all()
	var h := DwarfRig.H
	rig.arm_to("r", rig.wrist_for("r", rig.mug_base, Vector3(0.2, h + 0.12, -0.3), Quaternion.IDENTITY), Vector3(0.8, -0.5, 0.3), Quaternion.IDENTITY)
	rig.arm_to("l", Vector3(-0.3, h + 0.04, -0.06 - 0.14 * sg), Vector3(-0.8, -0.4, 0.3), null)
	rig.apply()


## The drinker at the top of dwarf_npc.gd's "drink" (up = gulp = 1): the head back, the tankard tipped, its rim at the lips.
func _sip() -> void:
	var rig := _sipper
	rig.reset()
	var spine := Quaternion(Vector3.RIGHT, -0.05)
	var chest := Quaternion(Vector3.RIGHT, -0.05 + 0.06)
	rig.q(DwarfRig.B_SPINE, spine)
	rig.q(DwarfRig.B_CHEST, chest)
	rig.q(DwarfRig.B_HEAD, Quaternion(Vector3.RIGHT, DwarfNpc.SIP_HEAD + 0.04))
	rig.q(DwarfRig.B_JAW, Quaternion(Vector3.RIGHT, -0.05))
	rig.fk_all()
	var mug_q := Quaternion(Vector3.UP, DwarfNpc.SIP_TURN) * Quaternion(Vector3.RIGHT, DwarfNpc.SIP_TILT)
	var lip := rig.lips() + DwarfNpc.SIP_LIP
	rig.arm_to("r", rig.wrist_for("r", rig.mug_rim, lip, mug_q), Vector3(0.8, -0.5, 0.3), mug_q)
	rig.arm_to("l", Vector3(-0.15, DwarfRig.H - 0.04, -0.2), Vector3(-0.8, -0.5, 0.3), DwarfNpc.PALM_DOWN_L)     # the free hand flat on his thigh
	rig.apply()


## Where the seated dwarves' feet are (the model's bones, world y in m): the ankle, the ball of the foot, the knee, and the seat top 0.47.
func _report_sitters() -> void:
	for r in _sitters:
		var sk: Skeleton3D = r.model.get("_sk")
		var w := func(nm: String) -> float:
			return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(nm)).origin).y
		print("STUDIO feet %s: knee %.3f ankle %.3f ball %.3f (seat top 0.470, floor -0.0)" % [r.body, w.call("RightLowerLeg"), w.call("RightFoot"), w.call("RightToes")])


func _box(at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	add_child(mi)
	mi.position = at


func _view() -> void:
	_drawn0 = Engine.get_frames_drawn()
	var name_v := views[vi]
	var v: Array = VIEWS["portrait"] if name_v.begins_with("portrait_") else VIEWS.get(name_v, VIEWS.get(name_v.rstrip("012"), VIEWS["table"]))
	cam.global_position = v[0]
	cam.look_at(v[1])
	var close := _close_view(name_v)
	if not close.is_empty():
		cam.global_position = close[0]
		cam.look_at(close[1])
	if _dlg != null:
		_dlg.call("close")
	if name_v.begins_with("portrait_"):
		if _dlg == null:
			_dlg = DialogueBox.new()
			add_child(_dlg)
		_dlg.call("open", "The Keep", PORTRAITS[name_v.trim_prefix("portrait_")])
		var ch: Array[String] = ["What do you pour?", "Farewell."]
		_dlg.call("line", "The Keep", "Sit, wanderer. The ale is cold and the fire is not, and I would keep it so.", ch)


## A close camera on a hand that holds (mughand_*: line-up dwarf 2 / 1 with _b; raghand_*: the apron's, 4; sip*: the drinker's
## face and tankard): [eye, target] in world space, [] for the others. The line-up stands at rest: rig space is its own.
func _close_view(v: String) -> Array:
	if v.begins_with("h_"):
		return _hand_view(v)
	if v.begins_with("sip"):
		var hd := _sipper.to_global(_sipper.lips())
		return [hd + Vector3(0.12, 0.05, 0.45) if v == "sip" else hd + Vector3(-0.5, 0.02, 0.0), hd + Vector3(0, -0.04, 0)]
	if not (v.begins_with("mughand_") or v.begins_with("raghand_")):
		return []
	var r: DwarfRig = _line[4 if v.begins_with("rag") else (1 if v.ends_with("_b") else 2)]
	var side := 1 if v.begins_with("rag") else 0
	var f: Dictionary = r.fist[side]
	if f.is_empty():
		return []
	var at: Vector3 = ((f.top as Vector3) + (f.bot as Vector3)) * 0.5
	if side == 0:
		at = at.lerp(f.mc, 0.3)
	var aim := r.to_global(at)
	var out := r.global_basis * (Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0))
	var front := r.global_basis * Vector3(0, 0, -1)
	var eye := aim + front * 0.32 + Vector3.UP * 0.03
	if v.contains("_side"):
		eye = aim + out * 0.32 + Vector3.UP * 0.02
	elif v.contains("_top"):
		eye = aim + Vector3.UP * 0.34 + front * 0.03
	return [eye, aim]


## h_<who>_<r|l>_<front|side|top|tq|below>: 0.3 m from any dwarf's fist as it is posed now (who: l0..l4 the line-up, s0..s4 the
## bench, pat0 / pat1 the table's pair, chair, reg the bar regular, keep, sip, walk), from his front, his outside, above, three
## quarters (front and outside, from above), below, behind (back) or behind three quarters (btq), or from outside the arm a little behind (obk) or ahead (ofr): a camera
## behind a fist is often inside its own body (back), so the keep is filmed from obk / ofr.
func _hand_view(v: String) -> Array:
	var p := v.split("_")
	var who := p[1]
	var r: DwarfRig = null
	match who:
		"keep": r = keep.rig
		"sip": r = _sipper
		"walk": r = _walker_rig
		"pat0": r = patrons[0].rig
		"pat1": r = patrons[1].rig
		"chair": r = patrons[2].rig
		"reg": r = patrons[3].rig
		_: r = (_line if who.begins_with("l") else _sitters)[int(who.substr(1))]
	var side := 0 if p[2] == "r" else 1
	var f: Dictionary = r.fist[side]
	var at := r.carry(DwarfRig.B_HAND_R if side == 0 else DwarfRig.B_HAND_L, ((f.top as Vector3) + (f.bot as Vector3)) * 0.5) if not f.is_empty() \
		else r.carry(DwarfRig.B_HAND_R if side == 0 else DwarfRig.B_HAND_L, r.rests[DwarfRig.B_HAND_R if side == 0 else DwarfRig.B_HAND_L])
	var aim := r.to_global(at)
	var out := r.global_basis * Vector3(1 if side == 0 else -1, 0, 0)
	var front := r.global_basis * Vector3(0, 0, -1)
	var dir: Vector3 = {"front": front + Vector3.UP * 0.1, "side": out + Vector3.UP * 0.07, "top": Vector3.UP + front * 0.1,
		"tq": front + out + Vector3.UP * 0.6, "below": Vector3.DOWN + front * 0.6, "back": -front + out * 0.3 + Vector3.UP * 0.3,
		"btq": -front + out + Vector3.UP * 0.6, "obk": out + Vector3.UP * 0.4 - front * 0.4, "ofr": out + Vector3.UP * 0.3 + front * 0.5}[p[3]]
	return [aim + dir.normalized() * 0.3, aim]


func _process(d: float) -> void:
	t += d
	if _walker_rig != null:
		_walk(d)
	if _sipper != null:
		_sip()
	if vi < views.size() and (views[vi].begins_with("h_walk") or views[vi].begins_with("h_keep")):      # (a moving fist: the camera keeps on it)
		var c := _hand_view(views[vi])
		cam.global_position = c[0]
		cam.look_at(c[1])
	# (a covered window is not drawn, though this runs: wait for frames really drawn since the view, 20 s at most; see villager_studio.gd)
	var drawn := Engine.get_frames_drawn() - _drawn0 >= 6
	if ti < times.size() and t > maxf(times[ti], 4.0 if views[vi].begins_with("portrait_") else 0.0) and (drawn or t > 20.0):
		if not drawn:
			print("STUDIO STALE ", views[vi], ": the window is not being drawn (covered?)")
		if views[vi] == "sitline":
			_report_sitters()
		var path := "res://shots/story_%s_%s_%d.png" % [nm, views[vi], ti]
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		ti += 1
		if ti >= times.size():
			ti = 0
			vi += 1
			if vi >= views.size():
				print("STUDIO done ", nm)
				get_tree().quit()
				return
			t = 0.0
			_view()
