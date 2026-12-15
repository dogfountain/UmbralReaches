"""The Bulwark (core/enemy/bulwark.gd): a big ash-grey husk-brute buried in plate behind a battered door-shield. Its
build is its old recipe's (aaa_chars/bulwark.py). It wears a mail shirt and trews and over them a fitted plate set
(breast and back, pauldrons, arm guards, thigh and knee plates, plated boots) painted as forged iron; from its old
model come the iron-bound cudgel in the right fist (seated in it by the bone Prop_hand_r) and the door-shield (the node Kin_shield_hand_l on
the bone Prop_shield, which bulwark.gd finds, takes blows on and breaks off). The old cuirass and its rolled rims are
not carried: they lay on bare skin, inside the mail, and the rims were shards next to this body. The old model's helm was a
cloth-shaped shell (a smooth black egg flaring to the shoulders): the great helm is forged here, in gear()."""
import math

import numpy as np

from aaa_foes import _carried as K

SPEC = {
    "skin": "middleage_caucasian_male", "flesh": (0.36, 0.35, 0.35), "bruise": (0.24, 0.2, 0.24), "glow": (1.0, 0.45, 0.12),
    "body": 0.35, "claws": 0.028, "prop_ref": "Hips",
    "props": ("G_Cudgel", "Kin_shield_hand_l"),
    "pieces": [("Mail", "rehmanpolanski_viking_tunic", 1.0, (0.2, 0.2, 0.215), "", None),      # (thinned in fit(), to MAIL: its belt is held)
               ("Trews", "rehmanpolanski_viking_pants", 0.5, (0.13, 0.115, 0.1), "hide", None),
               ("Plate", "matcreator_mc-scifi-armor_jupiter7", 0.32, (0.3, 0.3, 0.31), "", None)],
}

# Rust as rust (an sRGB colour): K.forge's own (0.24, 0.115, 0.055) is near black once linear, rough and not metal, so on the
# bright forged iron each blotch read as a black pit (a drop on the left knee cop, specks over the plate; D3, 9 Dec, by A/B in
# the engine: the drop went with the ORM held at metal, not with the normal map, the rim or the cull)
RUST = (0.42, 0.22, 0.12)
TRUNK = ("Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder")
ARMS = ("LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm")
LEGS = ("Hips", "Root", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes")


MAIL = 0.45                           # the mail's cloth: the share of its triangles kept


def _thin_mail(o, reach=0.015):
    """The tunic thinned to MAIL of its triangles, its belt and the buckle (its smaller loose parts) held whole, and the cloth
    within `reach` of them with them. Thinned with the cloth, as every piece is (aaa_folk.decimate over all of it), the belt,
    a closed band a few millimetres thick, was collapsed through its own thickness: shards standing off the waist with their
    faces turned in, dark gaps all round the back of it (15 Dec); and with only the belt held, the cloth under it, thinned
    to long triangles, came through it at the spine."""
    import aaa_folk as F
    from mathutils.kdtree import KDTree
    vs = o.data.vertices
    parts = sorted(K.parts(o), key=len)
    belt = [i for part in parts[:-1] for i in part]
    kd = KDTree(len(belt))
    for i in belt:
        kd.insert(vs[i].co, i)
    kd.balance()
    held = set(belt) | {i for i in parts[-1] if kd.find(vs[i].co)[2] < reach}
    o.vertex_groups.new(name="_held").add(sorted(held), 1.0, "REPLACE")
    tris = lambda ps: sum(len(p.vertices) - 2 for p in ps)
    total = tris(o.data.polygons)
    n = tris(p for p in o.data.polygons if not all(i in held for i in p.vertices))
    F.decimate(o, (total - n * (1.0 - MAIL)) / total, ("_held",))
    o.vertex_groups.remove(o.vertex_groups["_held"])
    print("BULWARK mail: %d triangles, %d of them free cloth > %d; %d held (the belt's %d and the cloth under it)" % (
        total, n, tris(o.data.polygons) - (total - n), total - n, tris(p for p in o.data.polygons if p.vertices[0] not in set(parts[-1]))))


def fit(name, o, P):
    """The plate set's hip guard would sit over the mail's skirt as underclothes: that part is gone. The mail is thinned
    here (_thin_mail)."""
    if name == "Mail":
        _thin_mail(o)
    if name != "Plate":
        return
    import bmesh
    gone = set()
    for part in K.parts(o):
        mid = sum((o.data.vertices[i].co for i in part), K.B.Vector()) / len(part)
        if abs(mid.x) < 0.1 and abs(mid.z - P["pelvis"].z) < 0.15:
            gone.update(part)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index in gone], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def _head(body):
    """The skull as the body has it (skin above the neck), before the helm shuts it in: (base z, top z, half width, centre y,
    half depth)."""
    skull = {body.vertex_groups[n].index for n in ("Head", "Jaw", "LidLeft", "LidRight")}
    vs = [v.co.copy() for v in body.data.vertices if v.groups and max(v.groups, key=lambda g: g.weight).group in skull]
    zs, xs, ys = [v.z for v in vs], [abs(v.x) for v in vs], [v.y for v in vs]
    return min(zs), max(zs), max(xs), (min(ys) + max(ys)) / 2.0, (max(ys) - min(ys)) / 2.0


def _helm(arm, tmp, head):
    """The great helm: a bucket of forged iron over the whole head, flared a little at the neck to a rolled lip, a brow band
    over the eye slit, a nose guard between the slits, three slots of breath each side below, a band round the crown. Built
    from rings (squared ellipses a hand larger than the measured skull), the slit and slots cut as faces, the whole shell
    given 7 mm of iron inward (Solidify: the slit's lips and the lip are real edges, sealed, nothing to see through), painted
    in the body's space by K.forge like the plate. Weighted to the Head, to the Neck at its lip."""
    import bmesh
    bpy, B = K.bpy, K.B
    zb, zt, hw, cy, hd = head
    ez = arm.data.bones["LidLeft"].head_local.z
    A, D = hw + 0.03, hd + 0.03
    zl, zh = zb - 0.075, zt + 0.035
    cols = 64
    feat = [ez - 0.010, ez + 0.012, ez + 0.022, ez + 0.033, ez + 0.044, zh - 0.070, zh - 0.062, zh - 0.054] \
        + [ez - 0.1025 + 0.025 * i + d for i in range(3) for d in (0.0, 0.0125)]
    feat = [z for z in feat if zl + 0.012 < z < zh - 0.02]
    prof = ((0.0, 1.14, 1.10), (0.06, 1.05, 1.04), (0.16, 1.0, 1.0), (0.55, 1.0, 1.0), (0.72, 0.985, 0.985), (0.82, 0.94, 0.94),
            (0.90, 0.82, 0.82), (0.96, 0.62, 0.62), (0.99, 0.40, 0.40), (1.0, 0.24, 0.24))
    pz = [zl + u * (zh - zl) for u, _a, _b in prof]
    slit, vents = ez - 0.010, [ez - 0.1025 + 0.025 * i for i in range(3)]
    shut = [(slit, ez + 0.012)] + [(v, v + 0.0125) for v in vents]            # (a profile row must not split the slit or a slot)
    rows = sorted(feat + [z for z in pz if min([abs(z - f) for f in feat] + [1.0]) > 0.004 and not any(a - 0.004 < z < b + 0.004 for a, b in shut)])
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    ring, arc = [], [0.0]
    for z in rows:
        ma, mb = np.interp(z, pz, [r[1] for r in prof]), np.interp(z, pz, [r[2] for r in prof])
        n = np.interp(z, (zl, zh), (2.6, 2.1))
        bump = 0.007 * math.exp(-((z - ez - 0.033) / 0.011) ** 2) + 0.006 * math.exp(-((z - zh + 0.062) / 0.008) ** 2)
        guard = float(B.smooth(ez - 0.09, ez - 0.06, z) * B.smooth(ez + 0.05, ez + 0.04, z))
        vs = []
        for j in range(cols):
            t = 2.0 * math.pi * j / cols
            c, s_ = math.cos(t), math.sin(t)
            x = (A * ma + bump) * math.copysign(abs(c) ** (2.0 / n), c)
            y = cy + (D * mb + bump) * math.copysign(abs(s_) ** (2.0 / n), s_)
            if s_ < 0.0:                                            # the nose guard stands out between the slits
                y -= 0.006 * guard * math.exp(-(x / 0.012) ** 2)
            vs.append(bm.verts.new((x, y, z)))
        if ring:
            arc.append(arc[-1] + float(np.mean([(p.co - q.co).length for p, q in zip(vs, ring[-1])])))
        ring.append(vs)
    top = bm.verts.new((0.0, cy, zh + 0.004))
    total = arc[-1] + 0.01
    for i in range(len(rows) - 1):
        for j in range(cols):
            k = (j + 1) % cols
            f = bm.faces.new((ring[i][j], ring[i][k], ring[i + 1][k], ring[i + 1][j]))
            f.material_index = i
            for lp, (jj, ii) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                lp[uv].uv = (jj / cols, arc[ii] / total)
    for j in range(cols):
        f = bm.faces.new((ring[-1][j], ring[-1][(j + 1) % cols], top))
        f.material_index = len(rows)
        for lp, (jj, v) in zip(f.loops, ((j, arc[-1]), (j + 1, arc[-1]), (j + 0.5, total))):
            lp[uv].uv = (jj / cols, v / total)
    cut = []
    for f in bm.faces:
        c = f.calc_center_median()
        if f.material_index >= len(rows) or c.y > cy - 0.4 * D:
            continue
        z0, x = rows[f.material_index], abs(c.x)
        if (abs(z0 - slit) < 1e-6 and 0.012 < x < 0.07) or (any(abs(z0 - v) < 1e-6 for v in vents) and 0.014 < x < 0.056):
            cut.append(f)
    print("BULWARK helm: skull z %.3f..%.3f half width %.3f half depth %.3f, eyes %.3f; %d rows, %d faces cut" % (zb, zt, hw, hd, ez, len(rows), len(cut)))
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    for f in bm.faces:
        f.material_index = 0
        f.smooth = True
    me = bpy.data.meshes.new("G_Helm")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("G_Helm", me)
    arm.users_collection[0].objects.link(o)
    sol = o.modifiers.new("Iron", "SOLIDIFY")
    sol.thickness, sol.offset, sol.use_rim = 0.007, -1.0, True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=sol.name)
    hg, ng = o.vertex_groups.new(name="Head"), o.vertex_groups.new(name="Neck")
    for v in me.vertices:
        w = float(B.smooth(zl, zb + 0.03, v.co.z))
        hg.add([v.index], w, "REPLACE")
        ng.add([v.index], 1.0 - w, "REPLACE")
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm
    n = 1024
    pos, hit = B.posmap(o, n)
    hh = np.zeros((n, n), np.float32)
    hh[hit] = B.fbm(pos[hit], 55.0, 7.0, 3)                         # (hammered: shallow dents all over)
    B.material(o, "Helm", tmp, np.full((n, n, 3), 0.2, np.float32), B.normal(B.blur(hh), 3.0),
               np.dstack([np.ones((n, n)), np.full((n, n), 0.5), np.full((n, n), 0.9)]).astype(np.float32))
    K.forge(o, 2.0, rust=RUST)
    return o


def _grip(arm, cud):
    """The cudgel through the right fist. It was carried over as built, where the OLD hand held it: the new fist closed beside
    the shaft (the hand drew over it, the fingers short of it). A fist (aaa_foe.rest_pose) curls its fingers about the model's
    forward axis, so the shaft is turned to run forward and a little up, the head ahead, and a third of its length from the
    butt is put through the hollow rest_pose closes the hand on (grip(): the same point); a bone Prop_hand_r there, as the
    Cinder Caster's ladle has, takes it, and the clips leave those fingers shut."""
    from mathutils import Matrix, Vector
    bpy = K.bpy
    bones = arm.data.bones
    e, h, m = (bones[n].head_local.copy() for n in ("RightLowerArm", "RightHand", "RightMiddleProximal"))
    g0 = h.lerp(m, 0.72) + (m - e).normalized().cross(Vector((0.0, 1.0, 0.0))).normalized() * 0.024
    P = np.array([[v.co.x, v.co.y, v.co.z] for v in cud.data.vertices])
    mid = P.mean(0)
    d = np.linalg.svd(P - mid, full_matrices=False)[2][0]            # the long axis
    t = (P - mid) @ d
    lo, hi = float(t.min()), float(t.max())
    r = np.linalg.norm((P - mid) - np.outer(t, d), axis=1)           # the heavy end is the head: the butt is the thin one
    if r[t < lo + 0.15 * (hi - lo)].mean() > r[t > hi - 0.15 * (hi - lo)].mean():
        d, t, lo, hi = -d, -t, -hi, -lo
    at = lo + 0.3 * (hi - lo)
    near = P[np.abs(t - at) < 0.02]
    shaft = Vector(near.mean(0)) if len(near) else Vector(mid + d * at)
    turn = Vector(d).rotation_difference(Vector((0.0, -0.94, 0.34)))
    cud.data.transform(Matrix.Translation(g0) @ turn.to_matrix().to_4x4() @ Matrix.Translation(-shaft))
    print("BULWARK cudgel: shaft %.2f m, held %.2f m from the butt, turned %.0f deg" % (hi - lo, at - lo, math.degrees(turn.angle)))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    b = arm.data.edit_bones.new("Prop_hand_r")
    b.parent = arm.data.edit_bones["RightHand"]
    b.head, b.tail = g0, g0 + Vector((0.0, 0.059, 0.0))
    bpy.ops.object.mode_set(mode="OBJECT")
    cud.vertex_groups.clear()
    cud.vertex_groups.new(name="Prop_hand_r").add(list(range(len(cud.data.vertices))), 1.0, "REPLACE")


def _unfight(o, reach=0.025, gap=0.002):
    """Under each knee cop's dome (a part of 280 triangles) lies a smaller plate (199) that came level with the dome and
    through it: the draw picked between them (specks), and where the under-plate stood proud it showed through the dome as
    a drop-shaped patch in its own paint and UV island, a black pit with hard edges on both knees (D3, 9 Dec: it stayed with
    every channel of the material held in the engine; a UV-coded draw read the under-plate's island in it). Of a smaller
    part lying mostly behind a larger one (within `reach`, straight under its face, not past its rim), every face wholly
    under it, and every face mostly under it with a vertex less than `gap` behind it or through it, is deleted: the larger is the surface,
    whole, and nothing of the liner can cross it. Parts mostly in front (rivets) or mostly out from under it (the knee
    straps, which a6 cut short) are left. (Setting the crossing
    vertices back left the under-plate's coarse triangles crossing between them, a jagged patch; deleting only the faces
    wholly behind left the drop, D3 a5; lifting the smaller off made it bulge through; deleting the larger's faces, D1,
    left a one-triangle hole with the same patch beside it.)"""
    from mathutils.bvhtree import BVHTree
    me = o.data
    root = list(range(len(me.vertices)))                    # (parts by edges: K.parts joins vertices at one place, and a cop's
    def find(i):                                            # rim sits on the poleyn's: it would call the two one part)
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for e in me.edges:
        root[find(e.vertices[0])] = find(e.vertices[1])
    groups = {}
    for i in range(len(root)):
        groups.setdefault(find(i), []).append(i)
    parts = sorted(groups.values(), key=len)
    owner = {i: k for k, part in enumerate(parts) for i in part}
    covered, through = set(), set()
    for k, part in enumerate(parts[:-1]):
        bvh = BVHTree.FromPolygons([v.co for v in me.vertices],
                                   [list(p.vertices) for p in me.polygons if len(parts[owner[p.vertices[0]]]) > len(part)])
        over = []
        for i in part:
            v = me.vertices[i]
            loc, n, _f, _d = bvh.find_nearest(v.co, reach)
            if loc is None:
                continue
            n = n if n.dot(v.normal) >= 0.0 else -n              # (the larger's outside: the way the smaller faces)
            off = v.co - loc
            h = off.dot(n)
            if (off - n * h).length < 0.002:                     # straight under or over it (not past its rim)
                over.append((i, h))
        if sum(h < 0.0 for _i, h in over) * 2 <= len(over) or len(over) * 2 < len(part):
            continue                                             # riding on the larger (rivet), or mostly out of it (strap): it stays
        print("BULWARK plate: %d of %d vertices of a liner at %s under a larger" % (len(over), len(part), tuple(round(c, 2) for c in me.vertices[part[0]].co)))
        covered.update(i for i, _h in over)
        through.update(i for i, h in over if h > -gap)           # level with it or through it
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    gone = [f for f in bm.faces if all(v.index in covered for v in f.verts)
            or (any(v.index in through for v in f.verts) and sum(v.index in covered for v in f.verts) * 2 > len(f.verts))]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(me)
    bm.free()
    print("BULWARK plate: %d parts, %d faces of a smaller part under a larger deleted" % (len(parts), len(gone)))


def _bleed(o, rounds=48):
    """Padding and an honest material for the forged plate: every picture of it (colour, normal, occlusion/roughness/metal)
    is bled outward from the painted texels (inside the knee discs' UV fans, wedges kept the old atlas's yellow: rough, not
    metal), the colour picture's alpha is 1 (it came out of the cloth painter, which tears), and the material takes no alpha
    (the glb said BLEND for iron)."""
    B = K.B
    nt = o.data.materials[0].node_tree
    for lk in list(next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED").inputs["Alpha"].links):
        nt.links.remove(lk)
    for node in [n for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE"]:
        w, h = node.image.size
        hit = B.posmap(o, w)[1]
        a = np.empty(w * h * 4, np.float32)
        node.image.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)
        for _ in range(rounds):
            for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
                take = np.roll(hit, s, ax) & ~hit
                a[take] = np.roll(a, s, ax)[take]
                hit = hit | take
        a[..., 3] = 1.0
        node.image = B.image(node.image.name.split(".")[0], a, K.bpy.app.tempdir, node.image.colorspace_settings.name == "Non-Color")


def _tex(o, tag):
    """The picture node of the piece's material whose image is <material>_<tag> (aaa_foe.material names them so)."""
    return next(n for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image.name.split(".")[0].endswith("_" + tag))


def _px(node):
    w, h = node.image.size
    a = np.empty(w * h * 4, np.float32)
    node.image.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def _seams(o, reach=10):
    """The plate set's normal picture is the sci-fi suit's, embossed along its own islands' borders: where an island is
    sewn to itself (a boot down its back, an arm guard) both sides drew a groove, a dark line down the back of each boot
    (D3: it went with the normal picture held flat). Within `reach` texels of every UV seam (an edge whose two faces' UVs
    part; not the open rims, whose bevel is the plate's edge) the picture eases to flat, so the two sides meet level."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uvl = bm.loops.layers.uv.active
    segs = []
    for e in bm.edges:
        if len(e.link_faces) != 2:
            continue
        sides = [[next(lp[uvl].uv.copy() for lp in f.loops if lp.vert == v) for v in e.verts] for f in e.link_faces]
        if (sides[0][0] - sides[1][0]).length > 1e-5 or (sides[0][1] - sides[1][1]).length > 1e-5:
            segs += sides
    bm.free()
    node = _tex(o, "normal")
    a = _px(node)
    h, w = a.shape[:2]
    seam = np.zeros((h, w), bool)
    for p, q in segs:
        t = np.linspace(0.0, 1.0, int(max(abs(q.x - p.x) * w, abs(q.y - p.y) * h) * 2) + 2)
        seam[np.clip(np.rint((p.y + (q.y - p.y) * t) * h - 0.5).astype(int), 0, h - 1),
             np.clip(np.rint((p.x + (q.x - p.x) * t) * w - 0.5).astype(int), 0, w - 1)] = True
    d = np.full((h, w), float(reach), np.float32)
    d[seam] = 0.0
    for k in range(1, reach):
        grow = seam.copy()
        for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
            grow |= np.roll(seam, s, ax)
        d[grow & ~seam] = k
        seam = grow
    keep = K.B.smooth(0.0, float(reach), d)[..., None]
    n = (a[..., :3] * 2.0 - 1.0) * keep + np.array((0.0, 0.0, 1.0), np.float32) * (1.0 - keep)
    a[..., :3] = n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5
    node.image = K.B.image(node.image.name.split(".")[0], a, K.bpy.app.tempdir, True)
    print("BULWARK plate: %d seam edges eased flat in the normal picture" % (len(segs) // 2))


def _chain(o):
    """The mail is iron rings, not wool: the cloth painter gave it cloth's roughness (0.93) and no metal, and Godot's rim on so
    rough a surface is a wash over all of it (its falloff is (1 - roughness) * 16), so the skirt read pale and glassy beside
    the iron (D3: held at metal 0.85, roughness 0.5 in the engine, it read dark). The picture's own weave sets it: the rings
    (its light) metal and polished, the gaps between (its dark) dull and dirty."""
    alb, orm = _px(_tex(o, "albedo")), _tex(o, "orm")
    m = _px(orm)
    hit = K.B.posmap(o, m.shape[0])[1]
    lum = alb[..., :3] @ K.B.LUM
    ring = np.clip(lum / max(float(np.percentile(lum[hit], 90)), 1e-3), 0.0, 1.0)[hit]
    m[hit, 1] = 0.82 - 0.4 * ring
    m[hit, 2] = 0.3 + 0.55 * ring
    orm.image = K.B.image(orm.image.name.split(".")[0], m, K.bpy.app.tempdir, True)


def _soften(o, rounds=6):
    """Decimated to a half, crumpled cloth keeps vertex normals that turn sharply from one vertex to the next, and every
    triangle showed as a facet in the light (D3: with the normal picture held flat they stayed). The normals are taken from
    the cloth evened out (`rounds` of moving each vertex halfway to its neighbours' middle), the shape itself kept."""
    me = o.data
    n = len(me.vertices)
    p = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    ev = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", ev)
    ev = ev.reshape(-1, 2)
    deg = np.maximum(np.bincount(ev.ravel(), minlength=n), 1).astype(np.float32)[:, None]
    for _ in range(rounds):
        s = np.zeros_like(p)
        np.add.at(s, ev[:, 0], p[ev[:, 1]])
        np.add.at(s, ev[:, 1], p[ev[:, 0]])
        p = 0.5 * p + 0.5 * s / deg
    me.calc_loop_triangles()
    tri = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", tri)
    tri = tri.reshape(-1, 3)
    fn = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    vn = np.zeros_like(p)
    for k in range(3):
        np.add.at(vn, tri[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    me.normals_split_custom_set_from_vertices([tuple(v) for v in vn])


def _shield_fist(arm, objs):
    """The left hand holds the door-shield by its grip bar. The shield rode the forearm (Prop_shield under LeftLowerArm) with
    the bar beside the hand, and the hand was the open one (aaa_foe.rest_pose: fingers flat, the clips and AaaGrip curl
    them) with its thumb standing out forward: a thumbs-up beside the bar in every clip. After the rest pose: the thumb is
    laid over the fingers as rest_pose lays a fist's, Prop_shield goes onto LeftHand (so ClipRig holds the hand at this
    rest in every clip and bulwark.gd's AaaGrip curls the fingers round the bar) and the shield is moved, as built, until
    its grip bar runs through the hollow that fist closes on (rest_pose's grip())."""
    from mathutils import Matrix, Vector
    bpy = K.bpy
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm.pose.bones
    down, fw = Vector((0.7071, 0.0, -0.7071)), Vector((0.0, -1.0, 0.0))
    palm = down.cross(fw)
    for (seg, nxt), w in zip((("Metacarpal", "Proximal"), ("Proximal", "Distal"), ("Distal", None)),
                             ((0.3, 0.95, 0.2), (0.95, 0.3, -0.1), (0.9, -0.45, -0.2))):      # (rest_pose's fist thumb)
        b = pb["LeftThumb" + seg]
        hd = b.head.copy()
        rot = ((pb["LeftThumb" + nxt].head if nxt else b.tail) - hd).rotation_difference((down * w[0] + palm * w[1] + fw * w[2]).normalized())
        b.matrix = Matrix.Translation(hd) @ rot.to_matrix().to_4x4() @ Matrix.Translation(-hd) @ b.matrix
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        for md in [md for md in o.modifiers if md.type == "ARMATURE"]:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=md.name)
            o.modifiers.new("Armature", "ARMATURE").object = arm
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply()
    bpy.ops.object.mode_set(mode="OBJECT")
    bones = arm.data.bones
    e, h, m = (bones[n].head_local.copy() for n in ("LeftLowerArm", "LeftHand", "LeftMiddleProximal"))
    hollow = h.lerp(m, 0.72) + Vector((0.0, 1.0, 0.0)).cross((m - e).normalized()).normalized() * 0.024
    sh = next(o for o in objs if o.name.startswith("Kin_shield"))
    best = None
    for part in K.parts(sh):                                # the bar: a rod 8..30 cm long whose axis passes nearest the hollow
        P = np.array([sh.data.vertices[i].co[:] for i in part])
        mid = P.mean(0)
        ax = np.linalg.svd(P - mid, full_matrices=False)[2][0]
        t = (P - mid) @ ax
        if len(part) < 6 or not 0.08 < t.max() - t.min() < 0.3:
            continue
        near = mid + ax * np.clip((np.array(hollow[:]) - mid) @ ax, t.min(), t.max())
        d = float(np.linalg.norm(np.array(hollow[:]) - near))
        if best is None or d < best[0]:
            best = (d, Vector(near), ax, t.max() - t.min())
    # the fist closes about its knuckles' line (rest_pose: forward): the bar was built 35 degrees round the forearm from it,
    # so the fingers would have cut through it. Turned about the hollow onto that line (a roll round the forearm)
    knuckles = (bones["LeftIndexProximal"].head_local - bones["LeftLittleProximal"].head_local).normalized()
    ax = Vector(best[2]) if Vector(best[2]).dot(knuckles) > 0.0 else -Vector(best[2])
    xf = Matrix.Translation(hollow) @ ax.rotation_difference(knuckles).to_matrix().to_4x4() @ Matrix.Translation(-best[1])
    sh.data.transform(xf)
    bpy.ops.object.mode_set(mode="EDIT")
    b = arm.data.edit_bones["Prop_shield"]
    b.parent = arm.data.edit_bones["LeftHand"]
    b.transform(xf)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("BULWARK shield: grip bar %.2f m long, %.3f m off the fist's hollow and %.0f deg off its knuckles: set in it, on LeftHand"
          % (best[3], best[0], math.degrees(ax.angle(knuckles))))


def _gauntlets(body):
    """The hands in iron. They were the body's skin (pale, veined, inside rusty plate; the critic's F-07, round 3): the faces
    of the hand and finger bones become their own piece, G_Gauntlet, with its own copy of the pictures forged as the plate is
    (rust and scratches matching it, the skin's veins in the normal picture and its glow not taken), swelled 3 mm so a
    curled fist's fingers close on the cudgel and on each other (they were cards with daylight between them), and shaded
    round in rested() (_soften)."""
    import bmesh
    hand = {g.index for g in body.vertex_groups if g.name.startswith(("Left", "Right"))
            and any(k in g.name for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little"))}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in body.data.vertices if v.groups}
    g = body.copy()
    g.data = body.data.copy()
    for c in body.users_collection:
        c.objects.link(g)
    g.name = g.data.name = "G_Gauntlet"
    for o, keep in ((g, True), (body, False)):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(top.get(v.index) in hand for v in f.verts) != keep], context="FACES")
        if keep:
            bm.normal_update()
            for v in bm.verts:
                v.co += v.normal * 0.003
        bm.to_mesh(o.data)
        bm.free()
    m = body.data.materials[0].copy()
    m.name = "Gauntlet"
    g.data.materials[0] = m
    for i, node in enumerate(n for n in m.node_tree.nodes if n.type == "TEX_IMAGE"):
        node.image = node.image.copy()
        node.image.name = "Gauntlet%d" % i
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for s in ("Normal", "Emission Color", "Emission Strength"):
        for lk in list(b.inputs[s].links):
            m.node_tree.links.remove(lk)
    b.inputs["Emission Strength"].default_value = 0.0
    K.forge(g, 3.0, rust=RUST)
    print("BULWARK gauntlets: %d faces of the hands in iron" % len(g.data.polygons))
    assert len(g.data.polygons) > 100, "no hand faces found"
    return g


def gear(arm, objs):
    by = K.named(objs)
    body, mail, plate = by["G_Body"], by["G_Mail"], by["G_Plate"]
    belt = arm.data.bones["Hips"].head_local.z + 0.06
    hem = min(v.co.z for v in mail.data.vertices if abs(v.co.x) < 0.3)
    K.over(plate, [mail], 0.006, lambda co: co.z > belt)             # the plate over the mail: trunk and arms;
    K.over(plate, [by["G_Trews"]], 0.005, lambda co: co.z < belt)    # over the trews: the legs;
    # the thigh plates' tops, under the mail's skirt, are gone: they came through it at a stride
    K.cut(plate, lambda co: hem - 0.03 < co.z < belt and abs(co.x) < 0.3)
    K.forge(plate, 1.0, rust=RUST)
    _unfight(plate)
    _seams(plate)
    _bleed(plate)
    _grip(arm, by["G_Cudgel"])
    _chain(mail)
    # the mail and the trews stay two-sided (grunt_pbr_2s: their insides drawn, so the skirt is not open from below at a
    # kneel; one-sided, D1, it was, and the pale read was the rim and the facets, not the sides: D3, A/B in the engine), opaque
    for n in ("G_Mail", "G_Trews"):                                  # (untorn: the glb said BLEND for them)
        nt = by[n].data.materials[0].node_tree
        for lk in list(next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED").inputs["Alpha"].links):
            nt.links.remove(lk)
    # shortcut: aaa_foe.build() has no hook after rest_pose, so its rest_pose is wrapped for this one build (put back at once);
    # upgrade to a `rested(arm, objs)` hook in aaa_foe.build() when it grows one
    rest = K.B.rest_pose

    def rested(arm_, objs_):
        K.B.rest_pose = rest
        rest(arm_, objs_)
        _shield_fist(arm_, objs_)
        for o in objs_:
            if o.name in ("G_Mail", "G_Trews", "G_Gauntlet"):
                _soften(o)
    K.B.rest_pose = rested
    # the skin under the mail, the trews and the plated boots is not drawn: up the arms from the cuffs, the trunk to under the
    # neckline, the legs whole
    cuff = min(v.co.z for v in mail.data.vertices if abs(v.co.x) > 0.4) + 0.04
    neck = max(v.co.z for v in mail.data.vertices if abs(v.co.x) < 0.03 and v.co.y < 0.0) - 0.03
    K.B.hide_under(body, cuff, 3.0, ARMS)
    K.B.hide_under(body, -1.0, neck, TRUNK + LEGS)
    # the head is shut in the helm: only what the eye slit shows of it is kept
    import bmesh
    head = _head(body)
    eyes = [arm.data.bones[n].head_local for n in ("LidLeft", "LidRight")]
    held = {body.vertex_groups[n].index for n in ("Head", "Jaw", "LidLeft", "LidRight")}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in body.data.vertices if v.groups}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(top.get(v.index) in held and min((v.co - e).length for e in eyes) > 0.06
                                                           for v in f.verts)], context="FACES")
    bm.to_mesh(body.data)
    bm.free()
    K.bpy.data.objects.remove(by["G_Teeth"])                     # (behind the helm)
    return [o for o in objs if o is not by["G_Teeth"]] + [_helm(arm, K.bpy.app.tempdir, head), _gauntlets(body)]
