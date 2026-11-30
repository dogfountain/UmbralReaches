# 04 · The Wanderer: movement, combat, spells, staff, gear, growth, animation, traversal, Gloom

Auditor 04 of 12. Read-only. Godot was not run: every claim below is from code read at the cited line, and each
number is worked out from constants in the code. "Not seen in play" means just that. PROBLEMS.md items are not
repeated unless there is new evidence, and then the PROBLEMS line is cited. `tools/code_graph.py` was used (it
rebuilt its own cache `.code_graph/graph.json`; nothing else in the repo was written).

## 1. Verdict

**Is the wanderer powerful? No. He is competent at the start and only a little better at the end, with one exception
that is broken.** A held Rift Bolt is the whole kit: 4.8 dps from minute one (3.2 once the hidden staff heat sets in),
and every plain bolt is an area blast. Growth (levels, Kindling, Paths, gear) multiplies that one button by about 4
(to roughly 12.7 to 19 dps), but every great one felled raises every camp's health by up to 3x and their blows by up
to 1.6x, while his own defence grows only 3 Wounds a level, his Breath never grows, and his staff never grows at all.
Against each boss at its own level gate he dies in about 4 blows, the same as at the start. The one place he becomes
a god is a broken one: stacked Rift Step cooldown cuts make him untouchable and invisible for as long as he likes.
The pillars do not ask for a power fantasy (pillar 1: the dark is the clock), but the project's own r39 critique
(SB1) asked that "the Remembrance must be felt in a fight"; the code does not deliver that.

## 2. Findings (most severe first)

### WAN-1 (major) The world grows as fast as the wanderer, so growth is not felt
- **Player sees:** after five great ones, a Hearthward wretch still takes about as long to kill as on the first night
  (start 1.1 s at tier 0; full growth 0.8 s at tier 5), and a husk in the Far Reaches (tier 6) still lands about 4
  blows to hollow you at level 25 (51 Wounds a blow against 195).
- **Evidence:** every boss raises every place's tier (`core/life/encounters/tiers.gd:117-127`, `night_depth()` =
  bosses slain), tier health x1.0 to x3.0 and blows x1.0 to x1.6 (`tiers.gd:41-49`). His side: +3 Wounds and +1.5 %
  spell power a level (`core/life/progression/kindling.gd:49-50, 134-136`), nothing else defensive: gear has four
  slots and no defence stat (`core/items/gear_db.gd:40-45`, affixes `:49-69` are all spell, Gloom, fire or Step);
  Breath is a flat 100 with 34/s regen and its "gear may raise it" hooks are never written
  (`core/player/stamina.gd:18-20, 37-38`; no writer anywhere in core/ or ui/); the staff's blows are constants
  (`core/player/staff_arts.gd:44-48`, heavy `:416-417`) that no power multiplier touches (`:408-463`).
- **Bosses at their own gates:** 4.1 to 5.1 blows to hollow for all five (numbers table, section 3). Defence is flat.
- **Prior work:** r39 `docs/r39/combat_fix.md` SB1 and `docs/r39/1_opening_progression_systems.md` P-2 named the
  deepening; SB1's fix (+3 Wounds, +1.5 % a level) is in, and these are the numbers after it.
- **Fix (M):** decide the intent in one line of PILLARS. If growth should be felt: (a) let `night_depth` lift a region
  at most one tier above the tier it had when the wanderer first cleared it, or stop it at the region's base + 2;
  (b) give the vestment slot a Wounds or Breath base stat (`gear_db.gd:42`) and write `Stamina.breath_max` from it;
  (c) multiply staff damage by `DB.live.power` (see WAN-2).

### WAN-2 (major) The staff takes the trigger, does a third of the damage, spends the roll's Breath, then jams
- **Player sees:** holding the primary with a foe within 2.7 m in front swaps Rift Bolt for staff swings with no
  notice. Late in the game that is about 3.7 dps instead of 12.7 to 19. The swings spend the same Breath the roll
  needs. When Breath runs out with the foe still close, the trigger does nothing at all and "no breath" pops every
  physics tick (60 a second) until the 24-label hit-text pool is full of it and the real damage numbers are pushed off.
- **Evidence:** `core/skills/skill_book.gd:102-103` skips the bolt whenever `melee_claims_primary()`;
  `staff_arts.gd:29` (CLOSE_R 2.7), `:124-129` (`claims_primary` is true whenever a close foe exists, Breath or not),
  `:274-278` (held trigger calls `request_strike(false)` every tick), `:306-311` (`_begin` pops "no breath" on every
  refused spend), `core/vfx/hit_text.gd:36-41` (24 labels, the oldest is recycled). Damage: `staff_arts.gd:44-48`
  (1.2 / 1.2 / 2.3, never scaled). Breath: strike 9, finisher 12 (`stamina.gd:29-30`), roll 22 (`:25`); a held chain
  spends 30 per 1.26 s and regen waits 0.55 s after each spend (`:20`), so about 3.3 chains (4.2 s) empty the bar and
  leave him winded: no roll, no sprint.
- **No UI says the trigger changed:** nothing outside `staff_arts.gd` reads `claims_primary` (only `player.gd:778`).
- **Fix (S):** `claims_primary()` returns false when `stamina.can(STRIKE)` is false (the bolt fires instead); rate-limit
  "no breath" to once per 0.6 s; multiply `hit` by `UpgradeDB.live.power` in `_land_blow` (`staff_arts.gd:450`).
  (M) a setting "staff strikes up close: on/off".

### WAN-3 (major) Rift Step chaining makes him untouchable, invisible and self-healing
- **Player sees (once built):** Rift Step on cooldown keeps the "untouchable" window open forever; the body never
  re-forms (it stays hidden while the evade window is open), and with the Open Door every step mends 3 Wounds.
- **Evidence:** cooldown = 2.1 x 0.5 (door) x `step_cd` x max(0.4, `cd`) (`core/life/progression/kindling.gd:222-225,
  234`); the evade window is 0.35, 0.6 with rank II, +0.1 from the Path "Slip the Hand" (`kindling.gd:167`,
  `paths_db.gd` node `w_slip`) and is reset on every step (`core/player/player_evasion.gd:158`); the body stays hidden
  until the window closes (`player_evasion.gd:159, 227-231`); the door mends 3 (`progression/skills/step.gd:36-37`).
  Worked case: rank II + Slip the Hand = 0.7 s window; door + Step-Weaver + Forty-First Stone (step_cd 0.9 x 0.85)
  + Quickened Flame II (cd 0.86) = 2.1 x 0.5 x 0.765 x 0.86 = 0.69 s cooldown. Without the door, Edda's Ferrule charm
  (0.8) and a girdle bring it to 2.1 x 0.612 x 0.44 = 0.57 s. Every evaded blow also arms a riposte Lash and a Rift
  Surge (`player_vitals.gd:54-85`), and hazards honour `is_evading()` (7 of the 15 `take_wound` calls in core/enemy and
  core/world have the check in the four lines before them, the Thornwarden's storm among them, `thornwarden.gd:373-376`;
  the other eight were not traced).
- **Fix (S):** floor the Step's cooldown at `step_evade + 0.35`, or let the evade window not refresh while one is
  open; show the body after `step_reveal` whatever the window.

### WAN-4 (major) The kit is Rift Bolt plus garnish
- **Player sees:** the learned spells cost Kindling ash, a slot and often Gloom, and add a few points of damage a
  minute; holding the trigger beats all of them, at range and in a crowd.
- **Evidence:** a plain bolt bursts on every foe within 1.8 m for full damage (`core/player/magic_bolt.gd:325,
  363-376`, blast from `skill_bolt.gd:46`), 4.76 dps cold. Per cast at power 1: Rift Storm 0.8 + 0.68 + 0.58 = 2.06 per
  7 s (`skill_storm.gd:18-19, 33`); Shade Knives 5 x 0.6 = 3.0 at most per 8 s (`skill_knives.gd:14, 25, 45`);
  Bound Shade 0.5 a dart every 1.1 s for 14 s = about 6.4 per 22 s, after a 1.0 s rooted cast and 8 Gloom
  (`skill_familiar.gd:13, 23-28`, `bound_shade.gd:13`); Founder's Peal 1 a foe per 9 s (`skill_peal.gd:21, 35`); Rift
  Tether 0.5 per 6 s and 3 Gloom (`skill_tether.gd:25, 38-39`); Umbral Nova 1 + 1 a Mark (3 Marks max a foe,
  `enemy.gd:57`) per 7 s and 6 Gloom (`skill_nova.gd:22-23`). In the same 7 s a held bolt deals 22 to 33 (hot or cold).
  r39 CD4 ("every spell has a reason only on paper") still holds in the numbers.
- **Fix (M):** make plain bolts single-target (blast only on the Lash), or raise each learned spell to about 2 s of
  bolt damage per cast; let the heat (WAN-7) bite at 1.5 s.

### WAN-5 (major) The game tells you Umbral Nova unmakes the Shade; it does not
- **Player sees:** at full Gloom with the Shade closing, the Kindling book and the spell's own line say Nova "unmakes
  shades". It does nothing; the touch hollows you.
- **Evidence:** `core/skills/skill_nova.gd:4, 20`, `ui/growth.gd:1399` promise it; Nova calls `take_hit(1.0)` on
  shades (`skill_nova.gd:109-112`, `progression/skills/nova.gd:96-99`), and `core/enemy/shade.gd:533-534` says spells
  pass through with no effect. The hint at `player_vitals.gd:244` says only fire or a Ward unmake it.
- **Fix (S):** change the three strings to "staggers the Shade"; or make the Nova unmake it (design call).

### WAN-6 (major, not seen in play) Nearly every blow plays a whole-body stagger while he keeps running
- **Player sees (by the code):** a wretch's 25-Wound rake triggers the 0.9 s whole-body `hit_heavy_*` clip, legs
  included, while the controller keeps moving the capsule at 4.5 to 7.5 m/s: the feet skate for most of a second.
- **Evidence:** heavy = `amount >= 18` (`core/player/wanderer_clips.gd:433`); heavy plays through `mx.over` with no
  mask (`wanderer_clips.gd:878-886`, `core/anim/clip_mixer.gd:196-210`) at weight 1 for 70 % of the clip; the
  gameplay side has no stagger (`player_vitals.gd:250-288`, a shove only at 24+). Blows: wretch 25, husk 32, bosses
  27 to 55 (table). Only the crawler (14) and mite (5) stay light.
- **Fix (S):** heavy only at 40+ or 30 % of `wounds_max`, and the whole-body clip only when he is near still;
  otherwise the upper-body mask (`_m_upper`).

### WAN-7 (minor) The staff's heat is invisible
- After 2 s of held fire the bolt slows by half (0.28 to 0.42 s) until the trigger is let go for 1 s, a 33 % cut in
  his main damage. `SkillBook.heat()` exists "for the HUD or the orb" and nothing reads it
  (`skill_book.gd:116-147`; grep: no reader in ui/ or core/). Pillar 3: the world teaches. **Fix (S):** drive the orb's
  glow or the bolt slot's ring from `book.heat()`.

### WAN-8 (minor) A pad cannot heavy-strike, guard freely, or dodge on its own button
- `staff_strike`, `guard` and `dodge` have keyboard and mouse bindings only (`autoload/input_setup.gd:40-46`). On a
  pad the guard is "slide while locked on with the stick idle" (`staff_arts.gd:242-243`), the dodge is "slide when
  slow or locked" (`core/player/player_locomotion.gd:148-154`), and a heavy needs `staff_strike` held
  (`staff_arts.gd:251-273`): no heavy on a pad at all. **Fix (S):** give dodge its own button (B), guard LB held, and
  move Lantern Ward to D-pad down (the D-pad's other three are menus).

### WAN-9 (minor) Three authored cast clips never play; three spells have none
- Rift Tether, Umbral Well and Bound Shade carry `pose` = lance / nova / ward (`skill_tether.gd:42`,
  `skill_well.gd:26`, `skill_familiar.gd:27`). `try_cast` emits `skill_cast` (which poses the spell's own id,
  `player_casting.gd` `_on_skill_cast`) and then poses `s.pose` on the same frame (`skill_book.gd:226-229`), which
  replaces it (`character_rig.gd:1085-1103`, `wanderer_clips.gd` `cast()`). So `cast_tether`, `cast_well`,
  `cast_familiar` (in `core/enemy/aaa_clip_data_own.gd`, `wanderer_clip_spec.gd:46-50`) are unused by the spells.
  Peal, Storm and Knives have no clip and borrow nova / bolt / strike_a (`skill_peal.gd:39`, `skill_storm.gd:37`,
  `skill_knives.gd:29`). **Fix (S):** clear those three `pose` fields; (M) author cast_peal, cast_storm, cast_knives.

### WAN-10 (minor) The Kindling stops growing after the second boss, and says "three"
- Every gate in the Kindling is 0, 1 or 2 bosses: spell ranks (`upgrade_db.gd:43-44`), embers (`:24-40`), oaths
  (`:153-175`), learned spells (`:67-110`). Bosses 3 to 5 open nothing there. The refusal text reads "once one of
  the three has fallen" (`kindling.gd:309, 336, 384`) while five great ones exist (`core/story/acts.gd:48-53`).
- Nova, the Mark payoff, only arrives after the first great one (`kindling.gd:264-265`): Marks show on foes for the
  whole first act with only the staff finisher to spend them.
- **Fix (S text; M design):** "of the great ones"; move rank III and the third ember ranks to gates 3 and 4.

### WAN-11 (minor) Two items lie 460 m from where the game says they are
- Cinder Core at (9.5, -13.5) "the Rift's rim, east of the Crossing" and the Clapper charm at (-13, -11.5) "the Rift's
  rim, near the Last Bell" (`upgrade_db.gd:147-149, 238`). The Rift is x 434 to 494 (`realm_layout.gd:260`,
  `endgame.gd:17` O2 = 464) and the Last Bell stands at (-7, -3) + O2 (`core/world/realm/lore/rim.gd:13`). These two
  spots were not moved with the endgame; a quick region test puts both in no named region. The Kindling's "Somewhere in
  ..." lines (`ui/growth.gd:669, 853, 1178`, `kindling.gd:458`) send the player to the wrong country.
  **Fix (S):** add `Endgame.O2` to both spots and check the ground there.

### WAN-12 (minor) In a boss arena the spells, not the dark, are the clock
- The arena keeps 28 % of the place's gather, "about 8 min from empty to a Shade" (`player.gd:72`). But spell costs
  add Gloom wherever he is (`skill_book.gd:222-223`): Nova 6 per 7 s = 0.86/s alone, with Tether, Well and Bound Shade
  on cooldown 2.2/s; a Shade then comes in 42 to 94 s from empty, against boss fights of 50 to 90 s of pure damage at
  their gates. Nothing keeps a Shade out of an arena (`player_vitals.gd:160-161, 218-235`) and only light unmakes it
  (Ward: 24 s cooldown). Not seen in play; a design call. **Fix (S):** correct the comment; or halve spell Gloom in a
  live arena, or make a felled boss's arena a fire.

### WAN-13 (minor) Half the kit bypasses CombatState
- Progression Nova (`progression/skills/nova.gd:90, 135`), Peal (`skill_peal.gd:97`), Storm (`skill_storm.gd:87,
  121`), Knives (`shade_knife.gd:83, 90`), the Step's shock (`progression/skills/step.gd:101`), the Tether's hook
  (`skill_tether.gd:112, 243`) and Kindled Rift (`magic_bolt.gd:851`) call `take_hit` directly: no crit (8 % +1 % a
  Resonance), no Sundered (+15 %), no Surge proc, and no `combat_damage` event, so the cue router, the score, the hit
  reads and the VFX library (`core/audio/cue_router.gd:59` and the others listed by `code_graph signal
  combat_damage`) never hear them. **Fix (S):** route them through `CombatState.strike()` as Well and Shade do.

### WAN-14 (minor) Ranks and Paths taken before any gear do nothing
- `tier_of()` subtracts the five stock spells (`upgrade_db.gd:484`), so a new game (Rift Bolt only) sits at tier -4.
  The tuned skill scripts are used only if tier > 0 or a charm, a core or gear is worn (`kindling.gd:190`); otherwise
  the stock scripts run, which ignore `power`, the cooldown cut and the ranks (`skill_bolt.gd:46-49`). A Bolt rank or
  "Splinter of Sky" taken before the first worn piece changes nothing. **Fix (S):** count tier without the STOCK
  offset, or treat any rank or Path as owned.

### WAN-15 (minor) The lantern glass's brightness is overwritten every tick
- Gear sets the lantern's energy by the glass's rarity (`core/items/gear_runtime.gd:505-506`); the rig writes the
  energy every tick from a constant (`core/player/wanderer_gear.gd:47`; `character_rig.gd:568` in procedural mode),
  and GloomWorld after it (`core/world/gloom_world.gd:109`). Only the tint survives. **Fix (S):** fold the rarity
  factor into the rig's own line.

### WAN-16 (minor, needs a play check) Slide-hops beat the sprint, the horse and the Shade for free
- A slide enters at max(speed x 1.3, sprint x 1.15) (`player_locomotion.gd:169`); a jump out of it keeps x1.08 up to
  sprint x 1.7 = 12.75 m/s (`player.gd:574-579`). Neither spends Breath, and the sprint's x1.5 Gloom applies only to a
  grounded held sprint (`player_vitals.gd:148`). Gallop 11 (r39 doc), Shade 6.0 (`shade.gd:34`). Whether it chains on
  flat ground is not proven here. Design call.

### WAN-17 (minor) Spells have no input buffer
- A press during a cooldown or the 0.15 s cast lock is refused and dropped (`skill_book.gd:8, 245-251`): a Nova then a
  Step pressed 100 ms apart loses the Step. The jump, the dodge and the staff have buffers (0.15, 0.12, 0.32).
  **Fix (S):** hold a refused press for 0.15 s.

### WAN-18 (polish) The Rift Step's riposte is a stepped slow-motion, and ignores the impact setting
- `TimeSlow.request(0.35, 0.22)` (`player_vitals.gd:85`) is the old step, against combat_feel.md's rule "No frozen
  frame anywhere"; the parry and the perfect dodge use eased bells scaled by `Settings.impact_scale`
  (`staff_arts.gd:573`, `player_vitals.gd:462`). **Fix (S):** `request_eased(lerpf(1, 0.35, minf(impact_scale, 1)), 0.22)`.

### WAN-19 (polish) Wall-clock windows beyond the ones PROBLEMS lists
- PROBLEMS (line 271-273) lists `player_vitals.gd`. The same class: the Bolt's chain window (`skill_bolt.gd:26-50`),
  Ward II's boost (`skill_book.gd:84`), the Slip Lash (`progression/skills/step.gd:31`), the parry relock
  (`staff_arts.gd:520-521`). Fix with the same change.

### WAN-20 (polish) Dead code and names that lie
- `Player.hitstop()` has no caller (`player.gd:783-784`), yet `staff_arts.gd:19` says strikes use it.
- `Player._wait`, `_waiting` (`player.gd:76-77`) are never read; `SkillBook._now()` (`skill_book.gd:409`) unused.
- The hotbar polls legacy stubs every frame (`skill_book.gd:465-479`; `ui/hotbar.gd:285, 345, 470`).
- 91 uses of "gloom" names for what are Wounds since r35 (`strike_gloom`, `spit_gloom`, `*_GLOOM`) in 43 files;
  `skill_book.gd:12` "a blow of this much Gloom"; `CombatState.RES_GLOOM` "Gloom pushed back" mends Wounds
  (`skill_book.gd:375-376`); `progression/skills/step.gd:8` "takes 3 Gloom off you" (it mends Wounds).
- `.claude/skills/umbral-player/SKILL.md:38` says "each kill drains 6" Gloom and "Lava Hollows on contact": both
  wrong since r35 (`player.gd:676`, `player_vitals.gd:34-48`).
- `stamina.gd:37-38` `breath_max` / `regen_scale` "gear may raise it": nothing does.


## 2b. Line-by-line pass (added after the coordinator's order; each item read at the line)

### Skills (core/skills)
- **L-1 (minor) Long Wick wards lose their dome after 7 s.** `lantern_ward.gd:80` passes the constant `LIFE` (7 s) to
  `WardFx.plant`, whose light and dome last `life` (`core/vfx/real/skills/ward_fx.gd:16-28`). Rank I, gear and charms
  extend the ward by starting `_t` below 0 (`core/life/progression/skills/ward.gd:20-22`), so the zone keeps working for
  3+ s after its radius markers have gone, and its pulses do not start until `_t > 0.4` (`lantern_ward.gd:97`), i.e.
  only after the extension has been spent. Pass `LIFE + extra` and start the pulses on real time.
- **L-2 (minor) The Peal's echo is drawn where you are now, struck where you were.** `skill_peal.gd:65-69`: the echo's
  damage uses the captured `from` and `fwd`, its effect `_stroke_fx(p2, ...)` uses the player's current place and aim
  (`:117-122`). Move or turn in that half second and the ring is drawn in the wrong place.
- **L-3 (polish) A wandering Umbral Well does not keep to the ground.** `umbral_well.gd:234-250` says "keeping to the
  ground" and moves x and z only (`step.y = 0.0`): on a slope it floats or sinks.
- **L-4 (minor) Nova's Resonant burst ignores walls.** `combat_state.gd:319-336` applies Sundered and damage to every foe
  in the radius with no line test; the Nova itself refuses foes behind stone (`skill_nova.gd:84-85`).
- **L-5 (polish) DoTs can crit.** `combat_state.gd:243` sends Ember Scar ticks through `deal` with `{"dot": true}` but
  not `"crit": false`, so a burn tick rolls the 8 % +1 %-a-Resonance crit (`:266-268`).
- **L-6 (polish) Player-facing jargon.** The Rift Surge hint says the next Nova "doubles its resonance crumb"
  (`combat_state.gd:308`). Header comment `:37-38` says spent Resonance "pushes back Gloom"; it mends Wounds
  (`skill_book.gd:375-376`).
- **L-7 (polish) Storm and the Tether hook strike from nobody.** `skill_storm.gd:121` (Thunderhead) and
  `skill_tether.gd:112` call `take_hit(..., null)`: no knock direction and no `_peel_t` (`enemy.gd:359-360`), so a foe
  struck that way does not turn on the wanderer the way a bolt makes it.
- **L-8 (polish) Rift Tether on a boss teleports you.** `skill_tether.gd:186-202` hauls the wanderer with
  `p.teleport(to)` after 0.16 s: a cut, not a drag, and silently nothing if the line is blocked (`:198-199`) with the
  cooldown already spent.

### Player (core/player)
- **L-9 (minor) The Lance's aim ring ignores the lock-on.** The ring is placed from `_aim_from` (the crosshair,
  `player_casting.gd:292`) while a Lance thrown when locked on flies at the target's chest (`:176-187`). Locked on, the
  circle and the burst are in different places. The ring's reach also uses the stock speed range
  (`:293`), not the Perfect throw's x1.15.
- **L-10 (polish) Dead charge meshes.** `player_locomotion.gd:49-80` builds `ChargeOrb` and `ChargeHalo` (sphere, two
  materials); `player_casting.gd:261-262` hides both every frame ("the kit's core replaces the sphere").
- **L-11 (minor) Periodic ticks that break the binding tick-phase rule** (umbral-donts "Periodic ticks"): the Gloom's
  zone check (`player_vitals.gd:130-132`) and the Breath's foe scan (`stamina.gd:122-124`) both start at 0 and reset
  with `= 0.25`, so they fire on the same physics frame four times a second for the whole game; also
  `gear_runtime.gd:55-58` (0.6), `grapple.gd:62` (0.1), `player_targeting.gd:229` (0.2), `player_camera.gd:427` (0.5).
  Use `TickPhase.first/next`.
- **L-12 (polish) The aim assist walks every foe in the night for every bolt.** `player_casting.gd:125` loops
  `Groups.ENEMY` (other code was moved to `FoeIndex.around` for the "~370" foes, e.g. `umbral_well.gd:113`), at up to
  9 bolts a second late in the game.
- **L-13 (polish) Comment contradicts code:** `player_traversal.gd:511` "top 0.3-1.7 m above the feet"; the code uses
  `MANTLE_MAX` 1.1 (`player.gd:162`, `player_traversal.gd:536`).
- **L-14 (polish) The steep-slope guard is bypassed once sliding.** `player_traversal.gd:447-457`: the first branch
  checks the ground under the body (so a stair nose does not count), the duplicate `elif` at `:455` takes any slanted
  contact while `_steep_t > 0` without that check.
- **L-15 (polish) `print` in shipping code:** `player_vitals.gd:438, 442` (stuck recovery).
- **L-16 (polish) A riposte survives a hollowing.** `_respawn_now` (`player_vitals.gd:319-332`) resets Gloom, Wounds,
  Breath and the staff, not `_riposte_ready` or the Slip Lash meta.
- **L-17 (minor) The hidden procedural body is still built.** `character_rig.gd:161-170`: `_build()` (the whole
  generated robe, `_equip_default`, `:237-248`) runs before the clip runtime takes over and then hides it
  (`wanderer_clips.gd:249-250`). Its staff driver nodes are still used (they ride `Prop_Staff`,
  `wanderer_clips.gd:924-925`). Cost not measured here.
- **L-18 (minor) The staff core does not tint the visible orb.** `orb_core.gd:23-27` writes the core's colours into the
  procedural body's orb material, which is hidden in clip mode; the model's orb material only gets an emission scale
  (`wanderer_look.gd:176-178`). The light, the flare quad and the motes change; the orb itself stays violet.
- **L-19 (polish) Legacy equipment kept for A/B renders only.** `default_loadout.gd:14-15, 54-76` and
  `core/items/{boot,gauntlet,staff,lantern,mesh}_piece.gd` are reached only when `use_legacy` is set by
  `zz/move_char_shot.gd:55` and `zz/move_shots.gd:83` (and read by `core/debug/boot_diag.gd:111`).
- **L-20 (minor) Kindled Rift is sold as the Cinder Core's, but every Lance has it.** `upgrade_db.gd:140` lists "An Ember
  Lance on a Marked foe kindles the Marks" as a Cinder Core line; `magic_bolt.gd:212` sets `lance_marks = heavy and
  cfg.kindle` with `kindle` defaulting to true and no caller ever passing it (grep). Either gate it on the core or drop
  the line from the core.
- **L-21 (polish) The Thorn Heart's Splinter ignores spell power and fires on misses.** `magic_bolt.gd:326-327, 905-922`:
  every bolt that bursts anywhere (a wall, the ground, the end of its life) throws three 0.6 thorns plus a Mark at foes
  within 4.5 m, a flat 0.6 that `power` never touches (early: +180 % on a pack; late: a rounding error).
- **L-22 (polish) Whole-group scans on every Lodestar leap and Splinter** (`magic_bolt.gd:797, 907`), next to the
  `FoeIndex.around` used by the Keen seek (`:743`).
- **L-23 (polish) The finisher's ring allocates a mesh and a material every time** (`staff_arts.gd:622-669`).
- **L-24 (polish) Facing caps are bypassed in a fight.** `FACE_MAX` (11 rad/s) was added because a facing ease turned
  the body 40 to 70 degrees in a frame (`player_targeting.gd:350-358`); the lock-on / combat branch (`:342`) and the
  strike branch (`:330`) still use an uncapped `lerp_angle`.
- **L-25 (polish) Unrelated timers live in the lock-on tick.** `_regrab`, `_roll_cd` and `_kick_lock` count down in
  `PlayerTargeting._lock_tick` (`player_targeting.gd:211-214`), which the early-return states skip (mantle, Rift Step
  reveal, grapple, riding: `player.gd:428-470`), so the roll's cooldown freezes during a Rift Step.
- **L-26 (polish) Gear drops drift through floors.** `gear_drop.gd:96-101` pulls a drop toward the wanderer within
  4.5 m in 3D with no ground or wall test: a drop on the floor below rises through it.
- **L-27 (polish) Combat text: the fire's mending never shows, and a variable is misnamed.** The header promises the
  Wounds "a fire closed" as a gold pop (`ui/combat_text.gd:4-5`); `_process` resets its baseline every frame
  (`:87-91`), so only a lump of 2+ in one frame (a kill, a Resonance spend) pops; a fire's 14/s never does. The
  baseline is called `_last_gloom` but holds Wounds (`:34, 81, 89`).

### HUD (ui/)
- **L-28 (polish) Dead branches drawn for every slot every redraw.** `ui/hotbar.gd:285, 298-302, 345-350, 467-478` (the
  shared cooldown and the queue, both "legacy: none" in `skill_book.gd:465-479`), and `_charges` / `_proc`
  (`hotbar.gd:483-497`): no skill defines `charges`, `max_charges`, `proc` or `procced` (grep: none).
- **L-29 (polish, latent bug) The glyph fallback draws on the wrong canvas.** `hotbar.gd:603` calls `Icons.draw(self,
  ...)` from inside a baked slot's draw (`_draw_slot(ci, ...)`, `:197-216`); it should be `ci`. Not reached today:
  all eleven spell pictures exist in `ui/icons/spell/`.

### Animation and the body
- **L-30 (minor) The procedural hero animation is now a fallback nothing exercises.** With `art/models/aaa/wanderer.glb`
  and the "wanderer_refit" clips present, `CharacterRig.animate` returns into the clip runtime (`character_rig.gd:445-447`);
  the hero pose code after it (`_hero_pose`, the gait, `_moves_pose`, `_pose_*`) and `core/player/wanderer_casts.gd`
  (only reached through `character_rig.gd:1111-1112`) run only if the model fails to load. Decide: keep as a tested
  fallback, or delete.
- **L-31 (minor) No crawl clip.** Crawling out from under something holds the roll clip near its end while the body
  moves at 1.6 m/s (`player_evasion.gd:319-329`, `player_locomotion.gd:204-214`); the spec has no crawl
  (`wanderer_clip_spec.gd:55-60`). A guard break has text and sound and no body reaction (`staff_arts.gd:592-597`).
- **L-32 (polish) Swimming does not exist.** Water is a x0.8 drag on foot (`player.gd:520-521`); depth is never read
  (`realm_land.gd:581-590` answers only "in water"). Whether any pool is deeper than the 1.7 m capsule was not checked.

### Gear runtime (core/items/gear_runtime.gd, the parts not read before)
- **L-33 (polish) Salvage and reforge have no guard in the runtime.** `salvage()` (`gear_runtime.gd:449-461`) breaks a
  worn piece, a named piece or a legend with no check; `reforge()` (`:424-446`) rewrites a named piece's fixed lines and
  keeps its fixed name (`GearDB.name_of` returns the NAMED name). Whether the gear panel asks first was not read.

## 3. Numbers (worked from the constants; no crits; Godot not run)

**The wanderer.** Walk 4.5 m/s, sprint 7.5, accel ~0.16 s to 90 %, sprint build ~0.3 s (`player.gd:17-28`). Jump 5.2 m/s
at g 16 = 0.85 m (a held jump's apex gravity x0.62 adds a little), air jump 5.8 = +1.05 m, fall gravity x1.3; coyote 0.13 s,
jump buffer 0.15, dodge buffer 0.12, strike buffer 0.32 (`player.gd:29-35, 164-165, 698`, `staff_arts.gd:34`). Step-up
0.45 m, mantle 1.1 m (with a jump about 2.4), ledge grab 1.1 to 2.25 m above the feet, vault 0.42 to 1.25 m at 3.2 m/s+,
floor max 46 deg (`player.gd:161-162, 805-814`). Fall hurt above 14 m/s (about 4.7 m), 2.6 a m/s over, capped 30, never
lethal (`player.gd:109-110`, `player_vitals.gd:468-483`). Wounds 120 + 3 a level; a fire mends 14/s, a kill 6 (+2 a
chain link, cap 14) (`player.gd:66-67, 676-677`, `player_vitals.gd:112`). Hurt grace 0.35 s. Breath 100, regen 34/s after
0.55 s; roll 22 (i-frames 0.04 to 0.30 s of 0.55 s, perfect within 0.2 s), strike 9, finisher 12, heavy 26, glide 8/s,
tether line 24 (`stamina.gd:18-34`, `player.gd:817-821, 108`). Parry window 0.2 s after the staff is across; block keeps
25 % and costs 2 Breath a point (`staff_arts.gd:37-41`). Gloom 0.75/s in the dark (133 s to a Shade), 1.25/s in the
Ashen Rift, x1.5 at a sprint, 28 % of that in a live boss arena, -12/s at a fire (`player.gd:50-55, 71-72`).

**Damage.** Rift Bolt 1.0 every 0.28 s, every third a Lash of 2.0 (and 2 Marks) = 4.76 dps for 2 s, then 3.17 dps hot
(0.42 s) until the trigger is let go 1 s (`skill_bolt.gd:17, 46-49`, `skill_book.gd:116-121`). Every plain bolt bursts
1.8 m for full damage (`magic_bolt.gd:325, 363-376`). Staff chain 1.2 / 1.2 / 2.3 over 1.26 s = 3.73 dps, never scaled.
Crit 8 % x1.6 (+1 % a Resonance) through CombatState only.

| Growth state (assumptions) | Power | Cooldown x | Bolt every | Bolt dps cold / hot |
|---|---|---|---|---|
| Start, level 0, stock spells | 1.00 | 1.00 | 0.280 s | 4.76 / 3.17 |
| L5 gate (Will I, level 5, a Worn focus) | 1.21 | 1.00 | 0.280 s | 5.74 / 3.83 |
| L9 gate (Will II, Splinter of Sky, gear) | 1.45 | 0.89 | 0.249 s | 7.73 / 5.15 |
| L13 gate (Will III, Rift Path half, Heavy Lash) | 1.73 | 0.80 | 0.224 s | 11.0 / 7.36 |
| L18 gate | 1.90 | 0.70 | 0.196 s | 13.9 / 9.26 |
| Full, realistic (L25, Will III, whole Rift Path, Clapper, Reliquary +5 focus and girdle) | 2.16 | 0.58 | 0.162 s | 19.1 / 12.7 |
| Ceiling (L30, Open Sky, Umbral +6, floor of the cooldown cut 0.4) | 2.47 | 0.40 | 0.112 s | 38 / 25 |

Foes (camp tiers `tiers.gd:41-49`; a Hearthward camp is tier 0 at the start and tier 5 after five great ones):

| Foe | HP t0 / t5 / t6 | Bolts to kill: start (t0) / full growth (t6) | Time: start / full | Staff only (t6) | Blow t0 / t6 | Blows to hollow L0 (t0) / L25 (t6) |
|---|---|---|---|---|---|---|
| Wretch | 6 / 15 / 18 | 5 / 6 | 1.1 s / 0.8 s | 4.8 s | 25 / 40 | 4.8 / 4.9 |
| Gaunt | 4 / 10 / 12 | 3 / 5 | 0.6 s / 0.6 s | 3.2 s | 22 / 35 | 5.5 / 5.5 |
| Leaper | 8 / 20 / 24 | 6 / 9 | 1.4 s / 1.3 s | 6.4 s | 28 / 45 | 4.3 / 4.4 |
| Husk | 10 / 25 / 30 | 8 / 10 | 2.0 s / 1.5 s | 8.0 s | 32 / 51 | 3.8 / 3.8 |
| Bulwark | 12 / 30 / 36 | 9 / 12 | 2.2 s / 1.8 s | 9.7 s | 30 / 48 | 4.0 / 4.1 |

Great ones (health and damage factors `core/story/acts.gd:48-53`, applied by `Acts.tune` `:194-203`; the bell weakening of
the Warden, phase floors and intermissions were not read): pure damage time at the boss's own level gate, then at full growth.

| Great one | HP | Gate | Damage time at gate (cold / hot) | At full growth | His blows (strike / big) | Wounds at gate | Blows to hollow |
|---|---|---|---|---|---|---|---|
| Thornwarden | 300 | L5, ilvl 6 | 52 / 78 s | 16 / 24 s | 26.6 / 33.6 | 135 | 5.1 / 4.0 |
| Bone Abbot | 465 | L9, ilvl 12 | 60 / 90 s | 24 / 37 s | 34.0 / 38.2 | 147 | 4.3 / 3.8 |
| Anchoress | 532 | L13, ilvl 17 | 48 / 72 s | 28 / 42 s | 36.1 / 41.8 | 159 | 4.4 / 3.8 |
| Speaking Crown | 640 | L15, ilvl 20 | 53 / 79 s | 34 / 50 s | 40 / 40 | 165 | 4.1 / 4.1 |
| Ascended Warden | 760 | L18, ilvl 23 | 55 / 82 s | 40 / 60 s | 42 / 55 | 174 | 4.1 / 3.2 |

Read across: his damage grows about 4x and the foes' health 1.0 to 3.0x, so trash dies a little faster late than early;
his defence does not grow (4 to 5 blows to hollow from first night to last). The ilvl gates ask for gear whose whole
combat value is +10 to +30 % spell power and -5 to -15 % recovery (`gear_db.gd:40-45, 49-69`): the gate is the number.

## 4. Spells and skills

| Spell (slot) | What it does (code) | Cost / recovery | How it is unlocked | Reachable | Feedback | Verdict |
|---|---|---|---|---|---|---|
| Rift Bolt (LMB, fixed) | 1.0 + 1.8 m burst, Mark; 3rd = Lash 2.0, 3.2 m, 2 Marks | 0.28 s held; heat after 2 s | start | yes | BoltFx muzzle/trail/impact, `cast_bolt` clip, sound, light | The whole kit (WAN-4); heat invisible (WAN-7) |
| Ember Lance | charge 0.9 s; 2.0 to 6.5, 3.0 to 4.6 m; full pierces; Kindled Rift on Marks | 1.0 s | first kill near you (`kindling.gd:250-255`) | yes | LanceFx charge, snap, aim ring, `charge_hold`/`cast_lance` | Good verb; ~3.4 dps, below the bolt; ring ignores lock (L-9) |
| Umbral Nova | 6 m ring, 1 + 1 a Mark (max 4 a foe), shove, pops spit | 7 s, 6 Gloom | first great one (`:264-265`) | yes | NovaFx, `cast_nova` | Mark payoff arrives late (WAN-10); false Shade line (WAN-5) |
| Lantern Ward | 7 m light for 7 s; drains up to 25 Gloom; foes slink; unmakes Shade | 24 s | the Keep's dialogue (`dialogue_db.gd:49`) | yes | WardFx, lantern totem, `cast_ward` | Strong and on-pillar; dome ends early when extended (L-1) |
| Rift Step | 7.5 m teleport, 0.35 s untouchable, Marks the line | 2.1 s | first seal broken (`kindling.gd:69`) | yes | StepFx, `cast_step` | Best defensive verb; breaks when stacked (WAN-3) |
| Rift Tether | hook nearest the aim 18 m: 0.5, Mark, drag; bosses drag you | 6 s, 3 Gloom (miss: 1 s) | learn 14 ash, gate 0 | yes | TetherFx chain, borrowed `cast_lance` | Useful control; own clip unused (WAN-9); boss haul is a teleport (L-8) |
| Umbral Well | 0.6 s rooted; 4.5 m drag, slow, Mark/s for 3 s, collapse 1 + 0.5/Mark | 11 s, 5 Gloom | learn 20 ash, 1 boss | yes | WellFx, heart mesh, borrowed `cast_nova` | Good combo piece (Maelstrom); low damage |
| Bound Shade | 1.0 s rooted; a shade darts 0.5 + Mark every 1.1 s for 14 s | 22 s, 8 Gloom | learn 24 ash, 1 boss | yes | FamiliarFx, borrowed `cast_ward` | Weakest damage per cost (about 6 per 22 s) |
| Founder's Peal | 75 deg 9 m cone, 1 + Mark, staggers lesser foes, pops spit | 9 s | Brannoc's story (`founders_peal`) or learn 16 ash, 2 bosses | yes (Act II) | PealFx, borrowed `cast_nova`, nova sound pitched down | Good control; echo drawn in the wrong place (L-2) |
| Rift Storm | chain 3 foes 0.8 / 0.68 / 0.58, a Mark each | 7 s | learn 18 ash, 1 boss | yes | StormFx, CastFx lightning, borrowed `cast_bolt` and sounds | About 2 damage a cast: weak |
| Shade Knives | 5 blades 0.6 + Mark, seek a little | 8 s | learn 18 ash, 1 boss | yes | KnifeFx, borrowed `strike_a` | About 3 at most a cast: weak |
| Staff chain (auto/G) | 1.2 / 1.2 / 2.3, Marks, finisher eats Marks +0.7 each | Breath 9/9/12 | start | yes | StaffFx swing, hit-stop bell, camera kick, `strike_a/b/c` | Feels best of the kit; never scales; jams (WAN-2) |
| Heavy (hold G) | 3.0 to 6.5, 2.1 to 3 m, staggers at full | Breath 26 | start | keyboard/mouse only (WAN-8) | `heavy_wind`, `heavy`, slam ring | Good; no pad |
| Guard / parry | parry 0.2 s: riposte x2.5, Surge; block keeps 25 % | Breath 2 a point | start | pad only while locked | spark, clash bell, `guard`/`parry` | Good; pad limited |
| Dodge roll (V) | 4.4 m, i-frames 0.26 s, perfect 0.2 s | Breath 22 (hop 14) | start | pad via slide key only | ring at hip, `move_roll` | Good; PROBLEMS:626-629 flags the roll clip's spikes |
| Staff cores | Prism split 3 x0.45; Lodestar 2 leaps x0.7; Cinder burn; Rime chill/freeze | forge 2 frag + 14/18 ash, or found | world spots / forge | Cinder's spot mislabelled (WAN-11) | orb light, flare, motes | Real build choices; orb mesh not tinted (L-18) |

## 5. What is good

- The controller is careful and complete: coyote time, jump and dodge buffers, an eased jump cut, apex hang, a skid on
  reversals, step-up and step-down that ease the skin and the camera instead of popping, a roll that crawls out from
  under things, roll-out landings, slide-hops, glide with updrafts over lit fires (pillar 2 in the movement itself).
- The camera is the best-engineered system in the slice: a shoulder boom that swings behind the wanderer when a stone
  hides him, a thin-occluder pass, look-ahead for trunks on horseback, every query reused (`player_camera.gd`).
- Combat feel has the right bones: eased hit-stop bells, a directional camera kick on a spring, grit by material,
  parry and perfect dodge as clashes, Marks that tie bolts, staff and spells into one loop, Resonance and Surge.
- The clip runtime is real: 100+ clips with starts, stops, pivots, strafes, phase by distance, foot locks that step
  rather than drag (`core/anim/foot_lock.gd`), PROBLEMS reports 0.032 m/s of foot slip at most in its review.
- Spells are staged by deeds (first kill, first seal, first great one): the early game teaches by doing.
- The Gloom is read by the world, not by a number: grade, fog, the lantern guttering, the drone (`gloom_world.gd`).

## 6. Not checked

- The game was not run: feel, readability, the real length of fights (phases, floors, intermissions, the Warden's bell
  weakening), whether slide-hops chain (WAN-16), whether the heavy hit clip skates in practice (WAN-6).
- Damage numbers assume no crits, no Resonance spend and no weak points (x1.6); the "realistic" growth row is an
  assumption about what a player buys, not a measurement. Ash income against the ~620-ash Kindling was not checked.
- Water depth against the 1.7 m capsule; underwater camera.
- The procedural body's build cost in clip mode (L-17), and where the old Starburst flare sits against the model's orb.
- The gear panel's own guards (L-33), the XP curve and level pace (another seat's).
- Files listed "partly" or "no" in the coverage table below.

## 7. Coverage (every file in the slice)

Read in full means every line was printed and read; "part" names what was read. Outside the slice and read in full:
`core/life/progression/{kindling,upgrade_db,paths_db}.gd`, `core/life/progression/skills/{bolt,lance,step,ward}.gd`.

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| core/player/player.gd | 962 | yes | Careful controller; 250-line tick (PROBLEMS A6); dead `hitstop`, `_wait`, `_waiting` |
| core/player/player_locomotion.gd | 477 | yes | Solid; dead ChargeOrb/Halo build (L-10); slide-hop speed (WAN-16) |
| core/player/player_traversal.gd | 575 | yes | Solid; mantle comment wrong (L-13); steep guard bypass (L-14) |
| core/player/player_evasion.gd | 331 | yes | Step perma-evade and invisibility (WAN-3) |
| core/player/player_vitals.gd | 483 | yes | Stepped riposte slow-mo (WAN-18); tick phase (L-11); prints (L-15) |
| core/player/player_casting.gd | 330 | yes | Aim ring vs lock (L-9); whole-group assist scan (L-12) |
| core/player/player_targeting.gd | 358 | yes | Uncapped facing in fights (L-24); stray timers (L-25) |
| core/player/player_camera.gd | 519 | yes | Best system in the slice; `_pass_t` tick phase (L-11) |
| core/player/player_interaction.gd | 94 | yes | Fine |
| core/player/player_mount.gd | 62 | yes | Fine |
| core/player/staff_arts.gd | 669 | yes | No scaling, trigger jam, "no breath" flood (WAN-2); per-finisher mesh (L-23) |
| core/player/stamina.gd | 147 | yes | Breath never grows (hooks unwritten); tick phase (L-11) |
| core/player/impact_feel.gd | 88 | yes | Fine |
| core/player/grapple.gd | 273 | yes | Fine; `_scan_t` tick phase |
| core/player/grapple_anchor.gd | 70 | yes | Fine (its light has no `light_class` meta) |
| core/player/ash_mound.gd | 81 | yes | Fine (light has no `light_class` meta) |
| core/player/bolt_pool.gd | 89 | yes | Fine |
| core/player/default_loadout.gd | 88 | yes | Legacy branch only for zz (L-19) |
| core/player/magic_bolt.gd | 930 | yes | AoE on every bolt (WAN-4); Kindled Rift text (L-20); Splinter (L-21) |
| core/player/wanderer_gear.gd | 53 | yes | Overwrites the gear lantern energy (WAN-15) |
| core/player/wanderer_staff.gd | 71 | yes | Fine |
| core/player/wanderer_lantern.gd | 32 | yes | Fine |
| core/player/wanderer_clip_spec.gd | 93 | yes | Fine; no crawl, peal, storm or knives clips (L-31, WAN-9) |
| core/player/wanderer_clips.gd | 973 | part (1-260, 432-447, cast(), 878-888, 920-930) | Heavy hit full-body (WAN-6); rest for another sweep |
| core/player/character_rig.gd | 2454 | part (140-275, 439-460, 555-572, 1085-1142, 1483-1488, function list) | Hero pose is fallback-only (L-30); rest for another sweep |
| core/player/wanderer_look.gd | 232 | part (grep: orb, setup, tick) | Orb not tinted by core (L-18) |
| core/player/wanderer_casts.gd | 278 | no | Reached only by the procedural fallback (L-30) |
| core/player/wanderer_body.gd | 326 | no | Builds the hidden merged body (L-17) |
| core/player/wanderer_gen.gd | 1423 | no | Procedural garments; hidden in clip mode |
| core/player/wanderer_tex.gd | 521 | no | Also used by `core/enemy/boss_look.gd` |
| core/player/wanderer_motion.gd | 524 | no | Live in clip mode: needs a sweep |
| core/player/wanderer_layers.gd | 154 | no | Live in clip mode: needs a sweep |
| core/player/wanderer_idles.gd | 195 | no | Live in clip mode: needs a sweep |
| core/player/wanderer_piece.gd | 134 | no | Merged-body builder |
| core/player/bolt_streak.gd | 101 | no | Bolt ribbon |
| core/skills/skill.gd | 69 | yes | Fine |
| core/skills/skill_book.gd | 582 | yes | No buffer (WAN-17); heat unseen (WAN-7); legacy stubs; `_now` dead |
| core/skills/skill_bolt.gd | 55 | yes | Stock ignores power (WAN-14) |
| core/skills/skill_lance.gd | 48 | yes | Fine |
| core/skills/skill_nova.gd | 120 | yes | False "unmakes shades" (WAN-5) |
| core/skills/skill_ward.gd | 22 | yes | Fine |
| core/skills/skill_step.gd | 23 | yes | Fine |
| core/skills/skill_sealed.gd | 34 | yes | Fine (its refusal FX is debounced) |
| core/skills/combat_state.gd | 370 | yes | Nova burst through walls (L-4); DoT crits (L-5); "crumb" (L-6) |
| core/skills/afflict.gd | 367 | yes | Burns bypass CombatState (WAN-13); freeze known in PROBLEMS |
| core/skills/aim.gd | 104 | yes | Fine |
| core/skills/bound_shade.gd | 241 | yes | Fine; low value (WAN-4) |
| core/skills/combo.gd | 50 | yes | Wall clock (WAN-19 class) |
| core/skills/lantern_ward.gd | 118 | yes | Dome lasts LIFE only (L-1) |
| core/skills/nova_wake.gd | 31 | yes | Fine |
| core/skills/orb_core.gd | 60 | yes | Tints the hidden body (L-18) |
| core/skills/shade_knife.gd | 95 | yes | Bypasses CombatState (WAN-13) |
| core/skills/skill_familiar.gd | 104 | yes | Fine; pose overrides own clip (WAN-9) |
| core/skills/skill_knives.gd | 68 | yes | Weak (WAN-4) |
| core/skills/skill_peal.gd | 138 | yes | Echo FX place (L-2); bypasses CombatState |
| core/skills/skill_storm.gd | 122 | yes | Weak; bypasses CombatState; null attacker (L-7) |
| core/skills/skill_tether.gd | 246 | yes | Boss haul teleport (L-8); pose override (WAN-9) |
| core/skills/skill_well.gd | 67 | yes | Pose override (WAN-9) |
| core/skills/tether_chain.gd | 213 | yes | Fine (180-instance MultiMesh per throw) |
| core/skills/tether_drag.gd | 63 | yes | Fine |
| core/skills/umbral_well.gd | 250 | yes | Wander ignores ground (L-3) |
| core/items/gear_db.gd | 521 | yes | No defensive stat (WAN-1) |
| core/items/gear_stats.gd | 266 | yes | Fine |
| core/items/gear_runtime.gd | 517 | yes | Lantern energy overwritten (WAN-15); tick phase (L-11); L-33 |
| core/items/gear_drop.gd | 117 | yes | Drifts through floors (L-26) |
| core/items/rewards.gd | 39 | yes | Fine |
| core/items/equipment_piece.gd | 43 | yes | Fine |
| core/items/boot_piece.gd | 37 | no (grep) | Legacy only (L-19) |
| core/items/gauntlet_piece.gd | 39 | no (grep) | Legacy only (L-19) |
| core/items/lantern_piece.gd | 38 | no (grep) | Base of WLantern |
| core/items/staff_piece.gd | 109 | no | Base of WStaff |
| core/items/mesh_piece.gd | 23 | no (grep) | Legacy only (L-19) |
| core/items/item_db.gd | 162 | no | Economy: another sweep |
| core/items/loot_db.gd | 98 | no | Economy |
| core/items/loot_bag.gd | 266 | no | Economy/UI |
| core/items/loot_model.gd | 148 | no | Loot look |
| core/items/gather.gd | 94 | no | Gathering |
| core/items/gather_node.gd | 162 | no | Gathering |
| core/items/vendor.gd | 181 | no | Economy |
| core/anim/clip_mixer.gd | 367 | part (196-210) | `over` has no mask by default (WAN-6) |
| core/anim/foot_lock.gd | 108 | yes | Good |
| core/anim/gait_sync.gd | 21 | yes | Good |
| core/anim/leg_ik.gd | 249 | no | Needs a sweep |
| core/anim/cloth_springs.gd | 214 | no | Needs a sweep |
| core/anim/cloth_collide.gd | 180 | no | Needs a sweep |
| core/anim/cloth_body.gd | 482 | no | Needs a sweep |
| core/anim/robe_cover.gd | 583 | no | Needs a sweep |
| core/anim/robe_grid.gd | 534 | no | PROBLEMS covers the robe's stretch (lines 352-368) |
| core/anim/robe_sim.gd | 852 | no | Needs a sweep |
| ui/hotbar.gd | 604 | yes | Dead branches (L-28); wrong canvas in fallback (L-29) |
| ui/combat_text.gd | 131 | yes | Fire mending never pops; `_last_gloom` (L-27) |
| ui/combo_readout.gd | 77 | yes | Fine |
| ui/gloom_meter.gd | 75 | yes | Good |
| ui/growth.gd | 1606 | part (grep: 46, 669, 853, 962, 1138-1178, 1246-1322, 1399-1431) | False Nova line (WAN-5); place lines (WAN-11) |
| ui/growth_card.gd | 296 | part (1-25) | Needs a sweep |
| ui/gear_panel.gd | 954 | no | Needs a sweep (L-33's guards) |
| ui/gear_widgets.gd | 135 | no | Needs a sweep |
| ui/gear_doll.gd | 154 | no | Needs a sweep |
| ui/gear_slot_view.gd | 196 | no | Needs a sweep |
| ui/gear_icons.gd | 240 | no | Needs a sweep |

Read in full: 61 of 100 files, 13,054 of the slice's 28,768 lines; partly: 6 files (5,928 lines, about a fifth of
them read); not read: 33 files (9,786 lines: the procedural body, the cloth and robe simulation, the gear and economy UI,
the legacy pieces). Those are left for another sweep.
