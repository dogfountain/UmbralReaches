extends Node
## The tasks' places and counts against the tables they come from, with no world built (core/story/quest_places.gd).
##   - every `by` names a known kind of place, and one whose place is a constant is typed where that constant puts it
##   - nothing is to be read, touched, kept or carried on a great one's floor before its fight: the gate shuts behind you
##   - a hunt asks for no more foes than the camps that stand hold for it (camp_thin.gd), and its typed pin is at one of them
##   godot --headless --path . res://zz/quest_places_test.tscn

const Chains := preload("res://core/story/quest_chains.gd")
const Places := preload("res://core/story/quest_places.gd")
const Runner := preload("res://core/story/quest_runner.gd")

const KINDS := ["lore", "node", "wonder", "haunt"]
const NEAR := 1.0                          ## m between a typed position and the constant it names
const SKIP_FLOOR := ["the_latch", "crossing_ward", "names_under"]     ## (the summit's own tasks, after its fight)

var _bad := 0


func _ready() -> void:
	ok(Chains.QUESTS.size() > 150 and Chains.PICKUPS.size() > 150, "the tasks' tables did not load")
	for table: Dictionary in [Chains.QUESTS, Chains.PICKUPS]:
		for id: String in table:
			_walk(id, table[id])
	_floors()
	_hunts()
	print("QUEST PLACES %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	get_tree().quit(0 if _bad == 0 else 1)


func ok(cond: bool, what: String) -> void:
	if not cond:
		_bad += 1
		print("FAIL ", what)


func _walk(id: String, v: Variant) -> void:
	if v is Array:
		for e: Variant in v:
			_walk(id, e)
	if not (v is Dictionary):
		return
	var d: Dictionary = v
	if d.has("by"):
		var n := String(d.by)
		var typed: Variant = null
		for k: String in Places.KEYS:
			if d.get(k) is Vector2:
				typed = d[k]
		ok(typed != null, "%s: 'by' %s stands beside no position" % [id, n])
		ok(not n.contains(":") or n.get_slice(":", 0) in KINDS, "%s: unknown kind of place in '%s'" % [id, n])
		if n.begins_with("wonder:") or n.begins_with("haunt:"):
			var at := Places.place(n)
			ok(at != Vector2.INF, "%s: no such place as %s" % [id, n])
			ok(typed != null and (typed as Vector2).distance_to(at + (d.get("off", Vector2.ZERO) as Vector2)) < NEAR, "%s: typed at %s, but %s is at %s" % [id, typed, n, at])
	for k2: Variant in d:
		_walk(id, d[k2])


## No step to be done on the ground stands on a raid floor whose great one still waits there.
func _floors() -> void:
	for id: String in Chains.QUESTS:
		if id in SKIP_FLOOR or String((Chains.QUESTS[id] as Dictionary).get("avail", "")).contains("boss:"):
			continue
		var steps: Array = Chains.QUESTS[id].steps
		for i in steps.size():
			var stp: Dictionary = steps[i]
			if String(stp.get("cond", "")).begins_with("boss:"):
				break                                   # the rest comes after the fight
			var pts: Array = []
			if String(stp.kind) in ["visit", "carry", "lantern_walk", "defend", "vigil", "order"]:
				pts.append(stp.get("to", stp.get("at")))
			for list: String in ["clues", "marks", "things"]:
				for e: Dictionary in stp.get(list, []):
					pts.append(e.at)
			for k: String in Chains.gather_keys(id, i):
				pts.append(Chains.PICKUPS[k].near)
			for p: Variant in pts:
				if not (p is Vector2):
					continue
				for r: Dictionary in RealmLayout.RAIDS:
					var wake := 20.0 if String(r.boss) == "r37_hierarch" else float(r.r) - 1.5       # (he wakes at the skull: BossArena.pull_radius)
					ok(RealmLayout.raid_d(r, p) > wake, "%s step %d: %s is on the %s's floor" % [id, i, p, r.boss])


func _hunts() -> void:
	var camps: Array = EnemySpawner.thinned(EnemySpawner.REALM_CAMPS.duplicate(true))
	for id: String in Chains.QUESTS:
		var steps: Array = Chains.QUESTS[id].steps
		for i in steps.size():
			var stp: Dictionary = steps[i]
			if not String(stp.kind) in ["slay", "collect"] or stp.has("rares") or stp.has("rare"):
				continue
			var stand := 0
			var near := INF
			for c: Dictionary in camps:
				if String(c.get("seal", "")) != "":
					continue                              # (a seal's guards never come back)
				var at := Vector2(c.at.x, c.at.z)
				var n := 0
				for k: String in c.kinds:
					n += 1 if Runner.counts(stp, k.get_slice("@", 0), at) else 0
				stand += n
				if n > 0:
					near = minf(near, at.distance_to(stp.at as Vector2))
			var want := float(stp.get("of", 1)) / float(stp.get("chance", 1.0))
			ok(want <= float(stand), "%s step %d wants %.1f foes and %d stand" % [id, i, want, stand])
			ok(near < 30.0, "%s step %d: its pin is %d m from the nearest camp that counts" % [id, i, roundi(near)])
