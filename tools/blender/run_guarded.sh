#!/bin/zsh
# Run Blender (or any heavy command) under a memory guard. On 24 Nov a Blender bake/sculpt run reached 7.9 GB resident
# while 23.3 GB of the Mac's 24 GB was wired (GPU/kernel memory, which never swaps) and the Mac hung: a watchdog panic and
# a forced restart. This kills the command before that: when its resident size passes GUARD_RSS_GB (default 8), or when
# macOS reports memory pressure as warn/critical, or when free + inactive memory falls under GUARD_FREE_GB (default 2.5).
#   tools/blender/run_guarded.sh blender -b --python tools/blender/aaa_wretch.py -- --stage body
# Exit 137 and a "GUARD killed" line mean the guard stopped it: make the stage lighter (fewer multires levels, a smaller
# bake, CPU device, a stage per process), never raise the limits.
# Luke (24 Nov, later): all Blender work together may use half the Mac's RAM: GUARD_TOTAL_GB (default 12 of 24) caps the summed
# resident size of every Blender process on the machine (other agents' included), so two heavy agents cannot add up past it.
GUARD_RSS_GB=${GUARD_RSS_GB:-8}
GUARD_FREE_GB=${GUARD_FREE_GB:-2.5}
GUARD_TOTAL_GB=${GUARD_TOTAL_GB:-12}
GUARD_WARN_S=${GUARD_WARN_S:-10}
warn_s=0
GUARD_HEAVY_GB=${GUARD_HEAVY_GB:-16}   # every Blender and Godot process together (two capture windows peak ~6.2 GB each at load)
# A slot per heavy run (Mac crash 24 Nov; load avg ~100 with ten Blenders at once): at most GUARD_SLOTS guarded runs at a time
# across every agent; a run waits for a free slot (a slot whose owner died is reclaimed). Slots live in /tmp/umbral_guard_slots.
# A Godot run in a checkout whose LFS files are still pointers draws untextured materials and BAKES THEM INTO THE SHARED realm
# cache (~/Library/Application Support/UmbralReaches/realm_cache, read by every run and by the installed game): on 25 Nov a worktree
# run did, and every later run showed white plant cards. Refuse until `git lfs checkout` has been run (a spread sample is checked).
case "$*" in
	*godot*)
		lfs_bad=$(git lfs ls-files -n 2>/dev/null | awk 'NR % 50 == 1' | while read -r f; do [ -f "$f" ] && head -c 60 "$f" | grep -q "git-lfs.github.com/spec" && echo "$f"; done | head -1)
		if [ -n "$lfs_bad" ]; then
			echo "GUARD refused: LFS files are still pointers in $(pwd) (e.g. $lfs_bad). Run 'git lfs checkout' first: a Godot run on pointer textures poisons the shared realm cache." >&2
			exit 3
		fi
		;;
esac
# (2 Dec: this wait comes BEFORE taking a slot; after it, four Blender runs held every slot waiting on a capture that waited on a slot: deadlock)
# A capture's world load comes first: a Blender run (not a Godot one) does not start while a capture window opened in the last
# GUARD_LOAD_S seconds (its load peaks ~6.2 GB; a bake beside it held pressure at warn and the guard killed the load, 25 Nov).
GUARD_LOAD_S=${GUARD_LOAD_S:-300}
# (a run started by run_capture.sh holds the window itself: it never waits on its own load; GUARD_IS_CAPTURE=1)
case "${GUARD_IS_CAPTURE:-0}:$1" in
	1:*|*:*godot*) ;;
	*)
		while true; do
			loading=0
			for w in /tmp/umbral_capture_lock /tmp/umbral_capture_lock_b; do
				[ -d $w ] || continue
				owner=$(cat $w/pid 2>/dev/null)
				[ -n "$owner" ] && kill -0 $owner 2>/dev/null || continue
				loading=1      # (the whole capture, not only its load: a bake beside a tour got the tour killed, 26 Nov)
			done
			[ $loading -eq 0 ] && break
			sleep 5
		done
		;;
esac
GUARD_SLOTS=${GUARD_SLOTS:-4}
SLOTDIR=/tmp/umbral_guard_slots
mkdir -p $SLOTDIR
slot=""
waited=0
while [ -z "$slot" ]; do
	for n in $(seq 1 $GUARD_SLOTS); do
		d=$SLOTDIR/slot_$n
		if mkdir $d 2>/dev/null; then echo $$ > $d/pid; slot=$d; break; fi
		owner=$(cat $d/pid 2>/dev/null)
		if [ -n "$owner" ] && ! kill -0 $owner 2>/dev/null; then rm -rf $d; fi
	done
	if [ -z "$slot" ]; then
		[ $waited -eq 0 ] && echo "GUARD waiting for a free slot ($GUARD_SLOTS heavy runs at once)" >&2
		waited=$((waited + 5)); sleep 5
	fi
done
# Wired memory (GPU and kernel, never swapped) the Mac holds with no guarded run open: on 26 Nov it had leaked to 14.7 GB
# (2.6 GB after a restart) and every capture died at its load. Logged at each start; when it is over GUARD_WIRED_GB with no other
# guarded run live, the run is refused with the fix (a restart) instead of being started to be killed.
GUARD_WIRED_GB=${GUARD_WIRED_GB:-11}   # 1 Dec: 11 refused every run at 12.9 GB; captures ran clean to ~14 today, died at 14.7 on 26 Nov
wired_gb=$(vm_stat | awk -v p=$(pagesize) '/wired down/ {gsub("\\.","",$4); print $4 * p / 1073741824}')
others=0
for d in $SLOTDIR/slot_*(N); do [ "$d" = "$slot" ] && continue; o=$(cat $d/pid 2>/dev/null); [ -n "$o" ] && kill -0 $o 2>/dev/null && others=1; done
printf "GUARD start: wired %.1f GB%s\n" $wired_gb "$([ $others -eq 1 ] && echo ' (other runs live)')" >&2
if [ $others -eq 0 ] && awk -v w=$wired_gb -v g=$GUARD_WIRED_GB 'BEGIN {exit !(w > g)}'; then
	printf "GUARD refused: the Mac holds %.1f GB of wired memory with no run open (over %s GB; a leak only a restart frees). Restart the Mac, then run again.\n" $wired_gb $GUARD_WIRED_GB >&2
	rm -rf $slot
	exit 3
fi
guard_t0=$(date +%s)
trap '[ -n "$glog" ] && rm -f $glog; rm -rf $slot; "${0:A:h:h}/reap_shader_helpers.sh" $(( $(date +%s) - guard_t0 + 5 ))' EXIT      # also closes shader helpers born during runs that have ended
# Edit this file (and run_capture.sh) by writing a new file and renaming it over this one, never in place: zsh reads a script as it
# runs, so an in-place edit gives every run already live a garbled tail (a stray parse error and exit 1; 9 Dec).
# No debug run may hang (Luke, 25 Nov). Two watchdogs: a wall-clock cap, GUARD_MAX_S (Godot 1800 s, anything else 3600 s; a
# 20-minute soak fits; raise it on the command line only for a run known to need longer), and a stall check: when the run and
# every process under it use under GUARD_IDLE_PCT (5 %) of one core for GUARD_IDLE_S (default 120) seconds it is deadlocked (a Godot window or a bake
# always burns CPU), so it is killed. Either prints "GUARD killed ... (ran over N s)" or "(hung: no CPU for N s)" and exits 137.
case "$*" in
	*godot*) GUARD_MAX_S=${GUARD_MAX_S:-1800} ;;
	*) GUARD_MAX_S=${GUARD_MAX_S:-3600} ;;
esac
GUARD_IDLE_S=${GUARD_IDLE_S:-120}
tree() {      # the run and every process under it, at any depth
	local q=$1
	echo $q
	for c in $(pgrep -P $q); do tree $c; done
}
# A capture that logs a script or parse error is dead on arrival (9 Dec, Luke: "grey debug means it doesn't work", "you need to start
# preventing hangs"): its window stays up, grey, erroring every frame, and burns just enough CPU to dodge the stall check. So a
# windowed capture (GUARD_IS_CAPTURE=1, set by run_capture.sh) tees its output through a log this loop reads, and the first
# SCRIPT ERROR / Parse Error / Failed to load script / Failed loading kills it with the line that caused it (GUARD_ERR_OK=1 keeps it).
glog=""
GUARD_ERR_RE='SCRIPT ERROR|Parse [Ee]rror|Failed to load script|Failed loading'
if [ "${GUARD_IS_CAPTURE:-0}" = 1 ] && [ "${GUARD_ERR_OK:-0}" != 1 ]; then
	glog=$(mktemp -t umbral_guard_log)
	"$@" > >(tee $glog) 2>&1 &
else
	"$@" &
fi
pid=$!
# Killed from outside (the caller's timeout, Ctrl-C, a closed terminal), the guard takes its run down with it instead of leaving it
# alive with no watchdog and a claimed slot (zsh runs no EXIT trap when TERM kills it, and a background job ignores SIGINT; 9 Dec).
trap 'procs_now=($(tree $pid)); kill -TERM $procs_now 2>/dev/null; sleep 1; kill -9 $procs_now 2>/dev/null; exit 143' TERM INT HUP
page=$(pagesize)
started=$(date +%s)
win_t=$started
win_cpu=0
idle_since=$started
GUARD_IDLE_PCT=${GUARD_IDLE_PCT:-5}      ## under this share of one core over 10 s windows, for GUARD_IDLE_S, is a hang
while kill -0 $pid 2>/dev/null; do
	procs=($(tree $pid))
	now=$(date +%s)
	# CPU seconds of the run and everything under it; a 10 s window under GUARD_IDLE_PCT of one core counts as idle (26 Nov: a
	# cache-loading capture hung at 1-2 % CPU with a grey window, which the old any-tick-counts check never caught)
	cpu_s=$(ps -o time= -p ${(j:,:)procs} 2>/dev/null | awk -F: '{ t = 0; for (i = 1; i <= NF; i++) t = t * 60 + $i; s += t } END { printf "%.2f", s }')
	if [ $((now - win_t)) -ge 10 ]; then
		if awk -v a=$cpu_s -v b=$win_cpu -v d=$((now - win_t)) -v p=$GUARD_IDLE_PCT 'BEGIN {exit !((a - b) > d * p / 100.0)}'; then idle_since=$now; fi
		win_t=$now; win_cpu=$cpu_s
	fi
	rss_kb=0
	for p in $procs; do
		r=$(ps -o rss= -p $p 2>/dev/null | tr -d ' ')
		[ -n "$r" ] && rss_kb=$((rss_kb + r))
	done
	free_pages=$(vm_stat | awk '/Pages free/ {gsub("\\.","",$3); f=$3} /Pages inactive/ {gsub("\\.","",$3); i=$3} END {print f + i}')
	free_gb=$(echo "$free_pages $page" | awk '{printf "%.2f", $1 * $2 / 1073741824}')
	level=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null)     # 1 normal, 2 warn, 4 critical
	reason=""
	# machine-wide limits (the lines down to the free check) stop only the NEWEST guarded run, so a capture 20 minutes in is not
	# thrown away for a bake that started a second ago; when that is not enough, the next newest goes a second later
	newest=$(for d in $SLOTDIR/slot_*(N); do [ -f $d/pid ] && echo "$(stat -f %m $d/pid) $d"; done | sort -k1,1n -k2,2 | tail -1 | cut -d' ' -f2)
	all_kb=$(ps -axo rss=,comm= | awk 'tolower($0) ~ /blender/ {s += $1} END {print s + 0}')
	if [ $all_kb -gt $((GUARD_TOTAL_GB * 1048576)) ]; then reason="all Blender processes $((all_kb / 1024)) MB over ${GUARD_TOTAL_GB} GB (half the RAM)"; fi
	heavy_kb=$(ps -axo rss=,comm= | awk 'tolower($0) ~ /blender|godot/ {s += $1} END {print s + 0}')
	if [ $heavy_kb -gt $((GUARD_HEAVY_GB * 1048576)) ]; then reason="all Blender and Godot processes $((heavy_kb / 1024)) MB over ${GUARD_HEAVY_GB} GB"; fi
	# pressure: critical (4) kills at once; warn (2) only when it lasts GUARD_WARN_S seconds (a world load spikes it for a moment)
	if [ -n "$level" ] && [ "$level" -ge 4 ]; then reason="macOS memory pressure critical"; fi
	if [ -n "$level" ] && [ "$level" -ge 2 ]; then warn_s=$((warn_s + 1)); else warn_s=0; fi
	if [ $warn_s -ge $GUARD_WARN_S ]; then reason="macOS memory pressure warn for ${warn_s} s"; fi
	if awk -v f=$free_gb -v g=$GUARD_FREE_GB 'BEGIN {exit !(f < g)}'; then reason="free+inactive ${free_gb} GB under ${GUARD_FREE_GB} GB"; fi
	[ -n "$reason" ] && [ -n "$newest" ] && [ "$newest" != "$slot" ] && reason=""
	if [ $rss_kb -gt $((GUARD_RSS_GB * 1048576)) ]; then reason="resident $((rss_kb / 1024)) MB over ${GUARD_RSS_GB} GB"; fi
	if [ $((now - started)) -ge $GUARD_MAX_S ]; then reason="ran over ${GUARD_MAX_S} s"; fi
	if [ -n "$glog" ]; then
		bad=$(grep -aE -m1 "$GUARD_ERR_RE" $glog)      # the whole log each second: an offset scan skipped bytes and split lines (9 Dec)
		[ -n "$bad" ] && reason="script error in the run: ${bad[1,160]}"
	fi
	if [ $((now - idle_since)) -ge $GUARD_IDLE_S ]; then reason="hung: under ${GUARD_IDLE_PCT} % CPU for $((now - idle_since)) s"; fi
	if [ -n "$reason" ]; then
		echo "GUARD killed $* ($reason)" >&2
		# asked to quit first (SIGTERM, up to 3 s) so the GPU driver and Metal tear the process down cleanly: on 25-26 Nov wired
		# memory crept from ~10 to 14.7 GB over dozens of instant kills and only a restart gave it back. Critical pressure and a
		# hang still go at once.
		case "$reason" in
			*critical*|hung*) ;;
			*)
				kill -TERM ${procs[@]} 2>/dev/null
				for _ in 1 2 3 4 5 6; do kill -0 $pid 2>/dev/null || break; sleep 0.5; done
				;;
		esac
		kill -9 ${procs[@]} 2>/dev/null
		wait $pid 2>/dev/null
		[ -n "$glog" ] && rm -f $glog
		exit 137
	fi
	sleep 1
done
wait $pid
rc=$?
if [ -n "$glog" ]; then
	sleep 0.5      # the tee drains its last lines
	bad=$(grep -aE -m1 "$GUARD_ERR_RE" $glog)      # Godot exits 0 after a script error: a run that logged one and quit within a second still failed
	[ -n "$bad" ] && { echo "GUARD: script error in the run: ${bad[1,160]}" >&2; rc=137; }
	rm -f $glog
fi
exit $rc
