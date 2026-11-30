# fix2_patcher (round-2 patcher, 30 Nov)

Applies /home/claude/audit_reports/sweep/needs_round2.md (20 items) in /home/claude/wt_code. No Godot run, no commit.

## Items

1. DONE. core/audio/cue_router.gd `_poll_room`: open when `_room_door and not had_door`, close when `had_door and not _room_door`,
   nothing otherwise. Also: the 2 s "door" gate was spent on every zone change even when nothing played (so a real door within
   2 s of a doorless change was silent); it is now spent only when a door plays.
2. DONE. Interpretation: the second action gets a second key cap of the same interact key (the hold is on that key; on a pad it
   is the pad's button art, the same `KeyCap.for_action("interact", pad)` cap at 40 px that the first cap uses), then the words
   "Hold: <alt>" (26 px, QUIET, a step under the first action's 30 px LANTERN). Round the second cap a ring: a dim track
   (KeyCap.DIM 5 px + a faint lantern line) and a LANTERN arc that fills clockwise from the top as the key is held, 0..1 over
   Interactable.HOLD_ALT (0.5 s). A 22 px gap stands between the first action's words and the second cap.
   - core/player/player_interaction.gd: `const HOLD_SEP` (the "      hold: " joiner, now named once) and `hold_k()` (public
     accessor, 0 when nothing is held).
   - ui/hud.gd: `_prompt_gap`, `_prompt_alt_cap` (rebuilt per prompt like `_prompt_cap`), `_prompt_alt`; `_on_hint` cuts the
     words at HOLD_SEP; `_draw_hold_ring`, `_hold_ring_tick` (in `_process`; a player lookup and a redraw only while a second
     cap is up, the redraw only when the fill moves). A pad with nothing bound to interact gets no caps and the words alone.
   - core/world/interactable.gd: the HOLD_ALT comment said the prompt shows "hold: ...": now says what is drawn.
3. DONE. core/npc/keg_scenes.gd: `const TickPhase`, `_poll = TickPhase.first(self, 0.5)` in `_ready`, `TickPhase.next(_poll, 0.5)`.
4. DONE. tools/fast_tests.txt: `quest_migrate` appended (one bare name per line; run_tests.sh adds zz/ and _test.tscn).
5. DONE. Checked the step kinds in quest_chains_regions*.gd / favours2.gd / doors.gd against the L4 table before writing (they
   match). docs/r39/story_depth.md: B1 (the template is history, the shapes differ, the lantern walk / choice / turn-in stay),
   B7 (payoffs folded into quest_chains_doors.gd: choice, the night after, the door's answer, one turn-in; saves re-opened by
   quest_migrate), the fourth wave's regions2 line, the "four doors" chains line (no separate payoff task). docs/STORY.md 4d: it
   has no "regions' long tasks" heading; 4d (the doors) now says the payoffs are part of the doors and the regional / favour
   tasks no longer share a template. docs/QUEST_DEPTH.md: new section "The regional and favour tasks' shapes (30 Nov, ST-11)"
   with the 17-row table and the doors' sequence.
6. DONE. Grepped the whole tree (zz/, project.godot, .tscn, .cfg): only player.gd:323, fire_road.gd:264, input_setup.gd. Dropped
   the player.gd branch and the fire_road.gd test, and `_ensure("release_mouse")` (a dated one-line note stays in its place).
   Saved bindings skip actions that do not exist (input_setup.gd `has_action` checks), so an old settings file is safe.
7. DONE. core/skills/skill_book.gd `action_label`: `InputSetup.first_event(action, "pad"/"key")` then `InputSetup.event_name`;
   the d-pad keeps its short plate words in `PAD_SHORT` (event_name says "D-pad up", too long for a slot's plate). The old
   `PAD_NAMES` (only used here) is replaced by `PAD_SHORT`. Visible change: sticks read L3/R3 (were LS/RS), a PlayStation pad's
   hotbar reads Cross/Circle/L1/R2..., a Nintendo pad's B/A/ZR..., triggers by family. Only caller: key_label (same file).
8. DONE. core/world/interactable.gd `prompt_key`: keys via `InputSetup.key_name`, and the pad branch via `InputSetup.pad_name`
   (it had its own Xbox-only table; Xbox still reads "X", so zz/robust_test's `on_pad == "X"` holds on a headless run with no
   pad). core/items/gear_runtime.gd `_gear_key`: `InputSetup.key_name`.
9. DONE. core/cine/cine_stage.gd: `const Foot`, `_hint_pad`, `_skip_words()` (live_label of the device in hand + Foot.style),
   called at build and from `show_hint` when the device changed. Also: the hint was a 15 px label placed at a fixed left edge
   (x -220 from the right) that a long name ("Hold [Triangle] to skip" at Text Scale) ran past the screen's edge; it is now
   right-aligned and grows leftward from the corner, as opening_shot.gd's.
10. DONE. core/world/realm/discovery_banner.gd:37: the comment says the Journal's banner is gone (checked ui/codex.gd's header).
11. DONE. Only two docs name them: docs/world_aaa/spread_log_story.md:33 (a record of the spread: a parenthesis that codex_map
    is deleted since 30 Nov, nothing else touched) and docs/THE_NIGHT.md (sheet 126 "Marks, and a second map": a "Since 30 Nov"
    paragraph saying it was settled the other way; :3441 and :3445 said the journal map redraws when opened: corrected / cut).
    ARCHITECTURE.md names neither.

(Coordinator, 18:40: the patcher stopped at a usage limit during item 13. Its edits to realm_reaches (MARCH_BOUNDS spread,
the dead shape() copy removed), realm_landscape, terrain_benches, realm_wayside (nav seams off RealmNav, the chasm's box) and
scale_pilot were checked by reading: every MARCH_BOUNDS reader now asks world points of the spread rect, and the landform
itself is land_q's frozen copy, which this does not touch. Items 17-19 done by the coordinator (surge_sky col_rift, dwarf
reliefs, threshold _watcher_mats in realm.gd _STATIC_CACHES); item 16 (OAK_C knoll) NOT DONE. realm_wayside trimmed to
1,000 lines for the lint.)
