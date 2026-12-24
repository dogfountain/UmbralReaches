extends Node3D
## r33 world: world events (WoW's public events / world quests, in our own night). Now and then the
## Gloom wells up at one of the valley's places: a violet shaft stands over it (seen from across the
## valley, drawn inside the far plane like the landmark beacons), the map marks it, the carved banner
## and a toast call it. Go there within CALL_FOR seconds and the surge breaks open: WAVES waves of
## tide-born hollowed climb out of the ground round it; kill them all and the surge is broken (the
## shaft collapses, ash and sometimes a relic fragment). Walk away (LEAVE_R) or be hollowed and it
## is lost; ignore it and it fades. Never during a boss fight or the Gloom tide, never in Hearthward.
##
## Sites: the r31 places (group "world_poi") plus the chapel and the barrows; chosen 30-150 m from the
## wanderer. Timing: the first one FIRST seconds into the night, then every EVERY.
## Hooks for other systems (connect, do not call in):
##   Events.world_event(id, phase, at)   phase "warn" (called), "start" (the wanderer came), "wave" (a
##                                        wave rose), "won" (reward hook: XP/loot agents give here),
##                                        "lost", "faded". id = "surge_<site>".
## State: Travel.system_state("world_events") = {won: int, sites: {site: wins}}.
## Tests/debug: start_event(site_id), arrive(), win_now(). Load by path (no class_name).

const TickPhase := preload("res://core/util/tick_phase.gd")
const Tiers := preload("res://core/life/encounters/tiers.gd")
const Variants := preload("res://core/life/encounters/variants.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")
const TextDirector := preload("res://ui/text_director.gd")

const FIRST := Vector2(200.0, 320.0)
const EVERY := Vector2(420.0, 660.0)
const CALL_FOR := 180.0
const ARRIVE_R := 15.0
const RING := 9.0                       ## m from a site's middle where a wave starts looking for ground (a place's own "surge_r" meta moves it out)
const LEAVE_R := 46.0
const AWAY_GRACE := 8.0                 ## seconds past LEAVE_R before a surge is lost
var _away := 0.0
const WAVES := 3
const WAVE_GAP := 32.0                  ## a wave comes anyway after this long
const EncDirector := preload("res://core/life/encounters/director.gd")
const Acts := preload("res://core/story/acts.gd")
const SURGE := Color(0.62, 0.42, 1.0)
const SID := "world_events"
const REWARD_ASH := 24
## Extra sites (the POIs join from their group): id -> [xz, name]
const EXTRA_SITES := {"chapel": [Vector2(-108.0, 61.5), "the Chapel of the First Kindling"], "barrows": [Vector2(117.0, -79.5), "the Barrow Field"]}

var phase := "idle"                     ## idle, warn, active
var site := ""
var site_name := ""
var at := Vector3.ZERO
var ring := RING                        ## this surge's RING (its site's "r")
var wave := 0
var _fought := false                   ## a wave of this surge put a foe on the ground
var foes: Array = []                    ## Enemy (may hold freed ones until pruned)
var _queue: Array[Array] = []           ## the rest of a wave: [kind, spot, tier], raised one a tick (five in one was a hitch)
var _left: Array = []                   ## a lost surge's foes, unmade once the wanderer is far from them
const LEFT_MAX := 5
const SHED_R := 90.0
var clock := 0.0                        ## seconds until the next event (idle) / left to answer (warn)
var events_run := 0                     ## tests
var auto := true                        ## tests switch the timer off
var _t := 0.0
var _wave_t := 0.0
var _pillar: Node3D
var _motes: GPUParticles3D
var _light: OmniLight3D
var _marker: Node3D
var _rng := RandomNumberGenerator.new()
var _held: Array[Array] = []            ## banners waiting for the text director: [title, line]


func _ready() -> void:
	_t = TickPhase.first(self, 0.5)
	name = "WorldEvents"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	clock = _rng.randf_range(FIRST.x, FIRST.y)
	Events.enemy_killed.connect(_on_killed)
	Events.hollowed.connect(func() -> void:
		if phase == "active":
			_end("lost"))


## Every place a surge can rise: [{id, name, at (Vector3 on the ground)}].
func sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var space := Phys.try_space(self)                  # null outside the physics window: the heights found in it are kept
	for n in get_tree().get_nodes_in_group("world_poi"):
		if n.has_meta("centre") and not n.has_meta("no_surge"):        # (a landmark of the world pass is a discovery, not a ground for the Gloom: its ring is stone)
			var c: Vector3 = n.get_meta("surge_at") if n.has_meta("surge_at") else n.get_meta("centre")       # (surge_at: a place whose middle is a pit, the surge rises on its rim)
			if SpawnRules.safe_at(Vector2(c.x, c.z)) in SpawnRules.TOWNS:
				continue                       # a town's own place (its bridge, its mill): the Gloom does not well up in a town
			var poi := String(n.get_meta("poi", ""))
			if poi.is_empty():
				push_warning("WorldEvents.sites: %s is in world_poi with no 'poi' meta, skipped" % n.name)
				continue
			out.append({"id": poi, "name": String(n.get_meta("title", poi)), "at": c, "r": float(n.get_meta("surge_r", RING))})      # (surge_r: a pit whose walls ring its middle: the waves rise on its apron)
	for id: String in EXTRA_SITES:
		var xz: Vector2 = EXTRA_SITES[id][0]
		out.append({"id": id, "name": String(EXTRA_SITES[id][1]), "at": Vector3(xz.x, _ground_y(space, id, xz), xz.y), "r": RING})
	# r34 places: open grounds in the new regions (realm_pois_doubled_realm.gd EXTRA), the black rows, the cairns...
	if get_parent() and get_parent().get_node_or_null("RealmPois") != null:
		var extra: Dictionary = (load("res://core/world/realm/realm_pois_doubled_realm.gd") as GDScript).get("EXTRA")
		for id: String in extra:
			var e: Array = extra[id]
			var q: Vector2 = e[0]
			out.append({"id": id, "name": ("the " + String(e[1]).substr(4)) if String(e[1]).begins_with("The ") else String(e[1]), "at": Vector3(q.x, _ground_y(space, id, q), q.y), "r": RING})
	return out


var _site_y := {}                        ## site id -> ground height found in the physics window (the ground is final once built)
var _sites_kept := false


func _ground_y(space: PhysicsDirectSpaceState3D, id: String, xz: Vector2) -> float:
	if space == null and _site_y.has(id):
		return float(_site_y[id])
	var y := RealmLayout.ground(space, xz.x, xz.y)
	if space != null and get_parent() != null and get_parent().has_meta("realm_done"):
		_site_y[id] = y
	return y


func _process(_delta: float) -> void:
	if not _held.is_empty():
		_pump_held()


## The surge's clock, in the physics window (physics runs on its own thread: its sites and waves ray the ground).
func _physics_process(delta: float) -> void:
	if not _queue.is_empty():
		var q: Array = _queue.pop_front()
		_raise(String(q[0]), q[1], int(q[2]))
	if not _sites_kept and get_parent() != null and get_parent().has_meta("realm_done"):
		_sites_kept = true
		sites()                              # keep the sites' ground for a call from outside the window (a test, the map)
	_t -= delta
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, 0.5)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return
	var pp := p.global_position
	_shed(pp)
	match phase:
		"idle":
			if not auto:
				return
			clock -= 0.5
			if clock <= 0.0:
				if _quiet_time():
					_pick_and_start(pp)
				else:
					clock = 30.0
		"warn":
			clock -= 0.5
			if _flat(pp, at) < ARRIVE_R:
				arrive()
			elif clock <= 0.0:
				_end("faded")
		"active":
			_prune()
			if _flat(pp, at) > LEAVE_R:
				_away += 0.5
				if _away >= AWAY_GRACE:          # a gallop across the edge and back is still your fight
					_end("lost")
					return
			else:
				_away = 0.0
			_wave_t -= 0.5
			if _queue.is_empty() and (foes.is_empty() or (_wave_t <= 0.0 and wave < WAVES)):
				if wave >= WAVES:
					_end("won" if _fought else "faded")      # (three waves that found no ground to stand on paid the ash with no fight)
				else:
					_spawn_wave()


func _quiet_time() -> bool:
	if not bool((Travel.story.get("flags", {}) as Dictionary).get("met_keep", false)):
		return false                       # not before a new player has met the keep
	if not Acts.valley_fire_lit():
		return false                       # nor before there is a valley fire to hold
	if Player.boss_fight_active(get_tree()):
		return false
	var enc := get_parent().get_node_or_null("Encounters") if get_parent() else null
	if enc and bool(enc.get("tide_on")):
		return false
	return get_tree().get_first_node_in_group("fire_flight") == null


## The one haven the director keeps (its circle, the Keg's grown rectangle, the holds): a surge is not
## planted on ground a tide may not arm on.
static func _in_haven(p: Vector2) -> bool:
	return p.distance_to(EncDirector.HAVEN_C) < EncDirector.HAVEN_R or Rect2(RealmLayout.TAVERN).grow(6.0).has_point(p) \
		or p.distance_to(EncDirector.HOLDS_C) < EncDirector.HOLDS_R


func _pick_and_start(pp: Vector3) -> void:
	var cands: Array[Dictionary] = []
	for s in sites():
		var d := _flat(pp, s.at)
		if d > 30.0 and d < 150.0 and not _in_haven(Vector2(s.at.x, s.at.z)):
			cands.append(s)
	if cands.is_empty():
		clock = 60.0
		return
	var s: Dictionary = cands[_rng.randi() % cands.size()]
	start_event(String(s.id))


## Call a surge at `site_id` now (any phase but active). Returns false if there is no such place.
func start_event(site_id: String) -> bool:
	if phase == "active":
		return false
	_clear_fx()
	for s in sites():
		if String(s.id) == site_id:
			site = site_id
			site_name = String(s.name)
			at = s.at
			ring = float(s.get("r", RING))
			phase = "warn"
			_held.clear()
			_queue.clear()
			clock = CALL_FOR
			wave = 0
			_fought = false
			_away = 0.0
			foes.clear()
			events_run += 1
			_make_fx()
			Events.world_event.emit(event_id(), "warn", at)
			_banner("Gloom Surge", "at %s: go, and break it before it spills" % _bare(site_name))      # one call: the plate
			return true
	return false


func event_id() -> String:
	return "surge_" + site


## The wanderer reached the surge: it breaks open (tests call it directly).
func arrive() -> void:
	if phase != "warn":
		return
	phase = "active"
	_held.clear()                          # the call is answered: a banner still waiting is stale
	Events.world_event.emit(event_id(), "start", at)
	Events.toast.emit("The surge breaks open. Hold the ground until it is spent.")
	_spawn_wave()


## Tests: end the surge as if every wave had fallen.
func win_now() -> void:
	if phase == "idle":
		return
	for e in foes:
		_unmake(e)
	foes.clear()
	wave = WAVES
	_end("won")


func _spawn_wave() -> void:
	if not Phys.open():
		Phys.at_tick(_spawn_wave)            # arrive() called from outside the physics window: the wave rises on the next tick
		return
	wave += 1
	_wave_t = WAVE_GAP
	var tier := clampi(Tiers.tier_at(at) + 1, 0, Tiers.top())          # night one stops at its own top, as the director does (fix_11_systems.md, EN-7)
	var want := 1 + wave + (1 if tier >= 3 else 0)
	var enc := get_parent().get_node_or_null("Encounters") if get_parent() else null
	if enc and enc.has_method("room"):
		want = mini(want, maxi(1, int(enc.call("room", at))))
	var pool: Array = Tiers.REGION_POOL.get(Tiers.region_id(at), ["wretch", "crawler"])
	var base := _rng.randf() * TAU
	var made := 0
	var space := get_world_3d().direct_space_state
	for i in want * 6:
		if made >= want:
			break
		var a := base + TAU * float(i) / float(maxi(want, 1)) + _rng.randf_range(-0.4, 0.4)
		var d := _rng.randf_range(ring, ring + 6.0) + float(i / (want * 2)) * 3.0
		var q := at + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 25.0, q + Vector3.DOWN * 25.0, Layers.WORLD))
		if hit.is_empty() or (hit.normal as Vector3).y < 0.75:
			continue
		var spot: Vector3 = hit.position
		# late in the search the light may be bent, never the ground rules (water, a lip, a rock, a town)
		if enc and enc.has_method("spot_ok") and not bool(enc.call("spot_ok", spot, true)) and (i < want * 4 or not SpawnRules.ok(space, spot, {"ways": false})):
			continue
		var kind := String(pool[(made + wave) % pool.size()])
		if made == 0:
			_raise(kind, spot, tier)
		else:
			_queue.append([kind, spot, tier])
		made += 1
	if _pillar:
		var k := 1.0 - 0.22 * float(wave)
		create_tween().tween_property(_pillar, "scale", Vector3(k, 1.0, k), 0.8)
	Events.world_event.emit(event_id(), "wave", at)


func _raise(kind: String, spot: Vector3, tier: int) -> void:
	var e := _make(kind, spot, tier)
	if e:
		foes.append(e)
		_fought = true


func _unmake(e: Variant) -> void:
	if is_instance_valid(e):
		(e as Node).remove_from_group(Groups.ENEMY)
		(e as Node).queue_free()


## A lost surge's foes: gone once far behind, and never more than LEFT_MAX of them for the night.
func _shed(pp: Vector3) -> void:
	for i in range(_left.size() - 1, -1, -1):
		var e: Variant = _left[i]
		if not is_instance_valid(e) or not (e as Enemy).is_alive():
			_left.remove_at(i)
		elif i < _left.size() - LEFT_MAX or _flat(pp, (e as Enemy).global_position) > SHED_R:
			_unmake(e)
			_left.remove_at(i)


func _make(kind: String, spot: Vector3, tier: int) -> Enemy:
	var scr := Tiers.script_for(kind)
	if scr == null:
		return null
	var e := scr.new() as Enemy
	if e == null:
		return null
	Tiers.scale_stats(e, tier)
	Variants.pre(e, "tideborn")
	get_parent().add_child(e)
	Variants.dress(e, "tideborn")
	e.global_position = spot + Vector3.UP * 0.05
	e.home = at
	e.set("chase_range", 40.0)
	e.set("hunt_leash", 60.0)
	e.set("sleep_range", 90.0)
	e.set_meta(&"world_event", event_id())
	SpellFx.rift_in(spot)
	return e


func _on_killed(e: Node) -> void:
	if phase == "active" and foes.has(e):
		foes.erase(e)


func _prune() -> void:
	var keep: Array = []
	for e in foes:
		if is_instance_valid(e) and not (e as Node).is_queued_for_deletion() and (e as Enemy).is_alive():
			keep.append(e)
	foes = keep


func _end(how: String) -> void:
	var was := site_name
	var id := event_id()
	phase = "idle"
	clock = _rng.randf_range(EVERY.x, EVERY.y)
	_held.clear()                          # no call outlives its surge
	_queue.clear()
	match how:
		"won":
			var st := Travel.system_state(SID)
			st["won"] = int(st.get("won", 0)) + 1
			if not (st.get("sites") is Dictionary):
				st["sites"] = {}
			(st.sites as Dictionary)[site] = int((st.sites as Dictionary).get(site, 0)) + 1
			Travel.give("grave_ash", REWARD_ASH, false)
			var extra := ""
			if _rng.randf() < 0.5:
				Travel.give("relic_fragment", 1, false)
				extra = " and a relic fragment"
			Travel.save_soon()
			Vfx.burst(at + Vector3.UP * 1.5, Color(2.4, 1.6, 3.2), {"count": 60, "life": 1.4, "speed": Vector2(1.0, 4.0), "size": 0.1, "gravity": -1.0, "spread": 180.0, "turbulence": true})
			Events.toast.emit("The surge is broken. You gather %d grave ash%s from where it rose." % [REWARD_ASH, extra])
			_banner("Surge Broken", "the ground at %s is quiet again" % _bare(was))
		"lost":
			for e in foes:
				if is_instance_valid(e):
					(e as Enemy).set("hunt_leash", 14.0)
					_left.append(e)
			Events.toast.emit("The surge at %s spills into the night." % _bare(was))
		"faded":
			Events.toast.emit("The Gloom at %s sinks back into the ground, unbroken." % _bare(was))
	Events.world_event.emit(id, how, at)
	foes.clear()
	_clear_fx()


## The carved banner goes through the text director's banner lane (a discovery-class line, priority 2):
## it waits for narration, a dialogue box or a lock-on fight, and for the banner on screen. The 90 s
## discovery limit does not apply (a surge call is a warning, not a place name). No director (a bare
## test scene): it draws at once.
func _banner(title: String, line: String) -> void:
	if TextDirector.of(self) == null:
		_draw_banner(title, line)
		return
	while _held.size() >= 3:
		_held.pop_front()
	_held.append([title, line])
	_pump_held()


func _pump_held() -> void:
	var td := TextDirector.of(self)
	if td == null:
		for h in _held:
			_draw_banner(String(h[0]), String(h[1]))
		_held.clear()
		return
	if td.can_begin(&"discovery"):
		var h: Array = _held.pop_front()
		td.begin(&"discovery", 7.4)
		_draw_banner(String(h[0]), String(h[1]))


func _draw_banner(title: String, line: String) -> void:
	var d := get_parent().get_node_or_null("Discovery") if get_parent() else null
	var b: Variant = d.get("banner") if d else null
	if b is Node:
		(b as Node).call("show_event", title, line)


## "The Drowned Belfry" -> "the Drowned Belfry" (inside a sentence).
static func _bare(n: String) -> String:
	return "the " + n.substr(4) if n.begins_with("The ") else n


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _make_fx() -> void:
	_pillar = Wayfinding.beacon(self, at, "", Color(1.6, 0.6, 2.3), 60.0, 1.3, 2.0)   # HDR: it blooms, read across the valley
	if _pillar:
		_pillar.name = "SurgePillar"
	_motes = Vfx.emitter(Color(1.4, 0.9, 2.6), {"count": 60, "life": 2.6, "speed": Vector2(0.5, 1.8), "size": 0.08, "gravity": 0.9,
		"spread": 30.0, "dir": Vector3.UP, "radius": 2.2, "turbulence": true})
	add_child(_motes)
	_motes.global_position = at + Vector3.UP * 0.3
	_motes.emitting = true
	_light = OmniLight3D.new()
	_light.light_color = SURGE
	_light.light_energy = 2.5
	_light.omni_range = 12.0
	_light.shadow_enabled = false
	add_child(_light)
	_light.global_position = at + Vector3.UP * 2.5
	# the map: a marker the minimap draws (r33 contract)
	_marker = Node3D.new()
	_marker.name = "SurgeMarker"
	_marker.add_to_group(&"map_marker")
	_marker.set_meta(&"map_kind", "quest_target")
	_marker.set_meta(&"map_label", "Gloom Surge")
	_marker.set_meta(&"map_color", SURGE)
	add_child(_marker)
	_marker.global_position = at


func _clear_fx() -> void:
	for n: Node in [_pillar, _motes, _light, _marker]:
		if n and is_instance_valid(n):
			n.queue_free()
	_pillar = null
	_motes = null
	_light = null
	_marker = null
