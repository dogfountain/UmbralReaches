extends Node
## The mix. One node (group "mix_director") that owns what the buses do over time, on top of the layout Ambience builds
## (reverb zones, the master compressor and limiter, the voices compressor, the indoor low-pass):
##   buses    "UI" (every interface cue, its own slider) and "Score" (the dynamic stems, its own slider) under SFX / Music; a gentle
##            compressor on SFX (a pack in full cry and a crit land at one loudness), a slow one on Music (stems sit level).
##            The Voices bus's own compressor is switched off in default_bus_layout.tres (9 Dec): with SFX's and Master's a
##            creature's voice passed three in series (2.5:1, 3:1, 2:1); SFX's does the same levelling for the pack
##   ducks    named requests on the Music and Ambience buses, each a dB, a hold and a release: a stinger lowers the bed while it
##            sounds and lets it back slowly; the smallest request wins, so two stingers never stack into silence
##            (duck_music, duck_ambience, stinger). A dialogue box and a paused menu are Ambience's own ducks; these add to them
##   eclipse  the totality hushes the ambience (insects, small life) and the music steps back: the mix's own darkness
##   priority the table's "dialogue" while a conversation is up (the group "dialogue_open": Music -10, Ambience -7) and "menu" while
##            the game is paused (-4 / -6), asked four times a second (30 Nov, WX-23: neither was ever asked; a conversation took 4 dB
##            off the music through Ambience's own stage, now at 0)
##   stingers the Stingers bus answers the Music slider too (an amplify stage at the slider's level; it sends to Master, not through
##            Music, so a stinger is never ducked by the stinger duck it asks for; WX-23: a player who turned the music off still
##            heard every composed stinger)
##   UI       the interface's bus sends to Master, out of the room's reverb on SFX (WX-17: menu sounds echoed in caves)
## Distance attenuation and occlusion live in Sfx (a ray per one-shot, core/audio/occlusion.gd). No class_name.

const Priorities := preload("res://core/audio/mix_priorities.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const BUS_UI := &"UI"
const ATTACK_DB_S := 36.0              ## how fast a duck bites (dB per second)

var ambience: Ambience                 ## set by the Soundstage
var stage: Node
var _amp := {}                         ## bus -> AudioEffectAmplify this node added
var _reqs := {"Music": [], "Ambience": []}     ## bus -> [[db, until msec, release s], ...]
var _cur := {"Music": 0.0, "Ambience": 0.0}    ## the dB each bus is ducked by now
var _t := 0.0
var _stingers_amp: AudioEffectAmplify
var _music_v := -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"mix_director")
	_ensure_buses()
	for b: String in ["Music", "Ambience"]:
		var bi := AudioServer.get_bus_index(b)
		if bi < 0:
			continue
		var amp := AudioEffectAmplify.new()
		AudioServer.add_bus_effect(bi, amp)
		_amp[b] = amp
	_glue("SFX", -14.0, 3.0, 4000.0, 140.0)
	_glue("Music", -20.0, 2.0, 40000.0, 400.0)
	var si := AudioServer.get_bus_index("Stingers")
	if si >= 0:
		_stingers_amp = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(si, _stingers_amp)
	_t = TickPhase.first(self, 0.25)


func _exit_tree() -> void:
	for b: String in _amp:
		var bi := AudioServer.get_bus_index(b)
		for i in range(AudioServer.get_bus_effect_count(bi) - 1, -1, -1):
			if AudioServer.get_bus_effect(bi, i) == _amp[b]:
				AudioServer.remove_bus_effect(bi, i)
	var si := AudioServer.get_bus_index("Stingers")
	if si >= 0 and _stingers_amp != null:
		for i in range(AudioServer.get_bus_effect_count(si) - 1, -1, -1):
			if AudioServer.get_bus_effect(si, i) == _stingers_amp:
				AudioServer.remove_bus_effect(si, i)


func _ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS_UI) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS_UI)
		AudioServer.set_bus_send(i, "Master")              # (default_bus_layout.tres sends it to Master too: never through SFX's reverb)
	Settings.apply_audio()


## A gentle compressor on a bus, once (a second call finds it and leaves it).
func _glue(bus: String, threshold: float, ratio: float, attack_us: float, release_ms: float) -> void:
	var bi := AudioServer.get_bus_index(bus)
	if bi < 0:
		return
	for i in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, i) is AudioEffectCompressor:
			return
	var c := AudioEffectCompressor.new()
	c.threshold = threshold
	c.ratio = ratio
	c.attack_us = attack_us
	c.release_ms = release_ms
	AudioServer.add_bus_effect(bi, c)


## Lower the Music bus by `db` (negative) for `hold` seconds, then let it back over `release`. Each of these returns its requests, for
## let_go() by whoever stops needing the room early.
func duck_music(db: float, hold := 3.0, release := 2.0) -> Array:
	return _request("Music", db, hold, release)


func duck_ambience(db: float, hold := 3.0, release := 2.0) -> Array:
	return _request("Ambience", db, hold, release)


## A stinger's room: the music and the beds both step back while it speaks.
func stinger(db_music := -10.0, db_amb := -6.0, hold := 3.0, release := 2.5) -> Array:
	return _request("Music", db_music, hold, release) + _request("Ambience", db_amb, hold, release)


## End these requests now (a skipped scene's): each lets its bus back over its own release.
func let_go(reqs: Array) -> void:
	var now := Time.get_ticks_msec()
	for r: Array in reqs:
		r[1] = mini(int(r[1]), now)


## One of mix_priorities.gd's kinds (dialogue, boss_stinger, stinger, combat, menu): everything beneath it steps down by the table's dB.
func priority(kind: String) -> void:
	var d: Dictionary = Priorities.ducks(kind)
	for bus: String in d:
		var r: Array = d[bus]
		_request(bus, float(r[0]), float(r[1]), float(r[2]))


func _request(bus: String, db: float, hold: float, release: float) -> Array:
	if not _reqs.has(bus):
		return []
	var r := [db, Time.get_ticks_msec() + int(hold * 1000.0), maxf(release, 0.1)]
	(_reqs[bus] as Array).append(r)
	return [r]


func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = TickPhase.next(_t, 0.25)
		_listen()
	var now := Time.get_ticks_msec()
	for b: String in _reqs:
		var list: Array = _reqs[b]
		if list.is_empty() and float(_cur[b]) == 0.0:
			continue                             # nothing asked and back at rest: its gain is what was last sent
		var goal := 0.0
		var rel := 2.0
		var back := 0.0
		var i := list.size() - 1
		while i >= 0:
			var r: Array = list[i]
			if now > int(r[1]) + int(float(r[2]) * 1000.0):
				list.remove_at(i)
			elif now <= int(r[1]):
				if float(r[0]) < goal:
					goal = float(r[0])
					rel = float(r[2])
			else:
				back = maxf(back, float(r[2]))       # let go: its own release still times the way back (it was always 2 s)
			i -= 1
		if goal >= 0.0 and back > 0.0:
			rel = back
		var cur: float = _cur[b]
		if goal < cur:
			cur = maxf(goal, cur - ATTACK_DB_S * dt)
		else:
			cur = minf(goal if goal < 0.0 else 0.0, cur + (absf(cur) / maxf(rel, 0.1) + 1.0) * dt)
		_cur[b] = cur
		if _amp.has(b):
			(_amp[b] as AudioEffectAmplify).volume_db = cur


## Four times a second: the conversation and the paused menu as the priority table's kinds, and the stingers at the Music slider.
func _listen() -> void:
	if not is_inside_tree():                           # (30 Nov: a director made outside the tree, as tests do, has no tree to ask)
		return
	var tree := get_tree()
	if tree.get_first_node_in_group(&"dialogue_open") != null:
		priority("dialogue")
	elif tree.paused:
		priority("menu")
	if _stingers_amp != null:
		var v: Variant = Settings.get("music_volume")
		var lin := clampf(float(v) if v != null else 0.7, 0.0001, 1.0)
		if lin != _music_v:
			_music_v = lin
			_stingers_amp.volume_db = linear_to_db(lin)
