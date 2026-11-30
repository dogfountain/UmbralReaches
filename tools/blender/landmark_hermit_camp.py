"""THE HERMIT'S CAMP on the Falling Mountain's plunge pool (core/world/realm/landmarks/falling_mountain.gd _camp; the assets audit,
30 Nov: art/models/landmarks/hermit_camp.glb was never authored, so the camp was a fire and an inscription).

  tools/blender/run.sh landmark_hermit_camp.py -- [--preview DIR]

  art/models/landmarks/hermit_camp.glb   origin at the fire's middle on the ground (the game lays its own fire there: k.fire); a 6 x 6 m
                                         flat: a ring of dressed stones round the fire, a tripod over it with a pot on a chain, a
                                         lean-to of poles and a hide behind it (+ a bedroll under it), a log seat, a woodpile, a
                                         drying frame hung with strips, a flat stone the hermit eats from; collision `hermit_camp-colonly`
                                         (the seat, the stone, the woodpile, the lean-to's posts; the ring is stepped over)
Frame: Blender (x, y, z) = the game's local (x, -z, y); the lean-to stands at the game's -z (behind the fire as the camp is turned).
Sets: stone (the ring, the table stone: dressed masonry), timber, cloth, iron (WestKit dresses them: west_marches_kit.gd).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: F401
from reach_west_lib import Parts, box, beam, cyl, finish, make_collision, export, preview, reset, MODELS
import reach_west_lib as L

OUT = os.path.join(MODELS, "landmarks")


def build():
    reset()
    rnd = L.rnd_for(5101)
    P = Parts()
    C = Parts()                                           # what the collision is made of (coarse stand-ins)
    L.mason_begin(5101)
    # the ring: eleven dressed stones round the fire, 0.85 m out, a little askew
    for i in range(11):
        a = math.tau * i / 11.0 + rnd.uniform(-0.08, 0.08)
        r = 0.85 + rnd.uniform(-0.05, 0.06)
        s = (rnd.uniform(0.3, 0.42), rnd.uniform(0.22, 0.3), rnd.uniform(0.2, 0.3))
        L.dbox(P, "stone", (math.cos(a) * r, math.sin(a) * r, s[2] * 0.35), s, yaw=a + rnd.uniform(-0.3, 0.3), pitch=rnd.uniform(-0.15, 0.15),
               bevel=0.05, warp=0.03)
    # the flat stone the hermit eats from, and two small ones beside it
    L.dbox(P, "stone", (2.2, -1.5, 0.22), (1.0, 0.75, 0.48), yaw=0.35, bevel=0.08, warp=0.05)
    box(C, "stone", (2.2, -1.5, 0.22), (1.0, 0.75, 0.48), yaw=0.35)
    for (x, y, sz) in ((2.9, -0.8, 0.3), (1.5, -2.2, 0.26)):
        L.dbox(P, "stone", (x, y, sz * 0.4), (sz * 1.3, sz, sz), yaw=rnd.uniform(0.0, 3.0), bevel=0.05, warp=0.04)
    # the tripod over the fire, its chain and the pot
    top = (0.0, 0.0, 1.62)
    for i in range(3):
        a = math.tau * i / 3.0 + 0.4
        beam(P, "timber", (math.cos(a) * 1.15, math.sin(a) * 1.15, -0.05), (top[0] + math.cos(a) * 0.06, top[1] + math.sin(a) * 0.06, top[2] + 0.12),
             0.07)
    beam(P, "iron", (0.0, 0.0, 1.62), (0.0, 0.0, 0.86), 0.025)
    cyl(P, "iron", (0.0, 0.0, 0.52), (0.0, 0.0, 0.84), 0.2, 0.23, seg=12)
    cyl(P, "iron", (0.0, 0.0, 0.84), (0.0, 0.0, 0.87), 0.25, 0.25, seg=12)
    # the lean-to behind (game -z = Blender +y): two forked posts, a ridge pole, rafters to the ground, the hide over them
    yb, yf, ridge = 3.9, 2.3, 1.75
    for x in (-1.5, 1.5):
        beam(P, "timber", (x, yf, -0.1), (x + rnd.uniform(-0.05, 0.05), yf, ridge + 0.15), 0.12)
        beam(P, "timber", (x, yf, ridge + 0.05), (x + 0.12, yf - 0.05, ridge + 0.4), 0.06)        # the fork
        box(C, "timber", (x, yf, ridge * 0.5), (0.2, 0.2, ridge))
    beam(P, "timber", (-1.85, yf, ridge + 0.12), (1.85, yf, ridge + 0.12), 0.1)
    for j in range(6):
        x = -1.6 + 3.2 * j / 5.0
        beam(P, "timber", (x, yf - 0.1, ridge + 0.18), (x + rnd.uniform(-0.1, 0.1), yb, -0.05), 0.06)
    slope = math.atan2(ridge + 0.2, yb - yf)
    ln = math.hypot(ridge + 0.2, yb - yf)
    box(P, "cloth", (0.0, (yf + yb) * 0.5 - 0.02, (ridge + 0.2) * 0.5 + 0.06), (3.5, ln, 0.03), pitch=-slope)        # (+pitch about X raises local +y: the hide falls toward +y)
    for sx in (-1.0, 1.0):                                      # the hide's flaps hanging at the open ends
        box(P, "cloth", (sx * 1.78, yf + 0.55, 0.7), (0.03, 1.0, 1.2), roll=sx * 0.12)
    # the bedroll under it, and a pack beside the bedroll
    cyl(P, "cloth", (-1.1, 3.1, 0.18), (0.9, 3.1, 0.18), 0.17, seg=10)
    cyl(P, "cloth", (-1.1, 3.1, 0.2), (-0.9, 3.1, 0.2), 0.19, seg=10)
    box(P, "cloth", (1.25, 2.85, 0.22), (0.5, 0.35, 0.44), yaw=0.2)
    # the log seat in front of the fire
    cyl(P, "timber", (-1.0, -1.75, 0.2), (1.0, -1.85, 0.21), 0.21, 0.19, seg=10)
    box(C, "timber", (0.0, -1.8, 0.2), (2.0, 0.42, 0.42))
    # the woodpile, split logs stacked against two stakes
    for row in range(3):
        for k in range(4 - row):
            x = 2.35 + (k - (3 - row) * 0.5) * 0.24
            cyl(P, "timber", (x, 0.6, 0.11 + row * 0.2), (x + rnd.uniform(-0.04, 0.04), 1.6, 0.11 + row * 0.2), 0.1, seg=7)
    for y in (0.5, 1.7):
        beam(P, "timber", (2.0, y, -0.1), (2.0, y, 0.85), 0.06)
        beam(P, "timber", (2.8, y, -0.1), (2.8, y, 0.85), 0.06)
    box(C, "timber", (2.4, 1.1, 0.35), (1.0, 1.2, 0.7))
    # the drying frame: two posts and a bar hung with strips (fish, herbs)
    for y in (-1.3, 0.4):
        beam(P, "timber", (-2.5, y, -0.1), (-2.5, y, 1.55), 0.07)
    beam(P, "timber", (-2.5, -1.45, 1.5), (-2.5, 0.55, 1.5), 0.05)
    for j in range(7):
        y = -1.15 + j * 0.25
        h = rnd.uniform(0.35, 0.6)
        box(P, "cloth" if j % 3 else "timber", (-2.5, y, 1.47 - h * 0.5), (0.04, 0.07, h), roll=rnd.uniform(-0.1, 0.1))
    objs = finish(P, "HermitCamp") + L.mason_end("HermitCamp")
    cobjs = finish(C, "HermitCampCol")
    col = make_collision(cobjs, "hermit_camp")
    for o in cobjs:
        bpy.data.objects.remove(o)
    os.makedirs(OUT, exist_ok=True)
    export(objs + [col], os.path.join(OUT, "hermit_camp.glb"), "hermit_camp")
    preview(objs, "hermit_camp", [((6, -7, 4), (0, 0.6, 0.6), 30), ((-5, 6, 3), (0, 1.5, 0.6), 30)])


build()
