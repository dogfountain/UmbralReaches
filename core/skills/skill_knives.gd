extends Skill
## Shade Knives (learned at the Kindling). The staff sweeps and flings a fan of void blades (shade_knife.gd) across
## the aim: five knives over 40 degrees, each a blow and a Mark on the first foe it meets, bending a little toward
## foes ahead of it. Built like a blade barrage: a crescent from the sweep, blades of shaped energy with smoky
## trails, a flash and sparks where each lands.
## Ranks (UpgradeDB "knives"): I Seven Blades: seven knives over 50 degrees; II Hunting Blades: they seek hard;
## III Barrage: every knife bursts where it lands, half its blow to all within 2 m.
## Preload by path (no class_name).
const DB := preload("res://core/life/progression/upgrade_db.gd")
const Aim := preload("res://core/skills/aim.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const CastFx := preload("res://core/vfx/cast_fx.gd")
const Knife := preload("res://core/skills/shade_knife.gd")

const DMG := 0.6
const VOID := Color(1.2, 0.5, 3.0)

var thrown := 0                  ## knives the last cast threw (tests)


func _init() -> void:
	id = &"knives"
	title = "Shade Knives"
	blurb = "A fan of void blades flung from the staff's sweep."
	action = &"skill_ward"
	cooldown = 8.0
	gloom_cost = 0.0
	color = Color("#B48CFF")
	glyph = &"knives"
	pose = &"strike_a"
	school = &"umbral"


func rank() -> int:
	return int(DB.get_mod("knives", 0))


func cast(book: SkillBook, _charge: float) -> bool:
	var p := book.player
	var r := rank()
	var power := float(DB.get_mod("power", 1.0))
	var host := Vfx.host()
	if host == null:
		return false
	var from := Aim.muzzle(p)
	var fwd := Aim.forward(p)
	var n := 7 if r >= 1 else 5
	var spread := deg_to_rad(50.0 if r >= 1 else 40.0)
	# the sweep the blades leave from: a crescent across the body, the flash at the staff head
	var flat := Vector3(fwd.x, 0.0, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else Vector3.FORWARD
	CastFx.slash(p.global_position + Vector3.UP * 1.1 + flat * 0.9, flat, -1.35, 1.5, 0.42, 2.2, VOID, 0.22, 1.0, 0.6)
	CastFx.muzzle(from, fwd, VOID, true)
	StaffSfx.play("swish", from, -2.0, 1.2)
	p.kick(0.25)
	thrown = 0
	for i in n:
		var a := lerpf(-spread * 0.5, spread * 0.5, float(i) / float(n - 1))
		var k := Knife.new()
		k.dir = (Basis(Vector3.UP, a) * fwd).normalized()
		k.dmg = DMG * power
		k.marks = 1
		k.seek = 5.0 if r >= 2 else 1.5
		k.blast = 2.0 if r >= 3 else 0.0
		k.by = p
		k.position = from + k.dir * 0.3
		host.add_child(k)
		thrown += 1
	return true
