#!/usr/bin/env bash
# install.sh <kind>  (from anywhere)  puts /home/claude/foes/<kind>/<kind>.glb in the game: copies it over art/models/aaa/<kind>.glb, imports it in a tiny project at
# the same path so Godot writes the new pictures' .import files, removes the old model's leftovers, copies the source to tools/blender/foes/<kind>/. Prints the files to commit.
set -e; K=$1; F=/home/claude/foes; R=/home/claude/umbralreaches; D=art/models/aaa; P=$(mktemp -d /tmp/inst.XXXX); mkdir -p $P/$D $P/.home; [ -f $F/$K/$K.glb ]
printf 'config_version=5\n[application]\nconfig/name="i"\nconfig/features=PackedStringArray("4.7","Forward Plus")\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n' > $P/project.godot
cp $F/$K/$K.glb $P/$D/; cp $R/$D/$K.glb.import $P/$D/; for f in $R/$D/${K}_*.import; do [ -e "$f" ] && cp "$f" $P/$D/; done   # known pictures keep their ids
(cd $P; HOME=$P/.home timeout 1500 /tmp/work/gd/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --import --quit > import.log 2>&1 || true; grep -E '^ERROR|SCRIPT ERROR' import.log | head -5)
ls $P/$D/${K}_* >/dev/null; cd $R; for f in $D/${K}_*; do rm -f "$f"; done; for f in $P/$D/${K}_*; do b=${f%.import}; if [ -e "$b" ] && [ -e "$b.import" ]; then cp "$f" $D/; fi; done; cp $P/$D/$K.glb $P/$D/$K.glb.import $D/
mkdir -p tools/blender/foes/$K; cp $F/$K/foe.py tools/blender/foes/$K/; rm -rf $P
{ echo $D/$K.glb; echo $D/$K.glb.import; echo tools/blender/foes/$K; git status --short -uall -- $D | grep "$D/${K}_" | cut -c4-; } | sort -u
