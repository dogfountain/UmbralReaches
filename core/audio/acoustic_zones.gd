extends RefCounted
## Rooms the reverb knows about beyond the tavern, the Ossuary and the Rift: any builder that makes a roofed hall, a cave or a crypt
## registers its volume here and the listener standing inside it gets that room's reverb and its outdoor layers muffled
## (Ambience.zone_at asks `at`). Rooms: "hall" (a roofed stone hall: a Wardens' tower, a deep hall), "cave" (a hollow in rock: a barrow,
## a mine, the Hollow King's throat), "crypt" (a narrow vault). Registered volumes are static and cleared with the night (`clear`).
## A place that only told the lights it is indoors (Interiors.add: Weirford's houses, the Holds hall, the Lamp Spire) is a room here too:
## what the light calls inside, the ear does. INDOOR says which room it is; any other warm one is the taproom's kind, a cold one a crypt.
## No class_name. Load by path: const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
##   AcousticZones.register(aabb, "hall", "tower", door)   world-space box, its reverb room, (optional) the name of its own bed
##                                             (interior_beds.gd) and whether it is entered through a door (30 Nov, WX-15: a cave, a deep hall
##                                             and the Hollow King's hollow creaked like a door on entry; only a zone that says so does now)
##   AcousticZones.around(points, "hall", "tower", door)   the same from the corners of a room that may stand turned: (x0, z0), (x1, z0),
##                                             (x0, z1), (x1, z1), at its floor and its ceiling in any order
##   AcousticZones.at(p) -> "" | room          AcousticZones.label_at(p) -> "" | the bed's name (the room when none was given)
##   AcousticZones.door_at(p) -> bool          the zone at p is entered through a door

## the lit rooms that are not a cottage: id (Interiors) -> [room, bed, door]
const INDOOR := {"holds_hall": ["hall", "hall", false], "lamp_spire": ["hall", "tower", true]}
const WARM := ["tavern", "tavern", true]
const COLD := ["crypt", "crypt", false]
const NONE := ["", "", false]

static var _zones: Array = []            ## [world box, room, label, door, world -> the room's own frame, box in that frame]


static func register(box: AABB, room: String, label := "", door := false) -> void:
	_zones.append([box, room, label if label != "" else room, door, Transform3D.IDENTITY, box])


static func around(pts: Array[Vector3], room: String, label := "", door := false) -> void:
	var across := pts[1] - pts[0] if pts.size() == 4 else Vector3.RIGHT
	var own := Transform3D(Basis(Vector3.UP, atan2(-across.z, across.x)), Vector3.ZERO)
	var inv := own.affine_inverse()
	var box := AABB(inv * pts[0], Vector3.ZERO)
	for q: Vector3 in pts:
		box = box.expand(inv * q)
	_zones.append([own * box, room, label if label != "" else room, door, inv, box])


static func clear() -> void:
	_zones.clear()


static func _find(p: Vector3) -> Array:
	for z: Array in _zones:
		if (z[0] as AABB).has_point(p) and (z[5] as AABB).has_point((z[4] as Transform3D) * p):
			return [z[1], z[2], z[3]]
	var rooms := Interiors.rooms()
	for id: String in rooms:
		if id.begins_with("under_"):
			continue                               # the dungeons' own: registered above (this box also runs up their stair)
		var r: Dictionary = rooms[id]
		if (r.c as Vector3).distance_squared_to(p) > float(r.r2):
			continue
		var l := ((r.inv as Transform3D) * p).abs()
		var h: Vector3 = r.half
		if l.x <= h.x and l.y <= h.y and l.z <= h.z:
			return INDOOR.get(id, WARM if bool(r.warm) else COLD)
	return NONE


static func at(p: Vector3) -> String:
	return String(_find(p)[0])


static func label_at(p: Vector3) -> String:
	return String(_find(p)[1])


static func door_at(p: Vector3) -> bool:
	return bool(_find(p)[2])
