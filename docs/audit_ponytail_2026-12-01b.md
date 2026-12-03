# Ponytail audit, 1 Dec 2026, second pass (`harden/27-nov`, the tree as it stands, uncommitted change included)

**What this repo does:** Umbral Reaches is a single-player Godot 4.7.2 game. You play one night in an open world, 1110 x 822 m.
The world is built in code at load (`core/world/realm`) and streamed in while you play. It ships as a Linux `.pck` inside a Mac app.

**Load assumed:** one player on one Mac (M5 Max, 48 GB), sessions of hours, with several nights rebuilt in one process. The hot
paths are per-frame code, the Realm build at load, and the release build. In the release build a typed call on null is a hard crash.

**How this was made:** three read-only passes covered today's new code: the prop and roof collision; weather, cine, folk and
minimap; and the new tools and tests. Then each finding below was read again at its lines. `tools/code_graph.py who` was used
for the callers. Nothing was run. A pure-Python glTF scan of the shipped `.glb` files gave the face counts in 2 and 10.
Rows already in `docs/PROBLEMS.md` (W3, W43, W51, W59-W82, the shelter table at row ~846 and its "Left" list) are not repeated.

**Checked, nothing found:**
- **The W18/W19 class (the physics space read outside the physics step):** the only new hit is in a shot tool (14). `shelter.gd`
  runs in `_physics_process`, and `weather.gd _cover_look` uses `Phys.at_tick`. `weather_play` no longer casts a ray.
  `folk_stage._off_walk` is reached only from `_physics_process`. `pets._step` casts only when `Phys.open()`. The minimap's chest
  rays are in `_physics_process`. `talk_frame` and `cine` use PhysLate.
- **Threads:** every caller of the new static helpers (`PropSolids`, `Shelter.roof_faces`) runs on the main thread, so their
  static dictionaries are safe.
- **FinalSeat `follow`:** the meta `per` matches every setter.
- **The shelter map's packing:** the GDScript side and the three shaders agree (cell x, cell z, height, catch; `posmod` against
  GLSL `mod`). A stale texel can match only its own world cell.
- **`blank.png` when the weather is off:** it is 4 x 4, so the shaders' size guard reads no cover.
- **New statics:** `WxState.cover` and `air_k` are reset.

---

## Must fix

1. **The Broken Keep's far shell becomes invisible walls and ceilings** (`core/world/realm/west_marches_kit.gd:175-176`;
   `core/world/realm/west_reach_kit.gd:72-82`; `core/weather/shelter.gd:159-163`)
   - **What this is:** `Kit.place` turns a ROOFED model's drawn roof into collision (`Shelter.roof_of`). `reach_w_keep.glb` is
     placed with `far_node: "KeepFar"`. Its low-detail far shell is meant to be removed and drawn only from far away.
   - **Problem:** `roof_of` runs inside `Kit.place`, but the far shell is removed only after `place` returns. So the shell's
     faces become a collision body on Layers.PROPS. The faces are solid from both sides. The scan finds 42 floating lids with
     nothing drawn there, for example 84.5 m² at y 25.2 and 27 m² at y 13. The player meets invisible ceilings and ledges on
     a keep he climbs by grapple, and rain stops where there is no roof.
   - **Fix:** in `roof_of`'s skip line, also skip `String(mi.name).contains("Far__")`. One condition.
   - **If we skip it:** invisible walls on a tier-3 place, and wrong shelter there.

2. **Roof collision also covers floors, stairs and ship rigging the player walks on or under** (`core/weather/shelter.gd:109-132`
   `roof_faces`, `:155-164` `roof_of`)
   - **What this is:** every face of a ROOFED model that faces up or down, and stands more than 2.1 m above the model's origin,
     becomes collision, solid from both sides.
   - **Problem:** the 2.1 m is counted from the model's foot, not from the floor under the face. So on any floor above 2.1 m,
     everything that faces up is kept: stone tops, stair treads, deck planks, clutter.
     - `vista_cairn_tower` (climbed by its ramps) gets about 36,000 faces. About 7,500 of them float 0.1 to 1.75 m over its own
       walk surface, for example lids at y 22.6 over the 21.2 top floor.
     - `reach_w_keep` has about 5,800 faces in that same band.
     - On `salt_ship`, the moving rigging and sail (`w2c_*`), the panes and the flame are kept. One rigging face hangs 1.67 m
       over the deck, inside the 1.7 m player capsule.
   - **Fix:** keep only faces that face down (`n.normalized().y < -0.35`). The shelter's ray down still finds them, because the
     faces are solid from both sides. Also skip `w2c`/`w2e` meshes in `roof_of`, as `W2.place` already does. This also halves the
     faces (see 10).
   - **If we skip it:** the player snags on invisible lids, bumps his head under the rigging, and stands on air over stairs.

3. **The minimap's chest check can raise on a freed chest** (`ui/minimap.gd:310`)
   - **What this is:** `_rescan` (in `_process`) queues chests in `_sight_q`, a typed `Array[Node3D]`. The next physics tick
     casts their sight rays.
   - **Problem:** if a chest is freed between the two (a night teardown, a streamed chunk going away), `for c3 in _sight_q`
     raises "previously freed" before `is_instance_valid(c3)` is reached. This is the same pattern as W51(c), which was fixed in
     `talk_frame._crowded`. It is a SCRIPT ERROR in the tests and in debug. (Reasoned from W51(c); not reproduced.)
   - **Fix:** `for e: Variant in _sight_q:`, then `if not is_instance_valid(e): continue`, then cast. Two lines.
   - **If we skip it:** an error at teardown, which the runner's `BAD_RE` counts as a failed world test.

## Should fix

4. **The shelter keeps sweeping when nothing moves** (`core/weather/shelter.gd:200-203`)
   - **What this is:** the shelter map is re-measured 40 cells a tick, nearest first. A new sweep should start when the
     wanderer walks 6 m away.
   - **Problem:** `_i >= _order.size()` also restarts it, so the sweep never stops, even on a clear night with no weather. That
     means up to 80 rays and a 16 KB image copy and upload every tick, forever. Every 2.6 s one tick also runs `trees.within` and
     stamps up to 169 cells per tree in GDScript, which is a spike.
   - **Fix:** restart only on the 6 m move. Once `_i` reaches the end, skip `_sweep` (no rays, no upload). Struck trees and
     doors do not move often enough to need a constant re-sweep. About 2 lines.
   - **If we skip it:** about 400 rays/s and a texture upload at 10 Hz all night, for a map that has not changed.

5. **`SOFT_PROPS` matches by substring, so it gets three props wrong** (`core/world/realm/prop_solids.gd:16-17`, `:57`)
   - **What this is:** props whose file name contains one of these words get no collider.
   - **Problem:**
     - `yard_pen` (4.12 x 1.3 x 3.53 m, `settlement_yards.gd:221`) is not caught. It passes the round test and becomes one solid
       cylinder, radius 1.81 m, that fills the pen over its trough and beasts, with a lid the player can stand on.
     - `yard_hurdles` (`settlement_yards_more.gd:114`) gets the same treatment over the geese.
     - `"straw"` catches `prop_bed_straw`, which has its own `-colonly` collision. So the Deep Halls' bed (`deep_halls.gd:410`)
       has no collision and the player walks through it.
   - **Fix:** add the whole names `"yard_pen"` and `"yard_hurdles"`, and take out `"straw"`. Do not add a bare `"pen"`: it
     matches `sack_open`.
   - **If we skip it:** a solid drum in every yard, and a bed you walk through.

6. **`PropSolids.trimesh` puts thin lattices on the camera's layer** (`core/world/realm/prop_solids.gd:157`; callers
   `realm_pois_east_works.gd:150,211`, `realm_pois_east_marches.gd:769,930`, `realm_pois_south_marches.gd:840`)
   - **What this is:** `trimesh` makes a collision body from a drawn mesh's own triangles. It puts the body on Layers.WORLD. The
     camera arm collides only with WORLD. PROPS exists so the camera does not snap in against props.
   - **Problem:** the derrick lattices, crystal spires, cell slits and corbels are now on WORLD. The camera pops in each time a
     strut passes between it and the player. They also enter the nav parse, and `_collider_key` hashes their faces on every load.
   - **Fix:** give `trimesh` a `layer := Layers.WORLD` argument, and pass `Layers.PROPS` for the derricks, spires, slits and
     corbels. Keep WORLD for the rubble heaps. (The camera effect is reasoned; not played.)
   - **If we skip it:** a jumpy camera at the East Works and the spires.

7. **The fog can stay moon-white after the weather clears** (`core/life/wildlife/weather.gd:390-397`;
   `core/world/gloom_world.gd:79-81`)
   - **What this is:** the weather adds a tint to `fog_light_color` as an offset, and takes the same offset off when it leaves.
   - **Problem:** the Gloom writes that colour as an absolute value, from a copy it took while the tint was in it. Rain tints the
     fog, the Gloom rises and copies the tinted colour, the rain clears (the offset goes to 0), then the Gloom ends and writes its
     copy back. The fog keeps the old tint until Atmosphere writes the colour again. (Reasoned.)
   - **Fix:** do what `arena_light.gd:192-201` does: keep the colour the weather last wrote. When the colour found differs, take
     it as the new base, with nothing subtracted.
   - **If we skip it:** a wrong fog colour after a storm and a Gloom overlap.

8. **The cinematic lens can swoop when its subject switches mid-shot** (`core/cine/cine.gd:506-512`)
   - **What this is:** today's fix pulls the lens in from walls. It casts from whichever is nearer the camera: the point the
     shot looks at, or the figure in it.
   - **Problem:** that choice is made again every frame. On a moving shot (`pos_to` or a curve) it can flip. If the lens is pulled
     in at that moment (`_wall < 1`), the camera's target jumps by `(body - look) x (1 - _wall)`. On the Rift crane, where the look
     point is 90 m off, that is tens of metres, and the spring turns it into a fast swoop.
   - **Fix:** choose `from` once, when the shot starts.
   - **If we skip it:** an occasional wild camera move in a cutscene.

9. **The talk frame casts a collider that may have been freed** (`core/cine/talk_frame.gd:519`)
   - **What this is:** `_find_bodies` reads PhysLate's shape answer, which is one tick old.
   - **Problem:** if a folk body is freed in that tick, `h.get("collider") as CollisionObject3D` errors on the freed object in
     debug, the same class as W51(c). (Reasoned.)
   - **Fix:** `var co: Variant = h.get("collider")`, then `if not is_instance_valid(co): continue`, then cast. One line.
   - **If we skip it:** a rare SCRIPT ERROR in a world test.

10. **The roof collision is rebuilt from scratch on every load** (`core/weather/shelter.gd:109-132`; `core/world/realm/prop_models.gd:81-86`)
    - **What this is:** each ROOFED placement runs `get_faces`, a filter, and a transform loop in GDScript.
    - **Problem:** that is about 180,000 kept faces in all: keep 71k, tower 36k, stables 26k, inn 19k, ship 10k. Nothing goes
      into GenCache (the build's disk cache), and `PropModels.commit` builds the roofs even when its mesh came from the cache.
      Estimate: 0.3 to 0.6 s on the main thread at each load. (Estimated, not timed.)
    - **Fix:** finding 2's fix halves it. Then store `roof_faces`' output in GenCache under the file plus its transform.
    - **If we skip it:** a slower load, worst on the keep.

11. **Two Blender tools overwrite shipped models in place, in a tree full of uncommitted models** (`tools/blender/fix_faces.py:321-328`;
    `tools/blender/uncut_glb.py:66`, `:93`, `:99`)
    - **What this is:** they splice fixed meshes into `art/models/*.glb` and write the result back over the file.
    - **Problem:**
      - The temp file has a fixed name (`fix_faces_tmp.glb`). Two runs at once, and agents run in parallel here, overwrite each
        other's export. Then one model's mesh is spliced into another model's `.glb`.
      - The write is not atomic and keeps no backup. Dozens of `art/models/*.glb` are already modified and uncommitted, so git
        cannot bring back a bad splice on one of them.
    - **Fix:** add `os.getpid()` to the temp name, as `model_audit.py:444` does. Write `path + ".tmp"`, then `os.replace`.
    - **If we skip it:** a model can be lost for good.

12. **`model_verdict.py` can print a stale verdict** (`tools/blender/model_verdict.py:48-51`)
    - **What this is:** with `--audit` it runs the audit with all output thrown away, then reads the audit's json.
    - **Problem:** the exit code is ignored. If the audit crashes, an older `shots/model_audit/<key>.json` is read and its
      VERDICT printed as new. With no older file, the whole loop stops.
    - **Fix:** delete the json before the run, and check `returncode`. Two lines.
    - **If we skip it:** a broken model is reported clean.

13. **`shelter_test` runs only in the full world run** (`tools/fast_tests.txt`; `zz/shelter_test.gd`)
    - **What this is:** a real test with about 25 checks. It builds its own boxes and a fake tree and never loads the world.
    - **Problem:** it is not in the quick tier, so today's riskiest new logic is checked only before a merge.
    - **Fix:** add the line `shelter` to `tools/fast_tests.txt`.
    - **If we skip it:** a shelter bug is found hours later.

14. **`spot_shot`'s `look:` and `at:` specs place the camera at land level** (`tools/spot_shot.gd:73`, `:202`, `:262`)
    - **What this is:** the shot tool works out its camera spots in the `"load"` step, which runs from `_process`.
    - **Problem:** there the physics space is null, so `_ground` falls back to the land's height. Under a roof, on a rock or on a
      keep floor, the eye ends up inside the geometry. Nothing crashes. The shots are simply wrong.
    - **Fix:** `await Phys.window(get_tree())` before building the jobs, as `bake_cache.gd` does now.
    - **If we skip it:** review shots of the inside of a wall.

15. **`ember_post_test` can fail as a script error instead of a named check** (`zz/ember_post_test.gd:43`, `:51`)
    - **Problem:** a `MereFire` with no `EmberPost` still wins the pick. The next lines call methods on null. Its own timeout
      (`60*300` frames) equals the runner's 300 s, so its "FAIL timeout at step" message usually never prints.
    - **Fix:** `if fire == null or not fire.has_node("EmberPost"): _end(); return`, and set the timeout to `60*240`.
    - **If we skip it:** a red run whose log does not say what broke.

## Nice to have

16. **`Shelter._roof_local` is not cleared between nights** (`core/weather/shelter.gd:56`, `:112`; `core/world/realm/realm.gd:113` `_STATIC_CACHES`)
    - **What this is:** a static cache of each mesh's roof faces.
    - **Problem:** meshes without a resource path are keyed by instance id. Those entries are never hit again on the next night,
      and they hold face arrays for the whole session.
    - **Fix:** add `"res://core/weather/shelter.gd": ["_roof_local"]` to `_STATIC_CACHES`. One line.

17. **Folk and pets lose the ground if they ever end up below it** (`core/life/folk/folk_actor.gd`, `core/life/folk/pets.gd` ground rays)
    - **What this is:** the ground rays now start 1.2 m above the feet.
    - **Problem:** a person or dog more than 1.2 m under the surface gets no hit, keeps a stale `gy`, and never comes back up.
      (Reasoned.)
    - **Fix:** fall back to `RL.height_at` when the ray misses.

18. **Shot tools that copy what others already do** (lean)
    - **Problem:**
      - `tools/deep_hall_shot.gd` (98 lines), `tools/fire_shot.gd` (85) and `tools/prop_row_shot.gd` (96) are named by no doc,
        tool, `./ur` or `.md`.
      - The first two are fixed-camera versions of `tools/spot_shot.gd`'s specs. The third is what
        `zz/asset_shot.gd --what=props_*` does.
      - `zz/spot_shot.gd` (40) shares a name with `tools/spot_shot.gd` and is the weaker of the two.
      - `tools/blender/hole_scan.py` (149) repeats the ray rule that `model_audit.py` has.
    - **Fix:** delete them (and their `.tscn` files). Point `zz/story_shot.gd:2` at `tools/spot_shot`.
    - **If we skip it:** about 470 lines that drift from the tools they copy.

19. **The Python batch tools exit 0 when a file fails** (`uncut_glb.py:103`, `fix_faces.py:337`, `hole_scan.py:140`, `:144`)
    - **Problem:** each prints the exception and moves on, so a script that calls them sees success. `hole_scan.py` also opens
      its output to append, so a rerun repeats every line.
    - **Fix:** count the failures and `sys.exit(n)`. Open the output with `"w"`.

Left out: none.

---

## Morning findings 4-20: still open / fixed / changed

- 4 Nav cache keyed on the wake point: **still open** (wayside bodies still parsed; `realm_nav.gd` has no wayside lift).
- 5 A save switches off the loot-bag cap: **still open** (`loot_bag.gd:32-35` setter still pins).
- 6 Briar slows go around Afflict: **still open** (`ward_aura.gd:134`, `step.gd:126`).
- 7 Warm-up casts use up the first spell line: **still open** (`loading_screen.gd:650`; `wanderer_voice._on_cast` has no loading check).
- 8 Thunder buses grow each night: **still open** (`weather_sounds.gd:148` names by `_bus.size()`, no `remove_bus`).
- 9 Foes of lost events and fallen posts never freed: **still open** (`roam_events.gd:364-367`, `watch.gd:346-354`).
- 10 `HorseRace.line_at` / `MoonCourse.eclipse_done` not reset: **still open** (`session_state.gd` names neither).
- 11 Exit 137 with a PASS line counts as a pass: **still open** (`run_tests.sh:143`).
- 12 `persist_test` and `palette_test` cannot fail: **still open** (both present; `palette` still in `fast_tests.txt:20`).
- 13 Quest audit skips condition strings: **still open** (no `audit_cond` call in `quest_chains.gd`).
- 14 Code graph misses renames and deletes: **still open** (`code_graph.py:101-111` unchanged).
- 15 Lint misses `.call(&"x")` / `callv`: **still open** (`lint.sh:27` regex unchanged).
- 16 A bad nav cache hit leaves no nav: **still open** (`realm_nav.gd:110-129` unchanged).
- 17 Title and Continue pick different files: **still open** (`travel.gd:595-603`).
- 18 Salt manifest rewritten in place: **still open** (`gen_cache.gd:116`).
- 19 Bench and F3 stall the render thread: **still open** (`fight_bench.gd:552-553`, `hud.gd:367-368`).
- 20 Dead code: **still open** (`check.gd`, `light_audit.gd`, `prune_rock_cache.gd`, `wanderer_roundtrip.gd`, `RealmStream.ensure`/`force_on`, `CampThin.dropped_ats`, `QuestBook.label`, `Interiors.clear` all still there).
- 1-3: fixed as W58, not re-checked here, except that `bake_cache.gd`'s diff now waits for the physics window (finding 2).

---

**Verdict:** fix 1 and 2 first: today's roof collision puts invisible lids on the keep, the tower and the ship. Then 3 and 4.
The morning's 4-20 are all still open; 5, 7 and 9 are the ones a player meets.

**Lean: -470 lines, -0 dependencies possible** from this pass (finding 18). With the morning's finding 20, still open, about
-7,000 lines in all.

**Not checked:** nothing was run (no test, no game, no bake). The effects in play of 2, 3, 6, 7, 8, 9, 17 and the cost figures
in 4 and 10 are reasoned from the code and the glTF scan, not played or profiled. Not read: `prop_lib.py` and `flora_solid.py`
in full, the folk and villager mesh builders, `CpuMesh.append_from`, `flora_tree.py`'s diff in depth, and the fog colour changes
beyond the weather tint. Skipped: `art/`, `shots/`, `.godot/`.
