extends RefCounted
## The last few hard blows on the ground: a Nova, a bursting Lance, the staff's last swing, a great one's slam, a body thrown down
## from a height (Crimson Desert's fights: the grass goes down before a blow, the water jumps, the lanterns swing). breakables.gd
## reports each strike here with the reach it breaks things over; the readers take it from there:
##   ReactiveWorld  lays the grass down outward and lets it get up, throws the snow off the place, rings and spray in water
##   Sway           swings what hangs near and shakes a flag
## A ring of three, written in place: nothing allocates. Load by path (no class_name).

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


static func reset() -> void:
	age.fill(OVER)
