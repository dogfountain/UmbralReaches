# Resume on the Mac (30 Nov 2026, evening)

> **A record of that evening, not today's state.** `harden/27-nov` (PR 1) was merged into master on 3 Dec and the branch is gone. The world
> failures below are rows W1 onward of `docs/PROBLEMS.md` section 0; what is open now is that file's sections 0 and 0b; **to resume the 9-10 Dec overnight run start at `docs/PROBLEMS.md` 0b.6** (its index of what was fixed, every open item, and where the backups are).

Branch `harden/27-nov` (draft PR #1 on dogfountain/UmbralReaches). Everything from the cloud session is pushed. The
`fix/round2` branch is merged into it and can be deleted.

```
git fetch origin && git checkout harden/27-nov && git pull
git lfs pull                                   # the new models and textures are in LFS
```

Then open the project in Godot 4.7.2 once, so it imports the new files: the GLBs, the `.glsl` compute shader and the
new scripts' UIDs. About 100 "Unrecognized UID" lines on the first import are expected. They are the UIDs of 104 PNGs
that were deleted as duplicates, and nothing refers to them any more.

## What happened on 30 Nov

The full audit, then implementing all of it:
- **Round 1:** thirteen auditors (story, camera, NPCs, wanderer, enemies, world, assets, visuals, weather/audio, UI,
  systems, tour, perf), then a fixer for each area.
- **Round 2:** five sweeps read the 179 code files no auditor had opened. Four fixers took round 1's leftovers (UI,
  town life, rendering, quest shapes), and a patcher applied what each fixer asked of the others.

Where it is all recorded:
- `docs/audit_30nov/`: the 13 critiques (`01_*.md` .. `13_*.md`) and every fix log (`fix_*.md` for round 1,
  `fix2_*.md` for round 2). Each log has "Not done" with the reason, "Tests to run" and "What to look at in the game".
- `docs/PROBLEMS.md`, end of section 12: two entries ("The 30 Nov audit" and "round 2"). They list what you will notice,
  your open calls, and what can't be done without you (animation clips, recordings, windowed looks).

Checked headless in the cloud:
- every script compiles (`tools/parse_all.gd`, 1,252 scripts)
- the quick tier: 37 pass
- 140 shaders compile, and so does `world/post/grade_hdr.glsl`

None of it has been seen in a window yet.

## The world tests on the merged branch (cloud run, 30 Nov 19:00-21:00)

The full world run (68 tests) stopped at 59 when the cloud session ended: 43 passed, 16 failed. Never run: arena_gate, boss,
camp_tables, char_screen, combat_qa, combat_r31, combat_r33, critD_sound, crypt_r34. The failures, with the lead for each:

| Test | What failed | Lead |
|---|---|---|
| village_test, towns_test | Villagers can't reach stops (Hild's forge front, Fennick's and Bet's reed garden, Vell's inn), and 39 samples put a villager inside a wall or prop | Round 2 made the settlement fences one solid run (`core/world/realm/settlement_yards_more.gd` `_fence`, the `LK.col_box(... Vector3(6.12, 1.1, 0.14) ...)` line). Villagers walk through those runs. Put back the old solids: in a `for i in 7` loop, `if (v == 0 and i % 3 == 0) or (v == 2 and i == 0):` `LK.col_box(k.kit, o + b * Vector3(-3.0 + float(i), 0.55, 0.0), Vector3(0.12, 1.1, 0.12), b)`. Or give each run a gate where a walk crosses it. |
| enemies_r33_test | "It gets home and keeps its wounds (r35: no heal)": hp 1.0/6, 21.9 m from home (the rare-pay check now passes) | Not traced; start in fix_05_enemies.md (leash and return). |
| floor_water_test, flora_r34_test | The same as on round 1's state (below) | |
| world_weather_test | EXIT_1 | It ran first, on a cold cache: the world took 348 s to build, and the test's own watchdog is 300 s. Rerun it alone. |
| wayside_test | A writing's sense point is inside something: `wy_rd_grave` at (-373.9, 1.8, 116.0) | Round 2 moved wayside writings to a clear spot among the wayside's own pieces, but not clear of other colliders (the Siege Lines are near). |
| spawns_test | The ambush `necropolis_way` at (-17.5, -0.6, 144.3) is inside a prop ("Body") | A piece moved there in round 2. |
| secrets_test | The shortcut walk rift rim -> crest -> stair -> threshold fails, and rewards are 62 ash and 6 fragments | The walk: the ground changed (round 2's landscape masks are now in the world frame). The rewards: round 1's economy halves chest ash (`ItemDB.ASH_SCALE`), so the test's figure may be the old one. Check before changing either. |
| skill_test | "It drags a foe toward its heart (4.2 -> 10.0 m)", and "what it held was burned and hurt by the collapse" | A spell's pull and collapse, after the wanderer fixer's spell changes (fix_04_wanderer.md: WAN-3/4). |
| quests_r38_test | salt_barrel and plinth_lamp are "not possible at a walk" (164 s needed of 200; 110 of 135). Lamp `sg_gate_w` missing. `pans_pan` not offered, so Nella has no mark | The Saltmarket yard and the Brine Road kerbs moved (round 2, S2), and the gradual unlock (round 1, story) may now hold pans_pan back. |
| raids_r34_test | henge: Thornstorm is a cast that cannot be broken | The enemies fixer's cast changes (fix_05_enemies.md). |
| placement_test | "new skip lamps/sg_gate_w" (Saltmarket's west gate lamp is no longer placed; quests_r38 misses it too) | Saltmarket and the Brine Road moved in round 2 (S2). The quit did NOT crash in this run (one clean quit). |
| quest_test | the_latch has no giver who starts or finishes it; "Hild visits Grisel's cart and they talk (act hammer)" | Not traced. the_latch: start in the story and quest-shape logs (fix_01, fix2_l4). Hild: the fences block her forge walk in village_test, so fix those first and rerun. |
| grounded_test | A pine over a 3.0 m drop at (141, 66, -246) in the Crowns (5.6 m before round 2) | Not traced. A x2.96 pine has a wide root flare and the test samples its whole base; look at the flora placer's slope check for tall trees. |
| layout_r34_test | Slot sorrow `poi_wet` at (-312, -76.5) is on site `river_cross_4`; "a crest on the March Wall's line (x -232: 2.5 m)" | Round 2's ground in the world frame (realm_landscape) and the nav-seam and wall numbers (realm_wayside, S2 and the patcher). |

Earlier runs on round 1's state also failed these. They were not yet re-run on the merged branch:
- **floor_water_test** (new): 14 floors under the drawn water. The worst are the Siege Lines' trebuchet (1.3 m), the boat-house (4.8 m) and cave_0 (10.4 m). The full list is in PROBLEMS.md.
- **flora_r34_test**: 13 plants other than reeds below the water line.
- **grounded_test**: one pine (scale 2.74) over a 5.6 m drop at (141, 66, -246) in the Crowns.
- **enemies_r33_test**: a rare paid 16 ash where the test wanted 20. The test now checks the new economy's scale (fixed).
- **life_test** and **loot_r33_test**: fixed.

## Running the tests on the Mac

`./ur` is the front door (`./ur import`, `./ur quick`, `./ur test village towns`, `./ur lint`). By hand:

```
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
tools/run_tests.sh --quick                     # ~5 min, 37 tests
tools/run_tests.sh village towns               # named world tests (each builds the Realm; the first run fills the cache)
JOBS=1 tools/run_tests.sh                      # everything (~2.5 h with JOBS=1)
$GODOT --headless --path . --script res://tools/parse_all.gd    # compile every script
$GODOT --path . res://zz/shader_check.tscn     # every shader (needs a window)
bash tools/lint.sh
```

## Next, in order

1. **Fences:** put the old fence solids back (above), then run `village towns`.
2. **World test failures:** rerun `world_weather`, then work the rest of the table. Check each against its fixer's log before changing a test's numbers.
3. **floor_water_test's 14 floors:** move or raise each one. The test prints the name and depth.
4. **The quit crash:** run `zz/placement_test` six times. The task ledger (`core/util/task_ledger.gd`) is the fix candidate; the crash is not confirmed gone until all six runs are clean.
5. **Look at it in a window.** Each fix log's "What to look at in the game" says where. The ones that matter most:
   - **Far land:** pan at 100-200 m from the downs' scarp, near (60, 357). There should be no strip and no pop.
   - **Far shadows:** look over the land at 60-300 m on a clear night. Ridges and woods should cast shade.
   - **The grade before the tonemap:** it is OFF by default. Try it with `-- --grade-hdr`, or set `rendering/grade_pre_tonemap=true` under `[umbral]` in project.godot.
   - **The camera:** it now sits closer (spring 3.7 m, fov 54).
   - **Conversations and cutscenes:** all 66 conversations are now framed, and there are 18 cutscenes.
   - **Hearthward's cottages:** their full build now runs for the first time.
   - **The Moonbridge and the Falling Mountain:** both re-sculpted.
   - **Towns:** their ground changed (round 2).
6. **Your calls** (PROBLEMS.md lists them):
   - default AA
   - QUICK_SCALES against the 960 cap
   - thread_model=2
   - MAP-5, MAP-8, MAP-10
   - ART-5's tile course height
   - the Pit Hall squint
   - delete `gothic.gd`?
   - the face rig
   - the boxy sheep and geese
   - five west-reach places with loot but no chest
   - Lisle's region
   - the Grandmother Oak's knoll

## Rules (unchanged)

- `[skip ci]` in the head commit until 1 Dec.
- Commits come only from you: no Co-Authored-By or "Generated with" lines.
- `docs/PROBLEMS.md` is the one list.
- `.claude/skills/umbral-donts` still binds:
  - glow 0.62, bloom 0.06, HDR threshold 1.15, glow levels 0/1
  - internal height cap 960, far DoF off, lantern shadows off
  - never rewrite the wanderer or the Shade
  - no new ground beasts
  - never headless-rebake main.tscn
