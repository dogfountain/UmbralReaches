# Interiors: lived-in rooms

Luke, 24 Nov: "make the world triple A, colourful and meaningful". This file is the design every interior follows: the research,
the dressing system, the room archetypes and what each enterable room got. Code: `core/world/interiors/` (`room_dresser.gd`,
`room_sets.gd`, `room_props.gd`). Colour rules: docs/world_aaa/basis.md "Colour and meaning"; light: docs/world_aaa/lighting.md.

## Research (what the best interiors do)

Sources: Game Developer on environmental storytelling in staged areas (The Last of Us: remnants of the past the player reads for
cause and effect; gamedeveloper.com/design/environmental-storytelling); Game Developer, "Applying the elements of design and
principles of design in level art" (gamedeveloper.com/art/applying-the-elements-of-design-and-principles-of-design-in-level-art)
and "Composition in level design" (gamedeveloper.com/design/composition-in-level-design); the SBGames review of environmental
storytelling (sol.sbc.org.br, article 45370: world building, level design and details only work together); Game Maker's Toolkit,
"How Level Design Can Tell a Story" (Fallout 3/4's one-room vignettes; Skyrim's barrows telling funerary practice by traps, burial
goods and the draugr's arrangement); Blendo Games, "Skin Deep: Art Density" (density is how busy something is; put it where the
story needs it); 80.lv "Environment done right: geometry, space, light"; set-dressing guides on negative space (empty areas give
the eye rest and frame the focal piece). The set-dressing and interior-design articles are rules of thumb, not research.

What they agree on, and how we use it:

1. **A room is a vignette: it answers "who lived here and what happened" in one look.** Fallout's best rooms are one scene (a
   skeleton at a table, a note, a gun). So every archetype has an ORDERED set: the focal piece first, its company, then walls,
   floor, story. A set is a sentence, not a catalogue.
2. **Arrangement tells more than objects.** A chair tipped over, a bed turned, a crate split, a sack spilled: the same four props
   say "left in a hurry" or "looted" by pose alone. We have few props; the poses (tipped chair, tipped barrel, broken crate, open
   sack) are free story.
3. **One focal point, supporting clusters, quiet between.** One dominant piece per room (the hearth, the bar, the desk, the tomb),
   secondary things that point at it (chairs round a table, a pot at the fire, wood by the hearth), and bare floor so the eye rests.
   Detail is densest at the focal piece, thin at the edges.
4. **Walkways stay clear.** The way in from the door and the hearth's apron are never built on (a player must cross the room).
5. **Against walls and in corners, not in the middle.** Real rooms put the heavy things on the walls; the middle holds the table
   and the people. Sacks and barrels gather in corners.
6. **Wear tells time.** Dust, grey-brown dulling and darkness say how long ago: kept (0.1), lived-in (0.2 to 0.3), neglected
   (0.5), abandoned (0.8). Cold rooms have no lit lamp: a lit lamp in a house says someone is coming back.
7. **The light is part of the story.** A hearth, a lamp left lit, a candle on a letter: the warmest, brightest thing is the focal
   piece (basis.md: fires and windows are the brightest things).

## The system

`RoomDresser.dress(host, spec)` takes a room's footprint (centre on the floor, yaw, inner half extents, scale, ceiling height,
door, hearth) and an archetype name, and lays the set by rule in the room's own frame (x across, +z to the door, the hearth on the
back wall, a model's front toward -z):

- **Rules:** `wall` (back against it; a mounted piece takes no floor), `corner`, `centre`, `around` (a table's sides, a sitter facing
  it), `on` (stands on a placed table, bed, desk), `scatter`.
- **Kept clear:** the door's walk and the hearth's apron; everything the room already has by hand (`taken`: FURNISH pieces, the
  bar, tables). Nothing overlaps (14 cm gap). Hung things never go on the door's and windows' walls.
- **Seeded:** by the room's id, so a room is identical every night and every run. An item that does not fit is skipped, never forced.
- **Colour:** textiles are tinted jewel tones (crimson, saffron, indigo, emerald, amethyst, teal, rust, plum) by multiplying the
  cloth models' vertex colour; some timber is painted (deep red, blue, green, ochre). Values stay dark; wear dulls and darkens.
- **Light:** props with a flame (`lamp`, `niche_lamp`, `chandelier`, `candle`) add a warm light through `Interiors.light` (so
  LightPolicy fades and budgets it and the director's bounce lights the people); at most three per room's dressing. A table's
  candle cluster uses the room's own kit cluster. Cold archetypes (`lit` false) add none.
- **Cost:** one MeshInstance3D per material set per room (jewel tints are vertex data, so a room is two to five draws) and one
  static body of boxes for the big pieces; each room's meshes use a visibility range (30 m plus the room's size), so a room is
  not drawn beyond that; no per-frame work (static meshes; the lights' flicker is the existing single driver).
- **Props:** only Blender-made models. A logical name ("bed", "pot") lists candidate glbs, best first; the first that exists is
  used, so a prop the Blender pass has not made yet is a quiet gap today and appears the day its file lands in art/models/props.

## Archetypes and their sets

(Order is the placing order. Items marked * need a prop that does not exist yet.)

| Archetype | Palette | The sentence | Set |
|---|---|---|---|
| taproom | crimson, saffron, indigo, emerald; painted red/blue/ochre | a stage: the bar its back, the fire its heart | chandelier, ledger on a lectern, guest beds on the far wall, chest*, hung tapestries, wall lamps, barrel and crate in the front corners, a spilled sack, firewood by the hearth, a chair knocked over (60 %), hearth pot*, crocks*, rug* |
| farmer | saffron, indigo, rust, emerald | the household that works here: a pot always on, the child's bed by the fire | hearth pot*, parents' bed, cradle*, child's bed with a toy*, shelf and crocks* beside the hearth, herbs*, a hanging, flour sacks in the corner, a spilled sack, wash tub, rug*, a wall lamp |
| widow | indigo, plum, saffron | two of everything and one of each kept as it was: the empty chair, the lantern left lit | table with two chairs, two beds (one never slept in), a letter* and a candle* on the table, wall lamp by the hearth, chest*, spinning wheel*, herbs*, firewood, a hanging, rug* |
| scholar | amethyst, emerald, indigo | books before bread | desk with a chair, books on it, candle*, lectern, bookshelves*, shelf, an afterthought of a bed, chest*, crate, lamp, rug* |
| watch_post | indigo, crimson, rust | a roster, a cot for the next shift, arms, a lamp never let out | table and chair with a ledger, cot, rack (arms and cloaks), hanging, wall lamp, firewood, hearth pot*, crate, bucket* |
| hall (earth-house) | rust, crimson, teal | the old folk's longhouse, the hearth in the floor | barrels and crates in the front corners, sacks, firewood, a bed in the back corner, chest*, rack (nothing hung: the earth roof slopes) |
| vestry | crimson, amethyst, saffron | vestments, a ledger of the dead, candles for those who still count | lectern ledger, chests*, shelf, hangings, pews, censer*, niche lamps, long rug* |
| hermit | rust, teal, saffron | one of everything, none of it new | bed, pot*, stool*, herbs*, crocks*, sacks, firewood, bucket*, a book |
| abandoned | indigo, plum, rust (wear 0.8) | left in a hurry a season ago, cold | table, a chair pushed back, a chair knocked over, a made bed, a letter*, a toy*, a split crate, a tipped barrel, cobwebs*, rubble |
| looted | crimson, saffron, indigo (wear 0.5) | somebody was thorough; the poor things were left | table askew, two chairs knocked over, bed turned, chest*, two split crates, spilled sacks, a tipped barrel, books on the floor |
| crypt | bone, plum, indigo (wear 0.6) | cold, ordered, candles in niches for the dead nobody visits | sarcophagus* (a plinth block now) as the focal, a saint against the back wall, two niche lamps, urns*, a leaning tablet, altar cloth*, rubble, cobwebs* |

## Which room got which set

| Interior | Set | Story |
|---|---|---|
| The Grey Heron (inn, Weirford) | taproom | Dorrit Marl keeps the ledger; the far beds are for whoever pays |
| Weirford cottage A | farmer | the miller's household (Osk and Sedge): the girl's bed by the fire, flour on everything |
| Weirford cottage B | widow | two beds, one chair pulled out, a lantern left lit |
| Weirford watch hut | watch_post | Captain Cassel's post |
| The Hearthward keep (tavern.gd) | taproom (no chandelier, no beds: it has its own) | the oldest fire in the Realm; hangings on the west wall only |
| The Rooted Holds' earth-house | hall | hides, the high seat, the hearth set in the floor |

Not dressed by this system, and why: the open smithy and stables (dressed by the people's routines, no walls to dress against);
the lamp spire (a stair, no floor); the dungeon and deep-hall rooms (one Interiors box per complex, and each already carries
bespoke dressing: tombs, cauldron, vestments); Hearthward's five modelled cottages and the reach towns' houses (no registered room:
they cannot be walked into yet). The remaining archetypes (scholar, vestry, hermit, abandoned, looted, crypt) are ready:
`RoomSets.ASSIGN` plus one `RoomDresser.dress` call in the builder of the next enterable room gives it its set.

## Props to make (the Blender queue, interiors)

File names are already in `core/world/interiors/room_props.gd`; put the glb in art/models/props with `<Part>__<set>` meshes
(sets: timber, cloth, iron, wax, daub, stone, hewn) and its front toward -z; origin on the floor at its middle (wall pieces: the
back plate at the origin, front +z). Sizes in metres.

| File | What | Notes |
|---|---|---|
| prop_bed_straw.glb | straw-and-blanket bed, slept in (rumpled cloth) | 0.9 x 1.9, cloth part for the blanket (jewel tint) |
| prop_cradle.glb | a rocking cradle | 0.5 x 0.9 |
| prop_pot_hearth.glb | iron pot on a trivet or hanging cauldron with a crane | stands in the hearth apron |
| prop_crock_set.glb | shelf of crocks, jars, a wooden bowl | to stand on a bar_shelf or table |
| prop_herb_bundle.glb | drying herbs, onions, a string of sausages | hangs on a wall, back plate at origin |
| prop_rug_round.glb, prop_rug_long.glb | woven rugs, jewel tones, worn edges | flat, cloth set |
| prop_candlestick.glb | candlestick with a stub | table scale |
| prop_toy_horse.glb | a child's wooden horse | the farmer's and the abandoned house's story piece |
| prop_letter.glb | a folded, sealed letter | flat on a table |
| prop_bookshelf.glb | floor-to-ceiling shelf of books | 1.2 x 0.4 x 1.9 |
| prop_chest.glb | iron-bound chest (lid shut) | painted timber |
| prop_stool.glb, prop_bucket.glb, prop_cupboard.glb | furniture | |
| prop_loom.glb, prop_spinning_wheel.glb | the trade pieces (the widow's wheel) | |
| prop_sarcophagus.glb, prop_urn.glb, prop_censer.glb, prop_altar_cloth.glb | the crypt and vestry | |
| prop_cobweb.glb | cobweb for corners and beams | alpha card, wear sets |

## Captures (what to look at)

At night, standing in each doorway and at the focal piece: the Grey Heron's taproom from the door (tapestries, far beds, the knocked
chair); cottage A and cottage B (colour of the cloth against the plaster; the bed beside the hearth); the watch hut; the Hearthward
keep from the door (west wall hangings; the bar's side clear); the earth-house from the door. Check: nothing overlaps the hearth
apron or the door's walk; no prop pokes through a wall (the dresser keeps 3 cm off the walls); jewel tints read dark and rich, never
neon; lamps add warmth without a floating glow.
