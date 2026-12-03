"""The wanderer's gloves rebuilt, with forearms (Luke, 2 Dec: the hands "aren't correct"; "the gloves connect to an invisible arm").

What they were: one lumpy skin a hand (MakeHuman's hand grown into a mitten, then cut 4.5x to ~666 triangles): sausage fingers with
no knuckles, torn at the creases when a clip closes the fist, ending in a ragged open rim at the wrist with nothing behind it
(the body mesh is the head alone): from the front, from below or with the arm raised the glove hung in an empty sleeve.

What this makes of G_GloveL / G_GloveR (their levels of detail are stage_lods' as before), on the rig's own hand bones:
  * a palm (the hull of the wrist, the four knuckles and the ball of the thumb), rigid on the hand;
  * five fingers of three jointed pieces each, one rigid piece a phalanx bone with rounded ends that turn inside each other
    (a knuckle at every joint): nothing to stretch or tear however a clip closes the fist (every clip keys all 30 finger bones:
    the grip round the staff and the hook through the lantern's bail are the clips', and these pieces follow them exactly);
  * a gauntlet cuff flaring up the forearm with a rolled rim, and inside it a forearm running up into the sleeve's own narrow
    end (0.17 m, closed at the top), both on the lower arm: the glove is on an arm from any side;
  * the old gloves' own dark leather (a plain patch of their texels in the gear atlas, folded over the new faces: no new texels).
reduce_lib.KEEP names the gloves: an export through the reduction hook leaves them as built.

    tools/blender/run_guarded.sh blender -b --python tools/blender/wanderer_aaa.py -- --stage gloves
Idempotent (clothfix_gloves on each mesh; a second run rebuilds the same mesh from the bones).
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

VERSION = 1
ATLAS = 2048
PATCH = (828, 1111, 33, 106)        # x, y (from the bottom-left), w, h: plain glove leather in the gear atlas (inside an old glove island)
PXM = 470.0                         # texels a metre, as the gear atlas has them
SIDES = 8
GLOVE = 0.0012                      # m of leather over the finger
FINGER = {"Index": 0.0116, "Middle": 0.0122, "Ring": 0.0114, "Little": 0.0099, "Thumb": 0.0141}      # radius at the first joint
TAPER = (1.0, 0.92, 0.84, 0.76)     # down the three pieces to the tip
CUFF = ((1.03, 0.0325), (0.94, 0.0345), (0.80, 0.0375), (0.66, 0.0405), (0.615, 0.0425), (0.60, 0.0412), (0.615, 0.0390))
                                    # (place between elbow 0 and wrist 1, radius): flaring up the forearm, the rim rolled in. Slim:
                                    # the bell's cloth lies on the arm when it is raised, and a cuff 5 cm out stood through it
ARM = (0.99, 0.35, 0.0320, 0.0365)  # the forearm inside: from, to (elbow 0 .. wrist 1), radius at each


def _frame(a):
    a = a.normalized()
    u = a.cross(Vector((0, 0, 1)) if abs(a.z) < 0.9 else Vector((1, 0, 0))).normalized()
    return a, u, a.cross(u)


class Shell:
    """vertices, faces and each vertex's bones as they are gathered"""

    def __init__(self):
        self.v, self.f, self.w = [], [], []

    def ring(self, c, a, r, w, ry=None):
        a, u, v = _frame(a)
        i0 = len(self.v)
        for k in range(SIDES):
            t = 2.0 * math.pi * k / SIDES
            self.v.append(c + u * (math.cos(t) * r) + v * (math.sin(t) * (ry or r)))
            self.w.append(w)
        return i0

    def band(self, i0, i1):
        for k in range(SIDES):
            k1 = (k + 1) % SIDES
            self.f.append((i0 + k, i0 + k1, i1 + k1, i1 + k))

    def cap(self, i0, c, a, r, w, flip):
        """a rounded end over ring i0: one more ring half way round, then the pole"""
        a = a.normalized()
        i1 = self.ring(c + a * (r * 0.62), a, r * 0.74, w)
        ip = len(self.v)
        self.v.append(c + a * r)
        self.w.append(w)
        if flip:
            self.band(i1, i0)
            for k in range(SIDES):
                self.f.append((i1 + (k + 1) % SIDES, i1 + k, ip))
        else:
            self.band(i0, i1)
            for k in range(SIDES):
                self.f.append((i1 + k, i1 + (k + 1) % SIDES, ip))

    def capsule(self, p0, p1, r0, r1, w):
        """a piece from p0 to p1, rounded at both ends (the ends are the joints: they turn inside the next piece's)"""
        a = p1 - p0
        i0 = self.ring(p0, a, r0, w)
        im = self.ring(p0.lerp(p1, 0.5), a, (r0 + r1) * 0.5 * 0.97, w)
        i1 = self.ring(p1, a, r1, w)
        self.band(i0, im)
        self.band(im, i1)
        self.cap(i0, p0, -a, r0, w, True)
        self.cap(i1, p1, a, r1, w, False)

    def hull(self, pts, w):
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(p)
        bmesh.ops.convex_hull(bm, input=bm.verts[:])
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        i0 = len(self.v)
        for v in bm.verts:
            self.v.append(v.co.copy())
            self.w.append(w)
        for f in bm.faces:
            self.f.append(tuple(i0 + v.index for v in f.verts))
        bm.free()


def _sphere(c, r, n=10):
    pts = []
    for i in range(n):
        z = 1.0 - 2.0 * (i + 0.5) / n
        rr = math.sqrt(max(1.0 - z * z, 0.0))
        t = i * 2.399963
        pts.append(c + Vector((math.cos(t) * rr, math.sin(t) * rr, z)) * r)
    return pts


def build(side):
    """G_Glove<L|R> made again from the rest of the hand's bones"""
    arm = bpy.data.objects["UmbralHumanoid"]
    ob = bpy.data.objects["G_Glove" + side[0]]
    B = arm.data.bones
    mw = arm.matrix_world
    h = lambda n: mw @ B[side + n].head_local
    t = lambda n: mw @ B[side + n].tail_local
    S = Shell()
    elbow, wrist = h("LowerArm"), h("Hand")
    fore = wrist - elbow
    at = lambda s: elbow + fore * s
    hand_w = {side + "Hand": 1.0}
    arm_w = {side + "LowerArm": 1.0}
    # the fingers: a rigid piece a bone
    mcp = {}
    for f, r in FINGER.items():
        names = ("ThumbMetacarpal", "ThumbProximal", "ThumbDistal") if f == "Thumb" else (f + "Proximal", f + "Intermediate", f + "Distal")
        mcp[f] = h(names[0])
        for k, n in enumerate(names):
            S.capsule(h(n), t(n), r * TAPER[k] + GLOVE, r * TAPER[k + 1] + GLOVE, {side + n: 1.0})
    # the palm: the hull of the wrist, the knuckles and the ball of the thumb
    a, u, v = _frame(fore)
    across = (mcp["Index"] - mcp["Little"]).normalized()                  # the palm's width
    across = (across - a * across.dot(a)).normalized()
    thick = a.cross(across)
    pts = []
    for k in range(12):
        ang = 2.0 * math.pi * k / 12
        pts.append(at(0.985) + across * (math.cos(ang) * 0.033) + thick * (math.sin(ang) * 0.024))
    for f in ("Index", "Middle", "Ring", "Little"):
        pts += _sphere(mcp[f], FINGER[f] + GLOVE + 0.0022)
        pts += _sphere(wrist.lerp(mcp[f], 0.55), 0.0135)
    pts += _sphere(mcp["Thumb"], 0.0165)
    pts += _sphere(mcp["Thumb"].lerp(mcp["Index"], 0.45), 0.012)
    S.hull(pts, hand_w)
    S.hull(_sphere(wrist, 0.0335, 24), {side + "Hand": 0.5, side + "LowerArm": 0.5})        # the wrist turns in the cuff
    # the gauntlet cuff, open at its rolled rim, and the forearm inside it
    prev = None
    for s, r in CUFF:
        i = S.ring(at(s), -fore, r, arm_w, ry=r * 0.9)
        if prev is not None:
            S.band(prev, i)
        prev = i
    S.capsule(at(ARM[0]), at(ARM[1]), ARM[2], ARM[3], arm_w)
    _write(ob, S, side)
    ob["clothfix_gloves"] = VERSION
    return {"verts": len(S.v), "tris": sum(len(f) - 2 for f in S.f)}


def _write(ob, S, side):
    me = ob.data
    inv = ob.matrix_world.inverted()
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()               # (the layers before the vertices: a new layer moves them)
    uvl = bm.loops.layers.uv.new("UVMap")
    vs = [bm.verts.new(inv @ p) for p in S.v]
    names = sorted({n for w in S.w for n in w})
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    gi = {n: ob.vertex_groups.new(name=n).index for n in names}
    for v, w in zip(vs, S.w):
        for n, x in w.items():
            v[dl][gi[n]] = x
    for f in S.f:
        try:
            bm.faces.new([vs[i] for i in f]).smooth = True
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    x0, y0, w, hgt = PATCH
    tri = lambda q, n: n - abs((q % (2.0 * n)) - n)                    # folded back and forth across the patch: no seam of colour
    mw = ob.matrix_world
    for f in bm.faces:
        n = mw.to_3x3() @ f.normal
        ax = max(range(3), key=lambda k: abs(n[k]))
        i, j = [k for k in range(3) if k != ax]
        for l in f.loops:
            p = mw @ l.vert.co
            l[uvl].uv = ((x0 + tri(p[i] * PXM, w)) / ATLAS, (y0 + tri(p[j] * PXM, hgt)) / ATLAS)
    bm.to_mesh(me)
    bm.free()
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    me.update()


# the staff's grip (Luke, 2 Dec: is the staff hand on the grip? It was not: every clip closes the fist round the bare carved wood
# at 0.98-1.10 m of the staff, between two iron bands, just above the leather-bound grip at 0.62-0.98). The clips key the hand
# and the staff bone, so the grip comes to the hand: the bound section (its sleeve, both cords, its four end rings, its tassels:
# pieces of their own round the shaft) goes up the shaft by GRIP_UP, the two iron bands that were under the fist go down onto the
# wood it leaves, and a length of the shaft from above is set into the gap.
GRIP = (0.60, 0.985)                # m up the staff at rest: the bound section's pieces lie wholly inside
GRIP_UP = 0.155
BANDS = (1.04, 1.13)                # the two iron bands the fist closed between
BANDS_DOWN = 0.40
WOOD = (1.15, 1.33, 0.525)          # the shaft's faces between these heights, copied down by this


def staff_grip():
    ob = bpy.data.objects["G_Staff"]
    if int(ob.get("clothfix_grip", 0)) >= VERSION:
        print("WA gloves: the staff's grip already moved")
        return {}
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    mw = ob.matrix_world
    up = mw.inverted().to_3x3() @ Vector((0, 0, 1))
    z = {v: (mw @ v.co).z for v in bm.verts}
    seen, comps = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        st, fs = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for k in e.link_faces:
                    if k not in seen:
                        seen.add(k)
                        st.append(k)
        comps.append(fs)
    moved = {"grip": 0, "bands": 0, "wood": 0}
    shaft = max(comps, key=lambda fs: max(z[v] for g in fs for v in g.verts) - min(z[v] for g in fs for v in g.verts) if min(z[v] for g in fs for v in g.verts) > 0.9 else 0.0)
    for fs in comps:
        vs = {v for g in fs for v in g.verts}
        lo, hi = min(z[v] for v in vs), max(z[v] for v in vs)
        if lo >= GRIP[0] and hi <= GRIP[1]:
            for v in vs:
                v.co += up * GRIP_UP
            moved["grip"] += 1
        elif lo >= BANDS[0] and hi <= BANDS[1] and len(fs) > 40:
            for v in vs:
                v.co -= up * BANDS_DOWN
            moved["bands"] += 1
    # the shaft where the bound section now lies is thicker than where it lay (it stood through the leather): drawn in under it
    sv = {v for g in shaft for v in g.verts}
    axis = sum((mw @ v.co for v in sv), Vector()) / len(sv)
    inv = mw.inverted()
    for v in sv:
        if z[v] <= GRIP[1] + GRIP_UP - 0.006:
            w = mw @ v.co
            v.co = inv @ Vector((axis.x + (w.x - axis.x) * 0.78, axis.y + (w.y - axis.y) * 0.78, w.z))
    src = [g for g in shaft if all(WOOD[0] <= z[v] <= WOOD[1] for v in g.verts)]
    dup = bmesh.ops.duplicate(bm, geom=src)
    for v in [x for x in dup["geom"] if isinstance(x, bmesh.types.BMVert)]:
        v.co -= up * WOOD[2]
    moved["wood"] = len(src)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_grip"] = VERSION
    print("WA gloves: the staff's grip up %.3f m (%d pieces), %d bands down, %d shaft faces set in" % (GRIP_UP, moved["grip"], moved["bands"], moved["wood"]))
    return moved


# the belt gear (the critique's 10 and 11, 2 Dec):
#  * the mantle's clasp (two discs and their bar at the throat) had been set on the hood's old pointed lower edge, which the hood
#    tool has since laid down on the mantle: it hung 3-9 cm in front of the collar, two grey wedges joined to nothing. Laid on the
#    mantle's own front, CLASP_OVER off it (over the hood's edge seated there), following its slope;
#  * the shoulder strap where it comes down to the belt was a zigzag of facets: its vertices there smoothed along the strap.
CLASP = ((1.485, 1.55), 0.075, -0.15)      # the clasp's vertices: heights, |x| under, y in front of
CLASP_OVER = 0.012
STRAP_Z = (1.02, 1.24)                     # the strap's last stretch above the belt


def gear_fixes():
    from mathutils.bvhtree import BVHTree
    ob = bpy.data.objects["G_Gear"]
    if int(ob.get("clothfix_gear", 0)) >= VERSION:
        print("WA gloves: the belt gear already seen to")
        return {}
    mantle = bpy.data.objects["G_Mantle"]
    tree = BVHTree.FromPolygons([mantle.matrix_world @ v.co for v in mantle.data.vertices], [list(p.vertices) for p in mantle.data.polygons])
    mw = ob.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    W = {v: mw @ v.co for v in bm.verts}
    clasp = [v for v in bm.verts if CLASP[0][0] < W[v].z < CLASP[0][1] and abs(W[v].x) < CLASP[1] and W[v].y < CLASP[2]]
    moved = 0
    if clasp:
        back = max(W[v].y for v in clasp)
        for v in clasp:
            w = W[v]
            hit = tree.ray_cast(Vector((w.x, -1.0, w.z)), Vector((0, 1, 0)), 2.0)
            if hit[0] is None:
                continue
            v.co = inv @ Vector((w.x, hit[0].y - CLASP_OVER - (back - w.y), w.z))
            moved += 1
    # the strap: the piece that runs furthest across him and up him
    seen, best = set(), None
    for f in bm.faces:
        if f in seen:
            continue
        st, fs = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            fs.append(g)
            for e in g.edges:
                for k in e.link_faces:
                    if k not in seen:
                        seen.add(k)
                        st.append(k)
        vs = {v for g in fs for v in g.verts}
        ext = (max(W[v].x for v in vs) - min(W[v].x for v in vs)) * (max(W[v].z for v in vs) - min(W[v].z for v in vs))
        if max(W[v].z for v in vs) > 1.3 and (best is None or ext > best[0]):
            best = (ext, vs)
    smoothed = 0
    if best is not None:
        vs = [v for v in best[1] if STRAP_Z[0] < W[v].z < STRAP_Z[1]]
        for _ in range(12):
            bmesh.ops.smooth_vert(bm, verts=vs, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        smoothed = len(vs)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    ob["clothfix_gear"] = VERSION
    print("WA gloves: the clasp laid on the mantle (%d vertices), the strap smoothed at the belt (%d)" % (moved, smoothed))
    return {"clasp": moved, "strap": smoothed}


def run():
    out = {}
    for side in ("Left", "Right"):
        out["G_Glove" + side[0]] = build(side)
    out["staff"] = staff_grip()
    out["gear"] = gear_fixes()
    print("WA gloves:", out)
    return out
