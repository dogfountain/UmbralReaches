extends RefCounted
## The placement audit's QUEST and MARKER checks (Luke, 24 Nov: "ensure everything in terms of quests are not broken in this new
## world", "all quests, stories, markers etc needs to map correctly to the new area"; docs/world_aaa/basis.md "Quests stay whole").
## Called by zz/placement_audit.gd once the Realm (and, when it comes, the nav) stands. Measurement only.
##
##   QUEST rows (check "QUEST", what = the fault, source = "<quest id> <where in the data>"):
##     GIVER_MISSING   no node answers to the giver's / a turn-in's / a talk step's id (villager, keep, Keg patron)
##     GIVER_AIR       the giver stands with no ground (a WORLD or PROPS body) within 1.5 m under it
##     GIVER_OFF_ROAD  the giver is more than ROAD_FAR m from the nearest road (a note: reachable only across country)
##     OUT_OF_BOUNDS   a target / trigger / trail point / item spot outside RealmLayout.BOUNDS
##     NO_GROUND       no WORLD body under the point at all (a ray from 300 m down finds nothing)
##     INSIDE_SOLID    a body-sized probe 0.9 m over the ground at the point touches a solid (a wall, a rock, a trunk)
##     UNDERWATER      the water over the ground there is deeper than WADE m
##     NO_ROUTE        an escort / defend / vigil / carry has no NavigationServer3D path from the spawn (or between two points
##                     of its own route) that ends within ROUTE_END m of the point
##     NAV_NOT_READY   the nav never finished: the route checks were skipped
##   MARKER rows (check "MARKER", what "MARKER_OFF"): a map pin, a compass / trail target or a story trigger more than
##     MARKER_R (6) m from the node or place it names; the detail says what it named and how far.
##   A per-quest line "AUDIT_QUEST <id> <points> points <faults> faults ..." is printed for every task in Chains.ORDER.
## Load by path: const PlacementQuests := preload("res://zz/placement_audit_quests.gd")

const Chains := preload("res://core/story/quest_chains.gd")
const Giver := preload("res://core/story/quest_giver.gd")
const Landmarks := preload("res://ui/world_map_landmarks.gd")
const QMarkers := preload("res://core/story/quest_markers.gd")
const Guide := preload("res://core/story/guide.gd")
const Rares := preload("res://core/enemy/rares.gd")

const MARKER_R := 6.0                  ## a target / trigger this far from what it names is off
const PIN_R := 24.0                    ## a map pin this far from its place's middle is off (a pin covers ~20 m of the map; the
                                       ## Quarry, the Pans and the Waiting Field are 50-150 m across)
const GROUND_R := 1.5                  ## a giver's feet: ground within this under them
const WADE := 1.2                      ## deeper water than this over the ground is "under water"
const ROUTE_END := 4.0                 ## a nav path must end this near its target
const ROAD_FAR := 90.0
const MASK := 1 | 16                       ## Layers.WORLD | Layers.PROPS: what a person stands on
const POS_KEYS := ["at", "to", "near", "found_at", "stone"]
const ROUTE_KINDS := ["escort", "defend", "vigil", "carry", "lantern_walk"]

var a: Node                            ## the audit (rows, space, main, _solid_at, _row)
var space: PhysicsDirectSpaceState3D
var _faults := {}                      ## quest id -> fault count
var _points := {}                      ## quest id -> points checked
var _nav_ok := false


func _init(audit: Node) -> void:
	a = audit
	space = audit.space


func run() -> void:
	_nav_ok = NavAssist.ready()
	if not _nav_ok:
		a._row("QUEST", "NAV_NOT_READY", "nav", Vector3.ZERO, "the escort / defend route checks were skipped")
	var npcs := _npc_nodes()
	var ids: Array = Chains.ORDER.duplicate()
	for q: String in Chains.QUESTS:
		if not q in ids:
			ids.append(q)
	for qid: String in ids:
		_quest(qid, Chains.QUESTS.get(qid, {}) as Dictionary, npcs)
	_pickups()
	_story_pieces()
	_markers()
	for qid2: String in ids:
		print("AUDIT_QUEST %-24s %3d points %d faults" % [qid2, int(_points.get(qid2, 0)), int(_faults.get(qid2, 0))])


# --- the quests -------------------------------------------------------------------------------------------------

func _quest(qid: String, qd: Dictionary, npcs: Dictionary) -> void:
	_points[qid] = 0
	_faults[qid] = 0
	if qd.is_empty():
		return
	# givers, turn-ins and talk steps
	var who := {}
	if String(qd.get("giver", "")) != "":
		who[String(qd.giver)] = "giver"
	var steps: Array = qd.get("steps", [])
	for i in steps.size():
		var st: Dictionary = steps[i]
		if st.has("who"):
			who[String(st.who)] = "step %d (%s)" % [i, String(st.get("kind", "?"))]
	for id: String in who:
		_giver(qid, id, String(who[id]), npcs)
	# every position the data holds
	var pts: Array = []                 # [label, Vector2, step kind]
	for i2 in steps.size():
		_collect(steps[i2], "step%d" % i2, String((steps[i2] as Dictionary).get("kind", "")), pts)
	for k: String in qd:
		if k != "steps" and (qd[k] is Dictionary or qd[k] is Array):
			_collect(qd[k], k, "", pts)
	for k2 in POS_KEYS:
		if qd.get(k2) is Vector2:
			pts.append([k2, qd[k2], ""])
	for p: Array in pts:
		_point(qid, String(p[0]), p[1] as Vector2)
		if String(p[2]) in ROUTE_KINDS:
			_route(qid, String(p[0]), p[1] as Vector2)
	# an escort walks its own path point to point
	for i3 in steps.size():
		var st3: Dictionary = steps[i3]
		var path: Array = st3.get("path", []) if String(st3.get("kind", "")) == "escort" else []
		for j in range(path.size() - 1):
			_leg(qid, "step%d.path[%d->%d]" % [i3, j, j + 1], path[j] as Vector2, path[j + 1] as Vector2)


## Every Vector2 under keys at/to/near/found_at/stone (and every point of a path), anywhere in the structure.
func _collect(v: Variant, label: String, kind: String, out: Array) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		var k := str(d.get("kind", kind))
		for key: Variant in d:
			var sub: Variant = d[key]
			if str(key) in POS_KEYS and sub is Vector2:
				out.append(["%s.%s" % [label, key], sub, k if str(key) in ["at", "to"] else ""])
			elif str(key) == "path" and sub is Array:
				for i in (sub as Array).size():
					if (sub as Array)[i] is Vector2:
						out.append(["%s.path[%d]" % [label, i], (sub as Array)[i], ""])
			elif sub is Dictionary or sub is Array:
				_collect(sub, "%s.%s" % [label, key], k, out)
	elif v is Array:
		for i2 in (v as Array).size():
			var e: Variant = (v as Array)[i2]
			if e is Dictionary or e is Array:
				_collect(e, "%s[%d]" % [label, i2], kind, out)


## One point's checks: bounds, ground, solid, water.
func _point(qid: String, label: String, p: Vector2) -> void:
	_points[qid] = int(_points.get(qid, 0)) + 1
	var src := "%s %s" % [qid, label]
	if not RealmLayout.BOUNDS.has_point(p):
		_fault(qid, "OUT_OF_BOUNDS", src, Vector3(p.x, 0.0, p.y), "bounds %s" % RealmLayout.BOUNDS)
		return
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x + 0.0037, 300.0, p.y + 0.0029), Vector3(p.x + 0.0037, -120.0, p.y + 0.0029), Layers.WORLD))
	if hit.is_empty():
		_fault(qid, "NO_GROUND", src, Vector3(p.x, RealmLayout.macro_height(p.x, p.y), p.y))
		return
	var y: float = (hit.position as Vector3).y
	var at := Vector3(p.x, y, p.y)
	if a._solid_at(at + Vector3.UP * 0.9):
		_fault(qid, "INSIDE_SOLID", src, at, _free_near(p))
	var wl := RealmLayout.water_level_at(p.x, p.y)
	if not is_nan(wl) and wl - y > WADE:
		_fault(qid, "UNDERWATER", src, at, "water %.1f m over the ground; %s" % [wl - y, _free_near(p)])


## The nearest spot round p (rings of 1 m out to 14 m) a wanderer can stand at: open, dry, on the ground: where a faulted
## point could move to, and how far that is (a point on an altar or a bell is fine if the free spot is a step away).
func _free_near(p: Vector2) -> String:
	for r in range(1, 15):
		var n := maxi(8, r * 6)
		for i in n:
			var q := p + Vector2.from_angle(TAU * float(i) / float(n)) * float(r)
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 300.0, q.y), Vector3(q.x, -120.0, q.y), Layers.WORLD))
			if h.is_empty():
				continue
			var gy: float = (h.position as Vector3).y
			if absf(gy - RealmLayout.macro_height(q.x, q.y)) > 6.0:
				continue                                   # a roof, not the ground
			var wl := RealmLayout.water_level_at(q.x, q.y)
			if not is_nan(wl) and wl - gy > 0.3:
				continue
			if a._solid_at(Vector3(q.x, gy + 0.9, q.y)):
				continue
			return "free %d m off at (%.1f, %.1f)" % [r, q.x, q.y]
	return "no free spot within 14 m"


func _fault(qid: String, what: String, src: String, at: Vector3, detail := "") -> void:
	_faults[qid] = int(_faults.get(qid, 0)) + 1
	a._row("QUEST", what, src, at, detail)


# --- givers ------------------------------------------------------------------------------------------------------

func _npc_nodes() -> Dictionary:
	var tree := a.get_tree()
	var pool: Array = tree.get_nodes_in_group("villager")
	pool.append_array(tree.get_nodes_in_group("keep"))
	pool.append_array(tree.get_nodes_in_group(Groups.INTERACTABLE))
	var out := {}
	for n: Node in pool:
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var id := Giver.npc_id(n)
		if id != "" and not out.has(id):
			out[id] = n
	return out


func _giver(qid: String, id: String, role: String, npcs: Dictionary) -> void:
	var src := "%s %s %s" % [qid, role, id]
	var n: Node3D = npcs.get(id)
	if n == null:
		_fault(qid, "GIVER_MISSING", src, Vector3.ZERO)
		return
	_points[qid] = int(_points.get(qid, 0)) + 1
	var gp := n.global_position
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(gp + Vector3.UP * 0.6, gp + Vector3.DOWN * GROUND_R, MASK))
	if down.is_empty():
		_fault(qid, "GIVER_AIR", src, gp, "no ground within %.1f m under" % GROUND_R)
	if not RealmLayout.BOUNDS.has_point(Vector2(gp.x, gp.z)):
		_fault(qid, "OUT_OF_BOUNDS", src, gp)
	var rd := RealmLayout.path_dist(Vector2(gp.x, gp.z))
	if rd > ROAD_FAR:
		_fault(qid, "GIVER_OFF_ROAD", src, gp, "%.0f m from the nearest road" % rd)


# --- routes (the nav) --------------------------------------------------------------------------------------------

func _nav_path(from: Vector2, to: Vector2) -> PackedVector3Array:
	var ya := RealmLayout.ground(space, from.x, from.y)
	var yb := RealmLayout.ground(space, to.x, to.y)
	return NavigationServer3D.map_get_path(NavAssist.map, Vector3(from.x, ya, from.y), Vector3(to.x, yb, to.y), true)


func _reaches(path: PackedVector3Array, to: Vector2) -> bool:
	return path.size() >= 2 and Vector2(path[path.size() - 1].x, path[path.size() - 1].z).distance_to(to) <= ROUTE_END


## An escort / defend / vigil / carry target is reachable on the nav from the spawn.
func _route(qid: String, label: String, to: Vector2) -> void:
	if not _nav_ok:
		return
	if not _reaches(_nav_path(Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z), to), to):
		_fault(qid, "NO_ROUTE", "%s %s" % [qid, label], Vector3(to.x, RealmLayout.macro_height(to.x, to.y), to.y), "no nav path from the spawn")


## One leg of an escort's own path.
func _leg(qid: String, label: String, from: Vector2, to: Vector2) -> void:
	if not _nav_ok:
		return
	if not _reaches(_nav_path(from, to), to):
		_fault(qid, "NO_ROUTE", "%s %s" % [qid, label], Vector3(to.x, RealmLayout.macro_height(to.x, to.y), to.y), "no nav path from (%.1f, %.1f)" % [from.x, from.y])


# --- the pieces outside the step data ------------------------------------------------------------------------------

## Every pickup's spot (the world side finds a floor near it: it must have one to find).
func _pickups() -> void:
	for k: String in Chains.PICKUPS:
		var pd: Dictionary = Chains.PICKUPS[k]
		var qid := String(pd.get("quest", "pickups"))
		if not _points.has(qid):
			_points[qid] = 0
			_faults[qid] = 0
		_point(qid, "pickup:" + k, pd.near as Vector2)


## Joram's walk and Father Harrow's hollow, the story's own moving pieces.
func _story_pieces() -> void:
	var e: Dictionary = Chains.ESCORT
	var qid := String(e.get("quest", "forty_first"))
	_point(qid, "ESCORT.to", e.to as Vector2)
	_point(qid, "ESCORT.stone", e.stone as Vector2)
	_leg(qid, "ESCORT.to", Vector2(RealmLayout.SPAWN.x, RealmLayout.SPAWN.z), e.to as Vector2)
	var h: Dictionary = Chains.HOLLOW
	_point(String(h.get("quest", "slow_way")), "HOLLOW.near", h.near as Vector2)


# --- markers -----------------------------------------------------------------------------------------------------

func _off(src: String, named: String, at: Vector2, expect: Vector2, r := MARKER_R) -> void:
	var d := at.distance_to(expect)
	if d > r:
		a._row("MARKER", "MARKER_OFF", src, Vector3(at.x, 0.0, at.y), "names %s at (%.1f, %.1f): %.1f m off" % [named, expect.x, expect.y, d])


## What a place is, by name: every zone anchor (fire / poi / camp) and region centre, so a pin can be held to the nearest of its own kind.
func _anchor_points() -> Array:
	var out: Array = []                       # [name, Vector2]
	for z: String in RealmLayout.SLOTS:
		for s: Dictionary in RealmLayout.SLOTS[z]:
			out.append(["%s %s" % [z, s.kind], s.at as Vector2])
	for r: Dictionary in RealmLayout.REGIONS:
		if r.has("c"):
			out.append(["region " + String(r.id), r.c as Vector2])
		for b: Dictionary in r.get("blobs", []):
			out.append(["region %s blob" % String(r.id), b.c as Vector2])
	for n in a.get_tree().get_nodes_in_group(Groups.BRAZIER):
		out.append(["brazier " + String(n.name), Vector2((n as Node3D).global_position.x, (n as Node3D).global_position.z)])
	return out


func _nearest(at: Vector2, pts: Array) -> Array:
	var best: Array = ["nothing", Vector2.INF]
	var bd := INF
	for p: Array in pts:
		var d := at.distance_to(p[1] as Vector2)
		if d < bd:
			bd = d
			best = p
	return best


func _markers() -> void:
	var pts := _anchor_points()
	# map pins: the places their constants name, else the nearest anchor of the zone they sit in
	var exact := {"lm_chapel": RealmLayout.CHAPEL_C, "lm_henge": RealmLayout.HENGE_C, "lm_spire": RealmLayout.SPIRE_C, "lm_well": RealmLayout.WELL_C,
		"lm_oak": RealmLayout.OAK_C, "lm_keg": RealmLayout.TAVERN.get_center(), "lm_quarry": RealmLayout.QUARRY_C}
	for l: Array in Landmarks.LIST:
		var id := String(l[0])
		var at: Vector2 = l[2]
		if exact.has(id):
			_off("pin " + id, String(l[1]), at, exact[id], PIN_R)
		else:
			var nb := _nearest(at, pts)
			_off("pin " + id, "%s (%s)" % [String(l[1]), String(nb[0])], at, nb[1] as Vector2, PIN_R)
	# the Saltmarket marker, the Keg's door (the guide and the first hour): read from the place they name
	_off("QuestMarkers.saltmarket", "Saltmarket's fire", QMarkers.saltmarket(), _slot("saltmarket", "fire"), 10.0)
	var kd: Vector3 = Guide.KEG_DOOR
	var door := Vector2(kd.x, kd.z)
	var tav := RealmLayout.TAVERN
	var nearest_tav := Vector2(clampf(door.x, tav.position.x, tav.end.x), clampf(door.y, tav.position.y, tav.end.y))
	_off("Guide.KEG_DOOR", "the Kindled Keg", door, nearest_tav)
	# a task's pickup taken from a camp's fire: the world side finds it beside that fire
	var qw := a.get_tree().get_first_node_in_group("quests")
	var village: Node = qw.get("village") if qw != null else null
	for k: String in Chains.PICKUPS:
		var camp := String(Chains.PICKUPS[k].get("camp", ""))
		if camp == "" or village == null or not village.has_method("anchor"):
			continue
		var f: Vector3 = village.call("anchor", "@fire_" + camp)
		if f != Vector3.INF:
			_off("pickup " + k, "the fire of " + camp, Chains.PICKUPS[k].near as Vector2, Vector2(f.x, f.z))
	# a named rare's bounty: the step's place against the rare's spots
	for qid: String in Chains.ORDER:
		for st: Dictionary in (Chains.QUESTS.get(qid, {}) as Dictionary).get("steps", []):
			var rares: Array = st.get("rares", [])
			if rares.size() == 1 and st.get("at") is Vector2 and Rares.RARES.has(String(rares[0])):
				# a rare rises at one of its spots per night (its marker is that night's): the step must name one of them
				var near_spot: Vector2 = st.at
				var best := INF
				for sp: Vector2 in (Rares.RARES[String(rares[0])] as Dictionary).get("spots", []):
					if sp.distance_to(st.at as Vector2) < best:
						best = sp.distance_to(st.at as Vector2)
						near_spot = sp
				_off("%s rare %s" % [qid, rares[0]], "the rare's nearest spot", st.at as Vector2, near_spot)
	# the escort's stair and its waystone are one place
	_off("ESCORT", "the waystone by the stair", Chains.ESCORT.to as Vector2, Chains.ESCORT.stone as Vector2)


func _slot(zone: String, kind: String) -> Vector2:
	for s: Dictionary in RealmLayout.SLOTS.get(zone, []):
		if String(s.kind) == kind:
			return s.at as Vector2
	return Vector2.INF
