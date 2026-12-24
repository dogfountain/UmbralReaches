extends RefCounted
## The drain, shown (a new game, the first minutes). The opening says the cold comes down the mountain to meet you; this is
## the cold arriving. About a minute into the night the Gloom tide's own signal is raised for a few seconds with nothing hunting
## in it: the green's people stop and turn and go indoors, the Keg falls quiet and every face turns to the door, the road's
## walkers hurry, and the sky's one low stroke sounds (bell_voice.gd). Then it lets go, one line, and the village comes back
## out. It is the premise as a thing that happens to the place the wanderer is standing in, before the keep has said a word.
## Played once by story.gd after the opening's second line. Saved state: none (the opening plays once). No class_name.
##   DrainBeat.play(host, say)   a coroutine, fire and forget; `say` takes an Array of subtitle lines (the dialogue box's narrate)
##   DrainBeat.staged            true while the beat holds the tide (story.gd clears it when it leaves the night): it is a story beat, not a mechanic, so the HUD's aura row
##                               and the cue router's combat tell should stand down for it (ui/unit_frames.gd, cue_router.gd)

const BellVoice := preload("res://core/story/bell_voice.gd")

const START_AFTER := 9.0           ## s after the opening's second line is spoken
const LENGTH := 11.0               ## s the village keeps indoors

static var staged := false         ## the tide raised now is this beat's (no hunt in it)
static var played := false         ## the beat has begun this session (a skipped opening plays it once the lens is back)


static func play(host: Node, say: Callable) -> void:
	if host == null or not host.is_inside_tree():
		return
	var tree := host.get_tree()
	if played:
		return
	played = true
	await tree.create_timer(START_AFTER, true, true).timeout
	if not is_instance_valid(host) or not host.is_inside_tree():      # (left to the title in the meantime: the story is freed)
		return
	staged = true
	Events.gloom_tide.emit(true)
	BellVoice.ring(host, -24.0, -7.0)                  # the sky's one beat, two octaves down
	BellVoice.ring(host, -19.0, -13.0, 1.4)            # and its flat answer
	say.call(["Every door on the green closes at once, as if one hand had done it. The cold is not weather. It is attention."])
	await tree.create_timer(LENGTH, true, true).timeout
	if not is_instance_valid(host) or not host.is_inside_tree():
		return                                         # (story.gd let the tide go as it left)
	Events.gloom_tide.emit(false)
	staged = false
	say.call(["It lets go. Nobody on the green says anything for a while. Then someone laughs, too loudly, and the doors begin to open."])
