extends Node
## Wave 2's review captures (docs/world_aaa/props_w2_blender.md): the Blender models in the game's own night, through the real
## player camera: Weirford at night (the street, the inn, from across the bridge), a way with its lanterns, a chest opening
## (closed, swinging, open), the summit statue, the Salt Ship, the Chain Span. In memory only (saves held).
##   godot --headless --path . res://zz/props_w2_shots.tscn -- --parse      loads every wave-2 script and quits (0 ok, 1 not)
##   tools/run_capture.sh godot --path . res://zz/props_w2_shots.tscn -- --out=<dir> [--only=name,name]
## It quits itself on any failure and after DEADLINE seconds whatever happens.
const SETTLE := 60
const DEADLINE := 900.0
const SCRIPTS := [
	"res://core/world/props_w2/w2_models.gd", "res://core/world/mage_statue.gd", "res://core/world/realm/realm_wayfinding.gd",
	"res://core/world/realm/loot_chest.gd", "res://core/life/progression/charm_chest.gd", "res://core/life/progression/charm_pickup.gd",
	"res://core/world/realm/realm_pois_west_marches.gd", "res://core/world/realm/cottage_hearth.gd", "res://core/life/settle/settle_hearths.gd",
	"res://core/world/realm/wonders/r39/salt_ship.gd", "res://core/world/realm/wonders/r39/chain_span.gd", "res://core/world/stream_warm.gd",
]
const MODELS := ["summit_mage.glb", "way_lanterns.glb", "chests.glb", "weirford_inn.glb", "weirford_smithy.glb", "weirford_cot_a.glb",
	"weirford_cot_b.glb", "weirford_stables.glb", "weirford_watch_hut.glb", "salt_ship.glb", "chain_span.glb", "chain_span_toll.glb"]

var VIEWS: Array = []
var p: Player
var main: Node
var i := -1
var wait := 0
var out := "/tmp"
var only: PackedStringArray = []
var _t := 0.0
var _chest: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var bad := 0
	for s: String in SCRIPTS:
		var sc := load(s) as GDScript
		if sc == null or not sc.can_instantiate():
			push_error("W2SHOTS cannot load " + s)
			bad += 1
	for f: String in MODELS:
		if not ResourceLoader.exists("res://art/models/props_w2/" + f):
			push_error("W2SHOTS missing model " + f)
			bad += 1
	for set_name: String in ["timber", "daub", "slate", "ashlar", "iron"]:
		var m := (load("res://core/world/props_w2/w2_models.gd") as GDScript).call("mat", "w2s_" + set_name) as ShaderMaterial
		var tex := m.get_shader_parameter(&"albedo_tex") as Texture2D if m != null else null
		if tex == null:
			push_error("W2SHOTS no albedo for w2s_" + set_name)
			bad += 1
		elif "--parse" in args:
			print("W2SHOTS w2s_%s albedo %s %dx%d" % [set_name, tex.resource_path.get_file(), tex.get_width(), tex.get_height()])
	if "--dress" in args:                     # every surface of every model: is it dressed with a wave-2 shader?
		var W2 := load("res://core/world/props_w2/w2_models.gd") as GDScript
		for f: String in MODELS:
			for part: Dictionary in W2.call("parts", f, true):
				var mesh := part.mesh as Mesh
				for s in mesh.get_surface_count():
					var mm := mesh.surface_get_material(s)
					var ok := mm is ShaderMaterial
					if not ok:
						bad += 1
					print("W2DRESS %s %s s%d %s %s" % [f, part.name, s, mm.resource_name if mm else "<none>", "ok" if ok else "NOT DRESSED (%s)" % (mm.get_class() if mm else "null")])
	if "--parse" in args:
		print("W2SHOTS parse %s" % ("ok" if bad == 0 else "FAILED (%d)" % bad))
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
	# Weirford: the inn's street from the square, the inn's front close, the town from the bridge's east end, a cottage, the smithy
	VIEWS.append(["weirford_street", Vector3(-287.0, -99.0, 97.0), Vector3(-279.0, g.call(-279.0, 73.5) + 4.0, 73.5), -0.02])
	VIEWS.append(["weirford_inn", Vector3(-277.0, -99.0, 89.0), Vector3(-279.0, g.call(-279.0, 73.5) + 3.5, 73.5), 0.02])
	VIEWS.append(["weirford_bridge", Vector3(-322.0, -99.0, 87.0), Vector3(-284.0, g.call(-284.0, 90.0) + 3.0, 90.0), -0.01])
	VIEWS.append(["weirford_cottage", Vector3(-263.0, -99.0, 99.0), Vector3(-267.5, g.call(-267.5, 111.0) + 2.5, 111.0), 0.0])
	VIEWS.append(["weirford_smithy", Vector3(-270.0, -99.0, 108.0), Vector3(-273.0, g.call(-273.0, 96.9) + 2.0, 96.9), -0.05])
	# a way with its lanterns: stand by one, look along the road to the next ones
	var lamps: Array = []                          # the waystone lanterns' lights: the wayfinding holder's own OmniLight3D children
	var wf := get_tree().root.find_child("RealmWayfinding", true, false)
	if wf != null:
		for ch in wf.get_children():
			if ch is OmniLight3D:
				lamps.append(ch)
	if lamps.size() > 12:
		var l0 := (lamps[10] as Node3D).global_position
		var l1 := (lamps[11] as Node3D).global_position
		var dir := (l1 - l0)
		dir.y = 0.0
		dir = dir.normalized()
		VIEWS.append(["way_lanterns", Vector3(l0.x - dir.x * 7.0 + dir.z * 2.0, -99.0, l0.z - dir.z * 7.0 - dir.x * 2.0), l1 + Vector3.DOWN * 0.8, 0.0])
		VIEWS.append(["way_lantern_close", Vector3(l0.x - dir.x * 2.2 + dir.z * 1.4, -99.0, l0.z - dir.z * 2.2 - dir.x * 1.4), l0 + Vector3.DOWN * 0.6, 0.0])
	# a chest: the first in the world, closed, swinging, open
	for c in get_tree().get_nodes_in_group("loot_chest"):
		if String(c.get("chest_id")) == "chain_span_keeper":      # the keeper's iron chest on the span's open midspan platform
			_chest = c as Node3D
			break
	if _chest == null:
		_chest = get_tree().get_first_node_in_group("loot_chest") as Node3D
	if _chest != null:
		# stand off to its side (the camera sits behind the wanderer: she must not stand between it and the chest)
		var front := _chest.global_position + _chest.global_basis.z * 3.4 + _chest.global_basis.x * 2.6
		front.y = _chest.global_position.y + 1.0
		for nm: String in ["chest_closed", "chest_opening", "chest_open"]:
			VIEWS.append([nm, front, _chest.global_position + _chest.global_basis.x * 1.7 + Vector3.UP * 0.3, -0.3])     # aimed past it: the chest sits off the wanderer's shoulder
	# the summit statue from the stair, the Salt Ship and the Chain Span from the flats and the bank
	var st := get_tree().root.find_child("MageStatue", true, false) as Node3D
	if st != null:
		var sp := st.global_position - st.global_basis.z * 11.0          # in front of him (he faces -Z, turned to the stair)
		VIEWS.append(["summit_statue", Vector3(sp.x, st.global_position.y + 1.0, sp.z), st.global_position + Vector3.UP * 4.5, 0.15])
	for pair: Array in [["SaltShip", "salt_ship", 40.0, 6.0], ["ChainSpan", "chain_span", 46.0, 4.0]]:
		var h := get_tree().root.find_child(String(pair[0]), true, false) as Node3D
		if h != null and h.has_meta("centre"):
			var c3: Vector3 = h.get_meta("centre")
			var off := Vector3(0.7, 0.0, 0.7).normalized() * float(pair[2])
			VIEWS.append([String(pair[1]), Vector3(c3.x + off.x, -99.0, c3.z + off.z), c3 + Vector3.UP * float(pair[3]), 0.0])
			VIEWS.append([String(pair[1]) + "_close", Vector3(c3.x - off.x * 0.35, -99.0, c3.z + off.z * 0.35), c3 + Vector3.UP * 3.0, 0.05])
	# what the landmarks' pieces draw with once the Realm's passes are done (nodes a pass turned into bare draws are gone)
	for hn: String in ["SaltShip", "ChainSpan"]:
		var hh := get_tree().root.find_child(hn, true, false)
		if hh == null:
			continue
		for n in hh.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			var ov := gi.material_override
			var mi := gi as MeshInstance3D
			var s0: Material = mi.get_active_material(0) if mi != null and mi.mesh != null else null
			print("W2MAT %s %s override=%s active0=%s" % [hn, gi.name, ov.resource_name if ov else "-", s0.resource_name + "/" + s0.get_class() if s0 else "-"])
	if not only.is_empty():
		VIEWS = VIEWS.filter(func(v: Array) -> bool: return String(v[0]) in only)


func _process(delta: float) -> void:
	_t += delta
	if _t > DEADLINE:
		print("W2SHOTS deadline: quitting")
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
			print("W2SHOTS no views")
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
		if i >= 0 and String(VIEWS[i][0]) == "chest_opening" and wait == SETTLE - 18 and _chest != null:
			_chest.call("open")
			wait = 14                                 # capture mid-swing (the lid's tween runs 0.55 s)
		return
	if i >= 0:
		var path := out.path_join("w2_%s.png" % VIEWS[i][0])
		get_viewport().get_texture().get_image().save_png(path)
		print("W2SHOT ", path)
	i += 1
	if i >= VIEWS.size():
		print("W2SHOTS done")
		get_tree().quit()
		return
	_hold()
	var v: Array = VIEWS[i]
	var yaw: float = _look(_at(v[1]), v[2]) if v[2] is Vector3 else float(v[2])
	p.set_view(yaw, float(v[3]))
	wait = SETTLE if String(v[0]) != "chest_open" else 70


func _at(at: Vector3) -> Vector3:
	if at.y < -50.0:
		at.y = RealmLayout.ground(p.get_world_3d().direct_space_state, at.x, at.z) + 0.2
	return at


func _hold() -> void:
	p.global_position = _at(VIEWS[i][1])
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
