# Audit 07: assets, landmarks, models, textures, materials

Auditor seat: assets, landmarks/wonders, models, textures and materials. Read-only. Godot and Blender were not run.
Evidence: the GLBs themselves (all 460 under `art/models`, JSON chunk parsed with `struct`: triangles per node, materials,
embedded images, bounds), the code that places them, `tools/blender/*`, the build log `/tmp/real/run_r3.log` (29 Nov 22:52)
and stills under `/tmp/real/` and `/tmp/out/`. Stills named `*_a.png` in `/tmp/real/audit/` are back-face audit renders
(ground drawn white, flora hidden, 29 Nov ~09:30, before the Drowned Tower model existed). `*_n`/`*_nf`/`*_g` stills are shaded.
Paths below are relative to `/home/claude/umbralreaches` unless they start with `/tmp`.

## 1. Verdict

The pipeline and tooling are better than the art they produce. In clay, the sculpted wonders (Hollow King, Sleeper) have
real form. In game light, the two signature landmarks added on 29 Nov (Falling Mountain, Moonbridge) read as decimated boxes in a
crumpled skin. They are drawn with a different rock shader from every boulder beside them, and the arch is lifted to a pastel blue.
The 10x triangle rule was applied evenly. So the hero silhouettes got the full cut (the arch's rock is 1,599 triangles) while two
landmark buildings kept 100k each, and 11 files now have LOD chains that grow with distance. At the far range, the six Wardens'
towers turn into untextured boxes, and the six climb towers vanish with their fires.
The Chain Span crosses flat ground, and only 4 of the 30 roadside scenes are ever built.
None of these needs new systems; most are S/M fixes in existing files.
Part II (line-level review) adds code defects with visible results:
- the plunge pool's water is built at the world origin;
- no camp is protected from the wonders' scatter in a packed build;
- the outcrops never reach the spread Far Reaches;
- the docks miss Stillwater's lake;
- the Titan fire bowls float above the obelisk caps;
- the Hollow King's cracks float off the trunk.
See "Top line-level findings" at the end.

## 2. Findings (most severe first)

**ART-1 (major): the Falling Mountain and the Moonbridge look cheap and do not match their brief.**
- What the player sees: the "mountain" is a dark, flat-faceted block with a ruler-straight shelf and thin pale sawtooth stairs.
  The arch is a periwinkle "n" whose speckle repeats evenly over 30 m, like crumpled foil. Neither reads as the "strong triangle
  silhouette seen from the road" or "a classic arch against the sky" that the brief asks for.
- Evidence: `/tmp/real/fm_studio.png` and `/tmp/real/mb_studio.png` (studio turnarounds); `/tmp/real/r3/fm_close_g.png` and
  `/tmp/real/r3/fm_path_g.png`; `/tmp/out/moonbridge.jpg`; `/tmp/real/r4/moonbridge_130_nf.png`.
  - The cliff is built from `_leaning_wall` slabs (`tools/blender/landmark_falling_mountain.py:119-124`), and its crest stops at
    62 m (`:43`). The brief asked for a peak 70-90 m over the valley (`docs/world_aaa/landmarks.md:13`).
  - Visual triangles: Cliff__rock 2,948 (FM); Arch__rock 1,599 plus hewn 1,768 (Moonbridge). For comparison, the summit platform
    spends about 800 triangles on each of its 112 decorative boulders (`mossy_platform.glb`).
  - Both rocks use the old triplanar shader (`rock_kit.gd:99-101`: "for meshes of your own that carry no library UVs") at
    0.32 repeats/m on 1024 maps (`rock_kit.gdshader:24`). The arch is lifted 2x (`moonbridge.gd:85-90`) and the cliff 1.25x
    (`falling_mountain.gd:73-78`).
  - The slab boulders 20 m from the arch use the library's baked shader (`rock_baked.gdshader`, 0.5 repeats/m, baked normal
    atlases) and read dark slate, not pastel (`/tmp/real/r4/moonbridge_130_nf.png`).
- Why it matters: these are the scale-1 anchors of the west and the south, and the first thing Luke judges. PROBLEMS.md:564-576
  records them as built. It does not judge their look.
- Fix (L):
  - Re-author both as sculpts, not remeshed boxes.
  - Exempt hero rock silhouettes from the 10x rule: budget about 15-25k triangles near, keep the authored `_far`, and bake the
    high-poly normal onto the low.
  - Draw them with the library's `rock_baked` path (`docs/world_aaa/rocks_blender.md`) so they are the same stone as the outcrops.
    Replace the 2x albedo lift with the rim and fill lights already in `landmark_kit.gd`.
  - Give the FM a true peak above the cleft (it has a V cleft and shoulders only, `landmark_falling_mountain.py:140-148`).

**ART-2 (major): the Chain Span is a 56 m chain bridge over flat ground.**
- Seen: the deck sags a metre or two over gently rolling land (`/tmp/real/audit/chain_span_130_a.png`, `chain_span_310_a.png`,
  `/tmp/real/r4/chain_span_220_nf.png`).
- Evidence:
  - The position is fixed (`core/world/realm/wonders/r39/chain_span.gd:33`, `(-495, 13.5)`; its comment still says "(-330, 20)").
  - The deck is set at the higher end's ground plus 1.2 m (`:39`). No terrain is cut under it (no stamp or terrace in the file).
  - The design promised "the deepest gulf" (`docs/r39/world_landmarks.md:42`).
- Why: a bridge to nowhere breaks belief faster than any texture.
- Fix (S-M): register a ravine under the span (10-15 m deep, about 20 m wide), the way the wonders already register terraces.
  Or move it to a real crossing of the Sorrow and shorten it.

**ART-3 (major): LOD chains that grow with distance (11 files).**
- Seen: at the LOD switch, detail is added rather than removed, and the silhouette changes.
- Evidence: parsed node triangle counts.
  - chain_span: `Span__w2s_timber_LOD1` 6,176 > LOD0 3,530, and `Span__w2s_ashlar_LOD1` 1,305 > LOD0 1,065.
  - Also bounty_post BountyBoard, village_lamps LampPost_A/B, weirford_cot_a/b hewn, salt_ship daub LOD2 > LOD1, summit_mage,
    shade CrownBone LOD2 > LOD1, rocks/basalt columns_01-03, rocks/cairns 02-03, rocks/stones 01-04 and 07-08.
  - Cause: `tools/blender/reduce_baseline.json` holds `Span__w2s_timber` 17,648 → now 3,530, but `_LOD1` 6,176 → 6,176. The
    reducer cut LOD0 and left the authored LODs as they were.
- Why: a visible pop at 110 m (chain_span `lod: [110, 300]`, `chain_span.gd:55`), and more triangles at mid range than up close.
- Fix (S): rebuild each `_LOD1`/`_LOD2` from the reduced LOD0, or drop the authored LODs and let the importer generate them. Add
  "LODn ≤ LODn-1" to `reduce_check.py`.

**ART-4 (major): the triangle budget sits in the wrong places.**
- Evidence (current triangles; baseline in `reduce_baseline.json`):
  - `reach_w_keep.glb` Keep__hewn: 103,608 (from 172,678, a 1.7x cut).
  - `reach_e_nave.glb` Nave__hewn: 97,223 (from 277,772).
  - `rift_way.glb`: 87,789 (64% of its baseline).
  - `r37_south_oak.glb`: 78,963. It is absent from the baseline, so it was never reduced.
  - `drowned_tower.glb` DrownedTower__hewn: 18,462, most of it in 212 interior treads (`landmark_drowned_tower.py:40`).
  - Against those: the Moonbridge's rock gets 1,599 and the FM cliff 2,948.
- The 10x rule's failure gates (`.claude/skills/umbral-blender/SKILL.md:76-84`) protected meshes the player sees mostly from
  afar or from inside, and let the hero silhouettes take the full cut.
- Fix (M): keep one per-landmark budget table, sized by screen size and silhouette. Planar-decimate the keep and the nave with a
  normal bake. Raise the hero rock (ART-1).

**ART-5 (major): one "stone" is drawn by at least six different systems.**
- Seen: stone looks like brick in one place, plastic in another, and painted in a third, even within one view.
- Evidence:
  1. OssKit triplanar boxes (kit masonry).
  2. WestKit `r37_*` sets (`west_marches_kit.gd:31-58`) on the landmark GLBs.
  3. W2's photoscanned `w2set_*` sets, which replace those for Weirford, the ship and the span (`core/world/props_w2/w2_models.gd:65-66`).
     So "hewn" is a different texture depending on the loader.
  4. The old RockKit (ART-1).
  5. The library's `rock_baked`.
  6. `sleeper_body.gdshader` (hewn at a 4 m tile, `:15`).
  7. Plus per-GLB embedded sets (`r37e_*`, `r37_south_*`, `reach_towns`, `oss_abbey`) and vertex-colour-only GLBs (`vista_*`,
     `rocks/*.glb`: 0 materials).
- The tile size is set script by script, so the same texture gets course heights that differ about 4x:
  - `masonry_lib.py:21` UV_TILE 1.9 m; `polish_lib.py:157` default 2 m; `r37_south_lib.py:417` 3.2 m;
  - `mp_lib.py:22` 3 m, then ×3 by `prop_mat` (`west_marches_kit.gd:70`) = 1 m; Sleeper 4 m.
- `landmark_kit.gd:26,58-62` tints only the three signature landmarks ×(1.18, 1.22, 1.36) and adds a rim of 0.7.
- New visual evidence:
  - The pastel arch beside dark library slabs (`/tmp/real/r4/moonbridge_130_nf.png`).
  - The flat brick bastion against the crag modules (`/tmp/real/g10/crag.png`). The bastion half is already in PROBLEMS.md:556-557.
- Fix (M):
  - One natural-rock path (`rock_baked`).
  - One masonry set per scale tier, with metres per course in a single table that every Blender library imports.
  - A lint in `tools/blender` that fails on a local tile constant.

**ART-6 (major): far-range stand-ins are boxes or nothing, while authored far meshes are thrown away.**
- Seen: dark untextured cubes on the horizon where the Wardens' towers stand. Climb towers 16 m tall, with a fire on top, blink out.
- Evidence:
  - `wardens_line.gd:106` calls `k.far(150.0, 0.08)`, which registers `FarDetail.hull`, a 10-triangle AABB box
    (`core/world/far_detail.gd:30-55`).
  - Each tower GLB ships its own `WardensFar__far` (24 triangles). `wonder_kit.gd:685-688` deletes every `__far` node at load.
  - The climb tower's `ClimbFar__far` (12 triangles) is deleted the same way. `climbs.gd:187` `commit(150.0)` then sets
    `visibility_range_end` 150 on every mesh, the Flames MultiMesh included (`wonder_kit.gd:800-807`). The doc promised
    "From afar: tower fires" (`docs/r39/world_landmarks.md:162`).
  - The cubes are visible in `/tmp/real/audit/the_sleeper_040_a.png` (right), `drowned_tower_130_a.png`, `chain_span_310_a.png`
    and `gate_henge_120_a.png`.
- Fix (S): register each GLB's own `__far` mesh with `FarDetail` instead of the hull. Leave the flames out of the range cull (as
  `far()` already does at `:709-713`).

**ART-7 (major): hero assets repeat.**
- Evidence:
  - 6 Wardens' towers come from 3 files of "the same keep, other courses" (`wardens_line.gd:22`). All three have identical bounds,
    11.9 × 17.2 × 11.9 m.
  - 6 climb towers are one GLB placed with `Basis.IDENTITY` (`climbs.gd:186`): the same model, facing the same way, all six.
  - 3 Titan gates are the same L/R pair (`titan_gates.gd:139`).
  - 16 hermit caches come from 3 models (`hermit_caches.gd:95,162`).
  - 7 caves share one shell, 22 × 8 × 39 m and about 6,400 triangles each.
- Why: along the Pilgrims' Road the player meets the towers in order a, b, c, a, b, c with the same silhouette.
- Fix (S-M): give the climb tower a yaw from its site now (S). Add 1-2 silhouette variants per family (a broken crown, a lean,
  a different height) (M).

**ART-8 (major): roadside stories are 4 of 30, and the 4 are primitives.**
- Evidence:
  - All 59 logs in `/tmp/real` print `WONDER roadside_tableaux: 4 scenes` (48 runs) or `5 scenes` (11 runs). `COUNT` is 30
    (`roadside_tableaux.gd:12`).
  - The scenes are boxes, tubes and beams on a 10 × 0.7 × 10 m stone slab (`:71`): the cart (`:88-107`), a box toll hut with a
    slab roof (`:146-147`), a cairn of five boxes (`:171-175`).
  - Modelled equivalents already exist: `props/lore_cart_broken_*.glb`, `camp_*.glb`, `sig_cairn_stack.glb`, `hw_shrine.glb`.
    Barrels and crates already use the models (`wonder_dress.gd:91-96`).
- Fix (S-M): find which test rejects the spots (the 60 m spacing, the `WK.span` relief of 1.5 m, or `site_hit` with a 7 m box at
  `:55-59`). Swap the primitives for the existing GLBs. Drop the square slab or make it a decal.

**ART-9 (major): the Sleeper does not read as a figure at night.**
- Seen: black lumpy tubes netted with orange seams (`/tmp/real/audit/the_sleeper_220_nf.png`). The same model in clay reads as a
  colossus with a hand and a crown (`/tmp/real/audit/the_sleeper_040_a.png`).
- Evidence: the seams are emissive lava (`sleeper_body.gdshader:76`). Luke has already rejected the orange once
  (`the_sleeper.gd:11-12`).
- Why: Pillar 2, "nothing glows for free", and the model's work is lost.
- Fix (S): mask the heat to the heart, the eyes and the hand's bowl. Let the hewn stone take the moon and a rim, so the anatomy
  carries the silhouette.

**ART-10 (minor): the Sky Chain changes material mid-air.**
- Seen: the near and mid links are rust iron. Above them the far links are an emissive violet, with a hard switch between the two
  (`/tmp/real/r4/drowned_tower_040_nf.png`, `/tmp/real/audit/the_sleeper_040_a.png`).
- Evidence: `far_links.gdshader:7,34,40` (sky_tint 0.34, 0.24, 0.62, emissive) and `sky_chain.gd:495-497` (rim_gain 4.0).
- Fix (S): carry `sky_tint` by height into the mid links' material, and lower rim_gain to about 2.

**ART-11 (minor): duplicate textures in memory and in the repo.**
- Evidence:
  - 109 extracted images under `art/models` are byte-identical copies (70.9 MB, md5). Each has its own `.import`, so each is its own
    texture.
  - The `r37e_*` iron, salt and plaster sets are copied 5 times (`r37e_cells/hamlet/saltworks/spire/works`), about 54 MB.
  - The East Marches load four of those files (`realm_pois_east_marches.gd:36-39`) and keep their glTF materials (`:210-222`).
  - Every GLB is imported with `gltf/embedded_image_handling=1` (extract), so 488 MB of embedded images are stored again as PNGs
    (repo and LFS size; see PROBLEMS.md R2).
- Fix (S): re-export `r37e_*` to the shared `art/textures/r37_*` sets, with no embedded images.

**ART-12 (minor): stair and scale details.**
- The Drowned Tower climbs 212 risers of 9.7 cm (`landmark_drowned_tower.py:36-40,165`: (20.8 − 0.2)/212), half a real step.
- Its 4° lean (`:32`) cannot be seen in `/tmp/real/ground/tower_sheet.png`.
- The Moonbridge's risers are 0.29 m (`landmark_moonbridge.py:56`), steep but walkable.
- Doors are fine for a 1.8 m wanderer: cottage 2.05 × 1.1 m (`cottage_kit.py:1102`), tower 1.6 × 2.4 m, tavern 1.6 × 2.6 m.
- Props are fine too: bench seat 0.49 m, table 0.8 m, barrel 0.86 m, crate 0.67 m (GLB bounds).
- Fix (S): 110-120 tower steps at 17-18 cm, and a 6-8° lean.

**ART-13 (minor): the Salt Ship reads as a barge.**
- Evidence: the plan form `ww()` keeps nearly full beam over most of the length (exponents 3.2 and 2.4,
  `tools/blender/props_w2/salt_ship.py:46-48`). The per-plank tone reads as a checkerboard at 30 m
  (`/tmp/real/audit/salt_ship_130_a.png`).
- Fix (S): use exponents of about 1.6-2 for a finer entry and run, and lower the plank tone jitter.

**ART-14 (minor): interior props are missing.**
- Evidence: 23 of the 55 files listed in `core/world/interiors/room_props.gd:21-71` do not exist: stool, cradle, pot, crocks,
  herbs, two rugs, candlestick, toy, letter, bookshelf, loom, spinning wheel, bucket, cupboard, cauldron, urn, censer, altar
  cloth, cobweb, bed, chest and sarcophagus. They are recorded in `missing` (`:85`).
- Two have models in the repo that are not wired in: `bucket` → `props/site_bucket_a.glb`, and `chest` → `props_w2/chests.glb`
  (it currently falls back to `crate.glb`).
- They are queued in `docs/world_aaa/blender_queue.md:16-18`.
- Fix: wire the two now (S); author the rest (M).

**ART-15 (polish): Falling Mountain finishing.**
- The shelf is one flat slab with a straight lip. The curtains are flat ribbons (`landmark_kit.gd:197-225`) with a straight white
  foam bar (`/tmp/real/r3/fm_close_g.png`).
- Fix (S-M): a broken lip, a few rock steps inside the fall, and a foam card that follows the curtain's foot.

**ART-16 (polish): Hearthward roof tile scale.**
- In `/tmp/real/hearth/h2_h.png` the roof in the lower right has slate cells about 1 m across, next to the fine shingles of the
  house opposite.
- I did not identify which mesh or material draws it (see Not checked).

**ART-17 (polish): shipping orphans, all tiny.**
- These are referenced by no shipping script and not excluded from export:
  - `props/lamp_pane.glb`, `rune_slab.glb`, `stair_column.glb`, `stair_platform.glb`, `rock_a.glb`, `rock_b.glb`;
  - `import/stone_step_platform.glb`;
  - `aaa/mannequin.glb` and `aaa/mannequin_wretch.glb` (used only by `tools/foe_reel.gd`).
- Together they are under 0.3 MB.
- The large unused files (`dwarf_*` at 4 × 4.8 MB plus their PNGs, `toad.glb`, `gothic_bay.glb`) are already excluded
  (`export_presets.cfg:11`). The skill file bans those two as level meshes, so leave them excluded and do not restore them.
- A set-name scan of `art/textures` found at most 29 unreferenced files (12.4 MB), some of them false positives
  (`people_%s`, `rk_%s`).
- So orphans are not where the build's weight is. Resolution is (PROBLEMS.md F2a).

## 3. Landmark by landmark

| Landmark | Placed (run_r3.log) | Built from | Visual tris near / far | Read (still) | Verdict |
|---|---|---|---|---|---|
| Falling Mountain | pool (-350, -152), l.155 | `landmarks/falling_mountain.glb`; old RockKit mossy ×1.25 | 5,351 / 1,045 | a block, not a peak; flat shelf; ribbon falls (`r3/fm_*`) | ART-1, 15 |
| Moonbridge | arch (0, 18.5, 326), l.159 | `moonbridge.glb` + `_ring` (470); old RockKit granite ×2 | 3,367 / 540 | a pastel crumpled "n"; stairs like pale ladders (`mb_studio`, `r4/moonbridge_130_nf`) | ART-1, 5 |
| Drowned Tower | isle (322, -2), l.157 | `drowned_tower.glb` (WestKit sets + rim tint), causeway (402) | ~23,300 / 136 | best of the three: reads as a tower, the lit window carries; faceted green island; no lean (`r4/drowned_tower_040_nf`) | ART-4, 12 |
| Sky Chain | l.140-145 | `sky_chain_anchor.glb` 8,744; link 400; crag from RockKit.cliff | — | strong icon; rust/violet seam; brick bastion (PROBLEMS.md:556) | ART-10 |
| Star Crater | (267, 202.5), l.151 | crater GLBs + glass 4,592 | — | reads: crystals, orb, salt (`audit/star_crater_040_n`) | good (PROBLEMS.md §11) |
| Upward Falls | l.146-150 | `upward_falls.glb` 8,959 / 140 | — | stepped block weir and column; grey still only (`audit/upward_falls_130_a`) | not judged shaded |
| The Sleeper | (225, 490.5), l.161 | sculpt 10,999 (from 110,000) + hearths 2,711 + kit | — | clay: strong; night: lava tubes | ART-9 |
| Hollow King | (321, 508.5), l.163 | sculpt 7,948 (from 79,986) + `hk_*` props | — | clay: good tree and stair (`audit/hollow_king_130_a`); night: a black cut-out (`audit/hollow_king_310_nf`) | minor: needs moon rim |
| Salt Ship | (396, 277.5), l.165 | `props_w2/salt_ship.glb`, LOD0 13,778 | authored LODs | barge plan, checker planks | ART-13; daub LOD2 > LOD1 (ART-3) |
| Wardens' Line ×6 | l.167 | 3 variants of one keep, 6,285 each | box hull | identical silhouettes; navy cubes far off | ART-6, 7 |
| Chain Span | (-495, 13.5), l.169 | `props_w2/chain_span.glb`, LOD0 15,399 | LOD1 > LOD0 | over flat ground | ART-2, 3 |
| Titan Gates ×3 | l.171-173 | `titan_warden_l/_r` 1,195 each; obelisks 140-184 | — | same pair ×3; 26 m (`audit/gate_anchorhold_000_a`) | ART-7 |
| Hermit caches ×16 | l.175 | 3 GLBs | — | not seen up close | ART-7 |
| Caves ×7 | l.187-194 | one 22 × 8 × 39 shell, about 6.4k each | — | not seen | ART-7 |
| Deep halls ×4 | l.181-185 | all kit boxes (`deep_halls.gd`: 51 box calls; `dungeon_kit.gd`) | fade 120 m | not seen | primitive by construction |
| Climbs (6 + 6) | l.201-203 | 1 tower GLB, unrotated | gone at 150 m | — | ART-6, 7 |
| Roadside stories | l.179: 4 of 30 | primitives | fade 140 m | — | ART-8 |
| Greyfell Keep, Nave | — | 111,972 and 105,328 tris | KeepFar 80, NaveFar 80 | not seen | ART-4 |

## 4. Missing and placeholder assets

- **Skipped at runtime:**
  - `art/models/landmarks/hermit_camp.glb` (`run_r3.log:154`; `falling_mountain.gd:103`). Already in PROBLEMS.md:576. The camp is
    a fire and an inscription.
  - 23 interior props (ART-14).
- **Stale docs:**
  - PROBLEMS.md:485-486 still says the FM and the Moonbridge are "not authored". :564-576 and the log show both built.
  - `docs/world_aaa/aaa_tracker.md:17` says "models not built".
- **Placeholder far meshes:** the Wardens' 10-triangle boxes, and the climb towers with none (ART-6).
- **Primitive-only builders:** roadside stories, deep halls, waterworks docks and bridges (`waterworks.gd`: 16 primitive calls,
  no GLB), wonder dressing ropes, banners, chains and strands (`wonder_dress.gd`).
- **Content short of its count:** roadside 4/30 (ART-8).
- **Terrain missing under an asset:** the Chain Span's gulf (ART-2).
- **Docks missing at the one lake with a landmark:** the dock search rects miss Stillwater (`waterworks.gd:19`; Part II).
- **Outcrops missing across the spread Far Reaches** (`terrain_outcrops.gd:72-76`; Part II).

## 5. What is good

- Strong tooling, ahead of most indie pipelines: `check_models.py`, the backface and ground audits
  (`zz/free_shots --backface-audit/--ground-audit`), `reduce_check.py`, splice-into-original (`glb_splice.py`) and studio shots.
- The Drowned Tower is a believable object, and its one lit window over black water is the best night signal of the new
  landmarks.
- The Hollow King's and the Sleeper's sculpts have real primary form in clay, and the spiral stair round the King reads at distance.
- Hearthward's square (`/tmp/real/hearth/h2_h.png`) holds up: cobbles, plaster and timber, a warm brazier, varied stalls.
- The three signature landmarks ship authored far meshes. Prop scale against a 1.8 m figure is consistent.
- Textures are VRAM-compressed with mipmaps throughout (PROBLEMS.md F2a). Shipping orphans are almost nil.

## 6. Not checked

- Anything in motion or at runtime cost: no game run. LOD pops, the far-hull swap and fades were inferred from code and stills.
- Shaded stills of the Upward Falls, Salt Ship, caves, deep halls, climbs, hermit caches, Watchers and the Greyfell Keep / Nave
  (only grey audit stills, or none).
- Whether `MeshMerge.merge_children` drops the importer's LODs on merged wonder meshes (`mesh_merge.gd:15-55` bakes without
  `with_lods`; no single-mesh case was traced).
- The source of the Hearthward roof's large slate cells (ART-16) and of a white box on the grass in the same still.
- Character, boss, flora and VFX assets (other seats). The `aaa/` folder is 620 MB; I did not judge it.
- The waymark props listed as missing in `docs/world_aaa/blender_queue.md:11-13`; their code gates were not traced.
- Texture orphans by runtime load: the scan was static (set names against code and GLB material names).

## What would most raise visual quality per hour

1. ART-6: keep the authored `__far` meshes and the far fires (S).
2. ART-3: rebuild the inverted LOD chains, and add the check (S).
3. ART-2: a ravine under the Chain Span (S-M).
4. ART-9: mask the Sleeper's lava to its heart and hand (S).
5. ART-8: fix roadside placement and swap in the existing GLBs (S-M).
6. ART-7: yaw for the climb towers, and one more silhouette variant per family (S-M).
7. ART-10: blend the chain's colour (S).
8. ART-1 with ART-5: re-author the Moonbridge and the Falling Mountain on the library rock, with a hero budget. This is the
   biggest single lift, but it is L.

---

# Part II: line-level review (Luke: "critique it on a line by line level")

Each file below was read in full unless the coverage table at the end says otherwise. Format: `file:line`, then the finding.
Tags: BUG (wrong behaviour), STALE (a comment or doc that contradicts the code), MAGIC (a number duplicated or out of step
with its source), DUP (copy-paste), PERF, NIT.

## core/world/realm/landmarks/

**landmark_kit.gd** (250)
- `:26` NIT/STYLE: the three signature landmarks get a tint of `(1.18, 1.22, 1.36)` and a rim of 0.7 that no other model has
  (see ART-5).
- `:55` BUG-risk: the set key is `name.get_slice("__", 1).get_slice(".", 0).get_slice("_", 0)`. A set named `w2s_timber` keys
  as `w2s`, so every `w2s_*` part would share one duplicated material and one albedo. That is harmless for today's landmark
  files, whose sets are single words (`hewn`, `ashlar`, `rock`).
- `:28`: the "not authored yet" print is the only signal that a model is missing. There is no `push_warning`, so a missing model
  passes every test silently (that is how `hermit_camp` stays missing; PROBLEMS.md:576).
- `:171-184` BUG (a trap the next item falls into): `card()` sets `global_position = at`, so `at` is a WORLD point. Callers that
  pass a local `Vector3.ZERO` put the card at the world origin.

**fall_water.gd** (184)
- `:99` BUG: `LM.card(h, "PlungePool", water, wm, Vector3.ZERO)` puts the 36 × 36 m plunge-pool water plane at the WORLD origin
  (0, 0, 0), not at the pool. `card()` sets `global_position = at`, and unlike the two other cards in this file (`:84-85`
  `LedgeSplash`, `:105-106` `PoolFoam`), nothing resets `.position` afterwards.
  - The pool's own water, its churn at the foot (`:96`, world coordinates), its caustics and its bio glints therefore are not where
    the fall is. What shows there is the river head's water and the foam card.
  - Not seen in a still: I did not find the stray plane. It may be under the ground at the origin.
  - Fix: add `wi.position = Vector3.ZERO` after `:99`, or make `card()` take a local position.
- `:18` MAGIC/DUP: `POOL_R := 13.0` repeats `LandmarkSites.POOL_R` (`landmark_sites.gd:29`).
- `:42` NIT: the roar reaches 230 m. The brief says "heard from 150 m" (`docs/world_aaa/landmarks.md:19`). That is more than
  asked, which is fine, but undocumented.

**landmark_sites.gd** (191)
- `:64-65` STALE: the lookout cave's map slot is `(-358, -190)`. The as-built cave (`falling_mountain.gd:34` CAVE_SHRINE (-13, 33.6, -30.3)
  in the fall frame `:94-96`) lies at about (-368, -180) in the world, 14-15 m from the slot. The cave was moved to the model
  (PROBLEMS.md:575) and the slot was not, so the map and compass pin is off by 15 m.
- `:51,54,57` DUP: the region centres repeat ISLE and ARCH_C as literals (`Vector2(322,-2)`, `Vector2(0,326)`). Use the
  constants so they cannot drift apart.
- `:25-27,121`: the "peak" is a land cone (SUMMIT_ADD 56 m, radius 64 m) on the 2 m height grid, and the model is only the cliff.
  This is why the mountain's top is a soft mound behind a hard-edged block (`/tmp/real/r3/fm_front_g.png`) (ART-1).
- `:171-172` MAGIC: the site rects are asymmetric (`60 × 56` with an origin at -30,-30; `48 × 40` with an origin at -24,-24),
  with no comment saying why.

**drowned_tower.gd** (131)
- `:98-101` LEAK: `Settings.changed.connect(func() -> void: ...)` is an inline lambda in an instance method, so it holds a
  reference to `w`, the RefCounted made in `build()` (`:47-49`). It is never disconnected.
  - Each Realm build (and each in-process Deeper Night rebuild) leaves one more connection on the Settings autoload, and keeps
    one DrownedTower builder alive for the whole session.
  - The toggle itself works, and the `is_instance_valid(mi)` guard keeps it safe once the card is freed.
  - This is the reference-cycle pattern `umbral-donts` ("Reference cycles") warns about, at a small scale.
  - Fix: `CONNECT_ONE_SHOT` does not fit here. Connect a method on the card's node (it dies with the night), or disconnect in
    `tree_exiting`.
- `:22-25` STALE header:
  - It says "origin at the island's south shore point (322, y -0.9, 7)" and "37 m long". The code starts the causeway at
    `ISLE.y + SHORE_R` = z 11.5 (`:76`, `SHORE_R := 13.5` at `:44`), which makes it about 32.7 m long to CAUSEWAY_FROM (318, 44).
  - It says pillars go "to -4 m". PROBLEMS.md:517 says 7.2 m.
- `:14-18` STALE header: the page recess "(-2.4, 10.4, 0.4)" and the window "(2.9, 21.6, 2.9)" contradict the constants at
  `:37-42` (STAIR_PAGE (-0.34, 10.95, 2.02), WINDOW (3.66, 21.4, 2.16)). The comment at `:35-36` admits it; fix the header.
- `:10` "LEANING 4 degrees": the lean is not visible in any still (ART-12).

**falling_mountain.gd** (107)
- `:5,65` STALE: "without it ... the model is skipped" / "no shrine, chest or candle until it is authored". The model exists
  (`run_r3.log:155`); that branch is now dead in shipped builds.
- `:19` header vs `:103`: the hermit's camp is a 6 × 6 m flat with a stone ring. The model is missing, so the player gets a fire
  and an inscription (`:102-104`). Known: PROBLEMS.md:576.
- `:13` vs the brief: the summit's shoulder is 62 m (also `landmark_falling_mountain.py:43`). The brief is 70-90 m.
- `:29` NIT: preloads `Inscription` and `RockKit` but builds the rock material inline (`:73-78`). That is fine, but it is the
  second copy of the "lift a RockKit style" helper; `moonbridge.gd:85-90` is the other, with different factors.

**moonbridge.gd** (138)
- `:9-17` STALE header: "40 worn steps ... 1.4 m wide ... one landing at y 15". As built, five flights of 20 risers of 0.29 m
  climb round the pier (`landmark_moonbridge.py:56`; PROBLEMS.md:566).
- `:34` vs `:16`: CHEST (5.5, 29.39, 0.6) against the header's hollow (5.5, 29.8, 0.6). The code comment explains the difference
  (the crest is humped); the header is stale.
- `:85-90`: granite × 2.0 / 1.98 / 1.92, a magic triple. PROBLEMS.md:573-574 records why. The result is ART-1 and ART-5.
- `:111-113`: the shaft cards range-cull at 300 m. The beam is the arch's far signal (header `:22`), so past 300 m only the
  beacon is left.

**landmark_voice.gd** (61)
- `:4` vs `:58-61` BUG: the header says "eased so it never steps". Only `_k` is eased. `_occ` is replaced outright every 0.25 s
  (`:55`) and multiplies the volume (`:60`), so a change of occlusion steps the level by up to `_occ` dB at once.
  - Worse, `Occlusion.db` returns 0.0 when its per-frame budget is spent (`core/audio/occlusion.gd:24-25`). A voice that loses the
    budget jumps to fully open for 0.25 s and then drops back.
  - Fix: ease the attenuation itself (`_att = lerp(_att, _occ, …)`), not the weight.
- `:36,46,51` RULE: the tick starts at `randf() * 0.3` and resets with `= 0.25` / `= 1.0`. `umbral-donts` "Periodic ticks"
  requires `TickPhase.first(self, P)` and `TickPhase.next(_t, P)`.
- `:42` NIT: `if is_inside_tree()` inside `_physics_process` is always true there.
- `:5-6` STALE: "heard from 150 m"; the fall's voice is given 230 m (`fall_water.gd:42`).

**landmark_sound.gd** (101)
- `:7,100-101` LEAK-small: the static `_cache` (three WAVs) has a `release()` that nothing calls. Nothing outside
  `core/world/realm/landmarks/` refers to this file except through `LM`, and `Realm.release_caches()` does not reach it. The
  ARCHITECTURE.md rule is that "engine-resource caches in world builders are released by Realm.release_caches()". The same
  applies to `landmark_kit.gd:17` `_soft`.
- `:94` NIT: the lap's two slap periods (3.1 s and 4.3 s) do not divide the 4 s loop (`:81`). The rhythm restarts at the seam
  every 4 s, and the 0.23 s cross-fade (`:82`) blurs but does not hide it. The roar and the hum are seamless (their periods
  divide the loop: `:71-72`).

**fall_sheet.gdshader** (59), **fall_foam.gdshader** (42), **moon_beam.gdshader** (36), **window_streak.gdshader** (29)
- `fall_sheet:37`, `moon_beam:22`, `window_streak:22`: PORTABILITY. `smoothstep(e0, e1, x)` is called with e0 > e1. GLSL and
  SPIR-V leave that undefined. It works on the drivers tested (lavapipe, Apple), so it is a risk on others. Use
  `1.0 - smoothstep(e1, e0, x)`.
- `window_streak:18` DEAD: `across` is computed and never used.
- `fall_sheet:12` NIT: `foot_foam` is never set by `fall_water.gd`. The default of 1 is used for both stages, including stage 1,
  whose foot is the ledge. That works, but it is implicit.
- `fall_sheet:2` + `fall_water.gd:57-71` NIT: two overlapping `blend_mix`, `depth_draw_never` ribbons per stage sort by object
  centre, so the veil and the sheet can swap order as the camera moves. Seen as a brightness flicker only at grazing angles,
  if at all. Not observed in stills.
- `fall_foam:36` NIT: `floor(TIME * 0.7)` re-seeds the glints every 1.43 s, so every glint jumps at once (a pop, not a twinkle).
- `fall_sheet:6`: the header's claim checks out. The brightest ALBEDO is about (0.86 + 0.385) × 0.78 ≈ 0.97 < 1.15 HDR
  threshold. Good.

## core/world/realm/wonders/r39/

**wonder_kit.gd** (951)
- `:240-251` BUG (export only, not run in an export): `DirAccess.get_files_at("res://core/enemy")` filtered on
  `fn.ends_with(".gd")`.
  - The export presets use `script_export_mode=2` (binary tokens, compressed; `export_presets.cfg:19,57,87`). In a pack, the
    scripts are listed as `*.gdc` / `*.gd.remap`, not `*.gd`.
  - So in the game Luke plays, no camp is protected: hermit caches, caves, finds, climbs and shore stones may land on camps that
    are protected in every editor and test run. The digest `protect_fp()` (`:213-219`) changes too, so the shipped placement cache
    never matches the tested one.
  - Fix: list the camp tables explicitly (a const array of preloads), or strip `.remap`/`.gdc` before the test. The same pattern
    exists at `core/world/night_life/world_warm.gd:79` (another seat).
- `:145,170,238` DUP/MAGIC: the four towns' circles (Reedholm, Fallowmere, Lastlight, Hearthward) are typed out three times as
  literal `Vector3`s. Make them one constant, read from RealmLayout's own town data.
- `:266` MAGIC: Saltmarket's protected centre (324, 129.5) differs from its POI anchor (323, 127.5)
  (`realm_pois_east_marches.gd:44`).
- `:142-165,358-455` DEAD: `taken()`, `place()`, `find()` and `find_any()` (about 115 lines) have no caller outside this file.
  Every builder now uses `place_first()` (caves, deep halls, sleeper, wardens, climbs, ship, hollow king), so `place()`'s ring
  widening and `site` result are unreachable. `docs/r39/world_landmarks.md:355` still describes `WK.place` returning `site` as
  live behaviour.
- `:352` NIT: `place_first` always returns `"site": false`, even when `sitebad` was 1. That is harmless only because no caller reads it.
- `:643` STALE: "Fades out past 45 m". `lamp()` fades from 38 m over 14 m, so it is gone at 52 m.
- `:912-914` BUG-risk (stale cache): the kit cache key salts the builder, `wonder_kit.gd`, `oss_kit.gd` and `wonder_dress.gd`, but
  not `site_props.gd` or `ground_seat.gd`. Yet `_prec` stores seated prop transforms (`:830,836,840-844`), and they are saved
  (`:951`) and replayed (`:940`).
  - So a change to the seating rule, or to a prop's GLB bounds (`_prop_box`, `:816-823`), keeps the old transforms on a warm
    build. Props float or sink until the cache is cleared.
  - Fix: add both sources (and `dungeon_kit.gd` for the halls, if `deep_halls.gd` does not pass it) to `fp()`.
- `:685-688`: deletes the GLB's own `__far` meshes (ART-6).
- `:800-807`: `commit(range_end)` puts every flame and halo MultiMesh on the same range as the walls. `far()` (`:709-713`) exempts
  them. The two paths disagree about whether "a fire is still a fire from afar" (`:670`). The climbs and the hermit caches use
  the first path.

**wonder_plan.gd** (69)
- `:45-47` PERF/NIT: every `--no-*` switch enters the placement key, including the ones that do not touch placement
  (`--no-lamps`, `--no-occlusion`, and so on). A test run with any such switch misses every family's cache and searches again.

**wonder_frame.gd** (8)
- DUP of `wonder_kit.gd:488-492` `frame()`. The header admits it. Make one call the other.

**wonder_dress.gd** (132)
- `:2-6` STALE: the header says every helper "adds boxes/prisms". Barrels and crates are GLB props (`:89-96`).
- `:111` PLACEHOLDER: the looters' camp bedroll is a 1.8 × 0.3 × 0.8 plank box, though `props/camp_bedroll.glb` exists.
- `:102-104` PLACEHOLDER: the fire ring is 7 kit boxes, though `props/wayside_fire_ring_a/b/c.glb` exist.
- `:130` BUG (visual): `crack()` jitters each point by a WORLD-axis offset up to ±0.5 m in x and z. Since it is not in the face's
  plane, crack segments leave the surface by up to half a metre. Its only caller is the Hollow King (next).
- `:125-132` NIT: a crack is a box centred on the face, so half of it stands proud. Cracks read as raised dark sticks, not grooves.

**hollow_king.gd** (347)
- `:340-342` BUG (visual): the six trunk "cracks" are laid at radius 7.1-7.2 m from the axis, at heights 6-27 m. The trunk's
  radius there is 6.5 down to 4.7 m (`PROFILE` `:33`, `_r()` `:45-51`), so the cracks hang 0.6-2.5 m in the air beside the bark.
  They are in the cached kit (`:67-72`), so they are in every build. Not picked out in a still: they are thin, shade 0.4, on a
  near-black trunk.
- `:343-347` BUG (visual): the bracket fungus is set at radius 7.0 → 6.4 at heights 4-18 m. From about 12 m up, each 0.7 m-deep
  box floats 0.3-0.5 m off the bark.
- `:28` DEAD: `CANDS` (5 spots) is never read. `:59` passes a literal `[Vector2(321.0, 508.5)]`, which is `CANDS[2]`.
- `:59` STALE comment: "fixed: in the Southwood at (214, 350)" gives pre-spread coordinates for (321, 508.5).
- `:11,14` STALE header: "30 short flights" (the code builds 28, `:182`), and "WK.find_any" (it uses `place_first`).
- `:197,253` and `:182-185` DUP/MAGIC: the stair height `0.3 + 28 × 1.08` is computed in three places. The 100°-160° gap for the
  stair's arrival is repeated at `:220`, `:258` and `:329`. Make one constant each.
- `:76` NIT: the acoustic box is ±5.5 m, but the hall's inner shell is 6.1 m in radius (`:97`), so the reverb drops near the wall.

**the_sleeper.gd** (243)
- `:24` DEAD: `CANDS` (4 spots) is never read. `:74` passes a literal `[Vector2(225.0, 490.5)]`.
- `:74` STALE: "fixed: it lies at (150, 338)" (pre-spread). `:10` STALE: "Placed by WK.find_any".
- `:84` NIT: `WK.region_at(mid)` is computed twice on one line.
- `:166-180`: the body material never sets `tile`, so the hewn texture repeats every 4 m (`sleeper_body.gdshader:15`), against
  1.9-3 m on every other hewn model. Its courses read twice the size of the towers' (ART-5).
- `:69,140` SCALE: the stair risers are 0.36 m, knee height on a 1.8 m wanderer.
- Cross-file SCALE (new, ART-12 extended): stair risers across the landmarks range 0.097-0.40 m.
  - Drowned Tower: 0.097 (`landmark_drowned_tower.py:165`).
  - Moonbridge: 0.29 (`landmark_moonbridge.py:56`).
  - Dungeon gate: 0.30 (`dungeon_kit.gd:443`).
  - Wardens' door stairs: 0.34 (`wardens_line.gd:251,256`).
  - Sleeper, Wardens' inner flights, climbs, Hollow King: 0.36 (`the_sleeper.gd:69`; `wardens_line.gd:286`; `climbs.gd:164,169`;
    `hollow_king.gd:204`, 1.08 m in 3 steps).
  - Deep hall descents: 0.40 (`dungeon_kit.gd:357`).
  - One table (for example 0.2-0.25 m) would make stairs read as stairs and keep the camera steady. The movement code's step-up
    limit was not checked (another seat).

**salt_ship.gd** (107)
- `:18` DEAD: `CANDS` is never read (`:63` passes a literal).
- `:59` STALE: "fixed: on the pans' eastern shore at (264, 196)" (pre-spread) for (396, 277.5). `:11` "WK.place_first on the Pans'
  eastern shore": the spot is fixed, not searched.
- `:36-48` DUP across languages: `_gun`, `_ww` and `_sec` copy `tools/blender/props_w2/salt_ship.py:42-56`. An edit of the hull in
  Blender silently desynchronises the keel seating (`:69-76`). Write the keel's lowest point into the GLB's extras and read it.

**wardens_line.gd** (306)
- `:116` MAGIC/BUG-risk: `signf(62.0 - c.y)` assumes the Pilgrims' Road runs straight along z = 62 for all six stations. The door
  faces "the road" only where that holds. Use the nearest point of `RealmLayout.PATHS`, which `path_dist` already knows.
- `:56` DUP/MAGIC: Saltmarket (324, 129.5), Weirford (-294, 90.5) and the Bellfall `Rect2(465.25, 95.25, 64, 38)` are literals here
  and again in `wonder_kit.gd:266-267`. Read the region rows.
- `:2` STALE: "a hundred metres apart". The stations (`:19`) are 106, 104, 252, 102 and 104 m apart; the 252 m gap is over Hearthward.
- `:11` STALE: "Placed by WK.find ... 30-45 m north or south of the road". The code tries fixed z rows {26, 104, 14, 116, 60} with
  `place_first` (`:54,91`).
- `:176-179` PLACEHOLDER: the two door braziers are 0.7 m iron cubes with a flame card on top. `art/models/brazier.glb` exists.
- `:214-230` PLACEHOLDER: the "cold pilot glow" is an unshaded 8 × 4-segment emissive sphere, a blue ball on six roofs along the
  road, faceted at any distance you can see it from. Use a soft card or the kit's glass.
- `:209` NIT: the "sooted from the beacon" weathering variant is fixed by index, not by whether the beacon is lit.
- `:208`: towers 1 and 4, 2 and 5, 3 and 6 are the same file (ART-7).

**wardens_cresset.gd** (83)
- `:44` UX: the prompt says "Light the beacon (3 of 6)" using the tower's index, not the count lit. Lighting tower 3 first reads
  as progress you do not have. Say "Tower 3 of 6", or use `lit_count() + 1`.
- `:71` BUG (player text): "the next stands to the east" when `tower_no < 4`, else "farther along the road". It ignores which
  towers are still dark, so after lighting 3, 2 and 1 in that order it points east at towers already lit. Pick the nearest unlit
  `tower_id` from `state().lit`.
- `:68-69` DEAD in practice: "The Line burns again." needs all six lit, paid, and this tower unlit, which `:52` rules out unless a
  save renames tower ids.

**titan_gates.gd** (179)
- `:99-100` BUG (visual, measured): the iron fire bowl on every second obelisk pair is a kit box centred at `g + h + 1.2`, 0.3 m
  thick, so its base is at `g + h + 1.05`. The obelisk models top out at `h + 0.88` (`titan_obelisk_5/7/9.glb`: 5.88, 7.88 and
  9.88 m, read from the GLB), so each bowl hangs 0.17 m above its cap, with a fire on it. Fix: `g + h + 0.88 + 0.15`.
- `:4` vs `:7` vs code STALE:
  - The header says "13 m outside the arena's gate"; the code starts at 30 m and steps to 90 m (`:40-45`).
  - "20 m tall to the spear tip" (`:4`) and "a spear raised to 22 m" (`:7`) disagree with each other. The kit's spear tip is at
    24.8 m (`:156-158`), and the model is 26.05 m tall.
- `:125,127` NIT: `_skirt` sets `k.kit.visual = true` twice. The second was probably meant to restore the caller's state. Harmless
  today, because every caller sets `visual = false` right after.
- `:37` NIT: the kit seed is `8100 + int(absf(c.x))`, so two raids with the same |x| would share a seed.

**climbs.gd** (238)
- `:62-65` DEAD: `bool(f.get("site", true))` never rejects, because `place_first` always returns `"site": false`
  (`wonder_kit.gd:352`). The only real site test is `:59`.
- `:163-164` SCALE: flight A climbs from the ground to 6 m over a 4 m run (z -8.4 → -4.4), with 0.36 m risers and treads of about
  0.22 m, a 55-60° stair. Flight B (`:169`) is about 31°.
- `:144,164` STYLE: the plinth and flight A are visible kit boxes (`stone_big`, OssKit triplanar), while the shaft, landing, flight
  B and deck are the GLB's hewn set (`:137-138` comment, `:186`). Two stone systems on one small tower (ART-5).
- `:10` STALE: "50+ m off every way (WK.find_any)". The code uses a 12 m way rule (`:51`) and `place_first`.
- `:186` and `:187`: one GLB unrotated for all six, gone at 150 m with its fire (ART-6, ART-7).

**hermit_caches.gd** (163)
- `:2,10,66` STALE:
  - "45-130 m off every way" and "40 m or more from the nearest way, 60 m from another cache": the code uses 12 m (`:70`) and
    45 m (`:73`).
  - "WK.taken": not called.
  - "fade out at 200 m" (`:9`): the code uses `commit(150.0)` (`:163`).
- `:2-3` vs `:163`: the "warm star over the heath that nobody put on a map" goes out at 150 m with the kit, and its light at 52 m.
  That is a short reach for the one thing meant to pull the player off the road.
- `:18` DEAD: `static var _ids` is never read or written.
- `:161` NIT: kinds 1 and 2 get a second, unlit 7-box fire ring from `Dress.camp(..., false)` beside the modelled ring
  (kind 2's own).

**terrain_outcrops.gd** (120)
- `:72-76` BUG (coverage): the search grid is hard-coded to x -346..360 and z -138..390, the r37 Realm's extents.
  - The Realm is now `BOUNDS = Rect2(-555, -241.5, 1110, 822)`, that is x -555..555 and z -241.5..580.5 (`realm_layout.gd:14`).
  - With `MARCH_BOUNDS` excluded too (`:78`), outcrops can only appear in a ring between the old Marches and the r37 edge. The
    spread Far Reaches (|x| > 360 and z > 390) never get a single scarp face. That covers most of the new ground the Falling
    Mountain, the Sleeper (225, 490) and the Hollow King (321, 508) stand on.
  - Fix: iterate `RealmLayout.BOUNDS.grow(-12)`.
  - (The comment on `realm_layout.gd:14` is stale as well: "x -370..370, z -150..398".)
- `:78` MAGIC: `Rect2(-24, -118, 48, 106).grow(70)` has no name or comment. In r37 coordinates it looks like the old rift or summit;
  the endgame now stands far north-east (ARCHITECTURE.md:47).
- `:5,7` STALE header:
  - "slope is 21-50 degrees": the code accepts 0.2-1.4, which is 11-54° (`:83`).
  - "14 m off every way": the code uses 12 m (`:97`).
  - "fades out at 170 m": the code uses 150 m (`:60`).
  - "keeps the trees off (RealmFlora.tree_clear)": that call was removed (docs/r39/world_landmarks.md:192).
- `:49-50` NIT: `SIZES[placed % 4]` and `cliff(placed % 8, …)` are locked together, so there are 8 distinct meshes per style, not 32.
- `:51` RISK (not verified): each face is sunk 0.5 m at its centre only. On a 1.4 slope a 3.2 m-deep face's downhill base edge
  stands about 1.7 m over the ground, unless `RockKit.cliff` carries a skirt below its origin. The ground audit
  (PROBLEMS.md:489-525) did not list outcrops. Check in a still.

**caves.gd** (322)
- `:125` DEAD: `bool(f.get("site", true))` (see `wonder_kit.gd:352`).
- `:15-16` STALE header: "60+ m off every way and 90 m apart (WK.find_any)". The code uses 12 m (`:109`), 55 m (`:114`) and
  `place_first`. `:14` "two flanking boulders (RockKit)" was replaced by the mouth model (`:17-19`).
- `:257` DUP: `_stalks` is passed the three chambers as a literal in a different order from `ROOMS` (`:28`). One source, please.
- `:250,295,316` PLACEHOLDER: the crystal glow (cave 0), the ember seams (cave 4: sixteen 0.1 × ~1.4 × 1.4 emissive slabs at
  u = ±7.8) and the fungus caps (cave 6) are flat emissive kit boxes inside a sculpted cavity. Whether the seams touch the
  sculpt's wall (the chamber is ±8 m) was not verified; no still of any cave interior exists.
- `:217-219` STALE: the `_mouth` comment speaks of moss strands that are no longer made.

**deep_halls.gd** (394)
- `:378-379` BUG (copy-paste): "kneelers" is `for i in 4:` placing four boxes at the same point, `d.p(-11.0, 0.25, 13.5 + 0.0)`.
  The loop index is never used, so four coincident boxes z-fight as one kneeler. It probably meant `13.5 + 0.9 * float(i)`.
- `:120` + `dungeon_kit.gd:30,272` LOG: `d.count.rooms` is only incremented inside `room()`, which runs only on a kit-cache miss
  (`:108-115`). Every warm boot therefore logs "0 rooms" for all four halls (`/tmp/real/run_r3.log:181-184`). Count from the spec,
  or store the count in the kit cache.
- `:37,46-47` DEAD: `_ids` is filled with every region id and never read.
- `:16,18` STALE: "Placed by WK.find_any near the door" (the code uses `place_first`). "its big meshes carry LODs": the landmark
  LODs were removed (`docs/r39/world_landmarks.md:200-201`) and the halls commit with a 120 m range only.
- `:176-180,222,233,343` PLACEHOLDER: every brazier in the halls is a 0.7 m iron cube with a flame card (`brazier.glb` exists).
- `:180,265-269,304-306,317,322-323` PLACEHOLDER: the furniture is all boxes: benches, the bed (a wood box with a "wax" mattress
  slab), the desk, the shelf, the long tables, the drying racks, the "nest of furs" (a wax box) and the "mirror" (a
  0.1 × 2 × 1.2 wood box).
  - The project has a catalogue of modelled interior props for exactly this (`core/world/interiors/room_props.gd:21-71`: table,
    bench, shelf, barrel, crate, lectern, sarcophagus, chandelier) that the halls do not use.
  - The halls are the most furnished interiors in the Realm, and the least modelled.

**dungeon_kit.gd** (460)
- `:7` STALE: "faded out beyond 200 m". The callers commit at 120 m (halls) and 110 m (caves).
- `:353-355` DEAD: `var bot := p(0,0,0) - fwd * 0.0` is overwritten on the next line.
- `:63-64` NIT: the comment for `MASONRY` is pasted onto the end of the `ROOTS` line.
- `:220-228` NIT: `flags()` has no null check on `module("FloorFlag")`. It is safe only because its one caller tests first (`:274`).
- `:357` SCALE: descent risers 0.4 m (ART-12).
- `:58-61`: the modular `ossuary_kit.glb` (WallBayA/B, FloorFlag, CeilBay, PierShaft) dresses the masonry halls. That is the right
  direction, and the same kit could replace the box furniture above.

**waterworks.gd** (234)
- `:19` BUG (placement data): the first dock search rect, `Rect2(276, 167.5, 92, 150)`, "the lake (the White Pans' water)", lies
  inside the White Pans region (`realm_layout.gd:316`, Rect2(240, 151.5, 147, 192)).
  - Stillwater's lake (`RealmLayout.LAKE_C` (309, -10.5), semi-axes 45 × 60, `realm_layout.gd:345-347`) is outside all three rects.
  - So the one lake with a signature landmark on it, the Drowned Tower, whose brief has "a moored punt", gets no dock.
  - `run_r3.log:199` prints "4 docks" against the header's nine (`:3`).
  - Fix: build the rects from `RealmLayout.LAKE_C`/`LAKE_R` and the Reedmere and Nave regions (`realm_reaches.gd:29,49`), or
    scan the water grid as `shorelines.gd` does.
- `:119-126` PLACEHOLDER: the moored rowboat is five plank boxes with tilted box sides, though `props/sig_boat_hull.glb`
  (4.1 m, 476 tris) exists.
- `:21,30-31` DEAD: `_ids` is filled and never read. The same copy-paste is in `deep_halls.gd:37`.
- `:136-137` NIT: `sgn_rail(j)` is a public helper whose name hides that it means `j < 4`.
- `:92` NIT: `o + d3 * 0.0`.

**hidden_finds.gd** (191)
- `:155-174` PLACEHOLDER/STYLE: the clues are modelled GLBs (`:186-191`, good), but the five finds they lead to are primitives.
  - The "buried" mound is a dark box and a moss box, with the spade a stick and an iron plate.
  - The hollow "stump" is an 8-sided kit tube, though `flora/ground_stump.glb` exists.
  - The "ledge" is four stacked boxes.
  - The payoff of the trail is cruder than the clue that pointed to it.
- `:11` STALE: "Tiers cycle wood, wood, iron, iron, reliquary (every 8th)". `TIERS` (`:22`) is wood, wood, iron, iron, iron, wood,
  iron, reliquary.
- `:13-14` STALE: "WK.taken" (never called).
- `:24,34-35` DEAD: `_ids` again.
- `:189` NIT: `_rng` is unused.

**ground_marks.gd** (199)
- `:13` DUP/MAGIC: a fourth hard-coded town list, with different radii again: Hearthward 36 here against 50 in `wonder_kit.gd:145`,
  Reedholm 32 against 42, Fallowmere 36 against 46, Lastlight 42 against 54. There is also a fifth town, (-205, 66) at r 28, that
  no other list has.
- `:7-8` STALE/MAGIC: "about 6,000 ruts and 2,500 puddles" triangles. A rut segment is 3 quads (6 triangles), so
  `run_r3.log:204` (6,478 segments) is about 38,900 rut triangles. `docs/r39/world_landmarks.md:163` says "~8,500 triangles total".
- `:136` NIT: rut vertices sit 4 cm over the ground only at each 1.5 m sample. On convex ground the strip's middle dips under the
  terrain, and with `depth_draw` disabled and alpha blending the rut blinks in and out along a crest.

**shorelines.gd** (183)
- `:31` BUG-risk (stale cache): the shore scan's cache key holds the *count* of registered sites, not their contents. A dock,
  ford or site that moves without the count changing keeps the old points, so reeds and stones stand on the moved thing until the
  cache is cleared. Hash the site rects (as `wonder_plan.gd:58` does).
- `:2-3` vs `:66` STALE: "every shore of the river, the fen, the mere and the pans". `:66` skips the whole old valley
  (`OLD_BOUNDS`), so the river and fen round Hearthward, which the player sees first, get no reeds, stones or wet band from this
  pass.
- `:6` vs `:120` STALE: "half sunk". Each stone is sunk `0.1 × s` of a ~0.44 × s-tall boulder, about a quarter.
- `:123-126` NIT: each wet-band patch is one 2.6 × 1.8 m quad pinned to the terrain only at its corners. Patches overlap at 3.5 m
  spacing with alpha 0.55 and no depth write, so overlaps double-darken and convex banks cut through them.

**region_dressing.gd** (283)
- All 35 `KINDS_MODELLED` (`:30-34`) have their `props/sig_<kind>.glb` (checked file by file). The kit keeps colliders with its
  visual off. That is a good structure.
- CHEAP MODELS (GLB triangle counts, parsed): several of the "modelled" signature props are box-count geometry.
  - `sig_snare` 32, `sig_bark_rack` 40, `sig_fallen_arch` 80 (a fallen arch in 80 triangles), `sig_scorch_post` 80,
    `sig_pews` 80 (four pews at 20 each), `sig_shield_pole` 96.
  - They are the props that define a region's identity (`:2-3`). At 40-96 triangles they are the same blocks the map audit
    replaced (`:17-18`, F28).
- `:21` STALE: "4-40 props per region by area ... (WK.span / WK.taken)". The code takes 6-30, one per 700 m² (`:75`); `taken` is
  not called.
- `:57-59` DEAD: the local `ids` is filled and never read.
- `:212-213` NIT: the trough's "glow" water slab is laid with the visual off (`:118`), so it never draws. The trough model's own
  water stands in, so the line is dead.

**kit_batches.gd** (222)
- `:32,112` RULE/PERF (build time): it reads `mm.buffer` when a MultiMesh has no `cpu_buffer` meta. `wonder_kit.gd:857-872`
  `_commit_props()` builds its prop MultiMeshes with `set_instance_transform` and never sets `cpu_buffer`. So every seated prop batch
  merged here is read back through a render-thread sync, against ARCHITECTURE.md:140-141 ("builders keep what they made: a
  MultiMesh built from a buffer carries it as meta `cpu_buffer`").
  - It runs under the loading cover, so it costs build time, not frames. Fix: record the transforms as a buffer in
    `_commit_props` and set the meta.
- Otherwise sound: the merge keys on host, material, format, shadow and range, and it regenerates LODs after the bake (`:58`).

## core/world/realm/wonders/ (the older wonders)

**sky_chain.gd** (680)
- `:221,231,238,463,329` STYLE (new evidence for ART-5): the lift by albedo is a pattern, not a fix.
  - The ashlar is (1.5, 1.5, 1.55), the hewn rock (1.55, 1.5, 1.42), the iron (1.5, 1.5, 1.55), and the near chain links
    **(2.3, 2.3, 2.3)**. The crag's library rock gets `albedo_gain × 1.5` on top of the library's 1.6, about 2.4.
  - With the Moonbridge's ×2 (`moonbridge.gd:89`), the Falling Mountain's ×1.25 and `landmark_kit`'s ×1.18-1.36, every landmark
    is brightened by a different albedo factor above 1. That brightens it under every light, the fires included, and makes it
    disagree with the stone beside it.
  - The night grade's darkness should be answered once (the grade, or a shared landmark fill light), not per material.
- `:227-230` STYLE: the "stone" set is a fourth rendering of rock: a `StandardMaterial3D` using the RockKit textures at 0.32/m,
  without RockKit's cavity, lichen or moss terms. It stands beside the crag's library rock (`:294-297`).
- `:494-497` vs `:462-468`: two link materials meet mid-chain, rust iron ×2.3 with a 0.7 rim against violet emission with
  rim_gain 4.0 (the shader's own default is 2.2, `far_links.gdshader:13`). This is ART-10's seam.
- `:5` LORE vs MODEL (NIT): "a chain of a thousand and nine links". The build has 55 (`run_r3.log:142`: 16 + 20 + 19). That is fine
  for lore, but the far links' fade into the vortex (`far_links.gdshader:8-9`, 150-470 m) is what sells it, and only 19 carry it.
- `:155,490` PERF (build time): `create_trimesh_shape()` and `get_faces()` are render-thread reads (ARCHITECTURE.md:133-135),
  under the cover only.
- Good: the clearance audit (`:171-206`), the crag answering Luke's "no transparency below", and the collision built as boxes
  rather than a trimesh of the model.

**star_crater.gd** (650)
- `:2` STALE: "south-east of Saltmarket". The crater (267, 202.5) lies south-WEST of Saltmarket's anchor (323, 127.5), with +z south
  as `moonbridge.gd:8` states.
- `:197-199,305-309,479-482` PERF-risk (pipelines): every glass material builds a fresh `Shader` from a code string
  (`crater_shaders.gd`).
  - `Shaders.CRYSTAL` is built twice (`:379` shards, `:413` ridge), so two shader resources carry identical code. Seven
    code-built shaders exist in all.
  - Shaders built from strings at run time are not `.gdshader` resources, so no material list or path-based warm-up can name them
    ahead of time.
  - Whether the loading screen's pipeline sweep reaches them was not checked. Make them `.gdshader` files and one shared material
    per kind.
- `:287` FRAGILE: the collision hull is found as "the next sibling after the mesh node" (`root.get_child(n.get_index() + 1)`). An
  import that reorders the nodes silently drops a piece's collision (`:364-365` then makes no body).
- `:531` NIT: both lights are named "StarLight"; the second is renamed by the engine.
- `:593-600` NIT: the hum is an `AudioStreamPlayer3D` with autoplay that never stops for the whole night. The landmarks' own voices
  stop beyond their reach (`landmark_voice.gd:48-52`); this one is the odd one out.
- `:575-584` good: every frequency (55, 82.5, 110.25, 660 Hz and the 0.25/0.5 Hz modulators) divides the 4 s loop, so it is
  seamless (compare `landmark_sound.gd:94`).

**upward_falls.gd** (293)
- `:13-14` STALE header: "x -207, z -18 (the weir) ... off weir_track (x -188) ... north of z -68" are pre-spread figures. The
  code uses CX -310.5, ZC -43.5 (`:23-24`).
- `:115-118,210` MAGIC: the four site rects and the clearance area are typed as world literals (`Rect2(-319.5, -58.5, …)`,
  `AABB(-343.5, …, -65.5)`) rather than built from `CX`/`ZC`. The audit boxes at `:284-288` are built from them. Move the weir
  and its sites stay behind.
- `:94-105` DUP: the same set-key extraction and tint-plus-rim dressing as `landmark_kit.gd:48-64`, with its own lift factors
  ((1.25, 1.3, 1.45) stone, (1.5, 1.5, 1.6) timber, rim 0.85). It is a fifth landmark with a private albedo lift (ART-5).
- `:176` NIT: `VotiveFlame` has `visibility_range_end = 60` and no margin or fade, so the flame pops off at 60 m while its light
  fades from 50 m to 64 m.

**upward_falls/water.gd** (286)
- `:142-211` DUP: `_soft_tex`, `_ramp`, `_pmat`, `_quad` and `_emitter` are a second copy of `landmark_kit.gd:100-167`
  (`soft_tex`, `ramp`, `quad`, `emit`). The only differences are the distance-fade numbers (1.5-4.5 m against 1.2-4.0 m) and that
  the copy does not use `TickPhase`. Call the kit's.
- `:271-286` NIT: both lights are named "CoolLight".
- `:11` DESIGN NOTE: the rising sheet is 100 m tall. In the grey audit stills (`/tmp/real/audit/upward_falls_130_a.png`,
  `warden2_060_a.png`) the column is the tallest object in view after the Sky Chain. It reads well as a far beacon.

## core/world/realm/rock_kit.gd (477)
- `:27` STALE (measured): the header's LOD0 budgets are ten times what ships. Measured from `art/models/rocks/*.glb` (LOD0 nodes):

  | Family | Header says | Measured |
  |---|---|---|
  | cliffs | 7.5-11.5k | 750-1,150 |
  | boulders | 1.8-3.8k | 180-380 |
  | slabs | 1.2-3.4k | 120-340 |
  | stones | 260-440 | 40-44 |
  | cairns | ~1.5k | 150 |

  - A 1,150-triangle cliff module is what the Sky Chain's crag stretches over faces of 18-22 m (`sky_chain.gd:274-284`), and what
    the outcrops stand on scarps. That is the "crumpled", faceted look behind ART-1, now in the shared library too.
  - The 10x rule (umbral-blender SKILL.md:76-88) fell hardest on the asset meant to break the Realm's soft dunes.
- `:423-429` BUG (runtime inverted LOD): a LOD is refused only when it has as many indices as LOD0. A LOD2 larger than LOD1 is kept.
  - From the GLBs: basalt `columns_01` (LOD1 372, LOD2 438), `columns_02` (350/417) and `columns_03` (238/282); cairns `cairn_02` and
    `cairn_03` (68/80).
  - Each of these draws more triangles at its far LOD than at its middle one. This is ART-3 carried into the engine.
  - Fix: refuse any LOD not smaller than the previous one.
- `:186-194` FRAGILE: the camera-fade twin is made by string-replacing `"void fragment() {"` in the shader's code. A reformatted
  shader (say, a brace on the next line) makes the replace a silent no-op, and the henge's stones then block the camera again
  (the MA3 fix).
- `:101` NIT: `material()` maps "chalk" to "granite" for the old triplanar stone, while the library has a real chalk style
  (`:49-50`). The Moonbridge's downs are chalk country, and its arch uses this old path (ART-1).

## core/world/realm/west_marches_kit.gd (220)
- `:116-126` STALE + PILLAR: `_sky_fill` is described as "a cool sky-bounce fill", but it sets a warm brown emission
  `Color(0.3, 0.21, 0.15)` × the albedo texture, at 0.07 (`prop_mat`) or 0.2 (`lit_mat`).
  - Every timber and slate prop therefore emits a little light of its own. "Nothing glows for free" (PILLARS.md:6), and the
    colour contradicts the comment.
  - If the intent is to lift crushed blacks, a cool tint (as the comment says), or the shared ambient, would not read as embers in
    the wood.
- `:3,168` STALE: the header lists five sets (stone / ashlar / timber / iron / wax); `place()` dresses ten (adding hewn, cloth,
  thatch, daub and slate).
- `:142` NIT: the warning says "r37_west_kit: no %s", the file's old name.
- `:37-38` vs `w2_models.gd:64-66`: `mat("hewn")` always loads `r37_hewn_*`, while W2 models prefer `w2set_hewn_*` (photoscanned)
  when it exists. Two textures answer to "hewn", depending on which loader placed the model (ART-5).
- `:146-152` NIT: the global transform is set twice when scaled. Harmless.

## core/world/far_detail.gd (lines 1-160 read; the canopy-shell half, 160-429, belongs to the flora seat)
- `:10-12` DOC encourages the placeholder: "For a landmark's own far mesh (a ~100-300 triangle silhouette of a tower, a wall, a
  statue): `var far := FarDetail.hull(aabb)`". `hull()` (`:30-70`) is a 10-triangle box, so the documented recipe produces the
  navy cubes of ART-6. Point the doc at authored `_far.glb` silhouettes and keep `hull()` as a last resort.
- `:74-81` NIT: the far material is lit, vertex-coloured, two-sided and specular-free. That is right for silhouettes, but every
  hull is one flat colour (0.16, 0.17, 0.2), so a far tower, ship and keep all read as the same slate box.

---

# Coverage table

"Read in full" means every line was read in this session. Partial reads say which lines.

| File | Lines | Read in full | One-line verdict |
|---|---|---|---|
| core/world/realm/landmarks/landmark_kit.gd | 250 | yes | Sound helpers. `card()` takes a world position, which is a trap; the key parse is fragile. |
| core/world/realm/landmarks/fall_water.gd | 184 | yes | **BUG: the plunge-pool water plane lands at the world origin (`:99`).** |
| core/world/realm/landmarks/falling_mountain.gd | 107 | yes | The model gate is now dead code; the hermit camp is missing; 62 m, not a peak. |
| core/world/realm/landmarks/moonbridge.gd | 138 | yes | Stale header (40 steps); ×2 albedo lift. |
| core/world/realm/landmarks/drowned_tower.gd | 131 | yes | A lambda on Settings that leaks per build; stale header numbers. |
| core/world/realm/landmarks/landmark_sites.gd | 191 | yes | The cave's map slot is 15 m off as built; duplicated literals. |
| core/world/realm/landmarks/landmark_sound.gd | 101 | yes | `release()` never called; the lap loop does not join at its seam. |
| core/world/realm/landmarks/landmark_voice.gd | 61 | yes | Volume steps despite the "never steps" comment; breaks the TickPhase rule. |
| core/world/realm/landmarks/fall_sheet.gdshader | 59 | yes | Capped under the HDR threshold; reversed smoothstep edges. |
| core/world/realm/landmarks/fall_foam.gdshader | 42 | yes | Glints pop every 1.43 s. |
| core/world/realm/landmarks/moon_beam.gdshader | 36 | yes | Reversed smoothstep edges. |
| core/world/realm/landmarks/window_streak.gdshader | 29 | yes | Dead `across` variable; reversed smoothstep edges. |
| core/world/realm/wonders/r39/wonder_kit.gd | 951 | yes | **Export-only BUG: camp protection empty in a pack (`:240`)**; about 115 dead lines; stale cache key. |
| core/world/realm/wonders/r39/wonder_plan.gd | 69 | yes | Irrelevant `--no-*` flags enter the key. |
| core/world/realm/wonders/r39/wonder_frame.gd | 8 | yes | Duplicate of `WK.frame`. |
| core/world/realm/wonders/r39/wonder_dress.gd | 132 | yes | Cracks jitter off the face plane; box bedroll and fire ring beside existing GLBs. |
| core/world/realm/wonders/r39/hollow_king.gd | 347 | yes | **Cracks and fungus float 0.3-2.5 m off the trunk**; dead CANDS; stale header. |
| core/world/realm/wonders/r39/the_sleeper.gd | 243 | yes | Dead CANDS; stale coordinates; 0.36 m risers; 4 m hewn tile. |
| core/world/realm/wonders/r39/salt_ship.gd | 107 | yes | Dead CANDS; hull formula copied from Python. |
| core/world/realm/wonders/r39/wardens_line.gd | 306 | yes | Road assumed at z = 62; cube braziers; a sphere for the pilot glow. |
| core/world/realm/wonders/r39/wardens_cresset.gd | 83 | yes | Misleading prompt index; "next tower" direction ignores state. |
| core/world/realm/wonders/r39/titan_gates.gd | 179 | yes | **Fire bowls float 0.17 m over every lit obelisk (measured)**; stale header. |
| core/world/realm/wonders/r39/climbs.gd | 238 | yes | Dead site check; a 55-60° flight A; kit and GLB stone mixed on one tower. |
| core/world/realm/wonders/r39/hermit_caches.gd | 163 | yes | Stale header numbers; dead static; the lantern pole's reach is 150 m. |
| core/world/realm/wonders/r39/terrain_outcrops.gd | 120 | yes | **The scan never reaches the spread Far Reaches (`:72-76`).** |
| core/world/realm/wonders/r39/caves.gd | 322 | yes | Dead site check; stale header; emissive-box dressing. |
| core/world/realm/wonders/r39/deep_halls.gd | 394 | yes | **Four kneelers in one spot (`:378-379`)**; "0 rooms" log; box furniture. |
| core/world/realm/wonders/r39/dungeon_kit.gd | 460 | yes | Dead line; stale fade distance; 0.4 m risers. |
| core/world/realm/wonders/r39/waterworks.gd | 234 | yes | **The dock rects miss Stillwater's lake**; box rowboat. |
| core/world/realm/wonders/r39/hidden_finds.gd | 191 | yes | Modelled clues, primitive finds; stale tiers. |
| core/world/realm/wonders/r39/ground_marks.gd | 199 | yes | A fourth town list with other radii; triangle count understated. |
| core/world/realm/wonders/r39/shorelines.gd | 183 | yes | Cache keyed on the site count; the old valley is skipped despite the header. |
| core/world/realm/wonders/r39/region_dressing.gd | 283 | yes | All GLBs present, but six are 32-96 triangles; stale header. |
| core/world/realm/wonders/r39/kit_batches.gd | 222 | yes | Reads `mm.buffer` because `_commit_props` never sets `cpu_buffer`. |
| core/world/realm/wonders/r39/roadside_tableaux.gd | 184 | yes | Places 4 of 30; primitives on a slab (ART-8). |
| core/world/realm/wonders/r39/chain_span.gd | 82 | yes | Fixed spot over flat ground; stale comment (ART-2). |
| core/world/realm/wonders/r39/sleeper_body.gdshader | 77 | partial (1-30, 76) | Lava everywhere a seam is; the default tile is 4 m. |
| core/world/realm/wonders/sky_chain.gd | 680 | yes | Albedo lifts up to ×2.3; a two-material seam; good clearance audit. |
| core/world/realm/wonders/sky_chain/far_links.gdshader | 42 | partial (uniforms, `:34,40`) | Emissive violet. |
| core/world/realm/wonders/sky_chain/cloth.gdshader | 26 | no | Not read. |
| core/world/realm/wonders/star_crater.gd | 650 | yes | Shaders built from code strings (CRYSTAL twice); fragile hull lookup; stale "south-east". |
| core/world/realm/wonders/star_crater/crater_shaders.gd | 314 | partial (outputs and render modes, by grep) | THREAD, CORONA and HALO peak at 1.25-1.6, over the 1.15 HDR threshold (bloom by design). |
| core/world/realm/wonders/upward_falls.gd | 293 | yes | Stale header coordinates; literal site rects; a fifth private albedo lift. |
| core/world/realm/wonders/upward_falls/water.gd | 286 | yes | Copies `landmark_kit`'s particle helpers. |
| core/world/realm/wonders/upward_falls/flow.gdshader, pool.gdshader, rise.gdshader | 59 / 50 / 89 | no | Not read. |
| core/world/realm/rock_kit.gd | 477 | yes | Header budgets 10× too high; runtime inverted LODs for basalt and cairns; fragile fade-shader patch. |
| core/world/realm/rock_kit.gdshader | 142 | partial (uniforms `:14-47`) | Not reviewed line by line. |
| core/world/realm/rock_baked.gdshader | 175 | partial (`:26-27`) | Not reviewed line by line. |
| core/world/realm/west_marches_kit.gd | 220 | yes | A "cool" sky fill that is a warm emission; stale set list. |
| core/world/far_detail.gd | 429 | partial (1-160) | Its doc recommends the box hull as a landmark's far mesh. |
| world/areas/ossuary/oss_kit.gd | 997 | no | Not read (only `stairs()` `:521-533` and the AO constants by grep). Another agent should sweep it. |
| tools/blender/landmark_*.py, props_w2/salt_ship.py, masonry/mp/polish/r37_south libs | (large) | no | Only the cited constants were read (`landmark_drowned_tower.py:32-60,160-185`; `landmark_moonbridge.py:44,56`; `landmark_falling_mountain.py:16-148` by grep; `salt_ship.py:25-68`; tile constants). |
| art/models (460 GLBs), art/textures (353 images) | n/a | inventoried by script | Triangles, materials, embedded images, duplicates, references and bounds (see Part I). |

# Top line-level findings (new in Part II, worst first)

1. `wonder_kit.gd:240` (export-only): no camp is protected in a packed build, because `get_files_at` + `.ends_with(".gd")` fails
   under `script_export_mode=2`. Placement in the shipped game is not the placement that was tested.
2. `fall_water.gd:99`: the Falling Mountain's plunge-pool water (churn, caustics, glints) is built at the world origin.
3. `terrain_outcrops.gd:72-76`: the outcrop scan uses r37 extents and never reaches the spread Far Reaches.
4. `waterworks.gd:19`: the dock search misses Stillwater's lake entirely (4 of 9 docks placed).
5. `titan_gates.gd:99-100`: the fire bowls float 0.17 m above the obelisk caps (measured against the GLBs).
6. `hollow_king.gd:340-347`: the trunk's cracks and fungus hang up to 2.5 m off the bark.
7. `deep_halls.gd:378-379`: four kneelers stacked in one spot (loop index unused).
8. `rock_kit.gd:423-429` + `rock_kit.gd:27`: inverted runtime LODs (basalt, cairns), and a header budget 10× higher than what ships.
9. `drowned_tower.gd:98-101`: a Settings lambda that leaks one builder per Realm build.
10. Stair risers range 0.097-0.40 m across landmarks; there is no shared stair table.
