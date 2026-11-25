extends Node
## Wave 2's review captures (docs/world_aaa/props_w2_blender.md): the Blender models in the game's own night, through the real
## player camera or a review camera: Weirford at night (the street, the inn, from across the bridge, inside the inn and the
## smithy, the mill's lanterns), the way lanterns (at eye level and a road's line of them), the four chest tiers opening (the
## lid swinging, then open with its loot), the summit statue (from the stair, at his face), the Salt Ship, the Chain Span.
## In memory only (saves held).
##   godot --headless --path . res://zz/props_w2_shots.tscn -- --parse      loads every wave-2 script and quits (0 ok, 1 not)
##   tools/run_capture.sh godot --path . res://zz/props_w2_shots.tscn -- --out=<dir> [--only=name,name]
##   ... -- --out=<dir> --wx=blizzard,torrential_rain,ash_storm     the weather's cover on the models at its peak (Weirford's
##       roofs, the Salt Ship's deck, the Chain Span): at each place each kind is forced over the camera, the cover wiped and built
##       for WX_BUILD in-game minutes at WX_FF x, then shot (core/weather/cover_sim.gd, docs/world_aaa/weather_world.md)
## It quits itself on any failure and after DEADLINE seconds whatever happens.
const SETTLE := 60
const TOWN := Vector2(-250.0, 92.0)       ## Weirford's road east of the bridge (way lantern views pick the straight run nearest it)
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
var wx: PackedStringArray = []
const WX_BUILD := 7.0                     ## in-game minutes of the kind over bare ground before the still
const WX_FF := 40.0                       ## the cover's clock, fast-forwarded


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
		elif a.begins_with("--wx="):
			wx = a.trim_prefix("--wx=").split(",")
	get_window().size = Vector2i(1280, 800)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


## Yaw that looks from `from` at `to` (the player's view yaw: 0 looks down -z).
static func _look(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## A view: [name, position, target, pitch-or-"cam", extra]. Player views stand the wanderer at `position` (y < -50: on the
## ground) and turn the real camera to `target`; "cam" views put the review camera at `position` looking at `target` (the
## wanderer is held 4 m behind it, out of frame, so the world streams round the shot); `extra` is a Callable run when the view
## starts (a lid set swinging).
func _views() -> void:
	var space := p.get_world_3d().direct_space_state
	var g := func(x: float, z: float) -> float: return RealmLayout.ground(space, x, z)
	# Weirford: the street, the inn's front, the town from the bridge's west end, a cottage, the smithy
	VIEWS.append(["weirford_street", Vector3(-287.0, -99.0, 97.0), Vector3(-279.0, g.call(-279.0, 73.5) + 4.0, 73.5), -0.02])
	VIEWS.append(["weirford_inn", Vector3(-277.0, -99.0, 89.0), Vector3(-279.0, g.call(-279.0, 73.5) + 3.5, 73.5), 0.02])
	VIEWS.append(["weirford_bridge", Vector3(-322.0, -99.0, 87.0), Vector3(-284.0, g.call(-284.0, 90.0) + 3.0, 90.0), -0.01])
	VIEWS.append(["weirford_cottage", Vector3(-263.0, -99.0, 99.0), Vector3(-267.5, g.call(-267.5, 111.0) + 2.5, 111.0), 0.0])
	VIEWS.append(["weirford_smithy", Vector3(-270.0, -99.0, 108.0), Vector3(-273.0, g.call(-273.0, 96.9) + 2.0, 96.9), -0.05])
	# inside the inn (from the door corner to the hearth and the bar) and into the smithy's open front
	var WM := load("res://core/world/realm/realm_pois_west_marches.gd") as GDScript
	var sp: Dictionary = WM.get("spots")
	if sp.has("bld_inn"):
		var at: Vector3 = sp.bld_inn.at
		var s := 1.6
		var fl := at.y + 0.66 * s
		VIEWS.append(["inn_inside", at + Vector3(-7.4, 0.66 * s + 1.7, 4.6), Vector3(at.x + 4.5, fl + 1.0, at.z - 4.8), "cam"])
		VIEWS.append(["inn_inside_bar", at + Vector3(4.0, 0.66 * s + 1.7, 4.4), Vector3(at.x - 6.0, fl + 0.9, at.z - 4.5), "cam"])
	if sp.has("bld_smithy"):
		var at2: Vector3 = sp.bld_smithy.at
		VIEWS.append(["smithy_inside", at2 + Vector3(2.0, 2.4, -8.0), at2 + Vector3(-0.8, 1.2, 0.5), "cam"])
	# the mill's wall lanterns from the bridge's west end
	var ml := get_tree().root.find_child("MillLantern_221", true, false) as Node3D
	if ml != null:
		VIEWS.append(["mill_lanterns", ml.global_position + Vector3(4.0, -3.0, 9.0), ml.global_position + Vector3(1.6, -0.8, 0.0), "cam"])
	# the way lanterns: one at eye level, and a road's line of them into the distance
	var lamps: Array = []
	var wf := get_tree().root.find_child("RealmWayfinding", true, false)
	if wf != null:
		for ch in wf.get_children():
			if ch is OmniLight3D:
				lamps.append((ch as Node3D).global_position)
	var best := -1
	var best_d := INF
	for k in range(0, lamps.size() - 3):
		var a: Vector3 = lamps[k]
		var b: Vector3 = lamps[k + 1]
		var c: Vector3 = lamps[k + 2]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var bc := Vector2(c.x - b.x, c.z - b.z)
		if ab.length() > 18.0 and ab.length() < 34.0 and bc.length() > 18.0 and bc.length() < 34.0 and ab.normalized().dot(bc.normalized()) > 0.9:
			# the straight run nearest Weirford's road (cleared of flora: the first pick stood in a willow stand)
			var dk := Vector2(a.x - TOWN.x, a.z - TOWN.y).length()
			if best < 0 or dk < best_d:
				best = k
				best_d = dk
	if best >= 0:
		var l0: Vector3 = lamps[best]
		var l1: Vector3 = lamps[best + 1]
		var dir := Vector3(l1.x - l0.x, 0.0, l1.z - l0.z).normalized()
		var side := Vector3(-dir.z, 0.0, dir.x)
		var near := l0 - dir * 2.6 - side * 1.2
		near.y = g.call(near.x, near.z) + 1.65
		VIEWS.append(["way_lantern_eye", near, l0 + Vector3.DOWN * 0.15, "cam"])
		var far := l0 - dir * 9.0 - side * 2.5
		far.y = g.call(far.x, far.z) + 1.8
		VIEWS.append(["way_lanterns_road", far, (lamps[best + 2] as Vector3) + Vector3.DOWN * 1.2, "cam"])
	# the four chests, set out on the street before the inn, each opened in turn: the lid swinging, then open (interior and loot)
	_chests_out(g)
	# the summit statue: from the stair, and close at his face (lit by the orb and the rune band)
	var st := get_tree().root.find_child("MageStatue", true, false) as Node3D
	if st != null:
		var fwd := -st.global_basis.z
		var sp0 := st.global_position + fwd * 11.0
		VIEWS.append(["summit_statue", Vector3(sp0.x, st.global_position.y + 1.0, sp0.z), st.global_position + Vector3.UP * 4.5, 0.15])
		VIEWS.append(["summit_statue_stair", st.global_position + fwd * 9.0 + Vector3.UP * 2.2, st.global_position + Vector3.UP * 5.0, "cam"])
		VIEWS.append(["summit_statue_face", st.global_position + fwd * 3.6 + Vector3.UP * 6.6 + st.global_basis.x * 0.6, st.global_position + Vector3.UP * 6.1 + fwd * 0.4, "cam"])
	for pair: Array in [["SaltShip", "salt_ship", 40.0, 6.0], ["ChainSpan", "chain_span", 46.0, 4.0]]:
		var h := get_tree().root.find_child(String(pair[0]), true, false) as Node3D
		if h != null and h.has_meta("centre"):
			var c3: Vector3 = h.get_meta("centre")
			var off := Vector3(0.7, 0.0, 0.7).normalized() * float(pair[2])
			VIEWS.append([String(pair[1]), Vector3(c3.x + off.x, -99.0, c3.z + off.z), c3 + Vector3.UP * float(pair[3]), 0.0])
			VIEWS.append([String(pair[1]) + "_close", Vector3(c3.x - off.x * 0.35, -99.0, c3.z + off.z * 0.35), c3 + Vector3.UP * 3.0, 0.05])
	if not wx.is_empty():
		_wx_views(g)
	if not only.is_empty():
		VIEWS = VIEWS.filter(func(v: Array) -> bool: return String(v[0]) in only or String(v[0]).get_slice("_", 0) + "_" + String(v[0]).get_slice("_", 1) in only)


## The weather's views: above Weirford's roofs (the inn and the smithy), over the Salt Ship's deck, along the Chain Span; for
## each place and kind the kind is forced over the camera (a forced event rides with it and holds its peak), the cover wiped and
## built, then the still. Replaces the night's views.
func _wx_views(g: Callable) -> void:
	var places: Array = []
	var WM := load("res://core/world/realm/realm_pois_west_marches.gd") as GDScript
	var sp: Dictionary = WM.get("spots")
	if sp.has("bld_inn"):
		var at: Vector3 = sp.bld_inn.at
		places.append(["weirford_roofs", at + Vector3(13.0, 12.0, 15.0), at + Vector3(-2.0, 4.0, 2.0)])
	for pair: Array in [["SaltShip", "salt_ship", 14.0], ["ChainSpan", "chain_span", 16.0]]:
		var h := get_tree().root.find_child(String(pair[0]), true, false) as Node3D
		if h != null and h.has_meta("centre"):
			var c3: Vector3 = h.get_meta("centre")
			var off := Vector3(0.7, 0.0, 0.7).normalized() * float(pair[2])
			places.append([String(pair[1]), Vector3(c3.x + off.x, float(g.call(c3.x + off.x, c3.z + off.z)) + 11.0, c3.z + off.z), c3 + Vector3.UP * 2.0])
	VIEWS.clear()
	for pl: Array in places:
		for k: String in wx:
			var kind := k
			var start := func() -> void:
				var d: Variant = _wx_director()
				if d != null:
					(d.events as Array).clear()
					d.call("force", kind)
				var CS := load("res://core/weather/cover_sim.gd") as GDScript
				var cs: Node = CS.get("live") if CS != null else null
				if cs != null:
					cs.call("wipe")
					cs.set("speed", WX_FF)
				print("W2WX %s forced (director %s, cover %s)" % [kind, d != null, cs != null])
			VIEWS.append(["wx_%s_%s" % [kind, pl[0]], pl[1], pl[2], "cam", start, int(WX_BUILD * 60.0 / WX_FF * 60.0) + 120])


func _wx_director() -> Variant:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var sc: Script = n.get_script()
		if sc != null and sc.resource_path == "res://core/life/wildlife/weather.gd":
			return n.get("director")
	return null


## The review's chests: one of each tier on the inn's street (fresh ids: no save is touched, saves are held), a warm lamp over
## them as a lantern held up would be. Views: for each, the lid mid-swing and open with its loot.
func _chests_out(g: Callable) -> void:
	var LootChest := load("res://core/world/realm/loot_chest.gd") as GDScript
	var CharmChest := load("res://core/life/progression/charm_chest.gd") as GDScript
	var base := Vector3(-283.0, 0.0, 89.5)
	var holder := Node3D.new()
	holder.name = "W2ReviewChests"
	get_tree().root.add_child(holder)          # (outside the night: its static-mesh sweep merged the loose charm casket, lid shut)
	var tiers := ["wood", "iron", "reliquary", "charm"]
	for k in tiers.size():
		var t: String = tiers[k]
		var x := base.x + float(k) * 2.4
		var at := Vector3(x, float(g.call(x, base.z)), base.z)
		var node: Node3D
		if t == "charm":
			node = Node3D.new()
			holder.add_child(node)
			var ch: Node3D = CharmChest.call("build", node)
			var lid := ch.get_child(ch.get_child_count() - 1) as Node3D
			lid.rotation.x = 0.0
			node.set_meta("lid", lid)
		else:
			node = LootChest.new()
			node.set("chest_id", "w2_review_" + t)
			node.set("tier", t)
			node.set("loot", {"grave_ash": 5})
			holder.add_child(node)
		node.global_transform = Transform3D(Basis.IDENTITY, at)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.62, 0.32)
		lamp.light_energy = 1.4
		lamp.omni_range = 4.5
		lamp.shadow_enabled = true
		holder.add_child(lamp)
		lamp.global_position = at + Vector3(0.6, 1.9, 1.6)
		var cam := at + Vector3(1.1, 1.9, 2.6)       # (back and up: the loot's label floats over the chest, not across it)
		var look := at + Vector3(0.0, 0.35, -0.05)
		var opener := func() -> void:
			if t == "charm":
				var lid: Node3D = node.get_meta("lid")
				var tw := create_tween()
				tw.tween_property(lid, "rotation:x", -1.83, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			else:
				node.call("open")
			Engine.time_scale = 0.15                  # the swing slowed so the still catches it halfway
		VIEWS.append(["chest_%s_opening" % t, cam, look, "cam", opener, 16])
		VIEWS.append(["chest_%s_open" % t, cam, look, "cam"])


func _process(delta: float) -> void:
	_t += delta
	if _t > DEADLINE:
		print("W2SHOTS deadline: quitting")
		get_tree().quit(1)
		return
	Phys.drive(_frame_step, delta)


var _cam: Camera3D
var _pcam: Camera3D


func _frame_step(_d: float) -> void:
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not main.has_meta("realm_done"):
		return
	if VIEWS.is_empty():
		var village := get_tree().root.find_child("Village", true, false)        # Weirford's walks through the new houses
		if village != null and village.get("nav") != null:
			(load("res://zz/props_w2_navcheck.gd") as GDScript).call("report", village.get("nav"), main as Node3D)
		else:
			print("W2NAV no village nav")
		_views()
		if VIEWS.is_empty():
			print("W2SHOTS no views")
			get_tree().quit(1)
			return
		_pcam = get_viewport().get_camera_3d()
		_cam = Camera3D.new()
		_cam.name = "W2ReviewCam"
		_cam.fov = 55.0
		_cam.far = 1500.0
		get_tree().root.add_child(_cam)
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
		var path := out.path_join("w2_%s.png" % VIEWS[i][0])
		get_viewport().get_texture().get_image().save_png(path)
		print("W2SHOT ", path)
	i += 1
	Engine.time_scale = 1.0
	if i >= VIEWS.size():
		print("W2SHOTS done")
		get_tree().quit()
		return
	_hold()
	var v: Array = VIEWS[i]
	if v.size() > 3 and v[3] is String:
		_cam.global_position = v[1]
		_cam.look_at(v[2], Vector3.UP)
		_cam.make_current()
		wait = SETTLE
		if v.size() > 4:
			(v[4] as Callable).call()
			wait = int(v[5])                      # a swing caught in the middle
	else:
		if _pcam != null:
			_pcam.make_current()
		var yaw: float = _look(_at(v[1]), v[2]) if v[2] is Vector3 else float(v[2])
		p.set_view(yaw, float(v[3]))
		wait = SETTLE


func _at(at: Vector3) -> Vector3:
	if at.y < -50.0:
		at.y = RealmLayout.ground(p.get_world_3d().direct_space_state, at.x, at.z) + 0.2
	return at


func _hold() -> void:
	var v: Array = VIEWS[i]
	var pos: Vector3 = _at(v[1])
	if v.size() > 3 and v[3] is String:              # the review camera's shot: the wanderer waits out of frame behind it
		var back: Vector3 = (pos - (v[2] as Vector3))
		back.y = 0.0
		pos = pos + back.normalized() * 4.0
		pos.y = RealmLayout.ground(p.get_world_3d().direct_space_state, pos.x, pos.z) + 0.2
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
