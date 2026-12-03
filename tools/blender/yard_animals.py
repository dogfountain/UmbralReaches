"""The town yards' penned animals as in-house models (Luke, 30 Nov: "Model them in Blender"). They replace the box figures in
core/world/realm/settlement_yards.gd ("pen": sheep or pigs) and settlement_yards_more.gd (_geese). Static props: drawn as the
kit's MultiMeshes (WonderKit.prop_xf), so no clips and no collider (the box figures had none).

Each animal is built at its game budget (240-380 triangles) from lofted tubes and thin wedges (see "the models" below), the faces
in the lore kit's sets (parts `<Part>__<set>`: wool and feathers on `cloth`; hide, faces, legs, hooves and beaks on `daub`), UVs
wrapped round the body, the colour and a normal-based occlusion baked into the vertex colour (a tone multiplier on the tiling
albedo). reduce_lib.KEEP spares them the export hook's 10x cut. Remodelled live in Blender 5.3 over the MCP on 30 Nov; this
script is the record and rebuilds the same meshes headless. (Exporting from a live Blender 5.x with other scenes in the file:
pass use_active_scene=True, or "selected only" also writes what is selected in the other scenes.)
Pivot at the feet, 1 BU = 1 m, Blender +Y = Godot -Z (the head looks along +Y, as the box figures' heads did along -Z).

  yard_sheep_a    a ewe standing, head up (~1.1 m long, 0.75 m to the poll)
  yard_sheep_b    a ewe grazing, muzzle in the grass
  yard_pig_a      a spotted yard pig standing (~1.2 m long)
  yard_pig_b      the same pig rooting, snout down
  yard_goose_a    a grey farm goose, neck up (~0.75 m tall)
  yard_goose_b    a goose grazing, neck down

  tools/blender/run_guarded.sh tools/blender/run.sh yard_animals.py -- [--only sheep_a,pig_b] [--preview DIR] [--export]
"""
import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import props_stones as ps          # noqa: E402  (Mk, finish, export, preview material)
import lore_props as LP            # noqa: E402  (its sets cloth / thatch / hewn, decimate, preview)
from props_stones import fbm, smooth  # noqa: E402

for _s, _t in (("daub", 0.5),):
    if _s not in ps.SETS:
        ps.SETS.append(_s)
    ps.TILE[_s] = _t
ps.TILE["cloth"] = 0.4

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
DO_EXPORT = "--export" in args
LP.PREVIEW = PREVIEW
if "BLENDER_EEVEE" not in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys():   # Blender 4.2-4.5 names it _NEXT
    import inspect
    exec(inspect.getsource(LP.preview).replace("'BLENDER_EEVEE'", "'BLENDER_EEVEE_NEXT'"), LP.__dict__)

# region tag -> (set, tone tag)
WOOL, FACE, LEG, HOOF, SNOUT, BEAK, FEATHER, HIDE = 30, 31, 32, 33, 34, 35, 36, 37
REGION = {"wool": ("cloth", WOOL), "face": ("daub", FACE), "leg": ("daub", LEG), "hoof": ("daub", HOOF),
          "snout": ("daub", SNOUT), "beak": ("daub", BEAK), "feather": ("cloth", FEATHER), "hide": ("daub", HIDE)}
AO = {}
CUR = {"kind": "sheep"}
_tone0 = ps.tone


def tone(st, co, n, tag, seed, moss_k=1.0):
    if tag < WOOL:
        return _tone0(st, co, n, tag, seed, moss_k)
    off = Vector((seed * 1.3, seed * 0.7, seed * 1.9))
    nz = n.z
    low = 1.0 - smooth(0.05, 0.4, co.z)                 # the muck of the yard on the legs and belly
    if tag == WOOL:
        v = 0.82 + 0.22 * fbm(co * 7.0 + off, 3)
        c = [v * 0.98, v * 1.06, v * 1.3]                # (cloth's albedo is tan: this lands a greasy cream fleece)
        dirt = min(0.6, low * 0.7 + smooth(0.1, -0.7, nz) * 0.35 + smooth(0.3, 0.75, fbm(co * 3.0 + off, 2)) * 0.2)
        c = [c[0] * (1 - dirt) + 0.55 * dirt, c[1] * (1 - dirt) + 0.5 * dirt, c[2] * (1 - dirt) + 0.42 * dirt]
    elif tag in (FACE, LEG):
        v = 0.85 + 0.2 * fbm(co * 9.0 + off, 2)
        c = [v * 0.2, v * 0.16, v * 0.13]
        if tag == LEG:
            c = [x * (1 - 0.3 * low) + 0.05 * low for x in c]
    elif tag == HOOF:
        c = [0.09, 0.08, 0.07]
    elif tag == HIDE:                                    # the pig: an old spotted breed, pale pink-cream with dark blotches, mud below
        v = 0.88 + 0.18 * fbm(co * 6.0 + off, 3)
        c = [v * 1.08, v * 0.86, v * 0.8]
        spot = smooth(0.58, 0.66, fbm(co * 3.4 + off + Vector((3, 1, 0)), 2))
        c = [c[i] * (1 - spot) + (0.2, 0.17, 0.16)[i] * spot for i in range(3)]
        mud = min(0.85, low * 1.1 + smooth(0.0, -0.8, nz) * 0.3)
        c = [c[i] * (1 - mud) + (0.24, 0.18, 0.12)[i] * mud for i in range(3)]
    elif tag == SNOUT:
        c = [0.95, 0.6, 0.58] if CUR["kind"] == "pig" else [0.5, 0.36, 0.34]
    elif tag == BEAK:
        v = 0.95 + 0.12 * fbm(co * 12.0 + off, 2)
        c = [v * 1.15, v * 0.62, v * 0.2]
    else:                                                # FEATHER: a grey farm goose (the greylag's colours), the breast and belly paler,
        v = 0.9 + 0.12 * fbm(co * 10.0 + off, 2)         # the folded wings darker, a white vent under the tail
        c = [v * 0.95, v * 1.0, v * 1.22]                # (on cloth's tan: a cool grey-brown)
        pale = smooth(0.3, 0.12, co.z) * smooth(-0.25, -0.05, co.y) + smooth(0.08, 0.2, co.y) * smooth(0.36, 0.2, co.z) * 0.6
        c = [c[i] * (1 - pale) + (1.3, 1.32, 1.35)[i] * v * pale for i in range(3)]
        wing = smooth(0.06, 0.1, abs(co.x)) * smooth(0.2, 0.3, co.z) * smooth(0.1, -0.05, co.y)
        c = [x * (1 - 0.3 * wing) for x in c]
        vent = smooth(-0.16, -0.26, co.y) * smooth(0.3, 0.2, co.z)
        c = [c[i] * (1 - vent) + 1.35 * vent for i in range(3)]
        c = [x * (1 - 0.2 * smooth(0.12, 0.04, co.z)) for x in c]
    a = AO.get((round(co.x, 3), round(co.y, 3), round(co.z, 3)))
    if a is not None:
        c = [x * (a if tag != BEAK else 0.5 + 0.5 * a) for x in c]
    return tuple(min(1.35, max(0.0, x)) for x in c)


ps.tone = tone


# --- the models ---------------------------------------------------------------------------------------------------
# (second pass, 30 Nov, in the live Blender: the sculpts, cut 10x on export, read as blobs on legs and the pig not at all
# head-on.) Each animal is now built at its game budget from a few lofted tubes, the triangles spent where the silhouette is
# read at 5-15 m in a dark pen: four separate legs, a head standing off the body, ears, the pig's flat snout disc, the goose's
# long neck and orange bill. Built at budget, so the export hook leaves them alone (reduce_lib.KEEP).
V = Vector


def tube(mk, rings, n, tags, lump=0.0, rot=0.0):
    """Loft round `rings` [(centre, rx, rz)], n sides; rx lies along the ring's side axis (world X unless the tube runs along
    X), rz across it. A ring with rx <= 0 is an apex. tags[i] = region of the segment after ring i (one name = all)."""
    if isinstance(tags, str):
        tags = [tags] * (len(rings) - 1)
    loops = []
    prev = None
    for i, (c, rx, rz) in enumerate(rings):
        c = V(c)
        t = (V(rings[min(i + 1, len(rings) - 1)][0]) - V(rings[max(i - 1, 0)][0])).normalized()
        # the side axis carried from ring to ring (parallel transport): a frame chosen afresh at each ring flipped where a neck
        # bends over (W31's scan, 30 Nov: the goose's S-neck had a band of faces turned inside out)
        side = prev if prev is not None else (V((1, 0, 0)) if abs(t.x) < 0.8 else V((0, 1, 0)))
        side = side - t * side.dot(t)
        if side.length < 1e-4:
            side = V((1, 0, 0)) if abs(t.x) < 0.8 else V((0, 1, 0))
            side = side - t * side.dot(t)
        side.normalize()
        prev = side
        up = t.cross(side).normalized()
        if rx <= 0.0:
            loops.append([mk.bm.verts.new(c)])
            continue
        ring = []
        for k in range(n):
            a = math.tau * (k + 0.5) / n + rot
            j = 1.0 + lump * (mk.r.random() - 0.5) * 2.0
            ring.append(mk.bm.verts.new(c + side * (math.cos(a) * rx * j) + up * (math.sin(a) * rz * j)))
        loops.append(ring)
    for i in range(len(loops) - 1):
        st, tg = REGION[tags[i]]
        a, b = loops[i], loops[i + 1]
        for k in range(n):
            k2 = (k + 1) % n
            if len(a) == 1:
                mk.face([a[0], b[k], b[k2]], tg, st)
            elif len(b) == 1:
                mk.face([a[k], a[k2], b[0]], tg, st)
            else:
                mk.face([a[k], a[k2], b[k2], b[k]], tg, st)
    for ring, tag in ((loops[0], tags[0]), (loops[-1], tags[-1])):
        if len(ring) > 2:
            st, tg = REGION[tag]
            mk.face(ring, tg, st)


def flap(mk, a, b, tip, thick, tag):
    """A thin triangular wedge (an ear, a webbed foot): base edge a-b, point at tip, `thick` through."""
    a, b, tip = V(a), V(b), V(tip)
    nrm = (b - a).cross(tip - a).normalized() * (thick * 0.5)
    top = [mk.bm.verts.new(p + nrm) for p in (a, b, tip)]
    bot = [mk.bm.verts.new(p - nrm) for p in (a, b, tip)]
    st, tg = REGION[tag]
    mk.face(top, tg, st)
    mk.face(bot[::-1], tg, st)
    for i in range(3):
        j = (i + 1) % 3
        mk.face([top[i], bot[i], bot[j], top[j]], tg, st)


def leg(mk, x, y, top, knee, r_top, r_knee, r_hoof, tag_top="leg", lean=0.0, tag_mid="leg"):
    """A leg: thigh from inside the body to the knee, the cannon down to a darker hoof at the ground."""
    tube(mk, [((x, y, top), r_top, r_top), ((x, y + lean, knee), r_knee, r_knee),
              ((x, y + lean * 0.6, 0.06), r_hoof * 0.85, r_hoof * 0.85), ((x, y + lean * 0.6, 0.0), r_hoof, r_hoof)],
         5, [tag_top, tag_mid, "hoof"])


def sheep(mk, grazing):
    # a long fleece barrel with a lumpy outline, the rump rounder than the shoulder; black face and legs (it is the
    # contrast of the dark head on the pale fleece that says sheep at night)
    tube(mk, [((0, -0.5, 0.55), 0, 0), ((0, -0.45, 0.55), 0.17, 0.17), ((0, -0.33, 0.54), 0.26, 0.25),
              ((0, -0.12, 0.54), 0.28, 0.26), ((0, 0.08, 0.55), 0.28, 0.26), ((0, 0.24, 0.57), 0.24, 0.23),
              ((0, 0.34, 0.6), 0.15, 0.16), ((0, 0.38, 0.6), 0, 0)], 9, "wool", lump=0.09)
    tube(mk, [((0, -0.44, 0.6), 0.05, 0.04), ((0, -0.53, 0.47), 0.04, 0.03), ((0, -0.53, 0.4), 0, 0)], 5, "wool")   # docked tail
    if grazing:
        neck = [((0, 0.24, 0.58), 0.15, 0.15), ((0, 0.4, 0.45), 0.1, 0.1), ((0, 0.49, 0.33), 0.075, 0.08)]
        head = [((0, 0.48, 0.36), 0.07, 0.075), ((0, 0.53, 0.25), 0.068, 0.072), ((0, 0.57, 0.13), 0.052, 0.058),
                ((0, 0.6, 0.05), 0.038, 0.042), ((0, 0.61, 0.03), 0, 0)]
        poll, fwd = V((0, 0.48, 0.38)), V((0, 0.35, -1)).normalized()
    else:
        neck = [((0, 0.24, 0.6), 0.15, 0.15), ((0, 0.36, 0.67), 0.1, 0.1), ((0, 0.43, 0.73), 0.075, 0.08)]
        head = [((0, 0.42, 0.76), 0.07, 0.075), ((0, 0.5, 0.73), 0.068, 0.072), ((0, 0.59, 0.67), 0.052, 0.058),
                ((0, 0.65, 0.62), 0.038, 0.042), ((0, 0.67, 0.6), 0, 0)]
        poll, fwd = V((0, 0.42, 0.78)), V((0, 1, -0.55)).normalized()
    tube(mk, neck, 7, "wool", lump=0.08)
    tube(mk, head, 6, "face")
    cap = poll - fwd * 0.01 + V((0, 0, 0.02))                                   # the wool cap on the poll
    tube(mk, [(tuple(cap - fwd * 0.06), 0, 0), (tuple(cap), 0.065, 0.05), (tuple(cap + fwd * 0.05), 0, 0)], 6, "wool")
    for s in (-1.0, 1.0):                                                       # ears straight out sideways, drooping
        e = poll + fwd * 0.04
        flap(mk, e + V((0.05 * s, -0.025, 0.0)), e + V((0.05 * s, 0.03, -0.01)), e + V((0.17 * s, 0.0, -0.06)), 0.016, "face")
    for x in (-0.12, 0.12):
        leg(mk, x, 0.22, 0.46, 0.22, 0.07, 0.03, 0.032, "wool")
        leg(mk, x, -0.3, 0.46, 0.24, 0.075, 0.032, 0.033, "wool", lean=0.04)


def pig(mk, rooting):
    # a long pale barrel on short legs, the head a tapering wedge that ends in a big flat pink disc facing out, and ears that
    # stand up and forward: head-on it is the disc between two ears, side-on the long low barrel and the curl of tail
    tube(mk, [((0, -0.58, 0.42), 0, 0), ((0, -0.54, 0.42), 0.15, 0.16), ((0, -0.44, 0.41), 0.22, 0.22),
              ((0, -0.22, 0.4), 0.24, 0.23), ((0, 0.02, 0.41), 0.24, 0.23), ((0, 0.18, 0.43), 0.22, 0.22),
              ((0, 0.3, 0.45), 0.17, 0.18)], 9, "hide")
    if rooting:
        head = [((0, 0.28, 0.45), 0.17, 0.18), ((0, 0.4, 0.38), 0.14, 0.14), ((0, 0.5, 0.27), 0.1, 0.1),
                ((0, 0.57, 0.17), 0.075, 0.075), ((0, 0.6, 0.12), 0.085, 0.08)]
        ear = ((0.05, 0.31, 0.56), (0.11, 0.4, 0.5), (0.17, 0.47, 0.6))       # (base back, base front, tip) of the right ear
    else:
        head = [((0, 0.28, 0.45), 0.17, 0.18), ((0, 0.42, 0.42), 0.14, 0.15), ((0, 0.54, 0.38), 0.1, 0.1),
                ((0, 0.63, 0.35), 0.075, 0.075), ((0, 0.68, 0.34), 0.085, 0.08)]
        ear = ((0.05, 0.33, 0.59), (0.11, 0.43, 0.55), (0.18, 0.51, 0.64))
    tube(mk, head, 8, ["hide", "hide", "hide", "snout"])
    for s in (-1.0, 1.0):                                                       # broad leaves of ears, up, out and tipped forward
        a, b, t = (V((p[0] * s, p[1], p[2])) for p in ear)
        flap(mk, a, b, t, 0.022, "hide")
    tube(mk, [((0, -0.56, 0.47), 0.022, 0.022), ((0, -0.63, 0.52), 0.018, 0.018), ((0.04, -0.67, 0.48), 0.016, 0.016),
              ((0.0, -0.65, 0.43), 0.012, 0.012)], 4, "hide")                     # the curl of the tail
    for x in (-0.12, 0.12):
        leg(mk, x, 0.17, 0.3, 0.15, 0.075, 0.045, 0.042, "hide", tag_mid="hide")
        leg(mk, x, -0.38, 0.3, 0.15, 0.085, 0.048, 0.042, "hide", lean=0.02, tag_mid="hide")


def goose(mk, grazing):
    # a plump grey body carried level, folded wings crossed over the tail, an S neck (up or down to the grass), orange
    # bill and legs
    tube(mk, [((0, -0.36, 0.35), 0, 0), ((0, -0.27, 0.32), 0.06, 0.035), ((0, -0.16, 0.28), 0.11, 0.1),
              ((0, -0.02, 0.24), 0.13, 0.12), ((0, 0.1, 0.25), 0.12, 0.115), ((0, 0.17, 0.29), 0.085, 0.09),
              ((0, 0.2, 0.31), 0, 0)], 8, "feather")
    for s in (-1.0, 1.0):
        tube(mk, [((0.1 * s, 0.1, 0.31), 0, 0), ((0.11 * s, 0.0, 0.31), 0.03, 0.07), ((0.1 * s, -0.16, 0.32), 0.025, 0.06),
                  ((0.04 * s, -0.32, 0.36), 0, 0)], 5, "feather")
    # (1 Dec: the head was its own tube starting from a point 2 cm off the neck's capped end: it floated) one tube, neck into
    # head into bill, eight sides
    if grazing:
        run = [((0, 0.15, 0.29), 0.055, 0.055), ((0, 0.215, 0.285), 0.044, 0.044), ((0, 0.265, 0.25), 0.037, 0.037),
               ((0, 0.305, 0.19), 0.033, 0.033), ((0, 0.335, 0.125), 0.031, 0.031), ((0, 0.352, 0.08), 0.032, 0.033),
               ((0, 0.365, 0.058), 0.033, 0.034), ((0, 0.39, 0.045), 0.026, 0.03), ((0, 0.405, 0.038), 0.017, 0.015),
               ((0, 0.45, 0.02), 0, 0)]
    else:
        run = [((0, 0.15, 0.3), 0.055, 0.055), ((0, 0.185, 0.37), 0.043, 0.043), ((0, 0.2, 0.44), 0.037, 0.037),
               ((0, 0.197, 0.51), 0.033, 0.033), ((0, 0.2, 0.57), 0.031, 0.031), ((0, 0.208, 0.61), 0.033, 0.034),
               ((0, 0.222, 0.634), 0.032, 0.034), ((0, 0.25, 0.636), 0.026, 0.028), ((0, 0.268, 0.628), 0.017, 0.014),
               ((0, 0.32, 0.61), 0, 0)]
    tube(mk, run, 8, ["feather"] * 8 + ["beak"])
    for s in (-1.0, 1.0):
        x = 0.05 * s
        # (2 Dec: the shank stopped 6 mm over the web, the foot a slab floating under it) the shank runs into the web
        tube(mk, [((x, 0.0, 0.2), 0.016, 0.016), ((x, 0.018, 0.03), 0.012, 0.012), ((x, 0.022, 0.006), 0.014, 0.014)], 4, "beak")
        flap(mk, (x - 0.025, 0.0, 0.008), (x + 0.025, 0.0, 0.008), (x, 0.075, 0.008), 0.012, "beak")   # the webbed foot


def model(seed, fn, arg):
    mk = ps.Mk(seed, "daub")
    fn(mk, arg)
    bm = mk.bm
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    zmin = min(v.co.z for v in bm.verts)
    for v in bm.verts:                                            # the feet on the ground at the origin
        v.co.z -= zmin
    for v in bm.verts:                                            # occlusion: darker under the belly and between the legs
        a = 0.5 + 0.5 * smooth(-0.7, 0.5, v.normal.z)
        a *= 0.7 + 0.3 * smooth(0.0, 0.3, v.co.z)
        AO[(round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))] = a
    return mk


REG = {
    "sheep_a": ("sheep", lambda: model(61, sheep, False)),
    "sheep_b": ("sheep", lambda: model(62, sheep, True)),
    "pig_a": ("pig", lambda: model(71, pig, False)),
    "pig_b": ("pig", lambda: model(72, pig, True)),
    "goose_a": ("goose", lambda: model(81, goose, False)),
    "goose_b": ("goose", lambda: model(82, goose, True)),
}


def wrap_uvs(objs, zc, tiles=None):
    """Box UVs seam a rounded body into stripes (the plaster's blotches jump at every change of axis): wrap the texture round the
    body's long axis instead (u round the girth, v along it and up a neck), one seam underneath, at the kit's metric tile or `tiles`."""
    for o in objs:
        st = o.name.split("__")[-1]
        tile, r = (tiles or {}).get(st, ps.TILE[st]), 0.22
        me = o.data
        uv = me.uv_layers["UVMap"].data
        span = math.tau * r / tile
        for poly in me.polygons:
            us = []
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                us.append((li, math.atan2(co.x, zc - co.z) * r / tile, (co.y + max(co.z - zc, 0.0)) / tile))
            lo = min(u for _, u, _ in us)
            hi = max(u for _, u, _ in us)
            for li, u, v in us:
                if hi - lo > span * 0.5 and u < 0.0:
                    u += span
                uv[li].uv = (u, v)


def build(name):
    kind, fn = REG[name]
    CUR["kind"] = kind
    AO.clear()
    mk = fn()
    cname = "".join(w.capitalize() for w in name.split("_"))
    objs = ps.finish(mk, cname, moss_k=0.0, smooth_sets=("cloth", "daub"), sharp=80.0)
    wrap_uvs(objs, {"sheep": 0.54, "pig": 0.42, "goose": 0.27}[kind])
    return dict(objs=objs, path=os.path.join(ps.PROPS, "yard_%s.glb" % name))


if __name__ == "__main__":
    for nm in ONLY or list(REG):
        ps.reset()
        b = build(nm)
        meshes = b["objs"]
        dims = [max((o.matrix_world @ Vector(c))[i] for o in meshes for c in o.bound_box) - min((o.matrix_world @ Vector(c))[i] for o in meshes for c in o.bound_box) for i in range(3)]
        print("TRIS %-10s %5d  parts %s  size %.2f x %.2f x %.2f" % (nm, ps.tri_total(meshes), [o.name for o in meshes], *dims))
        if DO_EXPORT:
            ps.export(meshes, b["path"])
            print("TRIS_EXPORTED %-10s %5d" % (nm, ps.tri_total(meshes)))
        if PREVIEW:
            pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
            LP.preview(nm, meshes, sum(pts, Vector()) / len(pts), far_m=12.0)
