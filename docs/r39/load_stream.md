# Load stream (25 Nov, replaces the 20 Nov lane B notes)

Luke: the loading screen must take under 20 s, and nothing may move into play as a hitch. The 20 Nov stream was removed
because a flora MultiMesh add cost 2-9 ms in play; since then static MultiMeshInstance3Ds are off physics interpolation
(umbral-donts, "Static MultiMeshes": an add is 6-37 us), so late building is cheap again.

## Design

`core/world/realm/realm_stream.gd` (`RealmStream`, one node per night under the zone):

- A builder hands it JOBS with `RealmStream.submit(root, pos, r, view, step, kind)`: a place on the map, how far from the
  camera any of it can be seen, a `step` Callable (true when finished; a big job returns false and is called again) and a
  kind (a material family; an Array for several). With no stream (headless, the tests, a window with no loading screen,
  `--build-all`) `submit` runs the job in place, so those trees are what they were. `RealmStream.force_on` turns it on for a test.
- `commit()` ends a builder's hand-over: jobs inside a ring (150 m round the wake, 90 m round each stop of the loading
  screen's warm tour) run now, behind the cover, and so does the nearest job of every kind the rings leave out (the tour then
  draws one instance of every material). The rest wait in a 64 m grid.
- `start_pumping()` (the loading screen's `_finish`, once the cover is gone): in `_physics_process` (rays are legal there) the
  nearest queued job runs, at most `BUDGET_US` (1.2 ms) a tick, never on a render frame slower than 1.3x the median pace, never a
  job whose place the camera's frustum shows inside the job's `view` range (it waits; after 120 idle ticks the nearest runs
  anyway). Prints `STREAM drained: ...` with the worst step.
- `ensure(pos, r)` builds what is queued round a point (a teleport calls it, `PlayerLocomotion.teleport`); `drain()` builds all.
- Sweeps that scanned the finished tree get a per-chunk entry: `FadeGuard.sweep_under`, `GroundFollow.settle_chest`,
  `StaticDraws.take_late` (flora batches into the part's one holder) and `take_under` (a wayside cell), `FloraEmit.late`
  (detail level, the secrets' cleared discs kept on the host as `clear_discs`, StaticDraws), and `FloraFight` collects again
  when the host's `flora_serial` moved. MeshMerge and the render pass are not run on late chunks (they are already chunked).

## What streams

| what | before | now |
|---|---|---|
| wayside cells (realm_wayside.gd, 110 cells, 765 places) | all in `assets`, 5.5 s | cells in a ring, plus the nearest cell of each of 28 place kinds, behind the cover; the rest a step a tick. `Build.begin/step` cuts a cell into a place a step, then each commit, then the ranges; the cell is hidden until whole |
| flora undergrowth and stones in the turf (flora_emit.gd) | 47k batches, ~3 s | trees, logs, stumps, brambles and anything with a collider stay in the build (camps, dress and the nav ray against them, the secrets and the Warden's fall edit them); plain undergrowth batches go the same way, one job a kind and chunk |

Not streamed (gameplay reads the nodes at frame 0, or registers sites other builders read): the POI builders in realm_pois*.gd,
wonders, lore, village, wildlife, yards, bosses, terrain. Their cost is still in the build.

## Keeping the caches honest

- `PlacementCache.key` adds `--stream` while a night streams (the camps and the site dress ray against the wayside's colliders,
  which are not yet in): its picks are another world's. The first windowed run after this change is cold for those passes.
- The flora's placement buffers are kept until the last job ran (`drained`), not cleared at the end of `emit`.
- A late wayside cell reads the ground from `GroundSeat.fast_fn` (the land formula once `TerrainStamp.release` ran) and rays.

## Check in the bench

`STREAM drained:` line (worst step, ticks over twice the budget), PERF_SPIKE lines in the first minute of play, the frame-time
tail with the stream running against one with `--build-all`, PSOWATCH after the cover (new pipelines in play), the node count.
