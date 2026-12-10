# Progression critique and rework (22 Nov 2026)

Luke, after playing: the discovery card pops up too often; after the first talk with the keep you can fight a boss;
every task is open and on the map at once; the first boss has too much health; you level too fast; gear never asks
anything of you. This is what the code did, why it reads as overload, and what now replaces it.

## What the night did (before)

**Who gives what, and when.** `QuestGiver.available()` had one gate for the whole game: `flag:met_keep`. The moment
the keep spoke, every one-time task without its own `avail` line (about 100 of ~170) was offered by its giver at once:
Hearthward's dozen, the road's seven, the Thornwood, the fen, the Holds, the Marches, the three Far Reaches towns
(left open from the start by the 17 Nov story pass). Hearthward alone carried a dozen gold marks.

**What unlocks the bosses.** The keep's next line was "Pick a door": the thorn seal (Thornwarden) or the gallery seal
(Bone Abbot), either first, from minute five. Arenas checked only `requires_bosses` / `requires_bells` (the summit).
The Anchoress and the Speaking Crown had no gate at all. Nothing read the wanderer's level or gear.

**The map.** The world map fogs by discovered region, but a giver's "!" is a map marker, the minimap and compass read
every marker, and with ~100 tasks offered the hub and the road were solid gold. Hitching posts were pinned everywhere,
found or not. Every active task's target pins through the fog (that part is right: it is your task).

**XP against the curve.** `need(L) = 60 + 20 L`, so level 5 cost 500 XP and level 10 1,500. Each place paid 20 on
discovery (about 30 regions and 80 named spots: ~2,200), a task 24 + 1.5 x its ash (~50), a kill 3-5 (doubled while
rested). Walking round Hearthward and doing three errands gave level 4-5 in the first half hour; level 10 came
before either keeper. The 15 Nov curve was fitted to the *whole* night's XP, but with everything open from minute
five the early levels came from discovery and errands that were never paced.

**Gear and bosses.** Item level "changes nothing by itself" (`gear_gap.gd`): no boss asked for any. Boss health was
flat across the order a player meets them: Thornwarden 600, Bone Abbot 620, Anchoress 560, Speaking Crown 640,
Ascended Warden 760 (the raid numbers of r34). The *first* great one the player was sent to was a 4-6 minute raid
fight with an intermission and a song that halves your blows, at about level 3-5.

**Discovery.** The carved "discovered" card was once ever (CodexStore), but every re-entry of a region or a named
spot drew the same carved plate at 40 px with a danger line, on a 60 s per-place gap, and took the discovery lane's
90 s budget, so a real first discovery soon after came out as a corner line. The Ossuary's zone card replayed every
session.

## Diagnosis

Nothing was paced: one flag opened the whole game, the bosses had no order, and the numbers that should mark
growth (level, item level, boss health) were flat. The three acts and the bells existed in the story text and in
`QuestDB.OBJECTIVES`, but the systems underneath never followed them.

## The rework

**One stage, read from facts** (`core/story/acts.gd`; old saves land where their facts put them). This table is the 22 Nov plan: the stages as built (0 to 7, one act a great one) are in `acts.gd`'s header:

| Stage | Opens when | Task countries opened |
| --- | --- | --- |
| 1 Hearthward | the keep has spoken | Hearthward, the Pilgrims' Road |
| 2 The thorn door | 3 tasks done and a valley fire lit, or level 4 | Thornwood, fen, Holds, chapel/glade |
| 3 The crypt door | the Thornwarden is down | Ossuary, Waiting Field, downs, oak, well, orchard, mere, moor |
| 4 The peal (Act II) | both keepers down | quarry, foundry, crags, the west and east Marches, the summit's tasks |
| 5 The far road | one bell answered | Siege Lines, Anchorholds, the rim, the three towns and the Far Reaches |

**Tasks a few at a time.** A task is offered only once its country's stage is open, and each country shows at most
two of its tasks at once (offered or under way, in the ledger's order); finishing one reveals the next. The bells,
the peal, the summit's tasks and the keep's first errand are never held back by the window. Dailies follow their
country's stage. Fewer offers means fewer gold marks on the minimap, compass and world map; hitching posts now wait
for their country to be found.

**The main line follows the acts.** Find the keep, kindle the meadow fire, earn Hearthward's trust (three tasks and
the fourth level), then the thorn seal, the Thornwarden, the gallery seal, the Bone Abbot, Brannoc and the bells.
The doors are no longer either-or: the thorn door first.

**Bosses in order, each a level and a gear check.** An arena stays silent (with a toast that says why) until the
great one before it is down, the wanderer has the level, and the four slots average the item level:

| # | Great one | Level | Item level | Health | Damage |
| --- | --- | --- | --- | --- | --- |
| 1 | Thornwarden | 5 | 6 | 300 (was 600) | x0.7 |
| 2 | Bone Abbot | 9 | 12 | 465 (was 620) | x0.85 |
| 3 | Anchoress | 13 | 17 | 530 (was 560) | x0.95 |
| 4 | Speaking Crown | 15 | 20 | 640 | x1 |
| 5 | Ascended Warden | 18 | 23 | 760 (bells still weaken him) | x1 |

Item level is 8 + 7 per rarity + 3 per raise (+3 set, +4 named, +6 legend), averaged over four slots (empty = 0):
two quest pieces pass the first check, the Thornwarden's two boss pieces pass the second, Act II's Hallowed rewards
and raises at a fire the rest. The world map and compass name the check.

**A slower curve, fitted to the content.** `need(L) = 100 + 40 L` (was 60 + 20 L): level 5 at 900 XP, 9 at 2,340,
13 at 4,420, 18 at 7,920, 30 at 20,400. XP rates: kill 2 / tough 4 / elite 12 / Deeper elite 20 / rare 30, task
24 + 1.5 x ash (unchanged: tasks are the spine), region found 15, named spot 5, fire 30, seal 50, great one 250,
keepsake 15, homecoming 15, gathering 3. Rested XP is kept (decision of 5 Nov). Estimated XP by stage, doing most of
each: ~1,400 (level 6), ~2,700 (level 9), ~5,100 (level 13-14), ~7,500 (level 17), ~10,700 (level 21); everything,
about level 25; the cap needs the Deeper Night.

**Discovery.** The carved card shows once, the first time ever. Entering a place again shows a small banner with the
name alone for about two seconds, at most once per place every two minutes, on its own lane, so it never spends the
discovery budget. The Ossuary's zone card plays once per save.

## Kept

Every task, boss, region and system stays (content is thin: nothing cut). Item level, gear sets, rested XP, the
dailies and the guide stay; the Far Reaches are reached by the road after the first bell rather than from minute five.
