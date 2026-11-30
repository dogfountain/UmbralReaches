# Fix 2, S3: realm sub-folders (lore, rift, wonders/star_crater shaders, land_q, lamps, flora)

Fixer S3. Worktree /home/claude/wt_code only. Godot and Blender NOT run (brief). Syntax by `gdparse`; typed-GDScript checked by hand.
Region checks for lore placements by a Python port of `RealmLayout.region_at` (/tmp/s3/regions.py; no edge warps, so a point within a
few metres of a boundary can differ from the game).

## Files

All 34 read in full, every line (none partly):
lore/: story_texts, story_readables, lore_index, lore_more, codex_store, chapel, cottage, cottage_detail, hearthward_square,
lamp_texts, landmark_texts, lore_barrels, ossuary_ground_texts, reach_towns_texts, south_marches_places, stone_props,
west_marches_places, west_marches_texts, wilds. rift/: chapel, pit, scorch, starlit_stone, threshold. lamps/lamps_kept.
land_q/: landscape_q, march_q, path_index_q, relief_q (frozen copies: read, comments left as the frozen record). flora/flora_cam.
wonders/star_crater/: corona, crystal, rays, thread (.gdshader).
Cross-read to check facts (not edited): realm_layout.gd REGIONS/paths/RIVER, realm_reaches.gd, landmark_sites.gd, endgame.gd,
quest_chains_bells.gd, lore_db.gd (bell canon, Edict II, PLACE_INFO), wonders/r39 (sleeper, hollow_king, chain_span, wardens_line,
hermit_caches, titan_gates), lore/rim.gd, scale_pilot.gd HW, village_props.gd, settle_hearths.gd, interiors.gd, docs/LORE.md.

## Findings

- story_texts.gd (header): "Forty-four readables": there are 53 plus 18 landmark texts. DONE.
- story_texts.gd:10,18: the Hierarch's Hand blurb and leaf i (the chapel, Act I) printed "Aurel": the name is the reveal held back
  until a great one is down (ST-7, `CineLibStory.aurel_who`). Blurb "the Hierarch's private book", leaf i signed "A." (as the ward and
  the dais step are). DONE.
- story_texts.gd:34,38: the Founder's Ledger called the moor's and orchard's bells "the Fog Bell" and "the Ash Bell"; their tasks
  (quest_chains_bells.gd) name them "The Wayfarer's Bell" and "The Harvest Bell". Titles now match. DONE.
- story_texts.gd:44: the Shut-Out Bell's leaf filed under Saltmarket; it stands at the Spire's foot (Stillwater, where the bell and its
  task's zone are). Region -> stillwater. DONE.
- story_texts.gd:76: "THE FIRST THREE WERE THE ORDER'S": Laud, Vigil and Ascent were cast before the great three (rim_three canon).
  -> "THOSE THREE". DONE.
- story_texts.gd:91: a third Tam (the glade's Tam Cooper, the Kindlers' Yard's Tam, the Reedmere's Tam) -> the Reedmere's is Nim. DONE.
- story_texts.gd:94-98: the Sleeper and the Hollow King stand in the Southwood (the_sleeper.gd / hollow_king.gd SITE) but their
  texts were filed under the Kings' Barrows and Fallowmere, and the Sleeper's said "THE REED-FOLK" (Reedholm, 700 m west): region
  southwood, "THE CHARCOAL-BURNERS" (the Southwood's people). DONE.
- story_texts.gd:104-105: the Chain Span is in the Lanternwood (chain_span.gd fixed pos (-495, 13.5)), filed under the Greyfell. DONE.
- story_texts.gd:103: "THE LAST TOWER IN THE EAST HOLDS THE WARDENS' CACHE": lighting all six pays once by toast (wardens_line.gd);
  no cache in the east tower. Reworded. DONE.
- story_texts.gd PLACES: ten readables stood outside their region (pre-spread spots): sh_hand_1 (Thornwood, not the chapel),
  sh_hand_3 (Thornwood, not the Crowns: now by Laud's frame), sh_glade_vow (63 m from the glade, in the Thornwood; now (-45.5, 38.5), clear of the burned cottage and the shrine's site), sh_thorn_axe
  (on the henge), sh_barrow_lodge (fen), sh_ossuary_stair (Waiting Field: now at the Ossuary's way in, title to match),
  sh_scratch_1 (inside Weirford), sh_scratch_6 (Lastlight). Moved into their regions on lanes/verges. DONE.
  sh_plinth_feet stands at the Plinth's feet but the Falling Mountain's circle names that ground: see Needs.
- story_texts.gd lm_hermit_*, lm_titan_*: one region ("moor", "henge") for texts set beside sixteen caches and five gates all over
  the Realm: the journal files them under one place. NOT DONE (needs a per-host region, a placer change for little gain).
- story_readables.gd:31: the 2 s tick reset with `= 2.0` and started at a fixed 1.5 s (brief rule): TickPhase.first/next. DONE.
- story_readables.gd:56: a ray that hit nothing (ground not streamed in yet) struck the place off for the session; only steep or
  water ground does now. DONE.
- story_readables.gd:83: a landmark was marked done before any of its texts stood: a miss left it bare for good. DONE.

- cottage.gd:189 (BUG, the biggest): in `_build_modelled` the fallback `return` stood one tab out of `if root == null:`, so it
  always returned right after placing the glb. Everything after it never ran for Hearthward's five modelled cottages: Maud's
  ("lit") had no window shafts, no window glow lights and no chimney smoke; no far stand-in was registered and the near model
  never faded (drawn at any range); no door steps (a door a step or more over the slope); no rubble round the ruined/burned ones;
  no water butt or log pile; the glb bodies kept their import layers. Indented into the `if`. DONE. (Checked: the revived
  rubble round hw_cobb lands at x >= -37.6, clear of the moved glade shrine's site x <= -38.8; Interiors.shaft lights are
  unshadowed; the restorations in village_props light only the dark cottages, so nothing doubles.)
- lamps_kept.gd:98-105: the ferryman's lamp walked x -236..-190 at z 14 for the Sorrow's west bank: that was the pre-spread
  river; the spread Sorrow runs at x ~-318 there (RealmLayout.RIVER), so no water was met and the ferry lamp and skiff were
  never built. Now x -350..-295 (and bails if the start is already wet). DONE.
- lamps_kept.gd:134: a debug print of the hunter's hide position on every build. Removed. DONE.
- lamp_texts.gd:7: the pilgrim asleep on the Downs says Weirford is "two nights south": Weirford is ~230 m north-west. "north". DONE.
- reach_towns_texts.gd:33: "Burl has fed her eleven winters": the Night was nine winters ago (LORE.md, every other text). DONE.
- west_marches_texts.gd:73: the Plinth's page called the colossus "its first Hierarch" while the statue's own collar reads AUREL
  (YA 340; the Order dates from YA 1). "its Hierarch". DONE.
- south_marches_places.gd:21: "A page weighted with a stone" (region well: "I have stopped going near the edge") had its four
  candidates at the Ossuary's south lip and 55 m east of the Well, 110 m from the edge. Now 23 m from WELL_C, 3 m back from the
  rim, all inside the Well's name. DONE.
- chapel.gd (lore):81: a comment claimed an east lancet "still has glass", lit: the apse faces west and nothing builds glass or a
  light. Comment corrected. DONE.
- hearthward_square.gd:156: "sacks ... against the east gable": one firewood stack at the west gable. Comment. DONE.
- wilds.gd:5: header gave the henge at (-72, -18) r 16 (pre-r34). Now HENGE_C and HENGE_KEEP. DONE.
- wilds.gd:61,95: the abbey bounds wall (~(4, -70)) and the fallen saint ((-75, -142.5)) stand in no named region (open meadow north
  of Hearthward and the Crowns' foot) though their texts are filed under the Thornwood. NOT DONE: moving built placements needs a
  look in the game (clear_of decides where they land).
- scorch.gd:5,25,36: comments from before the spread (RECT "x 236..370", "the Anchorholds' cells keep out of it", "nav seam
  (x 262)"): RECT is x 390..524 now. DONE (comments only; the field is unchanged).
- flora_cam.gd:12: process_priority -100 sent the camera's position from the frame before (the camera moves at 0 and cine/talk at
  1000): at a cut the trees picked their LOD from the old spot for a frame. 1001. DONE.
- star_crater/crystal.gdshader:79: a second `float band` declared inside the scope of the outer `band` (Godot's shader compiler
  treats a redefinition in a nested block as an error in the versions I know; renamed `fband` either way). And a duplicated AgX
  comment. DONE.
- star_crater thread/corona/rays: peaks over the 1.15 HDR threshold (1.3-1.84) are by design (07 audit). Left. NOT A CHANGE.
- rift/chapel.gd:48-49: `stone` and `ashlar` are the same material fetched twice. Cosmetic; left.
- threshold.gd `_watcher_mats` (static materials) are never released at quit (the "RID leaked at exit" pattern village_props
  avoids with release()). NOT DONE (a quit-time warning only; would need a hook in session_state.gd, not mine).
- codex_store.gd, lore_index.gd, lore_more.gd, lore_barrels.gd, stone_props.gd, cottage_detail.gd, ossuary_ground_texts.gd,
  landmark_texts.gd, west_marches_places.gd, rift/pit.gd, starlit_stone.gd, land_q/*: read; nothing found worth changing.
- story_texts.gd sh_rift_last: "the last bell's stone" stands on the crust 24 m below the Last Bell (rim.gd); its text ("cut off
  where the Stair broke") fits the crust. Left.

Counts: 30 findings; 26 fixed, 4 not fixed (lm_hermit/lm_titan regions, wilds' two unnamed spots, threshold static materials,
the Plinth's name: a Need). Not counted: comments left as they are in the frozen land_q copies, and the by-design bloom peaks.

## Needs from others

- core/world/realm/landmarks/landmark_sites.gd:52 (fallmtn region): add `"name_r": 30.0`. Its r 40 names everything within 32 m
  "The Falling Mountain", and the Empty Plinth (realm_pois_hierarch.gd PLINTH_C (-321, -172.5)) is 29.2 m from its centre: the
  Plinth's own feet, its page and its grave are named the Falling Mountain by region_at (banner, journal, encounter tier). With
  name_r 30 the mountain holds full weight to 24 m (its pool and falls), ~0.79 at the Plinth, where the Plinth's rect (1.0) wins.
  (The henge uses name_r the same way, MAP-14.)
- core/world/realm/wonders/r39/the_sleeper.gd:10: "SITE, in the Kings' Barrows" -> "SITE, in the Southwood" (SITE (225, 490.5)).
- core/world/session_state.gd (optional): clear `Threshold._watcher_mats` at teardown (a static Dictionary of materials).

## Tests to run

realm_lore_test, lore_codex_test, towns_test, wayside_test, placement_cache_test, village_test, hearth_test, lamps_test,
story_test, guide_test, opening_test, star_crater_test, flora_r34_test, static_draws_test, layout_r34_test, world_r30_test,
places_r34_test. (code_graph impact on cottage.gd, lamps_kept.gd, story_readables.gd, story_texts.gd, flora_cam.gd,
south_marches_places.gd; no zz test names my files directly.) `tools/lint.sh`: no LINT line from my files.

## What to look at in the game

- Hearthward: Maud's cottage (about (-20, 44)) now shows its four lit windows' shafts and glow, and chimney smoke; door steps
  where a cottage's door stood over the slope; rubble round Harrow's ruin and the burned cobb barn (west edge, by the glade);
  water butts and log piles by the whole ones. From 60 m+ (the meadow north, the road) the cottages should swap to their far
  meshes without a pop. This code path had never run: worth a careful look first.
- The Sorrow's west bank at z 14 (about (-328, 14)): the ferryman's lamp and the drawn-up skiff.
- Readables moved (each appears within 90 m): the Hierarch's leaf i on the chapel lane's verge (-96, 63.5); leaf iii by Laud's
  frame on the Crowns (-84, -203); the glade's ribbon vow at (-45.5, 38.5); the woodsmen's defaced notice in the Thornwood
  (-185, -5); the lay brothers' lodge-book by the east way at the Barrow Field (113, -68.4); the Ossuary plaque by the way in
  (-81.5, 203); the first and last road scratches on the verges at (-372, 81) and (370, 87).
- The Well of Echoes: the page under a stone 3 m back from the rim.
- The Star Crater's walking tops (fused glass bands) look as before (a rename only).
- Journal: the Sleeper's and Hollow King's texts under the Southwood, the Chain Span's under the Lanternwood, the Shut-Out Bell's
  leaf under Stillwater; the Founder's Ledger titles match the bells' tasks.
