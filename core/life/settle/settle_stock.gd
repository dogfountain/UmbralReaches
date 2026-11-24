extends Node3D
## THE SETTLEMENTS' STOCK (docs/world_aaa/settlements.md): hens, goats and pigs in the pens (settle_sites.gd `pens`: a yard by a
## house, Fallowmere's fold, the stable's front), and a cart rolling along a lane. The animals are three MultiMeshes of the
## wildlife's own creature rig (plover for hens, deer for goats, boar for pigs: stand-ins at a domestic scale until the
## Blender livestock lands, see the doc); the creature shader draws the gait, the head and the tail from four numbers a
## creature, so nothing here but a few formulas of dt:
##   graze   head down, still, for a few seconds       wander  a short walk to another place in the pen
##   alert   the wanderer within 7 m: head up, still, eyes on him; a run at him within 3 m: off to the far side
##   flee    a foe within 24 m (or the Gloom tide): to the far side at twice the walk
##   roost   at the sleeping hours the hens settle (head tucked) and stop
## Every ease is `1 - exp(-k dt)`; nothing runs for a pen beyond SLEEP_R metres of the camera, nothing allocates per frame
## (the buffers are written in place). The cart: if art/models/settle_cart.glb exists it is set on the lane and rolls along it
## and back at a walk (ground by ray, four a second, eased), turning at each end in a slow arc; without the model there is no cart.
## Child of the folk stage, which hands it the sites and the shared `ctx` (foe, clock, player, alarm).

const Reg := preload("res://core/world/night_life/night_registry.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")
const Kit := preload("res://core/life/wildlife/life_kit.gd")
const Group := preload("res://core/life/wildlife/life_group.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Stage := preload("res://core/life/folk/folk_stage.gd")     ## (the stage loads this node by path: no cycle)

const CART_GLB := "res://art/models/settle_cart.glb"
const SLEEP_R := 90.0
const GAIT_K := 2.6
const KINDS := ["hen", "goat", "pig"]
const MESH := {"hen": "plover", "goat": "deer", "pig": "boar"}
const SCALE := {"hen": 2.0, "goat": 0.5, "pig": 0.62}
const SPEED := {"hen": 0.55, "goat": 0.7, "pig": 0.6}
const PER_PEN := {"hen": 4, "goat": 3, "pig": 2}
enum { GRAZE, WANDER, ALERT, FLEE, ROOST }

var stage: Stage
var ctx: Dictionary = {}
var _built := false
var _wait := 0.0
var _gy_t := 0.0
var _cam_near := false

# the animals, parallel arrays; `_kind` indexes KINDS
var _n := 0
var _kind := PackedInt32Array()
var _pen := PackedInt32Array()
var _pos := PackedVector3Array()
var _yaw := PackedFloat32Array()
var _spd := PackedFloat32Array()
var _gait := PackedFloat32Array()
var _head := PackedFloat32Array()
var _pitch := PackedFloat32Array()
var _state := PackedInt32Array()
var _t := PackedFloat32Array()
var _next := PackedFloat32Array()
var _goal := PackedVector2Array()
var _gy := PackedFloat32Array()
var _pens: Array[Dictionary] = []            ## {c (Vector2), r}
var _mm: Array[MultiMeshInstance3D] = []
var _buf: Array[PackedFloat32Array] = []
var _slot := PackedInt32Array()              ## the animal's index in its kind's buffer
var _count := PackedInt32Array()

var _cart: Node3D
var _lane: Array[Vector2] = []
var _lane_i := 0
var _lane_dir := 1
var _cart_gy := 0.0
var _cart_wait := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_gy_t = TickPhase.first(self, 0.3)


func _physics_process(delta: float) -> void:
	if _built or not Reg.enabled:
		return
	_wait += delta
	if _wait < 1.0 or not bool(ctx.get("ready", false)):
		return
	_build()


func _build() -> void:
	_built = true
	var sites: Dictionary = stage.sites
	var rng := RandomNumberGenerator.new()
	rng.seed = 5151
	var counts := PackedInt32Array([0, 0, 0])
	var plan: Array = []
	for g: String in sites:
		var s: Dictionary = sites[g]
		for pn: Dictionary in s.pens:
			var pc: Vector2 = stage.site_pos(pn.c)
			if pc == Vector2.INF:
				continue
			var pi := _pens.size()
			_pens.append({"c": pc, "r": float(pn.r)})
			for kn: String in pn.kinds:
				var ki := KINDS.find(kn)
				for j in int(PER_PEN[kn]):
					plan.append([ki, pi])
					counts[ki] += 1
		if _cart == null and (s.lane as Array).size() >= 2:
			_lane.clear()
			for lp: Vector2 in s.lane:
				_lane.append(lp)
	_count = counts
	_slot.resize(plan.size())
	var used := PackedInt32Array([0, 0, 0])
	for pl: Array in plan:
		var ki: int = pl[0]
		var pn2: Dictionary = _pens[pl[1]]
		var a := rng.randf() * TAU
		var q: Vector2 = (pn2.c as Vector2) + Vector2(cos(a), sin(a)) * float(pn2.r) * rng.randf_range(0.2, 0.8)
		_kind.append(ki)
		_pen.append(pl[1])
		var gy := stage.ground_at(q)
		_pos.append(Vector3(q.x, gy, q.y))
		_gy.append(gy)
		_yaw.append(rng.randf() * TAU)
		_spd.append(0.0)
		_gait.append(rng.randf() * TAU)
		_head.append(0.0)
		_pitch.append(0.0)
		_state.append(GRAZE)
		_t.append(0.0)
		_next.append(rng.randf_range(1.0, 6.0))
		_goal.append(q)
		_slot[_kind.size() - 1] = used[ki]
		used[ki] += 1
	_n = _kind.size()
	for ki2 in KINDS.size():
		var mmi := Kit.group(String(MESH[KINDS[ki2]]), maxi(counts[ki2], 1))
		mmi.name = "Stock_" + String(KINDS[ki2])
		mmi.visibility_range_end = SLEEP_R + 20.0
		add_child(mmi)
		mmi.multimesh.custom_aabb = AABB(Vector3(-1000, -200, -1000), Vector3(2000, 600, 2000))
		_mm.append(mmi)
		var b := PackedFloat32Array()
		b.resize(maxi(counts[ki2], 1) * 16)
		_buf.append(b)
	if ResourceLoader.exists(CART_GLB) and _lane.size() >= 2:
		var ps := load(CART_GLB) as PackedScene
		if ps != null:
			_cart = ps.instantiate() as Node3D
			_cart.name = "Cart"
			add_child(_cart)
			_cart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_cart.global_position = Vector3(_lane[0].x, stage.ground_at(_lane[0]), _lane[0].y)
			_cart_gy = _cart.global_position.y


func _process(delta: float) -> void:
	visible = Reg.enabled
	if not _built or not Reg.enabled:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var dt := minf(delta, 0.1)
	if _cart != null:
		_roll_cart(cam, dt)
	_cam_near = false
	for p: Dictionary in _pens:
		if cam.global_position.distance_to(Vector3((p.c as Vector2).x, cam.global_position.y, (p.c as Vector2).y)) < SLEEP_R:
			_cam_near = true
			break
	for m: MultiMeshInstance3D in _mm:
		m.visible = _cam_near
	if not _cam_near or _n == 0:
		return
	var ray := false
	_gy_t -= dt
	if _gy_t <= 0.0:
		_gy_t = TickPhase.next(_gy_t, 0.3)
		ray = true
	var player: Vector3 = ctx.get("player", Vector3.INF)
	var foe: Vector3 = ctx.get("foe", Vector3.INF)
	var night := Reg.clock
	var asleep := night >= Clock.SLEEP_FROM and night < Clock.SLEEP_TO
	var alarm := bool(ctx.get("alarm", false))
	for i in _n:
		_step(i, dt, player, foe, asleep, alarm)
		var ki := _kind[i]
		var cd := Color(clampf(_spd[i] / 3.0, 0.0, 1.0), _head[i], _gait[i], _pitch[i])
		Group.put_yaw(_buf[ki], _slot[i], _yaw[i], float(SCALE[KINDS[ki]]), _pos[i] + Vector3(0.0, 0.0, 0.0), cd)
	if ray:
		Phys.at_tick(_ground_rays)
	for ki in KINDS.size():
		if _count[ki] > 0:
			_mm[ki].multimesh.buffer = _buf[ki]


func _ground_rays() -> void:
	var sp := Phys.space(self)
	if sp == null:
		return
	for i in _n:
		var p := _pos[i]
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.5, 0), p + Vector3(0, -5, 0), Layers.WORLD))
		if not hit.is_empty():
			_gy[i] = (hit.position as Vector3).y


func _step(i: int, dt: float, player: Vector3, foe: Vector3, asleep: bool, alarm: bool) -> void:
	_t[i] += dt
	var p := _pos[i]
	var here := Vector2(p.x, p.z)
	var pen: Dictionary = _pens[_pen[i]]
	var c: Vector2 = pen.c
	var r: float = pen.r
	var kind := _kind[i]
	var st := _state[i]
	var speed: float = float(SPEED[KINDS[kind]])
	# what the animal answers to
	var scared := alarm or (foe != Vector3.INF and foe.distance_to(p) < 24.0)
	var wp := Vector2(player.x, player.z) if player != Vector3.INF else Vector2.INF
	var pd := here.distance_to(wp) if wp != Vector2.INF else 1e9
	if scared and st != FLEE:
		_state[i] = FLEE
		st = FLEE
		_goal[i] = c + (c - here).normalized() * r * 0.7 if here.distance_to(c) > 0.3 else c
	elif not scared and st == FLEE and _t[i] > 3.0:
		_state[i] = GRAZE
		st = GRAZE
	elif st != FLEE:
		if kind == 0 and asleep:
			if st != ROOST:
				_state[i] = ROOST
				st = ROOST
		elif st == ROOST and not asleep:
			_state[i] = GRAZE
			st = GRAZE
		elif pd < 3.0 and float(ctx.get("player_speed", 0.0)) > 3.5 and st != FLEE:
			_state[i] = FLEE
			st = FLEE
			var away := (here - wp).normalized()
			_goal[i] = _inside(c, r, here + away * 3.0)
		elif pd < 7.0 and (st == GRAZE or st == WANDER):
			_state[i] = ALERT
			st = ALERT
			_t[i] = 0.0
		elif st == ALERT and pd > 9.0:
			_state[i] = GRAZE
			st = GRAZE
		elif (st == GRAZE or st == WANDER) and _t[i] > _next[i]:
			_t[i] = 0.0
			_next[i] = randf_range(3.0, 9.0)
			if st == GRAZE and randf() < 0.7:
				_state[i] = WANDER
				var a := randf() * TAU
				_goal[i] = c + Vector2(cos(a), sin(a)) * r * randf_range(0.2, 0.85)
			else:
				_state[i] = GRAZE
		st = _state[i]
	var want_spd := 0.0
	var want_yaw := _yaw[i]
	var head_to := 0.0
	var pitch_to := 0.0
	match st:
		GRAZE:
			pitch_to = -0.8
			head_to = 0.3 * sin(_t[i] * 1.3 + float(i))
		ALERT:
			pitch_to = 0.18
			if wp != Vector2.INF:
				var dy := atan2(-(wp.x - here.x), -(wp.y - here.y))
				head_to = clampf(Group.wrap_angle(dy - _yaw[i]), -0.9, 0.9)
		ROOST:
			pitch_to = -0.5
		WANDER, FLEE:
			var to: Vector2 = _goal[i] - here
			if to.length() < 0.25:
				_state[i] = GRAZE
				_t[i] = 0.0
			else:
				want_yaw = atan2(-to.x, -to.y)
				want_spd = speed * (2.2 if st == FLEE else 1.0) * smoothstep(0.0, 0.6, to.length())
	_yaw[i] = lerp_angle(_yaw[i], want_yaw, 1.0 - exp(-6.0 * dt))
	_spd[i] = lerpf(_spd[i], want_spd, 1.0 - exp(-5.0 * dt))
	_head[i] = lerpf(_head[i], head_to, 1.0 - exp(-6.0 * dt))
	_pitch[i] = lerpf(_pitch[i], pitch_to, 1.0 - exp(-7.0 * dt))
	_gait[i] += _spd[i] * GAIT_K * dt
	if _spd[i] > 0.02:
		var nx := p.x - sin(_yaw[i]) * _spd[i] * dt
		var nz := p.z - cos(_yaw[i]) * _spd[i] * dt
		var np := _inside(c, r * 1.05, Vector2(nx, nz))                 # the fence: never beyond the pen
		p.x = np.x
		p.z = np.y
	p.y = lerpf(p.y, _gy[i], 1.0 - exp(-10.0 * dt))
	_pos[i] = p


func _inside(c: Vector2, r: float, q: Vector2) -> Vector2:
	var off := q - c
	return c + off.normalized() * r if off.length() > r else q


## The cart: along the lane at a walk, to the end and back; the wheels' turn is the model's own animation if it has one.
func _roll_cart(cam: Camera3D, dt: float) -> void:
	_cart.visible = cam.global_position.distance_to(_cart.global_position) < 160.0
	if _cart_wait > 0.0:
		_cart_wait -= dt
		return
	var pos := Vector2(_cart.global_position.x, _cart.global_position.z)
	var tgt := _lane[_lane_i]
	var to := tgt - pos
	if to.length() < 0.5:
		var nx := _lane_i + _lane_dir
		if nx < 0 or nx >= _lane.size():
			_lane_dir = -_lane_dir
			nx = _lane_i + _lane_dir
			_cart_wait = 6.0
		_lane_i = nx
		return
	var step := minf(1.3 * dt, to.length())
	pos += to.normalized() * step
	var want := atan2(-to.x, -to.y)
	_cart.rotation.y = lerp_angle(_cart.rotation.y, want, 1.0 - exp(-1.6 * dt))
	_cart_gy = lerpf(_cart_gy, _lane_ground(pos), 1.0 - exp(-6.0 * dt))
	_cart.global_position = Vector3(pos.x, _cart_gy, pos.y)


var _lane_g := 0.0
var _lane_t := 0.0


func _lane_ground(pos: Vector2) -> float:
	_lane_t -= get_process_delta_time()
	if _lane_t <= 0.0:
		_lane_t = 0.25
		_lane_at = pos
		Phys.at_tick(_lane_ray)                  # rays only inside a physics tick (the space is null in _process)
	return _lane_g


var _lane_at := Vector2.ZERO


func _lane_ray() -> void:
	var w := get_world_3d()
	if w == null or w.direct_space_state == null:
		return
	var hit := w.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(_lane_at.x, 40.0, _lane_at.y), Vector3(_lane_at.x, -20.0, _lane_at.y), Layers.WORLD))
	_lane_g = (hit.position as Vector3).y if not hit.is_empty() else _lane_g
