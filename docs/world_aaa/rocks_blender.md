# The rock library: every RockKit rock authored in Blender (wave 1, 24 Nov)

Luke, 24 Nov: "start converting all models created with code to blender models, so they work better, are easier to upgrade,
and work better with weather effects". Scope: section 1 of `blender_conversion.md` (everything RockKit built). The game code
keeps RockKit's API (`boulder`, `cliff`, `slab`, `cairn`, `basalt_columns`, `collision_shape`, `spawn`, `material`,
`fade_material`), so its 27 callers keep their placements, scales, orientations, MultiMesh batching and visibility ranges.
Only where the meshes come from changed: the procedural builders are deleted.

## Pipeline

- `tools/blender/rocks/rock_shapes.py`: the generators. Each variant is a BASE form, remeshed to an even voxel mesh, plus a
  live sculpt stack (the HIGH). Base forms:
  - boulders and stones: a superquadric with plane-cut fracture facets, then chips, strata ledges and clefts;
  - slabs: tapered, chamfered, with vertical runnels, crowns broken, rounded or peaked, tenons on trilithon uprights, a sag on
    lintels;
  - cliffs: stacked beds of their own thickness and inset, split by joints, dipping, with ragged receding ends;
  - basalt: hex prisms with joints and chamfered tilted tops;
  - cairns: stacked stones seated into each other.
- The stack is Soften, Detail (subdivision, bake only), Erode (clouds), Cracks (Voronoi F2-F1), Pits and Grain. Feature sizes
  follow the rock's size through a coordinates empty per variant. It stays live in `art/blender/rocks/<family>.blend`: open a
  variant, push a modifier, rerun bake and export.
- `tools/blender/rocks/rock_families.py`: the families and variants (dims, style, LOD0 budget, tags).
- `tools/blender/rocks/rocks.py`: the stages, one per process, each through `tools/blender/rocks/stage.sh` (that is,
  `run_guarded.sh`):
  - `build`: LOD0 decimated from the high; every LOD0 of the family unwrapped together (even texel density, one atlas);
    LOD1/2 decimated from LOD0 (they keep its UVs); the hull (support points of LOD2 along 72 directions, hulled); the LOD errors
    measured (the 90th percentile vertex distance to LOD0).
  - `bake`: CPU Cycles, high to LOD0, cage from the measured error. Normal, AO (24 samples, a ground plane for the contact
    shadow), masks (cavity from pointiness, the moss macro mask, lichen colonies) and tone (strata bands, water-stain streaks),
    packed as `<family>_n.png` (RG normal, B tone) and `<family>_m.png` (R AO, G cavity, B moss, A lichen).
  - `export`: `<family>.glb` (nodes `<variant>_LOD0/1/2`, `<variant>_hull`; no materials) and `<family>.json` (tags, LOD
    errors, hull point counts).
  - `render`: clay lineup, game look per style, close-ups; night light, CPU Cycles, 1280 px.
  - `tiles`: the seamless stone surfaces, `art/textures/rocks/rk_<stone>_albedo.png` and `rk_<stone>_detail.png` (RG normal,
    B roughness, A height), 1024 px for 2 m, for granite, basalt, chalk, ash and moss.
    - `--scans DIR` grades them from CC0 photoscans (ambientCG): granite Rock030, basalt Rock058, ash Rock058 with its
      orange oxidation veins kept, chalk Travertine009, moss Moss002. Each is desaturated, levelled to the palette's value
      and hue-shifted, with its GL normal, roughness and displacement packed. The lead supplied the scans locally under
      Luke's approval; only the graded tiles are committed.
    - Without `--scans` they are synthesised spectrally: every field periodic (FFT-filtered noise, Voronoi on a wrapped,
      domain-warped jittered grid).
- `tools/blender/rocks/import_settings.py`: the atlases and tiles import as BPTC with mipmaps and no normal-map detection; the
  GLBs import without importer LODs or shadow meshes.

## Game side

- `core/world/realm/rock_kit.gd`:
  - Family templates: LOD0/1/2 are concatenated in one vertex buffer, each LOD its own index array.
  - A request picks the nearest proportions (log aspect distance, a quarter turn allowed, tags required or avoided, the seed
    choosing among the nearest four).
  - The mesh is built once per (variant, turn, style, 12 % size bucket) with the scale baked in: inverse-transpose normals,
    scaled tangents, LOD keys equal to the measured error times the scale.
  - The hull is scaled into a ConvexPolygonShape3D.
  - A missing family gives a box and a warning (a broken checkout only).
- `core/world/realm/rock_baked.gdshader`: the atlas (sculpt normal in tangent space, tone, AO, cavity, moss and lichen masks)
  over the stone tile, world triplanar, with a finer second read of the tile's relief near the camera.
  - Moss is the baked mask where the stone stands as modelled, plus whatever faces up in the world.
  - Styles are uniforms only (`RockKit.STYLE`): granite (cold blue-violet, teal lichen), mossy (emerald moss), basalt
    (blue-black, a little sheen), ash (soot, ember cracks in the deepest cavities of the hot macro regions), and chalk (pale,
    ochre lichen; ready for the downs, no caller uses it yet).
- `core/world/realm/rock_weather.gdshaderinc`: wetness, frost, `snow_cover` and `ash_cover` (new globals, eased by
  `weather_life.gd`). The old triplanar `rock_kit.gdshader` (the rift's own meshes via `RockKit.material`) takes the weather
  too.
- Warm-up: `world_warm.gd` draws `RockKit.warm_set()` (every family and style) plain and on a MultiMesh with colours, plus the
  fade twin, behind the loading cover.

## Families (50 variants)

| Family | Variants | LOD0 tris | LOD1 tris | LOD2 tris | worst LOD1 / LOD2 error | hull points | atlas, GLB |
|---|---|---|---|---|---|---|---|
| stones | 8 | 260-440 | 130-220 | 52-88 | 0.005 / 0.014 m | 27-38 | 1024 px, 277 KB |
| boulders | 10 | 1800-3800 | 756-1596 | 232-492 | 0.003 / 0.011 m | 42-64 | 2048 px, 1665 KB |
| slabs | 15 | 1200-3400 | 540-1530 | 180-510 | 0.007 / 0.024 m | 28-52 | 2048 px, 2010 KB |
| cliffs | 6 | 7500-11500 | 2850-4370 | 824-1264 | 0.019 / 0.054 m | 34-40 | 2048 px, 4056 KB |
| basalt | 8 | 1400-3704 | 700-1852 | 280-740 | 0.014 / 0.077 m | 23-41 | 2048 px, 1895 KB |
| cairns | 3 | 1500-1500 | 674-674 | 224-224 | 0.005 / 0.016 m | 27-39 | 1024 px, 387 KB |

- stones: round, angular, flat, wedge stones, 0.4-0.9 m (scatter and rubble; `boulder()` below 1 m in every extent).
- boulders: glacial rounded, fractured blocks, tabular slabs, a frost-split pair, an upright fang; 0.8-2.8 m.
- slabs:
  - menhirs (broken, rounded, peaked crowns) and trilithon uprights (5.5 and 6.8 m);
  - lintels (5.2 and 5.8 m), the henge leaner and the Ossuary's pit-wall slab;
  - cut blocks and a plate;
  - three flat-fronted grave and wayside slabs (`flat_front`).
- cliffs: six stratified modules, 7.4-12.2 m wide and 4.6-9.8 m high. Their ends recede, so a border line overlaps them;
  four variants per size, varied by yaw and scale.
- basalt: three column clusters (radius 1.6-2.4 m), the column wall (basalt `cliff()`), and four chunks (basalt
  `boulder()`).
- cairns: three stacks.

## Budgets and performance

- Budgets (LOD0): scatter stones 260-440 tris, boulders 1.8-3.8k, slabs 1.2-3.4k, cliff modules 7.5-11.5k, cairns ~1.5k;
  basalt clusters are their own prisms (the low IS the form, the high is them bevelled, fused and crumbled). LOD1/2 are
  authored by decimation in Blender (see the table for counts and measured errors).
- LOD selection is Godot's mesh LOD: each LOD's key is its measured geometric error (m, scaled with the mesh), compared
  in pixels against the viewport's `mesh_lod_threshold` (atmosphere.gd: 1.0 / 1.6 / 4.0 px by detail). Swaps happen under
  about a pixel of error, so they are invisible. Visibility ranges, fades and FadeGuard rules stay the callers' own
  (unchanged).
- Draw calls are unchanged: one mesh per (variant, turn, style, size bucket), shared by every instance and MultiMesh that
  asks for it. One material per (family, style): at most 6 x 5 materials plus the fade twins. The per-instance tint is the
  MultiMesh colour.
- Memory and leaks (Luke: "no leaks"):
  - Shared, never duplicated: one mesh per key, one material per family and style, one shape per mesh (the authored hull,
    scaled: no create_convex_shape at runtime, no GenCache writes).
  - A family's GLB is instanced once to read its templates and freed at once: its PackedScene and meshes are released.
  - Every static (`_meshes`, `_mats`, `_shapes`, `_lib`, `_hull_of`, `_fam_of`, `_fades`) is in realm.gd's
    `_STATIC_CACHES` and dropped with the night.
  - Textures: two atlases per family (2K: boulders, slabs, cliffs, basalt; 1K: stones, cairns), BPTC with mipmaps, plus
    five 1K tiles. About 1.4 MB a 2K BPTC map with mips: about 13 MB VRAM in all.
- CPU at load: a family's templates are built once (GLB load and array concatenation, a few ms). A new mesh is the
  template scaled with native PackedVector3Array transforms, plus one GDScript loop over the tangents: about 1-3 ms. The
  old builder took 5-25 ms per mesh uncached. The loading screen's world_warm draws every family and style (plain and
  instanced) so no pipeline compiles in play.
- Shader cost: 2 atlas reads, 6 tile reads (3 more for the near relief inside 30 m), 6 moss reads only where a style has
  moss (a uniform branch). Weather branches are on uniforms: a dry night costs nothing.

## Captures

Every family was reviewed at full size, first as Cycles clay lineups (rocks.py `--stage render --clay`), then in Godot
(`zz/rock_studio.tscn`: each family per style, close-ups, two boulders under each weather; night studio). What the reviews
caught and what changed:

- Stones and boulders read as blobs (2-3 cuts): more and deeper fracture planes, fewer lumps, and the sculpt stack's feature
  sizes now follow the rock's size.
- Bedding ledges folded into beaded rows: they are pushed along the normal with a broad lip, each bed has its own depth, and
  a remesh after the passes cleans any fold. The split boulder's cleft read as a zipper, so it is a real split: two halves
  wedged apart.
- The cliffs read as stacked masonry: beds run whole, their front edges bulge and recede, bedding planes wave, the face
  steps back as it rises, and the joint pass alone cuts the vertical cracks.
- The trilithon tenons read as tube caps: removed. Uprights and the wall slab were too regular: more lumps, a twist, a
  taper.
- In Godot the rocks were too blue and soft, because the bake holds a narrow band:
  - cavity 0.39-0.71 about 0.52: stretched in the shader;
  - sculpt normal about ±0.07: strength 1.6;
  - lichen 98th percentile 0.17.

  With the lichen lifted, it read as cyan polka dots, so lichen is now procedural (irregular patches on exposed faces,
  some ochre). The granite tile is neutral-warm (the moon brings the blue), and basalt is lifted a little.
- Weather (studio): wet darkens and glosses, snow settles on the tops with a broken edge, ash greys them, frost rimes the
  edges.

In the Realm (`zz/rock_shots.tscn`, windowed through `tools/run_capture.sh`):
- The night builds with every family present: 220 rock meshes (boulders 71, slabs 58, stones 50, cliffs 25, basalt 14,
  cairns 2), 17 materials, 220 hulls. The 747 border cliffs and spilled boulders are placed in 428 ms.
- The rockfall across the Pilgrims' Road at the east gate reads as stratified ledges with spilled boulders. Snow settles on
  the cliff tops and ledges.
- The first pass showed the library rocks as near-black masses beside the grass: albedo gain 1.6 (see the shader).
- Final stills (inspected at full size):
  - The Thorn Henge's trilithon gate (two uprights and a lintel in lichen-patched granite) reads before the ring of
    menhirs.
  - The rift rim's basalt tor stands out as columns against the burn.
  - Under snow, the east rockfall shows every bed's ledge and the spilled boulders. Wet darkens the face. Ash greys the
    tops only subtly on this dark stone.
  - The Downs' chalk stones sit pale in the turf.
  - A face turned from the moon stays dark at night: that is the lighting, and its forms show under snow.
- The review views aim at placed rocks found after the build: the border cliff nearest a way, a boulder before it, the
  henge's tallest stone and a rift tor, each from a bearing with a clear line of sight. The review camera takes the view
  back from a place's discovery cinematic.

## Still owed

- The baked lichen channel (atlas_m A) is unused since the lichen went procedural; a rebake could carry something else
  there, such as a wetness-run map.
- Ash cover is subtle on dark stone (grey 0.24): it could be lifted if the ash storms should read more on the rocks.
- The chalk style has its first caller: the Southern Downs' scatter (realm_flora.gd). Downs standing stones can take it
  too.
- The old `art/realm_cache/*` RockKit entries are stale (their generator changed): `zz/storage_cache.tscn -- --prune`
  removes them before the next bake.
