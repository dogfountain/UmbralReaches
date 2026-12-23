class_name SkillNova
extends Skill
## Umbral Nova: point-blank ring. RING_DMG plus MARK_DMG per Umbral Mark consumed, hard knockback, breaks a Shade apart
## for a moment (shade.gd: only light ends it) and pops enemy spit in range. The panic button and the payoff for marking.
## (30 Nov, WAN-4: 1 + 1 a Mark -> 2 + 1.5 a Mark, x power, through CombatState: three Marked foes took 2 each from a
## 7 s spell with a Gloom cost while a held bolt dealt 22 to 33 in the same 7 s. The tuned Nova of the Kindling,
## core/life/progression/skills/nova.gd, is asked to read these two constants too.)
## Look (the real-FX redesign, 24 Nov): element UMBRAL, built by core/vfx/real/skills/nova_fx.gd (the burst, the Implosion pull, the
## pop on each detonated foe). Radius, damage and timing are this file's, unchanged.

const Breakables := preload("res://core/world/reactive/breakables.gd")
const ELEMENT := RealPalette.UMBRAL

const RADIUS := 6.0
const RING_DMG := 2.0         ## every foe in the ring
const MARK_DMG := 1.5         ## and this per Mark it carried
const Afflict := preload("res://core/skills/afflict.gd")
const Combo := preload("res://core/skills/combo.gd")
const CombatFeed := preload("res://core/skills/combat_state.gd")   # (not "CombatState": the Kindling's nova.gd declares that name)
const SHOVE := 10.0
const V_REACH := 3.0          ## metres above or below the wanderer the ring still reaches (stairs yes, floors no)


func _init() -> void:
	id = &"nova"
	title = "Umbral Nova"
	blurb = "Ring blast. +1.5 damage per Mark consumed. Pops spit; breaks a Shade apart for a moment."
	action = &"skill_nova"
	cooldown = 7.0
	gloom_cost = 6.0
	color = Color("#C04DFF")
	glyph = &"nova"


const PULL_R := 9.5
const PULL := 11.0
const WAKE_TIME := 3.0


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	match Travel.relics.get("bone", &""):
		&"implosion":
			_implode(p)
		&"wake":
			_detonate(p)
			_wake(p)
		_:
			_detonate(p)
	return true


## Bone Reliquary · Implosion: drag and mark everything in PULL_R, detonate 0.35 s later.
func _implode(p: Player) -> void:
	var feet := p.global_position
	var space := p.get_world_3d().direct_space_state
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := feet - e.global_position
		if absf(d.y) > V_REACH:
			continue                          # a floor above or below: the ring does not pass stone
		d.y = 0.0
		var dist := d.length()
		if dist > PULL_R or dist < 0.3:
			continue
		if not line_clear(space, feet + Vector3.UP * 1.1, e):
			continue                          # nor a wall
		e.add_mark(1)
		e.shove(d / dist * PULL * clampf(dist / PULL_R + 0.35, 0.0, 1.0))
	SpellFx.implosion(feet, PULL_R)
	p.kick(0.4)
	var pid := p.get_instance_id()
	p.get_tree().create_timer(0.35, false, true).timeout.connect(func() -> void:
		var p2 := instance_from_id(pid) as Player
		if p2 != null and p2.is_inside_tree():
			_detonate(p2))


## Bone Reliquary · Wake: a violet field for WAKE_TIME that Marks whatever stands in it, 1/s.
func _wake(p: Player) -> void:
	var w := NovaWake.new()
	p.get_parent().add_child(w)
	w.global_position = p.global_position
	w.setup(RADIUS, WAKE_TIME)


func _detonate(p: Player) -> void:
	var at := p.global_position + Vector3.UP * 0.9
	var tree := p.get_tree()
	var r2 := RADIUS * RADIUS
	var detonated: Array = []
	var marks_total := 0
	var space := p.get_world_3d().direct_space_state
	for node in tree.get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - p.global_position
		if absf(d.y) > V_REACH:
			continue
		d.y = 0.0
		if d.length_squared() > r2:
			continue
		if not line_clear(space, p.global_position + Vector3.UP * 1.1, e):
			continue                          # the ring does not pass stone
		var dist := d.length()
		var away := d / dist if dist > 0.05 else -p.global_basis.z
		var marks := e.take_marks()
		if marks > 0:
			detonated.append(e)
		marks_total += marks
		CombatFeed.strike(e, (RING_DMG + MARK_DMG * float(marks)) * spell_power() * Afflict.shatter(e), &"umbral", p)
		e.shove(away * SHOVE * (1.0 - dist / RADIUS * 0.5))
	for node in tree.get_nodes_in_group(Groups.SHADE):
		var s := node as Node3D
		if s and s.global_position.distance_squared_to(at) <= r2 * 1.4 and s.has_method("take_hit"):
			s.take_hit(1.0, p)
	for node in tree.get_nodes_in_group(Groups.ENEMY_SHOT):
		var shot := node as Node3D
		if shot and shot.global_position.distance_squared_to(at) <= r2 * 1.6 and shot.has_method("pop"):
			shot.pop()
	Breakables.strike(p, at, RADIUS * 0.7, 7.0)
	p.nova_fx(RADIUS, detonated)
	p.kick(1.0)
	if marks_total >= 3:
		Combo.note("DETONATION", p.global_position + Vector3.UP * 2.6, Color(0.85, 0.55, 1.0), "%d Marks" % marks_total)
