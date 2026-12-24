extends Node
## r36 roaming events (docs/critique/r36_plan.md, step 4): things that happen in the Realm on their
## own, near the wanderer but out of her sight, one at a time. Each has a map pin while it lasts and
## pays when it is seen through. Nothing runs while none is on (a 2 s check); an event lasts minutes.
##   procession  a file of hollowed walking a way toward the summit, singing; put them down
##   incursion   the dark leans on a lit brazier: hollowed gather at the edge of its light
##   tear        a rift stands open and lets crawling things through until six are put down, then closes
##   pilgrim     a living pilgrim knelt in the dark; reach her and she gets up and walks to the nearest haven (a fire, a
##               town's edge, a post: Wayfarers.havens) and is let go only out of the wanderer's view (30 Nov, NPC-11)
## Built by EnemySpawner with the watch (realm only). State: none (events are of the moment).

const VillagerScript := preload("res://core/life/village/villager.gd")
const ReachState := preload("res://core/world/night/reach_state.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const Director := preload("res://core/life/encounters/director.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const FIRST := 150.0             ## seconds before the first event of a night
const EVERY := Vector2(200.0, 360.0)
const NEAR := Vector2(35.0, 70.0)   ## how far from the wanderer an event starts
const LAST := 240.0              ## an event not seen through by then ends of itself
const KINDS := ["procession", "incursion", "tear", "pilgrim"]
const HAVEN_MAX := 140.0         ## a found pilgrim walks to a haven this near; none: 40 m on, away from the summit
const GONE_R := 45.0             ## a pilgrim out of frustum this far from the wanderer (or past SEEN_MAX) is let go
const SEEN_MAX := 95.0           ## past this the villager rig has faded: let go whatever the frustum says

var kind := ""
var _wait := FIRST
var _t := 0.0
var _check := 0.0
var _pin: Node3D
var _foes: Array[Node3D] = []
var _need := 0
var _done_n := 0
var _spawn_t := 0.0
var _at := Vector3.ZERO
var _who: Node3D
var _home := Vector3.INF         ## where the found pilgrim walks
var _home_fire := false          ## ... and whether it is a fire (she warms at it) or a town's edge / the road (she waits)
var _found_t := 0.0
var _village: Node
var _rift: MeshInstance3D        ## the tear itself, while it is open
var _way: PackedVector2Array     ## the way a procession walks, pointed toward the summit
var _way_s := 0.0                ## ... and how far along it the file's head begins
var _rng := RandomNumberGenerator.new()
var history: Array[String] = []  ## kinds started (tests)


## The lost pilgrim's two looks (an old woman, a man), prewarmed under the load: a fresh villager mesh
## built in play is a 250 ms stall.
const PILGRIMS := [
	{"seed": 9041, "sex": "f", "age": "old", "garment": "robe", "hood": true, "r": "staff", "cloth": Color(0.4, 0.37, 0.32), "cloth2": Color(0.3, 0.28, 0.25)},
	{"seed": 9057, "sex": "m", "age": "adult", "garment": "robe", "hood": true, "r": "staff", "cloth": Color(0.36, 0.33, 0.3), "cloth2": Color(0.28, 0.26, 0.24)},
]


func _ready() -> void:
	if not Slice.full():                     # the 30-minute slice hides roaming events (--full restores them)
		set_physics_process(false)
		return
	add_to_group(&"roam_events")
	_rng.randomize()
	var Rig: GDScript = load("res://core/life/village/villager_rig.gd")
	for look: Dictionary in PILGRIMS:
		var r: Node = Rig.call("create", look.duplicate())
		r.free()


func _physics_process(delta: float) -> void:
	_check -= delta
	if kind == "":
		if _check > 0.0:
			return
		_check = TickPhase.next(_check, 2.0)
		_wait -= 2.0
		if _wait <= 0.0 and not Player.boss_fight_active(get_tree()):
			var k := String(KINDS[_rng.randi_range(0, KINDS.size() - 1)])
			if ReachState.homecoming() and _rng.randf() < 0.5:
				k = "pilgrim"                 # r36 Act III: the door on the latch; they come home
			start(k)
		return
	_t += delta
	match kind:
		"tear":
			_tick_tear(delta)
		"pilgrim":
			_tick_pilgrim()
		_:
			_tick_foes()
	if kind == "" or (kind == "pilgrim" and _done_n > 0):
		return                            # a found pilgrim ends in _tick_pilgrim, out of view (NPC-11)
	if _t > LAST - 5.0 and is_instance_valid(_pin):
		_pin.queue_free()                 # it lets go of the map in its last seconds; nothing here is saved
	if _t > LAST:
		if kind == "pilgrim" and is_instance_valid(_who) and not _out_of_view(_who.global_position, get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D):
			return                        # an unfound pilgrim too goes only out of view (NPC-11)
		_end(false)


## Start event `k` now (the director's pick, or a test's). Returns false when no place was found.
func start(k: String) -> bool:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return false
	var at := _place(p, k)
	if at == Vector3.INF:
		_wait = 30.0
		return false
	kind = k
	_at = at
	_t = 0.0
	_done_n = 0
	_foes.clear()
	history.append(k)
	if history.size() > 64:
		history.remove_at(0)
	match k:
		"procession":
			_procession(p)
		"incursion":
			_incursion()
		"tear":
			_need = 6
			_spawn_t = 0.5
			Events.toast.emit("Something tears, out in the dark.")
			Vfx.light(_at + Vector3.UP * 1.5, SpellFx.VIOLET, 6.0, 14.0, 1.2, 2)
			_open_rift()
		"pilgrim":
			_pilgrim()
	_make_pin(k)
	return true


func _place(p: Node3D, k: String) -> Vector3:
	if k == "incursion":
		var best: Node3D = null
		var bd := INF
		for b in get_tree().get_nodes_in_group(Groups.BRAZIER):
			var bn := b as Node3D
			if bn == null or not bool(bn.get("lit")):
				continue
			if SpawnRules.safe_at(Vector2(bn.global_position.x, bn.global_position.z), 12.0) != "":
				continue                   # a town's or the hub's own fire: the dark does not come into a safe place
			if _in_sight(bn.global_position, 11.0):
				continue
			var d := bn.global_position.distance_to(p.global_position)
			if d > NEAR.x * 0.6 and d < NEAR.y * 1.4 and d < bd:
				bd = d
				best = bn
		return best.global_position if best else Vector3.INF
	if k == "procession":
		return _place_on_way(p)
	for i in 32:                      # the floor rules turn many points down in a wood: try more of them
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(NEAR.x, NEAR.y)
		var g := _fair_spot(p, p.global_position + Vector3(cos(a), 0.0, sin(a)) * r, false)
		if g != Vector3.INF:
			return g
	return Vector3.INF


## The ground at `c` where an event may begin, else INF: dark, near the wanderer's own height, out of her sight, on fair ground (no
## haven, town, water or lava; off the ways unless `on_way`; never on one near Hearthward) and a floor a body stands on (no lip,
## slope, rock).
func _fair_spot(p: Node3D, c: Vector3, on_way: bool) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3.UP * 60.0, c + Vector3.DOWN * 60.0, Layers.WORLD))
	if hit.is_empty():
		return Vector3.INF
	var g: Vector3 = hit.position
	if LightGrid.is_lit(g) or absf(g.y - p.global_position.y) > 12.0:
		return Vector3.INF
	if not Director.fair_ground(g, on_way) or not WorldLanes.site_at(Vector2(g.x, g.z), 0.8).is_empty():
		return Vector3.INF
	if not SpawnRules.ok(space, g, {"ways": not on_way}) or _in_sight(g, 5.0):
		return Vector3.INF
	return g


## Would something up to `wide` m either side of `g` appear before the wanderer's eyes: in the camera's view with nothing between?
func _in_sight(g: Vector3, wide: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var eye := cam.global_position
	var side := (g - eye).cross(Vector3.UP).normalized() * wide
	var space := cam.get_world_3d().direct_space_state
	for off: Vector3 in [Vector3.ZERO, side, -side]:
		var at := g + off + Vector3.UP * 1.3
		if cam.is_position_in_frustum(at) and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, Layers.WORLD)).is_empty():
			return true
	return false


const WALK := 1.1                ## m/s: the procession's pace
const STATION := 20.0            ## it stops and sings this often along the way
const WAY_LEAST := 60.0          ## a way with less than this left before its end, or a town, is not walked


## A spot on a way within reach, for a file that walks it toward the summit (`_way`, from `_way_s`).
func _place_on_way(p: Node3D) -> Vector3:
	var here := Vector2(p.global_position.x, p.global_position.z)
	var goal := Endgame.w2(Vector2(0.0, -104.0))
	var spots: Array = []                    # [way, metres along it]
	for path: Dictionary in RealmLayout.PATHS:
		var line := PackedVector2Array(path.pts as Array)
		if line[0].distance_to(goal) < line[line.size() - 1].distance_to(goal):
			line.reverse()
		var s := 0.0
		for i in line.size() - 1:
			var n := line[i].distance_to(line[i + 1])
			for k in ceili(n / 8.0):
				var d := line[i].lerp(line[i + 1], float(k) / ceilf(n / 8.0)).distance_to(here)
				if d > NEAR.x and d < NEAR.y:
					spots.append([line, s + n * float(k) / ceilf(n / 8.0)])
			s += n
	for i in mini(spots.size(), 24):
		var pick: Array = spots.pop_at(_rng.randi_range(0, spots.size() - 1))
		_way = pick[0]
		_way_s = pick[1]
		if _stations().size() * STATION < WAY_LEAST:
			continue
		var q := _along(_way_s)
		var g := _fair_spot(p, Vector3(q.x, p.global_position.y, q.y), true)
		if g != Vector3.INF:
			return g
	return Vector3.INF


## The point `s` metres along `_way`; INF past its end.
func _along(s: float) -> Vector2:
	for i in _way.size() - 1:
		var n := _way[i].distance_to(_way[i + 1])
		if s <= n:
			return _way[i].lerp(_way[i + 1], maxf(s, 0.0) / maxf(n, 0.001))
		s -= n
	return Vector2.INF


## The procession's stops, from its head on: as far as it can walk while it lasts, to the way's end or a town's edge.
func _stations() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var s := _way_s + STATION
	while s < _way_s + LAST * WALK:
		var q := _along(s)
		if q == Vector2.INF or SpawnRules.safe_at(q, 4.0) != "":
			break
		out.append(Vector3(q.x, RealmLand.height_at(q.x, q.y), q.y))
		s += STATION
	return out


func _procession(_p: Node3D) -> void:
	# a file of five on the way, its tail behind its head, walking on toward the summit
	var route := _stations()
	var at0 := _at
	_need = 5
	Events.toast.emit("Singing on the road. A procession of the hollowed, walking to the Stair.")
	for i in 5:
		if i > 0 and not await _next_frame(at0):
			return
		var e: Enemy = _make(Wretch if i % 2 == 0 else Husk)
		e.set_meta(&"roam", kind)
		get_parent().add_child(e)
		var q := _along(_way_s - 2.2 * float(i))
		e.global_position = _fair(Vector3(q.x, _at.y, q.y), 2.5) + Vector3.UP * 0.1
		e.patrol.assign(route)
		e.roam = true
		e.patrol_speed = WALK
		_foes.append(e)


## The tear stands in the air (the Rift Step's own wound, held open) from its first sound until it closes.
func _open_rift() -> void:
	SpellFx._meshes()
	_rift = MeshInstance3D.new()
	_rift.name = "RiftTear"
	_rift.mesh = SpellFx._quad
	_rift.material_override = SpellFx._mat("tear", SpellFx.TEAR, {})
	_rift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rift.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rift.extra_cull_margin = 1.0                              # (its card turns to the camera in the shader)
	get_parent().add_child(_rift)
	_rift.global_position = _at + Vector3.UP * 1.5
	_rift.scale = Vector3(1.9, 1.5, 1.0)
	_rift.create_tween().tween_method(_rift_open, 0.0, 1.0, 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_rift() -> void:
	if not is_instance_valid(_rift):
		return
	var tw := _rift.create_tween()
	tw.tween_method(_rift_open, 1.0, 0.0, 0.7).set_ease(Tween.EASE_IN)
	tw.tween_callback(_rift.queue_free)


func _rift_open(k: float) -> void:
	if is_instance_valid(_rift):
		_rift.set_instance_shader_parameter(&"open", k)


func _incursion() -> void:
	_need = 5
	var at0 := _at
	Events.toast.emit("The dark leans on a fire. Hollowed gather at the edge of its light.")
	for i in 5:
		if i > 0 and not await _next_frame(at0):
			return
		var a := TAU * float(i) / 5.0 + _rng.randf() * 0.4
		var at := _at + Vector3(cos(a), 0.0, sin(a)) * 11.0
		var e: Enemy = _make(Wretch if i % 2 == 0 else Spitter)
		e.set_meta(&"roam", kind)
		get_parent().add_child(e)
		e.global_position = _fair(at, 5.0) + Vector3.UP * 0.1
		_foes.append(e)


## The next frame, and whether the event that began at `at0` is still on: its five foes rise one a frame (five built in
## one frame were 10-35 ms of scripts, beside a town or a fire).
func _next_frame(at0: Vector3) -> bool:
	await Phys.frame(get_tree())             # (in the physics window: each rises on fair ground found by ray)
	return is_inside_tree() and kind != "" and _at == at0


func _tick_foes() -> void:
	for i in range(_foes.size() - 1, -1, -1):
		if not is_instance_valid(_foes[i]) or not (_foes[i] as Enemy).is_alive():
			_foes.remove_at(i)
			_done_n += 1
	if is_instance_valid(_pin) and not _foes.is_empty():
		# the pin rides the file, not one body: killing the leader leaves it on the rest
		var sum := Vector3.ZERO
		var n := 0
		for f in _foes:
			if is_instance_valid(f):
				sum += (f as Node3D).global_position
				n += 1
		if n > 0:
			_pin.global_position = sum / float(n)
	if _done_n >= _need:
		_end(true)


func _tick_tear(delta: float) -> void:
	_tick_count_dead()
	if _done_n >= _need:
		_end(true)
		return
	_spawn_t -= delta
	if _spawn_t <= 0.0 and _foes.size() < 3 and _done_n + _foes.size() < _need:
		_spawn_t = TickPhase.next(_spawn_t, 3.5)
		var e: Enemy = _make(Crawler if _rng.randf() < 0.5 else Leaper)
		e.set_meta(&"roam", kind)
		get_parent().add_child(e)
		e.global_position = _ground(_at + Vector3(_rng.randf_range(-1.5, 1.5), 0.0, _rng.randf_range(-1.5, 1.5))) + Vector3.UP * 0.1
		_foes.append(e)
		Vfx.burst(_at + Vector3.UP * 1.4, Color(1.2, 0.6, 3.0), {"count": 30, "life": 0.6, "speed": Vector2(1.0, 4.0), "size": 0.05, "gravity": 0.0, "trail": 0.08})


func _tick_count_dead() -> void:
	for i in range(_foes.size() - 1, -1, -1):
		if not is_instance_valid(_foes[i]) or not (_foes[i] as Enemy).is_alive():
			_foes.remove_at(i)
			_done_n += 1


func _pilgrim() -> void:
	_need = 1
	for v in get_tree().get_nodes_in_group("villager"):
		_village = v.get("village")
		if _village:
			break
	if _village == null:
		return
	var w: Node3D = VillagerScript.new()
	w.call("setup", "lost_pilgrim", {"name": "A lost pilgrim", "camp": "roam", "fearless": true, "speed": 0.9, "routines": {},
		"rig": (PILGRIMS[_rng.randi_range(0, PILGRIMS.size() - 1)] as Dictionary).duplicate()}, _village)
	get_parent().add_child(w)
	w.remove_from_group(Groups.INTERACTABLE)
	w.remove_from_group("villager")          # not Hearthward's: they walk off its floor map
	w.global_position = _at
	# she kneels toward the summit (30 Nov: the face was straight up the z axis, whatever the summit's bearing)
	var up := Endgame.w(Vector3(0.0, 0.0, -104.0)) - _at
	up.y = 0.0
	w.call("hold", "kneel", _at + (up.normalized() if up.length() > 1.0 else Vector3.FORWARD) * 3.0)
	_home = Vector3.INF
	_who = w
	Events.toast.emit("Someone is praying, out in the dark. A living voice.")


func _tick_pilgrim() -> void:
	if not is_instance_valid(_who):
		_end(false)
		return
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if _done_n == 0 and p and p.global_position.distance_to(_who.global_position) < 3.5:
		_done_n = 1
		_found_t = _t
		(_who as VillagerScript).release()
		_home = _haven(_who.global_position)
		_who.set("follow", _home)
		Events.toast.emit("\"I was going up. I don't know why I was going up.\" The pilgrim turns round and walks %s.  (+10 grave ash, +1 relic fragment)" % ("to the fire" if _home_fire else "home"))
		Travel.give("grave_ash", 10, false)
		Travel.give("relic_fragment", 1, false)
		if is_instance_valid(_pin):
			_pin.queue_free()
		return
	if _done_n == 0:
		return
	# found: she walks to her haven; there she warms at the fire (or waits); she is let go only out of view (NPC-11: she
	# was freed 20 s after, wherever the camera was)
	var at := _who.global_position
	if _home != Vector3.INF and _who.get("follow") != null and Vector2(at.x - _home.x, at.z - _home.z).length() < 1.2:
		var face := _home + (_home - _at).normalized() * 2.2
		(_who as VillagerScript).hold("warm" if _home_fire else "idle", face)
	if _t - _found_t > 6.0 and _out_of_view(at, p):
		_end(true)


## The nearest haven on the roads (Wayfarers.havens: town edges, fires near a way, the watch posts) within HAVEN_MAX of `from`,
## a step short of it so she stands at it, not in it; none: 40 m on, away from the summit, as before.
func _haven(from: Vector3) -> Vector3:
	_home_fire = false
	var best := Vector3.INF
	var bd := HAVEN_MAX
	var wf: Node = null
	for n in get_tree().get_nodes_in_group(&"life_census"):
		if n.name == &"Wayfarers":
			wf = n
			break
	if wf != null:
		var hv: Variant = wf.get("havens")
		if hv is Array:
			for h: Variant in hv:
				if not (h is Dictionary):
					continue
				var hd: Dictionary = h
				var a: Vector2 = hd.get("at", Vector2.INF)
				var d := Vector2(from.x, from.z).distance_to(a)
				if d < bd:
					bd = d
					best = Vector3(a.x, from.y, a.y)
					_home_fire = String(hd.get("kind", "")) == "fire"
	if best == Vector3.INF:
		best = from + (from - Endgame.w(Vector3(0.0, 0.0, -104.0))).normalized() * 40.0
		best.y = from.y
		return best
	var step := Vector3(from.x - best.x, 0.0, from.z - best.z)
	if step.length() > 2.5:
		best += step.normalized() * (2.2 if _home_fire else 0.5)
	return _ground(best)


## Out of the wanderer's sight: past SEEN_MAX, or out of the camera's frustum and past GONE_R.
func _out_of_view(at: Vector3, p: Node3D) -> bool:
	var cam := get_viewport().get_camera_3d()
	var d := p.global_position.distance_to(at) if p != null else INF
	if d > SEEN_MAX or cam == null:
		return true
	return d > GONE_R and not cam.is_position_in_frustum(at + Vector3.UP * 1.0)


func _end(won: bool) -> void:
	if won and kind != "pilgrim":
		var ash := {"procession": 14, "incursion": 12, "tear": 16}.get(kind, 10) as int
		Travel.give("grave_ash", ash, false)
		if kind == "tear":
			Travel.give("ember_shard", 2, false)
		Events.toast.emit({"procession": "The procession is broken. Nobody sings on the road.",
			"incursion": "The fire holds. The dark draws back from it.",
			"tear": "The tear closes like a mouth."}.get(kind, "It is over.") + "  (+%d grave ash)" % ash)
	_close_rift()
	if is_instance_valid(_pin):
		_pin.queue_free()
	if is_instance_valid(_who):
		_who.queue_free()
	_who = null
	_home = Vector3.INF
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	for e in _foes:
		if is_instance_valid(e) and not won:
			(e as Node3D).set_meta(&"roam", "")
			# an event nobody answered left its foes awake, drawn and ticking for the rest of the night (about twenty
			# an hour): out of the wanderer's sight they go with it; in sight they stay and fight
			if _out_of_view((e as Node3D).global_position, pl):
				(e as Node3D).queue_free()
	_foes.clear()
	kind = ""
	_wait = _rng.randf_range(EVERY.x, EVERY.y) / ReachState.pressure()      # the dark presses harder act by act
	Travel.save_soon()


func _make_pin(k: String) -> void:
	_pin = Node3D.new()
	_pin.name = "RoamPin"
	_pin.set_meta(&"map_kind", "rare")
	_pin.set_meta(&"map_color", Color(1.0, 0.75, 0.35))
	_pin.set_meta(&"map_label", {"procession": "A procession", "incursion": "A fire under siege", "tear": "A rift tear", "pilgrim": "A living voice"}.get(k, "Something"))
	_pin.add_to_group("map_marker")
	get_parent().add_child(_pin)
	_pin.global_position = _at


## Fair ground near `at` (SpawnRules; the edge of a fire's light is allowed: the incursion stands there), else
## the plain ground under it.
func _fair(at: Vector3, reach: float) -> Vector3:
	var g := SpawnRules.find(get_viewport().world_3d.direct_space_state, Vector2(at.x, at.z), reach, at.y + 20.0, {"ways": false}, at.y, 4.0)
	return g if g != Vector3.INF else _ground(at)


func _ground(at: Vector3) -> Vector3:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, Layers.WORLD))
	return (hit.position as Vector3) if not hit.is_empty() else at


func info() -> Dictionary:
	return {"kind": kind, "foes": _foes.size(), "done": _done_n, "need": _need, "wait": _wait}


## One of the event's hollowed, as hard as the country it rises in (as the camps' and the tide's are).
func _make(cls: Variant) -> Enemy:
	var e := (cls as GDScript).new() as Enemy
	Tiers.scale_stats(e, Tiers.tier_at(_at))
	return e
