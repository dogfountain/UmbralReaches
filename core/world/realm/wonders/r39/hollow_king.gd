extends RefCounted
## THE HOLLOW KING (the world pass): a dead oak 44 m tall in the Southwood, older than the Order, taller than anything the
## wood has grown since, its crown a black antler against the stars and a fire burning in the fork.
## Lore: the charcoal burners' camps stand round it because they believe nothing that cuts it down lives. It died
## standing. The root-folk (nobody knows who) took the hollow for a hall, hung lamps in its limbs and built their
## houses into its roots.
##   - the trunk: a 12-sided shaft 16 m round at the root tapering to 8 m at the fork, bark in flat facets; a doorway
##     in the south face opens on the hollow (a round hall inside, a fire, a chest, seats of root)
##   - the roots: eight buttresses running out and down; the houses stand between them (four, each walk-in: planked
##     walls, a pitched roof, a door, lit windows, a lamp; one holds a chest)
##   - the stair: 28 short flights (three 0.36 m steps each) wind round the trunk from the door to a deck in the fork (railed,
##     30.5 m up);
##     the deck is ringed with a rail, carries a cresset fire and a chest, and looks over the whole Southwood
##   - the crown: nine limbs, forked and drooping, hung with lanterns (lit glass on iron wire)
## One fixed site in the Southwood (SITE, WK.place_first reads its relief), levelled by a terrace so the houses stand flat.
## Modelled (22 Nov): the trunk, roots and crown are ONE sculpt (art/models/wonder_hollow_king.glb, tools/blender/wonder_hollow_king.py:
## fissured bark, buttress roots gripping the terrace, the hollow and its door, the forked crown, its own HollowKing-colonly); the root
## houses, stair flights with their rails, landings, the deck's boards, the cresset and the lanterns are props (tools/blender/
## hollow_king_props.py -> art/models/props/hk_*.glb). The kit keeps what is walked on (its colliders for the hall's wall and floor, the roots, the
## flights, landings, deck and the houses are unchanged, their visuals off where a model stands: kit.visual), the hall's floor, the lit windows,
## the fires, lamps, chests and the dressing.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")
const BODY := "wonder_hollow_king.glb"
const RUN := 4.6                        ## the stair flight model's run (hk_flight_*.glb)

const SITE := Vector2(321.0, 508.5)     ## where it stands: in the Southwood (a fixed spot, its ground levelled by a terrace)
const RAD := 26.0
const STAIR_N := 28                     ## the flights round the trunk
const STAIR_RISE := 1.08                ## each flight's rise (three 0.36 m steps)
const DECK_Y := 0.3 + STAIR_N * STAIR_RISE      ## the deck in the fork: the stair's last height (30.54 m)
const ARRIVE := Vector2(100.0, 160.0)   ## the bearings (degrees) where the stair arrives on the deck: no boards, no strands there
## The sculpt's bark where the six cracks run: [angle (rad), height, surface radius] at six points each, measured from
## wonder_hollow_king.glb (a ray from outside to the bark mesh; rerun the measure if the sculpt changes)
const CRACKS := [
	[Vector3(0.0, 6.0, 7.47), Vector3(0.059, 7.2, 7.3), Vector3(0.013, 8.4, 6.79), Vector3(0.107, 9.6, 6.65), Vector3(0.061, 10.8, 6.14), Vector3(0.12, 12.0, 6.03)],
	[Vector3(1.05, 9.0, 6.22), Vector3(1.109, 10.2, 6.23), Vector3(1.063, 11.4, 5.43), Vector3(1.157, 12.6, 5.43), Vector3(1.111, 13.8, 5.67), Vector3(1.17, 15.0, 5.33)],
	[Vector3(2.1, 12.0, 5.88), Vector3(2.159, 13.2, 5.76), Vector3(2.113, 14.4, 5.64), Vector3(2.207, 15.6, 5.54), Vector3(2.161, 16.8, 5.39), Vector3(2.22, 18.0, 4.87)],
	[Vector3(3.15, 15.0, 5.7), Vector3(3.209, 16.2, 5.59), Vector3(3.163, 17.4, 5.53), Vector3(3.257, 18.6, 5.61), Vector3(3.211, 19.8, 5.65), Vector3(3.27, 21.0, 5.66)],
	[Vector3(4.2, 18.0, 5.2), Vector3(4.259, 19.2, 5.05), Vector3(4.213, 20.4, 5.74), Vector3(4.307, 21.6, 4.79), Vector3(4.261, 22.8, 4.96), Vector3(4.32, 24.0, 5.15)],
	[Vector3(5.25, 21.0, 5.18), Vector3(5.309, 22.2, 4.77), Vector3(5.263, 23.4, 4.64), Vector3(5.357, 24.6, 4.37), Vector3(5.311, 25.8, 4.84), Vector3(5.37, 27.0, 4.49)],
]
## The bark's radius under the fungus brackets (five columns at 0.8 + 1.1 i rad, three heights 4 + 5 j + i m each), measured likewise.
const FUNGUS_R := [[7.92, 6.97, 5.18], [8.8, 6.33, 5.69], [8.0, 5.88, 5.68], [7.99, 5.74, 5.53], [7.83, 5.15, 5.43]]
const SELF := "res://core/world/realm/wonders/r39/hollow_king.gd"
const DOOR := 0.0                       ## the doorway's bearing (+x)
## the trunk's profile: [height, radius]
const PROFILE := [[0.0, 8.2], [3.0, 7.0], [10.0, 5.9], [20.0, 5.1], [30.0, 4.5], [38.0, 4.0], [44.0, 3.2]]

var k: WK
var c := Vector2.ZERO
var gy := 0.0


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _r(y: float) -> float:
	for i in PROFILE.size() - 1:
		var a: Array = PROFILE[i]
		var b: Array = PROFILE[i + 1]
		if y <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (y - float(a[0])) / (float(b[0]) - float(a[0])))
	return 3.2


func _p(ang: float, rad: float, y: float) -> Vector3:
	return Vector3(c.x + cos(ang) * rad, gy + y, c.y + sin(ang) * rad)


func _run(root: Node) -> void:
	var f := WK.place_first([SITE], Vector2(RAD, RAD), [0.0], 6.0, true)      # fixed: in the Southwood (its yaws and relief are only read)
	c = f.pos
	gy = lerpf(float(f.lo), float(f.hi), 0.5)
	WorldLanes.register_terrace("wonder_hollow_king", c, RAD, gy)
	WorldLanes.register_lane("hollow_king_door_way", [c + Vector2(26.0, 0.0), c + Vector2(7.0, 0.0)], 2.6)      # scatter keeps off the doorway's approach
	k = WK.new()
	k.setup(root, "HollowKing", 4417)
	k.poi("hollow_king", "The Hollow King", "it died standing, and something lit it", "southwood")
	if not k.cached(WK.fp(SELF, [c, gy, WK.tsig(c, 26.0)])):
		_trunk()
		_roots()
		_houses()
		_stair()
		_dress()
	_skin(k.model(BODY, Transform3D(Basis.IDENTITY, Vector3(c.x, gy, c.y))))
	_models()                                                                # (outside the cached part: the models are placed on every build)
	var n: int = k.commit()
	# the hall's reverb box reaches its inner shell (6.1 m: _trunk), so the sound does not open up half a metre short of the wall
	var hp: Array[Vector3] = [_p(0.0, 0.0, 0.0) + Vector3(-6.1, 0.2, -6.1), _p(0.0, 0.0, 0.0) + Vector3(6.1, 8.0, 6.1)]
	WK.acoustic(hp, "cave", "hollow")
	k.beacon(_p(0.0, 0.0, 42.0), Color(1.0, 0.7, 0.4), 1.6, 12.0, 400.0)
	print("WONDER hollow_king at %s ground %.1f: %d meshes, %d fires, %d lights, %d chests" % [c, gy, n, k.fires, k.lights, k.chests])


# --- the trunk and the hollow ---------------------------------------------------------------------------

func _trunk() -> void:
	var door := atan2(-cos(DOOR), -sin(DOOR))
	var gap := Vector2(door - 0.2, door + 0.2)
	k.kit.visual = false                                      # the sculpt is the bark (its own colliders serve the shaft); the kit keeps the hall's wall, ceiling and frame as colliders
	var ys := [-3.0, 0.0, 3.0, 5.4, 10.0, 20.0, 30.0, 38.0, 44.0]
	for i in ys.size() - 1:
		var y0: float = ys[i]
		var y1: float = ys[i + 1]
		var r0 := _r(maxf(y0, 0.0))
		var r1 := _r(y1)
		var low := y1 <= 5.4
		k.tube("bark", _p(0.0, 0.0, y0), _p(0.0, 0.0, y1), r0, r1, 12, false, 0.85 + 0.1 * float(i % 3), gap if low and y0 >= 0.0 else Vector2(1.0, -1.0), i == ys.size() - 2, -PI / 12.0)
	# the hollow: an inner shell, a floor, a ceiling; the doorway's frame
	k.tube("bark", _p(0.0, 0.0, 0.0), _p(0.0, 0.0, 5.4), 6.1, 5.6, 12, true, 0.55, gap, false, -PI / 12.0, true)
	k.disc("bark", _p(0.0, 0.0, 5.4), 5.6, 12, false, true, 0.5)
	for s: float in [-1.0, 1.0]:
		var ja := DOOR + s * 0.27
		k.beam("wood_big", _p(ja, 7.3, 0.2), _p(ja, 7.3, 5.4), 0.9, 0.9, true, 0.9)
	k.beam("wood_big", _p(DOOR - 0.27, 7.3, 5.4), _p(DOOR + 0.27, 7.3, 5.4), 1.0, 1.0, true, 0.9)
	# inside: seats of root (the sculpt's), a fire, the chest, lamps
	for i in 5:
		var a := 1.1 + 0.85 * float(i)
		if absf(wrapf(a - DOOR, -PI, PI)) < 0.8:
			continue
		var sp := _p(a, 4.6, 0.3)
		k.kit.box("bark", sp + Vector3.UP * 0.4, Vector3(1.6, 0.8, 1.1), Basis(Vector3.UP, -a), true, 0.9)
	k.kit.visual = true
	# the hall's floor stays the kit's. (TA10, place 004: at 6.2 m its rim stood out of the sculpt's bark between the roots, a fan of
	# twelve plank wedges seen from below on the north side, "jumbled planks"; the shell inside the bark is 6.1 .. 5.6)
	k.disc("wood_big", _p(0.0, 0.0, 0.3), 5.7, 12, true, true, 0.8)
	k.fire(_p(0.0, 0.0, 0.5), 1.0, 2.2)
	k.kit.box("dark", _p(0.0, 0.0, 0.5) + Vector3.DOWN * 0.1, Vector3(1.8, 0.4, 1.8), Basis.IDENTITY, false, 0.5)
	k.lamp(_p(0.0, 0.0, 3.8), Color(1.0, 0.66, 0.36), 1.6, 9.0)
	k.chest("hollow_king_root", "reliquary", _p(2.0 + PI, 4.0, 0.3), -PI * 0.5, {"grave_ash": 20, "grave_iron": 3, "relic_fragment": 2})


# --- roots and houses -----------------------------------------------------------------------------------

func _roots() -> void:
	k.kit.visual = false                                      # the roots are the sculpt's; the kit's buttresses stay as the colliders the stair was connection-checked against
	for i in 8:
		var a := float(i) * PI * 0.25 + PI * 0.125
		var rr := 1.0 + 0.12 * sin(float(i) * 2.3)
		# (connection check: the buttress crowned at 9 m and 2.6 thick stood right across the stair's lane (r 8-9) at the flights 9-10,
		# so every flight above was an island; it springs from the trunk lower and keeps under the treads)
		var pts := [_p(a, 6.4, 6.4), _p(a, 8.6 * rr, 2.6), _p(a, 11.0 * rr, 0.9), _p(a, 16.5 * rr, -0.5)]
		var rad := [2.3, 1.8, 1.3, 0.6]
		for j in 3:
			k.tube("bark", pts[j] as Vector3, pts[j + 1] as Vector3, float(rad[j]), float(rad[j + 1]), 6, j == 0, 0.8 + 0.1 * float(j))
		# a thinner root creeping on along the ground
		k.tube("bark", pts[3] as Vector3, _p(a + 0.25, 22.0, -0.8), 0.6, 0.15, 5, false, 0.75)
	k.kit.visual = true


## Four walk-in houses between the roots: a planked box 5 x 4.2 and 2.6 high, a pitched roof, a doorway on the
## side away from the trunk, a lit window each side, a lamp; a lantern hung over the door.
func _houses() -> void:
	var angs := [PI * 0.5, PI, PI * 1.25, PI * 1.75]
	for i in 4:
		var a: float = float(angs[i])
		var cen := _p(a, 15.0 + float(i % 2) * 2.0, 0.0)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP)
		var b := Basis(side, Vector3.UP, out)
		var hw := 2.5
		var hd := 2.1
		var wh := 2.7
		# the house is a model (hk_house.glb); the kit keeps its colliders: floor, back wall, side walls, the front wall with a door gap, the lintel, the roof
		k.kit.visual = false
		k.kit.box("wood_big", cen + Vector3.UP * -0.05, Vector3(hw * 2.0 + 0.6, 0.4, hd * 2.0 + 0.6), b, true, 0.85)      # (connection check: its top stood 0.54 m over the terrace, more than a step; now 0.15)
		k.kit.box("wood_big", cen - out * hd + Vector3.UP * (wh * 0.5 + 0.15), Vector3(hw * 2.0, wh, 0.3), b, true, 0.95)
		for s: float in [-1.0, 1.0]:
			k.kit.box("wood_big", cen + side * (s * hw) + Vector3.UP * (wh * 0.5 + 0.15), Vector3(0.3, wh, hd * 2.0), b, true, 0.95)
			k.kit.box("wood_big", cen + out * hd + side * (s * (hw * 0.5 + 0.45)) + Vector3.UP * (wh * 0.5 + 0.15), Vector3(hw - 0.9, wh, 0.3), b, true, 0.95)
			k.kit.visual = true
			k.window(cen + side * (s * (hw + 0.17)) + Vector3.UP * 1.1, out, side * s, 1.0, 1.0)
			k.kit.visual = false
		k.kit.box("wood_big", cen + out * hd + Vector3.UP * (wh + 0.05), Vector3(1.8, 0.6, 0.35), b, true, 0.9)
		# the roof's colliders: two planes meeting over the ridge (the model's pitched slate)
		for s: float in [-1.0, 1.0]:
			var tilt := Basis(out, -s * 0.62) * b
			k.kit.box("slate", cen + side * (s * hw * 0.5) + Vector3.UP * (wh + 0.9), Vector3(hw * 1.25, 0.22, hd * 2.0 + 0.8), tilt, true, 0.85)
		k.kit.visual = true
		var lit := cen + Vector3.UP * 1.7
		k.lamp(lit, Color(1.0, 0.68, 0.38), 1.3, 8.0)
		if i == 1:
			k.chest("hollow_king_house", "wood", cen + Vector3.UP * 0.4 - out * (hd - 0.9) + side * 1.2, a, {"grave_ash": 9, "grave_iron": 1})
		# a path of flat stones from the door to the trunk's door side
		for j in 3:
			k.kit.box("floor", cen + out * (hd + 1.2 + 1.3 * float(j)) + Vector3.UP * -0.05, Vector3(1.4, 0.2, 1.1), Basis(Vector3.UP, a + 0.3 * float(j)), false, 0.85)


# --- the stair ------------------------------------------------------------------------------------------

## The flights' geometry: [{p0, p1, a0, a1, out}] (out = the rail's side) and the height the stair ends at (the deck's).
func _flights() -> Array:
	var out_l: Array = []
	var th0 := PI * 0.25
	var y := 0.3
	var dth := PI / 6.0
	for i in STAIR_N:
		var a0 := th0 + dth * float(i)
		var a1 := a0 + dth
		var y1 := y + STAIR_RISE
		var p0 := _p(a0, _r(y) + 2.3, y)
		var p1 := _p(a1, _r(y1) + 2.3, y1)
		var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
		var side := dir.cross(Vector3.UP)
		var oo := Vector3(cos(a0), 0.0, sin(a0))
		out_l.append({"p0": p0, "p1": p1, "a0": a0, "a1": a1, "out": side if side.dot(oo) > 0.0 else -side, "i": i})
		y = y1
	return out_l


func _stair() -> void:
	var y := DECK_Y
	# the flights, landings and rails are models (_models); the kit keeps their colliders (the smooth ramp under each flight, the landing, the rail beams)
	k.kit.visual = false
	for f: Dictionary in _flights():
		var p0: Vector3 = f.p0
		var p1: Vector3 = f.p1
		var out_s: Vector3 = f.out
		k.kit.stairs("wood_big", p0, p1, 2.4, 3, p0.y - 0.9)
		# a square landing where each flight turns into the next: two flights 30 degrees apart touch only at a point, and the
		# navigation mesh (the walker) found every flight an island (connection check)
		k.kit.box("wood_big", p1 + Vector3.DOWN * 0.16, Vector3(2.6, 0.32, 2.6), Basis(Vector3.UP, -(float(f.a0) + float(f.a1)) * 0.5), true, 0.9)
		# rail on the outer edge, with a post at the joint
		k.beam("wood_big", p0 + out_s * 1.25 + Vector3.UP * 1.0, p1 + out_s * 1.25 + Vector3.UP * 1.0, 0.12, 0.12, true, 0.85)
		if int(f.i) % 4 == 3:
			k.kit.visual = true
			k.lamp(p1 + out_s * 1.4 + Vector3.UP * 1.4, Color(1.0, 0.66, 0.34), 0.9, 6.5)
			k.kit.visual = false
	# the deck in the fork: a 12-gon ring of boards round the trunk at the stair's last height, railed (models: _models)
	var dy := y
	var rd := _r(dy)
	for i in 12:
		var a := TAU * float(i) / 12.0
		var deg := fposmod(rad_to_deg(a), 360.0)
		if deg > ARRIVE.x and deg < ARRIVE.y:
			continue                              # the stair arrives here: the boards start where it ends
		k.kit.box("wood_big", _p(a, rd + 1.5, dy - 0.15), Vector3(5.6, 0.3, 3.4), Basis(Vector3.UP, -a - PI * 0.5), true, 0.92)
	var cx := _p(PI * 0.5, rd + 1.5, dy)
	k.kit.box("iron", cx + Vector3.UP * 0.35, Vector3(1.8, 0.7, 1.8), Basis.IDENTITY, true, 0.7)
	k.kit.visual = true
	k.fire(cx + Vector3.UP * 0.8, 2.4, 3.6)
	k.chest("hollow_king_crown", "reliquary", _p(PI * 1.5, rd + 1.5, dy + 0.15), -PI * 0.5, {"grave_ash": 26, "grave_iron": 4, "relic_fragment": 3})


## The model placements, the kit's own (the stair's flights, landings, the deck's boards, the houses, the lanterns).
func _models() -> void:
	var angs := [PI * 0.5, PI, PI * 1.25, PI * 1.75]
	for i in 4:
		var a: float = float(angs[i])
		var cen := _p(a, 15.0 + float(i % 2) * 2.0, 0.0)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP)
		var b := Basis(side, Vector3.UP, out)
		_prop("hk_house.glb", Transform3D(b, cen))
		_prop("hk_lantern.glb", Transform3D(b.scaled(Vector3(0.733, 0.85, 0.733)), cen + out * 2.55 + Vector3.UP * 2.8 + side * 1.1))
	for f: Dictionary in _flights():
		var p0: Vector3 = f.p0
		var p1: Vector3 = f.p1
		var out_s: Vector3 = f.out
		var run := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
		var dir := run.normalized()
		var side := dir.cross(Vector3.UP)
		var file := "hk_flight_r.glb" if out_s.dot(side) > 0.0 else "hk_flight_l.glb"
		_prop(file, Transform3D(Basis(side, Vector3.UP, dir * (run.length() / RUN)), p0))
		_prop("hk_landing.glb", Transform3D(Basis(Vector3.UP, -(float(f.a0) + float(f.a1)) * 0.5), p1))
		if int(f.i) % 4 == 3:
			_prop("hk_lantern.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 0.8, 0.8)), p1 + out_s * 1.4 + Vector3.UP * 1.25))
	var dy := DECK_Y
	var rd := _r(dy)
	for i in 12:
		var a := TAU * float(i) / 12.0
		var deg := fposmod(rad_to_deg(a), 360.0)
		if deg > ARRIVE.x and deg < ARRIVE.y:
			continue
		_prop("hk_deck.glb", Transform3D(Basis(Vector3.UP, -a - PI * 0.5), _p(a, rd + 1.5, dy - 0.15)))
	_prop("hk_cresset.glb", Transform3D(Basis.IDENTITY, _p(PI * 0.5, rd + 1.5, dy)))
	for i in 9:
		var a := TAU * float(i) / 9.0 + 0.3
		var h0 := 30.0 + 5.0 * float(i % 3)
		var r0 := _r(h0)
		var m2 := _p(a + 0.15, r0 + 15.0 + 3.0 * float(i % 3), h0 + 12.0 + 3.0 * float(i % 2))
		var m3 := _p(a + 0.3, r0 + 21.0, h0 + 8.0 + 4.0 * float(i % 3))
		var hang := m2 + (m3 - m2) * 0.4
		# lanterns hung from the limbs on wire: lit glass (light scan: the lantern's own glass is the source)
		_prop("hk_wire.glb", Transform3D(Basis.IDENTITY, hang))
		_prop("hk_lantern.glb", Transform3D(Basis(Vector3.UP, a).scaled(Vector3(1.133, 1.15, 1.133)), hang + Vector3.DOWN * 2.35))


func _prop(file: String, xf: Transform3D) -> void:
	var root := k.model("props/" + file, xf)
	_glass(root)


## The sculpt's bark takes the kit's bark material; a lantern's `lampglass` the realm's lit glass.
func _skin(root: Node3D) -> void:
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).contains("__bark"):
			mi.material_override = _bark2()


## The sculpt's bark, both sides drawn (29 Nov, the invisible-triangle tour): a few branch tips are folded and open at their
## seams, and the sky showed through slivers of them. Its own copy, so the realm's other bark keeps culling its backs.
static var _bark_two: StandardMaterial3D = null


static func _bark2() -> StandardMaterial3D:
	if _bark_two == null:
		_bark_two = (OssKit.mat("bark") as StandardMaterial3D).duplicate() as StandardMaterial3D
		_bark_two.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _bark_two


func _glass(root: Node3D) -> void:
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).contains("__lampglass"):
			mi.material_override = LitGlass.mat("lamp")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- secondary forms -----------------------------------------------------------------------------------

func _dress() -> void:
	Dress.camp(k, _p(-0.5, 11.0, 0.0), 0.4)
	Dress.rubble(k, _p(PI * 1.5, 11.0, 0.0), 5.0, 14, "bark")
	Dress.rubble(k, _p(PI * 0.7, 12.0, 0.0), 4.0, 10, "bark")
	for i in 4:
		var a := [PI * 0.5, PI, PI * 1.25, PI * 1.75][i] as float
		var cen := _p(a, 15.0 + float(i % 2) * 2.0, 0.0)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := out.cross(Vector3.UP)
		Dress.barrel(k, cen + out * 3.6 + side * 2.2, a, 1.0)
		Dress.crate(k, cen + out * 3.8 - side * 2.0, a + 0.4, 0.8)
		Dress.rope(k, cen + out * 2.0 + Vector3.UP * 3.3 + side * 2.0, cen + out * 2.0 + Vector3.UP * 3.3 - side * 2.0, 0.5)
		Dress.strands(k, cen - out * 2.1 + Vector3.UP * 3.6 - side * 2.4, cen - out * 2.1 + Vector3.UP * 3.6 + side * 2.4, 6, 1.6)
	# ropes from the stair's lamps to the root houses, and strands under the crown deck and the limbs
	for i in 12:
		var a := TAU * float(i) / 12.0
		if fposmod(rad_to_deg(a), 360.0) > ARRIVE.x and fposmod(rad_to_deg(a), 360.0) < ARRIVE.y:
			continue
		Dress.strands(k, _p(a - 0.15, 7.6, 30.2), _p(a + 0.15, 7.6, 30.2), 3, 3.2)
	for i in 9:
		# root strands hang from the limbs themselves (grounding check: they hung from points of empty air 36 m up beside the limbs)
		var a := TAU * float(i) / 9.0 + 0.3
		var h0 := 30.0 + 5.0 * float(i % 3)
		var r0 := _r(h0)
		var m1 := _p(a, r0 + 7.0, h0 + 7.0 + 2.0 * float(i % 2))
		var m2 := _p(a + 0.15, r0 + 15.0 + 3.0 * float(i % 3), h0 + 12.0 + 3.0 * float(i % 2))
		Dress.strands(k, m1.lerp(m2, 0.1), m1.lerp(m2, 0.9), 6, 4.5)
	# the cracks and the bracket fungus sit ON the sculpt's bark: CRACKS and FUNGUS_R are its surface, measured from the model (30 Nov,
	# the assets audit: laid at 7.0-7.2 m from the axis, where the bark is 4.4-8.8 m, they hung up to 2.5 m in the air or sank in it)
	for cr: Array in CRACKS:
		var pts: Array = []
		var nrms: Array = []
		for q: Vector3 in cr:
			var out := Vector3(cos(q.x), 0.0, sin(q.x))
			pts.append(_p(q.x, q.z + 0.02, q.y))
			nrms.append(out)
		Dress.streak(k, pts, nrms, 0.2)
	for i in 5:
		var a := 0.8 + float(i) * 1.1
		for j in 3:
			var w := 1.0 - 0.15 * float(j)
			# a bracket's width runs out from the bark (its local x is radial): its inner 0.2 m in the bark, the rest standing proud
			var p := _p(a, float((FUNGUS_R[i] as Array)[j]) + w * 0.5 - 0.2, 4.0 + 5.0 * float(j) + float(i))
			# bracket fungus on the trunk (props/bracket_fungus.glb, 1 Dec: it was a pale box): its back edge in the bark, its shelf out
			var fb := Basis(Vector3.UP, -a)
			k.prop_xf("bracket_fungus", Transform3D((fb * Basis(Vector3.UP, PI * 0.5)).scaled_local(Vector3(0.7, 1.4, (w - 0.1) / 0.35)), p - fb.x * (w * 0.5 - 0.2)), false)
