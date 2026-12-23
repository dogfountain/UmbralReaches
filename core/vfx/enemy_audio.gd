class_name EnemyAudio
extends RefCounted
## What the dark's creatures sound like and how it is mixed.
##
## The takes are rendered by tools/gen_enemy_sfx.py (core/vfx/enemy_bank.gd lists them): per voice set
## (hollow, husk, crawler, shade, the seven great ones ...) idle / alert / windup / attack / hurt /
## stagger / die / flee (bosses: phase), 2-4 takes of each; footsteps by body type and ground; the hit
## materials (flesh, bone, chitin, stone, wood, ether); the wanderer's own parry, block and dodge.
##   say(set, act, at, owner, db, pitch, boss)   one voice, with picking, cooldowns, a cap and priorities
##   step(body, ground, at, owner, db, pitch)    a footfall
##   hit(material, at, dmg)                       what a blow sounds like landing on that body
##   kit(kind) / player(kind)                     a shared take (roar, block ...) / the wanderer's, round-robin
##
## Mix rules, so a big fight stays readable (the dark is the clock; sound makes the night tense, not loud):
##   - a take never plays twice in a row for its set and act; pitch and level drift a little every time
##   - one enemy may not repeat an act before OWNER_GAP, and a voice set not before SET_GAP (a pack never
##     speaks in unison); idle murmurs are capped at MAX_IDLE at once and are dropped far away
##   - a pool of POOL voices: when it is full the new sound takes the lowest-scored one only if it scores
##     higher (score = act priority + boss bonus - distance): a wind-up or a boss always wins, a far murmur never does
##   - 3D voices on the Voices bus (no compressor of their own, then SFX's, so the room reverb is theirs too), a
##     distance low-pass so the far ones are muffled, panning that reads in headphones, no doppler
##   - 14 Dec: voices and footfalls are occluded (a hill or a wall between: Occlusion.db, quieter and duller) and faded toward their
##     reach (Sfx.edge_db) as the shared pool's one-shots are; a voice carries REACH (Sfx's own for the creature takes, 55 m), not 40 m
##     with a dead stop there
## Nothing runs per frame; nothing is built at runtime but the players; streams load on first use.

const Bank := preload("res://core/vfx/enemy_bank.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
const Foley := preload("res://core/vfx/foley.gd")
const Occlusion := preload("res://core/audio/occlusion.gd")

const POOL := 14
const STEP_POOL := 8
const MAX_IDLE := 2
const VOICES_BUS := &"Voices"
const TRIM_DB := 2.0                       ## the takes are RMS-matched around -19 dBFS; the call sites were tuned for hotter synth
const ALIAS := {"tell": "windup", "call": "alert"}
const PRIORITY := {"phase": 7, "windup": 6, "attack": 5, "die": 5, "stagger": 5, "alert": 4, "hurt": 3, "flee": 2, "idle": 0}
const OWNER_GAP := {"idle": 3.0, "alert": 2.0, "windup": 0.15, "attack": 0.1, "hurt": 0.6, "stagger": 0.6, "die": 0.0, "flee": 1.2, "phase": 0.0}
const SET_GAP := {"idle": 0.5, "alert": 0.35, "windup": 0.08, "attack": 0.06, "hurt": 0.09, "stagger": 0.2, "die": 0.05, "flee": 0.4, "phase": 0.0}
## a voice this far from the listener (idle only) is not worth a voice
const IDLE_RANGE := 26.0
const STEP_RANGE := 20.0
const REACH := 55.0                        ## m: a creature's voice (Sfx.REACH for res://art/audio/enemy/: its blows and its cries carry alike)
const BOSS_REACH := 70.0
## 14 Dec: the step takes' own levels by body (RMS: heavy -19.8 dBFS, bare -27.9, shuffling -28.0, bony -31.0, chitin -33.7,
## skittering -35.8): a bulwark's tread drowned the fight and a crawler's skitter was lost under it. Heavy down 6 dB, the chitin
## and the skittering up 6, the bony matched to the bare.
const STEP_TRIM := {"heavy": -6.0, "chitin": 6.0, "skittering": 6.0, "bony": 3.0}
## ... and the light bodies' takes on stone are fainter still than on turf (loudest 50 ms: skittering -38.5 against -30, chitin -33
## against -27, bony -29 against -25): a crawler came over a crypt's flags, where most of them live, with no skitter to warn of it.
const STEP_TRIM_STONE := {"skittering": 15.0, "chitin": 11.0, "bony": 6.0}
## what a creature stops saying when it dies, reels or turns to run: a wind-up take runs up to 1.9 s and roared on over its own death cry
const CUT_BY := ["die", "stagger", "flee"]
const CUT := ["windup", "attack", "idle"]
## how a body of each voice set walks (enemy.gd step_body() overrides per kind)
const BODY := {"hollow": "bare", "gaunt": "shuffling", "husk": "heavy", "bulwark": "heavy", "gurgle": "bare", "leaper": "bare",
	"chanter": "shuffling", "tollman": "heavy", "quiller": "bony", "ossuant": "bony", "crawler": "skittering", "burrower": "chitin",
	"shade": "", "cinder": "shuffling", "thorn": "heavy", "abbot": "bony", "warden": "heavy", "brood": "chitin",
	"reliquary": "bony", "anchoress": "shuffling", "hierarch": "heavy"}
## the ground (Foley.surface_at's vocabulary, the wanderer's and the horse's: 14 Dec, the dry fen splashed as water and bare crag was
## turf) -> the step takes there are (grass, stone, wood, water)
const SURF_MAP := {&"grass": "grass", &"leaves": "grass", &"mud": "grass", &"fen": "grass", &"ash": "grass", &"snow": "grass", &"road": "grass",
	&"water": "water", &"stone": "stone", &"salt": "stone", &"ice": "stone", &"wood": "wood"}

static var _streams := {}                  ## path -> AudioStream
static var _last := {}                     ## "set/act" -> index of the take played last
static var _voices: Array[AudioStreamPlayer3D] = []
static var _meta: Array = []               ## per voice: [started msec, score, act, owner id]
static var _steps: Array[AudioStreamPlayer3D] = []
static var _step_started := PackedInt64Array()
static var _owner_t := {}                  ## "owner/act" -> msec it may speak again
static var _set_t := {}                    ## "set/act" -> msec
static var _surf_cache := {}               ## owner id -> [msec, surface]
static var voices_played := 0              ## tests and --sfx-trace
static var voices_dropped := 0


static func _load(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


## A take loaded ahead (audio_prefetch.gd): the first time it plays reads nothing from disk.
static func keep(path: String, s: AudioStream) -> void:
	if s != null and not _streams.has(path):
		_streams[path] = s


## A take index for (key, count) that is not the one played last.
static func _pick(key: String, count: int) -> int:
	if count <= 1:
		return 0
	var i := randi() % count
	if i == int(_last.get(key, -1)):
		i = (i + 1 + randi() % (count - 1)) % count
	_last[key] = i
	return i


static func _cam_pos(tree: SceneTree) -> Vector3:
	var cam := tree.root.get_camera_3d()
	return cam.global_position if cam != null else Vector3.INF


## One creature voice. `act`: idle, alert (call), windup (tell), attack, hurt, stagger, die, flee, phase.
## Returns true when a take was started (false: unknown set, on cooldown, too far, or out-prioritised).
static func say(voice_set: String, act: String, at: Vector3, owner_id: int, db := 0.0, pitch := 1.0, boss := false) -> bool:
	act = String(ALIAS.get(act, act))
	var acts: Dictionary = Bank.SETS.get(voice_set, {})
	var count := int(acts.get(act, 0))
	if count <= 0 or not at.is_finite():
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null or not tree.current_scene.is_inside_tree():
		return false
	var now := Time.get_ticks_msec()
	var okey := "%d/%s" % [owner_id, act]
	if now < int(_owner_t.get(okey, 0)):
		return false
	pitch = pow(maxf(pitch, 0.1), 0.35)         # a size factor from the call site, eased: the takes carry their own pitch
	var skey := voice_set + "/" + act
	if now < int(_set_t.get(skey, 0)):
		return false
	var cam := _cam_pos(tree)
	var dist := cam.distance_to(at) if cam.is_finite() else 0.0
	var reach := BOSS_REACH if boss else REACH
	if dist > reach or (act == "idle" and dist > IDLE_RANGE):
		return false
	if CUT_BY.has(act):
		for i in _voices.size():
			if is_instance_valid(_voices[i]) and _voices[i].playing and int(_meta[i][3]) == owner_id and CUT.has(_meta[i][2]):
				_fall(_voices[i])
	var score := float(PRIORITY.get(act, 1)) * 10.0 + (30.0 if boss else 0.0) - dist * 0.5
	var slot := _slot(tree.current_scene, now, score, act)
	if slot < 0:
		voices_dropped += 1
		return false
	_owner_t[okey] = now + int(float(OWNER_GAP.get(act, 0.2)) * 1000.0 * randf_range(0.85, 1.4))
	_set_t[skey] = now + int(float(SET_GAP.get(act, 0.1)) * 1000.0)
	if _owner_t.size() > 512:
		_owner_t.clear()
	var s := _load("res://art/audio/enemy/%s/%s_%d.wav" % [voice_set, act, _pick(skey, count)])
	if s == null:
		return false
	var p := _voices[slot]
	p.stream = s
	p.pitch_scale = maxf(pitch * randf_range(0.9, 1.1), 0.2)
	p.unit_size = 10.0 if boss else 5.5
	p.max_distance = reach + 4.0                # the engine's cut just past the reach: the edge fade has taken it by then
	var occ := _occ(tree, at)
	p.attenuation_filter_cutoff_hz = (6800.0 if boss else 4800.0) if occ <= 0.0 else 1600.0
	p.global_position = at
	_meta[slot] = [now, score, act, owner_id]
	var lvl := db + TRIM_DB + randf_range(-1.2, 0.6) - occ + Sfx.edge_db(dist, reach)
	_rise(p, lvl)
	p.play()
	_late(tree, p, at, lvl)
	voices_played += 1
	CueBank.family(voice_set, act, at, db)          # the family's own character under the library take (cue bank, off-thread)
	return true


## A pool slot for a sound of this score: a free one, else the lowest-scored busy one if it scores lower than
## the newcomer. -1 = drop the newcomer.
static func _slot(host: Node, now: int, score: float, act: String) -> int:
	if not _voices.is_empty():
		for v in _voices:
			if not is_instance_valid(v) or v.get_parent() != host:
				_forget(host)
				break
	while _voices.size() < POOL:
		var p := AudioStreamPlayer3D.new()
		p.name = "EnemyVoice%d" % _voices.size()
		p.bus = VOICES_BUS if AudioServer.get_bus_index(VOICES_BUS) >= 0 else &"SFX"
		p.max_db = 6.0
		p.panning_strength = 1.2
		p.attenuation_filter_db = -20.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.area_mask = 0                             # no Area3D in the game overrides a bus or adds reverb: no area lookup each tick it plays
		host.add_child(p)
		_voices.append(p)
		_meta.append([0, -1000.0, "", 0])
	if act == "idle":                               # (counted before a free slot is taken: a sleeping camp mutters by one or two, not all at once)
		var idles := 0
		for i in POOL:
			if _voices[i].playing and String((_meta[i] as Array)[2]) == "idle":
				idles += 1
		if idles >= MAX_IDLE:
			return -1
	var worst := -1
	var worst_score := 1.0e9
	for i in POOL:
		if not _voices[i].playing:
			return i
		var sc := float((_meta[i] as Array)[1])
		if sc < worst_score or (sc == worst_score and int((_meta[i] as Array)[0]) < int((_meta[worst] as Array)[0])):
			worst_score = sc
			worst = i
	return worst if score > worst_score else -1


static func _forget(host: Node) -> void:
	for v in _voices:
		if is_instance_valid(v) and v.get_parent() == host:
			v.queue_free()
	_voices.clear()
	_meta.clear()
	for v in _steps:
		if is_instance_valid(v) and v.get_parent() == host:
			v.queue_free()
	_steps.clear()
	_step_started.clear()


## A footfall. `body`: bare / bony / chitin / heavy / shuffling / skittering. `surface` is the ground's vocabulary (SURF_MAP:
## Foley.surface_at's, and the Player's fen). Its level is trimmed per body (STEP_TRIM).
static func step(body: String, surface: StringName, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if body == "" or not at.is_finite():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null or not tree.current_scene.is_inside_tree():
		return
	var cam := _cam_pos(tree)
	var dist := cam.distance_to(at) if cam.is_finite() else 0.0
	if dist > STEP_RANGE:
		return
	var surf := String(SURF_MAP.get(surface, "grass"))
	var takes: Dictionary = Bank.STEPS.get(body, {})
	var count := int(takes.get(surf, 0))
	if count <= 0:
		return
	var host := tree.current_scene
	while _steps.size() < STEP_POOL:
		var p := AudioStreamPlayer3D.new()
		p.name = "EnemyStep%d" % _steps.size()
		p.bus = VOICES_BUS if AudioServer.get_bus_index(VOICES_BUS) >= 0 else &"SFX"
		p.unit_size = 3.2
		p.max_distance = STEP_RANGE + 2.0
		p.max_db = 3.0
		p.panning_strength = 1.2
		p.attenuation_filter_cutoff_hz = 3600.0
		p.attenuation_filter_db = -22.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.area_mask = 0                             # no Area3D in the game overrides a bus or adds reverb: no area lookup each tick it plays
		host.add_child(p)
		_steps.append(p)
		_step_started.append(0)
	var now := Time.get_ticks_msec()
	var slot := 0
	var oldest := now + 1
	for i in STEP_POOL:
		if not is_instance_valid(_steps[i]) or _steps[i].get_parent() != host:
			_forget(host)
			return
		if not _steps[i].playing:
			slot = i
			break
		if _step_started[i] < oldest:
			oldest = _step_started[i]
			slot = i
	var s := _load("res://art/audio/enemy/step/%s_%s_%d.wav" % [body, surf, _pick("step/%s/%s" % [body, surf], count)])
	if s == null:
		return
	var pl := _steps[slot]
	pl.stream = s
	pl.pitch_scale = pitch * randf_range(0.9, 1.1)
	pl.global_position = at
	_step_started[slot] = now
	var occ := _occ(tree, at)
	pl.attenuation_filter_cutoff_hz = 3600.0 if occ <= 0.0 else 1600.0
	var trim := float(STEP_TRIM.get(body, 0.0))
	if surf == "stone":
		trim = float(STEP_TRIM_STONE.get(body, trim))
	var lvl := db + trim + randf_range(-1.2, 0.6) - occ + Sfx.edge_db(dist, STEP_RANGE)
	_rise(pl, lvl)
	pl.play()
	_late(tree, pl, at, lvl)


## dB a sound at `at` loses to a hill or a wall between it and the camera (0 off the physics tick: _late asks on the next one).
static func _occ(tree: SceneTree, at: Vector3) -> float:
	return Occlusion.db(tree.root.get_camera_3d(), at) if Phys.open() else 0.0


## Started off the physics tick (physics on its own thread): Sfx's late look on the next tick turns it down there if it is occluded.
static func _late(tree: SceneTree, p: AudioStreamPlayer3D, at: Vector3, db: float) -> void:
	p.set_meta(&"sfx_late", 0)                  # (a voice reused: an earlier sound's late look must not touch this one)
	var cam := tree.root.get_camera_3d()
	if not Phys.open() and cam != null:
		Sfx.occlude_late(p, cam, at, db)


## Footfalls for a CharacterBody3D that walks: call every physics frame with the metres walked so far; returns the new
## count. Stride and loudness follow the body type; nothing when it is far, airborne, or glides (a body type of "").
static func walk(e: CharacterBody3D, voice_set: String, stride: float, delta: float, dist: float, boss := false) -> float:
	var body := String(BODY.get(voice_set, "bare"))
	if body == "" or dist > STEP_RANGE or not e.is_on_floor():
		return stride
	var sp := Vector2(e.velocity.x, e.velocity.z).length()
	if sp < 0.7:
		return stride
	stride += sp * delta
	var len_m: float = float({"bare": 1.05, "bony": 0.9, "chitin": 0.7, "heavy": 1.7, "shuffling": 0.8, "skittering": 0.5}.get(body, 1.0)) * (1.4 if boss else 1.0)
	if stride < len_m:
		return stride
	step(body, surface_at(e), e.global_position, 2.0 if boss else -2.0 + clampf(sp - 3.0, 0.0, 3.0) * 0.8, 0.85 if boss else 1.0)
	return fmod(stride, len_m)


## What the ground under a creature is (Foley.surface_at's vocabulary), cached 0.5 s per creature.
static func surface_at(node: Node3D) -> StringName:
	var now := Time.get_ticks_msec()
	var id := node.get_instance_id()
	var c: Variant = _surf_cache.get(id)
	if c != null and now - int((c as Array)[0]) < 500:
		return (c as Array)[1]
	var gp := node.global_position
	var space := Phys.try_space(node) if node.is_inside_tree() else null
	if space == null and c != null and node.is_inside_tree():
		return (c as Array)[1]                   # off the physics tick (its own thread): the surface last read on one
	# 14 Dec: the same ground as the horse's and the wanderer's (Foley: the crag is stone, the fen's dry ground mud, a kit's boards wood)
	var surf: StringName = Foley.surface_at(space, gp) if space != null else Foley.ground_at(gp)
	if space == null and node.is_inside_tree():
		return surf                              # (read without the ray: not kept)
	if _surf_cache.size() > 256:
		_surf_cache.clear()
	_surf_cache[id] = [now, surf]
	return surf


## A blow landing on a body of this material ("flesh", "bone", "chitin", "stone", "wood", "ether"); heavy blows
## (dmg >= 3) get the heavy takes. Plays through the shared pool (stacked hits are turned down by Sfx).
static func hit(material: String, at: Vector3, dmg: float, db := 0.0) -> bool:
	var spec: Variant = Bank.HITS.get(material)
	if spec == null:
		return false
	var heavy := dmg >= 3.0 and int((spec as Array)[1]) > 0
	var count := int((spec as Array)[1]) if heavy else int((spec as Array)[0])
	var key := "hit/%s/%s" % [material, heavy]
	var path := "res://art/audio/kit/hit_%s%s_%d.wav" % [material, "_heavy" if heavy else "", _pick(key, count)]
	var s := _load(path)
	if s == null:
		return false
	Sfx.play_stream(s, at, db - 1.0 + minf(dmg, 4.0) * 0.8, 1.08 - minf(dmg, 4.0) * 0.05, 0.05)
	return true


## A shared take by kind, round-robin without immediate repeats: "roar", "stagger", "block", "spike", "burrow", "chant".
static func kit(kind: String) -> AudioStream:
	var count := int(Bank.KIT.get(kind, 0))
	if count <= 0:
		return null
	return _load("res://art/audio/kit/%s_%d.wav" % [kind, _pick("kit/" + kind, count)])


## One of the wanderer's own combat takes: "hurt", "dodge", "parry", "block", "thwack".
static func player(kind: String, at: Vector3, db := 0.0, pitch := 1.0) -> bool:
	var count := int(Bank.PLAYER.get(kind, 0))
	if count <= 0:
		return false
	var s := _load("res://art/audio/player/%s_%d.wav" % [kind, _pick("player/" + kind, count)])
	if s == null:
		return false
	Sfx.play_stream(s, at, db, pitch, 0.04)
	if kind == "block":
		CueBank.play_at("block_thud", at, db)          # the weight under the take: a blow stopped by the staff
	return true


## Per-creature state for idle breaths and footfalls (one per Enemy; tick it every physics frame).
class Voicebox extends RefCounted:
	var idle_t := randf_range(1.5, 9.0)       ## seconds to its next breath or murmur
	var stride := 0.0                          ## metres walked since the last footfall

	## True (and the breath timer counted down) on the usual tick: no breath due, and no footfall possible (out of earshot or
	## under 0.7 m/s: walk() would return the stride as it was). The caller then skips building tick()'s arguments.
	func quiet(e: CharacterBody3D, delta: float, dist: float) -> bool:
		if idle_t <= delta:
			return false
		var v := e.velocity
		if dist <= STEP_RANGE and v.x * v.x + v.z * v.z >= 0.49:
			return false
		idle_t -= delta
		return true

	func tick(e: CharacterBody3D, voice_set: String, delta: float, dist: float, boss: bool, idling: bool, size: float) -> void:
		idle_t -= delta
		if idle_t <= 0.0:
			idle_t = randf_range(7.0, 15.0) if boss else randf_range(4.5, 11.0)
			if idling and dist < IDLE_RANGE:
				EnemyAudio.say(voice_set, "idle", e.global_position + Vector3.UP * 1.2, e.get_instance_id(), -2.0, size, boss)
		stride = EnemyAudio.walk(e, voice_set, stride, delta, dist, boss)


## The scene is leaving the tree: let the streams and players go before the audio server does.
static func _rise(p: AudioStreamPlayer3D, db: float) -> void:
	var old: Variant = p.get_meta(&"rise") if p.has_meta(&"rise") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	p.volume_db = db - 7.0
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", db, 0.016).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	p.set_meta(&"rise", tw)


## A voice cut short: down over 60 ms (no click), then free. A take started in its slot meanwhile kills this with its own rise.
static func _fall(p: AudioStreamPlayer3D) -> void:
	var old: Variant = p.get_meta(&"rise") if p.has_meta(&"rise") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", p.volume_db - 40.0, 0.06)
	tw.tween_callback(p.stop)
	p.set_meta(&"rise", tw)


static func release() -> void:
	for v in _voices:
		if is_instance_valid(v):
			v.stop()
	for v in _steps:
		if is_instance_valid(v):
			v.stop()
	_voices.clear()
	_meta.clear()
	_steps.clear()
	_step_started.clear()
	_streams.clear()
	_last.clear()
	_owner_t.clear()
	_set_t.clear()
	_surf_cache.clear()
