# 12. The tour: in-game stills (auditor 12, 29-30 Nov 2026)

Every finding below points at a still I looked at, region by region. Stills are 1600x900 PNG in `/tmp/audit/shots/`, crops in
`/tmp/audit/crops12/`, sheets in `/tmp/audit/sheets/12_tour_*.jpg`. **Coverage is thin: 12 stills, not the 40-60 asked for.**
My runs were stopped twice at usage resets (run 1 after 6 stills, run 2 after 5), and since about 06:00 UTC on 30 Nov the tree has
had parse errors from the fixers' edits; from about 11:00 UTC `world/main.gd` does not load at all (TOUR-2), so no more world
stills could be taken. What I could not see is listed in section 6.

**How the stills were made.** `zz/free_shots.tscn` (run 1) and one new probe/still script, `zz/audit/tour_probe.gd` + `.tscn`
(runs 2 and 2b; new files only, nothing else in the repo touched). Both build the Realm with
`--realm-modules=land,lore,wonders,flora` (the full world does not fit in this machine's memory). So **rift, bosses, explore,
waymarks, assets, village, life, secrets, encounters, dress, yards, lamps and nav were not built** in any still: no kindled or kept
lamps, no clutter, no wildlife or weather, and the props are not given the "assets" pass. That matters for vibrance and for some
props (said per finding). The Ossuary is built by `main.gd` itself, so its stills are as in the game.

## 1. Verdict

The one thing Luke named is real, was found and is fixed: the Ossuary's black pool face cut straight through the Counting Stair's
shaft. From step 9 of the fifth flight down, every tread and the fifth landing stood under it (TOUR-1). A fixer reworked it on 30 Nov and the same view now
shows the flight clear. Hearthward's square at eye height is the best-looking place I saw: warm, busy and readable. **Is the world vibrant enough? Not outside the
firelight.** Away from fires the frame is maroon ground, teal-black wood and lavender stone, broken only by "free" glows the pillars
forbid (cyan leaf rims, a pale-blue water sheet). The lamps, clutter and wildlife modules were off in my stills, so this judges the
land, the wonders and the flora, not the finished night.
Several faults are plain to see at a glance: overlapping placements, striped and stretched surfaces, black untextured props.
The tree itself is broken right now (TOUR-2).

## 2. Findings, most severe first

**TOUR-1. Water over the Bone Abbot's stair (Luke's report). Severity: major. FIXED 30 Nov; I saw it fixed.**
- What the player saw: going down the Counting Stair, the fifth flight ended in a flat, glossy, black-blue sheet, like still
  water. With the camera above it (third person), the lower half of the flight and the fifth landing, with its slit into the
  Abbot's hall, were under "water". From below, the sheet disappears (a one-sided plane), so the wanderer seemed to wade into water
  that vanished once he was under it.
- Stills: `shots/r2/oss_cs_l4.png` (from landing 4: the sheet covers frame x 690-885, y 318-488);
  `shots/r2/oss_cs_l4_nopool.png` (the same view with the `Pool` node hidden: the steps, landing 5 and its candles at 745-760, 445-460 come back);
  `shots/r2/oss_cs_l4_high.png`; `shots/r2/oss_cs_mid5.png` (from mid-flight, the whole lane below is the sheet, with a candle
  glint); `shots/r2/oss_cs_l5_up.png` (from below, no sheet). Fixed: `shots/r2b/oss_cs_l4_fix.png`. Strip:
  `crops12/oss_stair_ab.jpg`; sheets 1 and 2.
- Measured (probe, `shots/r2/probe.txt`): the flight from local (31.2, -18.425, -94.2) to (31.2, -13.9, -85.2), world foot
  (-16.8, -25.8, 241.2), has 17 steps. Its foot landing and treads 0-8 (10 surfaces) were under the face, by 2.46 down to 0.07 m.
  Flights 6 to 8 were wholly under it, by 2.5-16 m, but those are seen from below. The Realm's own water sheet covered no tread.
- Cause: `world/areas/ossuary/ossuary.gd` `_pool()` (line 748 today) laid the PoolFace as one PlaneMesh over the pit's rectangle
  grown 7 m (x -5..37.6, z -123..-8 local, at POOL_Y + 0.04 = -15.96). The Counting Stair's shaft (`oss_hall.gd` SX0..SX1 29.8..35.8,
  z -96.6..-82.8) lies inside that rectangle.
- The fix in the tree: the face is now laid round the shaft (`pool_rects()`, ossuary.gd:782 when I read it; it then moved to
  `OssPool.face_mesh()`/`OssPool.footprint()`, line 770/926), and the Realm's FenWater is punched out under the pool. Re-probe
  after the fix (`shots/r2b/probe.txt`): **103 OssKit flights, 0 with water over a tread.**
- Left to do (S): add the probe's check to the tests: every OssKit flight against every water face. It is a one-file job and
  would have caught this.

**TOUR-2. The current tree does not load the world. Severity: blocker (transient, mid-fix).**
- Seen: run 3 (`/tmp/audit/run_r3.log`, 30 Nov ~11:00 UTC) never started the Realm. `world/main.gd:47` fails with
  "Could not resolve class Satchel". The root cause is `ui/satchel.gd`, which declares `const UIType := preload("res://ui/type.gd")` twice
  (lines 13 and 22; `godot --check-only` on it at 11:09 UTC). Earlier the same day (run 2b, 06:05 UTC) there were
  other parse errors: `core/enemy/clip_rig.gd:793/794` (`_lean` already declared in CharacterRig, `character_rig.gd:49`),
  `core/player/player_casting.gd:125` (`FoeIndex` undeclared), `core/cine/cine_triggers.gd:283`,
  `core/player/wanderer_clips.gd:223`, about 20 lines in `ui/settings_menu.gd` (169, 170, 395, ...), and
  `core/world/realm/wonders/r39/caves.gd:214-217` (the caves not built). At runtime, `player.gd:387` called `camera_origin` and
  `player.gd:523` called `move_scale` on Nil every frame. `zz/hud_shot` also failed (`/tmp/audit/run_hud.log`), so I have no HUD
  still.
- Fix (S): delete satchel.gd:22. Then run `tools/run_tests.sh --quick` after every fixer merge, which would have caught all of these.

**TOUR-3. A pale-blue, ruler-edged water sheet behind Hearthward. Severity: major (it is the first view of home from the road).**
- Seen: `shots/r1/hw_over_a.png`, frame x 765-950, y 362-390, crop `crops12/hw_over_pond.jpg`. A flat rectangle of light blue
  with straight top and right edges. At night it is the brightest, flattest surface in the frame, brighter than the village.
  From the camera geometry it lies at about world (-15, -13), north-west of the village.
- Cause: not traced. The straight edges look like water-grid cells (2 m, `realm_land.gd` `_pool_data`) on a hollow with no
  natural shore. `endgame_ground.gd` rebuilds the ground under Hearthward after the Realm's water was laid, which fits, but I
  have not checked it.
- Fix: find the cells (grid around (-15, -13)). Either fill the hollow or give the pool a shoreline and the region's water
  tint, so it does not read as the sky. Size S/M.

**TOUR-4. The Glimmer Glade's shrine runs into a ruined cottage. Severity: major (placement clash at a tier-0 place).**
- Seen: `shots/r1/glade_a.png`, frame x 620-920, y 420-800, crop `crops12/glade_shrine_clash.jpg`. The shrine's stone ring is cut
  off by the ruin's wall (the ring's west arc disappears into it at about x 740), and the small gabled hut with its banner stands
  half inside the same wall. The glade is meant to be a "bioluminescent clearing... a shrine to the lost"
  (realm_layout.gd REGIONS "glade"). In the still, the clearing has no glow except the shrine's blue dome.
- Cause: two builders placed without a keep-out against each other; which builder made the ruin is not traced.
- Fix: register the glade's ring as a site before the ruin is placed, or move the ruin out of the glade's r 16 (GLADE_C (-42, 31.5)).
  Size S.

**TOUR-5. The chapel's piers and buttresses are vertically striped, so the stone reads as stretched. Severity: minor.**
- Seen: `shots/r1/chapel_a.png`, frame x 740-1090, y 330-530, crop `crops12/chapel_streaks.jpg`. The gable wall at the back
  shows coursed ashlar. The piers' faces show pale-and-dark vertical smears with no courses, like a texture stretched upward.
- Cause, as far as read: the chapel's stone is `lore_ashlar` (`lore/lore_kit.gd:102`, `LA.stone(..., streak 0.65)`), drawn by
  `lore/lore_assets.gd` STONE_SHADER. Its only vertically stretched term is the rain-streak noise,
  `float st = texture(noise_tex, vec2((wpos.x + wpos.z) * 1.7, wpos.y * 0.09))` (line 592, a 19:1 stretch), applied at line 602
  (darkening up to 26 %). On narrow pier faces that stretch fills the face. Not A/B'd.
- Fix: scale the streak's U with the face's width or cap the stretch near 4:1, and lower `streaks` on piers. Size S.

**TOUR-6. Hearthward's square: the seats are plain black octagonal cylinders. Severity: minor (seen with the assets pass off).**
- Seen: `shots/r1/hw_eye_a.png`, three logs at x 360-460/y 600-700, x 470-585/y 535-585 and x 765-1085/y 685-775; crop
  `crops12/hw_eye_logs_lattice.jpg`. They have no bark, no end grain, and an eight-sided cap. On the bright cobbles they read as black pipes.
- Cause not traced. The "assets" module upgrades shared prop GLBs (`realm_assets.gd` header) and was off in this run, so this
  may not be what the game draws. Re-look with the assets module on.

**TOUR-7. A floating orange lattice on a dark house front (Hearthward square). Severity: minor.**
- Seen: `shots/r1/hw_eye_a.png`, x 380-500, y 405-455, crop `crops12/hw_eye_logs_lattice.jpg`. A crisp leaded-diamond pattern hangs
  on an unlit wall that has no window. It reads as a trellis in mid-air.
- Cause, as far as read: the window shafts are spot lights with the pane gobo (`core/world/interiors.gd:111`
  `light_projector = window_gobo.png`) and `shadow_enabled = false` (interiors.gd:109). An unshadowed gobo lands on whatever is in
  range, including the next house. Which window throws this one is not identified.
- Fix: shorten `spot_range` for gobo shafts or fade the gobo with distance, or enable shadows on the nearest one or two shafts. Size S.

**TOUR-8. The shed east of Hearthward's gate: ragged plank wall, a black gap, rainbow striping. Severity: minor.**
- Seen: `shots/r1/hw_gate_eye_a.png`, x 1180-1500, y 240-470, crop `crops12/hw_gate_planks.jpg`. The planks stop at uneven
  heights, leaving a pure-black gap under the roof. Their faces carry orange, teal and violet vertical streaks (texture aliasing, or a
  stretched UV, on thin vertical boards).
- Cause not traced (builder of that shed not identified).
- Fix: close the wall to the roof line. Use a mipmapped, anisotropic, world-scaled wood texture for the boards. Size S.

**TOUR-9. Cyan "comet" streaks on leaf crowns. Severity: minor (Pillar 2: "Nothing glows for free").**
- Seen: `shots/r1/hw_over_a.png`, right third (x 1100-1600, y 260-560), crop `crops12/hw_over_cyan_leaves.jpg`. Bright cyan dashes
  sit along some crowns' cards, only some trees, and read as a shader glitch.
- Cause, as far as read: `core/world/realm/flora/flora_leaf.gdshader:197`,
  `EMISSION = emis + rim_color * rim_strength * pow(1 - |N.V|, 2) * c * 3.0` with `rim_color (0.4, 0.68, 1.0)` and `rim_strength 0.12` (lines 34-35). This is an
  emissive cyan rim that peaks on cards seen edge-on, which is where the streaks sit. Not A/B'd.
- Fix: make the rim reflect the moon (multiply by the moon's N.L or shadow) rather than emit, or drop it at distance. Size S.

**TOUR-10. The heath reads as raw maroon, the tufts as confetti. Severity: minor (vibrance in the wrong key).**
- Seen: `shots/r1/hw_over_a.png`, the whole lower half; brightened crop `crops12/hw_over_ground_bright.jpg` (made from the
  same still: x2.2 brightness). The ground is a meat-red maroon with a hard-edged boundary to the green lawn round the village (arcs
  at x 200-560/y 450-600 and x 1000-1300/y 570-750). The grass tufts are tinted pale yellow, cyan and violet at random. The path's
  kerb stones read as a dashed white road marking (x 120-330, y 700-880).
- Fix: pull the heath's base toward brown-olive. Narrow the tuft hue spread to one family per biome. Break the town ring's
  edge with noise. Size M (a palette pass).

**TOUR-11. The sky: square stars and a drawn constellation. Severity: polish.**
- Seen: `shots/r1/hw_eye_a.png`, top centre (x 700-900, y 0-160). The bright stars are square blobs joined by thin straight blue
  lines, which reads as a UI overlay rather than a sky. Cause not traced (the sky shader).

**TOUR-12. Dither fades read as mesh screens. Severity: polish (PROBLEMS V2 seen in play).**
- Seen: `shots/r1/glade_a.png`, top right behind the two lantern statues (crop `crops12/glade_far.jpg`): a regular hatch pattern
  over the dark wood. Also blocky stipple on near leaf cards (left of the same crop). The dark far wood in
  `shots/r1/hw_over_a.png` (crop `crops12/hw_over_skyline.jpg`) reads as torn dark-blue paper, with sky-blue holes.

**TOUR-13. Counting Stair: the spine wall's end is a different stone. Severity: polish.**
- Seen: `shots/r2/oss_cs_l4_high.png`, x 1040-1230, y 0-700. The end face of the wall between the two lanes is a speckled rock
  texture beside the coursed walls. The candles (x 330-560, y 660-900) are crisp and good.

**TOUR-14. Chromatic fringes at the frame's edge. Severity: polish. Fixed 30 Nov by others; not re-seen.**
- Seen: `shots/r1/hw_gate_eye_a.png`, red and blue fringe on the woman at the left, x 90-170, y 440-590 (crop
  `crops12/hw_gate_left.jpg`). `world/post/grade.gdshader:64` now records that the CA was removed on 30 Nov.

**Withdrawn: the blue haze in the Counting Stair shaft** (`shots/r2/oss_cs_mid5.png`, `oss_cs_l5_up.png`: the shaft 20-40 m
underground is full of an even violet-blue fog). It is not a finding. `core/life/wildlife/weather.gd:335-346` treats more than 4 m
under the terrain (and the Ossuary's pit) as roofed and takes the volumetric fog down (line 363). The weather lives in the "life"
module, which my runs did not build. To be re-seen with life on.

**From the probe, not seen in a still (listed for the next tour).** `shots/r2b/probe.txt`: of 4,881 WorldLanes sites, 48 have
floors under the Realm's water sheet.
- Some are crossings and boats, as expected.
- Wayside places sit 0.4-2.5 m under water. One is `wayside_752_0` at (336.6, 8.5), 2.54 m under in Stillwater by the Drowned Tower; many are in the
  Reedmere (-480..-380, 360..540). `realm_wayside.gd:346` has deliberate "sunk" kinds, so some of these may be drowned on purpose.
- `hall_gate_nave_crypt` (471.5, 164): the Nave Crypt's gate floor is 1.4 m under.
- In run 2, before caves.gd broke, `cave_0` (the Crystal Grotto, (-478.2, 531.0)) had its entry flight 5.85 m under water and
  its mouth 3.35 m under, at (-486.7, 526.5). That is a flooded cave stair, the same class of fault as TOUR-1.

## 3. The Bone Abbot's stairs: what I found

- The way down, from the Ossuary's own code (local y; world = local - 7.4): the Pilgrims' Landing (12.6), the bridge, the gate hall,
  the north stair to the niche gallery (8.4), the pit stair to the charnel pit (4.2), the Counting Door, then the Counting Stair:
  eight flights of 17 steps, 4.525 m each, in a shaft down to the Pit Hall at -32.
- The water Luke saw was the pit's black PoolFace (local -15.96) running through the shaft. It covered the fifth flight's lower 9
  treads and its foot landing, by 0.07 to 2.46 m, and everything below. Proven three ways:
  - the probe's per-tread numbers;
  - an A/B still with the Pool node hidden;
  - the fixed still after the 30 Nov change. Its re-probe shows no OssKit flight anywhere with water over a tread.
- Not shot because the runs were stopped: the landing, bridge, gallery stair, pit stair, pit, Count door, stair foot, the hall
  and the Lantern of the Dead (views ready in `/tmp/audit/views/r2b.json`).

## 4. Place by place

| Place | Still | Note |
|---|---|---|
| Hearthward from the road (28 m up) | `r1/hw_over_a.png` | Village reads as a cluster; one tall orange beam over the brazier; pale pond behind (TOUR-3); maroon heath (TOUR-10); cyan leaf rims (TOUR-9). |
| Hearthward square, eye height | `r1/hw_eye_a.png` | The best frame of the tour: warm cobbles, people, the cross-well, bats. Black log seats (TOUR-6), floating lattice (TOUR-7), square stars (TOUR-11). |
| Hearthward gate, eye height | `r1/hw_gate_eye_a.png` | Strong framing through the lych-gate to the fire. Shed wall faults (TOUR-8), CA fringe (TOUR-14). |
| Glimmer Glade | `r1/glade_a.png` | Not bioluminescent; the shrine clashes with a ruin (TOUR-4); hatch dither far (TOUR-12). |
| Chapel of the First Kindling | `r1/chapel_a.png` | Reads as a ruin from 30 m; striped piers (TOUR-5); salmon paper ferns and a pale-blue birch (crop `crops12/chapel_ferns_birch.jpg`). |
| Thorn Henge | `r1/henge_a.png` | Unusable: the stand put the camera inside a crown (free_shots' push-out tests colliders only, not foliage). |
| Counting Stair (as built / fixed) | `r2/oss_cs_*.png`, `r2b/oss_cs_l4_fix.png` | TOUR-1, TOUR-13. |

## 5. What is good

- Hearthward's square at eye height (`r1/hw_eye_a.png`): warm fire on wet-looking cobbles, believable people at varied distances,
  a dog, bats, a good landmark (the cross-well). It is the bar the rest of the world should meet.
- The lych-gate view (`r1/hw_gate_eye_a.png`): a designed frame, gate, fire and village beyond.
- The Counting Stair as fixed (`r2b/oss_cs_l4_fix.png`): candle clusters with wax, a lit landing far down, and strong one-point
  perspective that sells depth.
- The chapel's silhouette, and the walled yard below it, read as a place with a story from 30 m off.
- The fix to TOUR-1 landed within a day, with a comment that quotes Luke and names the measured cause.

## 6. Not checked

- **Most of the world.** These were planned and could not be shot (runs stopped at usage resets; then the tree stopped loading,
  TOUR-2), so I make no statement about them:
  - towns: Weirford, Saltmarket, the Salt-Works, Reedholm, Fallowmere, Lastlight;
  - every camp;
  - landmarks: the sky chain, Upward Falls, Star Crater, Falling Mountain, Drowned Tower, Moonbridge, the Sleeper, the Hollow King,
    the Salt Ship, the Wardens' Line, the Chain Span, the three titan gates;
  - waters: the Sorrow, Stillwater, the Hollow Fen;
  - the Thornwood, the moor, the downs, the far reaches.
  - The command lines are in `/tmp/audit/run3.sh` and `/tmp/audit/views/r2b.json`.
- The rest of the Ossuary (see section 3), the Pit Hall, the Lantern of the Dead, the Lych Way.
- HUD and menus: `zz/hud_shot` failed on the parse errors (TOUR-2). `zz/menu_shots`, `zz/ui_shot` and `zz/world_map_shot` write into
  the repo's `shots/`, which my rules forbid.
- The modules off in every still (assets, village, life, dress, yards, lamps, ...): any finding about props, light count and haze may
  differ in the full game (TOUR-6 and the withdrawn haze are the two I know of).
- Code leads, not seen:
  - `core/world/realm/realm_land.gd:588` keeps the Ossuary's old z range (128..196). The pit now stands at z 212..239, so
    `in_water()` is true over the pit pool; flora "wet" rules (`flora_tables.gd:77`) may plant fen plants there.
  - `core/life/wildlife/phenomena.gd:461` floats a wisp over any water at the fen's WATER_Y (-0.9), not that water's own level
    (`RealmLand.water_y_at`), so over the lake, river, Well or pit it would hang or sink.
- The source of TOUR-3's pond and of the square's log seats.

## Files

- Stills: `/tmp/audit/shots/r1/` (6), `/tmp/audit/shots/r2/` (5 + probe.txt), `/tmp/audit/shots/r2b/` (1 + probe.txt).
- Crops: `/tmp/audit/crops12/` (hw_over_pond, hw_over_cyan_leaves, hw_over_skyline, hw_over_ground_bright, hw_eye_logs_lattice, hw_gate_planks,
  hw_gate_left, glade_shrine_clash, glade_far, chapel_streaks, chapel_ferns_birch, oss_stair_ab).
- Sheets: `/tmp/audit/sheets/12_tour_1_abbot_stair.jpg`, `12_tour_2_abbot_stair_detail.jpg`, `12_tour_3_hearthward.jpg`,
  `12_tour_4_details.jpg`, `12_tour_5_glade_chapel.jpg`.
- New repo files (audit only): `zz/audit/tour_probe.gd`, `zz/audit/tour_probe.tscn`. They contain the water-over-tread probe that
  found TOUR-1 and would make a test.
