#!/usr/bin/env bash
# See a foe in the game's own shader, light and clips, in a small project of its own (~20 s, 300 MB, no queue).   run from the foe's folder:
#   ../kit/see.sh out.jpg [glb] [--arch=soldier|shambler] [--shots=clip:0..1:f|s|b|t|p,...] [--zoom=.8] [--scale=1.7] [--maps=<dir>/<prefix or prefix*>]
# default shots: idle front, side, back, portrait; windup_hold, strike, walk, death. A boss or beast with its own clips uses those. --maps: external map sets (<prefix>_albedo.jpg ...; '*' adds the material's name).
set -u; OUT=$1; shift; HERE=$PWD; GLB=$(ls -t *.glb | head -1); [[ $# -gt 0 && $1 != --* ]] && { GLB=$1; shift; }
KIT=/home/claude/foes/kit; W=$HERE/.studio; SHIP=$(cut -d' ' -f1 shipped.txt); N=$(basename $SHIP .glb); KIND=${N#vb_}; KIND=${KIND#grunt_}
[ -d $W ] || cp -r $KIT/studio $W; cp "$GLB" $W/foe.glb; sed "s#^source_file=.*#source_file=\"res://foe.glb\"#; /^uid=/d; /^path/d; /^dest_files/d" $SHIP.import > $W/foe.glb.import; rm -f $W/.godot/imported/foe.glb-*; A=(); 
for a in "$@"; do if [[ $a == --maps=* ]]; then p=${a#--maps=}; mkdir -p $W/maps; cp ${p%\**}* $W/maps/; A+=("--maps=res://maps/$(basename "$p")"); else A+=("$a"); fi; done
python3 - $KIND $W/params.json <<'P'
import re,sys,json
k=sys.argv[1]; R='/home/claude/umbralreaches/core/enemy/'; t=open(R+'grunt_model.gd').read(); m=re.search(r'&"%s": \["res://art/models/grunt_[^"]+", (\{.*?\})\]'%k,t)
if not m: t=open(R+'boss_kit.gd').read(); a={'speaking_crown':'r37_hierarch','anchoress':'r37_anchoress'}.get(k,k); m=re.search(r'&"%s": (\{"rim_col".*?\})'%a,t,re.S)
s=m[1] if m else '{}'; s=re.sub(r'Color\(([^)]*)\)',r'[\1]',s); json.dump(eval(s),open(sys.argv[2],'w')); print('look',k,s[:160])
P
cd $W; export HOME=$W/.home; mkdir -p $HOME; G=/tmp/work/gd/render.sh; timeout 1500 $G --headless --path . --import --quit > import.log 2>&1; grep -E 'ERROR' import.log | head -3
timeout 2400 xvfb-run -a -s '-screen 0 1280x1100x24' $G --path . --rendering-driver vulkan --audio-driver Dummy --resolution 560x700 -- --params=params.json --out=$W/sheet.png "${A[@]}" > run.log 2>&1; grep -E 'STUDIO|SCRIPT ERROR|SHADER ERROR|Parse' run.log | head; cd $HERE; python3 -c "import cv2; i=cv2.imread('$W/sheet.png'); cv2.imwrite('$OUT',i,[1,90]); print('$OUT',i.shape)"
