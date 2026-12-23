extends RefCounted
## THE SLEEPER (the world pass): a colossus of the Order, 80 m long, lying on its back on the heather of the Far Reaches.
## Lore: the Order raised a warden of stone to stand over the road. When the sky began to turn it lay down to sleep
## and did not stand again; its furnace-heart still burns, and it holds a fire in its open hand for whoever
## is still walking. From afar: a crown of stone spikes, a bonfire cupped in a hand and a beacon over the face.
## Inside: a wound in the flank (stairs up from the ground) opens on the heart-hall, a vaulted chamber 24 m long
## round a furnace on a dais (a chest beside it); two flights climb inside the chest to a hole in the roof; the roof
## is a deck with oculi; the neck leads up steps to the head, the right arm lies out across the heather as a 34 m
## bridge to the open hand (a bonfire in a basin, a second chest, the fingers curled round it).
## It lies at a fixed spot (SITE, YAW, in the Southwood) on land with 4 m of relief under it, clear of every other place and way; the
## sculpt's skirt reaches 7.6 m under the datum, into the ground everywhere. (It lay at (225, 490), across a ridge 10 m high, over the
## Burners' Ruin: its legs, chest and head hung 3 to 8 m in the air.)
## Its BODY is one sculpt (art/models/wonder_sleeper.glb, tools/blender/wonder_sleeper.py; Luke, 22 Nov: "The sleeper looks so
## ugly and if the orange is suppose to be lava it's terrible"): a signed-distance colossus with the hollow hall, the wound, the
## slits, the decks, the elbow's and the chin's steps, the flue and the crown carved in it; its collision is its own decimated
## copy (Sleeper-colonly). Its fire is the realm's one lava: seams at the joints and fissures spreading from the heart, the eyes,
## the visor's breaths, the flue's mouth and the bowl in the hand, drawn by sleeper_body.gdshader from the model's UV (seam,
## heat). The kit keeps the hall's floor, the flights (their colliders over the sculpt's carved steps), the landing, the ribs,
## the dais and its furnace, the lit slits, the fires, lamps, chests and the dressing.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const BODY_SHADER := preload("res://core/world/realm/wonders/r39/sleeper_body.gdshader")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")

const SITE := Vector2(178.0, 540.0)             ## the body frame's origin (the waist), world xz
const YAW := 1.81                               ## the body frame's turn: the head lies east, the feet west, the open hand north
const SELF := "res://core/world/realm/wonders/r39/the_sleeper.gd"
## The ground it lies on: [x, z, radius] in the body's frame, the legs, the trunk with its left arm, the head, the right arm and the hand.
const LIES := [[0.0, -39.0, 13.0], [0.0, -25.0, 13.0], [-3.0, -8.0, 18.0], [-2.0, 10.0, 20.0], [-2.0, 24.0, 20.0], [0.0, 42.0, 16.0], [23.0, 22.0, 10.0], [42.0, 21.0, 14.0]]

var k: WK
var o := Vector2.ZERO                           ## the body frame's origin (world xz)
var yaw := 0.0
var y0 := 0.0                                   ## the floor datum: above every bit of ground under the body
var rot := Basis.IDENTITY


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _p(x: float, y: float, z: float) -> Vector3:
	var q := rot * Vector3(x, 0.0, z)
	return Vector3(o.x + q.x, y0 + y, o.y + q.z)


## A footing-deep block in the body's frame (the hall's floor, the dais, the wound's sill): x0..x1 across, z0..z1 along, top `top` over the datum; its foot goes down
## into the ground (the lowest of nine samples), so the colossus lies on the land, not over it.
func _seg(key: String, x0: float, x1: float, z0: float, z1: float, top: float, shade := 1.0, bottom := NAN) -> void:
	var lo := INF
	for i in 3:
		for j in 3:
			var pw := _p(lerpf(x0, x1, float(i) / 2.0), 0.0, lerpf(z0, z1, float(j) / 2.0))
			lo = minf(lo, WK.h(pw.x, pw.z))
	var bot := (lo - 0.9) if is_nan(bottom) else y0 + bottom
	var ytop := y0 + top
	var c := _p((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
	k.kit.box(key, Vector3(c.x, (bot + ytop) * 0.5, c.z), Vector3(x1 - x0, ytop - bot, z1 - z0), Basis(Vector3.UP, yaw), true, shade)


## A block floating at a height (a slab, a lintel): from y_lo to y_hi over the datum.
func _slab(key: String, x0: float, x1: float, z0: float, z1: float, y_lo: float, y_hi: float, shade := 1.0) -> void:
	var c := _p((x0 + x1) * 0.5, (y_lo + y_hi) * 0.5, (z0 + z1) * 0.5)
	k.kit.box(key, c, Vector3(x1 - x0, y_hi - y_lo, z1 - z0), Basis(Vector3.UP, yaw), true, shade)


## A flight from a to b: the kit's own steps at WK.RISER where it draws them (`visual` on), the sculpt's carved steps' count (0.36 m)
## where the kit lays only the collider under them.
func _flight(key: String, a: Vector3, b: Vector3, width: float, base: float) -> void:
	var rise := absf(b.y - a.y)
	var steps := maxi(3, int(ceilf(rise / (WK.RISER if k.kit.visual else 0.36))))
	k.kit.stairs(key, a, b, width, steps, y0 + base)


func _run(root: Node) -> void:
	o = SITE
	yaw = YAW
	rot = Basis(Vector3.UP, yaw)
	# the datum: a hand over the highest ground in the heart-hall, so its floor (0.3 over the datum) covers the land
	var hi := -INF
	for i in 11:
		for j in 15:
			var q := _p(-9.5 + 1.9 * float(i), 0.0, -1.0 + 1.93 * float(j))
			hi = maxf(hi, WK.h(q.x, q.z))
	y0 = hi + 0.3
	k = WK.new()
	k.setup(root, "TheSleeper", 3901)
	var reg := WK.region_at(o)
	k.poi("sleeper", "The Sleeper", "it lay down to sleep, and its heart never went out", reg if reg != "" else "kingsbarrows")
	for i in LIES.size():
		var e: Array = LIES[i]
		var at := _p(float(e[0]), 0.0, float(e[1]))
		WorldLanes.register_zone("wonder_sleeper_%d" % i, Vector2(at.x, at.z), float(e[2]), y0, y0 + 60.0)       # kept clear, never cut
	if not k.cached(WK.fp(SELF, [o, yaw, y0, WK.tsig(o, 60.0)])):
		_torso()
		_arms()
		_head()
		_dress()
	_skin(k.model("wonder_sleeper.glb", Transform3D(rot, Vector3(o.x, y0, o.y))))
	_furnace(_p(3.5, 1.8, 17.0))                                         # (outside the cached part: the models are placed on every build)
	var n: int = k.commit()
	var hp: Array[Vector3] = [_p(-9.0, 0.0, 0.0), _p(9.0, 10.0, 0.0), _p(-9.0, 10.0, 26.0), _p(9.0, 0.0, 26.0)]
	WK.acoustic(hp, "hall", "heart-hall")
	k.beacon(_p(0.0, 14.0, 40.0), Color(1.0, 0.72, 0.42), 1.4, 14.0, 380.0)
	print("WONDER the_sleeper at %s yaw %.2f datum %.1f: %d meshes, %d fires, %d lights, %d chests" % [o, yaw, y0, n, k.fires, k.lights, k.chests])


# --- the heart-hall -------------------------------------------------------------------------------------

func _torso() -> void:
	var fl := 0.3
	_seg("floor", -9.0, 9.0, 0.0, 26.0, fl, 0.9)                          # the hall's floor
	k.fire(_p(5.0, 24.25, 13.5), 2.0, 2.6)                             # (the flanks, the deck, its well and oculi and the flue are the sculpt's) the flue's mouth burns on its pool of lava: a flame above the body, seen from the road
	# ribs under the roof, and a cross-beam with the hung lamps; the two that would cross the roof's well end at its edges (whole, they
	# lay across the second flight at chest height, and nobody reached the roof)
	for zi in 4:
		var bz := 4.0 + 6.0 * float(zi)
		if zi < 2:
			_slab("wood_big", -9.6, -6.9, bz, bz + 0.7, 9.3, 10.0, 0.9)
			_slab("wood_big", -2.0, 9.6, bz, bz + 0.7, 9.3, 10.0, 0.9)
		else:
			_slab("wood_big", -9.6, 9.6, bz, bz + 0.7, 9.3, 10.0, 0.9)      # (into the flanks: the check found them standing 0.3 m short of the walls)
	# the two flights: A runs up the west side to a landing, B comes back through the roof's well
	var a0 := _p(-6.5, fl, 2.5)
	var a1 := _p(-6.5, 5.6, 17.0)
	_flight("stone_big", a0, a1, 2.2, fl)
	_slab("stone_big", -9.0, -3.0, 17.0, 20.5, fl, 5.6, 0.95)           # the landing
	var b0 := _p(-4.2, 5.6, 18.0)
	var b1 := _p(-4.2, 10.9, 3.4)
	_flight("stone_big", b0, b1, 2.2, 5.6)
	# the heart: a dais, a furnace of glowing facets over a fire basin, a chest beside it
	_seg("ruin_big", 0.0, 7.0, 13.0, 21.0, 1.3, 0.9, 0.0)
	_seg("stone_big", 0.6, 6.4, 13.6, 20.4, 1.8, 1.0, 0.0)
	var hc := _p(3.5, 3.4, 17.0)
	# the heart's furnace is a modelled drum (_furnace, polish_hearths.py; it was a glowing cube on its corner over four iron sticks): the flame stands on its chimney
	k.fire(_p(3.5, 4.7, 17.0), 1.0, 1.7)
	k.lamp(hc + Vector3.UP * 0.8, Color(1.0, 0.5, 0.24), 2.4, 15.0)
	var cp := _p(5.9, 1.8, 14.2)
	k.chest("sleeper_heart", "reliquary", cp, yaw + PI, {"grave_ash": 22, "grave_iron": 3, "relic_fragment": 2})
	# lamps down the hall, braziers by the wound, lit slits in the flanks
	k.lamp(_p(-3.0, 8.4, 6.0), Color(1.0, 0.68, 0.4), 1.1, 9.0)
	k.lamp(_p(0.0, 8.4, 22.0), Color(1.0, 0.68, 0.4), 1.1, 9.0)
	k.fire(_p(8.0, 0.3, 8.5), 0.6, 1.3)
	for zi in 4:
		var wz := 3.0 + 6.5 * float(zi)
		k.window(_p(-8.95, 5.2, wz), rot * Vector3(0.0, 0.0, 1.0), rot * Vector3(1.0, 0.0, 0.0), 1.3, 3.0)
		k.window(_p(-10.4, 5.2, wz), rot * Vector3(0.0, 0.0, 1.0), rot * Vector3(-1.0, 0.0, 0.0), 1.3, 3.0)      # the lit slit seen from outside: a pane in its depth
		if absf(wz - 8.5) > 3.6 and wz < 20.0:                                # (the east slit at 22.5 lies under the shoulder: not cut)
			k.window(_p(10.4, 5.2, wz), rot * Vector3(0.0, 0.0, 1.0), rot * Vector3(1.0, 0.0, 0.0), 1.3, 3.0)
	# the wound's sill, and the stair up to it from the ground east of the flank
	_seg("floor", 9.0, 11.0, 6.0, 11.0, fl, 0.9)
	var g0 := WK.h(_p(20.0, 0.0, 8.5).x, _p(20.0, 0.0, 8.5).z)
	var steps := maxi(3, int(ceilf((y0 + fl - g0 + 0.2) / WK.RISER)))
	var run := float(steps) * 0.55
	var lo_s := _p(11.0 + run, 0.0, 8.5)
	var g1 := WK.h(lo_s.x, lo_s.z)
	k.kit.stairs("stone_big", Vector3(lo_s.x, g1 - 0.2, lo_s.z), _p(11.0, fl, 8.5), 3.2, steps, g1 - 1.5)
	k.fire(_p(12.0, fl + 1.0, 5.2), 0.8, 1.5)
	k.fire(_p(12.0, fl + 1.0, 11.8), 0.8, 1.5)


## The furnace model at the dais top `at`, its mouth turned to the hall's west stair (the way in).
func _furnace(at: Vector3) -> void:
	var b := Basis(Vector3.UP, yaw + PI)
	var root := k.model("sleeper_hearths.glb", Transform3D(b, at - b.x * 5.0))      # (the file is a sheet of two: the furnace stands 5 m along x in it)
	if root == null:
		return
	_glow(root)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		if not String(n.name).begins_with("Furnace") and not String(n.name).contains("-colonly"):
			n.get_parent().remove_child(n)
			n.free()


## The sculpt's body: the hewn stone and the one lava (sleeper_body.gdshader) on `__body`; the furnace's `wax` parts (its gem, its
## mouth) all molten in the same look.
static var _body_mat: ShaderMaterial
static var _lava_mat: ShaderMaterial

static func _mat(molten: bool) -> ShaderMaterial:
	if _body_mat == null:
		var hewn := WestKit.mat("hewn")
		for i in 2:
			var m := ShaderMaterial.new()
			m.shader = BODY_SHADER
			m.set_shader_parameter("albedo_tex", hewn.albedo_texture)
			m.set_shader_parameter("normal_tex", hewn.normal_texture)
			m.set_shader_parameter("orm_tex", hewn.ao_texture)
			m.set_shader_parameter("force_lava", float(i))
			m.set_shader_parameter("tile", WK.TILE_COLOSSAL)      # (the colossal tier's courses, from the one table; it fell to the shader's 4 m)
			if i == 0:
				_body_mat = m
			else:
				_lava_mat = m
	return _lava_mat if molten else _body_mat


func _skin(root: Node3D) -> void:
	_glow(root)
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).contains("__body"):
			mi.material_override = _mat(false)


func _glow(root: Node3D) -> void:
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).contains("__wax"):
			mi.material_override = _mat(true)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- the arms -------------------------------------------------------------------------------------------

func _arms() -> void:
	k.kit.visual = false                                                  # the elbow's steps are the sculpt's: the flight's collider only
	_flight("stone_big", _p(18.0, 11.0, 22.0), _p(23.0, 9.0, 22.0), 5.0, 8.0)
	var bc := _p(41.0, 9.65, 22.0)                                        # the floor of the sculpt's bowl in the palm
	k.kit.visual = true
	k.fire(bc + Vector3.UP * 0.05, 3.4, 4.2)
	# (24 Nov, the placement audit: at (37, 9, 27) the chest stood off the hand's edge with nothing under it for 6 m; it sits in the
	# palm now, 2.6 m short of the bowl toward the wrist, on the palm's floor (GroundFollow seats it on the sculpt's collider))
	k.chest("sleeper_hand", "iron", _p(38.4, 9.65, 22.4), yaw + PI * 0.6, {"grave_ash": 12, "grave_iron": 2})
	k.lamp(bc + Vector3.UP * 3.0, Color(1.0, 0.6, 0.3), 2.6, 24.0)


# --- the neck and the head -----------------------------------------------------------------------------

func _head() -> void:
	k.kit.visual = false                                                  # the chin's steps are the sculpt's: the flight's collider only
	_flight("stone_big", _p(0.0, 11.0, 28.5), _p(0.0, 14.2, 35.0), 3.0, 10.6)
	k.kit.visual = true
	for s: float in [-1.0, 1.0]:
		k.lamp(_p(s * 3.6, 16.4, 44.0), Color(1.0, 0.62, 0.3), 1.2, 8.0)    # over the eyes (pools of the lava, the sculpt's)
	k.fire(_p(0.0, 14.2, 47.5), 1.4, 2.0)                                 # a small fire on the face plate: the sleeper's brow lit


# --- secondary forms: rubble, ivy, banners, chains, cracks, a looters' camp -----------------------------------

func _g(x: float, z: float) -> Vector3:
	var p := _p(x, 0.0, z)
	return Vector3(p.x, WK.h(p.x, p.z), p.z)


func _dress() -> void:
	for q: Vector3 in [Vector3(-5.0, 0.0, -44.0), Vector3(5.0, 0.0, -45.0), Vector3(-14.0, 0.0, -20.0), Vector3(15.0, 0.0, -14.0), Vector3(-21.0, 0.0, 12.0), Vector3(40.0, 0.0, 6.0)]:
		Dress.rubble(k, _g(q.x, q.z), 4.5, 12, "ruin_big")
	Dress.camp(k, _g(21.0, 3.0), yaw + 0.6)
	Dress.rope(k, _p(15.0, 5.0, 3.0), _p(15.0, 5.0, 9.0), 0.4)
	Dress.strands(k, _p(23.0, 8.8, 18.5), _p(34.0, 8.8, 18.5), 9, 5.5)
	Dress.strands(k, _p(8.0, 10.85, 4.0), _p(8.0, 10.85, 16.0), 7, 8.0)       # over the deck's rounded edges (x 8: y 10.86)
	Dress.strands(k, _p(-8.0, 10.85, 13.0), _p(-8.0, 10.85, 25.0), 8, 7.0)
	Dress.chain(k, _p(51.0, 12.6, 16.1), _p(51.0, 12.6, 24.9), 1.3)    # slung between two of the curled fingers' tips
