extends Node
## Runtime side of the secrets (no class_name; built by secrets.gd under the Secrets host):
## - discovery: the first time the wanderer comes within a secret's radius it is "found" (banner,
##   a low hum, counted n / total);
## - elite guardians: each spec (State.elites) rises when its condition holds and the wanderer is
##   near, and stays down once killed (persisted);
## - live reactions: a boss falling plays its world change (Reactivity) and wakes sites that wait on
##   it; a seal breaking leaves its mark.

const TickPhase := preload("res://core/util/tick_phase.gd")
const SiteWest := preload("res://core/life/secrets/site_west_marches.gd")      # --- west marches ---
const State := preload("res://core/life/secrets/state.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const Pages := preload("res://core/life/secrets/pages.gd")
const Reactivity := preload("res://core/life/secrets/reactivity.gd")
const SpawnRules := preload("res://core/life/encounters/spawn_rules.gd")
const ELITE_WAKE := 26.0

var _t := 0.0
var _seal_t := 0.0
var _live := {}            ## elite id -> enemy node
var _heard := {}           ## secret id -> true: its far-off hum already sounded this session
const HEAR := 13.0         ## a low hum the first time you come within this of a secret's edge


## Leaving the tree (a new night, quitting): let go of everything the secrets keep in static
## script vars, so nothing that holds a server RID is freed after the servers shut down.
func _exit_tree() -> void:
	Kit.release()
	(load("res://core/life/secrets/beam.gd") as GDScript).call("release")
	(load("res://core/life/secrets/site_glade.gd") as GDScript).call("release")
	(load("res://core/life/secrets/site_doubled_realm.gd") as GDScript).call("release")     # r34 places
	SiteWest.release()     # --- west marches ---
	# --- the east marches ---
	var east_site: Variant = load("res://core/life/secrets/site_east_marches.gd")    # no preload: it reads this file
	east_site.release()
	Reactivity.release()
	State.release()


func _ready() -> void:
	_t = TickPhase.first(self, 0.25)
	Events.boss_slain.connect(_on_boss)
	Events.enemy_killed.connect(_on_kill)
	Events.seal_broken.connect(func(_id: String) -> void: _seal_t = 1.0)


## A secret is found when the wanderer is within its radius, and level with it: 8 m for the rest, but a site that is
## reached only by climbing (`climb_only`: the Cutters' Nook, 6.6 m up a sheer stack, with a 1.6 m radius) only when he
## stands up there; the foot of the stack was enough, and the quest step that asks for the climb completed without it.
static func reaches(s: Dictionary, at: Vector3) -> bool:
	var c: Vector3 = s.at
	var dy := absf(at.y - c.y)
	return Vector2(at.x - c.x, at.z - c.z).length() < float(s.get("r", 6.0)) and dy < (3.5 if bool(s.get("climb_only", false)) else 8.0)


func _physics_process(delta: float) -> void:          # (the physics window: an elite looks for its floor)
	_t -= delta
	_seal_t -= delta
	if _seal_t <= 0.0:
		_seal_t = TickPhase.next(_seal_t, 2.5)
		Reactivity.seal_marks(get_parent().get_parent(), get_parent(), true)
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, 0.25)
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return
	var at := p.global_position
	for s in State.sites:
		if State.has("found", s.id):
			continue
		var c: Vector3 = s.at
		var dxz := Vector2(at.x - c.x, at.z - c.z).length()
		if not _heard.has(s.id) and dxz < float(s.get("r", 6.0)) + HEAR and absf(at.y - c.y) < 12.0:
			_heard[s.id] = true          # guidance without a marker: something hums nearby, once
			Kit.play("hum", c + Vector3.UP, -13.0, 0.62)
		if reaches(s, at):
			State.mark("found", s.id)
			Kit.play("hum", c, -6.0)
			State.banner("secret found  ·  %d of %d" % [State.found_count(), Pages.SECRETS.size()], String(s.name))
	for e in State.elites:
		var id: String = e.id
		if State.has("elites", id) or _live.has(id):
			continue
		var w: Callable = e.when
		if w.is_valid() and not bool(w.call()):
			continue
		var ea: Vector3 = e.at
		if at.distance_to(ea) > ELITE_WAKE:
			continue
		var host := get_parent().get_parent()
		ea = _stand(ea)
		var en := Kit.spawn_elite(host, String(e.kind), ea, String(e.title))
		en.set_meta("secret_elite", id)
		_live[id] = en
		Kit.fx_dust(ea, Color(0.3, 0.3, 0.32, 0.8), 40)
		State.toast("%s rises." % e.title)
	for id: String in _live.keys():
		if not is_instance_valid(_live[id]):
			_live.erase(id)          # despawned (left behind): it rises again next time


## Where an elite rises: open floor by its spec's point (which takes its height from the building it guards), else that point's own
## ground (the Weighted stands in the crypt's black water, no floor to the spawn rules).
func _stand(at: Vector3) -> Vector3:
	var space := Phys.space(self)
	if space == null:
		return at
	var xz := Vector2(at.x, at.z)
	var g := SpawnRules.find(space, xz, 3.0, at.y + 6.0, {"ways": false})
	if g == Vector3.INF:
		g = SpawnRules.floor_at(space, xz, at.y + 6.0, 20.0)
	return at if g == Vector3.INF else g + Vector3.UP * 0.05


func _on_kill(enemy: Node) -> void:
	if enemy == null or not enemy.has_meta("secret_elite"):
		return
	var id := String(enemy.get_meta("secret_elite"))
	if State.mark("elites", id):
		var at := (enemy as Node3D).global_position
		var rw: Dictionary = Pages.REWARDS.elite
		for item: String in rw:
			Travel.give(item, int(rw[item]), true)
		State.toast("%s is put down. It leaves a fistful of grave ash." % String(enemy.get_meta("elite", "The guardian")))
		Kit.play("chime", at, -3.0)
	_live.erase(id)


func _on_boss(id: String) -> void:
	var root := get_parent().get_parent()
	# the boss arena's own beat first; the world answers a moment later
	await get_tree().create_timer(3.0, false, true).timeout
	if not is_inside_tree():
		return
	Reactivity.apply(root, get_parent(), id, true)
	State.mark("react", id)
	State.refresh(true)
