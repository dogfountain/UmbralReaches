extends Node
## Moves the r33 tasks on from what happens in the world (story; no class_name). One per night,
## added by the story director (story.gd) as "QuestRunner", group "quest_runner". Data:
## quest_chains.gd step kinds; state: quest_book.gd.
##   slay / collect   Events.enemy_killed: a foe of the step's `kinds`, in its `region`, counts
##                    (collect: with the step's `chance`); the count toast comes from QuestBook.bump
##   seal             Events.seal_progress counts the guards, Events.seal_broken (or a seal already
##                    broken) ends the step
##   cond / visit     checked at 4 Hz: a world condition (a boss down) / the wanderer within `r`
##   carry            a coal from the step before: `time` seconds to bring it within `r` of `to`;
##                    run out, or come back hollowed, and it goes out (the task falls back a step)
##   escort / defend  live steps (escort.gd, defend.gd): a walker led along `path` against foes that
##                    wound it, or a standing thing held for `time` against waves. Each is a child of
##                    this node while its step is current and is freed when the step moves on (or
##                    the night ends); a fall or a break resets inside the step, never the task
##   vigil            the same node as a defend (defend.gd) without a ward: stay within `r` of a place for `time`
##   lantern_walk     a lit lamp carried from the step before to `to` (verb_lantern.gd): sprinting, rolling, a
##                    blow, deep water put it out and the task falls back a step, as a coal does
##   clues / tracks / order   live in the world (verb_world.gd, a child of quest_world.gd), not here
## No per-frame scans: one pass over ORDER (119 tasks, r38) four times a second; only active ones do work.
## Load by path: const QuestRunner := preload("res://core/story/quest_runner.gd")

const TickPhase := preload("res://core/util/tick_phase.gd")
const Book := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const QuestDB := preload("res://core/story/quest_db.gd")
const Escort := preload("res://core/story/escort.gd")
const Defend := preload("res://core/story/defend.gd")
const Lantern := preload("res://core/story/verb_lantern.gd")
const Kit := preload("res://core/story/encounter_kit.gd")
const Days := preload("res://core/story/days.gd")

## Tests: every collect step drops (1.0), or the data's chance (-1).
static var chance_override := -1.0

var _tick := 0.0
var _carrying: Array[String] = [] ## the tasks whose coals are burning down (found by check(); it was one, and a second coal never burned)
var _rng := RandomNumberGenerator.new()
var _enc := {}                    ## task id -> its live escort / defend node


func _ready() -> void:
	# the story director above is PROCESS_MODE_ALWAYS (its portrait lives through the pause), and this inherited it: a coal
	# burned down under the map and a hold was won from the pause menu. The holds and escorts are children and pause with it.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_tick = TickPhase.first(self, 0.25)
	add_to_group("quest_runner")
	_rng.randomize()
	Events.enemy_killed.connect(_on_killed)
	Events.seal_progress.connect(_on_seal_progress)
	Events.seal_broken.connect(func(_id: String) -> void: check())
	Events.boss_slain.connect(func(_id: String) -> void: check())
	Events.hollowed.connect(_on_hollowed)
	Events.quest_changed.connect(func(_id: String, _s: int, _d: bool) -> void: _tick = minf(_tick, 0.05))


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


## The foe's kind: its script's file name ("wretch", "tollman", ...).
static func kind_of(e: Node) -> String:
	var s: Script = e.get_script() if e else null
	return s.resource_path.get_file().get_basename() if s else ""


## Is xz inside region `id` (RealmLayout.REGIONS: its own ground, not the blend's edge)?
static func in_region(id: String, x: float, z: float) -> bool:
	if id == "":
		return true
	for want in id.split(","):          # "fen,barrows": any of several grounds
		for r: Dictionary in RealmLayout.REGIONS:
			if String(r.id) == want.strip_edges() and RealmLayout.place_weight(r, x, z) > 0.5:
				return true
	return false


## Does a kill of `kind` at `xz` count for step `stp`? (r34: `rare` = the named rare's id, "" for a
## common foe; a step with `rare: true` only counts rares)
static func counts(stp: Dictionary, kind: String, xz: Vector2, rare := "") -> bool:
	if bool(stp.get("rare", false)) and rare == "":
		return false
	var rares: Array = stp.get("rares", [])
	if not rares.is_empty():
		return rare in rares               # a bounty on named rares: wherever it falls
	var kinds: Array = stp.get("kinds", [])
	if not kinds.is_empty() and not kind in kinds:
		return false
	return in_region(String(stp.get("region", "")), xz.x, xz.y)


func _on_killed(e: Node) -> void:
	if e == null or not (e is Node3D) or e.has_meta(&"boss_id") or e.has_meta("quest"):
		return
	var kind := kind_of(e)
	var p := (e as Node3D).global_position
	note_kill(kind, Vector2(p.x, p.z), String(e.get_meta(&"rare_id", "")))


## A foe of `kind` fell at `xz`: every slay / collect step that wants it counts (tests call this).
func note_kill(kind: String, xz: Vector2, rare := "") -> void:
	for id: String in Chains.ORDER:
		if not Book.active(id):
			continue
		var stp := Chains.step(id, Book.step(id))
		var k := String(stp.get("kind", ""))
		if not k in ["slay", "collect"] or not counts(stp, kind, xz, rare):
			continue
		if k == "collect":
			var ch := chance_override if chance_override >= 0.0 else float(stp.get("chance", 1.0))
			if _rng.randf() >= ch:
				continue
		Book.bump(id)


func _on_seal_progress(sid: String, cleared: int, total: int) -> void:
	for id: String in Chains.ORDER:
		if not Book.active(id):
			continue
		var stp := Chains.step(id, Book.step(id))
		if String(stp.get("kind", "")) == "seal" and String(stp.get("seal", "")) == sid:
			var have := int(Book.q(id).get("n", 0))
			if cleared > have:
				Book.bump(id, cleared - have, total)


func _on_hollowed() -> void:
	for id: String in Chains.ORDER:
		if Book.active(id) and String(Chains.step(id, Book.step(id)).get("kind", "")) == "carry":
			_gutter(id, "The %s went out with you." % String(Chains.step(id, Book.step(id)).get("label", "coal")).to_lower())


func _gutter(id: String, why: String) -> void:
	Book._toast(why)
	Book.advance(id, Book.step(id) - 1)


func _exit_tree() -> void:
	for n: Variant in _enc.values():
		if is_instance_valid(n):
			(n as Node).queue_free()
	_enc.clear()


func _process(delta: float) -> void:
	for id: String in _enc:                     # the hold's clock reads out in the task's line
		var n: Variant = _enc[id]
		if n is Defend and is_instance_valid(n) and Book.active(id):
			Book.q(id)["left"] = (n as Defend).time_left
	# each carried coal burns down in real seconds (the world pauses with menus, and so does this: _ready's process_mode)
	for cid: String in _carrying:
		var stp := Chains.step(cid, Book.step(cid))
		if not Book.active(cid) or String(stp.get("kind", "")) != "carry":
			continue                                # (delivered or gone out since the last check(), which rebuilds the list)
		var d := Book.q(cid)
		var left := float(d.get("left", float(stp.get("time", 60.0)))) - delta
		d["left"] = left
		if left <= 0.0:
			_gutter(cid, String(stp.get("lost", "The coal has gone out. Fetch another from the green's fire.")))
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.25)
	check()


## One pass: steps the world has already answered move on.
func check() -> void:
	var ws: Dictionary = {}
	var pl := _player()
	var live := {}
	_carrying.clear()
	for id: String in Chains.ORDER:
		if not Book.active(id):
			continue
		var stp := Chains.step(id, Book.step(id))
		match String(stp.get("kind", "")):
			"cond":
				if ws.is_empty():
					ws = _world()
				if QuestDB.test(String(stp.get("cond", "")), ws):
					Book.advance(id)
			"slay":
				# a named foe already lying dead when it is asked for (felled on the trail that led to it, or before the task was
				# taken up) is answered for: its haunt stands empty for eight minutes, and the pin stood on it
				var one: Array = stp.get("rares", [])
				if one.size() == 1 and Days.played() < float((Travel.system_state("rares").get("back", {}) as Dictionary).get(one[0], 0.0)):
					Book.bump(id)
			"seal":
				var sid := String(stp.get("seal", ""))
				var d := Book.q(id)
				var tot := EnemySpawner.seal_total(sid)
				if tot > 0:
					# the guards down now, whatever the save says: they count from before the task was taken, and a loaded night
					# plants every guard of an unbroken seal again
					d["of"] = tot
					d["n"] = (EnemySpawner._seal_kills.get(sid, {}) as Dictionary).size()
				if Travel.seals_broken.has(sid):
					d["n"] = maxi(int(d.get("of", 1)), 1)
					Book.advance(id)
			"visit":
				var hall := Kit.hall_at(get_tree(), stp.at as Vector2)       # (a room under a hill: reached on its own floor, not on the grass over it)
				if pl and _near(pl, stp.at as Vector2, float(stp.get("r", 8.0))) and (hall == null or absf(pl.global_position.y - (hall.get_meta(&"reward_at") as Vector3).y) < 4.0):
					Book.progress("%s: discovered" % String(stp.get("label", "")), true)
					Book.advance(id)
			"carry":
				_carrying.append(id)
				if pl and _near(pl, stp.to as Vector2, float(stp.get("r", 5.0))):
					Book.progress("%s: delivered" % String(stp.get("label", "")), true)
					Book.advance(id)
			"escort", "defend", "vigil", "lantern_walk":
				if stp.has("path") or stp.has("time") or String(stp.kind) == "lantern_walk":
					live[id] = true
					_encounter(id, stp)
	for id2: String in _enc.keys():
		if not live.has(id2):
			_let_go(_enc[id2])
			_enc.erase(id2)


## A live step is over: a hold or an escort sees its last foes off before it goes (leave), a lamp just goes.
static func _let_go(n: Variant) -> void:
	if not is_instance_valid(n):
		return
	if (n as Node).has_method("leave"):
		(n as Node).call("leave")
	else:
		(n as Node).queue_free()


## Stand up the live node for an escort / defend step if it is not there yet.
func _encounter(id: String, stp: Dictionary) -> void:
	var have: Variant = _enc.get(id)
	if is_instance_valid(have) and int((have as Node).get_meta(&"step", -1)) == Book.step(id):
		return
	_let_go(have)
	var s := Book.step(id)
	var key := "wp%d" % s
	if String(stp.kind) == "lantern_walk":
		var lw: Lantern = Lantern.new()
		lw.setup(id, stp)
		lw.set_meta(&"step", s)
		add_child(lw)
		_enc[id] = lw
	elif String(stp.kind) == "escort":
		var e: Escort = Escort.new()
		e.setup(id, stp, int(Book.q(id).get(key, 0)))
		e.reached.connect(func(i: int) -> void: Book.q(id)[key] = i)
		e.arrived.connect(func() -> void: Book.advance(id))
		e.set_meta(&"step", s)
		add_child(e)
		_enc[id] = e
	else:
		var d: Defend = Defend.new()
		d.setup(id, stp)
		d.resume(float(Book.q(id).get("left", d.time_left)))       # a hold loaded part-kept goes on from there (it began again)
		d.held.connect(func() -> void: Book.advance(id))
		d.set_meta(&"step", s)
		add_child(d)
		_enc[id] = d


func _near(pl: Node3D, at: Vector2, r: float) -> bool:
	return Vector2(pl.global_position.x - at.x, pl.global_position.z - at.y).length() < r


func _world() -> Dictionary:
	var story := get_tree().get_first_node_in_group(Groups.STORY)
	if story and story.has_method("world"):
		return story.call("world")
	return {"flags": Travel.story.get("flags", {}), "kindled": 0, "seals": Travel.seals_broken,
		"bosses": Travel.bosses_slain, "items": Travel.items}
