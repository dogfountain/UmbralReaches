class_name CineScene
extends Resource
## One cutscene as data: shots (camera), cues (actors, audio, score, lights, flags), subtitles. No behaviour: Cine plays it,
## CineLib (and CineLibStory) write them as tables, and a scene may as well be saved as a .tres and loaded.
##
## SPECS. A point is a Dictionary {a: anchor, o: Vector3, f: facing anchor, k: scale by the anchor's height}:
##   a    an anchor name (CineRig): "boss", "player", "fire", "arena", an actor's name ... "" is the world
##   o    the offset (right, up, forward). With `f` the frame is the flat line from `a` toward `f` (forward = toward it,
##        right = forward x up); without `f` it is the world's axes.
##   k    true: o is multiplied by the anchor's height (a boss of 3 m or 9 m is framed alike)
## Build them with CineLib.P(a, o, f, k).
##
## A SHOT {len, ease, pos | path, pos_to, look | look_path, look_to, third, third_to, fov, fov_to, roll, roll_to, focus, focus_to, dof, shake, blend, clear}:
##   len       seconds
##   ease      &"smooth" (default) &"linear" &"in" &"out" &"inout"; shapes the whole move (from -> to, or along the path)
##   pos       where the lens is (a point), moving to `pos_to` if given; or `path`, an Array of points the lens travels through
##             (a Catmull-Rom spline, cut once at the shot's start, travelled by arc length: its speed is the ease alone)
##   look      what it looks at (a point), moving to `look_to`; or `look_path`, points the aim travels through (a spline, same ease)
##   third     Vector2: the aim moved so `look` sits on a third line (x -1 left, 1 right; y 1 upper, -1 lower), moving to `third_to`
##   fov       vertical degrees (0 or absent: the player's own), moving to `fov_to`
##   roll      degrees of dutch, moving to `roll_to`
##   focus     a point the depth of field focuses on (pulled to `focus_to` over the shot); needs `dof` (0..1 strength)
##   shake     metres of handheld float (default 0.03: an operator's breath; 0 = a locked-off rig)
##   cut       true: a deliberate cut, the lens is at rest on this shot's first pose (every other join is a glide: the lens
##             follows the pose through a critically damped spring, so no join has a corner in its velocity)
##   clear     false: the lens may pass through the world (the wall ray is off)
## A CUE {t, do, ...} (t in scene seconds), `do`:
##   look_at  {actor, at (anchor), secs}        the actor turns to face an anchor (hook: cine_look_at)
##   speak    {actor, text, secs}               the actor's mouth moves for secs (hook: cine_speak)
##   clip     {actor, clip}                     the actor plays a clip (hook: cine_play)
##   move     {actor, to (point), speed}        the actor walks to a mark (hook: cine_move)
##   sfx      {path, at (point), db}            a 3D sound
##   cue      {id, db, pitch}                   a CueBank cue, not positional
##   stinger  {music, amb, hold, release}       the mix ducks (MixDirector.stinger)
##   silence  {secs}                            the score steps back (ScoreDirector.silence)
##   bell     {}                                the ending's one great bell (Story.ring_bell)
##   aurel    {id}                              Aurel's voice for a line (bell stroke and babble; the subtitle is the scene's)
##   light    {name, to (energy), secs}         eases a scene light (declared in `lights`) to an energy
##   fade     {to (0..1), secs, color}          the black (or colour) veil
##   title    {text, sub, secs}                 a card in the dark Cinzel
##   flag     {name}                            a story flag
##   emit     {name, args}                      Cine.cue_emitted for any listener (the faces runtime, a test)
## A SUBTITLE {t, len, text, who}.
## DUCK: the music and the ambience step back (MixDirector.stinger) for the scene's length, `duck` dB (x music, y beds).
## DEPTH OF FIELD is near only: a shot's `dof` blurs what stands before its focus, never the far scene (far DoF stays off).
## LIGHTS {name: {at: point, color, range}}: made once at the start, at energy 0 (no shader work mid-scene).

@export var id := ""
@export var paused := false                      ## the tree is paused for the scene (talk-like scenes), else the world runs
@export var lock_player := true                  ## the wanderer stands still and deaf to input (process off) while it plays
@export var hide_hud := true
@export var skippable := true
@export var bars := 0.11                         ## each letterbox bar, share of the screen's height
@export var anchors: Dictionary = {}             ## name -> CineRig anchor definition
@export var shots: Array[Dictionary] = []
@export var cues: Array[Dictionary] = []
@export var subs: Array[Dictionary] = []
@export var lights: Dictionary = {}
@export var flag := ""                           ## story flag set when it begins (so it is the first time only)
@export var give_back := 0.9                     ## seconds the lens glides back to the follow camera at the end
@export var fade_in := 0.0
@export var fade_out := 0.0
@export var hold_boss := true                    ## a boss intro: the boss stays warded, faces the wanderer and is held for as long as the scene runs
@export var boss_turn := false                   ## the boss rises with his back to the wanderer and turns inside the first 1.6 s (the Abbot)
@export var life: Array[String] = []             ## anchors of figures that must not stand stiff: they get `cine_life` (breathing, weight, a gesture)
@export var duck := Vector2(-8.0, -5.0)          ## dB the music (x) and the ambience beds (y) step back for the scene's length; ZERO: none

var _len := -1.0


## Seconds of shots (the give-back follows).
func length() -> float:
	if _len < 0.0:
		_len = 0.0
		for s: Dictionary in shots:
			_len += float(s.get("len", 1.0))
	return _len


static func from_table(t: Dictionary) -> CineScene:
	var sc := CineScene.new()
	for k: String in t:
		if k in ["shots", "cues", "subs"]:
			(sc.get(k) as Array).assign(t[k])
		else:
			sc.set(k, t[k])
	sc.cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	return sc
