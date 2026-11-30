# Problems (the one list)

Last written 27 Nov 2026. This file replaces `docs/CODE_REVIEW.md` (10 Nov) and `docs/model_check_2026-11-27.md`, and carries
the open problems that were in `RESUME.md`. Every count below was taken from the tree on 27 Nov, not copied from an older review.
Add a problem here; strike it here when it is fixed and seen fixed. Do not start a second list.

**How this was made, and what it cannot say.** Every shipping script (`autoload/ core/ ui/ world/`: 912 scripts, about 239,000
lines) was scanned by pattern; the save, light, player, enemy tick, loading, streaming, lighting and prop-material code was read.
**The game was not run.** Nothing here is a judgement of how it plays, looks or sounds; where a problem needs the running game to
confirm, it says so. `docs/THE_NIGHT.md` (697 headings, 945 KB, written 6 Nov before the Realm doubled) was not merged: nobody has
checked which of its sheets still hold. `docs/ARCH_REVIEW.md` and `docs/progression_critique.md` stay as records of work done;
what is still open in them is lifted into this file.

## The verdict

The code is written line by line with care and the project as a whole is out of control. In 25 days (first commit 2 Nov) it took
3,264 commits and grew to 239,000 lines of shipping script, with three visible defects open, no test run on GitHub for the last
three days of it, and a design that its own pillars say should not exist at this size. The game cannot be opened in the editor,
cannot be measured without a 5 GB boot, and cannot be shipped as it is packed. None of that is a bug in a function. It is what
happens when writing is cheap and looking is not.

## 1. What Luke sees (open)

| # | Problem | State |
|---|---|---|
| V1 | **Holes in the models.** The models are open pieces whose glTF materials are `doubleSided` (all 538 materials in `art/models/props`, `props_w2`, `r37*.glb`, `ossuary_kit.glb`). The game discards those materials and redrew the geometry with its own, which culled back faces: `WestKit.mat()` (and `prop_mat`, `lit_mat`, `StoneProps.mat`, `PropModels.commit`), `OssKit.commit()` for the modelled `#m` surfaces, `w2_surface.gdshader`, `w2_glow.gdshader`. | Fix written on `harden/27-nov` (two-sided). Seen once: Hearthward's square on lavapipe at High (28 Nov, `zz/free_shots --stand=h2:0:33:2:18:4:200`): no holes in its houses, roofs, stalls, well or brazier. The Ossuary kit and the landmarks are not seen yet; the frame cost is not measured. |
| V2 | **Holes that fix will not close.** Flipped faces in 16 model files and zero-area faces in 32 (tables in section 9): Blender source defects. Distant props also fade by dither (`FarDetail`, `Atmosphere._cull_geometry`), which looks like holes inside the fade band. | Open. |
| V3 | **Hitches for about 30 s after the loading screen.** Two causes are in the code and neither is measured: the cover's last phase lifted after 12 s whatever was still running (`ui/loading_screen.gd` "steady"; the phases before it are capped at 8 s and 20 s), and `RealmStream.start_pumping()` begins building the far wayside on the main thread the moment the cover lifts (1.2 ms a tick, a step cannot be cut short). | The 12 s cap now holds to 25 s while work runs (branch). The stream is untouched. Needs `--hitch-log`. |
| V4 | **Shadows under trees: "trees only did shadows for a short distance and didn't fade, but jumped too fast" (Luke, 27 Nov).** Cause found and measured: the leaf cards left the moon's shadow map at a fixed 32 to 40 m by shrinking to the tree's root (`flora_leaf.gdshader`, 26 Nov, the 144 fps order), while the moon's shadow reaches 44 m and is whole to 35 m. A crown 34 m off cast half its shadow and one 36 m off none (`zz/leaf_shadow_probe`, lavapipe), so a tree's shadow grew out of its trunk as the wanderer walked up. | Fixed on `harden/27-nov`: the leaves' reach is the moon's own plus a crown's throw (`LightPolicy.LEAF_SHADOW_PAST`, the global `flora_shadow_end`); the probe shows whole shadows to 46 m. Not seen in the game. The cost (leaf cards of trees 40 to 52 m off in the far shadow split) is not measured on Luke's GPU. The reach itself is still 44 m (28 m on Performance): `--moon-far=` to try longer. |

## 2. The project

- **P1. Scope against the pillars.** Pillar 4 is "small and finished beats big and promised" and "Not this game" lists an open world and an MMO treadmill. The game is a 740 x 548 m Realm, five bosses, about 170 tasks in 32 quest-data files (5,616 lines), factions, dailies, item level, gear sets, rested XP, a Kindling tree, a horse, weather, wildlife. `PILLARS.md` records the tension and nothing resolves it.
- **P2. Pace outruns looking.** 99 commits on 25 and 26 Nov alone. Shipping script count doubled in 17 days (465 on 10 Nov, 912 now). Static variables went from 861 to 1,067 in three days. Nobody can have read this.
- **P3. Nothing is verified between writing and master.** One branch (`master`), every commit straight to it. On 24 Nov the lint failed on GitHub and work went on.
- **P4. Commit messages are unreadable.** Subjects average 293 characters over the last 100 commits, the longest 1,915. `git log --oneline` is a wall.
- **P5. The engine was nearly abandoned mid-flight.** `docs/unity_port/PLAN.md` (26 Nov) planned a Unity port; `RESUME.md` (27 Nov) froze it. A second repository (`UmbralReachesUnity`) holds unbuilt, untested work. Decide once and delete the loser.
- **P6. "AAA" is a word in file names, not a state.** `docs/world_aaa/`, `skills_aaa/`, `sound_aaa/`, `art/models/aaa/`, `tools/blender/aaa*`. The open list in section 1 is the measure.

## 3. Design, as far as the code shows it

- **D1. Two clocks for the same progress.** `core/world/night/reach_state.gd` `act()` counts 1 to 5 and drives how hard the dark presses; `core/story/acts.gd` `stage()` counts 0 to 6 and gates tasks and bosses. Both read the same bosses, flags and tasks, separately. One will drift.
- **D2. The last boss skips two bosses.** `acts.gd` says "each great one waits for the one before it" and `progression_critique.md` says the same; `BOSSES["ascended_warden"].after` is `["thornwarden", "bone_abbot"]`. Bosses 3 and 4 (the Anchoress, the Speaking Crown) are not required. Either the comment or the gate is wrong. Luke's call.
- **D3. The documents disagree about the game.** `README.md` named three bosses (five exist; corrected on the branch). `progression_critique.md` names `core/story/progression.gd`, which does not exist (it is `acts.gd`). `project.godot` still describes the game as "Stair of Ascension".
- **D4. Content is thin by its own account.** `progression_critique.md`: "content is thin: nothing cut". The answer so far has been more systems, not deeper ones.
- **D5. Not judged here:** combat feel, pacing, readability of the night, the story. Those need play.

## 4. Architecture

- **A1. The world is code.** 912 scripts against 3 scenes and 3 resources in shipping folders; 10,177 hand-typed `Vector2`/`Vector3` literals in `core/world/realm`, `core/life` and `core/story`. No place can be opened in the editor. The house rule says "new content is a scene or a Resource"; it is not followed.
- **A2. It cannot become scenes as it stands.** The world code never sets a node's `owner`, nothing packs a scene, 73 signal hookups are inline functions (a scene does not save them), and a headless bake wipes MultiMesh data (`umbral-pipeline`). A conversion is a place-by-place job on the Mac.
- **A3. Global state.** 1,065 `static var` in shipping code, 261 of them dictionaries. The lint only lists the ones typed Node or Callable; a `Variant` static that holds a node passes it (`core/face/face_bus.gd` `_talker`, `core/world/night_life/night_registry.gd` `_wx`).
- **A4. Stringly typed seams.** 528 string `.call("…")` / `call_deferred("…")`, 231 `has_method`. 159 scripts carry "No class_name (project rule)", so files reach each other by path and by name. A rename breaks at run time.
- **A5. Constants read by built name.** `get_script_constant_map()` in 21 files (`reach_towns.gd`, `realm_pois_east_works.gd`, `dress_zones.gd`, `site_dress.gd`, `lamp_places.gd`, `quest_chains.gd`, `ui/loading_screen.gd`, `ui/hotbar.gd` among them). No tool can say a constant is unused. 96 constants are named nowhere and cannot safely be deleted.
- **A6. The player has no state machine.** `Player._physics_process` is 250 lines with seven early-return states, each of which must remember `_tick_always()` itself. All seven do today.
- **A7. A frozen copy of the world's layout ships.** `core/world/realm/land_q/` (6 files, `layout_q.gd` 989 lines) is the layout as it stood before the 1.5x spread; the terrain still reads it through an un-spread mapping. Two sources of truth for where the land is.
- **A8. Files parked at the line cap.** 14 shipping scripts over 1,000 lines, 24 more between 950 and 1,000, and overflow files named `_more`, `_rest`, `_extra`, `_deepen_b`, `_deepen_c`. The lint's 1,000-line rule is being met by cutting, not by design. 37 functions are over 150 lines, 232 over 80.
- **A9. History in the names.** 851 comments carry a round tag ("r36:"); files are named for rounds and expansions (`realm_pois_doubled_realm.gd`, `quest_chains_west_marches.gd`, `props_w2`, `r39/`). Finding a place means knowing when it was added.
- **A10. Rules that are not kept.** "Find things with groups, not `get_parent()`": 302 `get_parent()` and 329 `find_child`/`find_children` calls; 159 group lookups still pass a string, 471 use `Groups.*`.
- **A11. Culling by node name.** `Atmosphere._cull_geometry` decides a mesh's range from name prefixes ("spore", "cap", "fern", "grass", "pebble"). A rename changes what is drawn.
- **A12. `Travel` is four things.** Scene travel, the save and its slots, the inventory, and boss reward rules, in one autoload (`autoload/travel.gd`, 771 lines).
- **A13. Signals are connected and left.** 506 `connect`, 8 `disconnect`. Safe while every listener dies with the night.
- **A14. A dormant module ships.** `core/face/face_rig.gd` (622 lines) is referenced by nothing; `face_data.gd` holds constants for it. It waits for models that are not there.
- **A15. Not Godot's way, by choice:** the UI is one scene and 20 of 69 UI scripts paint in `_draw`; `@export` in 22 files; no text through `tr()` (untranslatable).

## 5. Performance (from the code and the log's own numbers; nothing measured in this pass)

- **F1. Loading rebuilds the world every boot.** About 28 build steps run in script on the main thread; 6 places in `core/world/realm` hand work to other cores; meshes come from a cache (23 load sites) but the nodes are made again through 381 `add_child` sites. `DECISIONS.md` (26 Nov) records 26 s warm.
- **F2. Memory.** The same entry: a 2.4 GB heap after the build, 1.3 GB of it flora in 5.7 million allocations, plus 2.3 GB of video memory. `tools/run_tests.sh` notes about 5 GB a world test.
- **F2c. The build's heap, step by step, on GitHub's runner (27 Nov; headless, 2 cores, 7 GB, nothing in the generator cache).**
  The `tests` workflow builds the night once (`r30_design_test`) and prints every step's time and heap. Three readings agree to
  a few MB: 543 MB after the land; 1,075 after the terrain stamp; the village's people (worker threads, cold) +228 MB;
  **flora +954 MB**; the next 4 s (the summit's dress, and the camps' 190 pawns, which are raised in that window: their heap
  is printed on its own from the next run) **+374 MB**; "assets" (wayfinding) +337 MB in 7.4 s; under 60 MB a step after that;
  **3,132 MB at the terrain settle**. The world there is 109,917 nodes: **47,263 MultiMeshes for 1.9 million plants (1.6 million
  of them grass: about 40 plants a batch)** and 27,626 flora colliders. A cold build is the worst case (the Mac's warm build was
  2.4 GB); the order of the steps is the same.
- **F2e. A foe is about 0.2 MB; its kind is 21 to 39 MB (measured, `zz/pawn_mem_probe` on the runner).** The camps' 190 pawns
  took the build's heap from 2,140 to 2,440 MB, which read as 1.6 MB a pawn. It is not: ten of each kind built with no world
  cost 121 KB each (the four-legged kinds, 30 nodes) to 180-206 KB (the two-legged, 31-40 nodes), all given back when freed.
  The first of a kind costs 3 MB (crawler, leaper, burrower, mite), 21-23 MB (wretch, spitter, gaunt) or 33-39 MB (the other
  eight): the kind's model and its texture set, which a headless run keeps on the heap and the windowed game sends to video
  memory. So the 300 MB was fifteen kinds' textures, the same megapixels as F2a, and pawns are not where the memory is.
  The nine wretches built first gave back 89 of their 183 KB each; built again last they gave back all 175: first-use pools
  shared by every foe, not a leak.
- **F2f. Wayfinding's +360 MB is the places.** By part on the runner: the lanterns +1 MB, the edge rocks +13 MB, the glows,
  way-posts, tower and `realm_pois` +360 MB. Headless that is again mostly the places' models and textures (`props_w2`).
- **F2d. Done, measured: the scatter's scratch was kept all night on a first boot** (normals and keep-out grids, a Dictionary
  per 4 m cell, per-cell arrays, `flora_layers`' handle on the unfinished buffers). Let go once the placement is stored: the
  heap after flora went 2,259 -> 2,165 MB and the build's end 3,132 -> 3,038 MB, peak 3,256 -> 3,162 (**-94 MB**, same runner,
  same test). A warm boot never made it, so this is the first boot's gain only.
- **T6. A world test passes on GitHub's runner, and the engine then aborts on the way out about half the time.**
  `r30_design_test` printed its final PASS in all five runs read (356 to 455 s for the whole build and test, cold); in three
  of them the process then ended with exit 134 (an abort during quit, after the last check, with a 3 GB world to tear down), and
  `run_tests.sh` rightly counts that as a failure. Until the abort is found, world tests on the runner are a measurement, not
  a gate. The clean exit printed "21 ObjectDB instances were leaked at exit" and "1 resources still in use".
- **F2a. Where the video memory is (counted from the `.import` files, 27 Nov).** Every texture is VRAM-compressed with mipmaps, so
  nothing is wasted by format. The size is resolution: 753 compressed textures, 1,521 megapixels, 20 of them 4K and 181 2K. By
  folder: `art/models/bosses` 403 MP (36 files), `art/models/aaa` 346 MP (91), `art/textures/props_w2` 138 MP (60), flora 50 MP.
  At a byte a pixel plus mips that is about 2 GB if all of it is resident, which is the 2.3 GB the load pass measured.
  **The five great ones' baked sets alone are about a quarter of it and were resident all night**: `ClipRig._boss_mats` was a
  static cache and the loading screen's warm-up builds every boss. Holding them weakly (a set lives while a rig wears it) was
  written and **taken out again the same day**: the maps would then reach the video card on the approach to an arena, a hitch,
  and Luke's order is no hitches at all. It stays an option only with a measured, hitch-free upload (in slices, under a fade).
- **F2b. One collision shape per trunk.** `flora_emit.gd` made a new `CylinderShape3D` / `BoxShape3D` for every trunk, log,
  stump and cairn (a resource and a physics-server shape each). Shared by size now (branch), as `TreeBody`'s capsules already
  were. Still one `CollisionShape3D` node per collider: `night_air`, `contact_ao` (which also keeps every one in a list) and
  the wildlife read those nodes, so removing them means giving those three the trunk list as data. That is the larger part of
  the flora's 5.7 million allocations and is not done.
- **F2g. Where the flora's batches go (counted on the runner).** 2,635 chunks, 90 kind ids, 47,263 MultiMeshes. Grass is 8,292
  batches twice over (its near clump and its far clump are two meshes on the same 1,613,001 plants: 16,584 batches, 195 plants
  each); then tall grass 1,620, shrubs 1,376 x 2 (stems and cards), flowers 1,193, heather 1,149, litter 1,145, moss 1,048,
  fern 1,045. Each is a different mesh in a 24 m chunk, so none can share a draw as built; fewer batches means bigger chunks
  or fewer variants, which changes the fade and the look. Not changed.
- **H1. Done: a search of the whole tree every half second.** While a night-ward burned, `hearth.gd` asked
  `root.find_child("Village")` twice a second; the shop asked at every restock and purchase, the journal at every map draw. The
  Village is added after the flora, so each search walked about 100,000 nodes before it found it. It is found by group now.
  Every other whole-tree search outside the build was read: the rest run once, are cached, or (the Weather) are already held to
  one try in twenty seconds. Not measured on the Mac; the cost of one such walk there is not known.
- **F3. Draw calls.** The same log: 2,200 to 2,700 draws in the heavy views, 102 to 119 fps where the target is 120.
- **F4. Shader warm-up is a hand-kept list.** `ui/loading_screen.gd` spawns each foe, elite, look and spell once (`_show_combat`, `_show_elites`, `_show_r28`, `_cast_every_spell`). Content added to the game and not to that list compiles in play.
- **F5. About 100 always-on scripts.** 216 scripts have a tick function and 127 never switch it off. The ones read are timer-throttled; the fixed cost is still there every frame.
- **F6. The shadow budget is paid for with the picture** (V4).
- **Struck:** "eight effects scan every foe every frame" (the 10 Nov review, repeated in this session): they tick every 0.25 s or once. Not a cost.

## 6. Tests and CI

- **T1. Done, measured (27 Nov).** No test had run on GitHub since 24 Nov: the import alone passed the job's 15 minutes. With the
  LFS objects and the import cached, the import step takes **33 s** (27 to 47 minutes cold, measured on four runs) and the quick
  tier is green: ALL 30 PASS on three runs. The tier itself takes 161 to 223 s on the 2-core runner and most of that is thirty
  engine starts of 6 to 9 s; a fixed step (`TEST_FIXED_FPS`) took `opening_test` from 55 s to 8-11 s and `story_test` from 32 s to
  19-29 s and no more than that off the whole. `interp_audit` and `ui_r33` measure the real clock and stay on it. The next gain is
  one process for many tests (T3), not a faster frame.
- **T2. CI never ran the game.** 30 of 95 tests (the world-free tier): saves, quests, audio, UI. No combat, movement, foe or world test runs there.
- **T3. 65 tests each boot the whole night** (30 to 170 s and about 5 GB each). Picking tests by `code_graph.py impact` does not help: one UI leaf reaches 83 of 95. The fix is one process that boots the night once and runs them in turn.
- **T4. `zz/` is a drawer.** 96 test scripts among 311 scripts: probes, shot scenes, trailers and benches share the folder.
- **T5. Tests cannot see.** Every open problem in section 1 is visual or a matter of timing. No test would have caught any of them.

## 7. Debug code in the shipped game

- **S1.** 149 distinct command-line flags are read in 79 shipping files (157 reads): `--no-wonders`, `--immortal`, `--fight-bench`, `--no-occlusion`, and so on. Each is a branch a player's build carries and a test never exercises both ways.
- **S2.** 415 `print` calls in shipping code; `core/debug/` is 2,489 lines and is exported.
- **S3.** `core/util/mac_helpers.gd` kills macOS system helper processes by name when the game quits. It works round an OS quirk; it is also a game sending SIGKILL to processes it did not start.

## 8. Shipping

- **H1. The Mac build is a workaround.** `tools/pack_mac.sh` puts a Linux `.pck` inside an existing `.app` and signs it ad hoc. Not notarised; it will not open on another Mac without the user overriding Gatekeeper.
- **H2. No licence file.** `assets/provenance.csv` lists 10 files; `art/` holds 2,471. `tools/sfx_ai/` generates sound with Stable Audio Open, whose licence has commercial terms: check before selling.
- **H3. Saves are `ConfigFile`s,** which can build objects while parsing. Fine for a local save; do not load a save from someone else. A text filter is not the fix (a system may store anything in `Travel.systems`).
- **H4.** Version `0.1.0`; the project description is stale (D3).

## 9. Art source defects (Blender 4.5.17, all 453 GLBs, 27 Nov)

Rerun: `tools/blender/check_models.py` and `tools/blender/glb_materials.py`. 0 import errors, 0 inside-out closed meshes, 0
mirrored objects, 0 duplicate faces. Open edges in 439 of 453 files: by design, which is why V1 mattered.

**Flipped faces (edges between faces wound opposite ways):** `wanderer_gen_parts.glb` 544, `r37e_spire.glb` 16, `props/lamp_niche.glb` 9,
`props_w2/weirford_watch_hut.glb` 8, `weirford_inn.glb` 8, `weirford_cot_b.glb` 8, `weirford_cot_a.glb` 8, `props/lamp_hang.glb` 5,
`weirford_stables.glb` 4, `weirford_smithy.glb` 4, `props/lamp_pane.glb` 4, `wonder_hollow_king.glb` 3, `props/lamp_post.glb` 3,
`wonder_cave_0.glb` 2, `gothic_bay.glb` 2, `aaa/quiller.glb` 1.

**Zero-area faces:** `grunt_gaunt.glb` 758, `grunt_ossuant.glb` 716, `upward_falls.glb` 586, `vista_bell.glb` 352, `grunt_bulwark.glb` 294,
`grunt_cinder_caster.glb` 142, `grunt_crawler.glb` 128, `grunt_mite.glb` 120, `grunt_wretch.glb` 104, `grunt_pilgrim.glb` 92,
`wanderer_gen_parts.glb` 92, `grunt_leaper.glb` 88, `grunt_burrower.glb` 88, `grunt_tollman.glb` 70, `grunt_spitter.glb` 68,
`grunt_chanter.glb` 68, `props/lamp_niche.glb` 51, `grunt_quiller.glb` 48, `grunt_husk.glb` 48, `orchard_mother_tree.glb` 40,
`props/ember_post.glb` 32, `props/lamp_post.glb` 31, `props/lamp_pane.glb` 31, `props/lamp_hang.glb` 31, `props/lamp_cresset.glb` 29,
`props/chandelier.glb` 16, `wanderer_parts.glb` 13, `reach_s_castellum.glb` 12, `staff.glb` 8, `reach_s_arches.glb` 8,
`props/lore_headstone_cross.glb` 8, `wonder_cave_2.glb` 1.

**Non-manifold edges:** `wonder_hollow_king.glb` 122, `wonder_sleeper.glb` 67, `wonder_cave_0.glb` 23, `wonder_cave_6.glb` 18,
`wonder_cave_3.glb` 17, `wonder_cave_1.glb` 15, `wonder_cave_5.glb` 12, `wonder_cave_4.glb` 12, `wonder_cave_2.glb` 8, `props/ss_oak.glb` 2,
`r37_statue.glb` 1, `r37_plinth.glb` 1, `wanderer_gen_parts.glb` 1.

**Single-sided materials (closed bodies: correct as they are):** the twelve `aaa/*.glb` skins, `wanderer_parts.glb`,
`wanderer_gen_parts.glb`, `import/stone_step_platform.glb`, `toad.glb`.

**From `ARCH_REVIEW.md`, still open:** Hearthward's forge lean-to is the old size beside buildings scaled 1.4x.

## 10. Docs and repository

- **R1.** 99 Markdown files, 2.5 MB. `THE_NIGHT.md` alone is 945 KB. `DECISIONS.md` has 53 lines over 300 characters: a log nobody can scan.
- **R2.** 3.4 GB of LFS objects in 2,713 files; a fresh checkout and import took CI past 40 minutes.
- **R3.** Godot imports `assets/provenance.csv` as four translation files (`assets/*.translation`): junk in the tree.
- **R4.** Two agent rule sets (`.cursor/rules`, `AGENTS.md`) plus 28 skills, most of them generic Blender skills. Now one skills folder, linked (`PLUGINS.md`).

## 11. What is good (keep it)

- The save: temp file and rename, a backup, a format version, unknown keys kept, every value type-checked on load.
- Every function is typed (9,895). No TODO or FIXME. World generation uses seeded random numbers.
- Enemies skip ticks when far and idle, think at a set rate, and find neighbours through a spatial index. `LightGrid` is binned.
- File opens are checked; no crash was found from an empty lookup or an unchecked cast; the two static signal hookups disconnect themselves.
- Five autoloads, a signal bus, groups, named input actions, Jolt with physics interpolation.
- The test runner (isolated HOME per test, a watchdog, fails on any script error) and the ratchet lint.
- Settings a player needs are there: rebinding, a text scale, subtitle styles, a colour-blind palette.
- From `ARCH_REVIEW.md`: the chapel ruin's silhouette, Hearthward's axis to the stair, Weirford's quay, the salt crystals and the Star Crater.

## 12. Changed on `harden/27-nov` (pull request 1), none of it seen in the game

V1 two-sided materials; the loading cover's 25 s hold (V3); `Travel.go` clears the light zones after the new night takes over, not
before the load; `use_slot` resets the backup flag; the cinematics' focus pull is per second; twelve uncalled functions and ten
unused variables removed; CI caching (T1); `./ur`, `PLUGINS.md`, the lint hook; the README's boss list.

Found by reading `autoload/` in full (five files) and fixed with tests in `zz/rebind_test.gd`: **saved key bindings were lost at every
boot when two keys had been swapped** or when a binding later in the file freed a key an earlier one took (`InputSetup.apply_overrides`
judged each against the defaults, one at a time); "Reset to defaults" left the living-night switch as the player had set it.

Found by reading `core/player` and fixed, **no test yet** (a real `Player` only exists in the world tests): **hollowed while hanging
from a ledge, the body still answered the keys**: `_tick_hang` reads jump, slide and dodge itself, so a press during the collapse
climbed it up or kicked it off the wall.

**The ash a hollowing costs came straight back** (`core/player/ash_mound.gd`): the heap is laid under the wanderer who fell, and its
own tick took it up for whoever stood within 1.8 m, which was the wanderer, still lying there for the collapse. Dying on the ground
cost nothing. The heap now waits until the wanderer has been away from it. `zz/r30_design_test.gd` skipped its check when the heap
was already gone; it now fails on that. Not run: it is a world test.

Found by reading `core/enemy`, `core/world` and `core/skills`, each with a check in `zz/session_state_test.gd` (run here, passes):
- **A foe put to sleep mid-tell kept its attack token.** There are two melee tokens (`Enemy.MAX_ATTACKERS`); `Enemy.sleep()` took
  back the tell and the cast and not the token, and `_held()` only drops the dead and the freed. With both held by sleepers no other
  foe could wind up until one of them woke. It needs the wanderer carried out of sleep range inside a tell (a fire's road, a waking
  at the checkpoint), so it is rare; when it happens every melee foe only circles.
- **A foe that fell as the wanderer was carried off stayed a corpse for good.** The spawner put the dying body to sleep, its death
  tween is bound to the node and stopped, the slot raised a new pawn and nothing ever woke the old one. A falling foe is no longer slept.
- **A seal's kill count outlived the guards it counted.** `EnemySpawner._seal_kills` is static and was cleared only by the Deeper
  Night; guards are planted afresh on every build. After a trip through another scene, or another save in the same run, the old
  kills still counted and a seal opened with guards standing. A seeding now starts its own seals again.

No test (a world test would be needed):
- **An arena gate could shut invisible.** `WardSeal.release()` runs a 1.2 s lift that ends by hiding the barrier; `close()` inside
  that time (walk out of a fight and straight back in: `BossArena` holds at radius + 6 m and resumes at the radius) started a second
  tween and the first one's last step hid a gate that was shut. One tween at a time now.
- **A Risen Pilgrim struck in its grave slid at the wanderer while still buried.** The blow sets it chasing (`Enemy._provoke`), and
  the chase steers every physics tick; the Pilgrim's own think only zeroes the wish ten times a second. For the 1.15 s of the
  rise it travelled at walking pace sunk to the shoulders. It now does not steer until it is up (`pilgrim.gd _chases_directly`).
- **Spitters, Chanters and Tollmen never knew the wanderer was sheltering in light.** The seconds in light (`_lit_t`) were counted
  inside `Enemy._think`, which those three replace without calling it (and the Cinder Caster, the Quiller, the Brood Mother and
  two elites stand on the Spitter). For all of them it stayed 0: the Spitter's "no new spit at someone sheltering in light"
  (`can_cast`) and its giving up on a ward never came true, so a spitter went on spitting into a fire's light for as long as it
  had a line. The count is now made before every kind's think (`Enemy._tick_lit`). With it the Spitter also keeps the calm it is
  given and does not wake on a sheltering wanderer, or it would have given up and chased again ten times a second. **A change of
  behaviour in the wanderer's favour, as the code already described it; not seen in play.**
- A wandering Umbral Well (the Ash Seed) walked the whole foe group every physics tick; it asks `FoeIndex` now. Every other
  whole-group scan of `Groups.ENEMY` in a `_process` or `_physics_process` (nine files) is behind a timer of 0.25 s or more: checked.
- `MagicBolt`: an unreachable impact player after a `return`, its variable and three unused names, removed.

**A claim withdrawn (27 Nov):** "a Rift Step cast mid-mantle or mid-climb is dragged back". The path does not exist in play:
`Player.skills_locked()` stops the SkillBook's whole tick during a mantle, hang, climb, vault or roll, so no spell is read then. The
change made for it was taken out again.

Noted, not changed:
- **Rain is said to shrink a fire's sanctuary and does not.** `WxState.fire_reach` ("x a fire's sanctuary radius") is read in one
  place, `Brazier.lit_at`, which only decides whether standing in a fire makes it the checkpoint. The sanctuary itself (`LightGrid`:
  the Gloom's drain, the mending, the foes' keep-out) uses the full radius. In heavy rain (0.5) you can stand in the light, be
  rested by it, and not have it remember you. Either wire the reach into `LightGrid` or drop it: a design call.
- **Grave ash is spent in nine places by writing `Travel.items["grave_ash"]` directly** (`quest_book.gd` pay, `village_state.gd`,
  `vendor.gd`, `fire_road.gd`, `horse.gd`, `ember_trace.gd`, `kindling.gd`, `hearth.gd`, `world_map_travel.gd`). Only the vendor emits
  `item_gained` for it; two clamp at zero, seven do not. There is `Travel.give` and no `Travel.take`.
- **The buyback shelf is described as "this night" and is never cleared**: it only rolls off at its cap (`core/items/vendor.gd`).
- **A boss's cast that waited behind another is not taken back with the rest.** `BossKit.cast` runs the second cast's `done` on a
  bare timer when the bar is busy; `cancel_moves()` (a phase change, a held fight) does not reach it, so its landing can come a beat
  into the next phase or with the wanderer outside the arena. Not changed: some `done`s move the fight on (the Abbot's `_sink`), and
  dropping one blind could leave a boss stuck. It needs each of the 42 casts read against the fights' own tests.
- **A full satchel burns a unique.** `GearRuntime.store` salvages whatever arrives when the bag holds 30, a great one's named
  first-kill piece or a legend included, and `boss_drops` is already marked, so it cannot drop again. A design call (leave the
  bag on the ground, or let uniques in over the cap); the gear panel's own limits were not read.
- **A frozen foe can still strike.** Rime sets `walk_speed` to 2 % (`afflict.gd`); the wind-up and the blow do not read it, so a foe
  frozen inside its reach hits as usual. A design call (freeze as a root, or as a stun).
- `bolt_impact.wav` and `lance_impact.wav` are referenced by no script or scene any more (only `tools/refine_sfx.py`).
- **Stills cannot be drawn on GitHub's runner.** The `stills` workflow got as far as the game: lavapipe is found (`llvmpipe`), the
  import is fine, and the runner was shut down about five minutes into the build. It has 7 GB (`free -g` in the log); the same build
  passes headless, where no texture is held. A picture needs a scene that does not build the Realm, or a bigger runner.
- Cooldowns and grace windows are on the wall clock (`Time.get_ticks_msec` in `player_vitals.gd`: hurt grace, the
kill chain, the riposte), so they shrink in game terms during slow motion, and a test run with `TEST_FIXED_FPS` does not see them
as the game does.

**Read in full so far: 50 of 912 shipping scripts** (`autoload/`; `core/player`: `player`, `player_vitals`, `stamina`,
`player_interaction`, `player_mount`, `player_evasion`, `player_casting`, `player_locomotion`, `player_targeting`, `player_traversal`,
`player_camera`, `staff_arts`, `grapple`, `ash_mound`, `bolt_pool`, `magic_bolt`; `core/skills`: `skill_book`, `combat_state`, `afflict`,
`skill_nova`, `skill_tether`, `umbral_well`; `core/enemy`: `enemy`, `enemy_spawner`, `enemy_rest`, `foe_index`, `boss_kit`; `core/world`:
`boss_arena`, `ward_seal`, `zone`, `fire_road`, `brazier`, `camp_rite`, `night/reach_state`; `core/items`: `loot_bag`, `vendor`,
`gear_runtime`, `gear_drop`, `gather_node`; `core/story`: `quest_book`, `quest_runner`, `acts`, `days`; `core/life/encounters/director`;
`core/util`: `state_migrate`, `time_slow`; `village_shop`), plus the parts named at the top. Every other file has only been scanned by pattern. Nothing
was found in `player_camera`, `zone`, `fire_road`, `days`, `skill_nova`, `skill_tether`, `acts`, `reach_state`, `quest_runner`, `camp_rite`,
`time_slow`, `gear_drop`, `gather_node`, `brazier`, the encounter director.

**Additive cards in fog (27 Nov, found and fixed).** The engine mixes the fog's colour into a surface before an additive blend, so an
additive card that fades by colour with alpha left at 1 adds the fog's colour over its whole quad. Five shaders did: `lamp_halo` (a lit
square round every village lamp in mist, and one where an unlit lamp draws nothing), `weather_wisp` (a square per faded wisp),
`moon_beam`, `window_streak`, `ward_veil`. Their fade is in ALPHA now (`core/vfx/additive_fog.gdshaderinc`); clear air is unchanged.
`zz/additive_fog_probe` (lavapipe): 5 of 7 cards lit their full quad in fog before, none after. The additive StandardMaterial3Ds built in
code (35 places) were read: their textures fade by alpha, so they were never affected.

**The grey night (28 Nov, found, fixed, seen in real frames).** Luke, 25 to 27 Nov: "the trees are grey", "everything in the
distance grey", "should the mountains be so grey in the distance?". The weather publishes its light as a contract
(`WxState.light`, `wx_light.gd`): on a clear night the identity, where `key_color` and `fog_albedo` are multipliers of 1,
`fog_emission` and `fog_aniso` are additions of 0. `night_air.gd` read those four as the values themselves (as its own older
table, `weather_light.gd`, gives them), and `WxState.light` exists from the first frame, so that table never ran. So on every
clear night the froxel fog's albedo was white (the night's own is 0.07, 0.075, 0.12), its emission none, its anisotropy 0, the
moon's colour white, and the cloud shadows drifted at 3.3 m/s for 1.5: a pale grey veil over the land, the mountains and (since the
26 Nov `volumetric_fog_sky_affect = 1`) the sky. Read off the running game's Environment (`zz/free_shots --env`, the land and the
wonders built, lavapipe): albedo (1, 1, 1), emission (0, 0, 0), anisotropy 0.00, moon (1.006, 1.007, 1.0). With the fix:
(0.07, 0.075, 0.12), (0.118, 0.29, 0.627), 0.62, (0.76, 0.84, 1.0), and the frame is a night again (stills kept by Luke).
`night_air.gd` now reads the contract as written, and writes the fog's albedo and emission only while the weather has a say in
them (it restored the base every frame, which also undid the boss arenas' colour in the air, `arena_light.gd`).
`zz/night_light_test` (quick tier): 11 checks fail without the fix.
What this changes besides the clear night: every weather kind's fog. Their `fog_albedo` values (0.5 to 1.1) were being used as
the fog's whole colour (near white). Read as pure tints on the night's near-black air a fog bank was only a darker night (a still
of it), so under a weather the medium is the lighting side's own value for that kind (`weather_light.gd`: a fog bank 0.3, a
blizzard 0.5, a dust storm amber, blended by the kinds' weights) and the published value tints it. Stills of the kinds at a small
fixed time step were still being taken when this was written; the particles in the first set (several seconds of game time a
frame on the software renderer) say nothing about density.
Still open beside it: `WxState.lit_by_director` is never set, so the weather's stand-in key light still shines on top of the
moon that `night_air` already tints; and two kinds dim the moon twice (`play.dim` through `Reg.weather_dim` and `light.key_mul` through
`Reg.light_key`: the eclipse storm 0.55 x 0.34, the blood moon 0.9 x 1.6).
The sky's `volumetric_fog_sky_affect` is back at 0.15 (it was raised to 1.0 on 26 Nov so the sky took the grey veil too; with the
veil dark again that only halved the stars on the presets with the fog: `Atmosphere.VOL_SKY_AFFECT`, one number, stills of both).

**Physics on its own thread can stop the game for good: an engine race in Godot 4.7.2, fixed upstream after it (28 Nov, seen 3
times in 4 boots in a cloud session, the cause read in the engine's source).** The game went to sleep during the build or just
after it: the main thread waiting on a condition inside a physics-server call made from `CollisionObject3D` code, the physics
server's loop asleep in the worker pool's yield, every other thread idle. With `physics/3d/run_on_separate_thread=false` (a local,
untracked `override.cfg`) the same boot ran through every time and took its stills. The render thread is not part of it (it
happened with `--render-thread safe` too).
The race, from `core/templates/command_queue_mt.h` and `servers/physics_3d/physics_server_3d_wrap_mt.cpp` at tag 4.7.2-stable:
between `sync()` and `end_sync()` (the physics window) `doing_sync` is set, wrapped calls from the main thread run directly after
`flush_if_pending()`, and the server's loop will not flush (`if (!doing_sync.is_set())`). In `_flush()`, when the server thread
is still inside the tail of its own flush (`flush_read_ptr != 0`), the main thread does `lock.temp_unlock(); sync();`. In the gap
between that unlock and `sync()` taking the lock again the server thread can finish, clear the queue and go back to its yield;
the main thread then pushes its sync marker to a server that will not flush while `doing_sync` is set, and waits for ever.
Upstream `master` has replaced those two lines with `_sync_internal(lock)`, which pushes the marker without letting go of the
lock: the same hole, closed.
It needs the server thread kept off the CPU for an instant right after it wakes the main thread, so it needs more runnable
threads than cores: here 2 cores, the software renderer on both and `worker_pool/max_threads=8`. Luke's Mac has 12 cores and has
shown no freeze. A player's 4-core PC under load (the 8 worker threads all busy, the render thread, the physics thread) is nearer
to this session than to the Mac. Nothing in the project's own code can close the window. The choices, Luke's to make:
1. leave it and take the engine's next patch release when it carries the fix;
2. `physics/3d/run_on_separate_thread=false` now (the race is gone; the physics step goes back on the main thread, cost not
   measured here);
3. leave it on and let `worker_pool/max_threads` follow the machine (`-1`) so small CPUs are less oversubscribed: narrower, not closed.
The tests' abort at quit on the 2-core runners (T6) has not been tried against this yet.

**Two rains (27 Nov, found and changed; seen side by side on the studio scene, not in the Realm).** The slow front's rain (drizzle, storm, sleet) had a renderer of its
own in `weather.gd` (`DrizzleStreaks`: 1,600 unlit quads in a box 7 m ahead of the camera, none inside 2 m, no depth layers, no far
curtains, sleet drawn as rain), and the 23 intense kinds have `weather_fx.gd` (lit streaks round the eye, the full-screen air pass with
its depth layers and curtains). A drizzle and a thunderstorm were two looks, cross-faded. The front's rain is now a candidate in
`weather_fx._targets()` like any kind's (`FRONT_NEAR` / `FRONT_AIR` / `FRONT_SHEETS`: 0.4 / 0.36 / 0.3 of a storm's, more with thunder);
`DrizzleStreaks` stays only for `--scape-off`. On `zz/atmos_studio --front=old` against `--front=rain` (lavapipe, a 1/20 s step): the
old drizzle is a few short upright dashes near the lens; the new one is slanted rain in depth across the frame, the near streaks long
and the far ones fine. It reads as steady rain more than as a drizzle: `FRONT_NEAR` and `FRONT_AIR` are the two numbers to lower if
Luke wants it thinner. It also means a plain drizzle now pays the air pass (one full-screen pass), which until now only the intense
kinds did.

**The robe, measured (28 Nov; nothing changed).** `zz/wanderer_clips_review` on the real cloth (the GPU step runs on lavapipe),
60 Hz, side lens, nine moves. As drawn, in the strips: the skirt hangs, trails in a run, swings in a turn and covers the legs; it
reads as heavy wool, not as the bell of the first passes. By the tool's own numbers the open item is the one round 13 left owed:

| move | skirt edges stretched past 3% | 99th percentile | the worst edge | leg seen through the front |
|---|---|---|---|---|
| standing | 5 to 7% | +17 to +24% | +55 to +64% | 0 to 0.2% |
| start, walk into run, run into sprint, pivot | 23 to 31% | +60% (the measure's cap) | 14 to 38 times its length | 0.8 to 3.5% |
| stop, turn on the spot | 14 to 15% | +40 to +50% | 5 to 11 times | 1.3 to 2.2% |

The cloth's own grid holds its lengths (its worst edge +2.4 to +3.3% standing): the stretch is in how the coat's vertices ride the
grid. The worst edge of each move is in one of two places: under the belt at the front closure, where the grid's column count wraps
(columns -0.4 / 23.3, 23.5 / 23.1, 0.0 / -0.3, rows 1.3 to 1.9: walk into run, run into sprint, the running jump, and standing),
or near the hem at rows 9.0 to 9.4 (columns 8 to 14: the start, sprint into run, the stop, the pivot). Those two are where to look. The `--pierce` measure reports legs "through" the coat on 14 to 49% of samples in motion: it skins the coat on
the CPU by its bones and so no longer describes the simulated coat (it predates round 9); do not read it.

**GitHub Actions minutes (27 Nov).** 1,803 of the month's 2,000 were used, most of them by this branch's pushes (10 to 14 minutes a
run). Pushes carry `[skip ci]` until the count resets on 1 Dec; the quick tests and the lavapipe probes run in the cloud session.

**The graphics settings pass (27 Nov).** Every row was read against where it is applied; a real driver (lavapipe) now runs in a
cloud session for small scenes, so two of these were seen and not only read.

| What | Was | Now |
|---|---|---|
| Screen reflections (Cinematic, or the checkbox) | `ssr_max_steps = 4`. On a test floor the picture and the floor's brightness were the same as with reflections off: a sliver a few pixels tall under each box. The setting did next to nothing. | 32 steps: 98% of what the engine's default 64 gives on that floor. Its cost on Luke's GPU is not measured (`fight_bench` has an "SSR off" toggle for it). |
| Volumetric fog density by preset | The preset's factor multiplied the whole density, the weather's and the night air's offsets with it; a preset changed in mist or indoors left the difference on the fog for the night. | The night's own share moves as an amount. `zz/fog_tier_test`. |
| Room and cave fog | The cuts (0.0095 / 0.007) were sized to a density of 0.011; at Medium and High (0.0138 / 0.0149) a room kept 0.004 to 0.005 where 0.0015 was meant. | Scaled by the tier's factor. **This changes a look Luke has had since 24 Nov: rooms and caves are clearer at Medium and High.** |
| Ground mist and sky ambient rows | Set when the night was built; a preset changed in play kept the old ones until the next load. | Follow the preset. |
| Weather exposure on Low | The eye adaptation's switch returned before the weather's exposure was read: no eclipse storm, void storm or whiteout exposure on Low. | Low has no room adaptation and keeps the weather's. |
| All 135 shaders | Never compiled outside Luke's Mac. | `zz/shader_check` compiles each on a real driver: 135 clean. |

Read and left alone, with the reason: SSAO is off by Luke's word (14 Nov). Draw distances (`StreamingQuality`, `FadeGuard`) are baked
into the meshes when the Realm is built, so a preset changed in play moves fog, shadows and effects at once and distances at the next
load; the menu does not say so. Shadow fade is the last fifth of the reach (35 to 44 m at High). The moon's shafts are its shadow map in
the fog, so they stop where the shadow does (22 / 28 / 44 m) while the fog runs to 50 m: past the reach the fog is lit and unshadowed.
That, and V4, are one number (`MOON_FAR`); `--moon-far=120` shows it and what it costs.

**The world-free tests do run in a cloud session** (found 27 Nov): the scripts' class cache is enough, about 10 s a test. 25 of the 30
quick tests pass there; `enemy_audio`, `foley`, `horse_slide`, `guide` and `night_life` fail only on sounds, models and textures that
were never imported there. So a script fix with a quick test is checked before it is pushed; a world test still needs GitHub or the Mac.

**The world answering the wanderer (28 Nov, second round).** Luke: "make sure the world can interact with the visual correctly".

| What | Was | Now |
|---|---|---|
| **The ground the game asks for is not the ground that is drawn** | `TerrainStamp` moves the terrain under sites, mounds and settled floors after `RealmLand`'s height grid is made, and `RealmLand.height_at` went on answering the ground as designed. Measured on the full build (`zz/stamp_probe`): 9,168 of the grid's 242,963 vertices moved by more than 0.4 m, 5,776 by more than 0.9 m, 2,270 by more than 2.5 m, up to 18 m, in 322 places (every site). 60 calls in the wildlife, 28 in the weather, the footprints, the trample test, the moths, the fog banks and the contact shadows ask `height_at` while the game runs. By the code: a footprint is laid at `height_at + 4 cm` (under raised ground, in the air over lowered ground), and the trample and print tests need the walker within 0.9 m / 0.4 m of it, so neither ran where the ground rose more than that. Found from the map audit: `downs_track` by the Grandmother Oak reported terrain 1.7 to 4 m over "the way's ground". | `TerrainStamp.release()` hands the build's change to `core/world/land_as_built.gd`, which replaces the grid: once the Realm is built `height_at` is the terrain (within 0.15 m of the collider on 3,985 of 4,000 moved spots, worst 0.47 m). Nothing changes while the Realm builds. `RealmLand.in_water` compares the same height with the water's level, so it follows too: ground a site cut below the water is wet, ground raised out of it is dry (two of 126 frogs' bank seats stand 3 cm under the water by the built ground; `zz/life_test` now allows a seat its own 5 cm). `world_react`, `life`, `world_weather` and `grounded` pass with it. Seen once on lavapipe (High, `zz/weather_shots --build=4 --close=-125.7:261.8`): after a blizzard built its snow over the oak's mound, where the ground was raised 4 m, the wanderer's bootprints lie on the snow. Not compared with the old code in the same still, and not seen on the Mac: walk onto a site's raised or cut ground and look for prints and parted grass. |
| Things seated while the Realm builds | The wildlife's signs and anything else that asks `height_at` between the stamp and the end of the build are still seated on the designed ground at sites. | Open. Baking after `TerrainStamp.apply` as well would fix it and move every such placement at a site: a build change to make on the Mac with the map audit beside it. |
| Frost on the lens (blizzard, freezing sleet) | Thresholded value noise: white cotton-wool blobs round the screen (`zz/lens_probe` still). | Feathers of ice: plates that freeze whole as the front reaches them, a spine toward the middle of the screen, barbs swept back, a ragged reach that takes the corners first. Seen on lavapipe at 1280 x 720 and in the Realm's blizzard. The Realm still showed a second fault, old as the layer: the ice's colour was added whole to the tint's and the vignette's, so wherever a weather also tinted the frame the ice's front drew a hard rounded line round the screen. The ice is laid over them now (`zz/lens_probe --blizzard`). |
| The trample field and the wading rings | Only headless tests, which never draw. | `zz/trample_probe` and `zz/ripple_probe` on a real driver: the signed lean either side of a path, the flattening, the trail, the copy the grass reads (within 0.004 of the sim), a ring on the Realm's water after a second pool was made and released. Both pass; nothing was wrong. |
| All 24 weather kinds after the fog's medium changed | Three seen. | Each drawn at full weight in `zz/atmos_studio` (the game's own renderer on plain shapes): every one is distinct and none is blown out or black. The blizzard was also seen in the Realm (snow lying over the downs with bare rock showing through, flakes, the far lights and the Crowns dark behind). Density at play speed in the Realm is still not judged: a still of a software renderer says nothing about motion. |

**The falling rain and snow (28 Nov; Luke: "it looks cartoonish", "it feels attached to the screen instead of actual rain").**

| What | Was | Now |
|---|---|---|
| The drop layers of `weather_air.gdshader` (nearly all the rain, sleet, hail, snow, ash and embers on screen) | Five cylinders round the camera, each drop placed by its ANGLE round the camera and its height. Turning was allowed for, but a step was not: the whole field walked with the wanderer, with no parallax between near and far drops. The slant was one number from the camera's facing, so the rain's lean turned with the view. | A drop is placed in the WORLD's metres (along the tangent of its sixteenth of the sky, each layer's lattice turned so seams never line up, drops fading at a seam). Measured on lavapipe with time held (`zz/atmos_studio --shift=0.5 --turn=8`, phase correlation of the sky): for a 0.5 m step the 12.8 m and 6.4 m layers move 27 and 54 pixels (geometry says 27.8 and 55.5); for an 8 degree turn the field moves 97 pixels (100). The wind slants each part of the sky by its own share. **Not seen in motion**: a software renderer gives stills. |
| How a drop looks | Every streak in a layer the same length and width, a hard-edged bar at 55 to 100 % of one brightness. | Each has its own length (0.55 to 1.45), size, lean and brightness (many faint, a few bright, the mean kept), a soft round profile, and within 6 m of the eye it is out of focus: up to 3.5 times as wide and as much fainter. |
| Rows of the field | `travel` wraps every 256 m and the rows' hash did not: the whole field reshuffled in one frame (every 23 s in a downpour, every 3 min in snow). | Rows wrap with it. |
| Drops on the lens (High) | A downpour put about 2,000 beads on the glass, each with a white pin-point: a screen of dots fixed to the view. | About 100 in a monsoon, 40 in a thunderstorm, the pin-point half as bright, two or three drops running. |
| The robe under a roof | The robe's wind, its flutter, his lean into the wind, his hunch and his soaking read the open sky's weather with no thought for shelter: inside the Keg in a storm his robe streamed and he was drenched. Ordinary front rain never wetted him at all (only the intense kinds did). | The weather publishes its own "roofed or walled in" (`WxState.shelter`) and the front's rain (`WxState.front_rain`); `wanderer_motion.gd` scales all of it by the open sky. By the code; not seen. |
| Weather on ground a site cut down | `Weather._roofed` calls the camera underground when it is 4 m under `RealmLand.height_at`, which was the designed ground: standing in the open on ground a site had cut more than 4 m down (the Greyfell keep, the Arches, the Pans, Fallowmere: up to 16 m) shut the weather and the ground haze off. | Follows the ground as built (the fix above this table's). |

**The robe in the weather, seen (28 Nov; Luke: "does the wind constantly blow the clothing back and forth like real life?").**
Strips from `zz/wanderer_clips_review` on lavapipe (the real runtime, the GPU cloth), `--cam=side` and `--cam=back`:

- Rain darkens the cloth and it hangs limper; a blizzard lays snow on the hood and shoulders and he hunches into it. Both as meant.
- **The wind's own shape (28 Nov, later the same day; Luke's goal: a shirt flying in the wind).** The cause of the still skirt is
  the drive back to the cut: in the solver it is a spring of stiffness drive / step, which holds a full gale's push to 5 to 14 cm
  at the hem. Letting it go (the drive by the wind's square, softer bending, a strong flapping force) SHREDDED the skirt on a walk
  into a gale (seen; thrown away, never pushed). What is pushed: the skirt's TARGET leans downwind (0.36 m at the lee hem in a
  gale, 15 % of that on the windward side), swells and sinks as a billow runs down the wind about once a second, and ripples faster
  on top; plus a small flapping force (`FLAP`). The cloth is still driven to one whole shape. Seen on lavapipe: 18 frames of a walk
  into a gale with these values, the skirt whole and the legs covered in each, streaming behind him; with the first values (45 %
  windward) 18 frames of the blizzard walk across the moment the skirt used to ride up (it does not), and 12 of a standing gale
  from behind (it leans to the lee and its outline changes each frame). Not seen: the final values standing or in the blizzard,
  motion at speed, any of it on the Mac. `robe_sim.glsl` is an imported resource: the editor or the pack step must reimport it.
- **A standing gale hardly moved the skirt (before the change above).** `stand_gale` (strength 1, gale 1, a cross wind), six frames over 0.7 s from behind: the
  skirt hangs even on both sides and barely changes. The wind does reach the solver (11.9 m/s in that segment, the review's own
  `WCR ROBE ... wind`), and `robe_sim.glsl` pulses it every 1 to 3 s with a flutter on top, so what holds the cloth is its drive
  toward the cut and its leash, not a missing wind. Most of the motion in the walking strips is the walk's. Open: this was capped
  on purpose once ("a gale in the weather reel lifted the robe to his waist"), so it wants tuning against frames, not a bigger number.
- **The skirt rides up to the hips for about 0.2 s** in `walk_blizzard` at 4.8 to 4.95 s when it follows `walk_start, walk,
  walk_gale` (seen in two runs at the same moment: both legs bare, the skirt bunched at the hips, then it falls back). Not seen
  from 4.4 to 5.5 s when the blizzard follows `walk_start` alone, so it is not the snow settling; the body's pose numbers show an
  ordinary walk through it (`--pose`, headless). **Cause not found.** Not a reset (the reset needs a 1.5 m jump or a 0.25 s frame).
- **Small dark triangles on the dress (Luke: "small transparent triangles that sometimes pop up on the dress, and when the lamp
  goes inside the dress it seems to light those up").** MOSTLY FIXED (28 Nov, afternoon): the coat's 2.5 cm clearance off the
  thighs (`ROBE_WRAP`) turned the triangles over in a walk; it now follows his pace (`robe_wrap_k` from `RobeSim`: -2 cm standing
  and walking, the full 2.5 cm from a run). Seen: the close walk strip has one small pit left of the five; the side sprint strip
  matches the old one (legs covered). The history below is how it was found. Seen in a close front strip of a calm walk
  (`--cam=front --cam-dist=1.25 --look-y=0.55 --strip-w=500 --strip=walk,6,1.0,5`): dark pits in the coat's front panels at thigh
  height, up to about 7 cm across, the same in every run. Narrowed by experiment (each a 5 minute run):
  they are in `G_Coat` itself (still there with the thighs, shins, tunic, gear, satchel, sleeves, bells, mantle and gloves
  hidden: `--hide=`); they come from the push out of the body (none with `--no-push`); they are geometry, not shading (still
  there with the push's normal bend off). Four changes to `cloth_push.gdshaderinc` did not remove them and were taken out again:
  shading a turned-over triangle as the outside; mirroring a normal that points into the limb; one push for every layer at a
  place; letting a limb outside the coat pass. Edits to that file do take effect (an offset moved the coat). A debug view that
  coloured the coat by facing, push and depth found every pit is a BACK face in the patch pushed out over a thigh, the same with
  the simulation frozen to its cut: the push turns a few triangles over. Making the push distance continuous between neighbours
  did not remove them; discarding the inner skin's back faces left holes (the body behind); shading a back face with the
  simulated surface's outward normal left them dark. G_Coat in `art/blender/aaa_wanderer.blend`: 5,317 vertices, 8,755 faces,
  1,811 open edges (two-sided layers and many pieces after six clothfix passes: cut4, wrap4, layers6). By the code, the lantern
  is not a collider for the cloth, so it can swing inside the skirt.
- **Closing the opening (Luke asked for it, 28 Nov).** Not done. It means re-sewing the two cut fronts of that mesh in Blender
  (`tools/blender/aaa/wanderer_clothfix.py` passes 4 to 6 cut them, wrapped the outer over the inner and layered them) and then
  the game's coat grid (`core/anim/robe_grid.gd` labels each front, `_cut_front`) and the overlap depth code written for a closed
  tube. Blender 5.2 runs here as a Python module (`/home/claude/bpyenv`, not in the repo); the shipped coat came from 4.5.
- **Should the skirt have its vertical opening?** The open front with two overlapping fronts is where most of the robe's special
  cases live (which front a vertex belongs to, the overlap's gap, the clasp and the sewing from belt to knee, each layer's depth,
  past rounds' z-fighting strips, cut faces and fronts parting round a leg), and the simulation already sews it shut (`SEWN`), so
  the cost is carried for an opening that hardly opens. Closing it in Blender (one tube, the trim kept as a band) would remove
  that class. It would not by itself remove the pits above: they are not at the opening's edge. Luke's call (a model change).
- **28 Nov afternoon, fixed:** (1) the roll's last three keys were broken in the bake (the hips swung 103, 152, 83 degrees a
  key, the right arm 106 to 169): every character's clips are now cleaned at load (`AaaClips._despike`: a stretch of keys over
  70 degrees a key whose neighbours are within 45 is laid on the turn between them; a broken tail is held at its last good key).
  Roll: head 3,518 -> 490 m/s2, right hand 4,119 -> 709, orb 13,036 -> 1,656; nova orb 4,097 -> 2,016; the death's foot spike
  (22,148 rad/s2) is unchanged and not seen in its strip. (2) The lantern's body is a collider for the skirt (RobeSim): in a
  walk into a run it stays outside in all 12 frames. (3) The cloak and sleeve chains a little freer and the chains' wind cap
  1.5 -> 2.2: in a standing gale the change is small (the mantle is a short shoulder cape); a sprint still keeps the legs covered.
  Quick tier, enemies_r34 and boss tests pass.
- **Invisible triangles on the landmarks (29 Nov; Luke: "go through stills of all the landmarks to ensure no invis triangles").**
  Tool: `zz/free_shots.tscn -- --backface-audit --landmarks` (zz/backface_audit.gd): 62 views round the twelve named landmarks
  (the six Wardens' towers and the three Titan Gates each their own stand), the flora hidden, every single-sided opaque mesh
  drawn grey with a second pass that paints its BACK faces magenta only where no front face stands nearer (pushed 0.3 % back, so
  a two-sided banner's twin hides them), the mesh's id in the magenta (<out>/backface_ids.txt maps it). A first version without
  the depth test flagged every two-sided banner (coplanar twins): those were false. Found and fixed (seen in shaded stills,
  `--no-flora`): the SKY CHAIN's anchor (its bay rock and lodge are height-field panels authored to be seen from the deck; from
  the north and east the capstan showed straight through a wall of stone: 127,000 magenta px) now draws both sides; the STAR
  CRATER's crystals (open facet seams, the far meshes' folded LODs: ~6,500 px) cull nothing; the SLEEPER's body and the HOLLOW
  KING's bark (a few open seams and folded branch tips) draw both sides (the King's own bark copy). After: landmark back faces
  fell from ~140,000 px to ~2,000 over the 62 views, scattered single slivers (the Ossuary's slate, folk, beam ends).
  NOT fixed: the TERRAIN shows ~40,000 px of back faces as thin strips along ridges and site edges (TerrainTile_* near and
  _far): in the shaded stills the ground behind them draws and nothing is missing, so they are folded or overlapping strips,
  not holes; not looked into. Landmark models: falling_mountain.glb (+ _far), moonbridge.glb (+ _far, + moonbridge_ring.glb)
  exist now (checked 30 Nov, art/models/landmarks/); hermit_camp.glb too (built 30 Nov afternoon, tools/blender/landmark_hermit_camp.py). The DROWNED TOWER has one since 29 Nov (tools/blender/landmark_drowned_tower.py:
  drowned_tower.glb + _far + drowned_causeway.glb; the island, a leaning tower with a 212-tread stair, the room, the roof, the causeway).
- **Things that did not reach the ground (29 Nov; Luke: "look at the bottom of the crystals and the bottom of the structure of the
  chain going into the sky, do they plant into the ground properly? ... make sure theres no transparency below. Check also for
  other buildings").** Tool: `zz/free_shots.tscn -- --ground-audit` (zz/ground_audit.gd -> <out>/ground_audit.txt): every static
  mesh's foot (its vertices within 0.35 m of its lowest point) against RealmLand.height_at, air over 0.12 m listed; and
  `--ground-grid=name:x0:z0:x1:z1:step` writes the land's height on a grid. Noisy by nature: 868 of 3,102 meshes flagged on the
  first pass, most of them rightly over the land (bridges and spans, things on tables and shelves, iron on walls, stepping stones on
  their pillars, enemies' gear); only stills decide. Its first version skipped every node with "Sky" in its path, the Sky Chain
  included (now whole names). Found and fixed, seen in stills (`--no-flora`):
  (1) THE SKY CHAIN'S ANCHOR was modelled in world coordinates against a hill probed when it was built (ground rising 0 -> 12 m
  north). That hill is gone: the land under the site is a flat pond, -0.4..-1.4. The west and east cheeks stood on the old hill
  line, 1-10 m over the pond; under the court there was an open hollow, seen straight through from the north and the east (the
  bay's back was a single 14 m sheet of hewn stone with nothing behind it); and the stair's four foot treads ended 2.4 m over the
  pond, so it could not be climbed from the ground. Now every wall's foot stands 0.6-0.8 m into today's land (a LAND table from
  --ground-grid in wonder_sky_chain.py; the stair keeps its old plan, so the door, the treads and sky_chain_chain.json do not move
  but for foot_steps 4 -> 16, solid treads down into the pond's floor); the stair's open west end is walled; the hewn face behind
  the capstan runs down to the ground (the court's north wall); and the bay is cut into a crag of the Realm's own sculpted cliff
  modules (sky_chain.gd _crag: RockKit.cliff, 11 faces stepped down north and east, 4 boulders, convex collision, LODs, the
  library's granite at 1.5x albedo to sit with the bastion's stone; site "sky_chain_rock" keeps the scatter out; the clearance
  check boxes it and found nothing in the way). A first crag modelled as one fused mass (rift_lib.rock_mass, 900 triangles after
  the 10x cut) was planted but read as crumpled foil (Luke: not correct looking); at root -4 its rolled slabs had also lifted
  1,240 m2 of underside 1-2 m off the land, which the audit cannot see (it only tests the band near a mesh's lowest point).
  In play the forest stands round the crag and hides most of it below the court.
  (2) THE STAR CRATER'S GLASS: the skirt lay 0.12 m over the salt and its ragged edge was cut anywhere from r 14 to 26, so where
  the cut came in close the rim stood as a see-through lip up to 1.6 m over the ground, the salt and the crystals' feet showing
  under it. The skirt now goes 0.4 m under the ground by r ~21 and the edge is cut at r 22.6-23.6. The crystals themselves were
  planted already: the great shards 3.2 m into the glass, the rays 0.4 m into the salt, every ridge plate 1.2-4 m under it.
  (3) THE DROWNED TOWER (new): the flag path ran on 2 m over the island's falling rock; it is three flags on the top and 13 steps
  cut down the south face to the water, where the causeway now starts (13.5 m out, not 14.6 over open water); the causeway's
  pillars go to 7.2 m under the water (were 4).
  Looked at and left: the climb towers (their plinth runs down to the lowest ground), the cave mouths (rock arches over a stair
  trench), the Moonbridge's landing (a light card), the river bridges and the Chain Span (spans). NOT looked at in stills: the
  summit's ExtendedDais (48 m over RealmLand: a deck over the chasm on piers, summit_dress.gd, ground the summit's own).
  Tests: lint, the quick tier (32) and world_r30_test pass (once after the crag it ran out the runner's 300 s with its checks
  passed: its realm build takes 260-285 s here, close to that limit; the rerun passed). `placement_test` prints PLACEMENT TEST PASS and then the process
  aborts (EXIT_134) while the realm's nav mesh bakes on its thread (realm_nav.gd:140) as the test quits: the same with the old
  anchor model and with this round's scripts stashed, so not this change; HEAD itself not tried. Looked into later the same day
  (below, "the crash on quit"): one cause found, NOT fixed.
- **Water reflections (29 Nov; Luke: "are the water effects good?" ... "go ahead" ... "we want really vibrant water").** The water
  mirrored only an analytic sky (the engine's SSR skips blended surfaces): no tower, window, tree or wall showed in it. Now on Medium
  and High it mirrors the opaque scene by a screen-space march (realm_water_ssr.gdshader; Low draws the old shader and never reads the
  screen), tinted with each water's own colour so it stays vibrant; a thin contact line where things stand in still water; the Drowned
  Tower's painted window streak is Low-only. Seen on a bench (zz/water_ssr_probe.gd) and in stills of the lake, the fen and the river.
  OPEN: the cost on a GPU. On the cloud machine's software renderer the reflection about doubles the water's own cost (+58..89 % of a
  water-filled bench frame); on Luke's Mac it is unmeasured (docs/world_aaa/water.md has the perf_tour A/B command). Screen-space
  limits: only what is on screen reflects. At night most of what stands by the water is dark, so in play the change is quiet: dark
  shapes rippling in the colour, lit windows as broken strokes. Lint, the quick tier and world_weather_test pass (the latter failed once
  on "rain sounds on leaves" (rain_leaves 0.28) and passed on the rerun: a flaky audio check, not the water).
- **Six from the critique (29 Nov; Luke: "okay do all").**
  (1) THE CRASH ON QUIT (placement_test's EXIT_134, after PLACEMENT TEST PASS): a SIGSEGV on the main thread locking a mutex at
  an address 0x1c0 (a null object's member) during shutdown (gdb; the binary has no symbols, so no names). Waiting out the nav
  bake still crashed; quitting 150 s after the build did not, so something still in flight is torn down under it. One such:
  AudioPrefetch's threaded loads; `core/vfx/audio_prefetch.gd` now collects every load it asked for in `_exit_tree`, and the
  test then passed once under the runner and once under gdb. NOT FIXED: the two runs after it (runner and gdb, end of the day)
  crashed the same way. Other work in flight at a quit: threaded loads in music_bank, lantern_ward, boss_kit, grunt_model,
  enemy_body; WorkerThreadPool tasks in gloom_drone, score_stems, cue_bank, landmark_voices, interior_beds, bell_voice,
  disk_hygiene, lava_works, nav_assist, quest_trail (realm_nav's bake waits for its own on tree_exiting). Next: a Godot build
  with symbols, or quit with each of those held off in turn.
  (2) THE LAWNS' NEON LIME (realm_ground.gdshaderinc): the flat 1.65 saturation drove the lawns' blue under zero, (60, 113, 1) on
  screen at Reedholm. Now a vibrance: each colour takes the boost only while its weakest channel stays at 0.1 of its luminance.
  Same view before / after: the lawn's greens went from mean saturation 0.79 (77 % of them over 0.6, hue 102 deg) to 0.37 (0.1 %,
  hue 144); a floor of 0.2 rendered the same (0.35), so the floor is not what holds it: the lawn's own colour is near full
  saturation already and takes little or no boost. A greener lawn now is a palette change, not this knob. NOT done: the pale blue
  flecks in the lawns and the pale reed tufts (not identified).
  (3) THE SKY CHAIN'S STREAKS: the anchor's reduced mesh carried normals projected from the full one, 20.7 % of its corners more
  than 60 deg off their own faces; the triplanar stone stretched along them (the frieze, the stair). The reduce now shades this
  file by angle (tools/blender/reduce_lib.py NORMALS_BY_ANGLE, 40 deg): 0 % off, the streaks gone in the court still. The cheeks,
  the face behind the capstan and the ribs' blocks (the "stone" set) are drawn in the Realm's rock texture, not the abbey's coursed
  ashlar; the drum and its caps moved to the ashlar set so they stay coursed. Left: the bastion's walls are the abbey's ashlar
  (OssKit's stone, the Crossing's), small courses for a 17 m wall; they read as brickwork from the court.
  (4) RIVERS AT A DISTANCE AND THE FALLS (realm_water.gdshaderinc, fall_water.gd): a river glows a little along its flow streaks
  (0.04 + 0.08 of its colour; 0.016 + 0.035 first showed nothing; this value NOT yet seen in a still); each fall's stage has a
  second, faster veil 0.3-0.65 m off its curtain. The FALLING MOUNTAIN's curtains were hidden: the land's ridge stood 25-40 m high
  16-20 m behind the pool, in front of where the cliff should be, and only the foot's splash showed (stills). The ridge now starts
  34 m back (landmark_sites.gd CLIFF_END_BACK, was 20), under the model: both stages show full height against the cliff (stills
  fm_front, fm_path, fm_close).
  (5) THE TWO UNMODELLED LANDMARKS. The MOONBRIDGE (tools/blender/landmark_moonbridge.py): a natural arch on the downs' crest, a broad
  west pier with a flat top under a crag, a slender east leg, a humped crest walk with the chest's hollow and the tablet's block,
  the beam's tunnel; five flights of 20 climb ROUND the pier on ledges of rock with a low kerb, each on its own face; the ring of
  nine stones (one carved) on a paved disc. A first build cut a switchback into the pier: the channels and lips broke the reduced
  rock into shards (studio shots, `zz/asset_shot.tscn -- --what=lm_moonbridge`). THE FALLING MOUNTAIN's cliff
  (tools/blender/landmark_falling_mountain.py): the lower wall leaning 18 deg behind the lower fall, the shelf at 23 with a grotto
  behind the upper fall's foot (the walk behind the water), the upper wall leaning 11 deg to a V cleft at the lip (45) and
  shoulders to 62; four terraces of rock east of the water with a flight along each riser (the path up from the pool's east bank);
  a flight west along the upper wall, a stair cut into the rock and a passage to the lookout cave (floor 33) beside the upper fall;
  glowing moss on the terraces and the shelf. Both drawn with RockKit's triplanar rock (granite lifted 2x for the arch: at 1.3x it
  read black on the moonlit downs, 3-8 of 255 against the land's 14-44; mossy lifted 1.25x for the cliff), shaded by angle, 10x
  reduced (3,367 and 5,352 triangles), collision for every walk. The cave's shrine, chest and candle moved to the cave as built
  (falling_mountain.gd CAVE_*); the hermit camp model is still not authored.
  (6) THE TERRAIN'S MAGENTA STRIPS (the invisible-triangle tour, above): they are the land's near/far pairing. The same three
  stands again with `--no-far-land` (every tile full detail at every distance, no _far twins, no cross-fade; terrain_tiles.gd):
  terrain back-face pixels moonbridge_130 11,444 -> 0, drowned_tower_040 13,985 -> 0, chain_span_220 4,934 -> 0 (per mesh, from
  the audit's id colours; the earlier stills were a full build, these land + wonders only). The audit's back pass hides behind
  any twin face, so these are pixels where neither the near tile nor its far twin drew a front face: the band where one hands over
  to the other (and the far tile's coarser surface under the near one). NOT checked: whether a player sees it (the shaded stills of
  those views showed ground there; a dithered speck band at the hand-over distance is what it would be). Next: the same view
  shaded, far land on and off, differenced.
  Tests: lint and the quick tier (32) pass; world_r30_test passes (285 s); placement_test prints PLACEMENT TEST PASS, then aborts
  on quit as in (1). Not run: the full suite.
  Also seen, not looked into: a rainbow band across the downs' ground north of the Moonbridge (mb_north, purple to cyan to green
  to orange, straight-edged, on the land); nothing in the code is a rainbow (grep): perhaps the aurora in the land's sky
  reflection.
- **The air, the windows, the leaves and the shade between things (29 Nov; Luke: "fix all except 3 ... polish all the systems
  around this topic ... critique them if things are not fully connected").** Done and seen:
  (1) THE AIR ANSWERS THE BODY (`core/weather/air_push.gd`): ReactiveWorld feeds the wanderer's (or his horse's) place and velocity
  every frame; Vfx.ring (radius >= 1.2 m), Vfx.scorch and a big Vfx.impact throw a blast. Shader globals air_body / air_vel /
  air_blast / air_blast_k. The air pass (weather_air.gdshader) looks each drop layer up where its drops came from, thins them in
  the body and a blast's heart; rain and hail swerve a quarter as far as flakes, ash and embers (push_k). The near GPU pools
  carry render layer 16 and two GPUParticlesAttractorSphere3D (body: -6 - 2.2 x speed; blast: -60 x strength) push them. Seen in
  zz/atmos_studio `--body=6` (frozen air, without / with / 0.15 s after a 3 m blast): flakes clear off the body and are thrown by
  the blast; a first try bent the rain into arcs over his head (now a capsule, rain at 0.25). Spell, fire and ward particles
  are NOT on layer 16 on purpose (the body attractor sits on the wanderer: his own charge swirl would be blown off him).
  (2) WINDOW LIGHT (`core/world/pane_glow.gd`, LightDirector part 7): the nearest lit window shafts (budget-kept, 26 m) each get a
  pooled AreaLight3D in the pane, facing out level, 0 / 2 / 4 by tier. At Hearthward 4 found (WindowTrail_118/148, UpperTrail_136,
  DoorTrail; `--pane-log`); A/B `--no-panes`: the ground and a figure under the windows +3..6 of 255 at gain 1.6, so 3.0 now.
  (3) LEAVES ON A CALM NIGHT: a fifth near pool, `leaf`, profile leaf_fall (tumbling cards from canopy height, ten-second fall),
  its amount from WxState.forest (NightAir's tree count, now published), fewer in snow, none in a gale (the flake pool's debris
  then). Seen in zz/atmos_studio `--forest=1`. Rain, snow and hail are thinned 45 % under a full wood (CANOPY_SHELTER).
  (4) CALM AO (`core/world/calm_ao.gd`, LightDirector part 8): SSAO + SSIL eased in on High while Stamina.in_fight() is false,
  out in a fight. A/B `--no-calm-ao`: the eaves, sills and log joints darken. Its cost on Luke's PC is not measured.
  (5) Connections fixed: weather_fx's stand-in key light and NightAir's sky light BOTH lit a fire sky, aurora, blood moon (the
  contract's `lit_by_director` was never set, so the stand-in never stood down): `WxState.key_by_air` now. The dead bark (snags,
  fallen logs, stumps) at 0.65 of its colour: it was three times the oak's albedo and the palest thing in the wood (log 80 -> 57
  blue, stump 100 -> 65). The ground's lamp gain 4.8 -> 2.8 now the ground is 2.35x brighter (the lawns under lamps went lime).
  NOT connected still: WxState `local_lights` and the lightning flash are drawn by weather_fx's two fallback omnis and the bolts'
  own lights, outside the LightDirector's budget (`lit_by_director` stays false); moths, fireflies and glimmers (MultiMesh) and
  fire embers ignore the air push; the grass is parted by two inputs (player.gd push_pos and the trample field); pale blue
  flecks on the lawns at Hearthward (flat litter or stones catching the sky) stand out more now the turf is brighter: not looked
  at yet.
- **The night's plants and ground, 28 Nov evening.** Fixed and seen in stills: the fen's glowing blossoms burned to white
  blobs (flora_leaf glow_k 2.2 -> 0.7); the dead willows' hanging moss drew as pale flat panels from ~25 m (its thin strands'
  mips filled solid by mip_boost: a fifth of the boost there, ragged ends, 0.62 of the colour). The ground brightened to match
  the plants (Luke: "make the textures brighter so they match flora, and grass a little more"): realm_ground brightness
  0.68 -> 1.6, normal 1.0 -> 1.2, cavity 0.4 -> 0.5; the undergrowth 0.42 -> 0.48. Hearthward by night: path (17,20,29) ->
  (30,30,26), plants (28,41,42) -> (35,47,41). NOT fixed: the fen's water tufts read pale grey (about twice the water's
  brightness). An unlit still shows their albedo is pale straw (~0.1); the albedo cap, the weather cover and the light through
  the blades were each tried and none moved them (p95 61 -> 61 -> 61). Also seen, not touched: the wood's fallen logs and
  stumps are the palest things in their stills; the bracken is a strong orange.
- **The animation, measured** (`zz/wanderer_clips_review`, headless, 60 Hz, 62 segments): planted feet slip at most 0.032 m/s
  (`stop_2`); the walk's worst angular acceleration is 313 rad/s2. Three segments stand far out and have not been looked at in
  frames: `roll` (head 3,518 m/s2, right hand 4,119, the orb 13,036: at 60 Hz that is a jump of the order of a metre in one
  frame), `death` (left foot 22,148 rad/s2), `cast_nova` (orb 4,097 m/s2).
- The review's stretch measure reports single edges at +1,100 to +1,700 % for a frame (`walk_start` t = 0.50, `stand_fog` t = 0):
  not looked into (one degenerate edge or a real spike).

The map audit probe (`zz/map_audit_probe`, the r39 baseline: 176 blocked way samples, 10 wet, 28 lights in the air) run again on this
branch: 128 blocked, 4 wet, 28 lights, 0 holes. The blocked samples are gates, a statue's head and town bodies over the way (the
probe counts anything solid above it) and the oak's mound above; none is new ground in the way.

Seen in the first stills of a wood (Thornwood, High, lavapipe at 1600 x 900) and left alone: the moon's soft shadow is filtered at
"very low" (`MOON_FILTER`, Luke's 1 to 2.6 ms saving), so its wide penumbra is dithered, and the grade's sharpen (1.85 with
anti-aliasing off) makes the dither plain on near ferns; this is the likeliest thing a player would call holes in foliage up close.
Cards inside 1.1 m of the camera (2.75 m overhead) also dither out by design. The rust bracken (palette 1.5, 0.84, 0.46) reads as
embers under a moonlit clearing: its peak is 244 of 255 in red, the same luminance as the green fern beside it (the palette is
luminance-matched), so it is a colour choice, not a lighting fault.

- **The 30 Nov audit: thirteen auditors, then a fixer per area** (Luke, 29 Nov: "every stone must be unturned", then
  "implement all when critique comes back, we are trying to make the game triple a"). The reports and the fix logs are kept in
  `docs/audit_30nov/` (01-13 the critiques, `fix_*.md` what was done, with "Not done" and the reason for each). Commits
  1dd9277..fd843b4, one per area. Checked here, headless: every script compiles (`tools/parse_all.gd`, 1,253), the quick tier
  is green (36), all 140 shaders compile on Vulkan (`zz/shader_check`, llvmpipe) and both water shaders. Not seen in the game
  yet: none of it. The world tests and the stills come next.
  - Changes Luke will notice: the camera sits closer (spring 4.4 -> 3.7 m, fov 58 -> 54, 0.12 m to the right); every
    conversation is framed and 18 cutscenes play (a Cinematics setting turns them off); quests open one from another, one per
    giver at a time; five acts, one boss each; the Anchoress can die; a pause menu, Brightness and Text Scale; new weather
    beds and close thunder; the Moonbridge and the Falling Mountain re-sculpted; the old Ascension terrain is hidden under the
    Realm (main.tscn, a text edit, no rebake).
  - The crash on quit: `core/util/task_ledger.gd` now tracks threaded work and the quit drains it (PERF-1). NOT confirmed:
    it needs `zz/placement_test` six times clean.
  - Luke's calls, left as they were: the default anti-aliasing (Off); QUICK_SCALES' 1.0 "native" against the 960 cap (LL-16);
    `thread_model=2` (+12-20 % fps against a teardown risk, PERF-2); MAP-5 a per-region budget (it reverses the 15 and 24 Nov
    density asks); MAP-8 the Charnel Abbey's light (dark lancets or an open nave, against the 21 Nov redesign); MAP-10 the moor;
    the tuft palettes; EN-16 camp density (the 40 % cut of 22 Nov stays); a seen wolf for the howl (no new ground beasts);
    ART-5 one tile course height for every masonry kit; the Pit Hall's squint (about an hour of Blender when wanted).
  - Cannot be done here: new animation clips (the watch's swordplay, drinkers, a pilgrim's walk-off use existing clips and
    posed code); recorded voices; anything that needs a windowed run to judge (LL-26 terrain geomorph, the flora dithers, the
    Great Elk and the white hart built blind in `zz/beast_studio`).

- **The 30 Nov audit, round 2** (afternoon): five sweeps read the 179 code files no auditor had opened (realm builders,
  lore, wonders, encounters, secrets, night life, util), four fixers took round 1's leftovers (UI and input, town life,
  rendering, quest shapes) and a patcher applied what each asked of the others. Logs: `docs/audit_30nov/fix2_*.md`.
  Merged as 0b28d46 (+6b83baf). Checked headless: parse_all 1,252 clean, quick tier 37 pass (the new `quest_migrate_test`
  in it), 140 shaders and `world/post/grade_hdr.glsl` compile. Not seen in the game: none of it.
  - Changes Luke will notice: a fire's second action (hold the key 0.5 s: make camp; one prompt instead of two); photo mode
    on a pad; the shop asks once more on a key or pad buy; the Journal's Map tab is gone (relic lore is tab 4); the ten long
    regional tasks and seven favours each have their own steps and the four door payoffs are part of their doors (an old save
    migrates; a door re-opened by it pays its joined reward once more, at most 44 ash and three items); the watch fences, two
    drinkers stand at the Keg's bar when it is busy, the found pilgrim walks to a haven; breath in the cold, eave drips after
    rain; Hearthward's five modelled cottages build in full for the first time (window light, smoke, steps, the far model);
    the ferryman's lamp stands again; market cloths lit from above; the coffin stones' collision at the model's height.
  - The land moves: realm_landscape, terrain_benches and siege_flags asked world points of pre-spread masks, so the towns
    and sites (Lastlight, Fallowmere, the crater, the Nave, the Well, Stillwater, Saltmarket and more) took up to +-6 m of
    open-country swell and the White Pans were terraced; now in the world frame (MARCH_BOUNDS too). The March Wall's fallen
    stretch, Saltmarket's salt yard and the Brine Road's kerbs moved to where they belong. Every cache rebuilds once.
  - New and off until seen: the grade before the tonemap (VIS-1, `rendering/grade_pre_tonemap` in project.godot's
    `[umbral]`, or `-- --grade-hdr`). New and on: far ground shadows past the shadow map (VIS-4, `far_shadow.gd`), terrain
    geomorph (LL-26: no more tile pop or dither band), the flora dither moving with TAA (LL-52). Each needs a windowed look:
    the L3 log's "What to look at".
  - Found by tests and still open: `floor_water_test` (new) finds 14 floors under the drawn water (the Siege Lines' trebuchet
    1.3 m, the boat-house 4.8 m, cave_0 10.4 m, two braziers, the mere chapel, the Nave, the bell-fall, three wayside pieces,
    two plinths); `flora_r34_test`: 13 plants other than reeds below the water line; `grounded_test`: one pine (x2.74) over a
    5.6 m drop at (141, 66, -246) in the Crowns. These were on round 1's state; the world run on round 2 is under way.
  - Luke's calls added: `gothic.gd` is never called (delete?); the face and hand rig never runs (it needs face models);
    the pens' sheep and geese are boxes (a model, or the no-new-beasts rule); five west-reach places have loot but no chest;
    Lisle's region (barrows or the fen descent); char round the Ossuary pit; `lamp_pane.glb` would hang a frame inside the
    lamps' cages; the Grandmother Oak's knoll sits 27.6 m south of the tree (not moved).
  - Not done: a reason to exist for the 64 tasks of three steps or fewer; tree crowns in the far shadow mask; clips for the
    watch's cuts, a hit and a fall (Blender).

## 13. The order to do it in

1. Look at the branch on the Mac: the two Ossuary stills, a hitch log, a wood with the long shadow reach. Merge what holds.
2. Get CI green and keep it green; nothing goes to master past a red run.
3. Stop adding. Decide D2 and P5. Cut what Pillar 4 would cut, or rewrite the pillars to say what the game is.
4. One process for the world tests (T3).
5. One place as a scene, on the Mac, as a trial (A2).
6. Then the long work: the two clocks (D1), the flags (S1), the statics (A3), the typing (A4).
