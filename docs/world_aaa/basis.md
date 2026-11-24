# The AAA world: research basis and the 1.5x spread

Luke, 24 Nov: "the world should be 1.5x in size but with the same amount of everything, it must also just be spread out more.
like a location should feel like a distance from another", "remember the world needs to be colourful and meaningful",
"remember triple a world, take inspiration first and research". His choices: flora full density near places and roads,
thinning into the wild; all work in parallel. This file is the design every world change this round follows.

## What the best open worlds do (research)

Sources: Nintendo's CEDEC 2017 field-design talk on Breath of the Wild (Matt Walker's translation,
gist.github.com/idbrii/e39fe96279aa1670319bfa521d907399); Parker Hamilton's GDC 2021 talk on Ghost of Tsushima's landmarks,
reported in "A taxonomy of weenies" (gamedeveloper.com); A. Adamkiewicz, "The importance of content spacing and level design in
free-roam games" (gamedeveloper.com, on Skyrim, Fallout 3, Fallen Earth, LA Noire); R. Yang, "Open world level design: spatial
composition" (blog.radiator.debacle.us, 2017); the PlayStation blog on crafting Tsushima's look (bold colour, limited foliage
kinds per biome); reviews of Elden Ring's sightline-led regions.

1. **A pull every 30 s, content within 60 s.** Ghost of Tsushima's rule: while travelling, something draws the eye every 30 s or
   less. Skyrim and Fallout 3: never more than about a minute on foot from meaningful content. A place is not "far" because it
   takes long; it is far because a journey with its own beats lies between.
2. **Three landmark scales, kept distinct** (BotW's triangle rule). Big: seen from anywhere, an anchor (a spire, a henge on its
   hill, a beacon's smoke). Medium: blocks the view and promises something behind (a ridge, a ruin wall, a copse). Small: sets the
   walking tempo (a waystone, a cairn, a shrine, a fallen cart). No muddy in-between sizes.
3. **Layered reveal.** Hill, then structure, then tower: each layer hides the next, so a far landmark is found in stages.
   Triangles half-hide (they invite); rectangles fully hide.
4. **Gravity, not a funnel.** Landmarks of different pull in different directions, so routes spread over the land instead of one
   path (BotW heat maps). Roads meander so the goal is revealed round a bend, never seen whole from start to end.
5. **Breadcrumbs.** Small ground markers at intervals toward a hidden place (Tsushima's torii gates): a soft countdown.
6. **Night-readable signals.** Smoke, embers, fireflies, birds, lit windows: a landmark reads from afar at night and changes as
   you near it, or when its task is done. Music and ambience belong to places, not a loop over the land.
7. **Clear the sightlines.** Tsushima cut trees that hid a town or a camp's smoke. Every big landmark gets its views kept open.
8. **Content is distinct from filler.** A place has its own silhouette, palette and sound; set-dressing alone is not content (LA
   Noire, Fallen Earth's empty rides). Each stretch has a reason: lore, a find, a fight, a view.
9. **Colour identity per region.** Tsushima's bold palette per prefecture, and few foliage kinds per biome so each reads fresh.
10. **Density by rule.** Things gather where they make sense (BotW's birds only round big trees): debris by ruins, trampled ground
    by camps, char by burns, offerings at shrines. Danger rises from the edge of a place inward.

## Our numbers

- The wanderer walks at 4.5 m/s and sprints at 7.5 m/s; a horse gallops at about 10 m/s.
- Before the spread, neighbouring places were 28 to 110 m apart: 6 to 24 s at a walk. Hearthward to the Glimmer Glade was 6 s.
  They read as one cluttered village, not a journey.
- After 1.5x, neighbours are 42 to 165 m apart: 9 to 37 s at a walk. The core places sit about 25 to 36 s apart, the band the
  research asks for. Small landmarks (scale 3) fill each gap so a pull comes every 15 to 30 s.
- The Realm becomes 1110 x 822 m (from 740 x 548). Corner to corner it is about 1.4 km: about 5 minutes at a walk, about 2.3
  minutes on a horse.

## The spread (engineering)

One mapping, in RealmLayout: `sp(p) = PIVOT + (p - PIVOT) * SPREAD`, with SPREAD 1.5 and PIVOT the spawn brazier's xz
(0, 33), so Hearthward stays where it is. `unsp` is its inverse. A Vector3 keeps its y.

**What spreads (goes through `sp`):** every authored WORLD ANCHOR, that is, a position given in world coordinates that says
where a thing is in the Realm:
- RealmLayout: BOUNDS, OLD_BOUNDS and OUTER (scaled about the pivot), REGIONS (centres and rects; radii scale), SLOTS, BASE_PATHS
  points, the *_C centres (HENGE_C, CHAPEL_C, GLADE_C, BARROWS_C, LAKE_C, SPIRE_C, WELL_C, QUARRY_C, OAK_C...), MARCH_WALL_X and
  MARCH_GATES, PANS, SIEGE_RINGS centres, the RIVER points, RAIDS anchors, OSSUARY and its gate, SUMMIT and the crossing, Endgame.O
  and O2.
- The fires (realm_bosses BRAZIERS and R34_FIRES: the fire and the point it faces both spread, so the facing keeps its direction),
  POI centres, enemy camps, elites' haunts, guardians, the quests' world anchors, lamps' places, the village's anchors, the
  wayside's cells, the wonders' sites, vistas, wayfinding, secrets' sites, the Ossuary's frame.

**What does not spread:** anything inside a place, given relative to that place's own anchor or frame: a building's walls, a
stair's steps, a camp's seat 2 m from its fire, a door's offset, a room's furniture, a boss arena's radius, a raid floor, a fire's
respawn spot 1.8 m off it. A place keeps its size. So do the land features a place is built on: the Well's rim radius, the
Spire's bluff plateau, the quarry's benches, the Grandmother Oak's knoll, the March Wall's height and thickness. Their CENTRES
spread, their shapes do not.

**The land:** the broad terrain (the macro hills, ridges, valleys and noise) stretches with the spread: it is evaluated at
`unsp(p)`, so hills grow 1.5x wider at the same height and the far land opens out. The local shapes that places stand on (the
Well, the Spire's bluff, the quarry cut, the oak's knoll, the lake's shore, the river bed's width, the pans' flat, the siege
rings, the rift's lava sheet) are evaluated in their own frame round their spread centre, at their authored size. The lake and
the pans may grow with the land where no structure rides their edge.

**Roads:** path points spread. Where a road ends at a door, a stair foot, a gate or a bridge, the end is re-anchored to the
place's own point (computed from the place's anchor plus its local offset), so it still meets the door exactly. Meander steps
stay in metres.

**Between places:** the gaps grow, and they get content by the research's rules, not by copying places: scale-3 landmarks
(waystones, cairns, shrines, ruined carts, standing stones, a fallen tree across a stream) every 15 to 30 s of walking along each
road, breadcrumbs toward hidden places, night signals (smoke, fireflies, a lit window far off), sightlines to the big landmarks
kept clear. Flora is full density near places and roads and thins with distance into the wild (Luke's choice).

**Caches and saves:** placement and flora caches re-key on their source (they rebuild once). Saved checkpoints are world
points: a save made before the spread maps its checkpoint, last position and dropped items through `sp` on load (save version
bump), so an old save lands where it was relative to the world. Kindle memory is by fire name and needs nothing.

**Tests:** zz tests with hard-coded world points use `RealmLayout.sp(...)` for them; local offsets stay.

## Colour and meaning

Luke, 24 Nov: "it must be extremely vibrant but still dark fantasy". HIGH SATURATION at DARK-TO-MID VALUES: jewel tones
(emerald moss, crimson and rust earth, amethyst heather, sapphire water and fog, amber grass, teal lichen, blood-red berries),
shadows tinted deep blue-violet or teal (never grey), luminous accents (bioluminescent fungi and flowers, wisps, fireflies,
mineral veins catching the moon), fog tinted per region. The night stays dark; fires and windows stay the brightest things. A
frame should read as a rich dark-fantasy painting, never a muddy night.

Every region has a colour identity that reads at night through its materials, its plants and its lights (the night stays dark:
no global brightening, dark-night-bright-landmarks):
- Hearthward: warm amber windows, hearth orange, worn honey stone.
- The Glade and the Orchard: teal and moon-green, pale blossom, cyan glimmers.
- The Thornwood: deep green-black, rust bracken, red thorn-berries, ember-red at the henge.
- The Fen and the Mere: cold teal water, violet heather, will-o'-wisp green.
- The Barrows and the Ossuary: bone-white, candle gold, grave blue.
- The Moor and the Crowns: ochre grass, grey-violet stone, wind-bent gorse in yellow.
- The Rift and the Foundry: black ash, molten orange, sulphur yellow.
- The Downs and the Far Reaches: silver grass, chalk white, standing stones under starlight.

Between places the GROUND itself varies (Luke, 24 Nov: "the ground in all these random areas can be different colours and
not just the same"): large and medium natural patches, 15 to 80 m across with warped edges, of rust clay, dark peat, ochre dry
grass, silver lichen on stone, moss in damp hollows, chalk breaking through on crests, heather mats, bracken litter, ash scars and
small flower meadows, by noise, slope, height, wetness and the region's palette: a new patch every few dozen metres, never
confetti, never one tint per biome.

Meaning: every place answers "what happened here, and why should I go?" in what is placed there: tracks, offerings, debris,
light. The scatter between places follows the same rule.

## Signature landmarks (scale 1)

Luke, 24 Nov: "add things like a mountain with waterfall, make the game actually triple a". The spread land gets new big
anchors, each seen from most of the Realm at night by its own light or motion, each a place with a reason to go (a find, a
story, a climb, a view), each modelled in Blender (asset-design-bar):
- **The Falling Mountain**: a peak on the spread land's edge with a waterfall falling from a high cleft into a plunge pool and a
  river; moonlit spray, mist at the foot, a climb to a lookout behind the fall. The waterfall reads at night (moonlit white
  water, spray glints) and is heard from far off.
- Others in the same spirit, placed so the three-scale rule holds across the whole map: a lone great tree on a ridge, a ruined
  tower on a sea-stack or lake island, a crater lake, a sky-high arch of rock. Each region's big anchor is unmistakable in
  silhouette and colour.
They are placed so a scale-1 landmark is visible from every place, gaps get a reason to cross them, and sightlines to them stay
clear.

## Quests stay whole (Luke: "ensure everything in terms of quests are not broken in this new world")

Every quest, task, daily, hunt, escort and courier run is checked after the spread:
- every giver and turn-in NPC exists, stands on ground and is reachable from the road;
- every world target (a find, a kill site, a lever, an item drop, a ward, a door) resolves to a point inside BOUNDS, on solid
  ground, not inside a solid and not under water;
- every route a quest walks or escorts along (the trail, escorts, defends) is walkable end to end (the nav reaches it);
- timers and par times that came from distances (escort timeouts, couriers' par times, defend waves) are scaled with the new
  lengths where they were hand-set;
- the compass, the map pins and the quest trail point at the spread places;
- (Luke, 24 Nov: "all quests, stories, markers etc needs to map correctly to the new area") every marker, story trigger, map
  pin, inked map line and label, codex place and trail point is spread by the same frame rule; the audit's QUEST check also
  reports any marker more than 6 m from what it names (MARKER_OFF).
The placement audit gains a QUEST check that walks every quest's anchors this way, and the quest tests run in the suite.

## Frames (how places keep their shape)

A point inside a place's frame moves RIGIDLY with the place (old + (new centre - old centre)); any other point spreads about the
pivot (tools/spread_coords.py, RealmLayout.moved2/moved3, RealmLayout._frames for the land). Frames, in order: the Glimmer Glade
(-28, 32) r 16 (moves out whole); Hearthward (0, 33) r 30 (stays; its ground's frame is 40 m); the Well (72, 204) r 34; the siege
lines (-206, 148) r 54; the Saints' Quarry (-127, -104) r 54; Thorn Henge (-86, -24) r 62 (its stair foot and the Shrine fire
with it); the Anchorhold (214, -132) r 50; the Spire (242, 6) r 22; the Ossuary (-9, 169) r 72 (with OssFrame.ORIGIN). A large
region's rect is spread plainly even when its middle falls in a frame (the Thornwood, the Waiting Field, the Downs).
The endgame (the rift, the threshold, the crossing, the summit) moves whole: Endgame.O 310 -> 464 (x only, whole 2 m cells for
its borrowed ground); its builders' own coordinates do not change. The land is the frozen old landform (land_q/) asked at
unsp(p), each frame's own ground eased in. Saves from before (format 1) map their checkpoint, bags and ash heap on load.
