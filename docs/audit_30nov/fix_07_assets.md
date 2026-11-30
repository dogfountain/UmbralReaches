# Fix 07: assets, landmarks, models, textures (fixer log, 30 Nov 2026)

Implements /home/claude/audit_reports/07_assets_landmarks.md within the assets fixer's files. Godot was not run (another
agent runs the game from this tree). Syntax checked with `gdparse` after every .gd edit.
`tools/lint.sh` before: pass (calls=528 has_method=231 private_get=38 round_comments=851).

Status: done as logged below (second fixer finished 30 Nov ~13:50); what is NOT done is listed with its reason (ART-5 tile table, ART-12, ART-16, ART-17 deletions, the Pit Hall squint).

## Findings

### ART-6 far stand-ins (code done; better far meshes: see Blender below)
- Verified: `wonder_kit.gd` model() deleted every `__far` node; wardens towers ship `WardensFar__far` (24 tris, two boxes) and the
  climb tower `ClimbFar__far` (12 tris, one box) (`tools/blender/wonder_towers.py` ward_far/climb_far). `far()` registered a
  10-triangle hull; `commit(150)` put the Flames/FireHalos/Mesh_glow on the walls' range.
- Changed `core/world/realm/wonders/r39/wonder_kit.gd`: model() keeps the file's `__far` meshes (`_far_parts`); far() registers
  them (material `WestKit.mat("hewn")`, same stone as the near model) and falls back to the hull only when a model has none;
  commit(range_end > 0) registers them from range_end (the climb towers now hand over at 150 m instead of vanishing) and leaves
  fires, halos, lit glass and lights unranged (`_fires_unranged`, `_is_fire`); model(far_end > 0) uses the file's far mesh first.
- `core/world/far_detail.gd` doc: see below.

### ART-7 repeated hero assets (code part done)
- Climb towers: `climbs.gd` `_tower` takes a yaw (`_facing`: the stair side turned to the nearest way via new `WK.way_dir`,
  which finds the nearest point of RealmLayout.PATHS); every offset goes through the basis; the plan stores the yaw (5th field).
- Wardens: door faces the nearest way (`WK.way_dir`, was `signf(62 - z)`), so the six keeps are no longer all square to the map;
  variant index `v` drives which keep (KEEPS[v]) and, for the broken-crown keep (v 1), the kit skips the +z merlons and
  shortens the +x+z corner post so no invisible solid stands where the model has nothing (model: Blender below).
- Titan gates: `titan_gates.gd` `_warden_file()` uses `titan_warden_<raid>_l/_r.glb` when it exists (models: Blender below).

### Climbs line notes (`climbs.gd`)
- :10 header fixed (12 m way rule, 70 m spacing, place_first, the facing, far silhouette).
- :62-65 dead `site` check removed.
- :163-164 flight A (55-60 degrees, 0.22 m treads) now runs along the south face from local (-13, -4.9) to the landing's west
  end (-4.5, 6, -4.9): 8.5 m run, about 37 degrees; its solid base is the lowest ground along it minus 0.8 m.
- :144,164 plinth and flight A are drawn in the model's hewn stone (new kit key `WK.HEWN`, material `WK.hewn_tri()`: the
  hewn set world-triplanar at the 1.9 m tile of tools/blender/masonry_lib.py) instead of OssKit's abbey ashlar.
- :186-187 see ART-6/7. Reserve rect widened to cover the new flight (half 11 x 8, yawed).

### Wardens' Line (`wardens_line.gd`, `wardens_cresset.gd`)
- :2 and :11 stale header fixed (station gaps 106/104/252/102/104 m; place_first rows; door to the nearest way).
- :56 literals named: `WK.SALTMARKET_YARD`, `WK.WEIRFORD_YARD` (shared with wonder_kit's protect()), `BELLFALL_WORKS`,
  `SALT_KEEP`, `WEIR_KEEP` (values unchanged so the picks do not move).
- :116 road at z 62 assumption replaced (above).
- :176-179 door braziers: `props/lamp_cresset.glb` seated with `k.prop` (which now returns the seated transform), its fire in
  the bowl at the model's 1.02 m, an invisible kit solid for the collider.
- :214-230 pilot glow: a soft additive billboard card (`_pilot_mat`, LM.soft_tex) instead of the 8-segment sphere.
- :209 soot by index: kept, comment says why (the old beacon's soot, lore-true lit or not).
- cresset :44 prompt now "Light the beacon of tower N (k of 6 lit)"; :71 next tower = nearest unlit cresset by position
  (`_next_dark`, compass word + distance); :68-69 dead "burns again" branch removed.

### wonder_kit.gd line notes
- :240 packed-build camp protection: `CAMP_TABLES` lists the two tables (`realm_camps_explore.gd`, `realm_camps_reaches.gd`);
  no DirAccess. New test `zz/camp_tables_test` (see Tests) checks the list against the folder in the editor.
- :145,170,238 towns: one `TOWNS` const (values unchanged).
- :266 Saltmarket/Weirford yard centres named (`SALTMARKET_YARD`, `WEIRFORD_YARD`); values unchanged (they are the yards',
  not the regions' discs; the comment says so).
- :142-165, :358-455 dead `taken()`, `place()`, `find()`, `find_any()` deleted (no caller anywhere: checked with grep of
  core, world, zz, tools). `span()` kept (roadside uses it).
- :352 place_first `site`: documented; left false because caves.gd (world fixer) rejects on it (see Needs).
- :643 lamp() doc: 38 m + 14 m fade.
- :912-914 fp(): site_props.gd and ground_seat.gd salts added.
- :685-688, :800-807 see ART-6.
- kit_batches :32,112 (cpu_buffer): `_commit_props` builds the buffer on the CPU (`WK.xf_buffer`) and sets meta `cpu_buffer`;
  Flames and FireHalos MultiMeshes carry it too.

### wonder_frame.gd / wonder_dress.gd
- wonder_frame.gd deleted (its only user, wonder_dress.gd, calls `WK.frame` now; `code_graph who` showed no other link).
- wonder_dress :2-6 header fixed; :111 bedroll -> `props/camp_bedroll.glb`; :102-104 fire ring -> `props/wayside_fire_ring_a/b/c.glb`
  (new `ring` flag so a place with its own ring can leave it out); :125-132 crack(): in-plane jitter, drawn as a flush dark
  streak (new `streak()`), not proud boxes.

### Titan gates (`titan_gates.gd`)
- :99-100 bowls: measured caps at h + 0.88 (`titan_obelisk_5..9.glb` ashlar cap tops 5.88..9.88); the bowl is now an 8-sided
  tapered iron basin from the cap top (OBELISK_CAP) up 0.3 m, the fire at its rim. Was a box whose base hung 0.17 m above.
- :4/:7 stale header fixed (30-90 m out, 26 m model, spear over the helm).
- :125,127 `_skirt` leaves `visual` false (what every caller sets next).
- :37 seed from the raid id's hash, not |x|.

### Hollow King (`hollow_king.gd`) and the crack helper
- :340-342 cracks and :343-347 fungus: measured the sculpt (`wonder_hollow_king.glb` HollowKing__bark, ray from outside at each
  spot): bark radius 4.4-8.8 m where they were laid at 7.0-7.2. Now `CRACKS` (6 points each, measured radius) drawn with
  `Dress.streak` 2 cm proud along the radial normal, and `FUNGUS_R` seats each bracket 0.2 m into the bark.
- :28 dead CANDS -> `SITE`; :59 stale comment fixed; :11,14 header (28 flights, fixed site); :197,253,182-185 stair height ->
  `STAIR_N`, `STAIR_RISE`, `DECK_Y`; :220,258,329 arrival gap -> `ARRIVE`; :76 acoustic box to 6.1 m.

### fall_water.gd / landmark_kit.gd
- :99 PlungePool now at `xf.origin` (was Vector3.ZERO = world origin); LedgeSplash and PoolFoam pass world points too
  (`xf * local`) instead of a reset after the call. `card()` doc says `at` is a world point.
- :18 POOL_R = LandmarkSites.POOL_R. :42 roar reach 230 m documented.

### ART-3 LOD chains (tooling done; the in-place repair waits for Blender)
- Scanned every GLB (`/tmp/fix07/lodscan.py`): 36 inverted LODs in 12 files: props_w2 chain_span (timber 6,176 > 3,530; ashlar
  1,305 > 1,065), bounty_post, village_lamps, salt_ship (daub LOD2 240 > LOD1 181), weirford_cot_a/b, summit_mage; rocks basalt
  columns_01-03, cairns 02-03, stones 01-08 (stones sit at the 40-triangle floor); aaa/shade CrownBone (348 > 144), aaa/wanderer
  equal counts only.
- `tools/blender/reduce_lib.py`: new `lod_chains(objs)` rebuilds any LODn not smaller than LOD(n-1) as a collapse of LOD(n-1) to
  half (normals projected), called by the export hook after every reduction (unskinned files), so a rebuild can no longer
  produce an inverted chain; `lod_order_problems()` for reduce_check.
- New `tools/blender/lod_chain.py` (UMBRAL_REDUCE=0): repairs existing files in place through glb_splice (only the rebuilt LOD
  nodes change). Backups of the 7 props_w2 files are in /tmp/fix07/lodbak.
- aaa/shade.glb and aaa/wanderer.glb: SKIPPED (umbral-donts: never rewrite the wanderer or the shade; both skinned).
- rock_kit.gd runtime: see rock_kit below.

### ART-2 Chain Span gulf (`chain_span.gd`)
- Verified: fixed at (-495, 13.5), deck = higher end + 1.2, nothing cut. Now `_gulf()` registers WorldLanes flights across the
  span (the stamp cuts them: floor GULF_DEPTH 11 m under the lower pier's ground, floor half width 6 m plus the stamp's 4 m
  falloff, ~20 m at the lip). Each arm runs deep 16 m, then climbs to the surface (west arm 44 m, east 34 m, bent 0.12 / -0.1 rad
  so it is not one ruler line), shortened while any of its climb comes within 16 m of a way (the fell_track is ~45 m east).
  `_gulf_dress()`: RockKit cliff modules (the library's own rock_baked look) every ~7 m along both walls from the floor to the lip,
  turned in with a little yaw jitter; three fallen boulders on each deep floor; a cool FogVolume mist along it. The piers stand
  28 m from the axis, 18 m outside the lip. Stale ":33 (-330, 20)" comment fixed.

### ART-8 roadside stories (`roadside_tableaux.gd`, rewritten)
- Rejections: the 1.5 m relief cap over a 10 m square (with the slab it needed) plus one try per 75 m. Now: a try every 45 m,
  four spots each (9 and 12 m, both sides), relief cap 3 m, every piece grounded where it stands (`_g`: the ground under each
  piece; the props seat themselves), no slab; the log prints the rejection tally.
- Kinds now built from the existing models: cart = `lore_cart_broken_hay/sacks/none` + `lore_wheel` lying flat + `barrel_tipped`,
  `barrel`, `crate_broken`, `crate`, `sack`/`sack_open` (ox bones stay kit tubes, on the ground); shrine = `hw_shrine` with a saint in
  its niche, or a `lore_saint_<n>` on `lore_plinth_block` (both face the way: their front is -z, as hearthward_pieces.gd and
  lore_models.gd place them); toll = `props_w2/weirford_watch_hut.glb` (its own collider and lit window) + `sig_notice_board`,
  `lore_lamp_post_lit`; camp = Dress.camp (modelled ring and bedroll) + `camp_tent`, `camp_spit`, `camp_log`, `camp_rack`; cairn =
  `sig_cairn_stack` at 3.4 m with the hung lanterns + `lore_cairn_stack`; new kinds: a pilgrim's grave (`wayside_grave_pilgrim`,
  `sig_wreath_stake`, lamp post, staff) and a rest place (`lore_waystone`, `fingerpost`, `lore_bench`, `wayside_fire_ring_b`). The
  gibbet stays kit-built (no model exists) but stands on the ground with `lore_rubble_a_p` and a wreath stake.
- Scene frame: local +z looks at the way, so shrines and saints face the passer-by.
- Every prop used was checked: no node transforms (WK.prop draws parts at the origin; `ruin_shrine.glb` is a kit of loose pieces
  and was NOT used for that reason).

### ART-9 the Sleeper (`sleeper_body.gdshader`, `the_sleeper.gd`)
- The lava is masked to HOT spheres in the model's frame: heart (3.5, 8, 17) r 10 (wonder_sleeper.py HEART), both eyes and the
  visor's breaths (+-3.3, 14.4, 42.5) r 3.2, the flue's mouth (5, 24.8, 13.5) r 2.2, the hand's bowl (41, 10.35, 22) r 2.8. Every
  other seam is a cold groove (stone x0.45, AO down), no emission; a moon rim (RIM 0.35, tint 0.55) on the stone. force_lava parts
  (the furnace) unchanged.
- the_sleeper.gd: CANDS -> SITE; stale :10/:74; region_at once; tile = WK.TILE_COLOSSAL (3.8 m, from one table; it fell to the
  shader's 4 m); kit flights the kit draws use WK.RISER (0.22 m), sculpt-carved ones keep 0.36 for their colliders; the wound's
  stair keeps its length (tread 0.55 m).

### Stair table (ART-12 cross-file)
- `WK.RISER = 0.22` for every VISIBLE kit stair: climbs' flight A and cliff stairs, the Sleeper's hall and wound stairs, the
  deep halls' descents and gate stairs (dungeon_kit). Flights drawn by models (wardens, climb flight B, the Sleeper's carved steps,
  the Hollow King's hk_flight models) keep their models' counts: the collision is a ramp either way.

### Outcrops (`terrain_outcrops.gd`)
- Grid now over `RealmLayout.BOUNDS.grow(-12)` (was r37's x -346..360, z -138..390); MAX 90 -> 150 for the larger area; the magic
  `Rect2(-24, -118, 48, 106).grow(70)` removed (it lies inside OLD_BOUNDS.grow(10), already skipped); each face's foot on the
  lowest of five ground samples under its footprint minus 0.3 (the downhill edge no longer hangs); size and variant picked apart
  by a hash of the spot (32 combinations, was 8); header fixed (slope 0.2-1.4 = 11-54 degrees, 12 m way rule, 150 m fade).

### Docks (`waterworks.gd`)
- Shore areas now `shores()`: Stillwater's lake from LAKE_C/LAKE_R (+10 m), the Pans' water, and the Reedmere and Nave REGION
  rects (read from RealmLayout.REGIONS), with 3/2/3/2 docks and 500-700 tries each; never within ISLE_R+16 of the Drowned Tower's
  island or 18 m of its causeway's foot. The rowboat is `props/sig_boat_hull.glb` afloat (new `WK.prop_xf(..., seat=false)`).
  Dead `_ids`, `o + d3 * 0.0`, `sgn_rail` -> `_railed` fixed; header says up to ten.

### Hermit caches, hidden finds, ground marks, shorelines, region dressing, dungeon kit
- hermit_caches: header (12 m / 45 m / 150 m), dead `_ids`, a halo at the lantern (new `WK.glow`) that stays lit past the
  kit's 150 m with the glass; the stone ring no longer gets a second ring from Dress.camp.
- hidden_finds: header tiers and WK.taken fixed; dead `_ids`, unused `_rng`; the mound, stump and ledge use
  `props/hidden_find_<mound|stump|ledge>.glb` when they exist (keyed in the kit cache), else the kit's blocks.
- ground_marks: the fifth town row was Weirford at its OLD figures (-205, 66): now WK.WEIRFORD_YARD; triangle count corrected
  (~39,000 for 6,478 segments); each rut segment lifted by the crest's bulge so it no longer dips under convex ground.
- shorelines: cache key hashes the site list's contents; the old valley is scanned (stones and wet band; reeds stay the
  flora's there), MAX_POINTS 2400; wet band patches are 3x3 grids feathered to zero alpha at the rim; header fixed.
- region_dressing: header, dead ids, dead trough glow box.
- dungeon_kit: header fade, the pasted MASONRY comment, flags() null guard, dead `bot` line, risers.


## Resume (second fixer, 30 Nov 13:10)
- Units check (the first fixer stopped there): every rotation in its additions verified. Blender side (wonder_towers.py):
  `r37_west.box` and `masonry_lib.Mason.block` take radians (Matrix.Rotation); the hoard's pent roofs pass `math.radians(17)`,
  every other yaw/pitch/roll is a radian jitter; `smart_project(angle_limit=math.radians(66))` (hero_rock_lib) is radians as Blender
  4.x wants. GDScript side: `Basis(Vector3.UP, a)`, `Vector2.rotated`, `WK.reserve(yaw)` and `k.prop(yaw)` all radians;
  hollow_king's ARRIVE is the one table in degrees and every reader converts (`rad_to_deg`). Climbs `_facing`: Basis(UP, yaw) *
  (0,0,-1) = (-sin yaw, 0, -cos yaw), so `atan2(-d.x, -d.y)` turns the stair side to `d` (checked by hand). The wardens' broken crown:
  Blender -y = the game's +z, so the model's missing merlons (s < 0 in Blender) and the kit's skipped solids (s > 0 in the kit's
  local z) are the same wall; the corner (Blender +x -y) = the kit's (+x, +z). Hollow King CRACKS/FUNGUS_R re-measured with my own
  ray cast on HollowKing__bark (/tmp/fix07b/hkray.py): (0, 6) 7.474, (1.05, 9) 6.217, (3.15, 15) 5.704, (5.37, 27) 4.493, fungus
  (0.8, 4) 7.922: the table matches the sculpt with `_p`'s (cos a, sin a) and the model placed at Basis.IDENTITY.
- Every changed .gd in my files parses (`gdparse`, all of them). The GLBs are untouched since 27 Nov except the 7 props_w2 LOD
  repairs; wonder_towers.py's new variants are NOT built yet (Godot's tour was running; backups in /tmp/fix07/bak).
- Found done in the tree but not logged by the first fixer (checked by diff, each parses):
  - landmark_kit: one EXPOSURE 1.4 / RIM 0.7 for every landmark's dressed sets; `dress()` public, keyed by the material (was the
    set name cut at its first "_": every `w2s_*` set shared one); a missing model `push_warning`s; card() doc (world point).
  - fall_water: plunge pool at xf.origin; LedgeSplash/PoolFoam pass `xf * local`; foot_foam said; the veil's render_priority 1 (it
    no longer swaps order with its sheet); POOL_R from LandmarkSites; roar 230 m documented.
  - landmark_sites: ISLE / ARCH_C / POOL_C constants in the rows; the lookout cave slot CAVE_AT (-366.1, -176.1) as built; the two
    asymmetric site rects explained.
  - drowned_tower: header (causeway from ISLE.y + SHORE_R, ~33 m, pillars 7.2 m; STAIR_PAGE / WINDOW); the Settings lambda replaced
    by a node on the card (StreakFollow) that owns the connection and dies with it.
  - landmark_voice: the attenuation eased (`_att`), a lone 0 from a spent occlusion budget ignored until the next look agrees;
    TickPhase.first/next; the always-true is_inside_tree gone; header 230 m.
  - landmark_sound: lap 9.6 s with 3.2 / 4.8 s slaps (both divide the loop).
  - fall_sheet / moon_beam / window_streak / fall_foam: reversed smoothstep edges rewritten as 1 - smoothstep(lo, hi); window_streak's
    dead `across` gone; fall_foam's glints each on their own clock (no pop every 1.43 s).
  - rock_kit: `chalk` its own old-shader style (no granite fallback); `atlas_material(atlas, style)` for a hero mesh baked to its own
    atlas (rock_baked); the camera-fade twin found by RegEx and an error if missing; runtime LODs refused unless smaller than the
    last kept (basalt columns, cairns).
  - west_marches_kit: `_sky_fill` a cool night blue (was a warm ember brown); header sets; warning name; one transform set.
  - sky_chain: the landmarks' EXPOSURE for ashlar, stone, iron and the near links (were 1.5-2.3); the crag's library rock at the
    library's own gain (the 1.5x `_lifted` gone) with a cool hero_fill light (`_crag_fill`); the mid links on far_links.gdshader,
    whose iron runs from the near links' rust (iron_low) to the sky's violet with height (sky_from 60 / sky_to 300) and whose
    emission and rim come in with it (ART-10); rim_gain 2.0.
  - star_crater: the seven code-string shaders are .gdshader files (star_crater/*.gdshader, crater_shaders.gd 312 lines shorter);
    the hull's body found by name before "next sibling" with a warning; the two lights named apart; the hum stops out of reach;
    header south-west.
  - upward_falls: header in CX/ZC; site rects and the audit box from CX/ZC; `_dress` = LM.dress; the votive flame dithers out with
    a 6 m margin. upward_falls/water.gd uses landmark_kit's particle helpers; its lights named apart.
- wonder_plan.gd :45-47: `DRAW_ONLY` lists the 24 switches that only change drawing, sound or run-time (each checked by grep of where
  it is read: atmosphere, light_director, fade_guard, loading_screen, caches ...); they stay out of the placement key. Any other
  `--no-*` still enters it (a miss, never a stale hit).

- Coordinator's compile check (Godot's own parser, typed GDScript): roadside_tableaux.gd :144-149 `var pl := k.prop(...)`,
  `var top := pl * ...`, `var sx := k.prop(...)` inferred from an untyped `k` (Variant): now `Transform3D` / `Vector3` explicitly.
  Every other `:=` added in my files was checked by hand against its right side's declared type (WK statics and methods, LM,
  FarDetail.register, Occlusion.db, `_g`, `_facing`, typed members): none other reads a Variant. (`gdparse` does not catch these.)
- Blender (Godot idle): `wonder_towers.py --only wardens,climb` built the three keeps in their three states and the climb tower with
  the new far silhouettes; the export hook left the masonry cores unreduced (WardensCore 1,804, ClimbCore 1,128; the hook's first
  pass gave hewn 5,772 as before), so `reduce_glb.py --override Wardens__=1 --override Climb__=1` then reduced only the cores to
  the baseline's 10x (a plain second reduce_glb pass cut the hewn again to 2,886: rerun and avoided).
- LOD chains, rocks: `lod_chain.py` on rocks/basalt, cairns, stones (backups /tmp/fix07/lodbak_rocks): cairn_02/03 LOD2 80 -> 34;
  stones LOD1 40 -> 20 and LOD2 52-76 -> 10-20; basalt columns_01-03 LOD2 is a copy of LOD1 (the gates refused a smaller one):
  never larger now, and rock_kit's runtime check (LOD kept only if smaller than the last kept) drops the copy. Rescan
  (/tmp/fix07/lodscan.py): no LODn larger than LOD(n-1) left outside aaa/ (wanderer, shade: umbral-donts, not touched); the
  props_w2 equal pairs are copies the gates kept whole (equal, not growing).


### ART-1 the Moonbridge and the Falling Mountain on the library rock (second fixer, built 30 Nov 13:15-13:20)
- `tools/blender/hero_rock_lib.py` (the first fixer's, finished): `hero_mass` (the builders' own fused blocks and cuts; skin shaped
  with big swells, bedding ledges with a lip whose period and reach wander, vertical joints; only sinking beside the walks; `calm`
  held), `finish_hero` (low = skin collapsed to the hero budget, smooth; high = skin + one subdivision + chips, pits and crack lines;
  smart-project unwrap at one density; the rock library's own four bakes, tools/blender/rocks/rocks.py: tangent normal, AO with a
  ground plane, cavity + moss masks, strata tone, packed `<stem>_n.png` / `_m.png` exactly as the families' atlases), new
  `far_colour` (FarDetail.far_material draws vertex colour: a far mesh without one would draw white) and `hero_collision`. The far
  is now named `<name>__far` (reduce_lib.is_far). reduce_lib.KEEP holds `Arch__rock` and `Cliff__rock` at their hero budget.
- landmark_moonbridge.py: the arch's rock through the hero path (voxel 0.32, 18,000-triangle low over a 422k high, 2048 atlas
  `art/models/landmarks/moonbridge_rock_n.png` / `_m.png`), collision `Arch-colonly` from the low (0.18), far `Arch__far` 1,400.
  Blocks, cuts, walks, landings, crest, CHEST and the flights are unchanged (the build prints the same flights; crest 30 / 29,
  hollow 29.39). Bake 30 s, whole build ~45 s.
- landmark_falling_mountain.py: a true PEAK behind the cleft to y 84 (a tapering stack turned 18 / -12 / 30 degrees with a spur each
  side: the brief's 70-90 m; the cleft's cuts now stop at z -48 so the peak stands whole behind the notch); the shelf's lip broken
  by five fallen chunks either side of the lower fall (|x| > 8, tops under 23, so no tread, flag or curtain is touched: ART-15);
  hero path at voxel 0.6, 22,000-triangle low over a 542k high, atlas `falling_mountain_rock_n/_m.png`, far `Cliff__far` 1,600 with
  a pale thread down the fall. Flights, slot, shelf, cave unchanged (printed: identical to the header's).
- Studio checks (my Workbench renders of the GLBs, /tmp/fix07b/pv/moonbridge_*.png, fm_*.png): the arch reads as bedded rock with
  ledges; the mountain now has a stepped peak over the cliff. Not seen in game light (Godot not run).
- Game: `LM.hero_rock(model, atlas, style, extra)` (landmark_kit.gd) draws every `*__rock*` mesh with `RockKit.atlas_material`
  (rock_baked.gdshader, the library's look) and falls back to RockKit's triplanar stone unlifted if the atlas is absent.
  moonbridge.gd: granite, rim 0.3, its 2x `rock_mat()` gone, a cool hero_fill light on the north face instead (ArchFill);
  stale header rewritten as built (pier, five flights of 20 x 0.29 m, humped crest, CHEST 29.39); the shaft cards' range 300 -> 900 m
  (they are the far signal). falling_mountain.gd: mossy granite, rim 0.3, `rock_mat()` (the second lift helper) gone; header (peak
  84, hero rock, far 1,600); the dead-code comments at :5 and :65 fixed.
- Backups of the old four GLBs: /tmp/fix07/bak/{moonbridge,moonbridge_far,falling_mountain,falling_mountain_far}.glb.

### Hermit's camp
- New `tools/blender/landmark_hermit_camp.py` -> `art/models/landmarks/hermit_camp.glb` (621 triangles after the 10x hook; origin at
  the fire's middle, where falling_mountain.gd `_camp` lays its fire): a ring of eleven dressed stones, a tripod with a chain and
  pot, a lean-to of forked posts, ridge and rafters under a hide sloping to the back, a bedroll and pack under it, a log seat, a
  woodpile on stakes, a drying frame hung with strips, an eating stone; `hermit_camp-colonly` from coarse boxes (seat, stone,
  woodpile, posts). falling_mountain.gd already places it (`LM.place(host, "hermit_camp", ...)`); nothing to wire.


### ART-14 interior props (23 models)
- New `tools/blender/props_rooms.py` (the props_square / props_camp pipeline: metric box UVs per set, vertex tone, the game's tiling
  sets timber / iron / cloth / daub / stone / wax, a `-colonly` box; pivot at the base centre; the wall ones' back at the origin, front
  +z as room_props.gd `plus` wants) -> art/models/props/: prop_bed_straw 320, prop_chest 302, prop_stool 148, prop_cradle 396,
  prop_pot_hearth 356, prop_crock_set 828, prop_herb_bundle 428, prop_rug_round 896, prop_rug_long 504, prop_candlestick 364,
  prop_toy_horse 708, prop_letter 100, prop_bookshelf 756, prop_loom 1,032, prop_spinning_wheel 572, prop_bucket 556,
  prop_cupboard 586, prop_cauldron 580, prop_sarcophagus 164, prop_urn 696, prop_censer 552, prop_altar_cloth 228, prop_cobweb 528
  (triangles). Exactly the file names room_props.gd CAT lists, so each fills in with no code change (its `resolve` takes the first
  existing candidate: prop_chest.glb now wins over crate.glb, prop_bucket.glb exists, prop_sarcophagus.glb over the plinth).
- Built with UMBRAL_REDUCE=0 and the reason is in the script's header: through the 10x hook the books, the chest's dome and the rug's
  braids collapsed to shards (my studio sheet /tmp/fix07b/pv/rooms_sheet.png before the rebuild); they are authored at a prop's
  budget (100-1,000). They are NOT in reduce_baseline.json: a later `reduce_glb.py art/models/props/*.glb` would cut them; skip
  `prop_*.glb` there.
- Bounds checked from the build's print (every one sits on y 0 or, the wall ones, hangs from it; the cauldron's legs and the
  sarcophagus's lid were wrong in the first pass and fixed).


### ART-11 duplicate textures (69 MB)
- New `tools/blender/glb_share_images.py` (plain Python): an image embedded in a GLB whose bytes an earlier file (sorted order)
  already embeds becomes an external glTF `uri` to the PNG the owner extracts (Godot imports every GLB with
  gltf/embedded_image_handling=1, so the owner keeps writing it, and its .import already has that texture's role: normal map,
  compression); a duplicate inside one file has its textures pointed at the first copy; the BIN is re-packed; the PNGs Godot
  extracted for the dropped images are deleted with their .import files.
- Run on art/models/r37e_*.glb and dwarf_*.glb (the only files with shared images, from a dry run over all 460+ GLBs; summit_pillar's
  two shared images were skipped: their owner mossy_platform.glb has no extracted PNG on disk). Result: r37e_hamlet 11 images, saltworks
  18, spire 14, works 16, dwarf_patron_a/b/c 15 each now point at r37e_cells_*.png / the first dwarf's; GLBs 69.0 MB smaller; 104
  extracted PNGs (+ .import) deleted, none named by any .gd/.tscn/.tres (git grep). Validated: every uri exists, every texture source
  and buffer view in range. Backups /tmp/fix07/dedupe_bak/.
- Check after the coordinator's Godot import (13:31; 101 "Unrecognized UID" errors, /tmp/uids.txt): every one of the 101 is the uid of
  one of the 104 deleted extracted PNGs (from their .import files in git HEAD: 104 uids, `comm` of the two lists leaves 0 others).
  They are printed in the import log's "Executing pre-reimport operations" step, before the reimport of the changed GLBs (the old
  imported scenes' dependency lists still named them); after it every changed GLB reports DONE and no "can't load image" line
  appears. From the files: no .gd/.tscn/.tres/.import/.material outside .godot names a deleted PNG or its uid (grep of both lists);
  the GLBs' .import files have `_subresources={}` (no per-texture settings); every external `uri` in the eight GLBs exists; the
  reimport re-extracted none of the 104 (none is back on disk), and the kept copies are there (r37e_cells_*.png 16, r37e_hamlet's own 5).
  So the models that used a deleted copy now load the owner's PNG through the uri. The errors should not repeat on the next import
  (not verified: I do not run Godot).
- Not done: the second half of the audit's fix, moving the r37e_* sets onto art/textures/r37_* (a material change in the East
  Marches' look; the shared copies already make it one texture each in memory). The dwarf_* files stay excluded from export.


### The visuals fixer's needs in my files (fix_08_visuals.md "Needs from others"; LL numbers from 08_visuals.md), each checked in code
- LL-29 far_detail.gd: FAR_TREE_END / FAR_CARD_END / CANOPY_BEGIN were read by nothing (grep: only streaming_quality.gd's own rows
  and a comment here): deleted, the comment points at StreamingQuality.canopy_begin(). (camp_dress.gd:132's FadeGuard.FAR_CAP is not
  mine: listed below.)
- LL-30 far_detail.gd: VIEW_FAR's "the fog has swallowed the world" now says the depth fog (atmosphere.gd FOG_END 520, FOG_CURVE 0.8,
  read there) is most of the way in at 420 m, not whole. (streaming_quality.gd:20 says the same: not mine.)
- LL-31 far_detail.gd: the canopy shell's baked teal "tops catch the moon" ramp ((0.03, 0.05, 0.05) -> (0.15, 0.24, 0.21)) is now a
  near-neutral olive value ramp, darker only at the foot (an occlusion term); the shell's material is lit, so the moon and the weather
  key it. canopy_shell.gdshader: the fine 0.6 m octave fades to its mean from 110 to 200 m and is not computed past it.
- LL-53 rock_kit.gdshader: the detail normal near only (18-30 m, as rock_baked); the moss's two albedo and three normal fetches only
  when there is moss (moss_amount > 0 for the world-up moss; the mesh's caps by COLOR.g without a fetch).
- LL-54 rock_baked.gdshader: the 6.7 cm lichen octave fades by the same `near` (to its mean), not computed past 30 m.
- LL-55 rock_kit.gdshader: the world normal by MODEL_NORMAL_MATRIX.
- LL-56: AO_LIGHT_AFFECT 0.15 in rock_kit as in rock_baked (both carry the cavity in the albedo as well). The other materials'
  shares (ground 0 now, bark, grass, leaves) are not mine.
- VIS-2 (rock_kit.gdshader:22 and rock_kit.gd material()): the old stone's blue tints (uniform (0.55, 0.6, 0.72); granite (0.6, 0.64,
  0.74), mossy (0.52, 0.58, 0.64), basalt (0.36, 0.38, 0.46)) are near-neutral greys now; the shader's x1.6 is unchanged (so the
  value stays the same).
- LL-59 landmarks/fall_sheet.gdshader: lit (no `unshaded`), roughness 0.18, specular 0.5, `self_glow` 0.14 of its colour: the one
  "lit plus a small glow" model of the vistas' veil fall (0.3) and the well's fall (0.12).
- LL-61 landmarks/fall_foam.gdshader: lit, a 0.12 self glow; the teal algae glints alone emit.
- VIS-13 landmarks/window_streak.gdshader: a ripple term (swells running out from the tower) opens and closes the streak across.
- LL-60 sky_chain/far_links.gdshader: the fade into the sky is a screen-space dither discard, not ALPHA (no longer the transparent
  pass; the links cast moon shadows again where their meshes allow); the emission capped at 1.1 (under the 1.15 threshold); the
  per-vertex inverse() replaced by the transpose over the scale squared (rotated, uniformly scaled links).
- LL-57 wonders/upward_falls/rise.gdshader: its alpha keeps half of what the depth fog would take (the same ramp as atmosphere.gd).
- Not mine (listed under Needs): landmark_glow.gdshader, unkindled_glow.gdshader (core/world/realm/), vistas/*, rift/plume, the
  Crystal Crust (realm_pois_east_marches.gd, VIS-9).


### From the world fixer (fix_06_world.md): MAP-11 and the Pit Hall's squint
- MAP-11 falling_mountain.gd `_camp`: the hermit camp model now exists (above). The page "fm_hermit" lay 0.55 m over bare ground:
  it is now on the camp's eating stone, `EAT_STONE` (2.2, 0.47, 1.5) in the camp's frame (the stone's top as landmark_hermit_camp.py
  builds it: centre z 0.22, height 0.48), as a modelled `prop_letter` (new, ART-14) with its inscription 5 cm over it. The birth stone
  "fm_birth" was a glint 0.9 m over the grass with nothing under it: a `lore_waystone` (1.84 m) now stands there, seated on the ground
  (WK.prop), its front (-z, as roadside/lore models lay them) turned to the pool (yaw = atan2(dx, dz) from the pool to the stone,
  checked against Basis(UP, yaw) * (0, 0, -1)), the words at 0.9 m on its face. Neither touches the cliff's rock, so the re-sculpt
  does not move them.
- The Pit Hall's squint (MAP-18): NOT done. The world fixer's own note makes it conditional ("if the view into the hall is wanted")
  and it needs both an oblique cut through ossuary_pit_hall.py's shell AND a passage plus the niche opened in oss_hall.gd (the world
  fixer's file). Its grilled niche stands for it now. Luke's call; the Blender half is ~1 h when wanted.


### ART-4 the triangle budget redistributed
- Raised where the eye judges a silhouette: the Moonbridge's rock 1,599 -> 18,000 and the cliff 2,948 -> 21,998 (hero, atlas: ART-1);
  the Titan variants at 3.5x (below); the room props at their authored budget.
- Cut where it is seen from afar or inside: `reduce_glb.py --planar` on reach_w_keep.glb Keep__hewn 103,608 -> 60,438 and
  reach_e_nave.glb Nave__hewn 97,223 -> 55,555 (the gates stopped them at x3.5 / x2 of the 10x target; backups /tmp/fix07/bak). Studio
  render old vs new side by side (/tmp/fix07b/pv/keep_cmp.png): the masonry reads the same.
- Not touched: rift_way.glb (87,789: 64% of its baseline, another seat's rift), r37_south_oak.glb (78,963, never in the baseline: a tree;
  "Flora is another agent's" in the umbral-blender skill), drowned_tower.glb's 212 treads (ART-12 below).

### ART-7 one more silhouette per family
- Titan gates: `wonder_titans.py` builds per-raid wardens: the henge's pair unchanged (spear upright; the shipped titan_warden_l/_r kept
  byte for byte from the backup), `titan_warden_hierarch_l/_r` (the spear snapped at 6 m over the fist with splinters, its head and
  the top of the shaft fallen across the plinth, the crest's back half gone) and `titan_warden_anchorhold_l/_r` (a greatsword held
  point-down on the plinth, a crossguard and pommel). Built unreduced, then `reduce_glb --factor 3.5`: ~1,700 triangles each (the
  default pair 1,195). titan_gates.gd `_warden_file` (first fixer) already picks titan_warden_<raid>_l/_r. The kit's invisible spear
  solid stays where the old spear was (24 m up: out of reach). Studio sheet /tmp/fix07b/pv/titans.png.
- Wardens' keeps (whole / broken crown / timber hoard) and the climb tower's facing: built (above). Hermit caches (3 models for 16) and
  the caves' one shell: not changed (caves.gd is the world fixer's; the caches are kit-built round 3 models: left).

### Hidden finds (Part II: the payoff cruder than its clues)
- props_rooms.py also builds props/hidden_find_mound.glb (246: a dug heap, the pit floor 0.22 under the game's chest at 0.25, a spade
  driven in, clods), hidden_find_stump.glb (372: a hollow stump, its mouth at 0.9 under the chest at 0.95, five roots) and
  hidden_find_ledge.glb (156: four stacked slabs to 1.22 under the chest at 1.32, the kit's own solid kept). hidden_finds.gd (first
  fixer) uses them when present and salts its kit cache with `modelled`, so a warm build rebuilds those finds. Nothing below y 0
  (GroundSeat seats the lowest point).

### ART-13 the Salt Ship
- salt_ship.py ww(): exponents 3.2 / 2.4 -> 2.0 / 1.7 (a finer entry and run); salt_ship.gd `_ww` the same (the keel's seating reads
  it; both say "change both"). The planks' tone jitter halved toward the timber's mean after finish (the checkerboard at 30 m).
  Built UMBRAL_REDUCE=0, then `reduce_glb.py --override w2c_cloth=1` (the sails stay 2,746 as they shipped) and `lod_chain.py` (daub
  LOD2 238 -> 179 under LOD1 181): timber 10,248 / 5,544 / 3,840, as shipped. GROUND -0.805, LOW -1.085 printed by the build. The
  plan narrows by ~8% at mid-length (top views old/new: /tmp/fix07b/pv/ship_cmp.png). (A first pass through the export hook gave
  timber 16,979 and sails 275: discarded.)

### ART-17 orphans: not deleted
- Checked each: props/lamp_pane.glb is built by props_lamps.py ("pane" look) and lamp_places.gd sets look "pane", but lamp.gd MODELS
  has no "pane" entry (not my file: wire `"pane": "lamp_pane.glb"` or drop the look); rune_slab, rock_a, rock_b are read by
  zz/asset_shot.gd (a tool shot) and built by props_stones.py; stair_column / stair_platform by tools/make_hero_props.py;
  import/stone_step_platform.glb by tools/make_summit_mage.py. Under 0.3 MB together: excluding them is export_presets.cfg's (not mine).

### ART-12 the Drowned Tower's stair and lean: NOT done
- 212 risers of 9.7 cm -> 110-120 at 17-18 cm and a 6-8 degree lean would move STAIR_PAGE, WINDOW and the causeway's reading points
  that drowned_tower.gd reads (the lean moves every point above the base): a model rebuild plus new constants, and a walk check in
  the game I cannot run. Left for a pass with Godot.

### ART-5 one stone family: partial
- Done: the landmarks' one EXPOSURE/RIM (LM.dress) for every dressed set at the Falling Mountain, the Moonbridge, the Drowned Tower, the
  Upward Falls and the Sky Chain (first fixer); the hero rocks on the library's rock_baked look (no private lift); the old RockKit
  stone's blue tints neutral (VIS-2, above); the Sleeper's tile from WK.TILE_COLOSSAL.
- Not done: one tile table imported by every Blender library and the lint. The libraries disagree today (masonry_lib hewn 1.9 m,
  w2_lib hewn 1.6, r37_west hewn default 4.0, r37_south_lib 3.2, mp_lib 3 x the game's 3); a shared table only changes models when
  each is rebuilt, so it is a rebuild of every masonry model and a look decision (which course height wins). Also WestKit.mat("hewn")
  (r37_hewn) vs W2's w2set_hewn for the same name: left, it would retexture every r37 model at once.


### Also not done (with reasons)
- ART-15: the broken lip is done (ART-1); rock steps inside the fall and a foam card following the curtain's foot are not (steps would
  stand through the ribbon curtains; the foot's foam is the sheet shader's `foot_foam` band, now lit).
- ART-16 (Hearthward's roof with 1 m slate cells): the audit did not identify the mesh and neither did I (no still of mine; Godot not
  run). Needs a look in the game to name it.
- The Moonbridge's and the Falling Mountain's treads (`__hewn` masonry, "pale ladders" in ART-1) are as they were: their tone and the
  10x cut were not changed, only the rock round them.
- region_dressing's 32-96-triangle signature props (sig_snare, sig_fallen_arch, sig_pews ...): not remodelled.
- Hermit caches' 3 models for 16 places, the caves' one shell: not changed (above).

## New / changed GLBs (triangle counts)
| File | Node | Triangles (before -> after) |
|---|---|---|
| wonder_wardens_tower.glb | Wardens__hewn / WardensCore / WardensFar__far | 5,772 / 181 / 24 -> 5,772 / 181 / 336 (iron 140 -> 71) |
| wonder_wardens_tower_b.glb (broken crown) | hewn / far | 5,622 / 24 -> 5,692 / 276 |
| wonder_wardens_tower_c.glb (timber hoard) | hewn / timber / far | 5,828 / 140 / 24 -> 5,906 / 437 / 384 |
| wonder_climb_tower.glb | Climb__hewn / ClimbCore / ClimbFar__far | 3,416 / 113 / 12 -> 3,416 / 226 / 216 |
| rocks/cairns.glb, stones.glb, basalt.glb | LOD1/LOD2 only | see above |
| landmarks/moonbridge.glb | Arch__rock (+ hewn 1,768) | 1,599 -> 18,000 (hero, atlas) |
| landmarks/moonbridge_far.glb | Arch__far | 540 -> 1,400 |
| landmarks/falling_mountain.glb | Cliff__rock (+ hewn, glow 2,404) | 2,948 -> 21,998 (hero, atlas) |
| landmarks/falling_mountain_far.glb | Cliff__far | 1,045 -> 1,600 |
| landmarks/hermit_camp.glb (NEW) | timber, iron, cloth, hewn | 621 |
| props/prop_*.glb (23 NEW) | see ART-14 | 100-1,032 each |
| props/hidden_find_mound/stump/ledge.glb (NEW) | | 246 / 372 / 156 |
| titan_warden_hierarch_l/_r, titan_warden_anchorhold_l/_r (NEW) | | ~1,700 each |
| reach_w_keep.glb | Keep__hewn | 103,608 -> 60,438 |
| reach_e_nave.glb | Nave__hewn | 97,223 -> 55,555 |
| props_w2/salt_ship.glb | hull plan, plank tone; LODs | 10,248 / 5,544 / 3,840 (as before) |
| r37e_hamlet/saltworks/spire/works, dwarf_patron_a/b/c | images only | 69 MB of embedded images now shared |
| props_w2 x7 (first fixer) | LOD1/LOD2 only | chain_span timber LOD1 6,176 -> 3,530 (copy), ashlar LOD1 1,305 -> < LOD0 |

## Needs from others
- realm.gd `_STATIC_CACHES` (not mine): add `"res://core/world/realm/wonders/r39/wonder_kit.gd": ["_wmat", "_prop_box", "_hewn"]`,
  `"res://core/world/realm/wonders/r39/wardens_line.gd": ["_pilot"]` (more below as found).
- realm_layout.gd:14 (world fixer): the BOUNDS comment still says "x -370..370, z -150..398"; the Realm is x -555..555, z -241.5..580.5.
- caves.gd (world fixer): line 125 `if bool(f.get("site", true))` never rejects (place_first's `site` is always false); delete
  the check, then place_first may drop the key.
- docs/r39/world_landmarks.md:355 still describes `WK.place` returning `site` (the function is gone).

- From the visuals fixer's list, NOT in my files: core/world/realm/landmark_glow.gdshader and unkindled_glow.gdshader, vistas/beacon_flame
  (LL-57: multiply alpha by (1 - 0.5 * pow(clamp((d - 30) / 490, 0, 1), 0.8)), as wonders/upward_falls/rise.gdshader now does);
  rift/plume.gdshader (LL-58: moon_dir_w), vistas/valley_mist, fall_spray (LL-61), realm_pois_east_marches.gd:745-762 (VIS-9),
  camp_dress.gd:132 (LL-29: StreamingQuality.far_cap()), streaming_quality.gd:20 (LL-30 comment).
- room_props.gd (interiors): nothing needed for the 23 new prop_*.glb (they are the CAT's own names). The audit's other two wirings:
  `bucket` -> props/prop_bucket.glb now exists (site_bucket_a.glb not needed); `chest` -> prop_chest.glb now exists (the w2 chests.glb not
  needed).
- realm.gd `release_caches()`: landmark_sound.gd `release()` and landmark_kit.gd `_soft` are never released (audit Part II
  landmark_sound :7,100-101): call `preload("res://core/world/realm/landmarks/landmark_sound.gd").release()` there and clear LM._soft.


## Godot import needed (new or changed files since the coordinator's 13:31 import, or changed import settings)
- New since 13:31: art/models/titan_warden_hierarch_l/_r.glb, titan_warden_anchorhold_l/_r.glb; props/hidden_find_mound/stump/ledge.glb;
  the reduced reach_w_keep.glb, reach_e_nave.glb, props_w2/salt_ship.glb (changed).
- Import settings changed by hand: art/models/landmarks/{moonbridge,falling_mountain}_rock_{n,m}.png.import now carry the rock
  library's params (cliffs_n/_m.png.import: VRAM, normal_map=2 "disabled" so the B channel (tone) is not dropped, high quality for _n);
  the 13:31 import had made them lossless with normal-map detection. If Godot does not reimport them on the params change, delete
  those four .import files and import again, then copy the params back.
- Earlier today (already imported at 13:31): the landmarks (moonbridge, falling_mountain + _far, hermit_camp), the four towers,
  the 23 prop_*.glb, rocks/basalt, cairns, stones, the r37e_*/dwarf_patron_* GLBs.

## Tests to run
- tools/run_tests.sh --quick, then (world tier) placement_test, placement_cache_test, nav_test, world_r30_test, world_react_test,
  world_sound_test, star_crater_test, upward_falls_quest_test, lamps_test, static_draws_test, interp_audit_test (the tests
  `tools/code_graph.py impact` lists for wonder_kit.gd, wonder_plan.gd, far_detail.gd and the landmarks), and zz/camp_tables_test (new,
  first fixer: CAMP_TABLES against core/enemy in the editor).
- zz/shader_check: rock_kit.gdshader, rock_baked.gdshader, canopy_shell.gdshader, landmarks/fall_sheet, fall_foam, window_streak,
  sky_chain/far_links, upward_falls/rise (all edited, none compiled here).
- tools/parse_all.gd (the coordinator's): landmark_kit.gd, moonbridge.gd, falling_mountain.gd, far_detail.gd, rock_kit.gd,
  salt_ship.gd, wonder_plan.gd changed after its last run.
- zz/free_shots --backface-audit --landmarks and --ground-audit at the Moonbridge and the Falling Mountain (new rock: holes, floating
  treads), the hermit camp, the three Titan gates, the hidden finds.
- A packed build: camps protected (wonder_kit CAMP_TABLES), placement identical to the editor's.

- The Moonbridge from the north (the Waiting Field) and at 130 m: bedded grey granite with ledges and joints, the same stone as the
  slabs at its feet, no pastel; the stair's ledges and the crest walk where they were (walk them: five flights, the crest, the chest's
  hollow). The ArchFill light on the north face (dim it if it reads as a lamp).
- The Falling Mountain from the road and from the pool: a peak over the cleft to ~84 m, the shelf's lip broken by fallen blocks either
  side of the lower fall, the curtains still in front of the face (no rock through the water); walk the terraces, behind the water,
  the cave path. The fall's water lit by the moon (no longer glowing white in an eclipse), the foam the same.
- The hermit's camp on the west bank: lean-to, tripod and pot over the game's fire, the letter on the eating stone; the birth stone on
  the east bank (a waystone facing the pool).
- Far range: the Wardens' towers past 150 m as their own silhouettes (merlons, the broken crown, the hoard), not navy cubes; the climb
  towers' fires visible from afar; the Moonbridge's beam to 900 m.
- The Titan gates: the Hierarch's wardens with a snapped spear, the Anchoress's with greatswords; the henge's unchanged.
- The Salt Ship: a finer bow and stern, planks without the checkerboard.
- The Sleeper at night: heat only at the heart, eyes, flue and hand; the rest cold stone with a moon rim.
- The Sky Chain: rust low, violet high, no seam and no bloom at the silhouette; the links shadow again.
- Rocks: old RockKit stone (the rift's, the Sky Chain's crag) grey, not blue; no lichen sparkle on far boulders.
- Interiors: beds, chests, stools, rugs, shelves of books, looms where room_dresser asks for them (their size against the 1.8 m wanderer).
- The East Marches buildings (r37e_*): their iron, salt, plaster and beam textures unchanged (now shared copies).
- The plunge pool's water on the pool, nothing at the world's origin (0, 0, 0).

## What to look at in the game
