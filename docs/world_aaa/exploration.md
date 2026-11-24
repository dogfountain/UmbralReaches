# Exploration: destinations off the road (core/world/realm/explore/)

Luke, 24 Nov: the Realm is spread 1.5x and wants to be AAA, colourful and meaningful. The waymarks agent put small landmarks along
the roads (docs/world_aaa/waymarks.md); this module puts the DESTINATIONS in the wild between places: somewhere to go, a reason to go
(a fight, a climb, a puzzle), a reward, and a story in the dressing.

## Research (web search, 24 Nov)

- Elden Ring: the world is dotted with bite-sized pockets (catacombs, caves, tunnels, tombs), fewer than a typical open world but each
  of higher quality, and each reliably ends in a reward; some catacombs are built around a lever or a locked door deeper in; the
  bonfire's golden trail points to the nearest point of interest (gamedeveloper.com, "How Elden Ring succeeds by ignoring 20 years of
  open world design"; gamesradar.com, "A perfect blend of mystery and cruelty puts Elden Ring's open world above the rest").
- Breath of the Wild: Nintendo used real-world map data to set how far apart points of interest sit, and moved players off towers
  toward varied landmarks (shrines, stables, enemy encampments) (GMTK, "How Nintendo Solved Zelda's Open World Problem"); a critique
  notes Korok seeds follow predictable templates and never carry a quest, so a destination must carry a story or a fight, not only a prize.
- Pull and layered reveal, three landmark scales, breadcrumbs, night-readable signals: docs/world_aaa/basis.md (Tsushima, BotW CEDEC
  2017, Skyrim/Fallout 3 content spacing).
- Not found: a solid source on Skyrim's dungeon spacing numbers; the 120 m gap here is our own number (about 27 s at a walk, inside the
  "something within a minute" band).

Rules taken: every site has an approach that reads from afar (a light, smoke or a silhouette), a challenge of a different shape
(fight, climb, puzzle, hidden switch), a reward from the existing tables, and a page that says what happened. Fewer, better sites;
kinds rotate so two neighbours are never the same story.

## The design

Module `explore` (core/world/realm/explore/explore_sites.gd), run after the terrain stamp and before the waymarks (a site is a "pull" for
them, and they lay breadcrumb cairns to it: `explore_` pois added to their breadcrumb filter). `-- --no-explore` turns it off.

1. Gap measure at build time, no coordinates: a 20 m grid over BOUNDS (28 m in), minus the ways and the hearth/summit/rift/ossuary/henge
   regions; each cell's distance to the nearest destination = region centres, every `world_poi` host (the wonders, caves, hermit
   places, pois), every registered WorldLanes site 8 m or wider (not waymarks). The emptiest cell farther than 120 m gets a site;
   repeat (max 40) until none is left or a cell cannot hold anything (given up). The build logs `EXPLORE ... gap ... A -> B m2`.
2. The kind is drawn by biome weight and by how few of that kind already stand; the footprint must be clear of ways and sites (2 m),
   dry and gently sloped; searched 0/12/24 m round the cell; the entrance faces the nearest way.
3. Each site: a WorldLanes site (flora keeps off), a `world_poi` host (discovery banner, map pin, subzone), lore carriers (LoreIndex),
   lit signals (NightRegistry rows via group `night_signal`, jewel tones, cap 56), a chest by its own id (once per save), guards.
4. Guards: a camp pushed to `core/enemy/realm_camps_explore.gd` (EnemySpawner appends it when it plants; never thinned), or an elite that
   wakes when the wanderer comes within range (an Area3D; `SecretsKit.spawn_elite`, bounty and slain-mark by the secrets director via
   meta `secret_elite`). Nothing runs per frame; the dressing is baked by the lore kit (merged meshes, prop range culling).

## The kinds (the MAP: by kind, biome and region; the exact points come from the layout at build time)

| kind | where (biome weight) | story | challenge | reward | far signal |
|---|---|---|---|---|---|
| tower (The Leaning Watch...) | heath, crag, meadow, ruin | the last watch; the beacon went out | a stair of blocks up the open side to a timber roof; sometimes a pack at the foot | iron chest on the roof, two pages | lit fire basket on the roof (TOWER row, amber) |
| chantry (The Fallen Chantry...) | ruin, meadow, glade | the sexton walled the dead in | the Last Sexton (elite ossuant) wakes in the nave | iron chest in the vault behind the apse, relic fragment, sexton's ledger, choir graves | candle light in the vault (violet-gold) |
| camp (The Reavers' Hollow...) | heath, crag, ash, wood | deserters and reavers; two who followed them home | a pack of the biome's roster, sometimes a chief (elite husk) | iron hoard, grave-iron, hair rope; orders and a tally | camp fire (orange row) |
| lair (The Gnawing Den...) | crag, oldforest, glade | a hunter's last tally in the stone | the Den Alpha (elite leaper or husk) | nest chest with ember shard and relic | red eyes in the rock (MYSTERY) |
| barrow (The Sunken Barrow...) | fen, ruin, heath | a king sealed in from inside | the dead outside; press the worn stone to open the cairn's niche | iron chest, ferry coin, relic | two cold blue braziers (COLD rows) |
| stones (The Counting Stones...) | glade, heath, oldforest | five stones that want touching in order | puzzle: touch by notches, fewest first; wrong resets | reliquary chest rises at the ring's heart | violet light over the ring |
| wreck (The Beached Hull...) | fen, salt, any shore | the lake took the boat's crew | the drowned who came with it | iron chest in the lee, ferry coins | cyan stern lantern |
| farm (The Burned Farm...) | meadow, heath | the family still sets the table | the farm's dead (pack) | cellar chest, ash seed; child's letter, chalked table, cellar hatch | pale ghost light in the doorway |
| witch (The Hedge-Witch's Hut...) | oldforest, fen, glade | Marren the midwife, not hanged but fed | the Hedge-Witch (elite wretch) | shelf chest with ash bloom and relic; her note | green cauldron fire |
| bones (The Giant's Rest...) | crag, ash, salt | something that size does not just die | walk the ribs; a nest of burrowers behind | ribcage chest with ember shard and two relics | cold light in the skull's sockets |
| battlefield (The Field of Banners...) | heath, meadow, ruin | the line held because no one said stop | the dead on the line (ossuant, husk, bulwark pack) | commander's chest, grave-iron x3, mason mark | two crimson signal poles |

Regions: the kind weights follow each region's biome (RealmLayout REGIONS biome), so a heath gap gets stones, a battlefield or a watch,
the fen a barrow or a wreck, the old forest a witch or a den, the crags a lair or bones, ash a camp or bones, the glade stones or a
witch. Map pins, the compass and the codex take them from the `world_poi` group (discovery banner, subzone, map) and the lore carriers.

## Gap before and after (estimate, nothing was run)

The spread land is about 910,000 m2 playable; with the places, wonders, hermit caches and caves already standing, my estimate from the
layout is that roughly 20 to 25 percent of the grid (about 200,000 m2) is more than 120 m from any destination, mostly the broad
Far Reaches wilds and the heath between the roads. The module can fill about 30 to 40 cells of 120 m reach each (up to 40 sites), which
would close the large holes and leave only unreachable ground (lava, cliffs, water). The build prints the real numbers (`EXPLORE n sites
{...}; gap ... -> ... m2`); read them from the first full build and from zz/placement_audit.

## Missing models and props (for the Blender pass; nothing is faked in code)

- A real ruined watchtower shell with a timber floor and ladder (the stair and floor are kit boxes at the moment); fire basket for a roof.
- Chantry nave with vaulted crypt stair and a loose-stone door; saints' statues in chantry colours.
- A ribcage, spine and skull of a giant (the bones are box segments; a sculpted set, three ribs, two vertebrae, one skull, is wanted).
- A beached longboat with a climbable deck, mast stump, net and ribbons (sig_boat_hull is a closed block collider).
- A burned farmhouse set (charred beams, collapsed roof, chimney, cellar hatch with chain, burnt plough); a witch's hut with bent roof beam
  and hanging bundles, cauldron on a tripod, jars; a barrow mound with a lintelled door and a sinking worn stone; a menhir with cut notches
  (1 to 5 as separate meshes); a Reaver banner of teeth; an alpha's den mouth (a rock arch).
- Per-instance cloth in crimson, saffron and indigo (the lore flags are single-toned).
- Not built, needs terrain: the sinkhole with a ledge path (needs a carved crater in land_q, which is off limits) and the shipwreck in the
  shallows (the hull stands on the dry shore instead).

## What to capture

One still per kind at dusk from 60 m (the far signal), one at the entrance, one of the reward; the stones puzzle solved; the tower roof
looking back along the road; a minimap and world map with the new pins. Check: nothing floating on a slope, the stair of the tower reaches
the roof, the chantry vault door is wide enough, the lights do not blow the budget.
