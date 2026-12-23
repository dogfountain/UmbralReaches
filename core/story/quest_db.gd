extends RefCounted
## The story's objectives and the condition language the dialogue shares (docs/STORY.md).
## Pure data + static functions over a world-state snapshot `ws` so the tests can drive them:
##   ws = {"flags": {id: true}, "kindled": int (of the four), "seals": {id: true},
##         "bosses": {id: true}, "items": {id: count}}
## Objectives are not "accepted": each shows while its `when` holds and is done while its `done`
## holds, so the line always follows the real world (a seal broken before the keep sent you there
## simply counts). Load by path: const QuestDB := preload("res://core/story/quest_db.gd")

## The four braziers of the valley (RealmBosses.BRAZIERS; the spawn brazier is Hearthward's own). Their display names
## (Brazier.FIRE_NAMES): StairFoot "the meadow fire", Shrine "the henge-stair fire", Landing "the Barrow Field fire", Threshold "the fen fire".
const BRAZIERS := ["StairFoot", "Shrine", "Landing", "Threshold"]
## Tasks, attitudes and remembered choices: their condition terms live in quest_book.gd.
const QuestBook := preload("res://core/story/quest_book.gd")
const Acts := preload("res://core/story/acts.gd")

## In display order. main = the story's spine (shown first); side = the kindling.
## r34 merge: "who" (an NPC id) + "mark" ("available" | "turnin") put the quest mark over that NPC's
## head while the objective is open (quest_giver.gd states(); the keep at the start and the end).
const OBJECTIVES := [
	{"id": "arrive", "main": true, "when": "", "done": "flag:met_keep", "who": "keep", "mark": "available",
		"text": "Find the keep in the Kindled Keg"},
	# the first step out (core/story/guide.gd teaches it on a guided save): one fire before the doors, so the first walk out of
	# Hearthward is short and teaches the kindling. Gone once a fire or a door is taken.
	{"id": "first_fire", "main": true, "when": "flag:met_keep,!kindled:1,!seal:henge,!seal:oss_gallery,!boss:thornwarden,!boss:bone_abbot", "done": "kindled:1",
		"text": "Kindle the brazier in the meadow north of Hearthward"},
	# Act I, the Thorn Door (core/story/acts.gd; Luke, 22 Nov: "how after talking to the keg for the first time do you get to fight
	# a boss"): the doors wait until Hearthward trusts the wanderer (acts.gd stage 2: three of its people's tasks and a fire, or the
	# fourth level). Then the thorn door. The checks each great one makes (a level, an item level) are on the map's boss note and
	# in the arena's refusal, not in these lines.
	{"id": "errands", "main": true, "when": "flag:met_keep,!stage:2", "done": "stage:2",
		"text": "Earn Hearthward's trust before the doors: do its people's work, and keep a valley fire lit"},
	{"id": "thorn_seal", "main": true, "when": "stage:2", "done": "seal:henge|boss:thornwarden",
		"text": "Break the thorn seal on the Thornwood edge, below the western hill"},
	{"id": "thornwarden", "main": true, "when": "seal:henge", "done": "boss:thornwarden",
		"text": "Cut the Thorn Heart from the Thornwarden in the Ring"},
	# Act II, the Crypt's Crown
	{"id": "oss_seal", "main": true, "when": "boss:thornwarden", "done": "seal:oss_gallery|boss:bone_abbot",
		"text": "Break the gallery seal in the Ossuary, south under the Waiting Field"},
	{"id": "bone_abbot", "main": true, "when": "seal:oss_gallery,boss:thornwarden", "done": "boss:bone_abbot",
		"text": "Take the Abbot's crown from the Bone Abbot on his charnel mound"},
	# Act III, the Vow: the peal until one of the Founder's bells is answered; then the prayer that answered it
	{"id": "peal", "main": true, "when": "boss:thornwarden,boss:bone_abbot", "done": "peal:1|boss:ascended_warden",
		"text": "The door is hung to a bell, not a crown: hear Brannoc out, then answer one of the Founder's bells (Gammer Ruan's, at the Rooted Holds, asks nothing first)", "count": "bells", "of": 1},
	{"id": "anchoress", "main": true, "when": "boss:thornwarden,boss:bone_abbot,peal:1", "done": "boss:r37_anchoress",
		"text": "Something on the Crowns' face answered the bell with a prayer: climb to the Anchoress's cell in the Anchorholds, and end it"},
	# Act IV, the Voice
	{"id": "crown", "main": true, "when": "boss:thornwarden,boss:bone_abbot,boss:r37_anchoress", "done": "boss:r37_hierarch",
		"text": "The Hierarch's voice still reads his edicts across the Marches: silence the Speaking Crown in the Siege Lines"},
	# Act V, the Door: the road east past Lastlight, the Rift and the summit
	{"id": "summit_seal", "main": true, "when": "boss:thornwarden,boss:bone_abbot,boss:r37_anchoress,boss:r37_hierarch,peal:1", "done": "seal:summit|boss:ascended_warden",
		"text": "Take the road east past Lastlight to the Rift, and cross the Cinder Way to the summit ward"},
	{"id": "warden", "main": true, "when": "boss:thornwarden,boss:bone_abbot,boss:r37_anchoress,boss:r37_hierarch,peal:1,seal:summit", "done": "boss:ascended_warden",
		"text": "Shut the door: face the one who holds it, on the dais under the sky"},
	{"id": "return", "main": true, "when": "boss:ascended_warden", "done": "flag:ending_told", "who": "keep", "mark": "turnin",
		"text": "Return to the Kindled Keg"},
	# the finale: the keep's one favour, then the verdict and the credits (quest_chains_ending.gd)
	{"id": "walk", "main": true, "when": "flag:ending_told", "done": "qd:long_walk|flag:credits_told",
		"text": "Walk the valley once more for the keep, and tell him what it looks like"},
	{"id": "kindle", "main": false, "when": "flag:met_keep,!boss:ascended_warden", "done": "kindled:4",
		"text": "Kindle the valley's four braziers", "count": "kindled", "of": 4},
]


## The objectives to show now: [{id, text, main}], main ones first, at most `limit`.
static func active(ws: Dictionary, limit := 3) -> Array:
	var out: Array = []
	for pass_main: bool in [true, false]:
		for o: Dictionary in OBJECTIVES:
			if bool(o.main) != pass_main:
				continue
			if not test(String(o.when), ws) or test(String(o.done), ws):
				continue
			var text := String(o.text)
			if o.has("count"):
				text += "  (%d/%d)" % [mini(int(ws.get(String(o.count), 0)), int(o.of)), int(o.of)]
			out.append({"id": o.id, "text": text, "main": o.main})
	return out.slice(0, limit)


static func objective(id: String) -> Dictionary:
	for o: Dictionary in OBJECTIVES:
		if o.id == id:
			return o
	return {}


## Condition language: terms joined by "," (AND) or "|" (OR, binds looser than ","); "!" negates
## a term. Terms: flag:x, seal:x, boss:x, item:x, kindled:n (at least n), bosses:n (at least n
## slain), stage:n (the night's act at least n: core/story/acts.gd), level:n (the wanderer's level), "" = always; and the task terms of quest_book.gd (q:, qat:, qd:, qp:, att:, ash:, secret:,
## secrets:), read from Travel.story.
static func test(cond: String, ws: Dictionary) -> bool:
	cond = cond.strip_edges()
	if cond == "":
		return true
	for alt in cond.split("|"):
		var ok := true
		for term in alt.split(","):
			if not _term(term.strip_edges(), ws):
				ok = false
				break
		if ok:
			return true
	return false


static func _term(t: String, ws: Dictionary) -> bool:
	if t == "":
		return true
	if t.begins_with("!"):
		return not _term(t.substr(1), ws)
	var kv := t.split(":", true, 1)
	var key := kv[0]
	var val := kv[1] if kv.size() > 1 else ""
	match key:
		"flag":
			return bool((ws.get("flags", {}) as Dictionary).get(val, false))
		"seal":
			return (ws.get("seals", {}) as Dictionary).has(val)
		"boss":
			return (ws.get("bosses", {}) as Dictionary).has(val)
		"item":
			return int((ws.get("items", {}) as Dictionary).get(val, 0)) > 0
		"kindled":
			return int(ws.get("kindled", 0)) >= int(val)
		"stage":
			return Acts.stage(ws) >= int(val)                # the night's act (core/story/acts.gd)
		"level":
			return Acts.level() >= int(val)
		"bosses":
			return (ws.get("bosses", {}) as Dictionary).size() >= int(val)
	var qt: Variant = QuestBook.term(key, val)
	if qt != null:
		return bool(qt)
	push_warning("QuestDB: unknown condition term '%s'" % t)
	return false


## Every term the data uses parses (the tests call this).
static func audit_cond(cond: String) -> String:
	for alt in cond.split("|"):
		for term in alt.split(","):
			var t := term.strip_edges().trim_prefix("!")
			if t == "":
				continue
			var key := t.split(":")[0]
			if not key in ["flag", "seal", "boss", "item", "kindled", "bosses", "stage", "level"] and not key in QuestBook.TERMS:
				return "bad term '%s' in '%s'" % [term, cond]
	return ""
