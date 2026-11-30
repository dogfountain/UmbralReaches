# Fix 06: the world's layout and the map (fixer log, 30 Nov 2026)

Implements /home/claude/audit_reports/06_world_map.md within the world fixer's files. Nothing was run in Godot (another
agent runs the game from this tree). Every height below is recomputed in Python from the constants in the code after the
fix. `tools/lint.sh` before: pass (calls=528 has_method=231 private_get=38 round_comments=851).

Status: DONE in my files (30 Nov, resumed after the first fixer was stopped; see "Resumed" at the end).

## Findings

### The Bone Abbot stair water bug / MAP-1 (major): DONE
- `world/areas/ossuary/ossuary.gd` `_pool()`: the PoolFace is now one mesh of quads laid round the Counting Stair's shaft
  (`pool_rects()`: the footprint minus the shaft and its walls, from OssHall's own `SX0 - SHAFT_T`, `ZN_OUT - SHAFT_T`,
  `ZS_OUT + SHAFT_T`), built by `_rect_sheet()`; new consts `POOL_GROW` 7.0, `POOL_FACE_UP` 0.04; `pool_footprint()`.
- `_count_cut()`: after the terrain punch, `punch_terrain(root, OssFrame.wrect(pool_footprint()), [], "FenWater")` takes the
  Realm's open-water triangles out under the whole footprint (the 0.2 m strip in lane A and the flood rise through the face
  both go). `punch_terrain()` got a `mesh_name` parameter (default "Terrain"; the body half runs only for the terrain).
  Its print line now reports the water triangles taken.
- Recomputed (python, /tmp/fix06/stair.py, constants from oss_hall.gd/oss_frame.gd/metrics.gd/oss_kit.gd, tread tops
  including OssKit.FLOOR_LIFT 0.022): RISE 4.525, 17 treads a flight (riser 0.266, tread 0.529); landings 4.200, -0.325,
  -4.850, -9.375, -13.900, -18.425, -22.950, -27.475, -32.000. Face y -15.96. OLD face x -5.0..37.6, z -123..-8: 192 tread/landing
  samples (3 across each tread) under it; flight 5 step 7 down -15.741 (+0.219 dry), step 8 down -16.007 (0.047 under:
  the step Luke saw), worst 16.0 m (the foot). NEW planes: A x -5.0..29.2 z -123..-8; B x 29.2..37.6 z -123..-97.2;
  C x 29.2..37.6 z -82.2..-8: 0 samples under any plane. FenWater rect removed (world): x -103..12, z 205..247.6.
- `zz/audit/tour_probe.gd`: `_pool_face()`/`_under_face()` now read `Ossuary.pool_rects()` (the probe hard-coded the old
  single plane and would have kept reporting the stair wet). Not run (brief).

### MAP-2 (major) dungeon water over walkways / held by nothing: DONE (caves, deep halls)
Re-verified in code first: all as the audit said, plus three more found while there (below).
- `core/world/realm/wonders/r39/caves.gd`
  - Drowned Cave (cave 3): water 0.5 -> `DROWNED_Y` 0.3 in all three chambers. Each chamber's sheet now runs to the middle
    of the doorways (v 9.4, 25.4: continuous water, the sculpt's rock closes the doorway sides) and the first one from two
    treads up the stair (`drowned_edge(rise, run)`, steps counted as DungeonKit.stair counts them, `WK.RISER` 0.22): the old
    sheets stopped at each chamber's edge and hung 0.5 m over the dry doorway floors and the stair's foot. Header "knee-deep"
    -> "shin-deep". (Resumed fixer, 30 Nov: the first pass counted the steps with a 0.4 m riser, which put the sheet's edge
    1.78-1.83 treads back, over the second tread from the foot (top 0.218-0.220, 0.08 under the water): fixed with
    `drowned_edge`; the edge now meets the third tread's riser, top 0.436-0.440, 0.14 over the water.)
  - The six other caves: the pool is sunk. `_floors(d, i)` lays the middle chamber's slab as four strips round `pool_rect(i)`,
    a basin floor at `POOL_FLOOR` -0.38 and a kerb (0.3 wide, top `POOL_LIP` 0.05, 2 cm over the basin edge, foot at -0.15 so it
    shares no face with the slab side or the water). Water at `POOL_Y` -0.1 over exactly the pool rect (edges inside the kerb).
    Five stepping stones across it, -0.38..0.05 (flush with the kerb), same rng calls as before (the dressing after them
    keeps its place).
  - `pool_rect(i)` keeps each pool off that cave's own dressing, which the old 10 x 10 m sheet covered: cave 1's camp (u 4.5;
    it stood under 0.35 m of water), cave 2's rubble (u -6), cave 4's two fire pits (u +-4: both were in the old pool), cave 5's
    fire (u -3: in the old pool). Cave 5's 60 skulls and cave 6's 18 fungus shelves were scattered over the old pool too:
    `_off_pool()` moves a spot inside the pool+kerb into the dry strips beside it without a new rng draw.
- `core/world/realm/wonders/r39/deep_halls.gd`
  - Castellum Cisterns: water 0.7 -> `CISTERN_Y` 0.3; sills (0.35) at its four doorways, the front one carried on to the first
    board (v 9.44).
  - Nave's Crypt: hall sheet u -15..15 -> u -15..6 (`NAVE_Y` 0.55: the hall and the drowned west chapel; the vestry and its
    chest `nc_vestry` were under 0.55 m and are dry now); end room 0.45 -> `NAVE_END_Y` 0.3. Sills: antechamber door 0.6
    with 0.3 steps both sides, vestry door 0.6 + 0.3 steps, end-room door 0.6 with a 0.3 step (hall side) and 0.36 (end side),
    hidden-room door 0.35.
  - New `_sill()` / `_sill_box()` (DungeonKit.water() is not mine: the sills are laid at the call sites instead).
  - Also found and fixed: (a) `_rooms()` left rooms open on the dark under the hill: room() lays a front wall only with
    "front", so both side rooms had no front wall at all (9 x 4.6 m, v 11.2..12), the hall's front corners (u +-4.8..6.8,
    v 8..8.8) and the strip over the antechamber's ceiling (y 5.3..hall_h), the end room's front corners (u +-6.8..7.8) and the
    hidden room's front (v 33.2..34) had no wall. Closed with wall_u / bays runs. Not seen in a still: from the code only.
    (b) The Nave's sunken altar: its body was laid at y 0.9..1.6 over a 0..0.4 step, floating 0.5 m: now 0.4..1.6.
    (c) Assets audit item (deep_halls.gd:378-379): the four kneelers stood in one spot (`d.p(-11.0, 0.25, 13.5 + 0.0)` x4): now
    a row before the altar, u -12.2, -11.4, -10.6, -9.8 at v 14.4, a slight fan of yaw.
- Recomputed (python, /tmp/fix06/dungeon.py):
  - Cave 3: stones and island top 0.40 vs water 0.30: +0.10. Stair (recomputed from OssKit.stairs as DungeonKit.stair calls it,
    rises 9..40 m, runs 20..40 m): last tread 0.000 and the one before it 0.218..0.220 in the water (a stair into a pool, which
    the audit accepts), the third 0.436..0.440 (+0.14): the sheet starts at that tread's riser.
  - Cave pools: basin -0.38, water -0.10 (0.28 deep), kerb 0.05, stones 0.05 (0.15 over the water). Rises: basin->kerb 0.43,
    basin->stone 0.43, basin->floor 0.38, floor->kerb 0.05 (STEP_MAX 0.45). Pools (u, v): cave 0/6 -4..4 x 13..22; cave 1
    -4..0.5; cave 2 -2.5..4; cave 4 -2.6..2.6; cave 5 -1..4. Clearances: cave 1 camp nearest piece u 1.1 vs kerb 0.8; cave 2
    rubble -3.1 vs -2.8; cave 4 fires |u| 3.1 vs 2.9; cave 5 fire -2.3 vs -1.3; the sculpt's pillars |u| >= 4.7 and
    stalagmites |u| >= 4.95 (tools/blender/wonder_caves.py) vs the widest kerb 4.3.
  - Cisterns: boards 0/10 0.40 (+0.10; were -0.30), 1/9 0.68 (+0.38; were -0.02), 2..8 0.95 (+0.65); sills 0.35 (+0.05).
  - Nave: hall 0.55; end room 0.30; daises 0.40 (+0.10; were -0.05); hall sills 0.60 (+0.05) with 0.30 steps (0.25 under on
    the hall side); end-side step 0.36 (+0.06); hidden sill 0.35 (+0.05). Every rise <= 0.36.

### MAP-17 (major) the Pit Hall's falling floor on pre-1.6x numbers: DONE (`world/areas/ossuary/oss_hall.gd`)
Verified: radii [16, 13, 16, 29.6], slabs at r 14.2/15.1, dust/grind at r 14.2, the wedge painted from the centre.
- `_sector()`: bands `[INNER_R, 20.8, 25.6, FLOOR_R]` (the old 13 and 16 x1.6): no band over the inner disc, no reversed
  quad, no r 15..16 z-fight. Grave slabs at `SECTOR_MID - 0.7` / `+ 0.7` (22.1, 23.5; new const `SECTOR_MID` 22.8 =
  (INNER_R + FLOOR_R) / 2): on the stone that falls.
- `collapse()`: dust, grind and stagger at r `SECTOR_MID` (22.8, was 14.2 on the safe disc); the danger wedge gets
  `"holes": [[WC, INNER_R]]` (SpellFx.danger's own ring hole, inner_m): the safe disc is no longer painted.
- Recomputed: inner disc r <= 16 never falls (`floor_under`); sector stone r 16..29.6; slabs 22.1/23.5 inside it.

### MAP-18 (minor) the stair's slit faces a wall corner: DONE (as a niche; the view needs the shell re-exported)
Verified: glimpse (37.0, -95.4) at hall angle 202.06 deg, 0.44 deg from the corner between sides 13 and 14 (sides centred
15k deg, corners at 15k +- 7.5); neither side passes the 11.25 deg test, and tools/blender/ossuary_pit_hall.py applies the same
test, so the modelled wall (ossuary_pit_hall.glb, the visible one: the kit's walls are `Bays.quiet`) has no opening either.
The audit's "GLIMPSE_Z about -90.5" does not work: the fifth landing is z -96.6..-94.2, so a slit there spans z -95.95..-94.85,
hall angles 201.3..202.8 deg (the corner); at -90.5 it would sit 3 m over flight 6, off the landing.
- `_squint_niche()`: behind the slit's grille a grilled charnel niche (floor = the sill carried back, cheeks, roof, a dark back,
  two shelves of three skulls, two candles; its own rng so the hall's dressing keeps its sequence). The never-firing hall-side
  opening test is removed; the header no longer promises a view.
- Needs (asset owner, Blender): if the view into the hall is wanted, cut an oblique squint through the shell
  (ossuary_pit_hall.py + re-export) and a passage; the niche can then be opened.

### MAP-15 (polish) the oculus capped with a dark slab: DONE
The cap is the shell's daub (ossuary_pit_hall.py:309; the kit's box at oss_hall.gd `_vault` is quiet and draws nothing).
`_oculus_well()`: a faint grave-light disc just under the cap (emission GRAVE x0.45, under the glow threshold) and one cold
lamp "OculusLamp" (GRAVE, 1.4, r 8) in the throat. Both under `hall` (hidden with it; UNDER_LAYER via `_underground`).

### MAP-19 (minor) BridgeUnder can't reach the pool: DONE (`ossuary.gd _lights`)
Was local y 8.6, range 12 (lit down to -3.4; the face is at -15.96). Now (8, POOL_Y + 2.0 = -14.0, -34), range 6: the
glint is on the water under the bridge.

### MAP-20 (minor) the Pit Hall drawn from the whole lower Ossuary: DONE (`oss_hall.gd _physics_process`)
Gate was `2 < x < BOX.end.x + 2, -128 < z < -20, y < 11` (the gallery at y 8.4 and the pit at 4.2 included). Now
`HALL_SEEN` (BOX grown 2 m: x 28.2..121.8, y -40..-4, z -126.8..-33.2) or `SHAFT_SEEN` (the shaft and its walls grown 2 m,
x 27.2..38.4, z -99.2..-80.2, y -34..3.2: from a metre under the pit's floor down). Draw cost not measured (no run).

### MAP-9 (minor) / the flood class: fen causeways, ford stones, the Drowned Tower's stones: DONE (cap)
`world/realm/realm_water.gdshaderinc` `vertex()`: the flood rise is `min(cover_water_rise(wpos), FLOOD_RISE_MAX)`, new
`const float FLOOD_RISE_MAX = 0.2` (water-surface placement: mine per the visuals owner's note; the cover's own function in
core/weather/surface_cover.gdshaderinc is untouched, so every other reader of the cover is unchanged; nothing in GDScript
mirrors the rise: grep of core for the rise found no CPU copy).
Recomputed freeboards (still water -> full flood): fen causeways WATER_Y + 0.28 (`realm_land.gd:401`, -0.62 over -0.9):
+0.28 -> +0.08 (was -0.10 at the 0.38 rise); ford stones top wl + 0.35 (box centre wl + 0.1, 0.5 tall,
`waterworks.gd:236`): +0.15 (was -0.03); the Drowned Tower's stones (lump centre 0.12, 0.5 tall; collision top 0.35,
`tools/blender/landmark_drowned_tower.py:497-500`, origin LAKE_Y): +0.15..0.17 (was -0.03..-0.01). Plank bridges (wl + 0.45)
and docks (wl + 0.6) +0.25 / +0.4. The Ossuary pit: no Realm water under the PoolFace any more (MAP-1), so nothing rises there.
Raising the causeways instead (realm_land.gd) would move the land's heights and rebuild every land and placement cache: not done.

### MAP-4 (major) the minimap gives away hidden finds and unopened chests, and foes in the dark: DONE in `ui/minimap.gd`
Verified: `CHEST_NEAR` 45 over every `loot_chest`, `ENEMY_NEAR` 40, both tracked by default (`ui/hud_prefs.gd:26`).
- A chest is marked only once seen: within `CHEST_SPOT` 9 m with a clear ray (Layers.WORLD) from the wanderer's eyes
  (+1.6) to its lid (+0.5) (`_in_sight`); then it stays marked within 45 m until opened (`_seen_chests`, by instance id, for
  the session). Hidden finds, cave and hall chests no longer show through rock or before their clue trail is walked.
- Foes: `ENEMY_NEAR` 40 -> 18 m (earshot).
- Needs (owner of ui/hud_prefs.gd): default `track.chests` and `track.foes` off (the audit's fix; not my file).

### UI-30 (HUD audit) every fire drawn twice; "Fires & bells" hid only the copy: DONE in `ui/minimap.gd`
Verified: braziers are in Groups.BRAZIER (drawn as fire/ash by `_rescan`) and are `map_marker` kind "travel"
(`core/world/brazier.gd:47-49`), drawn again as an arch; `HudPrefs.tracks("fire")` matched no group, so only the arch hid.
Now `_scan_markers` skips map_markers in Groups.BRAZIER; fire/ash marks answer `tracks("travel")`; the fire's name
(`map_label`) rides on its flame mark and is placed with the other names. The bells (reach_state.gd "A rung bell") stay
"travel" markers. ui_r33_test's plain "travel" marker is not a brazier: still collected.

### MAP-6 (minor) three names in the Abbot's hall: minimap part DONE
`ui/minimap.gd _scan_place`: anywhere `RealmLayout.in_ossuary(_you)` the dial names RealmLayout's "ossuary" region
(`_ossuary_region()`), as realm_discovery.gd's `ossuary_point()` (already there, story owner's file) does for the plate.
Needs (owner of ui/codex.gd): the Journal still remaps the hall to a point (the audit: `codex.gd:331-332`, (-8, 168), in the
Waiting Field); use realm_discovery's `ossuary_point()`.

### UI-27 (HUD audit) + MAP-22 (polish) the compass: DONE in `ui/compass_feed.gd`, `ui/compass.gd`
Verified wounds count up (player.gd:65-66, player_vitals.gd:195: 0 whole .. 120 hollowed).
- `compass_feed.gd gather()`: `wounds > wm * FIRE_NEED_WOUNDS` (was `<`: the Standard strip always showed the nearest fire).
- Header: tasker ranges 135 / 240 (RULES), fire's "own state asks for a rest" (never read) dropped, Full's idle fire 60 m.
- `compass.gd _rank`: goal 0, danger 1, fire 2, tasker 3, mark 4, beacon 5 (was mark 1: a self-placed mark folded a boss
  arena's red wedge into itself). `Feed.fold(shown, Feed.MERGE_PX)` (was a literal 17.0). Dead doc references removed
  (docs/enshrouded/art.md, docs/CRITIQUE_r38.md).
- `gather()`'s unused `eye` is `_eye` (signature kept: compass.gd is the one caller). The wanderer's marks: group
  `way_mark` if present, else the "WayMark" name prefix. Needs (story owner, core/story/wayfarer.gd): add WayMark nodes to
  group `way_mark` so the name match can go. Needs (docs): docs/r39/compass.md's range table predates the 24 Nov spread.

### MAP-21 / MAP-28 (Ossuary files' stale comments and small items): DONE
- `ossuary.gd`: dead doc refs (docs/ZONE_PLAN.md, docs//raid_crypt.md) gone; `LAVA_Y` -> `BED_Y` (only this file used it);
  lava/chasm comments now say the pool/bed; the bell tower is the gate hall's belfry (the Abbey's tower is the landmark);
  "spitter plinths" -> the bearers' candle plinths (geometry kept: hide/skip one node, never a class); "lift lanes" -> the
  Count door lane; `k._ramp_faces` -> the kit's new public `col_box` (OssKit's `_ramp_faces` renamed `col_box`, its two
  stair calls too; `oss_kit.gd`).
- `oss_hall.gd`: header (BOX x 30.2..119.8, z -124.8..-35.2; walls x 29.2..36.4, z -97.2..-82.2; 24-sided, 72 m, inner r 16,
  sectors 16..29.6; no doc ref), "16-gon"/"sixteen ribs" -> 24, "30 m under the fen" -> under the Southern Downs, the
  on-screen push-back text "The dead push you back onto the stone.", `- radial * -0.48` -> `+ radial * 0.48`.
- `oss_deep.gd:20` "the shortcut from the fen door to the depths" -> between the gallery and the depths.
- `oss_lift.gd`: the counterweight hangs at `WEIGHT_OFF` (-2.1, 0) from the deck's centre (was (-1.75, -0.7): its stone,
  x -2.1..-1.4, z -1.05..-0.35, rode through the north-west rail x -1.52..-1.38, z -1.02..-0.88). Recomputed: stone x
  -2.45..-1.75, z -0.35..0.35; rails x -1.52..-1.38 at z +-0.88..1.02: clear by 0.23 m in x and 0.53 in z. The pulley beam
  is carried to x -2.4 so the chain hangs from it. `bottom` is "(local: the Ossuary's frame)"; the unused `_world`
  parameters removed; "*SkinUnused" kept and explained (commit() makes a body only from solids; these kits lay none).
- `oss_abbey.gd`: "46 m" -> 48 m (Data.TOWER.top); the 30 m tower collision explained (no walk reaches higher).
- Size ratchet: the pool face's helpers moved to `oss_pool.gd` (OssPool: `footprint()`, `face_rects()`, `face_mesh()`,
  GROW, FACE_UP); `Ossuary.pool_rects()` kept as a one-line delegate because zz/audit/tour_probe.gd (rewritten by its
  auditor after my first edit) reads that name by reflection.

### MAP-3 (major) way-posts never say where a way goes: DONE (`core/world/realm/signposts.gd`, new `signpost_read.gd`)
Verified: arms are bare `fingerpost_arm.glb` meshes; nothing reads `Signposts.posts` for text.
- Each direction a post's arm points down now carries the way it is (`ways`, built beside `dirs`; `_closest()` split out of
  `_along()`; `_add_dir()` returns whether it added, so merged junctions keep the two in step).
- `_dest()`: walks the way from the junction outward in 8 m steps (`NAME_STEP`); the first `RealmLayout.region_at` region that
  is not the junction's own names the arm; paces to it (x1.3, the waystones' pace); the region at the way's end too when it
  is another again. A leading "The " is dropped on the board.
- `_carve()`: the name in Cinzel capitals on both faces of the board (fingerpost_arm.glb's board x 0.07..0.93, y +-0.085,
  z +-0.022: read from the glb's accessor bounds), the back one turned so it reads from behind; shaded (lit by the night's own
  light only), outlined dark, sized to fit 0.76 m and a 0.09 m cap height, drawn within 22 m (`NAME_VIS`), no shadow.
- `signpost_read.gd` (Interactable): "Read the way-post" -> a toast, one line an arm: "Fallowmere, south, about 400 paces; the
  way runs on to ...". The build prints `SIGNPOSTS n posts, m arms named`.
- Not checked: how many arms find no other region (they stay blank and unlisted); the names' look in the night.

### Systems fixer's needs in my files: DONE
- `core/world/realm/loot_chest.gd open()`: grave ash pays `ItemDB.scaled_ash(n, "chest")` (0.5 of the table, at least 1);
  the dead `GEAR_SRC` and its `roll_drop` fallback removed (gear_runtime.gd:194 has `roll_chest`, reading LootDB.CHEST_SRC).
  The tests that open chests check only "ash went up" (world_poi_test, places_r34_test, wayside_test): still true.
- `ui/world_map_travel.gd`: `REACH := Kindling.FIRE_REACH` (5 m; was its own 9.0).
- Not mine, not done (theirs listed for "World fixer"): `core/world/fire_flight.gd:128` (CAM-29) and
  `core/world/world_events.gd:249` are in core/world but not in my file set (core/world/area*.gd, interiors*, realm/**).

### UI-28 (HUD audit) the world map's readback and mipmaps on the main thread: DONE (`ui/world_map.gd _assemble`)
Verified: `_readback()` ran `get_image()` and `generate_mipmaps()` for both 3276 x 2444 sheets in one frame when the bake
finished (in play, the bake starts once the Realm is done). Now: paper read back, a frame, ink read back; both mipmapped in
one WorkerThreadPool task (`_mips`, waited for in `_exit_tree`); each ImageTexture made on its own frame; `_baked` only after.
The viewport helper moved to `world_map_util.gd sheet_viewport()` (world_map.gd must stay under 1000 lines: 998).

### MAP-26 (minor) waystones name a place but not the direction: DONE (`core/world/realm/realm_waymarks.gd`)
Waystones: each place as `_bearing()`: "FALLOWMERE, south-east, about 420 paces" (the wind from the stone, `_wind()`; the
straight distance to the place x1.3, snapped to 10), for the way's far place and its near one: no "on" / "behind", which
depended on the way's authored order. The broken signpost ("sign") names its place with its wind too. `_build`'s now-unused
`s` / `total` are `_s` / `_total`. (Carving the two names on the stone's two faces, the audit's other half: not done, the
reading is the stone's only text.)

### MAP-7 (minor) / MAP-25 (minor) the fen descent's dead end and the lantern roads: DONE in my files
The story owner renamed the subzone (realm_discovery.gd: "The Sinking Ground"). Mine: `realm_layout.gd` Barrow Field lore
("the lantern road starts here, down to the fen's fire and the Sinking Ground") and the fen_descent comment;
`realm_bosses.gd:20` Threshold comment; `oss_deep.gd:20` (above). `realm_wayfinding.gd`: `necropolis_way` (the story's road
from Hearthward to the Waiting Field and the Ossuary: 145 m, ~6 lanterns at 26 m) added to LANTERN_PATHS; the header no
longer says "three spokes" or "all nine"; fen_descent keeps its lanterns (it ends at a fire, a named place and the Lay
Brothers' Stair's foot now).

### MAP-12 (polish) bellfall_way starts 9.5 m off nave_track: DONE (`realm_reaches.gd:145`)
First vertex (438, 127.5) -> (447, 124.5), nave_track's turn (python: old gap 9.49 m; new first segment 15.3 m). Nothing else
referenced the old point (grep).

### MAP-13 (polish) Hearthward's dead blob: DONE (`realm_layout.gd` REGIONS hearth)
Verified: `place_weight` / `region_weight` read blobs only for rect regions; the blob only grew the boxes of realm_land.gd
`_region_boxes`, realm_flora.gd `_wreach` and ground_map.gd. Removed; those three read `r.get("blobs", [])`, nothing else.

### MAP-14 (polish) Thorn Henge's name stops 28 m into its 49.6 m floor: DONE (`realm_layout.gd`)
Python on `_circle_w` / `place_score`: with r 32 the henge's weight is 1.0 to 25.6 m and it must beat the Thornwood's 1.0
(both oldforest, tier 1; the bonus is 0.01 x (1 - area/60000)), so the name held to ~26 m. The audit's r 52 holds it only to
~42 m (0.8 r = 41.6). Added `"name_r": 64.0` (0.8 x 64 = 51.2 m: the whole raid floor and its gate), read by `place_weight`
for circles only; "r" (biome weights, the land) unchanged, so no land or flora moves. Readers of place_weight checked:
realm_wayside (the henge is in its SKIP list), realm_discovery (story), codex, quest_runner (a henge step accepts the wider
ring: consistent with the name).

### MAP-10 (minor) the Lanternless Moor is a 46.5 m strip: PART (the purpose said honestly)
Verified: rect x 186..232.5 between the Hollow Fen (x <= 165) and the East March Wall (232.5); east of it is the wall, so
"widen it east" is not possible. The "purpose" now says what it is (a heath strip whose long sight lines are the tor's, over
the fen). Widening it west to the fen's edge (x 165) changes biome weights there and so the land's heights: not done blind.
Needs (Luke / story owner): rename it as a moor-edge, or decide the widening with a look in the game.

### MAP-16 / MAP-24 / MAP-28 (realm_layout, realm_wayfinding, area_streamer): DONE
- `realm_layout.gd`: BOUNDS comment (x -555..555, z -241.5..580.5, 1110 x 822 m); OSSUARY / OSSUARY_HALL comments
  (x -100..8, y -33.4..22.6, z 205..251; x -75.8..13.8, y -45.4..-13.4, z 240.2..329.8); Weirford z~86.5 and the weir z 80.5;
  the March gates x -253 and 232.5; the road's ends x -549 and 549; the henge raid floor r 49.6; dead doc refs
  (docs/REALM_PLAN.md, docs/r34/layout.md x2) gone; the empty "Well of Echoes" section and the blank runs removed (951 -> 937).
- `realm_wayfinding.gd`: dead doc ref; the road's ends (x +-549); the three edge runs name their regions now (south: Reedmere,
  Fallowmere, the Long Arches, the Southwood, the Cairns; west: Greyfell, Lanternwood, Kings' Barrows, Reedmere; east:
  Lastlight, Bellfall, the Nave, the Cairns: from the region rects in realm_reaches.gd); the watchtower no longer "on the
  rift's south shoulder" / "looks over the rift".
- `core/world/area_streamer.gd`: the `y_max` comment no longer names "the Ember Rift" (no area uses it now).
- `world/main.gd:19` (the Ossuary never unloads): its comment says that is deliberate ("loaded at boot from anywhere, never
  unloaded", frame pacing 16 Nov); not my file, no change.
- Needs (docs owner): AGENTS.md's headline "740 x 548 m" is 1110 x 822 m since 24 Nov; PROBLEMS.md:485 (falling_mountain.glb
  and moonbridge.glb exist; only hermit_camp.glb is missing).

### MAP-6 / MAP-7 names (story owner's message): DONE in my files
- The minimap (above) and the world map's "You" note (`ui/world_map.gd _collect`: "ossuary" when
  `RealmLayout.in_ossuary(player)`) name the Abbot's hall "The Ossuary" (RealmLayout REGIONS / LoreDB.place_name).
- No "Fen Door" in my files now (grep of core/world, world, ui outside realm_discovery.gd and core/life, core/story).

### UI fixer's needs in my files: DONE
- `ui/compass.gd`: the followed step goes to the feed only when `HudPrefs.marks_on_compass()` (Guidance Marks Off: no
  goal mark); the fold count "x2" at `maxi(16, TextDirector.px(12))`.
- `ui/minimap.gd`: marker names at `maxi(16, TextDirector.px(LABEL_PT))`; the range tab, the tier plate and the gear hint at
  `TextDirector.px(14 / 13)` with their tabs and the stack's top following the size (at 100 % every offset is the old one:
  checked by hand, 30/50/58/72/-72/-94); the label bake re-bakes on Text Scale and palette (`refresh` key).
- UI-23: the minimap's foe dots, guard rings and the boss crown (the drawn one; a painted IconArt mark keeps its art) go
  through `Access.telegraph()`.
- UI-33: the world map's unlabelled marks are sentence case (was `capitalize()`: "A Task Is Offered Here"); the sheet's title
  "UMBRAL REACHES" (`world_map_frame.gd:60`, was "THE REALM OF UMBRAL REACHES").
- `core/world/realm/discovery_banner.gd`: a plate bows out / waits while `Cine.scene_up()` (CAM-20).
- Not mine: `core/world/zone.gd` (the UI log says nothing is needed there).

### MAP-5 (major, design) the map filled by quota: placement and variety in my files: DONE (reasons), density kept
Decision followed: placement in my files; reward tables are the systems owner's. Density is NOT cut: the wayside's
"something worth walking to always in view" (Luke, 15 Nov, realm_wayside.gd header) and the waymarks' tempo ("a location
should feel like a distance from another", Luke, 24 Nov) are his asks; the audit's "budget per region, thin them" is his
decision (Needs below). What changed is why each thing stands where it does:
- `realm_waymarks.gd`: a waystone at a way's start and where the way crosses into another region within 45 m (`_border`):
  it names what is ahead (was: the first and every third waymark). `_pick(..., c)` weighs kinds by what is near
  (`_collect_slots`: RealmLayout.SLOTS fires and camps): warning posts x3 within 70 m of a camp, x0.25 elsewhere; graves x1.5
  by camps; lamps x2 within 80 m of a fire, x0.6 elsewhere; a dead camp x0.4 beside a fire; a random waystone x0.3.
- `caves.gd`: each kind on ground that explains it (`SUITS`, tried in order, then anywhere): bat cave crag/heath; drowned
  cave fen; ember cave the Bellfall, then crag; bone den the Kings' Barrows, heath, crag; fungus grotto the Lanternwood, then
  old wood. The build line reports how many had to stand off their ground. The first two keep their fixed spots. Before:
  all seven were the first seven to pass anywhere (tonight's log: the Ember Cave in the Long Arches, the Fungus Grotto in the
  Arches/Southwood edge). Not seen: where they land now (the plan is searched again on the next cold build).
- `signposts.gd` (MAP-3) and `realm_wayfinding.gd` (MAP-25) as above: posts and lanterns now say and lead somewhere.
- Needs (systems owner): the chest tables in my files still pay the three currencies (caves.gd `loot`, deep_halls.gd
  `_end_chest`/`_hidden`, the wayside boxes): give each hero place a reward of its own (the audit's fix).
- Needs (Luke): a budget per region (one hero place, one secret, one fight) and thinning waymarks/wayside where a region has
  its own pull would reverse his 15 Nov and 24 Nov asks: his call. `-- --no-waymarks` / `-- --no-density` give the A/B.
- Not mine: hermit caches, hidden finds (wonders: assets owner), explore sites (systems owner; off by default).

## Resumed (30 Nov, a second fixer after the first was stopped)

Checked first: every file this log lists as changed passes `gdparse` (exit 0), plus the two the stop left unlogged,
`world/areas/ossuary/oss_abbey_door.gd` and `zz/water_walk_test.gd` (both whole: every symbol they use exists, checked by grep).
The stop had cut nothing in half; the one fault found was the Drowned Cave's riser (MAP-2 above, now fixed).

### MAP-8 (minor) the Charnel Abbey, lit and sealed: PART (the door answers; the light is Luke's call)
- `oss_abbey.gd build()`: a `CharnelDoor` Interactable (`oss_abbey_door.gd`, no class_name) at the gable's charnel door (gable foot
  `last`, its outer face z_end; the door is 2.8 x 6.8 m in the middle, tools/blender/oss_abbey.py:326-327), 0.9 m out from the face.
  "Try the charnel door": barred from within; before the Bone Abbot falls the Order's lamps burn and "someone is counting", after
  it (Travel.bosses_slain "bone_abbot", the id boss_arena.gd uses) they burn on "for a count no one keeps". So the lit church
  says why it is lit and why it is shut.
- Not done, Luke's call: the audit's two real fixes reverse his 21 Nov redesign ("the one great lit building in the south",
  oss_abbey.gd header): (a) dark lancets until the Abbot falls, the light as the reward; (b) open the door on a nave down to
  the pit's chapel as the return route (Blender: the shell is closed, oss_abbey.py; a nave and a way down are new level work).

### MAP-11 (minor) the Falling Mountain's hermit camp: Needs (landmarks/** is not mine)
`core/world/realm/landmarks/falling_mountain.gd:100-104`: hermit_camp.glb does not exist (landmark_kit.gd:27-29 skips it), so the
page "weighted with a stone" floats 0.55 m over the camp's ground. Fix (S): set the page on a RockKit boulder (or at ground
+0.05) until the camp is modelled, or model it (tools/blender, the assets owner).

### MAP-23 (polish) the Journal's map: Needs (ui/codex.gd, ui/codex_map.gd are the UI owner's)
The UI fixer took the Journal's Map page out of the character screen (UI-11: one map; `codex.open_book(4)` opens the world map).
The page is still reached in the standalone book (codex.gd:22 TABS "map", :537-549 builds MapView), where no screen exists.
Fix: drop "map" from the standalone book's TABS too (then codex_map.gd is unused), or apply MAP-23 in codex_map.gd (a way at
full weight only when one end's region is known; blobs drawn as circles; :91 drop the redundant `biome == "ash"`).

### MAP-27 (minor) a hermit cache's floor in the hillside: Needs (wonders/r39/hermit_caches.gd is not mine)
Cause (read, not run): `_run()` lays the cache at the mean of `WK.span(c, (7, 7), 0)` (wonder_kit.gd:149-164: the lowest and
highest ground over the 14 x 14 m pad) and rejects no slope, so wherever the ground falls more than 0.9 m across the pad its high
side is over 0.45 m above the floor, which TERRAIN_SETTLE leaves as "a cellar" (terrain_stamp.gd:217 SETTLE_BURIED 0.45, :405).
Fix (S): hermit_caches.gd after the `sp.x == INF` check (:51-53): `if sp.y - sp.x > 0.8: WK.rej(t, "slope"); continue`. The
stored plan re-searches by itself (its key carries SELF).

### MAP-28 leftovers: Needs (not mine)
- `core/world/realm/realm_discovery.gd:309-312` `_spot(id)` rebuilds `_all_spots()` on every `subzone_for` tick: cache it (story owner).
- `core/world/realm/explore/explore_sites.gd:7` says "8 m or wider"; the code takes 20 m (:165, :191): fix the comment (systems owner).
- `world/main.gd:19`: deliberate (above).

### Text Scale on the minimap and compass: the rest (UI-5, the brief)
- `ui/minimap.gd _draw_place`: the place's name `TextDirector.px(19)` (was a fixed 19), its plate `pt + 13` high (32 at 100 %),
  the tier and gear rows under it; at 100 % every offset is the old one. The plate keeps inside the screen's edge
  (`size.x + MARGIN - 8`, as the gear hint does): a long name at 150 % ran past it and past the bake box. `LABELS_PAD` 20 px
  taller (top -132): at 150 % with all three rows the stack's top is at -118 (it was at -108 with only the tier and gear scaled,
  against a box top of -112).
- `ui/compass.gd _draw_distances`: the distance tab `TextDirector.px(DIST_PT)`; it hangs under the strip and grows down.
- Kept fixed, on purpose: the compass's winds (20 px inside a 38 px strip: 30 px at 150 % would not fit the instrument), the
  minimap's "N" (in a 13 px disc on the rim) and the quest "!"/"?" (in 7.5 px discs): glyphs in fixed frames.

### The probe for the class (section 2's last ask): DONE as a world-free test
`zz/water_walk_test.gd/.tscn` (the first fixer's; one check added here for `Caves.drowned_edge`): the Counting Stair against the
pool's face, the caves' basins and the Drowned Cave's stones and stair foot, the deep halls' boards, daises and sills, the flood
cap against the causeways and fords, the way-posts' and waystones' winds. Not run (no Godot here).
Needs (integrator): add `water_walk_test` to tools/fast_tests.txt (it loads no world).

### Needs from others (as of the first resume; the final list is at the end)
- ui/hud_prefs.gd owner: default `track.chests` and `track.foes` off (MAP-4).
- ui/codex.gd owner: the Journal's ossuary remap (`codex.gd:331-332`) -> realm_discovery `ossuary_point()` (MAP-6); MAP-23 above.
- story owner: core/story/wayfarer.gd WayMark nodes into group `way_mark` (MAP-22); realm_discovery `_spot` (MAP-28).
- docs owner: docs/r39/compass.md's range table (post-24 Nov: compass_feed.gd RULES); AGENTS.md "740 x 548 m" -> 1110 x 822 m;
  PROBLEMS.md:485 (only hermit_camp.glb is missing).
- assets owner (Blender): MAP-18's squint through the Pit Hall's shell; MAP-11's hermit camp; MAP-8 (b) if Luke wants a nave.
- wonders owner: MAP-27 (hermit_caches.gd :51-53).
- landmarks owner: MAP-11 (falling_mountain.gd :100-104).
- systems owner: a reward of its own per hero place (MAP-5); explore_sites.gd:7 comment.
- not mine, listed for the world fixer: core/world/fire_flight.gd:128 (CAM-29), core/world/world_events.gd:249.
- Luke's calls: MAP-5's per-region budget (reverses 15 / 24 Nov density asks); MAP-8's dark lancets or an open nave; MAP-10's
  moor (rename, or widen west with a look in the game).

### Tests to run (first resume; the final list is at the end)
water_walk_test (new), world_map_test, ui_r33_test, crypt_r34_test, layout_r34_test, places_r34_test, wayside_test,
world_poi_test, loot_r33_test, nav_test, placement_test, world_r30_test, palette_test, boss_test, interp_audit_test; and the
tour probe (zz/audit/tour_probe.gd: `PROBE STAIR ... CountingStair` should report 0 treads under the PoolFace).
Lint after (30 Nov): pass (calls=491 has_method=208 private_get=37 round_comments=833; nothing in my files).

## Coordinator rounds (30 Nov, after the first resume)

### Compile errors Godot found (gdparse does not): DONE
- `caves.gd _floors` :246-249 `var u0/u1/v0/v1 := float(r[i]) +- d.T` (d untyped: a Variant) -> `var u0: float = ...`.
- "sx": no `sx` in caves.gd. Every `:=` reading another script's constants was given an explicit type anyway: `oss_pool.gd`
  (x0, z0, f, sx, szn, szs, y) and `zz/water_walk_test.gd` (17 of them). Every other `:=` added in my files was checked
  against its right side's declared type (helpers' return types, typed locals); no new member shadows a parent's.

### The tour (audit 12): items in my files
- (6) The probe's 48 floors under water, each verified from the code and the probe's numbers:
  - **cave_0, the Crystal Grotto: FIXED** (`caves.gd`). Its head (-478.2, 531.0) = the fixed spot (-454.2, 531.0) - 24 m along +x
    (the downhill side, into the Reedmere): floor -1.85 (the mouth reserve's lo -3.85 + 2), water -0.5: 1.35 m under. New
    `_dry_head(c, f)` (the head, 6 m beyond it, +-4 m to the sides, `WK.wet`) in `_mouth_dir` (every searched cave) and new
    `_dry_dir` for the two fixed caves: downhill if dry, else uphill, else the other axis (`_cave` turns the yaw); none dry ->
    a build line says so. The plan's key salts caves.gd (wonder_plan.gd:62): the stored search is redone.
  - **Four Reedmere shore places (wayside_310, 536, 830, 832; 0.23-0.29 m): FIXED** (`realm_wayside.gd _spot`): the shore, sunk
    and dry tests used a flat `WATER` -0.9; the meres stand higher (the probe read -0.5 there). Now `Land.water_y_at` at the
    spot (and at each "water ahead" sample); the dead `WATER` const removed. The plan cache keys on core/world/ code.
  - **Lore carriers: FIXED** (`lore/doubled_realm_places.gd _all`): r34_cm_grave (0.49 m), r37w_sr_ford's notice (0.33),
    r37w_sr_boats' page stone (1.35), each with its readable scrap at its foot. Dry candidates (their 3/6/9 m rings included) are
    tried before wet ones (`_wet`: RealmLand.in_water at the centre and four corners 1.3 m out); an already-dry first pick is
    unchanged. `_lamp_post` keeps the plain order (`_all(cands, false)`): Corvin's lamps stand in his mere by design.
  - **By design, kept**: the wayside's "drowned" ruins (every single-foot wayside entry, 0.40-2.54 m: exactly the kind's rule,
    its middle 0.4-3.0 m under, realm_wayside.gd _spot; no other kind may stand with its middle in water); `fen_graves_*` (the
    Drowned Graves, lore/barrows.gd _fen); `r34_cm_lamp_*` (Corvin's lamps); `br_menhir` (a standing stone, 0.14 m at one corner).
  - **Probe artefacts**: `hall_gate_nave_crypt` (1.43 m) and `river_cross_*` are `WK.reserve` boxes, whose "floor" is a bound
    2 m under the mouth / bank (deep_halls.gd:113, waterworks.gd:240): the Nave Crypt's mouth is 0.57 m over its -0.9 water and
    its stair flight was clean. `r37w_sr_ford`'s 4 samples are the notice (fixed above).
  - **New test `zz/floor_water_test.gd/.tscn`** (world build, ~240 s cap): every WorldLanes floor against RealmLand's drawn water;
    flights only where in the open (more than 0.5 m under the land is rock under a lake); exempt: the WK.reserve names, the
    wayside's "drowned" places (by their plan kind), the Drowned Graves, Corvin's lamps, the menhir. Not run.
- (1) **TOUR-3, the pale sheet behind Hearthward: NOT FIXED, cause not found from the code.** Ruled out by reading: the pools are
  made from home's own heights before `Endgame.borrow` (realm_land.gd:116-117), so not the lent ground; no fen weight, kept
  core (moved east with the rift) or designed level (layout_q water_level_at) reaches (-15, -13); dry hollows floor at -0.85,
  over the -0.9 water; the tavern flat (x 8.5..30, z 24..36.4) and spawn flat (-0.02) are not there; no other water mesh,
  PlaneMesh or water_plane is placed near Hearthward. `floor_water_test` now prints the Realm water cells within 120 m of
  Hearthward (count, bounds, levels): "none" would mean the sheet in the still is some other mesh. Needs: a run (that test, or
  the tour's camera for hw_over_a, which is not in the logs) to name it.
- (2) **TOUR-4, the Glade's shrine in a ruin: FIXED** (`lore/glade.gd` C (-36.6, 32.1) -> (-43.0, 30.5)). The ruin is Hearthward's
  burned cottage hw_cobb (lore/hearthward.gd:29, 7 x 5.4 m, yaw 90 deg + 0.15, x1.4 by scale_pilot.gd:204; built before the
  glade, realm_lore.gd:13/16, so the shrine only printed "not clear"). Recomputed as Cottage.build lays it: its south side runs
  (-37.81, 32.97) -> (-29.74, 31.75), 0.7 m from the old ring's middle. New site x -47.2..-38.8, z 26.3..34.7 (the name stones
  reach 3.7 + 0.5 m): 1.0 m clear of the cottage's westmost corner, 1.4 m from the glade's centre, far off the west way.
- (3) **The chapel's striped piers (TOUR-5): FIXED** (`lore/lore_assets.gd` STONE_SHADER): the rain-streak noise was sampled at
  `(x + z) * 1.7` across, `y * 0.09` down (19:1; on a face where x + z hardly changes, bars); now `sideuv.x * 0.8, wpos.y * 0.2`
  (the face's own width, 4:1; sideuv is declared at :557). Not seen. (gdparse fails on lore_assets.gd at :372 `set[...]`, as it
  does on the committed file: its limitation, not this change.)
- (4) **The window lattice on the next house (TOUR-7): FIXED** (`core/world/interiors.gd shaft()`): 0.6 s after a gobo shaft
  enters the world, `_gobo_check` casts its middle and its upper and side edges to its range (Layers.WORLD); a wall (|n.y| < 0.6)
  beyond 0.8 m drops the pane gobo, the warm cone stays. Covers kit windows and model windows (pane_lights goes through shaft()).
  The square's shafts are village_props.gd:616 (range 8, 14 deg). Not seen.
- (5) **The shed by Hearthward's gate (TOUR-8): PART.** Its builder was not found (not in hearthward.gd; no board-wall loop in lore
  or village code). Fixed the mechanism that fits what the still shows, in `lore/grounded_kit.gd` (every lore builder, realm_pois
  and the secrets draw wood boxes as the unit ss_plank model): the plank is lofted along its own y with split, tapered ends
  (tools/blender/secret_sites.py:212-216), so a wood panel became one plank on end (a ragged top, a gap under the roof). Now a
  wood panel (thinnest side < 0.25 m, middle side > 0.6 m; e.g. realm_pois_west_marches.gd:541, 0.18 x 1.8 x 3.2) is drawn as a
  plain box, and a beam's plank is turned so its length runs along the box's longest side (`_along`, det +1 both ways). The
  rainbow grain on the boards: not traced. Draw-only (collision unchanged).

### The visuals fixer's needs in my files
- **crown_fade_end: DONE** (`flora_emit.gd _batch`, the swap branch): a procedural tree's near crown cards (tag "c", range 0..re,
  material realm_foliage.gdshader, checked by path) dissolve in their shader over re .. re + 6 m (`crown_fade_end` = re; the
  band the engine's FADE_SELF used), engine fade off, the chunk culled at re + 6 + its half diagonal, meta fade_end for
  FadeGuard. The far meshes under it are unchanged. Blender trees already fade in their shader (ranged_lod). Not seen.
- **Tuft palettes: PART** (`flora_palette.gd` HEATH_G, the heath and the moor's base): grass accent silver (0.92, 1.02, 1.08) ->
  pale straw (1.14, 1.06, 0.86); flowers white / gold -> pale violet (1.1, 0.9, 1.15) / (1.3, 0.78, 1.3), the heather's family.
  Kept: the heather's violet swathes and the gorse's yellow stands (Luke, 24 Nov, flora_palette.gd header: each place's colour).
  The per-plant jitter (realm_flora.gd:1515) is +-4 % on red and blue only: not the cause. Narrowing further to one hue per
  biome would remove gorse or heather colour: Luke's call.
- **wind.gdshaderinc: NOT MINE** (core/weather/): `core/weather/wind.gdshaderinc:52,75` take `flora_keep` from
  core/world/realm/flora/flora_hash.gdshaderinc (include it) instead of the sine hash on world positions: the weather owner.

## Needs from others (final, all in one place)
- ui/hud_prefs.gd: default `track.chests` and `track.foes` off (MAP-4).
- ui/codex.gd: the Journal's ossuary remap (:331-332) -> realm_discovery `ossuary_point()` (MAP-6); drop "map" from the standalone
  book's TABS (:22, :537-549) or apply MAP-23 in ui/codex_map.gd.
- core/story/wayfarer.gd: WayMark nodes into group `way_mark` (MAP-22). core/world/realm/realm_discovery.gd:309-312 `_spot` cached
  (MAP-28). core/story/quest_chains_favours.gd:70, :77: "at" (-36.6, 32.1) -> (-43.0, 30.5), the shrine's new middle (TOUR-4;
  still inside both radii meanwhile).
- core/life/village/village_cast_story.gd:16: Ione's first spot (-44.0, 29.5) is now on the shrine's floor (1.4 m from its middle):
  move it off (e.g. (-48.5, 30.0)) or drop it for her others.
- core/weather/wind.gdshaderinc:52,75: flora_hash's `flora_keep` (the visuals fixer's LL-51).
- core/world/realm/wonders/r39/hermit_caches.gd:51-53: reject `sp.y - sp.x > 0.8` as "slope" (MAP-27).
- core/world/realm/landmarks/falling_mountain.gd:100-104: seat the page on a boulder (MAP-11).
- core/world/realm/explore/explore_sites.gd:7: "8 m" -> 20 m (MAP-28).
- docs: docs/r39/compass.md range table; PROBLEMS.md:485 (only hermit_camp.glb missing). (AGENTS.md's 1110 x 822 m: done by its owner.)
- Blender / assets: MAP-18's squint through the Pit Hall's shell; MAP-11's hermit camp; MAP-8 (b) if Luke wants a nave.
- systems: a reward of its own per hero place (MAP-5).
- integrator: tools/fast_tests.txt += water_walk_test (world-free); floor_water_test is a world test (full run).
- not mine, listed for "World fixer" by others: core/world/fire_flight.gd:128 (CAM-29), core/world/world_events.gd:249.
- a run: TOUR-3's sheet (floor_water_test's "near Hearthward" line), TOUR-8's shed (its builder), the looks of TOUR-5/7/8 and the
  crowns' fade.
- Luke's calls: MAP-5 per-region budget; MAP-8 dark lancets or an open nave; MAP-10 the moor; the tuft palettes past the accents.

## Tests to run (final)
water_walk_test, floor_water_test (both new), placement_test (wayside, lore and cave picks moved: tools/placement_baseline.txt may
need a key), realm_lore_test, secrets_test, places_r34_test, crypt_r34_test, layout_r34_test, wayside_test, world_poi_test,
loot_r33_test, nav_test, world_r30_test, flora_r34_test, world_map_test, ui_r33_test, palette_test, boss_test, interp_audit_test,
village_test (Ione's spot), quest_test; and zz/audit/tour_probe.gd (PROBE STAIR CountingStair 0; PROBE SITE: no cave_0, no
wayside_310/536/830/832, no r34_cm_grave, r37w_sr_*).
Lint after (30 Nov, final): pass (calls=491 has_method=208 private_get=37 round_comments=832; realm_wayside.gd at 1000 lines).
