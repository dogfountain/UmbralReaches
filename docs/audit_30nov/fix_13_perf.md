# Fix 13: performance and stability (fixer log, 30 Nov 2026)

Implements /home/claude/audit_reports/13_perf_stability.md within the perf fixer's files. Nothing was run in Godot (another
agent runs the game from this tree). Every edited .gd passes `gdparse`. Engine claims were checked against the engine
source at the build's commit (ed1daf0bf), fetched read-only into /tmp/eng: worker_thread_pool.cpp, main.cpp,
renderer_scene_cull.cpp, node.cpp, node_3d.cpp, scene_tree.cpp, resource_loader.cpp, visual_instance_3d.cpp, os.h and
navigation_server_3d.cpp. File:line references are to that source.
`tools/lint.sh` before: pass (calls=528 has_method=231 private_get=38 round_comments=851). At the end (last run): its only
failure is `core/world/mount/horse.gd: 1204 lines (over 1000)`, a file another fixer is editing (earlier runs also
flagged their grapple/orb_core/skill_book edits, gone since). None of my files appears in its output, and the new tick
ratchet passes (tick_resets=58 = its baseline). Totals: calls=493 has_method=208 private_get=37 round_comments=835.

Status: DONE in my files. Everything else is under "Patches for files owned by others".

Files changed: core/util/task_ledger.gd (NEW), core/util/node_hooks.gd (NEW), core/util/rd_mirror.gd,
core/util/phys_late.gd, core/util/mesh_stamp.gd, core/util/save_dir.gd, core/debug/perf_watch.gd,
core/world/lava_works.gd, core/world/gloom_drone.gd, core/world/realm/realm_nav.gd, core/world/realm/terrain_tiles.gd,
core/story/bell_voice.gd and core/story/quest_trail.gd (task-ledger lines only), project.godot ([threading] only),
tools/quit_probe.gd, tools/lint.sh, tools/lint_tick_baseline.txt (NEW), tools/code_graph.py.
No autoload or scene was edited: the quit drain hooks the scene and root signals itself (see PERF-1).

## Findings

### PERF-1 (crash on quit): done (the ledger and its drains; the sites outside my files are patches below)
- Checked in the engine:
  - A single task keeps its Callable until `wait_for_task_completion` frees it (worker_thread_pool.cpp:403-416); the
    Callable is never cleared after the run (:141-148).
  - Otherwise `finish()` frees it (:859-883), from `unregister_core_types`, which runs after
    `ScriptServer::finish_languages` (main.cpp:5268-5270).
- NEW core/util/task_ledger.gd: `add / done / wait / owes / owed / load_request / load_get / warm`.
  - Each task belongs to the scene that is current when it is added.
  - When that scene's `tree_exited` fires, each of its tasks still owed is waited for and named:
    `TASK_LEDGER task "<what>" still owed when its scene left the tree (...)`.
  - The root's `tree_exited` (the quit) waits for everything left. It also collects threaded loads that landed but
    were never collected.
- Why `tree_exited` and not `tree_exiting`:
  - Every `_exit_tree` and `tree_exiting` in the tree runs first, then every `tree_exited` (node.cpp:391-431,
    scene_tree.cpp:855-863). So a site's own stop flag and wait always come first (realm_nav's `_finish_task`,
    Ambience's `GloomDrone.release()`, the audio banks' releases).
  - Both drains run inside SceneTree::finalize, before Main::cleanup reaches finish_languages.
  - No autoload or scene edit is needed; the ledger connects itself.
- Threaded loads are not this crash: the engine collects them before finish_languages (main.cpp:5244). They are
  recorded so the quit names any never collected (candidates for the "ObjectDB instances leaked" lines).
  - A load still in flight at the quit is left to the engine. `load_threaded_get` would block and flush the
    MessageQueue inside finalize.
  - Each request needs its own get (resource_loader.cpp:705-720, 987). A get on an uncollected path is silent
    (print_verbose, :941-947).
  - `warm(path)` is for cache warms (request now, plain `load()` later). The site never collects these, and each
    repeat request kept counting the token up. With `warm` it is one request per path, collected at the quit.
- Sites changed (mine):
  - gloom_drone.gd: static `_build` replaces the lambda.
  - realm_nav.gd: static `_bake_tiles`.
  - lava_works.gd (row A): static `_bank_field_into`, plus a NEW `_exit_tree` that waits for the field's task.
  - bell_voice.gd: task lines only.
  - quest_trail.gd: task lines only. The lambda became `Callable(NavigationServer3D, "query_path").bind(q, res)` in
    the same line: an engine method, so no script is held. `query_path`'s `callback` argument defaults to Callable()
    (navigation_server_3d.cpp:85), so the query is the same synchronous one.
- realm_nav (row B): `_tasks.clear()` dropped a running bake's ids when a second build started. Now:
  - `_finish_task()` runs first.
  - Its drain is connected before the tasks start (signals run in connection order), and only once (`is_connected`).
- Main thread only (an assert in `add`). No static var in it holds a Node or a Callable (run_tests.sh's static lint).

### PERF-2 (render-thread teardown): rd_mirror done; the thread_model choice is Luke's (unchanged)
- core/util/rd_mirror.gd `release()`:
  - `force_sync()` first, so a copy still queued lands. The first copy creates `_rd_tex` on the render thread; it was
    skipped before and its texture leaked.
  - The free is a static method, `_free_rt.bind(r)`, not a lambda.
  - Then `force_sync()` again.
  - Callers: cover_sim and trample_sim `_exit_tree`, and trample_sim's resolution rebuild. Never per frame.
- `rendering/driver/threads/thread_model=2` is not changed. The report calls it Luke's decision: +12-20 % fps against
  the windowed quit's abort (run_r4).

### PERF-3 (664 "BUG ... did not unpair" lines): done, NOT the way the report wrote it
- The report's fix (`terrain.visible = false`) would hide the terrain's `TerrainOccluder` child for good, and the
  terrain's occlusion culling with it:
  - atmosphere.gd:819-866 adds the OccluderInstance3D under Zone/Terrain.
  - node_3d.cpp:1090-1108 hides Node3D children with their parent.
  - The tiles would have stayed visible: they sit under the plain-Node TerrainTiles, and visibility passes only through
    Node3D parents (node_3d.cpp:155-162).
- Done instead, in terrain_tiles.gd `_cut()`, guarded by `layers != 0`:
  - hide only the render instance (`RenderingServer.instance_set_visible(terrain.get_instance(), false)`);
  - set `layers = 0`;
  - show it again (`is_visible_in_tree()`).
- Why it unpairs cleanly (renderer_scene_cull.cpp):
  - Hiding calls `_unpair_instance` (:1046-1062, :1916-1924) while the old mask still matches each light's cull mask,
    so `_instance_unpair` (:301-322) erases both sides of each pair.
  - With mask 0, `_instance_pair` (:176-196) inserts no light.
  - `get_instance` is bound (visual_instance_3d.cpp:178).
  - The node's `visible` is never touched.

### PERF-4 (2 of 8 worker threads): done, with a different ratio from the report's
- project.godot [threading]:
  - `max_threads=-1`: the processor count (os.h:358, worker_thread_pool.cpp:816-820).
  - `low_priority_thread_ratio=0.45`. The report asked for 0.5-0.75. Why not that:
    - `wait_for_group_task_completion` is a plain semaphore wait; it does not help run items (worker_thread_pool.cpp:727-742).
    - FrameJobs' per-frame group (high priority) is joined that way on the main thread.
    - The render and physics servers each keep a pump task on the pool.
    - 0.45 is the largest ratio that still leaves both pumps plus one thread for FrameJobs at every size (4 threads: 1
      low, 8: 3, 12: 5, 16: 7).
    - At 0.5 a 4-core machine would have 2 low slots and nothing left, so the frame would wait on long work.
    - On 8-12 cores this is still 50-150 % more low-priority slots than today's 2. The land, ground-map and flora group
      tasks are low priority too, so loads gain.
  - `max_threads=-1` is also option 3 of PROBLEMS.md:338 (the physics race, which Luke left open). The report asks for it
    under PERF-4. Reverting it is one line.
- realm_nav:
  - The bake tasks are high priority: ahead of every low-priority synthesis (worker_thread_pool.cpp:250-260).
  - Workers = clamp(processor count - 3, 1, 3), so a late bake running into play leaves the pumps and one thread for
    FrameJobs (on 4 cores: 1 worker).
- The ledger's header documents the budget.

### PERF-5 (lava: 2.5 ms a frame, a second full pass): done
- lava_works.gd: `SLICE_US` 2500 -> 1000 in play; `SLICE_COVER_US` 15000 under the cover (was SLICE_US * 6).
- The first map under the Realm waits until either:
  - the nav stage has started for THIS night (RealmNav.info now carries `key`, and `root` = the night's instance id,
    because `info` is a static a previous night leaves behind); or
  - the build is done (a night without the nav).
- So every build collider is in when it maps. It ran mid-build before, which is why a second pass existed.
- It is keyed in GenCache on the nav's key (every WORLD collider described) plus w, h, CELL, REACH, origin and y, and
  salted by lava_works.gd's source.
  - A warm boot casts no ray.
  - It is stored only if the box did not change while its rays ran.
  - The cover still holds while `mapping > 0` (loading_screen.gd:304-310).
- Later checks: 8 s after the first map lands, and on RealmStream's `drained`.
  - Each is one box shape query listing the static colliders the rays can reach (not AnimatableBody3D).
  - The same list means no rays: `LAVA banks unchanged: the same N colliders in the box, no rays`.
  - Otherwise only the cells under colliders that came, went or moved are cast again: boxes, spheres, capsules,
    cylinders, convex hulls and small trimeshes are bounded; anything else maps in full.
  - One map at a time; a box still changing as its rays end asks for at most two more.
- Not covered: a collider whose shape data is edited in place (same resource, same transform) is not seen as a change.
  This is in-session only, since the GenCache key comes from the nav's description.

### PERF-6 (REALM_PROF across awaits): patch for realm.gd below (not my file)

### PERF-7 (late nav install outside the physics window): done
- realm_nav `_land_late`: `await Phys.window(tree)`, then a validity re-check, before `_finish_task(); _install(...)`.

### PERF-8 (nine node_added hooks): the dispatcher is done (core/util/node_hooks.gd); the nine sites are patches below
- `NodeHooks.watch(owner, filter, handler, scenes_only := false)`:
  - `filter` is an engine class (StringName) or a Script.
  - One `node_added` connection per tree.
  - The matching watches are worked out once per engine class (`ClassDB.is_parent_class`).
  - A Script filter is checked natively (`is_instance_of`), so CampRite's watch (it extends plain Node) costs no
    GDScript call for other nodes.
  - `scenes_only` skips every node that is not an instanced scene's root (realm_assets).
  - A watch ends when its owner leaves the tree, which also fixes the two static hooks outliving the night.
- Not measured. Per node it is one GDScript call plus a lookup, instead of nine calls.

### PERF-9 (TickPhase broken): the lint rule is done; the sites are patches below
- tools/lint.sh: a ratchet of its own, tools/lint_tick_baseline.txt (`path count`, rewritten by `--update`). It counts
  `t -= <frame time>`, then `if t <= 0` within 6 lines, then `t = <positive number|CONST>` within 4 lines.
- The count moves as other fixers convert sites (brazier.gd, stamina.gd, player_vitals.gd and hud_rest.gd were
  converted during this session). The baseline is the tree as of this writing: 58 sites in 41 files.
- My awk agrees with a separate Python scan on the same tree.
- Excluded as not periodic: resets to 0 or -1 (horse.gd `_leave_t = 0.0`, life_director.gd `_rescan_t = -1.0`,
  life_flock.gd `_t = 0.0`).

### PERF-10 (debug folder load-bearing): perf_watch done; the move of the pass is a patch for realm.gd and main.gd
- perf_watch.gd:
  - NEW `static func wanted()`: an editor build, `--dev`, `--perf-watch`, or any measurement flag it reads.
  - `_snap_t` / `_tp_t` count down only when `--snap=` / `--tp=` / `--tp3=` (or `--calm`, unchanged behaviour) is given.
  - `_realm_built()` is no longer looked up every frame for every run.
- `Atmosphere.post_build` is idempotent (atmosphere.gd:533-536, the `post_built` meta), so it can move to realm.gd and
  PerfWatch's call becomes a no-op. The main.gd gate must land with or after the realm.gd patch, or the pass is lost.

### PERF-11 (AGENT_HEIGHT): done
- realm_nav: 1.875 = 15 cells of 0.125, which is what the bake already used after ceiling it.
- Any edit of realm_nav.gd re-salts its GenCache entries (gen_cache.gd:10), so the first boot after this re-bakes the nav
  once regardless.

### PERF-12 (quit_probe does not compile): done
- tools/quit_probe.gd prints `TaskLedger.owed()`, and names nodes holding a `_task` id the ledger does not owe. It never
  calls `is_task_completed` on an id that may already be freed (that errors, worker_thread_pool.cpp:393-398).

### PERF-13 (dwarf_rig batch skipped on abandon): verified as described; patch below

### PERF-14 (unheard signals): verified with `tools/code_graph.py signal` (30 Nov); patches below
- `realm_stream.gd drained` is now heard (lava_works connects it): wired, not deleted.
- `hearth.gd xp_changed`: zz/loot_r33_test.gd:207 connects it. Keep it.

### PERF-15 (AreaStreamer streams nothing): patch below (area_streamer.gd, main.gd)

### PERF-16 (quit order): patch below (settings.gd, travel.gd)

### PERF-17 (code graph misreports groups): done
- tools/code_graph.py resolves a group named by the file's own string const (`add_to_group(GROUP)`, `SID`) or by
  another script's (`Lamp.GROUP`, through class_name, autoload or preload alias).
- fire_flight, lamp, loot_chest, progression, realm_discovery and updraft now each show their `add`. None of the 120
  groups is left unresolved.

### PERF-18 (uncalled code)
- Done: core/util/save_dir.gd `redirected()` deleted (no reference in .gd/.py/.sh/.tscn).
- Re-checked on 30 Nov, zero references, patches below: world_lanes.gd `_on_runtime_lane`, summit_raid.gd
  `edge_points`, thorn_henge.gd `_realm_head_dir`, core/vfx/cast_fx.gd `swipe`, core/vfx/real/real_curves.gd
  `anticipation`, synth_kit.gd `lowpass` (:140, the report's :132) and `highpass` (:148, the report's :140).
- NOT found now: wonder_kit.gd and story.gd have no function without references today (lines moved; possibly already
  removed by their owners). Skipped.
- nav_assist.gd `path()` (tests only): left; zz uses it.

### The crash-on-quit table (section 3)
| # | Now |
|---|---|
| A lava | Ledger, static method, `_exit_tree` wait (mine, done) |
| B nav bake | Ledger, static method, high priority, no dropped ids, drain connected first (mine, done) |
| C NavAssist | Patch (static `_search`, ledger) |
| D QuestTrail | Ledger + engine-method Callable (done) |
| E boss themes | Patch (static `_build_job` without the GDScript capture, ledger) |
| F gloom drone | Ledger, static method (done) |
| G method-callable tasks | cue_bank, score_stems, landmark_voices, interior_beds, disk_hygiene, world_map, minimap: patches; bell_voice: done |
| H group tasks | Unchanged (groups free their own tasks). dwarf_rig: PERF-13 patch |
| I threaded loads | Ledger `load_request/load_get/warm`: patches |
| J render-thread lambdas | rd_mirror (mine, done) |
| K separate render thread | Luke's call (unchanged) |
| L physics race | Engine (PROBLEMS.md:317-339); `max_threads=-1` narrows it |

### Line-level notes (coverage table)
- core/util/phys_late.gd (":44, :59 a query copy per late frame"): done. One copy per key is refreshed instead of a
  new one per late ask. The latest ask is still the one asked at the tick.
- core/util/mesh_stamp.gd (":136-138 an array per triangle"; the file has 57 lines, the real site was :42/:44): done.
  The part's index block is offset and rewound in place, then appended once. A trailing partial triangle is dropped;
  before, it errored.
- core/world/gloom_drone.gd ("resynthesised every boot"): done. Its samples are kept in GenCache (`KEY`, salted by its
  source) and stored at `release()`, not in play. A warm boot starts no task.
- core/util/frame_jobs.gd ("safe given PERF-4's cap"): kept safe. See the 0.45 ratio and the bake's worker count.
- autoload/travel.gd (":171-180, a timed-out threaded request never collected"): the ledger collects it at the quit
  once the patch is in.
- core/util/disk_hygiene.gd (":75 report written from a worker"): patch below.
- core/util/mac_helpers.gd ("blocks quit up to 1.5 s"): PERF-16 patch (save first).
- autoload/light_grid.gd ("cheap as measured"): no change.
- Load-time hot spots (flora placement, per-pawn spawn): in others' files; no finding to implement.

## Patches for files owned by others

Line numbers are as of 30 Nov, during this session; other fixers are editing these files, so match on the text.
The constant is the same everywhere: `const TaskLedger := preload("res://core/util/task_ledger.gd")`, added beside each
file's other preloads. Ledger rule: replace BOTH a site's add and its waits. A task added through the ledger but waited
for with WorkerThreadPool directly makes the ledger's drain wait on a freed id ("Invalid Task ID").

### P1. Task ledger sites (PERF-1, PERF-12)
- core/audio/cue_bank.gd (+const)
  - :229 `_task = WorkerThreadPool.add_task(_work, false, "cue_bank")` -> `_task = TaskLedger.add(_work, "cue_bank")`
  - :245 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
  - any `WorkerThreadPool.is_task_completed(_task)` -> `TaskLedger.done(_task)`
- core/audio/score_stems.gd (+const)
  - :35 `_task = WorkerThreadPool.add_task(_work, false, "score_stems")` -> `_task = TaskLedger.add(_work, "score_stems")`
  - :41 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- core/audio/landmark_voices.gd (+const)
  - :47 `_task = WorkerThreadPool.add_task(_work, false, "landmark_beds")` -> `_task = TaskLedger.add(_work, "landmark_beds")`
  - :53 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- core/audio/interior_beds.gd (+const)
  - :51 `_task = WorkerThreadPool.add_task(_work, false, "interior_beds")` -> `_task = TaskLedger.add(_work, "interior_beds")`
  - :64 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- core/util/disk_hygiene.gd (+const; listed as another fixer's in my brief)
  - :30 `_task = WorkerThreadPool.add_task(_work.bind(logs, cache), false, "disk_hygiene")` ->
    `_task = TaskLedger.add(_work.bind(logs, cache, _out), "disk_hygiene")`
  - :36 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`, then `report = _out[0] if _out[0] is Dictionary else report`
  - Coverage note ":75 report written from a worker": add `static var _out: Array = [null]`; change
    `static func _work(logs: String, cache: String)` to `(logs: String, cache: String, out_box: Array)`, and :75
    `report = out` -> `out_box[0] = out`. `report` is then only written on the main thread, after the wait.
  - Its doc lines 10-11 say PerfWatch starts and waits it; after P8 that is realm.gd.
- core/enemy/nav_assist.gd (+const; table row C)
  - :232 `_running = _running.filter(func(id: int) -> bool: return not WorkerThreadPool.is_task_completed(id))` ->
    `... return not TaskLedger.done(id))`
  - :246-249, the lambda, ->
    `_task = TaskLedger.add(_search.bind(q, r, us), "NavAssist path")`
    with a new `static func _search(q: NavigationPathQueryParameters3D, r: NavigationPathQueryResult3D, us: Array) -> void:`
    whose body is `var t := Time.get_ticks_usec()` / `NavigationServer3D.query_path(q, r)` / `us[0] = Time.get_ticks_usec() - t`
  - :259 `if not WorkerThreadPool.is_task_completed(_task):` -> `if not TaskLedger.done(_task):`
  - :262 and :273 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- core/life/wildlife/boss_themes.gd (+const; row E)
  - :141 `var scr: GDScript = get_script()`: delete it. A bound or captured GDScript held by a leaked task is the crash
    itself.
  - :144-150, the lambda, -> `var task := TaskLedger.add(_build_job.bind(id, box, m), "boss theme " + id)`
    with a new `static func _build_job(id: String, box: Dictionary, m: Mutex) -> void:` whose body is
    `var b := _fetch(id, "base")` / `var h := _fetch(id, "high")` / `m.lock()` / `box["bytes"] = [b, h]` /
    `box["done"] = true` / `m.unlock()`. `_fetch` is a static func (:185).
  - :166 `WorkerThreadPool.wait_for_task_completion(int(job[0]))` -> `TaskLedger.wait(int(job[0]))`
  - :175 `WorkerThreadPool.wait_for_task_completion(int((_pending[id] as Array)[0]))` -> `TaskLedger.wait(int((_pending[id] as Array)[0]))`
- ui/world_map.gd (+const)
  - :676 `_task = WorkerThreadPool.add_task(_compute)` -> `_task = TaskLedger.add(_compute, "world_map")`
  - :677 `elif _task >= 0 and WorkerThreadPool.is_task_completed(_task):` -> `elif _task >= 0 and TaskLedger.done(_task):`
  - :678 and :203 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- ui/minimap.gd (+const)
  - :732 `_task = WorkerThreadPool.add_task(_paint)` -> `_task = TaskLedger.add(_paint, "minimap")`
  - :733 `elif WorkerThreadPool.is_task_completed(_task):` -> `elif TaskLedger.done(_task):`
  - :734 and :745 `WorkerThreadPool.wait_for_task_completion(_task)` -> `TaskLedger.wait(_task)`
- Group tasks (realm_land, ground_map, flora_emit, far_detail, secrets/kit, frame_jobs, dwarf_rig, cover_sim): no change.
  Groups free their own tasks (worker_thread_pool.cpp:136-139).

### P2. Threaded loads (table row I)
- autoload/travel.gd (+const)
  - :127 `ResourceLoader.load_threaded_request(path)` -> `TaskLedger.load_request(path)`
  - :177 `return ResourceLoader.load_threaded_get(path) as PackedScene` -> `return TaskLedger.load_get(path) as PackedScene`
  - The timeout paths (:178-181) need nothing more: the ledger collects the request at the quit.
- core/audio/music_bank.gd (+const)
  - :49 and :60 `ResourceLoader.load_threaded_request(...)` -> `TaskLedger.load_request(...)`
  - :76 and :104 `ResourceLoader.load_threaded_get(p)` -> `TaskLedger.load_get(p)`
- core/vfx/audio_prefetch.gd (+const)
  - :89 `ResourceLoader.load_threaded_request(_path(_asked), "", false, ResourceLoader.CACHE_MODE_REUSE)` ->
    `TaskLedger.load_request(_path(_asked), "", false, ResourceLoader.CACHE_MODE_REUSE)`
  - :76 and :98 `ResourceLoader.load_threaded_get(p)` -> `TaskLedger.load_get(p)`
- ui/icons/icon_art.gd (+const)
  - :34 `ResourceLoader.load_threaded_request(path)` -> `TaskLedger.load_request(path)`
  - :45 `ResourceLoader.load_threaded_get(path)` -> `TaskLedger.load_get(path)`
  - Its 20 s timeout `return` (:42-43) leaves the rest for the ledger to collect at the quit.
- Cache warms (requested, then a plain `load()`; never collected, and each repeat request counted the token up). Each
  becomes `TaskLedger.warm(<same argument>)`:
  - core/skills/lantern_ward.gd:124
  - core/enemy/boss_kit.gd:103, :111, :113
  - core/enemy/grunt_model.gd:177
  - core/enemy/enemy_body.gd:146

### P3. node_added hooks onto the dispatcher (PERF-8)
The constant is `const NodeHooks := preload("res://core/util/node_hooks.gd")`. Each handler keeps its own checks.
- core/world/fade_guard.gd:42 `get_tree().node_added.connect(_on_added)` -> `NodeHooks.watch(self, &"GeometryInstance3D", _on_added)`
  - Optional, the weakref plus deferred call per mesh (:48): append to an Array instead, and handle it in the next
    `_process`.
- core/weather/cover_materials.gd:44 same line -> `NodeHooks.watch(self, &"GeometryInstance3D", _on_added)`
  (the handler still keeps MeshInstance3D / MultiMeshInstance3D only)
- core/world/light_director.gd:92 -> `NodeHooks.watch(self, &"Light3D", _on_added)`
- core/world/contact_ao.gd:61 -> `NodeHooks.watch(self, &"CollisionShape3D", _on_added)`
- core/world/night_air.gd:102 -> `NodeHooks.watch(self, &"CollisionShape3D", _on_added)`
  - :431-432 (`if get_tree().node_added.is_connected(_on_added): get_tree().node_added.disconnect(_on_added)`) ->
    `NodeHooks.unwatch(self)`
- core/audio/cue_router.gd:95 `get_tree().node_added.connect(_on_node)` -> `NodeHooks.watch(self, CampRite, _on_node)`
- core/world/night_life/interior_light.gd:30 `get_tree().node_added.connect(func(n: Node) -> void:` ->
  `NodeHooks.watch(self, &"Light3D", func(n: Node) -> void:` (the body and the closing paren are unchanged)
- core/world/realm/realm_wayfinding.gd:217-218 (the `is_connected` guard and the connect) ->
  `NodeHooks.watch(root, Brazier, _on_node_added)`. The watch then ends with the night; it outlived it before.
- core/world/realm/realm_assets.gd:34-36 (`if not _watching and root.is_inside_tree():` / `_watching = true` /
  `root.get_tree().node_added.connect(_on_node_added)`) ->
  `if root.is_inside_tree():` / `NodeHooks.watch(root, &"Node3D", _on_node_added, true)`
  - Then delete `static var _watching` (:27). As a static never reset, it also stopped a second night from watching.
- Not changed: core/world/pipeline_warm.gd (a hook for the tour only; it disconnects itself) and
  core/debug/fight_bench.gd (a dev bench counting every node on purpose).

### P4. TickPhase resets (PERF-9): 58 sites, the tree as of this writing
The rule (umbral-donts "Periodic ticks"): `t = P` -> `t = TickPhase.next(t, P)`.
- Where the timer starts at 0.0, or at P, together with others (ui/compass.gd, ui/minimap.gd and ui/waypoint.gd
  `_load_t := 0.0`, per the report), also start it with `TickPhase.first(self, P)` in `_ready`.
- For a boss's attack cadence (ascended_warden, bone_abbot, thornwarden) `next` keeps the overshoot: each strike comes
  at most one frame sooner, and the cadence no longer drifts later.
- `tools/lint.sh` fails if any file's count rises; `tools/lint.sh --update` tightens the baseline after these land.
- `core/cine/cine.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :505 `_wall_t = WALL_HZ` -> `_wall_t = TickPhase.next(_wall_t, WALL_HZ)`; declared `var _wall_t := 0.0`
- `core/enemy/ascended_warden.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :265 `_star_t = 2.2` -> `_star_t = TickPhase.next(_star_t, 2.2)`; declared `var _star_t := 2.0`
  - :268 `_star_p_t = 4.0` -> `_star_p_t = TickPhase.next(_star_p_t, 4.0)`; declared `var _star_p_t := 3.0`
  - :567 `_gale_fx = 0.18` -> `_gale_fx = TickPhase.next(_gale_fx, 0.18)`; declared `var _gale_fx := 0.0`
  - :628 `_star_t = 0.9` -> `_star_t = TickPhase.next(_star_t, 0.9)`; declared `var _star_t := 2.0`
  - :631 `_star_p_t = 3.0` -> `_star_p_t = TickPhase.next(_star_p_t, 3.0)`; declared `var _star_p_t := 3.0`
- `core/enemy/bone_abbot.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :445 `_wave_t = WAVE_EVERY` -> `_wave_t = TickPhase.next(_wave_t, WAVE_EVERY)`; declared `var _wave_t := 0.0`
  - :588 `_hymn_fx = 0.6` -> `_hymn_fx = TickPhase.next(_hymn_fx, 0.6)`; declared `var _hymn_fx := 0.0`
- `core/enemy/boss_frame.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :89 `_remeasure = 0.2` -> `_remeasure = TickPhase.next(_remeasure, 0.2)`; declared `var _remeasure := 0.0`
- `core/enemy/burrower.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :128 `_trail_t = 0.09` -> `_trail_t = TickPhase.next(_trail_t, 0.09)`; declared `var _trail_t := 0.0`
  - :135 `_trail_t = 0.15` -> `_trail_t = TickPhase.next(_trail_t, 0.15)`; declared `var _trail_t := 0.0`
- `core/enemy/shade.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :614 `_whisper_t = 0.5` -> `_whisper_t = TickPhase.next(_whisper_t, 0.5)`; declared `var _whisper_t := 0.0`
- `core/enemy/thornwarden.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :529 `_erupt_t = ERUPT_EVERY` -> `_erupt_t = TickPhase.next(_erupt_t, ERUPT_EVERY)`; declared `var _erupt_t := 3.0`
  - :534 `_brood_t = 14.0` -> `_brood_t = TickPhase.next(_brood_t, 14.0)`; declared `var _brood_t := 10.0`
- `core/items/loot_bag.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :117 `_name_t = 0.2` -> `_name_t = TickPhase.next(_name_t, 0.2)`; declared `var _name_t := 0.0`
- `core/life/progression/fx/cinder_scar.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :52 `_tick = TICK` -> `_tick = TickPhase.next(_tick, TICK)`; declared `var _tick := 0.0`
- `core/life/progression/fx/ward_aura.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :48 `_pulse_t = PULSE` -> `_pulse_t = TickPhase.next(_pulse_t, PULSE)`; declared `var _pulse_t := 1.0`
  - :56 `_kin_fx = 0.35` -> `_kin_fx = TickPhase.next(_kin_fx, 0.35)`; declared `var _kin_fx := 0.0`
- `core/life/secrets/breath_vent.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :63 `_fx_t = 0.12` -> `_fx_t = TickPhase.next(_fx_t, 0.12)`; declared `var _fx_t := 0.0`
- `core/life/secrets/director.gd`
  - :60 `_seal_t = 2.5` -> `_seal_t = TickPhase.next(_seal_t, 2.5)`; declared `var _seal_t := 0.0`
- `core/skills/nova_wake.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :20 `_tick = 1.0` -> `_tick = TickPhase.next(_tick, 1.0)`; declared `var _tick := 0.0`
- `core/skills/shade_knife.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :67 `_wisp = 0.16` -> `_wisp = TickPhase.next(_wisp, 0.16)`; declared `var _wisp := 0.0`
- `core/skills/tether_chain.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :164 `_head_cd = 0.04` -> `_head_cd = TickPhase.next(_head_cd, 0.04)`; declared `var _head_cd := 0.0            ## the flying tip sheds a core every 0.04 s (TetherFx.head)`
  - :175 `_strain_cd = 0.12` -> `_strain_cd = TickPhase.next(_strain_cd, 0.12)`; declared `var _strain_cd := 0.0`
- `core/skills/tether_drag.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :48 `_dust = 0.2` -> `_dust = TickPhase.next(_dust, 0.2)`; declared `var _dust := 0.0               ## dust off the floor behind the foe every 0.2 s (TetherFx.`
- `core/skills/umbral_well.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :94 `_fx_tick = 0.6` -> `_fx_tick = TickPhase.next(_fx_tick, 0.6)`; declared `var _fx_tick := 0.6                  ## the hold effects (WellFx.hold) every 0.6 s`
  - :101 `_tick = 0.1` -> `_tick = TickPhase.next(_tick, 0.1)`; declared `var _tick := 0.0`
  - :108 `_burn_tick = 0.5` -> `_burn_tick = TickPhase.next(_burn_tick, 0.5)`; declared `var _burn_tick := 0.0`
- `core/story/defend.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :127 `_scan_t = SCAN_S` -> `_scan_t = TickPhase.next(_scan_t, SCAN_S)`; declared `var _scan_t := 0.0`
- `core/story/escort.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :126 `_scan_t = SCAN_S` -> `_scan_t = TickPhase.next(_scan_t, SCAN_S)`; declared `var _scan_t := 0.0`
- `core/story/guide.gd`
  - :137 `_scan = 2.0` -> `_scan = TickPhase.next(_scan, 2.0)`; declared `var _scan := 0.0`
  - :147 `_bark_t = 0.6` -> `_bark_t = TickPhase.next(_bark_t, 0.6)`; declared `var _bark_t := 8.0`
  - :151 `_tip_t = 1.0` -> `_tip_t = TickPhase.next(_tip_t, 1.0)`; declared `var _tip_t := 0.0`
- `core/story/quest_track.gd`
  - :66 `_scan = 2.0` -> `_scan = TickPhase.next(_scan, 2.0)`; declared `var _scan := 0.0`
- `core/story/quest_trail.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :95 `_poll = 0.2` -> `_poll = TickPhase.next(_poll, 0.2)`; declared `var _poll := 0.0`
- `core/weather/cover_sim.gd`
  - :433 `_snap_t = SAVE_EVERY` -> `_snap_t = TickPhase.next(_snap_t, SAVE_EVERY)`; declared `var _snap_t := SAVE_EVERY`
- `core/weather/weather_fx.gd`
  - :384 `_dbg_t = 1.0` -> `_dbg_t = TickPhase.next(_dbg_t, 1.0)`; declared `var _dbg_t := 0.0`
- `core/world/contact_ao.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :245 `_f_t = FOOT_REFRESH` -> `_f_t = TickPhase.next(_f_t, FOOT_REFRESH)`; declared `var _f_t := 0.0`
- `core/world/henge_raid.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :865 `_briar_tick = 0.5` -> `_briar_tick = TickPhase.next(_briar_tick, 0.5)`; declared `var _briar_tick := 0.0`
- `core/world/mount/horse.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :891 `_surf_age = 0.25` -> `_surf_age = TickPhase.next(_surf_age, 0.25)`; declared `var _surf_age := 0.0                ## seconds the cached hoof surface is trusted`
  - :1191 `_tack_t = 1.0` -> `_tack_t = TickPhase.next(_tack_t, 1.0)`; declared `var _tack_t := 0.0`
- `core/world/mount/horse_race.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :331 `_check = 0.1` -> `_check = TickPhase.next(_check, 0.1)`; declared `var _check := 0.0`
  - :335 `_hud = 0.25` -> `_hud = TickPhase.next(_hud, 0.25)`; declared `var _hud := 0.0`
- `core/world/night_life/light_moths.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :87 `_pick = 0.5` -> `_pick = TickPhase.next(_pick, 0.5)`; declared `var _pick := 0.0`
- `core/world/night_life/mystery_lights.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :28 `_poll = POLL` -> `_poll = TickPhase.next(_poll, POLL)`; declared `var _poll := 0.0`
  - :32 `_mote = 2.6` -> `_mote = TickPhase.next(_mote, 2.6)`; declared `var _mote := 0.0`
- `core/world/night_life/weather_life.gd`
  - :143 `_glint_t = 1.0 / 12.0` -> `_glint_t = TickPhase.next(_glint_t, 1.0 / 12.0)`; declared `var _glint_t := 0.0`
- `core/world/realm/landmarks/landmark_voice.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :46 `_t = 0.25` -> `_t = TickPhase.next(_t, 0.25)`; declared `var _t := 0.0`
- `core/world/roam/roam_events.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :227 `_spawn_t = 3.5` -> `_spawn_t = TickPhase.next(_spawn_t, 3.5)`; declared `var _spawn_t := 0.0`
- `core/world/zone.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :195 `_eye_t = 0.25` -> `_eye_t = TickPhase.next(_eye_t, 0.25)`; declared `var _eye_t := 0.0`
- `ui/compass.gd`
  - :68 `_load_t = 0.25` -> `_load_t = TickPhase.next(_load_t, 0.25)`; declared `var _load_t := 0.0`
- `ui/glyph_warm.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :128 `_scan_t = SCAN_S` -> `_scan_t = TickPhase.next(_scan_t, SCAN_S)`; declared `var _scan_t := 0.0`
- `ui/minimap.gd`
  - :165 `_load_t = 0.25` -> `_load_t = TickPhase.next(_load_t, 0.25)`; declared `var _load_t := 0.0`
- `ui/text_director.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :470 `_poll = 0.15` -> `_poll = TickPhase.next(_poll, 0.15)`; declared `var _poll := 0.0`
- `ui/waypoint.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :78 `_load_t = 0.25` -> `_load_t = TickPhase.next(_load_t, 0.25)`; declared `var _load_t := 0.0`
- `world/areas/ossuary/oss_hall.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :1241 `_vis_t = 0.3` -> `_vis_t = TickPhase.next(_vis_t, 0.3)`; declared `var _vis_t := 0.0`
  - :1261 `_restore_t = 0.5` -> `_restore_t = TickPhase.next(_restore_t, 0.5)`; declared `var _restore_t := 0.0`
- `world/areas/ossuary/oss_lift.gd` (add `const TickPhase := preload("res://core/util/tick_phase.gd")` beside its other consts)
  - :57 `_creak_t = 1.6` -> `_creak_t = TickPhase.next(_creak_t, 1.6)`; declared `var _creak_t := 0.0`

### P5. core/world/realm/realm.gd (PERF-6 and PERF-10)
- PERF-6, a "work" column beside the wall time:
  - after `static var prof := {}` (:53) add
    `static var prof_own := {}     ## stage -> usec of its own synchronous calls (prof's wall time spans its awaits, and other coroutines' work done in them: the camps' 52 s spawn showed as the terrain stamp's; perf audit PERF-6, 30 Nov)`
  - after `prof_add` add
    `static func own_add(key: String, since_usec: int) -> void:` / `	prof_own[key] = int(prof_own.get(key, 0)) + (Time.get_ticks_usec() - since_usec)`
  - in `build()`, after `prof.clear()`: `prof_own.clear()`
  - tavern: `Tavern.build(root)` -> `var w := Time.get_ticks_usec()` / `Tavern.build(root)` / `own_add("stage: tavern", w)`
  - summit: `SummitDress.dress(root)` -> the same around it, key `"stage: summit dress"`
  - settle: put `var w := Time.get_ticks_usec()` after `await Phys.window(root.get_tree())` and
    `own_add("stage: terrain settle", w)` before `prof_add("stage: terrain settle", t)`
  - cull scatter: wrap `WorldLanes.own` and `cull_scatter` the same way, key `"stage: cull scatter"`
  - the print loop (`print("REALM_PROF %7.1f ms  %s" % ...)`) ->
    `print("REALM_PROF %7.1f ms  %s  %s" % [float(prof[k]) / 1000.0, k, ("(own %.1f ms; the rest is its awaits, where other work ran)" % (float(prof_own[k]) / 1000.0)) if prof_own.has(k) else "(wall, across its awaits)"])`
  - The terrain stamp's and the modules' own time is inside TerrainStamp.apply and each module's `build`: they print
    "(wall, across its awaits)", so the line no longer passes as their cost.
- PERF-10, the post-build pass moves here from PerfWatch. Add
  `const DiskHygiene := preload("res://core/util/disk_hygiene.gd")`, then after `root.set_meta("realm_done", true)`:
  - `Atmosphere.post_build(root)                   # the post-build performance pass (terrain occluder, flora detail, merges): the build's own, not a debug node's (perf audit PERF-10)`
  - `DiskHygiene.start()`
  - `if not root.tree_exiting.is_connected(DiskHygiene.wait):` / `	root.tree_exiting.connect(DiskHygiene.wait, CONNECT_ONE_SHOT)`
  - `post_build` is idempotent (atmosphere.gd:534, the `post_built` meta); PerfWatch's own call then does nothing.

### P6. world/main.gd (PERF-10 gate, PERF-15), only with or after P5
- :43-45 (`var pw := PerfWatch.new()` / `pw.name = "PerfWatch"` / `add_child(pw)`) ->
  `if PerfWatch.wanted():                  # dev runs and measurement flags only: a player's game carries no debug node (perf audit PERF-10)`
  followed by the same three lines, indented.
- :19 the Ossuary's AREAS entry: add `"keep": true` (see P7).

### P7. core/world/area_streamer.gd (PERF-15)
- In `_process`, after `_sync(p.global_position, false)`:
  `if _all_kept():` / `	set_process(false)                       # every area loaded for good: nothing left to stream at 4 Hz (perf audit PERF-15)`
- Add:
  `func _all_kept() -> bool:` / `	for e in table:` / `		if not bool(e.get("keep", false)) or live(String(e.id)) == null:` /
  `			return false` / `	return true`
- Respawn syncs still come through `Events.respawned` (connected in `_ready`).

### P8. Quit order (PERF-16): save first, then the macOS reap
- autoload/settings.gd:286-288 ->
  `if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:` / `	flush()` /
  `	if what == NOTIFICATION_EXIT_TREE:` / `		MacHelpers.reap()                  # (on a window close Travel reaps after its save: settings are notified first)`
- autoload/travel.gd `_notification` (:288-293): after the `save_game()` block add
  `if what == NOTIFICATION_WM_CLOSE_REQUEST:` / `	MacHelpers.reap()                      # after the save: up to 1.5 s of waiting on macOS's helpers must not come before it (perf audit PERF-16)`
  plus `const MacHelpers := preload("res://core/util/mac_helpers.gd")`.
- Its `_done` guard makes a second call a no-op.

### P9. core/npc/dwarf_rig.gd `warm_finish` (PERF-13)
- :153-159 ->
  ```
  	var group := int(h.get("group", -1))
  	if group < 0 or bool(h.get("finishing", false)):
  		return
  	h.finishing = true                      # (one finisher; the group id stays until it has been waited for, so
  	                                        # warm_abandon_all still waits for and frees a batch abandoned meanwhile)
  	while not WorkerThreadPool.is_group_task_completed(group):
  		await tree.process_frame
  		if int(h.get("group", -1)) != group:
  			return                          # warm_abandon_all waited for it and freed its rigs meanwhile
  	h.group = -1
  	WorkerThreadPool.wait_for_group_task_completion(group)
  ```

### P10. Unheard signals (PERF-14): delete the declaration and each emit
- core/weather/weather_director.gd: :25 `signal began(id: String)`; :116 and :270 `began.emit(id)`
- core/enemy/enemy_spawner.gd: :346 `signal settled_done`; :388 `settled_done.emit()`
- core/story/long_ledger.gd: :25 `signal rank_gained(rank: int)`; :234 `rank_gained.emit(r)`
- core/cine/cine.gd: :33 `signal shot_started(index: int)`, :34 `signal actor_cue(...)`; :452 `shot_started.emit(i)`, :711 `actor_cue.emit(actor, kind, args)`
- ui/quest_offer.gd: :12 `signal accepted(id: String)`, :14 `signal turned_in(id: String, choice: int)`, :15 `signal dismissed`; :416 `accepted.emit(id)`, :425 `turned_in.emit(id, c)`, :431 `dismissed.emit()`
- core/enemy/enemy.gd: :245-247 `signal cast_started(...)`, `signal cast_ended(...)`, `signal evaded()`; :2197, :2230, :2357 their emits.
  The Events copies (`enemy_cast_started` ...) are the live ones and stay.
- core/story/tally.gd: :18 `signal counted(...)`; :88 `counted.emit(...)`
- core/story/defend.gd: :23 `signal broken`; :181 `broken.emit()`
- core/story/escort.gd: :17 `signal fell(checkpoint: int)`; :235 `fell.emit(checkpoint)`
- core/story/story.gd: :45 `signal objectives_changed`; the emits at :181, :370 and :605, and the three Events connects
  that exist only to emit it (:116-119 the brazier_kindled lambda, keeping its `_lit[...] = true` line; :120 seal_broken;
  :122 item_gained).
- Kept: hearth.gd `xp_changed` (zz/loot_r33_test.gd:207 listens) and realm_stream.gd `drained` (lava_works listens now).

### P11. Uncalled functions (PERF-18): delete
- core/world/world_lanes.gd:189 `_on_runtime_lane`
- core/world/summit_raid.gd:348 `edge_points`
- core/world/thorn_henge.gd:337 `_realm_head_dir`
- core/vfx/cast_fx.gd:71 `swipe`
- core/vfx/real/real_curves.gd:47 `anticipation`
- core/audio/synth_kit.gd:140 `lowpass` and :148 `highpass`, and their line in the header (:15)

## Tests to run
Nothing here has been run (Godot was off limits). In order:
1. `godot --headless --path . --import --quit`: registers the two new scripts (task_ledger.gd and node_hooks.gd have no
   class_name, so the class cache does not change).
2. `tools/run_tests.sh --quick`
3. The crash: `tools/run_tests.sh placement` (see the next section; several times).
4. Reached by my files (code_graph impact):
   - nav, nav_reach: realm_nav (high-priority bake, AGENT_HEIGHT, late install; info keys unchanged plus `key` and `root`).
   - rebuild: a second night in one process; realm_nav's static info, the lava's `_nav_keyed`, the ledger's scene drain.
   - cover, world_react: rd_mirror's release with force_sync.
   - story, opening, guide: bell_voice.
   - trail_route, ui_r33: quest_trail's engine-method task.
   - world_sound, critD_sound, gloom_tick: gloom_drone's cache and ledger task.
   - talk_frame, opening, escort_defend: phys_late's copies.
   - arena_gate, boss, grounded, layout_r34: mesh_stamp via henge_raid.
   - crypt_r34, threshold_walk, world_r30: lava_works.
   - r30_design: the T6 abort on the runner.
   - placement_cache, palette, lamps: the Realm build, perf_watch.
5. `tools/lint.sh`. My files add nothing to it; the current failures are other fixers' files.
6. The quit probe, windowed, from the project folder:
   `godot --path . res://tools/quit_probe.tscn -- --wait=8`
   It should print `QUIT_PROBE still owed: [...]` and then exit 0.

## How to confirm the crash is gone
The crash was placement_test's exit 134 / SIGSEGV after "PLACEMENT TEST PASS" (gdb frames in the report; PROBLEMS.md:537-545).
1. Run it six times in a row and count the exits:
   ```
   cd /home/claude/umbralreaches
   for i in 1 2 3 4 5 6; do KEEP_LOGS=1 tools/run_tests.sh placement; echo "RUN $i exit $?"; done
   ```
   Before the fix about half the runs aborted. Six clean exits in a row is the bar (0.5^6 = 1.6 % by chance).
2. In each kept log (the run folder the summary prints):
   - `grep -n "TASK_LEDGER" <log>`: any `still owed` line names a site that did not wait for its own task (fix that
     site). A clean run prints none, or only `cache warms collected at the quit`.
   - `grep -c "did not unpair geometries from light" <log>` must be 0 in a windowed run (PERF-3). Headless runs never
     attach the tiles, so they never printed it.
   - `grep -n "agent_height is ceiled" <log>` must be empty (PERF-11).
   - `grep -n "REALM_NAV bake still running" <log>` should be gone on a warm cache. On a cold one, `REALM_NAV ... baked`
     should come sooner than the 20 s wait (PERF-4).
   - `grep -n "LAVA banks" <log>`: a warm boot reads `from the cache`; a later check reads `unchanged: the same N
     colliders` (PERF-5).
   - `grep -n "REALM_PROF" <log>`: needs P5 to show the own/wall labels.
3. If it still crashes, run it under gdb and use the report's recipe (section 3) to name the script:
   ```
   gdb -batch -ex run -ex bt -ex "frame 2" -ex "info registers rbx" --args /home/claude/godot_bin/godot --headless --path . res://zz/placement_test.tscn
   ```
   Then `x/80gx $rbx` and follow each pointer to UTF-32 "res://" text (`x/40wc <ptr>`). A crash that remains while the
   ledger is silent points at a site still calling WorkerThreadPool directly: the P1 patches.
4. The windowed quit (PERF-2, rows J/K): run `godot --path . res://tools/quit_probe.tscn -- --wait=8` three times.
   "This function (finalize) can only be called from the render thread" followed by "Aborted" comes from the separate
   render thread (thread_model=2): Luke's decision, not fixed here. For comparison, the same run with the engine's
   `--render-thread safe` (the flag PROBLEMS.md uses) should not print it (0 of about 35 single-threaded runs did, per
   the report).
