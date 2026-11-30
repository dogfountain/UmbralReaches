# Fix round 2, L1 (UI and input), 30 Nov 2026

Worktree /home/claude/wt_code. Godot not run. Every edited .gd passed `gdparse` (zz/play_capture.gd fails gdparse at
line 1228 before my edit too: checked against `git show HEAD:`; a gdtoolkit lambda false failure) and was checked by hand for
the brief's typed-GDScript traps. `tools/lint.sh`: passes (calls=483 has_method=203 private_get=35 round_comments=830).

## Files
Read in full: autoload/input_setup.gd, autoload/settings.gd, core/story/photo_mode.gd, core/story/objective_line.gd,
core/story/opening_shot.gd, core/util/profile.gd (rewritten), ui/key_cap.gd, ui/horse_panel.gd, ui/hotbar.gd,
ui/pause_menu.gd, ui/codex.gd, ui/settings_menu.gd, ui/foot_hint.gd.
Read in part (only the lines named; not the whole file):
- ui/growth.gd 330-460 (footer, input) of 1567. ui/gear_panel.gd 1-33, 195-240, 400-480, 520-535, 735-750, 846-935 of 954.
- ui/shop.gd 244-300, 380-460, 486-530 of 580. ui/gear_widgets.gd 1-12, 95-125. ui/tally_panel.gd 180-190, 305-318.
- ui/character_screen.gd 1-50, 180-240. ui/quest_log.gd 646-653.
- release_mouse clause only (a few lines round it): ui/loot_window.gd, ui/satchel.gd, ui/world_map.gd, ui/vow_panel.gd,
  ui/night_panel.gd (plus 160-210 for the Watch numbering), ui/tally_panel.gd.
Deleted: ui/codex_map.gd (+ .uid). Tests edited: zz/lore_codex_test.gd, zz/lore_codex_shots.gd, zz/secret_journal_shot.gd,
zz/play_capture.gd, zz/char_screen_test.gd (comment).

## Findings
- core/story/photo_mode.gd:60-61 (UI-22, CAM-29) fixed 0.0022 look, no Invert: DONE (Settings.mouse_sensitivity, invert_y).
- photo_mode: no pad at all: DONE. Right stick looks (Stick Sensitivity x 0.7, the fight's response curve, Invert), left stick
  moves, RB/LB rise and sink, RT/LT zoom, L3 latches fast, A shutter, Y bars, B leaves. Keyboard sink is the Slide action
  (was physical Ctrl), rise Jump. Menu / Esc / F2 (toggle_settings) leaves (was a physical KEY_ESCAPE check).
- photo_mode:138 controls line said "P or Esc: leave" (P is the Count; photo is F12): DONE, now built from live bindings,
  device-aware via Foot.pick, body serif at Foot's size, wraps, refilled on a device switch.
- photo_mode:227 the mouse stayed captured after leaving when it had been free: DONE (restores the previous mode).
- photo_mode:194 a picture that failed to write was still counted: DONE. :188 the await could resume after the mode was
  left (freed layer): DONE (guarded). The "Kept" toast was hidden with the HUD: DONE (shown on the controls line 2.5 s).
- ui/pause_menu.gd:83-85 Photo Mode hidden from pad players: DONE (shown whenever photo mode exists).
- core/story/objective_line.gd:13 (UI-26) blue-grey ink: DONE (Med.BONE; title Med.GILT). :5/:131 MMO comments: DONE.
  :39 Cinzel loaded per instance -> UIType.title(). :61 the HUD looked up by group every frame: DONE (cached).
- ui/horse_panel.gd:25-27 (UI-26) retyped palette: DONE (Med.BONE / BONE_DIM / GILT). :99 font loaded per label: DONE.
  15 px labels: DONE (16 px floor). Text Scale did not reach it: DONE (MenuZoom.fit on open). :159 pad foot "d-pad and A:
  choose" in Xbox words: DONE (Foot). :191 "gallop %d" had no unit and "your sprint of ." when no wanderer: DONE. Header: LB/RB.
- core/util/profile.gd (UI-16): endings now survive. The title's Delete and Travel.erase_save never touched profile.cfg
  (checked: title_screen.gd:484-500, travel.gd:528-535), so what could lose the count was the profile itself: an unreadable
  profile.cfg left 0 in memory and the next best time (courier/race) wrote endings = 0 over it. DONE: last good file kept as
  profile.cfg.bak and read when profile.cfg cannot be; a file that still cannot be read is not written over; values are
  type-checked (a string "endings" was int("x") = 0); forget() clears memory. Header says the profile outlives the slots.
- autoload/input_setup.gd:405 event_name (UI-13/UI-2): DONE. Keys by the player's layout (new static key_name; KeyCap.key_name
  now calls it: one namer), pad buttons and triggers in the pad family's words (ui/key_cap.gd pad_word/trigger_word, loaded at
  call time: an autoload preloading a script that names it would load in a circle), chords "View + Y" in family words, sticks
  "Left Stick"/"Right Stick". refusal() used OS.get_keycode_string twice: now event_name.
- input_setup:250 live_label gave a pad player the keyboard fallback when the pad had no binding: DONE (returns "").
- input_setup:351 (UI-21) a pad rebind dropped every JoypadMotion (Move Forward lost the left stick): DONE (triggers only).
- input_setup:64 release_mouse (UI-2/26): DONE in ui/: the eleven dead `is_action_pressed("release_mouse")` tests in ui/ are gone
  (loot_window, tally_panel, satchel x2, world_map, settings_menu, character_screen, vow_panel, night_panel, horse_panel,
  quest_log, codex x2). The empty action stays defined only until player.gd and fire_road.gd drop theirs (Needs).
- input_setup:144 MENU_KEYS lacked 5 (the character screen has five tabs): DONE. :150 F9 reserved for nothing: DONE (removed).
  :14 header "Menu Settings" -> the pause menu. :130 comment named F9.
- autoload/settings.gd:186 _clean_bindings dropped "l" (the pad menu chord flag): a menu rebound to View + a button came back at
  the next launch as the bare button, was refused and fell to its default: DONE. :133-135 three fields used literal fallbacks
  against the comment's rule: DONE. Missing blank line before current_screen: DONE.
- ui/key_cap.gd:181 pad_text replaced word by word: on a Nintendo pad A->B then B->A swapped back ("[A] select" stayed A, the
  wrong button; X/Y likewise): DONE (one regex pass). :264 event_words built from the caps ("up" for the d-pad, "M4"): DONE
  (= InputSetup.event_name).
- ui/hotbar.gd (UI-5): key plates (15), costs (14), names (17), cooldown seconds (26/22), STAFF (13) fixed: DONE (TextDirector.px;
  the key plate grows with its text; names capped at the trough's height; a Text Scale change re-bakes the slots). :294/:330
  `_book.call("cooldown_total")` / `call("slot_lit")` behind has_method though SkillBook has both: DONE (direct calls; lint
  -2 calls -2 has_method). Cinzel loaded per instance -> UIType.title(). "WoW" comments.
- ui/growth.gd:346 (UI-2) footer typed "[Q] [E] page" and Xbox words on every pad: DONE (Foot.pick + Foot.page() + Foot.leave()).
- ui/gear_panel.gd:530 (UI-32) no pad Sort: DONE: L3 sorts (the Sort button says "[L3]" on a pad, "[V]" on keys); L3's old job,
  the filter, is the slot chips right above the pack (d-pad up, A). Header and the :450 comment updated. :745/:748 "[Enter]
  opens it" on a pad: DONE ("[A]"). ui/gear_widgets.gd:116 key chips in Xbox letters on every pad: DONE (pad family's).
- ui/shop.gd:487-492 (UI-35) one press of E / Enter / Space bought: DONE: a key or pad press names the ware and price ("Buy X
  for N grave ash? Press again."), the second press (mark unmoved) buys or sells; moving the mark, a tab or reopening clears
  it; the Buy button's click still buys at once; a named piece's own sell ask is not asked a third time. The hint says "twice"
  and goes through Foot (pad line was Xbox words). Tests call buy() directly: unchanged.
- ui/codex.gd dead region banner: DONE. Its region tracker and banner (enter_region, _region_for, _show_banner, _build_banner,
  the hold/combat checks, about 200 lines) only ran when no realm_discovery node existed, and realm_pois builds one every night
  in the Realm: removed with its consts (Banner, RealmDiscovery, TextDirector, QBook, QChains, QWorld, VerbKit).
- codex Map tab (MAP-23): DONE: TABS and PAGE_IDS lose "map" (Relics / "lore" is 4, was 5), the map page code (_fill_map, _pins,
  _task_pins, _found_secrets, _region_states, _map_foot) and ui/codex_map.gd deleted; the special case open_book(4) -> world
  map removed. Callers (grep of the whole tree): ui/character_screen.gd:45 "5" -> "4"; zz/secret_journal_shot.gd open_book(4)
  -> 3 (Places; shot renamed); zz/play_capture.gd drops ["journal","map"]; zz/lore_codex_test.gd used enter_region -> now
  CodexStore.discover (what realm_discovery does); zz/lore_codex_shots.gd banner still removed; zz/char_screen_test.gd comment.
  satchel.gd:177 calls open_book() with no index (unchanged). codex:501 "Q / E change page" at 14 px on every device: DONE
  (Foot.page(), 16 px). codex:_row_box made four StyleBoxes per list row: DONE (two, cached). File 1022 -> 699 lines.
- ui/settings_menu.gd:276 Living Night tooltip: DONE (the hint is the tooltip; it now lists what the switch holds, checked
  against night_life.gd and every reader of night_registry `enabled`: moon course/veils/eclipse, the hour on the minimap,
  windows, far lights, mystery lights, moths/bats/mist, hit and cast glows, the thinner crowd; the night still turns).
  :389 "1 - 4 the tabs" -> 1 - 5.
- credits "Night %d" (ST-16): night_panel already says "Watch %d"; the Count's Chronicle page still said "Night %d." and its
  row "Night": DONE (ui/tally_panel.gd:313, :186 -> "Watch"). Numbering checked: Chronicle n = Days.current()+1 when written.
- core/story/opening_shot.gd:100-108 skip prompt (was not done: "Hold [E] to skip", keyboard key on a pad, 15 px, fixed x):
  DONE: the interact binding of the device in hand (pad family words), Foot.style (16 px+, Text Scale), body serif,
  right-anchored so a long word fits, refreshed on a device switch. (Caller assigned it; core/story is not my folder.)
- NOT DONE: nothing assigned is left open. Not run in a window: the pad photo feel, the hotbar at 150 % and the shop's ask.

## Needs from others
- core/player/player.gd:323 and core/world/fire_road.gd:264: drop `event.is_action_pressed("release_mouse")` (the action has
  no event). Then autoload/input_setup.gd:61-64 can drop `_ensure("release_mouse")` (I own it; tell me or do it in one commit).
- core/skills/skill_book.gd:609-634 `action_label`: return `InputSetup.event_name(ev)` for the first event of the slot kind (pad
  family words for the hotbar on a PlayStation/Nintendo pad; layout-aware keys; it uses its own PAD_NAMES and "RT"/"LT").
- core/world/interactable.gd:59 and core/items/gear_runtime.gd:368: `OS.get_keycode_string(...)` -> `InputSetup.key_name(k)`
  (UI-13: the one layout-aware namer).
- core/cine/cine_stage.gd:81 "Hold [%s] to skip" names the keyboard key to a pad player: use
  `InputSetup.live_label("interact", Settings.using_pad, "E")` and `Foot.style(_hint)` as opening_shot.gd now does.
- core/world/realm/discovery_banner.gd:37 comment "The Journal's own banner (ui/codex.gd) asks the same": that banner is gone.
- Docs (integrator): ARCHITECTURE.md / docs that name ui/codex_map.gd or a Journal Map page (docs/world_aaa/spread_log_story.md
  does) and the codex's own region banner.

## Tests to run
`tools/run_tests.sh --quick`, then: rebind_test, robust_test (live_label "V", pad list "A"), wanderer_power_test ("View + Y"),
guide_test (cap label = live_label), lore_codex_test (edited), char_screen_test, ui_r33_test (hotbar), loot_r33_test (shop buy
path), opening_test, quests_r33_test (Objectives), story_test, slots_test, persist_test. Shots: lore_codex_shots,
secret_journal_shot, menu_shots, settings_shot.

## What to look at in the game
- F12 in the Realm: move the mouse with Invert Look on: the lens inverts; Mouse Sensitivity changes it. With a pad: View + A;
  right stick looks, RB/LB rise/sink, triggers zoom, A shoots (the line shows "Kept: photos/..."), B leaves. The controls line
  reads in the pad's words. Esc from the pause menu's Photo Mode on a pad.
- Settings > Interface > Text Scale 150 %: the hotbar's key plates, costs, names and cooldown numbers grow; the stable panel
  grows as a whole.
- The objective tracker (top right): bone and gilt, no blue-grey.
- A stable rail: palette as the other menus; the foot on a pad.
- Shop: E on a ware: the merchant line asks; E again buys. Click Buy: buys at once.
- Gear page on a pad: L3 cycles Sort ("[L3]" on the button); d-pad up to the slot chips filters.
- Journal (J, standalone or in the character screen): no Map tab; Relic lore still opens; foot "[Q] [E] page" / pad's.
- Settings > Graphics > Living Night: hover or focus it: the new tooltip.
- The Count > Chronicle: "Watch 1. ..." lines.
- New Game with a pad in hand: "Hold [X] to skip" (PlayStation: "Square") at the bottom right, never cut off.
- Rebind Move Forward's pad button to a paddle: the left stick still walks forward after a relaunch.
