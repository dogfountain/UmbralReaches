# Faces and hands (AAA runtime and Blender authoring spec)

Luke, 24 Nov: facial animation (blinks, eyes that look at you, mouths moving with speech) and detailed hands, on the wanderer, the
villagers and the bosses. The meshes and face rigs are authored later in Blender (heavy slots). This phase is the code side, dormant until
a model with a face rig lands (like the animation runtime), plus the spec the Blender work builds to.

## Research (what it said, and what we took)

Sources (searched 24 Nov; the timing numbers below are rules of thumb from tutorials, not measured constants, so every one is a tunable var):

- Procedural gaze: [a model of saccades, jitter and pupil unrest](https://rd.springer.com/referenceworkentry/10.1007/978-3-319-30808-1_3-1)
  treats microsaccadic jitter as 1/f ("pink") noise; [Eyes Alive](https://www.cis.upenn.edu/~badler/papers/EyesAlive.pdf) (Lee, Badler) is the
  classic statistical eye-movement model. Raw eye-tracker data reads as too jittery, so it needs smoothing
  ([Joerg 2018](https://www.uni-bamberg.de/fileadmin/cg/publications/joerg18/Joerg18_jitterAdjustment.pdf)).
  Perception work finds even small eye-motion changes alter how a virtual character is judged (friendliness, intelligence), and blink rate
  matters. Took: stochastic saccades + a tiny smooth tremor, never raw noise on the eye bone; a blink rate that follows the emotion.
- Practical eye rigs ([a game facial-animation tutorial](https://www.abratabia.com/ai-talking-characters/facial-animation.php)): per-eye
  direction to the target converted to local rotation; saccade = blend to a new offset in about 50 ms then hold; blink every 2-6 s with a
  double-blink option and a different rate in conversation; keep gaze, blink and lip sync as separate layers run in a fixed order so they do
  not overwrite each other. Took: exactly that layering (emotion, gaze, blink, speech, breath).
- Lip sync without ML: [USC ICT, "A Practical and Configurable Lip Sync Method for Games"](https://ict.usc.edu/pubs/A%20Practical%20and%20Configurable%20Lip%20Sync%20Method%20for%20Games.pdf)
  (animator-built, real-time, per-character); [JALI](https://dgp.toronto.edu/~elf/JALISIG16.pdf) (jaw and lip as two channels, the state of the art
  in procedural speech); an amplitude-to-viseme scheme where louder segments map to wider mouth shapes (patent filings, [US 10770092](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/10770092));
  limited-animation systems with three mouth shapes; Meta's [Oculus Lipsync](https://developers.meta.com/vr/documentation/unreal/audio-ovrlipsync/)
  (audio to visemes, no longer updated). Took: our voices are synthesised babble, so we already know every syllable's moment and loudness;
  no audio analysis is needed. The envelope of each syllable drives a jaw channel (JALI's jaw) and one viseme per syllable picked by weight
  (open vowels most), plosive onsets close the lips first.
- Godot 4: [SkeletonModifier3D](https://godotengine.org/article/design-of-the-skeleton-modifier-3d/) (4.3+) is the base for nodes that edit a
  skeleton after the AnimationMixer, outside it; [LookAtModifier3D](https://docs.godotengine.org/en/stable/classes/class_lookatmodifier3d.html)
  rotates one bone at a target (bones only, no blend shapes, one bone per node, no saccade or blink logic), and
  [XRFaceModifier3D](https://docs.godotengine.org/en/stable/classes/class_xrfacemodifier3d.html) maps XR tracker weights to ARKit-named shapes
  (experimental, tracker-bound). I found no source keying blend shapes together with LookAtModifier3D. Took: our own SkeletonModifier3D
  (the repo's LegIK and AaaGrip pattern) for bones (eyes, jaw, a small head additive), and `MeshInstance3D.set_blend_shape_value` for the
  rest of the face, with ARKit-style shape names so any later asset speaks them.
- Hands: grip poses are finger-curl vectors blended by state (the model branch's AaaGrip: curl of 12 finger bones about local X, on top of
  the clip). Took: named poses as 20-number vectors (three joints and a spread per digit), damped blends, a fidget, props choosing the pose.

Not decided by research, decided by Luke's rule: NPC voices stay "babble" (one-gesture-a-line voices were reverted). So the face and the hands
follow the babble's own rhythm, small and varied, instead of per-line animations.

## Design (core/face/)

```
FaceRig (SkeletonModifier3D)   emotion -> gaze (neck/head, eyes) -> blink -> speech -> breath -> blend shapes
HandRig (SkeletonModifier3D)   pose blend (held prop / forced / state / speech) -> fidget -> gesture -> finger, wrist, forearm bones
FaceBus (static)               registry by host node; voice, dialogue and cutscene calls
FaceDirector (Node)            4 Hz ranking: the 4 nearest, in front, within 28 m are live; the rest sleep
FaceData                       blend shape channel names, emotion presets, hand poses
```

Wiring (all dormant when no rig is registered: a dictionary check):
- `core/npc/npc_voice.gd` `syllable()` calls `FaceBus.syllable(player, vol_add, pace)`: every syllable the ear hears pulses the speaker's
  face (its AudioStreamPlayer is a child of the speaker; the dialogue's own 2D player is routed to the dialogue's talker).
- `core/life/village/village_talk.gd` calls `FaceBus.set_talker(villager, wanderer)` when a conversation opens; `ui/dialogue.gd` `close()` calls
  `FaceBus.clear_talker()`. The talker looks at the wanderer, blinks more, glances away at a phrase's start now and then, and its skeleton is
  set to run through the dialogue's tree pause (the clip freezes, the face goes on).
- Blinks: random 1.2-5 s (mean 3.2 s idle, 2.3 s talking, scaled by emotion), 15 % double, closing about 70 ms and opening about 140 ms
  (slower with drooping lids), plus a chance after a big gaze jump or a quick head turn and at a phrase's start.
- Gaze: target direction measured in the head's own frame; the neck and head take 55 % (30 % of that the neck), the eyes the rest within
  36 degrees yaw / 24 degrees pitch; looks behind the head (beyond 109 degrees) fall back to straight ahead; a saccade every 0.35-1.6 s, between
  eyes and mouth when it looks at someone; a micro-saccade tremor of 0.004 rad; the upper lids follow the eyes' pitch.
- Speech: the syllable envelope opens the jaw bone and the `jawOpen` shape (quick to open, slower to close); one viseme per syllable; MBP closes
  the lips on a plosive onset; stress lifts brows and starts a hand gesture; babble with no audio (`speak_for`) has its own rhythm
  (the same words-and-pauses shape as npc_life.talk).
- Emotions (calm, joy, fear, anger, grief, hollow, wary): channel weights plus blink rate, gaze jitter, resting gaze pitch, lid droop and speed.
  Hollow stares and rarely blinks, grief looks down with heavy lids, fear stares wide with fast eyes, anger squints and holds still.
- Hands: poses relaxed, fist, grip_staff, grip_lantern, grip_tool, point, open_speech, open_palm, claw, tense. A held prop wins over a forced
  pose, which wins over the state's pose. A gesture (wrist beat, palm turned up, fingers opening, flick) starts on a stressed syllable
  with 60 % chance (10 % on others), at most every 0.7-2.2 s, on a free hand, random side and kind, never the same kind twice in a row.
- Smoothness (Luke: "as smooth as butter"): the head, eyes, saccade offset, jaw and every finger number are critically damped springs (substepped,
  no overshoot, no velocity jump when a target changes); emotions blend by dt-damped exponentials; blinks are eased V curves; a pose or
  emotion change never snaps. A rig that leaves the awake set fades out over about half a second (an eased influence on every delta) before its
  modifier switches off, and fades in the same way.
- Performance: only live rigs run; after the fade the bones are restored once and the modifier is switched off. No allocation per frame (scalars and
  preallocated packed arrays); shape weights are written only when they moved by 0.003.

### API

```gdscript
const FaceRig := preload("res://core/face/face_rig.gd")
const FaceBus := preload("res://core/face/face_bus.gd")
var rig := FaceRig.attach(model_root, skeleton_or_null, {"seed": 7, "emotion": "calm", "hands": true, "forward": Vector3.BACK})
rig.look_at_node(n) / look_at_point(p) / look_ahead() / glance_away()
rig.emote("fear", 0.8, 3.0)        # name, intensity, seconds held (-1 stays)
rig.speak_for(2.5) / shut_up() / pulse(len, amp, stress) / blink_now()
rig.hands.hold(HandRig.RIGHT, "staff") / pose(side, "point") / clear_pose() / set_state("attack") / gesture(side, kind, amp)
FaceBus.cue(actor, "look", node_or_point_or_"player")   # cues: look look_away speak stop emote blink gesture hold pose state
FaceBus.set_talker(npc, listener) / clear_talker()
```

For the cutscene agent: `FaceBus.cue(actor, "speak", 3.0)`, `"look"`, `"emote"` cover the actor's look at / speak / emote cues; they return false for an actor with no face.
Where a cutscene plays audio itself it can instead call `FaceBus.syllable`-style pulses through `rig.pulse`.

## AUTHORING SPEC (Blender)

Everything below is optional per channel: a missing bone or shape is skipped. The first face model should still carry all of the "must" items.

### Skeleton (shared UmbralHumanoid, tools/blender/aaa/skeleton.py; already has these)
- `Head`, `LeftEye`, `RightEye`, `Jaw` (children of Head), `Neck`; fingers `{Left,Right}{Thumb: Metacarpal/Proximal/Distal, Index|Middle|Ring|Little: Proximal/Intermediate/Distal}`,
  `Hand`, `LowerArm`. Note `LeftEye`/`RightEye` are not deform bones in the profile (`use_deform` off): the eyeballs must be separate meshes
  parented to the eye bones (rigid skinning to the bone is fine), or the eye bones must become deform bones for the face models.
- Orientation (the runtime assumes it): in the Head, Eye and Jaw bones' local space +Z is the character's forward, +Y up (so +X is the character's left).
  Rest poses are the normalised ones (no roll): a rotation about local +X lowers the Jaw's chin (positive angle opens). Eye pivots are at the
  eyeball centres. If a model must be built the other way, set `forward` / `jaw_sign` in the attach options instead of re-rigging.
- Fingers (normalised rests, as AaaGrip assumed): local +X bends a finger bone toward the palm on both hands; local +Z spreads a finger bone
  away from the middle finger on the Left hand (the Right hand mirrors, `spread_right_sign`). `Hand`: +X flexes toward the palm, +Y rolls about
  the forearm. Flip `hand_sign` if a rig bends the other way. Verify with a close-up strip of `fist` and `open_speech` on each side.

### Face blend shapes (names exact, on the head mesh; any of the face's meshes: brows, lashes and teeth may carry the same names)
Must: `eyeBlinkLeft`, `eyeBlinkRight` (lids meet; lashes and tear line follow), `jawOpen` (the corrective for the jaw bone: cheek and lip pull),
`mouthClose`, `viseme_aa`, `viseme_E`, `viseme_I`, `viseme_O`, `viseme_U`, `viseme_FV`, `viseme_MBP`, `browInnerUp`, `browDownLeft`, `browDownRight`,
`browOuterUpLeft`, `browOuterUpRight`, `mouthSmileLeft`, `mouthSmileRight`, `mouthFrownLeft`, `mouthFrownRight`.
Should: `eyeSquintLeft`/`Right`, `eyeWideLeft`/`Right`, `cheekSquintLeft`/`Right`, `mouthPressLeft`/`Right`, `mouthStretchLeft`/`Right`, `mouthPucker`,
`mouthFunnel`, `noseSneerLeft`/`Right`.
Each shape is a full-strength delta; the runtime layers them (calm sits near 0, blink max is the lids shut, viseme shapes are meant to be
combined with `jawOpen` at the same 0..1 so author them with the jaw bone at rest and the jaw bone is then opened by the same weight).
Viseme meaning: aa (open: "father"), E (wide, spread: "bed"), I (narrow spread: "feet"), O (round, mid), U (small round: "boot"), FV (lower lip
under the upper teeth), MBP (lips pressed together).
Per-character fit: a hollow face (the Wretch) carries stronger `eyeBlink` droop and `mouthFrown`; a dwarf stronger brows. Beasts without lips
keep only `jawOpen` and the eye bones.

### Eyes
Eyeballs as separate meshes under the eye bones, a cornea bulge, an iris texture with a pupil that can be scaled by a material parameter later;
the lids are part of the head mesh and close by `eyeBlink*` only (no lid bones). Eye rotation limits in game are 36 degrees yaw, 24 degrees pitch: check
that the lids' blink shape does not clip the eyeball at those angles.

### Teeth and tongue (if the mouth opens past the lips)
A teeth mesh and a tongue mesh skinned to the Jaw bone (upper teeth to Head), with `jawOpen` shapes only if they need correctives.

### Hands
Five-digit hands with the profile's finger bones, weighted so a fist closes without the knuckles collapsing: joint loops at each knuckle,
thumb weighted from the metacarpal. Test poses (the runtime's `HAND_POSES`): `relaxed`, `fist`, `grip_staff` (a 3 cm pole), `grip_lantern`
(a ring handle hooked by the fingers), `grip_tool`, `point`, `open_speech`, `open_palm`, `claw`. Provide the fingertips and palm a clear
silhouette (nails, thumb pad). The Wretch's `claw` uses its long fingers.

### Budgets and packaging
Head about 6-9k tris with the shapes (34 shapes at about 3k affected verts each; blend shapes are exported as GLB morph targets, names preserved
as the mesh's target names); eyes 400 tris each; teeth and tongue 800; hands 1.5-2k each. Export through the existing GLB step (tools/blender/aaa/live_kit.py),
then check in a short strip: neutral, blink, each viseme, each emotion, each hand pose, per character. Only the 4 nearest faces animate, so
shapes are cheap in aggregate, but keep the morph target count under 40 per mesh.

### What the first face model must include
1. The head mesh with all of the "must" shapes above, named exactly, and a `Jaw` bone weighted on lower lip, chin, jaw line and teeth.
2. Eyeball meshes on `LeftEye` / `RightEye` (or deform eye bones), lids closing cleanly by `eyeBlink*` with no clip at the eye limits.
3. Normalised bone rests per the orientation note, checked by opening the jaw by 0.3 rad and turning each eye 0.4 rad in a render.
4. Hands weighted for all ten poses, left and right.
5. A hookup: `FaceRig.attach(model_root, skeleton, {"seed": id})` after the model is added (CharacterRig, the villager rig and the boss rig do this
   once, where they add the model), and `HandRig.hold(side, prop)` where the gear is equipped (the staff, the lantern, a tool).
6. A look-test strip for each emotion and a talking sequence (babble: `rig.speak_for(3.0)`), reviewed at full size before it is called done.

## Open items (need a model to settle)
- Whether the eye bones become deform bones or stay rigid with the eyeball meshes (the profile currently keeps them non-deform).
- The dialogue's portrait is a separate DwarfRig bust in a SubViewport (ui/dialogue.gd `_portrait_rig`): an AAA portrait needs a close camera on
  the same rig; the talker call already keeps the in-world face alive during the pause.
- Calling `FaceRig.attach` from the villager, wanderer and boss models is left to the model agents' branches (those files are theirs); the
  runtime is complete without it.
