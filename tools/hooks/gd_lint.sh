#!/usr/bin/env bash
# Claude Code PostToolUse hook (.claude/settings.json): after an Edit or Write of a shipping script, run the ratchet lint
# (tools/lint.sh, about a second). A rise is reported back to the agent at once (exit 2: stderr goes to the model),
# instead of being found by the next full test run. Anything else, or a file outside core/ui/world/autoload: silent.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
file="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input",{}).get("file_path",""))' 2>/dev/null)"
case "$file" in
	"$ROOT"/core/*.gd|"$ROOT"/ui/*.gd|"$ROOT"/world/*.gd|"$ROOT"/autoload/*.gd) ;;
	*) exit 0 ;;
esac
out="$("$ROOT/tools/lint.sh" 2>&1)" && exit 0
echo "tools/lint.sh fails after the edit of ${file#"$ROOT"/}:" >&2
echo "$out" | tail -n 12 >&2
exit 2
