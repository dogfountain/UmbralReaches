#!/usr/bin/env bash
# before and after of a beast, same shots, labelled: run in its folder (before.glb there).  ../kit/beast_final.sh [shots]
set -e; K=$(basename $PWD); S=${1:-idle:0:f:1.0,idle:0:s:1.0,idle:0:p:.75,air:0:s:1.1}
nice ../kit/see.sh .b.jpg before.glb --maps=/tmp/before_maps/grunt_$K --shots=$S | tail -1; rm -f .studio/maps/*; nice ../kit/see.sh .a.jpg $K.glb --maps=tex/$K --shots=$S | tail -1
python3 - <<'P'
import cv2,numpy as np
o=[]
for f,l in(('.b.jpg','Before'),('.a.jpg','After')): i=cv2.imread(f); cv2.putText(i,l,(24,56),cv2.FONT_HERSHEY_SIMPLEX,1.6,(235,235,235),3,cv2.LINE_AA); o.append(i)
cv2.imwrite('final.jpg',np.vstack(o),[1,88]); print('final.jpg')
P
rm -f .a.jpg .b.jpg
