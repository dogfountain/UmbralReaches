# Fix log 10: HUD, menus, settings and onboarding (fixer, 30 Nov 2026)

Source: /home/claude/audit_reports/10_hud_ui_settings.md. Godot NOT run (another agent runs the game from this tree).
Every edited .gd checked with `gdparse`. `tools/lint.sh` before: pass (calls=528 has_method=231 private_get=38 round_comments=851).

Status: DONE for my files (30 Nov). Lint after: only core/world/mount/horse.gd (1204 lines, not mine, already failing per
fix_08_visuals.md); every count in my files equal or lower.

## Per finding

Index (details below): UI-1 pause-menu routes + Controls page names DONE (bindings: wanderer fixer, done by them) · UI-2 DONE
display side (KeyCap, Foot, hints, footers in my files; others in Needs) · UI-3 DONE · UI-4 DONE · UI-5 DONE (Interface Scale
Auto fixes the 83 %; Text Scale reaches menus via MenuZoom, the waypoint and unit frames; dialogue/minimap/compass/hotbar in
Needs) · UI-6 DONE · UI-7 DONE · UI-8 DONE · UI-9 DONE · UI-10 DONE in my files (trail and compass halves in Needs) · UI-11 DONE
· UI-12 DONE · UI-13 display side DONE (input_setup in Needs) · UI-14 DONE · UI-15 DONE · UI-16 PART (delete slot, named;
local date; rest in Skipped/Needs) · UI-17 look DONE (timing in Needs) · UI-18 DONE · UI-19 Needs · UI-20 DONE · UI-21 Needs ·
UI-22 Needs · UI-23 Needs (world fixer) · UI-24 DONE · UI-25 DONE in my files · UI-26 DONE in my files (objective_line,
horse_panel in Needs) · UI-27/28/30 world fixer · UI-29 DONE · UI-31 DONE · UI-32 DONE in my files (gear_widgets in Needs) ·
UI-33 PART (Cleaned, Worn Material, loot title, two of four name spellings; horse/world map in Needs) · UI-34 DONE (all three)
· UI-35 satchel DONE (dialogue, shop in Needs). VIS-8 (coordinator) DONE. Camera fixer's needs: DONE where mine.

- UI-8 (onboarding) DONE in ui/hints.gd (rewritten): a SYSTEM table groups the lesson ids that teach one system (Gloom:
  tip_gloom + tip_h_gloom; Ember Road: tip_h_road + ft_road; map: tip_guide_map + ft_map; Count: tip_h_count + ft_count; horse:
  tip_h_post + ft_stable + ft_whistle) and WORDS holds the one text per system, checked against the code (sources in the
  comment). Whichever owner's moment comes first teaches it; the other ids are marked learned with it. The wrong Gloom line
  (first_hour "the dark takes you") and the locked Bells clause (ft_road) are never shown now. ft_race, ft_gear, nova_marks
  also get token texts (pad players saw keyboard letters: UI-2). `Hints.key` is device-aware and returns "" on a pad with no
  button. ui/hud.gd: the Gloom lesson fires at 30 % of gloom_max (was an absolute 55; line note :555).
- UI-34 (lesson lost) DONE: TextDirector.post_lesson returns false when its queue (now 6) is full and Hints.once then does not
  mark it; retire_basic() unmarks the control lessons a fight cut before they were read (Hints.unmark). ui/text_director.gd,
  ui/hints.gd, ui/hud.gd lesson() returns bool.
- UI-9 DONE: ui/hud.gd crosshair no longer hides under a lesson; it follows a new Settings > Interface > Crosshair switch.
- UI-10 (part) DONE: HudPrefs gains `markers` (Guidance Marks: Full / Compass Only / Off), `crosshair`, `opacity` (HUD Opacity),
  HUD Rests on by default (hud.cfg prefs_version 2: an older file takes the new default once). ui/waypoint.gd hides unless
  Full. ui/hud.gd: gauges, marks and strips sit under one "Dimmed" node at HudPrefs.opacity; the world prompt and text lanes stay
  whole. Header no longer cites WoW. Trail and compass halves: see Needs.
- text_director line notes DONE: :233/:237 arrays per can_begin -> consts; :547 keyed lesson caps redrawn on a device switch;
  :574 doc fixed. hud.gd line notes DONE: :14/:17 dead consts and :505 `_key()` removed, :20 BAKE_INFO (retired stair) removed
  from the F3 line, :171-174 dead `in`/has_signal checks removed, :364 RegEx compiled once (static).
- UI-5 (part): waypoint metres 13 -> 16 px and follow Text Scale.
- UI-2 / UI-32 / UI-13 glyph display DONE in ui/key_cap.gd: pad names follow the pad in hand (`pad_family()` from
  Input.get_joy_name of Settings.pad_device: Xbox / PlayStation / Nintendo; PlayStation face buttons drawn as their shapes),
  a menu-layer chord (InputSetup.LAYER_DEVICE, the wanderer fixer's "hold View + button") is drawn as two caps, an action with
  nothing bound on the device in hand draws no cap (was "?" or the keyboard letter), keyboard caps are layout-aware
  (DisplayServer.keyboard_get_keycode_from_physical), the {token} RegEx is compiled once. `pad_text()` turns a footer's Xbox
  words into the pad's; ui/foot_hint.gd pick()/leave()/page() run every pad footer through it. hud.gd's world-prompt cap guards
  an empty cap list.
- UI-3 / UI-1 / UI-20 pause menu DONE: new ui/pause_menu.gd (page builder hosted by ui/settings_menu.gd): Resume, World Map,
  The Count, Photo Mode (offered on a pad only once `photo` has a pad binding: photo mode itself is keys and mouse), Settings,
  Save Game (with a "saved N min ago" line), Load Game (title with the slot list open: Travel.title_page), Return to Title
  (saves first), Quit Game (two-step, saves first). Esc / Start in the night opens it; in Settings reached from it, Esc / B /
  the Back button return to it. settings_menu.gd: `open()` still opens Settings alone (title, tests), new `open_pause()`,
  `show_settings()`, `back()`, `_set_view()`. Auto-pause: NOTIFICATION_APPLICATION_FOCUS_OUT and Input.joy_connection_changed
  (the pad in use unplugged) open the pause page, gated by Settings.pause_unfocused and OS.has_feature("template") (the shipped
  game, like the Zone's frame cap: dev runs and test windows are often unfocused).
- UI-11 (Settings) DONE: a fifth tab "Interface" (new ui/settings_interface.gd): HEADS-UP DISPLAY (Unit Frames, Combat Text,
  plates, Compass Detail, Crosshair, HUD Opacity, HUD Rests), TEXT AND SCALE (Text Scale, Interface Scale, Subtitles), GUIDANCE
  (Guidance, Guidance Marks, Opening Shot, Cinematics, Conversation Camera, Control Prompts: Show Again), COMFORT AND
  ACCESSIBILITY (Reduce Camera Shake, Reduce Flashes, Colour Palette, Pause When Unfocused), MINIMAP TRACKING. Its dropdowns use
  the body serif (UI-26: Subtitles/Palette were Cinzel). "Show Again" no longer closes the menu; it toasts.
- UI-12 DONE: Controls > FEEL: Vibration (Settings.rumble) and Hit Feel (Settings.impact_scale) sliders.
- UI-15 DONE: Reset to Defaults refreshes the Interface page (all its options and sliders come from HudPrefs/Settings).
- UI-34 frame cap crash DONE: settings_menu.gd Frame Rate Limit ignores the extra hand-edited item instead of indexing past
  FPS_CHOICES.
- UI-25 DONE (settings part): "macOS" text only on macOS (frame-rate hint, pace note); Shadows / FOV / Mouse Sensitivity /
  Window Size have hints; F11 and F1 named from the live binding; window sizes built from Settings.WINDOW_SIZES (:162); the
  preset hint names world detail (:190); the "Fixed:" line is device-aware (UI-2 :307); `LILAC` removed.
- UI-16 (part) DONE: Erase Saved Progress and Quit left the Settings footer; the title's slot list has a Delete button per
  occupied slot (two presses, the second within 4 s, the row names the slot: "Slot 2 · delete it for good?"); deletes
  savegame.cfg(.bak/.tmp) and codex.cfg of that slot. Slot date is local time (travel.gd slot_summary). Play time and level are
  not saved as simple fields (night_age is per night; level needs LevelDB over the systems blob): not added. The ending count
  surviving an erase is core/util/profile.gd (Needs).
- UI-4 / UI-24 DONE: Settings.brightness (0.7-1.5) applied by `Settings.apply_picture()` as a 256-texel gamma curve on the
  night environment's adjustment_color_correction (tonemap pass: no extra pass, nothing per frame; 1.0 turns the adjustment
  off). Applied from ui/hud.gd _ready and on every Settings change. Settings > Display > PICTURE: Brightness slider and a
  Calibrate button; new ui/calibrate.gd: three crescents at sRGB 0.03 / 0.07 / 0.14 on black drawn through the same curve,
  shown once on a first real launch from the title (Settings.calibrated) with a photosensitivity note pointing at Reduce
  Flashes. Assumption, not run: Godot's tonemap applies the colour-correction LUT after the sRGB conversion (my reading of the
  engine's tonemap order; the web search did not settle it). If it applies in linear space, the card's marks and the night
  differ in degree, not direction.
- UI-5 DONE (menus, scale): new ui/menu_zoom.gd: Text Scale zooms a menu's root as a whole (Control.scale, size = canvas/zoom),
  capped so 810 canvas rows remain; no change at 100 %. Used by settings_menu (_fit) and the title (more below). Interface Scale
  (Settings.ui_scale) and the 83 % fix: Settings sets Window.content_scale_factor = fit, where Auto makes a window shorter than
  the canvas draw the UI at 1:1 (1600 x 900 window: factor 1.2, canvas 1600 x 900), never under 810 canvas rows; deferred to the
  end of the frame so the Zone's own canvas size (zone.gd _apply_output) is read after it changes. The Zone never touches
  content_scale_factor (grep), so the two do not fight.
- UI-6 DONE: Settings._apply_display() sets window mode, size (only when the choice changes, like the Zone), V-Sync and the frame
  cap at boot and on every change while the current scene is not 3D (the title); in the night the Zone keeps doing all of it.
- UI-14 DONE: autoload/travel.gd `_notification` does not save while the title is up (`on_title()`: current scene is
  title_boot.tscn with its TitleScreen); the Settings footer's Quit (which saved on the title) is gone.
- UI-29 DONE: title_screen.gd `_show_main()` clears the slot list (its buttons left `_buttons`) and focuses the New Game button
  it built; `_clear()` drops nested buttons too. Slot summaries are read once per visit (`_summary`, line note :386-421).
- UI-33 (part): the title says "UMBRAL REACHES" like project.godot and the loading cover (the credits next).
- travel.gd line notes DONE: `_fail_open` clears `returning` (UI-34 title card), "The glass would not open." -> "The way would
  not open.", the stale "Vale dress" comment, the slot date in local time. `title_page` added for Load Game.
- UI-31 DONE: ui/unit_frames.gd shows the arena's own boss bar whenever Unit Frames is off (it hid it every frame and never
  showed it again). unit_frames line notes DONE: enemy states matched by `Enemy.FEINT/WINDUP/LEAP_PREP/CALL/SPECIAL` (were bare
  numbers); "Five canvas items" comment (seven); `_last_gloom`/`_track_gloom` renamed to wounds; "Gloom gained" comment; phase 0
  no longer prints "Phase "; the one-element `for sx in [-1.0]` loop gone; `HudPrefs.note_gloom` no longer called from a draw
  (ui/hud.gd calls it in _process); the dead health/hp and /root/LightGrid fallbacks removed; the cast plate 14 px lower so it
  clears the world prompt's row (:1217). Free-standing labels (IN COMBAT, HP numbers, buff note and names, the target's name and
  sub-line) follow Text Scale, +3 px at most (the plates are drawn to their words). Kept: the Wounds bar's "96 / 120" (Wounds
  are health, not the clock; the Gloom meter keeps no numbers): a judgement, noted for Luke. Kept: the reads of other systems'
  privates (:710-843), which need those systems' public API (Needs).
- UI-7 DONE: ui/loading_screen.gd has no skip at all (`SKIP_AFTER_VIEW` and the "Press any key to go in." line gone); every
  press is still swallowed under the cover; the panels and pipeline sweep always run. Developer hint text (:284) replaced by a
  player's line.
- UI-11 (Count, one map) DONE: the Count is the character screen's fifth tab ("COUNT": The Count, Chronicle, Bells, Long Night),
  hosted like the Journal (ui/tally_panel.gd `open_hosted()`, `show_page()`, `set_hosted()`, `is_open()`; layer 60 while
  hosted, its own dim off, the sheet 70 px lower to clear the tab band; P, the camp's interact and the pause menu route to the
  screen; standalone only where no screen exists). The Journal's Map page (ui/codex_map.gd) is out of the screen's pages; a call
  for it (`codex.open_book(4)`) opens the world map, the one map. Relics: Wanderer > Relics wears them, Journal > Relic lore
  reads their stories: kept as two jobs with two names (noted in the header). character_screen line notes DONE: page-strip badges
  and tab plates follow the device (LB/RB in the pad's words, no "1" on pad tabs; UI-32), `_panel.call("is_open")` per frame
  -> a dynamic call (:258), keys 1-5, `LILAC` gone. Text Scale: the screen's band and the hosted page's full-screen roots are
  zoomed (MenuZoom.fit_layer) whoever built the page.
- Camera fixer's needs (coordinator, 30 Nov) DONE where mine: (1) `talk_camera` setting and its checkbox (Interface >
  Conversation Camera); (2) settings_menu.gd `_open_layer()` calls `MenuGate.blocked(self, true)` so Esc opens the pause page over
  a (now pausable) scene; "Reduce Camera Shake" hint lists what the camera holds still. (3) CAM-20 is
  core/world/realm/discovery_banner.gd (not ui/): Needs, world fixer. (4) photo mode is core/story/photo_mode.gd: Needs.
  (5) the conversation hints are ui/dialogue.gd (story fixer's): Needs, with the lines.
- UI-32 / UI-2 night panel DONE (ui/night_panel.gd): the credits scroll by hand with W / S and either stick, stop at their end
  and hold on the last line (they scrolled forever), footers device-aware and 16 px+ through Foot, the "[R]" header fixed (it is
  the Count's Chronicle button), empty Labels at 30-400 px font sizes replaced by spacers (`_gap`), palette and body font shared,
  title "UMBRAL REACHES" (UI-33).
- UI-18 / UI-32 / UI-33 loot window DONE (ui/loot_window.gd): pad A takes the marked row, Y (or X, interact) takes all,
  Enter / Space take the marked row on a keyboard; the Take all / Close badges and the foot are rebuilt for the device in hand
  and the live interact key on each open and device switch (were built once at boot); number badges only for rows 1-9 and not
  on a pad; materials and trophies say what they are ("Material", not "Worn Material"); the toast's gear lines come from the bag's
  entries (a gear name with " x" was dropped); the title is not title-cased word by word; header no longer cites WoW.
- UI-17 vow panel DONE (look; ui/vow_panel.gd): the chosen vow is the pressed plate (no typed "> "), its foot is the device's and
  16 px+, body font and palette shared. When it opens (every 120 s by itself) is vows.gd: Needs.
- UI-35 satchel DONE (ui/satchel.gd): up / down go to the nearest slot in the row above or below as drawn (each shelf's rows),
  not +/- 8 through a flat list; material counts in the body serif (were Godot's default sans); sentences in the body serif,
  Cinzel for headings only; "added to your pack"; header no longer says [Tab]/[I] opens it. Its standalone header links (:172-192)
  are dead UI (the character screen always hosts it): left as they are.
- quest_offer DONE (ui/quest_offer.gd): a device-aware key foot under the buttons (the sheet named no keys); reward cards drop the
  "1." number on a pad; "MMO" / "WoW" comments gone. `RAID_NAMES["r37_anchoress"]` checked: a live boss id (guide.gd:52,
  boss_arena.gd:29), kept.
- codex (non-story parts only) DONE: the reader's foot names the journal key for the device in hand (the pad's menu chord too) and
  keyboard keys by layout (`_key_name` -> KeyCap.key_name, UI-13 :994); `open_book(4)` (the retired map page) opens the world map.
- Controls page (ui/settings_bindings.gd) DONE: its intro line is the device's (the keyboard page said "press A"); every binding
  is named by KeyCap.event_words (layout-aware keys, the pad family's words, a menu chord as "View + Y"); the cancel button is
  named for the pad in hand (:83); the success line names the chord the button became; `pad_text`'s unused `bi` gone (:156).
  Refreshed on a device switch. With the wanderer fixer's bindings, Dodge (B), Staff Strike (RB) and Guard (LB) have pad buttons,
  so the "-" in the pad column for them is gone (UI-1 :73-77); "-" now means nothing of that kind is bound.
- Wanderer fixer's needs (coordinator, 30 Nov) DONE: (1) ui/unit_frames.gd `_left(until, dur)` counts Quickened and the Kill
  Chain down on whichever clock the writer keeps, the game's (`Player.now()`) or the wall's: on 30 Nov both writers
  (core/life/progression/fx/ward_aura.gd:53, core/player/player_vitals.gd:111-114) are still on the wall clock, so a switch
  to the game clock alone would have broken both; this reads right before and after they move. (2) ui/key_cap.gd draws a menu
  chord (InputSetup.LAYER_DEVICE) as two caps, the hold then the button, in the pad family's words (`caps_of`, `hold_button`);
  the Controls page and footers write it "View + Y". (3) `staff_up_close` (bool, default on, `[input]`, saved, reset) with
  Controls > FEEL > "Staff Strikes Up Close" (StaffArts.claims_primary() reads `Settings.get("staff_up_close")`). The final
  pad layout (fix_04_wanderer.md) is what every pad footer in my files now names: the pause menu (B resume, A select),
  the character screen (LT/RT tabs, LB/RB pages, B close), the loot window (A row, Y all), the Count (LB/RB pages), Settings'
  fixed line ([Menu] the pause menu). Not mine: ui/growth.gd:1399 Nova line and :427/:452 page keys (systems fixer).
  Not done: a HUD legend of the chords while View is held (a suggestion in that log, not a finding of my report).
- Smaller line notes DONE: breath_meter.gd's four string calls a frame are typed calls (Player.stamina()/arts() cast to the
  preloaded scripts); xp_bar.gd reads the Hearth only (the four dead probes and `var a` gone); type.gd's dead BODY_STACK /
  SystemFont branch gone (the serif is bundled); text_director toasts stay longer the longer they are (:30); the mouse
  sensitivity slider spans what Settings keeps, 0.0005-0.01 (settings.gd :129); settings.gd :46 "macOS" wording, :100-102
  comment, :126/:198 dof_enabled no longer written; hud.gd's objective line is outside the dimmed node (words stay whole).
- Docs corrected: ARCHITECTURE.md (ui row: pause menu, five Settings tabs, five character tabs, the Count, hints, glyphs,
  menu zoom; the trail paragraph's "There is no setting for it"; persistence rows for settings.cfg's new keys and hud.cfg),
  docs/r39/opening_systems.md (HUD Rests on by default; Comfort and Accessibility; the Count is P, a tab, four names; the
  pad's View + B), docs/r39/compass.md (Compass Detail is on Interface), docs/quest_trail.md (Guidance Marks). "Settings >
  Interface" now exists, so the docs that send testers there are right. docs/THE_NIGHT.md is a dated handbook: not edited.
- tally_panel line notes DONE: header (:4 "fourteen", P not B), `_page` comment (:34), stacked doc comments (:210-211), "Cleaned"
  -> "Counts only if you do not fall." (:266, UI-33), the posting cursor is a painted gilt pip (:254), the progress bar is drawn
  (:263, UI-25), "Read the credits" is focused so a pad's A presses it (UI-25), interact no longer closes it (:361-376), the
  palette is Med's (UI-26), body font through UIType. shake() documented as the camera's one key (see Settings keys); `:45` parentheses.
- VIS-8 (from the visuals audit, coordinator's request) DONE in ui/settings_menu.gd, per the current code (fix_08_visuals.md
  had no decisions logged yet when read): "Custom" now names the lighting tier it still runs ("Custom (Cinematic lighting)",
  `_name_custom()`: Settings.quality_preset stays at the last preset and LightingQuality.tier() reads it); the preset hint lists
  what the tier drives (fog grain, moon map, ground shading, water reflection, window light); "Screen Reflections" says it is the
  engine SSR and that the water's reflection follows the tier (water_flow.gd:54 `LightingQuality.water_q()`); "Shadows" has a hint
  matching light_policy.gd:160-185, 268-290 (Off none; Low moon one map; High two splits, the lantern, hero lights at detail 2;
  braziers never). Dead WX_LENS / SSAO_HIGH rows are the visuals fixer's code (not shown in the UI). If the visuals fixer makes the
  water follow the box, the hint must change (Needs).
- hud_prefs line notes DONE: :2-4/:34 stale "controls card" wording, :45-47 forget() comment (hud.cfg is not per slot),
  :61-73 typed loading (_b/_i like Settings._v), "WoW's tracking menu" comment.

## Settings keys added

settings.cfg (autoload/settings.gd; each loaded type-checked, saved, reset by Reset to Defaults except `calibrated`):
- `[camera] cinematics` bool, default true: story scenes play; off skips them (core/cine/cine.gd `enabled()` reads
  `Settings.get("cinematics")`). Shown: Interface > Cinematics.
- `[camera] talk_camera` bool, default true: the conversation frames the speaker (core/cine/talk_frame.gd `camera_on()` reads
  it; found in the camera fixer's code, so added). Shown: Interface > Conversation Camera.
- `[display] brightness` float 0.7-1.5, default 1.0. `[display] calibrated` bool. `[display] pause_unfocused` bool, default true.
- `[hud] ui_scale` float 0.85-1.25, default 1.0 (Interface Scale).
- `[input] staff_up_close` bool, default true (the wanderer fixer's WAN-2; Controls > FEEL > Staff Strikes Up Close).
- `rumble`, `impact_scale` were already saved; now shown (Controls > FEEL).
- `dof_enabled` is no longer written (dead key; still read as false).
- Reduce Camera Shake stays `HudPrefs.reduce_shake` in hud.cfg; the camera reads it through `Access.shake()` (0 or 1), now
  documented in ui/access.gd and autoload/settings.gd's header as the key for kicks, shakes, strafe roll, sprint FOV kick,
  landing dip, the scenes' handheld drift and the conversation's breathing. (The camera fixer's code already multiplies by it:
  player_camera.gd:61-162, cine.gd:540, talk_frame.gd:554.)
hud.cfg (ui/hud_prefs.gd): `[hud] markers` (0 Full, 1 Compass Only, 2 Off), `[hud] crosshair`, `[hud] opacity` (0.4-1),
`[hud] prefs_version` = 2; `immersion` default true.

## Skipped or kept, and why

- UI-13 (input_setup.gd:354 `event_name`, interactable.gd:59, gear_runtime.gd:341): not my files. The display side is done
  (KeyCap.key_name everywhere I draw keys: lessons, prompts' caps, Controls page, codex). Needs below.
- UI-19 (F4 render scale ships ungated), UI-21 (rebinding a pad button strips the stick): zone.gd / input_setup.gd. Needs.
- UI-22 photo mode look settings: core/story/photo_mode.gd. Needs. The pause menu offers Photo Mode to a pad only once
  `photo` has a pad binding (it does: the wanderer fixer's View + A), but photo mode itself has no pad look or shutter.
- UI-23 (minimap reds), UI-27, UI-28, UI-30, UI-25's world map / minimap items, UI-33's world map capitalize and
  "THE REALM OF UMBRAL REACHES": the world fixer's files.
- UI-33 horse panel "sprint of 7": the NPC fixer's file. UI-35 shop one-press buy: the systems fixer's. UI-35 dialogue
  "solemn" substrings: ui/dialogue.gd, the story fixer's.
- UI-17 when the vow panel opens (vows.gd:208-213, every 120 s): core/life (systems). Needs.
- UI-16 play time / level / place on the slot line: not saved as simple fields; a level needs LevelDB over the systems blob in
  the autoload. Not added (the chronicle's last line and the night already show). The ending count surviving an erase is
  core/util/profile.gd: Needs.
- settings.gd :12 `var PATH` not renamed: zz/robust_test.gd and zz/rebind_test.gd read `Settings.PATH` (not my files).
- settings_menu :813-820 Q/E flip tabs while a slider has focus: kept (no text fields; the report calls it harmless).
- quest_log :666-669 pad X arms an abandon: kept: it is two presses and re-arms on any selection change; X elsewhere is "use",
  and here it is the start of a confirmed act, not one.
- satchel :413-453 pickup feed outside the text director, :172-192 dead standalone links: kept (the feed is the Pack's own
  running count beside the HUD; the links never show now that the screen always hosts the Pack).
- unit_frames :941 Wounds numbers: kept (see above). :710-843 private reads of other systems: need their public API (Needs).
- threat_cues :86-96 reads Enemy privates: needs a public read on Enemy (Needs).
- Text Scale on the conversation body and choices, and on the minimap, compass and hotbar labels: other fixers' files (Needs).
  The 83 % UI at 1600 x 900 is fixed for all of them by the Interface Scale's Auto (Settings.ui_factor).

## Needs from others

- Story fixer (ui/dialogue.gd, core/story/**):
  - ui/dialogue.gd:158 `normal_font_size` 26 -> `TextDirector.px(26)` and :382 choices 23 -> `TextDirector.px(23)` (UI-5: Text
    Scale for the conversation); :201-215 number caps drawn on a pad (skip on pad); :413-426 `_refresh_hint`: write it through
    `Foot.pick(keys, pad)` with pad words "[X] continue [B] leave" (Foot turns them into the pad family's) instead of "B"/"Esc"
    and `Interactable.prompt_key()` (CAM-30 / UI-2); :60 + :612-618 the "solemn" test matches substrings ("sin" in "since"):
    whole words, and drop "the night" (UI-35).
  - core/story/quest_trail.gd `_quiet()`: `or not HudPrefs.marks_in_world()` (const HudPrefs := preload("res://ui/hud_prefs.gd"))
    so Settings > Interface > Guidance Marks turns the trail off as it does the waypoint (UI-10).
  - core/story/first_hour.gd / feature_tips.gd: their texts for the grouped ids (tip_h_gloom, tip_h_road, tip_h_count,
    tip_h_post, ft_road, ft_map, ft_count, ft_stable, ft_whistle, ft_race, ft_gear) are no longer shown (ui/hints.gd WORDS
    teaches each system once); they may be deleted. guide.gd's tip_guide_map likewise.
  - core/story/opening_shot.gd:100-103 "Hold [E] to skip" at 15 px: `Foot.pick` and `Foot.style` (UI-2 / UI-5).
  - core/story/photo_mode.gd:57-61 / :174: look speed from Settings.mouse_sensitivity and invert_y; pad look (right stick),
    shutter (A), bars (Y), leave (B), descend (UI-22, CAM-29).
  - core/story/objective_line.gd:13: its blue-grey ink -> Med.BONE (UI-26); "after an MMO's quest tracker" comment (UI-10).
  - core/util/profile.gd: the ending count survives an erase (UI-16); the title's Delete removes a slot's files only.
- Wanderer fixer (autoload/input_setup.gd, ui/hotbar.gd, ui/combat_text.gd):
  - `event_name()` (:405) layout-aware (DisplayServer.keyboard_get_keycode_from_physical) or calling KeyCap.key_name; `live_label()`
    returning "" on a pad with no binding (UI-2 / UI-13).
  - UI-19: F4 `render_scale` gated to dev like F8 (and in RESERVED_KEYS), with core/world/zone.gd:213-216's owner.
  - UI-21: `_replace` (:335) drops only triggers when a pad button is rebound, not the stick axes (Move Forward's left stick).
  - `release_mouse` has no event (:58); eight panels test it: give it one or drop the tests.
  - ui/hotbar.gd KEY_PT 15 / Gloom cost 14 / names 14 -> TextDirector.px (UI-5); ui/combat_text.gd:13 "Controls tab" comment.
- World fixer (ui/minimap.gd, ui/compass*.gd, ui/world_map*.gd, core/world/**):
  - ui/compass.gd: hide the objective's mark when `not HudPrefs.marks_on_compass()` (Guidance Marks: Off) (UI-10).
  - ui/minimap.gd LABEL_PT 14, ui/compass.gd:208 count 12 -> TextDirector.px with a 16 px floor (UI-5).
  - core/world/realm/discovery_banner.gd:191: also wait while `Cine.scene_up()` (CAM-20, the camera fixer's ask).
  - core/world/zone.gd `_apply_output` (:345-354): nothing needed for the 83 % (Settings now sets content_scale_factor), but
    `_apply_settings` could call nothing new; F4 (above).
- Systems fixer (ui/growth*.gd, ui/gear_*.gd, ui/shop*.gd, ui/hud_rest.gd, core/life/**):
  - core/life/progression/vows.gd:208-213: stop reopening the vow panel every 120 s; a HUD badge or toast and open on demand
    (UI-17). The panel's foot now says "the vow waits for you".
  - ui/growth.gd:351 footer "[Q] [E]" -> Foot.page() (UI-2); ui/gear_widgets.gd:111 PAD_KEYS lacks "Enter" (the Wear chip says
    Enter on a pad; UI-32); ui/gear_panel.gd:745,748 "[Enter] opens it" keyboard-only, :530 Sort has no pad button.
  - ui/hud_rest.gd:2 comment: the switch is Settings > Interface > HUD Rests While Exploring (on by default now).
  - ui/shop.gd:487-492 one press buys (UI-35).
- NPC fixer: ui/horse_panel.gd:189 "sprint of 7" (UI-33), its retyped palette (UI-26).
- Weather/audio fixer: ui/ui_sound.gd:10 header says SFX bus; it is the UI bus.
- Visuals fixer: if the water's reflection is made to follow Settings.ssr_enabled, the "Screen Reflections" hint in
  ui/settings_menu.gd must drop its last sentence. The brightness setting uses the night Environment's adjustment_* (enabled,
  color_correction); nothing else in the code writes them (grep, 30 Nov): keep it that way, or tell me.
- Enemies fixer: a public read on Enemy for the cast bar (state, state time, windup, combo left, special name, breakable) so
  ui/unit_frames.gd:692-711 and ui/threat_cues.gd:86-96 stop reading `_state`, `_state_t`, `_cur_windup`.
- Integrator / tests (zz/ is no fixer's): zz/char_screen_test.gd:130-132 expects `codex.open_book(4)` to show ["journal", "map"];
  the Journal's map page is gone and that call opens the world map now: change the check to another page (for example
  `codex.open_book(3)` -> ["journal", "places"]), and add one for the Count tab (`cs.open_at("count")` -> ["count", "count"]).

## Tests to run

From `tools/code_graph.py impact` on the edited scripts (step 1 and the tests that reach them), the ones that exercise these
screens directly: `tools/run_tests.sh --quick` first, then rebind_test, robust_test, char_screen_test (needs the edit above),
slots_test, text_director_test, guide_test, opening_test, story_test, ui_r33_test, persist_test, save_recover_test,
palette_test, boss_test, loot_r33_test, world_map_test, gear_test. Every edited .gd passed `gdparse`; nothing was run.

## What to look at in the game

Stills: zz/hud_shot.gd (HUD), zz/char_screen_shots.gd (character screen pages), zz/menu_shots.gd (Settings tabs 0-3: extend
its loop to 5 for Interface), zz/settings_shot.gd.
- Title, first launch (delete settings.cfg's `calibrated` or use a fresh save dir): the brightness card with the flashes note,
  over the menu. Move the slider: the three crescents fade in or out; Done. Then New Game -> Back: the focus is on New Game
  (UI-29). Continue's slot list: a Delete beside each saved slot; press it twice. Settings from the title: Fullscreen and
  Window Size change the window there (UI-6).
- A 1600 x 900 window: menus and the HUD's text at their designed size (was 83 %). Settings > Interface > Interface Scale and
  Text Scale at 150 %: Settings, the character screen and the Count grow as a whole and still fit.
- In the night, Esc (pad Start): THE NIGHT WAITS: Resume, World Map, The Count, Photo Mode (keyboard), Settings, Save Game
  (the line says "saved just now"), Load Game (title with the slot list open), Return to Title, Quit Game (twice). Settings
  from it: Esc / B / Back return to it. Alt-tab in an exported build: it opens by itself (Interface > Pause When Unfocused).
- Settings > Display > PICTURE > Brightness and Calibrate: the night's dark opens or deepens; 100 % turns the adjustment off.
- Settings > Controls > FEEL: Vibration 0 % on a pad: no rumble; Hit Feel 0 %: no camera kick on a blow.
- Settings > Interface: every row listed above; Guidance Marks Off: no waypoint over the place (the trail needs the story
  fixer's line); Crosshair off; HUD Opacity 40 %: gauges faint, prompts and words whole.
- First fight: the crosshair stays while the "Rift Bolt" lesson shows (UI-9). On a pad: the lesson's caps are the pad's (a
  PlayStation pad shows the cross / circle shapes), no "?" cap anywhere.
- Gloom rising to 30 %: one Gloom lesson ("Full, it takes shape and hunts you"); the second lit fire: one Ember Road lesson,
  no Bells.
- Loading: press keys during the tour: nothing skips; "Press any key to go in." is gone.
- Character screen (Tab): five tabs, COUNT the fifth; P opens it at the Count; on a pad the tab plates have no numbers and the
  page badges read LB / RB (L1 / R1 on a PlayStation pad). The Journal has no Map page.
- A boss fight with Unit Frames switched off mid-fight: the arena's own bar appears (UI-31).
- A loot bag on a pad: A takes the marked row, Y takes all; the badges say the pad's buttons.
- The credits (the Count's Chronicle, Read the credits, pad A): the stick scrolls; they stop at the last line.
