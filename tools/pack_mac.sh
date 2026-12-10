#!/usr/bin/env bash
# Pack the playable Mac app (the binding route: .cursor/skills/umbral-pack).
# The .app loads a Linux .pck, so this exports the "Linux" preset, never "macOS".
#   tools/pack_mac.sh "/path/to/Umbral Reaches.app"
set -euo pipefail

APP="${1:-}"
if [[ -z "$APP" || ! -d "$APP/Contents/Resources" ]]; then
	echo "usage: tools/pack_mac.sh \"/path/to/Umbral Reaches.app\"" >&2
	exit 2
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
	if command -v godot >/dev/null 2>&1; then GODOT="godot"
	elif [[ -x /Applications/Godot.app/Contents/MacOS/Godot ]]; then GODOT=/Applications/Godot.app/Contents/MacOS/Godot
	else echo "godot not found (set GODOT=...)" >&2; exit 2; fi
fi
PCK="${TMPDIR:-/tmp}/Umbral Reaches.pck"

cd "$ROOT"
# The baked Realm (art/realm_cache, .gitignored, in every preset's include_filter) ships in the pack. A fresh clone has none:
# the pack was made without it, with no word, and the app built the whole Realm at its first launch.
if ! compgen -G "art/realm_cache/*.bin" >/dev/null; then
	echo "art/realm_cache holds no .bin: this pack would ship without the baked Realm (PACK_NO_CACHE=1 packs anyway)" >&2
	[[ "${PACK_NO_CACHE:-}" == "1" ]] || exit 2
fi
# Stale entries (a generator or the placement code edited since the bake) are never read but ride in the pack: say how many.
echo "== shipped cache (bake after the last code change; zz/storage_cache --prune deletes the stale ones)"
mkdir -p "${TMPDIR:-/tmp}/umbral_pack_home"
HOME="${TMPDIR:-/tmp}/umbral_pack_home" "$GODOT" --headless --path "$ROOT" res://zz/storage_cache.tscn 2>&1 | grep -E -m2 '^CACHE res:|^  stale:' || true
echo "== tests (must end ALL n PASS)"
tools/run_tests.sh
echo "== import"
"$GODOT" --headless --path "$ROOT" --import --quit
echo "== export-pack Linux"
"$GODOT" --headless --path "$ROOT" --export-pack "Linux" "$PCK"
echo "== copy into the app"
cp "$PCK" "$APP/Contents/Resources/Umbral Reaches.pck"
codesign --force --deep --sign - "$APP"
touch "$APP"
echo "== packed at $(date '+%H:%M:%S'); quit and relaunch the app"
shasum -a 256 "$APP/Contents/Resources/Umbral Reaches.pck"
