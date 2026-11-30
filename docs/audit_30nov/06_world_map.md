# Audit 06: the world's layout and the map (Umbral Reaches, 29 Nov 2026)

Auditor 06 of 12. Read-only: no game run, nothing in the repo changed. Every claim below is from code or docs I read, with
file:line; the Bone Abbot stair numbers are recomputed in Python from the constants. What I could not check is under
"Not checked". Finished 30 Nov; the coverage table is at the end.

## 1. Verdict

The Realm's bones are sound: ways go somewhere (of 39 ways, one end in the whole network starts off its junction), every
region has a stated purpose, and the Ossuary is the best-thought-out place in the game (a vertical route where each tier
frames the next). But the map is now built by quota, not by intent. Wayside places, milestones, waymarks, hidden
finds, caves and towers are placed by gap-filling rules, and a default minimap shows every chest within 45 m. That is
the "map to clear" the pillars rule out. Water is the worst class of map bug. Luke's drowned step is real (a black
"pool" plane runs through the Counting Stair's shaft), and the same class runs through the dungeon kit: in the Drowned Cave, the cisterns and the Nave's crypt walkways sit under
authored water, and in the six other caves the pool floats on a flat floor. The Bone Abbot's falling floor still uses the
hall's pre-1.6x radii, so its tells land on the safe disc (MAP-17).

## 2. The Bone Abbot stair water bug

### Diagnosis (numbers)

The route: Charnel Pit (local y 4.2) -> the Counting Door -> THE COUNTING STAIR (8 flights) -> the Pit Hall (y -32)
(`world/areas/ossuary/ossuary.gd:8-22`). All numbers are Ossuary-local; world y = local - 7.4 (`oss_frame.gd:13`).

* The stair: `TOP_Y 4.2`, `FLOOR_Y -32`, `FLIGHTS 8`, `RISE = 36.2/8 = 4.525` (`oss_hall.gd:33,64-66,68`), shaft interior
  x 29.8..35.8, walls 0.6 m (x 29.2..36.4), z -96.6..-82.8 (walls to -97.2..-82.2) (`oss_hall.gd:69-79`). Odd flights run
  north down lane A (x 29.8..32.6), even flights south down lane B (`oss_hall.gd:231-238`). Treads per flight:
  `Metrics.steps_for(4.525) = round(4.525/0.27) = 17` (`metrics.gd:15,24-25`), riser 0.266 m, tread 0.529 m; a tread is a box
  from `lo.y - 0.5` to its top (`oss_kit.gd:521-538`).
* Landings: 4.2, -0.325, -4.85, -9.375, **-13.9**, **-18.425**, -22.95, -27.475, -32.0.
* The water: `Ossuary._pool()` lays **PoolFace**, an opaque near-black glossy `PlaneMesh` (albedo 0.012/0.016/0.02,
  roughness 0.3) at `POOL_Y + 0.04 = -15.96` (`ossuary.gd:763-776`, `oss_frame.gd:25`). Its size is the pit's rectangle
  **plus 14 m** (`ossuary.gd:767`: "the Realm's sheet reaches 4 m past the pit's rim and a cell more: the face covers all of
  it (polish, 20 Nov: the pale strip beside the Count door)"). So it covers local **x -5.0..37.6, z -123..-8**: the whole
  Counting Stair shaft (x 29.2..36.4, z -97.2..-82.2) lies inside it.
* Flight 5 (lane A) runs from the south landing at -13.9 down to the north landing at -18.425, so the plane at -15.96 cuts it.
  Counting from the landing: steps 1-7 down are dry (step 7, tread top -15.763, stands 0.197 m proud); **step 8 down
  (tread top -16.029) is 0.069 m under the black surface**, which is the "water over a step" Luke saw. Steps 9-16 are 0.34 to
  2.2 m under, and the landing below them is 2.47 m under. The fifth landing's slit into the hall (sill -17.575,
  `oss_hall.gd:275`) is under it too.
* The stair's own lamps light it from above: `Stair4` at y -11.3, energy 5, range 10 (`oss_hall.gd:312-317`), plus the
  landing's candles at -13.9. So the glossy black plane catches glints and reads as still water filling the shaft.
* It shows only from above: `StandardMaterial3D` culls back faces by default and the face sets no cull mode
  (`ossuary.gd:769-774`). The wanderer "wades in", and the water vanishes once the camera follows below -15.96.
* The pool's kill box does **not** reach the stair: 42 x 4 x 112 at (8, -18.4, -66), lifted 1.2 m by `Lava._ready`
  (`ossuary.gd:755-760`, `lava.gd:16-19`), so x -13..29, y -19.2..-15.2. That is 0.8 m short of lane A's x 29.8. So it
  looks wrong but does not throw the player out.
* A second sheet sits under it: the Realm's own `FenWater`. The pit's neighbourhood stands at the pool's level
  (`land_q/layout_q.gd:790-795`: `OssFrame.ORIGIN.y + POOL_Y` = world -23.4). A water cell is drawn wherever a corner of
  the 2 m ground grid dips under the level (`realm_land.gd:29,861-920`). The grid's lines fall on even local x (world z =
  -256 + 2j). The pit's east foot is at local x 29 in the shaft's band (`oss_frame.gd:22,72-74`), so the cell x 28..30 is
  wet and its quad pokes **0.2 m into lane A** (x 29.8..30.0) at -16.0. `_count_cut` punches only the Terrain mesh, never
  FenWater (`ossuary.gd:911,1008-1060`).
* **Rain makes it worse.** The Realm's water shader lifts its vertices by up to **0.38 m** in a flood
  (`realm_water.gdshaderinc:274-277`, `surface_cover.gdshaderinc:652-661`), and that function never checks shelter. The pit's
  bed counts as "bank" = 1 in the cover's land map (`cover_sim.gd:275-283`: bed -25.6 against water -23.4). The PoolFace
  does not rise (StandardMaterial3D). So in heavy rain the Realm's pale, sky-reflecting sheet climbs up to 0.34 m **through**
  the black PoolFace across the whole pit, bringing back the pale void the map audit fixed (map_audit.md F27). In the
  shaft's strip it also covers step 7 down.

### The fix (S)

1. `ossuary.gd _pool()`: cut the shaft out of the face. Lay three planes instead of one: (A) x -5.0..29.2 over the full z;
   (B) x 29.2..37.6, z -123..-97.2; (C) x 29.2..37.6, z -82.2..-8. Use OssHall's own constants so they track the shaft:
   `sx = OssHall.SX0 - OssHall.SHAFT_T`, `szn = OssHall.ZN_OUT - OssHall.SHAFT_T`, `szs = OssHall.ZS_OUT + OssHall.SHAFT_T`
   (OssHall is already preloaded at `ossuary.gd:37`).
2. `ossuary.gd _count_cut()`: after `punch_terrain`, punch the Realm's water too. Give `punch_terrain` a node-name
   parameter (it finds "Terrain" by name, `ossuary.gd:1012`) and skip the TerrainBody half when it isn't the terrain.
   Then remove FenWater's triangles under the whole PoolFace footprint (`OssFrame.wrect(Rect2(-5, -123, 42.6, 115))`). The
   PoolFace *is* the pit's water, and the Realm sheet under it only does harm: it is the 0.2 m strip in lane A and the
   flood-rise leak.
3. Check: the tour auditor's `zz/audit/tour_probe.gd` already prints `PROBE STAIR ... treads under the PoolFace`. After the
   fix, CountingStair must report 0 (it reports 9 + every tread of flights 6-8 + their landings before it).

### The same bug elsewhere: walkways under a water surface, water held by nothing

| Where | Walkway top | Water | Under by | Evidence |
| --- | --- | --- | --- | --- |
| Counting Stair, flight 5 and below | step 8 down: -16.029 | PoolFace -15.96 | 0.069 m (then to 2.2 m) | above |
| **The Drowned Cave** (cave 3): all 14 stepping stones and the "dry island" the chest sits on | stones: centre y 0.0, 0.8 tall, top **0.40**; island: same box (top 0.40) | 0.50 in all three chambers | **0.10 m** | `caves.gd:286-290`; box centre/size `oss_kit.gd:243-251`; `dungeon_kit.gd:34-36,346-348`. The comment `caves.gd:289` shows how: the stones were cut from 0.7 to 0.4 to be steppable (STEP_MAX 0.45) and the water stayed at 0.5. The cave's own line promises "a chest on a dry island" (`caves.gd:11`) |
| **The Castellum Cisterns' plank walk**: the two boards at each end | i=0 and i=10: **0.40**; i=1 and i=9: **0.68** | 0.70 | **0.30 m** and **0.02 m** | `deep_halls.gd:236,240-245` (boards i 0..10 at v 9.2+2i, water v 8.8..30). The comment ("its first board stood 0.95 m over the floor, more than a step") shows the steppability fix sank them |
| **The Nave's Crypt**: the end room's lower dais step (the reliquary chest's) and the "crypt of the unfinished" dais | **0.40** | 0.45 (end room) | **0.05 m** | `deep_halls.gd:157` (`_end_chest` lower step 0..0.4), `:347` (water 0.45 over v 30.8..44), dais `:385` |
| Nave's Crypt east vestry (said to be dry in the comment; west chapel is the "drowned" one) | floor 0 | 0.55 | 0.55 m | the hall's water plane spans u -15..15 (`deep_halls.gd:346`) and so takes in both side rooms (u ±6.8..15, `deep_halls.gd:149-150`). Comment at `:372` names only the west chapel as drowned |
| **Six of the seven caves' pools** float | floor 0 (flat slab) | a 10 x 10 m sheet at **0.35**, edges 3 m from any wall | water held up by nothing | `caves.gd:262` (pool u -5..5, v 12..22 inside a chamber u -8..8, v 9.8..25); the floor slabs are flat (`caves.gd:195-200`); the cave sculpt models no basin (no pool/basin/water in `tools/blender/wonder_caves.py`). The translucent, two-sided water (`wonder_kit.gd:879-889`) shows the floor running on under its open edge |
| **Every doorway between dungeon rooms with water**: the sheet stops at the wall's face and hangs 0.45-0.7 m over the dry 0.8 m doorway floor | floor 0 | 0.45-0.7 | water edge in mid-air | rooms are 0.8 m apart (`deep_halls.gd:147-151`, `caves.gd:29`); planes stop at v 30/30.8 (`deep_halls.gd:346-347`), v 9/9.8 and 25/25.8 (`caves.gd:286-288`), v 8.8 and 30 (`deep_halls.gd:236`) |
| The Sky Chain's foot | bottom tread **-0.992** | the Hollow Fen's -0.9 | 0.09 m | treads `top = y0 + rise*(1-k)`, k 1..16 (`sky_chain.gd:385-388`); geo y0 2.183, rise 0.2117, foot_steps 16 (`art/models/wonders/sky_chain_chain.json`); ground there -1.2..-1.3 (`tools/blender/wonder_sky_chain.py:75-95`, rows z -128..-122, x 54..60); `WATER_Y -0.9` (`realm_land.gd:43`). The comment says it is deliberate ("solid treads down into the pond's floor"), and a stair stepping into a pond is fine, but it is the same look |
| In a flood (+0.38 m, the shader rise): fen causeways | WATER_Y + 0.28 = -0.62 | -0.52 | 0.10 m | `realm_land.gd:401` |
| In a flood: the Sorrow's ford stones | wl + 0.35 | wl + 0.38 | 0.03 m | `waterworks.gd:224-226` |
| In a flood: the Drowned Tower's causeway stones | about LAKE_Y + 0.37 | LAKE_Y + 0.38 | ~0.01 m | stone lump centre 0.12, 0.5 tall (`tools/blender/landmark_drowned_tower.py:498`), origin at LAKE_Y (`drowned_tower.gd:76`) |

Checked and clear: the Sorrow's plank bridges (deck >= water + 0.45, `waterworks.gd:192`), docks (water + 0.6,
`waterworks.gd:79`), the Well of Echoes' landing (WELL_POOL_Y + 1.0, `realm_pois_south_marches.gd:800`), the caves'
pool stepping stones in caves 0-2 and 4-6 (top 0.45 over 0.35 water, `caves.gd:263-264`), Reedholm's footbridge (water +
1.3, `reach_towns.gd:411-412,480`) and boardwalks (>= -0.9 + 1.0, `reach_towns.gd:446`), and the fen secret's floor (-0.5
over -0.9, `site_fen.gd:182`).

Fixes for the class (each S unless marked): cave 3 water 0.5 -> 0.3 (`caves.gd:286-288`), so stones and island stand
0.1 m proud; cistern water 0.7 -> 0.3 (`deep_halls.gd:236`); the Nave crypt's end room 0.45 -> 0.3 (`deep_halls.gd:347`)
and its hall plane cut to u -15..6 so the vestry is dry, or say in the comment that the vestry is flooded too. Floating pools
(M): sink a basin in the middle chamber's floor slab (`caves.gd _floors`: lay the slab round the pool rect, floor inside at
-0.45, a 0.1 m lip) and put the water at -0.1. Doorways (S-M): in `DungeonKit.water()`, lay a sill (trim) across every
doorway its rect edge meets, up to y + 0.05, with a step where that is over 0.45. Floods (S): cap `cover_water_rise` to
0.25, or give designed-dry crossings 0.45 m of freeboard. Add a probe for the class: `tour_probe.gd` already walks
OssKit/WorldLanes flights. Extend it to every `WK.water_plane` and the `stairs()` treads under it, and to the dungeon kit's
`blk` floors/steps against `water_y`.

## 3. Findings, most severe first

### MAP-1 (major) A black "pool" fills the Counting Stair from step 8 of flight 5 down
Player: walking down to the Bone Abbot, the stair runs into still black water halfway down the fifth flight. Evidence,
why it matters and the fix: section 2. It is on the main story path (`quest_db.gd:36-39`), at the last approach to a boss,
in the game's best-built place. Size S.

### MAP-2 (major) Dungeon water is drawn over walkways and floats on flat floors (caves, deep halls)
Player: in the Drowned Cave every stepping stone and the "dry island" chest are under water. The cistern's plank walk starts
and ends under water. The crypt's reliquary dais is awash. In six caves a pane of water hangs 35 cm over the floor with
open edges, and at doorways the water ends in mid-air. Evidence and fix: section 2's table. Why: it is in every
underground complex (4 deep halls + 7 caves, `deep_halls.gd:27-35`, `caves.gd:7-13`), the places exploration sends the
player to for its biggest chests. Size S (levels) + M (basins, sills).

### MAP-3 (major) Way-posts point down every way but never say where it goes
Player: at a junction a post has 1-4 blank arms. They show which ways leave, which is visible anyway, but never the
destination. Evidence: `signposts.gd:1-8,70-80`: arms are `fingerpost_arm.glb` meshes with no label and no interactable,
and no other file reads `Signposts.posts` for text (`grep signpost`: only `realm_wayfinding.gd:22,57`). The ironic
contrast: the *decorative* broken signpost waymark does say where it points (`realm_waymarks.gd:348-352`,
`waymark_texts.gd:42`, "points on toward %s"). Why: the map audit's complaint was "the road signs are black boards with
nothing on them" (map_audit.md, Player). F20 added posts but not words. Pillar 3 says the world teaches; a junction is
where it must. Fix (S-M): each arm gets the name of the way's destination: the region or the place at the way's far end
(`RealmLayout.region_at` on its last vertex, or the named site within 30 m). Either carve it as a short label decal on the
arm (one MultiMesh of glyph cards per cell, faded at 25 m), or make the post an `Interactable` that reads "Fallowmere,
south / the Kings' Barrows, west".

### MAP-4 (major) The default minimap shows every unopened chest within 45 m and every foe within 40 m
Player: hidden finds, cave chests and the hermit caches show up as gold squares on the HUD before they are seen. Foes
show as red dots in the dark. Evidence: `ui/minimap.gd:14,41,264-267` (`CHEST_NEAR 45`, every node in group
`loot_chest`); every LootChest joins that group (`loot_chest.gd:23,51`). Tracking defaults are all on, chests and foes
included (`ui/hud_prefs.gd:25`). Why: it undoes the exploration design. The 32 hidden finds are "at the end of a three-clue
trail" (`world_landmarks.md` row "Hidden finds"; `hidden_finds.gd:20`), and the minimap walks you past the clues. It also
fights Pillar 1 (the dark is the clock): the dark hides nothing the HUD can see. Fix (S): default `chests` and `foes`
tracking off (`hud_prefs.gd:25`). Never mark a chest whose `secret`/hidden meta is set. Keep the setting for players who
want it.

### MAP-5 (major, design) The map is filled by quota, which is the open-world checklist the pillars rule out
Evidence: the generators each guarantee "something in view". Wayside: any stretch of way with nothing within 30 m gets a
place; milestones every ~115 m; open ground filled to 44 m (`docs/world_density.md` "Where they stand",
`realm_wayside.gd`). Waymarks: every 70-135 m of every way with no pull (`realm_waymarks.gd:31-38,155-185`; about 7.8 km
of ways, from the base polylines). Then the wonders: 32 hidden finds (`hidden_finds.gd:20`), 16 hermit caches, 7 caves and
4 deep halls in tonight's build (`/tmp/audit/run_r1.log:182,192-201`), 6 climb towers + 6 cut stairs and 10 Wardens'
towers (`world_landmarks.md`, map_audit.md). (The gap-filling explore sites, up to 40, are **off by default**:
`explore_sites.gd:86-89` builds them only with `--explore`, "until the sites are Blender-built". `docs/world_aaa/exploration.md`
and `realm.gd:27` do not say so, and the doc's 120 m gap is `GAP := 90.0` in code, `explore_sites.gd:34`.) Rewards are the
same three currencies almost everywhere: across world chest tables, "grave_ash" appears 125 times, "relic_fragment" 78,
"grave_iron" 64, "ember_shard" 12, "ash_bloom" 9 (grep of loot dicts in core/world, core/life/secrets, world).
`docs/PILLARS.md:21` says the Realm is "a path through one night, not a checklist", and Pillar 4 says "small and finished
beats big and promised". The map audit's creative director already called it "a theme park of boxes" (map_audit.md
"Creative director"). Why it matters for the map: when something every 70-135 m glows and pays the same, nothing is a
landmark, and wayfinding falls back on the HUD (MAP-4). Fix (L, a decision): set a budget per region (one hero place, one
secret, one fight), thin the waymarks and wayside in regions that already have theirs (`-- --no-waymarks`, `-- --no-density`
exist for an A/B), and give each region's hero place a reward of its own. Keep `explore` off until that budget exists.

### MAP-6 (minor) In the Bone Abbot's hall the game names three different places
Player: stepping into the Pit Hall, the discovery plate says "The Waiting Field", the minimap dial says "The Southern
Downs", and the Area card says "OSSUARY". Evidence: `realm_discovery.gd:108-109` and `ui/codex.gd:331-332` move any point
in `OSSUARY_HALL` to `(-8, 168)` "a point in its region". Since the 24 Nov spread, the Ossuary region is
`Rect2(-107, 206, 114, 43)` (x -107..7, z 206..249, `realm_layout.gd:262`), and (-8, 168) is 38 m outside it, inside the
Waiting Field (`Rect2(-66, 130.5, 129, 87)`, `realm_layout.gd:286`). The old frozen rect `Rect2(-70, 147, 114, 43)`
(`land_q/layout_q.gd:102`) did contain it. The minimap calls `RealmLayout.region_at` with no remap (`ui/minimap.gd:319`).
The hall's centre is world (-31, 285) (`OssFrame.w(C)`), in the downs' rect (`realm_layout.gd:320`). `tiers.gd:110` also
reads the downs' tier there. Fix (S): remap to a point read from the region itself, e.g.
`(REGIONS ossuary).rect.get_center()`, in both files, and have the minimap use the same `RealmLayout.in_ossuary` check
(`realm_layout.gd:573`).

### MAP-7 (minor) The north-east "valley" route still leads to the Ossuary's old back door
Player: the side objective "Kindle the valley's four braziers" (`quest_db.gd:12,49`) sends you down `fen_descent` from
the Barrow Field fire to the fen fire. Walking there, a discovery banner announces "The Fen Door: the Abbot's back stair"
(`realm_discovery.gd:41`), but no door exists. The Abbot is about 390 m south. Evidence: `realm_bosses.gd:20` ("the
Ossuary's fen door was above it until the Ossuary moved; the fire stays"); `realm_layout.gd:485` (fen_descent "the
Ossuary no longer waits at its end"); the Barrow Field's lore still sells it ("the lantern road down into the fen starts
here", `realm_layout.gd:259`); `oss_deep.gd:20` still calls the cage "the shortcut from the fen door to the depths". Why:
a named entrance with nothing behind it is the most frustrating loose end a map can have, and it sits on a quest route.
Fix (S): delete the `fen_door` subzone or rename it to what is there. Rewrite the Barrow Field line and the oss_deep
comment. Better (M): give the fen descent a destination of its own (e.g. move one of the four deep halls' candidates to the
fen's foot).

### MAP-8 (minor) The Charnel Abbey is the brightest building in the south and a sealed box
Player: about 30 lit lancets, a lit belfry and lucarnes, "the tallest lit thing in the south" (`ossuary_redesign.md` C1-C2),
seen from the downs road 5.5 m away (`oss_abbey.gd:15`). Nobody can go in: "a closed shell: no door opens on the bank"
(`oss_abbey.gd:13`, `ossuary_redesign.md` "Closed shell"). Its "charnel door" on the east gable is drawn but does not
open. Why: Pillar 2 ("nothing glows for free"). The lit glass is unshaded (`oss_glow`), always on, and nobody is placed
inside to have lit it. A church that big is the strongest pull on the map and pays nothing. Fix (M): either light the
lancets only after the Bone Abbot falls (the Count's cold flame "moves into the new tower's lantern", same doc; make the
light the reward), or open the charnel door onto a short nave that leads down to the pit's chapel as the return route.

### MAP-9 (minor) Flood weather pushes water over walkways designed to stay dry
See section 2's last three rows and the Ossuary note: the shader rise (`surface_cover.gdshaderinc:652-661`) ignores
`cover_sheltered` and every designed freeboard under 0.38 m. Fix in section 2. S.

### MAP-10 (minor) The Lanternless Moor is still a 46.5 m strip
The map audit's level designer: "The Lanternless Moor ('open high heath, long sight lines') is a wooded strip under the East
March Wall" (map_audit.md "Level designer"). It got no F-row and no fix. The rect is still `Rect2(186.0, -115.5, 46.5, 159.0)`
(`realm_layout.gd:280`) while its purpose still promises long sight lines (`:281`). Fix (M): widen it east into the fen's
dry edge, or rename and re-purpose it as a moor-edge wood.

### MAP-11 (minor) The Falling Mountain's hermit camp is a fire and a floating page
`falling_mountain.gd:100-104` places `hermit_camp`; `landmark_kit.gd:27-29` skips it because the glb does not exist
(`art/models/landmarks/` has no hermit_camp.glb, and no Blender script makes one: grep of tools/ finds nothing). The fire
stands (`k.fire`); the page "weighted with a stone" is set 0.55 m above the camp's ground (`falling_mountain.gd:104`) on a
model that is not there. New evidence against PROBLEMS.md:485: that line says falling_mountain.glb and moonbridge.glb are
"not authored yet". Both now exist (as do moonbridge_ring.glb and the _far meshes, all dated 29 Nov); only hermit_camp is
missing. Fix: model it, or seat the page on a RockKit boulder (S).

### MAP-12 (polish) bellfall_way starts 9.5 m off nave_track
`realm_reaches.gd:128` says "Junctions sit exactly on another way's vertex", but bellfall_way starts at (438, 127.5)
(`:140`), 9.49 m from nave_track's vertex (447, 124.5) (`:136`). That leaves an 8 m strip of unworn ground between the two
ways, and no way-post: signposts need a way end within 2.2 m of another way (`signposts.gd:16,33-37`). Fix: start it at
(447, 124.5). S.

### MAP-13 (polish) Hearthward's blob is dead data, 280 m from Hearthward
`realm_layout.gd:246` gives the "hearth" circle a blob at (-233.5, -148.5). `place_weight` and `region_weight` read blobs
only for rect regions (`realm_layout.gd:813-824,839-846`), so it names nothing. `ground_map.gd:64-66` still merges it
into Hearthward's box, which grows the box to x -256..54 and makes the ground map test every cell in it against Hearthward
for nothing. Fix: delete the blob. S.

### MAP-14 (polish) Thorn Henge's name stops 28 m into its own 49.6 m boss floor
The henge region is a circle r 32 (`realm_layout.gd:254`); `_circle_w` is 1.0 to 0.8 r = 25.6 m and 0 at 44.8 m
(`realm_layout.gd:828-831`). The raid floor is r 49.6 (`realm_layout.gd:222`), inside the Thornwood rect, whose weight is
1.0 there (`realm_layout.gd:252`). Past ~28 m from the centre the Thornwood wins, so the outer ring of the arena, and the
gate where you enter, are named "The Thornwood". Fix: r 32 -> 52 (the 1.6x growth missed it). S.

### MAP-15 (polish) The Pit Hall's "oculus" is capped with a dark slab
`oss_hall.gd:36-37` (VAULT_TOP -8.6, OCULUS_R 5.1) and `:667` lays a 10.2 m "dark" box 1.6 m over the ring. An oculus that
lets in no light, 20+ m underground, is an architectural promise the place can't keep. Fix: light the slab as a grave-light
lantern well (the hall's own palette, `oss_hall.gd:56-57`), or close the vault and drop the ring. S.

### MAP-16 (polish) Stale numbers in contracts and docs
* `realm_layout.gd:14` `BOUNDS := Rect2(-555, -241.5, 1110, 822)` is commented "x -370..370, z -150..398", and AGENTS.md
  ("the Realm doubled again to 740 x 548 m") and this audit's brief say the same. Since the 24 Nov spread
  (`realm_layout.gd:18-24`, SPREAD 1.5) it is **1110 x 822 m**.
* `realm_layout.gd:205-206`: OSSUARY "x -63..45, y -33..23, z 146..192" and OSSUARY_HALL "x -39..51 ... z 181..271". The
  AABBs are x -100..8, z 205..251 and x -75.8..13.8, z 240.2..329.8.
* `realm_layout.gd:476` "gates at x +-145".
* PROBLEMS.md:485 (landmark models, MAP-11).
Fix: correct the comments; AGENTS.md's headline numbers. S.

## 3b. Line-level findings (from reading the slice's files in full)

### MAP-17 (major) The Pit Hall's falling floor still uses the pre-1.6x radii: grave slabs and dust fall from the safe disc
`oss_hall.gd` grew 1.6x on 18 Nov (INNER_R 16, FLOOR_R 29.6, `:35-36`), but three numbers inside the sector code are the old
hall's (inner 10, floor 18.5, middle 14.25):
* `:813` `var radii := [INNER_R, 13.0, 16.0, FLOOR_R]` is now 16 -> 13 -> 16 -> 29.6. Each sector lays a floor band at
  r 13..16 twice (once wound backwards) on top of the inner disc, which never falls (`floor_under`, `:140-149`; the inner
  disc's own fan `:320-329`). The inner disc's flag annulus stops at r 15 (`:340`). So r 15..16 is bare floor laid twice,
  coplanar (a z-fight ring), and the r 13..16 band belongs to the sector node, so it drops with the sector.
* `:839-846` the three numbered grave slabs per sector sit at r 14.2 and 15.1, **inside the safe inner disc**, but they are
  built into the sector's node. In phase III they sink with the falling sector through floor that stays.
* `:857` the collapse's dust burst and its grind/stagger sounds are at r 14.2, also on the safe disc. The falling stone is
  r 16..29.6 (its middle is 22.8: the deep's lights at `:1049` already use 22.4).
* `:860` the danger telegraph paints a wedge from the hall's centre (`radius FLOOR_R` from WC, no inner radius), so the
  safe disc is painted as danger too.
Player: in "The Floor Remembers", the inner ring is where you are meant to stand. It is the part that shows slabs sinking,
dust rising and a red paint. Fix (S): radii `[INNER_R, 20.5, 25.0, FLOOR_R]`; slabs at `gr := 20.6 + (1.4 if g == 1 else 0.0)`;
`mid` at r `(INNER_R + FLOOR_R) * 0.5`; give `SpellFx.danger` an inner radius of INNER_R (or paint the wedge from r 16).

### MAP-18 (minor) The Counting Stair's slit "looks into the hall" at a wall with no opening
`oss_hall.gd:10-11,278-282` cut a slit with a bone grille in the shaft's east wall at the fifth landing ("the hall is 14 m
below it: look, do not leap"). The hall's wall gets the matching opening only if one 24-gon side passes
`angle < 11.25 deg and 0.5 < tg < length - 0.5` (`:519-522`). 11.25 deg is half a side of the old **16**-gon. The hall now
has `SIDES := 24` (`:38`), and the glimpse point (local 37.0, -95.4) is at hall angle 202.06 deg, within 0.44 deg of the
corner between sides 13 and 14. Recomputed: side 13 gives tg 9.81 on a 9.54 m side, side 14 gives tg -0.89, so **neither
side gets the opening**. The glimpse is also 41.0 m from the hall's centre, 4.75 m outside the wall (WALL_R 36.25 to the
wall's middle), with nothing modelled between. And the slit's sill (-17.575) is under the PoolFace (MAP-1). Fix (S): move
`GLIMPSE_Z` so the slit faces a side's middle (e.g. hall angle 195: GLIMPSE_Z about -90.5), and run a 0.6 m stone "squint"
passage between the shaft and the wall. Or drop the slit and the header's promise.

### MAP-19 (minor) The Ossuary's "pool glint" light can't reach the pool
`ossuary.gd:723` `BridgeUnder` is a cold light "the pool's cold glint under the bridge" at local y HALL_Y - 4 = 8.6, range
12 m. It lights down to y -3.4; the pool's face is at -15.96 (`ossuary.gd:776`), 24.6 m below. It is a blue fill on the
bridge's underside, not a glint on the water. Fix: at y -14 with range 6, or delete it. S.

### MAP-20 (minor) The Pit Hall is drawn whenever you stand anywhere in the lower Ossuary, not "only in the crypt"
Header: "THE PIT HALL (PitHall, drawn only while you are in the crypt)" (`oss_hall.gd:16`). The gate is `lq.x > 2 and
lq.x < BOX.end.x + 2 and -128 < lq.z < -20 and lq.y < 11` (`:1190`). That includes the niche gallery (y 8.4, z -67..-51) and
the whole charnel pit (y 4.2): the hall (513 draws in tonight's build log, `/tmp/audit/run_r1.log:24`) is on while the
player fights the gallery camps, 36 m above it. Fix: gate on `lq.y < PIT_Y - 1.0` or on the stair shaft's box plus BOX. S.
(For the performance auditors: the cost is not measured here.)

### MAP-21 (polish) Stale or wrong comments and strings in the Ossuary files
| Where | Says | Code says |
| --- | --- | --- |
| `oss_hall.gd:3` | hall reserve "local x 26..82 ... z -124..-68" | BOX x 30.2..119.8, z -124.8..-35.2 (`:31`) |
| `oss_hall.gd:10` | shaft "(x 29.4..36.6, z -97.2..-87.6)" | walls x 29.2..36.4, z -97.2..-82.2 (`:69-79`) |
| `oss_hall.gd:15-20` | "a 16-sided charnel rotunda, 45 m wall to wall", "inner disc (r 10) and eight sectors (r 10..18.5)" | SIDES 24, WALL_R 36 (72 m), INNER_R 16, FLOOR_R 29.6 (`:33-38`) |
| `oss_hall.gd:491,631` | "a corner of the 16-gon", "sixteen ribs" | 24 |
| `oss_hall.gd:1144` | "the hall is 30 m under the fen" | it is under the Southern Downs (RealmLayout.OSSUARY_HALL, `realm_layout.gd:206`) |
| `oss_hall.gd:1117` | player text "the dead push you back up: the plate steps" | unclear English on screen; e.g. "The dead push you back onto the stone." |
| `oss_hall.gd:2`, `ossuary.gd:22` | `docs/r34/raid_crypt.md`, `docs//raid_crypt.md` | no such file (and a double slash) |
| `ossuary.gd:3` | `docs/ZONE_PLAN.md` | no such file |
| `ossuary.gd:29` `LAVA_Y`; `:391` "piers into the lava"; `:413` "the chasm side"; `:479` "arcade over the chasm"; `:590-605` "down into the lava", "a 7 m drop over lava", "the lava edge" | lava/chasm | a still pool in a quarry since the 14 Nov move (`oss_frame.gd:1-11`) |
| `ossuary.gd:430` | bell tower "the landmark you see from the sanctuary" | the Abbey's 48 m tower is the landmark now (`ossuary_redesign.md` C1); the stub is not seen from Hearthward |
| `ossuary.gd:31,637-640` | "spitter plinths" | no spitters spawn in the pit any more (`ossuary.gd:779-781`): two 1.6 m blocks dressed with candles for a removed fight |
| `ossuary.gd:623` | "keep the entry, chapel and lift lanes clear" | the lift gap was closed (`:602-603`); the third gap is the Count door |
| `oss_deep.gd:20` | "the shortcut from the fen door to the depths" | no fen door (MAP-7) |
| `realm_wayfinding.gd:434` | Watchtower "on the rift's south shoulder" | the rift moved 464 m east (Endgame.O2) |

### MAP-22 (polish) Compass: code, comments and the doc disagree
* `compass_feed.gd:13` "tasker ... (Standard 90 m, Full 160 m)", but RULES say 135 / 240 (`:33`). `docs/r39/compass.md`'s
  table still gives the pre-spread ranges (fire 170/220, danger 70/140/200, beacons 110/300/380) against `:30-35`.
* `compass_feed.gd:11-12` promises a fire mark when "the wanderer's own state asks for a rest"; only Gloom and wounds are read
  (`:69-76`).
* `compass_feed.gd:8-16` orders the kinds goal, danger, fire, tasker, mark, beacon. The strip ranks the player's own marks
  **second**, above danger (`compass.gd:111`), so a self-placed mark hides a boss arena's red wedge in a merge
  (`compass_feed.gd:144-157` drops the weaker kind).
* `compass_feed.gd:40` takes `eye` and never uses it. `compass.gd:163` passes a literal 17.0 instead of `Feed.MERGE_PX`.
  `compass_feed.gd:114` finds the player's marks by node-name prefix "WayMark".
* `compass.gd:2,228` cite `docs/enshrouded/art.md` and `docs/CRITIQUE_r38.md`: neither exists.
Good: the feed itself is the most pillar-true UI in the slice. The goal always shows, a fire only when one is wanted, and
everything fades with range.

### MAP-23 (polish) The Journal's map draws every way from the start and no region's blobs
`ui/codex_map.gd:105-110` draws all `RealmLayout.PATHS` at full weight whether or not the region is known, while regions
are "lit once walked" (`:85-103`). The page shows the roads to every unvisited place on the first night. Regions are drawn
as their rect/circle only (`:93-103`), so the Ossuary's Lych Way and Bearers' Yard blobs (`realm_layout.gd:262`) and the
Siege Lines' south blob are missing. `:91` checks `biome == "ash"` and `id == "rift"` (the first is redundant). Fix: draw a
way at full weight only when one of its ends' regions is known (faint otherwise); draw blobs as circles. S.
Also: the game has three maps with three conventions: the minimap (`ui/minimap.gd`, rotating, foes and chests), the
world map (`ui/world_map.gd`, parchment, fog of war, fast travel) and the Journal's map (`ui/codex_map.gd`, north-up,
lit regions, all roads). Two full-screen maps of one valley is one too many.

### MAP-24 (polish) Contracts point at docs that do not exist
`realm_layout.gd:3` "THE CONTRACT ... docs/REALM_PLAN.md" and `:244,360` "docs/r34/layout.md": neither file exists.

### MAP-25 (minor) The best-lit road in the north-east leads to the dead end of MAP-7
`realm_wayfinding.gd:29-33`: `fen_descent` is one of the ten lantern roads (a lantern every 26 m). It is the only lit way
in the fen, and it ends at the fen fire, where the Ossuary's back door used to be (MAP-7). Its header still calls the
lantern roads "the three spokes (west_way, east_way, fen_descent)" (`:4-5`), and `:33` says "26 m on all nine", but the
list has ten ids. Fix with MAP-7: give the descent a destination, or move its lanterns to a way that leads somewhere
(e.g. `necropolis_way`, the story's road to the Ossuary, `quest_db.gd:36`, which has none). S.

### MAP-26 (minor) Waystones name a place but not the direction
`realm_waymarks.gd:280-292`: a waystone says "AHEAD-PLACE, N paces on. Behind: OTHER, M paces". "Ahead" is the region
centre nearest to the way's *last authored vertex* (`:282`), "behind" the one nearest its first (`:283`). Neither is tied to
the face the player reads, and `Road.face` turns the stone to the road, not along it (`:276`). A player walking a way
against its authored order is told the place behind him is "on". N is the arc length left on *this way* (`:284-285`), not
the distance to the place, and a way's end can be far from the place named. The `sign` waymark has the same rule
(`:350-352`). Fix (S): carve the two names on the stone's two faces (the face toward the way's end gets "ahead"), and
measure to the place itself (`(ahead[1] - at).length()`).

### MAP-27 (minor) A hermit cache's floor is buried in the hillside (tonight's build)
The tour auditor's run tonight (`/tmp/audit/run_r1.log:257`, built with `--realm-modules=land,lore,wonders,flora`) logs:
`TERRAIN_SETTLE floors left in the hillside (ground over 45 cm above): { "wonder_hermit_3": 14 }`: 14 floor samples of
hermit cache 3 sit more than 45 cm under the terrain. The same log shows 16 hermit caches placed (`:182`; the map audit
counted 7) and all 7 caves built (`:194-201`; F5 said 5 of 7). The Drowned Cave (MAP-2) stands at (260.9, 384.5), floor
-8.7. Fix: let `hermit_caches.gd` reject a candidate whose floor the settle cannot meet, or stamp its floor as a site.
Not seen in a still.

### MAP-28 (polish) Smaller line-level items
* `oss_lift.gd:63,124-128`: the counterweight's 0.7 m stone (x bottom-2.1..-1.4, z -1.05..-0.35) and the west guide rail
  (x -1.52..-1.38, z -1.02..-0.88) overlap, so the weight rides through the rail for the whole travel.
  `oss_lift.gd:16` calls `bottom` "(world)", but the lift is built in the Ossuary's local frame (`:9`, `:87`). `:217,228`
  `_world` parameters are never read; the node names "CageSkinUnused", "GuidesSkinUnused", "WeightSkinUnused"
  (`:113,138,149`) are for meshes that are drawn.
* `world/main.gd:19` streams the Ossuary with `load_r 800, unload_r 900` from (-51, 226). The farthest corner of BOUNDS is
  765 m away, so the area is never unloaded anywhere in the Realm; the streamer does nothing for it.
* `area_streamer.gd:5` "an area under the hub (the Ember Rift)": stale.
* `realm_wayfinding.gd:2` cites `docs/critique/r30/world_builder.md` (missing). `:9-10,331` "two broken gates (x +-100)": the
  road now ends at x ±549 (`realm_layout.gd:486`). `:264-266` edge runs labelled "south: the road plain", "west: the
  Thornwood", "east: the fen": since the Far Reaches those edges are the Arches/Southwood, the Greyfell..Reedmere, and
  Lastlight..Cairns. `:434,443` the watchtower "on the rift's south shoulder", "looks over ... the rift": the rift is 464 m
  east.
* `realm_layout.gd:339-340` "crosses the road once at Weirford (z~64)", "the weir at z 60": spread values are z 86.5 and
  80.5 (`:342`). `:352-355` "the gates, x +-155": the gates are at x -253 and 232.5 (`:357`). `:562-563` "raid floor (RAIDS
  'henge', r 31)": r is 49.6 (`:222`). `:633-639,735-737,748-754` empty sections under live headers ("# --- the Well of
  Echoes ---" over nothing), left by the move of the shapes to land_q.
* `realm_discovery.gd:309-312` `_spot(id)` rebuilds `_all_spots()` (duplicating every SUBZONES dict) and is called from
  `subzone_for` on every tick; cheap but needless.
* `oss_abbey.gd:4` says the tower is 46 m; `ossuary_redesign.md` says 48 m. `:190` tower collision stops 30 m up.
* `explore_sites.gd:7` says a destination is "any registered site 8 m or wider"; the code takes 20 m (`:165,191`).
* `ossuary.gd:331,333` call OssKit's private `_ramp_faces`; `oss_hall.gd:623` `- radial * -0.48` (a double negative for
  +0.48).

## 4. Region by region

From code (purpose = `"purpose"` or `"lore"` in `realm_layout.gd:244-330`, `realm_reaches.gd:20-57`,
`landmark_sites.gd:51-57`; content = its SLOTS, ways and fires, `realm_layout.gd:363-472`) and the map audit. "Seen" means
seen in the map audit's stills, not by me: I ran nothing.

| Region | Purpose (short) | Makes sense? | Content (code) | Verdict |
| --- | --- | --- | --- | --- |
| Hearthward | the last kindled village, spawn | yes | Keg, well (`core/world/realm/lore/hearthward.gd:65-67`), square, spawn fire | the anchor; dead blob (MAP-13) |
| The Pilgrims' Road | the road the pilgrims walked | yes, x -549..549, both ends buried by a rockfall (`realm_wayfinding.gd:333-363`) | waystones, milestones, 2 camps | the spine; good |
| Chapel of the First Kindling | where the first fire was lit | yes | chapel_lane, ruin | fine |
| The Thornwood / Thorn Henge | the Thornwarden's wood and ring | yes | henge raid floor r 49.6 on its hill | henge name stops at 28 m (MAP-14); floor bare by design (map_audit F12) |
| The Glimmer Glade | shrine to the lost | yes since F7 | Shrine of the Lost, Shrine fire | small, fine |
| The Hollow Fen + Barrow Field | drowned graves; "the lantern road down into the fen" | **no longer**: the descent led to the Ossuary's back door | fen_descent with lanterns, Landing and Threshold fires | vestigial route (MAP-7, MAP-25) |
| The Ashen Rift / Summit | the endgame, far north-east | yes since 16 Nov | crossing, summit raid, Lastlight postern | fine (not my slice's depth) |
| The Ossuary | the necropolis's charnel house, bone pit, Counting Stair, Abbot's hall | yes: the best-reasoned place in the game | Landing, bridge, 3 tiers, chapel, Lower Count, Counting Stair, Pit Hall, Abbey, Lantern of the Dead, 3 camps | MAP-1, 6, 8, 15, 17-21 |
| The Crowns | the mountain wall, north edge | yes | crowns_west/east tracks | fine |
| The Saints' Quarry | terraced pit, stone for the Stair | yes | fire, crane, 2 camps | fine |
| The Rooted Holds | heather clearing, earth-houses | yes since F2 moved the wall | hall-mound, earth-houses, camp, fire | fine |
| The Founder's Pits | casting pits under the rim | yes | furnace, pits, 2 camps, fire | fine |
| The Lanternless Moor | "open high heath ... long sight lines" | **no**: a 46.5 m strip | tor, shrine, 2 camps, fire | MAP-10 |
| The Cinder Orchard | burned rows, press-house | yes | press-house, event ground, 2 camps, fire | fine |
| The Waiting Field | the pilgrims' ranks facing the mountain | yes | mausoleum, ranks, 2 camps, gate fire | names the Abbot's hall (MAP-6) |
| Corvin's Mere | drowned water-meadow | yes | half-sunk chapel, landing, 2 camps, fire | fine |
| Weirford | living outpost at the crossing | yes: mill on the weir, bridge, inn (furnished since F15) | inn, mill, smithy, stables, fire | good (one of the map audit's "genuinely good" places) |
| The Sorrow's Banks | wooded river valley | yes | ford fire, drowned shrine, 2 camps | fine |
| The Empty Plinth | the Hierarch's feet | yes | plinth, camp, fire; the Falling Mountain inside it | fine |
| The Siege Lines | rings round the fallen Hierarch | yes | skull arena, hand, tower, trebuchets, 2 camps | the richest slot list (4 POIs, `realm_layout.gd:379-386`) |
| Stillwater + the Drowned Tower | a cold lake under a bluff; a drowned tower | doubtful: two tower landmarks 41 m apart on one lake (Spire (363,-7.5), ISLE (322,-2), `realm_layout.gd:348`, `landmark_sites.gd:41`) | Spire, tower, boat-house, camp, fire | samey: the lake carries two towers |
| The Anchorholds | cells in the cliff, the Anchoress | yes | terrace raid, camp, fire | fine |
| Saltmarket / The White Pans | salt hamlet; salt flats | yes | hamlet, salt-works, Salt Ship (moved, F4), crystal crust | fine |
| The Southern Downs | chalk downs | yes | shepherds' hut, 2 camps, the Abbey on its north edge | thin; the Abbey is its landmark and is sealed (MAP-8) |
| The Grandmother Oak | hollow oak, stair inside | yes | oak, fire | fine |
| The Well of Echoes | sinkhole, ledge path, pool, cave | yes | ledge path, landing at pool + 1.0 (`realm_pois_south_marches.gd:800`), fire | fine |
| The Greyfell | the Broken Keep's fell | yes | keep, fell_track to its stair | fine |
| The Lanternwood | fungus-lit wood, the last milestone | yes | wisps, caps, fire | fine |
| The Kings' Barrows | barrow ridge, the open King's Barrow | yes | barrows, the Undercroft deep hall | fine |
| The Reedmere / Reedholm | stilt town on the meres | yes: decks hung from the water line (`reach_towns.gd:405-415`) | town, footbridge, landing | fine |
| Fallowmere | farming hamlet | yes | barn, farmhouse, fields | fine |
| The Long Arches | aqueduct over a dry valley | yes | castellum, Castellum Cisterns (MAP-2) | the cistern's walk is under water; the map audit's "good" list names the Long Arches from the south |
| The Southwood | dark wood, witch's hollow | yes | witch's cellar deep hall, caves | fine |
| The Bellfall | the eighth bell's crater | yes | crater, bellfall_way (MAP-12) | fine |
| Lastlight | walled waystation, the shut East Gate | yes | inn, lamp tower, postern to the endgame | fine (unlit from afar until F14) |
| The Drowned Nave | cathedral flooded to the knee | yes | nave, the Nave's Crypt (MAP-2) | crypt dais awash |
| The Thousand Cairns | heath of cairns, Cairn Tower | yes | tower, cairns | fine |
| The Falling Mountain | the Sorrow's birth, ledge cave, hermit | yes | fall, cave chest, fire; no hermit camp model (MAP-11) | loose end |
| The Moonbridge | a crest arch with a stone ring | yes | ring, stair | fine (model now exists) |

Empty or samey: the Moor (a strip), the Southern Downs (a wide heath whose landmark is a sealed church), Stillwater (two
towers), and the Fen + Barrow Field (a lit route to nothing). Repetition across regions (identical towers, caches, camps) is
the map audit's F28 and not repeated here.

## 5. What is good

* **The Ossuary's route spine** (`ossuary_redesign.md` "The route spine"; `ossuary.gd:8-22`). Each tier frames the next
  door, every door carries a pair of way lanterns (`ossuary.gd:653-658`), and the Counting Stair carves the flight count on
  every landing's wall (`oss_hall.gd:243-251`: strokes, the fifth across). That is Pillar 3 done right: the place counts
  for you.
* **OssFrame** (`oss_frame.gd`): one transform that lets a whole dungeon move without one coordinate being rewritten.
  The relocation is why the Ossuary survived three moves.
* **The way network mostly holds.** Of 39 ways, every end but one meets another way within 2.2 m or stops at its place
  (my check over `realm_layout.gd:480-522` and `realm_reaches.gd:129-141`); the one is MAP-12.
* **The compass feed** (`compass_feed.gd`): the goal always, a fire only when one is wanted, everything else fading. The
  most pillar-true piece of UI in this slice.
* **Waterworks freeboard** (`waterworks.gd:79,192`) and **Reedholm's decks hung from the water line**
  (`reach_towns.gd:405-415`): water-level-aware building done right, the model for MAP-2's fixes.
* **The map audit's discipline** (`docs/r39/map_audit.md`): 4,685 frames, a measuring probe, every finding with a commit.
  This audit leans on it.

## 6. Not checked

* Nothing was run or seen. The PoolFace in the shaft is from code and arithmetic; the tour auditor's
  `zz/audit/tour_probe.gd` prints `PROBE STAIR ... treads under the PoolFace` and will confirm or refute it. No probe
  output existed in /tmp/audit when this was written.
* How often a night's rain lifts the cover's water channel over 0.55 in the Ossuary pit, on the fen causeways, at the
  fords and at the Drowned Tower (MAP-9): the mechanism is read, the weather's numbers are not.
* The Drowned Tower's causeway stone heights are from the Blender script's numbers (`landmark_drowned_tower.py:498`),
  not from the exported glb.
* Whether the Realm's FenWater strip in lane A (x 29.8..30.0) is hidden by a tread at every z: it depends on the built
  grid `_h`, which I recomputed from `OssFrame.pit_shape`, not read from a cache.
* The four way samples still wet in PROBLEMS.md:633 ("10 wet" -> "4 wet") are not named there; not located.
* Reedholm's landing (`RH_Landing`, deck at max(-0.9, under - 0.3) + 0.6) against the Sorrow's local reach level.
* The road's east end beyond Lastlight's shut East Gate (x 524..549): reachable or not.
* `realm_wayside.gd`, `hidden_finds.gd`, `hermit_caches.gd`, `climbs.gd` and the minimap/world-map draw code: read only for
  the constants quoted.
* Whether `GDScript.get("EXTRA")` (`realm_discovery.gd:289`) returns the constant in Godot 4.7.

## 7. Coverage table

"Full" = every line read. The Ossuary and the wayfinding/discovery/compass files are the slice's core and were read
line by line. Big generators named in the brief were read where they bear on the map. Another agent should sweep the
"no" rows.

| File | Lines | Read in full | Verdict |
| --- | --- | --- | --- |
| world/areas/ossuary/ossuary.gd | 1073 | yes | the PoolFace over the stair (MAP-1); stale lava/chasm comments; a light that can't reach the pool |
| world/areas/ossuary/oss_hall.gd | 1200 | yes | 1.6x leftovers: sector radii, slabs, dust, telegraph (MAP-17); slit misses the wall (MAP-18); gate too wide (MAP-20) |
| world/areas/ossuary/oss_frame.gd | 111 | yes | sound; the pit and pool constants behind MAP-1 |
| world/areas/ossuary/oss_pool.gd | 11 | yes | fine |
| world/areas/ossuary/oss_world.gd | 79 | yes | fine (thin wrappers) |
| world/areas/ossuary/oss_hall_safety.gd | 42 | yes | fine |
| world/areas/ossuary/oss_lift.gd | 234 | yes | counterweight through its rail; "(world)" comment wrong (MAP-28) |
| world/areas/ossuary/oss_abbey.gd | 320 | yes | builds well; the design is a sealed lit box (MAP-8) |
| world/areas/ossuary/oss_kit.gd | 997 | no (stairs, box, foundation: 243-260, 521-566) | stairs/box semantics as used above |
| world/areas/ossuary/oss_deep.gd | 1310 | no (header, pool window lines) | stale "fen door" comment `:20` |
| world/areas/ossuary/oss_bone_meshes.gd | 112 | no | - |
| core/world/realm/realm_layout.gd | 951 | yes (path rows 483-522 seen cut at 200 chars) | contract mostly sound; stale comments, dead blob, empty sections, missing docs |
| core/world/realm/realm_reaches.gd | 368 | no (regions 20-57, ways 127-154) | bellfall_way off its junction (MAP-12) |
| core/world/realm/land_q/layout_q.gd | 989 | no (water_level_at 779-796, river 700-760, region 84-140) | the pit's water level (MAP-1) |
| core/world/realm/realm_discovery.gd | 335 | yes | Abbot's hall remap (MAP-6); Fen Door (MAP-7) |
| core/world/realm/signposts.gd | 191 | yes | posts placed well, say nothing (MAP-3) |
| core/world/realm/realm_waymarks.gd | 473 | yes | waystones with no direction (MAP-26); quota placement (MAP-5) |
| core/world/realm/realm_wayfinding.gd | 525 | yes | lantern road to nowhere (MAP-25); stale comments (MAP-28) |
| core/world/realm/explore/explore_sites.gd | 779 | no (1-260) | off by default; header contradicts code (MAP-5, MAP-28) |
| core/world/realm/explore/explore_texts.gd | 83 | no | - |
| core/world/realm/landmarks/landmark_sites.gd | 191 | no (anchors, regions) | - |
| core/world/realm/landmarks/drowned_tower.gd | 131 | no (75-120) | causeway at LAKE_Y (MAP-9) |
| core/world/realm/landmarks/falling_mountain.gd | 107 | no (81-107) | hermit camp missing (MAP-11) |
| core/world/realm/landmarks/landmark_kit.gd | 250 | no (15-40) | - |
| core/world/realm/realm_land.gd | 999 | no (constants, 380-405, 820-920) | the pool sheet; causeway freeboard (MAP-9) |
| core/world/realm/wonders/r39/caves.gd | 322 | no (1-40, 195-200, 250-295) | Drowned Cave under water; floating pools (MAP-2) |
| core/world/realm/wonders/r39/deep_halls.gd | 394 | no (1-80, 146-176, 225-262, 330-390) | cistern walk and crypt dais under water (MAP-2) |
| core/world/realm/wonders/r39/dungeon_kit.gd | 460 | no (15-60, 320-360) | water planes with no sill (MAP-2) |
| core/world/realm/wonders/r39/waterworks.gd | 234 | no (55-111, 140-233) | good freeboard |
| core/world/realm/wonders/r39/wonder_kit.gd | 951 | no (30-60, 651-660, 776-890) | water material |
| core/world/realm/wonders/sky_chain.gd | 680 | no (100-115, 375-400) | foot tread under the fen (section 2) |
| core/world/realm/reach_towns.gd | 613 | no (400-500) | good |
| core/world/area.gd | 95 | yes | fine |
| core/world/area_streamer.gd | 128 | yes | stale comment; Ossuary never unloads (MAP-28) |
| core/world/interiors.gd | 333 | no (1-120) | fine as far as read |
| core/world/interiors/room_dresser.gd, room_props.gd, room_sets.gd | 323, 148, 239 | no | - |
| core/world/lava.gd | 60 | yes | the kill box's 1.2 m lift (section 2) |
| core/world/metrics.gd | 29 | yes | fine |
| core/world/realm/ground_map.gd | 211 | no (40-100) | merges the dead blob (MAP-13) |
| ui/compass.gd | 266 | yes | rank order, magic 17, dead doc refs (MAP-22) |
| ui/compass_feed.gd | 157 | yes | good; stale comments (MAP-22) |
| ui/codex_map.gd | 188 | yes | all roads shown, no blobs (MAP-23) |
| ui/minimap.gd | 806 | no (1-41, 264-267, 319, 383-400) | chests and foes on by default (MAP-4) |
| ui/world_map.gd | 997 | no (1-60) | - |
| ui/hud_prefs.gd | 153 | no (1-60) | defaults (MAP-4) |
| core/world/realm/loot_chest.gd | 169 | no (1-60) | group join (MAP-4) |
| core/weather/surface_cover.gdshaderinc | 709 | no (100-140, 645-682) | flood rise ignores shelter (MAP-9) |
| world/realm/realm_water.gdshaderinc | 477 | no (255-290) | vertex rise (MAP-9) |

