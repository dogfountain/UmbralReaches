extends SkillNova
## Umbral Nova with the Kindling's ranks (progression system).
##   I   Wider Ring: 7.2 m, and an ECHO ring follows 0.5 s later (0.5 damage, another shove).
##   II  Short Wick: recovers in 5.5 s (the runtime sets cooldown); every detonated Mark sends a mote
##       home to you (it mends 2 Wounds).
##   III Undertow: what the ring catches past 2.5 m is dragged in instead of thrown out.
## The ring: SkillNova.RING_DMG and MARK_DMG a Mark, as the stock Nova (30 Nov, WAN-4: the tuned one kept the old 1 + 1, so
## buying anything made Nova weaker than the stock spell's 2 + 1.5). Oath of the Tally: +0.5 a Mark on top. Rites: Deep Reliquary (wider Implosion, longer Wake) and
## The Count (each detonated Mark takes 0.6 s off the recovery, COUNT_MAX a cast). A frozen foe SHATTERs (x2); three
## or more Marks at once is a DETONATION.

const CombatState := preload("res://core/skills/combat_state.gd")
const DB := preload("res://core/life/progression/upgrade_db.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const UNDERTOW_MIN := 2.5
const ECHO_DELAY := 0.5
const ECHO_DMG := 0.5
const MOTE_GLOOM := 2.0        ## Wounds a mote mends (the name is older than the Wounds)
const TALLY_MARK := 0.5
## The Count with the Tally: seven Marks gave back the whole recovery, and a camp was one button until it was empty.
const COUNT_CUT := 0.6
const COUNT_MAX := 5
const LEAST := 1.5             ## and the Nova is never ready sooner than this after a cast

var bursts_later := false      ## this cast is an Implosion: its Resonant burst goes with the ring, not the press (SkillBook._spend)


func min_recovery(_book: SkillBook) -> float:
	return LEAST


func cast(book: SkillBook, charge: float) -> bool:
	bursts_later = Travel.relics.get("bone", &"") == &"implosion"
	return super.cast(book, charge)


func radius() -> float:
	return 7.2 if int(DB.get_mod("nova", 0)) >= 1 else RADIUS


func _implode(p: Player) -> void:
	var pull_r := 13.0 if bool(DB.get_mod("deep", false)) else PULL_R
	var feet := p.global_position
	var space := Phys.space(p)
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := feet - e.global_position
		if absf(d.y) > V_REACH:
			continue                          # a floor above or below: the ring does not pass stone
		d.y = 0.0
		var dist := d.length()
		if dist > pull_r or dist < 0.3 or not line_clear(space, feet + Vector3.UP * 1.1, e):
			continue                          # nor a wall
		e.add_mark(1)
		e.shove(d / dist * PULL * clampf(dist / pull_r + 0.35, 0.0, 1.0) * (pull_r / PULL_R))
	SpellFx.implosion(feet, pull_r)
	p.kick(0.4)
	# what this cast spent goes off with the ring: the SkillBook takes it back the moment the cast returns
	var book := p.skills()
	var boost := book.cast_power if book else 1.0
	var spent := book.cast_spent if book else 0
	var surged := book.cast_surged if book else false
	var pid := p.get_instance_id()
	p.get_tree().create_timer(0.35, false, true).timeout.connect(func() -> void:
		var p2 := instance_from_id(pid) as Player
		if p2 != null and p2.is_inside_tree():
			_detonate(p2, boost)
			if p2.combat() != null:
				p2.combat().nova_burst(radius(), spent, surged))


func _wake(p: Player) -> void:
	var deep := bool(DB.get_mod("deep", false))
	var w := NovaWake.new()
	p.get_parent().add_child(w)
	w.global_position = p.global_position
	w.setup(radius() * (1.2 if deep else 1.0), 5.0 if deep else WAKE_TIME)


## `boost`: the Resonance and Surge multiplier an Implosion was cast with (0: read it from the cast that is running).
func _detonate(p: Player, boost := 0.0) -> void:
	var r := radius()
	var book := p.skills()
	var power := float(DB.get_mod("power", 1.0)) * (boost if boost > 0.0 else (book.cast_power if book else 1.0))
	var per := MARK_DMG + (TALLY_MARK if bool(DB.get_mod("tally", false)) else 0.0) + float(DB.get_mod("mark_dmg", 0.0))
	var undertow := int(DB.get_mod("nova", 0)) >= 3
	var at := p.global_position + Vector3.UP * 0.9
	var eye := p.global_position + Vector3.UP * 1.1
	var space := Phys.space(p)
	var tree := p.get_tree()
	var r2 := r * r
	var detonated: Array = []
	Breakables.strike(p, at, r * 0.7, 7.0)
	var marks_total := 0
	for node in tree.get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - p.global_position
		if absf(d.y) > V_REACH:
			continue
		d.y = 0.0
		if d.length_squared() > r2 or not line_clear(space, eye, e):
			continue                          # the ring does not pass stone
		var dist := d.length()
		var away := d / dist if dist > 0.05 else -p.global_basis.z
		var marks := e.take_marks()
		marks_total += marks
		if marks > 0:
			detonated.append(e)
			if int(DB.get_mod("nova", 0)) >= 2:
				_motes(p, e, marks)
		var ring := (RING_DMG + float(marks) * per) * power * Afflict.shatter(e)
		if book != null and book.combat != null:
			book.combat.deal(e, ring, &"umbral", p)
		else:
			CombatState.strike(e, ring, &"umbral", p)     # (WAN-13: a bare take_hit had no crit, no Sundered, no damage event)
		if undertow and dist > UNDERTOW_MIN:
			e.shove(-away * minf(SHOVE * 1.1, (dist - 1.6) * 3.2))
			RealFx.strand(e.global_position + Vector3.UP * 0.9, at, Color(1.4, 0.6, 3.0), 0.3)
		else:
			e.shove(away * SHOVE * (1.0 - dist / r * 0.5))
	for node in tree.get_nodes_in_group(Groups.SHADE):
		var s := node as Node3D
		if s and s.global_position.distance_squared_to(at) <= r2 * 1.4 and s.has_method("take_hit"):
			s.take_hit(1.0, p)
	for node in tree.get_nodes_in_group(Groups.ENEMY_SHOT):
		var shot := node as Node3D
		if shot and shot.global_position.distance_squared_to(at) <= r2 * 1.6 and shot.has_method("pop"):
			shot.pop()
	p.nova_fx(r, detonated)
	if undertow:
		SpellFx.implosion(p.global_position, r)
	p.kick(1.0)
	if marks_total >= 3:
		Combo.note("DETONATION", p.global_position + Vector3.UP * 2.6, Color(0.85, 0.55, 1.0), "%d Marks" % marks_total)
	if int(DB.get_mod("nova", 0)) >= 1:
		var pid := p.get_instance_id()
		p.get_tree().create_timer(ECHO_DELAY, false, true).timeout.connect(func() -> void:
			var p2 := instance_from_id(pid) as Player
			if p2 != null and p2.is_inside_tree():
				_echo(p2, r, undertow, power))
	if marks_total > 0 and bool(DB.get_mod("count", false)):
		_count_refund.call_deferred(p, marks_total)


## Wider Ring: a second, fainter ring half a second after the first.
func _echo(p: Player, r: float, undertow: bool, power: float) -> void:
	var feet := p.global_position
	var space := Phys.space(p)
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - feet
		if absf(d.y) > V_REACH:
			continue
		d.y = 0.0
		var dist := d.length()
		if dist > r or not line_clear(space, feet + Vector3.UP * 1.1, e):
			continue
		var away := d / dist if dist > 0.05 else -p.global_basis.z
		CombatState.strike(e, ECHO_DMG * power, &"umbral", p)
		e.shove((-away if undertow and dist > UNDERTOW_MIN else away) * SHOVE * 0.55)
	RealFx.wave(feet, r, Color(1.6, 0.8, 3.4), 0.5)                                     # the Echo: the Nova's ring again, thinner
	RealFx.shock(feet + Vector3.UP * 0.1, Vector3.UP, &"umbral", r * 1.05, 0.4, 0.05)
	StaffSfx.play("echo", feet + Vector3.UP, -2.0)


## Short Wick: each detonated Mark streams home as a mote and takes MOTE_GLOOM off you.
func _motes(p: Player, e: Enemy, marks: int) -> void:
	var from := e.global_position + Vector3.UP * (e.hp_bar_y * 0.6)
	for k in marks:
		var delay := 0.12 + 0.08 * float(k)
		var pid := p.get_instance_id()
		p.get_tree().create_timer(delay, false, true).timeout.connect(func() -> void:
			var p2 := instance_from_id(pid) as Player
			if p2 == null:
				return
			var to := p2.global_position + Vector3.UP * 1.2
			RealFx.strand(from, to, Color(1.2, 1.4, 3.2), 0.3)
			RealFx.burst(to, Color(1.4, 1.5, 3.4), {"count": 8, "life": 0.3, "speed": Vector2(0.5, 1.5), "size": 0.035, "gravity": 0.5, "radius": 0.25})
			StaffSfx.play("mote", to, -6.0, 1.0 + 0.08 * float(k))
			p2.mend(MOTE_GLOOM))                       # r35: a mote mends Wounds


## The Count: after try_cast has set the cooldown, take COUNT_CUT s per detonated Mark off it.
func _count_refund(p: Player, marks: int) -> void:
	if not is_instance_valid(p):
		return
	var book := p.skills()
	var i := book.slots.find(self) if book else -1
	if i < 0:
		return
	var left := book.cooldown_left(i)
	book.refund(i, COUNT_CUT * float(mini(marks, COUNT_MAX)))      # (no further than LEAST: min_recovery)
	HitText.pop(p.global_position + Vector3.UP * 2.4, "-%.1fs" % (left - book.cooldown_left(i)), Color(0.95, 0.85, 0.55))
