# Fix log 04: the wanderer (fixer, 30 Nov 2026)

Source: /home/claude/audit_reports/04_wanderer.md (+ the coordinator's HUD items UI-1 / UI-2 / UI-32 for the pad).
Godot NOT run (another agent runs the game from this tree). Each .gd edit checked with `gdparse`; `tools/lint.sh`
baseline before: "calls=528 has_method=231 private_get=38 round_comments=851".

## Pad layout (final; for the UI fixer's glyphs). Source of truth: the header of `autoload/input_setup.gd`

Plain buttons (the fight):

| Button | Action (InputMap name) | Was |
|---|---|---|
| RT | Skill 1, Rift Bolt; the staff chain up close (`skill_bolt`) | same |
| LT | Skill 2, Ember Lance (`skill_lance`) | same |
| RB | Staff Strike: tap light, hold heavy (`staff_strike`) | Nova (no pad heavy at all) |
| LB | Guard, hold; its first instant parries (`guard`) | Ward (guard only as B while locked + stick idle) |
| Y | Skill 5, Rift Step (`skill_step`) | same |
| A | Jump (`jump`) | same |
| X | Kindle / Talk / Use (`interact`) | same |
| B | Dodge Roll (`dodge`) AND Slide (`slide`): one press; at a run (unlocked) or in the air it is the slide, else the roll | slide (rolled when slow/locked); dodge had no pad button |
| L3 / R3 | Sprint (latch) / Lock On (a right-stick flick while locked moves the lock) | same |
| D-pad up | Skill 3, Umbral Nova (`skill_nova`) | Character |
| D-pad down | Skill 4, Lantern Ward (`skill_ward`) | Journal |
| D-pad left | Minimap: near / wide / off (`minimap`) | Tasks |
| D-pad right | Next Target (`target_next`) | Kindling |
| View (hold) | Show Objective (`show_objective`), and the menu layer while held | same (objective only) |
| Menu | Settings (`toggle_settings`, fixed) | same |
| Share | World Map (`world_map`, second binding, where the pad has one) | same |

Menu layer: hold View, press:

| Chord | Action |
|---|---|
| View + D-pad up | Character (`inventory`) |
| View + D-pad down | Journal (`codex`) |
| View + D-pad left | Tasks (`quest_log`) |
| View + D-pad right | Kindling (`kindling`) |
| View + Y | World Map (`world_map`) |
| View + X | Call Your Horse (`mount`) |
| View + B | The Count (`tally`) |
| View + A | Photo Mode (`photo`) |
| View + RB | Gear (`gear`) |

How it works (verified by reading the code I wrote; Godot not run): the chords are pad-button events on device
`InputSetup.LAYER_DEVICE` (60), so the InputMap never matches them from a real pad. While the hold is down and the world
runs (not paused), `InputSetup._input` takes the plain actions on the layer's buttons out of the InputMap (and releases
them, so the polling code sees no jump or Nova under the hold), and re-sends each press as a chord
(`Input.parse_input_event`, deferred); the menus' existing `event.is_action_pressed("world_map")` etc. match it. Hold up
(also caught while paused; InputSetup is now PROCESS_MODE_ALWAYS): everything goes back. Rebinding: the Controls page
captures a button for a layer action and `rebind()` makes it a chord (the hold itself is refused); saved as
`{"t":"btn","c":N,"l":1}`; `event_name()` writes a chord as "View + Y" (so `live_label`, `KeyCap` and `pad_text` get it).
A chord never clashes with the same plain button (different device in `event_to`). Rebinding Show Objective moves the hold.

For the UI fixer (not my files): `ui/key_cap.gd` should draw "View + Y" as two caps; `ui/settings_bindings.gd:73-77`'s
Dodge / Staff Strike / Guard pad cells now read B / RB / LB from the InputMap; a HUD legend while View is held (the
chords above) would teach the layer (pillar 3 would rather a radial than a sentence); menus that closed on their own
d-pad button on a pad (Character, Journal, Tasks, Kindling) still close on B. `ui/growth.gd:427,452` read
`skill_nova` as "previous page": on a pad that is D-pad up now, but the cursor branch (`ui_up`) comes first there, so
the d-pad still moves the cursor (read at growth.gd:444-452).

## Target power curve (worked from the constants; Godot not run; no crits, no Resonance spend)

Assumptions: power P from the Kindling as the audit's table (start 1.00, L5 gate 1.21, L18 gate 1.90 with cooldown x0.70,
full L25 2.16 with x0.58); depth is regional and night one stops at tier 6, the Deeper Night at 9 (EN-7, done by the
systems fixer: fix_11_systems.md section 0); defence is the systems fixer's growth, matched here: +4 Wounds and +1 Breath a
level (kindling.gd), the vestment's base stat is Wounds (6 + 2 a level x rarity: Worn 6 .. Umbral 38), Wounds and Breath
affixes. (My first plan had a separate "fortitude" share; it is dropped: one growth, theirs, and no hook without a writer.)

| | Before | Target / now |
|---|---|---|
| Rift Bolt, held, cold / hot | 4.76 / 3.17 dps x P; heat after 2.0 s, unseen | same per hit; heat after 1.5 s and shown (hotbar ring, orb light) |
| Plain bolt's burst on bystanders | 100 % of the blow | 40 % (MagicBolt.SPLASH); the Lash, Lance and riposte still burst whole |
| Staff chain (sustained up close) | 3.73 dps, never scaled | 4.68 x P, 6.1 x P with the finisher eating 2 Marks; heavy 3.5-7.5 x P |
| Rift Storm per cast | 0.8 / 0.68 / 0.58 = 2.1 | 3.0 / 2.55 / 2.2 = 7.7 x P (Thunderhead 1.5 a foe) |
| Shade Knives per cast | 5 x 0.6 = 3.0 | 5 x 1.5 = 7.5 x P |
| Founder's Peal per foe | 1.0 | 2.5 x P (carillon 1.1 a ring) |
| Rift Tether hook | 0.5 | 2.0 x P (Haul shock 1.5) |
| Umbral Well collapse | 1 + 0.5 a Mark | 2.5 + 1.0 a Mark x P (shards 2.0) |
| Bound Shade dart / Last Breath | 0.5 / 2 + 1 a Mark | 1.0 / 3 + 1.5 a Mark x P (13 a cast, 17 with Keen Eyes) |
| Umbral Nova (stock) | 1 + 1 a Mark | 2 + 1.5 a Mark x P (the Kindling's tuned Nova: request) |
| Thornwarden (300) at L5 gate | 52 s cold / 78 s hot, bolt only | about 44 s (bolt 5.2 + Nova 1.1 + Storm 0.5 dps) |
| Ascended Warden (760) at L18 gate | 55 / 82 s | about 41.5 s (bolt 11.6 + Nova 3.2 + Storm 1.2 + Shade 2.3 dps) |
| Full growth (L25) vs Thornwarden / Warden | 16 / 40 s cold | about 12 s / 31 s: out-levelled, he is a power |
| Blows to hollow at a gate | Thornwarden 5.1, Warden 4.1 (big 3.2) | Thornwarden about 5.8 (155 Wounds: L5 + a Kindled vestment, my arithmetic); Warden 5.0 (big 3.9, the systems fixer's): the great ones stay dangerous |
| Blows from the night's trash | 4.8 at the start; 4.35 from a tier-6 wretch at L18 | 4.8 at the start; 7.0 (wretch) / 5.4 (husk) at L25 in a tier-5 country (systems fixer); Deeper Night 1, L28, tier 8: 5.7 / 4.4 |
| Breath | 100, flat | 100 + 1 a level (130 at L30) + affixes: more rolls and guards before winded |

## Findings (each re-read in the current code first; "file" = where the change is)

- **WAN-1** done (my side; the rest done by the systems fixer). Staff x power (core/player/staff_arts.gd `power()`,
  `_land_blow`); stock spells x power (core/skills/skill.gd `spell_power()`, skill_bolt/lance/nova); Breath's hooks
  documented and clamped when the max drops (core/player/stamina.gd). Regional tiers, +4 Wounds / +1 Breath a level and
  the Wounds vestment are in kindling.gd / gear_db.gd / tiers.gd (fix_11_systems.md section 0, read).
- **WAN-2** done. staff_arts.gd: `claims_primary()` false when winded or `Settings.staff_up_close == false` (the option itself
  is the settings owner's); "no breath" at most every 0.6 s (`_say_no_breath`); blows x power, base 1.5/1.5/2.9,
  Cudgel 0.9 a Mark, heavy 3.5-7.5; `staff_up` (10 Hz, physics tick) and ui/hotbar.gd `_bolt_slot()` show the staff
  taking the trigger (the slot shows the staff, "STAFF", violet rim).
- **WAN-3** done (my side). core/skills/skill.gd `min_recovery()`, skill_step.gd (`step_evade + 0.35` floor, applied in
  SkillBook.try_cast whatever cuts the cooldown); player_evasion.gd: a step does not reopen an open window, the body
  re-forms after `step_reveal`. Kindling's displayed cooldown: Needs.
- **WAN-4** done (my side). magic_bolt.gd SPLASH 0.4; learned spells raised (table above): skill_storm.gd, skill_knives.gd,
  skill_peal.gd, skill_tether.gd, umbral_well.gd, bound_shade.gd, skill_nova.gd (RING_DMG/MARK_DMG); skill_book.gd
  HEAT_AFTER 1.5. Text and the tuned Nova: Needs.
- **WAN-5** verified changed already: core/enemy/shade.gd:533-547 (enemies fixer, 30 Nov) now has the Nova (from = Player)
  break the Shade apart for 2 s; only light ends it. My side: skill_nova.gd blurb says exactly that; player_vitals.gd
  shade hint kept true ("Only light ends it"). My routed spells pass the Player only to foes (FoeIndex / ENEMY group),
  never to the Shade (it is in Groups.SHADE only), so they do not unmake it. ui/growth.gd:1399 text: Needs.
- **WAN-6** done. wanderer_clips.gd `hit(dir, amount, heavy_at)`: heavy at 40 or 30 % of wounds_max (character_rig.gd
  `hurt_react` passes it); the heavy clip's legs follow only as he stands (`_layer(..., lower)`, the planted cast's rule);
  running, it is upper-body only. Wretch 25, husk 32, Thornwarden 27 are light now.
- **WAN-7** done. hotbar.gd ember ring on the bolt slot from `SkillBook.heat()` (burns when `is_hot()`); the orb light runs
  hot and unsteady with it (CharacterRig.heat, written by SkillBook; character_rig.gd and wanderer_gear.gd lines).
- **WAN-8** done, with UI-1/UI-2/UI-32 (pad layout at the top). Player: B is dodge and slide (player.gd dodge read,
  player_locomotion.gd `slide_takes_press`); the old "B held while locked" guard removed (staff_arts.gd, locomotion).
- **WAN-9** done. Borrowed poses cleared (tether, well, familiar, peal, storm, knives); skill_book.gd no longer poses a second
  time over the spell's own (the bug); wanderer_clip_spec.gd: peal/storm/knives have their own names, standing in on
  cast_nova / cast_lance / strike_a until cast_peal/storm/knives are authored (Needs); character_rig.gd CAST_LEN.
- **WAN-10** not mine: done by the systems fixer (fix_11_systems.md, read).
- **WAN-11** not mine: done by the systems fixer (fix_11_systems.md, read).
- **WAN-12** done. skill_book.gd ARENA_GLOOM 0.5 in a live boss fight (`Player.in_boss_fight()`, the vitals' 4 Hz look);
  player.gd FIGHT_GATHER comment corrected.
- **WAN-13** done (my side): Peal, Storm (+Thunderhead), Knives (+Barrage), Tether hook and Haul shock, Kindled Rift
  (magic_bolt.gd), Splinter, Well shards, all through CombatState.strike from the wanderer. Tuned Nova echo / fallback and
  the Step's shock: Needs.
- **WAN-14** done (my side): stock spells honour `UpgradeDB.live.power` (levels count even before the tuned scripts swap
  in); the swap itself (ranks and Paths before the first gear) done by the systems fixer.
- **WAN-15** done (my side): the rig's lantern line multiplies by the light's meta `gear_energy` (character_rig.gd,
  wanderer_gear.gd). GearRuntime and GloomWorld must use the meta: Needs.
- **WAN-16** done: a slide-hop's boost costs Stamina.HOP (else a plain jump) and stops at sprint x1.4 (was 1.7); a slide
  starts at most at sprint x1.4; a slide counts as a sprint for the Gloom (player.gd, player_locomotion.gd, player_vitals.gd).
  Needs a play check (the audit could not prove chaining).
- **WAN-17** done. skill_book.gd PRESS_BUFFER 0.15 (`press`, `_tick_buffer`); a charge only if its key is still down.
- **WAN-18** done. player_vitals.gd `on_evaded`: eased dip scaled by Settings.impact_scale.
- **WAN-19** partly. Game clock `Player.now()` (physics time): hurt grace, riposte, perfect dodge, staff parry relock
  (`_clock`), stock bolt chain window. Left on the wall clock with a reason: the kill chain and Ward II's boost (ui/unit_frames.gd
  counts both down on the wall clock; ward_aura.gd writes the boost), the Slip Lash (progression), Combo's 5 s readout feed.
  Needs.
- **WAN-20** done (my side): Player.hitstop, `_wait`, `_waiting`, SkillBook._now removed (no callers: grep); hotbar no longer
  polls the legacy stubs (kept for combat_r33_test); RES_MEND (RES_GLOOM kept as an alias for the test); HARD_HIT,
  on_hurt, BLOCK_COST, FALL_GLOOM -> FALL_WOUND, lava comments say Wounds. Other files' gloom names and SKILL.md: Needs.
- **L-1** done (lantern_ward.gd: dome laid deferred with the extended life; rise, flicker and pulses on `_age`).
- **L-2** done (skill_peal.gd `_stroke_fx(from, fwd, ...)`).  **L-3** done (umbral_well.gd: settles on the ground, holds at an edge).
- **L-4** done (combat_state.gd `nova_burst`: line test, FoeIndex).  **L-5** done (DoT ticks `crit: false`).
- **L-6** done (Surge hint "strikes harder"; header says Wounds mended).  **L-7** done (Storm, Tether from the wanderer).
- **L-8** done (skill_tether.gd + grapple.gd `haul()`: a drag through move_and_slide; blocked = recovery back to 1 s + "no clear line").
- **L-9** done (player_casting.gd: the ring follows the lock, judged on the physics tick; Perfect x1.15 reach; stops on
  the first body short of a full charge).  **L-10** done (ChargeOrb/Halo no longer built).
- **L-11** done in mine (vitals, stamina, grapple, targeting LOS); gear_runtime.gd: Needs; player_camera.gd is the camera fixer's.
- **L-12** done (assist via FoeIndex).  **L-13** done.  **L-14** done (one guarded branch).  **L-15** done (print_verbose).
- **L-16** done (respawn clears riposte, its cooldown, the Slip Lash meta).
- **L-17** skipped: the hidden body's build also makes the staff, orb, light and lantern nodes the clip runtime rides
  (character_rig.gd `_equip_default`), and the fallback needs it; splitting it blind, with no measured cost, risks the staff.
  Needs a measured build cost (Godot run) first.
- **L-18** done (orb_core.gd tints the model's WA_Orb through wanderer_look.gd `tint_orb`; a later model picks it up from
  the player's meta in wanderer_clips.gd).
- **L-19** no change: default_loadout.gd's header already says legacy is for A/B renders (zz/move_char_shot, zz/move_shots).
- **L-20** decided: every Lance keeps Kindled Rift (power); the Cinder Core's text must drop the line: Needs.
- **L-21** done (Splinter only off a bolt that struck, x power, through CombatState).  **L-22** done (Lodestar, Splinter,
  the staff's fallback scan, Well/Shade/Peal/Thunderhead scans via FoeIndex).  **L-23** done (one ring mesh per shape,
  one material, instance transparency fade).  **L-24** done (capped turns, STRIKE_FACE_MAX 20 rad/s).
- **L-25** done (timers counted in Player._physics_process before the early returns).
- **L-26** not mine (gear_drop.gd): Needs.  **L-27** done (combat_text.gd: mending summed, `_last_wounds`).
- **L-28** done (hotbar dead branches and helpers gone).  **L-29** done (`Icons.draw(ci, ...)`).
- **L-30** decided and documented at character_rig.gd `animate`: kept as the load-failure fallback, not to be grown.
- **L-31** guard break: the body reels (staff_arts.gd `just_broken`, player_vitals.gd forces the heavy reaction). Crawl: no
  clip exists and authoring is not mine: Needs.
- **L-32** skipped: swimming is a feature, and water depth lives in realm_land.gd (not mine); not checked.
- **L-33** not mine (gear_runtime.gd, gear_panel.gd): Needs.

## Asked by other fixers (verified in the code, then done)

Camera fixer (fix_02_camera.md "Needs from others"):
- **CAM-10** done: `Player.input_locked` (player.gd). While true: no stick wish or sprint (a scene's `debug_drive` still
  walks him), no dodge, jump, slide or hang reads, `_unhandled_input` returns at once (no mouse look, use, lock), the
  stick look in `_process` is zero, `skills_locked()` / `skills_locked_for_arts()` true (no cast, strike or guard), the
  horse's jump is not read (player_mount.gd), the ledge hang reads nothing (player_traversal.gd). Physics, gravity, the rig
  and the camera run. Verified: core/cine/cine.gd:287-300 sets and clears it by that name.
- **CAM-23** done: a near-lens pixel dither on every WA_ material of the model (wanderer_look.gd NEAR_GONE 0.3 / NEAR_FULL
  0.7, StandardMaterial3D `DISTANCE_FADE_PIXEL_DITHER`, set once on the per-instance duplicates at setup) and the same
  discard in core/player/wanderer_cloth.gdshader (perspective views only, so the moon's orthographic shadow keeps the robe).
  No per-instance transparency (no alpha pipeline). The hidden procedural body (robe_wave.gdshader) not touched.
- **CAM-22** done: player_vitals.gd `_face_the_fire()` after the respawn teleport: the view and the body face the brazier
  whose spawn point he stands on (within 4 m), pitch -0.18.
- **CAM-29** done: `pitch_max` 0.6 -> 1.0 rad (player.gd; player_camera.gd shortens the boom toward it, by its own code).
- **CAM-30** done: world/main.tscn's SpringArm x 0.5 -> 0.95, spring_length 4.4 -> 3.7, Camera fov 58 -> 54 and h_offset 0.12
  added, the values player.gd / player_camera.gd / Settings.fov (54) apply at run time (text edit of those lines only, no
  rebake); player.gd `kick()` comment says the shake channel.

Systems fixer (fix_11_systems.md):
- **SYS-4** Ward drain capped: lantern_ward.gd `drain_cap()`: half the Gloom the dark gathers over the Ward's own recovery
  where he stands (24 s x 0.75/s -> 9; Close Watch 17 s -> 6.4), between 4 and 25 (was 25 every cast).
- **SYS-10** Path capstone hooks (keys for paths_db.gd's fx; written into UpgradeDB.live by the systems fixer's runtime):
  - `"ward_mend"` (float, Wounds a second; suggested 3.0) for **Edda's Hands** (h_edda): the wanderer standing in his own
    Ward's light mends (lantern_ward.gd `_tick_mend`, in half-Wound steps). Text: "Your Lantern Ward's light mends 3 Wounds a
    second while you stand in it."
  - `"door_kept"` (bool) for **What the Door Kept** (r_door): the first spell (not the bolt, not a second step) within 1.5 s
    of a Rift Step costs no Gloom and recovers in half the time (player_evasion.gd `_capstones`, skill_book.gd `_door_kept`,
    the Combo word DOOR KEPT). Text: "The first spell you cast within 1.5 s of a Rift Step costs no Gloom and recovers twice
    as fast."
  - `"step_stride"` (float, seconds; suggested 2.0) for **The Forty-First Stone** (w_first): after a Rift Step he runs 25 %
    faster and the run costs no Breath for that long (player.gd `stride_until`, STRIDE_MULT). Text: "After a Rift Step you
    run a quarter faster for 2 s, and the run costs no Breath."

## Needs from others (exact)

Systems fixer (core/life/progression/**, core/items/**, core/life/encounters/tiers.gd):
1-2. DONE by the systems fixer (fix_11_systems.md section 0: +4 Wounds, +1 Breath a level, Wounds vestment, affixes).
   New for them: put the three capstone keys into paths_db.gd's fx with the texts given under "Asked by other fixers"
   (h_edda `ward_mend` 3.0, r_door `door_kept` true, w_first `step_stride` 2.0), replacing or beside their percentages.
3. DONE by the systems fixer (WAN-14: tuned skills from level 1 or the first Path step).
4. kindling.gd step cooldown (WAN-3): floor `s.cooldown` at `p.step_evade + SkillStep.OPEN_GAP` so the number the
   Kindling shows matches what the SkillBook enforces.
5. progression/skills/nova.gd (WAN-4/13): ring damage `SkillNova.RING_DMG + SkillNova.MARK_DMG * marks` (Tally: +0.5 a
   Mark on top); `_echo` and the no-combat fallback through `CombatState.strike(e, dmg, &"umbral", p)`.
   progression/skills/step.gd (WAN-13): the arrival shock through CombatState.strike; line 8's "takes 3 Gloom off you"
   -> "mends 3 Wounds" (WAN-20). Slip Lash (`slip_lash_until`, step.gd and bolt.gd) on `Player.now()` (WAN-19);
   progression/skills/bolt.gd chain window on `SkillBolt._clock(book)`; fx/ward_aura.gd `boost_until` on `Player.now()`
   together with ui/unit_frames.gd (below).
6. upgrade_db.gd texts (honest spell text, WAN-4/L-20): Peal "takes 1 damage" -> "2.5 damage"; Well "1 damage, +0.5 per
   Mark" -> "2.5 damage, +1 per Mark"; Bound Shade "0.5 damage and a Mark" -> "1 damage and a Mark", Last Breath "2 damage"
   -> "3 damage"; Kindled Will "+10% damage from every spell" -> "... every spell and the staff"; Cinder Core: drop "An
   Ember Lance on a Marked foe kindles the Marks (Kindled Rift)" (every Lance does it); the Prism/Lodestar lines unchanged.
7. DONE by the systems fixer (WAN-10: gates to 4, "of the great ones"). Still open as a design call: Nova taught at the
   first seal rather than the first great one (Marks have no payoff but the staff's finisher for all of Act I).
8. DONE by the systems fixer (WAN-11: both are hidden places' rewards in the Rift now).
9. gear_runtime.gd (WAN-15): `apply_look` sets `light.set_meta(&"gear_energy", 1.0 + 0.04 * r)` (1.0 with no glass)
   instead of writing `light_energy`; L-11: its 0.6 s tick on TickPhase; L-33: guard salvage/reforge of worn, named and
   legendary pieces. gear_drop.gd (L-26): the pull toward the wanderer only along the ground (a ray to him, no floors).
10. DONE by the systems fixer (EN-7: regional depth, night one capped at 6, the Deeper Night to 9).

UI fixer: ui/unit_frames.gd:460,466 read `_player.now()` for `boost_until` and `_chain_until` once the writers switch
(WAN-19); ui/growth.gd:1399 Nova line "breaks a Shade apart for a moment; only light ends it" (WAN-5) and the place lines
of WAN-11; ui/key_cap.gd and settings_bindings.gd for the pad (top of this log); a Settings option `staff_up_close` (bool,
default true; StaffArts reads `Settings.get("staff_up_close")`) under Controls: "Staff strikes up close" (WAN-2 M).
Visuals fixer: core/world/gloom_world.gd:109 multiply the lantern energy by `_lantern.get_meta(&"gear_energy", 1.0)` (WAN-15).
Camera fixer: player_camera.gd:427 `_pass_t` on TickPhase (L-11), if not already done.
Clip author (core/enemy/aaa_clip_data_own.gd, enemies fixer's file): author cast_peal, cast_storm, cast_knives (picked up by
name, no code change) and a move_crawl clip (L-31); then add `&"crawl": &"move_crawl"` to wanderer_clip_spec.gd MOVES.
Docs: .claude/skills/umbral-player/SKILL.md:38 "each kill drains 6" -> "each kill mends 6 Wounds"; "Lava Hollows on
contact" -> "Lava wounds and throws you back" (WAN-20); the 91 gloom-named Wound fields outside my files (strike_gloom etc.).

## Tests to run

All of zz/ (Player and SkillBook reach ~110 tests: `tools/code_graph.py impact core/skills/skill_book.gd`). The direct ones:
combat_r31_test, combat_r33_test, combat_qa_test, skill_test, progression_test, spell_staging_test, enemies_r31_test,
enemies_r33_test, r30_design_test, hearth_test, rebind_test, robust_test, guide_test, char_screen_test, world_map_test,
interp_audit_test, and the new zz/wanderer_power_test (world-free: pad layout, chords, power, poses, splash, Step gap).
Expected numbers I changed (these asserts will fail until updated; I may only add tests):
- zz/combat_r31_test.gd:203 "the sweep lands 1.2": now 1.5 x power (StaffArts.CHAIN[0][1]); :222 and :232 still pass (more).
- zz/skill_test.gd:800 "Toll: one stroke, twice as hard" expects 2.0 +- 0.6: now 5.0 (DMG 2.5 x 2).
- combat_r33_test :212/:221 keep passing (a press inside the lock is held, not refused-and-shaken; `queued_slot()` stays -1).

## What to look at in the game

- On a pad: B rolls when walking / locked and slides at a run; LB guards (parry on the first instant); RB strikes, held
  RB draws the heavy; D-pad up Nova, down Ward; hold View and press Y for the map, X for the horse, B for the Count.
- Hold the trigger: an ember ring fills round the bolt slot and the orb's light flickers hot at 1.5 s; let go 1 s.
- Walk into a foe: the bolt slot shows the staff ("STAFF") as the trigger turns; winded, the trigger fires bolts again.
- A wretch's rake while running: the upper body flinches, the legs keep running (no skating); standing, a 40+ blow staggers all of him.
- Rift Step spam with every cooldown cut: he re-forms after 0.1 s each time and cannot chain the untouchable window.
- A scene or framed talk: he cannot be moved or turned, but lands and breathes; the camera against a wall: the robe
  dissolves in a fine dither instead of filling the lens; hollowed: he wakes facing the fire; look up: 57 degrees.
- The Ward: drains about 9 Gloom a cast, not 25.
- The learned spells kill things now: Storm through a gaunt pack, Knives, the Well's collapse, a Peal cone.
- Rift Tether on a great one: a drag, not a cut; with a wall between, "no clear line" and the 1 s recovery.
- A Long Wick ward: the dome lasts the whole 10 s, and pulses from the start.
- Sitting at a fire: gold "+N" pops as the Wounds close.
- A slide-hop chain: stops at 10.5 m/s and costs Breath.
- The staff core: the orb itself takes the core's colour on the model.
