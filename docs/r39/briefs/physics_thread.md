# r39 brief: physics on its own thread, finished

Luke (22 Nov): "Why did you not finish multi cpu". The physics thread (r39 cpu-threads, merged) is written, but it is switched
OFF (`physics/3d/run_on_separate_thread=false`, see ARCHITECTURE.md's Physics section). With it on, these failed:

- **zz/quest_test:** every time, even run alone. Joram (villager `oswin`) follows the wanderer and walked only 19 m: "FAIL Joram
  reaches the forty-first stone", then "he kneels", the 'Wait here' choice and "faith" fail after it.
- **zz/quests_r34_test:** every time, even run alone. "mere_ferry: step 2 (escort) did not move on".
- **zz/crypt_r34_test, in the full suite only:** the Realm build hung after "REALM encounters in" and before the site dress.
  `realm._run` awaits `Phys.frame` / `Phys.window`, and the physics frame never came: physics_frame stopped, or a deadlock.
  Suspects: NavAssist path tasks on WorkerThreadPool that the main thread waits for, the lava field's worker task,
  NavigationServer async map sync, or a wait on `tree.physics_frame` from inside a physics-frame callback. Alone it passes.
- **zz/encounters_test, in the suite once:** "the camp refills (1 rose)". It passed alone.

With the thread off, all four pass.

## The job
1. **Find and fix why the villagers' follow and escort walks stall threaded:**
   - core/life/village/villager.gd `_follow`, its `PhysLate.fn` probes on keys 20+/40+/60/70/71, the walk set off by `Phys.at_tick`;
   - the escort step in core/story (quest_verbs / escort);
   - anything that treats a first-frame "no answer yet" as blocked for ever.
   Make both tests pass with the thread on, without changing behaviour single-threaded.
2. **Find the build hang and make it impossible.** No wait that can starve: never block the main thread on a worker that needs
   the main thread, and give every await on physics_frame a path that cannot miss.
   - Reproduce under load: run crypt_r34_test alongside several other realm tests at once, the way the suite does.
   - Prove the fix with repeated loaded runs.
3. Switch `physics/3d/run_on_separate_thread=true` back on and update ARCHITECTURE.md.
4. **Convert the ~85 zz dev tools that ray from rendered frames** (probes, shots, zz/trailer.gd: `_process` to the physics tick
   or Phys/PhysLate), so none needs an override.cfg.
5. **Measure once at the end:** the plain perf tour, vsync off, `--loading`, against master taken the same evening.

## Not yours
- The render thread (`rendering/driver/threads/thread_model`), core/vfx, atmosphere's post-build read-backs, the perf
  tour's stats sampling, and the UI panels' textures: the lead is on those in master.
- If you must touch zz/perf_tour.gd for item 4, keep it to the physics-window parts and say so.

## Rules
- **Code graph first:** `tools/code_graph.py impact|who|signal|group|find` before every edit, move or delete.
  List the zz tests `impact` names.
- **Clone:** `/Users/luke/UmbralReaches_phys`, branch `physics-thread`. Plain commits, never push.
  **Commits come only from Luke: never a Co-Authored-By line or any AI attribution.**
- **Tests:** for items 1 and 2 you MAY run quest_test, quests_r34_test, crypt_r34_test and encounters_test (alone and loaded)
  to prove the fixes. Run no other tests: the lead runs the one suite.
- **Godot runs:**
  - Use the shared lock /tmp/umbral_godot.lock through
    /private/tmp/claude-501/-Users-luke-UmbralReaches/10dbc585-c502-4f27-b1e3-a047668e1104/scratchpad/camps_perf/gd.sh
    (watchdog, log cap). For a loaded repro you may hold the lock and start several headless tests under it.
  - Leave 90 s between runs.
  - Never pkill. Never wait on `tail -F`.
- **Never:** dynamic resolution, rebaking main.tscn, cut content.
- **Measuring:** vsync off, `--loading`, never `--luke`.
- **Live checklist:** docs/r39/physics_thread.md.
