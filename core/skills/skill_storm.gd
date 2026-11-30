extends Skill
## Rift Storm (learned at the Kindling). The staff throws a lance of lightning into the foe nearest the aim (16 m);
## it leaps on to the nearest foe it has not struck, and the next: three links, each a little weaker, each a blow and
## a Mark. With nothing in reach the bolt still goes, into the ground where you aim. Built like a stormcaller's
## chain lightning: a white-hot beam with jagged arcs wrapped round it, a flash and sparks on every body, the air
## cracking at each link a beat after the last.
## Ranks (UpgradeDB "storm"): I Forked Sky: four links, leaping 9 m (was 7); II Overcharge: every link Marks twice;
## III Thunderhead: the last foe struck bursts, a blow to all within 3 m.
## Preload by path (no class_name).
const DB := preload("res://core/life/progression/upgrade_db.gd")
const Aim := preload("res://core/skills/aim.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const CastFx := preload("res://core/vfx/cast_fx.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

const RANGE := 16.0
const LINK := 7.0
const LINK_WIDE := 9.0
## (30 Nov, WAN-4: 0.8 -> 3.0) a cast was about 2 damage in all against the held bolt's 22-33 in its 7 s; now the three
## links are 3.0 / 2.55 / 2.2 (about 1.6 s of a cold bolt on the first foe alone, 7.7 over a pack), x power, a gaunt's
## life from one link at tier 0 with a little power
const DMG := 3.0
const BURST_DMG := 1.5           ## Thunderhead: each foe round the last one struck (was 0.6, from nobody)
const FALLOFF := 0.85            ## each leap strikes this much softer
const LEAP_GAP := 0.07           ## seconds between links: the chain reads as a run, not one flash
const BURST_R := 3.0
const ARC := Color(1.5, 1.8, 3.6)
const ARC_HOT := Color(3.0, 3.3, 3.9)

var struck := 0                  ## foes the last cast struck (tests)


func _init() -> void:
	id = &"storm"
	title = "Rift Storm"
	blurb = "Lightning from the staff that leaps from foe to foe."
	action = &"skill_ward"
	cooldown = 7.0
	gloom_cost = 0.0
	color = Color("#9FB4FF")
	glyph = &"storm"
	school = &"umbral"              # (its pose is its own id: the clip spec's "storm", WAN-9, 30 Nov; it borrowed the bolt's)


func rank() -> int:
	return int(DB.get_mod("storm", 0))


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var r := rank()
	var power := float(DB.get_mod("power", 1.0))
	var from := Aim.muzzle(p)
	var first := Aim.pick(p, RANGE, 0.8)
	struck = 0
	CastFx.muzzle(from, Aim.forward(p), ARC, true)
	StormFx.gather(from, p.global_position)
	StaffSfx.play("lance_fire", from, -3.0, 1.6)
	p.kick(0.3)
	if first == null:
		var ground := Aim.ground_at_aim(p, RANGE)
		_bolt(from, ground + Vector3.UP * 0.05)
		StormFx.strike(from, ground + Vector3.UP * 0.05, 0.8)
		return true
	var links := 4 if r >= 1 else 3
	var reach := LINK_WIDE if r >= 1 else LINK
	var chain: Array[Node3D] = [first]
	var skip := {first.get_instance_id(): true}
	while chain.size() < links:
		var nxt := Aim.nearest(p.get_tree(), chain[chain.size() - 1].global_position, reach, skip)
		if nxt == null:
			break
		skip[nxt.get_instance_id()] = true
		chain.append(nxt)
	var tree := p.get_tree()
	var pid := p.get_instance_id()
	for k in chain.size():
		var e := chain[k]
		var eid := e.get_instance_id()
		var a := from if k == 0 else Aim.chest(chain[k - 1])
		var dmg := DMG * power * pow(FALLOFF, float(k))
		var last := k == chain.size() - 1
		var strike := func() -> void:
			var en := instance_from_id(eid) as Enemy
			if en == null or not is_instance_valid(en):
				return
			var b := Aim.chest(en)
			_bolt(a, b)
			StormFx.strike(a, b, pow(FALLOFF, float(k)))
			StaffSfx.play("bolt_hit", b, -4.0, 1.3 + 0.1 * float(k))
			CombatState.strike(en, dmg, &"umbral", instance_from_id(pid) as Node)     # crits, Sundered, the feed (WAN-13)
			struck += 1
			if not is_instance_valid(en):
				return
			en.add_mark(2 if r >= 2 else 1)
			if last and r >= 3:
				# a beat after the last strike, so the chain reads before the burst
				var hid := en.get_instance_id()
				tree.create_timer(0.15, false, true).timeout.connect(func() -> void:
					var h := instance_from_id(hid) as Enemy
					if h != null and is_instance_valid(h):
						_thunderhead(tree, h, power, instance_from_id(pid) as Node))
		if k == 0:
			strike.call()
		else:
			tree.create_timer(LEAP_GAP * float(k), false, true).timeout.connect(strike)
	return true


## One lightning stroke from a to b: forked, flickering arcs (CastFx.lightning).
func _bolt(a: Vector3, b: Vector3) -> void:
	CastFx.lightning(a, b, ARC, 0.26, 4, 3)


## Rank III: the last foe struck bursts.
func _thunderhead(tree: SceneTree, e: Node3D, power: float, by: Node) -> void:
	var at := e.global_position + Vector3.UP * 0.9
	StormFx.thunderhead(at, BURST_R)
	for k in 5:
		var out := Vector3(cos(TAU * float(k) / 5.0), randf_range(-0.2, 0.6), sin(TAU * float(k) / 5.0)).normalized()
		CastFx.lightning(at, at + out * BURST_R * randf_range(0.7, 1.0), ARC, 0.18, 2, 1)
	for node in FoeIndex.around(tree, e.global_position, BURST_R + 1.0):
		var o := node as Enemy
		if o == null or o == e or not o.is_alive():
			continue
		if o.global_position.distance_to(e.global_position) <= BURST_R:
			CombatState.strike(o, BURST_DMG * power, &"umbral", by)     # from the wanderer: the foe turns on him (L-7)
			CastFx.lightning(at, Aim.chest(o), ARC, 0.2, 3, 1)
