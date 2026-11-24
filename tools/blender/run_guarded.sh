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
"$@" &
pid=$!
page=$(pagesize)
while kill -0 $pid 2>/dev/null; do
	rss_kb=0
	for p in $pid $(pgrep -P $pid); do
		r=$(ps -o rss= -p $p 2>/dev/null | tr -d ' ')
		[ -n "$r" ] && rss_kb=$((rss_kb + r))
	done
	free_pages=$(vm_stat | awk '/Pages free/ {gsub("\\.","",$3); f=$3} /Pages inactive/ {gsub("\\.","",$3); i=$3} END {print f + i}')
	free_gb=$(echo "$free_pages $page" | awk '{printf "%.2f", $1 * $2 / 1073741824}')
	level=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null)     # 1 normal, 2 warn, 4 critical
	reason=""
	if [ $rss_kb -gt $((GUARD_RSS_GB * 1048576)) ]; then reason="resident $((rss_kb / 1024)) MB over ${GUARD_RSS_GB} GB"; fi
	all_kb=$(ps -axo rss=,comm= | awk 'tolower($0) ~ /blender/ {s += $1} END {print s + 0}')
	if [ $all_kb -gt $((GUARD_TOTAL_GB * 1048576)) ]; then reason="all Blender processes $((all_kb / 1024)) MB over ${GUARD_TOTAL_GB} GB (half the RAM)"; fi
	if [ -n "$level" ] && [ "$level" -ge 2 ]; then reason="macOS memory pressure level $level"; fi
	if awk -v f=$free_gb -v g=$GUARD_FREE_GB 'BEGIN {exit !(f < g)}'; then reason="free+inactive ${free_gb} GB under ${GUARD_FREE_GB} GB"; fi
	if [ -n "$reason" ]; then
		echo "GUARD killed $* ($reason)" >&2
		pkill -9 -P $pid 2>/dev/null
		kill -9 $pid 2>/dev/null
		wait $pid 2>/dev/null
		exit 137
	fi
	sleep 1
done
wait $pid
