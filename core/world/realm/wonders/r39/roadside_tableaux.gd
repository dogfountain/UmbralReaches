extends RefCounted
## ROADSIDE STORIES (the world pass): thirty small scenes beside the Realm's ways, each told in objects, so a walk along any
## road passes something that happened: an overturned cart with its load spilled and its ox's bones, a wayside shrine
## with offerings and a candle, a gibbet with its cage and a lantern, a toll post whose keeper is gone, an abandoned camp,
## a pilgrims' cairn hung with lanterns, a pilgrim's grave, a resting place under a fingerpost. Found by walking every way
## (RealmLayout.PATHS) every ~45 m and trying a spot 9 or 12 m off it on either side: dry, unclaimed ground (WK.span: 3 m of relief
## at most over 10 m, WK.site_hit), 60 m apart at least; the kind follows a hash of the spot. Every piece stands on the ground
## under it (the modelled props seat themselves, WK.prop; the kit's few pieces take the height where they stand), so a slope is no
## reason to refuse a spot. Each scene is its own kit (one set of meshes, faded at 140 m), reserves its ground, carries its own
## light (a lantern or a fire with a distance fade), and a third of them hold a small chest. Build-time only.
## (30 Nov, the assets audit: 4 of 30 were ever placed, every one on a 10 x 10 m stone slab that needed 1.5 m of relief at most,
## built of boxes, tubes and beams beside the modelled carts, camps, shrines and cairns.)

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const W2 := preload("res://core/world/props_w2/w2_models.gd")
const COUNT := 30
const KINDS := 8
const STEP := 45.0                      ## metres walked along a way between tries
const RELIEF := 3.0                     ## metres of ground relief a scene's 10 m square may have
const HUT := Vector2(-4.7, 0.3)         ## the toll hut's middle in the scene's frame (its door toward +x)
const SELF := "res://core/world/realm/wonders/r39/roadside_tableaux.gd"

var _placed: Array[Vector2] = []


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6007
	var n := 0
	var tries := 0
	var t_rej := {}
	var bare: Array = []                       # the ways the walk leaves without a scene
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		var n0 := n
		var to_next := rng.randf_range(20.0, 45.0)
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg := a.distance_to(b)
			if seg < 0.1:
				continue
			var t := (b - a) / seg
			var at := 0.0
			while to_next <= seg - at and n < COUNT:
				at += to_next
				to_next = STEP
				var p := a + t * at
				var first := 1.0 if rng.randf() < 0.5 else -1.0
				for off: Vector2 in [Vector2(first, 9.0), Vector2(-first, 9.0), Vector2(first, 12.0), Vector2(-first, 12.0)]:
					tries += 1
					if _try(root, p + Vector2(-t.y, t.x) * off.x * off.y, p, n, rng, t_rej):
						n += 1
						break
			to_next -= seg - at
		if n == n0:
			bare.append(pts)
	# the bare ones (the far west's tracks run over broken ground: a spot every 45 m seldom took) are walked again every 12 m for one each
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 6008
	for pts: Array in bare:
		var got := false
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var steps := int(a.distance_to(b) / 12.0)
			for j in steps:
				if got or n >= COUNT:
					break
				var p := a.lerp(b, (float(j) + 0.5) / float(steps))
				var side := (b - a).normalized().orthogonal() * (1.0 if (i + j) % 2 == 0 else -1.0)
				for off: float in [9.0, -9.0, 13.0, -13.0]:
					tries += 1
					if _try(root, p + side * off, p, n, rng2, t_rej):
						n += 1
						got = true
						break
	print("WONDER roadside_tableaux: %d scenes (%d spots tried); rejected: %s" % [n, tries, WK.rejected(t_rej)])


## A scene at `c` beside the way's point `w`. Its frame: local +z looks at the way (what faces the passer-by stands toward +z).
func _try(root: Node, c: Vector2, w: Vector2, n: int, rng: RandomNumberGenerator, rej: Dictionary) -> bool:
	for q: Vector2 in _placed:
		if q.distance_to(c) < 60.0:
			return WK.rej(rej, "spacing")
	if WK.in_town(c):
		return WK.rej(rej, "town")
	if RealmLayout.path_dist(c) < 6.0:
		return WK.rej(rej, "way")
	var sp := WK.span(c, Vector2(5.0, 5.0), 0.0)
	if sp.x == INF:
		return WK.rej(rej, "water")
	if sp.y - sp.x > RELIEF:
		return WK.rej(rej, "relief")
	if WK.site_hit(Rect2(c - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 2.0):
		return WK.rej(rej, "site")
	_placed.append(c)
	var k := WK.new()
	k.setup(root, "Roadside%d" % n, 6100 + n)
	WK.reserve("wonder_roadside_%d" % n, c, Vector2(4.5, 4.5), 0.0, sp.x, sp.y + 6.0, 0.0)
	var to_way := (w - c).normalized()
	var yaw := atan2(to_way.x, to_way.y) + rng.randf_range(-0.3, 0.3)
	var o := Vector3(c.x, WK.h(c.x, c.y), c.y)
	var b := Basis(Vector3.UP, yaw)
	var kind := _fit_kind(int(absi(hash(Vector2i(roundi(c.x), roundi(c.y)))) % KINDS), o, b)
	if not k.cached(WK.fp(SELF, [o, yaw, kind, n, WK.tsig(c, 6.0)])):
		match kind:
			0: _cart(k, o, b, yaw, n)
			1: _shrine(k, o, b, yaw, n)
			2: _gibbet(k, o, b, yaw)
			3: _toll(k, o, b, yaw, n, w)
			4: _camp(k, o, b, yaw, n)
			5: _cairn(k, o, b, yaw)
			6: _grave(k, o, b, yaw, n)
			_: _rest(k, o, b, yaw)
	if kind == 3:
		_toll_hut(k, o, b)                     # (a W2 model with its own collider: placed on every build, outside the kit's cache)
	k.commit(140.0)
	return true


## The kind the hash gave, or another where the land will not take it: a tent and a bedroll are wide and level (one stood on a lip, its
## front feet 1.2 m in the air) and so is the toll's hut (one was dug 1.5 m into the slope behind it): a cairn and a resting place,
## all small pieces each on its own ground, go there instead.
func _fit_kind(kind: int, o: Vector3, b: Basis) -> int:
	if kind == 4 and (_rise(o, b, Vector2(-3.6, -1.6), Vector2(1.9, 1.7)) > 0.45 or _rise(o, b, Vector2(-1.4, -1.3), Vector2(1.0, 0.5)) > 0.25):
		return 5
	if kind == 3 and (_rise(o, b, HUT, Vector2(2.9, 2.9)) > 1.0 or _rise(o, b, Vector2(-2.4, HUT.y), Vector2(2.4, 1.0)) > 0.5):
		return 7
	return kind


## How far the land rises under a piece `half` wide and deep at `at` in the scene's frame.
func _rise(o: Vector3, b: Basis, at: Vector2, half: Vector2) -> float:
	var lo := INF
	var hi := -INF
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var y := _g(o, b, Vector3(at.x + half.x * x, 0.0, at.y + half.y * z)).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return hi - lo


## A point of the scene: `l` in its frame (x across, z along), at the ground there plus l.y.
static func _g(o: Vector3, b: Basis, l: Vector3) -> Vector3:
	var q := o + b * Vector3(l.x, 0.0, l.z)
	return Vector3(q.x, WK.h(q.x, q.z) + l.y, q.z)


func _chest(k, id: String, at: Vector3, yaw: float, n: int) -> void:
	if n % 3 == 0:
		k.chest("roadside_%d" % n, "wood", at, yaw, {"grave_ash": 6 + n % 5, "grave_iron": 1})


func _cart(k, o: Vector3, b: Basis, yaw: float, n: int) -> void:
	# the overturned cart (props/lore_cart_broken_*.glb), its load spilled round it, a wheel off, its ox's bones
	var load_kind: String = ["hay", "sacks", "none"][n % 3]
	k.prop("lore_cart_broken_" + load_kind, _g(o, b, Vector3(0.0, 0.0, 0.0)), yaw + 0.25, 3.9)
	k.prop_xf("lore_wheel", Transform3D(b * Basis(Vector3.FORWARD, PI * 0.5) * Basis(Vector3.UP, 0.4), _g(o, b, Vector3(2.8, 0.12, 1.6))))
	k.prop("barrel_tipped", _g(o, b, Vector3(-2.4, 0.0, 1.5)), yaw + 1.1, 1.0)
	k.prop("barrel", _g(o, b, Vector3(-3.3, 0.0, 0.1)), yaw + 0.5, 0.9, true)
	k.prop("crate_broken", _g(o, b, Vector3(2.6, 0.0, -1.4)), yaw + 0.3, 0.7)
	k.prop("crate", _g(o, b, Vector3(1.6, 0.0, -2.4)), yaw + 0.9, 0.75)
	for j in 3:
		k.prop("sack_open" if j == 1 else "sack", _g(o, b, Vector3(-1.4 + 0.7 * float(j), 0.0, -2.0 - 0.3 * float(j))), yaw + float(j), 0.55)
	# the ox's carcass fallen on its side, half sunk: the spine along x, the up-side ribs (ossuary_bones.glb's curved Rib, its
	# head at the spine) arching over to +z and slumped outward each its own way, the down-side ribs flat under it to -z
	var arched := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)        # the rib's bulge up, its chord across the spine
	for i in 8:
		k.kit.append_mesh("bone_cm", OssKit.bone_mesh(2), Transform3D(b * Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD).scaled(Vector3.ONE * 2.0), _g(o, b, Vector3(3.1 + 0.26 * float(i), -0.03, 2.6))))
	for i in 7:
		var sp := _g(o, b, Vector3(3.3 + 0.24 * float(i), -0.07, 2.6))
		var rs := 2.2 + 0.6 * sin(float(i) / 6.0 * PI)                    # the longest mid-chest
		var up := b * Basis(Vector3.UP, 0.22 + 0.12 * sin(float(i) * 2.3)) * Basis(Vector3.RIGHT, 0.3 + 0.8 * fposmod(float(i) * 0.618, 1.0)) * arched   # swept tailward, slumped
		k.kit.append_mesh("bone_cm", OssKit.bone_mesh(1), Transform3D(up.scaled(Vector3.ONE * rs), sp + up * Vector3(0.0, 0.0, 0.09 * rs)))
		if i % 2 == 0:
			var dn := b * Basis(Vector3.UP, PI + 0.3 * sin(float(i) * 1.7))
			k.kit.append_mesh("bone_cm", OssKit.bone_mesh(1), Transform3D(dn.scaled(Vector3.ONE * rs), sp + Vector3.UP * 0.07 + dn * Vector3(0.0, 0.0, 0.09 * rs)))
	k.prop_xf("ox_skull", Transform3D(b * Basis(Vector3.UP, 0.4), _g(o, b, Vector3(5.4, 0.0, 2.9))))      # (modelled: it was a bone-white box)
	k.lamp(_g(o, b, Vector3(1.0, 1.8, 0.0)), Color(0.9, 0.65, 0.4), 0.5, 5.0)
	_chest(k, "cart", _g(o, b, Vector3(-1.2, 0.0, -1.8)), yaw, n)


func _shrine(k, o: Vector3, b: Basis, yaw: float, n: int) -> void:
	# a wayside shrine (props/hw_shrine.glb, Hearthward's: its roofed niche with a saint in it), or on every other one a saint on a
	# plinth in the open (props/lore_saint_<n>.glb on lore_plinth_block.glb); both face the way (the models' front is their -z, as
	# hearthward_pieces.gd and lore_models.gd lay them); candles and an offering fire at the foot, a banner
	var face := Basis(Vector3.UP, yaw + PI)
	var saint := "lore_saint_%d" % ((n / 2) % 4)
	k.kit.visual = false
	if n % 2 == 0:
		var sx: Transform3D = k.prop("hw_shrine", _g(o, b, Vector3.ZERO), yaw + PI, 3.5)
		k.kit.box("stone_big", sx * Vector3(0.0, 1.7, 0.6), Vector3(3.1, 3.4, 1.4), b, true, 0.9)
		k.prop_xf(saint, Transform3D(face, sx * Vector3(0.0, 0.8, 0.4)), false)
	else:
		var pl: Transform3D = k.prop("lore_plinth_block", _g(o, b, Vector3.ZERO), yaw, 1.2)
		var top: Vector3 = pl * Vector3(0.0, 1.0, 0.0)
		k.prop_xf(saint, Transform3D(face, top), false)
		k.kit.box("stone_big", top + Vector3.DOWN * 0.5, Vector3(1.1, 1.0, 1.1), b, true, 0.9)
	k.kit.visual = true
	for i in 6:
		var a := TAU * float(i) / 6.0
		(k.kit.candles[1] as Array).append(Transform3D(Basis.IDENTITY, _g(o, b, Vector3(cos(a) * 1.2, 0.0, 2.0 + sin(a) * 0.4))))      # the kit's candles (they were wax boxes)
	k.fire(_g(o, b, Vector3(0.0, 0.1, 2.2)), 0.35, 1.2)
	# (the banner on a post of its own: it hung in the air beside the shrine)
	var hung := _g(o, b, Vector3(-1.9, 3.0, 0.3))
	k.beam("wood_big", _g(o, b, Vector3(-1.9, -0.4, 0.25)), hung + b * Vector3(0.0, 0.18, -0.05), 0.12, 0.12, true, 0.7)
	Dress.banner(k, hung, b * Vector3(0.0, 0.0, 1.0), 1.4, 2.2, b * Vector3(-1.0, 0.0, 0.0))


func _gibbet(k, o: Vector3, b: Basis, yaw: float) -> void:
	var g := _g(o, b, Vector3.ZERO)
	k.tube("wood_big", g + Vector3.DOWN * 0.6, g + Vector3.UP * 6.0, 0.22, 0.18, 6, true, 0.7)
	k.beam("wood_big", g + Vector3.UP * 5.8, g + b * Vector3(2.4, 5.8, 0.0), 0.2, 0.2, false, 0.7)
	k.beam("wood_big", g + b * Vector3(0.0, 4.6, 0.0), g + b * Vector3(1.6, 5.6, 0.0), 0.14, 0.14, false, 0.7)
	Dress.chain(k, g + b * Vector3(2.2, 5.8, 0.0), g + b * Vector3(2.2, 4.4, 0.0), 0.05, 0.12)
	var cc := g + b * Vector3(2.2, 3.6, 0.0)
	for i in 6:
		var a := TAU * float(i) / 6.0
		k.beam("iron", cc + b * Vector3(cos(a) * 0.38, -0.7, sin(a) * 0.38), cc + b * Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3), 0.06, 0.06, false, 0.55)
	for y: float in [-0.7, 0.0, 0.7]:
		k.tube("iron", cc + Vector3.UP * y, cc + Vector3.UP * (y + 0.05), 0.4, 0.4, 8, false, 0.55)
	# what is left in the cage: the skull and long bones (the kit's own, 1 Dec: it was a 0.26 m bone-white cube on a slab)
	k.kit.skull(cc + Vector3.UP * 0.3, yaw + 0.4, 1.0, 0, 0.3)
	for i in 3:
		k.kit.bone(cc + Vector3(0.06 * float(i - 1), -0.25 - 0.12 * float(i), 0.04 * float(i % 2)), b * Basis(Vector3.RIGHT, 0.2 * float(i - 1)), 0, false)
	k.kit.lantern(g + b * Vector3(0.0, 4.4, 0.35), Vector3(0.26, 0.38, 0.26), b)       # a lantern on the post
	k.lamp(g + b * Vector3(0.0, 4.4, 0.35), Color(1.0, 0.68, 0.38), 1.1, 8.0)
	k.prop("lore_rubble_a_p", _g(o, b, Vector3(1.0, 0.0, 1.6)), yaw + 0.7, 1.8)
	k.prop("sig_wreath_stake", _g(o, b, Vector3(-1.6, 0.0, 1.1)), yaw, 2.2, true)


func _toll(k, o: Vector3, b: Basis, yaw: float, n: int, w: Vector2) -> void:
	# the keeper's watch hut is a W2 model (_toll_hut); the barrier pole raised, its post, a notice board, a lamp post, a barrel
	# the barrier stands at the way's edge and its pole goes up over the way (it stood on the hut's doorstep, 9 m from the road, and
	# reached out along it), high enough for a rider to pass under
	var to_way := (w - Vector2(o.x, o.z)).normalized()
	var e := Vector2(o.x, o.z)
	for i in 40:
		if RealmLayout.path_dist(e) <= 0.9:
			break
		e += to_way * 0.3
	var foot := Vector3(e.x, WK.h(e.x, e.y), e.y)
	k.tube("wood_big", foot + Vector3.DOWN * 0.4, foot + Vector3.UP * 1.35, 0.13, 0.12, 6, true, 0.7)
	var pole := (Vector3(to_way.x, 0.0, to_way.y) * 2.6 + Vector3.UP * 4.1).normalized()
	var pivot := foot + Vector3.UP * 1.2 + Vector3(-to_way.y, 0.0, to_way.x) * 0.18                                     # (beside the post, not through it)
	k.beam("wood_big", pivot - pole * 1.1, pivot + pole * 4.6, 0.14, 0.14, false, 0.75)
	k.prop("sig_notice_board", _g(o, b, Vector3(2.0, 0.0, -2.4)), yaw + 0.2, 2.0)
	k.prop("lore_lamp_post_lit", _g(o, b, Vector3(-0.4, 0.0, 1.6)), yaw, 2.5, true)
	k.lamp(_g(o, b, Vector3(-0.4, 2.0, 1.1)), Color(1.0, 0.66, 0.36), 0.9, 6.0)
	Dress.barrel(k, _g(o, b, Vector3(-1.6, 0.0, -2.4)), yaw)
	_chest(k, "toll", _g(o, b, Vector3(1.0, 0.0, 1.4)), yaw + PI, n)


## The toll's watch hut (props_w2/weirford_watch_hut.glb: its collision and lit window are its own). Its plinth goes 1.2 m down: the
## floor stands level with the land's upper side, less a hand (on the lowest ground the turf behind it reached its back window).
func _toll_hut(k, o: Vector3, b: Basis) -> void:
	var low := INF
	var high := -INF
	for q: Vector2 in [Vector2(-7.6, -2.6), Vector2(-1.8, -2.6), Vector2(-7.6, 3.2), Vector2(-1.8, 3.2), HUT]:
		var y := _g(o, b, Vector3(q.x, 0.0, q.y)).y
		low = minf(low, y)
		high = maxf(high, y)
	low = maxf(low, high - 0.25)
	var at := o + b * Vector3(HUT.x, 0.0, HUT.y)
	W2.place(k.host, "weirford_watch_hut.glb", Transform3D(b * Basis(Vector3.UP, PI * 0.5), Vector3(at.x, low + 0.05, at.z)), {"name": "Model_toll_hut", "lod": [50.0, 120.0], "far": 150.0})


func _camp(k, o: Vector3, b: Basis, yaw: float, n: int) -> void:
	# an abandoned camp: the fire ring and bedroll (Dress.camp), a tent, a spit over the fire, a log to sit on, a drying rack
	Dress.camp(k, _g(o, b, Vector3.ZERO), yaw)
	k.prop("camp_tent", _g(o, b, Vector3(-3.6, 0.0, -1.6)), yaw + 0.2, 3.7)
	k.prop("camp_spit", _g(o, b, Vector3.ZERO), yaw, 1.9)
	k.prop("camp_log", _g(o, b, Vector3(0.4, 0.0, 1.7)), yaw + 0.1, 1.4)
	k.prop("camp_rack", _g(o, b, Vector3(2.2, 0.0, -2.6)), yaw - 0.4, 2.2)
	_chest(k, "camp", _g(o, b, Vector3(-3.2, 0.0, 0.3)), yaw, n)


func _cairn(k, o: Vector3, b: Basis, yaw: float) -> void:
	# a pilgrims' cairn (props/sig_cairn_stack.glb, at 1.4 times: 3.4 m), five stakes round it with a lantern on each, a rope from each
	# stake's head up to the cairn's (the ropes' ends and the lanterns hung on nothing), a small fire
	var g := _g(o, b, Vector3.ZERO)
	k.prop("sig_cairn_stack", g, yaw, 3.4, true)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.22                     # (between the small cairn and the fire)
		var out := b * Vector3(cos(a), 0.0, sin(a))
		var foot := _g(o, b, Vector3(cos(a) * 1.9, 0.0, sin(a) * 1.9))
		var head := foot + Vector3.UP * 2.5
		k.tube("wood_big", foot + Vector3.DOWN * 0.4, head, 0.06, 0.045, 5, true, 0.65)
		Dress.rope(k, g + Vector3.UP * 3.25, head + Vector3.DOWN * 0.06, 0.12, 0.03, "wood_big", 3)
		var arm := head + Vector3.DOWN * 0.18
		k.beam("iron", arm, arm + out * 0.32, 0.03, 0.03, false, 0.6)
		var hp := arm + out * 0.3 + Vector3.DOWN * 0.32
		k.kit.box("iron", hp + Vector3.UP * 0.24, Vector3(0.03, 0.18, 0.03), Basis.IDENTITY, false, 0.6)
		k.kit.lantern(hp, Vector3(0.24, 0.32, 0.24), b)
		if i % 2 == 0:
			k.lamp(hp, Color(1.0, 0.68, 0.38), 0.7, 6.0)
	k.prop("lore_cairn_stack", _g(o, b, Vector3(1.3, 0.0, 1.2)), yaw + 1.0, 0.6, true)
	k.fire(_g(o, b, Vector3(1.8, 0.1, -0.6)), 0.5, 1.2)


func _grave(k, o: Vector3, b: Basis, yaw: float, n: int) -> void:
	# a pilgrim buried where they fell: the grave (props/wayside_grave_pilgrim.glb), a wreath on a stake, a lantern left lit, a staff
	k.prop("wayside_grave_pilgrim", _g(o, b, Vector3.ZERO), yaw, 2.3)
	k.prop("sig_wreath_stake", _g(o, b, Vector3(0.0, 0.0, -1.7)), yaw, 2.2, true)
	k.prop("lore_lamp_post_lit", _g(o, b, Vector3(1.1, 0.0, -1.4)), yaw + PI, 2.5, true)
	k.lamp(_g(o, b, Vector3(1.1, 2.0, -0.9)), Color(1.0, 0.68, 0.38), 0.7, 6.0)
	var sa := _g(o, b, Vector3(-0.8, -0.2, 1.0))
	k.tube("wood_big", sa, sa + b * Vector3(0.2, 1.7, -0.3), 0.04, 0.035, 5, false, 0.7)        # the pilgrim's staff, stuck in the earth
	_chest(k, "grave", _g(o, b, Vector3(-1.4, 0.0, -0.6)), yaw, n)


func _rest(k, o: Vector3, b: Basis, yaw: float) -> void:
	# a resting place: a waystone, a fingerpost, a bench and a fire ring, a lamp post
	k.prop("lore_waystone", _g(o, b, Vector3(0.0, 0.0, 0.0)), yaw, 1.84, true)
	k.prop("fingerpost", _g(o, b, Vector3(1.6, 0.0, -0.6)), yaw + 0.3, 2.7, true)
	k.prop("lore_bench", _g(o, b, Vector3(-1.4, 0.0, 1.2)), yaw + PI, 1.6)
	k.prop("wayside_fire_ring_b", _g(o, b, Vector3(0.6, 0.0, 2.6)), yaw, 1.6)
	k.fire(_g(o, b, Vector3(0.6, 0.12, 2.6)), 0.5, 1.3)
