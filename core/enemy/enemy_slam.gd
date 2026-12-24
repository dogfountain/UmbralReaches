extends RefCounted
## A body thrown hard does not just stop. It breaks its back on the wall, the tree or the cart behind it and reels, and into another foe it
## carries the blow on, so a pack can be thrown at itself. The harder it flies the more it tells; light pushes never do. Great ones neither
## fly nor pass it on. Thrown across a cooking fire or a lit brazier it takes light. Thrown off a height it is hurt by the drop, and in the
## rift's lava it is gone (it went back to its post, whole). Statics on Enemy, asked only on a tick in which a blow is still carrying it. Load by path (no class_name).

const Breakables := preload("res://core/world/reactive/breakables.gd")
const Blows := preload("res://core/world/reactive/blows.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const ClipRig := preload("res://core/enemy/clip_rig.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Combo := preload("res://core/skills/combo.gd")
const EnemyWay := preload("res://core/enemy/enemy_way.gd")
const BossKit := preload("res://core/enemy/boss_kit.gd")
const MIN_SQ := 14.0                  ## (m/s)^2 below which nothing is looked at
const WALL_V := 4.2                   ## m/s square into a wall that knock the wind out of it
const HARD_V := 6.2                   ## m/s at which it reels outright
const BODY_V := 4.6                   ## m/s at which it takes another foe along
const REACH := 0.95                   ## m between two bodies' middles that is a collision, times their size
const FIRE_R := 1.0                   ## m from a fire's middle that is through its flames
const FIRE_S := 3.0                   ## s it burns after
const AGAIN := 0.45                   ## s between two of these for one body
const THROWN_MS := 900                ## ms after a blow last carried it that leaving the floor is still the throw's doing
const FALL_H := 2.5                   ## m it drops unhurt
const FALL_ALL := 8.0                 ## and this many more take all it has
const FALL_NAMED := 0.35              ## the most a drop or the lava takes of a named one's whole health
const OWN_V := 6.4                    ## m/s one of their own marked blows throws a smaller foe out of it at
const OWN_PART := 0.16                ## of its whole health such a blow takes (a named one: a third of that)
const OWN_BURN := 2.2                 ## s it burns after one of their own fires

static var fires: Array[Vector3] = []          ## the camps' cooking fires (camp_dress.gd fills it as it lays them; the Realm's release empties it)


## After its move_and_slide, `_pushed` being the part of the move a blow gave it.
static func tick(e: Enemy) -> void:
	var v := e._pushed
	var speed := v.length()
	if e.boss or speed * speed < MIN_SQ:
		return
	e._thrown_at = Time.get_ticks_msec()
	if e.is_on_floor():
		e._lip_at = e.global_position - v / speed * 0.8       # (a step in from where it is: its feet are half over the edge already)
	if e._thrown_at < e._slam_until:
		return
	var dir := v / speed
	for i in e.get_slide_collision_count():
		var c := e.get_slide_collision(i)
		var n := c.get_normal()
		if absf(n.y) > 0.5 or c.get_collider() is CharacterBody3D:
			continue
		var into := -Vector3(n.x, 0.0, n.z).normalized().dot(dir) * speed
		if into >= WALL_V and Breakables.hit(c.get_collider(), c.get_collider_shape_index(), c.get_position(), into, dir, Afflict.is_burning(e)):
			_mark(e)                              # through the crate, and on
			_feel(e, dir, into * 0.8)
			return
		if into >= WALL_V:
			_wall(e, c.get_position(), Vector3(n.x, 0.0, n.z).normalized(), into)
			return
	if speed >= BODY_V:
		_fire(e, dir)
		_body(e, dir, speed)


## Asked each tick it is off the floor and on the one it lands: a body a throw took over an edge. Its own leaps, and the walk home down
## a bank, are not falls.
static func fall(e: Enemy) -> void:
	if e._fell_from == -INF:
		if e.boss or e._ballistic or not e.is_alive() or Time.get_ticks_msec() - e._thrown_at > THROWN_MS:
			return
		e._fell_from = e.global_position.y
	e._fell_from = maxf(e._fell_from, e.global_position.y)
	var named := e.rank() != "normal"
	if EnemyWay.in_lava(e.global_position):
		_hurled(e, "into the lava")
		e._fell_from = -INF
		var at := Vector3(e.global_position.x, RealmLayout.LAVA_Y + 0.2, e.global_position.z)
		Vfx.burst(at, Color(1.0, 0.45, 0.12), {"count": 40, "life": 1.1, "speed": Vector2(3.0, 9.0), "size": 0.07, "gravity": -9.0, "dir": Vector3.UP})
		EnemyAudio.hit("wood", at, 5.0, 2.0)
		e.set_meta(&"loot_at", e._lip_at)       # what it carried lies where it went over
		e.take_hit(e.max_hp * (FALL_NAMED if named else 40.0), null)
		return
	if not e.is_on_floor():
		return
	var h := e._fell_from - e.global_position.y
	e._fell_from = -INF
	if h < FALL_H:
		return
	_hurled(e, "off the edge")
	var part := (h - FALL_H) / FALL_ALL
	EnemyAudio.hit("flesh", e.global_position, minf(h, 8.0), 1.0)
	ImpactFeel.grit("stone", e.global_position + Vector3.UP * 0.1, 4.0, Vector3.ZERO)
	Blows.add(e.global_position, 1.8, 0.7)          # (the grass goes down round it, or the water jumps)
	e.take_hit(maxf(float(e.max_hp) * (minf(part, FALL_NAMED) if named else part), 0.5), null)
	if e.is_alive():
		_feel(e, Vector3.DOWN, HARD_V)


## Through the flames: it burns, and the coals fly up behind it.
static func _fire(e: Enemy, dir: Vector3) -> void:
	if Afflict.is_burning(e):
		return
	var p := e.global_position
	var at := Vector3.INF
	for f: Vector3 in fires:
		if absf(f.x - p.x) < FIRE_R and absf(f.z - p.z) < FIRE_R and absf(f.y - p.y) < 1.4:
			at = f
			break
	if at == Vector3.INF:
		for n in e.get_tree().get_nodes_in_group(Groups.BRAZIER):
			var b := n as Brazier
			if b != null and b.lit and Vector2(b.global_position.x - p.x, b.global_position.z - p.z).length() < FIRE_R + 0.3 and absf(b.global_position.y - p.y) < 1.6:
				at = b.global_position + Vector3.UP * 0.8
				break
	if at == Vector3.INF:
		return
	Afflict.burn(e, FIRE_S)
	_hurled(e, "through the fire")
	Vfx.burst(at + Vector3.UP * 0.3, Color(1.0, 0.5, 0.16), {"count": 22, "life": 0.9, "speed": Vector2(2.0, 6.0), "size": 0.05, "gravity": -5.0, "dir": (dir + Vector3.UP).normalized()})
	EnemyAudio.hit("wood", at, 4.0, 0.0)


static func _wall(e: Enemy, at: Vector3, n: Vector3, into: float) -> void:
	_mark(e)
	e._knock = e._knock.bounce(n) * 0.2
	at.y = maxf(at.y, e.global_position.y + 0.6)
	EnemyAudio.hit("flesh", at, into * 0.5, -1.0)
	ImpactFeel.grit("stone", at, 3.0, Vector3.ZERO)
	_hurled(e, "into the wall")
	_feel(e, -n, into)


## The nearest foe standing in its way takes the greater part of the throw, by their weights; what is left the thrown one keeps.
static func _body(e: Enemy, dir: Vector3, speed: float) -> void:
	var size := maxf(e._rig.scale.x, 0.5) if e._rig != null else 1.0
	var best: Enemy = null
	var near := INF
	for node in FoeIndex.around(e.get_tree(), e.global_position, REACH * (size + 1.6)):
		var o := node as Enemy
		if o == null or o == e or o.boss or not o.is_alive() or maxf(o._pushed.length_squared(), o._knock.length_squared()) > 4.0:      # (a ring that throws them all throws none at another)
			continue
		var d := o.global_position - e.global_position
		var flat := Vector3(d.x, 0.0, d.z)
		var osize := maxf(o._rig.scale.x, 0.5) if o._rig != null else 1.0
		var l := flat.length()
		if absf(d.y) > 1.3 or l > REACH * (size + osize) * 0.5 or l < 0.01 or flat.dot(dir) < 0.45 * l or l >= near:
			continue
		best = o
		near = l
	if best == null:
		return
	_mark(e)
	_mark(best)
	var on := (best.global_position - e.global_position)
	on = (Vector3(on.x, 0.0, on.z).normalized() + dir).normalized()
	var at := (best.global_position + e.global_position) * 0.5 + Vector3.UP * 0.9
	best.wake()
	best.shove(on * speed * 0.7 * clampf(maxf(e.mass, 0.4), 0.4, 1.6))      # (shove divides by its own weight)
	e._knock *= 0.3
	EnemyAudio.hit("flesh", at, speed * 0.5, 0.0)
	_hurled(e, "into its own")
	_feel(best, on, speed * 0.85)
	_feel(e, -dir, speed * 0.6)


## What the body shows of it: it folds round the blow, and past HARD_V, or worn down already, it reels.
static func _feel(e: Enemy, push: Vector3, v: float) -> void:
	if not e.is_alive():
		return
	e._hitstop = maxi(e._hitstop, 4)
	if e._rig != null and e._face != null:
		var loc := (e._face.global_basis.inverse() * push).normalized()
		var clips := e._rig as ClipRig
		if clips != null:
			clips.react(clampf(v / HARD_V, 0.4, 1.0), clampf(loc.x, -1.0, 1.0), clampf(loc.z * 1.6, -1.0, 1.0))
		else:
			e._rig.flinch(clampf(v / HARD_V, 0.4, 1.0), clampf(loc.x, -1.0, 1.0))
	e._poise_dmg += v * 0.22
	if e._stagger_cd <= 0.0 and (v >= HARD_V or e._poise_dmg >= e.poise):
		e.stagger(0.2)


## A blow with a mark on the ground (attack_kit.gd zone: a Breaker's slam, a Tollman's bell, a Cinder Caster's pot, a guardian's) comes down
## on whoever stands in the mark, and its maker's own pack is not spared: thrown out of it and hurt, or set alight. So a pack can be led
## under its great one's blow. Great ones shrug it off, and the maker stands in the middle of his own unharmed. Acid, sigils and quills
## know their own.
static func own_side(maker: Enemy, at: Vector3, opts: Dictionary) -> int:
	var fx: String = opts.get("fx", "blast")
	var fire: bool = opts.get("fire", false)
	if maker == null or not (fire or fx == "slam" or fx == "dirt" or fx == "blast"):
		return 0
	var r := maxf(float(opts.get("radius", 1.0)), (opts.get("rect", Vector2.ZERO) as Vector2).length() * 2.0)
	var n := 0
	for node in FoeIndex.around(maker.get_tree(), at, r):
		var o := node as Enemy
		if o == null or o == maker or o.boss or not o.is_alive() or o._evading or o._ballistic or not BossKit.inside(o.global_position, at, opts):
			continue
		n += 1
		var out := o.global_position - at
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		o.wake()
		if fire:
			Afflict.burn(o, OWN_BURN)
		var k := 0.6 if fire else 1.0
		o.shove(out * OWN_V * k * clampf(o.mass, 0.4, 1.4))
		o.take_hit(maxf(float(o.max_hp) * OWN_PART * k * (0.33 if o.rank() != "normal" else 1.0), 0.5), null)
		if o.is_alive():
			_feel(o, out, HARD_V * k)
		HitText.pop(o.global_position + Vector3.UP * (o.hp_bar_y + 0.3), "STRUCK BY ITS OWN", Color(1.0, 0.72, 0.42))
	return n


## The Tether threw it (skill_tether.gd): what it met first is called out, once a throw.
static func _hurled(e: Enemy, what: String) -> void:
	if int(e.get_meta(&"hurled", 0)) < Time.get_ticks_msec():
		return
	e.remove_meta(&"hurled")
	Combo.note("HURL", e.global_position + Vector3.UP * (e.hp_bar_y + 0.4), Color(0.45, 1.0, 0.9), what)


static func _mark(e: Enemy) -> void:
	e._slam_until = Time.get_ticks_msec() + int(AGAIN * 1000.0)
