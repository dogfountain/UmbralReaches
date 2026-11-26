extends Node3D
## THE FOLK (r-round "villager acts"): the ambient people of Hearthward that the village's own cast does not cover, kept
## by one node. Twelve people are built once (progressively, a frame apart, once the Realm is up: the mesh is a
## GenCache hit after the first run) and then only woken and slept by distance:
##   a sweeper at the Keg's step, a fiddler and a dancer in the street before it, a porter with a sack, a water-bearer,
##   three children (tag, then hide and seek), a watchman with a lantern, a mourner at the graves, a net-mender, and
##   two people talking on logs by the green.
## They answer the night: a wave at the wanderer (readier the better the village regards him, from the village's
## restorations), a nod to a passer-by, a look up at the eclipse, a run for the Keg when the Gloom tide rises (they
## vanish into the door and are back on their marks when it breaks). Settings.night_life off hides them all.
## Cost: nothing runs for a person beyond SLEEP_R metres or while the Living Night is off; awake, each person poses at
## the villagers' distance rates and eases between poses (folk_actor.gd), no allocation per frame. Rigs are never built
## mid-play after the first seconds. Load by path (no class_name).

const TickPhase := preload("res://core/util/tick_phase.gd")
const Actor := preload("res://core/life/folk/folk_actor.gd")
const Roles := preload("res://core/life/folk/folk_roles.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const VillageState := preload("res://core/life/village/village_state.gd")
const Trades := preload("res://core/life/folk/folk_trades.gd")             ## the settlements' routines (docs/world_aaa/settlements.md)
const Clock := preload("res://core/life/settle/settle_clock.gd")
const Sites := preload("res://core/life/settle/settle_sites.gd")
const Crowd := preload("res://core/life/settle/settle_crowd.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

const WAKE_R := 80.0
const SLEEP_R := 100.0
const TICK := 0.4

const SKIN_A := Color(0.86, 0.65, 0.49)
const SKIN_B := Color(0.78, 0.58, 0.42)
const SKIN_C := Color(0.6, 0.43, 0.32)

var ctx := {"player": Vector3.INF, "eclipse": 0.0, "regard": 0.0, "alarm": false, "folk": [], "moon_yaw": 0.0}
var _defs: Array[Dictionary] = []
var _folk: Array = []
var _kids: Array = []
var _game := {}
var _built := 0
var _wait := 0.0
var _tick := 0.0
var _regard_t := 0.0
var _props: Array[Node3D] = []
var _ready_world := false
var _alarm_end := 0.0
var _pets: Node3D
var sites := {}                               ## group ("h" / a town id) -> the settlement's site (settle_sites.gd)
var _settle: Node3D                           ## chimney smoke, steam, lit windows, the fire's logs (settle_hearths.gd)
var _stock: Node3D                            ## the pens' animals and the lane's cart (settle_stock.gd)
var _by_id := {}
static var _net_tex: ImageTexture


func _ready() -> void:
	_tick = TickPhase.first(self, TICK)
	top_level = true
	global_transform = Transform3D.IDENTITY
	_defs = _definitions()
	Reg.breathers = _folk
	_pets = (load("res://core/life/folk/pets.gd") as GDScript).new() as Node3D
	_pets.name = "Pets"
	_pets.set("ctx", ctx)
	add_child(_pets)
	Events.gloom_tide.connect(_on_tide)
	Events.boss_slain.connect(_on_boss_slain)
	_settle = (load("res://core/life/settle/settle_hearths.gd") as GDScript).new() as Node3D
	_settle.name = "SettleHearths"
	_settle.set("stage", self)
	add_child(_settle)
	_stock = (load("res://core/life/settle/settle_stock.gd") as GDScript).new() as Node3D
	_stock.name = "SettleStock"
	_stock.set("ctx", ctx)
	_stock.set("stage", self)
	add_child(_stock)


## Where each person stands and how they look. Positions are the village's own walking nodes (village_cast.gd NODES)
## or the street before the Keg; looks are VillagerRig options.
func _definitions() -> Array[Dictionary]:
	var keg := Roles.node_pos("keg", Vector2(17.6, 20.0))
	var well := Roles.node_pos("well", Vector2(-10.0, 46.3))
	var maud := Roles.node_pos("maud", Vector2(-13.2, 39.0))
	var forge := Roles.node_pos("forge_front", Vector2(12.5, 56.0))
	var road := Roles.node_pos("road_e1", Vector2(11.0, 48.2))
	var reed := Roles.node_pos("reed_s", Vector2(24.5, 37.3))
	var gw := Roles.node_pos("green_w", Vector2(-7.0, 34.0))
	var out: Array[Dictionary] = []
	out.append({"id": "sweeper", "role": "sweeper", "at": keg + Vector2(0.0, -0.3), "face": PI,
		"look": {"seed": 9101, "sex": "f", "age": "old", "garment": "dress", "apron": "linen", "hair": "bun", "hat": "kerchief", "r": "broom",
			"cloth": Color(0.34, 0.28, 0.3), "cloth2": Color(0.4, 0.34, 0.3), "hair_c": Color(0.62, 0.6, 0.58), "skin": SKIN_B, "leather": Color(0.35, 0.24, 0.14)}})
	out.append({"id": "fiddler", "role": "fiddler", "at": keg + Vector2(2.9, -0.1), "face": PI * 0.5,
		"look": {"seed": 9102, "sex": "m", "age": "adult", "garment": "coat", "hat": "brim", "hair": "short", "beard": "short", "l": "fiddle", "r": "bow",
			"cloth": Color(0.3, 0.2, 0.18), "cloth2": Color(0.5, 0.3, 0.2), "hair_c": Color(0.28, 0.2, 0.14), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)}})
	out.append({"id": "dancer", "role": "dancer", "at": keg + Vector2(-2.4, -0.2), "face": -PI * 0.5,
		"look": {"seed": 9103, "sex": "f", "age": "teen", "garment": "dress", "hair": "long",
			"cloth": Color(0.5, 0.22, 0.2), "cloth2": Color(0.62, 0.42, 0.22), "hair_c": Color(0.3, 0.18, 0.1), "skin": SKIN_A, "leather": Color(0.35, 0.22, 0.14)}})
	out.append({"id": "porter", "role": "porter", "at": forge, "other": road, "face": 0.0,
		"look": {"seed": 9104, "sex": "m", "age": "adult", "garment": "shirt", "apron": "leather", "hair": "short", "r": "sack",
			"cloth": Color(0.4, 0.34, 0.26), "cloth2": Color(0.36, 0.3, 0.24), "hair_c": Color(0.2, 0.15, 0.1), "skin": SKIN_C, "leather": Color(0.3, 0.2, 0.12)}})
	out.append({"id": "water", "role": "waterbearer", "at": well, "other": maud, "face": 0.0,
		"look": {"seed": 9105, "sex": "f", "age": "adult", "garment": "dress", "apron": "linen", "hair": "braids", "r": "bucket",
			"cloth": Color(0.3, 0.36, 0.42), "cloth2": Color(0.5, 0.46, 0.38), "hair_c": Color(0.4, 0.26, 0.14), "skin": SKIN_B, "leather": Color(0.36, 0.24, 0.14)}})
	var ang := [0.0, 2.1, 4.2]
	var kid_looks := [
		{"seed": 9111, "sex": "f", "age": "child", "garment": "dress", "hair": "braids", "cloth": Color(0.5, 0.3, 0.24), "cloth2": Color(0.44, 0.36, 0.26), "hair_c": Color(0.5, 0.3, 0.12), "skin": SKIN_A, "leather": Color(0.4, 0.26, 0.14)},
		{"seed": 9112, "sex": "m", "age": "child", "garment": "shirt", "hair": "short", "cloth": Color(0.36, 0.42, 0.34), "cloth2": Color(0.4, 0.34, 0.26), "hair_c": Color(0.24, 0.16, 0.1), "skin": SKIN_B, "leather": Color(0.34, 0.22, 0.12)},
		{"seed": 9113, "sex": "f", "age": "child", "garment": "dress", "hair": "wild", "cloth": Color(0.3, 0.34, 0.5), "cloth2": Color(0.44, 0.38, 0.3), "hair_c": Color(0.15, 0.1, 0.08), "skin": SKIN_C, "leather": Color(0.34, 0.22, 0.12)}]
	for i in 3:
		out.append({"id": "kid%d" % i, "role": "kid", "at": Roles.ring_point(Roles.RING + 0.5 * float(i), ang[i]), "face": 0.0, "look": kid_looks[i]})
	out.append({"id": "watchman", "role": "watchman", "at": Roles.ring_point(Roles.ROUND, 1.0), "face": 0.0,
		"look": {"seed": 9121, "sex": "m", "age": "adult", "garment": "coat", "hat": "cap", "hair": "short", "beard": "short", "r": "staff", "l": "lantern",
			"cloth": Color(0.22, 0.26, 0.3), "cloth2": Color(0.3, 0.3, 0.28), "hair_c": Color(0.3, 0.3, 0.3), "skin": SKIN_A, "leather": Color(0.28, 0.2, 0.12)}})
	out.append({"id": "mourner", "role": "mourner", "at": Vector2(-91.5, 51.7), "face": 0.0,
		"look": {"seed": 9131, "sex": "m", "age": "old", "garment": "robe", "hood": true, "hair": "short", "beard": "long",
			"cloth": Color(0.2, 0.2, 0.24), "cloth2": Color(0.28, 0.26, 0.26), "hair_c": Color(0.7, 0.7, 0.7), "skin": SKIN_B, "leather": Color(0.26, 0.18, 0.12)}})
	out.append({"id": "netmender", "role": "netmender", "at": reed, "face": PI * 0.5,
		"look": {"seed": 9141, "sex": "f", "age": "old", "garment": "dress", "hat": "kerchief", "hair": "bun",
			"cloth": Color(0.28, 0.36, 0.34), "cloth2": Color(0.4, 0.4, 0.34), "hair_c": Color(0.6, 0.58, 0.56), "skin": SKIN_C, "leather": Color(0.32, 0.22, 0.12)}})
	out.append({"id": "talk_a", "role": "talk_a", "at": gw + Vector2(-1.3, -1.1), "face": PI, "log": true,
		"look": {"seed": 9151, "sex": "m", "age": "adult", "garment": "coat", "hair": "short", "beard": "long",
			"cloth": Color(0.32, 0.26, 0.2), "cloth2": Color(0.36, 0.3, 0.24), "hair_c": Color(0.3, 0.22, 0.14), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)}})
	out.append({"id": "talk_b", "role": "talk_b", "at": gw + Vector2(-1.3, 1.1), "face": 0.0, "log": true,
		"look": {"seed": 9152, "sex": "f", "age": "adult", "garment": "dress", "hair": "bun", "apron": "linen",
			"cloth": Color(0.4, 0.28, 0.3), "cloth2": Color(0.5, 0.44, 0.36), "hair_c": Color(0.36, 0.22, 0.12), "skin": SKIN_B, "leather": Color(0.34, 0.22, 0.14)}})
	return out


func _process(delta: float) -> void:
	visible = Reg.enabled
	if not Reg.enabled:
		for f: Variant in _folk:
			f.set_awake(false)
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, TICK)
		Phys.at_tick(_refresh)                  # (it places folk on the ground by ray: inside the physics window, physics on its own thread)
	_wake_one()
	if _alarm_end > 0.0:
		_alarm_end -= delta
		if _alarm_end <= 0.0:
			Phys.at_tick(_end_alarm)              # (it rays everyone's ground: on the tick, physics on its own thread)
	# the children's game is one script over the three of them
	if _kids.size() == 3 and bool(_kids[0].awake) and not bool(ctx.alarm) and _kids_playing():
		Roles.game(_kids, _game, minf(delta, 0.1))


## The world is up when the places and fires have registered: then one person a frame (a mesh from GenCache, or built once
## behind the loading cover on a first run).
## The folk are stood up one a physics tick: each is set on the ground by ray (physics runs on its own thread).
func _physics_process(delta: float) -> void:
	if Reg.enabled:
		_build_step(delta)


func _build_step(delta: float) -> void:
	if _built >= _defs.size():
		ctx["ready"] = true
		return
	if not _ready_world:
		_wait += delta
		if _wait < 1.5:
			return
		_wait = 0.0
		if get_tree().get_nodes_in_group(&"world_poi").is_empty():
			return
		_ready_world = true
		_makesites()
		_defs.append_array(_town_defs())
		_defs.append_array(_extra_defs())
		_defs.append_array(_crowd_defs())
	var d: Dictionary = _defs[_built]
	_built += 1
	var a := Actor.new()
	a.setup(String(d.id), String(d.role), d.look, ctx)
	add_child(a)
	var at: Vector2 = d.at
	a.global_position = Vector3(at.x, _ground(at), at.y)
	a.gy = a.global_position.y
	a.rotation.y = float(d.face)
	a.face = float(d.face)
	a.data["home"] = at
	a.data["post"] = at
	a.data["group"] = String(d.get("group", "h"))
	a.data["face"] = float(d.face)
	if d.has("other"):
		a.data["other"] = d.other
	if d.has("lamps"):
		a.data["lamps"] = d.lamps
	if d.has("pts"):
		a.data["pts"] = d.pts
	a.data["to_other"] = true
	if d.has("data"):
		a.data.merge(d.data as Dictionary, true)
		if a.data.has("home_c"):
			a.data["home"] = a.data["home_c"]
	_bind_site(a)
	_by_id[String(d.id)] = a
	if a.data.has("mate_id") and _by_id.has(String(a.data["mate_id"])):         # the children's pair: each holds the other
		var mate: Variant = _by_id[String(a.data["mate_id"])]
		a.data["mate"] = mate
		mate.data["mate"] = a
	_folk.append(a)
	ctx["folk"] = _folk
	if String(d.role) == "kid":
		_kids.append(a)
	if bool(d.get("log", false)):
		_log(at)
	match String(d.role):
		"trader":
			_stall(at, float(d.face))
		"washer":
			_tub(at, float(d.face))
		"woodcutter":
			_block(at, float(d.face))
		"smith":
			_anvil(at, float(d.face), String(d.get("group", "h")))
	if String(d.role) == "netmender":
		_net(at, float(d.face))


## The looks of the roles that have no Hearthward instance (the towns and the chapel take them): a smith, a woodcutter, a lamplighter, a drunk, a shepherd, a priest.
func _protos() -> Dictionary:
	return {
		"smith": {"seed": 9161, "sex": "m", "age": "adult", "garment": "shirt", "apron": "leather", "hair": "short", "beard": "short", "r": "hammer", "l": "tongs",
			"cloth": Color(0.4, 0.34, 0.3), "cloth2": Color(0.34, 0.3, 0.26), "hair_c": Color(0.2, 0.15, 0.1), "skin": SKIN_C, "leather": Color(0.26, 0.18, 0.1)},
		"woodcutter": {"seed": 9162, "sex": "m", "age": "adult", "garment": "shirt", "hair": "wild", "beard": "short", "r": "axe",
			"cloth": Color(0.32, 0.36, 0.3), "cloth2": Color(0.36, 0.3, 0.24), "hair_c": Color(0.3, 0.2, 0.12), "skin": SKIN_B, "leather": Color(0.32, 0.22, 0.12)},
		"lamplighter": {"seed": 9163, "sex": "m", "age": "old", "garment": "coat", "hat": "cap", "hair": "short", "beard": "long", "r": "pole", "l": "lantern",
			"cloth": Color(0.24, 0.26, 0.3), "cloth2": Color(0.3, 0.28, 0.26), "hair_c": Color(0.7, 0.7, 0.7), "skin": SKIN_A, "leather": Color(0.28, 0.2, 0.12)},
		"drunk": {"seed": 9164, "sex": "m", "age": "adult", "garment": "coat", "hair": "wild", "beard": "short", "r": "jug",
			"cloth": Color(0.36, 0.26, 0.22), "cloth2": Color(0.4, 0.32, 0.24), "hair_c": Color(0.25, 0.18, 0.12), "skin": SKIN_A, "leather": Color(0.3, 0.2, 0.12)},
		"shepherd": {"seed": 9165, "sex": "m", "age": "adult", "garment": "coat", "hat": "brim", "hair": "short", "beard": "long", "r": "crook",
			"cloth": Color(0.3, 0.3, 0.24), "cloth2": Color(0.36, 0.32, 0.26), "hair_c": Color(0.4, 0.34, 0.26), "skin": SKIN_C, "leather": Color(0.3, 0.2, 0.12)},
		"priest": {"seed": 9166, "sex": "m", "age": "old", "garment": "robe", "hood": true, "hair": "short", "beard": "long", "l": "candle",
			"cloth": Color(0.34, 0.3, 0.38), "cloth2": Color(0.5, 0.44, 0.3), "hair_c": Color(0.8, 0.8, 0.8), "skin": SKIN_B, "leather": Color(0.26, 0.18, 0.12)},
	}


## Hearthward's drunk outside the Keg, its shepherd (and his dog) on the outskirts of the green, and the priest at the chapel.
func _extra_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pr := _protos()
	var keg := Roles.node_pos("keg", Vector2(17.6, 20.0))
	var s1 := _free_spot(keg + Vector2(3.8, -1.2), 0.0, 0.0)
	if s1 != Vector2.INF:
		out.append({"id": "drunk", "role": "drunk", "at": s1, "face": 2.4, "look": pr["drunk"], "group": "h"})
	var pts: Array = []
	for i in 3:
		var p := _free_spot(Roles.GREEN, 8.5 + 1.8 * float(i), 0.0)
		if p != Vector2.INF:
			pts.append(p)
	if pts.size() >= 2:
		out.append({"id": "shepherd", "role": "shepherd", "at": pts[0], "face": 0.0, "look": pr["shepherd"], "pts": pts, "group": "h"})
	for rd: Dictionary in RealmLayout.REGIONS:
		if String(rd.get("id", "")) == "chapel" and rd.has("c"):
			var cs := _free_spot(rd.c as Vector2, 4.5, 0.0)
			if cs != Vector2.INF:
				out.append({"id": "priest", "role": "priest", "at": cs, "face": 0.4, "look": pr["priest"], "group": "chapel"})
	return out


## A chopping block (a short upright log) in front of a woodcutter, and an anvil with a forge fire behind it for a smith.
func _block(at: Vector2, face: float) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.9
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.24
	c.bottom_radius = 0.26
	c.height = 0.4
	c.radial_segments = 8
	c.rings = 1
	m.mesh = c
	m.material_override = log_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 60.0
	add_child(m)
	m.global_position = Vector3(p.x, _ground(p) + 0.2, p.y)
	_props.append(m)


func _anvil(at: Vector2, face: float, group: String) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.62
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.28, 0.2, 0.62)
	m.mesh = b
	m.material_override = iron_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 60.0
	add_child(m)
	var gy := _ground(p)
	m.global_position = Vector3(p.x, gy + 0.78, p.y)
	m.rotation.y = face
	_props.append(m)
	var base := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.2
	bc.bottom_radius = 0.24
	bc.height = 0.68
	bc.radial_segments = 8
	bc.rings = 1
	base.mesh = bc
	base.material_override = log_material()
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.visibility_range_end = 60.0
	add_child(base)
	base.global_position = Vector3(p.x, gy + 0.34, p.y)
	_props.append(base)
	# the forge: a fire behind the anvil, a source for the night's cards, pools and lent lights
	var fp := at + fwd * 2.0
	Reg.put("forge_%s_%s" % [group, str(hash(at))], Vector3(fp.x, _ground(fp) + 0.9, fp.y), Reg.Kind.FIRE, 0.9, _ground(fp), false, true)


static func iron_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.16, 0.18)
	m.metallic = 0.6
	m.roughness = 0.5
	return m


## The towns of the reaches (the world_poi hosts named Town_*) each get a few of the same people in their own streets: a sweeper, a fiddler, two talking on logs
## (and a net-mender in some): the same bodies as Hearthward's (the same options, so the same cached meshes; three variants of seed by town). Their spots are free
## ground near the town's centre: a capsule that touches nothing solid, found by a spiral search now, once.
func _town_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var base := {}
	for d: Dictionary in _defs:
		base[String(d.role)] = d
	for h: Node in get_tree().get_nodes_in_group(&"world_poi"):
		var h3 := h as Node3D
		if h3 == null or not String(h3.name).begins_with("Town_"):
			continue
		var cm: Variant = h3.get_meta("centre", null)
		var c3: Vector3 = cm if cm is Vector3 else h3.global_position
		var c := Vector2(c3.x, c3.z)
		var tid := String(h3.name).substr(5)
		var variant := absi(hash(tid)) % 3
		var roles: Array = ["sweeper", "fiddler", "talk_a"]
		if variant != 1:
			roles.append("netmender")
		if variant != 2:
			roles.append("woodcutter")
		if variant != 0:
			roles.append("smith")
		var lamp_at: Array = []
		for ln: Node in get_tree().get_nodes_in_group(&"lamp"):
			var l3 := ln as Node3D
			if l3 != null and lamp_at.size() < 4 and Vector2(l3.global_position.x - c.x, l3.global_position.z - c.y).length() < 30.0:
				lamp_at.append(Vector2(l3.global_position.x, l3.global_position.z))
		if lamp_at.size() >= 2:
			roles.append("lamplighter")
		var r_i := 0
		for role: String in roles:
			var want := 2.4 if role == "talk_a" else 0.0
			var spot := _free_spot(c, 3.0 + 2.5 * float(r_i), want)
			r_i += 1
			if spot == Vector2.INF:
				continue
			var proto: Dictionary = base[role] if base.has(role) else {"face": 0.0 if role != "smith" else 1.2, "look": _protos()[role]}
			var look: Dictionary = (proto.look as Dictionary).duplicate()
			look["seed"] = int(look.get("seed", 1)) + 1000 * variant
			var d2 := {"id": "%s_%s" % [tid, role], "role": role, "at": spot, "face": float(proto.face), "look": look, "group": tid, "log": role == "talk_a"}
			if role == "lamplighter":
				d2["lamps"] = lamp_at
				d2["at"] = lamp_at[0] + Vector2(1.2, 0.0)
			out.append(d2)
			if role == "talk_a":
				var pb: Dictionary = base["talk_b"]
				var look_b: Dictionary = (pb.look as Dictionary).duplicate()
				look_b["seed"] = int(look_b.get("seed", 1)) + 1000 * variant
				out.append({"id": "%s_talk_b" % tid, "role": "talk_b", "at": spot + Vector2(0.0, want), "face": 0.0, "look": look_b, "group": tid, "log": true})
	return out


## A free standing place near `c`: spiralling out from `start` metres, the first spot where a 0.5 m, 1.8 m capsule touches nothing solid (and, for a pair, so does
## the spot `pair` metres along +z). Vector2.INF if none within 18 m.
func _free_spot(c: Vector2, start: float, pair: float) -> Vector2:
	var world := get_world_3d()
	if world == null:
		return Vector2.INF
	var space := world.direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD | Layers.PROPS
	var r := start
	while r < 18.0:
		for k in 12:
			var a := TAU * float(k) / 12.0 + r
			var p := c + Vector2(cos(a), sin(a)) * r
			if _clear(space, q, p) and (pair <= 0.0 or _clear(space, q, p + Vector2(0.0, pair))):
				return p
		r += 1.5
	return Vector2.INF


func _clear(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, p: Vector2) -> bool:
	var gy := _ground(p)
	q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, gy + 1.0, p.y))
	return space.intersect_shape(q, 1).is_empty()


func _ground(at: Vector2) -> float:
	var world := get_world_3d()
	if world == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, 60.0, at.y), Vector3(at.x, -40.0, at.y), Layers.WORLD)
	var hit := world.direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


## A log to sit on, lying along x.
func _log(at: Vector2) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.2
	c.bottom_radius = 0.22
	c.height = 1.5
	c.radial_segments = 8
	c.rings = 1
	m.mesh = c
	m.material_override = log_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 70.0
	add_child(m)
	m.global_position = Vector3(at.x, _ground(at) + 0.2, at.y)
	m.rotation = Vector3(0.0, 0.0, PI * 0.5)
	_props.append(m)


## The net spread over the mender's knees: a flat card with a woven texture (made once).
func _net(at: Vector2, face: float) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.9)
	q.orientation = PlaneMesh.FACE_Y
	m.mesh = q
	m.material_override = net_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 50.0
	add_child(m)
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.45
	m.global_position = Vector3(p.x, _ground(at) + 0.36, p.y)
	m.rotation.y = face
	_props.append(m)


## The log's and the net's materials (NightWarm draws one of each behind the loading cover).
## (The kit's world-triplanar bark: an untextured brown read as a black log by every fire; map audit, 18 Nov.)
static func log_material() -> StandardMaterial3D:
	return OssKit.mat("bark") as StandardMaterial3D


static func net_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _net_texture()
	m.albedo_color = Color(0.5, 0.42, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	return m


static func _net_texture() -> ImageTexture:
	if _net_tex:
		return _net_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + y) % 16
			var v := (x - y + 64) % 16
			var on := u < 2 or v < 2
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if on else 0.0))
	_net_tex = ImageTexture.create_from_image(img)
	return _net_tex


func _refresh() -> void:
	var cam := get_viewport().get_camera_3d()
	var pp := cam.global_position if cam != null else Vector3.INF
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	ctx["player"] = player.global_position if player != null else Vector3.INF
	ctx["player_speed"] = (player as CharacterBody3D).velocity.length() if player is CharacterBody3D else 0.0
	ctx["eclipse"] = clampf((Reg.gain_mul - 1.0) / 0.55, 0.0, 1.0)
	ctx["clock"] = Reg.clock
	ctx["foe"] = _nearest_foe(player)
	_regard_t -= TICK
	if _regard_t <= 0.0:
		_regard_t = 5.0
		var restored := (VillageState.data().restored as Dictionary).size()
		ctx["regard"] = clampf(float(restored) / 6.0, 0.0, 1.0)
		var moon := get_parent().get_parent().get_node_or_null("Moon") as DirectionalLight3D
		if moon != null:
			var dm := moon.global_basis.z
			ctx["moon_yaw"] = atan2(-dm.x, -dm.z)
	for f: Variant in _folk:
		if bool(ctx.alarm) and bool(f.held):
			continue
		var d: float = pp.distance_to((f as Node3D).global_position) if pp != Vector3.INF else 1e9
		var fd: Dictionary = f.data
		if f.awake:
			if d > float(fd.get("sleep", SLEEP_R)):
				f.set_awake(false)
		elif d < float(fd.get("wake", WAKE_R)) and not bool(f.held) and not _wake_q.has(f):
			_wake_q.append(f)
	Trades.stage_step(place_at, _folk, ctx)             # who has gone in comes out, who is far off is put to bed


## One person woken a frame (_process): a town's dozen woke on one tick as the wanderer rode in, each shown (its rig's
## nodes and meshes) and posed for the first time in that frame. A frame apart is unseen at 80 m.
var _wake_q: Array = []


func _wake_one() -> void:
	while not _wake_q.is_empty():
		var f: Variant = _wake_q.pop_front()
		if is_instance_valid(f) and not bool(f.awake) and not bool(f.held):
			f.set_awake(true)
			return


func _on_tide(active: bool) -> void:
	ctx["alarm"] = active
	if not active:
		_alarm_end = 6.0


## The tide has broken: everyone who ran for the door is back on their mark, and the day's games begin again.
func _end_alarm() -> void:
	ctx["alarm"] = false
	for f: Variant in _folk:
		var home: Vector2 = f.data.get("home", Vector2.ZERO)
		(f as Node3D).global_position = Vector3(home.x, _ground(home), home.y)
		f.spd = 0.0
		f.has_goal = false
		f.data["indoors"] = false
		f.hold(false)
	_game = {}


# --- the settlements' life (docs/world_aaa/settlements.md) -----------------------------------------------------------------

## Each settlement's places, once the world is up: Hearthward's from its walking nodes, each reach town's from its pieces (settle_sites.gd),
## the doors and the fire made real (a clear spot beside each; the fire the registry's nearest lit one).
func _makesites() -> void:
	var h: Dictionary = Sites.hearthward()
	sites["h"] = _ground_site(h)
	for host: Node in get_tree().get_nodes_in_group(&"world_poi"):
		var h3 := host as Node3D
		if h3 == null or not String(h3.name).begins_with("Town_"):
			continue
		var cm: Variant = h3.get_meta("centre", null)
		var c3: Vector3 = cm if cm is Vector3 else h3.global_position
		var c := Vector2(c3.x, c3.z)
		var tid := String(h3.name).substr(5)
		var st: Dictionary = Sites.town(tid, c)
		var fire3 := Reg.nearest_fire(Vector3(c.x, 1.0, c.y), float(st.r))
		if fire3 != Vector3.INF:
			st["fire"] = Vector2(fire3.x, fire3.z)
		sites[tid] = _ground_site(st)


func _ground_site(st: Dictionary) -> Dictionary:
	var doors: Array[Vector2] = []
	for dv: Vector2 in st.doors:
		var p := site_pos(dv)
		if p != Vector2.INF:
			doors.append(p)
	st["doors"] = doors
	if (st.inn as Vector2) != Vector2.INF:
		st["inn"] = site_pos(st.inn)
	return st


func _bind_site(a: Variant) -> void:
	var s: Dictionary = sites.get(String(a.data.get("group", "h")), {})
	if s.is_empty():
		return
	var home: Vector2 = a.data.get("home", Vector2.ZERO)
	var best := Vector2.INF
	for dv: Vector2 in s.doors:
		if best == Vector2.INF or dv.distance_squared_to(home) < best.distance_squared_to(home):
			best = dv
	if best != Vector2.INF:
		a.data["door"] = best
	a.data["inn"] = s.inn
	a.data["fire"] = s.fire
	a.data["seat_r"] = s.seat_r


## A clear standing place at or near `p` (a 0.5 m, 1.8 m capsule touches nothing solid), or Vector2.INF.
func site_pos(p: Vector2) -> Vector2:
	if p == Vector2.INF:
		return Vector2.INF
	return _free_spot(p, 0.0, 0.0)


## Is the straight walk from `a` to `b` free of walls (a ray at chest height touches nothing solid)?
func clear_line(a: Vector2, b: Vector2) -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var y := maxf(_ground(a), _ground(b)) + 1.1
	var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Layers.WORLD | Layers.PROPS)
	return world.direct_space_state.intersect_ray(q).is_empty()


## A loop through `pts` where every leg (and the leg home) is clear, at most five points.
func route(pts: Array) -> Array:
	var out: Array = []
	for pv: Variant in pts:
		if out.size() >= 5:
			break
		var q := site_pos(pv as Vector2)
		if q == Vector2.INF:
			continue
		if out.is_empty() or (q.distance_to(out[out.size() - 1] as Vector2) > 2.0 and clear_line(out[out.size() - 1] as Vector2, q)):
			out.append(q)
	while out.size() >= 2 and not clear_line(out[out.size() - 1] as Vector2, out[0] as Vector2):
		out.pop_back()
	return out


func _crowd_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var base := {}
	for d: Dictionary in _defs:
		base[String(d.role)] = d
		base[String(d.id)] = d
	var k := 0
	for g: String in sites:
		out.append_array(Crowd.defs(site_pos, clear_line, route, sites[g] as Dictionary, base, k))
		k += 1
	return out


func ground_at(p: Vector2) -> float:
	return _ground(p)


## Put a person down at `at` on the ground there (they come out of a door).
func place_at(f: Variant, at: Vector2) -> void:
	var gy := _ground(at)
	(f as Node3D).global_position = Vector3(at.x, gy, at.y)
	f.gy = gy
	f.spd = 0.0
	f.has_goal = false


func _kids_playing() -> bool:
	for k: Variant in _kids:
		if bool(k.held) or bool(k.data.get("indoors", false)) or bool(k.data.get("away", false)) or int(k.data.get("shift", Clock.WORK)) != Clock.WORK:
			return false
	return true


func _nearest_foe(player: Node3D) -> Vector3:
	if player == null:
		return Vector3.INF
	var best := 45.0 * 45.0
	var at := Vector3.INF
	for n: Node3D in FoeIndex.around(get_tree(), player.global_position, 45.0):
		var d2 := n.global_position.distance_squared_to(player.global_position)
		if d2 < best:
			best = d2
			at = n.global_position
	return at


## A boss has fallen: the settlements come out to their fires, and cheer.
func _on_boss_slain(_id: String) -> void:
	Clock.cheer(75.0)


## A trader's stall: a counter with goods, and an awning over it (placeholder shapes until the stall's Blender model; docs/world_aaa/settlements.md).
func _stall(at: Vector2, face: float) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.95
	var gy := _ground(p)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 0.86, 0.55)
	body.mesh = bm
	body.material_override = log_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.visibility_range_end = 60.0
	add_child(body)
	body.global_position = Vector3(p.x, gy + 0.43, p.y)
	body.rotation.y = face
	_props.append(body)
	var awn := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.9, 1.2)
	awn.mesh = qm
	awn.material_override = net_material()
	awn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	awn.visibility_range_end = 60.0
	add_child(awn)
	awn.global_position = Vector3(p.x - fwd.x * 0.1, gy + 2.15, p.y - fwd.y * 0.1)
	awn.rotation = Vector3(-0.9, face, 0.0)
	_props.append(awn)


## The washer's tub at the well.
func _tub(at: Vector2, face: float) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.7
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.38
	c.bottom_radius = 0.32
	c.height = 0.34
	c.radial_segments = 10
	c.rings = 1
	m.mesh = c
	m.material_override = log_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 50.0
	add_child(m)
	m.global_position = Vector3(p.x, _ground(p) + 0.17, p.y)
	_props.append(m)
