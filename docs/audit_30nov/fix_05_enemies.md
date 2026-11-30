# Fix log 05: enemies and bosses (fixer, 30 Nov 2026)

Source: /home/claude/audit_reports/05_enemies_bosses.md. Godot NOT run (another agent runs the game from this tree).
Each .gd edit checked with `gdparse`; `tools/lint.sh` baseline before: exit 0, "calls=528 has_method=231 private_get=38 round_comments=851".
Ownership change mid-task (coordinator): world/areas/** (ossuary.gd, oss_hall.gd) moved to the world/map fixer: not edited here.

## Findings

- EN-1 (Anchoress unkillable) DONE. Verified: phase III set `_sig = 0`, and the only increments were phase-1-only (Swing,
  Toll) and phase-2-only (Undertow), so `phase_floor` held her at 1 HP. Now `_sig = BossKit.SIG_NEEDED` on entering III,
  as the Abbot's burn. core/enemy/anchoress.gd (phase III branch of _physics_process). The per-boss "dies without
  test_no_floor" test is a zz/ file: see Needs from others.
- EN-2 (last words freed) DONE. Verified: `_on_killed` -> `_hide_bar()` freed the emote layer the same tick the boss's
  `_die` wrote the line. core/world/boss_arena.gd: `_hide_bar(keep_words)` keeps the emote layer when a line is showing;
  `_on_killed` passes true; `_physics_process` ticks the fade while not active and frees the layer when it has run out;
  `_show_bar` frees any lingering layer first. Covers Aurel's "dead" line (AurelLines.fight -> BossKit.emote -> arena.emote).
- EN-3 (death clip frozen at 1.4 s) DONE. core/enemy/clip_rig.gd: new `death_len()`. core/enemy/enemy.gd: `_fall_for`
  (set in `_die` from the ClipRig's death clip, min 1.4 for procedural rigs) replaces the 1.4 cap in `_tick_dying`;
  a boss now lies (fall + 1.0 s) then dissolves over 2.5 s; a grunt's dissolve starts at max(0.85, clip - 0.45)
  (a 1.9 s clip: 1.45 s), still 0.95 s long. `const ClipRigScript` (not ClipRig: five boss scripts declare that name,
  and hierarch_voice.gd already has a `_fall_t`, so the new var is `_fall_for`).
- EN-4 (walk-out, heal, resume) DONE. Verified the two arenas had no gate. Read the ground: the terrace skirt blends
  16 m over 24 m (smoothstep, ~45 deg at its steepest, gentler at the stretched east/west ends; the wanderer walks 46 deg,
  player.gd:224) and the Crown's siege bank is a 2.1 m Gaussian hump with the palisade only on two north arcs
  (layout_q.gd siege rings, realm_pois_west_marches.gd `_siege_line`), so a gate at one mouth or at the four breaches
  would not close either floor. core/world/boss_arena.gd: inner class `RingWard` (a ring of the seals' light-veil
  panels, ward_veil.gdshader, one StaticBody3D of box segments and one mesh, built at its first close from rays to the
  ground, 2 m outside the arena radius on the floor's own scale, i.e. inside LEAVE) with close/reopen/release, and
  `enclose(tint)` which adds it to `gates`. Wired: realm_pois_east_marches.gd (amber) and realm_pois_hierarch.gd (pale
  blue; the old "no seal" comment updated). Belt-and-braces: `_tick_rest` (TickPhase, 0.5 s) — while a fight is held,
  a wanderer standing in a kindled fire's light (`LightGrid.is_fire`, the rest test) resets the fight (`_reset`: the
  boss re-staged at full health and phase I), toast "<title> is whole again. The dark rested while you did." Applies to
  all five arenas.

- EN-5 (fire is a free turret) DONE. Verified: melee CHASE gave up at `_lit_t > 2.5` (walk home calm 3.5 s) and
  `Spitter.can_cast` was false then, Chanter's sigil needed an unlit wanderer. core/enemy/enemy.gd: `_siege_t`
  (SIEGE_HOLD 8 s) set in `_provoke` when a blow lands while the wanderer stands in light (`LightGrid.is_lit`,
  wardproof as `_tick_lit`), shared with every packmate in ALARM_R (not only the idle ones), refreshed by each blow,
  counted down with the other timers; the Lantern-Ward siege branch in CHASE now also holds for `_siege_t > 0` (melee
  wait at the light's edge, `_light_barrier` keeps them out). core/enemy/spitter.gd `can_cast` and its ward give-up,
  core/enemy/chanter.gd sigil gate: cast while `_siege_t > 0`. An unprovoked, sheltering wanderer still sees the dark
  give up (unchanged path). Not changed: core/life/encounters/elite_penitent.gd:29 (not in my files) still refuses a lit
  wanderer.
- EN-6, EN-7, EN-15: skipped (decided: other fixers). See Needs from others.
- EN-8 (one template) DONE.
  * Own base melee string per boss, set after `BossKit.embiggen` (which gives all five windup 0.7 / arc 70 / lunge 6 /
    recover 0.8): Thornwarden quick raking double swipe (0.55 / 85 / 7.5 / 0.7, chain 1 at 50 %, gap 1.0); Bone Abbot
    slow wide crozier rake + backhand (0.9 / 110 / 3.0 / 1.0, chain 1 at 35 %, gap 1.4); Anchoress anchor brought
    straight down (1.0 / 40 / 2.5 / 1.2, no chain, gap 1.3); Speaking Crown two-fisted hammer (1.05 / 45 / 2.0 / 1.15,
    no chain, gap 1.6); Warden gliding palm flurry (0.6 / 60 / 9.0 / 0.6, up to 2 more at 60 %, gap 1.2). The gap is
    now used by bosses (EN-13).
  * Shared chanter-ward dropped from two bosses: the Thornwarden's Thornspeaker is gone (`speakers()`, the half-damage
    `_absorb`, the song arcs, the "your blows are halved" emote; Call of the Stones is two Briarlings). The Crown's
    Cantors no longer reduce its damage: while one sings, every edict is also voiced from it as a narrower cone at the
    wanderer (a crossfire on the Crown's own verb, its red drawn over the same 2.2 s, `by` the Crown so a phase change
    takes it back); `cantors()` returns the singers flagged `crown_cantor` at the call. The Abbot's Choir is kept (his
    phase II is named for it). The Warden's Acolytes never warded him (Chanter's shroud skips bosses): unchanged.
  * Thornwarden staged: phase I is the pounce (signature), its claws and the Lash (a guard against hugging its flank);
    the Volley (always five lanes now), Snare, Storm, Mending and Call of the Stones are phase II only and arrive one
    at a time (`_phase_two_in`: volley +0, snare +6, mending +11, storm +19, stones +27 s), on both the intermission
    and the no-room path. Ruan's attunement (it weakened the removed Thornspeakers) now holds the henge open 15 s
    longer (`_knot_time()`), emote "The ward-stones hold. The henge is slow to close."
- EN-9 (the body is not the tell) DONE within the "no new clips" rule.
  * core/enemy/clip_rig.gd: `TELLS` + `tell_as(kind, dur)`: each special plays its own clip from the shared library at
    its own pace (howl for a spit, a lob, a sigil, a toll, a brood; sprint in place for a charge; turn_r / turn_l for a
    dart or a slip; land for a dive; the windup and its hold for a throw, slam, clang, hurl) and holds a whole-body lean
    on a spring (`_tick_lean`, applied over the flinch's rock in `animate`, sign taken from model_yaw): pitched forward
    0.4 rad over a charge, 0.3 into a dart (rolled 0.3 to the side), rocked back 0.2-0.32 for a spit/lob/hurl/throw,
    bowed 0.16 over a shroud, etc. Spit, lob and hurl, whose kinds play no blow at release, throw a strike as the tell
    ends (`_release`; cleared by the kind's own strike and by a stagger, so a broken tell throws nothing).
  * core/enemy/enemy.gd `special_tell(kind, dur)`: typed (ClipRig -> tell_as, HunchRig / QuadRig -> their coil), so the
    kinds dropped a has_method + call each. Wired: spitter (spit / lob), quiller (throw), chanter (sigil, shroud, slip),
    tollman (toll, clang), gaunt (dart), cinder_caster (hurl, plus embers off its hands), husk and its kin Ossuant /
    Bulwark (slam; charge, plus dust pawed up), burrower (dive), brood_mother (brood). The Pilgrim's rise already had its
    own (sunk and bowed, then rising): unchanged.
  * Guardians (core/life/encounters/guardians.gd): every champion has one trait (GUARDIANS "trait"), run by the inner
    class `Trait` on a child of the guardian while it fights (it sleeps or is staged with it), each told on the ground
    first and named over it the first time: quake (ring round it: Stonewright, Castellan), rot (a festering pool where
    it stands: Cap-Mother, Ash-Sow, Hollow-Witch), blink (a tear at your flank 0.6 s before it steps out of it: Pale
    Stalker, Scarecrow), pull (a ring round you, then the water drags you toward it 1.4 s, no blow: Drowned Deacon,
    Reed-Reeve), graves (three discs, one under you: Sexton, Barrow-King, Cairn-Warden), vigil (its escort shrouded,
    half damage, threads of light to each, while it stands: Vigil-Keeper, Precentor), volley (three lobbed globs: Sedge-
    Mother), ember (a lane of molten bronze: Bell-Founder), frenzy (struck three times in 2 s, a ring of fury round it,
    6 s cooldown: Tithe-Knight, Water-Bailiff), bellow (rings for one of its kin, three at most: Eighth Ringer). The
    Brood-Mother keeps her own script. Damage is the guardian's tier-scaled strike_gloom times 0.7-1.0 (pool 0.12 a
    half second).
  * What true new clips would need (Blender work, tools/blender/aaa_anim.py library, both archetypes unless noted):
    spit (head and chest thrown back, a forward snap, 0.6-0.7 s, contact at the snap), lob (a two-handed heave over the
    head, 0.7 s), throw (soldier: a javelin draw held, then the throw, 0.85 s draw), sigil_raise (staff raised two-handed,
    held loop, then driven down), shroud_channel (bowed, a hand out, a loop), slip (a crouched sidestep-vanish), slam
    (both fists overhead, a ground smash, 0.85 s contact), charge_start (a pawing coil, loop) and charge_run (head down),
    dart (a low coil and spring, gaunt), toll_ring (a bell swung overhead, three peals, loop), clang (a bell swung
    across), hurl (a two-handed underarm hurl of a burning mass), rise (a buried body clawing up, 1.15 s, pilgrim),
    shield_rush (bulwark, shield-first run). Each with its contact time in the clip table so the kinds can time their
    zones to the frame, as the bosses' own clips are.
- EN-10 (invisible floors) DONE, generically. core/enemy/boss_kit.gd: `FLOOR_HOLD` 6 s; `absorb` stamps
  `floor_held` [floor, ms] the first time a blow is turned at a floor; `phase_floor` returns 0 once that floor has
  held 6 s. A hugging wanderer sees "warded" for at most 6 s per phase, then the phase moves on.
- EN-11 (tuned harness): not mine (zz/combat_strip.gd). See Needs from others.
- EN-12 (text instructions) DONE in my files. Boss emotes: Thornwarden "halved" line gone; Abbot "Silence them" ->
  "The Choir sings over him.", "keep to the stone that stands" and "Break the three Tallies." cut; Crown "a third less"
  -> "take up the edict", "the one soft place" -> "the throat in it glows" (the glowing throat is the cue), the Toll's
  and Verdict's how-to clauses cut; Warden "The lit pylons are the lee" cut (lee_marks lights them). `BossKit.warded_hit`
  no longer emotes "Your blows ring off it: <hint>" every 12 s nor pops the hint (spark, note, "warded" stay; the bar
  tag keeps the hint as UI state). Tutorial hints shortened, numbers out: bolt_chip, bulwark, brood, nova_marks,
  break_windup, interrupt. Kept as they read diegetically: weak_point, ossuant_heap, tollman. Abbot intermission: one
  message a beat (transition line; the Tallies' rising is an emote at `_sink`, the extra toast and emote are gone).
- EN-13 (grunt behaviour on bosses) DONE. core/enemy/enemy.gd: `_ward_ally` is never set for a boss (so `_guard()` and
  `_ward_engaged()` are off for the Husk-based Crown, Warden and Abbot); bosses now take the attack gap: after a strike
  a boss within strike_range + 1.5 stands (wish zero, facing you) for its `attack_gap` instead of looping.
- EN-14 (no ground sense) DONE for drops, lava and patrol legs; deep water not felt.
  * core/enemy/step_up.gd `ledge(body, want)`: one ray LOOK 0.9 m ahead every fourth physics frame (cached in a meta between):
    no floor within DROP 2.6 m, or ground below the rift's lava line (RealmLayout.LAVA_Y + 0.6) from above it (not in the
    Ossuary, whose pit and the Well lie lower), is a lip. core/enemy/enemy.gd `_move`: a non-boss stops at the lip.
    Deep water is not felt: the depth test needs RealmLand's water map (realm_land.gd has no class_name; preloading it into
    the enemy chain would load the realm builder in world-free tests).
  * The boxed-in hop: a stuck foe now hops only in its first 0.9 s stuck, then sidesteps until NavAssist's existing
    no-headway balk lets the chase go (it hopped three times a second until then).
  * The 8 m below-home teleport is unchanged (a chase downhill would trip a lower one); the ledge stop makes it rare.
  * Patrol legs: core/enemy/enemy_spawner.gd `_fair_round` / `_leg_ok` at settle time (cached with the camps' settle picks,
    whose key includes the code's fingerprint): each leg of a round felt in 3 m steps on SpawnRules' ground tests (water
    over WADE, a lip over LIP_DROP, steeper than MAX_SLOPE, lava; a road or a crowded spot is fine); a stop whose leg in
    fails is dropped; a round under two stops is none (the pawn holds its post; `_walk_patrol` is already guarded).
- EN-16 (density, dressed empty camps): density NOT changed (the 40 % cut is Luke's 22 Nov request, camp_thin.gd header).
  The empty camps' fire and bedrolls are laid by core/world/realm/camp_dress.gd (not mine): core/enemy/camp_thin.gd now
  has `dropped_ats(camps)` (works on a deep copy, deterministic) for the dressing to lay those camps cold. See Needs.
- EN-17 (loose ends) DONE except what is noted.
  * Code-built boss bodies DELETED after checking: `tools/code_graph.py who` on each showed only the five boss scripts and
    each other; grep over .gd/.tscn/.tres/.py/.sh/.txt found only comments (tools/blender/vb_*.py docstrings,
    core/npc/dwarf_look.gd, villager_boss_rig.gd) and unrelated names (a "CrownBody" node in site_south_marches.gd, a
    `thorn_body` var in site_wood.gd); no uid:// reference to any; no zz test uses them; all five AAA sets
    (art/models/bosses/<dir>/<dir>_gear_albedo.jpg) and vb_*.glb are in the repo and not excluded by export_presets.cfg.
    Removed: core/enemy/{abbot_body, anchoress_body, crown_body, warden_body, thorn_body, beast_body, boss_body,
    beast_rig}.gd and their .uid (1,453 lines). Each boss's last-resort branch is now a loud `push_error` and a bare
    `attach_rig()` (HunchRig), so a missing model still gives a fightable boss. villager_boss_rig.gd stays (ClipRig uses
    its FX_CODE; the boss scripts' `is VillagerBossRig` tests are now always false), its two comments updated.
  * `RESPAWN` in enemy_spawner.gd: the audit is partly wrong. A seal guard KILLED is `sealed_dead` and never returns, but
    one freed without a kill (unmade, freed) is rescheduled by the slot sweep (enemy_spawner.gd ~:712) with RESPAWN.
    Kept; its comment now says so.
  * `hp = max/2` in nine kinds' `_init` (wretch, crawler, husk, bulwark, gaunt, burrower, ossuant, leaper, pilgrim) ->
    `hp = float(max_hp)` (`_ready` overwrote it anyway).
  * "Gloom" on Wound damage: BRIAR_GLOOM (henge_raid.gd), SHORT_GLOOM and TOLL_GLOOM (bone_abbot), UNDER_GLOOM
    (anchoress), STORM_GLOOM (thornwarden), SKY_GLOOM (warden) -> *_WOUNDS (only in-file uses; no test reads them); the
    Mite header and the Abbot's two "costs Gloom" lines say Wounds. `strike_gloom` (a field read across many files owned
    by other fixers) is kept and documented as Wounds at its declaration. Not changed: bone_abbot.gd:26 "a fall throws you
    back up for Gloom": the fall's cost is in world/areas/ossuary (not mine, not checked).
  * The Abbot's count made consistent and number-free where quest picks change it (intermission "One more. One more.",
    phase IV "And you make one more.", death "And one.").
  * BossKit header now lists all five bosses' signatures; BossArena.HOLDS names all four that could be required.
  * boss_themes.gd header ("three great ones"): core/life/wildlife (not mine). See Needs.
- EN-18 (unshown second fan) DONE. ascended_warden.gd: `_aim_second()` draws a fresh cone at the wanderer when III's
  second volley is queued and makes it `_fan_cone` (so `_track_fan` tracks it, not the first volley's held cone, which
  had been swung off its own orbs); both volleys fly along `_fan_yaw`; the second's six orbs sit at -25..+25 deg (the old
  +5 deg offset put the seventh at +35, outside the 33 deg cone).
- EN-19 (Aurel's ph2 line) DONE. `_descend` schedules `AurelLines.fight(w, "ph2")` 3.5 s later (by instance id), only if
  he is alive, not ascended, phase 2: after the descent's own emote, so neither overwrites the other.
- EN-20 (Crown Choir lies in III) DONE via EN-8 (no reduction in any phase; the line says what the Cantors do).
- EN-21 (Undertow lees) DONE. anchoress.gd: `_under_lees` stored at the cast (the drawn holes use them); `sheltered()`
  tests them while set; `_under_lands` tests them (`sheltered_at_cast`) and lets them go.
- EN-22 (attuned skips the intermission) DONE. bone_abbot.gd `_intermission`: ends early only when
  `left == 0 and not _tallies.is_empty()` (they have risen and all are broken).
- EN-23 (Bone Rain bar) DONE. `_bone_rain` casts for RAIN_TIME (the fall); the dust's 5 s is its own linger zone.
- Line notes done: anchoress dead `eid`; terrace ellipse now from the arena (`_arena_r`, `_arena_ds` read at the pull);
  her lantern light (and the Warden's halo, the Abbot's reliquary light) through `LightPolicy.apply_fade`; Warden
  duplicate Eclipse emote hoisted; `asc_end` computed once; ascension target away from the arena's mouth (`_asc_dir`
  from BossArena.gate) instead of a fixed -9 z; Crown doc lines over `_rite` put back over their functions; Crown
  Cantor count by a flag, once an edict (no longer every blow); `hp_segments` whole notches (`roundf`); `_exit_tree`
  and BossArena's hold end a cast as ended, not interrupted (no HUD "INTERRUPTED" flash); the interrupt hint's
  "counts as 2 after the chip" jargon gone; Thornwarden header matches the code, Lash under-body test uses the body's
  keep-out radius (`foot_r` + 0.3; 1.6 never came true), the snare's pounce lands in the ring's middle (`_snare_at`,
  cleared if no pounce comes), the henge's close wound takes `dmg_mult` and the evade test and says "the henge closes on
  you" (not "N on the plate"), slam disc 3.2/5.0 -> 4.6/6.0; Abbot "N on the plate" -> "the count is short by N", the
  floor snap is a rift step (rift fx both ends, interpolation reset), the tithe's `r.strike()` on a Variant goes through
  `_rite(&"", 0.0, "strike")` (checked), the double message at the Tallies' rising is one emote.
- Line note skipped: enemy.gd (and gaunt.gd, boss_frame.gd) read Player's private `_yaw`: Player has no public yaw and
  player.gd is not mine. See Needs from others.
- WAN-5 (coordinator, from 04_wanderer.md: Nova "unmakes shades" but does nothing) DONE. Verified: shade.gd
  `take_hit` only flinched; only the two Nova scripts strike a shade with the Player as `from` (bolts pass the bolt;
  staff, knives, peal, storm reach Enemy nodes only). core/enemy/shade.gd: a Nova hit calls `note_shade_unmade()`
  (the 2 s hold before the next) and `dissipate(true)`: torn outward on the Nova's violet (ring, burst, "scattered"),
  not the light's implosion. With the Gloom still full it gathers again after the hold unless the wanderer reaches a
  light: the Nova buys the run, only light ends it.

- Camera fixer's needs (fix_02_camera.md, "Enemies / arena fixer"), relayed by the coordinator:
  * CAM-29 DONE. Verified: `_begin` showed BossTitle before `Cine.boss_intro`, so the card drew over the first-time scene's
    first shots. core/world/boss_arena.gd: `_title_due` set before `on_engaged`; the card shows at once when no scene is
    up (BossFrame's rise, the same frame as before, after on_engaged instead of before it), else from `_tick_emote` the
    tick the scene is gone (`Cine.scene_up()` false: handed back, or skipped). `emote()` and the emote queue also wait on
    `_title_due`, so the boss's opening line still follows the card. Cleared on a kill and a reset. core/enemy/boss_title.gd
    header no longer assumes BossFrame. I used the public `Cine.scene_up()` rather than the scene's `shot_started`
    (`Cine.boss_intro` returns a bool, and the only handle on the instance is the private `Cine._active`): the card comes
    at the hand-back, one of the two moments the camera fixer named.
  * CAM-12 DONE. zz/boss_intro_shots.gd (assigned to me for this by the coordinator): TIMES now run to 10.6 s
    (0.2 ... 5.0, 6.2, 7.2, 8.0, 8.8, 9.6, 10.6: CineLib's boss scenes are 7.0-7.2 s of shots, then a 1.1 s give-back,
    then the 3 s card) and each frame logs `t`, yaw, `scene` (Cine.scene_up) and `card` (BossTitle up).

- Systems fixer's needs (fix_11_systems.md), relayed by the coordinator:
  * core/enemy/rares.gd: a rare pays `ItemDB.scaled_ash(int(d.ash), "rare")` (0.5 of its table); the x2 at tier 3+ is gone.
  * core/enemy/enemy_status.gd: "Enraged" shows only when `dmg_mult / ng_dmg > 1.001` (director.gd:832 sets the meta).
  * Their tier changes noted: nothing in my files assumes a top tier of 6 (hp_segments, guardians' `_scale` and the trait
    damage all read the tier's own numbers); boss zones scale with `dmg_mult` (BossKit.zone), so the Deeper Night's +20 %
    a cycle reaches them.

## Not done (said plainly)

- EN-9's true clips: Blender work (listed under EN-9). The lean's sign assumes the shared bodies' model_yaw (PI for the
  archetypes); I could not see it: if a kind leans the wrong way in play, flip `- _lean.x * cos(model_yaw)` in clip_rig.gd.
- EN-14: deep water is not felt by the chase (see EN-14).
- EN-16: density untouched (Luke's call); the cold empty camps need camp_dress.gd (below).
- core/enemy/villager_boss_rig.gd (449 lines) is now reached only for its FX_CODE (ClipRig) and as an always-false type
  test in the boss scripts: moving FX_CODE into clip_rig.gd and deleting the file is a later, separate step.
- Nothing was run. Every check above is a code read plus `gdparse`; `tools/lint.sh` at the end reports one failure, in
  core/world/mount/horse.gd (another fixer's file), none in mine (it had several in other fixers' files mid-way too).

## Needs from others

- Tests (zz/, not mine except boss_intro_shots.gd, which the coordinator gave me):
  * zz/r30_design_test.gd:104-105 asserts "a spell from the wanderer does not unmake it" (`take_hit(1.0, p)`): with WAN-5
    that is the Nova and it now scatters the Shade. Assert `shade._dying` after it, and test `unmake_by_light()` on a
    fresh Shade.
  * zz/raids_r34_test.gd:284-305: the Thornspeaker is gone (EN-8) and `speakers()` with it (a call to it is now a script
    error). Check instead that Call of the Stones raises Briarlings (meta display_name "Briarling", summoned_by
    "thornwarden") and that a 4.0 blow takes 4.0 while they live.
  * zz/combat_qa_test.gd:78 requires the `ward_emote` meta: `warded_hit` no longer emotes (EN-12). Drop that clause.
  * zz/raids_r34_test.gd "the pull is announced (a boss title)": when the first-time scene plays under the harness, the
    card now waits for its hand-back (CAM-29); the check may need to wait for `not Cine.scene_up()`. Not verified whether
    the scene plays there.
  * zz/raids_r34_test.gd walk-out hold (teleport to radius + 12 m out of the henge, then 1.5 s): if that point lies in a
    kindled fire's light, the new rest reset (`BossArena._tick_rest`) resets the fight and the "room frozen" / "resumes"
    checks fail. Not verified; move the point out of fire light if so.
  * New, wanted (EN-1, EN-2, EN-4): one headless fight per boss through every phase WITHOUT `test_no_floor` that asserts it
    dies (floors now give way after 6 s held, so steady damage passes them); a check that the arena's emote label is in
    the tree and shows the death line 1 s after the kill; for r37_anchoress and r37_hierarch, the RingWard
    (`arena.get_node("RingWard")`) closes on the pull (its body's collision_layer set), opens on a hold, a reset and the
    kill, and a held fight resets when the wanderer stands in a kindled fire's light.
  * EN-11: zz/combat_strip.gd `--tuned` setting `Acts.force = 1`, so the captures fight the shipped (Act-tuned) bosses.
- Wanderer fixer (core/player, core/skills, ui):
  * A public `view_yaw()` on Player: core/enemy/enemy.gd `_circle`, gaunt.gd:105 and boss_frame.gd read `_p._yaw`.
  * WAN-5 follow-through: player_vitals.gd:244's hint ("only those unmake it") and the Nova's lines (skill_nova.gd:4/20,
    ui/growth.gd:1399, "unmakes shades"): the Nova now scatters a Shade for a breath; only a fire or a Ward ends it.
- World fixer: core/world/realm/camp_dress.gd: lay the camps in `CampThin.dropped_ats(<the camp table>)` cold (no fire
  light, bedrolls kicked over), not lit with no one at them (EN-16). world/areas/ossuary: bone_abbot.gd:26 says a fall into
  the Uncounted Deep costs Gloom; if oss_hall's catch wounds, that header line should say Wounds (not checked).
- core/life/encounters/elite_penitent.gd:29 (not mine): it still refuses to cast at a lit wanderer; for EN-5, cast when
  `_siege_t > 0.0` too.
- core/life/wildlife/boss_themes.gd header: "a composed theme for each of the three great ones" with IDS holding five.
- Story / acts (EN-6, EN-7 decided elsewhere): from the enemy side, the five boss ids are thornwarden, bone_abbot,
  r37_anchoress, r37_hierarch, ascended_warden; `Events.boss_slain(id)` fires in BossArena._on_killed. Ruan's attunement
  (`QuestBook.attuned("thornwarden")`) no longer weakens Thornspeakers: it holds the henge open 15 s longer; no text in
  core/story describes the old effect (grep "Thornspeaker": only the raids test).

## Tests to run

`tools/code_graph.py impact` over the 38 files I edited reaches 98 zz tests (nearly every world test): run the full
`tools/run_tests.sh`. The ones that fight bosses or foes most directly: boss_test, raids_r34_test, crypt_r34_test,
arena_gate_test, act2_test, acts_test, combat_qa_test, combat_r31_test, combat_r33_test, enemies_r31_test,
enemies_r33_test, enemies_r34_test, enemy_ai_test, enemy_audio_test, encounters_test, spawns_test, camp_tables_test,
r30_design_test, skill_test, floor_fight_test, escort_defend_test, ranged_facing_test, interp_audit_test, cine_lib_test,
talk_frame_test, boss_theme_test. Expected to fail until the test changes above: r30_design_test (Nova on the Shade),
raids_r34_test (Thornspeaker), combat_qa_test (ward_emote). Windowed: `godot --path . res://zz/boss_intro_shots.tscn --
--id=<boss> --out=<dir>` for each of the five (frames to 10.6 s, each logging scene/card).

Full list: act2 acts arena_gate boss boss_theme camp_tables char_screen cine_lib clock combat_qa combat_r31 combat_r33 cover
critD_sound crypt_r34 encounters enemies_r31 enemies_r33 enemies_r34 enemy_ai enemy_audio escort_defend floor_fight flora_r34
fog_tier foley gear gloom_tick grounded guide hearth hearth_tithe horse_course horse_walls interp_audit lamps layout_r34 life
living_realm loot_r33 lore_codex nav_reach nav night_life night_light opening palette path_index persist placement_cache
placement places_r34 progression quest quest_verbs quests_r33 quests_r34 quests_r38 r30_design r36_world raids_r34
ranged_facing realm_lore rebind rebuild rewards ride_sync robust save_recover secret_expansion secrets session_state skill
sky_chain_quest slots sound_rework spawns spell_staging star_crater static_draws storage_save story talk_frame text_director
threshold_walk towns trail_route ui_r33 upward_falls_quest village wanderer_power wayside weather_audio_fix world_map world_poi
world_r30 world_r33 world_react world_sound world_weather (each `_test`).

## What to look at in the game

1. The Anchoress below 35 %: she dies (no endless "warded"). Any boss's death: the body falls through its whole clip,
   lies about a second, burns over 2.5 s; its last words stay in the emote band about 5 s (the Warden's too, before the
   ending). A grunt's fall lands before it burns.
2. The Anchoress's terrace and the Crown's yard: on the pull a ring of veils (amber; pale blue) rises round the whole floor
   in 0.8 s and is solid (no walking, rolling or Rift Step out); it drops on a death, a kill or a walk-out hold. Look at
   where it meets the ground (the terrace rim, the yard's edge), where it passes through the cliff and the colossus's
   body, that no add is shut outside, and the camera against it.
3. Leave any fight (a fall off the terrace), stand in a kindled fire: "<boss> is whole again..." and a fresh fight on return.
4. Shoot a camp from inside a fire's light: melee wait and circle at the light's edge, casters keep casting at you; stop
   for 8 s and they give up and walk home.
5. Thornwarden: phase I only pounces, claws and lashes (if you hug its flank); after the heart, the volley, then about
   6 s apart the snare (its pounce lands in the ring's middle), the mending, the storm, the Briarlings; no Thornspeaker;
   the pounce's disc is bigger. Hugging it at 70 %: "warded" at most 6 s, then the intermission.
6. Crown with Cantors up: each edict also comes as a narrow pale cone from every singing Cantor; its damage is never
   reduced. Its lines no longer tell you what to do.
7. Each boss's ordinary blow looks and times differently (Anchoress slow narrow anchor drop, Crown slow hammer, Abbot wide
   rake and backhand, Thornwarden quick double swipe, Warden gliding flurry), with a breath (about 1-1.6 s) after each.
8. The Warden's phase III double fan: a second cone drawn at you before the second volley; the first volley's red stays
   over its own orbs. Aurel's phase-II line about 3.5 s after the descent from the Ascension.
9. Specials' bodies: a Spitter rears its head back then snaps it forward; a Quiller draws back side-on; a Husk, Ossuant or
   Bulwark charge pitches forward with dust at its feet; a Gaunt coils to one side; a Cinder Caster leans back with embers
   off its hands; a Chanter raises both arms for the sigil and bows over a shroud; a Tollman sways under its bell. Check
   the lean goes the way described (see Not done).
10. Guardians: each names its trait once over its head ("the ground heaves", "the dead reach up" ...) and shows its red
    first; the Vigil-Keeper's and the Precentor's escorts glint (shrouded) with threads to it.
11. A foe chasing you to a cliff stops at the lip; a boxed-in one hops once or twice, not three times a second.
12. The first pull of each boss: its name card comes after the intro scene hands back, not over the shots; later pulls
    show it at once.
13. A Nova that reaches the Shade: "scattered", an outward violet burst; with Gloom still full a new one gathers about 2 s
    later.
