extends RefCounted
## THE WARDENS' LINE (the world pass): six beacon towers along the Pilgrims' Road, west to east, about a hundred metres apart
## (stations 106, 104, 252, 102 and 104 m apart: the long gap is Hearthward's, where the town's own lamps kept the road). Lore:
## the Order's wardens kept the road lit tower to tower, so no pilgrim walked a night in the dark; when the wardens
## were gone the fires went out one by one and the line went dark from the west. The wanderer can light it again.
## Each tower is a stout 10 m keep, 12 m to the roof, built of the Order's big masonry:
##   - a plinth and a door in the west wall (turned to face the road) with a small fire by it, lit slit windows
##   - inside: a hall with a chest, a lamp, and a square stair of four flights wound round the walls
##   - on the roof (a crenellated deck): a cresset that is COLD until the wanderer lights it (E; wardens_cresset.gd):
##     the flame, the warm lights and the far beacon come on, for good (saved); a cold pilot glow shows until then
##   - lighting all six pays out once (ash, iron, relic fragments) and is told in a toast
## Placed by WK.place_first on the first open spot of fixed rows (z 26, 104, 14, 116, 60) at each station, then shifted along the
## line; each door turns to the nearest way (WK.way_dir) and every tower terraces its ground. Three keeps in turn (wonder_towers.py:
## kept whole; sooted with a broken crown; mossed under a timber hoard), so no two neighbours share an outline. Built once; the unlit
## tower costs a few meshes and one pilot light that fades with distance; past 150 m its own far silhouette stands for it.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Cresset := preload("res://core/world/realm/wonders/r39/wardens_cresset.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")
const LM := preload("res://core/world/realm/landmarks/landmark_kit.gd")
const LitGlass := preload("res://core/world/lit_glass.gd")

const STATIONS := [-338.0, -232.0, -128.0, 124.0, 226.0, 330.0]
const ALLOW := ["lanternwood", "kingsbarrows", "greyfell", "lastlight", "nave", "bellfall", "weirford", "sorrow", "downs"]
const SELF := "res://core/world/realm/wonders/r39/wardens_line.gd"
const KEEPS := ["wonder_wardens_tower.glb", "wonder_wardens_tower_b.glb", "wonder_wardens_tower_c.glb"]    ## tools/blender/wonder_towers.py: one keep in three states (whole; a broken crown; a timber hoard)
## The places no tower may stand on: Saltmarket's and Weirford's yards (WK's), and the Bellfall's works ground.
const SALT_KEEP := 48.0
const WEIR_KEEP := 42.0
const BELLFALL_WORKS := Rect2(465.25, 95.25, 64.0, 38.0)
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const STONE := "wardens_stone.glb"      ## tools/blender/wardens_stone.py: the door stair's step module and the rubble stones
const HI := 4.3                      ## the hall's half width
const WALL := 0.9
const TURF := -0.3                   ## the levelled ground round the keep, in its own frame (y0 is 0.25 over the terrace, the stamp lays the ground 0.05 under it)

var k: WK
var mid := Vector3.ZERO
var rot := Basis.IDENTITY
var y0 := 0.0
var _gmin := 0.0
var _placed_c: Array[Vector2] = []


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _w(x: float, y: float, z: float) -> Vector3:
	return mid + rot * Vector3(x, y, z) + Vector3(0.0, y0, 0.0)


func _blk(key: String, x0: float, x1: float, z0: float, z1: float, y_lo: float, y_hi: float, shade := 1.0, solid := true) -> void:
	k.kit.box(key, _w((x0 + x1) * 0.5, (y_lo + y_hi) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, y_hi - y_lo, z1 - z0), rot, solid, shade)


## The four first-merge spots of a station, then each shifted along the line (x +-14, +-28, +-44): never in a town, at Saltmarket, at Weirford or in the Bellfall.
func _cands(x: float) -> Array:
	var out: Array = []
	var loose: Array = []
	for dx: float in [0.0, 14.0, -14.0, 28.0, -28.0, 44.0, -44.0]:
		for z: float in [26.0, 104.0, 14.0, 116.0, 60.0]:
			var c := Vector2(x + dx, z)
			if (dx != 0.0 and RealmLayout.path_dist(c) < 14.0) or WK.in_town(c, 8.0) or c.distance_to(Vector2(WK.SALTMARKET_YARD.x, WK.SALTMARKET_YARD.y)) < SALT_KEEP \
					or c.distance_to(Vector2(WK.WEIRFORD_YARD.x, WK.WEIRFORD_YARD.y)) < WEIR_KEEP or BELLFALL_WORKS.grow(14.0).has_point(c):
				continue
			# (map audit, 18 Nov: tower 4 stood IN the East March Wall at (152, 104), its room full of the wall's courses;
			# tower 3 against the West Wall's own tower at (-142, 104); towers 5 and 6 20 m apart at the Nave. The line keeps
			# 20 m off the wall and 70 m between its towers)
			loose.append(c)
			if RealmMarch.barrier_dist(c) < 20.0 or _placed_c.any(func(q: Vector2) -> bool: return q.distance_to(c) < 70.0) or WK.site_hit(Rect2(c - Vector2(9.0, 9.0), Vector2(18.0, 18.0)), 1.0):
				continue
			out.append(c)
	return out if not out.is_empty() else loose


func _run(root: Node) -> void:
	var placed := 0
	var meshes := 0
	var fires := 0
	var lights := 0
	# the six spots are searched once and stored (wonder_plan.gd): a warm boot builds on the last picks
	var pk := Plan.key("wardens_line", SELF, ["res://core/world/realm/wonders/r39/wardens_cresset.gd"])
	var stored: Variant = Plan.load_plan(pk, SELF)
	var spots: Array = []
	if stored is Dictionary and ((stored as Dictionary).spots as Array).size() == STATIONS.size():
		spots = (stored as Dictionary).spots
	var warm := not spots.is_empty()
	for i in STATIONS.size():
		var x: float = STATIONS[i]
		var c: Vector2
		var flo: float
		var fhi: float
		if warm:
			var sp: Array = spots[i]
			c = sp[0]
			flo = float(sp[1])
			fhi = float(sp[2])
		else:
			var f := WK.place_first(_cands(x), Vector2(8.0, 8.0), [0.0], 2.5)
			c = f.pos
			_placed_c.append(c)
			flo = float(f.lo)
			fhi = float(f.hi)
			spots.append([c, flo, fhi])
		WorldLanes.register_terrace("wonder_wardens_%d" % (i + 1), c, 9.0, (flo + fhi) * 0.5)
		k = WK.new()                                   # one kit (one set of meshes) per tower: each culls on its own
		k.setup(root, "WardensTower%d" % (i + 1), 6101 + i)
		k.poi("wardens_tower_%d" % (i + 1), "The Wardens' Line", "tower %d of six, dark since the west went out" % (i + 1), WK.region_at(c) if WK.region_at(c) != "" else "road")
		var lv := (flo + fhi) * 0.5
		_tower(i + 1, c, lv, lv)
		var tp: Array[Vector3] = [_w(-4.0, 0.2, -4.0), _w(4.0, 11.0, -4.0), _w(-4.0, 11.0, 4.0), _w(4.0, 0.2, 4.0)]
		WK.acoustic(tp, "hall", "tower", true)          # the plank door in the west wall (wonder_towers.py ward_door)
		meshes += k.commit(0.0)
		# the slits' lit panes and the hall lantern's glass: the Realm's clear lit glass (1 Dec, W61: the leaded quarries of the kit's
		# "glow" drew as a coarse orange checker filling an arrow slit)
		var glass := k.host.get_node_or_null("Mesh_glow") as MeshInstance3D
		if glass != null:
			glass.material_override = LitGlass.mat("slit")          # (1 Dec: the clear "lamp" glass drew a flat orange panel in the slit)
		k.far(150.0, 0.08)
		fires += k.fires
		lights += k.lights
		placed += 1
	if not warm:
		Plan.save_plan(pk, SELF, {"spots": spots})
	print("WONDER wardens_line: %d of %d towers, %d meshes, %d fires, %d lights" % [placed, STATIONS.size(), meshes, fires, lights])


func _tower(no: int, c: Vector2, glo: float, ghi: float) -> void:
	# local -x (the door) faces the nearest way (30 Nov, the assets audit: it assumed the road ran straight along z 62 at every
	# station, so the door faced north or south only, and all six keeps stood square to the map)
	var to_road := WK.way_dir(c)
	if to_road == Vector2.ZERO:
		to_road = Vector2(0.0, signf(62.0 - c.y))
	var a := atan2(to_road.y, -to_road.x)
	var v := (no - 1) % KEEPS.size()
	rot = Basis(Vector3.UP, a)
	mid = Vector3(c.x, 0.0, c.y)
	y0 = ghi + 0.25
	_gmin = glo
	var fl := 0.3
	var low := glo - 0.9
	var rise := 2.75
	var dk := fl + 4.0 * rise
	if not k.cached(WK.fp(SELF, [mid, a, y0, no, WK.tsig(c, 14.0)])):
		# the keep's masonry, stair, deck and cresset are a modelled glb (wonder_wardens_tower.glb, tools/blender/wonder_towers.py,
		# placed below); the kit lays the same blocks with its visual off: their collision, stair ramps and solids as before
		k.kit.visual = false
		# the plinth (its top is the hall's floor), a thin floor slab, the four walls (the west one with the door z 0..1.6, 2.9 m high)
		k.kit.box("stone_big", Vector3(mid.x, (low + y0 + fl - 0.04) * 0.5, mid.z), Vector3(11.8, y0 + fl - 0.04 - low, 11.8), rot, true, 0.86)
		_blk("floor", -HI, HI, -HI, HI, fl - 0.04, fl, 0.9)
		var top := 12.5
		_blk("stone_big", -HI - WALL, -HI, -HI - WALL, 0.0, fl, top, 1.0)
		_blk("stone_big", -HI - WALL, -HI, 1.6, HI + WALL, fl, top, 1.0)
		_blk("stone_big", -HI - WALL, -HI, 0.0, 1.6, 2.9, top, 0.96)
		_blk("stone_big", HI, HI + WALL, -HI - WALL, HI + WALL, fl, top, 1.0)
		_blk("stone_big", -HI, HI, -HI - WALL, -HI, fl, top, 1.0)
		_blk("stone_big", -HI, HI, HI, HI + WALL, fl, top, 1.0)
		# the string course: a band round the outer faces only (1 Dec, W61: one slab over the whole keep at 11.0-11.5 capped the well, so
		# the last flight's climber met an invisible ceiling under the open sky and could not step out on the deck)
		var sc := HI + WALL + 0.37
		_blk("ruin_big", -sc, sc, -sc, -HI - WALL, 11.0, 11.5, 0.84)
		_blk("ruin_big", -sc, sc, HI + WALL, sc, 11.0, 11.5, 0.84)
		_blk("ruin_big", -sc, -HI - WALL, -HI - WALL, HI + WALL, 11.0, 11.5, 0.84)
		_blk("ruin_big", HI + WALL, sc, -HI - WALL, HI + WALL, 11.0, 11.5, 0.84)
		# the stair: four flights round the walls, corner landings, the roof deck with the well open over the climb
		_flight(Vector3(-2.5, fl, -3.4), Vector3(2.5, fl + rise, -3.4), 1.8)
		_blk("stone_big", 2.5, HI, -HI, -2.5, fl, fl + rise, 0.95)
		_flight(Vector3(3.4, fl + rise, -2.5), Vector3(3.4, fl + 2.0 * rise, 2.5), 1.8)
		_blk("stone_big", 2.5, HI, 2.5, HI, fl, fl + 2.0 * rise, 0.95)
		_flight(Vector3(2.5, fl + 2.0 * rise, 3.4), Vector3(-2.5, fl + 3.0 * rise, 3.4), 1.8, fl + 2.0 * rise - 0.6)
		_blk("stone_big", -HI, -2.5, 2.5, HI, fl, fl + 3.0 * rise, 0.95)
		_flight(Vector3(-3.4, fl + 3.0 * rise, 2.5), Vector3(-3.4, fl + 4.0 * rise, -2.5), 1.8, fl + 3.0 * rise - 0.6)     # (open beneath: the door is under it)
		_blk("stone_big", -2.5, HI, -HI, HI, dk - 0.7, dk, 0.94)
		_blk("stone_big", -HI, -2.5, -HI, -2.5, dk - 0.7, dk, 0.94)
		# the parapet merlons on the wall tops, corner posts
		# (the broken crown, KEEPS[1]: its +z wall has lost its merlons and the +x +z corner post stands one course high, as the model
		# has them: no solid where nothing is drawn)
		for s: float in [-1.0, 1.0]:
			for q in 5:
				var t := -3.9 + 1.95 * float(q)
				if not (v == 1 and s > 0.0):
					_blk("stone_big", t - 0.7, t + 0.7, s * (HI + WALL * 0.5) - 0.45, s * (HI + WALL * 0.5) + 0.45, top, top + 1.1, 0.98)
				_blk("stone_big", s * (HI + WALL * 0.5) - 0.45, s * (HI + WALL * 0.5) + 0.45, t - 0.7, t + 0.7, top, top + 1.1, 0.98)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var post := 0.6 if (v == 1 and sx > 0.0 and sz > 0.0) else 1.8
				_blk("stone_big", sx * (HI + WALL * 0.5) - 0.7, sx * (HI + WALL * 0.5) + 0.7, sz * (HI + WALL * 0.5) - 0.7, sz * (HI + WALL * 0.5) + 0.7, top, top + post, 0.9)
		k.kit.visual = true
		# windows: lit slits on all four faces at two heights, a lamp in the hall, a fire by the door
		var ex := rot * Vector3(1.0, 0.0, 0.0)
		var ez := rot * Vector3(0.0, 0.0, 1.0)
		# (1 Dec, W61: the pane stood flush on the outer face, a flat orange plate over the slit; set back to the wall's middle, the slit's
		# reveals frame it, and 0.92 x 2.1 its edges and head tuck into the stone round the 0.86 m arched slit)
		var e := HI + WALL * 0.5
		for y: float in [4.3, 7.9]:
			var o := 1.9 if y < 6.0 else -1.9
			k.window(_w(o, y, -e), ex, -ez, 0.92, 2.1)
			k.window(_w(-o, y, e), ex, ez, 0.92, 2.1)
			k.window(_w(e, y, o), ez, ex, 0.92, 2.1)
			k.window(_w(-e, y, -2.6 if y < 6.0 else 3.0), ez, -ex, 0.92, 2.1)
		# (light scan: both lamps had no lantern or flame within 1.2 m) the hall's lamp is a lantern standing on the floor by the chest; the lamp
		# over the door is dropped: the two braziers beside it light that ground
		var hl := _w(-0.7, fl + 0.2, -2.2)
		k.kit.lantern(hl, Vector3(0.26, 0.36, 0.26), rot)
		k.lamp(hl + Vector3.UP * 0.25, Color(1.0, 0.66, 0.36), 1.1, 9.0)
		# the two door cressets: the modelled iron cresset (props/lamp_cresset.glb, its bowl's stone top 1.02 m up) on the turf either side of
		# the stair, clear of its cheeks (z -0.9 .. 2.5), its fire in the bowl, a solid of the kit's for its collider (30 Nov, the assets audit:
		# they were 0.7 m iron cubes)
		for cz: float in [3.05, -1.45]:
			var cx := _stand("lamp_cresset", Vector3(-HI - WALL - 1.3, TURF, cz), a, 1.13)
			var bowl := cx * Vector3(0.0, 1.02, 0.0)
			k.fire(bowl, 0.55, 1.5, false)
			k.kit.visual = false
			k.kit.box("iron", cx.origin + Vector3.UP * 0.55, Vector3(0.5, 1.1, 0.5), rot, true, 0.7)
			k.kit.visual = true
		# the stair outside the door, from the ground up to the sill: the kit lays its ramp and the parapet cheeks' solids (visual off); the
		# steps, skirts and cheeks drawn are wardens_stone.glb's, one per step, placed below (_ground_work)
		var st := _door_stair()
		var slo: Vector3 = st.lo
		var shi: Vector3 = st.hi
		var sn := int(st.n)
		var sbase: float = st.base
		k.kit.visual = false
		k.kit.stairs("stone_big", slo, shi, 2.4, sn, sbase)
		var sdir := ((shi - slo) * Vector3(1.0, 0.0, 1.0)).normalized()
		var sbas := Basis(sdir.cross(Vector3.UP).normalized(), Vector3.UP, sdir)
		var stread := Vector2(shi.x - slo.x, shi.z - slo.z).length() / float(sn)
		for i in sn:
			var stop := slo.y + (shi.y - slo.y) / float(sn) * float(i + 1)        # (not `top`: the roof's top is in this scope)
			var ctr := slo + sdir * (stread * (float(i) + 0.5))
			for sd: float in [-1.0, 1.0]:
				k.kit.box("stone_big", Vector3(ctr.x, (sbase + stop + 0.9) * 0.5, ctr.z) + sbas.x * (sd * 1.45), Vector3(0.5, stop + 0.9 - sbase, stread * 1.02), sbas, true, 0.9)
		k.kit.visual = true
		# a chest in the hall (the sixth tower's is the reliquary)
		var tier := "reliquary" if no == 6 else "wood"
		var loot := {"grave_ash": 22, "grave_iron": 3, "relic_fragment": 2} if no == 6 else {"grave_ash": 7 + no, "grave_iron": 1}
		k.chest("wardens_tower_%d" % no, tier, _w(-1.5, fl, -1.4), a, loot)
		# the cresset on the roof: an iron tripod and basin (its flame is hidden until lit, a cold pilot glow shows until then)
		var cc0 := _w(0.0, dk, 0.0)
		k.kit.visual = false                           # (the glb's cast-iron basin on its footing)
		k.kit.box("iron", cc0 + Vector3.UP * 0.5, Vector3(1.6, 1.0, 1.6), rot, true, 0.7)
		k.kit.visual = true
		_dress(no)
	# (three states of the one keep: kept, sooted with a broken crown, mossed under a timber hoard; the soot is the old beacon's, burned
	# for centuries before the Line went dark, so it is there whether or not the wanderer has lit this one again)
	k.model(KEEPS[v], Transform3D(rot, mid + Vector3(0.0, y0, 0.0)))
	_ground_work(no)
	# the cresset's own nodes (never cached: they are toggled and saved by the player's lighting)
	var cc := _w(0.0, dk, 0.0)
	var flames: Array[Node3D] = k.fire(cc + Vector3.UP * 1.1, 2.8, 4.6, true, true)
	var pilot: OmniLight3D = k.lamp(cc + Vector3.UP * 1.6, Color(0.55, 0.75, 1.0), 0.8, 8.0, true)
	# the cold pilot: a soft blue glow card over the basin, turned to the eye (30 Nov, the assets audit: an unshaded 8-sided sphere,
	# a faceted blue ball on six roofs along the road)
	var pg := MeshInstance3D.new()
	pg.name = "PilotGlow"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 1.1)
	pg.mesh = qm
	pg.material_override = _pilot_mat()
	pg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.host.add_child(pg)
	pg.position = cc + Vector3.UP * 1.4
	var cr: Node3D = Cresset.new()
	cr.name = "Cresset_%d" % no
	cr.set("tower_id", "tower_%d" % no)
	cr.set("tower_no", no)
	cr.set("total", STATIONS.size())
	cr.set("flames", flames)
	var cold: Array[Node3D] = [pilot, pg]
	cr.set("cold", cold)
	cr.set("beacon_at", cc + Vector3.UP * 2.0)
	cr.set("beacon_parent", k.host)
	cr.set_meta(&"keep_rot", rot)                  # (tools/spot_shot.gd keep: views and probes in the keep's own frame)
	k.host.add_child(cr)
	cr.position = cc + Vector3.UP * 1.0


static var _pilot: StandardMaterial3D


## The pilot's glow: additive, unshaded, a radial falloff, under the glow threshold (a pale blue that never blooms).
static func _pilot_mat() -> StandardMaterial3D:
	if _pilot == null:
		_pilot = StandardMaterial3D.new()
		_pilot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_pilot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pilot.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_pilot.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_pilot.albedo_texture = LM.soft_tex()
		_pilot.albedo_color = Color(0.5, 0.72, 1.0, 0.85)
		_pilot.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_pilot.disable_receive_shadows = true
	return _pilot


## The door stair's numbers (the same on a cached boot: it reads the ground, nothing else): lo (the foot, set under the cut ground), hi (the
## sill), n steps, base (where the kit's solid starts).
func _door_stair() -> Dictionary:
	var fl := 0.3
	var door_out := rot * Vector3(-1.0, 0.0, 0.0)
	var g0 := WK.h(mid.x + door_out.x * 8.0, mid.z + door_out.z * 8.0)
	var steps := maxi(2, int(ceilf((y0 + fl - g0 + 0.2) / 0.34)))
	var run := maxf(2.4, float(steps) * 0.9)
	var sill := _w(-HI - WALL, fl, 0.8)
	var far := Vector3(sill.x + door_out.x * run, 0.0, sill.z + door_out.z * run)
	var gf := WK.h(far.x, far.z) - 0.8                  # the site's cut and falloff lowers the ground by up to 0.95 here: the foot is set under it
	return {"lo": Vector3(far.x, gf - 0.15, far.z), "hi": sill, "n": maxi(2, int(ceilf((y0 + fl - gf + 0.15) / 0.34))), "base": gf - 1.6}


## The modelled ground work (never cached, like the keep): a step module per step of the door stair, and the rubble heaps as fallen ashlars.
func _ground_work(no: int) -> void:
	var st := _door_stair()
	var n := int(st.n)
	var lo: Vector3 = st.lo
	var hi: Vector3 = st.hi
	var sdir := (hi - lo) * Vector3(1.0, 0.0, 1.0)
	var tread := sdir.length() / float(n)
	sdir = sdir.normalized()
	var side := sdir.cross(Vector3.UP).normalized()
	for i in n:
		var top := lo.y + (hi.y - lo.y) / float(n) * float(i + 1)
		var c := lo + sdir * (tread * (float(i) + 0.5))
		k.model(STONE, Transform3D(Basis(side, Vector3.UP, sdir * tread), Vector3(c.x, top, c.z)), 0.0, 0.0, Color(0.2, 0.2, 0.22), "Step")
	if (no - 1) % KEEPS.size() == 1:
		_fallen_crown()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6200 + no
	for heap: Array in [[_w(-8.0, 0.4, -6.0), 3.4, 12], [_w(7.5, 0.4, 7.0), 3.0, 10]]:
		for pc: Array in Dress.rubble_pieces(rng, heap[0], float(heap[1]), int(heap[2])):
			var sz: Vector3 = pc[1]
			var bas: Basis = pc[2]
			# the Blender rock library (rock_kit.gd), not wardens_stone.glb's rubble: its hewn blocks drew as flat pale boxes at night
			# (lavender under the moon in the merged review, 25 Nov); a library boulder at the piece's exact extents, with its hull
			# (a piece's height is a box's, 0.3 of it under the ground: a boulder tapers below, so a small tilted one touched nothing. Its own
			# lowest point goes a hand into the ground the piece was measured to)
			var rock := RockKit.boulder(rng.randi(), sz, "granite")
			var foot := INF
			for v: Vector3 in rock.get_faces():
				foot = minf(foot, (bas * v).y)
			var at: Vector3 = pc[0]
			at.y += -sz.y * 0.3 - 0.08 - (foot if foot < INF else -sz.y * 0.5)
			RockKit.spawn(k.host, rock, Transform3D(bas, at), true)


## The broken keep's fallen merlons, a heap at the wall's foot in the model (KEEPS[1]) that had no body: he walked through stones up to his
## chest (24 Dec). Outlines in the keep's frame, [x, z] corners and the height they stand to.
const CROWN_HEAP := [[[[4.5, 6.9], [5.4, 6.6], [6.9, 6.8], [7.1, 8.2], [6.9, 9.4], [5.7, 9.6], [4.9, 8.7], [4.4, 7.7]], 0.66],
	[[[4.95, 6.0], [6.0, 5.5], [6.75, 6.5], [5.7, 7.05]], 0.72], [[[6.5, 4.7], [7.1, 4.25], [7.6, 4.85], [7.0, 5.3]], 0.4]]


func _fallen_crown() -> void:
	var body := StaticBody3D.new()
	body.name = "FallenCrownSolid"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	k.host.add_child(body)
	for h: Array in CROWN_HEAP:
		var v := PackedVector3Array()
		for c: Array in h[0]:
			v.append(_w(c[0], TURF - 0.4, c[1]))
			v.append(_w(c[0], h[1], c[1]))
		var cs := CollisionShape3D.new()
		cs.shape = ConvexPolygonShape3D.new()
		(cs.shape as ConvexPolygonShape3D).points = v
		body.add_child(cs)


## A modelled prop (art/models/props) set at a point of the keep's own frame, `h` tall, exactly there: the ground it stands on is the
## terrace the stamp has yet to level, so it is not seated on the land as it still lies.
func _stand(file: String, at: Vector3, yaw: float, h: float) -> Transform3D:
	var bx := WK.PropSolids.box_of(WK.Props.parts(file))
	var foot := Vector3(bx.get_center().x, bx.position.y, bx.get_center().z)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (h / maxf(bx.size.y, 0.001))), _w(at.x, at.y, at.z)) * Transform3D(Basis.IDENTITY, -foot)
	k.prop_xf(file, xf, false)
	return xf


func _flight(lo: Vector3, hi: Vector3, width: float, base_rel := 0.3) -> void:
	var a := _w(lo.x, lo.y, lo.z)
	var b := _w(hi.x, hi.y, hi.z)
	var steps := maxi(3, int(ceilf(absf(hi.y - lo.y) / 0.36)))
	k.kit.stairs("stone_big", a, b, width, steps, y0 + base_rel)


# --- secondary forms -----------------------------------------------------------------------------------

func _dress(no: int) -> void:
	var ex := rot * Vector3(1.0, 0.0, 0.0)
	var ez := rot * Vector3(0.0, 0.0, 1.0)
	var e := HI + WALL + 0.15
	# (the -z banner hangs between the slits at +-1.9, -1..1: from 2.0 it hung across the lower lit slit, 1 Dec; `top` is its end)
	Dress.banner(k, _w(-1.0, 10.5, -e), ex, 2.0, 5.0, -ez)
	Dress.banner(k, _w(-3.5, 10.0, e), ex, 2.0, 4.5, ez)
	Dress.banner(k, _w(e, 10.2, -1.0), ez, 2.0, 4.8, ex)
	Dress.chain(k, _w(-HI - WALL - 0.2, 4.5, -1.2), _w(-HI - WALL - 0.2, 4.5, 2.4), 0.5)
	# (the two rubble heaps are modelled stones now: _ground_work)
	_stand("barrel", Vector3(-HI - WALL - 1.5, TURF, 4.6), 0.0, 1.0)        # (by the crate: on the other side the rubble heap lay through it)
	_stand("crate", Vector3(-HI - WALL - 2.6, TURF, 4.9), 0.3, 0.9)
	Dress.strands(k, _w(-5.0, 12.4, e), _w(5.0, 12.4, e), 6, 4.0)
	Dress.strands(k, _w(e, 12.4, -5.0), _w(e, 12.4, 5.0), 6, 3.5)
	if no == 6:
		# a looters' camp in the lee of the +z wall (it lay across the foot of the door's stair, half a metre over the turf)
		_stand(Dress.FIRE_RINGS[1], Vector3(0.0, TURF - 0.08, 7.7), 0.7, 0.32)
		k.fire(_w(0.0, TURF + 0.15, 7.7), 0.55, 1.4)
		_stand("crate", Vector3(2.0, TURF, 8.0), 0.3, 0.9)
		_stand("crate", Vector3(2.0, TURF + 0.9, 8.0), 0.9, 0.7)
		_stand("barrel", Vector3(3.0, TURF, 7.1), 0.0, 1.0)
		_stand("barrel", Vector3(-2.4, TURF, 8.4), 0.0, 0.9)
		_stand("camp_bedroll", Vector3(-1.6, TURF, 6.75), 0.2 + PI * 0.5, 0.23)
