# 02 Camera and cinematics: audit

Slice: the play camera, the camera in NPC conversations, boss intros, cutscenes and their tooling, transitions, tight spaces,
collision, photo / death / rest / flight cameras. Read-only; Godot was not run. Every claim cites file:line. Arithmetic on
framing was done with a pinhole projection of the code's own numbers (16:9, vertical FOV as Camera3D uses by default);
the scratch scripts are gone. Nothing here repeats docs/PROBLEMS.md (it has no camera or cinematics entry except the per-second
focus pull, PROBLEMS.md:200, which CAM-25 adds to).

## 1. Verdict

The play camera is the best-engineered system in this slice: a sphere-probed boom with thin-occluder passes, look-ahead on
horseback, a shoulder swing-in, frame-rate-independent springs and late physics answers handled deliberately. The cinematic
layer on top is thin and largely unproven: of the nine authored scenes, two can never play (`first_fire`, `ending_door`), one
can be lost forever (`aurel_summit`), and nothing has ever been captured or tested. Luke's complaint is right and has two
causes: 62 of the 66 people you can talk to get no conversation camera at all (the follow camera freezes with the NPC tucked
beside the hood), and the four Keg patrons who do get one are shot across the 180-degree line, frozen, and possibly from inside a wall.

## 2. Findings (most severe first)

### CAM-1 (major) 62 of 66 people conversations have no conversation camera; the NPC sits beside the wanderer's hood
- Player sees: talking to any villager (Hearthward, Weirford, the towns) leaves the gameplay camera exactly where it was. With
  the default pose the NPC's face is drawn at x 0.37-0.40, y 0.41-0.50 of the screen, the wanderer's hood at (0.34, 0.50) 3.7 m
  from the lens and nearer, so the speaker stands half behind the hood, small, with the box over the bottom third.
- Evidence: only `core/story/story.gd:263` calls `TalkFrame.begin` (code_graph `who TalkFrame`: story.gd and cine.gd only).
  Villagers talk through `core/life/village/villager.gd:221` -> `village.gd:755` -> `village_talk.gd:51-75`, which opens the box
  (`:67`) and never frames. `village_talk_db.gd:20` CONV holds 62 villager conversations (counted by brace depth: hild ... tamsin);
  Story.talk with an NPC is used only by the Keg's four (`tavern.gd:396-404` hesk/brannoc/harrow, the keep `tavern.gd:460`).
  The box pauses the tree (`ui/dialogue.gd:313`), so the follow camera is frozen. Default pose: pivot 1.55 m (`world/main.tscn:756`),
  pitch -0.18 (`player.gd:79`), boom 3.7 (`player.gd:171`), shoulder 0.95 (`player.gd:862`), h_offset 0.12 (`player_camera.gd:519`),
  FOV 54 (`autoload/settings.gd:54`). Projected: NPC face 1.0-2.4 m ahead at 1.35-1.65 m high -> x 0.373-0.403, y 0.414-0.504;
  wanderer's head (0.34, 0.50). Interact reach 2.4 m (`villager.gd:207-208`).
- Why it matters: this is most of the game's talking, and it is what Luke sees. AAA games always take the camera in conversation.
- Fix (S): call TalkFrame from `village_talk.gd` exactly as Story does: after `ui.call("open", ...)` (`:67`) add
  `_frame = TalkFrame.begin(self, player, v, ui)`; in `_show` before `ui.call("line", ...)` (`:142`) call
  `_frame.line(_choices.size())`; at the top of `_end()` (`:214`) call `_frame.end()` (it also runs on Esc via `_on_closed`, `:248-251`). Do it together with CAM-2, CAM-5, CAM-6 and CAM-18, or the villagers inherit those faults.

### CAM-2 (major) TalkFrame's reverse shot is on the wrong side of the line: every cut swaps the two people's screen sides
- Player sees (the Keg's four): the NPC on the right while he speaks, then, when the choices come up, the NPC jumps to the left
  foreground and the wanderer to the right; both look screen-left, so they never seem to look at each other.
- Evidence: `core/cine/talk_frame.gd:209` shot A lens `_ph - _d*BEHIND + _r*SHOULDER` (wanderer's right, +r side);
  `:212` shot B lens `_nf + _d*BEHIND - _r*SHOULDER` (-r side); `:213` B look `_ph + _r*0.2`. `_r = _d.cross(UP)` (`:201`) is the
  wanderer's right. Projected (L = NPC distance): A puts the wanderer's head at x 0.28-0.37 and the NPC's face at 0.55-0.58;
  B puts the wanderer at x 0.555-0.583 and the NPC's head at 0.28-0.37. Side shot S is on +r (`:216`), so it agrees with A, not B.
- Fix (S, two tokens): `:212` `- _r * SHOULDER` -> `+ _r * SHOULDER`; `:213` `_ph + _r * 0.2` -> `_ph - _r * 0.2`. Projected after
  the change: B wanderer x 0.42-0.45 (left), NPC foreground 0.63-0.72 (right): sides kept. Full re-framing numbers in section 3.

### CAM-3 (major) The keep's last-night cutscene (`ending_door`) can never play in the game
- Player sees: after the keep's ending conversation the card THE DOOR IS SHUT appears with no scene.
- Evidence: `story.gd:349-350` `_frame.end()` only starts the hand-back; the frame stays `_active` until it arrives or 3.5 s pass
  (`talk_frame.gd:71-72, 244-254`). The same `_end()` then calls `Cine.play(self, "ending_door")` (`story.gd:375`), which returns
  null because `Cine.playing()` includes `TalkFrame.busy()` (`cine.gd:98, 110`), so `_ending_card()` runs at once (`story.gd:379`).
  The keep is always framed (Bartender passes itself, `bartender.gd:366-367`; reach 2.8 m < the frame's 7 m limit, `talk_frame.gd:79`).
  `zz/story_test.gd:233` calls `story.talk("keep")` with no NPC, so the test never frames and never sees this.
- Fix (S): add `TalkFrame.release_now()` (calls `_finish()`) and call it in `Story._end` before `Cine.play` when the ending is due;
  better, let `Cine.begin` start its spring from the TalkFrame's current lens (`_sp/_sl/_sf`) so the hand-over is a glide.

### CAM-4 (major) The first-fire cutscene (`first_fire`) can never play in the game
- Evidence: `core/world/brazier.gd:128` `_set_lit(true, true)` sets `lit = on` (`:253`) before `Events.brazier_kindled.emit(self)`
  (`:135`). `cine_triggers.gd:28` returns when `_story.kindled() > 0`; `story.gd:202-215` counts any live
  `Zone/Braziers/<name>` with `lit` (the four live there: `realm_bosses.gd:14, 154`), so the fire just kindled already counts 1.
  The comment at `cine_triggers.gd:28` ("the story counts this fire after us: 0 means it is the first") is wrong: the live node is
  counted. Only `zz/soak.gd:214` plays the scene, directly. Aurel's `fire_1` line then plays through the old queue only because the
  claim (`:44`) never runs; the scene, its 12 s and its subtitles are unreachable.
- Fix (S): `if _story.kindled() > 1` (or count `QuestDB.BRAZIERS` lit excluding `b.name`). Add a world test: kindle StairFoot on a
  new save with `met_keep`, assert a node in group `cine` within 1 s.

### CAM-5 (major) In a conversation nobody turns to anybody, and the framed NPC is a statue
- Player sees: the wanderer keeps whatever heading he had (he may be side-on or past the NPC when E is pressed); a Keg patron
  keeps facing his table or the bar; the in-world mouth never moves while the small portrait in the box does.
- Evidence: `player_interaction.gd:85-94` plays `cast_pose(&"greet")` and calls `interact`, nothing turns the wanderer; the box
  pauses the tree in the same call chain (`dialogue.gd:313`). Dwarf patrons turn to `attend` and set mouth/`speaking` in `_process`
  (`dwarf_npc.gd:219-223, 282-283`) with no PROCESS_MODE override in `dwarf_npc.gd`, `bartender.gd` or `tavern.gd` (grep), so
  nothing moves while paused. TalkFrame's look cue (`talk_frame.gd:114-117`) only sets `attend` through `CineListen.answer`
  (`cine_listen.gd:17-27`); no actor registers CineActor hooks (grep: no `CineActor.hook(` outside core/cine). The face runtime that
  would stay awake through the pause (`face_rig.gd:240-251`) is never attached: `FaceRig.attach` (`face_rig.gd:116`) has no caller,
  so `FaceBus.set_talker` (`village_talk.gd:72`) does nothing. Villagers snap to face the wanderer in one frame (`villager.gd:213-217`).
  The villager driver runs ALWAYS (`village_talk.gd:44`) and sets `who.speaking` every frame (`:144, 288`), but the villager's own
  process that would act on it is paused, so only the portrait bust (`:269-286`) talks.
- Fix (M): in `TalkFrame._start` (before the first frame, under the cut) set the wanderer's visual yaw to face the NPC (the rig is
  paused, so set `player._visual.rotation.y` / `_face_yaw` directly) and give the NPC `process_mode = PROCESS_MODE_ALWAYS` while
  framed (restore in `_finish`) so its own damped `attend` turn and talk beats run. Keep the villager's turn but ease it (that code
  already exists in `_pose`).

### CAM-6 (major) TalkFrame's first shot is chosen before any wall test has answered, and never re-checked
- Player sees (the Keg): the opening line can be shot from inside a wall or the shelves, for the whole first line.
- Evidence: `talk_frame.gd:50-53` start in A with `_ok = [true, true, true]`; physics runs on its own thread
  (`project.godot:62`), so `_late.ray` (`:186`) answers "nothing in the way" until a physics tick has run (`phys_late.gd:7`).
  `_switch()` runs only when `_want != _mode` (`:150-151`); while A is wanted and shown, `_ok[A]` turning false changes nothing.
  Only "all three blocked" leaves (`:153-156`).
- Fix (S): call `_switch()` whenever `not _ok[_mode]` after a ray round; and do not take the lens until the first ray round has
  answered (hold `_cam.current = false` for two physics ticks, or begin the frame from `_start` with `await Phys.frame`).

### CAM-7 (minor) TalkFrame's room test accepts a wall in front of the lens and never checks the view of the face
- Evidence: `talk_frame.gd:187` `ok = hit.is_empty() or dist(hit) > dist(lens) - 0.25`: a wall up to 0.25 m between the lens and
  the subject passes. One thin ray per lens, no clearance radius, no ray from the lens to the face being filmed (a post, a beam or
  another patron between them is never seen). The push-in then moves the lens 20 % closer (`:22, 226`) through that wall.
- Fix (S): ray to `lens + dir * 0.3` and accept only no hit; add a ray lens -> subject face; try S on both sides (`:216` only +r).

### CAM-8 (major) Leaving a conversation: the camera lags a walking player for up to 3.5 s, then snaps
- Evidence: `talk_frame.gd:244-254` chases the live follow camera with omega `5 + 3t`; a critically damped spring trails a target
  moving at v by 2v/omega, so at a 4.5 m/s walk the lens is ~0.64 m behind at 3.5 s (sprint ~1.07 m) and the arrival test
  (`:252`, 3 cm) never passes; `_end_t > 3.5` then calls `_finish()` (`:253`), a hard cut. Mouse look lags the same way (the look
  point 8 m out, `:247`). The tree is unpaused before this (`story.gd:359-360`).
- Fix (S): on any move or look input during `_home`, raise omega to 25 (arrives in ~0.2 s); or set the follow camera's yaw/pitch to
  the TalkFrame's view at `end()` so the target starts where the lens is and the hand-back is short.

### CAM-9 (major) A world-running cutscene plays on behind the pause menu and photo mode
- Evidence: `cine.gd:125` `PROCESS_MODE_ALWAYS` for every scene, but boss intros, `aurel_summit`, `ending_sky` and `ending_door`
  are not `paused` scenes (`cine_scene.gd:52` default false). The settings menu opens whenever the tree is not paused
  (`ui/settings_menu.gd:801-805, 828-836`); `MenuGate.blocked` only checks hollowing (`ui/menu_gate.gd:7-9`); the satchel, codex,
  quest log and map check `paused`, not a scene. Photo mode refuses the opening, the camp and a boss fight but not a Cine
  (`photo_mode.gd:85-95`); when the scene ends it sets the follow camera current and shows the HUD (`cine.gd:623-631`) under photo mode.
  So Esc in the ending: the bell, the lines and the scene run on unseen behind the menu.
- Fix (S): world-running scenes use `PROCESS_MODE_PAUSABLE` (paused ones keep ALWAYS); add `or Cine.playing()` to
  `MenuGate.blocked` for the photo key.

### CAM-10 (minor) The wanderer is frozen in his own close-ups (and in mid-air)
- Evidence: `cine.gd:193-195` sets the whole Player subtree DISABLED (the rig is a child, `player.gd:201`). `life: ["player"]`
  (`cine_lib_story.gd:46, 67, 92, 118`) only announces a cue (`cine_actor.gd:22-29`); nobody answers it. Close-ups of the wanderer:
  first_fire shot 4, ending_sky shot 4, ending_door shot 1 (36 deg, DoF). A jump that crosses a boss's pull line hangs in the air
  for the 7 s intro (no gravity while disabled). The opening shot does the same (`opening_shot.gd:66`).
- Fix (M): lock input, not process: `set_process_unhandled_input(false)` plus a zero move vector on the Player, keep physics and
  the rig (idle, breathing, cloth) running.

### CAM-11 (minor, binding rule) Cutscenes turn far depth of field on
- Evidence: `cine.gd:169-173` enables `dof_blur_far_enabled` and near for any scene with a `dof` shot: all five boss intros
  (`cine_lib.gd:84-131`), first_fire and ending_door. `.claude/skills/umbral-donts/SKILL.md` "Far DoF | off" and "Rejected ... far
  DoF"; `docs/THE_NIGHT.md:1052` "Far depth of field stays off"; `core/world/atmosphere.gd:271` "Far blur smears the stars, so it
  stays off." No DECISIONS.md row approves it for scenes (grep "dof": none).
- Fix (S): ask Luke. If not approved: near-only DoF (`cine.gd:172` false) and drop the far pass from `cine_warm.gd:31-33`.

### CAM-12 (minor) After a boss intro the view returns to where you looked at the pull, not to the boss
- Evidence: the hand-back targets `_pcam` (`cine.gd:495-497`), frozen since the player is disabled (`:194-195`); the Cine never
  calls `set_view` (BossFrame did, `boss_frame.gd:135`). `zz/boss_intro_shots.gd:76` even places the view 0.5 rad off the boss on
  purpose; its TIMES end at 5 s (`:7`), before the 7.2 s scene and its hand-back.
- Fix (S): at `_t >= _end_t` on a `hold_boss` scene, `player.set_view(BossFrame yaw/pitch to the boss)` and run the player's camera
  frame once so the spring glides to a view of the boss.

### CAM-13 (minor) The cutscene lens can end up behind a wall
- Evidence: `cine.gd:411` `clampf((d_hit - 0.4) / full, 0.2, 1.0)`: when a wall is nearer the look point than `0.4 + 0.2*full`, the
  lens is put at 20 % of the way, past the wall (5 m shot, wall at 0.8 m: lens at 1.0 m, 0.2 m beyond it). Contradicts `cine.gd:16`
  "The lens never ends up inside a wall". One ray, WORLD only, no radius.
- Fix (S): use `max(d_hit - 0.4, 0.3) / full` with no 0.2 floor, and a sphere cast (r 0.2).

### CAM-14 (minor, motion sickness) "Reduce Camera Shake" leaves most camera motion on
- Evidence: the option scales kicks and shakes only (`ui/access.gd:25-27`). Not scaled: strafe roll up to 3.5 deg
  (`player_camera.gd:80, 102, 115`), sprint FOV kick up to 14 deg (`:76, 99`), the landing dip (`:82-83, 116`; the setting's own
  text says landings no longer kick, `settings_menu.gd:370`), the scene handheld (`cine.gd:34, 465-468`, 0.06 m in some shots),
  TalkFrame's breathing (`talk_frame.gd:280-281`). Motion blur defaults on at 0.25 (`settings.gd:43`, has its own slider).
- Fix (S): multiply roll, FOV kick, land dip, cine drift and talk breathing by `Access.shake()`, or add a "Camera motion" option.

### CAM-15 (minor) No way to turn cinematics off
- Evidence: `cine.gd:102-104` reads `Settings.get("cinematics")`; `autoload/settings.gd` declares no such var, so it is always on.
  (docs/world_aaa/cinematics.md "Not done" lists it; PROBLEMS.md does not.)
- Fix (S): a bool in settings.gd (load/save/reset) and a checkbox in Interface.

### CAM-16 (minor) The conversation letterbox cuts across the live HUD
- Evidence: TalkFrame's bars are on layer 58 (`talk_frame.gd:112`), the HUD on 10 (`ui/hud.gd:106`) and not hidden in a
  conversation (TalkFrame has no HUD code; the Cine hides it, `cine.gd:189-192`). 6 % bars are 65 px at 1080: the hotbar's foot is
  36 px up (`ui/hotbar.gd:84-85`), the minimap sits 30 px from the bottom right (`ui/minimap.gd:113-116`).
- Fix (S): hide group `hud` while framed (as the Cine does) and restore in `_finish`.

### CAM-17 (minor) The conversation lens scales with the gameplay FOV slider
- Evidence: `talk_frame.gd:206` `Settings.fov * 0.62`, `:218` `* 0.7`; the slider is 50-90 (`settings_menu.gd:272`): 31 to 56 deg.
  At 56 deg with the lens 0.95 m behind the hood, the hood dominates. Camp does the same (`camp_rite.gd:98`).
- Fix (S): absolute 30 deg vertical (see section 3).

### CAM-18 (minor) `cine_h` is read but never set; two different default heights
- Evidence: read at `talk_frame.gd:194-195` and `cine_rig.gd:121-122`; no setter in the repo (grep). TalkFrame then puts every face at
  1.35 m (`:193`), CineRig assumes 1.7 m tall (`:125`). 1.35 suits a dwarf (head 1.21-1.54 m, `dwarf_rig.gd:200, 218-219`), not a
  human villager, which CAM-1's fix will frame.
- Fix (S): `set_meta(&"cine_h", tall)` in `villager.gd` after `:171`; `set_meta(&"cine_h", rig.head_top())` in `dwarf_npc.gd:_ready`.

### CAM-19 (minor) The summit scene is lost for good if the first entry is not quiet
- Evidence: `cine_triggers.gd:33-35` listens to `region_discovered`, which fires only on a fresh discovery
  (`realm_discovery.gd:164-168`); `_ready_for` (`:48-59`) refuses when riding, paused, a box or name card is up, or any live foe is
  within 18 m. A refusal hands the line back to the queue (`:45-46`) and the scene never comes again.
- Fix (S): keep a pending flag and retry on each later summit entry until it plays.

### CAM-20 (minor) A region plate can draw inside a letterboxed scene
- Evidence: the discovery banner is its own layer 12 (`discovery_banner.gd:131`), not group `hud`, and waits for combat, a boss name
  and the flight only (`:191`); `aurel_summit` is started by that same discovery 2.5 s later (`cine_triggers.gd:35`).
- Fix (S): add `or get_tree().get_first_node_in_group(&"cine") != null` to `discovery_banner.gd:191`.

### CAM-21 (minor) Making camp cuts in and out
- Evidence: `camp_rite.gd:103-104` copies the follow pose, then `_pose()` (`:157, 215-217`) puts the lens on the fire's circle on the
  first frame: a jump. `_end` sets the follow camera current at once (`:248-249`), also on interact after 1 s (`:162-165`) and on a
  blow (`:168-170`). Its bars are a fifth implementation (layer 66, 10 %).
- Fix (M): play the rite as a CineScene (world running, own fire anchor, `give_back` spring) or at least dip through black.

### CAM-22 (minor) After hollowing you respawn looking wherever you died looking
- Evidence: `player_vitals.gd:316-331` `_respawn_now` teleports with no `set_view`; the HUD fade covers it (`ui/hud.gd:397-404`).
  The flight sets a view on landing (`fire_flight.gd:141`).
- Fix (S): `player.set_view(<yaw facing the brazier's fire>, -0.18)` in `_respawn_now` (the brazier knows its facing,
  `realm_bosses.gd:16-21`).

### CAM-23 (minor) Backed against a wall, the boom stops at 0.5 m inside the wall
- Evidence: `player_camera.gd:300-301` `reach = maxf(reach, 0.5)`; probe radius 0.24 (`player.gd:172`). With the wanderer's back
  0.3 m from a wall the swung-in pivot is ~0.3 m from it and the lens is held 0.5 m back, ~0.2 m inside. The rise lifts it up to
  0.85 m (`:324-336`) but not forward. Nothing fades the wanderer near the lens (grep: no near-fade in core/player), which is why
  the floor exists. Tight interiors (the Keg) have no shorter boom (no interior code in player_camera.gd).
- Fix (M): let the boom come in to ~0.2 m and dither the wanderer's materials when the lens is within ~0.7 m of his head.

### CAM-24 (minor) A cutscene with no depth-of-field shot may hold the player 3-4 s after the camera has arrived
- Evidence: `cine.gd:502` requires `_attrs.dof_blur_amount < 0.0305`, but only scenes with a `dof` shot ever lower it
  (`:480, 490, 499-500`). `aurel_summit` and `ending_sky` have none (`cine_lib_story.gd:69-87, 94-114`); their amount is the follow
  camera's, which this project never sets (grep). If the engine default is above 0.0305 (not checked here), the hand-back runs to
  its ceiling `give_back*3+1` (`cine.gd:294`): 4.6 s and 5.8 s with the wanderer still frozen and the HUD hidden.
- Fix (S): `(not _dof or _attrs.dof_blur_amount < 0.0305)`.

### CAM-25 (minor) Shot changes that glide back and forth in the Keg; frame-rate-tied leftovers
- When B has no room (the keep: shelves 0.35-0.575 m behind him, `tavern.gd:416-418`; B's lens is 0.95 m behind his face) every
  exchange glides S -> A -> S (only A<->B are cuts, `talk_frame.gd:168`): a 0.5-1 s swoop per line. Fix: every change is a cut.
- Per-frame rates left after the per-second fix (PROBLEMS.md:200): `cine.gd:500` (0.004 per frame), `cine_stage.gd:126-127`
  (0.03 per frame).

### CAM-26 (polish) Dead or unwired pieces of the toolkit
- `boss_roar` is emitted (`cine_lib.gd:73`) and nothing listens (grep). The roar is BossKit's own timer.
- CineActor hooks (`cine_actor.gd:6-12`): no registrant anywhere; `actor_cue` signal (`cine.gd:29`): no `connect` (grep).
- `CineScene.fade_in` cannot work: `cine.gd:186-188` calls `fade_to(1, 0.01)` then `fade_to(0, fade_in)` in the same frame; the
  second overrides the first before `_veil_a` moves (`cine_stage.gd:117-120, 133`), so no black ever shows. No scene uses it yet.
- `CineRig` anchors `raid` and `point` (`cine_rig.gd:45-51`) and `CineScene.fade_out` are unused by any scene.
- TalkFrame calls another class's private `CineActor._hook` (`talk_frame.gd:114`).

### CAM-27 (polish) Story moments with no camera at all
- Covered: five boss intros (first per save, `cine.gd:140-147`), the ending sky (`story.gd:606`), the opening (own system).
- Never seen in play: first fire (CAM-4), the keep's last night (CAM-3). Fragile: the summit (CAM-19).
- Nothing: breaking a seal, each bell answered, the act changes (`acts.gd` stages 1-5), meeting the keep, the Act III epilogue
  (text cards only, `story.gd:381-389`), a great one's death (slow time and a kick, no framing, `boss_kit.gd:713-722`), the
  object "conversations" (door latch, bells: `quest_world.gd:249` passes no node, so no framing).

### CAM-28 (polish) Five letterboxes, three skip rules
- Bars: talk 6 % (`talk_frame.gd:24`), camp 10 % (`camp_rite.gd:21`), Cine 10.5-11.5 % (`cine_lib.gd:63`, `cine_lib_story.gd:46, 94, 118`),
  opening 11.5 % (`opening_shot.gd:19`), photo 12 % (`photo_mode.gd:146`). Skips: opening hold 0.8 s after 1.5 s with a hard cut
  (`opening_shot.gd:16-17, 139-142, 216-217`; its header says "skipping lands in the same state", `:10`), Cine hold 0.7 s after
  1.2 s through black (`cine.gd:31-32, 255-256`), camp a single press after 1 s with a hard cut (`camp_rite.gd:162-165`).
- Fix (M): one CineStage and one skip rule for all of them (section 6).

### CAM-29 (polish) Smaller camera items
- Boss name card lands on shot 1 (`boss_arena.gd:427` before `:435`; in 0.7 s, held 1.1 s, out 1.2 s, `boss_title.gd:11, 48-51`)
  and is gone by the face shot. Its own header says it is "centred over the upper third where the camera (BossFrame) has put him"
  (`boss_title.gd:4-5`), which is untrue under a Cine (shot 1 is low at the ground). Move it to the scene's last shot or the hand-back.
- Photo mode: hard-coded look speed 0.0022 that ignores the sensitivity and invert settings (`photo_mode.gd:57-59`); no pad look and
  pad cannot descend (physical Ctrl only, `:174`).
- Look-up limit 0.6 rad, 34 deg (`player.gd:48`) in a game about the sky.
- Bodies on `Layers.PROPS` are invisible to the boom (`layers.gd:9-11`; boom masks WORLD, `player_camera.gd:200, 267`) and have no
  near-lens fade: brazier bodies (`dressed_props.gd:152`), lamp posts (`lamp_places.gd:326`), villagers (`villager.gd:169`). Rocks and
  flora do fade (their shaders).
- The box's live portrait doubles the framed face (`dialogue.gd:105-126`); hide it while a frame is up (`hide_portrait()` exists, `:288`).
- Fire flight lands under 80 % ember-dark, not black (`fire_flight.gd` fade `color.a = smoothstep(...)*0.8`, `:212-220` layer 79), so its
  cut to the follow camera shows through.

### CAM-30 (polish) Line-level: comments that contradict code, stale values, strings
- `talk_frame.gd:5` says shot A is "low, a hand's width right of him"; the code is 0.42 m right and 0.18 m above the face (`:209`).
- `cine.gd:96` "True while a scene (or the opening shot) holds the camera": it does not include the opening, it does include a
  conversation (`:98`). `cine.gd:101` "Settings.cinematics, default on": no such setting. `cine.gd:35` "about 0.4 s to settle": at
  omega 8 a critically damped spring is 10 % off at 0.49 s, 2 % at 0.73 s.
- `player.gd:893` and `player_camera.gd:154` "Rides the existing land-dip pitch channel": `kick()` writes `_shake_want` (`:157`).
- `world/main.tscn:761-768` SpringArm x 0.5, spring_length 4.4, Camera fov 58: all overwritten at run time (`player.gd:226, 267`,
  `zone.gd:241`), and `world/main.gd:65` sets 3.7 a third time.
- `talk_frame.gd:199-200`: `_len = max(len, 0.4)` makes `_d` shorter than unit when the two stand closer than 0.4 m, shrinking every
  offset. Capsules keep them apart today (0.3 + 0.35 m), so latent.
- `camp_rite.gd:189` player-facing: with one kill since the last fire it reads "1 put down since the last fire: X, and 0 more behind
  them." Drop the clause when `nk == 1`.
- `ui/dialogue.gd:422` and `:413` hard-code "Esc" for leaving although the key is a rebindable action (`:470`); `:353` "continue on E".
- `zz/dialogue_portrait_shot.gd:49` wants villager "edda", which is a routine name (`village_cast.gd:236, 242`), not a villager;
  `:61` computes `west` and never uses it; `:72` talks to the keep and Hesk with `null` NPC, so its "story_keep_a/b" shots are the
  follow camera, never the TalkFrame. No harness or test ever shows the TalkFrame (code_graph: no zz file names it).

## 3. The NPC-conversation camera

### What the camera does today

**Villagers (62 conversations).** Nothing. `village_talk.start` opens the box (`village_talk.gd:67`), the box pauses the tree
(`dialogue.gd:313`), the follow camera freezes. The villager has snapped its yaw to the wanderer (`villager.gd:213-217`). The default
follow pose (CAM-1) puts the lens 0.95 m right, 0.66 m above and 3.64 m behind the wanderer's head, 10 deg down. The NPC's face, 1-2.4 m in
front, projects to x 0.37-0.40, y 0.41-0.50: beside the hood (0.34, 0.50), farther away and so smaller. If the player was looking
elsewhere when E was pressed (the target is chosen by distance and sight, `player_interaction.gd:46-65`, not by the view), the NPC
can be anywhere, including off screen. The box takes the bottom 290-318 px (`dialogue.gd:86-92`, portrait 262 px `:111`).

**The Keg's four (keep, Hesk, Brannoc, Harrow): TalkFrame.**
- Start: a new camera at the follow pose (`talk_frame.gd:96-109`), spring toward shot A, omega 7 (`:19, 235`); 6 % bars ease in
  over 0.9 s (`:158-159`). The first shot is always A, chosen before any wall answer (CAM-6).
- Shot A: lens at wanderer face (`player + 1.55`, `:192`) - 0.95 m back + 0.42 m right + 0.18 m up; looks 0.2 m left of the NPC's
  face (`npc + 1.35`, `:193-196`), lowered 30 % of the half-frame (`:219`); FOV `Settings.fov*0.62` = 33.5 deg at default.
  Projection: wanderer's head x 0.28-0.37 at 1.03 m from the lens, the NPC's face x 0.55-0.58, y 0.35-0.36. Each 10 cm of hood
  at that distance is about 9 % of the frame's width, so the hood fills the left-centre and the NPC is wedged against it near
  the middle, not on the right third the comment promises (`:5`). The lens is below the hood's top, so the hood also fills the
  frame's height on that side.
- Shot B (choices up, after typing ends + 0.7 s, `:146-149`): over the NPC's other shoulder: the axis jump (CAM-2).
- Every shot pushes in 20 % and narrows 10 % over 15 s (`:21-23, 225-226`); a 1.2 cm breathing drift (`:280-281`).
- Shot S if B has no room: 2.5-3 m to the +r side at mid height, `Settings.fov*0.7`; S<->A changes glide (CAM-25).
- Neither person turns or animates (CAM-5). The HUD stays up under the bars (CAM-16). The box shows a second, live, portrait.
- End: spring home, omega 5 + 3t, snap at 3.5 s if the player moved (CAM-8). Blocks any Cine for those seconds (CAM-3).

**Tall / short / slopes / indoors.** Faces are flat-line framed (`d.y = 0`, `:198`) with each lens at its own face height, so a
slope tilts the shot naturally. Heights are guesses: wanderer 1.55 (the camera pivot height, `main.tscn:756`, not his head socket,
`character_rig.gd:200-220` puts that at 1.64 m), every NPC 1.35 (CAM-18). Indoors, only the three lens points are tested, late, by
one thin ray each (CAM-6, CAM-7); the sight line to the face is never tested.

### Why it looks wrong (in one paragraph for Luke)
For nearly everyone there is no conversation camera, and the gameplay camera's over-the-shoulder offset parks the speaker right
next to the back of your hood. For the four in the Keg there is one, but it breaks the oldest rule of dialogue filming (both cameras
on the same side of the line between the two people): every cut swaps who is on the left. On top of that nobody turns to face
anybody, the speaker's face never moves, the first shot can start inside a wall, and leaving drags the view for seconds and then jumps.

### The fix, with numbers (talk_frame.gd unless named)
1. Frame everyone: CAM-1's three lines in `village_talk.gd`; `cine_h` from each rig (CAM-18).
2. Turn them first, under the opening cut: wanderer's visual yaw to the NPC; NPC process ALWAYS while framed (CAM-5).
3. One side of the line for every lens: A, B and S all on +r. B lens `_nf + _d*BEHIND + _r*SH`, look `_ph - _r*off`.
4. Lens geometry (replaces `:205-220`), L = flat distance between them:
   - BEHIND 1.15 m (was 0.95); SH = 0.62 + 0.2 * clamp((1.8 - L) / 0.8, 0, 1) m (was 0.42 fixed; wider when they stand close);
   - lens height = the mean of the two eye heights, +0.05 m in A (was +0.18 over the wanderer / +0.1 over the NPC);
   - FOV 30 deg vertical, absolute (was `Settings.fov * 0.62`);
   - composition, not a fixed 0.2 m aim offset: `off = 0.32 * tan(fov/2) * aspect * dist`; A looks at `_nf - _r*off`, B at
     `_ph - _r*off` (subject's eyes on the outer third), LOWER stays 0.30 (eyes at y ~0.36, above the box).
   - Projected for NPC eyes 1.35 and 1.65 m, L 1.0 / 1.8 / 2.8: A puts the NPC at x 0.66, y 0.36 and the wanderer's head at
     x 0.39 / 0.35 / 0.30, 1.27-1.41 m from the lens; B puts the wanderer at x 0.34, y 0.36 and the NPC's head at x 0.61 / 0.64 / 0.70.
5. Room: decide the first shot only after the first ray round; re-switch when the current shot loses room; clearance ray to
   lens + 0.3 m and a lens -> face ray; S tried on both sides; if nothing fits, the follow camera stays (as now, `:153-156`).
6. Every change of shot is a cut; keep the slow push-in (it is good).
7. Hide the HUD and the box portrait while framed; keep the 6 % bars.
8. Hand-back: on any move or look input, omega 25; never a snap at 3.5 s. Release instantly when a Cine wants the lens (CAM-3).
9. Prove it: a windowed `zz/talk_shots` harness talking to Hesk, the keep and two villagers with the real NPC node (unlike
   `dialogue_portrait_shot.gd:72`), and a headless test that unprojects both faces in A and B and asserts the wanderer is left and the
   NPC right in both.

## 4. Cutscene toolkit plan (small, reusing what exists)

The base is sound: `CineScene` as data (`cine_scene.gd`), anchors read live (`cine_rig.gd`), one damped spring for every join and the
hand-back (`cine.gd:437-451`), cues with `must` on skip (`:247-256`), a stage with bars, veil, subtitles, card and hint
(`cine_stage.gd`), warmed under the loading screen (`cine_warm.gd`). What it lacks is reach and proof. In order:
1. Fix what exists: CAM-3, CAM-4, CAM-9, CAM-10, CAM-12, CAM-13, CAM-24, the `fade_in` no-op (CAM-26), the toggle (CAM-15).
2. One stage, one skip: the opening shot, the camp rite and the flight use `CineStage` and the Cine skip (hold 0.7 s, dip through
   black). The camp becomes a CineScene with the fire as anchor; the opening keeps its pose function but its bars, card, hint and
   skip come from CineStage.
3. A `two_shot` helper shared by TalkFrame and scenes: given two anchors and A/B/S, return lens and look by the composition rule
   of section 3, so conversations inside cutscenes (Aurel, the keep's ending) frame the same way.
4. A `face` actor task that runs on a paused tree (both figures turn in 0.3 s under a cut), and a real `life` answer for the
   wanderer (do not disable his rig).
5. Short beat scenes (4-6 s, two or three shots, `paused: false`, `lock_player`) built from anchors the callers already have: a seal
   breaking (the seal node), each bell answered (the bell node), the keep's first meeting (keep + door), the Act III epilogue (fire +
   door, replacing the text-only cards), a great one's fall (boss anchor, the slow time already there). Each once per save (`flag`).
6. A capture harness `zz/cine_shots` that plays every `CineLib.ids()` with real anchors and saves a frame every 0.4 s through the
   hand-back (what docs/world_aaa/cinematics.md "To capture" already asks for), plus headless tests for the two dead triggers.

## 5. What is good
- The boom (`player_camera.gd:246-336`): sphere cast with a fast pull-in and slow ease-out, thin posts let through by a 5-ray width
  test (`:193-218`), trunks ignored on horseback with a yaw-rate look-ahead (`:381-418`), the shoulder swing-in judged from the
  full-shoulder spot so it cannot feed back on itself (`:452-519`), the rise over the hood when squeezed (`:322-336`).
- Every camera motion is eased per rendered frame and frame-rate independent (`:91-120`, the impulse spring `:104-114`); the jump
  hold and look-ahead (`:165-183`) and the interpolated stair offset (`player.gd:379-385`) are thoughtful.
- Lock-on aims from the shoulder pivot, tips down when close and clamps tall bosses (`player_targeting.gd:239-268`).
- The stick has a dead-zone ease and a turn boost (`player.gd:357-365`); sensitivity, invert and FOV apply live (`zone.gd:241-245`).
- BossFrame (`boss_frame.gd`) is a careful fallback: yaw/pitch only, hands back on any input, zooms a small boss to fill 47 % and
  keeps his head under the name card.
- The Cine sequencer's smoothness rule and its no-allocation discipline; PhysLate used correctly for late answers.
- The fire flight's arc clears the land and lands behind the wanderer facing the fire (`fire_flight.gd:47-63`).

## 6. Not checked
- Nothing was seen in a running game (no Godot run, by instruction); all framing numbers are projections of the code's values.
- Whether `SceneTree.physics_frame` fires and space queries answer while the tree is paused (TalkFrame, photo mode and the opening
  rely on PhysLate during a pause). If they do not, TalkFrame's rays never answer and every lens is "clear" (CAM-6 worsens).
- The engine default of `CameraAttributesPractical.dof_blur_amount` (CAM-24 depends on it).
- The wanderer's drawn hood width; I used head-centre positions and per-10-cm scale instead.
- The Keg's exact geometry around Hesk's and Brannoc's seats (whether B or S have room there).
- The opening shot's first-shot comment ("4 m in front", `opening_shot.gd:160`) against the start yaw.
- Audio ducking under boss intros beyond the Cine's own `music` cue (MixDirector not read).
- Files read only in part are listed below; another auditor should sweep them for camera use.

## 7. Coverage

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| core/cine/cine.gd | 650 | yes | sound sequencer; CAM-9, 10, 11, 12, 13, 24, 26, 30 |
| core/cine/cine_actor.gd | 133 | yes | hooks nobody registers; fallbacks fine |
| core/cine/cine_lib.gd | 135 | yes | five intros well authored; far DoF; boss_roar unwired |
| core/cine/cine_lib_story.gd | 125 | yes | four scenes; two unreachable from play |
| core/cine/cine_listen.gd | 27 | yes | fine; only sets `attend` |
| core/cine/cine_rig.gd | 125 | yes | fine; raid/point anchors unused; 1.7 default vs 1.35 in TalkFrame |
| core/cine/cine_scene.gd | 84 | yes | clean data spec; fade_in cannot work (in cine.gd) |
| core/cine/cine_stage.gd | 143 | yes | fine; per-frame hint fade |
| core/cine/cine_triggers.gd | 59 | yes | first_fire dead (CAM-4); summit fragile (CAM-19) |
| core/cine/cine_warm.gd | 56 | yes | fine (hidden under the loading screen's layer 120) |
| core/cine/talk_frame.gd | 298 | yes | the conversation camera: CAM-2, 6, 7, 8, 16, 17, 18, 25 |
| core/player/player_camera.gd | 519 | yes | strong; CAM-14, CAM-23 |
| ui/dialogue.gd | 681 | yes | pauses the world; hint strings hard-code Esc/E |
| core/story/opening_shot.gd | 226 | yes | own system; hard-cut skip; frozen wanderer |
| core/story/photo_mode.gd | 228 | yes | fine; ignores settings; enters during a Cine |
| core/world/camp_rite.gd | 288 | yes | cuts in/out; "and 0 more" string |
| core/world/fire_flight.gd | 220 | yes | good arc; 80 % fade at the cut |
| core/enemy/boss_frame.gd | 147 | yes | good fallback |
| core/util/phys_late.gd | 196 | yes | correct; "never answered = clear" drives CAM-6 |
| zz/dialogue_portrait_shot.gd | 80 | yes | never frames; stale id; unused var |
| zz/boss_intro_shots.gd | 116 | yes | stops at 5 s, before the hand-back |
| core/player/player.gd | 962 | partial (160-395, 820-962, camera greps) | camera input and frame order fine |
| core/player/player_targeting.gd | 358 | partial (239-284) | lock view good |
| core/player/player_interaction.gd | 94 | yes | sensor 3.2 m; no turn to the NPC |
| core/player/player_vitals.gd | 483 | partial (285-360) | respawn keeps the view |
| core/player/player_mount.gd | 62 | partial (50-62) | eased horse pivot |
| core/story/story.gd | 646 | partial (100-125, 200-410, 585-646) | talk/end/ending paths: CAM-3 |
| core/life/village/village_talk.gd | 288 | yes | no framing (CAM-1); good guard when the box closes unsignalled (`:270-272`) |
| core/life/village/villager.gd | 1431 | partial (140-260) | yaw snap; capsule from head_top |
| core/npc/dwarf_npc.gd | 695 | partial (83-160, greps) | turns only in _process |
| core/npc/bartender.gd | 371 | partial (360-371, greps) | no turn |
| core/world/boss_arena.gd | 687 | partial (120-145, 420-450) | name card before the Cine |
| core/enemy/boss_title.gd | 66 | yes | layer 41, 3 s; header assumes BossFrame framing |
| core/world/realm/discovery_banner.gd | ~230 | partial (130, 161-200) | not held for scenes |
| core/util/phys.gd | 182 | partial (1-80) | read for threading rules |
| core/face/face_bus.gd | 165 | partial (1-40) | dormant: no rig attached |
| core/world/atmosphere.gd | n/a | partial (255-275) | far DoF off, with reason |

Memory used: none beyond the stored working preference to check before claiming.
