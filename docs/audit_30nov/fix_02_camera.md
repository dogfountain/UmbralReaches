# Fix log 02: camera and cinematics (fixer seat, 30 Nov)

Brief: implement every finding of 02_camera_cinematics.md (CAM-1..CAM-30 and line-level notes) in my files, the story audit's
cutscenes (01_story.md section 7.2) and ST-7. Godot was NOT run (another agent is running the game from this tree). Every
edited .gd was checked with `gdparse`. "Verified" below means read in the current code, not seen in a running game.
Ownership change mid-task (coordinator): autoload/settings.gd and the settings menu belong to the UI fixer; I read
`Settings.cinematics` (Cine.enabled, unchanged) and `Access.shake()` ("Reduce Camera Shake") and list other keys under Needs.

Lint before: `lint: calls=528 has_method=231 private_get=38 round_comments=851` (exit 0).
Lint after: no LINT line for any file of mine. The run still exits 1 on three files of other fixers (core/world/mount/horse.gd
1204 lines; world/areas/ossuary/oss_hall.gd and ossuary.gd over their +50), which other seats are editing right now.

## Status per finding

| Id | Status | Where (current lines) / why |
|---|---|---|
| CAM-1 | DONE | `core/life/village/village_talk.gd`: `_frame` member; `TalkFrame.begin` in `start()` after the portrait; `_frame.line()` in `_show()` before the box's line; `_frame.end()` first thing in `_end()` (also reached by Esc through `_on_closed`). Verified first: only story.gd called TalkFrame; 62 villager conversations had none. |
| CAM-2 | DONE | `core/cine/talk_frame.gd` rewritten: every lens on one side of the line (`_side`, chosen once from the first wall answers: the wanderer's right on a tie), A lens `_ph - d*BEHIND + side*sh`, look `_nf - side*off`; B lens `_nf + d*BEHIND + side*sh`, look `_ph - side*off`; S on the same side. Wanderer screen-left, NPC screen-right in A and B (or the mirror, kept for the conversation). Derivation checked by hand against the report's projections. |
| CAM-3 | DONE (in my files) | `Cine.playing()` now `scene_up() or TalkFrame.framing()` (a frame that is handing back does not block a scene); `Cine.play_scene` calls `TalkFrame.release_now()` and `begin(sc, ctx, from)` starts its spring from the conversation's lens, so `ending_door` plays after the keep's last conversation and glides out of it. No story.gd change needed. |
| CAM-4 | DONE | `core/cine/cine_triggers.gd` `_on_fire`: no `kindled() > 0` test (verified: brazier.gd sets `lit` before emitting, so it always counted 1). The scene is owed at the first valley fire kindled with the keep met and the scene unseen. |
| CAM-5 | DONE | talk_frame `_start/_wake/_take/_turn_wanderer`: the NPC's process ALWAYS while staged (restored at end), the wanderer's `Visual` yaw set to face the NPC under the opening cut (eased over ~0.5 s when there is no lens). Villager: `villager.gd` interact no longer snaps; the attend branch of `_process` eases her yaw to the speaker (rate 7/s). Dwarves/keep turn with their own attend code now that they run. FaceRig.attach: NOT called, on purpose: no NPC rig has its bones (it wants `Head/Jaw/LeftEye`; DwarfRig/VillagerRig bones are lowercase `head/jaw/lid`), so it would be dormant; the in-world mouth and hands come from the NPCs' own pose code, which now runs through the pause. |
| CAM-6 | DONE | talk_frame: rays asked at `_start`; the lens is not taken until `WAIT_TICKS` (2) physics ticks have passed (counted on `physics_frame`) or 0.35 s; the opening is a cut. `_switch()` runs whenever the current shot lost room (two blocked answers running). |
| CAM-7 | DONE | talk_frame `_rays`: per lens a clearance ray from the near face to 0.3 m past the lens (any hit = no room) and a sight ray lens -> filmed face (stops 0.3 m short), mask WORLD+PROPS, excluding the wanderer and every CollisionObject3D under the NPC; S tested on both sides. |
| CAM-8 | DONE | talk_frame `end()/_home()`: the follow view is set toward the NPC (`Player.set_view(yaw, -0.18)`); from A a smootherstep blend to the LIVE follow camera (0.9 s, 0.3 s once the follow camera moves), no 3.5 s snap; from B or S a clean cut on the next frame. |
| CAM-9 | DONE (mine) / NEED | `cine.gd` play_scene: world-running scenes `PROCESS_MODE_PAUSABLE`, paused scenes ALWAYS. `ui/menu_gate.gd`: `blocked(node, scene_ok := false)` is true while `Cine.playing()`, so photo mode, the map and the panels do not open over a scene. NEED (UI fixer): settings_menu.gd:829 should call `MenuGate.blocked(self, true)` so Esc can pause a world-running scene; until then the settings menu is refused during a scene. |
| CAM-10 | DONE (seam) / NEED | `cine.gd` `_lock()/_lock_tick()`: uses `Player.input_locked` when the player has it (process keeps running: breathing, cloth, landing); without it the old process-off, but never in mid-air: input-deaf (unhandled input off) until he lands, at most 1.2 s. NEED (wanderer fixer): add `var input_locked := false` to player.gd (see Needs). |
| CAM-11 | DONE (Luke's ruling) | `cine.gd` begin: `dof_blur_far_enabled = false` always, near only when a shot has `dof`; `_focus` no longer writes far distance/transition; `cine_warm.gd` warms the near pass only. |
| CAM-12 | DONE | `cine.gd` `_view_boss()`: at the start of the hand-back of a `hold_boss` scene with a boss, `set_view` toward the boss (BossFrame's SIDE, LOOK_HEIGHT, pitch clamps) and, with the player's process off, the CameraRig/Pitch nodes turned so the spring's target is that view. NEED (enemies/arena fixer) for zz/boss_intro_shots.gd TIMES to run past 7.2 s: not my file. |
| CAM-13 | DONE | `cine.gd` `_frame`: sphere cast (r 0.2, `_wq`) look -> lens; lens at `max(safe - 0.15, min(0.3, safe/2))` with no 20 % floor. Header comment now true. |
| CAM-14 | DONE | `player_camera.gd` `_update_camera`: sprint FOV kick, strafe roll and landing dip multiplied by `Access.shake()`; the Rift Step's FOV burst too (`_cam_frame`); `cine.gd` handheld drift and talk_frame breathing likewise. Motion blur has its own slider (UI fixer's). |
| CAM-15 | NOT MINE NOW | Cine.enabled() already reads `Settings.cinematics` (absent = on); the UI fixer adds the setting and its checkbox. |
| CAM-16 | DONE | talk_frame `_take()` hides group `hud` (if showing) while framed; restored at `end()`/`_drop()`/`_finish()`. |
| CAM-17 | DONE | talk_frame: `FOV` 30 deg absolute (S 34 deg); no Settings.fov. camp_rite.gd:98 is not mine (NEED). |
| CAM-18 | DONE | `villager.gd` _ready: `cine_h` = rig.head_top(), `cine_eye` = rig.hc.y * Rig.SCALE; `dwarf_npc.gd` and `bartender.gd` _ready: `cine_h` = head_top(), `cine_eye` = head_top() - 0.16 (= H + 0.81, the head centre). talk_frame reads `cine_eye`, else `cine_h * 0.92`, else 1.35; the wanderer's eye 1.64 (character_rig.gd head socket: 0.94+0.04+0.3+0.36). |
| CAM-19 | DONE | cine_triggers `_places()`: the summit (and the Rift) owed on every entry while unseen, until it plays; given up (line back to the queue) when he leaves, owed again on the next entry. |
| CAM-20 | NEED | discovery_banner.gd:191 not mine. |
| CAM-21 | NEED | camp_rite.gd not mine. |
| CAM-22 | NEED | player_vitals.gd not mine. |
| CAM-23 | PARTLY DONE / NEED | `player_camera.gd`: boom floor 0.5 -> `BOOM_MIN` 0.3 m (probe 0.24 + a hair), so the lens is no longer held 0.2 m inside a wall; the existing rise lifts it over the hood. The near-lens fade of the wanderer is the rig's (character_rig / robe materials: not mine; per-instance `transparency` was not used because it switches the wanderer's shaders to the alpha pipeline at run time, an untested compile hitch). |
| CAM-24 | DONE | `cine.gd` `_arrived`: `(not _dof or amount < 0.0305)`. |
| CAM-25 | DONE | talk_frame: every change of shot is a cut (`_cut` resets the spring); `cine.gd` hand-back DoF ease per second (0.48*delta); `cine_stage.gd` `show_hint` per second (3.6/s). |
| CAM-26 | DONE | `cine_lib.gd`: dead `boss_roar` emit cue removed. `cine_stage.gd` `veil_now()` + `cine.gd` begin: `fade_in` now opens on black and fades up. `CineActor.hook_of()` public; talk_frame uses it (no private `_hook` call). Unused anchors `raid`/`point`: `point` is now used by the new scenes; `actor_cue` signal kept as API (announce). |
| CAM-27 | DONE | The scenes below (story audit 7.2) plus CineTriggers wiring. |
| CAM-28 | PARTLY | Cine and TalkFrame share CineStage and one skip rule (hold interact 0.7 s after 1.2 s, dip through black). The opening (core/story), camp (core/world), photo mode and the flight are not mine: NEED. |
| CAM-29 | PARTLY | Box portrait: talk_frame `_take()` calls `ui.hide_portrait()` while framed. Boss name card timing (boss_arena.gd/boss_title.gd), photo mode look speed/pad, look-up limit (player.gd:48), PROPS bodies and the boom, the flight's 80 % fade: not mine, NEED. (Adding PROPS to the boom mask in player_camera.gd was NOT done: villagers are PROPS capsules and would yank the boom in every time one walks behind the wanderer; it needs the near-lens fade first.) |
| CAM-30 | DONE (mine) | talk_frame header rewritten (shot A described as built); `cine.gd` playing()/enabled() comments, OMEGA comment (10 % at 0.49 s, 2 % at 0.73 s); `player_camera.gd` kick() comment (shake channel); talk_frame `_geo` unit `_d` whatever the distance. main.tscn values, camp_rite string, dialogue.gd hint strings: not mine (NEED). zz/dialogue_portrait_shot.gd: see Tests. |
| ST-7 | DONE (scenes) | `cine_lib_story.gd` `aurel_who()`: "Aurel" only once a great one is slain (`Travel.bosses_slain`) or `rim_edict_3` has been read (`CodexStore.has_read`), else "A voice from the sky"; used by every scene subtitle of his. aurel_voice.gd:125 is the story fixer's (NEED: same rule; `CineLibStory.aurel_who()` can be called by path). |
| ST-22 | DONE | First fire owed for 25 s near the fire (retried while foes are near); a fire lit before the keep was met no longer forfeits it. |

## Cutscenes built

All are tables in `core/cine/cine_lib_story.gd` (builder function named), played by the existing sequencer (`core/cine/cine.gd`):
skippable (hold interact 0.7 s after 1.2 s, dip through black), the wanderer input-locked, the HUD hidden, 11 % bars on layer 70
(over the HUD's layer, which is hidden anyway), the music and beds ducked for the scene (`CineScene.duck`, new, default -8/-5 dB),
Aurel's lines subtitled from `AurelVoice.LINES` with ST-7's speaker rule, near-only DoF, once per save (`cine_<id>` flag), and
none when `Settings.cinematics` is off. Each scene refuses to begin if an anchor it names is missing (`Cine._anchors_ok`, new),
so no lens is ever put at the world origin. Triggers marked "CineTriggers" are wired already (core/cine/cine_triggers.gd, mine);
the others need the story code (see Needs).

| Scene id | Shows | Len | Builder | Triggered by |
|---|---|---|---|---|
| `fall_thornwarden`, `fall_bone_abbot`, `fall_r37_anchoress`, `fall_r37_hierarch` | low on the body as it settles (the Anchoress: on her face), the crane up off it to the sky, the sky held while Aurel's `boss_<id>` line plays (the Crown: a longer hold on the empty horn). The death line stays the arena's own emote (not duplicated). | 9.4 s (Crown 10.2) | `_fall` | CineTriggers: `Events.enemy_killed` (records where/how tall) + `Events.boss_slain(id)` (not the Warden), owed 10 s within 45 m, after 1.2 s |
| `bell_first` | the wanderer low at the bell looking up its frame; a cut to the summit's sky from where he stands; held while Aurel's `bell` line plays (his bell stroke) | 8 s | `_bell_first` | CineTriggers: `Events.quest_changed` on a `Chains.BELLS` quest when `QuestBook.bells() == 1`; waits for the box to close (owed 40 s) |
| `summit_ward` | the ward's veil from the wanderer's side, then the look up the Ward Stair to the dais | 6 s | `_summit_ward` | CineTriggers: `Events.seal_broken("summit")`, the `ward_seal` node with `seal_id == "summit"` |
| `rift_first` | over the shoulder to the summit, the crane up and back over the burning ground, the turning sky held; Aurel's `rift` line | 10 s | `_rift_first` | CineTriggers: in region `rift` (realm_discovery's `region`), on every entry until played |
| `aurel_summit` (existing, fixed) | as before; now retried on later entries (CAM-19), speaker per ST-7 | 9 s | `_aurel_summit` | CineTriggers: in region `summit` until played (not after the Warden) |
| `first_fire` (existing, fixed) | as before; shot 2/3 tilt now climbs toward the Stair (ST-6 note); wordless if Aurel's `fire_1` was already said | 12 s | `_first_fire` | CineTriggers: `Events.brazier_kindled` for a `QuestDB.BRAZIERS` fire, keep met, owed 25 s within 16 m (CAM-4, ST-22) |
| `latch` | low behind the wanderer on the dais, the door in the sky over him; the crane toward it; held. Wordless (the choice's text was just read) | 9 s | `_latch` | CineTriggers: `Events.quest_changed("the_latch")` once `QuestBook.pick("the_latch") != ""`; plays when the door_latch box closes |
| `town_reedholm`, `town_fallowmere`, `town_lastlight` | over the shoulder toward the town's middle, the rise up and over it, held; a title card with its name and line from `reach_towns_plan.gd` TOWNS | 8 s | `_town` | CineTriggers: wanderer within r + 12 m of `TOWNS[t].c` (1 Hz check) |
| `wonder_sky_chain`, `wonder_upward_falls`, `wonder_star_crater` | over the shoulder, the tilt up the height of it (60 / 44 / 14 m), held. Wordless | 8 s | `_wonder` | CineTriggers: within 60 m of its WorldLanes site (`sky_chain`, `upward_falls_weir`, `star_crater_ground`) |
| `maud_door` | the door close (near DoF on it), the wanderer before it (cut), the pull back to the house | 8 s | `_maud_door` | CineTriggers: `quest_changed("three_knocks")` once picked; door from `quest_chains_deepen_a.gd` PICKUPS.maud_door.near |
| `iorweth_home` | the pilgrim in the road (he looks back at the wanderer 2 s), the lens holding behind the wanderer as he walks on (his own routine), the rise to the road | 10 s | `_iorweth_home` | CineTriggers: `quest_changed("last_ringer", done)`, nearest villager whose id begins `iorweth` within 30 m |
| `first_hollowed` | back at the fire: low on him rising in its light, then behind him, the way back out; Aurel's `hollowed` line | 6 s | `_first_hollowed` | CineTriggers: `Events.hollowed` claims the line; the scene plays after the respawn (waits while hollowing) |
| `brannoc_bell` | Brannoc's face close (he speaks), over his shoulder to the wanderer (cut), the pull back to the Keg (cut). Subtitled from DialogueDB brannoc node `reveal` when the story adds one; wordless otherwise | 12 s | `_brannoc_bell` | NEEDS the story: see Needs (story.gd `talk()`) |
| `ending_door` (existing, fixed) | plays now (CAM-3), starting from the conversation's lens | 12 s | `_ending_door` | story.gd `_end()` (unchanged) |

Not built: the Act III epilogue cards (story.gd:381-389 text cards: a scene there needs the story fixer to choose the beat), the
named rares' rises (no arena object).

## Needs from others

**UI fixer (owns autoload/settings.gd, the settings menu, ui/):**
- A setting `talk_camera` (bool, default on, saved/loaded/reset like `cinematics`) with a checkbox "Conversation camera" in
  Interface. `TalkFrame.camera_on()` already reads `Settings.get("talk_camera")` (absent = on). Off: conversations keep the follow
  camera, but both people still turn to each other. (I kept it separate from `cinematics`, which you described as "skip story
  cutscenes": a player who skips scenes may still want the conversation camera.)
- `cinematics`: nothing more from me; `Cine.enabled()` reads it (absent = on). With it off, CineTriggers owes nothing and Aurel's
  lines stay with his quiet-moment queue.
- ui/settings_menu.gd:829 `MenuGate.blocked(self)` -> `MenuGate.blocked(self, true)`: `MenuGate.blocked` now refuses every menu while
  `Cine.playing()` (CAM-9: photo mode, the map and the panels opened over a scene); a world-running scene now pauses with the tree
  (PROCESS_MODE_PAUSABLE), so the pause menu may open over it, and should. Until then Esc does nothing during a scene.
- "Reduce Camera Shake" (`Access.shake()`, HudPrefs.reduce_shake) now also holds the sprint FOV kick, the strafe roll, the landing
  dip, the Rift Step FOV widening, a scene's handheld drift and the conversation lens's breathing. Its menu text may say so.
- ui/dialogue.gd:353/413/422 hard-code "E"/"Esc" (CAM-30): use `InputSetup.live_label` for `interact` and `toggle_settings`.
- core/story/photo_mode.gd:57-59/174 (CAM-29): look speed from Settings.mouse_sensitivity and invert_y; pad look and descend.
  (Photo mode is now refused during a scene or a framed conversation by MenuGate.)
- core/world/realm/discovery_banner.gd:191 (CAM-20): also wait while `Cine.scene_up()` (a region plate drew inside a scene).

**Wanderer fixer (core/player/player.gd and the rig; player_camera.gd is mine):**
- CAM-10: `var input_locked := false` on Player. While true: `wish` zero and `sprint` false in `_physics_process` (player.gd:443-454),
  no jump / dodge / slide / interact / cast reads, `_unhandled_input` returns at once (no mouse look), the stick look in `_process`
  (player.gd:347) ignored; physics, gravity, the rig and the follow camera keep running. `Cine._lock()` already uses it when present
  (`"input_locked" in _player`), and falls back to process-off (held until he lands) without it.
- CAM-23: a near-lens fade of the wanderer (robe, hood, staff, gauntlets): a pixel-dither distance fade when the lens is within
  ~0.7 m of the head (StandardMaterial3D `distance_fade_mode = PIXEL_DITHER` or the same discard in robe_wave.gdshader), so the
  boom (now 0.3 m minimum) can come right in against a wall. I did not use per-instance `transparency`: it moves those shaders to
  the alpha pipeline at run time (an untested compile hitch).
- CAM-29: look-up limit `pitch_max` 0.6 rad (player.gd:48) in a game about the sky.
- CAM-22: core/player/player_vitals.gd `_respawn_now` (:316-331): `player.set_view(<yaw toward the fire>, -0.18)` after the teleport.
- CAM-30: world/main.tscn:761-768 SpringArm x 0.5 / length 4.4 / Camera fov 58 are overwritten at run time (stale values);
  player.gd:893 "Rides the existing land-dip pitch channel" (kick() writes the shake channel; fixed in player_camera.gd:154 only).

**Story fixer (core/story/**):**
- ST-7 in core/story/aurel_voice.gd:125 (the queue's `Aurel: "..."` label): use the same rule as the scenes:
  `preload("res://core/cine/cine_lib_story.gd").aurel_who()` ("A voice from the sky" until a great one has fallen or `rim_edict_3`
  is read).
- Brannoc's bell (story audit 7.2 #3): in core/story/story.gd `talk(conv_id, npc, player)`, before `ui.open(...)`: when
  `conv_id == "brannoc"` and `QuestDB.test("boss:thornwarden,boss:bone_abbot", world())` and `not flag("cine_brannoc_bell")` and
  `is_instance_valid(npc)` and `Cine.enabled()`: `var c := Cine.play(self, "brannoc_bell", {"npc": npc})`; if `c != null`,
  `c.finished.connect(func(_s: bool) -> void: talk(conv_id, npc, player), CONNECT_ONE_SHOT)` and return true; else go on as now.
  And a node `"reveal": {"say": "<Brannoc's line: the door is hung to a bell, not a crown>", "next": "hub"}` in DialogueDB
  CONV.brannoc so the scene has his words as subtitles (it is wordless without it).
- The Act III epilogue (story.gd:381-389, text cards) has no scene: if wanted, pick the beat and call a CineLib scene there.
- core/story/opening_shot.gd (CAM-10/CAM-28): its own bars/skip/hard cut and the frozen wanderer; it could use CineStage and the
  Cine skip rule (hold 0.7 s, dip through black). core/life/encounters/director.gd: add the `cine_*` flags to the Deeper Night's
  refiled list if the scenes should replay in NG+.

**World fixer (core/world/**):**
- CAM-21/CAM-17/CAM-30: core/world/camp_rite.gd cuts in and out (play it as a CineScene with the fire as anchor, or dip through
  black), its lens is `Settings.fov * k` (:98), and the "and 0 more behind them" string (:189) when `nk == 1`.
- CAM-29: core/world/fire_flight.gd lands under an 80 % fade (:212-220): to black at the cut.
- CAM-4: nothing needed from brazier.gd any more (the trigger no longer depends on the signal order).

**Enemies / arena fixer:**
- CAM-29: core/world/boss_arena.gd:427 shows the name card before `Cine.boss_intro` (:435): show it at the scene's last shot or
  its hand-back (`Cine` emits `shot_started(i)` and `finished`); core/enemy/boss_title.gd:4-5 header assumes BossFrame framing.
- CAM-12 check: zz/boss_intro_shots.gd TIMES stop at 5 s: extend to ~10 s to see the hand-back now turning to the boss.

**Tools / integrator:**
- Add `talk_frame` and `cine_lib` (new, world-free, headless) to tools/fast_tests.txt. Their `.gd.uid` files will be made by the
  next `godot --import` (I could not run Godot).
- docs/world_aaa/cinematics.md "Dialogue framing (TalkFrame)" and "The scenes" are out of date now (not my file): the header of
  core/cine/talk_frame.gd and the table above are the current truth.

## Tests to run

From `tools/code_graph.py impact` on the edited files (cine.gd, talk_frame.gd, cine_triggers.gd, cine_lib_story.gd, cine_stage.gd,
cine_warm.gd, menu_gate.gd, village_talk.gd, villager.gd, dwarf_npc.gd, bartender.gd, player_camera.gd):
- New: `talk_frame_test` (the conversation lens on a bare stage: no shot before the wall answers, A and B on the same side of the
  line with the NPC's eyes on the right third and above the box, the wall case, the hand-back), `cine_lib_test` (every CineLib
  scene builds, 4-16 s, skippable/locked/letterboxed/ducked, once per save, every anchor known, ST-7's speaker rule).
- Story and scenes: story_test, opening_test, guide_test, act2_test, boss_test, arena_gate_test, raids_r34_test, crypt_r34_test,
  encounters_test, rebuild_test, world_r30_test, trail_route_test, quests_r38_test, realm_lore_test.
- Villagers and the Keg: village_test, life_test, living_realm_test, world_react_test, sound_rework_test, placement_test, nav_test,
  quests_r33_test, gear_test, progression_test, loot_r33_test, world_sound_test, world_weather_test.
- CineWarm (loading screen): robust_test, grounded_test, layout_r34_test, places_r34_test, world_r33_test, floor_fight_test.
- player_camera.gd and menu_gate.gd reach 118 and 70 tests (nearly every world test): the full `tools/run_tests.sh` before a merge.
- Windowed harnesses (new or rewritten, not run): `godot --path . res://zz/dialogue_portrait_shot.tscn -- --tag=talk`
  (CAM-30: was talking to the keep and Hesk with a null NPC and wanted a routine name "edda"; now four real villagers and the keep
  and Hesk with their nodes, frames a = A, b = B, c = 0.3 s into the hand-back, and a TALK line per conversation with
  lensed/mode/side), and `godot --path . res://zz/cine_shots.tscn -- --out=/tmp/cine [--only=id,id]` (new, report section 4.6:
  every story scene with real anchors, a frame every 0.4 s through the hand-back).

## Not verified (said plainly)

- Nothing was run. Every number above is from the code; the framing figures are the report's projections, re-derived by hand for
  the side of the line and the thirds, and asserted by zz/talk_frame_test (not yet run).
- Whether `physics_frame` fires and space queries answer while the tree is paused (the conversation's wall rays run with the box
  up). Godot's SceneTree emits physics_frame every physics step regardless of pause, as I understand the engine; if it does not
  here, TalkFrame still decides after 0.35 s (WAIT_MAX), but with no answers every lens reads as clear (the old behaviour).
- That a villager or a Keg dwarf processed through the pause (PROCESS_MODE_ALWAYS while staged) poses cleanly: their `_process`
  was read (villager attend branch, dwarf attend/speaking, the keep's face_who), not watched.
- The new scenes' shot offsets were chosen from the anchors' meaning, not checked against the places' geometry (the wall cast
  pulls a lens in short of a wall; nothing checks that the subject is not behind a hill). zz/cine_shots.tscn is the check.

## What to look at in the game

- Conversations (the top item): on Hearthward's green talk to Grisel, Hild, Abel and Nan; in the Kindled Keg to the keep, Hesk,
  Brannoc and Harrow. Check: E pressed while looking away: the wanderer is turned to the speaker under the opening cut and she
  turns to him on an ease; shot A has the wanderer's hood screen-left and her eyes on the right third above the box; when the
  choices come up the cut to B keeps the wanderer left and her shoulder right (no swap); her mouth moves in the world while the
  line types; the HUD is gone and the box shows no second portrait; every change of shot is a cut (no swoops in the Keg); in a
  corner of the Keg either the other side of the line or the side two-shot, never a wall in front of the lens; leaving from A
  the lens glides back in under a second (faster if you walk off at once), from B it cuts. With `talk_camera` off: the follow
  camera stays, both still turn.
- `zz/dialogue_portrait_shot.tscn` frames a/b/c per person (prints lensed/mode/side).
- The keep's last night: talk to the keep with `ending_told` set: `ending_door` must now play, gliding out of the conversation's
  lens, then THE DOOR IS SHUT.
- The first fire: a new game, meet the keep, kindle StairFoot: `first_fire` plays (it never did). With a foe near: it waits up to
  25 s. Light a valley fire before meeting the keep: the scene comes at the next valley fire.
- The summit: enter with a foe near (refused), leave, re-enter quietly: `aurel_summit` plays the second time.
- A boss intro (Thornwarden, new save): the hand-back ends looking at the boss, not where you looked at the pull; jump across the
  pull line: no 7 s hang in mid-air; Esc during the intro: the scene holds behind the menu once the UI fixer passes `scene_ok`.
- No far blur in any scene (the five rises, first_fire, ending_door): only the foreground softens on the focus pulls.
- The new scenes: kill Thornwarden (fall), answer Ruan's bell (bell_first after the box closes), break the summit ward, walk into
  the Rift, choose at the latch, reach Reedholm / Fallowmere / Lastlight, approach the Sky Chain / Upward Falls / Star Crater,
  answer Maud's door, finish the Last Ringer, die once. Each: bars in, HUD gone, music down, subtitles (where Aurel speaks: "A
  voice from the sky" until the first great one falls), hold E to skip (dips through black), the hand-back with no snap.
- Reduce Camera Shake on: no FOV kick on a sprint, no roll on a strafe, no dip on a landing, no drift in scenes or conversations.
- Back the wanderer against a wall and turn: the lens should stay on this side of the wall (lifted over the hood), not inside it.
