extends Node
## The Realm answers the wanderer (Luke, 24 Nov: "grass and bushes that bend as you pass, footprints and trails in mud, snow and
## ash, water that ripples where you wade, cloth and banners in the wind"). One coordinator, camera-local and pooled:
##   pushers   the wanderer (or the horse he rides), other horses and the nearest foes: up to 16 "slots" kept near the camera.
##   grass     each slot stamps the trample field (trample_sim.gd) every frame with the segment it moved along; the grass and
##             bush shaders read it and lean away, then spring back (docs/world_aaa/reactive_world.md).
##   prints    a slot that has walked a stride lays a footprint or hoofprint in the ground under it (footprints.gd) and, at
##             speed, kicks up dust, ash, salt or mud spray. A roll and a slide tear a furrow, a leap's landing and a hard blow
##             throw up what the ground there is made of and leave it bruised (24 Dec).
##   water     a slot wading or landing in water adds rings (ripples.gd) and a splash; the Hollow Fen's water shader reads them.
##   wind      reads the weather agent's `wind_dir` global into Sway.wind_yaw, so flags stream downwind (cloth shaders read the
##             globals wind_dir / wind_strength themselves).
## Cost: a few array writes a frame per slot (no allocation but a 3 Hz refresh of the slot list), one 96/128 px ping-pong pass,
## two 128-quad pools. Tiers: ReactiveQuality. `--no-reactive` leaves it all out. Load by path (no class_name); world/main.gd attaches.

const RL := preload("res://core/world/realm/realm_land.gd")
const TrampleScript := preload("res://core/world/reactive/trample_sim.gd")
const FootprintsScript := preload("res://core/world/reactive/footprints.gd")
const WonderKit := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const RipplesScript := preload("res://core/world/reactive/ripples.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const AirPush := preload("res://core/weather/air_push.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const GroundMarks := preload("res://core/world/realm/wonders/r39/ground_marks.gd")
const Blows := preload("res://core/world/reactive/blows.gd")

const MAXN := 16
enum { PLAYER, HORSE, FOE }
const RADIUS := [1.25, 1.9, 1.0]               ## m: how far a pusher's push reaches
const LEAN := [0.9, 1.0, 0.8]                  ## how hard (1 = a full lean)
const FLATTEN := [0.45, 0.8, 0.4]              ## how much it treads the grass down
const TRAIL := [1.0, 1.0, 0.8]                 ## how deep a trail it presses into snow, ash and mud (the trample field's A)
const REFRESH := 0.33                          ## s between looks for who is near
const WIND_EVERY := 0.1

var sim: TrampleScript
var prints: FootprintsScript
var rings: RipplesScript
var attached := 0                              ## tests

var _t := 0.0
var _refresh := 0.0
var _wind_t := 0.0
var _node: Array[Node3D] = []
var _kind := PackedByteArray()
var _last := PackedVector3Array()
var _acc := PackedFloat32Array()               ## metres walked since the last print
var _spd := PackedFloat32Array()
var _rt := PackedFloat32Array()                ## s to this slot's next wading ring
var _pool_y := NAN                             ## the pool under the land the wanderer stands in (WonderKit.pool_at), NAN in none
var _swim := PackedByteArray()                 ## 1 while in water
var _side := PackedByteArray()
var _peak := PackedFloat32Array()              ## m over the land at the top of the leap it is in
var _rolled := PackedByteArray([0])            ## 1 while the wanderer rolls or slides
var _torn := 0.0                               ## m rolled or slid since the last furrow
var _land := PackedByteArray()                 ## 1 on the land, 0 off it, 2 not looked at yet: kept while a slot stands still
var _n := 0
var _wet := 0.0
var _frost := 0.0
var _player: Node3D = null
var _air_last := Vector3.INF                   ## the primary pusher's last place (the air's own velocity, eased: AirPush)
var _air_vel := Vector3.ZERO
var _blow_seen := 0                            ## blows already answered with rings and spray (blows.gd)
var _blow_on := PackedByteArray([0, 0, 0])     ## 1 while a blow holds one of the last stamps


static func attach(root: Node) -> void:
	if root.has_meta(&"reactive_world") or "--no-reactive" in OS.get_cmdline_user_args():
		return
	root.set_meta(&"reactive_world", true)
	var d := (load("res://core/world/reactive/reactive_world.gd") as GDScript).new() as Node
	d.name = "ReactiveWorld"
	root.add_child(d)


func _ready() -> void:
	sim = TrampleScript.new()
	add_child(sim)
	prints = FootprintsScript.new()
	add_child(prints)
	rings = RipplesScript.new()
	for i in MAXN:
		_node.append(null)
	_kind.resize(MAXN)
	_last.resize(MAXN)
	_acc.resize(MAXN)
	_spd.resize(MAXN)
	_rt.resize(MAXN)
	_swim.resize(MAXN)
	_side.resize(MAXN)
	_land.resize(MAXN)
	_peak.resize(MAXN)
	attached += 1
	_blow_seen = Blows.count
	# each periodic clock starts at its own phase (TickPhase): never on the frame other systems tick
	_refresh = TickPhase.first(self, REFRESH)
	_wind_t = TickPhase.first(prints, WIND_EVERY)


func _exit_tree() -> void:
	if rings != null:
		rings.release()
	AirPush.reset()
	Blows.reset()
	RenderingServer.global_shader_parameter_set(&"air_body", Vector4(0.0, -500.0, 0.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"air_blast_k", 0.0)


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or dt <= 0.0:
		return
	_t += dt
	_refresh -= dt
	if _refresh <= 0.0:
		_refresh = TickPhase.next(_refresh, REFRESH)
		_look(cam.global_position)
	_wind_t -= dt
	if _wind_t <= 0.0:
		_wind_t = TickPhase.next(_wind_t, WIND_EVERY)
		_wind(WIND_EVERY)
	_slots(dt, cam.global_position)
	_blows(dt, cam.global_position)
	_air(dt)
	sim.tick(dt, Vector2(cam.global_position.x, cam.global_position.z))
	prints.step(dt)
	rings.step(dt)


# --- the air round the wanderer (core/weather/air_push.gd: the rain, snow and embers part round him) -------------------

func _air(dt: float) -> void:
	var nd: Node3D = _node[0] if _node.size() > 0 else null
	var on := nd != null and is_instance_valid(nd) and nd.is_inside_tree() and WxState.shelter < 0.5 and WxState.cover < 0.5
	if not on:
		_air_last = Vector3.INF
		_air_vel = Vector3.ZERO
		AirPush.step(dt, Vector3(0.0, -500.0, 0.0), Vector3.ZERO, false)
		return
	var p := nd.global_position
	if _air_last != Vector3.INF and p.distance_squared_to(_air_last) < 25.0:
		_air_vel = _air_vel.lerp((p - _air_last) / dt, minf(dt * 10.0, 1.0))
	else:
		_air_vel = Vector3.ZERO                # (a teleport or the first frame: no streak of wind across the map)
	_air_last = p
	AirPush.step(dt, p + Vector3(0.0, 1.3 if int(_kind[0]) == HORSE else 1.0, 0.0), _air_vel, true)


# --- who is near ------------------------------------------------------------------------------------

func _look(cp: Vector3) -> void:
	_wet = WxState.ground_wet            # (script-side: a global_shader_parameter_get waits on the render thread, a hitch each call)
	_frost = WxState.ground_frost
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var want: Array[Node3D] = []
	var kinds: Array[int] = []
	var primary: Node3D = _player
	var rid: Variant = _player.get(&"riding") if _player != null else null
	if rid is Node3D and is_instance_valid(rid):
		primary = rid as Node3D
	if primary != null:
		want.append(primary)
		kinds.append(HORSE if primary != _player else PLAYER)
	var r2 := ReactiveQuality.REACH * ReactiveQuality.REACH
	var near: Array = []                       # [d2, node, kind]
	for h in get_tree().get_nodes_in_group(&"horse"):
		if h != primary and h is Node3D and (h as Node3D).is_inside_tree():
			var d2 := _d2(h as Node3D, cp)
			if d2 < r2:
				near.append([d2, h, HORSE])
	for e in FoeIndex.around(get_tree(), cp, ReactiveQuality.REACH):
		if e.is_inside_tree():
			var d2 := _d2(e, cp)
			if d2 < r2:
				near.append([d2, e, FOE])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for a: Array in near:
		if want.size() >= MAXN:
			break
		want.append(a[1] as Node3D)
		kinds.append(int(a[2]))
	# keep each node's state when it stays (a stride half walked, a ring due); a new node starts fresh
	var o_node := _node.duplicate()
	var o_last := _last.duplicate()
	var o_acc := _acc.duplicate()
	var o_spd := _spd.duplicate()
	var o_rt := _rt.duplicate()
	var o_swim := _swim.duplicate()
	var o_side := _side.duplicate()
	var o_peak := _peak.duplicate()
	_n = want.size()
	for i in MAXN:
		if i >= _n:
			_node[i] = null
			sim.prm[i] = Vector4.ZERO
			continue
		var nd := want[i]
		_node[i] = nd
		_kind[i] = kinds[i]
		_land[i] = 2
		var j := o_node.find(nd)
		if j >= 0:
			_last[i] = o_last[j]
			_acc[i] = o_acc[j]
			_spd[i] = o_spd[j]
			_rt[i] = o_rt[j]
			_swim[i] = o_swim[j]
			_side[i] = o_side[j]
			_peak[i] = o_peak[j]
		else:
			_last[i] = nd.global_position
			_acc[i] = 0.0
			_spd[i] = 0.0
			_rt[i] = 0.0
			_swim[i] = 0
			_side[i] = 0
			_peak[i] = 0.0


func _d2(n: Node3D, cp: Vector3) -> float:
	var p := n.global_position
	return (p.x - cp.x) * (p.x - cp.x) + (p.z - cp.z) * (p.z - cp.z)


# --- every frame ------------------------------------------------------------------------------------

func _slots(dt: float, cp: Vector3) -> void:
	var stamp_n := ReactiveQuality.trample_stamps()
	var walk_n := ReactiveQuality.walkers()
	for i in MAXN:
		var nd := _node[i]
		if nd == null:
			continue
		if not is_instance_valid(nd) or not nd.is_inside_tree():
			_node[i] = null
			sim.prm[i] = Vector4.ZERO
			continue
		var k := int(_kind[i])
		var p := nd.global_position
		var last := _last[i]
		var on_land := _land[i] == 1
		var air := 0.0
		var spd := 0.0
		var d := 0.0
		var mx := 0.0
		var mz := 0.0
		var in_w := false
		var still := _land[i] != 2 and _swim[i] == 0 and p.distance_squared_to(last) < 1e-6
		if still:
			_spd[i] = lerpf(_spd[i], 0.0, minf(dt * 8.0, 1.0))      # (at rest, or between two physics ticks: the ground under it is what it was)
		else:
			air = p.y - RL.height_at(p.x, p.z)
			mx = p.x - last.x
			mz = p.z - last.z
			d = sqrt(mx * mx + mz * mz)
			if d > 5.0:
				d = 0.0
				last = p
				mx = 0.0
				mz = 0.0
			_last[i] = p
			spd = lerpf(_spd[i], d / dt, minf(dt * 8.0, 1.0))
			_spd[i] = spd
			in_w = RL.in_water(p.x, p.z) and p.y < RL.water_y_at(p.x, p.z) + 0.45
			if i == 0:
				_pool_y = WonderKit.pool_at(p) if air < -1.0 else NAN      # (under the land: a cistern's or a cave's own water)
				in_w = in_w or not is_nan(_pool_y)
			on_land = air > -2.5 and air < 0.9 and not in_w
			_land[i] = 1 if on_land else 0
			if air > 0.3:
				_peak[i] = maxf(_peak[i], air)
			elif air < 0.15 and _peak[i] > 0.0:
				if k != PLAYER and _peak[i] > 0.8 and on_land and i < walk_n:      # (the wanderer's own landing is a blow: player_locomotion.gd, _blow_ground)
					_landed(k, p, _peak[i])
				_peak[i] = 0.0
			if i == 0 and k == PLAYER:
				_tumble(p, last, d, on_land and air < 0.3)
		# grass
		var near_c := (p.x - cp.x) * (p.x - cp.x) + (p.z - cp.z) * (p.z - cp.z) < 28.0 * 28.0      # (past that the field is not read, and its torus would alias)
		if i < stamp_n and on_land and near_c:
			sim.seg[i] = Vector4(last.x, last.z, p.x, p.z)
			sim.prm[i] = Vector4(RADIUS[k], LEAN[k], FLATTEN[k], TRAIL[k])
		elif i < sim.prm.size():
			sim.prm[i] = Vector4.ZERO
		# prints
		if i < walk_n and on_land and air < 0.4 and air > -0.6 and d > 0.0:
			_acc[i] += d
			var stride := (1.05 + 0.07 * minf(spd, 8.0)) if k == PLAYER else ((1.5 + 0.07 * minf(spd, 10.0)) if k == HORSE else 1.1)
			if _acc[i] >= stride and spd > 0.5:
				_acc[i] = fmod(_acc[i], stride)
				_print(i, k, p, Vector2(mx, mz) / d, spd)
		# water
		if not still:
			_water(i, k, p, air, in_w, spd, dt)


## A horse or a foe comes down out of a leap `peak` m high.
func _landed(k: int, p: Vector3, peak: float) -> void:
	var hard := clampf((peak - 0.4) / 3.0, 0.15, 1.0)
	var big := 1.4 if k == HORSE else 1.0
	var g := prints.kick(p, Vector3.ZERO, hard, _wet, _frost)
	if hard > 0.4 and FootprintsScript.SOIL.has(g):
		prints.stain(FootprintsScript.Stain.BLOW, p, Vector3.ZERO, Vector2.ONE * (0.35 + 0.5 * hard) * big, FootprintsScript.SOIL[g], 0.4 + 0.4 * hard, 0.5)


## The wanderer rolls or slides from `last` to `p`: dust off the place he throws himself down, then a furrow every metre.
func _tumble(p: Vector3, last: Vector3, d: float, on_land: bool) -> void:
	var w := _player as Player
	var on := w != null and on_land and (w.is_rolling() or w.is_sliding())
	if not on:
		_rolled[0] = 0
		return
	var way := Vector3(p.x - last.x, 0.0, p.z - last.z)
	if d < 0.001:
		return
	way /= d
	var cg := FootprintsScript.cover_ground(WxState.underfoot)
	if _rolled[0] == 0:
		_rolled[0] = 1
		_torn = 0.35
		prints.kick(p, -way * 1.6, 0.25, _wet, _frost, cg)
	_torn += d
	if _torn < 1.0:
		return
	_torn = 0.0
	var g := prints.kick(p, -way * 0.8, 0.0, _wet, _frost, cg)
	if FootprintsScript.SOIL.has(g):
		prints.stain(FootprintsScript.Stain.SCUFF, p - way * 0.5, way, Vector2(0.3, 0.85), FootprintsScript.SOIL[g], 0.6 + 0.3 * _wet, 0.55)


func _print(i: int, k: int, p: Vector3, dir: Vector2, spd: float) -> void:
	var fwd := Vector3(dir.x, 0.0, dir.y)
	var right := fwd.cross(Vector3.UP)
	var yaw := atan2(-dir.x, -dir.y)
	_side[i] = 1 - _side[i]
	var s := float(_side[i])
	var g := 5
	# the weather's cover under the wanderer (or the horse he rides): snow, ash or mud take a print even over stone, and a puddle splashes
	var cg := FootprintsScript.cover_ground(WxState.underfoot) if i == 0 else -1
	# a puddle: the cover's water under him (its probe is read twice a second), or one of the puddles laid beside the ways
	# (W29, 30 Nov: those are meshes, the cover never saw them, and a short crossing fell between two probes)
	var laid := GroundMarks.puddle_at(Vector2(p.x, p.z)) if i == 0 else NAN
	if i == 0 and (WxState.underfoot == "puddle" or not is_nan(laid)):
		var wy := laid if not is_nan(laid) else RL.height_at(p.x, p.z) + 0.04
		rings.add(p.x + randf_range(-0.15, 0.15), p.z + randf_range(-0.15, 0.15), (0.03 + 0.006 * minf(spd, 8.0)) * (1.6 if k == HORSE else 1.0))
		prints.puff(Vector3(p.x, wy, p.z), 4, (0.22 + 0.03 * minf(spd, 8.0)) * (1.5 if k == HORSE else 1.0), 0.5)
	if k == HORSE:
		# a pair of hoofprints a stride, the diagonal pair: left fore with right hind
		var f := 0.38 * (1.0 if s > 0.5 else -1.0)
		prints.lay(p + right * 0.26 + fwd * f, yaw, 2, _wet, _frost, 1.1, cg)
		g = prints.lay(p - right * 0.26 - fwd * f, yaw, 2, _wet, _frost, 1.1, cg)
	else:
		var off := 0.12 * (1.0 if s > 0.5 else -1.0)
		g = prints.lay(p + right * off, yaw, 1 if s > 0.5 else 0, _wet, _frost, 1.0 if k == PLAYER else 1.15, cg)
	var fast := 4.2 if g == 1 else 3.0
	if k == FOE:
		fast += 1.0
	if spd > fast and g != 5:
		var pk: int = FootprintsScript.puff_for(g, _wet)
		if pk >= 0:
			prints.puff(p + Vector3(0, 0.08, 0), pk, (0.3 + 0.05 * minf(spd, 9.0)) * (1.4 if k == HORSE else 1.0), 0.8)


func _water(i: int, k: int, p: Vector3, air: float, in_w: bool, spd: float, dt: float) -> void:
	var was := _swim[i] == 1
	_swim[i] = 1 if in_w else 0
	if not in_w:
		return
	var wy := _pool_y if i == 0 and not is_nan(_pool_y) else RL.water_y_at(p.x, p.z)
	var big := 1.6 if k == HORSE else (0.85 if k == FOE else 1.0)
	if not was and (spd > 1.2 or air > 0.3):
		# going in: a plunge, rings and a spray
		rings.add(p.x, p.z, 0.075 * big)
		for j in 3:
			prints.puff(Vector3(p.x + randf_range(-0.3, 0.3), wy, p.z + randf_range(-0.3, 0.3)), 4, 0.32 * big, 0.55)
		_rt[i] = 0.3
		return
	_rt[i] -= dt
	if _rt[i] > 0.0:
		return
	if spd > 0.5:
		_rt[i] = clampf(0.5 - spd * 0.045, 0.16, 0.5)
		rings.add(p.x + randf_range(-0.25, 0.25), p.z + randf_range(-0.25, 0.25), (0.026 + 0.007 * minf(spd, 8.0)) * big)
		if spd > 3.0:
			prints.puff(Vector3(p.x, wy, p.z), 4, 0.26 * big, 0.5)
	else:
		_rt[i] = 1.4
		rings.add(p.x, p.z, 0.012 * big)          # standing: a breath of a ring


# --- hard blows (blows.gd) ----------------------------------------------------------------------------

## A blow's front runs out over the grass as a widening stamp (it takes one of the last three stamps from the farthest walkers for
## under half a second), presses the snow off the middle, and rings the water it lands on or beside.
func _blows(dt: float, cp: Vector3) -> void:
	for i in Blows.N:
		var slot := MAXN - 1 - i
		if Blows.age[i] >= Blows.LIFE:
			if _blow_on[i] == 1:
				_blow_on[i] = 0
				sim.prm[slot] = Vector4.ZERO          # (a walker that owns the stamp writes it again next frame)
			continue
		Blows.age[i] += dt
		var p := Blows.at[i]
		var near := (p.x - cp.x) * (p.x - cp.x) + (p.z - cp.z) * (p.z - cp.z) < 28.0 * 28.0
		var up := absf(p.y - RL.height_at(p.x, p.z))
		if not near or up > Blows.reach[i]:
			if _blow_on[i] == 1:
				_blow_on[i] = 0
				sim.prm[slot] = Vector4.ZERO
			continue
		var k := Blows.hard[i] * (1.0 - 0.6 * up / Blows.reach[i])
		sim.seg[slot] = Vector4(p.x, p.z, p.x, p.z)
		sim.prm[slot] = Vector4(minf(0.7 + Blows.SPEED * Blows.age[i], Blows.reach[i]), k, 0.6 * k, 0.75 * k)
		_blow_on[i] = 1
	if not Blows.drops.is_empty():
		for d in Blows.drops:                         # what flew into the water
			if (d.x - cp.x) * (d.x - cp.x) + (d.y - cp.z) * (d.y - cp.z) < ReactiveQuality.REACH * ReactiveQuality.REACH:
				rings.add(d.x, d.y, 0.03 + 0.05 * d.z)
				for j in 1 + roundi(3.0 * d.z):
					prints.puff(Vector3(d.x + randf_range(-0.15, 0.15), RL.water_y_at(d.x, d.y), d.y + randf_range(-0.15, 0.15)), 4, 0.24 + 0.22 * d.z, 0.55)
		Blows.drops.clear()
	if Blows.count == _blow_seen:
		return
	for n in mini(Blows.count - _blow_seen, Blows.N):
		var i := (Blows.count - 1 - n) % Blows.N
		if Blows.at[i].distance_squared_to(cp) < ReactiveQuality.REACH * ReactiveQuality.REACH:
			_blow_water(Blows.at[i], Blows.reach[i], Blows.hard[i])
			_blow_ground(Blows.at[i], Blows.reach[i], Blows.hard[i])
	_blow_seen = Blows.count


## The ground under a blow: what it is made of flies up, and where it is soft it stays bruised, with the soil thrown out round it.
func _blow_ground(p: Vector3, r: float, k: float) -> void:
	var h := RL.height_at(p.x, p.z)
	if absf(p.y - h) > 0.9 or RL.in_water(p.x, p.z):
		return
	var at := Vector3(p.x, h, p.z)
	var g := prints.kick(at, Vector3.ZERO, clampf(k * (0.4 + 0.1 * r), 0.1, 1.0), _wet, _frost)
	if FootprintsScript.SOIL.has(g):
		prints.stain(FootprintsScript.Stain.BLOW, at, Vector3.ZERO, Vector2.ONE * clampf(r * 0.38, 0.45, 2.4), FootprintsScript.SOIL[g], 0.35 + 0.5 * k, 0.7)


func _blow_water(p: Vector3, r: float, k: float) -> void:
	if RL.in_water(p.x, p.z):
		var wy := RL.water_y_at(p.x, p.z)
		if absf(p.y - wy) < r:
			rings.add(p.x, p.z, clampf(0.045 + 0.015 * r, 0.05, 0.12) * k)
			for j in 5:
				var a := TAU * (float(j) + randf()) / 5.0
				var d := r * randf_range(0.2, 0.6)
				prints.puff(Vector3(p.x + cos(a) * d, wy, p.z + sin(a) * d), 4, 0.42 * k, 0.6)
		return
	for j in 6:                                       # on the bank: the water it reaches takes small rings
		var a := TAU * float(j) / 6.0
		var x := p.x + cos(a) * r * 0.75
		var z := p.z + sin(a) * r * 0.75
		if RL.in_water(x, z) and absf(p.y - RL.water_y_at(x, z)) < r:
			rings.add(x, z, 0.035 * k)


# --- the wind ---------------------------------------------------------------------------------------

## The weather agent owns the wind (shader globals wind_dir, wind_strength, wind_gust, wind_turbulence, set from weather.gd).
## This only reads the eased direction (WxState.dir), to turn flags (Sway.wind_yaw).
func _wind(_dt: float) -> void:
	var d := WxState.dir                     # the eased wind the shader globals carry (weather_wind.gd)
	if d.length_squared() > 0.0001:
		d = d.normalized()
		Sway.wind_yaw = atan2(-d.y, d.x)       # (Sway eases a flag's turn: no snap when the wind veers)
