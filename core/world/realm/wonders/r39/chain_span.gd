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

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const W2 := preload("res://core/world/props_w2/w2_models.gd")

const LEN := 56.0
const SAG := 2.4

var k: WK
var a := Vector3.ZERO                    ## the deck's west end (world, y = deck level)
var d := Vector3.RIGHT                   ## along the span
var sd := Vector3.FORWARD                ## across
var yd := 0.0


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var best := {"pos": Vector2(-495.0, 13.5), "ang": 1.2}          # fixed: the first crossing, in the Lanternwood at (-330, 20)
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
	_fires()
	var tb := a - d * 7.5 + sd * 6.5
	var tg := WK.h(tb.x, tb.z)
	k.lamp(Vector3(tb.x, tg + 2.2, tb.z), Color(1.0, 0.66, 0.36), 1.2, 7.0)
	k.chest("chain_span_toll", "wood", Vector3(tb.x, tg + 0.36, tb.z) + d * 0.9, atan2(-d.x, -d.z), {"grave_ash": 8, "grave_iron": 1})
	var n: int = k.commit()
	var frame := Basis(-sd, Vector3.UP, d)
	var m := W2.place(k.host, "chain_span.glb", Transform3D(frame, a), {"name": "Model_chain_span", "lod": [110.0, 300.0]})
	W2.place(k.host, "chain_span_toll.glb", Transform3D(frame, Vector3(tb.x, tg, tb.z)), {"name": "Model_chain_span_toll", "lod": [60.0, 160.0], "far": 320.0})
	if m != null:
		k.host.set_meta("centre", _pt(0.5, 0.0, 0.0))
		k.host.set_meta("no_surge", true)
		k.host.set_meta("radius", 34.0)
	print("WONDER chain_span at %s deck %.1f: model %s, %d meshes, %d fires, %d lights, %d chests" % [c, yd, m != null, n, k.fires, k.lights, k.chests])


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
