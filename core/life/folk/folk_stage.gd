extends Node3D
## THE FOLK (r-round "villager acts"): the ambient people of Hearthward the village's own cast does not cover, kept by one node.
## Built once (progressively, a frame apart, once the Realm is up), then only woken and slept by distance: a sweeper, a fiddler,
## a dancer, a porter, a water-bearer, three children (tag, hide and seek), a watchman, a mourner, a net-mender, two talkers on logs.
## They answer the night: a wave at the wanderer (readier the better the village regards him), a nod to a passer-by, a look up at
## the eclipse, a run for the Keg when the Gloom tide rises.
## (30 Nov) What changed with the audit (docs: audit 03):
##   the Living Night setting off (Settings.night_life) thins the crowd and wakes people nearer (THIN_WAKE): cost, not content (NPC-5);
##   the folk have bodies (folk_actor.gd: a capsule on PROPS): the wanderer and the horse no longer walk through them (NPC-2);
##   a fight or a spell near them is a fright (`ctx.fright`: a blow, a cast, the wanderer hurt, a kill), answered as a foe is:
##     hush and look within FRIGHT_HUSH, the timid run in within FRIGHT_SHELTER (folk_trades.gd), as the dogs and the birds do (NPC-9);
##   the rain is settle_clock.gd's one rule (`ctx.rain`), the race at the Hearthward rail draws watchers (`ctx.race`);
##   the stalls, the smithies and the logs are the valley's own models (art/models/props: market_stall_a/b/c, works_smithy,
##     camp_log), the smith's forge has a hearth and a fire you can see, banked when he sleeps, and its registry row with it
##     (NPC-6/NPC-7: pillar 2, no glow from nothing); a stall-keeper sells (trade_spot.gd, village_shop.gd stall_*);
##   the towns' folk are dressed for their town (settle_crowd.gd `dress`, roles by the town's own number), nobody is anyone's twin (NPC-3);
##   at the tide's end people come out of the doors they went in by, out of view, not set back on their marks in plain sight (NPC-11);
##   a town seen from the road has its lanterns: each lantern-bearer is a warm point past the rigs' fade (wayfarer_lamp.gdshader) (NPC-15);
## Cost: nothing runs for a person beyond SLEEP_R metres; awake, each person poses at the villagers' distance rates and eases
## Cost: nothing runs for a person beyond SLEEP_R metres; awake, each person poses at the villagers' distance rates and eases between
## poses (folk_actor.gd), no allocation per frame; rigs are never built mid-play after the first seconds. Load by path (no class_name).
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
const Shelter := preload("res://core/weather/shelter.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")      ## the modelled props' meshes and materials (art/models/props)
const LifeKit := preload("res://core/life/wildlife/life_kit.gd")        ## (the far lanterns' quad)

const WAKE_R := 80.0
const SLEEP_R := 100.0
const THIN_WAKE := 55.0                   ## with the Living Night off, people wake this near (and every other crowd person stays in)
const TICK := 0.4
const FRIGHT_MS := 3000                   ## a blow, a cast, a hurt or a kill frightens for this long
const STALLS := ["market_stall_a", "market_stall_b", "market_stall_c"]

const SKIN_A := Color(0.86, 0.65, 0.49)
const SKIN_B := Color(0.78, 0.58, 0.42)
const SKIN_C := Color(0.6, 0.43, 0.32)

var ctx := {"player": Vector3.INF, "eclipse": 0.0, "regard": 0.0, "alarm": false, "folk": [], "moon_yaw": 0.0}
var _defs: Array[Dictionary] = []
var _folk: Array[Node3D] = []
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
var _stock: Node3D                            ## the pens' animals (settle_stock.gd)
var _by_id := {}
var _forges: Array = []                       ## [smith actor, registry key, flame Node3D]: the forge is lit while its smith works
var _far: MultiMeshInstance3D                 ## the lantern-bearers' far lanterns
var _far_who: Array = []
var _race_on := false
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
	# a fight near them is a fright (30 Nov, NPC-9): the blow's place, the wanderer's for a cast or a hurt, the fallen's for a kill
	Events.combat_damage.connect(func(_t: Node, _a: float, _c: bool, _s: StringName, at: Vector3) -> void: _fright(at))
	Events.skill_cast.connect(func(_id: StringName) -> void: _fright(ctx.get("player", Vector3.INF)))
	Events.player_hurt.connect(func(_a: float, _f: Vector3) -> void: _fright(ctx.get("player", Vector3.INF)))
	Events.enemy_killed.connect(func(e: Node) -> void:
		if is_instance_valid(e) and e is Node3D:
			_fright((e as Node3D).global_position))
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
	_build_step(delta)


func _build_step(delta: float) -> void:
	if _built >= _defs.size():
		if not bool(ctx.get("ready", false)):
			_far_lamps()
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
	var at := _off_walk(d.at as Vector2, float(d.face), String(d.role) == "trader")
	d["at"] = at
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
		a.data["lamp_nodes"] = d.get("lamp_nodes", [])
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
			_stall(a, at, float(d.face))
		"washer":
			_tub(at, float(d.face))
		"woodcutter":
			_block(at, float(d.face))
		"smith":
			_anvil(a, at, float(d.face), String(d.get("group", "h")))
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
	# what he has split, stacked beside him (the yards' modelled firewood: 30 Nov, the block stood alone on the grass)
	var side := Vector2(-fwd.y, fwd.x)
	_place_parts(SiteProps.parts("firewood"), at + side * 1.3 + fwd * 0.4, face + 0.3, 60.0)


## The smith's forge (30 Nov, NPC-6/NPC-7): the works' modelled anvil on its block in front of him, crosswise, and the stone
## hearth at his back (or beside him, where his back is a wall: the first of the places whose ground a 0.7 m body touches
## nothing solid on; art/models/props/works_smithy.glb, its two parts placed apart), a coal bed and the brazier's flame cards
## on the hearth, sparks rising. He turns to it to heat the iron (folk_more.gd). Its registry row (the far card, the ground pool, a lent light) stands on that fire and goes out with
## it: the forge is banked while the smith is away from it (the gather, sleep, the tide: _forge_step). It was a box on a log
## and a glow from nothing, lit all night.
func _anvil(a: Variant, at: Vector2, face: float, group: String) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var p := at + fwd * 0.62
	var side := Vector2(-fwd.y, fwd.x)
	var hearth := at + fwd * 2.0
	var world := get_world_3d()
	if world != null:
		var shape := CapsuleShape3D.new()
		shape.radius = 0.7
		shape.height = 1.6
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.collision_mask = Layers.WORLD | Layers.PROPS
		for c: Vector2 in [at - fwd * 1.5, at + side * 1.6, at - side * 1.6, at + fwd * 2.0]:
			if _clear(world.direct_space_state, q, c):
				hearth = c
				break
	a.data["hearth"] = hearth
	var anvil_parts: Array = []
	var hearth_parts: Array = []
	for pd: Dictionary in SiteProps.parts("works_smithy"):
		var mesh: Mesh = pd.mesh
		(hearth_parts if mesh.get_aabb().size.x > 1.1 else anvil_parts).append(pd)      # (the hearth is the 1.4 m part: works_smithy's own split)
	var to_h := hearth - at
	var hy_yaw := atan2(-to_h.x, -to_h.y)                             # (the hearth's +z front toward the smith)
	_place_parts(anvil_parts, p, face, 60.0)
	_place_parts(hearth_parts, hearth, hy_yaw, 70.0)
	_solid(hearth, hy_yaw, Vector3(1.4, 1.0, 1.1))
	_solid(p, face, Vector3(0.7, 0.85, 0.5))
	var hy := _ground(hearth)
	var fire := _forge_fire(Vector3(hearth.x, hy + 1.0, hearth.y))
	var key := "forge_%s_%s" % [group, str(hash(at))]
	Reg.put(key, Vector3(hearth.x, hy + 1.2, hearth.y), Reg.Kind.FIRE, 0.9, hy, false, true)
	_forges.append([a, key, fire])


## A modelled prop's parts (SiteProps.parts: one mesh and its kit material each) stood at `at`, turned `yaw`, on the ground.
func _place_parts(parts: Array, at: Vector2, yaw: float, far: float) -> void:
	var gy := _ground(at)
	for pd: Dictionary in parts:
		var m := MeshInstance3D.new()
		m.mesh = pd.mesh
		if pd.get("mat") != null:
			m.material_override = pd.mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = far
		add_child(m)
		m.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, gy, at.y))
		_props.append(m)


## A plain box the wanderer and the horse cannot walk through (a stall's counter, a hearth, an anvil): Layers.PROPS, as the
## villagers' and the folk's own bodies are. `size` in the prop's frame, its foot on the ground, `z` its centre's depth.
func _solid(at: Vector2, yaw: float, size: Vector3, z := 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.PROPS
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	add_child(b)
	var basis := Basis(Vector3.UP, yaw)
	b.global_transform = Transform3D(basis, Vector3(at.x, _ground(at) + size.y * 0.5, at.y) + basis * Vector3(0.0, 0.0, z))


## The forge's fire on the hearth's top: a coal bed, two crossed cards of the brazier's own flame, rising sparks. Its node is
## shown while the forge is worked (_forge_step).
func _forge_fire(top: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "ForgeFire"
	add_child(root)
	root.global_position = top
	var coal := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.7, 0.04, 0.5)
	coal.mesh = cb
	coal.material_override = coal_material()
	coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coal.visibility_range_end = 90.0
	root.add_child(coal)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.6, 0.7)
	qm.material = flame_material()
	for i in 2:
		var f := MeshInstance3D.new()
		f.mesh = qm
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visibility_range_end = 90.0
		f.position = Vector3(0.0, 0.33, 0.0)
		f.rotation.y = float(i) * PI * 0.5 + 0.35
		root.add_child(f)
	var em := Vfx.emitter(Color(1.0, 0.5, 0.14), {"count": 6, "life": 1.6, "speed": Vector2(0.3, 0.7), "size": 0.03, "gravity": -0.4, "radius": 0.18, "additive": true, "spread": 20.0})
	if em != null:
		em.name = "Sparks"
		em.visibility_range_end = 60.0
		root.add_child(em)
		em.position = Vector3(0.0, 0.3, 0.0)
		em.emitting = true
	return root


static var _coal_m: StandardMaterial3D
static var _flame_m: ShaderMaterial


## The forge's coal bed: dark iron-red with an ember glow (a cottage hearth's coals: cottage_hearth.gd).
static func coal_material() -> StandardMaterial3D:
	if _coal_m == null:
		_coal_m = StandardMaterial3D.new()
		_coal_m.albedo_color = Color(0.2, 0.05, 0.02)
		_coal_m.emission_enabled = true
		_coal_m.emission = Color(1.0, 0.32, 0.07)
		_coal_m.emission_energy_multiplier = 1.0
	return _coal_m


## The forge's flame: the brazier's own flame shader (world/brazier_flame.gdshader), a little quieter.
static func flame_material() -> Material:
	if _flame_m == null:
		_flame_m = ShaderMaterial.new()
		_flame_m.shader = load("res://world/brazier_flame.gdshader") as Shader
		_flame_m.set_shader_parameter(&"intensity", 0.75)
	return _flame_m


## Each forge burns while its smith is at it (working, here, not fled or gone in) and is banked otherwise: the fire's node and
## its registry row together. On the stage's tick.
func _forge_step() -> void:
	for fg: Array in _forges:
		var a: Variant = fg[0]
		var on := is_instance_valid(a) and not bool(a.held) and int(a.data.get("shift", Clock.WORK)) == Clock.WORK and not bool(a.data.get("away", false))
		var fire: Node3D = fg[2]
		if is_instance_valid(fire) and fire.visible != on:
			fire.visible = on
			var em := fire.get_node_or_null("Sparks") as GPUParticles3D
			if em != null:
				em.emitting = on
			Reg.set_on(String(fg[1]), on)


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
		var cm: Variant = h3.get_meta("centre") if h3.has_meta("centre") else null
		var c3: Vector3 = cm if cm is Vector3 else h3.global_position
		var c := Vector2(c3.x, c3.z)
		var tid := String(h3.name).substr(5)
		# (30 Nov, NPC-3) the town's own number (settle_crowd.gd ORDER), not a string hash: by Godot's String.hash reedholm and
		# fallowmere both came out 2, so their folk were the same people, faces included
		var variant := (Crowd.index(tid) - 1) % 3
		var roles: Array = ["sweeper", "fiddler", "talk_a"]
		if variant != 1:
			roles.append("netmender")
		if variant != 2:
			roles.append("woodcutter")
		if variant != 0:
			roles.append("smith")
		var lamp_at: Array = []
		var lamp_nodes: Array = []                   # (the lamps themselves: he trims the lit ones and only looks at the dark)
		for ln: Node in get_tree().get_nodes_in_group(&"lamp"):
			var l3 := ln as Node3D
			if l3 != null and lamp_at.size() < 4 and Vector2(l3.global_position.x - c.x, l3.global_position.z - c.y).length() < 30.0:
				lamp_at.append(Vector2(l3.global_position.x, l3.global_position.z))
				lamp_nodes.append(l3)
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
			var look: Dictionary = Crowd.dress(proto.look as Dictionary, tid)       # the town's own cloth, hats and hair, its own faces
			var d2 := {"id": "%s_%s" % [tid, role], "role": role, "at": spot, "face": float(proto.face), "look": look, "group": tid, "log": role == "talk_a"}
			if role == "lamplighter":
				d2["lamps"] = lamp_at
				d2["lamp_nodes"] = lamp_nodes
				var ls := _free_spot(lamp_at[0], 1.2, 0.0)                # (by his first lamp, on clear ground: it was a fixed 1.2 m)
				if ls != Vector2.INF:
					d2["at"] = ls
			if role == "sweeper":
				d2["face"] = _sweep_face(spot)
			out.append(d2)
			if role == "talk_a":
				var pb: Dictionary = base["talk_b"]
				var look_b: Dictionary = Crowd.dress(pb.look as Dictionary, tid)
				out.append({"id": "%s_talk_b" % tid, "role": "talk_b", "at": spot + Vector2(0.0, want), "face": 0.0, "look": look_b, "group": tid, "log": true})
	return out


## A town sweeper's facing: out from the nearest house door within 6 m, sweeping its step into the street (30 Nov, B2: every
## sweeper faced world south, whatever stood behind her); else south as before.
func _sweep_face(at: Vector2) -> float:
	var best := Vector2.INF
	for s: Dictionary in sites.values():
		for dv: Vector2 in s.get("doors", []):
			if dv.distance_to(at) < 6.0 and (best == Vector2.INF or dv.distance_to(at) < best.distance_to(at)):
				best = dv
	if best == Vector2.INF:
		return PI
	var out := at - best
	return atan2(-out.x, -out.y) if out.length() > 0.1 else PI


## A free standing place near `c`: spiralling out from `start` metres, the first spot where a 0.5 m, 1.8 m capsule touches nothing solid (and, for a pair, so does
## the spot `pair` metres along +z). Vector2.INF if none within 18 m.
func _free_spot(c: Vector2, start: float, pair: float) -> Vector2:
	var world := get_world_3d()
	if world == null:
		return Vector2.INF
	var space := world.direct_space_state
	var q := _body_q()
	var r := start
	while r < 18.0:
		for k in 12:
			var a := TAU * float(k) / 12.0 + r
			var p := c + Vector2(cos(a), sin(a)) * r
			if _clear(space, q, p) and (pair <= 0.0 or _clear(space, q, p + Vector2(0.0, pair))):
				return p
		r += 1.5
	return Vector2.INF


static func _body_q() -> PhysicsShapeQueryParameters3D:          # a standing person: 0.5 m by 1.8 m, on WORLD and PROPS
	var shape := CapsuleShape3D.new()                                 # (radius 0.5 is the default)
	shape.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD | Layers.PROPS
	return q


func _clear(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, p: Vector2, face := 0.0, stall := false) -> bool:
	if _walk_gap(p, face, stall) < WALK_OFF:                         # (W1: folk stood on the walks, the villagers walked through them)
		return false
	var gy := _ground(p)       # (1 Dec, tour C 180/229: the netmender knelt on Lastlight inn's roof) over 2.5 m above the land: a roof
	q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, gy + 1.0, p.y))
	return gy - preload("res://core/world/realm/realm_land.gd").height_at(p.x, p.y) <= 2.5 and space.intersect_shape(q, 1).is_empty()


const Yards := preload("res://core/world/realm/settlement_yards.gd")   ## its _town_walk_dist: every villagers' walk
const WALK_OFF := 0.9                ## a person stands no nearer than this to a villagers' walk (_clear, _off_walk)
func _off_walk(p: Vector2, face := 0.0, stall := false) -> Vector2:   # `p` moved the least way (to 4 m) to a clear spot off every walk (W1)
	if _walk_gap(p, face, stall) >= WALK_OFF:
		return p
	var space := get_world_3d().direct_space_state                   # (built from _build_step, in the tree)
	var body := _body_q()
	for r: float in [0.4, 0.8, 1.2, 1.6, 2.0, 2.4, 3.2, 4.0]:
		for k in 12:
			var q := p + Vector2.from_angle(TAU * float(k) / 12.0) * r
			if _clear(space, body, q, face, stall):     # (off the walk, and not into a wall or a stall)
				return q
	return p


static func _walk_gap(p: Vector2, face: float, stall: bool) -> float:   # a trader's: his whole stall's (_stall: 3 m, both ends; W43)
	var d := Yards._town_walk_dist(p)
	var fwd := Vector2(-sin(face), -cos(face))
	for c: Vector2 in ([Vector2(-1.5, -0.5), Vector2(1.5, -0.5), Vector2(-1.5, 1.3), Vector2(1.5, 1.3)] if stall else []):
		d = minf(d, Yards._town_walk_dist(p + fwd.orthogonal() * c.x + fwd * c.y))
	return d


func _ground(at: Vector2) -> float:
	var world := get_world_3d()
	if world == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, 60.0, at.y), Vector3(at.x, -40.0, at.y), Layers.WORLD)
	var hit := world.direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


## A log to sit on, lying along x: the camps' modelled seat log (art/models/props/camp_log.glb, 1.46 m, its top 0.38 m up;
## 30 Nov: it was a bare cylinder).
func _log(at: Vector2) -> void:
	_place_parts(SiteProps.parts("camp_log"), at, 0.0, 70.0)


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
	ctx["rain"] = Reg.rain
	ctx["foe"] = _nearest_foe(player)
	if Time.get_ticks_msec() > int(ctx.get("fright_until", 0)):
		ctx["fright"] = Vector3.INF
	_race_step()
	_forge_step()
	_far_step()
	_regard_t -= TICK
	if _regard_t <= 0.0:
		_regard_t = 5.0
		var restored := (VillageState.data().restored as Dictionary).size()
		ctx["regard"] = clampf(float(restored) / 6.0, 0.0, 1.0)
		var moon := get_parent().get_parent().get_node_or_null("Moon") as DirectionalLight3D
		if moon != null:
			var dm := moon.global_basis.z
			ctx["moon_yaw"] = atan2(-dm.x, -dm.z)
	var thin := not Reg.enabled                   # the Living Night off: fewer people, nearer (NPC-5: it took everyone away)
	for f: Variant in _folk:
		if bool(ctx.alarm) and bool(f.held):
			continue
		var d: float = pp.distance_to((f as Node3D).global_position) if pp != Vector3.INF else 1e9
		var fd: Dictionary = f.data
		var wake: float = float(fd.get("wake", WAKE_R))
		var out := false
		if thin:
			wake = minf(wake, THIN_WAKE)
			out = fd.has("wake") and absi(hash(String(f.id))) % 2 == 1      # every other crowd person stays in
		if f.awake:
			if d > float(fd.get("sleep", SLEEP_R)) or out:
				f.set_awake(false)
		elif d < wake and not out and not bool(f.held) and not _wake_q.has(f):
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


## A town seen from the road shows its people's lanterns (30 Nov, NPC-15: the crowd wakes at 66 m and the rigs fade at 60, so a
## town from the road was windows and smoke and no one): each lantern-bearer is a warm point the road lanterns' shader draws only
## past the rig's fade (near 50..66 m) and out to 340 m. Placed on the stage's tick; a person indoors has none.
func _far_lamps() -> void:
	for f: Variant in _folk:
		if String(f.look.get("l", "")) == "lantern":
			_far_who.append(f)
	if _far_who.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = LifeKit.mesh("firefly")
	mm.instance_count = _far_who.size()
	var bb := RealmLayout.BOUNDS
	mm.custom_aabb = AABB(Vector3(bb.position.x, -80.0, bb.position.y), Vector3(bb.size.x, 320.0, bb.size.y))
	_far = MultiMeshInstance3D.new()
	_far.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # a live pool rewritten on the stage's tick (interp_audit)
	_far.name = "FarLanterns"
	_far.set_meta(&"live_pool", true)
	_far.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://core/life/wayfarers/wayfarer_lamp.gdshader") as Shader
	mat.set_shader_parameter(&"near_start", 50.0)
	mat.set_shader_parameter(&"near_end", 66.0)
	_far.material_override = mat
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_far.add_to_group(Groups.CULL_SKIP)
	_far.set_meta("chunked", true)
	add_child(_far)
	_far_step()


func _far_step() -> void:
	if _far == null:
		return
	var mm := _far.multimesh
	for i in _far_who.size():
		var f: Variant = _far_who[i]
		var p: Vector3 = (f as Node3D).global_position
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0))
		mm.set_instance_custom_data(i, Color(0.0 if bool(f.held) else 1.0, float(i) * 1.7, 1.0 if float(f.spd) > 0.2 else 0.0, 0.0))


## The tide has broken: whoever ran in comes out of the door they went in by and walks back to their work (their routine's
## `away`: folk_trades.gd); one who is out of view, or far, is simply back on their mark. (30 Nov, NPC-11: everyone, the
## sleepers too, appeared on their marks at once, in view.) The day's games begin again.
func _end_alarm() -> void:
	ctx["alarm"] = false
	var cam := get_viewport().get_camera_3d()
	for f: Variant in _folk:
		var home: Vector2 = f.data.get("home", Vector2.ZERO)
		var door: Vector2 = Roles.node_pos("keg_in", Vector2(17.6, 23.6)) if String(f.data.get("group", "h")) == "h" else f.data.get("door", home)
		var seen := cam != null and cam.global_position.distance_to((f as Node3D).global_position) < 70.0 and cam.is_position_in_frustum(Vector3(home.x, _ground(home) + 1.0, home.y))
		if bool(f.held) and not bool(f.data.get("indoors", false)):
			# fled in for the tide: out at the door, and back to work on foot if anyone could see them appear at their mark
			place_at(f, door if seen else home)
			f.data["away"] = seen
			f.hold(false)
		elif not bool(f.held):
			f.spd = 0.0
			f.has_goal = false
		# (one who is indoors for the night or the rain stays in: stage_step lets them out when their reason goes)
	_game = {}


# --- the settlements' life (docs/world_aaa/settlements.md) -----------------------------------------------------------------

## Each settlement's places, once the world is up: Hearthward's from its walking nodes, each reach town's from its pieces (settle_sites.gd),
## the doors and the fire made real (a clear spot beside each; the fire the registry's nearest lit one).
func _makesites() -> void:
	var h: Dictionary = Sites.hearthward()
	sites["h"] = _ground_site(h)
	var wf: Dictionary = Sites.weirford()               # (30 Nov, B3: Weirford had no site and so no nameless people)
	if not wf.is_empty():
		var wfire := Reg.nearest_fire(Vector3((wf.c as Vector2).x, 1.0, (wf.c as Vector2).y), 34.0)
		if wfire != Vector3.INF:
			wf["fire"] = Vector2(wfire.x, wfire.z)
		sites["weirford"] = _ground_site(wf)
	for host: Node in get_tree().get_nodes_in_group(&"world_poi"):
		var h3 := host as Node3D
		if h3 == null or not String(h3.name).begins_with("Town_"):
			continue
		var cm: Variant = h3.get_meta("centre") if h3.has_meta("centre") else null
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


## A blow, a cast, a hurt or a kill at `at`: the folk near it are frightened for FRIGHT_MS (folk_trades.gd _foe_state reads it
## as a foe: hush and look, the timid run in).
func _fright(at: Variant) -> void:
	if at is Vector3 and at != Vector3.INF:
		ctx["fright"] = at
		ctx["fright_until"] = Time.get_ticks_msec() + FRIGHT_MS


## The Hearthward race (horse_race.gd `line_at`): up to eight of Hearthward's folk who are out and at work come to stand behind the
## line in a crescent and watch, and cheer the finish (`cheer_until`); when it is over they walk back (30 Nov, B1.3: the herald told
## of the Keg emptying onto the green while nobody came). Chosen once at the start, nearest the line first.
func _race_step() -> void:
	var at: Vector3 = HorseRace.line_at
	var on := at != Vector3.INF
	ctx["race_cheer"] = Time.get_ticks_msec() < HorseRace.cheer_until
	if on == _race_on:
		return
	_race_on = on
	for f: Variant in _folk:
		if f.data.has("race_at"):
			f.data.erase("race_at")
			f.data["away"] = true                        # back to their post on foot (folk_trades.gd routine)
	if not on:
		return
	var yaw := HorseRace.line_yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var line := Vector2(at.x, at.z)
	var cand: Array = []
	for f: Variant in _folk:
		var fd: Dictionary = f.data
		if String(fd.get("group", "")) != "h" or bool(f.held) or bool(fd.get("indoors", false)) or String(f.role) in ["mourner", "netmender", "priest", "drunk", "watchman", "fiddler", "dancer"]:
			continue
		var d := Vector2((f as Node3D).global_position.x, (f as Node3D).global_position.z).distance_to(line)
		if d < 120.0:
			cand.append([d, f])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for i in mini(cand.size(), 8):
		var f2: Variant = cand[i][1]
		var u := (float(i) - 3.5) / 3.5                   # -1 .. 1 across the crescent
		f2.data["race_at"] = line - fwd * (7.0 + 1.6 * absf(u)) + side * (u * 7.0) + Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
		f2.data["race_face"] = yaw


## A boss has fallen: the settlements come out to their fires, and cheer.
func _on_boss_slain(_id: String) -> void:
	Clock.cheer(75.0)


## A trader's stall (30 Nov, NPC-6/NPC-7): the square's modelled stall (art/models/props/market_stall_a/b/c.glb, made by
## tools/blender/props_market.py: posts, a plank back, a counter, a striped cloth awning, goods; its front on +z), set round the
## trader so he stands behind the counter facing the street; bodies for the counter, back and awning (Shelter); and he sells
## (trade_spot.gd: village_shop.gd stall_<settlement>_<n>). It was a bark-textured box under the net-mender's net.
func _stall(a: Variant, at: Vector2, face: float) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	var yaw := face + PI                                              # the model's +z front along the trader's facing
	var o := at + fwd * 0.38                                          # he stands between the back (z -0.86) and the counter (z 0.09)
	var sid := String(a.data.get("group", "h"))
	var n := int(a.data.get("stall", 0))
	_place_parts(SiteProps.parts(String(STALLS[absi(hash(sid)) % STALLS.size()])), o, yaw, 70.0)
	Shelter.stall_bodies(self, [global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, yaw), Vector3(o.x, _ground(o), o.y))])   # counter, back, awning (1 Dec: the rain's shelter finds the cloth)
	var spot: Node3D = (load("res://core/life/folk/trade_spot.gd") as GDScript).new()
	spot.name = "Trade"
	spot.set("who", "stall_%s_%d" % [sid, n])
	spot.set("npc", a)
	(a as Node3D).add_child(spot)
	spot.position = Vector3(0.0, 1.0, -0.9)                           # (over the counter, the side the wanderer comes to)
	a.data["trade"] = spot


## The washer's trough at the well (the yards' modelled trough, water and all: art/models/props/trough.glb, 1.3 m long; it was
## a bare cylinder), crosswise before her knees.
func _tub(at: Vector2, face: float) -> void:
	var fwd := Vector2(-sin(face), -cos(face))
	_place_parts(SiteProps.parts("trough"), at + fwd * 0.6, face, 50.0)
