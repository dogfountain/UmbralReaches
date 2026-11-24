# Streaming and draw distance for the 1.5x Realm

Luke, 24 Nov: the Realm spread 1.5x (BOUNDS 1110 x 822 m, 2.25x the area); frame stuttering is his top complaint; "AAA".
This file is the research and the design behind `core/world/streaming_quality.gd`, the far land in `terrain_tiles.gd` and
`core/world/stream_warm.gd`. Nothing here was measured by the author (Luke's rule: build, then the lead measures once).

## Research (sources)

- Godot, "Visibility ranges (HLOD)" (docs.godotengine.org/en/4.7/tutorials/3d/visibility_ranges.html). Fade modes: Disabled
  (a cut, with hysteresis from the margin), Self (the node fades out at its own range end, in at its begin) and Dependencies
  (children come in as the parent fades, used with a Visibility Parent: a merged HLOD batch hides its children until it has
  faded out). The fade is alpha or dither on the instance, and costs a transparent-ish pass only while a node is inside its margin.
  The docs' own tree example swaps a mesh for an impostor at range. Lesson used: every swap is a Self fade on both halves with the
  same range and margin, so one dissolves while the other forms.
- Godot, "Reducing stutter from shader (pipeline) compilations" (docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html).
  Ubershaders: one general pipeline is built on first use and specialised ones in the background; 4.4+ precompiles what it can see
  at load; what a system builds later (a node added at runtime, a feature toggled) hitches the first time it draws. The docs'
  advice: show such a scene as early as possible behind a cover (a ColorRect or an off-screen viewport) for at least one frame.
  Used: stream_warm.gd draws every runtime-made shader once behind the loading screen.
- Losasso and Hoppe, "Geometry clipmaps: terrain rendering using nested regular grids" (SIGGRAPH 2004, hhoppe.com/proj/geomclipmap).
  Detail by distance in world space, nested regular grids, a transition band between levels, zero-area stitching at level
  borders; world-space LOD keeps the mesh watertight and temporally smooth. Used: the 2 m grid near, a 4 m grid beyond a tier
  range, a skirt on the coarse edge instead of stitching (our tiles are separate draws), and a dither fade as the transition band.
- EA/DICE, "Terrain in Battlefield 3" (GDC 2012, media.contentapi.ea.com/.../gdc12-terrain-in-battlefield3.pdf). Streaming by
  distance; the far field carries less data and sparser vegetation, the middle field adds density. Used: far trees collapse to a
  canopy shell per forest chunk, the mid field keeps cards, the near field the full trees (FarDetail, already so).
- TU Wien, "Real-time forest rendering" (cg.tuwien.ac.at/research/publications/2006/G_P_06_RFS): geometry, then billboards,
  then impostors by distance, with billboards between. SpeedTree runtime manual (docs.unity3d.com/speedtree-runtime-sdk/manual/level-of-detail.html):
  3D tree to billboard cross-faded with alpha-to-coverage. Godotfest 2025, "Plants, Polygons and Pixels: large-scale vegetation
  rendering in Godot" (media.ccc.de): impostors and chunked MultiMeshes are what makes a big Godot forest feasible. Our tiers
  are the same ladder (near mesh, far mesh, leaf cards, canopy shell), each rung cross-faded.
- Not found: a single GDC source for dithered LOD at large; the Godot docs and the SpeedTree manual are the references. Where this
  file says "dither", Godot's own fade is meant, which is what every range in the project already uses.

## What the project already does (read, 24 Nov)

- FarDetail: near mesh, `@far` mesh, far leaf cards, canopy shell per forest chunk, `generic_range` by size (clutter 70, small 130,
  props 240 m, landmarks of 14 m and over never end), `register()` hulls for 40-odd landmarks and buildings, all FADE_SELF.
- FadeGuard: every GeometryInstance3D that enters with a range it crosses with no fade (or under 2 m of band) gets a Self fade over
  15% of the range (6 to 18 m); every range is pushed out by RANGE_K (1.5), capped at 400 m; the near half of a near/far pair keeps
  its own cut so two meshes do not punch the same dither holes.
- The cut passes left alone on purpose: flora cards thin plant by plant in their shader (an engine fade drew the chunk alpha-blended,
  about 6 ms at the hub); the forest-floor grass cells; particles (a GPUParticles3D has no fade, a short band instead).
- MeshMerge, MultiMeshMerge, StaticDraws, MeshChunks keep a batch's range equal to its members' (cells sized by range).
- Warm-up: PipelineWarm sweeps every placed mesh, NightWarm and WorldWarm draw the night's materials, RealFx.warm the real FX
  kit, the loading screen casts every spell.

So the audit of "every hard cut" found the guard in place everywhere a builder sets a range. What remained:

## Changes of this round

1. **The land has a far LOD (the one big cost the spread added).** `terrain_tiles.gd` already cut the 569 x 427 grid into 64 m tiles
   the frustum and the moon shadow cull. Each full tile now also gets a coarse twin on every second vertex (4 m grid, a quarter of the
   triangles). The 2 m tile ends at `StreamingQuality.land_far_begin()` (Low 120, Medium 150, High 190 m) over a 30 m dither band and
   the twin begins there. The twin casts no moon shadow (the shadow reaches 44 m) and has a 3 m skirt on its edge so the 4 m / 2 m
   seams show no sky. Heights: no vertex moves; the twin shares every second vertex with the grid. Tiles now sit at their own centre
   (a visibility range is measured to the node origin). A tile with cells cut out (the Ossuary's door) keeps full detail.
   `--no-far-land` turns it off for the A/B.
   Beyond the grid the existing 4 m horizon ring carries on (it is already coarse).
2. **One tier table** (`streaming_quality.gd`): land far begin, far tree end, far card end, canopy begin, prop range multiplier,
   FadeGuard's RANGE_K and FAR_CAP, at Low / Medium / High. Medium equals the old constants, so nobody's current look changes.
3. **Warm-up** (`stream_warm.gd`, called from NightWarm.show): 27 runtime-created spatial shaders (weather bolt, sky flash and veil;
   meteor, surge, wisp; tracks; marsh lights; eye-shine; the ward veil; the Well's heart; wayfarer lamps; ghosts, ripples, fireflies;
   the landmarks' beam, window streak and falls; beacons; the rift plume; vistas' mist, veil and spray; the unkindled and landmark
   glows) on a quad and on a MultiMesh quad, plus a GPUParticles3D with a ParticleProcessMaterial (the weather's path).

## Left as is, and why

- Meshes of 14 m and over never end: they are the landmarks, the fog has taken everything past about 400 m, and the far stand-in
  hulls (`FarDetail.register`) already exist for the tall ones. An automatic hull for the rest would be a guess at a silhouette
  with no render to review; it waits for a measured need (a perf_tour census of what the horizon draws).
- Land `STEP` and the heights: RealmLand is untouched. If the lead wants the grid itself coarser (4 m everywhere beyond the
  ring), that is `RealmLand.STEP`/`GNX`/`GNZ` plus the collision, TerrainStamp and land_cache: an owner's decision.

## What to measure (once, vsync off, `--loading`, perf_tour)

Triangles and shadow primitives of Zone at the hill and ridge views (expect the land's main-pass triangles beyond 150 m to fall to
a quarter); frame-time p99 on the walk across the Realm (hitches at storm and meteor start should be gone); `--no-far-land` and
`--range-k=` as the A/Bs. Visual check: the tile seam at the fade ring (dither noise, no cracks, no sky through the skirt).
