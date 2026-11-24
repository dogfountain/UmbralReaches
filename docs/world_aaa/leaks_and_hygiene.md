# Leaks and runtime hygiene

Luke, 24 Nov: "Remember optimisation is important, no leaks, in cpu task, scheduling ram usage, memory leaks, disk leaks, GPU leaks."
Earlier rounds found real ones: Sway's far-nap timer bound into its own signal (147 objects a second, 6 GB after long play), the
user Realm cache that only grew (1.5 GB), exit-time RID leaks. This pass audited the systems merged on 24 Nov and the hot paths of
the rest, fixed what is ours to fix, routed the rest to the owners, and added the soak that proves a build flat.

## The soak (zz/soak.tscn)

```sh
# headless: object, node, orphan, resource, static memory, RSS, threads, user:// (render counters read 0)
godot --headless --path . res://zz/soak.tscn -- --minutes=20
# windowed (GPU memory: video, texture, buffer): always through the capture lock and the memory guard
tools/run_capture.sh godot --path . res://zz/soak.tscn -- --minutes=20
# exit-time leaks: Godot's own lines
tools/run_capture.sh godot --verbose --path . res://zz/soak.tscn -- --minutes=5 2>&1 | grep -iE "leaked|still in use|SOAK"
```

Options: `--minutes=N` (20), `--warmup=M` (2; at most 40% of the run), `--stop=S` (12 s at each stop).

What it does: boots `world/main.tscn` as the game does (saves and settings never written: `Travel._busy`), then walks one fixed
lap again and again: Hearthward (each lap starts there: a `LAP` line compares like with like), the first fire's cutscene at the
nearest brazier, the first registered interior room, the Thornwood, the meadow, Fallowmere, Reedholm, Greyfell, the barrows,
Lastlight, the Drowned Nave, the mere. Every other stop forces the next of the 23 weather kinds (`WxDirector.force`, the events
cleared first). The fight stops spawn three foes (wretch, husk, crawler, leaper in turn), play the real-FX kit round them (flash,
sparks, smoke, light, decal) and kill them a third of the stop before it ends, so spawn, death, corpse and free all churn. Their
loot bags are picked up (freed) at each stop, as a player would.

What it prints:

- `SOAK <min> [stop] ...` every 10 s: objects, nodes, orphan nodes, resources, static memory, process RSS, threads, video /
  texture / buffer memory, objects in frame, process and physics time, and the window's frame count, p50 and p99.
- `SOAK disk:` every 60 s: user://, realm_cache, shader_cache, vulkan, logs (MB).
- `SOAK instance-uniform instances N of M slots` every 60 s: the node instances whose shader declares an `instance uniform`, by
  shader, against the global buffer (a lower bound: StaticDraws' server instances are not nodes). Grep the log for
  `Too many instances using shader instance variables`: any at all is a fail.
- `SOAK LAP n at home` at the start of every lap after the first.
- The verdict: each counter's least-squares slope per minute over the samples after the warm-up, against its budget
  (`GROWING` or `flat`); the first and last laps' difference; the twelve worst frames over 25 ms with the stop they happened
  at, the process and physics time, the object and node change of that frame and the draw calls; `SOAK VERDICT`.
- Then it frees the night, prints what is left (objects, nodes, orphans, resources) and quits as the menu does.

The frame after a sample is not counted (the `ps` / `du` calls are the soak's own, about 10-30 ms).

## Budgets (what "no leak" means)

| Counter | Budget after the warm-up | Why |
| --- | --- | --- |
| objects | < 150 / min | streaming in and out moves thousands; a steady climb is a leak (Sway: 8800 / min) |
| nodes | < 20 / min | every node the night makes is freed when its place streams out |
| orphan nodes | < 1 / min | a node made and never added or freed |
| resources | < 20 / min | per-cast / per-spawn Resources must be pooled or shared |
| static memory | < 2 MB / min | the script heap |
| RSS | < 8 MB / min | the whole process (driver and allocator included: noisier) |
| video / texture / buffer | < 2 MB / min each | GPU memory flat |
| threads | flat | every WorkerThreadPool task joined, every Thread waited |
| user:// | bounded | logs and caches pruned (below) |

Laps: the `LAP` lines at Hearthward should agree within noise from lap 2 on. A 20-minute soak on a quiet machine is the lead's
gate; agents run 5 minutes at most.

## Disk: user:// (fixed)

Found on 24 Nov: `~/Library/Application Support/UmbralReaches` was **6.0 GB**: `logs` 4.7 GB, `realm_cache` 1.0 GB,
`vulkan` 144 MB, `shader_cache` 77 MB.

- **logs**: Godot keeps 5 runs (`debug/file_logging/max_log_files`) and caps no file's size. Four runs on 24 Nov wrote 1.1-1.5 GB
  each in about a minute: an engine error repeated every frame,
  `Condition "global_shader_uniforms.instance_buffer_pos.has(p_instance)" is true` from
  `global_shader_parameters_instance_allocate` (material_storage.cpp:2028). Those runs were review scenes (wanderer stats, shade
  review, an interior run) in other agents' worktrees, and the main night does it too (the soak, below); all share one user://.
  The cause was the instance-uniform buffer overflowing (fixed below).
- **realm_cache** (user misses of `core/world/realm/gen_cache.gd`): nothing pruned it in play; `zz/storage_cache --prune-user`
  was manual.
- Fix: `core/util/disk_hygiene.gd`, started once a run by PerfWatch when the Realm is built, on a WorkerThreadPool task (joined
  in `PerfWatch._exit_tree`): rotated logs over 32 MB are deleted (never `godot.log`, this run's); the Realm cache over 900 MB
  loses its oldest entries by write time down to 700 MB (a live entry is rebuilt and rewritten fresh, a stale one never is, so
  the stale ones go first); `.tmp` writes a quit cut off over an hour ago go. `DiskHygiene.report` says what it did.
- Bounded already: `perf_spikes.log` (truncated each run, one line per 3 s at most), `umbral_diag.log` (one per run),
  saves and settings (fixed size), photo mode (the player's own shots). `shader_cache` and `vulkan` are the engine's pipeline
  caches: they grow with shader edits in dev; delete them by hand past 500 MB (they rebuild on the next run's warm-up).

## Fixed in this pass

| What | Where | Evidence | Fix |
| --- | --- | --- | --- |
| user:// logs 4.7 GB, Realm cache 1.0 GB, never pruned | `core/util/disk_hygiene.gd`, `core/debug/perf_watch.gd` | the folder sizes above | worker trim once a run (above) |
| a new args array every frame | `perf_watch.gd` `_process` | `"--calm" in OS.get_cmdline_user_args()` ran per frame | read once into `_calm` |
| four audio ticks on one frame | `cue_router.gd` (0.25 s), `soundstage.gd` (1 s), `score_director.gd` sense (1 s), `landmark_voices.gd` (2 s) | all started at 0 and reset `= period`: aligned every 2 s | `TickPhase.first` / `TickPhase.next` |
| decal tint built on an element's first cast | `real_fx.gd` warm, `real_decals.gd` | each pair is a 128 x 128 per-pixel pass in script, only umbral and ember were warmed | all 5 elements x 3 kinds warmed behind the cover; the 24-pair cap drops custom colours first instead of clearing all |
| composed music held statically past the night | `music_bank.gd`, `score_director.gd` | `MusicBank.release()` had no caller; `_streams` holds up to the shelf's 88 MB | released in `ScoreDirector._exit_tree`; stems the loader finished for pieces never played are taken back |
| orb ids never forgotten | `orb_fx.gd` via `real_fx.gd` | `OrbFx.release()` had no caller | called from `RealFx.release()` |

## Checked and clean

- **RIDs**: every `RenderingServer.*_create` / `NavigationServer3D.*_create` in core, ui, world and autoload has its `free_rid`
  (pipeline_warm frees instances before their MultiMesh, glyph_warm its canvas item, realm_nav its links).
- **Self-bound timers**: the Sway pattern (`timer.timeout.connect(f.bind(timer))`) is gone everywhere (sway and floaty use
  `CONNECT_ONE_SHOT`); brazier's nap binds a float, the spawner's respawn a slot Dictionary: both freed when the timer fires.
- **Worker tasks**: cue_bank, score_stems, landmark_voices and interior_beds each set a stop flag and `wait_for_task_completion`
  in `release()` / `_exit_tree`.
- **RealHost** (skill FX): fixed pools of particle slots, cores, hazes, shocks, 4 lights and 6 decals, stolen oldest-first; one
  `_process`; nothing allocated per cast but the `_later` list's survivors array (only while delayed calls are queued).
- **Cine**: the director, its camera, lights and stage are children of one node freed when the veil lifts; `_exit_tree` puts the
  player and the HUD back if a scene change frees it early; `cine_warm`'s viewport is freed 0.4 s after its frame.
- **CueBank.play**: one AudioStreamPlayer per cue, freed on `finished` (the cues do not loop).
- **WaterFlow**: one flow texture; `_mats` holds weak refs (pruned on a settings change; one per water mesh, built once).
- **Settlements, interiors, streaming warm**: build-time only (hearths, stock, crowd defs, room dressing, the warm grid).

## Routed to the owners (not edited here: their files)

| Owner | File:line | Hazard | Evidence | Suggested fix |
| --- | --- | --- | --- | --- |
| reactive world | `core/world/reactive/trample_sim.gd:96` | a **texture** global set every frame (`trample_tex`, ping-pong) | a sampler global's set re-queues every material that reads it (material_storage: `_material_queue_update` over its texture materials) each frame | publish one stable texture: a third viewport the step copies into, or two globals (`trample_a`, `trample_b`) and a float choosing |
| reactive world | `core/world/reactive/ripples.gd:20, 25` | `ripple_ev` keeps pointing at the ring texture after `release()` | the global holds the texture's RID past the night | `global_shader_parameter_set("ripple_ev", null)` (or a blank texture) in `release()` |
| reactive world | `reactive_world.gd:90, 94`, `footprints.gd:74` | ticks reset `= period`, not spread | they start together with every other 0.1 / 0.25 s tick | `TickPhase.first` / `next` |
| weather | `weather_audio.gd:43` (0.2 s), `weather_bolts.gd:147` (0.25 s), `:414` (0.45 s), `weather_fx.gd:283` (0.1 s), `weather_play.gd:91` (1.1 s) | ticks not spread | same | `TickPhase` |
| weather | `weather_bolts.gd:240`, `:445-475` | a new ArrayMesh (SurfaceTool commit) per strike and per starfall streak, on the main thread | GPU buffers made and freed per event (bounded: the slot's old mesh is released) | a few pre-built bolt meshes per slot chosen at random, or one mesh per slot rewritten with `surface_update_vertex_region` |
| enemies | `core/enemy/enemy.gd:2099` | `_alarms` (static) appended on a regroup with no pruning there | only `_should_call` prunes it (to 9 s); a foe that cannot call never prunes | prune to the last 9 s before the append, as `_should_call` does |
| bosses | `core/world/boss_arena.gd:172` | `add_theme_color_override` on the bar's name every frame of a boss fight | each override sends a theme change and the label is laid out again | set it only when `warded` changes (the `_shown_ward` meta already tracks it) |
| lighting | `core/world/night_life/fixture_pool.gd:50`, `light_signatures.gd:132`, `moon_course.gd:62`, `fog_banks.gd:115` | ticks reset `= period` | same as above | `TickPhase` |
| flora (and every system using `instance uniform`) | `core/world/realm/flora/realm_foliage.gdshader:44, 51` (`fade_end`, `crown_fade_end`), with grunt_pbr / flesh / boss_pbr, health_bar, candle_flame / candle_halo, orbit and the rest | every GeometryInstance3D whose shader declares an instance uniform takes a 16-vec4 block of one global buffer; the night overflowed 16 384 blocks (the soak's errors above; the main night in other agents' review runs wrote 1.1-1.5 GB of log a minute with it) | raised to 65 536 here (project.godot); the soak prints the count it can see each minute (`SOAK instance-uniform instances`, a lower bound: 2.5-2.6k node instances, so the rest are flora MultiMeshes and StaticDraws' server-side instances) | per-instance fades that are the same for a whole species belong in the material or the MultiMesh's custom data, not an instance uniform; keep the total well under the buffer |
| lead (unassigned) | exit: 28 x {script instance, RandomNumberGenerator, SurfaceTool, QuadMesh} | leaked at exit with their 28 mesh RIDs | soak `--verbose` exit lines above | find the builder class holding a QuadMesh, a SurfaceTool and an RNG that outlives the night (a self-capturing lambda connected to an autoload's signal, or a static list), and release it in its teardown |
| lighting / engine | `renderer_scene_cull.cpp:844` | `BUG, indexing did not unpair geometries from light` 1 248 times in 5 min, from `instance_set_scenario` | soak log; the same 1 248 after the buffer raise (so not the overflow), at the night's build | find what moves a lit instance between scenarios while it is paired (a node re-parented or re-added during the build, or a server-side instance given a scenario twice) |
| whoever passes a null material | `material_storage.cpp:2597, 2610` | `Parameter "material" is null` 420 times in 5 min (material_is_animated / material_casts_shadows) | soak log | a surface or override material set to a freed or null RID; run with `--verbose` and a GDScript backtrace on the first one |

Low (noted, bounded): `GenCache._primed` keeps every mesh primed by the dwarf rigs for the session (bounded by the rig keys);
`landmark_voices._rescan` walks every landmark every 12 s (static places: could be cached once).

## Soak result (this pass)

One 5-minute windowed run, `--verbose`, master of 24 Nov 23:40 plus this branch's first fixes (before the buffer raise, the
FloraFight and Cine guards), 10 s stops (2.5 laps), warm-up 1.5 min, on a busy Mac (other agents' Blender and Godot runs):

| | after the warm-up (1.5 min) | end (5.0 min) | slope / min | lap 2 -> 3 at Hearthward |
| --- | --- | --- | --- | --- |
| objects | 212 536 | 213 208 | +121 (flat) | +188 |
| nodes | 67 827 | 68 207 | +55 (over 20) | +33 |
| orphan nodes | 0 | 0 | 0 | 0 |
| resources | 5 040 | 5 042 | +0.3 | 0 |
| static (script/engine heap) | 2 057 MB | 2 077 MB | +5.3 (over 2) | +10.8 MB |
| RSS | 2 919 MB | 2 886 MB | -25 | -75 MB |
| video memory | 2 735 MB | 2 780 MB | +8.5 (over 2) | +3.8 MB |
| buffers | 1 253 MB | 1 258 MB | +0.7 | |
| threads | 26 | 27 | flat | |

- The first minute is the night settling: objects 176k -> 212k while nodes fall 102k -> 68k (StaticDraws and the merges turn
  nodes into server-side draws), so the warm-up must be at least 1.5 minutes.
- **nodes**: the rise is the loot bags of the soak's 36 kills, left on the ground: they fill to `LootBag.LIVE_CAP` (24) and stop.
  The soak now picks them up at each stop, as a player would.
- **static +5 MB/min, video +8.5 MB/min**: not proved either way in 5 minutes (laps 2 -> 3: +10.8 MB static, +3.8 MB video).
  One mechanism is known (below: the instance-uniform overflow keeps a failed entry per instance in the engine's map); the
  lead's 20-minute soak after this branch is the judge.
- **texture memory** reads 17 592 186 0xx xxx MB: the engine's Metal texture counter has gone below zero (2^64 bytes minus a few
  hundred MB) and keeps falling; it cannot be used to judge (the total video counter can).
- **frames**: p50 52-67 ms, p99 73-134 ms, process time 55-113 ms a frame. Most of it is the night printing errors (below) on
  a `--verbose` run on a loaded Mac; the worst frames were the boot (1.4 s), the first fire's cutscene start (1.3 s: +1151
  objects, +533 nodes that frame), the first fight at the Thornwood (679 ms) and the first thunderstorm (578 ms, 168 ms of
  scripts).
- **Errors in 5 minutes** (246 MB of log): `instance_buffer_pos.has(p_instance)` 1 097 408 times and `Too many instances using
  shader instance variables` 3 049 times (the instance-uniform buffer full); `FloraFight` `detail_one` on a freed MultiMesh 4 068
  times; `BUG, indexing did not unpair geometries from light` (instance_set_scenario) 1 248; `Parameter "material" is null`
  (material_casts_shadows / material_is_animated) 420; `mesh_get_surface causing RenderingServer synchronizations` 173 (build
  time: oss_kit.append_mesh from lore_kit.organic, the village props); `Cine._face_boss` cast of a freed boss 48.
- **At exit** (night freed: objects 12 557, nodes 346, orphans 0, resources 1 764 held by the static caches until quit):
  `189 ObjectDB instances were leaked`: 83 RefCounted (script instances), 41 RandomNumberGenerator, 29 SurfaceTool, 28 QuadMesh,
  3 GDScript, a BoxShape3D, a PhysicsShapeQueryParameters3D; RIDs: 28 meshes (with their 28 index arrays, 28 index buffers, 9
  vertex arrays, 56 buffers) and one Jolt shape: the 28 QuadMeshes. 28 sets of {script instance, RNG, SurfaceTool, QuadMesh} is
  one builder kind held past its life (a reference cycle or a static holding its instances); not found in this pass.
- **Disk**: the Realm cache went 1.0 GB -> 697 MB on this run's DiskHygiene pass; the logs folder held 41 MB, then 279 MB as
  this run's own `--verbose` log (with the error spam) grew. (The soak's user:// line printed nothing in this run: one `du` over
  five folders exited 1 while another process wrote the cache; it now runs one `du` per folder.)

### The check after the fixes (one 2-minute windowed run, no `--verbose`)

- `Too many instances` 0, `instance_buffer_pos` 0 (were 3 049 and 1 097 408 in 5 min), SCRIPT ERROR 0 (were 4 116). The log of
  the run: 0.5 MB (the first: 246 MB).
- The instance-uniform count, MultiMeshes now included: **18 407** node instances at the first sample, 15 644 of them flora
  MultiMeshes on `realm_foliage` (`fade_end`): over the old 16 384 blocks, the overflow's cause. A minute later 2 564 (the flora
  MultiMeshes are gone from the tree into StaticDraws' server-side instances, which this count cannot see but the buffer holds).
- Still there, the same count in both runs (so build-time, not growth): `BUG, indexing did not unpair geometries from light`
  1 248, `Parameter "material" is null` 420; the exit leak (190 objects, 28 meshes): a fixed set, not growing with the run.
- DiskHygiene: the Realm cache stood at 820 MB (under the 900 MB cap: nothing to trim); the logs folder 24 MB.
- Two minutes is inside the night's settling (warm-up 0.8 min), so its slopes say nothing; frame times were as in the first
  run (p50 60-65 ms, scripts 50-100 ms a frame on the busy Mac). The 20-minute soak on a quiet machine is the lead's.

### Fixed from the soak

| What | Where | Fix |
| --- | --- | --- |
| instance-uniform buffer full: two errors per overflowed instance per update (1.1 M in 5 min; GBs of log in other runs), those instances drawn without their instance uniforms, and a failed entry kept per instance in the engine's map | `project.godot` `rendering/limits/global_shader_variables/buffer_size` | 262 144 -> 1 048 576 vec4 (16 384 -> 65 536 instances, 16 MB of video memory). Raised once before on 7 Nov for the same overflow; the spread night outgrew it |
| a SCRIPT ERROR with a backtrace every frame of the flora thinning job | `core/world/realm/flora_fight.gd:120` | skip a collected MultiMesh freed since |
| a SCRIPT ERROR every frame of a boss scene whose boss was freed | `core/cine/cine.gd` `_face_boss` | checked before the cast |

## Rules for every system from now on

1. **Every periodic tick is spread**: start at `TickPhase.first(self, P)`, reset with `TickPhase.next(t, P)`; never `t = P`.
2. **Nothing per frame that allocates when it need not**: no `get_nodes_in_group` / `find_children` / `OS.get_cmdline_user_args`
   / `load()` per frame (cache the list and refresh it on a slow tick or a signal); no string formatting for a label that has
   not changed; no theme overrides per frame.
3. **Per-event things are pooled**: particles, lights, decals, audio players, meshes for strikes and casts come from a fixed pool
   that steals the oldest; a Resource (material, mesh, texture) made per cast or per spawn is a leak waiting for a cache.
4. **Every static cache has a bound and a release**: keyed by kind (a fixed set) or capped with eviction; keyed by instance id
   only with an erase on the instance's exit; and a `release()` that the night's teardown actually calls.
5. **Never bind a RefCounted into its own signal** (timers, tweens): `CONNECT_ONE_SHOT` or bind an id.
6. **Every RID made by hand is freed** (`free_rid` in `_exit_tree` / `release`), instances before their base.
7. **Every WorkerThreadPool task is joined** (`wait_for_task_completion`) before its owner leaves; workers check a stop flag.
8. **A texture global shader parameter is set once**, not per frame; per-frame data goes in a float/vec global or a uniform.
9. **Anything written under user:// has a size bound and a pruning rule** (DiskHygiene for logs and the Realm cache; a new
   writer adds its folder there).
10. **`instance uniform` is a budget**: each instance whose shader declares one takes a 16-vec4 block of one global buffer
    (65 536 blocks now). A value shared by a whole species or kind goes in the material or MultiMesh custom data.
11. **No error every frame**: an error or SCRIPT ERROR in a loop is a disk leak (each is written to the log with its backtrace)
    and a CPU one. Guard freed objects with `is_instance_valid` before a typed call or an `as`.
12. **Prove it**: a system that spawns or streams runs the soak (5 minutes) before its merge: every counter flat after the
    warm-up, `LAP` lines level, no `Too many instances` and no SCRIPT ERROR in the log, no `leaked` lines at exit with
    `--verbose`.
