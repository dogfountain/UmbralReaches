extends Node
## WHAT THE WEATHER DOES TO PLAY (Luke, 24 Nov: "a readable, fair gameplay effect"). The smooth multipliers live in WxState and are read where they act
## (the foes' chase range in enemy.gd, the glide's push in player_evasion.gd, the ground speed in player.gd, a fire's reach in brazier.gd, the Breath's
## regeneration in stamina.gd). This node adds the things that HIT, every one telegraphed and avoidable:
##   HAIL and EMBER HAIL   while the wanderer stands in the open under it, a stone finds him every few seconds (2 wounds, 3 for embers): a
##                         visible stone and a clink (an ember's hiss); a roof, a tree's crown or an archway over HIS head ends it. The sky's
##                         hail is dense at the pool; the damage is light and slow on purpose: it asks you to take cover, it does not kill you
##                         (past STONES_STOP of his wounds a stone still raps on the hood and does no more).
##   FALLING ROCK          in volcanic tremors a rock lands near him: a shadow of dust rises at the spot 1.1 s before with the rock's whistle
##                         coming down, and it lands with a crunch; it hurts only a wanderer still within 2.5 m. (The jolts of the ground
##                         itself, their dust and their sound are weather_shapes.gd's.)
##   THE FUNNEL            a tornado drags a wanderer in its body toward and around its centre: up to 5 m/s at the foot, a wind in his
##                         footing (WxState.drag) that a walk loses ground to there and a sprint beats, gone 60 m off.
##   GRASS FIRE            a dry strike's fire burns 22-34 s: its ring of flames hurts (4 wounds a 1.1 s), the burnt ground inside does not.
## SHELTER is his, not the camera's (30 Nov, WX-5): what is over his head (WxState.cover, shelter.gd: rays up on the world and the
## props, and the tree crowns, 1 Dec) or a dense wood round him (WxState.forest > 0.6). Published as WxState.open_sky (the bolts' strike
## on a rise reads it too). Indoors and underground none of it reaches him. Cost: a timer step four times a second.
## Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const NightFx := preload("res://core/world/night_life/night_fx.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const CoverSim := preload("res://core/weather/cover_sim.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
const HEAD := 1.7                      ## m: where his head is, over his feet
const STONES_STOP := 0.6               ## of his wounds_max: past it the weather's stones do not wound him
const FIRE_W := 1.2                    ## m either side of a grass fire's front that burns

var weather: Variant
var director: Variant
var bolts: Variant

var _hit_t := {}                       ## kind id -> seconds to the next stone
var _rocks: Array[Dictionary] = []     ## {t, at, wound, stays}
var _fire_t := 0.0
var _tick := 0.0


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
	_look_up()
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
	var drag := Vector3.ZERO
	if director != null:
		for e: Dictionary in director.events:
			if bool(Kinds.f(e.id, "funnel", false)) and float(e.env) > 0.3:
				var c: Vector2 = (e.c as Vector2) + (e.get("foff", Vector2.ZERO) as Vector2)
				var to := Vector2(c.x - pos.x, c.y - pos.z)
				var d := to.length()
				if d < 60.0 and d > 0.5:
					var k := (1.0 - smoothstep(12.0, 60.0, d)) * float(e.env)
					var inward := to / d
					var swirl := Vector2(-inward.y, inward.x)
					var pm := float((Kinds.f(e.id, "play", {}) as Dictionary).get("pull", 5.0))
					var v := (inward * 0.6 + swirl * 0.8) * pm * k
					drag = Vector3(v.x, 0.0, v.y)
	WxState.drag = drag * (1.0 - WxState.shelter)
	if bolts != null:
		_fire_t -= dt
		if _fire_t <= 0.0:
			_fire_t = TickPhase.next(_fire_t, 1.1)
			for f: Dictionary in bolts.fires:
				var fp: Vector3 = f.pos
				var fd := Vector2(fp.x - pos.x, fp.z - pos.z).length()
				if absf(fd - float(f.front)) < FIRE_W and float(f.fade) > 0.2 and absf(RL.height_at(pos.x, pos.z) - pos.y) < 1.5:
					var v2: Variant = p.get("vitals")
					if v2 != null:
						v2.take_wound(4.0 * float(f.fade), fp)


## Open sky over the wanderer's head: nothing over him catches the most of what falls (WxState.cover: shelter.gd's rays and crowns), not
## walled in (WxState.shelter) and not in a dense wood.
func _look_up() -> void:
	WxState.open_sky = 0.0 if (WxState.cover > 0.5 or WxState.shelter > 0.5 or WxState.forest > 0.6) else 1.0


func _exit_tree() -> void:
	WxState.drag = Vector3.ZERO


func _hit(id: String, kind: String, wound: float, p: Node3D, pos: Vector3) -> void:
	if kind == "rock":
		# a shadow of dust at a spot near him now; the rock comes 1.1 s later
		var at := pos
		var stays := false                               # (on open ground the stone is left where it fell; on a road, a floor or a pool's bed it breaks up)
		for i in 8:
			var a := randf() * TAU
			at = pos + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 7.0)
			stays = CoverSim.wild(Vector2(at.x, at.z))
			if stays:
				break
		at.y = RL.height_at(at.x, at.z)
		_rocks.append({"t": 1.1, "at": at, "wound": wound, "stays": stays})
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
	if float(p.get("wounds")) + wound < STONES_STOP * float(p.get("wounds_max")):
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
			if bool(r.stays):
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
