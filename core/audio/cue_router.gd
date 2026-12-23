extends Node
## The game's events as sound. Everything the rework adds that happens *because of* something (a blow, a cast, a fire, a boss, the
## eclipse) is wired here, once, so no gameplay script grows an audio call and every cue is throttled in one place.
##   combat   a crit's shimmer, a school's colour under the hit (ember crackle, umbral swell, light chime), a kill's low flourish
##   the body the wanderer's own hurt (weight by the blow), the gloom's heartbeat as it fills past 80%, being hollowed (a defeat)
##   tells    an interruptible wind-up rises bright, an unbreakable one rises low, a broken cast snaps
##   fires    a kindled fire breathes in; a beacon tower roars once (a horn, a bell, a choir) and the music steps back for it
##   items    a pickup's pluck, the ash's grain; a quest step's tick
##   bosses   each great one's intro on engage, a cue as its phase turns, its death and the stinger after it (the act's bell peal for
##            the three of the story, a plainer one for the rest); the music and beds duck under every stinger
##   night    the eclipse's three cues (the approach, the totality, the return; the score falls silent in the totality), moths
##            fluttering at the lit fire the wanderer stands near, fog breathing across the fen's low ground
##   camp     the rite's settling pad and its dawn bell (CampRite, found as it enters the tree)
## No class_name.

const CueBank := preload("res://core/audio/cue_bank.gd")
const MixDirector := preload("res://core/audio/mix_director.gd")
const Soundstage := preload("res://core/audio/soundstage.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const Days := preload("res://core/story/days.gd")
const ScoreDirector := preload("res://core/audio/score_director.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")
const Danger := preload("res://core/life/encounters/danger.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const DrainBeat := preload("res://core/story/drain_beat.gd")
const NodeHooks := preload("res://core/util/node_hooks.gd")

const FOG_SCAPES := ["fen", "tally", "mere", "reedmere", "stillwater", "nave", "sorrow"]
const MAIN_BOSSES := ["thornwarden", "bone_abbot", "ascended_warden"]
## The composed stingers are 10-25 s long and each in its own key: one sounds at a time, and only a weightier one takes over from it.
const STING_RANK := {"stinger_quest": 1, "stinger_discovery": 2, "stinger_victory": 3, "stinger_act": 4, "stinger_defeat": 5, "stinger_credits": 6}
## The small sounds of a room with rock or stone over it (Ambience.reverb_zone); any other room (a taproom, a cottage) has none.
const ROOM_DETAILS := {"hall": ["stone_tick"], "cave": ["stone_tick"], "crypt": ["bone_settle", "stone_tick"], "ossuary": ["bone_settle", "stone_tick", "chime_far"]}

var ambience: Ambience
var stage: Node

var _last := {}                     ## throttle key -> msec
var _boss: Node = null
var _boss_id := ""
var _boss_phase := 0
var _room := ""
var _room_door := false             ## the room the wanderer is in was entered through a door (its leaving is a door too)
var _wet := false
var _region := ""
var _night := -1
var _credits := false
var _fight := false
var _e_state := 0                   ## 0 none, 1 warned, 2 totality, 3 returned
var _tick := 0.0
var _moth_t := 4.0
var _fog_t := 50.0
var _braziers: Array = []
var _scan_t := 0.0
var _heart_t := 0.0
var _detail_t := 20.0
var _gloom_k := 0.0
var _held := {}                     ## status id -> stacks on the wanderer, as last told
var _sting: AudioStreamPlayer       ## the composed stinger sounding (or the last one, freed)
var _sting_rank := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_tick = TickPhase.first(self, 0.25)       # its own frame, apart from the other audio ticks
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 8821
	Events.combat_damage.connect(_on_damage)
	Events.enemy_killed.connect(_on_killed)
	Events.player_hurt.connect(_on_hurt)
	Events.enemy_cast_started.connect(_on_cast)
	Events.enemy_cast_ended.connect(_on_cast_end)
	Events.brazier_kindled.connect(_on_kindled)
	Events.item_gained.connect(_on_item)
	Events.quest_changed.connect(_on_quest)
	Events.boss_engaged.connect(_on_boss)
	Events.boss_slain.connect(_on_slain)
	Events.hollowed.connect(_on_hollowed)
	Events.gloom_tide.connect(_on_tide)
	Events.proc_triggered.connect(_on_proc)
	Events.toast.connect(_on_toast)
	Events.respawned.connect(func(_at: Vector3) -> void: CueBank.play(self, "respawn_breath", 0.0))
	Events.seal_progress.connect(func(_id: String, _c: int, _t: int) -> void:
		if _gate("sealtick", 0.25):
			CueBank.play(self, "seal_tick", 0.0))
	Events.seal_broken.connect(func(_id: String) -> void: CueBank.play(self, "seal_break", 0.0))
	Events.fire_travelled.connect(func(_a: String, _b: String) -> void:
		CueBank.play(self, "fire_whoosh", 0.0)
		CueBank.play(self, "toll_grains", 0.0))
	Events.status_changed.connect(_on_status)
	Events.region_discovered.connect(func(_id: String, kind: String) -> void:       # new ground inked on the map: a soft scratch and two plucks
		if _gate("inked", 3.0):
			CueBank.play(self, "landmark_inked", 0.0)
		if kind == "region" and _gate("found", 60.0):  # a whole new country: "A Place Found" (14.5 s), composed and never wired
			_stinger("stinger_discovery", 12.5))
	Events.skill_failed.connect(func(_id: StringName, _r: String) -> void:
		if _gate("denied", 0.4):
			CueBank.play(self, "ui_deny", 0.0))
	Events.world_event.connect(func(_id: String, phase: String, _at: Vector3) -> void:
		if phase == "warn" and _gate("evwarn", 4.0):
			CueBank.play(self, "event_warn", 0.0))
	Events.gloom_changed.connect(func(v: float, m: float) -> void: _gloom_k = v / maxf(m, 0.001))
	NodeHooks.watch(self, CampRite, _on_node)       # checked natively (is_instance_of): no script call for other nodes (perf audit PERF-8)


## False when the same key sounded less than `gap` seconds ago (and stamps it otherwise).
func _gate(key: String, gap: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -100000)) < int(gap * 1000.0):
		return false
	_last[key] = now
	return true


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D


func _mix() -> MixDirector:
	return get_tree().get_first_node_in_group(&"mix_director") as MixDirector


# --- combat --------------------------------------------------------------------------------------------

func _on_damage(_target: Node, amount: float, crit: bool, school: StringName, at: Vector3) -> void:
	if not at.is_finite():
		return
	if crit and _gate("crit", 0.12):
		CueBank.play_at("crit_shimmer", at, 0.0)
	# 14 Dec: the level by the blow's tier, the hitstop's and the impact's (enemy.gd: under 1.5, under 3.0, heavier). It assumed a
	# blow of ~12, but a real one is 1-8: every school cue sat at the -6 dB floor and the umbral one (8 and up) never played.
	var tier := 0 if amount < 1.5 else (1 if amount < 3.0 else 2)
	var cue := ""
	match school:
		&"ember":
			cue = "school_ember"
		&"umbral":
			cue = "school_umbral" if tier == 2 else ""        # the void's weight is for the heavy blows only
		&"light":
			cue = "school_light"
	if cue != "" and _gate("school_" + cue, 0.16):
		CueBank.play_at(cue, at, [-5.0, -2.0, 1.0][tier])


## Lines the world seat's places say through the toast are heard as well: a Wardens' beacon catching rings its horn, the last one lights the Line.
func _on_toast(text: String) -> void:
	if text.begins_with("The beacon catches") and _gate("wbeacon", 1.0):
		var pl := _player()
		if pl != null:
			CueBank.play_at("beacon_light", pl.global_position + Vector3.UP * 3.0, -2.0)
	elif text.begins_with("The last beacon takes") or text.begins_with("The Line burns"):
		if _ring_stinger("stinger_victory", -2.0):
			_stinger_room("stinger_victory", -9.0, -6.0)


## A status taken on: a buff chimes, a debuff drags (on the wanderer only; foes have their own reads). Once as it comes, once as a
## stacking one fills; never for a refresh (every bolt that landed renewed Resonance, and a fight was a hundred chimes).
func _on_status(target: Node, id: StringName, stacks: int, _time: float) -> void:
	if not target is Player:
		return
	var had := int(_held.get(id, 0))
	_held[id] = stacks
	var def: Dictionary = CombatState.DEFS.get(id, {})
	if stacks <= had or (had > 0 and stacks < int(def.get("max", 1))) or not _gate("status_%s" % id, 0.5):
		return
	var kind := String(def.get("kind", &"buff"))
	CueBank.play(self, "status_debuff" if kind == "debuff" else "status_buff", 0.0)


## A parry rings, a dodge is cloth on the air, a riposte shimmers: the wanderer's own reads, under the library takes.
func _on_proc(_id: StringName, reason: StringName) -> void:
	var pl := _player()
	if pl == null:
		return
	match reason:
		&"parry":
			if _gate("parry", 0.15):
				CueBank.play_at("parry_spark", pl.global_position + Vector3.UP * 1.2, 0.0)
		&"dodge":
			if _gate("dodge", 0.15):
				CueBank.play_at("dodge_cloth", pl.global_position + Vector3.UP, 0.0)
		&"riposte":
			if _gate("riposte", 0.15):
				CueBank.play_at("crit_shimmer", pl.global_position + Vector3.UP * 1.4, -2.0)


func _on_killed(enemy: Node) -> void:
	if enemy is Node3D and _gate("kill", 0.3):
		CueBank.play_at("kill_flourish", (enemy as Node3D).global_position + Vector3.UP, 0.0)


func _on_hurt(amount: float, _from: Vector3) -> void:
	if _gate("hurt", 0.3):
		# 14 Dec: a plain strike takes ~25 (6 and 18 put every blow in "heavy"): light under 20, the body's under 40, heavy past it,
		# and the level climbs over the whole span to 70 (a great one's slam)
		var cue := "hurt_light" if amount < 20.0 else ("hurt_body" if amount < 40.0 else "hurt_heavy")
		CueBank.play(self, cue, -10.0 + 8.0 * clampf(amount / 70.0, 0.0, 1.0))       # under the wanderer's own hurt take: it adds weight, it does not repeat it


func _on_cast(enemy: Node, _cast: String, _time: float, interruptible: bool) -> void:
	if not enemy is Node3D or not _gate("tell_%d" % enemy.get_instance_id(), 0.8):
		return
	var at := (enemy as Node3D).global_position + Vector3.UP * 1.4
	CueBank.play_at("tell_windup" if interruptible else "tell_heavy", at, 0.0)



func _on_cast_end(enemy: Node, _cast: String, interrupted: bool) -> void:
	if interrupted and enemy is Node3D and _gate("tellbreak", 0.2):
		CueBank.play_at("tell_break", (enemy as Node3D).global_position + Vector3.UP * 1.4, 0.0)


# --- fires, items, the story ---------------------------------------------------------------------------

func _on_kindled(b: Node3D) -> void:
	if b == null or not is_instance_valid(b):
		return
	var nm := (String(b.name) + String(b.get_meta(&"map_label", ""))).to_lower()
	if nm.contains("beacon") or nm.contains("spire"):
		CueBank.play_at("beacon_light", b.global_position + Vector3.UP * 2.0, 0.0)
		var md := _mix()
		if md != null:
			md.stinger(-9.0, -6.0, 3.0, 2.5)
	else:
		CueBank.play_at("kindle_breath", b.global_position + Vector3.UP * 0.6, 0.0)


func _on_item(id: String, amount: int, _total: int) -> void:
	if amount > 0 and _gate("item", 0.12):
		# a relic or a great one's trophy rings its own three bells (the cue was in the bank and nothing played it)
		var rare := String(ItemDB.def(id).get("relic", "")) != "" or ItemDB.BOSS_TROPHY.values().has(id)
		CueBank.play(self, "pickup_rare" if rare else ("ash_gain" if id == "grave_ash" else "pickup"), 0.0)


func _on_quest(_id: String, step: int, done: bool) -> void:
	if not done and step > 0 and _gate("qstep", 0.6):
		CueBank.play(self, "quest_step", 0.0)
	elif done and _gate("qdone", 30.0):              # a task handed in: its composed stinger ("A Step", 10.7 s), never wired
		if not _stinger("stinger_quest", 9.0):
			CueBank.play(self, "quest_step", 0.0)


## Sound a composed stinger unless one of its rank or higher is sounding; a lesser one fades under it. False when it gave way.
func _ring_stinger(id: String, db: float) -> bool:
	var rank := int(STING_RANK[id])
	if is_instance_valid(_sting) and _sting.playing:
		if rank <= _sting_rank:
			return false
		var tw := _sting.create_tween()
		tw.tween_property(_sting, "volume_db", -60.0, 1.5)
		tw.tween_callback(_sting.queue_free)
	_sting = CueBank.play(self, id, db)
	_sting_rank = rank
	return true


## A composed stinger under the score: quiet, and the music ducked for as long as it sounds (they are in their own key).
func _stinger(id: String, hold: float) -> bool:
	if not _ring_stinger(id, -4.0):
		return false
	var md := _mix()
	if md != null:
		md.stinger(-9.0, -6.0, hold, 2.5)
	return true


## A stinger's room for as long as it sounds: the beds stay down until 2 s before it ends and come back over its tail (never
## under 3 s, a synth stand-in's hold). The composed ones run 23-25 s: their 3-6 s holds let the score back under most of them.
func _stinger_room(id: String, db_music: float, db_amb: float) -> void:
	var s := CueBank.stream(id)
	var md := _mix()
	if md != null:
		md.stinger(db_music, db_amb, maxf(s.get_length() - 2.0, 3.0) if s != null else 3.0, 3.0)


# --- the great ones -------------------------------------------------------------------------------------

func _on_boss(b: Node, _title: String) -> void:
	_boss = b
	_boss_id = String(b.get_meta(&"boss_id", "")) if b != null else ""
	_boss_phase = int(b.get("phase")) if b != null and "phase" in b else 0
	if _boss_id != "" and CueBank.has("boss_%s_intro" % _boss_id):
		CueBank.play(self, "boss_%s_intro" % _boss_id, 0.0)


func _on_slain(id: String) -> void:
	if CueBank.has("boss_%s_death" % id):
		CueBank.play(self, "boss_%s_death" % id, 0.0)
	get_tree().create_timer(2.4, true).timeout.connect(func() -> void:
		var sid := "stinger_act" if MAIN_BOSSES.has(id) else "stinger_victory"
		if _ring_stinger(sid, 0.0):
			_stinger_room(sid, -14.0, -9.0))               # (the 6 s below is the death cue's; the stinger sounds to 25-27 s)
	var md := _mix()
	if md != null:
		md.stinger(-14.0, -9.0, 6.0, 3.0)
	_boss = null
	_boss_id = ""


func _on_hollowed() -> void:
	if _ring_stinger("stinger_defeat", 0.0):
		_stinger_room("stinger_defeat", -12.0, -8.0)


func _on_tide(on: bool) -> void:
	if on:
		if not DrainBeat.staged:                       # the opening's drain is a story beat with its own stroke (bell_voice.gd), not the tide's tell (ST-17)
			CueBank.play(self, "gloom_tide", 0.0)      # its own sound (30 Nov, WX-16: it was a foe's heavy wind-up, tell_heavy)
		var md := _mix()
		if md != null:
			md.duck_ambience(-5.0, 4.0, 3.0)


# --- the night ------------------------------------------------------------------------------------------

func _on_node(n: Node) -> void:
	if n is CampRite:
		CueBank.play(self, "camp_begin", 0.0)
		(n as CampRite).ended.connect(func(rested: bool) -> void:
			if rested:
				CueBank.play(self, "camp_end", 0.0))


func _process(dt: float) -> void:
	# Under a pausing panel the heart, the moths, the small things and the fog hold their breath: the pooled voices are paused with the
	# world, so every cue asked for behind a menu waited in one and all of them sounded together as it closed.
	var paused := get_tree().paused
	# the gloom's heart: past 80% it beats, faster and louder as it fills
	if _gloom_k > 0.8 and not paused:
		_heart_t -= dt
		if _heart_t <= 0.0:
			_heart_t = 1.5 - _gloom_k * 0.6
			CueBank.play(self, "gloom_heart", -8.0 + (_gloom_k - 0.8) * 40.0)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = TickPhase.next(_tick, 0.25)
	_poll_boss()
	_poll_fight()
	_poll_eclipse()
	_poll_room()
	_poll_world()
	if paused:
		return
	_moths(0.25)
	_fog(0.25)
	_details(0.25)


## Wading into water, a night turning, the credits told: three small things read at the tick.
func _poll_world() -> void:
	var pl := _player()
	if pl != null:
		# (in the water, not over it: a bridge's deck, a dock, a leap or a cave under a pool is the same ground on the map)
		var at := pl.global_position
		var wet: bool = RealmLand.in_water(at.x, at.z) and at.y < RealmLand.water_y_at(at.x, at.z) + 0.1 and at.y > RealmLand.height_at(at.x, at.z) - 1.0
		if wet and not _wet and _gate("wade", 1.0):
			CueBank.play_at("wade_splash", pl.global_position, 0.0)
		_wet = wet
	if pl != null:
		var rid := String(RealmLayout.region_at(pl.global_position.x, pl.global_position.z).get("id", ""))
		if rid != _region:
			_region = rid
			if Danger.gear_note(pl.global_position) != "" and _gate("geargap", 45.0):
				CueBank.play(self, "gear_gap", 0.0)             # the ground wants more than the gear: a short, grave note
	var n := Days.current()
	if _night >= 0 and n > _night:
		CueBank.play(self, "night_turn", 0.0)
	_night = n
	var f: Variant = Travel.story.get("flags", {})
	var told := f is Dictionary and bool((f as Dictionary).get("credits_told", false))
	if told and not _credits:
		_ring_stinger("stinger_credits", 0.0)
	_credits = told


## Crossing into a room that has a door (the tavern, a zone registered with one) is a door: a creak and a latch behind, the other way a
## thud. A cave, a deep hall, the crypt and the Rift have no door to creak (30 Nov, WX-15).
func _poll_room() -> void:
	if ambience == null:
		return
	var z := ambience.reverb_zone
	if z == _room:
		return
	var was := _room
	var had_door := _room_door
	_room = z
	var pl := _player()
	_room_door = z == "tavern" or (pl != null and z != "" and AcousticZones.door_at(pl.global_position))
	if pl == null or _room_door == had_door:
		return
	# (30 Nov: a door plays on every change of door, not only to and from the open air: a doorway straight into a
	# doorless zone closed silently, and one door's room into the next played another open. The gate is spent only on a play.)
	if not _gate("door", 2.0):
		return
	if _room_door:
		CueBank.play_at("door_open", pl.global_position + Vector3.UP, -6.0, 1.0 if z == "tavern" else 0.8)
	else:
		CueBank.play_at("door_close", pl.global_position + Vector3.UP, -6.0, 1.0 if was == "tavern" else 0.8)


## A fight ducks the ambience a little (the beds step back so the blows read), and lets it back a few seconds after.
func _poll_fight() -> void:
	var sd := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
	var fighting := sd != null and sd.combat > 0.5
	if fighting and not _fight and _gate("fightduck", 5.0):
		var md := _mix()
		if md != null:
			md.duck_ambience(-3.0, 6.0, 3.0)
	_fight = fighting


func _poll_boss() -> void:
	if _boss == null or not is_instance_valid(_boss) or not "phase" in _boss:
		return
	var ph := int(_boss.get("phase"))
	if ph != _boss_phase:
		var was := _boss_phase
		_boss_phase = ph
		if was > 0 and ph > was and CueBank.has("boss_%s_phase" % _boss_id):
			CueBank.play(self, "boss_%s_phase" % _boss_id, -2.2)       # (on Combat since 9 Dec: 2.2 dB off is its old level at the default sliders)


func _poll_eclipse() -> void:
	if not Reg.enabled:
		return
	var e := Soundstage.eclipse_amount(Reg.clock)
	if _e_state == 0 and e > 0.03:
		_e_state = 1
		CueBank.play(self, "eclipse_warn", 0.0)
	elif _e_state == 1 and e >= 0.99:
		_e_state = 2
		CueBank.play(self, "eclipse_total", 0.0)
		var sd := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
		if sd != null:
			sd.silence(10.0)
		var md := _mix()
		if md != null:
			md.duck_ambience(-8.0, 9.0, 4.0)
	elif _e_state == 2 and e < 0.9:
		_e_state = 3
		CueBank.play(self, "eclipse_return", 0.0)


## Moths at a fire the wanderer stands near: a dry flicker of wings from the flame's height every few seconds.
func _moths(dt: float) -> void:
	_moth_t -= dt
	if _moth_t > 0.0:
		return
	_moth_t = _rng.randf_range(3.0, 7.0)
	var pl := _player()
	if pl == null:
		return
	_scan_t -= 1.0
	if _scan_t <= 0.0:
		_scan_t = 8.0
		_braziers.clear()
		for n: Node in get_tree().get_nodes_in_group(Groups.INTERACTABLE):
			if n is Brazier:
				_braziers.append(n)
	for b: Variant in _braziers:
		if is_instance_valid(b) and bool((b as Brazier).lit) and (b as Node3D).global_position.distance_to(pl.global_position) < 10.0:
			var off := Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(0.8, 1.8), _rng.randf_range(-0.8, 0.8))
			CueBank.play_at("moth_flutter", (b as Node3D).global_position + off, 0.0, _rng.randf_range(0.9, 1.15))
			return


## Small things by the hour and the region: a dawn chorus in the last tenth of the night, owls in its late hours, and by place a
## shutter, a far chime, a rockfall, bones settling, a gust. Never in a fight, the eclipse's totality or a heavy gloom; the birds and
## owls only as the weather lets them (WxState.life "birds", 30 Nov, WX-4: a dawn chorus sang in a thunderstorm, owls in hail).
func _details(dt: float) -> void:
	_detail_t -= dt
	if _detail_t > 0.0:
		return
	var c := Reg.clock
	var dawn := c > 0.9
	_detail_t = _rng.randf_range(5.0, 11.0) if dawn else _rng.randf_range(14.0, 32.0)
	var pl := _player()
	if pl == null or ambience == null or _gloom_k > 0.5 or _e_state == 2:
		return
	var sd := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
	if sd != null and (sd.combat > 0.1 or sd.tension > 0.3):
		return
	var family := String(ScoreDirector.SCAPE_FAMILY.get(ambience.scape, "village"))
	var picks: Array = []
	var room := ambience.reverb_zone
	if room != "" and room != "rift":                  # under a roof no bird sings and no gust blows, whatever country is overhead
		picks = ROOM_DETAILS.get(room, [])
	elif dawn and family != "crypt":
		picks = ["bird_a", "bird_b", "bird_c"]
	elif c > 0.55 and c < 0.88 and family in ["wood", "fen", "village"]:
		picks = ["owl_far", "owl_far", "wind_gust"]
	else:
		match family:
			"village":
				picks = ["shutter_creak", "chime_far", "wind_gust"]
			"wood":
				picks = ["stone_tick", "wind_gust", "owl_far"]
			"fen":
				picks = ["wind_gust", "chime_far", "owl_far"]
			"heights":
				picks = ["rockfall_far", "wind_gust", "stone_tick"]
			"crypt":
				picks = ["bone_settle", "stone_tick", "chime_far"]
	if picks.is_empty():
		return
	var cue := String(picks[_rng.randi() % picks.size()])
	if (cue.begins_with("bird") or cue.begins_with("owl")) and _rng.randf() > WxState.life("birds"):
		return
	var n := _rng.randi_range(2, 3) if dawn and cue.begins_with("bird") else 1
	for i in n:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(12.0, 30.0) if room == "" or room == "rift" else _rng.randf_range(4.0, 9.0)
		var at := pl.global_position + Vector3(cos(a) * d, _rng.randf_range(0.6, 5.0), sin(a) * d)
		get_tree().create_timer(0.4 + 0.7 * float(i) + _rng.randf() * 0.4, true).timeout.connect(func() -> void: CueBank.play_at(cue, at, 0.0, _rng.randf_range(0.92, 1.1)))


## Fog breathing over the fen's low ground (the drifting banks of night_life/fog_banks.gd): a long soft breath off to one side, only when
## there is fog to breathe (the front's mist, a fog bank or ghost mist, the fogbound night; 30 Nov, WX-4: it played on clear nights).
func _fog(dt: float) -> void:
	_fog_t -= dt
	if _fog_t > 0.0:
		return
	_fog_t = _rng.randf_range(45.0, 80.0)
	var pl := _player()
	if pl == null or ambience == null or ambience.reverb_zone != "" or not FOG_SCAPES.has(ambience.scape):
		return
	var mist := maxf(float(ambience.front_state().get("mist", 0.0)), maxf(WxState.get_w("fog_bank"), WxState.get_w("ghost_mist")))
	if maxf(mist, float(Reg.fx.get("fogbound", 0.0))) < 0.35:
		return
	var a := _rng.randf() * TAU
	CueBank.play_at("fog_breath", pl.global_position + Vector3(cos(a), 0.4, sin(a)) * 16.0, 0.0, _rng.randf_range(0.85, 1.1))
