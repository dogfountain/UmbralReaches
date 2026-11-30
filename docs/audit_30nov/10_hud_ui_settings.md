# Audit 10: HUD, menus, settings and onboarding

Auditor slice: every on-screen element, title/pause/death/rest screens, character/gear/codex/map screens, hints and
tutorials, settings, rebinding, controller support, saves and slots, readability, fonts, UI consistency.
Method: read the code only (no Godot run, no stills: `shots/` holds only asset stills and `/tmp/audit/shots/r1` was empty).
Every claim below cites the line it was read from. PROBLEMS.md was checked for overlap; nothing below repeats it except
where noted.

## 1. Verdict

The UI code is careful at the level of the line: the save is atomic with a backup, the settings file is type-checked per
field, rebinding validates the whole set, footers are written for the device in hand, and the text director arbitrates
every line on screen. As a product it is not shippable at AAA bar: there is no pause menu (Esc opens Settings, and the
only way back to the title is to erase your save), a controller cannot reach the world map on most pads and has no button
at all for the horse, the Count or photo mode, pad players are shown keyboard letters and "?" caps in their first fight,
a night-only game has no brightness setting, Text Scale does not reach any menu, and the HUD is a WoW interface the
Pillars say the game is not. Onboarding teaches the same systems twice, once wrongly. The line-by-line pass (section 7)
added three more of weight: the compass's fire test reads Wounds upside down, so the fire Luke had removed from the strip
is always there (UI-27); the world map copies two 3276 x 2444 sheets back from the GPU on the main thread (UI-28); and a
first-launch New Game -> Back sends the menu cursor to a hidden slot button (UI-29).

## 2. Findings (most severe first; UI-27 onward were found in the line-by-line pass and are listed in section 2b)

No blocker found: nothing read stops a keyboard player from finishing the night.

**UI-1 major. A standard pad cannot reach the world map, the horse, the Count or photo mode, and has no button left to bind them to.**
- Player: on an Xbox One/360 or DualShock 4 pad, M's world map (with its Ember Road travel, marks and filters) never opens;
  the horse cannot be whistled; the Count opens only in the six seconds after a camp; photo mode never.
- Evidence: `autoload/input_setup.gd:79` world map's only pad binding is `JOY_BUTTON_MISC1` (Share; absent on Xbox One/360
  and DS4 pads); the comment says "the Journal's Map page reaches it on any pad", but `ui/codex.gd` never opens the world
  map (no `world_map` reference; `ui/codex_map.gd:1-7` is a separate drawing). No pad binding for `gear` (:52), `mount` (:72),
  `tally` (:81), `photo` (:82), `minimap` (:77), `target_next` (:86), `dodge` (:40), `staff_strike` (:43-44), `guard` (:45-46).
  Every one of the 16 standard buttons is already taken (:21-85), the d-pad is refused for new actions (`MENU_PAD` :112,
  `refusal` :234-235) and a clash is refused (:228-233), and there is no "unbind". The Count's pad route: `ui/tally_panel.gd:349-352`.
- Also: the Controls page shows "-" in the pad column for Dodge Roll, Staff Strike and Guard / Parry
  (`ui/settings_bindings.gd:73-77`), though they work contextually on a pad (`input_setup.gd:40-46` comments), so the page
  tells a pad player three core combat verbs do not exist.
- Why: a pad is the default for a third-person action game; a whole system (horses, races, couriers) is gated behind a key
  a pad cannot press.
- Fix (M): a pause/hub menu (see UI-3) that lists Map, Count, Photo; hold-Back = map, tap-Back = objective; whistle on
  hold d-pad-right or hold interact; write the contextual pad verbs in the pad column ("B while locked", "RT up close").

**UI-2 major. Pad players are shown keyboard letters, wrong pad letters and "?" caps, starting in the first fight.**
- Player: the first-fight lesson reads "[RT] Rift Bolt [R3] Lock on to it [?] Roll through a blow"; later lessons show
  "[?] The Count", "[?] calls yours", "[?] Photo mode"; tips say "The Count (B)" (B is slide), "the Gear page (G)", "[H]".
- Evidence: `ui/key_cap.gd:121-124` returns a "?" cap on pad when the action has no pad event; lessons using such tokens:
  `ui/hud.gd:548` ({dodge}), `core/story/first_hour.gd:23` ({photo}), `:60` ({mount}), `:67` ({tally}).
  `InputSetup.live_label(action, pad, fallback)` returns the keyboard fallback on a pad (`input_setup.gd:209-213`):
  `core/story/feature_tips.gd:59,63` ("H"), `:65` ("B"), `:67` ("G"); `core/world/mount/horse.gd:149` ("[H]");
  `ui/satchel.gd:179` ("Gear [O]"). Keyboard-only strings shown to pads: `core/story/opening_shot.gd:103` ("Hold [E] to skip"),
  `ui/night_panel.gd:160,205` ("[E] or [Esc]"), `ui/loot_window.gd:89` ("Click a row, or press 1-9"),
  `ui/gear_panel.gd:745,748` ("[Enter] opens it"), `ui/settings_menu.gd:307` (the "Fixed:" line), `ui/world_map_travel.gd:39` ("Click to ride").
- Fix (S): make `live_label` return "" when the pad has no binding and have callers write the pad route; route all footers
  through `ui/foot_hint.gd`; a test that renders every lesson with `using_pad = true` and fails on "?".

**UI-3 major. There is no pause menu; to change save slot you must quit the application or erase your save.**
- Player: Esc / Start opens SETTINGS with Reset, Erase Saved Progress, Quit Game, Close. No Resume, Return to Title, Load,
  Save, or any view of the run. A player with three slots must close the game to switch.
- Evidence: `ui/settings_menu.gd:797-808` (Esc toggles Settings), footer `:452-513`. `Travel.to_title()` (`autoload/travel.gd:655-661`)
  is called only after Erase (`ui/settings_menu.gd:481`); grep finds no other caller.
- Fix (M): a pause screen (Resume, Map, Count, Settings, Save and return to title, Quit) over the existing pieces;
  `to_title` after `save_now()` already exists.

**UI-4 major. A night-only game has no brightness or gamma calibration.**
- Player: on a bright office monitor or a dim TV the dark is either grey or black; nothing in Settings can fix it.
- Evidence: `autoload/settings.gd:32-68` (every field: no brightness/gamma/exposure); exposure is set only by code
  (`core/world/atmosphere.gd:132`, `core/world/zone.gd:206`); grep of `ui/` and `autoload/` finds no brightness setting.
- Why: Pillar 1 ("the dark is the clock") lives or dies on what the player can see.
- Fix (S): a Brightness slider (multiplier on `_eye`/`tonemap_exposure`) and a first-boot calibration card ("make the left
  mark barely visible").

**UI-5 major. Text Scale does not reach any menu, the conversation text, or the HUD's drawn labels; the default window draws the UI at 83%.**
- Player: the Journal, Tasks, Gear, Kindling, the conversation body, minimap names, waypoint metres, compass counts, unit
  frames and hotbar keys stay one size whatever the slider says.
- Evidence: `TextDirector.px` (`ui/text_director.gd:83-84`) is used only by hud, objective line, dialogue subtitles, access,
  and footers (`foot_hint.gd:30-31` in growth, horse_panel, shop, tally_panel, dialogue). Dialogue body fixed at 26
  (`ui/dialogue.gd:155`), choices 23 (:378). Fixed small sizes: waypoint metres 13 (`ui/waypoint.gd` FONT), minimap labels 14
  (`ui/minimap.gd` LABEL_PT), compass count 12 (`ui/compass.gd:208`), hotbar keys 15 (`ui/hotbar.gd` KEY_PT), loot/vow/night/opening
  footers 15 (`loot_window.gd:86`, `vow_panel.gd:136`, `night_panel.gd:78`, `opening_shot.gd:100`). The default window is
  1600 x 900 (`project.godot:33-34`, `settings.gd:33`) and a 900-row window keeps the 1920 x 1080 canvas (`zone.gd:350-354`),
  so every size above draws at 0.83x (a 13 pt label at about 11 px). The slider's hint is honest
  (`settings_menu.gd:336`: "the objective, toasts, lessons and subtitles").
- Fix (M): one UI scale (content_scale_factor or a theme font-size multiplier) for menus and drawn HUD labels; Text Scale
  for the dialogue body; a 16 px floor for every footer.

**UI-6 major. Settings are not applied on the title screen.**
- Player: every launch opens windowed at 1600 x 900 even if Fullscreen was chosen; the window jumps to fullscreen during the
  loading screen; toggling Fullscreen, V-Sync, window size or frame cap from the title's Settings does nothing visible.
- Evidence: the only display applier is `Zone._apply_settings` (`core/world/zone.gd:222-249`), connected at `:36` and first
  run from `finish_zone_setup` (`:58`); the title (`ui/title_boot.gd`, `ui/title_screen.gd`) has no Zone. `Settings._ready`
  applies audio only (`autoload/settings.gd:77-79`).
- Fix (S): move the window/vsync/fps part of `_apply_settings` into `Settings` (autoload) and run it at boot.

**UI-7 major. Any key during loading skips most of the shader warm-up.**
- Player: after the second of 19 tour stops the loading text says "Press any key to go in."; any key, click or pad button
  (including an idle tap to see if it froze) jumps to the end, skipping the remaining stops and the whole panel and pipeline
  sweep, so the hitches the screen exists to prevent come back in play.
- Evidence: `ui/loading_screen.gd:74` (`SKIP_AFTER_VIEW := 2`), `:233-238` (any pressed key/button -> `_next("steady")`,
  skipping "panels"), `:284-285` (the prompt), stop list `:19-40`. Luke wants no hitches (memory).
- Fix (S): remove the skip, or require a held confirm and say what it costs; never skip "panels".

**UI-8 major. Onboarding teaches the same things twice, once wrongly, and points at a locked feature.**
- Gloom: `core/story/first_hour.gd:27` "at the top of the bar the dark takes you" vs `ui/hud.gd:556` "Full, it takes shape and
  hunts you"; the code spawns a Shade at full Gloom (`core/player/player_vitals.gd:160-161`). The first is wrong.
- Ember Road taught twice (`first_hour.gd:56` and `feature_tips.gd:55`); the tip says "K, then Hearth, then Bells" at the
  second lit fire, but Brannoc's bells open at Hearth tier "Blazing" (three fires, a keeper down, 36 ash, 2 fragments:
  `core/life/progression/hearth_db.gd:39-41`; travel list only then: `ui/growth.gd:1039`). The Count taught twice
  (`first_hour.gd:67` after 6 kills, `feature_tips.gd:65` after a camp); the horse twice (`first_hour.gd:60`,
  `feature_tips.gd:59,63`). About 50 one-time text lessons in 18 files (grep of `Hints.once`) against Pillar 3
  ("a mechanic that needs a sentence of UI text is wrong").
- Three fast-travel UIs for one verb: the ember post menu (`core/world/fire_road.gd`), map click (`ui/world_map_travel.gd`),
  the Hearth page's bells (`ui/growth.gd:1039-1050`).
- Fix (S for text, M for design): one lesson per system, one owner file; delete `ft_road`'s Bells clause; fold the bells into
  the ember post.

**UI-9 major. The crosshair disappears for 5.6 to 8 s whenever a lesson shows, including combat lessons mid-fight.**
- Player: the first fight's "Rift Bolt" lesson removes the aim mark it is teaching you to use; parry, interrupt, perfect-dodge
  and weak-point lessons do the same in later fights.
- Evidence: `ui/hud.gd:316` (`_aim.visible = ... not _td.is_up(&"lesson")`); lessons are allowed in fights
  (`ui/text_director.gd:237`); a lesson holds 5.6 s and claims its lane for 8 (`:512-513`, ended `:497`); spells aim at the
  crosshair (`core/skills/aim.gd:2`).
- Fix (S): drop the lesson condition from the crosshair.

**UI-10 major (design). The HUD is borrowed MMO scaffolding, and its guidance cannot be turned down.**
- Evidence: the files say so: "after WoW's interface" (`ui/hud.gd:4`), unit frames "after WoW's" (`ui/unit_frames.gd:2`),
  "WoW's tracking menu" (`ui/hud_prefs.gd:9`, `ui/minimap.gd:19-20`), "WoW's flight paths" (`core/world/fire_road.gd:2`),
  "after an MMO's quest tracker" (`core/story/objective_line.gd:5`). Pillars: "Not this game: ... borrowed MMO scaffolding"
  (`docs/PILLARS.md:12`). One objective is shown up to five ways at once (objective block, compass goal, waypoint with metres,
  ground trail decals, minimap quest marks); the waypoint and trail have no setting (`ARCHITECTURE.md:82`;
  `ui/waypoint.gd` reads no preference). The calmer "HUD Rests" mode is off by default (`ui/hud_prefs.gd:31`).
- Note: the waypoint/trail are Luke's decision (DECISIONS 16-17 Nov); the critique is the missing off switch.
- Fix (S/M): "Guidance markers: Full / Compass only / Off"; HUD Rests on by default; a HUD opacity slider.

**UI-11 major (structure). Menus are spread over many screens with overlapping content; Settings' layout and the docs disagree.**
- Character screen: 4 tabs, 18 pages (`ui/character_screen.gd:31-39`), "Relics" twice (Wanderer > Relics, Journal > Relic lore),
  plus a separate Count with 4 pages (`ui/tally_panel.gd:139`: Count, Chronicle, Bells, Long Night) that r35's "one character
  screen" does not host, a World Map (M) and a second, differently drawn Journal map (`ui/codex_map.gd`).
- Settings: Controls holds Guidance, Comfort (accessibility), Minimap tracking and 32 binding rows (`settings_menu.gd:269-307`,
  `:349-417`); Text Scale sits on Display (`:336`). The docs send testers to "Settings > Interface"
  (`docs/r39/opening_systems.md` sections 1, 9, 24; `ARCHITECTURE.md`), a tab that does not exist (`settings_menu.gd:12`).
  The docs also name the Count's key as B (`opening_systems.md` section 6); it is P (`input_setup.gd:81`).
- Fix (M): host the Count in the character screen; one map; a fifth Settings tab "Interface and Accessibility"; fix the docs.

**UI-12 minor. Rumble and hit-feel strength are real, saved settings with no control.**
- `autoload/settings.gd:56-57,131-132,210-211` (`impact_scale`, `rumble`), read by `core/player/impact_feel.gd:22,44,52,58`,
  `player_vitals.gd:274,462`; no reference in `ui/`. A pad player cannot turn vibration off. Fix (S): two sliders.

**UI-13 minor. Keyboard names are US-layout in prompts but layout-aware on the hotbar.**
- `autoload/input_setup.gd:354`, `core/world/interactable.gd:59`, `ui/codex.gd:994`, `core/items/gear_runtime.gd:341` use
  `OS.get_keycode_string(physical)`; the hotbar uses `DisplayServer.keyboard_get_keycode_from_physical` (`core/skills/skill_book.gd:580`).
  On AZERTY the hotbar shows "A" for Nova while lessons and the Controls page say "Q". Five label functions for one job.
  Fix (S): one `event_name` that is layout-aware; delete the copies.

**UI-14 minor. A phantom save appears on first launch.**
- Closing the window on the title (or Settings > Quit Game there) writes `slot_1/savegame.cfg` from empty memory:
  `autoload/travel.gd:288-293` saves on `NOTIFICATION_WM_CLOSE_REQUEST`; `save_game` (`:385-416`) has no "nothing to save" guard;
  `ui/settings_menu.gd:493` calls `Travel.save_now()` on the title too. Next launch "Continue" is lit for "Slot 1 · 0 fires
  kindled · 0 keepers slain" (`travel.gd:581-625`, `title_screen.gd:386-390`). Fix (S): do not save while `current_scene` is
  the title or `from_save` is false and nothing was played.

**UI-15 minor. Reset to Defaults leaves Subtitles and Colour Palette showing the old choice.** The two OptionButtons are locals
(`ui/settings_menu.gd:381-399`) and `_refresh_hud_checks` (`:650-666`) only updates the compass and the CheckButtons, while
`HudPrefs.reset()` resets both values (`ui/hud_prefs.gd:52-53`). Fix (S): keep them as members and refresh them.

**UI-16 minor. Erase is vague and slot management is thin.** "Erase everything?" (`settings_menu.gd:424`) erases one slot
(`travel.gd:514-522`) and never names it; there is no delete or rename on the title; the slot line has no play time, level or
place (`travel.gd:620`); the profile's ending count survives an erase, so the next New Game opens as "the second night"
(`docs/r39/opening_systems.md` section 18, `core/util/profile.gd:2`). Fix (S).

**UI-17 minor. The vow panel interrupts.** It opens itself and pauses the night every 120 s until a vow is sworn
(`core/life/progression/vows.gd:208-213`); selection is a typed "> " (`ui/vow_panel.gd:119`); its footer is 15 px and
fixed text (`:134-136`). Fix (S): a HUD badge and a toast; open on demand.

**UI-18 minor. A pad cannot take one item from a loot bag.** The d-pad moves `sel` but A / X is Take all
(`ui/loot_window.gd:321-340`); single take is keys 1-9 or a click (`:341-347`, `:191`). Fix (S): A takes the row, Y takes all.

**UI-19 minor. F4 silently cycles render scale in the shipped game.** `core/world/zone.gd:213-216` (QUICK_SCALES `:19`, no
toast, saved), not in `REBINDABLE` nor `RESERVED_KEYS` (`input_setup.gd:95-114`), so a key bound to F4 also changes the
render scale. F8 is gated to dev (`world/main.gd:82-87`); F4 is not. Fix (S): gate it like F8.

**UI-20 minor. No pause on focus loss or pad disconnect.** Only the frame cap reacts (`core/world/zone.gd:282-285`); no
`joy_connection_changed` handler anywhere. Alt-tab mid-fight and the Gloom keeps rising. Fix (S).

**UI-21 minor. Binding a pad button to an action strips its stick or trigger.** `_replace` drops every
`InputEventJoypadMotion` when the pad slot is rebound (`autoload/input_setup.gd:296-299`); for Move Forward that is the left
stick, saved and re-applied at boot (`:309-335`). Reachable today only with paddles (other buttons are taken). Fix (S): drop
triggers only.

**UI-22 minor. Photo mode ignores Invert Look and Mouse Sensitivity** (`core/story/photo_mode.gd:60-61`, fixed 0.0022).

**UI-23 minor. Colour-blind palette is partial.** Only the danger scale (`core/life/encounters/danger.gd:84`) and telegraphs go
through `Access`; minimap foes, guards and bosses stay red (`ui/minimap.gd:34,397-412`). The hint is honest about scope.

**UI-24 minor. No photosensitivity notice** (grep for epilepsy/photosensitive/flashing: none) in a game with lightning, eclipse
and spell flashes; Reduce Flashes is off by default (`ui/hud_prefs.gd:33`).

**UI-25 polish.** Settings hints say "macOS" on Windows and Linux builds (`settings_menu.gd:174,734,737`; `export_presets.cfg:3,41`).
The Long Night progress bar is ASCII "[######----]" (`ui/tally_panel.gd:263`). "Read the credits" is a button nothing focuses,
so a pad cannot press it (`tally_panel.gd:270-278`; doc says "[R]", `night_panel.gd:8`). World map pad filters cover 2 of 5
and read device 0 only (`ui/world_map.gd:269-272,300`); its controls line lists both devices at once (`:574`). Minimap off is
forgotten every launch (`ui/minimap.gd:148-157`). Shadows, FOV, Mouse Sensitivity have empty hints (`settings_menu.gd:215,271,280`).
Settings hints name F1 and F11 though both are rebindable (`:158,231`).

**UI-26 polish (look).** Eight hand-typed body-text colours and eight "quiet" colours across UI files (grep of `const INK/QUIET/DIM`),
including a blue-grey objective tracker (`core/story/objective_line.gd:13`) in a bone-and-gilt UI. `ui/type.gd:1-3` says Cinzel
is for titles only, but Settings sets Cinzel on buttons and on two of its dropdowns (`settings_menu.gd:562-564`, used at `:385,395`)
while the other dropdowns use the body serif (`:598`). `release_mouse` has no key (`input_setup.gd:37`) yet eight panels test it.

## 2b. Findings from the line-by-line pass (most severe first; details and more in section 7)

**UI-27 major. The compass shows the nearest fire all the time: its Wounds test is inverted.**
- Player: walking healthy with no Gloom, the Standard strip still carries the nearest fire within 255 m, large and with its
  distance, which is the clutter Luke asked to remove (`docs/r39/compass.md`: "Gloom at 0: the strip shows the objective only").
- Evidence: `ui/compass_feed.gd:75` `wounds < wm * FIRE_NEED_WOUNDS` sets `wanted`; Wounds rise from 0 (whole) to 120
  (hollowed) (`core/player/player.gd:65-66`, `player_vitals.gd:191-193`; `ui/hud_rest.gd:58` reads them the right way).
- Fix (S): `>`; a quick test with a stand-in player at wounds 0 and 100.

**UI-28 major. The world map's bake copies two 3276 x 2444 sheets back from the GPU and mipmaps them on the main thread.**
- Player: a hitch once a night, when the map's worker finishes; in play if the bake outlasts the loading screen's 6 s wait or
  the warm-up was skipped (UI-7).
- Evidence: `ui/world_map.gd:992-997` (`get_texture().get_image()`, `generate_mipmaps()`), :922-977, :30-31; ARCHITECTURE
  "Rendering" names `Texture2D.get_image` from the main thread as a full render-thread wait; `ui/panel_warm.gd:26,211-219`.
- Fix (M): keep the viewport textures, or read back through `RenderRead` and mipmap on a worker.

**UI-29 major (first launch). New Game -> Back on a fresh install puts the menu focus on a hidden slot button.**
- Player: keyboard or pad focus is lost on the main menu; if Godot lets the hidden button keep focus, Enter/A starts a New
  Game in slot 2 from the main menu.
- Evidence: `ui/title_screen.gd:395` `_buttons[1]` after `_clear(_menu)` (:215-220) has left the hidden slot buttons
  (:429, :436) at the front of `_buttons`; `_slot_pressed` with `_mode == ""` (:380, :443-448) starts a fresh game.
- Fix (S): focus the New Game button returned by `_button()`; clear `_slots` in `_show_main`.

**UI-30 minor.** The minimap draws every fire twice inside 70 m (flame from `Groups.BRAZIER`, arch from the brazier's own
"travel" `map_marker`), and its "Fires & bells" switch hides only the arch (`ui/minimap.gd:250-253,282-295,370`,
`core/world/brazier.gd:49-50`, `ui/hud_prefs.gd:102-107`).

**UI-31 minor.** Turning Unit Frames off during a boss fight leaves no boss bar: the frames hide the arena's bar every frame and
never show it again (`ui/unit_frames.gd:816-817`; `core/world/boss_arena.gd:578,652`).

**UI-32 minor.** Frozen key badges and keyboard-only labels beyond UI-2: the loot window's "Take all"/"Close" badges are fixed at
boot (`ui/loot_window.gd:82-83`); the Gear page's Wear chip says "Enter" on pad (`ui/gear_widgets.gd:111`); the character
screen's page strip says Q and E on pad (`ui/character_screen.gd:428,434`); the credits promise stick scrolling that does not
exist (`ui/night_panel.gd:10,205,220-226`).

**UI-33 minor.** Player-facing numbers and words that are wrong: "against your sprint of 7" (sprint is 7.5, trots rounded;
`ui/horse_panel.gd:189`, `core/player/player.gd:18`); "Cleaned only if you do not fall" (`ui/tally_panel.gd:266`); Godot's
`capitalize()` title-cases map tooltips ("A Task Is Offered Here", `ui/world_map.gd:478`); "Worn Material" quality words on
materials (`ui/loot_window.gd:229`); four spellings of the game's name (`title_screen.gd:103`, `loading_screen.gd:200`,
`world_map_frame.gd:60`, `project.godot`).

**UI-34 minor.** A hand-edited frame cap outside the list crashes the Frame Rate Limit option when it is chosen again
(`ui/settings_menu.gd:174-177,684-688`); after a failed scene change the next zone's title card is swallowed
(`autoload/travel.gd:114,193-204`, `ui/hud.gd:413-415`); a lesson posted while four wait is lost for good
(`ui/hints.gd:18-25`, `ui/text_director.gd:401`).

**UI-35 minor.** The Pack's cursor moves +/- 8 through one flat list while each shelf is its own padded grid
(`ui/satchel.gd:345-363`, :266-280); the conversation's "solemn" voice matches substrings ("sin" in "since") and "the night"
(`ui/dialogue.gd:60,612-618`); one press of E, Enter or Space buys in the shop (`ui/shop.gd:487-492`).

## 3. Settings table

| Setting (tab) | What it changes (code) | Works? | Saved? |
|---|---|---|---|
| Fullscreen (Display) | window mode, `zone.gd:229-231`; F11 too | Yes in the night; not on the title (UI-6) | settings.cfg |
| Window Size | 1280x720 / 1600x900 / 1920x1080, `zone.gd:232-234` | Yes, windowed only; no larger sizes | yes |
| Monitor | moves the window, `zone.gd:227,315-337` | Yes (by reading) | yes |
| V-Sync | `zone.gd:235` | Yes; not on title | yes |
| Frame Rate Limit | `Engine.max_fps` via `effective_max_fps`, `zone.gd:247,272-279` | Yes; hint says "macOS" everywhere | yes |
| Full-Res Output | content scale mode on >1242-row windows, `zone.gd:345-354` | Yes | yes |
| Unit Frames | `unit_frames.gd:176`, legacy bar `hud.gd:299` | Yes | hud.cfg |
| Combat Text | `combat_text.gd:60` | Yes | hud.cfg |
| Enemy Health Bars & Plates | `unit_frames.gd:415,570` | Yes | hud.cfg |
| Compass Detail | `compass.gd:103,166` | Yes | hud.cfg |
| Text Scale | `text_director.gd:84` | Partly: HUD running text, subtitles, footers only (UI-5); label honest | settings.cfg |
| Quality Preset (Graphics) | shadows, fog, glow, grade, SSR, blur, detail, `settings.gd:375-398`; tiers read it | Yes; distances only at next load (PROBLEMS.md:385) | yes |
| Render Scale | `zone.gd:383-397`; F4 also changes it (UI-19) | Yes | yes |
| Shadows Off/Low/High | moon, lantern, hero lights, `light_policy.gd:160-210,280-300` | Yes; no hint | yes |
| Anti-Aliasing | `zone.gd:371-380` | Yes | yes |
| Volumetric Fog | `atmosphere.gd:56`, `lighting_quality.gd:156,168`, `night_air.gd:211,252` | Yes | yes |
| Glow | `atmosphere.gd:59` | Yes | yes |
| Living Night | `night_life.gd:60,104` | Yes | yes |
| Colour Grade | `zone.gd:240` (also F1); turns off the Gloom vignette too | Yes | yes |
| Screen Reflections | `atmosphere.gd:252` | Yes | yes |
| Motion Blur | `zone.gd:248-249`, `core/vfx/motion_blur.gd` | Yes; on by default (0.25) | yes |
| 10 volume sliders (Audio) | bus volumes, `settings.gd:244-251`; Effects is the parent of Interface, World, Combat, Voices, not shown | Yes | yes |
| Field of View (Controls) | `zone.gd:241` + opening, camp, photo, boss frame, talk camera | Yes; vertical FOV, not said | yes |
| Mouse Sensitivity | `zone.gd:242`, `player.gd:316` | Yes; not photo mode (UI-22) | yes |
| Stick Sensitivity | `zone.gd:244`, `player.gd:365` | Yes | yes |
| Invert Look Up/Down | `player.gd:316,365` | Yes; not photo mode | yes |
| Guidance | `core/story/guide.gd:78` | Yes; label honest that trail/waypoint stay | hud.cfg |
| Opening Shot | `core/story/story.gd:507` | Yes | hud.cfg |
| HUD Rests While Exploring | `ui/hud_rest.gd:40` | Yes; off by default | hud.cfg |
| Reduce Camera Shake | `player_camera.gd:60,135,157` | Yes (kicks and shakes; hit-stop unchanged) | hud.cfg |
| Reduce Flashes | `Access.flash()` at about 30 sites (vfx, bolts, weather, telegraphs, photo) | Yes | hud.cfg |
| Subtitles | narration style, `dialogue.gd:671`, `cine_stage.gd:57` | Yes; not the conversation body; stale after Reset (UI-15) | hud.cfg |
| Colour Palette | `danger.gd:84`, telegraphs via `Access.telegraph` | Partly (UI-23); label honest | hud.cfg |
| Control Prompts: Show Again | forgets 8 HUD lessons, `hud.gd:304-306,492-497` | Yes; not first-hour/feature/combat lessons | (lessons in save) |
| Minimap Tracking x7 | `HudPrefs.tracks` in `minimap.gd:370,519` | Yes | hud.cfg |
| Key / pad bindings (32 rows) | `input_setup.gd:255-302`, boot `:309-335` | Yes; pad column "-" for contextual verbs (UI-1) | settings.cfg [input] |
| Reset to Defaults | `settings.gd:291-320`, `hud_prefs.gd:38-54` | Yes; two dropdowns not redrawn | both files |
| Erase Saved Progress | `travel.gd:514-522`, then title | Yes; current slot only (UI-16) | deletes slot files |
| Quit Game | flush, save, quit, `settings_menu.gd:488-501` | Yes; also writes a save on the title (UI-14) | |
| Hidden: rumble, impact_scale | `impact_feel.gd` | Work, no control (UI-12) | settings.cfg |
| Hidden: world detail | set only by presets, `settings.gd:52,397` | Works; no control | settings.cfg |
| Dead: dof_enabled | forced false, `settings.gd:126,398` | No effect (by design) | written |

Missing settings players expect: brightness/gamma (UI-4); UI/HUD scale and HUD opacity; crosshair on/off; waypoint/trail
off (UI-10); camera distance; invert X; hold-or-toggle for sprint (keyboard), guard and show-objective; vibration (UI-12);
dialogue text size (UI-5); difficulty; language (known: PROBLEMS A15); a separate dialogue or narration volume (NPC babble
is on the Effects bus, `core/npc/npc_voice.gd:96,111`).

## 4. Screen inventory

| Screen | File | Reach (keyboard / pad) | State |
|---|---|---|---|
| Title | `ui/title_screen.gd` | launch / launch | Finished look (drawn sky, crest, plaques); device-aware foot; settings not applied (UI-6) |
| Save slots | `ui/title_screen.gd:398-457` | Continue, New Game | 3 slots, two-step overwrite, chronicle line, "from the backup"; no delete |
| Settings (pause) | `ui/settings_menu.gd`, `settings_bindings.gd` | Esc, F2 / Start | 4 tabs; focus-following hint line; is the whole pause menu (UI-3) |
| Loading | `ui/loading_screen.gd` | auto | bar, stage words, developer hint text; skippable (UI-7) |
| HUD | `ui/hud.gd` + 15 children | always | staged in for a new game (good); MMO layout (UI-10) |
| Character: Wanderer/Kindling/Pack/Journal (18 pages) | `ui/character_screen.gd` hosting gear_panel, growth, satchel, codex, quest_log | Tab/I O K J L / d-pad | pad tabs LT/RT, pages LB/RB |
| World map | `ui/world_map.gd` + 9 helpers | M / Share only (UI-1) | sketch, pins, travel, marks, filters |
| Journal map | `ui/codex_map.gd` | Journal > Map / same | a second map, different look |
| The Count (4 pages) | `ui/tally_panel.gd` | P / interact after a camp | separate from the character screen |
| Night summary, credits | `ui/night_panel.gd` | camp that turns the night; ending | keyboard-only footer |
| Vow choice | `ui/vow_panel.gd` | opens itself | interrupts (UI-17) |
| Stable (Care, Bags, Courier, Race) | `ui/horse_panel.gd` | E at a rail / X | device footer |
| Ember Road menu | `core/world/fire_road.gd` | E at a post / X | B closes |
| Shop, Loot, Quest offer, Dialogue | `ui/shop.gd`, `loot_window.gd`, `quest_offer.gd`, `dialogue.gd` | interact | device-aware except loot (UI-18) |
| Photo mode | `core/story/photo_mode.gd` | F12 / none | keyboard-only by design |
| Secrets reader | `core/life/secrets/panel.gd` | in world | does not pause |
| Encounter layer, boss bar | `core/life/encounters/encounter_hud.gd`, boss arena | automatic | |
| Death | `ui/hud.gd:388-409` toast + fade; `core/story/ember_trace.gd` return | automatic | no death screen (a choice) |

## 5. What is good (keep it)

- Saves: temp file and rename, a `.bak` once a session, `.tmp` then `.bak` fallback, every value type-checked, per-slot
  folders, migration with a version (`autoload/travel.gd:420-487,708-765`, `core/util/state_migrate.gd`); the title says when
  a slot loaded from the backup. Settings, hud.cfg, codex and slots.cfg are all written atomically (`core/util/save_dir.gd:50-61`).
- `settings.cfg` loads field by field with type and range checks (`autoload/settings.gd:100-182`); writes are debounced and flushed on close.
- Rebinding judges the saved set as a whole, explains every refusal, binds triggers, and lessons read live bindings
  (`autoload/input_setup.gd:209-243,309-335`); a rebind forgets the lesson that named the old key (`:270-280`).
- The text director (`ui/text_director.gd`) gives every line a lane and a priority: no banner over a boss name, no lesson over the opening.
- A new game's HUD arrives in beats (`ui/hud.gd:603-648`), and the Gloom bar waits until Gloom first rises (`ui/hud_prefs.gd:132-134`).
- Settings explain themselves: the hint line follows pad focus (`settings_menu.gd:439-449`), the frame-pacing note says what the
  player will actually get (`:726-742`), and a hand change shows "Custom".
- Reduce Flashes reaches about 30 effect sites; telegraph colours pass one function (`core/vfx/spell_fx.gd:278`).
- Destructive buttons are two-step with a lapse (`settings_menu.gd:429-437,458-487`; `title_screen.gd:443-457`).
- The Gloom meter is designed to the pillar: three hard states, no numbers (`ui/gloom_meter.gd:1-10`).

## 6. Not checked

- Files read only in part, or not at all, are listed in the coverage table (section 8): about 1,700 lines unread (the gear
  page's doll, icons and slot views, the item card, growth cards, glyph and loot warm-ups, the HUD forge, icon_art) and the
  bulk of growth.gd, codex.gd, quest_log.gd, gear_panel.gd and the loading screen's warm-up. Another agent should sweep them.
- Nothing was run: no layout overlap, contrast, legibility or animation was seen. No HUD or menu stills existed to look at.
- No menu was driven with a pad; focus paths inside Settings' footer, the gear panel, Kindling and the Journal were not traced.
- `ui/gear_panel.gd`, `ui/growth.gd`, `ui/codex.gd`, `ui/quest_log.gd`, `ui/shop.gd`, `ui/quest_offer.gd` were read only at
  their input handlers, footers and font sizes, not in full.
- Which physical pads report `JOY_BUTTON_MISC1` is from Godot's documented meaning of the button, not tested.
- That `NOTIFICATION_WM_CLOSE_REQUEST` reaches autoloads on all three platforms (UI-14) is Godot behaviour that
  `autoload/settings.gd:285-287` also relies on; not run.
- Whether the "Hollowed." toast is visible: it is posted under the black fade (`hud.gd:388-398`) and toasts wait during a
  fight (`text_director.gd:237`); its timing was not traced to the end.
- Audio levels, UI sounds, the boss bar and the secrets reader's look.

## Memory used

From the user's memory: Luke wants no hitches at all (used for UI-7's severity), and judges by code not docs.

## 7. Line-by-line pass (added after Luke's "line by line" instruction)

Format: `file:line` finding. Severity in brackets where it is more than polish. Files marked "read in full" were read
top to bottom; the coverage table (section 8) lists every file in the slice.

### autoload/settings.gd (408, read in full)
- :100-102 comment says "literal defaults on type failure: never keep a prior bad value", but :106, :108-114, :116-117,
  :119, :123-125, :127-142 all pass the current member as the default. True only because `load_settings` runs once at boot;
  a second call (tests) keeps the prior value. Comment contradicts code.
- :12 `var PATH` is upper-case like a constant but is a var (it must be, for --save-dir); rename `path`.
- :46 "-1 = wherever macOS opens it": platform text in a cross-platform field.
- :56-57 `impact_scale`, `rumble`: saved (:210-211), reset (:305-306), read by gameplay, no UI (UI-12).
- :126/:198 `dof_enabled` forced false on load and still written on save: dead key kept on disk.
- :129 mouse sensitivity clamps 0.0005-0.01, the menu slider spans 0.001-0.006 (`settings_menu.gd:281`): a value outside
  the slider is shown pinned at the end and the first touch changes it.

### autoload/input_setup.gd (408, read in full)
- :6 `print` at every boot (PROBLEMS S2 covers prints in general).
- :31 F4 `render_scale` ships, is in neither `REBINDABLE` (:95-104) nor `RESERVED_KEYS` (:114): binding any action to F4
  also cycles the render scale (`refusal` :218-243 only checks REBINDABLE and toggle_settings/benchmark). [minor, UI-19]
- :34-37 `release_mouse` is defined with no event; every `is_action_pressed("release_mouse")` in eight panels is dead.
- :81 comment "P (B is the rebind test's free key)" while `docs/r39/opening_systems.md` section 6 says B.
- :93-94, :114 F9 is "reserved" as a developer key, but nothing in the project binds or reads F9: a dead reservation.
- :143 a saved mouse binding may be any button 1-9 (wheel steps included); the Controls page only records 1-3, 8, 9
  (`settings_bindings.gd:111-112`). Harmless; inconsistent.
- :296-299 rebinding a pad button strips every stick axis from that action (UI-21).
- :351-354 key names are US-layout (`OS.get_keycode_string(physical)`) (UI-13).
- :365-369 pad names are Xbox only (A/B/X/Y, View, Menu); a PlayStation or Switch pad is told "A" and "Menu".

### ui/settings_menu.gd (854, read in full)
- :174-177 + :684-688 [minor bug] a frame cap not in `FPS_CHOICES` (hand-edited cfg, e.g. 50) is appended as an extra item;
  choosing that item again runs `Settings.FPS_CHOICES[i]` with i == FPS_CHOICES.size(): index out of range, script error.
- :162 window-size names are typed again instead of built from `Settings.WINDOW_SIZES` (settings.gd:13): two lists to keep in step.
- :190 preset hint ("reflections and a heavier blur") omits world detail, the preset's largest effect (settings.gd:375-379).
- :215, :271, :280 Shadows, Field of View and Mouse Sensitivity rows have empty hints; the hint line goes blank on them.
- :158, :231 hints name F11 and F1, both rebindable (input_setup.gd:103).
- :174, :734, :737 "macOS" in hints on every platform (UI-25).
- :307 the "Fixed:" line is keyboard-only ("Esc / F2 / Menu" aside) and says "Character tabs 1 - 4, Q E" (pad: LT/RT, LB/RB).
- :381-399 Subtitles and Colour Palette OptionButtons are locals, never refreshed (UI-15); they also use Cinzel via
  `_style_small` (:385, :395) where every other OptionButton uses the body serif (:598).
- :9-11 `LILAC := Med.GILT`: a name from an older palette holding gold (also `ui/hud.gd:14`, `ui/character_screen.gd:24`).
- :424 "Erase everything?" for a one-slot erase (UI-16).
- :813-820 Q/E flip tabs even while the focus is on a slider or an option list, so a keyboard player cannot type Q/E anywhere
  in Settings; harmless today (no text fields).

### ui/settings_bindings.gd (165, read in full)
- :23 "Click a button (or press A on it)": pad wording on the keyboard page too; "LB, RB and the d-pad stay the menus' own".
- :73-77 a pad slot with no pad event prints `pad_text([action], "")`, i.e. "-", for Dodge, Strike and Guard (UI-1).
- :83 the cancel key named for the pad slot is "Menu" while `PAD_NAMES` calls Start "Menu": consistent, but a PlayStation
  player has no button called Menu.
- :147-163 `pad_text` takes a `fallback` that every caller passes as "": the parameter is dead. `bi` (:156) is unused.

### ui/hud.gd (668, read in full)
- :14 `LILAC`, :17 `VOID`, :505-506 `_key()` are never used.
- :20 `BAKE_INFO` points at `res://world/zones/ascension/bake_info.gd` (the retired stair's bake): the debug line's "baked" stamp
  describes a zone the game no longer builds.
- :171-174 `if "using_pad" in Settings` / `Settings.has_signal(...)`: defensive checks against an autoload that always has
  both; dead branches.
- :316 crosshair hidden during any lesson (UI-9).
- :364 a RegEx is compiled on every prompt change; make it a static.
- :555 Gloom lesson fires at an absolute 55.0 Gloom while `first_hour.gd:24` uses 30 % of `gloom_max`: two units for one bar.
- :556 vs `core/story/first_hour.gd:27`: the two Gloom lessons disagree (UI-8).

### ui/title_screen.gd (485, read in full)
- :395 [major bug, first launch] `_focus_later(cont if any else _buttons[1])` assumes `_buttons[1]` is "New Game". `_clear(_menu)`
  (:215-220) removes only the menu's buttons, but the slot list's buttons stay in `_buttons` (added by `_rebuild_slots` :429,
  :436; `_slots` is hidden, not cleared, :382). With no save yet (`any` false), New Game -> Back makes `_buttons` =
  [Slot 1, Slot 2, Slot 3, Back, Continue, New Game, Settings, Quit], so the focus goes to the hidden "Slot 2" button. The
  keyboard/pad cursor is lost on the main menu; and because `_mode` is "" (:380), if Godot lets the hidden button take the
  focus, Enter/A calls `_slot_pressed(2)` -> `_choose(2, true)` (:443-448): a New Game in slot 2 from the main menu. Whether a
  hidden button takes focus in 4.7 was not run. Fix (S): `_focus_later(cont if any else ng)` with the button returned by `_button`.
- :17-19 `LILAC`, `INK`, `DIM` unused.
- :386-388, :403-405, :421 `Travel.slot_summary` parses each whole save file (story with up to 240 chronicle lines, a 2,600-point
  trail, the sketch) every time the main menu or the slot list is rebuilt, including on every "arm" press (:453): repeated
  synchronous parses on the title. Cache per visit.
- :393 Quit on the title has no confirm (fine) and does not flush Settings (`Settings._notification` flushes on exit; fine).

### ui/title_boot.gd (35, read in full) - no issues; :20 `Travel.forced_title` handshake is clear.

### ui/hud_prefs.gd (153, read in full)
- :45-47 `forget()` says "reads the slot's file again (... another slot, an erased save)", but hud.cfg is not per slot
  (`SaveDir.path("hud.cfg")` is the shared folder, save_dir.gd:44-47): the comment describes a design that is not there.
- :2-4, :34 "a request to bring the controls card back": the card is retired (hud.gd:490-497); the name `card_request` is stale.
- :61-73 `bool()` / `int()` on raw cfg values: a hand-edited string makes `int("x")` 0 and `bool` of a String is not a
  type check like `Settings._v`; inconsistent with settings.gd's validation.

### ui/access.gd (68, read in full) - correct; :45 relies on `and` binding tighter than `or` (it does); add parentheses.

### ui/vow_panel.gd (149, read in full)
- :52, :135 load `body_serif.ttf` directly instead of `UIType.body()`.
- :89 `close()` unpauses unconditionally (safe only because `open_for` refuses when paused, :76).
- :119 selection marked with a typed "> " (B5's painted-pip rule broken); :134 footer fixed text, 15 px (:136).

### ui/hints.gd (37, read in full)
- :18-25 [minor bug] `once()` marks the lesson seen before handing it to the HUD; `TextDirector.post_lesson` silently drops a
  lesson when four are queued (`ui/text_director.gd:401`). A lesson posted then is never shown and never offered again.

### ui/foot_hint.gd (31), ui/menu_gate.gd (9), core/util/save_dir.gd (64): read in full; correct.
### ui/type.gd (30, read in full)
- :7-8 "Bundle an OFL text serif here to stop depending on the platform's": it is bundled (`ui/fonts/body_serif.ttf`,
  `OFL_EBGaramond.txt`); :9 `BODY_STACK` and the SystemFont branch (:24-26) are now dead.

### autoload/travel.gd (771, read in full)
- :114 + :193-204 [minor bug] `go()` sets `returning = true`; `_fail_open` does not clear it, so after a failed travel the next
  zone's title card is swallowed (`ui/hud.gd:413-415` returns on `returning`).
- :125 comment "Vale dress can take seconds": the Vale is not a zone the game has any more.
- :197 "The glass would not open.": the stair era's mirror-gate wording for any failed scene change.
- :288-293 saves on close from any scene, the title included (UI-14).
- :613 the slot's date is `get_datetime_string_from_unix_time` (UTC): near midnight the title shows tomorrow's or yesterday's date.
- :620 the slot line counts fires and keepers only; no time played, level or place (UI-16).

### ui/text_director.gd (583, read in full)
- :233, :237 `kind in [ ... ]` builds an array on every `can_begin`, which several owners call every tick: per-frame allocation
  in a project that counts them. Use consts.
- :384-394 the toast queue holds 6 and drops the oldest real toast silently; :401 the lesson queue holds 4 and drops silently
  (with hints.gd:18-25 a dropped lesson is lost for good).
- :512-513 a lesson shows 5.6 s but claims its lane for 8 s; `is_up(&"lesson")` therefore hides the crosshair up to 8 s (UI-9).
- :547 a keyed lesson's caps are drawn for the device in hand when it starts; switching device mid-lesson keeps the old caps.
- :574 doc "True while a lesson is on screen or waiting (tests)" over a function that returns the lesson's text.
- :30 `TOAST_HOLD` 3.4 s for a 280-px-wide toast (:163, :320-323): two- and three-line toasts ("Gear behind: item level 14,
  ground like this wants 27") are on screen for 3.4 s minus 1 s when another waits (:476).

### ui/character_screen.gd (487, read in full)
- :428, :434 the page strip's end badges are fixed "Q" and "E"; with a pad they still say Q and E (the right-hand hint is
  device-aware, :86-99, the strip is not).
- :412 tab labels "1  WANDERER" show keyboard numbers to pad players.
- :258 `_panel.call("is_open")` every frame while open: a string call per frame (cheap while paused; A4 pattern).
- :181, :230 force `paused = true` again after every page switch because a hosted panel's own close unpauses: works, but
  three owners now write the pause (panel, screen, settings).
- Good: the d-pad no longer closes the screen (:281-285), each tab remembers its page (:117-125).

### ui/tally_panel.gd (379, read in full)
- :4 "the latest fourteen are listed"; :201 lists `Tally.latest(4)`; `docs/r39/opening_systems.md` section 6 says five.
- :34 `_page` comment "0 the Count, 1 the Chronicle": there are four pages (:10, :139).
- :210-211 two doc comments stacked over `_fill_bells`; the first ("The run as it was written ...") belongs to
  `_fill_chronicle` (:269): copy-paste left behind.
- :266 player text "Cleaned only if you do not fall." reads as a typo (intended "Clean only if you do not fall" or "Counts only if").
- :254 the posting cursor is a typed "> "; :263 progress is ASCII "[######----]" (UI-25).
- :361-365 E pages forward, so the `interact` close at :376 never fires on a keyboard with default keys; with interact
  rebound (say to F) F closes the Count. Two meanings for one press depending on bindings.
- :336 `close()` unpauses unconditionally (safe: `can_open` refuses when paused, :311).
- :67-71 a fixed 920 x 700 page: at the 1600 x 900 canvas used by small windows it fills 78 % of the height.

### ui/night_panel.gd (226, read in full)
- :8 says credits are replayed with "[R]"; the Chronicle page has a button instead (`tally_panel.gd:270-278`).
- :10 and :205 promise "the stick scrolls it"; `_input` (:220-226) handles no stick and nothing is focused, so on a pad the
  credits can only be watched or left.
- :160, :205 keyboard-only footers at 15 px (:78).
- :183, :186, :196, :202, :204 empty Labels at font sizes 30-400 used as spacers (`_line("", 400)`): a 400-px font size per
  credits roll; use a Control with a minimum height.
- :213-217 the credits scroll forever past the end; no close or "the end" hold.
- Night numbering checked against `core/story/days.gd:13-14,34` and `chronicle.gd:46`: consistent.

### ui/loot_window.gd (347, read in full)
- :82-83 [minor bug] the "Take all" and "Close" key badges are built once in `_ready` from the device and the interact key at
  boot (`Interactable.prompt_key()`, `"B" if Settings.using_pad else "Esc"`): a pad player who started on the keyboard sees
  "E" and "Esc" for the rest of the session, and a rebind of interact is never shown. :89 likewise.
- :217-218 rows past nine get badges "10", "11" that no key takes (:343-347 reads 1-9).
- :229 materials are labelled with gear quality words: "Worn Material", "Kindled Material".
- :292 gear lines are told from item lines by `not l.contains(" x")`: a gear name containing " x" is dropped from the toast.
- :321-347 pad cannot take a single row (UI-18).
- :2 "after WoW's" (UI-10).

### ui/compass_feed.gd (157, read in full)
- :75 [MAJOR BUG] `if wm > 0.0 and float(player.get("wounds")) < wm * FIRE_NEED_WOUNDS: wanted = true`. Wounds count up from 0
  (whole) to `wounds_max` 120 (hollowed): `core/player/player.gd:65-66`, `player_vitals.gd:191-193`, and `ui/hud_rest.gd:58`
  reads them that way (`wounds > wounds_max * LOW` = danger). So "wounds under half" is coded as "damage under half": a
  healthy wanderer always "wants" a fire, and the Standard compass always shows the nearest fire within 255 m, larger and with
  its distance (`compass.gd:191-197`). This undoes the compass rework Luke asked for ("it shows too many fires",
  `docs/r39/compass.md`: "Gloom at 0: the strip shows the objective only"). Fix (S): `>` instead of `<`.
- :13 comment "Standard 90 m, Full 160 m" for quest givers; :33 has 135 / 240 (the 24 Nov 1.5x). `docs/r39/compass.md`'s whole
  range table (70/140/200, 170/220, 90/160, 110/300/380) is the pre-spread set; the code is 1.5x it.
- :12 "or the wanderer's own state asks for a rest": not implemented (only Gloom and Wounds are read, :70-76).
- :80-87 the doc says the nearest lit fire is a cleanse and the nearest cold one a place to kindle; the code takes the nearest of
  either, cold or lit, and colours them (#FFB347 / #FF6A2A) almost alike.

### ui/compass.gd (266, read in full)
- :16 "kept clear of the objective lines at the top right (1600 px wide and up)": on the 1600 x 900 canvas used for windows under
  864 rows (`core/world/zone.gd:350-354`) the strip spans x 550-1050 and the objective block starts at x 960 (`objective_line.gd:33`);
  the distance tab (:242, y 64-92) can touch the objective's first line (y 86).
- :111 `_rank` builds a Dictionary on every comparison, :128 `winds` a Dictionary every draw, :155 `m.duplicate()` per mark per
  draw, :159 a sort lambda per draw: the compass redraws every frame the camera turns (:83-90), so this allocates every frame of
  play. Hoist to consts and reuse arrays.
- :5 Settings path in the comment is right (Display > Compass Detail).

### ui/waypoint.gd (141, read in full)
- :20 the distance is 13 px at the 1920 canvas (about 11 px in the default window): the smallest text on the HUD for the number
  the player is meant to read. No preference can hide the mark (UI-10).
- :47 `z_index = 5` draws it over banners on purpose (:106-107 explain); fine.

### ui/hud_rest.gd (71, read in full)
- :2 "Settings > Display > HUD rests while exploring"; the row is on the Controls tab under GUIDANCE (`settings_menu.gd:363`);
  the r39 doc says Interface. Three places named for one switch.

### ui/key_cap.gd (189, read in full)
- :100-101 face buttons are drawn as Xbox letters on every pad; :124 "?" cap for an action with no pad event (UI-2).
- :176, :181 RegEx compiled per call (not per frame; fine).

### ui/combat_text.gd (131, read in full)
- :13 "Off with HudPrefs.combat_text (settings menu, Controls tab)": the row is on Display (`settings_menu.gd:321`).
- :34, :81, :89-91 `_last_gloom` tracks Wounds since r35 (:5 says so): a stale name.
- :45-48 `Events.has_signal` guards and a string `connect("combat_damage", ...)` for signals that always exist.
- :89 a heal pops only when Wounds fall 2+ in one frame; mending at a fire (14/s) never shows. Intended or not, the comment at :4-5
  promises "a fire closed".

### ui/combo_readout.gd (77, read in full)
- :17 `layer = 4`: under the encounter layer (5) and the HUD (10); not affected by HUD Rests or any HUD toggle.
- :183, :202 13-15 px Cinzel next to the crosshair in a fight.

### ui/threat_cues.gd (131, read in full)
- :86-96 reads `Enemy` privates (`_state`, `_state_t`, `_cur_windup`, `_moves`): the UI depends on the enemy's internals.
- Good: allocation-free per frame (:21-27), respects Reduce Flashes (:126).

### ui/gloom_meter.gd (75, read in full)
- :5-7 (header) "ember from three quarters, a Shade is near"; the Shade is made at full Gloom (`player_vitals.gd:160-161`), so at
  75 % none is near yet. Good design otherwise: stepped colours, no numbers.

### ui/breath_meter.gd (58, read in full)
- :22, :26, :39 `player.call("stamina")`, `call("arts")`, `call("heavy_charge")` every frame (string calls, A4).

### ui/xp_bar.gd (156, read in full)
- :6-10, :94-121 four ways to find experience (player, hearth, progression, growth, Travel properties); only the Hearth's shape
  exists today, so :113-120 and the Travel probe (:102-104) are dead fallbacks run twice a second.
- :146 `var a := 1.0` is never changed: dead.

### ui/quest_marks.gd (53, read in full) - correct.

### ui/satchel.gd (467, read in full)
- :1-6 header "[Tab] / [I] / d-pad up opens it": since r35 those open the character screen; the satchel is its hosted "Pack" page.
- :121-123 material counts are drawn in `ThemeDB.fallback_font` (Godot's default sans) inside the medieval UI; `ui/type.gd`'s
  "one type system" rule broken (the only other user is the F3 debug readout, `hud.gd:209`).
- :172, :179, :186, :192 the header links' keys are read once in `_build` with the device of the moment (stale after a device
  switch), and on a pad "Gear [O]" names a key a pad does not have (UI-2). They only show when the satchel is not hosted
  (:457-462), which the character screen now always does (:380-382): dead UI.
- :233-240 every label, sentences included (:214 empty-state line), is Cinzel, against `type.gd`'s "Cinzel for titles only".
- :345-363 [minor bug] the cursor moves through one flat list (`_slots`) with up/down = +/- COLS, but each shelf is its own grid
  padded with hollow cells (:266-280): down from a shelf of three items lands on an item of the next shelf that is not under
  it, or clamps to the last item. Pad and keyboard navigation does not match what is on screen.
- :419 "%s added to your satchel" while the hosted page is titled "PACK" (:459): two names for one bag.
- :413-453 the pickup feed is a third text channel that does not go through the text director (ARCHITECTURE: "All on-screen text
  posts to ui/text_director.gd").

### ui/horse_panel.gd (356, read in full)
- :2 "Three pages" over a four-page `PAGES` (:27); the header lists Race before Courier, the code the reverse.
- :189 player text "against your sprint of 7": the sprint is 7.5 m/s (`core/player/player.gd:18`), and trot/gallop are rounded
  (`roundi`), so the draught's trot (7.0) reads "7 against 7" while it is slower than the sprint; `docs/r39/opening_systems.md`
  section 11 says every trot beats the sprint. Print one decimal and read the sprint from the player.
- :162-165 the current page's tab is a disabled button: the selected tab looks unavailable (greyed), not selected.
- :200 Feed writes `Travel.items[...]` directly instead of going through `Travel.give` / `Events.item_gained`: an open satchel
  and anything listening to item changes is not told.
- :249 "Put all" / "Take all" are 9999 magic counts.
- :307 the Hearthward rail is recognised as `_breed == "palfrey"`: the race page depends on which breed is sold where.
- :343-356 good: Q/E and LB/RB page, B and Esc close.

### ui/dialogue.gd (681, read in full)
- :60 + :612-618 [minor] the "solemn" voice test is a substring match: "sin" matches since, single, sing, business; "the night"
  is in a large share of this game's lines. Two hits make a line solemn (slower, lower babble), so far more lines than the
  list intends. Match whole words and drop "the night".
- :155, :378 the conversation body (26) and the choices (23) ignore Text Scale (UI-5); only the narration `_sub` follows it (:183-184).
- :165 footer 15 px (raised to 16 by `Foot.style`, :414).
- :201-215 each choice's number cap is drawn on pad too, where numbers mean nothing; the cap draws a fresh StyleBoxFlat and
  `load()`s Cinzel in every `_draw`.
- :470-473 Esc / Start ends a conversation at once, no confirm (the story picks it up: `core/story/story.gd:403`).
- Good: the foot is device-aware and refreshes on a device switch (:68-70, :410-422); the typewriter, syllable voice and
  portrait are careful work.

### ui/shop.gd (575, read in full)
- :260-262 the keyboard branch of `_refresh_hint` repeats `if not Settings.using_pad else ...` inside the `else` of the same
  test: a dead ternary (copy-paste).
- :487-492 [minor] Interact, Enter and Space buy the marked ware at once; the first press only finishes the merchant's typed line,
  the second buys. A player tapping through the conversation that opened the shop can buy by accident; nothing but the Sell
  tab's "ask" items (:437-440) confirms, and a purchase has no undo (Buy back is for what you sold).
- :402 `{"title_size": 1}` then :413 drops the first line: the tooltip's title is made 1 px and cut instead of not being made.
- :10 "WoW's vendors" (UI-10).
- :241 the merchant voice is chosen by `who == "grisel"`.
- Good: device-aware foot (:257-262), pad tabs on the d-pad, a sell confirm for named pieces.

### ui/quest_offer.gd (437, read in full)
- The sheet has no key hints at all: nothing says E/A accepts and Esc/B declines (header :8 only), unlike every other panel.
- :306 reward cards are numbered "1.", "2." for keys 1-4 (:418) on pad too.
- :212-214 `RAID_NAMES` keeps "r37_anchoress", which no quest uses (grep of `"raid":` finds thornwarden, bone_abbot,
  ascended_warden): a dead entry.
- :223, :3 "WoW's attunement quests", "an MMO's quest window" (UI-10).
- Good: the sheet sizes to its words (:356-366), the turn-in refuses without a choice (:392-394).

### ui/minimap.gd (806, read in full)
- :250-253 + :370 + `core/world/brazier.gd:49-50` [minor bug, dishonest label] every fire is drawn twice inside 70 m: once as a
  fire/ash flame from `Groups.BRAZIER` (:250-253), and again as a "travel" arch because each Brazier is also a `map_marker` with
  `map_kind "travel"` (:282-295, :621-626). The "Fires & bells" tracking switch (`ui/hud_prefs.gd:21`) only knows the
  "travel" kind, and `HudPrefs.tracks` shows unknown kinds (`hud_prefs.gd:102-107`), so turning "Fires & bells" off hides
  the arches and leaves every flame. Same for seals, bosses and beacons: no switch reaches them.
- :263, :34 foes and seal guards are fixed reds (`Color(0.75, 0.3, 0.26)`, GUARD); the colour-blind palette is not applied (UI-23).
- :442, :486-493 the range tab and the danger plate are 14 px, the gear hint 13 px: the plate Luke's danger work depends on is
  among the smallest text on screen.
- :674, :726 read `RealmLand._h` and `_wear_g` (private statics) from the UI.
- :683 `ImageTexture.create_from_image` of the painted 1480 x 1096 map on the main thread (about 4.9 MB upload in one frame):
  timed by when the land exists, normally under the loading cover; not measured.
- :771 the rift's lava is found by `absf(wx - Endgame.O.x) < 40.0 and z < 0.0`: magic numbers tied to the endgame's placement.
- :148-157 N cycles near / wide / off and the off state is not saved (UI-25).
- Player marks (Wayfarer `WayMark`) appear as ordinary beacon diamonds (:254-256), indistinguishable from far landmarks.

### ui/hotbar.gd (604, read in full)
- :603 [latent bug] `_glyph(ci, ...)`'s fallback draws `Icons.draw(self, ...)` on the Hotbar itself while it is called from a slot's
  bake (`_draw_slot(ci, i)` :216): drawing on a CanvasItem outside its own draw. Every other branch draws on `ci`. Reached only by a
  spell with neither painted art (`IconArt.art("spell", ...)`, :211) nor a built-in glyph; copy-paste of `self` for `ci`.
- :304-306 a slot that cannot be cast turns cold blue, but the reason (`why`, computed) is never shown.
- :285, :292, :335, :345, :470-475, :484-497 probes `has_method` / `in` / `get_script_constant_map()` on a typed SkillBook and
  Skill (PROBLEMS A4/A5 already name `ui/hotbar.gd`).
- :218 the key plates use `SkillBook.key_label` (layout-aware) while every other prompt uses `InputSetup.event_name` (UI-13).
- :225 key plates 15 px, :227-228 Gloom cost 14 px, :376 names shrink to 14 px.
- Good: baked plate and per-slot bakes, redraws paced (:120-153); the bar grows as spells are taught (:93-98).

### ui/loading_screen.gd (774, read in part: header, UI build :179-231, phases and text :233-300; the warm-up internals
:300-774 not read line by line)
- :200 the cover says "UMBRAL REACHES"; the title screen says "THE UMBRAL REACHES" (`title_screen.gd:103`), the credits
  "THE UMBRAL REACHES" (`night_panel.gd:181`), project.godot "Umbral Reaches": one name, three spellings.
- :284 the hint "Every stone, flame and shade is shown to the renderer once ..." is a developer's explanation shown to players.
- :233-238 any key after the second stop skips the rest of the warm-up and the panel sweep (UI-7).
- :247 stage text is `Realm.stage`, the module's display name (`core/world/realm/realm.gd:58-69`); not checked line by line.

### ui/unit_frames.gd (1269, read in full)
- :816-817 [minor bug] while a boss is engaged and Unit Frames is on, the arena's own boss bar is hidden every frame
  (`_boss_arena._bar_layer.visible = false`); nothing ever sets it visible again (grep: the only other writes are its creation
  and freeing, `core/world/boss_arena.gd:578,652`). Turning Unit Frames off mid-fight leaves no boss bar at all.
- :693-711 the foe's state is matched by bare numbers (`8` FEINT, `2` WINDUP, `6` LEAP_PREP, `10` CALL, `9` SPECIAL) while
  `ui/threat_cues.gd:87-93` uses `Enemy.WINDUP` etc.: a reordered enum breaks the cast bar silently. Also :674 `FEINT_S`, :699
  0.42, :703 0.45, :706 0.9 copied from enemy.gd.
- :710, :760-762, :793, :816, :837-843, :463-466 the frames reach into privates of five systems (`_special_breakable`,
  `Afflict._inst._rec`, `BossArena._boss`, `_bar_layer`, `EncounterHud._status/_ng/_elite_box`, the player's `_riposte_ready`,
  `_chain`); the comments say so ("defensively, no edit to that file").
- :205-206 "Five canvas items" over a seven-entry `LAYERS` (:207).
- :104, :364, :1022 `_last_gloom`, `_track_gloom`, "Gloom gained / shed" track the Wounds since r35.
- :654 doc example '"Night · Elite"': the sub-line is level and danger now (:655-671).
- :941 the Wounds bar prints "96 / 120" while the Gloom meter is designed to carry no numbers (`ui/gloom_meter.gd` header): two
  rules on one plate.
- :936 `HudPrefs.note_gloom` (which writes the save state and asks for a save) is called from a draw function.
- :1112 phase numerals start at index 1; a boss reporting phase 0 shows "Phase " with nothing after it (phase numbering of the
  bosses not checked).
- :1166 `for sx: float in [-1.0]`: a one-element loop left from two-sided wings.
- :1217 the wanderer's cast bar plate spans y -215 to -185 from the bottom; the world prompt row is -244 to -202 (`hud.gd:141-142`):
  a prompt shown while charging overlaps the cast plate by about 13 px.
- :314-317, :451 dead fallbacks (`health`/`hp` pairs on a player that always has Wounds; a `/root/LightGrid` check for an autoload).
- :74 `RANK_NAME` has no "umbral" entry while `RANK_COL` has one (:72): handled by `enc_umbral` in the sub-line (:664), so only
  a naming asymmetry.

### ui/world_map.gd (997, read in full)
- :992-997 [major, hitch] `_readback` calls `vp.get_texture().get_image()` on the main thread for two 3276 x 2444 sheets (SHEET
  1260 x 940 m at PPM 2.6, :30-31, :932) and then `generate_mipmaps()` on each (about 32 MB of pixels apiece, MSAA 4x
  viewports, :985). ARCHITECTURE ("Rendering": `Texture2D.get_image` from the main thread waits for the render thread;
  reads go through `RenderRead`) forbids exactly this; no UI file uses `RenderRead`. It runs once, when the worker's bake
  finishes (`_bake_step` :667-680 -> `_assemble` :922-977). The loading cover waits for it only up to `MAP_WAIT` 6 s
  (`ui/panel_warm.gd:26,211-219`) and not at all when the player skips the warm-up (UI-7): then the readback and two
  mipmap builds land in play. Not measured. Fix (M): read back through `RenderRead`, mipmap on a worker, or keep the
  viewport textures (`vp.get_texture()`) instead of copying them.
- :478 a marker with no label is named `note.capitalize()`: Godot's `capitalize()` title-cases every word, so the tooltip reads
  "A Task Is Offered Here", "Where Your Task Leads" (also `loot_window.gd:134` "The Remains", `satchel.gd:312`).
- :572 the controls line decides "pad" by `get_connected_joypads()` and `_use_mouse`, not `Settings.using_pad` like every other
  screen; :574-575 it lists both devices at 16 px; :269-272 the pad reaches only two of the five filters (UI-25).
- :578-579 the legend says "Outpost" for what the tooltip calls "A watch post of the Kindled Watch" (:456), and omits cold fires,
  fallen bosses and the wanderer's own marks, all of which are drawn.
- :629 "Places found %d of %d" is drawn with the fire glyph.
- :451 bosses show "Suggested level N" here while the boss frame may print "Lv ??" (`unit_frames.gd:662-663`).
- :790-791, :855, :883 the Cinder Orchard, the settlements' houses and the barrow mounds are placed at hand-typed world
  coordinates inside the UI; whether they still sit on their places after the 1.5x spread was not checked.
- :85 `_trig` is never used. :674 reads `RealmLand._h` / `_water` privates. :706 a pit is `h < -4.0`.
- Good: the bake runs on a worker (:676), the view clamps to the sheet, a pad reticle picks marks (:504), folding and filters.

### ui/world_map_travel.gd (78), ui/world_map_cluster.gd (87), ui/world_map_util.gd (30), ui/world_map_landmarks.gd (105),
### ui/world_map_labels.gd (244), ui/world_map_frame.gd (96): read in full
- `world_map_travel.gd:60-64` and `core/world/fire_road.gd:229-233` deduct the toll twice over in copied code, each writing
  `Travel.items["grave_ash"]` directly (no `item_gained`, no save of its own). `FireRoad.toll` does clamp to what is carried
  (`fire_road.gd:221-224`), so no negative ash.
- `world_map_travel.gd:39` "Click to ride the Ember Road here": the pad's A does it too (`world_map.gd:273-275`); the tooltip says click.
- `world_map_cluster.gd:88-89` filter 5 "Horses and marks" also hides "Your embers" (`core/story/ember_trace.gd:80`, kind
  "beacon"): the label does not say so. On the sheet "Your embers" and "Your mark N" share the one "beacon" medallion
  (`world_map_glyphs.gd:104-115`, `ui/icons/mark/beacon.png`): where you fell looks like a pin you set.
- `world_map_cluster.gd:163` a group of 100+ shows "99", not "99+".
- `world_map_landmarks.gd:16-30` fifteen landmark positions typed by hand (the Keg at (18, 30); `first_hour.gd:66` puts the keep's
  door at (17.6, 22.4); `loading_screen.gd:22` "inside the Keg" at (11.4, 27.0)): one place, three literals.
- `world_map_frame.gd:6,8` and `world_map_ink.gd:8-9` copy the sheet's `PPM` 2.6 and origin (-630, -300) from `world_map.gd:30-31`:
  three copies of one constant.
- `world_map_frame.gd:60` titles the sheet "THE REALM OF UMBRAL REACHES": a fourth form of the game's name.
- `world_map_labels.gd:231-244` every letter of every region name is drawn with two outlines and two fills and measured on its
  own: about five draw calls per letter, every repaint while the map pans or zooms (the world is paused, so not a play hitch).
- `world_map_labels.gd:14` the baked lettering's positions (`INKED`) are typed coordinates the ink layer must match by hand.

### ui/world_map_glyphs.gd (115): read in part (dispatch and medallions); ui/world_map_ink.gd (346) and
### ui/world_map_shaders.gd (124): skimmed only (drawing and shader code; 41 typed world coordinates in the ink layer)

### ui/item_tooltip.gd (229, read in full)
- :185 [minor, accessibility] the "Instead of ..." deltas are told better/worse by green or red alone (:27-28). The text carries a
  sign (`core/items/gear_stats.gd:241-245`, `%+d`), but for a lower-is-better stat a "+" is worse, so the sign does not say it.
  The Gear page draws the same deltas with up/down marks (`ui/gear_panel.gd:726`, `BbArt.mark("up"/"down")`); the tooltip
  shown in the satchel, shop and loot window does not.
- :169 set bonuses switch green/grey only; :127 "Raised %d / %d" on the page vs :129 "Raised %d of %d" elsewhere.
- :2, :14 "after WoW's item tooltips" (UI-10). Good: one tooltip builder for every screen, escaped text (:37-38).

### ui/ui_sound.gd (118, read in full)
- :10 "Plays on the SFX bus"; :30 and :78 put it on the UI bus (the Interface slider). The header contradicts the code.

### ui/hud_bake.gd (131), ui/page_grid.gd (32), ui/bb_art.gd (27): read in full; correct. Every HudBake is its own
SubViewport (about a dozen on the HUD), each rebake a render pass; a deliberate trade for draw calls (:1-4).

### ui/medieval_style.gd (367): read the API and constants (:1-262), not the texture builders line by line
- `Med.BONE` (0.93, 0.87, 0.74) and `BONE_DIM` (0.74, 0.66, 0.52) are retyped as literals in `tally_panel.gd:22-23`,
  `night_panel.gd:21-22`, `horse_panel.gd:23-24`, `vow_panel.gd:13-14`; their "GILT" literal (1.0, 0.78, 0.4) differs from
  `Med.GILT` (0.95, 0.78, 0.4): four r39 panels carry their own near-copy of the palette (UI-26).

### ui/gear_widgets.gd (135, read in full)
- :111 [minor bug] `PAD_KEYS` maps the Gear page's U, Y, R, X chips to pad buttons but not "Enter": the Wear button
  (`gear_panel.gd:293`) shows "Enter" to a pad player, whose Wear is A.
- :46, :57-69 chips and key badges at 14 px Cinzel.

### ui/gear_panel.gd (954): read the header, open/close and input (:1-50, :346-470) and every player-facing string
- :450-461 pad: X raise, Y reforge, View next line, R3 salvage, L3 filter; Sort (keyboard V, :445-446) has no pad button, and
  :530 drops the "[V]" hint on pad without giving another.
- :745, :748 "[Enter] opens it" keyboard-only (UI-2).
- :13 keyboard U/Y/R/X/F/V inside the panel are the combat keys outside it; safe only because the panel pauses.

### ui/growth.gd (1606): read the footer (:340-352) and input (:421-470) only
- :351 the standalone Kindling pages with the `skill_nova` and `interact` actions (:452-456) but its footer prints "[Q] [E]"
  (:351); with Nova or interact rebound the footer and the keys disagree (hosted, the character screen's physical Q/E rule).
- :449 Space (`jump`) or A spends ash on the marked card (`act()`); not read whether `act()` confirms.

### ui/codex.gd (1012): read the input handler (:247-330) and footer strings only
- :171 the inscription reader's foot is "[E] read again to close · [J] journal" built from keyboard labels.
- :269-273 A and D page the Journal when it stands alone: the movement keys.

### ui/quest_log.gd (696): read the input handler, hint text and abandon flow (:334-340, :415-440, :485-491, :594-696)
- :415-425 device-aware hints; abandon is two-step and re-arms on any change of selection (:489, :625-631). Correct.
- :666-669 T / pad Y track, X / pad X abandon: the pad's X is "use" everywhere else, here it arms an abandon (two presses).

## 8. Coverage table

"Full" = read top to bottom, line by line. "Part" = the named parts only (see section 7); another agent should sweep the rest.
"Skim" = structure and strings only.

| File | Lines | Read | One-line verdict |
|---|---|---|---|
| autoload/settings.gd | 408 | Full | Solid validated persistence; two hidden settings (rumble, impact); comment contradicts defaults |
| autoload/input_setup.gd | 408 | Full | Careful rebinding; pad layout saturated; F4 unguarded; pad strip-axes bug; US-only key names |
| autoload/travel.gd | 771 | Full | Robust atomic saves; saves from the title; `returning` stuck after a failed travel |
| core/util/save_dir.gd | 64 | Full | Correct |
| project.godot (display, autoloads) | - | Part | 1600x900 windowed default; stale "Stair of Ascension" description (PROBLEMS D3) |
| ui/access.gd | 68 | Full | Correct; reach of the palette is partial |
| ui/bb_art.gd | 27 | Full | Correct |
| ui/breath_meter.gd | 58 | Full | String calls per frame |
| ui/character_screen.gd | 487 | Full | Good hub; Q/E badges not device-aware |
| ui/codex.gd | 1012 | Part (input, foot) | Keyboard-only reader foot; rest not read |
| ui/codex_map.gd | 188 | Skim (header) | A second, different map |
| ui/combat_text.gd | 131 | Full | Stale names and tab reference |
| ui/combo_readout.gd | 77 | Full | Tiny text; outside every HUD toggle |
| ui/compass.gd | 266 | Full | Per-frame allocations while turning |
| ui/compass_feed.gd | 157 | Full | **Wounds test inverted: the fire always shows** |
| ui/dialogue.gd | 681 | Full | Good box; solemn-word substring bug; body ignores Text Scale |
| ui/foot_hint.gd | 31 | Full | Correct |
| ui/gear_doll.gd | 154 | Not read | - |
| ui/gear_icons.gd | 240 | Not read | - |
| ui/gear_panel.gd | 954 | Part (header, open/close, input, strings) | No pad Sort; keyboard-only "[Enter]" |
| ui/gear_slot_view.gd | 196 | Not read | - |
| ui/gear_widgets.gd | 135 | Full | Pad chip missing for Wear ("Enter") |
| ui/gloom_meter.gd | 75 | Full | Good, pillar-led; one comment off |
| ui/glyph_warm.gd | 285 | Not read | - |
| ui/growth.gd | 1606 | Part (foot, input) | Footer keys can disagree with bindings |
| ui/growth_card.gd | 296 | Not read | - |
| ui/hints.gd | 37 | Full | Marks a lesson seen before it can be dropped |
| ui/horse_panel.gd | 356 | Full | "Sprint of 7" wrong; selected tab looks disabled |
| ui/hotbar.gd | 604 | Full | Latent draw-on-self bug; good paced redraws |
| ui/hud.gd | 668 | Full | Crosshair hides under lessons; dead consts |
| ui/hud_bake.gd | 131 | Full | Correct |
| ui/hud_forge.gd | 136 | Not read | - |
| ui/hud_prefs.gd | 153 | Full | Stale comments; loose cfg typing |
| ui/hud_rest.gd | 71 | Full | Comment names the wrong tab |
| ui/icons/icon_art.gd | 95 | Not read | - |
| ui/item_card.gd | 170 | Not read | - |
| ui/item_tooltip.gd | 229 | Full | Colour-only better/worse |
| ui/key_cap.gd | 189 | Full | "?" caps on pad; Xbox letters only |
| ui/loading_screen.gd | 774 | Part (UI, phases, input) | Any-key skip; developer text; warm-up internals not read |
| ui/loot_warm.gd | 80 | Not read | - |
| ui/loot_window.gd | 347 | Full | Badges frozen at boot; no pad single take |
| ui/medieval_style.gd | 367 | Part (API, constants) | Fine; palette copied by hand elsewhere |
| ui/menu_gate.gd | 9 | Full | Correct |
| ui/minimap.gd | 806 | Full | Fires drawn twice; "Fires & bells" switch misses fires |
| ui/night_panel.gd | 226 | Full | Stick scroll promised, not there; 400 px spacer label |
| ui/page_grid.gd | 32 | Full | Correct |
| ui/panel_warm.gd | 236 | Part (map wait) | Map wait capped at 6 s |
| ui/quest_log.gd | 696 | Part (input, hints, abandon) | Correct where read |
| ui/quest_marks.gd | 53 | Full | Correct |
| ui/quest_offer.gd | 437 | Full | No key hints on the sheet; a dead raid name |
| ui/satchel.gd | 467 | Full | Cursor does not follow the shelves; default sans count |
| ui/settings_bindings.gd | 165 | Full | Pad column hides contextual verbs |
| ui/settings_menu.gd | 854 | Full | Is the pause menu; FPS extra-item index bug; stale dropdowns |
| ui/shop.gd | 575 | Full | One-press purchases; dead ternary |
| ui/tally_panel.gd | 379 | Full | Comment/count mismatches; ASCII bar; typo "Cleaned" |
| ui/text_director.gd | 583 | Full | Good arbiter; silent drops; per-call arrays |
| ui/threat_cues.gd | 131 | Full | Good; reads enemy privates |
| ui/title_boot.gd | 35 | Full | Correct |
| ui/title_screen.gd | 485 | Full | **Focus goes to a hidden slot button after New Game -> Back on a first launch** |
| ui/type.gd | 30 | Full | Stale "bundle a serif" note; dead fallback |
| ui/ui_sound.gd | 118 | Full | Header names the wrong bus |
| ui/unit_frames.gd | 1269 | Full | Boss bar never restored; numeric enemy states |
| ui/vow_panel.gd | 149 | Full | Interrupts every 2 min; typed cursor |
| ui/waypoint.gd | 141 | Full | 13 px distance; no off switch |
| ui/world_map.gd | 997 | Full | **Main-thread readback and mipmaps of two 3276x2444 sheets** |
| ui/world_map_cluster.gd | 87 | Full | Filter label omits embers |
| ui/world_map_frame.gd | 96 | Full | Copied constants; fourth spelling of the name |
| ui/world_map_glyphs.gd | 115 | Part (dispatch, medallions) | Embers and marks share one medallion |
| ui/world_map_ink.gd | 346 | Skim | 41 typed coordinates |
| ui/world_map_labels.gd | 244 | Full | Five draw calls per letter |
| ui/world_map_landmarks.gd | 105 | Full | Typed positions |
| ui/world_map_shaders.gd | 124 | Skim | - |
| ui/world_map_travel.gd | 78 | Full | Toll code copied from fire_road.gd |
| ui/world_map_util.gd | 30 | Full | Correct |
| ui/xp_bar.gd | 156 | Full | Dead fallback probes |

Read in full: 55 files, about 15,400 lines. Read in part or skimmed: 13 files (codex, codex_map, gear_panel, growth,
loading_screen, medieval_style, panel_warm, quest_log, world_map_glyphs, world_map_ink, world_map_shaders, project.godot).
Not read: gear_doll, gear_icons, gear_slot_view, glyph_warm, growth_card, hud_forge, icon_art, item_card, loot_warm
(about 1,700 lines). The fonts folder holds two TTFs and their OFL licences (checked by listing only).
