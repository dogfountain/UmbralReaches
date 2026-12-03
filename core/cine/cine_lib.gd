class_name CineLib
extends RefCounted
## The scenes, as tables (CineScene.from_table). This file: the builders, the five great ones' intros. CineLibStory: the fire,
## Aurel's moments, the endings. No world point is written down anywhere: every position is an offset from a node the director
## finds (the boss and its arena, the fire, the wanderer, the summit's arena) or a RealmLayout record, and a boss's offsets are in
## units of its own height, so the Thornwarden's three metres and the Warden's nine are framed alike.
##
## THE GRAMMAR (docs/world_aaa/cinematics.md): a rise is three shots, wide to close, each a slow move that ends in a different
## place than it began: (1) the thing breaking the ground, low and near, (2) the crane up its body or around it, the focus pulled
## up with the lens, (3) the face, still, closer than gameplay ever goes. Every join is a glide (the sequencer's spring), never a
## stop; a boss's scene is as long as it stays warded (about 7 s), and the roar (BossKit, 2.8 s in) lands inside shot 2.

const StoryScenes := preload("res://core/cine/cine_lib_story.gd")

## id -> the builder (a static function of the context); a scene id the game plays is in this table
const BUILDERS := {
	"boss_thornwarden": &"_thornwarden", "boss_bone_abbot": &"_bone_abbot", "boss_r37_anchoress": &"_anchoress",
	"boss_r37_hierarch": &"_crown", "boss_ascended_warden": &"_warden",
}


static func has(id: String) -> bool:
	return BUILDERS.has(id) or StoryScenes.has(id)


static func ids() -> Array:
	return BUILDERS.keys() + StoryScenes.SCENES.keys()


static func scene(id: String, ctx := {}) -> CineScene:
	if BUILDERS.has(id):
		return CineScene.from_table(Callable(CineLib, BUILDERS[id]).call(id, ctx))
	return StoryScenes.scene(id, ctx)


## A point spec: anchor `a`, offset `o` (right, up, forward), facing anchor `f`, `k` offsets in the anchor's heights.
static func P(a: String, o := Vector3.ZERO, f := "", k := false) -> Dictionary:
	return {"a": a, "o": o, "f": f, "k": k}


## A boss-relative point: in boss heights, facing the wanderer (forward = toward him).
static func B(o: Vector3) -> Dictionary:
	return {"a": "boss", "o": o, "f": "player", "k": true}


static func shot(len_s: float, pos: Dictionary, look: Dictionary, fov: float, extra := {}) -> Dictionary:
	var d := {"len": len_s, "pos": pos, "look": look, "fov": fov}
	d.merge(extra, true)
	return d


# --- the five ---------------------------------------------------------------------------------------------------------

## The rise light every intro had from BossFrame (a pool of warm light on his face), as the scene's own.
static func _rise(len_s: float) -> Array:
	return [{"t": 0.0, "do": "light", "name": "rise", "to": 7.0, "secs": 0.8}, {"t": len_s - 1.8, "do": "light", "name": "rise", "to": 0.0, "secs": 1.6}]


static func _boss_base(id: String, ctx: Dictionary, shots: Array, extra := {}) -> Dictionary:
	var boss := ctx.get("boss") as Node3D
	var h := clampf(BossFrame._measure(boss), 1.6, 9.0) if boss != null else 3.0
	var len_s := 0.0
	for s: Dictionary in shots:
		len_s += float(s.len)
	var arena := ctx.get("arena") as BossArena
	var t := {
		"id": id, "bars": 0.105, "flag": "cine_" + id, "hold_boss": true, "give_back": 1.1,
		"boss_turn": arena != null and arena.intro_turn,
		"anchors": {"boss": {"ctx": "boss", "h": h}},
		"life": ["boss"],
		"lights": {"rise": {"at": B(Vector3(0.0, 0.78, 0.5)), "color": Color(1.0, 0.8, 0.58), "range": clampf(h * 3.4, 12.0, 26.0)}},
		"shots": shots,
		# (30 Nov, audit CAM-26: a `boss_roar` emit at 2.8 s was dropped: nothing listened; the roar is BossKit's own timer)
		"cues": _rise(len_s) + [{"t": 0.0, "do": "music", "kind": "dread", "secs": len_s}],
	}
	t.merge(extra, true)
	return t


## The Thornwarden: the roots tearing up (low, at the ground), the crane up the trunk with the focus climbing, the face.
static func _thornwarden(id: String, ctx: Dictionary) -> Dictionary:
	return _boss_base(id, ctx, [
		shot(2.2, B(Vector3(-0.9, 0.05, 0.8)), B(Vector3(0.0, 0.18, 0.0)), 64.0, {"pos_to": B(Vector3(-0.7, 0.09, 0.7)), "look_to": B(Vector3(0.0, 0.36, 0.0)), "fov_to": 58.0,
			"dof": 0.6, "focus": B(Vector3(0.0, 0.2, 0.0)), "shake": 0.05}),
		shot(2.7, B(Vector3(0.55, 0.15, 1.15)), B(Vector3(0.0, 0.3, 0.0)), 50.0, {"pos_to": B(Vector3(0.3, 0.85, 0.95)), "look_to": B(Vector3(0.0, 0.82, 0.0)), "fov_to": 42.0,
			"dof": 0.5, "focus": B(Vector3(0.0, 0.45, 0.0)), "focus_to": B(Vector3(0.0, 0.82, 0.0))}),
		shot(2.3, B(Vector3(0.14, 0.78, 0.66)), B(Vector3(0.0, 0.8, 0.0)), 36.0, {"pos_to": B(Vector3(0.05, 0.8, 0.5)), "fov_to": 31.0,
			"dof": 0.8, "focus": B(Vector3(0.0, 0.8, 0.0)), "shake": 0.02}),
	])


## The Bone Abbot: his back to us as he stands; an orbit round to his face while he turns; the crown.
static func _bone_abbot(id: String, ctx: Dictionary) -> Dictionary:
	return _boss_base(id, ctx, [
		shot(2.2, B(Vector3(0.5, 0.55, 1.2)), B(Vector3(0.0, 0.7, 0.0)), 48.0, {"pos_to": B(Vector3(0.28, 0.6, 0.92)), "fov_to": 42.0,
			"dof": 0.4, "focus": B(Vector3(0.0, 0.7, 0.0))}),
		{"len": 2.5, "path": [B(Vector3(1.0, 0.55, 0.45)), B(Vector3(0.8, 0.68, 0.85)), B(Vector3(0.35, 0.76, 0.95)), B(Vector3(0.02, 0.8, 0.85))],
			"look": B(Vector3(0.0, 0.78, 0.0)), "fov": 40.0, "fov_to": 36.0, "dof": 0.6, "focus": B(Vector3(0.0, 0.78, 0.0))},
		shot(2.3, B(Vector3(0.0, 0.88, 0.72)), B(Vector3(0.0, 0.9, 0.0)), 38.0, {"pos_to": B(Vector3(0.0, 0.9, 0.5)), "fov_to": 31.0,
			"dof": 0.8, "focus": B(Vector3(0.0, 0.9, 0.0))}),
	], {"boss_turn": true})


## The Anchoress: the whole of her from above (what she is chained to), a slow lateral along her, her face.
static func _anchoress(id: String, ctx: Dictionary) -> Dictionary:
	return _boss_base(id, ctx, [
		shot(2.6, B(Vector3(0.0, 1.6, 2.6)), B(Vector3(0.0, 0.4, 0.0)), 52.0, {"pos_to": B(Vector3(0.4, 1.05, 1.7)), "fov_to": 46.0, "look_to": B(Vector3(0.0, 0.55, 0.0)), "shake": 0.04}),
		shot(2.3, B(Vector3(-1.1, 0.55, 0.95)), B(Vector3(0.0, 0.6, 0.0)), 44.0, {"pos_to": B(Vector3(-0.6, 0.62, 0.85)), "look_to": B(Vector3(0.0, 0.72, 0.0)),
			"dof": 0.5, "focus": B(Vector3(0.0, 0.62, 0.0)), "shake": 0.06}),
		shot(2.2, B(Vector3(-0.1, 0.78, 0.62)), B(Vector3(0.0, 0.8, 0.0)), 34.0, {"pos_to": B(Vector3(0.05, 0.8, 0.48)), "fov_to": 30.0,
			"dof": 0.8, "focus": B(Vector3(0.0, 0.8, 0.0))}),
	])


## The Speaking Crown: looked up at from the floor, a half-orbit that finds the voice, the crown.
static func _crown(id: String, ctx: Dictionary) -> Dictionary:
	return _boss_base(id, ctx, [
		shot(2.2, B(Vector3(0.5, 0.02, 0.55)), B(Vector3(0.0, 0.55, 0.0)), 70.0, {"pos_to": B(Vector3(0.35, 0.05, 0.6)), "look_to": B(Vector3(0.0, 0.8, 0.0)), "fov_to": 60.0,
			"dof": 0.5, "focus": B(Vector3(0.0, 0.6, 0.0))}),
		{"len": 2.6, "path": [B(Vector3(-0.9, 0.5, 0.8)), B(Vector3(-0.2, 0.6, 1.0)), B(Vector3(0.7, 0.6, 0.85))], "look": B(Vector3(0.0, 0.62, 0.0)), "fov": 46.0, "fov_to": 40.0,
			"dof": 0.5, "focus": B(Vector3(0.0, 0.62, 0.0))},
		shot(2.2, B(Vector3(0.0, 0.92, 0.55)), B(Vector3(0.0, 0.95, 0.0)), 34.0, {"pos_to": B(Vector3(0.0, 0.96, 0.4)), "fov_to": 29.0,
			"dof": 0.8, "focus": B(Vector3(0.0, 0.95, 0.0))}),
	])


## The Ascended Warden: over the wanderer's shoulder to the dais; the crane up him; his face. Aurel's bar names him later.
static func _warden(id: String, ctx: Dictionary) -> Dictionary:
	return _boss_base(id, ctx, [
		# (1 Dec: over his left shoulder: the right one put the staff's light in the lens)
		shot(2.4, P("player", Vector3(-0.6, 1.85, -1.7), "boss"), B(Vector3(0.0, 0.6, 0.0)), 52.0, {"pos_to": P("player", Vector3(-0.45, 1.8, -1.0), "boss"), "fov_to": 46.0,
			"dof": 0.4, "focus": B(Vector3(0.0, 0.6, 0.0)), "shake": 0.04}),
		shot(2.5, B(Vector3(0.7, 0.1, 1.2)), B(Vector3(0.0, 0.3, 0.0)), 55.0, {"pos_to": B(Vector3(0.4, 0.9, 1.0)), "look_to": B(Vector3(0.0, 0.95, 0.0)), "fov_to": 45.0,
			"dof": 0.5, "focus": B(Vector3(0.0, 0.3, 0.0)), "focus_to": B(Vector3(0.0, 0.95, 0.0))}),
		shot(2.3, B(Vector3(0.1, 0.88, 0.58)), B(Vector3(0.0, 0.9, 0.0)), 34.0, {"pos_to": B(Vector3(0.0, 0.9, 0.46)), "fov_to": 28.0,
			"dof": 0.8, "focus": B(Vector3(0.0, 0.9, 0.0))}),
	])
