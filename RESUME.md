# Resume (Luke away on holiday, 27 Nov 2026)

## The full audit, then implement all of it (Luke, 29 Nov, late)

Luke: critique every inch of the game line by line, then implement ALL of it without asking first: the goal is AAA. If tokens
run out, resume when they come back (check-ins are scheduled into the cloud session).
- Thirteen auditors (01 story/quests incl. gradual quest unlocking and quests fitting the world, 02 camera/cutscenes incl. the
  NPC conversation camera, 03 NPCs/wildlife, 04 wanderer/spells, 05 enemies/bosses, 06 world/map incl. the water over a step on
  the Bone Abbot's stair, 07 assets/landmarks, 08 visuals, 09 weather/audio, 10 HUD/settings, 11 systems/loop, 12 in-game
  tour stills, 13 perf/stability) write `/tmp/audit/NN_*.md`; copies in `/home/claude/audit_reports/` (cloud workspace). Each
  report has a coverage table: files no one read in full get a sweep auditor.
- Then: verify each finding in code, merge into one ordered list in `docs/PROBLEMS.md`, fix in batches (quick tests + stills
  each), local commits with `[skip ci]` (until 1 Dec), push when Luke says. Progress is logged under "Audit fixes" below.

### Audit fixes (progress)

- 30 Nov 03:00: the 5-hour usage limit stopped every auditor at ~00:50; resumed at 03:00. Finished audits: 01 story,
  02 camera, 03 NPCs, 04 wanderer, 05 enemies, 11 systems. Fixers started (no Godot runs; gdparse for syntax; each owns
  files and logs to /home/claude/audit_reports/fix_NN_*.md): 05 enemies, 01 story (incl. five acts, one per boss, and
  gradual quest unlock trees), 11 systems/economy, 02 camera (all 66 conversations framed, cutscenes built), 04 wanderer,
  03 NPCs. Agent ids for resuming: /home/claude/audit_reports/agents.txt.
- 30 Nov 08:03: second usage-limit stop (~05:00-08:00); resumed all. All twelve code audits are in; the tour (12) is
  still running. Fixers now: 01 story, 02 camera, 03 NPCs, 04 wanderer, 05 enemies, 06 world, 07 assets, 08 visuals,
  09 weather/audio, 10 UI, 11 systems, 13 perf.
- 30 Nov 13:08 (Luke): ALL IMPLEMENTERS AT MEDIUM EFFORT from now on (Agent tool `effort: "medium"`); the world, visuals and
  assets fixers were stopped and relaunched at medium, continuing from their logs. Finished fixers: 01 story, 02 camera,
  03 NPCs, 04 wanderer, 05 enemies, 09 weather/audio, 10 UI, 11 systems, 13 perf. The tour auditor (12) still runs.
- Integration still to do: when fixers finish, read their logs, pass "Needs from others" between them, wire cutscene
  triggers, run lint + the quick tier + the tests each log lists, stills of what each log says to look at, commit per area
  ([skip ci]), log in docs/PROBLEMS.md. Then sweep auditors for files no coverage table read in full.

Hand this file to a fresh Claude Code session opened in `~/Developer/UmbralReaches`. Read `AGENTS.md` first (every house rule;
commits only under Luke's identity, never a `Co-Authored-By` or "Generated with" line; use `tools/code_graph.py` before edits).

## Where things stand

- **We work on the Godot game now** (Luke, 27 Nov), not the Unity port. The Unity port is frozen: everything merged into
  `main` of `dogfountain/UmbralReachesUnity` (head `73cec59`, the only branch; unfinished work-in-progress included, not
  rebuilt or tested after that last merge). Its local checkout is `~/Developer/UmbralReachesUnity` on `main`.
- **Godot `master`** is at `e5c7a691` plus this commit (this file, the model check tools and report, three `.uid` files).
- **Blender 4.5.17 LTS** is installed at `/Applications/Blender.app` (official, notarised; the pipeline needs 4.4+).
- `/Applications/Umbral Reaches.app` (this game's export) has the **Metal Performance HUD** on (`MTL_HUD_ENABLED=1` in its
  Info.plist `LSEnvironment`, re-signed ad hoc). The original Info.plist is at `~/Developer/.umbral-godot-Info.plist.bak`.
  A fresh export into /Applications drops it; add it back the same way.

## Problems

Every open problem, what was found and what was changed is in `docs/PROBLEMS.md` (the one list; section 1 is what Luke sees,
section 12 what the `harden/27-nov` branch changed, section 13 the order). Nothing on that branch has been seen in the running game.

## How to continue

Run the diagnosis again: one investigator per problem, each reproducing it in the real game (windowed, `HOME=$(mktemp -d)`,
a timeout, one Godot instance each), then a skeptic who tries to refute the cause, before any fix. Look at every still yourself.
Then fix, check in the game with stills and the hitch log, run `tools/run_tests.sh --quick` (and the full `tools/run_tests.sh`
before merging), commit and push.

## Standing rules from Luke (this session)

- **Keep at least 10 GB of RAM available** at all times; watch it during heavy runs (Godot, Blender, several agents).
- At most 3 agents at once; Sonnet by default; Opus has done badly on animation.
- Before describing any behaviour Luke asks for, find it in this game first; port or fix what is there, don't invent.
- "Show me the game" means stills from the real running game, not an editor shortcut.
- Commit and push every finished piece; keep the Mac clean (no stray builds, captures or caches outside ignored folders).
