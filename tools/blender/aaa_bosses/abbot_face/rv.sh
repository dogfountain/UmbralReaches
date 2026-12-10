#!/bin/zsh
# usage: rv.sh <log> <script.py> [args after --]   : a guarded Blender run that waits (retries) while the guard refuses or kills for pressure
log=$1; shift
script=$1; shift
cd /Users/luke/Developer/UmbralReaches
for try in 1 2 3 4 5 6; do
  tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --python-exit-code 3 --python $script -- "$@" > $log 2>&1
  rc=$?
  echo "RV EXIT $rc (try $try)" >> $log
  [ $rc -eq 0 ] && break
  grep -q "GUARD killed\|GUARD refused" $log || break
  sleep 20
done
