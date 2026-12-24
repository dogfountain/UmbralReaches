extends SkillBolt
## Rift Bolt with the Kindling's ranks (progression system). Same chain and Lash as SkillBolt;
## the numbers come from UpgradeDB.live.
##   I   Keen: faster, wider, and bolts bend toward a foe near the aim (MagicBolt.seek); a hotter
##       streak and a thin whistle over the shot.
##   II  Deep Marks: the Lash leaves 3 Marks, bursts wider, and its rune drags foes in to the burst.
##   III Through: ordinary bolts burst on a body and fly on through it (MagicBolt._pass; the Lash still bursts for good).
## Oath of the Lash: the Lash comes every 2nd bolt. Rift Step II (Slip) and a riposte make the
## next bolt a Lash (combos SLIP LASH / RIPOSTE LASH). The staff core (Prism, Lodestar, Cinder,
## Rime) rides along on every bolt.

const DB := preload("res://core/life/progression/upgrade_db.gd")
const Combo := preload("res://core/skills/combo.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const SEEK := 2.6              ## rad/s (Keen)
const PULL_PAD := 1.6          ## the Lash rune drags from this far past its burst


func _every() -> int:
	return int(DB.get_mod("lash_every", 3))


func pips(book: SkillBook) -> Vector2i:
	var n := _every()
	var now := _clock(book)                       # game seconds, as SkillBolt's window (WAN-19, 30 Nov)
	if now - _last > CHAIN_WINDOW:
		return Vector2i(0, n)
	return Vector2i(_chain % n, n)


func primed(book: SkillBook) -> bool:
	if book.player and (book.player.get("_riposte_ready") == true or _slip(book.player)):
		return true
	var now := _clock(book)
	return now - _last <= CHAIN_WINDOW and _chain % _every() == _every() - 1


func _slip(p: Player) -> bool:
	return float(p.get_meta(&"slip_lash_until", 0.0)) > p.now()


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var r := int(DB.get_mod("bolt", 0))
	var power := float(DB.get_mod("power", 1.0))
	var now := _clock(book)
	var n := _chain + 1 if now - _last <= CHAIN_WINDOW else 1
	var riposte := p._riposte_ready
	var slip := not riposte and _slip(p)
	var lash := riposte or slip or n % _every() == 0
	var cfg: Dictionary = (LASH if lash else SHOT).duplicate()
	if r >= 1:
		cfg.speed = float(cfg.speed) * 1.2
		cfg.blast = float(cfg.blast) + 0.5
		cfg.seek = SEEK
	if r >= 2 and lash:
		cfg.marks = 3
		cfg.blast = float(cfg.blast) + 0.8
	cfg.dmg = float(cfg.dmg) * power * (float(DB.get_mod("lash_power", 1.0)) if lash else 1.0)
	cfg.power = power
	cfg.core = String(DB.get_mod("core", ""))
	var thorn := String(Travel.relics.get("thorn", ""))
	if thorn != "":
		cfg["thorn"] = thorn
	var b := p.fire_bolt(cfg)
	if b == null:
		return false                              # no bolt to be had: the riposte, the slip and the chain wait for the next press
	_chain = n
	_last = now
	if riposte:
		p.consume_riposte()
	elif slip:
		p.remove_meta(&"slip_lash_until")
	if r >= 3 and not lash:
		b.pierce = true          # set after arming: keeps the violet core (arm_with would whiten it)
	if r >= 1:
		StaffSfx.play("dart", b.global_position, -13.0, 1.5)     # Keen: a thin whistle over the shot
	if r >= 2 and lash:
		var blast := float(cfg.blast)
		b.burst_hooks.append(func(at: Vector3) -> void: _rune_pull(p, at, blast))
	if lash:
		p.kick(0.25)
		if riposte or slip:
			Combo.note("RIPOSTE LASH" if riposte else "SLIP LASH", p.global_position + Vector3.UP * 2.0, Color(0.8, 0.55, 1.0))
	return true


## Deep Marks: the Lash's rune drags foes inward to its burst for a moment.
static func _rune_pull(p: Node, at: Vector3, blast: float) -> void:
	if not is_instance_valid(p) or not p.is_inside_tree():
		return
	var reach := blast + PULL_PAD
	var n := 0
	for node in p.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Node3D
		if e == null or (e.has_method("is_alive") and not e.call("is_alive")):
			continue
		var d := at - e.global_position
		if absf(d.y) > 3.0:
			continue
		d.y = 0.0
		var dist := d.length()
		if dist > reach or dist < 0.4:
			continue
		e.set("_knock", d / dist * minf(9.0, dist * 3.2) * (0.35 if bool(e.get("boss")) else 1.0))
		n += 1
	RealFx.wave(at, reach, SpellFx.VIOLET_HOT, 0.45, Vector3.UP, true)                 # the pull: a band of void drawn in over the ground
	RealFx.embers(at + Vector3.UP * 0.6, &"umbral", {"count": 0.3, "radius": reach * 0.8, "pull": reach * 5.0, "life": 0.4, "cone": PI, "speed": Vector2(0.0, 0.3)})
	StaffSfx.play("rune_pull", at, -3.0 if n > 0 else -8.0)
