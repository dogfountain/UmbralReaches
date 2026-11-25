#!/bin/zsh
# Close Metal shader-compiler helpers (MTLCompilerService) left behind by finished Godot and Blender runs. macOS parks one per
# client process and they outlived their runs (25 Nov: 30 of them, up to 417 MB each, some 3 hours old). A helper is closed only
# when it is older than every live Godot and Blender process started by a guarded run (plus a 120 s margin), so a live run's
# helper is never touched; when the owner's own Blender or Godot app is open, helpers older than it are left alone too (they may
# be its). Other apps (Safari, the Claude app) use these helpers too, so only helpers born during one of our runs are touched:
# the first argument is the oldest age to consider, in seconds (run_guarded.sh passes its run's length; by hand it defaults to
# 6 hours). Called by run_guarded.sh when a run ends; safe to run by hand.
maxage=${1:-21600}
secs() {      # ps etime ([[dd-]hh:]mm:ss) to seconds
	echo $1 | awk -F'[-:]' '{ if (NF == 2) print $1 * 60 + $2; else if (NF == 3) print $1 * 3600 + $2 * 60 + $3;
		else print $1 * 86400 + $2 * 3600 + $3 * 60 + $4 }'
}
keep=0              # helpers younger than this (seconds) stay: the oldest live run plus 120 s
floor=0             # helpers older than this stay (the owner's own app)
for line in ${(f)"$(ps -axo pid=,etime=,command= | awk 'tolower($0) ~ /(^| |\/)(godot|blender)( |$)/ && $0 !~ /run_guarded|run_capture|reap_shader/')"}; do
	age=$(secs ${${=line}[2]})
	if [[ "$line" == *Blender.app/Contents/MacOS/Blender && "$line" != *" -b"* ]] || [[ "$line" == *Godot.app* && "$line" != *--path* ]]; then
		[ $age -gt $floor ] && floor=$age
	else
		[ $((age + 120)) -gt $keep ] && keep=$((age + 120))
	fi
done
# with no live run, any helper older than 120 s is stale
[ $keep -eq 0 ] && keep=120
n=0
for line in ${(f)"$(ps -axo pid=,ppid=,etime=,comm= | awk '$4 ~ /MTLCompilerService$/ && $2 == 1')"}; do
	f=(${=line})
	age=$(secs $f[3])
	if [ $age -gt $keep ] && [ $age -le $maxage ] && { [ $floor -eq 0 ] || [ $age -lt $floor ]; }; then kill -9 $f[1] 2>/dev/null && n=$((n + 1)); fi
done
[ $n -gt 0 ] && echo "reaped $n stale shader helpers" >&2
exit 0
