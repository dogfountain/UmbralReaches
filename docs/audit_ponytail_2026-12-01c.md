# Ponytail audit, 1 Dec 2026, third pass: the whole tree, focus "optimise" (`harden/27-nov`, uncommitted change included)

**Logged only (Luke, 1 Dec: "Only log them"). Nothing here is fixed. The row in `docs/PROBLEMS.md` is W97.**

**What this repo does:** Umbral Reaches is a single-player Godot 4.7.2 game: one night in a 1110 x 822 m world built in code,
about 250,000 lines of shipping GDScript. Tests live in `zz/`, art tools in `tools/`.

**Load assumed:** one player on one Mac (M5 Max, 48 GB), 144 fps target (6.9 ms a frame), about 110,000 nodes and a few
hundred foes, a 26 s warm load, sessions of hours.

**How this was made:** six read-only reviewers, one per area: player and combat; enemies and encounters; town life, wildlife
and weather; world build, cache and streaming; UI, story and cutscenes; shaders and draw setup. Each was told to skip what
`docs/PROBLEMS.md` and `docs/audit_30nov/` already list. They were not pointed at the day's two earlier ponytail audits
(`audit_ponytail_2026-12-01.md`, `...b.md`), so those were cross-checked afterwards: finding 11 repeats the morning's 9, and
findings 8 and 18 touch the morning's 2 and 4 (said at each). Every numbered finding was then read again at its lines.
**"Measured" means a line in a log that already existed**: the windowed bake logs `/private/tmp/claude-501/umbral_logs/bake2..8.log`
(30 Nov - 1 Dec) and the game's own logs in `~/Library/Application Support/UmbralReaches/logs/` (1 Dec, 21:23-22:19).
Everything else is read from the code. **Nothing was run.** Another session had uncommitted edits in `enemy.gd`,
`boss_arena.gd`, `boss_kit.gd`, `thorn_henge.gd`, `horse.gd` and `spawn_rules.gd` while this was read: line numbers there may
have moved, so find each function by name.

**Checked, nothing found:**
- **The save's write path** (`autoload/travel.gd`, `core/util/save_dir.gd`): temp file, rename, a `.bak`, every value checked on
  load. Nothing new; the morning's 5 and 17 (W58) stand.
- **`LightGrid`**: already binned and measured.
- **Far sleep:** a sleeping camp foe runs no script (`process_mode` DISABLED past 46 m, about 5 slots re-checked a frame). Named
  villagers are parked, folk stop past 100 m, road parties are DISABLED, far wildlife groups are not visited.
- **The HUD:** FramePace, HudBake, `set_process(false)` on closed panels.
- **The player's frame:** no group walk in it; every pool and cache is bounded; every raw `direct_space_state` in `core/skills`
  is reached from a physics tick.
- **The script side of drawing:** global shader parameters are change-guarded, flora materials are shared per kind and range,
  the light budget is 14/24/36 with shadows on the moon, one fire and the hero spots only.
- **Dead files by `tools/code_graph.py`:** only `core/face/face_rig.gd` (A14) and `core/world/mirror.gd` (finding 18) have no
  link in; `core/world/chain_lift.gd` is built only by `zz/interp_audit_test.gd`.
- **Unused shipped assets cannot be told from the text:** models, textures and sounds are loaded by built-up names
  (`"%s_gear_%s"`, `"easy" + family`, `people_%s_albedo`), so a name search reports hundreds of false orphans.

---

## Must fix

1. **A full satchel burns legends and quest rewards** (`core/items/gear_runtime.gd:331-346`, against the guard at `:479-485`)
   - **What this is:** `store()` puts a new piece in the 30-slot bag (`GearDB.BAG_CAP`).
   - **Problem:** with 30 carried, whatever arrives is turned into shards: a legend from a great one's hoard
     (`loot_bag.gd:241-244`), a walk-in drop (`gear_drop.gd:109-124`), a chosen quest reward (`quest_book.gd:176`). `salvage()`
     refuses a legend ("the fire will not break a legend", L-33), so two places apply the rule differently.
   - **Fix:** when the bag is full, salvage the cheapest unworn non-legend piece instead of the new one if the new one is worth
     more, and never a legend. About 8 lines in `store()`. (The gear panel draws exactly `BAG_CAP` slots, so going over the cap
     is not an option.)
   - **If we skip it:** a player with a full bag loses a once-per-cycle piece to a toast.

2. **Timed quest steps keep counting while the game is paused** (`core/story/quest_runner.gd:40-49`, `:140-157`;
   `core/story/story.gd:64`, `:75-77`; `core/story/defend.gd:100-136`; `core/story/escort.gd:111-141`)
   - **What this is:** the quest runner counts down coal carries, holds and escorts. It is a child of the story director,
     which is `PROCESS_MODE_ALWAYS` (so the dialogue's portrait lives through the pause); none of them sets its own mode.
   - **Problem:** on a carry step (salt_barrel is 130 s on a horse) `left -= delta` runs under the map, the pause menu and
     conversations, so pausing fails the errand. The comment at `:145` says it pauses. A hold counts `elapsed` down with the
     foes frozen and ends "It has held"; an escort's walker walks on.
   - **Fix:** `process_mode = Node.PROCESS_MODE_PAUSABLE` in `QuestRunner._ready` (its children inherit it). One line.
   - **If we skip it:** Esc loses a coal run and wins a defence.

3. **Walking out of a boss fight can leave every camp in the Realm harmless** (`core/world/boss_arena.gd:684-705` `_freeze`;
   `core/enemy/enemy.gd:1763-1771` `_held`, `:623-631` `sleep`)
   - **What this is:** at most two melee foes may wind up at once (static `_tokens`). A walk-out freezes the boss, its adds and
     the room.
   - **Problem:** `_freeze` sets `process_mode` DISABLED on the adds directly, not through `Enemy.sleep()`, so an add frozen
     mid-windup keeps its token (the 27 Nov fix covered only `sleep()`). `_held` counts it: it is alive and in the tree. Leave
     the Thornwarden's or the Abbot's fight with two adds mid-tell and both tokens are gone: every melee foe elsewhere circles
     and never attacks until you go back in, die or rest at a fire.
   - **Fix:** in `_held`, also drop a holder when `not o.can_process()`. One condition; `sleep()`'s own release can then go.
   - **If we skip it:** after a walk-out the world stops fighting back.

4. **Livestock in three towns is simulated and heard but never drawn** (`core/life/settle/settle_stock.gd:130-135`; the same
   pair of lines at `core/life/folk/pets.gd:170-173`)
   - **What this is:** every pen's hens, goats and pigs are three MultiMeshes on a node at the world origin, with world-space
     instance transforms (30 Nov, NPC-6).
   - **Problem:** line 133 sets `visibility_range_end = SLEEP_R + 20` (110 m). A visibility range is measured to the node, not
     to each instance (`umbral-culling`: "vis-range-to-origin"). Fallowmere's fold (9 animals) and Lastlight's stable yard (7)
     are about 490 m from the origin, Reedholm's yard (4) about 630 m: 20 of 24 animals are never drawn while `_voice` plays
     their calls. Hearthward's four hens (about 108 m) show, which hid it. Read from the code; not seen in a window.
   - **Fix:** delete line 133 (the script already hides the MultiMeshes through `_cam_near`), and the same line in `pets.gd`.
   - **If we skip it:** empty pens that cluck.

5. **Two caches can show an old world after an edit** (`core/world/realm/flora_cache.gd:24-30` `READS`;
   `core/world/post_cache.gd:56-82`, `core/util/merge_replay.gd:33-46`)
   - **What this is:** the flora placement (a 47 s job, a 123 MB entry) is cached and retired when a listed script changes.
     The post-build cache replays merged meshes from stored arrays.
   - **Problem:** `READS` misses five inputs the placement reads: `core/world/footing.gd` (every tree's seat height,
     `realm_flora.gd:1113-1127`), `core/world/realm/ground_seat.gd` (`flora_layers.gd:185`), `core/world/far_detail.gd`
     (`note_crowns`), `core/life/secrets/site_fen.gd` (`CREST`, `flora_tables.gd:108`) and
     `art/models/flora/footprints.json`. Edit `footing.gd` to fix the pine over the drop (grounded_test) and the old trees
     still load. Likely the same class in the packed app (not confirmed, no pack was run): the post-build key lists `*.glb`
     with their modified times, a pack holds no `.glb`, and the two merges store no member transform.
   - **Fix:** add the five paths to `READS` (not a whole-folder hash: a miss is 47 s). For the pack, add the executable's
     modified time to the post-build key and compare each member's global transform as `static_draws.gd:548` does.
   - **If we skip it:** a correct fix looks like it did nothing.

6. **Danger never reaches the ambience while the composed score plays** (`core/life/wildlife/scape_music.gd:105-118`; reader
   `core/world/ambience.gd:734`)
   - **What this is:** `intensity` tells `Ambience._spots` how dangerous things are, so wildlife calls space out in a fight.
   - **Problem:** `_process` returns at `:116` while `composed` is true, before `intensity` and `rest_k` are eased at
     `:117-118`. `score_director.gd` sets `composed` once a suite is loaded, and every suite ships, so `intensity` stays at
     its value from when the suite took over (0 at boot).
   - **Fix:** move lines 117-118 above the `if composed` block. In the same file: `_sense` walks all of `Groups.ENEMY` twice a
     second (use `FoeIndex.around`), and `_resting` walks `Groups.INTERACTABLE` to find braziers (`Groups.BRAZIER` exists).
   - **If we skip it:** owls and twigs keep their calm rhythm through fights.

## Should fix

7. **Every menu, talk, loot and map open freezes for about 60 ms** (`ui/panel_warm.gd:113-233`; `core/world/pause_scope.gd`;
   the pause sites, e.g. `ui/dialogue.gd:319`, `ui/loot_window.gd:164`, `ui/world_map.gd:171`, `ui/settings_menu.gd:840`)
   - **What this is:** each standalone panel sets `get_tree().paused = true` on open. PauseScope marks scenery-only branches so
     the pause skips them.
   - **Problem:** measured (`PANEL_WARM ... call` lines, bake7): settings 58 ms, pause page 77, loot 64, quest offer 62,
     dialogue 60, shop 63, map 72, for the open call alone; page switches inside the already-paused character screen are
     under 20 ms. The one step they share is the pause, and `PAUSE_SCOPE 74289 nodes` had already run. The far wayside is
     built after `PauseScope.mark`, so it is never marked.
   - **Fix:** first one lap in PanelWarm that times `paused = true` / `false` alone, to prove the cause. Then call
     `PauseScope.mark(zone)` again on `RealmStream.drained`. One lead, not checked against the 4.7.2 source: with physics
     interpolation on, a paused node may reset interpolation down its whole subtree, marked scenery included.
   - **If we skip it:** about 9 lost frames at 144 fps on every conversation, loot bag, map and pause.

8. **Two boot jobs are done more than once** (`core/world/lava_works.gd:246-273`, `:297-303`, `:340-349`, `:365-366`,
   `:388-397`, `:420-456`; `world/areas/ossuary/ossuary.gd:874-927`, `:1021-1073`; `core/world/realm/terrain_tiles.gd:63-73`)
   - **What this is:** the lava's banks are found by a 184 x 260 grid of rays, with a cache and three later re-checks (PERF-5,
     30 Nov). The Ossuary cuts its doorway out of the terrain after `realm_done`.
   - **Problem:** measured, the 21:39 and 22:19 boots: `LAVA banks mapped ... in 1049-1109 ms`, then three
     `LAVA banks unchanged (47840 of 47840 cells cast in ...)`: 696/716 ms, 587/489 ms and 4436/4088 ms. "no rays" and "from
     the cache" never print: the store needs `steady` (`:365`), which is almost never true, and the key is the nav key, which
     itself misses (the morning's 4). The doorway cut changes the terrain mesh, so `TERRAIN_TILES 503 tiles cut in ~395 ms`
     prints twice every boot; `punch_terrain` also loops over all 483,936 triangles in script twice and the nav is baked
     before the cut.
   - **Fix:** lava: store the keyed first map always and drop the later checks (`_set_checks`, `_again`/`_unsteady`,
     `_colliders_in_box`, `_changed_cells`, `_collider_box`, `_shape_box`: about 130 lines); every later pass in the logs
     found the banks unchanged. Tiles: smallest, have `Realm.build` await the cut just before `terrain_tiles.attach`; better,
     cut where the cave mouths are cut (`TerrainStamp.punch_portals`, `terrain_stamp.gd:199`) and delete the terrain half of
     `punch_terrain` (it selects by cell, so look at the Count door's edge once).
   - **If we skip it:** up to 5 s of sliced main-thread rays (they hold the cover) and 0.4 s of tile cutting per boot, plus
     an estimated 0.5 s in `punch_terrain`.

9. **The first rest at a fire builds every far camp, one per frame** (`core/enemy/enemy_spawner.gd:873-901` `refill`,
   `_refill_step`; `:659-683` `_lazy_step`; called from `core/life/encounters/director.gd:301-317`)
   - **What this is:** camps farther than 220 m wait as data (`slot.lazy`, pawn null) until the wanderer is within 150 m. A
     rest refills dead camps.
   - **Problem:** `refill()` reads a lazy slot's null pawn as dead and has no test for `slot.lazy`. Measured: `camps_lazy 144
     of 190 slots left for the play` (bake7). So the first rest (3 s in a fire's light, a kindle, a respawn) queues them all
     and `_refill_step` builds one on every consecutive frame at the file's own 1-3 ms each (up to 7), with no
     `Staging.claim`. After it every camp is resident all night, and the rest toasts "the hollowed gather again" when nothing
     died. `_lazy_step` also measures every lazy slot every frame.
   - **Fix:** `or bool(slot.get("lazy", false))` in `refill()`'s first skip. Run the nearest-lazy search every 16th frame.
   - **If we skip it:** a stutter at the first fire of every session, and the lazy camps save only load time.

10. **Whole-tree searches run in one frame, 3 s after a boss dies** (`core/life/secrets/reactivity.gd:63-124`, `:131-142`,
    `:180-193`, `:255-262`; `core/life/secrets/director.gd:116-124`)
    - **What this is:** `Reactivity.apply` withers the Thornwood, opens the moonlight, stills the fen and calms the sky.
    - **Problem:** one frame runs `flora.find_children("Flora_bramble*", ...)` (`:69`), `root.find_child("Brambles")` (`:103`),
      `root.find_children("*", "DirectionalLight3D")` (`:139`) and `get_tree().root.find_children("*", "WorldEnvironment")`
      (`:256`): the last two visit every node of the night. The Abbot adds `find_child("FenWater")`, a
      `ShaderMaterial.duplicate()` and `RenderingServer.shader_get_parameter_default` calls (each a render-thread wait). Then
      `_tween_buffer` re-uploads every Thornwood bramble batch every frame for 3.5 s.
    - **Fix:** take the moon and the environment as `night_life.gd:66-67` does (`root.get_node_or_null("Moon")` /
      `"WorldEnvironment"`); resolve Brambles, FenWater and the bramble batches once in `Reactivity.build`, under the cover;
      step the wither a few times a second. New Node refs in statics must go in `session_state.gd` `NODE_REFS`.
    - **If we skip it:** a multi-frame hitch in every victory beat, worst at the Thornwarden.

11. **Foes from roaming events and fallen watch posts are never removed** (`core/world/roam/roam_events.gd:350-371` `_end`;
    `core/world/watch/watch.gd:346-354` `_fall`). **This is the morning's finding 9 (W58), still open; found again here.**
    - **What this is:** processions, incursions, tears and watch assaults add plain `Enemy` nodes with no owner to sleep them.
    - **Problem:** an event that times out (240 s) ends with `_end(false)`, which clears `_foes` and leaves the bodies awake,
      drawn to the far plane and ticking; about 20 more per hour of ignored events. A boss's surviving adds are the same case.
    - **Fix:** in `_end(false)` and `_fall()`, free the survivors as `Director._prune` frees ambushers: at once if the wanderer
      is over 75 m off, else on the node's existing check once she is.
    - **If we skip it:** frame time and draw calls creep up through a long night.

12. **Two small things keep 47,000 flora batches heavy** (`core/world/static_draws.gd:902-903`, `:477-480`;
    `core/world/realm/flora/flora_grass.gdshader:45`; `core/world/realm/flora_emit.gd:416`, `:490`)
    - **What this is:** StaticDraws swaps still geometry for bare render instances and frees the nodes, unless the shader's
      text contains "instance uniform" (`_code_has_inst`). Each flora batch also does `add_to_group(Groups.CULL_SKIP)`.
    - **Problem:** `flora_grass.gdshader` declares none, but its comment says "instance uniforms on thousands of MultiMeshes
      overflowed". Measured, every boot: `instance uniforms unread 25135 / 25090`: all the ground cover, 54 % of the flora's
      batches, stays as nodes. The group is only tested by `is_in_group` at `atmosphere.gd:355` (runs before the flora
      exists) and `far_detail.gd:135` (plain meshes); nothing lists it. `SceneTree::add_to_group` and `remove_from_group`
      scan the member list, so 47,000 adds are about a billion pointer compares at emit and again at the free.
    - **Fix:** match a declaration (`"\ninstance uniform"`) and reword the comment. Delete the two `add_to_group` lines. Do
      both together: the first fix doubles the frees.
    - **If we skip it:** 25,000 MultiMeshInstance3D nodes and their chunk parents all night, and an estimated 0.3-0.8 s per
      boot (time the emit lap with and without).

13. **Foe rigs pay for a smooth blend that never runs** (`core/player/character_rig.gd:162-165`; `core/enemy/clip_rig.gd:659-718`
    `_capture_bones`, `_process`; `core/enemy/enemy.gd:321-333`)
    - **What this is:** ClipRig (11 of 15 kinds and all five bosses) copies the skeleton each tick, to blend between ticks on
      each drawn frame (17 Nov).
    - **Problem:** `CharacterRig._ready` ends with `set_process(not driven or _skel != null)`. `Enemy.attach_rig` sets
      `driven = true` before adding the rig, and ClipRig uses `_skeleton`, never `_skel`. So `_process` is off on every foe:
      the capture runs every tick for data nobody reads (56 bones a grunt, 147 on the Abbot), and bones step at 60 Hz on a
      144 Hz screen. An idle ClipRig foe 45 m off also has no idle rule like `GruntSkin.idle_lod`.
    - **Fix:** pick one. Delete `_capture_bones`, the blend in `_process`, `_has_modifier` and their vars (about 55 lines; the
      picture is the same as today). Or `set_process(_skeleton != null)` after `super._ready()` in ClipRig, blending bosses
      and near or moving foes only. One `print(is_processing())` confirms the state first.
    - **If we skip it:** wasted work on every awake foe, and choppier foes than intended.

14. **Shade Knives and the Bound Shade search every foe in the night** (`core/skills/aim.gd:43`, `:66`; callers
    `core/skills/shade_knife.gd:48-51`, `core/skills/bound_shade.gd:136-157`)
    - **What this is:** `Aim.pick` and `Aim.nearest` choose a target.
    - **Problem:** both loop the whole ENEMY group with `has_method` and `call("is_alive")` per foe. The 5 or 7 knives rescan
      on the same tick: up to 7 x ~370 checks, an estimated 1.5-2.5 ms on one physics tick, up to 8 times per cast. A Bound
      Shade with nothing in its cone rescans every 0.2 s for 14-20 s. (The L-12/L-22 class; these two were marked "Fine".)
    - **Fix:** iterate `FoeIndex.around(tree, at, r)` in both, as `shade_knife.gd:71` already does. Two lines and the preload.
    - **If we skip it:** a quarter-frame hitch several times per Knives cast.

15. **Quest marks, the ledger and the map redo all their work each time** (`core/story/quest_markers.gd:49-59`, `:85-114`,
    `:219-278`; `core/story/quest_giver.gd:40-93`; `ui/quest_log.gd:361-372`, `:473-491`; `ui/world_map.gd:165-176`, `:390-407`)
    - **What this is:** three views of quest and map state.
    - **Problem:** `refresh()` calls `Giver.states()` every 0.5 s: for every task not started it parses the gate strings and
      calls `Acts.gates_on()` three times (its comment measured 0.9 ms at 48 tasks; there are 157 now). Three finders walk
      the whole interactable group every 2-3 s to find a dozen talkers. The ledger's `select()` calls `_fill()`: `entries()`
      is 32 zones x 157 tasks = 5,024 `Book.active()` calls, then every row is freed and remade, on each Up/Down. The map's
      `_rebuild_fog()` loops 47,376 cells per found region in script on every open: 100 ms or more with 40 regions.
    - **Fix:** marks: keep the last `states()` and recompute on `quest_changed` (already wired), `boss_slain`, `seal_broken`;
      a "talker" group for `dwarf_npc.gd` and `bartender.gd`. Ledger: `select()` calls `_mark_rows()` and the detail only;
      `entries()` walks `ORDER` once. Map: skip the loop when `revealed_regions()` equals `_seen`.
    - **If we skip it:** stutter that grows as the player progresses.

16. **A leashed pack walks home with a stale sideways push** (`core/enemy/enemy.gd:1349-1350`, `:1004-1045`, `_begin_evade`)
    - **What this is:** `_sep` pushes packmates apart and is refreshed in `_think`.
    - **Problem:** while evading, `_think` is replaced by `_tick_evade`, which never refreshes `_sep`, but `_move` still adds
      it: two foes 0.5 m apart when the leash fires give a constant 3.6 m/s push in one world direction for the whole walk.
      Read from the code; not seen in play.
    - **Fix:** `_sep = Vector3.ZERO` in `_begin_evade()`. One line.
    - **If we skip it:** leashed packs crab sideways and can be pushed into a wall until the 12 s rift home.

17. **About 0.7 GB of the flora's heap may be unused engine arrays** (`core/world/realm/flora_emit.gd:389-394`; engine:
    `RendererMeshStorage::multimesh_allocate_data`, read on the 4.7 branch, not the exact 4.7.2 commit)
    - **What this is:** setting a MultiMesh's `instance_count` makes the engine allocate `_data_curr`, `_data_prev` and
      `_data_interpolated`, each the full buffer size, whether interpolation is on for that mesh or not.
    - **Problem:** the warm log lists 3,766,436 instance slots in the top 40 flora kinds. At 64 bytes that is 241 MB an
      array, 723 MB for three, about half of what the flora adds (810 to 2,288 MB). Arithmetic, not a measurement.
    - **Fix:** none in script. Confirm with one `--load-mem` A/B, then a three-line engine patch (allocate when
      `interpolated` is switched on) and a custom build, or a report upstream.
    - **If we skip it:** the 2.4 GB heap stays as it is (F2).

18. **About 2,100 lines nothing reaches** (lean)
    - **What this is:** code and files with no user. Each name was grepped across `core`, `ui`, `world`, `zz` and `tools`
      (`.gd`, `.tscn`, `.tres`, `.py`), as a string too.
    - **Problem:**
      - `core/world/realm/realm_stream.gd` and its helpers (about 480 lines): since W24 its queue drains under the cover
        (2.3 s), the same work the non-streamed build does in the assets module (2.0 s). What is left is a second placement
        cache keyed `--stream`, tests and captures that build a different night from the one played, a 40 s cap that can
        spill steps into play, `ensure()` with no caller, and a `_process` that runs all session. Removing it should also
        answer the morning's 2 and 4 at the root (the nav key would no longer depend on the wake point): check that first.
      - The bosses' looks from before the AAA sets (about 850 lines): `core/enemy/boss_look.gd`, `boss_tile.gdshader`,
        `boss_pbr.gdshader`; in `clip_rig.gd` `villager_look`, `GLOW_CODE`, `FX_CODE`, `_dress_villager`, `_glow_mat`,
        `_fx_mat`, `CLOTH_FAMILIES`, `CLOTH_COLLIDERS`, `_authored_rate`, `built`; in `enemy_body.gd` `MODELS` (empty),
        `_dress_model`, `_model_mat`, the boss fallback parts; the `villager_look` branches in the five boss scripts;
        `DwarfLook.material_boss`.
      - `core/world/mirror.gd` (338 lines, `MirrorGate`): no scene, script, test or uid reference.
      - `core/player/arcane_robe.gdshader` (46), `world/zones/terrain.gdshader` (91) and `art/materials/terrain.tres` (23).
      - `core/player/character_rig.gd:1382-1387`: `_cast_sfx`, an AudioStreamPlayer3D with a loaded stream, made for every
        rig (the wanderer and each foe) and never played. `core/player/bolt_pool.gd`: six burst emitters and six shock domes
        made in `_ready` and never taken, with `MagicBolt.make_shock` and the `burst` branch behind them. Unused constants:
        `player.gd` `BOLT`, `StaffSfx`, `SFX_NOVA`, `SFX_LANCE`, `VIOLET`, `EMBER`, `ASH_MOUND`, `Hints`; `staff_arts.gd`
        `STRIKE_COL`; `skill_storm.gd` `ARC_HOT`; `wanderer_clip_spec.gd` `BONE_ORB`.
      - `tools/orphans.py`: its text set includes `.import` and `.md`, so every imported asset is "named" by its own import
        file. Its 3,545 "orphans" are `art/realm_cache` entries and Blender sources. Delete it, or drop those two extensions
        and skip those folders (built names would still fool it).
    - **Fix:** delete them. Removing RealmStream moves a few props once (camps and site dress take the build-all picks), so
      look at it; the rest change nothing.
    - **If we skip it:** more to read, compile, warm and keep in step.

## Nice to have

19. **Small exact trims, a few lines each**
    - **What this is:** per-frame work that produces nothing new. Every cost is an estimate; measure with a `perf_tour` pair.
    - **Problem and fix, each:**
      - `core/vfx/hit_text.gd:90`: the fade tweens `modulate:a`, and Label3D re-makes its mesh on every change (about 45
        rebuilds a number). Tween `transparency` 0 to 1 and set it to 0 in `_show`, as `staff_arts.gd:703` does. Two lines.
      - `core/anim/clip_mixer.gd:160-367`: every loop runs over 151 bones; the 106 clips key 59. Keep a `_keyed` index list
        filled in `_bind` (and by `pre` / `rotate_global`) and iterate it. About 12 lines.
      - `core/enemy/bone_abbot.gd:517-527`: `_choir()` walks the whole foe group every tick of the fight. Keep the chanters
        in a member array filled in `_summon_choir`.
      - `world/post/grade.gdshader:121-122`: `jewel` is 0.0 in the shader and the material and nothing sets it: three
        smoothsteps a pixel multiplied by zero. Delete it (and its entries in `grade_hdr.gd` and `grade_hdr.glsl`).
      - `world/realm/realm_ground.gdshaderinc:583-589`: the meadow tint and fleck are computed where their factor is exactly
        0. Gate with `if (near_on && mead > 0.0)` and `if (w[0] + w[1] > 0.0)`.
      - `core/life/settle/settle_stock.gd:142-193`, `:304-322`: one near flag for every pen, so all 24 animals step, 276
        pairs are tested and 24 rays cast when any pen is near. Keep the answer per pen.
      - `core/life/village/villager_near.gd:31-49`: the grid of every villager is rebuilt on almost every frame. Rebuild at
        most every 0.05 s, or when the group's count changed (`foe_index.gd:48`'s rule).
      - `core/life/wildlife/weather.gd:722-755`: all 34 mist banks drift at 10 Hz wherever the camera is. Hide and skip a
        bank more than about 150 m off.
      - `core/world/mount/horse.gd:741-780`: six horses run a full `_process` at any distance. Return early when unridden,
        not called, still and not near the camera.
      - `core/player/player_interaction.gd:72-79`: the interact prompt is rebuilt every physics tick (an OS keyboard-layout
        query each). Rebuild when the target changes or four times a second.
    - **If we skip it:** roughly 0.3-0.8 ms a frame in busy scenes, by estimate.

20. **The cloud shadow quad may shade every texel of the moon's shadow map** (`core/world/cloud_shadow.gdshader:34-42`;
    `core/world/night_air.gd:123-134`, `:297`; `core/world/lighting_quality.gd:81`)
    - **What this is:** a 340 m shadow-only quad over the camera whose holes are cut by three value noises and a `discard`.
    - **Problem:** it covers the whole shadow frustum, so its fragment (13 hashes) runs on about 1.05 million texels a frame
      at 1024 and 4.19 million at Cinematic's 2048, on every night with cloud. The cost table says "~0.05 ms (expected)" and
      it was never measured.
    - **Fix:** a paired `zz/perf_tour --stress=2` with `CLOUD_SHADOWS` on and off first. If it matters, evaluate the octaves
      in order and stop when the rest cannot change the dither test (smoothstep is monotonic, so the pixels are the same).
    - **If we skip it:** an unpriced cost that scales with the shadow atlas.

---

## The smaller ones (25), by area

**Shaders**
- `core/world/realm/flora/flora_bark.gdshader:50-62`: a faded-out bush's stems are set to the root and then the twig sway is
  added, so they still draw as 1-2 pixel specks in a ring up to 23 m wide. Skip the wind when `shrink <= 0.001`, as
  `flora_leaf.gdshader:72-93` does. This removes pixels: Luke's yes.
- `core/world/realm/flora/realm_foliage.gdshader:183-184`: no early discard on a card's empty texels (flora_leaf and
  flora_grass got one on 26 Nov). `flora_leaf.gdshader:122-126`: `cover_at` runs for collapsed vertices.
- `core/weather/cover_master.gdshader:92-93`: roughness and metallic textures are read when none is set (13 and 4 of 124
  sites set one). May be within noise.
- `world/realm/realm_ground.gdshaderinc:550-552`: `macro2` and `macro`'s first octave are still per pixel (LL-38's method
  would move them; not bit-exact, wants a still diff).
- The same hash and noise bodies are copied across 9 to 11 shader files that could use `flora_hash.gdshaderinc` or
  `surface_cover.gdshaderinc`; `realm_ground.gdshaderinc:148-166` repeats the include it already pulls in.

**UI and story**
- `ui/glyph_warm.gd:126-168`: lists every font size cache twice a second all session. Compare the cache list's size first.
- `ui/compass.gd:67-228`: redraws at full frame rate while the camera turns and rescans at 2 Hz while paused. Put it on
  FramePace as `minimap.gd:216`.
- 16 panels carry their own pause and mouse bookkeeping in three variants; one hold/release pair in `ui/menu_gate.gd` would
  replace about 130 lines and give findings 2 and 7 one place to live.
- 20 files define their own `_label()` builder.
- `Acts.act_name` (`core/story/acts.gd:132`) has no caller.

**Town life and weather**
- `core/world/night_life/light_moths.gd:75-161`: 41 moths' orbits are computed in script every frame, beside a shader moth
  swarm at the same fires (`life_director.gd:170-205`). Pooled `LifeKit.group("moth", 7)` swarms would change the orbit a
  little: Luke's eye.
- `core/npc/dwarf_npc.gd:221-249`: the Keg's nine patrons tick every frame from anywhere. `set_process` from
  `keg_scenes.gd`'s 0.5 s poll.
- Five ground rays with three start heights; V5's fix reached two. `settle_stock.gd:185-193` still starts 2.5 m up;
  `folk_stage.gd:598-604` rays from y 60, so `place_at` takes the highest surface over a door. One shared `feet_ground`.
  Also copied: `GAITS` and the body capsule (`villager.gd`, `folk_actor.gd`), the far-step rule three times.
- `core/world/night_life/light_signatures.gd:214-217`: `_ground_step` queues itself every frame with an empty queue.
- `core/world/night_life/interior_light.gd:26-53`: keeps hooking every new light after its last audit at 34 s.
- `core/life/progression/hearth.gd:185-231`: `apply_reach` walks every brazier each second though reach changes at two sites.
- `core/life/wildlife/boss_themes.gd:245-445`: the five synthesised themes are never rendered in the shipped game
  (`MusicBank` has all five); about 400 lines with `zz/boss_theme_test`. A deliberate fallback: Luke's call.

**Player and combat**
- `core/vfx/real/real_decals.gd:57-81`, `real_fx.gd:81-87`: scorch and crack decal textures for a staff core's colour and the
  Tether are painted in script (128 x 128) on first use, mid-fight; the code's comment puts that at 10-20 ms. Lay them in
  `RealFx.warm`; memo `RealPalette.custom()`.
- `core/player/bolt_streak.gd:55-101`: each bolt's ribbon recomputes and re-uploads colours that no longer change.
- `core/player/player_casting.gd:92`, `magic_bolt.gd:785-791`: a pooled bolt is moved to the muzzle with no
  `reset_physics_interpolation()`; it may draw for one tick between its last burst and the staff. Not confirmed.
- `core/player/character_rig.gd:1363-1381`: `_steps` and its 8-stream randomizer are built for QuadRig and ClipRig foes that
  never call `_footstep`.

**Enemies**
- `core/life/encounters/spawn_rules.gd:110-198`: `ok()` runs the whole `assess` (8 rays, 2 shape queries) on points a free
  test has already refused; `find` tries up to 47 points. A `quick` argument that returns before the `space` block.

**World build**
- `core/world/realm/realm.gd:113-151` `_STATIC_CACHES` misses `tree_body.gd` `_shapes`/`_cyls`/`_boxes`, `prop_solids.gd`
  `_shapes`/`_col` and `flora_emit.gd` `_full_hull` (1 Dec; its keys keep RockKit's meshes alive). A candidate for the
  "resources still in use" lines at exit (T6).
- An untraced lead: on the boots that baked the nav, the heap rose about 1.9 GB across that stage (2,997 to 4,941 MB) and was
  still there at the next print. A heap line after the cover lifts would show whether a re-bake boot plays with it.

**Repository**
- `core/world/chain_lift.gd` (158 lines) ships for one test (`zz/interp_audit_test.gd`); two other tests assert there is none
  in the world.

---

**Verdict:** no new structural problem. Fix the six bugs first (each is 1 to 8 lines), then 7 to 9, which a player feels.

**Lean: about -2,100 lines, -0 dependencies possible** from this pass (findings 8 and 18), not counting the morning's 20.

**Not checked:** nothing was run (no test, no game, no pack, no profile). Findings 3, 4, 13 and 16 are read from the code and
not seen in the game; 17 and the group cost in 12 rest on engine source read on the 4.7 branch. Not read: about 150 place
files in `core/world/realm` (sampled), `mesh_merge.gd` and `multimesh_merge.gd` beyond their plan lines, the per-species
wildlife ticks, the secrets sites, most elite and horse scripts, about 120 small shaders line by line, `zz/` and the Python
tools. Skipped: `art/`, `shots/`, `.godot/`.
