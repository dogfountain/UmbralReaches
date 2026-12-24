extends RefCounted
## The Realm's lamps (module "lamps", after the settlements are dressed): where the eye wants a light.
## Two kinds, both small and warm:
##   - lamps the wanderer KINDLES (lamp.gd): hanging lamps, candle niches, standing lanterns, a cresset
##     on the March Wall's towers. Unlit until she lights them; the save remembers each.
##   - lights OTHERS keep (lamps_kept.gd): a pilgrim's camp, a ferryman's lamp, a hunter's shuttered
##     lantern, a window lit in a ruin. Pre-lit, few, and a story each.
## Neither is gameplay light (see lamp.gd): they never touch LightGrid.
##
## A spec is a Dictionary: id (the save key), look (hang | niche | post | pane | cresset), x, z, and
##   mode  "ground" (default: stand on the terrain, or `y` / `top` for a structure under the point)
##         "wall"   (find the nearest wall within 3.2 m of the point, at height `y` / `h`, and mount on it)
##         "ceil"   (hang from whatever is overhead)
##   dir   Vector2 (xz) the wall lies in, when it is not simply the nearest
##   face  "road" or a yaw (ground looks): which way the front looks
##   free  a niche on its own plinth;  light false = emissive only
## Placement is by ray (ground, wall, ceiling): nothing is floated or buried, nothing stands on a path or
## within reach of another interactable, and every refusal is printed (LAMPS skip ...).
##   `-- --no-lamps`: the world without them (before / after shots, perf A/B).

const Zones := preload("res://core/world/realm/dress_zones.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Road := preload("res://core/world/realm/lore/road.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const Kept := preload("res://core/world/realm/lamps/lamps_kept.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const PlacementLog := preload("res://core/world/realm/placement_log.gd")
const Towns := preload("res://core/world/realm/reach_towns.gd")       ## the towns' lamps (lamps())
const West := "res://core/world/realm/realm_pois_west_marches.gd"
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const Data := preload("res://core/world/realm/south_marches_kit_data.gd")
const WALL_REACH := 3.2
const PW_HALF := 2.8                   ## half the March gate's passage (the kit's GATE_PW / 2)
const KEEP_OFF := 1.7                  ## from another interactable (ground lamps)

static var stats: Dictionary = {}      ## look -> count (last build; the probe and the tests)
static var skipped: Array[String] = []
static var placed := 0
static var build_ms := 0

static var _space: PhysicsDirectSpaceState3D
static var _taken: Array[Vector3] = []


static func off() -> bool:
	return "--no-lamps" in OS.get_cmdline_user_args()


static func build(root: Node) -> void:
	if off():
		return
	var t0 := Time.get_ticks_msec()
	var old := root.get_node_or_null("Lamps")
	if old:
		old.free()
	await root.get_tree().physics_frame
	_space = (root as Node3D).get_world_3d().direct_space_state
	var host := Node3D.new()
	host.name = "Lamps"
	root.add_child(host)
	stats.clear()
	skipped.clear()
	placed = 0
	_taken.clear()
	for n in root.get_tree().get_nodes_in_group(Groups.INTERACTABLE):
		if n is Node3D:
			_taken.append((n as Node3D).global_position)
	for s: Dictionary in _specs():
		place(host, s)
	_road_lanterns(host)
	_weirford_lanterns(host)
	_wall(host, root)
	_anchorholds(host, root)
	_oak(host, root)
	_ledge(host, root)
	_siege_tower(host, root)
	Kept.build(host, root, _space, _kept_place.bind(host))
	_space = null
	build_ms = Time.get_ticks_msec() - t0
	var line := ""
	for k: String in stats:
		line += "%s %d  " % [k, int(stats[k])]
	print("LAMPS %d kindled in %d ms: %s| skipped %d" % [placed, build_ms, line, skipped.size()])
	for s: String in skipped:
		print("LAMPS skip ", s)


# --- the data ----------------------------------------------------------------------------------------

static func _s(id: String, look: String, x: float, z: float, o := {}) -> Dictionary:
	var d := o.duplicate()
	d["id"] = id
	d["look"] = look
	d["x"] = x
	d["z"] = z
	return d


static func _specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# --- Weirford: candles at the water on the bridge's flanks, lamps on the banks ---------------------------------
	# the deck is a slab sitting on the river (its underside is a hand over the water): the arches' flanks
	# are where a light can burn, reflected in the Sorrow and found from the deck above
	# (the scale pilot's bridge is wider: Pilot.xz carries each point out to its flank; the west bank's post stands clear of the bigger mill)
	for xs: float in [-311.0, -301.0]:                  # (the spread: Weirford moved rigidly -98 / +20.5; the ids keep the old x)
		var an := Pilot.xz(Vector2(xs, 82.5))
		var as2 := Pilot.xz(Vector2(xs, 90.1))
		out.append(_s("wf_arch_n_%d" % int(-xs - 98.0), "niche", an.x, an.y, {"mode": "wall", "y": 0.1, "dir": Vector2(0, 1), "light": false}))
		out.append(_s("wf_arch_s_%d" % int(-xs - 98.0), "niche", as2.x, as2.y, {"mode": "wall", "y": 0.1, "dir": Vector2(0, -1), "light": false}))
	# (1 Dec: the mill has a body now, so the arch candle wf_arch_n_213 hangs on its face at z 80.9: the post steps 1.7 m north, clear of it)
	var bw := Vector2(-310.4, 79.0) if Pilot.on() else Vector2(-317.4, 81.7)
	out.append(_s("wf_bank_w", "post", bw.x, bw.y, {"face": 0.0}))
	# on the open bank over the mill pool: from the way (x -294) west to the water the weir's stone wing fills z 75.5 .. 81.5
	out.append(_s("wf_bank_e", "post", -296.0, 71.0, {"face": "road"}))
	# --- the Sorrow's ford and the Siege Lines' palisade gate -------------------------------------------------------
	out.append(_s("sr_ford_post", "post", -301.1, -49.5, {"face": "road"}))
	out.append(_s("sg_gate_w", "post", -313.6, 170.5, {"face": "road"}))
	out.append(_s("sg_gate_e", "post", -304.6, 170.5, {"face": "road"}))
	# --- the Pilgrims' Road: roadside shrines, waystones, cairns, posts ----------------------------------------
	out.append(_s("rd_shrine_a", "niche", -56.1, 79.8, {"free": true, "face": "road", "light": false}))
	out.append(_s("rd_shrine_b", "niche", -45.6, 77.4, {"free": true, "face": "road", "light": false}))
	for w: Array in [["rd_way_12", -124.0, 67.5], ["rd_way_9", -92.0, 72.5], ["rd_way_e8", 96.0, 72.0], ["rd_way_e11", 132.0, 85.5]]:
		out.append(_s(String(w[0]), "niche", float(w[1]), float(w[2]), {"free": true, "face": "road", "shift": -5.4 if String(w[0]) == "rd_way_9" else 2.4, "light": false}))
	for c: Array in [["rd_cairn_92", -127.0, 76.5], ["rd_cairn_34", -51.0, 58.5], ["rd_cairn_70", 106.5, 67.5]]:
		out.append(_s(String(c[0]), "niche", float(c[1]), float(c[2]), {"free": true, "face": "road", "shift": -3.0 if String(c[0]) == "rd_cairn_92" else 1.2, "light": false}))
	# standing lanterns along the road where it has none (the old posts: _road_lanterns)
	# [x along the road, side, the id's number: where it stood before the spread, so a save's lit posts stay lit]
	for p: Array in [[-349.5, 1.0, -246], [-274.0, -1.0, -176], [-198.0, 1.0, -132], [-153.0, 1.0, -110], [168.0, 1.0, 112], [201.0, -1.0, 134], [255.0, 1.0, 170], [365.0, -1.0, 244]]:     # (the long round's posts at their pins; rd_post_-110 on the south side, off Ansel's route)
		var at: Vector2 = Road.beside(float(p[0]), float(p[1]), 3.4)
		out.append(_s("rd_post_%d" % int(p[2]), "post", at.x, at.y, {"face": "road"}))
	# --- the moor's cairns ----------------------------------------------------------------------------------------
	for c: Array in [["moor_cairn_0", 196.5, 55.5], ["moor_cairn_2", 204.0, -24.0], ["moor_cairn_4", 198.0, -99.0]]:
		out.append(_s(String(c[0]), "niche", float(c[1]), float(c[2]), {"free": true, "face": "road", "shift": 1.2, "light": false}))
	# --- Stillwater's shore ------------------------------------------------------------------------------------------
	out.append(_s("sw_shore_a", "post", 310.5, 54.0, {"face": "road"}))
	out.append(_s("sw_shore_b", "post", 348.0, 34.5, {"face": "road"}))
	# --- the towns --- Reedholm's jetty, Fallowmere's porches, Lastlight's gates (reach_towns.gd lamps())
	if not Towns.off():
		for s: Dictionary in Towns.lamps():
			out.append(s)
	return out


# --- placing one --------------------------------------------------------------------------------------

static func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS))


static func _top_y(p: Vector2, fallback: float) -> float:
	var hit := _ray(Vector3(p.x, 90.0, p.y), Vector3(p.x, -20.0, p.y))
	return (hit.position as Vector3).y if not hit.is_empty() else fallback


static func _toward_path(p: Vector2) -> float:
	var best := INF
	var yaw := 0.0
	for i in 16:
		var a := TAU * float(i) / 16.0
		var d := Vector2(sin(a), cos(a))
		var pd := RealmLayout.path_dist(p + d * 2.0)
		if pd < best:
			best = pd
			yaw = a
	return yaw


static func _skip(id: String, why: String, at := Vector2.ZERO) -> void:
	skipped.append("%s: %s" % [id, why])
	PlacementLog.skip("lamps", id, Vector3(at.x, 0, at.y), why.split(" at ")[0])


## Is a standing lamp's column (its foot at `at`, `h` tall) inside something solid? The shape finds what it touches, the ray down its
## length the top of a mesh it is sunk in (a trimesh is hollow to a shape query).
static func _buried(at: Vector3, r: float, h: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h - 0.35
	q.shape = cyl
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (h + 0.35) * 0.5)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	for hit: Dictionary in _space.intersect_shape(q, 16):
		if _built(hit.collider):
			return true
	var down := _ray(at + Vector3.UP * h, at + Vector3.UP * 0.35)
	return not down.is_empty() and _built(down.collider)


## Something that stands there: not the land, nor a body that walks (folk and horses are on PROPS too).
static func _built(n: Object) -> bool:
	return n is StaticBody3D and not String((n as Node).name).begins_with("Terrain")


static func _open(p: Vector2, wall := false) -> bool:
	for q: Vector3 in _taken:
		if Vector2(q.x, q.z).distance_squared_to(p) < (KEEP_OFF * KEEP_OFF if not wall else 1.0):
			return false
	return true


## A total order for the anchorholds' cells (the portals and slits share an x: an unstable sort numbered the cells differently from run to run).
static func _cell_before(a: MeshInstance3D, b: MeshInstance3D) -> bool:
	var pa := a.global_position
	var pb := b.global_position
	if not is_equal_approx(pa.x, pb.x):
		return pa.x < pb.x
	if not is_equal_approx(pa.z, pb.z):
		return pa.z < pb.z
	if not is_equal_approx(pa.y, pb.y):
		return pa.y < pb.y
	return a.mesh.resource_name < b.mesh.resource_name


## The ground a standing lamp takes at p, or the nearest beside it that is clear of anything solid (within 2.4 m, by the same rules);
## INF where none is.
static func _clear_ground(p: Vector2, look: String) -> Vector3:
	var k := lerpf(1.0, Pilot.PROP, Pilot.weight(p.x, p.y))
	var rad := (0.3 if look != "post" else 0.16) * k
	var tall := (2.2 if look == "post" else 1.4) * k
	for d: float in [0.0, 0.8, 1.6, 2.4]:
		for i in (1 if d == 0.0 else 8):
			var q := p + Vector2.from_angle(TAU * float(i) / 8.0) * d
			var at := Vector3(q.x, RealmLayout.ground(_space, q.x, q.y), q.y)
			if d > 0.0 and (RealmLayout.path_dist(q) < 0.8 or Zones.lane_dist(q) < 0.8 or Land.in_water(q.x, q.y) or not _open(q)):
				continue
			if not _buried(at, rad, tall):
				return at
	return Vector3.INF


## Make a lamp from a spec and stand it in the world; null (and a skip line) when the spot is bad.
static func place(host: Node3D, s: Dictionary) -> Lamp:
	var id: String = s.id
	var look: String = s.look
	var p := Vector2(float(s.x), float(s.z))
	var mode: String = s.get("mode", "ground")
	var gy := RealmLayout.ground(_space, p.x, p.y)
	var xf := Transform3D()
	var lamp := Lamp.new()
	lamp.lamp_id = id
	lamp.look = look
	lamp.want_light = bool(s.get("light", look != "niche"))
	lamp.free_niche = bool(s.get("free", false))
	lamp.kept = bool(s.get("kept", false))
	match mode:
		"wall":
			var y0 := float(s.get("y", gy + float(s.get("h", 1.9 if look == "hang" else 1.2))))
			var from := Vector3(p.x, y0, p.y)
			var dirs: Array[Vector3] = []
			if s.has("dir"):
				dirs.append(Vector3((s.dir as Vector2).x, 0.0, (s.dir as Vector2).y).normalized())
			else:
				for i in 12:
					var a := TAU * float(i) / 12.0
					dirs.append(Vector3(sin(a), 0.0, cos(a)))
			var best: Dictionary = {}
			var best_d := INF
			for d: Vector3 in dirs:
				var hit := _ray(from, from + d * float(s.get("reach", WALL_REACH)))
				if hit.is_empty():
					continue
				var n: Vector3 = hit.normal
				if absf(n.y) > 0.5:
					continue
				var dist := from.distance_to(hit.position)
				if dist < best_d:
					best_d = dist
					best = hit
			if best.is_empty() and s.has("dir"):                 # the asked direction found no wall: any of twelve (the nearest wall within reach)
				for i in 12:
					var a2 := TAU * float(i) / 12.0
					var d2 := Vector3(sin(a2), 0.0, cos(a2))
					var hit2 := _ray(from, from + d2 * float(s.get("reach", WALL_REACH)))
					if hit2.is_empty() or absf((hit2.normal as Vector3).y) > 0.5:
						continue
					var dist2 := from.distance_to(hit2.position)
					if dist2 < best_d:
						best_d = dist2
						best = hit2
			if best.is_empty():
				lamp.free()
				_skip(id, "no wall near %s at y %.1f" % [p, y0], p)
				return null
			var n2: Vector3 = best.normal
			n2.y = 0.0
			n2 = n2.normalized()
			var pos: Vector3 = best.position
			pos += n2 * 0.01
			pos.y = y0 - (0.4 if look == "niche" else 0.0)
			if look == "window":
				pos += n2 * 0.03
			xf = Transform3D(Basis(Vector3.UP, atan2(n2.x, n2.z)), pos)
			if not _open(Vector2(pos.x, pos.z), true):
				lamp.free()
				_skip(id, "on an interactable at %s" % [p], p)
				return null
		"ceil":
			var y1 := float(s.get("y", gy))
			var up := _ray(Vector3(p.x, y1 + 0.5, p.y), Vector3(p.x, y1 + 12.0, p.y))
			if up.is_empty():
				lamp.free()
				_skip(id, "nothing overhead at %s" % [p], p)
				return null
			var cy: float = (up.position as Vector3).y - 0.02
			lamp.chain = clampf(cy - 0.44 - (y1 + 2.3), 0.25, 3.0)
			xf = Transform3D(Basis(Vector3.UP, float(s.get("face", 0.0))), Vector3(p.x, cy, p.y))
		_:
			var y := gy
			if s.has("y"):
				y = float(s.y)
			elif bool(s.get("top", false)):
				y = _top_y(p, gy)
			var yaw := _yaw_of(s, p)
			if s.has("shift"):
				var sh := float(s.shift)
				# along the road, not in front of the thing it stands by
				var side := Vector2(cos(yaw), -sin(yaw))
				p += side * sh
				if not s.has("y"):
					y = RealmLayout.ground(_space, p.x, p.y)
			if not s.has("y") and Land.in_water(p.x, p.y) and not bool(s.get("wet", false)):
				lamp.free()
				_skip(id, "in the water at %s" % [p], p)
				return null
			if not bool(s.get("on_path", false)) and (RealmLayout.path_dist(p) < 0.8 or Zones.lane_dist(p) < 0.8):
				lamp.free()
				_skip(id, "on a way at %s" % [p], p)
				return null
			if not _open(p):
				lamp.free()
				_skip(id, "within reach of an interactable at %s" % [p], p)
				return null
			if not s.has("y") and not bool(s.get("top", false)) and look != "pane":
				var spot := _clear_ground(p, look)            # (a post in a tree's trunk or a wall is moved off it, not lost)
				if spot == Vector3.INF:
					lamp.free()
					_skip(id, "in something solid at %s" % [p], p)
					return null
				p = Vector2(spot.x, spot.z)
				y = spot.y
			xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y))
	lamp.name = "Lamp_" + id
	host.add_child(lamp)
	if mode == "ground" and look in ["post", "cresset"]:      # the scale pilot's ground: a standing lamp is a prop there (taller, stouter)
		xf.basis = xf.basis.scaled(Vector3.ONE * lerpf(1.0, Pilot.PROP, Pilot.weight(xf.origin.x, xf.origin.z)))
	lamp.global_transform = xf
	if mode == "ground" and look in ["post", "cresset"] and not (lamp.kept and PropSolids.off()):   # (the kept ones too: the ferryman's post was walked through, 1 Dec)
		_pillar(lamp, 0.16 if look == "post" else 0.3, 2.2 if look == "post" else 1.0)
	elif mode == "ground" and look == "niche" and lamp.free_niche and not PropSolids.off():
		_pillar(lamp, 0.3, 1.4)                       # (a niche on its own plinth by the road: walked through before, 1 Dec)
	_taken.append(lamp.global_position)
	placed += 1
	stats[look] = int(stats.get(look, 0)) + 1
	return lamp


static func _kept_place(s: Dictionary, host: Node3D) -> Lamp:
	return place(host, s)


static func _yaw_of(s: Dictionary, p: Vector2) -> float:
	var f: Variant = s.get("face", null)
	if f is float or f is int:
		return float(f)
	if f is String and String(f) == "road":
		return _toward_path(p)
	return float(hash(String(s.id)) % 628) / 100.0


## A thin solid so the wanderer does not walk through a post (layer PROPS, nothing on the lamp's own sense).
static func _pillar(lamp: Node3D, r: float, h: float) -> void:
	var k := lamp.global_basis.get_scale().x          # a scaled lamp (the scale pilot): the shape takes the size, the body stays unscaled
	r *= k
	h *= k
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = Layers.PROPS | Layers.SOLID
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = Vector3(0, h * 0.5, 0)
	body.add_child(cs)
	lamp.add_child(body)
	body.scale = Vector3.ONE / k


# --- lamps found on what is already built ------------------------------------------------------------------------

## The cold lanterns the Pilgrims' Road already stands (lore/road.gd): kindle the glass.
static func _road_lanterns(host: Node3D) -> void:
	for i in LK.cold_lamps.size():
		var lamp := Lamp.new()
		lamp.name = "Lamp_rd_lantern_%d" % i
		lamp.lamp_id = "rd_lantern_%d" % i
		lamp.look = "pane"
		host.add_child(lamp)
		lamp.global_position = LK.cold_lamps[i]
		lamp.rotation.y = LK.cold_yaws[i]
		placed += 1
		stats["pane"] = int(stats.get("pane", 0)) + 1


## Weirford's five street lanterns (realm_pois_west_marches.gd LANTERNS): the cage was always there, the flame
## was painted on; now the wanderer lights it.
static func _weirford_lanterns(host: Node3D) -> void:
	var west: Dictionary = (load(West) as GDScript).get_script_constant_map()
	var lans: Array = Pilot.LANTERNS if Pilot.on() else west.get("LANTERNS", [])
	var pk := Pilot.prop()                # the scale pilot's lantern posts are taller: the flame is where the cage is
	for i in lans.size():
		var lp: Vector3 = lans[i]
		var g := RealmLayout.ground(_space, lp.x, lp.y)
		var b := Basis(Vector3.UP, lp.z)
		var lamp := Lamp.new()
		lamp.name = "Lamp_wf_lantern_%d" % i
		lamp.lamp_id = "wf_lantern_%d" % i
		lamp.look = "pane"
		host.add_child(lamp)
		lamp.global_position = Vector3(lp.x, g, lp.y) + b * (Vector3(0, 2.8, 0.6) * pk)
		lamp.rotation.y = lp.z
		lamp.scale = Vector3.ONE * pk
		placed += 1
		stats["pane"] = int(stats.get("pane", 0)) + 1


## The March Wall: a standing lantern at the foot of each tower and either side of each gate passage. Lighting
## it lights the tower's crown (a cresset on the roof, a follower): a lit tower is a beacon down the wall.
static func _wall(host: Node3D, root: Node) -> void:
	var n_tower := 0
	# the wall's own towers only: the Cairn Tower's and the March Beacons' meshes are called Tower__hewn, and took a post and a cresset too
	var wall := root.find_child("MarchWall", true, false)
	var towers: Array[Node] = []
	if wall != null:
		towers = wall.find_children("Tower_*", "MeshInstance3D", true, false)
	towers.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var skip_i := 0
	for t in towers:
		skip_i += 1
		if skip_i % 3 == 0:
			continue                      # every third stands dark: the wall is long and the lamps few
		var m := t as Node3D
		var c := Vector2(m.global_position.x, m.global_position.z)
		var inward := Vector2(-signf(c.x), 0.0)
		var foot := c + inward * 5.6 + Vector2(0.0, 2.2)
		# off any way that runs past the tower's inner face (map audit, 18 Nov: the wall's end tower stood its lamp on fallow_way)
		for alt: Vector2 in [Vector2(5.6, 2.2), Vector2(5.6, -2.2), Vector2(7.4, 3.4), Vector2(7.4, -3.4), Vector2(-5.6, 2.2), Vector2(-5.6, -2.2)]:
			var q := c + inward * alt.x + Vector2(0.0, alt.y)        # (the last two: outside the wall, by the tower's outer face)
			if RealmLayout.path_dist(q) >= 1.6 and _open(q) and not Land.in_water(q.x, q.y) and _clear_ground(q, "post") != Vector3.INF:      # (nor in a breach's fallen stones)
				foot = q
				break
		# the cresset stands on the open part of the roof: a whole tower has its stair's cap house in one corner, a ruined one half a storey
		# of broken wall over half its deck (whose solid lies 0.2 m over it), and at one step inward from the middle its legs went into them
		var ruin := String((t as MeshInstance3D).mesh.resource_name).ends_with("TowerRuin")
		var roof := m.global_transform * (Vector3(1.8, 0.0, 2.4) if ruin else Vector3(0.9, 0.0, 1.5))
		var top_y := _top_y(Vector2(roof.x, roof.z), -100.0) - (0.2 if ruin else 0.0)
		var s := _s("wall_t_%s" % String(m.name).trim_prefix("Tower_"), "post", foot.x, foot.y, {"face": float(hash(String(m.name)) % 628) / 100.0})
		var lead := place(host, s)
		if lead == null:
			continue
		n_tower += 1
		if top_y > m.global_position.y + 6.0:
			var crown := _crown(host, Vector3(roof.x, top_y, roof.z), "wall_c_%s" % String(m.name).trim_prefix("Tower_"))
			lead.add_follower(crown)
	var n_gate := 0
	for g in root.find_children("Gatehouse", "MeshInstance3D", true, false):
		var gm := g as Node3D
		var b := gm.global_basis
		var inward3 := -(b * Vector3(0, 0, 1))
		for sx: float in [-1.0, 1.0]:
			var q: Vector3 = gm.global_position + b * Vector3(sx * 3.9, 0.0, 0.0) + inward3 * 6.0
			var gl := place(host, _s("wall_g_%d_%d" % [int(gm.global_position.x), int(sx)], "post", q.x, q.z, {"face": atan2(inward3.x, inward3.z)}))
			if gl == null:
				continue
			n_gate += 1
			var top := gm.global_position + b * Vector3(sx * 6.5, 0.0, 0.0)
			var ty := _top_y(Vector2(top.x, top.z), -100.0)
			if ty > gm.global_position.y + 8.0:
				gl.add_follower(_crown(host, Vector3(top.x, ty, top.z), "wall_gc_%d_%d" % [int(gm.global_position.x), int(sx)]))
			_gate_arch(host, gm, gl, sx)
	print("LAMPS wall: %d towers, %d gate posts" % [n_tower, n_gate])


## The gatehouse's own lamps, followers of its two posts: a lantern hung from the vault's crown (with a faint cold fill while the
## posts are dark: the arch reads as an opening, not a hole), and on each face of the passage a bracket lantern at the springing,
## the south one on the leader sx = +1, the north on sx = -1. All burn when either post is kindled.
static func _gate_arch(host: Node3D, gm: Node3D, leader: Lamp, sx: float) -> void:
	var k := gm.global_basis.get_scale().x
	var gid := "%d_%d" % [int(gm.global_position.x), int(sx)]
	var yaw := gm.global_rotation.y
	var spring := float(Data.GATE_SPRING)
	var zf := float(Data.GATE_FRONT_Z) + 0.18
	var zr := float(Data.GATE_REAR_Z) - 0.18
	if sx > 0.0:
		var hook := gm.global_transform * Vector3(0.0, float(Data.GATE_CROWN) - 0.08, -2.6)
		var v := _gate_lamp(host, hook, yaw, "wall_gv_" + gid, k, 3.9, 5.0, 3.5)
		leader.add_follower(v)
		var other := _lamp_at(host, "wall_g_%d_%d" % [int(gm.global_position.x), -1])
		if other != null:
			other.add_follower(v)
	for face: float in [1.0, -1.0]:
		var zl := zf if face > 0.0 else zr
		var at := gm.global_transform * Vector3(sx * (PW_HALF + 0.3), spring - 0.2, zl)
		# the face toward the March throws light; the Realm's face is glass only (the lamps' light budget: lamps_test)
		leader.add_follower(_gate_lamp(host, at, yaw + (0.0 if face > 0.0 else PI), "wall_gb_%s_%d" % [gid, int(face)], k, 0.0, 2.5 if face > 0.0 else 0.0, 0.0))


static func _lamp_at(host: Node3D, id: String) -> Lamp:
	return host.get_node_or_null("Lamp_" + id) as Lamp


## One follower lantern of the gate: `chain` > 0 hangs it from the point (a vault), 0 puts it on a bracket out of the wall.
static func _gate_lamp(host: Node3D, at: Vector3, yaw: float, id: String, k: float, chain: float, power: float, cold: float) -> Lamp:
	var lamp := Lamp.new()
	lamp.name = "Lamp_" + id
	lamp.lamp_id = id
	lamp.look = "hang"
	lamp.follower = true
	lamp.chain = chain
	lamp.power = maxf(power, 1.0)
	lamp.want_light = power > 0.0
	lamp.cold_fill = cold
	host.add_child(lamp)
	lamp.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * k), at)
	stats["hang"] = int(stats.get("hang", 0)) + 1
	return lamp


## A cresset on a roof or a battlement, lit by its leader.
static func _crown(host: Node3D, at: Vector3, id: String) -> Lamp:
	var lamp := Lamp.new()
	lamp.name = "Lamp_" + id
	lamp.lamp_id = id
	lamp.look = "cresset"
	lamp.follower = true
	lamp.scale = Vector3.ONE * 2.6                     # a beacon over the battlements, seen from the road
	host.add_child(lamp)
	lamp.global_position = at
	if not PropSolids.off():
		_pillar(lamp, 0.3, 1.0)                       # (on the roof it stands on: walked through before, 1 Dec)
	stats["cresset"] = int(stats.get("cresset", 0)) + 1
	return lamp


static func _anchorholds(host: Node3D, root: Node) -> void:
	var poi := root.find_child("Poi_anchorholds", true, false)
	if poi == null:
		_skip("anchorholds", "not built")
		return
	# duplicate pieces lose their names in the tree: the mesh says what each is
	var cells: Array[MeshInstance3D] = []
	var chapel: MeshInstance3D = null
	for c in poi.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rn := mi.mesh.resource_name
		if rn.ends_with("Cell_Portal") or rn.ends_with("Cell_Slit"):
			cells.append(mi)
		elif rn.ends_with("Chapel_Front"):
			chapel = mi
	cells.sort_custom(_cell_before)
	var i := 0
	for m in cells:
		var n := m.global_basis * Vector3(0, 0, 1)
		var side := 1.0 if i % 2 == 0 else -1.0
		for tries in 4:                    # either side of the cell, then further out on either side (its pages and the cairns stand near)
			var q := m.global_position + m.global_basis * Vector3(side * (2.1 if tries < 2 else 3.3), 1.3, 1.6)
			var cl := place(host, _s("cell_%d" % i, "niche", q.x, q.z, {"mode": "wall", "y": q.y, "dir": Vector2(-n.x, -n.z), "light": false}))
			if cl != null:
				if not PropSolids.off():
					_pillar(cl, 0.25, 0.7)              # (the niche stands out of the face at chest height: walked through, 1 Dec)
				break
			side = -side
			if tries < 3 and not skipped.is_empty():
				skipped.remove_at(skipped.size() - 1)     # a try that will be retried is not a skip
		i += 1
	if chapel != null:
		var n2 := chapel.global_basis * Vector3(0, 0, 1)
		var tries := [Vector2(-3.4, 2.2), Vector2(3.4, 2.2), Vector2(-4.6, 4.2), Vector2(4.6, 4.2), Vector2(0.0, 6.0)]
		for ti in tries.size():                # the door's left, its right, further out (cells' niche lamps and the lintel's page stand near)
			var t2: Vector2 = tries[ti]
			var q2 := chapel.global_position + chapel.global_basis * Vector3(t2.x, 0.0, t2.y)
			if place(host, _s("chapel_door", "post", q2.x, q2.z, {"face": atan2(n2.x, n2.z)})) != null:
				break
			if ti < tries.size() - 1 and not skipped.is_empty():
				skipped.remove_at(skipped.size() - 1)


## The Grandmother Oak's stair: a lamp on the heartwood every few turns.
static func _oak(host: Node3D, root: Node) -> void:
	var poi := root.find_child("Poi_r37s_oak", true, false) as Node3D
	if poi == null or not poi.has_meta("oak_xf"):
		_skip("oak", "no oak stair built")
		return
	var xf: Transform3D = poi.get_meta("oak_xf")
	var data := (load("res://core/world/realm/south_marches_kit_data.gd") as GDScript).get_script_constant_map()
	var st: Dictionary = data.OAK_STAIR
	var a0 := float(st.a0)
	var a1 := float(st.a_end)
	var n := int(st.n)
	var k := 0
	for i: int in [22, 52, 82, 112, 140]:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		var y := float(st.y0) + float(st.rise) * float(i)
		var axis := xf * Vector3(0, y + 2.1, 0)
		var out := xf.basis * Vector3(sin(a), 0, cos(a))
		var at := axis
		place(host, _s("oak_%d" % k, "hang", at.x, at.z, {"mode": "wall", "y": at.y, "dir": Vector2(out.x, out.z), "reach": 9.0}))
		k += 1


## The Well's ledge path down to the pool: a lamp on the pit wall at every few slabs.
static func _ledge(host: Node3D, root: Node) -> void:
	var wc := RealmLayout.WELL_C
	var slabs := root.find_children("Slab_*", "MeshInstance3D", true, false)
	slabs.append_array(root.find_children("Landing_*", "MeshInstance3D", true, false))
	slabs.sort_custom(func(a: Node, b: Node) -> bool: return (a as Node3D).global_position.y > (b as Node3D).global_position.y)
	var k := 0
	var every := maxi(1, slabs.size() / 6)
	for i in slabs.size():
		if i % every != 2 % every:
			continue
		var m := slabs[i] as Node3D
		var pos := m.global_position
		var out := Vector2(pos.x - wc.x, pos.z - wc.y).normalized()
		place(host, _s("ledge_%d" % k, "hang", pos.x, pos.z, {"mode": "wall", "y": pos.y + 2.3, "dir": out, "reach": 6.0}))
		k += 1


## The Siege Lines' tower: lanterns at its foot, a cresset on its roof.
static func _siege_tower(host: Node3D, root: Node) -> void:
	var c := Vector2(-275.0, 185.5)
	var roof := _top_y(c, -100.0)
	var posts: Array[Lamp] = []
	for off: Vector2 in [Vector2(5.6, -9.0), Vector2(0.0, 9.6)]:        # (the north one off the siege track, which bends round the tower's foot)
		var l := place(host, _s("siege_tower_%d" % int(off.y), "post", c.x + off.x, c.y + off.y, {"face": "road"}))
		if l != null:
			posts.append(l)
	if not posts.is_empty() and roof > 6.0:
		var crown := _crown(host, Vector3(c.x, roof, c.y), "siege_crown")
		for l in posts:
			l.add_follower(crown)                 # (either post lights the roof)
