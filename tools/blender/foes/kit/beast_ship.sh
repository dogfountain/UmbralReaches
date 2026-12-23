#!/usr/bin/env bash
# a finished beast into the repo: run in its folder.  mapfile -t L < <(../kit/beast_ship.sh)   prints the files to commit. Maps keep the shipped pixel sizes.
set -e; K=$(basename $PWD); R=/home/claude/umbralreaches
python3 - $K $R <<'P'
import cv2,sys
k,r=sys.argv[1:3]
for m in('albedo','normal','orm','emit'):
    o=f'{r}/art/textures/grunt_{k}_{m}.png'; old=cv2.imread(o,-1); i=cv2.imread(f'tex/{k}_{m}.webp',-1); i=i[:,:,:3]
    if i.shape[0]>old.shape[0]: i=cv2.resize(i,old.shape[:2][::-1],interpolation=cv2.INTER_AREA)
    assert cv2.imwrite(o,i,[cv2.IMWRITE_PNG_COMPRESSION,9]); print(o[len(r)+1:]); print(m,old.shape,'->',i.shape,file=sys.stderr)
P
cp $K.glb $R/art/models/grunt_$K.glb; mkdir -p $R/tools/blender/foes/$K; cp foe.py $R/tools/blender/foes/$K/foe.py; echo art/models/grunt_$K.glb; echo tools/blender/foes/$K/foe.py
