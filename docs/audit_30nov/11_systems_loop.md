# Audit 11: Systems and the loop (economy, loot, shops, forging, fires, death, Gloom, gates, secrets, collectibles, codex, travel, long-term goals)

Read-only audit, 29 Nov 2026. Godot was not run. Every claim below comes from code I read, cited as file:line. Numbers marked
"tally" are my own sums over the data tables, and the script behind each one is described. docs/PROBLEMS.md items are cited
by their ID and not reported again.

---

## 1. Verdict

There is plenty of content: about 160 tasks, 5 bosses, 37 rares, 11 elites, 20 guardians, 27 secrets, 35 fires and 94 lamps.
The systems around that content do not create pressure, and they do not pay off.

- **Grave ash, the one currency that is put at risk, floods the game.** One-time ash sources come to about 4 times every
  one-time sink, so death, tolls and prices stop mattering by Act II.
- **XP and Path points, which do matter, are never at risk.**
- **Build choices dissolve.** About eighteen systems feed one pool of small percentage modifiers, and the rare uniques are
  copied into random gear traits and procedurally placed chests.
- **Is there a reason to play?** For the first two hours, yes. Fires, the Gloom, spells taught by deeds and the first two
  bosses form a real loop.
- **After that the reason is the to-do list.** Nothing scarce is left to want.
- **After the last boss the reason is thinner still, and partly broken.** The Deeper Night starts easier than the first night
  ended. Bosses drop no hoard, the save owes 5 Path points, and the Long Ledger pays in a currency that has nothing left to buy.

## 2. Findings (most severe first)

### SYS-1 (major): Grave ash floods; the economy's only tension is gone by the first boss
**What the player sees.** By the Thornwarden they can afford everything the Kindling offers at that point. By Act II
everything is bought. After that, ash piles up in the satchel.
- A death costs a twelfth of the ash carried, at most 40 (`core/story/ember_trace.gd:146-156`).
- The Ember Road's toll is at most 15, and never more than the ash carried, so it is free when empty
  (`core/world/fire_road.gd:221-224`).
- Neither of these can bite.

**Evidence (tally).**
- **Sinks, one-time (about 1,900 to 2,100 ash):**
  - Kindling: 1,064 ash in all. By boss gate, 152 (no gate), 340 (one boss), 440 (two bosses); rites 100; forged cores 32
    (parsed from `core/life/progression/upgrade_db.gd:24-191`).
  - Hearthfire: tiers 126, Hild's works 106, Brannoc's bells 24, so 256 (`hearth_db.gd:28-79`, `hearth.gd:652`).
  - Horses: 40 to 80 each, 285 for all five (`core/world/mount/horse_db.gd:9-23`).
  - Raising four Reliquary pieces to their cap: about 500 ash and 240 shards. The formula is ash `4+4(lv+1)+3r` and shards
    `(lv+1)(1+r)` per level (`core/items/gear_db.gd:326-331`).
- **Sources, one-time (at least about 8,000 ash), before any repeatable source:**
  - Quests: the `"reward"` dicts in `core/story/quest_chains*.gd` hold 161 single-line rewards worth 3,889 ash, 126 relic
    fragments and 78 shards. Parsed per quest with its country, 115 quests give 2,955 ash.
  - Rares: 37 entries, 1,510 ash (`core/enemy/rares.gd`). They come back every 480 s (`:27`) and pay double at tier 3 or
    higher (`:337`).
  - Secrets: 27 rewards, 739 ash (`core/life/secrets/pages.gd:146-176`).
  - Guardians 364; elites 258; bosses 5 x 25 (`item_db.gd:158`).
  - Chests and finds: at least 2,102 ash in 133 `"grave_ash": N` literals across 30 world builders. That is a floor, because
    many literals are templates placed several times.
  - Kills: 1 ash each (`item_db.gd:157`).
- **Before the first boss:** Act stage 1 tasks alone pay 448 ash. The no-gate Kindling costs 152, Hearthfire I and II cost 42,
  and the tier-I works cost 28.
- **The design's own notes are stale by about 13 times:**
  - "Everything costs about 620 ash; a full run earns about a third of it, so builds differ" (`upgrade_db.gd:5-8`).
  - "quest ash tops out at 60" (`hearth_db.gd:81-86`).
- **Respec is near free:**
  - Unremembering costs 3 ash a Path step (`hearth_db.gd:180`).
  - Forswearing an oath and swearing the other one costs 12 to 30 ash (`upgrade_db.gd:153-176`).

**Why it matters.**
- In a Souls-like, the currency you can lose is the currency you need, and that is the stickiness.
- Here the progression that matters is memory/XP (levels, Path points, boss gates at levels 5/9/13/15/18, `core/story/acts.gd:46-52`).
  It is never touched by death (`core/player/player_vitals.gd:294-353` drops ash only).
- Ash is at risk but worthless, so the mound, the trace and the toll (all good ideas) guard nothing.

**Fix (M).**
- Cut quest ash by about 70% and pay the difference in what is scarce: gear picks, charms, a relic variant, a memory bonus.
- Price Kindling ranks II and III against the ash that is actually earned. Target "a full run buys about 60%", so builds
  differ again.
- Make the toll a fixed share of carried ash, with no `min(have)` escape.
- Keep repeatable sinks (raise, reforge, meals) as the outlet.
- Rewrite the two stale comments.

### SYS-2 (major): The Deeper Night, the only post-game, starts easier than the first night ended, and pays less
**What the player sees.** They ring the bell, which promises that "the hollowed come back harder"
(`core/life/encounters/director.gd:788`, `deeper_bell.gd:6`). What actually happens:
- **(a) Common foes get easier.** `night_depth = bosses_slain.size() + 2 * ng` (`core/life/encounters/tiers.gd:117-118`), and
  the bell clears `bosses_slain` (`director.gd:801`). At the end of night one, with 5 bosses down, the depth is 5. At the start
  of the first Deeper Night it is 2. Every region drops three tiers, about HP x2.5 down to x1.5 (`tiers.gd:43-49`), until three
  bosses die again.
- **(b) Bosses drop no hoard.** `boss_drops` is never cleared (`core/items/gear_runtime.gd:104-109`, the only two references
  in the tree), so a re-killed boss pays 25 ash and XP. Its trophy is unique and already owned (`autoload/travel.gd:258-263`).
- **(c) Five Path points are owed.** Points are `level + bosses_slain.size()` (`paths_db.gd:171-172`, `hearth.gd:115-116`), so
  a fully spent tree goes to -5. The level-ups from 25 to 30, which only the Deeper Night can reach (`paths_db.gd:120-123`), pay
  off that debt instead of granting steps.
- **(d) Tasks and gates regress.** The act stage falls back to 2 (`acts.gd:125-139` reads only the Thornwarden, the Abbot, the
  Warden and the bells), so countries in stages 3 to 5 stop offering tasks, dailies included, until both keepers fall again.
  Kindling gates re-lock on the same count (`kindling.gd:145-146, 308`).
- **(e) The Long Ledger pays only currency.** It pays 30 to 60 ash and 2 to 4 shards, times the Deeper Night scale
  (`core/story/long_ledger.gd:148-151`). Its ten ranks are titles plus `5 x rank` shards (`long_ledger.gd:189-192`,
  `long_ledger_data.gd` RANKS). Nothing unlocks, and SYS-1 means there is nothing left to buy.
- The only new content is the Faceless Penitent elite (`elites.gd:62`).

**Why it matters.** This is the game's stated answer to "why ring the bell again" (`long_ledger.gd:9`). At the moment it is a
kill-count treadmill, which `docs/PILLARS.md` rules out, over a world that has got easier.

**Fix (M).**
- Give the Deeper Night its own depth floor: `max(bosses, 5) + 2*ng` while ng > 0.
- Clear `boss_drops` per cycle, and make NG boss tables legends-first.
- Count Path points from a lifetime boss tally kept in `Tally`.
- Let `Acts._compute` treat `ng > 0` as stage 5.
- Make Ledger ranks unlock things: a fifth charm cord, a sixth core, a cosmetic lantern glass.

### SYS-3 (major): One stat pool, about eighteen ways to fill it; uniques copied into random rolls
**What the player sees.**
- **Five menus sell "+X% spell power":**
  - Embers: Kindled Will +10%/rank (`upgrade_db.gd:31`).
  - Paths: +5% / +8% / +5% (`paths_db.gd:63-80`).
  - Hild's "Shod the staff" +6% (`hearth_db.gd:69-71`).
  - Mulled ale +6% (`hearth_db.gd:121`).
  - Gear's focus base and power affix (`gear_db.gd:39-45`, `:47`), plus +1.5% a level (`kindling.gd:50`).
- **"Gloom held"** is sold the same way: Embers, the Hearthfire (+8 to +34), Paths, Hild's works, meals, the night-ward,
  vestments, affixes, the tally set, the Heart-Stone and the Open Sky rite.
- **The pool's inputs:**
  - level
  - Paths
  - vows
  - embers
  - spell ranks
  - learned spells
  - oaths
  - rites
  - relic variants
  - charms
  - cores
  - gear base, affixes, sets, traits and legends
  - Hearthfire tier
  - Hild's works
  - meals
  - Rested
  - night-ward
  - horse tack

  All of them fold into one dictionary (`upgrade_db.gd:404-470`, `kindling.gd:128-137`, `hearth_db.gd:237-253`).
- **Uniques are duplicated:**
  - The quest and elite charms are told as one-of-a-kind keepsakes. Yet the same flag is a random **trait** on any Hallowed+
    piece (`gear_db.gd:134-146`): `rosary`, `hook`, `chalk`, `ferrule`, `step_briar` and `bramble`.
  - The same flags are also **set** 4-piece bonuses (`gear_db.gd:89-109`).
  - The capstone **oaths** are re-sold as gear: Open Door = legend Splinter of the Door; Tally = Lay Brother's set; Lash = the
    Bellwright set (`gear_db.gd:106-108, 117-119`; oaths at `upgrade_db.gd:162-176`).
- **Names collide:**
  - "Deep Marks" (Bolt rank II and Path r_marks).
  - "Long Stride" (Step rank I and Path w_stride).
  - "Wide Ember" (Lance rank II and Path r_ember).
  - "Pilgrim's Appetite" (Path h_appetite and vow `roads`, two different effects).
  - "Banked Coals" (ember) and "Banked Fire" (vow).

  Cited at `upgrade_db.gd:50-66`, `paths_db.gd:44,66,74,85`, `vows.gd:24-25`.
- **A hidden floor wastes later picks.** Cooldowns floor at 0.4 (`kindling.gd:234`). Embers, Paths, Open Sky, the girdle and
  Rested reach it, after which every further "recover sooner" is a dead stat. The Kindling shows the unclamped number
  (`ui/growth.gd:1411`).

**Why it matters.**
- This is complexity without depth: many menus that mostly sell the same percentages.
- The memorable picks (cores, relic variants, vows, oaths) are buried among them.
- A charm found by Maud's window is not special if a girdle can roll it.

**Fix (L design, M data).**
- Give each layer one job:
  - Kindling: verbs and ranks.
  - Paths: movement and the Gloom.
  - Gear: numbers only.
  - Charms, cores and legends: the only sources of behaviour flags.
- Delete gear traits that copy a named charm.
- Rename the collisions.
- Show the 0.4 floor.

### SYS-4 (major): The Gloom clock can be stacked away
**What the player sees.**
- **The clock relaxes over a run.** At the start, open dark fills the bar in 133 s (`core/player/player.gd:50-51`).
  - Permanent sources alone (tally): Embers +45, Hearthfire IV +34, Paths +30, works +16, Open Sky +20, and a Reliquary
    vestment +27 give 272 Gloom held.
  - The same sources slow it: Banked x0.64 and Paths x0.94, x0.92 and x0.94.
  - Result: a full bar in about 11.6 minutes.
  - Adding cheap consumables, a charm and the night-ward gives about 25 minutes.
  - Nothing caps `gloom_add` or floors `dark_mult` (`kindling.gd:160-161`).
- **The Lantern Ward cancels the dark early.** It is taught by the keep within the first minutes (`dialogue_db.gd:49`). It
  drains 25 Gloom a cast (`core/skills/lantern_ward.gd:13`) every 24 s (`skill_ward.gd:14`), which is 1.04/s against a
  gather rate of 0.75/s.
- **Fires are dense.** There are 35 lit-able fires: 5 in `world/main.tscn`, 28 `R34_FIRES` (`core/world/realm/realm_bosses.gd:28-65`),
  the HengeFire and the SummitFire. That is roughly one per 11,600 m², about 105 m apart or 14 s of sprint. Any two lit fires
  are joined by the Ember Road.

**Why it matters.** Pillar 1 says "If a system makes the player forget the dark, it does not ship" (`docs/PILLARS.md:5`). By
Act II the systems around the Gloom do exactly that, on paper (not measured in play).

**Fix (M).**
- Cap total Gloom held at about +100.
- Floor `dark_mult` at about 0.6, and say so in the menus.
- Cap the Ward's drain so it cannot pay back more than about half its cooldown's gather.
- Let the region tier raise the gather rate, so the dark is a clock that tightens as the country deepens.

### SYS-5 (major): Exploration pays coin, not wonder; unique relics are chest filler
**What the player sees.**
- **Every secret pays the same coin.** All 27 secrets, including the puzzles (the bell puzzle, Corvin's lamp rite, the
  kneeling stones, the Singing Stones, the lamp order, the sluice lever), pay ash and relic fragments and nothing else
  (`core/life/secrets/pages.gd:146-176`), and both currencies are surplus (SYS-1, and the table in section 3).
- **The keepers' relics turn up in chests.** Four of the seven bell-keeper relics are lying in procedurally placed chests:
  The Last Mark, The Passing Rope, the Unpaid Fare and the Ash Seed. Each changes a spell (`item_db.gd:28-39`). They are in 7
  of the 12 off-road site kinds (chantry, camp, barrow, stones, wreck, farm, battlefield;
  `core/world/realm/explore/explore_sites.gd:525,555,609,652,675,696,773`).
  - These sites are placed wherever there is a gap in the map, from the first minute, with no act gate (`explore_sites.gd:6-9`).
  - One chest even lists `"ferry_coin": 2` for a unique.
  - The keeper's own kill then gives nothing new (`rares.gd:81-99`; uniques cap at 1, `travel.gd:261`).
- **No exploration is gated by an ability.** No place in `core/world`, `core/life/secrets` or `core/story` checks a learned
  spell: a grep for `knows(` outside progression finds nothing.

**Why it matters.**
- Souls-likes and Metroidvanias are sticky because a secret is a ring, a spell, an armour or a shortcut, and because an
  ability opens a door seen hours ago.
- Here the 27 hand-built puzzles pay the same thing as a kill streak.
- Here the Act II relics, meant as trophies of the keepers, can arrive by accident from a farm cellar.

**Fix (M).**
- Move the 9 world charms (`upgrade_db.gd:233-243`) and the 2 found cores into the puzzle secrets as their rewards.
- Replace relic ids in `explore_sites` chests with fragments.
- Gate two or three secrets on a verb: a Tether anchor that needs the Tether, a Rift Step gap.

### SYS-6 (major): Four elites promise a trophy that never arrives
**What the player sees.** Four elites announce a trophy that the player never receives:
- the Root-Wife (`oak_heartwood`)
- the Answerer (`echo_bell`)
- Captain Varr (`varrs_signet`)
- the Brine-Wife (`brine_censer`)

How it plays out:
- **The kill banner names the trophy.** The banner reads "BOUNTY ... · Varr's Signet" (`director.gd:640-642`).
- **The item is never made.** None of the four ids is in `ItemDB.DEFS` (`item_db.gd:8-142`), so each goes into
  `state.trophies` (`director.gd:636-639`).
- **The bounty board points to the Keg.** It reads "Kept for you at the Keg: ..." (`director.gd:758-764`).
- **Nothing at the Keg ever hands it over.** A grep finds the ids only in `elites.gd`.
- **The other six elites pay real charms.** Their trophies have effects (`upgrade_db.gd:204-210`).

The two Act II boss trophies are similarly inert:
- **No rite uses them.** The Anchor-Stone and the Shard of the Speaking Crown have no rite; `RITES` covers only the other
  four (`upgrade_db.gd:178-191`).
- **The Kindling does not list them.** Its Relics page omits both (`ui/growth.gd:55-56`).
- The Anchor-Stone is referenced nowhere outside `item_db.gd`. This adds to PROBLEMS D2, where bosses 3 and 4 are not
  required.

**Why it matters.** A promise in the HUD that is never kept is worse than no promise.

**Fix (S).**
- Add the four LOOT entries to ItemDB as charms, each with one CHARM_FX line.
- Add two rites, for crown_shard and anchor_stone.

### SYS-7 (minor): Two fast-travel systems and two tutors who disagree
**What the player sees.**
- **The Ember Road** works from any lit fire's ember post, or the map, for a toll of 1 to 15 ash
  (`fire_road.gd:221-232`, `ui/world_map_travel.gd:44-64`).
- **Brannoc's bells** do the same thing for free (`hearth.gd:614-697`), but only after Hearthfire III (3 valley fires lit and
  a keeper down) and 24 ash.
- **Two lesson scripts teach the road at the second lit fire:**
  - `first_hour.gd:56` says "the iron post beside each is a road".
  - `feature_tips.gd:55` says "K, then Hearth, then Bells". That page lists nothing until the bells are hung
    (`ui/growth.gd:1039-1049`).
- **The vows blur the road too:**
  - "Kin of the Ember Road" also makes the road free, which its text does not say (`fire_road.gd:222`, `vows.gd:33`).
  - "Light Step" ("asks no toll when it takes you back") applies only to the death toll (`ember_trace.gd:146`).

**Fix (S).** Pick one system: fold the bells into the road as Hearthfire III's "toll waived". Delete the `feature_tips` road
line, and state the vows' effects as they are.

### SYS-8 (minor): Two "nights", and paid tithes that lose to free actions
**What the player sees.**
- **The dailies' night** turns at a camp and is saved (`core/story/days.gd:1-37`).
- **The village's night** is a 600 s session clock that restarts on every launch (`core/life/village/village.gd:41,76,499-500`).
  Shop stock ("Sold out until tomorrow night") follows it (`village_shop.gd:82-88`), and so does the 70-ash night-ward,
  "until the night ends" (`hearth.gd:151-155, 394-399, 437-440`). So the ward lasts anywhere from 0 to 600 s, and a reload
  erases it (`hearth.gd:93-94`).
- **The 50-ash "Tithe for the pale stretch" loses to a free action.** It fills rested XP by half a level
  (`hearth_db.gd:88-90`). Walking 40 m out of Hearthward and standing 3 s at the same fire does the same thing for free
  (`hearth.gd:180-186, 194-202`).

**Fix (S).** Read `Days.current()` for the ward and the stock. Make the rest tithe the only way to fill the pool while you are
away, or delete it.

### SYS-9 (minor): The fires are rich but cluttered, and the Hearthfire counts only 4 of 35
**What the player sees.** Each lit fire carries three prompts in about 2.5 m:
- "Rest · Kindling" or "Tend the fire · Kindling" (`fire_spot.gd:17-19`)
- "Make camp" (`camp_spot.gd:29-31`)
- the ember post (`ember_post.gd:1-7`)

"Rest" (a checkpoint), "Rested" (a home-only buff), rested XP and "camp" (heal, save, turn the night) are four different
things with one word.

The Hearthfire also ignores most fires:
- **Its tiers count only the old valley's four braziers.** The tiers require "kindled:1..4" (`hearth_db.gd:31-43`).
  `Story.kindled()` counts only `QuestDB.BRAZIERS` (`core/story/story.gd:201-215`, `quest_db.gd:12`).
- **The other 31 fires feed nothing at home.** The 30 regional fires, and the fires across the Far Reaches, never warm
  Hearthward.

**Fix (S).** Count every fire, with tiers at 3/8/15/25. Merge the fire spot and the camp seat into one prompt with two actions.

### SYS-10 (minor): Act II and III add numbers, not verbs (vows help)
**What the player sees.**
- **All five stock spells arrive by the first boss.** The Ward comes at the keep (`dialogue_db.gd:49`). Lance comes at the
  first kill, Step at the first seal and Nova at the first great one (`kindling.gd:69,255,265`).
- **Every learnable spell except the Peal opens by the first boss too.** They open at gates 0 and 1
  (`upgrade_db.gd:81-109`).
- **After that the only new verbs are the Peal and the relic variants.**
- **That covers most of the content.** 66 of the 115 tasks I parsed with a country sit in stages 4 and 5.
- **Growth there is mostly arithmetic.** Paths add +4% to 8% steps (`paths_db.gd`), and gear adds 2% to 4% rolls.
- The vows at levels 5 to 30 are the exception: they are behaviours (`vows.gd:20-41`).
- **Two late vows pay for things the player has already done:**
  - "Cartographer's Eye" (level 25) pays for countries first walked, which by then are mostly walked.
  - "Keeper of the Door" (level 30, reachable only in the Deeper Night) pays per bell answered, and the bells do not reset.

**Fix (M).** Move one learnable spell behind each Act II boss, as a trophy-rite. Give the Path capstones verbs, not percentages.
Swap the two late vows for Deeper-Night-specific ones.

### SYS-11 (minor): Boss gates read a gear-sheet number
**What the player sees.** An arena stays silent unless the four worn slots average an item level of 6, 12, 17, 20 or 23
(`acts.gd:46-52`). This is the same number the code describes as "changes nothing by itself" (`gear_db.gd:386-388`).

**Why it matters.** This was decided on purpose (Luke, 22 Nov, `docs/progression_critique.md`). Still, it is a WoW gear-score
gate in a game whose pillars say "the world teaches" (`PILLARS.md:7`) and "not an MMO treadmill" (`:12`).

**Fix (S).** Keep the level gate. Turn the item-level gate into a warning ("the great one will outlast you") rather than a
locked door.

### SYS-12 (polish)
- The Kindling's gate texts say "of the three" (`kindling.gd:309, 336, 384`). There are five bosses, and the Path points count all five.
- `ItemDB.ORDER` lists `varrs_signet`, which has no definition (`item_db.gd:149`).
- The hint "A horse gallops half as fast again as you sprint" (`first_hour.gd:60`) is wrong: the palfrey's gallop is 14 m/s
  against a 7.5 m/s sprint, 1.87 times as fast (`horse_db.gd:9`, `player.gd:18`).
- Gathering still keeps out of the old rift rectangle by Hearthward (`core/items/gather.gd:24`), although the Ashen Rift has
  moved (DECISIONS, 16 Nov). Not checked against the current ground.

## 3. Resource table

| Resource | Sources | Sinks | Verdict |
|---|---|---|---|
| Grave ash | kills 1; bosses 25; tasks about 25 each (2,955 to 3,889); rares 30 to 44, x2 at tier 3 or higher, every 480 s; elites 20 to 34; guardians 14 to 18; secrets 10 to 60; chests and finds (at least 2,102); lamps 2 (`lamp.gd:31`); events 10 to 24; watch 6; Ledger 30 to 60; vendor sales | Kindling 1,064 (one-time); Hearthfire 256; horses 40 to 80; gear raises; meals 1 to 6; tithes 50/70; smelt 6; road toll at most 15 (capped at what you carry); death toll 2 to 40 (from the third fall); unremember 3; village wares 8 to 24 | **Floods.** About 4 times the one-time sinks; every repeatable sink is cheap or dominated (SYS-1) |
| Memory / XP | kills 2 to 30, tasks, discovery, fires 30, seals 50, bosses 250, keepsakes 15 (`level.gd:47-48`) | levels, Path points, vows, boss gates | **The real currency.** Never lost on death |
| Path points | level plus bosses killed | 38-point tree (`paths_db.gd`) | Sound; the Deeper Night owes 5 (SYS-2c) |
| Ember shards | tasks (78), rares 2 to 4, elites 1 to 3, bosses 4, chests 1 to 3, salvage 1 to 12, smelt, Ledger, "coin" vow | raise `(lv+1)(1+r)`, reforge `3(1+r)`, saddle lamp 5 | **Healthy:** gear raises are a real, scaling sink |
| Relic fragments | tasks (126), rares 1 to 3, secrets about 25, reliquary chests, factions 2 to 3 each, shops 14 to 15, Bet's tonic (6 blooms), roam events | Hearthfire 5, works 2, cores 4, reforge (Hallowed and up) 1, tack 5 | **Floods** (about 8 to 1 against one-time sinks); only reforge uses it |
| Grave-iron | 48 nodes (300 s respawn), tasks 5, chests, shops 10 to 11, factions | smelt (2 for 2 shards), fire-dogs 4, horse tack 2 to 8 | Small and coherent |
| Ash-bloom | 64 nodes, shops 6 | meals 2 to 3, tonic 6, saddlebags 3 | Feeds meals, which cost nothing that matters |
| Charms (18) | 9 laid in the world, 3 from tasks, 6 from elites | 2 to 3 cord slots | Good, but copied by gear traits and sets (SYS-3) |
| Staff cores (4) | 2 laid, 2 forged (2 fragments plus 14/18 ash) | the orb | **The best items in the game:** each changes Rift Bolt |
| Relics (11) | bosses, keepers, explore chests (SYS-5) | attune variants at a fire, rites | Strong effects, uniqueness broken |
| Boss and elite trophies | 5 bosses, 10 elites | 4 rites | 2 bosses' and 4 elites' trophies go nowhere (SYS-6) |
| Gear | task picks (143 `choose`), drops 2.5% plus pity / 8% / 100%, rares every fall, chests, boss first kill | wear, raise, reforge, salvage, sell; item-level boss gate | Works as a sink; its stats copy everything else |
| Rested (buff and XP) | stand 3 s at home after being 40 m away; 50-ash tithe | time | Always on; tithe dominated (SYS-8) |
| Ledger marks and ranks | post-game bounties | none (titles) | Pays ash and shards, which have nowhere to go |
| Faction standing | tasks and bells per country | gift at FRIEND, slower respawns at KIN (`reach_state.gd:21-46`) | Thin but connected; the Outliers added |
| Lamps (94) | lit by hand | none | Comfort and a tally only, by decision (DECISIONS, 7 Nov) |

## 4. The loop as the code runs it

```
MINUTE-TO-MINUTE
 lit fire ──leave──> dark: Gloom +0.75/s (100 max => 133 s) ──full──> a Shade hunts you
   ^                  │  on the way: lamps (+2 ash), bloom/iron nodes, camps (1 ash, 2 XP, 2.5% gear),
   │                  │  chests, rares (respawn 8 min), Lantern Ward (-25 Gloom / 24 s)
   │                  v
   └──── next fire (~105 m) : kindle (+30 XP, checkpoint, ash "banked") ── die? ash since the
         last fire left in a mound + trace; toll 1/12 of ash from the 3rd fall; XP untouched

SESSION (an hour)
 givers (≤2 tasks per country, acts.gd WINDOW) ─> track one (waypoint, trail) ─> steps ─> hand in
   (~25 ash, ~60 XP, gear pick, fragments) ─> at a fire: Kindling / Paths / gear raise / cores / relics
   ─> Ember Road between fires ─> Hearthward: Rested (+rested XP), shops, Hearthfire, village wares
   ─> make camp: heal, save, Count read, the night turns (dailies; Ledger after the end)

LONG TERM
 level (memory) + avg item level ─> boss gates 5/6, 9/12, 13/17, 15/20, 18/23
 acts.gd stages: 1 Hearthward ─ 2 thorn door (3 tasks+fire or L4) ─ 3 Thornwarden down ─ 4 both
   keepers (Act II: bells) ─ 5 one bell (Siege, Anchorholds, Far Reaches) ─ 6 Warden down
 ─> ending ─> Deeper Night (bosses/seals reset, +2 depth/cycle, Umbral elites) + Long Ledger
```

- **The stages are not one per boss.** The acts read only the Thornwarden, the Bone Abbot, the bells and the Warden
  (`acts.gd:125-139`). The Anchoress and the Speaking Crown open no stage (see PROBLEMS D2).
- **Where the loop interlocks:**
  - The Gloom, fires, checkpoints and the road.
  - Level and item level against the boss gates.
  - Village repairs feeding comfort and XP (`hearth_db.gd:216-219`).
  - Factions with their tasks.
  - Bells weakening the Warden.
- **Where it does not:** ash and fragments after stage 3; 2 boss and 4 elite trophies; Brannoc's bells; the village's night;
  31 of 35 fires against the Hearthfire; secrets against builds; abilities against exploration.

**Against the genre:**

| What makes a Souls-like or exploration game sticky | Here |
|---|---|
| One scarce currency, lost on death | Ash is lost but surplus; XP is safe |
| Sparse bonfires | 35 fires with teleport from the second one |
| Secrets pay rings, spells and shortcuts | Secrets pay coin |
| Builds come from scarce upgrade materials | Everything is bought; respec costs 3 ash a step |
| NG+ adds items and difficulty | NG+ starts easier and drops no hoard |
| Abilities open old doors | No place reads a learned spell |

## 5. What is good

- **Spells are taught by deeds, not menus** (`kindling.gd:69,255,265`; the Ward at the keep). This is the best onboarding
  system in the code.
- **Staff cores and relic variants change verbs:** a fan, a chain, a burn, a freeze; Splinter or Briar
  (`upgrade_db.gd:129-145`). Vows are behaviours, not numbers (`vows.gd:20-41`).
- **Falling is humane and readable.** The ash mound with a compass and map trace, forty lines of narration and "the fire asks
  nothing of the new" (`ember_trace.gd:1-40`). The camp rite as ritual: heal, save, Count, night turns (`camp_rite.gd:1-9`).
  The r39 dailies problem is fixed by camp-driven, saved days (`days.gd:1-5`).
- **Hearthward grows because you paid for it.** The oil, rope, slates and thatch become homecomings, comfort and XP
  (`village_cast.gd:408-412`). That is Pillar 2 made into an economy.
- **The data is central, typed and pure** (`loot_db`, `upgrade_db`, `paths_db`, `hearth_db`). Every fix above is a number or
  a table row, not a rewrite.

## 6. Not checked

- **Files not read in full** are listed in section 8. Most of `core/life` was not read: about 30,000 of its 36,000 lines,
  in encounters, secrets, village, folk, settle, wayfarers and wildlife. Also unread: `progression/skills`, `progression/fx`
  and `icons.gd`. Another auditor should sweep them.
- **Nothing was played.** Kill rates, real hours per stage, and whether the Gloom ever presses in practice are untested.
  SYS-4's minutes are arithmetic from the tables.
- **Quest ash totals.** Two parses gave 2,955 ash (115 quests, with their country) and 3,889 ash (161 single-line
  `"reward"` dicts). Quests defined in other forms (`VQ.*`, `DA.QUESTS`) and possible overridden duplicates were not
  reconciled.
- **Chest counts.** How many explore sites of each kind actually spawn is procedural and was not counted. The number of lamps
  (94) is taken from the r39 capture text, not counted.
- **Coordinates after the 1.5x spread.** Whether `CHARM_SPOTS` and `CORE_SPOTS` (`upgrade_db.gd:147-243`, for example the
  Clapper "by the Last Bell" and the Cinder Core "east of the Crossing") still lie where their text says, after the 1.5x
  spread and the Endgame move, was not checked: `tools/spread_coords.py` takes files by hand.
- **Not read:** horse races, courier, the Kindled Watch's gear payouts, the Gloom tide, and the bag cap (30) against rare
  farming (PROBLEMS: "A full satchel burns a unique").
- **Not systems.** `ui/hud_forge.gd` is HUD drawing code and `ui/hud_rest.gd` is the HUD's immersion fade.
- **Tooling.** `tools/code_graph.py` would have rewritten `.code_graph/graph.json` inside the repo (a .gd file is newer), so
  a copy was run with its output in /tmp. I used it for the signal wiring of `item_gained`, `boss_slain`, `brazier_kindled`,
  `hollowed`, `respawned`, `fire_travelled` and `region_discovered`.

---

## 7. Line-level findings (added after Luke's "line by line" instruction; appended as read)

Format: `file:line`: what is wrong, and why it matters. Severity in brackets.

### core/items

- **`gather_node.gd:15`** [minor, bug]: `const XP := 5` is passed straight to `give_memory` (`:153`).
  - `level.gd:5` says its `XP` table is "the only table of what each deed pays", and gathering is 3 there (`level.gd:48`).
  - The 22 Nov cut from 5 to 3 (`level.gd:44-46`) never reached gathering.
  - Fix: `LevelDB.xp_for("gather")`.
- **`gear_runtime.gd:129-133`** [minor, bug]: a hoard can hold the same legend twice.
  - `roll_drop("boss")` can roll Umbral, which becomes a missing legend (`:235-238`), and a separate `LEGEND_CHANCE` roll then
    asks `_missing_legend(st)` again.
  - `_owned` reads only the bag (`:253-257`), and the first legend is not in the bag yet.
  - Pass the chosen legend id to the second roll.
- **`gear_runtime.gd:181-194`** [minor]: an Umbral chest piece is not a legend.
  - `roll_chest` rolls rarity up to 4 from `LootDB.CHEST_SRC` (`reliquary` is 15% Umbral, `gear_db.gd:354`), with no legend
    logic, so a reliquary chest makes a plain Umbral piece.
  - `gear_db.gd:15-16` says "Umbral pieces are four uniques, each carrying a legend".
  - `roll_drop` does the same once every legend is owned (`:235-238`).
- **`loot_chest.gd:24` against `loot_db.gd:80`** [polish]: two tables map a chest tier to a drop source and disagree on
  `reliquary` ("elite" against "reliquary").
  - `GEAR_SRC` is only the fallback for a runtime without `roll_chest`, which never happens: dead and contradictory.
- **`loot_bag.gd:237-246`** [minor, player-facing]: `_store` toasts "<name> x<n>" even when `Travel.give` added nothing.
  - Uniques cap at 1 (`travel.gd:261-263`), so taking a second Unpaid Fare from `explore_sites.gd:675` (`"ferry_coin": 2`), or a
    relic already owned, tells the player they got it.
- **`loot_bag.gd:96-104` and `gear_drop.gd:75-83`** [minor]: past 24 bags or drops, the oldest is silently poured into the
  satchel through `_exit_tree`.
  - No toast; if the gear bag is full, `store()` salvages it, again without a toast (`gear_runtime.gd:316-318` returns a line
    nobody shows).
  - "Oldest" is group order (`get_nodes_in_group`), not age, when drops have different parents.
- **`loot_bag.gd:126` against `:69`** [polish]: a name shows within 9 m (`81.0`), while the label's visibility range is 12 m.
  - `:180` is missing a space (`=Color`).
- **`gear_db.gd` NAMED** [polish]: off-slot affixes cannot come back once reforged.
  - `hermit_shawl` (a vestment) carries `ward_life` and `shutter_hasp` (a girdle) carries `ward_life`; neither is in their
    slot's `SLOT_AFFIX` (`gear_db.gd:72-76`), so a reforge of that line can never roll it back (`gear_runtime.gd:421-428`).
  - The id `tollmans_ring` is named "Tollman's Iron Cup".
- **`gear_db.gd:386-388`** [design, see SYS-11]: "it changes nothing by itself", while `acts.gd:46-52` gates every boss on it.
- **`gear_runtime.gd:268-276`** [polish]: the fallback `randi_range(0, 3)` hard-codes the sizes of `SET_ORDER` and `SLOTS`.
- **`gear_stats.gd:145`** [polish]: `var tmp := m` aliases `m`; the copy it implies does not happen (harmless, misleading).
- **`staff_piece.gd:20`** [polish]: `StaffPiece.build` ignores the `rotation_deg` export, which boot, gauntlet, lantern and
  mesh pieces all apply.
- **`lantern_piece.gd:174-176`** [polish]: sets `shadow_bias` and a shadow mode on a light whose shadows are off by rule
  (umbral-donts): dead configuration.
- **`gather.gd:24`** [polish]: the `RIFT` keep-out is the old rift rectangle by Hearthward; the Ashen Rift moved (DECISIONS,
  16 Nov).
- **Read in full and sound:** `item_db.gd` (apart from `ORDER:149`, SYS-12), `loot_db.gd`, `rewards.gd`, `vendor.gd`
  (buyback: PROBLEMS), `gear_stats.gd`, `equipment_piece.gd`, `mesh_piece.gd`, `boot_piece.gd`, `gauntlet_piece.gd`.

### core/life/progression, core/world (fires, camp), autoload/travel.gd

- **`camp_rite.gd:286`** [minor, player-facing]: after a camp the toast says "Rested."
  - A camp does **not** grant Rested: the buff, the rested-XP pool and their effects come only from Hearthward or the Keg
    (`hearth.gd:180-202`).
  - The vow "Fireside Lore" exists precisely so that "A camp also gives you Rested" (`vows.gd:26`, `:137-142`).
  - Fix: "Whole again." Also, `InputSetup.live_label("interact", false, "E")` passes `false` for the pad, so a pad player is
    told to press E. Every other call passes `Settings.using_pad`.
- **`camp_rite.gd:73-79`** [polish]: the camp re-words the Ember Road's blocked reasons by matching sentence prefixes.
  - The courier and race cases are not matched, so trying to camp with a parcel says "You carry a parcel. The fires will not
    carry it."
  - A sentence change in `fire_road.gd:61-84` silently breaks the mapping. Return a reason code instead.
- **`camp_rite.gd:84-86`** [polish]: if the camera path is not found, `start` returns with no toast; the press does nothing.
- **`camp_rite.gd:276-286`** [polish]: one camp posts up to four toasts at once:
  - "The fire will remember you." (`brazier.gd:166`)
  - "Night N..."
  - "Rested. Press..."
  - a vow's own toast
- **`brazier.gd:320`, `:310`** [minor, perf rule]: the 35 fires reset their far-check with `_far_t = 0.5`, and `_wake` sets 0.
  - umbral-donts' "Periodic ticks" rule asks for `TickPhase.next`; after a nap all fires share the same phase again.
- **`brazier.gd:26-28` against `hearth.gd:625-632` against `brazier.gd:137-138`** [polish]: three fire-name tables.
  - One fire is "The henge-stair fire" in `brazier.gd:27` and "The henge fire" in `hearth.gd:631`.
  - `hearth.gd` has no Ossuary or Crossing entry, and falls back to "A fire (QuarryFire)"-style names from node names. Use
    `Brazier.display_name()` everywhere.
- **`kindling.gd:264-267`** [polish]: "The fires will take more of your ash now" is toasted after **every** boss.
  - Kindling gates stop at two bosses (`upgrade_db.gd` gates 0 to 2), so after bosses 3, 4 and 5, and every Deeper Night boss,
    the line is false.
- **`kindling.gd:309, 336, 384`** [polish]: "of the three" (SYS-12).
- **`kindling.gd:11-12`** [polish]: stale header comments.
  - "the six charms": there are nine (`upgrade_db.gd:233-243`).
  - "extra Gloom relief": kill relief mends Wounds since r35 (`kindling.gd:250-253`).
- **`kindling.gd:280-287` and `charm_pickup.gd:118`** [polish]: one charm pickup gives two toasts.
  - Kindling's own ("X is on." / "your sockets are full") plus the pickup's ("You wear it." / "Your cords are full").
  - "Sockets" and "cords" name the same thing.
- **`kindling.gd:474`, `hearth.gd:358, 476`** [minor]: relic fragments are spent by writing `Travel.items` directly, with no
  `item_gained` emit.
  - Panels that refresh on `item_gained` (`ui/satchel.gd:141`) miss the change. PROBLEMS covers grave ash only.
- **`kindling.gd:527-537`** [polish, perf]: `_nearest_fire` walks the whole INTERACTABLE group, though its own comment at
  `:553` says that group is about 1,000 nodes. Use `Groups.BRAZIER`.
- **"At the fire" means four distances** [polish]: `kindling.gd:45` FIRE_REACH 5 m; `world_map_travel.gd:9` 9 m;
  `hearth_db.gd:26` HOME_R 9 m; `vows.gd:171` 28 m.
- **`hearth.gd:66, 722-733`** [polish]: every `Events.zone_entered` banner pays 15 "discovery" memory the first time.
  - That includes the boot card "THE UMBRAL REACHES" (`world/main.gd:29`), the Hearthfire raise banner "HEARTHWARD"
    (`hearth.gd:367`), and the four ending banners (`story.gd:385-393`).
  - The same place can also pay twice: once by its title through `zone_entered`, and once as `"place:"+id` through
    `region_discovered` (`hearth.gd:69-70`). The keys differ.
- **`hearth.gd:541-543`** [polish]: `shards_supported()` is always true (`ember_shard` is in ItemDB), so "Hild has nothing to
  smelt it into yet" (`:534`) is unreachable. `give_shards` saves at once on every smelt (`:545-546`, `Travel.give` with
  `save` = true).
- **`charm_pickup.gd:91`, `core_pickup.gd:2`** [polish]: stale comments.
  - "six of these lie across the whole Realm" (nine charms and two cores).
  - "a glowing stone on a flat rock": it inherits the charm casket.
- **`charm_chest.gd:36-37`** [polish]: `release()` is an empty `pass`.
- **`autoload/travel.gd:504-508`** [polish]: the "Wipe this slot's progress" doc comment sits on `_remove_file`, not on
  `erase_save` (`:514`).
- **`travel.gd:609-627`** [minor, ties to SYS-2]: the title screen's "N keepers slain" reads `bosses_slain`, which the Deeper
  Night clears.
  - A finished save reads "0 keepers slain" after the bell.
  - It also counts all five great ones as "keepers", while the story keeps that word for the two seal bosses.
- **Read in full and sound:** `level.gd`, `paths_db.gd`, `upgrade_db.gd`, `hearth_db.gd`, `vows.gd`, `fire_spot.gd`,
  `camp_spot.gd`, `progression.gd`, `core_pickup.gd`; `brazier.gd` (apart from the above).

### ui (shop, hud_forge, hud_rest, codex), core/story (acts, days, ember_trace, long_ledger), village_shop

- **`ui/shop.gd:257-263`** [polish, dead branch]: in the `else` (keyboard) branch, the string carries a second
  `if not Settings.using_pad else "[D-pad]..."`, which can never be true there.
- **`ui/shop.gd:1-4`** [polish]: the header says the shop is "Grisel's cart and the Keg's slate". It now serves seven
  merchants (`village_shop.gd:19-29`).
- **`ui/shop.gd:240`** [polish]: a shop opened without an NPC voices every merchant other than Grisel with the keep's voice
  (`"old_woman" if who == "grisel" else "keep"`).
- **`ui/shop.gd:346`** [minor, ties to SYS-8]: "Nothing left to sell you tonight", "Sold out until tomorrow night" and the
  buyback's "Sold tonight" all mean the village's 600 s clock (`village_shop.gd:82-88`), not the night the camp turns.
- **`ui/codex.gd:318-320`** [polish, dead code in the Realm]: whenever `realm_discovery` exists, which is always in the Realm,
  `_process` returns before `enter_region`.
  - So the journal's own region-banner code (`:212-233`, `:330-355`, `:364-396`, about 90 lines) never runs in play.
  - Its 60 s re-show gap (`:222`) also disagrees with the 22 Nov rule of "two minutes" (`docs/progression_critique.md`).
- **`ui/codex.gd:623-636`** [polish]: the character screen names the page "Relic lore" (`character_screen.gd:39`), but it
  lists every carried item, grave ash and shards included. It duplicates the Pack tab.
- **`ui/hud_forge.gd:23-24`** [polish]: the comment says a two-pixel halo; the default is `halo := 3`.
- **`ui/hud_rest.gd:46`** [polish]: `_poll = 0.6` instead of `TickPhase.next`, against the umbral-donts tick rule.
- **`ui/hud_forge.gd` and `ui/hud_rest.gd`** are HUD drawing and immersion-fade code. Neither is a forge or rest system.
- **`core/story/acts.gd:184-185`** [polish, see PROBLEMS D2]: the map note calls the Warden "The fifth great one", while his
  gate needs only the first two.
- **`core/story/long_ledger.gd:111-117`** [polish]: a candidate rejected for the Deeper Night's last slot has already been
  added to `used`, so it cannot be picked later either. With a 60-try budget this can post one bounty short.
- **`core/story/long_ledger.gd:136-140`** [polish]: the check runs on a plain `Timer` (2.0 s), not on TickPhase.
- **`core/life/village/village_shop.gd:176-181`** [design]: ale takes 14 Gloom for 1 ash, three a "night" (600 s). With
  SYS-1, that is free Gloom on tap in Hearthward.
- **`core/story/days.gd`, `ember_trace.gd`, `core/player/ash_mound.gd`**: read in full; sound (the PROBLEMS ash-mound fix is
  in place, `ash_mound.gd:56-62`). ember_trace's toll is SYS-1.

## 8. Coverage table

"Yes" means read line by line. "Partial" lists what was read. "No" means not read: another auditor should sweep it.

**core/items: all 18 files**

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| item_db.gd | 162 | yes | Sound; `ORDER` lists the undefined `varrs_signet`; 4 elite trophies missing (SYS-6) |
| loot_db.gd | 98 | yes | Sound; `CHEST_SRC` disagrees with loot_chest's `GEAR_SRC` |
| rewards.gd | 39 | yes | Sound |
| vendor.gd | 181 | yes | Sound (buyback never cleared: PROBLEMS) |
| gear_db.gd | 521 | yes | Off-slot named affixes; item level "changes nothing" yet gates bosses |
| gear_runtime.gd | 517 | yes | Same legend twice in one hoard; non-legend Umbral pieces |
| gear_stats.gd | 266 | yes | Sound; `tmp` aliases `m` |
| gear_drop.gd | 117 | yes | Silent banking or salvage past 24 drops |
| loot_bag.gd | 266 | yes | Toast lies for capped uniques; silent pour past 24 bags |
| loot_model.gd | 148 | partial (1-47, function list) | Visual only |
| gather.gd | 94 | yes | Stale rift keep-out |
| gather_node.gd | 162 | yes | **XP 5 against the table's 3** |
| equipment_piece.gd | 43 | yes | Sound |
| mesh_piece.gd | 23 | yes | Sound |
| boot_piece.gd | 37 | yes | Sound (fallback mesh only) |
| gauntlet_piece.gd | 39 | yes | Sound |
| lantern_piece.gd | 38 | yes | Dead shadow configuration |
| staff_piece.gd | 109 | yes | Ignores `rotation_deg` |

**core/life/progression**

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| kindling.gd | 704 | yes | Stale "three", "six", "Gloom relief"; post-boss toast false after boss 2; INTERACTABLE walk |
| hearth.gd | 741 | yes | Banners pay discovery XP; double-key discovery; dead `shards_supported` |
| hearth_db.gd | 274 | yes | Stale economy comment; tithes dominated or mistimed (SYS-8) |
| upgrade_db.gd | 485 | yes | Stale "620 ash" comment; duplicated flags (SYS-3) |
| paths_db.gd | 215 | yes | Name collisions; owes points in the Deeper Night (SYS-2) |
| level.gd | 94 | yes | Sound (the one XP table; `gather_node` ignores it) |
| vows.gd | 213 | yes | Late vows pay for finished things; hidden road effect |
| progression.gd | 44 | yes | Sound |
| fire_spot.gd | 32 | yes | Sound |
| charm_pickup.gd | 125 | yes | Double toast; stale "six" |
| core_pickup.gd | 22 | yes | Stale comment |
| charm_chest.gd | 37 | yes | Empty `release()` |
| icons.gd | 369 | **no** | Icon drawing |
| skills/*.gd (5 files) | 554 | **no** | Not read |
| fx/*.gd (5 files) | — | **no** | Not read |

**core/life, other folders (read only where cited)**

| File or folder | Lines | Read in full | Verdict |
|---|---|---|---|
| encounters/elites.gd | 456 | partial (1-200) | 4 trophies never delivered (SYS-6) |
| encounters/director.gd | 1000 | partial (600-650, 740-850) | Bounty and Deeper Night logic (SYS-2, SYS-6) |
| encounters/tiers.gd | 246 | partial (25-60, 110-135) | `night_depth` NG+ inversion (SYS-2) |
| encounters/, the other 25 files | ~3,350 | **no** | Includes deeper_bell 1-60 and a guardians grep |
| secrets/pages.gd | 189 | partial (REWARDS) | Generic coin rewards (SYS-5) |
| secrets/, the other 24 files | ~5,470 | **no** | Header of secrets.gd only |
| village/village_shop.gd | 291 | partial (17-235) | Sound; restock on the village clock (SYS-8) |
| village/village_cast.gd | 476 | partial (WARES 408-412) | Restoration wares: good |
| village/village.gd | 820 | partial (clock lines) | 600 s night, unsaved |
| village/, the other 26 files | ~7,280 | **no** | |
| folk, settle, wayfarers, wildlife (60 files) | ~16,200 | **no** | Outside the economy |

**core/world, core/story, ui, autoload, core/player**

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| core/world/brazier.gd | 335 | yes | Tick-phase rule broken; three fire-name tables |
| core/world/camp_rite.gd | 288 | yes | "Rested." lie; pad key; prefix-matched reasons |
| core/world/camp_spot.gd | 35 | yes | Sound |
| core/world/fire_road.gd | 280 | partial (1-140, 181-232) | Toll capped at carried ash (SYS-1, SYS-7) |
| core/world/ember_post.gd | 200 | partial (1-30) | |
| core/world/night/reach_state.gd | 255 | partial (1-60) | Factions: thin but connected |
| core/story/acts.gd | 203 | yes | Stage regresses in the Deeper Night; "fifth great one" |
| core/story/days.gd | 50 | yes | Sound (fixes r39 P-5) |
| core/story/ember_trace.gd | 168 | yes | Sound; toll toothless (SYS-1) |
| core/story/long_ledger.gd | 196 | yes | Pays surplus currency (SYS-2) |
| core/story/long_ledger_data.gd | 63 | partial (1-40, RANKS) | Kill-count bounties |
| core/story/first_hour.gd | 69 | partial | Conflicts with feature_tips (SYS-7) |
| core/story/feature_tips.gd | 89 | partial | Points to a gated menu (SYS-7) |
| core/player/ash_mound.gd | 81 | yes (20-81 plus header) | Sound |
| core/player/player_vitals.gd | — | partial (120-175, 290-360) | Death drops ash only |
| autoload/travel.gd | 771 | partial (about 85%; 170-200 and 640-771 skimmed by function list) | Misplaced comment; slot text resets in the Deeper Night |
| ui/shop.gd | 575 | partial (1-80, 233-520; layout 93-232 and icons 519-575 not read) | Dead ternary; stale header |
| ui/hud_forge.gd | 136 | yes | Drawing helpers; halo comment |
| ui/hud_rest.gd | 71 | yes | Tick rule |
| ui/codex.gd | 1012 | partial (1-40, 84-246, 297-400, 611-675, 900-922) | Dead region-banner code in the Realm |
| ui/growth.gd | 1606 | partial (1-140, the bells, 1400-1425) | Shows the unclamped cooldown |
| ui/world_map_travel.gd | 78 | yes | Second entry to the Ember Road |

Save data: the `progress`, `story` and `systems` sections were read in `travel.gd:385-490`. Per-system keys were listed by
grep: progression, stable, ash_mound, secrets, village, gear, world_pois, watch, reach, hearth, encounters, vendor, and others.
