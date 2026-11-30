extends RefCounted
## The rivals of the Hearthward race, built once with the stables (behind the loading screen, so no skeleton or mesh is made
## in play) and then parked: hidden, not processing, out of the interaction and map groups. The race (horse_race.gd) wakes them
## at the line and parks them again after. Three of them, in other breeds' coats, each with a rider in the saddle (30 Nov,
## B1.3: the panel said "three riders and you" and the results named them, but the rivals were bare horses). A rider is a
## villager's body (villager_rig.gd, the folk's and the named people's own; the mesh a GenCache hit after the first run) seated
## on the horse's drawn body (Horse.seat_rider): astride, the knees round the barrel, the hands at the withers on the reins,
## leaning into the gallop. Posed a few times a second while near (`pose_rider`), nothing while parked. Load by path.
const Horse := preload("res://core/world/mount/horse.gd")
const Data := preload("res://core/world/mount/horse_race_data.gd")
const Rig := preload("res://core/life/village/villager_rig.gd")

## The riders' bodies, one per rival (in Data.BREEDS' order): a man, a woman, a man. Their names are drawn from Data.RIDERS_M or RIDERS_F by sex.
const RIDER_LOOKS := [
	{"seed": 9351, "sex": "m", "age": "adult", "garment": "coat", "hat": "cap", "hair": "short", "beard": "short",
		"cloth": Color(0.42, 0.24, 0.18), "cloth2": Color(0.32, 0.28, 0.22), "hair_c": Color(0.26, 0.17, 0.1), "skin": Color(0.8, 0.6, 0.46), "leather": Color(0.3, 0.2, 0.11)},
	{"seed": 9352, "sex": "f", "age": "adult", "garment": "coat", "hood": true, "hair": "braids",
		"cloth": Color(0.24, 0.32, 0.3), "cloth2": Color(0.4, 0.34, 0.26), "hair_c": Color(0.44, 0.28, 0.14), "skin": Color(0.74, 0.55, 0.42), "leather": Color(0.34, 0.22, 0.12)},
	{"seed": 9353, "sex": "m", "age": "teen", "garment": "shirt", "hair": "wild",
		"cloth": Color(0.46, 0.42, 0.3), "cloth2": Color(0.3, 0.26, 0.2), "hair_c": Color(0.18, 0.12, 0.08), "skin": Color(0.62, 0.45, 0.33), "leather": Color(0.3, 0.2, 0.11)},
]
const B_SPINE := 1
const B_CHEST := 2
const B_HEAD := 3
const B_THIGH_R := 11
const B_SHIN_R := 12
const B_THIGH_L := 13
const B_SHIN_L := 14


## Build the three parked rivals under `host` at `at` (the Hearthward rail). Returns them.
static func build(host: Node3D, at: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for i in Data.BREEDS.size():
		var h: Node3D = Horse.new()
		h.name = "Rival_%d" % i
		h.set("breed", Data.BREEDS[i])
		h.set("rival", true)
		h.set("at_post", false)
		host.add_child(h)
		h.global_position = at
		h.remove_from_group(Groups.INTERACTABLE)       # not a horse to buy, ride or pin
		h.remove_from_group(&"horse")
		var rider := Rig.create(RIDER_LOOKS[i % RIDER_LOOKS.size()]) as Node3D
		rider.name = "Rider"
		(h as Horse).seat_rider(rider, _hip_drop(rider))
		h.set_meta(&"rider_sex", String((RIDER_LOOKS[i % RIDER_LOOKS.size()] as Dictionary).sex))
		pose_rider(h, 0.0)
		park(h)
		out.append(h)
	return out


## How far below the saddle's top the rig's origin sits so its hips are on the seat (model hip height, shown at SCALE).
static func _hip_drop(rider: Node3D) -> float:
	var rests: Array = rider.get("rests")
	return float((rests[B_THIGH_R] as Vector3).y) * Rig.SCALE - 0.05


## The rider astride, leaning into the pace (`k` 0 standing .. 1 a full gallop) with the bounce of the stride (`ph`).
static func pose_rider(h: Node3D, k: float, ph := 0.0) -> void:
	var r: Variant = (h as Horse).seated_rider()
	if r == null:
		return
	var rk: float = r.k
	var rests: Array = r.rests
	var hip_y: float = (rests[B_THIGH_R] as Vector3).y
	r.reset()
	for side: float in [1.0, -1.0]:
		var bt := B_THIGH_R if side > 0.0 else B_THIGH_L
		r.q(bt, Quaternion(Vector3.BACK, 0.42 * side) * Quaternion(Vector3.RIGHT, 1.2 - 0.1 * k))      # knees out round the barrel
		r.q(bt + 1, Quaternion(Vector3.RIGHT, -1.15 - 0.15 * k))                                       # the heels down and back to the stirrups
	var bob := 0.04 * k * sin(ph * 2.0)
	r.q(B_SPINE, Quaternion(Vector3.RIGHT, -0.12 - 0.42 * k + bob))                                   # up out of the saddle and forward at the gallop
	r.q(B_CHEST, Quaternion(Vector3.RIGHT, -0.06 * k))
	r.q(B_HEAD, Quaternion(Vector3.RIGHT, 0.12 + 0.4 * k))                                            # eyes up the course over the lean
	for side2: String in ["r", "l"]:
		var sx := 1.0 if side2 == "r" else -1.0
		r.arm_to(side2, Vector3(0.12 * sx * rk, hip_y + (0.26 - 0.06 * k) * rk, (-0.34 - 0.12 * k) * rk), Vector3(0.9 * sx, -0.4, 0.3), null)
	r.apply()


static func park(h: Node3D) -> void:
	h.visible = false
	h.set("speed", 0.0)
	h.process_mode = Node.PROCESS_MODE_DISABLED


static func wake(h: Node3D, at: Vector3, yaw: float) -> void:
	h.process_mode = Node.PROCESS_MODE_INHERIT
	h.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	h.global_position = at
	h.global_rotation = Vector3(0.0, yaw, 0.0)
	h.set("speed", 0.0)
	h.visible = true
	h.reset_physics_interpolation()
	pose_rider(h, 0.0)
