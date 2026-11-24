# Spread log (1.5x about (0, 33))

Per file: what was spread, what was left, why. Fires: the fire spreads, its facing point keeps its offset.

- core/world/realm/realm_bosses.gd: BRAZIERS + R34_FIRES spread (fire = sp, facing = new fire + old offset); CrossingFire left (Endgame.O2 local); oss_landing Rect2 left (OssFrame-local). Note: fires "4 m off a track bend" now sit 6 m off (offset x1.5 via sp), still beside the track.

Rule used throughout: tools/spread_coords.py's frames (Hearthward 30 stays; Glade, Well, siege/Hierarch, quarry, henge, Anchorhold, Spire, Ossuary move rigidly), otherwise sp. My helper /tmp scripts wrap that tool's `mp()` per literal so only anchor literals change.
- core/world/realm/realm_bosses.gd: BRAZIERS + R34_FIRES re-done with frames (Shrine fire moves with the henge frame, FieldFire with the Ossuary frame, AnchorFire with the Anchorhold); facing = new fire + old offset; CrossingFire (Endgame.O2) and the oss_landing Rect2 (OssFrame-local) left.
- core/world/realm/realm_pois.gd: POIS belfry/charcoal/almonry/spire centres sp (first Vector2 only; sizes, offsets, local floors left).
- realm_pois_deep_south / east_reach / east_saltmarket / hierarch / west_reach: slot-duplicate consts (BURNERS_C, HOLLOW_C, TOWER_AT, FIELD, FIRE, HEAD_C, PLINTH_C, RING_C, BARROW_C, ROW_C, MILE_C, HERON_C) and world look/facing targets spread; saltmarket handcarts = FIRE + offset; CHAIN_STAIR_FOOT = new chain-span centre + old offset.
- wonders/r39/chain_span.gd: the fixed crossing centre (-330, 20) -> (-495, 13.5); pylon/stair maths local.
- realm_pois_doubled_realm.gd: POIS "at" by frames, "face" = new at + old offset; the five lore-site centres by frames. Pad "half", search radii, approach offsets left.
- realm_pois_east_marches.gd: lamp_spire/saltworks/crust sp; saltmarket + HAMLET_FIRE shifted rigidly with the fire (+109, +32.5); the two pan fields, PAN_XS and rows shifted rigidly (+106 x, +67.5 z) together with the Salt-Works (scale_pilot works block) so the works keeps its relation to the Brine Road (spread x 212 -> 318).
- scale_pilot.gd: three rigid places, not spread: Weirford (+(-98, +20.5), the fire's shift: RECT, ARCH/OLD plots, mill, bridge, square, stall, lanterns, GATE_Z = sp of the March gate z = 84, mill window), Saltmarket hamlet (+(109, 32.5)), Salt-Works (+(106, 67.5), ROAD_X/ROAD_Z1/SPINE_X/FIELD_*_Z scalars too). Hearthward's HW tables untouched.
  NOTE for the lead: Weirford's town places are rigid about the Weirford fire's shift, so its inn/smithy slots ("weirford" SLOTS: fire -196,74; poi -190,60) must be computed from the same shift, not independent sp, or they drift ~4 m from the buildings.
- realm_pois_south_marches.gd: OAK_C and the shepherd fold target by frames (Ossuary frame); gate tree-clears = new gate + old offset.
- realm_pois_west_marches.gd: Weirford plots/bridge/mill/lanterns/clears rigid (-98,+20.5); sorrow shrine, camps, trebuchets, siege tower, fords by frames/sp; approach point = new shrine + old offset.
- realm_reaches.gd: ALL its data now in spread coordinates: MARCH_BOUNDS, REGIONS (rects x1.5, blob radius 24), SLOTS, PATHS, RIVER_ON, KEEP_C, CRATER_C, NAVE_C, TOWN_E/F, ARCH_Z, SCARP_Z, TORS, PEAKS. shape() reads the macro (region rects, sine/noise, the scarp's x edge) through u = unsp(p) in the OLD frame so hills widen; centre-anchored landforms (crag, crater, mere, flats, tors, peaks) read p. The lead must NOT sp these tables again when building RealmLayout.SLOTS/PATHS/REGIONS/RIVER, and shape() still takes the world (spread) p.
