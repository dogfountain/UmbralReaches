# Resume (Luke away on holiday, 27 Nov 2026)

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
