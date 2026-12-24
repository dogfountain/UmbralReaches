extends RefCounted
## Weirford's people (West Marches; data only, no class_name). The living outpost at the river crossing
## (realm_pois_west_marches.gd builds the town): eight people with routines on their own walking network, merged
## into Hearthward's village system by village.gd (cast_all, extra_nodes). They are "camped out" in the
## village's terms (Weirford has its own watch; they do not flee into a Keg three hundred metres away) and are
## only spawned when their home node came through the nav's floor check. Voices stay babble (NPC voices).
## Load by path: const R37W := preload("res://core/life/village/village_cast_west_marches.gd")

const Pilot := preload("res://core/world/realm/scale_pilot.gd")

## The scale pilot (scale_pilot.gd) re-plans the town: nodes(), edges() and cast() are the tables as walked. A node
## moves with what it stands at (Pilot.xz); PILOT_NODES are the ones set by hand (doorsteps clear of the longer
## flights of steps, the smith at his anvil, the lanes to the two cottages, which stand behind the street now).
const PILOT_NODES := {
	"wf_cot_a": Vector2(-297.0, 106.1), "wf_br_ee": Vector2(-289.0, 86.7),
	"wf_mill_foot": Vector2(-327.5, 84.9), "wf_stall": Vector2(-283.5, 90.1), "wf_stable_road": Vector2(-289.5, 110.0),
	"wf_anvil": Vector2(-272.15, 94.1), "wf_hearth": Vector2(-276.35, 96.9),
	"wf_cot_b_pre": Vector2(-264.0, 90.7), "wf_cot_b_lane": Vector2(-264.3, 103.5), "wf_cot_b": Vector2(-267.5, 103.7),
}


static func nodes() -> Dictionary:
	if not Pilot.on():
		return NODES
	var out := {}
	for id: String in NODES:
		out[id] = Pilot.xz(NODES[id])
	out.merge(PILOT_NODES, true)
	return out


static func edges() -> Array:
	if not Pilot.on():
		return EDGES
	var out := EDGES.duplicate()
	out.erase(["wf_cot_b_pre", "wf_cot_b"])
	out.erase(["wf_road_b", "wf_cot_a"])
	out.append_array([["wf_cot_b_pre", "wf_cot_b_lane"], ["wf_cot_b_lane", "wf_cot_b"], ["wf_fire_s", "wf_cot_a"]])
	return out


## CAST with every routine's "face" carried to the pilot's plan (the smith still faces his anvil).
static func cast() -> Dictionary:
	var out := CAST.duplicate(true)
	# (30 Nov, NPC-2) Weirford's people take cover at their own doors from a foe in the street or the tide (villager.gd
	# `shelter`); only its watch (Captain Cassel) stands
	for id0: String in out:
		var fearless := id0 in WATCH
		out[id0]["fearless"] = fearless
		out[id0]["shelter"] = not fearless
	if not Pilot.on():
		return out
	for id: String in out:
		var rts: Dictionary = out[id].routines
		for rn: String in rts:
			for step: Dictionary in rts[rn]:
				if step.get("face") is Vector2:
					step["face"] = Pilot.xz(step.face)
	return out


const WATCH := ["cassel"]                ## Weirford's people who stand their ground


## xz of every walk node (world metres). The nav drops or nudges what the built town stands on.
const NODES := {
	"wf_inn_door": Vector2(-284.0, 83.1), "wf_inn_in": Vector2(-284.0, 79.3), "wf_inn_hearth": Vector2(-279.5, 76.1),
	"wf_road_a": Vector2(-284.0, 85.3), "wf_road_b": Vector2(-275.0, 85.3), "wf_cot_a": Vector2(-263.0, 83.7),
	"wf_br_e": Vector2(-292.4, 86.1), "wf_br_ee": Vector2(-289.0, 86.5), "wf_br_m": Vector2(-306.0, 86.1), "wf_br_w": Vector2(-319.6, 86.1),
	"wf_watch_road": Vector2(-323.0, 86.1), "wf_watch": Vector2(-326.0, 88.1),
	"wf_mill_foot": Vector2(-325.2, 84.7), "wf_mill_road": Vector2(-321.6, 83.5), "wf_mill_door": Vector2(-319.5, 83.2),
	"wf_sq_n": Vector2(-292.8, 90.3), "wf_fire_n": Vector2(-294.0, 91.9), "wf_fire_nw": Vector2(-296.8, 91.7), "wf_fire_w": Vector2(-297.6, 95.1),
	"wf_fire_sw1": Vector2(-299.8, 95.9), "wf_fire_sw2": Vector2(-299.8, 98.1), "wf_fire_s": Vector2(-293.6, 97.9), "wf_fire_e": Vector2(-290.8, 94.9),
	"wf_well": Vector2(-289.0, 96.7), "wf_stall": Vector2(-283.0, 91.1),
	"wf_smith_front": Vector2(-272.0, 90.9), "wf_anvil": Vector2(-271.4, 92.9), "wf_hearth": Vector2(-274.2, 92.5),
	"wf_cot_b_pre": Vector2(-258.0, 89.5), "wf_cot_b": Vector2(-256.0, 90.9),
	"wf_stable_road": Vector2(-288.0, 104.5), "wf_stable": Vector2(-288.0, 110.7), "wf_stable_in": Vector2(-293.4, 110.7),
}

const EDGES := [
	["wf_inn_door", "wf_inn_in"], ["wf_inn_in", "wf_inn_hearth"], ["wf_inn_door", "wf_road_a"], ["wf_road_a", "wf_road_b"], ["wf_road_b", "wf_cot_a"],
	["wf_road_a", "wf_br_e"], ["wf_br_e", "wf_br_m"], ["wf_br_m", "wf_br_w"], ["wf_br_w", "wf_watch_road"], ["wf_watch_road", "wf_watch"],
	["wf_watch_road", "wf_mill_foot"], ["wf_mill_foot", "wf_mill_road"], ["wf_mill_road", "wf_mill_door"],
	["wf_br_e", "wf_br_ee"], ["wf_br_ee", "wf_sq_n"], ["wf_sq_n", "wf_fire_n"],
	["wf_fire_n", "wf_fire_nw"], ["wf_fire_nw", "wf_fire_w"], ["wf_fire_w", "wf_fire_sw1"], ["wf_fire_sw1", "wf_fire_sw2"], ["wf_fire_sw2", "wf_fire_s"],
	["wf_fire_s", "wf_fire_e"], ["wf_fire_e", "wf_fire_n"], ["wf_fire_s", "wf_well"],
	["wf_fire_n", "wf_stall"], ["wf_stall", "wf_smith_front"], ["wf_smith_front", "wf_anvil"], ["wf_anvil", "wf_hearth"], ["wf_hearth", "wf_smith_front"],
	["wf_smith_front", "wf_cot_b_pre"], ["wf_cot_b_pre", "wf_cot_b"],
	["wf_fire_s", "wf_stable_road"], ["wf_stable_road", "wf_stable"], ["wf_stable", "wf_stable_in"],
]

const CAST := {
	"dorrit": {"name": "Dorrit", "title": "Dorrit Marl, keeper of the Grey Heron", "when": "", "camp": "outpost",
		"rig": {"seed": 6101, "sex": "f", "age": "adult", "garment": "dress", "apron": "linen", "hat": "kerchief", "hair": "bun", "girth": 1.12,
			"cloth": Color(0.34, 0.27, 0.22), "cloth2": Color(0.3, 0.26, 0.22), "hair_c": Color(0.3, 0.18, 0.1),
			"skin": Color(0.8, 0.58, 0.43), "leather": Color(0.4, 0.26, 0.13)},
		"home": "wf_inn_door", "speed": 0.95, "fearless": true,
		"schedule": {"dusk": "keep", "work": "keep", "midnight": "hearth", "late": "keep"},
		"routines": {
			"keep": [
				{"act": "idle", "at": "wf_inn_door", "face": Vector2(-284.0, 92.5), "t": [8.0, 12.0]},
				{"act": "look_up", "at": "wf_road_a", "face": Vector2(-306.0, 60.5), "t": [5.0, 8.0]},
				{"hide": "wf_inn_in", "t": [16.0, 24.0]},
			],
			"hearth": [{"act": "warm", "at": "wf_inn_hearth", "face": Vector2(-278.0, 75.5), "t": [20.0, 30.0]}, {"hide": "wf_inn_in", "t": [20.0, 30.0]}],
		}},
	"osk": {"name": "Osk", "title": "Osk, the weir's miller", "when": "", "camp": "outpost",
		"rig": {"seed": 6202, "sex": "m", "age": "adult", "garment": "shirt", "apron": "linen", "hat": "cap", "hair": "short", "beard": "short", "girth": 1.2,
			"cloth": Color(0.44, 0.4, 0.34), "cloth2": Color(0.36, 0.32, 0.28), "hair_c": Color(0.5, 0.42, 0.32),
			"skin": Color(0.78, 0.56, 0.42), "leather": Color(0.38, 0.25, 0.13)},
		"home": "wf_mill_door", "speed": 0.9, "fearless": true,
		"schedule": {"dusk": "mill", "work": "mill", "midnight": "mill", "late": "mill"},
		"routines": {
			"mill": [
				{"act": "lean", "at": "wf_mill_door", "face": Vector2(-319.5, 74.5), "t": [8.0, 12.0]},
				{"act": "look_up", "at": "wf_mill_road", "face": Vector2(-304.0, 50.5), "t": [5.0, 8.0]},
				{"hide": "wf_mill_door", "t": [20.0, 30.0]},
				{"act": "idle", "at": "wf_mill_road", "face": Vector2(-304.0, 86.5), "t": [6.0, 9.0]},
			],
		}},
	"bryn": {"name": "Bryn", "title": "Bryn Gale, Weirford's smith", "when": "", "camp": "outpost",
		"rig": {"seed": 6303, "sex": "m", "age": "adult", "garment": "shirt", "apron": "leather", "hat": "", "hair": "short", "beard": "short",
			"r": "hammer", "l": "tongs", "girth": 1.18, "cloth": Color(0.4, 0.3, 0.24), "cloth2": Color(0.3, 0.25, 0.2),
			"hair_c": Color(0.18, 0.11, 0.07), "skin": Color(0.74, 0.5, 0.36), "leather": Color(0.4, 0.26, 0.14)},
		"home": "wf_smith_front", "speed": 1.05, "fearless": true,
		"schedule": {"dusk": "forge", "work": "forge", "midnight": "rest", "late": "forge"},
		"routines": {
			"forge": [
				{"act": "heat", "at": "wf_hearth", "face": "@coals_bryn", "t": [5.0, 7.0]},
				{"act": "hammer", "at": "wf_anvil", "face": "@anvil_bryn", "t": [9.0, 14.0]},
				{"act": "heat", "at": "wf_hearth", "face": "@coals_bryn", "t": [3.0, 5.0]},
				{"act": "hammer", "at": "wf_anvil", "face": "@anvil_bryn", "t": [8.0, 12.0]},
			],
			"rest": [
				{"act": "warm", "at": "wf_fire_n", "face": Vector2(-294.0, 94.5), "t": [12.0, 18.0]},
				{"act": "idle", "at": "wf_smith_front", "face": Vector2(-274.0, 84.5), "t": [6.0, 9.0]},
			],
		}},
	"cassel": {"name": "Cassel", "title": "Captain Cassel of the Weirford Watch", "when": "", "camp": "outpost",
		"rig": {"seed": 6404, "sex": "m", "age": "adult", "garment": "coat", "hood": true, "hair": "short", "beard": "short",
			"r": "sword", "girth": 1.06, "cloth": Color(0.3, 0.28, 0.26), "cloth2": Color(0.28, 0.25, 0.22),
			"hair_c": Color(0.35, 0.3, 0.26), "skin": Color(0.76, 0.54, 0.4), "leather": Color(0.34, 0.22, 0.12)},
		"home": "wf_watch", "speed": 1.0, "fearless": true,
		"schedule": {"dusk": "post", "work": "round", "midnight": "post", "late": "round"},
		"routines": {
			"post": [
				{"act": "idle", "at": "wf_watch", "face": Vector2(-338.0, 86.5), "t": [10.0, 14.0]},
				{"act": "look_up", "at": "wf_watch", "face": Vector2(-346.0, 74.5), "t": [5.0, 8.0]},
			],
			"round": [
				{"go": "wf_watch_road"}, {"act": "lean", "at": "wf_br_w", "face": Vector2(-304.0, 92.5), "t": [8.0, 12.0]},
				{"go": "wf_br_m"}, {"act": "idle", "at": "wf_br_m", "face": Vector2(-306.0, 60.5), "t": [6.0, 9.0]}, {"go": "wf_br_w"}, {"go": "wf_watch"},
			],
		}},
	"ennis": {"name": "Ennis", "title": "Sister Ennis, who keeps the bridge", "when": "", "camp": "outpost",
		"rig": {"seed": 6505, "sex": "f", "age": "old", "garment": "robe", "hood": true, "hair": "bun", "r": "candle", "girth": 0.96,
			"cloth": Color(0.24, 0.26, 0.28), "cloth2": Color(0.34, 0.31, 0.28), "hair_c": Color(0.74, 0.7, 0.62),
			"skin": Color(0.78, 0.58, 0.44), "leather": Color(0.34, 0.22, 0.12)},
		"home": "wf_br_m", "speed": 0.75, "fearless": true,
		"schedule": {"dusk": "vigil", "work": "vigil", "midnight": "hearth", "late": "vigil"},
		"routines": {
			"vigil": [
				{"act": "kneel", "at": "wf_br_m", "face": Vector2(-306.0, 60.5), "t": [25.0, 40.0]},
				{"act": "look_up", "at": "wf_br_m", "face": Vector2(-306.0, 120.5), "t": [6.0, 9.0]},
			],
			"hearth": [{"go": "wf_br_e"}, {"act": "warm", "at": "wf_fire_w", "face": Vector2(-294.0, 94.5), "t": [20.0, 30.0]}, {"go": "wf_br_m"}],
		}},
	"wren": {"name": "Sedge", "title": "Sedge, the miller's girl", "when": "", "camp": "outpost",
		"rig": {"seed": 6606, "sex": "f", "age": "child", "garment": "dress", "apron": "linen", "hair": "braids", "r": "chalk",
			"cloth": Color(0.42, 0.34, 0.26), "cloth2": Color(0.36, 0.3, 0.24), "hair_c": Color(0.46, 0.3, 0.14),
			"skin": Color(0.86, 0.66, 0.5), "leather": Color(0.4, 0.25, 0.13)},
		"home": "wf_fire_s", "speed": 1.15, "fearless": true,
		"schedule": {"dusk": "play", "work": "play", "midnight": "fire", "late": "play"},
		"routines": {
			"play": [
				{"act": "chalk", "at": "wf_sq_n", "face": Vector2(-292.8, 91.5), "t": [6.0, 9.0]},
				{"act": "idle", "at": "wf_well", "face": Vector2(-289.0, 98.5), "t": [6.0, 9.0]},
				{"act": "watch", "at": "wf_smith_front", "face": Vector2(-271.4, 94.4), "t": [10.0, 14.0]},
				{"act": "chalk", "at": "wf_br_e", "face": Vector2(-290.4, 86.9), "t": [6.0, 9.0]},
			],
			"fire": [{"act": "warm", "at": "wf_fire_s", "face": Vector2(-294.0, 94.5), "t": [30.0, 45.0]}],
		}},
	"tolliver": {"name": "Tolliver", "title": "Old Tolliver, the Marches' engineer", "when": "", "camp": "outpost",
		"rig": {"seed": 6707, "sex": "m", "age": "old", "garment": "coat", "hat": "brim", "hair": "wild", "beard": "long", "r": "staff", "girth": 0.94,
			"cloth": Color(0.3, 0.3, 0.26), "cloth2": Color(0.28, 0.25, 0.22), "hair_c": Color(0.72, 0.68, 0.6),
			"skin": Color(0.74, 0.54, 0.4), "leather": Color(0.34, 0.22, 0.12)},
		"home": "wf_stall", "speed": 0.8, "fearless": true,
		"schedule": {"dusk": "tinker", "work": "tinker", "midnight": "fire", "late": "tinker"},
		"routines": {
			"tinker": [
				{"act": "read", "at": "wf_stall", "face": Vector2(-283.0, 93.3), "t": [8.0, 12.0]},
				{"act": "look_up", "at": "wf_stall", "face": Vector2(-275.0, 185.5), "t": [8.0, 12.0]},
				{"act": "mourn", "at": "wf_stall", "face": Vector2(-309.0, 205.5), "t": [6.0, 9.0]},
			],
			"fire": [{"go": "wf_fire_n"}, {"act": "warm", "at": "wf_fire_n", "face": Vector2(-294.0, 94.5), "t": [20.0, 30.0]}, {"go": "wf_stall"}],
		}},
	"gwyn": {"name": "Gwyn", "title": "Gwyn, the ostler", "when": "", "camp": "outpost",
		"rig": {"seed": 6808, "sex": "f", "age": "teen", "garment": "shirt", "apron": "leather", "hat": "cap", "hair": "braids", "r": "crook", "girth": 1.0,
			"cloth": Color(0.36, 0.32, 0.24), "cloth2": Color(0.3, 0.26, 0.2), "hair_c": Color(0.28, 0.18, 0.1),
			"skin": Color(0.8, 0.58, 0.44), "leather": Color(0.38, 0.24, 0.13)},
		"home": "wf_stable", "speed": 1.0, "fearless": true,
		"schedule": {"dusk": "stable", "work": "stable", "midnight": "fire", "late": "stable"},
		"routines": {
			"stable": [
				{"act": "tend", "at": "wf_stable", "face": Vector2(-287.0, 112.5), "t": [8.0, 12.0]},
				{"act": "idle", "at": "wf_stable_in", "face": Vector2(-296.0, 116.5), "t": [6.0, 9.0]},
				{"act": "lean", "at": "wf_stable", "face": Vector2(-284.0, 112.5), "t": [6.0, 9.0]},
				{"go": "wf_stable_road"}, {"act": "look_up", "at": "wf_stable_road", "face": Vector2(-294.0, 94.5), "t": [5.0, 8.0]}, {"go": "wf_stable"},
			],
			"fire": [{"act": "warm", "at": "wf_fire_e", "face": Vector2(-294.0, 94.5), "t": [30.0, 45.0]}],
		}},
}
