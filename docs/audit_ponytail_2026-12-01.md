# Ponytail audit, 1 Dec 2026 (`harden/27-nov`, tree as it stands, uncommitted change included)

**What this repo does:** Umbral Reaches is a single-player Godot 4.7.2 game: one night in an open world 1110 x 822 m, built in
code at load (`core/world/realm`) and streamed in while you play. It ships as a Linux `.pck` inside a Mac app.

**Load assumed:** one player on one Mac (M5 Max, 48 GB), sessions of hours, with Return to Title / Load Game / the Deeper Night
rebuilding the night in the same process. The hot paths: per-frame code, the Realm build at load, and the release build,
where a typed call on null is a hard crash, not a script error.

**How this was made:** six read-only passes (player/enemy/skills, world, realm, life/story, ui/autoload/util, tools/tests),
then every finding below was checked again by reading the code at the lines named. Nothing was run except greps,
`tools/lint.sh` and `tools/code_graph.py`. The bake and boot logs in `/private/tmp/claude-501/umbral_logs/` were read.
Every finding was searched for in `docs/PROBLEMS.md`; none is logged there. Logged rows are not repeated.

A sweep of the W18/W19 crash class (the physics space state read outside the physics window, then a typed call on null):
about 15 of the 30 direct `direct_space_state` sites in `core/world` were followed to their callers. All of them run in the
physics window already (`Phys.at_tick`, `await Phys.frame`, `_physics_process`). Nothing new was found there.

---

## Must fix

1. **The three latch endings never happen with cinematics on (the default)** (`core/story/story.gd:610-617`, `:637`;
   `core/story/quest_chains.gd:580`)
   - **What this is:** After the last boss, the flag `ending_rung` makes the Ascension Seal (quest `the_latch`) findable on
     the dais. What you do with it picks the ending card: latched, broken or open.
   - **Problem:** `ending_rung` is set only in `_ending_tick`, the fallback path. When `Cine.play(self, "ending_sky")`
     plays (cinematics are on by default), `_ending()` returns before that path starts, so the flag never comes. The latch
     then opens only through `ending_told`, which is set in the keep's last talk. That same talk shows the card
     (`story.gd:374-380`, `_ending_card`), and `QuestBook.pick("the_latch")` is still empty. So the card is always "THE
     DOOR IS SHUT".
   - **Fix:** `set_flag("ending_rung")` inside the `sky.finished` callback (or just before the `return` at `:617`). One line.
   - **If we skip it:** almost every player gets the same ending. Three endings and their lines are dead content, and the
     game plays differently depending on a settings toggle.

2. **The pack's cache bake throws away every streamed wayside chunk and reports success** (`zz/bake_cache.gd:15-20`;
   `core/world/realm/realm_stream.gd:123-129`, `:248-258`; `core/world/realm/realm_wayside.gd:960-964`)
   - **What this is:** The windowed `--bake-cache --loading` bake calls `rs.drain()` so the far wayside chunks get built
     and their cache entries ship in the pack.
   - **Problem:** `drain()` runs from `_process`. Physics runs on its own thread, so there `Phys.space()` is null, and
     each wayside step returns `false`. `run_to_end` spins 100,000 times, prints "a job never finished" and returns.
     `drain()` then clears the queue anyway. All eight bake logs show it: 58 to 65 "RealmStream: a job never finished"
     errors, then "STREAM drained: 58 queued jobs ... 0 steps". None of those chunks reach `art/realm_cache`.
   - **Fix:** call `drain()` in the physics window (`await Phys.window(get_tree())` first, or from `_physics_process`).
     Make `run_to_end` stop at the first null space with a `push_error`, instead of spinning and dropping the job.
   - **If we skip it:** every pack builds about 60 wayside chunks cold behind the loading cover, and the bake still looks
     clean.

3. **Two lazy tables are filled by several worker threads at once on one cache path: a crash at load in release**
   (`core/world/realm/rift/scorch.gd:241-249` `prepare`; `core/world/realm/realm_layout.gd:78-108` `_frames`; reached from
   `realm_land.gd:615` and `:770-779` inside the threaded `_mesh_row` / `_ring_data`)
   - **What this is:** Both are static "fill once, on first use" tables. On a full cache miss the main thread fills them
     first, so they are safe.
   - **Problem:** suppose the land's heights entry hits but the meshes entry misses. That happens after a quit during the
     ~3 s mesh build, or when disk eviction removes one of the two entries. Then the first callers are the worker rows.
     Several threads `resize` the same `PackedFloat32Array`s at once, which can crash the release build or corrupt the
     heap. A row that reads `_burn` after the resize but before the fill gets zeros, so the rift loses its ash colour. That
     result is then stored in the cache. `_frames()` has the same flaw: it assigns `_fr` first and then fixes the
     `Vector2.INF` entries in place, so another thread can see half-made frames. `RealmLayout.prepare()`'s own comment
     records the same bug class (path_index_q, 25 Nov).
   - **Fix:** in `RealmLayout.prepare()` (main thread only) add `_frames()` and
     `preload("res://core/world/realm/rift/scorch.gd").prepare()`. Two lines.
   - **If we skip it:** a rare crash at load, or wrong ground colour that stays until the cache key changes.

## Should fix

4. **The nav mesh cache almost never hits, and the nav misses the late wayside walls** (`core/world/realm/realm_nav.gd:106-111`,
   `:327-369` `_collider_key`; `realm.gd:243`; `realm_stream.gd:134-175`; `core/world/realm/placement_cache.gd:99-110`)
   - **What this is:** The nav mesh is baked from every WORLD collider when the build ends. Its cache key hashes the
     colliders that are there at that moment.
   - **Problem:** in a streamed night, which wayside chunks exist then depends on where the wanderer wakes (the 150 m
     ring). So a Continue from another place gets another key and bakes again. All five boot logs read
     "REALM_NAV ... in 6.1-6.4 s (... baked)": never cached, with polygon counts that differ from boot to boot (375,467 to
     376,599). The lava bank map is keyed on the nav key (`lava_works.gd:291`), so it misses too. The chunks built later
     never enter the nav (360,289 against 375,467 polygons, bake8 against boot7), so foes path into those walls. The
     placement cache has the same hole: its key adds `--stream` but not which chunks existed, so picks made for one wake
     point are reused at another.
   - **Fix:** keep wayside chunk bodies out of the nav parse and out of `_collider_key`, the way ward seals are lifted
     with `nav_pass`. The key then stops depending on the wake point, and the placement passes can skip those bodies the
     same way.
   - **If we skip it:** about 6 s more load on most boots, and foes that walk into late walls.

5. **The first save switches off the loot-bag cap for every bag on the ground** (`core/items/loot_bag.gd:32-35`, `:95-106`;
   `autoload/travel.gd:323`, `:352`)
   - **What this is:** At most 24 bags (`LIVE_CAP`) should lie on the ground. Past that, the oldest is poured into the
     satchel.
   - **Problem:** every save sets `kept = true` on every standing bag (there are 76 `save_soon` call sites), and the setter
     also pins the bag. `_cap_live` skips pinned bags, so after any save the cap counts only bags dropped since then.
     Bags you leave behind pile up without limit: each has a beam, particles, a Label3D and a 2 Hz timer. Each one is also
     copied into every save, and Continue lays them all back.
   - **Fix:** drop `set_meta("pinned", v)` from the setter. When a culled bag that was `kept` is poured (`_exit_tree`),
     call `Travel.save_soon()`, as `take()` already does at `:226`.
   - **If we skip it:** in a long night the bag count and the save file grow without limit.

6. **Two "briar root" slows go around Afflict and break the Tether Anchor and the freeze**
   (`core/life/progression/fx/ward_aura.gd:130-147`; `core/life/progression/skills/step.gd:114-133`;
   the rule: `core/skills/afflict.gd:142-170`)
   - **What this is:** `Afflict.hold` / `_settle` is the one speed rule for a foe: anchor 0, freeze 0.02, briar 0.45,
     chill 0.7.
   - **Problem:** the Bramble Ward and the Briar Antler step set `walk_speed = base * 0.45` themselves and put `base`
     back from their own timer. Take a foe pinned by the Tether's anchor (speed 0) inside a Bramble Ward: it is set back
     to 45% every 0.25 s and walks out of the pin. A frozen foe in the ward creeps the same way. The ward's restore timer
     also wipes a chill until Afflict's next tick.
   - **Fix:** in both places replace the hand-written meta, speed and restore timer with `Afflict.hold(e, &"briar", 900)`
     (ward) and `Afflict.hold(e, &"briar", 2000)` (step). Keep their marks and effects. About 12 lines fewer.
   - **If we skip it:** two build combinations quietly break, and the next slow will copy the wrong version.

7. **The loading screen's warm-up casts use up the first spell's story line** (`ui/loading_screen.gd:633-649`;
   `core/story/wanderer_voice.gd:36-58`)
   - **What this is:** The first cast of each spell plays a once-ever line and saves the flag `cast_<id>`. To compile
     shaders, the loading cover casts every known spell (`sb.try_cast(i, 1.0, true)`), which emits `Events.skill_cast`.
   - **Problem:** under the cover, the wanderer is not in a fight, no dialogue is open, and more than 20 s have passed
     since boot. So `_on_cast` sets and saves `cast_bolt` and narrates the line unseen. On a new game the player's real
     first bolt then says nothing, permanently. (From reading; confirm with one new-game run.)
   - **Fix:** in `_on_cast`, return while the loading screen is up (`get_first_node_in_group(&"loading_screen") != null`
     or the loading screen's own flag). One line.
   - **If we skip it:** every new player loses the first spell's line.

8. **Thunder makes about a dozen new audio buses every night, never removed** (`core/weather/weather_sounds.gd:36-37`,
   `:143-160`, `:216-231`)
   - **What this is:** each thunder player gets its own low-pass bus, keyed by the player's instance id in a static dictionary.
   - **Problem:** a new night (Return to Title then Continue, Load Game, the Deeper Night) makes new players with new ids:
     5 players + 5 tails + 1-2 rumbles = 11-12 new buses. Nothing calls `remove_bus`, and `session_state.gd` does not
     reset `_bus` / `_tails`. `_tails` also keeps freed nodes in a static. After ten reloads there are about 115 dead
     buses, and each `add_bus` locks the audio thread.
   - **Fix:** name the bus from a stable key (`"Wx" + String(p.name)`) and reuse it when
     `AudioServer.get_bus_index(nm) >= 0`, as `mix_director.gd:67` and `score_director.gd:142` already do. About 3 lines.
   - **If we skip it:** the bus list grows for the whole session.

9. **Foes from lost roaming events and fallen watch posts are never freed** (`core/world/roam/roam_events.gd:364-367`;
   `core/world/watch/watch.gd:346-354`)
   - **What this is:** An incursion, procession or tear spawns 3 to 5 foes. A watch assault sends 3 to 7.
   - **Problem:** when an event ends lost (240 s) or a post falls, the code forgets its foes but leaves them alive. Nothing
     else owns them. Procession foes keep `patrol` and are never at rest, so they take the full physics tick for good, and
     all of them join every whole-group `Groups.ENEMY` scan. Ignore one event every few minutes, and over a 2-3 hour
     session that is tens of extra live foes.
   - **Fix:** in `_end(false)` and `_fall`, `queue_free()` the living foes that are out of view (`_out_of_view`, which the
     pilgrim already uses).
   - **If we skip it:** the live foe count and the per-tick cost only grow.

10. **Two night statics are not reset for the next night** (`core/world/mount/horse_race.gd:34`, `:88-91`, `:563`;
    `core/world/night_life/moon_course.gd:26`, `:91-96`; `core/world/session_state.gd`)
    - **What this is:** `HorseRace.line_at` holds the start line while a race is on. `MoonCourse.eclipse_done` marks the
      night's one eclipse as played.
    - **Problem:** quit to the title in the middle of a race. Nothing runs `_end`, so `line_at` stays set. In the next night
      (any slot) Hearthward's race routine and up to eight folk walk to an empty start line and stand there. Load another
      save after an eclipse, and that night has no eclipse and no eclipse sound (`soundstage.gd:39`).
    - **Fix:** in `SessionState.reset_night()`: `HorseRace.line_at = Vector3.INF` and `MoonCourse.eclipse_done = false`.
      Two lines. If "once per run" means once per process, list the eclipse flag under "kept on purpose" instead.
    - **If we skip it:** villagers stand at a phantom race, and later saves lose the set piece.

11. **A world test killed for memory can count as a pass** (`tools/run_tests.sh:143-145`)
    - **What this is:** two secrets tests print PASS and then kill themselves (exit 137). The runner passes any exit 137
      with "PASS" in the last three log lines.
    - **Problem:** 13 world tests print one "PASS" per check (for example `boss_test.gd:73`). macOS's memory guard kills with
      SIGKILL, which is also exit 137. A ~5 GB world test killed right after a "BOSSTEST PASS <check>" line is reported
      "PASS (self-kill after PASS)", and its remaining checks never ran. (The runner's own timeout is a separate branch and is fine.)
    - **Fix:** accept 137 only with the two self-killers' final lines (`SECRETS TEST PASS|SECRET EXPANSION TEST PASS`).
      Better: let those two tests `quit(0)` and delete the branch.
    - **If we skip it:** a half-run world test shows green and lets a pack through.

12. **Two gate tests can never fail** (`zz/persist_test.gd`; `zz/palette_test.gd:25-28` with `tools/fast_tests.txt:20`)
    - **What this is:** the runner passes a test that exits 0 and prints no FAIL.
    - **Problem:** `persist_test` boots the whole world (~5 GB), prints counts and quits. It has no check. `palette_test`
      is in the quick tier, but the runner is always headless, where the test prints "PALETTE SKIP headless" and exits 0.
      Two green results that have never measured anything.
    - **Fix:** delete `persist_test` (or turn its print into a check). Take `palette` out of `fast_tests.txt`.
    - **If we skip it:** false green, and one wasted world boot per full run.

13. **The quest audit never checks condition strings or the quest ids they name** (`core/story/quest_chains.gd:906-981`)
    - **What this is:** `audit()` is the data check that act2_test, quest_test, quests_r38_test and quest_migrate_test run.
    - **Problem:** it parses neither `avail` nor step `cond`, and never checks that `qd:x` / `qat:x:n` / `qp:x:` name a real
      quest. A typo like `qd:wf_whee1` makes `QuestBook.done()` quietly return false, so the chain never opens and no test
      fails. The data is clean today (every reference was checked headless), so this is a missing test, not a live bug.
    - **Fix:** in `audit()`, run `VillageState.audit_cond` on each `avail` and `QuestDB.audit_cond` on each `cond`. For q/qat/
      qd/qp/qc terms, check `QUESTS.has(id)` and the step range. About 12 lines.
    - **If we skip it:** the next renamed quest id silently locks a chain.

14. **The code graph does not rebuild after a rename or a delete** (`tools/code_graph.py:101-111` `stale()`)
    - **What this is:** the graph rebuilds only when some `.gd`/`.tscn` is newer than `graph.json`.
    - **Problem:** `git mv a.gd b.gd` keeps the file's old modification time, and a deleted file leaves nothing newer behind.
      So `who`, `impact` and `find` still answer from the old graph: `b.gd` is missing and `a.gd`'s links still show.
      AGENTS.md makes this the check to run before a move or a delete, which is exactly when it is wrong.
    - **Fix:** `stale()` also returns True when the set of walked files differs from `graph.json`'s `files` keys. About 3 lines.
    - **If we skip it:** an agent renames a file and the graph tells it nothing links there.

15. **The ratchet lint misses `.call(&"name")` and `callv("name")`** (`tools/lint.sh:28`, the `.call(_deferred)?\("` regex)
    - **What this is:** the lint stops call-by-name strings from rising.
    - **Problem:** the StringName and `callv` forms are the same call-by-name, but the regex needs `("`. Eight live uses go
      uncounted (`enemy.gd:432`, `character_rig.gd:437` and `:445`, `hearth.gd:438`, `quad_rig.gd:98`, `grunt_skin.gd:62`,
      `fight_bench.gd:230` and `:232`), and a new one passes the ratchet.
    - **Fix:** `\.call(_deferred|v)?\(&?"` in both the match and the `gsub`, then `tools/lint.sh --update` once.
    - **If we skip it:** adding an `&` gets around the ratchet.

16. **A damaged nav cache entry leaves every later night with no nav mesh** (`core/world/realm/realm_nav.gd:109-129`)
    - **What this is:** on a `navq` cache hit, the collider parse is skipped.
    - **Problem:** if the hit is the wrong shape or any tile's `_fill` fails, the code falls through and bakes from the
      empty, unparsed `source`. The `has_data()` guard only applies when there was no hit. Every tile bakes empty,
      `_install` prints "nothing baked" and saves nothing, so the same bad entry is read again on every load.
    - **Fix:** decide whether the hit is usable first. Whenever it is not used, run `parse_source_geometry_data`, inside the
      seals' `nav_pass` lift.
    - **If we skip it:** one bad entry leaves foes on flat steering for good, with only a warning.

## Nice to have

17. **The title screen and Continue can pick different files for one slot** (`autoload/travel.gd:595-603` against `:733-758`)
    - **What this is:** the title's slot line (`slot_summary`) and the load (`_read_save`) each decide which file stands for the slot.
    - **Problem:** the main file is unreadable, a `.tmp` was cut off after `[progress]`, and the `.bak` is good. The title
      shows the `.tmp`'s newer counts, but Continue loads the older `.bak` (it reads a thin `.tmp` last).
    - **Fix:** one shared picker for both, plus one case in `zz/save_recover_test.gd`.
    - **If we skip it:** the title promises the wrong save exactly when a save is damaged.

18. **The shipped cache's salt manifest is rewritten in place** (`core/world/realm/gen_cache.gd:108-118` `_note_salt`)
    - **What this is:** during a bake, every new salt rewrites `art/realm_cache/_salts.bin` with `FileAccess.WRITE`, which
      truncates the file first.
    - **Problem:** a bake that dies mid-write leaves the file truncated. `_read_manifest` then returns `{}`, and the export
      trusts every entry, stale ones included. Windowed bakes are known to abort (W46).
    - **Fix:** write `_salts.bin.tmp` and rename it over the old file, as `save_var` already does. About 3 lines.
    - **If we skip it:** in rare cases stale meshes ship without anyone noticing.

19. **The fight bench, `--bench` and the F3 overlay stall the render thread to read frame times**
    (`core/debug/fight_bench.gd:550-553`; `core/debug/main_harness.gd:94-96`; `ui/hud.gd:367-368`)
    - **What this is:** they call `viewport_get_measured_render_time_cpu/gpu` from the main thread. With the renderer on its
      own thread, that waits for the frame in flight (`render_read.gd:5-9`).
    - **Problem:** the bench's FIGHT frame times include stalls the bench causes itself, and `--bench` stalls every frame.
      The perf work reads these numbers.
    - **Fix:** use `RenderRead.Stats`, as `perf_watch.gd:529` already does.
    - **If we skip it:** the measured frame times read worse and spikier than real play.

20. **Dead code** (lean)
    - **What this is:** code that nothing calls. Each item was checked by a word search over the whole tree, including
      `zz/`, `tools/`, scenes and string `.call`s.
    - **Problem / Fix:** delete:
      - 48 hand-run `zz/` probe and shot scenes that no doc, tool, test or script names: about 6,300 lines (list in the
        tools pass: `horse_studio`, `merge_census`, `vista_perf`, `god_save`, `move_seq`, `village_studio`, ...). Keep only
        the ones Luke recognises.
      - `tools/prune_rock_cache.gd`, `tools/light_audit.gd` (its header says it was never run) and
        `tools/wanderer_roundtrip.gd`: about 165 lines.
      - `core/debug/check.gd` `ok`, `shader_set`, `vec3_of`, `_near`: about 35 lines, and they ship.
      - `RealmStream.ensure()` and `force_on` (`realm_stream.gd:33`, `:66-67`, `:222-244`): about 26 lines. Its teleport
        was reverted, and it would hit finding 2's null-space bug.
      - `CampThin.dropped_ats` (`core/enemy/camp_thin.gd:154-165`): about 12 lines. Its comment promises dressing that never happens.
      - `QuestBook.label()` (`quest_book.gd:449-452`), which returns its input: about 5 lines with its two callers.
      - `VillageState.audit_cond` copies `QuestDB.audit_cond`'s loop and key list. Have it drop its own terms and call
        `QuestDB.audit_cond`: about 8 lines.
      - `Interiors.clear()` has no caller (`interiors.gd:17-21`). Call it from `reset_night`, or delete it: 3 lines.
    - **If we skip it:** about 6,500 lines that still have to parse, still drift, and can mislead the next reader.

Left out: one smaller finding. Timer lambdas that capture a node (`familiar_fx.gd:45,59`, `warden_peal.gd:53`,
`skill_familiar.gd:97`) print "Lambda capture ... was freed" at teardown. All of them handle the null, and the runner's
`BAD_RE` does not catch the line.

---

**Verdict:** fix 1 (the ending) and 3 (a release crash at load) first, then 2 and 4, which together cost every boot several
seconds. The save, the player tick, the enemy pools and the quest data held up.

**Lean: -6,550 lines, -0 dependencies possible.** (6,300 of it is the unreferenced `zz/` probes.)

**Not checked:** nothing was run (no test, no game, no bake). Findings 3, 4 (the placement part) and 7 are reasoned from the
code. Only partly read: `character_rig.gd`, the enemy kinds besides the base, shade and spawner, most of `core/life/wildlife`,
`secrets`, `folk`, `wayfarers`, `core/npc`, `core/cine`, the ossuary build, `boss_arena.gd`, `lava_works.gd`, `atmosphere.gd`,
most `ui/` panels, `realm_flora.gd` 600-1800, the POI and kit modules, and the bodies of most `zz/` tests. Skipped as asked:
`art/`, `shots/`, `.godot/`, `tools/blender`.
