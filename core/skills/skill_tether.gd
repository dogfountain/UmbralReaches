extends Skill
## Rift Tether (learned at the Kindling, r28). A rift chain thrown at the foe nearest the
## crosshair: it is Marked, takes a pinch of damage and is dragged through the air to land in
## front of you. A boss is too heavy: the chain drags you to it instead. A miss costs a second.
## Ranks (UpgradeDB.live "tether"): I reach 24 m and the foe arrives staggered; II the chain forks
## to a second foe within 6 m of the first; III Reel: a foe that had Marks before the hook bursts
## them on arrival (1 per Mark, within 2.5 m). Ferryman's Hook (charm): every foe along the chain
## is Marked too (and the runtime takes 2 s off the recovery).
## Preload by path (no class_name).

const DB := preload("res://core/life/progression/upgrade_db.gd")
const Aim := preload("res://core/skills/aim.gd")
const Chain := preload("res://core/skills/tether_chain.gd")
const Drag := preload("res://core/skills/tether_drag.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const Combo := preload("res://core/skills/combo.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")

const RANGE := 18.0
const RANGE_LONG := 24.0
const CONE := 0.955            ## ~17 degrees either side of the crosshair
const FORK_R := 6.0
const REEL_R := 2.5
const HOOK_DMG := 2.0          ## (30 Nov, WAN-4: 0.5 -> 2.0, x power, through CombatState)
const HAUL_DMG := 1.5          ## the Unpaid Fare's Haul shock (was 0.5)
const LAND := 2.3              ## metres in front of you the foe lands
const MISS_CD := 1.0
const DRAG_SPEED := 22.0       ## m/s a hooked foe is hauled in

var hooked := 0                ## foes hooked by the last cast (tests)


func _init() -> void:
	id = &"tether"
	title = "Rift Tether"
	blurb = "Chain the foe nearest your aim and drag it to you. Bosses drag you to them."
	action = &"skill_step"
	cooldown = 6.0
	gloom_cost = 3.0
	color = Color("#5FE3D0")
	glyph = &"tether"               # (its pose is its own: cast_tether; the borrowed Lance pose replaced it, WAN-9, 30 Nov)


func rank() -> int:
	return int(DB.get_mod("tether", 0))


func reach() -> float:
	return (RANGE_LONG if rank() >= 1 else RANGE) + float(DB.get_mod("tether_reach", 0.0))


## A locked foe inside the chain's reach and in sight is the hook, wherever the crosshair is (the
## bolt already flies to a lock; the chain used to need the crosshair on the chest).
func _locked_in_reach(p: Player, from: Vector3) -> Node3D:
	var lk := p.targeting.lock_target()
	if lk == null or not lk.is_alive():
		return null
	var chest := Aim.chest(lk)
	var d := from.distance_to(chest)
	if d < 0.6 or d > reach() or not Aim.clear(p, from, chest):
		return null
	return lk


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var r := rank()
	var power := float(DB.get_mod("power", 1.0))
	var from := Aim.muzzle(p)
	var first := _locked_in_reach(p, from)
	if first == null:
		first = Aim.pick(p, reach(), CONE)
	hooked = 0
	if first == null:
		# a miss: the chain flies out to the crosshair and snaps back; costs only a second
		var to := from + Aim.forward(p) * reach()
		var space := p.get_world_3d().direct_space_state
		var hit_stone := {}
		if space:
			hit_stone = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS, [p.get_rid()]))
			if not hit_stone.is_empty():
				to = hit_stone.position
		var ch := Chain.throw(p, null, 0.1, to)
		if ch != null:
			ch.set("on_stone", space != null and not hit_stone.is_empty())
		TetherFx.muzzle(from, (to - from).normalized())
		StaffSfx.play("tether", from, -4.0, 1.1)
		var i := book.slots.find(self)
		(func() -> void: book.refund(i, cooldown - MISS_CD)).call_deferred()
		return true
	var targets: Array[Node3D] = [first]
	if r >= 2:
		var second := Aim.nearest(p.get_tree(), first.global_position, FORK_R, {first.get_instance_id(): true})
		if second:
			targets.append(second)
	StaffSfx.play("tether", from, -1.0)
	TetherFx.muzzle(from, (Aim.chest(first) - from).normalized())
	p.kick(0.3)
	for k in targets.size():
		_hook(p, targets[k], k, r, power, from)
	return true


func _hook(p: Player, e: Node3D, k: int, r: int, power: float, from: Vector3) -> void:
	hooked += 1
	var had := int(e.get("marks")) if e.get("marks") != null else 0
	var at := Aim.chest(e)
	if bool(DB.get_mod("hook", false)):
		_mark_line(p, from, at, e)
	e.call("add_mark", 2 if bool(DB.get_mod("chalk", false)) else 1)
	CombatState.strike(e, HOOK_DMG * power, &"umbral", p)     # from the wanderer: crits, the feed, and the foe turns on him (WAN-13, L-7)
	if not is_instance_valid(e):
		return
	StaffSfx.play("tether_hit", at, -2.0)
	TetherFx.hook(at, (from - at).normalized())
	if bool(e.get("boss")):
		if k == 0:
			_drag_self(p, e)
		return
	# r36 Unpaid Fare: Anchor pins the foe where it stands; Haul drags you to it instead
	match Reliquary.variant("coin"):
		&"anchor":
			Chain.throw(p, e, 0.15)
			_anchor(e)
			return
		&"haul":
			if k == 0:
				_drag_self(p, e)
				var pid := p.get_instance_id()
				p.get_tree().create_timer(0.45, false, true).timeout.connect(func() -> void:
					var p2 := instance_from_id(pid) as Player
					if p2 != null and p2.is_inside_tree():
						_haul_shock(p2, power))
			return
	var flat := Vector3(p.global_position.x - e.global_position.x, 0.0, p.global_position.z - e.global_position.z)
	if flat.length() < LAND + 0.4:
		Chain.throw(p, e, 0.15)
		_arrive(p, e, r, had, power)
		return
	var fwd := -flat.normalized()
	var side := fwd.cross(Vector3.UP) * (0.0 if k == 0 else (1.1 if k == 1 else -1.1))
	var land := p.global_position + fwd * LAND + side
	var space := p.get_world_3d().direct_space_state
	if space:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(land + Vector3.UP * 2.5, land + Vector3.DOWN * 4.0, Layers.WORLD | Layers.PROPS, [p.get_rid()]))
		if not hit.is_empty():
			land = (hit.position as Vector3) + Vector3.UP * 0.05
	var t := clampf(e.global_position.distance_to(land) / DRAG_SPEED, 0.18, 1.15)
	Chain.throw(p, e, t)
	Drag.start(e, land, t, func() -> void:
		if is_instance_valid(e) and is_instance_valid(p):
			_arrive(p, e, r, had, power))


## The foe has landed at your feet.
func _arrive(p: Player, e: Node3D, r: int, had: int, power: float) -> void:
	if e.has_method("is_alive") and not e.call("is_alive"):
		return
	var at := e.global_position
	TetherFx.arrive(at)
	if r >= 1 and e.has_method("stagger"):
		e.call("stagger")
	if r >= 3 and had > 0 and e.has_method("take_marks"):
		var m := int(e.call("take_marks"))
		var hurt := 0
		for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
			var o := node as Node3D
			if o == null or (o.has_method("is_alive") and not o.call("is_alive")):
				continue
			if o.global_position.distance_to(at) <= REEL_R:
				CombatState.strike(o, float(m) * power, &"umbral", p)
				hurt += 1
		TetherFx.reel(at, REEL_R)
		StaffSfx.play("nova", at, -6.0, 1.35)
		Combo.note("REEL", at + Vector3.UP * (float(e.get("hp_bar_y")) if e.get("hp_bar_y") != null else 2.0), Color(0.45, 1.0, 0.9), "%d Marks" % m)


## A boss: the chain hauls the wanderer to it, landing just short.
func _drag_self(p: Player, e: Node3D) -> void:
	Chain.throw(p, e, 0.22)
	var pid := p.get_instance_id()
	var eid := e.get_instance_id()
	p.get_tree().create_timer(0.16, false, true).timeout.connect(func() -> void:
		_haul_self(instance_from_id(pid) as Player, instance_from_id(eid) as Node3D))


## (L-8, 30 Nov) a drag across the ground through the wanderer's own pull (Grapple.haul), not a teleport; a blocked line
## gives the recovery back down to a miss's and says so, where it spent the whole cooldown on nothing.
func _haul_self(p: Player, e: Node3D) -> void:
	if p == null or e == null or not p.is_inside_tree():
		return
	var from := p.global_position
	var d := Vector3(from.x - e.global_position.x, 0.0, from.z - e.global_position.z)
	if d.length() < 3.2:
		return
	var to := e.global_position + d.normalized() * 2.8
	var space := p.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 2.0, to + Vector3.DOWN * 4.0, Layers.WORLD | Layers.PROPS, [p.get_rid()])) if space else {}
	if not hit.is_empty():
		to = (hit.position as Vector3) + Vector3.UP * 0.05
	var g := p.grapple()
	if not Aim.clear(p, from + Vector3.UP, to + Vector3.UP) or g == null or not bool(g.call("haul", e, to)):
		var book := p.skills()
		var i := book.slots.find(self) if book != null else -1
		if i >= 0:
			book.refund(i, maxf(0.0, book.cooldown_left(i) - MISS_CD))
		HitText.pop(p.global_position + Vector3.UP * 2.3, "no clear line", Color(0.75, 0.8, 0.95))
		return
	TetherFx.haul(from, to)
	StaffSfx.play("step_shock", from, -4.0, 1.2)


## Ferryman's Hook: every other foe within 1.2 m of the chain's line is Marked.
func _mark_line(p: Player, a: Vector3, b: Vector3, skip: Node3D) -> void:
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var o := node as Node3D
		if o == null or o == skip or (o.has_method("is_alive") and not o.call("is_alive")):
			continue
		var c := Aim.chest(o)
		if c.distance_to(Geometry3D.get_closest_point_to_segment(c, a, b)) < 1.2:
			o.call("add_mark", 1)
			TetherFx.mark(c)


const ANCHOR_SECS := 2.5
const HAUL_R := 2.5


## r36 Anchor: pinned where it stands for ANCHOR_SECS (the Briar's hold metas and slow_mult, so slows never
## fight), and a second Mark.
func _anchor(e: Node3D) -> void:
	var en := e as Enemy
	if en == null:
		return
	en.add_mark(1)
	Afflict.hold(en, &"anchor", int(ANCHOR_SECS * 1000.0))
	TetherFx.anchor(en.global_position, ANCHOR_SECS)


## r36 Haul: you land with a shock that throws back what stands within HAUL_R.
func _haul_shock(p: Player, power: float) -> void:
	var at := p.global_position
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var d := e.global_position - at
		d.y = 0.0
		if d.length() > HAUL_R:
			continue
		CombatState.strike(e, HAUL_DMG * power, &"umbral", p)
		if is_instance_valid(e) and e.is_alive() and not e.boss:
			e.shove((d.normalized() if d.length() > 0.1 else -p.global_basis.z) * 8.0)
	TetherFx.haul_shock(at, HAUL_R)
