extends RefCounted
## The last few hard blows on the ground: a Nova, a bursting Lance, the staff's last swing, a great one's slam, a body thrown down
## from a height (Crimson Desert's fights: the grass goes down before a blow, the water jumps, the lanterns swing). breakables.gd
## reports each strike here with the reach it breaks things over; the readers take it from there:
##   ReactiveWorld  lays the grass down outward and lets it get up, throws the snow off the place, rings and spray in water
##   Sway           swings what hangs near and shakes a flag
## and the trees it shakes let leaves fall (`leaves`, from the strike's own physics step).
## A ring of three, written in place: nothing allocates. Load by path (no class_name).

const Foley := preload("res://core/vfx/foley.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const N := 3
const LIFE := 0.42              ## s the front runs
const OVER := 9.0
const SPEED := 17.0             ## m/s it runs out at

static var count := 0           ## blows so far (a reader keeps its own count and looks when this moves on)
static var at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
static var reach := PackedFloat32Array([0.0, 0.0, 0.0])
static var hard := PackedFloat32Array([0.0, 0.0, 0.0])
static var age := PackedFloat32Array([OVER, OVER, OVER])      ## ReactiveWorld runs these on


## A blow at `p` felt out to `r` metres; `k` 0..1 how hard.
static func add(p: Vector3, r: float, k := 1.0) -> void:
	var i := count % N
	at[i] = p
	reach[i] = clampf(r, 0.8, 11.0)
	hard[i] = clampf(k, 0.0, 1.0)
	age[i] = 0.0
	count += 1


## What flew into the water since ReactiveWorld last looked: x, z and how hard (0..1) of each, eight at most.
static var drops := PackedVector3Array()


## A bolt, a lance or a gob of spit went from `a` to `b` this tick: where it crossed a water's face on its way down, the water takes it.
static func crossing(a: Vector3, b: Vector3, k: float) -> void:
	if b.y >= a.y or drops.size() >= 8 or not RL.in_water(b.x, b.z):
		return
	var wy: float = RL.water_y_at(b.x, b.z)
	if a.y >= wy and b.y < wy:
		var at := a.lerp(b, (a.y - wy) / (a.y - b.y))
		drops.append(Vector3(at.x, at.z, clampf(k, 0.0, 1.0)))


const TREES := 3                ## trees one blow shakes leaves from
const AGAIN_MS := 700
const LEAF := Color(0.13, 0.135, 0.07, 1.0)
static var shaker := Callable()  ## (foot, how many) -> bool: LeafFall's, the wood's own leaves (core/weather/leaf_fall.gd); none in a hall or a test
static var _shook := 0
static var _drum: CylinderShape3D


## The trees whose trunks stand within the blow's reach: a few leaves come down out of each crown and it rustles. `space`: the strike's
## (breakables.gd is in the physics window already). The drum lies 2.4 m over the ground: trunks, and none of the land's own faces.
static func leaves(space: PhysicsDirectSpaceState3D, p: Vector3, r: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _shook < AGAIN_MS:
		return
	if _drum == null:
		_drum = CylinderShape3D.new()
		_drum.height = 0.5
	_drum.radius = r * 1.45
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _drum
	q.transform.origin = p + Vector3.UP * 2.4
	q.collision_mask = Layers.WORLD
	var seen: Array[Vector2] = []
	for h: Dictionary in space.intersect_shape(q, 24):
		var b := h.collider as StaticBody3D
		if b == null or not String(b.name).begins_with("FloraBody") and not String(b.name).begins_with("TreeBody"):
			continue
		var trunk := b.shape_owner_get_owner(b.shape_find_owner(int(h.shape))) as Node3D
		if trunk == null:
			continue
		var at := Vector2(trunk.global_position.x, trunk.global_position.z)
		if seen.any(func(o: Vector2) -> bool: return o.distance_squared_to(at) < 1.0):
			continue
		seen.append(at)
		var up := Vector3(at.x, p.y + 5.0, at.y)
		if not shaker.is_valid() or not shaker.call(Vector3(at.x, p.y, at.y), 16):
			Vfx.burst(up, LEAF, {"count": 18, "life": 3.0, "speed": Vector2(0.2, 1.1), "size": 0.06, "gravity": -1.5, "damping": 0.6, "additive": false,
				"radius": 1.7, "turbulence": true, "explosive": 0.7})
		Sfx.play_stream(Foley.take("step_leaves"), up, -7.0, 0.85, 0.1)
		if seen.size() >= TREES:
			break
	if not seen.is_empty():
		_shook = now


static func reset() -> void:
	drops.clear()
	age.fill(OVER)
