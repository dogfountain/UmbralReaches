#!/usr/bin/env bash
# The one front door to the project's tools: ./ur <command> [args]. Each command is the script it names; nothing is copied here.
#   ./ur import            import after a fresh checkout
#   ./ur quick             the world-free test tier (every change)
#   ./ur test [names...]   every test, or the named ones (before a merge)
#   ./ur lint [--update]   the ratchet lint
#   ./ur graph <args>      tools/code_graph.py (impact, who, signal, group, find ...)
#   ./ur play [args]       run the game (args after -- go to the game)
#   ./ur pack <app>        pack the Mac app
#   ./ur tools             every other script in tools/, with what it does
#   ./ur <script> [args]   any tools/<script>.sh by its name (capture: run_capture, play_capture, trailer, map_audit ...)
set -eu
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
GODOT="${GODOT:-$(command -v godot || echo /opt/homebrew/bin/godot)}"
cmd="${1:-help}"; [ "$#" -gt 0 ] && shift
case "$cmd" in
	import) exec "$GODOT" --headless --path . --import --quit ;;
	quick)  exec tools/run_tests.sh --quick "$@" ;;
	test)   exec tools/run_tests.sh "$@" ;;
	lint)   exec tools/lint.sh "$@" ;;
	graph)  exec tools/code_graph.py "$@" ;;
	play)   exec "$GODOT" --path . "$@" ;;
	pack)   exec tools/pack_mac.sh "$@" ;;
	tools)  for s in tools/*.sh; do printf '%-22s %s\n' "$(basename "$s" .sh)" "$(sed -n 2p "$s" | sed 's/^# *//')"; done ;;
	help|-h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' ;;
	*)      if [ -x "tools/$cmd.sh" ]; then exec "tools/$cmd.sh" "$@"; fi
	        echo "ur: no command '$cmd' (./ur help)" >&2; exit 2 ;;
esac
