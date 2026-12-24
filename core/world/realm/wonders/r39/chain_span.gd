extends RefCounted
## THE CHAIN SPAN (the world pass): the Order's chain-way over a gulf of the Far Reaches, 56 m between two gate pylons, its
## deck slung on four iron cables from piers 10 m above the road. Lore: a keeper was posted at the midspan to light
## the lamps for travellers; the keeper's brazier is still lit and the keeper is not accounted for.
## The span is a Blender hero model (tools/blender/props_w2/chain_span.py: art/models/props_w2/chain_span.glb): coursed
## stone piers reaching deep into the ground, corbelled caps with iron cressets, lintels with keystones and hanging chains,
## banners that move in the weather's wind, masonry approach flights at both ends (down into the ground, which covers what
## it covers), an oak deck on cross-beams sagging 2.4 m, iron rails, four cables of forged links with hangers, lantern posts
## every 8 m, the midspan platform with the keeper's brazier, bench and bedroll; and the toll hut by the west gate
## (chain_span_toll.glb, set on the ground). Its collision is the old builder's solids (deck, platform, piers, caps, lintels,
## stairs as ramps, brazier, bench). Here: where it stands, its four fires and the keeper's, its lamps and chests.
## Reads from afar as four fires in a row and a line of lanterns hung across the dark.
## The gulf (30 Nov, the assets audit: it crossed gently rolling ground, a bridge over nothing): a ravine cut under it across the
## span, GULF_DEPTH under the lower pier's ground and about 20 m wide at the lip, its walls dressed with the rock library's cliff
## modules, a few fallen blocks on its floor and a cold mist in it. Each arm runs deep for a while and then climbs to the surface
## (a walkable way out), and stops short of every way it would cut. It is WorldLanes flights (the terrain stamp cuts them).

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const W2 := preload("res://core/world/props_w2/w2_models.gd")

const LEN := 56.0
const SAG := 2.4
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const GULF_DEPTH := 11.0                 ## the gulf's floor under the lower pier's ground
const GULF_HALF := 6.0                   ## the floor's half width (the stamp's 4 m falloff makes the walls: ~20 m at the lip)
const GULF_ARMS := [[0.12, 16.0, 44.0], [-0.1, 16.0, 34.0]]     ## [bend (rad) off square, deep run, full run] west and east

var k: WK
var a := Vector3.ZERO                    ## the deck's west end (world, y = deck level)
var d := Vector3.RIGHT                   ## along the span
var sd := Vector3.FORWARD                ## across
var yd := 0.0


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var best := {"pos": Vector2(-495.0, 13.5), "ang": 1.2}          # fixed: in the Lanternwood (the spread Realm's figures)
	var c: Vector2 = best.pos
	var ang := float(best.ang)
	var dv := Vector2(cos(ang), sin(ang))
	var pa := c - dv * (LEN * 0.5)
	var pb := c + dv * (LEN * 0.5)
	yd = maxf(WK.h(pa.x, pa.y), WK.h(pb.x, pb.y)) + 1.2
	d = Vector3(dv.x, 0.0, dv.y)
	sd = d.cross(Vector3.UP)
	a = Vector3(pa.x, yd, pa.y)
	k = WK.new()
	k.setup(root, "ChainSpan", 7312)
	var reg := WK.region_at(c)
	k.poi("chain_span", "The Chain Span", "the keeper lit the midspan lamp for travellers, and is still there", reg if reg != "" else "greyfell")
	WK.reserve("wonder_chain_span", c, Vector2(LEN * 0.5 + 12.0, 8.0), ang, minf(WK.h(pa.x, pa.y), WK.h(pb.x, pb.y)) - 8.0, yd + 12.0)
	var gulf := _gulf(c, minf(WK.h(pa.x, pa.y), WK.h(pb.x, pb.y)) - GULF_DEPTH)
	_fires()
	var tb := a - d * 7.5 + sd * 6.5
	var tg := WK.h(tb.x, tb.z)
	k.lamp(Vector3(tb.x, tg + 2.2, tb.z), Color(1.0, 0.66, 0.36), 1.2, 7.0)
	k.chest("chain_span_toll", "wood", Vector3(tb.x, tg + 0.36, tb.z) + d * 0.9, atan2(-d.x, -d.z), {"grave_ash": 8, "grave_iron": 1})
	_gulf_dress(gulf)
	var n: int = k.commit()
	var frame := Basis(-sd, Vector3.UP, d)
	var m := W2.place(k.host, "chain_span.glb", Transform3D(frame, a), {"name": "Model_chain_span", "lod": [110.0, 300.0]})
	W2.place(k.host, "chain_span_toll.glb", Transform3D(frame, Vector3(tb.x, tg, tb.z)), {"name": "Model_chain_span_toll", "lod": [60.0, 160.0], "far": 320.0})
	# what its own collision leaves out (24 Dec: walked through): the counter, the lit window that hangs over it, the two casks outside
	var toll := Transform3D(frame, Vector3(tb.x, tg, tb.z))
	# (the counter's +x end stays open: it is too narrow to climb onto under the roof, and the chest stands behind it)
	PropSolids.add(k.host, AABB(Vector3(-2.1, 0.7, -2.0), Vector3(2.8, 0.36, 0.5)), [toll], "TollCounter")
	PropSolids.add(k.host, AABB(Vector3(-0.8, 1.3, -1.9), Vector3(1.6, 1.0, 0.14)), [toll], "TollWindow")
	PropSolids.add(k.host, AABB(Vector3(-0.38, 0.0, -0.38), Vector3(0.76, 0.9, 0.76)), [toll.translated_local(Vector3(-3.4, 0.45, 0.0)), toll.translated_local(Vector3(-3.4, 0.45, 1.0))], "TollCasks")
	if m != null:
		_flight_solids(Transform3D(frame, a))
		k.host.set_meta("centre", _pt(0.5, 0.0, 0.0))
		k.host.set_meta("no_surge", true)
		k.host.set_meta("radius", 34.0)
	print("WONDER chain_span at %s deck %.1f: model %s, %d meshes, %d fires, %d lights, %d chests" % [c, yd, m != null, n, k.fires, k.lights, k.chests])


## The masonry under the two approach flights, and their parapets (24 Dec): the model's own collision is a thin ramp over the treads, so
## from beside a flight he walked into the stone and stood under it. `xf` is the model's frame (chain_span.py: the deck at y 0, the
## flights 4 m wide from 2.5 m out, 0.34 down a 0.95 tread).
const FLIGHT_RUN := 14.0                 ## the ground covers the rest
const FLIGHT_SLOPE := 0.34 / 0.95


func _flight_solids(xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "FlightSolids"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	k.host.add_child(body)
	body.global_transform = xf
	for e: Array in [[0.0, -1.0], [LEN, 1.0]]:
		var z0: float = e[0]
		var o: float = e[1]
		var low := -FLIGHT_SLOPE * FLIGHT_RUN
		var near := z0 + o * 2.5
		var off := z0 + o * (2.5 + FLIGHT_RUN)
		_hull(body, 0.0, 1.98, [[z0 + o * 0.1, -0.2], [near, -0.2], [z0 + o * 0.1, low - 1.0], [near, low - 1.0]])       # the block under the landing
		_hull(body, 0.0, 1.98, [[near, -0.2], [off, low - 0.2], [near, low - 1.0], [off, low - 1.0]])                    # the wedge under the treads
		for side: float in [-1.0, 1.0]:
			_hull(body, side * 1.9, 0.15, [[near, 0.5], [off, low + 0.5], [near, -0.3], [off, low - 0.3]])                   # a parapet


## A prism across the span: `half` wide either side of x, its outline `pts` as [z, y].
static func _hull(body: StaticBody3D, x: float, half: float, pts: Array) -> void:
	var v := PackedVector3Array()
	for p: Array in pts:
		v.append(Vector3(x - half, float(p[1]), float(p[0])))
		v.append(Vector3(x + half, float(p[1]), float(p[0])))
	var cs := CollisionShape3D.new()
	cs.shape = ConvexPolygonShape3D.new()
	(cs.shape as ConvexPolygonShape3D).points = v
	body.add_child(cs)


## The ravine's flights (WorldLanes: the stamp cuts the ground to them): per arm a deep run at `floor_y` and a climb to the ground at its
## end, the arm shortened while any of it would come within 16 m of a way. Returns [[from, to (Vector3, floors)]...] for the dressing.
func _gulf(c: Vector2, floor_y: float) -> Array:
	var segs: Array = []
	for ai in GULF_ARMS.size():
		var arm: Array = GULF_ARMS[ai]
		var u := Vector2(sd.x, sd.z).rotated(float(arm[0])) * (1.0 if ai == 0 else -1.0)
		var deep := float(arm[1])
		var full := float(arm[2])
		while full > deep + 8.0:
			var clear := true
			for q in 8:
				if RealmLayout.path_dist(c + u * (deep + (full - deep) * float(q + 1) / 8.0)) < GULF_HALF + 10.0:
					clear = false
					break
			if clear:
				break
			full -= 4.0
		var m := c + u * deep
		var e := c + u * full
		var a3 := Vector3(c.x, floor_y, c.y)
		var m3 := Vector3(m.x, floor_y, m.y)
		var e3 := Vector3(e.x, WK.h(e.x, e.y) + 0.2, e.y)
		WorldLanes.register_flight("chain_span_gulf_%d_deep" % ai, a3, m3, GULF_HALF)
		WorldLanes.register_flight("chain_span_gulf_%d_climb" % ai, m3, e3, GULF_HALF)
		segs.append([a3, m3])
		segs.append([m3, e3])
	return segs


## The gulf's walls: cliff modules (the library's own: rock_baked) along both sides of every segment, faces turned in, from the floor to
## the lip; fallen blocks on its floor; a cold mist low in it.
func _gulf_dress(segs: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7313
	var made := 0
	for sg: Array in segs:
		var a3: Vector3 = sg[0]
		var b3: Vector3 = sg[1]
		var run := Vector2(b3.x - a3.x, b3.z - a3.z)
		var ln := run.length()
		var u := run / maxf(ln, 0.001)
		var n := int(ceilf(ln / 7.0))
		for i in n:
			var t := (float(i) + 0.5) / float(n)
			var fl := lerpf(a3.y, b3.y, t)
			for sg2: float in [-1.0, 1.0]:
				var side := Vector2(-u.y, u.x) * sg2
				var p := Vector2(a3.x, a3.z) + run * t + side * (GULF_HALF + 1.6 + rng.randf_range(-0.6, 0.6))
				var lip := WK.h(p.x + side.x * 4.0, p.y + side.y * 4.0)        # the ground beyond the wall (the uncut lip)
				var ht := lip - fl + 0.8
				if ht < 2.0:
					continue                                                      # the climb's last metres: no wall to dress
				var face := -side                                                 # into the gulf
				var b := Basis(Vector3.UP, atan2(face.x, face.y) + rng.randf_range(-0.18, 0.18))
				var mesh := RockKit.cliff(made + i, Vector3(rng.randf_range(7.5, 9.5), ht, 3.6), "granite")
				RockKit.spawn(k.host, mesh, Transform3D(b, Vector3(p.x, fl - 0.6, p.y)), true)
				made += 1
		if a3.y == b3.y:
			for j in 3:
				var q := Vector2(a3.x, a3.z) + run * rng.randf() + Vector2(-u.y, u.x) * rng.randf_range(-GULF_HALF + 1.0, GULF_HALF - 1.0)
				var sz := Vector3(rng.randf_range(1.6, 3.2), rng.randf_range(1.0, 2.2), rng.randf_range(1.4, 2.8))
				RockKit.spawn(k.host, RockKit.boulder(rng.randi(), sz, "granite"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(q.x, a3.y - 0.3, q.y)), true)
	if not segs.is_empty():
		var f0: Vector3 = (segs[0] as Array)[0]
		var mist := LM.fog(k.host, "GulfMist", f0 + Vector3.UP * 3.0, Vector3(GULF_HALF * 2.6, 6.0, 60.0), Color(0.16, 0.2, 0.26), Color(0.0, 0.01, 0.02), 0.05)
		mist.global_basis = Basis(Vector3.UP, atan2(sd.x, sd.z))          # (its long axis along the gulf)
	print("WONDER chain_span gulf: %d wall modules" % made)


## Deck point at fraction t along the span, `lat` across, `up` above the deck line (sagging).
func _pt(t: float, lat: float, up: float) -> Vector3:
	var u := 2.0 * t - 1.0
	return a + d * (t * LEN) + sd * lat + Vector3.UP * (up - SAG * (1.0 - u * u))


## The four pier fires in their cressets, the keeper's brazier, the lamps in every other lantern, the keeper's chest.
func _fires() -> void:
	for at: Vector3 in [a, a + d * LEN]:
		for s: float in [-1.0, 1.0]:
			var p := at + sd * (s * 3.8)
			k.fire(Vector3(p.x, yd + 9.5 + 1.3, p.z), 1.5, 3.0)
	k.fire(_pt(0.5, -3.4, 0.0) + Vector3.UP * 1.0, 1.1, 2.4)
	for i in 6:
		var t := (float(i) + 0.5) / 6.0
		for s: float in [-1.0, 1.0]:
			if (i + (0 if s < 0.0 else 1)) % 2 == 0:
				k.lamp(_pt(t, s * 2.45, 0.75), Color(1.0, 0.68, 0.38), 0.9, 7.5)
	k.chest("chain_span_keeper", "iron", _pt(0.5, 3.6, 0.0), atan2(-sd.x, -sd.z), {"grave_ash": 14, "grave_iron": 2, "relic_fragment": 1})
