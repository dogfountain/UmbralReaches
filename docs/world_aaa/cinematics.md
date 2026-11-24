# Cinematics: the story's in-engine scenes

Luke, 24 Nov: cutscenes for the key moments (the first fire, boss intros, the endings), faces and gestures in dialogue,
letterboxed framing. Binding afterward: as smooth as butter, Destiny 2 tier (deliberate eased camera, characters with weight,
no stiff idles). Code: `core/cine/`. Nothing here is a number in the world: positions are read from nodes and `RealmLayout`.

## Research

What the sources say, and what it became here.

- **God of War (2018), the one-shot camera.** One unbroken camera from the first frame to the last; no cuts, no load screens;
  the camera is a documentary operator that stays on the shoulder and *moves for the story* (a rule set the camera team wrote and
  held to). [Push Square](https://www.pushsquare.com/news/2018/03/no_load_screens_no_camera_cuts_in_god_of_war_seemed_impossible_says_dev),
  [Game Developer, Barlog](https://gamedeveloper.com/production/barlog-i-god-of-war-i-s-single-shot-camera-trick-was-a-tough-sell-for-devs),
  [PlayStation Blog](https://blog.playstation.com/?p=378320). Taken: the scene is *one continuous lens*. Every join between shots
  is a glide (a critically damped spring on position, look point and field of view), never a stop; the only cut is the deliberate
  shot / reverse-shot in conversation. The hand-back to the follow camera is the same spring, so the player never sees the
  camera change owner.
- **Elden Ring's boss intros.** Most great ones have their own scene, short, that establishes the place, then the figure, then
  settles on it as the fight begins; fog gates mark the threshold ([Game Rant](https://gamerant.com/fromsoftware-games-fog-walls-dark-souls-elden-ring-bloodborne/),
  [PCGamesN on Soldier of Godrick](https://www.pcgamesn.com/elden-ring/boss-cutscene-soldier-of-godrick)). Taken: a boss's intro
  is three shots, wide to close (it breaks the ground; the crane up its body; the face), about 7 s, ending where the fight starts.
- **Ghost of Tsushima's framing / letterbox.** The search returned nothing citable for it; the letterbox here follows the
  opening shot already in the game (bars 11 % of the height, easing in over 1.4 s and out with the hand-back).
- **Dialogue cinematography.** Over-the-shoulder shots build intimacy; the rhythm of shot / reverse-shot, the pauses between lines and
  the listening shot are what carry a conversation ([MoCap Online](https://mocaponline.com/blogs/mocap-news/cutscene-animation-direction-guide)).
  The same sources warn that school shot / reverse-shot everywhere reads flat ([Game Developer, "Cutting to the chase"](https://gamedeveloper.com/design/cutting-to-the-chase-cinematic-construction-for-gamers))
  and that an insert on a hand or a prop can say as much as a face. Taken: the two shots are used (A on the NPC's face when the
  NPC speaks, B on the wanderer while the choices are up), each with a slow push-in, with a side two-shot when there is no room
  behind either of them. Inserts are the scenes' job (the flame, the sky), not the dialogue's.
- **Skippable and short.** Opinion, and old, that a player should be able to leave a scene ([Escapist](https://escapistmagazine.com/?p=58681));
  nothing current on skip design was found. Here: every scene is 6 to 15 s, hold `interact` 0.7 s to skip (the opening shot's
  gesture), a skip dips through black rather than cutting, and a scene is once per save.
- Tools of the trade are Unreal's Sequencer and Unity's Timeline ([PC Gamer](https://www.pcgamer.com/how-developers-create-cinematics)):
  tracks of shots and cues on a clock. `CineScene` is that, as a Resource: shots, cues, subtitles, lights.

## The system (`core/cine/`)

| File | What |
|---|---|
| `cine_scene.gd` | `CineScene` Resource: the data. Shots, cues, subtitles, lights, flags. A table (`from_table`) or a `.tres`. Documents the spec language. |
| `cine.gd` | `Cine`: the sequencer. Own `Camera3D`, spring-followed pose, DoF, wall ray, letterbox, skip, cues, hand-back. |
| `cine_rig.gd` | `CineRig`: anchors (nodes read live, groups, boss arenas, `RealmLayout.raid`, lifted points) and point specs. |
| `cine_stage.gd` | `CineStage`: bars, veil, subtitle plate (`Access.subtitle`), title card, skip hint. Numbers, no tweens. |
| `cine_actor.gd` | `CineActor`: actor cues and the faces runtime's hooks. Eased walks. |
| `cine_lib.gd`, `cine_lib_story.gd` | The scenes as tables. |
| `talk_frame.gd` | `TalkFrame`: a conversation framed. |
| `cine_triggers.gd` | `CineTriggers`: the first fire, the summit. |
| `cine_warm.gd` | `CineWarm`: the loading screen's one-time warm (scripts, DoF passes, the stage's furniture). |

### API

```gdscript
Cine.play(host, "first_fire", {"fire": brazier})   # -> Cine or null. ctx: any Node3D, each an anchor under its key
Cine.playing(); Cine.enabled()                      # Settings.cinematics (absent = on): off, and the old framings stay
Cine.boss_intro(arena, boss)                        # BossArena's hook; first time per save, else BossFrame as before
cine.skip(); cine.finished(skipped); cine.shot_started(i); cine.actor_cue(actor, kind, args)
TalkFrame.begin(host, player, npc, ui); frame.line(choices); frame.end()     # Story.talk drives it
CineScene.from_table({...}); Cine.play_scene(host, scene, ctx)               # a data scene of your own
```

**Specs.** A point is `{a: anchor, o: Vector3(right, up, forward), f: facing anchor, k: scale by the anchor's height}`.
With `f` the frame is the flat line from `a` toward `f` (forward points at it). `CineLib.P(a, o, f, k)` builds one;
`CineLib.B(o)` is a boss-relative point in boss heights, facing the wanderer. A shot: `len, ease, pos | path, pos_to, look,
look_to, fov, fov_to, roll, roll_to, focus, focus_to, dof, shake, cut, clear`. Cues: `look_at, speak, clip, move, sfx, cue,
stinger, silence, bell, aurel, light, fade, title, flag, emit` (`must: true` runs even when skipped). The full table is the
header of `cine_scene.gd`.

**Smoothness (the rule).** The authored pose is never put on the lens. The lens follows it through a critically damped spring
(omega 8) on position, look point and field of view, so no join has a corner in velocity: the first frame starts at the follow
camera at rest, shot to shot glides, a `cut: true` snaps deliberately, the hand-back drives the spring to the follow camera and the
scene ends only when position, direction and field of view have arrived (no snap; `give_back` is a ceiling, not a duration). Shots
ease (smoothstep default). Splines are Catmull-Rom with tangents set, so a path has no corner. Handheld is a few slow sines (0.03 m
float) after the spring. Focus pulls are eased, never jumped. A skip fades to black in 0.3 s, restores under it and comes up out of
it. Actor walks accelerate and brake (1.6 m/s^2) and turn into the step. A wall in the way draws the lens in on an eased factor, 20
rays a second.

**Perf.** No hitch entering: `CineWarm.run` (loading screen "settle") uses every script once, renders one frame with far and near DoF
on, builds the stage's furniture once, frees it. The splines and the lights (energy 0, no shadows) are made in `begin`; a frame
allocates only the small vectors of the maths (spring, eval, sines). The wall ray is the `PhysLate` pattern the opening uses.

**Faces and gestures (hooks for the faces runtime).** `CineActor.hook(actor, kind, callable)` for `look_at`, `speak`, `play`,
`move`, `life` (breathing, weight shifts, small gestures, eyes and brows: nothing stands stiff in shot; every scene lists its
figures in `life`). Every cue is also announced as `Cine.actor_cue` and as `cine_cue(actor, kind, args)` to the group
`cine_listeners`, so a runtime that watches faces needs no change to any actor. Without a hook: a turn task, `attend`, `speaking`,
a clip of the same name. Talk: the NPC is asked to look at the wanderer when the frame begins.

## Dialogue framing (`TalkFrame`)

Story.talk opens it when the NPC is within 7 m and cinematics are on. Shot A (the NPC speaks): over the wanderer's shoulder,
0.95 m behind and 0.42 m to the side, the NPC's face on the right third, lifted above the box by aiming 30 % of the half-frame
below the face. Shot B (the choices are up, after the line has finished typing and a beat): over the NPC's shoulder to the
wanderer. A to B and B to A are cuts (the spring is reset); any other change glides. Each shot pushes in 20 % over 15 s, eased, with
the field narrowing 10 %. If the space behind the near shoulder is a wall, the side two-shot (the pair in profile); if that is also
blocked, no framing at all: the follow camera stays. Little bars (6 %) ease in under the box (layer 58); the hand-back is the
spring, its omega rising so a wanderer already walking off is caught, never snapped to.

## The scenes

Boss intros run the first time per save (flag `cine_<id>`); the boss stays warded and faces the wanderer for the whole scene
(`hold_boss`), the rise light is the scene's own, and BossKit's roar (2.8 s in) lands inside shot 2. Offsets are in boss heights
(h), measured from its meshes, facing the wanderer; z is toward him.

| Scene | Len | Shots |
|---|---|---|
| `boss_thornwarden` | 7.2 | 1. Low at the ground, 0.9h to the side, roots tearing up, DoF on the ground (2.2 s). 2. Crane from 0.15h to 0.85h up the trunk, look climbing to the crown, focus pulled up with it (2.7 s). 3. The face, 0.66h to 0.5h, fov 36 to 31, DoF tight (2.3 s). |
| `boss_bone_abbot` | 7.0 | 1. His back to us (he turns inside the first 1.6 s), 1.2h to 0.9h, slow in (2.2 s). 2. Spline round to his face while he turns (2.5 s). 3. Push to the crown (2.3 s). |
| `boss_r37_anchoress` | 7.1 | 1. From above and 2.6h back, the whole of her and what holds her (2.6 s). 2. A lateral along her at 0.55h, focus on her chest (2.3 s). 3. The face (2.2 s). |
| `boss_r37_hierarch` (Speaking Crown) | 7.0 | 1. From the floor, 70 degrees of lens looking up (2.2 s). 2. A half-orbit that finds the voice (2.6 s). 3. Close on the crown (2.2 s). |
| `boss_ascended_warden` | 7.2 | 1. Over the wanderer's shoulder across the dais (2.4 s). 2. Crane up the whole of him (2.5 s). 3. The face (2.3 s). |
| `first_fire` | 12 | World running, the fire catching. 1. The flame from 0.2 m, looking up, DoF on the fire (2.4 s). 2. A spline up the sparks and back (3.2 s). 3. High, looking toward the summit's door, push to fov 40; Aurel's "A fire below the Stair..." as two subtitles, the bell stroke and babble (3.8 s). 4. Down to the wanderer's face in the firelight, DoF (2.6 s). Takes Aurel's `fire_1` line (flag `aurel_fire_1`); if it cannot play, the line is given back to the quiet-moment queue. |
| `aurel_summit` | 9 | Over the shoulder up the dais; the tilt up to the sky; the sky held. Aurel's "Nearer. Say nothing..." as subtitles. |
| `ending_sky` | 15 | After the Warden. 1. Over the wanderer's shoulder, the sky above the dais (4 s). 2. A long inout crane up and back, the sky filling the frame (5 s). 3. Held, no handheld (3.4 s). 4. Down to the wanderer's face (2.6 s). The three lines of `DialogueDB.ENDING` as subtitles at 1.2, 8.4, 12.0 s; the score silent 9 s; the one great bell at 5.6 s (`must`). Skipped: the bell still rings, the lines are narrated. |
| `ending_door` | 12 | After the keep's last conversation. 1. The wanderer's face, DoF (3.8 s). 2. Dolly back round to the open door and the focus pulled out to Hearthward's fire (4.6 s). 3. Hold and creep toward the fire (3.6 s). THE DOOR IS SHUT card and the credits follow it, as before. |

Not done: the named rares (no arena object: they use the old framing); the Act III epilogue cards; per-cycle refiling of the
`cine_*` flags for the Deeper Night (`director.gd` lists the ending flags; the cutscenes replay in NG+ only if its list gains
`cine_*`); Settings > Interface toggle for `Settings.cinematics` (the code reads it, defaulting on).

## To capture (windowed, by Luke's rule only after the build)

`zz/boss_intro_shots.gd` already walks a boss's rise: run it for each id and add frames every 0.4 s for 9 s; the scene begins at
engagement. For `first_fire`, kindle StairFoot in a new game (story met). For `aurel_summit`, walk into the summit region with
the keep met. For `ending_sky`, set `Travel.bosses_slain` with the Warden and load. For `ending_door`, talk to the keep with
`ending_told` set. For the talk framing, speak to Hesk at the Kindled Keg (tight: the side two-shot or no framing) and to a
villager on the green (A and B). Check each strip for: no pop at the first frame, no stop at a join, DoF focus on the right
thing, the boss's head clear of the name card, the hand-back arriving without a snap.
