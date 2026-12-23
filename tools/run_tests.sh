#!/usr/bin/env bash
# Headless test gate for Umbral Reaches.
#
#   tools/run_tests.sh                 # every zz/*_test.tscn
#   tools/run_tests.sh quest skill     # only zz/quest_test.tscn, zz/skill_test.tscn
#   tools/run_tests.sh --quick         # only the world-free tier (tools/fast_tests.txt): for every change
#   tools/run_tests.sh --audits        # the six world scanners alone (floating, buried, flickering, pop-in, blocked ways); the full run has them too
#   AUDIT_UPDATE=1 tools/run_tests.sh --audits   # take the counts as they are now as the new baseline
# A scanner fails when a count of its rises over tools/audit_baseline.txt. One with no lines there yet writes
# them on that run (commit the file): from then on the counts may only fall.
#   (the full run, for a merge, shares one Realm cache across tests: .godot/realm_cache_tests)
#   JOBS=2 TEST_TIMEOUT=300 tools/run_tests.sh   # JOBS defaults to the performance cores; longest tests run first
#
# Each test runs in its own scratch HOME, so user:// (savegame.cfg, settings.cfg, codex.cfg)
# is never the owner's real profile. A test FAILS when any of these is true:
#   - the process exits nonzero, or is killed by the timeout;
#   - the log has "SCRIPT ERROR", "SHADER ERROR", "Parse Error" or "Failed to load script" (a parse error in
#     one script cascades silently otherwise; the tests' own PASS lines do not catch it);
#   - the log has a word-boundary, upper-case "FAIL" (every zz test prints FAIL on a failed check,
#     but several still quit(0)); "0 FAIL" / "FAIL 0" counts are ignored.
# A test that exits 0 with a word-boundary, upper-case "SKIP" line and no "PASS" line (palette_test under headless:
# nothing to measure) is reported SKIP: not a failure, and not counted among the passes.
# Plain engine "ERROR:" lines do not fail a test (today's logs carry known ones); each test's count and its most
# frequent one are printed, so a new one is seen. (A missing PASS line is not a failure: 13 tests end on
# "<NAME> done bad=0" or "PROBE ok" instead.)
#   - (whole run) the static lint finds a Node/Callable-typed `static var` that
#     core/world/session_state.gd does not list (it would dangle after the night is freed).
#   - (whole run) the ratchet lint (tools/lint.sh, baseline tools/lint_baseline.txt) finds a file with
#     more string .call("..."), has_method(, .get("_x") or round-tag comments than its baseline, or a
#     file over 1,000 lines that grew by more than 50 lines. Lower counts pass; tighten with
#     `tools/lint.sh --update`. It runs once per invocation, however many tests are named.
# Exit status is the number of failing tests (0 = all green). Logs are kept in $OUT_DIR.
#
# Run folders (SCRATCH/umbral_tests.*): a passing run deletes its own run folder; a failing run
# keeps it so its logs can be read (the summary prints the path). KEEP_LOGS=1 keeps a passing
# run's folder too. Run folders older than a day are removed when a run starts.
#
# Run it before every pack (see .cursor/skills/umbral-pack).
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$(command -v godot || echo /opt/homebrew/bin/godot)}"
export TEST_TIMEOUT="${TEST_TIMEOUT:-300}"   # the doubled Realm builds in ~20 s more
JOBS="${JOBS:-$(( $(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || nproc 2>/dev/null || echo 4) ))}"   # one per performance core
SCRATCH="${SCRATCH:-${TMPDIR:-/tmp}}"
mkdir -p "$SCRATCH"
find "${SCRATCH%/}" -maxdepth 1 -type d -name 'umbral_tests.*' -mtime +1 -exec rm -rf {} + 2>/dev/null
RUN_DIR="$(mktemp -d "${SCRATCH%/}/umbral_tests.XXXXXX")" || { echo "cannot make a run dir under $SCRATCH" >&2; exit 99; }
OUT_DIR="$RUN_DIR/logs"
mkdir -p "$OUT_DIR"

BAD_RE='SCRIPT ERROR|SHADER ERROR|Parse Error|Failed to load script|Instance index out of bounds|p_count > instance_count'
FAIL_RE='(^|[^A-Za-z_])FAIL([^A-Za-z_]|$)'
ZERO_RE='(^|[^0-9])0 FAIL([^A-Za-z_]|$)|FAIL 0([^0-9]|$)'   # "DIAG 0 FAIL ok" is a count, not a failure
PASS_RE='(^|[^A-Za-z_])PASS([^A-Za-z_]|$)'
SKIP_RE='(^|[^A-Za-z_])SKIP([^A-Za-z_]|$)'
ERR_RE='^(USER )?ERROR:'                                    # the engine's own error lines (SCRIPT ERROR is BAD_RE's)

fail_lines() { grep -nE "$FAIL_RE" "$1" | grep -vE "$ZERO_RE"; }

# One generator cache for every test (core/world/realm/gen_cache.gd user_dir()): each test has its own
# HOME, so user://realm_cache/ started empty for every test and each rebuilt the whole Realm (flora,
# rocks, trees: about 40 s of the doubled world's ~55 s boot). It lives under .godot/ (not in git) and
# survives between runs; a generator edit retires its own entries by salt. UMBRAL_CACHE_DIR= (empty)
# turns the shared cache off.
export UMBRAL_CACHE_DIR="${UMBRAL_CACHE_DIR-$ROOT/.godot/realm_cache_tests}"
[ -n "$UMBRAL_CACHE_DIR" ] && mkdir -p "$UMBRAL_CACHE_DIR"
# (14 Dec) a salt only sees its own generator (and what it preloads): a table or a glb it reads by path changed under it and the
# tests ran on yesterday's Realm. So the cache carries a stamp of every tracked core/ world/ script and art json/glb, plus the
# uncommitted state of those paths; when it moves the cache is wiped. (zz/storage_cache --prune-user judges entries against the
# shipped manifest, which a worktree does not have: it pruned nothing, so it is a wipe.)
if [ -n "$UMBRAL_CACHE_DIR" ] && [ "${1:-}" != "--quick" ]; then   # (the quick tier builds no Realm)
	stamp_paths=(core world ':(glob)art/**/*.json' ':(glob)art/**/*.glb')
	stamp="$(cd "$ROOT" && {
		git ls-files -s -- "${stamp_paths[@]}"
		git diff HEAD --name-only -- "${stamp_paths[@]}" | while IFS= read -r f; do [ -f "$f" ] && echo "$f $(git hash-object "$f")" || echo "$f gone"; done
		git ls-files --others --exclude-standard -- "${stamp_paths[@]}" | while IFS= read -r f; do echo "$f $(git hash-object "$f")"; done
	} 2>/dev/null | shasum | cut -c1-40)"
	if [ "$(cat "$UMBRAL_CACHE_DIR/_stamp" 2>/dev/null)" != "$stamp" ]; then
		echo "realm cache: sources moved since it was filled, wiping $UMBRAL_CACHE_DIR"
		find "$UMBRAL_CACHE_DIR" -mindepth 1 -delete 2>/dev/null
		echo "$stamp" > "$UMBRAL_CACHE_DIR/_stamp"
	fi
fi

# --quick: only the world-free tier (tools/fast_tests.txt), ~80 s (43 tests, measured 14 Dec); the full run before a merge
QUICK=""
if [ "${1:-}" = "--quick" ]; then
	shift
	TESTS_FILE="$ROOT/tools/fast_tests.txt"
	QUICK=1
fi

AUDITS="building_ground flicker_scan float_audit placement_audit pop_audit realm_audit"
AUDIT_BASE="$ROOT/tools/audit_baseline.txt"
AUDIT_TIMEOUT="${AUDIT_TIMEOUT:-900}"
is_audit() { case " $AUDITS " in *" $1 "*) return 0 ;; esac; return 1; }

# "scanner<TAB>what<TAB>count" lines from a scanner's log; nothing at all when it never got to its summary.
audit_counts() {
	awk -v s="$1" '
	function put(k, n) { out = out s "\t" k "\t" n "\n" }
	s == "building_ground" && /^BUILDING GROUND [0-9]+ buildings/ { for (i = 2; i <= NF; i++) { if ($i ~ /^hanging/) put("hanging", $(i-1)); if ($i ~ /^floating/) put("floating", $(i-1)) } ok = 1 }
	s == "flicker_scan" && /^FLICKER [0-9]+ flickering pairs/ { put("pairs", $2); ok = 1 }
	s == "float_audit" && /^FLOAT_AUDIT sys / { for (i = 6; i < NF; i += 2) put($3 " " $i, $(i+1)) }
	s == "float_audit" && /^FLOAT_AUDIT total/ { ok = 1 }
	s == "placement_audit" && /^AUDIT [0-9]+ rows/ { ok = 1 }
	s == "placement_audit" && /^AUDIT [A-Z][A-Z_]+ / && $NF ~ /^[0-9]+$/ { k = $2; for (i = 3; i < NF; i++) k = k " " $i; put(k, $NF) }
	s == "pop_audit" && /^POP [0-9]+ of [0-9]+ ranged/ { put("pops", $2) }
	s == "pop_audit" && /^POP [0-9]+ of [0-9]+ near/ { put("swap gaps", $2) }
	s == "pop_audit" && /^POP [0-9]+ of [0-9]+ stand-in/ { put("stand-in gaps", $2) }
	s == "pop_audit" && /^POP [0-9]+ stand-in groups/ { put("dithered near halves", $2); ok = 1 }
	s == "realm_audit" && /^AUDIT [A-Z]+ .* at / { kind[$2]++ }
	s == "realm_audit" && /^AUDIT (PASS|FAIL [0-9]+)$/ { put("fails", $3 + 0); for (k in kind) put(k, kind[k]); ok = 1 }
	END { if (ok) printf "%s%s\t-\t0\n", out, s }' "$2"
}

# The status of a finished scanner: its counts against the baseline's.
audit_status() {
	local name="$1" log="$2" secs="$3" counts="$OUT_DIR/$1.counts" rose
	audit_counts "$name" "$log" > "$counts"
	if [ ! -s "$counts" ]; then echo "FAIL (no summary line: the scan did not finish)"; return; fi
	if [ -n "${AUDIT_UPDATE:-}" ] || ! awk -F'\t' -v s="$name" '$1 == s {f = 1} END {exit !f}' "$AUDIT_BASE" 2>/dev/null; then
		cp "$counts" "$OUT_DIR/$name.baseline"; echo "PASS ${secs}s (baseline recorded: commit tools/audit_baseline.txt)"; return
	fi
	rose="$(awk -F'\t' -v s="$name" 'FILENAME == ARGV[1] { if ($1 == s) base[$2] = $3; next } $3 + 0 > base[$2] + 0 { printf "%s %d -> %d; ", $2, base[$2], $3 }' "$AUDIT_BASE" "$counts")"
	if [ -n "$rose" ]; then echo "FAIL (rose over the baseline: $rose)"; else echo "PASS ${secs}s"; fi
}

tests=()
if [ "${1:-}" = "--audits" ]; then
	for n in $AUDITS; do tests+=("zz/$n.tscn"); done
elif [ "$#" -gt 0 ]; then
	for n in "$@"; do
		n="${n%.tscn}"; n="${n#zz/}"; n="${n%_test}"
		if is_audit "$n"; then tests+=("zz/$n.tscn"); else tests+=("zz/${n}_test.tscn"); fi
	done
elif [ -n "${TESTS_FILE:-}" ]; then
	# TESTS_FILE (--quick sets it to tools/fast_tests.txt): one test name per line; the world-free tier, which CI runs as --quick
	while IFS= read -r n || [ -n "$n" ]; do
		n="${n%$'\r'}"; [ -z "$n" ] && continue
		case "$n" in \#*) continue ;; esac
		n="${n%.tscn}"; n="${n#zz/}"; n="${n%_test}"
		tests+=("zz/${n}_test.tscn")
	done < "$TESTS_FILE"
else
	for f in "$ROOT"/zz/*_test.tscn; do tests+=("zz/$(basename "$f")"); done
	for n in $AUDITS; do tests+=("zz/$n.tscn"); done
fi

# Run one test with an isolated HOME and a watchdog; write <name>.log and <name>.status.
run_one() {
	local scene="$1" name home log pid rc=0 waited=0
	name="$(basename "$scene" .tscn)"
	local limit="$TEST_TIMEOUT"
	is_audit "$name" && limit="$AUDIT_TIMEOUT"
	home="$RUN_DIR/home_$name"
	log="$OUT_DIR/$name.log"
	mkdir -p "$home"
	if [ ! -f "$ROOT/$scene" ]; then
		echo "missing scene $scene" > "$log"; echo "MISSING" > "$OUT_DIR/$name.status"; return
	fi
	# HOME isolates user:// on Mac/Linux. On Windows Godot still writes under AppData, so also set
	# UMBRAL_SAVE_DIR (core/util/save_dir.gd) into this test's scratch home.
	# Only there: Mac/Linux tests read user://savegame.cfg directly (slots_test), so the seam stays off.
	local save_env=()
	case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) mkdir -p "$home/saves"; save_env=(UMBRAL_SAVE_DIR="$home/saves") ;; esac
	# --render-thread safe: the game draws on its own render thread (project.godot), but headless that thread drives the dummy
	# renderer, which crashed in the engine under the suite's load (1 run in 16, 22 Nov: a notification sent to /root from
	# off the main thread mid-build; five windowed loads on Metal never did). The tests check the game, not that path.
	# A windowed capture holds the Mac's memory: a world test (~5 GB) beside it got the capture killed by the memory guard, run
	# after run (26 Nov). Wait for a live capture window first; the quick tier builds no world and goes on.
	if [ -z "$QUICK" ]; then
		local w owner
		while true; do
			local held=0
			for w in /tmp/umbral_capture_lock /tmp/umbral_capture_lock_b; do
				owner=$(cat $w/pid 2>/dev/null)
				[ -n "$owner" ] && kill -0 "$owner" 2>/dev/null && held=1
			done
			[ $held -eq 0 ] && break
			sleep 3
		done
	fi
	# TEST_FIXED_FPS=60: the game steps a fixed 1/60 s a frame and no longer waits for the clock, so a test's own waits (a 9 s
	# fade, a 10 s ending) take as long as their frames take to compute, not 9 and 10 seconds. Off unless set: a test that
	# waits on something outside the frame loop (a worker thread, a file) by a timer could then be too early.
	# Two tests measure the real clock against frames and are left on it: interp_audit (frames drawn per physics tick must be 2;
	# a fixed step makes it 1) and ui_r33 (it counts redraws that the HUD spaces by the wall clock). Both failed with it on.
	local fixed=()
	case "$scene" in
		*interp_audit_test.tscn|*ui_r33_test.tscn) ;;
		*) [ -n "${TEST_FIXED_FPS:-}" ] && fixed=(--fixed-fps "$TEST_FIXED_FPS") ;;
	esac
	env HOME="$home" ${save_env[@]+"${save_env[@]}"} "$GODOT" --headless ${fixed[@]+"${fixed[@]}"} --render-thread safe --path "$ROOT" "res://$scene" > "$log" 2>&1 &
	pid=$!
	local ticks=0
	while kill -0 "$pid" 2>/dev/null; do
		if [ "$waited" -ge "$limit" ]; then
			kill -TERM "$pid" 2>/dev/null; sleep 2; kill -KILL "$pid" 2>/dev/null
			echo "RUNNER TIMEOUT after ${limit}s" >> "$log"
			echo "TIMEOUT" > "$OUT_DIR/$name.status"
			wait "$pid" 2>/dev/null
			return
		fi
		sleep 0.2; ticks=$((ticks + 1)); waited=$((ticks / 5))      # (looked at five times a second: a whole second's poll held every finished test up to a second)
	done
	wait "$pid"; rc=$?
	if grep -qE "$BAD_RE" "$log"; then
		echo "SCRIPT_ERROR" > "$OUT_DIR/$name.status"
	elif is_audit "$name" && [ "$rc" -le 1 ]; then
		# a scanner's own FAIL lines and exit 1 report what it has always found: only a rise counts
		audit_status "$name" "$log" "$waited" > "$OUT_DIR/$name.status"
	elif fail_lines "$log" > /dev/null; then
		echo "FAIL" > "$OUT_DIR/$name.status"
	elif [ "$rc" -eq 137 ] && tail -n 3 "$log" | grep -qE "$PASS_RE"; then
		# secrets tests print their PASS line, then OS.kill() themselves (exit 137) on purpose
		echo "PASS ${waited}s (self-kill after PASS)" > "$OUT_DIR/$name.status"
	elif [ "$rc" -ne 0 ]; then
		echo "EXIT_$rc" > "$OUT_DIR/$name.status"
	elif grep -qE "$SKIP_RE" "$log" && ! grep -qE "$PASS_RE" "$log"; then
		# the test said it could not measure here (palette_test under headless): it did not pass
		echo "SKIP ${waited}s ($(grep -m1 -E "$SKIP_RE" "$log" | cut -c1-80))" > "$OUT_DIR/$name.status"
	else
		echo "PASS ${waited}s" > "$OUT_DIR/$name.status"
	fi
}

# Static lint: a static var typed Node / Callable outlives the
# night that set it. Every one must be listed in core/world/session_state.gd NODE_REFS (which
# reset_night() clears). Also reports the static var total so growth is visible.
lint_fail=0
REG="$ROOT/core/world/session_state.gd"
while IFS= read -r hit; do
	[ -z "$hit" ] && continue
	file="${hit%%:*}"; rest="${hit#*:}"; rest="${rest#*:}"
	var="$(echo "$rest" | sed -E 's/^static var ([A-Za-z_0-9]+).*/\1/')"
	if ! grep -qF "\"$file: $var\"" "$REG"; then
		echo "LINT static Node/Callable not in session_state.gd NODE_REFS: $file: $var"
		lint_fail=1
	fi
done <<EOF2
$(cd "$ROOT" && grep -rnE '^static var [A-Za-z_0-9]+ *: *(Node|Node2D|Node3D|Control|CanvasLayer|Object|Callable)( |=|$)' core ui world autoload --include='*.gd' 2>/dev/null)
EOF2
static_total="$(cd "$ROOT" && grep -rhE '^static var ' core ui world autoload --include='*.gd' 2>/dev/null | wc -l | tr -d ' ')"
echo "lint: $static_total static vars in shipping code"

# Ratchet lint (grep/awk only, about a second): counts may fall, never rise. See tools/lint.sh.
ratchet_fail=0
ratchet_out="$("$ROOT/tools/lint.sh" 2>&1)" || ratchet_fail=1
echo "$ratchet_out"

echo "Umbral tests: ${#tests[@]} scene(s), jobs=$JOBS, timeout=${TEST_TIMEOUT}s, logs in $OUT_DIR"
# Longest first (durations from the last run; a test never timed counts as long), so the 2-minute
# tests are not the tail. Then a real pool: macOS bash 3.2 has no `wait -n`, and the old fallback ran
# lockstep batches that each waited for their slowest test while the other slots sat idle.
TIMES="$ROOT/.godot/umbral_test_times"
ordered=()
while IFS= read -r line; do ordered+=("${line#* }"); done <<EOF3
$(for t in "${tests[@]}"; do
	n="$(basename "$t" .tscn)"
	s="$(awk -v n="$n" '$1 == n {print $2}' "$TIMES" 2>/dev/null)"
	echo "${s:-999} $t"
done | sort -rn)
EOF3
# Warm the shared cache: the Realm is built once, alone, so every test after it adopts the cached flora, rocks and trees instead
# of all of them building it at once. (14 Dec) by zz/bake_cache.tscn without --bake-cache (load the night until realm_done, write
# the misses to UMBRAL_CACHE_DIR, quit), not the slowest test: that one held every slot idle for its whole run, not just the build.
if [ -z "$QUICK" ] && [ "${#ordered[@]}" -gt 1 ] && [ -n "$UMBRAL_CACHE_DIR" ]; then
	echo "warming the shared cache (zz/bake_cache.tscn) ..."
	run_one "zz/bake_cache.tscn"
	echo "  $(cat "$OUT_DIR/bake_cache.status" 2>/dev/null)"
	# (14 Dec) a night built on a cold cache keys its flora placement differently from one built on a warm one (its tree_clear
	# and WorldLanes.sites differ: PROBLEMS.md), so after a cold warm-up every test missed the placement and scattered (~75 s
	# each under load). A second pass on the now-warm cache writes the key the tests will compute.
	if grep -q "FLORA scattered" "$OUT_DIR/bake_cache.log" 2>/dev/null; then
		mv "$OUT_DIR/bake_cache.log" "$OUT_DIR/bake_cache_cold.log"
		echo "warming again (the flora's key on a warm cache) ..."
		run_one "zz/bake_cache.tscn"
		echo "  $(cat "$OUT_DIR/bake_cache.status" 2>/dev/null)"
	fi
fi
pids=()
live() {
	local n=0 p
	for p in "${pids[@]-}"; do
		[ -n "$p" ] && kill -0 "$p" 2>/dev/null && n=$((n + 1))
	done
	echo "$n"
}
for t in "${ordered[@]}"; do
	while [ "$(live)" -ge "$JOBS" ]; do sleep 0.5; done
	run_one "$t" &
	pids+=($!)
done
wait

# new baselines (written here, not by the scanners running side by side)
for f in "$OUT_DIR"/*.baseline; do
	[ -f "$f" ] || continue
	n="$(basename "$f" .baseline)"
	{ awk -F'\t' -v s="$n" '$1 != s' "$AUDIT_BASE" 2>/dev/null; cat "$f"; } > "$AUDIT_BASE.new" && mv "$AUDIT_BASE.new" "$AUDIT_BASE"
done

# remember each passing test's time for the next run's order
{
	for t in "${tests[@]}"; do
		n="$(basename "$t" .tscn)"
		s="$(grep -oE '^(PASS|SKIP) [0-9]+' "$OUT_DIR/$n.status" 2>/dev/null | awk '{print $2}')"   # (a skip is timed too: untimed it sorts first and would be the one sent to warm the cache)
		[ -n "$s" ] && echo "$n $s"
	done
	awk 'NR==FNR {seen[$1]=1; next} !($1 in seen)' <(for t in "${tests[@]}"; do basename "$t" .tscn; done) "$TIMES" 2>/dev/null || true   # (no file yet, on a fresh .godot: awk failed, so the new one was never moved in and no run was ever timed)
} > "$TIMES.new" && mv "$TIMES.new" "$TIMES"

failed=0
skipped=0
err_total=0
for t in "${tests[@]}"; do
	name="$(basename "$t" .tscn)"
	st="$(cat "$OUT_DIR/$name.status" 2>/dev/null || echo NO_STATUS)"
	errs="$(grep -cE "$ERR_RE" "$OUT_DIR/$name.log" 2>/dev/null)"; errs="${errs:-0}"
	err_total=$((err_total + errs))
	if [ "$errs" -gt 0 ]; then st="$st, $errs engine ERROR line(s)"; fi
	printf '%-28s %s\n' "$name" "$st"
	case "$st" in
		PASS*) ;;
		SKIP*) skipped=$((skipped + 1)) ;;
		*)
			failed=$((failed + 1))
			{ grep -nE "$BAD_RE|RUNNER TIMEOUT" "$OUT_DIR/$name.log"; fail_lines "$OUT_DIR/$name.log"; } | head -8 | sed 's/^/    /'
			;;
	esac
	# counted and shown, never a failure: the most frequent one (a passing run deletes its logs; KEEP_LOGS=1 keeps them)
	if [ "$errs" -gt 0 ]; then grep -E "$ERR_RE" "$OUT_DIR/$name.log" | sort | uniq -c | sort -rn | head -1 | cut -c1-200 | sed 's/^ */    x/'; fi
done
if [ "$lint_fail" -ne 0 ]; then echo "static lint                  FAIL"; failed=$((failed + 1)); fi
if [ "$ratchet_fail" -ne 0 ]; then echo "ratchet lint                 FAIL (tools/lint.sh; --update only when counts fell)"; failed=$((failed + 1)); fi
echo "----"
if [ "$err_total" -gt 0 ]; then echo "$err_total engine ERROR line(s) in the logs (counted, not failures)"; fi
note=""
if [ "$skipped" -gt 0 ]; then note=", $skipped SKIPPED (not measured)"; fi
if [ "$failed" -eq 0 ]; then echo "ALL $(( ${#tests[@]} - skipped )) PASS$note"; else echo "$failed of ${#tests[@]} FAILED$note (logs: $OUT_DIR)"; fi
if [ "$failed" -eq 0 ]; then
	if [ -z "${KEEP_LOGS:-}" ]; then rm -rf "$RUN_DIR"; else echo "logs kept in $OUT_DIR"; fi
fi
exit "$failed"
