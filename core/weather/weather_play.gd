extends Node
## WHAT THE WEATHER DOES TO PLAY (Luke, 24 Nov: "a readable, fair gameplay effect"). The smooth multipliers live in WxState and are read where they act
## (the foes' chase range in enemy.gd, the glide's push in player_evasion.gd, the ground speed in player.gd, a fire's reach in brazier.gd, the Breath's
## regeneration in stamina.gd). This node adds the things that HIT, every one telegraphed and avoidable:
##   HAIL and EMBER HAIL   while the wanderer stands in the open under it, a stone finds him every few seconds (2 wounds, 3 for embers): a
##                         visible stone and a clink (an ember's hiss); a roof, a tree's crown or an archway over HIS head ends it. The sky's
##                         hail is dense at the pool; the damage is light and slow on purpose: it asks you to take cover, it does not kill you.
##   FALLING ROCK          in volcanic tremors a rock lands near him: a shadow of dust rises at the spot 1.1 s before with the rock's whistle
##                         coming down, and it lands with a crunch; it hurts only a wanderer still within 2.5 m. The ground shakes at the same
##                         time (the camera).
##   THE FUNNEL            a tornado drags a wanderer in its body toward and around its centre: a push of up to 7 m/s that a sprint can beat.
##   GRASS FIRE            a dry strike's fire burns 22-34 s: within 2.4 m of it hurts (4 wounds a 1.1 s).
## SHELTER is his, not the camera's (30 Nov, WX-5: the camera's ray straight up decided, so under an archway with the camera out in the
## open he was hit, and no tree's crown counted, though the hail drawn under it thinned by half): a ray from his head straight up on the
## world and the props (four times a second, on the physics tick), and the crown of a tree over him (the lightning's tree grid) or a
## dense wood round him (WxState.forest > 0.6). Published as WxState.open_sky (the bolts' strike on a rise reads it too). Indoors and
## underground none of it reaches him. Cost: a timer step four times a second, one ray, a physics hook only while a tornado is near.
## Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const CoverSim := preload("res://core/weather/cover_sim.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const HEAD := 1.7                      ## m: where his head is, over his feet
const CROWN_R := 3.4                   ## m: a tree this close (the tallest of them) holds its crown over him

var weather: Variant
var director: Variant
var bolts: Variant

var _hit_t := {}                       ## kind id -> seconds to the next stone
var _rocks: Array[Dictionary] = []     ## {t, at}
var _shake_t := 0.0
var _fire_t := 0.0
var _tick := 0.0
var _pull := Vector3.ZERO              ## m/s the funnel asks of the wanderer now


func setup(w: Variant, d: Variant, b: Variant) -> void:
	_fire_t = TickPhase.first(self, 1.1)
	_tick = TickPhase.first(self, 0.25)
	WxState.open_sky = 1.0
	name = "WeatherPlay"
	weather = w
	director = d
	bolts = b


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D if is_inside_tree() else null


func _process(delta: float) -> void:
	var p := _player()
	if p == null:
		return
	_rock_step(delta, p)
	_tick -= delta
	if _tick > 0.0:
		return
	var dt := 0.25
	_tick = TickPhase.next(_tick, dt)
	Phys.at_tick(_look_up)                     # his head's sky, for the next tick (the ray runs in the physics window)
	var open := WxState.open_sky > 0.5
	var pos := p.global_position
	for id: String in WxState.w:
		if not Kinds.KINDS.has(id):
			continue
		var we := float(WxState.w[id])
		var pl: Dictionary = Kinds.f(id, "play", {})
		if pl.has("hit") and open and we > 0.35:
			var h: Dictionary = pl.hit
			_hit_t[id] = float(_hit_t.get(id, float(h.every))) - dt * we
			if float(_hit_t[id]) <= 0.0:
				_hit_t[id] = float(h.every) * randf_range(0.7, 1.4)
				_hit(id, String(h.kind), float(h.wound), p, pos)
		if tremor_on(id, we):
			_shake_t -= dt
			if _shake_t <= 0.0:
				_shake_t = randf_range(1.2, 2.6)
				var cc: Variant = p.get("camera_ctl")
				if cc != null:
					cc.kick(clampf(0.2 + 0.4 * we, 0.2, 0.6))
	_pull = Vector3.ZERO
	if director != null:
		for e: Dictionary in director.events:
			if bool(Kinds.f(e.id, "funnel", false)) and float(e.env) > 0.3:
				var c: Vector2 = e.c
				var to := Vector2(c.x - pos.x, c.y - pos.z)
				var reach := float(e.r) * 0.8
				var d := to.length()
				if d < reach and d > 0.5:
					var k := (1.0 - d / reach) * float(e.env)
					var inward := to / d
					var swirl := Vector2(-inward.y, inward.x)
					var pm := float((Kinds.f(e.id, "play", {}) as Dictionary).get("pull", 6.0))
					var v := (inward * 0.55 + swirl * 0.75) * pm * k
					_pull = Vector3(v.x, 0.0, v.y)
	if bolts != null:
		_fire_t -= dt
		if _fire_t <= 0.0:
			_fire_t = TickPhase.next(_fire_t, 1.1)
			for f: Dictionary in bolts.fires:
				var fp: Vector3 = f.pos
				if Vector2(fp.x - pos.x, fp.z - pos.z).length() < 2.4 and absf(fp.y - pos.y) < 3.0:
					var v2: Variant = p.get("vitals")
					if v2 != null:
						v2.take_wound(4.0, fp)


## Open sky over the wanderer's head: no roof, archway or ledge on the world or props layers within 30 m straight up, no tree's crown
## over him, not walled in (WxState.shelter) and not in a dense wood.
func _look_up() -> void:
	var p := _player()
	var sp := Phys.space(self) if p != null else null
	if sp == null:
		return
	var head := p.global_position + Vector3(0, HEAD, 0)
	var q := PhysicsRayQueryParameters3D.create(head, head + Vector3(0, 30, 0), Layers.WORLD | Layers.PROPS)
	if p is CollisionObject3D:
		q.exclude = [(p as CollisionObject3D).get_rid()]
	var roofed := not sp.intersect_ray(q).is_empty()
	WxState.open_sky = 0.0 if (roofed or WxState.shelter > 0.5 or WxState.forest > 0.6 or _under_crown(p.global_position)) else 1.0


func _under_crown(pos: Vector3) -> bool:
	var tr: Variant = bolts.get("trees") if bolts != null else null
	if tr == null:
		return false
	var i: int = tr.near(Vector2(pos.x, pos.z), CROWN_R)
	if i < 0 or i >= Flora.trees.size():
		return false
	var t: Array = Flora.trees[i]
	var h := float(t[3])
	return h > 4.0 and pos.y + HEAD < (t[0] as Vector3).y + h


func tremor_on(id: String, we: float) -> bool:
	return id == "tremors" and we > 0.3


func _physics_process(delta: float) -> void:
	if _pull == Vector3.ZERO:
		return
	var p := _player()
	if p == null:
		return
	var v: Variant = p.get("velocity")
	if v is Vector3:
		p.set("velocity", (v as Vector3) + _pull * delta * 2.2)         # an acceleration: a sprint (7.5 m/s) outruns a 7 m/s pull


func _hit(id: String, kind: String, wound: float, p: Node3D, pos: Vector3) -> void:
	if kind == "rock":
		# a shadow of dust at a spot near him now; the rock comes 1.1 s later
		var a := randf() * TAU
		var at := pos + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 7.0)
		at.y = RL.height_at(at.x, at.z)
		_rocks.append({"t": 1.1, "at": at, "wound": wound})
		NightFx.burst(at + Vector3(0, 0.1, 0), Color(0.55, 0.42, 0.3, 0.7), "scar", Vector3.UP)
		CueBank.play_at("rock_whistle", at + Vector3(0, 7.0, 0), 0.0)           # coming down: a hiss and a tumble overhead (WX-5)
		return
	var v: Variant = p.get("vitals")
	if v == null:
		return
	if kind == "ember":
		NightFx.burst(pos + Vector3(0, 1.6, 0), Color(2.0, 0.8, 0.2), "hurt", Vector3.UP)
		CueBank.play_at("ember_hit", pos + Vector3(0, HEAD, 0), 0.0)            # a live ember on the hood: a spit and a hiss (WX-5)
	else:
		NightFx.burst(pos + Vector3(0, 1.6, 0), Color(0.9, 0.95, 1.2), "shaken", Vector3.UP)
		CueBank.play_at("hail_hit", pos + Vector3(0, HEAD, 0), 0.0)             # a stone on the hood and shoulder: a hard tick (WX-5)
	v.take_wound(wound, pos + Vector3(0, 9, 0))


func _rock_step(delta: float, p: Node3D) -> void:
	var i := _rocks.size() - 1
	while i >= 0:
		var r := _rocks[i]
		r.t = float(r.t) - delta
		if float(r.t) <= 0.0:
			var at: Vector3 = r.at
			NightFx.burst(at + Vector3(0, 0.3, 0), Color(0.6, 0.45, 0.32, 0.9), "kill", Vector3.UP)
			NightFx.burst(at + Vector3(0, 0.2, 0), Color(0.4, 0.36, 0.32, 0.55), "dust", Vector3.UP)
			CueBank.play_at("rock_crunch", at + Vector3(0, 0.4, 0), 0.0)
			# it stays where it fell: a rock in a crater of cracks and dust (the cover map; weather_litter.gd keeps the stone)
			CoverSim.mark(Vector2(at.x, at.z), 4.5, {"cracks": 1.0, "dust": 0.8, "litter": 0.6})
			CoverSim.leave("rock", at)
			var pp := p.global_position
			if Vector2(pp.x - at.x, pp.z - at.z).length() < 2.5 and absf(pp.y - at.y) < 3.0:
				var v: Variant = p.get("vitals")
				if v != null:
					v.take_wound(float(r.wound), at + Vector3(0, 8, 0))
			var cc: Variant = p.get("camera_ctl")
			if cc != null:
				cc.kick(0.35)
			_rocks.remove_at(i)
		i -= 1


## Loading cover: each burst colour this node throws, once, so its emitter is built now (Vfx pools an emitter by colour and options).
func warm(on: bool, at := Vector3.ZERO) -> void:
	if not on:
		return
	for c: Array in [[Color(0.55, 0.42, 0.3, 0.7), "scar"], [Color(0.6, 0.45, 0.32, 0.9), "kill"], [Color(2.0, 0.8, 0.2), "hurt"], [Color(0.9, 0.95, 1.2), "shaken"], [Color(0.4, 0.36, 0.32, 0.55), "dust"]]:
		NightFx.burst(at, c[0], String(c[1]), Vector3.UP)
