# 05 Enemies and bosses: audit (read-only, Godot not run)

Auditor slice: every foe kind, AI, telegraphs, placement, the five bosses, arenas, raids, encounters, act gating.
Method: code read and grep, `tools/code_graph.py`, small python counts over the tables. Nothing was run or seen.
Line numbers are from the tree on 29 Nov 2026. "Luke thinks of five acts, one a boss" comes from the user's memory, not the repo.

## 1. Verdict

The enemy code is careful and systemic (tokens, leashes, honest red zones, quest-reactive boss intros, 21 voice sets), but
the bosses fail at the two moments a player remembers: one cannot be killed and none of them dies on screen properly.
The Anchoress is stuck at 1 HP forever in phase III (her signature counter never moves there), an attuned wanderer skips the
Abbot's intermission outright, the Warden's phase-III second volley flies with no red, every great one's written last words
are set on a label freed the same tick, and every death clip freezes at 1.4 s and dissolves at 1.8 s.
Structurally the five bosses are one WoW raid template wearing five skins, two of them gate nothing and make the world
harder for killing them, and the 15 camp kinds animate on two shared 17-clip sets, so the floor paint, not the body, is the tell.

## 2. Findings (most severe first)

### EN-1 (blocker) The Anchoress cannot die: phase III keeps a 1 HP floor for ever
- Player: she is beaten down to 1 HP, then every blow says "warded" and nothing ends the fight. Tamsin's task "The Vow's
  Cell" has a step `cond boss:r37_anchoress` (core/story/quest_chains_story.gd:244) and can never finish.
- Evidence: `BossKit.phase_floor` (core/enemy/boss_kit.gd:636-644) returns 1.0 HP in the last phase until `_sig >= SIG_NEEDED`
  (2, boss_kit.gd:33). `Anchoress._absorb` applies it in every phase (core/enemy/anchoress.gd:151-152). Phase III resets
  `_sig = 0` (anchoress.gd:201). The only increments are `_sig += 1 if phase == 1 else 0` in the swing (anchoress.gd:277),
  inside `if phase == 1` in the toll (anchoress.gd:352-353) and `_sig += 1 if phase == 2 else 0` in the Undertow
  (anchoress.gd:427). Nothing counts in phase III. `BossKit.absorb` then clamps every blow to `hp - floor` = 0
  (boss_kit.gd:562-574). No damage path bypasses take_hit (grep for `.hp -=` / `set("hp"` in core/skills, player, items, life:
  only Tiers/Variants at spawn). Compare: the Bone Abbot sets `_sig = BossKit.SIG_NEEDED` on entering his last phase
  (bone_abbot.gd:358), the Thornwarden counts blooms (thornwarden.gd:622), the Crown verdicts (hierarch_voice.gd:403), the Warden
  fans (ascended_warden.gd:292).
- Why no test caught it: no `*_test.gd` fights the Anchoress or the Crown (only zz/enemy_audio_test.gd loads their scripts; 98
  tests), and every boss test sets `test_no_floor` (zz/boss_test.gd:27, raids_r34_test.gd:328/463, crypt_r34_test.gd:245).
- Fix (S): count the phase-III Swing or Undertow (`_sig += 1 if phase != 2 else 0` is wrong too; simplest: `_sig = BossKit.SIG_NEEDED`
  on entering phase III, as the Abbot does). Then (M) one headless test per boss that drives it through every phase WITHOUT
  `test_no_floor` and asserts it dies.

### EN-2 (major) Every great one's last words are thrown away the tick they are written
- Player: the death lines ("One thousand and ninety-one ... is not counting", "I can stop", "The quiet is enormous", "the wood is
  only wood", and Aurel's last word) never appear; the player gets the generic toast "X falls." For the final boss there is
  no toast at all (boss_arena.gd:455), so the Warden dies in 9.5 s of silence before the ending (core/story/story.gd:593).
- Evidence: each boss `_die` calls `BossKit.emote` then `super._die()` (bone_abbot.gd:220-224, anchoress.gd:482-484,
  hierarch_voice.gd:415-417, thornwarden.gd:634-636; the Warden via `AurelLines.fight(self, "dead")` ascended_warden.gd:196-200,
  core/story/aurel_lines.gd:32-43). Emote writes the arena's label (boss_arena.gd:341-354). `Enemy._die` emits
  `Events.enemy_killed` synchronously (enemy.gd:1860); `BossArena._on_killed` (boss_arena.gd:443-458) calls `_hide_bar()`,
  which `queue_free`s the emote layer and nulls the label (boss_arena.gd:649-657). The kill lands in a physics tick, and the
  tree flushes its delete queue at the end of that tick, before any frame is drawn. `last_emote` is still set, so a test
  reading it passes while the player sees nothing.
- Fix (S): in `_on_killed`, hide only the bar and keep the emote layer until `_emote_t` runs out (free it from `_tick_emote`),
  or emit death lines through `Events.toast` / the narrator. Add a check that the label is in the tree 1 s after the kill.

### EN-3 (major) Every ClipRig death (bosses and the 11 humanoid kinds) freezes at 1.4 s and is dissolved by 1.8 s
- Player: a boss starts to fall, stops in a mid-fall pose, and burns away in under two seconds; there is no body to stand
  over and no settle. The Crown's biggest death beat (its jerk peak at 2.17 s) never plays.
- Evidence: `Enemy._tick_dying` advances the rig only `if _dying < 1.4` (enemy.gd:1928-1929). ClipRig's AnimationPlayer is
  in manual mode (clip_rig.gd:169) and is advanced only in `animate` (clip_rig.gd:605-639), so the death clip stops at 1.4 s.
  `_die` starts the dissolve at 0.85 s and frees the node at 1.8 s, the same for bosses (enemy.gd:1867-1870). Death clips:
  Abbot 2.6 s, Anchoress 2.8, Crown 3.0, Warden 3.0, Thornwarden 2.6 (docs/world_aaa/bosses_aaa.md:161,180,197,216,238);
  shambler and soldier deaths 1.9 s (core/enemy/aaa_clip_data.gd CLIPS).
- Fix (S): for `boss`, animate until the death clip's length, hold the last frame 1 s, dissolve over 2-3 s; for grunts raise
  the 1.4 s cap to the clip length.

### EN-4 (major) Two boss fights can be paused, healed, and resumed: walk-out holds, no gate
- Player: at the Anchoress or the Crown, walk 6 m past the arena rim; the boss freezes with the damage you did, the bar
  goes; walk to the fire (AnchorFire 49 m from the Anchoress, SiegeFire 83 m from the skull), mend to whole, walk back,
  fight on. Every pull becomes attrition with free full heals.
- Evidence: hold at `radius + LEAVE` (LEAVE 6.0, boss_arena.gd:29, 196-198); `_hold_fight` freezes the boss and opens the
  gates (boss_arena.gd:499-511); `_resume_fight` (513-521) restores nothing on the boss. Only `Events.hollowed` resets a fight
  (boss_arena.gd:463-480). Gates exist for the Thornwarden (thorn_henge.gd:311), the Abbot (ossuary.gd:803-804) and the Warden
  (summit_dress.gd:139); none is set for the Anchoress (realm_pois_east_marches.gd:816-823) or the Crown ("No seal on the
  mouth", realm_pois_hierarch.gd:170-182). Light mends wounds (player_vitals.gd:167). Fire positions: realm_bosses.gd
  R34_FIRES "AnchorFire" (316,-165.5), "SiegeFire" (-328.5,124.5); arenas (321,-214.5) and (-309,205.5) (realm_layout.gd:233-238).
- Why it matters: a Souls-like boss is a closed test; this one is a siege with a rest stop. It was a deliberate r35 choice
  (boss_arena.gd:482-487) made when every arena had a gate.
- Fix (M): give both arenas a gate (the terrace's scree mouth; the skull mouth plus yard breaches), or heal a held boss to
  full once the wanderer rests at a fire.

### EN-5 (major) A lit fire is a free turret against the whole camp roster
- Player: stand inside a kindled brazier's 11 m light and shoot: melee foes walk to the light's edge and give up, ranged ones
  never cast. Camps sit 13 m+ from fires, i.e. 2 m+ past the light's edge.
- Evidence: melee: CHASE gives up after `_lit_t > 2.5` and walks home calm 3.5 s (enemy.gd:1214-1218); a blow re-provokes
  (`_provoke` sets `_calm_t = 0`, enemy.gd:451-457) and the next think gives up again; `_light_barrier` keeps them out
  (enemy.gd:1437-1457). Ranged: `Spitter.can_cast` is false at `_lit_t > 2.5` (spitter.gd:160) and Chanter, Quiller, Tollman,
  Cinder Caster, Brood-Mother and two elites stand on the Spitter. Brazier light 11 m (core/world/brazier.gd:6); camp rule
  13 m+ (enemy_spawner.gd:57). PROBLEMS.md:234-240 fixed `_lit_t` for the Spitter family, which made this stronger. Only the
  Lantern Ward is a siege (enemy.gd:1210-1213).
- Fix (M): treat a fire like the ward: foes provoked by a blow from the light hold at its edge (melee) and keep shooting
  (ranged); keep "the dark gives up on you" only for an unprovoked sheltering wanderer.

### EN-6 (major) Bosses 3 and 4 own no act, unlock nothing, and make the world harder (new evidence for PROBLEMS D2/D1)
- Luke's model (from memory) is five acts, one a boss. The code has none: `Acts._compute` reads only the Thornwarden, the
  Abbot and the Warden (core/story/acts.gd:93-108); `ReachState.act()` the two keepers, quests and the Warden
  (core/world/night/reach_state.gd:85-94). The Anchoress and the Crown move neither clock.
- Their trophies are dead items: the Kindling Rites list only thorn_heart, bone_reliquary, abbot_crown, ascension_seal
  (core/life/progression/upgrade_db.gd:178-191); `anchor_stone` is referenced only in item_db.gd:139,151,156; `crown_shard` has a
  `RELIC_FROM` label but is not in `RELIC_ROWS` (ui/growth.gd:55-64), so it never shows in the growth panel.
- Yet a third clock counts them: `Tiers.night_depth = bosses_slain.size() + 2*ng` (core/life/encounters/tiers.gd:117-118), so each
  optional kill deepens every camp in the Realm one tier. Killing them is punished.
- `acts.gd` BOSSES gives them `n` 3/4 and an `after` chain (acts.gd:51-52) that nothing downstream needs (the Warden's arena and
  ward require only the keepers and bells: summit_dress.gd:115-128). PROBLEMS D2 named the Warden skip; it did not name the
  depth penalty, the dead trophies or the missing tests.
- Fix (M): decide with Luke: either make each boss open an act (stage per boss, Warden after all four) or call bosses 3-4
  side bosses, give their trophies Rites, and drop them from `night_depth`.

### EN-7 (major) The difficulty curve saturates: by the fourth boss most of the map is at the top tier
- Tier = region base (0-4) + bosses slain + 2 per Deeper Night, clamped at 6 (tiers.gd:126-128); tier 6 is hp x3, blows x1.6
  (tiers.gd:41-49). Over the 41 regions of REGION_BASE (3 at 0, 12 at 1, 13 at 2, 9 at 3, 4 at 4): at depth 2 four regions are
  maxed, depth 3: 13, depth 4: 26, depth 5: 38 (python over tiers.gd:10-24). The summit (base 4) is at the cap from the second
  boss, i.e. whenever the Warden can be fought. From the second Deeper Night on, NG adds nothing (the table ends).
- The wanderer side: +3 Wounds and +1.5 % spell power a level (docs/r39/combat_fix.md:341, kindling.gd:165). A wretch's blow at
  tier 6 is 25 x 1.6 = 40 against 174 Wounds at level 18: 4.35 blows, worse than 4.8 at the start.
- Fix (M): make depth regional (a boss deepens its own country and its neighbours), extend TIERS past 6 for NG, or count
  only the keepers and the Warden.

### EN-8 (major) Five bosses, one template
- 4 of 5 have "a chanter add wards the boss, kill it first": Thornspeaker (thornwarden.gd:434-441, half damage 107-116), Choir of
  the Count (bone_abbot.gd:566, 580-596), Cantors (hierarch_voice.gd:361-367, a third less 125-131), Gilded Acolytes (all
  `chanter.gd`, ascended_warden.gd:411-418). 4 of 5 have a whole-floor unbreakable cast survived in a lee or a pool
  (Thornstorm, the Tolling, the Undertow, Eclipse/the Sky Breaks). 3 of 5 have concentric rings "stand in the gaps"
  (Bloom thornwarden.gd:609-622, Verdict hierarch_voice.gd:391-403, Requiem bone_abbot.gd:851-875). 3 of 5 have an immune
  intermission with an objective (knots, tallies, pylons). All five share the same base melee set by `embiggen`
  (windup 0.7, arc 70, lunge 6, recover 0.8: boss_kit.gd:470-495).
- The first boss already carries about twelve named mechanics (thornwarden.gd:5-24); `Acts.tune` only halves its health and
  scales its blows (acts.gd:196-203). Souls first bosses teach one verb.
- Fix (L): cut each boss to 4-5 moves with its own verb (the Thornwarden: pounce, lash, storm; the Anchoress: the chain; the
  Crown: sound cones), drop the shared chanter-ward from at least two, give each its own base melee string.

### EN-9 (major) The body is not the tell: two shared clip sets, procedural quadrupeds, 47 stat-only named variants
- 11 humanoid kinds play two archetypes of 17 clips: shambler (wretch, gaunt, pilgrim, husk) and soldier (spitter, quiller,
  cinder caster, chanter, tollman, ossuant, bulwark) (grunt_model.gd AAA table; aaa_clip_data.gd CLIPS). There is no spit,
  throw, ring, slam, charge, dart, rise or shield clip: every special is `telegraph` then `strike` (spitter.gd:140, quiller.gd:138/161,
  chanter.gd:129-211, tollman.gd:217-269, husk.gd:118-167, gaunt.gd:134/155, burrower.gd:76/165, cinder_caster.gd:134). The wanderer
  has 105 clips (aaa_clip_data_own.gd). Crawler, leaper, burrower and mite are posed by `QuadRig` code (quad_rig.gd).
- 29 rares are camp kinds with more health and a scale (rares.gd:274-302); 18 of 20 guardians are a base kind "made champion"
  (guardians.gd:33-77); only the Brood-Mother has its own script. Ten elites do have traits (elites.gd:20-95).
- Fix (L): per-kind special clips (at least the eight specials named above), and one trait per guardian.

### EN-10 (minor) Phase floors are invisible rules
- A phase cannot end until its signature has shown twice (boss_kit.gd:33, 636-644). The Thornwarden's phase-I signature is the
  pounce (thornwarden.gd:170-174), which needs the wanderer 4.5 m+ away (Leaper leap_min, leaper.gd; enemy.gd:1239): a wanderer
  hugging it sits at 70 % being told "warded". The Crown only edicts inside 24 m (hierarch_voice.gd:251) in a 32 m yard.
- Fix (S): one signature, or show the count on the bar.

### EN-11 (minor) What was measured is not what ships
- The combat harness runs under `res://zz/`, where `Acts.gates_on()` is false (acts.gd:62-68) and `Acts.tune` returns early
  (acts.gd:196-199); no harness sets `Acts.force` except acts_test.gd:41. So every boss capture in docs/r39/combat_fix.md fought
  the untuned 600/620/560/640/760 HP and full damage, while the game ships the Thornwarden at 300 HP and x0.7, the Abbot at 465 and x0.85.
- Fix (S): `--tuned` in combat_strip sets `Acts.force = 1`.

### EN-12 (minor) Pillar 3: the fights explain themselves in text
- Nine `Hints.once` tutorials in core/enemy and encounters (bulwark, tollman, weak_point, nova_marks, break_windup, interrupt,
  bolt_chip, brood, ossuant_heap). Boss emotes that instruct: "your blows are halved" (thornwarden.gd:239), "Silence them"
  (bone_abbot.gd:577), "the stone takes a third less from you" (hierarch_voice.gd:248), "The mouth of it is the one soft place"
  (hierarch_voice.gd:277), "The lit pylons are the lee" (ascended_warden.gd:510), "keep to the stone that stands" (bone_abbot.gd:343),
  and `warded_hit` "Your blows ring off it: <hint>" (boss_kit.gd:606). The Thornwarden's own comment says "world cues, not text"
  (thornwarden.gd:102).

### EN-13 (minor) Bosses inherit grunt behaviour nobody designed for them
- Bosses skip the attack gap the CD2 fix gave every foe (`not boss and _atk_cd` enemy.gd:1225; `not boss` 1236): their base melee
  loops windup-strike-recover with no breath.
- The Crown, the Warden and the Abbot extend Husk (role `guard`, husk.gd init) and never reset it; `_guard()` runs for bosses
  (enemy.gd:1223-1224, 1605-1622) and `_ward_ally` is any `support` within 10 m (enemy.gd:1004-1007), i.e. their own Cantors,
  Acolytes and Choir: the boss walks to stand 3.2 m in front of its singer instead of coming at you. Not in any header.
- Fix (S): `role = &""` in each boss `_init`, or gate `_guard()` by `not boss`.

### EN-14 (minor) Chasing has no ground sense
- No ledge, water or lava test in `_move` or `_think` (enemy.gd:1279-1346); a foe that falls is teleported home only once it is
  8 m below home (enemy.gd:869-874); a boxed-in foe hops side to side every third of a second (enemy.gd:1310-1318). Patrol stops
  are checked by SpawnRules but the legs between them are walked straight (`_walk_patrol` enemy.gd:2355-2373; stops
  enemy_spawner.gd:511-520).

### EN-15 (minor) The Deeper Night scales boss health but not most boss damage
- `director._on_boss` multiplies `max_hp` and `strike_gloom` (core/life/encounters/director.gd:826-840); boss zones (most of a
  boss's damage) use `gloom * dmg_mult` (boss_kit.gd:231), which it does not touch. Fix (S): scale `dmg_mult`.

### EN-16 (minor) Density is a blanket cut, and the cut camps stay dressed
- 105 camps / 317 foes in the table (python over enemy_spawner.gd and realm_camps_reaches.gd); 69 / 190 kept (camp_thin.gd:12).
  The playable rect is 1110 x 822 m (realm_layout.gd:14): 0.21 camp foes per 1,000 m2, against the "~1 foe per 1,000 m2" the
  spawner's own comment states as the design (enemy_spawner.gd:55-56). Exploration guards, rares, guardians, tides and ambushes
  add more at a count I could not get without running. The 36 dropped camps keep their fire ring and bedrolls with no one there
  (camp_thin.gd:6-8).

### EN-17 (polish) Loose ends
- `RESPAWN := 10.0 ## a seal camp's refill` (enemy_spawner.gd:5) is dead: seal slots return before `_schedule` (enemy_spawner.gd:724-727).
- About 1,450 lines of code-built boss bodies are unreachable: every boss checks `BossKit.is_aaa` first and all five baked sets
  are in the repo (art/models/bosses/*/*_gear_albedo.jpg; boss_kit.gd:75-77), so the `villager_look` and code-built branches
  (abbot_body 317, anchoress_body 114, crown_body 110, warden_body 109, thorn_body 149, beast_body 107, boss_body 174,
  beast_rig 373) never run, but are preloaded by the boss scripts.
- `hp = 3.0` with `max_hp = 6` in Wretch._init (wretch.gd:9-10), and the same in Crawler, Husk, Ossuant, Bulwark: `_ready`
  overwrites hp (enemy.gd:286). Misleading.
- "Gloom" names on Wound damage: `strike_gloom`, `BRIAR_GLOOM ## Gloom per half second` that calls `take_wound`
  (henge_raid.gd:57, 871), `SHORT_GLOOM` (bone_abbot.gd:69, 773), the Mite header "a nibble of Gloom each" (mite.gd:3), while
  enemy.gd:7 says Gloom is never a foe's damage.
- The Abbot's count is 1,090 at the intro (bone_abbot.gd:126-130), "Eleven thousand and four" at phase IV (bone_abbot.gd:360) and 1,091 at death (bone_abbot.gd:223).
- BossKit header lists signatures for three bosses only (boss_kit.gd:15-21); BossArena.HOLDS names two (boss_arena.gd:26).
- boss_themes.gd header says "a composed theme for each of the three great ones" with IDS holding five (boss_themes.gd:2-3, 22).

## 2b. Line-level findings (appended while reading files in full)

### EN-18 (major) Phase III's second Radiant Fan follows you with no red drawn
- ascended_warden.gd:287-291 queues the second volley 0.55 s after the first with only a cast bar; `_fan` (ascended_warden.gd:371-373)
  locks the aim to the drawn cone except `phase >= 3 and _fans_left == 1`, i.e. exactly that second volley, which flies at where
  the wanderer is NOW (5 degrees offset, line 373). No `_aim_fan`/`SpellFx.danger` is drawn for it. A wanderer who stepped out of
  the first cone is shot outside any zone, against BossKit's own contract (boss_kit.gd:4-5 "nothing a boss does lands outside a
  zone you were shown"). Fix (S): draw a second cone at the new yaw, or lock it to `_fan_yaw` + offset.

### EN-19 (minor) Aurel's phase-II lines never play in the real fight
- `AurelLines.fight(self, "ph2")` (and its bells variant "ph2_bells", aurel_lines.gd:14, 23, 34-35, the payoff of carrying bells)
  is called only on the no-room path (ascended_warden.gd:215-219). The summit always has its room (summit_dress.gd:124-126), so the
  fight goes `_ascend` (no ph2 line) -> `_descend` (ascended_warden.gd:631-663, no ph2 line). With EN-2, two of Aurel's three
  in-fight beats are lost. Fix (S): call `AurelLines.fight(self, "ph2")` at the end of `_descend`.

### EN-20 (minor) The Crown's Choir lies in phase III
- The Choir is summoned in `phase >= 2` (hierarch_voice.gd:238, 245) and its emote says "the stone takes a third less from you"
  (hierarch_voice.gd:248), but the reduction applies only in `phase == 2` (hierarch_voice.gd:126). Header says the Choir is phase II
  (hierarch_voice.gd:15). Fix (S): `phase == 2` at line 245, or apply it in III too.

### EN-21 (minor) The Undertow's safe pools are drawn at the cast and tested at the landing
- Holes are taken from `_lees()` at cast time (anchoress.gd:433-436); `sheltered()` recomputes them from her position at landing
  (anchoress.gd:170-185, 464). Bosses still take knockback in RECOVER (`velocity = steer + _knock`, enemy.gd:1328-1329;
  `knockback()` 1.6 + 0.4 dmg / mass, enemy.gd:494-496), and her mass is the Wretch default 1.0. Under a held trigger the
  tested lee drifts from the drawn one (the GF3 class of bug the r39 pass fixed for melee cones). Fix (S): store the lees at cast.

### Smaller line notes
- anchoress.gd:408 `var eid := get_instance_id()` is never used (dead variable in the Rockfall loop).
- anchoress.gd:404-407 hard-codes the terrace ellipse (1.6, 15.5 m) instead of the arena's `depth_scale` and radius
  (realm_pois_east_marches.gd:816-817); they agree today only by hand.
- anchoress.gd:109-116 adds an OmniLight to the lantern without `LightPolicy.apply_fade` (other arena lights use it).
- ascended_warden.gd:470 and 476: both Eclipse branches emit the identical emote (duplicate).
- ascended_warden.gd:589-592 computes `ASCEND_TIME + (15 if _attuned)` twice.
- ascended_warden.gd:580 the ascension target is `_arena_c + (0, 15, -9)` in world axes, a fixed -9 m on z whatever the deck's yaw.
- hierarch_voice.gd:135-138: four doc lines from three functions stacked over `_rite` (comment of `_howl` and of a removed rig).
- hierarch_voice.gd:176-184 and anchoress.gd:252-262 count adds by string metas ("Cantor", `summoned_by`) over the whole enemy group,
  on every hit in phase II (`_absorb`).
- enemy.gd:688-691 `hp_segments`: pools of 13-19 give fractional notch counts (13 -> 6.5, 15 -> 7.5, 17 -> 8.5), and tier
  scaling lands most husks, bulwarks and leapers there (10 x 1.25 = 13, x1.5 = 15, tiers.gd:41-49): the last notch is half width.
- enemy.gd:1756, 1768 read the Player's private `_yaw` directly.
- enemy.gd:1789-1790 `_exit_tree` ends any cast as INTERRUPTED (`_finish_cast(true, false)`), so a caster streamed out or freed by a
  hold reports `enemy_cast_ended(..., true)` to the HUD (unit_frames.gd:159-163 records it as a break).
- enemy.gd:2240 player-facing hint "a blow that still counts as 2 after the chip" is jargon (the 0.7 bolt tax, boss_kit.gd:32).
- enemy.gd:1928 the 1.4 s rig cap in `_tick_dying` (EN-3).

### EN-22 (major) An attuned wanderer skips the Bone Abbot's whole intermission
- `_begin_intermission` sets `_inter_t = it + 1.6` with `it = INTER_TIME - 10` when attuned (bone_abbot.gd:380-381), i.e. 36.6 s.
  The Tallies only rise in `_sink`, 1.4 s later (bone_abbot.gd:388-392, 419-428). The next tick `_intermission` finds
  `_tallies_left() == 0` and `_inter_t (36.6) < INTER_TIME (45)` and ends it at once, "unfed" (bone_abbot.gd:443, 459-460); the
  `_sink` timer then sees `_inter == 2` and does nothing. The 1.6 s grace was written against INTER_TIME, not against this run's
  length. The attunement is documented as "the count in the mound runs 10 s shorter" (bone_abbot.gd:122-123), not skipped.
- Fix (S): `if left == 0 and not _tallies.is_empty()` (or compare with `it`).

### EN-23 (minor) The Abbot's Bone Rain holds the cast bar 7 s and starves his great rites
- `_bone_rain` casts with `RAIN_TIME + 5.0` = 7 s (bone_abbot.gd:649) and is not gated by `casting()` (bone_abbot.gd:300-303), while
  the Requiem, the Tolling, the Reckoning, the Choir and Raise the Faithful all wait for `not casting()` (bone_abbot.gd:269-292).
  Rain comes every 13 s in III and 9 s in IV (bone_abbot.gd:302): the great rites get a 2-6 s window, and every Sweep, Cage and
  Spike cast inside the 7 s goes unshown (BossKit.cast "goes unshown", boss_kit.gd:748-756). The bar reads "Bone Rain" while
  the crozier sweeps. Fix (S): an unbound zone-life timer for the dust, not a cast.

### More line notes (bosses)
- thornwarden.gd:8 header and :462 say the Thornlash Volley is five lanes; phase I fires three (thornwarden.gd:474).
- thornwarden.gd:283 says the snare "pounces into the middle"; the forced LEAP_PREP (thornwarden.gd:302-306) re-aims at the
  wanderer's predicted position (`_leap_target`, thornwarden.gd:453-456), wherever she walked.
- thornwarden.gd:268 `_dist < 1.6` can never be true for a body whose keep-out footprint is up to 2.4 m (boss_kit.gd:499-532).
- thornwarden.gd:570 the henge's close wounds `16 x left` with no `dmg_mult` (every other Thornwarden blow is x0.7 at Act I,
  acts.gd:49) and no shelter/evade test.
- thornwarden.gd:458-459 the pounce's slam disc is 3.2 m (phase I) for a body about 11 m nose to tail (SCALE 3.8, thornwarden.gd:30);
  EB6 widened the Lash for this reason and left the slam.
- bone_abbot.gd:379, 343 player-facing transition lines carry instructions ("Break the three Tallies.", "keep to the stone that stands").
- bone_abbot.gd:775 and thornwarden.gd:571: player text "N on the plate" is unexplained jargon.
- bone_abbot.gd:797-806 `_keep_on_floor` snaps a 7.5 m boss onto the inner disc with no effect (a visible pop).
- bone_abbot.gd:904-906 calls `r.strike()` on an untyped Variant rig.
- bone_abbot.gd:429 toasts "The Tallies feed him from the chapels." in the same tick as the emote at :387 (two messages for one beat).

## 3. Enemy table (base numbers before tier scaling; camp slots are the table before the 40 % cut)

HP after the r39 doubling; dmg = Wounds per landed blow (`strike_gloom` / `spit_gloom`); tell = windup seconds.
Rig: S = shared "shambler" clips, O = shared "soldier" clips (17 clips each), Q = procedural QuadRig. Weak = weak point.

| kind (file) | base | HP | walk m/s | dmg | tell s | own moves | weak | role | rig | voice | camp slots |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Wretch (wretch.gd) | Enemy | 6 | 3.6 | 25 | 0.42 | 3-rake chain 35 %, feint 22 % | - | flanker | S | hollow | 40 |
| Gaunt (gaunt.gd) | Wretch | 4 | 4.3 | 22 | 0.55 dart | dart lane through you, own token pool | - | flanker | S | gaunt | 35 |
| Risen Pilgrim (pilgrim.gd) | Wretch | 8 | 2.7 | 24 | 0.55 | buried until 14 m, 1.15 s rise | - | - | S | hollow (inherited) | 15 |
| Husk (husk.gd) | Enemy | 10 | 2.35 | 32 | 0.6 / slam 0.85 / charge 0.9 | slam disc, charge lane, guards casters | chest knot | guard | S | husk | 48 |
| Ossuant (ossuant.gd) | Husk | 8 | 2.7 | 28 | 0.55 | heap, reforms at half in 4 s unless Marked/struck | chest (inherited) | guard | O | ossuant | 16 |
| Bulwark (bulwark.gd) | Husk | 12 + shield 6 | 2.0 | 30 | 0.65 / rush 1.0 | front shield, slow turn | inherited | guard | O | bulwark | 15 |
| Crawler (crawler.gd) | Enemy | 4 | 3.4 | 14 | 0.4 coil | hops 3.4 m, pounce 3.5-8.5 m | - | flanker | Q | crawler | 27 |
| Mite (mite.gd) | Crawler | 1 | 4.4 | 5 | 0.3 | swarm pool of 3 | - | swarm | Q (0.5 scale) | crawler | 24 |
| Burrower (burrower.gd) | Crawler | 6 | 3.2 | 18 (x1.2 erupt) | 0.75 erupt | tunnels 4.5-14 m, untargetable under | - | - | Q | burrower | 12 |
| Leaper (leaper.gd) | Enemy | 8 | 4.2 | 28 | 0.5 coil / 0.55 sweep | pounce 4.5-13 m with lead, tail sweep at flank | - | flanker | Q (hound) | leaper | 23 |
| Spitter (spitter.gd) | Enemy | 1 | 2.8 | 10 (lob x1.2) | 0.6 / lob 0.7 | kites 6-10 m, lob over cover | sac | support | O | gurgle | 19 |
| Chanter (chanter.gd) | Spitter | 2 | 2.6 | 14 | 0.5+1.0 sigil | sigil, shroud (half damage on a packmate), slip | hand | support | O | chanter | 17 |
| Quiller (quiller.gd) | Spitter | 2 | 3.0 | 18 | 0.85 draw | 17 m lane, hops back inside 4 m | head | support | O | quiller | 12 |
| Tollman (tollman.gd) | Spitter | 2 | 3.1 | 14 clang | 2.4 ring / 0.6 clang | toll wakes 34 m and hunts past leash | bell | support | O | tollman | 4 |
| Cinder Caster (cinder_caster.gd) | Spitter | 3 | 2.5 | 14 + slag | 1.15 hurl | hurl disc, burning slag 4 s | sac | support | O | cinder | 10 |
| Brood-Mother (brood_mother.gd, guardian) | Spitter x1.7 | 44 | 2.2 | 16 | 1.6 brood | lob pairs, spray, hatches 3 mites, enrage | sac | support | O | brood | guardian only |
| Shade (shade.gd) | Node3D | - | 6.0 | Hollows at 1.8 m | - | born at Gloom cap; only light unmakes it | - | - | own glb + AnimationTree | shade | not a camp |

Reskins: Gaunt and Pilgrim are Wretch AI with one move; Ossuant and Bulwark are Husk; four casters are the Spitter's
kiting AI with one cast each; Mite and Burrower are Crawler. Named variants: 29 rares (stat and scale only), 20 guardians
(18 a base kind scaled 1.35-1.6 with an escort and a half-health call), 10 elites (own trait scripts). Every kind has a death
(ClipRig death clip, HunchRig/QuadRig topple) and a voice set; the Pilgrim borrows "hollow". None is unreachable: all 15
camp kinds stand in REALM_CAMPS and the thinning keeps each region's roster (camp_thin.gd:9-12).

## 4. Boss table

| | Thornwarden | Bone Abbot | Anchoress | Speaking Crown | Ascended Warden |
|---|---|---|---|---|---|
| file / base | thornwarden.gd / Leaper | bone_abbot.gd / Ossuant | anchoress.gd / Wretch | hierarch_voice.gd / Husk | ascended_warden.gd / Husk |
| arena | Thorn Henge raid floor, r 46.4 (henge_raid.gd:31), seal = raid door | Ossuary pit hall, r 36.8, two bone grilles (ossuary.gd:798-804) | cliff terrace, ellipse ~27.8 x 17.4, no gate | skull + siege yard r 32, pull 20, no gate | summit deck ellipse 44.8 x 28, light veil |
| HP (base -> shipped) | 600 -> 300, dmg x0.7 | 620 -> 465, x0.85 | 560 -> 532 (x0.9/x0.85 by quest), x0.95 | 640 (x0.85 if sung) | 760 (x0.6-1.0 by bells) |
| phases | 70 / intermission / 35 | 66 intermission / 33 / 12 | 70 / 35 | 65 / 30 | 65 intermission / 30 |
| moves | pounce, volley, lash, snare, storm, mending, stones, bloom, briars, knots, eruptions | sweep, ring, spikes, Tolling, Reckoning, rain, raise, tithe, requiem, cage, floor falls, choir | swing, double swing, chain ring, toll, rockfall, undertow | edict, double edict, echo, falling crown, choir, toll, verdict | blink, fan, judgement, flare, ascension, gale, eclipse, acolytes, stars |
| adds | Briarlings (crawler), Thornspeaker (chanter) | Uncounted (wretch), Risen Faithful (ossuant), Choir (chanter), Tallies | Walled Hermits (wretch) | Cantors (chanter) | Gilded Acolytes (chanter) |
| weak point | heart-knot | reliquary | lantern | throat | sun-disc |
| gate (acts.gd:48-53) | L5, ilvl 6 + henge seal | after Thornwarden, L9, ilvl 12 | after Abbot, L13, ilvl 17 | after Anchoress, L15, ilvl 20 | Thornwarden + Abbot, L18, ilvl 23, bells |
| reward | Thorn Heart relic (Rite), hoard, 25 ash | Bone Reliquary, Abbot's Crown (Rite), hoard | anchor_stone (unused), hoard, cell chest | crown_shard (unused), hoard, chest | Ascension Seal (Rite), the ending |
| unlocks | stage 3 | stage 3/4, summit ward | nothing structural | nothing structural | stage 6, the Deeper Night |
| intro | name card, BossFrame, first-time Cine, roar, quest-reactive line | same; mitre framed lower | same; bread/name/wall lines | same; sung/broke/left lines | same; the answered bells ring in |
| death | line lost (EN-2), clip frozen (EN-3) | same | same; also unkillable (EN-1) | same | same; ending after 9.5 s |
| music | composed, base+high stems by phase (music_manifest.gd:19-23) | same | same | same | same |
| fight test | raids_r34 (floors off) | crypt_r34 (floors off) | none | none | raids_r34 (floors off) |

Versus a Souls boss: the arena, the name card, the theme and the quest-reactive openings are there; missing are a body that
tells its moves (the floor tells them), a death that plays out, a closed room for bosses 3-4, a damage race (phase floors
and immune intermissions set the length), and a distinct verb per boss.

## 5. What is good

- Honest telegraphs: the melee cone fills to the frame of the blow and the blow tests the cone as drawn (enemy.gd:1524,
  1680-1690); zones carry their safe pools as holes and the shader draws them (boss_kit.gd:249-271); off-screen threat marks.
- Pack AI with real roles: two melee tokens plus swarm and dart pools, flank slots on a 250 degree fan, guards before casters,
  a howl that wakes the camp, flee at a third with allies, regroup after two falls, leash with no heal and a hittable walk home
  (enemy.gd:1168-1277, 1744-1781, 2068-2122, 2249-2320).
- Quest-reactive bosses: the bread, the name, the sung note, the bells carried and rung, attunements all change health,
  lines or mechanics (anchoress.gd:128-149, hierarch_voice.gd:105-122, ascended_warden.gd:178-194, bone_abbot.gd:121-140).
- Audio: 21 voice sets x 8 acts x 2-3 takes, footsteps by body and surface, a scored voice pool (enemy_audio.gd:14-36,
  enemy_bank.gd:6-28); a composed two-stem theme per boss.
- Hitch care: bosses built ahead of the pull and drawn once as a speck (boss_arena.gd:244-325), far idle foes tick one frame in
  four (enemy.gd:810-823), spawn rules shared by every spawner (spawn_rules.gd).

## 6. Not checked

- Nothing was run or seen (Godot forbidden here): feel, timing, readability, camera, the AAA models' look, the clips' motion.
- EN-2's "never drawn" rests on Godot flushing the delete queue at the end of the physics tick, before rendering; not observed.
- Runtime density: exploration guards, rares, guardians, tides and ambushes; whether patrol legs cross water or lips;
  whether any camp ends up on a roof or in a wall after `_camp_move` (zz/spawn_audit exists; not run).
- The wanderer's level and gear curve (PathsDB, gear affixes): how hard each gate really is at the level it asks.
- Henge raid knots/maze/briars, summit raid pylons/stars/gale shelter, the Ossuary hall's sector collapse and catch, line by line.
- The ten elite scripts, guardians' enrage, rares' routes, the encounter director's tides and ambushes, the Kindled Watch.
- The ten Spitter/Husk/Wretch kin files and QuadRig/HunchRig/ClipRig line by line (see the coverage table).
- Whether the gated arenas can be left by a Rift Step through the gate.

## 7. Coverage table

Luke asked for a line-by-line read. In one context I could not read 26,400 lines; this is honest about what was read.
"yes" = every line read; a percentage = that share read line by line, the rest by grep or outline; "no" = not read (sweep needed).

| file | lines | read in full | verdict |
|---|---|---|---|
| core/enemy/aaa_clip_data.gd | 8 | yes | generated; 2 archetypes x 17 clips (EN-9) |
| core/enemy/aaa_clip_data_own.gd | 9 | yes | generated; wanderer only |
| core/enemy/aaa_clips.gd | 133 | grep | not read line by line: another agent should sweep it |
| core/enemy/aaa_grip.gd | 92 | no | not read line by line: another agent should sweep it |
| core/enemy/abbot_body.gd | 317 | no | unreachable fallback (EN-17) |
| core/enemy/anchoress.gd | 484 | yes | BLOCKER: phase III unkillable (EN-1); lee drift (EN-21); dead var :408 |
| core/enemy/anchoress_body.gd | 114 | no | unreachable fallback (EN-17) |
| core/enemy/ascended_warden.gd | 671 | ~75 % (vars, _build 41-148 not) | unshown second fan (EN-18); ph2 lines unreachable (EN-19); last line lost (EN-2) |
| core/enemy/attack_kit.gd | 174 | no | not read line by line: another agent should sweep it |
| core/enemy/beast_body.gd | 107 | no | unreachable fallback (EN-17) |
| core/enemy/beast_rig.gd | 373 | no | unreachable fallback (EN-17) |
| core/enemy/bone_abbot.gd | 1000 | yes | attuned skip (EN-22); rain starves rites (EN-23); best-written fight otherwise |
| core/enemy/bone_mesh.gd | 98 | no | not read line by line: another agent should sweep it |
| core/enemy/boss_body.gd | 174 | no | unreachable fallback (EN-17) |
| core/enemy/boss_frame.gd | 147 | header consts | not read line by line: another agent should sweep it |
| core/enemy/boss_kit.gd | 846 | ~80 % (spike meshes 299-420 not) | solid shared kit; floor rule is the root of EN-1/EN-10; embiggen gives all five one melee (EN-8) |
| core/enemy/boss_look.gd | 171 | no | not read line by line: another agent should sweep it |
| core/enemy/boss_title.gd | 66 | no | not read line by line: another agent should sweep it |
| core/enemy/brood_mother.gd | 203 | header | not read line by line: another agent should sweep it |
| core/enemy/bulwark.gd | 162 | header | not read line by line: another agent should sweep it |
| core/enemy/burrower.gd | 204 | header | not read line by line: another agent should sweep it |
| core/enemy/camp_thin.gd | 151 | yes | works as written; leaves 36 dressed empty camps (EN-16) |
| core/enemy/chanter.gd | 245 | header | not read line by line: another agent should sweep it |
| core/enemy/cinder_caster.gd | 162 | header | not read line by line: another agent should sweep it |
| core/enemy/clip_rig.gd | 836 | grep (collapse, animate, manual mode) | manual AnimationPlayer (EN-3) |
| core/enemy/crawler.gd | 53 | yes | fine; procedural QuadRig |
| core/enemy/creature_mesh.gd | 422 | no | not read line by line: another agent should sweep it |
| core/enemy/crown_body.gd | 110 | no | unreachable fallback (EN-17) |
| core/enemy/enemy.gd | 2409 | ~90 % | careful base AI; light give-up (EN-5), 1.4 s death cap (EN-3), no ground sense (EN-14), bosses skip gap/guard (EN-13) |
| core/enemy/enemy_body.gd | 909 | no | not read line by line: another agent should sweep it |
| core/enemy/enemy_rest.gd | 56 | no | not read line by line: another agent should sweep it |
| core/enemy/enemy_spawner.gd | 962 | ~55 % | dead RESPAWN seal branch (EN-17); patrol legs unchecked (EN-14) |
| core/enemy/enemy_status.gd | 65 | no | not read line by line: another agent should sweep it |
| core/enemy/enemy_weak.gd | 32 | no | not read line by line: another agent should sweep it |
| core/enemy/foe_index.gd | 88 | no | not read line by line: another agent should sweep it |
| core/enemy/gaunt.gd | 193 | header | not read line by line: another agent should sweep it |
| core/enemy/grunt_model.gd | 199 | ~40 % | 11 kinds on 2 archetypes (EN-9) |
| core/enemy/grunt_skin.gd | 280 | no | not read line by line: another agent should sweep it |
| core/enemy/hierarch_voice.gd | 417 | yes | Choir text lies in III (EN-20); no gate on its arena (EN-4); untested |
| core/enemy/hunch_rig.gd | 253 | outline | not read line by line: another agent should sweep it |
| core/enemy/husk.gd | 221 | ~55 % | read in part; nothing beyond the findings above |
| core/enemy/kin_look.gd | 294 | no | not read line by line: another agent should sweep it |
| core/enemy/leaper.gd | 101 | yes | fine; tail sweep reads well |
| core/enemy/mite.gd | 66 | yes | header says Gloom (EN-17) |
| core/enemy/nav_assist.gd | 295 | no | not read line by line: another agent should sweep it |
| core/enemy/ossuant.gd | 136 | yes | good mechanic (heap); fine |
| core/enemy/pilgrim.gd | 221 | header | not read line by line: another agent should sweep it |
| core/enemy/pose_smooth.gd | 100 | no | not read line by line: another agent should sweep it |
| core/enemy/quad_rig.gd | 308 | outline | not read line by line: another agent should sweep it |
| core/enemy/quiller.gd | 181 | header | not read line by line: another agent should sweep it |
| core/enemy/rares.gd | 435 | ~25 % | 29 stat-only reskins (EN-9) |
| core/enemy/realm_camps_explore.gd | 8 | yes | fine |
| core/enemy/realm_camps_reaches.gd | 88 | yes | data; fine |
| core/enemy/shade.gd | 785 | header only | not read line by line: another agent should sweep it |
| core/enemy/skin_tex.gd | 121 | no | not read line by line: another agent should sweep it |
| core/enemy/spit_orb.gd | 166 | no | not read line by line: another agent should sweep it |
| core/enemy/spitter.gd | 345 | ~25 % | can_cast false in light (EN-5) |
| core/enemy/step_up.gd | 44 | no | not read line by line: another agent should sweep it |
| core/enemy/tally_reliquary.gd | 164 | header | not read line by line: another agent should sweep it |
| core/enemy/thorn_body.gd | 149 | no | unreachable fallback (EN-17) |
| core/enemy/thornwarden.gd | 636 | yes | twelve mechanics for boss one (EN-8); header/code mismatches; slam disc small |
| core/enemy/tollman.gd | 312 | header | not read line by line: another agent should sweep it |
| core/enemy/villager_boss_rig.gd | 449 | grep | not read line by line: another agent should sweep it |
| core/enemy/warden_body.gd | 109 | no | unreachable fallback (EN-17) |
| core/enemy/warden_peal.gd | 58 | header + hold_factor | not read line by line: another agent should sweep it |
| core/enemy/wretch.gd | 63 | yes | fine; hp line misleading (EN-17) |
| core/story/acts.gd | 203 | yes | stage ignores bosses 3-4 (EN-6); tune skipped under zz (EN-11) |
| core/world/boss_arena.gd | 687 | yes | death line freed (EN-2); hold without gate (EN-4) |
| core/world/henge_raid.gd | 872 | outline + 840-872 | not read line by line: another agent should sweep it |
| core/world/hierarch_raid.gd | 79 | yes | small, fine |
| core/world/summit_raid.gd | 393 | outline | not read line by line: another agent should sweep it |
| world/areas/ossuary/oss_hall.gd | 1200 | outline | not read line by line: another agent should sweep it |
| core/life/encounters/tiers.gd | 246 | ~70 % | depth saturates (EN-7); counts optional bosses (EN-6) |
| core/life/encounters/director.gd | 1000 | ~15 % | NG boss scaling misses zones (EN-15) |
| core/life/encounters/guardians.gd | 543 | ~25 % | 18 of 20 stat-only (EN-9) |
| core/life/encounters/elites.gd | 456 | ~15 % | read in part; nothing beyond the findings above |
| core/life/encounters/spawn_rules.gd | 197 | ~40 % | read in part; nothing beyond the findings above |
| zz/boss_aaa_shots.gd | 158 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/boss_aaa_springs.gd | 65 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/boss_intro_shots.gd | 116 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/boss_test.gd | 189 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/boss_theme_test.gd | 72 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/encounters_probe.gd | 40 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/encounters_shots.gd | 203 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |
| zz/encounters_test.gd | 454 | no (grep for test_no_floor only) | not read line by line: another agent should sweep it |

Total in slice: 26423 lines. Read line by line: about 7,300 (the five bosses, boss_arena, acts, most of enemy.gd and boss_kit, the small kinds, the camp tables). Not read line by line: henge_raid.gd (872), summit_raid.gd, oss_hall.gd, clip_rig.gd (836), quad_rig/hunch_rig/beast_rig, the ten Spitter/Husk/Wretch kin, shade.gd (785), rares.gd, the encounter director, guardians, elites, and every zz/boss_* and zz/encounters_* file.
