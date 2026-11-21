# r39 perf regression since the fps pass (live checklist)

Brief: `docs/r39/briefs/perf_regression.md`. Branch `perf-regression` in `/Users/luke/UmbralReaches_preg` (from master 00f82b68).
Scratch `<S>` = the session scratchpad `perf_regression/`: `run.sh` runs one windowed tour in the clone through
`camps_perf/gd.sh` (the machine lock, a watchdog, a 20 MB log cap, the copy of Luke's save), HOME `keep:preg` (a copy of
the deployed run's HOME, so the same warm shader and pipeline caches); `table.py` compares PERF lines with the fps pass's
round-two table; `census.py` sorts a census; `final_table.py` the final set against both; `base/` the diagnosis logs,
`after/` the first after set, `final/` the final set (with the fps pass's build as a same-day reference).

Order (brief): name the cost (census, census-split, blame at the four views, one `--stress=2` tour), then build every fix
with no runs in between, then measure once (the same plain tour and `--stress=2`). No tests here (the lead runs the suite).

## State

- [x] diagnosis: `--census` and `--census-split` (with paths below the top level: `ThornHenge/HengeRaid`) at r_spawn_west,
      r_orchard_save, t_reedholm, r_downs_w_n; `--blame` at the four; one `--stress=2` tour; an `--attrib --stress=2` of the
      new pieces at the two worst views; `--hitches` at the four in the tour's order
- [x] fixes built (no runs between; a headless import for the new script's uid and a headless parse of every changed
      script, `tools/lint.sh` clean)
- [x] measured: the `--stress=2` tour and the plain tour (`<S>/after/`), round two, then the final set beside the fps
      pass's own build run the same evening (`<S>/final/`), and a census of both builds at the four views
- [ ] tests: not run here (the lead runs the one suite; the 86 tests `tools/code_graph.py impact` names for the changed
      files are listed in the report)

## The deployed run against the fps pass (the brief's table, `tour_final/tour_plain.log`)

The deployed run was paced at 120 fps by the display (23 of 48 views at 118-120), so only the CPU columns and the views
under the cap compare. Per view (fps pass -> deployed): scripts +0.08 to +0.42 ms everywhere, most where camps stand near
(r_spawn_west +0.42, r_orchard_save +0.36, r_downs_w_n +0.27), +0.15-0.24 in the towns and the Far Reaches; render CPU
+0.10-0.27 ms; draws +27 (t_lastlight) to +248 (r37_far_east). Tour means: scripts 1.65 -> 1.86, render CPU 1.88 -> 2.07,
draws 1310 -> 1448.

## Diagnosis (base runs, deployed code: `<S>/base/`)

### Draws (`census.log`, `census_split.log`, `census_deep.log`; visible draws + shadow draws of each part)

| part | r_spawn_west | r_orchard_save | r_downs_w_n | t_reedholm |
|---|---|---|---|---|
| CampDress (new: 77 camps, 733 props, 32 kits) | 66 + 18 sh | 150 + 2 sh | 105 | 66 + 38 sh |
| ThornHenge/HengeRaid (the briar wall, new since the polish) | 49, 495k tris + 162k sh | 69, 348k tris | 18, 75k | 10, 62k |
| Area_ossuary (the abbey) | - | - | 5 + 10 sh | 46 |

- **CampDress**: each 96 m kit drew its props as one MultiMesh per model part (crate, barrel, tent, rack... each part a draw):
  16-27 draws a kit in view, up to 25 more in the moon's shadow near the spawn. FadeGuard pushes their 150 m range to 225 m.
- **The henge's briar wall**: MeshStamp keeps only each module's full mesh (5.5k triangles), so every near arc in range
  (78 m, 117 m after FadeGuard's x1.5) drew its whole ~90k triangles: at the spawn the room was 28 % of the frame's
  visible triangles (495k of 1.79M) and 162k of the moon's 718k. Its floor litter (three batches of fallen stones, ~24 a
  shape) was cut by the post-build pass into 24 m cells: 35 batches of one or two stones (`census_deep.log`), the rest of
  the room's 49-69 draws with its 16 great stones.
- **The abbey**: one MultiMesh per module, each module five to seven materials: 35 draws wherever it is in sight
  (`Area_ossuary/Abbey` 33 at t_reedholm in `census_deep.log`).
- The east Marches (r37_far_east, +248 draws since the fps pass) see four camp kits at 30-37 draws each (133 in all).

### GPU (`stress2.log`: 2x2 the pixels, so the GPU sets the frame at every view)

Against the fps pass's `--stress=2` column (13 views): r_spawn_west 81.1 -> 74.5, r_orchard_save 69.4 -> 63.7, r_barrows
65.1 -> 58.6, r37_far_east 81.2 -> 76.1, t_fallowmere 79.0 -> 74.9, t_ll_road 66.2 -> 63.1, t_reedholm 77.4 -> 75.2,
r_downs_w_n 78.2 -> 76.4; r37_river (56.6 -> 61.6), r37_marches (72.8 -> 75.5) and fr_kings_barrows (58.7 -> 60.0) went the
other way, so about +-3 fps is a run's spread. The GPU's share of the regression is at the spawn, the orchard, the barrows
and the east Marches (5-7 fps at 4x the pixels, ~1-1.5 ms). All 48 views: mean 71.8 fps (the fps pass: 73.6 over 47).

The tour's path: in the deployed run and in this lane's runs alike the wanderer sticks at (-35.6, 2.5, 11.9) on the glade
leg and the thornwood and henge-foot legs are skipped (`PATH stuck`), so the path is shorter than the fps pass's and its
mean is not comparable with the fps pass's 154.6 fps; it compares with the deployed run's (same route, same stops).

### GPU attribution (`attrib_stress.log`: `--attrib --stress=2`, each piece switched off and on in three paired 2 s windows)

| piece | r_spawn_west | r_orchard_save |
|---|---|---|
| the bark's dither near the lens (four materials) | -0.02 ms | +0.04 ms |
| ThornHenge/HengeRaid (the room) | +0.62 ms | +0.45 ms |
| CampDress | -0.00 ms | +0.02 ms |
| Hearthward's far plume | +0.14 ms (3 m from it: nothing drawn, every pixel shaded) | +0.10 ms (144 m: full strength) |

At 2x2 the pixels (frames of 14-16 ms; the noise is ~0.05 ms). The bark's dither costs nothing measurable: left as it is.
The camp dress costs no GPU: its cost is draws (render CPU).

### Scripts (`blame_*.log`: each script's process + physics switched off and on in paired 1.5 s windows; noise ~0.05 ms a row)

Steady state, nothing new stands out: the top rows are the fps pass's own (villagers 0.21-0.28, the player 0.15-0.21, the
folk 0.13-0.20, the village 0.07-0.19, life director 0.09-0.13, unit frames ~0.11). New since the fps pass: the tour's own
PsoWatch (zz/pso_watch.gd, added by the shader-warm lane) 0.03-0.13 ms (mean 0.066) inside the stamped scripts of every view, staging
0.01-0.09, FadeGuard ~0.045 (as before). The blame's base (its first 1.5 s after the settle) reads 0.4-0.5 ms over the
same views' PERF lines.

The tour's order is what costs: the census runs stand ~30 s at each view before the next, and there the same code reads
r_orchard_save 1.95-2.10 ms of scripts (deployed tour 2.42), r_downs_w_n 1.81-1.87 (2.17), t_reedholm 1.90-1.95 (1.93), at
110-112 / 117 / 116-117 fps against the tour's 102.8 / 109.6 / 112.8. What runs in the seconds after an arrival lands in
the next windows: the build-ahead (staging.gd: every guardian, escort, elite and rare within 170 m of where the wanderer
stands, an ambush's risers within 110 m; 1.4-7 ms a build, only on frames under 10 ms, so at the heavy views it falls
behind and spills into the next view). `hitches4.log` (`--hitches=13` at the four in the tour's order) names them: in the
second after the first arrival the builder made the elites Old Sunk, the Brood Mother, Hobb, Lisle and the Briar Hart
(14.7-17.7 ms of scripts in each one's frame) and a dozen guardians' escorts (3-6 ms each), all within 170 m of the spawn
and none within its rise radius; the siege captain before the orchard; spitters and a wretch before Reedholm. Most landed
in the settle before a window, one in it (the Briar Hart: a 23 ms frame 0.25 s into the spawn's). The same four views read
2.83 / 2.35 / 2.12 / 2.36 ms of scripts there: run to run the same code moves 0.3 ms. The village's walk warm-up is not one of them: it is done during the load (289 legs,
28 ms of work over 4.7 s; it now says so, d4535de0).

## Fixes (each: what, why, commit)

- [x] P1 camp dress (b85f90d7, on 7f0b3e3d): each kit's props baked into one mesh a material and vertex format
      (`camp_dress.gd _merge_props`; the bake is `MeshMerge.bake_parts`, which `bake` now goes through), at the pieces'
      centre, its range as before (150 m, FadeGuard's 225), whole for the post-build pass; a part a merged copy could not
      keep (another vertex format) stays a MultiMesh. A kit was one MultiMesh per model part (up to 31); now at most six
      prop draws (cloth, iron, stone, timber, daub, ashlar), the glow, the flames and the halos (133 prop draws over the
      32 kits, from ~800). Camp dress runs after FinalSeat: nothing moves these again. Round two: each baked mesh gets a
      LOD chain (`MeshMerge.with_lods`, its compression kept) and is kept in GenCache under what went into it (0a80e514,
      bd708082)
- [x] P2 the henge raid room (9a768345): the floor litter one batch a shape (meta `chunked`: the post-build pass had cut
      each of the three into 24 m cells, 35 batches of a stone or two). The near arcs' generated LODs did nothing (see the
      first after set) and are taken out again in round two (9ec55351): the wall's own LOD is its far modules
- [x] P3 the Charnel Abbey (167bb15c): one mesh a material for the whole church (`oss_abbey.gd _merged`: each module's
      surfaces split out by `MeshMerge.surface_mesh` and baked by material; the lit panes keep the kit's glow shader),
      ~45k triangles, no shadow as before, whole for the post-build pass: 35 draws -> 12. Round two: with a LOD chain,
      kept in GenCache
- [x] P4 Hearthward's far plume (f1e757f8): hidden while the camera is inside 34 m of it (its shader fades it in from
      35 m: it added nothing there, but at the spawn its 26 x 90 m card ran two noise stacks over a third of the screen);
      the card's pixels past |x| 2.01 across the column skip the noise (their density is 0 whatever the noise: the same
      picture, about a third of the card's pixels)
- [x] P5 the heat haze (d502330f): ended at 197 m (the shader's 150 m reach plus the sheet's half diagonal: past it no
      pixel adds anything), FadeGuard told it is already scaled; the screen copy without a mip chain (it reads level 0)
- [x] P6 the build-ahead by pace (d652e0dc): a guardian, elite or rare is built ahead within its rise radius plus what the
      wanderer covers in 6 s at the pace of the last looks (30 m at least; a jump of 30 m in a look is a teleport, not a
      pace; at most BUILD_R as before), an ambush's risers within its ring plus the same lead; a guardian built ahead
      still gets its whole escort. A ride builds ~90-115 m ahead as before; standing or walking ~30 m. A staged foe woken
      by a call (sleep() shows a body) is hidden again
- [x] P7 the kits' batches after FinalSeat (e8d83293, `kit_batches.gd` from `realm.gd`): every WonderKit's modelled props
      (`Prop_*` in `final_seat`: the region signatures, the wonders' pieces) baked by material, format, shadow and range per
      kit with the batches' metas and groups; the landmarks' unranged Flames and FireHalos batches gathered into one
      MultiMesh a kind, card and 256 m cell under `FarFires` (two batches a landmark to the horizon before); both whole
      for the post-build pass. Small: 2 prop draws and 6 fire batches fewer over the Realm (few kits hold two batches of
      one material). Round two: the baked props with a LOD chain
- [x] P8 harness (397b6553): PsoWatch runs after the tour's last stamp, so the scripts the tour reports are the game's
      again (the watch's 0.03-0.13 ms was in them since the shader-warm lane; the fps pass's numbers never had it)
- [x] harness (af87c431, d4535de0): `--census-split` with paths, `--attrib` switches for the new pieces; the village walk
      warm-up prints its cost
- [x] the bark's dither: left as it is (no measurable GPU cost, above)
- [x] P9 the camps' fires across the kits (5932eea1, 82bf4fcb, 2f080594; built after the final set at the lead's word, not
      measured here: the lead runs the suite and the tour). Each camp kit drew its flames and its halos as two batches of
      its own, ranged 380 m (400 after FadeGuard, a 20 m fade) from the centre of each batch's box, so every kit within
      ~400 m was two draws (most of the CampDress rows left in the census, and of its moon-free draws from a rise). Now
      camp dress takes each kit's fire cards before its commit and `KitBatches.batch_ranged_fires` gathers them into one
      MultiMesh a kind, card and 384 m cell under `CampDress/Fires`. Each card keeps its own kit's range: the candle flame
      and halo shaders have instance uniforms `far_end` / `far_band` (0: off, every other batch and candle as before; the
      flora's `fade_end` is the precedent) and the custom data holds the point that kit's batch measured from (its box's
      centre, computed the way the engine makes a MultiMesh's box), so a card draws whole to 400 m from it, fades over
      400-420 m and draws nothing past (a quad of no area), the same distances the batch's range had. The batch is culled
      whole (no engine fade, FadeGuard told by meta `fade_end`) only once every card in it is past its reach. One note: if
      the engine's self fade measured its alpha from the node's origin (the kit hosts stand at the world origin), the old
      cards drew whole to their 420 m cut; now they dim over that last 20 m to the same 420 m (the camera's far plane
      is 420 m too). The flicker phases follow the instance order, so a fire's flicker phase changes, not its rate.
      The landmarks' unranged `FarFires` cells grow from 256 m to 384 m to match (no range: only the frustum culling is
      coarser). Expected: the camps' fires from ~2 draws a kit in reach to at most 2 a cell in view (about 10-30 draws fewer
      from a rise, a few from the `FarFires`); `tools/parse_all.gd` 1024 scripts, 0 bad; `tools/lint.sh` clean

## The measurement

### First after set (`<S>/after/`: P1-P8 as first built)

`--stress=2`: r_spawn_west 74.5 -> 75.1, r_orchard_save 63.7 -> 63.9, r_downs_w_n 76.4 -> 76.5; the near-wall LODs did
nothing (the same triangles at every view: a module is ~3,800 separate cards of one or two triangles, 0.2-0.5 m each, and
the importer's simplifier keeps every card's border, so it found nothing to take). From r_crag to fr_lanternwood every view
ran 3-11 fps slower with twice the frame-time spread (sd 1.35 -> 2.5 ms), then the last six views were as before (and the
path after them: 69.1 -> 68.8): t_lastlight drew the same 954 draws and 1.17M triangles at 79.0 -> 72.9 fps. That stretch
is the machine's (the first run after the changes rewrote the Realm's caches during its load), not the build's. One real
cost it showed: the baked meshes had none of their pieces' LODs (+10-70k triangles a view, each a pixel or less far off),
fixed in round two below.

Plain tour (deployed -> first after set; fps, 1% low, scripts, render CPU, draws): r_spawn_west 99.7 / 64.2 / 2.89 / 2.70 /
2263 -> 101.0 / 80.5 / 2.80 / 2.65 / 2192; r_orchard_save 102.8 / 73.8 / 2.42 / 2.49 / 2097 -> 105.3 / 72.3 / 2.33 / 2.40 /
1970; r_downs_w_n 109.6 / 85.9 / 2.17 / 2.37 / 1981 -> 108.5 / 86.1 / 2.18 / 2.40 / 1927; t_reedholm 112.8 / 89.7 / 1.93 /
2.52 / 2126 -> 114.5 / 98.3 / 1.88 / 2.44 / 2038. All 48 views: fps 116.6 -> 116.8, 1% low 96.9 -> 97.5, scripts 1.86 ->
1.84, render CPU 2.07 -> 2.03, draws 1448 -> 1385 (-63 a view, up to -152). The path: 115.1 -> 117.7 fps, 1% low 85.8 ->
96.5, scripts 1.97 -> 1.81, render CPU 2.07 -> 1.95, draws 1102 -> 1049.

### Round two (built after the first set, no runs between)

- the baked meshes (camp props, the abbey, the kits' props) with a LOD chain from the importer's simplifier, their
  compression kept (`MeshMerge.with_lods`), the camp props' and the abbey's kept in GenCache under what went into them
- the henge's near arcs without the generated LODs (they did nothing)

### Final set (`<S>/final/`: back to back, the same machine state)

The fps pass's own build (ffa91adf, a worktree beside the clone, the same HOME, save copy and harness of its day) for a
same-day reference, then this branch's `--stress=2` tour and plain tour. Each build had a short load first (its caches
written, nothing measured), so neither measured run rewrote the Realm's caches.

The reference says what today's machine does with the fps pass's own code, against its own night (fps pass -> today):
r_spawn_west 110.6 -> 106.5 fps, scripts 2.47 -> 2.58, render CPU 2.51 -> 2.52, draws 2170 -> 2116; r_orchard_save 119.0
-> 109.9, 2.06 -> 2.19, 2.24 -> 2.23, 1884 -> 1876; r_downs_w_n 126.5 -> 113.4, 1.90 -> 2.06, 2.18 -> 2.21, 1859 -> 1828;
r_downs_w_s 157.4 -> 120.0 (the cap). The draws and the render CPU hold from night to day; the scripts read 0.03-0.16 ms
more and the fps 4-13 % less on the same code (the 120 Hz pacing and the clocks it leaves the CPU and GPU at). So the
brief's regression was, at r_spawn_west against today's reference: draws +147, render CPU +0.18 ms, scripts +0.31 ms (of
them the harness's PsoWatch ~0.05), fps 106.5 -> 99.7; over the 46 views both runs share: draws 1308 -> 1425, render CPU
1.88 -> 2.05, scripts 1.79 -> 1.86, fps 117.4 -> 116.8; the path 117.6 -> 115.1 fps (1% low 91.4 -> 85.8).

A bug the final set found: the camp props' GenCache key carried the material's instance id (a run's own), so every load
missed, rebuilt the 133 LOD chains (camp dress 5.2 s against ~4 s) and wrote 133 new cache files; the `--stress=2` tour's
first four views, run seconds after those writes, read 9-10 fps under the earlier sets on the same triangles and draws, and
the rest ran 1-3 fps under. Fixed (the key is the pieces, the format and their places), checked by two short loads (the
second writes nothing: 141 files, then 0; camp dress 5.1 s -> 3.6 s), and the branch's plain and `--stress=2` tours run
again after a pause (`final/tour_plain.log`, `final/stress2_b.log`), the reference's `--stress=2` just before them.

| view | fps: fps pass / deployed / ref today / final | 1% low | scripts ms | render-cpu ms | draws | --stress=2 fps: fps pass / deployed / ref today / final |
|---|---|---|---|---|---|---|
| r_spawn_west | 110.6 / 99.7 / 106.5 / 103.4 | 81.2 / 64.2 / 80.9 / 80.5 | 2.47 / 2.89 / 2.58 / 2.69 | 2.51 / 2.70 / 2.52 / 2.59 | 2170 / 2263 / 2116 / 2193 | 81.1 / 74.5 / 68.1 / 69.9 |
| r_orchard_save | 119.0 / 102.8 / 109.9 / 107.3 | 85.3 / 73.8 / 83.4 / 77.1 | 2.06 / 2.42 / 2.19 / 2.30 | 2.24 / 2.49 / 2.23 / 2.37 | 1884 / 2097 / 1876 / 1968 | 69.4 / 63.7 / 58.1 / 60.1 |
| t_reedholm | 129.3 / 112.8 / 116.3 / 115.1 | 106.1 / 89.7 / 97.2 / 100.3 | 1.78 / 1.93 / 1.85 / 1.89 | 2.33 / 2.52 / 2.29 / 2.41 | 1963 / 2126 / 1937 / 2039 | 77.4 / 75.2 / 70.8 / 74.4 |
| r_downs_w_n | 126.5 / 109.6 / 113.4 / 111.2 | 93.2 / 85.9 / 92.0 / 90.4 | 1.90 / 2.17 / 2.06 / 2.14 | 2.18 / 2.37 / 2.21 / 2.32 | 1859 / 1981 / 1828 / 1927 | 78.2 / 76.4 / 67.0 / 72.2 |

Means over the 46 views all runs share (fps, 1% low, scripts, render CPU, draws): deployed 116.8 / 96.9 / 1.86 / 2.05 /
1425; reference today 117.4 / 97.7 / 1.79 / 1.88 / 1308; final 116.7 / 96.1 / 1.83 / 1.99 / 1365 (the final run had five
dips the first after set did not, r_summit_back 109.9, r_henge 112.2, fr_kings_barrows 112.8, fr_cairns 113.7,
fr_drowned_nave 115.1, all with 1% lows of 65-84 on unchanged draws: the machine's; over the other 41 views deployed 116.5, reference 117.6, final
117.2).
The path: deployed 115.1 / 85.8 / 1.97 / 2.07 / 1102; reference 117.6 / 91.4 / 1.82 / 1.86 / 989; first after set 117.7 /
96.5 / 1.81 / 1.95 / 1049; final 114.5 / 81.4 / 1.98 / 2.03 / 1047 (the same draws as the first after set; the path is the
noisiest number today). `--stress=2` over 46 views: deployed 71.7, reference today 69.6, final 71.6 (path 69.1 / 70.5 /
68.5); the stress runs move 3-9 fps a view run to run today (the reference's own spawn read 68.1 against the fps pass's 81.1).

So against the deployed run: draws -60 a view (-54 to -129 at the four), render CPU -0.06 (-0.05 to -0.12 at the four),
scripts -0.03 (-0.03 to -0.20), fps +1.6 to +4.5 at the four. Against the fps pass's build on the same machine the same
evening, what is still over at the four views: draws +77 / +92 / +102 / +99, render CPU +0.07 / +0.14 / +0.12 / +0.11,
scripts +0.11 / +0.11 / +0.04 / +0.08, fps -1.2 to -3.1. The targets (draws, render CPU and scripts at or under the fps
pass's) are not met at the four views.

What the rest is (`final/census_ref.log` against `final/census_fin.log`, visible draws, the fps pass's build -> final):
CampDress 0 -> 22 / 53 / 35 / 46 (spawn, orchard, Reedholm, downs; +3 / +2 / +10 / 0 shadow draws), the gathered far fires
(FarFires, P7) 0 -> 4 / 16 / 10 at the orchard, the downs and Reedholm (they were in other rows before), ThornHenge +14 at
the orchard and +6 at Reedholm (the raid room's great stones and walls), the abbey +10 at Reedholm, the moon's shadow +13
to +17 (the merged camp props and the new content casting), WorldEvents +13 at the downs (an event in view). Every one of
them is content added since the fps pass, now at its fewest draws without a visible change by what this lane built.

## Not done, and why

- **The henge's briar wall** (+0.45-0.62 ms of GPU at 2x2 pixels from the spawn and the orchard): its near modules are
  ~3,800 separate cards of one or two triangles each, so no simplifier makes a LOD of them that looks the same; the wall's
  LOD is its far modules (550 triangles), swapped at 78 m (117 m after FadeGuard). What would cut it is a visible change, so
  it is Luke's call: the near arcs' moon shadow from the far modules (as the fps pass's F13 cast people's shadows from a
  lower LOD; 162k of the spawn's 718k shadow triangles), or an earlier swap.
- **The rift's dressing** (`RiftDress_*`, the rift redesign's basalt): the post-build pass cuts each variant into 24 m cells
  (RealmRift 63 draws from the east Marches); one batch a variant or 48 m cells would take ~40 draws there, at a coarser LOD
  in the pit. Not one of the four views; left for the rift's own lane.
- **The camp dress itself**: after the bake a kit in view is still ~7 draws near (up to six prop materials and the glow,
  150 m, 225 after FadeGuard): it is new content (no cut). Its flames and halos are batched across the kits since P9 (each
  card keeps its kit's range in its shader); the props would need the same in their materials (they are the kits'
  StandardMaterial3D) to go further, which is a visible-risk change left alone.
- **The elites' builds** (14-18 ms each, cold, after the load): the pace keeps a standing view from building them; a ride
  still builds each in one frame ahead of its rise, as before. The build cost itself is the hitch-warm lane's.
- **The bark's dither**: no measurable cost (above); left.
- **The tour's path** sticks on the glade leg at (-35.6, 2.5, 11.9) in every run today, the fps pass's own build too (the
  same-day reference), so it is the save copy's world (Luke's save has moved on since 20 Nov), not this code: the
  thornwood and henge-foot legs are skipped and the path is shorter than the fps pass's. Not changed here (the same tour).
