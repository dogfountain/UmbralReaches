extends RefCounted
## THE TITAN GATES (the world pass: boss-scale architecture): before each of the Realm's raid floors (RealmLayout.RAIDS: the
## Thornwarden's henge, the Hierarch's statue ring, the Anchoress's terrace) two wardens of the Order's stone stand
## 30 m outside the arena's gate (nudged out to 90 m and sideways if a site is there; the henge's on its own road), 14 m apart,
## 26 m tall to the spear tip (24.8 m from the plinth's foot: titan_warden_l/_r.glb), each with a fire in a bowl on its helm and
## eyes lit towards the approach: the player walks between two figures three times the size of the thing they came to fight,
## and the boss that follows (7.6-8.8 m) is read against them. (The summit's chasm-deck is left alone.)
##   - plinth, legs and belt, a broad chest, arms, a tall shield facing the approach, a spear raised over the helm, a helm
##     with a crest; masonry in the colossal tier ("stone_big", 2-3 times a house's courses)
##   - each gate's pair in its own pose where the file is there (titan_warden_<raid>_l/_r.glb, tools/blender/wonder_titans.py),
##     else the shared pair
##   - one fire and a lit pair of eyes each (a light with a fade), the site reserved (nothing grows or is placed there)
## Built once, a kit per gate pair so each culls on its own.

const SELF := "res://core/world/realm/wonders/r39/titan_gates.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const OBELISK_CAP := 0.88               ## the obelisk models' cap top over their nominal height (titan_obelisk_<h>.glb: 5.88 .. 9.88)

var _models: Array = []                 ## [glb file, world transform] of this gate pair's modelled pieces
var _raid := ""


## This gate's warden on side `s` (+1 left, -1 right): the raid's own pose when it is modelled, else the shared pair.
func _warden_file(s: float) -> String:
	var own := "titan_warden_%s_%s.glb" % [_raid, "l" if s > 0.0 else "r"]
	if ResourceLoader.exists("res://art/models/" + own):
		return own
	return "titan_warden_l.glb" if s > 0.0 else "titan_warden_r.glb"


static func build(root: Node) -> void:
	for r: Dictionary in RealmLayout.RAIDS:
		var id := String(r.id)
		if id == "summit":
			continue
		var w := new()
		w._gate(root, r)


func _gate(root: Node, r: Dictionary) -> void:
	var c: Vector2 = r.c
	_raid = String(r.id)
	var gate: Vector2 = r.gate
	var dir := (gate - c).normalized()
	if r.has("titans"):                       # a raid that names its wardens' spot (the henge: on its road, not off its gate)
		dir = (r.titans_dir as Vector2).normalized()
		gate = (r.titans as Vector2) - dir * 30.0
	var side := Vector2(-dir.y, dir.x)
	var k := WK.new()
	k.setup(root, "TitanGate_" + String(r.id), 8100 + (String(r.id).hash() & 0xffff))      # (by the raid's id: two raids at one |x| shared a seed)
	var title: String = {"henge": "The Thorn Wardens", "hierarch": "The Siege Wardens", "anchorhold": "The Anchor Wardens"}.get(String(r.id), "The Wardens")
	k.poi("titan_gate_" + String(r.id), title, "two wardens of stone, and what they were set to keep out", WK.region_at(gate))
	# 30 m outside the gate, clear of the arena's seal guards and camps (their sites): nudged out 14 m at a time if a site is there
	var base := gate + dir * 30.0
	var found := false
	if bool(r.get("titans_fixed", false)):
		found = true                          # a named spot (the henge: inside its own raid wall): no search
	for off: float in ([] if found else [30.0, 42.0, 54.0, 66.0, 78.0, 90.0]):        # the first distance (then side-step) at which neither obelisk's ground touches a site
		for lat: float in [0.0, 16.0, -16.0, 32.0, -32.0]:
			var bp := gate + dir * off + side * lat
			var hit := false
			for sg: float in [-1.0, 1.0]:
				var op := bp + side * (7.0 * sg)
				if WK.site_hit(Rect2(op - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), 3.0, false):
					hit = true
			if not hit:
				base = bp
				found = true
				break
		if found:
			break
	var yaw := atan2(dir.x, dir.y)
	for s: float in [-1.0, 1.0]:
		var p := base + side * (7.0 * s)
		WK.reserve(("%s_titan_%d" if bool(r.get("titans_fixed", false)) else "titan_gate_%s_%d") % [String(r.id), int(s)], p, Vector2(5.0, 5.0), yaw, WK.h(p.x, p.y) - 2.0, WK.h(p.x, p.y) + 24.0)
	_models.clear()
	var cached := k.cached(WK.fp(SELF, [String(r.id), base, WK.tsig(base, 60.0)]))
	# (the models' places are worked out either way: the kit's cache holds only its own geometry)
	for s: float in [-1.0, 1.0]:
		_titan(k, base + side * (7.0 * s), dir, side, s, cached)
	if bool(r.get("titans_avenue", true)):
		_avenue(k, base, dir, side, String(r.id), cached)
	for m: Array in _models:
		k.model(String(m[0]), m[1] as Transform3D)
	var n: int = k.commit(0.0)
	print("WONDER titan_gate %s at %s: %d meshes, %d fires" % [String(r.id), base, n, k.fires])


## The processional: from the wardens outward along the approach, five pairs of obelisks 12 m apart, 14 m across, taller the
## nearer the gate (9 m down to 5 m), carved bands on each, a fire on every second pair, a low kerb between the pairs: the
## last hundred feet to an arena are architecture, so the fight is foreshadowed by its place.
func _avenue(k, base: Vector2, dir: Vector2, side: Vector2, id: String, cached := false) -> void:
	for i in 5:
		var at := base + dir * (14.0 + 12.0 * float(i))
		var h := 9.0 - 1.0 * float(i)
		for s: float in [-1.0, 1.0]:
			var p := at + side * (7.0 * s)
			if WK.wet(p.x, p.y) or WK.site_hit(Rect2(p - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), 1.0):
				continue
			var g := WK.h(p.x, p.y)
			var b := Basis(Vector3(side.x, 0.0, side.y), Vector3.UP, Vector3(dir.x, 0.0, dir.y))
			# the obelisk is a modelled glb (titan_obelisk_<h>.glb, tools/blender/wonder_titans.py); the kit keeps its collision
			_models.append(["titan_obelisk_%d.glb" % int(h), Transform3D(b, Vector3(p.x, g, p.y))])
			if cached:
				continue
			_skirt(k, Vector3(p.x, g, p.y), 2.4, b)
			k.kit.visual = false
			k.kit.box("stone_big", Vector3(p.x, (g - 1.0 + g + 0.9) * 0.5, p.y), Vector3(2.4, 1.9, 2.4), b, true, 0.86)
			k.tube("stone_big", Vector3(p.x, g + 0.9, p.y), Vector3(p.x, g + h, p.y), 0.85, 0.5, 4, true, 0.96, Vector2(1.0, -1.0), true, PI * 0.25)
			k.kit.visual = true
			if i % 2 == 0:
				# an iron bowl seated on the cap (the obelisk's top is h + 0.88: titan_obelisk_<h>.glb). (30 Nov, the assets audit: a
				# 0.3 m box centred 1.2 m over h hung 0.17 m above every lit cap, with its fire)
				var cap := g + h + OBELISK_CAP
				k.tube("iron", Vector3(p.x, cap, p.y), Vector3(p.x, cap + 0.3, p.y), 0.3, 0.44, 8, false, 0.65, Vector2(1.0, -1.0), true)
				k.fire(Vector3(p.x, cap + 0.32, p.y), 1.0, 2.0, i == 0)
		if i < 4:
			var mid := at + dir * 6.0
			for s: float in [-1.0, 1.0]:
				var kp := mid + side * (7.0 * s)
				if not WK.wet(kp.x, kp.y):
					var kb := Basis(Vector3(side.x, 0.0, side.y), Vector3.UP, Vector3(dir.x, 0.0, dir.y))
					_models.append(["titan_kerb.glb", Transform3D(kb, Vector3(kp.x, WK.h(kp.x, kp.y) + 0.25, kp.y))])
					if cached:
						continue
					k.kit.visual = false
					k.kit.box("stone_big", Vector3(kp.x, WK.h(kp.x, kp.y) + 0.25, kp.y), Vector3(0.7, 0.7, 8.0), kb, true, 0.82)
					k.kit.visual = true


## A plain stone footing under a modelled piece's base (a square `w` wide at `c`, whose model stands at c.y): from the lowest ground
## under it up into the model (grounding check: on a slope the model's downhill edge hung 1-4 m over the ground).
func _skirt(k, c: Vector3, w: float, b: Basis) -> void:
	var lo := c.y
	var h := w * 0.5
	for q: Vector2 in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h), Vector2(h, 0.0), Vector2(-h, 0.0), Vector2(0.0, h), Vector2(0.0, -h)]:
		var o := b * Vector3(q.x, 0.0, q.y)
		lo = minf(lo, WK.h(c.x + o.x, c.z + o.z))
	if c.y - lo < 0.05:
		return
	k.kit.visual = true
	k.kit.box("stone_big", Vector3(c.x, (lo - 0.5 + c.y + 0.2) * 0.5, c.z), Vector3(w - 0.1, c.y + 0.2 - (lo - 0.5), w - 0.1), b, false, 0.8)
	k.kit.visual = false                  # (the callers lay their colliders with the visual off next)


func _titan(k, p: Vector2, dir: Vector2, side: Vector2, s: float, cached := false) -> void:
	var g := WK.h(p.x, p.y)
	var f3 := Vector3(dir.x, 0.0, dir.y)
	var s3 := Vector3(side.x, 0.0, side.y)
	var b := Basis(s3, Vector3.UP, f3)
	var c := Vector3(p.x, g, p.y)
	var low := g - 1.0
	# the warden is a modelled glb (titan_warden_l/_r.glb, tools/blender/wonder_titans.py: the shield toward the pair's middle);
	# the kit lays the same blocks with its visual off for the collision
	_models.append([_warden_file(s), Transform3D(b, c)])
	if cached:
		return
	_skirt(k, c, 6.4, b)
	k.kit.visual = false
	k.kit.box("stone_big", Vector3(c.x, (low + g + 1.7) * 0.5, c.z), Vector3(6.4, g + 1.7 - low, 6.4), b, true, 0.86)           # the plinth
	k.kit.box("ruin_big", c + Vector3.UP * 1.85, Vector3(5.4, 0.4, 5.4), b, true, 0.8)
	k.kit.box("stone_big", c + Vector3.UP * 6.5, Vector3(3.8, 9.0, 3.2), b, true, 0.98)             # the legs and body
	k.kit.box("ruin_big", c + Vector3.UP * 6.6, Vector3(4.3, 0.6, 3.7), b, true, 0.82)             # the belt
	k.kit.box("stone_big", c + Vector3.UP * 12.2, Vector3(5.8, 3.4, 3.6), b, true, 1.0)            # the chest and shoulders
	k.kit.box("stone_big", c + Vector3.UP * 14.9, Vector3(2.6, 2.4, 2.6), b, true, 0.96)           # the helm
	k.kit.box("ruin_big", c + Vector3.UP * 16.3, Vector3(3.0, 0.5, 3.0), b, true, 0.84)
	for q: float in [-1.0, 1.0]:
		k.kit.box("stone_big", c + s3 * (q * 3.7) + Vector3.UP * 9.4, Vector3(1.5, 7.2, 1.7), b, true, 0.94)    # the arms
	# the shield on the approach side: a tall slab before the left arm; the spear in the right hand
	k.kit.box("stone_big", c + s3 * (-3.6 * s) + f3 * 2.1 + Vector3.UP * 8.2, Vector3(3.6, 7.0, 0.7), b, true, 0.92)
	k.kit.box("iron", c + s3 * (-3.6 * s) + f3 * 2.5 + Vector3.UP * 8.2, Vector3(1.6, 4.0, 0.2), b, false, 0.6)
	var hand := c + s3 * (3.7 * s) + f3 * 0.6 + Vector3.UP * 7.0
	k.tube("wood_big", hand - Vector3.UP * 4.5, hand + Vector3.UP * 15.6, 0.26, 0.2, 6, false, 0.7)
	k.tube("iron", hand + Vector3.UP * 15.4, hand + Vector3.UP * 17.8, 0.3, 0.02, 4, false, 0.65)
	k.kit.visual = true
	# the eyes, lit, behind the helm's slit (two embers, not two orange slabs: the slit's dark band is the model's)
	for q: float in [-0.42, 0.42]:
		var e := c + s3 * q + f3 * 1.36 + Vector3.UP * 15.22
		k.kit.quad("glow", e - s3 * 0.16, e + s3 * 0.16, e + s3 * 0.16 + Vector3.UP * 0.14, e - s3 * 0.16 + Vector3.UP * 0.14, f3, false, 0.7)
	# the fire in the bowl on the helm
	var bowl := c + Vector3.UP * 16.8
	k.fire(bowl + Vector3.UP * 0.5, 1.9, 3.6)
	_dress(k, c, f3, s3, s)


# --- secondary forms: a cloak of chain, a banner on the spear, rubble at the plinth, ivy on the shield ------

func _dress(k, c: Vector3, f3: Vector3, s3: Vector3, s: float) -> void:
	Dress.rubble(k, c + f3 * 3.0, 4.5, 14, "ruin_big")
	Dress.rubble(k, c - f3 * 2.0 + s3 * 3.0, 3.5, 9, "ruin_big")
	Dress.chain(k, c + s3 * -2.6 + Vector3.UP * 13.2 - f3 * 1.8, c + s3 * 2.6 + Vector3.UP * 13.2 - f3 * 1.8, 1.4, 0.24, 9)
	Dress.chain(k, c + s3 * -2.4 + Vector3.UP * 11.0 - f3 * 1.8, c + s3 * 2.4 + Vector3.UP * 11.0 - f3 * 1.8, 1.8, 0.22, 9)
	var hand := c + s3 * (3.7 * s) + f3 * 0.6 + Vector3.UP * 7.0
	Dress.banner(k, hand + Vector3.UP * 13.0, -f3, 3.2, 4.0, s3 * s)
	Dress.strands(k, c + s3 * (-3.6 * s) + f3 * 2.1 + Vector3.UP * 11.6 - s3 * 1.8, c + s3 * (-3.6 * s) + f3 * 2.1 + Vector3.UP * 11.6 + s3 * 1.8, 7, 4.5)
