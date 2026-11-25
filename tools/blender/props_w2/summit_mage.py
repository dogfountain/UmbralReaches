"""THE SUMMIT MAGE (wave 2): the monument on the summit deck, rebuilt in Blender (the old art/models/summit_mage.glb was a
blocky robe on a bent stick and failed the asset bar; mage_statue.gd drew it from CreatureMesh lumps).

A weathered stone mage, hooded, long-bearded, in a heavy robe with a mantle falling down his back; his right hand grips a
staff whose claw head holds a living orb, his left is held out open over the stair in a casting gesture. Octagonal
pedestal of dressed stone, mouldings top and foot, a band of cut runes that glow cold blue, candles burnt down on its step.

Modelled as one signed-distance sculpture (quad_sdf.py: smooth unions, no lumps stuck on), meshed at 1 cm, folds, beard
strands, tooling and weathering displaced, then baked down onto a 20k-triangle game mesh at 2K (albedo, normal, AO /
roughness): a hero. Figure 5.3 m to the hood's peak (the old 3.86 x 1.45), feet at 1.55 (the pedestal's top).
Frame: Blender, the figure faces +Y (Godot -Z: mage_statue.gd's own frame), its right hand (the staff) at +X.

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/summit_mage.py -- --stage high|bake|export [--review DIR]
"""
import bpy
import bmesh
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import numpy as np
from mathutils import Vector, Matrix
import w2_lib as L
import quad_sdf as Q

S = 2.72                    # human units (a 1.95 m man) -> metres
PED_H = 1.55
NAME = "summit_mage"
STAGE = L.arg("--stage", "high")
REVIEW = L.arg("--review", "")
STAFF = (0.34, 0.31)        # x, y of the staff (human units): clear of the hem (it ran inside the robe near the ground)
ORB = (0.34, 0.31, 2.16)


def field():
    F = Q.Field()
    E, RC, B = Q.Ell, Q.RoundCone, Q.Box
    # the robe: a long flared body, the hem wider at the front where it breaks over the feet
    F.add(Q.Loft([(0.0, 0, 0.02, 0.43, 0.38, 0.39), (0.25, 0, 0.01, 0.37, 0.31, 0.33), (0.7, 0, 0.0, 0.29, 0.22, 0.23),
                  (1.05, 0, 0.0, 0.215, 0.155, 0.16), (1.3, 0, 0.0, 0.245, 0.15, 0.17), (1.47, 0, -0.01, 0.255, 0.13, 0.14),
                  (1.55, 0, -0.01, 0.13, 0.09, 0.09)], step=0.004, ex=2.2), k=0.02, tag="robe")
    # the mantle: heavy, falling down the back nearly to the ground, open at the front
    F.add(Q.Loft([(0.06, 0, -0.06, 0.45, 0.06, 0.44), (0.5, 0, -0.04, 0.39, 0.07, 0.36), (1.0, 0, -0.02, 0.32, 0.09, 0.26),
                  (1.38, 0, -0.01, 0.31, 0.12, 0.2), (1.52, 0, 0.0, 0.29, 0.13, 0.16), (1.62, 0, 0.0, 0.16, 0.1, 0.12)],
                 step=0.004, ex=2.0), k=0.03, tag="mantle")
    # the hood, deep and heavy, its point falling back, a thick rolled rim framing the face
    F.add(E((0, -0.01, 1.74), (0.175, 0.19, 0.185)), k=0.05, tag="hood")
    F.add(RC((0, -0.06, 1.82), (0, -0.21, 1.9), 0.12, 0.035), k=0.05, tag="hood")
    F.add(RC((0, -0.21, 1.9), (0, -0.31, 1.8), 0.035, 0.012), k=0.03, tag="hood")
    F.sub(E((0, 0.16, 1.7), (0.112, 0.13, 0.142)), k=0.02)
    rim = [(0.124 * math.cos(t), 0.16 - 0.035 * abs(math.cos(t)), 1.71 + 0.155 * math.sin(t))
           for t in np.linspace(-0.45 * math.pi, 1.45 * math.pi, 15)]
    for j in range(len(rim) - 1):
        F.add(RC(rim[j], rim[j + 1], 0.024, 0.024), k=0.03, tag="hood")
    # the face, brought forward to the hood's mouth so the orb and the runes light it: a gaunt old face cut deep (heavy brow
    # ridge, sunken eyes under it, a long hooked nose, high cheekbones over hollow cheeks), the beard pouring out of it
    F.add(E((0, 0.08, 1.69), (0.082, 0.092, 0.112)), k=0.015, tag="face")
    F.add(RC((0, 0.158, 1.742), (0, 0.205, 1.672), 0.016, 0.024), k=0.012, tag="face")                   # the nose
    F.add(E((0, 0.2, 1.676), (0.022, 0.018, 0.016)), k=0.01, tag="face")                                 # its hooked tip
    for s in (-1, 1):
        F.sub(E((s * 0.036, 0.162, 1.722), (0.022, 0.016, 0.014)), k=0.012)                             # eye sockets, deep
        F.sub(E((s * 0.002, 0.17, 1.752), (0.007, 0.012, 0.012)), k=0.006)                               # the furrow between the brows
        F.add(E((s * 0.035, 0.146, 1.722), (0.013, 0.009, 0.009)), k=0.006, tag="face")                   # the eyes, half shut
        # the brows: heavy, drawn down at the nose, wrapping round the face (one bar across read as a hat's brim)
        F.add(E((s * 0.036, 0.153, 1.748), (0.023, 0.013, 0.012), (0, s * 0.3, -s * 0.4)), k=0.011, tag="face")
        F.add(E((s * 0.045, 0.148, 1.697), (0.019, 0.013, 0.013)), k=0.012, tag="face")                    # cheekbones
        F.sub(E((s * 0.058, 0.165, 1.662), (0.018, 0.014, 0.02)), k=0.014)                              # the hollows under them
        F.add(E((s * 0.018, 0.192, 1.668), (0.014, 0.012, 0.011)), k=0.006, tag="face")                   # nostril wings
        F.add(RC((s * 0.012, 0.2, 1.656), (s * 0.06, 0.185, 1.634), 0.013, 0.009), k=0.008, tag="beard")   # moustache
        F.add(RC((s * 0.06, 0.185, 1.634), (s * 0.072, 0.17, 1.575), 0.009, 0.005), k=0.008, tag="beard")
    # the beard: broad at the jaw, long, forked at the end, lying on the chest
    # (it starts under the nose, at the mouth: begun at the cheekbones it buried the whole face and left a brow on a pillar)
    F.add(RC((0, 0.135, 1.6), (0, 0.19, 1.42), 0.066, 0.05, flat=0.55, n=(0, 1, 0)), k=0.025, tag="beard")
    F.add(RC((0, 0.17, 1.42), (0.02, 0.2, 1.25), 0.05, 0.02, flat=0.6, n=(0, 1, 0)), k=0.02, tag="beard")
    F.add(RC((0, 0.17, 1.42), (-0.03, 0.195, 1.27), 0.045, 0.018, flat=0.6, n=(0, 1, 0)), k=0.02, tag="beard")
    # a girdle of knotted cord, a clasp at the mantle's throat, a tome on a strap at the hip
    for i in range(16):
        a0, a1 = math.tau * i / 16, math.tau * (i + 1) / 16
        F.add(RC((math.sin(a0) * 0.225, math.cos(a0) * 0.168, 1.07), (math.sin(a1) * 0.225, math.cos(a1) * 0.168, 1.07), 0.022, 0.022), k=0.01, tag="cord")
    F.add(RC((0.05, 0.17, 1.07), (0.07, 0.2, 0.8), 0.016, 0.012), k=0.01, tag="cord")
    F.add(RC((0.02, 0.17, 1.07), (0.0, 0.19, 0.86), 0.016, 0.012), k=0.01, tag="cord")
    F.add(E((0, 0.155, 1.53), (0.04, 0.02, 0.04)), k=0.01, tag="clasp")
    F.add(B((-0.25, 0.04, 0.93), (0.035, 0.085, 0.11), 0.01, (0, 0, 0.35)), k=0.015, tag="tome")
    # the staff arm (right, +x): the sleeve down to the elbow, the forearm up, a belled cuff, the fist round the staff
    sx, sy = STAFF
    F.add(RC((0.21, 0.0, 1.48), (0.3, 0.03, 1.22), 0.085, 0.08), k=0.04, tag="sleeve")
    # the forearm's sleeve widening to a bell, hollowed so its mouth is open (cloth with a thickness: left solid, its end was a
    # ball), the wrist and fist coming out of it; under the mouth the heavy cloth falls in a broad slab to a blunt point
    F.add(RC((0.3, 0.03, 1.22), (0.33, 0.21, 1.32), 0.08, 0.11), k=0.02, tag="sleeve")
    F.add(RC((0.31, 0.08, 1.19), (0.335, 0.19, 1.03), 0.08, 0.045, flat=0.45, n=(1, 0, 0)), k=0.03, tag="sleeve")
    F.sub(RC((0.333, 0.227, 1.329), (0.35, 0.331, 1.387), 0.08, 0.09), k=0.008)
    F.add(RC((0.33, 0.2, 1.32), (sx, sy - 0.01, 1.355), 0.05, 0.042), k=0.012, tag="hand")
    F.add(E((sx, sy, 1.36), (0.045, 0.048, 0.055)), k=0.01, tag="hand")
    for i in range(4):
        F.add(RC((sx + 0.035, sy - 0.03, 1.39 - 0.023 * i), (sx + 0.03, sy + 0.035, 1.385 - 0.023 * i), 0.012, 0.011), k=0.006, tag="hand")
    F.add(RC((sx - 0.035, sy - 0.02, 1.39), (sx - 0.02, sy + 0.035, 1.4), 0.013, 0.011), k=0.006, tag="hand")
    # the staff: shaft, knots, and the claw head (four talons curling round the orb)
    F.add(RC((sx, sy, 0.0), (sx, sy, 2.02), 0.026, 0.021), k=0.004, tag="staff")
    for z in (0.5, 1.0, 1.6, 1.95):
        F.add(E((sx, sy, z), (0.032, 0.032, 0.024)), k=0.008, tag="staff")
    ox, oy, oz = ORB
    for k in range(4):
        a = math.tau * k / 4 + 0.4
        o = np.array((math.cos(a), math.sin(a), 0.0))
        pts = [np.array((sx, sy, 2.0)) + o * 0.015, np.array((ox, oy, oz - 0.08)) + o * 0.07, np.array((ox, oy, oz)) + o * 0.085,
               np.array((ox, oy, oz + 0.07)) + o * 0.045]
        rr = (0.022, 0.017, 0.012, 0.004)
        for j in range(3):
            F.add(RC(tuple(pts[j]), tuple(pts[j + 1]), rr[j], rr[j + 1]), k=0.006, tag="staff")
    # the casting arm (left, -x): out and forward over the stair, the sleeve falling from the forearm, the palm open
    F.add(RC((-0.21, 0.0, 1.48), (-0.33, 0.12, 1.3), 0.085, 0.08), k=0.04, tag="sleeve")
    F.add(RC((-0.33, 0.12, 1.3), (-0.355, 0.33, 1.38), 0.08, 0.11), k=0.02, tag="sleeve")
    F.add(RC((-0.335, 0.17, 1.27), (-0.35, 0.3, 1.09), 0.08, 0.045, flat=0.45, n=(1, 0, 0)), k=0.03, tag="sleeve")   # its hang
    F.sub(RC((-0.358, 0.352, 1.388), (-0.37, 0.46, 1.43), 0.08, 0.09), k=0.008)
    px, py, pz = -0.37, 0.43, 1.41
    F.add(RC((-0.352, 0.32, 1.378), (px, py - 0.03, pz), 0.05, 0.03), k=0.012, tag="hand")             # the wrist
    F.add(E((px, py, pz), (0.045, 0.05, 0.016), (-0.5, 0, 0)), k=0.01, tag="hand")
    for f in range(4):
        fx = px - 0.03 + 0.02 * f
        F.add(RC((fx, py + 0.04, pz + 0.02), (fx - 0.004 * (f - 1.5), py + 0.095, pz + 0.05 - 0.004 * abs(f - 1.5)), 0.01, 0.007), k=0.005, tag="hand")
    F.add(RC((px + 0.04, py, pz), (px + 0.075, py + 0.04, pz + 0.035), 0.012, 0.008), k=0.005, tag="hand")
    # the toes of his boots, under the hem's break
    for s in (-1, 1):
        F.add(E((s * 0.09, 0.36, 0.04), (0.05, 0.085, 0.04)), k=0.02, tag="boot")
    return F


def displace(V, Nn, F):
    """Folds (robe, mantle, sleeves), beard strands, tooled stone and weathering, along the normals (human units)."""
    tags = {t: F.tag_dist(V, t) for t in ("robe", "mantle", "sleeve", "beard", "hood", "face", "hand", "staff")}
    near = {t: np.clip(1.0 - np.abs(d) / 0.012, 0.0, 1.0) for t, d in tags.items()}
    z = V[:, 2]
    ang = np.arctan2(V[:, 0], V[:, 1])
    warp = Q.fbm(V * np.array([1.0, 1.0, 0.25], dtype=np.float32), 3.0, 3, seed=4) - 0.5
    # long vertical folds, deepening toward the hem, broken by the noise so no two are the same
    folds = np.sin(ang * 11.0 + warp * 5.0) * 0.5 + 0.5
    folds = folds ** 1.6
    hem = np.clip(1.0 - z / 1.3, 0.0, 1.0)
    d = (near["robe"] + near["mantle"] * 1.2) * (folds - 0.4) * (0.01 + 0.032 * hem)
    # the sleeves' folds run round the arm
    sf = np.sin((V[:, 0] * 26.0 + V[:, 2] * 19.0 + V[:, 1] * 9.0) + warp * 4.0)
    d += near["sleeve"] * (np.abs(sf) - 0.45) * 0.018
    # the hood: a few soft gathers
    d += near["hood"] * np.sin(ang * 7.0 + V[:, 2] * 20.0 + warp * 3.0) * 0.004
    # the beard: strands, long and wavy, running down
    st = np.sin(V[:, 0] * 260.0 + np.sin(V[:, 2] * 30.0) * 2.0 + warp * 6.0)
    d += near["beard"] * (np.abs(st) - 0.5) * 0.006
    # tooling and weathering everywhere: pitted, a little eroded on what faces up
    pits = Q.fbm(V, 60.0, 3, seed=9) - 0.5
    d += pits * 0.0022
    up = np.clip(Nn[:, 2], 0.0, 1.0)
    d -= up * (Q.fbm(V, 14.0, 2, seed=2) ** 2) * 0.004
    return V + Nn * d[:, None]


def vertex_normals(V, quads):
    N = np.zeros_like(V)
    a, b, c, dd = (V[quads[:, i]] for i in range(4))
    fn = np.cross(c - a, dd - b)
    for i in range(4):
        np.add.at(N, quads[:, i], fn)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    return N


def colours(V, Nn, F):
    """Stone tone in the high's vertex colour: pale granite, dark in the hollows, emerald moss and teal lichen where the
    rain sits, rust-dark streaks down the robe from the rain, the face and hands paler (polished by pilgrims)."""
    cav = Q.fbm(V, 25.0, 2, seed=3)
    tone = 0.78 + 0.22 * Q.fbm(V, 3.0, 3, seed=7)
    up = np.clip(Nn[:, 2], 0.0, 1.0)
    moss = np.clip((Q.fbm(V, 5.0, 3, seed=11) - 0.45) * 4.0, 0.0, 1.0) * (0.25 + 0.75 * up)
    moss *= np.clip(1.4 - V[:, 2] / 1.4, 0.2, 1.0)
    lich = np.clip((Q.fbm(V, 11.0, 2, seed=13) - 0.6) * 5.0, 0.0, 1.0)
    streak = np.clip((Q.fbm(V * np.array([6.0, 6.0, 0.4], dtype=np.float32), 1.0, 3, seed=17) - 0.5) * 3.0, 0, 1) * (1 - up)
    polish = np.clip(1.0 - np.minimum(np.abs(F.tag_dist(V, "face")), np.abs(F.tag_dist(V, "hand"))) / 0.03, 0, 1)
    base = np.stack([0.6, 0.6, 0.62]) * tone[:, None] * (0.8 + 0.2 * cav[:, None])
    base = base * (1.0 - streak[:, None] * 0.35)
    base = base + polish[:, None] * 0.08
    base = base * (1 - moss[:, None]) + np.array([0.12, 0.27, 0.13]) * moss[:, None]
    base = base * (1 - lich[:, None] * 0.6) + np.array([0.28, 0.45, 0.43]) * lich[:, None] * 0.6
    return np.clip(base, 0.0, 1.0)


def stage_high():
    L.reset()
    F = field()
    V, quads = Q.mesh(F, voxel=0.0052, relax=3)
    Nn = vertex_normals(V, quads)
    V = displace(V, Nn, F).astype(np.float32)
    Nn = vertex_normals(V, quads)
    C = colours(V, Nn, F)
    Vm = V * S + np.array([0.0, 0.0, PED_H], dtype=np.float32)
    me = bpy.data.meshes.new("mage_high")
    me.from_pydata(Vm.tolist(), [], quads.tolist())
    me.validate()
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", np.concatenate([C, np.ones((len(C), 1))], 1).astype(np.float32).ravel())
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new("mage_high", me)
    bpy.context.scene.collection.objects.link(ob)
    print("HIGH verts", len(Vm), "quads", len(quads))
    L.save_blend(NAME + "_high")


def high_material(ob):
    """The high's stone: the hewn set, box-projected at a 0.8 m tile, under its vertex colour; roughness from the set."""
    m = bpy.data.materials.new("mage_stone_high")
    m.use_nodes = True
    nt = m.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.25, 1.25, 1.25)
    nt.links.new(tc.outputs["Object"], mp.inputs[0])
    imgs = {}
    for k, nc in (("albedo", False), ("normal", True), ("orm", True)):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = L._img(os.path.join(L.R37, "r37_hewn_%s.png" % k), nc)
        t.projection = 'BOX'
        t.projection_blend = 0.3
        nt.links.new(mp.outputs[0], t.inputs[0])
        imgs[k] = t
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = 'RGBA'
    mix.blend_type = 'MULTIPLY'
    mix.inputs[0].default_value = 1.0
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs[1].default_value = 0.6                        # the set's own colour, softened under the tone
    nt.links.new(imgs["albedo"].outputs[0], gam.inputs[0])
    nt.links.new(gam.outputs[0], mix.inputs[6])
    nt.links.new(vc.outputs[0], mix.inputs[7])
    nt.links.new(mix.outputs[2], bs.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(imgs["orm"].outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], bs.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs[0].default_value = 0.5
    nt.links.new(imgs["normal"].outputs[0], nm.inputs[1])
    nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    bs.inputs["Emission Strength"].default_value = 0.0
    ob.data.materials.clear()
    ob.data.materials.append(m)


def stage_bake():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(L.BLEND, NAME + "_high.blend"))
    hi = bpy.data.objects["mage_high"]
    high_material(hi)
    lo = hi.copy()
    lo.data = hi.data.copy()
    lo.name = "Figure__w2b_" + NAME
    bpy.context.scene.collection.objects.link(lo)
    md = lo.modifiers.new("dec", 'DECIMATE')
    md.ratio = 22000.0 / max(len(hi.data.polygons) * 2, 1)
    bpy.ops.object.select_all(action='DESELECT')
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.modifier_apply(modifier=md.name)
    while lo.data.color_attributes:
        lo.data.color_attributes.remove(lo.data.color_attributes[0])
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.6)
    try:
        bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    except Exception as e:
        print("pack", e)
    bpy.ops.object.mode_set(mode='OBJECT')
    print("LOW tris", L.tris(lo))
    L.bake_set(lo, [hi], NAME, size=2048, samples=12, cage=0.05)
    bpy.data.objects.remove(hi)
    L.save_blend(NAME + "_low")


# --- the pedestal, the runes, the candles, the orb (game geometry, tiling sets) -----------------------------------
def octagon(P, key, r0, r1, z0, z1, rot=math.pi / 8):
    ring0 = [Vector((math.cos(rot + math.tau * i / 8) * r0, math.sin(rot + math.tau * i / 8) * r0, z0)) for i in range(8)]
    ring1 = [Vector((math.cos(rot + math.tau * i / 8) * r1, math.sin(rot + math.tau * i / 8) * r1, z1)) for i in range(8)]
    L.ring_loft(P, key, [ring0, ring1])


def pedestal(P):
    st = "w2s_hewn"
    # a plinth of four courses under the shaft, each with a chamfered lip, then a cornice the figure stands on
    octagon(P, st, 1.78, 1.78, -0.3, 0.12)
    octagon(P, st, 1.78, 1.7, 0.12, 0.22)
    octagon(P, st, 1.56, 1.56, 0.22, 0.36)
    octagon(P, st, 1.56, 1.46, 0.36, 0.42)
    octagon(P, st, 1.22, 1.2, 0.42, 1.28)
    octagon(P, st, 1.3, 1.36, 1.28, 1.36)
    octagon(P, st, 1.36, 1.36, 1.36, 1.46)
    octagon(P, st, 1.36, 1.3, 1.46, PED_H)
    # the rune band: on each face of the shaft a sunk panel and three cut runes burning cold in it
    for i in range(8):
        a = math.pi / 8 + math.tau * (i + 0.5) / 8
        n = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-n.y, n.x, 0))
        apo = 1.21 * math.cos(math.pi / 8)
        c = n * apo
        R = Matrix((t, n, Vector((0, 0, 1)))).transposed()
        L.box(P, "w2s_hewn", c + n * 0.012 + Vector((0, 0, 0.86)), (0.74, 0.03, 0.06), R)
        L.box(P, "w2s_hewn", c + n * 0.012 + Vector((0, 0, 0.5)), (0.74, 0.03, 0.05), R)
        for k in range(3):
            x = (k - 1) * 0.22
            seed = i * 3 + k
            base = c + t * x + n * 0.004 + Vector((0, 0, 0.68))
            strokes = [((0, -0.1), (0, 0.1))]
            if seed % 3 == 0:
                strokes += [((0, 0.1), (0.06, 0.03)), ((0, 0.0), (-0.06, -0.06))]
            elif seed % 3 == 1:
                strokes += [((-0.06, 0.1), (0.06, -0.02)), ((0, -0.04), (0.06, -0.1))]
            else:
                strokes += [((0, 0.04), (0.06, 0.1)), ((0, 0.04), (-0.06, 0.1)), ((-0.04, -0.1), (0.04, -0.1))]
            for (ax, ay), (bx, by) in strokes:
                a3 = base + t * ax + Vector((0, 0, ay))
                b3 = base + t * bx + Vector((0, 0, by))
                L.beam(P, "w2e_rune", a3, b3, 0.022, 0.012, up=n)


def candles(P):
    rng = np.random.default_rng(808)
    for i in range(8):
        a = math.tau * i / 8 + math.pi / 8
        for k in range(3):
            r = 1.62 + rng.uniform(-0.06, 0.06)
            aa = a + rng.uniform(-0.14, 0.14)
            c = Vector((math.cos(aa) * r, math.sin(aa) * r, 0.22))
            h = (0.1, 0.17, 0.26)[k] * rng.uniform(0.8, 1.2)
            rad = rng.uniform(0.025, 0.038)
            L.cyl(P, "w2s_wax", c, c + Vector((0, 0, h)), rad, rad * 0.9, seg=8)
            # the melt: a puddle at the foot and a run down the side
            L.cyl(P, "w2s_wax", c - Vector((0, 0, 0.004)), c + Vector((0, 0, 0.012)), rad * 1.9, rad * 1.5, seg=9)
            L.tube(P, "w2s_wax", [c + Vector((rad * 0.8, 0, h - 0.01)), c + Vector((rad * 1.05, 0, h * 0.5)), c + Vector((rad * 1.1, 0, 0.02))],
                   [0.008, 0.007, 0.006], sides=5)
            tip = c + Vector((0, 0, h + 0.004))
            L.cyl(P, "w2s_iron", tip, tip + Vector((0, 0, 0.018)), 0.0025, 0.002, seg=4)
            # the flame: a small teardrop of light
            fl = [tip + Vector((0, 0, 0.018)), tip + Vector((0, 0, 0.04)), tip + Vector((0, 0, 0.075)), tip + Vector((0, 0, 0.1))]
            L.tube(P, "w2e_flame", fl, [0.006, 0.014, 0.01, 0.001], sides=6)


def orb(P):
    ox, oy, oz = ORB
    c = Vector((ox * S, oy * S, oz * S + PED_H))
    bm = P.of("w2e_orb")
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.19, matrix=Matrix.Translation(c))
    return c


def stage_export():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(L.BLEND, NAME + "_low.blend"))
    fig = bpy.data.objects["Figure__w2b_" + NAME]
    P = L.Parts()
    pedestal(P)
    candles(P)
    objs = L.finish(P, "Pedestal")
    Po = L.Parts()
    oc = orb(Po)
    orb_objs = L.finish(Po, "Orb")
    orb_obj = orb_objs[0]
    orb_obj.name = "Orb"
    me = orb_obj.data
    me.transform(Matrix.Translation(-oc))
    orb_obj.location = oc
    L.vertex_ao(objs, samples=16, dist=0.8)
    lod = L.lods([fig] + [o for o in objs if "w2s_hewn" in o.name], ratios=(0.4, 0.12), min_tris=400)
    all_objs = [fig] + objs + [orb_obj] + lod
    L.export(all_objs, os.path.join(L.MODELS, NAME + ".glb"), NAME, fix=False)
    L.save_blend(NAME)
    if REVIEW:
        fc = Vector((0, 0, 4.2))
        L.review(NAME, REVIEW, [
            ((7.5, 9.5, 3.2), (0, 0, 3.6), 40), ((-6.0, 8.0, 1.0), (0, 0, 4.0), 35), ((3.0, -9.0, 4.0), (0, 0, 3.4), 40),
            ((1.2, 3.2, 5.6), (0, 0.3, 6.0), 45), ((-1.6, 2.6, 4.4), (-0.9, 1.1, 5.4), 50), ((1.5, 3.0, 1.0), (0.4, 1.0, 0.7), 35),
            ((0.7, 2.9, 6.5), (0.0, 0.42, 6.2), 70)],
            size=(1280, 720), samples=48,
            warm=[((0.0, 2.2, 0.6), 30.0),
                  # the game's two cold lights (mage_statue.gd): the orb in the claw and the rune band's glow from the pedestal's front
                  ((ORB[0] * S, ORB[1] * S, PED_H + ORB[2] * S), 60.0, (0.55, 0.7, 1.0)), ((0.0, 1.9, PED_H + 0.3), 90.0, (0.45, 0.62, 1.0))],
            moon=0.35)


if __name__ == "__main__":
    {"high": stage_high, "bake": stage_bake, "export": stage_export}[STAGE]()
