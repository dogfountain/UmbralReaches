class_name CineTriggers
extends Node
## When the story's own scenes begin. A child of the story director (added in Story._ready); it only listens and owes:
##   a valley fire kindled        the first one kindled with the keep met (the scene unseen)          -> "first_fire"
##   in the summit / the Rift     each entry until it has played (not only the first discovery)      -> "aurel_summit", "rift_first"
##   a great one falls            Events.boss_slain (the Warden's fall is the ending's own)           -> "fall_<boss>"
##   the first bell answered      QuestBook.bells() becomes 1                                         -> "bell_first"
##   the summit ward answers      Events.seal_broken("summit")                                        -> "summit_ward"
##   the latch chosen             quest the_latch picked                                               -> "latch"
##   Maud's door                  quest three_knocks picked                                            -> "maud_door"
##   Iorweth goes home            quest last_ringer done                                               -> "iorweth_home"
##   the first hollowing          Events.hollowed (played after the respawn)                           -> "first_hollowed"
##   a Reach town reached         within its ground (reach_towns_plan.gd TOWNS)                       -> "town_<id>"
##   a wonder first seen          within 60 m of its site (WorldLanes)                                 -> "wonder_<id>"
## (The boss intros are asked by BossArena as the boss rises, the endings by the story's own beats, Brannoc's bell by the story
## as his conversation opens, and a conversation's framing by Story.talk / VillageTalk: those moments are theirs.)
## OWED, NOT FORFEITED (30 Nov: audits CAM-4, CAM-19 and the story audit's ST-22). A moment that cannot play now (a fight within
## 18 m, a pack on his trail, a coal burning down in his hand, a parcel against the clock, a conversation, a horse, a menu) is owed: it is tried four times a second while the wanderer is still where it
## happened, for as long as the moment lasts (a fire 25 s, a fall 10 s; the summit and the Rift until he leaves the region, and
## again on every later entry). Aurel's line for it is claimed at once (so the quiet-moment queue does not say it first) and
## given back to the queue if the scene is given up. A line the queue already said leaves the scene wordless. Each scene is
## once per save (its `cine_<id>` flag). Cinematics off (Cine.enabled): nothing is owed, the lines stay the queue's.

const StoryDirector := preload("res://core/story/story.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const AurelVoice := preload("res://core/story/aurel_voice.gd")
const QuestBook := preload("res://core/story/quest_book.gd")
const QuestDB := preload("res://core/story/quest_db.gd")
const TownPlan := preload("res://core/world/realm/reach_towns_plan.gd")
const StoryScenes := preload("res://core/cine/cine_lib_story.gd")
const DeepenA := preload("res://core/story/quest_chains_deepen_a.gd")
const Courier := preload("res://core/world/mount/courier.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const TICK := 0.25                     ## seconds between tries
const PLACES := 1.0                    ## seconds between the place checks (summit, Rift, towns, wonders)
const FOE_R := 18.0                    ## a live foe this near and no scene plays ...
const HUNT_R := 45.0                   ## ... nor with one that has seen him this near: it would be on him as the scene hands back
const WONDER_R := 60.0

var _story: StoryDirector
var _owed: Array[Dictionary] = []      ## {id, ctx, aurel, claimed, left, wait, at, r, region}
var _t := 0.0
var _places_t := 0.0
var _slain: Array[String] = []         ## great ones fallen since the last tick (their scene is built once enemy_killed has run)
var _boss: Node3D                      ## the last great one to fall, where and how tall (read as it fell: the node may go)
var _boss_at := Vector3.ZERO
var _boss_h := 3.0
var _disc: Node
var _sites := {}                       ## wonder id -> its middle (Vector3), once its site is registered
var _failed := {}                      ## scene ids that could not begin in this world (an anchor missing): not owed again tonight
var _misses := {}                      ## scene id -> refusals by Cine.play while the night was quiet


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_story = get_parent() as StoryDirector
	_t = TickPhase.first(self, TICK)
	_places_t = TickPhase.first(self, PLACES)
	Events.brazier_kindled.connect(_on_fire)
	Events.enemy_killed.connect(_on_killed)
	Events.boss_slain.connect(_on_slain)
	Events.quest_changed.connect(_on_quest)
	Events.seal_broken.connect(_on_seal)
	Events.hollowed.connect(_on_hollowed)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


# --- the moments ---------------------------------------------------------------------------------------------------------

## A valley fire: the first one kindled with the keep met plays the scene (CAM-4: the old test, `kindled() > 0`, counted this very
## fire, which is lit before the signal, so the scene never played; ST-22: a fire lit before the keep was met no longer forfeits it).
func _on_fire(b: Node3D) -> void:
	if b == null or not (String(b.name) in QuestDB.BRAZIERS):
		return
	_owe("first_fire", {"fire": b}, "fire_1", 25.0, b.global_position, 16.0, "", 0.7)


func _on_killed(e: Node) -> void:
	var en := e as Enemy
	if en == null or not en.boss:
		return
	_boss = en
	_boss_at = en.global_position
	_boss_h = clampf(BossFrame._measure(en), 1.6, 9.0)


func _on_slain(id: String) -> void:
	if id == "ascended_warden" or not StoryScenes.has("fall_" + id) or not _may_owe("fall_" + id):
		return
	_claim("boss_" + id)                  # now, before Aurel's own poll (deferred) can queue it
	_slain.append(id)


func _on_quest(id: String, _step: int, done: bool) -> void:
	var p := _player()
	if p == null:
		return
	if id in QuestBook.Chains.BELLS:
		if QuestBook.bells() == 1:
			_owe("bell_first", {}, "bell", 40.0, p.global_position, 30.0, "", 1.0)
	elif id == "the_latch":
		if QuestBook.pick(id) != "":
			_owe("latch", {}, "", 40.0, p.global_position, 30.0, "", 0.6)
	elif id == "three_knocks":
		if QuestBook.pick(id) != "":
			var near: Vector2 = (DeepenA.PICKUPS.get("maud_door", {}) as Dictionary).get("near", Vector2(p.global_position.x, p.global_position.z))
			var door := Vector3(near.x, p.global_position.y, near.y)
			_owe("maud_door", {"at": door}, "", 40.0, door, 14.0, "", 0.6)
	elif id == "last_ringer" and done:
		var who := _villager("iorweth", p.global_position, 30.0)
		if who != null:
			_owe("iorweth_home", {"npc": who}, "", 30.0, who.global_position, 30.0, "", 0.8)


func _on_seal(id: String) -> void:
	if id != "summit":
		return
	for w: Node in get_tree().get_nodes_in_group(&"ward_seal"):
		if String(w.get("seal_id")) == "summit" and w is Node3D:
			_owe("summit_ward", {"ward": w}, "", 20.0, (w as Node3D).global_position, 40.0, "", 0.9)
			return


## The first hollowing: the line is claimed now (Aurel hears the same signal), the scene waits out the respawn and its fade.
func _on_hollowed() -> void:
	_owe("first_hollowed", {}, "hollowed", 20.0, Vector3.INF, INF, "", 2.6)


## The places: the summit and the Rift on every entry until their scene has played (CAM-19: a refused first entry used to lose
## it for good), the Reach towns within their ground, the wonders within 60 m.
func _places() -> void:
	var p := _player()
	if p == null or _story == null or not _story.flag("met_keep"):
		return
	var here := _region()
	if here == "summit" and not Travel.bosses_slain.has("ascended_warden"):
		_owe("aurel_summit", {}, "summit", INF, Vector3.INF, INF, "summit", 2.5)
	elif here == "rift":
		_owe("rift_first", {}, "rift", INF, Vector3.INF, INF, "rift", 1.5)
	var q := Vector2(p.global_position.x, p.global_position.z)
	for t: String in TownPlan.TOWNS:
		var d: Dictionary = TownPlan.TOWNS[t]
		var c: Vector2 = d.c
		if q.distance_to(c) < float(d.r) + 12.0:
			var at := Vector3(c.x, p.global_position.y, c.y)
			_owe("town_" + t, {"at": at}, "", 20.0, at, float(d.r) + 40.0, "", 0.4)
	for w: String in StoryScenes.WONDERS:
		var at2: Variant = _wonder_at(w)
		if at2 is Vector3 and q.distance_to(Vector2((at2 as Vector3).x, (at2 as Vector3).z)) < WONDER_R:
			_owe("wonder_" + w, {"at": at2}, "", 20.0, at2, WONDER_R + 40.0, "", 0.4)


func _region() -> String:
	if _disc == null or not is_instance_valid(_disc):
		_disc = get_tree().get_first_node_in_group(&"realm_discovery")
	return String(_disc.get("region")) if _disc != null else ""


## A wonder's middle from its WorldLanes site (registered as the wonder builds); null until then.
func _wonder_at(w: String) -> Variant:
	if _sites.has(w):
		return _sites[w]
	var site := String((StoryScenes.WONDERS[w] as Dictionary).site)
	for s: Dictionary in WorldLanes.sites:
		if String(s.get("name", "")) == site:
			var r: Rect2 = s.rect
			var at := Vector3(r.get_center().x, float(s.get("floor_y", 0.0)), r.get_center().y)
			_sites[w] = at
			return at
	return null


func _villager(prefix: String, near: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for v: Node in get_tree().get_nodes_in_group(&"villager"):
		var v3 := v as Node3D
		if v3 == null or not String(v3.get("id")).begins_with(prefix):
			continue
		var d := v3.global_position.distance_to(near)
		if d < bd:
			bd = d
			best = v3
	return best


# --- owing ---------------------------------------------------------------------------------------------------------------

func _may_owe(id: String) -> bool:
	if _story == null or not Cine.enabled() or not _story.flag("met_keep") or _story.flag("cine_" + id) or _failed.has(id):
		return false
	for e: Dictionary in _owed:
		if String(e.id) == id:
			return false
	return true


## Owe scene `id`: tried from `wait` seconds on, for `secs` (INF: no end), while the wanderer is within `r` of `at` (and in
## `region`, when one is named). `aurel`: the line the scene speaks, claimed now; if it was already said the scene is wordless.
func _owe(id: String, ctx: Dictionary, aurel: String, secs: float, at: Vector3, r: float, region: String, wait: float) -> void:
	if not _may_owe(id):
		return
	var c := ctx.duplicate()
	var claimed := false
	if aurel != "":
		if _story.flag("aurel_" + aurel) and not _claimed_now(aurel):
			c["lines"] = false
		else:
			_claim(aurel)
			claimed = true
	_owed.append({"id": id, "ctx": c, "aurel": aurel, "claimed": claimed, "left": secs, "wait": wait, "at": at, "r": r, "region": region})


var _claims: Array[String] = []        ## lines claimed by this node and not yet played or given back


func _claim(aurel: String) -> void:
	_story.set_flag("aurel_" + aurel)
	if not _claims.has(aurel):
		_claims.append(aurel)


func _claimed_now(aurel: String) -> bool:
	return _claims.has(aurel)


## The scene could not be played in its time: its line goes back to the quiet-moment queue.
func _give_up(e: Dictionary) -> void:
	var aurel := String(e.aurel)
	if not bool(e.claimed) or not _claims.has(aurel):
		return
	_claims.erase(aurel)
	_story.set_flag("aurel_" + aurel, false)
	var av := get_tree().get_first_node_in_group(&"aurel_voice") as AurelVoice
	if av != null:
		av.say_once(aurel)


func _process(delta: float) -> void:
	_places_t -= delta
	if _places_t <= 0.0:
		_places_t = TickPhase.next(_places_t, PLACES)
		if Cine.enabled() and not get_tree().paused:
			_places()
	_t -= delta
	if _t > 0.0:
		return
	_t = TickPhase.next(_t, TICK)
	for id: String in _slain:
		var arena: Node3D = null
		for a: Node in get_tree().get_nodes_in_group(&"boss_arena"):
			if (a as BossArena).boss_id == id:
				arena = a as Node3D
		var at := _boss_at if _boss_at != Vector3.ZERO else (arena.global_position if arena != null else Vector3.ZERO)
		if at == Vector3.ZERO:
			continue
		var ctx := {"boss_at": at, "boss_h": _boss_h}
		if is_instance_valid(_boss):
			ctx["boss"] = _boss
		_owe("fall_" + id, ctx, "boss_" + id, 10.0, at, 45.0, "", 1.2)
	_slain.clear()
	_boss = null
	_boss_at = Vector3.ZERO
	if _owed.is_empty():
		return
	if not Cine.enabled():                # switched off with scenes owed: their lines go back to the queue
		for e: Dictionary in _owed:
			_give_up(e)
		_owed.clear()
		return
	var p := _player()
	var here := _region()
	var errand := _errand()
	var paused := get_tree().paused or errand     # (a moment's time does not run out while a box or a menu holds the night, nor behind an errand)
	var quiet := not errand and _quiet()
	var played := false
	var i := _owed.size() - 1
	while i >= 0:
		var e: Dictionary = _owed[i]
		if not paused:
			e.left = float(e.left) - TICK
			e.wait = float(e.wait) - TICK
		var away: bool = p == null or (String(e.region) != "" and here != String(e.region)) \
			or (e.at != Vector3.INF and p.global_position.distance_to(e.at as Vector3) > float(e.r))
		var id := String(e.id)
		if float(e.left) <= 0.0 or away:
			_give_up(e)
			_owed.remove_at(i)
		elif quiet and not played and float(e.wait) <= 0.0 and _fresh(id):
			if Cine.play(self, id, e.ctx as Dictionary) != null:
				played = true
				_claims.erase(String(e.aurel))     # the scene speaks it now (its aurel cue marks it said)
				_owed.remove_at(i)
			else:
				# refused on a quiet night: an anchor this world lacks. Twice, and it is not tried again tonight (no scene
				# built and thrown away four times a second)
				_misses[id] = int(_misses.get(id, 0)) + 1
				if int(_misses[id]) >= 2:
					_failed[id] = true
					_give_up(e)
					_owed.remove_at(i)
		i -= 1


## True when the scene has not been seen (the keep met, its flag unset).
func _fresh(id: String) -> bool:
	return _story != null and _story.flag("met_keep") and not _story.flag("cine_" + id)


## True while he carries something that burns down (a coal, a lamp's flame) or rides a parcel against the clock: a scene would spend
## ten seconds of it that he could not walk.
func _errand() -> bool:
	if Courier.active():
		return true
	for id: String in QuestBook.Chains.ORDER:
		if QuestBook.active(id) and String(QuestBook.Chains.step(id, QuestBook.step(id)).get("kind", "")) in ["carry", "lantern_walk"]:
			return true
	return false


## True when the night is quiet: on foot, alive, no scene, no fight, no box, no name card (asked once a tick).
func _quiet() -> bool:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER)
	if p == null or p.get("riding") != null or Cine.playing():
		return false
	if p is Player and (p as Player).is_hollowing():
		return false
	if get_tree().paused or get_tree().get_first_node_in_group(&"boss_title") != null or get_tree().get_first_node_in_group(&"dialogue_open") != null \
			or get_tree().get_first_node_in_group(&"opening_shot") != null:
		return false
	for e in FoeIndex.around(get_tree(), (p as Node3D).global_position, HUNT_R):
		var foe := e as Enemy
		if foe != null and foe.is_alive() and foe.global_position.distance_to((p as Node3D).global_position) < (HUNT_R if foe.is_alert() else FOE_R):
			return false
	return true
