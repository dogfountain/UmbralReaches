extends Node3D
## People on the roads (docs/living_realm.md): pilgrims, the Watch's patrols, peddlers, a mother and her boy, fishers,
## a messenger, mourners. Built by the life module (wildlife.gd) after the village; "Wayfarers" under the zone root.
##
## The ways are one network (road_graph.gd); its havens are the towns, every brazier and outpost fire near a way, and
## the watch posts. Stretches that pass a camp's ground (EnemySpawner.REALM_CAMPS, the camp slots, the elites'
## haunts) are not walked: the living keep to the safe roads between lit places, so the dark country stays empty and
## the roads near the towns are walked. A party lives near its home (WayfarerDB.PARTIES) and goes haven to haven:
##   WALK  along its way in file, the lantern first           REST  at a fire: warming, watching, praying, talking
##   AWAY  inside a town for a while (unseen)                 FLEE  turned back (or hurrying on) from a hollowed thing
##   HALT  a patrol stands and faces the dark
## A lit brazier draws them (a fire you kindled is a place to rest); a dark one is passed, or prayed at.
## Far off a party is a point on its way and a lantern's glow (wayfarer_lamp.gdshader: one MultiMesh, no script per
## frame beyond moving it); within NEAR_ON of the camera its people are drawn and walk (villager.gd in follow mode:
## real feet on the ground, steering round what is in the way). They stop and greet the wanderer (a few words of
## babble) when she comes close, and step round her.
## (30 Nov) The road lanterns' MultiMesh box is the whole Realm's (RealmLayout.BOUNDS: it was the old Realm's, so the Far
## Reaches' lanterns could be culled with the box out of view, B4.1); the Far Reaches' towns are read from their own plan
## (reach_towns_plan.gd TOWNS: centre and reach), not a copy that had drifted 8-23 m (NPC-13); a patrol of the Watch stands
## its ground and faces what comes (it fled once a foe was inside 9 m); a peddler sells from his pack (trade_spot.gd) and
## stops a while for the wanderer; the rain hurries everyone and shortens their rests (settle_clock.gd's rule).
## Load by path: const Wayfarers := preload("res://core/life/wayfarers/wayfarers.gd")

const TickPhase := preload("res://core/util/tick_phase.gd")
const RoadGraph := preload("res://core/life/wayfarers/road_graph.gd")
const DB := preload("res://core/life/wayfarers/wayfarer_db.gd")
const VillagerScript := preload("res://core/life/village/villager.gd")
const Voice := preload("res://core/npc/npc_voice.gd")
const LifeKit := preload("res://core/life/wildlife/life_kit.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const LAMP_SH := preload("res://core/life/wayfarers/wayfarer_lamp.gdshader")
const Plan := preload("res://core/world/realm/reach_towns_plan.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Clock := preload("res://core/life/settle/settle_clock.gd")

## Towns: where they live and go indoors (the Far Reaches' three are added from their plan: `towns()`).
const TOWNS := {"Hearthward": Vector2(6.0, 38.0), "Weirford": Vector2(-303.0, 86.5), "Saltmarket": Vector2(321.0, 124.5)}
## How far out a town's edge is (its region's radius; the Far Reaches' are their plan's reach).
const TOWN_EDGE := {"Hearthward": 36.0, "Weirford": 28.0, "Saltmarket": 22.0}


## Every town by name: TOWNS, and the Far Reaches' from reach_towns_plan.gd TOWNS (centre `c`, reach `r`).
static func towns() -> Dictionary:
	var out := TOWNS.duplicate()
	for tid: String in Plan.TOWNS:
		var t: Dictionary = Plan.TOWNS[tid]
		out[String(t.name)] = t.c
	return out


static func town_edge(nm: String) -> float:
	if TOWN_EDGE.has(nm):
		return float(TOWN_EDGE[nm])
	for tid: String in Plan.TOWNS:
		var t: Dictionary = Plan.TOWNS[tid]
		if String(t.name) == nm:
			return float(t.r)
	return 22.0
## Homes that are not towns (the fire nearest is home).
const PLACES := {"Kings' Barrows": Vector2(-477.0, 127.5), "the Cairns": Vector2(450.0, 412.5), "the Siege Lines": Vector2(-317.0, 157.5),
	"the Southwood": Vector2(225.0, 427.5), "the Long Arches": Vector2(-36.0, 460.5), "the Greyfell": Vector2(-465.0, -115.5)}

const NEAR_ON := 92.0             ## a party's people are made real within this of the camera
const NEAR_OFF := 108.0           ## and put away past this (their rigs have faded by then)
const RIG_RANGE := 60.0           ## the people's bodies and their lantern's glass end here (villager_rig.gd), pushed out by the tier (fade_guard.gd): `_drawn`
const CAMP_R := 22.0              ## a way this near a camp is not walked (a grunt chases 11-14 m from where it stands)
const SNAP := 26.0                ## a fire further than this from a way is not a haven
const AHEAD := 3.4                ## the leader walks after a point this far on along the way
const SEE_R := 20.0               ## a hollowed thing this near sends them back
const CALM_R := 34.0              ## ... and none this near for CALM_T seconds lets them go on
const CALM_T := 5.0
const GREET_R := 5.0

enum { WALK, REST, AWAY, FLEE, HALT }

var village                        ## the village director (village.gd): its walking network's floor probe
var director                       ## the Wildlife (life_director.gd): the near hollowed things
var graph: RoadGraph
var havens: Array = []             ## {name, kind: town/fire/post, at: Vector2, node: int, brazier: Node3D}
var places: Array = []             ## the havens, then the roads' dark ends (kind "turn"): where a way goes on into a camp's reach and people turn back
var parties: Array = []
var lamps: MultiMeshInstance3D
var report: Array[String] = []
var _drawn := RIG_RANGE * StreamingQuality.range_k() + 8.0      ## how far off a person of the road is still drawn
var greets := 0                    ## (tests)
var flights := 0
var arrivals := 0
var _rng := RandomNumberGenerator.new()
var _t4 := 0.0
var _t10 := 0.0
var _t_adv := 0.0
var _adv := 0.0                    ## time saved up for the far parties' walk (_advance)
var _tide := false
var _cam := Vector3.ZERO


static func build(root: Node) -> void:
	if root.get_node_or_null("Wayfarers") != null or "--no-wayfarers" in OS.get_cmdline_user_args():
		return
	var v := root.get_node_or_null("Village")
	if v == null:
		return
	var t := Time.get_ticks_usec()
	var w := new()
	w.name = "Wayfarers"
	root.add_child(w)
	w._build(root, v)
	Realm.prof_add("life: wayfarers", t)


func _build(root: Node, v: Node) -> void:
	_t4 = TickPhase.first(self, 0.25)
	village = v
	director = root.get_node_or_null("Wildlife")
	_rng.seed = 91001
	add_to_group(&"life_census")
	graph = RoadGraph.new()
	graph.build(RealmLayout.PATHS)
	graph.mark_unsafe(no_go(), CAMP_R)
	_havens(root)
	_dark_ends()
	var stops: Array[int] = []
	for h: Dictionary in places:
		stops.append(int(h.node))
	graph.compress(stops)
	_lamps()
	var roams: Array = DB.PARTIES.map(_roam_of)
	for i: int in kept_parties(roams):
		_party(DB.PARTIES[i], roams[i])
	Events.gloom_tide.connect(func(on: bool) -> void: _tide = on)      # (14 Dec: typed, no has_signal guard)
	report.append("%d nodes (%d kept), %d havens, %d parties" % [graph.pts.size(), graph.cnode.size(), havens.size(), parties.size()])
	print("LIFE wayfarers: ", " | ".join(report))


## What a way must keep off to be walked: the camps someone stands at, with their rounds (the thinned ones are only dressed: 27 of
## them shut 440 m of road), the elites' haunts and the raids.
static func no_go() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c: Dictionary in EnemySpawner.standing():
		out.append(Vector2((c.at as Vector3).x, (c.at as Vector3).z))
		for q: Variant in c.get("patrol", []):
			out.append(q if q is Vector2 else Vector2(q.x, q.z))
	for el: Dictionary in (load("res://core/life/encounters/elites.gd").ELITES as Dictionary).values():
		for h: Vector2 in el.get("haunt", []):
			out.append(h)
	for rd: Dictionary in RealmLayout.RAIDS:
		out.append(rd.c as Vector2)
	return out


## Luke, 22 Nov: "Reduce the life in the world by 20%": the parties walked, KEEP of the people on the roads. Down the table a
## party is left out when walking it would put the kept share further from KEEP; each kind's first party always walks. A party whose
## home no safe way leaves (`roams`: the places each can walk between) is no part of the count. Returns their rows in the table.
const KEEP := 0.8
static func kept_parties(roams: Array) -> Array[int]:
	var out: Array[int] = []
	var seen := 0
	var kept := 0
	var kinds := {}
	for i in DB.PARTIES.size():
		var spec: Dictionary = DB.PARTIES[i]
		if (roams[i] as Array).size() < 2:
			continue
		var n: int = (spec.people as Array).size()
		seen += n
		var want := KEEP * float(seen)
		if not kinds.has(spec.kind) or absf(float(kept + n) - want) <= absf(float(kept) - want):
			kinds[spec.kind] = true
			out.append(i)
			kept += n
	return out


# --- havens -----------------------------------------------------------------------------------------

func _havens(root: Node) -> void:
	var all := towns()
	for nm: String in all:
		# a town's haven is its edge (where a way leaves it): travellers go in and out there and never stand about
		# in its square among its own people
		var at: Vector2 = all[nm]
		var edge_r := town_edge(nm)
		var n := -1
		var bd := INF
		for i in graph.pts.size():
			if (graph.adj[i] as Array).is_empty():
				continue
			var d := graph.pts[i].distance_to(at)
			if d >= edge_r and d < bd:
				bd = d
				n = i
		if n >= 0 and bd < edge_r + 30.0:
			havens.append({"name": nm, "kind": "town", "at": graph.pts[n], "node": n, "brazier": null})
	var fires: Array = []
	for b in root.find_children("*", "Brazier", true, false):
		fires.append([(b as Node3D).global_position, b])
	var outs: Dictionary = village.get("outpost_at")
	for id: String in outs:
		fires.append([outs[id] as Vector3, null])
	for f: Array in fires:
		var p: Vector3 = f[0]
		var q := Vector2(p.x, p.z)
		var n := graph.nearest(q, SNAP)
		if n < 0:
			continue
		var dup := false
		for h: Dictionary in havens:
			if (h.at as Vector2).distance_to(q) < 8.0:
				dup = true
		if not dup:
			havens.append({"name": String((f[1] as Node).name) if f[1] != null else "outpost", "kind": "fire", "at": q, "node": n, "brazier": f[1]})
	for wp in get_tree().get_nodes_in_group(&"watch_post"):
		var p2 := (wp as Node3D).global_position
		var q2 := Vector2(p2.x, p2.z)
		var n2 := graph.nearest(q2, SNAP)
		if n2 >= 0:
			havens.append({"name": String(wp.get("title")), "kind": "post", "at": q2 + ((graph.pts[n2] - q2).normalized() * 3.0 if graph.pts[n2].distance_to(q2) > 3.0 else Vector2.ZERO), "node": n2, "brazier": null})


## The havens, and the roads' dark ends: as far as a way is safe it is walked, and there they look on into the dark and turn back
## (30 m or more from any haven).
func _dark_ends() -> void:
	places = havens.duplicate()
	for n3 in graph.dark_ends():
		var q3 := graph.pts[n3]
		if places.all(func(h: Dictionary) -> bool: return (h.at as Vector2).distance_to(q3) > 30.0):
			places.append({"name": "a dark end", "kind": "turn", "at": q3, "node": n3, "brazier": null})


func _lit(h: Dictionary) -> bool:
	var b: Variant = h.brazier
	if b == null or not is_instance_valid(b):
		return true
	return (b as Brazier).lit


## Where a party stands on arriving: the way's node for a town, a step short of the fire for a fire, the post.
func _stand(hi: int, from: Vector2) -> Vector2:
	var h: Dictionary = places[hi]
	if String(h.kind) == "fire":
		var at: Vector2 = h.at
		var d := (from - at)
		return at + (d.normalized() if d.length() > 0.1 else Vector2(1, 0)) * 3.4
	return h.at


# --- parties ----------------------------------------------------------------------------------------

## The places a party of the table can walk between: its home, and what the safe ways reach from it within its `roam`.
func _roam_of(spec: Dictionary) -> Array[int]:
	var roam: Array[int] = []
	var home := _home_haven(String(spec.home))
	if home < 0:
		report.append("no home for %s at %s" % [spec.kind, spec.home])
		return roam
	var dist := graph.reach(int(places[home].node))
	for hi in places.size():
		var cn: Variant = graph.cid.get(int(places[hi].node))
		if cn != null and dist[int(cn)] <= float(spec.roam):
			if String(places[hi].kind) == "post" and String(spec.kind) != "patrol":
				continue
			roam.append(hi)
	if roam.size() < 2:
		report.append("%s at %s: nowhere to go" % [spec.kind, spec.home])
	return roam


func _party(spec: Dictionary, roam: Array[int]) -> void:
	var home := _home_haven(String(spec.home))
	var kind := String(spec.kind)
	var p := {"kind": kind, "spec": DB.KINDS[kind], "home": home, "roam": roam, "people": [], "at": home, "to": -1,
		"route": PackedVector2Array(), "cum": PackedFloat32Array(), "s": 0.0, "dir": 1.0, "state": WALK, "t": 0.0,
		"near": false, "greet_t": 0.0, "calm_t": 0.0, "speed": float(DB.KINDS[kind].speed) * _rng.randf_range(0.92, 1.08),
		"phase": _rng.randf() * TAU, "spots": [], "act": "", "seen_t": 0.0, "lamp_i": parties.size(), "name": "%s of %s" % [kind, spec.home]}
	var i := 0
	for look: Dictionary in spec.people:
		p.people.append(_person(look, kind, parties.size(), i))
		i += 1
	parties.append(p)
	# a start somewhere along a first way, so the roads are walked from the first minute
	if _depart(p, Vector2(places[home].at)):
		p.s = _rng.randf_range(0.1, 0.8) * float(p.cum[p.cum.size() - 1])
		if _rng.randf() < 0.25:
			_arrive(p)
			p.t = _rng.randf_range(5.0, float(p.t))
	else:
		# no way out from home just now: they stay by it a while and try again (never a walk on an empty way)
		p.state = REST
		p.act = ""
		p.t = 30.0
		p.spots = _ring(p, home)
	_hide_people(p)


func _home_haven(nm: String) -> int:
	var at: Vector2 = towns().get(nm, PLACES.get(nm, Vector2.INF))
	if at == Vector2.INF:
		return -1
	var best := -1
	var bd := 60.0
	for hi in havens.size():               # (the first of `places`)
		var h: Dictionary = places[hi]
		var d := (h.at as Vector2).distance_to(at)
		if String(h.name) == nm:
			return hi
		if d < bd:
			bd = d
			best = hi
	return best


func _person(look: Dictionary, kind: String, pi: int, i: int) -> VillagerScript:
	var rig := DB.rig_look(look)
	var lamp := String(rig.get("l", "")) == "lantern" or String(rig.get("r", "")) == "candle"
	var v: VillagerScript = VillagerScript.new()
	v.setup("road_%d_%d" % [pi, i], {"name": "A traveller", "camp": "road", "fearless": true, "speed": 1.0, "routines": {}, "light": lamp, "rig": rig}, village)
	add_child(v)
	v.remove_from_group(Groups.INTERACTABLE)
	v.remove_from_group("villager")          # not Hearthward's: they walk off its map
	v.set_meta(&"wayfarer", kind)
	if kind == "peddler" and i == 0:
		# the pack is for sale (30 Nov, NPC-7): [E] at the peddler opens it (village_shop.gd "peddler")
		v.get_node("InteractSense").queue_free()      # one prompt on him, the pack's: his own "Talk to" lay a metre nearer and took the key
		var spot: Node3D = (load("res://core/life/folk/trade_spot.gd") as GDScript).new()
		spot.name = "Trade"
		spot.set("who", "peddler")
		spot.set("npc", v)
		v.add_child(spot)
		spot.position = Vector3(0.0, 1.0, 0.0)
	return v


## Pick where to go next from `p.at` and set the way there. False when there is nowhere. `foe`: a way whose first steps lead from it
## (the least toward it of those tried, if none does).
func _depart(p: Dictionary, from: Vector2, foe := Vector2.INF) -> bool:
	var at: int = p.at
	var kind := String(p.kind)
	var cands: Array = []
	var total := 0.0
	for hi: int in p.roam:
		if hi == at or (places[hi].at as Vector2).distance_to(places[at].at as Vector2) < 25.0:
			continue
		var h: Dictionary = places[hi]
		var w := 1.0
		match String(h.kind):
			"town":
				w = 2.0
			"fire":
				w = 3.0 if _lit(h) else (1.4 if kind in ["pilgrims", "mourners"] else 0.5)
			"post":
				w = 3.0
			"turn":
				w = 1.0
		if hi == p.home:
			w *= 1.5
		cands.append([hi, w])
		total += w
	var best := INF
	for _try in 6:                          # (30 Nov: a bare `_rng.randf()` here, its draw thrown away, is gone)
		if cands.is_empty():
			break
		var pick := _rng.randf() * total
		var chosen: Array = cands[0]
		for c: Array in cands:
			pick -= float(c[1])
			if pick <= 0.0:
				chosen = c
				break
		var to: int = chosen[0]
		var edges := graph.route(int(places[at].node), int(places[to].node))
		if edges.is_empty():
			cands.erase(chosen)
			total -= float(chosen[1])
			continue
		var line := RoadGraph.polyline(edges, from, _stand(to, graph.pts[int(places[to].node)]))
		if foe != Vector2.INF:
			var toward := (line[mini(7, line.size() - 1)] - from).normalized().dot((foe - from).normalized())      # (the way's first 10 m)
			if toward < best:
				best = toward
				_set_way(p, to, line)
			if toward < 0.0:
				return true
			cands.erase(chosen)
			total -= float(chosen[1])
			continue
		_set_way(p, to, line)
		return true
	return best < INF


func _set_way(p: Dictionary, to: int, line: PackedVector2Array) -> void:
	p.to = to
	p.route = line
	var cum := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		cum.append(cum[k - 1] + line[k].distance_to(line[k - 1]))
	p.cum = cum
	p.s = 0.0
	p.dir = 1.0
	p.state = WALK
	p.calm_t = 0.0


func _pos(p: Dictionary, s: float) -> Vector2:
	var line: PackedVector2Array = p.route
	var cum: PackedFloat32Array = p.cum
	if line.is_empty():
		return places[int(p.at)].at
	s = clampf(s, 0.0, cum[cum.size() - 1])
	var k := cum.bsearch(s)
	if k <= 0:
		return line[0]
	if k >= line.size():
		return line[line.size() - 1]
	var seg := cum[k] - cum[k - 1]
	return line[k - 1].lerp(line[k], (s - cum[k - 1]) / maxf(seg, 0.001))


func _len(p: Dictionary) -> float:
	var cum: PackedFloat32Array = p.cum
	return cum[cum.size() - 1] if not cum.is_empty() else 0.0


## The way's distance nearest to q, searched round s0.
func _project(p: Dictionary, q: Vector2, s0: float) -> float:
	var line: PackedVector2Array = p.route
	var cum: PackedFloat32Array = p.cum
	if line.size() < 2:
		return 0.0
	var k0 := clampi(cum.bsearch(s0) - 12, 0, line.size() - 2)
	var k1 := clampi(k0 + 24, 0, line.size() - 2)
	var best := s0
	var bd := INF
	for k in range(k0, k1 + 1):
		var a := line[k]
		var b := line[k + 1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		if d < bd:
			bd = d
			best = cum[k] + (cum[k + 1] - cum[k]) * t
	return best


func _arrive(p: Dictionary) -> void:
	arrivals += 1
	var at: int = p.to if float(p.dir) > 0.0 else int(p.at)
	p.at = at
	var h: Dictionary = places[at]
	var spec: Dictionary = p.spec
	p.dir = 1.0
	match String(h.kind):
		"town":
			if bool(p.near):
				# in view: they stop at the town's edge and talk a while, then go on (nobody vanishes in plain sight)
				p.state = REST
				p.act = "chat"
				p.t = _rng.randf_range(10.0, 22.0)
			else:
				p.state = AWAY
				p.t = _rng.randf_range(float(spec.away[0]), float(spec.away[1])) * (0.5 if _tide else 1.0)
		"turn":
			p.state = REST
			p.act = "watch" if String(p.kind) == "patrol" else "idle"
			p.t = _rng.randf_range(4.0, 9.0)
		"fire", "post":
			var act := ""
			if String(h.kind) == "post":
				act = "watch" if String(p.kind) == "patrol" else ""
			elif _lit(h):
				act = String(spec.rest)
			else:
				act = String(spec.dark)
			if act == "":
				p.state = REST
				p.act = ""
				p.t = _rng.randf_range(2.0, 5.0)
			else:
				p.state = REST
				p.act = act
				p.t = _rng.randf_range(float(spec.rest_t[0]), float(spec.rest_t[1])) * (0.4 if _tide else 1.0) * (0.5 if _raining() and String(h.kind) != "post" else 1.0)
	p.spots = _ring(p, at)
	if bool(p.near):
		_settle(p)


## Spots round a fire (or a post) for each of the party, facing it: a settlement's from outside its ring of seats, each on clear ground.
func _ring(p: Dictionary, hi: int) -> Array:
	var h: Dictionary = places[hi]
	var c: Vector2 = h.at
	var n := (p.people as Array).size()
	var out: Array = []
	var start := _rng.randf() * TAU
	var r := 2.5 if String(h.kind) == "fire" else 1.6
	if String(h.kind) == "fire":
		var all := towns()
		for nm: String in all:
			if (all[nm] as Vector2).distance_to(c) < town_edge(nm):
				r = 4.9 if nm == "Hearthward" else 3.8            # (settle_sites.gd seat_r, and the people's backs)
	var a := start
	for i in n:
		var q := c + Vector2.from_angle(a) * r
		for _k in 8:
			if not Phys.open() or village.nav.ok_at(q.x, q.y) != Vector3.INF:
				break
			a += 0.35
			q = c + Vector2.from_angle(a) * r
		out.append(q)
		a += TAU / float(maxi(n, 1)) * 0.55
	return out


# --- the frame --------------------------------------------------------------------------------------

var perf_us := 0.0                  ## this node's script time a frame (µs, eased; the people's own villager.gd is apart)


## On the physics tick: the parties are logic (their people walk themselves), and coming near they are set on the floor by
## ray (physics runs on its own thread).
func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_frame(dt)
	perf_us = lerpf(perf_us, float(Time.get_ticks_usec() - t0), 0.02)


func _frame(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_cam = cam.global_position
	# the parties off in the roads (not near: nobody sees them) move along their routes ten times a second with the time saved up:
	# the same distance and the same waits, an arrival at most a tenth of a second later (the people near are walked by _drive)
	_adv += dt
	_t_adv -= dt
	if _t_adv <= 0.0:
		_t_adv = TickPhase.next(_t_adv, 0.1)
		_advance(_adv)
		_adv = 0.0
	_t10 -= dt
	if _t10 <= 0.0:
		_t10 = TickPhase.next(_t10, 0.1)
		_lamps_step()
	_t4 -= dt
	if _t4 <= 0.0:
		_t4 = TickPhase.next(_t4, 0.25)
		for p: Dictionary in parties:
			_lod(p)
			if bool(p.near):
				_drive(p, 0.25)


func _advance(dt: float) -> void:
	var k := (1.6 if _tide else 1.0) * (1.2 if _raining() else 1.0)
	for p: Dictionary in parties:
		if bool(p.near):
			continue
		match int(p.state):
			WALK, FLEE:
				p.s = float(p.s) + float(p.dir) * float(p.speed) * k * dt
				if float(p.s) >= _len(p) or float(p.s) <= 0.0:
					_arrive(p)
			REST, AWAY, HALT:
				p.t = float(p.t) - dt
				if float(p.t) <= 0.0:
					_leave(p)


func _leave(p: Dictionary) -> void:
	var from: Vector2 = places[int(p.at)].at
	if int(p.state) == AWAY and _seen(from):
		p.t = 3.0                                # (nobody appears on the road in plain sight: they set out when she looks away)
		return
	if bool(p.near) and not (p.people as Array).is_empty():
		var lp: Vector3 = (p.people[0] as Node3D).global_position
		from = Vector2(lp.x, lp.z)
		for v: VillagerScript in p.people:
			v.release()
	if not _depart(p, from):
		p.state = REST
		p.t = 20.0
	elif bool(p.near):
		_walkers(p)


## Would someone made real at `at` be seen to appear there?
func _seen(at: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and Vector2(_cam.x, _cam.z).distance_to(at) < _drawn and cam.is_position_in_frustum(Vector3(at.x, RL.height_at(at.x, at.y) + 1.0, at.y))


## Made real near the camera, put away beyond it.
func _lod(p: Dictionary) -> void:
	var at := _lead_xz(p)
	var d := Vector2(_cam.x, _cam.z).distance_to(at)
	if not bool(p.near) and d < NEAR_ON and int(p.state) != AWAY:
		_show_people(p)
	elif bool(p.near) and (d > NEAR_OFF or int(p.state) == AWAY):
		if int(p.state) in [WALK, FLEE]:
			p.s = _project(p, at, float(p.s))
		elif int(p.state) == HALT:
			p.s = _project(p, at, float(p.s))
			p.state = WALK                       # (a greeting or a stand, left behind: on along the way)
		_hide_people(p)


func _lead_xz(p: Dictionary) -> Vector2:
	if bool(p.near) and not (p.people as Array).is_empty():
		var lp: Vector3 = (p.people[0] as Node3D).global_position
		return Vector2(lp.x, lp.z)
	if int(p.state) in [WALK, FLEE]:
		return _pos(p, float(p.s))
	var spots: Array = p.spots
	return spots[0] if not spots.is_empty() else places[int(p.at)].at


func _show_people(p: Dictionary) -> void:
	p.near = true
	var gap := float(p.spec.gap)
	var i := 0
	for v: VillagerScript in p.people:
		var q := Vector2.ZERO
		if int(p.state) in [WALK, FLEE]:
			q = _pos(p, float(p.s) - float(p.dir) * gap * float(i))
		else:
			var spots: Array = p.spots
			q = spots[i] if i < spots.size() else _lead_xz(p)
		v.global_position = Vector3(q.x, village.nav.floor_at(q.x, q.y), q.y)
		v.visible = true
		v.process_mode = Node.PROCESS_MODE_INHERIT
		v.body.collision_layer = Layers.PROPS
		v.release()
		v.hurry = 1.0
		i += 1
	if int(p.state) in [WALK, FLEE]:
		_walkers(p)
	else:
		_settle(p, true)


func _hide_people(p: Dictionary) -> void:
	p.near = false
	for v: VillagerScript in p.people:
		v.release()
		v.visible = false
		v.process_mode = Node.PROCESS_MODE_DISABLED
		if v.body != null:
			v.body.collision_layer = 0           # an unseen traveller is not a wall in the road


## Walking: the leader after a point AHEAD on the way, the rest after the one in front of them.
func _walkers(p: Dictionary) -> void:
	var people: Array = p.people
	var hurry := 1.9 if int(p.state) == FLEE else (1.5 if _tide else (1.2 if _raining() else 1.0))
	for i in people.size():
		var v: VillagerScript = people[i]
		v.pinned = false
		v.speed = float(p.speed) / 1.2 * (1.0 if i == 0 else 1.15)
		v.hurry = hurry
		if i > 0:
			v.follow = people[i - 1]
			v.follow_gap = float(p.spec.gap)
			v.follow_wait_r = 1.0e9          # (an escort waits for the wanderer; a traveller who fell behind catches up)
	_lead_on(p)


func _lead_on(p: Dictionary) -> void:
	var lead: VillagerScript = p.people[0]
	var q := _pos(p, float(p.s) + float(p.dir) * AHEAD)
	lead.follow = Vector3(q.x, lead.global_position.y, q.y)


## At a fire or a post: each walks to their spot round it and, there, holds the party's act facing it.
func _settle(p: Dictionary, snap := false) -> void:
	var spots: Array = p.spots
	var h: Dictionary = places[int(p.at)]
	var c: Vector2 = h.at
	var i := 0
	for v: VillagerScript in p.people:
		var q: Vector2 = spots[i] if i < spots.size() else c
		if snap:
			v.global_position = Vector3(q.x, village.nav.floor_at(q.x, q.y), q.y)
		var there := snap or v.global_position.distance_to(Vector3(q.x, v.global_position.y, q.y)) < 0.6
		if there and String(p.act) != "":
			if not (v.pinned and v.act == String(p.act)):
				v.hold(String(p.act), Vector3(c.x, v.global_position.y, c.y))
		elif not there and not v.pinned:
			v.follow = Vector3(q.x, v.global_position.y, q.y)
		i += 1


## A near party, four times a second: the leader's point on the way, arrival, the wanderer, danger, the rest's end.
func _drive(p: Dictionary, dt: float) -> void:
	var people: Array = p.people
	var lead: VillagerScript = people[0]
	var lp := lead.global_position
	var foe := _nearest_foe(people)
	var fd := lp.distance_to(foe) if foe != Vector3.INF else INF
	var player := _player()
	p.greet_t = maxf(0.0, float(p.greet_t) - dt)
	match int(p.state):
		WALK, FLEE:
			p.s = _project(p, Vector2(lp.x, lp.z), float(p.s))
			if fd < SEE_R:
				_frighten(p, foe)
				if int(p.state) == HALT:
					return
			elif int(p.state) == FLEE:
				p.calm_t = float(p.calm_t) + dt
				if fd > CALM_R and float(p.calm_t) > CALM_T:
					p.state = WALK                   # (turned back, they still go back the way they came)
					_walkers(p)
			if (float(p.dir) > 0.0 and float(p.s) >= _len(p) - 1.2) or (float(p.dir) < 0.0 and float(p.s) <= 1.2):
				_arrive(p)
				return
			# the wanderer close and in front: the leader stops, turns to her and says a few words
			if int(p.state) == WALK and player != Vector3.INF and float(p.greet_t) <= 0.0 and lp.distance_to(player) < GREET_R:
				p.greet_t = 40.0
				greets += 1
				lead.hold("watch" if String(p.kind) == "patrol" else "idle", player)
				_say(lead, 3, false)
				p.state = HALT
				p.t = 8.0 if String(p.kind) == "peddler" else 2.4      # a peddler waits a while: he has a pack to open
				return
			_lead_on(p)
		REST:
			if fd < SEE_R:
				_frighten(p, foe)
				return
			_settle(p)
			p.t = float(p.t) - dt
			if float(p.t) <= 0.0:
				_leave(p)
			elif String(p.act) in ["warm", "chat"] and _rng.randf() < dt / 9.0:
				_say(people[_rng.randi_range(0, people.size() - 1)] as VillagerScript, _rng.randi_range(2, 4), _rng.randf() < 0.3)
		HALT:
			p.t = float(p.t) - dt
			if fd < SEE_R and not bool(p.spec.stand):
				_frighten(p, foe)
			elif float(p.t) <= 0.0 and fd > SEE_R:
				for v: VillagerScript in people:
					v.release()
				p.state = WALK
				_walkers(p)


## Something hollowed is near: a patrol halts and faces it, swords out, and stands while it is there (30 Nov, B4: inside 9 m
## it ran, the Watch's own armed patrols, while the Kindled Watch with the same rig and swords stands at its posts); the
## others turn back to where they came from if it is ahead of them, or hurry on if it is behind.
func _frighten(p: Dictionary, foe: Vector3) -> void:
	var lead: VillagerScript = p.people[0]
	p.calm_t = 0.0
	if bool(p.spec.stand):
		if int(p.state) != HALT:
			for v: VillagerScript in p.people:
				v.hold("watch", foe)
			_say(lead, 2, false, 3.0)
		p.state = HALT
		p.t = 3.0
		return
	if int(p.state) == FLEE:
		return
	flights += 1
	var ahead := _pos(p, float(p.s) + float(p.dir) * 6.0)
	var lp := lead.global_position
	var to_foe := Vector2(foe.x - lp.x, foe.z - lp.z)
	var fwd := ahead - Vector2(lp.x, lp.z)
	if int(p.state) == REST:
		# resting: up and off by a way that leads from it
		if not _depart(p, Vector2(lp.x, lp.z), Vector2(foe.x, foe.z)):
			return
	elif to_foe.dot(fwd) > 0.0:
		p.dir = -float(p.dir)
	p.state = FLEE
	for v: VillagerScript in p.people:
		v.release()
	_walkers(p)
	_say(lead, 2, true, 4.0)


func _nearest_foe(people: Array) -> Vector3:
	if director == null:
		return Vector3.INF
	var foes: Array[Vector3] = director.near_enemies()
	var best := Vector3.INF
	var bd := INF
	for f in foes:
		for v: Node3D in people:
			var d := f.distance_squared_to(v.global_position)
			if d < bd:
				bd = d
				best = f
	return best


## Rain enough to hurry the road (settle_clock.gd's one rule; the registry's rain: fronts, sleet, the wetting weathers).
var _wet := false


func _raining() -> bool:
	_wet = Clock.wet(Reg.rain, _wet)
	return _wet


func _player() -> Vector3:
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	return pl.global_position if pl != null else Vector3.INF


## The wanderer spoke to one of them (villager.gd interact; the prompt was there and nothing answered it): on the road the
## party stops and turns to her as it does to greet her, and the one spoken to says the kind's line (wayfarer_db.gd KINDS
## `say`) as a subtitle under the babble.
func answer(v: VillagerScript) -> void:
	for p: Dictionary in parties:
		if not (p.people as Array).has(v):
			continue
		if int(p.state) == WALK:
			for w: VillagerScript in p.people:
				w.hold("watch" if String(p.kind) == "patrol" else "idle", _player())
			p.state = HALT
			p.t = 4.0
			p.greet_t = 40.0                         # (spoken to: the leader does not stop again to greet her as they walk on)
		_say(v, 4, false)
		var st := get_tree().get_first_node_in_group(Groups.STORY)
		var box: Variant = st.get("ui") if st != null else null
		var line := String(p.spec.get("say", ""))
		if line != "" and is_instance_valid(box) and not box.narrating():
			box.narrate(["%s: \"%s\"" % [v.display_name, line]])
		return


func _say(v: VillagerScript, n: int, question: bool, vol := 0.0) -> void:
	if v.global_position.distance_to(_cam) > 22.0:
		return
	var sp: Node = v.get_node_or_null("Voice")
	if sp == null:
		sp = Voice.speaker3d(v, 24.0)
	Voice.say(sp, v.voice, n, 0.6, question, vol - 6.0)


# --- lanterns ---------------------------------------------------------------------------------------

func _lamps() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = LifeKit.mesh("firefly")
	mm.instance_count = DB.PARTIES.size()
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -500, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	# the whole Realm's box (30 Nov, B4.1: it was the old Realm's, x -400..400, z -200..440, and the engine culls a MultiMesh by
	# its box: the Far Reaches' lanterns, Lastlight's and Reedholm's roads, went out with it out of view), from the ground's lowest
	# to the Crowns' heights
	var bb := RealmLayout.BOUNDS
	mm.custom_aabb = AABB(Vector3(bb.position.x, -80.0, bb.position.y), Vector3(bb.size.x, 320.0, bb.size.y))
	lamps = MultiMeshInstance3D.new()
	lamps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # a live pool rewritten each frame (interp_audit)
	lamps.name = "WayLamps"
	lamps.set_meta(&"live_pool", true)          # its slots are its own (rewritten by the wayfarers): the scatter cull leaves a live pool
	lamps.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = LAMP_SH
	mat.set_shader_parameter(&"near_start", minf(_drawn, NEAR_ON) - 20.0)      # (all there where the people end, or are not made yet)
	mat.set_shader_parameter(&"near_end", minf(_drawn, NEAR_ON))
	lamps.material_override = mat
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamps.add_to_group(Groups.CULL_SKIP)
	lamps.set_meta("chunked", true)
	add_child(lamps)


func _lamps_step() -> void:
	var mm := lamps.multimesh
	for i in parties.size():
		var p: Dictionary = parties[i]
		var li: int = p.lamp_i
		if li >= mm.instance_count:
			continue
		if int(p.state) == AWAY:
			mm.set_instance_custom_data(li, Color(0, 0, 0, 0))
			continue
		var q := _lead_xz(p)
		var y := RL.height_at(q.x, q.y)
		if bool(p.near):
			y = (p.people[0] as Node3D).global_position.y
		mm.set_instance_transform(li, Transform3D(Basis.IDENTITY, Vector3(q.x, y + 1.05, q.y)))
		mm.set_instance_custom_data(li, Color(1.0, float(p.phase), 1.0 if int(p.state) in [WALK, FLEE] else 0.0, 0.0))


# --- census -----------------------------------------------------------------------------------------

func census() -> Dictionary:
	var out := {}
	for p: Dictionary in parties:
		var q := _lead_xz(p)
		var rid := String(RealmLayout.region_at(q.x, q.y).get("id", "?"))
		if not out.has(rid):
			out[rid] = {}
		var d: Dictionary = out[rid]
		var key := "away" if int(p.state) == AWAY else "wayfarers"
		d[key] = int(d.get(key, 0)) + (p.people as Array).size()
	return out
