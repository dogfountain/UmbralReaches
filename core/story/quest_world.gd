extends Node3D
## The tasks' world side (story; no class_name). Added by the village director (village.gd) once
## its people stand; "Quests" in group "quests". From quest_book.gd's state it keeps the world true:
##   - pickups (quest_pickup.gd) for the step that wants them: Edda's tongs, the name-slates, the
##     Keg's mugs, Father Harrow's lantern; taking one reads it out (subtitles) and moves the task on
##   - Joram's walk to the forty-first waystone (head of the north lane): he follows the wanderer (villager.gd `follow`) off
##     the walking network, waits when left behind, kneels at the stone; after the choice he keeps a
##     vigil there for good, or turns for home as far as the road's rest
##   - Father Harrow: a hollowed man who wakes over his lantern in the fen and falls on step 1
##   - outcomes left standing in the village: the tongs at the forge or back on Edda's stone, three
##     carved names in the Kindlers' Yard, a mug of ale by the green's fire, the lantern on the
##     Keg's bar (lit if Ostrin was told the truth), Joram's staff on the west road
## Spots are floor points found near the data's xz at load (prepare(), clear and dry), so nothing
## floats or sinks. Ticks at 4 Hz (one distance check per live piece).
## Load by path: const QuestWorld := preload("res://core/story/quest_world.gd")

const TickPhase := preload("res://core/util/tick_phase.gd")
const Book := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const QProps := preload("res://core/story/quest_props.gd")
const Pickup := preload("res://core/story/quest_pickup.gd")
const RealmLayout := preload("res://core/world/realm/realm_layout.gd")
const Hier := preload("res://core/world/realm/realm_pois_hierarch.gd")
const VerbWorld := preload("res://core/story/verb_world.gd")      ## the clues, trails, orders and left props of the task verbs (docs/QUEST_VERBS.md)
const Kit := preload("res://core/story/encounter_kit.gd")         ## the floor under a place (floor_y)
const Places := preload("res://core/story/quest_places.gd")
const Acts := preload("res://core/story/acts.gd")
const VState := preload("res://core/life/village/village_state.gd")
const VillageNav := preload("res://core/life/village/village_nav.gd")

## Found floor points: pickup key / "stair" / "names" / "staff" -> Vector3 (tests read them).
static var spots := {}
static var report: Array[String] = []

var village: Node3D
var pickups := {}                 ## key -> pickup node
var props := {}                   ## outcome id -> holder
var hollow: Node3D                ## Father Harrow while he stands
var _tick := 0.0


# --- before the people spawn ------------------------------------------------------------------------

## Find the floor spots and add the forty-first stone (north_lane's head) to the walking network (as a lone node: Joram is
## placed there, never routed).
static func prepare(v: Node3D) -> void:
	spots.clear()
	report.clear()
	var nav: RefCounted = v.get("nav")
	Places.settle(v)                             # the places the tasks name, where they were built
	var at_camp := {}                            ## a giver's fire -> the things already set round it
	for k: String in Chains.PICKUPS:
		var near: Vector2 = Chains.PICKUPS[k].near
		# r34: a coal or lamp taken from a giver's outpost fire is found beside that fire
		var camp := String(Chains.PICKUPS[k].get("camp", ""))
		if camp != "" and v.has_method("anchor"):
			var f: Vector3 = v.call("anchor", "@fire_" + camp)
			if f != Vector3.INF:
				# a fire's first thing at its north-east, the others on round its north and west (the seat, the feet and the walks
				# are on the other side). By the fire, not the giver: Saltmarket's two share theirs
				var fire := Vector2i(roundi(f.x), roundi(f.z))
				var n := int(at_camp.get(fire, 0))
				at_camp[fire] = n + 1
				near = Vector2(f.x, f.z) + Vector2(0.9, -0.9).rotated(deg_to_rad(-40.0 * float(n)))
		spots[k] = _spot(nav, near)
		if bool(Chains.PICKUPS[k].get("palm", false)):
			spots[k] = Hier.palm_pos(0)           # set down IN the Hierarch's palm, not at the foot of the blocks that climb to it
	# a task found in the world starts at its body / grave (a floor under the prop), and some leave a lit thing standing
	for qid: String in Chains.ORDER:
		var qd: Dictionary = Chains.QUESTS[qid]
		if qd.has("found_at"):
			spots["found_" + qid] = _spot(nav, qd.found_at)
		if qd.has("stands"):
			spots["stand_" + qid] = Hier.palm_pos(1) if bool(qd.stands.get("palm", false)) else _spot(nav, qd.stands.at)
	spots["stair"] = _spot(nav, Chains.ESCORT.to)
	spots["hollow"] = spots.get("lantern", Vector3.INF)
	spots["names"] = _spot(nav, Vector2(-118.3, 54.1), 0.5)
	spots["waystone"] = _spot(nav, Chains.ESCORT.stone)
	spots["staff"] = _spot(nav, Vector2(-22.4, 52.0))
	for k2: String in spots:
		if spots[k2] == Vector3.INF:
			report.append("no floor for %s" % k2)
	if spots.stair != Vector3.INF:
		(nav.get("nodes") as Dictionary)["q_stair"] = spots.stair
	VerbWorld.prepare(func(near: Vector2, r: float) -> Vector3: return _spot(nav, near, r))


const WADE := 1.0                 ## the deepest a thing may lie under water (m)


static func _spot(nav: VillageNav, near: Vector2, r := 0.3) -> Vector3:
	var dry := _spot_on(nav, near, r, false)
	return dry if dry != Vector3.INF else _spot_on(nav, near, r, true)


## The nearest clear floor to `near` (6 m at most); `wade`: the bed of the shallows counts.
static func _spot_on(nav: VillageNav, near: Vector2, r: float, wade: bool) -> Vector3:
	var sp: PhysicsDirectSpaceState3D = nav._space
	for ring: float in [0.0, 0.5, 1.0, 1.6, 2.4, 3.4, 4.6, 6.0]:
		var n := 1 if ring == 0.0 else 12
		for i in n:
			var a := TAU * float(i) / float(n)
			var x := near.x + cos(a) * ring
			var z := near.y + sin(a) * ring
			if Kit.over_chasm(x, z):
				# the nav looks for its floor from the land up, and here the land is under the lava
				var y := Kit.floor_y(sp, x, z)
				var on := Vector3(x, y, z)
				if y > Kit.LAVA and bool(nav.clear(on, true)) and range(4).all(func(j: int) -> bool:
						return absf(Kit.floor_y(sp, x + cos(TAU * float(j) / 4.0) * 0.35, z + sin(TAU * float(j) / 4.0) * 0.35) - y) < 0.4):
					return on
				continue
			var p: Vector3 = nav.ok_at(x, z)
			if p == Vector3.INF:
				# a thing that lies in the shallows (the oar at the heron stones, 0.6 m down): the walkers' floor is never wet, his may be
				var bed: float = nav.floor_at(x, z)
				var level := RealmLayout.water_level_at(x, z)
				var deep := (level if not is_nan(level) else VillageNav._water_y()) - bed      # (a fen's pool has no level of its own there)
				if not wade or not (deep > 0.0 and deep < WADE) or not bool(nav.clear(Vector3(x, bed, z), true)):
					continue
				p = Vector3(x, bed, z)
			# on the floor people walk on, not on top of a tomb or a wall
			var walk_y: float = RealmLayout.ground(sp, x, z)
			# (a plinth standing in the shallows is the floor there: the ground under it is the river bed)
			var wl := RealmLayout.water_level_at(x, z)
			if p.y - walk_y > 0.6 and (is_nan(wl) or walk_y >= wl):
				continue
			# nothing under it: the designed land lies below a raised floor here (the sky chain's mooring stone)
			if sp != null and sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.4, p + Vector3.DOWN * 0.6, Layers.WORLD)).is_empty():
				var top := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 120.0, z), Vector3(x, -60.0, z), Layers.WORLD))
				if top.is_empty() or (top.normal as Vector3).y < 0.7:
					continue
				p = top.position
			if r > 0.35:
				var ok := true
				for j in 4:
					var q: Vector3 = nav.ok_at(x + cos(TAU * float(j) / 4.0) * r, z + sin(TAU * float(j) / 4.0) * r)
					if q == Vector3.INF or absf(q.y - p.y) > 0.25:
						ok = false
						break
				if not ok:
					continue
			return p
	return Vector3.INF


## The villager data to spawn with after the tasks' outcomes.
static func override(id: String, d: Dictionary) -> Dictionary:
	if id == "oswin" and Book.done("forty_first"):
		if Book.pick("forty_first") == "truth":
			return at_rest(d)
		return vigil(d)
	return d


## Joram keeping his vigil at the forty-first stone (he chose to go on believing).
static func vigil(d: Dictionary) -> Dictionary:
	var o := d.duplicate(true)
	var stone: Vector2 = Chains.ESCORT.stone
	o["home"] = "q_stair"
	o["fearless"] = true
	o["schedule"] = {"dusk": "vigil", "work": "vigil", "midnight": "vigil", "late": "vigil"}
	o["routines"] = {"vigil": [
		{"act": "kneel", "at": "q_stair", "face": stone, "t": [40.0, 60.0]},
		{"act": "look_up", "at": "q_stair", "face": Vector2(0.0, -95.0) + Endgame.O2, "t": [8.0, 12.0]},
		{"act": "sit", "at": "q_stair", "face": stone, "t": [30.0, 50.0], "seat": 0.0},
	]}
	return o


## Joram turned for home (told the truth): he got as far as the road's rest, his staff against its wall, and sits facing west.
static func at_rest(d: Dictionary) -> Dictionary:
	var o := d.duplicate(true)
	(o.rig as Dictionary)["r"] = ""                  # (the staff is the prop on the west road)
	o["schedule"] = {"dusk": "west", "work": "west", "midnight": "west", "late": "west"}
	var r := {"west": [
		{"act": "sit", "at": "pilgrim_rest", "face": Vector2(-60.0, 52.4), "t": [40.0, 60.0], "seat": 0.0},
		{"act": "watch", "at": "road_w2", "face": Vector2(-60.0, 55.2), "t": [8.0, 12.0]},
		{"act": "warm", "at": "brazier_w", "face": Vector2(0.0, 33.0), "t": [14.0, 20.0]}]}
	if (d.get("routines", {}) as Dictionary).has("flee"):
		r["flee"] = d.routines.flee
	o["routines"] = r
	return o


# --- runtime -----------------------------------------------------------------------------------------

func _ready() -> void:
	_tick = TickPhase.first(self, 0.25)
	add_to_group("quests")
	# the forty-first waystone stands whether or not anybody walks Joram to it
	var ws: Vector3 = spots.get("waystone", Vector3.INF)
	if ws != Vector3.INF:
		var st: Vector3 = spots.get("stair", ws)
		var yaw := atan2(-(st.x - ws.x), -(st.z - ws.z))
		QProps.make(self, "Waystone41", "waystone", Transform3D(Basis(Vector3.UP, yaw), ws))
	Events.quest_changed.connect(func(_id: String, _s: int, _d: bool) -> void: sync.call_deferred())
	Events.enemy_killed.connect(_on_killed)
	var verbs := VerbWorld.new()
	verbs.name = "Verbs"
	add_child(verbs)
	sync()


func _exit_tree() -> void:
	if is_instance_valid(hollow):
		hollow.queue_free()


func _villager(id: String) -> Node3D:
	return (village.get("villagers") as Dictionary).get(id) if village else null


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


## Bring the world in line with the tasks' state (pickups, Joram, outcome props).
func sync() -> void:
	if not is_inside_tree():
		return
	# pickups wanted now
	var want := {}
	for k: String in Chains.PICKUPS:
		var p: Dictionary = Chains.PICKUPS[k]
		var qid := String(p.quest)
		if not Book.active(qid):
			continue
		var s := Book.step(qid)
		if s == int(p.step) and not Book.found(qid).has(k):
			want[k] = true
		elif k == "lantern" and s < int(p.step):
			want[k] = false          # shown, not yet takeable: he stands over it
	for k2: String in pickups.keys():
		if not want.has(k2):
			if String(Chains.PICKUPS[k2].kind) == "bell" and Book.pick(String(Chains.PICKUPS[k2].quest)) == "rung":
				QProps.ring_bell(props.get("bell:" + k2), 1.0)      # rung on the choice, once, where you are looking
			(pickups[k2] as Node).queue_free()
			pickups.erase(k2)
	for k3: String in want:
		if not pickups.has(k3):
			_add_pickup(k3)
		(pickups[k3] as Node).set("live", bool(want[k3]))
	_sync_oswin()
	_sync_props()


func _add_pickup(k: String) -> void:
	var d: Dictionary = Chains.PICKUPS[k]
	var p: Node3D = Pickup.new()
	p.name = "Pickup_" + k
	p.set("key", k)
	p.set("world", self)
	p.set("label", String(d.name))
	p.set("verb", String(d.verb))
	add_child(p)
	var at: Vector3 = spots.get(k, Vector3.INF)
	if at == Vector3.INF:
		# nav never found a floor: still stand the thing on the designed land, not at y=0 in the void
		var near: Vector2 = d.near
		at = Vector3(near.x, Kit.ground_y(self, near.x, near.y), near.y)
		spots[k] = at
	p.global_position = at
	var yaw := float(hash(k) % 628) * 0.01
	QProps.make(p, "Look", "place" if String(d.kind) == "bell" else String(d.kind), Transform3D(Basis(Vector3.UP, yaw), at))      # (a bell hangs there already: _sync_props)
	QProps.glint(p, String(d.kind) != "slate")
	# r33: the minimap's quest pin (ui/minimap.gd draws group "map_marker")
	p.add_to_group("map_marker")
	p.set_meta("map_kind", "quest_target")
	p.set_meta("map_label", "%s: %s" % [String(Chains.QUESTS[d.quest].name), String(d.name)])
	pickups[k] = p


## The wanderer used a pickup: read it out, move the task on.
func take(k: String) -> void:
	var d: Dictionary = Chains.PICKUPS.get(k, {})
	if d.is_empty():
		return
	var qid := String(d.quest)
	if not Book.active(qid) or Book.step(qid) != int(d.step):
		return
	# r36: a pickup with a conversation (the Founder's bells) asks what to do; the conversation's
	# choice records it and moves the task on (qp: / qa:), so nothing advances here
	if d.has("conv"):
		var story := get_tree().get_first_node_in_group(Groups.STORY)
		if story and story.has_method("talk"):
			story.call("talk", String(d.conv), null, _player())
		return
	_narrate(String(d.say))
	var st: Dictionary = (Chains.QUESTS[qid].steps as Array)[int(d.step)]
	match String(st.kind):
		"gather":
			var n := Book.find(qid, k)
			if n >= int(st.get("of", 1)):
				Book.advance(qid)
			else:
				Book._toast("%d of %d found." % [n, int(st.get("of", 1))])
		"place":
			if qid == "edda_tongs":
				Book.add_att("abel", 2)
				Book.add_att("hild", 1)
				Book.grant({"items": {"relic_fragment": 1}})
			Book.advance(qid)
		_:
			Book.advance(qid)
	sync()


func _narrate(s: String) -> void:
	var story := get_tree().get_first_node_in_group(Groups.STORY)
	var ui: Variant = story.get("ui") if story else null
	if ui and is_instance_valid(ui):
		(ui as Object).call("narrate", [s])


# --- Joram's walk -------------------------------------------------------------------------------------

func _sync_oswin() -> void:
	var o := _villager("oswin")
	if o == null:
		return
	var s := Book.step("forty_first")
	if Book.active("forty_first") and s == 0:
		if o.get("follow") == null:
			o.call("release")
			o.set("follow", _player())
			o.set("pinned", true)
	elif Book.active("forty_first") and s == 1:
		# one point, the stone: he walks to it, and kneels with his hands on it (process() decides when)
		if not (bool(o.get("pinned")) and String(o.get("act")) == "kneel") and not (o.get("follow") is Vector3):
			o.call("release")
			o.set("pinned", true)
			o.set("follow", _stone3())
	elif not Book.started("forty_first") and (o.get("follow") != null or bool(o.get("pinned"))):
		# the walk was set aside (or a reload lost it): back to his own night from wherever he stands
		o.call("release")
		if village and village.has_method("routine_for"):
			o.call("begin", String(village.call("routine_for", "oswin")))
	elif Book.done("forty_first"):
		var vig := Book.pick("forty_first") != "truth"
		if vig and String(o.get("routine")) != "vigil":
			o.call("release")
			o.set("data", vigil(o.get("data")))
			o.set("at_node", "q_stair")
			o.call("begin", "vigil", true)          # place at the stone: he was already kneeling there
		elif not vig and not ((o.get("data") as Dictionary).get("routines", {}) as Dictionary).has("west"):
			o.call("release")
			o.set("data", at_rest(o.get("data")))
			o.call("begin", "west")


const KNEEL_R := 0.8          ## m from the stone (xz) at which Joram kneels
const KNEEL_STUCK_S := 3.0    ## or after this long without closing on it
var _esc_best := INF
var _esc_stuck := 0.0
var _esc_waited := false


## One line, his, when he has stopped because you ran ahead; he walks on when you are back inside the wait radius.
func _oswin_waits(o: Node3D) -> void:
	var w := bool(o.get("waiting"))
	if w and not _esc_waited:
		_esc_waited = true
		_narrate("Joram stops on the road. \"I will wait here. Go on, I will keep.\"")
	elif not w:
		_esc_waited = false


func _stone3() -> Vector3:
	var w: Vector3 = spots.get("waystone", Vector3.INF)
	if w != Vector3.INF:
		return w + Vector3.UP * 0.5
	var s: Vector2 = Chains.ESCORT.stone
	return Vector3(s.x, spots.get("stair", Vector3.ZERO).y, s.y)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.25)
	var pl := _player()
	if pl == null:
		return
	_found(pl)
	# the escort arrives
	var stone := _stone3()
	if Book.active("forty_first") and Book.step("forty_first") == 0:
		var o := _villager("oswin")
		if o and spots.get("stair", Vector3.INF) != Vector3.INF and Vector2(o.global_position.x - stone.x, o.global_position.z - stone.z).length() < float(Chains.ESCORT.reach):
			Book.advance("forty_first")
			_narrate("Joram stops at the stone. He touches it with both hands. \"Forty-one.\"")
		elif o:
			_oswin_waits(o)
	elif Book.active("forty_first") and Book.step("forty_first") == 1:
		var o2 := _villager("oswin")
		if o2 and o2.get("follow") is Vector3:
			# he kneels once he has closed to the stone, or has been stuck against it (a wall in the last step)
			var d2 := Vector2(o2.global_position.x - stone.x, o2.global_position.z - stone.z).length()
			if d2 < KNEEL_R or _esc_stuck >= KNEEL_STUCK_S:
				o2.call("hold", "kneel", stone)
				_esc_stuck = 0.0
				_esc_best = INF
			else:
				if d2 < _esc_best - 0.15:
					_esc_best = d2
					_esc_stuck = 0.0
				else:
					_esc_stuck += 0.25
	# Father Harrow stands over his lantern where a gallop can see him; he wakes (the step, his name) at `wake`
	if Book.active("slow_way") and Book.step("slow_way") <= 1:
		var at: Vector3 = spots.get("hollow", Vector3.INF)
		if at != Vector3.INF:
			var d := pl.global_position.distance_to(at)
			var s := Book.step("slow_way")
			if d > HOLLOW_STAND_R + 20.0:
				_hollow_failed = false
			if not is_instance_valid(hollow) and d < HOLLOW_STAND_R and not _hollow_failed:
				if not _wake_hollow(at):
					# the step stays where it is: the objective is still the man, not the lantern
					_hollow_failed = true
					_narrate("The reeds would not give him up.")
			if d > HOLLOW_STAND_R + 20.0:
				_hollow_named = false
			# a `reach` first step ends when he wakes; a `tracks` one ends on its last mark, and he is named when you come close
			var named := (s == 0 and String(Chains.step("slow_way", 0).get("kind", "")) == "reach") or (s == 1 and not _hollow_named)
			if named and is_instance_valid(hollow) and d < float(Chains.HOLLOW.wake):
				_hollow_named = true
				if s == 0:
					Book.advance("slow_way")
				# one voice: his name is the banner; the narrator says it only when there is no banner to carry it
				var lg := get_tree().get_first_node_in_group("quest_log")
				if lg and lg.has_method("banner"):
					lg.call("banner", "IN THE REEDS", String(Chains.HOLLOW.title), "Ostrin's father. His face is a hole. Put him to rest.")
				else:
					_narrate("A man stands over a cold lantern in the reeds. He turns. His face is a hole.")


## May found task `id` be found now? (what lies there and the finding ask the same: a body answered nobody before its act)
func _findable(id: String) -> bool:
	if Book.started(id) or not Acts.quest_open(id):
		return false
	var cond := Chains.avail_cond(id)
	return cond == "" or VState.test(cond, VState.world(get_tree()), get_tree())


## a task found in the world (`found_at`, `found_r`: nobody offers it) starts when the wanderer comes close, once the keep has spoken,
## its country's act is open (core/story/acts.gd: a West Reach task is not found in the first act) and its own `avail` holds.
func _found(pl: Node3D) -> void:
	if not bool((Travel.story.get("flags", {}) as Dictionary).get("met_keep", false)):
		return
	for id: String in Chains.ORDER:
		var qd: Dictionary = Chains.QUESTS[id]
		if not qd.has("found_at") or not _findable(id):
			continue
		if qd.has("found_prop") and not props.has("found:" + id) and spots.get("found_" + id, Vector3.INF) != Vector3.INF:
			_sync_props()                              # its country has just opened: what it starts at lies there now
		var at: Vector2 = qd.found_at
		var d := Vector2(pl.global_position.x - at.x, pl.global_position.z - at.y).length()
		var r := float(qd.get("found_r", 7.0))
		if _found_here.has(id):                    # set aside where it was found: not found again before she has walked off from it
			if d > r + 10.0:
				_found_here.erase(id)
		elif d < r and Book.start(id):
			_found_here[id] = true
			_narrate(String(qd.get("found_say", "")))


var _found_here := {}              ## found task -> true: it was taken up and she has not left the place since


const HOLLOW_STAND_R := 70.0   ## the body stands this far out, in view on a gallop; it wakes at Chains.HOLLOW.wake
var _hollow_failed := false
var _hollow_named := false


func _wake_hollow(at: Vector3) -> bool:
	# by path, not by class name: the enemy scripts change under other hands; a broken one must not
	# take the village down with it
	var scr := load("res://core/enemy/husk.gd") as GDScript
	if scr == null or not scr.can_instantiate():
		push_warning("QuestWorld: husk.gd unavailable; Father Harrow cannot wake")
		return false
	var e: Node3D = scr.new()
	e.name = "FatherHarrow"
	e.set("max_hp", int(Chains.HOLLOW.hp))
	e.set_meta("quest", "slow_way")
	var host := village.get_parent() if village else get_parent()
	host.add_child(e)
	var off := Vector3(1.2, 0.0, 0.8)
	if e.has_method("station"):
		e.call("station", at + off)
	else:
		e.global_position = at + off + Vector3.UP * 0.05
	hollow = e
	return true


func _on_killed(e: Node) -> void:
	if e == hollow and e != null:
		hollow = null
		if Book.active("slow_way") and Book.step("slow_way") <= 1:       # (felled on the trail, before the last mark, too)
			Book.advance("slow_way", 2)
			_narrate("He lies down in the reeds as if he had only been waiting to be told.")


# --- outcomes -----------------------------------------------------------------------------------------

func _sync_props() -> void:
	var want := {}
	if Book.done("edda_tongs"):
		want["tongs"] = "stone" if Book.pick("edda_tongs") == "stone" else "forge"
	if Book.done("names_yard"):
		want["names"] = "names"
	if Book.done("keg_thief"):
		want["mug"] = "mug"
	if Book.done("slow_way"):
		want["lantern"] = "lit" if Book.pick("slow_way") == "truth" else "cold"
	if Book.done("forty_first") and Book.pick("forty_first") == "truth":
		want["staff"] = "staff"
	for pk: String in Chains.PICKUPS:
		var pd: Dictionary = Chains.PICKUPS[pk]
		var pq := String(pd.quest)
		if String(pd.kind) == "bell":
			# the Founder's bells hang where they always have, their keepers under them; one whose tongue was carried off hangs empty
			want["bell:" + pk] = "carried" if Book.pick(pq) == "carried" else "hung"
		elif String(pd.kind) in QProps.STAYS and not String(pd.verb) in ["Take", "Lift"] and not pickups.has(pk) and Book.started(pq) and (Book.found(pq).has(pk) or Book.done(pq) or Book.step(pq) > int(pd.step)):
			want["stays:" + pk] = String(QProps.DONE.get(String(pd.kind), pd.kind))      # raised, read, knelt at: it is still there
	for qid: String in Chains.ORDER:       # the body or grave a found task starts at; the light a finished one leaves
		var qd: Dictionary = Chains.QUESTS[qid]
		if qd.has("found_prop") and _findable(qid):
			want["found:" + qid] = String(qd.found_prop)
		elif qd.has("stands") and Book.done(qid):
			want["stand:" + qid] = String(qd.stands.kind)
	if Book.done("alms_loaf"):
		want["loaf"] = "loaf"
	if Book.done("ring_heart"):
		want["thorn"] = "thorn"
	for id: String in props.keys():
		if not want.has(id) or String((props[id] as Node).get_meta("v", "")) != String(want[id]):
			(props[id] as Node).queue_free()
			props.erase(id)
	for id2: String in want:
		if props.has(id2):
			continue
		if id2.begins_with("bell:"):
			var bkey := id2.trim_prefix("bell:")
			var bat: Vector3 = spots.get(bkey, Vector3.INF)
			if bat == Vector3.INF:
				continue
			var bh := QProps.make(self, "Outcome_" + bkey, "bell" if want[id2] == "hung" else "bell_bare", Transform3D(Basis(Vector3.UP, float(hash(bkey) % 628) * 0.01), bat))
			bh.set_meta("v", String(want[id2]))
			props[id2] = bh
			continue
		var xf: Variant = _prop_xf(id2, String(want[id2]))
		if xf == null:
			continue
		var kind: String = String(want[id2]) if id2.contains(":") else {"tongs": "tongs", "names": "slabs", "mug": "mug_full", "staff": "staff", "loaf": "loaf_circle", "thorn": "thorn"}.get(id2, "lantern_lit" if want[id2] == "lit" else "lantern")
		var h := QProps.make(self, "Outcome_" + id2, kind, xf as Transform3D)
		h.set_meta("v", String(want[id2]))
		props[id2] = h


func _prop_xf(id: String, v: String) -> Variant:
	if id.begins_with("stays:"):
		var k := id.trim_prefix("stays:")                # turned as it lay (_add_pickup)
		var on: Vector3 = spots.get(k, Vector3.INF)
		return null if on == Vector3.INF else Transform3D(Basis(Vector3.UP, float(hash(k) % 628) * 0.01), on)
	if id.begins_with("found:") or id.begins_with("stand:"):
		var sp: Vector3 = spots.get(("found_" if id.begins_with("found:") else "stand_") + id.substr(6), Vector3.INF)
		return null if sp == Vector3.INF else Transform3D(Basis(Vector3.UP, float(hash(id) % 628) * 0.01), sp)
	match id:
		"tongs":
			if v == "stone":
				var p: Vector3 = spots.get("tongs", Vector3.INF)
				return null if p == Vector3.INF else Transform3D(Basis(Vector3.UP, 0.7), p)
			var an: Vector3 = village.call("anchor", "@anvil") if village else Vector3.INF
			if an == Vector3.INF:
				return null
			# hung up by the anvil's foot, where Hild can reach them
			return Transform3D(Basis(Vector3.UP, 1.2), Vector3(an.x + 0.55, an.y - 0.86, an.z + 0.42))
		"names":
			var p2: Vector3 = spots.get("names", Vector3.INF)
			return null if p2 == Vector3.INF else Transform3D(Basis(Vector3.UP, -0.3), p2)
		"mug":
			var p3: Vector3 = spots.get("mug_fire", Vector3.INF)
			return null if p3 == Vector3.INF else Transform3D(Basis.IDENTITY, p3)
		"loaf":
			# beside the mug, inside its own chalk circle
			var pl2: Vector3 = spots.get("mug_fire", Vector3.INF)
			return null if pl2 == Vector3.INF else Transform3D(Basis(Vector3.UP, 0.2), pl2 + Vector3(0.9, 0.0, -0.3))
		"thorn":
			# by Wyck's fire: wherever he stands in the Thornwood, a pace to the side
			var wy := _villager("wyck")
			if wy == null:
				return null
			return Transform3D(Basis(Vector3.UP, 0.5), wy.global_position + Vector3(0.9, 0.0, 0.4))
		"staff":
			var p4: Vector3 = spots.get("staff", Vector3.INF)
			return null if p4 == Vector3.INF else Transform3D(Basis(Vector3.UP, 0.4), p4)
		"lantern":
			# on the Keg's counter beside Ostrin (Tavern: counter top 1.08 over the floor at -0.7)
			return Transform3D(Basis(Vector3.UP, 0.3), Vector3(16.95, 0.38, 32.98))
	return null


## For the tests and the studio: where everything is.
func info() -> Dictionary:
	return {"pickups": pickups.keys(), "props": props.keys(), "hollow": is_instance_valid(hollow), "spots": spots.duplicate()}
