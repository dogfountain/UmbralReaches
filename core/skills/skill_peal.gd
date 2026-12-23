extends Skill
## The Founder's Peal (r36 Act II; Brannoc teaches it when the peal is answered). The bell in you is
## struck: a stroke goes out in a cone before you. Every foe in it takes a blow and a Mark and is
## staggered (the great ones are not: they take it harder at rank III); enemy spit in it is knocked
## out of the air. Ranks (UpgradeDB "peal"): I a wider, longer cone; II Resonance: a Marked foe takes
## a second Mark and 0.5 more per Mark it carried; III Great Bell: double on bosses, and a slow.
## The Last Mark (the Bell-Hewer's relic) changes it (Reliquary "mason"):
##   toll      one great stroke in a narrow cone: twice the damage, staggers twice
##   carillon  three quick rings all round you, each a light blow and a Mark (four with the Echo Bell)
## Both keep what rank I and the reach gear give: a wider Toll, wider rings.
## Preload by path (no class_name).
const DB := preload("res://core/life/progression/upgrade_db.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const Aim := preload("res://core/skills/aim.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

const REACH := 9.0
const REACH_WIDE := 11.0
const HALF := 37.5               ## degrees either side (75 in all)
const HALF_WIDE := 55.0
const HALF_TOLL := 22.0
const HALF_TOLL_WIDE := 30.0
## (30 Nov, WAN-4: 1.0 -> 2.5, the carillon 0.45 -> 1.1; x power) a stroke was 1 a foe every 9 s
const DMG := 2.5
const CAR_R := 6.0               ## the carillon's rings, all round
const CAR_R_WIDE := 7.5
const CAR_DMG := 1.1
const CAR_GAP := 0.22
const GOLD := Color(3.2, 2.4, 1.1)

var struck := 0                  ## foes the last stroke struck (tests)


func _init() -> void:
	id = &"peal"
	title = "Founder's Peal"
	blurb = "Strike the bell in you: a cone of sound that staggers and Marks."
	action = &"skill_ward"
	cooldown = 9.0
	gloom_cost = 0.0
	color = Color("#E8C27A")
	glyph = &"peal"
	school = &"light"               # (its pose is its own id: the clip spec's "peal", WAN-9, 30 Nov; it borrowed the Nova's)


func rank() -> int:
	return int(DB.get_mod("peal", 0))


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var r := rank()
	var power := float(DB.get_mod("power", 1.0))
	var v := Reliquary.variant("mason")
	if v == &"carillon":
		_carillon(p, r, power)
		return true
	var reach := (REACH_WIDE if r >= 1 else REACH) + float(DB.get_mod("peal_reach", 0.0))
	var half := (HALF_TOLL_WIDE if r >= 1 else HALF_TOLL) if v == &"toll" else (HALF_WIDE if r >= 1 else HALF)
	var mult := 2.0 if v == &"toll" else 1.0
	var fwd := Aim.forward(p)
	var from := p.global_position
	struck = _stroke(p, from, fwd, reach, half, DMG * mult * power, r, 2 if v == &"toll" else 1)
	_stroke_fx(from, fwd, reach, half)
	# r36 gear trait: the stroke rings again half a second on, at half strength, from where it began
	if bool(DB.get_mod("peal_echo", false)):
		var pid := p.get_instance_id()
		p.get_tree().create_timer(0.5, false, true).timeout.connect(func() -> void:
			var p2 := instance_from_id(pid) as Player
			if p2 != null and p2.is_inside_tree():
				struck += _stroke(p2, from, fwd, reach, half, DMG * mult * power * 0.5, r, 0)
				_stroke_fx(from, fwd, reach, half))           # drawn where it is struck (L-2, 30 Nov: it was drawn where he stood now)
	p.kick(0.35)
	return true


## One stroke: every live foe within `reach` and `half` degrees of `fwd` (flat). Returns the count.
func _stroke(p: Player, from: Vector3, fwd: Vector3, reach: float, half: float, dmg: float, r: int, staggers: int) -> int:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var cosv := cos(deg_to_rad(half))
	var n := 0
	var space := p.get_world_3d().direct_space_state
	for node in FoeIndex.around(p.get_tree(), from, reach + 1.5):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - from
		if absf(d.y) > 3.5:
			continue
		d.y = 0.0
		var dist := d.length()
		if dist > reach or (dist > 0.5 and d.normalized().dot(f) < cosv):
			continue
		if not line_clear(space, from + Vector3.UP * 1.1, e):
			continue                          # a bell does not ring through a wall
		var had := e.marks
		var hit := dmg + (0.5 * float(had) * Skill.spell_power() if r >= 2 else 0.0)
		if e.boss and r >= 3:
			hit *= 2.0
		CombatState.strike(e, hit, &"light", p)         # crits, Sundered, the damage feed (WAN-13, 30 Nov)
		if not is_instance_valid(e) or not e.is_alive():
			n += 1
			continue
		e.add_mark(2 if r >= 2 and had > 0 else 1)
		if not e.boss:
			if staggers > 0:
				e.stagger(0.6 * float(staggers - 1))   # the toll's second stagger is a longer reel, not a second "broken"
		if r >= 3:
			Afflict.slow(e, 0.5, 2.0)
		n += 1
	# spit in the cone is knocked out of the air
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY_SHOT):
		var s := node as Node3D
		if s == null or not s.has_method("pop"):
			continue
		var ds := s.global_position - from
		ds.y = 0.0
		if ds.length() <= reach and (ds.length() < 0.5 or ds.normalized().dot(f) >= cosv):
			s.call("pop")
	return n


func _stroke_fx(from: Vector3, fwd: Vector3, reach: float, half: float) -> void:
	var at := from + Vector3.UP * 1.1
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	PealFx.stroke(at, f, reach, half)
	StaffSfx.play("nova", at, -3.0, 0.62)


## The Carillon: three quick rings all round, a light blow and a Mark each; the Echo Bell rings a fourth at half strength.
## Every ring is drawn as far as it strikes.
func _carillon(p: Player, r: int, power: float) -> void:
	struck = 0
	var pid := p.get_instance_id()
	var far := (CAR_R_WIDE if r >= 1 else CAR_R) + 0.5 * float(DB.get_mod("peal_reach", 0.0))      # (half: it goes all round)
	for k in 4 if bool(DB.get_mod("peal_echo", false)) else 3:
		var ring := k                       # this ring's own index, kept for its timer
		p.get_tree().create_timer(CAR_GAP * float(ring), false, true).timeout.connect(func() -> void:
			var p2 := instance_from_id(pid) as Player
			if p2 == null or not p2.is_inside_tree():
				return
			struck += _stroke(p2, p2.global_position, Vector3.FORWARD, far, 180.0, CAR_DMG * power * (1.0 if ring < 3 else 0.5), r, 0)
			PealFx.carillon(p2.global_position, far, ring)
			StaffSfx.play("nova", p2.global_position, -6.0, 0.9 + 0.12 * float(ring)))
