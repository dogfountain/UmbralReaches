extends Node
## The easy-model conversions in the game's own night (tools/blender/easy/*.py, docs/world_aaa/blender_conversion.md): the village
## lamps where they stand (the real build), then each props family staged in a row on the ground near the spawn, dressed with the
## game's own prop materials and lit by the real night, through the real player camera. In memory only.
##   godot --headless --path . res://zz/easy_shots.tscn -- --parse      loads the scripts and the models and quits (0 ok, 1 not)
##   tools/run_capture.sh godot --path . res://zz/easy_shots.tscn -- --out=<dir> [--only=name,name]
const SETTLE := 50
const DEADLINE := 900.0
const SCRIPTS := ["res://core/life/village/village_props.gd", "res://core/world/realm/wayside_build.gd", "res://core/world/realm/lore/road.gd",
	"res://core/world/realm/lore/scenes.gd", "res://core/world/realm/wonders/r39/hidden_finds.gd", "res://core/world/realm/settlement_yards.gd",
	"res://core/world/realm/settlement_yards_more.gd", "res://core/world/realm/site_props.gd", "res://core/life/encounters/bounty_post.gd"]
const GROUPS := {
	"fires": ["wayside_fire_ring_a", "wayside_fire_ring_b", "wayside_fire_ring_c", "wayside_clamp"],
	"graves": ["wayside_grave_cairn", "wayside_grave_aldo", "wayside_grave_pilgrim"],
	"clues": ["hidden_clue_stones", "hidden_clue_blaze", "hidden_clue_ribbon", "hidden_clue_slab", "hidden_clue_lantern"],
	"fences": ["yard_fence_post_rail", "yard_fence_wattle", "yard_fence_picket", "yard_pen", "yard_hurdles"],
	"clutter": ["site_bucket_a", "site_bucket_b", "site_log_a", "site_log_b", "site_kindling_a", "site_kindling_b", "site_hay_a", "site_hay_b"],
}
const SPACING := {"fires": 3.0, "graves": 3.2, "clues": 2.4, "fences": 7.5, "clutter": 1.1}
const StoneProps := preload("res://core/world/realm/lore/stone_props.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")

var p: Player
var main: Node
var VIEWS: Array = []
var i := -1
var wait := 0
var out := "/tmp"
var only: PackedStringArray = []
var _t := 0.0
var _stage: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var bad := 0
	for s: String in SCRIPTS:
		var sc := load(s) as GDScript
		if sc == null or not sc.can_instantiate():
			push_error("EASYSHOTS cannot load " + s)
			bad += 1
	for g: String in GROUPS:
		for f: String in GROUPS[g]:
			if not ResourceLoader.exists("res://art/models/props/%s.glb" % f):
				push_error("EASYSHOTS missing model " + f)
				bad += 1
			elif (StoneProps.info(f + ".glb").parts as Array).is_empty():
				push_error("EASYSHOTS no parts in " + f)
				bad += 1
	if not ResourceLoader.exists("res://art/models/props_w2/village_lamps.glb"):
		push_error("EASYSHOTS missing village_lamps.glb")
		bad += 1
	if "--parse" in args:
		print("EASYSHOTS parse %s" % ("ok" if bad == 0 else "FAILED (%d)" % bad))
		get_tree().quit(0 if bad == 0 else 1)
		return
	if bad > 0:
		get_tree().quit(1)
		return
	Travel._busy = true
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


static func _look(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _views() -> void:
	var space := p.get_world_3d().direct_space_state
	var g := func(x: float, z: float) -> float: return RealmLayout.ground(space, x, z)
	var lamps := get_tree().root.find_child("Lamps", true, false)
	if lamps != null:
		var posts: Array = []
		for c in lamps.get_children():
			if String(c.name).begins_with("LampPost_"):
				posts.append(c)
		if posts.size() > 0:
			var q := (posts[0] as Node3D).global_position
			var fwd := -(posts[0] as Node3D).global_basis.z
			var cam := q + fwd * 6.0 + (posts[0] as Node3D).global_basis.x * 3.2
			VIEWS.append(["lamp_post", Vector3(cam.x, -99.0, cam.z), q + Vector3.UP * 2.3 + fwd * 0.4, 0.0])
			VIEWS.append(["lamp_close", Vector3(q.x + fwd.x * 3.4 + (posts[0] as Node3D).global_basis.x.x * 1.8, -99.0, q.z + fwd.z * 3.4 + (posts[0] as Node3D).global_basis.x.z * 1.8), q + Vector3.UP * 2.0, 0.1])
			if posts.size() > 1:
				var q2 := (posts[1] as Node3D).global_position
				VIEWS.append(["lamp_second", Vector3(q2.x + 6.0, -99.0, q2.z + 2.0), q2 + Vector3.UP * 2.0, 0.0])
	# the staged rows, laid out away from the spawn in a clear line (the spawn's open ground)
	_stage = Node3D.new()
	_stage.name = "EasyStage"
	get_tree().root.add_child(_stage)
	var org := p.global_position
	var row := 0
	for gn: String in GROUPS:
		var files: Array = GROUPS[gn]
		var sp: float = SPACING[gn]
		var z := org.z - 10.0 - 7.0 * float(row)
		var x0 := org.x - sp * float(files.size() - 1) * 0.5
		for k in files.size():
			var xx := x0 + sp * float(k)
			var yy: float = g.call(xx, z)
			for part: Dictionary in (StoneProps.info(files[k] + ".glb").parts as Array):
				var mi := MeshInstance3D.new()
				mi.mesh = part.mesh as Mesh
				mi.material_override = StoneProps.mat(String(part.set))
				mi.position = Vector3(xx, yy, z)
				_stage.add_child(mi)
		var cx := org.x
		var span := sp * float(files.size())
		var dist := maxf(3.2, span * 0.62)
		VIEWS.append([gn, Vector3(cx + span * 0.45, -99.0, z + dist + 2.0), Vector3(cx, g.call(cx, z) + 0.5, z), -0.12])
		VIEWS.append([gn + "_close", Vector3(x0 + sp * 0.5 + 1.6, -99.0, z + 3.2), Vector3(x0 + sp * 0.5, g.call(x0, z) + 0.3, z), -0.22])
		row += 1
	# the Blender wood (flora_ground.py: stumps, logs, roots) through TreeGen.kind, as the flora places it
	var wood := ["stump_0", "stump_1", "stump_2", "log_0", "log_1", "roots_0"]
	var wz := org.z - 10.0 - 7.0 * float(row)
	var wx0 := org.x - 4.5 * 2.2
	for k in wood.size():
		var kd: Dictionary = TreeGen.kind(wood[k])
		if kd.get("solid") != null:
			var wm := MeshInstance3D.new()
			wm.mesh = kd.solid as Mesh
			var xx2 := wx0 + 3.6 * float(k)
			wm.position = Vector3(xx2, g.call(xx2, wz), wz)
			_stage.add_child(wm)
	VIEWS.append(["wood", Vector3(org.x + 4.0, -99.0, wz + 11.0), Vector3(org.x, g.call(org.x, wz) + 0.5, wz), -0.12])
	VIEWS.append(["wood_close", Vector3(wx0 + 3.4, -99.0, wz + 4.5), Vector3(wx0 + 1.8, g.call(wx0, wz) + 0.4, wz), -0.2])
	if not only.is_empty():
		VIEWS = VIEWS.filter(func(v: Array) -> bool: return String(v[0]) in only)


func _process(delta: float) -> void:
	_t += delta
	if _t > DEADLINE:
		print("EASYSHOTS deadline: quitting")
		get_tree().quit(1)
		return
	Phys.drive(_frame_step, delta)


func _frame_step(_d: float) -> void:
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not main.has_meta("realm_done"):
		return
	if VIEWS.is_empty():
		_views()
		if VIEWS.is_empty():
			print("EASYSHOTS no views")
			get_tree().quit(1)
			return
	for n in get_tree().get_nodes_in_group(Groups.ENEMY):
		(n as Node).queue_free()
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if String(c.name) != "Grade":
			(c as CanvasLayer).visible = false
	if i >= 0 and i < VIEWS.size():
		_hold()
	if wait > 0:
		wait -= 1
		return
	if i >= 0:
		var path := out.path_join("easy_%s.png" % VIEWS[i][0])
		get_viewport().get_texture().get_image().save_png(path)
		print("EASYSHOT ", path)
	i += 1
	if i >= VIEWS.size():
		print("EASYSHOTS done")
		get_tree().quit()
		return
	_hold()
	var v: Array = VIEWS[i]
	var yaw: float = _look(_at(v[1]), v[2]) if v[2] is Vector3 else float(v[2])
	p.set_view(yaw, float(v[3]))
	wait = SETTLE


func _at(at: Vector3) -> Vector3:
	if at.y < -50.0:
		at.y = RealmLayout.ground(p.get_world_3d().direct_space_state, at.x, at.z) + 0.2
	return at


func _hold() -> void:
	p.global_position = _at(VIEWS[i][1])
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
