# Fix log 11: systems and the loop (SYS-1..12, line notes; EN-6 trophies, EN-7, EN-15; WAN-1, 10, 11, 14)

Fixer: systems. Started 30 Nov 2026. Godot was not run (another agent runs the game from this tree). Every .gd edit was
checked with `gdparse`; `tools/lint.sh` before and after. "Verified" below means read in the current code, not played.

## 0. Growth numbers (for the wanderer fixer: read these first)

| What | Before | Now | Where |
|---|---|---|---|
| Wounds a level | +3 (120 -> 210 at L30) | **+4** (120 -> 240 at L30) | kindling.gd WOUNDS_PER_LEVEL |
| Breath a level | none (flat 100) | **+1** (100 -> 130 at L30), written to `Stamina.breath_max` | kindling.gd BREATH_PER_LEVEL, apply() |
| Spell power a level | +1.5 % | +1.5 % (unchanged) | kindling.gd |
| Vestment base stat | Gloom held 5 + 2/level | **Wounds 6 + 2/level** x rarity strength (Worn L0 6; Kindled L3 15; Hallowed L4 21; Reliquary L5 29; Umbral L6 38) | gear_db.gd BASE |
| New affix "of the Mended Plate" | - | +4..8 Wounds (Worn roll; x strength, +10 %/level), vestment and girdle | gear_db.gd AFFIX |
| New affix "of the Long Breath" | - | +4..8 Breath, girdle | gear_db.gd AFFIX |
| Hild's third work | "Shod the staff" +6 % spell power | **"Riveted plates" +15 Wounds** | hearth_db.gd WORKS |
| Gloom held over the base | uncapped (~+272 possible) | **capped at +100**; gather multiplier floored at **x0.6** | kindling.gd refresh() |
| Gloom gather by country | flat | **x(1 + 0.04 x tier)** where the wanderer stands (tier 6: x1.24) | kindling.gd _region_tick |

Keys the runtime writes: `DB.live.wounds_add` (level + gear + works) -> `Player.wounds_max = base + wounds_add`;
`DB.live.breath_add` -> `Stamina.breath_max = Stamina.MAX + breath_add`. If core/player changes `wounds_max`'s base or
`Stamina.MAX`, these still add on top (kindling reads the player's own numbers once, as before).

Blows to hollow (wretch 25, husk 32 before tiers; my arithmetic, not measured): start L0 tier 0: 4.8 / 3.8.
End of night one, L25, tier 5 (x1.5), Reliquary vestment L5 + one plate affix: ~261 Wounds: 7.0 / 5.4.
Deeper Night 1, L28, tier 8 (x2.05): ~290 Wounds: 5.7 / 4.4. The Ascended Warden at his L18 gate: 5.0 / 3.9 (was 4.1 / 3.2).

## 1. Economy targets (written before the tables were changed)

Acts: five, one per great one (story fixer's acts.gd). Kindling gates count great ones felled **in any cycle** (0 = Act I,
1 = Act II ... 4 = Act V, 5 = after the Warden). Sources below are the audit's tallies (re-checked: my parse of
core/story/quest_chains*.gd finds 177 quests, 115 with ash, 2,827 one-time quest ash by act stage: S1 360, S2 238,
S3 339, S4 932, S5 958; dailies 10-24 each). "Kills ~250 an act" is an assumption (not measured).

**Sources, night one, after the cuts** (mine, and the ones asked of others in section 3):
quests x0.35 (~1,000-1,360), kills 1 each (~1,250), rares x0.5 (~755), chests x0.5 (>=1,050), secrets cut to ~300 (the
puzzles pay charms and cores now), guardians 364, elites 258, bosses 5 x 50, lamps ~190: **~5,500, about 1,100 an act**.
Without the cuts asked of others: ~8,900.

**Sinks, one-time:**
- Kindling, everything: **3,785 ash and 41 relic fragments** (was 1,064 and 4). Spell ranks 20/55/120 (rank III + 2
  fragments) x 11 spells = 2,145; embers 770; learning 125; oaths 30/70/120; six rites 420 (+7 fragments); two forged cores 105.
- A realistic build (five slotted spells to III, every ember, three learned, three oaths, six rites, two cores): ~2,615.
- Hearthfire 30/60/110/180 (+0/1/3/5 fragments) = 380; Hild's works 240; Brannoc's bells (the road's toll waived) 90.
- Gear raises: ash 6 + 6(lv+1) + 4 x rarity (was 4 + 4(lv+1) + 3r): a Reliquary piece to its cap ~180, four ~650.
- Horses 285 (not mine, unchanged).

**Repeatable sinks:** the road's toll (1 a 40 m, 2..20, + 4 % of carried, until the bells), the death toll (15 % of
carried from the third fall, 20 % in the Deeper Night, no cap; the rested pool is spent too), Unremembering 10 a step
(was 3), oath forswearing (no refund), reforge, meals, the rest tithe (any kindled fire, 40).

**Per act (with the cuts):**

| Act | earned | Kindling that opens | other sinks | carried after |
|---|---|---|---|---|
| I (gate 0) | ~900 | ranks I of the taught four + Tether 125, embers I 60, oath I 30: ~215 | Hearthfire I, two works, a horse, early raises, tolls: ~260 | ~425 |
| II (1) | ~1,000 | Nova I, Well and Shade, ranks II, Warmth II, Quick I, Bramble: ~600 | Hearthfire II, works, raises, tolls and falls: ~410 | ~415: buys nearly all |
| III (2) | ~1,100 | Banked II, Will II, the Charm Cord, oath II, the Peal, Deep, Count: ~400 | horse, raises, falls: ~330 | ~785 |
| IV (3) | ~1,100 | ranks III (+2 fragments each), embers III, the Anchor rite (Shade Knives): ~1,075 | Hearthfire III, the bells, raises, falls: ~530 | must choose: ~70 % of what opened |
| V (4) | ~1,150 | Banked III, oath III, the Crown rite (Rift Storm): ~385 + IV's leftovers | Hearthfire IV, raises, falls: ~450 | catches up partly |
| after | Ledger bounties | Open Sky 120 + 3 fragments; Ledger ranks unlock cords and Path steps | | |

Target met on paper: a full night one buys about 60-70 % of the full Kindling (3,785) beside the Hearthfire, so builds
differ again; the five slotted spells and three oaths are choices; Act IV is the squeeze. Without the cuts asked of others
the player buys nearly everything by Act V (still a large change from "everything by Act II").

## 2. Findings

Every finding was re-read in the current tree before it was changed; line numbers below are the files as left.

### SYS-1 ash floods: DONE (my files), quest/chest/rare cuts NEED others
- Verified: quests ~2,800-3,900 one-time ash (my parse: 2,827 by stage), Kindling 1,064, toll `min(have)`, death toll 1/12 cap 40.
- Kindling repriced and gated over five acts: `core/life/progression/upgrade_db.gd` header 5-12, EMBERS 26-41, SPELL_COST/GATE/FRAG
  44-47, learn costs, CORES forge 45/60, OATHS 30/70/120 at gates 0/2/4, RITES 40-120 (+fragments), `next_of` returns `frag`.
- Fragments are a real sink now: rank III of every spell and the third embers take 2, three rites 2-3, the Hearthfire 1/3/5.
  `kindling.gd` why_not/buy check and spend them (`_spend_frag`, which emits `item_gained`).
- Boss ash 25 -> 50 (`item_db.gd` ASH_PER_BOSS). `ItemDB.ASH_SCALE` + `scaled_ash(n, source)` (item_db.gd, end): quest 0.35,
  chest 0.5, rare 0.5, for the callers in other systems (section 3). Quest XP still reads the table's own number (level.gd quest_xp).
- Toll: `core/world/fire_road.gd` toll(): 1 a 40 m (2..20) + 4 % of carried; travel() refuses a hand that cannot pay (no
  empty-hand escape); Brannoc's bells waive it. The Ember Road vow's hidden waiver removed.
- Death: `core/story/ember_trace.gd` _toll: 15 % of carried (20 % in the Deeper Night), min 3, no cap, from the third fall;
  a fall also spends the rested-XP pool and puts Rested out (`_spend_rest`), the waiver vow spares only the ash.
- Respec: Unremember 3 -> 10 a step (`hearth_db.gd` UNREMEMBER_PER).
- Stale comments rewritten: upgrade_db.gd header, hearth_db.gd TITHES note.

### SYS-2 the Deeper Night: DONE except (d) acts.gd (NEED story fixer)
- (a) `core/life/encounters/tiers.gd`: depth is regional (`BOSS_COUNTRY`, `depth_at`, `country_depth`); in NG every great one
  counts and +2 a cycle; night_depth() is now the whole night's share (Warden 1 + 2 ng). NG1 starts deeper than night one
  ended everywhere (Hearthward 1 -> 3; henge 4 -> 6; summit 6 -> 9).
- (b) `core/items/gear_runtime.gd` _on_boss: `boss_drops[id]` holds the cycle paid; NG hoards put a missing legend first,
  roll the second piece at "umbral" odds and double the shards.
- (c) `paths_db.gd` earned(): level + max(this cycle, `felled`) + `ledger_pts`. `felled` is kept by `upgrade_db.gd` felled()
  (seeded from bosses_slain and owned trophies, so older saves recover) and `kindling.gd` _on_boss.
- (d) The Kindling's gates now read `felled` (kindling.gd bosses()), so they no longer re-lock. Acts._compute stage -> NEED.
- (e) `core/story/long_ledger.gd` UNLOCKS: ranks 2/5/7 give a Path point (tree of 38 = 30 levels + 5 + 3), ranks 3/9 a charm
  cord (`upgrade_db.gd` slots()). Synced into the progression state (`sync_unlocks`); toasts on the rank-up.
- The bell's note said "the three who hold the valley" -> "the five great ones ... hoards are theirs to give again" (director.gd).

### SYS-3 one stat pool: DONE in part
- Gear traits deleted (`gear_db.gd` TRAITS = {}, roll_trait returns ""): six copied a charm or the Thorn Heart's rite,
  ash_hunger doubled kill ash; kill_spark and peal_echo moved to the new bounty charms (Varr's Signet, the Echo Bell).
  An older piece's trait is read as nothing (gear_stats.gd no longer reads it).
- Set four-piece bonuses are numbers now (no rosary/hook/chalk/tally/lash_every copies): gear_db.gd SETS.
- Fewer shops of spell power: Hild's "Shod the staff" (+6 %) is "Riveted plates" (+15 Wounds, same id so a save keeps it);
  the Sharp meals give Wounds instead of power (hearth_db.gd MEALS). Left: Embers (Will), the Rift Path, gear focus, level.
- Renames: Path r_marks "Counted Marks", r_ember "Spreading Coal", w_stride "Far Step"; vow roads "Wayfarer's Memory",
  banked "Afterglow" (paths_db.gd, vows.gd).
- The 0.4 cooldown floor is shown: growth.gd `_stats` uses it; the Quickened Flame value says "(the most there is)".
- NOT done: Paths limited to movement and the Gloom, and verbs for the Path capstones: both need new behaviour code in
  core/player / core/skills (no unclaimed hook exists: I listed every key the skills read). NEED (section 3).

### SYS-4 the Gloom clock: DONE except the Ward drain (NEED)
- `kindling.gd` refresh(): Gloom held over the base capped at +100 (GLOOM_ADD_CAP), gather multiplier floored at 0.6
  (DARK_FLOOR); the raw values stay in DB.live (`gloom_add_raw`, `dark_mult_raw`); growth.gd shows the caps.
- `kindling.gd` _region_tick: gather x(1 + 0.04 x tier) where the wanderer stands, pushed when the tier changes.
- The vestment no longer gives Gloom held (it is armour). The Ward's 25-a-cast drain is core/skills/lantern_ward.gd: NEED.

### SYS-5 exploration pays coin: DONE
- `core/life/secrets/pages.gd` REWARDS: eight charms and both found cores are hidden places' rewards (pell, crypt, barrow,
  bells, oak, boathouse, cist, singing; spill = Cinder Core, corvin_sluice = Rime Core); ash cut to ~300 in all.
  Maud's candle stays in the open (the teaching find). `upgrade_db.gd` CHARM_SPOTS/CORE_SPOTS carry `secret` and a true
  "where"; `kindling.gd` _lay_charms skips them.
- Verb gates (`pages.gd` VERB_GATE, `state.gd` cache/verb_wanted): Corvin's Sluice wants Rift Tether, the Listener's Cairn the
  Founder's Peal, the Sunken Boat-House Shade Knives; the cache says what it wants until then.
- `core/world/realm/explore/explore_sites.gd`: the seven chest slots holding keepers' relics hold a relic fragment instead.
- `state.gd` take(): the toast lists only what was gained (no "x1", no already-owned unique).

### SYS-6 trophies that never arrive: DONE (with EN-6's trophy half)
- `item_db.gd`: oak_heartwood, echo_bell, varrs_signet, brine_censer are charms; `upgrade_db.gd` CHARM_FX/ELITE_CHARMS rows.
- `director.gd`: a save holding them in `trophies` gets them on load; the dead "Kept for you at the Keg" branch removed.
- Rites: "The Anchor's Cut" (anchor_stone, teaches Shade Knives) and "The Unspoken Edict" (crown_shard, teaches Rift Storm),
  `upgrade_db.gd` RITES; kindling.gd buy() teaches; growth.gd RELIC_ROWS/RELIC_FROM list both trophies.

### SYS-7 two fast travels: DONE except feature_tips (NEED)
- Brannoc's bells are folded into the road: hearth.gd walk/walk_targets/why_not_walk deleted; hang_bells (90 ash, Hearthfire III)
  now waives the toll (`HearthDB.bells_hung`, fire_road.gd toll()); growth.gd's walk page and actions removed.
- Vows: Light Step reworded ("When you fall ... without its tithe"); Kin of the Ember Road no longer waives the toll unsaid.

### SYS-8 two nights: DONE in my files; shop stock and ale NEED village
- Night-ward ends when `Days.current()` turns and survives a reload (hearth.gd step/_ensure/tithe; `_night()` removed).
- The rest tithe is paid at any kindled fire (40 ash), so it is the way to fill the pool away from home (hearth.gd why_not_tithe).

### SYS-9 fires: DONE except the prompt merge (NEED)
- Hearthfire tiers need 3/8/15/25 fires lit anywhere (`hearth.gd` fires_lit(); `hearth_db.gd` TIERS) and 0/0/2/4 great ones.
- The checkpoint prompt says "Claim the fire" (fire_spot.gd), not "Rest". One prompt with two actions needs a second action
  on Interactable (core/world/interactable.gd) and the player's interact code: NEED.

### SYS-10 later acts add numbers: DONE except capstone verbs (NEED)
- Shade Knives (Act IV, the Anchoress) and Rift Storm (Act V, the Crown) are taught by trophy rites; ranks III open at gate 3,
  the last vow at 4; every act opens something (section 1).
- Vows: Cartographer's Eye -> "Bounty-Taker" (an elite or rare felled clears the dark and mends you), Keeper of the Door ->
  "Breaker of Seals" (a seal broken clears and mends you, 3 ember shards; seals reset in NG). Old picks are read as the new.

### SYS-11 item-level gate: comment fixed; the gate itself NEED (acts.gd)
### SYS-12: "of the three" DONE (kindling.gd _gate_text, all three texts); ORDER `varrs_signet` now defined; gather.gd's rift
keep-out moved by Endgame.O2 (not checked against the ground: Godot not run); the horse hint is first_hour.gd: NEED.

### EN-7 / EN-15
- EN-7 DONE: regional depth (above); TIERS extended to 9 (Starless Night, The Long Dark, Night Without End: hp 3.5/4.1/4.8,
  blows 1.8/2.05/2.35), night one capped at 6 (`Tiers.top()`); LEVEL_BAND and `behave` extended; tides use depth_at.
- EN-15 DONE: director.gd _on_boss raises `dmg_mult` by 0.2 a cycle (zones and named blows read it; melee too) instead of
  strike_gloom; sets meta `ng_dmg` so the status line can tell it from an enrage (NEED core/enemy/enemy_status.gd).

### WAN-1, 10, 11, 14 (from the coordinator)
- WAN-1 DONE: numbers in section 0 (kindling.gd, gear_db.gd, hearth_db.gd; Breath written to Stamina.breath_max).
  kindling.gd also keeps Wounds below a shrinking max (a meal or a piece gone never hollows you).
- WAN-10 DONE: gates to 4, texts "of the great ones".
- WAN-11 DONE: verified the Cinder Core at (9.5, -13.5) and the Clapper at (-13, -11.5) against the rift region at x 434-494;
  both are hidden places' rewards in the Rift now (the spill, the Fallen Bells), and the Kindling's hint names those places.
- WAN-14 DONE: `upgrade_db.gd` tier_of counts learned spells, not known-minus-five; kindling.gd uses the tuned skills once a
  Path step or the first level is held.

### Line-level notes
- core/items: gather_node XP from LevelDB (DONE); hoard twice the same legend (DONE, `_missing_legend(st, except)`); Umbral
  chest piece without legend (DONE, `_umbral`: legend or Reliquary); loot_bag toast for capped uniques (DONE); silent pour past
  LIVE_CAP (DONE: oldest by instance id, toast) in loot_bag and gear_drop; label 9 m vs 12 m (DONE); `=Color` (DONE); NAMED
  off-slot affixes hermit_shawl/shutter_hasp (DONE); tollmans_ring named "Tollman's Coin-Ring" (DONE); item_level comment
  (DONE); randi_range(0,3) fallback (DONE); gear_stats `tmp` (comment says it is one table; behaviour unchanged); staff_piece
  rotation_deg (DONE); lantern_piece dead shadow settings (DONE; the audit's 174-176 was wrong, the file is 38 lines).
  loot_chest.gd GEAR_SRC vs loot_db CHEST_SRC: loot_chest.gd is not mine: NEED (delete its dead GEAR_SRC).
- progression/world: camp "Rested." and pad key (DONE: one line, "Whole again."); prefix-matched reasons (DONE:
  FireRoad.blocked_code); no camera -> silent (DONE: toast); four toasts (DONE: one line, Brazier.remember(by, quiet));
  brazier `_far_t = 0.5` (DONE: TickPhase.next; `_wake`'s 0 kept, the nap length carries the phase); three fire-name tables
  (DONE: hearth.fire_name and the kindle toast use Brazier.display_name); post-boss toast (DONE); kindling header (DONE);
  double charm toast and "sockets" (DONE: kindling's one toast says "cords"; charm_pickup/core_pickup no longer toast);
  fragments without item_gained (DONE: kindling, hearth); `_nearest_fire` (DONE: Groups.BRAZIER); discovery XP for banners and
  the double key (DONE: hearth.gd NOT_PLACES, "THE DOOR ...", area cards keyed "place:<region>"); shards_supported (DONE,
  removed; smelt rides save_soon); stale pickup comments (DONE); charm_chest release (DONE, removed: no callers);
  travel.gd doc comment (DONE) and the slot text (DONE: "great ones felled" from `felled`, and the Deeper Night).
  "At the fire" four distances: SKIPPED for three of them (5 m menu reach, 9 m home green, 28 m the tithe vow's "fight where
  you can see your fire" are different things); ui/world_map_travel.gd's 9 m for the same "at a fire" as kindling's 5 m: NEED.
- ui: shop.gd dead ternary, header, merchant voices, "tonight" text (DONE); hud_forge halo comment (DONE); hud_rest tick
  (DONE, TickPhase first/next); long_ledger used-before-check (DONE) and Timer -> TickPhase (DONE); village_shop ale and the
  "Sold out until tomorrow night" clock: NEED (village); codex.gd and acts.gd notes: NEED (UI / story).

### From the camera fixer (fix_02_camera.md "Needs from others", 30 Nov)
- CAM-21 DONE (the cheap fix): `core/world/camp_rite.gd` dips through black at both cuts (`_dip`: black at once, the cut under
  it, the picture back over 0.45 s in, 0.35 s out, 0.2 s when a blow breaks the camp; its own layer 67 frees itself). Not a
  CineScene: the rite keeps its own camera.
- CAM-17 DONE: the camp's lens is an absolute 50 degrees vertical (`CAMP_FOV`), not `Settings.fov * 0.92`.
- CAM-30 note DONE: with one kill the line reads "One put down since the last fire: X." (no "and 0 more behind them").
- CAM-29 (the fire flight lands under an 80 % ember-dark, not black): verified at `core/world/fire_flight.gd:128`
  (`smoothstep(0.86, 1.0, t) * 0.8`). fire_flight.gd is not in my files (I have fire_road.gd, the menu, and travel.gd,
  whose fade is the scene change's, layer 80, not the flight's): NEED world fixer.
- Deeper Night replays: `director.gd` begin_deeper_night refiles the great ones' first-rise scene flags (`cine_boss_*`) with
  the ending flags, so each great one's intro plays once more per cycle; story scenes do not replay.

### Follow-ups (30 Nov, after the first hand-back)

From the wanderer fixer (fix_04_wanderer.md "Needs from others"), each verified in the code first:
- (1) DONE `core/life/progression/skills/nova.gd`: the tuned ring is `SkillNova.RING_DMG + MARK_DMG` a Mark (2 + 1.5; it was
  1 + 1, weaker than the stock Nova once anything was bought); the Oath of the Tally adds 0.5 a Mark (TALLY_MARK); the
  no-combat fallback and the Wider Ring's echo go through `CombatState.strike`. Header text: motes mend Wounds.
- (2) DONE `progression/skills/step.gd`: the Long Stride shock through `CombatState.strike`; header "mends 3 Wounds";
  Slip's `slip_lash_until` on `Player.now()`, and `progression/skills/bolt.gd` reads it and keeps its chain window on
  `SkillBolt._clock(book)` (both ends are mine, so they moved together).
  SKIPPED: `fx/ward_aura.gd` boost_until on Player.now(): its reader is `core/skills/skill_book.gd:96`, still the wall
  clock; moving the writer alone would end every boost at once. NEED (wanderer fixer): switch skill_book.gd:96 to
  `player.now()` and tell me, then ward_aura.gd:53 follows (one line).
- WAN-3 DONE `kindling.gd` _apply_skills: the Step's cooldown never under `SkillStep.min_recovery(book)`.
- (3)+(4) DONE `upgrade_db.gd` texts: Peal 2.5 damage, Well 2.5 + 1 a Mark, Bound Shade 1 a dart and Last Breath 3, Kindled
  Will "every spell and the staff", Oath of the Tally "0.5 more a Mark (2 a Mark)", the Cinder Core's Kindled Rift line gone.
- (5) DONE `paths_db.gd` capstones: h_edda {ward_mend 3.0, ward_life 2.0}, r_door {door_kept}, w_first {step_range 1.5,
  step_stride 2.0}; texts as the wanderer fixer wrote them. Verified the readers: lantern_ward.gd:141, player_evasion.gd:184-186,
  skill_book.gd:259. The capstones' old percentages (+20 Gloom, -8 % recovery +5 %, -15 % Step recovery, x0.94 gather) are gone.
- (6) DONE `gear_runtime.gd`: apply_look sets `light.set_meta(&"gear_energy", 1.0 + 0.04 x rarity)` (1.0 with no glass) and no
  longer writes light_energy (NEED visuals fixer: gloom_world.gd:109 multiplies it in); its 0.6 s look on TickPhase; reforge
  refuses a named piece ("its lines are its name"); salvage refuses a legend. A worn piece still salvages (the panel asks twice,
  and gear_test:188 expects the slot to empty).
- (7) DONE `gear_drop.gd`: a drop drifts and is taken only along the ground and within 1.2 m of height (SAME_LEVEL); walls
  are not tested (no ray: physics runs threaded, and a 4.5 m drift through a wall is the rare case left).
- (8) DONE `ui/growth.gd`: the Nova line "Pops spit, and breaks a Shade apart for a moment; only light ends it"; the Kindling's
  stat lines for Nova, Well, Bound Shade, Storm, Knives and Peal use the new numbers (verified in skill_storm/knives/peal.gd,
  umbral_well.gd, bound_shade.gd).

From the weather/audio fixer (fix_09_weather_audio.md) and the visuals audit:
- WX-11 DONE `core/world/brazier.gd`: the crackle starts at a random point of its loop (`_loop_start`) at load and at a kindle.
- WX-22 DONE: a lit fire hisses in rain: a RainHiss player (the rain_water bed pitched x1.7, 12 m) made only when needed,
  its level from `WxState.wet`/`front_rain` (not under `shelter`), updated on the fire's own half-second far check.
- WX-16 DONE in my files: charm_pickup and core_pickup `Sfx.chime("pickup")`, kindling.gd's purchase flare `Sfx.chime("fire")`,
  growth.gd's purchase sound `UiSound.play(self, "level_up")` (its own ward-chime player is gone). No other ward_chime in my files.
- LL-32 verified: the audit's 15.4 m is from before `_set_lit` used `_pool_range()`; the light now reaches 1.25 x the
  sanctuary (13.75 m for 11), where an omni falloff leaves the bright edge near 11 m. The real mismatch left was set_reach
  (after a Hearthfire raise the light fell to 1.0 x): both now use POOL_PAST 1.25. Rain still shrinks the sanctuary
  (WxState.fire_reach) and not the light: left as is.

From the story fixer (fix_01_story.md):
- Vow panel DONE `vows.gd`: offered by itself once per new tier (`Travel.story.vow_offered`), then at every camp while one
  waits (camp_rite.gd), no more two-minute re-opens; `Vows.offer(tree)` for the UI (NEED UI fixer: the Count's "A vow waits"
  row can call it).
- Quest ash at 0.35 verified in `core/story/quest_book.gd:477-480`, loot_chest.gd:134 and rares.gd:342 (all three cuts are in).
  Scarce pay for the cut: DECIDED NOT to add one. The tasks already pay 143 gear picks, 126 relic fragments, 78 ember shards and
  three charms, and their memory is untouched; more fragments or shards would move the flood to another currency. The cut
  ash (~1,900 over a night) is the point of SYS-1.
- Act gating verified: acts.gd BOSSES is now strictly in order (each great one after the one before; the Warden after all
  four), so "great ones felled" = the act reached, and the Kindling's gates 0..4, the Hearthfire's "2 great ones" (III) and
  "4" (IV), the rites (Anchoress -> Shade Knives, Act IV; Crown -> Rift Storm, Act V) and BOSS_COUNTRY all line up; acts.gd
  returns its last stage in the Deeper Night (SYS-2d done by the story fixer).

## 3. Needs from others

- **Story fixer (core/story):**
  - (DONE by them, verified quest_book.gd:477-480) `quest_book.gd` grant(): pay `ItemDB.scaled_ash(a, "quest")` instead of `a` (and show that number in the reward line /
    quest log); keep `LevelDB.quest_xp` on the table's number. This is the largest source (SYS-1); the economy targets assume it.
    Pay the cut difference in scarce things where a task has none (a gear pick, a charm from QUEST_CHARMS, fragments).
  - (stage part DONE by them, verified acts.gd:157-158) `acts.gd`: treat `ng > 0` as the last open stage (SYS-2d: the bell sends countries back to stage 2 and hides their tasks);
    the item-level gate as a warning, not a lock (SYS-11); "The fifth great one" note. Kindling gates count great ones felled
    in any cycle 0..4 = Acts I..V (upgrade_db.gd header): please keep that mapping if the acts change.
  - `feature_tips.gd:55` road line ("K, then Hearth, then Bells") is wrong now: the bells waive the road's toll, they are not a
    road (SYS-7). `first_hour.gd:56` stays right; `first_hour.gd:60` horse hint: the palfrey is 1.87x a sprint (SYS-12).
  - `vow_voice.gd` LINES: add "bounty" and "seals" (the vows that replaced "cartographer" and "keeper"); the old two are unused.
- **World fixer (core/world/realm):** (scaled ash DONE by them, verified loot_chest.gd:134) `loot_chest.gd` open(): pay `ItemDB.scaled_ash(n, "chest")` for grave_ash; delete its dead
  GEAR_SRC (it disagrees with LootDB.CHEST_SRC on "reliquary" and is never used: gear_runtime has roll_chest).
- **Enemy fixer (core/enemy):** (rare ash DONE by them, verified rares.gd:340-342) `rares.gd`: pay `ItemDB.scaled_ash(ash, "rare")` and drop the x2 at tier 3+ (tiers now go to 9
  in the Deeper Night, so that doubling would grow); `enemy_status.gd:30`: a boss's `dmg_mult` above 1 because of the Deeper
  Night is not an enrage: divide by `get_meta(&"ng_dmg", 1.0)` before the "Enraged" test.
- **Wanderer fixer (core/player, core/skills):** `lantern_ward.gd` drain: cap it so a cast never takes back more than about half
  the Gloom its cooldown gathers (SYS-4). Path capstone verbs (SYS-10: h_edda, r_door, w_first want a behaviour, not a %): tell
  me the hook key and I put it in paths_db.gd's fx. (DONE since: the Ward drain cap and the three capstone keys, see Follow-ups.) Section 0's growth numbers: Wounds and Breath are written by kindling.gd.
- **Village (core/life/village):** `village_shop.gd` restock and "Sold out until tomorrow night" on `Days.current()` (SYS-8);
  the Keg's ale (14 Gloom for 1 ash, three a 600 s "night") is still Gloom for almost nothing: price it 4-6 ash.
  `village_shop.gd:334` calls `hearth.shards_supported()`: kept (always true); it can be dropped there.
- **UI fixer:** `ui/world_map_travel.gd`'s 9 m "at a fire" vs kindling.gd FIRE_REACH 5 m; one prompt with two actions at a
  fire (SYS-9) needs a second action on core/world/interactable.gd; `ui/codex.gd` dead region-banner code and "Relic lore" page.
- **Wanderer fixer:** core/skills/skill_book.gd:96 `boost_until` on `player.now()` (then ward_aura.gd:53 follows).
- **Visuals fixer:** core/world/gloom_world.gd:109 multiply the lantern's energy by `get_meta(&"gear_energy", 1.0)` (WAN-15).
- **World fixer, fire_flight.gd:128** (CAM-29): land under black at the cut, not 80 % ember-dark.
- **world_events.gd:249** (core/world): `clampi(tier + 1, 0, Tiers.TIERS.size() - 1)` can reach tier 7 on night one; use
  `Tiers.top()` as director.gd does now.

## 4. Tests to run

From `tools/code_graph.py impact` over the 36 files I edited (98 tests): act2_test acts_test arena_gate_test boss_test
camp_tables_test char_screen_test cine_lib_test clock_test combat_qa_test combat_r31_test combat_r33_test cover_test
critD_sound_test crypt_r34_test encounters_test enemies_r31_test enemies_r33_test enemies_r34_test enemy_ai_test
escort_defend_test floor_fight_test flora_r34_test fog_tier_test foley_test gear_test gloom_tick_test grounded_test guide_test
hearth_test hearth_tithe_test horse_course_test horse_walls_test interp_audit_test lamps_test layout_r34_test life_test
living_realm_test loot_r33_test lore_codex_test nav_reach_test nav_test night_life_test night_light_test opening_test
palette_test path_index_test persist_test placement_cache_test placement_test places_r34_test progression_test quest_test
quest_verbs_test quests_r33_test quests_r34_test quests_r38_test r30_design_test r36_world_test raids_r34_test
ranged_facing_test realm_lore_test rebind_test rebuild_test rewards_test ride_sync_test robust_test save_recover_test
secret_expansion_test secrets_test session_state_test skill_test sky_chain_quest_test slots_test sound_rework_test spawns_test
spell_staging_test star_crater_test static_draws_test storage_save_test story_test talk_frame_test text_director_test
threshold_quest_test threshold_walk_test towns_test trail_route_test ui_r33_test upward_falls_quest_test village_test
wanderer_power_test wayside_test world_map_test world_poi_test world_r30_test world_r33_test world_react_test world_sound_test
world_weather_test.

**Expected to fail until their numbers are updated (I changed what they check; zz/ is not mine):**
- encounters_test `_tiers`: "a felled boss deepens the night" (Hearthward stays 0, the rift 4: depth is regional); "ng: two
  tiers deeper" (Hearthward reads 3 in NG1: the Warden's +1 and +2).
- hearth_test: Hearthfire tiers need 3/8/15/25 fires (VState.kindled_override 1 and 3 are too few); tier I costs 30;
  `walk_targets`/`walk` are gone (the bells waive the road's toll).
- hearth_tithe_test:65: away from the green the rest tithe now says "Only at a kindled fire." (it is paid at any fire).
- progression_test: prices (oath 12 -> 30, Will 10 -> 25, ...), gates (rank III at 3 great ones), "all charms laid in the
  world" (only Maud's candle lies in the open: CHARM_SPOTS with `at`).
- skill_test `_s_loadout`/cores: 200 ash no longer covers Tether 25 + Well 45 + Shade 55 + Prism 45 + Lodestar 60.
- secrets_test:109 the Founder's coffer pays 12 ash and the Clapper (was 30); :272 an elite guardian pays 10 (was >= 15);
  secret_expansion_test / star_crater_test / sky_chain_quest_test / upward_falls_quest_test if they check ash amounts.
- gear_test, loot_r33_test: the vestment's base is Wounds, traits never roll, upgrade_cost is 6 + 6(lv+1) + 4r, sets' fours.
- rewards_test reads ItemDB.ASH_PER_BOSS (50): should pass.
- world_r33_test: the road refuses a hand that cannot pay its distance toll; the test travels with no ash (give it ~30).
- spell_staging_test: the tuned skill scripts now replace the stock ones from level 1 or the first Path step (WAN-14); a
  check that expects the stock script after kills that reach level 1 will see the tuned one.
- wanderer_power_test, gloom_tick_test: check Wounds 4 a level, Breath written, and the country's grip on the gather (x1.0
  at tier 0, so Hearthward measurements should hold).

## 5. What to look at in the game

- The Kindling: every act opens something (ranks II after the Thornwarden; Cord and the second vow after the Abbot; ranks III
  after the Anchoress, with 2 fragments; the last vow after the Crown); the Relics page lists the Anchor-Stone and the Crown's
  Shard with rites that teach Shade Knives and Rift Storm. Whether ~1,100 ash an act feels tight (it assumes the quest/chest/
  rare cuts of section 3) is the first thing to play.
- A fall from the third on: the toll is 15 % of what you carry and the pale stretch is gone; the toast says so.
- The Ember Road: the row shows distance toll + 4 %; an empty hand is refused; after Brannoc's bells (Hearthfire III) it is free.
- Hidden places: Pell's Den gives Pell's Red Thread; Corvin's Sluice, the Listener's Cairn and the Sunken Boat-House say what
  spell they want until it is learned.
- The Marches' four bounties hand over a charm on the kill (and an older save gets them on load).
- Danger by country: after the Thornwarden the henge and the Thornwood deepen, Hearthward does not; after the Warden every
  country one more; the Deeper Night starts deeper everywhere and reaches "Night Without End" at the summit.
- The wanderer: Wounds and Breath bars longer with level; a vestment adds Wounds; Gloom held stops at +100 in the Kindling.
- A camp: one toast ("Whole again. ... Press [key] to read the Count."), the pad's button on a pad.
- The title screen's slot line: "N great ones felled" and "the Deeper Night".
