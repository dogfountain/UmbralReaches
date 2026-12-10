#!/bin/zsh
# builds cand/final (what install.sh copies into art/models/bosses) from the candidates. usage: assemble.sh [abbot]
cd /private/tmp/claude-501/s/139863617463/scratchpad/agents/FC
export TMPDIR=/private/tmp/claude-501/s/139863617463/scratchpad/tmp FB_DIL=12
PY="/Applications/Blender 5.app/Contents/Resources/5.3/python/bin/python3.13"
C=$PWD/cand/tree; F=$PWD/cand/final
rm -rf $F; mkdir -p $F/ascended_warden $F/anchoress $F/speaking_crown $F/thornwarden $F/bone_abbot
if [ "$1" = "abbot" ]; then
  "$PY" ab_patch_merge.py || exit 1
  FB_GLB=$C/vb_bone_abbot_pre.glb "$PY" fb_fill.py bone_abbot body $PWD/tex_comp/bone_abbot/ $C/bone_abbot/ || exit 1
fi
"$PY" fb_plug.py $C/vb_bone_abbot_pre.glb $F/vb_bone_abbot.glb 0.5 100 0.20 6118 || exit 1
cp $C/vb_anchoress.glb $F/vb_anchoress.glb
cp $C/vb_ascended_warden.glb $F/vb_ascended_warden.glb
for f in $C/ascended_warden/ascended_warden_gear_*; do cp $f $F/ascended_warden/; done
for f in $C/anchoress/anchoress_*; do cp $f $F/anchoress/; done
for f in $C/speaking_crown/speaking_crown_*; do cp $f $F/speaking_crown/; done
for f in $C/thornwarden/thornwarden_gear_*; do cp $f $F/thornwarden/; done
for f in $C/bone_abbot/bone_abbot_*; do cp $f $F/bone_abbot/; done
"$PY" ab_emit_conc.py $F/bone_abbot/bone_abbot_body_emit.jpg
(cd $F && find . -type f | sort | while read f; do echo "$(stat -f %z $f) $(md5 -q $f) $f"; done)
