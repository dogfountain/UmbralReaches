extends RefCounted
## THE SALT SHIP (the world pass): a two-masted merchantman of the Order's salt fleet, 44 m long, stranded on the White Pans
## far from any water, heeled 9 degrees on the salt it sailed in on. Lore: the pans were a bay once; the
## Order's salt fleet was loading the night the sky began to turn, and the tide went out for good. The salt crept
## up the hull and the crew's lamps are still lit.
## The ship is a Blender hero model (tools/blender/props_w2/salt_ship.py: art/models/props_w2/salt_ship.glb): keel, stem and
## sternpost, sawn frames showing where the high strakes rotted out, wales, a breach in the low bulwark, the deck along the sheer
## with the hatch open on the hold (a stair, a floor, casks), the stern castle with its lit windows, the mainmast with its yard,
## a torn sail and rigging that move in the weather's wind, the foremast snapped off, salt drifts, timber shores, the plank
## gangway up to the breach, the anchor cable run out to an anchor in the salt. Its collision is the old builder's solids.
## Here: where it lies (a fixed spot on the Pans' eastern shore, SITE: WK.place_first picks its heading of four and reads the
## relief), the flats levelled under it, its fire, lamps and chests.
## From the road: a pale ship on the white flats with a fire at the stern. The model's frame is the old builder's (_w below,
## before the heel and trim), so every point here still lands on its deck.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const W2 := preload("res://core/world/props_w2/w2_models.gd")

const SITE := Vector2(396.0, 277.5)
const HALF := Vector2(14.0, 28.0)
const N := 22
const HALF_LEN := 22.0
const ROLL := 0.16
const PITCH := -0.05

var k: WK
var base := Vector3.ZERO
var rot := Basis.IDENTITY
var lvl := 0.0


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


static func _gun(s: float) -> float:
	return 5.8 + (3.0 * s * s if s < 0.0 else 2.2 * s * s)


## The hull's plan: tools/blender/props_w2/salt_ship.py ww() exactly (the keel's seating reads it): change both (30 Nov, ART-13: a finer
## entry and run, 2.0 / 1.7, were 3.2 / 2.4, a barge's plan).
static func _ww(s: float) -> float:
	var e := 2.0 if s < 0.0 else 1.7
	return 5.4 * pow(maxf(0.0, 1.0 - pow(absf(s), e)), 0.55)


## Half width and height of the hull at station s (-1 stern .. 1 bow), level fraction f (0 keel .. 1 gunwale).
static func _sec(s: float, f: float) -> Vector2:
	return Vector2(_ww(s) * (0.16 + 0.84 * pow(f, 0.6)), f * _gun(s))


func _w(x: float, y: float, z: float) -> Vector3:
	return base + rot * Vector3(x, y, z)


func _yd(s: float) -> float:
	return 0.78 * _gun(s)


func _run(root: Node) -> void:
	# fixed: on the pans' eastern shore at SITE, bow to the north. (map audit, 18 Nov, before the Realm was spread: it stood inside
	# the East Marches salt-works -- the works' derrick through its hull, the shed's roof through its deck, a salt heap in its hold,
	# salt_track under its keel. The flats west of the works are the star crater's and the ways'; east of them, between
	# the works and cairn_track, the shore is open)
	var f := WK.place_first([SITE], HALF, [0.0, PI, 0.12, -0.12], 3.0, true)
	var yaw := float(f.yaw)
	var mid: Vector2 = f.pos
	# the ship's z axis lies along the footprint's long side
	rot = Basis(Vector3.UP, -yaw) * Basis(Vector3(0.0, 0.0, 1.0), ROLL) * Basis(Vector3.RIGHT, PITCH)
	# the lowest point of the keel, so the hull rests on the flats
	var low := INF
	for i in range(0, N + 1):
		var s := -1.0 + 2.0 * float(i) / float(N)
		for sx: float in [-1.0, 0.0, 1.0]:
			var sec := _sec(s, 0.0)
			low = minf(low, (rot * Vector3(sx * sec.x, sec.y, s * HALF_LEN)).y)
	lvl = (float(f.lo) + float(f.hi)) * 0.5
	base = Vector3(mid.x, lvl - 0.28 - low, mid.y)      # (grounding check: the keel rode 0.15 m over the levelled flats and the hull hung 0.2-0.5 m; it settles 28 cm in)
	WorldLanes.register_terrace("wonder_salt_ship", mid, 25.0, lvl)          # the flats are levelled under the hull (the stamp), so the ship never floats or sinks
	WK.reserve("wonder_salt_ship_site", mid, HALF, yaw, lvl - 1.0, lvl + 18.0)
	k = WK.new()
	k.setup(root, "SaltShip", 5233)
	k.poi("salt_ship", "The Salt Ship", "the tide went out and the lamps were left burning", "saltpans")
	_lights()
	var n: int = k.commit()
	# the chests lie as the ship lies (heeled 9 degrees, their backs to the hull; set level they sank into the boards on one side)
	for nm: String in ["Chest_salt_ship_hold", "Chest_salt_ship_cabin"]:
		var ch := k.host.get_node(nm) as Node3D
		ch.global_basis = rot * Basis(Vector3.UP, -PI * 0.5)
	var m := W2.place(k.host, "salt_ship.glb", Transform3D(rot, base), {"name": "Model_salt_ship", "lod": [90.0, 260.0]})
	if m != null:
		k.host.set_meta("centre", base + rot * Vector3(0.0, 4.0, 0.0))
		k.host.set_meta("no_surge", true)
		k.host.set_meta("radius", 30.0)
	var hp: Array[Vector3] = [_w(-3.4, 0.8, -12.0), _w(3.4, 4.0, -12.0), _w(-3.4, 4.0, 12.0), _w(3.4, 0.8, 12.0)]
	WK.acoustic(hp, "cave", "ship's hold")
	k.beacon(_w(0.0, 14.0, -21.0), Color(1.0, 0.7, 0.42), 1.2, 10.0, 360.0)
	print("WONDER salt_ship at %s datum %.1f: model %s, %d meshes, %d fires, %d lights, %d chests" % [mid, base.y, m != null, n, k.fires, k.lights, k.chests])


## The lights the model's glass and cresset stand for, and the chests (the hold's reliquary, the cabin's iron chest).
func _lights() -> void:
	k.lamp(_w(0.0, 3.2, 3.5), Color(1.0, 0.64, 0.34), 1.8, 11.0)              # the hold
	k.lamp(_w(0.0, 3.4, 9.0), Color(1.0, 0.64, 0.34), 1.0, 7.0)
	k.chest("salt_ship_hold", "reliquary", _w(1.2, 1.35, 9.0), 0.0, {"grave_ash": 20, "grave_iron": 3, "relic_fragment": 2})
	var yd := _yd(-0.68)
	var yc := yd + 2.5
	k.lamp(_w(0.0, yd + 1.5, -17.0), Color(1.0, 0.66, 0.36), 1.7, 9.0)       # the cabin, behind the stern windows
	k.chest("salt_ship_cabin", "iron", _w(1.8, yd + 0.02, -19.2), 0.0, {"grave_ash": 13, "grave_iron": 2})
	k.fire(_w(0.0, yc + 5.6, -20.4) + Vector3.UP * 0.2, 1.8, 3.0)              # the sternpost's cresset
	var s := 0.28
	var top := _w(0.0, _yd(s) + 12.5, s * HALF_LEN + 0.6)
	k.lamp(top + Vector3.UP * 0.6, Color(1.0, 0.7, 0.4), 2.2, 22.0)           # the masthead lamp
