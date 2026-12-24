extends Node
## The dynamic score. ScapeMusic (the generative lyre, pads and bell) stays the night's melody; this layer is its orchestra and its
## memory. It reads what the night is doing and cross-fades stems (score_stems.gd) on its own "Score" bus under the Music bus:
##   explore   the act's bed (Hearthward's warm D minor; the peal's bells rising; Aurel's tritone and his count) at a whisper, and
##             now and then a motif: the region's (village, wood, fen, heights, crypt) or the act's bell motif
##   tension   a hostile thing within 45 m that has NOTICED the wanderer (a minor second beating, a thin tremolo), rising as it nears
##             (30 Nov, WX-19: any awake foe counted, so the music gave away a pack that had not seen you yet)
##   combat    blows dealt or taken in the last five seconds: the war drum, then, as the exchange heats, the snares and the sixteenths
##   aftermath the last foe falls: a slow choir and one bell falling every five seconds for twenty-two seconds, the act's bed gone
##   rest      by a lit fire the act's bed comes up and nothing else plays
##   silence   after a great one falls, in the eclipse's totality, after being hollowed: every stem steps back and the Music bus is
##             ducked (mix_director.gd); silence is a thing the score does on purpose
## COMPOSED SCORE (tools/music, rendered from the sample libraries): when the OGG stems of the act's suite exist (MusicBank) the suite
## replaces the synth stems above: the same states drive its stems (vertical layering on one tempo and key), a change of act waits for
## the bar line, explore in the regions is a long composed piece with long silences between (score_suites.gd), and the generative
## lyre/pads (scape_music.gd) are switched off. A suite not on disk leaves everything exactly as before.
## A boss's own theme (boss_themes.gd) takes the whole floor while it plays. Nothing here renders on the main thread; a stem not
## yet rendered is simply not played. `Settings.score_intensity` scales the bus. No class_name.
## THE WEATHER'S COLOUR (30 Nov, WX-19: nothing in the score read the weather): once a second the intense weather at the camera
## (WxState) is read as three colours, eased over seconds:
##   storm   a storm, a gale, hail, a downpour, a blizzard, a dust or ash storm, a tornado: the storm is the soundscape, so the bed's
##           bright layer draws back, its floor comes up a little, and no region piece begins while it rages
##   dread   a blood moon, a void or eclipse storm: the tension stem sounds low under the explore bed (something is watching)
##   wonder  an aurora, a starfall: the bed's high layer lifts
## AN ACT TURNING (WX-23): the next act's suite is loaded as a great one is engaged, and until it is ready the suite that is sounding
## carries on (the lyre and the synth stems came back for a moment while the old suite froze at its last levels).

const Stems := preload("res://core/audio/score_stems.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const MixDirector := preload("res://core/audio/mix_director.gd")
const Suites := preload("res://core/audio/score_suites.gd")
const MusicBank := preload("res://core/audio/music_bank.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const STORMS := ["thunderstorm", "torrential_rain", "gale", "hailstorm", "monsoon", "tornado", "blizzard", "dust_storm", "ash_storm", "ember_hail", "freezing_sleet"]
const DREADS := ["blood_moon", "void_storm", "eclipse_storm"]
const WONDERS := ["aurora_storm", "starfall"]
const BUS := &"Score"
const DB := {"tension": -22.0, "combat_lo": -15.0, "combat_hi": -18.0, "aftermath": -20.0, "act1": -26.0, "act2": -26.0, "act3": -26.0,
	"hour_dusk": -28.0, "hour_late": -28.0, "hour_dawn": -27.0, "ending": -25.0}
## the region's own ambient piece by soundscape ("" = the act's suite carries the explore bed: Hearthward's family)
const REGION_OF := {"wood": "region_thornwood", "ring": "region_thornwood", "holds": "region_thornwood", "orchard": "region_thornwood", "lanternwood": "region_thornwood",
	"southwood": "region_thornwood", "sorrow": "region_thornwood", "fen": "region_fen", "tally": "region_fen", "mere": "region_fen", "reedmere": "region_fen",
	"stillwater": "region_fen", "nave": "region_fen", "barrowheath": "region_fen", "moor": "region_moor", "downs": "region_downs", "salt": "region_salt",
	"crossing": "region_rift", "ossuary": "region_ossuary", "necropolis": "region_ossuary", "charnel": "region_ossuary", "summit": "region_heights",
	"quarry": "region_heights", "foundry": "region_heights", "anchorholds": "region_heights", "fell": "region_heights", "cairns": "region_heights",
	"bellfall": "region_heights", "arches": "region_heights", "plinth": "region_heights", "siege": "region_heights", "well": "region_heights"}
const SUITE_OF_ACT := ["ending", "hearthward", "peal", "aurel"]
## the composed pieces of the interiors (tools/music compose/interiors.py): the room the listener stands in (Ambience.reverb_zone) names one, and while
## it is calm the act's suite hands over to it on a bar line (a hall: low organ and a solo voice; a crypt: a cold pedal, a men's murmur, bones; a cave: drones
## and single drops of tone). A fight or a hostile close by sends the act's suite back at once: the war is the act's.
const INTERIOR_PIECE := {"hall": "interior_hall", "crypt": "interior_crypt", "cave": "interior_cave"}
## by the lit fire the bed is thinned so that rest is the quietest state of the score (bed_low and bed_mid at these fractions)
const REST_LOW := 0.42
const REST_MID := 0.4
const NEAR_FAR := 45.0
const NEAR_CLOSE := 14.0
const SCAPE_FAMILY := {"village": "village", "chapel": "village", "heath": "village", "tavern": "village", "fields": "village", "downs": "village", "moor": "village", "salt": "village",
	"wood": "wood", "ring": "wood", "holds": "wood", "orchard": "wood", "lanternwood": "wood", "southwood": "wood", "sorrow": "wood",
	"fen": "fen", "tally": "fen", "mere": "fen", "reedmere": "fen", "stillwater": "fen", "nave": "fen", "barrowheath": "fen",
	"crossing": "heights", "summit": "heights", "quarry": "heights", "foundry": "heights", "anchorholds": "heights", "fell": "heights", "cairns": "heights", "bellfall": "heights", "arches": "heights", "plinth": "heights", "siege": "heights", "well": "heights",
	"ossuary": "crypt", "necropolis": "crypt", "charnel": "crypt"}

var ambience: Ambience
var stage: Node
var tension := 0.0
var combat := 0.0
var hot := 0.0
var aftermath := 0.0
var rest := 0.0
var act := 1
var quiet_k := 1.0                  ## 1 the score plays .. 0 silence (eased)
var silence_until := 0              ## msec
var state := "explore"              ## for tests and the debug overlay

var _players := {}                  ## stem id -> AudioStreamPlayer
var _motif: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _hits: Array[int] = []          ## msec of each blow dealt or taken, last six seconds
var _near_d := 999.0
var _sense_t := 0.0
var _acc := 0.0                        ## s since the last step of the fades
var _act_n := 0                     ## sense ticks since the act was last read
var _after_until := 0
var _was_fight := false
var _motif_t := 75.0
var _themes: Node = null
var _suites: Node = null
var _use_suite := false
var _combat_duck_t := 0.0
var _clock := 0.0
var composed := false               ## the composed suite is sounding (tests, debug overlay)
var cue_kind := ""                  ## a cutscene's music cue (cue()): "bed" | "dread" | "grief" | "" (eased in and out by _cue_k)
var interior := ""                  ## the interior piece that has the floor ("" = the act's suite)
var _cue_until := 0                 ## msec
var _cue_k := 0.0
var _interior_k := 0.0
var wx_storm := 0.0                 ## the weather's colours now (eased; tests and the debug overlay)
var wx_dread := 0.0
var wx_wonder := 0.0
var _wx_want := Vector3.ZERO        ## storm, dread, wonder as read on the last sense tick
var _hold_suite := ""               ## the suite carrying on while the act's own loads


func _ready() -> void:
	_sense_t = TickPhase.first(self, 1.0)       # its own frame, apart from the other audio ticks
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"score_director")
	_rng.seed = 6113
	_ensure_bus()
	Stems.warm()
	for id: String in Stems.LOOPS:
		var p := AudioStreamPlayer.new()
		p.name = "Stem_" + id
		p.bus = BUS
		p.volume_db = -80.0
		add_child(p)
		_players[id] = p
	_motif = AudioStreamPlayer.new()
	_motif.name = "Motif"
	_motif.bus = BUS
	_motif.volume_db = -17.0
	add_child(_motif)
	Events.combat_damage.connect(func(_t: Node, _a: float, _c: bool, _s: StringName, _at: Vector3) -> void: _hit())
	# a wound is a fight only with a foe near: the hail, an ember, a falling rock and a grass fire wound through the same
	# signal, and a storm with nothing in it held the war drum and ducked its own bed
	Events.player_hurt.connect(func(_a: float, _f: Vector3) -> void:
		var hurt := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		if hurt == null:
			return
		var at := hurt.global_position                # (around() is a superset: every awake foe anywhere, so each is measured)
		if FoeIndex.around(get_tree(), at, 40.0).any(func(f: Node3D) -> bool: return f.global_position.distance_squared_to(at) < 1600.0):
			_hit())
	Events.boss_slain.connect(func(_id: String) -> void:
		silence(7.0)
		_refresh_act.call_deferred())                  # the act turns as the great one falls (deferred: Travel notes the kill on the same signal)
	Events.boss_engaged.connect(func(_b: Node, _t: String) -> void: _preload_next())
	Events.hollowed.connect(func() -> void: silence(6.0))
	_suites = Suites.new()
	_suites.name = "Suites"
	add_child(_suites)
	_refresh_act()


func _exit_tree() -> void:
	for p: AudioStreamPlayer in _players.values():
		if is_instance_valid(p):
			p.stop()
	Stems.release()
	MusicBank.release()                  # (the composed stems were held statically past the night: never released)


## The Score bus: a child of Music, so the Music slider and every Music duck reach it, with its own slider (score_intensity).
func _ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master")
	var v := float(Settings.get("score_intensity")) if Settings.get("score_intensity") != null else 0.8
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)


## Step every stem back for `sec` seconds (eased) and duck the Music bus under it. Returns the duck (MixDirector.let_go).
func silence(sec: float) -> Array:
	silence_until = maxi(silence_until, Time.get_ticks_msec() + int(sec * 1000.0))
	var md := get_tree().get_first_node_in_group(&"mix_director") as MixDirector if is_inside_tree() else null
	return md.duck_music(-14.0, sec, 1.2) if md != null else []


func _hit() -> void:
	_hits.append(Time.get_ticks_msec())


## A cutscene's music cue (cine.gd "music"): for `secs` seconds the score takes a colour, eased in and out, over what the night is doing.
##   bed    the act's bed held at the top of its breath (a warm, full moment: the first fire, the door)
##   dread  the tension layer brought up as if a hostile stood close (Aurel at the summit)
##   grief  the aftermath layer (a slow choir, a falling bell) with the bed gone
## Only the composed suite listens (the synth stems have no such colours); silence() still outranks it.
func cue(kind: String, secs: float) -> void:
	cue_kind = kind
	_cue_until = Time.get_ticks_msec() + int(secs * 1000.0)


## A scene was skipped: its colour ends with it, and its silence (the one it asked to last until `quiet_until`; another's stands). Both ease back.
func cue_over(quiet_until: int) -> void:
	_cue_until = 0
	if silence_until == quiet_until:
		silence_until = 0


func _refresh_act() -> void:
	var f: Variant = Travel.story.get("flags", {})
	if f is Dictionary and bool((f as Dictionary).get("ending_seen", false)):
		act = 0                                   # the door is shut: the ending's bed replaces the acts'
		return
	var n := 0
	for id: String in ["thornwarden", "bone_abbot", "ascended_warden"]:
		if Travel.bosses_slain.has(id):
			n += 1
	act = clampi(n + 1, 1, 3)


func _theme_playing() -> bool:
	if _themes == null or not is_instance_valid(_themes):
		_themes = get_tree().get_first_node_in_group(&"boss_themes")
	return _themes != null and float(_themes.get("theme_k")) > 0.15


func _process(dt: float) -> void:
	_acc += dt
	if _acc < 1.0 / 30.0:                       # (its fastest fade is a second long: thirty steps of it, not one for every frame)
		return
	dt = _acc
	_acc = 0.0
	var now := Time.get_ticks_msec()
	_sense_t -= dt
	if _sense_t <= 0.0:
		_sense_t = TickPhase.next(_sense_t, 1.0)
		_sense()
	while not _hits.is_empty() and now - _hits[0] > 6000:
		_hits.pop_front()
	var fight: bool = not _hits.is_empty() and now - int(_hits.back()) < 5000
	var heat := clampf(float(_hits.size()) / 9.0, 0.0, 1.0)
	var themed := _theme_playing()
	var quiet := now < silence_until or themed
	if _was_fight and not fight and _near_d > 22.0 and not themed:
		_after_until = now + 22000
	_was_fight = fight
	var restful := ambience != null and ambience.music != null and String(ambience.music.get("state")) == "rest"
	var wk := 1.0 - exp(-dt / 4.0)
	wx_storm = lerpf(wx_storm, _wx_want.x, wk)
	wx_dread = lerpf(wx_dread, _wx_want.y, wk)
	wx_wonder = lerpf(wx_wonder, _wx_want.z, wk)
	quiet_k = move_toward(quiet_k, 0.0 if now < silence_until else 1.0, dt / (1.5 if now < silence_until else 4.0))
	var tens_t := clampf((NEAR_FAR - _near_d) / (NEAR_FAR - NEAR_CLOSE), 0.0, 1.0)
	tension = move_toward(tension, 0.0 if (quiet or restful or fight) else tens_t, dt / (2.5 if tens_t > tension else 5.0))
	combat = move_toward(combat, 0.0 if themed or now < silence_until else (1.0 if fight else 0.0), dt / (1.0 if fight else 5.0))
	hot = move_toward(hot, heat if fight and not themed else 0.0, dt / 2.0)
	aftermath = move_toward(aftermath, 1.0 if now < _after_until and not fight and not quiet else 0.0, dt / 3.0)
	rest = move_toward(rest, 1.0 if restful and not quiet else 0.0, dt / 4.0)
	_cue_k = move_toward(_cue_k, 1.0 if (now < _cue_until and not quiet) else 0.0, dt / (1.5 if now < _cue_until else 3.0))
	if _cue_k <= 0.0 and now >= _cue_until:
		cue_kind = ""
	if cue_kind == "dread":
		tension = maxf(tension, 0.85 * _cue_k)
	elif cue_kind == "grief":
		aftermath = maxf(aftermath, _cue_k)
	_combat_duck_t -= dt
	if combat > 0.5 and _combat_duck_t <= 0.0:
		var md := get_tree().get_first_node_in_group(&"mix_director") as MixDirector
		if md != null:
			md.priority("combat")                       # combat outranks the beds: the ambience steps down while the fight is on
		_combat_duck_t = 5.0
	state = "boss" if themed else ("combat" if combat > 0.3 else ("tension" if tension > 0.3 else ("aftermath" if aftermath > 0.3 else ("rest" if rest > 0.5 else "explore"))))
	var bed := (1.0 - combat) * (1.0 - tension * 0.6) * (1.0 - aftermath) * quiet_k * (0.0 if themed else 1.0)
	if _use_suite:
		_drive_suite(dt, bed)
		return
	_stems_off = false
	_level("tension", maxf(tension, 0.3 * wx_dread * (0.0 if (fight or themed or restful) else 1.0)) * quiet_k)
	_level("combat_lo", combat * quiet_k)
	_level("combat_hi", hot * combat * quiet_k)
	_level("aftermath", aftermath * quiet_k)
	var c := Reg.clock
	var dusk := 1.0 - smoothstep(0.1, 0.3, c)
	var late := smoothstep(0.5, 0.62, c) * (1.0 - smoothstep(0.84, 0.92, c))
	var dawn := smoothstep(0.88, 0.97, c)
	var hour := maxf(dusk, maxf(late, dawn))
	_level("hour_dusk", bed * dusk)
	_level("hour_late", bed * late)
	_level("hour_dawn", bed * dawn)
	for a in 3:
		var id := "act%d" % (a + 1)
		_level(id, bed * (1.0 + rest * 0.5) * (1.0 - 0.5 * hour) if act == a + 1 else 0.0)
	_level("ending", bed * (1.0 + rest * 0.5) if act == 0 else 0.0)
	_motifs(dt, now, quiet)


## The composed suite and region piece, driven by the same states the synth stems use.
var _stems_off := false                                          ## the synth stems are stopped (the composed suite is playing)


func _drive_suite(dt: float, bed: float) -> void:
	if not _stems_off:
		_stems_off = true
		for id: String in _players:                              # the synth stems step out (their files stay cached for the fallback), once: nothing restarts them while the suite plays
			_level(id, 0.0)
	_clock += dt
	var region := String(REGION_OF.get(ambience.scape if ambience != null else "village", ""))
	if not MusicBank.available(region):
		region = ""
	# an interior (a hall, a crypt, a cave) with nothing hostile near has a piece of its own; a fight or a close foe sends the act's suite back
	var room := String(ambience.reverb_zone) if ambience != null else ""
	var room_id := String(INTERIOR_PIECE.get(room, ""))
	if room_id != "" and not bool(_suites.ready_for(room_id)):
		room_id = ""
	var calm := combat < 0.2 and tension < 0.35 and bed > 0.2
	_interior_k = move_toward(_interior_k, 1.0 if (room_id != "" and calm) else 0.0, dt / 2.5)
	interior = room_id if (room_id != "" and (calm or _interior_k > 0.0 and combat < 0.2 and tension < 0.5)) else ""
	if interior != "":
		region = ""
	# the act's bed breathes: a long swell and a long hush, so it is never a wall (the regions' pieces carry their own silences);
	# a cutscene's "bed" cue holds it at the top of the breath
	var breath := 0.18 + 0.82 * smoothstep(-0.25, 0.55, sin(_clock * TAU / 105.0))
	if cue_kind == "bed":
		breath = lerpf(breath, 1.0, _cue_k)
	var explore := bed * (1.0 + rest * 0.4)
	var region_on: bool = _suites.region_step(region, explore * (1.0 - wx_storm) if region != "" else 0.0, dt)       # no region piece begins in a storm
	var k_bed := explore * breath if (region == "" and interior == "") else 0.0
	var rest_k := rest * quiet_k
	var qk := quiet_k
	if interior != "":                                           # the room's piece: its three stems, steadier than the breath (a room has no weather)
		var k_in := explore * (0.55 + 0.45 * breath)
		_suites.drive(interior, {"bed_low": k_in, "bed_mid": k_in * 0.9, "bed_high": k_in})
		composed = true
		if _motif.playing:
			_motif.stop()
		return
	# the hours: the suite is thin at dusk (the middle drawn back, the melody forward), deepest at deep night (the floor up, the top sparse), and brightens
	# toward dawn (the high bed up, the floor easing). The same night clock the synth stems read (Reg.clock; dusk, late, dawn as in _process).
	var hc := Reg.clock
	var h_dusk := 1.0 - smoothstep(0.1, 0.3, hc)
	var h_late := smoothstep(0.5, 0.62, hc) * (1.0 - smoothstep(0.84, 0.92, hc))
	var h_dawn := smoothstep(0.88, 0.97, hc)
	var m_low := (1.0 - 0.3 * h_dusk + 0.2 * h_late - 0.25 * h_dawn) * (1.0 + 0.25 * wx_storm)
	var m_mid := 1.0 - 0.45 * h_dusk - 0.1 * h_dawn
	var m_high := (1.0 + 0.1 * h_dusk - 0.35 * h_late + 0.45 * h_dawn) * (1.0 - 0.6 * wx_storm) * (1.0 + 0.35 * wx_wonder)
	var dread := 0.3 * wx_dread * (1.0 - combat) * (1.0 - rest)
	_suites.drive(SUITE_OF_ACT[act] if _hold_suite == "" else _hold_suite, {
		"bed_low": maxf(k_bed * m_low, rest_k * REST_LOW), "bed_mid": maxf(k_bed * 0.9 * m_mid, rest_k * REST_MID), "bed_high": k_bed * m_high * (1.0 - rest * 0.6),
		"tension": maxf(tension, dread) * qk, "combat_lo": combat * qk, "combat_hi": hot * combat * qk, "aftermath": aftermath * qk, "rest": rest_k},
		String(_suites.voice_id).begins_with("interior_") and (combat > 0.05 or tension > 0.3))      # a fight in a room: the act's suite at once, not on the room's bar line
	composed = true
	if (region_on or _use_suite) and _motif.playing:
		_motif.stop()


func _level(id: String, k: float) -> void:
	var p: AudioStreamPlayer = _players[id]
	if k <= 0.012:
		if p.playing:
			p.stop()
		return
	if p.stream == null:
		var s := Stems.stream(id)
		if s == null:
			return
		p.stream = s
	p.volume_db = float(DB[id]) + linear_to_db(k)
	if not p.playing:
		p.play(_rng.randf() * p.stream.get_length())


## The nearest awake hostile, and the act (after a fight or a boss the act may have turned).
func _sense() -> void:
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if pl == null:
		return
	var p := pl.global_position
	var best := 999.0
	for n3 in FoeIndex.around(get_tree(), p, 0.0):                # every awake foe is in it (and a few resting: skipped)
		if not n3.is_inside_tree() or not n3.can_process() or n3.is_queued_for_deletion():
			continue
		if n3 is Enemy and not (n3 as Enemy).is_alert():
			continue                                              # awake but unaware of him (the HUD's threat cues read the same state)
		best = minf(best, n3.global_position.distance_to(p))
	_near_d = best
	_wx_want = Vector3(_wx_max(STORMS), _wx_max(DREADS), _wx_max(WONDERS))
	_act_n = (_act_n + 1) % 5
	if _act_n == 0:                                    # every fifth tick, not a window of the wall clock: a tick keeps its phase, and four in ten never fell in it
		_refresh_act()
	var was := _use_suite
	var suite_ready := _suites != null and bool(_suites.ready_for(SUITE_OF_ACT[act]))
	# the act turned and its suite is still loading: the one sounding carries on until it is ready (then the bar-line hand-over)
	_hold_suite = String(_suites.voice_id) if (not suite_ready and _suites != null and String(_suites.voice_id) != "" and _use_suite) else ""
	_use_suite = suite_ready or _hold_suite != ""
	if _use_suite != was and ambience != null and ambience.music != null:
		ambience.music.set("composed", _use_suite)         # the generative lyre and pads step aside while the composed score plays
	if not _use_suite:
		composed = false


## The strongest weight among `ids` at the camera now.
static func _wx_max(ids: Array) -> float:
	var m := 0.0
	for id: String in ids:
		m = maxf(m, WxState.get_w(id))
	return m


## A great one is engaged: the suite of the act that follows its fall is loaded now, so the act's turn has its music ready.
func _preload_next() -> void:
	var nxt := clampi(act + 1, 1, 3) if act > 0 else 0
	MusicBank.preload_async(SUITE_OF_ACT[nxt])
	if act >= 3:
		MusicBank.preload_async(SUITE_OF_ACT[0])


func _family() -> String:
	var sc := ambience.scape if ambience != null else "village"
	return String(SCAPE_FAMILY.get(sc, "village"))


func _motifs(dt: float, _now: int, quiet: bool) -> void:
	if quiet or tension > 0.15 or combat > 0.05 or aftermath > 0.1 or _motif.playing:
		return
	_motif_t -= dt
	if _motif_t > 0.0:
		return
	_motif_t = _rng.randf_range(70.0, 120.0)
	var id := "motif_" + _family() if (_rng.randf() < 0.55 or act == 0) else "motif_act%d" % act
	var s := Stems.stream(id)
	if s == null:
		return
	_motif.stream = s
	_motif.play()
