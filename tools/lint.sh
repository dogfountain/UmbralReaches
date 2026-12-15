#!/usr/bin/env bash
# Ratchet lint over shipping code (core ui world autoload, *.gd; not zz/ or tools/).
#
#   tools/lint.sh            # compare against tools/lint_baseline.txt; exit 1 on any rise
#   tools/lint.sh --update   # rewrite the baseline from the current tree
#
# Per file it counts:
#   calls   .call("x") / .call_deferred("x") by string name
#   hasm    has_method(
#   priv    .get("_x") private reads
#   round   lines with a comment naming a round tag (r12, r35 ...)
# A file may not exceed its baseline count in any measure; a file missing from the baseline may have
# none. Lower counts pass (with a hint to tighten). Files over 1000 lines are also recorded by line
# count and may not grow by more than 50 lines against it (a new file over 1000 lines has no room).
# Baseline format, one file per line: "path calls hasm priv round lines" (lines = 0 at or under 1000).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$ROOT/tools/lint_baseline.txt"
GROW=50
BIG=1000

current() {
	cd "$ROOT" || exit 2
	find core ui world autoload -name '*.gd' 2>/dev/null | LC_ALL=C sort | while IFS= read -r f; do
		awk -v f="$f" -v big="$BIG" '
			{ n++ }
			/\.call(_deferred)?\("/ { c += gsub(/\.call(_deferred)?\("/, "&") }
			/has_method\(/ { h += gsub(/has_method\(/, "&") }
			/\.get\("_/ { p += gsub(/\.get\("_/, "&") }
			/#.*(^|[^A-Za-z0-9_])r[0-9][0-9]([^A-Za-z0-9_]|$)/ { r++ }
			END { if (c + h + p + r > 0 || n > big) printf "%s %d %d %d %d %d\n", f, c, h, p, r, (n > big ? n : 0) }
		' "$f"
	done
}

# Periodic ticks (umbral-donts "Periodic ticks"; perf audit PERF-9, 30 Nov): a timer counted down by the frame time that, once
# at or under 0, is set back to a positive number or CONST (`t -= delta` / `if t <= 0.0:` / `t = 0.5`) drops each tick's
# overshoot, so such timers drift onto one frame; the reset is `t = TickPhase.next(t, P)` (core/util/tick_phase.gd). Counted
# per file (the test within 6 lines of the countdown, the reset within 4 of the test) in a ratchet of its own,
# tools/lint_tick_baseline.txt ("path count", rewritten by --update): a file may not exceed its count, one not listed has none.
TBASE="$ROOT/tools/lint_tick_baseline.txt"
ticks() {
	cd "$ROOT" || exit 2
	find core ui world autoload -name '*.gd' 2>/dev/null | LC_ALL=C sort | xargs awk '
		FNR == 1 { split("", dec); split("", tst) }
		{
			line = $0
			sub(/[ \t]*#.*$/, "", line)
			if (line ~ /^[ \t]*(self\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*-=[ \t]*(delta|dt|_dt|d|_d|step|frame_dt|real_dt|rdt)[ \t]*$/) {
				v = line; sub(/^[ \t]*(self\.)?/, "", v); sub(/[ \t]*-=.*$/, "", v); dec[v] = FNR; next
			}
			if (line ~ /^[ \t]*if[ \t]+(self\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*<=?[ \t]*0(\.0)?[ \t]*(and .*)?:[ \t]*$/) {
				v = line; sub(/^[ \t]*if[ \t]+(self\.)?/, "", v); sub(/[ \t]*<.*$/, "", v)
				if ((v in dec) && FNR - dec[v] <= 6) tst[v] = FNR
				next
			}
			# The early-out form (14 Dec, code audit): `t -= dt` / `if t > 0.0: return` / `t = P`. The test is the guard
			# plus its return (same line, or the next line), so a `> 0` test that does work in its body is not one.
			if (line ~ /^[ \t]*if[ \t]+(self\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*>[ \t]*0(\.0)?[ \t]*:[ \t]*(return[ \t]*)?$/) {
				v = line; sub(/^[ \t]*if[ \t]+(self\.)?/, "", v); sub(/[ \t]*>.*$/, "", v)
				if ((v in dec) && FNR - dec[v] <= 6) {
					if (line ~ /return[ \t]*$/) tst[v] = FNR
					else { gv = v; gl = FNR }
				}
				next
			}
			if (gl > 0 && FNR == gl + 1) {
				if (line ~ /^[ \t]*return[ \t]*$/) { tst[gv] = FNR; gl = 0; next }
				gl = 0
			}
			if (line ~ /^[ \t]*(self\.)?[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*[^= \t]/) {
				v = line; sub(/^[ \t]*(self\.)?/, "", v); sub(/[ \t]*=.*$/, "", v)
				if ((v in tst) && FNR - tst[v] <= 4) {
					r = line; sub(/^[^=]*=[ \t]*/, "", r); sub(/[ \t]+$/, "", r)
					if (r !~ /TickPhase/ && ((r ~ /^[0-9]*\.?[0-9]+$/ && r + 0 > 0) || r ~ /^[A-Z][A-Z0-9_]*([ \t]*[*\/][ \t]*[0-9.]+)?$/ || r ~ /^[0-9.]+[ \t]*\/[ \t]*[0-9.]+$/))
						n[FILENAME]++
					delete tst[v]
				}
			}
		}
		END { for (f in n) printf "%s %d\n", f, n[f] }
	' | LC_ALL=C sort
}

if [ "${1:-}" = "--update" ]; then
	current > "$BASE"
	ticks > "$TBASE"
	echo "lint: baseline rewritten ($(wc -l < "$BASE" | tr -d ' ') files; tick resets in $(wc -l < "$TBASE" | tr -d ' '))"
	exit 0
fi
[ -f "$BASE" ] || { echo "lint: no baseline (run tools/lint.sh --update)"; exit 1; }

# Hard rule (no baseline), shipping code and zz/ alike: no SceneTreeTimer both in physics mode and ignoring the time scale,
# create_timer(t, always, true, true). The engine takes the whole frame's time off one of those on every physics tick,
# so under slow frames (up to 8 ticks a frame) it ran out up to 8 times early: crypt_r34_test's 400 s guard fired 53 s
# into a loaded suite, mid-build. Real seconds then the physics window: await Phys.secs(tree, s) (core/util/phys.gd).
fast="$(cd "$ROOT" && grep -rnE 'create_timer\(([^,()]|\([^()]*\))*,[^,()]*,[[:space:]]*true[[:space:]]*,[[:space:]]*true[[:space:]]*\)' core ui world autoload zz --include='*.gd' 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#')"
if [ -n "$fast" ]; then
	echo "$fast" | sed 's/^/LINT physics timer ignoring the time scale (runs fast under slow frames; Phys.secs): /'
	hard_bad=1
fi

tick_bad=0
if [ -f "$TBASE" ]; then
	ticks | awk -v base="$TBASE" '
		BEGIN { while ((getline l < base) > 0) { split(l, a, " "); B[a[1]] = a[2] } }
		{
			t += $2; seen[$1] = 1; allow = ($1 in B) ? B[$1] : 0
			if ($2 > allow) { printf "LINT %s: periodic tick reset to a constant %d > baseline %d (reset with TickPhase.next)\n", $1, $2, allow; bad = 1 }
			else if ($2 < allow) lower++
		}
		END {
			for (f in B) if (!(f in seen)) lower++
			printf "lint: tick_resets=%d%s\n", t, (lower > 0 ? " (below baseline in " lower " file(s): --update to tighten)" : "")
			exit bad
		}' || tick_bad=1
else
	echo "lint: no tick baseline (run tools/lint.sh --update)"
	tick_bad=1
fi

current | awk -v base="$BASE" -v grow="$GROW" '
	BEGIN {
		split("calls has_method private_get round_comments", M, " ")
		while ((getline line < base) > 0) {
			split(line, a, " "); b[a[1]] = 1
			for (i = 1; i <= 4; i++) B[a[1], i] = a[i + 1]
			BL[a[1]] = a[6]
		}
	}
	NF == 6 {
		f = $1; seen[f] = 1
		for (i = 1; i <= 4; i++) {
			allow = (f in b) ? B[f, i] : 0
			tot[i] += $(i + 1)
			if ($(i + 1) > allow) { printf "LINT %s: %s %d > baseline %d\n", f, M[i], $(i + 1), allow; bad = 1 }
			else if ($(i + 1) < allow) lower++
		}
		if ($6 > 0) {
			lim = (f in b && BL[f] > 0) ? BL[f] + grow : 1000
			if ($6 > lim) { printf "LINT %s: %d lines (over 1000), baseline %d, +%d allowed\n", f, $6, BL[f], grow; bad = 1 }
		}
	}
	END {
		for (f in b) if (!(f in seen)) lower++
		printf "lint: calls=%d has_method=%d private_get=%d round_comments=%d\n", tot[1], tot[2], tot[3], tot[4]
		if (lower > 0) print "lint: counts are below baseline in " lower " place(s); run tools/lint.sh --update to tighten"
		exit bad
	}'
rc=$?
[ "${hard_bad:-0}" = 1 ] && rc=1
[ "$tick_bad" = 1 ] && rc=1
exit $rc
