extends Skill
## Bound Shade (learned at the Kindling, r28): bind a shade that circles you for 14 s and looses
## darts at the foe nearest your aim (bound_shade.gd). Ranks (UpgradeDB.live "familiar"):
## I Keen Eyes (a dart every 0.75 s, curving home); II Twin Shades (two); III Last Breath (it
## dives and detonates the Marks around it when its time runs out). The Sexton's Wisp-Jar (charm)
## adds 6 s and makes darts burst on Marked foes. Casting again releases the old ones (at rank III they dive).
## Preload by path (no class_name).

const DB := preload("res://core/life/progression/upgrade_db.gd")
const Shade := preload("res://core/skills/bound_shade.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")

const LIFE := 14.0

var bound: Array = []          ## the shades from the last cast


func _init() -> void:
	id = &"familiar"
	title = "Bound Shade"
	blurb = "Bind a shade that circles you and darts at your foes, Marking them."
	action = &"skill_ward"
	cooldown = 22.0
	gloom_cost = 8.0
	color = Color("#C9B8FF")
	glyph = &"familiar"
	cast_time = 1.0             # r33: a rooted cast (moving cancels it). Its pose is its own (cast_familiar; WAN-9, 30 Nov)


## The Passing Rope's pair, kept level with the plain spell at every rank (dart damage a cast against it): a Swarm x1.5 with
## one shade bound and even with Twin Shades (it was a third under), a Vigil x1.3 for staying where it is left (it was x2).
const SWARM_POWER := 0.6
const SWARM_LIFE := 12.0
const VIGIL_LIFE := 6.0
const VIGIL_RATE := 0.7         ## its dart interval, scaled
const VIGIL_POWER := 0.65


func rank() -> int:
	return int(DB.get_mod("familiar", 0))


func active(_book: SkillBook) -> float:
	var best := 0.0
	for s: Variant in bound:
		if is_instance_valid(s) and not bool((s as Node).get("_gone")):
			best = maxf(best, float((s as Node).call("remaining")))
	return best


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var host := p.get_tree().current_scene
	if host == null:
		return false
	for s: Variant in bound:
		if is_instance_valid(s) and s is Shade and not (s as Shade)._gone:
			if (s as Shade).last_breath:
				(s as Shade)._dive()                # bound again on time, it still gives its Last Breath
			else:
				(s as Shade)._fade()
	bound.clear()
	var r := rank()
	var jar := bool(DB.get_mod("jar", false))
	var n := 2 if r >= 2 else 1
	# r36 The Passing Rope: Swarm binds weaker shades, three or (Twin Shades) four; Vigil leaves its own on watch where you stand
	var v := Reliquary.variant("rope")
	var anchor: Node3D = null
	if v == &"swarm":
		n += 2
	elif v == &"vigil":
		anchor = Node3D.new()
		anchor.name = "ShadeVigil"
		anchor.position = p.global_position
		host.add_child(anchor)
	var life := (SWARM_LIFE if v == &"swarm" else LIFE + (VIGIL_LIFE if v == &"vigil" else 0.0)) + (6.0 if jar else 0.0) + float(DB.get_mod("shade_life", 0.0))
	for k in n:
		var s := Shade.new()
		s.owner_p = p
		s.life = life
		s.rate = 0.75 if r >= 1 else 1.1
		s.seek = r >= 1
		s.last_breath = r >= 3
		s.jar = jar
		s.marks = 2 if bool(DB.get_mod("chalk", false)) else 1
		s.power = float(DB.get_mod("power", 1.0))
		s.phase = TAU * float(k) / float(n)
		if v == &"swarm":
			s.power *= SWARM_POWER
		elif v == &"vigil":
			s.owner_p = anchor
			s.power *= VIGIL_POWER
			s.rate *= VIGIL_RATE
		s.set("_cd", 0.5 + 0.35 * float(k))          # twins loose on alternate beats
		host.add_child(s)
		bound.append(s)
		FamiliarFx.dress(s, k)
		s.tree_exiting.connect(func() -> void:
			if is_instance_valid(s) and s._gone:         # going on purpose (not a scene teardown)
				FamiliarFx.despawn(s.global_position))
	if anchor != null:
		anchor.get_tree().create_timer(life + 2.0, false, true).timeout.connect(func() -> void:     # after its shades: one whose anchor went first only faded
			if is_instance_valid(anchor):
				anchor.queue_free())
	var at := p.global_position + Vector3.UP * 1.6
	FamiliarFx.summon(p.global_position, at)
	StaffSfx.play("familiar", at, -2.0)
	return true
