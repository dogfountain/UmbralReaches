extends Node
## Afflictions on enemies (skills, r28):
##   burn   ember damage every TICK for a while (Cinder Core bolts, Kindled Rift, a Maelstrom)
##   chill  rime: slows by CHILL_SLOW for CHILL_TIME; the third chill inside that freezes the foe in
##          place for FREEZE_TIME (Rime Core): its tell or charge is broken and it does nothing until it
##          thaws. A frozen foe takes double from the Lance and the Nova (shatter(), the SHATTER combo)
##          and thaws. The great ones only slow; for the rest the ice takes less well each time (_freeze_at).
## Enemies carry no extra script: one manager node per scene ("Afflictions", made on first use)
## keeps a record per afflicted enemy and ticks them at 10 Hz. Speed changes share the Briar
## metas (`briar_until`, `anchor_until`) so the Thorn Heart's roots and the rime never fight.
## (14 Dec: audit 7, 14) a slow is the foe's `slow_mult` (Enemy: read at move time), never a rewrite of walk_speed
## from a base cached forever; the clocks are game seconds (now(): slowed and paused with the world), not the wall's.
## Load by path (no class_name): const Afflict := preload("res://core/skills/afflict.gd")

const DB := preload("res://core/life/progression/upgrade_db.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const Combo := preload("res://core/skills/combo.gd")
const Hints := preload("res://ui/hints.gd")
const CombatState := preload("res://core/skills/combat_state.gd")

const TICK := 0.5
const BURN_DMG := 0.3
const CHILL_SLOW := 0.7
const CHILL_TIME := 2.0
const FREEZE_TIME := 2.0         ## (1.2 was gone before a full Lance, 0.9 s to charge and 0.3 s in the air, could reach the ice it was told to break)
const FREEZE_AT := 3
const NUMB := 8.0                ## seconds after a freeze in which the next takes twice the chills of the last
const NUMB_NAMED := 12.0         ## and in which a named foe (elite, rare) does not freeze again at all
const EMBER := Color(2.8, 1.0, 0.3)
const RIME := Color(1.4, 2.4, 3.4)

static var _inst: Node
static var _ice_mesh: ArrayMesh
static var _ice_mat: StandardMaterial3D

var _rec := {}            ## enemy instance id -> record
var _step := 0.0


## The record kept for `e` ({} when none). Read only: never makes the manager or a record (the plate's row of
## afflictions reads it, EnemyStatus.list).
static func record_of(e: Node) -> Dictionary:
	if e == null or _inst == null or not is_instance_valid(_inst):
		return {}
	var mgr: Variant = _inst
	var r: Variant = (mgr._rec as Dictionary).get(e.get_instance_id(), {})
	return r if r is Dictionary else {}


static func _mgr() -> Node:
	if _inst != null and is_instance_valid(_inst) and _inst.is_inside_tree():
		return _inst
	var host := Vfx.host()
	if host == null:
		return null
	var m: Node = new()
	m.name = "Afflictions"
	host.add_child(m)
	_inst = m
	return m


static func _rec_of(e: Node) -> Dictionary:
	var m := _mgr()
	if m == null or e == null or not is_instance_valid(e):
		return {}
	var recs: Dictionary = m.get("_rec")
	var id := e.get_instance_id()
	if not recs.has(id):
		recs[id] = {"e": e, "burn": 0.0, "burn_dmg": BURN_DMG, "burn_tick": TICK, "burn_n": 0,
			"chill": 0.0, "stacks": 0, "frozen": 0.0, "fx_burn": null, "fx_chill": null, "ice": null,
			"slow": 0.0, "slow_f": 1.0, "mist": 0.0, "numb": 0.0, "froze": 0}
		m.set_physics_process(true)
	return recs[id]


## Set `e` burning for `secs` (refreshes; the stronger tick wins).
static func burn(e: Node, secs := 2.0, dmg := BURN_DMG) -> void:
	if not _alive(e):
		return
	var r := _rec_of(e)
	if r.is_empty():
		return
	var fresh := float(r.burn) <= 0.0
	r.burn = maxf(float(r.burn), secs)
	r.burn_dmg = maxf(float(r.burn_dmg) if not fresh else 0.0, dmg)
	if fresh:
		r.burn_tick = TICK * 0.5
		AfflictFx.burn_start(_chest(e), e as Node3D)               # pooled real-FX plays, re-issued by the tick (no emitter per foe)


## A plain slow (an Umbral Well's drag): speed x `factor` for `secs` (the stronger one wins).
static func slow(e: Node, factor: float, secs: float) -> void:
	if not _alive(e):
		return
	var r := _rec_of(e)
	if r.is_empty():
		return
	r.slow_f = minf(float(r.slow_f), factor) if float(r.slow) > 0.0 else factor
	r.slow = maxf(float(r.slow), secs)
	(_mgr() as Node).call("_apply_speed", r)


## One chill: slows; the FREEZE_AT-th inside the window freezes in place.
static func chill(e: Node, secs := CHILL_TIME) -> void:
	if not _alive(e):
		return
	var r := _rec_of(e)
	if r.is_empty():
		return
	var en := e as Node3D
	if float(r.frozen) > 0.0:
		return
	var at := _freeze_at(e, r)
	r.stacks = mini(int(r.stacks) + 1 if float(r.chill) > 0.0 else 1, maxi(at, FREEZE_AT))
	r.chill = secs
	AfflictFx.chill(en.global_position, int(r.stacks), secs)       # a frost crust that grows with each stack, mist at the feet
	if at > 0 and int(r.stacks) >= at:
		_freeze(r)
	(_mgr() as Node).call("_apply_speed", r)


## The chills that freeze `e` now, 0 when none will. (Every third bolt froze anything again: a held trigger kept the
## Abbot and the Warden at a quarter of their pace for the whole fight.)
static func _freeze_at(e: Node, r: Dictionary) -> int:
	if e.get("boss") == true:
		return 0
	if float(r.numb) > 0.0:
		return 0 if e is Enemy and (e as Enemy).rank() != "normal" else FREEZE_AT << mini(int(r.froze), 4)
	return FREEZE_AT


static func _freeze(r: Dictionary) -> void:
	var en := r.get("e") as Node3D
	r.frozen = FREEZE_TIME
	r.stacks = 0
	r.froze = int(r.froze) + 1 if float(r.numb) > 0.0 else 1
	r.numb = FREEZE_TIME + (NUMB_NAMED if en is Enemy and (en as Enemy).rank() != "normal" else NUMB)
	if en is Enemy:
		# held as a landed blow holds it (Enemy._hitstop: no think, no step, no strike), for as long as the ice lasts; what it
		# was winding up or running is broken first, or a Wretch raked and a Husk charged from inside the ice
		(en as Enemy).hauled()
		(en as Enemy).velocity = Vector3.ZERO
		(en as Enemy)._hitstop = maxi((en as Enemy)._hitstop, ceili(FREEZE_TIME * Engine.physics_ticks_per_second))
		if not (en as Enemy).is_on_floor():
			_drop_to_floor(en as Enemy)
	_ensure_ice()
	var ice := MeshInstance3D.new()
	ice.name = "Rime"
	ice.mesh = _ice_mesh
	ice.material_override = _ice_mat
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h := float(en.get("hp_bar_y")) if en.get("hp_bar_y") != null else 2.0
	ice.scale = Vector3(1.0, h / 2.0, 1.0)
	en.add_child(ice)
	r.ice = ice
	AfflictFx.freeze(_chest(en), en.global_position)
	StaffSfx.play("chill_hit", en.global_position, 0.0, 0.7)
	HitText.pop(en.global_position + Vector3.UP * (h + 0.5), "frozen", Color(0.7, 0.9, 1.0))
	Hints.once(&"frozen_shatter", "Frozen: the Lance, the Nova and a well's Event Horizon shatter the ice for double. The staff does not.")


## Caught in a leap: its own tick is held, and with it its fall, so it is let down here (it hung in the air in its ice).
static func _drop_to_floor(e: Enemy) -> void:
	var under := Phys.floor_under(e, e.global_position, 0.6, 12.0)
	var y: float = (under.position as Vector3).y if not under.is_empty() else e.global_position.y
	var drop := e.global_position.y - y
	if drop < 0.2:
		return
	var tw := e.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(e, "global_position:y", y, sqrt(2.0 * drop / maxf(e.gravity, 1.0))).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Briar and Anchor each keep their own clock (`briar_until`, `anchor_until`, in game seconds: now()). `kind` is
## &"briar" or &"anchor"; the foe is held until the later of the two ends and then walks at its own speed once.
## (The Step's brambles and the ward's roots call this too: one place sets the slow.)
static func hold(e: Node, kind: StringName, ms: int) -> void:
	if not _alive(e):
		return
	var key := StringName("%s_until" % kind)
	e.set_meta(key, maxf(float(e.get_meta(key, 0.0)), now() + float(ms) / 1000.0))
	_settle(e)
	var eid := e.get_instance_id()
	e.get_tree().create_timer(float(ms) / 1000.0 + 0.05, false, true).timeout.connect(func() -> void:
		var e2 := instance_from_id(eid) as Node
		if e2 != null and is_instance_valid(e2):
			_settle(e2))


## The foe's speed from whatever still holds it (the rime and the plain slow when they are on).
static func _settle(e: Node) -> void:
	if _inst != null and is_instance_valid(_inst):
		var recs: Dictionary = _inst._rec
		if recs.has(e.get_instance_id()):
			_inst._apply_speed(recs[e.get_instance_id()])
			return
	e.set("slow_mult", held(e))


## Game seconds (Player.now(): slowed and paused with the world, WAN-19), for the Briar and Anchor clocks. Before 14 Dec
## (audit 14) they ran on the wall clock: a root ran out during a pause or a slow-motion beat.
static func now() -> float:
	var ml := Engine.get_main_loop() as SceneTree
	var p := ml.get_first_node_in_group(Groups.PLAYER) as Player if ml != null else null
	if p != null:
		return p.now()
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


## What the Briar and the Anchor leave of the foe's walk now (1: neither holds it).
static func held(e: Node) -> float:
	var t := now()
	if float(e.get_meta(&"anchor_until", 0.0)) > t:
		return 0.0
	if float(e.get_meta(&"briar_until", 0.0)) > t:
		return 0.45
	return 1.0


static func is_frozen(e: Node) -> bool:
	if _inst == null or not is_instance_valid(_inst) or e == null:
		return false
	var r: Dictionary = (_inst.get("_rec") as Dictionary).get(e.get_instance_id(), {})
	return float(r.get("frozen", 0.0)) > 0.0


static func is_burning(e: Node) -> bool:
	if _inst == null or not is_instance_valid(_inst) or e == null:
		return false
	var r: Dictionary = (_inst.get("_rec") as Dictionary).get(e.get_instance_id(), {})
	return float(r.get("burn", 0.0)) > 0.0


## Damage multiplier for a heavy blow on `e`: 2 on a frozen foe (it shatters free), else 1.
static func shatter(e: Node) -> float:
	if not is_frozen(e):
		return 1.0
	var r: Dictionary = (_inst.get("_rec") as Dictionary)[e.get_instance_id()]
	r.chill = 0.0
	r.stacks = 0
	_inst.call("_thaw", r)
	var at := (e as Node3D).global_position + Vector3.UP
	AfflictFx.shatter(at, (e as Node3D).global_position)
	StaffSfx.play("shatter", at, 0.0)
	Combo.note("SHATTER", at + Vector3.UP * 0.6, Color(0.75, 0.92, 1.0), "x2 damage")
	return 2.0


## The middle of a foe's body (where it burns, where the ice breaks).
static func _chest(e: Node) -> Vector3:
	var h := float(e.get("hp_bar_y")) if e.get("hp_bar_y") != null else 2.0
	return (e as Node3D).global_position + Vector3.UP * h * 0.5


static func _alive(e: Node) -> bool:
	return e != null and is_instance_valid(e) and e.is_inside_tree() and (not e.has_method("is_alive") or e.call("is_alive"))


static func _ensure_ice() -> void:
	if _ice_mesh != null:
		return
	# a crust of leaning shards round a 0.5 m column (scaled to the body's height)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for k in 11:
		var a := TAU * float(k) / 11.0 + rng.randf_range(-0.2, 0.2)
		var base := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.28, 0.45) + Vector3.UP * rng.randf_range(0.0, 0.9)
		var tip := base + Vector3(cos(a) * 0.25, rng.randf_range(0.6, 1.2), sin(a) * 0.25)
		var w := rng.randf_range(0.08, 0.14)
		var side := Vector3(-sin(a), 0.0, cos(a)) * w
		var out := Vector3(cos(a), 0.0, sin(a)) * w
		var ring: Array[Vector3] = [base + side, base + out, base - side, base - out]
		for i in 4:
			var p0 := ring[i]
			var p1 := ring[(i + 1) % 4]
			var n := (p1 - p0).cross(tip - p0).normalized()
			for v: Vector3 in [p0, tip, p1]:
				st.set_normal(-n)
				st.add_vertex(v)
	_ice_mesh = st.commit()
	_ice_mat = StandardMaterial3D.new()
	_ice_mat.albedo_color = Color(0.62, 0.82, 1.0, 0.55)
	_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ice_mat.roughness = 0.08
	_ice_mat.metallic_specular = 0.9
	_ice_mat.emission_enabled = true
	_ice_mat.emission = Color(0.35, 0.6, 1.0)
	_ice_mat.emission_energy_multiplier = 0.9
	_ice_mat.rim_enabled = true
	_ice_mat.rim = 0.8
	_ice_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _ready() -> void:
	process_physics_priority = 10
	set_physics_process(false)                 # on while a foe is afflicted (_rec_of), off again when the last is dropped


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _physics_process(delta: float) -> void:
	if _rec.is_empty():
		set_physics_process(false)
		return
	_step += delta
	if _step < 0.1:
		return
	var dt := _step
	_step = 0.0
	var rosary := bool(DB.get_mod("rosary", false))
	var power := float(DB.get_mod("power", 1.0))
	var cinder := String(DB.get_mod("core", "")) == "core_cinder"
	for id: int in _rec.keys():
		var r: Dictionary = _rec[id]
		var ev: Variant = r.get("e")
		if not is_instance_valid(ev) or not _alive(ev as Node):
			_drop(id, r, false)
			continue
		var e := ev as Node
		if float(r.burn) > 0.0:
			r.burn = float(r.burn) - dt
			r.burn_tick = float(r.burn_tick) - dt
			if float(r.burn_tick) <= 0.0:
				r.burn_tick = TICK
				AfflictFx.burn_tick(_chest(e), e as Node3D)
				r.burn_n = int(r.burn_n) + 1
				if int(r.burn_n) == 1:
					HitText.pop((e as Node3D).global_position + Vector3.UP * (float(e.get("hp_bar_y")) + 0.35), "burning", Color(2.4, 1.0, 0.4))
				# the Cinder Core's fire adds itself to a hotter one (a kindled Mark's): under it, it was worth nothing
				var dmg := (float(r.burn_dmg) + (BURN_DMG if cinder and float(r.burn_dmg) > BURN_DMG else 0.0)) * power
				var cs: Variant = CombatState.of(e)
				if cs != null:
					cs.deal(e, dmg, &"ember", null, {"dot": true, "crit": false})       # Sundered and the damage feed count it, as the Ember Scar's tick
				else:
					HitText.hush = true
					e.call("take_hit", dmg, null)
					HitText.hush = false
				if rosary and int(r.burn_n) % 2 == 0 and _alive(e):
					e.call("add_mark", 1)
			if float(r.burn) <= 0.0:
				_stop_fx(r, "fx_burn")
				AfflictFx.burn_end(_chest(e))
		var was_frozen := float(r.frozen) > 0.0
		if was_frozen:
			r.frozen = float(r.frozen) - dt
			if float(r.frozen) <= 0.0:
				_thaw(r)
		elif float(r.chill) > 0.0:
			r.mist = float(r.mist) - dt
			if float(r.mist) <= 0.0:
				r.mist = TICK * 2.0
				AfflictFx.chill_mist((e as Node3D).global_position)
			r.chill = float(r.chill) - dt
			if float(r.chill) <= 0.0:
				r.stacks = 0
				_stop_fx(r, "fx_chill")
		if float(r.numb) > 0.0:
			r.numb = float(r.numb) - dt
		if float(r.slow) > 0.0:
			r.slow = float(r.slow) - dt
			if float(r.slow) <= 0.0:
				r.slow_f = 1.0
		_apply_speed(r)
		if float(r.burn) <= 0.0 and float(r.chill) <= 0.0 and float(r.frozen) <= 0.0 and float(r.slow) <= 0.0 and float(r.numb) <= 0.0:
			_drop(id, r, true)


func _apply_speed(r: Dictionary) -> void:
	var ev: Variant = r.get("e")
	if not is_instance_valid(ev):
		return
	var e := ev as Node
	var f := 1.0
	if float(r.frozen) > 0.0:
		f = 0.02
	elif float(r.chill) > 0.0:
		f = CHILL_SLOW
	if float(r.slow) > 0.0:
		f = minf(f, float(r.slow_f))
	e.set("slow_mult", minf(f, held(e)))


func _thaw(r: Dictionary) -> void:
	r.frozen = 0.0
	_let_go(r)
	if r.ice != null and is_instance_valid(r.ice):
		var ice := r.ice as MeshInstance3D
		var at := ice.global_position + Vector3.UP
		ice.queue_free()
		AfflictFx.thaw(at, ice.global_position)
	r.ice = null
	_apply_speed(r)


## The ice's hold on its body ends (it thaws, shatters, or it died in the ice and has to fall).
func _let_go(r: Dictionary) -> void:
	var e: Variant = r.get("e")
	if is_instance_valid(e) and e is Enemy:
		(e as Enemy)._hitstop = mini((e as Enemy)._hitstop, 6)


func _stop_fx(r: Dictionary, key: String) -> void:
	var fx: Variant = r.get(key)
	if fx != null and is_instance_valid(fx):
		(fx as GPUParticles3D).emitting = false
		get_tree().create_timer(1.0, false, true).timeout.connect((fx as Node).queue_free)
	r[key] = null


func _drop(id: int, r: Dictionary, restore: bool) -> void:
	_stop_fx(r, "fx_burn")
	_stop_fx(r, "fx_chill")
	if r.ice != null and is_instance_valid(r.ice):
		(r.ice as Node).queue_free()
	if float(r.frozen) > 0.0:
		_let_go(r)
	if restore and is_instance_valid(r.get("e")):
		var e := r.get("e") as Node
		e.set("slow_mult", held(e))
	_rec.erase(id)
