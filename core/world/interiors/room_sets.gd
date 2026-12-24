extends RefCounted
## The room archetypes and their dressing sets (no class_name: preload by path). docs/world_aaa/interiors.md is the design.
## A set is an ORDERED list: the focal piece first (the thing the room is about), then its company (what stands round it), then the
## walls, then the floor's small things, then the story and the light. The dresser (room_dresser.gd) lays them out by rule.
##
## An item: k (a logical prop, room_props.gd), rule, n (count or [min, max]), p (chance each), and the rule's own keys:
##   wall    against a wall: wall "back" | "left" | "right" | "front" | "any", at (0..1 along it, or a list tried in turn), x_hearth
##           (metres off the hearth's x, to either side), out (metres off the wall), apron (it may stand on the hearth's clear floor), yaw (added)
##   corner  tucked in a corner: corner "bl" | "br" | "fl" | "fr" | "any" (b back, f front, l left, r right)
##   centre  in the room's middle: at (Vector2 of the half extents), yaw
##   around  at a table's sides: around "<tag>" (the last placed item with that tag)
##   on      standing on a surface: on "<tag>"
##   scatter anywhere clear on the floor
## tag names an item for others to refer to. must: the room is about it (a warning is logged when no place is found). A mounted prop (lamp, hanging, shelf) uses `wall` and never takes floor.
## Palettes: cloth (jewel tones that multiply the pale cloth models), paint (painted timber), paint_p (chance a painted piece is
## painted), wear (0 kept, 1 ruined: darker, greyer), lit (the room has people: lamps burn).
## Everything is dark in value and high in saturation (basis.md "Colour and meaning").

const CRIMSON := Color(0.66, 0.10, 0.16)
const SAFFRON := Color(0.88, 0.58, 0.10)
const INDIGO := Color(0.15, 0.20, 0.60)
const EMERALD := Color(0.08, 0.46, 0.32)
const AMETHYST := Color(0.44, 0.17, 0.56)
const TEAL := Color(0.08, 0.44, 0.48)
const RUST := Color(0.66, 0.30, 0.12)
const PLUM := Color(0.36, 0.10, 0.30)
const BONE := Color(0.62, 0.58, 0.50)
## Painted timber (a multiply on honey wood: reads as deep painted board, not paint on paint).
const P_RED := Color(0.78, 0.30, 0.28)
const P_BLUE := Color(0.34, 0.42, 0.80)
const P_GREEN := Color(0.34, 0.62, 0.46)
const P_OCHRE := Color(0.92, 0.72, 0.36)

const ARCH := {
	## the Grey Heron and the Hearthward keep: a taproom is a stage, the bar its back, the fire its heart
	"taproom": {
		"cloth": [CRIMSON, SAFFRON, INDIGO, EMERALD], "paint": [P_RED, P_BLUE, P_OCHRE], "paint_p": 0.35, "wear": 0.1, "lit": true,
		"items": [
			{"k": "chandelier", "rule": "centre", "at": Vector2(0.0, 0.1), "tag": "chandelier", "n": 1},
			{"k": "lectern", "rule": "wall", "wall": "back", "at": [0.52, 0.48, 0.56, 0.12], "tag": "ledger", "p": 0.9},      # between the bar and the fire
			{"k": "bed", "rule": "wall", "wall": "right", "n": [1, 2], "tag": "bed"},
			{"k": "chest", "rule": "wall", "wall": "right", "n": 1},
			{"k": "hanging", "rule": "wall", "wall": "left", "n": [1, 2]},
			{"k": "hanging", "rule": "wall", "wall": "right", "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "right", "n": 1},
			{"k": "barrel", "rule": "corner", "corner": "fl", "n": 1},
			{"k": "crate", "rule": "corner", "corner": "fr", "n": 1, "tag": "crate"},
			{"k": "sack_open", "rule": "scatter", "n": 1},
			{"k": "firewood", "rule": "wall", "wall": "back", "x_hearth": 2.2, "n": 1},
			{"k": "chair_tipped", "rule": "scatter", "n": 1, "p": 0.6},
			{"k": "pot", "rule": "wall", "wall": "back", "x_hearth": 0.8, "out": 0.85, "apron": true, "n": 1},
			{"k": "crocks", "rule": "wall", "wall": "left", "n": 1},
			{"k": "rug", "rule": "centre", "at": Vector2(0.0, 0.0), "n": 1},
		],
	},
	## the miller's household: flour, a child's bed, a pot always on, the day's work left where it was dropped
	"farmer": {
		"cloth": [SAFFRON, INDIGO, RUST, EMERALD], "paint": [P_BLUE, P_OCHRE], "paint_p": 0.4, "wear": 0.2, "lit": true,
		"items": [
			{"k": "pot", "rule": "wall", "wall": "back", "x_hearth": 0.8, "out": 0.85, "apron": true, "n": 1},
			{"k": "bed", "rule": "wall", "wall": "left", "yaw": PI * 0.5, "at": [1.0, 0.95, 0.9], "n": 1, "tag": "parents", "must": true},
			{"k": "table_small", "rule": "centre", "at": Vector2(-0.22, -0.62), "tag": "table", "n": 1, "must": true},      # under the back window
			{"k": "chair", "rule": "around", "around": "table", "n": 2},
			{"k": "bed", "rule": "wall", "wall": "right", "yaw": PI * 0.5, "at": 1.0, "n": 1, "p": 0.8, "tag": "bed"},
			{"k": "toy", "rule": "on", "on": "bed", "p": 0.9},
			{"k": "cradle", "rule": "wall", "wall": "left", "yaw": PI * 0.5, "n": 1, "p": 0.8},
			{"k": "sack", "rule": "corner", "corner": "any", "n": [2, 3]},
			{"k": "firewood", "rule": "wall", "wall": "any", "n": 1},
			{"k": "tub", "rule": "wall", "wall": "any", "n": 1, "p": 0.6},
			{"k": "sack_open", "rule": "corner", "corner": "any", "n": 1, "p": 0.6},
			{"k": "crocks", "rule": "on", "on": "table", "n": 1},
			{"k": "shelf", "rule": "wall", "wall": "back", "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "herbs", "rule": "wall", "wall": "left", "n": 1},
			{"k": "hanging", "rule": "wall", "wall": "right", "n": 1, "p": 0.7},
			{"k": "rug", "rule": "centre", "at": Vector2(0.0, 0.1), "n": 1},
		],
	},
	## a widow's: two of everything, one of each kept as it was. The empty chair and the lantern left lit say it.
	"widow": {
		"cloth": [INDIGO, PLUM, SAFFRON], "paint": [P_BLUE, P_GREEN], "paint_p": 0.3, "wear": 0.25, "lit": true,
		"items": [
			{"k": "bed", "rule": "wall", "wall": "left", "yaw": PI * 0.5, "at": 0.0, "n": 1, "tag": "bed", "must": true},
			{"k": "table_small", "rule": "centre", "at": Vector2(-0.2, -0.62), "tag": "table", "n": 1, "must": true},
			{"k": "chair", "rule": "around", "around": "table", "n": 2},
			{"k": "bed", "rule": "wall", "wall": "left", "yaw": PI * 0.5, "at": 1.0, "n": 1, "p": 0.8, "tag": "bed2"},
			{"k": "letter", "rule": "on", "on": "table", "n": 1},
			{"k": "candle", "rule": "on", "on": "table", "n": 1},
			{"k": "chest", "rule": "wall", "wall": "right", "n": 1},
			{"k": "wheel", "rule": "wall", "wall": "any", "n": 1},
			{"k": "firewood", "rule": "wall", "wall": "any", "n": 1},
			{"k": "pot", "rule": "wall", "wall": "back", "x_hearth": 0.8, "out": 0.85, "apron": true, "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "herbs", "rule": "wall", "wall": "right", "n": 1},
			{"k": "hanging", "rule": "wall", "wall": "right", "n": 1},
			{"k": "rug", "rule": "centre", "at": Vector2(-0.3, 0.0), "n": 1},
		],
	},
	## the scholar's: books before bread; the window the best-lit place, the bed an afterthought
	"scholar": {
		"cloth": [AMETHYST, EMERALD, INDIGO], "paint": [P_GREEN, P_BLUE], "paint_p": 0.5, "wear": 0.15, "lit": true,
		"items": [
			{"k": "table", "rule": "centre", "at": Vector2(0.0, 0.0), "tag": "desk", "n": 1},
			{"k": "chair", "rule": "around", "around": "desk", "n": 1},
			{"k": "book", "rule": "on", "on": "desk", "n": [2, 3]},
			{"k": "candle", "rule": "on", "on": "desk", "n": 1},
			{"k": "lectern", "rule": "wall", "wall": "left", "n": 1},
			{"k": "shelf_books", "rule": "wall", "wall": "back", "x_hearth": -2.0, "n": [1, 2]},
			{"k": "shelf", "rule": "wall", "wall": "right", "n": 1},
			{"k": "bed", "rule": "corner", "corner": "fl", "n": 1, "tag": "bed"},
			{"k": "chest", "rule": "wall", "wall": "right", "n": 1},
			{"k": "crate", "rule": "scatter", "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "rug", "rule": "centre", "at": Vector2(0.0, 0.0), "n": 1},
		],
	},
	## the Watch's post: a table for the roster, a cot for the next shift, arms and a lamp that is never let out
	"watch_post": {
		"cloth": [INDIGO, CRIMSON, RUST], "paint": [P_BLUE, P_RED], "paint_p": 0.3, "wear": 0.2, "lit": true,
		"items": [
			{"k": "bed", "rule": "wall", "wall": "back", "yaw": PI * 0.5, "at": 0.0, "n": 1, "tag": "bed", "must": true},
			{"k": "table_small", "rule": "wall", "wall": "left", "at": [1.0, 0.95, 0.9], "tag": "table", "n": 1, "must": true},      # (its side to the wall: the hut is 4.3 m by 3.3, half of it door and hearth)
			{"k": "chair", "rule": "around", "around": "table", "n": 1},
			{"k": "book", "rule": "on", "on": "table", "n": 1},
			{"k": "pot", "rule": "wall", "wall": "back", "x_hearth": 0.8, "out": 0.85, "apron": true, "n": 1},
			{"k": "rack", "rule": "wall", "wall": "any", "n": 1},
			{"k": "crate", "rule": "corner", "corner": "any", "n": 1},
			{"k": "stool", "rule": "scatter", "n": 1},
			{"k": "lamp", "rule": "wall", "wall": "right", "n": 1},
			{"k": "hanging", "rule": "wall", "wall": "left", "n": 1},
			{"k": "firewood", "rule": "wall", "wall": "any", "n": 1},
			{"k": "bucket", "rule": "scatter", "n": 1},
		],
	},
	## the earth-house hall (Rooted Holds): a longhouse of the old folk: hides, a high seat, fire in the floor
	"hall": {
		"cloth": [RUST, CRIMSON, TEAL], "paint": [P_OCHRE, P_RED], "paint_p": 0.3, "wear": 0.3, "lit": true,
		"items": [
			{"k": "hanging", "rule": "wall", "wall": "back", "n": [2, 3]},
			{"k": "rack", "rule": "wall", "wall": "front", "n": 1},
			{"k": "barrel", "rule": "corner", "corner": "fl", "n": [1, 2]},
			{"k": "crate", "rule": "corner", "corner": "fr", "n": 1},
			{"k": "sack", "rule": "scatter", "n": [2, 3]},
			{"k": "firewood", "rule": "corner", "corner": "br", "n": 1},
			{"k": "bed", "rule": "corner", "corner": "bl", "n": 1},
			{"k": "chest", "rule": "scatter", "n": 1},
		],
	},
	## a chapel's vestry: vestments, a ledger of the dead, candles for those who still count
	"vestry": {
		"cloth": [CRIMSON, AMETHYST, SAFFRON], "paint": [P_RED, P_BLUE], "paint_p": 0.5, "wear": 0.3, "lit": true,
		"items": [
			{"k": "lectern", "rule": "centre", "at": Vector2(0.0, -0.3), "n": 1, "tag": "ledger"},
			{"k": "chest", "rule": "wall", "wall": "back", "n": 2},
			{"k": "shelf", "rule": "wall", "wall": "left", "n": 1},
			{"k": "hanging", "rule": "wall", "wall": "right", "n": [1, 2]},
			{"k": "pews", "rule": "wall", "wall": "front", "n": 1},
			{"k": "censer", "rule": "scatter", "n": 1},
			{"k": "niche_lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "niche_lamp", "rule": "wall", "wall": "right", "n": 1},
			{"k": "rug_long", "rule": "centre", "at": Vector2(0.0, 0.2), "n": 1},
		],
	},
	## a hermit's hut: one of everything, none of it new, the fire the only company
	"hermit": {
		"cloth": [RUST, TEAL, SAFFRON], "paint": [P_GREEN], "paint_p": 0.15, "wear": 0.4, "lit": true,
		"items": [
			{"k": "bed", "rule": "corner", "corner": "bl", "n": 1, "tag": "bed"},
			{"k": "pot", "rule": "centre", "at": Vector2(0.0, 0.0), "n": 1},
			{"k": "stool", "rule": "around", "around": "bed", "n": 1},
			{"k": "herbs", "rule": "wall", "wall": "left", "n": 2},
			{"k": "crocks", "rule": "wall", "wall": "right", "n": 1},
			{"k": "sack", "rule": "corner", "corner": "fr", "n": 2},
			{"k": "firewood", "rule": "corner", "corner": "br", "n": 1},
			{"k": "bucket", "rule": "scatter", "n": 1},
			{"k": "book", "rule": "scatter", "n": 1},
		],
	},
	## the abandoned house: left in a hurry, a season ago. Cold, dust-dark, a chair pushed back, the bed still made.
	"abandoned": {
		"cloth": [INDIGO, PLUM, RUST], "paint": [P_BLUE], "paint_p": 0.2, "wear": 0.8, "lit": false,
		"items": [
			{"k": "table", "rule": "centre", "at": Vector2(-0.3, 0.0), "tag": "table", "n": 1},
			{"k": "chair", "rule": "around", "around": "table", "n": 1},
			{"k": "chair_tipped", "rule": "scatter", "n": 1},
			{"k": "bed", "rule": "wall", "wall": "left", "n": 1, "tag": "bed"},
			{"k": "letter", "rule": "on", "on": "table", "n": 1},
			{"k": "toy", "rule": "scatter", "n": 1},
			{"k": "crate_broken", "rule": "corner", "corner": "fr", "n": 1},
			{"k": "barrel_tipped", "rule": "corner", "corner": "bl", "n": 1},
			{"k": "cobweb", "rule": "wall", "wall": "back", "n": 2},
			{"k": "rubble", "rule": "scatter", "n": 1, "p": 0.5},
		],
	},
	## the looted house: somebody was thorough. Drawers out, the bed turned, the good things gone; the poor things left.
	"looted": {
		"cloth": [CRIMSON, SAFFRON, INDIGO], "paint": [P_RED], "paint_p": 0.2, "wear": 0.5, "lit": false,
		"items": [
			{"k": "table", "rule": "centre", "at": Vector2(0.0, 0.0), "tag": "table", "n": 1, "yaw": 0.5},
			{"k": "chair_tipped", "rule": "scatter", "n": 2},
			{"k": "bed", "rule": "wall", "wall": "left", "n": 1, "yaw": 0.9},
			{"k": "chest", "rule": "wall", "wall": "right", "n": 1},
			{"k": "crate_broken", "rule": "scatter", "n": 2},
			{"k": "sack_open", "rule": "scatter", "n": [2, 3]},
			{"k": "barrel_tipped", "rule": "scatter", "n": 1},
			{"k": "book", "rule": "scatter", "n": 2},
			{"k": "rubble", "rule": "scatter", "n": 1, "p": 0.4},
		],
	},
	## a crypt chamber: cold, ordered, candles in niches for the dead nobody visits. Stone, bone, one saint.
	"crypt": {
		"cloth": [BONE, PLUM, INDIGO], "paint": [], "paint_p": 0.0, "wear": 0.6, "lit": true,
		"items": [
			{"k": "sarcophagus", "rule": "centre", "at": Vector2(0.0, 0.0), "tag": "tomb", "n": 1},
			{"k": "saint", "rule": "wall", "wall": "back", "n": 1},
			{"k": "niche_lamp", "rule": "wall", "wall": "left", "n": 1},
			{"k": "niche_lamp", "rule": "wall", "wall": "right", "n": 1},
			{"k": "urn", "rule": "scatter", "n": [1, 2]},
			{"k": "tablet", "rule": "wall", "wall": "left", "n": 1},
			{"k": "altar_cloth", "rule": "on", "on": "tomb", "n": 1},
			{"k": "rubble", "rule": "corner", "corner": "fr", "n": 1},
			{"k": "cobweb", "rule": "wall", "wall": "back", "n": 2},
		],
	},
}

## Which room gets which set, and a line of why (the owner's story where there is one: core/life/village/village_cast_west_marches.gd).
const ASSIGN := {
	"inn": ["taproom", "the Grey Heron: Dorrit Marl keeps the ledger, the best bed is for whoever pays and the worst is Gwyn's"],
	"cot_a": ["farmer", "the miller's household: Osk and Sedge, the girl's bed beside the fire, flour on everything"],
	"cot_b": ["widow", "a house with two beds and one chair pulled out; a lantern left lit by the door"],
	"watch_hut": ["watch_post", "Captain Cassel's post: a roster, a cot, the lamp kept in"],
	"tavern": ["taproom", "the Hearthward keep's taproom: the oldest fire in the Realm"],
	"holds_hall": ["hall", "the Earth-House: hides on the walls, the high seat at the back, a hearth set in the floor"],
}


static func archetype(name: String) -> Dictionary:
	return ARCH.get(name, {})


static func assigned(room_id: String) -> String:
	return String((ASSIGN.get(room_id, ["", ""]) as Array)[0])
