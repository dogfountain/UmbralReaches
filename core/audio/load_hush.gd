extends RefCounted
## The loading screen is silent (W23, Luke 30 Nov: "no sounds should play in the loading screen"). While the cover is up an
## Amplify stage at the head of the Master bus holds everything at -80 dB: the beds and the music that start with the night,
## the combat tour's spells, the staff's and the Foley's warm-ups all still play (that is what warms them), but inaudibly.
## When the cover lifts the stage fades up to 0 dB over FADE seconds (an amplitude ramp, eased) and is taken off the bus.
## It never touches a bus's volume or mute: Settings.apply_audio, the pause and dialogue ducks (Ambience) and the
## MixDirector keep writing those as before, and every other code that adds Master effects removes them by identity.
##   LoadHush.hush()    from LoadingScreen._ready (idempotent)
##   LoadHush.lift(tree) from LoadingScreen._finish / _exit_tree (idempotent; a second call while fading does nothing)

const FADE := 0.8
const FLOOR_DB := -80.0

static var _amp: AudioEffectAmplify = null
static var _fading := false


static func hush() -> void:
	var mi := AudioServer.get_bus_index(&"Master")
	if mi < 0:
		return
	if _amp == null or _fading:          # (a load begun during the last one's fade-in: that stage fades off on its own)
		_amp = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(mi, _amp, 0)
	_amp.volume_db = FLOOR_DB
	_fading = false


static func lift(tree: SceneTree) -> void:
	if _amp == null or _fading:
		return
	_fading = true
	var amp := _amp
	if tree == null:
		_remove(amp)
		return
	var tw := tree.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_IDLE)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)       # (a pause during the fade-in must not leave the game at -80 dB)
	tw.tween_method(func(k: float) -> void:
		amp.volume_db = linear_to_db(maxf(k * k * (3.0 - 2.0 * k), 0.0001)), 0.0, 1.0, FADE)
	tw.tween_callback(func() -> void:
		_remove(amp))


static func _remove(amp: AudioEffectAmplify) -> void:
	var mi := AudioServer.get_bus_index(&"Master")
	if mi >= 0:
		for i in range(AudioServer.get_bus_effect_count(mi) - 1, -1, -1):
			if AudioServer.get_bus_effect(mi, i) == amp:
				AudioServer.remove_bus_effect(mi, i)
	if _amp == amp:
		_amp = null
		_fading = false
